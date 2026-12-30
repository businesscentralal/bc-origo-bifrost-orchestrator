namespace Origo.Bifrost.Orchestrator;

using Microsoft.Foundation.Reporting;
using Origo.Bifrost;

/// <summary>
/// The work of the guide Set Up Event. It finds the lines that are missing, and OnRun makes them all or none of them: call it with
/// Codeunit.Run, so that an error rolls everything back. It must never commit.
/// </summary>
codeunit 10035125 "Playbook Event Guide ori"
{
    Access = Internal;

    trigger OnRun()
    begin
        MakeEverything();
    end;

    var
        TempNewLine: Record "Playbook Event ori" temporary;
        TempExistingLine: Record "Playbook Event ori" temporary;
        Choice: Record "Playbook Event ori";
        NewDocuments: Dictionary of [Code[20], Enum "Playbook Sent Document ori"];
        ChosenDocuments: List of [Enum "Playbook Sent Document ori"];
        ProfileCode: Code[20];
        ProfileDescription: Text[100];
        MakeProfile: Boolean;
        TurnOn: Boolean;
        CodeTok: Label '%1-%2', Locked = true;
        DescriptionTok: Label '%1 - %2', Locked = true;
        LineTok: Label '%1: %2', Locked = true;
        DocumentSentLbl: Label 'When a sales or purchase document is sent', Comment = 'is-IS=Þegar sölu- eða innkaupaskjal er sent';
        AllDocumentsLbl: Label 'All documents', Comment = 'is-IS=Öll skjöl';
        LineOnLbl: Label '%1: %2 (turned on)', Comment = '%1 = line code, %2 = line description|is-IS=%1: %2 (kveikt)';
        LineOffLbl: Label '%1: %2 (turned off)', Comment = '%1 = line code, %2 = line description|is-IS=%1: %2 (slökkt)';
        NothingMissingLbl: Label 'The lines you chose already exist, so there is nothing to make.', Comment = 'is-IS=Línurnar sem þú valdir eru þegar til og því er ekkert að búa til.';
        SingleLinesLbl: Label 'There are already lines for single documents. A line for all documents would start the playbook twice for them. Go back and choose the remaining documents instead.', Comment = 'is-IS=Línur fyrir einstök skjöl eru þegar til. Lína fyrir öll skjöl myndi ræsa keðjuna tvisvar fyrir þau. Farðu til baka og veldu í staðinn skjölin sem eftir eru.';
        TurnOnExistingLbl: Label 'You can turn on a line that is turned off on the page Bifrost Playbook Events.', Comment = 'is-IS=Þú getur kveikt á línu sem slökkt er á á síðunni Keðjuatburðir Bifrastar.';
        NoReadErr: Label 'You do not have permission to read document sending profiles, so you cannot set up an event for sent documents. Ask your administrator for the permission, or go back and choose another event.', Comment = 'is-IS=Þú hefur ekki heimild til að lesa forstillingar skjalasendinga og getur því ekki sett upp atburð fyrir send skjöl. Biddu kerfisstjóra um heimildina eða farðu til baka og veldu annan atburð.';
        NoWriteErr: Label 'You do not have permission to make a document sending profile. Choose an existing one, or ask your administrator to make it.', Comment = 'is-IS=Þú hefur ekki heimild til að búa til forstillingu skjalasendingar. Veldu forstillingu sem er til eða biddu kerfisstjóra um að búa hana til.';
        ProfileExistsErr: Label 'The document sending profile %1 already exists. Enter another code.', Comment = '%1 = profile code|is-IS=Forstilling skjalasendingar %1 er þegar til. Sláðu inn annan kóða.';
        NotPlaybookProfileErr: Label 'The document sending profile %1 does not have the choice Bifröst Playbook in the field Electronic Document. Choose another one, or make a new one.', Comment = '%1 = profile code|is-IS=Forstilling skjalasendingar %1 er ekki með valkostinn Bifröst keðja í reitnum Rafrænt skjal. Veldu aðra eða búðu til nýja.';
        ChangedErr: Label 'The playbook event lines were changed while the guide was open. Go back one step and review the lines again.', Comment = 'is-IS=Keðjuatburðalínunum var breytt á meðan leiðbeiningarnar voru opnar. Farðu til baka um eitt skref og yfirfarðu línurnar aftur.';

    /// <summary>Takes what the user chose and finds which lines are missing. An empty list of documents is all documents.</summary>
    procedure SetChoices(NewChoice: Record "Playbook Event ori"; Documents: List of [Enum "Playbook Sent Document ori"]; NewProfileCode: Code[20]; NewProfileDescription: Text[100]; NewMakeProfile: Boolean)
    begin
        Choice := NewChoice;
        ChosenDocuments := Documents;
        ProfileCode := NewProfileCode;
        ProfileDescription := NewProfileDescription;
        MakeProfile := NewMakeProfile;
        FindLines();
    end;

    /// <summary>Whether Finish turns the new lines on. Only for Document Sent.</summary>
    procedure SetTurnOn(NewTurnOn: Boolean)
    begin
        TurnOn := NewTurnOn;
    end;

    /// <summary>Every event of an installed app, with Document Sent first.</summary>
    procedure FillEvents(var TempEvent: Record "Playbook Event ori" temporary)
    var
        EventMgt: Codeunit "Playbook Event Mgt ori";
        EventType: Enum "Bifrost Event Type ori";
        Ordinal: Integer;
    begin
        TempEvent.Reset();
        TempEvent.DeleteAll(false);
        AddEvent(TempEvent, EventType::"Document Sent ori");
        foreach Ordinal in EventType.Ordinals() do begin
            EventType := Enum::"Bifrost Event Type ori".FromInteger(Ordinal);
            if (EventType <> EventType::"Document Sent ori") and EventMgt.IsEventAvailable(EventType) then
                AddEvent(TempEvent, EventType);
        end;
        TempEvent.FindFirst();
    end;

    local procedure AddEvent(var TempEvent: Record "Playbook Event ori" temporary; EventType: Enum "Bifrost Event Type ori")
    begin
        TempEvent.Init();
        TempEvent.Code := CopyStr(Format(TempEvent.Count() + 1, 0, '<Integer,5><Filler Character,0>'), 1, MaxStrLen(TempEvent.Code));
        TempEvent."Event Type" := EventType;
        TempEvent.Description := CopyStr(EventText(EventType), 1, MaxStrLen(TempEvent.Description));
        TempEvent.Insert(false);
    end;

    /// <summary>The event as the guide shows it.</summary>
    procedure EventText(EventType: Enum "Bifrost Event Type ori"): Text
    begin
        if EventType = EventType::"Document Sent ori" then
            exit(DocumentSentLbl);
        exit(Format(EventType));
    end;

    procedure IsAsyncAllowed(EventType: Enum "Bifrost Event Type ori"): Boolean
    var
        EventMgt: Codeunit "Playbook Event Mgt ori";
    begin
        exit(not EventMgt.IsDocumentCheck(EventType));
    end;

    procedure IsSyncAllowed(EventType: Enum "Bifrost Event Type ori"): Boolean
    var
        BifrostEvent: Interface "Bifrost Event ori";
    begin
        BifrostEvent := EventType;
        exit(BifrostEvent.IsSyncAllowed(''));
    end;

    procedure HasSettings(EventType: Enum "Bifrost Event Type ori"): Boolean
    var
        EventSetup: Interface "Bifrost Event Setup ori";
    begin
        EventSetup := EventType;
        exit(EventSetup.HasSetupPage(''));
    end;

    procedure CanReadProfiles(): Boolean
    var
        Profile: Record "Document Sending Profile";
    begin
        exit(Profile.ReadPermission());
    end;

    procedure NoReadText(): Text
    begin
        exit(NoReadErr);
    end;

    /// <summary>Errors when the user may not read the document sending profiles.</summary>
    procedure CheckMayReadProfiles()
    begin
        if not CanReadProfiles() then
            Error(NoReadErr);
    end;

    /// <summary>Errors when the user may not make a document sending profile.</summary>
    procedure CheckMayMakeProfile()
    var
        Profile: Record "Document Sending Profile";
    begin
        if not Profile.WritePermission() then
            Error(NoWriteErr);
    end;

    /// <summary>Errors when a new profile cannot get the code.</summary>
    procedure CheckNewProfileCode(NewCode: Code[20])
    var
        Profile: Record "Document Sending Profile";
    begin
        if Profile.Get(NewCode) then
            Error(ProfileExistsErr, NewCode);
    end;

    /// <summary>Errors when an existing profile does not exist or does not start a playbook.</summary>
    procedure CheckExistingProfile(ExistingCode: Code[20])
    var
        Profile: Record "Document Sending Profile";
        DocSending: Codeunit "Playbook Doc Sending ori";
    begin
        Profile.Get(ExistingCode);
        if not DocSending.UsesPlaybook(Profile) then
            Error(NotPlaybookProfileErr, ExistingCode);
    end;

    /// <summary>True when at least one line is missing and may be made.</summary>
    procedure CanFinish(): Boolean
    begin
        TempNewLine.Reset();
        exit(not TempNewLine.IsEmpty());
    end;

    /// <summary>Why nothing can be made. Empty when Finish is possible.</summary>
    procedure GetBlockedText() Reason: Text
    begin
        if CanFinish() then
            exit('');
        Reason := NothingMissingLbl;
        if IsAllChosen() and not HasExistingAllLine() then
            Reason := SingleLinesLbl;
        TempExistingLine.Reset();
        TempExistingLine.SetRange(Enabled, false);
        if not TempExistingLine.IsEmpty() then
            Reason += ' ' + TurnOnExistingLbl;
        TempExistingLine.Reset();
    end;

    procedure GetNewLinesText(): Text
    var
        Result: TextBuilder;
    begin
        TempNewLine.Reset();
        if TempNewLine.FindSet() then
            repeat
                Result.AppendLine(StrSubstNo(LineTok, TempNewLine.Code, TempNewLine.Description));
            until TempNewLine.Next() = 0;
        exit(Result.ToText().TrimEnd());
    end;

    procedure GetExistingLinesText(): Text
    var
        Result: TextBuilder;
    begin
        TempExistingLine.Reset();
        if TempExistingLine.FindSet() then
            repeat
                if TempExistingLine.Enabled then
                    Result.AppendLine(StrSubstNo(LineOnLbl, TempExistingLine.Code, TempExistingLine.Description))
                else
                    Result.AppendLine(StrSubstNo(LineOffLbl, TempExistingLine.Code, TempExistingLine.Description));
            until TempExistingLine.Next() = 0;
        exit(Result.ToText().TrimEnd());
    end;

    /// <summary>The first line the guide makes; the only one for every event but Document Sent.</summary>
    procedure GetFirstNewCode(): Code[20]
    begin
        TempNewLine.Reset();
        if TempNewLine.FindFirst() then
            exit(TempNewLine.Code);
    end;

    local procedure IsDocumentSent(): Boolean
    begin
        exit(Choice."Event Type" = Choice."Event Type"::"Document Sent ori");
    end;

    local procedure IsAllChosen(): Boolean
    begin
        exit(IsDocumentSent() and (ChosenDocuments.Count() = 0));
    end;

    local procedure FindLines()
    begin
        TempNewLine.Reset();
        TempNewLine.DeleteAll(false);
        TempExistingLine.Reset();
        TempExistingLine.DeleteAll(false);
        Clear(NewDocuments);
        if IsDocumentSent() then
            FindDocumentLines()
        else
            FindOtherLines();
    end;

    local procedure FindDocumentLines()
    var
        Line: Record "Playbook Event ori";
        Settings: Record "Playbook Event Doc ori";
        Existing: List of [Enum "Playbook Sent Document ori"];
        Document: Enum "Playbook Sent Document ori";
    begin
        FilterSameLines(Line);
        if Line.FindSet() then
            repeat
                if Settings.Get(Line.Code) then
                    if (Settings."Sending Profile Code" = ProfileCode) and
                       (IsAllChosen() or (Settings.Document = Settings.Document::None) or ChosenDocuments.Contains(Settings.Document))
                    then begin
                        AddExisting(Line);
                        Existing.Add(Settings.Document);
                    end;
            until Line.Next() = 0;
        // A line for all documents and a line for one of them would both start the playbook.
        if Existing.Contains(Document::None) then
            exit;
        if IsAllChosen() then begin
            if Existing.Count() = 0 then
                AddNewDocument(Document::None);
            exit;
        end;
        foreach Document in ChosenDocuments do
            if not Existing.Contains(Document) then
                AddNewDocument(Document);
    end;

    /// <summary>An event with settings can have several lines for one playbook, for example one for each table.</summary>
    local procedure FindOtherLines()
    var
        Line: Record "Playbook Event ori";
        Exists: Boolean;
    begin
        FilterSameLines(Line);
        if Line.FindSet() then
            repeat
                AddExisting(Line);
                if Line."Table View" = '' then
                    Exists := true;
            until Line.Next() = 0;
        if HasSettings(Choice."Event Type") or not Exists then
            AddNew(Format(Choice."Event Type"));
    end;

    local procedure FilterSameLines(var Line: Record "Playbook Event ori")
    begin
        Line.SetRange("Event Type", Choice."Event Type");
        Line.SetRange("Playbook Code", Choice."Playbook Code");
    end;

    local procedure HasExistingAllLine(): Boolean
    var
        Settings: Record "Playbook Event Doc ori";
    begin
        TempExistingLine.Reset();
        if TempExistingLine.FindSet() then
            repeat
                if Settings.Get(TempExistingLine.Code) then
                    if Settings.Document = Settings.Document::None then
                        exit(true);
            until TempExistingLine.Next() = 0;
        exit(false);
    end;

    local procedure AddExisting(Line: Record "Playbook Event ori")
    begin
        TempExistingLine := Line;
        TempExistingLine.Insert(false);
    end;

    local procedure AddNewDocument(Document: Enum "Playbook Sent Document ori")
    var
        DocumentText: Text;
    begin
        DocumentText := AllDocumentsLbl;
        if Document <> Document::None then
            DocumentText := Format(Document);
        NewDocuments.Add(AddNew(DocumentText), Document);
    end;

    local procedure AddNew(What: Text): Code[20]
    begin
        TempNewLine := Choice;
        TempNewLine.Code := NextCode();
        TempNewLine.Description := CopyStr(StrSubstNo(DescriptionTok, What, Choice."Playbook Code"), 1, MaxStrLen(TempNewLine.Description));
        TempNewLine.Enabled := false;
        TempNewLine.Insert(false);
        exit(TempNewLine.Code);
    end;

    /// <summary>The playbook code, shortened when it is long, and the first number that is free.</summary>
    local procedure NextCode() NewCode: Code[20]
    var
        Line: Record "Playbook Event ori";
        Number: Integer;
        NumberText: Text;
    begin
        repeat
            Number += 1;
            NumberText := Format(Number, 0, '<Integer>').PadLeft(3, '0');
            NewCode := CopyStr(StrSubstNo(CodeTok, CopyStr(Choice."Playbook Code", 1, MaxStrLen(NewCode) - 1 - StrLen(NumberText)).TrimEnd(), NumberText), 1, MaxStrLen(NewCode));
        until not Line.Get(NewCode) and not TempNewLine.Get(NewCode);
    end;

    local procedure MakeEverything()
    var
        Reviewed: Text;
    begin
        Reviewed := GetNewLinesText();
        FindLines();
        if (Reviewed = '') or (Reviewed <> GetNewLinesText()) then
            Error(ChangedErr);
        if IsDocumentSent() then begin
            CheckMayReadProfiles();
            if MakeProfile then
                InsertProfile()
            else
                CheckExistingProfile(ProfileCode);
        end;
        InsertLines();
        // The settings of the other events are still empty, so those lines are not checked and stay off.
        if IsDocumentSent() then
            CheckLines();
    end;

    local procedure InsertProfile()
    var
        Profile: Record "Document Sending Profile";
    begin
        CheckMayMakeProfile();
        CheckNewProfileCode(ProfileCode);
        Profile.Init();
        Profile.Validate(Code, ProfileCode);
        Profile.Validate(Description, ProfileDescription);
        Profile.Validate(Printer, Profile.Printer::No);
        Profile.Validate("E-Mail", Profile."E-Mail"::No);
        Profile.Validate(Disk, Profile.Disk::No);
        Profile.Validate("Electronic Document", Profile."Electronic Document"::"Bifrost Playbook ori");
        Profile.Insert(true);
        if not Profile.Default then
            exit;
        // Business Central makes the first profile the default. Every customer and vendor without a profile would then start the playbook.
        // Validate refuses to remove the default, so the field is set directly.
        Profile.Default := false;
        Profile.Modify(true);
    end;

    local procedure InsertLines()
    var
        Line: Record "Playbook Event ori";
        DocSent: Codeunit "Playbook Doc Sent ori";
        EventSetup: Interface "Bifrost Event Setup ori";
        Document: Enum "Playbook Sent Document ori";
        Settings: JsonObject;
    begin
        TempNewLine.Reset();
        TempNewLine.FindSet();
        repeat
            Line := TempNewLine;
            Line.Insert(true);
            if NewDocuments.Get(Line.Code, Document) then begin
                Clear(Settings);
                Settings.Add('document', DocSent.DocumentName(Document));
                Settings.Add('sendingProfile', ProfileCode);
                EventSetup := Line."Event Type";
                EventSetup.SetSettings(Line.Code, Settings);
            end;
        until TempNewLine.Next() = 0;
    end;

    local procedure CheckLines()
    var
        Line: Record "Playbook Event ori";
        EventMgt: Codeunit "Playbook Event Mgt ori";
    begin
        TempNewLine.Reset();
        TempNewLine.FindSet();
        repeat
            Line.Get(TempNewLine.Code);
            if TurnOn then begin
                Line.Validate(Enabled, true);
                Line.Modify(true);
            end else
                EventMgt.CheckLine(Line);
        until TempNewLine.Next() = 0;
    end;
}
