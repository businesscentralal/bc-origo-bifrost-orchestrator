namespace Origo.Bifrost.Orchestrator;

using System.Utilities;

/// <summary>Trims, cuts and matches text for the text operations of a Transform step. The language and region of the session never matter.</summary>
codeunit 10035509 "Transform Text ori"
{
    Access = Internal;

    /// <summary>True for the operations that change, cut or match text.</summary>
    /// <param name="Operation">Operation to classify.</param>
    /// <returns>True for Trim through Regex Is Match, and Regex Extract All.</returns>
    internal procedure IsTextOperation(Operation: Enum "Transform Operation ori"): Boolean
    begin
        exit((Operation in [Operation::Trim, Operation::"Upper Case", Operation::"Lower Case", Operation::Substring]) or IsPatternOperation(Operation));
    end;

    /// <summary>True for the operations with a regular expression in Argument 1.</summary>
    /// <param name="Operation">Operation to classify.</param>
    /// <returns>True for Regex Replace, Regex Extract, Regex Is Match and Regex Extract All.</returns>
    internal procedure IsPatternOperation(Operation: Enum "Transform Operation ori"): Boolean
    begin
        exit(Operation in [Operation::"Regex Replace", Operation::"Regex Extract", Operation::"Regex Is Match", Operation::"Regex Extract All"]);
    end;

    /// <summary>Tells why a required Argument 1 cannot be empty.</summary>
    /// <param name="Operation">Operation of the mapping.</param>
    /// <returns>The reason, or an empty text for an operation without a required argument.</returns>
    internal procedure MissingArgumentReason(Operation: Enum "Transform Operation ori"): Text
    begin
        if Operation = Operation::Substring then
            exit(StartTxt);
        if IsPatternOperation(Operation) then
            exit(MissingPatternTxt);
    end;

    /// <summary>Judges a filled-in Argument 1: the start position or the pattern.</summary>
    /// <param name="Operation">Operation of the mapping. Operations without an argument are always valid.</param>
    /// <param name="Argument">Argument text, not empty.</param>
    /// <param name="Reason">Why the argument is refused.</param>
    /// <returns>True when the argument can be used.</returns>
    internal procedure IsFirstArgumentValid(Operation: Enum "Transform Operation ori"; Argument: Text; var Reason: Text): Boolean
    var
        Regex: Codeunit Regex;
        Start: Integer;
    begin
        Clear(Reason);
        if Operation = Operation::Substring then
            if not TryPosition(Argument, Start) then
                Reason := StartTxt;
        if IsPatternOperation(Operation) then
            CompilePattern(Argument, Regex, Reason);
        exit(Reason = '');
    end;

    /// <summary>Judges a filled-in Argument 2: the length, or the group of the pattern.</summary>
    /// <param name="Operation">Operation of the mapping. Any replacement text is valid.</param>
    /// <param name="Pattern">Argument 1. A group is compared with it only when it is a valid pattern.</param>
    /// <param name="Argument">Argument text, not empty.</param>
    /// <param name="Reason">Why the argument is refused.</param>
    /// <returns>True when the argument can be used.</returns>
    internal procedure IsSecondArgumentValid(Operation: Enum "Transform Operation ori"; Pattern: Text; Argument: Text; var Reason: Text): Boolean
    var
        Regex: Codeunit Regex;
        PatternReason: Text;
        Length: Integer;
    begin
        Clear(Reason);
        case Operation of
            Operation::Substring:
                if not TryPosition(Argument, Length) then
                    Reason := LengthTxt;
            Operation::"Regex Extract":
                if Argument.StartsWith('@') then
                    Reason := GroupFromDataTxt
                else
                    if Pattern <> '' then
                        if CompilePattern(Pattern, Regex, PatternReason) then
                            HasGroup(Regex, Argument, Reason);
            Operation::"Regex Extract All":
                if Argument.StartsWith('@') then
                    Reason := GroupFromDataTxt
                else
                    if Pattern <> '' then
                        if CompilePattern(Pattern, Regex, PatternReason) then
                            HasGroups(Regex, Argument, Reason);
        end;
        exit(Reason = '');
    end;

    /// <summary>Judges Argument 3 of Regex Extract All. Argument 3 of other operations is not judged here.</summary>
    /// <param name="Operation">Operation of the mapping.</param>
    /// <param name="Argument">Argument text, which may be empty.</param>
    /// <param name="Reason">Why the argument is refused.</param>
    /// <returns>True when the argument can be used.</returns>
    internal procedure IsThirdArgumentValid(Operation: Enum "Transform Operation ori"; Argument: Text; var Reason: Text): Boolean
    begin
        Clear(Reason);
        if Operation = Operation::"Regex Extract All" then
            if not (Argument in ['', KeepDuplicatesTok]) then
                Reason := DuplicatesOptionTxt;
        exit(Reason = '');
    end;

    /// <summary>Largest number of values that Regex Extract All returns: the limit of a repeating step.</summary>
    /// <returns>Number of values.</returns>
    internal procedure MaxValues(): Integer
    begin
        exit(10000);
    end;

    /// <summary>Tells that a text gives more values than the limit. The text that was searched is never repeated.</summary>
    /// <returns>The reason.</returns>
    internal procedure TooManyValuesReason(): Text
    begin
        exit(StrSubstNo(TooManyValuesTxt, Format(MaxValues(), 0, 9)));
    end;

    /// <summary>Removes white space at the start and end, as Trim in Copy Table does: also tabs, line breaks and non-breaking spaces.</summary>
    /// <param name="Value">Text to trim.</param>
    /// <returns>The trimmed text.</returns>
    internal procedure Trim(Value: Text): Text
    begin
        exit(Value.Trim());
    end;

    /// <summary>Writes text in upper case. i always becomes I, and a dotless i stays, whatever the region of the session is.</summary>
    /// <param name="Value">Text to change.</param>
    /// <returns>The text in upper case.</returns>
    internal procedure UpperCase(Value: Text): Text
    var
        Builder: TextBuilder;
        DotlessI: Text[1];
        Part: Text;
        IsNext: Boolean;
    begin
        DotlessI[1] := 305;
        foreach Part in Value.Split(DotlessI) do begin
            if IsNext then
                Builder.Append(DotlessI);
            Builder.Append(Part.Replace('i', 'I').ToUpper());
            IsNext := true;
        end;
        exit(Builder.ToText());
    end;

    /// <summary>Writes text in lower case. I always becomes i, and a capital I with a dot stays, whatever the region of the session is.</summary>
    /// <param name="Value">Text to change.</param>
    /// <returns>The text in lower case.</returns>
    internal procedure LowerCase(Value: Text): Text
    var
        Builder: TextBuilder;
        DottedI: Text[1];
        Part: Text;
        IsNext: Boolean;
    begin
        DottedI[1] := 304;
        foreach Part in Value.Split(DottedI) do begin
            if IsNext then
                Builder.Append(DottedI);
            Builder.Append(Part.Replace('I', 'i').ToLower());
            IsNext := true;
        end;
        exit(Builder.ToText());
    end;

    /// <summary>Cuts a part out of a text. A start after the end gives an empty text; a length beyond the end gives the rest.</summary>
    /// <param name="Value">Text to cut.</param>
    /// <param name="StartText">First position, from 1.</param>
    /// <param name="LengthText">Number of characters. Empty means the rest of the text.</param>
    /// <param name="Result">The part.</param>
    /// <param name="Reason">Why the start or the length is refused.</param>
    /// <returns>True when both arguments are valid.</returns>
    internal procedure Substring(Value: Text; StartText: Text; LengthText: Text; var Result: Text; var Reason: Text): Boolean
    var
        Start: Integer;
        Length: Integer;
    begin
        Clear(Result);
        Clear(Reason);
        if not TryPosition(StartText, Start) then begin
            Reason := StartTxt;
            exit(false);
        end;
        if LengthText <> '' then
            if not TryPosition(LengthText, Length) then begin
                Reason := LengthTxt;
                exit(false);
            end;
        if Start > StrLen(Value) then
            exit(true);
        if (LengthText = '') or (Length > StrLen(Value) - Start) then
            Result := CopyStr(Value, Start)
        else
            Result := CopyStr(Value, Start, Length);
        exit(true);
    end;

    /// <summary>Compiles a pattern with the time limit and without the culture of the session.</summary>
    /// <param name="Pattern">.NET regular expression.</param>
    /// <param name="Regex">The compiled pattern.</param>
    /// <param name="Reason">Why the pattern is refused.</param>
    /// <returns>True when the pattern can be used.</returns>
    internal procedure CompilePattern(Pattern: Text; var Regex: Codeunit Regex; var Reason: Text): Boolean
    begin
        Clear(Reason);
        case true of
            Pattern = '':
                Reason := MissingPatternTxt;
            Pattern.StartsWith('@'):
                Reason := PatternFromDataTxt;
            not TryCompile(Pattern, Regex):
                Reason := InvalidPatternTxt;
        end;
        exit(Reason = '');
    end;

    /// <summary>Tells whether a pattern has a group. .NET names a group without a name by its number.</summary>
    /// <param name="Regex">Compiled pattern.</param>
    /// <param name="GroupName">Number or name of the group.</param>
    /// <param name="Reason">Why the group is refused.</param>
    /// <returns>True when the pattern has the group.</returns>
    internal procedure HasGroup(var Regex: Codeunit Regex; GroupName: Text; var Reason: Text): Boolean
    var
        GroupNames: List of [Text];
    begin
        Clear(Reason);
        if GroupName.StartsWith('@') then
            Reason := GroupFromDataTxt
        else begin
            Regex.GetGroupNames(GroupNames);
            if not GroupNames.Contains(GroupName) then
                Reason := StrSubstNo(GroupUnknownTxt, GroupName);
        end;
        exit(Reason = '');
    end;

    /// <summary>Replaces every match.</summary>
    /// <param name="Regex">Compiled pattern.</param>
    /// <param name="Value">Text to search.</param>
    /// <param name="Replacement">Replacement with .NET substitutions such as $1.</param>
    /// <param name="Result">The text after the replacement.</param>
    /// <returns>False when the time limit was reached.</returns>
    [TryFunction]
    internal procedure TryReplace(var Regex: Codeunit Regex; Value: Text; Replacement: Text; var Result: Text)
    begin
        Result := Regex.Replace(Value, Replacement);
    end;

    /// <summary>Tells whether the pattern matches somewhere in the text.</summary>
    /// <param name="Regex">Compiled pattern.</param>
    /// <param name="Value">Text to search.</param>
    /// <param name="Found">True when there is a match.</param>
    /// <returns>False when the time limit was reached.</returns>
    [TryFunction]
    internal procedure TryIsMatch(var Regex: Codeunit Regex; Value: Text; var Found: Boolean)
    begin
        Found := Regex.IsMatch(Value);
    end;

    /// <summary>Reads the first match, or one group of it.</summary>
    /// <param name="Regex">Compiled pattern.</param>
    /// <param name="Value">Text to search.</param>
    /// <param name="GroupName">Group of the pattern; empty means the whole match.</param>
    /// <param name="Found">False without a match, and for a group that took no part in it.</param>
    /// <param name="Result">The matched text, which may be empty.</param>
    /// <returns>False when the time limit was reached.</returns>
    [TryFunction]
    internal procedure TryExtract(var Regex: Codeunit Regex; Value: Text; GroupName: Text; var Found: Boolean; var Result: Text)
    var
        TempMatches: Record Matches temporary;
        TempGroups: Record Groups temporary;
    begin
        Clear(Found);
        Clear(Result);
        Regex.Match(Value, TempMatches);
        if not TempMatches.FindFirst() then
            exit;
        if GroupName = '' then begin
            Found := true;
            Result := TempMatches.ReadValue();
            exit;
        end;
        Regex.Groups(TempMatches, TempGroups);
        TempGroups.SetRange(Success, true);
        if TempGroups.FindSet() then
            repeat
                if TempGroups.Name = GroupName then begin
                    Found := true;
                    Result := TempGroups.ReadValue();
                    exit;
                end;
            until TempGroups.Next() = 0;
    end;

    /// <summary>Reads every match, or the joined groups of every match, in the order of the text. An empty match and an empty value are left out.</summary>
    /// <param name="Regex">Compiled pattern.</param>
    /// <param name="Value">Text to search.</param>
    /// <param name="Groups">Groups of the pattern separated by commas, already judged; empty means the whole match.</param>
    /// <param name="KeepDuplicates">False keeps each value once, where it came first. Values are compared as exact text.</param>
    /// <param name="Result">One object with the property value for each value.</param>
    /// <param name="TooMany">True when there are more values than MaxValues. Result then holds no usable list.</param>
    /// <returns>False when the time limit was reached.</returns>
    [TryFunction]
    internal procedure TryExtractAll(var Regex: Codeunit Regex; Value: Text; Groups: Text; KeepDuplicates: Boolean; var Result: JsonArray; var TooMany: Boolean)
    var
        TempMatches: Record Matches temporary;
        TempGroups: Record Groups temporary;
        Seen: Dictionary of [Text, Boolean];
        GroupNames: List of [Text];
        Item: JsonObject;
        Found: Text;
    begin
        Clear(Result);
        Clear(TooMany);
        if Groups <> '' then
            GroupNames := ResolveGroups(Regex, Groups);
        Regex.Match(Value, TempMatches);
        if not TempMatches.FindSet() then
            exit;
        repeat
            // A group of an empty match, as in a lookahead, can hold text: the match is still left out.
            Found := TempMatches.ReadValue();
            if (Found <> '') and (Groups <> '') then
                Found := JoinGroups(Regex, TempMatches, TempGroups, GroupNames);
            if (Found <> '') and (KeepDuplicates or not Seen.ContainsKey(Found)) then begin
                if Result.Count() >= MaxValues() then begin
                    TooMany := true;
                    exit;
                end;
                if not KeepDuplicates then
                    Seen.Add(Found, true);
                Clear(Item);
                Item.Add('value', Found);
                Result.Add(Item);
            end;
        until TempMatches.Next() = 0;
    end;

    /// <summary>Tells that the time limit was reached. The text that was searched is never repeated.</summary>
    /// <returns>The reason.</returns>
    internal procedure TimeLimitReason(): Text
    begin
        exit(StrSubstNo(TimeLimitTxt, Format(TimeLimit(), 0, 9)));
    end;

    /// <summary>Time that one matching operation may take: the smallest limit that Business Central allows.</summary>
    /// <returns>Milliseconds.</returns>
    internal procedure TimeLimit(): Integer
    begin
        exit(1000);
    end;

    local procedure SplitGroups(Groups: Text) GroupNames: List of [Text]
    var
        Part: Text;
    begin
        foreach Part in Groups.Split(',') do
            GroupNames.Add(Part.Trim());
    end;

    // The number of a named group becomes its name, which is what a match reports. Other parts are kept as written.
    local procedure ResolveGroups(var Regex: Codeunit Regex; Groups: Text) GroupNames: List of [Text]
    var
        KnownNames: List of [Text];
        Part: Text;
        Name: Text;
        Number: Integer;
    begin
        Regex.GetGroupNames(KnownNames);
        foreach Part in SplitGroups(Groups) do begin
            Name := '';
            if not KnownNames.Contains(Part) then
                if Evaluate(Number, Part, 9) then
                    if Format(Number, 0, 9) = Part then
                        Name := Regex.GroupNameFromNumber(Number);
            if Name = '' then
                Name := Part;
            GroupNames.Add(Name);
        end;
    end;

    // Every part must name a group; a group may be named more than once.
    local procedure HasGroups(var Regex: Codeunit Regex; Groups: Text; var Reason: Text): Boolean
    var
        GroupName: Text;
    begin
        Clear(Reason);
        foreach GroupName in ResolveGroups(Regex, Groups) do begin
            if GroupName = '' then begin
                Reason := EmptyGroupTxt;
                exit(false);
            end;
            if not HasGroup(Regex, GroupName, Reason) then
                exit(false);
        end;
        exit(true);
    end;

    // A group that took no part in the match counts as empty text.
    local procedure JoinGroups(var Regex: Codeunit Regex; var TempMatches: Record Matches; var TempGroups: Record Groups; GroupNames: List of [Text]): Text
    var
        Values: Dictionary of [Text, Text];
        Builder: TextBuilder;
        GroupName: Text;
    begin
        TempGroups.Reset();
        TempGroups.DeleteAll();
        Regex.Groups(TempMatches, TempGroups);
        TempGroups.SetRange(Success, true);
        if TempGroups.FindSet() then
            repeat
                Values.Set(TempGroups.Name, TempGroups.ReadValue());
            until TempGroups.Next() = 0;
        foreach GroupName in GroupNames do
            if Values.ContainsKey(GroupName) then
                Builder.Append(Values.Get(GroupName));
        exit(Builder.ToText());
    end;

    [TryFunction]
    local procedure TryCompile(Pattern: Text; var Regex: Codeunit Regex)
    var
        TempRegexOptions: Record "Regex Options" temporary;
    begin
        TempRegexOptions.CultureInvariant := true;
        TempRegexOptions.MatchTimeoutInMs := TimeLimit();
        Regex.Regex(Pattern, TempRegexOptions);
    end;

    // Digits only: no sign, decimals, spaces or separators.
    local procedure TryPosition(Argument: Text; var Position: Integer): Boolean
    begin
        Clear(Position);
        if (Argument = '') or (DelChr(Argument, '=', '0123456789') <> '') then
            exit(false);
        if not Evaluate(Position, Argument, 9) then
            exit(false);
        exit(Position >= 1);
    end;

    var
        StartTxt: Label 'Substring needs the start position in Argument 1, a whole number of 1 or more.', Comment = 'is-IS=Hlutstrengur þarf upphafsstöðu í viðfangi 1, heila tölu sem er 1 eða hærri.';
        LengthTxt: Label 'the length in Argument 2 of Substring must be empty or a whole number of 1 or more.', Comment = 'is-IS=lengdin í viðfangi 2 við hlutstreng verður að vera auð eða heil tala sem er 1 eða hærri.';
        MissingPatternTxt: Label 'the pattern in Argument 1 is missing.', Comment = 'is-IS=mynstrið í viðfangi 1 vantar.';
        PatternFromDataTxt: Label 'the pattern in Argument 1 cannot start with @, because a pattern cannot come from data. Write [@] for a pattern that starts with the character @.', Comment = 'is-IS=mynstrið í viðfangi 1 má ekki byrja á @, því mynstur getur ekki komið úr gögnum. Skrifaðu [@] fyrir mynstur sem byrjar á stafnum @.';
        InvalidPatternTxt: Label 'the pattern in Argument 1 is not a valid regular expression.', Comment = 'is-IS=mynstrið í viðfangi 1 er ekki gild regluleg segð.';
        GroupFromDataTxt: Label 'the group in Argument 2 cannot start with @, because a group cannot come from data. Write its number or name.', Comment = 'is-IS=hópurinn í viðfangi 2 má ekki byrja á @, því hópur getur ekki komið úr gögnum. Skrifaðu númer hans eða heiti.';
        GroupUnknownTxt: Label 'the pattern has no group %1.', Comment = '%1 = group number or name, is-IS=mynstrið hefur engan hóp %1.';
        KeepDuplicatesTok: Label 'KeepDuplicates', Locked = true;
        EmptyGroupTxt: Label 'Argument 2 has an empty group. Write the numbers or names of the groups with one comma between them.', Comment = 'is-IS=viðfang 2 hefur tóman hóp. Skrifaðu númer eða heiti hópanna með einni kommu á milli þeirra.';
        DuplicatesOptionTxt: Label 'Argument 3 of Regex Extract All must be empty or KeepDuplicates.', Comment = 'is-IS=viðfang 3 við Sækja allt með reglulegri segð verður að vera autt eða KeepDuplicates.';
        TooManyValuesTxt: Label 'the pattern gives more than %1 values, the limit of one list. Use a pattern that matches less.', Comment = '%1 = number of values, is-IS=mynstrið gefur fleiri en %1 gildi, sem er hámark eins lista. Notaðu mynstur sem passar við minna.';
        TimeLimitTxt: Label 'the matching was stopped at the time limit of %1 milliseconds. Use a simpler pattern.', Comment = '%1 = number of milliseconds, is-IS=samanburðurinn var stöðvaður við tímamörkin, %1 millisekúndur. Notaðu einfaldara mynstur.';
}
