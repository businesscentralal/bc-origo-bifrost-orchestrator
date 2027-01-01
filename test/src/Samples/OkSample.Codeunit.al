namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.IO;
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
        if Rec."Parameter String" = 'GROUP519' then
            RunGroup519(Rec);
        if Rec."Parameter String" = 'RUN519' then
            RunStandalone519(Rec);
        if Rec."Parameter String".StartsWith(PlaybookTok) then
            RunPlaybook519(Rec);
        if Rec."Parameter String".StartsWith(DeleteTok) then
            DeleteEntry616(Rec);
    end;

    var
        BatchHook: Record "Copy Table Mapping ori";
        HookAction: Text;
        HookSeconds: Integer;
        HolderSession: Integer;
        CopiedEntries: Integer;
        OwnerChecks: Integer;
        DefaultTimeout: Boolean;
        HolderStarted: DateTime;
        WaitedForRelease: Boolean;
        WaitForRelease: Boolean;
        TableChecks: Integer;
        Response519: Text;
        HoldsRun: Boolean;
        HeldEntryNo: Integer;
        FailAtCheck: Integer;
        BatchSleep: Integer;
        PlaybookTok: Label 'PLAYBOOK519|', Locked = true;
        LockTok: Label 'LOCK498|', Locked = true;
        DeleteTok: Label 'DELETE616|', Locked = true;
        RolledBackErr: Label 'X616 rolled back', Locked = true;
        HeldTok: Label 'X498-HELD', Locked = true;
        Playbook612Tok: Label 'BIFT-612', Locked = true;

    local procedure HoldLock(Job: Record "Job Queue Entry")
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        Filler: Record "Copy Marker Line Target ori";
        Deletes: Codeunit "Copy Delete Registry ori";
        Seconds: Integer;
        Index: Integer;
        EntryNo: Integer;
    begin
        Evaluate(Seconds, Job."Parameter String".Split('|').Get(3));
        case Job."Parameter String".Split('|').Get(2) of
            'UNRELATED519':
                begin
                    Deletes.BeginGroup();
                    RunGroup519(Job);
                    Sleep(Seconds * 1000);
                    Error('');
                end;
            'KEYMAP616':
                begin
                    // Key map rows only: no other lock can make the deleting session wait.
                    Mapping.Get(Job."Record ID to Process");
                    Evaluate(EntryNo, Job."Parameter String".Split('|').Get(4), 9);
                    InsertKeyMapRows616(Mapping.ID, EntryNo, HeldRows616());
                    Sleep(Seconds * 1000);
                    Error('');
                end;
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
            'VERSION':
                begin
                    // The owner saves the mapping while the copy waits for its lock.
                    Mapping.LockTable();
                    Mapping.Get(Job."Record ID to Process");
                    Mapping.Description := HeldTok;
                    Mapping.Modify(false);
                    Sleep(Seconds * 1000);
                    Mapping.Description := '';
                    // #496: Description does not change Version; save a real configuration change.
                    Mapping."Batch Size" := Mapping."Batch Size" + 1;
                    Mapping.Modify(true);
                    Commit();
                end;
            'TARGET':
                begin
                    HoldTarget(Target);
                    Sleep(Seconds * 1000);
                    Error('');
                end;
            'TRANSFORM612':
                begin
                    HoldTransform612();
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

    /// <summary>#616: deletes the given Data Exchange entry. ROLLBACK raises an error after the delete; SHORT waits 1 second for a lock instead of 10.</summary>
    local procedure DeleteEntry616(Job: Record "Job Queue Entry")
    var
        DataExch: Record "Data Exch.";
        KeyMap: Record Origo.Bifrost.Orchestrator."Copy Key Map ori";
        EntryNo: Integer;
    begin
        Evaluate(EntryNo, Job."Parameter String".Split('|').Get(3), 9);
        if Job."Parameter String".Split('|').Get(2) = 'SHORT' then
            Database.LockTimeoutDuration(1);
        DataExch.Get(EntryNo);
        DataExch.Delete(true);
        if Job."Parameter String".Split('|').Get(2) <> 'ROLLBACK' then
            exit;
        KeyMap.SetRange("Data Exch. Entry No.", EntryNo);
        // Another text than the expected one when the rows were not deleted before the rollback.
        if DataExch.Get(EntryNo) or not KeyMap.IsEmpty() then
            Error('The entry or its key map rows were not deleted');
        Error(RolledBackErr);
    end;

    /// <summary>The error that DELETE616|ROLLBACK raises after the entry and its rows were deleted.</summary>
    internal procedure GetRolledBackText616(): Text
    begin
        exit(RolledBackErr);
    end;

    /// <summary>#616: adds key map rows of one mapping and one Data Exchange entry.</summary>
    internal procedure InsertKeyMapRows616(MappingId: Guid; EntryNo: Integer; Rows: Integer)
    var
        KeyMap: Record Origo.Bifrost.Orchestrator."Copy Key Map ori";
        Index: Integer;
    begin
        for Index := 1 to Rows do begin
            KeyMap.Init();
            KeyMap."Mapping ID" := MappingId;
            KeyMap."Source SystemId" := CreateGuid();
            KeyMap."Target SystemId" := CreateGuid();
            KeyMap."Data Exch. Entry No." := EntryNo;
            KeyMap.Insert();
        end;
    end;

    /// <summary>The number of key map rows that the KEYMAP616 holder keeps uncommitted.</summary>
    internal procedure HeldRows616(): Integer
    begin
        exit(5);
    end;

    /// <summary>#616: starts a holder session with uncommitted key map rows of this mapping and entry, and nothing else.</summary>
    internal procedure StartKeyMapHolder(Mapping: Record "Copy Table Mapping ori"; EntryNo: Integer; Seconds: Integer)
    begin
        HeldEntryNo := EntryNo;
        StartHolder(Mapping, 'KEYMAP616', Seconds);
    end;

    /// <summary>True while the holder session runs.</summary>
    internal procedure IsHolderActive(): Boolean
    begin
        exit(Session.IsSessionActive(HolderSession));
    end;

    local procedure RunGroup519(Job: Record "Job Queue Entry")
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Engine: Codeunit "Internal Copy Table ori";
    begin
        Mapping.Get(Job."Record ID to Process");
        Engine.ExecuteInGroup(Mapping.ID, CopyRun);
    end;

    local procedure RunStandalone519(Job: Record "Job Queue Entry")
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyLib: Codeunit "Data Copy Tests ori";
    begin
        Mapping.Get(Job."Record ID to Process");
        Response519 := CopyLib.MsgDispatchText("Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLib.MsgConfirm(Mapping, 2));
    end;

    /// <summary>#519 AC2: a second session that starts one import playbook at the given time and holds its uncommitted rows for a moment.</summary>
    local procedure RunPlaybook519(Job: Record "Job Queue Entry")
    var
        GroupFixture: Codeunit "Effect Contract Fixture ori";
        CopyLib: Codeunit "Data Copy Tests ori";
        Request: JsonObject;
        StartAt: DateTime;
    begin
        // The fixture and the subscribers are per session.
        GroupFixture.SetCommitGroupWrite(false);
        DefaultTimeout := true;
        BatchSleep := 750;
        BindSubscription(this);
        Evaluate(StartAt, Job."Parameter String".Split('|').Get(3), 9);
        if StartAt > CurrentDateTime() then
            Sleep(StartAt - CurrentDateTime());
        Request.Add('playbookCode', Job."Parameter String".Split('|').Get(2));
        // The stand-in steps carry no Success condition.
        Request.Add('ignoreWarnings', true);
        CopyLib.MsgDispatchText("Message Type ori"::"Orchestrator.Playbook.Run", Request);
        UnbindSubscription(this);
    end;

    /// <summary>The response of the last RUN519 on this instance.</summary>
    internal procedure GetResponse519(): Text
    begin
        exit(Response519);
    end;

    local procedure HoldTarget(var Target: Record "Copy Marker Target ori")
    begin
        Target.LockTable();
        Target.ModifyAll(Value, HeldTok, false);
    end;

    local procedure HoldTransform612()
    var
        Transform: Record "Playbook Transform ori";
    begin
        Transform.LockTable();
        Transform.SetRange("Playbook Code", Playbook612Tok);
        Transform.ModifyAll("Argument 2", HeldTok, false);
    end;

    local procedure IsTransformHeld612(): Boolean
    var
        Transform: Record "Playbook Transform ori";
    begin
        Transform.ReadIsolation := IsolationLevel::ReadUncommitted;
        Transform.SetRange("Playbook Code", Playbook612Tok);
        Transform.SetRange("Argument 2", HeldTok);
        exit(not Transform.IsEmpty());
    end;

    /// <summary>#612: the next playbook run meets a lock on its Transform rows. The lock starts with the run, after the playbook was verified.</summary>
    internal procedure HookTransform612()
    begin
        HookAction := 'TRANSFORM612';
    end;

    [EventSubscriber(ObjectType::Table, Database::"Playbook Instance ori", 'OnAfterInsertEvent', '', false, false)]
    local procedure HoldTransformOfRun612()
    var
        NoMapping: Record "Copy Table Mapping ori";
    begin
        if HookAction <> 'TRANSFORM612' then
            exit;
        HookAction := '';
        StartHolder(NoMapping, 'TRANSFORM612', 60);
        Database.LockTimeoutDuration(1);
    end;

    /// <summary>Starts the holder session and returns when it has the lock. Actions: MAPPING, BADVIEW, VERSION, TARGET, TRANSFORM612, DEADLOCK.</summary>
    internal procedure StartHolder(Mapping: Record "Copy Table Mapping ori"; NewAction: Text; Seconds: Integer)
    var
        TempJob: Record "Job Queue Entry" temporary;
        Started: DateTime;
    begin
        TempJob."Parameter String" := CopyStr(LockTok + NewAction + '|' + Format(Seconds, 0, 9) + '|' + Format(HeldEntryNo, 0, 9), 1, MaxStrLen(TempJob."Parameter String"));
        TempJob."Record ID to Process" := Mapping.RecordId();
        HoldsRun := NewAction = 'UNRELATED519';
        StartSession(HolderSession, Codeunit::"Ok Sample", CompanyName(), TempJob);
        Started := CurrentDateTime();
        while not IsHeld(Mapping.ID) do begin
            if CurrentDateTime() - Started > 20000 then
                Error('The holder session did not take the lock');
            Sleep(100);
        end;
        HolderStarted := CurrentDateTime();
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

    internal procedure IsHeld(MappingId: Guid): Boolean
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        KeyMap: Record Origo.Bifrost.Orchestrator."Copy Key Map ori";
    begin
        SelectLatestVersion();
        // #616: this holder writes only key map rows.
        if HeldEntryNo <> 0 then begin
            KeyMap.ReadIsolation := IsolationLevel::ReadUncommitted;
            KeyMap.SetRange("Mapping ID", MappingId);
            KeyMap.SetRange("Data Exch. Entry No.", HeldEntryNo);
            exit(KeyMap.Count() = HeldRows616());
        end;
        // #519: this holder writes no mapping row; its uncommitted Completed run row shows that it holds its locks.
        if HoldsRun then begin
            CopyRun.ReadIsolation := IsolationLevel::ReadUncommitted;
            CopyRun.SetRange("Mapping ID", MappingId);
            CopyRun.SetRange(Status, CopyRun.Status::Completed);
            exit(not CopyRun.IsEmpty());
        end;
        Mapping.ReadIsolation := IsolationLevel::ReadUncommitted;
        Mapping.SetRange(ID, MappingId);
        Mapping.SetRange(Description, HeldTok);
        Target.ReadIsolation := IsolationLevel::ReadUncommitted;
        Target.SetRange(Value, HeldTok);
        exit(not Mapping.IsEmpty() or not Target.IsEmpty() or IsTransformHeld612());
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
        if BatchSleep > 0 then
            Sleep(BatchSleep);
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
        // The first try checks the owner at once; a check after 5 seconds belongs to the next try.
        if not WaitForRelease then
            exit;
        if CurrentDateTime() - HolderStarted > 5000 then begin
            WaitForRelease := false;
            WaitUntilReleased();
            WaitedForRelease := true;
        end;
    end;

    local procedure WaitUntilReleased()
    begin
        while IsHeld(BatchHook.ID) do begin
            if CurrentDateTime() - HolderStarted > 60000 then
                Error('The holder session kept the lock');
            Sleep(100);
        end;
    end;

    /// <summary>The second try of a start begins after the holder session has saved the mapping. The first try waits the 10 seconds of the platform.</summary>
    internal procedure DelaySecondTry(Mapping: Record "Copy Table Mapping ori")
    begin
        BatchHook := Mapping;
        DefaultTimeout := true;
        WaitForRelease := true;
    end;

    /// <summary>True when the copy timed out on the lock and began a second try.</summary>
    internal procedure HasDelayedSecondTry(): Boolean
    begin
        exit(WaitedForRelease);
    end;

    /// <summary>Keeps the 10 seconds of the platform, so a deadlock is found before the timeout.</summary>
    internal procedure UseDefaultTimeout()
    begin
        DefaultTimeout := true;
    end;

    /// <summary>Target table checks since the last ResetTableChecks. The engine also makes them for each row, in a preview too.</summary>
    internal procedure GetTableChecks(): Integer
    begin
        exit(TableChecks);
    end;

    internal procedure ResetTableChecks()
    begin
        TableChecks := 0;
    end;

    /// <summary>The given target table check fails with an ordinary error and the next one meets the lock on the target.</summary>
    internal procedure FailThenLock(AtCheck: Integer)
    begin
        FailAtCheck := AtCheck;
        TableChecks := 0;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Copy Mapping Check ori", OnCollectDeniedCopyTargets, '', false, false)]
    local procedure FailOrLockRow()
    var
        Target: Record "Copy Marker Target ori";
    begin
        TableChecks += 1;
        if FailAtCheck = 0 then
            exit;
        if TableChecks = FailAtCheck then
            Error('An ordinary row error');
        if TableChecks <> FailAtCheck + 1 then
            exit;
        Database.LockTimeoutDuration(1);
        // The same isolation as the row read of a preview, which opens no write transaction.
        Target.ReadIsolation := IsolationLevel::ReadCommitted;
        Target.FindFirst();
        Target.TestField("No.");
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
