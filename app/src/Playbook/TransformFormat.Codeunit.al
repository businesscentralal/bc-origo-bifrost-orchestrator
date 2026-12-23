namespace Origo.Bifrost.Orchestrator;

using System.Globalization;
using System.Reflection;

/// <summary>
/// Checks and applies the .NET format and culture of the Transform operations Format Number and Format Date (#445).
/// The run, Verify and the page use the same checks. The culture always comes from the caller, never from the user or the session.
/// </summary>
codeunit 10035501 "Transform Format ori"
{
    Access = Internal;

    /// <summary>True for the operations that write text with a .NET format and a culture.</summary>
    /// <param name="Operation">Operation to classify.</param>
    /// <returns>True for Format Number and Format Date.</returns>
    internal procedure IsFormatOperation(Operation: Enum "Transform Operation ori"): Boolean
    begin
        exit(Operation in [Operation::"Format Number", Operation::"Format Date"]);
    end;

    /// <summary>Checks the format of a mapping. .NET accepts most wrong formats and writes wrong text, so the grammar is checked here.</summary>
    /// <param name="Operation">Format Number or Format Date.</param>
    /// <param name="FormatText">The .NET format string.</param>
    /// <param name="Reason">Receives why the format is refused.</param>
    /// <returns>True when the format may be used.</returns>
    internal procedure IsFormatValid(Operation: Enum "Transform Operation ori"; FormatText: Text; var Reason: Text): Boolean
    var
        Tokens: Text;
    begin
        Clear(Reason);
        case true of
            FormatText = '':
                Reason := FormatEmptyTxt;
            FormatText.StartsWith('@'):
                Reason := FormatReferenceTxt;
            FormatText.Contains('<'):
                if Operation = Operation::"Format Date" then
                    Reason := StrSubstNo(BusinessCentralFormatTxt, FormatText, DateExampleTok)
                else
                    Reason := StrSubstNo(BusinessCentralFormatTxt, FormatText, NumberExampleTok);
            FormatText.Contains('{') or FormatText.Contains('}'):
                Reason := FormatBraceTxt;
            Operation = Operation::"Format Date":
                if StrLen(FormatText) = 1 then
                    Reason := DateSingleLetterTxt
                else
                    if not ReadTokens(FormatText, DateCharactersTok, true, Tokens) then
                        Reason := StrSubstNo(DateFormatTxt, FormatText)
                    else
                        if DelChr(Tokens, '=', DateLettersTok) = Tokens then
                            Reason := StrSubstNo(DateFormatTxt, FormatText);
            CopyStr(FormatText, 1, 1) in ['N', 'n', 'F', 'f']:
                if not IsStandardNumberFormat(FormatText) then
                    Reason := StrSubstNo(StandardNumberTxt, FormatText);
            else
                if not ReadTokens(FormatText, NumberCharactersTok, false, Tokens) then
                    Reason := StrSubstNo(NumberFormatTxt, FormatText, ThousandsExampleTok)
                else
                    if DelChr(Tokens, '=', '0#') = Tokens then
                        Reason := StrSubstNo(NumberFormatTxt, FormatText, ThousandsExampleTok);
        end;
        exit(Reason = '');
    end;

    /// <summary>Tells whether a valid date format writes a part of the time.</summary>
    /// <param name="FormatText">A date format that passed IsFormatValid.</param>
    /// <returns>True when an unquoted H, h, m, s, f or t is used.</returns>
    internal procedure HasTimeTokens(FormatText: Text): Boolean
    var
        Tokens: Text;
    begin
        if not ReadTokens(FormatText, DateCharactersTok, true, Tokens) then
            exit(false);
        exit(DelChr(Tokens, '=', TimeLettersTok) <> Tokens);
    end;

    /// <summary>Checks a culture name written on the mapping line.</summary>
    /// <param name="Locale">A .NET culture name; a language code is refused with the culture name to write.</param>
    /// <param name="Culture">Receives the culture name as Business Central knows it.</param>
    /// <param name="Reason">Receives why the locale is refused.</param>
    /// <returns>True when Business Central knows the culture.</returns>
    internal procedure FindCulture(Locale: Text; var Culture: Text; var Reason: Text): Boolean
    var
        CodeCulture: Text;
    begin
        Clear(Reason);
        if FindCultureByName(Locale, Culture) then
            exit(true);
        if FindCultureByLanguageCode(Locale, CodeCulture) then
            Reason := StrSubstNo(LocaleIsCodeTxt, Locale, CodeCulture)
        else
            Reason := StrSubstNo(LocaleUnknownTxt, Locale);
        exit(false);
    end;

    /// <summary>Checks the value behind a locale reference: a Business Central language code or a .NET culture name.</summary>
    /// <param name="Locale">For example ISL or is-IS.</param>
    /// <param name="Culture">Receives the culture name as Business Central knows it.</param>
    /// <param name="Reason">Receives why the locale is refused.</param>
    /// <returns>True when Business Central knows the language or culture.</returns>
    internal procedure FindReferencedCulture(Locale: Text; var Culture: Text; var Reason: Text): Boolean
    begin
        Clear(Reason);
        if Locale.Trim() = '' then begin
            Reason := EmptyValueTxt;
            exit(false);
        end;
        if FindCultureByLanguageCode(Locale, Culture) then
            exit(true);
        if FindCultureByName(Locale, Culture) then
            exit(true);
        Reason := StrSubstNo(LocaleUnknownTxt, Locale);
        exit(false);
    end;

    /// <summary>Writes a number as text.</summary>
    /// <param name="Number">The number.</param>
    /// <param name="FormatText">A format that passed IsFormatValid.</param>
    /// <param name="Culture">Culture name, or empty for neutral text.</param>
    /// <param name="Result">Receives the text.</param>
    /// <param name="Reason">Receives why the format is refused.</param>
    /// <returns>True when .NET accepted the format.</returns>
    internal procedure FormatNumber(Number: Decimal; FormatText: Text; Culture: Text; var Result: Text; var Reason: Text): Boolean
    begin
        Clear(Reason);
        if TryFormatNumber(Number, FormatText, NotEmptyCulture(Culture), Result) then
            exit(true);
        Reason := StrSubstNo(NumberFormatTxt, FormatText, ThousandsExampleTok);
        exit(false);
    end;

    /// <summary>Writes a date, or a date with time in UTC, as text.</summary>
    /// <param name="SourceText">yyyy-MM-dd, or a date with time in XML format. Without Z or an offset the time is read as UTC.</param>
    /// <param name="FormatText">A format that passed IsFormatValid.</param>
    /// <param name="Culture">Culture name, or empty for neutral text.</param>
    /// <param name="Result">Receives the text.</param>
    /// <param name="Reason">Receives why the value or format is refused.</param>
    /// <returns>True when the text was written.</returns>
    internal procedure FormatDate(SourceText: Text; FormatText: Text; Culture: Text; var Result: Text; var Reason: Text): Boolean
    var
        DateValue: Date;
        DateTimeValue: DateTime;
        Formatted: Boolean;
    begin
        Clear(Reason);
        if SourceText = '' then
            Reason := EmptyValueTxt
        else
            if IsShape(SourceText, DateShapeTok) then begin
                if not Evaluate(DateValue, SourceText, 9) then
                    Reason := NotDateTxt
                else
                    if DateValue = 0D then
                        Reason := EmptyDateTxt
                    else
                        if HasTimeTokens(FormatText) then
                            Reason := TimeWithoutSourceTxt
                        else
                            Formatted := TryFormatDate(DateValue, FormatText, Culture, Result);
            end else
                if not ReadUtc(SourceText, DateTimeValue) then
                    Reason := NotDateTxt
                else
                    if DateTimeValue = 0DT then
                        Reason := EmptyDateTxt
                    else
                        Formatted := TryFormatUtc(DateTimeValue, FormatText, NotEmptyCulture(Culture), Result);
        if Formatted then
            exit(true);
        if Reason = '' then
            Reason := StrSubstNo(DateFormatTxt, FormatText);
        exit(false);
    end;

    /// <summary>Formats a fixed test value for Verify; never reads company data.</summary>
    /// <param name="Operation">Format Number or Format Date.</param>
    /// <param name="FormatText">A format that passed IsFormatValid.</param>
    /// <param name="Culture">Culture name, or empty for neutral text.</param>
    /// <param name="Result">Receives the sample.</param>
    /// <param name="Reason">Receives why .NET refused the format.</param>
    /// <returns>True when the sample was written.</returns>
    internal procedure Sample(Operation: Enum "Transform Operation ori"; FormatText: Text; Culture: Text; var Result: Text; var Reason: Text): Boolean
    begin
        if Operation = Operation::"Format Number" then
            exit(FormatNumber(1234567.891, FormatText, Culture, Result, Reason));
        if HasTimeTokens(FormatText) then
            exit(FormatDate(SampleDateTimeTok, FormatText, Culture, Result, Reason));
        exit(FormatDate(SampleDateTok, FormatText, Culture, Result, Reason));
    end;

    local procedure IsStandardNumberFormat(FormatText: Text): Boolean
    begin
        exit((StrLen(FormatText) in [2, 3]) and (DelChr(CopyStr(FormatText, 2), '=', '0123456789') = ''));
    end;

    // Collects what .NET reads as format characters. Quoted and escaped text is literal; everything else must be allowed.
    // Inside quotes a backslash escapes in a date format, but is an ordinary character in a number format.
    local procedure ReadTokens(FormatText: Text; Allowed: Text; EscapeInQuotes: Boolean; var Tokens: Text): Boolean
    var
        Character: Text;
        Quote: Text;
        Position: Integer;
    begin
        Clear(Tokens);
        Position := 1;
        while Position <= StrLen(FormatText) do begin
            Character := CopyStr(FormatText, Position, 1);
            case true of
                (Character = '\') and ((Quote = '') or EscapeInQuotes):
                    begin
                        Position += 1;
                        if Position > StrLen(FormatText) then
                            exit(false);
                    end;
                Quote <> '':
                    if Character = Quote then
                        Quote := '';
                Character in ['"', '''']:
                    Quote := Character;
                else begin
                    if not Allowed.Contains(Character) then
                        exit(false);
                    Tokens += Character;
                end;
            end;
            Position += 1;
        end;
        exit(Quote = '');
    end;

    // 0 in the shape stands for one digit; every other character stands for itself.
    local procedure IsShape(Value: Text; Shape: Text): Boolean
    var
        Position: Integer;
    begin
        if StrLen(Value) <> StrLen(Shape) then
            exit(false);
        for Position := 1 to StrLen(Shape) do
            if Shape[Position] = '0' then begin
                if not (Value[Position] in ['0' .. '9']) then
                    exit(false);
            end else
                if Value[Position] <> Shape[Position] then
                    exit(false);
        exit(true);
    end;

    local procedure ReadUtc(SourceText: Text; var Value: DateTime): Boolean
    var
        Rest: Text;
        Fraction: Text;
    begin
        Clear(Value);
        if not IsShape(CopyStr(SourceText, 1, StrLen(DateTimeShapeTok)), DateTimeShapeTok) then
            exit(false);
        Rest := CopyStr(SourceText, StrLen(DateTimeShapeTok) + 1);
        if Rest.StartsWith('.') then begin
            Fraction := CopyStr(Rest, 2);
            while (Fraction <> '') and (CopyStr(Fraction, 1, 1) in ['0' .. '9']) do
                Fraction := CopyStr(Fraction, 2);
            if StrLen(Rest) - StrLen(Fraction) = 1 then
                exit(false);
            Rest := Fraction;
        end;
        case true of
            Rest = '':
                SourceText += 'Z';
            Rest = 'Z', IsShape(Rest, '+00:00'), IsShape(Rest, '-00:00'):
                ;
            else
                exit(false);
        end;
        exit(Evaluate(Value, SourceText, 9));
    end;

    local procedure FindCultureByLanguageCode(LanguageCode: Text; var Culture: Text): Boolean
    var
        Language: Codeunit Language;
        LanguageId: Integer;
    begin
        // GetLanguageId takes Code[10]; a longer value cannot be a language code.
        if StrLen(LanguageCode) > 10 then
            exit(false);
        LanguageId := Language.GetLanguageId(CopyStr(LanguageCode, 1, 10));
        if LanguageId = 0 then
            exit(false);
        exit(FindCultureById(LanguageId, Culture));
    end;

    local procedure FindCultureByName(CultureName: Text; var Culture: Text): Boolean
    var
        LanguageId: Integer;
    begin
        if CultureName = '' then
            exit(false);
        if not TryGetLanguageId(CultureName, LanguageId) then
            exit(false);
        exit(FindCultureById(LanguageId, Culture));
    end;

    // .NET accepts unknown but well-formed names, so only a culture that Business Central lists is used.
    local procedure FindCultureById(LanguageId: Integer; var Culture: Text): Boolean
    var
        WindowsLanguage: Record "Windows Language";
    begin
        if not WindowsLanguage.Get(LanguageId) then
            exit(false);
        Culture := WindowsLanguage."Language Tag";
        exit(Culture <> '');
    end;

    [TryFunction]
    local procedure TryGetLanguageId(CultureName: Text; var LanguageId: Integer)
    var
        Language: Codeunit Language;
    begin
        LanguageId := Language.GetLanguageIdFromCultureName(CultureName);
    end;

    // FormatDecimal and FormatUtcDateTime use the culture of the session when they get an empty one.
    local procedure NotEmptyCulture(Culture: Text): Text
    begin
        if Culture = '' then
            exit(NeutralCultureTok);
        exit(Culture);
    end;

    [TryFunction]
    local procedure TryFormatNumber(Number: Decimal; FormatText: Text; Culture: Text; var Result: Text)
    var
        TypeHelper: Codeunit "Type Helper";
    begin
        Result := TypeHelper.FormatDecimal(Number, FormatText, Culture);
    end;

    [TryFunction]
    local procedure TryFormatDate(DateValue: Date; FormatText: Text; Culture: Text; var Result: Text)
    var
        TypeHelper: Codeunit "Type Helper";
    begin
        Result := TypeHelper.FormatDate(DateValue, FormatText, Culture);
    end;

    // Not FormatDateTime: it converts to the local time of the server first.
    [TryFunction]
    local procedure TryFormatUtc(DateTimeValue: DateTime; FormatText: Text; Culture: Text; var Result: Text)
    var
        TypeHelper: Codeunit "Type Helper";
    begin
        Result := TypeHelper.FormatUtcDateTime(DateTimeValue, FormatText, Culture);
    end;

    var
        // Type Helper cannot be given the invariant culture by name. For the accepted formats en-US writes the same text.
        NeutralCultureTok: Label 'en-US', Locked = true;
        NumberCharactersTok: Label '0#.,%;+- ', Locked = true;
        DateCharactersTok: Label 'yMdHhmsft./-:, ', Locked = true;
        DateLettersTok: Label 'yMdHhmsft', Locked = true;
        TimeLettersTok: Label 'Hhmsft', Locked = true;
        DateShapeTok: Label '0000-00-00', Locked = true;
        DateTimeShapeTok: Label '0000-00-00T00:00:00', Locked = true;
        SampleDateTok: Label '2026-02-28', Locked = true;
        SampleDateTimeTok: Label '2026-02-28T13:05:09Z', Locked = true;
        NumberExampleTok: Label '0.00', Locked = true;
        ThousandsExampleTok: Label '#,##0.00', Locked = true;
        DateExampleTok: Label 'dd.MM.yyyy', Locked = true;
        FormatEmptyTxt: Label 'the .NET format in Argument 1 is missing.', Comment = 'is-IS=.NET-sniðið í viðfangi 1 vantar.';
        FormatReferenceTxt: Label 'the format in Argument 1 must be a constant .NET format string, not an @ reference.', Comment = 'is-IS=sniðið í viðfangi 1 verður að vera fastur .NET-sniðstrengur, ekki @-tilvísun.';
        BusinessCentralFormatTxt: Label '%1 is a Business Central format. Write a .NET format string instead, for example %2.', Comment = '%1 = the format, %2 = a .NET format, is-IS=%1 er Business Central-snið. Skrifaðu .NET-sniðstreng í staðinn, til dæmis %2.';
        FormatBraceTxt: Label 'the format must not hold { or }.', Comment = 'is-IS=sniðið má ekki innihalda { eða }.';
        DateSingleLetterTxt: Label 'a .NET date format needs at least two characters, for example dd or MM.', Comment = 'is-IS=.NET-dagsetningarsnið þarf að minnsta kosti tvo stafi, til dæmis dd eða MM.';
        DateFormatTxt: Label '%1 is not a supported .NET date format, for example dd.MM.yyyy or yyyy-MM-dd HH:mm. Put other text in quotes.', Comment = '%1 = the format, is-IS=%1 er ekki stutt .NET-dagsetningarsnið, til dæmis dd.MM.yyyy eða yyyy-MM-dd HH:mm. Settu annan texta í gæsalappir.';
        StandardNumberTxt: Label '%1 is not a supported .NET number format. Write N or F with the number of decimals, for example N2 or F0.', Comment = '%1 = the format, is-IS=%1 er ekki stutt .NET-talnasnið. Skrifaðu N eða F með fjölda aukastafa, til dæmis N2 eða F0.';
        NumberFormatTxt: Label '%1 is not a supported .NET number format, for example 0.00 or %2. Put other text in quotes.', Comment = '%1 = the format, %2 = a .NET format, is-IS=%1 er ekki stutt .NET-talnasnið, til dæmis 0.00 eða %2. Settu annan texta í gæsalappir.';
        LocaleIsCodeTxt: Label 'the locale %1 is a Business Central language code. Write the .NET culture name %2 instead.', Comment = '%1 = language code, %2 = culture name, is-IS=%1 er tungumálakóði í Business Central. Skrifaðu .NET-menningarheitið %2 í staðinn.';
        LocaleUnknownTxt: Label 'the locale %1 is not a .NET culture name that Business Central knows, for example is-IS.', Comment = '%1 = locale, is-IS=%1 er ekki .NET-menningarheiti sem Business Central þekkir, til dæmis is-IS.';
        EmptyValueTxt: Label 'the value is empty.', Comment = 'is-IS=gildið er autt.';
        EmptyDateTxt: Label 'the value is an empty date.', Comment = 'is-IS=gildið er auð dagsetning.';
        NotDateTxt: Label 'the value is not a date such as 2026-02-28 or a date with time such as 2026-02-28T13:05:09Z.', Comment = 'is-IS=gildið er ekki dagsetning á borð við 2026-02-28 eða dagsetning með tíma á borð við 2026-02-28T13:05:09Z.';
        TimeWithoutSourceTxt: Label 'the format writes the time, but the value is a date without time.', Comment = 'is-IS=sniðið skrifar tíma, en gildið er dagsetning án tíma.';
}
