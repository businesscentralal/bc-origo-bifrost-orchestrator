namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.Environment;
using System.Security.AccessControl;
using System.Threading;

codeunit 96419 "Status Msg Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit Assert;
        CanCreateStub: Codeunit "Can Create Task Stub ori";
        FailedId302: Guid;
        BaselineFailed302: JsonArray;
        PreviewPlaybookTok: Label 'XST-257', Locked = true;

    [Test]
    procedure GetReturnsSuccessWithEntryCounts()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Status Msg Handler ori";
        ResponseJson: JsonObject;
        Token: JsonToken;
        EntriesToken: JsonToken;
        EntriesObj: JsonObject;
    begin
        // [SCENARIO] Status.Get returns orchestrator health and entry counts
        CreateArgument(TempArgument, '{}');

        Handler.ExecuteGet(TempArgument);

        ResponseJson := TempArgument.GetResponseJson();
        ResponseJson.Get('status', Token);
        Assert.AreEqual('Success', Token.AsValue().AsText(), 'Status should be Success');
        Assert.IsTrue(ResponseJson.Contains('orchestratorStatus'), 'Missing orchestratorStatus');
        Assert.IsTrue(ResponseJson.Contains('jobQueueCategoryCode'), 'Missing jobQueueCategoryCode');

        ResponseJson.Get('entries', EntriesToken);
        EntriesObj := EntriesToken.AsObject();
        Assert.IsTrue(EntriesObj.Contains('total'), 'Missing entries.total');
        Assert.IsTrue(EntriesObj.Contains('blocked'), 'Missing entries.blocked');
        Assert.IsTrue(EntriesObj.Contains('active'), 'Missing entries.active');
    end;

    [Test]
    procedure GetEntryCountsAreConsistent()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Status Msg Handler ori";
        ResponseJson: JsonObject;
        EntriesToken: JsonToken;
        EntriesObj: JsonObject;
        Total: Integer;
        Blocked: Integer;
        Active: Integer;
    begin
        // [SCENARIO] blocked + active = total
        CreateArgument(TempArgument, '{}');

        Handler.ExecuteGet(TempArgument);

        ResponseJson := TempArgument.GetResponseJson();
        ResponseJson.Get('entries', EntriesToken);
        EntriesObj := EntriesToken.AsObject();
        Total := GetJsonInt(EntriesObj, 'total');
        Blocked := GetJsonInt(EntriesObj, 'blocked');
        Active := GetJsonInt(EntriesObj, 'active');

        Assert.AreEqual(Total, Blocked + Active, 'blocked + active should equal total');
    end;

    [Test]
    procedure RestartReturnsSuccessWithMessage()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Status Msg Handler ori";
        LibraryOrchestrator: Codeunit "Library Orchestrator";
        ResponseJson: JsonObject;
        Token: JsonToken;
    begin
        // [SCENARIO] Status.Restart unconditionally restarts and returns success
        CreateArgument(TempArgument, '{}');

        BindSubscription(LibraryOrchestrator);
        Handler.ExecuteRestart(TempArgument);
        UnbindSubscription(LibraryOrchestrator);

        ResponseJson := TempArgument.GetResponseJson();
        ResponseJson.Get('status', Token);
        Assert.AreEqual('Success', Token.AsValue().AsText(), 'Status should be Success');
        Assert.IsTrue(ResponseJson.Contains('message'), 'Missing message');
        Assert.IsTrue(ResponseJson.Contains('orchestratorStatus'), 'Missing orchestratorStatus');
    end;

    [Test]
    procedure RestartIfNeededRestartsWhenNoJQEntry()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Status Msg Handler ori";
        LibraryOrchestrator: Codeunit "Library Orchestrator";
        ResponseJson: JsonObject;
        Token: JsonToken;
    begin
        // [SCENARIO] RestartIfNeeded restarts when management JQ entry does not exist
        CleanupManagementJQEntry();
        CreateArgument(TempArgument, '{}');

        BindSubscription(LibraryOrchestrator);
        Handler.ExecuteRestartIfNeeded(TempArgument);
        UnbindSubscription(LibraryOrchestrator);

        ResponseJson := TempArgument.GetResponseJson();
        ResponseJson.Get('status', Token);
        Assert.AreEqual('Success', Token.AsValue().AsText(), 'Status should be Success');
        ResponseJson.Get('restarted', Token);
        Assert.IsTrue(Token.AsValue().AsBoolean(), 'Should have restarted');
    end;

    [Test]
    procedure RestartIfNeededSkipsWhenAlreadyRunning()
    var
        TempArgument: Record "Message Argument ori" temporary;
        JQEntry: Record "Job Queue Entry";
        JQEntryBefore: Record "Job Queue Entry";
        Handler: Codeunit "Status Msg Handler ori";
        LibraryOrchestrator: Codeunit "Library Orchestrator";
        ResponseJson: JsonObject;
        Token: JsonToken;
    begin
        // [SCENARIO] RestartIfNeeded leaves a Ready management JQ entry unchanged
        CleanupManagementJQEntry();
        JQEntry.Init();
        JQEntry.Status := JQEntry.Status::Ready;
        InsertManagementJQEntry(JQEntry);
        JQEntryBefore := JQEntry;

        CreateArgument(TempArgument, '{}');

        BindSubscription(LibraryOrchestrator);
        Handler.ExecuteRestartIfNeeded(TempArgument);
        UnbindSubscription(LibraryOrchestrator);

        ResponseJson := TempArgument.GetResponseJson();
        ResponseJson.Get('restarted', Token);
        Assert.IsFalse(Token.AsValue().AsBoolean(), 'Should not have restarted');
        AssertManagementJQEntryUnchanged(JQEntryBefore);

        CleanupManagementJQEntry();
    end;

    [Test]
    procedure RestartIfNeededSkipsWhenInProcess()
    var
        TempArgument: Record "Message Argument ori" temporary;
        JQEntry: Record "Job Queue Entry";
        JQEntryBefore: Record "Job Queue Entry";
        Handler: Codeunit "Status Msg Handler ori";
        LibraryOrchestrator: Codeunit "Library Orchestrator";
        ResponseJson: JsonObject;
        Token: JsonToken;
    begin
        // [SCENARIO] RestartIfNeeded leaves an In Process management JQ entry unchanged
        CleanupManagementJQEntry();
        JQEntry.Init();
        JQEntry.Status := JQEntry.Status::"In Process";
        InsertManagementJQEntry(JQEntry);
        JQEntryBefore := JQEntry;

        CreateArgument(TempArgument, '{}');

        BindSubscription(LibraryOrchestrator);
        Handler.ExecuteRestartIfNeeded(TempArgument);
        UnbindSubscription(LibraryOrchestrator);

        ResponseJson := TempArgument.GetResponseJson();
        ResponseJson.Get('restarted', Token);
        Assert.IsFalse(Token.AsValue().AsBoolean(), 'Should not have restarted');
        AssertManagementJQEntryUnchanged(JQEntryBefore);

        CleanupManagementJQEntry();
    end;

    [Test]
    procedure RestartIfNeededRestartsWhenInError()
    var
        TempArgument: Record "Message Argument ori" temporary;
        JQEntry: Record "Job Queue Entry";
        JQEntryBefore: Record "Job Queue Entry";
        Handler: Codeunit "Status Msg Handler ori";
        Mgt: Codeunit "Scheduler Mgt ori";
        LibraryOrchestrator: Codeunit "Library Orchestrator";
        ResponseJson: JsonObject;
        Token: JsonToken;
    begin
        // [SCENARIO] RestartIfNeeded reschedules a management JQ entry that is in Error
        CleanupManagementJQEntry();
        JQEntry.Init();
        JQEntry.Status := JQEntry.Status::Error;
        InsertManagementJQEntry(JQEntry);
        JQEntryBefore := JQEntry;

        CreateArgument(TempArgument, '{}');

        BindSubscription(LibraryOrchestrator);
        Handler.ExecuteRestartIfNeeded(TempArgument);
        UnbindSubscription(LibraryOrchestrator);

        ResponseJson := TempArgument.GetResponseJson();
        ResponseJson.Get('restarted', Token);
        Assert.IsTrue(Token.AsValue().AsBoolean(), 'Should have restarted when in Error');

        JQEntry.SetLoadFields(SystemId, Status);
        Assert.IsTrue(JQEntry.Get(Mgt.GetManagementJobQueueId()), 'Management entry should exist after restart');
        Assert.AreNotEqual(JQEntryBefore.SystemId, JQEntry.SystemId, 'SystemId should change when the entry is rescheduled');
        Assert.AreNotEqual(JQEntry.Status::Error, JQEntry.Status, 'Status should no longer be Error');

        CleanupManagementJQEntry();
    end;

    [Test]
    procedure RestartIfNeededExpectedCountIgnoredWhenRunning()
    var
        TempArgument: Record "Message Argument ori" temporary;
        JQEntry: Record "Job Queue Entry";
        JQEntryBefore: Record "Job Queue Entry";
        Handler: Codeunit "Status Msg Handler ori";
        LibraryOrchestrator: Codeunit "Library Orchestrator";
        ResponseJson: JsonObject;
        Token: JsonToken;
    begin
        // [SCENARIO] Issue #257 AC02: the type writes and never posts, so any expectedCount is accepted and ignored
        // [GIVEN] a running orchestrator and expectedCount 999
        CleanupManagementJQEntry();
        JQEntry.Init();
        JQEntry.Status := JQEntry.Status::Ready;
        InsertManagementJQEntry(JQEntry);
        JQEntryBefore := JQEntry;
        CreateArgument(TempArgument, '{"expectedCount":999}');

        // [WHEN] RestartIfNeeded runs
        BindSubscription(LibraryOrchestrator);
        Handler.ExecuteRestartIfNeeded(TempArgument);
        UnbindSubscription(LibraryOrchestrator);

        // [THEN] it succeeds as the no-op it would be without expectedCount
        ResponseJson := TempArgument.GetResponseJson();
        ResponseJson.Get('status', Token);
        Assert.AreEqual('Success', Token.AsValue().AsText(), 'Status should be Success');
        ResponseJson.Get('restarted', Token);
        Assert.IsFalse(Token.AsValue().AsBoolean(), 'Should not have restarted');
        AssertManagementJQEntryUnchanged(JQEntryBefore);
        CleanupManagementJQEntry();
    end;

    [Test]
    procedure RestartIfNeededExpectedCountIgnoredWhenRestartNeeded()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Status Msg Handler ori";
        LibraryOrchestrator: Codeunit "Library Orchestrator";
        ResponseJson: JsonObject;
        Token: JsonToken;
    begin
        // [SCENARIO] Issue #257 AC02 edge: expectedCount 0 no longer blocks a needed restart
        CleanupManagementJQEntry();
        CreateArgument(TempArgument, '{"expectedCount":0}');

        BindSubscription(LibraryOrchestrator);
        Handler.ExecuteRestartIfNeeded(TempArgument);
        UnbindSubscription(LibraryOrchestrator);

        ResponseJson := TempArgument.GetResponseJson();
        ResponseJson.Get('restarted', Token);
        Assert.IsTrue(Token.AsValue().AsBoolean(), 'Should have restarted');
        CleanupManagementJQEntry();
    end;

    [Test]
    procedure RestartExpectedCountIgnoredThroughDispatcherWithConfirmationRequired()
    var
        TempArgument: Record "Message Argument ori" temporary;
        DispatchHelper: Codeunit "Orch Dispatch Helper ori";
        LibraryOrchestrator: Codeunit "Library Orchestrator";
        PreviousRequired: Boolean;
        ResponseText: Text;
    begin
        // [SCENARIO] Issue #257 AC02: Orchestrator.Status.Restart with a wrong expectedCount, through Foundation's dispatcher,
        // while Require Confirmation for Irreversible Messages is on: accepted, ignored, no ConfirmationRequired/Mismatch
        CleanupManagementJQEntry();
        PreviousRequired := SetConfirmationRequired(true);
        CreateArgument(TempArgument, '{"expectedCount":5}');

        BindSubscription(LibraryOrchestrator);
        DispatchHelper.ExecuteOnce("Message Type ori"::"Orchestrator.Status.Restart", TempArgument);
        UnbindSubscription(LibraryOrchestrator);
        SetConfirmationRequired(PreviousRequired);
        TempArgument.GetResponseJson().WriteTo(ResponseText);

        Assert.IsFalse(ResponseText.Contains('ConfirmationRequired'), 'No confirmation is asked: ' + ResponseText);
        Assert.IsFalse(ResponseText.Contains('ConfirmationMismatch'), 'The count is not checked: ' + ResponseText);
        Assert.IsFalse(ResponseText.Contains('UnknownParameter'), 'expectedCount stays a declared key: ' + ResponseText);
        Assert.IsTrue(ResponseText.Contains('"status":"Success"'), 'The restart runs: ' + ResponseText);
        CleanupManagementJQEntry();
    end;

    [Test]
    procedure RestartIfNeededPreviewMarkerInPlaybookRunsOnce()
    var
        JQEntry: Record "Job Queue Entry";
        JQEntryBefore: Record "Job Queue Entry";
        Step: Record "Playbook Step ori";
        StepLog: Record "Playbook Step Log ori";
        Lib: Codeunit "Playbook Test Library ori";
        LibraryOrchestrator: Codeunit "Library Orchestrator";
        InstanceId: Guid;
        PreviousRequired: Boolean;
    begin
        // [SCENARIO] Issue #257 AC02: "expectedCount": "@preview" with a Max Count on a former irreversible type does not fail;
        // the type asks for no confirmation, so the single call is the run
        // [GIVEN] a running orchestrator, confirmation required, and a playbook step RestartIfNeeded with @preview and Max Count 1
        CleanupManagementJQEntry();
        JQEntry.Init();
        JQEntry.Status := JQEntry.Status::Ready;
        InsertManagementJQEntry(JQEntry);
        JQEntryBefore := JQEntry;
        PreviousRequired := SetConfirmationRequired(true);
        Lib.Cleanup(PreviewPlaybookTok);
        Lib.CreatePlaybook(PreviewPlaybookTok);
        Lib.AddStep(PreviewPlaybookTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.Status.RestartIfNeeded", '{"expectedCount":"@preview"}', 0, '', 0);
        Step.Get(PreviewPlaybookTok, 10);
        Step."Max Count" := 1;
        Step.Modify(true);

        // [WHEN] the playbook runs
        BindSubscription(LibraryOrchestrator);
        Lib.RunPlaybook(PreviewPlaybookTok, InstanceId);
        UnbindSubscription(LibraryOrchestrator);
        SetConfirmationRequired(PreviousRequired);

        // [THEN] the step completes once and the log says the type asked for no confirmation
        StepLog.Get(InstanceId, 10, 0);
        Assert.AreEqual(StepLog.Status::Completed, StepLog.Status, 'The @preview step completes: ' + StepLog."Error Text");
        if GlobalLanguage() = 1039 then
            Assert.AreEqual('Hámarksfjöldi 1: tegundin bað ekki um staðfestingu, svo hún keyrði einu sinni án expectedCount.', StepLog."Confirmation Note", 'Localized confirmation note')
        else
            Assert.AreEqual('Max Count 1: the type asked for no confirmation, so it ran once without expectedCount.', StepLog."Confirmation Note", 'Confirmation note');
        AssertManagementJQEntryUnchanged(JQEntryBefore);
        Lib.Cleanup(PreviewPlaybookTok);
        CleanupManagementJQEntry();
    end;

    [Test]
    procedure AC590_NewManagementJobHasNoHours()
    var
        TempArgument: Record "Message Argument ori" temporary;
        JQEntry: Record "Job Queue Entry";
        Handler: Codeunit "Status Msg Handler ori";
        LibraryOrchestrator: Codeunit "Library Orchestrator";
        Mgt: Codeunit "Scheduler Mgt ori";
    begin
        // [SCENARIO #590] AC1: a new management job has no starting time and no ending time
        // [GIVEN] No management job
        CleanupManagementJQEntry();
        CreateArgument(TempArgument, '{}');
        // [WHEN] It is set up
        BindSubscription(LibraryOrchestrator);
        Handler.ExecuteRestart(TempArgument);
        UnbindSubscription(LibraryOrchestrator);
        // [THEN] It runs around the clock, every 5 minutes
        JQEntry.Get(Mgt.GetManagementJobQueueId());
        Assert.AreEqual(0T, JQEntry."Starting Time", 'Starting Time');
        Assert.AreEqual(0T, JQEntry."Ending Time", 'Ending Time');
        Assert.AreEqual(0DT, JQEntry."Reference Starting Time", 'Reference Starting Time');
        Assert.AreEqual(5, JQEntry."No. of Minutes between Runs", 'Interval');
        CleanupManagementJQEntry();
    end;

    [Test]
    procedure AC590_RestartKeepsHours()
    var
        TempArgument: Record "Message Argument ori" temporary;
        JQEntry: Record "Job Queue Entry";
        Handler: Codeunit "Status Msg Handler ori";
        LibraryOrchestrator: Codeunit "Library Orchestrator";
        OldSystemId: Guid;
    begin
        // [SCENARIO #590] AC2: Orchestrator.Status.Restart keeps the starting and ending time on the job
        CleanupManagementJQEntry();
        SeedManagement(JQEntry.Status::Ready, '');
        SetManagementHours(061500T, 213000T);
        OldSystemId := GetManagementSystemId();
        CreateArgument(TempArgument, '{}');

        BindSubscription(LibraryOrchestrator);
        Handler.ExecuteRestart(TempArgument);
        UnbindSubscription(LibraryOrchestrator);

        Assert.AreNotEqual(OldSystemId, GetManagementSystemId(), 'The job was set up again');
        AssertManagementHours(061500T, 213000T);
        CleanupManagementJQEntry();
    end;

    [Test]
    procedure AC590_RestartIfNeededKeepsHours()
    var
        TempArgument: Record "Message Argument ori" temporary;
        JQEntry: Record "Job Queue Entry";
        Handler: Codeunit "Status Msg Handler ori";
        LibraryOrchestrator: Codeunit "Library Orchestrator";
        OldSystemId: Guid;
    begin
        // [SCENARIO #590] AC2: Orchestrator.Status.RestartIfNeeded keeps an ending time without a starting time
        CleanupManagementJQEntry();
        SeedManagement(JQEntry.Status::Error, 'AC590');
        SetManagementHours(0T, 213000T);
        OldSystemId := GetManagementSystemId();
        CreateArgument(TempArgument, '{}');

        BindSubscription(LibraryOrchestrator);
        Handler.ExecuteRestartIfNeeded(TempArgument);
        UnbindSubscription(LibraryOrchestrator);

        Assert.AreNotEqual(OldSystemId, GetManagementSystemId(), 'The job was set up again');
        AssertManagementHours(0T, 213000T);
        CleanupManagementJQEntry();
    end;

    [Test]
    procedure AC590_UpgradeKeepsHoursOfAJobInError()
    var
        JQEntry: Record "Job Queue Entry";
        Mgt: Codeunit "Scheduler Mgt ori";
        SavedUser: Code[50];
        OldSystemId: Guid;
    begin
        // [SCENARIO #590] AC2: the upgrade sets a job in Error up again with its own hours
        Initialize302(SavedUser);
        SeedManagement(JQEntry.Status::Error, 'AC590');
        SetManagementHours(080000T, 170000T);
        OldSystemId := GetManagementSystemId();

        Mgt.RearmManagementJobAfterUpgrade();

        Assert.AreNotEqual(OldSystemId, GetManagementSystemId(), 'The job was set up again');
        AssertManagementHours(080000T, 170000T);
        Finish302(SavedUser);
    end;

    [Test]
    procedure AC590_UpgradeLeavesOtherJobsAlone()
    var
        JQEntry: Record "Job Queue Entry";
        Mgt: Codeunit "Scheduler Mgt ori";
        SavedUser: Code[50];
        OldSystemId: Guid;
        SeedStatus: Integer;
    begin
        // [SCENARIO #590] AC3: the upgrade changes no job that is Ready, In Process or On Hold, and creates none
        Initialize302(SavedUser);
        Mgt.RearmManagementJobAfterUpgrade();
        Assert.IsFalse(JQEntry.Get(Mgt.GetManagementJobQueueId()), 'No job is created');
        foreach SeedStatus in GetUntouchedStatuses() do begin
            SeedManagement(SeedStatus, '');
            SetManagementHours(080000T, 0T);
            OldSystemId := GetManagementSystemId();

            Mgt.RearmManagementJobAfterUpgrade();

            Assert.AreEqual(OldSystemId, GetManagementSystemId(), 'The same job');
            AssertManagementStatus(SeedStatus);
            AssertManagementHours(080000T, 0T);
            CleanupManagementJQEntry();
        end;
        Finish302(SavedUser);
    end;

    local procedure GetUntouchedStatuses() Statuses: List of [Integer]
    var
        JQEntry: Record "Job Queue Entry";
    begin
        Statuses.Add(JQEntry.Status::Ready);
        Statuses.Add(JQEntry.Status::"In Process");
        Statuses.Add(JQEntry.Status::"On Hold");
    end;

    local procedure SetManagementHours(StartingTime: Time; EndingTime: Time)
    var
        JQEntry: Record "Job Queue Entry";
        Mgt: Codeunit "Scheduler Mgt ori";
    begin
        JQEntry.Get(Mgt.GetManagementJobQueueId());
        JQEntry."Recurring Job" := true;
        JQEntry."Starting Time" := StartingTime;
        JQEntry."Ending Time" := EndingTime;
        JQEntry.Modify(false);
    end;

    local procedure AssertManagementHours(StartingTime: Time; EndingTime: Time)
    var
        JQEntry: Record "Job Queue Entry";
        Mgt: Codeunit "Scheduler Mgt ori";
    begin
        JQEntry.Get(Mgt.GetManagementJobQueueId());
        Assert.AreEqual(StartingTime, JQEntry."Starting Time", 'Starting Time');
        Assert.AreEqual(EndingTime, JQEntry."Ending Time", 'Ending Time');
    end;

    local procedure SetConfirmationRequired(Value: Boolean) Previous: Boolean
    var
        SetupRef: RecordRef;
        RequiredField: FieldRef;
    begin
        // Bifrost Setup field 36, Require Confirmation for Irreversible Messages (Foundation public table).
        SetupRef.Open(Database::"Setup ori");
        if not SetupRef.FindFirst() then begin
            SetupRef.Init();
            SetupRef.Insert();
        end;
        RequiredField := SetupRef.Field(36);
        Previous := RequiredField.Value();
        RequiredField.Value := Value;
        SetupRef.Modify();
    end;

    local procedure InsertManagementJQEntry(var JQEntry: Record "Job Queue Entry")
    var
        Mgt: Codeunit "Scheduler Mgt ori";
    begin
        JQEntry.ID := Mgt.GetManagementJobQueueId();
        JQEntry."Earliest Start Date/Time" := CreateDateTime(DMY2Date(15, 6, 2026), 093000T);
        JQEntry."Object Type to Run" := JQEntry."Object Type to Run"::Codeunit;
        JQEntry."Object ID to Run" := Codeunit::"Scheduler Mgt ori";
        if not JQEntry.Insert(false) then
            JQEntry.Modify(false);

        JQEntry.SetLoadFields(SystemId, Status, "Earliest Start Date/Time");
        JQEntry.Get(Mgt.GetManagementJobQueueId());
    end;

    // ===== Issue #302: management job re-arm after upgrade and Status.Get diagnostics =====

    [Test]
    procedure Scenario_AC01()
    var
        Fixture: Record "Job Queue Entry";
        JQEntry: Record "Job Queue Entry";
        Mgt: Codeunit "Scheduler Mgt ori";
        SavedUser: Code[50];
    begin
        // [SCENARIO] Re-arm of an Error entry: Object ID to Run = 10035535
        Initialize302(SavedUser);
        SeedManagement(Fixture.Status::Error, 'AC01-ERR');
        Mgt.RearmManagementJobAfterUpgrade();
        JQEntry.Get(Mgt.GetManagementJobQueueId());
        Assert.AreEqual(10035535, JQEntry."Object ID to Run", 'AC01 Object ID to Run');
        Finish302(SavedUser);
    end;

    [Test]
    procedure Scenario_AC02a_RearmReady()
    var
        Fixture: Record "Job Queue Entry";
        JQEntry: Record "Job Queue Entry";
        Mgt: Codeunit "Scheduler Mgt ori";
        SavedUser: Code[50];
    begin
        // [SCENARIO] Re-arm of an Error entry: Status = Ready
        Initialize302(SavedUser);
        SeedManagement(Fixture.Status::Error, 'AC02a-ERR');
        Mgt.RearmManagementJobAfterUpgrade();
        JQEntry.Get(Mgt.GetManagementJobQueueId());
        Assert.AreEqual(JQEntry.Status::Ready, JQEntry.Status, 'AC02a Status Ready');
        Finish302(SavedUser);
    end;

    [Test]
    procedure Scenario_AC02b_RearmHasLiveTask()
    var
        Fixture: Record "Job Queue Entry";
        JQEntry: Record "Job Queue Entry";
        ScheduledTask: Record "Scheduled Task";
        Mgt: Codeunit "Scheduler Mgt ori";
        SavedUser: Code[50];
    begin
        // [SCENARIO] Re-arm of an Error entry: a live Scheduled Task exists
        Initialize302(SavedUser);
        SeedManagement(Fixture.Status::Error, 'AC02b-ERR');
        Mgt.RearmManagementJobAfterUpgrade();
        JQEntry.Get(Mgt.GetManagementJobQueueId());
        Assert.IsTrue(ScheduledTask.Get(JQEntry."System Task ID"), 'AC02b Scheduled Task exists');
        Finish302(SavedUser);
    end;

    [Test]
    procedure Scenario_AC03()
    var
        Fixture: Record "Job Queue Entry";
        JQEntry: Record "Job Queue Entry";
        ScheduledTask: Record "Scheduled Task";
        Mgt: Codeunit "Scheduler Mgt ori";
        SavedUser: Code[50];
    begin
        // [SCENARIO] Re-arm: Scheduled Task User Name = the configured user
        Initialize302(SavedUser);
        SeedManagement(Fixture.Status::Error, 'AC03-ERR');
        Mgt.RearmManagementJobAfterUpgrade();
        JQEntry.Get(Mgt.GetManagementJobQueueId());
        ScheduledTask.Get(JQEntry."System Task ID");
        Assert.AreEqual(UserId(), ScheduledTask."User Name", 'AC03 task user name');
        Finish302(SavedUser);
    end;

    [Test]
    procedure Scenario_AC04()
    var
        Fixture: Record "Job Queue Entry";
        JQEntry: Record "Job Queue Entry";
        Mgt: Codeunit "Scheduler Mgt ori";
        SavedUser: Code[50];
    begin
        // [SCENARIO] Re-arm: entry User ID = the configured user
        Initialize302(SavedUser);
        SeedManagement(Fixture.Status::Error, 'AC04-ERR');
        Mgt.RearmManagementJobAfterUpgrade();
        JQEntry.Get(Mgt.GetManagementJobQueueId());
        Assert.AreEqual(UserId(), JQEntry."User ID", 'AC04 entry user');
        Finish302(SavedUser);
    end;

    [Test]
    procedure Scenario_AC05a()
    var
        Fixture: Record "Job Queue Entry";
        JQBefore: Record "Job Queue Entry";
        JQEntry: Record "Job Queue Entry";
        Mgt: Codeunit "Scheduler Mgt ori";
        SavedUser: Code[50];
    begin
        // [SCENARIO] Re-arm on a Ready entry keeps its SystemId
        Initialize302(SavedUser);
        SeedManagement(Fixture.Status::Ready, '');
        JQBefore.Get(Mgt.GetManagementJobQueueId());
        Mgt.RearmManagementJobAfterUpgrade();
        JQEntry.Get(Mgt.GetManagementJobQueueId());
        Assert.AreEqual(JQBefore.SystemId, JQEntry.SystemId, 'AC05a SystemId');
        Finish302(SavedUser);
    end;

    [Test]
    procedure Scenario_AC05b()
    var
        Fixture: Record "Job Queue Entry";
        JQEntry: Record "Job Queue Entry";
        Mgt: Codeunit "Scheduler Mgt ori";
        SavedUser: Code[50];
    begin
        // [SCENARIO] Re-arm on a Ready entry keeps Status Ready
        Initialize302(SavedUser);
        SeedManagement(Fixture.Status::Ready, '');
        Mgt.RearmManagementJobAfterUpgrade();
        JQEntry.Get(Mgt.GetManagementJobQueueId());
        Assert.AreEqual(JQEntry.Status::Ready, JQEntry.Status, 'AC05b Status');
        Finish302(SavedUser);
    end;

    [Test]
    procedure Scenario_AC05c()
    var
        Fixture: Record "Job Queue Entry";
        JQBefore: Record "Job Queue Entry";
        JQEntry: Record "Job Queue Entry";
        Mgt: Codeunit "Scheduler Mgt ori";
        SavedUser: Code[50];
    begin
        // [SCENARIO] Re-arm on a Ready entry keeps the same System Task ID
        Initialize302(SavedUser);
        SeedManagement(Fixture.Status::Ready, '');
        JQBefore.Get(Mgt.GetManagementJobQueueId());
        Mgt.RearmManagementJobAfterUpgrade();
        JQEntry.Get(Mgt.GetManagementJobQueueId());
        Assert.AreEqual(JQBefore."System Task ID", JQEntry."System Task ID", 'AC05c System Task ID');
        Finish302(SavedUser);
    end;

    [Test]
    procedure Scenario_AC06()
    var
        Fixture: Record "Job Queue Entry";
        Mgt: Codeunit "Scheduler Mgt ori";
        SavedUser: Code[50];
    begin
        // [SCENARIO] Re-arm keeps an In Process entry
        Initialize302(SavedUser);
        SeedManagement(Fixture.Status::"In Process", '');
        Mgt.RearmManagementJobAfterUpgrade();
        AssertManagementStatus(Fixture.Status::"In Process");
        Finish302(SavedUser);
    end;

    [Test]
    procedure Scenario_AC07()
    var
        Fixture: Record "Job Queue Entry";
        Mgt: Codeunit "Scheduler Mgt ori";
        SavedUser: Code[50];
    begin
        // [SCENARIO] Re-arm keeps an On Hold entry
        Initialize302(SavedUser);
        SeedManagement(Fixture.Status::"On Hold", '');
        Mgt.RearmManagementJobAfterUpgrade();
        AssertManagementStatus(Fixture.Status::"On Hold");
        Finish302(SavedUser);
    end;

    [Test]
    procedure Scenario_AC08()
    var
        JQEntry: Record "Job Queue Entry";
        Mgt: Codeunit "Scheduler Mgt ori";
        SavedUser: Code[50];
    begin
        // [SCENARIO] Re-arm creates no entry when none exists
        Initialize302(SavedUser);
        Mgt.RearmManagementJobAfterUpgrade();
        Assert.IsFalse(JQEntry.Get(Mgt.GetManagementJobQueueId()), 'AC08 no entry created');
        Finish302(SavedUser);
    end;

    [Test]
    procedure Scenario_AC09()
    var
        Fixture: Record "Job Queue Entry";
        Setup: Record "Scheduler Setup ori";
        Mgt: Codeunit "Scheduler Mgt ori";
        SavedUser: Code[50];
        Before: Guid;
    begin
        // [SCENARIO] Blank Job Queue User ID: the Error entry is unchanged
        Initialize302(SavedUser);
        SetSetupUser('');
        SeedManagement(Fixture.Status::Error, 'AC09-ERR');
        Before := GetManagementSystemId();
        Mgt.RearmManagementJobAfterUpgrade();
        AssertManagementUnchanged(Before, 'AC09-ERR');
        Setup.Get();
        Finish302(SavedUser);
    end;

    [Test]
    procedure Scenario_AC10()
    var
        Fixture: Record "Job Queue Entry";
        Mgt: Codeunit "Scheduler Mgt ori";
        SavedUser: Code[50];
        Before: Guid;
    begin
        // [SCENARIO] Unknown user name: the Error entry is unchanged
        Initialize302(SavedUser);
        SetSetupUser('NO-SUCH-USER-302');
        SeedManagement(Fixture.Status::Error, 'AC10-ERR');
        Before := GetManagementSystemId();
        Mgt.RearmManagementJobAfterUpgrade();
        AssertManagementUnchanged(Before, 'AC10-ERR');
        Finish302(SavedUser);
    end;

    [Test]
    procedure Scenario_RearmDisabledUserNoWrite()
    var
        Fixture: Record "Job Queue Entry";
        User: Record User;
        Mgt: Codeunit "Scheduler Mgt ori";
        SavedUser: Code[50];
        Before: Guid;
    begin
        // [SCENARIO] AC29: configured user with State Disabled: the Error entry is unchanged
        Initialize302(SavedUser);
        User.Init();
        User."User Security ID" := CreateGuid();
        User."User Name" := 'AC29-DISABLED';
        User.State := User.State::Disabled;
        User.Insert();
        SetSetupUser('AC29-DISABLED');
        SeedManagement(Fixture.Status::Error, 'AC29-ERR');
        Before := GetManagementSystemId();
        Mgt.RearmManagementJobAfterUpgrade();
        AssertManagementUnchanged(Before, 'AC29-ERR');
        User.Delete();
        Finish302(SavedUser);
    end;

    [Test]
    procedure Scenario_AC12()
    var
        Fixture: Record "Job Queue Entry";
        SavedUser: Code[50];
        MgmtJson: JsonObject;
    begin
        // [SCENARIO] Get, Error management entry: managementJob.status "Error"
        Initialize302(SavedUser);
        SeedManagement(Fixture.Status::Error, 'AC12-ERR');
        MgmtJson := GetManagementJson();
        Assert.AreEqual('Error', GetJsonText(MgmtJson, 'status'), 'AC12 status');
        Finish302(SavedUser);
    end;

    [Test]
    procedure Scenario_AC13()
    var
        Fixture: Record "Job Queue Entry";
        SavedUser: Code[50];
        MgmtJson: JsonObject;
        LongText: Text;
    begin
        // [SCENARIO] Get, 300-char error: errorMessage = its first 250 chars
        Initialize302(SavedUser);
        LongText := PadStr('', 300, 'x');
        SeedManagement(Fixture.Status::Error, CopyStr(LongText, 1, 300));
        MgmtJson := GetManagementJson();
        Assert.AreEqual(250, StrLen(GetJsonText(MgmtJson, 'errorMessage')), 'AC13 length');
        Assert.AreEqual(CopyStr(LongText, 1, 250), GetJsonText(MgmtJson, 'errorMessage'), 'AC13 content');
        Finish302(SavedUser);
    end;

    [Test]
    procedure Scenario_AC14()
    var
        SavedUser: Code[50];
        MgmtJson: JsonObject;
    begin
        // [SCENARIO] Get, no management entry: managementJob.status "NotFound"
        Initialize302(SavedUser);
        MgmtJson := GetManagementJson();
        Assert.AreEqual('NotFound', GetJsonText(MgmtJson, 'status'), 'AC14 status');
        Finish302(SavedUser);
    end;

    [Test]
    procedure DiagnosticsPreserveUnrelatedErrorEntry()
    var
        UnrelatedEntry: Record "Job Queue Entry";
        OwnedEntry: Record "Job Queue Entry";
        UnrelatedId: Guid;
        SavedUser: Code[50];
        Item: JsonObject;
    begin
        // [GIVEN] A failure from a previous session exists before initialization.
        SeedFailedEntry();
        UnrelatedId := FailedId302;
        Clear(FailedId302);
        Initialize302(SavedUser);
        SeedFailedEntry();
        // [THEN] Select the owned row by ID and preserve the pre-existing failure.
        Item := GetOwnedFailed();
        Assert.AreEqual(Format(FailedId302, 0, 4), GetJsonText(Item, 'id'), 'Owned diagnostic row');
        OwnedEntry.Get(FailedId302);
        OwnedEntry.Status := OwnedEntry.Status::Ready;
        OwnedEntry.Modify(false);
        AssertFailedEntriesUnchanged(GetFailedArray(), 'Ready fixture leaves unrelated diagnostics unchanged');
        UnrelatedEntry.Get(UnrelatedId);
        Assert.AreEqual(UnrelatedEntry.Status::Error, UnrelatedEntry.Status, 'Unrelated Error status preserved');
        Assert.AreEqual('AC15-ERROR', UnrelatedEntry."Error Message", 'Unrelated error text preserved');
        CleanupFailedEntry();
        FailedId302 := UnrelatedId;
        CleanupFailedEntry();
        Finish302(SavedUser);
    end;

    [Test]
    procedure Scenario_AC15a()
    var
        SavedUser: Code[50];
        Item: JsonObject;
    begin
        // [SCENARIO] owned failedEntries row: id = Scheduled Entry ID
        Initialize302(SavedUser);
        SeedFailedEntry();
        Item := GetOwnedFailed();
        Assert.AreEqual(Format(FailedId302, 0, 4), GetJsonText(Item, 'id'), 'AC15a id');
        CleanupFailedEntry();
        Finish302(SavedUser);
    end;

    [Test]
    procedure Scenario_AC15b()
    var
        SavedUser: Code[50];
        Item: JsonObject;
    begin
        // [SCENARIO] owned failedEntries row: description comes from the Scheduled Entry
        Initialize302(SavedUser);
        SeedFailedEntry();
        Item := GetOwnedFailed();
        Assert.AreEqual('AC15-SE', GetJsonText(Item, 'description'), 'AC15b description');
        CleanupFailedEntry();
        Finish302(SavedUser);
    end;

    [Test]
    procedure Scenario_AC15c()
    var
        SavedUser: Code[50];
        Item: JsonObject;
    begin
        // [SCENARIO] owned failedEntries row: objectIdToRun = 10035559 (Scheduled Entry)
        Initialize302(SavedUser);
        SeedFailedEntry();
        Item := GetOwnedFailed();
        Assert.AreEqual(10035559, GetJsonInt(Item, 'objectIdToRun'), 'AC15c objectIdToRun');
        CleanupFailedEntry();
        Finish302(SavedUser);
    end;

    [Test]
    procedure Scenario_AC15d()
    var
        SavedUser: Code[50];
        Item: JsonObject;
    begin
        // [SCENARIO] owned failedEntries row: jobQueueObjectIdToRun = 10035548 (Job Queue Entry)
        Initialize302(SavedUser);
        SeedFailedEntry();
        Item := GetOwnedFailed();
        Assert.AreEqual(10035548, GetJsonInt(Item, 'jobQueueObjectIdToRun'), 'AC15d jobQueueObjectIdToRun');
        CleanupFailedEntry();
        Finish302(SavedUser);
    end;

    [Test]
    procedure Scenario_AC15e()
    var
        SavedUser: Code[50];
        Item: JsonObject;
    begin
        // [SCENARIO] owned failedEntries row: errorMessage = AC15-ERROR
        Initialize302(SavedUser);
        SeedFailedEntry();
        Item := GetOwnedFailed();
        Assert.AreEqual('AC15-ERROR', GetJsonText(Item, 'errorMessage'), 'AC15e errorMessage');
        CleanupFailedEntry();
        Finish302(SavedUser);
    end;

    [Test]
    procedure Scenario_AC16()
    var
        JQEntry: Record "Job Queue Entry";
        SavedUser: Code[50];
        Failed: JsonArray;
    begin
        // [SCENARIO] Get excludes a Scheduled Entry whose Job Queue Entry is Ready
        Initialize302(SavedUser);
        SeedFailedEntry();
        JQEntry.Get(FailedId302);
        JQEntry.Status := JQEntry.Status::Ready;
        JQEntry.Modify(false);
        Failed := GetFailedArray();
        AssertFailedEntriesUnchanged(Failed, 'AC16 Ready fixture excluded');
        CleanupFailedEntry();
        Finish302(SavedUser);
    end;

    [Test]
    procedure Scenario_AC17()
    var
        JQEntry: Record "Job Queue Entry";
        SavedUser: Code[50];
        Failed: JsonArray;
    begin
        // [SCENARIO] Get excludes an Error Job Queue Entry without Scheduled Entry
        Initialize302(SavedUser);
        FailedId302 := CreateGuid();
        JQEntry.Init();
        JQEntry.ID := FailedId302;
        JQEntry."Object Type to Run" := JQEntry."Object Type to Run"::Codeunit;
        JQEntry."Object ID to Run" := 10035548;
        JQEntry.Insert(false);
        JQEntry.Status := JQEntry.Status::Error;
        JQEntry."Error Message" := 'AC17-ERR';
        JQEntry.Modify(false);
        Failed := GetFailedArray();
        AssertFailedEntriesUnchanged(Failed, 'AC17 orphan excluded');
        JQEntry.Delete(false);
        Finish302(SavedUser);
    end;

    [Test]
    procedure Scenario_AC18()
    var
        SavedUser: Code[50];
        Failed: JsonArray;
    begin
        // [SCENARIO] Get, nothing in Error: failedEntries = []
        Initialize302(SavedUser);
        Failed := GetFailedArray();
        AssertFailedEntriesUnchanged(Failed, 'AC18 no new failures');
        Finish302(SavedUser);
    end;

    [Test]
    procedure Scenario_AC19()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Entry: Record "Scheduled Entry ori";
        Handler: Codeunit "Status Msg Handler ori";
        SavedUser: Code[50];
        Response: JsonObject;
        Token: JsonToken;
        Total: Integer;
        Blocked: Integer;
    begin
        // [SCENARIO] Get on the AC15 fixture: legacy fields and entries counts equal the expected values
        Initialize302(SavedUser);
        Total := Entry.Count();
        SeedFailedEntry();
        Blocked := CountBlocked();
        CreateArgument(TempArgument, '{}');
        Handler.ExecuteGet(TempArgument);
        Response := TempArgument.GetResponseJson();
        Assert.AreEqual('Success', GetJsonText(Response, 'status'), 'AC19 status');
        Assert.IsTrue(Response.Contains('orchestratorStatus'), 'AC19 orchestratorStatus');
        Assert.IsTrue(Response.Contains('jobQueueCategoryCode'), 'AC19 category');
        Response.Get('entries', Token);
        Assert.AreEqual(Total + 1, GetJsonInt(Token.AsObject(), 'total'), 'AC19 total');
        Assert.AreEqual(Blocked, GetJsonInt(Token.AsObject(), 'blocked'), 'AC19 blocked');
        CleanupFailedEntry();
        Finish302(SavedUser);
    end;

    [Test]
    procedure Scenario_AC26()
    var
        Fixture: Record "Job Queue Entry";
        JQEntry: Record "Job Queue Entry";
        Mgt: Codeunit "Scheduler Mgt ori";
        SavedUser: Code[50];
    begin
        // [SCENARIO] MarkRearmFailed on a Ready seeded management entry sets Status Error
        Initialize302(SavedUser);
        SeedManagement(Fixture.Status::Ready, '');
        JQEntry.Get(Mgt.GetManagementJobQueueId());
        Mgt.MarkRearmFailed(JQEntry, 'NoLiveTask');
        JQEntry.Get(Mgt.GetManagementJobQueueId());
        Assert.AreEqual(JQEntry.Status::Error, JQEntry.Status, 'AC26 Status Error');
        Finish302(SavedUser);
    end;

    [Test]
    procedure Scenario_AC27()
    var
        Fixture: Record "Job Queue Entry";
        JQEntry: Record "Job Queue Entry";
        Mgt: Codeunit "Scheduler Mgt ori";
        SavedUser: Code[50];
    begin
        // [SCENARIO] MarkRearmFailed sets Error Message to RearmFailedErr with the reason
        Initialize302(SavedUser);
        SeedManagement(Fixture.Status::Ready, '');
        JQEntry.Get(Mgt.GetManagementJobQueueId());
        Mgt.MarkRearmFailed(JQEntry, 'RunAsAssignmentFailed');
        JQEntry.Get(Mgt.GetManagementJobQueueId());
        if GlobalLanguage() = 1039 then
            Assert.AreEqual('Ekki tókst að endurvekja stjórnunarverk Orchestrator eftir uppfærslu (RunAsAssignmentFailed). Keyrðu Orchestrator.Status.Restart.', JQEntry."Error Message", 'AC27 Icelandic message')
        else
            Assert.AreEqual('The Orchestrator management job could not be re-armed after upgrade (RunAsAssignmentFailed). Run Orchestrator.Status.Restart.', JQEntry."Error Message", 'AC27 message');
        Finish302(SavedUser);
    end;

    [Test]
    procedure Scenario_AC30()
    var
        TempArgument: Record "Message Argument ori" temporary;
        JQEntry: Record "Job Queue Entry";
        Handler: Codeunit "Status Msg Handler ori";
        SavedUser: Code[50];
        Serialized: Text;
    begin
        // [SCENARIO] The serialized response contains neither the parameter string nor the user id
        Initialize302(SavedUser);
        SeedFailedEntry();
        JQEntry.Get(FailedId302);
        JQEntry."Parameter String" := 'AC-SECRET-PARAM-302';
        JQEntry."User ID" := 'AC30-SECRET-USER';
        JQEntry.Modify(false);
        CreateArgument(TempArgument, '{}');
        Handler.ExecuteGet(TempArgument);
        TempArgument.GetResponseJson().WriteTo(Serialized);
        Assert.IsFalse(Serialized.Contains('AC-SECRET-PARAM-302'), 'AC30 parameter string leaked');
        Assert.IsFalse(Serialized.Contains('AC30-SECRET-USER'), 'AC30 user id leaked');
        CleanupFailedEntry();
        Finish302(SavedUser);
    end;

    local procedure Initialize302(var SavedUser: Code[50])
    var
        Setup: Record "Scheduler Setup ori";
        LibraryOrchestrator: Codeunit "Library Orchestrator";
    begin
        LibraryOrchestrator.EnsureSchedulerSetup();
        Setup.Get();
        SavedUser := Setup."Job Queue User ID";
        SetSetupUser(CopyStr(UserId(), 1, 50));
        CleanupManagementJQEntry();
        CleanupFailedEntry();
        BaselineFailed302 := GetFailedArray();
        if UnbindSubscription(CanCreateStub) then;
        BindSubscription(CanCreateStub);
    end;

    local procedure Finish302(SavedUser: Code[50])
    begin
        UnbindSubscription(CanCreateStub);
        CleanupManagementJQEntry();
        SetSetupUser(SavedUser);
    end;

    local procedure SetSetupUser(UserName: Code[50])
    var
        Setup: Record "Scheduler Setup ori";
    begin
        Setup.Get();
        Setup."Job Queue User ID" := UserName;
        Setup.Modify(false);
    end;

    local procedure SeedManagement(NewStatus: Option; ErrorText: Text)
    var
        JQEntry: Record "Job Queue Entry";
        Mgt: Codeunit "Scheduler Mgt ori";
    begin
        JQEntry.Init();
        JQEntry.ID := Mgt.GetManagementJobQueueId();
        JQEntry."Object Type to Run" := JQEntry."Object Type to Run"::Codeunit;
        JQEntry."Object ID to Run" := Codeunit::"Scheduler Handler ori";
        JQEntry.Insert(false);
        JQEntry.Status := NewStatus;
        JQEntry."Error Message" := CopyStr(ErrorText, 1, MaxStrLen(JQEntry."Error Message"));
        JQEntry.Modify(false);
    end;

    local procedure GetManagementSystemId(): Guid
    var
        JQEntry: Record "Job Queue Entry";
        Mgt: Codeunit "Scheduler Mgt ori";
    begin
        JQEntry.Get(Mgt.GetManagementJobQueueId());
        exit(JQEntry.SystemId);
    end;

    local procedure AssertManagementStatus(Expected: Option)
    var
        JQEntry: Record "Job Queue Entry";
        Mgt: Codeunit "Scheduler Mgt ori";
    begin
        JQEntry.Get(Mgt.GetManagementJobQueueId());
        Assert.AreEqual(Expected, JQEntry.Status, 'Management entry status unchanged');
    end;

    local procedure AssertManagementUnchanged(ExpectedSystemId: Guid; ExpectedError: Text)
    var
        JQEntry: Record "Job Queue Entry";
        Mgt: Codeunit "Scheduler Mgt ori";
    begin
        JQEntry.Get(Mgt.GetManagementJobQueueId());
        Assert.AreEqual(ExpectedSystemId, JQEntry.SystemId, 'SystemId unchanged');
        Assert.AreEqual(JQEntry.Status::Error, JQEntry.Status, 'Status unchanged');
        Assert.AreEqual(ExpectedError, JQEntry."Error Message", 'Error Message unchanged');
    end;

    local procedure SeedFailedEntry()
    var
        Entry: Record "Scheduled Entry ori";
        JQEntry: Record "Job Queue Entry";
    begin
        FailedId302 := CreateGuid();
        Entry.Init();
        Entry.ID := FailedId302;
        Entry.Description := 'AC15-SE';
        Entry."Object Type to Run" := Entry."Object Type to Run"::Codeunit;
        Entry."Object ID to Run" := 10035559;
        Entry.Insert(false);
        JQEntry.Init();
        JQEntry.ID := FailedId302;
        JQEntry.Description := 'AC15-JQE';
        JQEntry."Object Type to Run" := JQEntry."Object Type to Run"::Codeunit;
        JQEntry."Object ID to Run" := 10035548;
        JQEntry.Insert(false);
        JQEntry.Status := JQEntry.Status::Error;
        JQEntry."Error Message" := 'AC15-ERROR';
        JQEntry.Modify(false);
    end;

    local procedure CleanupFailedEntry()
    var
        Entry: Record "Scheduled Entry ori";
        JQEntry: Record "Job Queue Entry";
    begin
        if JQEntry.Get(FailedId302) then
            JQEntry.Delete(false);
        if Entry.Get(FailedId302) then
            Entry.Delete(false);
    end;

    local procedure CountBlocked(): Integer
    var
        Entry: Record "Scheduled Entry ori";
    begin
        Entry.SetRange(Blocked, true);
        exit(Entry.Count());
    end;

    local procedure GetResponse302(): JsonObject
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Status Msg Handler ori";
    begin
        CreateArgument(TempArgument, '{}');
        Handler.ExecuteGet(TempArgument);
        exit(TempArgument.GetResponseJson());
    end;

    local procedure GetManagementJson(): JsonObject
    var
        Response: JsonObject;
        Token: JsonToken;
    begin
        Response := GetResponse302();
        Response.Get('managementJob', Token);
        exit(Token.AsObject());
    end;

    local procedure GetFailedArray(): JsonArray
    var
        Response: JsonObject;
        Token: JsonToken;
    begin
        Response := GetResponse302();
        Response.Get('failedEntries', Token);
        exit(Token.AsArray());
    end;

    local procedure GetOwnedFailed(): JsonObject
    var
        Failed: JsonArray;
        Token: JsonToken;
    begin
        Failed := GetFailedArray();
        Assert.AreEqual(BaselineFailed302.Count() + 1, Failed.Count(), 'Exactly one owned failure added');
        foreach Token in Failed do
            if GetJsonText(Token.AsObject(), 'id') = Format(FailedId302, 0, 4) then
                exit(Token.AsObject());
        Error('Owned failed entry missing from diagnostic response.');
    end;

    local procedure AssertFailedEntriesUnchanged(Failed: JsonArray; Context: Text)
    var
        Expected: Text;
        Actual: Text;
    begin
        BaselineFailed302.WriteTo(Expected);
        Failed.WriteTo(Actual);
        Assert.AreEqual(Expected, Actual, Context);
    end;

    local procedure GetJsonText(Obj: JsonObject; KeyName: Text): Text
    var
        Token: JsonToken;
    begin
        Obj.Get(KeyName, Token);
        exit(Token.AsValue().AsText());
    end;

    local procedure AssertManagementJQEntryUnchanged(JQEntryBefore: Record "Job Queue Entry")
    var
        JQEntry: Record "Job Queue Entry";
        Mgt: Codeunit "Scheduler Mgt ori";
    begin
        JQEntry.SetLoadFields(SystemId, Status, "Earliest Start Date/Time");
        Assert.IsTrue(JQEntry.Get(Mgt.GetManagementJobQueueId()), 'Management entry should still exist');
        Assert.AreEqual(JQEntryBefore.SystemId, JQEntry.SystemId, 'SystemId should be unchanged');
        Assert.AreEqual(JQEntryBefore.Status, JQEntry.Status, 'Status should be unchanged');
        Assert.AreEqual(JQEntryBefore."Earliest Start Date/Time", JQEntry."Earliest Start Date/Time", 'Earliest Start Date/Time should be unchanged');
    end;

    local procedure CreateArgument(var TempArgument: Record "Message Argument ori" temporary; RequestJsonText: Text)
    var
        LibraryOrchestrator: Codeunit "Library Orchestrator";
        RequestJson: JsonObject;
    begin
        // The handlers read the setup row; an earlier test or a fresh tenant may have none.
        LibraryOrchestrator.EnsureSchedulerSetup();
        TempArgument.Init();
        TempArgument.Insert();
        RequestJson.ReadFrom(RequestJsonText);
        TempArgument.SetRequestJson(RequestJson);
    end;

    local procedure CleanupManagementJQEntry()
    var
        JQEntry: Record "Job Queue Entry";
        Mgt: Codeunit "Scheduler Mgt ori";
    begin
        if JQEntry.Get(Mgt.GetManagementJobQueueId()) then begin
            JQEntry.Status := JQEntry.Status::"On Hold";
            JQEntry.Modify(false);
            JQEntry.Delete(false);
        end;
    end;

    local procedure GetJsonInt(Obj: JsonObject; KeyName: Text): Integer
    var
        Token: JsonToken;
    begin
        Obj.Get(KeyName, Token);
        exit(Token.AsValue().AsInteger());
    end;

    [Test]
    procedure M19_StatusRestart_Refused()
    var
        Refusal: Codeunit "Orch Dispatch Helper ori";
    begin
        // Issue #529: a caller without the right is refused; the same caller with only that right gets past it.
        // The type also writes Job Queue Entry: the control gets past Scheduler Setup and stops at that right.
        Refusal.ExpectSetNextStep('BIFROST Orchestr ori');
        Refusal.AssertRefused("Message Type ori"::"Orchestrator.Status.Restart", '{}', Database::"Scheduler Setup ori", true, 'Orch T SchSetup ori', '{}', 'TableData 472 ');
    end;

    [Test]
    procedure M19_StatusRestartIfNeeded_Refused()
    var
        Refusal: Codeunit "Orch Dispatch Helper ori";
    begin
        // Issue #529: a caller without the right is refused; the same caller with only that right gets past it.
        // The type also writes Job Queue Entry: the control gets past Scheduler Setup and stops at that right.
        Refusal.ExpectSetNextStep('BIFROST Orchestr ori');
        Refusal.AssertRefused("Message Type ori"::"Orchestrator.Status.RestartIfNeeded", '{}', Database::"Scheduler Setup ori", true, 'Orch T SchSetup ori', '{}', 'TableData 472 ');
    end;
}
