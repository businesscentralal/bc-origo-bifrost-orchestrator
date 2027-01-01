namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

/// <summary>
/// Validates effect contracts before Omit Commit dispatch, and holds the "Commit After Step" group rules (issue #288):
/// a commit group is a run of consecutive enabled steps where every step except the last has "Commit After Step" off;
/// the runner runs the group once per item inside one isolated scope and commits once after the last member.
/// </summary>
codeunit 10035554 "Playbook Effect Guard ori"
{
    Access = Internal;

    /// <summary>
    /// Allows only explicit read or write effects of types that do not commit; unknown contracts fail closed.
    /// A read or write type that can commit even under Omit Commit says so with the effect key "commits": true (issue #632).
    /// Orchestrator types that commit on their own execute path declare write since issue #257 (only posting is
    /// irreversible), so they are refused by their own list before the effect is read.
    /// </summary>
    procedure CheckOmitCommitAllowed(PlaybookCode: Code[20]; StepNo: Integer; MessageType: Enum "Message Type ori")
    var
        Contract: Interface "Msg Contract ori";
        Effect: JsonObject;
        EffectToken: JsonToken;
        EffectName: Text;
        TypeName: Text;
        TypeIndex: Integer;
    begin
        TypeIndex := MessageType.Ordinals().IndexOf(MessageType.AsInteger());
        if TypeIndex > 0 then
            TypeName := MessageType.Names().Get(TypeIndex)
        else
            TypeName := Format(MessageType.AsInteger(), 0, 9);

        if CommitsOnExecute(MessageType) then
            Error(OmitCommitCommitsErr, PlaybookCode, StepNo, TypeName);

        Contract := MessageType;
        if not Contract.GetEffect(Effect) then
            Error(OmitCommitNoContractErr, PlaybookCode, StepNo, TypeName);
        if not Effect.Get('effect', EffectToken) then
            Error(OmitCommitNoContractErr, PlaybookCode, StepNo, TypeName);
        if not EffectToken.IsValue() then
            Error(OmitCommitNoContractErr, PlaybookCode, StepNo, TypeName);
        if EffectToken.AsValue().IsNull() or EffectToken.AsValue().IsUndefined() then
            Error(OmitCommitNoContractErr, PlaybookCode, StepNo, TypeName);

        EffectName := EffectToken.AsValue().AsText();
        case EffectName of
            'read', 'write':
                case GetCommitsRefusal(Effect) of
                    'commits':
                        Error(OmitCommitCommitsErr, PlaybookCode, StepNo, TypeName);
                    'noContract':
                        Error(OmitCommitNoContractErr, PlaybookCode, StepNo, TypeName);
                    else
                        exit;
                end;
            'irreversible':
                Error(OmitCommitIrreversibleErr, PlaybookCode, StepNo, TypeName);
            else
                Error(OmitCommitNoContractErr, PlaybookCode, StepNo, TypeName);
        end;
    end;

    /// <summary>
    /// The Orchestrator types that commit on their own execute path, so a rollback chain cannot undo them. Kept
    /// here because their effect (write, or irreversible for Entry.Run and Report.Run) does not say that they commit.
    /// </summary>
    /// <param name="MessageType">The type a step dispatches.</param>
    /// <returns>True when the type commits on its execute path.</returns>
    procedure CommitsOnExecute(MessageType: Enum "Message Type ori"): Boolean
    begin
        exit(MessageType in [
            "Message Type ori"::"Orchestrator.Email.Send",
            "Message Type ori"::"Orchestrator.Telegram.Message",
            "Message Type ori"::"Purchase.Order.Send",
            "Message Type ori"::"Sales.Quote.Send",
            "Message Type ori"::"Sales.OrderConfirmation.Send",
            "Message Type ori"::"Orchestrator.Playbook.Run",
            "Message Type ori"::"Orchestrator.Workspace.Preview",
            "Message Type ori"::"Orchestrator.Entry.Register",
            "Message Type ori"::"Orchestrator.Entry.Restart",
            "Message Type ori"::"Orchestrator.Entry.Schedule",
            "Message Type ori"::"Orchestrator.Entry.Run",
            "Message Type ori"::"Orchestrator.Status.Restart",
            "Message Type ori"::"Orchestrator.Status.RestartIfNeeded",
            "Message Type ori"::"Orchestrator.Report.Run"]);
    end;

    /// <summary>
    /// Names why a type may not run under Omit Commit, without raising an error, for Verify and the commit-group refusal.
    /// </summary>
    /// <param name="MessageType">The type a step dispatches.</param>
    /// <returns>'commits' for a type that commits on its execute path or declares "commits": true, 'irreversible' for an irreversible effect, 'noContract' for a missing or unknown effect, and an empty text when the type may run under Omit Commit.</returns>
    procedure GetOmitCommitRefusal(MessageType: Enum "Message Type ori"): Text
    var
        Contract: Interface "Msg Contract ori";
        Effect: JsonObject;
        EffectToken: JsonToken;
    begin
        if CommitsOnExecute(MessageType) then
            exit('commits');
        if not MessageType.Ordinals().Contains(MessageType.AsInteger()) then
            exit('noContract');
        Contract := MessageType;
        if not Contract.GetEffect(Effect) then
            exit('noContract');
        if not Effect.Get('effect', EffectToken) then
            exit('noContract');
        if not EffectToken.IsValue() then
            exit('noContract');
        if EffectToken.AsValue().IsNull() or EffectToken.AsValue().IsUndefined() then
            exit('noContract');
        case EffectToken.AsValue().AsText() of
            'read', 'write':
                exit(GetCommitsRefusal(Effect));
            'irreversible':
                exit('irreversible');
        end;
        exit('noContract');
    end;

    /// <summary>
    /// Reads the optional effect key "commits" of a read or write type (issue #632): missing or false allows Omit
    /// Commit, true refuses it, and any other value is an invalid contract. An irreversible effect is decided before
    /// this key, because such a step always commits after itself.
    /// </summary>
    local procedure GetCommitsRefusal(Effect: JsonObject): Text
    var
        CommitsToken: JsonToken;
        CommitsJson: Text;
    begin
        if not Effect.Get('commits', CommitsToken) then
            exit('');
        // The JSON text, because AsBoolean also converts texts and numbers.
        CommitsToken.WriteTo(CommitsJson);
        case CommitsJson of
            'true':
                exit('commits');
            'false':
                exit('');
        end;
        exit('noContract');
    end;

    /// <summary>Checks every enabled Message step, including Check steps. Local Transform steps do not dispatch.</summary>
    procedure ValidateOmitCommitChain(PlaybookCode: Code[20])
    var
        PlaybookStep: Record "Playbook Step ori";
    begin
        PlaybookStep.SetRange("Playbook Code", PlaybookCode);
        PlaybookStep.SetRange(Disabled, false);
        // Transform runs locally and its Message Type is cleared, so it is not a dispatch contract.
        PlaybookStep.SetRange("Step Kind", PlaybookStep."Step Kind"::Message);
        PlaybookStep.SetLoadFields("Playbook Code", "Step No.", Disabled, "Step Kind", "Message Type");
        if PlaybookStep.FindSet() then
            repeat
                CheckOmitCommitAllowed(PlaybookCode, PlaybookStep."Step No.", PlaybookStep."Message Type");
            until PlaybookStep.Next() = 0;
    end;

    // ---- Commit After Step (issue #288): commit group rules, Verify findings and run-time refusals ----

    /// <summary>Turning "Commit After Step" off is checked against the step itself: only a Message step whose type may run under Omit Commit. An irreversible, self-committing or contract-less type must commit after itself.</summary>
    /// <param name="Step">The step on which "Commit After Step" is turned off.</param>
    procedure CheckFlagAllowed(Step: Record "Playbook Step ori")
    begin
        if Step."Step Kind" <> Step."Step Kind"::Message then
            Error(NotMessageMsg, Step."Step No.");
        CheckOmitCommitAllowed(Step."Playbook Code", Step."Step No.", Step."Message Type");
    end;

    /// <summary>
    /// True when the step starts or continues a commit group: "Commit After Step" is false and the step's message type is
    /// not irreversible. Gunnar 04.12.2026: an irreversible step always commits after itself, so a stored false on such a
    /// step (for example after its message type changed) is a Verify error and the runner commits after the step anyway.
    /// </summary>
    /// <param name="Step">The step to check.</param>
    /// <returns>True when the runner runs the step together with the next enabled step.</returns>
    procedure CommitsWithNext(Step: Record "Playbook Step ori"): Boolean
    begin
        if Step."Commit After Step" then
            exit(false);
        if Step."Step Kind" = Step."Step Kind"::Message then
            if GetOmitCommitRefusal(Step."Message Type") = 'irreversible' then
                exit(false);
        exit(true);
    end;

    /// <summary>
    /// Sets "Commit After Step" to true on every existing step (upgrade, Gunnar 04.12.2026), so no existing playbook
    /// changes behaviour: a field added to a table with rows does not take its InitValue on those rows.
    /// </summary>
    procedure SetCommitAfterStepOnExistingSteps()
    var
        Step: Record "Playbook Step ori";
    begin
        Step.SetRange("Commit After Step", false);
        if not Step.IsEmpty() then
            Step.ModifyAll("Commit After Step", true);
    end;

    /// <summary>Collects the members of the group that starts at a flagged step: the step itself and the next enabled steps by step number up to the first one without the flag.</summary>
    /// <param name="FirstStep">The flagged step that starts the group.</param>
    /// <param name="Members">Receives the step numbers in run order.</param>
    procedure GetMembers(FirstStep: Record "Playbook Step ori"; var Members: List of [Integer])
    var
        Step: Record "Playbook Step ori";
        NextStep: Record "Playbook Step ori";
    begin
        Clear(Members);
        Step := FirstStep;
        Members.Add(Step."Step No.");
        while CommitsWithNext(Step) and FindNextEnabledStep(Step, NextStep) do begin
            Members.Add(NextStep."Step No.");
            Step := NextStep;
        end;
    end;

    /// <summary>Returns the first problem of the group that starts at a flagged step, as the run-time refusal text; empty when the group may run.</summary>
    /// <param name="FirstStep">The flagged step that starts the group.</param>
    /// <returns>The refusal text, or an empty text.</returns>
    procedure GetRunRefusal(FirstStep: Record "Playbook Step ori"): Text
    var
        Step: Record "Playbook Step ori";
        Problems: JsonArray;
        Problem: JsonToken;
        Members: List of [Integer];
        StepNo: Integer;
        Index: Integer;
        MessageToken: JsonToken;
    begin
        GetMembers(FirstStep, Members);
        foreach StepNo in Members do
            if Step.Get(FirstStep."Playbook Code", StepNo) then
                if not Step."Commit After Step" then
                    CheckFlaggedStep(Step, Problems);
        CheckGroupRules(FirstStep, Problems);
        CheckRowValueReads(FirstStep."Playbook Code", Problems);
        CheckOdbcImportRules(FirstStep."Playbook Code", Problems);
        // Informational notes never refuse a run.
        for Index := Problems.Count() - 1 downto 0 do begin
            Problems.Get(Index, Problem);
            if GetText(Problem, 'severity') <> 'error' then
                Problems.RemoveAt(Index);
        end;
        if Problems.Count() = 0 then
            exit('');
        Problems.Get(0, Problem);
        Problem.AsObject().Get('message', MessageToken);
        // A run has no separate next step field, so the refusal of a type that commits carries it in the text.
        if GetText(Problem, 'code') = SelfCommittingCodeTok then
            exit(MessageToken.AsValue().AsText() + ' ' + GetText(Problem, 'nextStep'));
        exit(MessageToken.AsValue().AsText());
    end;

    /// <summary>Returns the first step inside a paged block that carries the flag, or 0. Groups inside paged blocks are not supported.</summary>
    /// <param name="PagedStep">The Paged step that opens the block.</param>
    /// <returns>The flagged step number, or 0.</returns>
    procedure FindFlagInPagedBlock(PagedStep: Record "Playbook Step ori"): Integer
    var
        Step: Record "Playbook Step ori";
    begin
        Step.SetRange("Playbook Code", PagedStep."Playbook Code");
        if PagedStep."Page Through Step No." > PagedStep."Step No." then
            Step.SetRange("Step No.", PagedStep."Step No.", PagedStep."Page Through Step No.")
        else
            Step.SetRange("Step No.", PagedStep."Step No.");
        Step.SetRange(Disabled, false);
        Step.SetRange("Commit After Step", false);
        Step.SetLoadFields("Step No.");
        if Step.FindFirst() then
            exit(Step."Step No.");
        exit(0);
    end;

    /// <summary>Adds every commit-group problem of the playbook as a Verify finding.</summary>
    /// <param name="PlaybookCode">The playbook to check.</param>
    /// <param name="Findings">Receives the findings.</param>
    procedure AddFindings(PlaybookCode: Code[20]; var Findings: JsonArray)
    var
        Step: Record "Playbook Step ori";
        ProblemStep: Record "Playbook Step ori";
        Verify: Codeunit "Playbook Verify ori";
        Problems: JsonArray;
        Problem: JsonToken;
    begin
        CheckRowValueReads(PlaybookCode, Problems);
        CheckOdbcImportRules(PlaybookCode, Problems);
        foreach Problem in Problems do begin
            ProblemStep.Get(PlaybookCode, GetInt(Problem, 'stepNo'));
            Verify.AddFinding(Findings, GetText(Problem, 'severity'), GetInt(Problem, 'stepNo'), GetText(Problem, 'code'),
                GetText(Problem, 'message'), GetText(Problem, 'nextStep'), ProblemStep.Disabled);
        end;
        AddCommittedCopyRunProblems(PlaybookCode, Findings);
        Step.SetRange("Playbook Code", PlaybookCode);
        Step.SetRange("Commit After Step", false);
        if Step.FindSet() then
            repeat
                Clear(Problems);
                CheckFlaggedStep(Step, Problems);
                if IsGroupStart(Step) then
                    CheckGroupRules(Step, Problems);
                foreach Problem in Problems do
                    Verify.AddFinding(Findings, GetText(Problem, 'severity'), GetInt(Problem, 'stepNo'), GetText(Problem, 'code'),
                        GetText(Problem, 'message'), GetText(Problem, 'nextStep'), Step.Disabled);
            until Step.Next() = 0;
    end;

    /// <summary>Checks a Copy Run with Commit After Step on: its routes, unless it ends a group (the group check covers it), and for a Data Exchange mapping its binding with no group members, as it is not in one transaction with the import.</summary>
    local procedure AddCommittedCopyRunProblems(PlaybookCode: Code[20]; var Findings: JsonArray)
    var
        Step: Record "Playbook Step ori";
        Verify: Codeunit "Playbook Verify ori";
        NoMembers: List of [Integer];
        Problems: JsonArray;
        Problem: JsonToken;
    begin
        Step.SetRange("Playbook Code", PlaybookCode);
        Step.SetRange("Commit After Step", true);
        Step.SetRange(Disabled, false);
        Step.SetRange("Step Kind", Step."Step Kind"::Message);
        Step.SetRange("Message Type", "Message Type ori"::"Orchestrator.CopyMapping.Run");
        if Step.FindSet() then
            repeat
                Clear(Problems);
                if IsGroupStart(Step) then
                    CheckRouterStep(Step, Step."Step No.", Problems);
                if IsDataExchCopyRun(Step) then
                    CheckCopyBinding(Step, 0, NoMembers, Problems);
                foreach Problem in Problems do
                    Verify.AddFinding(Findings, GetText(Problem, 'severity'), GetInt(Problem, 'stepNo'), GetText(Problem, 'code'),
                        GetText(Problem, 'message'), GetText(Problem, 'nextStep'), Step.Disabled);
            until Step.Next() = 0;
    end;

    /// <summary>The finding codes of this feature, in the order of the help table, so a test can compare them with the help text.</summary>
    /// <returns>The finding codes.</returns>
    procedure FindingCodes(): List of [Text]
    var
        Codes: List of [Text];
    begin
        Codes.Add(NotMessageCodeTok);
        Codes.Add(LastStepCodeTok);
        Codes.Add(ExplicitNextStepCodeTok);
        Codes.Add(IterationMismatchCodeTok);
        Codes.Add(IrreversibleCodeTok);
        Codes.Add(SelfCommittingCodeTok);
        Codes.Add(NoContractCodeTok);
        Codes.Add(PagedCodeTok);
        Codes.Add(ExternalNotLastCodeTok);
        Codes.Add(ExternalTwiceCodeTok);
        Codes.Add(ProcessTrueCodeTok);
        Codes.Add(CopyNotAtomicCodeTok);
        Codes.Add(ModeUnresolvedCodeTok);
        Codes.Add(EntryNotBoundCodeTok);
        Codes.Add(ImportNotInGroupCodeTok);
        Codes.Add(EntryNotDeletedCodeTok);
        Codes.Add(PreviewEnqueueCodeTok);
        Codes.Add(RowValueReadCodeTok);
        Codes.Add(OdbcNotStagedCodeTok);
        Codes.Add(OdbcNoTruncationGateCodeTok);
        Codes.Add(OdbcPagedCodeTok);
        Codes.Add(RouteTargetInvalidCodeTok);
        Codes.Add(RouteOverlapCodeTok);
        Codes.Add(StartConditionIgnoredCodeTok);
        exit(Codes);
    end;

    /// <summary>Checks one flagged step and the step that follows it (its next member).</summary>
    local procedure CheckFlaggedStep(Step: Record "Playbook Step ori"; var Problems: JsonArray)
    var
        NextStep: Record "Playbook Step ori";
    begin
        if Step."Step Kind" <> Step."Step Kind"::Message then
            AddProblem(Problems, Step."Step No.", NotMessageCodeTok, StrSubstNo(NotMessageMsg, Step."Step No."), StrSubstNo(NotMessageNextTxt, Step."Step No."));
        if IsInPagedBlock(Step) then
            AddProblem(Problems, Step."Step No.", PagedCodeTok, StrSubstNo(PagedMsg, Step."Step No."), StrSubstNo(PagedNextTxt, Step."Step No."));
        if (Step."Next Step No. (Success)" <> 0) or (Step."Next Step No. (Failure)" <> 0) then
            AddProblem(Problems, Step."Step No.", ExplicitNextStepCodeTok, StrSubstNo(ExplicitNextStepMsg, Step."Step No."), StrSubstNo(ExplicitNextStepNextTxt, Step."Step No."));
        CheckType(Step, Problems);

        if not FindNextEnabledStep(Step, NextStep) then begin
            AddProblem(Problems, Step."Step No.", LastStepCodeTok, StrSubstNo(LastStepMsg, Step."Step No."), StrSubstNo(LastStepNextTxt, Step."Step No."));
            exit;
        end;

        if NextStep."Step Kind" <> NextStep."Step Kind"::Message then
            AddProblem(Problems, NextStep."Step No.", NotMessageCodeTok, StrSubstNo(NotMessageMsg, NextStep."Step No."), StrSubstNo(NotMessageNextTxt, Step."Step No."));
        if (Step."Iterate Array Path" <> NextStep."Iterate Array Path") or
           (Step.IsForEach() and (Step."Iterate Source Step No." <> NextStep."Iterate Source Step No."))
        then
            AddProblem(Problems, NextStep."Step No.", IterationMismatchCodeTok, StrSubstNo(IterationMismatchMsg, Step."Step No.", NextStep."Step No."),
                StrSubstNo(IterationMismatchNextTxt, Step."Step No.", NextStep."Step No."));
        // The last member is dispatched under Omit Commit too; a flagged next step is checked as its own entry.
        if NextStep."Commit After Step" then begin
            if IsInPagedBlock(NextStep) then
                AddProblem(Problems, NextStep."Step No.", PagedCodeTok, StrSubstNo(PagedMsg, NextStep."Step No."), StrSubstNo(PagedNextTxt, Step."Step No."));
            CheckType(NextStep, Problems);
        end;
    end;

    // ---- Import chains (issue #361): atomic Copy Run, one external-effect member (last), no process:true ----

    /// <summary>True when the type is a Data Exchange import (DataExchange.Import.*, provided by the Attachments app, matched by name).</summary>
    /// <param name="MessageType">The type a step dispatches.</param>
    /// <returns>True for a Data Exchange import type.</returns>
    procedure IsDataExchangeImport(MessageType: Enum "Message Type ori"): Boolean
    begin
        exit(TypeNameOf(MessageType).StartsWith('DataExchange.Import.'));
    end;

    /// <summary>
    /// True when the step's type can act outside the Business Central transaction (storage write). Matched by name against
    /// fixed lists: the read-only Storage names are not external; any other Storage.* name fails closed as external.
    /// Storage.Upload.Commit is external when storageCode is a non-empty literal or unresolved.
    /// </summary>
    /// <param name="MessageType">The type.</param>
    /// <param name="Request">The request template, as far as it is a literal.</param>
    /// <param name="RequestKnown">False when the request is not a readable JSON object.</param>
    /// <returns>True for an external-effect type.</returns>
    procedure IsExternalEffect(MessageType: Enum "Message Type ori"; Request: JsonObject; RequestKnown: Boolean): Boolean
    var
        TypeName: Text;
        Token: JsonToken;
        Value: Text;
    begin
        TypeName := TypeNameOf(MessageType);
        if not TypeName.StartsWith('Storage.') then
            exit(false);
        if TypeName in ['Storage.Account.List', 'Storage.File.List', 'Storage.File.Get', 'Storage.File.Exists', 'Storage.Directory.List',
                        'Storage.Directory.Exists', 'Storage.Upload.Status', 'Storage.Attachment.ListForRecord'] then
            exit(false);
        if TypeName = 'Storage.Upload.Commit' then begin
            if not RequestKnown then
                exit(true);
            if not Request.Get('storageCode', Token) then
                exit(false);
            if not Token.IsValue() then
                exit(true);
            if Token.AsValue().IsNull() or Token.AsValue().IsUndefined() then
                exit(false);
            Value := Token.AsValue().AsText();
            exit(Value <> '');
        end;
        exit(true);
    end;

    /// <summary>Run-time check of a resolved request before the import handler runs: process true is refused (issue #361 AC6).</summary>
    /// <param name="StepNo">The step about to be dispatched.</param>
    /// <param name="MessageType">The type about to be dispatched.</param>
    /// <param name="Request">The resolved request.</param>
    procedure CheckResolvedImportRequest(StepNo: Integer; MessageType: Enum "Message Type ori"; Request: JsonObject)
    var
        Token: JsonToken;
    begin
        if not IsDataExchangeImport(MessageType) then
            exit;
        if Request.Get('process', Token) then
            if Token.IsValue() then
                if not Token.AsValue().IsNull() then
                    if ResolvedBool(Token.AsValue().AsText()) = 1 then
                        Error(ProcessTrueMsg, StepNo, TypeNameOf(MessageType));
    end;

    local procedure TypeNameOf(MessageType: Enum "Message Type ori"): Text
    var
        TypeIndex: Integer;
    begin
        TypeIndex := MessageType.Ordinals().IndexOf(MessageType.AsInteger());
        if TypeIndex > 0 then
            exit(MessageType.Names().Get(TypeIndex));
        exit('');
    end;

    /// <summary>1 = true, 2 = false, 0 = not a literal boolean (omitted, a reference or unreadable).</summary>
    local procedure ResolvedBool(Value: Text): Integer
    var
        Flag: Boolean;
    begin
        if Value.Contains('@') then
            exit(0);
        if not Evaluate(Flag, Value) then
            exit(0);
        if Flag then
            exit(1);
        exit(2);
    end;

    local procedure ReadRequest(Step: Record "Playbook Step ori"; var Request: JsonObject): Boolean
    var
        Text: Text;
    begin
        Text := Step.GetRequestTemplate();
        if Text = '' then
            exit(false);
        exit(Request.ReadFrom(Text));
    end;

    // ---- Lock answers (issue #612): which steps stay inside Business Central ----

    /// <summary>
    /// True when a step of this type stays inside Business Central. A closed list of exact names (ruling on #612), so
    /// every other type, also one added later, answers false. It judges the message type itself, not code that other
    /// extensions attach to table triggers. DataExchange.Import.Run is inside only when its resolved request is readable,
    /// names neither storageCode nor path and does not set process to true.
    /// </summary>
    /// <param name="MessageType">The type a step dispatches.</param>
    /// <param name="Request">The resolved request of the call.</param>
    /// <param name="RequestKnown">False when the request is not a readable JSON object.</param>
    /// <returns>True when the type is on the list.</returns>
    procedure IsInsideBusinessCentral(MessageType: Enum "Message Type ori"; Request: JsonObject; RequestKnown: Boolean): Boolean
    var
        TypeName: Text;
    begin
        TypeName := TypeNameOf(MessageType);
        if TypeName in ['Help.Tables.Get', 'Help.Fields.Get', 'Help.MessageTypes.Get', 'Help.Implementation.Get', 'Help.Permissions.Get',
                        'Help.NextLineNo.Get', 'Help.TableRelations.Get', 'Help.WhoAmI.Get', 'Help.PageUrl.Get', 'Help.Bifrost.Get',
                        'Help.Namespaces.Get', 'Help.Orchestrator.Get', 'Data.Records.Get', 'Data.Records.Set',
                        'Orchestrator.CopyMapping.Preview', 'Orchestrator.CopyMapping.Run', 'Orchestrator.CopyRun.Get',
                        'Orchestrator.Playbook.Verify']
        then
            exit(true);
        if TypeName <> 'DataExchange.Import.Run' then
            exit(false);
        exit(IsImportRequestInside(Request, RequestKnown));
    end;

    /// <summary>
    /// True when the resolved request of DataExchange.Import.Run reads no file through a storage connector and posts
    /// nothing: it is readable, names neither storageCode nor path and does not set process to true.
    /// </summary>
    /// <param name="Request">The resolved request.</param>
    /// <param name="RequestKnown">False when the request is not a readable JSON object.</param>
    /// <returns>True for a request that stays inside Business Central.</returns>
    internal procedure IsImportRequestInside(Request: JsonObject; RequestKnown: Boolean): Boolean
    var
        Token: JsonToken;
    begin
        if not RequestKnown then
            exit(false);
        if Request.Contains('storageCode') or Request.Contains('path') then
            exit(false);
        if not Request.Get('process', Token) then
            exit(true);
        if not Token.IsValue() then
            exit(false);
        if Token.AsValue().IsNull() then
            exit(true);
        exit(ResolvedBool(Token.AsValue().AsText()) = 2);
    end;

    /// <summary>True when the effect contract of the type says read. An unknown or missing contract answers false.</summary>
    /// <param name="MessageType">The type a step dispatches.</param>
    /// <returns>True for a type that only reads.</returns>
    procedure DeclaresReadOnly(MessageType: Enum "Message Type ori"): Boolean
    var
        Contract: Interface "Msg Contract ori";
        Effect: JsonObject;
        EffectToken: JsonToken;
    begin
        if not MessageType.Ordinals().Contains(MessageType.AsInteger()) then
            exit(false);
        Contract := MessageType;
        if not Contract.GetEffect(Effect) then
            exit(false);
        if not Effect.Get('effect', EffectToken) then
            exit(false);
        if not EffectToken.IsValue() then
            exit(false);
        if EffectToken.AsValue().IsNull() or EffectToken.AsValue().IsUndefined() then
            exit(false);
        exit(EffectToken.AsValue().AsText() = 'read');
    end;

    /// <summary>True when the request of a Copy Run is atomic for certain; false when it is not, or cannot be decided.</summary>
    /// <param name="Request">The resolved request.</param>
    /// <returns>True for an effectively atomic run.</returns>
    procedure IsAtomicCopyRequest(Request: JsonObject): Boolean
    begin
        exit(CopyRequestMode(Request) = 1);
    end;

    /// <summary>Effective mode of a Copy Run member: 1 atomic, 2 not atomic, 0 not decidable from literals.</summary>
    local procedure CopyRunMode(Step: Record "Playbook Step ori"): Integer
    var
        Request: JsonObject;
    begin
        if not ReadRequest(Step, Request) then
            exit(0);
        exit(CopyRequestMode(Request));
    end;

    local procedure CopyRequestMode(Request: JsonObject): Integer
    var
        Mapping: Record "Copy Table Mapping ori";
        MappingCheck: Codeunit "Copy Mapping Check ori";
        Token: JsonToken;
        Mode: Integer;
        CodeText: Text;
        MappingFound: Boolean;
    begin
        // Resolve the source before a literal atomic:false. Data Exchange is always atomic (#353/#355),
        // including when the request says false. A table source still lets the request override the mapping.
        if Request.Get('code', Token) then
            if Token.IsValue() then begin
                CodeText := Token.AsValue().AsText();
                if (CodeText <> '') and not CodeText.Contains('@') then begin
                    Mapping.SetLoadFields(Atomic, "Source Kind");
                    Mapping.SetRange(Code, CopyStr(CodeText, 1, MaxStrLen(Mapping.Code)));
                    MappingFound := Mapping.FindFirst();
                end;
            end;
        if MappingFound and MappingCheck.IsDataExch(Mapping) then
            exit(1);
        if Request.Get('atomic', Token) then
            if Token.IsValue() then
                if not Token.AsValue().IsNull() then begin
                    Mode := ResolvedBool(Token.AsValue().AsText());
                    if Mode = 0 then
                        exit(0);
                    exit(Mode);
                end;
        if not MappingFound then
            exit(0);
        if Mapping.Atomic then
            exit(1);
        exit(2);
    end;

    local procedure IsGroupStart(Step: Record "Playbook Step ori"): Boolean
    var
        Previous: Record "Playbook Step ori";
    begin
        Previous.SetRange("Playbook Code", Step."Playbook Code");
        Previous.SetFilter("Step No.", '<%1', Step."Step No.");
        Previous.SetRange(Disabled, false);
        if not Previous.FindLast() then
            exit(true);
        exit(not CommitsWithNext(Previous));
    end;

    /// <summary>The rules that look at the whole group: one external-effect member and it is last, no process true, Copy Run atomic.</summary>
    local procedure CheckGroupRules(FirstStep: Record "Playbook Step ori"; var Problems: JsonArray)
    var
        Step: Record "Playbook Step ori";
        Members: List of [Integer];
        Request: JsonObject;
        Token: JsonToken;
        StepNo: Integer;
        Position: Integer;
        ExternalCount: Integer;
        Mode: Integer;
        RequestKnown: Boolean;
        TypeName: Text;
    begin
        GetMembers(FirstStep, Members);
        CheckLaterStartConditions(FirstStep, Members, Problems);
        foreach StepNo in Members do begin
            Position += 1;
            if Step.Get(FirstStep."Playbook Code", StepNo) then
                if Step."Step Kind" = Step."Step Kind"::StopWithError then
                    AddProblem(Problems, StepNo, StopInGroupCodeTok, StrSubstNo(StopInGroupMsg, StepNo), StrSubstNo(StopInGroupNextTxt, StepNo))
                else
                if Step."Step Kind" = Step."Step Kind"::Message then begin
                    Clear(Request);
                    RequestKnown := ReadRequest(Step, Request);
                    TypeName := TypeNameOf(Step."Message Type");
                    if IsExternalEffect(Step."Message Type", Request, RequestKnown) then begin
                        ExternalCount += 1;
                        if ExternalCount > 1 then
                            AddProblem(Problems, StepNo, ExternalTwiceCodeTok, StrSubstNo(ExternalTwiceMsg, StepNo, TypeName), StrSubstNo(ExternalNextTxt, StepNo))
                        else
                            if Position < Members.Count() then
                                AddProblem(Problems, StepNo, ExternalNotLastCodeTok, StrSubstNo(ExternalNotLastMsg, StepNo, TypeName), StrSubstNo(ExternalNextTxt, StepNo));
                    end;
                    if IsDataExchangeImport(Step."Message Type") then
                        if RequestKnown and Request.Get('process', Token) and Token.IsValue() then begin
                            if not Token.AsValue().IsNull() then
                                case ResolvedBool(Token.AsValue().AsText()) of
                                    1:
                                        AddProblem(Problems, StepNo, ProcessTrueCodeTok, StrSubstNo(ProcessTrueMsg, StepNo, TypeName), StrSubstNo(ProcessNextTxt, StepNo));
                                    0:
                                        AddInfo(Problems, StepNo, ModeUnresolvedCodeTok, StrSubstNo(ProcessUnresolvedMsg, StepNo), StrSubstNo(ProcessNextTxt, StepNo));
                                end;
                        end else
                            if RequestKnown and Request.Get('process', Token) then
                                AddInfo(Problems, StepNo, ModeUnresolvedCodeTok, StrSubstNo(ProcessUnresolvedMsg, StepNo), StrSubstNo(ProcessNextTxt, StepNo));
                    if Step."Message Type" = "Message Type ori"::"Orchestrator.CopyMapping.Run" then begin
                        Mode := CopyRunMode(Step);
                        case Mode of
                            2:
                                AddProblem(Problems, StepNo, CopyNotAtomicCodeTok, StrSubstNo(CopyNotAtomicMsg, StepNo), StrSubstNo(CopyNextTxt, StepNo));
                            0:
                                AddInfo(Problems, StepNo, ModeUnresolvedCodeTok, StrSubstNo(CopyUnresolvedMsg, StepNo), StrSubstNo(CopyNextTxt, StepNo));
                        end;
                        CheckRouterStep(Step, StepNo, Problems);
                    end;
                end;
        end;
        CheckImportCopyRules(FirstStep, Members, Problems);
    end;

    /// <summary>#626: the runner reads Start conditions from the first member only, so they are reported as ignored on every later member. A disabled first step opens no group.</summary>
    local procedure CheckLaterStartConditions(FirstStep: Record "Playbook Step ori"; Members: List of [Integer]; var Problems: JsonArray)
    var
        Step: Record "Playbook Step ori";
        StepNo: Integer;
    begin
        if FirstStep.Disabled then
            exit;
        foreach StepNo in Members do
            if StepNo <> FirstStep."Step No." then
                if Step.Get(FirstStep."Playbook Code", StepNo) then
                    if Step.HasConditions("Playbook Cond. Type ori"::Start) then
                        AddWarning(Problems, StepNo, StartConditionIgnoredCodeTok, StrSubstNo(StartConditionIgnoredMsg, StepNo, FirstStep."Step No."),
                            StrSubstNo(StartConditionIgnoredNextTxt, StepNo, FirstStep."Step No."));
    end;

    // ---- Single-file import (issue #358): the import, the atomic Copy Run on its entry and the entry delete are one group ----

    /// <summary>#410: a Copy Run on a router mapping is verified with its routes: every target is eligible, and routes do not overlap where that can be told statically.</summary>
    local procedure CheckRouterStep(Step: Record "Playbook Step ori"; StepNo: Integer; var Problems: JsonArray)
    var
        Mapping: Record "Copy Table Mapping ori";
        RouteMgt: Codeunit "Copy Route Mgt ori";
        Request: JsonObject;
        Token: JsonToken;
        Findings: List of [Text];
        Finding: Text;
        CodeText: Text;
        Separator: Integer;
    begin
        if not ReadRequest(Step, Request) then
            exit;
        if not Request.Get('code', Token) then
            exit;
        if not Token.IsValue() then
            exit;
        CodeText := Token.AsValue().AsText();
        if (CodeText = '') or CodeText.Contains('@') then
            exit;
        Mapping.SetRange(Code, CopyStr(CodeText, 1, MaxStrLen(Mapping.Code)));
        if not Mapping.FindFirst() then
            exit;
        if not RouteMgt.HasRoutes(Mapping.ID) then
            exit;
        RouteMgt.VerifyRouter(Mapping, Findings);
        foreach Finding in Findings do begin
            Separator := StrPos(Finding, '|');
            AddProblem(Problems, StepNo, CopyStr(Finding, 1, Separator - 1), CopyStr(Finding, Separator + 1), StrSubstNo(RouteNextTxt, StepNo));
        end;
    end;

    /// <summary>True when the step is a Copy Run on a Data Exchange mapping (the mapping code is a literal that resolves).</summary>
    local procedure IsDataExchCopyRun(Step: Record "Playbook Step ori"): Boolean
    var
        Mapping: Record "Copy Table Mapping ori";
        MappingCheck: Codeunit "Copy Mapping Check ori";
        Request: JsonObject;
        Token: JsonToken;
        CodeText: Text;
    begin
        if (Step."Step Kind" <> Step."Step Kind"::Message) or (Step."Message Type" <> "Message Type ori"::"Orchestrator.CopyMapping.Run") then
            exit(false);
        if not ReadRequest(Step, Request) then
            exit(false);
        if not Request.Get('code', Token) then
            exit(false);
        if not Token.IsValue() then
            exit(false);
        CodeText := Token.AsValue().AsText();
        if CodeText.Contains('@') then
            exit(HasEntryNoFilter(Request));
        if CodeText = '' then
            exit(false);
        Mapping.SetLoadFields(Atomic, "Source Kind");
        Mapping.SetRange(Code, CopyStr(CodeText, 1, MaxStrLen(Mapping.Code)));
        if not Mapping.FindFirst() then
            exit(false);
        exit(MappingCheck.IsDataExch(Mapping));
    end;

    /// <summary>True when the request's sourceFilter names dataExchEntryNo: a mapping code built at run time is then treated as a Data Exchange mapping.</summary>
    local procedure HasEntryNoFilter(Request: JsonObject): Boolean
    var
        Token: JsonToken;
        FilterToken: JsonToken;
    begin
        if not Request.Get('sourceFilter', Token) then
            exit(false);
        if not Token.IsObject() then
            exit(false);
        exit(Token.AsObject().Get('dataExchEntryNo', FilterToken));
    end;

    /// <summary>True when the reference names the entryNo of the step: @N.entryNo or @N.@_iter.entryNo.</summary>
    local procedure NamesEntryNo(Value: Text): Boolean
    begin
        exit(Value.EndsWith('.entryNo'));
    end;

    /// <summary>The step number a reference such as @20.entryNo or @20.@_iter.entryNo points at; 0 when the value is not a step reference.</summary>
    local procedure ReferencedStepNo(Value: Text): Integer
    var
        StepNo: Integer;
        Digits: Text;
    begin
        if not Value.StartsWith('@') then
            exit(0);
        Digits := CopyStr(Value, 2);
        if Digits.IndexOf('.') <= 1 then
            exit(0);
        Digits := CopyStr(Digits, 1, Digits.IndexOf('.') - 1);
        if not Evaluate(StepNo, Digits) then
            exit(0);
        if Format(StepNo) <> Digits then
            exit(0);
        exit(StepNo);
    end;

    local procedure GetRequestValue(Request: JsonObject; Name: Text; var Value: Text): Boolean
    var
        Token: JsonToken;
    begin
        Value := '';
        if not Request.Get(Name, Token) then
            exit(false);
        if not Token.IsValue() then begin
            Value := '@';
            exit(true);
        end;
        if not Token.AsValue().IsNull() then
            Value := Token.AsValue().AsText();
        exit(true);
    end;

    /// <summary>Scope 2 (a)-(e) of issue #358: only for a group that holds a Copy Run on a Data Exchange mapping.</summary>
    local procedure CheckImportCopyRules(FirstStep: Record "Playbook Step ori"; Members: List of [Integer]; var Problems: JsonArray)
    var
        Step: Record "Playbook Step ori";
        StepNo: Integer;
        Position: Integer;
        HasExchCopy: Boolean;
        TypeName: Text;
    begin
        foreach StepNo in Members do
            if Step.Get(FirstStep."Playbook Code", StepNo) then
                if IsDataExchCopyRun(Step) then
                    HasExchCopy := true;
        if not HasExchCopy then
            exit;
        foreach StepNo in Members do begin
            Position += 1;
            if Step.Get(FirstStep."Playbook Code", StepNo) then
                if Step."Step Kind" = Step."Step Kind"::Message then begin
                    TypeName := TypeNameOf(Step."Message Type");
                    if TypeName in ['Orchestrator.CopyMapping.Preview', 'Orchestrator.CopyMapping.Enqueue'] then
                        AddProblem(Problems, StepNo, PreviewEnqueueCodeTok, StrSubstNo(PreviewEnqueueMsg, StepNo, TypeName), StrSubstNo(PreviewEnqueueNextTxt, StepNo));
                    if IsDataExchCopyRun(Step) then
                        CheckCopyBinding(Step, Position, Members, Problems);
                end;
        end;
    end;

    /// <summary>(a) the Copy Run and the import are one group, (b) the entry is bound to the import member, (c) the entry is deleted later in the group.</summary>
    local procedure CheckCopyBinding(CopyStep: Record "Playbook Step ori"; CopyPosition: Integer; Members: List of [Integer]; var Problems: JsonArray)
    var
        ImportStep: Record "Playbook Step ori";
        Request: JsonObject;
        Filter: JsonObject;
        Token: JsonToken;
        Value: Text;
        BoundNo: Integer;
        ImportPosition: Integer;
    begin
        if not ReadRequest(CopyStep, Request) then
            exit;
        if not Request.Get('sourceFilter', Token) or not Token.IsObject() then begin
            AddProblem(Problems, CopyStep."Step No.", EntryNotBoundCodeTok, StrSubstNo(EntryNotBoundMsg, CopyStep."Step No."), StrSubstNo(EntryNextTxt, CopyStep."Step No."));
            exit;
        end;
        Filter := Token.AsObject();
        if not GetRequestValue(Filter, 'dataExchEntryNo', Value) then begin
            AddProblem(Problems, CopyStep."Step No.", EntryNotBoundCodeTok, StrSubstNo(EntryNotBoundMsg, CopyStep."Step No."), StrSubstNo(EntryNextTxt, CopyStep."Step No."));
            exit;
        end;
        BoundNo := ReferencedStepNo(Value);
        if (BoundNo <> 0) and not NamesEntryNo(Value) then begin
            AddProblem(Problems, CopyStep."Step No.", EntryNotBoundCodeTok, StrSubstNo(EntryNotBoundMsg, CopyStep."Step No."), StrSubstNo(EntryNextTxt, CopyStep."Step No."));
            exit;
        end;
        if BoundNo = 0 then begin
            if Value.StartsWith('@') then
                AddInfo(Problems, CopyStep."Step No.", ModeUnresolvedCodeTok, StrSubstNo(EntryUnresolvedMsg, CopyStep."Step No."), StrSubstNo(EntryNextTxt, CopyStep."Step No."))
            else
                AddProblem(Problems, CopyStep."Step No.", EntryNotBoundCodeTok, StrSubstNo(EntryNotBoundMsg, CopyStep."Step No."), StrSubstNo(EntryNextTxt, CopyStep."Step No."));
            exit;
        end;
        ImportPosition := Members.IndexOf(BoundNo);
        if (ImportPosition = 0) or (ImportPosition >= CopyPosition) then begin
            AddProblem(Problems, CopyStep."Step No.", ImportNotInGroupCodeTok, StrSubstNo(ImportNotInGroupMsg, CopyStep."Step No.", BoundNo), StrSubstNo(ImportNotInGroupNextTxt, CopyStep."Step No.", BoundNo));
            exit;
        end;
        if not ImportStep.Get(CopyStep."Playbook Code", BoundNo) then
            exit;
        if not ((ImportStep."Step Kind" = ImportStep."Step Kind"::Message) and IsDataExchangeImport(ImportStep."Message Type")) then begin
            AddProblem(Problems, CopyStep."Step No.", EntryNotBoundCodeTok, StrSubstNo(EntryNotBoundMsg, CopyStep."Step No."), StrSubstNo(EntryNextTxt, CopyStep."Step No."));
            exit;
        end;
        if not HasLaterEntryDelete(CopyStep."Playbook Code", Members, CopyPosition, BoundNo) then
            AddProblem(Problems, CopyStep."Step No.", EntryNotDeletedCodeTok, StrSubstNo(EntryNotDeletedMsg, CopyStep."Step No.", BoundNo), StrSubstNo(EntryNotDeletedNextTxt, BoundNo));
    end;

    local procedure HasLaterEntryDelete(PlaybookCode: Code[20]; Members: List of [Integer]; CopyPosition: Integer; ImportStepNo: Integer): Boolean
    var
        Step: Record "Playbook Step ori";
        Request: JsonObject;
        Value: Text;
        Index: Integer;
    begin
        for Index := CopyPosition + 1 to Members.Count() do
            if Step.Get(PlaybookCode, Members.Get(Index)) then
                if (Step."Step Kind" = Step."Step Kind"::Message) and TypeNameOf(Step."Message Type").StartsWith('DataExchange.Entry.Delete') then
                    if ReadRequest(Step, Request) then
                        if GetRequestValue(Request, 'entryNo', Value) then
                            if (ReferencedStepNo(Value) = ImportStepNo) and NamesEntryNo(Value) then
                                exit(true);
        exit(false);
    end;

    /// <summary>
    /// (f) in a playbook with a Copy Run on a Data Exchange mapping no step reads row values back: error for DataExchange.Entry.Get and for
    /// Data.Records.Get of Data Exch. Field (name or 1221); info when the table is a run-time reference.
    /// </summary>
    local procedure CheckRowValueReads(PlaybookCode: Code[20]; var Problems: JsonArray)
    var
        Step: Record "Playbook Step ori";
        Request: JsonObject;
        Value: Text;
        TypeName: Text;
    begin
        if not HasDataExchCopyRun(PlaybookCode) then
            exit;
        Step.SetRange("Playbook Code", PlaybookCode);
        Step.SetRange(Disabled, false);
        Step.SetRange("Step Kind", Step."Step Kind"::Message);
        Step.FindSet();
        repeat
            TypeName := TypeNameOf(Step."Message Type");
            if TypeName.StartsWith('DataExchange.Entry.Get') then
                AddProblem(Problems, Step."Step No.", RowValueReadCodeTok, StrSubstNo(RowValueReadMsg, Step."Step No.", TypeName), StrSubstNo(RowValueReadNextTxt, Step."Step No."))
            else
                if TypeName = 'Data.Records.Get' then
                    if ReadRequest(Step, Request) then
                        if ReadTableKey(Request, Value) then
                            if (Value = '') or Value.StartsWith('@') then
                                AddInfo(Problems, Step."Step No.", ModeUnresolvedCodeTok, StrSubstNo(RowValueUnresolvedMsg, Step."Step No."), StrSubstNo(RowValueReadNextTxt, Step."Step No."))
                            else
                                if (Value.ToLower() = 'data exch. field') or (Value = '1221') then
                                    AddProblem(Problems, Step."Step No.", RowValueReadCodeTok, StrSubstNo(RowValueReadMsg, Step."Step No.", TypeName), StrSubstNo(RowValueReadNextTxt, Step."Step No."));
        until Step.Next() = 0;
    end;

    /// <summary>True when an enabled step of the playbook is a Copy Run on a Data Exchange mapping.</summary>
    local procedure HasDataExchCopyRun(PlaybookCode: Code[20]): Boolean
    var
        Step: Record "Playbook Step ori";
    begin
        Step.SetRange("Playbook Code", PlaybookCode);
        Step.SetRange(Disabled, false);
        Step.SetRange("Step Kind", Step."Step Kind"::Message);
        Step.SetRange("Message Type", "Message Type ori"::"Orchestrator.CopyMapping.Run");
        if Step.FindSet() then
            repeat
                if IsDataExchCopyRun(Step) then
                    exit(true);
            until Step.Next() = 0;
        exit(false);
    end;

    // ---- ODBC import (issue #359): the query result goes to Blob Staging, a truncated result never reaches the import, and the query is not paged ----

    /// <summary>True when the type is ODBC.Query.Run (provided by the ODBC app, matched by name).</summary>
    local procedure IsOdbcQueryRun(MessageType: Enum "Message Type ori"): Boolean
    begin
        exit(TypeNameOf(MessageType).StartsWith('ODBC.Query.Run'));
    end;

    /// <summary>
    /// Only for a playbook with a Copy Run on a Data Exchange mapping: every enabled ODBC.Query.Run stages its output and is outside a paged block,
    /// and the one whose stagingId an import reads has a gate on a truncated result. A value built at run time is informational.
    /// </summary>
    local procedure CheckOdbcImportRules(PlaybookCode: Code[20]; var Problems: JsonArray)
    var
        Step: Record "Playbook Step ori";
        Producers: List of [Integer];
        Raw: Text;
    begin
        if not HasDataExchCopyRun(PlaybookCode) then
            exit;
        GetImportStagingSteps(PlaybookCode, Producers);
        Step.SetRange("Playbook Code", PlaybookCode);
        Step.SetRange(Disabled, false);
        Step.SetRange("Step Kind", Step."Step Kind"::Message);
        if Step.FindSet() then
            repeat
                if IsOdbcQueryRun(Step."Message Type") then begin
                    Raw := GetRawRequestValue(Step, 'output');
                    if Raw <> '"staged"' then
                        if Raw.Contains('@') then
                            AddInfo(Problems, Step."Step No.", ModeUnresolvedCodeTok, StrSubstNo(OdbcUnresolvedMsg, Step."Step No.", 'output'), StrSubstNo(OdbcNotStagedNextTxt, Step."Step No."))
                        else
                            AddProblem(Problems, Step."Step No.", OdbcNotStagedCodeTok, StrSubstNo(OdbcNotStagedMsg, Step."Step No."), StrSubstNo(OdbcNotStagedNextTxt, Step."Step No."));
                    if Producers.Contains(Step."Step No.") then
                        CheckOdbcTruncationGate(Step, Problems);
                    if IsInPagedBlock(Step) then
                        AddProblem(Problems, Step."Step No.", OdbcPagedCodeTok, StrSubstNo(OdbcPagedMsg, Step."Step No."), StrSubstNo(OdbcPagedNextTxt, Step."Step No."));
                end;
            until Step.Next() = 0;
    end;

    /// <summary>The gate is failOnTruncate true in the request, or truncated Equals false in every OR group of the Success conditions.</summary>
    local procedure CheckOdbcTruncationGate(Step: Record "Playbook Step ori"; var Problems: JsonArray)
    var
        Raw: Text;
    begin
        Raw := GetRawRequestValue(Step, 'failOnTruncate');
        if (Raw = 'true') or HasNotTruncatedCondition(Step) then
            exit;
        if Raw.Contains('@') then
            AddInfo(Problems, Step."Step No.", ModeUnresolvedCodeTok, StrSubstNo(OdbcUnresolvedMsg, Step."Step No.", 'failOnTruncate'), StrSubstNo(OdbcNoTruncationGateNextTxt, Step."Step No."))
        else
            AddProblem(Problems, Step."Step No.", OdbcNoTruncationGateCodeTok, StrSubstNo(OdbcNoTruncationGateMsg, Step."Step No."), StrSubstNo(OdbcNoTruncationGateNextTxt, Step."Step No."));
    end;

    /// <summary>True when every group of the step's Success conditions holds truncated Equals false: the groups are ORed, so one group without it lets a truncated result through.</summary>
    local procedure HasNotTruncatedCondition(Step: Record "Playbook Step ori"): Boolean
    var
        Condition: Record "Playbook Condition ori";
        CurrentGroup: Integer;
        GroupHasGate: Boolean;
    begin
        Condition.FilterForStep(Step."Playbook Code", Step."Step No.", "Playbook Cond. Type ori"::Success);
        if not Condition.FindSet() then
            exit(false);
        CurrentGroup := Condition."Group No.";
        repeat
            if Condition."Group No." <> CurrentGroup then begin
                if not GroupHasGate then
                    exit(false);
                CurrentGroup := Condition."Group No.";
                GroupHasGate := false;
            end;
            if (Condition.Path = 'truncated') and (Condition.Operator = Condition.Operator::Equals) and (Condition."Value" = 'false') then
                GroupHasGate := true;
        until Condition.Next() = 0;
        exit(GroupHasGate);
    end;

    /// <summary>The steps whose response an enabled DataExchange.Import.* step reads its stagingId from.</summary>
    local procedure GetImportStagingSteps(PlaybookCode: Code[20]; var Producers: List of [Integer])
    var
        Step: Record "Playbook Step ori";
        Request: JsonObject;
        Value: Text;
        ProducerNo: Integer;
    begin
        Step.SetRange("Playbook Code", PlaybookCode);
        Step.SetRange(Disabled, false);
        Step.SetRange("Step Kind", Step."Step Kind"::Message);
        if Step.FindSet() then
            repeat
                if IsDataExchangeImport(Step."Message Type") then begin
                    Clear(Request);
                    if ReadRequest(Step, Request) then
                        if GetRequestValue(Request, 'stagingId', Value) then begin
                            ProducerNo := ReferencedStepNo(Value);
                            if (ProducerNo <> 0) and not Producers.Contains(ProducerNo) then
                                Producers.Add(ProducerNo);
                        end;
                end;
            until Step.Next() = 0;
    end;

    /// <summary>The JSON text of one request value, so a string and a boolean stay apart; empty when it is absent. A template that is not a JSON object as it stands is returned whole.</summary>
    local procedure GetRawRequestValue(Step: Record "Playbook Step ori"; Name: Text): Text
    var
        Request: JsonObject;
        Token: JsonToken;
        Raw: Text;
    begin
        if not ReadRequest(Step, Request) then
            exit(Step.GetRequestTemplate());
        if Request.Get(Name, Token) then
            Token.WriteTo(Raw);
        exit(Raw);
    end;

    /// <summary>Reads the table of a Data.Records.Get request from whichever supported key is present: tableName, tableNumber, tableId or table.</summary>
    local procedure ReadTableKey(Request: JsonObject; var Value: Text): Boolean
    begin
        // AL evaluates every operand of "or", so each key is tried on its own: the first one present wins.
        if GetRequestValue(Request, 'tableName', Value) then
            exit(true);
        if GetRequestValue(Request, 'tableNumber', Value) then
            exit(true);
        if GetRequestValue(Request, 'tableId', Value) then
            exit(true);
        if GetRequestValue(Request, 'tableNo', Value) then
            exit(true);
        exit(GetRequestValue(Request, 'table', Value));
    end;

    local procedure AddInfo(var Problems: JsonArray; StepNo: Integer; FindingCode: Text; MessageText: Text; NextStepText: Text)
    var
        Problem: JsonObject;
    begin
        Problem.Add('severity', 'info');
        Problem.Add('stepNo', StepNo);
        Problem.Add('code', FindingCode);
        Problem.Add('message', MessageText);
        Problem.Add('nextStep', NextStepText);
        Problems.Add(Problem);
    end;

    /// <summary>Adds a problem that Verify reports as a warning; the run itself is never refused for it.</summary>
    local procedure AddWarning(var Problems: JsonArray; StepNo: Integer; FindingCode: Text; MessageText: Text; NextStepText: Text)
    var
        Problem: JsonObject;
    begin
        Problem.Add('severity', 'warning');
        Problem.Add('stepNo', StepNo);
        Problem.Add('code', FindingCode);
        Problem.Add('message', MessageText);
        Problem.Add('nextStep', NextStepText);
        Problems.Add(Problem);
    end;

    local procedure CheckType(Step: Record "Playbook Step ori"; var Problems: JsonArray)
    var
        TypeName: Text;
    begin
        if Step."Step Kind" <> Step."Step Kind"::Message then
            exit;
        TypeName := Format(Step."Message Type");
        case GetOmitCommitRefusal(Step."Message Type") of
            'commits':
                AddProblem(Problems, Step."Step No.", SelfCommittingCodeTok, StrSubstNo(SelfCommittingMsg, Step."Step No.", TypeName), StrSubstNo(TypeNextTxt, Step."Step No."));
            'irreversible':
                AddProblem(Problems, Step."Step No.", IrreversibleCodeTok, StrSubstNo(IrreversibleMsg, Step."Step No.", TypeName), StrSubstNo(TypeNextTxt, Step."Step No."));
            'noContract':
                AddProblem(Problems, Step."Step No.", NoContractCodeTok, StrSubstNo(NoContractMsg, Step."Step No.", TypeName), StrSubstNo(TypeNextTxt, Step."Step No."));
        end;
    end;

    local procedure IsInPagedBlock(Step: Record "Playbook Step ori"): Boolean
    var
        PagedStep: Record "Playbook Step ori";
    begin
        if Step.Paged then
            exit(true);
        PagedStep.SetRange("Playbook Code", Step."Playbook Code");
        PagedStep.SetFilter("Step No.", '<%1', Step."Step No.");
        PagedStep.SetRange(Paged, true);
        PagedStep.SetFilter("Page Through Step No.", '>=%1', Step."Step No.");
        exit(not PagedStep.IsEmpty());
    end;

    local procedure FindNextEnabledStep(Step: Record "Playbook Step ori"; var NextStep: Record "Playbook Step ori"): Boolean
    begin
        NextStep.Reset();
        NextStep.SetRange("Playbook Code", Step."Playbook Code");
        NextStep.SetFilter("Step No.", '>%1', Step."Step No.");
        NextStep.SetRange(Disabled, false);
        exit(NextStep.FindFirst());
    end;

    local procedure AddProblem(var Problems: JsonArray; StepNo: Integer; FindingCode: Text; MessageText: Text; NextStepText: Text)
    var
        Problem: JsonObject;
    begin
        Problem.Add('severity', 'error');
        Problem.Add('stepNo', StepNo);
        Problem.Add('code', FindingCode);
        Problem.Add('message', MessageText);
        Problem.Add('nextStep', NextStepText);
        Problems.Add(Problem);
    end;

    local procedure GetText(Problem: JsonToken; Name: Text): Text
    var
        Token: JsonToken;
    begin
        Problem.AsObject().Get(Name, Token);
        exit(Token.AsValue().AsText());
    end;

    local procedure GetInt(Problem: JsonToken; Name: Text): Integer
    var
        Token: JsonToken;
    begin
        Problem.AsObject().Get(Name, Token);
        exit(Token.AsValue().AsInteger());
    end;

    var
        OmitCommitIrreversibleErr: Label 'Playbook %1 step %2 cannot run %3 under Omit Commit: its contract declares effect irreversible, so it cannot be rolled back with the chain.', Comment = '%1 = playbook code, %2 = step no, %3 = message type, is-IS=Skref %2 í keðjunni %1 getur ekki keyrt %3 með Omit Commit: samningur þess lýsir áhrifum sem ekki er hægt að afturkalla og því er ekki hægt að bakka því með keðjunni.';
        OmitCommitCommitsErr: Label 'Playbook %1 step %2 cannot run %3 in a Commit After Step group: the type commits when it runs, so it cannot be rolled back with the group. Turn Commit After Step on for step %2 and for the step before it.', Comment = '%1 = playbook code, %2 = step no, %3 = message type, is-IS=Skref %2 í keðjunni %1 getur ekki keyrt %3 í bókunarhópi: tegundin bókar þegar hún keyrir og því er ekki hægt að bakka henni með hópnum. Kveiktu á Bóka eftir skref í skrefi %2 og í skrefinu á undan.';
        OmitCommitNoContractErr: Label 'Playbook %1 step %2 cannot run %3 under Omit Commit: the type declares no effect contract, so it is treated as not safe to roll back.', Comment = '%1 = playbook code, %2 = step no, %3 = message type, is-IS=Skref %2 í keðjunni %1 getur ekki keyrt %3 með Omit Commit: tegundin lýsir ekki yfir neinum áhrifasamningi og því er ekki talið öruggt að bakka henni.';
        ExternalNotLastCodeTok: Label 'CommitGroupExternalNotLast', Locked = true;
        ExternalTwiceCodeTok: Label 'CommitGroupExternalTwice', Locked = true;
        ProcessTrueCodeTok: Label 'CommitGroupProcessTrue', Locked = true;
        CopyNotAtomicCodeTok: Label 'CommitGroupCopyNotAtomic', Locked = true;
        ModeUnresolvedCodeTok: Label 'CommitGroupModeUnresolved', Locked = true;
        ExternalNotLastMsg: Label 'Step %1 runs %2, which acts outside Business Central, but it is not the last member of the commit group. A later failure would roll Business Central back and leave the external change in place.', Comment = '%1 = step no, %2 = message type, is-IS=Skref %1 keyrir %2, sem hefur áhrif utan Business Central, en er ekki síðasti liður bókunarhópsins. Síðari villa myndi afturkalla Business Central en skilja ytri breytinguna eftir.';
        ExternalTwiceMsg: Label 'Step %1 runs %2, which acts outside Business Central, but the commit group already has an external-effect member. Only one is allowed, and it must be last.', Comment = '%1 = step no, %2 = message type, is-IS=Skref %1 keyrir %2, sem hefur áhrif utan Business Central, en bókunarhópurinn er þegar með ytri lið. Aðeins einn er leyfður og hann verður að vera síðastur.';
        ExternalNextTxt: Label 'Move the external step %1 to the end of the group, keep only one such step, or take it out of the group.', Comment = '%1 = step no, is-IS=Færðu ytra skrefið %1 aftast í hópinn, hafðu aðeins eitt slíkt skref eða taktu það úr hópnum.';
        ProcessTrueMsg: Label 'Step %1: %2 with process true commits inside the import and cannot run in a commit group. Send process false or leave it out.', Comment = '%1 = step no, %2 = message type, is-IS=Skref %1: %2 með process true bókar í innlestrinum og getur ekki keyrt í bókunarhópi. Sendu process false eða slepptu því.';
        ProcessUnresolvedMsg: Label 'Step %1: process of the import is built at run time, so Verify cannot tell if it is true. The runner refuses process true before the import runs.', Comment = '%1 = step no, is-IS=Skref %1: process innlestrarins er byggt upp við keyrslu, svo Verify getur ekki sagt hvort það er true. Keyrslan hafnar process true áður en innlestur hefst.';
        ProcessNextTxt: Label 'Step %1: send process false, or leave it out.', Comment = '%1 = step no, is-IS=Skref %1: sendu process false eða slepptu því.';
        CopyNotAtomicMsg: Label 'Step %1 runs Copy Run that is not atomic, inside a commit group. Only an atomic run can be rolled back with the group.', Comment = '%1 = step no, is-IS=Skref %1 keyrir Copy Run sem er ekki atomic í bókunarhópi. Aðeins atomic keyrsla er afturkölluð með hópnum.';
        CopyUnresolvedMsg: Label 'Step %1: Copy Run is built at run time, so Verify cannot tell if it is atomic. The run refuses a non-atomic run before it writes.', Comment = '%1 = step no, is-IS=Skref %1: Copy Run er byggt upp við keyrslu, svo Verify getur ekki sagt hvort það er atomic. Keyrslan hafnar ekki-atomic keyrslu áður en hún skrifar.';
        CopyNextTxt: Label 'Step %1: set atomic true on the request or on the mapping, or use a Data Exchange source.', Comment = '%1 = step no, is-IS=Skref %1: stilltu atomic true á beiðninni eða vörpuninni, eða notaðu Data Exchange upprunann.';
        EntryNotBoundCodeTok: Label 'CommitGroupEntryNotBound', Locked = true;
        ImportNotInGroupCodeTok: Label 'CommitGroupImportNotInGroup', Locked = true;
        EntryNotDeletedCodeTok: Label 'CommitGroupEntryNotDeleted', Locked = true;
        PreviewEnqueueCodeTok: Label 'CommitGroupPreviewEnqueue', Locked = true;
        RouteTargetInvalidCodeTok: Label 'CopyRouteTargetInvalid', Locked = true;
        RouteOverlapCodeTok: Label 'CopyRouteOverlap', Locked = true;
        RouteNextTxt: Label 'Step %1: fix the routes of the router mapping (targets, conditions), then Verify again.', Comment = '%1 = step no, is-IS=Skref %1: lagaðu leiðir leiðarvörpunarinnar (skotmörk, skilyrði) og sannreyndu aftur.';
        RowValueReadCodeTok: Label 'CommitGroupRowValueRead', Locked = true;
        EntryNotBoundMsg: Label 'Step %1: Copy Run on a Data Exchange mapping has a fixed dataExchEntryNo. It must be bound to the entryNo of the import step in the same commit group.', Comment = '%1 = step no, is-IS=Skref %1: Copy Run á gagnaskiptavörpun er með fast dataExchEntryNo. Það þarf að vera tengt við entryNo innlestrarskrefsins í sama bókunarhópi.';
        EntryUnresolvedMsg: Label 'Step %1: dataExchEntryNo of the Copy Run is built at run time, so Verify cannot tell if it is bound to the import step of this group.', Comment = '%1 = step no, is-IS=Skref %1: dataExchEntryNo í Copy Run er byggt upp við keyrslu, svo Verify getur ekki sagt hvort það er tengt við innlestrarskref þessa hóps.';
        EntryNextTxt: Label 'Step %1: set sourceFilter.dataExchEntryNo to @N.entryNo, where N is the import step, and list entryNo in the Result Log Paths of that step.', Comment = '%1 = step no, is-IS=Skref %1: stilltu sourceFilter.dataExchEntryNo á @N.entryNo, þar sem N er innlestrarskrefið, og settu entryNo í Result Log Paths þess skrefs.';
        ImportNotInGroupMsg: Label 'Step %1: Copy Run reads the entry of step %2, but step %2 is not an earlier member of the same commit group. Only the last member of a group has Commit After Step on, so the import, the copy and the entry delete commit together or not at all.', Comment = '%1 = step no, %2 = import step no, is-IS=Skref %1: Copy Run les færslu skrefs %2, en skref %2 er ekki fyrri liður í sama bókunarhópi. Aðeins síðasti liður hóps er með Bóka eftir skref, svo innlestur, afritun og eyðing færslunnar bókast saman eða alls ekki.';
        ImportNotInGroupNextTxt: Label 'Step %1: put step %2 and the copy in one group: Commit After Step off on every member except the last.', Comment = '%1 = copy step no, %2 = import step no, is-IS=Skref %1: settu skref %2 og afritunina í einn hóp: slökkt á Bóka eftir skref í öllum liðum nema þeim síðasta.';
        EntryNotDeletedMsg: Label 'Step %1: no later member of the group runs DataExchange.Entry.Delete with entryNo bound to the entry of step %2. The entry would stay after a successful copy.', Comment = '%1 = step no, %2 = import step no, is-IS=Skref %1: enginn síðari liður hópsins keyrir DataExchange.Entry.Delete með entryNo tengt við færslu skrefs %2. Færslan yrði eftir eftir árangursríka afritun.';
        EntryNotDeletedNextTxt: Label 'Add DataExchange.Entry.Delete with entryNo @%1.entryNo as a member after the Copy Run, inside the same group.', Comment = '%1 = import step no, is-IS=Bættu við DataExchange.Entry.Delete með entryNo @%1.entryNo sem lið á eftir Copy Run, í sama hópi.';
        PreviewEnqueueMsg: Label 'Step %1 runs %2 in a commit group with a Copy Run on a Data Exchange mapping. It needs its own transaction and cannot run in the group.', Comment = '%1 = step no, %2 = message type, is-IS=Skref %1 keyrir %2 í bókunarhópi með Copy Run á gagnaskiptavörpun. Það þarf eigin færslu og getur ekki keyrt í hópnum.';
        PreviewEnqueueNextTxt: Label 'Take step %1 out of the group. The atomic Copy Run checks every row before it writes.', Comment = '%1 = step no, is-IS=Taktu skref %1 úr hópnum. Atomic Copy Run athugar allar línur áður en það skrifar.';
        RowValueReadMsg: Label 'Step %1 runs %2, which returns imported row values. Playbook workspace and step log store responses, so the values would be persisted.', Comment = '%1 = step no, %2 = message type, is-IS=Skref %1 keyrir %2, sem skilar innfluttum línugildum. Vinnusvæði og skrefaskrá geyma svör, svo gildin yrðu varðveitt.';
        RowValueUnresolvedMsg: Label 'Step %1: the table of Data.Records.Get is built at run time, so Verify cannot tell if it reads Data Exch. Field row values.', Comment = '%1 = step no, is-IS=Skref %1: tafla Data.Records.Get er byggð upp við keyrslu, svo Verify getur ekki sagt hvort það les línugildi úr Data Exch. Field.';
        RowValueReadNextTxt: Label 'Step %1: remove the step. Read counts from the import and the Copy Run response instead.', Comment = '%1 = step no, is-IS=Skref %1: fjarlægðu skrefið. Lestu fjölda úr svari innlestrar og Copy Run í staðinn.';
        OdbcNotStagedCodeTok: Label 'CommitGroupOdbcNotStaged', Locked = true;
        OdbcNoTruncationGateCodeTok: Label 'CommitGroupOdbcNoTruncationGate', Locked = true;
        OdbcPagedCodeTok: Label 'CommitGroupOdbcPaged', Locked = true;
        OdbcNotStagedMsg: Label 'Step %1 runs ODBC.Query.Run without output staged, so the response returns the rows. Playbook workspace and step log store responses, so the values would be persisted.', Comment = '%1 = step no, is-IS=Skref %1 keyrir ODBC.Query.Run án output staged, svo svarið skilar línunum. Vinnusvæði og skrefaskrá geyma svör, svo gildin yrðu varðveitt.';
        OdbcNotStagedNextTxt: Label 'Step %1: set output to staged and pass the stagingId to the import step.', Comment = '%1 = step no, is-IS=Skref %1: stilltu output á staged og sendu stagingId í innlestrarskrefið.';
        OdbcNoTruncationGateMsg: Label 'Step %1: the import reads the result of ODBC.Query.Run, but nothing stops a truncated result. A partial import would look complete.', Comment = '%1 = step no, is-IS=Skref %1: innlesturinn les niðurstöðu ODBC.Query.Run en ekkert stöðvar stytta niðurstöðu. Innlestur að hluta liti út eins og hann væri heill.';
        OdbcNoTruncationGateNextTxt: Label 'Step %1: set failOnTruncate to true, or add the Success condition truncated Equals false to every condition group.', Comment = '%1 = step no, is-IS=Skref %1: stilltu failOnTruncate á true eða bættu árangursskilyrðinu truncated Equals false við hvern skilyrðahóp.';
        OdbcPagedMsg: Label 'Step %1 runs ODBC.Query.Run inside a paged block. The query cannot page, so every page would read the same rows.', Comment = '%1 = step no, is-IS=Skref %1 keyrir ODBC.Query.Run innan síðaðrar blokkar. Fyrirspurnin styður ekki síðuskiptingu, svo hver síða læsi sömu línurnar.';
        OdbcPagedNextTxt: Label 'Move step %1 out of the paged block. Narrow the SELECT when the result is too large for one call.', Comment = '%1 = step no, is-IS=Færðu skref %1 út úr síðuðu blokkinni. Þrengdu SELECT-setninguna ef niðurstaðan er of stór fyrir eitt kall.';
        OdbcUnresolvedMsg: Label 'Step %1: %2 of ODBC.Query.Run is built at run time, so Verify cannot tell its value.', Comment = '%1 = step no, %2 = request parameter, is-IS=Skref %1: %2 í ODBC.Query.Run er byggt upp við keyrslu, svo Verify getur ekki sagt til um gildið.';
        NotMessageCodeTok: Label 'CommitGroupNotMessage', Locked = true;
        LastStepCodeTok: Label 'CommitGroupLastStep', Locked = true;
        StartConditionIgnoredCodeTok: Label 'CommitGroupStartConditionIgnored', Locked = true;
        StartConditionIgnoredMsg: Label 'Step %1 has Start conditions, but it is a later member of the commit group that starts at step %2. They are ignored: only the Start conditions of step %2 decide whether the group starts.', Comment = '%1 = step no of the later member, %2 = step no of the first member, is-IS=Skref %1 er með upphafsskilyrði en er síðara skref í bókunarhópnum sem byrjar í skrefi %2. Þau eru hunsuð: aðeins upphafsskilyrði í skrefi %2 ráða því hvort hópurinn fer af stað.';
        StartConditionIgnoredNextTxt: Label 'Move the Start conditions to step %2 if they should decide for the whole group. When they do not hold, the group is skipped and the run ends there. Or take step %1 out of the group: on the enabled step before it, turn Commit After Step on and set Next Step No. (Success) to %1. If step %1 then fails, the steps before it are no longer rolled back.', Comment = '%1 = step no of the later member, %2 = step no of the first member, is-IS=Færðu upphafsskilyrðin í skref %2 ef þau eiga að gilda fyrir allan hópinn. Ef þau standast ekki er hópnum sleppt og keyrslunni lýkur þar. Eða taktu skref %1 úr hópnum: í virka skrefinu á undan skaltu kveikja á Bóka eftir skref og stilla Næsta skref (árangur) á %1. Ef skref %1 mistekst er skrefunum á undan þá ekki lengur bakkað.';
        ExplicitNextStepCodeTok: Label 'CommitGroupExplicitNextStep', Locked = true;
        IterationMismatchCodeTok: Label 'CommitGroupIterationMismatch', Locked = true;
        IrreversibleCodeTok: Label 'CommitGroupIrreversible', Locked = true;
        SelfCommittingCodeTok: Label 'CommitGroupSelfCommitting', Locked = true;
        NoContractCodeTok: Label 'CommitGroupNoEffectContract', Locked = true;
        PagedCodeTok: Label 'CommitGroupPaged', Locked = true;
        StopInGroupCodeTok: Label 'StopStepInCommitGroup', Locked = true;
        StopInGroupMsg: Label 'Stop with error step %1 is a member of a Commit After Step group. It ends the run, so it cannot be committed together with other steps.', Comment = '%1 = step no, is-IS=Skrefið Stöðva með villu, nr. %1, er hluti af hópi með Bóka eftir skref. Það lýkur keyrslunni og er því ekki hægt að bóka það með öðrum skrefum.';
        StopInGroupNextTxt: Label 'Turn Commit After Step on for the step before step %1.', Comment = '%1 = step no, is-IS=Kveiktu á Bóka eftir skref í skrefinu á undan skrefi %1.';
        NotMessageMsg: Label 'Step %1 is in a commit group but is not a Message step. Only Message steps can be committed together.', Comment = '%1 = step no, is-IS=Skref %1 er í bókunarhópi en er ekki skilaboðaskref. Aðeins skilaboðaskref er hægt að bóka saman.';
        NotMessageNextTxt: Label 'Turn Commit After Step back on for step %1, or make the linked steps Message steps.', Comment = '%1 = step no, is-IS=Kveiktu aftur á Bóka eftir skref í skrefi %1, eða gerðu tengdu skrefin að skilaboðaskrefum.';
        LastStepMsg: Label 'Step %1 has Commit After Step off, but no enabled step follows it, so there is nothing to commit with.', Comment = '%1 = step no, is-IS=Skref %1 er með slökkt á Bóka eftir skref, en ekkert virkt skref kemur á eftir því, svo það er ekkert til að bóka með.';
        LastStepNextTxt: Label 'Turn Commit After Step back on for step %1; the last step of a group has Commit After Step on.', Comment = '%1 = step no, is-IS=Kveiktu aftur á Bóka eftir skref í skrefi %1; síðasta skref hóps er með kveikt á Bóka eftir skref.';
        ExplicitNextStepMsg: Label 'Step %1 has Commit After Step off and also Next Step No. (Success) or (Failure). A step with Commit After Step off always continues with the next enabled step by step number.', Comment = '%1 = step no, is-IS=Skref %1 er með slökkt á Bóka eftir skref og líka Næsta skref (árangur) eða (mistök). Skref með slökkt á Bóka eftir skref heldur alltaf áfram með næsta virka skrefi eftir skrefnúmeri.';
        ExplicitNextStepNextTxt: Label 'Set Next Step No. (Success) and Next Step No. (Failure) on step %1 to 0. Put the failure path on the last step of the group.', Comment = '%1 = step no, is-IS=Stilltu Næsta skref (árangur) og Næsta skref (mistök) í skrefi %1 á 0. Settu mistakaleiðina á síðasta skref hópsins.';
        IterationMismatchMsg: Label 'Steps %1 and %2 are committed together but do not iterate the same array from the same source step. Either both iterate the same Iterate Array Path of the same Iterate Source Step No., or neither iterates.', Comment = '%1 = flagged step no, %2 = next step no, is-IS=Skref %1 og %2 eru bókuð saman en ítra ekki yfir sama fylki úr sama upprunaskrefi. Annaðhvort ítra bæði yfir sömu fylkisslóð sama upprunaskrefs, eða hvorugt ítrar.';
        IterationMismatchNextTxt: Label 'Give steps %1 and %2 the same Iterate Array Path and Iterate Source Step No., or turn Commit After Step back on for step %1.', Comment = '%1 = flagged step no, %2 = next step no, is-IS=Gefðu skrefum %1 og %2 sömu fylkisslóð og upprunaskref ítrunar, eða kveiktu aftur á Bóka eftir skref í skrefi %1.';
        IrreversibleMsg: Label 'Step %1 runs %2, whose effect is irreversible, inside a commit group. It cannot be rolled back with the group.', Comment = '%1 = step no, %2 = message type, is-IS=Skref %1 keyrir %2, sem hefur óafturkræf áhrif, innan bókunarhóps. Ekki er hægt að bakka því með hópnum.';
        SelfCommittingMsg: Label 'Step %1 runs %2, which commits on its own, inside a commit group. It cannot be rolled back with the group.', Comment = '%1 = step no, %2 = message type, is-IS=Skref %1 keyrir %2, sem bókar sjálft, innan bókunarhóps. Ekki er hægt að bakka því með hópnum.';
        NoContractMsg: Label 'Step %1 runs %2, which declares no effect contract, inside a commit group. It is treated as not safe to roll back.', Comment = '%1 = step no, %2 = message type, is-IS=Skref %1 keyrir %2, sem lýsir engum áhrifasamningi, innan bókunarhóps. Ekki er talið öruggt að bakka því.';
        TypeNextTxt: Label 'Take step %1 out of the group: turn Commit After Step on for it and for the step before it.', Comment = '%1 = step no, is-IS=Taktu skref %1 úr hópnum: kveiktu á Bóka eftir skref í því og í skrefinu á undan.';
        PagedMsg: Label 'Step %1 is inside a paged block and in a commit group. Groups inside paged blocks are not supported.', Comment = '%1 = step no, is-IS=Skref %1 er innan síðaðrar blokkar og í bókunarhópi. Hópar innan síðaðra blokka eru ekki studdir.';
        PagedNextTxt: Label 'Turn Commit After Step back on for step %1, or move the steps out of the paged block.', Comment = '%1 = step no, is-IS=Kveiktu aftur á Bóka eftir skref í skrefi %1, eða færðu skrefin út úr síðuðu blokkinni.';
}
