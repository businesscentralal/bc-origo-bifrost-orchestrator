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
/// Reports the standard Business Central events. One codeunit, because the object range of the app is full.
/// Posted documents: reported inside the posting transaction, after everything is posted and before the commit. The
/// events named OnAfterPost... come after the commit, so they are not used.
/// Released and reopened: a release that posting makes itself gives no event. Posting marks the document, and the
/// release that starts next takes the mark. Every new start replaces the earlier state.
/// Approvals: reported from the changes of the approval entry, so documents, journals and master data are covered in one
/// place. Approved is raised when an entry changes to Approved, once per entry; entries the workflow closes by itself
/// are left out. OnApproveApprovalRequest is not the source: Business Central can raise it again for an approved entry.
/// </summary>
codeunit 10035529 "Playbook BC Event Sources ori"
{
    Access = Internal;
    SingleInstance = true;
    InherentPermissions = X;
    InherentEntitlements = X;
    Permissions = tabledata "Approval Entry" = r;

    var
        Previous: Dictionary of [Integer, Integer];
        ClosedByWorkflow: List of [Integer];
        SelfApproved: List of [Integer];
        InPosting: Text;
        Mark: Text;

    // ----- Posted documents -----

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
        StartRelease(SalesKey(SalesHeader));
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Release Purchase Document", OnBeforeReleasePurchaseDoc, '', false, false)]
    local procedure OnPurchaseReleaseStarts(var PurchaseHeader: Record "Purchase Header")
    begin
        StartRelease(PurchaseKey(PurchaseHeader));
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

    local procedure StartRelease(DocumentKey: Text)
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

    // ----- Approvals -----

    [EventSubscriber(ObjectType::Table, Database::"Approval Entry", OnAfterInsertEvent, '', false, false)]
    local procedure OnEntryInserted(var Rec: Record "Approval Entry")
    begin
        if Rec.IsTemporary() then
            exit;
        // The sender's own entry is inserted as Approved before the entries that still wait exist, so it is reported
        // when they do: at the first request, or when BC reports the approval of a request with no other entry.
        if (Rec.Status = Rec.Status::Approved) and (Rec."Approver ID" = Rec."Sender ID") then begin
            SelfApproved.Add(Rec."Entry No.");
            exit;
        end;
        ApprovalChanged(Rec, -1);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Approval Entry", OnBeforeModifyEvent, '', false, false)]
    local procedure OnEntryModifying(var Rec: Record "Approval Entry")
    var
        Stored: Record "Approval Entry";
    begin
        if Rec.IsTemporary() then
            exit;
        if Previous.ContainsKey(Rec."Entry No.") then
            Previous.Remove(Rec."Entry No.");
        if not Stored.ReadPermission() then
            exit;
        Stored.SetLoadFields(Status);
        if Stored.Get(Rec."Entry No.") then
            Previous.Add(Rec."Entry No.", Stored.Status.AsInteger());
    end;

    [EventSubscriber(ObjectType::Table, Database::"Approval Entry", OnAfterModifyEvent, '', false, false)]
    local procedure OnEntryModified(var Rec: Record "Approval Entry")
    var
        PreviousStatus: Integer;
    begin
        if Rec.IsTemporary() then
            exit;
        if not Previous.Get(Rec."Entry No.", PreviousStatus) then
            exit;
        Previous.Remove(Rec."Entry No.");
        ApprovalChanged(Rec, PreviousStatus);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Approvals Mgmt.", OnApproveApprovalRequestsForRecordOnBeforeApprovalEntryToUpdateModify, '', false, false)]
    local procedure OnWorkflowClosesEntry(var ApprovalEntryToUpdate: Record "Approval Entry")
    begin
        ClosedByWorkflow.Add(ApprovalEntryToUpdate."Entry No.");
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Approvals Mgmt.", OnApproveApprovalRequest, '', false, false)]
    local procedure OnApprovalRequestApproved(var ApprovalEntry: Record "Approval Entry")
    begin
        if SelfApproved.Remove(ApprovalEntry."Entry No.") then
            RaiseApproval(Enum::"Bifrost Event Type ori"::ApprovalApproved, ApprovalEntry);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Approvals Mgmt.", OnAfterRejectSelectedApprovalRequest, '', false, false)]
    local procedure OnEntryRejected(var ApprovalEntry: Record "Approval Entry")
    begin
        if ApprovalEntry.IsTemporary() or (ApprovalEntry.Status <> ApprovalEntry.Status::Rejected) then
            exit;
        RaiseApproval(Enum::"Bifrost Event Type ori"::ApprovalRejected, ApprovalEntry);
    end;

    local procedure ApprovalChanged(Entry: Record "Approval Entry"; PreviousStatus: Integer)
    var
        ByWorkflow: Boolean;
    begin
        ByWorkflow := ClosedByWorkflow.Remove(Entry."Entry No.");
        if PreviousStatus = Entry.Status.AsInteger() then
            exit;
        case Entry.Status of
            Entry.Status::Open:
                begin
                    RaiseApproval(Enum::"Bifrost Event Type ori"::ApprovalRequested, Entry);
                    RaiseSelfApproved(Entry);
                end;
            Entry.Status::Approved:
                if not ByWorkflow then
                    RaiseApproval(Enum::"Bifrost Event Type ori"::ApprovalApproved, Entry);
        end;
    end;

    local procedure RaiseSelfApproved(Requested: Record "Approval Entry")
    var
        Entry: Record "Approval Entry";
        EntryNo: Integer;
    begin
        if (SelfApproved.Count() = 0) or not Entry.ReadPermission() then
            exit;
        foreach EntryNo in SelfApproved.GetRange(1, SelfApproved.Count()) do
            if Entry.Get(EntryNo) then
                if (Entry."Record ID to Approve" = Requested."Record ID to Approve") and
                   (Entry."Workflow Step Instance ID" = Requested."Workflow Step Instance ID")
                then begin
                    SelfApproved.Remove(EntryNo);
                    RaiseApproval(Enum::"Bifrost Event Type ori"::ApprovalApproved, Entry);
                end;
    end;

    local procedure RaiseApproval(EventType: Enum "Bifrost Event Type ori"; Entry: Record "Approval Entry")
    var
        EventValues: Codeunit "Playbook Event Values ori";
        Events: Codeunit "Bifrost Events ori";
        MainRecord: RecordRef;
    begin
        MainRecord.GetTable(Entry);
        Events.Raise(EventType, MainRecord, EventValues.Approval(EventType, Entry));
    end;
}
