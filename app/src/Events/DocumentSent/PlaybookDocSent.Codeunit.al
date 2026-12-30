namespace Origo.Bifrost.Orchestrator;

using Microsoft.Foundation.Reporting;
using Microsoft.Purchases.Document;
using Microsoft.Sales.Document;
using Microsoft.Sales.History;
using Origo.Bifrost;

/// <summary>The event Document Sent and its settings.</summary>
codeunit 10035515 "Playbook Doc Sent ori" implements "Bifrost Event ori", "Bifrost Event Setup ori"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;
    // The user who sends a document needs no right to the settings or the lines.
    Permissions = tabledata "Playbook Event Doc ori" = r;

    var
        SummaryTok: Label '%1, %2', Locked = true;
        ChooseProfileErr: Label 'Choose the sending profile on the setup page of line %1 before you turn it on.', Comment = '%1 = line code|is-IS=Veldu forstillingu skjalasendingar á uppsetningarsíðu línu %1 áður en þú kveikir á henni.';
        NoProfileErr: Label 'The sending profile %1 of line %2 does not exist. Choose another one on the setup page.', Comment = '%1 = profile code, %2 = line code|is-IS=Forstillingin %1 á línu %2 er ekki til. Veldu aðra á uppsetningarsíðunni.';
        ShipmentPartyLbl: Label 'customerNo depends on how the shipment is sent. Post and Send on the sales order gives the sell-to customer, %1. Send on the posted shipment gives the bill-to customer, %2. This preview shows %2.', Comment = '%1 = sell-to customer number, %2 = bill-to customer number|is-IS=customerNo fer eftir því hvernig afhendingin er send. Bóka og senda á sölupöntuninni gefur viðskiptamanninn sem selt er til, %1. Senda á bókuðu afhendingunni gefur viðskiptamanninn sem reikningurinn er færður á, %2. Þessi forskoðun sýnir %2.';
        UnknownDocumentErr: Label 'The value %1 is not a document. Use SalesQuote, SalesOrder, SalesInvoice, SalesCreditMemo, SalesShipment or PurchaseOrder.', Comment = '%1 = received value|is-IS=Gildið %1 er ekki skjal. Notaðu SalesQuote, SalesOrder, SalesInvoice, SalesCreditMemo, SalesShipment eða PurchaseOrder.';

    /// <summary>Errors when a line with this event cannot be turned on.</summary>
    [InherentPermissions(PermissionObjectType::TableData, Database::"Playbook Event Doc ori", 'r')]
    procedure CheckSettings(SetupCode: Code[20])
    var
        Settings: Record "Playbook Event Doc ori";
        Profile: Record "Document Sending Profile";
    begin
        if not Settings.Get(SetupCode) then
            Error(ChooseProfileErr, SetupCode);
        if Settings."Sending Profile Code" = '' then
            Error(ChooseProfileErr, SetupCode);
        if not Profile.Get(Settings."Sending Profile Code") then
            Error(NoProfileErr, Settings."Sending Profile Code", SetupCode);
    end;

    /// <summary>The fixed English name of a document, used in requests.</summary>
    procedure DocumentName(Document: Enum "Playbook Sent Document ori"): Text
    begin
        exit(Document.Names().Get(Document.Ordinals().IndexOf(Document.AsInteger())));
    end;

    procedure TableOfDocument(Document: Enum "Playbook Sent Document ori"): Integer
    begin
        case Document of
            Document::SalesQuote, Document::SalesOrder:
                exit(Database::"Sales Header");
            Document::SalesInvoice:
                exit(Database::"Sales Invoice Header");
            Document::SalesCreditMemo:
                exit(Database::"Sales Cr.Memo Header");
            Document::SalesShipment:
                exit(Database::"Sales Shipment Header");
            Document::PurchaseOrder:
                exit(Database::"Purchase Header");
        end;
        exit(0);
    end;

    [InherentPermissions(PermissionObjectType::TableData, Database::"Playbook Event Doc ori", 'r')]
    procedure GetMainTableId(SetupCode: Code[20]): Integer
    var
        Settings: Record "Playbook Event Doc ori";
    begin
        if Settings.Get(SetupCode) then
            exit(TableOfDocument(Settings.Document));
        exit(0);
    end;

    procedure IsSyncAllowed(SetupCode: Code[20]): Boolean
    begin
        exit(true);
    end;

    procedure GetValueDefinitions(SetupCode: Code[20]; var Definitions: JsonArray)
    begin
        AddDefinition(Definitions, 'documentType', 'text', 'SalesQuote, SalesOrder, SalesInvoice, SalesCreditMemo, SalesShipment or PurchaseOrder');
        AddDefinition(Definitions, 'documentNo', 'text', 'Number of the document');
        AddDefinition(Definitions, 'sendingProfile', 'text', 'Code of the document sending profile');
        AddDefinition(Definitions, 'customerNo', 'text', 'Customer of a sales document. For a posted shipment, Post and Send on the sales order gives the sell-to customer and Send on the posted shipment gives the bill-to customer');
        AddDefinition(Definitions, 'vendorNo', 'text', 'Vendor of a purchase order');
    end;

    local procedure AddDefinition(var Definitions: JsonArray; Name: Text; TypeName: Text; Description: Text)
    var
        Definition: JsonObject;
    begin
        Definition.Add('name', Name);
        Definition.Add('type', TypeName);
        Definition.Add('description', Description);
        Definitions.Add(Definition);
    end;

    procedure BuildRequest(SetupCode: Code[20]; MainRecord: RecordRef; Values: JsonObject; var Data: JsonObject)
    var
        ValueName: Text;
        Value: JsonToken;
    begin
        foreach ValueName in Values.Keys() do begin
            Values.Get(ValueName, Value);
            if not Data.Contains(ValueName) then
                Data.Add(ValueName, Value);
        end;
    end;

    /// <summary>The last document that the line accepts. A line for every document takes the newest of the last ones of each kind.</summary>
    procedure GetSample(SetupCode: Code[20]; var MainRecord: RecordRef; var Values: JsonObject): Boolean
    var
        Settings: Record "Playbook Event Doc ori";
        Candidate: RecordRef;
        Document: Enum "Playbook Sent Document ori";
        SampleDocument: Enum "Playbook Sent Document ori";
        CreatedAt: DateTime;
        SampleCreatedAt: DateTime;
        Found: Boolean;
        PartyName: Text;
    begin
        if not Settings.Get(SetupCode) then
            exit(false);
        SampleCreatedAt := 0DT;
        foreach Document in GetDocuments(SetupCode) do begin
            Clear(Candidate);
            OpenDocuments(SetupCode, Document, Candidate);
            if Candidate.FindLast() then begin
                CreatedAt := Candidate.Field(Candidate.SystemCreatedAtNo()).Value();
                if not Found or (CreatedAt > SampleCreatedAt) then begin
                    Found := true;
                    SampleDocument := Document;
                    SampleCreatedAt := CreatedAt;
                end;
            end;
        end;
        if not Found then
            exit(false);
        OpenDocuments(SetupCode, SampleDocument, MainRecord);
        if not MainRecord.FindLast() then
            exit(false);
        PartyName := 'customerNo';
        if SampleDocument = SampleDocument::PurchaseOrder then
            PartyName := 'vendorNo';
        Values.Add('documentType', DocumentName(SampleDocument));
        Values.Add('documentNo', Format(MainRecord.Field(3).Value()));
        Values.Add('sendingProfile', Settings."Sending Profile Code");
        Values.Add(PartyName, Format(MainRecord.Field(PartyFieldNo(SampleDocument)).Value()));
        exit(true);
    end;

    /// <summary>What the caller must know about the sample: a posted shipment with two customers can be sent to either of them. Empty when there is nothing to tell.</summary>
    procedure SampleNote(MainRecord: RecordRef): Text
    var
        Shipment: Record "Sales Shipment Header";
        SellToCustomerNo: Text;
        BillToCustomerNo: Text;
    begin
        if MainRecord.Number() <> Database::"Sales Shipment Header" then
            exit('');
        SellToCustomerNo := Format(MainRecord.Field(Shipment.FieldNo("Sell-to Customer No.")).Value());
        BillToCustomerNo := Format(MainRecord.Field(Shipment.FieldNo("Bill-to Customer No.")).Value());
        if SellToCustomerNo = BillToCustomerNo then
            exit('');
        exit(StrSubstNo(ShipmentPartyLbl, SellToCustomerNo, BillToCustomerNo));
    end;

    /// <summary>
    /// The party the preview shows: the bill-to customer, or the buy-from vendor. A posted shipment goes to the bill-to customer
    /// from Send, but to the sell-to customer from Post and Send on the order; SampleNote says so when the two differ.
    /// </summary>
    local procedure PartyFieldNo(Document: Enum "Playbook Sent Document ori"): Integer
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        SalesShipmentHeader: Record "Sales Shipment Header";
        PurchaseHeader: Record "Purchase Header";
    begin
        case Document of
            Document::SalesInvoice:
                exit(SalesInvoiceHeader.FieldNo("Bill-to Customer No."));
            Document::SalesCreditMemo:
                exit(SalesCrMemoHeader.FieldNo("Bill-to Customer No."));
            Document::SalesShipment:
                exit(SalesShipmentHeader.FieldNo("Bill-to Customer No."));
            Document::PurchaseOrder:
                exit(PurchaseHeader.FieldNo("Buy-from Vendor No."));
        end;
        exit(SalesHeader.FieldNo("Bill-to Customer No."));
    end;

    /// <summary>The kinds of document the line covers: the chosen one, or every one when none is chosen. Empty when the settings are not complete.</summary>
    [InherentPermissions(PermissionObjectType::TableData, Database::"Playbook Event Doc ori", 'r')]
    procedure GetDocuments(SetupCode: Code[20]) Documents: List of [Enum "Playbook Sent Document ori"]
    var
        Settings: Record "Playbook Event Doc ori";
        Ordinal: Integer;
    begin
        if not Settings.Get(SetupCode) then
            exit;
        if Settings.Document <> Settings.Document::None then begin
            Documents.Add(Settings.Document);
            exit;
        end;
        if Settings."Sending Profile Code" = '' then
            exit;
        foreach Ordinal in Settings.Document.Ordinals() do
            if TableOfDocument(Enum::"Playbook Sent Document ori".FromInteger(Ordinal)) <> 0 then
                Documents.Add(Enum::"Playbook Sent Document ori".FromInteger(Ordinal));
    end;

    /// <summary>The number of documents, of every kind the line covers, that its filter accepts.</summary>
    procedure CountDocuments(SetupCode: Code[20]) Result: Integer
    var
        MainRecord: RecordRef;
        Document: Enum "Playbook Sent Document ori";
    begin
        foreach Document in GetDocuments(SetupCode) do begin
            Clear(MainRecord);
            OpenDocuments(SetupCode, Document, MainRecord);
            Result += MainRecord.Count();
        end;
    end;

    local procedure OpenDocuments(SetupCode: Code[20]; Document: Enum "Playbook Sent Document ori"; var MainRecord: RecordRef)
    var
        SalesHeader: Record "Sales Header";
        PurchaseHeader: Record "Purchase Header";
        Line: Record "Playbook Event ori";
    begin
        MainRecord.Open(TableOfDocument(Document));
        // The sample is a record the filter of the line accepts, when it has one.
        if Line.Get(SetupCode) and (Line."Table View" <> '') then
            // tableView validated by the caller
            MainRecord.SetView(Line."Table View");
        MainRecord.FilterGroup(4);
        case Document of
            Document::SalesQuote:
                MainRecord.Field(SalesHeader.FieldNo("Document Type")).SetRange(SalesHeader."Document Type"::Quote);
            Document::SalesOrder:
                MainRecord.Field(SalesHeader.FieldNo("Document Type")).SetRange(SalesHeader."Document Type"::Order);
            Document::PurchaseOrder:
                MainRecord.Field(PurchaseHeader.FieldNo("Document Type")).SetRange(PurchaseHeader."Document Type"::Order);
        end;
        MainRecord.FilterGroup(0);
    end;

    procedure HasSetupPage(SetupCode: Code[20]): Boolean
    begin
        exit(true);
    end;

    procedure OpenSetup(SetupCode: Code[20])
    var
        Settings: Record "Playbook Event Doc ori";
    begin
        if not Settings.Get(SetupCode) then begin
            Settings.Init();
            Settings."Setup Code" := SetupCode;
            Settings.Insert(true);
            Commit();
        end;
        Settings.SetRecFilter();
        Page.RunModal(Page::"Playbook Event Doc ori", Settings);
    end;

    procedure GetSummary(SetupCode: Code[20]): Text
    var
        Settings: Record "Playbook Event Doc ori";
    begin
        if not Settings.Get(SetupCode) then
            exit('');
        // An empty document means every document through the profile.
        if Settings.Document = Settings.Document::None then
            exit(Settings."Sending Profile Code");
        exit(StrSubstNo(SummaryTok, Settings.Document, Settings."Sending Profile Code"));
    end;

    [InherentPermissions(PermissionObjectType::TableData, Database::"Playbook Event Doc ori", 'r')]
    procedure CheckMatch(SetupCode: Code[20]; MainRecord: RecordRef; Values: JsonObject; var IsMatch: Boolean)
    var
        Settings: Record "Playbook Event Doc ori";
        Token: JsonToken;
    begin
        IsMatch := false;
        if not Settings.Get(SetupCode) then
            exit;
        if Settings.Document <> Settings.Document::None then begin
            if not Values.Get('documentType', Token) then
                exit;
            if Token.AsValue().AsText() <> DocumentName(Settings.Document) then
                exit;
        end;
        if not Values.Get('sendingProfile', Token) then
            exit;
        IsMatch := Token.AsValue().AsText() = Settings."Sending Profile Code";
    end;

    procedure GetSettings(SetupCode: Code[20]; var Settings: JsonObject)
    var
        Stored: Record "Playbook Event Doc ori";
    begin
        if not Stored.Get(SetupCode) then
            exit;
        Settings.Add('document', DocumentName(Stored.Document));
        Settings.Add('sendingProfile', Stored."Sending Profile Code");
    end;

    procedure SetSettings(SetupCode: Code[20]; Settings: JsonObject)
    var
        Stored: Record "Playbook Event Doc ori";
        Token: JsonToken;
        Exists: Boolean;
        Index: Integer;
    begin
        Exists := Stored.Get(SetupCode);
        if not Exists then begin
            Stored.Init();
            Stored."Setup Code" := SetupCode;
        end;
        if Settings.Get('document', Token) then begin
            Index := Stored.Document.Names().IndexOf(Token.AsValue().AsText());
            if Index = 0 then
                Error(UnknownDocumentErr, Token.AsValue().AsText());
            Stored.Validate(Document, Enum::"Playbook Sent Document ori".FromInteger(Stored.Document.Ordinals().Get(Index)));
        end;
        if Settings.Get('sendingProfile', Token) then
            Stored.Validate("Sending Profile Code", CopyStr(Token.AsValue().AsText(), 1, MaxStrLen(Stored."Sending Profile Code")));
        if Exists then
            Stored.Modify(true)
        else
            Stored.Insert(true);
    end;

    procedure DeleteSettings(SetupCode: Code[20])
    var
        Stored: Record "Playbook Event Doc ori";
    begin
        if Stored.Get(SetupCode) then
            Stored.Delete(false);
    end;
}
