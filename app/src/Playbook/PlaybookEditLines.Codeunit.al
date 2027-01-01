namespace Origo.Bifrost.Orchestrator;

/// <summary>
/// The editable list of a confirmation step (#560): copies the list when the run stops, checks and applies changes to the
/// copy, and hands the current list to later steps. The page and Orchestrator.Playbook.UpdateRun use the same rules.
/// Everything here works on the saved state; the caller locks the run and writes the state.
/// </summary>
codeunit 10035131 "Playbook Edit Lines ori"
{
    Access = Internal;

    var
        VersionToken: JsonToken;
        VersionGiven: Boolean;
        ListRefused: Boolean;
        RefusedParameter: Text;
        ExpectedText: Text;
        NextStepText: Text;
        EditableTok: Label 'editable', Locked = true;
        DataTok: Label 'data', Locked = true;
        VersionTok: Label 'version', Locked = true;
        LineKeyTok: Label 'lineKey', Locked = true;
        PropertiesTok: Label 'properties', Locked = true;
        LinesTok: Label 'lines', Locked = true;
        OriginalTok: Label 'original', Locked = true;
        HistoryTok: Label 'history', Locked = true;
        LineTok: Label 'line', Locked = true;
        PropertyTok: Label 'property', Locked = true;
        CellTok: Label '%1/%2', Locked = true, Comment = '%1 = position of the line, %2 = property name.';
        SharedChangeTok: Label '%1 %2 (%3)', Locked = true, Comment = '%1 = line key property, %2 = its value, %3 = property names.';
        PathInvalidErr: Label 'Editable List of step %1 is %2. Use one workspace path that starts with @, for example @50.result.', Comment = '%1 = step number, %2 = path, is-IS=Breytanlegur listi í skrefi %1 er %2. Notaðu eina vinnusvæðisslóð sem byrjar á @, til dæmis @50.result.';
        KeyInvalidErr: Label 'Line Key of step %1 is "%2". Use the name of one property of a line, without dots.', Comment = '%1 = step number, %2 = property name, is-IS=Lykill línu í skrefi %1 er „%2“. Notaðu heiti einnar eigindar línu, án punkta.';
        PropertiesEmptyErr: Label 'Editable Properties of step %1 is empty or has an empty name. Write the names of the properties that may change, separated by commas.', Comment = '%1 = step number, is-IS=Breytanlegar eigindir í skrefi %1 eru auðar eða með autt heiti. Skrifaðu heiti þeirra eiginda sem má breyta, aðskilin með kommum.';
        PropertyInvalidErr: Label 'Editable Properties of step %1 has the name %2. Use names of properties of a line, without dots.', Comment = '%1 = step number, %2 = property name, is-IS=Breytanlegar eigindir í skrefi %1 eru með heitið %2. Notaðu heiti eiginda línu, án punkta.';
        PropertyTwiceErr: Label 'Editable Properties of step %1 names %2 more than once.', Comment = '%1 = step number, %2 = property name, is-IS=Breytanlegar eigindir í skrefi %1 nefna %2 oftar en einu sinni.';
        PropertyIsKeyErr: Label 'Editable Properties of step %1 names %2, which is the Line Key. The line key cannot be changed.', Comment = '%1 = step number, %2 = property name, is-IS=Breytanlegar eigindir í skrefi %1 nefna %2 sem er lykill línu. Ekki er hægt að breyta lykli línu.';
        SecretNameErr: Label 'Step %1 uses the property %2 in its editable list. A property with such a name is masked, so nobody could see what they change or confirm.', Comment = '%1 = step number, %2 = property name, is-IS=Skref %1 notar eigindina %2 í breytanlega listanum. Eigind með slíku heiti er hulin og því gæti enginn séð hverju er breytt eða hvað er staðfest.';
        ListMissingErr: Label 'Step %1 cannot find the editable list %2 in the workspace.', Comment = '%1 = step number, %2 = path, is-IS=Skref %1 finnur ekki breytanlega listann %2 í vinnusvæðinu.';
        NotListErr: Label 'The editable list %2 of step %1 is not a list of objects.', Comment = '%1 = step number, %2 = path, is-IS=Breytanlegi listinn %2 í skrefi %1 er ekki listi af hlutum.';
        TooManyErr: Label 'The editable list %2 of step %1 has %3 lines. The largest number is %4.', Comment = '%1 = step number, %2 = path, %3 = number of lines, %4 = largest number, is-IS=Breytanlegi listinn %2 í skrefi %1 er með %3 línur. Hámarkið er %4.';
        NotObjectErr: Label 'Line %2 of the editable list of step %1 is not an object.', Comment = '%1 = step number, %2 = position of the line, is-IS=Lína %2 í breytanlega listanum í skrefi %1 er ekki hlutur.';
        KeyMissingErr: Label 'Line %2 of the editable list of step %1 needs %3 as a text of 1 to 250 characters or a whole number.', Comment = '%1 = step number, %2 = position of the line, %3 = line key property, is-IS=Lína %2 í breytanlega listanum í skrefi %1 þarf %3 sem texta með 1 til 250 stöfum eða heiltölu.';
        KeyTwiceErr: Label 'Lines %2 and %3 of the editable list of step %1 have the same %4.', Comment = '%1 = step number, %2 and %3 = positions of the lines, %4 = line key property, is-IS=Línur %2 og %3 í breytanlega listanum í skrefi %1 eru með sama %4.';
        NestedErr: Label 'Line %2 of the editable list of step %1 has an object or a list in %3. Only a text, a number or true/false can be changed.', Comment = '%1 = step number, %2 = position of the line, %3 = property name, is-IS=Lína %2 í breytanlega listanum í skrefi %1 er með hlut eða lista í %3. Aðeins er hægt að breyta texta, tölu eða true/false.';
        NoListErr: Label 'This confirmation step has no editable list.', Comment = 'is-IS=Þetta staðfestingarskref er ekki með breytanlegan lista.';
        VersionNeededErr: Label 'version is needed because this confirmation step has an editable list. The run is still waiting.', Comment = 'is-IS=version vantar því þetta staðfestingarskref er með breytanlegan lista. Keyrslan bíður enn.';
        VersionShapeErr: Label 'version must be a whole number. The run is still waiting.', Comment = 'is-IS=version verður að vera heiltala. Keyrslan bíður enn.';
        VersionOldErr: Label 'The lines are at version %1, not version %2. Read the run again before you continue. The run is still waiting.', Comment = '%1 = current version, %2 = version that was sent, is-IS=Línurnar eru í útgáfu %1 en ekki útgáfu %2. Lestu keyrsluna aftur áður en þú heldur áfram. Keyrslan bíður enn.';
        NoLinesErr: Label 'lines must be a list with at least one changed line.', Comment = 'is-IS=lines verður að vera listi með að minnsta kosti einni breyttri línu.';
        EntryShapeErr: Label 'Entry %1 in lines is not an object.', Comment = '%1 = position in the request, is-IS=Færsla %1 í lines er ekki hlutur.';
        EntryKeyErr: Label 'Entry %1 in lines needs %2 as a text or a whole number.', Comment = '%1 = position in the request, %2 = line key property, is-IS=Færsla %1 í lines þarf %2 sem texta eða heiltölu.';
        UnknownLineErr: Label 'There is no line with %1 %2. Lines cannot be added.', Comment = '%1 = line key property, %2 = its value, is-IS=Engin lína er með %1 %2. Ekki er hægt að bæta við línum.';
        LineTwiceErr: Label 'The line with %1 %2 is in the request more than once.', Comment = '%1 = line key property, %2 = its value, is-IS=Línan með %1 %2 er oftar en einu sinni í beiðninni.';
        NothingInLineErr: Label 'The line with %1 %2 names no property to change.', Comment = '%1 = line key property, %2 = its value, is-IS=Línan með %1 %2 nefnir enga eigind til að breyta.';
        NotEditableErr: Label 'The property %3 in the line with %1 %2 may not be changed.', Comment = '%1 = line key property, %2 = its value, %3 = property name, is-IS=Ekki má breyta eigindinni %3 í línunni með %1 %2.';
        ValueErr: Label 'The value of %3 in the line with %1 %2 is refused: %4', Comment = '%1 = line key property, %2 = its value, %3 = property name, %4 = the reason, is-IS=Gildi %3 í línunni með %1 %2 er hafnað: %4';
        NullTxt: Label 'null is not a value. Leave the property out to keep it as it is.', Comment = 'is-IS=null er ekki gildi. Slepptu eigindinni til að halda henni óbreyttri.';
        NestedTxt: Label 'an object or a list cannot be used.', Comment = 'is-IS=ekki er hægt að nota hlut eða lista.';
        LongTxt: Label 'a text can have at most 2,048 characters.', Comment = 'is-IS=texti má mest vera 2.048 stafir.';
        MaskTxt: Label '%1 stands for a hidden value and cannot be written back.', Comment = '%1 = the mask, is-IS=%1 stendur fyrir hulið gildi og ekki er hægt að skrifa það til baka.';
        NeedTextTxt: Label 'it must be a text.', Comment = 'is-IS=það verður að vera texti.';
        NeedNumberTxt: Label 'it must be a number.', Comment = 'is-IS=það verður að vera tala.';
        NeedBooleanTxt: Label 'it must be true or false.', Comment = 'is-IS=það verður að vera true eða false.';
        ReadNextTxt: Label 'Read editable with Orchestrator.Playbook.GetRun, then send the call again with its version.', Comment = 'is-IS=Lestu editable með Orchestrator.Playbook.GetRun og sendu síðan kallið aftur með útgáfunni þaðan.';
        CorrectNextTxt: Label 'Nothing was changed. Correct the entry and send the whole call again.', Comment = 'is-IS=Engu var breytt. Leiðréttu færsluna og sendu allt kallið aftur.';
        NoVersionNextTxt: Label 'Send the call again without version.', Comment = 'is-IS=Sendu kallið aftur án version.';
        NoListNextTxt: Label 'Answer the run with Orchestrator.Playbook.Resume. The author names an Editable List on the confirmation step to allow changes.', Comment = 'is-IS=Svaraðu keyrslunni með Orchestrator.Playbook.Resume. Höfundur tilgreinir breytanlegan lista í staðfestingarskrefinu til að leyfa breytingar.';

    // ---- The step ----

    /// <summary>The largest number of lines in an editable list.</summary>
    internal procedure MaxLines(): Integer
    begin
        exit(1000);
    end;

    /// <summary>Why the Editable List path cannot be used; empty when it can.</summary>
    internal procedure GetPathError(Step: Record "Playbook Step ori"): Text
    var
        Question: Codeunit "Playbook Question ori";
    begin
        if Question.IsValidPath(Step."Editable List") then
            exit('');
        exit(StrSubstNo(PathInvalidErr, Step."Step No.", Step."Editable List"));
    end;

    /// <summary>Why the Line Key cannot be used; empty when it can.</summary>
    internal procedure GetKeyError(Step: Record "Playbook Step ori"): Text
    begin
        if not IsValidName(Step."Line Key".Trim()) then
            exit(StrSubstNo(KeyInvalidErr, Step."Step No.", Step."Line Key"));
        exit(GetSecretNameError(Step, Step."Line Key".Trim()));
    end;

    /// <summary>Reads the names in Editable Properties and says why they cannot be used; empty when they can.</summary>
    /// <param name="Step">The confirmation step.</param>
    /// <param name="Properties">Receives the names in the order of the setting.</param>
    internal procedure GetPropertiesError(Step: Record "Playbook Step ori"; var Properties: List of [Text]): Text
    var
        Name: Text;
        SecretError: Text;
    begin
        Clear(Properties);
        foreach Name in Step."Editable Properties".Split(',') do begin
            Name := Name.Trim();
            if Name = '' then
                exit(StrSubstNo(PropertiesEmptyErr, Step."Step No."));
            if not IsValidName(Name) then
                exit(StrSubstNo(PropertyInvalidErr, Step."Step No.", Name));
            if Name = Step."Line Key".Trim() then
                exit(StrSubstNo(PropertyIsKeyErr, Step."Step No.", Name));
            if Properties.Contains(Name) then
                exit(StrSubstNo(PropertyTwiceErr, Step."Step No.", Name));
            SecretError := GetSecretNameError(Step, Name);
            if SecretError <> '' then
                exit(SecretError);
            Properties.Add(Name);
        end;
        exit('');
    end;

    local procedure GetSecretNameError(Step: Record "Playbook Step ori"; Name: Text): Text
    var
        LogMgt: Codeunit "Playbook Log Mgt ori";
    begin
        if LogMgt.IsSecretLikeKey(Name) then
            exit(StrSubstNo(SecretNameErr, Step."Step No.", Name));
        exit('');
    end;

    local procedure IsValidName(Name: Text): Boolean
    begin
        exit((Name <> '') and not Name.Contains('.') and not Name.StartsWith('@'));
    end;

    /// <summary>
    /// Copies the editable list into the saved state when the step names one. Raises an error, before the run waits, when
    /// the settings or the list cannot be used. No error repeats a value of the list.
    /// </summary>
    /// <param name="Step">The confirmation step.</param>
    /// <param name="Version">The version of the copy.</param>
    /// <param name="State">The state that is saved with the run.</param>
    internal procedure AddList(Step: Record "Playbook Step ori"; Version: Integer; var State: JsonObject)
    var
        Editable: JsonObject;
        PropertyArray: JsonArray;
        Lines: JsonArray;
        History: JsonArray;
        Properties: List of [Text];
        Name: Text;
    begin
        RaiseWhenSet(GetPathError(Step));
        RaiseWhenSet(GetKeyError(Step));
        RaiseWhenSet(GetPropertiesError(Step, Properties));
        ReadList(Step, Properties, Lines);
        foreach Name in Properties do
            PropertyArray.Add(Name);
        Editable.Add(VersionTok, Version);
        Editable.Add(LineKeyTok, Step."Line Key".Trim());
        Editable.Add(PropertiesTok, PropertyArray);
        Editable.Add(OriginalTok, Lines.Clone().AsArray());
        Editable.Add(LinesTok, Lines.Clone().AsArray());
        Editable.Add(HistoryTok, History);
        State.Add(EditableTok, Editable);
    end;

    local procedure RaiseWhenSet(ErrorText: Text)
    begin
        if ErrorText <> '' then
            Error(ErrorText);
    end;

    local procedure ReadList(Step: Record "Playbook Step ori"; Properties: List of [Text]; var Lines: JsonArray)
    var
        Workspace: Codeunit "Playbook Workspace ori";
        Seen: Dictionary of [Text, Integer];
        ListToken: JsonToken;
        Line: JsonToken;
        Value: JsonToken;
        KeyName: Text;
        KeyText: Text;
        Name: Text;
        LineNo: Integer;
    begin
        KeyName := Step."Line Key".Trim();
        if not Workspace.GetToken(CopyStr(Step."Editable List", 2), ListToken) then
            Error(ListMissingErr, Step."Step No.", Step."Editable List");
        if not ListToken.IsArray() then
            Error(NotListErr, Step."Step No.", Step."Editable List");
        Lines := ListToken.AsArray();
        if Lines.Count() > MaxLines() then
            Error(TooManyErr, Step."Step No.", Step."Editable List", Lines.Count(), MaxLines());
        foreach Line in Lines do begin
            LineNo += 1;
            if not Line.IsObject() then
                Error(NotObjectErr, Step."Step No.", LineNo);
            if not ReadKey(Line.AsObject(), KeyName, KeyText) then
                Error(KeyMissingErr, Step."Step No.", LineNo, KeyName);
            if Seen.ContainsKey(KeyText) then
                Error(KeyTwiceErr, Step."Step No.", Seen.Get(KeyText), LineNo, KeyName);
            Seen.Add(KeyText, LineNo);
            foreach Name in Properties do
                if Line.AsObject().Get(Name, Value) then
                    if not Value.IsValue() then
                        Error(NestedErr, Step."Step No.", LineNo, Name);
        end;
    end;

    /// <summary>The line key as text: a text of 1 to 250 characters, or a whole number. 10 and "10" are the same key.</summary>
    local procedure ReadKey(Line: JsonObject; KeyName: Text; var KeyText: Text): Boolean
    var
        Token: JsonToken;
        Number: BigInteger;
    begin
        KeyText := '';
        if not Line.Get(KeyName, Token) then
            exit(false);
        case GetKind(Token) of
            'text':
                KeyText := Token.AsValue().AsText();
            'number':
                begin
                    Token.WriteTo(KeyText);
                    if not Evaluate(Number, KeyText, 9) then
                        exit(false);
                    if Format(Number, 0, 9) <> KeyText then
                        exit(false);
                end;
        end;
        exit(StrLen(KeyText) in [1 .. 250]);
    end;

    // ---- The version ----

    /// <summary>The version the caller has seen, as it was sent. null counts as left out.</summary>
    internal procedure SetVersion(NewVersion: JsonToken)
    begin
        VersionToken := NewVersion;
        VersionGiven := GetKind(NewVersion) <> 'null';
    end;

    /// <summary>The version the page has shown.</summary>
    internal procedure SetVersion(NewVersion: Integer)
    var
        Holder: JsonObject;
        Token: JsonToken;
    begin
        Holder.Add(VersionTok, NewVersion);
        Holder.Get(VersionTok, Token);
        SetVersion(Token);
    end;

    /// <summary>True when the waiting run has an editable list. False for a run saved before #560.</summary>
    internal procedure HasList(State: JsonObject): Boolean
    begin
        exit(State.Contains(EditableTok));
    end;

    /// <summary>The version of the list in the saved state.</summary>
    internal procedure GetVersion(State: JsonObject): Integer
    begin
        exit(State.GetObject(EditableTok).GetInteger(VersionTok));
    end;

    /// <summary>Checks the version of an answer and changes nothing. Reject needs no version and ignores one.</summary>
    /// <param name="State">The saved state of the run.</param>
    /// <param name="IsReject">True when the run is rejected.</param>
    /// <param name="Refusal">Receives why the version is refused.</param>
    internal procedure CheckAnswerVersion(State: JsonObject; IsReject: Boolean; var Refusal: Text): Boolean
    begin
        ListRefused := false;
        if IsReject then
            exit(true);
        if HasList(State) then
            exit(CheckVersion(State, Refusal));
        if VersionGiven then
            exit(Refuse(NoListErr, VersionTok, '', NoVersionNextTxt, Refusal));
        exit(true);
    end;

    local procedure CheckVersion(State: JsonObject; var Refusal: Text): Boolean
    var
        Serialized: Text;
        Sent: Integer;
        Current: Integer;
    begin
        Current := GetVersion(State);
        if not VersionGiven then
            exit(Refuse(VersionNeededErr, VersionTok, 'integer', ReadNextTxt, Refusal));
        VersionToken.WriteTo(Serialized);
        if not Evaluate(Sent, Serialized, 9) then
            exit(Refuse(VersionShapeErr, VersionTok, 'integer', ReadNextTxt, Refusal));
        if Format(Sent, 0, 9) <> Serialized then
            exit(Refuse(VersionShapeErr, VersionTok, 'integer', ReadNextTxt, Refusal));
        if Sent <> Current then
            exit(Refuse(StrSubstNo(VersionOldErr, Current, Sent), VersionTok, Format(Current, 0, 9), ReadNextTxt, Refusal));
        exit(true);
    end;

    // ---- The update ----

    /// <summary>
    /// Checks every line and property and then applies all of them to the state, or refuses with the first error. The caller
    /// writes the state only when this returns true. The version goes up by one when at least one value changed.
    /// </summary>
    /// <param name="State">The saved state of the run.</param>
    /// <param name="Changes">The changed lines, each with the line key and the properties to change.</param>
    /// <param name="ChangedLines">Receives the number of lines with a changed value.</param>
    /// <param name="Refusal">Receives why the update is refused.</param>
    internal procedure ApplyChanges(var State: JsonObject; Changes: JsonToken; var ChangedLines: Integer; var Refusal: Text): Boolean
    var
        Editable: JsonObject;
        Change: JsonToken;
        Positions: Dictionary of [Text, Integer];
        Seen: List of [Text];
        KeyName: Text;
        KeyText: Text;
        EntryNo: Integer;
    begin
        ListRefused := false;
        ChangedLines := 0;
        if not HasList(State) then
            exit(Refuse(NoListErr, 'instanceId', '', NoListNextTxt, Refusal));
        if not CheckVersion(State, Refusal) then
            exit(false);
        if not Changes.IsArray() then
            exit(RefuseLines(NoLinesErr, Refusal));
        if Changes.AsArray().Count() = 0 then
            exit(RefuseLines(NoLinesErr, Refusal));
        Editable := State.GetObject(EditableTok);
        KeyName := Editable.GetText(LineKeyTok);
        GetPositions(Editable, Positions);
        foreach Change in Changes.AsArray() do begin
            EntryNo += 1;
            if not Change.IsObject() then
                exit(RefuseLines(StrSubstNo(EntryShapeErr, EntryNo), Refusal));
            if not ReadKey(Change.AsObject(), KeyName, KeyText) then
                exit(RefuseLines(StrSubstNo(EntryKeyErr, EntryNo, KeyName), Refusal));
            if not Positions.ContainsKey(KeyText) then
                exit(RefuseLines(StrSubstNo(UnknownLineErr, KeyName, KeyText), Refusal));
            if Seen.Contains(KeyText) then
                exit(RefuseLines(StrSubstNo(LineTwiceErr, KeyName, KeyText), Refusal));
            Seen.Add(KeyText);
            if not ApplyLine(Editable, Change.AsObject(), KeyText, Positions.Get(KeyText), ChangedLines, Refusal) then
                exit(false);
        end;
        if ChangedLines > 0 then
            Editable.Replace(VersionTok, Editable.GetInteger(VersionTok) + 1);
        State.Replace(EditableTok, Editable);
        exit(true);
    end;

    local procedure GetPositions(Editable: JsonObject; var Positions: Dictionary of [Text, Integer])
    var
        Line: JsonToken;
        KeyText: Text;
        Position: Integer;
    begin
        Position := 0;
        foreach Line in Editable.GetArray(LinesTok) do begin
            ReadKey(Line.AsObject(), Editable.GetText(LineKeyTok), KeyText);
            Positions.Add(KeyText, Position);
            Position += 1;
        end;
    end;

    local procedure ApplyLine(var Editable: JsonObject; Change: JsonObject; KeyText: Text; Position: Integer; var ChangedLines: Integer; var Refusal: Text): Boolean
    var
        Original: JsonToken;
        Line: JsonToken;
        Value: JsonToken;
        Properties: List of [Text];
        KeyName: Text;
        Name: Text;
        Reason: Text;
        NamedProperties: Integer;
        LineChanged: Boolean;
    begin
        KeyName := Editable.GetText(LineKeyTok);
        GetProperties(Editable, Properties);
        Editable.GetArray(OriginalTok).Get(Position, Original);
        Editable.GetArray(LinesTok).Get(Position, Line);
        foreach Name in Change.Keys() do
            if Name <> KeyName then begin
                NamedProperties += 1;
                if not Properties.Contains(Name) then
                    exit(RefuseLines(StrSubstNo(NotEditableErr, KeyName, KeyText, Name), Refusal));
                Change.Get(Name, Value);
                Reason := GetValueError(Original.AsObject(), Name, Value);
                if Reason <> '' then
                    exit(RefuseLines(StrSubstNo(ValueErr, KeyName, KeyText, Name, Reason), Refusal));
                if SetValue(Editable, Line.AsObject(), Name, Value) then
                    LineChanged := true;
            end;
        if NamedProperties = 0 then
            exit(RefuseLines(StrSubstNo(NothingInLineErr, KeyName, KeyText), Refusal));
        if LineChanged then
            ChangedLines += 1;
        exit(true);
    end;

    /// <summary>
    /// Why a new value is refused; empty when it is accepted. The type is the type of the original value; an original that is
    /// null or missing takes a text, a number or true/false.
    /// </summary>
    /// <param name="OriginalLine">The line as it was when the run stopped.</param>
    /// <param name="Name">The property.</param>
    /// <param name="Value">The new value.</param>
    internal procedure GetValueError(OriginalLine: JsonObject; Name: Text; Value: JsonToken): Text
    var
        LogMgt: Codeunit "Playbook Log Mgt ori";
        Kind: Text;
        OriginalKind: Text;
    begin
        Kind := GetKind(Value);
        case Kind of
            'null':
                exit(NullTxt);
            'other':
                exit(NestedTxt);
            'text':
                begin
                    if StrLen(Value.AsValue().AsText()) > 2048 then
                        exit(LongTxt);
                    if Value.AsValue().AsText() = LogMgt.MaskText() then
                        exit(StrSubstNo(MaskTxt, LogMgt.MaskText()));
                end;
        end;
        OriginalKind := GetValueKind(OriginalLine, Name);
        if OriginalKind in ['null', Kind] then
            exit('');
        exit(GetKindError(OriginalKind));
    end;

    local procedure GetKindError(NeededKind: Text): Text
    begin
        case NeededKind of
            'number':
                exit(NeedNumberTxt);
            'boolean':
                exit(NeedBooleanTxt);
        end;
        exit(NeedTextTxt);
    end;

    local procedure SetValue(var Editable: JsonObject; Line: JsonObject; Name: Text; Value: JsonToken): Boolean
    var
        Current: JsonToken;
        KeyToken: JsonToken;
        Entry: JsonObject;
        Exists: Boolean;
    begin
        Exists := Line.Get(Name, Current);
        if Exists then
            if IsSameValue(Current, Value) then
                exit(false);
        if not Exists then
            Current := NullToken();
        Line.Get(Editable.GetText(LineKeyTok), KeyToken);
        Entry.Add(LineTok, KeyToken.Clone());
        Entry.Add(PropertyTok, Name);
        Entry.Add('old', Current.Clone());
        Entry.Add('new', Value.Clone());
        Entry.Add('user', UserId());
        Entry.Add('time', CurrentDateTime());
        Editable.GetArray(HistoryTok).Add(Entry);
        if Exists then
            Line.Replace(Name, Value.Clone())
        else
            Line.Add(Name, Value.Clone());
        exit(true);
    end;

    // ---- What the page needs ----

    /// <summary>The editable properties in the order of the step.</summary>
    /// <param name="Editable">The editable list from GetPageList.</param>
    /// <param name="Properties">Receives the names.</param>
    internal procedure GetProperties(Editable: JsonObject; var Properties: List of [Text])
    var
        Name: JsonToken;
    begin
        Clear(Properties);
        foreach Name in Editable.GetArray(PropertiesTok) do
            Properties.Add(Name.AsValue().AsText());
    end;

    /// <summary>The list for the page: version, lineKey, properties, original and lines, masked like the workspace.</summary>
    /// <param name="State">The saved state of the run.</param>
    internal procedure GetPageList(State: JsonObject) Result: JsonObject
    var
        Editable: JsonObject;
    begin
        Editable := State.GetObject(EditableTok);
        Result.Add(VersionTok, Editable.GetInteger(VersionTok));
        Result.Add(LineKeyTok, Editable.GetText(LineKeyTok));
        Result.Add(PropertiesTok, Editable.GetArray(PropertiesTok).Clone());
        Result.Add(OriginalTok, MaskLines(Editable.GetArray(OriginalTok)));
        Result.Add(LinesTok, MaskLines(Editable.GetArray(LinesTok)));
    end;

    /// <summary>A value as the user reads it: a number and true/false in the user's regional format.</summary>
    /// <param name="Line">The line.</param>
    /// <param name="Name">The property.</param>
    internal procedure ToCellText(Line: JsonObject; Name: Text) Result: Text
    var
        Token: JsonToken;
        Number: Decimal;
    begin
        if not Line.Get(Name, Token) then
            exit('');
        case GetKind(Token) of
            'null':
                exit('');
            'text':
                exit(Token.AsValue().AsText());
            'boolean':
                exit(Format(Token.AsValue().AsBoolean()));
        end;
        Token.WriteTo(Result);
        if TryReadNumber(Token, Number) then
            Result := Format(Number, 0, '<Precision,0:18><Standard Format,1>');
    end;

    /// <summary>
    /// The JSON value of what the user typed in a cell, in the type of the original value. An original that is null or
    /// missing gives a text. Raises an error when the text cannot be used.
    /// </summary>
    /// <param name="OriginalLine">The line as it was when the run stopped.</param>
    /// <param name="Name">The property.</param>
    /// <param name="CellText">What the user typed.</param>
    internal procedure FromCellText(OriginalLine: JsonObject; Name: Text; CellText: Text) Value: JsonToken
    var
        Holder: JsonObject;
        Number: Decimal;
        YesNo: Boolean;
    begin
        case GetValueKind(OriginalLine, Name) of
            'number':
                begin
                    if not Evaluate(Number, CellText) or (CellText.Trim() = '') then
                        Error(NeedNumberTxt);
                    Holder.Add(Name, Number);
                end;
            'boolean':
                begin
                    if not Evaluate(YesNo, CellText) or (CellText.Trim() = '') then
                        Error(NeedBooleanTxt);
                    Holder.Add(Name, YesNo);
                end;
            else
                Holder.Add(Name, CellText);
        end;
        Holder.Get(Name, Value);
        RaiseWhenSet(GetValueError(OriginalLine, Name, Value));
    end;

    /// <summary>True when both lines have the same value in the property. Missing and null are the same.</summary>
    /// <param name="FirstLine">One line.</param>
    /// <param name="SecondLine">The other line.</param>
    /// <param name="Name">The property.</param>
    internal procedure IsSameInBoth(FirstLine: JsonObject; SecondLine: JsonObject; Name: Text): Boolean
    var
        FirstValue: JsonToken;
        SecondValue: JsonToken;
    begin
        if not FirstLine.Get(Name, FirstValue) then
            FirstValue := NullToken();
        if not SecondLine.Get(Name, SecondValue) then
            SecondValue := NullToken();
        exit(IsSameValue(FirstValue, SecondValue));
    end;

    // ---- What GetRun returns ----

    /// <summary>
    /// The editable object of Orchestrator.Playbook.GetRun. The lines are the whole current objects, masked like the
    /// workspace; the changes cover only the returned lines.
    /// </summary>
    /// <param name="State">The saved state of the run.</param>
    /// <param name="Skip">Lines to skip.</param>
    /// <param name="Take">Lines to return.</param>
    /// <param name="WithLines">False when skip and take page something else; then there are no lines and changes.</param>
    internal procedure GetRunObject(State: JsonObject; Skip: Integer; Take: Integer; WithLines: Boolean) Result: JsonObject
    var
        Editable: JsonObject;
        Lines: JsonArray;
        PageLines: JsonArray;
        Line: JsonToken;
        Total: Integer;
        Position: Integer;
        Last: Integer;
    begin
        Editable := State.GetObject(EditableTok);
        Lines := Editable.GetArray(LinesTok);
        Total := Lines.Count();
        Result.Add(VersionTok, Editable.GetInteger(VersionTok));
        Result.Add(LineKeyTok, Editable.GetText(LineKeyTok));
        Result.Add(PropertiesTok, Editable.GetArray(PropertiesTok).Clone());
        Result.Add('total', Total);
        if not WithLines then
            exit;
        Last := Total;
        if Take < Total - Skip then
            Last := Skip + Take;
        for Position := Skip to Last - 1 do begin
            Lines.Get(Position, Line);
            PageLines.Add(Line.Clone());
        end;
        Result.Add('skip', Skip);
        Result.Add('take', Take);
        Result.Add('returned', PageLines.Count());
        Result.Add(LinesTok, MaskLines(PageLines));
        Result.Add('changes', GetChanges(Editable, Skip, Last));
    end;

    local procedure GetChanges(Editable: JsonObject; First: Integer; Last: Integer) Changes: JsonArray
    var
        Counts: Dictionary of [Text, Integer];
        LastEntries: Dictionary of [Text, Integer];
        Properties: List of [Text];
        Original: JsonToken;
        Line: JsonToken;
        Entry: JsonToken;
        CellKey: Text;
        Name: Text;
        Position: Integer;
    begin
        CountHistory(Editable, Counts, LastEntries);
        if Counts.Count() = 0 then
            exit;
        GetProperties(Editable, Properties);
        for Position := First to Last - 1 do begin
            Editable.GetArray(OriginalTok).Get(Position, Original);
            Editable.GetArray(LinesTok).Get(Position, Line);
            foreach Name in Properties do begin
                CellKey := StrSubstNo(CellTok, Position, Name);
                if Counts.ContainsKey(CellKey) then
                    if not IsSameInBoth(Original.AsObject(), Line.AsObject(), Name) then begin
                        Editable.GetArray(HistoryTok).Get(LastEntries.Get(CellKey), Entry);
                        Changes.Add(GetChange(Original.AsObject(), Line.AsObject(), Name, Entry.AsObject(), Counts.Get(CellKey)));
                    end;
            end;
        end;
    end;

    local procedure CountHistory(Editable: JsonObject; var Counts: Dictionary of [Text, Integer]; var LastEntries: Dictionary of [Text, Integer])
    var
        Positions: Dictionary of [Text, Integer];
        Entry: JsonToken;
        KeyText: Text;
        CellKey: Text;
        EntryNo: Integer;
    begin
        if Editable.GetArray(HistoryTok).Count() = 0 then
            exit;
        EntryNo := 0;
        GetPositions(Editable, Positions);
        foreach Entry in Editable.GetArray(HistoryTok) do begin
            ReadKey(Entry.AsObject(), LineTok, KeyText);
            CellKey := StrSubstNo(CellTok, Positions.Get(KeyText), Entry.AsObject().GetText(PropertyTok));
            if Counts.ContainsKey(CellKey) then
                Counts.Set(CellKey, Counts.Get(CellKey) + 1)
            else
                Counts.Add(CellKey, 1);
            LastEntries.Set(CellKey, EntryNo);
            EntryNo += 1;
        end;
    end;

    local procedure GetChange(OriginalLine: JsonObject; Line: JsonObject; Name: Text; LastEntry: JsonObject; ChangeCount: Integer) Change: JsonObject
    var
        Token: JsonToken;
    begin
        LastEntry.Get(LineTok, Token);
        Change.Add(LineTok, Token.Clone());
        Change.Add(PropertyTok, Name);
        if not OriginalLine.Get(Name, Token) then
            Token := NullToken();
        Change.Add(OriginalTok, MaskValue(Name, Token));
        Line.Get(Name, Token);
        Change.Add('current', MaskValue(Name, Token));
        LastEntry.Get('user', Token);
        Change.Add('changedBy', Token.Clone());
        LastEntry.Get('time', Token);
        Change.Add('changedAt', Token.Clone());
        if ChangeCount > 1 then
            Change.Add('changeCount', ChangeCount);
    end;

    // ---- The run log ----

    /// <summary>The original list for Request Sent of the log row. LogStep masks it.</summary>
    /// <param name="State">The saved state of the run.</param>
    internal procedure GetRequestLogText(State: JsonObject) Result: Text
    var
        Editable: JsonObject;
        Content: JsonObject;
    begin
        if not HasList(State) then
            exit('');
        Editable := State.GetObject(EditableTok);
        Content.Add(LineKeyTok, Editable.GetText(LineKeyTok));
        Content.Add(PropertiesTok, Editable.GetArray(PropertiesTok).Clone());
        Content.Add(LinesTok, Editable.GetArray(OriginalTok).Clone());
        Content.WriteTo(Result);
    end;

    /// <summary>The version and every change for Response Received, after the answer to the question of the step.</summary>
    /// <param name="State">The saved state of the run.</param>
    /// <param name="AnswerLogText">The answer as the log shows it; empty when there is none.</param>
    internal procedure GetResponseLogText(State: JsonObject; AnswerLogText: Text) Result: Text
    var
        Editable: JsonObject;
        Content: JsonObject;
        MaskedEntry: JsonObject;
        Changes: JsonArray;
        Entry: JsonToken;
        Token: JsonToken;
        Name: Text;
    begin
        if not HasList(State) then
            exit(AnswerLogText);
        if AnswerLogText <> '' then
            Content.ReadFrom(AnswerLogText);
        Editable := State.GetObject(EditableTok);
        foreach Entry in Editable.GetArray(HistoryTok) do begin
            // The names old and new say nothing about the value, so each entry is masked by the name of its property.
            MaskedEntry := Entry.Clone().AsObject();
            Name := MaskedEntry.GetText(PropertyTok);
            MaskedEntry.Get('old', Token);
            MaskedEntry.Replace('old', MaskValue(Name, Token));
            MaskedEntry.Get('new', Token);
            MaskedEntry.Replace('new', MaskValue(Name, Token));
            Changes.Add(MaskedEntry);
        end;
        Content.Add(VersionTok, Editable.GetInteger(VersionTok));
        Content.Add('changes', Changes);
        Content.WriteTo(Result);
    end;

    // ---- After the confirmation ----

    /// <summary>
    /// Moves the current list to where later steps read it: @step.data in the workspace, and data in the response of the
    /// step for a forEach step. The editable list itself is removed from the state.
    /// </summary>
    /// <param name="StepNo">The confirmation step.</param>
    /// <param name="State">The saved state of the run.</param>
    internal procedure StoreList(StepNo: Integer; var State: JsonObject)
    var
        Response: JsonObject;
        WorkspaceData: JsonObject;
        Responses: JsonObject;
        StepData: JsonObject;
        Lines: JsonArray;
        Token: JsonToken;
        StepKey: Text;
    begin
        if not HasList(State) then
            exit;
        Lines := State.GetObject(EditableTok).GetArray(LinesTok);
        StepKey := Format(StepNo, 0, 9);

        WorkspaceData := State.GetObject('workspace');
        if WorkspaceData.Get(StepKey, Token) then begin
            if Token.IsObject() then
                StepData := Token.AsObject().Clone().AsObject();
            WorkspaceData.Remove(StepKey);
        end;
        if StepData.Contains(DataTok) then
            StepData.Remove(DataTok);
        StepData.Add(DataTok, Lines.Clone());
        WorkspaceData.Add(StepKey, StepData);
        State.Replace('workspace', WorkspaceData);

        Responses := State.GetObject('responses');
        if Responses.Contains(StepKey) then
            Responses.Remove(StepKey);
        Response.Add('status', 'Success');
        Response.Add(DataTok, Lines.Clone());
        Responses.Add(StepKey, Response);
        State.Replace('responses', Responses);
        State.Remove(EditableTok);
    end;

    // ---- Refusals ----

    local procedure RefuseLines(MessageText: Text; var Refusal: Text): Boolean
    begin
        exit(Refuse(MessageText, LinesTok, '', CorrectNextTxt, Refusal));
    end;

    local procedure Refuse(MessageText: Text; Parameter: Text; Expected: Text; NextStep: Text; var Refusal: Text): Boolean
    begin
        ListRefused := true;
        Refusal := MessageText;
        RefusedParameter := Parameter;
        ExpectedText := Expected;
        NextStepText := NextStep;
        exit(false);
    end;

    /// <summary>Forgets the last refusal; call before a new answer or update.</summary>
    internal procedure ClearRefusal()
    begin
        ListRefused := false;
    end;

    /// <summary>True when the last check refused because the lines have another version than the one that was sent.</summary>
    internal procedure IsVersionRefusal(): Boolean
    begin
        exit(ListRefused and (RefusedParameter = VersionTok));
    end;

    /// <summary>
    /// The lines and properties in Changes that also have another value in the newer state than in the older one, for example
    /// "lineNo 10000 (accountNo, description); lineNo 20000 (accountNo)". Empty when nobody else changed them.
    /// </summary>
    /// <param name="OlderState">The saved state the changes were made in.</param>
    /// <param name="NewerState">The saved state now.</param>
    /// <param name="Changes">The changed lines, each with the line key and the changed properties.</param>
    internal procedure GetSharedChanges(OlderState: JsonObject; NewerState: JsonObject; Changes: JsonArray) Result: Text
    var
        Older: JsonObject;
        Newer: JsonObject;
        Change: JsonToken;
        OlderLine: JsonToken;
        NewerLine: JsonToken;
        Positions: Dictionary of [Text, Integer];
        KeyName: Text;
        KeyText: Text;
        Name: Text;
        Names: Text;
    begin
        Older := OlderState.GetObject(EditableTok);
        Newer := NewerState.GetObject(EditableTok);
        KeyName := Newer.GetText(LineKeyTok);
        // Lines are never added, removed or moved, so a position is the same in both states.
        GetPositions(Newer, Positions);
        foreach Change in Changes do
            if ReadKey(Change.AsObject(), KeyName, KeyText) then
                if Positions.ContainsKey(KeyText) then begin
                    Older.GetArray(LinesTok).Get(Positions.Get(KeyText), OlderLine);
                    Newer.GetArray(LinesTok).Get(Positions.Get(KeyText), NewerLine);
                    Names := '';
                    foreach Name in Change.AsObject().Keys() do
                        if (Name <> KeyName) and not IsSameInBoth(OlderLine.AsObject(), NewerLine.AsObject(), Name) then begin
                            if Names <> '' then
                                Names += ', ';
                            Names += Name;
                        end;
                    if Names <> '' then begin
                        if Result <> '' then
                            Result += '; ';
                        Result += StrSubstNo(SharedChangeTok, KeyName, KeyText, Names);
                    end;
                end;
    end;

    /// <summary>True when the last check refused the version or the lines; then the parameter, what was expected and what to do next.</summary>
    internal procedure GetRefusalDetails(var Parameter: Text; var Expected: Text; var NextStep: Text): Boolean
    begin
        Parameter := RefusedParameter;
        Expected := ExpectedText;
        NextStep := NextStepText;
        exit(ListRefused);
    end;

    // ---- Helpers ----

    local procedure MaskLines(Lines: JsonArray) Result: JsonArray
    var
        LogMgt: Codeunit "Playbook Log Mgt ori";
        Serialized: Text;
    begin
        Lines.WriteTo(Serialized);
        Result.ReadFrom(LogMgt.MaskSecrets(Serialized));
    end;

    local procedure MaskValue(Name: Text; Token: JsonToken): JsonToken
    var
        LogMgt: Codeunit "Playbook Log Mgt ori";
        Holder: JsonObject;
        Masked: JsonToken;
    begin
        if not LogMgt.IsSecretLikeKey(Name) or (GetKind(Token) = 'null') then
            exit(Token.Clone());
        Holder.Add(Name, LogMgt.MaskText());
        Holder.Get(Name, Masked);
        exit(Masked);
    end;

    local procedure NullToken() Result: JsonToken
    begin
        Result.ReadFrom('null');
    end;

    local procedure IsSameValue(FirstValue: JsonToken; SecondValue: JsonToken): Boolean
    var
        FirstText: Text;
        SecondText: Text;
        FirstNumber: Decimal;
        SecondNumber: Decimal;
    begin
        FirstValue.WriteTo(FirstText);
        SecondValue.WriteTo(SecondText);
        if FirstText = SecondText then
            exit(true);
        if (GetKind(FirstValue) <> 'number') or (GetKind(SecondValue) <> 'number') then
            exit(false);
        // 10 and 10.0 are the same number.
        if not TryReadNumber(FirstValue, FirstNumber) or not TryReadNumber(SecondValue, SecondNumber) then
            exit(false);
        exit(FirstNumber = SecondNumber);
    end;

    [TryFunction]
    local procedure TryReadNumber(Token: JsonToken; var Number: Decimal)
    begin
        Number := Token.AsValue().AsDecimal();
    end;

    local procedure GetValueKind(Line: JsonObject; Name: Text): Text
    var
        Token: JsonToken;
    begin
        if not Line.Get(Name, Token) then
            exit('null');
        exit(GetKind(Token));
    end;

    /// <summary>text, number, boolean or null; other for an object or a list.</summary>
    local procedure GetKind(Token: JsonToken): Text
    var
        Serialized: Text;
    begin
        if not Token.IsValue() then
            exit('other');
        if Token.AsValue().IsNull() then
            exit('null');
        Token.WriteTo(Serialized);
        case true of
            Serialized.StartsWith('"'):
                exit('text');
            Serialized in ['true', 'false']:
                exit('boolean');
        end;
        exit('number');
    end;
}
