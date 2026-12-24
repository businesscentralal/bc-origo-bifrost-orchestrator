namespace Origo.Bifrost.Orchestrator;

using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;
using Microsoft.Purchases.Posting;
using Microsoft.Sales.Document;
using Microsoft.Sales.History;
using Microsoft.Sales.Posting;
using Origo.Bifrost;

/// <summary>
/// Reports posted documents, inside the posting transaction: after everything is posted and before the commit.
/// The events named OnAfterPost... come after the commit, so they are not used.
/// </summary>
codeunit 10035529 "Playbook Event Posting ori"
{
    Access = Internal;
    InherentPermissions = X;
    InherentEntitlements = X;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Sales-Post", OnAfterFinalizePostingOnBeforeCommit, '', false, false)]
    local procedure OnSalesPosted(var SalesShipmentHeader: Record "Sales Shipment Header"; var SalesInvoiceHeader: Record "Sales Invoice Header"; var SalesCrMemoHeader: Record "Sales Cr.Memo Header"; var ReturnReceiptHeader: Record "Return Receipt Header"; var PreviewMode: Boolean)
    var
        EventValues: Codeunit "Playbook Event Values ori";
        Events: Codeunit "Bifrost Events ori";
        MainRecord: RecordRef;
    begin
        if PreviewMode then
            exit;
        // A header that was not posted has no SystemId.
        if not IsNullGuid(SalesShipmentHeader.SystemId) then begin
            MainRecord.GetTable(SalesShipmentHeader);
            Events.Raise(Enum::"Bifrost Event Type ori"::SalesShipmentPosted, MainRecord, EventValues.SalesShipment(SalesShipmentHeader));
        end;
        if not IsNullGuid(SalesInvoiceHeader.SystemId) then begin
            MainRecord.GetTable(SalesInvoiceHeader);
            Events.Raise(Enum::"Bifrost Event Type ori"::SalesInvoicePosted, MainRecord, EventValues.SalesInvoice(SalesInvoiceHeader));
        end;
        if not IsNullGuid(SalesCrMemoHeader.SystemId) then begin
            MainRecord.GetTable(SalesCrMemoHeader);
            Events.Raise(Enum::"Bifrost Event Type ori"::SalesCreditMemoPosted, MainRecord, EventValues.SalesCreditMemo(SalesCrMemoHeader));
        end;
        if not IsNullGuid(ReturnReceiptHeader.SystemId) then begin
            MainRecord.GetTable(ReturnReceiptHeader);
            Events.Raise(Enum::"Bifrost Event Type ori"::SalesReturnReceiptPosted, MainRecord, EventValues.ReturnReceipt(ReturnReceiptHeader));
        end;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Purch.-Post", OnAfterFinalizePostingOnBeforeCommit, '', false, false)]
    local procedure OnPurchasePosted(var PurchRcptHeader: Record "Purch. Rcpt. Header"; var PurchInvHeader: Record "Purch. Inv. Header"; var PurchCrMemoHdr: Record "Purch. Cr. Memo Hdr."; var ReturnShptHeader: Record "Return Shipment Header"; PreviewMode: Boolean)
    var
        EventValues: Codeunit "Playbook Event Values ori";
        Events: Codeunit "Bifrost Events ori";
        MainRecord: RecordRef;
    begin
        if PreviewMode then
            exit;
        if not IsNullGuid(PurchRcptHeader.SystemId) then begin
            MainRecord.GetTable(PurchRcptHeader);
            Events.Raise(Enum::"Bifrost Event Type ori"::PurchaseReceiptPosted, MainRecord, EventValues.PurchaseReceipt(PurchRcptHeader));
        end;
        if not IsNullGuid(PurchInvHeader.SystemId) then begin
            MainRecord.GetTable(PurchInvHeader);
            Events.Raise(Enum::"Bifrost Event Type ori"::PurchaseInvoicePosted, MainRecord, EventValues.PurchaseInvoice(PurchInvHeader));
        end;
        if not IsNullGuid(PurchCrMemoHdr.SystemId) then begin
            MainRecord.GetTable(PurchCrMemoHdr);
            Events.Raise(Enum::"Bifrost Event Type ori"::PurchaseCreditMemoPosted, MainRecord, EventValues.PurchaseCreditMemo(PurchCrMemoHdr));
        end;
        if not IsNullGuid(ReturnShptHeader.SystemId) then begin
            MainRecord.GetTable(ReturnShptHeader);
            Events.Raise(Enum::"Bifrost Event Type ori"::PurchaseReturnShipmentPosted, MainRecord, EventValues.ReturnShipment(ReturnShptHeader));
        end;
    end;
}
