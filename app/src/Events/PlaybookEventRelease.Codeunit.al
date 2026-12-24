namespace Origo.Bifrost.Orchestrator;

using Microsoft.Purchases.Document;
using Microsoft.Purchases.Posting;
using Microsoft.Sales.Document;
using Microsoft.Sales.Posting;
using Origo.Bifrost;

/// <summary>
/// Reports released and reopened documents. A release that posting makes itself gives no event: posting marks the
/// document, and the release that starts next takes the mark. Every new start replaces the earlier state.
/// </summary>
codeunit 10035530 "Playbook Event Release ori"
{
    Access = Internal;
    SingleInstance = true;
    InherentPermissions = X;
    InherentEntitlements = X;

    var
        Mark: Text;
        InPosting: Text;

    // ----- Posting marks the document it is about to release itself. A released document is not released again. -----

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Sales-Post", OnBeforeReleaseSalesDoc, '', false, false)]
    local procedure OnPostingReleasesSales(var SalesHeader: Record "Sales Header")
    begin
        MarkSales(SalesHeader);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Purch.-Post", OnUpdateAssosOrderPostingNosOnBeforeReleaseSalesHeader, '', false, false)]
    local procedure OnPostingReleasesLinkedSales(var SalesOrderHeader: Record "Sales Header")
    begin
        MarkSales(SalesOrderHeader);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Purch.-Post", OnBeforeReleasePurchDoc, '', false, false)]
    local procedure OnPostingReleasesPurchase(var PurchHeader: Record "Purchase Header")
    begin
        MarkPurchase(PurchHeader);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Sales-Post", OnUpdateAssosOrderPostingNosOnBeforeReleasePurchaseDocument, '', false, false)]
    local procedure OnPostingReleasesLinkedPurchase(var PurchOrderHeader: Record "Purchase Header")
    begin
        MarkPurchase(PurchOrderHeader);
    end;

    // ----- A release by a user never carries a mark. -----

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Release Sales Document", OnBeforeManualReleaseSalesDoc, '', false, false)]
    local procedure OnManualSalesRelease()
    begin
        Mark := '';
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Release Purchase Document", OnBeforeManualReleasePurchaseDoc, '', false, false)]
    local procedure OnManualPurchaseRelease()
    begin
        Mark := '';
    end;

    // ----- Release and reopen -----

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Release Sales Document", OnBeforeReleaseSalesDoc, '', false, false)]
    local procedure OnSalesReleaseStarts(var SalesHeader: Record "Sales Header")
    begin
        Start(SalesKey(SalesHeader));
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Release Purchase Document", OnBeforeReleasePurchaseDoc, '', false, false)]
    local procedure OnPurchaseReleaseStarts(var PurchaseHeader: Record "Purchase Header")
    begin
        Start(PurchaseKey(PurchaseHeader));
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Release Sales Document", OnAfterReleaseSalesDoc, '', false, false)]
    local procedure OnSalesReleased(var SalesHeader: Record "Sales Header"; PreviewMode: Boolean)
    var
        EventValues: Codeunit "Playbook Event Values ori";
        Events: Codeunit "Bifrost Events ori";
        MainRecord: RecordRef;
    begin
        if TakeInPosting(SalesKey(SalesHeader)) then
            exit;
        // The same event is raised for Pending Prepayment.
        if PreviewMode or SalesHeader.IsTemporary() or (SalesHeader.Status <> SalesHeader.Status::Released) then
            exit;
        MainRecord.GetTable(SalesHeader);
        Events.Raise(Enum::"Bifrost Event Type ori"::SalesDocumentReleased, MainRecord, EventValues.SalesDocument(SalesHeader));
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Release Purchase Document", OnAfterReleasePurchaseDoc, '', false, false)]
    local procedure OnPurchaseReleased(var PurchaseHeader: Record "Purchase Header"; PreviewMode: Boolean)
    var
        EventValues: Codeunit "Playbook Event Values ori";
        Events: Codeunit "Bifrost Events ori";
        MainRecord: RecordRef;
    begin
        if TakeInPosting(PurchaseKey(PurchaseHeader)) then
            exit;
        if PreviewMode or PurchaseHeader.IsTemporary() or (PurchaseHeader.Status <> PurchaseHeader.Status::Released) then
            exit;
        MainRecord.GetTable(PurchaseHeader);
        Events.Raise(Enum::"Bifrost Event Type ori"::PurchaseDocumentReleased, MainRecord, EventValues.PurchaseDocument(PurchaseHeader));
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Release Sales Document", OnAfterReopenSalesDoc, '', false, false)]
    local procedure OnSalesReopened(var SalesHeader: Record "Sales Header"; PreviewMode: Boolean)
    var
        EventValues: Codeunit "Playbook Event Values ori";
        Events: Codeunit "Bifrost Events ori";
        MainRecord: RecordRef;
    begin
        if PreviewMode or SalesHeader.IsTemporary() then
            exit;
        MainRecord.GetTable(SalesHeader);
        Events.Raise(Enum::"Bifrost Event Type ori"::SalesDocumentReopened, MainRecord, EventValues.SalesDocument(SalesHeader));
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Release Purchase Document", OnAfterReopenPurchaseDoc, '', false, false)]
    local procedure OnPurchaseReopened(var PurchaseHeader: Record "Purchase Header"; PreviewMode: Boolean)
    var
        EventValues: Codeunit "Playbook Event Values ori";
        Events: Codeunit "Bifrost Events ori";
        MainRecord: RecordRef;
    begin
        if PreviewMode or PurchaseHeader.IsTemporary() then
            exit;
        MainRecord.GetTable(PurchaseHeader);
        Events.Raise(Enum::"Bifrost Event Type ori"::PurchaseDocumentReopened, MainRecord, EventValues.PurchaseDocument(PurchaseHeader));
    end;

    local procedure MarkSales(SalesHeader: Record "Sales Header")
    begin
        if SalesHeader.Status = SalesHeader.Status::Released then
            Mark := ''
        else
            Mark := SalesKey(SalesHeader);
    end;

    local procedure MarkPurchase(PurchaseHeader: Record "Purchase Header")
    begin
        if PurchaseHeader.Status = PurchaseHeader.Status::Released then
            Mark := ''
        else
            Mark := PurchaseKey(PurchaseHeader);
    end;

    local procedure Start(DocumentKey: Text)
    begin
        if Mark = DocumentKey then
            InPosting := DocumentKey
        else
            InPosting := '';
        Mark := '';
    end;

    local procedure TakeInPosting(DocumentKey: Text): Boolean
    begin
        if InPosting <> DocumentKey then
            exit(false);
        InPosting := '';
        exit(true);
    end;

    local procedure SalesKey(SalesHeader: Record "Sales Header"): Text
    begin
        exit('S' + Format(SalesHeader."Document Type".AsInteger()) + ':' + SalesHeader."No.");
    end;

    local procedure PurchaseKey(PurchaseHeader: Record "Purchase Header"): Text
    begin
        exit('P' + Format(PurchaseHeader."Document Type".AsInteger()) + ':' + PurchaseHeader."No.");
    end;
}
