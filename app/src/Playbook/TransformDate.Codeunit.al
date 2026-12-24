namespace Origo.Bifrost.Orchestrator;

/// <summary>Reads and calculates dates for the Calculate Date and Days Between operations. The language of the session never matters.</summary>
codeunit 10035508 "Transform Date ori"
{
    Access = Internal;

    /// <summary>Tells whether text has the shape YYYY-MM-DD, also when no such day exists.</summary>
    /// <param name="Value">Text to judge.</param>
    /// <returns>True for four, two and two digits with hyphens between.</returns>
    internal procedure IsDateShape(Value: Text): Boolean
    begin
        if StrLen(Value) <> 10 then
            exit(false);
        exit((ConvertStr(Value, '0123456789', '9999999999') = '9999-99-99'));
    end;

    /// <summary>Reads a date written as YYYY-MM-DD.</summary>
    /// <param name="Value">Text to read. A date with a time is refused, because its day depends on the time zone.</param>
    /// <param name="Result">The date.</param>
    /// <param name="Reason">Why the text is refused.</param>
    /// <returns>True when the date exists and Business Central can store it.</returns>
    internal procedure ReadDate(Value: Text; var Result: Date; var Reason: Text): Boolean
    begin
        Clear(Result);
        Clear(Reason);
        case true of
            Value = '':
                Reason := EmptyDateTxt;
            IsDateShape(CopyStr(Value, 1, 10)) and (CopyStr(Value, 11, 1) in ['T', 't', ' ']):
                Reason := DateWithTimeTxt;
            not IsDateShape(Value):
                Reason := DateShapeTxt;
            Value = BlankDateTok:
                Reason := BlankDateTxt;
            not Evaluate(Result, Value, 9):
                Reason := NoSuchDateTxt;
            not IsInRange(Result):
                Reason := DateRangeTxt;
        end;
        exit(Reason = '');
    end;

    /// <summary>Judges a date formula. Only the language independent letters D, WD, W, M, Q, Y and C are accepted.</summary>
    /// <param name="FormulaText">Formula such as -7D or CM+10D, with or without angle brackets.</param>
    /// <param name="Reason">Why the formula is refused.</param>
    /// <returns>True when Business Central can calculate with the formula.</returns>
    internal procedure IsFormulaValid(FormulaText: Text; var Reason: Text): Boolean
    var
        Formula: DateFormula;
    begin
        Clear(Reason);
        if not ReadFormula(FormulaText, Formula) then
            Reason := StrSubstNo(FormulaTxt, FormulaText);
        exit(Reason = '');
    end;

    /// <summary>Moves a date by a date formula.</summary>
    /// <param name="SourceDate">Date to start from.</param>
    /// <param name="FormulaText">Formula that IsFormulaValid accepts.</param>
    /// <param name="Result">The calculated date.</param>
    /// <param name="Reason">Why there is no result.</param>
    /// <returns>True when the result is a date that Business Central can store.</returns>
    internal procedure Calculate(SourceDate: Date; FormulaText: Text; var Result: Date; var Reason: Text): Boolean
    var
        Formula: DateFormula;
    begin
        Clear(Result);
        Clear(Reason);
        if not ReadFormula(FormulaText, Formula) then
            Reason := StrSubstNo(FormulaTxt, FormulaText)
        else
            if not TryCalcDate(Formula, SourceDate, Result) then
                Reason := ResultRangeTxt
            else
                if not IsInRange(Result) then
                    Reason := ResultRangeTxt;
        exit(Reason = '');
    end;

    /// <summary>The reason to give when Calculate Date has no formula.</summary>
    /// <returns>Text in the language of the session.</returns>
    internal procedure MissingFormulaReason(): Text
    begin
        exit(MissingFormulaTxt);
    end;

    /// <summary>The reason to give when Days Between has no second date.</summary>
    /// <returns>Text in the language of the session.</returns>
    internal procedure MissingSecondDateReason(): Text
    begin
        exit(MissingSecondDateTxt);
    end;

    // The grammar is checked here first, and Business Central gets the formula in angle brackets: outside them it would
    // read the letters of the session language.
    local procedure ReadFormula(FormulaText: Text; var Formula: DateFormula): Boolean
    var
        Position: Integer;
    begin
        if FormulaText.StartsWith('<') and FormulaText.EndsWith('>') then
            FormulaText := CopyStr(FormulaText, 2, StrLen(FormulaText) - 2);
        if FormulaText = '' then
            exit(false);
        Position := 1;
        if FormulaText[Position] in ['+', '-'] then
            Position += 1;
        if not ReadTerm(FormulaText, Position) then
            exit(false);
        while Position <= StrLen(FormulaText) do begin
            if not (FormulaText[Position] in ['+', '-']) then
                exit(false);
            Position += 1;
            if not ReadTerm(FormulaText, Position) then
                exit(false);
        end;
        exit(Evaluate(Formula, '<' + FormulaText + '>'));
    end;

    // One term: C and a unit, a number and a unit, or a unit and a number.
    local procedure ReadTerm(FormulaText: Text; var Position: Integer): Boolean
    begin
        if CopyStr(FormulaText, Position, 1) = 'C' then begin
            Position += 1;
            exit(ReadUnit(FormulaText, Position));
        end;
        if ReadDigits(FormulaText, Position) then
            exit(ReadUnit(FormulaText, Position));
        if not ReadUnit(FormulaText, Position) then
            exit(false);
        exit(ReadDigits(FormulaText, Position));
    end;

    local procedure ReadUnit(FormulaText: Text; var Position: Integer): Boolean
    begin
        if CopyStr(FormulaText, Position, 2) = 'WD' then begin
            Position += 2;
            exit(true);
        end;
        if not (CopyStr(FormulaText, Position, 1) in ['D', 'W', 'M', 'Q', 'Y']) then
            exit(false);
        Position += 1;
        exit(true);
    end;

    local procedure ReadDigits(FormulaText: Text; var Position: Integer): Boolean
    var
        Start: Integer;
    begin
        Start := Position;
        while CopyStr(FormulaText, Position, 1) in ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9'] do
            Position += 1;
        exit(Position > Start);
    end;

    [TryFunction]
    local procedure TryCalcDate(Formula: DateFormula; SourceDate: Date; var Result: Date)
    begin
        Result := CalcDate(Formula, SourceDate);
    end;

    local procedure IsInRange(Value: Date): Boolean
    begin
        exit((Value >= DMY2Date(1, 1, 1753)) and (Value <= DMY2Date(31, 12, 9999)));
    end;

    var
        BlankDateTok: Label '0001-01-01', Locked = true;
        EmptyDateTxt: Label 'the date is empty.', Comment = 'is-IS=dagsetningin er auð.';
        BlankDateTxt: Label 'the date is blank in Business Central (0001-01-01).', Comment = 'is-IS=dagsetningin er auð í Business Central (0001-01-01).';
        DateWithTimeTxt: Label 'the value has a time, and its day depends on the time zone. Send a date as YYYY-MM-DD, for example @_sys.today or @_sys.workDate.', Comment = 'is-IS=gildið er með tíma og dagurinn fer eftir tímabelti. Sendu dagsetningu sem YYYY-MM-DD, til dæmis @_sys.today eða @_sys.workDate.';
        DateShapeTxt: Label 'the value is not a date in the form YYYY-MM-DD.', Comment = 'is-IS=gildið er ekki dagsetning á forminu YYYY-MM-DD.';
        NoSuchDateTxt: Label 'there is no such date.', Comment = 'is-IS=þessi dagsetning er ekki til.';
        DateRangeTxt: Label 'the date is outside the range of Business Central, 1753-01-01 to 9999-12-31.', Comment = 'is-IS=dagsetningin er utan þess sviðs sem Business Central styður, 1753-01-01 til 9999-12-31.';
        ResultRangeTxt: Label 'the calculated date is outside the range of Business Central, 1753-01-01 to 9999-12-31.', Comment = 'is-IS=reiknaða dagsetningin er utan þess sviðs sem Business Central styður, 1753-01-01 til 9999-12-31.';
        FormulaTxt: Label '"%1" is not a language independent date formula. Use the capital letters D, WD, W, M, Q, Y and C without spaces, for example -7D or CM+10D.', Comment = '%1 = date formula, is-IS="%1" er ekki dagsetningarregla óháð tungumáli. Notaðu hástafina D, WD, W, M, Q, Y og C án bila, til dæmis -7D eða CM+10D.';
        MissingFormulaTxt: Label 'the date formula in Argument 1 is missing, for example -7D.', Comment = 'is-IS=dagsetningarregluna í viðfangi 1 vantar, til dæmis -7D.';
        MissingSecondDateTxt: Label 'the second date in Argument 1 is missing.', Comment = 'is-IS=seinni dagsetninguna í viðfangi 1 vantar.';
}
