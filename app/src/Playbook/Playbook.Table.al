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
    begin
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
    /// Lists the steps of this playbook that are switched off (Disabled = true).
    /// </summary>
    /// <param name="StepNos">Receives the step numbers in ascending order.</param>
    /// <returns>The number of disabled steps.</returns>
    procedure GetDisabledStepNos(var StepNos: List of [Integer]): Integer
    var
        PlaybookStep: Record "Playbook Step ori";
    begin
        Clear(StepNos);
        PlaybookStep.SetRange("Playbook Code", Code);
        PlaybookStep.SetRange(Disabled, true);
        PlaybookStep.SetLoadFields("Playbook Code", "Step No.", Disabled);
        if PlaybookStep.FindSet() then
            repeat
                StepNos.Add(PlaybookStep."Step No.");
            until PlaybookStep.Next() = 0;
        exit(StepNos.Count());
    end;

    /// <summary>
    /// Deletes the disabled steps of this playbook with their conditions and Transform mappings (Delete(true) runs the
    /// step OnDelete). The runner skips a disabled step along its success path, so every Next Step edge that points at a
    /// deleted step is first re-pointed to that step's own success target, followed through a chain of deleted steps.
    /// Any other reference to a deleted step (Iterate Source Step No., Skip If Step Failed, Page Through Step No.,
    /// a request template, condition or Transform @N reference of an enabled step), a re-point that would loop and a
    /// disabled first step that jumps past the next step all block: one error lists every blocker and nothing changes.
    /// Run history is kept.
    /// </summary>
    /// <returns>The number of steps deleted; 0 when no step is disabled.</returns>
    procedure DeleteDisabledSteps(): Integer
    var
        PlaybookStep: Record "Playbook Step ori";
        DeletedNos: List of [Integer];
        DeletedNext: Dictionary of [Integer, Integer];
        NewSuccess: Dictionary of [Integer, Integer];
        NewFailure: Dictionary of [Integer, Integer];
        Blockers: List of [Text];
        StepNo: Integer;
        Target: Integer;
        FirstNo: Integer;
        LowestRemaining: Integer;
        BlockerText: Text;
        Blocker: Text;
    begin
        if GetDisabledStepNos(DeletedNos) = 0 then
            exit(0);

        PlaybookStep.SetRange("Playbook Code", Code);
        PlaybookStep.SetRange(Disabled, true);
        PlaybookStep.FindSet();
        repeat
            DeletedNext.Add(PlaybookStep."Step No.", PlaybookStep."Next Step No. (Success)");
        until PlaybookStep.Next() = 0;

        PlaybookStep.SetRange(Disabled, false);
        if PlaybookStep.FindSet() then
            repeat
                CheckStepReferences(PlaybookStep, DeletedNos, Blockers);
                if ResolveTarget(PlaybookStep."Step No.", PlaybookStep."Next Step No. (Success)", DeletedNext, Target) then begin
                    if Target <> PlaybookStep."Next Step No. (Success)" then
                        NewSuccess.Add(PlaybookStep."Step No.", Target);
                end else
                    Blockers.Add(StrSubstNo(LoopBlockerLbl, PlaybookStep."Step No.", PlaybookStep.FieldCaption("Next Step No. (Success)")));
                if ResolveTarget(PlaybookStep."Step No.", PlaybookStep."Next Step No. (Failure)", DeletedNext, Target) then begin
                    if Target <> PlaybookStep."Next Step No. (Failure)" then
                        NewFailure.Add(PlaybookStep."Step No.", Target);
                end else
                    Blockers.Add(StrSubstNo(LoopBlockerLbl, PlaybookStep."Step No.", PlaybookStep.FieldCaption("Next Step No. (Failure)")));
            until PlaybookStep.Next() = 0;

        // The run starts at the lowest step number. A disabled first step is skipped along its success path, so
        // deleting it must leave the run starting where it started.
        PlaybookStep.SetRange(Disabled);
        PlaybookStep.FindFirst();
        FirstNo := PlaybookStep."Step No.";
        if DeletedNext.ContainsKey(FirstNo) then begin
            PlaybookStep.SetRange(Disabled, false);
            if PlaybookStep.FindFirst() then
                LowestRemaining := PlaybookStep."Step No."
            else
                LowestRemaining := 0;
            if ResolveTarget(FirstNo, DeletedNext.Get(FirstNo), DeletedNext, Target) then begin
                if Target <> LowestRemaining then
                    Blockers.Add(StrSubstNo(FirstStepBlockerLbl, FirstNo, Target, LowestRemaining));
            end else
                Blockers.Add(StrSubstNo(LoopBlockerLbl, FirstNo, PlaybookStep.FieldCaption("Next Step No. (Success)")));
        end;

        if Blockers.Count() > 0 then begin
            foreach Blocker in Blockers do
                BlockerText += '' + Blocker;
            Error(BlockedErr, Code, Blockers.Count(), BlockerText);
        end;

        PlaybookStep.Reset();
        foreach StepNo in NewSuccess.Keys() do begin
            PlaybookStep.Get(Code, StepNo);
            PlaybookStep."Next Step No. (Success)" := NewSuccess.Get(StepNo);
            PlaybookStep.Modify(true);
        end;
        foreach StepNo in NewFailure.Keys() do begin
            PlaybookStep.Get(Code, StepNo);
            PlaybookStep."Next Step No. (Failure)" := NewFailure.Get(StepNo);
            PlaybookStep.Modify(true);
        end;
        foreach StepNo in DeletedNos do begin
            PlaybookStep.Get(Code, StepNo);
            PlaybookStep.Delete(true);
        end;
        exit(DeletedNos.Count());
    end;

    local procedure ResolveTarget(FromStepNo: Integer; Target: Integer; DeletedNext: Dictionary of [Integer, Integer]; var Resolved: Integer): Boolean
    var
        Hops: Integer;
    begin
        while (Target > 0) and DeletedNext.ContainsKey(Target) do begin
            Hops += 1;
            if Hops > DeletedNext.Count() then
                exit(false);
            Target := DeletedNext.Get(Target);
        end;
        Resolved := Target;
        exit((Target = 0) or (Target <> FromStepNo));
    end;

    local procedure CheckStepReferences(PlaybookStep: Record "Playbook Step ori"; DeletedNos: List of [Integer]; var Blockers: List of [Text])
    var
        PlaybookCondition: Record "Playbook Condition ori";
        PlaybookTransform: Record "Playbook Transform ori";
    begin
        if DeletedNos.Contains(PlaybookStep."Iterate Source Step No.") then
            Blockers.Add(StrSubstNo(FieldBlockerLbl, PlaybookStep."Step No.", PlaybookStep.FieldCaption("Iterate Source Step No."), PlaybookStep."Iterate Source Step No."));
        if DeletedNos.Contains(PlaybookStep."Skip If Step Failed") then
            Blockers.Add(StrSubstNo(FieldBlockerLbl, PlaybookStep."Step No.", PlaybookStep.FieldCaption("Skip If Step Failed"), PlaybookStep."Skip If Step Failed"));
        if DeletedNos.Contains(PlaybookStep."Page Through Step No.") then
            Blockers.Add(StrSubstNo(FieldBlockerLbl, PlaybookStep."Step No.", PlaybookStep.FieldCaption("Page Through Step No."), PlaybookStep."Page Through Step No."));
        CheckTextReferences(PlaybookStep."Step No.", PlaybookStep.FieldCaption("Request Template"), PlaybookStep.GetRequestTemplate(), DeletedNos, Blockers);
        CheckTextReferences(PlaybookStep."Step No.", PlaybookStep.FieldCaption("Iterate Array Path"), PlaybookStep."Iterate Array Path", DeletedNos, Blockers);

        PlaybookCondition.SetRange("Playbook Code", PlaybookStep."Playbook Code");
        PlaybookCondition.SetRange("Step No.", PlaybookStep."Step No.");
        if PlaybookCondition.FindSet() then
            repeat
                CheckTextReferences(PlaybookStep."Step No.", PlaybookCondition.FieldCaption(Path), PlaybookCondition.Path, DeletedNos, Blockers);
                CheckTextReferences(PlaybookStep."Step No.", PlaybookCondition.FieldCaption("Value"), PlaybookCondition."Value", DeletedNos, Blockers);
            until PlaybookCondition.Next() = 0;

        PlaybookTransform.SetRange("Playbook Code", PlaybookStep."Playbook Code");
        PlaybookTransform.SetRange("Step No.", PlaybookStep."Step No.");
        if PlaybookTransform.FindSet() then
            repeat
                CheckTextReferences(PlaybookStep."Step No.", PlaybookTransform.FieldCaption("Source Path"), PlaybookTransform."Source Path", DeletedNos, Blockers);
                CheckTextReferences(PlaybookStep."Step No.", PlaybookTransform.FieldCaption("Argument 1"), PlaybookTransform."Argument 1", DeletedNos, Blockers);
                CheckTextReferences(PlaybookStep."Step No.", PlaybookTransform.FieldCaption("Argument 2"), PlaybookTransform."Argument 2", DeletedNos, Blockers);
            until PlaybookTransform.Next() = 0;
    end;

    /// <summary>
    /// Finds @N, @N.path, @collect:N and @N,M,... references in the text and blocks on those naming a deleted step.
    /// </summary>
    local procedure CheckTextReferences(StepNo: Integer; FieldName: Text; Value: Text; DeletedNos: List of [Integer]; var Blockers: List of [Text])
    var
        Position: Integer;
    begin
        Position := 1;
        while Position <= StrLen(Value) do
            if (CharAt(Value, Position) = '@') and not IsWordChar(CharAt(Value, Position - 1)) then
                Position := CheckReferenceAt(StepNo, FieldName, Value, Position + 1, DeletedNos, Blockers)
            else
                Position += 1;
    end;

    /// <returns>The position after the reference that starts at DigitStart.</returns>
    local procedure CheckReferenceAt(StepNo: Integer; FieldName: Text; Value: Text; DigitStart: Integer; DeletedNos: List of [Integer]; var Blockers: List of [Text]): Integer
    var
        Position: Integer;
        ReferencedNo: Integer;
        BlockerMsg: Text;
        More: Boolean;
    begin
        if CopyStr(Value, DigitStart, 8) = 'collect:' then
            DigitStart += 8;
        repeat
            Position := DigitStart;
            while IsDigitChar(CharAt(Value, Position)) do
                Position += 1;
            if (Position > DigitStart) and (Position - DigitStart <= 9) and not IsWordChar(CharAt(Value, Position)) then begin
                Evaluate(ReferencedNo, CopyStr(Value, DigitStart, Position - DigitStart));
                if DeletedNos.Contains(ReferencedNo) then begin
                    BlockerMsg := StrSubstNo(FieldBlockerLbl, StepNo, FieldName, ReferencedNo);
                    if not Blockers.Contains(BlockerMsg) then
                        Blockers.Add(BlockerMsg);
                end;
            end;
            More := (CharAt(Value, Position) = ',') and IsDigitChar(CharAt(Value, Position + 1));
            DigitStart := Position + 1;
        until not More;
        exit(Position);
    end;

    /// <summary>One character of Value, or '' outside the text (AL does not short-circuit, so no CopyStr at 0).</summary>
    local procedure CharAt(Value: Text; Position: Integer): Text
    begin
        if (Position < 1) or (Position > StrLen(Value)) then
            exit('');
        exit(CopyStr(Value, Position, 1));
    end;

    local procedure IsDigitChar(Part: Text): Boolean
    begin
        exit((Part <> '') and (Part[1] >= '0') and (Part[1] <= '9'));
    end;

    local procedure IsWordChar(Part: Text): Boolean
    begin
        if Part = '' then
            exit(false);
        exit(((Part[1] >= '0') and (Part[1] <= '9')) or ((Part[1] >= 'a') and (Part[1] <= 'z')) or ((Part[1] >= 'A') and (Part[1] <= 'Z')) or (Part[1] = '_'));
    end;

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
        AlreadyScheduledErr: Label 'Playbook %1 is already scheduled. Remove the existing orchestrator entry first.', Comment = '%1 = playbook code, is-IS=Keðja %1 er þegar tímasett. Fjarlægðu núverandi vinnsluraðarstjórafærslu fyrst.';
    begin
        Verify.AssertSafeToStart(Code, IgnoreWarnings);
        if not IsNullGuid("Orchestrator Entry ID") then begin
            Entry.SetLoadFields(ID);
            if Entry.Get("Orchestrator Entry ID") then
                Error(AlreadyScheduledErr, Code);
        end;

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
    var
        JQEntry: Record "Job Queue Entry";
        JQParameter: Record "JQ Parameter ori";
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

        if RequestData <> '' then begin
            JQParameter.Init();
            JQParameter.ID := JQEntry.ID;
            JQParameter.SetRequestData(RequestData);
            JQParameter.Insert(true);
        end;

        Codeunit.Run(Codeunit::"Job Queue - Enqueue", JQEntry);
        exit(JQEntry.ID);
    end;

    var
        BlockedErr: Label 'Playbook %1 has %2 reference(s) that stop Delete Disabled Steps. Fix them first; nothing was deleted.%3', Comment = '%1 = playbook code, %2 = number of blockers, %3 = the blockers, one per line, is-IS=Keðja %1 er með %2 tilvísun(ir) sem stöðva eyðingu óvirkra skrefa. Lagaðu þær fyrst; engu var eytt.%3';
        FieldBlockerLbl: Label 'Step %1, %2, refers to disabled step %3.', Comment = '%1 = step no., %2 = field, %3 = disabled step no., is-IS=Skref %1, %2, vísar í óvirka skrefið %3.';
        LoopBlockerLbl: Label 'Step %1, %2, would loop back to itself or around deleted steps.', Comment = '%1 = step no., %2 = field, is-IS=Skref %1, %2, myndi lykkjast aftur á sig eða í kringum eytt skref.';
        FirstStepBlockerLbl: Label 'The first step %1 is disabled and continues at step %2, but the playbook would then start at step %3.', Comment = '%1 = first step, %2 = where it continues, %3 = lowest remaining step, is-IS=Fyrsta skrefið %1 er óvirkt og heldur áfram í skrefi %2, en keðjan myndi þá byrja í skrefi %3.';
}
