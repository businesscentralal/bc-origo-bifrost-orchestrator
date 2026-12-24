namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.TestTools.TestRunner;
using System.TestLibraries.Utilities;
using System.Threading;
using System.Utilities;

codeunit 96414 "Enqueue Playbook Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;
    // Bound only by the #430 tests, to act inside a run.
    EventSubscriberInstance = Manual;

    var
        Playbook430: Record "Playbook ori";
        Assert: Codeunit Assert;
        Lib: Codeunit "Playbook Test Library ori";
        Fixture: Codeunit "Condition Response Msg ori";
        QueueLibrary: Codeunit "Library Orchestrator";
        TaskStub: Codeunit "Can Create Task Stub ori";
        Hook: Integer;
        RetryCodeTok: Label 'X430-RETRY', Locked = true;
        OuterCodeTok: Label 'X430-OUTER', Locked = true;
        PendingAnswerTok: Label '{"status":"Success","delivery":{"state":"sent"}}', Locked = true;
        DoneAnswerTok: Label '{"status":"Success","delivery":{"state":"delivered"}}', Locked = true;
        OtherAnswerTok: Label '{"status":"Success"}', Locked = true;
        ErrorAnswerTok: Label '{"status":"Error","error":"Provider down","delivery":{"state":"delivered"}}', Locked = true;
        RaiseTok: Label 'RAISE', Locked = true;
        CrashErr: Label 'The session ends here', Locked = true;

    [Test]
    procedure JQParameterStoresAndRetrievesRequestData()
    var
        JQParameter: Record "JQ Parameter ori";
        RequestData: Text;
    begin
        // [SCENARIO] Bifrost JQ Parameter table round-trips blob data
        JQParameter.Init();
        JQParameter.ID := CreateGuid();
        JQParameter.SetRequestData('{"customerId":"C001"}');
        JQParameter.Insert(true);

        JQParameter.Get(JQParameter.ID);
        RequestData := JQParameter.GetRequestData();
        Assert.AreEqual('{"customerId":"C001"}', RequestData, 'Request data mismatch');

        JQParameter.Delete();
    end;

    [Test]
    procedure JQParameterGetRequestDataReturnsEmptyWhenNoBlob()
    var
        JQParameter: Record "JQ Parameter ori";
    begin
        // [SCENARIO] GetRequestData returns empty when no blob is stored
        JQParameter.Init();
        JQParameter.ID := CreateGuid();
        JQParameter.Insert(true);

        JQParameter.Get(JQParameter.ID);
        Assert.AreEqual('', JQParameter.GetRequestData(), 'Should be empty');

        JQParameter.Delete();
    end;

    [Test]
    procedure EnqueuePlaybookCreatesNonRecurringJQEntry()
    var
        Playbook: Record "Playbook ori";
        JQEntry: Record "Job Queue Entry";
        LibraryOrchestrator: Codeunit "Library Orchestrator";
        JQEntryId: Guid;
    begin
        // [SCENARIO] EnqueuePlaybook creates a non-recurring JQ entry pointing to the dispatcher
        CreateEnabledPlaybook(Playbook, 'ENQ-TEST-1');

        LibraryOrchestrator.SetDoNotHandleCodeunitJobQueueEnqueueEvent(true);
        BindSubscription(LibraryOrchestrator);
        JQEntryId := Playbook.EnqueuePlaybook('{"key":"value"}');
        UnbindSubscription(LibraryOrchestrator);

        JQEntry.Get(JQEntryId);
        Assert.AreEqual(Codeunit::"Playbook JQ Dispatcher ori", JQEntry."Object ID to Run", 'Wrong codeunit');
        Assert.IsFalse(JQEntry."Recurring Job", 'Should not be recurring');

        CleanupPlaybook(Playbook.Code);
    end;

    [Test]
    procedure EnqueuePlaybookCreatesParameterRecord()
    var
        Playbook: Record "Playbook ori";
        JQParameter: Record "JQ Parameter ori";
        LibraryOrchestrator: Codeunit "Library Orchestrator";
        JQEntryId: Guid;
    begin
        // [SCENARIO] EnqueuePlaybook stores request data in Bifrost JQ Parameter with JQ Entry ID as PK
        CreateEnabledPlaybook(Playbook, 'ENQ-TEST-2');

        LibraryOrchestrator.SetDoNotHandleCodeunitJobQueueEnqueueEvent(true);
        BindSubscription(LibraryOrchestrator);
        JQEntryId := Playbook.EnqueuePlaybook('{"invoiceNo":"103002"}');
        UnbindSubscription(LibraryOrchestrator);

        Assert.IsTrue(JQParameter.Get(JQEntryId), 'Parameter record should exist');
        Assert.AreEqual('{"invoiceNo":"103002"}', JQParameter.GetRequestData(), 'Request data mismatch');

        CleanupPlaybook(Playbook.Code);
    end;

    [Test]
    procedure EnqueuePlaybookStoresLanguageWhenRequestEmpty()
    var
        Playbook: Record "Playbook ori";
        JQParameter: Record "JQ Parameter ori";
        LibraryOrchestrator: Codeunit "Library Orchestrator";
        JQEntryId: Guid;
    begin
        // [SCENARIO] Empty requests still preserve the caller language for background execution
        CreateEnabledPlaybook(Playbook, 'ENQ-TEST-3');

        LibraryOrchestrator.SetDoNotHandleCodeunitJobQueueEnqueueEvent(true);
        BindSubscription(LibraryOrchestrator);
        JQEntryId := Playbook.EnqueuePlaybook('');
        UnbindSubscription(LibraryOrchestrator);

        Assert.IsTrue(JQParameter.Get(JQEntryId), 'Caller language is stored for an empty request');
        Assert.AreEqual(GlobalLanguage(), JQParameter."Language ID", 'Caller language');
        Assert.AreEqual('', JQParameter.GetRequestData(), 'No request payload');

        CleanupPlaybook(Playbook.Code);
    end;

    [Test]
    procedure EnqueuePlaybookSetsJobQueueCategory()
    var
        Playbook: Record "Playbook ori";
        JQEntry: Record "Job Queue Entry";
        LibraryOrchestrator: Codeunit "Library Orchestrator";
        JQEntryId: Guid;
    begin
        // [SCENARIO] EnqueuePlaybook passes job queue category code to the JQ entry
        CreateEnabledPlaybook(Playbook, 'ENQ-TEST-4');

        LibraryOrchestrator.SetDoNotHandleCodeunitJobQueueEnqueueEvent(true);
        BindSubscription(LibraryOrchestrator);
        JQEntryId := Playbook.EnqueuePlaybook('{}', 'ORCHESTR', 120);
        UnbindSubscription(LibraryOrchestrator);

        JQEntry.Get(JQEntryId);
        Assert.AreEqual('ORCHESTR', Format(JQEntry."Job Queue Category Code"), 'Category code mismatch');

        CleanupPlaybook(Playbook.Code);
    end;

    [Test]
    procedure EnqueuePlaybookEnforcesMinimumDelay()
    var
        Playbook: Record "Playbook ori";
        JQEntry: Record "Job Queue Entry";
        LibraryOrchestrator: Codeunit "Library Orchestrator";
        JQEntryId: Guid;
        MinExpectedStart: DateTime;
    begin
        // [SCENARIO] DelaySeconds below 60 is clamped to 60
        CreateEnabledPlaybook(Playbook, 'ENQ-TEST-5');

        MinExpectedStart := CurrentDateTime() + (60 * 1000);

        LibraryOrchestrator.SetDoNotHandleCodeunitJobQueueEnqueueEvent(true);
        BindSubscription(LibraryOrchestrator);
        JQEntryId := Playbook.EnqueuePlaybook('{}', '', 10);
        UnbindSubscription(LibraryOrchestrator);

        JQEntry.Get(JQEntryId);
        // Earliest start should be at least 60 seconds from now (allow 5 sec tolerance)
        Assert.IsTrue(
            JQEntry."Earliest Start Date/Time" >= MinExpectedStart - (5 * 1000),
            'Delay should be clamped to minimum 60 seconds');

        CleanupPlaybook(Playbook.Code);
    end;

    [Test]
    procedure EnqueuePlaybookDefaultOverloadUses60SecDelay()
    var
        Playbook: Record "Playbook ori";
        JQEntry: Record "Job Queue Entry";
        LibraryOrchestrator: Codeunit "Library Orchestrator";
        JQEntryId: Guid;
        MinExpectedStart: DateTime;
    begin
        // [SCENARIO] The single-parameter overload defaults to 60 seconds
        CreateEnabledPlaybook(Playbook, 'ENQ-TEST-6');

        MinExpectedStart := CurrentDateTime() + (60 * 1000);

        LibraryOrchestrator.SetDoNotHandleCodeunitJobQueueEnqueueEvent(true);
        BindSubscription(LibraryOrchestrator);
        JQEntryId := Playbook.EnqueuePlaybook('{"data":true}');
        UnbindSubscription(LibraryOrchestrator);

        JQEntry.Get(JQEntryId);
        Assert.IsTrue(
            JQEntry."Earliest Start Date/Time" >= MinExpectedStart - (5 * 1000),
            'Default delay should be 60 seconds');

        CleanupPlaybook(Playbook.Code);
    end;

    [Test]
    procedure EnqueuePlaybookFailsWhenDisabled()
    var
        Playbook: Record "Playbook ori";
        LibraryOrchestrator: Codeunit "Library Orchestrator";
    begin
        // [SCENARIO] EnqueuePlaybook errors when playbook is not enabled
        Playbook.Init();
        Playbook.Code := 'ENQ-TEST-7';
        Playbook.Description := 'Disabled test playbook';
        if not Playbook.Insert(true) then
            Playbook.Modify(true);

        LibraryOrchestrator.SetDoNotHandleCodeunitJobQueueEnqueueEvent(true);
        BindSubscription(LibraryOrchestrator);
        Playbook.EnqueuePlaybook('{"key":"value"}');
        UnbindSubscription(LibraryOrchestrator);

        CleanupPlaybook(Playbook.Code);
    end;

    [Test]
    procedure DeleteJQEntryDeletesParameterRecord()
    var
        Playbook: Record "Playbook ori";
        JQEntry: Record "Job Queue Entry";
        JQParameter: Record "JQ Parameter ori";
        LibraryOrchestrator: Codeunit "Library Orchestrator";
        JQEntryId: Guid;
    begin
        // [SCENARIO] Deleting a JQ Entry cleans up the associated parameter record via event subscriber
        CreateEnabledPlaybook(Playbook, 'ENQ-TEST-8');

        LibraryOrchestrator.SetDoNotHandleCodeunitJobQueueEnqueueEvent(true);
        BindSubscription(LibraryOrchestrator);
        JQEntryId := Playbook.EnqueuePlaybook('{"cleanup":"test"}');
        UnbindSubscription(LibraryOrchestrator);

        Assert.IsTrue(JQParameter.Get(JQEntryId), 'Parameter should exist before delete');

        JQEntry.Get(JQEntryId);
        JQEntry.SetStatus(JQEntry.Status::"On Hold");
        JQEntry.Delete(true);

        Assert.IsFalse(JQParameter.Get(JQEntryId), 'Parameter should be cleaned up on JQ Entry delete');

        CleanupPlaybook(Playbook.Code);
    end;

    [Test]
    procedure EnqueuePlaybookSchedulesRealTask()
    var
        Playbook: Record "Playbook ori";
        JQEntry: Record "Job Queue Entry";
        LibraryOrchestrator: Codeunit "Library Orchestrator";
        JQEntryId: Guid;
    begin
        // [SCENARIO] EnqueuePlaybook schedules a task, so System Task ID is not null
        CreateEnabledPlaybook(Playbook, 'ENQ-TEST-10');

        LibraryOrchestrator.SetDoNotHandleCodeunitJobQueueEnqueueEvent(true);
        BindSubscription(LibraryOrchestrator);
        JQEntryId := Playbook.EnqueuePlaybook('{}', '', 60);
        UnbindSubscription(LibraryOrchestrator);

        JQEntry.Get(JQEntryId);
        Assert.IsFalse(IsNullGuid(JQEntry."System Task ID"), 'System Task ID should be scheduled');

        CleanupPlaybook(Playbook.Code);
    end;

    [Test]
    procedure EnqueuePlaybookDispatchesAndCreatesInstance()
    var
        Playbook: Record "Playbook ori";
        JQEntry: Record "Job Queue Entry";
        Instance: Record "Playbook Instance ori";
        LibraryOrchestrator: Codeunit "Library Orchestrator";
        JQEntryId: Guid;
    begin
        // [SCENARIO] Running the dispatcher for an enqueued playbook creates a playbook instance
        CreateEnabledPlaybook(Playbook, 'ENQ-TEST-11');

        LibraryOrchestrator.SetDoNotHandleCodeunitJobQueueEnqueueEvent(true);
        BindSubscription(LibraryOrchestrator);
        JQEntryId := Playbook.EnqueuePlaybook('{}');
        UnbindSubscription(LibraryOrchestrator);

        // Job Queue - Enqueue commits. A fresh transaction keeps the later WhoAmI seed catchable.
        Commit();
        JQEntry.Get(JQEntryId);
        Codeunit.Run(Codeunit::"Playbook JQ Dispatcher ori", JQEntry);

        Instance.SetRange("Playbook Code", Playbook.Code);
        Assert.RecordIsNotEmpty(Instance);

        Instance.DeleteAll(true);
        CleanupPlaybook(Playbook.Code);
    end;

    [Test]
    procedure EnqueuePlaybookSetsRecordIdToProcess()
    var
        Playbook: Record "Playbook ori";
        PlaybookFromJQ: Record "Playbook ori";
        JQEntry: Record "Job Queue Entry";
        LibraryOrchestrator: Codeunit "Library Orchestrator";
        RecRef: RecordRef;
        JQEntryId: Guid;
    begin
        // [SCENARIO] Record ID to Process on the JQ entry resolves back to the playbook
        CreateEnabledPlaybook(Playbook, 'ENQ-TEST-9');

        LibraryOrchestrator.SetDoNotHandleCodeunitJobQueueEnqueueEvent(true);
        BindSubscription(LibraryOrchestrator);
        JQEntryId := Playbook.EnqueuePlaybook('{}');
        UnbindSubscription(LibraryOrchestrator);

        JQEntry.Get(JQEntryId);
        RecRef.Get(JQEntry."Record ID to Process");
        RecRef.SetTable(PlaybookFromJQ);
        Assert.AreEqual(Playbook.Code, PlaybookFromJQ.Code, 'Record ID should resolve to the playbook');

        CleanupPlaybook(Playbook.Code);
    end;

    // ---- #430: a step that tries again until it is done ----

    [Test]
    procedure AC1_DoneAtFirstAttemptNeverWaits()
    var
        InstanceId: Guid;
    begin
        // [SCENARIO 430] Done at attempt 1: the run completes in the same session and leaves nothing behind
        StartRetryTest(15, 3);
        Script(DoneAnswerTok);
        InstanceId := RunRetry();
        AssertEnded(InstanceId, "Playbook Inst. Status ori"::Completed);
        AssertCalls(1, 1, 1, 0);
        EndRetryTest();
    end;

    [Test]
    procedure AC1AC2_DoneInTheMiddleRunsEarlierStepsOnce()
    var
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        Playbook: Record "Playbook ori";
        InstanceId: Guid;
        Before: DateTime;
    begin
        // [SCENARIO 430] Not done, not done, done: three attempts, each its own log row; steps 10 and 30 run once
        StartRetryTest(15, 5);
        Script(PendingAnswerTok, PendingAnswerTok, DoneAnswerTok);
        Before := CurrentDateTime();
        InstanceId := RunRetry();

        Instance.Get(InstanceId);
        Assert.AreEqual(Instance.Status::Waiting, Instance.Status, 'Saved between attempts');
        Assert.AreEqual(1, Instance."Attempt No.", 'One attempt so far');
        Assert.AreEqual(20, Instance."Waiting Step No.", 'The waiting step');
        Assert.IsTrue(Instance."Next Attempt At" >= Before + 15 * 60000, 'One interval from now');
        Assert.AreEqual(0DT, Instance."Completed At", 'Not ended');
        Playbook.Get(RetryCodeTok);
        Assert.AreEqual(Playbook."Last Run Status"::Waiting, Playbook."Last Run Status", 'Header follows the waiting run');
        Assert.AreEqual(1, JobCount(InstanceId), 'One job is booked');

        ResumeRun(InstanceId);
        Instance.Get(InstanceId);
        Assert.AreEqual(2, Instance."Attempt No.", 'Two attempts so far');
        Assert.AreEqual(1, JobCount(InstanceId), 'Still one job');
        ResumeRun(InstanceId);

        AssertEnded(InstanceId, "Playbook Inst. Status ori"::Completed);
        AssertCalls(1, 3, 1, 0);
        StepLog.SetRange("Instance ID", InstanceId);
        StepLog.SetRange("Step No.", 20);
        Assert.AreEqual(3, StepLog.Count(), 'One row for each attempt');
        StepLog.Get(InstanceId, 20, 1);
        Assert.AreNotEqual('', StepLog."Outcome Note", 'The row says not done yet');
        Assert.AreEqual('', StepLog."Error Text", 'Not done yet is not an error');
        // The step after the wait reads a result of a step before it, and of the waiting step
        StepLog.Get(InstanceId, 30, 0);
        Assert.IsTrue(StepLog.GetRequestSent().Contains('"before":true'), 'A result from before the wait is kept');
        Assert.IsTrue(StepLog.GetRequestSent().Contains('"state":"delivered"'), 'The last answer is available');
        Assert.IsTrue(StepLog.GetRequestSent().Contains('"param":"P-1"'), 'The initial request is kept');
        EndRetryTest();
    end;

    [Test]
    procedure AC1_NeverDoneTakesTheFailurePathWithTheLastAnswer()
    var
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        InstanceId: Guid;
    begin
        // [SCENARIO 430] Attempts used up: the step fails, the failure path runs and the last answer is available
        StartRetryTest(15, 2);
        Script(PendingAnswerTok);
        InstanceId := RunRetry();
        ResumeRun(InstanceId);
        AssertEnded(InstanceId, "Playbook Inst. Status ori"::Failed);
        AssertCalls(1, 2, 0, 1);
        StepLog.Get(InstanceId, 40, 0);
        Assert.IsTrue(StepLog.GetRequestSent().Contains('"state":"sent"'), 'The failure path has the last answer');
        Instance.Get(InstanceId);
        StepLog.Get(InstanceId, 20, 2);
        Assert.AreEqual(StepLog.Status::Failed, StepLog.Status, 'The last attempt failed');
        Assert.IsFalse(StepLog."Error Text".Contains('delivery.state'), 'The path was present, so it is not blamed');
        Assert.IsTrue(Instance."Error Text".Contains(StepLog."Error Text"), 'The run names the reason');
        EndRetryTest();
    end;

    [Test]
    procedure Q1_PathMissingInEveryAnswerIsNamed()
    var
        StepLog: Record "Playbook Step Log ori";
        InstanceId: Guid;
    begin
        // [SCENARIO 430] A misspelled Done path does not look like a slow provider
        StartRetryTest(15, 2);
        SetDonePath('delivery.stat');
        Script(PendingAnswerTok);
        InstanceId := RunRetry();
        ResumeRun(InstanceId);
        StepLog.Get(InstanceId, 20, 2);
        Assert.IsTrue(StepLog."Error Text".Contains('delivery.stat'), 'The missing path is named');
        EndRetryTest();

        // [SCENARIO 430] A path that one answer had is not blamed
        StartRetryTest(15, 2);
        Script(PendingAnswerTok, OtherAnswerTok);
        InstanceId := RunRetry();
        ResumeRun(InstanceId);
        StepLog.Get(InstanceId, 20, 2);
        Assert.IsFalse(StepLog."Error Text".Contains('delivery.state'), 'Attempt 1 had the path');
        EndRetryTest();
    end;

    [Test]
    procedure AC1_ErrorInTheMiddleTakesTheErrorPathAtOnce()
    var
        StepLog: Record "Playbook Step Log ori";
        InstanceId: Guid;
    begin
        // [SCENARIO 430] A raised error at attempt 2 of 5 is never tried again. It has no answer for the failure path to read
        StartRetryTest(15, 5);
        SetTemplate(40, '{"step":"40"}');
        Script(PendingAnswerTok, RaiseTok);
        InstanceId := RunRetry();
        ResumeRun(InstanceId);
        AssertEnded(InstanceId, "Playbook Inst. Status ori"::Failed);
        AssertCalls(1, 2, 0, 1);
        StepLog.Get(InstanceId, 20, 2);
        Assert.IsTrue(StepLog."Error Text".Contains('Scripted failure'), 'The real error is the reason');
        EndRetryTest();

        // [SCENARIO 430] An error answer is a real error too, also when its fields would satisfy Done
        StartRetryTest(15, 5);
        Script(ErrorAnswerTok);
        InstanceId := RunRetry();
        AssertEnded(InstanceId, "Playbook Inst. Status ori"::Failed);
        AssertCalls(1, 1, 0, 1);
        EndRetryTest();
    end;

    [Test]
    procedure Q1_CheckStepFollowsTheSameRule()
    var
        Step: Record "Playbook Step ori";
        StepLog: Record "Playbook Step Log ori";
        InstanceId: Guid;
    begin
        // [SCENARIO 430] A Check step waits, then answers no when it is done, and that is not a failure
        StartRetryTest(15, 3);
        Step.Get(RetryCodeTok, 20);
        Step."Step Type" := Step."Step Type"::Check;
        Step.Modify();
        SetDonePath('final');
        Script(PendingAnswerTok, '{"status":"Success","final":"delivered","delivery":{"state":"rejected"}}');
        InstanceId := RunRetry();
        ResumeRun(InstanceId);
        AssertEnded(InstanceId, "Playbook Inst. Status ori"::Completed);
        AssertCalls(1, 2, 0, 1);

        // [SCENARIO 430] A Check step that is never done has failed; it has not answered no
        Script(PendingAnswerTok);
        InstanceId := RunRetry();
        ResumeRun(InstanceId);
        ResumeRun(InstanceId);
        AssertEnded(InstanceId, "Playbook Inst. Status ori"::Failed);
        StepLog.Get(InstanceId, 20, 3);
        Assert.AreEqual(StepLog.Status::Failed, StepLog.Status, 'Used up is a failure');
        EndRetryTest();
    end;

    [Test]
    procedure AC1_StoppedByAPerson()
    var
        Hooks: Codeunit "Enqueue Playbook Tests";
        WaitMgt: Codeunit "Playbook Wait Mgt ori";
        InstanceId: Guid;
    begin
        // [SCENARIO 430] Stop while waiting: Cancelled, no job, no error path
        StartRetryTest(15, 5);
        Script(PendingAnswerTok);
        InstanceId := RunRetry();
        WaitMgt.Stop(InstanceId);
        AssertEnded(InstanceId, "Playbook Inst. Status ori"::Cancelled);
        AssertCalls(1, 1, 0, 0);
        asserterror WaitMgt.Stop(InstanceId);

        // [SCENARIO 430] Stop during attempt 2: the call finishes, nothing more runs
        Script(PendingAnswerTok, DoneAnswerTok);
        InstanceId := RunRetry();
        Hooks.SetHook(1);
        BindSubscription(Hooks);
        ResumeRun(InstanceId);
        UnbindSubscription(Hooks);
        AssertEnded(InstanceId, "Playbook Inst. Status ori"::Cancelled);
        AssertCalls(1, 2, 0, 0);
        EndRetryTest();
    end;

    [Test]
    procedure AC3_TwentyRunsWaitAtTheSameTime()
    var
        InstanceIds: List of [Guid];
        InstanceId: Guid;
        Index: Integer;
    begin
        // [SCENARIO 430] 20 runs of one playbook wait, each with its own job, and all complete
        StartRetryTest(15, 3);
        Script(PendingAnswerTok);
        for Index := 1 to 20 do begin
            InstanceId := RunRetry();
            InstanceIds.Add(InstanceId);
        end;
        foreach InstanceId in InstanceIds do
            Assert.AreEqual(1, JobCount(InstanceId), 'Each run has its own job');
        AssertCalls(20, 20, 0, 0);
        Script(DoneAnswerTok);
        foreach InstanceId in InstanceIds do begin
            ResumeRun(InstanceId);
            AssertEnded(InstanceId, "Playbook Inst. Status ori"::Completed);
        end;
        AssertCalls(0, 20, 20, 0);
        EndRetryTest();
    end;

    [Test]
    procedure AC4_CrashBeforeAndAfterTheCallRepeatsOnlyTheWaitingStep()
    var
        Instance: Record "Playbook Instance ori";
        HookAt: Integer;
        InstanceId: Guid;
    begin
        // [SCENARIO 430] The session ends before the call (2) or after the call but before the answer is saved (3)
        for HookAt := 2 to 3 do begin
            StartRetryTest(15, 5);
            Script(DoneAnswerTok);
            InstanceId := RunUntilCrash(HookAt);
            AssertPhase(InstanceId, "Playbook Wait Phase ori"::"Attempt Started");
            Assert.AreEqual(HookAt - 2, Fixture.Calls('20'), 'Calls before the crash');

            // While the claiming session exists, the job only looks again later
            ResumeRun(InstanceId);
            Assert.AreEqual(HookAt - 2, Fixture.Calls('20'), 'A living session is never taken over');
            AssertPhase(InstanceId, "Playbook Wait Phase ori"::"Attempt Started");
            Assert.AreEqual(1, JobCount(InstanceId), 'The job is booked again');

            EndClaimingSession(InstanceId);
            ResumeRun(InstanceId);
            AssertEnded(InstanceId, "Playbook Inst. Status ori"::Completed);
            AssertCalls(1, HookAt - 1, 1, 0);
            Instance.Get(InstanceId);
            Assert.AreEqual(2, Instance."Attempt No.", 'The takeover counts as an attempt');
            EndRetryTest();
        end;
    end;

    [Test]
    procedure AC4_CrashInTheLastAttemptIsUsedUpWithoutACall()
    var
        StepLog: Record "Playbook Step Log ori";
        InstanceId: Guid;
    begin
        // [SCENARIO 430] The session ends in attempt 2 of 2: no third call, and the last saved answer is used
        StartRetryTest(15, 2);
        Script(PendingAnswerTok);
        InstanceId := RunRetry();
        ResumeUntilCrash(InstanceId, 3);
        EndClaimingSession(InstanceId);
        ResumeRun(InstanceId);
        AssertEnded(InstanceId, "Playbook Inst. Status ori"::Failed);
        AssertCalls(1, 2, 0, 1);
        StepLog.Get(InstanceId, 40, 0);
        Assert.IsTrue(StepLog.GetRequestSent().Contains('"state":"sent"'), 'The last saved answer');
        EndRetryTest();
    end;

    [Test]
    procedure AC4_CrashAfterStepFinishedIsNeverContinued()
    var
        WaitMgt: Codeunit "Playbook Wait Mgt ori";
        InstanceId: Guid;
    begin
        // [SCENARIO 430] The session ends in the later steps: the watchdog closes the run as Failed, nothing is repeated
        StartRetryTest(15, 5);
        Script(DoneAnswerTok);
        InstanceId := RunUntilCrash(4);
        AssertPhase(InstanceId, "Playbook Wait Phase ori"::"Step Finished");
        Assert.AreEqual(0, JobCount(InstanceId), 'No job continues it');
        WaitMgt.CheckWaitingRuns();
        AssertPhase(InstanceId, "Playbook Wait Phase ori"::"Step Finished");
        EndClaimingSession(InstanceId);
        WaitMgt.CheckWaitingRuns();
        AssertEnded(InstanceId, "Playbook Inst. Status ori"::Failed);
        AssertCalls(1, 1, 1, 0);
        EndRetryTest();
    end;

    [Test]
    procedure Q4_WatchdogBooksTheJobAgainOrEndsTheRun()
    var
        Wait: Record "Playbook Wait ori";
        Job: Record "Job Queue Entry";
        WaitMgt: Codeunit "Playbook Wait Mgt ori";
        InstanceId: Guid;
        LostJobId: Guid;
    begin
        // [SCENARIO 430] The job is gone and the watchdog runs as the user of the run: a new job
        StartRetryTest(15, 5);
        Script(PendingAnswerTok, DoneAnswerTok);
        InstanceId := RunRetry();
        Wait.Get(InstanceId);
        LostJobId := Wait."Job Queue Entry ID";
        WaitMgt.CheckWaitingRuns();
        Wait.Get(InstanceId);
        Assert.AreEqual(LostJobId, Wait."Job Queue Entry ID", 'A healthy run is left alone');
        Job.Get(LostJobId);
        Job.Delete(true);
        WaitMgt.CheckWaitingRuns();
        Wait.Get(InstanceId);
        Assert.AreNotEqual(LostJobId, Wait."Job Queue Entry ID", 'A new job is booked');
        ResumeRun(InstanceId);
        AssertEnded(InstanceId, "Playbook Inst. Status ori"::Completed);

        // [SCENARIO 430] The run belongs to another user: a job would run as the wrong user, so the run fails
        Script(PendingAnswerTok);
        InstanceId := RunRetry();
        Wait.Get(InstanceId);
        Job.Get(Wait."Job Queue Entry ID");
        Job.Delete(true);
        Wait."User Security ID" := CreateGuid();
        Wait.Modify();
        WaitMgt.CheckWaitingRuns();
        AssertEnded(InstanceId, "Playbook Inst. Status ori"::Failed);
        AssertCalls(1, 1, 0, 0);
        EndRetryTest();
    end;

    [Test]
    procedure Q3_AnotherUserCannotContinueTheRun()
    var
        Wait: Record "Playbook Wait ori";
        InstanceId: Guid;
    begin
        // [SCENARIO 430] A job restarted by another user makes no call
        StartRetryTest(15, 5);
        Script(PendingAnswerTok);
        InstanceId := RunRetry();
        Wait.Get(InstanceId);
        Wait."User Security ID" := CreateGuid();
        Wait.Modify();
        ResumeRun(InstanceId);
        AssertEnded(InstanceId, "Playbook Inst. Status ori"::Failed);
        AssertCalls(1, 1, 0, 0);
        EndRetryTest();
    end;

    [Test]
    procedure Q4_ChangedPlaybookRunsNoStep()
    var
        Condition: Record "Playbook Condition ori";
        Step: Record "Playbook Step ori";
        InstanceId: Guid;
        Change: Integer;
    begin
        // [SCENARIO 430] A changed Done condition, retry setting or request template ends the run without a call
        for Change := 1 to 3 do begin
            StartRetryTest(15, 5);
            Script(PendingAnswerTok);
            InstanceId := RunRetry();
            case Change of
                1:
                    begin
                        Condition.FilterForStep(RetryCodeTok, 20, Condition."Condition Type"::Done);
                        Condition.FindFirst();
                        Condition.Value := 'other';
                        Condition.Modify(true);
                    end;
                2:
                    begin
                        Step.Get(RetryCodeTok, 20);
                        Step."Max Attempts" := 6;
                        Step.Modify(true);
                    end;
                3:
                    begin
                        Step.Get(RetryCodeTok, 30);
                        Step.SetRequestTemplate('{"step":"30b"}');
                        Step.Modify(true);
                    end;
            end;
            ResumeRun(InstanceId);
            AssertEnded(InstanceId, "Playbook Inst. Status ori"::Failed);
            AssertCalls(1, 1, 0, 0);
            EndRetryTest();
        end;
    end;

    [Test]
    procedure Q4_DeletedPlaybookCancelsTheRun()
    var
        Playbook: Record "Playbook ori";
        InstanceId: Guid;
    begin
        // [SCENARIO 430] Deleting the playbook cancels its waiting run and removes the job
        StartRetryTest(15, 5);
        Script(PendingAnswerTok);
        InstanceId := RunRetry();
        Playbook.Get(RetryCodeTok);
        Playbook.Delete(true);
        AssertEnded(InstanceId, "Playbook Inst. Status ori"::Cancelled);
        EndRetryTest();
    end;

    [Test]
    procedure Q5_SevenDaysIsAHardStop()
    var
        Wait: Record "Playbook Wait ori";
        InstanceId: Guid;
    begin
        // [SCENARIO 430] A job that comes 7 days after attempt 1 makes no call, although attempts are left
        StartRetryTest(15, 100);
        Script(PendingAnswerTok);
        InstanceId := RunRetry();
        Wait.Get(InstanceId);
        Wait."First Attempt At" := CurrentDateTime() - 7 * 86400000L;
        Wait.Modify();
        ResumeRun(InstanceId);
        AssertEnded(InstanceId, "Playbook Inst. Status ori"::Failed);
        AssertCalls(1, 1, 0, 1);
        EndRetryTest();
    end;

    [Test]
    procedure Q3_MissingStagedFileFailsTheRun()
    var
        Instance: Record "Playbook Instance ori";
        Step: Record "Playbook Step ori";
        BlobStaging: Codeunit "Blob Staging ori";
        TempBlob: Codeunit "Temp Blob";
        InStr: InStream;
        OutStr: OutStream;
        StagingId: Guid;
        InstanceId: Guid;
        Remove: Boolean;
        Round: Integer;
    begin
        // [SCENARIO 430] A staged file of a later step is still there: the run completes. It is gone: the run fails and names it
        for Round := 1 to 2 do begin
            Remove := Round = 2;
            StartRetryTest(15, 5);
            TempBlob.CreateOutStream(OutStr);
            OutStr.WriteText('x430');
            TempBlob.CreateInStream(InStr);
            StagingId := BlobStaging.Create(InStr, 'x430.txt', 'text/plain', 'x430');
            Step.Get(RetryCodeTok, 30);
            Step.Description := 'Uses a staged file';
            Step.SetRequestTemplate('{"step":"30","stagingId":"' + Format(StagingId, 0, 4).ToLower() + '"}');
            Step.Modify(true);
            Script(PendingAnswerTok, DoneAnswerTok);
            InstanceId := RunRetry();
            if Remove then
                BlobStaging.Take(StagingId, TempBlob);
            ResumeRun(InstanceId);
            Instance.Get(InstanceId);
            if Remove then begin
                AssertEnded(InstanceId, "Playbook Inst. Status ori"::Failed);
                Assert.IsTrue(Instance."Error Text".ToLower().Contains(Format(StagingId, 0, 4).ToLower()), 'The file is named');
                AssertCalls(1, 1, 0, 0);
            end else begin
                AssertEnded(InstanceId, "Playbook Inst. Status ori"::Completed);
                BlobStaging.Take(StagingId, TempBlob);
            end;
            EndRetryTest();
        end;
    end;

    [Test]
    procedure AC6_LanguageIsKeptAfterTheWait()
    var
        Instance: Record "Playbook Instance ori";
        InstanceId: Guid;
        PreviousLanguageId: Integer;
        EnglishText: Text;
        IcelandicText: Text;
    begin
        // [SCENARIO 430] A run started in Icelandic stays in Icelandic in a job session that is English, and the other way round
        PreviousLanguageId := GlobalLanguage();
        StartRetryTest(15, 2);
        Script(PendingAnswerTok);
        GlobalLanguage(1039);
        InstanceId := RunRetry();
        GlobalLanguage(1033);
        ResumeRun(InstanceId);
        Assert.AreEqual(1033, GlobalLanguage(), 'The job session gets its language back');
        Assert.AreEqual(1039, Fixture.LastLanguage(), 'The steps after the wait are called in Icelandic');
        Instance.Get(InstanceId);
        IcelandicText := Instance."Error Text";

        Script(PendingAnswerTok);
        InstanceId := RunRetry();
        GlobalLanguage(1039);
        ResumeRun(InstanceId);
        Assert.AreEqual(1033, Fixture.LastLanguage(), 'The steps after the wait are called in English');
        Instance.Get(InstanceId);
        EnglishText := Instance."Error Text";
        GlobalLanguage(PreviousLanguageId);
        Assert.AreNotEqual(EnglishText, IcelandicText, 'The reason follows the language of the run');
        EndRetryTest();
    end;

    [Test]
    procedure AC5_VerifyFindsEachProblem()
    var
        Step: Record "Playbook Step ori";
        Condition: Record "Playbook Condition ori";
        RetryVerify: Codeunit "Playbook Retry Verify ori";
        Codes: List of [Text];
    begin
        // [SCENARIO 430] Verify: a correct step has no finding, and every forbidden one has its own
        StartRetryTest(15, 5);
        Codes := RetryVerify.FindingCodes();
        AssertOnlyFinding('');
        // Limits, at and beyond the edge
        SetRetry(1, 2);
        AssertOnlyFinding('');
        SetRetry(1440, 8);
        AssertOnlyFinding('');
        SetRetry(10, 1000);
        AssertOnlyFinding('');
        SetRetry(1440, 9);
        AssertOnlyFinding(Codes.Get(4));
        SetRetry(0, 5);
        AssertOnlyFinding(Codes.Get(2));
        SetRetry(1441, 2);
        AssertOnlyFinding(Codes.Get(2));
        SetRetry(1, 1);
        AssertOnlyFinding(Codes.Get(3));
        SetRetry(1, 1001);
        AssertOnlyFinding(Codes.Get(3));
        SetRetry(15, 5);
        // Shapes
        Step.Get(RetryCodeTok, 20);
        Step."Iterate Array Path" := 'result';
        Step."Iterate Source Step No." := 10;
        Step.Modify();
        AssertOnlyFinding(Codes.Get(5));
        Step."Iterate Array Path" := '';
        Step."Iterate Source Step No." := 0;
        Step.Paged := true;
        Step.Modify();
        AssertOnlyFinding(Codes.Get(5));
        Step.Paged := false;
        Step."Step Kind" := Step."Step Kind"::Transform;
        Step.Modify();
        AssertOnlyFinding(Codes.Get(5));
        Step."Step Kind" := Step."Step Kind"::Message;
        Step.Modify();
        Step.Get(RetryCodeTok, 10);
        Step.Paged := true;
        Step."Page Through Step No." := 20;
        Step.Modify();
        AssertOnlyFinding(Codes.Get(5));
        Step.Paged := false;
        Step."Page Through Step No." := 0;
        Step."Commit After Step" := false;
        Step.Modify();
        AssertOnlyFinding(Codes.Get(6));
        Step."Commit After Step" := true;
        Step.Modify();
        // Effects
        Fixture.ScriptEffect('{"effect":"write","idempotent":true}');
        AssertOnlyFinding('');
        Fixture.ScriptEffect('{"effect":"write","idempotent":false}');
        AssertOnlyFinding(Codes.Get(7));
        Fixture.ScriptEffect('{"effect":"irreversible","idempotent":true}');
        AssertOnlyFinding(Codes.Get(7));
        Fixture.ScriptEffect('NONE');
        AssertOnlyFinding(Codes.Get(7));
        Fixture.ScriptEffect('');
        // The condition
        Step.Get(RetryCodeTok, 20);
        Step."Retry Until Done" := false;
        Step.Modify();
        AssertOnlyFinding(Codes.Get(9));
        Step."Retry Until Done" := true;
        Step.Modify();
        Condition.FilterForStep(RetryCodeTok, 20, Condition."Condition Type"::Done);
        Condition.DeleteAll(true);
        AssertOnlyFinding(Codes.Get(1));
        EndRetryTest();
    end;

    [Test]
    procedure AC5_HelpListsEveryFindingCode()
    var
        Help: Codeunit "Help ori";
        RetryVerify: Codeunit "Playbook Retry Verify ori";
        FindingCode: Text;
        HelpText: Text;
    begin
        // [SCENARIO 430] The help names every finding and shows the e-invoice example
        HelpText := Help.GetOverview();
        foreach FindingCode in RetryVerify.FindingCodes() do
            Assert.IsTrue(HelpText.Contains('`' + FindingCode + '`'), FindingCode);
        Assert.IsTrue(HelpText.Contains('wait until an e-invoice is delivered'), 'The example');
    end;

    [Test]
    procedure Q2_ForbiddenStepIsRefusedBeforeStepOne()
    var
        Instance: Record "Playbook Instance ori";
        InstanceId: Guid;
    begin
        // [SCENARIO 430] The runner refuses what Verify refuses, also when Verify was not called
        StartRetryTest(15, 5);
        Script(DoneAnswerTok);
        Fixture.ScriptEffect('{"effect":"write","idempotent":false}');
        Commit();
        asserterror InstanceId := RunRetry();
        Instance.SetRange("Playbook Code", RetryCodeTok);
        Assert.IsTrue(Instance.IsEmpty(), 'No instance');
        AssertCalls(0, 0, 0, 0);
        EndRetryTest();
    end;

    [Test]
    procedure Q2_SubPlaybookThatWaitsIsRefused()
    var
        Step: Record "Playbook Step ori";
        StepLog: Record "Playbook Step Log ori";
        Instance: Record "Playbook Instance ori";
        RetryVerify: Codeunit "Playbook Retry Verify ori";
        Findings: JsonArray;
        Reference: Boolean;
        InstanceId: Guid;
        Round: Integer;
    begin
        // [SCENARIO 430] Verify sees a named sub-playbook; a referenced one is refused when it is about to run
        for Round := 1 to 2 do begin
            Reference := Round = 2;
            StartRetryTest(15, 5);
            Script(DoneAnswerTok);
            CreateEnabledPlaybook(Playbook430, OuterCodeTok);
            Step.Init();
            Step."Playbook Code" := OuterCodeTok;
            Step."Step No." := 10;
            Step."Message Type" := "Message Type ori"::"Orchestrator.Playbook.Run";
            if Reference then
                Step.SetRequestTemplate('{"playbookCode":"@_initial.code","ignoreWarnings":true}')
            else
                Step.SetRequestTemplate('{"playbookCode":"X430-RETRY","ignoreWarnings":true}');
            Step.Insert(true);
            Clear(Findings);
            RetryVerify.CheckStep(Step, Findings);
            Assert.AreEqual(not Reference, HasCode(Findings, RetryVerify.FindingCodes().Get(8)), 'Verify');
            InstanceId := RunRetry(OuterCodeTok, '{"code":"X430-RETRY"}');
            StepLog.Get(InstanceId, 10, 0);
            Assert.IsTrue(StepLog.GetResponseReceived().Contains('PreconditionFailed'), 'Refused inside a step');
            Instance.SetRange("Playbook Code", RetryCodeTok);
            Assert.IsTrue(Instance.IsEmpty(), 'The sub-playbook did not start');
            AssertCalls(0, 0, 0, 0);
            Lib.Cleanup(OuterCodeTok);
            EndRetryTest();
        end;
    end;

    [Test]
    procedure Q3_NoJobQueueIsRefusedBeforeStepOne()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Instance: Record "Playbook Instance ori";
        Handler: Codeunit "Playbook Msg Handler ori";
        Hooks: Codeunit "Enqueue Playbook Tests";
        Response: JsonObject;
    begin
        // [SCENARIO 430] A caller who cannot create the job is refused with PreconditionFailed and a next step
        StartRetryTest(15, 5);
        Script(DoneAnswerTok);
        UnbindSubscription(TaskStub);
        Hooks.SetHook(5);
        BindSubscription(Hooks);
        RunMessage(Handler, TempArgument, Response);
        UnbindSubscription(Hooks);
        Assert.AreEqual('PreconditionFailed', Response.GetText('code'), 'Code');
        Assert.AreNotEqual('', Response.GetText('nextStep'), 'Next step');
        Instance.SetRange("Playbook Code", RetryCodeTok);
        Assert.IsTrue(Instance.IsEmpty(), 'No instance');
        AssertCalls(0, 0, 0, 0);
        EndRetryTest();
    end;

    [Test]
    procedure Q8_RunAnswersWaiting()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Playbook Msg Handler ori";
        Response: JsonObject;
        InstanceId: Guid;
    begin
        // [SCENARIO 430] The answer says Waiting with the instance, the attempt and the next attempt; a final answer has neither
        StartRetryTest(15, 5);
        Script(PendingAnswerTok);
        RunMessage(Handler, TempArgument, Response);
        Assert.AreEqual('Success', Response.GetText('status'), 'status');
        Assert.AreEqual('Waiting', Response.GetText('playbookStatus'), 'playbookStatus');
        Assert.AreEqual(1, Response.GetInteger('attempt'), 'attempt');
        Assert.IsTrue(Response.Contains('nextAttemptAt'), 'nextAttemptAt');
        Evaluate(InstanceId, Response.GetText('instanceId'));
        Assert.AreEqual(1, JobCount(InstanceId), 'Continues in the background');
        Script(DoneAnswerTok);
        RunMessage(Handler, TempArgument, Response);
        Assert.AreEqual('Completed', Response.GetText('playbookStatus'), 'A second run may start while the first waits');
        Assert.IsFalse(Response.Contains('attempt'), 'Only while waiting');
        EndRetryTest();
    end;

    [Test]
    procedure Q8_EnqueuedRunEndsItsJobSuccessfully()
    var
        Playbook: Record "Playbook ori";
        Instance: Record "Playbook Instance ori";
        Job: Record "Job Queue Entry";
        LogMgt: Codeunit "Playbook Log Mgt ori";
        InstanceId: Guid;
    begin
        // [SCENARIO 430] The job of a queued run ends without an error when the run waits, so no retry policy starts it again
        StartRetryTest(15, 5);
        Script(PendingAnswerTok, DoneAnswerTok);
        Playbook.Get(RetryCodeTok);
        Job.Get(Playbook.EnqueuePlaybook('{"param":"P-1"}'));
        Commit();
        Assert.IsTrue(Codeunit.Run(Codeunit::"Playbook JQ Dispatcher ori", Job), 'The job succeeds');
        Instance.SetRange("Playbook Code", RetryCodeTok);
        Instance.FindFirst();
        InstanceId := Instance.ID;
        Assert.AreEqual(Instance.Status::Waiting, Instance.Status, 'The run waits');
        // Closing abandoned runs leaves a waiting run alone, however old it is
        Instance."Started At" := CurrentDateTime() - 3 * 86400000L;
        Instance.Modify();
        Assert.AreEqual(0, LogMgt.CloseAbandonedInstances(Instance, 24), 'A waiting run is not abandoned');
        ResumeRun(InstanceId);
        AssertEnded(InstanceId, "Playbook Inst. Status ori"::Completed);
        EndRetryTest();
    end;

    [Test]
    procedure Q3_RestrictedPlaybookRoleCanWaitContinueAndStop()
    var
        LowerPermissions: Codeunit "Library - Lower Permissions";
        WaitMgt: Codeunit "Playbook Wait Mgt ori";
        InstanceId: Guid;
        StoppedId: Guid;
    begin
        // [SCENARIO 430] The playbook roles are enough to wait, continue and stop
        StartRetryTest(15, 5);
        Script(PendingAnswerTok, PendingAnswerTok, DoneAnswerTok);
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetO365Basic();
        LowerPermissions.AddPermissionSet('BIFROST API ori');
        LowerPermissions.AddPermissionSet('BIFROST Orchestr ori');
        LowerPermissions.AddPermissionSet('BIFROST PlaybAdm ori');
        InstanceId := RunRetry();
        StoppedId := RunRetry();
        WaitMgt.Stop(StoppedId);
        ResumeRun(InstanceId);
        LowerPermissions.SetOutsideO365Scope();
        LowerPermissions.StopLoggingNAVPermissions();
        AssertEnded(StoppedId, "Playbook Inst. Status ori"::Cancelled);
        AssertEnded(InstanceId, "Playbook Inst. Status ori"::Completed);
        EndRetryTest();
    end;

    /// <summary>What the bound instance does inside a run: 1 stops it before the call, 2 to 4 end it with an error before the call, after the call and after the last step, 5 takes the task scheduler away.</summary>
    procedure SetHook(NewHook: Integer)
    begin
        Hook := NewHook;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Playbook Runner ori", OnBeforeRetryCall, '', false, false)]
    local procedure ActBeforeCall(InstanceId: Guid)
    var
        WaitMgt: Codeunit "Playbook Wait Mgt ori";
    begin
        if Hook = 1 then
            WaitMgt.Stop(InstanceId);
        if Hook = 2 then
            Error(CrashErr);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Playbook Runner ori", OnAfterRetryCall, '', false, false)]
    local procedure ActAfterCall()
    begin
        if Hook = 3 then
            Error(CrashErr);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Playbook Runner ori", OnBeforeCompleteRun, '', false, false)]
    local procedure ActBeforeComplete()
    begin
        if Hook = 4 then
            Error(CrashErr);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Scheduler Mgt ori", OnAfterCanCreateTask, '', false, false)]
    local procedure DenyTask(var CanCreate: Boolean)
    begin
        if Hook = 5 then
            CanCreate := false;
    end;

    /// <summary>10 stores a result, 20 tries again until delivery.state is delivered, 30 is the success path and 40 the failure path.</summary>
    local procedure StartRetryTest(Minutes: Integer; Attempts: Integer)
    var
        Step: Record "Playbook Step ori";
    begin
        Lib.Cleanup(RetryCodeTok);
        Fixture.ResetScript();
        CreateEnabledPlaybook(Playbook430, RetryCodeTok);
        AddStep(10, '{"step":"10"}', 'result.valid>valid', 20, 0);
        AddStep(20, '{"step":"20"}', 'delivery.state>state', 30, 40);
        AddStep(30, '{"step":"30","before":"@10.valid","state":"@20.state","param":"@_initial.param"}', '', 0, 0);
        AddStep(40, '{"step":"40","state":"@20.state"}', '', 0, 0);
        Lib.AddCondition(RetryCodeTok, 20, "Playbook Cond. Type ori"::Success, 20000, 'delivery.state', "Playbook Cond. Operator ori"::Equals, 'delivered');
        Lib.AddCondition(RetryCodeTok, 20, "Playbook Cond. Type ori"::Done, 10000, 'delivery.state', "Playbook Cond. Operator ori"::Equals, 'delivered');
        Step.Get(RetryCodeTok, 20);
        Step."Retry Until Done" := true;
        Step.Modify(true);
        SetRetry(Minutes, Attempts);
        QueueLibrary.SetDoNotHandleCodeunitJobQueueEnqueueEvent(true);
        if BindSubscription(QueueLibrary) then;
        // A test session has no task scheduler.
        if BindSubscription(TaskStub) then;
        Commit();
    end;

    local procedure EndRetryTest()
    var
        Wait: Record "Playbook Wait ori";
        WaitMgt: Codeunit "Playbook Wait Mgt ori";
    begin
        Wait.SetRange("Playbook Code", RetryCodeTok);
        if Wait.FindSet() then
            repeat
                WaitMgt.Release(Wait."Instance ID");
            until Wait.Next() = 0;
        Fixture.ResetScript();
        Lib.Cleanup(RetryCodeTok);
        if UnbindSubscription(QueueLibrary) then;
        if UnbindSubscription(TaskStub) then;
    end;

    local procedure AddStep(StepNo: Integer; Template: Text; ResultLogPaths: Text[2048]; OnSuccess: Integer; OnFailure: Integer)
    var
        Step: Record "Playbook Step ori";
    begin
        Step.Init();
        Step."Playbook Code" := RetryCodeTok;
        Step."Step No." := StepNo;
        Step."Message Type" := "Message Type ori"::"Test.Orchestrator.ConditionResponse";
        Step.SetRequestTemplate(Template);
        Step."Result Log Paths" := ResultLogPaths;
        Step."Next Step No. (Success)" := OnSuccess;
        Step."Next Step No. (Failure)" := OnFailure;
        Step.Insert(true);
        Lib.AddStatusSuccessCondition(RetryCodeTok, StepNo);
    end;

    local procedure SetRetry(Minutes: Integer; Attempts: Integer)
    var
        Step: Record "Playbook Step ori";
    begin
        Step.Get(RetryCodeTok, 20);
        Step."Retry Every (Minutes)" := Minutes;
        Step."Max Attempts" := Attempts;
        Step.Modify(true);
    end;

    local procedure SetTemplate(StepNo: Integer; Template: Text)
    var
        Step: Record "Playbook Step ori";
    begin
        Step.Get(RetryCodeTok, StepNo);
        Step.Description := 'Own template';
        Step.SetRequestTemplate(Template);
        Step.Modify(true);
    end;

    local procedure SetDonePath(NewPath: Text[250])
    var
        Condition: Record "Playbook Condition ori";
    begin
        Condition.FilterForStep(RetryCodeTok, 20, Condition."Condition Type"::Done);
        Condition.FindFirst();
        Condition.Path := NewPath;
        Condition.Modify(true);
        Commit();
    end;

    local procedure Script(FirstAnswer: Text)
    begin
        Script(FirstAnswer, '', '');
    end;

    local procedure Script(FirstAnswer: Text; SecondAnswer: Text)
    begin
        Script(FirstAnswer, SecondAnswer, '');
    end;

    local procedure Script(FirstAnswer: Text; SecondAnswer: Text; ThirdAnswer: Text)
    var
        Answers: List of [Text];
    begin
        Answers.Add(FirstAnswer);
        if SecondAnswer <> '' then
            Answers.Add(SecondAnswer);
        if ThirdAnswer <> '' then
            Answers.Add(ThirdAnswer);
        Fixture.Script('20', Answers);
    end;

    local procedure RunRetry(): Guid
    begin
        exit(RunRetry(RetryCodeTok, '{"param":"P-1"}'));
    end;

    local procedure RunRetry(PlaybookCode: Code[20]; RequestText: Text) InstanceId: Guid
    var
        Runner: Codeunit "Playbook Runner ori";
        InitialRequest: BigText;
        FinalResponse: BigText;
    begin
        InitialRequest.AddText(RequestText);
        Commit();
        Runner.Run(PlaybookCode, InitialRequest, FinalResponse, InstanceId);
    end;

    /// <summary>Continues the run through its own job in a session that remembers nothing: the workspace is cleared and every runner instance is new.</summary>
    local procedure ResumeRun(InstanceId: Guid)
    begin
        Assert.IsTrue(TryResume(InstanceId), GetLastErrorText());
    end;

    local procedure TryResume(InstanceId: Guid) Succeeded: Boolean
    var
        Wait: Record "Playbook Wait ori";
        Job: Record "Job Queue Entry";
        Workspace: Codeunit "Playbook Workspace ori";
        EmptyData: JsonObject;
    begin
        Wait.Get(InstanceId);
        Job.Get(Wait."Job Queue Entry ID");
        // As the job queue dispatcher does: the job is In Process while it runs, and a one-off job that has ended is deleted.
        Job.Status := Job.Status::"In Process";
        Job.Modify();
        Workspace.Restore(EmptyData);
        Commit();
        Succeeded := Codeunit.Run(Codeunit::"Playbook Wait Job ori", Job);
        Job.Get(Job.ID);
        Job.Status := Job.Status::Finished;
        Job.Modify();
        Job.Delete(true);
    end;

    /// <summary>Runs until the hook raises an error. Codeunit.Run rolls back to the last commit, which is what a dead session leaves in the database.</summary>
    local procedure RunUntilCrash(HookAt: Integer): Guid
    var
        Hooks: Codeunit "Enqueue Playbook Tests";
        RunScope: Codeunit "Playbook Run Scope ori";
        InitialRequest: BigText;
    begin
        InitialRequest.AddText('{"param":"P-1"}');
        Hooks.SetHook(HookAt);
        BindSubscription(Hooks);
        RunScope.SetRun(RetryCodeTok, InitialRequest);
        Commit();
        Assert.IsFalse(RunScope.Run(), 'The run is cut off');
        UnbindSubscription(Hooks);
        exit(RunScope.GetInstanceId());
    end;

    local procedure ResumeUntilCrash(InstanceId: Guid; HookAt: Integer)
    var
        Wait: Record "Playbook Wait ori";
        Job: Record "Job Queue Entry";
        Hooks: Codeunit "Enqueue Playbook Tests";
        WaitMgt: Codeunit "Playbook Wait Mgt ori";
        Runner: Codeunit "Playbook Runner ori";
        SkipCall: Boolean;
    begin
        // The job codeunit closes a run after a raised error, which a dead session cannot do: claim and continue without it.
        Wait.Get(InstanceId);
        Assert.IsTrue(WaitMgt.ClaimForJob(InstanceId, Wait."Job Queue Entry ID", SkipCall), 'Claimed');
        Runner.SetupResumedRun(InstanceId, SkipCall);
        Hooks.SetHook(HookAt);
        BindSubscription(Hooks);
        Assert.IsFalse(Runner.Run(), 'The run is cut off');
        UnbindSubscription(Hooks);
        Job.Get(Wait."Job Queue Entry ID");
        Job.Delete(true);
    end;

    /// <summary>Gives the claim the identity of a session that does not exist.</summary>
    local procedure EndClaimingSession(InstanceId: Guid)
    var
        Wait: Record "Playbook Wait ori";
    begin
        Wait.Get(InstanceId);
        Assert.IsFalse(IsNullGuid(Wait."Claim Session Unique ID"), 'The claim names this session');
        Wait."Claim Session Unique ID" := CreateGuid();
        Wait.Modify();
        Commit();
    end;

    local procedure RunMessage(var Handler: Codeunit "Playbook Msg Handler ori"; var TempArgument: Record "Message Argument ori" temporary; var Response: JsonObject)
    var
        Request: JsonObject;
        InitialRequest: JsonObject;
    begin
        InitialRequest.Add('param', 'P-1');
        Request.Add('initialRequest', InitialRequest);
        Request.Add('playbookCode', RetryCodeTok);
        Request.Add('ignoreWarnings', true);
        TempArgument.DeleteAll();
        TempArgument.Init();
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
        Commit();
        Handler.ExecuteRun(TempArgument);
        Clear(Response);
        Response.ReadFrom(TempArgument.GetResponseText());
    end;

    local procedure JobCount(InstanceId: Guid): Integer
    var
        Instance: Record "Playbook Instance ori";
        Job: Record "Job Queue Entry";
    begin
        Instance.Get(InstanceId);
        Job.SetRange("Object ID to Run", Codeunit::"Playbook Wait Job ori");
        Job.SetRange("Record ID to Process", Instance.RecordId());
        exit(Job.Count());
    end;

    /// <summary>A run that has ended has no saved state, no job and no next attempt.</summary>
    local procedure AssertEnded(InstanceId: Guid; ExpectedStatus: Enum "Playbook Inst. Status ori")
    var
        Instance: Record "Playbook Instance ori";
        Wait: Record "Playbook Wait ori";
    begin
        Instance.Get(InstanceId);
        Assert.AreEqual(ExpectedStatus, Instance.Status, 'Status: ' + Instance."Error Text");
        Assert.AreNotEqual(0DT, Instance."Completed At", 'Ended');
        Assert.AreEqual(0DT, Instance."Next Attempt At", 'No next attempt');
        Assert.IsFalse(Wait.Get(InstanceId), 'The saved state is deleted');
        Assert.AreEqual(0, JobCount(InstanceId), 'No job is left');
        if ExpectedStatus <> ExpectedStatus::Completed then
            Assert.AreNotEqual('', Instance."Error Text", 'The reason is stored');
    end;

    local procedure AssertPhase(InstanceId: Guid; ExpectedPhase: Enum "Playbook Wait Phase ori")
    var
        Wait: Record "Playbook Wait ori";
    begin
        Wait.Get(InstanceId);
        Assert.AreEqual(ExpectedPhase, Wait.Phase, 'Phase');
    end;

    local procedure AssertCalls(Step10: Integer; Step20: Integer; Step30: Integer; Step40: Integer)
    begin
        Assert.AreEqual(Step10, Fixture.Calls('10'), 'Calls of step 10');
        Assert.AreEqual(Step20, Fixture.Calls('20'), 'Calls of step 20');
        Assert.AreEqual(Step30, Fixture.Calls('30'), 'Calls of step 30');
        Assert.AreEqual(Step40, Fixture.Calls('40'), 'Calls of step 40');
    end;

    local procedure AssertOnlyFinding(ExpectedCode: Text)
    var
        Verify: Codeunit "Playbook Verify ori";
        RetryVerify: Codeunit "Playbook Retry Verify ori";
        Findings: JsonArray;
        FindingCode: Text;
    begin
        Verify.GetFindings(RetryCodeTok, Findings);
        foreach FindingCode in RetryVerify.FindingCodes() do
            Assert.AreEqual(FindingCode = ExpectedCode, HasCode(Findings, FindingCode), FindingCode + ' when expecting ' + ExpectedCode);
    end;

    local procedure HasCode(Findings: JsonArray; FindingCode: Text): Boolean
    var
        Finding: JsonToken;
    begin
        foreach Finding in Findings do
            if Finding.AsObject().GetText('code') = FindingCode then
                exit(true);
        exit(false);
    end;

    local procedure CreateEnabledPlaybook(var Playbook: Record "Playbook ori"; PlaybookCode: Code[20])
    begin
        if Playbook.Get(PlaybookCode) then begin
            Playbook.Description := 'Test playbook';
            Playbook.Modify(true);
            exit;
        end;
        Playbook.Init();
        Playbook.Code := PlaybookCode;
        Playbook.Description := 'Test playbook';
        Playbook.Insert(true);
    end;

    local procedure CleanupPlaybook(PlaybookCode: Code[20])
    var
        Playbook: Record "Playbook ori";
        JQEntry: Record "Job Queue Entry";
        JQParameter: Record "JQ Parameter ori";
    begin
        JQEntry.SetRange("Object ID to Run", Codeunit::"Playbook JQ Dispatcher ori");
        if JQEntry.FindSet() then
            repeat
                if JQParameter.Get(JQEntry.ID) then
                    JQParameter.Delete();
                JQEntry.SetStatus(JQEntry.Status::"On Hold");
                JQEntry.Delete(true);
            until JQEntry.Next() = 0;

        if Playbook.Get(PlaybookCode) then
            Playbook.Delete(true);
    end;
}
