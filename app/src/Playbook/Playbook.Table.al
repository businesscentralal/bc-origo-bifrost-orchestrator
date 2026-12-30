/// <summary>
/// Playbook definition header. A playbook is a named, reusable sequence of Bifrost
/// message type calls with data flow, foreach iteration, and conditional branching.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

using System.Threading;

table 10035539 "Playbook ori"
{
    Extensible = false;
    Caption = 'Bifrost Playbook', Comment = 'is-IS=Bifröst keðja';
    DataClassification = SystemMetadata;
    LookupPageId = "Playbooks ori";
    DrillDownPageId = "Playbooks ori";

    fields
    {
        field(1; "Code"; Code[20])
        {
            Caption = 'Code', Comment = 'is-IS=Kóði';
            NotBlank = true;
        }
        field(10; Description; Text[250])
        {
            Caption = 'Description', Comment = 'is-IS=Lýsing';
        }
        field(30; "Initial Request Template"; Blob)
        {
            Caption = 'Initial Request Template', Comment = 'is-IS=Upphafsbeiðni sniðmát';
        }
        field(70; "Last Run Instance ID"; Guid)
        {
            Caption = 'Last Run Instance ID', Comment = 'is-IS=Auðkenni síðustu keyrslu';
            Editable = false;
        }
        field(71; "Last Run Status"; Enum "Playbook Inst. Status ori")
        {
            Caption = 'Last Run Status', Comment = 'is-IS=Staða síðustu keyrslu';
            Editable = false;
        }
        field(72; "Last Run At"; DateTime)
        {
            Caption = 'Last Run At', Comment = 'is-IS=Síðast keyrt';
            Editable = false;
        }
        field(80; "Orchestrator Entry ID"; Guid)
        {
            Caption = 'Orchestrator Entry ID', Comment = 'is-IS=Auðkenni vinnsluraðarstjóra';
            Editable = false;
        }
        field(81; Scheduled; Boolean)
        {
            Caption = 'Scheduled', Comment = 'is-IS=Tímasett';
            FieldClass = FlowField;
            CalcFormula = exist("Scheduled Entry ori" where(ID = field("Orchestrator Entry ID")));
            Editable = false;
        }
    }

    keys
    {
        key(PK; "Code")
        {
            Clustered = true;
        }
    }

    /// <summary>
    /// Deleting a playbook deletes its steps, conditions and Transform mappings. Execution history
    /// (Playbook Instance and Playbook Step Log) is deliberately kept: it is the audit trail of what ran.
    /// </summary>
    trigger OnDelete()
    var
        PlaybookStep: Record "Playbook Step ori";
        PlaybookCondition: Record "Playbook Condition ori";
        PlaybookTransform: Record "Playbook Transform ori";
        WaitMgt: Codeunit "Playbook Wait Mgt ori";
    begin
        WaitMgt.CancelForDeletedPlaybook(Code);
        PlaybookStep.SetRange("Playbook Code", Code);
        PlaybookStep.DeleteAll(true);
        PlaybookCondition.SetRange("Playbook Code", Code);
        PlaybookCondition.DeleteAll(true);
        PlaybookTransform.SetRange("Playbook Code", Code);
        PlaybookTransform.DeleteAll(true);
    end;

    /// <summary>
    /// Deletes steps, conditions and Transform mappings whose playbook code has no playbook header
    /// (left behind by deletes made before the OnDelete cascade existed). Execution history is kept.
    /// </summary>
    /// <returns>The number of orphan rows deleted.</returns>
    procedure DeleteOrphanChildren(): Integer
    var
        PlaybookStep: Record "Playbook Step ori";
        PlaybookCondition: Record "Playbook Condition ori";
        PlaybookTransform: Record "Playbook Transform ori";
        Playbook: Record "Playbook ori";
        CurrentCode: Code[20];
        Removed: Integer;
    begin
        if PlaybookStep.FindFirst() then
            repeat
                CurrentCode := PlaybookStep."Playbook Code";
                if not Playbook.Get(CurrentCode) then
                    Removed += DeleteStepFamily(CurrentCode);
                PlaybookStep.SetFilter("Playbook Code", '>%1', CurrentCode);
            until not PlaybookStep.FindFirst();
        if PlaybookCondition.FindFirst() then
            repeat
                CurrentCode := PlaybookCondition."Playbook Code";
                if not Playbook.Get(CurrentCode) then begin
                    PlaybookCondition.SetRange("Playbook Code", CurrentCode);
                    Removed += PlaybookCondition.Count();
                    PlaybookCondition.DeleteAll(true);
                end;
                PlaybookCondition.SetFilter("Playbook Code", '>%1', CurrentCode);
            until not PlaybookCondition.FindFirst();
        if PlaybookTransform.FindFirst() then
            repeat
                CurrentCode := PlaybookTransform."Playbook Code";
                if not Playbook.Get(CurrentCode) then begin
                    PlaybookTransform.SetRange("Playbook Code", CurrentCode);
                    Removed += PlaybookTransform.Count();
                    PlaybookTransform.DeleteAll(true);
                end;
                PlaybookTransform.SetFilter("Playbook Code", '>%1', CurrentCode);
            until not PlaybookTransform.FindFirst();
        exit(Removed);
    end;

    /// <summary>
    /// Removes this playbook's disabled steps and their conditions and Transform mappings, keeping history.
    /// Resolves navigation along disabled success paths, refuses output references and loops, and refuses
    /// new Verify errors. All validation and deletion share the caller's transaction; this never commits.
    /// </summary>
    /// <returns>The number of disabled steps removed, or zero when there are none.</returns>
    procedure DeleteDisabledSteps(): Integer
    var
        Step: Record "Playbook Step ori";
        Condition: Record "Playbook Condition ori";
        Mapping: Record "Playbook Transform ori";
        Verify: Codeunit "Playbook Verify ori";
        DisabledSteps: List of [Integer];
        SuccessEdges: Dictionary of [Integer, Integer];
        FailureEdges: Dictionary of [Integer, Integer];
        BeforeFindings: JsonArray;
        Blockers: TextBuilder;
        StepNo: Integer;
        FirstStepNo: Integer;
        FirstRemainingNo: Integer;
    begin
        TestField(Code);
        Step.LockTable();
        Condition.LockTable();
        Mapping.LockTable();
        Step.SetRange("Playbook Code", Code);
        Step.SetRange(Disabled, true);
        Step.SetLoadFields(Disabled, "Next Step No. (Success)");
        if Step.FindSet() then
            repeat
                DisabledSteps.Add(Step."Step No.");
            until Step.Next() = 0;
        if DisabledSteps.Count() = 0 then
            exit(0);

        Verify.GetFindings(Code, BeforeFindings);
        FirstStepNo := 0;
        FirstRemainingNo := 0;
        Step.SetRange(Disabled);
        Step.SetLoadFields(Disabled, "Next Step No. (Success)", "Next Step No. (Failure)",
            "Iterate Source Step No.", "Skip If Step Failed", "Page Through Step No.",
            "Iterate Array Path", "Result Log Paths", "Summary Paths");
        if Step.FindSet() then
            repeat
                if FirstStepNo = 0 then
                    FirstStepNo := Step."Step No.";
                if not Step.Disabled then begin
                    if FirstRemainingNo = 0 then
                        FirstRemainingNo := Step."Step No.";
                    CollectDisabledReferences(Step, DisabledSteps, Blockers);
                    SuccessEdges.Add(Step."Step No.", ResolveDisabledTarget(Step."Next Step No. (Success)", DisabledSteps, Blockers));
                    FailureEdges.Add(Step."Step No.", ResolveDisabledTarget(Step."Next Step No. (Failure)", DisabledSteps, Blockers));
                end;
            until Step.Next() = 0;
        // The runner starts at the lowest step number, even when that step is disabled.
        if DisabledSteps.Contains(FirstStepNo) then
            if ResolveDisabledTarget(FirstStepNo, DisabledSteps, Blockers) <> FirstRemainingNo then
                Blockers.AppendLine(EntryChangedErr);
        Step.SetRange(Disabled, false);
        if Step.FindSet() then
            repeat
                CheckRepointLoop(Step, Step."Next Step No. (Success)", SuccessEdges.Get(Step."Step No."),
                    Step.FieldCaption("Next Step No. (Success)"), SuccessEdges, FailureEdges, Blockers);
                CheckRepointLoop(Step, Step."Next Step No. (Failure)", FailureEdges.Get(Step."Step No."),
                    Step.FieldCaption("Next Step No. (Failure)"), SuccessEdges, FailureEdges, Blockers);
            until Step.Next() = 0;
        if Blockers.Length() > 0 then
            Error(DeleteDisabledBlockedErr, Code, Blockers.ToText());

        // No writes before the complete preflight. Delete(true) owns the child cascade.
        Step.Reset();
        foreach StepNo in SuccessEdges.Keys() do begin
            Step.Get(Code, StepNo);
            if (Step."Next Step No. (Success)" <> SuccessEdges.Get(StepNo)) or
               (Step."Next Step No. (Failure)" <> FailureEdges.Get(StepNo))
            then begin
                Step."Next Step No. (Success)" := SuccessEdges.Get(StepNo);
                Step."Next Step No. (Failure)" := FailureEdges.Get(StepNo);
                Step.Modify(true);
            end;
        end;
        foreach StepNo in DisabledSteps do begin
            Step.Get(Code, StepNo);
            Step.Delete(true);
        end;
        AssertNoNewVerifyErrors(BeforeFindings);
        exit(DisabledSteps.Count());
    end;

    local procedure ResolveDisabledTarget(TargetNo: Integer; DisabledSteps: List of [Integer]; var Blockers: TextBuilder): Integer
    var
        Target: Record "Playbook Step ori";
        Seen: List of [Integer];
    begin
        Target.SetLoadFields("Next Step No. (Success)");
        while DisabledSteps.Contains(TargetNo) do begin
            if Seen.Contains(TargetNo) then begin
                Blockers.AppendLine(StrSubstNo(DisabledCycleErr, TargetNo));
                exit(0);
            end;
            Seen.Add(TargetNo);
            Target.Get(Code, TargetNo);
            TargetNo := Target."Next Step No. (Success)";
        end;
        exit(TargetNo);
    end;

    local procedure CheckRepointLoop(Step: Record "Playbook Step ori"; OldTarget: Integer; NewTarget: Integer; FieldName: Text;
        SuccessEdges: Dictionary of [Integer, Integer]; FailureEdges: Dictionary of [Integer, Integer]; var Blockers: TextBuilder)
    var
        Pending: List of [Integer];
        Seen: List of [Integer];
        Target: Integer;
        Index: Integer;
    begin
        if (OldTarget = NewTarget) or (NewTarget = 0) then
            exit;
        Pending.Add(NewTarget);
        Index := 1;
        while Index <= Pending.Count() do begin
            Target := Pending.Get(Index);
            Index += 1;
            if Target = Step."Step No." then begin
                Blockers.AppendLine(StrSubstNo(RepointLoopErr, Step."Step No.", FieldName, NewTarget));
                exit;
            end;
            if (Target <> 0) and not Seen.Contains(Target) then begin
                Seen.Add(Target);
                if SuccessEdges.ContainsKey(Target) then begin
                    Pending.Add(SuccessEdges.Get(Target));
                    Pending.Add(FailureEdges.Get(Target));
                end;
            end;
        end;
    end;

    local procedure CollectDisabledReferences(Step: Record "Playbook Step ori"; DisabledSteps: List of [Integer]; var Blockers: TextBuilder)
    var
        Condition: Record "Playbook Condition ori";
        Mapping: Record "Playbook Transform ori";
        Executor: Codeunit "Playbook Transform Exec ori";
        Template: JsonToken;
    begin
        CheckDisabledReference(Step."Step No.", Step.FieldCaption("Iterate Source Step No."), Step."Iterate Source Step No.", DisabledSteps, Blockers);
        CheckDisabledReference(Step."Step No.", Step.FieldCaption("Skip If Step Failed"), Step."Skip If Step Failed", DisabledSteps, Blockers);
        CheckDisabledReference(Step."Step No.", Step.FieldCaption("Page Through Step No."), Step."Page Through Step No.", DisabledSteps, Blockers);
        CheckReferenceText(Step."Step No.", Step.FieldCaption("Iterate Array Path"), Step."Iterate Array Path", false, DisabledSteps, Blockers);
        if Template.ReadFrom(Step.GetRequestTemplate()) then
            CheckReferenceToken(Step."Step No.", Step.FieldCaption("Request Template"), Template, DisabledSteps, Blockers);
        Condition.SetRange("Playbook Code", Code);
        Condition.SetRange("Step No.", Step."Step No.");
        Condition.SetLoadFields(Path, Value);
        if Condition.FindSet() then
            repeat
                CheckReferenceText(Step."Step No.", Condition.TableCaption() + ' ' + Format(Condition."Line No.") + ' ' + Condition.FieldCaption(Path),
                    Condition.Path, true, DisabledSteps, Blockers);
                CheckReferenceText(Step."Step No.", Condition.TableCaption() + ' ' + Format(Condition."Line No.") + ' ' + Condition.FieldCaption(Value),
                    Condition.Value, false, DisabledSteps, Blockers);
            until Condition.Next() = 0;
        Mapping.SetRange("Playbook Code", Code);
        Mapping.SetRange("Step No.", Step."Step No.");
        Mapping.SetLoadFields("Source Path", Operation, "Argument 1", "Argument 2");
        if Mapping.FindSet() then
            repeat
                if Executor.IsReferenceArgument(Mapping.Operation, 1, Mapping."Argument 1") then
                    CheckReferenceText(Step."Step No.", Mapping.TableCaption() + ' ' + Format(Mapping."Line No.") + ' ' + Mapping.FieldCaption("Argument 1"),
                        Mapping."Argument 1", false, DisabledSteps, Blockers);
                if Executor.IsReferenceArgument(Mapping.Operation, 2, Mapping."Argument 2") then
                    CheckReferenceText(Step."Step No.", Mapping.TableCaption() + ' ' + Format(Mapping."Line No.") + ' ' + Mapping.FieldCaption("Argument 2"),
                        Mapping."Argument 2", false, DisabledSteps, Blockers);
                if Mapping.Operation <> Mapping.Operation::Constant then
                    CheckReferenceText(Step."Step No.", Mapping.TableCaption() + ' ' + Format(Mapping."Line No.") + ' ' + Mapping.FieldCaption("Source Path"),
                        Mapping."Source Path", false, DisabledSteps, Blockers);
            until Mapping.Next() = 0;
    end;

    local procedure CheckReferenceToken(StepNo: Integer; FieldName: Text; Token: JsonToken; DisabledSteps: List of [Integer]; var Blockers: TextBuilder)
    var
        Child: JsonToken;
        PropertyName: Text;
    begin
        case true of
            Token.IsObject():
                foreach PropertyName in Token.AsObject().Keys() do begin
                    Token.AsObject().Get(PropertyName, Child);
                    CheckReferenceToken(StepNo, FieldName + '.' + PropertyName, Child, DisabledSteps, Blockers);
                end;
            Token.IsArray():
                foreach Child in Token.AsArray() do
                    CheckReferenceToken(StepNo, FieldName, Child, DisabledSteps, Blockers);
            Token.IsValue():
                if not Token.AsValue().IsNull() then
                    CheckReferenceText(StepNo, FieldName, Token.AsValue().AsText(), false, DisabledSteps, Blockers);
        end;
    end;

    local procedure CheckReferenceText(StepNo: Integer; FieldName: Text; Value: Text; PlainPath: Boolean; DisabledSteps: List of [Integer]; var Blockers: TextBuilder)
    var
        References: List of [Integer];
        Reference: Text;
        Part: Text;
        TargetNo: Integer;
        Position: Integer;
        EndPosition: Integer;
    begin
        if PlainPath then
            CollectReferenceNumber(Value, References);
        // Standalone combined responses (@10,20), collections (@collect:10), workspace outputs
        // (@10.data, @10.@_iter.data), and run-summary paths (@_steps.10.result).
        if Value.StartsWith('@collect:') then
            CollectReferenceNumber(CopyStr(Value, 10), References);
        if Value.StartsWith('@') and Value.Contains(',') then
            foreach Part in CopyStr(Value, 2).Split(',') do
                CollectReferenceNumber(Part.Trim(), References);
        Position := Value.IndexOf('@');
        while Position > 0 do begin
            EndPosition := Position + 1;
            while EndPosition <= StrLen(Value) do begin
                if not (Value[EndPosition] in ['0' .. '9', 'a' .. 'z', 'A' .. 'Z', '_', '.', '[', ']']) then
                    break;
                EndPosition += 1;
            end;
            Reference := CopyStr(Value, Position + 1, EndPosition - Position - 1);
            if Reference.StartsWith('_steps.') then
                Reference := CopyStr(Reference, 8);
            if Reference.StartsWith('_excluded._steps.') then
                Reference := CopyStr(Reference, 18);
            CollectReferenceNumber(Reference, References);
            Position := Value.IndexOf('@', Position + 1);
        end;
        foreach TargetNo in References do
            CheckDisabledReference(StepNo, FieldName, TargetNo, DisabledSteps, Blockers);
    end;

    local procedure CollectReferenceNumber(Path: Text; var References: List of [Integer])
    var
        Number: Text;
        Position: Integer;
        TargetNo: Integer;
    begin
        Position := 1;
        while Position <= StrLen(Path) do begin
            if not (Path[Position] in ['0' .. '9']) then
                break;
            Number += Path[Position];
            Position += 1;
        end;
        if Number = '' then
            exit;
        if Position <= StrLen(Path) then
            if not (Path[Position] in ['.', '[']) then
                exit;
        if Evaluate(TargetNo, Number, 9) then
            if not References.Contains(TargetNo) then
                References.Add(TargetNo);
    end;

    local procedure CheckDisabledReference(StepNo: Integer; FieldName: Text; TargetNo: Integer; DisabledSteps: List of [Integer]; var Blockers: TextBuilder)
    begin
        if DisabledSteps.Contains(TargetNo) then
            Blockers.AppendLine(StrSubstNo(DisabledReferenceErr, StepNo, FieldName, TargetNo));
    end;

    local procedure AssertNoNewVerifyErrors(BeforeFindings: JsonArray)
    var
        Verify: Codeunit "Playbook Verify ori";
        AfterFindings: JsonArray;
        Finding: JsonToken;
        Value: JsonToken;
        ExistingErrors: List of [Text];
        Blockers: TextBuilder;
    begin
        foreach Finding in BeforeFindings do begin
            Finding.AsObject().Get('severity', Value);
            if Value.AsValue().AsText() = 'error' then
                ExistingErrors.Add(VerifyFindingKey(Finding));
        end;
        Verify.GetFindings(Code, AfterFindings);
        foreach Finding in AfterFindings do begin
            Finding.AsObject().Get('severity', Value);
            if Value.AsValue().AsText() = 'error' then
                if not ExistingErrors.Contains(VerifyFindingKey(Finding)) then begin
                    Finding.AsObject().Get('message', Value);
                    Blockers.AppendLine(Value.AsValue().AsText());
                end;
        end;
        if Blockers.Length() > 0 then
            Error(DeleteDisabledBlockedErr, Code, Blockers.ToText());
    end;

    local procedure VerifyFindingKey(Finding: JsonToken): Text
    var
        StepNo: JsonToken;
        FindingCode: JsonToken;
    begin
        Finding.AsObject().Get('stepNo', StepNo);
        Finding.AsObject().Get('code', FindingCode);
        exit(StepNo.AsValue().AsText() + ':' + FindingCode.AsValue().AsText());
    end;

    var
        DeleteDisabledBlockedErr: Label 'Cannot delete disabled steps from playbook %1:\%2', Comment = '%1 = playbook code, %2 = all blockers, is-IS=Ekki er hægt að eyða óvirkum skrefum úr keðju %1:\%2';
        DisabledReferenceErr: Label 'Step %1, %2 references disabled step %3.', Comment = '%1 = referencing step, %2 = field, %3 = disabled step, is-IS=Skref %1, %2 vísar í óvirkt skref %3.';
        DisabledCycleErr: Label 'The success path through disabled step %1 contains a loop.', Comment = '%1 = disabled step, is-IS=Árangursleiðin í gegnum óvirkt skref %1 inniheldur lykkju.';
        RepointLoopErr: Label 'Step %1, %2 would point to step %3 and create a loop.', Comment = '%1 = step, %2 = navigation field, %3 = target, is-IS=Skref %1, %2 myndi vísa í skref %3 og mynda lykkju.';
        EntryChangedErr: Label 'Deleting the first disabled steps would change the playbook entry path. Correct the first success path before deleting.', Comment = 'is-IS=Eyðing fyrstu óvirku skrefanna myndi breyta upphafsleið keðjunnar. Leiðréttu fyrstu árangursleiðina áður en þú eyðir.';

    local procedure DeleteStepFamily(PlaybookCode: Code[20]): Integer
    var
        PlaybookStep: Record "Playbook Step ori";
        PlaybookCondition: Record "Playbook Condition ori";
        PlaybookTransform: Record "Playbook Transform ori";
        Removed: Integer;
    begin
        // Count conditions and Transform rows before the step OnDelete cascade removes them,
        // so the returned number covers every orphan row of the playbook code.
        PlaybookStep.SetRange("Playbook Code", PlaybookCode);
        PlaybookCondition.SetRange("Playbook Code", PlaybookCode);
        PlaybookTransform.SetRange("Playbook Code", PlaybookCode);
        Removed := PlaybookStep.Count() + PlaybookCondition.Count() + PlaybookTransform.Count();
        PlaybookStep.DeleteAll(true);
        PlaybookCondition.DeleteAll(true);
        PlaybookTransform.DeleteAll(true);
        exit(Removed);
    end;

    /// <summary>
    /// Gets the initial request template as text.
    /// </summary>
    /// <returns>The JSON template text, or empty if not set.</returns>
    procedure GetInitialRequestTemplate(): Text
    var
        InStr: InStream;
        Result: Text;
    begin
        CalcFields("Initial Request Template");
        if not "Initial Request Template".HasValue() then
            exit('');
        "Initial Request Template".CreateInStream(InStr, TextEncoding::UTF8);
        InStr.ReadText(Result);
        exit(Result);
    end;

    /// <summary>
    /// Sets the initial request template from text.
    /// </summary>
    /// <param name="TemplateText">JSON template text to store.</param>
    procedure SetInitialRequestTemplate(TemplateText: Text)
    var
        OutStr: OutStream;
    begin
        "Initial Request Template".CreateOutStream(OutStr, TextEncoding::UTF8);
        OutStr.WriteText(TemplateText);
    end;

    /// <summary>
    /// Puts this playbook on a recurring schedule by creating an orchestrator entry that runs the
    /// Playbook JQ Dispatcher, and stores the new entry primary-key id back on the playbook. A
    /// playbook that already points at a living orchestrator entry is refused; the existing entry
    /// has to be removed first. A stale id left behind by a deleted entry is simply overwritten.
    /// The playbook is verified first and refused when the verification finds an error on an enabled step.
    /// Warnings are accepted here, as before, so existing callers keep working; the overload with
    /// IgnoreWarnings = false refuses on warnings too.
    /// </summary>
    /// <param name="RecurringTemplateCode">The recurring template that sets days, times and interval.</param>
    /// <param name="NotificationType">How to notify on failure and restart: none, e-mail or Telegram.</param>
    /// <param name="NotificationRecipient">The address or chat id the notifications go to.</param>
    /// <param name="JobQueueCategoryCode">The Job Queue category to run under, or empty for none.</param>
    /// <param name="EmitTelemetry">Whether the entry writes telemetry on every run.</param>
    /// <param name="RetryPolicy">How often a failed run may be restarted automatically.</param>
    /// <param name="OrchestratorEntryPkId">Receives the created entry's primary-key ID (field ID).</param>
    /// <returns>Guid. The SystemId of the orchestrator entry that was created (for Entry.* APIs).</returns>
    procedure CreateOrchestratorEntry(
        RecurringTemplateCode: Code[20];
        NotificationType: Enum "Notif. Type ori";
        NotificationRecipient: Text[2048];
        JobQueueCategoryCode: Code[10];
        EmitTelemetry: Boolean;
        RetryPolicy: Enum "Retry Policy ori";
        var OrchestratorEntryPkId: Guid): Guid
    begin
        exit(CreateOrchestratorEntry(RecurringTemplateCode, NotificationType, NotificationRecipient, JobQueueCategoryCode, EmitTelemetry, RetryPolicy, true, OrchestratorEntryPkId));
    end;

    /// <summary>
    /// Puts this playbook on a recurring schedule by creating an orchestrator entry that runs the
    /// Playbook JQ Dispatcher, and stores the new entry primary-key id back on the playbook. A
    /// playbook that already points at a living orchestrator entry is refused; the existing entry
    /// has to be removed first. A stale id left behind by a deleted entry is simply overwritten.
    /// The playbook is verified first (Orchestrator.Playbook.Verify): an error on an enabled step refuses
    /// the schedule, and so does a warning unless IgnoreWarnings is true.
    /// </summary>
    /// <param name="RecurringTemplateCode">The recurring template that sets days, times and interval.</param>
    /// <param name="NotificationType">How to notify on failure and restart: none, e-mail or Telegram.</param>
    /// <param name="NotificationRecipient">The address or chat id the notifications go to.</param>
    /// <param name="JobQueueCategoryCode">The Job Queue category to run under, or empty for none.</param>
    /// <param name="EmitTelemetry">Whether the entry writes telemetry on every run.</param>
    /// <param name="RetryPolicy">How often a failed run may be restarted automatically.</param>
    /// <param name="IgnoreWarnings">True when the caller accepts the warnings of the verification on purpose; an error always refuses.</param>
    /// <param name="OrchestratorEntryPkId">Receives the created entry's primary-key ID (field ID).</param>
    /// <returns>Guid. The SystemId of the orchestrator entry that was created (for Entry.* APIs).</returns>
    procedure CreateOrchestratorEntry(
        RecurringTemplateCode: Code[20];
        NotificationType: Enum "Notif. Type ori";
        NotificationRecipient: Text[2048];
        JobQueueCategoryCode: Code[10];
        EmitTelemetry: Boolean;
        RetryPolicy: Enum "Retry Policy ori";
        IgnoreWarnings: Boolean;
        var OrchestratorEntryPkId: Guid): Guid
    var
        Entry: Record "Scheduled Entry ori";
        Verify: Codeunit "Playbook Verify ori";
    begin
        Verify.AssertSafeToStart(Code, IgnoreWarnings);
        if FindOrchestratorEntry(Entry) then
            Error(AlreadyScheduledText());

        Entry.Init();
        Entry.ID := CreateGuid();
        Entry."Object Type to Run" := Entry."Object Type to Run"::Codeunit;
        Entry.Validate("Object ID to Run", Codeunit::"Playbook JQ Dispatcher ori");
        Entry."Record ID to Process" := RecordId();
        Entry."Related Record System Id" := SystemId;
        Entry.Description := Description;
        Entry.Validate("Recurring Template Code", RecurringTemplateCode);
        Entry."Notification Type" := NotificationType;
        Entry."Notification Recipient" := NotificationRecipient;
        Entry."Job Queue Category Code" := JobQueueCategoryCode;
        Entry."Emit Telemetry" := EmitTelemetry;
        Entry."Retry Policy" := RetryPolicy;
        Entry.Blocked := false;
        Entry."Earliest Start Date/Time" := CurrentDateTime();
        Entry.Insert(true);

        "Orchestrator Entry ID" := Entry.ID;
        Modify();
        OrchestratorEntryPkId := Entry.ID;
        exit(Entry.SystemId);
    end;

    /// <summary>
    /// Finds the orchestrator entry this playbook is scheduled with. An ID that points to a deleted entry is no schedule.
    /// </summary>
    /// <param name="Entry">Receives the entry, with its ID only.</param>
    /// <returns>True when the entry exists.</returns>
    internal procedure FindOrchestratorEntry(var Entry: Record "Scheduled Entry ori"): Boolean
    begin
        if IsNullGuid("Orchestrator Entry ID") then
            exit(false);
        Entry.SetLoadFields(ID);
        exit(Entry.Get("Orchestrator Entry ID"));
    end;

    /// <summary>The text of the refusal to schedule a playbook that already has an orchestrator entry.</summary>
    /// <returns>The translated text with the code of this playbook.</returns>
    internal procedure AlreadyScheduledText(): Text
    var
        AlreadyScheduledErr: Label 'Playbook %1 is already scheduled. Remove the existing orchestrator entry first.', Comment = '%1 = playbook code, is-IS=Keðja %1 er þegar tímasett. Fjarlægðu núverandi vinnsluraðarstjórafærslu fyrst.';
    begin
        exit(StrSubstNo(AlreadyScheduledErr, Code));
    end;

    /// <summary>
    /// Queues this playbook for a single background run with the defaults: no Job Queue category
    /// and a 60 second delay. Delegates to the three-parameter overload.
    /// </summary>
    /// <param name="RequestData">The initial request JSON handed to the run, or empty to use the playbook's own template.</param>
    /// <returns>Guid. The id of the Job Queue Entry that will run the playbook.</returns>
    procedure EnqueuePlaybook(RequestData: Text): Guid
    begin
        exit(EnqueuePlaybook(RequestData, '', 60));
    end;

    /// <summary>
    /// Queues this playbook for a single background run, letting the caller pick the Job Queue
    /// category and how long to wait before it starts. The request data is parked in a
    /// <c>JQ Parameter ori</c> row keyed by the Job Queue Entry id, which the dispatcher reads when
    /// the job fires; when no request data is given the playbook's own initial request template is
    /// used instead. A delay below 60 seconds is raised to 60.
    /// </summary>
    /// <param name="RequestData">The initial request JSON handed to the run, or empty to use the playbook's own template.</param>
    /// <param name="JobQueueCategoryCode">The Job Queue category to run under, or empty for none.</param>
    /// <param name="DelaySeconds">Seconds to wait before the earliest start. Values below 60 are raised to 60.</param>
    /// <returns>Guid. The id of the Job Queue Entry that will run the playbook.</returns>
    procedure EnqueuePlaybook(RequestData: Text; JobQueueCategoryCode: Code[10]; DelaySeconds: Integer): Guid
    begin
        exit(EnqueuePlaybook(RequestData, JobQueueCategoryCode, DelaySeconds, false));
    end;

    /// <summary>Queues this playbook and marks whether a step of another playbook has already filled in the request (#559).</summary>
    internal procedure EnqueuePlaybook(RequestData: Text; JobQueueCategoryCode: Code[10]; DelaySeconds: Integer; RequestFilledIn: Boolean): Guid
    var
        JQEntry: Record "Job Queue Entry";
        JQParameter: Record "JQ Parameter ori";
        EventChain: Codeunit "Playbook Event Chain ori";
    begin
        if DelaySeconds < 60 then
            DelaySeconds := 60;

        JQEntry.Init();
        JQEntry.ID := CreateGuid();
        JQEntry."Object Type to Run" := JQEntry."Object Type to Run"::Codeunit;
        JQEntry."Object ID to Run" := Codeunit::"Playbook JQ Dispatcher ori";
        JQEntry.Description := CopyStr(Description, 1, MaxStrLen(JQEntry.Description));
        JQEntry."Record ID to Process" := RecordId();
        JQEntry."Job Queue Category Code" := JobQueueCategoryCode;
        JQEntry."Recurring Job" := false;
        JQEntry."Earliest Start Date/Time" := CurrentDateTime() + (DelaySeconds * 1000);
        JQEntry.Insert(true);

        JQParameter.Init();
        JQParameter.ID := JQEntry.ID;
        JQParameter."Event Chain" := CopyStr(EventChain.CurrentAsText(), 1, MaxStrLen(JQParameter."Event Chain"));
        JQParameter."Language ID" := GlobalLanguage();
        if RequestData <> '' then begin
            JQParameter.SetRequestData(RequestData);
            JQParameter."Request Filled In" := RequestFilledIn;
        end;
        JQParameter.Insert(true);

        Codeunit.Run(Codeunit::"Job Queue - Enqueue", JQEntry);
        exit(JQEntry.ID);
    end;
}
