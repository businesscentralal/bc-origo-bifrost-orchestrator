namespace Origo.Bifrost.Orchestrator;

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
        ClearLastError();
        if not TryMap(Step, Input, Output) then begin
            ErrorText := GetLastErrorText();
            exit(false);
        end;
        Output.WriteTo(ResponseText);
        exit(true);
    end;

    [TryFunction]
    local procedure TryMap(Step: Record "Playbook Step ori"; Input: JsonObject; var Output: JsonObject)
    var
        Mapping: Record "Playbook Transform ori";
        Token: JsonToken;
    begin
        if Step."Message Type".AsInteger() <> 0 then
            Error(ErrorInfo.Create(MessageTypeErr));
        if Step.Paged then
            Error(ErrorInfo.Create(PagedErr));
        Mapping.SetRange("Playbook Code", Step."Playbook Code");
        Mapping.SetRange("Step No.", Step."Step No.");
        Mapping.SetLoadFields("Target Path", "Source Path", Operation, "Argument 1", "Argument 2");
        Mapping.ReadIsolation := IsolationLevel::ReadCommitted;
        if not Mapping.FindSet() then
            Error(ErrorInfo.Create(NoMappingsErr));
        repeat
            if not IsTargetPathValid(Mapping."Target Path") then
                Error(ErrorInfo.Create(StrSubstNo(TargetPathErr, Mapping."Target Path")));
            Clear(Token);
            if IsCalculation(Mapping.Operation) then
                Token := Calculate(Step, Mapping, Input, Output)
            else
                if IsXmlOperation(Mapping.Operation) then
                    Token := ConvertXml(Step, Mapping, Input, Output)
                else begin
                    if Mapping.Operation <> Mapping.Operation::Constant then
                        if not ResolveReference(Input, Output, Mapping."Source Path", Token) then
                            Error(ErrorInfo.Create(StrSubstNo(SourcePathErr, Mapping."Source Path")));
                    Token := ApplyOperation(Mapping.Operation, Token, Mapping."Argument 1", Mapping."Argument 2");
                end;
            SetOutputPath(Output, Mapping."Target Path", Token);
        until Mapping.Next() = 0;
    end;

    /// <summary>True for the operations that calculate, fall back, join or format; they report step, target, row and source.</summary>
    /// <param name="Operation">Operation to classify.</param>
    /// <returns>True for Add through Format Date.</returns>
    internal procedure IsCalculation(Operation: Enum "Transform Operation ori"): Boolean
    begin
        exit(Operation in [Operation::Add, Operation::Subtract, Operation::Multiply, Operation::Round, Operation::Sum, Operation::Count, Operation::Default, Operation::"Join Lists", Operation::"Format Number", Operation::"Format Date"]);
    end;

    /// <summary>True for the operations that read or write XML text.</summary>
    /// <param name="Operation">Operation to classify.</param>
    /// <returns>True for Parse XML and Write XML.</returns>
    internal procedure IsXmlOperation(Operation: Enum "Transform Operation ori"): Boolean
    begin
        exit(Operation in [Operation::"Parse XML", Operation::"Write XML"]);
    end;

    /// <summary>Tells whether the second value of Add, Subtract or Multiply is written as a number.</summary>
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
        WorkspacePath: Text;
        IterValue: Text;
    begin
        if Path.StartsWith(RowPrefixTok) then
            exit(JsonHelper.ResolveJsonPath(Output, CopyStr(Path, StrLen(RowPrefixTok) + 1), Token));
        if not Path.StartsWith('@') then
            exit(JsonHelper.ResolveJsonPath(Input, Path, Token));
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
                    if Mapping."Argument 1" = '' then
                        Fail(Step, Mapping, Mapping."Source Path", SecondValueTxt);
                    if IsNumberLiteral(Mapping."Argument 1") then begin
                        if not TryParseNumber(Mapping."Argument 1", Right) then
                            Fail(Step, Mapping, Mapping."Argument 1", NotNumberTxt);
                    end else
                        Right := ReadOperand(Step, Mapping, Input, Output, Mapping."Argument 1");
                    if not TryCalculate(Mapping.Operation, Left, Right, '', Result) then
                        Fail(Step, Mapping, Mapping."Source Path", OverflowTxt);
                    CheckArithmeticPrecision(Step, Mapping, Mapping.Operation, Left, Right, Result, Mapping."Source Path");
                    SetNumber(Step, Mapping, Result, Value);
                end;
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
            Mapping.Operation::"Format Number", Mapping.Operation::"Format Date":
                Value.SetValue(FormatText(Step, Mapping, Input, Output));
        end;
        exit(Value.AsToken());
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
        IntegerText: Text;
        Point: Integer;
        Places: Integer;
    begin
        Places := DecimalPlaces(Left);
        if Operation = Operation::Multiply then
            Places += DecimalPlaces(Right)
        else
            if DecimalPlaces(Right) > Places then
                Places := DecimalPlaces(Right);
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
        RowPrefixTok: Label '@_row.', Locked = true;
        ElementPathTok: Label '%1[%2].%3', Locked = true;
        CalculationErr: Label 'Transform step %1, target %2, row %3, source %4: %5', Comment = '%1 = step number, %2 = target path, %3 = row (iteration index from 0), %4 = source path, %5 = reason, is-IS=Umbreytingarskref %1, markslóð %2, röð %3, uppruni %4: %5';
        MissingTxt: Label 'the value is missing.', Comment = 'is-IS=gildið vantar.';
        NullTxt: Label 'the value is null.', Comment = 'is-IS=gildið er null.';
        NotNumberTxt: Label 'the value is not a number in invariant format that a Decimal holds exactly.', Comment = 'is-IS=gildið er ekki tala á óháðu sniði sem Decimal geymir nákvæmlega.';
        NotTextTxt: Label 'the value is not text.', Comment = 'is-IS=gildið er ekki texti.';
        NotListTxt: Label 'the value is not a list.', Comment = 'is-IS=gildið er ekki listi.';
        NotObjectTxt: Label 'the list element is not an object.', Comment = 'is-IS=stak listans er ekki hlutur.';
        OverflowTxt: Label 'the result is too large for a Decimal (overflow).', Comment = 'is-IS=niðurstaðan er of stór fyrir Decimal (yfirflæði).';
        PrecisionLostTxt: Label 'the result has more digits than a JSON number can carry. Round the operands first.', Comment = 'is-IS=niðurstaðan hefur fleiri tölustafi en JSON tala ber. Námundaðu fyrst gildin sem reiknað er með.';
        SecondValueTxt: Label 'the second value in Argument 1 is missing.', Comment = 'is-IS=seinna gildið í viðfangi 1 vantar.';
        PropertyTxt: Label 'the property to add up in Argument 1 is missing.', Comment = 'is-IS=eigindið sem leggja á saman vantar í viðfang 1.';
        PrecisionTxt: Label 'Round requires a precision greater than zero in Argument 1.', Comment = 'is-IS=Námundun krefst nákvæmni stærri en núll í viðfangi 1.';
        DirectionTxt: Label 'the Round direction in Argument 2 must be =, > or <.', Comment = 'is-IS=stefna námundunar í viðfangi 2 verður að vera =, > eða <.';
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
