namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost.Orchestrator;
using System.Threading;
/// <summary>
/// Sample codeunit used in tests to register and run a basic job queue scheduler entry.
/// </summary>
codeunit 96410 "Ok Sample"
{
    Access = Internal;
    TableNo = "Job Queue Entry";
    EventSubscriberInstance = Manual;

    trigger OnRun()
    begin
        // #498: a second session that holds the locks of a copy; a plain sample job has no parameter.
        if Rec."Parameter String".StartsWith(LockTok) then
            HoldLock(Rec);
    end;

    var
        BatchHook: Record "Copy Table Mapping ori";
        HookAction: Text;
        HookSeconds: Integer;
        HolderSession: Integer;
        CopiedEntries: Integer;
        OwnerChecks: Integer;
        DefaultTimeout: Boolean;
        LockTok: Label 'LOCK498|', Locked = true;
        HeldTok: Label 'X498-HELD', Locked = true;

    local procedure HoldLock(Job: Record "Job Queue Entry")
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        Filler: Record "Copy Marker Line Target ori";
        Seconds: Integer;
        Index: Integer;
    begin
        Evaluate(Seconds, Job."Parameter String".Split('|').Get(3));
        case Job."Parameter String".Split('|').Get(2) of
            'MAPPING', 'BADVIEW':
                begin
                    Mapping.LockTable();
                    Mapping.Get(Job."Record ID to Process");
                    Mapping.Description := HeldTok;
                    // A view on a field that the test session may not read: the next check must answer Policy.
                    if Job."Parameter String".Contains('BADVIEW') then
                        Mapping."Source Table View" := 'WHERE(Value=CONST(ZX-LEAK-1))';
                    Mapping.Modify(false);
                    Sleep(Seconds * 1000);
                    if Job."Parameter String".Contains('BADVIEW') then
                        Commit()
                    else
                        Error('');
                end;
            'TARGET':
                begin
                    HoldTarget(Target);
                    Sleep(Seconds * 1000);
                    Error('');
                end;
            'DEADLOCK':
                begin
                    // More log than the copy has, so the database picks the copy as the victim.
                    for Index := 1 to 500 do begin
                        Filler.Init();
                        Filler."No." := 498000 + Index;
                        Filler.Insert(false);
                    end;
                    HoldTarget(Target);
                    Sleep(Seconds * 1000);
                    Mapping.LockTable();
                    Mapping.Get(Job."Record ID to Process");
                    Mapping.Modify(false);
                    Error('');
                end;
        end;
    end;

    local procedure HoldTarget(var Target: Record "Copy Marker Target ori")
    begin
        Target.LockTable();
        Target.ModifyAll(Value, HeldTok, false);
    end;

    /// <summary>Starts the holder session and returns when it has the lock. Actions: MAPPING, BADVIEW, TARGET, DEADLOCK.</summary>
    internal procedure StartHolder(Mapping: Record "Copy Table Mapping ori"; NewAction: Text; Seconds: Integer)
    var
        TempJob: Record "Job Queue Entry" temporary;
        Started: DateTime;
    begin
        TempJob."Parameter String" := CopyStr(LockTok + NewAction + '|' + Format(Seconds, 0, 9), 1, MaxStrLen(TempJob."Parameter String"));
        TempJob."Record ID to Process" := Mapping.RecordId();
        StartSession(HolderSession, Codeunit::"Ok Sample", CompanyName(), TempJob);
        Started := CurrentDateTime();
        while not IsHeld(Mapping.ID) do begin
            if CurrentDateTime() - Started > 20000 then
                Error('The holder session did not take the lock');
            Sleep(100);
        end;
    end;

    /// <summary>Ends the holder session and waits until its lock is gone.</summary>
    internal procedure StopHolder(MappingId: Guid)
    var
        Started: DateTime;
    begin
        if Session.IsSessionActive(HolderSession) then
            StopSession(HolderSession);
        Started := CurrentDateTime();
        while IsHeld(MappingId) do begin
            if CurrentDateTime() - Started > 30000 then
                Error('The holder session kept the lock');
            Sleep(100);
        end;
    end;

    local procedure IsHeld(MappingId: Guid): Boolean
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
    begin
        SelectLatestVersion();
        Mapping.ReadIsolation := IsolationLevel::ReadUncommitted;
        Mapping.SetRange(ID, MappingId);
        Mapping.SetRange(Description, HeldTok);
        Target.ReadIsolation := IsolationLevel::ReadUncommitted;
        Target.SetRange(Value, HeldTok);
        exit(not Mapping.IsEmpty() or not Target.IsEmpty());
    end;

    /// <summary>Starts the holder after the first committed batch of the mapping.</summary>
    internal procedure HookFirstBatch(Mapping: Record "Copy Table Mapping ori"; NewAction: Text; Seconds: Integer)
    begin
        BatchHook := Mapping;
        HookAction := NewAction;
        HookSeconds := Seconds;
    end;

    /// <summary>Rows the engine began to copy, rolled back ones included.</summary>
    internal procedure GetCopiedEntries(): Integer
    begin
        exit(CopiedEntries);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Internal Copy Table ori", 'OnAfterCopyBatch', '', false, false)]
    local procedure HoldAfterFirstBatch(MappingId: Guid; BatchNo: Integer)
    begin
        if (HookAction = '') or (MappingId <> BatchHook.ID) or (BatchNo <> 1) then
            exit;
        StartHolder(BatchHook, HookAction, HookSeconds);
        HookAction := '';
    end;

    /// <summary>The lock timeout does not carry over into an engine scope, so the owner check inside it sets 1 second instead of 10. The header lock is taken before this check and still waits 10 seconds.</summary>
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Copy Mapping Check ori", 'OnBeforeGetCallerUserSecurityId', '', false, false)]
    local procedure ShortenLockTimeout()
    begin
        if not DefaultTimeout then
            Database.LockTimeoutDuration(1);
        OwnerChecks += 1;
    end;

    /// <summary>Keeps the 10 seconds of the platform, so a deadlock is found before the timeout.</summary>
    internal procedure UseDefaultTimeout()
    begin
        DefaultTimeout := true;
    end;

    /// <summary>Engine scopes and entry checks so far; a scope that is tried again counts again.</summary>
    internal procedure GetOwnerChecks(): Integer
    begin
        exit(OwnerChecks);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Internal Copy Table ori", 'OnBeforeCopyEntry', '', false, false)]
    local procedure CountCopiedEntry()
    begin
        CopiedEntries += 1;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Scheduled Entry ori", 'OnRegisterJobQueueCodeunits', '', false, false)]
    local procedure Table_RMJobQueueEntrySetup_OnRegisterJobQueueCodeunits(Rec: Record "Scheduled Entry ori")
    begin
        RegisteOkSampleJobQueue(Rec);
    end;

    local procedure RegisteOkSampleJobQueue(Rec: Record "Scheduled Entry ori")
    begin
        if Rec.Get(GetJobQueueID()) then exit;

        Rec.Init();
        Rec.ID := GetJobQueueID();
        Rec."Object Type to Run" := Rec."Object Type to Run"::Codeunit;
        Rec."Object ID to Run" := Codeunit::"Ok Sample";
        Rec."Earliest Start Date/Time" := CurrentDateTime;
        Rec.Blocked := false;
        Rec."No. of Minutes between Runs" := 1440;
        Rec."Run on Mondays" := true;
        Rec.Insert();
    end;

    procedure GetJobQueueID(): Guid
    begin
        exit('c951010f-3cc6-4be8-a151-d35eee1add93');
    end;
}
