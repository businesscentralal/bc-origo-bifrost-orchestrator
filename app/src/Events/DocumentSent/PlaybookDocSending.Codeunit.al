namespace Origo.Bifrost.Orchestrator;

using Microsoft.Foundation.Reporting;
using Microsoft.Purchases.Document;
using Microsoft.Sales.Document;
using Microsoft.Sales.Posting;
using Origo.Bifrost;

/// <summary>
/// The choice Bifröst Playbook of a document sending profile. BC's own electronic sending is switched off for it, and the
/// event Document Sent is raised for every document once BC has sent the others channels.
/// </summary>
codeunit 10035514 "Playbook Doc Sending ori"
{
    Access = Internal;
    SingleInstance = true;
    InherentEntitlements = X;
    InherentPermissions = X;
    // The user who sends a document needs no right to the lines, their settings or the playbooks.
    Permissions = tabledata "Playbook ori" = r,
                  tabledata "Playbook Event ori" = r,
                  tabledata "Playbook Event Doc ori" = r;

    var
        Results: List of [Text];
        KeptProfile: Code[20];
        KeptTable: Integer;
        KeptDocNo: Code[20];
        KeptParty: Code[20];
        Collecting: Boolean;
        CategoryTok: Label 'Bifrost Orchestrator events', Locked = true;
        NotStartedTok: Label 'No playbook was started for a sent document', Locked = true;
        NoLineErr: Label 'The sending profile %1 has no enabled playbook event line for Document Sent, so nothing was sent. Send with the profile unchanged, or turn on a line for it on the page Bifrost Playbook Events (from Bifrost Playbooks, action Playbook Events).', Comment = '%1 = profile code|is-IS=Forstillingin %1 er ekki með neina virka atburðalínu fyrir Skjal sent og því var ekkert sent. Sendu með forstillingunni óbreyttri eða kveiktu á línu fyrir hana á síðunni Keðjuatburðir Bifrastar (frá Bifröst keðjum, aðgerðin Keðjuatburðir).';
        NotStartedLbl: Label 'No playbook was started for %1 %2.', Comment = '%1 = document, %2 = document number|is-IS=Engin keðja var ræst. Skjal: %1 %2.';
        NotListedLbl: Label 'No playbook was started. Document: %1.', Comment = '%1 = document number|is-IS=Engin keðja var ræst. Skjal: %1.';
        RecordAsTextTok: Label '%1; %2', Locked = true;

    /// <summary>True while the results of a send are collected for one notification.</summary>
    procedure IsCollecting(): Boolean
    begin
        exit(Collecting);
    end;

    procedure AddResult(Result: Text)
    begin
        Results.Add(Result);
    end;

    /// <summary>True when a line with this profile could run for the current user.</summary>
    [InherentPermissions(PermissionObjectType::TableData, Database::"Playbook ori", 'r')]
    [InherentPermissions(PermissionObjectType::TableData, Database::"Playbook Event ori", 'r')]
    [InherentPermissions(PermissionObjectType::TableData, Database::"Playbook Event Doc ori", 'r')]
    procedure HasRunnableLine(ProfileCode: Code[20]): Boolean
    var
        Line: Record "Playbook Event ori";
        Settings: Record "Playbook Event Doc ori";
        Playbook: Record "Playbook ori";
        EventMgt: Codeunit "Playbook Event Mgt ori";
    begin
        Line.SetCurrentKey("Event Type", Enabled);
        Line.SetRange("Event Type", Line."Event Type"::"Document Sent ori");
        Line.SetRange(Enabled, true);
        Line.SetRange("Enabled Company", CompanyName());
        Line.SetRange("Enabled Environment", EventMgt.EnvironmentKey());
        Playbook.SetLoadFields(Code);
        if Line.FindSet() then
            repeat
                if Settings.Get(Line.Code) then
                    if Settings."Sending Profile Code" = ProfileCode then
                        if Playbook.Get(Line."Playbook Code") then
                            exit(true);
            until Line.Next() = 0;
        exit(false);
    end;

    /// <summary>Errors when the profile has the choice Bifröst Playbook and no line could run.</summary>
    procedure CheckProfile(Profile: Record "Document Sending Profile")
    begin
        if not UsesPlaybook(Profile) then
            exit;
        if not HasRunnableLine(Profile.Code) then
            Error(NoLineErr, Profile.Code);
    end;

    procedure UsesPlaybook(Profile: Record "Document Sending Profile"): Boolean
    begin
        exit(Profile."Electronic Document" = Profile."Electronic Document"::"Bifrost Playbook ori");
    end;

    procedure NoLineText(ProfileCode: Code[20]): Text
    begin
        exit(StrSubstNo(NoLineErr, ProfileCode));
    end;

    [EventSubscriber(ObjectType::Table, Database::"Document Sending Profile", OnBeforeSend, '', false, false)]
    local procedure KeepCustomerSend(var Sender: Record "Document Sending Profile"; RecordVariant: Variant; DocNo: Code[20]; ToCust: Code[20]; var IsHandled: Boolean)
    begin
        Keep(Sender, RecordVariant, DocNo, ToCust, IsHandled);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Document Sending Profile", OnBeforeSendVendor, '', false, false)]
    local procedure KeepVendorSend(var Sender: Record "Document Sending Profile"; RecordVariant: Variant; DocNo: Code[20]; ToVendor: Code[20]; var IsHandled: Boolean)
    begin
        Keep(Sender, RecordVariant, DocNo, ToVendor, IsHandled);
    end;

    local procedure Keep(Profile: Record "Document Sending Profile"; RecordVariant: Variant; DocNo: Code[20]; PartyNo: Code[20]; IsHandled: Boolean)
    var
        RecRef: RecordRef;
    begin
        // Replaced at every send, so a choice never carries over to other documents.
        KeptProfile := '';
        if IsHandled or not UsesPlaybook(Profile) then
            exit;
        CheckProfile(Profile);
        RecRef.GetTable(RecordVariant);
        KeptProfile := Profile.Code;
        KeptTable := RecRef.Number();
        KeptDocNo := DocNo;
        KeptParty := PartyNo;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Document Sending Profile", OnAfterSend, '', false, false)]
    local procedure RaiseCustomerSend(RecordVariant: Variant; DocNo: Code[20]; ToCust: Code[20]; CustomerFieldNo: Integer; DocumentNoFieldNo: Integer)
    begin
        RaiseSent(RecordVariant, DocNo, ToCust, CustomerFieldNo, DocumentNoFieldNo, 'customerNo');
    end;

    [EventSubscriber(ObjectType::Table, Database::"Document Sending Profile", OnAfterSendVendor, '', false, false)]
    local procedure RaiseVendorSend(RecordVariant: Variant; DocNo: Code[20]; ToVendor: Code[20]; VendorNoFieldNo: Integer; DocumentNoFieldNo: Integer)
    begin
        RaiseSent(RecordVariant, DocNo, ToVendor, VendorNoFieldNo, DocumentNoFieldNo, 'vendorNo');
    end;

    local procedure RaiseSent(RecordVariant: Variant; DocNo: Code[20]; PartyNo: Code[20]; PartyFieldNo: Integer; DocumentNoFieldNo: Integer; PartyName: Text)
    var
        DocSent: Codeunit "Playbook Doc Sent ori";
        RecRef: RecordRef;
        OneRecord: RecordRef;
        Document: Enum "Playbook Sent Document ori";
        SendResults: List of [Text];
        ProfileCode: Code[20];
    begin
        if KeptProfile = '' then
            exit;
        RecRef.GetTable(RecordVariant);
        if (RecRef.Number() <> KeptTable) or (DocNo <> KeptDocNo) or (PartyNo <> KeptParty) then
            exit;
        ProfileCode := KeptProfile;
        KeptProfile := '';

        // A record without a filter is the one document, not the whole table.
        if not (RecRef.HasFilter() or RecRef.MarkedOnly()) then begin
            OneRecord := RecRef.Duplicate();
            OneRecord.SetRecFilter();
            RecRef := OneRecord;
        end;
        if not RecRef.FindSet() then
            exit;
        repeat
            Document := DocumentOf(RecRef);
            if Document <> Document::None then
                RaiseOne(RecRef, Document, DocSent.DocumentName(Document), ProfileCode, PartyFieldNo, DocumentNoFieldNo, PartyName, SendResults)
            else begin
                // No line can be for a document that is not in the list, and the user must still be told.
                SendResults.Add(StrSubstNo(NotListedLbl, Format(RecRef.Field(DocumentNoFieldNo).Value())));
                LogNotStarted(ProfileCode);
            end;
        until RecRef.Next() = 0;
        Notify(SendResults);
    end;

    local procedure RaiseOne(RecRef: RecordRef; Document: Enum "Playbook Sent Document ori"; DocumentName: Text; ProfileCode: Code[20]; PartyFieldNo: Integer; DocumentNoFieldNo: Integer; PartyName: Text; var SendResults: List of [Text])
    var
        Events: Codeunit "Bifrost Events ori";
        MainRecord: RecordRef;
        Values: JsonObject;
        DocumentNo: Text;
        Result: Text;
        Handled: Boolean;
    begin
        MainRecord := RecRef.Duplicate();
        MainRecord.SetRecFilter();
        DocumentNo := Format(MainRecord.Field(DocumentNoFieldNo).Value());
        Values.Add('documentType', DocumentName);
        Values.Add('documentNo', DocumentNo);
        Values.Add('sendingProfile', ProfileCode);
        Values.Add(PartyName, Format(MainRecord.Field(PartyFieldNo).Value()));

        // BC commits directly after OnAfterSend; committing here lets a Sync run start at once.
        Commit();
        Clear(Results);
        Collecting := true;
        Handled := Events.Raise(Enum::"Bifrost Event Type ori"::"Document Sent ori", MainRecord, Values);
        Collecting := false;
        foreach Result in Results do
            SendResults.Add(Result);
        if not Handled then begin
            SendResults.Add(StrSubstNo(NotStartedLbl, Document, DocumentNo));
            LogNotStarted(ProfileCode);
        end;
    end;

    local procedure DocumentOf(RecRef: RecordRef): Enum "Playbook Sent Document ori"
    var
        PurchaseHeader: Record "Purchase Header";
        SalesHeader: Record "Sales Header";
        DocSent: Codeunit "Playbook Doc Sent ori";
        Document: Enum "Playbook Sent Document ori";
        Ordinal: Integer;
    begin
        if RecRef.Number() = Database::"Sales Header" then begin
            RecRef.SetTable(SalesHeader);
            case SalesHeader."Document Type" of
                SalesHeader."Document Type"::Quote:
                    exit(Document::SalesQuote);
                SalesHeader."Document Type"::Order:
                    exit(Document::SalesOrder);
            end;
            exit(Document::None);
        end;
        if RecRef.Number() = Database::"Purchase Header" then begin
            RecRef.SetTable(PurchaseHeader);
            if PurchaseHeader."Document Type" = PurchaseHeader."Document Type"::Order then
                exit(Document::PurchaseOrder);
            exit(Document::None);
        end;
        // Each table that is left holds one kind of document.
        foreach Ordinal in Enum::"Playbook Sent Document ori".Ordinals() do
            if DocSent.TableOfDocument(Enum::"Playbook Sent Document ori".FromInteger(Ordinal)) = RecRef.Number() then
                exit(Enum::"Playbook Sent Document ori".FromInteger(Ordinal));
        exit(Document::None);
    end;

    local procedure Notify(SendResults: List of [Text])
    var
        ResultNotification: Notification;
        Allowed: Boolean;
        Message: Text;
        Result: Text;
    begin
        Allowed := GuiAllowed();
        OnAfterIsGuiAllowed(Allowed);
        if (SendResults.Count() = 0) or not Allowed then
            exit;
        foreach Result in SendResults do
            Message += Result + ' ';
        ResultNotification.Message := Message.TrimEnd();
        ResultNotification.Send();
    end;

    local procedure LogNotStarted(ProfileCode: Code[20])
    var
        Dimensions: Dictionary of [Text, Text];
    begin
        Dimensions.Add('Category', CategoryTok);
        Dimensions.Add('sendingProfile', ProfileCode);
        Session.LogMessage('ORI-ORC-EVT3', NotStartedTok, Verbosity::Warning, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, Dimensions);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Document Sending Profile", OnSendWithReportDistributionManagement, '', false, false)]
    local procedure SkipElectronicSend(var DocumentSendingProfile: Record "Document Sending Profile"; var SendWithReportDistributionManagement: Boolean)
    begin
        if UsesPlaybook(DocumentSendingProfile) then
            SendWithReportDistributionManagement := false;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Document Sending Profile", OnCheckElectronicSendingEnabled, '', false, false)]
    local procedure NoExchangeServiceNeeded(var Sender: Record "Document Sending Profile"; var ExchServiceEnabled: Boolean)
    begin
        if UsesPlaybook(Sender) then
            ExchServiceEnabled := true;
    end;

    /// <summary>Post and Send refuses before anything is posted.</summary>
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Sales-Post and Send", OnCodeOnBeforePostSalesHeader, '', false, false)]
    local procedure RefuseBeforePosting(var TempDocumentSendingProfile: Record "Document Sending Profile" temporary)
    begin
        CheckProfile(TempDocumentSendingProfile);
    end;

    /// <summary>Our choice has no electronic format. The e-mail and disk formats are still checked, as BC does.</summary>
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Sales-Post and Send", OnBeforeValidateElectronicFormats, '', false, false)]
    local procedure ValidateOtherFormats(SalesHeader: Record "Sales Header"; DocumentSendingProfile: Record "Document Sending Profile"; var IsHandled: Boolean)
    var
        ElectronicDocumentFormat: Record "Electronic Document Format";
    begin
        if IsHandled or not UsesPlaybook(DocumentSendingProfile) then
            exit;
        IsHandled := true;
        if (DocumentSendingProfile."E-Mail" <> DocumentSendingProfile."E-Mail"::No) and
           (DocumentSendingProfile."E-Mail Attachment" <> DocumentSendingProfile."E-Mail Attachment"::PDF)
        then begin
            ElectronicDocumentFormat.ValidateElectronicFormat(DocumentSendingProfile."E-Mail Format");
            ElectronicDocumentFormat.ValidateElectronicSalesDocument(SalesHeader, DocumentSendingProfile."E-Mail Format");
        end;
        if (DocumentSendingProfile.Disk <> DocumentSendingProfile.Disk::No) and
           (DocumentSendingProfile.Disk <> DocumentSendingProfile.Disk::PDF)
        then begin
            ElectronicDocumentFormat.ValidateElectronicFormat(DocumentSendingProfile."Disk Format");
            ElectronicDocumentFormat.ValidateElectronicSalesDocument(SalesHeader, DocumentSendingProfile."Disk Format");
        end;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Document Sending Profile", OnAfterGetRecordAsText, '', false, false)]
    local procedure ShowChoiceAsText(DocumentSendingProfile: Record "Document Sending Profile"; var RecordAsText: Text)
    begin
        if not UsesPlaybook(DocumentSendingProfile) or (DocumentSendingProfile."Electronic Format" <> '') then
            exit;
        if RecordAsText = '' then
            RecordAsText := Format(DocumentSendingProfile."Electronic Document")
        else
            RecordAsText := StrSubstNo(RecordAsTextTok, RecordAsText, DocumentSendingProfile."Electronic Document");
    end;

    /// <summary>Test sessions have a user interface; tests override the answer.</summary>
    [InternalEvent(false)]
    local procedure OnAfterIsGuiAllowed(var Allowed: Boolean)
    begin
    end;
}
