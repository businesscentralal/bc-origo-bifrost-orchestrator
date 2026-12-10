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
                exit;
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
            "Message Type ori"::"Orchestrator.Report.Run",
            "Message Type ori"::"Orchestrator.CopyMapping.Run"]);
    end;

    /// <summary>
    /// Names why a type may not run under Omit Commit, without raising an error, for Verify and the commit-group refusal.
    /// </summary>
    /// <param name="MessageType">The type a step dispatches.</param>
    /// <returns>'commits' for a type that commits on its execute path, 'irreversible' for an irreversible effect, 'noContract' for a missing or unknown effect, and an empty text when the type may run under Omit Commit.</returns>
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
                exit('');
            'irreversible':
                exit('irreversible');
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
        MessageToken: JsonToken;
    begin
        GetMembers(FirstStep, Members);
        foreach StepNo in Members do
            if Step.Get(FirstStep."Playbook Code", StepNo) then
                if not Step."Commit After Step" then
                    CheckFlaggedStep(Step, Problems);
        if Problems.Count() = 0 then
            exit('');
        Problems.Get(0, Problem);
        Problem.AsObject().Get('message', MessageToken);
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
        Verify: Codeunit "Playbook Verify ori";
        Problems: JsonArray;
        Problem: JsonToken;
    begin
        Step.SetRange("Playbook Code", PlaybookCode);
        Step.SetRange("Commit After Step", false);
        if Step.FindSet() then
            repeat
                Clear(Problems);
                CheckFlaggedStep(Step, Problems);
                foreach Problem in Problems do
                    Verify.AddFinding(Findings, Verify.ErrorSeverity(), GetInt(Problem, 'stepNo'), GetText(Problem, 'code'),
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
        OmitCommitCommitsErr: Label 'Playbook %1 step %2 cannot run %3 under Omit Commit: the type commits on its own execute path, so it cannot be rolled back with the chain.', Comment = '%1 = playbook code, %2 = step no, %3 = message type, is-IS=Skref %2 í keðjunni %1 getur ekki keyrt %3 með Omit Commit: tegundin staðfestir sjálf breytingar sínar og því er ekki hægt að bakka henni með keðjunni.';
        OmitCommitNoContractErr: Label 'Playbook %1 step %2 cannot run %3 under Omit Commit: the type declares no effect contract, so it is treated as not safe to roll back.', Comment = '%1 = playbook code, %2 = step no, %3 = message type, is-IS=Skref %2 í keðjunni %1 getur ekki keyrt %3 með Omit Commit: tegundin lýsir ekki yfir neinum áhrifasamningi og því er ekki talið öruggt að bakka henni.';
        NotMessageCodeTok: Label 'CommitGroupNotMessage', Locked = true;
        LastStepCodeTok: Label 'CommitGroupLastStep', Locked = true;
        ExplicitNextStepCodeTok: Label 'CommitGroupExplicitNextStep', Locked = true;
        IterationMismatchCodeTok: Label 'CommitGroupIterationMismatch', Locked = true;
        IrreversibleCodeTok: Label 'CommitGroupIrreversible', Locked = true;
        SelfCommittingCodeTok: Label 'CommitGroupSelfCommitting', Locked = true;
        NoContractCodeTok: Label 'CommitGroupNoEffectContract', Locked = true;
        PagedCodeTok: Label 'CommitGroupPaged', Locked = true;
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
