/// <summary>
/// The checks of Orchestrator.Playbook.Verify that look at one step and its place in the playbook: the message
/// type, the Success condition, the Next Step edges, the forEach source and the per-item gate.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

codeunit 10035617 "Playbook Verify Step ori"
{
    Access = Internal;
    Permissions = tabledata "Playbook Step ori" = R,
                  tabledata "Playbook Condition ori" = R,
                  tabledata "Playbook Transform ori" = R;

    /// <summary>
    /// Runs every step-level check on one step.
    /// </summary>
    /// <param name="Step">The step to check; loaded with the fields the checks read.</param>
    /// <param name="Findings">Receives the findings of the step.</param>
    internal procedure CheckStep(Step: Record "Playbook Step ori"; var Findings: JsonArray)
    var
        Verify: Codeunit "Playbook Verify ori";
        ConfirmVerify: Codeunit "Playbook Confirm Verify ori";
        QuestionVerify: Codeunit "Playbook Question Verify ori";
        EditVerify: Codeunit "Playbook Edit Verify ori";
        Seen: List of [Text];
    begin
        ConfirmVerify.CheckStep(Step, Findings);
        QuestionVerify.CheckStartConditions(Step, Seen, Findings);
        EditVerify.CheckIteration(Step, Seen, Findings);
        CheckFirstSuccess(Step, Findings);
        if Step."Step Kind" = Step."Step Kind"::WaitForConfirmation then begin
            CheckNextSteps(Step, Findings);
            exit;
        end;
        if Step."Step Kind" = Step."Step Kind"::Transform then begin
            CheckTransform(Step, Findings);
            CheckNextSteps(Step, Findings);
            CheckIterateSource(Step, Findings);
            CheckSkipGate(Step, Findings);
            exit;
        end;
        if Step."Step Kind" = Step."Step Kind"::StopWithError then begin
            CheckStopStep(Step, Findings);
            CheckNextSteps(Step, Findings);
            exit;
        end;
        if Step."Step Kind" <> Step."Step Kind"::Message then begin
            Verify.AddFinding(Findings, Verify.ErrorSeverity(), Step."Step No.", 'StepKindUnsupported',
                UnsupportedKindErr, UnsupportedKindErr, Step.Disabled);
            exit;
        end;
        CheckPostingCopy(Step, Findings);
        CheckMessageType(Step, Findings);
        CheckSuccessCondition(Step, Findings);
        CheckNextSteps(Step, Findings);
        CheckIterateSource(Step, Findings);
        CheckSkipGate(Step, Findings);
        CheckSourceGuard(Step, Findings);
        CheckUnsafeWrite(Step, Findings);
        CheckAskForEach(Step, Verify.GetAskCheckTypeName(Step."Message Type"), Findings);
    end;

    /// <summary>A stop step needs an error text, and every setting of a dispatching step is an error on it.</summary>
    local procedure CheckStopStep(Step: Record "Playbook Step ori"; var Findings: JsonArray)
    var
        Transform: Record "Playbook Transform ori";
        Verify: Codeunit "Playbook Verify ori";
    begin
        Step.Get(Step."Playbook Code", Step."Step No.");
        if Step."Error Text".Trim() = '' then
            Verify.AddFinding(Findings, Verify.ErrorSeverity(), Step."Step No.", 'StopWithoutErrorText',
                StrSubstNo(StopWithoutTextMsg, Step."Step No."), StrSubstNo(StopWithoutTextNextTxt, Step."Step No."), Step.Disabled);
        AddStopSetting(Step, Step."Message Type".AsInteger() <> 0, Step.FieldCaption("Message Type"), Findings);
        AddStopSetting(Step, Step.GetRequestTemplate() <> '', Step.FieldCaption("Request Template"), Findings);
        AddStopSetting(Step, Step."Iterate Array Path" <> '', Step.FieldCaption("Iterate Array Path"), Findings);
        AddStopSetting(Step, Step."Iterate Source Step No." <> 0, Step.FieldCaption("Iterate Source Step No."), Findings);
        AddStopSetting(Step, Step.Paged, Step.FieldCaption(Paged), Findings);
        AddStopSetting(Step, Step."Page Through Step No." <> 0, Step.FieldCaption("Page Through Step No."), Findings);
        AddStopSetting(Step, Step."Stop On Item Error", Step.FieldCaption("Stop On Item Error"), Findings);
        AddStopSetting(Step, Step."Stop At First Success", Step.FieldCaption("Stop At First Success"), Findings);
        AddStopSetting(Step, Step."Skip If Step Failed" <> 0, Step.FieldCaption("Skip If Step Failed"), Findings);
        AddStopSetting(Step, Step."Exclude From Run Status", Step.FieldCaption("Exclude From Run Status"), Findings);
        AddStopSetting(Step, Step."Next Step No. (Failure)" <> 0, Step.FieldCaption("Next Step No. (Failure)"), Findings);
        AddStopSetting(Step, Step."Max Count" <> 0, Step.FieldCaption("Max Count"), Findings);
        AddStopSetting(Step, Step."Result Log Paths" <> '', Step.FieldCaption("Result Log Paths"), Findings);
        AddStopSetting(Step, Step."Summary Paths" <> '', Step.FieldCaption("Summary Paths"), Findings);
        AddStopSetting(Step, Step.HasConditions("Playbook Cond. Type ori"::Success), SuccessConditionsTxt, Findings);
        AddStopSetting(Step, Step.HasConditions("Playbook Cond. Type ori"::Error), ErrorConditionsTxt, Findings);
        Transform.SetRange("Playbook Code", Step."Playbook Code");
        Transform.SetRange("Step No.", Step."Step No.");
        AddStopSetting(Step, not Transform.IsEmpty(), Transform.TableCaption(), Findings);
    end;

    local procedure AddStopSetting(Step: Record "Playbook Step ori"; IsSet: Boolean; SettingCaption: Text; var Findings: JsonArray)
    var
        Verify: Codeunit "Playbook Verify ori";
    begin
        if IsSet then
            Verify.AddFinding(Findings, Verify.ErrorSeverity(), Step."Step No.", 'StopSettingNotApplicable',
                StrSubstNo(StopSettingMsg, Step."Step No.", SettingCaption), StrSubstNo(StopSettingNextTxt, SettingCaption, Step."Step No."), Step.Disabled);
    end;

    /// <summary>Stop At First Success (#558): where it does not apply, and how it may sit in a paged block.</summary>
    local procedure CheckFirstSuccess(Step: Record "Playbook Step ori"; var Findings: JsonArray)
    var
        PagedStep: Record "Playbook Step ori";
        OtherStep: Record "Playbook Step ori";
        Verify: Codeunit "Playbook Verify ori";
    begin
        if not Step."Stop At First Success" or (Step."Step Kind" = Step."Step Kind"::StopWithError) then
            exit;
        if not Step.StopsAtFirstSuccess() or Step."Retry Until Done" or Step.Paged or IsInCommitGroup(Step) then
            Verify.AddFinding(Findings, Verify.ErrorSeverity(), Step."Step No.", 'StopAtFirstSuccessNotApplicable',
                StrSubstNo(FirstSuccessNotApplicableMsg, Step."Step No."), StrSubstNo(FirstSuccessNotApplicableNextTxt, Step."Step No."), Step.Disabled);
        if Step."Stop On Item Error" then
            Verify.AddFinding(Findings, Verify.WarningSeverity(), Step."Step No.", 'StopOnItemErrorIgnored',
                StrSubstNo(StopOnItemIgnoredMsg, Step."Step No."), StrSubstNo(StopOnItemIgnoredNextTxt, Step."Step No."), Step.Disabled);

        PagedStep.SetRange("Playbook Code", Step."Playbook Code");
        PagedStep.SetRange(Disabled, false);
        PagedStep.SetRange(Paged, true);
        PagedStep.SetFilter("Step No.", '<%1', Step."Step No.");
        PagedStep.SetFilter("Page Through Step No.", '>=%1', Step."Step No.");
        PagedStep.SetLoadFields("Step No.", "Page Through Step No.");
        if not PagedStep.FindLast() then
            exit;
        if (Step."Next Step No. (Failure)" >= PagedStep."Step No.") and (Step."Next Step No. (Failure)" <= PagedStep."Page Through Step No.") then
            Verify.AddFinding(Findings, Verify.ErrorSeverity(), Step."Step No.", 'StopAtFirstSuccessFailureInBlock',
                StrSubstNo(FailureInBlockMsg, Step."Step No.", Step."Next Step No. (Failure)", PagedStep."Step No."),
                StrSubstNo(FailureInBlockNextTxt, Step."Step No.", PagedStep."Page Through Step No."), Step.Disabled);
        OtherStep.SetRange("Playbook Code", Step."Playbook Code");
        OtherStep.SetRange(Disabled, false);
        OtherStep.SetRange("Stop At First Success", true);
        OtherStep.SetFilter("Step No.", '>%1&<%2', PagedStep."Step No.", Step."Step No.");
        OtherStep.SetLoadFields("Step No.");
        if not Step.Disabled and OtherStep.FindFirst() then
            Verify.AddFinding(Findings, Verify.ErrorSeverity(), Step."Step No.", 'StopAtFirstSuccessTwiceInBlock',
                StrSubstNo(TwiceInBlockMsg, Step."Step No.", OtherStep."Step No.", PagedStep."Step No."),
                StrSubstNo(TwiceInBlockNextTxt, OtherStep."Step No.", Step."Step No."), false);
    end;

    /// <summary>A member of a Commit After Step group: its own flag is off, or the step before it commits with it.</summary>
    local procedure IsInCommitGroup(Step: Record "Playbook Step ori"): Boolean
    var
        Previous: Record "Playbook Step ori";
        CommitGroup: Codeunit "Playbook Effect Guard ori";
    begin
        if CommitGroup.CommitsWithNext(Step) then
            exit(true);
        Previous.SetRange("Playbook Code", Step."Playbook Code");
        Previous.SetRange(Disabled, false);
        Previous.SetFilter("Step No.", '<%1', Step."Step No.");
        if not Previous.FindLast() then
            exit(false);
        exit(CommitGroup.CommitsWithNext(Previous));
    end;

    local procedure CheckPostingCopy(Step: Record "Playbook Step ori"; var Findings: JsonArray)
    var
        Mapping: Record "Copy Table Mapping ori";
        Previous: Record "Playbook Step ori";
        Verify: Codeunit "Playbook Verify ori";
        MappingCheck: Codeunit "Copy Mapping Check ori";
        Request: JsonObject;
        Token: JsonToken;
        MappingId: Guid;
        InGroup: Boolean;
        Atomic: Boolean;
        PostingErr: Label 'Step %1 deletes copied source rows and must be an atomic member of a Commit After Step group.', Comment = '%1 = step no, is-IS=Skref %1 eyðir afrituðum upprunafærslum og verður að vera heildarkeyrsluhluti í hópi með Bóka eftir skref.';
        PostingNextLbl: Label 'Put parent copies before child copies in one group. Turn Commit After Step off except on its last member and keep every deleting copy atomic.', Comment = 'is-IS=Settu foreldraafritun á undan barnaafritun í einum hópi. Slökktu á Bóka eftir skref nema á síðasta hluta og hafðu alla afritun með eyðingu sem heildarkeyrslu.';
    begin
        if Step."Message Type" <> "Message Type ori"::"Orchestrator.CopyMapping.Run" then
            exit;
        if not Request.ReadFrom(Step.GetRequestTemplate()) then
            exit;
        Mapping.SetLoadFields("Delete Source After Copy", Atomic, SystemModifiedBy);
        Mapping.SetRange(SystemModifiedBy, MappingCheck.GetCallerUserSecurityId());
        if Request.Get('code', Token) then begin
            if not Token.IsValue() then
                exit;
            Mapping.SetRange(Code, CopyStr(Token.AsValue().AsText(), 1, MaxStrLen(Mapping.Code)));
            if not Mapping.FindFirst() then
                exit;
        end else begin
            if not Request.Get('id', Token) then
                exit;
            if not Token.IsValue() then
                exit;
            if not Evaluate(MappingId, Token.AsValue().AsText()) then
                exit;
            if not Mapping.Get(MappingId) then
                exit;
            if Mapping.SystemModifiedBy <> MappingCheck.GetCallerUserSecurityId() then
                exit;
        end;
        if not Mapping."Delete Source After Copy" then
            exit;
        Atomic := Mapping.Atomic;
        if Request.Get('atomic', Token) then
            if Token.IsValue() then
                Atomic := Token.AsValue().AsText() = 'true';
        InGroup := not Step."Commit After Step";
        Previous.SetRange("Playbook Code", Step."Playbook Code");
        Previous.SetRange(Disabled, false);
        Previous.SetFilter("Step No.", '<%1', Step."Step No.");
        Previous.SetLoadFields("Commit After Step");
        if Previous.FindLast() then
            InGroup := InGroup or not Previous."Commit After Step";
        if not InGroup or not Atomic then
            Verify.AddFinding(Findings, Verify.ErrorSeverity(), Step."Step No.", 'CopyDeleteRequiresGroup',
                StrSubstNo(PostingErr, Step."Step No."), PostingNextLbl, Step.Disabled);
    end;

    local procedure CheckTransform(Step: Record "Playbook Step ori"; var Findings: JsonArray)
    var
        TransformVerify: Codeunit "Playbook Transform Verify ori";
    begin
        TransformVerify.CheckStep(Step, Findings);
    end;

    local procedure CheckMessageType(Step: Record "Playbook Step ori"; var Findings: JsonArray)
    var
        Verify: Codeunit "Playbook Verify ori";
    begin
        if Verify.IsTypeEnabled(Step."Message Type") then
            exit;
        // A type that exists but is not enabled for this user (Telegram without a chat ID, a type the user may not
        // use) is the very thing a Start condition on the step guards against, as the reporting tail does with
        // _who.telegramChatId Exists: the author has decided when the step runs, so it is not judged. An unknown
        // ordinal is never right.
        if Verify.IsTypeListed(Step."Message Type") and Step.HasConditions("Playbook Cond. Type ori"::Start) then
            exit;
        Verify.AddFinding(Findings, Verify.ErrorSeverity(), Step."Step No.", 'MessageTypeUnavailable',
            StrSubstNo(MessageTypeUnavailableMsg, Step."Step No.", Verify.GetTypeName(Step."Message Type")),
            MessageTypeUnavailableNextStepTxt, Step.Disabled);
    end;

    local procedure CheckSuccessCondition(Step: Record "Playbook Step ori"; var Findings: JsonArray)
    var
        Verify: Codeunit "Playbook Verify ori";
    begin
        if Step.HasConditions("Playbook Cond. Type ori"::Success) then
            exit;
        if Step.IsCheck() then
            Verify.AddFinding(Findings, Verify.ErrorSeverity(), Step."Step No.", 'CheckWithoutSuccessCondition',
                StrSubstNo(CheckWithoutConditionMsg, Step."Step No."), StrSubstNo(CheckWithoutConditionNextStepTxt, Step."Step No."), Step.Disabled)
        else
            Verify.AddFinding(Findings, Verify.WarningSeverity(), Step."Step No.", 'ActionWithoutSuccessCondition',
                StrSubstNo(ActionWithoutConditionMsg, Step."Step No."), StrSubstNo(ActionWithoutConditionNextStepTxt, Step."Step No."), Step.Disabled);
    end;

    local procedure CheckNextSteps(Step: Record "Playbook Step ori"; var Findings: JsonArray)
    var
        Verify: Codeunit "Playbook Verify ori";
    begin
        if (Step."Next Step No. (Success)" > 0) and not StepExists(Step."Playbook Code", Step."Next Step No. (Success)") then
            Verify.AddFinding(Findings, Verify.ErrorSeverity(), Step."Step No.", 'NextStepNotFound',
                StrSubstNo(NextStepNotFoundMsg, Step."Step No.", Step.FieldCaption("Next Step No. (Success)"), Step."Next Step No. (Success)"),
                StrSubstNo(NextStepNotFoundNextStepTxt, Step.FieldCaption("Next Step No. (Success)"), Step."Step No."), Step.Disabled);
        if (Step."Next Step No. (Failure)" > 0) and not StepExists(Step."Playbook Code", Step."Next Step No. (Failure)") then
            Verify.AddFinding(Findings, Verify.ErrorSeverity(), Step."Step No.", 'NextStepNotFound',
                StrSubstNo(NextStepNotFoundMsg, Step."Step No.", Step.FieldCaption("Next Step No. (Failure)"), Step."Next Step No. (Failure)"),
                StrSubstNo(NextStepNotFoundNextStepTxt, Step.FieldCaption("Next Step No. (Failure)"), Step."Step No."), Step.Disabled);
    end;

    local procedure CheckIterateSource(Step: Record "Playbook Step ori"; var Findings: JsonArray)
    var
        Verify: Codeunit "Playbook Verify ori";
    begin
        if not Step.IsForEach() then
            exit;
        if (Step."Iterate Source Step No." > 0) and (Step."Iterate Source Step No." < Step."Step No.") and
           StepExists(Step."Playbook Code", Step."Iterate Source Step No.")
        then
            exit;
        Verify.AddFinding(Findings, Verify.ErrorSeverity(), Step."Step No.", 'IterateSourceInvalid',
            StrSubstNo(IterateSourceInvalidMsg, Step."Step No.", Step."Iterate Source Step No."),
            StrSubstNo(IterateSourceInvalidNextStepTxt, Step."Step No."), Step.Disabled);
    end;

    local procedure CheckSkipGate(Step: Record "Playbook Step ori"; var Findings: JsonArray)
    var
        GateStep: Record "Playbook Step ori";
        Verify: Codeunit "Playbook Verify ori";
        GateIsValid: Boolean;
    begin
        // Skip If Step Failed is only read for a forEach step; on a single step it does nothing.
        if (Step."Skip If Step Failed" = 0) or not Step.IsForEach() then
            exit;

        GateStep.SetLoadFields("Iterate Array Path");
        if (Step."Skip If Step Failed" < Step."Step No.") and GateStep.Get(Step."Playbook Code", Step."Skip If Step Failed") then
            GateIsValid := GateStep.IsForEach();
        if GateIsValid then
            exit;
        Verify.AddFinding(Findings, Verify.ErrorSeverity(), Step."Step No.", 'InvalidSkipGate',
            StrSubstNo(InvalidSkipGateMsg, Step."Step No.", Step."Skip If Step Failed"),
            StrSubstNo(InvalidSkipGateNextStepTxt, Step."Step No."), Step.Disabled);
    end;

    /// <summary>
    /// A forEach step iterates the answer of its source step. When the source is a record reader whose Success
    /// conditions do not look at noOfRecords, an empty answer still succeeds and the forEach silently does nothing.
    /// Reported once per source step, from its first forEach consumer.
    /// </summary>
    local procedure CheckSourceGuard(Step: Record "Playbook Step ori"; var Findings: JsonArray)
    var
        SourceStep: Record "Playbook Step ori";
        EarlierConsumer: Record "Playbook Step ori";
        Condition: Record "Playbook Condition ori";
        Verify: Codeunit "Playbook Verify ori";
        TypeName: Text;
    begin
        if not Step.IsForEach() then
            exit;
        SourceStep.SetLoadFields("Step No.", "Message Type", Disabled);
        if not SourceStep.Get(Step."Playbook Code", Step."Iterate Source Step No.") then
            exit;
        TypeName := Verify.GetTypeName(SourceStep."Message Type");
        if not Verify.IsRecordReaderMessageType(TypeName) then
            exit;

        EarlierConsumer.SetLoadFields("Step No.");
        EarlierConsumer.SetRange("Playbook Code", Step."Playbook Code");
        EarlierConsumer.SetRange("Iterate Source Step No.", SourceStep."Step No.");
        EarlierConsumer.SetFilter("Iterate Array Path", '<>%1', '');
        EarlierConsumer.SetFilter("Step No.", '<%1', Step."Step No.");
        if not EarlierConsumer.IsEmpty() then
            exit;

        Condition.FilterForStep(Step."Playbook Code", SourceStep."Step No.", "Playbook Cond. Type ori"::Success);
        Condition.SetRange(Path, 'noOfRecords');
        if not Condition.IsEmpty() then
            exit;
        Verify.AddFinding(Findings, Verify.WarningSeverity(), SourceStep."Step No.", 'ForEachSourceUnguarded',
            StrSubstNo(SourceUnguardedMsg, SourceStep."Step No.", TypeName),
            StrSubstNo(SourceUnguardedNextStepTxt, SourceStep."Step No."), SourceStep.Disabled);
    end;

    /// <summary>
    /// Warning <c>UnsafeForEachWrite</c>: an enabled forEach step with a write-type message type iterates the same
    /// array as an earlier, enabled forEach Check step and has <c>Skip If Step Failed = 0</c>. The Next Step edges of
    /// a forEach step apply once for the whole step, never per item, so only <c>Skip If Step Failed</c> gates the
    /// write per item.
    /// </summary>
    local procedure CheckUnsafeWrite(Step: Record "Playbook Step ori"; var Findings: JsonArray)
    var
        GateCheck: Record "Playbook Step ori";
        Verify: Codeunit "Playbook Verify ori";
        Finding: JsonObject;
        MessageTypeName: Text;
    begin
        if Step.Disabled or not Step.IsForEach() or (Step."Skip If Step Failed" <> 0) then
            exit;
        MessageTypeName := Verify.GetTypeName(Step."Message Type");
        if not Verify.IsWriteMessageType(MessageTypeName) then
            exit;

        GateCheck.SetLoadFields("Step No.");
        GateCheck.SetRange("Playbook Code", Step."Playbook Code");
        GateCheck.SetRange("Step Type", GateCheck."Step Type"::Check);
        GateCheck.SetRange(Disabled, false);
        GateCheck.SetFilter("Step No.", '<%1', Step."Step No.");
        GateCheck.SetRange("Iterate Source Step No.", Step."Iterate Source Step No.");
        GateCheck.SetRange("Iterate Array Path", Step."Iterate Array Path");
        if not GateCheck.FindLast() then
            exit;

        Finding := Verify.BuildFinding(Verify.WarningSeverity(), Step."Step No.", 'UnsafeForEachWrite',
            StrSubstNo(UnsafeForEachWriteMsg, Step."Step No.", MessageTypeName, GateCheck."Step No."),
            StrSubstNo(UnsafeForEachWriteNextStepTxt, GateCheck."Step No.", Step."Step No."), false);
        Finding.Add('checkStepNo', GateCheck."Step No.");
        Findings.Add(Finding);
    end;

    /// <summary>Warns when an Ask forEach reads an unbounded number of records. Paging does not bound cost.</summary>
    /// <param name="Step">The consuming step, including its disabled state.</param>
    /// <param name="TypeName">The invariant message type name; also permits dependency-free tests.</param>
    /// <param name="Findings">Receives the warning.</param>
    internal procedure CheckAskForEach(Step: Record "Playbook Step ori"; TypeName: Text; var Findings: JsonArray)
    var
        SourceStep: Record "Playbook Step ori";
        Verify: Codeunit "Playbook Verify ori";
        TemplateJson: JsonObject;
        TemplateText: Text;
    begin
        if TypeName <> 'LLM.Prompt.Ask' then
            exit;
        if not Step.IsForEach() then
            exit;
        if not SourceStep.Get(Step."Playbook Code", Step."Iterate Source Step No.") then
            exit;
        if not Verify.IsRecordReaderMessageType(Verify.GetTypeName(SourceStep."Message Type")) then
            exit;
        TemplateText := SourceStep.GetRequestTemplate();
        if TemplateText.Trim() <> '' then begin
            // Malformed JSON has its own error; do not guess whether it contains a bound.
            if not TemplateJson.ReadFrom(TemplateText) then
                exit;
            if TemplateJson.Contains('take') then
                exit;
        end;
        Verify.AddFinding(Findings, Verify.WarningSeverity(), Step."Step No.", 'AskForEachUnbounded',
            StrSubstNo(AskForEachUnboundedMsg, Step."Step No.", SourceStep."Step No."),
            StrSubstNo(AskForEachUnboundedNextStepTxt, SourceStep."Step No."), Step.Disabled);
    end;

    local procedure StepExists(PlaybookCode: Code[20]; StepNo: Integer): Boolean
    var
        Step: Record "Playbook Step ori";
    begin
        Step.SetLoadFields("Step No.");
        exit(Step.Get(PlaybookCode, StepNo));
    end;

    var
        StopWithoutTextMsg: Label 'Stop with error step %1 has no Error Text.', Comment = '%1 = step no, is-IS=Skrefið Stöðva með villu, nr. %1, er ekki með neinn villutexta.';
        StopWithoutTextNextTxt: Label 'Set Error Text on step %1 to what the caller should read.', Comment = '%1 = step no, is-IS=Settu villutexta í skref %1 með því sem kallandinn á að lesa.';
        StopSettingMsg: Label 'Step %1 stops the run with an error, so %2 does not apply to it.', Comment = '%1 = step no, %2 = setting, is-IS=Skref %1 stöðvar keyrsluna með villu, svo %2 á ekki við það.';
        StopSettingNextTxt: Label 'Clear %1 on step %2.', Comment = '%1 = setting, %2 = step no, is-IS=Hreinsaðu %1 í skrefi %2.';
        SuccessConditionsTxt: Label 'Success conditions', Comment = 'is-IS=árangursskilyrði';
        ErrorConditionsTxt: Label 'Error conditions', Comment = 'is-IS=villuskilyrði';
        UnsupportedKindErr: Label 'Choose a supported playbook step kind.', Comment = 'is-IS=Veldu studda tegund keðjuskrefs.';
        FirstSuccessNotApplicableMsg: Label 'Step %1 has Stop At First Success, which works only on a Check step that sends a message and has Iterate Array Path, without Commit After Step turned off, Retry Until Done or Paged.', Comment = '%1 = step no, is-IS=Skref %1 er með Hætta við fyrsta árangur, sem virkar aðeins á athugunarskrefi sem sendir skilaboð og hefur Ítrunarslóð fylkis, án þess að slökkt sé á Bóka eftir skref og án Reyna þar til lokið eða Síðuð.';
        FirstSuccessNotApplicableNextTxt: Label 'Turn off Stop At First Success on step %1, or change the step so that the setting applies.', Comment = '%1 = step no, is-IS=Slökktu á Hætta við fyrsta árangur í skrefi %1, eða breyttu skrefinu þannig að stillingin eigi við.';
        StopOnItemIgnoredMsg: Label 'Step %1 has both Stop At First Success and Stop On Item Error. Stop On Item Error has no effect: an item not found continues and any other error always stops the step.', Comment = '%1 = step no, is-IS=Skref %1 er bæði með Hætta við fyrsta árangur og Stöðva við villu hlutar. Stöðva við villu hlutar hefur engin áhrif: ef hlutur finnst ekki er haldið áfram og öll önnur villa stöðvar skrefið alltaf.';
        StopOnItemIgnoredNextTxt: Label 'Turn off Stop On Item Error on step %1.', Comment = '%1 = step no, is-IS=Slökktu á Stöðva við villu hlutar í skrefi %1.';
        FailureInBlockMsg: Label 'Step %1 has Stop At First Success and its Next Step No. (Failure) %2 is inside the paged block of step %3, so it would run after the paging with the data of the last page.', Comment = '%1 = step no, %2 = failure step no, %3 = paged step no, is-IS=Skref %1 er með Hætta við fyrsta árangur og Næsta skref (mistök) %2 er innan síðuðu blokkarinnar í skrefi %3, svo það myndi keyra eftir síðuskiptinguna með gögnum síðustu síðunnar.';
        FailureInBlockNextTxt: Label 'Set Next Step No. (Failure) on step %1 to 0 or to a step after step %2.', Comment = '%1 = step no, %2 = last step of the block, is-IS=Stilltu Næsta skref (mistök) í skrefi %1 á 0 eða á skref á eftir skrefi %2.';
        TwiceInBlockMsg: Label 'Steps %2 and %1 both have Stop At First Success in the paged block of step %3. One hit would end the paging for both.', Comment = '%1 = step no, %2 = earlier step no, %3 = paged step no, is-IS=Skref %2 og %1 eru bæði með Hætta við fyrsta árangur í síðuðu blokkinni í skrefi %3. Einn árangur myndi ljúka síðuskiptingunni fyrir bæði.';
        TwiceInBlockNextTxt: Label 'Keep Stop At First Success on only one of steps %1 and %2.', Comment = '%1 = earlier step no, %2 = step no, is-IS=Hafðu Hætta við fyrsta árangur aðeins á öðru skrefanna %1 og %2.';
        AskForEachUnboundedMsg: Label 'Ask step %1 iterates records from step %2 without take. Every customer or record can cause model calls and counted messages; paging does not bound that cost.', Comment = '%1 = Ask step no, %2 = source step no, is-IS=Ask-skref %1 ítrar yfir færslur úr skrefi %2 án take. Hver viðskiptamaður eða færsla getur valdið líkanaköllum og taldum skilaboðum; síðuskipting takmarkar ekki þann kostnað.';
        AskForEachUnboundedNextStepTxt: Label 'Set take in the request template of source step %1 to bound the number of records audited.', Comment = '%1 = source step no, is-IS=Settu take í beiðnisniðmát upprunaskrefs %1 til að takmarka fjölda færslna sem eru yfirfarnar.';
        MessageTypeUnavailableMsg: Label 'Step %1 calls message type %2, which does not exist in this deployment or is not enabled for this user in this company. Every run of the step would fail.', Comment = '%1 = step no, %2 = message type, is-IS=Skref %1 kallar á skilaboðategundina %2, sem er ekki til í þessari uppsetningu eða er ekki virk fyrir þennan notanda í þessu fyrirtæki. Hver keyrsla skrefsins myndi mistakast.';
        MessageTypeUnavailableNextStepTxt: Label 'Call Help.MessageTypes.Get (or describe_message_type) to find the exact name of the message type, check that the app that provides it is installed and that you may use it, then correct the step.', Comment = 'is-IS=Kallaðu á Help.MessageTypes.Get (eða describe_message_type) til að finna nákvæmt heiti skilaboðategundarinnar, athugaðu að forritið sem býr hana til sé uppsett og að þú megir nota hana og lagaðu svo skrefið.';
        CheckWithoutConditionMsg: Label 'Check step %1 has no Success condition, so it answers yes every time and decides nothing.', Comment = '%1 = step no, is-IS=Athugunarskref %1 hefur ekkert árangursskilyrði, svo það svarar alltaf já og ákveður ekkert.';
        CheckWithoutConditionNextStepTxt: Label 'Add a Success condition to step %1 (a Playbook Condition ori row with ConditionType Success), for example status Equals Success and the value the decision depends on.', Comment = '%1 = step no, is-IS=Bættu árangursskilyrði við skref %1 (færsla í Playbook Condition ori með ConditionType Success), til dæmis status Equals Success og gildið sem ákvörðunin byggir á.';
        ActionWithoutConditionMsg: Label 'Step %1 has no Success condition, so it counts as successful whenever the message type does not raise an error, also when it answers status Error.', Comment = '%1 = step no, is-IS=Skref %1 hefur ekkert árangursskilyrði, svo það telst árangursríkt svo lengi sem skilaboðategundin kastar ekki villu, líka þegar hún svarar status Error.';
        ActionWithoutConditionNextStepTxt: Label 'Add the Success condition status Equals Success to step %1.', Comment = '%1 = step no, is-IS=Bættu árangursskilyrðinu status Equals Success við skref %1.';
        NextStepNotFoundMsg: Label 'Step %1 has %2 = %3, but the playbook has no step %3. The run would stop there with an error.', Comment = '%1 = step no, %2 = field caption, %3 = the missing step no, is-IS=Skref %1 er með %2 = %3, en keðjan hefur ekkert skref %3. Keyrslan myndi stöðvast þar með villu.';
        NextStepNotFoundNextStepTxt: Label 'Set %1 on step %2 to a step that exists, or to 0 to end the playbook.', Comment = '%1 = field caption, %2 = step no, is-IS=Stilltu %1 í skrefi %2 á skref sem er til, eða á 0 til að ljúka keðjunni.';
        IterateSourceInvalidMsg: Label 'Step %1 iterates over the result of step %2 (Iterate Source Step No.), which does not exist or does not come before step %1, so the step would do nothing.', Comment = '%1 = step no, %2 = source step no, is-IS=Skref %1 ítrar yfir niðurstöðu skrefs %2 (Upprunaskref ítrunar), sem er ekki til eða kemur ekki á undan skrefi %1, svo skrefið myndi ekkert gera.';
        IterateSourceInvalidNextStepTxt: Label 'Set Iterate Source Step No. on step %1 to the number of an earlier step that produces the array.', Comment = '%1 = step no, is-IS=Stilltu Upprunaskref ítrunar í skrefi %1 á númer fyrra skrefs sem skilar fylkinu.';
        InvalidSkipGateMsg: Label 'Step %1 has Skip If Step Failed = %2, but step %2 does not exist, does not come before step %1 or does not iterate, so it records no result per item and every item of step %1 would be skipped.', Comment = '%1 = step no, %2 = gate step no, is-IS=Skref %1 er með Sleppa ef skref mistókst = %2, en skref %2 er ekki til, kemur ekki á undan skrefi %1 eða ítrar ekki, svo það skráir enga niðurstöðu fyrir hvert atriði og öllum atriðum skrefs %1 yrði sleppt.';
        InvalidSkipGateNextStepTxt: Label 'Set Skip If Step Failed on step %1 to the number of the earlier forEach step that decides, or to 0.', Comment = '%1 = step no, is-IS=Stilltu Sleppa ef skref mistókst í skrefi %1 á númer fyrra forEach-skrefs sem ákveður, eða á 0.';
        SourceUnguardedMsg: Label 'Step %1 (%2) feeds a forEach but has no Success condition on noOfRecords. When it finds no records it still succeeds, the forEach does nothing and the run completes having done nothing.', Comment = '%1 = step no, %2 = message type, is-IS=Skref %1 (%2) fóðrar forEach en hefur ekkert árangursskilyrði á noOfRecords. Þegar það finnur engar færslur heppnast það samt, forEach gerir ekkert og keyrslunni lýkur án þess að nokkuð hafi verið gert.';
        SourceUnguardedNextStepTxt: Label 'Add the Success condition noOfRecords GreaterThan 0 to step %1, beside status Equals Success, in the same group.', Comment = '%1 = step no, is-IS=Bættu árangursskilyrðinu noOfRecords GreaterThan 0 við skref %1, við hlið status Equals Success, í sama hópi.';
        UnsafeForEachWriteMsg: Label 'Step %1 (%2) writes for every item of an array that an earlier forEach Check step %3 decides on, but Skip If Step Failed is not set to %3. Next Step edges apply once per step, not per item, so this step runs for all items, also those the check answered no. Set Skip If Step Failed to %3 on step %1.', Comment = '%1 = step no, %2 = message type, %3 = check step no, is-IS=Skref %1 (%2) skrifar fyrir öll atriði fylkis sem forEach-athugunarskref %3 á undan tekur ákvörðun um, en Sleppa ef skref mistókst er ekki stillt á %3. Næsta skref gildir einu sinni fyrir skrefið, ekki fyrir hvert atriði, svo þetta skref keyrir fyrir öll atriði, líka þau sem athugunin svaraði nei. Stilltu Sleppa ef skref mistókst á %3 í skrefi %1.';
        UnsafeForEachWriteNextStepTxt: Label 'Set Skip If Step Failed to %1 on step %2.', Comment = '%1 = check step no, %2 = write step no, is-IS=Stilltu Sleppa ef skref mistókst á %1 í skrefi %2.';
}
