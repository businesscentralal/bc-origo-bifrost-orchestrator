/// <summary>
/// Stateless JSON utilities for the playbook runner: workspace reference resolution,
/// condition evaluation, array extraction, and simple dot-notation path resolver.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

codeunit 10035546 "Playbook JSON Helper ori"
{
    Access = Internal;

    /// <summary>
    /// Tells whether a message type answered with an error instead of raising one. Bifrost message
    /// types return refusals and handled failures as a response whose <c>status</c> is not
    /// <c>Success</c>: <c>status = "Error"</c> (or <c>Refused</c>, <c>Failed</c>), or any other
    /// non-<c>Success</c> status that carries an <c>error</c> text. The error text keeps the
    /// message type's <c>code</c> and <c>error</c> (or <c>message</c>) so it can be logged.
    /// A response without a <c>status</c>, with <c>status = "Success"</c> or one that is not a JSON
    /// object is never an error here.
    /// </summary>
    /// <param name="ResponseText">The response text of the message type.</param>
    /// <param name="ErrorText">Receives "code: error" (or just the error) when the response is an error, otherwise empty.</param>
    /// <returns>True when the response is a technical error answer.</returns>
    procedure IsErrorResponse(ResponseText: Text; var ErrorText: Text): Boolean
    begin
        exit(IsErrorResponse(ResponseText, ErrorText, -2147483647 - 1));
    end;

    /// <summary>Classifies an error answer, reserving room for the actual failed step prefix in the run text.</summary>
    /// <param name="ResponseText">The message type response.</param>
    /// <param name="ErrorText">Receives the headline, first problem and complete remaining-problem count.</param>
    /// <param name="StepNo">The failed step number used by the run error prefix.</param>
    /// <returns>True for an error answer; false with empty error text for a successful answer.</returns>
    procedure IsErrorResponse(ResponseText: Text; var ErrorText: Text; StepNo: Integer): Boolean
    var
        ResponseJson: JsonObject;
        StatusText: Text;
        CodeText: Text;
        MessageText: Text;
    begin
        ErrorText := '';
        if ResponseText = '' then
            exit(false);
        if not ResponseJson.ReadFrom(ResponseText) then
            exit(false);

        StatusText := GetTextProperty(ResponseJson, 'status');
        if StatusText = '' then
            exit(false);
        if StatusText.ToLower() = 'success' then
            exit(false);

        CodeText := GetTextProperty(ResponseJson, 'code');
        MessageText := GetTextProperty(ResponseJson, 'error');
        if MessageText = '' then
            MessageText := GetTextProperty(ResponseJson, 'message');

        if not (StatusText.ToLower() in ['error', 'refused', 'failed']) then
            if MessageText = '' then
                exit(false);

        if MessageText = '' then
            MessageText := StatusText;
        if CodeText <> '' then
            ErrorText := CodeText + ': ' + MessageText
        else
            ErrorText := MessageText;
        ErrorText := AppendFirstProblem(ResponseJson, ErrorText, StepNo);
        exit(true);
    end;

    local procedure AppendFirstProblem(ResponseJson: JsonObject; Headline: Text; StepNo: Integer): Text
    var
        StepLog: Record "Playbook Step Log ori";
        ErrorsToken: JsonToken;
        ProblemToken: JsonToken;
        Problem: JsonObject;
        Problems: JsonArray;
        FirstProblem: Text;
        Suffix: Text;
        Separator: Text;
        AvailableLength: Integer;
    begin
        if not ResponseJson.Get('errors', ErrorsToken) then
            exit(Headline);
        if not ErrorsToken.IsArray() then
            exit(Headline);
        Problems := ErrorsToken.AsArray();
        foreach ProblemToken in Problems do begin
            Clear(FirstProblem);
            if ProblemToken.IsObject() then begin
                Problem := ProblemToken.AsObject();
                if Problem.Get('error', ProblemToken) then
                    FirstProblem := GetProblemText(ProblemToken)
                else
                    if Problem.Get('message', ProblemToken) then
                        FirstProblem := GetProblemText(ProblemToken);
            end else
                FirstProblem := GetProblemText(ProblemToken);
            if FirstProblem.Trim() <> '' then
                break;
        end;
        if FirstProblem.Trim() = '' then
            exit(Headline);

        if Problems.Count() > 1 then
            Suffix := ' ' + StrSubstNo(MoreProblemsTxt, Problems.Count() - 1);
        // Both stored texts keep the same tail. Calls without a step number use the longest Integer prefix.
        AvailableLength := MaxStrLen(StepLog."Error Text") - StrLen(StrSubstNo(RunFailurePrefixTxt, StepNo, ''));
        if StrLen(Headline) >= AvailableLength then
            exit(Headline);
        if StrPos(Headline, FirstProblem) > 0 then begin
            if StrLen(Headline) + StrLen(Suffix) <= AvailableLength then
                exit(Headline + Suffix);
            exit(Headline);
        end;
        Separator := ' ';
        if Headline <> '' then
            if not (CopyStr(Headline, StrLen(Headline), 1) in ['.', '!', '?', ':', ';', '…']) then
                Separator := '. ';
        AvailableLength -= StrLen(Headline) + StrLen(Separator) + StrLen(Suffix);
        if AvailableLength <= 0 then
            exit(Headline);
        exit(Headline + Separator + CopyStr(FirstProblem, 1, AvailableLength) + Suffix);
    end;

    local procedure GetProblemText(Token: JsonToken): Text
    var
        Serialized: Text;
    begin
        if not Token.IsValue() then
            exit('');
        Token.WriteTo(Serialized);
        if CopyStr(Serialized, 1, 1) <> '"' then
            exit('');
        exit(Token.AsValue().AsText());
    end;

    /// <summary>
    /// True when an answer of Orchestrator.Playbook.Run says that the run ended Failed. The answer itself has status
    /// Success, so <c>IsErrorResponse</c> does not see it (#589).
    /// </summary>
    /// <param name="ResponseText">The answer.</param>
    /// <param name="ErrorText">Receives the error of that run, possibly empty. Not changed when the run did not fail.</param>
    /// <returns>True when playbookStatus is Failed.</returns>
    procedure IsFailedPlaybookAnswer(ResponseText: Text; var ErrorText: Text): Boolean
    var
        ResponseJson: JsonObject;
    begin
        if not ResponseJson.ReadFrom(ResponseText) then
            exit(false);
        if GetTextProperty(ResponseJson, 'playbookStatus') <> 'Failed' then
            exit(false);
        ErrorText := GetTextProperty(ResponseJson, 'error');
        exit(true);
    end;

    /// <summary>
    /// #612: true when a call ended on a lock: it raised a lock code, or answered Retryable for a lock. The text of an
    /// error is never read.
    /// </summary>
    /// <param name="MessageType">The type that was called.</param>
    /// <param name="ResponseText">The answer.</param>
    /// <param name="PlatformCode">The platform error code read directly after the call.</param>
    /// <param name="Raised">True when the call raised instead of answering.</param>
    /// <returns>True for a lock.</returns>
    procedure IsLockAnswer(MessageType: Enum "Message Type ori"; ResponseText: Text; PlatformCode: Text; Raised: Boolean): Boolean
    var
        CopyCommon: Codeunit "Copy Msg Common ori";
        ResponseJson: JsonObject;
    begin
        if Raised then
            exit(CopyCommon.IsLockCode(PlatformCode));
        if (ResponseText = '') or not ResponseJson.ReadFrom(ResponseText) then
            exit(false);
        // A called playbook names the lock in its own answer.
        if MessageType = "Message Type ori"::"Orchestrator.Playbook.Run" then
            exit(GetTextProperty(ResponseJson, 'errorCode') = 'RecordLocked');
        if GetTextProperty(ResponseJson, 'code') <> 'Retryable' then
            exit(false);
        exit((GetTextProperty(ResponseJson, 'received') = 'RecordLocked') or CopyCommon.IsLockCode(PlatformCode));
    end;

    local procedure GetTextProperty(Source: JsonObject; PropertyName: Text): Text
    var
        Token: JsonToken;
    begin
        if not Source.Get(PropertyName, Token) then
            exit('');
        if not Token.IsValue() then
            exit('');
        if Token.AsValue().IsNull() then
            exit('');
        exit(Token.AsValue().AsText());
    end;

    /// <summary>
    /// Fills in the "@path" references of a step template with workspace data. "@collect:N" gathers forEach iteration
    /// objects into an array. The template is read once from start to end: an inserted value is data and is never
    /// searched for references again (#559).
    /// </summary>
    procedure ResolveWorkspaceRefs(var RequestJson: JsonObject)
    var
        Workspace: Codeunit "Playbook Workspace ori";
        RequestText: Text;
        IterValue: Text;
    begin
        RequestJson.WriteTo(RequestText);
        if not RequestText.Contains('@') then
            exit;
        // @_iter is part of the path in the template: @30.@_iter.street becomes @30.0.street
        if Workspace.GetValue('_iter', IterValue) then
            RequestText := RequestText.Replace('@_iter', IterValue);
        RequestText := FillReferences(RequestText, Workspace);
        Clear(RequestJson);
        RequestJson.ReadFrom(RequestText);
    end;

    /// <summary>Checks references in the original request before resolution, so missing data never reaches dispatch as literal tokens.</summary>
    /// <param name="RequestJson">The step request; resolved only when all references exist.</param>
    /// <param name="ErrorText">Receives the first unresolved reference and corrective guidance.</param>
    /// <returns>True when the request can be dispatched.</returns>
    procedure TryResolveWorkspaceRefs(var RequestJson: JsonObject; var ErrorText: Text): Boolean
    var
        Workspace: Codeunit "Playbook Workspace ori";
        ValidationJson: JsonObject;
        RequestText: Text;
        IterValue: Text;
    begin
        Clear(ErrorText);
        RequestJson.WriteTo(RequestText);
        if Workspace.GetValue('_iter', IterValue) then
            RequestText := RequestText.Replace('@_iter', IterValue);
        ValidationJson.ReadFrom(RequestText);
        if not CheckReferenceToken(ValidationJson.AsToken(), ErrorText) then
            exit(false);
        ResolveWorkspaceRefs(RequestJson);
        exit(true);
    end;

    local procedure CheckReferenceToken(Token: JsonToken; var ErrorText: Text): Boolean
    var
        Child: JsonToken;
        PropertyName: Text;
    begin
        case true of
            Token.IsValue():
                if not Token.AsValue().IsNull() then
                    exit(CheckReferenceString(Token.AsValue().AsText(), ErrorText));
            Token.IsObject():
                foreach PropertyName in Token.AsObject().Keys() do begin
                    Token.AsObject().Get(PropertyName, Child);
                    if not CheckReferenceToken(Child, ErrorText) then
                        exit(false);
                end;
            Token.IsArray():
                foreach Child in Token.AsArray() do
                    if not CheckReferenceToken(Child, ErrorText) then
                        exit(false);
        end;
        exit(true);
    end;

    local procedure CheckReferenceString(Value: Text; var ErrorText: Text): Boolean
    var
        Workspace: Codeunit "Playbook Workspace ori";
        ResolvedToken: JsonToken;
        CollectedArray: JsonArray;
        Reference: Text;
        AtPos: Integer;
        RefEnd: Integer;
        IsReference: Boolean;
    begin
        if Value.StartsWith('@') and not Value.Contains(' ') and not Value.Contains('(') then begin
            Reference := CopyStr(Value, 2);
            if Reference.StartsWith('collect:') then begin
                if Workspace.Collect(CopyStr(Reference, 9), CollectedArray) then
                    exit(true);
                ErrorText := StrSubstNo(UnresolvedReferenceErr, Value);
                exit(false);
            end;
            // A filtered workspace dump resolves to a JSON string, including when its selection is empty.
            if Reference.Contains(',') then
                exit(true);
        end;
        AtPos := Value.IndexOf('@');
        while AtPos > 0 do begin
            RefEnd := AtPos + 1;
            while RefEnd <= StrLen(Value) do begin
                if not IsReferencePathChar(Value[RefEnd]) then
                    break;
                RefEnd += 1;
            end;
            while RefEnd > AtPos + 1 do begin
                if Value[RefEnd - 1] <> '.' then
                    break;
                RefEnd -= 1;
            end;
            IsReference := RefEnd > AtPos + 1;
            if AtPos > 1 then
                if IsReferenceLetterOrDigit(Value[AtPos - 1]) then
                    IsReference := false;
            if IsReference then begin
                Reference := CopyStr(Value, AtPos + 1, RefEnd - AtPos - 1);
                if not Workspace.GetToken(Reference, ResolvedToken) then begin
                    ErrorText := StrSubstNo(UnresolvedReferenceErr, '@' + Reference);
                    exit(false);
                end;
            end;
            AtPos := Value.IndexOf('@', RefEnd);
        end;
        exit(true);
    end;

    internal procedure IsReferencePathChar(Ch: Char): Boolean
    begin
        exit(IsReferenceLetterOrDigit(Ch) or (Ch in ['.', '_', '[', ']']));
    end;

    internal procedure IsReferenceLetterOrDigit(Ch: Char): Boolean
    begin
        exit(((Ch >= 'a') and (Ch <= 'z')) or ((Ch >= 'A') and (Ch <= 'Z')) or ((Ch >= '0') and (Ch <= '9')));
    end;

    /// <summary>One pass over the serialized template: a string that is only a reference takes the JSON value, a reference inside a longer string takes its text.</summary>
    local procedure FillReferences(TemplateText: Text; var Workspace: Codeunit "Playbook Workspace ori"): Text
    var
        Result: TextBuilder;
        Inserted: Text;
        Position: Integer;
        AtPos: Integer;
        NextPos: Integer;
    begin
        Position := 1;
        AtPos := TemplateText.IndexOf('@');
        while AtPos > 0 do begin
            if ResolveStandaloneRef(TemplateText, AtPos, Workspace, Inserted, NextPos) then
                // The quotes around the reference are replaced too.
                Result.Append(CopyStr(TemplateText, Position, AtPos - Position - 1))
            else begin
                Result.Append(CopyStr(TemplateText, Position, AtPos - Position));
                ResolveEmbeddedRef(TemplateText, AtPos, Workspace, Inserted, NextPos);
            end;
            Result.Append(Inserted);
            Position := NextPos;
            if Position > StrLen(TemplateText) then
                exit(Result.ToText());
            AtPos := TemplateText.IndexOf('@', Position);
        end;
        Result.Append(CopyStr(TemplateText, Position));
        exit(Result.ToText());
    end;

    /// <summary>A whole string "@path", "@collect:N" or "@N,M". False when the string holds other text or nothing is found.</summary>
    local procedure ResolveStandaloneRef(TemplateText: Text; AtPos: Integer; var Workspace: Codeunit "Playbook Workspace ori"; var Inserted: Text; var NextPos: Integer): Boolean
    var
        ResolvedToken: JsonToken;
        CollectedArray: JsonArray;
        EscapedValue: JsonValue;
        QuoteEnd: Integer;
        RefText: Text;
    begin
        Clear(Inserted);
        // The template is a JSON object, so at least a brace and a quote come before the reference.
        if AtPos < 3 then
            exit(false);
        // An escaped quote is text inside a longer string, not the start or the end of one.
        if (TemplateText[AtPos - 1] <> '"') or (TemplateText[AtPos - 2] = '\') then
            exit(false);
        QuoteEnd := TemplateText.IndexOf('"', AtPos);
        if QuoteEnd = 0 then
            exit(false);
        if TemplateText[QuoteEnd - 1] = '\' then
            exit(false);
        RefText := CopyStr(TemplateText, AtPos + 1, QuoteEnd - AtPos - 1);
        if RefText.Contains(' ') or RefText.Contains('(') then
            exit(false);
        case true of
            RefText.StartsWith('collect:'):
                if Workspace.Collect(CopyStr(RefText, 9), CollectedArray) then
                    CollectedArray.WriteTo(Inserted);
            RefText.Contains(','):
                begin
                    EscapedValue.SetValue(Workspace.ToFilteredText(RefText));
                    EscapedValue.WriteTo(Inserted);
                end;
            else
                if Workspace.GetToken(RefText, ResolvedToken) then
                    Inserted := TokenToJsonLiteral(ResolvedToken);
        end;
        NextPos := QuoteEnd + 1;
        exit(Inserted <> '');
    end;

    /// <summary>A reference inside a longer string. A reference that is not found stays as written.</summary>
    local procedure ResolveEmbeddedRef(TemplateText: Text; AtPos: Integer; var Workspace: Codeunit "Playbook Workspace ori"; var Inserted: Text; var NextPos: Integer)
    var
        ResolvedToken: JsonToken;
    begin
        NextPos := AtPos + 1;
        while NextPos <= StrLen(TemplateText) do begin
            if not IsReferencePathChar(TemplateText[NextPos]) then
                break;
            NextPos += 1;
        end;
        // A path never ends with a dot: trailing dots are sentence punctuation and stay in the text (#101)
        while (NextPos > AtPos + 1) and (TemplateText[NextPos - 1] = '.') do
            NextPos -= 1;
        Inserted := CopyStr(TemplateText, AtPos, NextPos - AtPos);
        if NextPos = AtPos + 1 then
            exit;
        if not Workspace.GetToken(CopyStr(Inserted, 2), ResolvedToken) then
            exit;
        if ResolvedToken.IsValue() then
            Inserted := ResolvedToken.AsValue().AsText()
        else
            ResolvedToken.WriteTo(Inserted);
        // An embedded reference sits inside a JSON string: escape quotes, backslashes and line breaks (#101)
        Inserted := EscapeForJsonString(Inserted);
    end;

    local procedure EscapeForJsonString(Value: Text): Text
    var
        JsonValueHolder: JsonValue;
        Quoted: Text;
    begin
        JsonValueHolder.SetValue(Value);
        JsonValueHolder.WriteTo(Quoted);
        exit(CopyStr(Quoted, 2, StrLen(Quoted) - 2));
    end;

    /// <summary>
    /// Evaluates every condition of one type for a step: AND within a Group No.,
    /// OR across groups. An empty set is true.
    /// </summary>
    procedure EvaluateConditionSet(SourceJson: JsonObject; PlaybookCode: Code[20]; StepNo: Integer; CondType: Enum "Playbook Cond. Type ori"): Boolean
    var
        Condition: Record "Playbook Condition ori";
        CurrentGroup: Integer;
        GroupHolds: Boolean;
    begin
        Condition.FilterForStep(PlaybookCode, StepNo, CondType);
        Condition.ReadIsolation := IsolationLevel::ReadCommitted;
        if not Condition.FindSet() then
            exit(true);

        CurrentGroup := Condition."Group No.";
        GroupHolds := true;
        repeat
            if Condition."Group No." <> CurrentGroup then begin
                // A completed group that held is enough — the groups are ORed.
                if GroupHolds then
                    exit(true);
                CurrentGroup := Condition."Group No.";
                GroupHolds := true;
            end;
            if not EvaluateCondition(SourceJson, Condition.Path, Condition.Operator, Condition."Value") then
                GroupHolds := false;
        until Condition.Next() = 0;

        exit(GroupHolds);
    end;

    /// <summary>
    /// Evaluates a success condition against a response JSON object.
    /// </summary>
    /// <param name="SourceJson">The JSON to evaluate against — a response, or the workspace.</param>
    /// <param name="ConditionPath">JSON path to the field to check.</param>
    /// <param name="Operator">Comparison operator.</param>
    /// <param name="ConditionValue">Expected value to compare against.</param>
    /// <returns>True if the condition is satisfied.</returns>
    procedure EvaluateCondition(SourceJson: JsonObject; ConditionPath: Text; Operator: Enum "Playbook Cond. Operator ori"; ConditionValue: Text): Boolean
    var
        ResolvedToken: JsonToken;
        ActualValue: Text;
        ActualDecimal: Decimal;
        ExpectedDecimal: Decimal;
    begin
        if ConditionPath = '' then
            exit(true);

        if Operator = Operator::Exists then
            exit(ResolveJsonPath(SourceJson, ConditionPath, ResolvedToken) and not IsEmptyToken(ResolvedToken));

        if not ResolveJsonPath(SourceJson, ConditionPath, ResolvedToken) then
            exit(false);

        ActualValue := GetTokenAsText(ResolvedToken);

        case Operator of
            Operator::Equals:
                exit(ActualValue = ConditionValue);
            Operator::NotEquals:
                exit(ActualValue <> ConditionValue);
            Operator::Contains:
                exit(ActualValue.Contains(ConditionValue));
            Operator::GreaterThan,
            Operator::LessThan,
            Operator::GreaterOrEqual,
            Operator::LessOrEqual:
                begin
                    if not Evaluate(ActualDecimal, ActualValue, 9) then
                        exit(false);
                    if not Evaluate(ExpectedDecimal, ConditionValue, 9) then
                        exit(false);
                    case Operator of
                        Operator::GreaterThan:
                            exit(ActualDecimal > ExpectedDecimal);
                        Operator::LessThan:
                            exit(ActualDecimal < ExpectedDecimal);
                        Operator::GreaterOrEqual:
                            exit(ActualDecimal >= ExpectedDecimal);
                        Operator::LessOrEqual:
                            exit(ActualDecimal <= ExpectedDecimal);
                    end;
                end;
        end;
    end;

    /// <summary>
    /// Extracts a JSON array from a response at the given path.
    /// </summary>
    /// <param name="ResponseJson">The source JSON object.</param>
    /// <param name="ArrayPath">Dot-notation path to the array field.</param>
    /// <param name="ResultArray">Returns the extracted array.</param>
    /// <returns>True if the array was found and extracted.</returns>
    procedure ExtractArray(ResponseJson: JsonObject; ArrayPath: Text; var ResultArray: JsonArray): Boolean
    var
        Token: JsonToken;
    begin
        Clear(ResultArray);
        if not ResolveJsonPath(ResponseJson, ArrayPath, Token) then
            exit(false);

        if not Token.IsArray() then
            exit(false);

        ResultArray := Token.AsArray();
        exit(true);
    end;

    /// <summary>
    /// Resolves a simple dot-notation path against a JSON object.
    /// Supports: "field", "parent.child", "array[0].field".
    /// Does NOT support full JSONPath spec — just dot + numeric array index.
    /// </summary>
    /// <param name="Source">The source JSON object.</param>
    /// <param name="Path">Dot-notation path (e.g., "items[0].uuid").</param>
    /// <param name="Result">Returns the resolved token.</param>
    /// <returns>True if the path was resolved successfully.</returns>
    procedure ResolveJsonPath(Source: JsonObject; Path: Text; var Result: JsonToken): Boolean
    var
        Segments: List of [Text];
        Segment: Text;
        CurrentToken: JsonToken;
        ArrayIndex: Integer;
        BracketPos: Integer;
        FieldName: Text;
        IndexText: Text;
    begin
        if Path = '' then
            exit(false);

        CurrentToken := Source.AsToken();
        Segments := Path.Split('.');

        foreach Segment in Segments do begin
            BracketPos := Segment.IndexOf('[');
            if BracketPos > 0 then begin
                FieldName := Segment.Substring(1, BracketPos - 1);
                IndexText := Segment.Substring(BracketPos + 1, Segment.IndexOf(']') - BracketPos - 1);
                // A non-numeric index such as items[x] must fail the path like every other bad
                // segment here, not raise a hard error out of the playbook step.
                if not Evaluate(ArrayIndex, IndexText, 9) then
                    exit(false);

                if not CurrentToken.IsObject() then
                    exit(false);
                if not CurrentToken.AsObject().Get(FieldName, CurrentToken) then
                    exit(false);
                if not CurrentToken.IsArray() then
                    exit(false);
                if ArrayIndex >= CurrentToken.AsArray().Count() then
                    exit(false);
                CurrentToken.AsArray().Get(ArrayIndex, CurrentToken);
            end else begin
                if not CurrentToken.IsObject() then
                    exit(false);
                if not CurrentToken.AsObject().Get(Segment, CurrentToken) then
                    exit(false);
            end;
        end;

        Result := CurrentToken;
        exit(true);
    end;

    local procedure GetTokenAsText(Token: JsonToken): Text
    begin
        if Token.IsValue() then
            exit(Token.AsValue().AsText());
        exit(FormatToken(Token));
    end;

    local procedure FormatToken(Token: JsonToken): Text
    var
        Result: Text;
    begin
        Token.WriteTo(Result);
        exit(Result);
    end;

    /// <summary>
    /// Converts a token to a JSON literal that keeps the source value's JSON type: a string stays a
    /// string (also a digit-only Code such as "1001"), a number stays a number, a boolean stays a boolean.
    /// </summary>
    local procedure TokenToJsonLiteral(Token: JsonToken): Text
    var
        Result: Text;
    begin
        Token.WriteTo(Result);
        exit(Result);
    end;

    /// <summary>
    /// True for a value that carries nothing: null, an empty string, an empty array or an empty object.
    /// A number or a boolean (also 0 and false) is never empty.
    /// </summary>
    local procedure IsEmptyToken(Token: JsonToken): Boolean
    begin
        case true of
            Token.IsValue():
                begin
                    if Token.AsValue().IsNull() then
                        exit(true);
                    exit(Token.AsValue().AsText() = '');
                end;
            Token.IsArray():
                exit(Token.AsArray().Count() = 0);
            Token.IsObject():
                exit(Token.AsObject().Keys().Count() = 0);
        end;
        exit(false);
    end;

    /// <summary>
    /// Explains why a step failed, so the step log never shows a Failed step with an empty reason.
    /// A response that is itself an error answer gives "code: error"; otherwise the first condition
    /// of each group that does not hold is named with its type, path, operator, expected and actual value.
    /// </summary>
    /// <param name="ResponseText">The response text of the step; may be empty or not JSON.</param>
    /// <param name="PlaybookCode">The playbook of the step.</param>
    /// <param name="StepNo">The step number.</param>
    /// <param name="CondType">The condition type that was evaluated (Success).</param>
    /// <returns>A text that is never empty.</returns>
    procedure DescribeStepFailure(ResponseText: Text; PlaybookCode: Code[20]; StepNo: Integer; CondType: Enum "Playbook Cond. Type ori"): Text
    var
        Condition: Record "Playbook Condition ori";
        ResponseJson: JsonObject;
        ErrorText: Text;
        Result: Text;
        ActualText: Text;
        CurrentGroup: Integer;
        GroupNamed: Boolean;
        HasJson: Boolean;
        ResolvedToken: JsonToken;
    begin
        if IsErrorResponse(ResponseText, ErrorText, StepNo) then
            exit(ErrorText);

        HasJson := (ResponseText <> '') and ResponseJson.ReadFrom(ResponseText);
        if HasJson then begin
            Condition.FilterForStep(PlaybookCode, StepNo, CondType);
            Condition.ReadIsolation := IsolationLevel::ReadCommitted;
            if Condition.FindSet() then begin
                CurrentGroup := Condition."Group No." - 1;
                repeat
                    if Condition."Group No." <> CurrentGroup then begin
                        CurrentGroup := Condition."Group No.";
                        GroupNamed := false;
                    end;
                    if not GroupNamed then
                        if not EvaluateCondition(ResponseJson, Condition.Path, Condition.Operator, Condition."Value") then begin
                            GroupNamed := true;
                            if ResolveJsonPath(ResponseJson, Condition.Path, ResolvedToken) then begin
                                ActualText := GetTokenAsText(ResolvedToken);
                                if ActualText = '' then
                                    ActualText := '""';
                            end else
                                ActualText := MissingTok;
                            if Result <> '' then
                                Result += ' | ';
                            Result += StrSubstNo(ConditionFailedErr, CondTypeToText(CondType),
                                Condition.Path, OperatorToText(Condition.Operator), Condition."Value", ActualText);
                        end;
                until Condition.Next() = 0;
            end;
        end;
        if Result <> '' then
            exit(AppendFirstProblem(ResponseJson, Result, StepNo));
        if not HasJson then
            exit(StrSubstNo(NoJsonResponseErr, StepNo));
        exit(StrSubstNo(NoReasonErr, StepNo));
    end;

    /// <summary>
    /// Adds the error of a called playbook to the text of the condition that did not hold (#639). The result leaves
    /// room for the prefix of the run error, so the step and the run end with the same text. The end of the called
    /// error is cut first; a condition text that leaves too little room for it is cut as well.
    /// </summary>
    /// <param name="ConditionText">The text of <c>DescribeStepFailure</c>.</param>
    /// <param name="CalledErrorText">The error of the called run; may be empty.</param>
    /// <param name="StepNo">The number of the calling step.</param>
    /// <returns>The condition text followed by the called error.</returns>
    procedure AddCalledRunError(ConditionText: Text; CalledErrorText: Text; StepNo: Integer): Text
    var
        StepLog: Record "Playbook Step Log ori";
        CalledPart: Text;
        AvailableLength: Integer;
        CalledLength: Integer;
    begin
        if CalledErrorText = '' then
            CalledPart := ' ' + CalledRunNoTextErr
        else
            CalledPart := ' ' + StrSubstNo(CalledRunFailedErr, CalledErrorText);
        AvailableLength := MaxStrLen(StepLog."Error Text") - StrLen(StrSubstNo(RunFailurePrefixTxt, StepNo, ''));
        if StrLen(ConditionText) + StrLen(CalledPart) <= AvailableLength then
            exit(ConditionText + CalledPart);
        CalledLength := AvailableLength - StrLen(ConditionText);
        if CalledLength < MinCalledErrorLength() then
            CalledLength := MinCalledErrorLength();
        exit(CopyStr(ConditionText, 1, AvailableLength - CalledLength) + CopyStr(CalledPart, 1, CalledLength));
    end;

    local procedure MinCalledErrorLength(): Integer
    begin
        exit(500);
    end;

    /// <summary>
    /// The Done paths that no answer has had so far (issue #430): the paths missing in this answer, and for a later
    /// answer only those that were already missing. An answer that is not JSON has none of the paths.
    /// </summary>
    /// <param name="ResponseJson">The answer; empty when it is not JSON.</param>
    /// <param name="Step">The step that tries again.</param>
    /// <param name="FirstAnswer">True for the first answer of the step.</param>
    /// <param name="MissingSoFar">The paths missing in every earlier answer.</param>
    procedure KeepMissingPaths(ResponseJson: JsonObject; Step: Record "Playbook Step ori"; FirstAnswer: Boolean; MissingSoFar: JsonArray) Missing: JsonArray
    var
        Condition: Record "Playbook Condition ori";
        PathToken: JsonToken;
        Earlier: List of [Text];
        Paths: List of [Text];
    begin
        foreach PathToken in MissingSoFar do
            Earlier.Add(PathToken.AsValue().AsText());
        Condition.SetLoadFields(Path);
        Condition.FilterForStep(Step."Playbook Code", Step."Step No.", "Playbook Cond. Type ori"::Done);
        if Condition.FindSet() then
            repeat
                if FirstAnswer or Earlier.Contains(Condition.Path) then
                    if not Paths.Contains(Condition.Path) then
                        if not ResolveJsonPath(ResponseJson, Condition.Path, PathToken) then begin
                            Paths.Add(Condition.Path);
                            Missing.Add(Condition.Path);
                        end;
            until Condition.Next() = 0;
    end;

    local procedure OperatorToText(Operator: Enum "Playbook Cond. Operator ori"): Text
    begin
        exit(Operator.Names().Get(Operator.Ordinals().IndexOf(Operator.AsInteger())));
    end;

    local procedure CondTypeToText(CondType: Enum "Playbook Cond. Type ori"): Text
    begin
        exit(CondType.Names().Get(CondType.Ordinals().IndexOf(CondType.AsInteger())));
    end;

    var
        MoreProblemsTxt: Label '(%1 more)', Comment = '%1 = number of other entries in the errors array, is-IS=(%1 til viðbótar)';
        RunFailurePrefixTxt: Label 'Step %1 failed: %2', Comment = '%1 = step number, %2 = empty text; reserve space for the run error prefix, is-IS=Skref %1 mistókst: %2';
        MissingTok: Label '(missing)', Locked = true;
        ConditionFailedErr: Label '%1 condition not met: path "%2" %3 "%4", actual %5.', Comment = '%1 = condition type, %2 = path, %3 = operator, %4 = expected value, %5 = actual value, is-IS=%1 skilyrði ekki uppfyllt: slóð "%2" %3 "%4", raunverulegt gildi %5.';
        NoJsonResponseErr: Label 'Step %1 failed and its response was empty or not a JSON object, so no condition could be evaluated.', Comment = '%1 = step number, is-IS=Skref %1 mistókst og svar þess var autt eða ekki JSON-hlutur, svo ekki var hægt að meta skilyrði.';
        CalledRunFailedErr: Label 'The called playbook failed: %1', Comment = '%1 = the error of the called playbook, is-IS=Keðjan sem kallað var á mistókst: %1';
        CalledRunNoTextErr: Label 'The called playbook failed without an error text.', Comment = 'is-IS=Keðjan sem kallað var á mistókst án villuboða.';
        NoReasonErr: Label 'Step %1 failed. The response carries no error and every condition holds; inspect the request and the response.', Comment = '%1 = step number, is-IS=Skref %1 mistókst. Svarið inniheldur enga villu og öll skilyrði eru uppfyllt; skoðaðu beiðnina og svarið.';
        UnresolvedReferenceErr: Label 'Unresolved workspace reference %1. Inspect the source response and correct the path before running the step. No message was sent.', Comment = '%1 = workspace reference, is-IS=Óleyst vinnusvæðistilvísun %1. Skoðaðu upprunasvarið og leiðréttu slóðina áður en skrefið er keyrt. Engin skilaboð voru send.';
}
