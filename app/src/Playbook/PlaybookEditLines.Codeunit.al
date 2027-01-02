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
        TotalName: Text;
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
        NotObjectErr: Label 'Line %2 of the editable list of step %1 is not an object.', Comment = '%1 = step number, %2 = position of the line, is-IS=Lína %2 í breytanlega listanum í skrefi %1 er ekki hlutur.';
        KeyMissingErr: Label 'Line %2 of the editable list of step %1 needs %3 as a text of 1 to 250 characters or a whole number.', Comment = '%1 = step number, %2 = position of the line, %3 = line key property, is-IS=Lína %2 í breytanlega listanum í skrefi %1 þarf %3 sem texta með 1 til 250 stöfum eða heiltölu.';
        KeyTwiceErr: Label 'Lines %2 and %3 of the editable list of step %1 have the same %4.', Comment = '%1 = step number, %2 and %3 = positions of the lines, %4 = line key property, is-IS=Línur %2 og %3 í breytanlega listanum í skrefi %1 eru með sama %4.';
        NestedErr: Label 'Line %2 of the editable list of step %1 has an object or a list in %3. Only a text, a number or true/false can be changed.', Comment = '%1 = step number, %2 = position of the line, %3 = property name, is-IS=Lína %2 í breytanlega listanum í skrefi %1 er með hlut eða lista í %3. Aðeins er hægt að breyta texta, tölu eða true/false.';
        NoListErr: Label 'This confirmation step has no editable list.', Comment = 'is-IS=Þetta staðfestingarskref er ekki með breytanlegan lista.';
        VersionNeededErr: Label 'version is needed because this confirmation step has an editable list. The run is still waiting.', Comment = 'is-IS=version vantar því þetta staðfestingarskref er með breytanlegan lista. Keyrslan bíður enn.';
        VersionShapeErr: Label 'version must be a whole number. The run is still waiting.', Comment = 'is-IS=version verður að vera heiltala. Keyrslan bíður enn.';
        VersionOldErr: Label 'The lines are at version %1, not version %2. Read the run again before you continue. The run is still waiting.', Comment = '%1 = current version, %2 = version that was sent, is-IS=Línurnar eru í útgáfu %1 en ekki útgáfu %2. Lestu keyrsluna aftur áður en þú heldur áfram. Keyrslan bíður enn.';
        FileCountErr: Label 'Editable File of step %1 is %2. It must give exactly one staging id.', Comment = '%1 = step number, %2 = path, is-IS=Breytanleg skrá í skrefi %1 er %2. Hún verður að gefa nákvæmlega eitt sviðsetningarauðkenni.';
        FileContentErr: Label 'The file of step %1 is not JSON with the list %2.', Comment = '%1 = step number, %2 = name of the list, is-IS=Skráin í skrefi %1 er ekki JSON með listanum %2.';
        FileListNameErr: Label 'Editable List of step %1 is %2. With Editable File, write the name of one list in the file, without @ and dots, or leave it empty.', Comment = '%1 = step number, %2 = name, is-IS=Breytanlegur listi í skrefi %1 er %2. Með breytanlegri skrá skaltu skrifa heiti eins lista í skránni, án @ og punkta, eða skilja reitinn eftir auðan.';
        SettingsNoListErr: Label 'Step %1 has Lines May Be Removed, Shown Properties, Total Property or Total By but no Editable List or Editable File.', Comment = '%1 = step number, is-IS=Skref %1 er með Fjarlægja má línur, Sýndar eigindir, Samtölueigind eða Samtala eftir en engan breytanlegan lista eða breytanlega skrá.';
        NameInvalidErr: Label '%2 of step %1 has the name %3. Use names of properties of a line, without dots, each one once.', Comment = '%1 = step number, %2 = setting, %3 = property name, is-IS=%2 í skrefi %1 er með heitið %3. Notaðu heiti eiginda línu, án punkta, hvert einu sinni.';
        ShownEditableErr: Label 'Step %1 names %2 both in Shown Properties and in Editable Properties.', Comment = '%1 = step number, %2 = property name, is-IS=Skref %1 nefnir %2 bæði í sýndum og breytanlegum eigindum.';
        TotalByErr: Label 'Step %1 has Total By but no Total Property.', Comment = '%1 = step number, is-IS=Skref %1 er með Samtala eftir en enga samtölueigind.';
        OnNoLineErr: Label '%2 of step %1 names %3, which is on no line of the list.', Comment = '%1 = step number, %2 = setting, %3 = property name, is-IS=%2 í skrefi %1 nefnir %3 sem er ekki í neinni línu listans.';
        TotalNotNumberErr: Label 'Line %2 of the list of step %1 has a value in %3 that is not a number, so there can be no total.', Comment = '%1 = step number, %2 = position of the line, %3 = property name, is-IS=Lína %2 í listanum í skrefi %1 er með gildi í %3 sem er ekki tala og því er engin samtala möguleg.';
        TotalTooLargeErr: Label 'Line %2 of the list of step %1 has a number in %3 that is too large to add up, so there can be no total.', Comment = '%1 = step number, %2 = position of the line, %3 = property name, is-IS=Lína %2 í listanum í skrefi %1 er með tölu í %3 sem er of stór til að leggja saman og því er engin samtala möguleg.';
        SumTooLargeErr: Label 'The numbers in %2 in the list of step %1 are too large to add up, so there can be no total.', Comment = '%1 = step number, %2 = property name, is-IS=Tölurnar í %2 í listanum í skrefi %1 eru of stórar til að leggja saman og því er engin samtala möguleg.';
        NewSumTooLargeErr: Label 'With the new value the numbers in %1 are too large to add up.', Comment = '%1 = property name, is-IS=Með nýja gildinu eru tölurnar í %1 of stórar til að leggja saman.';
        NumberTooLargeTxt: Label 'the number is too large to add up.', Comment = 'is-IS=talan er of stór til að leggja saman.';
        NothingSentErr: Label 'Send lines, remove or both.', Comment = 'is-IS=Sendu lines, remove eða hvort tveggja.';
        RemoveNotAllowedErr: Label 'This confirmation step does not allow lines to be removed.', Comment = 'is-IS=Þetta staðfestingarskref leyfir ekki að línur séu fjarlægðar.';
        RemoveShapeErr: Label 'remove must be a list of line keys.', Comment = 'is-IS=remove verður að vera listi af línulyklum.';
        RemoveEntryErr: Label 'Entry %1 in remove is not a %2 as a text or a whole number.', Comment = '%1 = position in the request, %2 = line key property, is-IS=Færsla %1 í remove er ekki %2 sem texti eða heiltala.';
        RemoveUnknownErr: Label 'There is no line with %1 %2 to remove.', Comment = '%1 = line key property, %2 = its value, is-IS=Engin lína með %1 %2 er til að fjarlægja.';
        RemoveTwiceErr: Label 'The line with %1 %2 is in remove more than once.', Comment = '%1 = line key property, %2 = its value, is-IS=Línan með %1 %2 er oftar en einu sinni í remove.';
        ChangeRemovedErr: Label 'The line with %1 %2 is removed, so it cannot be changed. Put it back first.', Comment = '%1 = line key property, %2 = its value, is-IS=Línan með %1 %2 er fjarlægð og því er ekki hægt að breyta henni. Settu hana fyrst aftur inn.';
        NoneLeftErr: Label 'Every line is removed, so there is nothing to confirm. Put at least one line back or reject the run. The run is still waiting.', Comment = 'is-IS=Allar línur eru fjarlægðar og því er ekkert að staðfesta. Settu að minnsta kosti eina línu aftur inn eða hafnaðu keyrslunni. Keyrslan bíður enn.';
        FileTok: Label 'fileId', Locked = true;
        ListNameTok: Label 'listName', Locked = true;
        MayRemoveTok: Label 'mayRemove', Locked = true;
        ShownTok: Label 'shown', Locked = true;
        TotalPropertyTok: Label 'totalProperty', Locked = true;
        TotalByTok: Label 'totalBy', Locked = true;
        OriginalsTok: Label 'originals', Locked = true;
        RemovedTok: Label 'removed', Locked = true;
        RemovalsTok: Label 'removals', Locked = true;
        RemoveTok: Label 'remove', Locked = true;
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

    /// <summary>True when the step has a list that can be changed: in the workspace or in a staged file.</summary>
    internal procedure StepHasList(Step: Record "Playbook Step ori"): Boolean
    begin
        exit((Step."Editable List" <> '') or (Step."Editable File" <> ''));
    end;

    /// <summary>Why the settings that need a list cannot be used without one; empty when they can.</summary>
    internal procedure GetWithoutListError(Step: Record "Playbook Step ori"): Text
    begin
        if StepHasList(Step) then
            exit('');
        if Step."Lines May Be Removed" or (Step."Shown Properties" <> '') or (Step."Total Property" <> '') or (Step."Total By" <> '') then
            exit(StrSubstNo(SettingsNoListErr, Step."Step No."));
        exit('');
    end;

    /// <summary>Why Shown Properties, Total Property or Total By cannot be used; empty when they can.</summary>
    /// <param name="Step">The confirmation step.</param>
    /// <param name="Shown">Receives the shown names in the order of the setting.</param>
    internal procedure GetShownError(Step: Record "Playbook Step ori"; var Shown: List of [Text]): Text
    var
        Name: Text;
        Error: Text;
    begin
        Clear(Shown);
        if Step."Shown Properties".Trim() <> '' then
            foreach Name in Step."Shown Properties".Split(',') do begin
                Name := Name.Trim();
                if Shown.Contains(Name) then
                    exit(StrSubstNo(NameInvalidErr, Step."Step No.", Step.FieldCaption("Shown Properties"), Name));
                Error := GetNameError(Step, Step.FieldCaption("Shown Properties"), Name);
                if Error <> '' then
                    exit(Error);
                Shown.Add(Name);
            end;
        if Step."Editable Properties".Trim() <> '' then
            foreach Name in Step."Editable Properties".Split(',') do
                if Shown.Contains(Name.Trim()) then
                    exit(StrSubstNo(ShownEditableErr, Step."Step No.", Name.Trim()));
        if Step."Total Property".Trim() <> '' then begin
            Error := GetNameError(Step, Step.FieldCaption("Total Property"), Step."Total Property".Trim());
            if Error <> '' then
                exit(Error);
        end;
        if Step."Total By".Trim() = '' then
            exit('');
        if Step."Total Property".Trim() = '' then
            exit(StrSubstNo(TotalByErr, Step."Step No."));
        exit(GetNameError(Step, Step.FieldCaption("Total By"), Step."Total By".Trim()));
    end;

    local procedure GetNameError(Step: Record "Playbook Step ori"; Setting: Text; Name: Text): Text
    begin
        if not IsValidName(Name) then
            exit(StrSubstNo(NameInvalidErr, Step."Step No.", Setting, Name));
        exit(GetSecretNameError(Step, Name));
    end;

    /// <summary>Why Editable List is not the name of a list in the file; empty when it is.</summary>
    internal procedure GetFileListError(Step: Record "Playbook Step ori"): Text
    begin
        if (Step."Editable List" = '') or IsValidName(Step."Editable List") then
            exit('');
        exit(StrSubstNo(FileListNameErr, Step."Step No.", Step."Editable List"));
    end;

    /// <summary>Why Editable File is not one @ path; empty when it is.</summary>
    internal procedure GetFilePathError(Step: Record "Playbook Step ori"): Text
    var
        Question: Codeunit "Playbook Question ori";
    begin
        if Question.IsValidPath(Step."Editable File") then
            exit('');
        exit(StrSubstNo(FileCountErr, Step."Step No.", Step."Editable File"));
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
        if Step."Lines May Be Removed" and (Step."Editable Properties".Trim() = '') then
            exit('');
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
    internal procedure AddList(Step: Record "Playbook Step ori"; InstanceId: Guid; Version: Integer; var State: JsonObject)
    var
        Editable: JsonObject;
        PropertyArray: JsonArray;
        Lines: JsonArray;
        History: JsonArray;
        Removals: JsonArray;
        ShownArray: JsonArray;
        Originals: JsonObject;
        Removed: JsonObject;
        Properties: List of [Text];
        Shown: List of [Text];
        Name: Text;
        FileId: Guid;
    begin
        if Step."Editable File" = '' then
            RaiseWhenSet(GetPathError(Step))
        else begin
            RaiseWhenSet(GetFilePathError(Step));
            RaiseWhenSet(GetFileListError(Step));
        end;
        RaiseWhenSet(GetKeyError(Step));
        RaiseWhenSet(GetPropertiesError(Step, Properties));
        RaiseWhenSet(GetShownError(Step, Shown));
        if Step."Editable File" = '' then
            ReadWorkspaceList(Step, Lines)
        else
            ReadFileList(Step, InstanceId, Lines, FileId);
        CheckLines(Step, Properties, Lines);
        CheckNamesOnLines(Step, Shown, Lines);
        foreach Name in Properties do
            PropertyArray.Add(Name);
        foreach Name in Shown do
            ShownArray.Add(Name);
        Editable.Add(VersionTok, Version);
        Editable.Add(LineKeyTok, Step."Line Key".Trim());
        Editable.Add(PropertiesTok, PropertyArray);
        // Only what is changed or removed is saved next to the one list: originals and removed are by position.
        Editable.Add(LinesTok, Lines.Clone().AsArray());
        Editable.Add(OriginalsTok, Originals);
        Editable.Add(HistoryTok, History);
        Editable.Add(RemovedTok, Removed);
        Editable.Add(RemovalsTok, Removals);
        Editable.Add(MayRemoveTok, Step."Lines May Be Removed");
        Editable.Add(ShownTok, ShownArray);
        Editable.Add(TotalPropertyTok, Step."Total Property".Trim());
        Editable.Add(TotalByTok, Step."Total By".Trim());
        if not IsNullGuid(FileId) then begin
            Editable.Add(FileTok, Format(FileId, 0, 4));
            Editable.Add(ListNameTok, Step."Editable List");
        end;
        State.Add(EditableTok, Editable);
    end;

    local procedure ReadWorkspaceList(Step: Record "Playbook Step ori"; var Lines: JsonArray)
    var
        Workspace: Codeunit "Playbook Workspace ori";
        ListToken: JsonToken;
    begin
        if not Workspace.GetToken(CopyStr(Step."Editable List", 2), ListToken) then
            Error(ListMissingErr, Step."Step No.", Step."Editable List");
        if not ListToken.IsArray() then
            Error(NotListErr, Step."Step No.", Step."Editable List");
        Lines := ListToken.AsArray();
    end;

    // The file is already held with the run, so the list is read from the held bytes.
    local procedure ReadFileList(Step: Record "Playbook Step ori"; InstanceId: Guid; var Lines: JsonArray; var FileId: Guid)
    var
        Workspace: Codeunit "Playbook Workspace ori";
        Files: Codeunit "Playbook Confirm Files ori";
        IdToken: JsonToken;
        Root: JsonToken;
        ListToken: JsonToken;
    begin
        if not Workspace.GetToken(CopyStr(Step."Editable File", 2), IdToken) then
            Error(FileCountErr, Step."Step No.", Step."Editable File");
        if not IdToken.IsValue() then
            Error(FileCountErr, Step."Step No.", Step."Editable File");
        if IdToken.AsValue().IsNull() then
            Error(FileCountErr, Step."Step No.", Step."Editable File");
        if not Evaluate(FileId, IdToken.AsValue().AsText()) then
            Error(FileCountErr, Step."Step No.", Step."Editable File");
        if not Files.ReadHeldFile(InstanceId, FileId, Root) then
            Error(FileContentErr, Step."Step No.", Step."Editable List");
        if not GetList(Root, Step."Editable List", ListToken) then
            Error(FileContentErr, Step."Step No.", Step."Editable List");
        Lines := ListToken.AsArray();
    end;

    local procedure GetList(Root: JsonToken; ListName: Text; var ListToken: JsonToken): Boolean
    begin
        if ListName = '' then
            ListToken := Root
        else begin
            if not Root.IsObject() then
                exit(false);
            if not Root.AsObject().Get(ListName, ListToken) then
                exit(false);
        end;
        exit(ListToken.IsArray());
    end;

    // A name that is on no line is a spelling mistake: a total of 0 or an empty column would hide the amount.
    local procedure CheckNamesOnLines(Step: Record "Playbook Step ori"; Shown: List of [Text]; Lines: JsonArray)
    var
        Line: JsonToken;
        Value: JsonToken;
        Name: Text;
        TotalText: Text;
        Number: Decimal;
        LineNo: Integer;
    begin
        if Lines.Count() = 0 then
            exit;
        foreach Name in Shown do
            CheckOnALine(Step, Step.FieldCaption("Shown Properties"), Name, Lines);
        TotalText := Step."Total Property".Trim();
        if TotalText = '' then
            exit;
        CheckOnALine(Step, Step.FieldCaption("Total Property"), TotalText, Lines);
        if Step."Total By".Trim() <> '' then
            CheckOnALine(Step, Step.FieldCaption("Total By"), Step."Total By".Trim(), Lines);
        foreach Line in Lines do begin
            LineNo += 1;
            if Line.AsObject().Get(TotalText, Value) then
                if not (GetKind(Value) in ['number', 'null']) then
                    Error(TotalNotNumberErr, Step."Step No.", LineNo, TotalText)
                else
                    if GetKind(Value) = 'number' then
                        if not ReadAmount(Value, Number) then
                            Error(TotalTooLargeErr, Step."Step No.", LineNo, TotalText);
        end;
        if not CanAddUp(Lines, TotalText, -1, 0) then
            Error(SumTooLargeErr, Step."Step No.", TotalText);
    end;

    local procedure CheckOnALine(Step: Record "Playbook Step ori"; Setting: Text; Name: Text; Lines: JsonArray)
    var
        Line: JsonToken;
    begin
        foreach Line in Lines do
            if Line.AsObject().Contains(Name) then
                exit;
        Error(OnNoLineErr, Step."Step No.", Setting, Name);
    end;

    local procedure RaiseWhenSet(ErrorText: Text)
    begin
        if ErrorText <> '' then
            Error(ErrorText);
    end;

    local procedure CheckLines(Step: Record "Playbook Step ori"; Properties: List of [Text]; Lines: JsonArray)
    var
        Seen: Dictionary of [Text, Integer];
        Line: JsonToken;
        Value: JsonToken;
        KeyName: Text;
        KeyText: Text;
        Name: Text;
        LineNo: Integer;
    begin
        KeyName := Step."Line Key".Trim();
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
        if HasList(State) then begin
            if not CheckVersion(State, Refusal) then
                exit(false);
            if (GetRemovedCount(State.GetObject(EditableTok)) > 0) and (GetRemaining(State.GetObject(EditableTok)) = 0) then
                exit(Refuse(NoneLeftErr, RemoveTok, '', ReadNextTxt, Refusal));
            exit(true);
        end;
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
        Remove: JsonToken;
        Changed: Boolean;
    begin
        exit(ApplyUpdate(State, true, Changes, false, Remove, ChangedLines, Changed, Refusal));
    end;

    /// <summary>
    /// Like ApplyChanges, with the complete list of lines that are taken out. The request is checked against its end state.
    /// </summary>
    /// <param name="State">The saved state of the run.</param>
    /// <param name="HasChanges">True when lines was sent.</param>
    /// <param name="Changes">The changed lines.</param>
    /// <param name="HasRemove">True when remove was sent; false keeps the removed lines.</param>
    /// <param name="Remove">The line keys that are out after the update.</param>
    /// <param name="ChangedLines">Receives the number of lines with a changed value.</param>
    /// <param name="Changed">Receives true when a value or a removal changed, and so the version.</param>
    /// <param name="Refusal">Receives why the update is refused.</param>
    internal procedure ApplyUpdate(var State: JsonObject; HasChanges: Boolean; Changes: JsonToken; HasRemove: Boolean; Remove: JsonToken; var ChangedLines: Integer; var Changed: Boolean; var Refusal: Text): Boolean
    var
        Out: Dictionary of [Integer, Boolean];
        Entries: JsonArray;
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
        Changed := false;
        if not HasList(State) then
            exit(Refuse(NoListErr, 'instanceId', '', NoListNextTxt, Refusal));
        if not CheckVersion(State, Refusal) then
            exit(false);
        if not HasChanges and not HasRemove then
            exit(Refuse(NothingSentErr, LinesTok + ', ' + RemoveTok, '', CorrectNextTxt, Refusal));
        if HasChanges then begin
            if not Changes.IsArray() then
                exit(RefuseLines(NoLinesErr, Refusal));
            if Changes.AsArray().Count() = 0 then
                exit(RefuseLines(NoLinesErr, Refusal));
            Entries := Changes.AsArray();
        end;
        Editable := State.GetObject(EditableTok);
        KeyName := Editable.GetText(LineKeyTok);
        GetPositions(Editable, Positions);
        GetRemovedPositions(Editable, Out);
        if HasRemove then
            if not ReadRemove(Editable, Remove, Positions, Out, Refusal) then
                exit(false);
        foreach Change in Entries do begin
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
            if Out.ContainsKey(Positions.Get(KeyText)) then
                exit(RefuseLines(StrSubstNo(ChangeRemovedErr, KeyName, KeyText), Refusal));
            if not ApplyLine(Editable, Change.AsObject(), KeyText, Positions.Get(KeyText), ChangedLines, Refusal) then
                exit(false);
        end;
        if (ChangedLines > 0) and (GetSetting(Editable, TotalPropertyTok) <> '') then
            if not CanAddUp(Editable.GetArray(LinesTok), GetSetting(Editable, TotalPropertyTok), -1, 0) then
                exit(RefuseLines(StrSubstNo(NewSumTooLargeErr, GetSetting(Editable, TotalPropertyTok)), Refusal));
        Changed := ChangedLines > 0;
        if HasRemove then
            if SetRemoved(Editable, Out) then
                Changed := true;
        if Changed then
            Editable.Replace(VersionTok, Editable.GetInteger(VersionTok) + 1);
        State.Replace(EditableTok, Editable);
        exit(true);
    end;

    local procedure ReadRemove(Editable: JsonObject; Remove: JsonToken; Positions: Dictionary of [Text, Integer]; var Out: Dictionary of [Integer, Boolean]; var Refusal: Text): Boolean
    var
        Holder: JsonObject;
        Entry: JsonToken;
        KeyName: Text;
        KeyText: Text;
        EntryNo: Integer;
    begin
        KeyName := Editable.GetText(LineKeyTok);
        if not GetFlag(Editable, MayRemoveTok) then
            exit(Refuse(RemoveNotAllowedErr, RemoveTok, '', CorrectNextTxt, Refusal));
        if not Remove.IsArray() then
            exit(Refuse(RemoveShapeErr, RemoveTok, 'array', CorrectNextTxt, Refusal));
        Clear(Out);
        foreach Entry in Remove.AsArray() do begin
            EntryNo += 1;
            Clear(Holder);
            Holder.Add(KeyName, Entry.Clone());
            if not ReadKey(Holder, KeyName, KeyText) then
                exit(Refuse(StrSubstNo(RemoveEntryErr, EntryNo, KeyName), RemoveTok, '', CorrectNextTxt, Refusal));
            if not Positions.ContainsKey(KeyText) then
                exit(Refuse(StrSubstNo(RemoveUnknownErr, KeyName, KeyText), RemoveTok, '', CorrectNextTxt, Refusal));
            if Out.ContainsKey(Positions.Get(KeyText)) then
                exit(Refuse(StrSubstNo(RemoveTwiceErr, KeyName, KeyText), RemoveTok, '', CorrectNextTxt, Refusal));
            Out.Add(Positions.Get(KeyText), true);
        end;
        exit(true);
    end;

    // Saves who took out or put back each line. True when anything changed.
    local procedure SetRemoved(var Editable: JsonObject; Out: Dictionary of [Integer, Boolean]) Changed: Boolean
    var
        Removed: JsonObject;
        Mark: JsonObject;
        Before: Dictionary of [Integer, Boolean];
        Line: JsonToken;
        Position: Integer;
    begin
        GetRemovedPositions(Editable, Before);
        Removed := Editable.GetObject(RemovedTok);
        Position := 0;
        foreach Line in Editable.GetArray(LinesTok) do begin
            if Out.ContainsKey(Position) and not Before.ContainsKey(Position) then begin
                Clear(Mark);
                Mark.Add('user', UserId());
                Mark.Add('time', CurrentDateTime());
                Removed.Add(Format(Position, 0, 9), Mark);
                AddRemoval(Editable, Line.AsObject(), 'removed');
                Changed := true;
            end;
            if Before.ContainsKey(Position) and not Out.ContainsKey(Position) then begin
                Removed.Remove(Format(Position, 0, 9));
                AddRemoval(Editable, Line.AsObject(), 'putBack');
                Changed := true;
            end;
            Position += 1;
        end;
    end;

    local procedure AddRemoval(var Editable: JsonObject; Line: JsonObject; Action: Text)
    var
        Entry: JsonObject;
        KeyToken: JsonToken;
    begin
        Line.Get(Editable.GetText(LineKeyTok), KeyToken);
        Entry.Add(LineTok, KeyToken.Clone());
        Entry.Add('action', Action);
        Entry.Add('user', UserId());
        Entry.Add('time', CurrentDateTime());
        Editable.GetArray(RemovalsTok).Add(Entry);
    end;

    // A run saved before #654 has none of the new values.
    local procedure GetFlag(Editable: JsonObject; Name: Text): Boolean
    begin
        if not Editable.Contains(Name) then
            exit(false);
        exit(Editable.GetBoolean(Name));
    end;

    local procedure GetSetting(Editable: JsonObject; Name: Text): Text
    begin
        if not Editable.Contains(Name) then
            exit('');
        exit(Editable.GetText(Name));
    end;

    // The positions, from 0, of the removed lines.
    local procedure GetRemovedPositions(Editable: JsonObject; var Out: Dictionary of [Integer, Boolean])
    var
        PositionText: Text;
        Position: Integer;
    begin
        Clear(Out);
        if not Editable.Contains(RemovedTok) then
            exit;
        foreach PositionText in Editable.GetObject(RemovedTok).Keys() do begin
            Evaluate(Position, PositionText, 9);
            Out.Add(Position, true);
        end;
    end;

    local procedure GetRemovedCount(Editable: JsonObject): Integer
    begin
        if not Editable.Contains(RemovedTok) then
            exit(0);
        exit(Editable.GetObject(RemovedTok).Keys().Count());
    end;

    local procedure GetRemaining(Editable: JsonObject): Integer
    begin
        exit(Editable.GetArray(LinesTok).Count() - GetRemovedCount(Editable));
    end;

    /// <summary>The number of removed lines and of lines left.</summary>
    internal procedure GetCounts(State: JsonObject; var RemovedLines: Integer; var Remaining: Integer)
    begin
        RemovedLines := GetRemovedCount(State.GetObject(EditableTok));
        Remaining := GetRemaining(State.GetObject(EditableTok));
    end;

    local procedure GetOriginalLine(Editable: JsonObject; Position: Integer): JsonObject
    var
        Token: JsonToken;
    begin
        // A run saved before #654 has the whole original list.
        if Editable.Contains(OriginalTok) then
            Editable.GetArray(OriginalTok).Get(Position, Token)
        else
            if not Editable.GetObject(OriginalsTok).Get(Format(Position, 0, 9), Token) then
                Editable.GetArray(LinesTok).Get(Position, Token);
        exit(Token.AsObject());
    end;

    local procedure GetOriginalLines(Editable: JsonObject) Result: JsonArray
    var
        Position: Integer;
    begin
        if Editable.Contains(OriginalTok) then
            exit(Editable.GetArray(OriginalTok).Clone().AsArray());
        for Position := 0 to Editable.GetArray(LinesTok).Count() - 1 do
            Result.Add(GetOriginalLine(Editable, Position).Clone());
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
        SetTotalName(GetSetting(Editable, TotalPropertyTok));
        GetProperties(Editable, Properties);
        Original := GetOriginalLine(Editable, Position).Clone();
        Editable.GetArray(LinesTok).Get(Position, Line);
        if not Editable.Contains(OriginalTok) then
            if not Editable.GetObject(OriginalsTok).Contains(Format(Position, 0, 9)) then
                Editable.GetObject(OriginalsTok).Add(Format(Position, 0, 9), Original.Clone());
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

    /// <summary>The property that is summed; an empty original of it then takes only a number.</summary>
    internal procedure SetTotalName(NewName: Text)
    begin
        TotalName := NewName;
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
        Number: Decimal;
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
        // The property that is summed takes only a number, also where the original is empty.
        if (OriginalKind = 'null') and (Name = TotalName) and (Kind <> 'number') then
            exit(NeedNumberTxt);
        if (Kind = 'number') and (Name = TotalName) then
            if not ReadAmount(Value, Number) then
                exit(NumberTooLargeTxt);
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
        Result.Add(OriginalTok, MaskLines(GetOriginalLines(Editable)));
        Result.Add(LinesTok, MaskLines(Editable.GetArray(LinesTok)));
        Result.Add(MayRemoveTok, GetFlag(Editable, MayRemoveTok));
        Result.Add(ShownTok, GetShownArray(Editable));
        Result.Add(TotalPropertyTok, GetSetting(Editable, TotalPropertyTok));
        Result.Add(TotalByTok, GetSetting(Editable, TotalByTok));
        Result.Add(RemovedTok, GetRemovedArray(Editable));
    end;

    local procedure GetShownArray(Editable: JsonObject) Result: JsonArray
    begin
        if Editable.Contains(ShownTok) then
            Result := Editable.GetArray(ShownTok).Clone().AsArray();
    end;

    local procedure GetRemovedArray(Editable: JsonObject) Result: JsonArray
    var
        Out: Dictionary of [Integer, Boolean];
        Position: Integer;
    begin
        GetRemovedPositions(Editable, Out);
        foreach Position in Out.Keys() do
            Result.Add(Position);
    end;

    /// <summary>The sum of one number property over the lines that are not removed, per value of the group property.</summary>
    /// <param name="Lines">All lines.</param>
    /// <param name="Out">The positions, from 0, of removed lines.</param>
    /// <param name="SumName">The property that is summed.</param>
    /// <param name="GroupName">The property to group by; empty for one total.</param>
    /// <param name="Totals">Receives the total of each group, in the order the groups appear.</param>
    internal procedure SumLines(Lines: JsonArray; Out: Dictionary of [Integer, Boolean]; SumName: Text; GroupName: Text; var Totals: Dictionary of [Text, Decimal])
    var
        FirstPositions: Dictionary of [Text, Integer];
    begin
        SumLinesWithPositions(Lines, Out, SumName, GroupName, Totals, FirstPositions);
    end;

    local procedure SumLinesWithPositions(Lines: JsonArray; Out: Dictionary of [Integer, Boolean]; SumName: Text; GroupName: Text; var Totals: Dictionary of [Text, Decimal]; var FirstPositions: Dictionary of [Text, Integer])
    var
        Line: JsonToken;
        Value: JsonToken;
        GroupText: Text;
        Number: Decimal;
        Position: Integer;
    begin
        Clear(Totals);
        Clear(FirstPositions);
        Position := 0;
        foreach Line in Lines do begin
            if not Out.ContainsKey(Position) then begin
                GroupText := '';
                if GroupName <> '' then
                    GroupText := ToCellText(Line.AsObject(), GroupName);
                Number := 0;
                if Line.AsObject().Get(SumName, Value) then
                    // Every number here was checked when the run stopped and at each change, so missing and null alone count as 0.
                    if GetKind(Value) = 'number' then
                        Number := Value.AsValue().AsDecimal();
                if Totals.ContainsKey(GroupText) then
                    Totals.Set(GroupText, Totals.Get(GroupText) + Number)
                else begin
                    Totals.Add(GroupText, Number);
                    FirstPositions.Add(GroupText, Position);
                end;
            end;
            Position += 1;
        end;
    end;

    /// <summary>Raises an error when the numbers of the summed property cannot be added up after one of them changes.</summary>
    /// <param name="Lines">All current lines, before the change.</param>
    /// <param name="Position">The position, from 0, of the line that changes.</param>
    /// <param name="NewValue">The new number of that line.</param>
    internal procedure CheckNewTotal(Lines: JsonArray; Position: Integer; NewValue: JsonToken)
    begin
        if not CanAddUp(Lines, TotalName, Position, NewValue.AsValue().AsDecimal()) then
            Error(NewSumTooLargeErr, TotalName);
    end;

    // Adds the sizes without the signs: when that sum fits, so does every total, whatever lines are removed.
    local procedure CanAddUp(Lines: JsonArray; SumName: Text; ChangedPosition: Integer; ChangedNumber: Decimal): Boolean
    var
        Line: JsonToken;
        Value: JsonToken;
        Number: Decimal;
        Sum: Decimal;
        Position: Integer;
    begin
        Position := 0;
        Sum := Abs(ChangedNumber);
        foreach Line in Lines do begin
            if Position <> ChangedPosition then
                if Line.AsObject().Get(SumName, Value) then
                    if GetKind(Value) = 'number' then begin
                        if not ReadAmount(Value, Number) then
                            exit(false);
                        Sum += Abs(Number);
                        if Sum > MaxAmount() then
                            exit(false);
                    end;
            Position += 1;
        end;
        exit(Sum <= MaxAmount());
    end;

    local procedure ReadAmount(Value: JsonToken; var Number: Decimal): Boolean
    begin
        if not TryReadNumber(Value, Number) then
            exit(false);
        exit((Number <= MaxAmount()) and (Number >= -MaxAmount()));
    end;

    // The largest number that Business Central can show; Format raises an error above it.
    local procedure MaxAmount(): Decimal
    begin
        exit(999999999999999.99);
    end;

    local procedure GetTotals(Editable: JsonObject; Skip: Integer; Take: Integer; var Count: Integer) Result: JsonArray
    var
        Totals: Dictionary of [Text, Decimal];
        FirstPositions: Dictionary of [Text, Integer];
        Out: Dictionary of [Integer, Boolean];
        Total: JsonObject;
        GroupText: Text;
        Position: Integer;
    begin
        Count := 0;
        if GetSetting(Editable, TotalPropertyTok) = '' then
            exit;
        GetRemovedPositions(Editable, Out);
        SumLinesWithPositions(Editable.GetArray(LinesTok), Out, GetSetting(Editable, TotalPropertyTok), GetSetting(Editable, TotalByTok), Totals, FirstPositions);
        Count := Totals.Count();
        Position := 0;
        foreach GroupText in Totals.Keys() do begin
            if (Position >= Skip) and (Result.Count() < Take) then begin
                Clear(Total);
                if GetSetting(Editable, TotalByTok) <> '' then begin
                    // Group on the complete masked text; shorten only the serialized label.
                    Total.Add('by', CopyStr(GroupText, 1, 250));
                    if StrLen(GroupText) > 250 then begin
                        Total.Add('byCut', true);
                        Total.Add('linePosition', FirstPositions.Get(GroupText));
                    end;
                end;
                Total.Add('total', Totals.Get(GroupText));
                Result.Add(Total);
            end;
            Position += 1;
        end;
    end;

    /// <summary>Pages complete group sums independently of editable lines. Version identifies the saved list.</summary>
    /// <param name="State">The saved state of the run.</param>
    /// <param name="Skip">Groups to skip, from zero.</param>
    /// <param name="Take">Groups to return.</param>
    internal procedure GetTotalsPage(State: JsonObject; Skip: Integer; Take: Integer) Result: JsonObject
    var
        Editable: JsonObject;
        Groups: JsonArray;
        Count: Integer;
    begin
        Editable := State.GetObject(EditableTok);
        Groups := GetTotals(Editable, Skip, Take, Count);
        Result.Add('version', Editable.GetInteger(VersionTok));
        Result.Add('total', Count);
        Result.Add('skip', Skip);
        Result.Add('take', Take);
        Result.Add('returned', Groups.Count());
        Result.Add('groups', Groups);
    end;

    /// <summary>
    /// A value as the user reads it: a number and true/false in the user's regional format, and an object or a list as JSON
    /// with its secret-like properties masked, as in the lines.
    /// </summary>
    /// <param name="Line">The line.</param>
    /// <param name="Name">The property.</param>
    internal procedure ToCellText(Line: JsonObject; Name: Text) Result: Text
    var
        LogMgt: Codeunit "Playbook Log Mgt ori";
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
        if not Token.IsValue() then
            exit(LogMgt.MaskSecrets(Result));
        // A number that Business Central cannot show is shown as it is written in the list.
        if ReadAmount(Token, Number) then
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
        Kind: Text;
    begin
        Kind := GetValueKind(OriginalLine, Name);
        if (Kind = 'null') and (Name = TotalName) then
            Kind := 'number';
        case Kind of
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
        Totals: JsonArray;
        TotalsCount: Integer;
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
        Result.Add(MayRemoveTok, GetFlag(Editable, MayRemoveTok));
        Result.Add(ShownTok, GetShownArray(Editable));
        Result.Add('removedCount', GetRemovedCount(Editable));
        Result.Add('remaining', GetRemaining(Editable));
        Totals := GetTotals(Editable, 0, 2147483647, TotalsCount);
        Result.Add('totalsCount', TotalsCount);
        Result.Add('totals', Totals);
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
        Result.Add(RemovedTok, GetRemovedEntries(Editable, Skip, Last));
    end;

    // The removed lines among the returned ones.
    local procedure GetRemovedEntries(Editable: JsonObject; First: Integer; Last: Integer) Result: JsonArray
    var
        Removed: JsonObject;
        Entry: JsonObject;
        Mark: JsonToken;
        Line: JsonToken;
        Value: JsonToken;
        Position: Integer;
    begin
        if GetRemovedCount(Editable) = 0 then
            exit;
        Removed := Editable.GetObject(RemovedTok);
        for Position := First to Last - 1 do
            if Removed.Get(Format(Position, 0, 9), Mark) then begin
                Editable.GetArray(LinesTok).Get(Position, Line);
                Line.AsObject().Get(Editable.GetText(LineKeyTok), Value);
                Clear(Entry);
                Entry.Add(LineTok, Value.Clone());
                Mark.AsObject().Get('user', Value);
                Entry.Add('removedBy', Value.Clone());
                Mark.AsObject().Get('time', Value);
                Entry.Add('removedAt', Value.Clone());
                Result.Add(Entry);
            end;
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
            Original := GetOriginalLine(Editable, Position).AsToken();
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
        Content.Add(LinesTok, GetOriginalLines(Editable));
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
        if Editable.Contains(RemovalsTok) then
            Content.Add(RemovalsTok, Editable.GetArray(RemovalsTok).Clone());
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
        Removed: JsonArray;
        Out: Dictionary of [Integer, Boolean];
        Line: JsonToken;
        Token: JsonToken;
        Position: Integer;
        StepKey: Text;
    begin
        if not HasList(State) then
            exit;
        GetRemovedPositions(State.GetObject(EditableTok), Out);
        Position := 0;
        foreach Line in State.GetObject(EditableTok).GetArray(LinesTok) do begin
            if Out.ContainsKey(Position) then
                Removed.Add(Line.Clone())
            else
                Lines.Add(Line.Clone());
            Position += 1;
        end;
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
        if StepData.Contains(RemovedTok) then
            StepData.Remove(RemovedTok);
        StepData.Add(RemovedTok, Removed.Clone());
        WorkspaceData.Add(StepKey, StepData);
        State.Replace('workspace', WorkspaceData);

        Responses := State.GetObject('responses');
        if Responses.Contains(StepKey) then
            Responses.Remove(StepKey);
        Response.Add('status', 'Success');
        Response.Add(DataTok, Lines.Clone());
        Response.Add(RemovedTok, Removed.Clone());
        Responses.Add(StepKey, Response);
        State.Replace('responses', Responses);
        State.Remove(EditableTok);
    end;

    /// <summary>
    /// The new content of the held file: the lines that are left, in order, with the changed values, and everything else as
    /// it was. False when nothing was changed, so that the file stays byte for byte the same.
    /// </summary>
    /// <param name="State">The saved state of the run.</param>
    /// <param name="Root">The parsed file; receives the new content.</param>
    internal procedure ApplyToFile(State: JsonObject; var Root: JsonToken): Boolean
    var
        Editable: JsonObject;
        Out: Dictionary of [Integer, Boolean];
        ListToken: JsonToken;
        Line: JsonToken;
        Saved: JsonToken;
        Value: JsonToken;
        NewList: JsonArray;
        NewLine: JsonObject;
        OriginalLine: JsonObject;
        Properties: List of [Text];
        Name: Text;
        ListName: Text;
        Position: Integer;
        Changed: Boolean;
        LineChanged: Boolean;
    begin
        Editable := State.GetObject(EditableTok);
        GetRemovedPositions(Editable, Out);
        GetProperties(Editable, Properties);
        ListName := GetSetting(Editable, ListNameTok);
        GetList(Root, ListName, ListToken);
        Changed := Out.Count() > 0;
        Position := 0;
        foreach Line in ListToken.AsArray() do begin
            if not Out.ContainsKey(Position) then begin
                OriginalLine := GetOriginalLine(Editable, Position);
                Editable.GetArray(LinesTok).Get(Position, Saved);
                LineChanged := false;
                NewLine := Line.AsObject();
                foreach Name in Properties do
                    if not IsSameInBoth(OriginalLine, Saved.AsObject(), Name) then begin
                        if not LineChanged then
                            NewLine := Line.Clone().AsObject();
                        LineChanged := true;
                        Saved.AsObject().Get(Name, Value);
                        if NewLine.Contains(Name) then
                            NewLine.Replace(Name, Value.Clone())
                        else
                            NewLine.Add(Name, Value.Clone());
                    end;
                Changed := Changed or LineChanged;
                NewList.Add(NewLine);
            end;
            Position += 1;
        end;
        if not Changed then
            exit(false);
        if ListName = '' then
            Root := NewList.AsToken()
        else
            Root.AsObject().Replace(ListName, NewList);
        exit(true);
    end;

    /// <summary>The staging id of the editable file; false when the list is in the workspace.</summary>
    internal procedure GetFileId(State: JsonObject; var FileId: Guid): Boolean
    begin
        Clear(FileId);
        if not HasList(State) then
            exit(false);
        exit(Evaluate(FileId, GetSetting(State.GetObject(EditableTok), FileTok)));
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
        // Lines are never added or moved, and a removed line keeps its position, so a position is the same in both states.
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
