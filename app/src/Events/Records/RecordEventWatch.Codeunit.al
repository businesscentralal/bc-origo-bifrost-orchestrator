namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;
using System.Environment;

/// <summary>Listens to the database triggers of the tables that an enabled line watches, and reports the record events.</summary>
codeunit 10035622 "Record Event Watch ori"
{
    Access = Internal;
    InherentPermissions = X;
    InherentEntitlements = X;

    /// <summary>Business Central asks once in a session for each table, so a new table is watched only in new sessions.</summary>
    [EventSubscriber(ObjectType::Codeunit, Codeunit::GlobalTriggerManagement, OnAfterGetDatabaseTableTriggerSetup, '', false, false)]
    local procedure WatchTables(TableId: Integer; var OnDatabaseInsert: Boolean; var OnDatabaseModify: Boolean; var OnDatabaseDelete: Boolean; var OnDatabaseRename: Boolean)
    var
        RecordCheck: Codeunit "Record Event Check ori";
        Watched: List of [Integer];
    begin
        if CompanyName() = '' then
            exit;
        if not RecordCheck.TryGetWatched(TableId, Watched) then
            exit;
        if Watched.Contains("Bifrost Event Type ori"::"RecordInserted ori".AsInteger()) then
            OnDatabaseInsert := true;
        if Watched.Contains("Bifrost Event Type ori"::"RecordModified ori".AsInteger()) then
            OnDatabaseModify := true;
        if Watched.Contains("Bifrost Event Type ori"::"RecordDeleted ori".AsInteger()) then
            OnDatabaseDelete := true;
        if Watched.Contains("Bifrost Event Type ori"::"RecordRenamed ori".AsInteger()) then
            OnDatabaseRename := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::GlobalTriggerManagement, OnAfterOnDatabaseInsert, '', false, false)]
    local procedure Inserted(RecRef: RecordRef)
    begin
        Report("Bifrost Event Type ori"::"RecordInserted ori", RecRef, RecRef);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::GlobalTriggerManagement, OnAfterOnDatabaseModify, '', false, false)]
    local procedure Modified(RecRef: RecordRef)
    begin
        Report("Bifrost Event Type ori"::"RecordModified ori", RecRef, RecRef);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::GlobalTriggerManagement, OnAfterOnDatabaseDelete, '', false, false)]
    local procedure Deleted(RecRef: RecordRef)
    begin
        Report("Bifrost Event Type ori"::"RecordDeleted ori", RecRef, RecRef);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::GlobalTriggerManagement, OnAfterOnDatabaseRename, '', false, false)]
    local procedure Renamed(RecRef: RecordRef; xRecRef: RecordRef)
    begin
        Report("Bifrost Event Type ori"::"RecordRenamed ori", RecRef, xRecRef);
    end;

    /// <summary>All own reading is in try functions, so a fault here never stops the change.</summary>
    local procedure Report(EventType: Enum "Bifrost Event Type ori"; RecRef: RecordRef; xRecRef: RecordRef)
    var
        RecordCheck: Codeunit "Record Event Check ori";
        Events: Codeunit "Bifrost Events ori";
        LineCodes: List of [Code[20]];
        Values: JsonObject;
    begin
        if not RecordCheck.TryFindLines(EventType, RecRef, LineCodes) then
            exit;
        if LineCodes.Count() = 0 then
            exit;
        if RecordCheck.Collect(LineCodes, EventType, RecRef, xRecRef, Values) then
            Events.Raise(EventType, RecRef, Values);
    end;
}
