/// <summary>
/// The rules of the try-again setting on a playbook step (issue #430): which steps may have it and its limits. Verify
/// reports each problem as an error, and the runner refuses the same problems before step 1.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

codeunit 10035512 "Playbook Retry Verify ori"
{
    Access = Internal;
    Permissions = tabledata "Playbook Step ori" = R,
                  tabledata "Playbook Condition ori" = R;

    var
        MissingConditionMsg: Label 'Step %1 tries again until it is done, but has no Done condition.', Comment = '%1 = step no, is-IS=Skref %1 reynir aftur þar til því er lokið en hefur ekkert skilyrði af gerðinni Lokið.';
        MissingConditionNextTxt: Label 'Add a condition of type Done to the step, for example status Equals delivered.', Comment = 'is-IS=Bættu skilyrði af gerðinni Lokið við skrefið, til dæmis status Jafnt og delivered.';
        IntervalMsg: Label 'Step %1 must wait between 1 and %2 minutes between attempts; it is set to %3.', Comment = '%1 = step no, %2 = largest number of minutes, %3 = minutes set, is-IS=Skref %1 verður að bíða í 1 til %2 mínútur milli tilrauna; stillt er á %3.';
        AttemptsMsg: Label 'Step %1 must have between 2 and %2 attempts; it is set to %3.', Comment = '%1 = step no, %2 = largest number of attempts, %3 = attempts set, is-IS=Skref %1 verður að hafa 2 til %2 tilraunir; stillt er á %3.';
        LimitsNextTxt: Label 'Set Retry Every (Minutes) and Max Attempts on the step.', Comment = 'is-IS=Stilltu Reyna á (mínútna) fresti og Hámarksfjölda tilrauna á skrefinu.';
        TotalMsg: Label 'Step %1 could wait %2 minutes in total. The largest total is %3 minutes (7 days).', Comment = '%1 = step no, %2 = total minutes, %3 = largest total, is-IS=Skref %1 gæti beðið í %2 mínútur alls. Hámarkið er %3 mínútur (7 dagar).';
        TotalNextTxt: Label 'Use fewer attempts or fewer minutes between them.', Comment = 'is-IS=Notaðu færri tilraunir eða færri mínútur á milli þeirra.';
        ShapeMsg: Label 'Step %1 cannot try again: only a single Message step can, not a For Each, Paged or Transform step or a step inside a paged block.', Comment = '%1 = step no, is-IS=Skref %1 getur ekki reynt aftur: aðeins stakt skilaboðaskref getur það, ekki ítrað, síðað eða umbreytingarskref né skref innan síðaðrar blokkar.';
        ShapeNextTxt: Label 'Turn Retry Until Done off, or move the question to a single Message step of its own.', Comment = 'is-IS=Slökktu á Reyna þar til lokið, eða færðu fyrirspurnina í stakt skilaboðaskref.';
        GroupMsg: Label 'Step %1 cannot try again inside a Commit After Step group.', Comment = '%1 = step no, is-IS=Skref %1 getur ekki reynt aftur innan hóps með Bóka eftir skref.';
        GroupNextTxt: Label 'Take the step out of the group: turn Commit After Step on for it and for the step before it.', Comment = 'is-IS=Taktu skrefið úr hópnum: kveiktu á Bóka eftir skref fyrir það og skrefið á undan.';
        UnsafeMsg: Label 'Step %1 cannot try again: %2 is not declared safe to repeat.', Comment = '%1 = step no, %2 = message type, is-IS=Skref %1 getur ekki reynt aftur: %2 er ekki skráð sem öruggt að endurtaka.';
        UnsafeNextTxt: Label 'Try again only on a message type that reads, or that writes and is declared idempotent. Send in one step and ask for the status in the next.', Comment = 'is-IS=Reyndu aðeins aftur með skilaboðagerð sem les, eða sem skrifar og er skráð endurtakanleg. Sendu í einu skrefi og spurðu um stöðuna í því næsta.';
        SubPlaybookMsg: Label 'Step %1 runs playbook %2, which has a step that tries again. A playbook that waits cannot run inside another playbook.', Comment = '%1 = step no, %2 = playbook code, is-IS=Skref %1 keyrir keðjuna %2, sem er með skref sem reynir aftur. Keðja sem bíður getur ekki keyrt innan annarrar keðju.';
        SubPlaybookNextTxt: Label 'Start it with Orchestrator.Playbook.Enqueue instead, or move its steps into this playbook.', Comment = 'is-IS=Ræstu hana með Orchestrator.Playbook.Enqueue í staðinn, eða færðu skref hennar í þessa keðju.';
        UnusedConditionMsg: Label 'Step %1 has a Done condition, but Retry Until Done is off, so the condition is never read.', Comment = '%1 = step no, is-IS=Skref %1 hefur skilyrði af gerðinni Lokið en slökkt er á Reyna þar til lokið, svo skilyrðið er aldrei lesið.';
        UnusedConditionNextTxt: Label 'Turn Retry Until Done on, or delete the condition.', Comment = 'is-IS=Kveiktu á Reyna þar til lokið, eða eyddu skilyrðinu.';

    /// <summary>The largest number of minutes between two attempts.</summary>
    procedure MaxIntervalMinutes(): Integer
    begin
        exit(1440);
    end;

    /// <summary>The largest number of attempts, the first run included.</summary>
    procedure MaxAttempts(): Integer
    begin
        exit(1000);
    end;

    /// <summary>The longest time a step may wait, in minutes: 7 days.</summary>
    procedure MaxTotalMinutes(): Integer
    begin
        exit(10080);
    end;

    /// <summary>Adds every problem of the try-again setting on one step as a Verify finding.</summary>
    /// <param name="Step">The step to check, with all fields loaded.</param>
    /// <param name="Findings">Receives the findings.</param>
    procedure CheckStep(Step: Record "Playbook Step ori"; var Findings: JsonArray)
    var
        Verify: Codeunit "Playbook Verify ori";
        HasDone: Boolean;
        SubPlaybookCode: Code[20];
        TotalMinutes: BigInteger;
    begin
        SubPlaybookCode := GetWaitingSubPlaybook(Step);
        if SubPlaybookCode <> '' then
            AddError(Step, Findings, 'RetryInSubPlaybook', StrSubstNo(SubPlaybookMsg, Step."Step No.", SubPlaybookCode), SubPlaybookNextTxt);

        HasDone := Step.HasConditions("Playbook Cond. Type ori"::Done);
        if not Step."Retry Until Done" then begin
            if HasDone then
                Verify.AddFinding(Findings, Verify.WarningSeverity(), Step."Step No.", 'DoneConditionWithoutRetry',
                    StrSubstNo(UnusedConditionMsg, Step."Step No."), UnusedConditionNextTxt, Step.Disabled);
            exit;
        end;

        if not HasDone then
            AddError(Step, Findings, 'RetryConditionMissing', StrSubstNo(MissingConditionMsg, Step."Step No."), MissingConditionNextTxt);
        if not (Step."Retry Every (Minutes)" in [1 .. MaxIntervalMinutes()]) then
            AddError(Step, Findings, 'RetryIntervalInvalid', StrSubstNo(IntervalMsg, Step."Step No.", MaxIntervalMinutes(), Step."Retry Every (Minutes)"), LimitsNextTxt);
        if not (Step."Max Attempts" in [2 .. MaxAttempts()]) then
            AddError(Step, Findings, 'RetryAttemptsInvalid', StrSubstNo(AttemptsMsg, Step."Step No.", MaxAttempts(), Step."Max Attempts"), LimitsNextTxt);
        TotalMinutes := Step."Retry Every (Minutes)";
        TotalMinutes := TotalMinutes * (Step."Max Attempts" - 1);
        if TotalMinutes > MaxTotalMinutes() then
            AddError(Step, Findings, 'RetryTotalTooLong', StrSubstNo(TotalMsg, Step."Step No.", TotalMinutes, MaxTotalMinutes()), TotalNextTxt);

        if (Step."Step Kind" <> Step."Step Kind"::Message) or Step.IsForEach() or Step.Paged or IsInPagedBlock(Step) then begin
            AddError(Step, Findings, 'RetryStepNotSingle', StrSubstNo(ShapeMsg, Step."Step No."), ShapeNextTxt);
            exit;
        end;
        if IsInCommitGroup(Step) then
            AddError(Step, Findings, 'RetryInCommitGroup', StrSubstNo(GroupMsg, Step."Step No."), GroupNextTxt);
        if not IsSafeToRepeat(Step."Message Type") then
            AddError(Step, Findings, 'RetryNotSafe', StrSubstNo(UnsafeMsg, Step."Step No.", Verify.GetTypeName(Step."Message Type")), UnsafeNextTxt);
    end;

    /// <summary>The finding codes of this feature in the order of the help table, so a test can compare them.</summary>
    procedure FindingCodes() Codes: List of [Text]
    begin
        Codes.Add('RetryConditionMissing');
        Codes.Add('RetryIntervalInvalid');
        Codes.Add('RetryAttemptsInvalid');
        Codes.Add('RetryTotalTooLong');
        Codes.Add('RetryStepNotSingle');
        Codes.Add('RetryInCommitGroup');
        Codes.Add('RetryNotSafe');
        Codes.Add('RetryInSubPlaybook');
        Codes.Add('DoneConditionWithoutRetry');
    end;

    /// <summary>True when an enabled step of the playbook tries again.</summary>
    /// <param name="PlaybookCode">The playbook.</param>
    procedure HasRetryStep(PlaybookCode: Code[20]): Boolean
    var
        Step: Record "Playbook Step ori";
    begin
        Step.SetRange("Playbook Code", PlaybookCode);
        Step.SetRange(Disabled, false);
        Step.SetRange("Retry Until Done", true);
        exit(not Step.IsEmpty());
    end;

    /// <summary>
    /// True when the effect contract of the type says that a repeat does no harm: effect read, or effect write with
    /// idempotent true. A missing or unknown contract is not safe.
    /// </summary>
    /// <param name="MessageType">The type the step dispatches.</param>
    procedure IsSafeToRepeat(MessageType: Enum "Message Type ori"): Boolean
    var
        Contract: Interface "Msg Contract ori";
        Effect: JsonObject;
    begin
        if not MessageType.Ordinals().Contains(MessageType.AsInteger()) then
            exit(false);
        Contract := MessageType;
        if not Contract.GetEffect(Effect) then
            exit(false);
        case GetValueText(Effect, 'effect') of
            'read':
                exit(true);
            'write':
                exit(GetValueText(Effect, 'idempotent') = 'true');
        end;
        exit(false);
    end;

    local procedure IsInPagedBlock(Step: Record "Playbook Step ori"): Boolean
    var
        PagedStep: Record "Playbook Step ori";
    begin
        PagedStep.SetRange("Playbook Code", Step."Playbook Code");
        PagedStep.SetRange(Disabled, false);
        PagedStep.SetRange(Paged, true);
        PagedStep.SetFilter("Step No.", '<%1', Step."Step No.");
        PagedStep.SetFilter("Page Through Step No.", '>=%1', Step."Step No.");
        exit(not PagedStep.IsEmpty());
    end;

    local procedure IsInCommitGroup(Step: Record "Playbook Step ori"): Boolean
    var
        Previous: Record "Playbook Step ori";
    begin
        if not Step."Commit After Step" then
            exit(true);
        Previous.SetLoadFields("Commit After Step");
        Previous.SetRange("Playbook Code", Step."Playbook Code");
        Previous.SetRange(Disabled, false);
        Previous.SetFilter("Step No.", '<%1', Step."Step No.");
        if Previous.FindLast() then
            exit(not Previous."Commit After Step");
        exit(false);
    end;

    /// <summary>The playbook this step runs inline, when it is named in the template and has a step that tries again.</summary>
    local procedure GetWaitingSubPlaybook(Step: Record "Playbook Step ori"): Code[20]
    var
        Request: JsonObject;
        CodeText: Text;
        SubPlaybookCode: Code[20];
    begin
        if (Step."Step Kind" <> Step."Step Kind"::Message) or (Step."Message Type" <> "Message Type ori"::"Orchestrator.Playbook.Run") then
            exit('');
        if not Request.ReadFrom(Step.GetRequestTemplate()) then
            exit('');
        CodeText := GetValueText(Request, 'playbookCode');
        if CodeText = '' then
            CodeText := GetValueText(Request, 'subject');
        if (CodeText = '') or (StrLen(CodeText) > MaxStrLen(SubPlaybookCode)) then
            exit('');
        SubPlaybookCode := CopyStr(CodeText, 1, MaxStrLen(SubPlaybookCode));
        if HasRetryStep(SubPlaybookCode) then
            exit(SubPlaybookCode);
        exit('');
    end;

    local procedure GetValueText(Source: JsonObject; PropertyName: Text): Text
    var
        Token: JsonToken;
        Result: Text;
    begin
        if not Source.Get(PropertyName, Token) then
            exit('');
        if not Token.IsValue() then
            exit('');
        if Token.AsValue().IsNull() or Token.AsValue().IsUndefined() then
            exit('');
        // The JSON literal, so that true is never a translated Yes.
        Token.WriteTo(Result);
        if Result.StartsWith('"') then
            exit(Token.AsValue().AsText());
        exit(Result);
    end;

    local procedure AddError(Step: Record "Playbook Step ori"; var Findings: JsonArray; FindingCode: Text; MessageText: Text; NextStepText: Text)
    var
        Verify: Codeunit "Playbook Verify ori";
    begin
        Verify.AddFinding(Findings, Verify.ErrorSeverity(), Step."Step No.", FindingCode, MessageText, NextStepText, Step.Disabled);
    end;
}
