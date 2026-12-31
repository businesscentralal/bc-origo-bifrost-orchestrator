namespace Origo.Bifrost.Orchestrator;

/// <summary>The checks of Orchestrator.Playbook.Verify for the question of a confirmation step (#559).</summary>
codeunit 10035127 "Playbook Question Verify ori"
{
    Access = Internal;
    Permissions = tabledata "Playbook Step ori" = R,
                  tabledata "Playbook Condition ori" = R;

    var
        NameNextTxt: Label 'Change Answer Name on the step, for example to plate.', Comment = 'is-IS=Breyttu Heiti svars í skrefinu, til dæmis í plate.';
        PathNextTxt: Label 'Change Choices From on the step. A Transform step can make the list first.', Comment = 'is-IS=Breyttu Valkostir úr í skrefinu. Umbreytingarskref getur búið listann til á undan.';
        PatternNextTxt: Label 'Change Answer Pattern on the step, or clear it. Write [@] for a pattern that starts with the character @.', Comment = 'is-IS=Breyttu Mynstur svars í skrefinu eða hreinsaðu það. Skrifaðu [@] fyrir mynstur sem byrjar á stafnum @.';
        NoChoicesNextTxt: Label 'Fill in Choices From, or turn on Allow Another Value.', Comment = 'is-IS=Fylltu út Valkostir úr eða kveiktu á Leyfa annað gildi.';
        OnlyEmptyMsg: Label 'Step %1 asks a question that can only be left empty: there is nothing to choose from and another value is not allowed.', Comment = '%1 = step number, is-IS=Skref %1 spyr spurningar sem aðeins er hægt að skilja eftir auða: það er ekkert til að velja úr og annað gildi er ekki leyft.';
        WithoutNameMsg: Label 'Step %1 has settings for a question but no Answer Name, so it asks nothing.', Comment = '%1 = step number, is-IS=Skref %1 er með stillingar fyrir spurningu en ekkert Heiti svars og spyr því einskis.';
        WithoutNameNextTxt: Label 'Fill in Answer Name, or clear the other settings of the question.', Comment = 'is-IS=Fylltu út Heiti svars eða hreinsaðu aðrar stillingar spurningarinnar.';
        UnknownAnswerMsg: Label 'Step %1 reads %2, but step %3 gives no such answer.', Comment = '%1 = step number, %2 = reference, %3 = referenced step number, is-IS=Skref %1 les %2 en skref %3 gefur ekkert slíkt svar.';
        UnknownAnswerNextTxt: Label 'Read an answer of an earlier Wait for Confirmation step as @<step>.answer.<Answer Name>. The name is compared with upper and lower case.', Comment = 'is-IS=Lestu svar fyrra skrefs af gerðinni Bíða eftir staðfestingu sem @<skref>.answer.<Heiti svars>. Gerður er greinarmunur á há- og lágstöfum í heitinu.';

    /// <summary>Checks the question of one confirmation step. Nothing is reported for a step without question settings.</summary>
    /// <param name="Step">The confirmation step.</param>
    /// <param name="Findings">Receives the findings.</param>
    internal procedure CheckStep(Step: Record "Playbook Step ori"; var Findings: JsonArray)
    var
        Question: Codeunit "Playbook Question ori";
        Verify: Codeunit "Playbook Verify ori";
    begin
        if Step."Answer Name" = '' then begin
            if (Step."Answer Label" <> '') or (Step."Choices From" <> '') or (Step."Choice Property" <> '') or
               Step."Allow Another Value" or Step."Answer Required" or (Step."Answer Pattern" <> '')
            then
                Verify.AddFinding(Findings, Verify.WarningSeverity(), Step."Step No.", 'AnswerSettingsWithoutName',
                    StrSubstNo(WithoutNameMsg, Step."Step No."), WithoutNameNextTxt, Step.Disabled);
            exit;
        end;
        if not Question.IsValidName(Step."Answer Name") then
            Verify.AddFinding(Findings, Verify.ErrorSeverity(), Step."Step No.", 'AnswerNameInvalid', Question.NameInvalidText(Step), NameNextTxt, Step.Disabled);
        if Step."Choices From" <> '' then
            if not Question.IsValidPath(Step."Choices From") then
                Verify.AddFinding(Findings, Verify.ErrorSeverity(), Step."Step No.", 'AnswerChoicesPathInvalid', Question.PathInvalidText(Step), PathNextTxt, Step.Disabled);
        if not Question.IsValidPattern(Step."Answer Pattern") then
            Verify.AddFinding(Findings, Verify.ErrorSeverity(), Step."Step No.", 'AnswerPatternInvalid', Question.PatternInvalidText(Step), PatternNextTxt, Step.Disabled);
        if (Step."Choices From" = '') and not Step."Allow Another Value" then
            if Step."Answer Required" then
                Verify.AddFinding(Findings, Verify.ErrorSeverity(), Step."Step No.", 'AnswerWithoutChoices', Question.NoChoicesText(Step), NoChoicesNextTxt, Step.Disabled)
            else
                Verify.AddFinding(Findings, Verify.WarningSeverity(), Step."Step No.", 'AnswerWithoutChoices',
                    StrSubstNo(OnlyEmptyMsg, Step."Step No."), NoChoicesNextTxt, Step.Disabled);
    end;

    /// <summary>
    /// @N.answer.name on a confirmation step N: the step must ask a question with exactly that name. Reported once per name
    /// as the error UnknownFieldReference. @N.data is checked by Playbook Edit Verify.
    /// </summary>
    /// <param name="Step">The step that reads the answer.</param>
    /// <param name="ConfirmStepNo">The confirmation step.</param>
    /// <param name="Segments">The parts of the path; the first is the step number.</param>
    /// <param name="Seen">What has been reported for the step.</param>
    /// <param name="Findings">Receives the finding.</param>
    internal procedure CheckReference(Step: Record "Playbook Step ori"; ConfirmStepNo: Integer; Segments: List of [Text]; var Seen: List of [Text]; var Findings: JsonArray)
    var
        ConfirmStep: Record "Playbook Step ori";
        EditVerify: Codeunit "Playbook Edit Verify ori";
        Verify: Codeunit "Playbook Verify ori";
        Reference: Text;
        Segment: Text;
    begin
        // #560: @N.data is the editable list of the step.
        if EditVerify.IsDataReference(Segments) then begin
            EditVerify.CheckReference(Step, ConfirmStepNo, Seen, Findings);
            exit;
        end;
        ConfirmStep.SetLoadFields("Answer Name");
        ConfirmStep.Get(Step."Playbook Code", ConfirmStepNo);
        if (ConfirmStep."Answer Name" <> '') and (Segments.Get(2) = 'answer') then begin
            if Segments.Count() = 2 then
                exit;
            if Segments.Get(3) = ConfirmStep."Answer Name" then
                if Segments.Count() = 3 then
                    exit;
        end;
        foreach Segment in Segments do
            if Reference = '' then
                Reference := '@' + Segment
            else
                Reference += '.' + Segment;
        if Seen.Contains(Reference) then
            exit;
        Seen.Add(Reference);
        Verify.AddFinding(Findings, Verify.ErrorSeverity(), Step."Step No.", 'UnknownFieldReference',
            StrSubstNo(UnknownAnswerMsg, Step."Step No.", Reference, ConfirmStepNo), UnknownAnswerNextTxt, Step.Disabled);
    end;

    /// <summary>Start conditions name a workspace path without @. Only a path into a confirmation step is judged.</summary>
    /// <param name="Step">The step with the conditions.</param>
    /// <param name="Seen">What has been reported for the step.</param>
    /// <param name="Findings">Receives the findings.</param>
    internal procedure CheckStartConditions(Step: Record "Playbook Step ori"; var Seen: List of [Text]; var Findings: JsonArray)
    var
        Condition: Record "Playbook Condition ori";
        ConfirmStep: Record "Playbook Step ori";
        Segments: List of [Text];
        StepNo: Integer;
    begin
        Condition.ReadIsolation := IsolationLevel::ReadCommitted;
        Condition.FilterForStep(Step."Playbook Code", Step."Step No.", "Playbook Cond. Type ori"::Start);
        Condition.SetLoadFields(Path);
        ConfirmStep.SetLoadFields("Step Kind", Disabled);
        if Condition.FindSet() then
            repeat
                Segments := Condition.Path.Split('.');
                if (Segments.Count() > 1) and Evaluate(StepNo, Segments.Get(1), 9) then
                    if StepNo < Step."Step No." then
                        if ConfirmStep.Get(Step."Playbook Code", StepNo) then
                            if (ConfirmStep."Step Kind" = ConfirmStep."Step Kind"::WaitForConfirmation) and not ConfirmStep.Disabled then
                                CheckReference(Step, StepNo, Segments, Seen, Findings);
            until Condition.Next() = 0;
    end;
}
