namespace Origo.Bifrost.Orchestrator.Test;

using Microsoft.Foundation.BatchProcessing;
using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.Threading;

/// <summary>
/// Test library codeunit that intercepts Job Queue Entry creation and execution for testing.
/// </summary>
codeunit 96413 "Library Orchestrator"
{
    EventSubscriberInstance = Manual;
    Access = Internal;

    trigger OnRun()
    begin
    end;

    /// <summary>Creates the Orchestrator setup row when the tenant has none, as opening the setup page does, so a test does not rely on tenant state.</summary>
    procedure EnsureSchedulerSetup()
    var
        SchedulerSetup: Record "Scheduler Setup ori";
    begin
        SchedulerSetup.OnOpenEmptyRec();
    end;

    /// <summary>Declares only the owned copy fixture amount write-once while this manual subscriber is bound.</summary>
    /// <param name="Enabled">Whether to enable the restrictive fixture rule.</param>
    procedure SetCopyAmountWriteOnce(Enabled: Boolean)
    begin
        CopyAmountWriteOnce := Enabled;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Message Argument ori", 'OnAfterIsFieldWriteOnceForDataRecords', '', false, false)]
    local procedure RestrictCopyAmount(TableNo: Integer; FieldNo: Integer; Force: Boolean; var IsWriteOnce: Boolean)
    begin
        if CopyAmountWriteOnce and (TableNo = Database::"Test Copy Child ori") and (FieldNo = 3) then
            IsWriteOnce := true;
    end;

    /// <summary>Restricts only owned Test Run Marker fields/tables while this subscriber is bound.</summary>
    /// <param name="ReadField">Hide Source from generic readers.</param>
    /// <param name="WriteTable">Refuse generic writes to the marker table.</param>
    procedure SetTableDataRestrictions(ReadField: Boolean; WriteTable: Boolean)
    begin
        TableDataReadField := ReadField;
        TableDataWriteTable := WriteTable;
        TableDataReadTable := false;
        TableDataWriteField := false;
        TableDataInsert := false;
    end;

    /// <summary>Closes only the story #344 marker fixture through Foundation's public events.</summary>
    procedure SetTableDataAccess(ReadTable: Boolean; WriteField: Boolean; InsertTable: Boolean)
    begin
        TableDataReadTable := ReadTable;
        TableDataWriteField := WriteField;
        TableDataInsert := InsertTable;
    end;

    /// <summary>Also refuses writes to one chosen field while this manual subscriber is bound (#480).</summary>
    /// <param name="TableNo">The table of the field.</param>
    /// <param name="FieldNo">The restricted field.</param>
    procedure SetTableDataFieldRestriction(TableNo: Integer; FieldNo: Integer)
    begin
        RestrictedTableNo := TableNo;
        RestrictedFieldNo := FieldNo;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Message Argument ori", 'OnAfterIsTableReadRestrictedForDataRecords', '', false, false)]
    local procedure RestrictTableDataReadTable(TableNo: Integer; var IsRestricted: Boolean)
    begin
        if TableDataReadTable and (TableNo = Database::"Test Run Marker") then
            IsRestricted := true;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Message Argument ori", 'OnAfterIsFieldWriteRestrictedForDataRecords', '', false, false)]
    local procedure RestrictTableDataWriteField(TableNo: Integer; FieldNo: Integer; Force: Boolean; var IsRestricted: Boolean)
    begin
        if TableDataWriteField and (TableNo = Database::"Test Run Marker") and (FieldNo = 2) then
            IsRestricted := true;
        if (TableNo = RestrictedTableNo) and (FieldNo = RestrictedFieldNo) then
            IsRestricted := true;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Message Argument ori", 'OnAfterIsTableInsertRestrictedForDataRecords', '', false, false)]
    local procedure RestrictTableDataInsert(TableNo: Integer; RecRef: RecordRef; Force: Boolean; IdentityInsert: Boolean; var IsRestricted: Boolean)
    begin
        if TableDataInsert and (TableNo = Database::"Test Run Marker") then
            IsRestricted := true;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Message Argument ori", 'OnAfterIsFieldReadRestrictedForDataRecords', '', false, false)]
    local procedure RestrictTableDataReadField(TableNo: Integer; FieldNo: Integer; var IsRestricted: Boolean)
    begin
        if TableDataReadField and (TableNo = Database::"Test Run Marker") and (FieldNo = 2) then
            IsRestricted := true;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Message Argument ori", 'OnAfterIsTableWriteRestrictedForDataRecords', '', false, false)]
    local procedure RestrictTableDataWriteTable(TableNo: Integer; Force: Boolean; var IsRestricted: Boolean)
    begin
        if TableDataWriteTable and (TableNo = Database::"Test Run Marker") then
            IsRestricted := true;
    end;

    var
        TempJobQueueEntry: Record "Job Queue Entry" temporary;
        RestrictedTableNo: Integer;
        RestrictedFieldNo: Integer;
        DoNotHandleCodeunitJobQueueEnqueueEvent: Boolean;
        DoNotHandleTableJobQueueEntryEvent: Boolean;
        DoNotHandleSendNotificationEvent: Boolean;
        TrackingJobQueueEntryID: Guid;
        CopyAmountWriteOnce: Boolean;
        TableDataReadTable: Boolean;
        TableDataWriteField: Boolean;
        TableDataInsert: Boolean;
        TableDataReadField: Boolean;
        TableDataWriteTable: Boolean;
        MultipleTrackJobQueueEntryErr: Label 'Can''t track multiple job queue entries';
        DoNotSkipProcessBatchInBackground: Boolean;

    procedure SetDoNotHandleCodeunitJobQueueEnqueueEvent(NewDoNotHandleCodeunitJobQueueEnqueueEvent: Boolean)
    begin
        DoNotHandleCodeunitJobQueueEnqueueEvent := NewDoNotHandleCodeunitJobQueueEnqueueEvent;
    end;

    procedure SetDoNotHandleTableJobQueueEntryEvent(NewDoNotHandleTableJobQueueEntryEvent: Boolean)
    begin
        DoNotHandleTableJobQueueEntryEvent := NewDoNotHandleTableJobQueueEntryEvent;
    end;

    procedure SetDoNotHandleSendNotificationEvent(NewDoNotHandleSendNotificationEvent: Boolean)
    begin
        DoNotHandleSendNotificationEvent := NewDoNotHandleSendNotificationEvent;
    end;

    procedure SetTrackingJobQueueEntry(JobQueueEntry: Record "Job Queue Entry")
    begin
        if not IsNullGuid(TrackingJobQueueEntryID) then
            Error(MultipleTrackJobQueueEntryErr);

        TrackingJobQueueEntryID := JobQueueEntry.ID;
    end;

    procedure GetCollectedJobQueueEntries(var TempJobQueueEntryDst: Record "Job Queue Entry" temporary)
    begin
        TempJobQueueEntryDst.Copy(TempJobQueueEntry, true);
    end;

    procedure FindAndRunJobQueueEntryByRecordId(RecordIdToProcess: RecordId)
    begin
        FindAndRunJobQueueEntryByRecordId(RecordIdToProcess, false);
    end;

    procedure FindAndRunJobQueueEntryByRecordId(RecordIdToProcess: RecordId; WithErrorHandler: Boolean)
    var
        JobQueueEntry: Record "Job Queue Entry";
    begin
#pragma warning disable AA0210
        JobQueueEntry.SetRange("Record ID to Process", RecordIdToProcess);
#pragma warning restore AA0210
        JobQueueEntry.FindSet();
        JobQueueEntry.Status := JobQueueEntry.Status::Ready;
        JobQueueEntry.Modify();
        if WithErrorHandler then begin
#pragma warning disable PTE0007
#pragma warning disable AA0248
#pragma warning disable AA0161
#pragma warning disable AS0058
            asserterror RunJobQueueDispatcher(JobQueueEntry);
#pragma warning restore AS0058
#pragma warning restore AA0161
#pragma warning restore AA0248
#pragma warning restore PTE0007
            RunJobQueueErrorHandler(JobQueueEntry);
        end
        else
            RunJobQueueDispatcher(JobQueueEntry);
    end;

    procedure RunJobQueueDispatcher(var JobQueueEntry: Record "Job Queue Entry")
    begin
        Codeunit.Run(Codeunit::"Job Queue Dispatcher", JobQueueEntry);
    end;

    procedure RunJobQueueErrorHandler(var JobQueueEntry: Record "Job Queue Entry")
    begin
        Codeunit.Run(Codeunit::"Job Queue Error Handler", JobQueueEntry);
    end;

    procedure RunSendNotification(JobQueueEntry: Record "Job Queue Entry")
    begin
        Codeunit.Run(Codeunit::"Job Queue - Send Notification", JobQueueEntry);
    end;

    procedure SetDoNotSkipProcessBatchInBackground(NewDoNotSkipProcessBatchInBackground: Boolean)
    begin
        DoNotSkipProcessBatchInBackground := NewDoNotSkipProcessBatchInBackground;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Job Queue - Enqueue", 'OnBeforeJobQueueScheduleTask', '', false, false)]
    local procedure HandleCodeunitJobQueueEnqueueEventOnBeforeJobQueueScheduleTask(var JobQueueEntry: Record "Job Queue Entry"; var DoNotScheduleTask: Boolean)
    begin
        if DoNotHandleCodeunitJobQueueEnqueueEvent then
            exit;

        DoNotScheduleTask := true;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Job Queue Entry", 'OnBeforeScheduleTask', '', false, false)]
    local procedure HandleTableJobQueueEntryEventOnBeforeJobQueueScheduleTask(var JobQueueEntry: Record "Job Queue Entry"; var TaskGUID: Guid)
    begin
        if DoNotHandleTableJobQueueEntryEvent then
            exit;

        TaskGUID := CreateGuid();
    end;

    [EventSubscriber(ObjectType::Table, Database::"Job Queue Entry", 'OnAfterInsertEvent', '', false, false)]
    local procedure CollectJobQueueEntryOnAfterInsertEvent(var Rec: Record "Job Queue Entry"; RunTrigger: Boolean)
    begin
        if Rec.IsTemporary then
            exit;

        if not IsNullGuid(TrackingJobQueueEntryID) then
            exit;

        TempJobQueueEntry.TransferFields(Rec);
        TempJobQueueEntry.Insert();
    end;

    [EventSubscriber(ObjectType::Table, Database::"Job Queue Entry", 'OnAfterModifyEvent', '', false, false)]
    local procedure CollectJobQueueEntryOnAfterModifyEvent(var Rec: Record "Job Queue Entry"; var xRec: Record "Job Queue Entry"; RunTrigger: Boolean)
    var
        IsRecRegistered: Boolean;
    begin
        if Rec.IsTemporary then
            exit;

        if not IsNullGuid(TrackingJobQueueEntryID) then
            exit;

        IsRecRegistered := TempJobQueueEntry.Get(Rec.ID);
        TempJobQueueEntry.TransferFields(Rec);
        if IsRecRegistered then
            TempJobQueueEntry.Modify()
        else
            TempJobQueueEntry.Insert();
    end;

    [EventSubscriber(ObjectType::Table, Database::"Job Queue Entry", 'OnAfterInsertEvent', '', false, false)]
    local procedure CollectTrackingJobQueueEntryOnAfterInsertEvent(var Rec: Record "Job Queue Entry"; RunTrigger: Boolean)
    begin
        if Rec.IsTemporary then
            exit;

        if IsNullGuid(TrackingJobQueueEntryID) then
            exit;

        if Rec.ID <> TrackingJobQueueEntryID then
            exit;

        TempJobQueueEntry.TransferFields(Rec);
        TempJobQueueEntry.ID := CreateGuid();
        TempJobQueueEntry.Insert();
    end;

    [EventSubscriber(ObjectType::Table, Database::"Job Queue Entry", 'OnAfterModifyEvent', '', false, false)]
    local procedure CollectTrackingJobQueueEntryOnAfterModifyEvent(var Rec: Record "Job Queue Entry"; var xRec: Record "Job Queue Entry"; RunTrigger: Boolean)
    begin
        if Rec.IsTemporary then
            exit;

        if IsNullGuid(TrackingJobQueueEntryID) then
            exit;

        if Rec.ID <> TrackingJobQueueEntryID then
            exit;

        TempJobQueueEntry.TransferFields(Rec);
        TempJobQueueEntry.ID := CreateGuid();
        TempJobQueueEntry.Insert();
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Batch Processing Mgt.", 'OnBeforeBatchShouldBeProcessedInBackground', '', false, false)]
    local procedure OnBeforeBatchShouldBeProcessedInBackgroundHandler(var IsProcessed: Boolean)
    begin
        IsProcessed := not DoNotSkipProcessBatchInBackground;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Job Queue Entry", 'OnBeforeTryRunJobQueueSendNotification', '', false, false)]
    local procedure OnBeforeTryRunJobQueueSendNotification(var JobQueueEntry: Record "Job Queue Entry"; var IsHandled: Boolean)
    begin
        if DoNotHandleSendNotificationEvent then
            exit;

        IsHandled := true;
        RunSendNotification(JobQueueEntry);
    end;
}
