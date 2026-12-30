namespace Origo.Bifrost.Orchestrator;

using System.Utilities;

/// <summary>
/// The question of a confirmation step (#559): builds the saved question with its choices, asks it in Business Central
/// and checks an answer. The dialog and Orchestrator.Playbook.Resume use the same check.
/// </summary>
codeunit 10035126 "Playbook Question ori"
{
    Access = Internal;

    var
        AnswerToken: JsonToken;
        AnswerGiven: Boolean;
        AnswerRefused: Boolean;
        AnswerText: Text;
        AnswerName: Text;
        ExpectedText: Text;
        NextStepText: Text;
        QuestionTok: Label 'question', Locked = true;
        NameTok: Label 'name', Locked = true;
        LabelTok: Label 'label', Locked = true;
        ChoicesTok: Label 'choices', Locked = true;
        AllowOtherTok: Label 'allowOther', Locked = true;
        RequiredTok: Label 'required', Locked = true;
        PatternTok: Label 'pattern', Locked = true;
        AnswerTok: Label 'answer', Locked = true;
        FullMatchTok: Label '\A(?:%1)\z', Locked = true, Comment = '%1 = the pattern of the step.';
        NameInvalidErr: Label 'Step %1 has the Answer Name %2. Use a letter first, then letters and digits (A-Z, a-z, 0-9).', Comment = '%1 = step number, %2 = answer name, is-IS=Skref %1 er með heiti svars %2. Notaðu fyrst bókstaf, síðan bókstafi og tölustafi (A-Z, a-z, 0-9).';
        PatternInvalidErr: Label 'The Answer Pattern of step %1 is not a valid regular expression, or it starts with @.', Comment = '%1 = step number, is-IS=Mynstur svars í skrefi %1 er ekki gild regluleg segð eða byrjar á @.';
        PathInvalidErr: Label 'Choices From of step %1 is %2. Use one workspace path that starts with @, for example @50.result.', Comment = '%1 = step number, %2 = path, is-IS=Valkostir úr í skrefi %1 er %2. Notaðu eina vinnusvæðisslóð sem byrjar á @, til dæmis @50.result.';
        ListMissingErr: Label 'Step %1 cannot ask its question: %2 is not in the workspace.', Comment = '%1 = step number, %2 = path, is-IS=Skref %1 getur ekki spurt spurningar sinnar: %2 er ekki í vinnusvæðinu.';
        NotListErr: Label 'Step %1 cannot ask its question: %2 is not a list.', Comment = '%1 = step number, %2 = path, is-IS=Skref %1 getur ekki spurt spurningar sinnar: %2 er ekki listi.';
        EntryErr: Label 'Step %1 cannot ask its question: entry %2 of %3 has no text of 1 to 250 characters in the Choice Property.', Comment = '%1 = step number, %2 = position in the list, %3 = path, is-IS=Skref %1 getur ekki spurt spurningar sinnar: færsla %2 í %3 hefur engan texta með 1 til 250 stöfum í eigind valkosts.';
        EntryTextErr: Label 'Step %1 cannot ask its question: entry %2 of %3 is not a text of 1 to 250 characters. Set the Choice Property when the entries are objects.', Comment = '%1 = step number, %2 = position in the list, %3 = path, is-IS=Skref %1 getur ekki spurt spurningar sinnar: færsla %2 í %3 er ekki texti með 1 til 250 stöfum. Settu eigind valkosts þegar færslurnar eru hlutir.';
        TooManyErr: Label 'Step %1 cannot ask its question: %2 has more than %3 different choices.', Comment = '%1 = step number, %2 = path, %3 = largest number of choices, is-IS=Skref %1 getur ekki spurt spurningar sinnar: %2 hefur fleiri en %3 mismunandi valkosti.';
        NoChoicesErr: Label 'Step %1 needs an answer, but there is nothing to choose from and another value is not allowed.', Comment = '%1 = step number, is-IS=Skref %1 þarf svar en það er ekkert til að velja úr og annað gildi er ekki leyft.';
        NoQuestionErr: Label 'This confirmation step asks no question, so it takes no answer.', Comment = 'is-IS=Þetta staðfestingarskref spyr einskis og tekur því ekki við svari.';
        WithRejectErr: Label 'answer cannot be used together with reject.', Comment = 'is-IS=Ekki er hægt að nota answer með reject.';
        ShapeErr: Label 'answer must be an object.', Comment = 'is-IS=answer verður að vera hlutur.';
        UnknownNameErr: Label 'answer has the unknown name %1. This question has the name %2.', Comment = '%1 = name in the request, %2 = name of the question, is-IS=answer er með óþekkta heitið %1. Þessi spurning hefur heitið %2.';
        NotTextErr: Label 'The value of %1 in answer must be text.', Comment = '%1 = name of the question, is-IS=Gildi %1 í answer verður að vera texti.';
        RequiredErr: Label 'A value is needed for %1 before the run can be confirmed. The run is still waiting.', Comment = '%1 = label of the question, is-IS=Gildi vantar fyrir %1 áður en hægt er að staðfesta keyrsluna. Keyrslan bíður enn.';
        TooLongErr: Label 'The value for %1 has more than 250 characters. The run is still waiting.', Comment = '%1 = label of the question, is-IS=Gildið fyrir %1 er lengra en 250 stafir. Keyrslan bíður enn.';
        NotChoiceErr: Label 'The value for %1 is not in the list, and another value is not allowed. The run is still waiting.', Comment = '%1 = label of the question, is-IS=Gildið fyrir %1 er ekki í listanum og annað gildi er ekki leyft. Keyrslan bíður enn.';
        NoMatchErr: Label 'The value for %1 does not match the pattern %2. The run is still waiting.', Comment = '%1 = label of the question, %2 = regular expression, is-IS=Gildið fyrir %1 passar ekki við mynstrið %2. Keyrslan bíður enn.';
        TimeLimitErr: Label 'The value for %1 could not be compared with the pattern within the time limit. The run is still waiting.', Comment = '%1 = label of the question, is-IS=Ekki tókst að bera gildið fyrir %1 saman við mynstrið innan tímamarka. Keyrslan bíður enn.';
        AnswerExpectedTok: Label '{"%1":"text"}', Locked = true, Comment = '%1 = name of the question.';
        NoAnswerExpectedTxt: Label 'no answer', Comment = 'is-IS=ekkert svar';
        AnswerNextTxt: Label 'Read question with Orchestrator.Playbook.GetRun, then call Resume again with an answer that fits it.', Comment = 'is-IS=Lestu question með Orchestrator.Playbook.GetRun og kallaðu síðan aftur á Resume með svari sem passar við hana.';
        NoAnswerNextTxt: Label 'Call Resume again without answer.', Comment = 'is-IS=Kallaðu aftur á Resume án answer.';

    // ---- The step ----

    /// <summary>The largest number of different choices.</summary>
    internal procedure MaxChoices(): Integer
    begin
        exit(1000);
    end;

    /// <summary>A letter first, then letters and digits: the characters a reference path can read.</summary>
    internal procedure IsValidName(Name: Text): Boolean
    var
        JsonHelper: Codeunit "Playbook JSON Helper ori";
        Position: Integer;
    begin
        if Name = '' then
            exit(false);
        if Name[1] in ['0' .. '9'] then
            exit(false);
        for Position := 1 to StrLen(Name) do
            if not JsonHelper.IsReferenceLetterOrDigit(Name[Position]) then
                exit(false);
        exit(true);
    end;

    /// <summary>One workspace path with @ first. @collect:N is not a path; a Transform step makes such a list.</summary>
    internal procedure IsValidPath(Path: Text): Boolean
    var
        JsonHelper: Codeunit "Playbook JSON Helper ori";
        Position: Integer;
    begin
        if (StrLen(Path) < 2) or not Path.StartsWith('@') then
            exit(false);
        for Position := 2 to StrLen(Path) do
            if not JsonHelper.IsReferencePathChar(Path[Position]) then
                exit(false);
        exit(true);
    end;

    /// <summary>True when the pattern is empty or can be used.</summary>
    internal procedure IsValidPattern(Pattern: Text): Boolean
    var
        Regex: Codeunit Regex;
    begin
        if Pattern = '' then
            exit(true);
        exit(CompileFullMatch(Pattern, Regex));
    end;

    internal procedure NameInvalidText(Step: Record "Playbook Step ori"): Text
    begin
        exit(StrSubstNo(NameInvalidErr, Step."Step No.", Step."Answer Name"));
    end;

    internal procedure PathInvalidText(Step: Record "Playbook Step ori"): Text
    begin
        exit(StrSubstNo(PathInvalidErr, Step."Step No.", Step."Choices From"));
    end;

    internal procedure PatternInvalidText(Step: Record "Playbook Step ori"): Text
    begin
        exit(StrSubstNo(PatternInvalidErr, Step."Step No."));
    end;

    internal procedure NoChoicesText(Step: Record "Playbook Step ori"): Text
    begin
        exit(StrSubstNo(NoChoicesErr, Step."Step No."));
    end;

    /// <summary>
    /// Saves the question with the run when the step has an Answer Name. Raises an error, before the run waits, when the
    /// question cannot be asked. No error repeats a value of the list.
    /// </summary>
    /// <param name="Step">The confirmation step.</param>
    /// <param name="LabelText">The Answer Label with its references filled in.</param>
    /// <param name="State">The state that is saved with the run.</param>
    internal procedure AddQuestion(Step: Record "Playbook Step ori"; LabelText: Text; var State: JsonObject)
    var
        Question: JsonObject;
        Choices: JsonArray;
    begin
        if Step."Answer Name" = '' then
            exit;
        if not IsValidName(Step."Answer Name") then
            Error(NameInvalidText(Step));
        if not IsValidPattern(Step."Answer Pattern") then
            Error(PatternInvalidText(Step));
        if Step."Choices From" <> '' then
            ReadChoices(Step, Choices);
        if (Choices.Count() = 0) and Step."Answer Required" and not Step."Allow Another Value" then
            Error(NoChoicesText(Step));
        Question.Add(NameTok, Step."Answer Name");
        Question.Add(LabelTok, LabelText);
        Question.Add(ChoicesTok, Choices);
        Question.Add(AllowOtherTok, Step."Allow Another Value");
        Question.Add(RequiredTok, Step."Answer Required");
        Question.Add(PatternTok, Step."Answer Pattern");
        State.Add(QuestionTok, Question);
    end;

    local procedure ReadChoices(Step: Record "Playbook Step ori"; var Choices: JsonArray)
    var
        Workspace: Codeunit "Playbook Workspace ori";
        Seen: Dictionary of [Text, Boolean];
        ListToken: JsonToken;
        Entry: JsonToken;
        Value: Text;
        EntryNo: Integer;
    begin
        if not IsValidPath(Step."Choices From") then
            Error(PathInvalidText(Step));
        if not Workspace.GetToken(CopyStr(Step."Choices From", 2), ListToken) then
            Error(ListMissingErr, Step."Step No.", Step."Choices From");
        if not ListToken.IsArray() then
            Error(NotListErr, Step."Step No.", Step."Choices From");
        foreach Entry in ListToken.AsArray() do begin
            EntryNo += 1;
            if not ReadChoice(Entry, Step."Choice Property", Value) then
                if Step."Choice Property" = '' then
                    Error(EntryTextErr, Step."Step No.", EntryNo, Step."Choices From")
                else
                    Error(EntryErr, Step."Step No.", EntryNo, Step."Choices From");
            if not Seen.ContainsKey(Value) then begin
                if Seen.Count() = MaxChoices() then
                    Error(TooManyErr, Step."Step No.", Step."Choices From", MaxChoices());
                Seen.Add(Value, true);
                Choices.Add(Value);
            end;
        end;
    end;

    local procedure ReadChoice(Entry: JsonToken; PropertyPath: Text; var Value: Text): Boolean
    var
        JsonHelper: Codeunit "Playbook JSON Helper ori";
    begin
        Value := '';
        if PropertyPath <> '' then begin
            if not Entry.IsObject() then
                exit(false);
            if not JsonHelper.ResolveJsonPath(Entry.AsObject(), PropertyPath, Entry) then
                exit(false);
        end;
        if not IsText(Entry) then
            exit(false);
        Value := Entry.AsValue().AsText().Trim();
        exit(StrLen(Value) in [1 .. 250]);
    end;

    // ---- The answer ----

    /// <summary>The question of a waiting run. False when the step asks none, also for a run saved before #559.</summary>
    internal procedure GetQuestion(State: JsonObject; var Question: JsonObject): Boolean
    var
        Token: JsonToken;
    begin
        if not State.Get(QuestionTok, Token) then
            exit(false);
        Question := Token.AsObject();
        exit(true);
    end;

    /// <summary>The answer property as it was sent.</summary>
    internal procedure SetAnswer(NewAnswer: JsonToken)
    begin
        AnswerToken := NewAnswer;
        AnswerGiven := true;
        if AnswerToken.IsValue() then
            AnswerGiven := not AnswerToken.AsValue().IsNull();
    end;

    /// <summary>Checks the answer and changes nothing. Left out, null, {} and an empty text mean no answer.</summary>
    /// <param name="State">The saved state of the run.</param>
    /// <param name="IsReject">True when the run is rejected.</param>
    /// <param name="Refusal">Receives why the answer is refused.</param>
    internal procedure CheckAnswer(State: JsonObject; IsReject: Boolean; var Refusal: Text): Boolean
    var
        Question: JsonObject;
        HasQuestion: Boolean;
    begin
        AnswerText := '';
        AnswerName := '';
        AnswerRefused := false;
        if IsReject then begin
            if AnswerGiven then
                exit(Refuse(WithRejectErr, NoAnswerExpectedTxt, NoAnswerNextTxt, Refusal));
            exit(true);
        end;
        HasQuestion := GetQuestion(State, Question);
        if AnswerGiven and not AnswerToken.IsObject() then
            exit(Refuse(ShapeErr, 'object', AnswerNextTxt, Refusal));
        if not HasQuestion then begin
            if AnswerGiven then
                if AnswerToken.AsObject().Keys().Count() > 0 then
                    exit(Refuse(NoQuestionErr, NoAnswerExpectedTxt, NoAnswerNextTxt, Refusal));
            exit(true);
        end;
        AnswerName := Question.GetText(NameTok);
        if not ReadAnswer(Refusal) then
            exit(false);
        exit(CheckValue(Question, Refusal));
    end;

    local procedure ReadAnswer(var Refusal: Text): Boolean
    var
        ValueToken: JsonToken;
        ReceivedName: Text;
    begin
        if not AnswerGiven then
            exit(true);
        foreach ReceivedName in AnswerToken.AsObject().Keys() do begin
            if ReceivedName <> AnswerName then
                exit(RefuseValue(StrSubstNo(UnknownNameErr, ReceivedName, AnswerName), Refusal));
            AnswerToken.AsObject().Get(ReceivedName, ValueToken);
            if not IsNull(ValueToken) then begin
                if not IsText(ValueToken) then
                    exit(RefuseValue(StrSubstNo(NotTextErr, AnswerName), Refusal));
                AnswerText := ValueToken.AsValue().AsText().Trim();
            end;
        end;
        exit(true);
    end;

    local procedure CheckValue(Question: JsonObject; var Refusal: Text): Boolean
    var
        Regex: Codeunit Regex;
        Shown: Text;
        Pattern: Text;
        Matches: Boolean;
    begin
        Shown := GetShownLabel(Question);
        if AnswerText = '' then begin
            if Question.GetBoolean(RequiredTok) then
                exit(RefuseValue(StrSubstNo(RequiredErr, Shown), Refusal));
            exit(true);
        end;
        if StrLen(AnswerText) > 250 then
            exit(RefuseValue(StrSubstNo(TooLongErr, Shown), Refusal));
        if IsChoice(Question, AnswerText) then
            exit(true);
        if not Question.GetBoolean(AllowOtherTok) then
            exit(RefuseValue(StrSubstNo(NotChoiceErr, Shown), Refusal));
        Pattern := Question.GetText(PatternTok);
        if Pattern = '' then
            exit(true);
        if CompileFullMatch(Pattern, Regex) then
            if not TryMatch(Regex, AnswerText, Matches) then
                exit(RefuseValue(StrSubstNo(TimeLimitErr, Shown), Refusal));
        if not Matches then
            exit(RefuseValue(StrSubstNo(NoMatchErr, Shown, Pattern), Refusal));
        exit(true);
    end;

    /// <summary>The label, or the name when the step has no label.</summary>
    internal procedure GetShownLabel(Question: JsonObject): Text
    begin
        if Question.GetText(LabelTok).Trim() <> '' then
            exit(Question.GetText(LabelTok));
        exit(Question.GetText(NameTok));
    end;

    local procedure IsChoice(Question: JsonObject; Value: Text): Boolean
    var
        Choice: JsonToken;
    begin
        foreach Choice in Question.GetArray(ChoicesTok) do
            if Choice.AsValue().AsText() = Value then
                exit(true);
        exit(false);
    end;

    local procedure RefuseValue(MessageText: Text; var Refusal: Text): Boolean
    begin
        exit(Refuse(MessageText, StrSubstNo(AnswerExpectedTok, AnswerName), AnswerNextTxt, Refusal));
    end;

    local procedure Refuse(MessageText: Text; Expected: Text; NextStep: Text; var Refusal: Text): Boolean
    begin
        AnswerRefused := true;
        Refusal := MessageText;
        ExpectedText := Expected;
        NextStepText := NextStep;
        exit(false);
    end;

    /// <summary>True when the last check refused the answer itself; then what was expected and what to do next.</summary>
    internal procedure GetRefusalDetails(var Expected: Text; var NextStep: Text): Boolean
    begin
        Expected := ExpectedText;
        NextStep := NextStepText;
        exit(AnswerRefused);
    end;

    /// <summary>Writes the checked answer where later steps read it: @step.answer.name. An empty text when there is no value.</summary>
    /// <param name="StepNo">The confirmation step.</param>
    /// <param name="State">The saved state of the run.</param>
    internal procedure StoreAnswer(StepNo: Integer; var State: JsonObject)
    var
        StepData: JsonObject;
        Answer: JsonObject;
        WorkspaceData: JsonObject;
        Token: JsonToken;
        StepKey: Text;
    begin
        if AnswerName = '' then
            exit;
        Answer.Add(AnswerName, AnswerText);
        WorkspaceData := State.GetObject('workspace');
        StepKey := Format(StepNo, 0, 9);
        if WorkspaceData.Get(StepKey, Token) then begin
            if Token.IsObject() then
                StepData := Token.AsObject().Clone().AsObject();
            WorkspaceData.Remove(StepKey);
        end;
        if StepData.Contains(AnswerTok) then
            StepData.Remove(AnswerTok);
        StepData.Add(AnswerTok, Answer);
        WorkspaceData.Add(StepKey, StepData);
        State.Replace('workspace', WorkspaceData);
    end;

    /// <summary>The checked answer for the step log, with secrets masked by name. Empty when the step asked nothing.</summary>
    internal procedure GetLogText() Result: Text
    var
        LogMgt: Codeunit "Playbook Log Mgt ori";
        Answer: JsonObject;
        Content: JsonObject;
    begin
        if AnswerName = '' then
            exit('');
        Answer.Add(AnswerName, AnswerText);
        Content.Add(AnswerTok, Answer);
        Content.WriteTo(Result);
        exit(LogMgt.MaskSecrets(Result));
    end;

    // ---- The dialog ----

    /// <summary>Asks the question in Business Central. False when the user cancels.</summary>
    /// <param name="Question">The saved question.</param>
    /// <param name="Title">The title of the confirmation.</param>
    internal procedure Ask(Question: JsonObject; Title: Text): Boolean
    var
        AnswerPage: Page "Playbook Answer ori";
        Answer: JsonObject;
    begin
        AnswerPage.SetQuestion(Title, GetShownLabel(Question), Question.GetArray(ChoicesTok));
        if AnswerPage.RunModal() <> Action::OK then
            exit(false);
        Answer.Add(Question.GetText(NameTok), AnswerPage.GetAnswer());
        SetAnswer(Answer.AsToken());
        exit(true);
    end;

    // ---- Helpers ----

    local procedure CompileFullMatch(Pattern: Text; var Regex: Codeunit Regex): Boolean
    var
        TransformText: Codeunit "Transform Text ori";
        Reason: Text;
    begin
        // The pattern must be valid on its own, not only inside the group that is put around it.
        if not TransformText.CompilePattern(Pattern, Regex, Reason) then
            exit(false);
        exit(TransformText.CompilePattern(StrSubstNo(FullMatchTok, Pattern), Regex, Reason));
    end;

    [TryFunction]
    local procedure TryMatch(var Regex: Codeunit Regex; Value: Text; var Matches: Boolean)
    begin
        Matches := Regex.IsMatch(Value);
    end;

    local procedure IsNull(Token: JsonToken): Boolean
    begin
        if not Token.IsValue() then
            exit(false);
        exit(Token.AsValue().IsNull());
    end;

    local procedure IsText(Token: JsonToken): Boolean
    var
        Serialized: Text;
    begin
        if not Token.IsValue() then
            exit(false);
        Token.WriteTo(Serialized);
        exit(Serialized.StartsWith('"'));
    end;
}
