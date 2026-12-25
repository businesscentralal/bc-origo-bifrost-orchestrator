namespace Origo.Bifrost.Orchestrator;

using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;
using Microsoft.Sales.Document;
using Microsoft.Sales.History;
using Origo.Bifrost;
using System.Automation;

/// <summary>The values of the standard Business Central events: definitions, building, and samples. Reads only.</summary>
codeunit 10035528 "Playbook Event Values ori"
{
    Access = Internal;
    InherentPermissions = X;
    InherentEntitlements = X;
    Permissions = tabledata "Approval Entry" = r,
                  tabledata "Approval Comment Line" = r;

    var
        OrderNoLbl: Label 'Number of the order. Null when there is none.', Comment = 'is-IS=Númer pöntunarinnar. Null ef engin pöntun er til.';
        ReturnOrderNoLbl: Label 'Number of the return order. Null when there is none.', Comment = 'is-IS=Númer skilapöntunarinnar. Null ef engin skilapöntun er til.';
        CustomerNoLbl: Label 'Sell-to customer number.', Comment = 'is-IS=Númer viðskiptamanns sem selt er til.';
        VendorNoLbl: Label 'Buy-from vendor number.', Comment = 'is-IS=Númer lánardrottins sem keypt er af.';
        LedgerEntryLbl: Label 'Number of the customer ledger entry. Null when there is none.', Comment = 'is-IS=Númer viðskiptamannafærslunnar. Null ef engin færsla er til.';
        DocumentLbl: Label 'The record to approve: tableId, documentType, no and systemId.', Comment = 'is-IS=Færslan sem á að samþykkja: tableId, documentType, no og systemId.';
        ApproverLbl: Label 'User ID of the approver.', Comment = 'is-IS=Notandakenni samþykktaraðila.';
        SenderLbl: Label 'User ID of the sender of the request.', Comment = 'is-IS=Notandakenni þess sem sendi beiðnina.';
        AmountLbl: Label 'Amount of the request.', Comment = 'is-IS=Upphæð beiðninnar.';
        CurrencyCodeLbl: Label 'Currency of the amount. Null for the local currency.', Comment = 'is-IS=Gjaldmiðill upphæðarinnar. Null fyrir heimagjaldmiðil.';
        PendingLbl: Label 'Entries of the same record and workflow that were still waiting.', Comment = 'is-IS=Færslur sömu skrár og verkflæðis sem biðu enn.';
        IsFinalLbl: Label 'True when no entry was waiting.', Comment = 'is-IS=Satt þegar engin færsla beið.';
        CommentLbl: Label 'Newest approval comment of the approver. Null when there is none.', Comment = 'is-IS=Nýjasta athugasemd samþykktaraðila. Null ef engin er til.';

    procedure AddDefinitions(EventType: Enum "Bifrost Event Type ori"; var Definitions: JsonArray)
    begin
        case EventType of
            EventType::SalesInvoicePosted:
                begin
                    Add(Definitions, 'orderNo', 'text', OrderNoLbl);
                    Add(Definitions, 'customerNo', 'text', CustomerNoLbl);
                    Add(Definitions, 'customerLedgerEntryNo', 'integer', LedgerEntryLbl);
                end;
            EventType::SalesCreditMemoPosted:
                begin
                    Add(Definitions, 'returnOrderNo', 'text', ReturnOrderNoLbl);
                    Add(Definitions, 'customerNo', 'text', CustomerNoLbl);
                    Add(Definitions, 'customerLedgerEntryNo', 'integer', LedgerEntryLbl);
                end;
            EventType::SalesShipmentPosted:
                begin
                    Add(Definitions, 'orderNo', 'text', OrderNoLbl);
                    Add(Definitions, 'customerNo', 'text', CustomerNoLbl);
                end;
            EventType::SalesReturnReceiptPosted:
                begin
                    Add(Definitions, 'returnOrderNo', 'text', ReturnOrderNoLbl);
                    Add(Definitions, 'customerNo', 'text', CustomerNoLbl);
                end;
            EventType::PurchaseInvoicePosted, EventType::PurchaseReceiptPosted:
                begin
                    Add(Definitions, 'orderNo', 'text', OrderNoLbl);
                    Add(Definitions, 'vendorNo', 'text', VendorNoLbl);
                end;
            EventType::PurchaseCreditMemoPosted, EventType::PurchaseReturnShipmentPosted:
                begin
                    Add(Definitions, 'returnOrderNo', 'text', ReturnOrderNoLbl);
                    Add(Definitions, 'vendorNo', 'text', VendorNoLbl);
                end;
            EventType::SalesDocumentReleased, EventType::SalesDocumentReopened:
                Add(Definitions, 'customerNo', 'text', CustomerNoLbl);
            EventType::PurchaseDocumentReleased, EventType::PurchaseDocumentReopened:
                Add(Definitions, 'vendorNo', 'text', VendorNoLbl);
            EventType::ApprovalRequested, EventType::ApprovalApproved, EventType::ApprovalRejected:
                begin
                    Add(Definitions, 'document', 'object', DocumentLbl);
                    Add(Definitions, 'approver', 'text', ApproverLbl);
                    Add(Definitions, 'sender', 'text', SenderLbl);
                    Add(Definitions, 'amount', 'decimal', AmountLbl);
                    Add(Definitions, 'currencyCode', 'text', CurrencyCodeLbl);
                    if EventType = EventType::ApprovalApproved then begin
                        Add(Definitions, 'pendingApprovals', 'integer', PendingLbl);
                        Add(Definitions, 'isFinal', 'boolean', IsFinalLbl);
                    end;
                    if EventType = EventType::ApprovalRejected then
                        Add(Definitions, 'comment', 'text', CommentLbl);
                end;
        end;
    end;

    procedure CopyValues(Values: JsonObject; var Data: JsonObject)
    var
        Name: Text;
        Value: JsonToken;
    begin
        foreach Name in Values.Keys() do begin
            Values.Get(Name, Value);
            Data.Add(Name, Value);
        end;
    end;

    procedure SalesInvoice(Header: Record "Sales Invoice Header") Values: JsonObject
    begin
        AddText(Values, 'orderNo', Header."Order No.");
        AddText(Values, 'customerNo', Header."Sell-to Customer No.");
        AddEntryNo(Values, 'customerLedgerEntryNo', Header."Cust. Ledger Entry No.");
    end;

    procedure SalesCreditMemo(Header: Record "Sales Cr.Memo Header") Values: JsonObject
    begin
        AddText(Values, 'returnOrderNo', Header."Return Order No.");
        AddText(Values, 'customerNo', Header."Sell-to Customer No.");
        AddEntryNo(Values, 'customerLedgerEntryNo', Header."Cust. Ledger Entry No.");
    end;

    procedure SalesShipment(Header: Record "Sales Shipment Header") Values: JsonObject
    begin
        AddText(Values, 'orderNo', Header."Order No.");
        AddText(Values, 'customerNo', Header."Sell-to Customer No.");
    end;

    procedure ReturnReceipt(Header: Record "Return Receipt Header") Values: JsonObject
    begin
        AddText(Values, 'returnOrderNo', Header."Return Order No.");
        AddText(Values, 'customerNo', Header."Sell-to Customer No.");
    end;

    procedure PurchaseInvoice(Header: Record "Purch. Inv. Header") Values: JsonObject
    begin
        AddText(Values, 'orderNo', Header."Order No.");
        AddText(Values, 'vendorNo', Header."Buy-from Vendor No.");
    end;

    procedure PurchaseCreditMemo(Header: Record "Purch. Cr. Memo Hdr.") Values: JsonObject
    begin
        AddText(Values, 'returnOrderNo', Header."Return Order No.");
        AddText(Values, 'vendorNo', Header."Buy-from Vendor No.");
    end;

    procedure PurchaseReceipt(Header: Record "Purch. Rcpt. Header") Values: JsonObject
    begin
        AddText(Values, 'orderNo', Header."Order No.");
        AddText(Values, 'vendorNo', Header."Buy-from Vendor No.");
    end;

    procedure ReturnShipment(Header: Record "Return Shipment Header") Values: JsonObject
    begin
        AddText(Values, 'returnOrderNo', Header."Return Order No.");
        AddText(Values, 'vendorNo', Header."Buy-from Vendor No.");
    end;

    procedure SalesDocument(Header: Record "Sales Header") Values: JsonObject
    begin
        AddText(Values, 'customerNo', Header."Sell-to Customer No.");
    end;

    procedure PurchaseDocument(Header: Record "Purchase Header") Values: JsonObject
    begin
        AddText(Values, 'vendorNo', Header."Buy-from Vendor No.");
    end;

    procedure Approval(EventType: Enum "Bifrost Event Type ori"; Entry: Record "Approval Entry") Values: JsonObject
    var
        Document: JsonObject;
        Pending: Integer;
    begin
        Document.Add('tableId', Entry."Table ID");
        Document.Add('documentType', Entry."Document Type".Names().Get(Entry."Document Type".Ordinals().IndexOf(Entry."Document Type".AsInteger())));
        AddText(Document, 'no', Entry."Document No.");
        AddText(Document, 'systemId', RecordSystemId(Entry));
        Values.Add('document', Document);
        AddText(Values, 'approver', Entry."Approver ID");
        AddText(Values, 'sender', Entry."Sender ID");
        Values.Add('amount', Entry.Amount);
        AddText(Values, 'currencyCode', Entry."Currency Code");
        if EventType = EventType::ApprovalApproved then begin
            Pending := PendingApprovals(Entry);
            Values.Add('pendingApprovals', Pending);
            Values.Add('isFinal', Pending = 0);
        end;
        if EventType = EventType::ApprovalRejected then
            AddText(Values, 'comment', NewestComment(Entry));
    end;

    local procedure RecordSystemId(Entry: Record "Approval Entry"): Text
    var
        RecordRef: RecordRef;
    begin
        if Entry."Table ID" = 0 then
            exit('');
        if not TryGetRecord(Entry, RecordRef) then
            exit('');
        if RecordRef.Number() = 0 then
            exit('');
        exit(Format(RecordRef.Field(RecordRef.SystemIdNo()).Value(), 0, 4).ToLower());
    end;

    /// <summary>A record that is gone or may not be read gives no SystemId and stops nothing.</summary>
    [TryFunction]
    local procedure TryGetRecord(Entry: Record "Approval Entry"; var RecordRef: RecordRef)
    var
        Found: RecordRef;
    begin
        if Found.Get(Entry."Record ID to Approve") then
            RecordRef := Found;
    end;

    local procedure PendingApprovals(Entry: Record "Approval Entry"): Integer
    var
        Other: Record "Approval Entry";
    begin
        if not Other.ReadPermission() then
            exit(0);
        Other.SetRange("Table ID", Entry."Table ID");
        Other.SetRange("Record ID to Approve", Entry."Record ID to Approve");
        Other.SetRange("Workflow Step Instance ID", Entry."Workflow Step Instance ID");
        Other.SetFilter(Status, '%1|%2', Other.Status::Created, Other.Status::Open);
        exit(Other.Count());
    end;

    local procedure NewestComment(Entry: Record "Approval Entry"): Text
    var
        CommentLine: Record "Approval Comment Line";
    begin
        if not CommentLine.ReadPermission() then
            exit('');
        CommentLine.SetCurrentKey("Entry No.");
        CommentLine.SetRange("Table ID", Entry."Table ID");
        CommentLine.SetRange("Record ID to Approve", Entry."Record ID to Approve");
        CommentLine.SetRange("Workflow Step Instance ID", Entry."Workflow Step Instance ID");
        CommentLine.SetRange("User ID", Entry."Approver ID");
        if CommentLine.FindLast() then
            exit(CommentLine.Comment);
        exit('');
    end;

    /// <summary>The newest record of the event's kind that the user can read. Writes nothing.</summary>
    /// <summary>The values of the record, built by the same procedures as a real run.</summary>
    procedure ValuesOfRecord(EventType: Enum "Bifrost Event Type ori"; MainRecord: RecordRef) Values: JsonObject
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        SalesShipmentHeader: Record "Sales Shipment Header";
        ReturnReceiptHeader: Record "Return Receipt Header";
        PurchInvHeader: Record "Purch. Inv. Header";
        PurchCrMemoHdr: Record "Purch. Cr. Memo Hdr.";
        PurchRcptHeader: Record "Purch. Rcpt. Header";
        ReturnShipmentHeader: Record "Return Shipment Header";
        SalesHeader: Record "Sales Header";
        PurchaseHeader: Record "Purchase Header";
        ApprovalEntry: Record "Approval Entry";
    begin
        case EventType of
            EventType::SalesInvoicePosted:
                begin
                    MainRecord.SetTable(SalesInvoiceHeader);
                    exit(SalesInvoice(SalesInvoiceHeader));
                end;
            EventType::SalesCreditMemoPosted:
                begin
                    MainRecord.SetTable(SalesCrMemoHeader);
                    exit(SalesCreditMemo(SalesCrMemoHeader));
                end;
            EventType::SalesShipmentPosted:
                begin
                    MainRecord.SetTable(SalesShipmentHeader);
                    exit(SalesShipment(SalesShipmentHeader));
                end;
            EventType::SalesReturnReceiptPosted:
                begin
                    MainRecord.SetTable(ReturnReceiptHeader);
                    exit(ReturnReceipt(ReturnReceiptHeader));
                end;
            EventType::PurchaseInvoicePosted:
                begin
                    MainRecord.SetTable(PurchInvHeader);
                    exit(PurchaseInvoice(PurchInvHeader));
                end;
            EventType::PurchaseCreditMemoPosted:
                begin
                    MainRecord.SetTable(PurchCrMemoHdr);
                    exit(PurchaseCreditMemo(PurchCrMemoHdr));
                end;
            EventType::PurchaseReceiptPosted:
                begin
                    MainRecord.SetTable(PurchRcptHeader);
                    exit(PurchaseReceipt(PurchRcptHeader));
                end;
            EventType::PurchaseReturnShipmentPosted:
                begin
                    MainRecord.SetTable(ReturnShipmentHeader);
                    exit(ReturnShipment(ReturnShipmentHeader));
                end;
            EventType::SalesDocumentReleased, EventType::SalesDocumentReopened:
                begin
                    MainRecord.SetTable(SalesHeader);
                    exit(SalesDocument(SalesHeader));
                end;
            EventType::PurchaseDocumentReleased, EventType::PurchaseDocumentReopened:
                begin
                    MainRecord.SetTable(PurchaseHeader);
                    exit(PurchaseDocument(PurchaseHeader));
                end;
            EventType::ApprovalRequested, EventType::ApprovalApproved, EventType::ApprovalRejected:
                begin
                    MainRecord.SetTable(ApprovalEntry);
                    exit(Approval(EventType, ApprovalEntry));
                end;
        end;
    end;

    procedure GetSample(EventType: Enum "Bifrost Event Type ori"; var MainRecord: RecordRef; var Values: JsonObject): Boolean
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesCrMemoHeader: Record "Sales Cr.Memo Header";
        SalesShipmentHeader: Record "Sales Shipment Header";
        ReturnReceiptHeader: Record "Return Receipt Header";
        PurchInvHeader: Record "Purch. Inv. Header";
        PurchCrMemoHdr: Record "Purch. Cr. Memo Hdr.";
        PurchRcptHeader: Record "Purch. Rcpt. Header";
        ReturnShipmentHeader: Record "Return Shipment Header";
        SalesHeader: Record "Sales Header";
        PurchaseHeader: Record "Purchase Header";
        ApprovalEntry: Record "Approval Entry";
    begin
        case EventType of
            EventType::SalesInvoicePosted:
                if SalesInvoiceHeader.ReadPermission() and SalesInvoiceHeader.FindLast() then begin
                    MainRecord.GetTable(SalesInvoiceHeader);
                    Values := SalesInvoice(SalesInvoiceHeader);
                    exit(true);
                end;
            EventType::SalesCreditMemoPosted:
                if SalesCrMemoHeader.ReadPermission() and SalesCrMemoHeader.FindLast() then begin
                    MainRecord.GetTable(SalesCrMemoHeader);
                    Values := SalesCreditMemo(SalesCrMemoHeader);
                    exit(true);
                end;
            EventType::SalesShipmentPosted:
                if SalesShipmentHeader.ReadPermission() and SalesShipmentHeader.FindLast() then begin
                    MainRecord.GetTable(SalesShipmentHeader);
                    Values := SalesShipment(SalesShipmentHeader);
                    exit(true);
                end;
            EventType::SalesReturnReceiptPosted:
                if ReturnReceiptHeader.ReadPermission() and ReturnReceiptHeader.FindLast() then begin
                    MainRecord.GetTable(ReturnReceiptHeader);
                    Values := ReturnReceipt(ReturnReceiptHeader);
                    exit(true);
                end;
            EventType::PurchaseInvoicePosted:
                if PurchInvHeader.ReadPermission() and PurchInvHeader.FindLast() then begin
                    MainRecord.GetTable(PurchInvHeader);
                    Values := PurchaseInvoice(PurchInvHeader);
                    exit(true);
                end;
            EventType::PurchaseCreditMemoPosted:
                if PurchCrMemoHdr.ReadPermission() and PurchCrMemoHdr.FindLast() then begin
                    MainRecord.GetTable(PurchCrMemoHdr);
                    Values := PurchaseCreditMemo(PurchCrMemoHdr);
                    exit(true);
                end;
            EventType::PurchaseReceiptPosted:
                if PurchRcptHeader.ReadPermission() and PurchRcptHeader.FindLast() then begin
                    MainRecord.GetTable(PurchRcptHeader);
                    Values := PurchaseReceipt(PurchRcptHeader);
                    exit(true);
                end;
            EventType::PurchaseReturnShipmentPosted:
                if ReturnShipmentHeader.ReadPermission() and ReturnShipmentHeader.FindLast() then begin
                    MainRecord.GetTable(ReturnShipmentHeader);
                    Values := ReturnShipment(ReturnShipmentHeader);
                    exit(true);
                end;
            EventType::SalesDocumentReleased, EventType::SalesDocumentReopened:
                begin
                    if EventType = EventType::SalesDocumentReleased then
                        SalesHeader.SetRange(Status, SalesHeader.Status::Released)
                    else
                        SalesHeader.SetRange(Status, SalesHeader.Status::Open);
                    if SalesHeader.ReadPermission() and SalesHeader.FindLast() then begin
                        MainRecord.GetTable(SalesHeader);
                        Values := SalesDocument(SalesHeader);
                        exit(true);
                    end;
                end;
            EventType::PurchaseDocumentReleased, EventType::PurchaseDocumentReopened:
                begin
                    if EventType = EventType::PurchaseDocumentReleased then
                        PurchaseHeader.SetRange(Status, PurchaseHeader.Status::Released)
                    else
                        PurchaseHeader.SetRange(Status, PurchaseHeader.Status::Open);
                    if PurchaseHeader.ReadPermission() and PurchaseHeader.FindLast() then begin
                        MainRecord.GetTable(PurchaseHeader);
                        Values := PurchaseDocument(PurchaseHeader);
                        exit(true);
                    end;
                end;
            EventType::ApprovalRequested, EventType::ApprovalApproved, EventType::ApprovalRejected:
                begin
                    case EventType of
                        EventType::ApprovalRequested:
                            ApprovalEntry.SetRange(Status, ApprovalEntry.Status::Open);
                        EventType::ApprovalApproved:
                            ApprovalEntry.SetRange(Status, ApprovalEntry.Status::Approved);
                        else
                            ApprovalEntry.SetRange(Status, ApprovalEntry.Status::Rejected);
                    end;
                    if ApprovalEntry.ReadPermission() and ApprovalEntry.FindLast() then begin
                        MainRecord.GetTable(ApprovalEntry);
                        Values := Approval(EventType, ApprovalEntry);
                        exit(true);
                    end;
                end;
        end;
        exit(false);
    end;

    local procedure Add(var Definitions: JsonArray; Name: Text; Type: Text; Description: Text)
    var
        Definition: JsonObject;
    begin
        Definition.Add('name', Name);
        Definition.Add('type', Type);
        Definition.Add('description', Description);
        Definitions.Add(Definition);
    end;

    /// <summary>An empty text is null.</summary>
    local procedure AddText(var Values: JsonObject; Name: Text; Value: Text)
    var
        NullValue: JsonValue;
    begin
        if Value <> '' then begin
            Values.Add(Name, Value);
            exit;
        end;
        NullValue.SetValueToNull();
        Values.Add(Name, NullValue);
    end;

    local procedure AddEntryNo(var Values: JsonObject; Name: Text; EntryNo: Integer)
    var
        NullValue: JsonValue;
    begin
        if EntryNo <> 0 then begin
            Values.Add(Name, EntryNo);
            exit;
        end;
        NullValue.SetValueToNull();
        Values.Add(Name, NullValue);
    end;
}
