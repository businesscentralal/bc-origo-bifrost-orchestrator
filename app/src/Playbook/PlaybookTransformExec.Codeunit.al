namespace Origo.Bifrost.Orchestrator;

using System.Utilities;

/// <summary>Maps a JSON row using local, side-effect-free operations. Never calls the message dispatcher.</summary>
codeunit 10035627 "Playbook Transform Exec ori"
{
    Access = Internal;

    /// <summary>Builds a new output row; errors leave the input and workspace unchanged.</summary>
    /// <param name="Step">Transform definition.</param>
    /// <param name="Input">Input row or resolved request template.</param>
    /// <param name="ResponseText">Output row on success.</param>
    /// <param name="ErrorText">Actionable error on failure.</param>
    /// <returns>True only when every mapping succeeded.</returns>
    internal procedure Execute(Step: Record "Playbook Step ori"; Input: JsonObject; var ResponseText: Text; var ErrorText: Text): Boolean
    var
        Output: JsonObject;
    begin
        Clear(ResponseText);
        Clear(ErrorText);
        Clear(PlatformErrorCode);
        ClearLastError();
        if not KeepIndexes then
            ClearIndexes();
        if not TryMap(Step, Input, Output) then begin
            // A read that reports its own reason has already kept the code.
            if PlatformErrorCode = '' then
                PlatformErrorCode := GetLastErrorCode();
            ErrorText := GetLastErrorText();
            exit(false);
        end;
        Output.WriteTo(ResponseText);
        exit(true);
    end;

    /// <summary>#612: the platform error code of the last Execute that failed; empty when it succeeded.</summary>
    internal procedure GetPlatformErrorCode(): Text
    begin
        exit(PlatformErrorCode);
    end;

    [TryFunction]
    local procedure TryMap(Step: Record "Playbook Step ori"; Input: JsonObject; var Output: JsonObject)
    var
        Mapping: Record "Playbook Transform ori";
        TransformText: Codeunit "Transform Text ori";
        Token: JsonToken;
    begin
        if Step."Message Type".AsInteger() <> 0 then
            Error(ErrorInfo.Create(MessageTypeErr));
        if Step.Paged then
            Error(ErrorInfo.Create(PagedErr));
        Mapping.SetRange("Playbook Code", Step."Playbook Code");
        Mapping.SetRange("Step No.", Step."Step No.");
        Mapping.SetLoadFields("Target Path", "Source Path", Operation, "Argument 1", "Argument 2", "Argument 3");
        Mapping.ReadIsolation := IsolationLevel::ReadCommitted;
        if not Mapping.FindSet() then
            Error(ErrorInfo.Create(NoMappingsErr));
        repeat
            if not IsTargetPathValid(Mapping."Target Path") then
                Error(ErrorInfo.Create(StrSubstNo(TargetPathErr, Mapping."Target Path")));
            Clear(Token);
            case true of
                IsCalculation(Mapping.Operation):
                    Token := Calculate(Step, Mapping, Input, Output);
                IsXmlOperation(Mapping.Operation):
                    Token := ConvertXml(Step, Mapping, Input, Output);
                Mapping.Operation = Mapping.Operation::"Transform XML":
                    Token := TransformXml(Step, Mapping, Input, Output);
                TransformText.IsTextOperation(Mapping.Operation):
                    Token := ChangeText(Step, Mapping, Input, Output);
                else begin
                    if Mapping.Operation <> Mapping.Operation::Constant then
                        if not ResolveReference(Input, Output, Mapping."Source Path", Token) then
                            Error(ErrorInfo.Create(StrSubstNo(SourcePathErr, Mapping."Source Path")));
                    Token := ApplyOperation(Mapping.Operation, Token, Mapping."Argument 1", Mapping."Argument 2");
                end;
            end;
            SetOutputPath(Output, Mapping."Target Path", Token);
        until Mapping.Next() = 0;
    end;

    /// <summary>True for the operations that calculate, fall back, join, format or look up; they report step, target, row and source.</summary>
    /// <param name="Operation">Operation to classify.</param>
    /// <returns>True for Add through Filter Text and for Divide through Days Between.</returns>
    internal procedure IsCalculation(Operation: Enum "Transform Operation ori"): Boolean
    begin
        exit(Operation in [Operation::Add, Operation::Subtract, Operation::Multiply, Operation::Round, Operation::Sum, Operation::Count, Operation::Default, Operation::"Join Lists", Operation::"Format Number", Operation::"Format Date", Operation::Lookup, Operation::"Filter Text",
            Operation::Divide, Operation::Min, Operation::Max, Operation::Absolute, Operation::"Calculate Date", Operation::"Days Between"]);
    end;

    /// <summary>True for the operations that read or write XML text.</summary>
    /// <param name="Operation">Operation to classify.</param>
    /// <returns>True for Parse XML and Write XML.</returns>
    internal procedure IsXmlOperation(Operation: Enum "Transform Operation ori"): Boolean
    begin
        exit(Operation in [Operation::"Parse XML", Operation::"Write XML"]);
    end;

    /// <summary>Tells whether an argument is a reference that must follow its step when steps are renumbered or deleted.</summary>
    /// <param name="Operation">Operation of the mapping.</param>
    /// <param name="ArgumentNo">1 or 2; Argument 3 never holds a reference.</param>
    /// <param name="Argument">Argument text.</param>
    /// <returns>False for literal text, also when it holds an @.</returns>
    internal procedure IsReferenceArgument(Operation: Enum "Transform Operation ori"; ArgumentNo: Integer; Argument: Text): Boolean
    begin
        if not Argument.StartsWith('@') then
            exit(false);
        case ArgumentNo of
            1:
                exit(Operation in [Operation::Add, Operation::Subtract, Operation::Multiply, Operation::Default, Operation::"Join Lists", Operation::Lookup,
                    Operation::Divide, Operation::Min, Operation::Max, Operation::"Calculate Date", Operation::"Days Between", Operation::"Transform XML"]);
            2:
                exit(Operation in [Operation::"Join Lists", Operation::"Format Number", Operation::"Format Date"]);
        end;
    end;

    /// <summary>Judges one filled-in argument of Divide, Min or Max without reading a row.</summary>
    /// <param name="Operation">Operation of the mapping. Other operations are always valid here.</param>
    /// <param name="ArgumentNo">1 = second value, 2 = precision, 3 = direction.</param>
    /// <param name="Argument">Argument text. A second value that is a path or a reference is valid here.</param>
    /// <param name="Reason">Why the argument is refused.</param>
    /// <returns>True when the argument can be used.</returns>
    internal procedure IsNumberArgumentValid(Operation: Enum "Transform Operation ori"; ArgumentNo: Integer; Argument: Text; var Reason: Text): Boolean
    var
        Number: Decimal;
    begin
        Clear(Reason);
        if not (Operation in [Operation::Divide, Operation::Min, Operation::Max]) then
            exit(true);
        case ArgumentNo of
            1:
                if IsNumberLiteral(Argument) then
                    if not TryParseNumber(Argument, Number) then
                        Reason := NotNumberTxt
                    else
                        if (Operation = Operation::Divide) and (Number = 0) then
                            Reason := ZeroDivisorTxt;
            2:
                if Operation = Operation::Divide then
                    if not TryParseNumber(Argument, Number) then
                        Reason := DividePrecisionTxt
                    else
                        if Number <= 0 then
                            Reason := DividePrecisionTxt;
            3:
                if Operation = Operation::Divide then
                    if not (Argument in ['', '=', '>', '<']) then
                        Reason := DivideDirectionTxt;
        end;
        exit(Reason = '');
    end;

    /// <summary>Tells whether the second value of a calculation is written as a number.</summary>
    /// <param name="Argument">Argument text.</param>
    /// <returns>True when the text reads as a number, also a wrongly formatted one, rather than a path.</returns>
    internal procedure IsNumberLiteral(Argument: Text): Boolean
    begin
        if Argument = '' then
            exit(false);
        if not (CopyStr(Argument, 1, 1) in ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9', '-', '+', '.']) then
            exit(false);
        exit(DelChr(Argument, '=', '0123456789.,-+ ') = '');
    end;

    /// <summary>Reads invariant numeric text into a Decimal without losing digits.</summary>
    /// <param name="NumberText">Invariant text, for example -12.5.</param>
    /// <param name="Number">The value.</param>
    /// <returns>False for blank, locale formatted, out-of-range text and text that a Decimal cannot hold exactly.</returns>
    internal procedure TryParseNumber(NumberText: Text; var Number: Decimal): Boolean
    var
        Canonical: Text;
        Negative: Boolean;
    begin
        Clear(Number);
        if (NumberText = '') or (DelChr(NumberText, '=', '0123456789.-') <> '') then
            exit(false);
        if not Evaluate(Number, NumberText, 9) then
            exit(false);
        Canonical := NumberText;
        Negative := Canonical.StartsWith('-');
        if Negative then
            Canonical := CopyStr(Canonical, 2);
        if Canonical.Contains('.') then
            Canonical := DelChr(DelChr(Canonical, '>', '0'), '>', '.');
        Canonical := DelChr(Canonical, '<', '0');
        if (Canonical = '') or Canonical.StartsWith('.') then
            Canonical := '0' + Canonical;
        if Negative and (Canonical <> '0') then
            Canonical := '-' + Canonical;
        exit(Canonical = Format(Number, 0, 9));
    end;

    local procedure ResolveReference(Input: JsonObject; Output: JsonObject; Path: Text; var Token: JsonToken): Boolean
    var
        Workspace: Codeunit "Playbook Workspace ori";
        JsonHelper: Codeunit "Playbook JSON Helper ori";
        Collected: JsonArray;
        WorkspacePath: Text;
        IterValue: Text;
    begin
        if Path.StartsWith(RowPrefixTok) then
            exit(JsonHelper.ResolveJsonPath(Output, CopyStr(Path, StrLen(RowPrefixTok) + 1), Token));
        if not Path.StartsWith('@') then
            exit(JsonHelper.ResolveJsonPath(Input, Path, Token));
        // The same array as a request template gets: every iteration of step N, in iteration order.
        if Path.StartsWith(CollectPrefixTok) then begin
            if not Workspace.Collect(CopyStr(Path, StrLen(CollectPrefixTok) + 1), Collected) then
                exit(false);
            Token := Collected.AsToken();
            exit(true);
        end;
        WorkspacePath := CopyStr(Path, 2);
        // Expand embedded iteration references while preserving the direct @_iter workspace key.
        if WorkspacePath.Contains('@_iter') and Workspace.GetValue('_iter', IterValue) then
            WorkspacePath := WorkspacePath.Replace('@_iter', IterValue);
        exit(Workspace.GetToken(WorkspacePath, Token));
    end;

    local procedure ConvertXml(Step: Record "Playbook Step ori"; Mapping: Record "Playbook Transform ori"; Input: JsonObject; Output: JsonObject) Result: JsonToken
    var
        PlaybookXml: Codeunit "Playbook XML ori";
        Source: JsonToken;
        Converted: Boolean;
    begin
        if not ResolveReference(Input, Output, Mapping."Source Path", Source) then
            Fail(Step, Mapping, Mapping."Source Path", MissingTxt);
        if Mapping.Operation = Mapping.Operation::"Parse XML" then
            Converted := PlaybookXml.TryParse(Source, Mapping."Argument 1", Mapping."Argument 2", Result)
        else
            Converted := PlaybookXml.TryWrite(Source, Mapping."Argument 1", Mapping."Argument 2", Result);
        if not Converted then
            Fail(Step, Mapping, Mapping."Source Path", GetLastErrorText());
    end;

    // One place decides where the stylesheet comes from. It is checked in TryTransform, wherever that is.
    local procedure TransformXml(Step: Record "Playbook Step ori"; Mapping: Record "Playbook Transform ori"; Input: JsonObject; Output: JsonObject): JsonToken
    var
        PlaybookXslt: Codeunit "Playbook XSLT ori";
        Source: JsonToken;
        Stylesheet: JsonToken;
        Result: JsonValue;
        StylesheetText: Text;
        ResultText: Text;
        Reason: Text;
    begin
        // Verify reports the same row (#644). Neither stylesheet is used, so nobody has to guess which one made the result.
        if Mapping."Argument 1" <> '' then begin
            Mapping.CalcFields(Stylesheet);
            if Mapping.Stylesheet.HasValue() then
                Fail(Step, Mapping, Mapping."Argument 1", PlaybookXslt.TwoStylesheetsReason());
        end;
        if not ResolveReference(Input, Output, Mapping."Source Path", Source) then
            Fail(Step, Mapping, Mapping."Source Path", MissingTxt);
        if not PlaybookXslt.IsArgumentValid(1, Mapping."Argument 1", Reason) then
            Fail(Step, Mapping, Mapping."Source Path", Reason);
        if not PlaybookXslt.IsArgumentValid(2, Mapping."Argument 2", Reason) then
            Fail(Step, Mapping, Mapping."Source Path", Reason);
        if not PlaybookXslt.IsArgumentValid(3, Mapping."Argument 3", Reason) then
            Fail(Step, Mapping, Mapping."Source Path", Reason);
        if Mapping."Argument 1" = '' then begin
            if not PlaybookXslt.TryReadRow(Mapping, StylesheetText) then begin
                PlatformErrorCode := GetLastErrorCode();
                Fail(Step, Mapping, Mapping.FieldCaption(Stylesheet), GetLastErrorText());
            end;
        end else begin
            if not ResolveReference(Input, Output, Mapping."Argument 1", Stylesheet) then
                Fail(Step, Mapping, Mapping."Argument 1", MissingTxt);
            if not PlaybookXslt.TryReadContent(Stylesheet, PlaybookXslt.MaxStylesheetLength(), StylesheetText) then begin
                PlatformErrorCode := GetLastErrorCode();
                Fail(Step, Mapping, Mapping."Argument 1", GetLastErrorText());
            end;
        end;
        if not PlaybookXslt.TryTransform(Source, StylesheetText, ResultText) then begin
            PlatformErrorCode := PlaybookXslt.GetSourceErrorCode();
            Fail(Step, Mapping, Mapping."Source Path", GetLastErrorText());
        end;
        Result.SetValue(ResultText);
        exit(Result.AsToken());
    end;

    local procedure ChangeText(Step: Record "Playbook Step ori"; Mapping: Record "Playbook Transform ori"; Input: JsonObject; Output: JsonObject): JsonToken
    var
        TransformText: Codeunit "Transform Text ori";
        Value: JsonValue;
        SourceText: Text;
        Result: Text;
        Reason: Text;
    begin
        // A pattern that ran into the time limit once would do so for every row of the step.
        if TimedOutLines.Contains(Mapping."Line No.") then
            Fail(Step, Mapping, Mapping."Source Path", TransformText.TimeLimitReason());
        SourceText := ReadScalarText(Step, Mapping, Input, Output);
        case Mapping.Operation of
            Mapping.Operation::Trim:
                Result := TransformText.Trim(SourceText);
            Mapping.Operation::"Upper Case":
                Result := TransformText.UpperCase(SourceText);
            Mapping.Operation::"Lower Case":
                Result := TransformText.LowerCase(SourceText);
            Mapping.Operation::Substring:
                if not TransformText.Substring(SourceText, Mapping."Argument 1", Mapping."Argument 2", Result, Reason) then
                    Fail(Step, Mapping, Mapping."Source Path", Reason);
            else
                exit(MatchPattern(Step, Mapping, SourceText));
        end;
        Value.SetValue(Result);
        exit(Value.AsToken());
    end;

    // The pattern is compiled before it is matched, so that a failure while matching can only be the time limit.
    local procedure MatchPattern(Step: Record "Playbook Step ori"; Mapping: Record "Playbook Transform ori"; SourceText: Text): JsonToken
    var
        TransformText: Codeunit "Transform Text ori";
        Regex: Codeunit Regex;
        Value: JsonValue;
        Values: JsonArray;
        TooMany: Boolean;
        Result: Text;
        Reason: Text;
        Found: Boolean;
        Finished: Boolean;
    begin
        if not TransformText.CompilePattern(Mapping."Argument 1", Regex, Reason) then
            Fail(Step, Mapping, Mapping."Source Path", Reason);
        case Mapping.Operation of
            Mapping.Operation::"Regex Replace":
                begin
                    Finished := TransformText.TryReplace(Regex, SourceText, Mapping."Argument 2", Result);
                    Value.SetValue(Result);
                end;
            Mapping.Operation::"Regex Is Match":
                begin
                    Finished := TransformText.TryIsMatch(Regex, SourceText, Found);
                    Value.SetValue(Found);
                end;
            Mapping.Operation::"Regex Extract":
                begin
                    if Mapping."Argument 2" <> '' then
                        if not TransformText.HasGroup(Regex, Mapping."Argument 2", Reason) then
                            Fail(Step, Mapping, Mapping."Source Path", Reason);
                    Finished := TransformText.TryExtract(Regex, SourceText, Mapping."Argument 2", Found, Result);
                    Value.SetValue(Result);
                    if Finished and not Found then begin
                        if not HasFallback(Mapping) then
                            Fail(Step, Mapping, Mapping."Source Path", StrSubstNo(NoPatternMatchTxt, Mapping."Target Path"));
                        Value.SetValueToNull();
                    end;
                end;
            Mapping.Operation::"Regex Extract All":
                begin
                    if Mapping."Argument 2" <> '' then
                        if not TransformText.IsSecondArgumentValid(Mapping.Operation, Mapping."Argument 1", Mapping."Argument 2", Reason) then
                            Fail(Step, Mapping, Mapping."Source Path", Reason);
                    if not TransformText.IsThirdArgumentValid(Mapping.Operation, Mapping."Argument 3", Reason) then
                        Fail(Step, Mapping, Mapping."Source Path", Reason);
                    Finished := TransformText.TryExtractAll(Regex, SourceText, Mapping."Argument 2", Mapping."Argument 3" <> '', Values, TooMany);
                    if Finished and TooMany then
                        Fail(Step, Mapping, Mapping."Source Path", TransformText.TooManyValuesReason());
                end;
        end;
        if not Finished then begin
            TimedOutLines.Add(Mapping."Line No.");
            Fail(Step, Mapping, Mapping."Source Path", TransformText.TimeLimitReason());
        end;
        if Mapping.Operation = Mapping.Operation::"Regex Extract All" then
            exit(Values.AsToken());
        exit(Value.AsToken());
    end;

    // Numbers and booleans are read as their invariant text, as the key of a Lookup is.
    local procedure ReadScalarText(Step: Record "Playbook Step ori"; Mapping: Record "Playbook Transform ori"; Input: JsonObject; Output: JsonObject) Result: Text
    var
        Token: JsonToken;
        Reason: Text;
    begin
        if not ReadOptional(Step, Mapping, Input, Output, Mapping."Source Path", Token) then
            Fail(Step, Mapping, Mapping."Source Path", MissingTxt);
        if not Token.IsValue() then
            Fail(Step, Mapping, Mapping."Source Path", NotTextTxt);
        if not TryGetKey(Token, Result, Reason) then
            Fail(Step, Mapping, Mapping."Source Path", Reason);
    end;

    local procedure Calculate(Step: Record "Playbook Step ori"; Mapping: Record "Playbook Transform ori"; Input: JsonObject; Output: JsonObject): JsonToken
    var
        JsonHelper: Codeunit "Playbook JSON Helper ori";
        Value: JsonValue;
        Token: JsonToken;
        Element: JsonToken;
        Property: JsonToken;
        Joined: JsonArray;
        List: JsonArray;
        Path: Text;
        Paths: List of [Text];
        Left: Decimal;
        Right: Decimal;
        Result: Decimal;
        Position: Integer;
    begin
        case Mapping.Operation of
            Mapping.Operation::Default:
                begin
                    if ResolveReference(Input, Output, Mapping."Source Path", Token) then
                        if not IsEmptyValue(Token) then
                            exit(Token.Clone());
                    if not CopyStr(Mapping."Argument 1", 1, 1).StartsWith('@') then begin
                        Value.SetValue(Mapping."Argument 1");
                        exit(Value.AsToken());
                    end;
                    if not ResolveReference(Input, Output, Mapping."Argument 1", Token) then
                        Fail(Step, Mapping, Mapping."Argument 1", MissingTxt);
                    exit(Token.Clone());
                end;
            Mapping.Operation::Add, Mapping.Operation::Subtract, Mapping.Operation::Multiply:
                begin
                    Left := ReadOperand(Step, Mapping, Input, Output, Mapping."Source Path");
                    Right := ReadSecondNumber(Step, Mapping, Input, Output);
                    if not TryCalculate(Mapping.Operation, Left, Right, '', Result) then
                        Fail(Step, Mapping, Mapping."Source Path", OverflowTxt);
                    CheckArithmeticPrecision(Step, Mapping, Mapping.Operation, Left, Right, Result, Mapping."Source Path");
                    SetNumber(Step, Mapping, Result, Value);
                end;
            Mapping.Operation::Divide:
                SetNumber(Step, Mapping, Divide(Step, Mapping, Input, Output), Value);
            Mapping.Operation::Min, Mapping.Operation::Max:
                begin
                    Left := ReadOperand(Step, Mapping, Input, Output, Mapping."Source Path");
                    Right := ReadSecondNumber(Step, Mapping, Input, Output);
                    if (Mapping.Operation = Mapping.Operation::Min) = (Right < Left) then
                        Left := Right;
                    SetNumber(Step, Mapping, Left, Value);
                end;
            Mapping.Operation::Absolute:
                SetNumber(Step, Mapping, Abs(ReadOperand(Step, Mapping, Input, Output, Mapping."Source Path")), Value);
            Mapping.Operation::"Calculate Date":
                Value.SetValue(CalculateDate(Step, Mapping, Input, Output));
            Mapping.Operation::"Days Between":
                Value.SetValue(CountDays(Step, Mapping, Input, Output));
            Mapping.Operation::Round:
                begin
                    Left := ReadOperand(Step, Mapping, Input, Output, Mapping."Source Path");
                    if not TryParseNumber(Mapping."Argument 1", Right) then
                        Fail(Step, Mapping, Mapping."Source Path", PrecisionTxt);
                    if Right <= 0 then
                        Fail(Step, Mapping, Mapping."Source Path", PrecisionTxt);
                    if not (Mapping."Argument 2" in ['', '=', '>', '<']) then
                        Fail(Step, Mapping, Mapping."Source Path", DirectionTxt);
                    if not TryCalculate(Mapping.Operation, Left, Right, Mapping."Argument 2", Result) then
                        Fail(Step, Mapping, Mapping."Source Path", OverflowTxt);
                    SetNumber(Step, Mapping, Result, Value);
                end;
            Mapping.Operation::Count:
                begin
                    List := ReadList(Step, Mapping, Input, Output, Mapping."Source Path");
                    Value.SetValue(List.Count());
                end;
            Mapping.Operation::Sum:
                begin
                    List := ReadList(Step, Mapping, Input, Output, Mapping."Source Path");
                    if Mapping."Argument 1" = '' then
                        Fail(Step, Mapping, Mapping."Source Path", PropertyTxt);
                    Position := 0;
                    foreach Element in List do begin
                        Path := StrSubstNo(ElementPathTok, Mapping."Source Path", Position, Mapping."Argument 1");
                        if not Element.IsObject() then
                            Fail(Step, Mapping, Path, NotObjectTxt);
                        if not JsonHelper.ResolveJsonPath(Element.AsObject(), Mapping."Argument 1", Property) then
                            Fail(Step, Mapping, Path, MissingTxt);
                        Right := ReadNumber(Step, Mapping, Property, Path);
                        Left := Result;
                        if not TryCalculate(Mapping.Operation::Add, Left, Right, '', Result) then
                            Fail(Step, Mapping, Path, OverflowTxt);
                        CheckArithmeticPrecision(Step, Mapping, Mapping.Operation::Add, Left, Right, Result, Path);
                        Position += 1;
                    end;
                    SetNumber(Step, Mapping, Result, Value);
                end;
            Mapping.Operation::"Join Lists":
                begin
                    Paths.Add(Mapping."Source Path");
                    Paths.Add(Mapping."Argument 1");
                    if Mapping."Argument 2" <> '' then
                        Paths.Add(Mapping."Argument 2");
                    foreach Path in Paths do begin
                        List := ReadList(Step, Mapping, Input, Output, Path);
                        foreach Element in List do
                            Joined.Add(Element.Clone());
                    end;
                    exit(Joined.AsToken());
                end;
            Mapping.Operation::Lookup:
                exit(LookUpValue(Step, Mapping, Input, Output));
            Mapping.Operation::"Filter Text":
                Value.SetValue(BuildFilterText(Step, Mapping, Input, Output));
            Mapping.Operation::"Format Number", Mapping.Operation::"Format Date":
                Value.SetValue(FormatText(Step, Mapping, Input, Output));
        end;
        exit(Value.AsToken());
    end;

    // Rounded once, on the quotient. The unrounded quotient may have any number of decimals, as 1 / 3 has.
    local procedure Divide(Step: Record "Playbook Step ori"; Mapping: Record "Playbook Transform ori"; Input: JsonObject; Output: JsonObject) Result: Decimal
    var
        Left: Decimal;
        Right: Decimal;
        Precision: Decimal;
        Reason: Text;
    begin
        Left := ReadOperand(Step, Mapping, Input, Output, Mapping."Source Path");
        Right := ReadSecondNumber(Step, Mapping, Input, Output);
        if Right = 0 then
            Fail(Step, Mapping, Mapping."Argument 1", ZeroDivisorTxt);
        if not IsNumberArgumentValid(Mapping.Operation, 2, Mapping."Argument 2", Reason) then
            Fail(Step, Mapping, Mapping."Source Path", Reason);
        if not IsNumberArgumentValid(Mapping.Operation, 3, Mapping."Argument 3", Reason) then
            Fail(Step, Mapping, Mapping."Source Path", Reason);
        TryParseNumber(Mapping."Argument 2", Precision);
        if not TryDivide(Left, Right, Precision, Mapping."Argument 3", Result) then
            Fail(Step, Mapping, Mapping."Source Path", OverflowTxt);
        CheckDigits(Step, Mapping, Result, DecimalPlaces(Precision), Mapping."Source Path");
    end;

    [TryFunction]
    local procedure TryDivide(Left: Decimal; Right: Decimal; Precision: Decimal; Direction: Text; var Result: Decimal)
    begin
        if Direction = '' then
            Direction := '=';
        Result := Round(Left / Right, Precision, Direction);
        CheckRange(Result);
    end;

    // A variable can hold a larger Decimal than a parameter can. Called inside the try functions, which also catch the error
    // of the platform when the value does not fit the parameter, so that the refusal names the step.
    local procedure CheckRange(Result: Decimal)
    begin
        if (Result > 999999999999999.99) or (Result < -999999999999999.99) then
            Error(ErrorInfo.Create(OverflowTxt));
    end;

    local procedure ReadSecondNumber(Step: Record "Playbook Step ori"; Mapping: Record "Playbook Transform ori"; Input: JsonObject; Output: JsonObject) Number: Decimal
    begin
        if Mapping."Argument 1" = '' then
            Fail(Step, Mapping, Mapping."Source Path", SecondValueTxt);
        if not IsNumberLiteral(Mapping."Argument 1") then
            exit(ReadOperand(Step, Mapping, Input, Output, Mapping."Argument 1"));
        if not TryParseNumber(Mapping."Argument 1", Number) then
            Fail(Step, Mapping, Mapping."Argument 1", NotNumberTxt);
    end;

    local procedure CalculateDate(Step: Record "Playbook Step ori"; Mapping: Record "Playbook Transform ori"; Input: JsonObject; Output: JsonObject): Text
    var
        TransformDate: Codeunit "Transform Date ori";
        FormulaText: Text;
        Reason: Text;
        SourceDate: Date;
        Result: Date;
    begin
        SourceDate := ReadDate(Step, Mapping, Input, Output, Mapping."Source Path");
        if Mapping."Argument 1" = '' then
            Fail(Step, Mapping, Mapping."Source Path", TransformDate.MissingFormulaReason());
        FormulaText := Mapping."Argument 1";
        if FormulaText.StartsWith('@') then
            FormulaText := ReadText(Step, Mapping, Input, Output, FormulaText);
        if not TransformDate.IsFormulaValid(FormulaText, Reason) then
            Fail(Step, Mapping, Mapping."Argument 1", Reason);
        if not TransformDate.Calculate(SourceDate, FormulaText, Result, Reason) then
            Fail(Step, Mapping, Mapping."Source Path", Reason);
        exit(Format(Result, 0, 9));
    end;

    local procedure CountDays(Step: Record "Playbook Step ori"; Mapping: Record "Playbook Transform ori"; Input: JsonObject; Output: JsonObject): Integer
    var
        TransformDate: Codeunit "Transform Date ori";
        Reason: Text;
        FirstDate: Date;
        SecondDate: Date;
    begin
        FirstDate := ReadDate(Step, Mapping, Input, Output, Mapping."Source Path");
        if Mapping."Argument 1" = '' then
            Fail(Step, Mapping, Mapping."Source Path", TransformDate.MissingSecondDateReason());
        if not TransformDate.IsDateShape(Mapping."Argument 1") then
            exit(ReadDate(Step, Mapping, Input, Output, Mapping."Argument 1") - FirstDate);
        if not TransformDate.ReadDate(Mapping."Argument 1", SecondDate, Reason) then
            Fail(Step, Mapping, Mapping."Argument 1", Reason);
        exit(SecondDate - FirstDate);
    end;

    local procedure ReadDate(Step: Record "Playbook Step ori"; Mapping: Record "Playbook Transform ori"; Input: JsonObject; Output: JsonObject; Path: Text) Result: Date
    var
        TransformDate: Codeunit "Transform Date ori";
        Reason: Text;
    begin
        if not TransformDate.ReadDate(ReadText(Step, Mapping, Input, Output, Path), Result, Reason) then
            Fail(Step, Mapping, Path, Reason);
    end;

    /// <summary>Keeps Lookup indexes and the patterns that ran into the time limit between Execute calls. For one step execution over many rows; the caller drops the instance afterwards.</summary>
    internal procedure KeepIndexesBetweenRows()
    begin
        ClearIndexes();
        KeepIndexes := true;
    end;

    /// <summary>Tells whether a later Default mapping of the step takes over when a Lookup or Regex Extract finds nothing.</summary>
    /// <param name="Mapping">The Lookup or Regex Extract mapping.</param>
    /// <returns>True when a later Default reads exactly this target and writes another, non-overlapping target.</returns>
    internal procedure HasFallback(Mapping: Record "Playbook Transform ori"): Boolean
    var
        Fallback: Record "Playbook Transform ori";
    begin
        Fallback.SetRange("Playbook Code", Mapping."Playbook Code");
        Fallback.SetRange("Step No.", Mapping."Step No.");
        Fallback.SetFilter("Line No.", '>%1', Mapping."Line No.");
        Fallback.SetRange(Operation, Fallback.Operation::Default);
        Fallback.SetLoadFields("Target Path", "Source Path");
        Fallback.ReadIsolation := IsolationLevel::ReadCommitted;
        if Fallback.FindSet() then
            repeat
                if (Fallback."Source Path" = RowPrefixTok + Mapping."Target Path") and (Fallback."Target Path" <> Mapping."Target Path") and
                   not Fallback."Target Path".StartsWith(Mapping."Target Path" + '.') and not Mapping."Target Path".StartsWith(Fallback."Target Path" + '.')
                then
                    exit(true);
            until Fallback.Next() = 0;
        exit(false);
    end;

    /// <summary>Judges the form of a reference. Embedded @_iter is expanded only in workspace references, as when it is resolved.</summary>
    /// <param name="Path">Input path, @workspace reference or @_row reference.</param>
    /// <returns>True when every segment has a name and at most one whole-number index.</returns>
    internal procedure IsReferenceSyntaxValid(Path: Text): Boolean
    var
        Segment: Text;
        IndexText: Text;
        Bracket: Integer;
    begin
        if Path.StartsWith('@') and not Path.StartsWith('@_row') then
            Path := CopyStr(Path, 2).Replace('@_iter', '0');
        if Path.Contains('@_iter') then
            exit(false);
        foreach Segment in Path.Split('.') do begin
            if Segment = '' then
                exit(false);
            Bracket := Segment.IndexOf('[');
            if Bracket = 0 then begin
                if Segment.Contains(']') then
                    exit(false);
            end else begin
                if (Bracket = 1) or not Segment.EndsWith(']') then
                    exit(false);
                IndexText := CopyStr(Segment, Bracket + 1, StrLen(Segment) - Bracket - 1);
                if (IndexText = '') or (DelChr(IndexText, '=', '0123456789') <> '') then
                    exit(false);
            end;
        end;
        exit(true);
    end;

    /// <summary>Largest filter that Filter Text returns, measured through the tableView of Data.Records.Get.</summary>
    /// <returns>Number of characters, quotes and separators included.</returns>
    internal procedure MaxFilterLength(): Integer
    begin
        exit(40000);
    end;

    /// <summary>Largest number of constants in one filter; Business Central refuses a view with more than about 2,000.</summary>
    /// <returns>Number of constants: two for most values.</returns>
    internal procedure MaxFilterConstants(): Integer
    begin
        exit(2000);
    end;

    /// <summary>Raised once for every list that a Lookup indexes, so that a test can count the scans.</summary>
    /// <param name="PlaybookCode">Playbook of the step.</param>
    /// <param name="StepNo">Transform step.</param>
    /// <param name="LineNo">Lookup mapping.</param>
    /// <param name="EntryCount">Entries read from the list.</param>
    [InternalEvent(false)]
    local procedure OnAfterIndexLookupList(PlaybookCode: Code[20]; StepNo: Integer; LineNo: Integer; EntryCount: Integer)
    begin
    end;

    local procedure ClearIndexes()
    begin
        Clear(IndexedValues);
        Clear(IndexedFailures);
        Clear(ListErrorPaths);
        Clear(ListErrorReasons);
        Clear(TimedOutLines);
    end;

    local procedure LookUpValue(Step: Record "Playbook Step ori"; Mapping: Record "Playbook Transform ori"; Input: JsonObject; Output: JsonObject): JsonToken
    var
        NullValue: JsonValue;
        Token: JsonToken;
        Values: Dictionary of [Text, JsonToken];
        Failures: Dictionary of [Text, Text];
        KeyText: Text;
        Reason: Text;
        HasKey: Boolean;
    begin
        CheckProperty(Step, Mapping, Mapping."Argument 2");
        CheckProperty(Step, Mapping, Mapping."Argument 3");
        IndexList(Step, Mapping, Input, Output, Values, Failures);

        if ReadOptional(Step, Mapping, Input, Output, Mapping."Source Path", Token) then
            HasKey := not IsNullValue(Token);
        if HasKey then begin
            if not TryGetKey(Token, KeyText, Reason) then
                Fail(Step, Mapping, Mapping."Source Path", Reason);
            if Failures.Get(KeyText, Reason) then
                Fail(Step, Mapping, Mapping."Source Path", StrSubstNo(Reason, Mapping."Argument 1", Mapping."Argument 2", KeyText, Mapping."Argument 3"));
            if Values.Get(KeyText, Token) then
                exit(Token.Clone());
        end;

        if HasFallback(Mapping) then begin
            NullValue.SetValueToNull();
            exit(NullValue.AsToken());
        end;
        if not HasKey then
            Fail(Step, Mapping, Mapping."Source Path", StrSubstNo(NoValueToMatchTxt, Mapping."Target Path"));
        Fail(Step, Mapping, Mapping."Source Path", StrSubstNo(NoMatchTxt, Mapping."Argument 1", Mapping."Argument 2", KeyText, Mapping."Target Path"));
    end;

    // One pass over the list. The index is kept for later rows only while no row can change the list.
    local procedure IndexList(Step: Record "Playbook Step ori"; Mapping: Record "Playbook Transform ori"; Input: JsonObject; Output: JsonObject; var Values: Dictionary of [Text, JsonToken]; var Failures: Dictionary of [Text, Text])
    var
        JsonHelper: Codeunit "Playbook JSON Helper ori";
        List: JsonArray;
        Element: JsonToken;
        Property: JsonToken;
        Existing: JsonToken;
        KeyText: Text;
        Reason: Text;
        Position: Integer;
    begin
        if ListErrorPaths.ContainsKey(Mapping."Line No.") then
            Fail(Step, Mapping, ListErrorPaths.Get(Mapping."Line No."), ListErrorReasons.Get(Mapping."Line No."));
        if IndexedValues.ContainsKey(Mapping."Line No.") then begin
            Values := IndexedValues.Get(Mapping."Line No.");
            Failures := IndexedFailures.Get(Mapping."Line No.");
            exit;
        end;

        if not IsReferenceValid(Output, Mapping."Argument 1") then
            Fail(Step, Mapping, Mapping."Argument 1", ReferenceTxt);
        List := ReadList(Step, Mapping, Input, Output, Mapping."Argument 1");
        Position := 0;
        foreach Element in List do begin
            Reason := '';
            if not Element.IsObject() then
                Reason := NotObjectTxt
            else
                if not JsonHelper.ResolveJsonPath(Element.AsObject(), Mapping."Argument 2", Property) then
                    Reason := MissingTxt
                else
                    if TryGetKey(Property, KeyText, Reason) then
                        if not JsonHelper.ResolveJsonPath(Element.AsObject(), Mapping."Argument 3", Property) then
                            Failures.Set(KeyText, NoReturnTxt)
                        else
                            if not Values.Get(KeyText, Existing) then
                                Values.Add(KeyText, Property)
                            else
                                if not AreJsonEqual(Existing, Property) then
                                    Failures.Set(KeyText, ConflictTxt);
            if Reason <> '' then begin
                if KeepIndexes and IsUnchangingList(Step, Mapping."Argument 1") then begin
                    ListErrorPaths.Add(Mapping."Line No.", StrSubstNo(ElementPathTok, Mapping."Argument 1", Position, Mapping."Argument 2"));
                    ListErrorReasons.Add(Mapping."Line No.", Reason);
                end;
                Fail(Step, Mapping, StrSubstNo(ElementPathTok, Mapping."Argument 1", Position, Mapping."Argument 2"), Reason);
            end;
            Position += 1;
        end;
        if KeepIndexes and IsUnchangingList(Step, Mapping."Argument 1") then begin
            IndexedValues.Add(Mapping."Line No.", Values);
            IndexedFailures.Add(Mapping."Line No.", Failures);
        end;
        OnAfterIndexLookupList(Step."Playbook Code", Step."Step No.", Mapping."Line No.", List.Count());
    end;

    // False for a list that can differ between rows of one step execution: the input row, @_row, @_current, a path
    // with @_iter, the running status and what this step itself has written.
    local procedure IsUnchangingList(Step: Record "Playbook Step ori"; Path: Text): Boolean
    var
        Root: Text;
    begin
        if not Path.StartsWith('@') or Path.Contains('@_iter') then
            exit(false);
        if Path.StartsWith(CollectPrefixTok) then
            Root := CopyStr(Path, StrLen(CollectPrefixTok) + 1)
        else
            Root := CopyStr(Path, 2).Split('.').Get(1);
        if Root = '_initial' then
            exit(true);
        exit((Root <> '') and (DelChr(Root, '=', '0123456789') = '') and (Root <> Format(Step."Step No.", 0, 9)));
    end;

    local procedure CheckProperty(Step: Record "Playbook Step ori"; Mapping: Record "Playbook Transform ori"; PropertyPath: Text)
    begin
        if not IsTargetPathValid(PropertyPath) then
            Fail(Step, Mapping, Mapping."Source Path", StrSubstNo(PropertyPathTxt, PropertyPath));
    end;

    // False when the reference is sound but holds no value; an unsound reference fails the row.
    local procedure ReadOptional(Step: Record "Playbook Step ori"; Mapping: Record "Playbook Transform ori"; Input: JsonObject; Output: JsonObject; Path: Text; var Token: JsonToken): Boolean
    var
        Found: Boolean;
    begin
        if not IsReferenceValid(Output, Path) then
            Fail(Step, Mapping, Path, ReferenceTxt);
        if not TryResolveReference(Input, Output, Path, Token, Found) then
            Fail(Step, Mapping, Path, ReferenceTxt);
        exit(Found);
    end;

    [TryFunction]
    local procedure TryResolveReference(Input: JsonObject; Output: JsonObject; Path: Text; var Token: JsonToken; var Found: Boolean)
    begin
        Found := ResolveReference(Input, Output, Path, Token);
    end;

    // Every earlier mapping has written its target, so an @_row root that the output lacks has no producer.
    local procedure IsReferenceValid(Output: JsonObject; Path: Text): Boolean
    var
        Root: Text;
    begin
        if (Path = '') or not IsReferenceSyntaxValid(Path) then
            exit(false);
        if not Path.StartsWith('@') then
            exit(true);
        if Path.StartsWith(RowPrefixTok) then begin
            Root := CopyStr(Path, StrLen(RowPrefixTok) + 1).Split('.').Get(1);
            exit(Output.Contains(Root.Split('[').Get(1)));
        end;
        if Path.StartsWith(CollectPrefixTok) then begin
            Root := CopyStr(Path, StrLen(CollectPrefixTok) + 1);
            exit((Root <> '') and (DelChr(Root, '=', '0123456789') = ''));
        end;
        Root := CopyStr(Path, 2).Split('.').Get(1);
        if DelChr(Root, '=', '0123456789') = '' then
            exit(true);
        exit(Root in ['_current', '_initial', '_iter', '_sys', '_who', '_run', '_steps']);
    end;

    // Text stays as it is. Numbers and booleans become invariant text, so that 10, 10.0 and 1e1 all match the text 10.
    local procedure TryGetKey(Token: JsonToken; var KeyText: Text; var Reason: Text): Boolean
    var
        Serialized: Text;
    begin
        Clear(KeyText);
        Clear(Reason);
        if not Token.IsValue() then begin
            Reason := KeyTypeTxt;
            exit(false);
        end;
        if Token.AsValue().IsNull() then begin
            Reason := NullTxt;
            exit(false);
        end;
        Token.WriteTo(Serialized);
        if Serialized.StartsWith('"') then begin
            KeyText := Token.AsValue().AsText();
            exit(true);
        end;
        if Serialized in ['true', 'false'] then begin
            KeyText := Serialized;
            exit(true);
        end;
        if TryNumberText(Serialized, KeyText) then
            exit(true);
        Reason := KeyPrecisionTxt;
        exit(false);
    end;

    // Works on the digits only: no Decimal or floating point conversion can merge two different numbers.
    local procedure TryNumberText(Serialized: Text; var NumberText: Text): Boolean
    var
        Digits: Text;
        Fraction: Text;
        Exponent: Integer;
        Point: Integer;
        Position: Integer;
        IsNegative: Boolean;
        IsWhole: Boolean;
    begin
        NumberText := Serialized.ToUpper();
        IsNegative := NumberText.StartsWith('-');
        NumberText := DelChr(NumberText, '<', '-');
        Position := NumberText.IndexOf('E');
        IsWhole := (Position = 0) and not NumberText.Contains('.');
        if Position > 0 then begin
            if not Evaluate(Exponent, DelChr(CopyStr(NumberText, Position + 1), '<', '+'), 9) then
                exit(false);
            NumberText := CopyStr(NumberText, 1, Position - 1);
        end;
        Digits := NumberText;
        Position := NumberText.IndexOf('.');
        if Position > 0 then begin
            Digits := CopyStr(NumberText, 1, Position - 1);
            Fraction := CopyStr(NumberText, Position + 1);
        end;
        if (Digits + Fraction = '') or (DelChr(Digits + Fraction, '=', '0123456789') <> '') then
            exit(false);
        Point := StrLen(Digits) + Exponent;
        Digits := Digits + Fraction;
        NumberText := DelChr(Digits, '<', '0');
        Point -= StrLen(Digits) - StrLen(NumberText);
        Digits := DelChr(NumberText, '>', '0');
        if Digits = '' then begin
            NumberText := '0';
            exit(true);
        end;
        // The platform reads a fraction or an exponent as a floating point number, exact to 15 digits only.
        if not IsWhole and (StrLen(Digits) > 15) then
            exit(false);
        case true of
            Point <= 0:
                NumberText := '0.' + PadStr('', -Point, '0') + Digits;
            Point >= StrLen(Digits):
                NumberText := PadStr(Digits, Point, '0');
            else
                NumberText := CopyStr(Digits, 1, Point) + '.' + CopyStr(Digits, Point + 1);
        end;
        if IsNegative then
            NumberText := '-' + NumberText;
        exit(true);
    end;

    // Type, nested values and array order count; the order of object members does not.
    local procedure AreJsonEqual(Left: JsonToken; Right: JsonToken): Boolean
    var
        LeftChild: JsonToken;
        RightChild: JsonToken;
        LeftText: Text;
        RightText: Text;
        LeftNumber: Text;
        RightNumber: Text;
        PropertyName: Text;
        Index: Integer;
    begin
        case true of
            Left.IsObject():
                begin
                    if not Right.IsObject() then
                        exit(false);
                    if Left.AsObject().Keys().Count() <> Right.AsObject().Keys().Count() then
                        exit(false);
                    foreach PropertyName in Left.AsObject().Keys() do begin
                        Left.AsObject().Get(PropertyName, LeftChild);
                        if not Right.AsObject().Get(PropertyName, RightChild) then
                            exit(false);
                        if not AreJsonEqual(LeftChild, RightChild) then
                            exit(false);
                    end;
                    exit(true);
                end;
            Left.IsArray():
                begin
                    if not Right.IsArray() then
                        exit(false);
                    if Left.AsArray().Count() <> Right.AsArray().Count() then
                        exit(false);
                    for Index := 0 to Left.AsArray().Count() - 1 do begin
                        Left.AsArray().Get(Index, LeftChild);
                        Right.AsArray().Get(Index, RightChild);
                        if not AreJsonEqual(LeftChild, RightChild) then
                            exit(false);
                    end;
                    exit(true);
                end;
        end;
        if not Right.IsValue() then
            exit(false);
        Left.WriteTo(LeftText);
        Right.WriteTo(RightText);
        if LeftText = RightText then
            exit(true);
        if IsNumberText(LeftText) and IsNumberText(RightText) then
            if TryNumberText(LeftText, LeftNumber) and TryNumberText(RightText, RightNumber) then
                exit(LeftNumber = RightNumber);
        exit(false);
    end;

    local procedure IsNumberText(Serialized: Text): Boolean
    begin
        exit(CopyStr(Serialized, 1, 1) in ['-', '0', '1', '2', '3', '4', '5', '6', '7', '8', '9']);
    end;

    local procedure IsNullValue(Token: JsonToken): Boolean
    begin
        if not Token.IsValue() then
            exit(false);
        exit(Token.AsValue().IsNull());
    end;

    // 'value'&????? for every value. The quotes, with embedded quotes doubled, make the characters literal, except *, ?
    // and @: Business Central takes those literally only as the ends of a range. The question marks fix the length,
    // because the database takes some texts of different length as equal, such as thorn and th, or ae and its ligature.
    // Case follows the collation of the database: where ab equals AB, no filter can tell them apart.
    local procedure BuildFilterText(Step: Record "Playbook Step ori"; Mapping: Record "Playbook Transform ori"; Input: JsonObject; Output: JsonObject): Text
    var
        JsonHelper: Codeunit "Playbook JSON Helper ori";
        List: JsonArray;
        Element: JsonToken;
        Property: JsonToken;
        Seen: Dictionary of [Text, Boolean];
        FilterBuilder: TextBuilder;
        Path: Text;
        FilterValue: Text;
        Term: Text;
        Serialized: Text;
        ConstantCount: Integer;
        Depth: Integer;
        LowestDepth: Integer;
        Position: Integer;
    begin
        CheckProperty(Step, Mapping, Mapping."Argument 1");
        if not IsReferenceValid(Output, Mapping."Source Path") then
            Fail(Step, Mapping, Mapping."Source Path", ReferenceTxt);
        List := ReadList(Step, Mapping, Input, Output, Mapping."Source Path");
        if List.Count() = 0 then
            Fail(Step, Mapping, Mapping."Source Path", EmptyListTxt);
        Position := 0;
        foreach Element in List do begin
            Path := StrSubstNo(ElementPathTok, Mapping."Source Path", Position, Mapping."Argument 1");
            if not Element.IsObject() then
                Fail(Step, Mapping, Path, NotObjectTxt);
            if not JsonHelper.ResolveJsonPath(Element.AsObject(), Mapping."Argument 1", Property) then
                Fail(Step, Mapping, Path, MissingTxt);
            if IsNullValue(Property) then
                Fail(Step, Mapping, Path, NullTxt);
            Property.WriteTo(Serialized);
            if not Serialized.StartsWith('"') then
                Fail(Step, Mapping, Path, FilterNotTextTxt);
            FilterValue := Property.AsValue().AsText();
            if not Seen.ContainsKey(FilterValue) then begin
                Seen.Add(FilterValue, true);
                if Seen.Count() > 1 then
                    FilterBuilder.Append('|');
                if HasInseparableCharacter(FilterValue) then
                    Fail(Step, Mapping, Path, InseparableTxt);
                Term := '''' + FilterValue.Replace('''', '''''') + '''';
                TrackParentheses(FilterValue, Depth, LowestDepth);
                ConstantCount += 1;
                if DelChr(FilterValue, '=', '*?@') <> FilterValue then begin
                    Term += '..' + Term;
                    TrackParentheses(FilterValue, Depth, LowestDepth);
                    ConstantCount += 1;
                end;
                if FilterValue <> '' then begin
                    Term += '&' + PadStr('', StrLen(FilterValue), '?');
                    ConstantCount += 1;
                end;
                FilterBuilder.Append(Term);
            end;
            Position += 1;
        end;
        // Foundation counts parentheses in a tableView, also quoted ones. The added terms hold them in balance and
        // select nothing, because no value is both blank and a parenthesis.
        FilterValue := RepeatText(OpenTermTok, -LowestDepth) + FilterBuilder.ToText() + RepeatText(CloseTermTok, Depth - LowestDepth);
        if (StrLen(FilterValue) > MaxFilterLength()) or (ConstantCount + 2 * (Depth - 2 * LowestDepth) > MaxFilterConstants()) then
            Fail(Step, Mapping, Mapping."Source Path", StrSubstNo(FilterTooLongTxt, Format(MaxFilterLength(), 0, 9), Format(MaxFilterConstants(), 0, 9)));
        exit(FilterValue);
    end;

    // Combining accents, invisible characters and full-width forms: the database finds them equal to other text, or does
    // not count them, so that no filter selects exactly the records with such a value.
    local procedure HasInseparableCharacter(FilterValue: Text): Boolean
    var
        Position: Integer;
        CharacterCode: Integer;
    begin
        for Position := 1 to StrLen(FilterValue) do begin
            CharacterCode := FilterValue[Position];
            if CharacterCode in [173, 768 .. 879, 8203 .. 8207, 65279 .. 65519] then
                exit(true);
        end;
        exit(false);
    end;

    local procedure TrackParentheses(FilterValue: Text; var Depth: Integer; var LowestDepth: Integer)
    var
        Position: Integer;
    begin
        if not (FilterValue.Contains('(') or FilterValue.Contains(')')) then
            exit;
        for Position := 1 to StrLen(FilterValue) do
            case FilterValue[Position] of
                '(':
                    Depth += 1;
                ')':
                    begin
                        Depth -= 1;
                        if Depth < LowestDepth then
                            LowestDepth := Depth;
                    end;
            end;
    end;

    local procedure RepeatText(Term: Text; Times: Integer): Text
    var
        Builder: TextBuilder;
        Index: Integer;
    begin
        for Index := 1 to Times do
            Builder.Append(Term);
        exit(Builder.ToText());
    end;

    local procedure FormatText(Step: Record "Playbook Step ori"; Mapping: Record "Playbook Transform ori"; Input: JsonObject; Output: JsonObject): Text
    var
        TransformFormat: Codeunit "Transform Format ori";
        Culture: Text;
        Result: Text;
        Reason: Text;
        Formatted: Boolean;
    begin
        if not TransformFormat.IsFormatValid(Mapping.Operation, Mapping."Argument 1", Reason) then
            Fail(Step, Mapping, Mapping."Source Path", Reason);
        if Mapping."Argument 2".StartsWith('@') then begin
            if not TransformFormat.FindReferencedCulture(ReadText(Step, Mapping, Input, Output, Mapping."Argument 2"), Culture, Reason) then
                Fail(Step, Mapping, Mapping."Argument 2", Reason);
        end else
            if Mapping."Argument 2" <> '' then
                if not TransformFormat.FindCulture(Mapping."Argument 2", Culture, Reason) then
                    Fail(Step, Mapping, Mapping."Argument 2", Reason);
        if Mapping.Operation = Mapping.Operation::"Format Number" then
            Formatted := TransformFormat.FormatNumber(ReadOperand(Step, Mapping, Input, Output, Mapping."Source Path"), Mapping."Argument 1", Culture, Result, Reason)
        else
            Formatted := TransformFormat.FormatDate(ReadText(Step, Mapping, Input, Output, Mapping."Source Path"), Mapping."Argument 1", Culture, Result, Reason);
        if not Formatted then
            Fail(Step, Mapping, Mapping."Source Path", Reason);
        exit(Result);
    end;

    // BC arithmetic can shorten a result to 18 significant digits before serialization sees it.
    // Refuse when the operands can require more digits, rather than passing that shortened result.
    local procedure CheckArithmeticPrecision(Step: Record "Playbook Step ori"; Mapping: Record "Playbook Transform ori"; Operation: Enum "Transform Operation ori"; Left: Decimal; Right: Decimal; Result: Decimal; Path: Text)
    var
        Places: Integer;
    begin
        Places := DecimalPlaces(Left);
        if Operation = Operation::Multiply then
            Places += DecimalPlaces(Right)
        else
            if DecimalPlaces(Right) > Places then
                Places := DecimalPlaces(Right);
        CheckDigits(Step, Mapping, Result, Places, Path);
    end;

    local procedure CheckDigits(Step: Record "Playbook Step ori"; Mapping: Record "Playbook Transform ori"; Result: Decimal; Places: Integer; Path: Text)
    var
        IntegerText: Text;
        Point: Integer;
    begin
        IntegerText := Format(Abs(Result), 0, 9);
        Point := IntegerText.IndexOf('.');
        if Point > 0 then
            IntegerText := CopyStr(IntegerText, 1, Point - 1);
        IntegerText := DelChr(IntegerText, '<', '0');
        if StrLen(IntegerText) + Places > 18 then
            Fail(Step, Mapping, Path, PrecisionLostTxt);
    end;

    local procedure DecimalPlaces(Number: Decimal): Integer
    var
        NumberText: Text;
        Point: Integer;
    begin
        NumberText := Format(Abs(Number), 0, 9);
        Point := NumberText.IndexOf('.');
        if Point = 0 then
            exit(0);
        exit(StrLen(DelChr(CopyStr(NumberText, Point + 1), '>', '0')));
    end;

    // Prefer a JSON number; otherwise carry exact invariant text through the runner's JSON reader.
    local procedure SetNumber(Step: Record "Playbook Step ori"; Mapping: Record "Playbook Transform ori"; Number: Decimal; var Value: JsonValue)
    var
        ReadBack: JsonToken;
        Serialized: Text;
        Carried: Decimal;
    begin
        Value.SetValue(Number);
        Value.WriteTo(Serialized);
        if ReadBack.ReadFrom(Serialized) then
            if TryReadNumericToken(ReadBack, Carried) then
                if Carried = Number then
                    exit;
        Serialized := Format(Number, 0, 9);
        if TryParseNumber(Serialized, Carried) then
            if Carried = Number then begin
                Value.SetValue(Serialized);
                exit;
            end;
        Fail(Step, Mapping, Mapping."Source Path", PrecisionLostTxt);
    end;

    // JSON numbers may serialize with an exponent. Numeric text keeps the existing strict parser.
    local procedure TryReadNumericToken(Token: JsonToken; var Number: Decimal): Boolean
    var
        Serialized: Text;
    begin
        Token.WriteTo(Serialized);
        if Serialized.StartsWith('"') then
            exit(TryParseNumber(Token.AsValue().AsText(), Number));
        if not (Serialized.Contains('E') or Serialized.Contains('e')) then
            exit(TryParseNumber(Serialized, Number));
        exit(Evaluate(Number, Serialized, 9));
    end;

    local procedure ReadOperand(Step: Record "Playbook Step ori"; Mapping: Record "Playbook Transform ori"; Input: JsonObject; Output: JsonObject; Path: Text): Decimal
    var
        Token: JsonToken;
    begin
        if not ResolveReference(Input, Output, Path, Token) then
            Fail(Step, Mapping, Path, MissingTxt);
        exit(ReadNumber(Step, Mapping, Token, Path));
    end;

    local procedure ReadText(Step: Record "Playbook Step ori"; Mapping: Record "Playbook Transform ori"; Input: JsonObject; Output: JsonObject; Path: Text): Text
    var
        Token: JsonToken;
        Serialized: Text;
    begin
        if not ResolveReference(Input, Output, Path, Token) then
            Fail(Step, Mapping, Path, MissingTxt);
        if not Token.IsValue() then
            Fail(Step, Mapping, Path, NotTextTxt);
        if Token.AsValue().IsNull() then
            Fail(Step, Mapping, Path, NullTxt);
        Token.WriteTo(Serialized);
        if not Serialized.StartsWith('"') then
            Fail(Step, Mapping, Path, NotTextTxt);
        exit(Token.AsValue().AsText());
    end;

    local procedure ReadNumber(Step: Record "Playbook Step ori"; Mapping: Record "Playbook Transform ori"; Token: JsonToken; Path: Text): Decimal
    var
        Number: Decimal;
    begin
        if not Token.IsValue() then
            Fail(Step, Mapping, Path, NotNumberTxt);
        if Token.AsValue().IsNull() then
            Fail(Step, Mapping, Path, NullTxt);
        if not TryReadNumericToken(Token, Number) then
            Fail(Step, Mapping, Path, NotNumberTxt);
        exit(Number);
    end;

    local procedure ReadList(Step: Record "Playbook Step ori"; Mapping: Record "Playbook Transform ori"; Input: JsonObject; Output: JsonObject; Path: Text): JsonArray
    var
        Token: JsonToken;
    begin
        if Path = '' then
            Fail(Step, Mapping, Path, MissingTxt);
        if not ResolveReference(Input, Output, Path, Token) then
            Fail(Step, Mapping, Path, MissingTxt);
        if not Token.IsArray() then
            Fail(Step, Mapping, Path, NotListTxt);
        exit(Token.AsArray());
    end;

    [TryFunction]
    local procedure TryCalculate(Operation: Enum "Transform Operation ori"; Left: Decimal; Right: Decimal; Direction: Text; var Result: Decimal)
    begin
        case Operation of
            Operation::Add:
                Result := Left + Right;
            Operation::Subtract:
                Result := Left - Right;
            Operation::Multiply:
                Result := Left * Right;
            Operation::Round:
                if Direction = '' then
                    Result := Round(Left, Right)
                else
                    Result := Round(Left, Right, Direction);
        end;
        CheckRange(Result);
    end;

    local procedure IsEmptyValue(Token: JsonToken): Boolean
    var
        Serialized: Text;
    begin
        if not Token.IsValue() then
            exit(false);
        if Token.AsValue().IsNull() then
            exit(true);
        Token.WriteTo(Serialized);
        exit(Serialized = '""');
    end;

    local procedure Fail(Step: Record "Playbook Step ori"; Mapping: Record "Playbook Transform ori"; Path: Text; Reason: Text)
    var
        Workspace: Codeunit "Playbook Workspace ori";
        Row: Text;
    begin
        Row := '0';
        if Step.IsForEach() then
            if not Workspace.GetValue('_iter', Row) then
                Row := '0';
        Error(ErrorInfo.Create(StrSubstNo(CalculationErr, Step."Step No.", Mapping."Target Path", Row, Path, Reason)));
    end;

    /// <summary>Applies a field operation without changing the supplied token.</summary>
    /// <param name="Operation">Operation to apply.</param>
    /// <param name="Source">Source JSON value; Copy accepts any JSON type.</param>
    /// <param name="Argument1">Constant or search string.</param>
    /// <param name="Argument2">Replacement string.</param>
    /// <returns>The transformed token, with numeric/text type preserved for Negate.</returns>
    internal procedure ApplyOperation(Operation: Enum "Transform Operation ori"; Source: JsonToken; Argument1: Text; Argument2: Text): JsonToken
    var
        Value: JsonValue;
        Number: Decimal;
        SourceText: Text;
        Serialized: Text;
    begin
        case Operation of
            Operation::Copy:
                exit(Source.Clone());
            Operation::Constant:
                Value.SetValue(Argument1);
            Operation::Negate:
                begin
                    if not Source.IsValue() then
                        Error(ErrorInfo.Create(ScalarErr));
                    if Source.AsValue().IsNull() then
                        exit(Source.Clone());
                    SourceText := Source.AsValue().AsText();
                    if not Evaluate(Number, SourceText, 9) then
                        exit(Source.Clone());
                    Source.WriteTo(Serialized);
                    if Serialized.StartsWith('"') then
                        Value.SetValue(Format(-Number, 0, 9))
                    else
                        Value.SetValue(-Number);
                end;
            Operation::"Replace Text":
                begin
                    if not Source.IsValue() then
                        Error(ErrorInfo.Create(ScalarErr));
                    if Source.AsValue().IsNull() then
                        exit(Source.Clone());
                    if Argument1 = '' then
                        Error(ErrorInfo.Create(EmptySearchErr));
                    Value.SetValue(Source.AsValue().AsText().Replace(Argument1, Argument2));
                end;
            Operation::"Parse JSON":
                exit(ParseJson(Source));
            else
                Error(ErrorInfo.Create(UnknownOperationErr));
        end;
        exit(Value.AsToken());
    end;

    /// <summary>Turns JSON text into a JSON object or array token. An object or array source is copied, null stays null.</summary>
    /// <param name="Source">Source value holding JSON text, optionally wrapped in a Markdown code fence.</param>
    /// <returns>The parsed object or array.</returns>
    internal procedure ParseJson(Source: JsonToken): JsonToken
    var
        Parsed: JsonToken;
        JsonText: Text;
    begin
        if not Source.IsValue() then
            exit(Source.Clone());
        if Source.AsValue().IsNull() then
            exit(Source.Clone());
        JsonText := StripCodeFence(Source.AsValue().AsText());
        if not Parsed.ReadFrom(JsonText) then
            Error(ErrorInfo.Create(ParseJsonErr));
        if not (Parsed.IsObject() or Parsed.IsArray()) then
            Error(ErrorInfo.Create(ParseJsonScalarErr));
        exit(Parsed);
    end;

    local procedure StripCodeFence(JsonText: Text): Text
    var
        LineFeed: Text[1];
        FirstLineEnd: Integer;
    begin
        LineFeed[1] := 10;
        JsonText := JsonText.Trim();
        if not (JsonText.StartsWith('```') and JsonText.EndsWith('```') and (StrLen(JsonText) >= 6)) then
            exit(JsonText);
        JsonText := CopyStr(JsonText, 4, StrLen(JsonText) - 6);
        FirstLineEnd := JsonText.IndexOf(LineFeed);
        if (FirstLineEnd > 0) and (not CopyStr(JsonText, 1, FirstLineEnd - 1).Trim().StartsWith('{')) and (not CopyStr(JsonText, 1, FirstLineEnd - 1).Trim().StartsWith('[')) then
            JsonText := CopyStr(JsonText, FirstLineEnd + 1);
        exit(JsonText.Trim());
    end;

    /// <summary>Checks output property paths; output arrays and workspace writes are deliberately unsupported.</summary>
    /// <param name="Path">Dot-separated property path.</param>
    /// <returns>True for nonempty property segments without reference or array operators.</returns>
    internal procedure IsTargetPathValid(Path: Text): Boolean
    var
        Segment: Text;
    begin
        if Path = '' then
            exit(false);
        foreach Segment in Path.Split('.') do
            if (Segment.Trim() = '') or Segment.Contains('@') or Segment.Contains('[') or Segment.Contains(']') then
                exit(false);
        exit(true);
    end;

    local procedure SetOutputPath(var Output: JsonObject; Path: Text; Token: JsonToken)
    var
        Child: JsonObject;
        Existing: JsonToken;
        Segment: Text;
        Separator: Integer;
    begin
        Separator := Path.IndexOf('.');
        if Separator = 0 then begin
            if Output.Contains(Path) then
                Error(ErrorInfo.Create(StrSubstNo(DuplicateTargetErr, Path)));
            Output.Add(Path, Token.Clone());
            exit;
        end;
        Segment := CopyStr(Path, 1, Separator - 1);
        if Output.Get(Segment, Existing) then begin
            if not Existing.IsObject() then
                Error(ErrorInfo.Create(StrSubstNo(DuplicateTargetErr, Path)));
            Child := Existing.AsObject();
        end;
        SetOutputPath(Child, CopyStr(Path, Separator + 1), Token);
        if Output.Contains(Segment) then
            Output.Replace(Segment, Child)
        else
            Output.Add(Segment, Child);
    end;

    var
        IndexedValues: Dictionary of [Integer, Dictionary of [Text, JsonToken]];
        IndexedFailures: Dictionary of [Integer, Dictionary of [Text, Text]];
        ListErrorPaths: Dictionary of [Integer, Text];
        ListErrorReasons: Dictionary of [Integer, Text];
        TimedOutLines: List of [Integer];
        KeepIndexes: Boolean;
        PlatformErrorCode: Text;
        CollectPrefixTok: Label '@collect:', Locked = true;
        RowPrefixTok: Label '@_row.', Locked = true;
        OpenTermTok: Label '''''&''(''|', Locked = true;
        CloseTermTok: Label '|''''&'')''', Locked = true;
        ElementPathTok: Label '%1[%2].%3', Locked = true;
        CalculationErr: Label 'Transform step %1, target %2, row %3, source %4: %5', Comment = '%1 = step number, %2 = target path, %3 = row (iteration index from 0), %4 = source path, %5 = reason, is-IS=Umbreytingarskref %1, markslóð %2, röð %3, uppruni %4: %5';
        MissingTxt: Label 'the value is missing.', Comment = 'is-IS=gildið vantar.';
        NullTxt: Label 'the value is null.', Comment = 'is-IS=gildið er null.';
        NotNumberTxt: Label 'the value is not a number in invariant format that a Decimal holds exactly.', Comment = 'is-IS=gildið er ekki tala á óháðu sniði sem Decimal geymir nákvæmlega.';
        NotListTxt: Label 'the value is not a list.', Comment = 'is-IS=gildið er ekki listi.';
        NotObjectTxt: Label 'the list element is not an object.', Comment = 'is-IS=stak listans er ekki hlutur.';
        OverflowTxt: Label 'the result is too large for a Decimal (overflow).', Comment = 'is-IS=niðurstaðan er of stór fyrir Decimal (yfirflæði).';
        PrecisionLostTxt: Label 'the result has more digits than a JSON number can carry. Round the operands first.', Comment = 'is-IS=niðurstaðan hefur fleiri tölustafi en JSON tala ber. Námundaðu fyrst gildin sem reiknað er með.';
        ReferenceTxt: Label 'the reference is not valid.', Comment = 'is-IS=tilvísunin er ekki gild.';
        KeyTypeTxt: Label 'an object or a list cannot be matched.', Comment = 'is-IS=ekki er hægt að bera saman hlut eða lista.';
        KeyPrecisionTxt: Label 'the number has more than 15 significant digits. Send it as text.', Comment = 'is-IS=talan hefur fleiri en 15 marktæka tölustafi. Sendu hana sem texta.';
        PropertyPathTxt: Label '%1 is not a property path.', Comment = '%1 = property path, is-IS=%1 er ekki eigindaslóð.';
        NoValueToMatchTxt: Label 'the value is missing or null, so it matches no list entry. Add a later Default mapping that reads @_row.%1 to allow this.', Comment = '%1 = target path, is-IS=gildið vantar eða er null og samsvarar því engu staki listans. Bættu við síðari vörpun með aðgerðinni Sjálfgefið gildi sem les @_row.%1 til að leyfa þetta.';
        NoMatchTxt: Label 'no entry in %1 has %2 equal to "%3". Add a later Default mapping that reads @_row.%4 to allow this.', Comment = '%1 = list path, %2 = match property, %3 = value, %4 = target path, is-IS=ekkert stak í %1 hefur %2 jafnt og "%3". Bættu við síðari vörpun með aðgerðinni Sjálfgefið gildi sem les @_row.%4 til að leyfa þetta.';
        NoPatternMatchTxt: Label 'the pattern has no match, or the group took no part in it. Add a later Default mapping that reads @_row.%1 to allow this.', Comment = '%1 = target path, is-IS=mynstrið á enga samsvörun eða hópurinn tók ekki þátt í henni. Bættu við síðari vörpun með aðgerðinni Sjálfgefið gildi sem les @_row.%1 til að leyfa þetta.';
        ConflictTxt: Label 'several entries in %1 have %2 equal to "%3", with different values of %4.', Comment = '%1 = list path, %2 = match property, %3 = value, %4 = return property, is-IS=fleiri en eitt stak í %1 hefur %2 jafnt og "%3" en mismunandi gildi á %4.';
        NoReturnTxt: Label 'an entry in %1 with %2 equal to "%3" has no property %4.', Comment = '%1 = list path, %2 = match property, %3 = value, %4 = return property, is-IS=stak í %1 með %2 jafnt og "%3" hefur ekki eigindið %4.';
        EmptyListTxt: Label 'the list is empty, and an empty filter would select all records.', Comment = 'is-IS=listinn er tómur og tóm afmörkun myndi velja allar færslur.';
        NotTextTxt: Label 'the value is not text.', Comment = 'is-IS=gildið er ekki texti.';
        FilterNotTextTxt: Label 'the value is not text. Filter Text accepts Code and Text values only.', Comment = 'is-IS=gildið er ekki texti. Afmörkunartexti tekur aðeins við kóða- og textagildum.';
        InseparableTxt: Label 'the value has a combining accent, an invisible character or a full-width character, which Business Central cannot tell from other text in a filter.', Comment = 'is-IS=gildið hefur samsett broddmerki, ósýnilegan staf eða staf í fullri breidd, sem Business Central getur ekki greint frá öðrum texta í afmörkun.';
        FilterTooLongTxt: Label 'the filter is longer than %1 characters or has more than %2 terms (two for most values). Split the list and read in parts.', Comment = '%1 = largest number of characters, %2 = largest number of terms, is-IS=afmörkunin er lengri en %1 stafir eða hefur fleiri en %2 liði (tvo fyrir flest gildi). Skiptu listanum og lestu í hlutum.';
        SecondValueTxt: Label 'the second value in Argument 1 is missing.', Comment = 'is-IS=seinna gildið í viðfangi 1 vantar.';
        PropertyTxt: Label 'the property to add up in Argument 1 is missing.', Comment = 'is-IS=eigindið sem leggja á saman vantar í viðfang 1.';
        PrecisionTxt: Label 'Round requires a precision greater than zero in Argument 1.', Comment = 'is-IS=Námundun krefst nákvæmni stærri en núll í viðfangi 1.';
        DirectionTxt: Label 'the Round direction in Argument 2 must be =, > or <.', Comment = 'is-IS=stefna námundunar í viðfangi 2 verður að vera =, > eða <.';
        ZeroDivisorTxt: Label 'the divisor is zero.', Comment = 'is-IS=deilirinn er núll.';
        DividePrecisionTxt: Label 'Divide requires a precision greater than zero in Argument 2, for example 0.00001.', Comment = 'is-IS=Deiling krefst nákvæmni stærri en núll í viðfangi 2, til dæmis 0.00001.';
        DivideDirectionTxt: Label 'the Divide direction in Argument 3 must be empty, =, > or <.', Comment = 'is-IS=stefna námundunar við deilingu í viðfangi 3 verður að vera auð, =, > eða <.';
        PagedErr: Label 'Transform steps cannot fetch pages. Use a preceding paged reader.', Comment = 'is-IS=Umbreytingarskref geta ekki sótt síður. Notaðu fyrra síðuskipt lestrarskref.';
        MessageTypeErr: Label 'A Transform step must not have a message type.', Comment = 'is-IS=Umbreytingarskref má ekki hafa skilaboðagerð.';
        NoMappingsErr: Label 'Add at least one field mapping to the Transform step.', Comment = 'is-IS=Bættu að minnsta kosti einni reitavörpun við umbreytingarskrefið.';
        TargetPathErr: Label 'Transform target path %1 is invalid.', Comment = '%1 = target path, is-IS=Markslóð umbreytingar %1 er ógild.';
        SourcePathErr: Label 'Transform source path %1 was not found.', Comment = '%1 = source path, is-IS=Upprunaslóð umbreytingar %1 fannst ekki.';
        ScalarErr: Label 'This transform operation requires a scalar value.', Comment = 'is-IS=Þessi umbreytingaraðgerð krefst staks gildis.';
        EmptySearchErr: Label 'Replace Text requires a nonempty Argument 1.', Comment = 'is-IS=Viðfang 1 má ekki vera autt við textaskipti.';
        ParseJsonErr: Label 'Parse JSON: the source text is not valid JSON.', Comment = 'is-IS=Þátta JSON: upprunatextinn er ekki gilt JSON.';
        ParseJsonScalarErr: Label 'Parse JSON: the source text must hold a JSON object or array.', Comment = 'is-IS=Þátta JSON: upprunatextinn verður að innihalda JSON hlut eða fylki.';
        UnknownOperationErr: Label 'The transform operation is not supported.', Comment = 'is-IS=Umbreytingaraðgerðin er ekki studd.';
        DuplicateTargetErr: Label 'Transform target path %1 overlaps another mapping.', Comment = '%1 = target path, is-IS=Markslóð umbreytingar %1 skarast við aðra vörpun.';
}
