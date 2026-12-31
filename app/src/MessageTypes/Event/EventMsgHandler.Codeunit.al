namespace Origo.Bifrost.Orchestrator;

using Microsoft.Purchases.Document;
using Microsoft.Sales.Document;
using Origo.Bifrost;
using System.Automation;
using System.Reflection;

/// <summary>
/// Executes Orchestrator.Event.* and Orchestrator.EventSetup.*. Set writes the same tables as the pages, so the same
/// triggers check the line; it never enables and never deletes a line. Preview builds the request with the code of a real run
/// and writes nothing.
/// </summary>
codeunit 10035111 "Event Msg Handler ori"
{
    Access = Internal;
    InherentPermissions = X;
    InherentEntitlements = X;

    var
        EventMgt: Codeunit "Playbook Event Mgt ori";
        RecordEvents: Codeunit "Record Events ori";
        DataTok: Label 'data.', Locked = true;
        SettingsTok: Label 'data.settings.', Locked = true;
        ParametersPathTok: Label 'data.parameters.', Locked = true;
        WebhookPathTok: Label 'data.webhook.', Locked = true;
        TextExpectedLbl: Label 'a text of at most %1 characters', Comment = '%1 = length|is-IS=texti, mest %1 stafir';
        BooleanExpectedLbl: Label 'true or false', Comment = 'is-IS=true eða false';
        NumberExpectedLbl: Label 'a whole number from %1 to %2', Comment = '%1 = minimum, %2 = maximum|is-IS=heil tala frá %1 til %2';
        ObjectExpectedLbl: Label 'a JSON object', Comment = 'is-IS=JSON-hlutur';
        ListExpectedLbl: Label 'a JSON list of objects', Comment = 'is-IS=JSON-listi af hlutum';
        FieldListExpectedLbl: Label 'a JSON list of field numbers', Comment = 'is-IS=JSON-listi af svæðanúmerum';
        CorrectNextLbl: Label 'Correct %1 and send the call again. Nothing was saved.', Comment = '%1 = parameter|is-IS=Lagfærðu %1 og sendu kallið aftur. Ekkert var vistað.';
        NoSettingsNextLbl: Label 'Send the call again without data.settings.', Comment = 'is-IS=Sendu kallið aftur án data.settings.';
        WebhookTok: Label 'webhook', Locked = true;
        DocumentSentTok: Label 'documentSent', Locked = true;
        PostedTok: Label 'postedDocument', Locked = true;
        ReleaseTok: Label 'releasedAndReopened', Locked = true;
        ApprovalTok: Label 'approval', Locked = true;
        RecordTok: Label 'recordChange', Locked = true;
        CheckTok: Label 'documentCheck', Locked = true;
        OtherTok: Label 'other', Locked = true;
        CreatedMethodTok: Label 'createdRecords', Locked = true;
        SetKeysTok: Label 'code,description,event,playbookCode,runMode,tableView,sendParametersOnly,delaySeconds,ifCheckCannotRun,enabled,parameters,settings,expectedCount', Locked = true;
        NoPlaybookErr: Label 'The playbook %1 does not exist.', Comment = '%1 = playbook code|is-IS=Keðjan %1 er ekki til.';
        CreatePlaybookNextLbl: Label 'Create the playbook first.', Comment = 'is-IS=Stofnaðu keðjuna fyrst.';
        MissingCodeErr: Label 'Send the code of the event line in data.code.', Comment = 'is-IS=Sendu kóða atburðalínunnar í data.code.';
        CodeTooLongErr: Label 'The code of an event line has at most 20 characters.', Comment = 'is-IS=Kóði atburðalínu er mest 20 stafir.';
        NoLineErr: Label 'There is no event line with the code %1.', Comment = '%1 = code|is-IS=Engin atburðalína hefur kóðann %1.';
        ListNextLbl: Label 'Use Orchestrator.EventSetup.Get without data to list the lines.', Comment = 'is-IS=Notaðu Orchestrator.EventSetup.Get án gagna til að lista línurnar.';
        EnableRefusedErr: Label 'An event line cannot be turned on through a message. A person turns it on.', Comment = 'is-IS=Ekki er hægt að virkja atburðalínu með skeyti. Notandi virkjar hana.';
        EnableNextLbl: Label 'Ask the user to open Bifrost Playbook Events (from Bifrost Playbooks, action Playbook Events), check line %1 and turn on Enabled.', Comment = '%1 = code|is-IS=Biddu notandann að opna Keðjuatburði Bifrastar (frá Bifröst keðjum, aðgerðin Keðjuatburðir), yfirfara línu %1 og haka við Virk.';
        EnableRefusedNextLbl: Label 'Send the call again without enabled. Then ask the user to open Bifrost Playbook Events (from Bifrost Playbooks, action Playbook Events), check line %1 and turn on Enabled.', Comment = '%1 = code|is-IS=Sendu kallið aftur án enabled. Biddu svo notandann að opna Keðjuatburði Bifrastar (frá Bifröst keðjum, aðgerðin Keðjuatburðir), yfirfara línu %1 og haka við Virk.';
        NotEnableNextLbl: Label 'Line %1 cannot be turned on yet. Correct the problem with Orchestrator.EventSetup.Set first.', Comment = '%1 = code|is-IS=Ekki er enn hægt að virkja línu %1. Lagaðu vandamálið fyrst með Orchestrator.EventSetup.Set.';
        NoWriteErr: Label 'You do not have permission to set up playbook events.', Comment = 'is-IS=Þú hefur ekki heimild til að setja upp keðjuatburði.';
        NoReadErr: Label 'You do not have permission to read the setup of playbook events.', Comment = 'is-IS=Þú hefur ekki heimild til að lesa uppsetningu keðjuatburða.';
        AdminNextLbl: Label 'Ask an administrator for the permission set Bifrost Event Admin.', Comment = 'is-IS=Biddu kerfisstjóra um heimildasafnið Bifröst atburðastjórnandi.';
        UnknownKeyErr: Label 'Unknown property %1.', Comment = '%1 = name|is-IS=Óþekktur eiginleiki %1.';
        ListedPropertiesNextLbl: Label 'Send only the listed properties.', Comment = 'is-IS=Sendu aðeins eiginleikana sem eru taldir upp.';
        NotTextErr: Label 'The property %1 must be a text of at most %2 characters.', Comment = '%1 = name, %2 = length|is-IS=Eiginleikinn %1 þarf að vera texti, mest %2 stafir.';
        NotBooleanErr: Label 'The property %1 must be true or false.', Comment = '%1 = name|is-IS=Eiginleikinn %1 þarf að vera true eða false.';
        NotNumberErr: Label 'The property %1 must be a whole number from %2 to %3.', Comment = '%1 = name, %2 = minimum, %3 = maximum|is-IS=Eiginleikinn %1 þarf að vera heil tala frá %2 til %3.';
        NotChoiceErr: Label 'The value %1 of %2 is not allowed. Allowed: %3.', Comment = '%1 = value, %2 = property, %3 = allowed values|is-IS=Gildið %1 í %2 er ekki leyft. Leyfð gildi: %3.';
        NotObjectErr: Label 'The property %1 must be a JSON object.', Comment = '%1 = name|is-IS=Eiginleikinn %1 þarf að vera JSON-hlutur.';
        NotListErr: Label 'The property %1 must be a JSON list of objects.', Comment = '%1 = name|is-IS=Eiginleikinn %1 þarf að vera JSON-listi af hlutum.';
        NotFieldListErr: Label 'The property %1 must be a JSON list of field numbers.', Comment = '%1 = name|is-IS=Eiginleikinn %1 þarf að vera JSON-listi af svæðanúmerum.';
        NoSettingsErr: Label 'The event of line %1 has no settings.', Comment = '%1 = code|is-IS=Atburður línu %1 hefur engar stillingar.';
        ChoosePlaybookErr: Label 'Line %1 has no playbook, so there is no request to show.', Comment = '%1 = code|is-IS=Lína %1 hefur enga keðju svo ekkert kall er til að sýna.';
        ChoosePlaybookNextLbl: Label 'Send an existing playbook in data.playbookCode with Orchestrator.EventSetup.Set.', Comment = 'is-IS=Sendu keðju sem er til í data.playbookCode með Orchestrator.EventSetup.Set.';
        NoEventErr: Label 'Line %1 has no event, or the app that owns it is not installed.', Comment = '%1 = code|is-IS=Lína %1 hefur engan atburð eða appið sem á hann er ekki uppsett.';
        NoWebhookErr: Label 'A preview of a webhook needs the webhook in data.webhook, with source, type, headers and body.', Comment = 'is-IS=Forskoðun vefkróks þarf vefkrókinn í data.webhook, með source, type, headers og body.';
        NoTableReadErr: Label 'You do not have permission to read the table %1.', Comment = '%1 = table caption|is-IS=Þú hefur ekki heimild til að lesa töfluna %1.';
        NoMatchLbl: Label 'No record matches the line now, so there is no request to show.', Comment = 'is-IS=Engin færsla passar við línuna núna svo ekkert kall er til að sýna.';
        NoWebhookMatchLbl: Label 'The webhook does not match the settings of the line, so there is no request to show.', Comment = 'is-IS=Vefkrókurinn passar ekki við stillingar línunnar svo ekkert kall er til að sýna.';
        NoSetupLbl: Label 'The settings of the line are not complete, so there is no sample record.', Comment = 'is-IS=Stillingar línunnar eru ekki fullgerðar svo engin sýnifærsla er til.';
        NoAppSampleLbl: Label 'The app that owns the event gave no sample that matches the line, so there is no request to show.', Comment = 'is-IS=Appið sem á atburðinn skilaði engu sýnidæmi sem passar við línuna svo ekkert kall er til að sýna.';
        NoHistoryWebhookLbl: Label 'Received webhooks are not kept, so it cannot be counted.', Comment = 'is-IS=Mótteknir vefkrókar eru ekki geymdir svo ekki er hægt að telja þá.';
        NoHistorySentLbl: Label 'No record is kept of each sending, so it cannot be counted.', Comment = 'is-IS=Ekki er haldin skrá um hverja sendingu svo ekki er hægt að telja þær.';
        NoHistoryChangeLbl: Label 'A change, deletion or rename leaves no record with a creation time, so it cannot be counted.', Comment = 'is-IS=Breyting, eyðing eða endurnefning skilur ekki eftir færslu með stofntíma svo ekki er hægt að telja hana.';
        NoHistoryStatusLbl: Label 'A change of status leaves no record with a creation time, so it cannot be counted.', Comment = 'is-IS=Stöðubreyting skilur ekki eftir færslu með stofntíma svo ekki er hægt að telja hana.';
        NoHistoryCheckLbl: Label 'No record is kept of each release or posting attempt, so it cannot be counted.', Comment = 'is-IS=Ekki er haldin skrá um hverja tilraun til útgáfu eða bókunar svo ekki er hægt að telja þær.';
        NoHistoryOtherLbl: Label 'The event belongs to another app, so it cannot be counted.', Comment = 'is-IS=Atburðurinn tilheyrir öðru appi svo ekki er hægt að telja hann.';

    procedure ExecuteList(var Argument: Record "Message Argument ori")
    var
        Events: JsonArray;
        Response: JsonObject;
        Ordinal: Integer;
    begin
        foreach Ordinal in Enum::"Bifrost Event Type ori".Ordinals() do
            if Ordinal <> 0 then
                Events.Add(DescribeEvent(Enum::"Bifrost Event Type ori".FromInteger(Ordinal)));
        Response.Add('status', 'Success');
        Response.Add('count', Events.Count());
        Response.Add('events', Events);
        Argument.SetResponseJson(Response);
    end;

    procedure ExecuteGet(var Argument: Record "Message Argument ori")
    var
        Line: Record "Playbook Event ori";
        Request: JsonObject;
        Response: JsonObject;
        Lines: JsonArray;
    begin
        Request := Argument.GetRequestJson();
        if Request.Contains('code') then begin
            if not GetLine(Argument, Request, Line) then
                exit;
            if Line."Event Type" = Line."Event Type"::"Document Sent ori" then
                if not CanReadSentSettings(Argument) then
                    exit;
            Lines.Add(DescribeLine(Line));
        end else begin
            // The whole list is refused before any line is described, so no line is left out without a word.
            Line.SetRange("Event Type", Line."Event Type"::"Document Sent ori");
            if not Line.IsEmpty() then
                if not CanReadSentSettings(Argument) then
                    exit;
            Line.SetRange("Event Type");
            if Line.FindSet() then
                repeat
                    Lines.Add(DescribeLine(Line));
                until Line.Next() = 0;
        end;
        Response.Add('status', 'Success');
        Response.Add('count', Lines.Count());
        Response.Add('lines', Lines);
        Argument.SetResponseJson(Response);
    end;

    procedure ExecuteSet(var Argument: Record "Message Argument ori")
    var
        Line: Record "Playbook Event ori";
        Playbook: Record "Playbook ori";
        Request: JsonObject;
        Response: JsonObject;
        Token: JsonToken;
        LineCode: Text;
        Name: Text;
        PlaybookCode: Text;
        NewEventType: Enum "Bifrost Event Type ori";
        HasEvent: Boolean;
        IsNew: Boolean;
        Problem: Text;
    begin
        Request := Argument.GetRequestJson();
        // Every value the type checks itself is read and refused before the first write.
        if not Line.WritePermission() then begin
            Argument.RespondWithError("Bifrost Error Code ori"::PermissionDenied, NoWriteErr, 'data.code', '', '', AdminNextLbl);
            exit;
        end;
        if not GetCode(Argument, Request, LineCode) then
            exit;
        foreach Name in Request.Keys() do
            if not SetKeysTok.Split(',').Contains(Name) then begin
                Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameter, StrSubstNo(UnknownKeyErr, Name), Name, '', SetKeysTok, ListedPropertiesNextLbl);
                exit;
            end;
        if Request.Get('enabled', Token) then
            if ReadBoolean(Argument, Request, DataTok, 'enabled') then begin
                Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, EnableRefusedErr, 'data.enabled', 'true', 'false', StrSubstNo(EnableRefusedNextLbl, LineCode));
                exit;
            end;
        if Request.Contains('event') then begin
            NewEventType := ParseEvent(Argument, ReadText(Argument, Request, DataTok, 'event', 100));
            HasEvent := true;
        end;
        if Request.Contains('playbookCode') then begin
            PlaybookCode := ReadText(Argument, Request, DataTok, 'playbookCode', MaxStrLen(Line."Playbook Code"));
            if PlaybookCode <> '' then
                if not Playbook.Get(CopyStr(PlaybookCode, 1, MaxStrLen(Playbook.Code))) then begin
                    Argument.RespondWithError("Bifrost Error Code ori"::RecordNotFound, StrSubstNo(NoPlaybookErr, PlaybookCode), 'data.playbookCode', PlaybookCode, '', CreatePlaybookNextLbl);
                    exit;
                end;
        end;

        IsNew := not Line.Get(CopyStr(LineCode, 1, MaxStrLen(Line.Code)));
        if IsNew then
            Line.Init();
        if not HasEvent then
            NewEventType := Line."Event Type";
        CheckValues(Argument, Request, CopyStr(LineCode, 1, MaxStrLen(Line.Code)), NewEventType);

        if IsNew then begin
            Line.Init();
            Line.Code := CopyStr(LineCode, 1, MaxStrLen(Line.Code));
            Line.Insert(true);
        end;
        if HasEvent then
            Line.Validate("Event Type", NewEventType);
        if Request.Contains('description') then
            Line.Validate(Description, CopyStr(ReadText(Argument, Request, DataTok, 'description', MaxStrLen(Line.Description)), 1, MaxStrLen(Line.Description)));
        if Request.Contains('playbookCode') then
            Line.Validate("Playbook Code", CopyStr(PlaybookCode, 1, MaxStrLen(Line."Playbook Code")));
        // Saved before the settings: a changed event removes the settings of the old one when the line is saved.
        Line.Modify(true);

        if Request.Contains('settings') then
            SetSettings(Argument, Line, ReadObject(Argument, Request, DataTok, 'settings'));
        Line.Get(Line.Code);
        // Another app keeps its settings in its own tables, so nothing else turns the line off when they change.
        if Request.Contains('settings') and (GroupOf(Line."Event Type") = OtherTok) then
            Line.Validate(Enabled, false);
        if Request.Contains('tableView') then
            Line.Validate("Table View", CopyStr(ReadText(Argument, Request, DataTok, 'tableView', MaxStrLen(Line."Table View")), 1, MaxStrLen(Line."Table View")));
        if Request.Contains('runMode') then
            Line.Validate("Run Mode", ParseRunMode(Argument, ReadText(Argument, Request, DataTok, 'runMode', 20)));
        if Request.Contains('ifCheckCannotRun') then
            Line.Validate("If Check Cannot Run", ParseNoAnswer(Argument, ReadText(Argument, Request, DataTok, 'ifCheckCannotRun', 20)));
        if Request.Contains('delaySeconds') then
            Line.Validate("Delay Seconds", ReadNumber(Argument, Request, DataTok, 'delaySeconds', 0, 86400));
        if Request.Contains('sendParametersOnly') then
            Line.Validate("Send Parameters Only", ReadBoolean(Argument, Request, DataTok, 'sendParametersOnly'));
        if Request.Contains('enabled') then
            Line.Validate(Enabled, false);
        Line.Modify(true);
        if Request.Contains('parameters') then
            SetParameters(Argument, Line, Request);
        Line.Get(Line.Code);

        Problem := CheckProblem(Line);
        Response.Add('status', 'Success');
        Response.Add('created', IsNew);
        Response.Add('line', DescribeLine(Line));
        if not Line.Enabled then
            if Problem = '' then
                Response.Add('nextStep', StrSubstNo(EnableNextLbl, Line.Code))
            else
                Response.Add('nextStep', StrSubstNo(NotEnableNextLbl, Line.Code));
        Argument.SetResponseJson(Response);
    end;

    procedure ExecutePreview(var Argument: Record "Message Argument ori")
    var
        Line: Record "Playbook Event ori";
        EventCheck: Codeunit "Playbook Event Check ori";
        MainRecord: RecordRef;
        Values: JsonObject;
        Request: JsonObject;
        Response: JsonObject;
        RequestText: Text;
        Envelope: Text;
        Note: Text;
        Reason: Text;
        Tables: List of [Integer];
        SampleTableNo: Integer;
        Days: Integer;
        TableNo: Integer;
        Matches: Boolean;
        HasSample: Boolean;
        IsWebhook: Boolean;
        SampleRequest: JsonToken;
        BifrostEvent: Interface "Bifrost Event ori";
    begin
        Request := Argument.GetRequestJson();
        if not GetLine(Argument, Request, Line) then
            exit;
        if not EventMgt.IsEventAvailable(Line."Event Type") then begin
            Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, StrSubstNo(NoEventErr, Line.Code), 'data.code', Line.Code, '', '');
            exit;
        end;
        if Line."Playbook Code" = '' then begin
            Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, StrSubstNo(ChoosePlaybookErr, Line.Code), 'data.code', Line.Code, '', ChoosePlaybookNextLbl);
            exit;
        end;
        Days := 7;
        if Request.Contains('days') then
            Days := ReadNumber(Argument, Request, DataTok, 'days', 1, 2147483647);

        IsWebhook := Line."Event Type" = Line."Event Type"::"Webhook Received ori";
        BifrostEvent := Line."Event Type";
        TableNo := BifrostEvent.GetMainTableId(Line.Code);
        if IsWebhook then begin
            if not Request.Contains('webhook') then begin
                Argument.RespondWithError("Bifrost Error Code ori"::MissingParameter, NoWebhookErr, 'data.webhook', '', '', '');
                exit;
            end;
            Values := WebhookValues(Argument, ReadObject(Argument, Request, DataTok, 'webhook'));
            HasSample := true;
        end else begin
            Tables := TablesOfLine(Line, TableNo);
            foreach SampleTableNo in Tables do begin
                MainRecord.Open(SampleTableNo);
                if not MainRecord.ReadPermission() then begin
                    Argument.RespondWithError("Bifrost Error Code ori"::PermissionDenied, StrSubstNo(NoTableReadErr, MainRecord.Caption()), 'data.code', Line.Code, '', '');
                    exit;
                end;
                MainRecord.Close();
            end;
            HasSample := GetSample(Line, TableNo, MainRecord, Values);
        end;

        // The same procedure as a real run.
        if HasSample then
            if not EventCheck.TryPrepare(Line, MainRecord, Values, Matches, RequestText, Envelope) then begin
                Argument.RespondWithLastError();
                exit;
            end;

        Response.Add('status', 'Success');
        Response.Add('code', Line.Code);
        Response.Add('event', EventMgt.EventName(Line."Event Type"));
        Response.Add('matches', Matches);
        if Matches then begin
            if SampleRequest.ReadFrom(RequestText) then
                Response.Add('request', SampleRequest)
            else
                Response.Add('request', RequestText);
            Note := EventMgt.SampleNote(Line, MainRecord);
            if Note <> '' then
                Response.Add('note', Note);
            if MainRecord.Number() <> 0 then
                Response.Add('sampleSystemId', Format(MainRecord.Field(MainRecord.SystemIdNo()).Value(), 0, 4).ToLower());
        end else begin
            Reason := NoMatchLbl;
            case GroupOf(Line."Event Type") of
                OtherTok:
                    Reason := NoAppSampleLbl;
                WebhookTok:
                    Reason := NoWebhookMatchLbl;
                else
                    if Tables.Count() = 0 then
                        Reason := NoSetupLbl;
            end;
            Response.Add('reason', Reason);
        end;
        // The number of records that match the filter of the line now.
        if Tables.Count() <> 0 then
            Response.Add('matchingRecords', CountMatching(Line, TableNo));
        Response.Add('history', History(Line, TableNo, Days));
        AddActualRuns(Response, Line, Days);
        Argument.SetResponseJson(Response);
    end;

    /// <summary>The tables the records of the line come from. A sent document can be of several kinds. Empty when the settings are not complete.</summary>
    local procedure TablesOfLine(Line: Record "Playbook Event ori"; TableNo: Integer) Tables: List of [Integer]
    var
        DocSent: Codeunit "Playbook Doc Sent ori";
        Document: Enum "Playbook Sent Document ori";
    begin
        if Line."Event Type" = Line."Event Type"::"Document Sent ori" then begin
            foreach Document in DocSent.GetDocuments(Line.Code) do
                if not Tables.Contains(DocSent.TableOfDocument(Document)) then
                    Tables.Add(DocSent.TableOfDocument(Document));
            exit;
        end;
        if TableNo <> 0 then
            Tables.Add(TableNo);
    end;

    local procedure GetSample(Line: Record "Playbook Event ori"; TableNo: Integer; var MainRecord: RecordRef; var Values: JsonObject): Boolean
    var
        SalesHeader: Record "Sales Header";
        PurchaseHeader: Record "Purchase Header";
        EventValues: Codeunit "Playbook Event Values ori";
        SalesCheck: Codeunit "Sales Doc. Check Event ori";
        PurchaseCheck: Codeunit "Purch. Doc. Check Event ori";
        BifrostEvent: Interface "Bifrost Event ori";
    begin
        // A record event and a sent document choose their own sample, from their settings and the filter.
        // Only the app that owns an event knows its sample and its values.
        if GroupOf(Line."Event Type") in [RecordTok, DocumentSentTok, OtherTok] then begin
            BifrostEvent := Line."Event Type";
            exit(BifrostEvent.GetSample(Line.Code, MainRecord, Values));
        end;
        if TableNo = 0 then
            exit(false);
        OpenFiltered(Line, TableNo, true, MainRecord);
        if not MainRecord.FindLast() then begin
            MainRecord.Close();
            exit(false);
        end;
        if EventMgt.IsDocumentCheck(Line."Event Type") then begin
            if TableNo = Database::"Sales Header" then begin
                MainRecord.SetTable(SalesHeader);
                Values := SalesCheck.GetValues(SalesHeader);
            end else begin
                MainRecord.SetTable(PurchaseHeader);
                Values := PurchaseCheck.GetValues(PurchaseHeader);
            end;
        end else
            Values := EventValues.ValuesOfRecord(Line."Event Type", MainRecord);
        exit(true);
    end;

    /// <summary>The records of the event that the filter of the line accepts. The state filters are in their own filter group.</summary>
    local procedure OpenFiltered(Line: Record "Playbook Event ori"; TableNo: Integer; WithState: Boolean; var MainRecord: RecordRef)
    var
        SalesHeader: Record "Sales Header";
        PurchaseHeader: Record "Purchase Header";
        ApprovalEntry: Record "Approval Entry";
    begin
        MainRecord.Open(TableNo);
        if Line."Table View" <> '' then
            // tableView validated by the caller
            MainRecord.SetView(Line."Table View");
        if not WithState then
            exit;
        MainRecord.FilterGroup(4);
        case Line."Event Type" of
            Line."Event Type"::SalesDocumentReleased:
                MainRecord.Field(SalesHeader.FieldNo(Status)).SetRange(SalesHeader.Status::Released);
            Line."Event Type"::SalesDocumentReopened, Line."Event Type"::SalesDocumentBeforeRelease:
                MainRecord.Field(SalesHeader.FieldNo(Status)).SetRange(SalesHeader.Status::Open);
            // A quote and a blanket order are never posted.
            Line."Event Type"::SalesDocumentBeforePosting:
                MainRecord.Field(SalesHeader.FieldNo("Document Type")).SetFilter('<>%1&<>%2', SalesHeader."Document Type"::Quote, SalesHeader."Document Type"::"Blanket Order");
            Line."Event Type"::PurchaseDocumentBeforePosting:
                MainRecord.Field(PurchaseHeader.FieldNo("Document Type")).SetFilter('<>%1&<>%2', PurchaseHeader."Document Type"::Quote, PurchaseHeader."Document Type"::"Blanket Order");
            Line."Event Type"::PurchaseDocumentReleased:
                MainRecord.Field(PurchaseHeader.FieldNo(Status)).SetRange(PurchaseHeader.Status::Released);
            Line."Event Type"::PurchaseDocumentReopened, Line."Event Type"::PurchaseDocumentBeforeRelease:
                MainRecord.Field(PurchaseHeader.FieldNo(Status)).SetRange(PurchaseHeader.Status::Open);
            Line."Event Type"::ApprovalRequested:
                MainRecord.Field(ApprovalEntry.FieldNo(Status)).SetRange(ApprovalEntry.Status::Open);
            Line."Event Type"::ApprovalApproved:
                MainRecord.Field(ApprovalEntry.FieldNo(Status)).SetRange(ApprovalEntry.Status::Approved);
            Line."Event Type"::ApprovalRejected:
                MainRecord.Field(ApprovalEntry.FieldNo(Status)).SetRange(ApprovalEntry.Status::Rejected);
        end;
        MainRecord.FilterGroup(0);
    end;

    local procedure CountMatching(Line: Record "Playbook Event ori"; TableNo: Integer): Integer
    var
        DocSent: Codeunit "Playbook Doc Sent ori";
        MainRecord: RecordRef;
    begin
        if Line."Event Type" = Line."Event Type"::"Document Sent ori" then
            exit(DocSent.CountDocuments(Line.Code));
        OpenFiltered(Line, TableNo, true, MainRecord);
        exit(MainRecord.Count());
    end;

    local procedure History(Line: Record "Playbook Event ori"; TableNo: Integer; Days: Integer) Result: JsonObject
    var
        MainRecord: RecordRef;
        Reason: Text;
    begin
        Result.Add('days', Days);
        case GroupOf(Line."Event Type") of
            WebhookTok:
                Reason := NoHistoryWebhookLbl;
            DocumentSentTok:
                Reason := NoHistorySentLbl;
            CheckTok:
                Reason := NoHistoryCheckLbl;
            ReleaseTok:
                Reason := NoHistoryStatusLbl;
            ApprovalTok:
                if Line."Event Type" <> Line."Event Type"::ApprovalRequested then
                    Reason := NoHistoryStatusLbl;
            RecordTok:
                if Line."Event Type" <> Line."Event Type"::"RecordInserted ori" then
                    Reason := NoHistoryChangeLbl;
            OtherTok:
                Reason := NoHistoryOtherLbl;
        end;
        if (Reason = '') and (TableNo = 0) then
            Reason := NoSetupLbl;
        Result.Add('available', Reason = '');
        if Reason <> '' then begin
            Result.Add('reason', Reason);
            exit;
        end;
        OpenFiltered(Line, TableNo, false, MainRecord);
        // A hundred years and more means every record.
        if Days < 36500 then begin
            MainRecord.FilterGroup(4);
            MainRecord.Field(MainRecord.SystemCreatedAtNo()).SetFilter('>=%1', Since(Days));
            MainRecord.FilterGroup(0);
        end;
        Result.Add('method', CreatedMethodTok);
        Result.Add('count', MainRecord.Count());
    end;

    local procedure Since(Days: Integer): DateTime
    var
        DayInMilliseconds: BigInteger;
    begin
        DayInMilliseconds := 86400000;
        exit(CurrentDateTime() - DayInMilliseconds * Days);
    end;

    local procedure AddActualRuns(var Response: JsonObject; Line: Record "Playbook Event ori"; Days: Integer)
    var
        Instance: Record "Playbook Instance ori";
    begin
        if not Instance.ReadPermission() then
            exit;
        Instance.SetCurrentKey("Event Setup Code", "Started At");
        Instance.SetRange("Event Setup Code", Line.Code);
        if Days < 36500 then
            Instance.SetFilter("Started At", '>=%1', Since(Days));
        Response.Add('actualRuns', Instance.Count());
    end;

    local procedure WebhookValues(var Argument: Record "Message Argument ori"; Webhook: JsonObject): JsonObject
    var
        WebhookEvent: Codeunit "Webhook Event ori";
        Token: JsonToken;
        HeadersText: Text;
        BodyText: Text;
    begin
        if Webhook.Get('headers', Token) then
            Token.WriteTo(HeadersText);
        // A text body arrives as it is; an object, a list, a number and null as their JSON text.
        if Webhook.Get('body', Token) then begin
            Token.WriteTo(BodyText);
            if BodyText.StartsWith('"') then
                BodyText := Token.AsValue().AsText();
        end;
        // ReadScalar: Orchestrator.Event.Preview has always taken a number or true and false as the text of source and type.
        exit(WebhookEvent.GetValues(ReadScalar(Argument, Webhook, WebhookPathTok, 'source', 250), ReadScalar(Argument, Webhook, WebhookPathTok, 'type', 250), HeadersText, BodyText));
    end;

    local procedure GetCode(var Argument: Record "Message Argument ori"; Request: JsonObject; var LineCode: Text): Boolean
    var
        Line: Record "Playbook Event ori";
        Token: JsonToken;
    begin
        if Request.Get('code', Token) then begin
            if not Token.IsValue() then begin
                // The caller did send a code, so the refusal names its shape and does not call it missing.
                Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameterFormat, StrSubstNo(NotTextErr, 'code', MaxStrLen(Line.Code)), 'data.code', Format(Token), StrSubstNo(TextExpectedLbl, MaxStrLen(Line.Code)), ListNextLbl);
                exit(false);
            end;
            if not Token.AsValue().IsNull() then
                LineCode := UpperCase(Token.AsValue().AsText().Trim());
        end;
        if LineCode = '' then begin
            Argument.RespondWithError("Bifrost Error Code ori"::MissingParameter, MissingCodeErr, 'data.code', '', '', ListNextLbl);
            exit(false);
        end;
        if StrLen(LineCode) > MaxStrLen(Line.Code) then begin
            Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameter, CodeTooLongErr, 'data.code', LineCode, StrSubstNo(TextExpectedLbl, MaxStrLen(Line.Code)), StrSubstNo(CorrectNextLbl, 'data.code'));
            exit(false);
        end;
        exit(true);
    end;

    local procedure GetLine(var Argument: Record "Message Argument ori"; Request: JsonObject; var Line: Record "Playbook Event ori"): Boolean
    var
        LineCode: Text;
    begin
        if not GetCode(Argument, Request, LineCode) then
            exit(false);
        if Line.Get(CopyStr(LineCode, 1, MaxStrLen(Line.Code))) then
            exit(true);
        Argument.RespondWithError("Bifrost Error Code ori"::RecordNotFound, StrSubstNo(NoLineErr, LineCode), 'data.code', LineCode, '', ListNextLbl);
        exit(false);
    end;

    /// <summary>The settings of a Document Sent line are the only part of the event setup that not every user may read.</summary>
    local procedure CanReadSentSettings(var Argument: Record "Message Argument ori"): Boolean
    var
        SentDocument: Record "Playbook Event Doc ori";
    begin
        if SentDocument.ReadPermission() then
            exit(true);
        Argument.RespondWithError("Bifrost Error Code ori"::PermissionDenied, NoReadErr, 'data.code', '', '', AdminNextLbl);
        exit(false);
    end;

    local procedure GroupOf(EventType: Enum "Bifrost Event Type ori"): Text
    begin
        if EventType = EventType::"Webhook Received ori" then
            exit(WebhookTok);
        if EventType = EventType::"Document Sent ori" then
            exit(DocumentSentTok);
        if EventMgt.IsDocumentCheck(EventType) then
            exit(CheckTok);
        if RecordEvents.IsRecordEvent(EventType) then
            exit(RecordTok);
        if EventType in [EventType::SalesDocumentReleased, EventType::SalesDocumentReopened, EventType::PurchaseDocumentReleased, EventType::PurchaseDocumentReopened] then
            exit(ReleaseTok);
        if EventType in [EventType::ApprovalRequested, EventType::ApprovalApproved, EventType::ApprovalRejected] then
            exit(ApprovalTok);
        if EventType in [EventType::SalesInvoicePosted, EventType::SalesCreditMemoPosted, EventType::SalesShipmentPosted, EventType::SalesReturnReceiptPosted,
                         EventType::PurchaseInvoicePosted, EventType::PurchaseCreditMemoPosted, EventType::PurchaseReceiptPosted, EventType::PurchaseReturnShipmentPosted]
        then
            exit(PostedTok);
        // An event of another app.
        exit(OtherTok);
    end;

    local procedure DescribeEvent(EventType: Enum "Bifrost Event Type ori") Result: JsonObject
    var
        TableMetadata: Record "Table Metadata";
        BifrostEvent: Interface "Bifrost Event ori";
        Definitions: JsonArray;
        TableNo: Integer;
    begin
        BifrostEvent := EventType;
        Result.Add('event', EventMgt.EventName(EventType));
        Result.Add('caption', Format(EventType));
        Result.Add('group', GroupOf(EventType));
        Result.Add('syncAllowed', BifrostEvent.IsSyncAllowed(''));
        Result.Add('syncRequired', EventMgt.IsDocumentCheck(EventType));
        TableNo := BifrostEvent.GetMainTableId('');
        if TableNo <> 0 then begin
            Result.Add('tableNo', TableNo);
            if TableMetadata.Get(TableNo) then
                Result.Add('tableName', TableMetadata.Name);
        end;
        BifrostEvent.GetValueDefinitions('', Definitions);
        Result.Add('values', Definitions);
    end;

    local procedure DescribeLine(Line: Record "Playbook Event ori") Result: JsonObject
    var
        Param: Record "Playbook Event Param ori";
        Parameters: JsonArray;
        Parameter: JsonObject;
        Problem: Text;
    begin
        Result.Add('code', Line.Code);
        Result.Add('description', Line.Description);
        Result.Add('enabled', Line.Enabled);
        if EventMgt.IsEventAvailable(Line."Event Type") then
            Result.Add('event', EventMgt.EventName(Line."Event Type"))
        else
            Result.Add('event', '');
        Result.Add('playbookCode', Line."Playbook Code");
        Result.Add('runMode', RunModeName(Line."Run Mode"));
        Result.Add('tableView', Line."Table View");
        Result.Add('sendParametersOnly', Line."Send Parameters Only");
        Result.Add('delaySeconds', Line."Delay Seconds");
        Result.Add('ifCheckCannotRun', NoAnswerName(Line."If Check Cannot Run"));
        Result.Add('settings', DescribeSettings(Line));
        Param.SetRange("Event Code", Line.Code);
        if Param.FindSet() then
            repeat
                Clear(Parameter);
                Parameter.Add('name', Param.Name);
                Parameter.Add('type', Param."Value Type".Names().Get(Param."Value Type".Ordinals().IndexOf(Param."Value Type".AsInteger())));
                Parameter.Add('value', Param."Value");
                Parameters.Add(Parameter);
            until Param.Next() = 0;
        Result.Add('parameters', Parameters);
        Problem := CheckProblem(Line);
        Result.Add('readyToEnable', Problem = '');
        if Problem <> '' then
            Result.Add('problem', Problem);
    end;

    local procedure DescribeSettings(Line: Record "Playbook Event ori") Result: JsonObject
    var
        Webhook: Record "Webhook Event Setup ori";
        SentDocument: Record "Playbook Event Doc ori";
        RecordSetup: Record "Record Event Setup ori";
        RecordField: Record "Record Event Field ori";
        TableMetadata: Record "Table Metadata";
        EventSetup: Interface "Bifrost Event Setup ori";
        Fields: JsonArray;
    begin
        if not EventMgt.IsEventAvailable(Line."Event Type") then
            exit;
        case GroupOf(Line."Event Type") of
            WebhookTok:
                if Webhook.Get(Line.Code) then begin
                    Result.Add('source', Webhook."Source Filter");
                    Result.Add('type', Webhook."Type Filter");
                end;
            DocumentSentTok:
                if SentDocument.Get(Line.Code) then begin
                    Result.Add('document', DocumentName(SentDocument.Document));
                    Result.Add('sendingProfileCode', SentDocument."Sending Profile Code");
                end;
            RecordTok:
                if RecordSetup.Get(Line.Code) then begin
                    Result.Add('tableNo', RecordSetup."Table No.");
                    if TableMetadata.Get(RecordSetup."Table No.") then
                        Result.Add('tableName', TableMetadata.Name);
                    Result.Add('startsToMatch', RecordSetup."Starts to Match");
                    RecordField.SetRange("Event Code", Line.Code);
                    if RecordField.FindSet() then
                        repeat
                            Fields.Add(RecordField."Field No.");
                        until RecordField.Next() = 0;
                    Result.Add('fields', Fields);
                end;
            OtherTok:
                begin
                    EventSetup := Line."Event Type";
                    if EventSetup.HasSetupPage(Line.Code) then
                        EventSetup.GetSettings(Line.Code, Result);
                end;
        end;
    end;

    local procedure CheckValues(var Argument: Record "Message Argument ori"; Request: JsonObject; LineCode: Code[20]; EventType: Enum "Bifrost Event Type ori")
    var
        Line: Record "Playbook Event ori";
    begin
        if Request.Contains('description') then
            ReadText(Argument, Request, DataTok, 'description', MaxStrLen(Line.Description));
        if Request.Contains('settings') then
            CheckSettingsValues(Argument, LineCode, EventType, ReadObject(Argument, Request, DataTok, 'settings'));
        if Request.Contains('tableView') then
            ReadText(Argument, Request, DataTok, 'tableView', MaxStrLen(Line."Table View"));
        if Request.Contains('runMode') then
            ParseRunMode(Argument, ReadText(Argument, Request, DataTok, 'runMode', 20));
        if Request.Contains('ifCheckCannotRun') then
            ParseNoAnswer(Argument, ReadText(Argument, Request, DataTok, 'ifCheckCannotRun', 20));
        if Request.Contains('delaySeconds') then
            ReadNumber(Argument, Request, DataTok, 'delaySeconds', 0, 86400);
        if Request.Contains('sendParametersOnly') then
            ReadBoolean(Argument, Request, DataTok, 'sendParametersOnly');
        if Request.Contains('parameters') then
            CheckParameterValues(Argument, Request);
    end;

    local procedure CheckSettingsValues(var Argument: Record "Message Argument ori"; LineCode: Code[20]; EventType: Enum "Bifrost Event Type ori"; Settings: JsonObject)
    var
        Webhook: Record "Webhook Event Setup ori";
        SentDocument: Record "Playbook Event Doc ori";
        EventSetup: Interface "Bifrost Event Setup ori";
        Fields: JsonToken;
        FieldToken: JsonToken;
    begin
        case GroupOf(EventType) of
            WebhookTok:
                begin
                    CheckKeys(Argument, Settings, SettingsTok, 'source,type');
                    if Settings.Contains('source') then
                        ReadText(Argument, Settings, SettingsTok, 'source', MaxStrLen(Webhook."Source Filter"));
                    if Settings.Contains('type') then
                        ReadText(Argument, Settings, SettingsTok, 'type', MaxStrLen(Webhook."Type Filter"));
                end;
            DocumentSentTok:
                begin
                    CheckKeys(Argument, Settings, SettingsTok, 'document,sendingProfileCode');
                    if Settings.Contains('document') then
                        ParseDocument(Argument, ReadText(Argument, Settings, SettingsTok, 'document', 50));
                    if Settings.Contains('sendingProfileCode') then
                        ReadText(Argument, Settings, SettingsTok, 'sendingProfileCode', MaxStrLen(SentDocument."Sending Profile Code"));
                end;
            RecordTok:
                begin
                    CheckKeys(Argument, Settings, SettingsTok, 'tableNo,startsToMatch,fields');
                    if Settings.Contains('tableNo') then
                        ReadNumber(Argument, Settings, SettingsTok, 'tableNo', 1, 2147483647);
                    if Settings.Contains('startsToMatch') then
                        ReadBoolean(Argument, Settings, SettingsTok, 'startsToMatch');
                    if Settings.Get('fields', Fields) then begin
                        if not Fields.IsArray() then
                            Refuse(Argument, "Bifrost Error Code ori"::InvalidParameterFormat, StrSubstNo(NotFieldListErr, 'fields'), SettingsTok + 'fields', Format(Fields), FieldListExpectedLbl);
                        foreach FieldToken in Fields.AsArray() do
                            ReadFieldNo(Argument, FieldToken);
                    end;
                end;
            OtherTok:
                begin
                    if not EventMgt.IsEventAvailable(EventType) then
                        Refuse(Argument, "Bifrost Error Code ori"::PreconditionFailed, StrSubstNo(NoSettingsErr, LineCode), 'data.settings', '', '');
                    EventSetup := EventType;
                    if not EventSetup.HasSetupPage(LineCode) then
                        Refuse(Argument, "Bifrost Error Code ori"::PreconditionFailed, StrSubstNo(NoSettingsErr, LineCode), 'data.settings', '', '');
                end;
            else
                Refuse(Argument, "Bifrost Error Code ori"::PreconditionFailed, StrSubstNo(NoSettingsErr, LineCode), 'data.settings', '', '');
        end;
    end;

    local procedure CheckParameterValues(var Argument: Record "Message Argument ori"; Request: JsonObject)
    var
        Param: Record "Playbook Event Param ori";
        List: JsonToken;
        Item: JsonToken;
    begin
        Request.Get('parameters', List);
        if not List.IsArray() then
            Refuse(Argument, "Bifrost Error Code ori"::InvalidParameterFormat, StrSubstNo(NotListErr, 'parameters'), DataTok + 'parameters', Format(List), ListExpectedLbl);
        foreach Item in List.AsArray() do begin
            if not Item.IsObject() then
                Refuse(Argument, "Bifrost Error Code ori"::InvalidParameterFormat, StrSubstNo(NotListErr, 'parameters'), DataTok + 'parameters', Format(Item), ListExpectedLbl);
            CheckKeys(Argument, Item.AsObject(), ParametersPathTok, 'name,type,value');
            ReadText(Argument, Item.AsObject(), ParametersPathTok, 'name', MaxStrLen(Param.Name));
            if Item.AsObject().Contains('type') then
                ParseValueType(Argument, ReadText(Argument, Item.AsObject(), ParametersPathTok, 'type', 20));
            ReadScalar(Argument, Item.AsObject(), ParametersPathTok, 'value', MaxStrLen(Param."Value"));
        end;
    end;

    local procedure SetSettings(var Argument: Record "Message Argument ori"; Line: Record "Playbook Event ori"; Settings: JsonObject)
    var
        Webhook: Record "Webhook Event Setup ori";
        SentDocument: Record "Playbook Event Doc ori";
        EventSetup: Interface "Bifrost Event Setup ori";
        Name: Text;
        Exists: Boolean;
    begin
        case GroupOf(Line."Event Type") of
            WebhookTok:
                begin
                    Exists := Webhook.Get(Line.Code);
                    if not Exists then begin
                        Webhook.Init();
                        Webhook.Code := Line.Code;
                    end;
                    if Settings.Contains('source') then
                        Webhook.Validate("Source Filter", CopyStr(ReadText(Argument, Settings, SettingsTok, 'source', 250), 1, MaxStrLen(Webhook."Source Filter")));
                    if Settings.Contains('type') then
                        Webhook.Validate("Type Filter", CopyStr(ReadText(Argument, Settings, SettingsTok, 'type', 250), 1, MaxStrLen(Webhook."Type Filter")));
                    if Exists then
                        Webhook.Modify(true)
                    else
                        Webhook.Insert(true);
                end;
            DocumentSentTok:
                begin
                    Exists := SentDocument.Get(Line.Code);
                    if not Exists then begin
                        SentDocument.Init();
                        SentDocument."Setup Code" := Line.Code;
                        SentDocument.Insert(true);
                    end;
                    if Settings.Contains('document') then
                        SentDocument.Validate(Document, ParseDocument(Argument, ReadText(Argument, Settings, SettingsTok, 'document', 50)));
                    if Settings.Contains('sendingProfileCode') then begin
                        Name := ReadText(Argument, Settings, SettingsTok, 'sendingProfileCode', MaxStrLen(SentDocument."Sending Profile Code"));
                        SentDocument.Validate("Sending Profile Code", CopyStr(Name, 1, MaxStrLen(SentDocument."Sending Profile Code")));
                    end;
                    SentDocument.Modify(true);
                end;
            RecordTok:
                SetRecordSettings(Argument, Line, Settings);
            OtherTok:
                begin
                    // The owning app checks its own settings.
                    EventSetup := Line."Event Type";
                    EventSetup.SetSettings(Line.Code, Settings);
                end;
        end;
    end;

    local procedure SetRecordSettings(var Argument: Record "Message Argument ori"; Line: Record "Playbook Event ori"; Settings: JsonObject)
    var
        RecordSetup: Record "Record Event Setup ori";
        RecordField: Record "Record Event Field ori";
        Fields: JsonToken;
        FieldToken: JsonToken;
        Exists: Boolean;
    begin
        Exists := RecordSetup.Get(Line.Code);
        if not Exists then begin
            RecordSetup.Init();
            RecordSetup."Event Code" := Line.Code;
            RecordSetup.Insert(true);
        end;
        if Settings.Contains('tableNo') then
            RecordSetup.Validate("Table No.", ReadNumber(Argument, Settings, SettingsTok, 'tableNo', 1, 2147483647));
        if Settings.Contains('startsToMatch') then
            RecordSetup.Validate("Starts to Match", ReadBoolean(Argument, Settings, SettingsTok, 'startsToMatch'));
        RecordSetup.Modify(true);
        if not Settings.Get('fields', Fields) then
            exit;
        RecordField.SetRange("Event Code", Line.Code);
        RecordField.DeleteAll(true);
        foreach FieldToken in Fields.AsArray() do begin
            RecordField.Init();
            RecordField."Event Code" := Line.Code;
            RecordField.Validate("Field No.", ReadFieldNo(Argument, FieldToken));
            RecordField.Insert(true);
        end;
    end;

    local procedure SetParameters(var Argument: Record "Message Argument ori"; Line: Record "Playbook Event ori"; Request: JsonObject)
    var
        Param: Record "Playbook Event Param ori";
        List: JsonToken;
        Item: JsonToken;
        LineNo: Integer;
    begin
        Request.Get('parameters', List);
        Param.SetRange("Event Code", Line.Code);
        Param.DeleteAll(true);
        foreach Item in List.AsArray() do begin
            LineNo += 10000;
            Param.Init();
            Param."Event Code" := Line.Code;
            Param."Line No." := LineNo;
            Param.Validate(Name, CopyStr(ReadText(Argument, Item.AsObject(), ParametersPathTok, 'name', MaxStrLen(Param.Name)), 1, MaxStrLen(Param.Name)));
            if Item.AsObject().Contains('type') then
                Param."Value Type" := ParseValueType(Argument, ReadText(Argument, Item.AsObject(), ParametersPathTok, 'type', 20));
            Param."Value" := CopyStr(ReadScalar(Argument, Item.AsObject(), ParametersPathTok, 'value', MaxStrLen(Param."Value")), 1, MaxStrLen(Param."Value"));
            Param.Insert(true);
        end;
    end;

    local procedure CheckProblem(Line: Record "Playbook Event ori"): Text
    begin
        ClearLastError();
        if TryCheckLine(Line) then
            exit('');
        exit(GetLastErrorText());
    end;

    [TryFunction]
    local procedure TryCheckLine(Line: Record "Playbook Event ori")
    begin
        EventMgt.CheckLine(Line);
    end;

    local procedure ParseEvent(var Argument: Record "Message Argument ori"; Name: Text) EventType: Enum "Bifrost Event Type ori"
    var
        Ordinal: Integer;
        Allowed: TextBuilder;
    begin
        foreach Ordinal in Enum::"Bifrost Event Type ori".Ordinals() do
            if Ordinal <> 0 then begin
                EventType := Enum::"Bifrost Event Type ori".FromInteger(Ordinal);
                if LowerCase(EventMgt.EventName(EventType)) = LowerCase(Name) then
                    exit(EventType);
                if Allowed.Length() > 0 then
                    Allowed.Append(', ');
                Allowed.Append(EventMgt.EventName(EventType));
            end;
        RefuseChoice(Argument, DataTok + 'event', Name, 'event', Allowed.ToText());
    end;

    local procedure ParseRunMode(var Argument: Record "Message Argument ori"; Name: Text): Enum "Playbook Event Run ori"
    begin
        case LowerCase(Name) of
            'async':
                exit("Playbook Event Run ori"::Async);
            'sync':
                exit("Playbook Event Run ori"::Sync);
        end;
        RefuseChoice(Argument, DataTok + 'runMode', Name, 'runMode', 'Async, Sync');
    end;

    local procedure RunModeName(RunMode: Enum "Playbook Event Run ori"): Text
    begin
        exit(RunMode.Names().Get(RunMode.Ordinals().IndexOf(RunMode.AsInteger())));
    end;

    local procedure ParseNoAnswer(var Argument: Record "Message Argument ori"; Name: Text): Enum "Playbook Event No Answer ori"
    begin
        case LowerCase(Name) of
            'stop':
                exit("Playbook Event No Answer ori"::Stop);
            'continue':
                exit("Playbook Event No Answer ori"::Continue);
        end;
        RefuseChoice(Argument, DataTok + 'ifCheckCannotRun', Name, 'ifCheckCannotRun', 'Stop, Continue');
    end;

    local procedure NoAnswerName(Value: Enum "Playbook Event No Answer ori"): Text
    begin
        exit(Value.Names().Get(Value.Ordinals().IndexOf(Value.AsInteger())));
    end;

    local procedure ParseValueType(var Argument: Record "Message Argument ori"; Name: Text): Enum "Playbook Event Param ori"
    begin
        case LowerCase(Name) of
            'text':
                exit("Playbook Event Param ori"::Text);
            'number':
                exit("Playbook Event Param ori"::Number);
            'boolean':
                exit("Playbook Event Param ori"::Boolean);
            'fromevent':
                exit("Playbook Event Param ori"::FromEvent);
        end;
        RefuseChoice(Argument, ParametersPathTok + 'type', Name, 'type', 'Text, Number, Boolean, FromEvent');
    end;

    local procedure ParseDocument(var Argument: Record "Message Argument ori"; Name: Text): Enum "Playbook Sent Document ori"
    var
        Value: Enum "Playbook Sent Document ori";
        Index: Integer;
        Allowed: TextBuilder;
    begin
        for Index := 1 to Value.Names().Count() do begin
            if LowerCase(Value.Names().Get(Index)) = LowerCase(Name) then
                exit(Enum::"Playbook Sent Document ori".FromInteger(Value.Ordinals().Get(Index)));
            if Allowed.Length() > 0 then
                Allowed.Append(', ');
            Allowed.Append(Value.Names().Get(Index));
        end;
        RefuseChoice(Argument, SettingsTok + 'document', Name, 'document', Allowed.ToText());
    end;

    local procedure DocumentName(Value: Enum "Playbook Sent Document ori"): Text
    begin
        exit(Value.Names().Get(Value.Ordinals().IndexOf(Value.AsInteger())));
    end;

    local procedure CheckKeys(var Argument: Record "Message Argument ori"; Target: JsonObject; Path: Text; Allowed: Text)
    var
        Name: Text;
    begin
        foreach Name in Target.Keys() do
            if not Allowed.Split(',').Contains(Name) then
                Refuse(Argument, "Bifrost Error Code ori"::InvalidParameter, StrSubstNo(UnknownKeyErr, Name), Path + Name, '', Allowed);
    end;

    local procedure ReadText(var Argument: Record "Message Argument ori"; Source: JsonObject; Path: Text; Name: Text; MaxLength: Integer): Text
    var
        Token: JsonToken;
        Written: Text;
    begin
        // Orchestrator.EventSetup.Set takes a JSON text only: a number or true and false are not turned into one.
        if Source.Get(Name, Token) then
            if Token.IsValue() then begin
                Token.WriteTo(Written);
                if (Written <> 'null') and not Written.StartsWith('"') then
                    Refuse(Argument, "Bifrost Error Code ori"::InvalidParameterFormat, StrSubstNo(NotTextErr, Name, MaxLength), Path + Name, Written, StrSubstNo(TextExpectedLbl, MaxLength));
            end;
        exit(ReadScalar(Argument, Source, Path, Name, MaxLength));
    end;

    local procedure ReadScalar(var Argument: Record "Message Argument ori"; Source: JsonObject; Path: Text; Name: Text; MaxLength: Integer) Result: Text
    var
        Token: JsonToken;
    begin
        if not Source.Get(Name, Token) then
            exit('');
        if not Token.IsValue() then
            Refuse(Argument, "Bifrost Error Code ori"::InvalidParameterFormat, StrSubstNo(NotTextErr, Name, MaxLength), Path + Name, Format(Token), StrSubstNo(TextExpectedLbl, MaxLength));
        if Token.AsValue().IsNull() then
            exit('');
        Result := Token.AsValue().AsText();
        if StrLen(Result) > MaxLength then
            Refuse(Argument, "Bifrost Error Code ori"::InvalidParameter, StrSubstNo(NotTextErr, Name, MaxLength), Path + Name, Result, StrSubstNo(TextExpectedLbl, MaxLength));
    end;

    local procedure ReadBoolean(var Argument: Record "Message Argument ori"; Source: JsonObject; Path: Text; Name: Text): Boolean
    var
        Token: JsonToken;
        Text: Text;
    begin
        Source.Get(Name, Token);
        if Token.IsValue() then begin
            Token.WriteTo(Text);
            if Text in ['true', 'false'] then
                exit(Text = 'true');
        end;
        Refuse(Argument, "Bifrost Error Code ori"::InvalidParameterFormat, StrSubstNo(NotBooleanErr, Name), Path + Name, Format(Token), BooleanExpectedLbl);
    end;

    local procedure ReadNumber(var Argument: Record "Message Argument ori"; Source: JsonObject; Path: Text; Name: Text; Minimum: Integer; Maximum: Integer): Integer
    var
        Token: JsonToken;
        Text: Text;
        Number: Integer;
        Large: Decimal;
        ErrorCode: Enum "Bifrost Error Code ori";
    begin
        Source.Get(Name, Token);
        // An object or a list is written too, so the refusal shows the value as sent.
        Token.WriteTo(Text);
        if Evaluate(Number, Text, 9) then
            if (Number >= Minimum) and (Number <= Maximum) then
                exit(Number);
        // A whole number outside the range is a readable value that is not allowed; anything else cannot be read as one.
        ErrorCode := ErrorCode::InvalidParameterFormat;
        if Evaluate(Large, Text, 9) then
            if Large = Round(Large, 1) then
                ErrorCode := ErrorCode::InvalidParameter;
        Refuse(Argument, ErrorCode, StrSubstNo(NotNumberErr, Name, Minimum, Maximum), Path + Name, Text, StrSubstNo(NumberExpectedLbl, Minimum, Maximum));
    end;

    local procedure ReadObject(var Argument: Record "Message Argument ori"; Source: JsonObject; Path: Text; Name: Text): JsonObject
    var
        Token: JsonToken;
    begin
        Source.Get(Name, Token);
        if not Token.IsObject() then
            Refuse(Argument, "Bifrost Error Code ori"::InvalidParameterFormat, StrSubstNo(NotObjectErr, Name), Path + Name, Format(Token), ObjectExpectedLbl);
        exit(Token.AsObject());
    end;

    local procedure ReadFieldNo(var Argument: Record "Message Argument ori"; Token: JsonToken) FieldNo: Integer
    var
        Written: Text;
    begin
        // The written token keeps the JSON type: a text, true or a decimal number is not a field number.
        Token.WriteTo(Written);
        if not Evaluate(FieldNo, Written, 9) then
            Refuse(Argument, "Bifrost Error Code ori"::InvalidParameterFormat, StrSubstNo(NotFieldListErr, 'fields'), SettingsTok + 'fields', Written, FieldListExpectedLbl);
    end;

    local procedure RefuseChoice(var Argument: Record "Message Argument ori"; Parameter: Text; Received: Text; Name: Text; Allowed: Text)
    begin
        Refuse(Argument, "Bifrost Error Code ori"::InvalidParameter, StrSubstNo(NotChoiceErr, Received, Name, Allowed), Parameter, Received, Allowed);
    end;

    /// <summary>
    /// Ends the call for a value the type does not take. The answer is coded and names the parameter; the error that carries
    /// it also undoes what the call has written.
    /// </summary>
    local procedure Refuse(var Argument: Record "Message Argument ori"; ErrorCode: Enum "Bifrost Error Code ori"; Message: Text; Parameter: Text; Received: Text; Expected: Text)
    var
        NextStep: Text;
    begin
        if ErrorCode = ErrorCode::PreconditionFailed then
            NextStep := NoSettingsNextLbl
        else
            NextStep := StrSubstNo(CorrectNextLbl, Parameter);
        Argument.AddError(ErrorCode, Message, Parameter, Received, Expected, NextStep);
        Argument.RaiseCollectedErrors(ErrorCode, Message);
    end;
}
