namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;
using System.Automation;

/// <summary>
/// Reports approvals from the changes of the approval entry, so documents, journals and master data are covered in one
/// place. Approved is raised when an entry changes to Approved, once per entry; entries the workflow closes by itself
/// are left out. OnApproveApprovalRequest is not the source: Business Central can raise it again for an approved entry.
/// </summary>
codeunit 10035531 "Playbook Event Approval ori"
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
        Changed(Rec, -1);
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
        Changed(Rec, PreviousStatus);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Approvals Mgmt.", OnApproveApprovalRequestsForRecordOnBeforeApprovalEntryToUpdateModify, '', false, false)]
    local procedure OnWorkflowClosesEntry(var ApprovalEntryToUpdate: Record "Approval Entry")
    begin
        ClosedByWorkflow.Add(ApprovalEntryToUpdate."Entry No.");
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Approvals Mgmt.", OnApproveApprovalRequest, '', false, false)]
    local procedure OnRequestApproved(var ApprovalEntry: Record "Approval Entry")
    begin
        if SelfApproved.Remove(ApprovalEntry."Entry No.") then
            Raise(Enum::"Bifrost Event Type ori"::ApprovalApproved, ApprovalEntry);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Approvals Mgmt.", OnAfterRejectSelectedApprovalRequest, '', false, false)]
    local procedure OnEntryRejected(var ApprovalEntry: Record "Approval Entry")
    begin
        if ApprovalEntry.IsTemporary() or (ApprovalEntry.Status <> ApprovalEntry.Status::Rejected) then
            exit;
        Raise(Enum::"Bifrost Event Type ori"::ApprovalRejected, ApprovalEntry);
    end;

    local procedure Changed(Entry: Record "Approval Entry"; PreviousStatus: Integer)
    var
        ByWorkflow: Boolean;
    begin
        ByWorkflow := ClosedByWorkflow.Remove(Entry."Entry No.");
        if PreviousStatus = Entry.Status.AsInteger() then
            exit;
        case Entry.Status of
            Entry.Status::Open:
                begin
                    Raise(Enum::"Bifrost Event Type ori"::ApprovalRequested, Entry);
                    RaiseSelfApproved(Entry);
                end;
            Entry.Status::Approved:
                if not ByWorkflow then
                    Raise(Enum::"Bifrost Event Type ori"::ApprovalApproved, Entry);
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
                    Raise(Enum::"Bifrost Event Type ori"::ApprovalApproved, Entry);
                end;
    end;

    local procedure Raise(EventType: Enum "Bifrost Event Type ori"; Entry: Record "Approval Entry")
    var
        EventValues: Codeunit "Playbook Event Values ori";
        Events: Codeunit "Bifrost Events ori";
        MainRecord: RecordRef;
    begin
        MainRecord.GetTable(Entry);
        Events.Raise(EventType, MainRecord, EventValues.Approval(EventType, Entry));
    end;
}
