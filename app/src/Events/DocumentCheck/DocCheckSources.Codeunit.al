namespace Origo.Bifrost.Orchestrator;

using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;
using Microsoft.Purchases.Posting;
using Microsoft.Sales.Document;
using Microsoft.Sales.History;
using Microsoft.Sales.Posting;
using Origo.Bifrost;
using System.Automation;

/// <summary>
/// Reports a sales or purchase document before it is released or posted (issue #463), at the first event of the standard
/// codeunit, before that codeunit has written anything. Without a line for the event only the marks are read.
/// </summary>
codeunit 10035108 "Doc. Check Sources ori"
{
    Access = Internal;
    InherentPermissions = X;
    InherentEntitlements = X;
    Permissions = tabledata "Approval Entry" = r,
                  tabledata "Workflow Webhook Entry" = r;

    // ----- Before posting -----

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Sales-Post", OnBeforePostSalesDoc, '', false, false)]
    local procedure BeforePostSales(var SalesHeader: Record "Sales Header"; PreviewMode: Boolean; var IsHandled: Boolean)
    var
        Marks: Codeunit "Doc. Check Mark ori";
        IsCorrective: Boolean;
    begin
        // The mark is removed first, whatever happens next.
        IsCorrective := Marks.TakeCorrective(SalesHeader);
        if PreviewMode or IsHandled then
            exit;
        if IsLeftOut("Bifrost Event Type ori"::SalesDocumentBeforePosting, IsCorrective) then
            exit;
        RaiseSales("Bifrost Event Type ori"::SalesDocumentBeforePosting, SalesHeader);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Purch.-Post", OnBeforePostPurchaseDoc, '', false, false)]
    local procedure BeforePostPurchase(var PurchaseHeader: Record "Purchase Header"; PreviewMode: Boolean; var IsHandled: Boolean)
    var
        Marks: Codeunit "Doc. Check Mark ori";
        IsCorrective: Boolean;
    begin
        IsCorrective := Marks.TakeCorrective(PurchaseHeader);
        if PreviewMode or IsHandled then
            exit;
        if IsLeftOut("Bifrost Event Type ori"::PurchaseDocumentBeforePosting, IsCorrective) then
            exit;
        RaisePurchase("Bifrost Event Type ori"::PurchaseDocumentBeforePosting, PurchaseHeader);
    end;

    /// <summary>True without a line for the event, and for a document that Business Central posts to cancel or correct a posted one.</summary>
    local procedure IsLeftOut(EventType: Enum "Bifrost Event Type ori"; IsCorrective: Boolean): Boolean
    var
        Listener: Codeunit "Playbook Event Listener ori";
    begin
        if not Listener.HasEnabledLine(EventType) then
            exit(true);
        if IsCorrective then
            Listener.LogException(EventType, CancelOrCorrectTok);
        exit(IsCorrective);
    end;

    // ----- Before release -----

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Release Sales Document", OnBeforeReleaseSalesDoc, '', false, false)]
    local procedure BeforeReleaseSales(var SalesHeader: Record "Sales Header"; PreviewMode: Boolean; var IsHandled: Boolean; var SkipCheckReleaseRestrictions: Boolean)
    var
        Listener: Codeunit "Playbook Event Listener ori";
        Marks: Codeunit "Doc. Check Mark ori";
        IsInPosting: Boolean;
    begin
        IsInPosting := Marks.TakeInPosting(SalesHeader);
        // A posting that changes the date of the linked drop shipment order releases it again with SkipCheckReleaseRestrictions.
        if IsInPosting or SkipCheckReleaseRestrictions or PreviewMode or IsHandled then
            exit;
        if not Listener.HasEnabledLine("Bifrost Event Type ori"::SalesDocumentBeforeRelease) then
            exit;
        if IsReleasedByApproval(SalesHeader.Status = SalesHeader.Status::"Pending Approval", SalesHeader.RecordId()) then begin
            Listener.LogException("Bifrost Event Type ori"::SalesDocumentBeforeRelease, ApprovalTok);
            exit;
        end;
        RaiseSales("Bifrost Event Type ori"::SalesDocumentBeforeRelease, SalesHeader);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Release Purchase Document", OnBeforeReleasePurchaseDoc, '', false, false)]
    local procedure BeforeReleasePurchase(var PurchaseHeader: Record "Purchase Header"; PreviewMode: Boolean; var SkipCheckReleaseRestrictions: Boolean; var IsHandled: Boolean)
    var
        Listener: Codeunit "Playbook Event Listener ori";
        Marks: Codeunit "Doc. Check Mark ori";
        IsInPosting: Boolean;
    begin
        IsInPosting := Marks.TakeInPosting(PurchaseHeader);
        if IsInPosting or SkipCheckReleaseRestrictions or PreviewMode or IsHandled then
            exit;
        if not Listener.HasEnabledLine("Bifrost Event Type ori"::PurchaseDocumentBeforeRelease) then
            exit;
        if IsReleasedByApproval(PurchaseHeader.Status = PurchaseHeader.Status::"Pending Approval", PurchaseHeader.RecordId()) then begin
            Listener.LogException("Bifrost Event Type ori"::PurchaseDocumentBeforeRelease, ApprovalTok);
            exit;
        end;
        RaisePurchase("Bifrost Event Type ori"::PurchaseDocumentBeforeRelease, PurchaseHeader);
    end;

    /// <summary>
    /// An approval workflow releases a document that is Pending Approval when nothing waits any more, in the transaction that
    /// saved the approval. A user who releases such a document has no open transaction, so that release is always checked.
    /// </summary>
    local procedure IsReleasedByApproval(IsPendingApproval: Boolean; DocumentId: RecordId): Boolean
    begin
        if not IsPendingApproval then
            exit(false);
        if not Database.IsInWriteTransaction() then
            exit(false);
        exit(not IsAnythingWaiting(DocumentId));
    end;

    local procedure IsAnythingWaiting(DocumentId: RecordId): Boolean
    var
        ApprovalEntry: Record "Approval Entry";
        WebhookEntry: Record "Workflow Webhook Entry";
    begin
        // Without the right to look, the document counts as waiting: a check is never left out on a guess.
        if not (ApprovalEntry.ReadPermission() and WebhookEntry.ReadPermission()) then
            exit(true);
        ApprovalEntry.SetRange("Table ID", DocumentId.TableNo());
        ApprovalEntry.SetRange("Record ID to Approve", DocumentId);
        ApprovalEntry.SetFilter(Status, '%1|%2', ApprovalEntry.Status::Created, ApprovalEntry.Status::Open);
        if not ApprovalEntry.IsEmpty() then
            exit(true);
        WebhookEntry.SetRange("Record ID", DocumentId);
        WebhookEntry.SetRange(Response, WebhookEntry.Response::Pending);
        exit(not WebhookEntry.IsEmpty());
    end;

    // ----- Reporting -----

    local procedure RaiseSales(EventType: Enum "Bifrost Event Type ori"; SalesHeader: Record "Sales Header")
    var
        SalesEvent: Codeunit "Sales Doc. Check Event ori";
        BifrostEvents: Codeunit "Bifrost Events ori";
        MainRecord: RecordRef;
    begin
        MainRecord.GetTable(SalesHeader);
        BifrostEvents.Raise(EventType, MainRecord, SalesEvent.GetValues(SalesHeader));
    end;

    local procedure RaisePurchase(EventType: Enum "Bifrost Event Type ori"; PurchaseHeader: Record "Purchase Header")
    var
        PurchaseEvent: Codeunit "Purch. Doc. Check Event ori";
        BifrostEvents: Codeunit "Bifrost Events ori";
        MainRecord: RecordRef;
    begin
        MainRecord.GetTable(PurchaseHeader);
        BifrostEvents.Raise(EventType, MainRecord, PurchaseEvent.GetValues(PurchaseHeader));
    end;

    // ----- Marks: the events that Business Central raises just before it posts its own corrective document -----

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Correct Posted Sales Invoice", OnRunOnBeforePostCorrectiveSalesCrMemo, '', false, false)]
    local procedure MarkSalesCreditMemo(var SalesHeader: Record "Sales Header")
    var
        Marks: Codeunit "Doc. Check Mark ori";
    begin
        Marks.SetCorrective(SalesHeader);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Cancel Posted Sales Cr. Memo", OnAfterCreateCopyDocument, '', false, false)]
    local procedure MarkSalesInvoice(var SalesHeader: Record "Sales Header")
    var
        Marks: Codeunit "Doc. Check Mark ori";
    begin
        Marks.SetCorrective(SalesHeader);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Correct Posted Purch. Invoice", OnAfterCreateCorrectivePurchCrMemo, '', false, false)]
    local procedure MarkPurchaseCreditMemo(var PurchaseHeader: Record "Purchase Header")
    var
        Marks: Codeunit "Doc. Check Mark ori";
    begin
        Marks.SetCorrective(PurchaseHeader);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Cancel Posted Purch. Cr. Memo", OnRunOnBeforeRunPurchPost, '', false, false)]
    local procedure MarkPurchaseInvoice(var PurchaseHeader: Record "Purchase Header")
    var
        Marks: Codeunit "Doc. Check Mark ori";
    begin
        Marks.SetCorrective(PurchaseHeader);
    end;

    // ----- Marks: a release that is a part of a posting -----

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Sales-Post", OnBeforeReleaseSalesDoc, '', false, false)]
    local procedure MarkSalesRelease(var SalesHeader: Record "Sales Header")
    var
        Marks: Codeunit "Doc. Check Mark ori";
    begin
        Marks.SetInPosting(SalesHeader);
    end;

    // The release works on a copy, so the mark on the posting's own variable is removed here.
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Sales-Post", OnAfterReleaseSalesDoc, '', false, false)]
    local procedure UnmarkSalesRelease(var SalesHeader: Record "Sales Header")
    var
        Marks: Codeunit "Doc. Check Mark ori";
    begin
        Marks.TakeInPosting(SalesHeader);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Purch.-Post", OnBeforeReleasePurchDoc, '', false, false)]
    local procedure MarkPurchaseRelease(var PurchHeader: Record "Purchase Header")
    var
        Marks: Codeunit "Doc. Check Mark ori";
    begin
        Marks.SetInPosting(PurchHeader);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Purch.-Post", OnAfterReleasePurchDoc, '', false, false)]
    local procedure UnmarkPurchaseRelease(var PurchHeader: Record "Purchase Header")
    var
        Marks: Codeunit "Doc. Check Mark ori";
    begin
        Marks.TakeInPosting(PurchHeader);
    end;

    // The linked drop shipment order, which can still be Open. The mark is also removed when it was Released already.
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Sales-Post", OnUpdateAssosOrderPostingNosOnBeforeReleasePurchaseDocument, '', false, false)]
    local procedure MarkLinkedPurchaseRelease(var PurchOrderHeader: Record "Purchase Header")
    var
        Marks: Codeunit "Doc. Check Mark ori";
    begin
        Marks.SetInPosting(PurchOrderHeader);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Sales-Post", OnUpdateAssosOrderPostingNosOnAfterReleasePurchaseDocument, '', false, false)]
    local procedure UnmarkLinkedPurchaseRelease(var PurchOrderHeader: Record "Purchase Header")
    var
        Marks: Codeunit "Doc. Check Mark ori";
    begin
        Marks.TakeInPosting(PurchOrderHeader);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Purch.-Post", OnUpdateAssosOrderPostingNosOnBeforeReleaseSalesHeader, '', false, false)]
    local procedure MarkLinkedSalesRelease(var SalesOrderHeader: Record "Sales Header")
    var
        Marks: Codeunit "Doc. Check Mark ori";
    begin
        Marks.SetInPosting(SalesOrderHeader);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Purch.-Post", OnUpdateAssosOrderPostingNosOnAfterReleaseSalesHeader, '', false, false)]
    local procedure UnmarkLinkedSalesRelease(var SalesOrderHeader: Record "Sales Header")
    var
        Marks: Codeunit "Doc. Check Mark ori";
    begin
        Marks.TakeInPosting(SalesOrderHeader);
    end;

    var
        ApprovalTok: Label 'release by an approval', Locked = true;
        CancelOrCorrectTok: Label 'cancel or correct a posted document', Locked = true;
}
