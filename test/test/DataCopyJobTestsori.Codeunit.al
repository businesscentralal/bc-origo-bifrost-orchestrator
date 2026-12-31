namespace Origo.Bifrost.Orchestrator.Test;

using Microsoft.Purchases.Payables;
using Microsoft.Sales.Customer;
using Microsoft.Sales.Receivables;
using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.Diagnostics;
using System.Environment;
using System.IO;
using System.TestLibraries.Utilities;
using System.Threading;
using System.Upgrade;
using System.Reflection;
using System.Security.AccessControl;
using System.Utilities;

/// <summary>
/// #356 the 12,000-line job copy and the #262 job-queue copy of one or all mappings.
/// Shared fixtures and event subscribers: codeunit 96476 "Data Copy Tests ori".
/// </summary>
codeunit 96408 "Data Copy Job Tests ori"
{
    Subtype = Test;
    RequiredTestIsolation = Disabled;
    TestPermissions = Disabled;

    var
        CopyLib: Codeunit "Data Copy Tests ori";
        Assert: Codeunit "Library Assert";
        ImportSessionTimeoutErr: Label 'An import session did not end in round %1', Locked = true;
        FirstImportCountMsg: Label 'Records of the first import in round %1', Locked = true;
        SecondImportCountMsg: Label 'Records of the second import in round %1', Locked = true;
        CountMismatchErr: Label '%1: expected %2, actual %3', Locked = true;
        RunsAfterRoundMsg: Label 'Runs of %1 after round %2', Locked = true;
        RunIncompleteErr: Label '%1 was not Completed in round %2. %3 %4', Locked = true;
        RunsInRoundMsg: Label 'Runs of %1 in round %2', Locked = true;
        CompletedRunsMsg: Label 'Completed runs of %1, three records each, after round %2', Locked = true;

    /// <summary>#519 AC1: an unrelated standalone copy completes before A releases its written mapping row.</summary>
    [Test]
    procedure AC519_UnrelatedStandaloneDoesNotWait()
    begin
        Unrelated519(false);
    end;

    /// <summary>#519 AC1: an unrelated Commit After Step copy completes while A remains uncommitted.</summary>
    [Test]
    procedure AC519_UnrelatedGroupDoesNotWait()
    begin
        Unrelated519(true);
    end;

    local procedure Unrelated519(InGroup: Boolean)
    var
        MappingA: Record "Copy Table Mapping ori";
        MappingB: Record "Copy Table Mapping ori";
        TempJob: Record "Job Queue Entry" temporary;
        Holder: Codeunit "Ok Sample";
        Runner: Codeunit "Ok Sample";
        Completed: Boolean;
        HeldBefore: Boolean;
        HeldAfter: Boolean;
        Failure: Text;
    begin
        CopyLib.MsgSetup(MappingB, 2);
        MappingB.Code := 'X519-B';
        MappingB.Atomic := true;
        MappingB.Modify(true);
        CopyLib.CreateMapping(MappingA, Database::"Test Copy Parent ori", Database::"Test Copy Child ori", 0, true);
        MappingA.Code := 'X519-A';
        MappingA.Atomic := true;
        MappingA.Modify(true);
        CopyLib.SetPrefixFilter(MappingA, 'X519-');
        Commit();
        Holder.StartHolder(MappingA, 'UNRELATED519', 60);
        HeldBefore := Holder.IsHeld(MappingA.ID);
        if InGroup then
            TempJob."Parameter String" := 'GROUP519'
        else
            TempJob."Parameter String" := 'RUN519';
        TempJob."Record ID to Process" := MappingB.RecordId();
        // B runs in its own scope, so A is stopped also when B raises an error.
        Completed := Runner.Run(TempJob);
        if not Completed then
            Failure := GetLastErrorText() + ' ' + GetLastErrorCallStack()
        else
            if not InGroup then begin
                Failure := Runner.GetResponse519();
                Completed := Failure.Contains('"status":"Success"');
            end;
        HeldAfter := Holder.IsHeld(MappingA.ID);
        Holder.StopHolder(MappingA.ID);
        CopyLib.DeleteMapping(MappingA);
        CopyLib.MsgCleanup();
        Assert.IsTrue(HeldBefore, 'A held its uncommitted copy run before B started');
        Assert.IsTrue(HeldAfter, 'A still held its uncommitted copy run when B had ended');
        Assert.IsTrue(Completed, 'B completed while A held its locks. ' + Failure);
    end;

    /// <summary>#519 AC2: two different import playbooks started together from two sessions, 20 overlapping rounds, all runs Completed with each import written exactly once.</summary>
    [Test]
    procedure AC519_TwoImportPlaybooksTwentyRounds()
    var
        Failure: Text;
        Attempts: Integer;
        Rounds: Integer;
    begin
        SetupImports519();
        repeat
            Attempts += 1;
            if RunRound519(Attempts, Failure) then
                Rounds += 1;
        until (Rounds = 20) or (Attempts = 30) or (Failure <> '');
        // The setup is committed: it is removed before the asserts, so also when a round failed.
        CleanupImports519();
        Commit();
        Assert.AreEqual('', Failure, 'Every run is Completed and wrote its records exactly once');
        Assert.AreEqual(20, Rounds, 'Rounds in which the two runs overlapped');
    end;

    local procedure SetupImports519()
    var
        MappingA: Record "Copy Table Mapping ori";
        MappingB: Record "Copy Table Mapping ori";
        Parent: Record "Test Copy Parent ori";
    begin
        CleanupImports519();
        CopyLib.ExchCreateDef('T353A519', false, 'LINE', 2);
        CopyLib.ExchMapping(MappingA, 'T519A', 'T353A519', 'LINE');
        CopyLib.ExchRule(MappingA, 1, 1, 0, '', '');
        CopyLib.ExchRule(MappingA, 2, 3, 0, '', '');
        CopyLib.ExchCreateDef('T353B519', false, 'LINE', 2);
        CopyLib.ExchMapping(MappingB, 'T519B', 'T353B519', 'LINE');
        MappingB.Validate("Destination Table ID", Database::"Test Copy Parent ori");
        MappingB.Modify(true);
        CopyLib.ExchRule(MappingB, 1, Parent.FieldNo(Code), 0, '', '');
        CopyLib.ExchRule(MappingB, 2, Parent.FieldNo(Description), 0, '', '');
        // Insert only: a second write of the same record would fail the run.
        SetAtomicInsertOnly519(MappingA);
        SetAtomicInsertOnly519(MappingB);
        BuildImport519('P519A', 'T353A519', 'T519A');
        BuildImport519('P519B', 'T353B519', 'T519B');
        Commit();
    end;

    local procedure SetAtomicInsertOnly519(var Mapping: Record "Copy Table Mapping ori")
    begin
        Mapping.Get(Mapping.ID);
        Mapping."Conflict Mode" := Mapping."Conflict Mode"::InsertOnly;
        Mapping.Atomic := true;
        Mapping.Modify(true);
    end;

    local procedure BuildImport519(PlaybookCode: Code[20]; DefCode: Code[20]; MappingCode: Code[20])
    var
        Step: Record "Playbook Step ori";
        Lib: Codeunit "Playbook Test Library ori";
        ImportTok: Label '{"mode":"write","source":"%1","item":"0","exchDef":"%2"}', Locked = true;
        CopyTok: Label '{"code":"%1","sourceFilter":{"dataExchEntryNo":"@30.entryNo"}}', Locked = true;
        DeleteTok: Label '{"mode":"write","source":"%1D","item":"0","entryNo":"@30.entryNo"}', Locked = true;
        StepNo: Integer;
    begin
        Lib.CreatePlaybook(PlaybookCode);
        Lib.AddStep(PlaybookCode, 30, "Playbook Step Type ori"::Action, "Message Type ori"::"DataExchange.Import.Test", StrSubstNo(ImportTok, PlaybookCode, DefCode), 0, '', 0);
        Lib.AddStep(PlaybookCode, 40, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.CopyMapping.Run", StrSubstNo(CopyTok, MappingCode), 0, '', 0);
        // The last member deletes the entry and commits the group (Commit After Step stays on).
        Lib.AddStep(PlaybookCode, 45, "Playbook Step Type ori"::Action, "Message Type ori"::"DataExchange.Entry.Delete.Test", StrSubstNo(DeleteTok, PlaybookCode), 0, '', 0);
        for StepNo := 30 to 40 do
            if Step.Get(PlaybookCode, StepNo) then begin
                Step."Commit After Step" := false;
                Step."Next Step No. (Success)" := 0;
                Step."Next Step No. (Failure)" := 0;
                if StepNo = 30 then
                    Step."Result Log Paths" := 'entryNo';
                Step.Modify();
            end;
    end;

    /// <summary>Runs both playbooks at once, checks both results and answers whether the two runs overlapped.</summary>
    local procedure RunRound519(Attempt: Integer; var Failure: Text): Boolean
    var
        InstanceA: Record "Playbook Instance ori";
        InstanceB: Record "Playbook Instance ori";
        Target: Record "Copy Exch Target ori";
        Parent: Record "Test Copy Parent ori";
        Marker: Record "Test Run Marker";
        SessionA: Integer;
        SessionB: Integer;
        Started: DateTime;
        StartAt: DateTime;
    begin
        Marker.SetFilter(Source, 'P519*');
        Marker.DeleteAll();
        Target.DeleteAll();
        Parent.SetFilter(Code, 'X361-*');
        Parent.DeleteAll();
        Commit();
        Started := CurrentDateTime();
        StartAt := Started + 2000;
        SessionA := StartImport519('P519A', StartAt);
        SessionB := StartImport519('P519B', StartAt);
        while Session.IsSessionActive(SessionA) or Session.IsSessionActive(SessionB) do begin
            if CurrentDateTime() - Started > 60000 then begin
                StopImport519(SessionA);
                StopImport519(SessionB);
                Failure := StrSubstNo(ImportSessionTimeoutErr, Attempt);
                exit(false);
            end;
            Sleep(100);
        end;
        SelectLatestVersion();
        GetRun519('P519A', Attempt, Started, InstanceA, Failure);
        GetRun519('P519B', Attempt, Started, InstanceB, Failure);
        CheckRun519('T519A', Attempt, Failure);
        CheckRun519('T519B', Attempt, Failure);
        CheckCount519(3, Target.Count(), StrSubstNo(FirstImportCountMsg, Attempt), Failure);
        CheckCount519(3, Parent.Count(), StrSubstNo(SecondImportCountMsg, Attempt), Failure);
        if Failure <> '' then
            exit(false);
        exit((InstanceA."Started At" < InstanceB."Completed At") and (InstanceB."Started At" < InstanceA."Completed At"));
    end;

    local procedure StartImport519(PlaybookCode: Code[20]; StartAt: DateTime) SessionNo: Integer
    var
        TempJob: Record "Job Queue Entry" temporary;
    begin
        TempJob."Parameter String" := CopyStr('PLAYBOOK519|' + PlaybookCode + '|' + Format(StartAt, 0, 9), 1, MaxStrLen(TempJob."Parameter String"));
        Assert.IsTrue(StartSession(SessionNo, Codeunit::"Ok Sample", CompanyName(), TempJob), 'The import session started');
    end;

    local procedure StopImport519(SessionNo: Integer)
    begin
        if Session.IsSessionActive(SessionNo) then
            if StopSession(SessionNo) then;
    end;

    /// <summary>Keeps the first difference; the test asserts it after its cleanup.</summary>
    local procedure CheckCount519(Expected: Integer; Actual: Integer; What: Text; var Failure: Text)
    begin
        if (Failure = '') and (Expected <> Actual) then
            Failure := StrSubstNo(CountMismatchErr, What, Expected, Actual);
    end;

    /// <summary>Every attempt left one more run of the playbook, and all of them are Completed.</summary>
    local procedure GetRun519(PlaybookCode: Code[20]; Attempt: Integer; Since: DateTime; var Instance: Record "Playbook Instance ori"; var Failure: Text)
    var
        StepLog: Record "Playbook Step Log ori";
        ErrorText: Text;
    begin
        Instance.SetRange("Playbook Code", PlaybookCode);
        CheckCount519(Attempt, Instance.Count(), StrSubstNo(RunsAfterRoundMsg, PlaybookCode, Attempt), Failure);
        Instance.SetFilter(Status, '<>%1', Instance.Status::Completed);
        if Instance.FindFirst() then begin
            StepLog.SetRange("Instance ID", Instance.ID);
            StepLog.SetFilter("Error Text", '<>%1', '');
            if StepLog.FindSet() then
                repeat
                    ErrorText += StepLog."Error Text" + ' | ';
                until StepLog.Next() = 0;
            if Failure = '' then
                Failure := StrSubstNo(RunIncompleteErr, PlaybookCode, Attempt, Instance."Error Text", ErrorText);
            exit;
        end;
        // The run of this round.
        Instance.SetRange(Status);
        Instance.SetFilter("Started At", '>=%1', Since);
        CheckCount519(1, Instance.Count(), StrSubstNo(RunsInRoundMsg, PlaybookCode, Attempt), Failure);
        if Instance.FindFirst() then;
    end;

    local procedure CheckRun519(MappingCode: Code[20]; Attempt: Integer; var Failure: Text)
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
    begin
        Mapping.SetRange(Code, MappingCode);
        Mapping.FindFirst();
        CopyRun.SetRange("Mapping ID", Mapping.ID);
        CopyRun.SetRange(Status, CopyRun.Status::Completed);
        CopyRun.SetRange(Inserted, 3);
        CheckCount519(Attempt, CopyRun.Count(), StrSubstNo(CompletedRunsMsg, MappingCode, Attempt), Failure);
    end;

    local procedure CleanupImports519()
    var
        Parent: Record "Test Copy Parent ori";
        Marker: Record "Test Run Marker";
        Lib: Codeunit "Playbook Test Library ori";
    begin
        Lib.Cleanup('P519A');
        Lib.Cleanup('P519B');
        Marker.SetFilter(Source, 'P519*');
        Marker.DeleteAll();
        Parent.SetFilter(Code, 'X361-*');
        Parent.DeleteAll();
        CopyLib.ExchCleanup();
    end;

    /// <summary>#616 AC1: an import deletes its own entry while another import holds uncommitted key map rows of another mapping and entry.</summary>
    [Test]
    procedure AC616_DeleteDoesNotWaitForAnotherImport()
    var
        MappingA: Record "Copy Table Mapping ori";
        MappingB: Record "Copy Table Mapping ori";
        Holder: Codeunit "Ok Sample";
        EntryA: Integer;
        EntryB: Integer;
        RowsAfter: Integer;
        Deleted: Boolean;
        EntryLeft: Boolean;
        HeldBefore: Boolean;
        HeldAfter: Boolean;
        ActiveAfter: Boolean;
        Failure: Text;
    begin
        // [GIVEN] Session A with uncommitted key map rows, and the committed entry and rows of B
        Setup616(MappingA, MappingB, EntryA, EntryB);
        Holder.InsertKeyMapRows616(MappingB.ID, EntryB, 3);
        Commit();
        Holder.StartKeyMapHolder(MappingA, EntryA, 60);
        HeldBefore := Holder.IsHeld(MappingA.ID);
        // [WHEN] B deletes its entry and commits, before A is stopped
        Deleted := Delete616('NORMAL', EntryB, Failure);
        // [THEN] B has finished and A still holds the same rows
        HeldAfter := Holder.IsHeld(MappingA.ID);
        ActiveAfter := Holder.IsHolderActive();
        EntryLeft := EntryExists616(EntryB);
        RowsAfter := CountRows616(MappingB.ID, EntryB);
        // StopHolder returns when the rows of A are gone: they were never committed.
        Holder.StopHolder(MappingA.ID);
        Cleanup616(MappingA, MappingB, EntryA, EntryB);
        Assert.IsTrue(HeldBefore, 'A held its uncommitted key map rows before B started');
        Assert.IsTrue(Deleted, 'B deleted its entry while A held its rows. ' + Failure);
        Assert.IsTrue(HeldAfter and ActiveAfter, 'A still held its uncommitted key map rows when B had ended');
        Assert.IsFalse(EntryLeft, 'The entry of B is deleted');
        Assert.AreEqual(0, RowsAfter, 'Key map rows of B');
    end;

    /// <summary>#616: uncommitted rows of the same entry are still waited for, so the delete never passes them by.</summary>
    [Test]
    procedure AC616_DeleteWaitsForRowsOfItsOwnEntry()
    var
        MappingA: Record "Copy Table Mapping ori";
        MappingB: Record "Copy Table Mapping ori";
        Common: Codeunit "Copy Msg Common ori";
        Holder: Codeunit "Ok Sample";
        EntryA: Integer;
        EntryB: Integer;
        Deleted: Boolean;
        EntryLeft: Boolean;
        IsLock: Boolean;
        Failure: Text;
    begin
        Setup616(MappingA, MappingB, EntryA, EntryB);
        Holder.StartKeyMapHolder(MappingA, EntryA, 60);
        Deleted := Delete616('SHORT', EntryA, Failure);
        IsLock := Common.IsLockCode(GetLastErrorCode());
        EntryLeft := EntryExists616(EntryA);
        Holder.StopHolder(MappingA.ID);
        Cleanup616(MappingA, MappingB, EntryA, EntryB);
        Assert.IsFalse(Deleted, 'The delete waits for the uncommitted rows of the same entry');
        Assert.IsTrue(IsLock, 'The delete ends with a lock error. ' + Failure);
        Assert.IsTrue(EntryLeft, 'The entry stays when its rows cannot be deleted');
    end;

    /// <summary>#616 AC2: only the rows of the deleted entry leave, in every mapping, with and without the delete trigger.</summary>
    [Test]
    procedure AC616_OnlyRowsOfTheDeletedEntryLeave()
    var
        MappingA: Record "Copy Table Mapping ori";
        MappingB: Record "Copy Table Mapping ori";
        DataExch: Record "Data Exch.";
        TempDataExch: Record "Data Exch." temporary;
        Holder: Codeunit "Ok Sample";
        EntryA: Integer;
        EntryB: Integer;
        Rows: List of [Integer];
        KeptBefore: Text;
        KeptAfter: Text;
    begin
        // [GIVEN] Rows of both entries in both mappings, and rows of no entry
        Setup616(MappingA, MappingB, EntryA, EntryB);
        Holder.InsertKeyMapRows616(MappingA.ID, EntryA, 2);
        Holder.InsertKeyMapRows616(MappingB.ID, EntryA, 3);
        Holder.InsertKeyMapRows616(MappingA.ID, EntryB, 4);
        Holder.InsertKeyMapRows616(MappingB.ID, EntryB, 5);
        Holder.InsertKeyMapRows616(MappingA.ID, 0, 1);
        KeptBefore := RowsText616(MappingA.ID, EntryA) + RowsText616(MappingB.ID, EntryA) + RowsText616(MappingA.ID, 0);
        // [WHEN] A temporary copy of the entry is deleted [THEN] every row stays
        TempDataExch."Entry No." := EntryB;
        TempDataExch.Insert(false);
        TempDataExch.Delete(false);
        Rows.Add(CountRows616(MappingA.ID, EntryB) + CountRows616(MappingB.ID, EntryB));
        // [WHEN] The entry is deleted [THEN] its rows leave both mappings and the other rows are the same
        DataExch.Get(EntryB);
        DataExch.Delete(true);
        Rows.Add(CountRows616(MappingA.ID, EntryB) + CountRows616(MappingB.ID, EntryB));
        KeptAfter := RowsText616(MappingA.ID, EntryA) + RowsText616(MappingB.ID, EntryA) + RowsText616(MappingA.ID, 0);
        // [WHEN] The other entry is deleted without its trigger [THEN] its rows leave too, and the rows of no entry stay
        DataExch.Get(EntryA);
        DataExch.Delete(false);
        Rows.Add(CountRows616(MappingA.ID, EntryA) + CountRows616(MappingB.ID, EntryA));
        Rows.Add(CountRows616(MappingA.ID, 0));
        Cleanup616(MappingA, MappingB, EntryA, EntryB);
        Assert.AreEqual(9, Rows.Get(1), 'A temporary record deletes no key map rows');
        Assert.AreEqual(0, Rows.Get(2), 'Rows of the deleted entry');
        Assert.AreEqual(KeptBefore, KeptAfter, 'Rows of the other entry and of no entry are untouched');
        Assert.AreEqual(0, Rows.Get(3), 'Rows of the entry that was deleted without its trigger');
        Assert.AreEqual(1, Rows.Get(4), 'Rows of no entry');
    end;

    /// <summary>#616 AC3: a rollback after the delete brings back the entry and its key map rows.</summary>
    [Test]
    procedure AC616_RollbackRestoresEntryAndRows()
    var
        MappingA: Record "Copy Table Mapping ori";
        MappingB: Record "Copy Table Mapping ori";
        Holder: Codeunit "Ok Sample";
        EntryA: Integer;
        EntryB: Integer;
        Deleted: Boolean;
        EntryLeft: Boolean;
        Failure: Text;
        RowsBefore: Text;
        RowsAfter: Text;
    begin
        Setup616(MappingA, MappingB, EntryA, EntryB);
        Holder.InsertKeyMapRows616(MappingB.ID, EntryB, 3);
        Commit();
        RowsBefore := RowsText616(MappingB.ID, EntryB);
        Deleted := Delete616('ROLLBACK', EntryB, Failure);
        EntryLeft := EntryExists616(EntryB);
        RowsAfter := RowsText616(MappingB.ID, EntryB);
        Cleanup616(MappingA, MappingB, EntryA, EntryB);
        Assert.IsFalse(Deleted, 'The transaction is rolled back');
        Assert.IsTrue(Failure.StartsWith(Holder.GetRolledBackText616()), 'Entry and rows were gone before the rollback. ' + Failure);
        Assert.IsTrue(EntryLeft, 'The entry is back');
        Assert.AreNotEqual('', RowsBefore, 'The entry had key map rows');
        Assert.AreEqual(RowsBefore, RowsAfter, 'The same key map rows are back');
    end;

    /// <summary>#616: a user with the copy execution set deletes an entry without key map rows, and the rows of another entry stay.</summary>
    [Test]
    procedure AC616_RestrictedUserDeletesEntryWithoutRows()
    var
        MappingA: Record "Copy Table Mapping ori";
        MappingB: Record "Copy Table Mapping ori";
        Holder: Codeunit "Ok Sample";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        EntryA: Integer;
        EntryB: Integer;
        RowsAfter: Integer;
        Deleted: Boolean;
        EntryLeft: Boolean;
        Lowered: Boolean;
        Failure: Text;
    begin
        Setup616(MappingA, MappingB, EntryA, EntryB);
        Holder.InsertKeyMapRows616(MappingA.ID, EntryA, 3);
        Commit();
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetExactPermissionSet('D365 BASIC');
        // The right to delete a Data Exchange entry.
        LowerPermissions.AddPermissionSet('D365 BASIC ISV');
        LowerPermissions.AddPermissionSet('BIFROST CopyExec ori');
        LowerPermissions.AddPermissionSet('Orch T Execute ori');
        Lowered := LowerPermissions.HasChangedPermissions();
        Deleted := Delete616('NORMAL', EntryB, Failure);
        LowerPermissions.SetOutsideO365Scope();
        LowerPermissions.StopLoggingNAVPermissions();
        RowsAfter := CountRows616(MappingA.ID, EntryA);
        EntryLeft := EntryExists616(EntryB);
        Cleanup616(MappingA, MappingB, EntryA, EntryB);
        Assert.IsTrue(Lowered, 'Permissions must be lowered');
        Assert.IsTrue(Deleted, 'The restricted user deletes the entry. ' + Failure);
        Assert.IsFalse(EntryLeft, 'The entry is deleted');
        Assert.AreEqual(3, RowsAfter, 'Key map rows of the other entry');
    end;

    local procedure Setup616(var MappingA: Record "Copy Table Mapping ori"; var MappingB: Record "Copy Table Mapping ori"; var EntryA: Integer; var EntryB: Integer)
    begin
        CopyLib.CreateMapping(MappingA, Database::"Test Copy Parent ori", Database::"Test Copy Child ori", 0, true);
        CopyLib.CreateMapping(MappingB, Database::"Test Copy Parent ori", Database::"Test Copy Child ori", 0, true);
        EntryA := CopyLib.ExchNewEntry('', false);
        EntryB := CopyLib.ExchNewEntry('', false);
        Commit();
    end;

    /// <summary>Deletes the entry in its own scope, so the test can stop the holder and clean up also after an error.</summary>
    local procedure Delete616(HowToDelete: Text; EntryNo: Integer; var Failure: Text): Boolean
    var
        TempJob: Record "Job Queue Entry" temporary;
        Runner: Codeunit "Ok Sample";
    begin
        TempJob."Parameter String" := CopyStr('DELETE616|' + HowToDelete + '|' + Format(EntryNo, 0, 9), 1, MaxStrLen(TempJob."Parameter String"));
        if Runner.Run(TempJob) then
            exit(true);
        Failure := GetLastErrorText() + ' ' + GetLastErrorCallStack();
    end;

    local procedure EntryExists616(EntryNo: Integer): Boolean
    var
        DataExch: Record "Data Exch.";
    begin
        DataExch.SetRange("Entry No.", EntryNo);
        exit(not DataExch.IsEmpty());
    end;

    local procedure CountRows616(MappingId: Guid; EntryNo: Integer): Integer
    var
        KeyMap: Record Origo.Bifrost.Orchestrator."Copy Key Map ori";
    begin
        KeyMap.ReadIsolation := IsolationLevel::ReadUncommitted;
        KeyMap.SetRange("Mapping ID", MappingId);
        KeyMap.SetRange("Data Exch. Entry No.", EntryNo);
        exit(KeyMap.Count());
    end;

    /// <summary>The key map rows with their system IDs, so a row that was deleted and added again is another row.</summary>
    local procedure RowsText616(MappingId: Guid; EntryNo: Integer) Result: Text
    var
        KeyMap: Record Origo.Bifrost.Orchestrator."Copy Key Map ori";
    begin
        KeyMap.SetRange("Mapping ID", MappingId);
        KeyMap.SetRange("Data Exch. Entry No.", EntryNo);
        if KeyMap.FindSet() then
            repeat
                Result += Format(KeyMap.SystemId, 0, 4) + Format(KeyMap."Source SystemId", 0, 4) + Format(KeyMap."Target SystemId", 0, 4);
            until KeyMap.Next() = 0;
    end;

    local procedure Cleanup616(var MappingA: Record "Copy Table Mapping ori"; var MappingB: Record "Copy Table Mapping ori"; EntryA: Integer; EntryB: Integer)
    var
        KeyMap: Record Origo.Bifrost.Orchestrator."Copy Key Map ori";
        DataExch: Record "Data Exch.";
    begin
        KeyMap.SetFilter("Mapping ID", '%1|%2', MappingA.ID, MappingB.ID);
        KeyMap.DeleteAll();
        DataExch.SetFilter("Entry No.", '%1|%2', EntryA, EntryB);
        DataExch.DeleteAll(true);
        CopyLib.DeleteMapping(MappingA);
        CopyLib.DeleteMapping(MappingB);
        Commit();
    end;

    /// <summary>#519: a group member stamps Last Copy Time only after the group has committed.</summary>
    [Test]
    procedure AC519_GroupTimeIsWrittenAfterTheCommit()
    begin
        GroupTime519(false);
    end;

    /// <summary>#519: the stamp never takes over a mapping that another user has saved.</summary>
    [Test]
    procedure AC519_GroupTimeIsNotWrittenForAnotherOwner()
    begin
        GroupTime519(true);
    end;

    local procedure GroupTime519(OwnerChanged: Boolean)
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Engine: Codeunit "Internal Copy Table ori";
        Deletes: Codeunit "Copy Delete Registry ori";
        Caller: Codeunit "Data Copy Tests ori";
        TimeBeforeCommit: DateTime;
    begin
        CopyLib.MsgSetup(Mapping, 2);
        Mapping.Atomic := true;
        Mapping.Modify(true);
        Commit();
        Deletes.BeginGroup();
        Engine.ExecuteInGroup(Mapping.ID, CopyRun);
        Mapping.Get(Mapping.ID);
        TimeBeforeCommit := Mapping."Last Copy Time";
        Commit();
        if OwnerChanged then begin
            Caller.NativeSetCaller(CreateGuid());
            BindSubscription(Caller);
        end;
        Engine.WriteGroupCopyTimes();
        if OwnerChanged then
            UnbindSubscription(Caller);
        Deletes.Reset();
        Mapping.Get(Mapping.ID);
        CopyLib.MsgCleanup();
        Assert.AreEqual(0DT, TimeBeforeCommit, 'No mapping write before the commit');
        if OwnerChanged then
            Assert.AreEqual(0DT, Mapping."Last Copy Time", 'Not written when the owner differs')
        else
            Assert.AreEqual(CopyRun."Finished At", Mapping."Last Copy Time", 'The finish time of the run');
    end;

    /// <summary>AC06: the job queue copies the mapping in Record ID to Process, or every non-manual mapping.</summary>
    [Test]
    procedure AC06_JobQueueCopiesOneOrAllNonManual()
    var
        ManualMapping: Record "Copy Table Mapping ori";
        Child: Record "Test Copy Child ori";
        JobQueueEntry: Record "Job Queue Entry";
        Prefix: Code[10];
    begin
        CopyLib.ResetFixtures();
        // [GIVEN] One manual mapping Parent -> Child with coverage
        CopyLib.AddCoverage(Database::"Test Copy Child ori");
        Prefix := CopyLib.NewPrefix();
        CopyLib.InsertParent(Prefix + '1', 'Job', 7);
        CopyLib.CreateMapping(ManualMapping, Database::"Test Copy Parent ori", Database::"Test Copy Child ori", 0, true);
        CopyLib.SetPrefixFilter(ManualMapping, Prefix);
        Commit();

        // [WHEN] The job runs for all mappings
        JobQueueEntry.Init();
        Codeunit.Run(Codeunit::"Copy Table Job Queue ori", JobQueueEntry);
        // [THEN] The manual mapping is skipped
        Assert.IsFalse(Child.Get(Prefix + '1'), 'Manual Copy mappings are not part of the all-mappings job');

        // [WHEN] The job runs for that one mapping
        JobQueueEntry."Record ID to Process" := ManualMapping.RecordId();
        Codeunit.Run(Codeunit::"Copy Table Job Queue ori", JobQueueEntry);
        // [THEN] It is copied
        Assert.IsTrue(Child.Get(Prefix + '1'), 'The job copies the mapping in Record ID to Process');
        Assert.AreEqual(7, Child.Amount, 'Mapped value copied');

        CopyLib.DeleteMapping(ManualMapping);
        CopyLib.CleanupRows(Prefix);
        CopyLib.RemoveCoverage(Database::"Test Copy Child ori");
        Commit();
    end;

    // ---- #356: open-table import as a background job, CopyRun.Get by jobQueueEntryId, and the playbook poll (ruling 7832189086). ----

    /// <summary>#356 AC1/AC4: a 12,000-row Data Exchange entry is queued with atomic:true, runs as the job without setup mode, ends Completed with Inserted = Preview sourceMatched, and never reads the second entry.</summary>
    [Test]
    procedure AC356_AC1_AC4_Job12000Completed()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Target: Record "Copy Exch Target ori";
        Job: Record "Job Queue Entry";
        Response: JsonObject;
        RunItem: JsonObject;
        JobId: Guid;
        EntryA: Integer;
        EntryB: Integer;
        LineNo: Integer;
        Matched: Integer;
    begin
        // [GIVEN] entry A with 12,000 lines and entry B with two lines of the same definition, an empty target
        CopyLib.Exch354Setup(Mapping, EntryA, EntryB, 'X356-B', 'X356-C');
        for LineNo := 3 to 12000 do
            CopyLib.ExchField(EntryA, 'LINE', LineNo, 1, '', '', 'X356-A' + Format(LineNo, 0, 9));
        Commit();
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", CopyLib.Exch354Request(Mapping, EntryA, -1, 0));
        Matched := CopyLib.SourceMatched356(Response);
        Assert.AreEqual(12000, Matched, 'Preview sourceMatched is the full entry');
        // [WHEN] Enqueue with atomic:true, then the job runs with its Job Queue Entry
        JobId := CopyLib.Enqueue356(Mapping, EntryA, Matched, CopyLib.MsgGetInt(Response, 'version'), true);
        Job.Get(JobId);
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyRun.Get", CopyLib.JobRequest356(JobId, -1));
        CopyLib.MsgAssertSuccess(Response);
        Assert.AreEqual('Queued', CopyLib.MsgGetText(Response, 'runStatus'), 'No run row yet: Queued');
        Assert.IsFalse(CopyLib.MsgGetBool(Response, 'stopPolling'), 'Queued does not stop polling');
        Assert.IsTrue(Codeunit.Run(Codeunit::"Copy Table Job Queue ori", Job), 'Job runs: ' + GetLastErrorText());
        // [THEN] CopyRun.Get by jobQueueEntryId answers Completed, terminal, with the run counts
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyRun.Get", CopyLib.JobRequest356(JobId, 2));
        CopyLib.MsgAssertSuccess(Response);
        Assert.AreEqual('Completed', CopyLib.MsgGetText(Response, 'runStatus'), 'Completed');
        Assert.IsTrue(CopyLib.MsgGetBool(Response, 'terminal'), 'terminal');
        Assert.IsFalse(CopyLib.MsgGetBool(Response, 'timedOut'), 'not timed out');
        Assert.IsTrue(CopyLib.MsgGetBool(Response, 'stopPolling'), 'stopPolling');
        RunItem := CopyLib.FirstRun356(Response);
        Assert.IsTrue(CopyLib.MsgGetBool(RunItem, 'atomic'), 'atomic');
        Assert.AreEqual(Matched, CopyLib.MsgGetInt(RunItem, 'inserted') + CopyLib.MsgGetInt(RunItem, 'modified') + CopyLib.MsgGetInt(RunItem, 'skipped'), 'Counts equal Preview sourceMatched');
        Assert.AreEqual(Format(JobId, 0, 4), CopyLib.MsgGetText(RunItem, 'jobQueueEntryId'), 'Run names its job');
        CopyRun.SetRange("Job Queue Entry ID", JobId);
        Assert.AreEqual(1, CopyRun.Count(), 'The job stamped one run row');
        // AC4: only entry A was read
        Assert.AreEqual(12000, Target.Count(), 'Exactly entry A was written');
        Target.SetFilter(Code, 'X356-C*');
        Assert.IsTrue(Target.IsEmpty(), 'Entry B never read');
        CopyLib.Cleanup356(JobId);
    end;

    /// <summary>#498 AC1: only the two recorded platform codes are a lock.</summary>
    [Test]
    procedure AC498_OnlyTheRecordedCodesAreALock()
    var
        Common: Codeunit "Copy Msg Common ori";
    begin
        Assert.IsTrue(Common.IsLockCode('NDBCS:Deadlock'), 'deadlock');
        Assert.IsTrue(Common.IsLockCode('NDBCS:LockTimeout'), 'lock timeout');
        Assert.IsFalse(Common.IsLockCode('DB:RecordChanged'), 'changed by another user');
        Assert.IsFalse(Common.IsLockCode('NDBCS:DuplicateKey'), 'duplicate key');
        Assert.IsFalse(Common.IsLockCode('Dialog'), 'an Error call');
        Assert.IsFalse(Common.IsLockCode(''), 'no code');
    end;

    /// <summary>#498 AC1/AC2: a lock during the start checks answers Retryable in both languages, writes nothing, and the same call works after it.</summary>
    [Test]
    procedure AC498_StartLockAnswersRetryable()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Target: Record "Copy Marker Target ori";
        JobEntry: Record "Job Queue Entry";
        Holder: Codeunit "Ok Sample";
        OldLanguage: Integer;
    begin
        CopyLib.MsgSetup(Mapping, 2);
        OldLanguage := GlobalLanguage();
        BindSubscription(Holder);
        Holder.StartHolder(Mapping, 'MAPPING', 60);
        GlobalLanguage(1033);
        AssertRetryable("Message Type ori"::"Orchestrator.CopyMapping.Run", Mapping, 'Send the same call again after a moment.');
        GlobalLanguage(1039);
        AssertRetryable("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", Mapping, 'Sendu sama kall aftur eftir smástund.');
        GlobalLanguage(OldLanguage);
        UnbindSubscription(Holder);
        Holder.StopHolder(Mapping.ID);

        CopyRun.SetRange("Mapping ID", Mapping.ID);
        Assert.IsTrue(CopyRun.IsEmpty(), 'No run row');
        Assert.IsTrue(Target.IsEmpty(), 'No target row');
        JobEntry.SetRange("Record ID to Process", Mapping.RecordId());
        Assert.IsTrue(JobEntry.IsEmpty(), 'No job');
        CopyLib.MsgAssertSuccess(CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLib.MsgConfirm(Mapping, 2)));
        Assert.AreEqual(2, Target.Count(), 'The same call copies every row');
        CopyLib.MsgCleanup();
    end;

    /// <summary>#498 AC3: a lock that goes away during the tries completes the run with every row copied once.</summary>
    [Test]
    procedure AC498_ReleasedLockCompletesTheRun()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Target: Record "Copy Marker Target ori";
        Issue: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori";
        Holder: Codeunit "Ok Sample";
        Undisturbed: Codeunit "Ok Sample";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
    begin
        // [GIVEN] The number of scopes of the same run without a lock.
        SetupBatches(Mapping, 3);
        InsertTargets(3);
        BindSubscription(Undisturbed);
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        UnbindSubscription(Undisturbed);
        SetupBatches(Mapping, 3);
        InsertTargets(3);
        Holder.HookFirstBatch(Mapping, 'TARGET', 4);
        BindSubscription(Holder);
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        UnbindSubscription(Holder);
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'The run completes');
        Assert.IsTrue(Holder.GetOwnerChecks() > Undisturbed.GetOwnerChecks(), 'The locked batch was tried again');
        Assert.AreEqual(3, CopyRun.Modified, 'Every row once');
        Assert.AreEqual(3, CopyRun.Batches, 'Every batch once');
        Assert.AreEqual(0, CopyRun.Failed, 'No failed row');
        Assert.AreEqual(3, Target.Count(), 'Three target rows');
        Issue.SetRange("Run ID", CopyRun.ID);
        Assert.IsTrue(Issue.IsEmpty(), 'No issue for a lock that went away');
        CopyLib.MsgCleanup();
    end;

    /// <summary>#498 ruling 6: a mapping that its owner changes while the start waits for the lock is refused with VersionChanged and copies nothing.</summary>
    [Test]
    procedure AC498_ChangeDuringTheStartWaitIsRefused()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Target: Record "Copy Marker Target ori";
        Common: Codeunit "Copy Msg Common ori";
        Holder: Codeunit "Ok Sample";
        EmptyId: Guid;
        Version: Integer;
        ResultCode: Text;
    begin
        SetupBatches(Mapping, 3);
        Version := Mapping.Version;
        Holder.DelaySecondTry(Mapping);
        Holder.StartHolder(Mapping, 'VERSION', 20);
        BindSubscription(Holder);
        ResultCode := Common.Execute(Mapping.ID, EmptyId, false, CopyRun);
        UnbindSubscription(Holder);
        Holder.StopHolder(Mapping.ID);
        Assert.IsTrue(Holder.HasDelayedSecondTry(), 'The first try met the lock');
        Mapping.Get(Mapping.ID);
        Assert.IsTrue(Mapping.Version > Version, 'The mapping changed during the wait');
        Assert.AreEqual('VersionChanged', ResultCode, 'code');
        CopyRun.Reset();
        CopyRun.SetRange("Mapping ID", Mapping.ID);
        Assert.IsTrue(CopyRun.IsEmpty(), 'No run row');
        Assert.IsTrue(Target.IsEmpty(), 'No copied row');
        // A new call starts from the changed mapping.
        Assert.AreEqual('', Common.Execute(Mapping.ID, EmptyId, false, CopyRun), 'The next call runs');
        Assert.AreEqual(3, Target.Count(), 'The next call copies every row');
        CopyLib.MsgCleanup();
    end;

    /// <summary>#498: a preview that met a row error and then a lock leaves no issue behind for the next preview.</summary>
    [Test]
    procedure AC498_LockedPreviewLeavesNoIssues()
    var
        Mapping: Record "Copy Table Mapping ori";
        TempIssues: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori" temporary;
        Common: Codeunit "Copy Msg Common ori";
        Holder: Codeunit "Ok Sample";
        Response: JsonObject;
        Token: JsonToken;
        Inserted: Integer;
        Modified: Integer;
        Skipped: Integer;
        Checks: Integer;
    begin
        // [GIVEN] The number of target table checks of a preview that ends after the first row.
        CopyLib.MsgSetup(Mapping, 2);
        InsertTargets(1);
        BindSubscription(Holder);
        Assert.AreEqual('', Common.PreviewRows(Mapping.ID, false, false, 0, Inserted, Modified, Skipped, TempIssues), 'Undisturbed preview');
        Assert.AreEqual(2, Inserted + Modified, 'Both rows pass');
        Holder.ResetTableChecks();
        Assert.AreEqual('', Common.PreviewRows(Mapping.ID, false, false, 1, Inserted, Modified, Skipped, TempIssues), 'Preview of one row');
        Assert.AreEqual(1, Inserted + Modified, 'One row');
        Checks := Holder.GetTableChecks();

        // [GIVEN] A preview in which the first row fails and the next one meets the lock.
        Holder.FailThenLock(Checks);
        Holder.StartHolder(Mapping, 'TARGET', 60);
        Assert.AreEqual('RecordLocked', Common.PreviewRows(Mapping.ID, false, false, 0, Inserted, Modified, Skipped, TempIssues), 'The second row is locked');
        Assert.AreEqual(Checks + 1, Holder.GetTableChecks(), 'The first row failed before the lock');
        UnbindSubscription(Holder);
        Holder.StopHolder(Mapping.ID);

        // [WHEN] The same session previews again.
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", CopyLib.MsgRequest(Mapping.Code, 'simulate'));

        // [THEN] The preview has no issue.
        CopyLib.MsgAssertSuccess(Response);
        Assert.IsTrue(Response.Get('issues', Token), CopyLib.MsgJsonText(Response));
        Assert.AreEqual(0, Token.AsArray().Count(), CopyLib.MsgJsonText(Response));
        CopyLib.MsgCleanup();
    end;

    /// <summary>#498 AC3: a lock that stays stops the run with RecordLocked, also under SkipRow, and resume copies the rest.</summary>
    [Test]
    procedure AC498_LastingLockStopsAndResumes()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Target: Record "Copy Marker Target ori";
        Holder: Codeunit "Ok Sample";
        Body: JsonObject;
        Response: JsonObject;
        RunsText: Text;
        RunId: Text;
        OldLanguage: Integer;
    begin
        SetupBatches(Mapping, 3);
        InsertTargets(3);
        OldLanguage := GlobalLanguage();
        Holder.HookFirstBatch(Mapping, 'TARGET', 90);
        BindSubscription(Holder);
        Body := CopyLib.MsgConfirm(Mapping, 3);
        Body.Add('onError', 'SkipRow');
        GlobalLanguage(1033);
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Body);
        UnbindSubscription(Holder);
        Holder.StopHolder(Mapping.ID);

        CopyLib.MsgAssertSuccess(Response);
        RunId := CopyLib.MsgGetText(Response, 'runId');
        Assert.AreEqual('Stopped', CopyLib.MsgGetText(Response, 'runStatus'), 'runStatus');
        Assert.IsTrue(CopyLib.MsgGetText(Response, 'nextStep').Contains('resume ' + RunId), 'The next step names resume and the run');
        Assert.AreEqual(1, CopyLib.MsgGetCount(Response, 'modified'), 'The first batch is kept');
        Assert.AreEqual(0, CopyLib.MsgGetCount(Response, 'failed'), 'A locked row is not a failed row');
        CopyRun.Get(RunId);
        Assert.AreEqual(CopyRun."Issue Code"::RecordLocked, CopyRun."Issue Code", 'issue code');
        CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyRun.Get", CopyLib.MsgRunIdRequest(RunId)).WriteTo(RunsText);
        Assert.IsTrue(RunsText.Contains('"issueCode":"RecordLocked"') and RunsText.Contains('resume ' + RunId), 'CopyRun.Get: ' + RunsText);
        GlobalLanguage(1039);
        CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyRun.Get", CopyLib.MsgRunIdRequest(RunId)).WriteTo(RunsText);
        Assert.IsTrue(RunsText.Contains('Loknar lotur haldast') and RunsText.Contains('resume ' + RunId), 'CopyRun.Get 1039: ' + RunsText);
        GlobalLanguage(OldLanguage);

        Body := CopyLib.MsgConfirm(Mapping, 3);
        Body.Add('atomic', false);
        Body.Add('resume', RunId);
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Body);
        Assert.AreEqual('Completed', CopyLib.MsgGetText(Response, 'runStatus'), 'resume completes');
        Assert.IsFalse(Response.Contains('nextStep'), 'No next step after a completed run');
        Assert.AreEqual(3, CopyLib.MsgGetCount(Response, 'modified'), 'Every row once');
        Assert.AreEqual(3, Target.Count(), 'Three target rows');

        // [THEN] The next new run in this session starts at the first row, not at the checkpoint of the resume.
        Body := CopyLib.MsgConfirm(Mapping, 3);
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Body);
        Assert.AreEqual(3, CopyLib.MsgGetCount(Response, 'inserted') + CopyLib.MsgGetCount(Response, 'modified') + CopyLib.MsgGetCount(Response, 'skipped'), 'A new run reads every row');
        CopyLib.MsgCleanup();
    end;

    /// <summary>#498 AC3: the job entry point ends with RecordLocked, never with Policy, and its run can be resumed.</summary>
    [Test]
    procedure AC498_JobStopsWithRecordLocked()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        TempJob: Record "Job Queue Entry" temporary;
        Holder: Codeunit "Ok Sample";
        Engine: Codeunit "Internal Copy Table ori";
    begin
        SetupBatches(Mapping, 2);
        InsertTargets(2);
        TempJob."Record ID to Process" := Mapping.RecordId();
        TempJob."Parameter String" := CopyStr('ORI-VERSION=' + Format(Mapping.Version, 0, 9) + '|atomic=false', 1, MaxStrLen(TempJob."Parameter String"));
        Holder.HookFirstBatch(Mapping, 'TARGET', 90);
        BindSubscription(Holder);
        asserterror Codeunit.Run(Codeunit::"Copy Table Job Queue ori", TempJob);
        Assert.ExpectedError('ORI-COPY-RecordLocked');
        UnbindSubscription(Holder);
        Holder.StopHolder(Mapping.ID);
        Engine.SetAtomicOverride(false, false);
        CopyRun.SetRange("Mapping ID", Mapping.ID);
        CopyRun.FindFirst();
        Assert.AreEqual(CopyRun.Status::Stopped, CopyRun.Status, 'status');
        Assert.AreEqual(CopyRun."Issue Code"::RecordLocked, CopyRun."Issue Code", 'issue code');
        Engine.Execute(Mapping.ID, CopyRun.ID, false, CopyRun);
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'resume completes');
        Assert.AreEqual(2, CopyRun.Modified, 'Every row once');
        CopyLib.MsgCleanup();
    end;

    /// <summary>#498 AC1/AC3: a real deadlock that the copy loses is tried again and every row is copied once.</summary>
    [Test]
    procedure AC498_LostDeadlockIsTriedAgain()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Target: Record "Copy Marker Target ori";
        Holder: Codeunit "Ok Sample";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
    begin
        SetupBatches(Mapping, 1);
        InsertTargets(1);
        Holder.UseDefaultTimeout();
        BindSubscription(Holder);
        Holder.StartHolder(Mapping, 'DEADLOCK', 5);
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        UnbindSubscription(Holder);
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'The run completes');
        Assert.AreEqual(2, Holder.GetCopiedEntries(), 'The copy lost the deadlock once and was tried again');
        Assert.AreEqual(1, CopyRun.Modified, 'The row counts once');
        Target.Get(1);
        Assert.AreEqual('ZX-LEAK-1', Target.Value, 'copied value');
        CopyLib.MsgCleanup();
    end;

    /// <summary>#498 ruling 5: an atomic run is not repeated, rolls back and answers Retryable.</summary>
    [Test]
    procedure AC498_AtomicLockIsNotRepeated()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Target: Record "Copy Marker Target ori";
        Holder: Codeunit "Ok Sample";
        Body: JsonObject;
        Response: JsonObject;
    begin
        CopyLib.MsgSetup(Mapping, 2);
        InsertTargets(1);
        BindSubscription(Holder);
        Holder.StartHolder(Mapping, 'TARGET', 60);
        Body := CopyLib.MsgConfirm(Mapping, 2);
        Body.Add('atomic', true);
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Body);
        UnbindSubscription(Holder);
        Holder.StopHolder(Mapping.ID);
        Assert.AreEqual('Retryable', CopyLib.MsgGetText(Response, 'code'), CopyLib.MsgJsonText(Response));
        Assert.AreEqual('RecordLocked', CopyLib.MsgGetText(Response, 'received'), 'received');
        Assert.IsTrue(Holder.GetCopiedEntries() <= 1, 'The atomic write ran once');
        CopyRun.SetRange("Mapping ID", Mapping.ID);
        Assert.AreEqual(1, CopyRun.Count(), 'One run row');
        CopyRun.FindFirst();
        Assert.AreEqual(CopyRun.Status::Failed, CopyRun.Status, 'status');
        Assert.AreEqual(CopyRun."Issue Code"::RecordLocked, CopyRun."Issue Code", 'issue code');
        Assert.AreEqual(0, CopyRun.Failed, 'No row failed');
        Assert.AreEqual(1, Target.Count(), 'Nothing was written');
        CopyLib.MsgCleanup();
    end;

    /// <summary>#498 AC4: a real policy violation that appears during the wait stops the run at once with Policy.</summary>
    [Test]
    procedure AC498_PolicyDuringTheWaitStopsWithPolicy()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Rule: Record "Copy Field Rule ori";
        Holder: Codeunit "Ok Sample";
        Bound: Codeunit "Data Copy Tests ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
    begin
        SetupBatches(Mapping, 3);
        Rule.Get(Mapping.ID, 2);
        Rule.Delete(true);
        Commit();
        Mapping.Get(Mapping.ID);
        Bound.NativeSetPolicyCase(3);
        Holder.HookFirstBatch(Mapping, 'BADVIEW', 12);
        BindSubscription(Bound);
        BindSubscription(Holder);
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        UnbindSubscription(Holder);
        UnbindSubscription(Bound);
        Assert.AreEqual(CopyRun.Status::Stopped, CopyRun.Status, 'status');
        Assert.AreEqual(CopyRun."Issue Code"::Policy, CopyRun."Issue Code", 'issue code');
        Assert.AreEqual(1, CopyRun.Inserted, 'Nothing after the violation');
        CopyLib.MsgCleanup();
    end;

    /// <summary>#498 AC4: Run and Enqueue still answer a policy violation with PreconditionFailed and Policy in both languages.</summary>
    [Test]
    procedure AC498_PolicyIsStillPolicy()
    var
        Mapping: Record "Copy Table Mapping ori";
        Response: JsonObject;
        OldLanguage: Integer;
        LanguageId: Integer;
    begin
        CopyLib.Z4StoredFilter(Mapping, 'Value');
        OldLanguage := GlobalLanguage();
        foreach LanguageId in LanguageIds() do begin
            GlobalLanguage(LanguageId);
            Response := CopyLib.Z4Dispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLib.MsgConfirm(Mapping, 1));
            CopyLib.Z4AssertPolicy(Response);
            Assert.AreEqual('PreconditionFailed', CopyLib.MsgGetText(Response, 'code'), 'Run code');
            Response := CopyLib.Z4Dispatch("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", CopyLib.MsgConfirm(Mapping, 1));
            CopyLib.Z4AssertPolicy(Response);
            Assert.AreEqual('PreconditionFailed', CopyLib.MsgGetText(Response, 'code'), 'Enqueue code');
        end;
        GlobalLanguage(OldLanguage);
        CopyLib.MsgCleanup();
    end;

    local procedure LanguageIds() Ids: List of [Integer]
    begin
        Ids.Add(1033);
        Ids.Add(1039);
    end;

    local procedure SetupBatches(var Mapping: Record "Copy Table Mapping ori"; Rows: Integer)
    begin
        CopyLib.MsgSetup(Mapping, Rows);
        Mapping."Batch Size" := 1;
        Mapping.Modify(true);
        Commit();
        Mapping.Get(Mapping.ID);
    end;

    local procedure InsertTargets(Rows: Integer)
    var
        Target: Record "Copy Marker Target ori";
        Index: Integer;
    begin
        for Index := 1 to Rows do begin
            Target.Init();
            Target."No." := Index;
            Target.Value := 'X498-OLD';
            Target.Insert(false);
        end;
        Commit();
    end;

    local procedure AssertRetryable(MessageType: Enum "Message Type ori"; Mapping: Record "Copy Table Mapping ori"; NextStep: Text)
    var
        Response: JsonObject;
    begin
        Response := CopyLib.MsgDispatch(MessageType, CopyLib.MsgConfirm(Mapping, 2));
        Assert.AreEqual('Retryable', CopyLib.MsgGetText(Response, 'code'), CopyLib.MsgJsonText(Response));
        Assert.AreEqual('RecordLocked', CopyLib.MsgGetText(Response, 'received'), 'received');
        Assert.AreEqual(NextStep, CopyLib.MsgGetText(Response, 'nextStep'), 'nextStep');
        Assert.IsFalse(CopyLib.MsgJsonText(Response).Contains('Policy'), 'A lock is not Policy');
    end;
}
