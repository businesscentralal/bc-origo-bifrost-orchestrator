namespace Origo.Bifrost.Orchestrator;

/// <summary>Parses text into typed values for the Parse transform (#352). No procedure returns, raises or stores the input value.</summary>
codeunit 10035493 "Copy Parse ori"
{
    Access = Internal;

    var
        IsoDateTok: Label 'yyyy-MM-dd', Locked = true;
        DotDateTok: Label 'd.M.yyyy', Locked = true;
        SlashDateTok: Label 'dd/MM/yyyy', Locked = true;
        DefaultTrueTok: Label '1,true,yes,já', Locked = true;
        DefaultFalseTok: Label '0,false,no,nei', Locked = true;
        UnsupportedTargetLbl: Label 'Parse writes Integer, BigInteger, Decimal, Date, Time, DateTime, Boolean, Guid and Duration fields only.', Comment = 'is-IS=Þátta skrifar aðeins í Integer, BigInteger, Decimal, Date, Time, DateTime, Boolean, Guid og Duration reiti.';
        UnsupportedTargetNextLbl: Label 'Choose a destination field of one of those types, or use Copy for text.', Comment = 'is-IS=Veldu viðtökureit af einni af þessum gerðum eða notaðu Copy fyrir texta.';
        NeedsPatternLbl: Label 'Date Pattern, Decimal Separator, Thousand Separator, True Values and False Values apply only when Parse Format = Pattern.', Comment = 'is-IS=Dagsetningarmynstur, tugabrotsskil, þúsundaskil og gildalistar eiga aðeins við þegar Parse Format = Pattern.';
        NeedsPatternNextLbl: Label 'Clear those settings or set Parse Format = Pattern.', Comment = 'is-IS=Hreinsaðu þessar stillingar eða stilltu Parse Format = Pattern.';
        DatePatternLbl: Label 'Date Pattern must be exactly yyyy-MM-dd, d.M.yyyy or dd/MM/yyyy for a Date destination.', Comment = 'is-IS=Date Pattern verður að vera nákvæmlega yyyy-MM-dd, d.M.yyyy eða dd/MM/yyyy fyrir Date viðtökureit.';
        DatePatternNextLbl: Label 'Set Date Pattern to one of the three supported patterns.', Comment = 'is-IS=Stilltu Date Pattern á eitt af mynstrunum þremur.';
        NotApplicableLbl: Label 'A setting does not apply to this destination type: Date Pattern is for Date, the separators for Decimal, Integer and BigInteger, the token lists for Boolean. Time, DateTime, Guid and Duration use the invariant syntax.', Comment = 'is-IS=Stilling á ekki við um þessa reitagerð: Date Pattern á við um Date, skilin um Decimal, Integer og BigInteger, táknalistar um Boolean. Time, DateTime, Guid og Duration nota óháða sniðið.';
        NotApplicableNextLbl: Label 'Clear the setting that does not apply.', Comment = 'is-IS=Hreinsaðu stillinguna sem á ekki við.';
        SeparatorLbl: Label 'A separator must be one character that is not a digit, sign or space, and the Thousand Separator must differ from the Decimal Separator.', Comment = 'is-IS=Skil verða að vera einn stafur sem er ekki tölustafur, formerki eða bil og þúsundaskil verða að vera önnur en tugabrotsskil.';
        SeparatorNextLbl: Label 'Correct Decimal Separator and Thousand Separator.', Comment = 'is-IS=Leiðréttu tugabrotsskil og þúsundaskil.';
        TokensLbl: Label 'True Values and False Values must be comma lists without empty tokens, and no token may appear in both lists.', Comment = 'is-IS=Gildi fyrir satt og ósatt verða að vera kommulistar án auðra tákna og ekkert tákn má vera á báðum listum.';
        TokensNextLbl: Label 'Correct the token lists, or clear them to use the defaults.', Comment = 'is-IS=Leiðréttu táknalistana eða hreinsaðu þá til að nota sjálfgefin gildi.';

    /// <summary>Checks the Parse settings against the destination type. Returns false with a reason and a next step; never reads a row value.</summary>
    procedure CheckConfiguration(Rule: Record "Copy Field Rule ori"; TargetType: FieldType; var Reason: Text; var NextStep: Text): Boolean
    var
        Decimal: Text;
        Thousand: Text;
    begin
        if not (TargetType in [FieldType::Integer, FieldType::BigInteger, FieldType::Decimal, FieldType::Date, FieldType::Time,
            FieldType::DateTime, FieldType::Boolean, FieldType::Guid, FieldType::Duration])
        then
            exit(Fail(Reason, NextStep, UnsupportedTargetLbl, UnsupportedTargetNextLbl));
        Decimal := Rule."Decimal Separator";
        Thousand := Rule."Thousand Separator";
        if Rule."Parse Format" = Rule."Parse Format"::Invariant then begin
            if (Rule."Date Pattern" <> '') or (Thousand <> '') or ((Decimal <> '') and (Decimal <> '.')) or
                (Rule."True Values" <> '') or (Rule."False Values" <> '')
            then
                exit(Fail(Reason, NextStep, NeedsPatternLbl, NeedsPatternNextLbl));
            exit(true);
        end;
        case TargetType of
            FieldType::Date:
                begin
                    if not IsDatePattern(Rule."Date Pattern") then
                        exit(Fail(Reason, NextStep, DatePatternLbl, DatePatternNextLbl));
                    if (Thousand <> '') or ((Decimal <> '') and (Decimal <> '.')) or (Rule."True Values" <> '') or (Rule."False Values" <> '') then
                        exit(Fail(Reason, NextStep, NotApplicableLbl, NotApplicableNextLbl));
                end;
            FieldType::Integer, FieldType::BigInteger, FieldType::Decimal:
                begin
                    if (Rule."Date Pattern" <> '') or (Rule."True Values" <> '') or (Rule."False Values" <> '') then
                        exit(Fail(Reason, NextStep, NotApplicableLbl, NotApplicableNextLbl));
                    if not SeparatorsValid(Decimal, Thousand) then
                        exit(Fail(Reason, NextStep, SeparatorLbl, SeparatorNextLbl));
                end;
            FieldType::Boolean:
                begin
                    if (Rule."Date Pattern" <> '') or (Thousand <> '') or ((Decimal <> '') and (Decimal <> '.')) then
                        exit(Fail(Reason, NextStep, NotApplicableLbl, NotApplicableNextLbl));
                    if not TokensValid(Rule) then
                        exit(Fail(Reason, NextStep, TokensLbl, TokensNextLbl));
                end;
            else
                if (Rule."Date Pattern" <> '') or (Thousand <> '') or ((Decimal <> '') and (Decimal <> '.')) or
                    (Rule."True Values" <> '') or (Rule."False Values" <> '')
                then
                    exit(Fail(Reason, NextStep, NotApplicableLbl, NotApplicableNextLbl));
        end;
        exit(true);
    end;

    /// <summary>Parses a non-empty text into the target field. False when the text does not parse; the target is then unchanged.</summary>
    procedure TryParse(Rule: Record "Copy Field Rule ori"; Value: Text; var Target: FieldRef): Boolean
    begin
        if Rule."Parse Format" = Rule."Parse Format"::Invariant then
            exit(ParseInvariant(Value, Target));
        case Target.Type of
            FieldType::Date:
                exit(ParseDate(Rule."Date Pattern", Value, Target));
            FieldType::Integer, FieldType::BigInteger, FieldType::Decimal:
                exit(ParseNumber(Rule, Value, Target));
            FieldType::Boolean:
                exit(ParseBoolean(Rule, Value, Target));
            else
                exit(ParseInvariant(Value, Target));
        end;
    end;

    local procedure Fail(var Reason: Text; var NextStep: Text; ReasonText: Text; NextText: Text): Boolean
    begin
        Reason := ReasonText;
        NextStep := NextText;
        exit(false);
    end;

    local procedure IsDatePattern(Pattern: Text): Boolean
    begin
        exit((Pattern = IsoDateTok) or (Pattern = DotDateTok) or (Pattern = SlashDateTok));
    end;

    local procedure SeparatorsValid(Decimal: Text; Thousand: Text): Boolean
    begin
        if Decimal = '' then
            Decimal := '.';
        if not SeparatorChar(Decimal) then
            exit(false);
        if Thousand = '' then
            exit(true);
        exit(SeparatorChar(Thousand) and (Thousand <> Decimal));
    end;

    local procedure SeparatorChar(Value: Text): Boolean
    begin
        exit((StrLen(Value) = 1) and (StrPos('0123456789+- ', Value) = 0));
    end;

    local procedure TokensValid(Rule: Record "Copy Field Rule ori"): Boolean
    var
        TrueTokens: List of [Text];
        FalseTokens: List of [Text];
        Token: Text;
    begin
        if not LoadTokens(Rule."True Values", DefaultTrueTok, TrueTokens) or not LoadTokens(Rule."False Values", DefaultFalseTok, FalseTokens) then
            exit(false);
        foreach Token in TrueTokens do
            if FalseTokens.Contains(Token) then
                exit(false);
        exit(true);
    end;

    local procedure LoadTokens(Configured: Text; Default: Text; var Tokens: List of [Text]): Boolean
    var
        Parts: List of [Text];
        Part: Text;
    begin
        if Configured = '' then
            Configured := Default;
        Parts := Configured.Split(',');
        foreach Part in Parts do begin
            Part := LowerCase(Part.Trim());
            if Part = '' then
                exit(false);
            Tokens.Add(Part);
        end;
        exit(true);
    end;

    local procedure ParseInvariant(Value: Text; var Target: FieldRef): Boolean
    var
        IntegerValue: Integer;
        BigValue: BigInteger;
        DecimalValue: Decimal;
        DateValue: Date;
        TimeValue: Time;
        DateTimeValue: DateTime;
        BooleanValue: Boolean;
        GuidValue: Guid;
        DurationValue: Duration;
    begin
        case Target.Type of
            FieldType::Integer:
                begin
                    if not Evaluate(IntegerValue, Value, 9) then
                        exit(false);
                    Target.Value := IntegerValue;
                end;
            FieldType::BigInteger:
                begin
                    if not Evaluate(BigValue, Value, 9) then
                        exit(false);
                    Target.Value := BigValue;
                end;
            FieldType::Decimal:
                begin
                    if not Evaluate(DecimalValue, Value, 9) then
                        exit(false);
                    Target.Value := DecimalValue;
                end;
            FieldType::Date:
                begin
                    if not Evaluate(DateValue, Value, 9) then
                        exit(false);
                    Target.Value := DateValue;
                end;
            FieldType::Time:
                begin
                    if not Evaluate(TimeValue, Value, 9) then
                        exit(false);
                    Target.Value := TimeValue;
                end;
            FieldType::DateTime:
                begin
                    if not Evaluate(DateTimeValue, Value, 9) then
                        exit(false);
                    Target.Value := DateTimeValue;
                end;
            FieldType::Boolean:
                begin
                    if not Evaluate(BooleanValue, Value, 9) then
                        exit(false);
                    Target.Value := BooleanValue;
                end;
            FieldType::Guid:
                begin
                    if not Evaluate(GuidValue, Value) then
                        exit(false);
                    Target.Value := GuidValue;
                end;
            FieldType::Duration:
                begin
                    if not Evaluate(DurationValue, Value, 9) then
                        exit(false);
                    Target.Value := DurationValue;
                end;
            else
                exit(false);
        end;
        exit(true);
    end;

    local procedure ParseDate(Pattern: Text; Value: Text; var Target: FieldRef): Boolean
    var
        Parts: List of [Text];
        Separator: Text;
        DayText: Text;
        MonthText: Text;
        YearText: Text;
        DayMax: Integer;
        Day: Integer;
        Month: Integer;
        Year: Integer;
    begin
        Separator := DateSeparator(Pattern);
        if Separator = '' then
            exit(false);
        Parts := Value.Split(Separator);
        if Parts.Count() <> 3 then
            exit(false);
        if Pattern = IsoDateTok then begin
            YearText := Parts.Get(1);
            MonthText := Parts.Get(2);
            DayText := Parts.Get(3);
        end else begin
            DayText := Parts.Get(1);
            MonthText := Parts.Get(2);
            YearText := Parts.Get(3);
        end;
        if not DigitsOfWidth(YearText, 4, 4) then
            exit(false);
        if Pattern = DotDateTok then begin
            if not DigitsOfWidth(DayText, 1, 2) or not DigitsOfWidth(MonthText, 1, 2) then
                exit(false);
        end else
            if not DigitsOfWidth(DayText, 2, 2) or not DigitsOfWidth(MonthText, 2, 2) then
                exit(false);
        Evaluate(Day, DayText, 9);
        Evaluate(Month, MonthText, 9);
        Evaluate(Year, YearText, 9);
        if (Year < 1753) or (Month < 1) or (Month > 12) or (Day < 1) then
            exit(false);
        case Month of
            4, 6, 9, 11:
                DayMax := 30;
            2:
                if ((Year mod 4 = 0) and (Year mod 100 <> 0)) or (Year mod 400 = 0) then
                    DayMax := 29
                else
                    DayMax := 28;
            else
                DayMax := 31;
        end;
        if Day > DayMax then
            exit(false);
        Target.Value := DMY2Date(Day, Month, Year);
        exit(true);
    end;

    local procedure DateSeparator(Pattern: Text): Text
    begin
        if Pattern = IsoDateTok then
            exit('-');
        if Pattern = DotDateTok then
            exit('.');
        if Pattern = SlashDateTok then
            exit('/');
        exit('');
    end;

    local procedure ParseNumber(Rule: Record "Copy Field Rule ori"; Value: Text; var Target: FieldRef): Boolean
    var
        Parts: List of [Text];
        Body: Text;
        Canonical: Text;
        IntPart: Text;
        Fraction: Text;
        Digits: Text;
        DecimalSeparator: Text;
        IntegerValue: Integer;
        BigValue: BigInteger;
        DecimalValue: Decimal;
        Negative: Boolean;
    begin
        DecimalSeparator := Rule."Decimal Separator";
        if DecimalSeparator = '' then
            DecimalSeparator := '.';
        Body := Value;
        if Body.StartsWith('-') or Body.StartsWith('+') then begin
            Negative := Body.StartsWith('-');
            Body := Body.Substring(2);
        end;
        if Body = '' then
            exit(false);
        IntPart := Body;
        if Target.Type = FieldType::Decimal then begin
            Parts := Body.Split(DecimalSeparator);
            if Parts.Count() > 2 then
                exit(false);
            IntPart := Parts.Get(1);
            if Parts.Count() = 2 then begin
                Fraction := Parts.Get(2);
                if not DigitsOfWidth(Fraction, 1, StrLen(Fraction)) then
                    exit(false);
            end;
        end;
        if not GroupedDigits(IntPart, Rule."Thousand Separator", Digits) then
            exit(false);
        Canonical := Digits;
        if Negative then
            Canonical := '-' + Canonical;
        if Fraction <> '' then
            Canonical += '.' + Fraction;
        case Target.Type of
            FieldType::Integer:
                begin
                    if not Evaluate(IntegerValue, Canonical, 9) then
                        exit(false);
                    Target.Value := IntegerValue;
                end;
            FieldType::BigInteger:
                begin
                    if not Evaluate(BigValue, Canonical, 9) then
                        exit(false);
                    Target.Value := BigValue;
                end;
            else begin
                if not Evaluate(DecimalValue, Canonical, 9) then
                    exit(false);
                Target.Value := DecimalValue;
            end;
        end;
        exit(true);
    end;

    local procedure GroupedDigits(IntPart: Text; Thousand: Text; var Digits: Text): Boolean
    var
        Groups: List of [Text];
        Group: Text;
        Index: Integer;
    begin
        Digits := '';
        if Thousand = '' then begin
            Digits := IntPart;
            exit(DigitsOfWidth(IntPart, 1, StrLen(IntPart)));
        end;
        Groups := IntPart.Split(Thousand);
        if Groups.Count() = 1 then begin
            Digits := IntPart;
            exit(DigitsOfWidth(IntPart, 1, StrLen(IntPart)));
        end;
        for Index := 1 to Groups.Count() do begin
            Group := Groups.Get(Index);
            if Index = 1 then begin
                if not DigitsOfWidth(Group, 1, 3) then
                    exit(false);
            end else
                if not DigitsOfWidth(Group, 3, 3) then
                    exit(false);
            Digits += Group;
        end;
        exit(true);
    end;

    local procedure ParseBoolean(Rule: Record "Copy Field Rule ori"; Value: Text; var Target: FieldRef): Boolean
    var
        TrueTokens: List of [Text];
        FalseTokens: List of [Text];
        Token: Text;
    begin
        if not LoadTokens(Rule."True Values", DefaultTrueTok, TrueTokens) or not LoadTokens(Rule."False Values", DefaultFalseTok, FalseTokens) then
            exit(false);
        Token := LowerCase(Value);
        if TrueTokens.Contains(Token) then begin
            Target.Value := true;
            exit(true);
        end;
        if FalseTokens.Contains(Token) then begin
            Target.Value := false;
            exit(true);
        end;
        exit(false);
    end;

    local procedure DigitsOfWidth(Value: Text; MinWidth: Integer; MaxWidth: Integer): Boolean
    begin
        if (StrLen(Value) < MinWidth) or (StrLen(Value) > MaxWidth) or (Value = '') then
            exit(false);
        exit(DelChr(Value, '=', '0123456789') = '');
    end;
}
