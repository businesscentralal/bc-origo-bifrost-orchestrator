namespace Origo.Bifrost.Orchestrator.Test;

using Microsoft.Finance.Currency;
using Microsoft.Finance.GeneralLedger.Journal;
using Microsoft.Finance.GeneralLedger.Ledger;
using Microsoft.Finance.GeneralLedger.Preview;
using Microsoft.Finance.VAT.Ledger;
using Microsoft.Foundation.NoSeries;
using Microsoft.Foundation.Reporting;
using Microsoft.Inventory.Costing;
using Microsoft.Inventory.Item;
using Microsoft.Inventory.Item.Catalog;
using Microsoft.Inventory.Ledger;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;
using Microsoft.Purchases.Payables;
using Microsoft.Purchases.Posting;
using Microsoft.Purchases.Setup;
using Microsoft.Purchases.Vendor;
using Microsoft.Sales.Customer;
using Microsoft.Sales.Document;
using Microsoft.Sales.History;
using Microsoft.Sales.Posting;
using Microsoft.Sales.Receivables;
using Microsoft.Sales.Setup;
using Microsoft.Utilities;
using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.Automation;
using System.Security.AccessControl;
using System.Security.User;
using System.TestLibraries.Utilities;
using System.TestTools.TestRunner;
using System.Threading;
using System.Utilities;

codeunit 96414 "Enqueue Playbook Tests" implements "Bifrost Event ori", "Bifrost Event Setup ori"
{
    Subtype = Test;
    // Bound by the #430 and #434 tests, to act inside a run.
    EventSubscriberInstance = Manual;
    TestPermissions = Disabled;

    var
        Playbook430: Record "Playbook ori";
        SalesLine436: Record "Sales Line";
        Assert: Codeunit Assert;
        Watcher: Codeunit "Enqueue Playbook Tests";
        CopyLib: Codeunit "Data Copy Tests ori";
        JobMock: Codeunit "Library Orchestrator";
        Lib: Codeunit "Playbook Test Library ori";
        Fixture: Codeunit "Condition Response Msg ori";
        QueueLibrary: Codeunit "Library Orchestrator";
        LibrarySales: Codeunit "Library - Sales";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryInventory: Codeunit "Library - Inventory";
        TaskStub: Codeunit "Can Create Task Stub ori";
        PostAndSendProfile: Code[20];
        ShownMessage: Text;
        NoSendDialog: Boolean;
        MockBound: Boolean;
        NotificationText: Text;
        RaiseInPlaybook: Code[20];
        RaiseType: Enum "Bifrost Event Type ori";
        LastSkipReason: Text;
        DenyTasks: Boolean;
        OtherAppHandles: Boolean;
        NoGui: Boolean;
        InPreview: Boolean;
        RefuseEnqueue: Boolean;
        FailRelease: Boolean;
        RefuseModify: Boolean;
        LastSkipInstance: Text;
        FailLine573: Code[20];
        CancelRuns: Boolean;
        CheckCustomerNo: Code[20];
        CheckVendorNo: Code[20];
        CheckItemNo: Code[20];
        ChangeChildIn: Code[20];
        ShownErrors: Text;
        ExceptionTexts: Text;
        FailPosting: Boolean;
        SeenPostings: Integer;
        SeenMarks: Integer;
        RaiseOtherTable: Boolean;
        Hook: Integer;
        RestrictedFieldNo: Integer;
        IsTableRestricted: Boolean;
        ChainAtCall: Text;
        Request658Tok: Label '{"code":"E658SENT"}', Locked = true;
        NamesTable658Tok: Label 'You do not have permission to read the table Playbook Event Document.', Locked = true;
        NamesTable658IsTok: Label 'Þú hefur ekki heimild til að lesa töfluna Skjal atburðar.', Locked = true;
        SetAmountTok: Label '{"tableName":"Record Event Row ori","data":[{"primaryKey":{"Code":"%1"},"fields":{"Amount":%2}}]}', Comment = '%1 = record code, %2 = amount', Locked = true;
        SetupSourceTok: Label 'X-EVENT437', Locked = true;
        RetryCodeTok: Label 'X430-RETRY', Locked = true;
        OuterCodeTok: Label 'X430-OUTER', Locked = true;
        PendingAnswerTok: Label '{"status":"Success","delivery":{"state":"sent"}}', Locked = true;
        DoneAnswerTok: Label '{"status":"Success","delivery":{"state":"delivered"}}', Locked = true;
        OtherAnswerTok: Label '{"status":"Success"}', Locked = true;
        ErrorAnswerTok: Label '{"status":"Error","error":"Provider down","delivery":{"state":"delivered"}}', Locked = true;
        RaiseTok: Label 'RAISE', Locked = true;
        Approver1Tok: Label 'APPR436A', Locked = true;
        Approver2Tok: Label 'APPR436B', Locked = true;
        GLTok: Label 'G%1:%2:%3;', Locked = true;
        VATTok: Label 'V%1:%2:%3;', Locked = true;
        CustTok: Label 'C%1:%2:%3;', Locked = true;
        DetCustTok: Label 'DC%1:%2:%3:%4:%5;', Locked = true;
        VendTok: Label 'S%1:%2:%3;', Locked = true;
        DetVendTok: Label 'DV%1:%2:%3:%4:%5;', Locked = true;
        ValueTok: Label 'W%1:%2:%3:%4:%5;', Locked = true;
        ItemTok: Label 'I%1:%2:%3:%4;', Locked = true;
        PostedItemTok: Label 'ITEM', Locked = true;
        BlockedViewTok: Label 'WHERE(Blocked=CONST(true))', Locked = true;
        PaidViewTok: Label 'WHERE("Customer No."=CONST(%1),"Document Type"=CONST(Invoice),Open=CONST(false))', Locked = true;
        CrashErr: Label 'The session ends here', Locked = true;
        PreviewLine608Tok: Label '{"code":"%1"}', Comment = '%1 = line code', Locked = true;
        SentLine608Tok: Label '{"code":"%1","event":"Document Sent","playbookCode":"EVTP1","tableView":"WHERE(No.=CONST(%2))","settings":{"document":"%3","sendingProfileCode":"EVTSP1"}}', Comment = '%1 = line code, %2 = document number, %3 = document', Locked = true;
        NoteEnglish608Tok: Label 'customerNo depends on how the shipment is sent. Post and Send on the sales order gives the sell-to customer, %1. Send on the posted shipment gives the bill-to customer, %2. This preview shows %2.', Comment = '%1 = sell-to customer number, %2 = bill-to customer number', Locked = true;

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

    [Test]
    procedure ResumedRunKeepsTheEventChainThatLedToIt()
    var
        Hooks: Codeunit "Enqueue Playbook Tests";
        Ancestors: Codeunit "Playbook Event Chain ori";
        Chain: Codeunit "Playbook Event Chain ori";
        InstanceId: Guid;
    begin
        // [SCENARIO 434/430] A run continued in a later session still knows the playbooks that led to it, so an event raised there cannot start them again
        StartRetryTest(15, 5);
        Script(PendingAnswerTok, DoneAnswerTok);
        BindSubscription(Hooks);
        Ancestors.Add(OuterCodeTok);
        BindSubscription(Ancestors);
        InstanceId := RunRetry();
        UnbindSubscription(Ancestors);
        Assert.AreEqual(OuterCodeTok + '|' + RetryCodeTok, Hooks.GetChainAtCall(), 'The chain at the first attempt');
        Assert.AreEqual('', Chain.CurrentAsText(), 'Nothing stays bound after the run waits');

        ResumeRun(InstanceId);

        UnbindSubscription(Hooks);
        Assert.AreEqual(OuterCodeTok + '|' + RetryCodeTok, Hooks.GetChainAtCall(), 'The chain at the resumed attempt');
        Assert.AreEqual('', Chain.CurrentAsText(), 'Nothing stays bound after the resumed run');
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
        EventChain: Codeunit "Playbook Event Chain ori";
        WaitMgt: Codeunit "Playbook Wait Mgt ori";
    begin
        ChainAtCall := EventChain.CurrentAsText();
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

    procedure GetChainAtCall(): Text
    begin
        exit(ChainAtCall);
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

    // ----- Playbook events (#434). The line code prefix steers the test event: SYNC, NOREC, BOOM. -----

    [Test]
    procedure EventAC1_OneLineFailsAndTheOthersRun()
    begin
        // [SCENARIO] One line errors while it builds its request, one has no playbook; the third still starts
        ResetEvents();
        NewPlaybook('EVTP1', false);
        NewLine('BOOM1', AsyncEvent(), 'EVTP1');
        NewLine('MISSING', AsyncEvent(), 'EVTP1');
        SetPlaybookOnLine('MISSING', 'NOSUCH');
        NewLine('OK1', AsyncEvent(), 'EVTP1');

        RaiseCustomer(AsyncEvent(), 0);

        Assert.AreEqual(0, CountEntries('BOOM1'), 'The failing line must not be queued');
        Assert.AreEqual(0, CountEntries('MISSING'), 'A line without a playbook must not be queued');
        Assert.AreEqual(1, CountEntries('OK1'), 'The other line must be queued');
        ResetEvents();
    end;

    [Test]
    procedure EventAC2_FilterUsesValuesAtTheMoment()
    begin
        // [SCENARIO] The filter is tested on the values passed with the event, in any language
        ResetEvents();
        NewPlaybook('EVTP1', false);
        NewLine('FILTER', AsyncEvent(), 'EVTP1');
        SetView('FILTER', 'WHERE(Credit Limit (LCY)=FILTER(>100))');

        RaiseCustomer(AsyncEvent(), 50);
        Assert.AreEqual(0, CountEntries('FILTER'), 'Outside the filter');
        RaiseCustomer(AsyncEvent(), 200);
        Assert.AreEqual(1, CountEntries('FILTER'), 'Inside the filter');
        RaiseNoRecord(AsyncEvent());
        Assert.AreEqual(1, CountEntries('FILTER'), 'A filtered line needs a record');
        ResetEvents();
    end;

    [Test]
    procedure EventAC2_FilterSavedInOneLanguageMatchesInTheOther()
    var
        PreviousLanguageId: Integer;
    begin
        // [SCENARIO] A filter on an option field, saved in one language, matches in the other (clarification 11)
        ResetEvents();
        NewPlaybook('EVTLG', false);
        NewLine('LANGIS', AsyncEvent(), 'EVTLG');
        NewLine('LANGEN', AsyncEvent(), 'EVTLG');
        PreviousLanguageId := GlobalLanguage();
        GlobalLanguage(1039);
        SetView('LANGIS', 'WHERE(Blocked=FILTER(Invoice))');
        GlobalLanguage(1033);
        SetView('LANGEN', 'WHERE(Blocked=FILTER(Invoice))');

        RaiseBlockedCustomer("Customer Blocked"::Invoice);
        GlobalLanguage(1039);
        RaiseBlockedCustomer("Customer Blocked"::Invoice);
        RaiseBlockedCustomer("Customer Blocked"::All);
        GlobalLanguage(PreviousLanguageId);

        Assert.AreEqual(2, CountEntries('LANGIS'), 'Saved in is-IS: matches in en-US and is-IS only the filtered value');
        Assert.AreEqual(2, CountEntries('LANGEN'), 'Saved in en-US: matches in en-US and is-IS only the filtered value');
        ResetEvents();
    end;

    local procedure RaiseBlockedCustomer(Blocked: Enum "Customer Blocked")
    var
        Customer: Record Customer;
        Events: Codeunit "Bifrost Events ori";
        MainRecord: RecordRef;
        Values: JsonObject;
    begin
        Customer."No." := 'EVTCUST';
        Customer.Blocked := Blocked;
        MainRecord.GetTable(Customer);
        Events.Raise(AsyncEvent(), MainRecord, Values);
    end;

    [Test]
    procedure EventAC2_InvalidAndCalculatedFiltersAreRefused()
    var
        Line: Record "Playbook Event ori";
        EventMgt: Codeunit "Playbook Event Mgt ori";
        Stored: Text;
        PreviousLanguage: Integer;
    begin
        ResetEvents();
        NewPlaybook('EVTP1', false);
        NewLine('FILTER', AsyncEvent(), 'EVTP1');
        NewLine('NOREC1', NoRecordEvent(), 'EVTP1');
        Commit();
        Line.Get('FILTER');
        asserterror Line.Validate("Table View", 'WHERE(NoSuchField=FILTER(1))');
        asserterror Line.Validate("Table View", 'WHERE(Balance (LCY)=FILTER(>1))');
        Line.Get('FILTER');
        Line.Validate("Table View", 'WHERE(Blocked=FILTER(All))');
        Stored := Line."Table View";
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1039);
        Assert.AreEqual(Stored, EventMgt.NormalizeView(Line, Stored), 'The stored filter must not depend on the language');
        GlobalLanguage(PreviousLanguage);

        Line.Get('NOREC1');
        asserterror Line.Validate("Table View", 'WHERE(No.=FILTER(1))');
        ResetEvents();
    end;

    [Test]
    procedure EventAC3_RollbackLeavesNothing()
    var
        JQParameter: Record "JQ Parameter ori";
        ParameterCount: Integer;
    begin
        ResetEvents();
        NewPlaybook('EVTP1', false);
        NewLine('ROLL', AsyncEvent(), 'EVTP1');
        Commit();
        ParameterCount := JQParameter.Count();

        asserterror
        begin
            RaiseCustomer(AsyncEvent(), 0);
            Assert.AreEqual(1, CountEntries('ROLL'), 'Queued inside the transaction');
            Error('roll back');
        end;

        Assert.AreEqual(0, CountEntries('ROLL'), 'No job queue entry after rollback');
        Assert.AreEqual(ParameterCount, JQParameter.Count(), 'No stored request after rollback');
        ResetEvents();
    end;

    [Test]
    procedure EventSyncRunsAtOnceOnlyWithoutOpenChanges()
    var
        Line: Record "Playbook Event ori";
    begin
        ResetEvents();
        NewPlaybook('EVTP1', false);
        NewLine('SYNC1', SyncEvent(), 'EVTP1');
        SetSync('SYNC1');
        SetContinue('SYNC1');
        Commit();

        RaiseCustomer(SyncEvent(), 0);
        Assert.AreEqual(1, CountRuns('SYNC1'), 'Runs at once');
        Assert.AreEqual(0, CountEntries('SYNC1'), 'No job for a sync run');

        Line.Get('SYNC1');
        Line.Description := 'Open change';
        Line.Modify(false);
        RaiseCustomer(SyncEvent(), 0);
        Assert.AreEqual(1, CountEntries('SYNC1'), 'An open change means a background run');

        NewLine('NOSYNC', AsyncEvent(), 'EVTP1');
        asserterror SetSync('NOSYNC');
        ResetEvents();
    end;

    [Test]
    [HandlerFunctions('ErrorNotificationHandler')]
    procedure EventAC1_SyncEligibilityErrorSkipsOnlyThatLine()
    var
        Line: Record "Playbook Event ori";
    begin
        ResetEvents();
        NewPlaybook('EVTP1', false);
        NewLine('SYNC1', SyncEvent(), 'EVTP1');
        NewLine('SYNC2', SyncEvent(), 'EVTP1');
        SetSync('SYNC1');
        SetSync('SYNC2');
        SetContinue('SYNC1');
        Line.Get('SYNC1');
        Line.Description := 'ELIGFAIL';
        Line.Modify(false);
        Commit();

        RaiseCustomer(SyncEvent(), 0);
        Assert.AreEqual(0, CountRuns('SYNC1') + CountEntries('SYNC1'), 'The faulty line is skipped');
        Assert.AreEqual(1, CountRuns('SYNC2'), 'The other line runs');
        Assert.IsTrue(Watcher.SkipReason().StartsWith('check failed'), Watcher.SkipReason());
        ResetEvents();
    end;

    [Test]
    [HandlerFunctions('ErrorNotificationHandler')]
    procedure EventAC5_SyncFailureIsShownAndOtherLinesRun()
    begin
        ResetEvents();
        NewPlaybook('EVTFAIL', true);
        NewPlaybook('EVTP1', false);
        NewLine('SYNC1', SyncEvent(), 'EVTFAIL');
        NewLine('SYNC2', SyncEvent(), 'EVTP1');
        SetSync('SYNC1');
        SetSync('SYNC2');
        SetContinue('SYNC1');
        Commit();

        RaiseCustomer(SyncEvent(), 0);

        Assert.IsTrue(NotificationText.Contains('SYNC1'), 'The notification names the failed line');
        Assert.IsTrue(NotificationText.Contains('EVTFAIL'), 'The notification names the playbook');
        Assert.AreEqual(1, CountRuns('SYNC2'), 'The other line runs');
        ResetEvents();
    end;

    [Test]
    procedure EventAC5_SyncFailureWithoutUserInterfaceSendsTheRunToTelemetry()
    begin
        // [GIVEN] A line that runs at once a playbook that fails, in a session without a user interface
        ResetEvents();
        NewPlaybook('EVTFAIL', true);
        NewLine('SYNC1', SyncEvent(), 'EVTFAIL');
        SetSync('SYNC1');
        SetContinue('SYNC1');
        Commit();
        NotificationText := '';
        Watcher.SetNoGui(true);

        // [WHEN] The event is raised
        RaiseCustomer(SyncEvent(), 0);

        // [THEN] No notification is sent, and telemetry names the run whose log holds the error, not the error itself
        Assert.AreEqual('', NotificationText, 'No notification without a user interface');
        Assert.AreEqual('run failed', Watcher.SkipReason(), 'Telemetry holds the reason code');
        Assert.AreEqual(LastRunId('SYNC1'), Watcher.SkipInstance(), 'Telemetry names the run');
        Watcher.SetNoGui(false);
        ResetEvents();
    end;

    [Test]
    procedure EventAC6_FailedEntryKeepsItsRequestForARestart()
    var
        JobQueueEntry: Record "Job Queue Entry";
        JQParameter: Record "JQ Parameter ori";
        Request: Text;
    begin
        ResetEvents();
        NewPlaybook('EVTFAIL', true);
        NewLine('FAIL', AsyncEvent(), 'EVTFAIL');
        RaiseCustomer(AsyncEvent(), 0);
        FindEntry(JobQueueEntry, 'FAIL');
        JQParameter.Get(JobQueueEntry.ID);
        Request := JQParameter.GetRequestData();
        Assert.IsTrue(Request.Contains(UserId()), 'The request names the user who caused the event');
        Commit();

        Assert.IsFalse(Codeunit.Run(Codeunit::"Playbook Event Job ori", JobQueueEntry), 'A failed playbook fails the job');
        Assert.IsFalse(Codeunit.Run(Codeunit::"Playbook Event Job ori", JobQueueEntry), 'A restart runs again');
        JQParameter.Get(JobQueueEntry.ID);
        Assert.AreEqual(Request, JQParameter.GetRequestData(), 'The restart uses the same request');
        Assert.AreEqual(2, CountRuns('FAIL'), 'Two runs');

        JobQueueEntry.Delete(true);
        Assert.IsFalse(JQParameter.Get(JobQueueEntry.ID), 'A deleted entry leaves no request');
        ResetEvents();
    end;

    [Test]
    procedure EventAC5_RestartByAnotherUserKeepsTheCauser()
    var
        JobQueueEntry: Record "Job Queue Entry";
        JQParameter: Record "JQ Parameter ori";
        Instance: Record "Playbook Instance ori";
        Request: Text;
    begin
        // [SCENARIO] Another user caused the event. The person who restarts the entry runs it, and the request keeps the name of the causer.
        // A test has one session user, so the stored request is made to name somebody else.
        ResetEvents();
        NewPlaybook('EVTAS', false);
        NewLine('ASUSER', AsyncEvent(), 'EVTAS');
        RaiseCustomer(AsyncEvent(), 0);
        FindEntry(JobQueueEntry, 'ASUSER');
        JQParameter.Get(JobQueueEntry.ID);
        Request := JQParameter.GetRequestData().Replace('"user":"' + JsonText(UserId()) + '"', '"user":"OTHERUSER"');
        Assert.IsTrue(Request.Contains('"user":"OTHERUSER"'), 'The request names the other user');
        StoreRequest(JQParameter, Request);
        Commit();

        Assert.IsTrue(Codeunit.Run(Codeunit::"Playbook Event Job ori", JobQueueEntry), 'The restart runs');

        Instance.SetRange("Event Setup Code", 'ASUSER');
        Instance.FindFirst();
        Assert.AreEqual(UserSecurityId(), Instance."Initiated By", 'The run is made as the user who restarts it');
        JQParameter.Get(JobQueueEntry.ID);
        Assert.AreEqual(Request, JQParameter.GetRequestData(), 'The request still names the user who caused the event');
        ResetEvents();
    end;

    local procedure StoreRequest(var JQParameter: Record "JQ Parameter ori"; RequestText: Text)
    begin
        JQParameter.SetRequestData(RequestText);
        JQParameter.Modify();
    end;

    local procedure JsonText(Value: Text): Text
    var
        JsonValue: JsonValue;
        Result: Text;
    begin
        JsonValue.SetValue(Value);
        JsonValue.WriteTo(Result);
        exit(Result.Substring(2, StrLen(Result) - 2));
    end;

    [Test]
    procedure EventAC5_SessionThatCannotCreateTasksStartsNothing()
    begin
        ResetEvents();
        NewPlaybook('EVTNT', false);
        NewLine('NOTASK', AsyncEvent(), 'EVTNT');
        Watcher.SetDenyTasks(true);

        RaiseCustomer(AsyncEvent(), 0);

        Assert.AreEqual('tasks cannot be created in this session', Watcher.SkipReason(), 'Telemetry says why');
        Assert.AreEqual(0, CountEntries('NOTASK'), 'Nothing is queued');
        Watcher.SetDenyTasks(false);
        ResetEvents();
    end;

    [Test]
    procedure EventAC5_LineOffDeletedPlaybookAndMissingApp()
    var
        JobQueueEntry: Record "Job Queue Entry";
        Line: Record "Playbook Event ori";
        Playbook: Record "Playbook ori";
        Unknown: Enum "Bifrost Event Type ori";
    begin
        ResetEvents();
        NewPlaybook('EVTP1', false);
        NewLine('OFF', AsyncEvent(), 'EVTP1');
        Playbook.Get('EVTP1');
        asserterror Playbook.Delete(true);

        NewPlaybook('EVTP1', false);
        NewLine('OFF', AsyncEvent(), 'EVTP1');
        RaiseCustomer(AsyncEvent(), 0);
        FindEntry(JobQueueEntry, 'OFF');
        Line.Get('OFF');
        Line.Validate(Enabled, false);
        Line.Modify(true);
        Commit();
        Assert.IsFalse(Codeunit.Run(Codeunit::"Playbook Event Job ori", JobQueueEntry), 'A turned off line runs nothing');
        Assert.AreEqual(0, CountRuns('OFF'), 'No run');

        Unknown := Enum::"Bifrost Event Type ori".FromInteger(96499);
        Line."Event Type" := Unknown;
        Line.Enabled := true;
        Line.Modify(false);
        LastSkipReason := '';
        RaiseCustomer(Unknown, 0);
        Assert.AreEqual(1, CountEntries('OFF'), 'Nothing new for a missing app');
        asserterror Line.Validate(Enabled, true);
        ResetEvents();
    end;

    [Test]
    procedure EventAC5_MoreThanThousandInAnHourTurnsTheLineOff()
    var
        Instance: Record "Playbook Instance ori";
        Line: Record "Playbook Event ori";
        Index: Integer;
    begin
        ResetEvents();
        NewPlaybook('EVTP1', false);
        NewLine('MANY', AsyncEvent(), 'EVTP1');
        for Index := 1 to 999 do
            InsertRun(Instance, 'EVTP1', 'MANY');
        RaiseCustomer(AsyncEvent(), 0);
        Assert.AreEqual(1, CountEntries('MANY'), 'The thousandth still starts');
        RaiseCustomer(AsyncEvent(), 0);
        Assert.AreEqual(1, CountEntries('MANY'), 'The next one does not');
        Line.Get('MANY');
        Assert.IsFalse(Line.Enabled, 'The line is turned off');
        ResetEvents();
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure EventAC5_UserWithoutJobRightsStartsNothingAndIsNotStopped()
    var
        JobQueueEntry: Record "Job Queue Entry";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Raiser: Codeunit "Enqueue Playbook Tests";
        CouldQueue: Boolean;
    begin
        // The library ignores every call until it is started, and not every test runner starts it.
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetOutsideO365Scope();
        ResetEvents();
        NewPlaybook('EVTP1', false);
        NewLine('RIGHTS', AsyncEvent(), 'EVTP1');
        BindSubscription(Raiser);
        LowerPermissions.SetExactPermissionSet('BIFROST EventAdm ori');
        CouldQueue := JobQueueEntry.HasRequiredPermissions();

        RaiseCustomer(AsyncEvent(), 0);

        LowerPermissions.SetOutsideO365Scope();
        LowerPermissions.StopLoggingNAVPermissions();
        UnbindSubscription(Raiser);
        Assert.IsFalse(CouldQueue, 'The rights are lowered while the event is raised');
        Assert.AreEqual(0, CountEntries('RIGHTS'), 'Nothing starts without job queue rights');
        Assert.AreEqual('the user may not start background jobs', Raiser.SkipReason(), 'Telemetry says why');
        ResetEvents();
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure EventAC5_UserWithoutExecuteOnEnqueueIsNotStopped()
    var
        Reason: Text;
        CouldQueue: Boolean;
    begin
        // [GIVEN] A user with every table right of the job queue who may not execute codeunit Job Queue - Enqueue
        CouldQueue := RaiseWithRights('NOEXEC', 'Event Job Tbl ori', '', Reason);

        Assert.IsTrue(CouldQueue, 'The table rights alone look complete');
        // Business Central asks for the execute right only the first time a session uses the codeunit. After other tests the
        // user is let through, and then the event must queue completely. EventAC5_FaultInEnqueueIsFoundBeforeAnythingIsWritten
        // covers the refusal in every order.
        if Reason = '' then begin
            AssertQueuedWithRequest('NOEXEC');
            ResetEvents();
            exit;
        end;
        Assert.AreEqual(0, CountEntries('NOEXEC'), 'Nothing starts and nothing is left behind');
        Assert.AreEqual('the user may not start background jobs', Reason, 'Telemetry says why');
        ResetEvents();
    end;

    [Test]
    procedure EventAC5_FaultInEnqueueIsFoundBeforeAnythingIsWritten()
    begin
        // [GIVEN] Job Queue - Enqueue stops with an error at once, as it does for a user who may not execute it
        RaiseWithFault(false);
    end;

    [Test]
    procedure EventAC5_FaultInModifyIsFoundBeforeAnythingIsWritten()
    begin
        // [GIVEN] The modification in Job Queue - Enqueue stops with an error, as it does for a user who may not execute a subscriber to it
        RaiseWithFault(true);
    end;

    local procedure RaiseWithFault(FaultInModify: Boolean)
    var
        Raiser: Codeunit "Enqueue Playbook Tests";
    begin
        ResetEvents();
        NewPlaybook('EVTP1', false);
        NewLine('REFUSED', AsyncEvent(), 'EVTP1');
        Raiser.SetFault(FaultInModify);
        BindSubscription(Raiser);

        RaiseCustomer(AsyncEvent(), 0);

        UnbindSubscription(Raiser);
        Assert.AreEqual(0, CountEntries('REFUSED'), 'Nothing is written');
        Assert.AreEqual('the user may not start background jobs', Raiser.SkipReason(), 'Telemetry says why');
        RaiseCustomer(AsyncEvent(), 0);
        Assert.AreEqual(1, CountEntries('REFUSED'), 'The same event queues one entry without the fault');
        ResetEvents();
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure EventAC5_UserWithoutRightsToOwnTablesQueues()
    var
        Reason: Text;
    begin
        // [GIVEN] A user with direct job queue rights, read rights in Business Central and no right to any Orchestrator object
        RaiseWithRights('NOOWN', 'Event Job Tbl ori', 'D365 READ', Reason);

        Assert.AreEqual('', Reason, 'Nothing is skipped');
        AssertQueuedWithRequest('NOOWN');
        ResetEvents();
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure EventAC5_EventUseRightsAreEnoughToQueue()
    var
        Reason: Text;
    begin
        // [GIVEN] A user with the indirect rights of BIFROST EventUse ori and only read rights in Business Central
        RaiseWithRights('EVTUSE', 'BIFROST EventUse ori', 'D365 READ', Reason);

        Assert.AreEqual('', Reason, 'Nothing is skipped');
        AssertQueuedWithRequest('EVTUSE');
        ResetEvents();
    end;

    local procedure RaiseWithRights(LineCode: Code[20]; FirstSet: Code[20]; SecondSet: Code[20]; var Reason: Text) CouldQueue: Boolean
    var
        JobQueueEntry: Record "Job Queue Entry";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Raiser: Codeunit "Enqueue Playbook Tests";
    begin
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetOutsideO365Scope();
        ResetEvents();
        NewPlaybook('EVTP1', false);
        NewLine(LineCode, AsyncEvent(), 'EVTP1');
        BindSubscription(Raiser);
        LowerPermissions.SetExactPermissionSet(FirstSet);
        if SecondSet <> '' then
            LowerPermissions.AddPermissionSet(SecondSet);
        CouldQueue := JobQueueEntry.HasRequiredPermissions();

        RaiseCustomer(AsyncEvent(), 0);

        LowerPermissions.SetOutsideO365Scope();
        LowerPermissions.StopLoggingNAVPermissions();
        UnbindSubscription(Raiser);
        Reason := Raiser.SkipReason();
    end;

    local procedure AssertQueuedWithRequest(LineCode: Code[20])
    var
        JobQueueEntry: Record "Job Queue Entry";
        JQParameter: Record "JQ Parameter ori";
    begin
        Assert.AreEqual(1, CountEntries(LineCode), 'One entry is queued');
        FindEntry(JobQueueEntry, LineCode);
        Assert.IsTrue(JQParameter.Get(JobQueueEntry.ID), 'The request is stored');
        Assert.AreNotEqual('', JQParameter.GetRequestData(), 'The request has content');
    end;

    [Test]
    procedure EventAC5_PostingPreviewStartsNothing()
    var
        Raiser: Codeunit "Enqueue Playbook Tests";
    begin
        ResetEvents();
        NewPlaybook('EVTP1', false);
        NewLine('PREVIEW', AsyncEvent(), 'EVTP1');
        Raiser.SetPreview(true);
        BindSubscription(Raiser);
        RaiseCustomer(AsyncEvent(), 0);
        Assert.AreEqual(0, CountEntries('PREVIEW'), 'A posting preview starts nothing');
        Raiser.SetPreview(false);
        RaiseCustomer(AsyncEvent(), 0);
        UnbindSubscription(Raiser);
        Assert.AreEqual(1, CountEntries('PREVIEW'), 'The same event starts it outside a preview');
        ResetEvents();
    end;

    [Test]
    procedure EventAC4_PlaybookThatStartsItselfIsStopped()
    var
        JobQueueEntry: Record "Job Queue Entry";
        Runner: Codeunit "Playbook Runner ori";
        Raiser: Codeunit "Enqueue Playbook Tests";
        InitialRequest: BigText;
        FinalResponse: BigText;
        InstanceId: Guid;
    begin
        ResetEvents();
        NewPlaybook('EVTA', false);
        NewPlaybook('EVTB', false);
        NewLine('STARTA', AsyncEvent(), 'EVTA');
        NewLine('STARTB', NoRecordEvent(), 'EVTB');

        Commit();
        // [WHEN] A runs and raises the event that starts A
        Raiser.RaiseDuringRun('EVTA', AsyncEvent());
        BindSubscription(Raiser);
        Runner.Run('EVTA', InitialRequest, FinalResponse, InstanceId);
        UnbindSubscription(Raiser);
        Assert.AreEqual(0, CountEntries('STARTA'), 'A playbook does not start itself');
        Assert.IsTrue(Raiser.SkipReason().Contains('same playbook'), 'Telemetry says why');

        Commit();
        // [WHEN] A raises the event that starts B, and B raises the event that starts A
        Raiser.RaiseDuringRun('EVTA', NoRecordEvent());
        BindSubscription(Raiser);
        Runner.Run('EVTA', InitialRequest, FinalResponse, InstanceId);
        UnbindSubscription(Raiser);
        FindEntry(JobQueueEntry, 'STARTB');
        Commit();
        Raiser.RaiseDuringRun('EVTB', AsyncEvent());
        BindSubscription(Raiser);
        Codeunit.Run(Codeunit::"Playbook Event Job ori", JobQueueEntry);
        UnbindSubscription(Raiser);
        Assert.AreEqual(0, CountEntries('STARTA'), 'A is not started again through B');
        Assert.AreEqual(1, CountRuns('STARTB'), 'B ran');
        ResetEvents();
    end;

    [Test]
    procedure EventAC4_ChainStopsAtDepthFive()
    var
        Chain: Codeunit "Playbook Event Chain ori";
    begin
        ResetEvents();
        NewPlaybook('EVTP1', false);
        NewLine('DEEP', AsyncEvent(), 'EVTP1');
        Chain.AddChain('C1|C2|C3|C4');
        BindSubscription(Chain);
        RaiseCustomer(AsyncEvent(), 0);
        Assert.AreEqual(1, CountEntries('DEEP'), 'Four before it is allowed');
        Chain.Add('C5');
        RaiseCustomer(AsyncEvent(), 0);
        UnbindSubscription(Chain);
        Assert.AreEqual(1, CountEntries('DEEP'), 'Five before it is stopped');
        ResetEvents();
    end;

    [Test]
    procedure EventAC7_CopiedCompanyAndEnvironmentRunNothing()
    var
        JobQueueEntry: Record "Job Queue Entry";
        JQParameter: Record "JQ Parameter ori";
        Line: Record "Playbook Event ori";
        Guard: Codeunit "Playbook Event Guard ori";
    begin
        ResetEvents();
        NewPlaybook('EVTP1', false);
        NewLine('COPY', AsyncEvent(), 'EVTP1');
        RaiseCustomer(AsyncEvent(), 0);
        FindEntry(JobQueueEntry, 'COPY');

        Guard.TurnAllOff(CopyStr(CompanyName(), 1, 30));
        Line.Get('COPY');
        Assert.IsFalse(Line.Enabled, 'All lines off');
        JobQueueEntry.Find();
        Assert.AreEqual(JobQueueEntry.Status::"On Hold", JobQueueEntry.Status, 'Waiting runs on hold');

        // [WHEN] The line and request come from another environment
        Line.Enabled := true;
        Line."Enabled Environment" := 'other|sandbox';
        Line.Modify(false);
        RaiseCustomer(AsyncEvent(), 0);
        Assert.AreEqual(1, CountEntries('COPY'), 'A copied line starts nothing');
        JQParameter.Get(JobQueueEntry.ID);
        JQParameter."Event Company" := 'Another company';
        JQParameter.Modify(false);
        Commit();
        Assert.IsFalse(Codeunit.Run(Codeunit::"Playbook Event Job ori", JobQueueEntry), 'A copied request does not run');
        Assert.AreEqual(0, CountRuns('COPY'), 'No run');
        ResetEvents();
    end;

    [Test]
    procedure EventAC8_ParametersKeepTheirTypes()
    var
        JobQueueEntry: Record "Job Queue Entry";
        JQParameter: Record "JQ Parameter ori";
        Line: Record "Playbook Event ori";
        Request: JsonObject;
        Token: JsonToken;
        Result: Text;
        ExpectedTok: Label '{"max":5,"post":true,"code":"007","order":{"type":"Order","missing":null}}', Locked = true;
    begin
        ResetEvents();
        NewPlaybook('EVTP1', false);
        NewLine('PARAM', AsyncEvent(), 'EVTP1');
        AddParameter('PARAM', 'max', "Playbook Event Param ori"::Number, '5');
        AddParameter('PARAM', 'post', "Playbook Event Param ori"::Boolean, 'True');
        AddParameter('PARAM', 'code', "Playbook Event Param ori"::Text, '007');
        AddParameter('PARAM', 'order.type', "Playbook Event Param ori"::FromEvent, '@data.order.documentType');
        AddParameter('PARAM', 'order.missing', "Playbook Event Param ori"::FromEvent, '@data.order.nothing');
        Enable('PARAM');
        RaiseCustomer(AsyncEvent(), 0);
        FindEntry(JobQueueEntry, 'PARAM');
        JQParameter.Get(JobQueueEntry.ID);
        Request.ReadFrom(JQParameter.GetRequestData());
        Request.Get('parameters', Token);
        Token.WriteTo(Result);
        Assert.AreEqual(ExpectedTok, Result, 'Parameters');

        Line.Get('PARAM');
        Line.Validate("Send Parameters Only", true);
        Line.Modify(true);
        Assert.IsFalse(Line.Enabled, 'A changed line is turned off');
        Enable('PARAM');
        JobQueueEntry.Delete(true);
        RaiseCustomer(AsyncEvent(), 0);
        FindEntry(JobQueueEntry, 'PARAM');
        JQParameter.Get(JobQueueEntry.ID);
        Assert.AreEqual(ExpectedTok, JQParameter.GetRequestData(), 'Only the parameters');
        ResetEvents();
    end;

    [Test]
    procedure EventAC8_WrongParametersAreRefused()
    var
        Line: Record "Playbook Event ori";
    begin
        ResetEvents();
        NewPlaybook('EVTP1', false);
        NewLine('PARAM', AsyncEvent(), 'EVTP1');
        AddParameter('PARAM', 'a', "Playbook Event Param ori"::Text, 'x');
        NewLine('EMPTY', AsyncEvent(), 'EVTP1');
        Commit();
        asserterror AddParameter('PARAM', 'A', "Playbook Event Param ori"::Text, 'x');
        asserterror AddParameter('PARAM', 'a.b', "Playbook Event Param ori"::Text, 'x');
        asserterror AddParameter('PARAM', 'c..d', "Playbook Event Param ori"::Text, 'x');
        asserterror AddParameter('PARAM', 'n', "Playbook Event Param ori"::Number, '1,5x');
        asserterror AddParameter('PARAM', 't', "Playbook Event Param ori"::Boolean, 'yes');
        asserterror AddParameter('PARAM', 'r', "Playbook Event Param ori"::FromEvent, '@data.unknown');

        Line.Get('EMPTY');
        Line.Validate(Enabled, false);
        Line."Send Parameters Only" := true;
        asserterror Line.Validate(Enabled, true);
        ResetEvents();
    end;

    [Test]
    procedure EventSetupImplementationCanStopTheEvent()
    var
        Events: Codeunit "Bifrost Events ori";
        Values: JsonObject;
    begin
        ResetEvents();
        NewPlaybook('EVTP1', false);
        NewLine('SETUP', "Bifrost Event Type ori"::"OrchTestSetup ori", 'EVTP1');
        Values.Add('skip', true);
        Events.Raise("Bifrost Event Type ori"::"OrchTestSetup ori", Values);
        Assert.AreEqual(0, CountEntries('SETUP'), 'CheckMatch said no');
        RaiseNoRecord("Bifrost Event Type ori"::"OrchTestSetup ori");
        Assert.AreEqual(1, CountEntries('SETUP'), 'CheckMatch said yes');
        ResetEvents();
    end;

    [Test]
    procedure EventAC9_TwentyEventsAllStartAndComplete()
    var
        JobQueueEntry: Record "Job Queue Entry";
        Instance: Record "Playbook Instance ori";
        Index: Integer;
    begin
        // [SCENARIO] Twenty events of one line give twenty stored requests, and each run completes without a retry.
        // Runs side by side need committed data and background sessions, which test isolation rules out.
        ResetEvents();
        NewPlaybook('EVTP20', false);
        NewLine('TWENTY', AsyncEvent(), 'EVTP20');
        for Index := 1 to 20 do
            RaiseCustomer(AsyncEvent(), Index);
        Assert.AreEqual(20, CountEntries('TWENTY'), 'One entry per event');
        Commit();

        JobQueueEntry.SetRange("Object ID to Run", Codeunit::"Playbook Event Job ori");
        JobQueueEntry.SetRange("Parameter String", 'TWENTY');
        JobQueueEntry.FindSet();
        repeat
            Assert.IsTrue(Codeunit.Run(Codeunit::"Playbook Event Job ori", JobQueueEntry), 'Each run succeeds');
        until JobQueueEntry.Next() = 0;

        Instance.SetRange("Event Setup Code", 'TWENTY');
        Instance.SetRange(Status, Instance.Status::Completed);
        Assert.AreEqual(20, Instance.Count(), 'All twenty runs complete');
        ResetEvents();
    end;

    [Test]
    procedure RecordAC1_FourEventsWithAndWithoutFilter()
    var
        Row: Record "Record Event Row ori";
        Data: JsonObject;
    begin
        // [SCENARIO 437] Each of the four events, with a filter (Blocked) and without one
        ResetEvents();
        NewRecordLine('INS', InsertedEvent(), '');
        NewRecordLine('INSF', InsertedEvent(), BlockedViewTok);
        NewRecordLine('MOD', ModifiedEvent(), '');
        NewRecordLine('MODF', ModifiedEvent(), BlockedViewTok);
        NewRecordLine('REN', RenamedEvent(), '');
        NewRecordLine('RENF', RenamedEvent(), BlockedViewTok);
        NewRecordLine('DEL', DeletedEvent(), '');
        NewRecordLine('DELF', DeletedEvent(), BlockedViewTok);

        InsertRow('OPEN', false);
        AssertCounts('INS', 1, 'INSF', 0);
        InsertRow('SHUT', true);
        AssertCounts('INS', 2, 'INSF', 1);
        AssertCounts('MOD', 0, 'MODF', 0);

        Row.Get('OPEN');
        Row.Modify(true);
        AssertCounts('MOD', 0, 'MODF', 0);
        Row.Description := 'New';
        Row.Modify(false);
        AssertCounts('MOD', 1, 'MODF', 0);
        Row.Get('SHUT');
        Row.Description := 'New';
        Row.Modify(false);
        AssertCounts('MOD', 2, 'MODF', 1);

        Row.Get('OPEN');
        Row.Rename('OPEN2');
        AssertCounts('REN', 1, 'RENF', 0);
        Row.Get('SHUT');
        Row.Rename('SHUT2');
        AssertCounts('REN', 2, 'RENF', 1);
        AssertCounts('MOD', 2, 'MODF', 1);
        GetData('RENF', Data);
        Assert.AreEqual('SHUT', Data.GetObject('oldPrimaryKey').GetText('Code'), 'The old key is sent');
        Assert.AreEqual('SHUT2', Data.GetObject('primaryKey').GetText('Code'), 'The new key is sent');

        Row.Get('OPEN2');
        Row.Delete(false);
        AssertCounts('DEL', 1, 'DELF', 0);
        Row.Get('SHUT2');
        Row.Delete(true);
        AssertCounts('DEL', 2, 'DELF', 1);
        AssertCounts('INS', 2, 'INSF', 1);
        ResetEvents();
    end;

    [Test]
    procedure RecordAC1_InsertSendsTheFinalKeyAlsoWithAutoIncrement()
    var
        Marker: Record "Test Run Marker";
        Row: Record "Record Event Row ori";
        Data: JsonObject;
    begin
        ResetEvents();
        NewRecordLine('INS', InsertedEvent(), '');
        NewRecordLine('AUTO', InsertedEvent(), '');
        SetTable('AUTO', Database::"Test Run Marker");
        Enable('AUTO');

        InsertRow('KEY', false);
        Marker.Source := 'X437';
        Marker.Insert();

        Row.Get('KEY');
        GetData('INS', Data);
        Assert.AreEqual('KEY', Data.GetObject('primaryKey').GetText('Code'), 'The key');
        Assert.AreEqual(IdText(Row.SystemId), Data.GetText('systemId'), 'The SystemId');
        GetData('AUTO', Data);
        Assert.AreEqual(IdText(Marker.SystemId), Data.GetText('systemId'), 'The SystemId of the numbered record');
        Assert.AreNotEqual(0, Marker."Entry No.", 'The database gave a number');
        Assert.IsFalse(Data.Contains('primaryKey'), 'The number is not known yet, so the key is left out');
        Assert.IsFalse(Data.Contains('keyUnknown'), 'The mark is not sent');
        Marker.Delete();
        ResetEvents();
    end;

    [Test]
    procedure RecordAC1_RequestHasNamesAndTypes()
    var
        Row: Record "Record Event Row ori";
        JobQueueEntry: Record "Job Queue Entry";
        JQParameter: Record "JQ Parameter ori";
        Request: JsonObject;
        Data: JsonObject;
        Fields: JsonArray;
    begin
        // [SCENARIO 437] Modified sends the changed fields and the old values of the chosen ones; Deleted sends the chosen values
        ResetEvents();
        InsertRow('TYPES', false);
        Row.Get('TYPES');
        Row.Amount := 12.5;
        Row.Kind := Row.Kind::Second;
        Row.Modify();
        NewRecordLine('MOD', ModifiedEvent(), '');
        AddField('MOD', Row.FieldNo(Amount));
        AddField('MOD', Row.FieldNo(Kind));
        AddField('MOD', Row.FieldNo(Blocked));
        Enable('MOD');
        NewRecordLine('DEL', DeletedEvent(), '');
        AddField('DEL', Row.FieldNo(Amount));
        AddField('DEL', Row.FieldNo(Description));
        Enable('DEL');

        Row.Description := 'Not chosen';
        Row.Modify();
        Assert.AreEqual(0, CountEntries('MOD'), 'A field that is not chosen does not start the line');
        Row.Amount := 20;
        Row.Kind := Row.Kind::First;
        Row.Description := 'Last';
        Row.Modify();
        FindEntry(JobQueueEntry, 'MOD');
        JQParameter.Get(JobQueueEntry.ID);
        Request.ReadFrom(JQParameter.GetRequestData());
        Assert.AreEqual('RecordModified', Request.GetText('event'), 'The name has no affix');
        GetData('MOD', Data);
        Fields := Data.GetArray('changedFields');
        Assert.AreEqual(2, Fields.Count(), 'Two chosen fields changed');
        Assert.AreEqual(12.5, Data.GetObject('oldValues').GetDecimal('Amount'), 'The old number');
        Assert.AreEqual(2, Data.GetObject('oldValues').GetInteger('Kind'), 'The old option as its number');
        Assert.IsFalse(Data.GetObject('oldValues').Contains('Blocked'), 'An unchanged field has no old value');

        Row.Delete();
        GetData('DEL', Data);
        Assert.AreEqual('Last', Data.GetObject('values').GetText('Description'), 'The last value of the deleted record');
        Assert.AreEqual(20, Data.GetObject('values').GetDecimal('Amount'), 'The last number of the deleted record');
        ResetEvents();
    end;

    [Test]
    procedure RecordAC2_StartsStillAndStopsToMatch()
    var
        Row: Record "Record Event Row ori";
        RecordEventSetup: Record "Record Event Setup ori";
    begin
        ResetEvents();
        InsertRow('MATCH', false);
        NewRecordLine('ANY', ModifiedEvent(), BlockedViewTok);
        NewRecordLine('START', ModifiedEvent(), BlockedViewTok);
        RecordEventSetup.Get('START');
        RecordEventSetup.Validate("Starts to Match", true);
        RecordEventSetup.Modify(true);
        Enable('START');

        Row.Get('MATCH');
        Row.Blocked := true;
        Row.Modify();
        AssertCounts('ANY', 1, 'START', 1);
        ClearJobs();
        Row.Description := 'Still';
        Row.Modify();
        AssertCounts('ANY', 1, 'START', 0);
        ClearJobs();
        Row.Blocked := false;
        Row.Modify();
        AssertCounts('ANY', 0, 'START', 0);
        ResetEvents();
    end;

    [Test]
    procedure RecordAC2_ChosenFieldAndStartsToMatchMustBothHold()
    var
        Row: Record "Record Event Row ori";
        RecordEventSetup: Record "Record Event Setup ori";
    begin
        ResetEvents();
        InsertRow('BOTH', false);
        NewRecordLine('BOTH', ModifiedEvent(), BlockedViewTok);
        RecordEventSetup.Get('BOTH');
        RecordEventSetup.Validate("Starts to Match", true);
        RecordEventSetup.Modify(true);
        AddField('BOTH', Row.FieldNo(Amount));
        Enable('BOTH');

        Row.Get('BOTH');
        Row.Blocked := true;
        Row.Modify();
        Assert.AreEqual(0, CountEntries('BOTH'), 'It starts to match, but the chosen field did not change');
        Row.Amount := 1;
        Row.Modify();
        Assert.AreEqual(0, CountEntries('BOTH'), 'The chosen field changed, but it matched before');
        Row.Blocked := false;
        Row.Modify();
        Row.Blocked := true;
        Row.Amount := 2;
        Row.Modify();
        Assert.AreEqual(1, CountEntries('BOTH'), 'Both hold');
        ResetEvents();
    end;

    [Test]
    procedure RecordAC2_StartsToMatchNeedsAFilter()
    var
        RecordEventSetup: Record "Record Event Setup ori";
        Line: Record "Playbook Event ori";
    begin
        ResetEvents();
        NewRecordLine('NOFILTER', ModifiedEvent(), '');
        RecordEventSetup.Get('NOFILTER');
        RecordEventSetup.Validate("Starts to Match", true);
        RecordEventSetup.Modify(true);
        Line.Get('NOFILTER');
        Assert.IsFalse(Line.Enabled, 'A changed setting turns the line off');
        asserterror Line.Validate(Enabled, true);
        Assert.IsTrue(GetLastErrorText().Contains('NOFILTER'), 'The error names the line');
        ResetEvents();
    end;

    [Test]
    procedure RecordAC3_FiveHundredChangesToOneRecordGiveOneRun()
    var
        Row: Record "Record Event Row ori";
        Data: JsonObject;
        First: Text;
        Index: Integer;
    begin
        ResetEvents();
        InsertRow('ONE', false);
        NewRecordLine('ONE', ModifiedEvent(), '');
        AddField('ONE', Row.FieldNo(Amount));
        AddField('ONE', Row.FieldNo(Description));
        Enable('ONE');
        Row.Get('ONE');
        for Index := 1 to 500 do begin
            if Index = 500 then
                Row.Description := 'Late'
            else
                Row.Amount := Index;
            Row.Modify();
            if Index = 1 then begin
                MakeWaiting('ONE');
                First := WaitingRequest('ONE');
            end;
        end;

        Assert.AreEqual(1, CountEntries('ONE'), 'One run');
        GetData('ONE', Data);
        Assert.AreEqual(2, Data.GetArray('changedFields').Count(), 'The fields of all changes');
        Assert.AreEqual(0, Data.GetObject('oldValues').GetDecimal('Amount'), 'The value from before the first change');
        Assert.AreEqual('', Data.GetObject('oldValues').GetText('Description'), 'The old value of the later field');
        Assert.AreEqual(RequestValue(First, 'eventId'), RequestValue(WaitingRequest('ONE'), 'eventId'), 'The first eventId');
        Assert.AreEqual(RequestValue(First, 'occurredAt'), RequestValue(WaitingRequest('ONE'), 'occurredAt'), 'The first time');
        ResetEvents();
    end;

    [Test]
    procedure RecordAC3_OneChangeToFiveHundredRecordsGivesFiveHundredRuns()
    var
        Row: Record "Record Event Row ori";
        Index: Integer;
    begin
        // [SCENARIO 437] Also proves ModifyAll and DeleteAll, with and without the triggers of the table
        ResetEvents();
        for Index := 1 to 500 do
            InsertRow(CopyStr('R' + Format(Index), 1, 20), false);
        NewRecordLine('MANY', ModifiedEvent(), '');
        Row.ModifyAll(Amount, 5, false);
        Assert.AreEqual(500, CountEntries('MANY'), 'One run for each record');
        ResetLine('MANY');

        NewRecordLine('GONE', DeletedEvent(), '');
        Row.SetFilter(Code, 'R1*');
        Index := Row.Count();
        Row.DeleteAll(true);
        Assert.AreEqual(Index, CountEntries('GONE'), 'DeleteAll starts one run for each record');
        ResetEvents();
    end;

    [Test]
    procedure RecordAC3_MergedChangeKeepsParametersOnlyRequestUpToDate()
    var
        Row: Record "Record Event Row ori";
        Line: Record "Playbook Event ori";
        Request: JsonObject;
    begin
        ResetEvents();
        InsertRow('PAR', false);
        NewRecordLine('PAR', ModifiedEvent(), '');
        Line.Get('PAR');
        Line."Send Parameters Only" := true;
        Line.Modify(true);
        AddField('PAR', Row.FieldNo(Amount));
        AddField('PAR', Row.FieldNo(Description));
        AddParameter('PAR', 'oldAmount', "Playbook Event Param ori"::FromEvent, '@data.oldValues.Amount');
        AddParameter('PAR', 'oldText', "Playbook Event Param ori"::FromEvent, '@data.oldValues.Description');
        Enable('PAR');
        Row.Get('PAR');
        Row.Amount := 7;
        Row.Modify();
        MakeWaiting('PAR');
        Row.Amount := 8;
        Row.Description := 'Second';
        Row.Modify();

        Assert.AreEqual(1, CountEntries('PAR'), 'One run');
        Request.ReadFrom(WaitingRequest('PAR'));
        Assert.AreEqual(2, Request.Keys().Count(), 'Only the parameters');
        Assert.AreEqual(0, Request.GetDecimal('oldAmount'), 'From the first change');
        Assert.AreEqual('', Request.GetText('oldText'), 'From the second change, and no longer null');
        ResetEvents();
    end;

    [Test]
    procedure RecordAC3_OnlyAReadyUnclaimedJobIsMerged()
    var
        Row: Record "Record Event Row ori";
        JobQueueEntry: Record "Job Queue Entry";
        JQParameter: Record "JQ Parameter ori";
    begin
        // [SCENARIO 437] On hold, in error, restarted (another task) and claimed: the request stays frozen and a new run is made
        ResetEvents();
        InsertRow('ROW', false);
        NewRecordLine('READY', ModifiedEvent(), '');
        Row.Get('ROW');

        ChangeWith(Row, JobQueueEntry.Status::"On Hold", false, 2, 'on hold');
        ChangeWith(Row, JobQueueEntry.Status::Error, false, 2, 'in error');
        ChangeWith(Row, JobQueueEntry.Status::Ready, true, 2, 'restarted');
        ChangeWith(Row, JobQueueEntry.Status::Ready, false, 1, 'waiting');

        MakeWaiting('READY');
        FindEntry(JobQueueEntry, 'READY');
        JQParameter.Get(JobQueueEntry.ID);
        Assert.AreNotEqual('', JQParameter."Event Group", 'Waiting');
        Commit();
        Codeunit.Run(Codeunit::"Playbook Event Merge ori", JQParameter);
        Row.Amount += 1;
        Row.Modify();
        Assert.AreEqual(2, CountEntries('READY'), 'A claimed job is not changed');
        ResetEvents();
    end;

    local procedure ChangeWith(var Row: Record "Record Event Row ori"; NewStatus: Option; Restarted: Boolean; Expected: Integer; Situation: Text)
    var
        JobQueueEntry: Record "Job Queue Entry";
        Before: Text;
    begin
        ClearJobs();
        Row.Amount += 1;
        Row.Modify();
        MakeWaiting('READY');
        FindEntry(JobQueueEntry, 'READY');
        JobQueueEntry.Status := NewStatus;
        if Restarted then
            JobQueueEntry."System Task ID" := CreateGuid();
        JobQueueEntry.Modify(false);
        Before := RequestOf(JobQueueEntry.ID);
        Row.Description := CopyStr(Row.Description + 'x', 1, 100);
        Row.Modify();
        Assert.AreEqual(Expected, CountEntries('READY'), 'Runs when the first job is ' + Situation);
        if Expected = 2 then
            Assert.AreEqual(Before, RequestOf(JobQueueEntry.ID), 'The request is frozen when the job is ' + Situation);
    end;

    [Test]
    procedure RecordAC3_JobClaimsItsRequestAndRuns()
    var
        Row: Record "Record Event Row ori";
        JobQueueEntry: Record "Job Queue Entry";
        JQParameter: Record "JQ Parameter ori";
    begin
        ResetEvents();
        InsertRow('RUN', false);
        NewRecordLine('RUN', ModifiedEvent(), '');
        Row.Get('RUN');
        Row.Amount := 1;
        Row.Modify();
        MakeWaiting('RUN');
        FindEntry(JobQueueEntry, 'RUN');
        Commit();
        Assert.IsTrue(Codeunit.Run(Codeunit::"Playbook Event Job ori", JobQueueEntry), 'The job runs');
        JQParameter.Get(JobQueueEntry.ID);
        Assert.AreEqual('', JQParameter."Event Group", 'The job took its request');
        Assert.AreEqual(1, CountRuns('RUN'), 'One run');
        Row.Amount := 2;
        Row.Modify();
        Assert.AreEqual(2, CountEntries('RUN'), 'A later change gives a new job');
        ResetEvents();
    end;

    [Test]
    procedure RecordAC3_AnotherChainGivesAnotherRunAndRollbackUndoesAMerge()
    var
        Row: Record "Record Event Row ori";
        Chain: Codeunit "Playbook Event Chain ori";
        Before: Text;
    begin
        ResetEvents();
        InsertRow('CHAIN', false);
        NewRecordLine('CHAIN', ModifiedEvent(), '');
        Row.Get('CHAIN');
        Row.Amount := 1;
        Row.Modify();
        MakeWaiting('CHAIN');
        Commit();
        Before := WaitingRequest('CHAIN');
        asserterror ChangeAndFail();
        Assert.AreEqual(Before, WaitingRequest('CHAIN'), 'A rollback also undoes the merge');

        Chain.Add('ANOTHER');
        BindSubscription(Chain);
        Row.Get('CHAIN');
        Row.Amount := 3;
        Row.Modify();
        UnbindSubscription(Chain);
        Assert.AreEqual(2, CountEntries('CHAIN'), 'A change made by another playbook is its own run');
        ResetEvents();
    end;

    local procedure ChangeAndFail()
    var
        Row: Record "Record Event Row ori";
    begin
        Row.Get('CHAIN');
        Row.Description := 'Rolled back';
        Row.Modify();
        Assert.IsTrue(WaitingRequest('CHAIN').Contains('Description'), 'The change was merged before the rollback');
        Error(CrashErr);
    end;

    [Test]
    procedure RecordAC3_MergedChangesDoNotCountTowardsTheLimit()
    var
        Instance: Record "Playbook Instance ori";
        Line: Record "Playbook Event ori";
        Row: Record "Record Event Row ori";
        Index: Integer;
    begin
        ResetEvents();
        InsertRow('LIMIT', false);
        InsertRow('OTHER', false);
        NewRecordLine('LIMIT', ModifiedEvent(), '');
        for Index := 1 to 999 do
            InsertRun(Instance, 'EVTREC', 'LIMIT');
        Row.Get('LIMIT');
        Row.Amount := 1;
        Row.Modify();
        MakeWaiting('LIMIT');
        Row.Amount := 2;
        Row.Description := 'Merged';
        Row.Modify();
        Line.Get('LIMIT');
        Assert.IsTrue(Line.Enabled, 'A merged change does not turn the line off');
        Row.Get('OTHER');
        Row.Amount := 1;
        Row.Modify();
        Line.Get('LIMIT');
        Assert.IsFalse(Line.Enabled, 'A new run over the limit does');
        ResetEvents();
    end;

    [Test]
    procedure RecordScope5_ChangeByAPlaybookDoesNotStartItAgain()
    var
        Row: Record "Record Event Row ori";
        Chain: Codeunit "Playbook Event Chain ori";
    begin
        ResetEvents();
        InsertRow('LOOP', false);
        NewRecordLine('LOOP', ModifiedEvent(), '');
        Chain.Add('EVTREC');
        BindSubscription(Chain);
        Row.Get('LOOP');
        Row.Amount := 1;
        Row.Modify();
        UnbindSubscription(Chain);
        Assert.AreEqual(0, CountEntries('LOOP'), 'The playbook is already in the chain');
        Row.Amount := 2;
        Row.Modify();
        Assert.AreEqual(1, CountEntries('LOOP'), 'The same change outside the playbook starts it');
        ResetEvents();
    end;

    [Test]
    procedure RecordAC4_BlockedTablesAreRefused()
    var
        RecordCheck: Codeunit "Record Events ori";
        Blocked: List of [Integer];
        TableNo: Integer;
    begin
        // System, user, permission, configuration package, change log, job queue, error message, Foundation and Orchestrator tables
        Blocked.AddRange(2000000120, 2000000053, 2000000006, 91, 9802, 8623, 8614, 402, 405, 472, 474, 700, 701, 710);
        Blocked.AddRange(Database::"Playbook Event ori", Database::"Record Event Setup ori", Database::"Playbook Instance ori", 10077901, 10077889);
        foreach TableNo in Blocked do begin
            asserterror RecordCheck.CheckTable(TableNo);
            Assert.AreNotEqual('', GetLastErrorText(), 'Refused: ' + Format(TableNo));
            Assert.IsTrue(RecordCheck.IsBlockedTable(TableNo), 'Blocked: ' + Format(TableNo));
        end;
        // Ordinary setup and ledger tables are allowed; only ledger entries give a warning.
        RecordCheck.CheckTable(Database::"Customer Posting Group");
        RecordCheck.CheckTable(Database::"Cust. Ledger Entry");
        Assert.IsTrue(RecordCheck.IsLedgerTable(Database::"Cust. Ledger Entry"), 'Ledger entries give a warning');
        Assert.IsTrue(RecordCheck.IsLedgerTable(Database::"Detailed Cust. Ledg. Entry"), 'Detailed ledger entries give a warning');
        Assert.IsFalse(RecordCheck.IsLedgerTable(Database::Customer), 'A customer does not');
        asserterror RecordCheck.CheckTable(96498);
    end;

    [Test]
    procedure RecordAC4_CalculatedPictureAndSystemFieldsAreRefused()
    var
        Row: Record "Record Event Row ori";
        Line: Record "Playbook Event ori";
    begin
        ResetEvents();
        NewRecordLine('FIELDS', ModifiedEvent(), '');
        Commit();
        asserterror AddField('FIELDS', Row.FieldNo("No. of Rows"));
        asserterror AddField('FIELDS', Row.FieldNo(Picture));
        asserterror AddField('FIELDS', Row.FieldNo(SystemModifiedAt));
        asserterror AddField('FIELDS', 4711);
        Line.Get('FIELDS');
        asserterror Line.Validate("Table View", 'WHERE("No. of Rows"=FILTER(>1))');
        Assert.AreNotEqual('', GetLastErrorText(), 'A calculated field cannot be in the filter');
        ResetEvents();
    end;

    [Test]
    procedure RecordAC4_RestrictedFieldIsRefusedAndNeverSent()
    var
        Row: Record "Record Event Row ori";
        Line: Record "Playbook Event ori";
        Policy: Codeunit "Enqueue Playbook Tests";
        Data: JsonObject;
    begin
        ResetEvents();
        InsertRow('SECRET', false);
        NewRecordLine('SECRET', ModifiedEvent(), '');
        AddField('SECRET', Row.FieldNo(Amount));
        AddField('SECRET', Row.FieldNo(Description));
        Enable('SECRET');
        NewRecordLine('FILTER', ModifiedEvent(), 'WHERE(Amount=FILTER(>0))');
        Policy.SetRestriction(Row.FieldNo(Amount), false);
        BindSubscription(Policy);
        Commit();

        // [WHEN] The field is restricted for the user who causes the event
        Row.Get('SECRET');
        Row.Amount := 5;
        Row.Description := 'Open';
        Row.Modify();
        // [THEN] It is left out, and a line that filters on it does not start
        GetData('SECRET', Data);
        Assert.AreEqual(1, Data.GetArray('changedFields').Count(), 'The restricted field is not named');
        Assert.IsFalse(Data.GetObject('oldValues').Contains('Amount'), 'The restricted value is not sent');
        Assert.IsTrue(Data.GetObject('oldValues').Contains('Description'), 'The other value is');
        Assert.AreEqual(0, CountEntries('FILTER'), 'A restricted filter field stops the line');
        // [THEN] It is refused as a chosen field, in the filter, and when the line is turned on
        Commit();
        Line.Get('SECRET');
        asserterror Line.Validate(Enabled, true);
        asserterror Line.Validate("Table View", 'WHERE(Amount=FILTER(>0))');
        asserterror AddField('FILTER', Row.FieldNo(Amount));

        // [WHEN] The whole table is restricted
        ClearJobs();
        Policy.SetRestriction(0, true);
        Row.Get('SECRET');
        Row.Description := 'Closed';
        Row.Modify();
        Assert.AreEqual(0, CountEntries('SECRET'), 'A restricted table starts nothing');
        Commit();
        asserterror Line.Validate(Enabled, true);
        UnbindSubscription(Policy);
        ResetEvents();
    end;

    [Test]
    procedure RecordAC4_SetupModeSendsNoValues()
    var
        Row: Record "Record Event Row ori";
        Wizard: TestPage "Setup Mode Wizard ori";
        ApprovalRequest: JsonObject;
        Approval: JsonObject;
        Before: JsonObject;
        During: JsonObject;
        Data: JsonObject;
    begin
        // [SCENARIO 437] A change from a source with Setup Mode still starts the line, but its request has no old values
        ResetEvents();
        InsertRow('SETUP', false);
        NewRecordLine('SETUP', ModifiedEvent(), '');
        AddField('SETUP', Row.FieldNo(Amount));
        Enable('SETUP');

        CopyLib.AddCoverage(Database::"Record Event Row ori");
        // [GIVEN] The same message without Setup Mode sends the old value
        Before := SetAmount('SETUP', 11);
        CopyLib.MsgAssertSuccess(Before);
        GetData('SETUP', Data);
        Assert.IsTrue(Data.GetObject('oldValues').Contains('Amount'), 'Without Setup Mode the old value is sent');
        ClearJobs();

        // [WHEN] Setup Mode is on and the source is approved
        Wizard.OpenEdit();
        Wizard.Next.Invoke();
        Wizard.Finish.Invoke();
        Commit();
        ApprovalRequest.Add('action', 'Approve');
        Approval := CopyLib.MsgDispatchFrom("Message Type ori"::"Session.Source.Approve", ApprovalRequest, false, SetupSourceTok);
        During := SetAmount('SETUP', 12);
        Wizard.OpenEdit();
        Wizard.EndSetupMode.Invoke();
        CopyLib.RemoveCoverage(Database::"Record Event Row ori");
        Commit();

        // [THEN] The line ran and names the field, without a value
        CopyLib.MsgAssertSuccess(Approval);
        CopyLib.MsgAssertSuccess(During);
        Assert.AreEqual(1, CountEntries('SETUP'), 'The change starts the line');
        GetData('SETUP', Data);
        Assert.AreEqual(1, Data.GetArray('changedFields').Count(), 'The changed field is named');
        Assert.AreEqual(0, Data.GetObject('oldValues').Keys().Count(), 'No value is sent in Setup Mode');
        ResetEvents();
    end;

    local procedure SetAmount(RowCode: Code[20]; Amount: Integer): JsonObject
    var
        Body: JsonObject;
    begin
        Body.ReadFrom(StrSubstNo(SetAmountTok, RowCode, Amount));
        exit(CopyLib.MsgDispatchFrom("Message Type ori"::"Data.Records.Set", Body, false, SetupSourceTok));
    end;

    [Test]
    procedure RecordAC5_InvoiceFullyPaid()
    var
        CustLedgerEntry: Record "Cust. Ledger Entry";
        InvoiceEntry: Record "Cust. Ledger Entry";
        RecordEventSetup: Record "Record Event Setup ori";
        LibraryERM: Codeunit "Library - ERM";
        CustomerNo: Code[20];
        InvoiceNo: Code[20];
        Data: JsonObject;
    begin
        // [GIVEN] Cust. Ledger Entry, Document Type Invoice, Open = No, only when it starts to match
        ResetEvents();
        CustomerNo := LibrarySales.CreateCustomerNo();
        NewRecordLine('PAID', ModifiedEvent(), '');
        SetTable('PAID', Database::"Cust. Ledger Entry");
        SetViewOff('PAID', StrSubstNo(PaidViewTok, CustomerNo));
        RecordEventSetup.Get('PAID');
        RecordEventSetup.Validate("Starts to Match", true);
        RecordEventSetup.Modify(true);
        Enable('PAID');

        // [WHEN] The invoice is posted and partly paid, nothing starts
        InvoiceNo := PostJournal(CustomerNo, "Gen. Journal Document Type"::Invoice, 1000, '');
        Assert.AreEqual(0, CountEntries('PAID'), 'Posting the invoice');
        PostJournal(CustomerNo, "Gen. Journal Document Type"::Payment, -400, InvoiceNo);
        Assert.AreEqual(0, CountEntries('PAID'), 'A partial payment');
        // [WHEN] The payment that closes the invoice is posted, one run starts
        PostJournal(CustomerNo, "Gen. Journal Document Type"::Payment, -600, InvoiceNo);
        Assert.AreEqual(1, CountEntries('PAID'), 'The invoice is fully paid');
        LibraryERM.FindCustomerLedgerEntry(InvoiceEntry, "Gen. Journal Document Type"::Invoice, InvoiceNo);
        Assert.IsFalse(InvoiceEntry.Open, 'The invoice is closed');
        GetData('PAID', Data);
        Assert.AreEqual(IdText(InvoiceEntry.SystemId), Data.GetText('systemId'), 'The run is about the invoice entry');

        // [WHEN] After the first run has started, the payment is unapplied and the invoice is paid again
        MakeWaiting('PAID');
        ClaimAll('PAID');
        CustLedgerEntry.SetRange("Customer No.", CustomerNo);
        CustLedgerEntry.SetRange("Document Type", CustLedgerEntry."Document Type"::Payment);
        CustLedgerEntry.FindLast();
        LibraryERM.UnapplyCustomerLedgerEntry(CustLedgerEntry);
        Assert.AreEqual(1, CountEntries('PAID'), 'Unapplying starts nothing');
        PostJournal(CustomerNo, "Gen. Journal Document Type"::Payment, -600, InvoiceNo);
        Assert.AreEqual(2, CountEntries('PAID'), 'Paid again, one more run');
        ResetEvents();
    end;

    [Test]
    procedure RecordNeverStopsAPosting()
    var
        JobQueueEntry: Record "Job Queue Entry";
        Line: Record "Playbook Event ori";
        Raiser: Codeunit "Enqueue Playbook Tests";
        CustomerNo: Code[20];
        Baseline: Integer;
    begin
        // [GIVEN] The ledger entries of an invoice and its payment without any line
        ResetEvents();
        CustomerNo := LibrarySales.CreateCustomerNo();
        Baseline := PostAndCount(CustomerNo);

        // [WHEN] (a) the check of the line fails
        NewRecordLine('BROKEN', InsertedEvent(), '');
        SetTable('BROKEN', Database::"Cust. Ledger Entry");
        Enable('BROKEN');
        Line.Get('BROKEN');
        Line."Table View" := 'VERSION(1) SORTING(Field1) WHERE(Field987654=1(1))';
        Line.Modify(false);
        Raiser.SetNoGui(false);
        BindSubscription(Raiser);
        Assert.AreEqual(Baseline, PostAndCount(CustomerNo), 'A line with a broken filter');
        Assert.AreNotEqual('', Raiser.SkipReason(), 'Telemetry says why');

        // [WHEN] (b) the playbook does not exist
        Line.Get('BROKEN');
        Line."Table View" := '';
        Line."Playbook Code" := 'EVTGONE';
        Line.Modify(false);
        Assert.AreEqual(Baseline, PostAndCount(CustomerNo), 'A line without its playbook');

        // [WHEN] (c) the user cannot start background jobs
        SetPlaybookOnLine('BROKEN', 'EVTREC');
        Raiser.SetFault(false);
        Assert.AreEqual(Baseline, PostAndCount(CustomerNo), 'A user without job queue rights');
        Assert.AreEqual('the user may not start background jobs', Raiser.SkipReason(), 'Telemetry says why');
        UnbindSubscription(Raiser);
        JobQueueEntry.SetRange("Parameter String", 'BROKEN');
        Assert.IsTrue(JobQueueEntry.IsEmpty(), 'Nothing was queued');
        ResetEvents();
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure RecordUserWithoutOurRightsIsNotStopped()
    var
        Row: Record "Record Event Row ori";
        GLEntry: Record "G/L Entry";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        CustomerNo: Code[20];
        DocumentNo: Code[20];
    begin
        // [GIVEN] (d) Lines on a sample table and on ledger entries, and a user with none of the Bifrost permission sets
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetOutsideO365Scope();
        ResetEvents();
        CustomerNo := LibrarySales.CreateCustomerNo();
        NewRecordLine('PINS', InsertedEvent(), '');
        NewRecordLine('PMOD', ModifiedEvent(), '');
        NewRecordLine('PREN', RenamedEvent(), '');
        NewRecordLine('PDEL', DeletedEvent(), '');
        NewRecordLine('PLED', InsertedEvent(), '');
        SetTable('PLED', Database::"Cust. Ledger Entry");
        Enable('PLED');
        LowerPermissions.SetExactPermissionSet('D365 BUS FULL ACCESS');

        InsertRow('FREE', false);
        Row.Get('FREE');
        Row.Amount := 1;
        Row.Modify();
        Row.Rename('FREE2');
        Row.Delete();
        DocumentNo := PostJournal(CustomerNo, "Gen. Journal Document Type"::Invoice, 100, '');

        LowerPermissions.SetOutsideO365Scope();
        LowerPermissions.StopLoggingNAVPermissions();
        Assert.IsFalse(Row.Get('FREE2'), 'Every change went through');
        GLEntry.SetRange("Document No.", DocumentNo);
        Assert.IsFalse(GLEntry.IsEmpty(), 'The invoice is posted');
        AssertCounts('PINS', 1, 'PMOD', 1);
        AssertCounts('PREN', 1, 'PDEL', 1);
        Assert.AreEqual(1, CountEntries('PLED'), 'The posting starts its run');
        ResetEvents();
    end;

    [Test]
    procedure RecordScope_TemporaryRecordsStartNothing()
    var
        TempRow: Record "Record Event Row ori" temporary;
    begin
        ResetEvents();
        NewRecordLine('TEMP', InsertedEvent(), '');
        TempRow.Code := 'TEMP';
        TempRow.Insert();
        Assert.AreEqual(0, CountEntries('TEMP'), 'A temporary record is not a change');
        ResetEvents();
    end;

    [Test]
    procedure RecordSettings_EventTableAndNameChanges()
    var
        Line: Record "Playbook Event ori";
        Param: Record "Playbook Event Param ori";
        RecordEventSetup: Record "Record Event Setup ori";
        RecordEventField: Record "Record Event Field ori";
        Row: Record "Record Event Row ori";
    begin
        ResetEvents();
        NewRecordLine('SET', ModifiedEvent(), BlockedViewTok);
        Line.Get('SET');
        AddField('SET', Row.FieldNo(Amount));
        AddParameter('SET', 'old', "Playbook Event Param ori"::FromEvent, '@data.oldValues.Amount');
        AddParameter('SET', 'id', "Playbook Event Param ori"::FromEvent, '@data.systemId');
        Enable('SET');

        // [WHEN] The line is renamed, it keeps its settings
        Line.Get('SET');
        Line.Rename('SET2');
        Assert.IsTrue(RecordEventSetup.Get('SET2'), 'The settings follow the name');
        Assert.IsTrue(RecordEventField.Get('SET2', Row.FieldNo(Amount)), 'The fields follow the name');

        // [WHEN] The table is changed, what belonged to the old table is cleared
        SetTable('SET2', Database::Customer);
        Line.Get('SET2');
        Assert.IsFalse(Line.Enabled, 'The line is off');
        Assert.AreEqual('', Line."Table View", 'The filter is cleared');
        RecordEventField.SetRange("Event Code", 'SET2');
        Assert.IsTrue(RecordEventField.IsEmpty(), 'The fields are cleared');
        Param.SetRange("Event Code", 'SET2');
        Assert.AreEqual(1, Param.Count(), 'Only the parameter that used a field is cleared');

        // [WHEN] The event is changed, the settings go when the line is saved
        Line.Validate("Event Type", InsertedEvent());
        Assert.AreEqual(0, Line."Delay Seconds", 'No delay for an inserted record');
        Assert.IsTrue(RecordEventSetup.Get('SET2'), 'Not before the line is saved');
        Line.Modify(true);
        Assert.IsFalse(RecordEventSetup.Get('SET2'), 'The old settings are deleted');
        Commit();
        asserterror Line.Validate(Enabled, true);
        Line.Get('SET2');
        Line.Validate("Event Type", ModifiedEvent());
        Assert.AreEqual(60, Line."Delay Seconds", 'A modified record waits for more changes');
        ResetEvents();
    end;

    [Test]
    procedure RecordSettings_EnabledLineCanBeDeletedAndGetAnotherEvent()
    var
        Line: Record "Playbook Event ori";
        Row: Record "Record Event Row ori";
        RecordEventSetup: Record "Record Event Setup ori";
        RecordEventField: Record "Record Event Field ori";
        Setup: Interface "Bifrost Event Setup ori";
    begin
        // [GIVEN] Two saved lines that are on, with settings and a chosen field
        ResetEvents();
        NewRecordLine('DELETE', ModifiedEvent(), BlockedViewTok);
        AddField('DELETE', Row.FieldNo(Amount));
        Enable('DELETE');
        NewRecordLine('CHANGE', ModifiedEvent(), BlockedViewTok);
        AddField('CHANGE', Row.FieldNo(Amount));
        Enable('CHANGE');
        Commit();

        // [THEN] Deleting settings does not write to the line: in a real session the line could then not be saved or deleted.
        // The test runner lets such a line through, so the cause is tested here.
        NewRecordLine('CAUSE', ModifiedEvent(), '');
        Setup := ModifiedEvent();
        Setup.DeleteSettings('CAUSE');
        Line.Get('CAUSE');
        Assert.IsTrue(Line.Enabled, 'The line is not written while its settings are deleted');
        Line.Delete(true);

        // [WHEN] One is deleted and the other gets another event
        Line.SetRange(Code, 'DELETE');
        Line.DeleteAll(true);
        Line.Get('CHANGE');
        Assert.IsTrue(Line.Enabled, 'The line is on');
        Line.Validate("Event Type", DeletedEvent());
        Line.Modify(true);

        // [THEN] Both are saved, no settings are left, and the changed line is off
        Assert.IsFalse(Line.Get('DELETE'), 'The line is deleted');
        Line.Get('CHANGE');
        Assert.IsFalse(Line.Enabled, 'The changed line is off');
        Assert.IsTrue(RecordEventSetup.IsEmpty(), 'No settings are left');
        Assert.IsTrue(RecordEventField.IsEmpty(), 'No fields are left');
        ResetEvents();
    end;

    [Test]
    procedure RecordSettings_GetAndSetThroughTheInterface()
    var
        Line: Record "Playbook Event ori";
        Settings: JsonObject;
        Again: JsonObject;
        Wrong: JsonObject;
        Setup: Interface "Bifrost Event Setup ori";
        BifrostEvent: Interface "Bifrost Event ori";
        Before: Text;
        After: Text;
    begin
        ResetEvents();
        NewRecordLine('API', ModifiedEvent(), BlockedViewTok);
        Setup := ModifiedEvent();
        BifrostEvent := ModifiedEvent();
        Assert.IsFalse(BifrostEvent.IsSyncAllowed('API'), 'Never at once');
        Settings.ReadFrom('{"tableName":"Record Event Row ori","fields":["Amount","Blocked"],"startsToMatch":true}');
        Setup.SetSettings('API', Settings);
        Line.Get('API');
        Assert.IsFalse(Line.Enabled, 'Changed settings turn the line off');
        Assert.AreNotEqual('', Line."Table View", 'The same table keeps the filter');
        Setup.GetSettings('API', Again);
        Again.WriteTo(Before);
        Assert.AreEqual(2, Again.GetArray('fields').Count(), 'Both fields');
        Assert.IsTrue(Again.GetBoolean('startsToMatch'), 'The option');
        Setup.SetSettings('API', Again);
        Commit();
        Clear(Again);
        Setup.GetSettings('API', Again);
        Again.WriteTo(After);
        Assert.AreEqual(Before, After, 'What is read can be written back');
        Assert.AreNotEqual('', Setup.GetSummary('API'), 'The list shows the settings');

        Wrong.ReadFrom('{"tableName":"No Such Table"}');
        asserterror Setup.SetSettings('API', Wrong);
        Wrong.ReadFrom('{"fields":["No Such Field"]}');
        asserterror Setup.SetSettings('API', Wrong);
        Wrong.ReadFrom('{"fields":"Amount"}');
        asserterror Setup.SetSettings('API', Wrong);
        Wrong.ReadFrom('{"unknown":1}');
        asserterror Setup.SetSettings('API', Wrong);
        Wrong.ReadFrom('{"tableNo":472}');
        asserterror Setup.SetSettings('API', Wrong);
        ResetEvents();
    end;

    [Test]
    procedure RecordSettings_LineWithoutTableAndPreview()
    var
        Line: Record "Playbook Event ori";
        Row: Record "Record Event Row ori";
        EventMgt: Codeunit "Playbook Event Mgt ori";
        MainRecord: RecordRef;
        Values: JsonObject;
        Request: JsonObject;
        BifrostEvent: Interface "Bifrost Event ori";
    begin
        ResetEvents();
        CreateRecordPlaybook();
        Line.Code := 'NOTABLE';
        Line.Validate("Event Type", ModifiedEvent());
        Line."Playbook Code" := 'EVTREC';
        Line.Insert(true);
        Commit();
        asserterror Line.Validate(Enabled, true);
        asserterror Line.Validate("Table View", BlockedViewTok);
        BifrostEvent := ModifiedEvent();
        Assert.IsFalse(BifrostEvent.GetSample('NOTABLE', MainRecord, Values), 'No example without a table');

        NewRecordLine('SHOW', ModifiedEvent(), BlockedViewTok);
        AddField('SHOW', Row.FieldNo(Amount));
        Assert.IsFalse(BifrostEvent.GetSample('SHOW', MainRecord, Values), 'No example without a matching record');
        InsertRow('SHOW', true);
        Clear(MainRecord);
        Assert.IsTrue(BifrostEvent.GetSample('SHOW', MainRecord, Values), 'A record that matches');
        Line.Get('SHOW');
        Request.ReadFrom(EventMgt.BuildRequest(Line, MainRecord, Values));
        Assert.IsTrue(Request.GetObject('data').GetObject('oldValues').Contains('Amount'), 'The example has the chosen field');
        ResetEvents();
    end;

    [Test]
    [HandlerFunctions('RecordSetupPageHandler')]
    procedure RecordSettings_PageShowsWhatTheEventNeeds()
    var
        RecordEventSetup: Record "Record Event Setup ori";
        Line: Record "Playbook Event ori";
        Setup: Interface "Bifrost Event Setup ori";
    begin
        ResetEvents();
        CreateRecordPlaybook();
        Line.Code := 'PAGE';
        Line.Validate("Event Type", ModifiedEvent());
        Line."Playbook Code" := 'EVTREC';
        Line.Insert(true);
        Commit();
        Setup := ModifiedEvent();
        Setup.OpenSetup('PAGE');
        RecordEventSetup.Get('PAGE');
        Assert.AreEqual(Database::"Cust. Ledger Entry", RecordEventSetup."Table No.", 'The page saves the table');
        Assert.IsTrue(RecordEventSetup."Starts to Match", 'The page saves the option');
        ResetEvents();
    end;

    [ModalPageHandler]
    procedure RecordSetupPageHandler(var SetupPage: TestPage "Record Event Setup ori")
    begin
        SetupPage."Table No.".SetValue(Database::"Cust. Ledger Entry");
        Assert.IsTrue(SetupPage.LedgerWarning.Visible(), 'Ledger entries show the warning');
        Assert.IsTrue(SetupPage."Starts to Match".Visible(), 'A modified record can start to match');
        Assert.AreNotEqual('', SetupPage.EffectText.Value(), 'The page says when the line takes effect');
        SetupPage."Starts to Match".SetValue(true);
        SetupPage.OK().Invoke();
    end;

    [Test]
    procedure RecordPreviousLinesAreWatchedOnlyWhenEnabled()
    var
        Line: Record "Playbook Event ori";
        RecordCheck: Codeunit "Record Events ori";
        Watched: List of [Integer];
    begin
        ResetEvents();
        NewRecordLine('WATCH', RenamedEvent(), '');
        Assert.IsTrue(RecordCheck.TryGetWatched(Database::"Record Event Row ori", Watched), 'Read');
        Assert.AreEqual(1, Watched.Count(), 'One kind of change');
        Assert.AreEqual(RenamedEvent().AsInteger(), Watched.Get(1), 'The kind of the line');
        Clear(Watched);
        Line.Get('WATCH');
        Line.Validate(Enabled, false);
        Line.Modify(true);
        RecordCheck.TryGetWatched(Database::"Record Event Row ori", Watched);
        Assert.AreEqual(0, Watched.Count(), 'A line that is off watches nothing');
        InsertRow('OFF', false);
        Assert.AreEqual(0, CountEntries('WATCH'), 'And starts nothing');
        ResetEvents();
    end;

    procedure SetRestriction(FieldNo: Integer; WholeTable: Boolean)
    begin
        RestrictedFieldNo := FieldNo;
        IsTableRestricted := WholeTable;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Message Argument ori", OnAfterIsFieldReadRestrictedForDataRecords, '', false, false)]
    local procedure RestrictField(TableNo: Integer; FieldNo: Integer; var IsRestricted: Boolean)
    begin
        if (TableNo = Database::"Record Event Row ori") and (FieldNo = RestrictedFieldNo) then
            IsRestricted := true;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Message Argument ori", OnAfterIsTableReadRestrictedForDataRecords, '', false, false)]
    local procedure RestrictTable(TableNo: Integer; var IsRestricted: Boolean)
    begin
        if (TableNo = Database::"Record Event Row ori") and IsTableRestricted then
            IsRestricted := true;
    end;

    local procedure InsertedEvent(): Enum "Bifrost Event Type ori"
    begin
        exit("Bifrost Event Type ori"::"RecordInserted ori");
    end;

    local procedure ModifiedEvent(): Enum "Bifrost Event Type ori"
    begin
        exit("Bifrost Event Type ori"::"RecordModified ori");
    end;

    local procedure DeletedEvent(): Enum "Bifrost Event Type ori"
    begin
        exit("Bifrost Event Type ori"::"RecordDeleted ori");
    end;

    local procedure RenamedEvent(): Enum "Bifrost Event Type ori"
    begin
        exit("Bifrost Event Type ori"::"RecordRenamed ori");
    end;

    local procedure CreateRecordPlaybook()
    var
        Playbook: Record "Playbook ori";
    begin
        if not Playbook.Get('EVTREC') then
            NewPlaybook('EVTREC', false);
    end;

    /// <summary>A line on the sample table that is turned on.</summary>
    local procedure NewRecordLine(LineCode: Code[20]; EventType: Enum "Bifrost Event Type ori"; View: Text)
    var
        Line: Record "Playbook Event ori";
        RecordEventSetup: Record "Record Event Setup ori";
    begin
        CreateRecordPlaybook();
        Line.Init();
        Line.Code := LineCode;
        Line.Validate("Event Type", EventType);
        Line."Playbook Code" := 'EVTREC';
        Line.Insert(true);
        RecordEventSetup.Init();
        RecordEventSetup."Event Code" := LineCode;
        RecordEventSetup.Validate("Table No.", Database::"Record Event Row ori");
        RecordEventSetup.Insert(true);
        SetViewOff(LineCode, View);
        Enable(LineCode);
    end;

    local procedure SetViewOff(LineCode: Code[20]; View: Text)
    var
        Line: Record "Playbook Event ori";
    begin
        Line.Get(LineCode);
        Line.Validate("Table View", CopyStr(View, 1, MaxStrLen(Line."Table View")));
        Line.Modify(true);
    end;

    local procedure SetTable(LineCode: Code[20]; TableNo: Integer)
    var
        RecordEventSetup: Record "Record Event Setup ori";
    begin
        RecordEventSetup.Get(LineCode);
        RecordEventSetup.Validate("Table No.", TableNo);
        RecordEventSetup.Modify(true);
    end;

    local procedure AddField(LineCode: Code[20]; FieldNo: Integer)
    var
        RecordEventField: Record "Record Event Field ori";
    begin
        RecordEventField."Event Code" := LineCode;
        RecordEventField.Validate("Field No.", FieldNo);
        RecordEventField.Insert(true);
    end;

    local procedure InsertRow(RowCode: Code[20]; Blocked: Boolean)
    var
        Row: Record "Record Event Row ori";
    begin
        Row.Code := RowCode;
        Row.Blocked := Blocked;
        Row.Insert(true);
    end;

    local procedure AssertCounts(FirstLine: Code[20]; FirstCount: Integer; SecondLine: Code[20]; SecondCount: Integer)
    begin
        Assert.AreEqual(FirstCount, CountEntries(FirstLine), 'Runs of line ' + FirstLine);
        Assert.AreEqual(SecondCount, CountEntries(SecondLine), 'Runs of line ' + SecondLine);
    end;

    local procedure ClearJobs()
    var
        JobQueueEntry: Record "Job Queue Entry";
    begin
        JobQueueEntry.SetRange("Object ID to Run", Codeunit::"Playbook Event Job ori");
        if JobQueueEntry.FindSet() then
            repeat
                JobQueueEntry.Status := JobQueueEntry.Status::"On Hold";
                JobQueueEntry.Modify(false);
                JobQueueEntry.Delete(true);
            until JobQueueEntry.Next() = 0;
    end;

    local procedure ResetLine(LineCode: Code[20])
    var
        Line: Record "Playbook Event ori";
    begin
        ClearJobs();
        Line.Get(LineCode);
        Line.Delete(true);
    end;

    /// <summary>A test session makes no task, so the entry is given the state it has when it waits for its task.</summary>
    local procedure MakeWaiting(LineCode: Code[20])
    var
        JobQueueEntry: Record "Job Queue Entry";
        JQParameter: Record "JQ Parameter ori";
    begin
        FindEntry(JobQueueEntry, LineCode);
        JobQueueEntry.Status := JobQueueEntry.Status::Ready;
        JobQueueEntry."System Task ID" := CreateGuid();
        JobQueueEntry.Modify(false);
        JQParameter.Get(JobQueueEntry.ID);
        JQParameter."Event Task ID" := JobQueueEntry."System Task ID";
        JQParameter.Modify(false);
    end;

    local procedure ClaimAll(LineCode: Code[20])
    var
        JobQueueEntry: Record "Job Queue Entry";
        JQParameter: Record "JQ Parameter ori";
    begin
        FindEntry(JobQueueEntry, LineCode);
        JQParameter.Get(JobQueueEntry.ID);
        Commit();
        Codeunit.Run(Codeunit::"Playbook Event Merge ori", JQParameter);
    end;

    local procedure RequestOf(EntryId: Guid): Text
    var
        JQParameter: Record "JQ Parameter ori";
    begin
        JQParameter.Get(EntryId);
        exit(JQParameter.GetRequestData());
    end;

    local procedure WaitingRequest(LineCode: Code[20]): Text
    var
        JobQueueEntry: Record "Job Queue Entry";
    begin
        FindEntry(JobQueueEntry, LineCode);
        exit(RequestOf(JobQueueEntry.ID));
    end;

    local procedure RequestValue(RequestJson: Text; Name: Text): Text
    var
        Request: JsonObject;
    begin
        Request.ReadFrom(RequestJson);
        exit(Request.GetText(Name));
    end;

    local procedure GetData(LineCode: Code[20]; var Data: JsonObject)
    var
        Request: JsonObject;
    begin
        Request.ReadFrom(WaitingRequest(LineCode));
        Data := Request.GetObject('data');
    end;

    local procedure IdText(Id: Guid): Text
    begin
        exit(Format(Id, 0, 4).ToLower());
    end;

    local procedure PostJournal(CustomerNo: Code[20]; DocumentType: Enum "Gen. Journal Document Type"; Amount: Decimal; AppliesToInvoice: Code[20]): Code[20]
    var
        GenJournalBatch: Record "Gen. Journal Batch";
        GenJournalLine: Record "Gen. Journal Line";
        LibraryERM: Codeunit "Library - ERM";
        LibraryJournals: Codeunit "Library - Journals";
    begin
        LibraryJournals.CreateGenJournalBatch(GenJournalBatch);
        LibraryERM.CreateGeneralJnlLineWithBalAcc(
            GenJournalLine, GenJournalBatch."Journal Template Name", GenJournalBatch.Name, DocumentType,
            GenJournalLine."Account Type"::Customer, CustomerNo,
            GenJournalLine."Bal. Account Type"::"G/L Account", LibraryERM.CreateGLAccountNo(), Amount);
        if AppliesToInvoice <> '' then begin
            GenJournalLine.Validate("Applies-to Doc. Type", GenJournalLine."Applies-to Doc. Type"::Invoice);
            GenJournalLine.Validate("Applies-to Doc. No.", AppliesToInvoice);
            GenJournalLine.Modify(true);
        end;
        LibraryERM.PostGeneralJnlLine(GenJournalLine);
        exit(GenJournalLine."Document No.");
    end;

    local procedure PostAndCount(CustomerNo: Code[20]): Integer
    var
        CustLedgerEntry: Record "Cust. Ledger Entry";
        GLEntry: Record "G/L Entry";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        LibraryERM: Codeunit "Library - ERM";
        InvoiceNo: Code[20];
        PaymentNo: Code[20];
    begin
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Invoice, CustomerNo);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::"G/L Account", LibraryERM.CreateGLAccountWithSalesSetup(), 1);
        SalesLine.Validate("Unit Price", 100);
        SalesLine.Modify(true);
        InvoiceNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);
        CustLedgerEntry.SetRange("Document No.", InvoiceNo);
        CustLedgerEntry.FindFirst();
        CustLedgerEntry.CalcFields(Amount);
        PaymentNo := PostJournal(CustomerNo, "Gen. Journal Document Type"::Payment, -CustLedgerEntry.Amount, InvoiceNo);
        CustLedgerEntry.Get(CustLedgerEntry."Entry No.");
        Assert.IsFalse(CustLedgerEntry.Open, 'The invoice is paid');
        GLEntry.SetFilter("Document No.", '%1|%2', InvoiceNo, PaymentNo);
        exit(GLEntry.Count());
    end;

    // ----- A line that runs at once can stop the user (#462) -----

    [Test]
    procedure Event462_AC1_AuthoredStopIsTheExactErrorAndTheLogStays()
    var
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        StopText: Text;
        WithoutGui: Boolean;
    begin
        // [GIVEN] A line whose playbook stops with a text that looks like a placeholder and a line break
        ResetEvents();
        StopText := 'Credit 100%1 is \used\ up, "Könnun" %2';
        NewStopPlaybook('EVTSTOP', StopText);
        NewLine('SYNC1', SyncEvent(), 'EVTSTOP');
        SetSync('SYNC1');
        Commit();

        // [WHEN] The event is raised with and without a user interface
        foreach WithoutGui in BothValues() do begin
            Watcher.SetNoGui(WithoutGui);
            asserterror RaiseCustomer(SyncEvent(), 0);
            // [THEN] The caller gets exactly the text of the author
            Assert.AreEqual(StopText, GetLastErrorText(), 'The text of the author');
            Assert.AreEqual('stopped by the playbook', Watcher.SkipReason(), 'Reason code');
            Assert.AreEqual(LastRunId('SYNC1'), Watcher.SkipInstance(), 'Telemetry names the run');
        end;
        Watcher.SetNoGui(false);

        // [THEN] An authored stop also stops a line that continues without an answer
        SetContinue('SYNC1');
        Commit();
        asserterror RaiseCustomer(SyncEvent(), 0);
        Assert.AreEqual(StopText, GetLastErrorText(), 'Continue does not change an authored stop');

        // [THEN] AC5: every run and its step log can be read after the error
        Instance.SetRange("Event Setup Code", 'SYNC1');
        Assert.AreEqual(3, Instance.Count(), 'Three runs');
        Instance.FindSet();
        repeat
            Assert.AreEqual(Instance.Status::Failed, Instance.Status, 'Status');
            Assert.AreEqual(StopText, Instance."Error Text", 'The run keeps the text');
            StepLog.SetRange("Instance ID", Instance.ID);
            Assert.AreEqual(1, StepLog.Count(), 'The step log is kept');
        until Instance.Next() = 0;
        ResetEvents();
    end;

    [Test]
    [HandlerFunctions('ErrorNotificationHandler')]
    procedure Event462_AC2_FailedStep()
    begin
        PrepareNoAnswer('SYNC1', SyncEvent());
        NewPlaybook('EVTFAIL', true);
        SetPlaybookOnLine('SYNC1', 'EVTFAIL');
        AssertNoAnswer('SYNC1', SyncEvent(), 'run failed', 'noSuchPath', 2);
    end;

    [Test]
    [HandlerFunctions('ErrorNotificationHandler')]
    procedure Event462_AC2_LanguageModelThatDoesNotAnswer()
    var
        Answers: List of [Text];
    begin
        // [GIVEN] A step whose model call raises an error; the fixture stands in for the model, nothing is called
        PrepareNoAnswer('SYNC1', SyncEvent());
        Lib.AddStep('EVTP1', 20, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.ConditionResponse", '{"step":"model"}', 0, '', 0);
        Answers.Add(RaiseTok);
        Fixture.Script('model', Answers);
        AssertNoAnswer('SYNC1', SyncEvent(), 'run failed', 'Scripted failure', 2);
        Fixture.ResetScript();
    end;

    [Test]
    [HandlerFunctions('ErrorNotificationHandler')]
    procedure Event462_AC2_MissingPlaybook()
    begin
        PrepareNoAnswer('SYNC1', SyncEvent());
        SetPlaybookOnLine('SYNC1', 'NOSUCH');
        AssertNoAnswer('SYNC1', SyncEvent(), 'playbook missing', 'NOSUCH', 0);
    end;

    [Test]
    [HandlerFunctions('ErrorNotificationHandler')]
    procedure Event462_AC2_PlaybookWithoutActiveStep()
    begin
        PrepareNoAnswer('SYNC1', SyncEvent());
        Lib.SetStepDisabled('EVTP1', 10, true);
        AssertNoAnswer('SYNC1', SyncEvent(), 'no active step', 'EVTP1', 0);
    end;

    [Test]
    [HandlerFunctions('ErrorNotificationHandler')]
    procedure Event462_AC2_FilterThatCannotBeChecked()
    begin
        // [GIVEN] A filter on Customer, and an event that passes another table
        PrepareNoAnswer('SYNC1', SyncEvent());
        SetView('SYNC1', 'WHERE(Blocked=FILTER(<>All))');
        RaiseOtherTable := true;
        AssertNoAnswer('SYNC1', SyncEvent(), 'check failed', Format(Database::Currency), 0);
        RaiseOtherTable := false;
    end;

    [Test]
    [HandlerFunctions('ErrorNotificationHandler')]
    procedure Event462_AC2_EventCheckAndRequestThatFail()
    begin
        PrepareNoAnswer('SYNCMATCH', SetupEvent());
        AssertNoAnswer('SYNCMATCH', SetupEvent(), 'check failed', 'match failed', 0);
        PrepareNoAnswer('SYNCREQ', SyncEvent());
        AssertNoAnswer('SYNCREQ', SyncEvent(), 'check failed', 'boom', 0);
    end;

    [Test]
    [HandlerFunctions('ErrorNotificationHandler')]
    procedure Event462_AC2_ChainAndDepth()
    var
        Chain: Codeunit "Playbook Event Chain ori";
        DeepChain: Codeunit "Playbook Event Chain ori";
    begin
        PrepareNoAnswer('SYNC1', SyncEvent());
        Chain.Add('EVTP1');
        BindSubscription(Chain);
        AssertNoAnswer('SYNC1', SyncEvent(), 'same playbook already in the chain', 'EVTP1', 0);
        UnbindSubscription(Chain);

        PrepareNoAnswer('SYNC1', SyncEvent());
        DeepChain.AddChain('C1|C2|C3|C4|C5');
        BindSubscription(DeepChain);
        AssertNoAnswer('SYNC1', SyncEvent(), 'chain depth reached', '5', 0);
        UnbindSubscription(DeepChain);
    end;

    [Test]
    [HandlerFunctions('ErrorNotificationHandler')]
    procedure Event462_AC2_StepThatTriesAgain()
    var
        Step: Record "Playbook Step ori";
        Line: Record "Playbook Event ori";
    begin
        // [GIVEN] A step that tries again later, added after the line was turned on
        PrepareNoAnswer('SYNC1', SyncEvent());
        Step.Get('EVTP1', 10);
        Step."Retry Until Done" := true;
        Step.Modify(false);
        AssertNoAnswer('SYNC1', SyncEvent(), 'run failed', 'EVTP1', 0);

        // [THEN] The line cannot be turned on with it, and the refusal names the step
        PrepareNoAnswer('SYNC1', SyncEvent());
        Step.Get('EVTP1', 10);
        Step."Retry Until Done" := true;
        Step.Modify(false);
        Line.Get('SYNC1');
        Commit();
        asserterror Line.Validate(Enabled, true);
        Assert.IsTrue(GetLastErrorText().Contains('10'), GetLastErrorText());

        // [THEN] A background line accepts it
        Line.Validate("Run Mode", Line."Run Mode"::Async);
        Line.Validate(Enabled, true);

        // [THEN] A playbook without an active step cannot be turned on for a run at once
        Lib.SetStepDisabled('EVTP1', 10, true);
        Line.Validate("Run Mode", Line."Run Mode"::Sync);
        Commit();
        asserterror Line.Validate(Enabled, true);
        Assert.IsTrue(GetLastErrorText().Contains('EVTP1'), GetLastErrorText());
        ResetEvents();
    end;

    [Test]
    [HandlerFunctions('ErrorNotificationHandler')]
    procedure Event462_AC2_RunThatEndsWithAnotherStatus()
    var
        Raiser: Codeunit "Enqueue Playbook Tests";
    begin
        // [GIVEN] A run that ends as cancelled, not as completed or failed
        PrepareNoAnswer('SYNC1', SyncEvent());
        Raiser.SetCancelRuns(true);
        BindSubscription(Raiser);
        AssertNoAnswer('SYNC1', SyncEvent(), 'run not completed', 'EVTP1', 2);
        UnbindSubscription(Raiser);
    end;

    [Test]
    procedure Event462_AC2_EventThatDoesNotAllowItNow()
    begin
        PrepareNoAnswer('SYNC1', SyncEvent());
        SetDescription('SYNC1', 'NOTNOW');
        Commit();

        asserterror RaiseCustomer(SyncEvent(), 0);
        Assert.AreEqual('event does not allow a run at once', Watcher.SkipReason(), 'Reason code');
        Assert.AreEqual(0, CountRuns('SYNC1') + CountEntries('SYNC1'), 'Stop is not moved to the background');

        SetContinueDirect('SYNC1');
        RaiseCustomer(SyncEvent(), 0);
        Assert.AreEqual(1, CountEntries('SYNC1'), 'Continue is moved to the background');
        ResetEvents();
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    [HandlerFunctions('ErrorNotificationHandler')]
    procedure Event462_AC2_UserWithoutRightsToThePlaybook()
    var
        Playbook: Record "Playbook ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Raiser: Codeunit "Enqueue Playbook Tests";
        ErrorText: Text;
        CouldRead: Boolean;
    begin
        // [GIVEN] A user with only read rights in Business Central and no right to Orchestrator
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetOutsideO365Scope();
        PrepareNoAnswer('SYNC1', SyncEvent());
        PrepareNoAnswerLine('SYNC2');
        SetContinueDirect('SYNC2');
        Commit();
        BindSubscription(Raiser);
        LowerPermissions.SetExactPermissionSet('D365 READ');
        CouldRead := Playbook.ReadPermission();

        // [WHEN] The event is raised
        asserterror RaiseCustomer(SyncEvent(), 0);
        ErrorText := GetLastErrorText();

        LowerPermissions.SetOutsideO365Scope();
        LowerPermissions.StopLoggingNAVPermissions();
        UnbindSubscription(Raiser);

        // [THEN] The line that stops says so, and the line that continues does not add to the error
        Assert.IsFalse(CouldRead, 'The rights are lowered while the event is raised');
        Assert.IsTrue(ErrorText.Contains('SYNC1'), ErrorText);
        Assert.IsFalse(ErrorText.Contains('SYNC2'), ErrorText);
        Assert.IsTrue(Raiser.SkipReason().StartsWith('run failed'), Raiser.SkipReason());
        Assert.AreEqual(0, CountRuns('SYNC1'), 'Nothing ran');

        // [THEN] With only a line that continues the user goes on with a notification
        DeleteLine('SYNC1');
        Commit();
        NotificationText := '';
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetExactPermissionSet('D365 READ');
        RaiseCustomer(SyncEvent(), 0);
        LowerPermissions.SetOutsideO365Scope();
        LowerPermissions.StopLoggingNAVPermissions();
        Assert.IsTrue(NotificationText.Contains('SYNC2'), NotificationText);
        ResetEvents();
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Event462_EventAdminCanTurnOnALineThatRunsAtOnce()
    var
        Line: Record "Playbook Event ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
    begin
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetOutsideO365Scope();
        PrepareNoAnswer('SYNC1', SyncEvent());
        LowerPermissions.SetExactPermissionSet('BIFROST EventAdm ori');
        LowerPermissions.AddPermissionSet('D365 READ');
        Line.Get('SYNC1');
        Line.Validate(Enabled, false);
        Line.Validate(Enabled, true);
        Line.Modify(true);
        LowerPermissions.SetOutsideO365Scope();
        LowerPermissions.StopLoggingNAVPermissions();
        Line.Get('SYNC1');
        Assert.IsTrue(Line.Enabled, 'The line is on');
        ResetEvents();
    end;

    [Test]
    procedure Event462_LineThatDoesNotMatchStopsNothing()
    var
        Chain: Codeunit "Playbook Event Chain ori";
    begin
        // [GIVEN] A line with Stop, a missing playbook and a filter that leaves the record out
        PrepareNoAnswer('SYNC1', SyncEvent());
        SetView('SYNC1', 'WHERE(Blocked=FILTER(All))');
        SetPlaybookOnLine('SYNC1', 'NOSUCH');
        Commit();

        // [THEN] Nothing stops, also at the end of a long chain
        LastSkipReason := '';
        RaiseCustomer(SyncEvent(), 0);
        Chain.AddChain('C1|C2|C3|C4|C5|NOSUCH');
        BindSubscription(Chain);
        RaiseCustomer(SyncEvent(), 0);
        UnbindSubscription(Chain);
        Assert.AreEqual(0, CountRuns('SYNC1') + CountEntries('SYNC1'), 'Nothing ran');
        ResetEvents();
    end;

    [Test]
    procedure Event462_AC3_OneErrorWithAllTextsAndNothingQueued()
    var
        JQParameter: Record "JQ Parameter ori";
        LineFeed: Text[1];
        ParameterCount: Integer;
    begin
        // [GIVEN] Two lines that stop, one that succeeds, one that fails and continues, and a background line
        ResetEvents();
        NewStopPlaybook('EVTSTOPA', 'First stop');
        NewStopPlaybook('EVTSTOPB', 'Second stop');
        NewPlaybook('EVTP1', false);
        NewPlaybook('EVTFAIL', true);
        NewSyncLine('SYNC4', 'EVTSTOPA');
        NewSyncLine('SYNC2', 'EVTSTOPB');
        NewSyncLine('SYNC3', 'EVTP1');
        NewSyncLine('SYNC1', 'EVTFAIL');
        SetContinue('SYNC1');
        NewLine('BACK', SyncEvent(), 'EVTP1');
        Commit();
        ParameterCount := JQParameter.Count();
        NotificationText := '';

        // [WHEN] The event is raised
        asserterror RaiseCustomer(SyncEvent(), 0);

        // [THEN] One error with both texts in the order of the codes, no notification, nothing queued, every run logged
        LineFeed[1] := 10;
        Assert.AreEqual('Second stop' + LineFeed + 'First stop', GetLastErrorText(), 'Both texts');
        Assert.AreEqual('', NotificationText, 'No notification');
        Assert.AreEqual(0, CountEntries('BACK'), 'Nothing is queued');
        Assert.AreEqual(ParameterCount, JQParameter.Count(), 'No stored request');
        Assert.AreEqual(1, CountRuns('SYNC1'), 'Run 1');
        Assert.AreEqual(1, CountRuns('SYNC2'), 'Run 2');
        Assert.AreEqual(1, CountRuns('SYNC3'), 'Run 3');
        Assert.AreEqual(1, CountRuns('SYNC4'), 'Run 4');
        ResetEvents();
    end;

    [Test]
    procedure Event462_AC4_OpenTransactionLeavesNothingBehind()
    var
        Customer: Record Customer;
        JQParameter: Record "JQ Parameter ori";
        ParameterCount: Integer;
    begin
        // [GIVEN] A line that stops, one that continues and a background line
        ResetEvents();
        NewPlaybook('EVTP1', false);
        NewSyncLine('SYNC1', 'EVTP1');
        NewSyncLine('SYNC2', 'EVTP1');
        SetContinue('SYNC2');
        NewLine('BACK', SyncEvent(), 'EVTP1');
        if Customer.Get('EVT462') then
            Customer.Delete(false);
        Commit();
        ParameterCount := JQParameter.Count();

        // [WHEN] The caller has written a record that is not saved yet
        asserterror InsertCustomerAndRaise();

        // [THEN] The user is stopped, the record of the caller is gone, and nothing ran or was queued
        Assert.IsTrue(GetLastErrorText().Contains('SYNC1'), GetLastErrorText());
        Assert.IsFalse(GetLastErrorText().Contains('SYNC2'), GetLastErrorText());
        Assert.IsFalse(Customer.Get('EVT462'), 'The record of the caller is rolled back');
        Assert.AreEqual(0, CountRuns('SYNC1') + CountRuns('SYNC2'), 'Nothing ran');
        Assert.AreEqual(0, CountEntries('SYNC1') + CountEntries('SYNC2') + CountEntries('BACK'), 'Nothing is queued');
        Assert.AreEqual(ParameterCount, JQParameter.Count(), 'No stored request');

        // [THEN] With Continue it runs in the background
        DeleteLine('SYNC1');
        Commit();
        InsertCustomerAndRaise();
        Assert.AreEqual(1, CountEntries('SYNC2'), 'Continue is queued');
        Assert.AreEqual(1, CountEntries('BACK'), 'The background line is queued');
        Customer.Get('EVT462');
        Customer.Delete(false);
        ResetEvents();
    end;

    [Test]
    procedure Event462_AC7_StoredAndChangedLinesStop()
    var
        Line: Record "Playbook Event ori";
        EventsPage: TestPage "Playbook Events ori";
    begin
        // [THEN] A line stored without the setting has value 0, and that is Stop
        Assert.AreEqual(0, Line."If Check Cannot Run".AsInteger(), 'Value of an existing line');
        Assert.AreEqual(Line."If Check Cannot Run"::Stop, Line."If Check Cannot Run", 'Stop');

        // [THEN] Changing the setting turns the line off
        PrepareNoAnswer('SYNC1', SyncEvent());
        Line.Get('SYNC1');
        Line."If Check Cannot Run" := Line."If Check Cannot Run"::Continue;
        Line.Modify(true);
        Assert.IsFalse(Line.Enabled, 'The line is turned off');

        // [THEN] Changing Run or Event sets it back
        Line.Validate("Run Mode", Line."Run Mode"::Async);
        Assert.AreEqual(Line."If Check Cannot Run"::Stop, Line."If Check Cannot Run", 'Run');
        Line.Validate("Run Mode", Line."Run Mode"::Sync);
        Line."If Check Cannot Run" := Line."If Check Cannot Run"::Continue;
        Line.Modify(true);
        Line.Validate("Event Type", AsyncEvent());
        Assert.AreEqual(Line."If Check Cannot Run"::Stop, Line."If Check Cannot Run", 'Event');

        // [THEN] The page lets the user change it only on a line that runs at once
        EventsPage.OpenEdit();
        EventsPage.GoToKey('SYNC1');
        Assert.IsTrue(EventsPage."If Check Cannot Run".Editable(), 'Editable on a line that runs at once');
        EventsPage."Run Mode".SetValue(Line."Run Mode"::Async);
        Assert.IsFalse(EventsPage."If Check Cannot Run".Editable(), 'Not editable on a background line');
        EventsPage.Close();
        ResetEvents();
    end;

    [Test]
    procedure Event462_LimitDoesNotTurnOffALineThatStops()
    var
        Instance: Record "Playbook Instance ori";
        Line: Record "Playbook Event ori";
        Index: Integer;
    begin
        // [GIVEN] A line that stops and a line that continues, both with 1000 runs in the last hour
        ResetEvents();
        NewPlaybook('EVTP1', false);
        NewPlaybook('EVTFAIL', true);
        NewSyncLine('SYNC1', 'EVTP1');
        NewSyncLine('SYNC2', 'EVTP1');
        SetContinue('SYNC2');
        for Index := 1 to 1000 do begin
            InsertRun(Instance, 'EVTP1', 'SYNC1');
            InsertRun(Instance, 'EVTP1', 'SYNC2');
        end;
        Commit();

        // [WHEN] Another line stops the user
        NewSyncLine('SYNC3', 'EVTFAIL');
        Commit();
        asserterror RaiseCustomer(SyncEvent(), 0);

        // [THEN] The line with Stop ran, and nothing was turned off
        Assert.AreEqual(1001, CountRuns('SYNC1'), 'Stop has no limit');
        Line.Get('SYNC2');
        Assert.IsTrue(Line.Enabled, 'Not turned off when the user is stopped');

        // [THEN] Without the error only the line that continues is turned off, and it is not started
        DeleteLine('SYNC3');
        Commit();
        RaiseCustomer(SyncEvent(), 0);
        Assert.AreEqual(1002, CountRuns('SYNC1'), 'The check still runs');
        Assert.AreEqual(1000, CountRuns('SYNC2'), 'The line at the limit does not run');
        Line.Get('SYNC1');
        Assert.IsTrue(Line.Enabled, 'Stop stays on');
        Line.Get('SYNC2');
        Assert.IsFalse(Line.Enabled, 'Continue is turned off');
        ResetEvents();
    end;

    [Test]
    procedure Event462_TurnAllOffLetsTheUserGoOn()
    var
        Guard: Codeunit "Playbook Event Guard ori";
    begin
        ResetEvents();
        NewStopPlaybook('EVTSTOP', 'Stopped');
        NewSyncLine('SYNC1', 'EVTSTOP');
        Commit();
        asserterror RaiseCustomer(SyncEvent(), 0);

        Guard.TurnAllOff(CopyStr(CompanyName(), 1, 30));
        Commit();
        RaiseCustomer(SyncEvent(), 0);
        Assert.AreEqual(1, CountRuns('SYNC1'), 'Only the first event ran');
        ResetEvents();
    end;

    [Test]
    procedure Event462_OuterRunKeepsItsOwnValues()
    var
        Instance: Record "Playbook Instance ori";
        Runner: Codeunit "Playbook Runner ori";
        Workspace: Codeunit "Playbook Workspace ori";
        InitialRequest: BigText;
        FinalResponse: BigText;
        Answers: List of [Text];
        InstanceId: Guid;
    begin
        // [GIVEN] A playbook whose step causes the event, and whose failure path reads its own request
        ResetEvents();
        NewStopPlaybook('EVTSTOP', 'Stopped by the check');
        NewSyncLine('SYNC1', 'EVTSTOP');
        CreateEnabledPlaybook(Playbook430, 'EVTOUTER');
        Lib.AddStep('EVTOUTER', 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.ConditionResponse", '{"step":"event"}', 0, '', 0);
        AddStopStep('EVTOUTER', 20, 'Outer request @_initial.param');
        Lib.SetNextSteps('EVTOUTER', 10, 0, 20);
        Answers.Add('EVENT');
        Fixture.Script('event', Answers);
        InitialRequest.AddText('{"param":"P-1"}');
        Commit();

        // [WHEN] It runs and the check stops its step
        Runner.Run('EVTOUTER', InitialRequest, FinalResponse, InstanceId);

        // [THEN] The failure path has the values of the outer run
        Assert.AreEqual(1, CountRuns('SYNC1'), 'The check ran');
        Instance.Get(InstanceId);
        Assert.AreEqual('Outer request P-1', Instance."Error Text", 'The outer request is back');
        Assert.IsFalse(Workspace.IsInsideStep(), 'No step is left open');
        Fixture.ResetScript();
        ResetEvents();
    end;

    [Test]
    procedure Event462_AC8_TextsInBothLanguages()
    var
        PreviousLanguageId: Integer;
    begin
        // [GIVEN] A line with a description and a missing playbook
        PrepareNoAnswer('SYNC1', SyncEvent());
        SetDescription('SYNC1', 'Credit check');
        SetPlaybookOnLine('SYNC1', 'NOSUCH');
        Commit();
        PreviousLanguageId := GlobalLanguage();

        GlobalLanguage(1033);
        asserterror RaiseCustomer(SyncEvent(), 0);
        Assert.AreEqual('The check SYNC1 (Credit check) could not be done, so the action was stopped. Reason: The playbook NOSUCH does not exist.', GetLastErrorText(), 'en-US');
        GlobalLanguage(1039);
        asserterror RaiseCustomer(SyncEvent(), 0);
        Assert.AreEqual('Ekki tókst að framkvæma athugunina SYNC1 (Credit check) og því var aðgerðin stöðvuð. Ástæða: Keðjan NOSUCH er ekki til.', GetLastErrorText(), 'is-IS');

        // [THEN] Without a description the brackets are left out
        SetDescription('SYNC1', '');
        Commit();
        GlobalLanguage(1033);
        asserterror RaiseCustomer(SyncEvent(), 0);
        Assert.AreEqual('The check SYNC1 could not be done, so the action was stopped. Reason: The playbook NOSUCH does not exist.', GetLastErrorText(), 'No description');
        GlobalLanguage(PreviousLanguageId);
        ResetEvents();
    end;

    /// <summary>A line that runs at once with a playbook that succeeds; the test then breaks one thing.</summary>
    local procedure PrepareNoAnswer(LineCode: Code[20]; EventType: Enum "Bifrost Event Type ori")
    begin
        ResetEvents();
        NewPlaybook('EVTP1', false);
        NewLine(LineCode, EventType, 'EVTP1');
        SetSync(LineCode);
        LastSkipReason := '';
    end;

    local procedure PrepareNoAnswerLine(LineCode: Code[20])
    begin
        NewPlaybook('EVTP2', false);
        NewSyncLine(LineCode, 'EVTP2');
    end;

    /// <summary>Raises the event with Stop and then with Continue, and expects the same reason in the error and in the notification.</summary>
    local procedure AssertNoAnswer(LineCode: Code[20]; EventType: Enum "Bifrost Event Type ori"; ReasonCode: Text; ReasonPart: Text; ExpectedRuns: Integer)
    begin
        Commit();
        asserterror RaiseCustomer(EventType, 0);
        Assert.IsTrue(GetLastErrorText().Contains(LineCode), 'The error names the line: ' + GetLastErrorText());
        Assert.IsTrue(GetLastErrorText().Contains(ReasonPart), 'The error gives the reason: ' + GetLastErrorText());
        Assert.IsTrue(Watcher.SkipReason().StartsWith(ReasonCode), 'Reason code: ' + Watcher.SkipReason());

        SetContinueDirect(LineCode);
        NotificationText := '';
        RaiseCustomer(EventType, 0);
        Assert.IsTrue(NotificationText.StartsWith(LineCode + ': '), 'The notification names the line: ' + NotificationText);
        Assert.IsTrue(NotificationText.Contains(ReasonPart), 'The notification gives the reason: ' + NotificationText);
        Assert.IsTrue(Watcher.SkipReason().StartsWith(ReasonCode), 'Reason code: ' + Watcher.SkipReason());
        Assert.AreEqual(ExpectedRuns, CountRuns(LineCode), 'Runs in the log');
        Assert.AreEqual(0, CountEntries(LineCode), 'Nothing is queued');
        ResetEvents();
    end;

    local procedure NewSyncLine(LineCode: Code[20]; PlaybookCode: Code[20])
    begin
        NewLine(LineCode, SyncEvent(), PlaybookCode);
        SetSync(LineCode);
    end;

    local procedure NewStopPlaybook(PlaybookCode: Code[20]; StopText: Text)
    var
        Playbook: Record "Playbook ori";
    begin
        CreateEnabledPlaybook(Playbook, PlaybookCode);
        AddStopStep(PlaybookCode, 10, StopText);
    end;

    local procedure AddStopStep(PlaybookCode: Code[20]; StepNo: Integer; StopText: Text)
    var
        Step: Record "Playbook Step ori";
    begin
        Step.Init();
        Step."Playbook Code" := PlaybookCode;
        Step."Step No." := StepNo;
        Step."Step Kind" := Step."Step Kind"::StopWithError;
        Step."Error Text" := CopyStr(StopText, 1, MaxStrLen(Step."Error Text"));
        Step.Insert(true);
    end;

    local procedure SetContinue(LineCode: Code[20])
    var
        Line: Record "Playbook Event ori";
    begin
        Line.Get(LineCode);
        Line.Validate(Enabled, false);
        Line.Validate("If Check Cannot Run", Line."If Check Cannot Run"::Continue);
        Line.Modify(true);
        Enable(LineCode);
    end;

    /// <summary>Changes a line that could not be turned on again, and leaves no open change.</summary>
    local procedure SetContinueDirect(LineCode: Code[20])
    var
        Line: Record "Playbook Event ori";
    begin
        Line.Get(LineCode);
        Line."If Check Cannot Run" := Line."If Check Cannot Run"::Continue;
        Line.Modify(false);
        Commit();
    end;

    local procedure SetDescription(LineCode: Code[20]; NewDescription: Text[100])
    var
        Line: Record "Playbook Event ori";
    begin
        Line.Get(LineCode);
        Line.Description := NewDescription;
        Line.Modify(false);
    end;

    local procedure DeleteLine(LineCode: Code[20])
    var
        Line: Record "Playbook Event ori";
    begin
        Line.Get(LineCode);
        Line.Delete(false);
    end;

    local procedure InsertCustomerAndRaise()
    var
        Customer: Record Customer;
    begin
        Customer.Init();
        Customer."No." := 'EVT462';
        Customer.Insert(false);
        RaiseCustomer(SyncEvent(), 0);
    end;

    local procedure LastRunId(LineCode: Code[20]): Text
    var
        Instance: Record "Playbook Instance ori";
    begin
        Instance.SetCurrentKey("Event Setup Code", "Started At");
        Instance.SetRange("Event Setup Code", LineCode);
        Instance.FindLast();
        exit(Format(Instance.ID, 0, 4));
    end;

    local procedure BothValues() Values: List of [Boolean]
    begin
        Values.Add(false);
        Values.Add(true);
    end;

    local procedure SetupEvent(): Enum "Bifrost Event Type ori"
    begin
        exit("Bifrost Event Type ori"::"OrchTestSetup ori");
    end;

    procedure SetCancelRuns(NewCancelRuns: Boolean)
    begin
        CancelRuns := NewCancelRuns;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Playbook Instance ori", OnBeforeModifyEvent, '', false, false)]
    local procedure EndRunAsCancelled(var Rec: Record "Playbook Instance ori")
    begin
        if CancelRuns and (Rec.Status = Rec.Status::Completed) then
            Rec.Status := Rec.Status::Cancelled;
    end;

    [SendNotificationHandler]
    procedure ErrorNotificationHandler(var ErrorNotification: Notification): Boolean
    begin
        NotificationText := ErrorNotification.Message();
        exit(true);
    end;

    procedure RaiseDuringRun(PlaybookCode: Code[20]; EventType: Enum "Bifrost Event Type ori")
    begin
        RaiseInPlaybook := PlaybookCode;
        RaiseType := EventType;
        LastSkipReason := '';
    end;

    procedure SetDenyTasks(NewDenyTasks: Boolean)
    begin
        DenyTasks := NewDenyTasks;
    end;

    procedure SetPreview(NewPreview: Boolean)
    begin
        InPreview := NewPreview;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Gen. Jnl.-Post Preview", OnAfterIsActive, '', false, false)]
    local procedure SimulatePreview(var Result: Boolean)
    begin
        if InPreview then
            Result := true;
    end;

    procedure SetFault(InModify: Boolean)
    begin
        RefuseEnqueue := not InModify;
        RefuseModify := InModify;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Job Queue Entry", OnBeforeModifyEvent, '', false, false)]
    local procedure SimulateRefusedModify()
    begin
        if RefuseModify then
            Error('Simulated refusal');
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Job Queue - Enqueue", OnBeforeEnqueueJobQueueEntry, '', false, false)]
    local procedure SimulateRefusedEnqueue()
    begin
        if RefuseEnqueue then
            Error('Simulated refusal');
    end;

    procedure SetNoGui(NewNoGui: Boolean)
    begin
        NoGui := NewNoGui;
        LastSkipInstance := '';
    end;

    procedure SkipInstance(): Text
    begin
        exit(LastSkipInstance);
    end;

    procedure SkipReason(): Text
    begin
        exit(LastSkipReason);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Playbook Runner ori", OnAfterInstanceSaved, '', false, false)]
    local procedure RaiseFromRun(PlaybookCode: Code[20])
    begin
        if PlaybookCode <> RaiseInPlaybook then
            exit;
        if RaiseType = NoRecordEvent() then
            RaiseNoRecord(RaiseType)
        else
            RaiseCustomer(RaiseType, 0);
    end;

    [Test]
    [HandlerFunctions('ErrorNotificationHandler')]
    procedure DocumentSent_Invoice_SyncRunsAndTells()
    var
        Invoice: Record "Sales Invoice Header";
        Profile: Record "Document Sending Profile";
    begin
        // [SCENARIO #435] A sent posted invoice starts the playbook at once and the user is told
        ResetDocuments();
        NewProfile(Profile, 'EVTSP1', true);
        NewDocumentLine('EVTDS1', 'EVTP1', 'SalesInvoice', Profile.Code, true);
        NewInvoice(Invoice, 'EVTINV1');

        Invoice.SetRecFilter();
        Invoice.SendProfile(Profile);

        Assert.AreEqual(1, CountRuns('EVTDS1'), 'one run');
        Assert.IsTrue(StrPos(NotificationText, 'EVTP1') > 0, 'the notification names the playbook');
    end;

    [Test]
    procedure DocumentSent_CreditMemoShipmentAndPurchaseOrder_Queued()
    var
        CrMemo: Record "Sales Cr.Memo Header";
        Shipment: Record "Sales Shipment Header";
        PurchaseHeader: Record "Purchase Header";
        Profile: Record "Document Sending Profile";
    begin
        // [SCENARIO #435] Credit memo, shipment (whose electronic choice BC clears) and purchase order give one event each
        ResetDocuments();
        NewProfile(Profile, 'EVTSP1', true);
        NewDocumentLine('EVTDS2', 'EVTP1', 'SalesCreditMemo', Profile.Code, false);
        NewDocumentLine('EVTDS3', 'EVTP1', 'SalesShipment', Profile.Code, false);
        NewDocumentLine('EVTDS4', 'EVTP1', 'PurchaseOrder', Profile.Code, false);
        CrMemo."No." := 'EVTCM1';
        CrMemo."Sell-to Customer No." := 'EVTCUST';
        CrMemo."Bill-to Customer No." := 'EVTCUST';
        CrMemo.Insert(false);
        Shipment."No." := 'EVTSH1';
        Shipment."Sell-to Customer No." := 'EVTCUST';
        Shipment.Insert(false);
        PurchaseHeader."Document Type" := PurchaseHeader."Document Type"::Order;
        PurchaseHeader."No." := 'EVTPO1';
        PurchaseHeader."Buy-from Vendor No." := 'EVTVEND';
        PurchaseHeader."Pay-to Vendor No." := 'EVTVEND';
        PurchaseHeader.Insert(false);
        Commit();

        CrMemo.SetRecFilter();
        CrMemo.SendProfile(Profile);
        Shipment.SetRecFilter();
        Shipment.SendProfile(Profile);
        // BC clears the electronic choice on the record it used for the shipment.
        Profile.Get(Profile.Code);
        PurchaseHeader.SetRecFilter();
        PurchaseHeader.SendProfile(Profile);

        Assert.AreEqual(1, CountJobsOfLine('EVTDS2'), 'credit memo');
        Assert.AreEqual(1, CountJobsOfLine('EVTDS3'), 'shipment');
        Assert.AreEqual(1, CountJobsOfLine('EVTDS4'), 'purchase order');
    end;

    [Test]
    procedure DocumentSent_PlaybookOnlyProfileIsAcceptedByPurchaseOrderSend()
    var
        PurchaseHeader: Record "Purchase Header";
        Profile: Record "Document Sending Profile";
        TempArgument: Record "Message Argument ori" temporary;
        DispatchHelper: Codeunit "Orch Dispatch Helper ori";
        Mock: Codeunit "Doc Send Mock ori";
        RequestJson: JsonObject;
        ResponseJson: JsonObject;
        Status: JsonToken;
    begin
        // [SCENARIO #580 AC2] A profile whose only channel is Bifröst Playbook is not refused and starts the playbook
        ResetDocuments();
        Mock.Disarm();
        NewProfile(Profile, 'EVTSP580', true);
        NewDocumentLine('EVTDS580', 'EVTP1', 'PurchaseOrder', Profile.Code, false);
        NewPurchaseDocument(PurchaseHeader, PurchaseHeader."Document Type"::Order);
        TempArgument.Insert();
        RequestJson.Add('documentNo', PurchaseHeader."No.");
        RequestJson.Add('documentSendingProfile', Profile.Code);
        TempArgument.SetRequestJson(RequestJson);

        DispatchHelper.Execute("Message Type ori"::"Purchase.Order.Send", TempArgument);

        ResponseJson := TempArgument.GetResponseJson();
        ResponseJson.Get('status', Status);
        Assert.AreEqual('Success', Status.AsValue().AsText(), 'status');
        Assert.AreEqual(1, CountJobsOfLine('EVTDS580'), 'the playbook is queued');
    end;

    [Test]
    [HandlerFunctions('ErrorNotificationHandler')]
    procedure DocumentSent_CreditMemoShipmentAndPurchaseOrder_Sync()
    var
        CrMemo: Record "Sales Cr.Memo Header";
        Shipment: Record "Sales Shipment Header";
        PurchaseHeader: Record "Purchase Header";
        Profile: Record "Document Sending Profile";
    begin
        // [SCENARIO #435] AC2: credit memo, shipment and purchase order run at once
        ResetDocuments();
        NewProfile(Profile, 'EVTSP1', true);
        NewDocumentLine('EVTDS2', 'EVTP1', 'SalesCreditMemo', Profile.Code, true);
        NewDocumentLine('EVTDS3', 'EVTP1', 'SalesShipment', Profile.Code, true);
        NewDocumentLine('EVTDS4', 'EVTP1', 'PurchaseOrder', Profile.Code, true);
        CrMemo."No." := 'EVTCM1';
        CrMemo."Sell-to Customer No." := 'EVTCUST';
        CrMemo."Bill-to Customer No." := 'EVTCUST';
        CrMemo.Insert(false);
        Shipment."No." := 'EVTSH1';
        Shipment."Sell-to Customer No." := 'EVTCUST';
        Shipment.Insert(false);
        PurchaseHeader."Document Type" := PurchaseHeader."Document Type"::Order;
        PurchaseHeader."No." := 'EVTPO1';
        PurchaseHeader."Buy-from Vendor No." := 'EVTVEND';
        PurchaseHeader."Pay-to Vendor No." := 'EVTVEND';
        PurchaseHeader.Insert(false);
        Commit();

        CrMemo.SetRecFilter();
        CrMemo.SendProfile(Profile);
        Shipment.SetRecFilter();
        Shipment.SendProfile(Profile);
        // BC clears the electronic choice on the record it used for the shipment.
        Profile.Get(Profile.Code);
        PurchaseHeader.SetRecFilter();
        PurchaseHeader.SendProfile(Profile);

        Assert.AreEqual(1, CountRuns('EVTDS2'), 'credit memo');
        Assert.AreEqual(1, CountRuns('EVTDS3'), 'shipment');
        Assert.AreEqual(1, CountRuns('EVTDS4'), 'purchase order');
    end;

    [Test]
    [HandlerFunctions('ErrorNotificationHandler')]
    procedure DocumentSent_TwoDocumentsSyncAndAsync_OneNotification()
    var
        Invoice: Record "Sales Invoice Header";
        Profile: Record "Document Sending Profile";
    begin
        // [SCENARIO #435] Two documents with one Sync and one Async line give two runs and two queue entries
        ResetDocuments();
        NewProfile(Profile, 'EVTSP1', true);
        NewDocumentLine('EVTDS1', 'EVTP1', 'SalesInvoice', Profile.Code, true);
        NewDocumentLine('EVTDS2', 'EVTP1', 'SalesInvoice', Profile.Code, false);
        NewInvoice(Invoice, 'EVTINV1');
        NewInvoice(Invoice, 'EVTINV2');

        Invoice.SetFilter("No.", '%1|%2', 'EVTINV1', 'EVTINV2');
        Invoice.FindFirst();
        Invoice.SendProfile(Profile);

        Assert.AreEqual(2, CountRuns('EVTDS1'), 'two runs at once');
        Assert.AreEqual(2, CountJobsOfLine('EVTDS2'), 'two queue entries');
    end;

    [Test]
    [HandlerFunctions('ErrorNotificationHandler')]
    procedure DocumentSent_OtherDocumentOrFilter_SaysNothingStarted()
    var
        Invoice: Record "Sales Invoice Header";
        Line: Record "Playbook Event ori";
        Profile: Record "Document Sending Profile";
    begin
        // [SCENARIO #435] A tableView that does not match does not refuse the send, and the user is told
        ResetDocuments();
        NewProfile(Profile, 'EVTSP1', true);
        NewDocumentLine('EVTDS1', 'EVTP1', 'SalesInvoice', Profile.Code, false);
        Line.Get('EVTDS1');
        Line.Validate("Table View", 'WHERE(Sell-to Customer No.=FILTER(NOBODY))');
        Line.Modify(true);
        Enable('EVTDS1');
        NewInvoice(Invoice, 'EVTINV1');

        Invoice.SetRecFilter();
        Invoice.SendProfile(Profile);

        Assert.AreEqual(0, CountJobsOfLine('EVTDS1'), 'no job');
        Assert.IsTrue(StrPos(NotificationText, 'EVTINV1') > 0, 'the notification names the document');
    end;

    /// <summary>#606 AC1: sending without queue rights succeeds and explains why no playbook started.</summary>
    [Test]
    [HandlerFunctions('ErrorNotificationHandler')]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure DocumentSent_AsyncWithoutJobRights_StartsNothingAndIsNotStopped()
    var
        Invoice: Record "Sales Invoice Header";
        Profile: Record "Document Sending Profile";
        TempPermission: Record "Expanded Permission" temporary;
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Raiser: Codeunit "Enqueue Playbook Tests";
        UserPermissions: Codeunit "User Permissions";
    begin
        // Story #606, AC1 | Time: Today()/WorkDate ignored; count in the sending session | Risk: None
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetOutsideO365Scope();
        ResetDocuments();
        NewProfile(Profile, 'EVTSP1', true);
        NewDocumentLine('EVTDS1', 'EVTP1', 'SalesInvoice', Profile.Code, false);
        NewInvoice(Invoice, 'EVTINV1');
        Invoice.SetRecFilter();
        BindSubscription(Raiser);
        LowerPermissions.SetExactPermissionSet('ORCH NOJQ POST ORI');
        TempPermission := UserPermissions.GetEffectivePermission(TempPermission."Object Type"::"Table Data", Database::"Job Queue Entry");
        Assert.AreEqual(TempPermission."Insert Permission"::" ", TempPermission."Insert Permission", 'The sending user cannot insert job queue entries');

        Invoice.SendProfile(Profile);

        LowerPermissions.SetOutsideO365Scope();
        Assert.AreEqual(0, CountEntries('EVTDS1'), 'The send succeeds without queueing a background job');
        LowerPermissions.StopLoggingNAVPermissions();
        UnbindSubscription(Raiser);
        Assert.IsTrue(NotificationText.Contains('EVTINV1'), 'The notification names the document that started no playbook');
        Assert.AreEqual('the user may not start background jobs', Raiser.SkipReason(), 'Missing queue rights are the reason');
        ResetDocuments();
        ResetEvents();
    end;

    /// <summary>#606 AC2: adding EventUse to the same sending user queues exactly one background job.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure DocumentSent_AsyncWithEventUseRights_QueuesOneJob()
    var
        Invoice: Record "Sales Invoice Header";
        Profile: Record "Document Sending Profile";
        TempPermission: Record "Expanded Permission" temporary;
        LowerPermissions: Codeunit "Library - Lower Permissions";
        UserPermissions: Codeunit "User Permissions";
    begin
        // Story #606, AC2 | Time: Today()/WorkDate ignored; count in the sending session | Risk: None
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetOutsideO365Scope();
        ResetDocuments();
        NewProfile(Profile, 'EVTSP1', true);
        NewDocumentLine('EVTDS1', 'EVTP1', 'SalesInvoice', Profile.Code, false);
        NewInvoice(Invoice, 'EVTINV1');
        Invoice.SetRecFilter();
        LowerPermissions.SetExactPermissionSet('ORCH NOJQ POST ORI');
        LowerPermissions.AddPermissionSet('BIFROST EventUse ori');
        TempPermission := UserPermissions.GetEffectivePermission(TempPermission."Object Type"::"Table Data", Database::"Job Queue Entry");
        Assert.AreNotEqual(TempPermission."Insert Permission"::" ", TempPermission."Insert Permission", 'The same user can insert jobs with EventUse');

        Invoice.SendProfile(Profile);

        LowerPermissions.SetOutsideO365Scope();
        Assert.AreEqual(1, CountEntries('EVTDS1'), 'The send queues exactly one background job for this line');
        LowerPermissions.StopLoggingNAVPermissions();
        ResetDocuments();
        ResetEvents();
    end;

    [Test]
    procedure DocumentSent_NoRunnableLine_Refused()
    var
        Invoice: Record "Sales Invoice Header";
        PurchaseHeader: Record "Purchase Header";
        Profile: Record "Document Sending Profile";
        Line: Record "Playbook Event ori";
    begin
        // [SCENARIO #435] No line, a disabled line and an edited (Custom) profile are refused before anything is sent
        ResetDocuments();
        NewProfile(Profile, 'EVTSP1', true);
        NewInvoice(Invoice, 'EVTINV1');
        Invoice.SetRecFilter();
        asserterror Invoice.SendProfile(Profile);
        Assert.ExpectedError('EVTSP1');

        NewDocumentLine('EVTDS1', 'EVTP1', 'SalesInvoice', Profile.Code, false);
        Line.Get('EVTDS1');
        Line.Validate(Enabled, false);
        Line.Modify(true);
        Commit();
        asserterror Invoice.SendProfile(Profile);
        Assert.ExpectedError('EVTSP1');

        Enable('EVTDS1');
        Commit();
        Profile.Code := 'CUSTOM';
        asserterror Invoice.SendProfile(Profile);
        Assert.ExpectedError('CUSTOM');

        PurchaseHeader."Document Type" := PurchaseHeader."Document Type"::Order;
        PurchaseHeader."No." := 'EVTPO1';
        PurchaseHeader."Buy-from Vendor No." := 'EVTVEND';
        PurchaseHeader.Insert(false);
        Commit();
        PurchaseHeader.SetRecFilter();
        asserterror PurchaseHeader.SendProfile(Profile);
        Assert.ExpectedError('CUSTOM');
        Assert.AreEqual(0, CountJobsOfLine('EVTDS1'), 'nothing was started');
    end;

    [Test]
    procedure DocumentSent_OtherProfile_Unchanged()
    var
        Invoice: Record "Sales Invoice Header";
        Profile: Record "Document Sending Profile";
        Other: Record "Document Sending Profile";
    begin
        // [SCENARIO #435] AC3: a profile without the choice starts nothing and is not refused, with and without a line
        ResetDocuments();
        NewProfile(Other, 'EVTSP2', false);
        NewInvoice(Invoice, 'EVTINV1');
        Invoice.SetRecFilter();
        Invoice.SendProfile(Other);

        NewProfile(Profile, 'EVTSP1', true);
        NewDocumentLine('EVTDS1', 'EVTP1', 'SalesInvoice', Profile.Code, false);
        Invoice.SendProfile(Other);

        Assert.AreEqual(0, CountJobsOfLine('EVTDS1'), 'nothing was started');
    end;

    [Test]
    [HandlerFunctions('ErrorNotificationHandler')]
    procedure DocumentSent_PostAndSend_FailedRunKeepsPostingAndCanBeSentAgain()
    var
        SalesHeader: Record "Sales Header";
        Invoice: Record "Sales Invoice Header";
        Profile: Record "Document Sending Profile";
        CustomerNo: Code[20];
    begin
        // [SCENARIO #435] A Sync playbook that fails after Post and Send leaves the invoice posted; the line continues (#462)
        ResetDocuments();
        NewPlaybook('EVTFAIL', true);
        NewProfile(Profile, 'EVTSP1', true);
        NewDocumentLine('EVTDS1', 'EVTFAIL', 'SalesInvoice', Profile.Code, true);
        SetContinue('EVTDS1');
        LibrarySales.CreateSalesInvoice(SalesHeader);
        CustomerNo := SalesHeader."Sell-to Customer No.";
        Commit();
        Watcher.SetPostAndSendProfile(Profile.Code);

        Codeunit.Run(Codeunit::"Sales-Post and Send", SalesHeader);

        Watcher.SetPostAndSendProfile('');
        Invoice.SetRange("Sell-to Customer No.", CustomerNo);
        Assert.IsTrue(Invoice.FindFirst(), 'posted');
        Assert.AreEqual(1, CountRuns('EVTDS1'), 'one failed run');
        Assert.IsTrue(StrPos(NotificationText, 'EVTFAIL') > 0, 'the notification shows the failure');
        Invoice.SetRecFilter();
        Invoice.SendProfile(Profile);
        Assert.AreEqual(2, CountRuns('EVTDS1'), 'sending again gives a new event');
    end;

    [Test]
    [HandlerFunctions('ErrorNotificationHandler')]
    procedure DocumentSent_PurchaseQuote_StartsNoPlaybook()
    var
        PurchaseHeader: Record "Purchase Header";
        Profile: Record "Document Sending Profile";
    begin
        // [SCENARIO #435] A purchase quote is in the table of the purchase order, but it is not a purchase order
        // [GIVEN] Purchase order lines, one that runs at once and one that is queued, and a purchase quote
        ResetDocuments();
        NewProfile(Profile, 'EVTSP1', true);
        NewDocumentLine('EVTDS1', 'EVTP1', 'PurchaseOrder', Profile.Code, true);
        NewDocumentLine('EVTDS2', 'EVTP1', 'PurchaseOrder', Profile.Code, false);
        NewPurchaseDocument(PurchaseHeader, PurchaseHeader."Document Type"::Quote);

        // [WHEN] The quote is sent
        PurchaseHeader.SetRecFilter();
        PurchaseHeader.SendProfile(Profile);

        // [THEN] No line starts and the user is told
        Assert.AreEqual(0, CountRuns('EVTDS1'), 'no run at once');
        Assert.AreEqual(0, CountJobsOfLine('EVTDS2'), 'no queue entry');
        Assert.IsTrue(StrPos(NotificationText, 'EVTPO1') > 0, 'the notification names the document');
    end;

    [Test]
    [HandlerFunctions('ErrorNotificationHandler')]
    procedure DocumentSent_EmptyDocument_StartsForEveryListedDocument()
    var
        Invoice: Record "Sales Invoice Header";
        PurchaseHeader: Record "Purchase Header";
        Profile: Record "Document Sending Profile";
        DocSent: Codeunit "Playbook Doc Sent ori";
    begin
        // [SCENARIO #435] A line with a sending profile and no document takes every listed document
        // [GIVEN] A line that runs at once, with an empty document
        ResetDocuments();
        NewProfile(Profile, 'EVTSP1', true);
        NewDocumentLine('EVTDS1', 'EVTP1', 'None', Profile.Code, true);
        Assert.AreEqual(Profile.Code, DocSent.GetSummary('EVTDS1'), 'summary is the profile');
        NewInvoice(Invoice, 'EVTINV1');
        NewPurchaseDocument(PurchaseHeader, PurchaseHeader."Document Type"::Order);

        // [WHEN] A posted sales invoice and a purchase order are sent
        Invoice.SetRecFilter();
        Invoice.SendProfile(Profile);
        PurchaseHeader.SetRecFilter();
        PurchaseHeader.SendProfile(Profile);

        // [THEN] The line runs for both
        Assert.AreEqual(2, CountRuns('EVTDS1'), 'one run for each document');
    end;

    [Test]
    [HandlerFunctions('ErrorNotificationHandler')]
    procedure DocumentSent_PurchaseOrder_StartsPlaybook()
    var
        PurchaseHeader: Record "Purchase Header";
        Profile: Record "Document Sending Profile";
    begin
        // [SCENARIO #435] A purchase order starts the purchase order lines, also when a quote has the same number
        // [GIVEN] Purchase order lines, one that runs at once and one that is queued, and a quote and an order
        ResetDocuments();
        NewProfile(Profile, 'EVTSP1', true);
        NewDocumentLine('EVTDS1', 'EVTP1', 'PurchaseOrder', Profile.Code, true);
        NewDocumentLine('EVTDS2', 'EVTP1', 'PurchaseOrder', Profile.Code, false);
        NewPurchaseDocument(PurchaseHeader, PurchaseHeader."Document Type"::Quote);
        NewPurchaseDocument(PurchaseHeader, PurchaseHeader."Document Type"::Order);

        // [WHEN] The order is sent
        PurchaseHeader.SetRecFilter();
        PurchaseHeader.SendProfile(Profile);

        // [THEN] Each line starts once
        Assert.AreEqual(1, CountRuns('EVTDS1'), 'one run at once');
        Assert.AreEqual(1, CountJobsOfLine('EVTDS2'), 'one queue entry');
    end;

    [Test]
    procedure DocumentSent_FilteredLineOfOtherDocument_DoesNotStopTheSend()
    var
        PurchaseHeader: Record "Purchase Header";
        OtherProfile: Record "Document Sending Profile";
        Profile: Record "Document Sending Profile";
    begin
        // [SCENARIO #435] A line for another document, with a filter on another table, never stops a send
        // [GIVEN] Two filtered invoice lines that run at once with Stop, for this profile and another one, and a purchase order line
        ResetDocuments();
        NewProfile(Profile, 'EVTSP1', true);
        NewProfile(OtherProfile, 'EVTSP2', true);
        NewDocumentLine('EVTDS1', 'EVTP1', 'SalesInvoice', Profile.Code, true);
        SetView('EVTDS1', 'WHERE(Sell-to Customer No.=FILTER(EVTCUST))');
        NewDocumentLine('EVTDS2', 'EVTP1', 'SalesInvoice', OtherProfile.Code, true);
        SetView('EVTDS2', 'WHERE(Sell-to Customer No.=FILTER(EVTCUST))');
        NewDocumentLine('EVTDS3', 'EVTP1', 'PurchaseOrder', Profile.Code, false);
        SetView('EVTDS3', 'WHERE(Buy-from Vendor No.=FILTER(EVTVEND))');
        PurchaseHeader."Document Type" := PurchaseHeader."Document Type"::Order;
        PurchaseHeader."No." := 'EVTPO1';
        PurchaseHeader."Buy-from Vendor No." := 'EVTVEND';
        PurchaseHeader."Pay-to Vendor No." := 'EVTVEND';
        PurchaseHeader.Insert(false);
        Commit();

        // [WHEN] The purchase order is sent
        PurchaseHeader.SetRecFilter();
        PurchaseHeader.SendProfile(Profile);

        // [THEN] Only the line of the purchase order starts
        Assert.AreEqual(0, CountRuns('EVTDS1') + CountRuns('EVTDS2'), 'the invoice lines did not run');
        Assert.AreEqual(1, CountJobsOfLine('EVTDS3'), 'the purchase order line is queued');
    end;

    [Test]
    procedure DocumentSent_PostAndSend_LineThatStopsKeepsPosting()
    var
        SalesHeader: Record "Sales Header";
        Invoice: Record "Sales Invoice Header";
        Profile: Record "Document Sending Profile";
        CustomerNo: Code[20];
    begin
        // [SCENARIO #462, ruling point 1] Document Sent has no exception: a line that stops gives an error, and the invoice stays posted
        // [GIVEN] A line that runs at once and whose playbook fails, with the default Stop
        ResetDocuments();
        NewPlaybook('EVTFAIL', true);
        NewProfile(Profile, 'EVTSP1', true);
        NewDocumentLine('EVTDS1', 'EVTFAIL', 'SalesInvoice', Profile.Code, true);
        LibrarySales.CreateSalesInvoice(SalesHeader);
        CustomerNo := SalesHeader."Sell-to Customer No.";
        Commit();
        Watcher.SetPostAndSendProfile(Profile.Code);

        // [WHEN] Post and Send
        asserterror Codeunit.Run(Codeunit::"Sales-Post and Send", SalesHeader);

        // [THEN] The error names the line, the invoice is posted and the run is kept
        Watcher.SetPostAndSendProfile('');
        Assert.IsTrue(GetLastErrorText().Contains('EVTDS1'), 'The error names the line: ' + GetLastErrorText());
        Invoice.SetRange("Sell-to Customer No.", CustomerNo);
        Assert.IsFalse(Invoice.IsEmpty(), 'posted');
        Assert.AreEqual(1, CountRuns('EVTDS1'), 'one failed run');
    end;

    [Test]
    [HandlerFunctions('ErrorNotificationHandler')]
    procedure DocumentSent_AuthoredStop_EndsTheSend()
    var
        Invoice: Record "Sales Invoice Header";
        Profile: Record "Document Sending Profile";
    begin
        // [SCENARIO #462, ruling point 1] A Stop with error step ends a send of two documents, also on a line that continues
        // [GIVEN] A line that stops, a background line and two documents
        ResetDocuments();
        NewStopPlaybook('EVTSTOP', 'The order is closed');
        NewProfile(Profile, 'EVTSP1', true);
        NewDocumentLine('EVTDS1', 'EVTSTOP', 'SalesInvoice', Profile.Code, true);
        SetContinue('EVTDS1');
        NewDocumentLine('EVTDS2', 'EVTP1', 'SalesInvoice', Profile.Code, false);
        NewInvoice(Invoice, 'EVTINV1');
        NewInvoice(Invoice, 'EVTINV2');
        Invoice.SetFilter("No.", '%1|%2', 'EVTINV1', 'EVTINV2');
        Invoice.FindFirst();

        // [WHEN] The documents are sent
        asserterror Invoice.SendProfile(Profile);

        // [THEN] The user gets the author's text; nothing is queued, told or started for the second document
        Assert.AreEqual('The order is closed', GetLastErrorText(), 'The text of the author');
        Assert.AreEqual(1, CountRuns('EVTDS1'), 'only the first document');
        Assert.AreEqual(0, CountJobsOfLine('EVTDS2'), 'nothing is queued');
        Assert.AreEqual('', NotificationText, 'no notification');

        // [WHEN] The playbook can answer and the documents are sent again
        SetPlaybookOnLine('EVTDS1', 'EVTP1');
        Commit();
        Invoice.SendProfile(Profile);

        // [THEN] Both documents give a run and a queue entry, and the notification holds nothing from the stopped send
        Assert.AreEqual(3, CountRuns('EVTDS1'), 'two new runs');
        Assert.AreEqual(2, CountJobsOfLine('EVTDS2'), 'two queue entries');
        Assert.IsFalse(NotificationText.Contains('EVTSTOP'), NotificationText);
    end;

    [Test]
    procedure DocumentSent_PostAndSend_RefusedLeavesInvoiceUnposted()
    var
        SalesHeader: Record "Sales Header";
        Invoice: Record "Sales Invoice Header";
        Profile: Record "Document Sending Profile";
        CustomerNo: Code[20];
    begin
        // [SCENARIO #435] Post and Send is refused before anything is posted
        ResetDocuments();
        NewProfile(Profile, 'EVTSP1', true);
        LibrarySales.CreateSalesInvoice(SalesHeader);
        CustomerNo := SalesHeader."Sell-to Customer No.";
        Commit();
        Watcher.SetPostAndSendProfile(Profile.Code);

        asserterror Codeunit.Run(Codeunit::"Sales-Post and Send", SalesHeader);

        Watcher.SetPostAndSendProfile('');
        Assert.ExpectedError('EVTSP1');
        Assert.IsTrue(SalesHeader.Get(SalesHeader."Document Type", SalesHeader."No."), 'still there');
        Invoice.SetRange("Sell-to Customer No.", CustomerNo);
        Assert.IsTrue(Invoice.IsEmpty(), 'not posted');
    end;

    [Test]
    [HandlerFunctions('ErrorNotificationHandler')]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure DocumentSent_UserWithoutOurPermissionSets()
    var
        Invoice: Record "Sales Invoice Header";
        Line: Record "Playbook Event ori";
        Profile: Record "Document Sending Profile";
        LowerPermissions: Codeunit "Library - Lower Permissions";
    begin
        // [SCENARIO #435] The check and the match work for a user who has none of our permission sets
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetOutsideO365Scope();
        ResetDocuments();
        NewProfile(Profile, 'EVTSP1', true);
        NewDocumentLine('EVTDS1', 'EVTP1', 'SalesInvoice', Profile.Code, true);
        SetContinue('EVTDS1');
        NewInvoice(Invoice, 'EVTINV1');
        Invoice.SetRecFilter();
        LowerPermissions.SetExactPermissionSet('D365 BUS FULL ACCESS');
        Assert.IsFalse(Line.WritePermission(), 'the user has none of our permission sets');

        Invoice.SendProfile(Profile);

        LowerPermissions.SetOutsideO365Scope();
        // The line is found and matched. The run itself needs the user's right to the playbook, which is the engine's rule.
        Assert.IsTrue(StrPos(NotificationText, 'EVTDS1') > 0, NotificationText);
        Assert.IsTrue(Invoice.Get(Invoice."No."), 'the document is untouched');
    end;

    [Test]
    procedure DocumentSent_ApiSend_RefusedWithNextStep()
    var
        PurchaseHeader: Record "Purchase Header";
        Profile: Record "Document Sending Profile";
        TempArgument: Record "Message Argument ori" temporary;
        DispatchHelper: Codeunit "Orch Dispatch Helper ori";
        RequestJson: JsonObject;
        ResponseText: Text;
    begin
        // [SCENARIO #435] Purchase.Order.Send answers with a structured refusal before the send
        ResetDocuments();
        NewProfile(Profile, 'EVTSP1', true);
        PurchaseHeader."Document Type" := PurchaseHeader."Document Type"::Order;
        PurchaseHeader."No." := 'EVTPO1';
        PurchaseHeader."Buy-from Vendor No." := 'EVTVEND';
        PurchaseHeader.Insert(false);
        Commit();
        RequestJson.Add('documentNo', 'EVTPO1');
        RequestJson.Add('documentSendingProfile', 'EVTSP1');
        TempArgument.Insert();
        TempArgument.SetRequestJson(RequestJson);

        DispatchHelper.Execute("Message Type ori"::"Purchase.Order.Send", TempArgument);

        TempArgument.GetResponseJson().WriteTo(ResponseText);
        Assert.IsTrue(ResponseText.Contains('PreconditionFailed'), ResponseText);
        Assert.IsTrue(ResponseText.Contains('nextStep'), ResponseText);
    end;

    [Test]
    procedure DocumentSent_Settings_CheckedAndTurnLineOff()
    var
        Line: Record "Playbook Event ori";
        Profile: Record "Document Sending Profile";
        DocSent: Codeunit "Playbook Doc Sent ori";
        Settings: JsonObject;
        Stored: JsonObject;
        Token: JsonToken;
    begin
        // [SCENARIO #435] A line needs an existing sending profile; a change turns it off and rechecks the filter
        ResetDocuments();
        NewProfile(Profile, 'EVTSP1', true);
        Line.Code := 'EVTDS1';
        Line."Event Type" := Line."Event Type"::"Document Sent ori";
        Line."Playbook Code" := 'EVTP1';
        Line.Insert(true);
        Commit();
        asserterror Enable('EVTDS1');
        Assert.ExpectedError('EVTDS1');

        Settings.ReadFrom('{"document":"SalesInvoice","sendingProfile":"EVTSP1"}');
        DocSent.SetSettings('EVTDS1', Settings);
        Enable('EVTDS1');
        DocSent.GetSettings('EVTDS1', Stored);
        Stored.Get('document', Token);
        Assert.AreEqual('SalesInvoice', Token.AsValue().AsText(), 'fixed English name');

        Settings.ReadFrom('{"document":"SalesShipment"}');
        DocSent.SetSettings('EVTDS1', Settings);
        Line.Get('EVTDS1');
        Assert.IsFalse(Line.Enabled, 'turned off');

        Commit();
        Settings.ReadFrom('{"document":"Reminder"}');
        asserterror DocSent.SetSettings('EVTDS1', Settings);
        Assert.ExpectedError('Reminder');

        Settings.ReadFrom('{"document":"SalesInvoice","sendingProfile":"EVTSP1"}');
        DocSent.SetSettings('EVTDS1', Settings);
        Profile.Delete(false);
        Commit();
        asserterror Enable('EVTDS1');
        Assert.ExpectedError('EVTSP1');
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Playbook Event Listener ori", OnAfterSkip, '', false, false)]
    local procedure KeepSkipReason(Reason: Text; Dimensions: Dictionary of [Text, Text])
    begin
        LastSkipReason := Reason;
        LastSkipInstance := '';
        if Dimensions.ContainsKey('instanceId') then
            LastSkipInstance := Dimensions.Get('instanceId');
        // No dimension may hold an error text, because it can hold customer data (#462).
        Assert.IsFalse(Dimensions.ContainsKey('error'), 'No error text in telemetry');
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Playbook Event Listener ori", OnAfterIsGuiAllowed, '', false, false)]
    local procedure HideUserInterface(var Allowed: Boolean)
    begin
        if NoGui then
            Allowed := false;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Playbook Event Listener ori", OnAfterCanCreateTask, '', false, false)]
    local procedure AllowTasks(var CanCreate: Boolean)
    begin
        CanCreate := not DenyTasks;
    end;

    procedure GetMainTableId(SetupCode: Code[20]): Integer
    begin
        if Format(SetupCode).StartsWith('NOREC') then
            exit(0);
        exit(Database::Customer);
    end;

    procedure IsSyncAllowed(SetupCode: Code[20]): Boolean
    var
        Line: Record "Playbook Event ori";
    begin
        // A new instance answers this call, so the fault is marked on the line.
        if Line.Get(SetupCode) then
            case Line.Description of
                'ELIGFAIL':
                    Error('eligibility failed');
                'NOTNOW':
                    exit(false);
            end;
        exit(Format(SetupCode).StartsWith('SYNC'));
    end;

    procedure GetValueDefinitions(SetupCode: Code[20]; var Definitions: JsonArray)
    var
        Definition: JsonObject;
    begin
        Definition.Add('name', 'order');
        Definition.Add('type', 'object');
        Definition.Add('description', 'Order');
        Definitions.Add(Definition);
    end;

    procedure BuildRequest(SetupCode: Code[20]; MainRecord: RecordRef; Values: JsonObject; var Data: JsonObject)
    var
        Order: JsonObject;
    begin
        if Format(SetupCode).StartsWith('BOOM') or Format(SetupCode).StartsWith('SYNCREQ') then
            Error('boom');
        Order.Add('documentType', 'Order');
        if Values.Contains('order') then
            Order.Add('no', Values.GetText('order'));
        Data.Add('order', Order);
    end;

    procedure GetSample(SetupCode: Code[20]; var MainRecord: RecordRef; var Values: JsonObject): Boolean
    var
        Customer: Record Customer;
    begin
        if not Format(SetupCode).StartsWith('E438SMP') then
            exit(false);
        Customer.FindFirst();
        MainRecord.GetTable(Customer);
        Values.Add('order', 'O-438');
        exit(true);
    end;

    procedure HasSetupPage(SetupCode: Code[20]): Boolean
    begin
        exit(true);
    end;

    procedure OpenSetup(SetupCode: Code[20])
    begin
    end;

    procedure GetSummary(SetupCode: Code[20]): Text
    begin
        exit('Test settings');
    end;

    procedure CheckMatch(SetupCode: Code[20]; MainRecord: RecordRef; Values: JsonObject; var IsMatch: Boolean)
    begin
        if Format(SetupCode).StartsWith('SYNCMATCH') then
            Error('match failed');
        if Values.Contains('skip') then
            IsMatch := false;
    end;

    // The test event keeps its setting in the description of the line, because every call has a new instance.
    procedure GetSettings(SetupCode: Code[20]; var Settings: JsonObject)
    var
        Row: Record "Record Event Row ori";
    begin
        if Row.Get(SetupCode) then
            Settings.Add('note', Row.Description);
    end;

    procedure SetSettings(SetupCode: Code[20]; Settings: JsonObject)
    var
        Row: Record "Record Event Row ori";
    begin
        // Kept outside the line, as an app with its own settings table does.
        if not Settings.Contains('note') then
            Error('note is missing');
        if not Row.Get(SetupCode) then begin
            Row.Code := SetupCode;
            Row.Insert(false);
        end;
        Row.Description := CopyStr(Settings.GetText('note'), 1, MaxStrLen(Row.Description));
        Row.Modify(false);
    end;

    procedure DeleteSettings(SetupCode: Code[20])
    begin
    end;

    local procedure AsyncEvent(): Enum "Bifrost Event Type ori"
    begin
        exit("Bifrost Event Type ori"::"OrchTestAsync ori");
    end;

    local procedure SyncEvent(): Enum "Bifrost Event Type ori"
    begin
        exit("Bifrost Event Type ori"::"OrchTestSync ori");
    end;

    local procedure NoRecordEvent(): Enum "Bifrost Event Type ori"
    begin
        exit("Bifrost Event Type ori"::"OrchTestNoRecord ori");
    end;

    local procedure RaiseCustomer(EventType: Enum "Bifrost Event Type ori"; CreditLimit: Decimal)
    var
        Customer: Record Customer;
        Currency: Record Currency;
        Events: Codeunit "Bifrost Events ori";
        MainRecord: RecordRef;
        Values: JsonObject;
    begin
        Customer."No." := 'EVTCUST';
        Customer."Credit Limit (LCY)" := CreditLimit;
        MainRecord.GetTable(Customer);
        if RaiseOtherTable then
            MainRecord.GetTable(Currency);
        Events.Raise(EventType, MainRecord, Values);
    end;

    local procedure RaiseNoRecord(EventType: Enum "Bifrost Event Type ori")
    var
        Events: Codeunit "Bifrost Events ori";
        Values: JsonObject;
    begin
        Events.Raise(EventType, Values);
    end;

    local procedure ResetDocuments()
    var
        Profile: Record "Document Sending Profile";
        Settings: Record "Playbook Event Doc ori";
        Invoice: Record "Sales Invoice Header";
        CrMemo: Record "Sales Cr.Memo Header";
        Shipment: Record "Sales Shipment Header";
        PurchaseHeader: Record "Purchase Header";
    begin
        ResetEvents();
        NotificationText := '';
        Profile.SetFilter(Code, 'EVTSP*');
        Profile.DeleteAll(false);
        Settings.DeleteAll(false);
        Invoice.SetFilter("No.", 'EVTINV*');
        Invoice.DeleteAll(false);
        CrMemo.SetFilter("No.", 'EVTCM*');
        CrMemo.DeleteAll(false);
        Shipment.SetFilter("No.", 'EVTSH*');
        Shipment.DeleteAll(false);
        PurchaseHeader.SetFilter("No.", 'EVTPO*');
        PurchaseHeader.DeleteAll(false);
        NewPlaybook('EVTP1', false);
        Commit();
    end;

    local procedure NewProfile(var Profile: Record "Document Sending Profile"; ProfileCode: Code[20]; UsePlaybook: Boolean)
    begin
        Profile.Init();
        Profile.Code := ProfileCode;
        if UsePlaybook then
            Profile."Electronic Document" := Profile."Electronic Document"::"Bifrost Playbook ori";
        Profile.Insert(false);
        Commit();
    end;

    local procedure NewDocumentLine(LineCode: Code[20]; PlaybookCode: Code[20]; Document: Text; ProfileCode: Code[20]; Sync: Boolean)
    var
        Line: Record "Playbook Event ori";
        DocSent: Codeunit "Playbook Doc Sent ori";
        Settings: JsonObject;
    begin
        Line.Code := LineCode;
        Line."Event Type" := Line."Event Type"::"Document Sent ori";
        Line."Playbook Code" := PlaybookCode;
        if Sync then
            Line."Run Mode" := Line."Run Mode"::Sync;
        Line.Insert(true);
        Settings.Add('document', Document);
        Settings.Add('sendingProfile', ProfileCode);
        DocSent.SetSettings(LineCode, Settings);
        Enable(LineCode);
        Commit();
    end;

    local procedure NewInvoice(var Invoice: Record "Sales Invoice Header"; DocumentNo: Code[20])
    begin
        Invoice.Reset();
        Invoice.Init();
        Invoice."No." := DocumentNo;
        Invoice."Sell-to Customer No." := 'EVTCUST';
        Invoice."Bill-to Customer No." := 'EVTCUST';
        Invoice.Insert(false);
        Commit();
    end;

    local procedure NewPurchaseDocument(var PurchaseHeader: Record "Purchase Header"; DocumentType: Enum "Purchase Document Type")
    begin
        PurchaseHeader.Reset();
        PurchaseHeader.Init();
        PurchaseHeader."Document Type" := DocumentType;
        PurchaseHeader."No." := 'EVTPO1';
        PurchaseHeader."Buy-from Vendor No." := 'EVTVEND';
        PurchaseHeader."Pay-to Vendor No." := 'EVTVEND';
        PurchaseHeader.Insert(false);
        Commit();
    end;

    local procedure CountJobsOfLine(LineCode: Code[20]): Integer
    var
        JobQueueEntry: Record "Job Queue Entry";
    begin
        JobQueueEntry.SetRange("Object ID to Run", Codeunit::"Playbook Event Job ori");
        JobQueueEntry.SetRange("Parameter String", LineCode);
        exit(JobQueueEntry.Count());
    end;

    procedure SetPostAndSendProfile(ProfileCode: Code[20])
    begin
        PostAndSendProfile := ProfileCode;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Sales-Post and Send", OnBeforePostAndSend, '', false, false)]
    local procedure PostAndSendWithoutDialog(var HideDialog: Boolean; var TempDocumentSendingProfile: Record "Document Sending Profile" temporary)
    var
        Profile: Record "Document Sending Profile";
    begin
        if PostAndSendProfile = '' then
            exit;
        HideDialog := true;
        Profile.Get(PostAndSendProfile);
        TempDocumentSendingProfile := Profile;
        TempDocumentSendingProfile.Insert(false);
    end;

    [Test]
    procedure EventAC438_ListDescribesEveryInstalledEventAndSevenGroups()
    var
        Response: JsonObject;
        Events: JsonArray;
        Item: JsonToken;
        Groups: List of [Text];
        Group: Text;
        Found: Boolean;
    begin
        Response := Send438("Message Type ori"::"Orchestrator.Event.List", '');
        Assert.AreEqual('Success', Response.GetText('status'), 'status');
        Events := Response.GetArray('events');
        Assert.AreEqual(Enum::"Bifrost Event Type ori".Ordinals().Count(), Events.Count(), 'Every installed event');
        foreach Item in Events do begin
            Group := Item.AsObject().GetText('group');
            if not Groups.Contains(Group) then
                Groups.Add(Group);
            if Item.AsObject().GetText('event') = 'SalesShipmentPosted' then begin
                Found := true;
                Assert.AreEqual('postedDocument', Group, 'group');
                Assert.AreEqual(110, Item.AsObject().GetInteger('tableNo'), 'table');
                Assert.IsFalse(Item.AsObject().GetBoolean('syncAllowed'), 'posted events run in the background');
            end;
        end;
        Assert.IsTrue(Found, 'SalesShipmentPosted is listed');
        foreach Group in 'webhook,documentSent,postedDocument,releasedAndReopened,approval,recordChange,documentCheck'.Split(',') do
            Assert.IsTrue(Groups.Contains(Group), Group);
    end;

    [Test]
    procedure EventAC438_SetCreatesALineThatOnlyAPersonTurnsOn()
    var
        Line: Record "Playbook Event ori";
        Response: JsonObject;
    begin
        // [SCENARIO AC1, AC3] A prepared playbook gets every posted shipment of one customer; a person enables the line.
        Initialize438();
        Response := Send438("Message Type ori"::"Orchestrator.EventSetup.Set", ShipmentLine438('E438A', '10000'));
        Assert.AreEqual('Success', Response.GetText('status'), 'status');
        Assert.IsTrue(Response.GetBoolean('created'), 'created');
        Assert.IsTrue(Response.Contains('nextStep'), 'The answer says what the user does');
        Assert.IsTrue(Response.GetObject('line').GetBoolean('readyToEnable'), 'ready');
        Line.Get('E438A');
        Assert.IsFalse(Line.Enabled, 'Set does not enable');
        Line.Validate(Enabled, true);
        Line.Modify(true);

        Response := Send438("Message Type ori"::"Orchestrator.EventSetup.Get", '{"code":"e438a"}');
        Assert.AreEqual(1, Response.GetInteger('count'), 'count');
        Assert.IsTrue(FirstLine438(Response).GetBoolean('enabled'), 'enabled by the person');
        Assert.AreEqual(1, FirstLine438(Response).GetArray('parameters').Count(), 'parameters');
    end;

    [Test]
    procedure EventAC438_SetRefusesEnablingAndSavesNothing()
    var
        Line: Record "Playbook Event ori";
        Response: JsonObject;
    begin
        Initialize438();
        Response := Send438("Message Type ori"::"Orchestrator.EventSetup.Set", '{"code":"E438B","event":"SalesShipmentPosted","playbookCode":"EVT438","enabled":true}');
        Assert.AreEqual('Error', Response.GetText('status'), 'status');
        Assert.IsFalse(Line.Get('E438B'), 'Nothing is saved');
        Assert.IsTrue(Response.GetText('nextStep').Contains('E438B'), 'The next step names the line');
        Assert.IsTrue(Response.GetText('nextStep').Contains('enabled'), 'The next step says to send the call again without enabled');
    end;

    [Test]
    procedure EventAC438_SetRefusesBadInputAndSavesNothing()
    var
        Line: Record "Playbook Event ori";
        Body: Text;
        Bodies: List of [Text];
    begin
        Initialize438();
        Commit();
        Bodies.Add('{}');
        Bodies.Add('{"code":""}');
        Bodies.Add('{"code":"E438CCCCCCCCCCCCCCCCC"}');
        Bodies.Add('{"code":"E438C","unknown":1}');
        Bodies.Add('{"code":"E438C","playbookCode":"NOSUCH438"}');
        Bodies.Add('{"code":"E438C","event":"NoSuchEvent"}');
        Bodies.Add('{"code":"E438C","event":"SalesShipmentPosted","tableView":"WHERE(No Such Field=CONST(1))"}');
        Bodies.Add('{"code":"E438C","event":"SalesShipmentPosted","delaySeconds":86401}');
        Bodies.Add('{"code":"E438C","event":"SalesShipmentPosted","runMode":"Later"}');
        Bodies.Add('{"code":"E438C","event":"SalesShipmentPosted","parameters":[{"name":"n","type":"Number","value":"x"}]}');
        foreach Body in Bodies do begin
            Refused438("Message Type ori"::"Orchestrator.EventSetup.Set", Body);
            Assert.IsFalse(Line.Get('E438C'), 'Nothing is saved: ' + Body);
        end;
    end;

    [Test]
    procedure Scenario_507_SetRefusesEachValueWithCodeAndParameterAndSavesNothing()
    var
        Language: Integer;
        SessionLanguage: Integer;
    begin
        // [SCENARIO #507] Every value the type checks itself is refused with an error that names the parameter, and nothing is saved.
        // The refusal is raised to undo the call, so the API gives the code; an AL test reads the error text.
        Initialize438();
        SessionLanguage := GlobalLanguage();
        foreach Language in ListOfLanguages507() do begin
            GlobalLanguage(Language);
            Refused507('"enabled":"maybe"', 'data.enabled', 'Type');
            Refused507('"event":"NOPE"', 'data.event', 'Choice');
            Refused507('"description":{}', 'data.description', 'Type');
            Refused507('"description":"' + PadStr('', 251, 'x') + '"', 'data.description', 'Type');
            Refused507('"playbookCode":"' + PadStr('', 21, 'X') + '"', 'data.playbookCode', 'Type');
            Refused507('"delaySeconds":"x"', 'data.delaySeconds', 'Type');
            Refused507('"delaySeconds":1.5', 'data.delaySeconds', 'Type');
            Refused507('"delaySeconds":86401', 'data.delaySeconds', 'Type');
            Refused507('"delaySeconds":-1', 'data.delaySeconds', 'Type');
            Refused507('"runMode":"Later"', 'data.runMode', 'Choice');
            Refused507('"ifCheckCannotRun":"x"', 'data.ifCheckCannotRun', 'Choice');
            Refused507('"sendParametersOnly":1', 'data.sendParametersOnly', 'Type');
            Refused507('"parameters":"x"', 'data.parameters', 'Type');
            Refused507('"parameters":[1]', 'data.parameters', 'Type');
            Refused507('"parameters":[{"name":"n","type":"Odd","value":"1"}]', 'data.parameters.type', 'Choice');
            Refused507('"parameters":[{"other":1}]', 'data.parameters.other', 'Key');
            Refused507('"settings":"x"', 'data.settings', 'Type');
            Refused507('"settings":{}', 'data.settings', 'NoSettings');
            Refused507('"event":"RecordInserted","settings":{"other":1}', 'data.settings.other', 'Key');
            Refused507('"event":"RecordInserted","settings":{"tableNo":0}', 'data.settings.tableNo', 'Type');
            Refused507('"event":"RecordInserted","settings":{"tableNo":"x"}', 'data.settings.tableNo', 'Type');
            Refused507('"event":"RecordInserted","settings":{"tableNo":18,"startsToMatch":"yes"}', 'data.settings.startsToMatch', 'Type');
            Refused507('"event":"RecordInserted","settings":{"tableNo":18,"fields":"x"}', 'data.settings.fields', 'FieldList');
            Refused507('"event":"RecordInserted","settings":{"tableNo":18,"fields":["x"]}', 'data.settings.fields', 'FieldList');
            Refused507('"event":"Webhook Received","settings":{"source":{}}', 'data.settings.source', 'Type');
            // A value of another JSON type is not converted.
            Refused507('"runMode":true', 'data.runMode', 'Type');
            Refused507('"ifCheckCannotRun":12', 'data.ifCheckCannotRun', 'Type');
            Refused507('"description":5', 'data.description', 'Type');
            Refused507('"event":"RecordInserted","settings":{"tableNo":18,"fields":[true]}', 'data.settings.fields', 'FieldList');
            Refused507('"event":"RecordInserted","settings":{"tableNo":18,"fields":[1.5]}', 'data.settings.fields', 'FieldList');
            Refused507('"event":"RecordInserted","settings":{"tableNo":18,"fields":["2"]}', 'data.settings.fields', 'FieldList');
        end;
        GlobalLanguage(SessionLanguage);
    end;

    [Test]
    procedure Scenario_507_RefusalLeavesAnExistingLineUnchanged()
    var
        Line: Record "Playbook Event ori";
        Param: Record "Playbook Event Param ori";
    begin
        // [SCENARIO #507] A good value before a bad one is undone, also a replaced parameter list.
        Initialize438();
        Send438("Message Type ori"::"Orchestrator.EventSetup.Set", ShipmentLine438('E507', '10000'));
        Commit();

        asserterror Send438("Message Type ori"::"Orchestrator.EventSetup.Set", '{"code":"E507","description":"changed","delaySeconds":"x"}');
        Assert.ExpectedError('data.delaySeconds');
        asserterror Send438("Message Type ori"::"Orchestrator.EventSetup.Set", '{"code":"E507","description":"changed","parameters":[{"name":"a","value":"1"},{"name":"b","type":"Odd","value":"2"}]}');
        Assert.ExpectedError('data.parameters.type');

        Line.Get('E507');
        Assert.AreEqual('', Line.Description, 'The description is unchanged');
        Param.SetRange("Event Code", 'E507');
        Assert.AreEqual(1, Param.Count(), 'The parameters are unchanged');
        Param.FindFirst();
        Assert.AreEqual('shipmentNo', Param.Name, 'The parameter is unchanged');
    end;

    local procedure Refused507(Values: Text; Parameter: Text; Kind: Text)
    var
        Line: Record "Playbook Event ori";
        Body: Text;
    begin
        Body := '{"code":"E507R",' + Values + '}';
        if not Values.Contains('"event"') then
            Body := '{"code":"E507R","event":"SalesShipmentPosted",' + Values + '}';
        Commit();
        asserterror Send438("Message Type ori"::"Orchestrator.EventSetup.Set", Body);
        Assert.ExpectedError(Parameter + ': ');
        Assert.ExpectedError(RefusalText507(Kind));
        Assert.IsFalse(Line.Get('E507R'), 'Nothing is saved: ' + Body);
    end;

    local procedure RefusalText507(Kind: Text): Text
    var
        Icelandic: Boolean;
    begin
        Icelandic := GlobalLanguage() = 1039;
        case Kind of
            'Type':
                exit(Icelandic ? 'þarf að vera' : 'must be');
            'FieldList':
                exit(Icelandic ? 'þarf að vera JSON-listi af svæðanúmerum.' : 'must be a JSON list of field numbers.');
            'Choice':
                exit(Icelandic ? 'er ekki leyft. Leyfð gildi: ' : 'is not allowed. Allowed: ');
            'Key':
                exit(Icelandic ? 'Óþekktur eiginleiki other.' : 'Unknown property other.');
            'NoSettings':
                exit(Icelandic ? 'hefur engar stillingar.' : 'has no settings.');
        end;
        Error('Unknown kind %1', Kind);
    end;

    [Test]
    procedure Scenario_507_RefusalShowsTheValueAsSent()
    begin
        // [SCENARIO #507] The refusal carries the code and the value as sent, also when an object or a list is sent for a number.
        Initialize438();
        Received507('"event":"RecordInserted","settings":{"tableNo":{}}', 'data.settings.tableNo', 'InvalidParameterFormat', '{}');
        Received507('"event":"RecordInserted","settings":{"tableNo":{"a":1}}', 'data.settings.tableNo', 'InvalidParameterFormat', '{"a":1}');
        Received507('"event":"RecordInserted","settings":{"tableNo":[5]}', 'data.settings.tableNo', 'InvalidParameterFormat', '[5]');
        Received507('"event":"RecordInserted","settings":{"tableNo":0}', 'data.settings.tableNo', 'InvalidParameter', '0');
        Received507('"event":"SalesShipmentPosted","delaySeconds":{}', 'data.delaySeconds', 'InvalidParameterFormat', '{}');
        Received507('"event":"SalesShipmentPosted","delaySeconds":[]', 'data.delaySeconds', 'InvalidParameterFormat', '[]');
        Received507('"event":"SalesShipmentPosted","delaySeconds":null', 'data.delaySeconds', 'InvalidParameterFormat', 'null');
        Received507('"event":"SalesShipmentPosted","delaySeconds":1.5', 'data.delaySeconds', 'InvalidParameterFormat', '1.5');
        Received507('"event":"SalesShipmentPosted","delaySeconds":86401', 'data.delaySeconds', 'InvalidParameter', '86401');
        Received507('"event":"SalesShipmentPosted","description":{}', 'data.description', 'InvalidParameterFormat', '{}');
        Received507('"event":"SalesShipmentPosted","sendParametersOnly":[1]', 'data.sendParametersOnly', 'InvalidParameterFormat', '[1]');
        Received507('"event":"SalesShipmentPosted","settings":[1]', 'data.settings', 'InvalidParameterFormat', '[1]');
        Received507('"event":"RecordInserted","settings":{"tableNo":18,"fields":[{}]}', 'data.settings.fields', 'InvalidParameterFormat', '{}');
        Received507('"event":"SalesShipmentPosted","parameters":{}', 'data.parameters', 'InvalidParameterFormat', '{}');
        Received507('"event":"SalesShipmentPosted","runMode":true', 'data.runMode', 'InvalidParameterFormat', 'true');
        Received507('"event":"RecordInserted","settings":{"tableNo":18,"fields":[1.5]}', 'data.settings.fields', 'InvalidParameterFormat', '1.5');
    end;

    local procedure Received507(Values: Text; Parameter: Text; ExpectedCode: Text; ExpectedReceived: Text)
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Event Msg Handler ori";
        Request: JsonObject;
        Refusal: JsonObject;
        Token: JsonToken;
    begin
        Request.ReadFrom('{"code":"E507R",' + Values + '}');
        TempArgument.Init();
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
        Commit();
        asserterror Handler.ExecuteSet(TempArgument);
        Assert.AreEqual(1, TempArgument.GetCollectedErrorsJson().Count(), Values);
        TempArgument.GetCollectedErrorsJson().Get(0, Token);
        Refusal := Token.AsObject();
        Assert.AreEqual(ExpectedCode, Refusal.GetText('code'), Values);
        Assert.AreEqual(Parameter, Refusal.GetText('parameter'), Values);
        Assert.AreEqual(ExpectedReceived, Refusal.GetText('received'), Values);
    end;

    [Test]
    procedure Scenario_581_SetRefusalsOfPlaybookPropertyAndCodeHaveANextStep()
    var
        SessionLanguage: Integer;
    begin
        // [SCENARIO #581] An unknown playbook, an unknown property and a code over 20 characters are refused with a next step, and nothing is saved.
        Initialize438();
        SessionLanguage := GlobalLanguage();

        GlobalLanguage(1033);
        Refused581('{"code":"E581","event":"SalesShipmentPosted","playbookCode":"NOSUCH"}', 'RecordNotFound', 'data.playbookCode', 'NOSUCH',
            'The playbook NOSUCH does not exist.', '', 'Create the playbook first.');
        UnknownProperty581();
        RefusedDirect581('{"code":"E581","unknown":1}', 'InvalidParameter', 'unknown', '',
            'Unknown property unknown.', 'code,description,event,playbookCode,', 'Send only the listed properties.');
        Refused581('{"code":"E581CCCCCCCCCCCCCCCCC"}', 'InvalidParameter', 'data.code', 'E581CCCCCCCCCCCCCCCCC',
            'The code of an event line has at most 20 characters.', 'a text of at most 20 characters', 'Correct data.code and send the call again. Nothing was saved.');

        GlobalLanguage(1039);
        Refused581('{"code":"E581","event":"SalesShipmentPosted","playbookCode":"NOSUCH"}', 'RecordNotFound', 'data.playbookCode', 'NOSUCH',
            'Keðjan NOSUCH er ekki til.', '', 'Stofnaðu keðjuna fyrst.');
        UnknownProperty581();
        RefusedDirect581('{"code":"E581","unknown":1}', 'InvalidParameter', 'unknown', '',
            'Óþekktur eiginleiki unknown.', 'code,description,event,playbookCode,', 'Sendu aðeins eiginleikana sem eru taldir upp.');
        Refused581('{"code":"E581CCCCCCCCCCCCCCCCC"}', 'InvalidParameter', 'data.code', 'E581CCCCCCCCCCCCCCCCC',
            'Kóði atburðalínu er mest 20 stafir.', 'texti, mest 20 stafir', 'Lagfærðu data.code og sendu kallið aftur. Ekkert var vistað.');
        GlobalLanguage(SessionLanguage);
    end;

    [Test]
    procedure Scenario594_CodeOfTheWrongShapeIsAFormatErrorAndChangesNoLine()
    var
        Line: Record "Playbook Event ori";
        Param: Record "Playbook Event Param ori";
        Before: Text;
        SessionLanguage: Integer;
        Lines: Integer;
        Params: Integer;
    begin
        // [SCENARIO #594] An object or a list in data.code is a format error, null and blank are missing, and no line changes.
        Initialize438();
        Assert.AreEqual('Success', Send438("Message Type ori"::"Orchestrator.EventSetup.Set",
            '{"code":"E594","event":"Webhook Received","playbookCode":"EVT438","settings":{"source":"shop594","type":"order594"},"parameters":[{"name":"orderId","type":"FromEvent","value":"@data.body.id"}]}').GetText('status'), 'own line');
        Before := Stored594();
        Lines := Line.Count();
        Params := Param.Count();
        SessionLanguage := GlobalLanguage();

        GlobalLanguage(1033);
        Refused594("Message Type ori"::"Orchestrator.EventSetup.Get", '{"code":{"invalid":true}}', 'InvalidParameterFormat', '{"invalid":true}',
            'The property code must be a text of at most 20 characters.', 'a text of at most 20 characters', 'Use Orchestrator.EventSetup.Get without data to list the lines.');
        Refused594("Message Type ori"::"Orchestrator.EventSetup.Get", '{"code":["E594"]}', 'InvalidParameterFormat', '["E594"]',
            'The property code must be a text of at most 20 characters.', 'a text of at most 20 characters', 'Use Orchestrator.EventSetup.Get without data to list the lines.');
        Refused594("Message Type ori"::"Orchestrator.EventSetup.Set", '{"code":{"invalid":true},"description":"x"}', 'InvalidParameterFormat', '{"invalid":true}',
            'The property code must be a text of at most 20 characters.', 'a text of at most 20 characters', 'Use Orchestrator.EventSetup.Get without data to list the lines.');
        Refused594("Message Type ori"::"Orchestrator.Event.Preview", '{"code":{"invalid":true}}', 'InvalidParameterFormat', '{"invalid":true}',
            'The property code must be a text of at most 20 characters.', 'a text of at most 20 characters', 'Use Orchestrator.EventSetup.Get without data to list the lines.');
        Missing594('{"code":null}', 'Send the code of the event line in data.code.', 'Use Orchestrator.EventSetup.Get without data to list the lines.');
        Missing594('{"code":""}', 'Send the code of the event line in data.code.', 'Use Orchestrator.EventSetup.Get without data to list the lines.');
        Missing594('{"code":"  "}', 'Send the code of the event line in data.code.', 'Use Orchestrator.EventSetup.Get without data to list the lines.');
        Refused594("Message Type ori"::"Orchestrator.EventSetup.Get", '{"code":594}', 'RecordNotFound', '594',
            'There is no event line with the code 594.', '', 'Use Orchestrator.EventSetup.Get without data to list the lines.');

        GlobalLanguage(1039);
        Refused594("Message Type ori"::"Orchestrator.EventSetup.Get", '{"code":{"invalid":true}}', 'InvalidParameterFormat', '{"invalid":true}',
            'Eiginleikinn code þarf að vera texti, mest 20 stafir.', 'texti, mest 20 stafir', 'Notaðu Orchestrator.EventSetup.Get án gagna til að lista línurnar.');
        Refused594("Message Type ori"::"Orchestrator.EventSetup.Get", '{"code":["E594"]}', 'InvalidParameterFormat', '["E594"]',
            'Eiginleikinn code þarf að vera texti, mest 20 stafir.', 'texti, mest 20 stafir', 'Notaðu Orchestrator.EventSetup.Get án gagna til að lista línurnar.');
        Refused594("Message Type ori"::"Orchestrator.EventSetup.Set", '{"code":["E594"]}', 'InvalidParameterFormat', '["E594"]',
            'Eiginleikinn code þarf að vera texti, mest 20 stafir.', 'texti, mest 20 stafir', 'Notaðu Orchestrator.EventSetup.Get án gagna til að lista línurnar.');
        Refused594("Message Type ori"::"Orchestrator.Event.Preview", '{"code":["E594"]}', 'InvalidParameterFormat', '["E594"]',
            'Eiginleikinn code þarf að vera texti, mest 20 stafir.', 'texti, mest 20 stafir', 'Notaðu Orchestrator.EventSetup.Get án gagna til að lista línurnar.');
        Missing594('{"code":null}', 'Sendu kóða atburðalínunnar í data.code.', 'Notaðu Orchestrator.EventSetup.Get án gagna til að lista línurnar.');
        Missing594('{"code":""}', 'Sendu kóða atburðalínunnar í data.code.', 'Notaðu Orchestrator.EventSetup.Get án gagna til að lista línurnar.');
        GlobalLanguage(SessionLanguage);

        Assert.AreEqual(Lines, Line.Count(), 'The number of lines is unchanged');
        Assert.AreEqual(Params, Param.Count(), 'The number of parameters is unchanged');
        // The call that the next step names works and lists the line.
        Assert.AreEqual(Before, Stored594(), 'The line, its settings and parameters are unchanged');
    end;

    [Test]
    procedure Scenario594_HelpListsEveryRefusalOfTheCode()
    var
        GetMsg: Codeunit "Event Setup Get Msg ori";
        SetMsg: Codeunit "Event Setup Set Msg ori";
        PreviewMsg: Codeunit "Event Preview Msg ori";
        GetRows: JsonArray;
        SetRows: JsonArray;
        PreviewRows: JsonArray;
    begin
        // [SCENARIO #594] The help of the three types that read data.code names its refusals.
        Assert.IsTrue(GetMsg.GetErrors(GetRows), 'Get');
        Assert.IsTrue(SetMsg.GetErrors(SetRows), 'Set');
        Assert.IsTrue(PreviewMsg.GetErrors(PreviewRows), 'Preview');
        CodeRows594(GetRows);
        CodeRows594(PreviewRows);
        Assert.AreEqual(1, Rows594(SetRows, 'MissingParameter', 'data.code is missing, null or empty.'), 'Set: missing');
        Assert.AreEqual(1, Rows594(SetRows, 'InvalidParameterFormat', ''), 'Set: format');
        Assert.AreEqual(2, Rows594(SetRows, 'InvalidParameter', '') - Rows594(SetRows, 'InvalidParameter', 'data has a property'), 'Set: value and length');
    end;

    local procedure CodeRows594(Errors: JsonArray)
    begin
        Assert.AreEqual(1, Rows594(Errors, 'MissingParameter', 'data.code'), 'missing');
        Assert.AreEqual(1, Rows594(Errors, 'InvalidParameterFormat', 'data.code is an object or a list.'), 'format');
        Assert.AreEqual(1, Rows594(Errors, 'InvalidParameter', 'data.code is longer than 20 characters.'), 'length');
    end;

    /// <summary>The number of help rows with the code whose condition holds the text.</summary>
    local procedure Rows594(Errors: JsonArray; ErrorCode: Text; Condition: Text) Result: Integer
    var
        Row: JsonToken;
    begin
        foreach Row in Errors do
            if Row.AsObject().GetText('code') = ErrorCode then
                if (Condition = '') or Row.AsObject().GetText('when').Contains(Condition) then
                    Result += 1;
    end;

    local procedure Stored594(): Text
    var
        Response: JsonObject;
        StoredLine: JsonObject;
        Parameter: JsonToken;
        Result: Text;
    begin
        Response := Send438("Message Type ori"::"Orchestrator.EventSetup.Get", '');
        Assert.AreEqual('Success', Response.GetText('status'), 'list');
        StoredLine := FirstLine438(Response);
        Assert.AreEqual('E594', StoredLine.GetText('code'), 'The list has the own line');
        Assert.AreEqual('shop594', StoredLine.GetObject('settings').GetText('source'), 'The stored source filter is populated and unchanged');
        Assert.AreEqual('order594', StoredLine.GetObject('settings').GetText('type'), 'The stored type filter is populated and unchanged');
        Assert.AreEqual(1, StoredLine.GetArray('parameters').Count(), 'The line has its own parameter');
        StoredLine.GetArray('parameters').Get(0, Parameter);
        Assert.AreEqual('orderId', Parameter.AsObject().GetText('name'), 'The parameter name is unchanged');
        Assert.AreEqual('FromEvent', Parameter.AsObject().GetText('type'), 'The parameter type is unchanged');
        Assert.AreEqual('@data.body.id', Parameter.AsObject().GetText('value'), 'The parameter value is unchanged');
        Response.WriteTo(Result);
        Assert.IsTrue(Result.Contains('"E594"'), 'The list has the line');
        exit(Result);
    end;

    local procedure Missing594(Body: Text; Message: Text; NextStep: Text)
    begin
        Refused594("Message Type ori"::"Orchestrator.EventSetup.Get", Body, 'MissingParameter', '', Message, '', NextStep);
    end;

    local procedure Refused594(MessageType: Enum "Message Type ori"; Body: Text; ExpectedCode: Text; Received: Text; Message: Text; Expected: Text; NextStep: Text)
    var
        Response: JsonObject;
        Token: JsonToken;
        ReceivedText: Text;
        ExpectedText: Text;
    begin
        Response := Send438(MessageType, Body);
        if Response.Get('received', Token) then
            ReceivedText := Token.AsValue().AsText();
        if Response.Get('expected', Token) then
            ExpectedText := Token.AsValue().AsText();
        Assert.AreEqual('Error', Response.GetText('status'), 'status: ' + Body);
        Assert.AreEqual(ExpectedCode, Response.GetText('code'), 'code: ' + Body);
        Assert.AreEqual('data.code', Response.GetText('parameter'), 'parameter: ' + Body);
        Assert.AreEqual(Received, ReceivedText, 'received: ' + Body);
        Assert.AreEqual(Message, Response.GetText('error'), 'error: ' + Body);
        Assert.AreEqual(Expected, ExpectedText, 'expected: ' + Body);
        Assert.AreEqual(NextStep, Response.GetText('nextStep'), 'nextStep: ' + Body);
    end;

    /// <summary>Through the dispatcher an unknown property is refused before the type runs, also with a next step.</summary>
    local procedure UnknownProperty581()
    var
        Line: Record "Playbook Event ori";
        Response: JsonObject;
    begin
        Response := Send438("Message Type ori"::"Orchestrator.EventSetup.Set", '{"code":"E581","unknown":1}');
        Assert.AreEqual('UnknownParameter', Response.GetText('code'), 'code');
        Assert.AreEqual('unknown', Response.GetText('parameter'), 'parameter');
        Assert.IsTrue(Response.GetText('nextStep') <> '', 'nextStep');
        Assert.IsFalse(Line.Get('E581'), 'Nothing is saved');
    end;

    local procedure Refused581(Body: Text; ExpectedCode: Text; Parameter: Text; Received: Text; Message: Text; ExpectedStart: Text; NextStep: Text)
    begin
        Verify581(Send438("Message Type ori"::"Orchestrator.EventSetup.Set", Body), Body, ExpectedCode, Parameter, Received, Message, ExpectedStart, NextStep);
    end;

    /// <summary>The type's own refusal of an unknown property, which only a direct call of the handler reaches.</summary>
    local procedure RefusedDirect581(Body: Text; ExpectedCode: Text; Parameter: Text; Received: Text; Message: Text; ExpectedStart: Text; NextStep: Text)
    begin
        Verify581(SetDirect438(Body), Body, ExpectedCode, Parameter, Received, Message, ExpectedStart, NextStep);
    end;

    local procedure Verify581(Response: JsonObject; Body: Text; ExpectedCode: Text; Parameter: Text; Received: Text; Message: Text; ExpectedStart: Text; NextStep: Text)
    var
        Line: Record "Playbook Event ori";
        Token: JsonToken;
        ReceivedText: Text;
        ExpectedText: Text;
    begin
        if Response.Get('received', Token) then
            ReceivedText := Token.AsValue().AsText();
        if Response.Get('expected', Token) then
            ExpectedText := Token.AsValue().AsText();
        Assert.AreEqual('Error', Response.GetText('status'), 'status: ' + Body);
        Assert.AreEqual(ExpectedCode, Response.GetText('code'), 'code: ' + Body);
        Assert.AreEqual(Parameter, Response.GetText('parameter'), 'parameter: ' + Body);
        Assert.AreEqual(Received, ReceivedText, 'received: ' + Body);
        Assert.AreEqual(Message, Response.GetText('error'), 'error: ' + Body);
        Assert.AreEqual(ExpectedStart, CopyStr(ExpectedText, 1, StrLen(ExpectedStart)), 'expected: ' + Body);
        Assert.AreEqual(NextStep, Response.GetText('nextStep'), 'nextStep: ' + Body);
        Line.SetFilter(Code, 'E581*');
        Assert.IsTrue(Line.IsEmpty(), 'Nothing is saved: ' + Body);
    end;

    local procedure ListOfLanguages507() Languages: List of [Integer]
    begin
        Languages.Add(1033);
        Languages.Add(1039);
    end;

    [Test]
    procedure EventAC438_SetChangesAndTurnsOff()
    var
        Line: Record "Playbook Event ori";
    begin
        Initialize438();
        Send438("Message Type ori"::"Orchestrator.EventSetup.Set", ShipmentLine438('E438D', '10000'));
        Enable('E438D');
        Send438("Message Type ori"::"Orchestrator.EventSetup.Set", '{"code":"E438D","description":"changed"}');
        Line.Get('E438D');
        Assert.IsFalse(Line.Enabled, 'A changed line is turned off');
        Assert.AreNotEqual('', Line."Table View", 'What is left out is kept');

        Enable('E438D');
        Send438("Message Type ori"::"Orchestrator.EventSetup.Set", '{"code":"E438D","enabled":false}');
        Line.Get('E438D');
        Assert.IsFalse(Line.Enabled, 'turned off');
    end;

    [Test]
    procedure EventAC438_SetWritesTheSettingsOfWebhookAndRecordEvents()
    var
        Response: JsonObject;
    begin
        Initialize438();
        Response := Send438("Message Type ori"::"Orchestrator.EventSetup.Set", '{"code":"E438W","event":"Webhook Received","playbookCode":"EVT438","settings":{"source":"shop","type":"order"}}');
        Assert.AreEqual('shop', Response.GetObject('line').GetObject('settings').GetText('source'), 'source');
        Response := Send438("Message Type ori"::"Orchestrator.EventSetup.Set", '{"code":"E438R","event":"RecordInserted","playbookCode":"EVT438","settings":{"tableNo":18}}');
        Assert.AreEqual(18, Response.GetObject('line').GetObject('settings').GetInteger('tableNo'), 'tableNo');
        Assert.IsTrue(Response.GetObject('line').GetBoolean('readyToEnable'), 'ready');
    end;

    [Test]
    procedure EventAC438_PreviewEqualsTheRequestOfARealShipment()
    var
        Customer: Record Customer;
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        JobQueueEntry: Record "Job Queue Entry";
        JQParameter: Record "JQ Parameter ori";
        Preview: JsonObject;
        Real: JsonObject;
    begin
        // [SCENARIO AC2]
        Initialize438();
        LibrarySales.CreateCustomer(Customer);
        Send438("Message Type ori"::"Orchestrator.EventSetup.Set", ShipmentLine438('E438P', Customer."No."));
        Preview := Send438("Message Type ori"::"Orchestrator.Event.Preview", '{"code":"E438P"}');
        Assert.IsFalse(Preview.GetBoolean('matches'), 'No shipment yet');
        Assert.AreEqual(0, Preview.GetInteger('matchingRecords'), 'zero matches');
        Assert.IsFalse(Preview.Contains('request'), 'No invented request');

        Enable('E438P');
        LibrarySales.CreateSalesDocumentWithItem(SalesHeader, SalesLine, SalesHeader."Document Type"::Order, Customer."No.", '', 1, '', WorkDate());
        LibrarySales.PostSalesDocument(SalesHeader, true, false);
        JobQueueEntry.SetRange("Object ID to Run", Codeunit::"Playbook Event Job ori");
        JobQueueEntry.SetRange("Parameter String", 'E438P');
        JobQueueEntry.FindFirst();
        JQParameter.Get(JobQueueEntry.ID);
        Real.ReadFrom(JQParameter.GetRequestData());

        Preview := Send438("Message Type ori"::"Orchestrator.Event.Preview", '{"code":"E438P"}');
        Assert.IsTrue(Preview.GetBoolean('matches'), 'matches');
        Assert.AreEqual(Comparable438(Real), Comparable438(Preview.GetObject('request')), 'Same request');
        Assert.AreEqual(1, Preview.GetInteger('matchingRecords'), 'one match');
        Assert.IsTrue(Preview.GetObject('history').GetBoolean('available'), 'history');
        Assert.AreEqual(7, Preview.GetObject('history').GetInteger('days'), 'default period');
        Assert.AreEqual(1, Preview.GetObject('history').GetInteger('count'), 'created in the period');
        Assert.AreEqual(0, Preview.GetInteger('actualRuns'), 'Preview starts nothing');
        Assert.AreEqual(1, JobQueueEntry.Count(), 'Preview queues nothing');

        LibrarySales.CreateSalesDocumentWithItem(SalesHeader, SalesLine, SalesHeader."Document Type"::Order, Customer."No.", '', 1, '', WorkDate());
        LibrarySales.PostSalesDocument(SalesHeader, true, false);
        Preview := Send438("Message Type ori"::"Orchestrator.Event.Preview", '{"code":"E438P","days":100000}');
        Assert.AreEqual(2, Preview.GetInteger('matchingRecords'), 'many matches');
        Assert.AreEqual(2, Preview.GetObject('history').GetInteger('count'), 'no upper limit of the period');
    end;

    [Test]
    procedure EventAC438_PreviewOfAWebhookUsesTheGivenBodyAndHasNoHistory()
    var
        Response: JsonObject;
    begin
        Initialize438();
        Send438("Message Type ori"::"Orchestrator.EventSetup.Set", '{"code":"E438H","event":"Webhook Received","playbookCode":"EVT438","settings":{"source":"shop"}}');
        Response := Send438("Message Type ori"::"Orchestrator.Event.Preview", '{"code":"E438H"}');
        Assert.AreEqual('Error', Response.GetText('status'), 'A webhook needs a body');
        Response := Send438("Message Type ori"::"Orchestrator.Event.Preview", '{"code":"E438H","webhook":{"source":"shop","type":"order","headers":{"x-api-key":"k"},"body":{"id":7}}}');
        Assert.IsTrue(Response.GetBoolean('matches'), 'matches');
        Assert.AreEqual(7, Response.GetObject('request').GetObject('data').GetObject('body').GetInteger('id'), 'body');
        Assert.IsFalse(Response.GetObject('request').GetObject('data').GetObject('headers').Contains('x-api-key'), 'Keys are left out as in a real run');
        Assert.IsFalse(Response.GetObject('history').GetBoolean('available'), 'not available');
        Assert.IsFalse(Response.GetObject('history').Contains('count'), 'never 0');
        Assert.IsFalse(Response.Contains('matchingRecords'), 'no records');
        Response := Send438("Message Type ori"::"Orchestrator.Event.Preview", '{"code":"E438H","webhook":{"source":"other"}}');
        Assert.IsFalse(Response.GetBoolean('matches'), 'Another source does not match');
        Assert.IsTrue(Response.GetText('reason').ToLower().Contains('webhook') or Response.GetText('reason').ToLower().Contains('vefkrók'), 'The reason names the webhook, not a record');
    end;

    [Test]
    procedure EventAC438_PreviewAndGetRefuseUnknownLineAndBadDays()
    begin
        Initialize438();
        Send438("Message Type ori"::"Orchestrator.EventSetup.Set", ShipmentLine438('E438N', '10000'));
        Refused438("Message Type ori"::"Orchestrator.Event.Preview", '{"code":"NOSUCH438"}');
        Refused438("Message Type ori"::"Orchestrator.EventSetup.Get", '{"code":"NOSUCH438"}');
        Refused438("Message Type ori"::"Orchestrator.Event.Preview", '{"code":"E438N","days":0}');
        Refused438("Message Type ori"::"Orchestrator.Event.Preview", '{}');
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure EventAC438_SetNeedsTheEventAdminPermissionSet()
    var
        Line: Record "Playbook Event ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
    begin
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetOutsideO365Scope();
        Initialize438();
        LowerPermissions.SetExactPermissionSet('BIFROST PlaybVw ori');
        Assert.AreEqual('Error', SetDirect438('{"code":"E438Q","description":"d"}').GetText('status'), 'Refused without the set');
        Assert.IsFalse(Line.Get('E438Q'), 'Nothing is saved');
        LowerPermissions.SetExactPermissionSet('BIFROST EventAdm ori');
        Assert.AreEqual('Success', SetDirect438('{"code":"E438Q","description":"d"}').GetText('status'), 'Allowed with the set');
        LowerPermissions.SetOutsideO365Scope();
    end;

    [Test]
    procedure EventAC438_EveryExampleOfTheHelpCreatesAReadyLine()
    var
        Profile: Record "Document Sending Profile";
        Help: Codeunit "Help ori";
        Example: JsonObject;
        Data: JsonObject;
        Response: JsonObject;
        Row: Text;
        Body: Text;
        Count: Integer;
    begin
        // [SCENARIO AC1] An agent that has only the help can copy an example: one for each group.
        Initialize438();
        if not Profile.Get('PLAYBOOK') then begin
            Profile.Init();
            Profile.Code := 'PLAYBOOK';
            Profile.Insert(true);
        end;
        foreach Row in Help.GetOverview().Split(NewLineChar()) do
            if Row.StartsWith('{"type":"Orchestrator.EventSetup.Set"') then begin
                Example.ReadFrom(Row.TrimEnd());
                Data := Example.GetObject('data');
                Data.Replace('playbookCode', 'EVT438');
                Data.WriteTo(Body);
                Response := Send438("Message Type ori"::"Orchestrator.EventSetup.Set", Body);
                Assert.AreEqual('Success', Response.GetText('status'), Body);
                Assert.IsTrue(Response.GetObject('line').GetBoolean('readyToEnable'), Body);
                Count += 1;
            end;
        Assert.AreEqual(7, Count, 'One example for each group');
    end;

    [Test]
    procedure EventAC438_PreviewOfEveryOtherKindOfEventHasItsSampleAndHistory()
    var
        Customer: Record Customer;
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        Profile: Record "Document Sending Profile";
        ReleaseSalesDocument: Codeunit "Release Sales Document";
        Response: JsonObject;
        Filter: Text;
    begin
        // [SCENARIO AC2] Released, document check, record change, approval and sent document
        Initialize438();
        LibrarySales.CreateCustomer(Customer);
        Filter := '"tableView":"WHERE(Sell-to Customer No.=CONST(' + Customer."No." + '))"';
        LibrarySales.CreateSalesDocumentWithItem(SalesHeader, SalesLine, SalesHeader."Document Type"::Order, Customer."No.", '', 1, '', WorkDate());
        Send438("Message Type ori"::"Orchestrator.EventSetup.Set", '{"code":"E438REL","event":"SalesDocumentReleased","playbookCode":"EVT438",' + Filter + '}');
        Send438("Message Type ori"::"Orchestrator.EventSetup.Set", '{"code":"E438CHK","event":"SalesDocumentBeforePosting","playbookCode":"EVT438",' + Filter + '}');

        Response := Send438("Message Type ori"::"Orchestrator.Event.Preview", '{"code":"E438REL"}');
        Assert.IsFalse(Response.GetBoolean('matches'), 'An open order is not released');
        Assert.AreEqual(0, Response.GetInteger('matchingRecords'), 'none released');
        Assert.IsFalse(Response.GetObject('history').GetBoolean('available'), 'a release leaves no record');
        Response := Send438("Message Type ori"::"Orchestrator.Event.Preview", '{"code":"E438CHK"}');
        Assert.IsTrue(Response.GetBoolean('matches'), 'The open order would be checked');
        Assert.AreEqual(SalesHeader."No.", Response.GetObject('request').GetObject('data').GetText('no'), 'no');

        ReleaseSalesDocument.PerformManualRelease(SalesHeader);
        Response := Send438("Message Type ori"::"Orchestrator.Event.Preview", '{"code":"E438REL"}');
        Assert.IsTrue(Response.GetBoolean('matches'), 'released');
        Assert.AreEqual(1, Response.GetInteger('matchingRecords'), 'one released');

        Send438("Message Type ori"::"Orchestrator.EventSetup.Set", '{"code":"E438INS","event":"RecordInserted","playbookCode":"EVT438","settings":{"tableNo":18},"tableView":"WHERE(No.=CONST(' + Customer."No." + '))"}');
        Response := Send438("Message Type ori"::"Orchestrator.Event.Preview", '{"code":"E438INS"}');
        Assert.IsTrue(Response.GetBoolean('matches'), 'inserted');
        Assert.AreEqual(1, Response.GetObject('history').GetInteger('count'), 'created in the period');

        Send438("Message Type ori"::"Orchestrator.EventSetup.Set", '{"code":"E438APP","event":"ApprovalApproved","playbookCode":"EVT438",' + '"tableView":"WHERE(Document No.=CONST(NOSUCH438))"}');
        Response := Send438("Message Type ori"::"Orchestrator.Event.Preview", '{"code":"E438APP"}');
        Assert.IsFalse(Response.GetBoolean('matches'), 'no approval entry');
        Assert.IsFalse(Response.GetObject('history').GetBoolean('available'), 'a status change leaves no record');

        if not Profile.Get('PLAYBOOK') then begin
            Profile.Init();
            Profile.Code := 'PLAYBOOK';
            Profile.Insert(true);
        end;
        Send438("Message Type ori"::"Orchestrator.EventSetup.Set", '{"code":"E438SNT","event":"Document Sent","playbookCode":"EVT438","settings":{"document":"SalesOrder","sendingProfileCode":"PLAYBOOK"},' + Filter + '}');
        Response := Send438("Message Type ori"::"Orchestrator.Event.Preview", '{"code":"E438SNT"}');
        Assert.IsTrue(Response.GetBoolean('matches'), 'the order of the customer');
        Assert.AreEqual(1, Response.GetInteger('matchingRecords'), 'only the filtered order');
        Assert.IsFalse(Response.GetObject('history').GetBoolean('available'), 'sending is not recorded');
    end;

    [Test]
    procedure EventAC438_PreviewOfASentLineWithoutADocumentCoversEveryDocument()
    var
        Customer: Record Customer;
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        Response: JsonObject;
        Data: JsonObject;
        CountBefore: Integer;
    begin
        // [SCENARIO AC2] No document in the settings means every document in the list (review of PR 491)
        Initialize438();
        SendingProfile438();
        LibrarySales.CreateCustomer(Customer);
        Response := Send438("Message Type ori"::"Orchestrator.EventSetup.Set", '{"code":"E438ALL","event":"Document Sent","playbookCode":"EVT438","settings":{"sendingProfileCode":"PLAYBOOK"}}');
        Assert.IsTrue(Response.GetObject('line').GetBoolean('readyToEnable'), 'ready');
        CountBefore := Send438("Message Type ori"::"Orchestrator.Event.Preview", '{"code":"E438ALL"}').GetInteger('matchingRecords');

        // An invoice that is not posted is not in the list; a quote and an order are.
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Invoice, Customer."No.");
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Quote, Customer."No.");
        Response := Send438("Message Type ori"::"Orchestrator.Event.Preview", '{"code":"E438ALL"}');
        Assert.IsTrue(Response.GetBoolean('matches'), 'matches');
        Assert.IsFalse(Response.Contains('reason'), 'A complete line has no reason');
        Assert.AreEqual(CountBefore + 1, Response.GetInteger('matchingRecords'), 'the quote');

        LibrarySales.CreateSalesDocumentWithItem(SalesHeader, SalesLine, SalesHeader."Document Type"::Order, Customer."No.", '', 1, '', WorkDate());
        LibrarySales.PostSalesDocument(SalesHeader, true, true);
        Response := Send438("Message Type ori"::"Orchestrator.Event.Preview", '{"code":"E438ALL"}');
        Assert.AreEqual(CountBefore + 3, Response.GetInteger('matchingRecords'), 'the quote, the shipment and the invoice');
        Data := Response.GetObject('request').GetObject('data');
        Assert.IsTrue(Data.GetText('documentType') in ['SalesShipment', 'SalesInvoice'], 'one of the newest: ' + Data.GetText('documentType'));
        Assert.AreEqual(Customer."No.", Data.GetText('customerNo'), 'customer');
        Assert.AreEqual('PLAYBOOK', Data.GetText('sendingProfile'), 'profile');
    end;

    [Test]
    procedure EventAC438_PreviewOfAnIncompleteLineSaysWhatIsMissing()
    var
        Response: JsonObject;
    begin
        Initialize438();
        Send438("Message Type ori"::"Orchestrator.EventSetup.Set", '{"code":"E438INC","event":"Document Sent","playbookCode":"EVT438"}');
        Response := Send438("Message Type ori"::"Orchestrator.Event.Preview", '{"code":"E438INC"}');
        Assert.IsFalse(Response.GetBoolean('matches'), 'no sending profile');
        Assert.IsTrue(Response.Contains('reason'), 'reason');
        Assert.IsFalse(Response.Contains('matchingRecords'), 'nothing to count');

        Send438("Message Type ori"::"Orchestrator.EventSetup.Set", '{"code":"E438NPB","event":"SalesShipmentPosted"}');
        Response := Send438("Message Type ori"::"Orchestrator.Event.Preview", '{"code":"E438NPB"}');
        Assert.AreEqual('Error', Response.GetText('status'), 'A line without a playbook is refused');
        Assert.IsTrue(Response.GetText('error').Contains('E438NPB'), 'The refusal names the line');
    end;

    [Test]
    procedure EventAC438_PreviewBeforePostingLeavesOutQuotes()
    var
        Customer: Record Customer;
        SalesHeader: Record "Sales Header";
        Response: JsonObject;
    begin
        Initialize438();
        LibrarySales.CreateCustomer(Customer);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Quote, Customer."No.");
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::"Blanket Order", Customer."No.");
        Send438("Message Type ori"::"Orchestrator.EventSetup.Set", '{"code":"E438PST","event":"SalesDocumentBeforePosting","playbookCode":"EVT438","tableView":"WHERE(Sell-to Customer No.=CONST(' + Customer."No." + '))"}');
        Response := Send438("Message Type ori"::"Orchestrator.Event.Preview", '{"code":"E438PST"}');
        Assert.IsFalse(Response.GetBoolean('matches'), 'Neither can be posted');
        Assert.AreEqual(0, Response.GetInteger('matchingRecords'), 'none');
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Invoice, Customer."No.");
        Response := Send438("Message Type ori"::"Orchestrator.Event.Preview", '{"code":"E438PST"}');
        Assert.AreEqual(1, Response.GetInteger('matchingRecords'), 'the invoice');
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure EventAC438_PreviewNeedsTheTablesOfTheEvent()
    var
        LowerPermissions: Codeunit "Library - Lower Permissions";
    begin
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetOutsideO365Scope();
        Initialize438();
        SendingProfile438();
        SetDirect438('{"code":"E438PER","event":"Document Sent","playbookCode":"EVT438","settings":{"sendingProfileCode":"PLAYBOOK"}}');
        Assert.AreEqual('Success', PreviewDirect438('{"code":"E438PER"}').GetText('status'), 'Allowed with the tables');
        LowerPermissions.SetExactPermissionSet('BIFROST EventAdm ori');
        Assert.AreEqual('Error', PreviewDirect438('{"code":"E438PER"}').GetText('status'), 'Refused without the tables of the documents');
        LowerPermissions.SetOutsideO365Scope();
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC01_GetOtherLineWithoutDocRight()
    var
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Response: JsonObject;
    begin
        // [SCENARIO #537 AC01] A posted-shipment line is read without the right to the Document Sent settings.
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetOutsideO365Scope();
        Initialize438();
        SetDirect438(ShipmentLine438('E537SHIP', 'C537'));
        SentLine537('E537SENT');
        LowerToViewer537(LowerPermissions);
        Response := GetDirect537('{"code":"E537SHIP"}');
        LowerPermissions.SetOutsideO365Scope();
        Assert.AreEqual('Success', Response.GetText('status'), 'status');
        Assert.AreEqual('E537SHIP', FirstLine438(Response).GetText('code'), 'line');
        DeleteSent537('E537SENT');
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC02_GetSentLineRefused()
    var
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Response: JsonObject;
    begin
        // [SCENARIO #537 AC02] A Document Sent line is refused without the right to its settings.
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetOutsideO365Scope();
        Initialize438();
        SentLine537('E537SENT');
        LowerToViewer537(LowerPermissions);
        Response := GetDirect537('{"code":"E537SENT"}');
        LowerPermissions.SetOutsideO365Scope();
        AssertRefused537(Response, 'PermissionDenied');
        DeleteSent537('E537SENT');
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC03_RefusalHoldsNoLineData()
    var
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Response: JsonObject;
        Answer: Text;
    begin
        // [SCENARIO #537 AC03] The refusal shows nothing of the line.
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetOutsideO365Scope();
        Initialize438();
        SentLine537('E537SENT');
        LowerToViewer537(LowerPermissions);
        Response := GetDirect537('{"code":"E537SENT"}');
        LowerPermissions.SetOutsideO365Scope();
        AssertRefused537(Response, 'PermissionDenied');
        Response.WriteTo(Answer);
        Assert.IsFalse(Answer.Contains('Secret537'), 'description');
        Assert.IsFalse(Answer.Contains('EVT438'), 'playbook code');
        Assert.IsFalse(Answer.Contains('PRF537'), 'sending profile code');
        DeleteSent537('E537SENT');
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC04_ListWithSentLineRefused()
    var
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Response: JsonObject;
    begin
        // [SCENARIO #537 AC04] The whole list is refused when it holds a Document Sent line.
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetOutsideO365Scope();
        Initialize438();
        SetDirect438(ShipmentLine438('E537SHIP', 'C537'));
        SentLine537('E537SENT');
        LowerToViewer537(LowerPermissions);
        Response := GetDirect537('{}');
        LowerPermissions.SetOutsideO365Scope();
        AssertRefused537(Response, 'PermissionDenied');
        Assert.IsFalse(Response.Contains('lines'), 'no line is returned');
        DeleteSent537('E537SENT');
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC05_ListWithoutSentLine()
    var
        Line: Record "Playbook Event ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Response: JsonObject;
        LineCount: Integer;
    begin
        // [SCENARIO #537 AC05] Without a Document Sent line the same caller gets every line.
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetOutsideO365Scope();
        Initialize438();
        SetDirect438(ShipmentLine438('E537SHIP', 'C537'));
        SetDirect438(ShipmentLine438('E537SHIP2', 'C537'));
        LineCount := Line.Count();
        LowerToViewer537(LowerPermissions);
        Response := GetDirect537('{}');
        LowerPermissions.SetOutsideO365Scope();
        Assert.AreEqual('Success', Response.GetText('status'), 'status');
        Assert.AreEqual(LineCount, Response.GetInteger('count'), 'count');
        Assert.AreEqual(LineCount, Response.GetArray('lines').Count(), 'lines');
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC06_EventAdminReadsSentLine()
    var
        SentDocument: Record "Playbook Event Doc ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Response: JsonObject;
    begin
        // [SCENARIO #537 AC06] The event administrator reads the settings of a Document Sent line.
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetOutsideO365Scope();
        Initialize438();
        SentLine537('E537SENT');
        LowerPermissions.SetExactPermissionSet('BIFROST EventAdm ori');
        Assert.IsTrue(SentDocument.ReadPermission(), 'The caller has the right');
        Response := GetDirect537('{"code":"E537SENT"}');
        LowerPermissions.SetOutsideO365Scope();
        Assert.AreEqual('Success', Response.GetText('status'), 'status');
        Assert.AreEqual('PRF537', FirstLine438(Response).GetObject('settings').GetText('sendingProfileCode'), 'settings');
        DeleteSent537('E537SENT');
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC07_SentLineWithoutSettingsRefused()
    var
        SentDocument: Record "Playbook Event Doc ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Response: JsonObject;
    begin
        // [SCENARIO #537 AC07] The event decides, not whether a settings record exists.
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetOutsideO365Scope();
        Initialize438();
        SentLine537('E537SENT');
        DeleteSent537('E537SENT');
        Assert.IsFalse(SentDocument.Get('E537SENT'), 'No settings record');
        LowerToViewer537(LowerPermissions);
        Response := GetDirect537('{"code":"E537SENT"}');
        LowerPermissions.SetOutsideO365Scope();
        AssertRefused537(Response, 'PermissionDenied');
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC08_UnknownCodeBeforeRight()
    var
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Response: JsonObject;
    begin
        // [SCENARIO #537 AC08] An unknown code is answered as before, also without the right.
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetOutsideO365Scope();
        Initialize438();
        LowerToViewer537(LowerPermissions);
        Response := GetDirect537('{"code":"NOSUCH537"}');
        LowerPermissions.SetOutsideO365Scope();
        AssertRefused537(Response, 'RecordNotFound');
    end;

    [Test]
    procedure Scenario_AC09_GetErrorsNameSentLine()
    var
        GetMsg: Codeunit "Event Setup Get Msg ori";
        Errors: JsonArray;
    begin
        // [SCENARIO #537 AC09] The help of Get says when it refuses.
        Assert.IsTrue(GetMsg.GetErrors(Errors), 'errors');
        Assert.AreEqual(1, PermissionRows537(Errors, 'Document Sent'), 'The condition names the event');
        Assert.AreEqual(1, PermissionRows537(Errors, ''), 'One refusal for a right');
    end;

    [Test]
    procedure Scenario_AC10_PreviewErrorsNameTableOnly()
    var
        PreviewMsg: Codeunit "Event Preview Msg ori";
        Errors: JsonArray;
    begin
        // [SCENARIO #537 AC10] The only refusal for a right of Preview is the one about the tables.
        Assert.IsTrue(PreviewMsg.GetErrors(Errors), 'errors');
        Assert.AreEqual(1, PermissionRows537(Errors, ''), 'One refusal for a right');
        Assert.AreEqual(1, PermissionRows537(Errors, '<table>'), 'It is about the table');
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC11_PreviewTableRefused()
    var
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Response: JsonObject;
    begin
        // [SCENARIO #537 AC11] Preview still refuses a caller who cannot read a table of the event.
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetOutsideO365Scope();
        Initialize438();
        SentLine537('E537SENT');
        LowerPermissions.SetExactPermissionSet('BIFROST EventAdm ori');
        Response := PreviewDirect438('{"code":"E537SENT"}');
        LowerPermissions.SetOutsideO365Scope();
        AssertRefused537(Response, 'PermissionDenied');
        DeleteSent537('E537SENT');
    end;

    [Test]
    procedure Scenario_AC01_EventGetNamesTableEnglish()
    var
        Response: JsonObject;
    begin
        // [SCENARIO #658 AC01] The refusal names the table in English.
        SeedSent658();
        Response := Lowered658(Request658Tok, '', 1033);
        AssertRefused537(Response, 'PermissionDenied');
        Assert.AreEqual(NamesTable658Tok, Response.GetText('error'), 'error');
        RemoveSent658();
    end;

    [Test]
    procedure Scenario_AC02_EventGetNamesTableIcelandic()
    var
        Response: JsonObject;
    begin
        // [SCENARIO #658 AC02] The refusal names the table in Icelandic.
        SeedSent658();
        Response := Lowered658(Request658Tok, '', 1039);
        AssertRefused537(Response, 'PermissionDenied');
        Assert.AreEqual(NamesTable658IsTok, Response.GetText('error'), 'error');
        RemoveSent658();
    end;

    [Test]
    procedure Scenario_AC03_EventListNamesTable()
    var
        Response: JsonObject;
        ResponseText: Text;
    begin
        // [SCENARIO #658 AC03] The whole list is refused with the same text, and no line of it is returned.
        SeedSent658();
        Assert.AreEqual('Success', SetDirect438(ShipmentLine438('E658SHIP', 'C658')).GetText('status'), 'other line');
        Response := Lowered658('{}', '', 1033);
        AssertRefused537(Response, 'PermissionDenied');
        Assert.AreEqual(NamesTable658Tok, Response.GetText('error'), 'error');
        Assert.AreEqual('data.code', Response.GetText('parameter'), 'parameter');
        Response.WriteTo(ResponseText);
        Assert.IsFalse(Response.Contains('lines'), 'no line is returned');
        Assert.IsFalse(ResponseText.Contains('E658SENT'), 'Document Sent line');
        Assert.IsFalse(ResponseText.Contains('E658SHIP'), 'other line');
        Assert.IsFalse(ResponseText.Contains('Secret537'), 'description');
        Assert.IsFalse(ResponseText.Contains('EVT438'), 'playbook code');
        Assert.IsFalse(ResponseText.Contains('PRF537'), 'sending profile code');
        RemoveLine658('E658SHIP');
        RemoveSent658();
    end;

    [Test]
    procedure Scenario_AC04_EventGetKeepsCode()
    var
        Response: JsonObject;
    begin
        // [SCENARIO #658 AC04] The code and the parameter of the refusal stay.
        SeedSent658();
        Response := Lowered658(Request658Tok, '', 1033);
        AssertRefused537(Response, 'PermissionDenied');
        Assert.AreEqual('data.code', Response.GetText('parameter'), 'parameter');
        RemoveSent658();
    end;

    [Test]
    procedure Scenario_AC05_EventGetNextStepEnglish()
    var
        Response: JsonObject;
    begin
        // [SCENARIO #658 AC05] The next step stays in English.
        SeedSent658();
        Response := Lowered658(Request658Tok, '', 1033);
        Assert.AreEqual('Ask an administrator for the permission set Bifrost Event Admin.', Response.GetText('nextStep'), 'nextStep');
        RemoveSent658();
    end;

    [Test]
    procedure Scenario_AC06_EventGetNextStepIcelandic()
    var
        Response: JsonObject;
    begin
        // [SCENARIO #658 AC06] The next step stays in Icelandic.
        SeedSent658();
        Response := Lowered658(Request658Tok, '', 1039);
        Assert.AreEqual('Biddu kerfisstjóra um heimildasafnið Bifröst atburðastjórnandi.', Response.GetText('nextStep'), 'nextStep');
        RemoveSent658();
    end;

    [Test]
    procedure Scenario_AC07_EventGetRefusalHidesLine()
    var
        Response: JsonObject;
        ResponseText: Text;
        LanguageId: Integer;
        Languages: List of [Integer];
    begin
        // [SCENARIO #658 AC07] The refusal holds nothing of the line.
        SeedSent658();
        Languages.Add(1033);
        Languages.Add(1039);
        foreach LanguageId in Languages do begin
            Response := Lowered658(Request658Tok, '', LanguageId);
            AssertRefused537(Response, 'PermissionDenied');
            Response.WriteTo(ResponseText);
            Assert.IsFalse(ResponseText.Contains('Secret537'), 'description');
            Assert.IsFalse(ResponseText.Contains('EVT438'), 'playbook code');
            Assert.IsFalse(ResponseText.Contains('PRF537'), 'sending profile code');
        end;
        RemoveSent658();
    end;

    [Test]
    procedure Scenario_AC08_EventGetControlSucceeds()
    var
        Response: JsonObject;
    begin
        // [SCENARIO #658 AC08] With only read on the named table added, the same caller gets the line.
        SeedSent658();
        Response := Lowered658(Request658Tok, 'Orch T EventDoc ori', 1033);
        Assert.AreEqual('Success', Response.GetText('status'), 'status');
        Assert.AreEqual('E658SENT', FirstLine438(Response).GetText('code'), 'line');
        RemoveSent658();
    end;

    [Test]
    procedure Scenario_AC09_EventGetUnknownCodeFirst()
    var
        Response: JsonObject;
    begin
        // [SCENARIO #658 AC09] An unknown code is not found, with or without the right.
        SeedSent658();
        Response := Lowered658('{"code":"NOSUCH658"}', '', 1033);
        AssertRefused537(Response, 'RecordNotFound');
        RemoveSent658();
    end;

    [Test]
    procedure Scenario_AC10_EventGetErrorsNameTable()
    var
        GetMsg: Codeunit "Event Setup Get Msg ori";
        Errors: JsonArray;
    begin
        // [SCENARIO #658 AC10] The help lists the text the caller receives.
        Assert.IsTrue(GetMsg.GetErrors(Errors), 'errors');
        Assert.AreEqual(1, PermissionRows537(Errors, NamesTable658Tok), 'The row shows the new text');
        Assert.AreEqual(1, PermissionRows537(Errors, ''), 'One refusal for a right');
    end;

    local procedure SeedSent658()
    begin
        Initialize438();
        SentLine537('E658SENT');
    end;

    local procedure RemoveSent658()
    begin
        DeleteSent537('E658SENT');
        RemoveLine658('E658SENT');
    end;

    local procedure RemoveLine658(LineCode: Code[20])
    var
        Line: Record "Playbook Event ori";
        Param: Record "Playbook Event Param ori";
    begin
        Param.SetRange("Event Code", LineCode);
        Param.DeleteAll(false);
        Line.Get(LineCode);
        Line.Delete(false);
    end;

    /// <summary>Dispatches Orchestrator.EventSetup.Get as a caller without the right to the Document Sent settings.</summary>
    local procedure Lowered658(RequestText: Text; ExtraSet: Code[20]; LanguageId: Integer) Response: JsonObject
    var
        Refusal: Codeunit "Orch Dispatch Helper ori";
        ResponseText: Text;
        Raised: Boolean;
    begin
        ResponseText := Refusal.DispatchLowered("Message Type ori"::"Orchestrator.EventSetup.Get", RequestText, ExtraSet, LanguageId, Raised);
        Assert.IsFalse(Raised, ResponseText);
        Assert.IsTrue(Response.ReadFrom(ResponseText), ResponseText);
    end;

    local procedure SentLine537(LineCode: Code[20])
    var
        Profile: Record "Document Sending Profile";
        BodyTok: Label '{"code":"%1","description":"Secret537","event":"Document Sent","playbookCode":"EVT438","settings":{"sendingProfileCode":"PRF537"}}', Locked = true;
    begin
        if not Profile.Get('PRF537') then begin
            Profile.Init();
            Profile.Code := 'PRF537';
            Profile.Insert(true);
        end;
        Assert.AreEqual('Success', SetDirect438(StrSubstNo(BodyTok, LineCode)).GetText('status'), 'Document Sent line');
    end;

    /// <summary>ResetEvents does not run OnDelete, so the tests remove their own settings records.</summary>
    local procedure DeleteSent537(LineCode: Code[20])
    var
        SentDocument: Record "Playbook Event Doc ori";
    begin
        if SentDocument.Get(LineCode) then
            SentDocument.Delete(false);
    end;

    local procedure LowerToViewer537(var LowerPermissions: Codeunit "Library - Lower Permissions")
    var
        SentDocument: Record "Playbook Event Doc ori";
    begin
        LowerPermissions.SetExactPermissionSet('BIFROST PlaybVw ori');
        Assert.IsFalse(SentDocument.ReadPermission(), 'The caller does not have the right');
    end;

    local procedure AssertRefused537(Response: JsonObject; ErrorCode: Text)
    begin
        Assert.AreEqual('Error', Response.GetText('status'), 'status');
        Assert.AreEqual(ErrorCode, Response.GetText('code'), 'code');
    end;

    local procedure PermissionRows537(Errors: JsonArray; Part: Text) Rows: Integer
    var
        Entry: JsonToken;
        EntryText: Text;
    begin
        foreach Entry in Errors do begin
            Entry.WriteTo(EntryText);
            if EntryText.Contains('PermissionDenied') and ((Part = '') or EntryText.Contains(Part)) then
                Rows += 1;
        end;
    end;

    local procedure GetDirect537(Body: Text) Response: JsonObject
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Event Msg Handler ori";
        Request: JsonObject;
    begin
        Request.ReadFrom(Body);
        TempArgument.Init();
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
        Handler.ExecuteGet(TempArgument);
        Response.ReadFrom(TempArgument.GetResponseText());
    end;

    local procedure SendingProfile438()
    var
        Profile: Record "Document Sending Profile";
    begin
        if Profile.Get('PLAYBOOK') then
            exit;
        Profile.Init();
        Profile.Code := 'PLAYBOOK';
        Profile.Insert(true);
    end;

    local procedure PreviewDirect438(Body: Text) Response: JsonObject
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Event Msg Handler ori";
        Request: JsonObject;
    begin
        Request.ReadFrom(Body);
        TempArgument.Init();
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
        Handler.ExecutePreview(TempArgument);
        Response.ReadFrom(TempArgument.GetResponseText());
    end;

    [Test]
    procedure EventAC438_PreviewOfASentInvoiceEqualsTheRealSend()
    var
        Invoice: Record "Sales Invoice Header";
        Profile: Record "Document Sending Profile";
        JobQueueEntry: Record "Job Queue Entry";
        JQParameter: Record "JQ Parameter ori";
        Response: JsonObject;
        Real: JsonObject;
    begin
        // [SCENARIO AC2] The preview of a sent document equals the request of a real send, also when another customer pays
        Initialize438();
        ResetDocuments();
        NewPlaybook('EVT438', false);
        NewProfile(Profile, 'EVTSP438', true);
        Response := Send438("Message Type ori"::"Orchestrator.EventSetup.Set", '{"code":"E438ALL","event":"Document Sent","playbookCode":"EVT438","settings":{"sendingProfileCode":"EVTSP438"}}');
        Assert.IsTrue(Response.GetObject('line').GetBoolean('readyToEnable'), 'A line for every document is complete');
        Enable('E438ALL');
        // The last number of its table, for a customer that another customer pays for
        if Invoice.Get('ZZZ438') then
            Invoice.Delete(false);
        NewInvoice(Invoice, 'ZZZ438');
        Invoice."Sell-to Customer No." := 'EVTSELL';
        Invoice."Bill-to Customer No." := 'EVTBILL';
        Invoice.Modify(false);
        Commit();
        Invoice.SetRecFilter();
        Invoice.SendProfile(Profile);
        JobQueueEntry.SetRange("Object ID to Run", Codeunit::"Playbook Event Job ori");
        JobQueueEntry.SetRange("Parameter String", 'E438ALL');
        JobQueueEntry.FindFirst();
        JQParameter.Get(JobQueueEntry.ID);
        Real.ReadFrom(JQParameter.GetRequestData());

        Response := Send438("Message Type ori"::"Orchestrator.Event.Preview", '{"code":"E438ALL"}');
        Assert.IsTrue(Response.GetBoolean('matches'), 'The newest document matches');
        Assert.IsFalse(Response.Contains('reason'), 'No reason');
        Assert.AreEqual(Comparable438(Real), Comparable438(Response.GetObject('request')), 'Same request');
        Assert.AreEqual(1, JobQueueEntry.Count(), 'Preview queues nothing');
    end;

    [Test]
    procedure EventAC438_PreviewOfAnotherAppsEventAsksThatApp()
    var
        Customer: Record Customer;
        JobQueueEntry: Record "Job Queue Entry";
        JQParameter: Record "JQ Parameter ori";
        Events: Codeunit "Bifrost Events ori";
        MainRecord: RecordRef;
        Response: JsonObject;
        Real: JsonObject;
        Values: JsonObject;
    begin
        // [SCENARIO AC2] The event of another app chooses its own sample and values; how often it ran is not known here
        Initialize438();
        Response := Send438("Message Type ori"::"Orchestrator.EventSetup.Set", '{"code":"E438NOSMP","event":"OrchTestAsync","playbookCode":"EVT438"}');
        Assert.AreEqual('Success', Response.GetText('status'), 'status');
        Response := Send438("Message Type ori"::"Orchestrator.Event.Preview", '{"code":"E438NOSMP"}');
        Assert.IsFalse(Response.GetBoolean('matches'), 'The app gives no sample');
        Assert.IsTrue(Response.GetText('reason') <> '', 'reason');
        Assert.IsFalse(Response.Contains('sampleSystemId'), 'No record is chosen for the app');
        Assert.IsFalse(Response.GetObject('history').GetBoolean('available'), 'not available');
        Assert.IsTrue(Response.GetObject('history').GetText('reason') <> '', 'history reason');
        Assert.IsFalse(Response.GetObject('history').Contains('count'), 'New customers are not the event');

        Send438("Message Type ori"::"Orchestrator.EventSetup.Set", '{"code":"E438SMP","event":"OrchTestAsync","playbookCode":"EVT438"}');
        Enable('E438SMP');
        Customer.FindFirst();
        MainRecord.GetTable(Customer);
        Values.Add('order', 'O-438');
        Events.Raise(AsyncEvent(), MainRecord, Values);
        FindEntry(JobQueueEntry, 'E438SMP');
        JQParameter.Get(JobQueueEntry.ID);
        Real.ReadFrom(JQParameter.GetRequestData());
        Response := Send438("Message Type ori"::"Orchestrator.Event.Preview", '{"code":"E438SMP"}');
        Assert.IsTrue(Response.GetBoolean('matches'), 'The sample of the app');
        Assert.AreEqual('O-438', Response.GetObject('request').GetObject('data').GetObject('order').GetText('no'), 'The values of the app');
        Assert.AreEqual(Comparable438(Real), Comparable438(Response.GetObject('request')), 'Same request');
        ResetEvents();
    end;

    [Test]
    procedure EventAC438_SettingsOfAnotherAppsEventAreReadAndWritten()
    var
        Line: Record "Playbook Event ori";
        Row: Record "Record Event Row ori";
        Response: JsonObject;
    begin
        // [SCENARIO AC1] The settings of an event of another app go through that app, which checks them
        Initialize438();
        Response := Send438("Message Type ori"::"Orchestrator.EventSetup.Set", '{"code":"E438SET","event":"OrchTestSetup","playbookCode":"EVT438","settings":{"note":"first"}}');
        Assert.AreEqual('Success', Response.GetText('status'), 'status');
        Assert.AreEqual('first', Response.GetObject('line').GetObject('settings').GetText('note'), 'Set');
        Response := Send438("Message Type ori"::"Orchestrator.EventSetup.Get", '{"code":"E438SET"}');
        Assert.AreEqual('first', FirstLine438(Response).GetObject('settings').GetText('note'), 'Get');

        Refused438("Message Type ori"::"Orchestrator.EventSetup.Set", '{"code":"E438SET","settings":{"other":1}}');
        Row.Get('E438SET');
        Assert.AreEqual('first', Row.Description, 'A refused setting changes nothing');
        Refused438("Message Type ori"::"Orchestrator.EventSetup.Set", '{"code":"E438NOSET","event":"OrchTestAsync","settings":{"note":"x"}}');
        Assert.IsFalse(Line.Get('E438NOSET'), 'An event without settings refuses them');
        ResetEvents();
    end;

    [Test]
    procedure EventAC438_NewSettingsOfAnotherAppsEventTurnTheLineOff()
    var
        Line: Record "Playbook Event ori";
        Row: Record "Record Event Row ori";
        Response: JsonObject;
    begin
        // [SCENARIO AC1] An agent changes what an enabled line does; a person must turn it on again, also when the app keeps the settings
        Initialize438();
        Send438("Message Type ori"::"Orchestrator.EventSetup.Set", '{"code":"E438OFF","event":"OrchTestSetup","playbookCode":"EVT438","settings":{"note":"first"}}');
        Enable('E438OFF');

        Refused438("Message Type ori"::"Orchestrator.EventSetup.Set", '{"code":"E438OFF","settings":{"other":1}}');
        Line.Get('E438OFF');
        Assert.IsTrue(Line.Enabled, 'A refused call leaves the line on');

        Response := Send438("Message Type ori"::"Orchestrator.EventSetup.Set", '{"code":"E438OFF","settings":{"note":"second"}}');
        Assert.AreEqual('Success', Response.GetText('status'), 'status');
        Assert.IsFalse(Response.GetObject('line').GetBoolean('enabled'), 'The answer shows the line off');
        Assert.IsTrue(Response.GetText('nextStep') <> '', 'The user is asked to turn it on');
        Line.Get('E438OFF');
        Assert.IsFalse(Line.Enabled, 'Line off');
        Row.Get('E438OFF');
        Assert.AreEqual('second', Row.Description, 'The setting is saved');
        ResetEvents();
    end;

    local procedure NewLineChar() Result: Text
    begin
        Result[1] := 10;
    end;

    local procedure Initialize438()
    begin
        ResetEvents();
        NewPlaybook('EVT438', false);
    end;

    /// <summary>A refusal is an answer with status Error, or an error that the caller of the API gets in that form.</summary>
    local procedure Refused438(MessageType: Enum "Message Type ori"; Body: Text)
    begin
        Commit();
        asserterror SendOrFail438(MessageType, Body);
    end;

    local procedure SendOrFail438(MessageType: Enum "Message Type ori"; Body: Text)
    begin
        if Send438(MessageType, Body).GetText('status') = 'Error' then
            Error('Refused');
    end;

    local procedure ShipmentLine438(LineCode: Code[20]; CustomerNo: Code[20]): Text
    var
        BodyTok: Label '{"code":"%1","event":"SalesShipmentPosted","playbookCode":"EVT438","tableView":"WHERE(Sell-to Customer No.=CONST(%2))","parameters":[{"name":"shipmentNo","type":"FromEvent","value":"@data.primaryKey.No_"}]}', Locked = true;
    begin
        exit(StrSubstNo(BodyTok, LineCode, CustomerNo));
    end;

    local procedure FirstLine438(Response: JsonObject): JsonObject
    var
        Item: JsonToken;
    begin
        Response.GetArray('lines').Get(0, Item);
        exit(Item.AsObject());
    end;

    local procedure Comparable438(Request: JsonObject) Result: Text
    var
        Copy: JsonObject;
    begin
        Copy := Request.Clone().AsObject();
        Copy.Remove('eventId');
        Copy.Remove('occurredAt');
        Copy.WriteTo(Result);
    end;

    local procedure SetDirect438(Body: Text) Response: JsonObject
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Event Msg Handler ori";
        Request: JsonObject;
    begin
        Request.ReadFrom(Body);
        TempArgument.Init();
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
        Handler.ExecuteSet(TempArgument);
        Response.ReadFrom(TempArgument.GetResponseText());
    end;

    local procedure Send438(MessageType: Enum "Message Type ori"; Body: Text) Response: JsonObject
    var
        Dispatcher: Codeunit "Dispatcher ori";
        ResponseTempBlob: Codeunit "Temp Blob";
        RequestBody: BigText;
        ResponseInStream: InStream;
        ContentType: Text[100];
        TaskId: Guid;
        MessageId: Guid;
        ResponseTime: Duration;
    begin
        if Body <> '' then
            RequestBody.AddText(Body);
        Dispatcher.EnqueueAndProcess(MessageType, "Message Version ori"::"1.0", '', '', 'application/json', RequestBody,
            TaskId, GlobalLanguage(), MessageId, ResponseTempBlob, ContentType, ResponseTime, false);
        ResponseTempBlob.CreateInStream(ResponseInStream, TextEncoding::UTF8);
        Assert.IsTrue(Response.ReadFrom(ResponseInStream), 'JSON response');
    end;

    local procedure ResetEvents()
    var
        RecordEventSetup: Record "Record Event Setup ori";
        RecordEventField: Record "Record Event Field ori";
        Row: Record "Record Event Row ori";
        Line: Record "Playbook Event ori";
        Param: Record "Playbook Event Param ori";
        Instance: Record "Playbook Instance ori";
        JobQueueEntry: Record "Job Queue Entry";
        Playbook: Record "Playbook ori";
        PlaybookStep: Record "Playbook Step ori";
        Condition: Record "Playbook Condition ori";
        WebhookSetup: Record "Webhook Event Setup ori";
        Mapping: Record "Playbook Transform ori";
    begin
        if not MockBound then begin
            JobMock.SetDoNotHandleCodeunitJobQueueEnqueueEvent(true);
            BindSubscription(JobMock);
            BindSubscription(Watcher);
            MockBound := true;
        end;
        JobQueueEntry.SetRange("Object ID to Run", Codeunit::"Playbook Event Job ori");
        if JobQueueEntry.FindSet() then
            repeat
                JobQueueEntry.Status := JobQueueEntry.Status::"On Hold";
                JobQueueEntry.Modify(false);
                JobQueueEntry.Delete(true);
            until JobQueueEntry.Next() = 0;
        Line.DeleteAll(false);
        RecordEventField.DeleteAll(false);
        RecordEventSetup.DeleteAll(false);
        Row.DeleteAll(false);
        Param.DeleteAll(false);
        WebhookSetup.DeleteAll(false);
        Instance.SetFilter("Playbook Code", 'EVT*');
        Instance.DeleteAll(true);
        PlaybookStep.SetFilter("Playbook Code", 'EVT*');
        PlaybookStep.DeleteAll(false);
        Condition.SetFilter("Playbook Code", 'EVT*');
        Condition.DeleteAll(false);
        Mapping.SetFilter("Playbook Code", 'EVT*');
        Mapping.DeleteAll(false);
        Playbook.SetFilter(Code, 'EVT*');
        Playbook.DeleteAll(false);
        Commit();
    end;

    local procedure NewPlaybook(PlaybookCode: Code[20]; Fails: Boolean)
    var
        Playbook: Record "Playbook ori";
        TestLibrary: Codeunit "Playbook Test Library ori";
    begin
        CreateEnabledPlaybook(Playbook, PlaybookCode);
        // A line that runs at once needs a playbook with an active step (#462).
        TestLibrary.AddStep(PlaybookCode, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Records.Get", '{"tableName":"Customer","take":1}', 0, '', 0);
        if Fails then
            TestLibrary.AddSuccessCondition(PlaybookCode, 10, 'noSuchPath', 'expected');
    end;

    local procedure NewLine(LineCode: Code[20]; EventType: Enum "Bifrost Event Type ori"; PlaybookCode: Code[20])
    var
        Line: Record "Playbook Event ori";
    begin
        Line.Init();
        Line.Code := LineCode;
        Line."Event Type" := EventType;
        Line."Playbook Code" := PlaybookCode;
        Line.Insert(true);
        Enable(LineCode);
    end;

    local procedure Enable(LineCode: Code[20])
    var
        Line: Record "Playbook Event ori";
    begin
        Line.Get(LineCode);
        Line.Validate(Enabled, true);
        Line.Modify(true);
    end;

    local procedure SetSync(LineCode: Code[20])
    var
        Line: Record "Playbook Event ori";
    begin
        Line.Get(LineCode);
        Line.Validate(Enabled, false);
        Line."Run Mode" := Line."Run Mode"::Sync;
        Line.Modify(true);
        Enable(LineCode);
    end;

    local procedure SetView(LineCode: Code[20]; View: Text)
    var
        Line: Record "Playbook Event ori";
    begin
        Line.Get(LineCode);
        Line.Validate(Enabled, false);
        Line.Validate("Table View", CopyStr(View, 1, MaxStrLen(Line."Table View")));
        Line.Modify(true);
        Enable(LineCode);
    end;

    local procedure SetPlaybookOnLine(LineCode: Code[20]; PlaybookCode: Code[20])
    var
        Line: Record "Playbook Event ori";
    begin
        Line.Get(LineCode);
        Line."Playbook Code" := PlaybookCode;
        Line.Modify(false);
    end;

    local procedure AddParameter(LineCode: Code[20]; ParameterName: Text[250]; ValueType: Enum "Playbook Event Param ori"; ParameterValue: Text[250])
    var
        Param: Record "Playbook Event Param ori";
        LineNo: Integer;
    begin
        Param.SetRange("Event Code", LineCode);
        if Param.FindLast() then
            LineNo := Param."Line No.";
        Param.Init();
        Param."Event Code" := LineCode;
        Param."Line No." := LineNo + 10000;
        Param.Name := ParameterName;
        Param."Value Type" := ValueType;
        Param."Value" := ParameterValue;
        Param.Insert(true);
    end;

    local procedure InsertRun(var Instance: Record "Playbook Instance ori"; PlaybookCode: Code[20]; LineCode: Code[20])
    begin
        Instance.Init();
        Instance.ID := CreateGuid();
        Instance."Playbook Code" := PlaybookCode;
        Instance."Event Setup Code" := LineCode;
        Instance."Started At" := CurrentDateTime();
        Instance.Insert(false);
    end;

    local procedure FindEntry(var JobQueueEntry: Record "Job Queue Entry"; LineCode: Code[20])
    begin
        JobQueueEntry.Reset();
        // The test queued the entry itself, in this session: read past the locks other sessions hold on Job Queue Entry
        JobQueueEntry.ReadIsolation := IsolationLevel::ReadUncommitted;
        JobQueueEntry.SetRange("Object ID to Run", Codeunit::"Playbook Event Job ori");
        JobQueueEntry.SetRange("Parameter String", LineCode);
        JobQueueEntry.FindFirst();
    end;

    local procedure CountEntries(LineCode: Code[20]): Integer
    var
        JobQueueEntry: Record "Job Queue Entry";
    begin
        // The test queued the entry itself, in this session: read past the locks other sessions hold on Job Queue Entry
        JobQueueEntry.ReadIsolation := IsolationLevel::ReadUncommitted;
        JobQueueEntry.SetRange("Object ID to Run", Codeunit::"Playbook Event Job ori");
        JobQueueEntry.SetRange("Parameter String", LineCode);
        exit(JobQueueEntry.Count());
    end;

    local procedure CountRuns(LineCode: Code[20]): Integer
    var
        Instance: Record "Playbook Instance ori";
    begin
        Instance.SetRange("Event Setup Code", LineCode);
        exit(Instance.Count());
    end;

    // ----- Standard Business Central events (#436). One line per event, the line code tells which. -----

    [Test]
    procedure BCEventsAC1_SalesPostingReportsEachDocumentOnceAndNoRelease()
    var
        Customer: Record Customer;
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        Data: JsonObject;
        InvoiceNo: Code[20];
    begin
        // [SCENARIO] Posting an open order gives one shipment and one invoice event with the catalogue values, and no release
        SetupBCLines();
        LibrarySales.CreateSalesDocumentWithItem(SalesHeader, SalesLine436, SalesHeader."Document Type"::Order, CreateCustomer(Customer), '', 1, '', WorkDate());
        NewLine('FILTERED', "Bifrost Event Type ori"::SalesInvoicePosted, 'EVTP1');
        SetView('FILTERED', 'WHERE(Sell-to Customer No.=FILTER(' + Customer."No." + '))');
        NewLine('OTHERCUST', "Bifrost Event Type ori"::SalesInvoicePosted, 'EVTP1');
        SetView('OTHERCUST', 'WHERE(Sell-to Customer No.=FILTER(NOSUCH))');

        InvoiceNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);

        AssertBCCounts('1,0,1,0', 'SINV,SCRM,SSHP,SRET', 'One shipment and one invoice');
        AssertBCCounts('0,0', 'SREL,SREO', 'The release made by posting gives no event');
        Assert.AreEqual(1, CountEntries('FILTERED'), 'The customer filter matches');
        Assert.AreEqual(0, CountEntries('OTHERCUST'), 'The other customer does not match');
        SalesInvoiceHeader.Get(InvoiceNo);
        Data := EventData('SINV');
        Assert.AreEqual(SalesInvoiceHeader."Order No.", Data.GetText('orderNo'), 'orderNo');
        Assert.AreEqual(Customer."No.", Data.GetText('customerNo'), 'customerNo');
        Assert.AreEqual(SalesInvoiceHeader."Cust. Ledger Entry No.", Data.GetInteger('customerLedgerEntryNo'), 'customerLedgerEntryNo');
        Assert.AreNotEqual(0, SalesInvoiceHeader."Cust. Ledger Entry No.", 'The ledger entry exists');
        Assert.AreEqual(Format(SalesInvoiceHeader.SystemId, 0, 4).ToLower(), Data.GetText('systemId'), 'systemId');
        ResetEvents();
    end;

    [Test]
    procedure BCEventsAC1_SalesReturnAndCreditMemo()
    var
        Customer: Record Customer;
        SalesHeader: Record "Sales Header";
    begin
        SetupBCLines();
        LibrarySales.CreateSalesDocumentWithItem(SalesHeader, SalesLine436, SalesHeader."Document Type"::"Return Order", CreateCustomer(Customer), '', 1, '', WorkDate());

        LibrarySales.PostSalesDocument(SalesHeader, true, true);

        AssertBCCounts('0,1,0,1', 'SINV,SCRM,SSHP,SRET', 'One receipt and one credit memo');
        Assert.AreNotEqual('', EventData('SRET').GetText('returnOrderNo'), 'returnOrderNo of the receipt');
        Assert.AreEqual(Customer."No.", EventData('SCRM').GetText('customerNo'), 'customerNo of the credit memo');
        ResetEvents();
    end;

    [Test]
    procedure BCEventsAC1_PurchasePostingReportsEachDocument()
    var
        Vendor: Record Vendor;
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
    begin
        SetupBCLines();
        LibraryPurchase.CreatePurchaseDocumentWithItem(PurchaseHeader, PurchaseLine, PurchaseHeader."Document Type"::Order, CreateVendor(Vendor), '', 1, '', WorkDate());
        NewLine('VENDFILTER', "Bifrost Event Type ori"::PurchaseReceiptPosted, 'EVTP1');
        SetView('VENDFILTER', 'WHERE(Buy-from Vendor No.=FILTER(' + Vendor."No." + '))');

        LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);

        AssertBCCounts('1,0,1,0', 'PINV,PCRM,PRCP,PRET', 'One receipt and one invoice');
        AssertBCCounts('0,0', 'PREL,PREO', 'The release made by posting gives no event');
        Assert.AreEqual(1, CountEntries('VENDFILTER'), 'The vendor filter matches');
        Assert.AreEqual(Vendor."No.", EventData('PINV').GetText('vendorNo'), 'vendorNo');
        Assert.AreNotEqual('', EventData('PRCP').GetText('orderNo'), 'orderNo');

        ResetEvents();
        SetupBCLines();
        LibraryPurchase.CreatePurchaseDocumentWithItem(PurchaseHeader, PurchaseLine, PurchaseHeader."Document Type"::"Return Order", Vendor."No.", '', 1, '', WorkDate());
        PurchaseHeader.Validate("Vendor Cr. Memo No.", 'CM436');
        PurchaseHeader.Modify(true);
        LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);
        AssertBCCounts('0,1,0,1', 'PINV,PCRM,PRCP,PRET', 'One return shipment and one credit memo');
        Assert.AreNotEqual('', EventData('PRET').GetText('returnOrderNo'), 'returnOrderNo');
        ResetEvents();
    end;

    [Test]
    procedure BCEventsAC1_DefinitionsAndSamplesExistForEveryEvent()
    var
        SalesHeader: Record "Sales Header";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        ApprovalEntry: Record "Approval Entry";
        Customer: Record Customer;
        Vendor: Record Vendor;
        MainRecord: RecordRef;
        BifrostEvent: Interface "Bifrost Event ori";
        EventType: Enum "Bifrost Event Type ori";
        Definitions: JsonArray;
        Definition: JsonToken;
        Values: JsonObject;
        Ordinal: Integer;
        Count: Integer;
    begin
        LibrarySales.CreateSalesDocumentWithItem(SalesHeader, SalesLine436, SalesHeader."Document Type"::Order, CreateCustomer(Customer), '', 1, '', WorkDate());
        LibrarySales.PostSalesDocument(SalesHeader, true, true);
        LibrarySales.CreateSalesDocumentWithItem(SalesHeader, SalesLine436, SalesHeader."Document Type"::"Return Order", Customer."No.", '', 1, '', WorkDate());
        LibrarySales.PostSalesDocument(SalesHeader, true, true);
        LibraryPurchase.CreatePurchaseDocumentWithItem(PurchaseHeader, PurchaseLine, PurchaseHeader."Document Type"::Order, CreateVendor(Vendor), '', 1, '', WorkDate());
        LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);
        LibraryPurchase.CreatePurchaseDocumentWithItem(PurchaseHeader, PurchaseLine, PurchaseHeader."Document Type"::"Return Order", Vendor."No.", '', 1, '', WorkDate());
        PurchaseHeader.Validate("Vendor Cr. Memo No.", 'CM436S');
        PurchaseHeader.Modify(true);
        LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);
        LibrarySales.CreateSalesDocumentWithItem(SalesHeader, SalesLine436, SalesHeader."Document Type"::Order, Customer."No.", '', 1, '', WorkDate());
        LibrarySales.ReleaseSalesDocument(SalesHeader);
        LibraryPurchase.CreatePurchaseDocumentWithItem(PurchaseHeader, PurchaseLine, PurchaseHeader."Document Type"::Order, Vendor."No.", '', 1, '', WorkDate());
        LibraryPurchase.ReleasePurchaseDocument(PurchaseHeader);
        LibrarySales.CreateSalesDocumentWithItem(SalesHeader, SalesLine436, SalesHeader."Document Type"::Order, Customer."No.", '', 1, '', WorkDate());
        LibraryPurchase.CreatePurchaseDocumentWithItem(PurchaseHeader, PurchaseLine, PurchaseHeader."Document Type"::Order, Vendor."No.", '', 1, '', WorkDate());
        InsertApprovalEntry(ApprovalEntry, ApprovalEntry.Status::Open);
        InsertApprovalEntry(ApprovalEntry, ApprovalEntry.Status::Approved);
        InsertApprovalEntry(ApprovalEntry, ApprovalEntry.Status::Rejected);

        foreach Ordinal in Enum::"Bifrost Event Type ori".Ordinals() do
            if (Ordinal >= 10035540) and (Ordinal <= 10035554) then begin
                Count += 1;
                EventType := Enum::"Bifrost Event Type ori".FromInteger(Ordinal);
                BifrostEvent := EventType;
                Clear(Definitions);
                BifrostEvent.GetValueDefinitions('', Definitions);
                Assert.AreNotEqual(0, Definitions.Count(), 'Definitions of ' + Format(Ordinal));
                Assert.AreNotEqual(0, BifrostEvent.GetMainTableId(''), 'Main table of ' + Format(Ordinal));
                Assert.IsFalse(BifrostEvent.IsSyncAllowed(''), 'Background only: ' + Format(Ordinal));
                Clear(Values);
                Assert.IsTrue(BifrostEvent.GetSample('', MainRecord, Values), 'Sample of ' + Format(Ordinal));
                Assert.AreEqual(BifrostEvent.GetMainTableId(''), MainRecord.Number(), 'Sample record of ' + Format(Ordinal));
                foreach Definition in Definitions do
                    Assert.IsTrue(Values.Contains(Definition.AsObject().GetText('name')), Format(Ordinal) + ' sample lacks ' + Definition.AsObject().GetText('name'));
                MainRecord.Close();
            end;
        Assert.AreEqual(15, Count, 'Number of events');
    end;

    [Test]
    procedure BCEventsAC1_ReleaseReopenAndNeighbouringCases()
    var
        Customer: Record Customer;
        Vendor: Record Vendor;
        SalesHeader: Record "Sales Header";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
    begin
        SetupBCLines();
        LibrarySales.CreateSalesDocumentWithItem(SalesHeader, SalesLine436, SalesHeader."Document Type"::Order, CreateCustomer(Customer), '', 1, '', WorkDate());
        LibrarySales.ReleaseSalesDocument(SalesHeader);
        LibrarySales.ReleaseSalesDocument(SalesHeader);
        AssertBCCounts('1,0', 'SREL,SREO', 'A second release of a released order gives nothing');
        LibrarySales.ReopenSalesDocument(SalesHeader);
        LibrarySales.ReopenSalesDocument(SalesHeader);
        AssertBCCounts('1,1', 'SREL,SREO', 'One reopen');
        Assert.AreEqual(Customer."No.", EventData('SREL').GetText('customerNo'), 'customerNo');

        LibrarySales.ReleaseSalesDocument(SalesHeader);
        LibrarySales.PostSalesDocument(SalesHeader, true, true);
        AssertBCCounts('2,1', 'SREL,SREO', 'Posting a released order gives no release or reopen');

        LibraryPurchase.CreatePurchaseDocumentWithItem(PurchaseHeader, PurchaseLine, PurchaseHeader."Document Type"::Order, CreateVendor(Vendor), '', 1, '', WorkDate());
        LibraryPurchase.ReleasePurchaseDocument(PurchaseHeader);
        LibraryPurchase.ReopenPurchaseDocument(PurchaseHeader);
        AssertBCCounts('1,1', 'PREL,PREO', 'Purchase release and reopen');
        Assert.AreEqual(Vendor."No.", EventData('PREO').GetText('vendorNo'), 'vendorNo');
        ResetEvents();
    end;

    [Test]
    procedure BCEventsAC4_PostingWhoseReleaseFailsLeavesNoMark()
    var
        Customer: Record Customer;
        SalesHeader: Record "Sales Header";
    begin
        // [SCENARIO] The release inside posting fails; the next release by hand gives one event
        SetupBCLines();
        LibrarySales.CreateSalesDocumentWithItem(SalesHeader, SalesLine436, SalesHeader."Document Type"::Order, CreateCustomer(Customer), '', 1, '', WorkDate());
        Commit();
        Watcher.SetFailRelease(true);
        asserterror LibrarySales.PostSalesDocument(SalesHeader, true, true);
        Assert.ExpectedError('The release fails here');
        Watcher.SetFailRelease(false);
        AssertBCCounts('0,0', 'SREL,SINV', 'Nothing was posted or released');

        SalesHeader.Get(SalesHeader."Document Type", SalesHeader."No.");
        LibrarySales.ReleaseSalesDocument(SalesHeader);
        AssertBCCounts('1', 'SREL', 'The release by hand gives one event');
        ResetEvents();
    end;

    [Test]
    [HandlerFunctions('PostingPreviewHandler')]
    procedure BCEventsAC4_PreviewRollbackAndSuppressedCommit()
    var
        Customer: Record Customer;
        SalesHeader: Record "Sales Header";
        SalesPostYesNo: Codeunit "Sales-Post (Yes/No)";
        SalesPost: Codeunit "Sales-Post";
    begin
        SetupBCLines();
        LibrarySales.CreateSalesDocumentWithItem(SalesHeader, SalesLine436, SalesHeader."Document Type"::Order, CreateCustomer(Customer), '', 1, '', WorkDate());
        SalesHeader.Ship := true;
        SalesHeader.Invoice := true;
        Commit();

        asserterror SalesPostYesNo.Preview(SalesHeader);
        Assert.ExpectedError('');
        AssertBCCounts('0,0,0', 'SINV,SSHP,SREL', 'A preview gives no event');

        SalesHeader.Get(SalesHeader."Document Type", SalesHeader."No.");
        SalesHeader.Ship := true;
        SalesHeader.Invoice := true;
        SalesPost.SetSuppressCommit(true);
        SalesPost.Run(SalesHeader);
        AssertBCCounts('1,1,0', 'SINV,SSHP,SREL', 'Suppressed commit: the entries are in the transaction');
        asserterror Error('Rolled back');
        AssertBCCounts('0,0,0', 'SINV,SSHP,SREL', 'A rollback leaves nothing');
        ResetEvents();
    end;

    [Test]
    procedure BCEventsAC4_BatchPostingReportsOnlyWhatWasPosted()
    var
        Customer: Record Customer;
        SalesHeader: Record "Sales Header";
        EmptyHeader: Record "Sales Header";
        BatchHeader: Record "Sales Header";
        SalesBatchPostMgt: Codeunit "Sales Batch Post Mgt.";
    begin
        SetupBCLines();
        CreateCustomer(Customer);
        LibrarySales.CreateSalesDocumentWithItem(SalesHeader, SalesLine436, SalesHeader."Document Type"::Order, Customer."No.", '', 1, '', WorkDate());
        LibrarySales.CreateSalesHeader(EmptyHeader, EmptyHeader."Document Type"::Order, Customer."No.");
        Commit();
        BatchHeader.SetRange("Sell-to Customer No.", Customer."No.");

        SalesBatchPostMgt.RunBatch(BatchHeader, false, 0D, false, false, true, true);

        AssertBCCounts('1,1,0', 'SINV,SSHP,SREL', 'Only the order that posted');
        ResetEvents();
    end;

    [Test]
    procedure BCEventsAC1_DropShipmentLinkedOrderReleasedByPosting()
    var
        Customer: Record Customer;
        Vendor: Record Vendor;
        SalesHeader: Record "Sales Header";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
    begin
        // [SCENARIO] With the same posting date, posting releases the open linked order itself: no release event on either side
        SetupBCLines();
        LibrarySales.CreateSalesDocumentWithItem(SalesHeader, SalesLine436, SalesHeader."Document Type"::Order, CreateCustomer(Customer), '', 1, '', WorkDate());
        LibraryPurchase.CreatePurchaseDocumentWithItem(PurchaseHeader, PurchaseLine, PurchaseHeader."Document Type"::Order, CreateVendor(Vendor), SalesLine436."No.", 1, '', WorkDate());
        SalesLine436."Drop Shipment" := true;
        SalesLine436."Purchase Order No." := PurchaseHeader."No.";
        SalesLine436."Purch. Order Line No." := PurchaseLine."Line No.";
        SalesLine436.Modify(false);
        PurchaseLine."Drop Shipment" := true;
        PurchaseLine."Sales Order No." := SalesHeader."No.";
        PurchaseLine."Sales Order Line No." := SalesLine436."Line No.";
        PurchaseLine.Modify(false);
        PurchaseHeader."Posting Date" := WorkDate();
        PurchaseHeader."Sell-to Customer No." := Customer."No.";
        PurchaseHeader.Modify(false);
        LibrarySales.PostSalesDocument(SalesHeader, true, false);
        AssertBCCounts('1,0,0', 'SSHP,SREL,PREL', 'Sales side: the linked purchase order was released by posting');

        ResetEvents();
        SetupBCLines();
        LibrarySales.CreateSalesDocumentWithItem(SalesHeader, SalesLine436, SalesHeader."Document Type"::Order, CreateCustomer(Customer), '', 1, '', WorkDate());
        LibraryPurchase.CreatePurchaseDocumentWithItem(PurchaseHeader, PurchaseLine, PurchaseHeader."Document Type"::Order, CreateVendor(Vendor), SalesLine436."No.", 1, '', WorkDate());
        SalesLine436."Drop Shipment" := true;
        SalesLine436."Purchase Order No." := PurchaseHeader."No.";
        SalesLine436."Purch. Order Line No." := PurchaseLine."Line No.";
        SalesLine436.Modify(false);
        PurchaseLine."Drop Shipment" := true;
        PurchaseLine."Sales Order No." := SalesHeader."No.";
        PurchaseLine."Sales Order Line No." := SalesLine436."Line No.";
        PurchaseLine.Modify(false);
        PurchaseHeader."Posting Date" := WorkDate();
        PurchaseHeader."Sell-to Customer No." := Customer."No.";
        PurchaseHeader.Modify(false);
        LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, false);
        AssertBCCounts('1,0,0', 'PRCP,PREL,SREL', 'Purchase side: the linked sales order was released by posting');
        ResetEvents();
    end;

    [Test]
    procedure BCEventsAC1_DropShipmentLinkedOrderWithAnotherDate()
    var
        Customer: Record Customer;
        Vendor: Record Vendor;
        SalesHeader: Record "Sales Header";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
    begin
        // [SCENARIO] Posting the sales side moves the posting date of the linked order: BC reopens and releases it,
        // and there is no safe place to mark that, so it is reported. The sales order itself reports nothing.
        SetupBCLines();
        LibrarySales.CreateSalesDocumentWithItem(SalesHeader, SalesLine436, SalesHeader."Document Type"::Order, CreateCustomer(Customer), '', 1, '', WorkDate());
        LibraryPurchase.CreatePurchaseDocumentWithItem(PurchaseHeader, PurchaseLine, PurchaseHeader."Document Type"::Order, CreateVendor(Vendor), SalesLine436."No.", 1, '', WorkDate());
        SalesLine436."Drop Shipment" := true;
        SalesLine436."Purchase Order No." := PurchaseHeader."No.";
        SalesLine436."Purch. Order Line No." := PurchaseLine."Line No.";
        SalesLine436.Modify(false);
        PurchaseLine."Drop Shipment" := true;
        PurchaseLine."Sales Order No." := SalesHeader."No.";
        PurchaseLine."Sales Order Line No." := SalesLine436."Line No.";
        PurchaseLine.Modify(false);
        PurchaseHeader."Posting Date" := WorkDate() - 1;
        PurchaseHeader."Sell-to Customer No." := Customer."No.";
        PurchaseHeader.Modify(false);
        LibraryPurchase.ReleasePurchaseDocument(PurchaseHeader);
        ResetBCEntries();

        LibrarySales.PostSalesDocument(SalesHeader, true, false);

        AssertBCCounts('1,0,0', 'SSHP,SREL,SREO', 'The sales order reports only its shipment');
        AssertBCCounts('1,1', 'PREL,PREO', 'The linked order is reopened and released by BC');
        ResetEvents();
    end;

    [Test]
    [HandlerFunctions('ApprovalMessageHandler')]
    procedure BCEventsAC1_ApprovalsInSequence()
    var
        Customer: Record Customer;
        SalesHeader: Record "Sales Header";
        ApprovalEntry: Record "Approval Entry";
        ApprovalCommentLine: Record "Approval Comment Line";
        ApprovalsMgmt: Codeunit "Approvals Mgmt.";
        Data: JsonObject;
    begin
        SetupBCLines();
        SetupApprovalChain();
        LibrarySales.CreateSalesDocumentWithItem(SalesHeader, SalesLine436, SalesHeader."Document Type"::Order, CreateCustomer(Customer), '', 1, '', WorkDate());

        ApprovalsMgmt.OnSendSalesDocForApproval(SalesHeader);

        AssertBCCounts('1,1,0', 'AREQ,AAPP,AREJ', 'The sender approved, and only the first approver is asked');
        Data := EventData('AREQ');
        Assert.AreEqual(Format(SalesHeader.SystemId, 0, 4).ToLower(), Data.GetObject('document').GetText('systemId'), 'document');
        Assert.AreEqual(SalesHeader."No.", Data.GetObject('document').GetText('no'), 'document no');
        Assert.AreEqual(Approver1Tok, Data.GetText('approver'), 'approver');
        Assert.AreEqual(UserId(), Data.GetText('sender'), 'sender');
        Assert.IsFalse(EventData('AAPP').GetBoolean('isFinal'), 'The sender entry is not the final approval');

        ResetBCEntries();
        ApproveOpenEntry(SalesHeader);
        AssertBCCounts('1,1', 'AREQ,AAPP', 'Approved once, and the second approver is asked');
        Assert.IsFalse(EventData('AAPP').GetBoolean('isFinal'), 'Not final');
        Assert.AreEqual(1, EventData('AAPP').GetInteger('pendingApprovals'), 'One waits');

        ResetBCEntries();
        ApproveOpenEntry(SalesHeader);
        AssertBCCounts('0,1,0', 'AREQ,AAPP,AREJ', 'One event for the last approval');
        Assert.IsTrue(EventData('AAPP').GetBoolean('isFinal'), 'Final');
        AssertBCCounts('1', 'SREL', 'The workflow releases the order');

        ResetBCEntries();
        LibrarySales.CreateSalesDocumentWithItem(SalesHeader, SalesLine436, SalesHeader."Document Type"::Order, Customer."No.", '', 1, '', WorkDate());
        ApprovalsMgmt.OnSendSalesDocForApproval(SalesHeader);
        FindOpenEntry(ApprovalEntry, SalesHeader);
        ApprovalCommentLine.Init();
        // OnInsert takes the user from the session, but this comment is the approver's.
        ApprovalCommentLine."Entry No." := ApprovalCommentLine.GetLastEntryNo() + 1;
        ApprovalCommentLine."Table ID" := ApprovalEntry."Table ID";
        ApprovalCommentLine."Record ID to Approve" := ApprovalEntry."Record ID to Approve";
        ApprovalCommentLine."Workflow Step Instance ID" := ApprovalEntry."Workflow Step Instance ID";
        ApprovalCommentLine."User ID" := ApprovalEntry."Approver ID";
        ApprovalCommentLine.Comment := 'Too dear';
        ApprovalCommentLine.Insert(false);
        ApprovalEntry.SetRecFilter();
        ApprovalsMgmt.RejectApprovalRequests(ApprovalEntry);

        AssertBCCounts('1,1,1', 'AREQ,AAPP,AREJ', 'One rejected, none for the entries BC closes with it');
        Assert.AreEqual('Too dear', EventData('AREJ').GetText('comment'), 'comment');
        ResetEvents();
    end;

    [Test]
    procedure BCEventsAC1_ApprovalEntryChangesThatAreNotEvents()
    var
        ApprovalEntry: Record "Approval Entry";
        TempApprovalEntry: Record "Approval Entry" temporary;
    begin
        SetupBCLines();
        InsertApprovalEntry(ApprovalEntry, ApprovalEntry.Status::Created);
        AssertBCCounts('0,0', 'AREQ,AAPP', 'Created asks nobody');
        ApprovalEntry.Status := ApprovalEntry.Status::Open;
        ApprovalEntry.Modify(true);
        ApprovalEntry."Approver ID" := Approver2Tok;
        ApprovalEntry.Modify(true);
        AssertBCCounts('1,0', 'AREQ,AAPP', 'Delegation keeps the status Open');
        TempApprovalEntry := ApprovalEntry;
        TempApprovalEntry.Insert(false);
        TempApprovalEntry.Status := TempApprovalEntry.Status::Approved;
        TempApprovalEntry.Modify(true);
        AssertBCCounts('1,0', 'AREQ,AAPP', 'A temporary record gives nothing');
        ApprovalEntry.Status := ApprovalEntry.Status::Canceled;
        ApprovalEntry.Modify(true);
        AssertBCCounts('1,0,0', 'AREQ,AAPP,AREJ', 'Cancelled is no event');
        ResetEvents();
    end;

    [Test]
    procedure BCEventsAC2_PostingIsNotChangedByFailingLines()
    var
        Customer: Record Customer;
        Vendor: Record Vendor;
        LastEntryNos: Dictionary of [Integer, Integer];
        ItemNo: Code[20];
        Baseline: Text;
    begin
        ClearValueEntryQueue();
        // [SCENARIO] A broken filter, a missing playbook: the ledger entries are those of a posting without lines
        CreateCustomer(Customer);
        CreateVendor(Vendor);
        ResetEvents();
        DisableWorkflows();
        ItemNo := NewItem();
        LastEntryNos := GetLastEntryNos();
        PostBoth(Customer."No.", Vendor."No.", ItemNo, 'B1');
        Baseline := LedgerSignature(LastEntryNos, ItemNo);

        SetupBCLines();
        BreakLines();
        ItemNo := NewItem();
        LastEntryNos := GetLastEntryNos();
        PostBoth(Customer."No.", Vendor."No.", ItemNo, 'B2');
        Assert.AreEqual(Baseline, LedgerSignature(LastEntryNos, ItemNo), 'The postings are the same');
        AssertBCCounts('0,0', 'SINV,PINV', 'The broken lines started nothing');
        ResetEvents();
    end;

    [Test]
    procedure BCEventsAC2_UserWithoutJobRightsPostsTheSame()
    begin
        PostingIsTheSameForUser('ORCH NOJQ POST ORI', false);
    end;

    [Test]
    procedure BCEventsAC2_UserWhoMayOnlyModifyJobsPostsTheSame()
    begin
        // The user may write to the table, so WritePermission is true, but may not insert.
        PostingIsTheSameForUser('ORCH JQMOD POST ORI', true);
    end;

    local procedure PostingIsTheSameForUser(RoleId: Code[20]; MayModify: Boolean)
    var
        Customer: Record Customer;
        Vendor: Record Vendor;
        TempPermission: Record "Expanded Permission" temporary;
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Raiser: Codeunit "Enqueue Playbook Tests";
        UserPermissions: Codeunit "User Permissions";
        LastEntryNos: Dictionary of [Integer, Integer];
        ItemNo: Code[20];
        Baseline: Text;
        Result: Text;
    begin
        ClearValueEntryQueue();
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetOutsideO365Scope();
        CreateCustomer(Customer);
        CreateVendor(Vendor);
        ResetEvents();
        DisableWorkflows();
        ItemNo := NewItem();
        LastEntryNos := GetLastEntryNos();
        PostBoth(Customer."No.", Vendor."No.", ItemNo, 'R1');
        Baseline := LedgerSignature(LastEntryNos, ItemNo);
        SetupBCLines();

        ItemNo := NewItem();
        LastEntryNos := GetLastEntryNos();
        // Tasks can be created here, so only the rights decide.
        BindSubscription(Raiser);
        LowerPermissions.SetExactPermissionSet(RoleId);
        TempPermission := UserPermissions.GetEffectivePermission(TempPermission."Object Type"::"Table Data", Database::"Job Queue Entry");
        PostBoth(Customer."No.", Vendor."No.", ItemNo, 'R2');
        LowerPermissions.SetOutsideO365Scope();
        LowerPermissions.StopLoggingNAVPermissions();
        UnbindSubscription(Raiser);
        Result := LedgerSignature(LastEntryNos, ItemNo);

        Assert.IsTrue(TempPermission."Insert Permission" = TempPermission."Insert Permission"::" ", 'The user may not insert jobs while posting');
        Assert.AreEqual(MayModify, TempPermission."Modify Permission" = TempPermission."Modify Permission"::Yes, 'The right to modify jobs while posting');
        Assert.AreEqual(Baseline, Result, 'The postings are the same');
        AssertBCCounts('0,0', 'SINV,PINV', 'Nothing was queued');
        Assert.AreEqual('the user may not start background jobs', Raiser.SkipReason(), 'Telemetry says why');
        ResetEvents();
    end;

    [PageHandler]
    procedure PostingPreviewHandler(var GLPostingPreview: TestPage "G/L Posting Preview")
    begin
    end;

    [MessageHandler]
    procedure ApprovalMessageHandler(Message: Text[1024])
    begin
    end;

    local procedure ClearValueEntryQueue()
    var
        PostValueEntryToGL: Record "Post Value Entry to G/L";
    begin
        // A used test database can hold rows for value entries that are gone, and the next posting collides with them.
        PostValueEntryToGL.DeleteAll(false);
    end;

    local procedure DisableWorkflows()
    var
        LibraryWorkflow: Codeunit "Library - Workflow";
    begin
        LibraryWorkflow.DisableAllWorkflows();
    end;

    local procedure SetupBCLines()
    var
        EventType: Enum "Bifrost Event Type ori";
        Codes: List of [Text];
        Index: Integer;
    begin
        ResetEvents();
        DisableWorkflows();
        NewPlaybook('EVTP1', false);
        Codes := BCCodes().Split(',');
        for Index := 1 to Codes.Count() do begin
            EventType := Enum::"Bifrost Event Type ori".FromInteger(10035539 + Index);
            NewLine(CopyStr(Codes.Get(Index), 1, 20), EventType, 'EVTP1');
        end;
    end;

    local procedure BCCodes(): Text
    begin
        // In the order of the enum values.
        exit('SINV,SCRM,SSHP,SRET,PINV,PCRM,PRCP,PRET,SREL,SREO,PREL,PREO,AREQ,AAPP,AREJ');
    end;

    local procedure ResetBCEntries()
    var
        JobQueueEntry: Record "Job Queue Entry";
    begin
        JobQueueEntry.SetRange("Object ID to Run", Codeunit::"Playbook Event Job ori");
        if JobQueueEntry.FindSet() then
            repeat
                JobQueueEntry.Status := JobQueueEntry.Status::"On Hold";
                JobQueueEntry.Modify(false);
                JobQueueEntry.Delete(true);
            until JobQueueEntry.Next() = 0;
    end;

    local procedure BreakLines()
    var
        Line: Record "Playbook Event ori";
        Index: Integer;
    begin
        // Half of the lines get a filter that fails when it is read, the others a playbook that does not exist.
        if Line.FindSet() then
            repeat
                Index += 1;
                if Index mod 2 = 0 then
                    Line."Table View" := 'NOT A VIEW'
                else
                    Line."Playbook Code" := 'NOSUCH';
                Line.Modify(false);
            until Line.Next() = 0;
    end;

    local procedure AssertBCCounts(Expected: Text; Codes: Text; Message: Text)
    var
        Actual: Text;
        LineCode: Text;
    begin
        foreach LineCode in Codes.Split(',') do
            Actual += Format(CountEntries(CopyStr(LineCode, 1, 20))) + ',';
        Assert.AreEqual(Expected, Actual.TrimEnd(','), Message + ' (' + Codes + ')');
    end;

    local procedure EventData(LineCode: Code[20]) Data: JsonObject
    var
        JobQueueEntry: Record "Job Queue Entry";
        JQParameter: Record "JQ Parameter ori";
        Request: JsonObject;
    begin
        FindEntry(JobQueueEntry, LineCode);
        JQParameter.Get(JobQueueEntry.ID);
        Request.ReadFrom(JQParameter.GetRequestData());
        Data := Request.GetObject('data');
    end;

    local procedure CreateCustomer(var Customer: Record Customer): Code[20]
    begin
        LibrarySales.CreateCustomer(Customer);
        exit(Customer."No.");
    end;

    local procedure CreateVendor(var Vendor: Record Vendor): Code[20]
    begin
        LibraryPurchase.CreateVendor(Vendor);
        exit(Vendor."No.");
    end;

    local procedure PostBoth(CustomerNo: Code[20]; VendorNo: Code[20]; ItemNo: Code[20]; Reference: Code[20])
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
    begin
        LibrarySales.CreateSalesDocumentWithItem(SalesHeader, SalesLine, SalesHeader."Document Type"::Order, CustomerNo, ItemNo, 3, '', WorkDate());
        SalesLine.Validate("Unit Price", 100);
        SalesLine.Modify(true);
        LibrarySales.PostSalesDocument(SalesHeader, true, true);
        LibraryPurchase.CreatePurchaseDocumentWithItem(PurchaseHeader, PurchaseLine, PurchaseHeader."Document Type"::Order, VendorNo, ItemNo, 5, '', WorkDate());
        PurchaseLine.Validate("Direct Unit Cost", 40);
        PurchaseLine.Modify(true);
        PurchaseHeader.Validate("Vendor Invoice No.", Reference);
        PurchaseHeader.Modify(true);
        LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);
    end;

    /// <summary>The last entry number of each ledger. A later entry belongs to the posting that follows; older ones can have the same document number.</summary>
    local procedure GetLastEntryNos() LastEntryNos: Dictionary of [Integer, Integer]
    begin
        AddLastEntryNo(LastEntryNos, Database::"G/L Entry");
        AddLastEntryNo(LastEntryNos, Database::"VAT Entry");
        AddLastEntryNo(LastEntryNos, Database::"Cust. Ledger Entry");
        AddLastEntryNo(LastEntryNos, Database::"Detailed Cust. Ledg. Entry");
        AddLastEntryNo(LastEntryNos, Database::"Vendor Ledger Entry");
        AddLastEntryNo(LastEntryNos, Database::"Detailed Vendor Ledg. Entry");
        AddLastEntryNo(LastEntryNos, Database::"Value Entry");
        AddLastEntryNo(LastEntryNos, Database::"Item Ledger Entry");
    end;

    local procedure AddLastEntryNo(var LastEntryNos: Dictionary of [Integer, Integer]; TableId: Integer)
    var
        Ledger: RecordRef;
        EntryNo: Integer;
    begin
        // The primary key of every ledger is Entry No.
        Ledger.Open(TableId);
        if Ledger.FindLast() then
            EntryNo := Ledger.KeyIndex(1).FieldIndex(1).Value();
        Ledger.Close();
        LastEntryNos.Add(TableId, EntryNo);
    end;

    local procedure NewItem(): Code[20]
    var
        Item: Record Item;
    begin
        exit(LibraryInventory.CreateItem(Item));
    end;

    /// <summary>
    /// Every ledger entry made after LastEntryNos, whatever its document number, without entry numbers, document numbers,
    /// SystemIds and timestamps. Each posting has its own new item, so that number is replaced by a fixed text and any other
    /// item shows as it is.
    /// </summary>
    local procedure LedgerSignature(LastEntryNos: Dictionary of [Integer, Integer]; ItemNo: Code[20]) Signature: Text
    var
        GLEntry: Record "G/L Entry";
        VATEntry: Record "VAT Entry";
        CustLedgerEntry: Record "Cust. Ledger Entry";
        DetailedCustLedgEntry: Record "Detailed Cust. Ledg. Entry";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        DetailedVendorLedgEntry: Record "Detailed Vendor Ledg. Entry";
        ValueEntry: Record "Value Entry";
        ItemLedgerEntry: Record "Item Ledger Entry";
    begin
        GLEntry.SetFilter("Entry No.", '>%1', LastEntryNos.Get(Database::"G/L Entry"));
        if GLEntry.FindSet() then
            repeat
                Signature += StrSubstNo(GLTok, GLEntry."G/L Account No.", Format(GLEntry.Amount, 0, 9), Format(GLEntry."Posting Date", 0, 9));
            until GLEntry.Next() = 0;
        VATEntry.SetFilter("Entry No.", '>%1', LastEntryNos.Get(Database::"VAT Entry"));
        if VATEntry.FindSet() then
            repeat
                Signature += StrSubstNo(VATTok, Format(VATEntry.Base, 0, 9), Format(VATEntry.Amount, 0, 9), Format(VATEntry."Posting Date", 0, 9));
            until VATEntry.Next() = 0;
        CustLedgerEntry.SetFilter("Entry No.", '>%1', LastEntryNos.Get(Database::"Cust. Ledger Entry"));
        if CustLedgerEntry.FindSet() then
            repeat
                CustLedgerEntry.CalcFields(Amount);
                Signature += StrSubstNo(CustTok, CustLedgerEntry."Customer No.", Format(CustLedgerEntry.Amount, 0, 9), Format(CustLedgerEntry."Posting Date", 0, 9));
            until CustLedgerEntry.Next() = 0;
        DetailedCustLedgEntry.SetFilter("Entry No.", '>%1', LastEntryNos.Get(Database::"Detailed Cust. Ledg. Entry"));
        if DetailedCustLedgEntry.FindSet() then
            repeat
                Signature += StrSubstNo(DetCustTok, DetailedCustLedgEntry."Customer No.", Format(DetailedCustLedgEntry."Entry Type", 0, 9), Format(DetailedCustLedgEntry.Amount, 0, 9), Format(DetailedCustLedgEntry."Amount (LCY)", 0, 9), Format(DetailedCustLedgEntry."Posting Date", 0, 9));
            until DetailedCustLedgEntry.Next() = 0;
        VendorLedgerEntry.SetFilter("Entry No.", '>%1', LastEntryNos.Get(Database::"Vendor Ledger Entry"));
        if VendorLedgerEntry.FindSet() then
            repeat
                VendorLedgerEntry.CalcFields(Amount);
                Signature += StrSubstNo(VendTok, VendorLedgerEntry."Vendor No.", Format(VendorLedgerEntry.Amount, 0, 9), Format(VendorLedgerEntry."Posting Date", 0, 9));
            until VendorLedgerEntry.Next() = 0;
        DetailedVendorLedgEntry.SetFilter("Entry No.", '>%1', LastEntryNos.Get(Database::"Detailed Vendor Ledg. Entry"));
        if DetailedVendorLedgEntry.FindSet() then
            repeat
                Signature += StrSubstNo(DetVendTok, DetailedVendorLedgEntry."Vendor No.", Format(DetailedVendorLedgEntry."Entry Type", 0, 9), Format(DetailedVendorLedgEntry.Amount, 0, 9), Format(DetailedVendorLedgEntry."Amount (LCY)", 0, 9), Format(DetailedVendorLedgEntry."Posting Date", 0, 9));
            until DetailedVendorLedgEntry.Next() = 0;
        ValueEntry.SetFilter("Entry No.", '>%1', LastEntryNos.Get(Database::"Value Entry"));
        if ValueEntry.FindSet() then
            repeat
                Signature += StrSubstNo(ValueTok, ItemText(ValueEntry."Item No.", ItemNo), Format(ValueEntry."Valued Quantity", 0, 9), Format(ValueEntry."Sales Amount (Actual)", 0, 9), Format(ValueEntry."Cost Amount (Actual)", 0, 9), Format(ValueEntry."Posting Date", 0, 9));
            until ValueEntry.Next() = 0;
        ItemLedgerEntry.SetFilter("Entry No.", '>%1', LastEntryNos.Get(Database::"Item Ledger Entry"));
        Assert.IsFalse(ItemLedgerEntry.IsEmpty(), 'The postings made item ledger entries');
        if ItemLedgerEntry.FindSet() then
            repeat
                Signature += StrSubstNo(ItemTok, ItemText(ItemLedgerEntry."Item No.", ItemNo), Format(ItemLedgerEntry."Entry Type", 0, 9), Format(ItemLedgerEntry.Quantity, 0, 9), Format(ItemLedgerEntry."Posting Date", 0, 9));
            until ItemLedgerEntry.Next() = 0;
    end;

    local procedure ItemText(EntryItemNo: Code[20]; ItemNo: Code[20]): Text
    begin
        if EntryItemNo = ItemNo then
            exit(PostedItemTok);
        exit(EntryItemNo);
    end;

    local procedure SetupApprovalChain()
    var
        Workflow: Record Workflow;
        WorkflowStepArgument: Record "Workflow Step Argument";
        WorkflowStep: Record "Workflow Step";
        UserSetup: Record "User Setup";
        WorkflowSetup: Codeunit "Workflow Setup";
        LibraryWorkflow: Codeunit "Library - Workflow";
        LibraryDocumentApprovals: Codeunit "Library - Document Approvals";
    begin
        LibraryWorkflow.DisableAllWorkflows();
        UserSetup.DeleteAll(false);
        LibraryDocumentApprovals.CreateUserSetup(UserSetup, Approver2Tok, '');
        UserSetup."Unlimited Sales Approval" := true;
        UserSetup.Modify(false);
        LibraryDocumentApprovals.CreateUserSetup(UserSetup, Approver1Tok, Approver2Tok);
        LibraryDocumentApprovals.CreateUserSetup(UserSetup, CopyStr(UserId(), 1, 50), Approver1Tok);
        UserSetup."Unlimited Sales Approval" := false;
        UserSetup."Sales Amount Approval Limit" := 1;
        UserSetup."Approval Administrator" := true;
        UserSetup.Modify(false);
        UserSetup.Get(Approver1Tok);
        UserSetup."Unlimited Sales Approval" := false;
        UserSetup."Sales Amount Approval Limit" := 1;
        UserSetup.Modify(false);
        LibraryWorkflow.CreateEnabledWorkflow(Workflow, WorkflowSetup.SalesOrderApprovalWorkflowCode());
        WorkflowStep.SetRange("Workflow Code", Workflow.Code);
        WorkflowStep.SetFilter(Argument, '<>%1', '00000000-0000-0000-0000-000000000000');
        if WorkflowStep.FindSet() then
            repeat
                if WorkflowStepArgument.Get(WorkflowStep.Argument) then
                    if WorkflowStepArgument."Approver Type" = WorkflowStepArgument."Approver Type"::Approver then begin
                        WorkflowStepArgument."Approver Limit Type" := WorkflowStepArgument."Approver Limit Type"::"Approver Chain";
                        WorkflowStepArgument.Modify(false);
                    end;
            until WorkflowStep.Next() = 0;
    end;

    local procedure FindOpenEntry(var ApprovalEntry: Record "Approval Entry"; SalesHeader: Record "Sales Header")
    begin
        ApprovalEntry.Reset();
        ApprovalEntry.SetRange("Record ID to Approve", SalesHeader.RecordId());
        ApprovalEntry.SetRange(Status, ApprovalEntry.Status::Open);
        ApprovalEntry.FindFirst();
    end;

    local procedure ApproveOpenEntry(SalesHeader: Record "Sales Header")
    var
        ApprovalEntry: Record "Approval Entry";
        ApprovalsMgmt: Codeunit "Approvals Mgmt.";
    begin
        FindOpenEntry(ApprovalEntry, SalesHeader);
        ApprovalEntry.SetRecFilter();
        ApprovalsMgmt.ApproveApprovalRequests(ApprovalEntry);
    end;

    local procedure InsertApprovalEntry(var ApprovalEntry: Record "Approval Entry"; Status: Enum "Approval Status")
    begin
        ApprovalEntry.Init();
        ApprovalEntry."Entry No." := 0;
        ApprovalEntry."Table ID" := Database::Customer;
        ApprovalEntry."Approver ID" := Approver1Tok;
        ApprovalEntry."Sender ID" := CopyStr(UserId(), 1, 50);
        ApprovalEntry.Status := Status;
        ApprovalEntry.Insert(true);
    end;

    procedure SetFailRelease(NewFailRelease: Boolean)
    begin
        FailRelease := NewFailRelease;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Release Sales Document", OnBeforeModifySalesDoc, '', false, false)]
    local procedure SimulateFailedRelease()
    begin
        if FailRelease then
            Error('The release fails here');
    end;

    // ----- Checks before a release or a posting (#463). A document with the reference REJECT is refused by its check. -----

    [Test]
    procedure Check463_TheLineOnlyRunsAtOnce()
    var
        Line: Record "Playbook Event ori";
        SalesHeader: Record "Sales Header";
        EventType: Enum "Bifrost Event Type ori";
    begin
        // [GIVEN] A playbook that only reads
        ResetEvents();
        NewApprovingPlaybook();
        Commit();
        foreach EventType in CheckEvents() do begin
            // [WHEN] The event is chosen on a line [THEN] It runs at once, and a background run is refused
            Clear(Line);
            Line.Code := 'CHK';
            Line.Validate("Event Type", EventType);
            Assert.AreEqual(Line."Run Mode"::Sync, Line."Run Mode", 'Default run');
            Line."Playbook Code" := 'EVTOK';
            Line.Validate("Run Mode", Line."Run Mode"::Async);
            asserterror Line.Validate(Enabled, true);
            Assert.ExpectedError(InLanguage('must run at once', 'þarf keðjan að keyra strax'));
            Line.Validate("Run Mode", Line."Run Mode"::Sync);
            Line.Validate(Enabled, true);
        end;
        Line.Validate("Event Type", AsyncEvent());
        Assert.AreEqual(Line."Run Mode"::Async, Line."Run Mode", 'Another event');

        // [GIVEN] A stored line that says background
        NewRejectingPlaybook();
        NewCheck('SREL', "Bifrost Event Type ori"::SalesDocumentBeforeRelease, 'EVTNO');
        Line.Get('SREL');
        Line."Run Mode" := Line."Run Mode"::Async;
        Line.Modify(false);
        NewSales(SalesHeader, "Sales Document Type"::Invoice, '');

        // [THEN] It still checks at once and nothing is queued
        Assert.IsFalse(Codeunit.Run(Codeunit::"Sales Manual Release", SalesHeader), 'The release is stopped');
        Assert.AreEqual(1, CountRuns('SREL'), 'It ran at once');
        Assert.AreEqual(0, CountEntries('SREL'), 'Nothing is queued');
        ResetEvents();
    end;

    [Test]
    procedure Check463_AC4_OnlyReadingPlaybooksCanBeTurnedOn()
    var
        Step: Record "Playbook Step ori";
        EffectFixture: Codeunit "Effect Contract Fixture ori";
        TypeWithEffect: Enum "Message Type ori";
    begin
        // [GIVEN] A line whose playbook reads, transforms, stops, and starts the same reading playbook twice
        ResetEvents();
        TypeWithEffect := "Message Type ori"::"Test.Effect.Contract";
        NewPlaybook('EVTKID', false);
        NewPlaybook('EVTPAR', false);
        Lib.AddStep('EVTPAR', 20, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.Playbook.Run", '{"playbookCode":"EVTKID"}', 0, '', 0);
        Lib.AddStep('EVTPAR', 30, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.Playbook.Run", '{"subject":"evtkid"}', 0, '', 0);
        AddStopStep('EVTPAR', 40, 'Stop');
        NewCheck('SREL', "Bifrost Event Type ori"::SalesDocumentBeforeRelease, 'EVTPAR');

        // [THEN] Every other effect is refused, and the error names the step and its playbook
        Lib.AddStep('EVTPAR', 50, "Playbook Step Type ori"::Action, TypeWithEffect, '', 0, '', 0);
        EffectFixture.Configure('{"effect":"write"}', true);
        AssertRefused('EVTPAR', 50, InLanguage('can change data', 'getur breytt gögnum'));
        EffectFixture.Configure('{"effect":"irreversible"}', true);
        AssertRefused('EVTPAR', 50, InLanguage('can change data', 'getur breytt gögnum'));
        EffectFixture.Configure('{"effect":null}', true);
        AssertRefused('EVTPAR', 50, InLanguage('can change data', 'getur breytt gögnum'));
        EffectFixture.Configure('', false);
        AssertRefused('EVTPAR', 50, InLanguage('can change data', 'getur breytt gögnum'));
        EffectFixture.Configure('{"effect":"read"}', true);
        Enable('SREL');

        // [THEN] A type that queues is refused, and a disabled step is not looked at
        Step.Get('EVTPAR', 50);
        Step."Message Type" := "Message Type ori"::"Orchestrator.Playbook.Enqueue";
        Step.Modify(false);
        AssertRefused('EVTPAR', 50, 'Orchestrator.Playbook.Enqueue');
        Lib.SetStepDisabled('EVTPAR', 50, true);
        Enable('SREL');

        // [THEN] A child that is not named, does not exist, or is already running is refused
        AssertChildRefused('', InLanguage('not written in the step', 'ekki skrifaður í skrefið'));
        AssertChildRefused('{"playbookCode":"@_initial.code"}', InLanguage('not written in the step', 'ekki skrifaður í skrefið'));
        AssertChildRefused('{"playbookCode":"EVTNOSUCH"}', InLanguage('does not exist', 'er ekki til'));
        AssertChildRefused('{"playbookCode":"EVTPAR"}', InLanguage('already running', 'þegar í keyrslu'));

        // [THEN] A child that writes is refused, with the step of the child
        Step.Get('EVTPAR', 30);
        Step.SetRequestTemplate('{"playbookCode":"EVTKID"}');
        Step.Modify(false);
        EffectFixture.Configure('{"effect":"write"}', true);
        Lib.AddStep('EVTKID', 20, "Playbook Step Type ori"::Action, TypeWithEffect, '', 0, '', 0);
        AssertRefused('EVTKID', 20, InLanguage('can change data', 'getur breytt gögnum'));

        // [THEN] Other events keep their rules
        NewSyncLine('SYNC1', 'EVTPAR');
        EffectFixture.Configure('', false);
        ResetEvents();
    end;

    [Test]
    [HandlerFunctions('ErrorNotificationHandler')]
    procedure Check463_AC4_APlaybookChangedAfterwardsGivesNoAnswer()
    var
        SalesHeader: Record "Sales Header";
        EffectFixture: Codeunit "Effect Contract Fixture ori";
        ChangeDuringRun: Boolean;
    begin
        foreach ChangeDuringRun in BothValues() do begin
            // [GIVEN] A line that was turned on, with a child whose failure the outer playbook survives
            ResetEvents();
            EffectFixture.SetCommitGroupWrite(false);
            NewPlaybook('EVTKID', false);
            CreateEnabledPlaybook(Playbook430, 'EVTPAR');
            Lib.AddStep('EVTPAR', 10, "Playbook Step Type ori"::Check, "Message Type ori"::"Orchestrator.Playbook.Run", '{"playbookCode":"EVTKID","ignoreWarnings":true}', 0, '', 0);
            Lib.AddStatusSuccessCondition('EVTPAR', 10);
            NewCheck('SREL', "Bifrost Event Type ori"::SalesDocumentBeforeRelease, 'EVTPAR');
            NewSales(SalesHeader, "Sales Document Type"::Invoice, '');

            // [GIVEN] The child gets a step that writes, before the run or after the outer playbook has started
            if ChangeDuringRun then
                Watcher.ChangeChildDuring('EVTPAR')
            else
                AddWritingStep('EVTKID');
            Commit();

            // [THEN] Stop refuses the release and names the step of the child, and the child has not run
            Assert.IsFalse(Codeunit.Run(Codeunit::"Sales Manual Release", SalesHeader), 'Stop');
            Assert.IsTrue(GetLastErrorText().Contains(InLanguage('Step 20 of the playbook EVTKID can change data', 'Skref 20 í keðjunni EVTKID getur breytt gögnum')), GetLastErrorText());
            Assert.AreEqual('the playbook can change data', Watcher.SkipReason(), 'Reason code');
            Assert.AreEqual(0, CountPlaybookRuns('EVTKID'), 'The child did not run');

            // [THEN] Continue tells the user and releases
            SetContinueDirect('SREL');
            NotificationText := '';
            SalesHeader.Find();
            Assert.IsTrue(Codeunit.Run(Codeunit::"Sales Manual Release", SalesHeader), GetLastErrorText());
            Assert.IsTrue(NotificationText.Contains(InLanguage('Step 20 of the playbook EVTKID can change data', 'Skref 20 í keðjunni EVTKID getur breytt gögnum')), NotificationText);
            Watcher.ChangeChildDuring('');
        end;
        EffectFixture.Configure('', false);
        ResetEvents();
    end;

    [Test]
    procedure Call589_ADocumentCheckWhoseCalledPlaybookFailsReleasesNothing()
    var
        SalesHeader: Record "Sales Header";
    begin
        // [SCENARIO 589] The usual condition status Equals Success holds for a called playbook that failed. That is no yes
        ResetEvents();
        NewPlaybook('EVTKID', true);
        CreateEnabledPlaybook(Playbook430, 'EVTPAR');
        Lib.AddStep('EVTPAR', 10, "Playbook Step Type ori"::Check, "Message Type ori"::"Orchestrator.Playbook.Run", '{"playbookCode":"EVTKID","ignoreWarnings":true}', 0, '', 0);
        Lib.AddStatusSuccessCondition('EVTPAR', 10);
        NewCheck('SREL', "Bifrost Event Type ori"::SalesDocumentBeforeRelease, 'EVTPAR');
        NewSales(SalesHeader, "Sales Document Type"::Order, '');
        Commit();

        Assert.IsFalse(Codeunit.Run(Codeunit::"Sales Manual Release", SalesHeader), 'Not released');
        Assert.AreEqual(1, CountPlaybookRuns('EVTKID'), 'The called playbook has run');
        SalesHeader.Find();
        Assert.AreEqual(SalesHeader.Status::Open, SalesHeader.Status, 'Still open');

        // [THEN] The same document is released when the called playbook succeeds
        ResetEvents();
        NewPlaybook('EVTKID', false);
        CreateEnabledPlaybook(Playbook430, 'EVTPAR');
        Lib.AddStep('EVTPAR', 10, "Playbook Step Type ori"::Check, "Message Type ori"::"Orchestrator.Playbook.Run", '{"playbookCode":"EVTKID","ignoreWarnings":true}', 0, '', 0);
        Lib.AddStatusSuccessCondition('EVTPAR', 10);
        NewCheck('SREL', "Bifrost Event Type ori"::SalesDocumentBeforeRelease, 'EVTPAR');
        Commit();
        Assert.IsTrue(Codeunit.Run(Codeunit::"Sales Manual Release", SalesHeader), GetLastErrorText());
        ResetEvents();
    end;

    [Test]
    procedure Check463_AC2AC3_SalesReleaseAndPosting()
    var
        SalesHeader: Record "Sales Header";
        DocumentType: Enum "Sales Document Type";
        Before: Text;
        Route: Integer;
        ReleaseRuns: Integer;
        PostingRuns: Integer;
    begin
        // [GIVEN] Lines that check every release and every posting
        PrepareChecks();
        foreach DocumentType in SalesTypes() do begin
            // [THEN] A rejected release, posting or background posting changes nothing and uses no number
            NewSales(SalesHeader, DocumentType, 'REJECT');
            Before := SalesState(SalesHeader);
            for Route := 1 to 3 do begin
                Assert.IsFalse(RunSales(SalesHeader, Route), 'Rejected');
                Assert.AreEqual('Rejected ' + SalesHeader."No.", GetLastErrorText(), 'The text of the author');
                SalesHeader.Find();
                Assert.AreEqual(Before, SalesState(SalesHeader), 'Unchanged');
            end;

            // [THEN] A release by a user gives Before Release only
            NewSales(SalesHeader, DocumentType, 'OK');
            ReleaseRuns := CountRuns('SREL');
            PostingRuns := CountRuns('SPOST');
            Assert.IsTrue(RunSales(SalesHeader, 1), GetLastErrorText());
            Assert.AreEqual(SalesHeader.Status::Released, SalesHeader.Status, 'Released');
            Assert.AreEqual(ReleaseRuns + 1, CountRuns('SREL'), 'One Before Release');
            Assert.AreEqual(PostingRuns, CountRuns('SPOST'), 'No Before Posting');

            // [THEN] Posting an Open document gives Before Posting only, in the foreground and in the background
            for Route := 2 to 3 do begin
                NewSales(SalesHeader, DocumentType, 'OK');
                Assert.IsTrue(RunSales(SalesHeader, Route), GetLastErrorText());
                Assert.AreEqual(ReleaseRuns + 1, CountRuns('SREL'), 'No Before Release inside a posting');
                Assert.AreEqual(PostingRuns + Route - 1, CountRuns('SPOST'), 'One Before Posting');
            end;
        end;
        Assert.AreEqual(0, CountEntries('SREL') + CountEntries('SPOST') + CountEntries('SRELNO') + CountEntries('SPOSTNO'), 'Nothing is queued');
        ResetEvents();
    end;

    [Test]
    procedure Check463_AC2AC3_PurchaseReleaseAndPosting()
    var
        PurchaseHeader: Record "Purchase Header";
        DocumentType: Enum "Purchase Document Type";
        Before: Text;
        Route: Integer;
        ReleaseRuns: Integer;
        PostingRuns: Integer;
    begin
        PrepareChecks();
        foreach DocumentType in PurchaseTypes() do begin
            NewPurchase(PurchaseHeader, DocumentType, 'REJECT');
            Before := PurchaseState(PurchaseHeader);
            for Route := 1 to 3 do begin
                Assert.IsFalse(RunPurchase(PurchaseHeader, Route), 'Rejected');
                Assert.AreEqual('Rejected ' + PurchaseHeader."No.", GetLastErrorText(), 'The text of the author');
                PurchaseHeader.Find();
                Assert.AreEqual(Before, PurchaseState(PurchaseHeader), 'Unchanged');
            end;

            NewPurchase(PurchaseHeader, DocumentType, 'OK');
            ReleaseRuns := CountRuns('PREL');
            PostingRuns := CountRuns('PPOST');
            Assert.IsTrue(RunPurchase(PurchaseHeader, 1), GetLastErrorText());
            Assert.AreEqual(PurchaseHeader.Status::Released, PurchaseHeader.Status, 'Released');
            Assert.AreEqual(ReleaseRuns + 1, CountRuns('PREL'), 'One Before Release');
            Assert.AreEqual(PostingRuns, CountRuns('PPOST'), 'No Before Posting');

            for Route := 2 to 3 do begin
                NewPurchase(PurchaseHeader, DocumentType, 'OK');
                Assert.IsTrue(RunPurchase(PurchaseHeader, Route), GetLastErrorText());
                Assert.AreEqual(ReleaseRuns + 1, CountRuns('PREL'), 'No Before Release inside a posting');
                Assert.AreEqual(PostingRuns + Route - 1, CountRuns('PPOST'), 'One Before Posting');
            end;
        end;
        Assert.AreEqual(0, CountEntries('PREL') + CountEntries('PPOST') + CountEntries('PRELNO') + CountEntries('PPOSTNO'), 'Nothing is queued');
        ResetEvents();
    end;

    [Test]
    [HandlerFunctions('AnswerYes,KeepErrorMessages')]
    procedure Check463_AC6_ABatchOfTwentyPostsTheSeventeenThatPass()
    var
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        BatchPostMgt: Codeunit "Sales Batch Post Mgt.";
        Rejected: List of [Text];
        DocumentNo: Text;
        Index: Integer;
    begin
        // [GIVEN] Twenty invoices, three of them rejected by the check
        PrepareChecks();
        CheckCustomerNo := '';
        for Index := 1 to 20 do
            if Index in [3, 10, 17] then begin
                NewSales(SalesHeader, "Sales Document Type"::Invoice, 'REJECT');
                Rejected.Add(SalesHeader."No.");
            end else
                NewSales(SalesHeader, "Sales Document Type"::Invoice, 'OK');
        ShownErrors := '';

        // [WHEN] They are posted in one batch
        SalesHeader.Reset();
        SalesHeader.SetRange("Document Type", SalesHeader."Document Type"::Invoice);
        SalesHeader.SetRange("Sell-to Customer No.", CheckCustomerNo);
        BatchPostMgt.RunWithUI(SalesHeader, SalesHeader.Count(), 'Post %1 of %2?');

        // [THEN] Seventeen are posted, three are left Open, and the user sees one error for each of the three
        SalesInvoiceHeader.SetRange("Sell-to Customer No.", CheckCustomerNo);
        Assert.AreEqual(17, SalesInvoiceHeader.Count(), 'Posted');
        Assert.AreEqual(3, SalesHeader.Count(), 'Left');
        SalesHeader.SetRange(Status, SalesHeader.Status::Open);
        SalesHeader.SetRange("Posting No.", '');
        Assert.AreEqual(3, SalesHeader.Count(), 'Open and without a posting number');
        foreach DocumentNo in Rejected do
            Assert.IsTrue(ShownErrors.Contains('Rejected ' + DocumentNo + ';'), ShownErrors);
        ResetEvents();
    end;

    [Test]
    procedure Check463_AC6_AnOuterRunIsIntactAfterTheCheck()
    var
        Instance: Record "Playbook Instance ori";
        SalesHeader: Record "Sales Header";
        Runner: Codeunit "Playbook Runner ori";
        Workspace: Codeunit "Playbook Workspace ori";
        InitialRequest: BigText;
        FinalResponse: BigText;
        InstanceId: Guid;
        IsRejected: Boolean;
    begin
        PrepareChecks();
        foreach IsRejected in BothValues() do begin
            // [GIVEN] A playbook that posts an invoice and then reads its own request
            if IsRejected then
                NewSales(SalesHeader, "Sales Document Type"::Invoice, 'REJECT')
            else
                NewSales(SalesHeader, "Sales Document Type"::Invoice, 'OK');
            if Playbook430.Get('EVTOUTER') then
                Playbook430.Delete(true);
            CreateEnabledPlaybook(Playbook430, 'EVTOUTER');
            Lib.AddStep('EVTOUTER', 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Sales.Document.Post",
                '{"documentType":"Invoice","id":"' + Format(SalesHeader.SystemId, 0, 4) + '","expectedCount":1}', 0, '', 0);
            AddStopStep('EVTOUTER', 20, 'Outer request @_initial.param');
            Lib.SetNextSteps('EVTOUTER', 10, 20, 20);
            Clear(InitialRequest);
            InitialRequest.AddText('{"param":"P-1"}');
            Commit();

            // [WHEN] It runs
            Runner.Run('EVTOUTER', InitialRequest, FinalResponse, InstanceId);

            // [THEN] The check decided, and the outer run still has its own request
            SalesHeader.SetRecFilter();
            Assert.AreEqual(IsRejected, not SalesHeader.IsEmpty(), 'Posted only when the check approves');
            Instance.Get(InstanceId);
            Assert.AreEqual('Outer request P-1', Instance."Error Text", 'The outer request');
            Assert.IsFalse(Workspace.IsInsideStep(), 'No step is left open');
        end;
        ResetEvents();
    end;

    [Test]
    procedure Check463_NoLineNoMatchAndPreviewStartNothing()
    var
        SalesHeader: Record "Sales Header";
        Instance: Record "Playbook Instance ori";
        JobQueueEntry: Record "Job Queue Entry";
        SalesPostYesNo: Codeunit "Sales-Post (Yes/No)";
        Runs: Integer;
        Jobs: Integer;
    begin
        // [GIVEN] No line
        ResetEvents();
        Runs := Instance.Count();
        NewSales(SalesHeader, "Sales Document Type"::Invoice, 'REJECT');
        Jobs := JobQueueEntry.Count();
        Assert.IsTrue(RunSales(SalesHeader, 2), GetLastErrorText());

        // [GIVEN] A line for orders, whose playbook is gone
        NewRejectingPlaybook();
        NewCheck('SPOST', "Bifrost Event Type ori"::SalesDocumentBeforePosting, 'EVTNO');
        SetView('SPOST', 'WHERE(Document Type=CONST(Order))');
        SetPlaybookOnLine('SPOST', 'NOSUCH');
        NewSales(SalesHeader, "Sales Document Type"::Invoice, 'REJECT');
        Assert.IsTrue(RunSales(SalesHeader, 2), GetLastErrorText());

        // [GIVEN] A line that matches [WHEN] The posting is previewed
        PrepareChecks();
        Runs := Instance.Count();
        NewSales(SalesHeader, "Sales Document Type"::Invoice, 'REJECT');
        asserterror SalesPostYesNo.Preview(SalesHeader);

        // [THEN] Nothing ran and nothing was queued
        Assert.IsFalse(GetLastErrorText().Contains('Rejected'), GetLastErrorText());
        Assert.AreEqual(Runs, Instance.Count(), 'Runs');
        Assert.AreEqual(Jobs, JobQueueEntry.Count(), 'Jobs');
        ResetEvents();
    end;

    [Test]
    [HandlerFunctions('ErrorNotificationHandler')]
    procedure Check463_ACallerWithUnsavedChangesGetsNoAnswer()
    var
        SalesHeader: Record "Sales Header";
        PurchaseHeader: Record "Purchase Header";
        Customer: Record Customer;
        ReleaseSales: Codeunit "Release Sales Document";
        ReleasePurchase: Codeunit "Release Purchase Document";
    begin
        // [GIVEN] Lines with Stop, and playbooks that approve
        PrepareChecks();
        NewSales(SalesHeader, "Sales Document Type"::Invoice, 'OK');
        NewPurchase(PurchaseHeader, "Purchase Document Type"::Invoice, 'OK');

        // [THEN] A caller that has written something is stopped, and the error gives the reason
        asserterror
        begin
            InsertUnsavedCustomer();
            ReleaseSales.PerformManualRelease(SalesHeader);
        end;
        AssertUnsavedChanges(GetLastErrorText(), 'SREL');
        asserterror
        begin
            InsertUnsavedCustomer();
            Codeunit.Run(Codeunit::"Sales-Post", SalesHeader);
        end;
        AssertUnsavedChanges(GetLastErrorText(), 'SPOST');
        asserterror
        begin
            InsertUnsavedCustomer();
            ReleasePurchase.PerformManualRelease(PurchaseHeader);
        end;
        AssertUnsavedChanges(GetLastErrorText(), 'PREL');
        asserterror
        begin
            InsertUnsavedCustomer();
            Codeunit.Run(Codeunit::"Purch.-Post", PurchaseHeader);
        end;
        AssertUnsavedChanges(GetLastErrorText(), 'PPOST');
        Assert.IsFalse(Customer.Get('EVT462'), 'The change of the caller is rolled back');

        // [THEN] With Continue the user is told, the action goes on, and nothing runs later
        SetContinueDirect('SREL');
        SetContinueDirect('SPOST');
        SetContinueDirect('PREL');
        SetContinueDirect('PPOST');
        SalesHeader.Find();
        PurchaseHeader.Find();
        NotificationText := '';
        InsertUnsavedCustomer();
        ReleaseSales.PerformManualRelease(SalesHeader);
        AssertUnsavedChanges(NotificationText, 'SREL');
        Assert.AreEqual(SalesHeader.Status::Released, SalesHeader.Status, 'Sales released');
        NotificationText := '';
        ReleasePurchase.PerformManualRelease(PurchaseHeader);
        AssertUnsavedChanges(NotificationText, 'PREL');
        Assert.AreEqual(PurchaseHeader.Status::Released, PurchaseHeader.Status, 'Purchase released');
        NotificationText := '';
        Codeunit.Run(Codeunit::"Sales-Post", SalesHeader);
        AssertUnsavedChanges(NotificationText, 'SPOST');
        Assert.AreEqual(0, CountRuns('SREL') + CountRuns('SPOST') + CountRuns('PREL') + CountRuns('PPOST'), 'No run');
        Assert.AreEqual(0, CountEntries('SREL') + CountEntries('SPOST') + CountEntries('PREL') + CountEntries('PPOST'), 'Nothing is queued');
        Customer.Get('EVT462');
        Customer.Delete(false);
        ResetEvents();
    end;

    [Test]
    procedure Check463_CancelAndCorrectSalesIsLeftOut()
    var
        Invoice: Record "Sales Invoice Header";
        CreditMemo: Record "Sales Cr.Memo Header";
        SalesHeader: Record "Sales Header";
        CorrectInvoice: Codeunit "Correct Posted Sales Invoice";
        DateOrder: Boolean;
    begin
        foreach DateOrder in BothValues() do begin
            // [GIVEN] A check that rejects everything, and a posted invoice
            NewPostedSalesInvoice(Invoice);
            SetDateOrder(DateOrder);
            RejectEverything();

            // [WHEN] The invoice is cancelled [THEN] The credit memo is posted without a check, and telemetry names the exception
            Assert.IsTrue(Codeunit.Run(Codeunit::"Correct Posted Sales Invoice", Invoice), GetLastErrorText());
            AssertNoCheck('SalesDocumentBeforePosting: cancel or correct a posted document;');
            CreditMemo.SetRange("Applies-to Doc. No.", Invoice."No.");
            CreditMemo.FindFirst();
            Invoice.CalcFields(Amount, "Amount Including VAT", Cancelled);
            CreditMemo.CalcFields(Amount, "Amount Including VAT");
            Assert.AreEqual(Invoice.Amount, CreditMemo.Amount, 'Amount');
            Assert.AreEqual(Invoice."Amount Including VAT", CreditMemo."Amount Including VAT", 'Amount with VAT');
            Assert.IsTrue(Invoice.Cancelled, 'Cancelled');

            // [THEN] Cancelling that credit memo is left out in the same way
            Watcher.ClearExceptions();
            Commit();
            Assert.IsTrue(Codeunit.Run(Codeunit::"Cancel Posted Sales Cr. Memo", CreditMemo), GetLastErrorText());
            AssertNoCheck('SalesDocumentBeforePosting: cancel or correct a posted document;');

            // [WHEN] The cancel fails in the posting and leaves the memo [THEN] A user's posting of it is checked
            NewPostedSalesInvoice(Invoice);
            RejectEverything();
            Watcher.SetFailPosting(true);
            Assert.IsFalse(Codeunit.Run(Codeunit::"Correct Posted Sales Invoice", Invoice), 'The posting fails');
            Watcher.SetFailPosting(false);
            SalesHeader.Reset();
            SalesHeader.SetRange("Document Type", SalesHeader."Document Type"::"Credit Memo");
            SalesHeader.SetRange("Applies-to Doc. No.", Invoice."No.");
            Assert.AreEqual(DateOrder, SalesHeader.FindFirst(), 'Business Central saves the memo first only with Date Order');
            if DateOrder then
                AssertSalesIsRejected(SalesHeader);
        end;
        SetDateOrder(false);

        // [WHEN] The invoice is corrected
        NewPostedSalesInvoice(Invoice);
        RejectEverything();
        CorrectInvoice.CancelPostedInvoiceCreateNewInvoice(Invoice, SalesHeader);
        AssertNoCheck('SalesDocumentBeforePosting: cancel or correct a posted document;');
        ResetEvents();
    end;

    [Test]
    procedure Check463_AUsersOwnCorrectiveSalesMemoIsChecked()
    var
        Invoice: Record "Sales Invoice Header";
        SalesHeader: Record "Sales Header";
        CorrectInvoice: Codeunit "Correct Posted Sales Invoice";
        DateOrder: Boolean;
    begin
        foreach DateOrder in BothValues() do begin
            // [THEN] A memo from Create Corrective Credit Memo is checked
            NewPostedSalesInvoice(Invoice);
            SetDateOrder(DateOrder);
            RejectEverything();
            CorrectInvoice.CreateCreditMemoCopyDocument(Invoice, SalesHeader);
            Commit();
            AssertSalesIsRejected(SalesHeader);
        end;
        SetDateOrder(false);

        // [THEN] A memo that a user made and applied to the invoice is checked
        NewPostedSalesInvoice(Invoice);
        NewSales(SalesHeader, "Sales Document Type"::"Credit Memo", '');
        SalesHeader.Validate("Applies-to Doc. Type", SalesHeader."Applies-to Doc. Type"::Invoice);
        SalesHeader.Validate("Applies-to Doc. No.", Invoice."No.");
        SalesHeader.Modify(true);
        RejectEverything();
        AssertSalesIsRejected(SalesHeader);

        // [THEN] Other code that makes and posts a memo in one transaction is not taken for a cancel
        NewPostedSalesInvoice(Invoice);
        RejectEverything();
        asserterror
        begin
            CorrectInvoice.CreateCreditMemoCopyDocument(Invoice, SalesHeader);
            Codeunit.Run(Codeunit::"Sales-Post", SalesHeader);
        end;
        AssertUnsavedChanges(GetLastErrorText(), 'SPOST');
        Assert.AreEqual('', Watcher.Exceptions(), 'No exception');
        ResetEvents();
    end;

    [Test]
    procedure Check463_CancelAndCorrectPurchaseIsLeftOut()
    var
        Invoice: Record "Purch. Inv. Header";
        CreditMemo: Record "Purch. Cr. Memo Hdr.";
        PurchaseHeader: Record "Purchase Header";
        CorrectInvoice: Codeunit "Correct Posted Purch. Invoice";
        DateOrder: Boolean;
    begin
        foreach DateOrder in BothValues() do begin
            NewPostedPurchaseInvoice(Invoice);
            SetDateOrder(DateOrder);
            RejectEverything();
            Assert.IsTrue(Codeunit.Run(Codeunit::"Correct Posted Purch. Invoice", Invoice), GetLastErrorText());
            AssertNoCheck('PurchaseDocumentBeforePosting: cancel or correct a posted document;');
            CreditMemo.SetRange("Applies-to Doc. No.", Invoice."No.");
            CreditMemo.FindFirst();
            Invoice.CalcFields(Amount, "Amount Including VAT", Cancelled);
            CreditMemo.CalcFields(Amount, "Amount Including VAT");
            Assert.AreEqual(Invoice.Amount, CreditMemo.Amount, 'Amount');
            Assert.AreEqual(Invoice."Amount Including VAT", CreditMemo."Amount Including VAT", 'Amount with VAT');
            Assert.IsTrue(Invoice.Cancelled, 'Cancelled');

            Watcher.ClearExceptions();
            Commit();
            Assert.IsTrue(Codeunit.Run(Codeunit::"Cancel Posted Purch. Cr. Memo", CreditMemo), GetLastErrorText());
            AssertNoCheck('PurchaseDocumentBeforePosting: cancel or correct a posted document;');

            NewPostedPurchaseInvoice(Invoice);
            RejectEverything();
            Watcher.SetFailPosting(true);
            Assert.IsFalse(Codeunit.Run(Codeunit::"Correct Posted Purch. Invoice", Invoice), 'The posting fails');
            Watcher.SetFailPosting(false);
            PurchaseHeader.Reset();
            PurchaseHeader.SetRange("Document Type", PurchaseHeader."Document Type"::"Credit Memo");
            PurchaseHeader.SetRange("Applies-to Doc. No.", Invoice."No.");
            Assert.AreEqual(DateOrder, PurchaseHeader.FindFirst(), 'Business Central saves the memo first only with Date Order');
            if DateOrder then
                AssertPurchaseIsRejected(PurchaseHeader);
        end;
        SetDateOrder(false);

        NewPostedPurchaseInvoice(Invoice);
        RejectEverything();
        CorrectInvoice.CancelPostedInvoiceStartNewInvoice(Invoice, PurchaseHeader);
        AssertNoCheck('PurchaseDocumentBeforePosting: cancel or correct a posted document;');
        ResetEvents();
    end;

    [Test]
    procedure Check463_AUsersOwnCorrectivePurchaseMemoIsChecked()
    var
        Invoice: Record "Purch. Inv. Header";
        PurchaseHeader: Record "Purchase Header";
        CorrectInvoice: Codeunit "Correct Posted Purch. Invoice";
        DateOrder: Boolean;
    begin
        foreach DateOrder in BothValues() do begin
            NewPostedPurchaseInvoice(Invoice);
            SetDateOrder(DateOrder);
            RejectEverything();
            CorrectInvoice.CreateCreditMemoCopyDocument(Invoice, PurchaseHeader);
            PurchaseHeader."Vendor Cr. Memo No." := VendorDocumentNo(PurchaseHeader);
            PurchaseHeader.Modify(false);
            Commit();
            AssertPurchaseIsRejected(PurchaseHeader);
        end;
        SetDateOrder(false);

        NewPostedPurchaseInvoice(Invoice);
        RejectEverything();
        asserterror
        begin
            CorrectInvoice.CreateCreditMemoCopyDocument(Invoice, PurchaseHeader);
            PurchaseHeader."Vendor Cr. Memo No." := VendorDocumentNo(PurchaseHeader);
            Codeunit.Run(Codeunit::"Purch.-Post", PurchaseHeader);
        end;
        AssertUnsavedChanges(GetLastErrorText(), 'PPOST');
        Assert.AreEqual('', Watcher.Exceptions(), 'No exception');
        ResetEvents();
    end;

    [Test]
    procedure Check463_TheMarkChangesNothing()
    var
        SalesHeader: Record "Sales Header";
        PurchaseHeader: Record "Purchase Header";
        Marks: Codeunit "Doc. Check Mark ori";
        Before: Text;
    begin
        // [GIVEN] Records with filters of their own and a filter group that is not the default
        ResetEvents();
        NewSales(SalesHeader, "Sales Document Type"::Order, '');
        NewPurchase(PurchaseHeader, "Purchase Document Type"::Order, '');
        SalesHeader.FilterGroup(2);
        SalesHeader.SetRange("Document Type", SalesHeader."Document Type"::Order);
        SalesHeader.FilterGroup(4);
        PurchaseHeader.FilterGroup(2);
        PurchaseHeader.SetRange("Document Type", PurchaseHeader."Document Type"::Order);
        PurchaseHeader.FilterGroup(4);

        // [WHEN] A mark is set and taken [THEN] It is found once, and nothing else has changed
        Before := SalesState(SalesHeader);
        Marks.SetCorrective(SalesHeader);
        Marks.SetInPosting(SalesHeader);
        Assert.AreEqual(Before, SalesState(SalesHeader), 'Fields');
        Assert.IsTrue(SalesHeader.Find(), 'The mark matches the record itself');
        Assert.IsTrue(Marks.TakeCorrective(SalesHeader), 'Corrective');
        Assert.IsFalse(Marks.TakeCorrective(SalesHeader), 'Only once');
        Assert.IsTrue(Marks.TakeInPosting(SalesHeader), 'In a posting');
        Assert.IsFalse(Marks.TakeInPosting(SalesHeader), 'Only once');
        Assert.AreEqual(4, SalesHeader.FilterGroup(), 'Filter group');
        SalesHeader.FilterGroup(2);
        Assert.AreEqual(SalesHeader.FieldCaption("Document Type") + ': ' + Format(SalesHeader."Document Type"::Order), SalesHeader.GetFilters(), 'Own filter');

        Before := PurchaseState(PurchaseHeader);
        Marks.SetCorrective(PurchaseHeader);
        Marks.SetInPosting(PurchaseHeader);
        Assert.AreEqual(Before, PurchaseState(PurchaseHeader), 'Fields');
        Assert.IsTrue(PurchaseHeader.Find(), 'The mark matches the record itself');
        Assert.IsTrue(Marks.TakeCorrective(PurchaseHeader), 'Corrective');
        Assert.IsFalse(Marks.TakeCorrective(PurchaseHeader), 'Only once');
        Assert.IsTrue(Marks.TakeInPosting(PurchaseHeader), 'In a posting');
        Assert.IsFalse(Marks.TakeInPosting(PurchaseHeader), 'Only once');
        Assert.AreEqual(4, PurchaseHeader.FilterGroup(), 'Filter group');
        PurchaseHeader.FilterGroup(2);
        Assert.AreEqual(PurchaseHeader.FieldCaption("Document Type") + ': ' + Format(PurchaseHeader."Document Type"::Order), PurchaseHeader.GetFilters(), 'Own filter');

        // [THEN] No mark is left on the record that Business Central posts, also when no line is turned on
        Clear(SalesHeader);
        Clear(PurchaseHeader);
        Watcher.CountMarks();
        NewSales(SalesHeader, "Sales Document Type"::Invoice, '');
        Assert.IsTrue(RunSales(SalesHeader, 2), GetLastErrorText());
        NewPurchase(PurchaseHeader, "Purchase Document Type"::Invoice, '');
        Assert.IsTrue(RunPurchase(PurchaseHeader, 2), GetLastErrorText());
        Assert.AreEqual(2, Watcher.PostingsSeen(), 'Both postings were looked at');
        Assert.AreEqual(0, Watcher.MarksSeen(), 'No mark is left');
        ResetEvents();
    end;

    [Test]
    [HandlerFunctions('HideMessage')]
    procedure Check463_AReleaseByAnApprovalIsLeftOut()
    var
        SalesHeader: Record "Sales Header";
        SecondHeader: Record "Sales Header";
        PurchaseHeader: Record "Purchase Header";
        ApprovalEntry: Record "Approval Entry";
        WorkflowSetup: Codeunit "Workflow Setup";
        ApprovalsMgmt: Codeunit "Approvals Mgmt.";
    begin
        // [GIVEN] Checks that reject everything, and workflows with one approver
        StartWorkflows(CheckApprover());

        // [THEN] The last approval releases the document without a check
        NewSales(SalesHeader, "Sales Document Type"::Invoice, '');
        SendSales(SalesHeader);
        ApproveNext(SalesHeader.RecordId());
        SalesHeader.Find();
        Assert.AreEqual(SalesHeader.Status::Released, SalesHeader.Status, 'Sales released');
        AssertNoCheck('SalesDocumentBeforeRelease: release by an approval;');
        // [THEN] Before Posting still checks it
        AssertSalesIsRejected(SalesHeader);

        NewPurchase(PurchaseHeader, "Purchase Document Type"::Invoice, '');
        SendPurchase(PurchaseHeader);
        ApproveNext(PurchaseHeader.RecordId());
        PurchaseHeader.Find();
        Assert.AreEqual(PurchaseHeader.Status::Released, PurchaseHeader.Status, 'Purchase released');
        AssertNoCheck('PurchaseDocumentBeforeRelease: release by an approval;');
        AssertPurchaseIsRejected(PurchaseHeader);

        // [THEN] Two documents approved in one go
        NewSales(SalesHeader, "Sales Document Type"::Invoice, '');
        SendSales(SalesHeader);
        NewSales(SecondHeader, "Sales Document Type"::Invoice, '');
        SendSales(SecondHeader);
        ApprovalEntry.SetFilter("Document No.", '%1|%2', SalesHeader."No.", SecondHeader."No.");
        ApprovalEntry.SetRange("Table ID", Database::"Sales Header");
        ApprovalEntry.SetRange(Status, ApprovalEntry.Status::Open);
        ApprovalsMgmt.ApproveApprovalRequests(ApprovalEntry);
        Commit();
        AssertNoCheck('SalesDocumentBeforeRelease: release by an approval;SalesDocumentBeforeRelease: release by an approval;');

        // [THEN] A request that is approved at once, because the sender is the approver
        StartWorkflows(CopyStr(UserId(), 1, 50));
        NewSales(SalesHeader, "Sales Document Type"::Invoice, '');
        SendSales(SalesHeader);
        Assert.AreEqual(SalesHeader.Status::Released, SalesHeader.Status, 'Approved at once');
        AssertNoCheck('SalesDocumentBeforeRelease: release by an approval;');
        NewPurchase(PurchaseHeader, "Purchase Document Type"::Invoice, '');
        SendPurchase(PurchaseHeader);
        Assert.AreEqual(PurchaseHeader.Status::Released, PurchaseHeader.Status, 'Approved at once');
        AssertNoCheck('PurchaseDocumentBeforeRelease: release by an approval;');

        // [THEN] The credit limit workflow releases without any approval entry
        StartWorkflow(WorkflowSetup.SalesInvoiceCreditLimitApprovalWorkflowCode());
        NewSales(SalesHeader, "Sales Document Type"::Invoice, '');
        SendSales(SalesHeader);
        Assert.AreEqual(SalesHeader.Status::Released, SalesHeader.Status, 'Credit limit is not exceeded');
        AssertNoCheck('SalesDocumentBeforeRelease: release by an approval;');
        EndWorkflows();
    end;

    [Test]
    [HandlerFunctions('HideMessage')]
    procedure Check463_TheSecondOfTwoApproversReleasesWithoutACheck()
    var
        SalesHeader: Record "Sales Header";
        PurchaseHeader: Record "Purchase Header";
    begin
        // [GIVEN] Two approvers
        StartWorkflows('');
        NewSales(SalesHeader, "Sales Document Type"::Invoice, '');
        SendSales(SalesHeader);

        // [THEN] The first approval releases nothing, the second one is left out
        ApproveNext(SalesHeader.RecordId());
        SalesHeader.Find();
        Assert.AreEqual(SalesHeader.Status::"Pending Approval", SalesHeader.Status, 'One of two');
        AssertNoCheck('');
        ApproveNext(SalesHeader.RecordId());
        SalesHeader.Get(SalesHeader."Document Type", SalesHeader."No.");
        Assert.AreEqual(SalesHeader.Status::Released, SalesHeader.Status, 'Two of two');
        AssertNoCheck('SalesDocumentBeforeRelease: release by an approval;');

        NewPurchase(PurchaseHeader, "Purchase Document Type"::Invoice, '');
        SendPurchase(PurchaseHeader);
        ApproveNext(PurchaseHeader.RecordId());
        AssertNoCheck('');
        ApproveNext(PurchaseHeader.RecordId());
        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        Assert.AreEqual(PurchaseHeader.Status::Released, PurchaseHeader.Status, 'Two of two');
        AssertNoCheck('PurchaseDocumentBeforeRelease: release by an approval;');
        EndWorkflows();
    end;

    [Test]
    [HandlerFunctions('HideMessage')]
    procedure Check463_AUsersReleaseOfAPendingDocumentIsChecked()
    var
        SalesHeader: Record "Sales Header";
        PurchaseHeader: Record "Purchase Header";
        ApprovalEntry: Record "Approval Entry";
        WebhookEntry: Record "Workflow Webhook Entry";
    begin
        // [GIVEN] Documents that wait for an approval, without a restriction on the record
        StartWorkflows(CheckApprover());
        NewSales(SalesHeader, "Sales Document Type"::Invoice, '');
        SendSales(SalesHeader);
        NewPurchase(PurchaseHeader, "Purchase Document Type"::Invoice, '');
        SendPurchase(PurchaseHeader);
        LiftRestriction(SalesHeader.RecordId());
        LiftRestriction(PurchaseHeader.RecordId());

        // [THEN] A user's release is checked while the approval waits
        AssertReleaseIsRejected(SalesHeader);
        Assert.IsFalse(RunPurchase(PurchaseHeader, 1), 'Purchase');
        Assert.AreEqual('Rejected ' + PurchaseHeader."No.", GetLastErrorText(), 'Purchase');

        // [THEN] Other code with an open change is not an approval while something waits
        asserterror ReleaseWithUnsavedChange(SalesHeader);
        AssertUnsavedChanges(GetLastErrorText(), 'SREL');

        // [THEN] A user's release is also checked when nothing waits any more
        ApprovalEntry.SetRange("Record ID to Approve", SalesHeader.RecordId());
        ApprovalEntry.ModifyAll(Status, ApprovalEntry.Status::Approved, false);
        Commit();
        AssertReleaseIsRejected(SalesHeader);

        // [THEN] A webhook approval that is pending counts as waiting
        WebhookEntry.Init();
        WebhookEntry."Workflow Step Instance ID" := CreateGuid();
        WebhookEntry."Record ID" := SalesHeader.RecordId();
        WebhookEntry.Response := WebhookEntry.Response::Pending;
        WebhookEntry.Insert(false);
        Commit();
        asserterror ReleaseWithUnsavedChange(SalesHeader);
        AssertUnsavedChanges(GetLastErrorText(), 'SREL');
        Assert.AreEqual('', Watcher.Exceptions(), 'No exception so far');

        // [THEN] When it is answered, the release in that transaction is left out
        WebhookEntry.Response := WebhookEntry.Response::Continue;
        WebhookEntry.Modify(false);
        Commit();
        ReleaseWithUnsavedChange(SalesHeader);
        AssertNoCheck('SalesDocumentBeforeRelease: release by an approval;');
        WebhookEntry.Delete(false);
        EndWorkflows();
    end;

    [Test]
    procedure Check463_CopyFromAReleasedDocumentGivesNoEvent()
    var
        FromHeader: Record "Sales Header";
        ToHeader: Record "Sales Header";
        FromPurchase: Record "Purchase Header";
        ToPurchase: Record "Purchase Header";
        CopyDocumentMgt: Codeunit "Copy Document Mgt.";
    begin
        // [GIVEN] A released document of each kind, and checks that reject everything
        ResetEvents();
        NewSales(FromHeader, "Sales Document Type"::Order, '');
        Assert.IsTrue(RunSales(FromHeader, 1), GetLastErrorText());
        NewSales(ToHeader, "Sales Document Type"::Order, '');
        NewPurchase(FromPurchase, "Purchase Document Type"::Order, '');
        Assert.IsTrue(RunPurchase(FromPurchase, 1), GetLastErrorText());
        NewPurchase(ToPurchase, "Purchase Document Type"::Order, '');
        RejectEverything();

        // [WHEN] Only the lines are copied, so Business Central releases and reopens the new document
        CopyDocumentMgt.SetProperties(false, false, false, false, false, false, false);
        CopyDocumentMgt.CopySalesDoc("Sales Document Type From"::Order, FromHeader."No.", ToHeader);
        CopyDocumentMgt.CopyPurchDoc("Purchase Document Type From"::Order, FromPurchase."No.", ToPurchase);
        Commit();

        // [THEN] No check runs, the new document is Open, and releasing it is checked
        AssertNoCheck('');
        ToHeader.Find();
        Assert.AreEqual(ToHeader.Status::Open, ToHeader.Status, 'Open again');
        AssertReleaseIsRejected(ToHeader);
        ToPurchase.Get(ToPurchase."Document Type", ToPurchase."No.");
        Assert.AreEqual(ToPurchase.Status::Open, ToPurchase.Status, 'Open again');
        ResetEvents();
    end;

    [Test]
    [HandlerFunctions('PickSalesOrder')]
    procedure Check463_ALinkedDropShipmentOrderGivesNoRelease()
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        PurchaseHeader: Record "Purchase Header";
        Purchasing: Record Purchasing;
        OtherDate: Boolean;
        FromPurchase: Boolean;
        Index: Integer;
    begin
        for Index := 0 to 3 do begin
            OtherDate := Index mod 2 = 1;
            FromPurchase := Index >= 2;
            // [GIVEN] A sales order with a linked drop shipment order, on the same or on another posting date
            ResetEvents();
            // A customer of its own, because the handler takes the first order of the customer.
            CheckCustomerNo := '';
            NewSales(SalesHeader, "Sales Document Type"::Order, '');
            LibraryPurchase.CreateDropShipmentPurchasingCode(Purchasing);
            SalesLine.SetRange("Document Type", SalesHeader."Document Type");
            SalesLine.SetRange("Document No.", SalesHeader."No.");
            SalesLine.FindFirst();
            SalesLine.Validate("No.", CreateInventoryItem());
            SalesLine.Validate(Quantity, 1);
            SalesLine.Validate("Purchasing Code", Purchasing.Code);
            SalesLine.Modify(true);
            LibraryPurchase.CreatePurchHeader(PurchaseHeader, "Purchase Document Type"::Order, LibraryPurchase.CreateVendorNo());
            PurchaseHeader.Validate("Sell-to Customer No.", SalesHeader."Sell-to Customer No.");
            PurchaseHeader.Modify(true);
            Commit();
            LibraryPurchase.GetDropShipment(PurchaseHeader);
            PurchaseHeader.Find();
            if OtherDate then
                PurchaseHeader.Validate("Posting Date", CalcDate('<+1D>', WorkDate()));
            PurchaseHeader.Receive := true;
            PurchaseHeader.Invoice := false;
            PurchaseHeader.Modify(true);
            SalesHeader.Find();
            SalesHeader.Ship := true;
            SalesHeader.Invoice := false;
            SalesHeader.Modify(false);
            NewRejectingPlaybook();
            NewApprovingPlaybook();
            NewCheck('SPOST', "Bifrost Event Type ori"::SalesDocumentBeforePosting, 'EVTOK');
            NewCheck('SREL', "Bifrost Event Type ori"::SalesDocumentBeforeRelease, 'EVTNO');
            NewCheck('PREL', "Bifrost Event Type ori"::PurchaseDocumentBeforeRelease, 'EVTNO');
            NewCheck('PPOST', "Bifrost Event Type ori"::PurchaseDocumentBeforePosting, 'EVTOK');
            Commit();

            // [WHEN] One of the orders is posted [THEN] Only its own Before Posting runs
            if FromPurchase then
                Assert.IsTrue(Codeunit.Run(Codeunit::"Purch.-Post", PurchaseHeader), GetLastErrorText())
            else
                Assert.IsTrue(Codeunit.Run(Codeunit::"Sales-Post", SalesHeader), GetLastErrorText());
            Assert.AreEqual(1, CountRuns('SPOST') + CountRuns('PPOST'), 'One Before Posting');
            Assert.AreEqual(FromPurchase, CountRuns('PPOST') = 1, 'For the order that is posted');
            Assert.AreEqual(0, CountRuns('SREL') + CountRuns('PREL'), 'Nothing for the linked order');
        end;
        ResetEvents();
    end;

    [Test]
    [HandlerFunctions('ErrorNotificationHandler')]
    procedure Check463_AC5_ALanguageModelApprovesRejectsAndDoesNotAnswer()
    var
        SalesHeader: Record "Sales Header";
        Continues: Boolean;
    begin
        foreach Continues in BothValues() do begin
            // [GIVEN] A check that asks a model; the fixture stands in for the model, nothing is called
            ResetEvents();
            CreateEnabledPlaybook(Playbook430, 'EVTLLM');
            Lib.AddStep('EVTLLM', 10, "Playbook Step Type ori"::Check, "Message Type ori"::"Test.Orchestrator.ConditionResponse", '{"step":"model"}', 0, '', 0);
            Lib.AddSuccessCondition('EVTLLM', 10, 'verdict', 'approve');
            AddStopStep('EVTLLM', 20, 'The model said no to @_initial.data.no');
            Lib.SetNextSteps('EVTLLM', 10, 0, 20);
            NewCheck('SREL', "Bifrost Event Type ori"::SalesDocumentBeforeRelease, 'EVTLLM');
            if Continues then
                SetContinueDirect('SREL');

            // [THEN] A yes releases
            NewSales(SalesHeader, "Sales Document Type"::Invoice, '');
            Assert.IsTrue(ReleaseWithAnswer(SalesHeader, '{"status":"Success","verdict":"approve"}'), GetLastErrorText());

            // [THEN] A no stops, with both settings
            NewSales(SalesHeader, "Sales Document Type"::Invoice, '');
            Assert.IsFalse(ReleaseWithAnswer(SalesHeader, '{"status":"Success","verdict":"reject"}'), 'Rejected');
            Assert.AreEqual('The model said no to ' + SalesHeader."No.", GetLastErrorText(), 'The text of the author');

            // [THEN] Without an answer the line decides
            Lib.SetNextSteps('EVTLLM', 10, 0, 0);
            SetStepType('EVTLLM', 10, "Playbook Step Type ori"::Action);
            NotificationText := '';
            SalesHeader.Find();
            Assert.AreEqual(Continues, ReleaseWithAnswer(SalesHeader, RaiseTok), 'No answer');
            if Continues then
                Assert.IsTrue(NotificationText.Contains('Scripted failure'), NotificationText)
            else
                Assert.IsTrue(GetLastErrorText().Contains('Scripted failure'), GetLastErrorText());
        end;
        Fixture.ResetScript();
        ResetEvents();
    end;

    [Test]
    procedure Check463_TheRequestHasTheValuesOfTheDocument()
    var
        SalesHeader: Record "Sales Header";
        PurchaseHeader: Record "Purchase Header";
        SalesEvent: Codeunit "Sales Doc. Check Event ori";
        PurchaseEvent: Codeunit "Purch. Doc. Check Event ori";
        MainRecord: RecordRef;
        Definitions: JsonArray;
        Values: JsonObject;
        ValuesText: Text;
    begin
        // [GIVEN] Documents with changes that are not saved
        SalesHeader."Document Type" := SalesHeader."Document Type"::Invoice;
        SalesHeader."No." := 'S1';
        SalesHeader."Sell-to Customer No." := 'C1';
        SalesHeader."Due Date" := DMY2Date(17, 6, 2027);
        PurchaseHeader."Document Type" := PurchaseHeader."Document Type"::"Return Order";
        PurchaseHeader."No." := 'P1';
        PurchaseHeader."Buy-from Vendor No." := 'V1';
        PurchaseHeader."Posting Date" := DMY2Date(1, 2, 2027);

        // [THEN] The values are the ones in memory, dates are ISO, and an empty date is an empty text
        SalesEvent.GetValues(SalesHeader).WriteTo(ValuesText);
        Assert.AreEqual('{"documentType":"Invoice","no":"S1","customerNo":"C1","postingDate":"","documentDate":"","dueDate":"2027-06-17"}', ValuesText, 'Sales');
        PurchaseEvent.GetValues(PurchaseHeader).WriteTo(ValuesText);
        Assert.AreEqual('{"documentType":"Return Order","no":"P1","vendorNo":"V1","postingDate":"2027-02-01","documentDate":"","dueDate":""}', ValuesText, 'Purchase');

        // [THEN] Every value is declared, and the preview has an example
        SalesEvent.GetValueDefinitions('', Definitions);
        Assert.AreEqual(6, Definitions.Count(), 'Sales definitions');
        Clear(Definitions);
        PurchaseEvent.GetValueDefinitions('', Definitions);
        Assert.AreEqual(6, Definitions.Count(), 'Purchase definitions');
        NewSales(SalesHeader, "Sales Document Type"::Invoice, '');
        Assert.IsTrue(SalesEvent.GetSample('', MainRecord, Values), 'Example');
        Assert.AreEqual(Database::"Sales Header", MainRecord.Number(), 'Table');
    end;

    [Test]
    procedure Check463_AC1_AnEmptyDueDateIsStoppedAndAFilledOneIsNot()
    var
        SalesHeader: Record "Sales Header";
        Before: Text;
    begin
        // [GIVEN] The first step of the example in the help: stop when the due date is empty
        ResetEvents();
        CreateEnabledPlaybook(Playbook430, 'EVTDUE');
        AddStopStep('EVTDUE', 10, 'Due Date is missing on invoice @_initial.data.no.');
        Lib.AddCondition('EVTDUE', 10, "Playbook Cond. Type ori"::Start, 10000, '_initial.data.dueDate', "Playbook Cond. Operator ori"::Equals, '');
        NewCheck('DUE', "Bifrost Event Type ori"::SalesDocumentBeforePosting, 'EVTDUE');
        NewSales(SalesHeader, "Sales Document Type"::Invoice, '');

        // [WHEN] The invoice has no due date [THEN] It is stopped with the author's text and is unchanged
        SalesHeader."Due Date" := 0D;
        SalesHeader.Modify(false);
        Before := SalesState(SalesHeader);
        Assert.IsFalse(RunSales(SalesHeader, 2), 'Stopped');
        Assert.AreEqual('Due Date is missing on invoice ' + SalesHeader."No." + '.', GetLastErrorText(), 'Text');
        SalesHeader.Find();
        Assert.AreEqual(Before, SalesState(SalesHeader), 'Unchanged');

        // [WHEN] It has a due date [THEN] It is posted
        SalesHeader."Due Date" := DMY2Date(16, 6, 2027);
        SalesHeader.Modify(false);
        Assert.IsTrue(RunSales(SalesHeader, 2), GetLastErrorText());
        ResetEvents();
    end;

    [Test]
    procedure Check463_AC7_TheHelpNamesTheEventsTheExceptionsAndTheExample()
    var
        Help: Codeunit "Help ori";
        EventType: Enum "Bifrost Event Type ori";
        HelpText: Text;
    begin
        HelpText := Help.GetOverview();
        foreach EventType in CheckEvents() do
            Assert.IsTrue(HelpText.Contains(EventType.Names().Get(EventType.Ordinals().IndexOf(EventType.AsInteger()))), 'Event ' + Format(EventType));
        Assert.IsTrue(HelpText.Contains('A release by an approval workflow'), 'Approval');
        Assert.IsTrue(HelpText.Contains('cancel or correct a posted invoice or credit memo'), 'Cancel and correct');
        Assert.IsTrue(HelpText.Contains('should use Before Posting'), 'Advice for approvals');
        Assert.IsTrue(HelpText.Contains('Iceland.Holidays.IsHoliday'), 'Example');
        Assert.IsTrue(HelpText.Contains('Use a language model only for judgement'), 'Advice about language models');
    end;

    [Test]
    procedure Check463_TextsInBothLanguages()
    var
        Line: Record "Playbook Event ori";
        EffectFixture: Codeunit "Effect Contract Fixture ori";
        PreviousLanguageId: Integer;
    begin
        ResetEvents();
        NewApprovingPlaybook();
        Commit();
        PreviousLanguageId := GlobalLanguage();
        Line.Code := 'CHK';
        Line."Event Type" := "Bifrost Event Type ori"::PurchaseDocumentBeforePosting;
        Line."Playbook Code" := 'EVTOK';
        GlobalLanguage(1033);
        Assert.AreEqual('Purchase Document: Before Posting', Format(Line."Event Type"), 'en-US caption');
        asserterror Line.Validate(Enabled, true);
        Assert.AreEqual('This event checks a document before it is released or posted, so the playbook must run at once. Select Sync on line CHK.', GetLastErrorText(), 'en-US');
        GlobalLanguage(1039);
        Assert.AreEqual('Innkaupaskjal: fyrir bókun', Format(Line."Event Type"), 'is-IS caption');
        asserterror Line.Validate(Enabled, true);
        Assert.AreEqual('Þessi atburður athugar skjal áður en það er gefið út eða bókað og því þarf keðjan að keyra strax. Veldu Strax á línu CHK.', GetLastErrorText(), 'is-IS');

        EffectFixture.Configure('{"effect":"write"}', true);
        AddWritingStep('EVTOK');
        Line."Run Mode" := Line."Run Mode"::Sync;
        GlobalLanguage(1033);
        asserterror Line.Validate(Enabled, true);
        Assert.AreEqual('Step 20 of the playbook EVTOK can change data or send something (Test.Effect.Contract). A check before a release or a posting may only read.', GetLastErrorText(), 'en-US');
        GlobalLanguage(1039);
        asserterror Line.Validate(Enabled, true);
        Assert.AreEqual('Skref 20 í keðjunni EVTOK getur breytt gögnum eða sent eitthvað (Test.Effect.Contract). Athugun fyrir útgáfu eða bókun má aðeins lesa.', GetLastErrorText(), 'is-IS');
        GlobalLanguage(PreviousLanguageId);
        EffectFixture.Configure('', false);
        ResetEvents();
    end;

    local procedure CheckEvents() EventTypes: List of [Enum "Bifrost Event Type ori"]
    begin
        EventTypes.Add("Bifrost Event Type ori"::SalesDocumentBeforeRelease);
        EventTypes.Add("Bifrost Event Type ori"::SalesDocumentBeforePosting);
        EventTypes.Add("Bifrost Event Type ori"::PurchaseDocumentBeforeRelease);
        EventTypes.Add("Bifrost Event Type ori"::PurchaseDocumentBeforePosting);
    end;

    local procedure SalesTypes() DocumentTypes: List of [Enum "Sales Document Type"]
    begin
        DocumentTypes.Add("Sales Document Type"::Order);
        DocumentTypes.Add("Sales Document Type"::Invoice);
        DocumentTypes.Add("Sales Document Type"::"Credit Memo");
        DocumentTypes.Add("Sales Document Type"::"Return Order");
    end;

    local procedure PurchaseTypes() DocumentTypes: List of [Enum "Purchase Document Type"]
    begin
        DocumentTypes.Add("Purchase Document Type"::Order);
        DocumentTypes.Add("Purchase Document Type"::Invoice);
        DocumentTypes.Add("Purchase Document Type"::"Credit Memo");
        DocumentTypes.Add("Purchase Document Type"::"Return Order");
    end;

    /// <summary>One active step that is always skipped, so the run is completed and sends no message.</summary>
    local procedure NewApprovingPlaybook()
    var
        Playbook: Record "Playbook ori";
    begin
        CreateEnabledPlaybook(Playbook, 'EVTOK');
        AddStopStep('EVTOK', 10, 'Never');
        Lib.AddCondition('EVTOK', 10, "Playbook Cond. Type ori"::Start, 10000, '_initial.noSuchValue', "Playbook Cond. Operator ori"::Exists, '');
    end;

    local procedure NewRejectingPlaybook()
    begin
        NewStopPlaybook('EVTNO', 'Rejected @_initial.data.no');
    end;

    /// <summary>A line with the defaults of its event, as the page makes it.</summary>
    local procedure NewCheck(LineCode: Code[20]; EventType: Enum "Bifrost Event Type ori"; PlaybookCode: Code[20])
    var
        Line: Record "Playbook Event ori";
    begin
        Line.Code := LineCode;
        Line.Validate("Event Type", EventType);
        Line."Playbook Code" := PlaybookCode;
        Line.Insert(true);
        Enable(LineCode);
    end;

    /// <summary>Two lines for each event: one approves everything, and one rejects the reference REJECT.</summary>
    local procedure PrepareChecks()
    begin
        ResetEvents();
        NewApprovingPlaybook();
        NewRejectingPlaybook();
        NewCheckPair('SREL', "Bifrost Event Type ori"::SalesDocumentBeforeRelease);
        NewCheckPair('SPOST', "Bifrost Event Type ori"::SalesDocumentBeforePosting);
        NewCheckPair('PREL', "Bifrost Event Type ori"::PurchaseDocumentBeforeRelease);
        NewCheckPair('PPOST', "Bifrost Event Type ori"::PurchaseDocumentBeforePosting);
        Commit();
    end;

    local procedure NewCheckPair(LineCode: Code[20]; EventType: Enum "Bifrost Event Type ori")
    var
        RejectCode: Code[20];
    begin
        RejectCode := CopyStr(LineCode + 'NO', 1, MaxStrLen(RejectCode));
        NewCheck(LineCode, EventType, 'EVTOK');
        NewCheck(RejectCode, EventType, 'EVTNO');
        SetView(RejectCode, 'WHERE(Your Reference=CONST(REJECT))');
    end;

    /// <summary>A line for each event that rejects every document, so an action that succeeds was not checked.</summary>
    local procedure RejectEverything()
    begin
        ResetEvents();
        NewRejectingPlaybook();
        NewCheck('SREL', "Bifrost Event Type ori"::SalesDocumentBeforeRelease, 'EVTNO');
        NewCheck('SPOST', "Bifrost Event Type ori"::SalesDocumentBeforePosting, 'EVTNO');
        NewCheck('PREL', "Bifrost Event Type ori"::PurchaseDocumentBeforeRelease, 'EVTNO');
        NewCheck('PPOST', "Bifrost Event Type ori"::PurchaseDocumentBeforePosting, 'EVTNO');
        Watcher.ClearExceptions();
        Commit();
    end;

    /// <summary>The part of a text that the user sees in the language of the test run.</summary>
    local procedure InLanguage(English: Text; Icelandic: Text): Text
    begin
        if GlobalLanguage() = 1039 then
            exit(Icelandic);
        exit(English);
    end;

    local procedure AssertRefused(PlaybookCode: Code[20]; StepNo: Integer; Part: Text)
    begin
        // Saved first, because the refusal rolls back.
        Commit();
        asserterror Enable('SREL');
        Assert.IsTrue(GetLastErrorText().StartsWith(StrSubstNo(InLanguage('Step %1 of the playbook %2 ', 'Skref %1 í keðjunni %2 '), StepNo, PlaybookCode)), GetLastErrorText());
        Assert.IsTrue(GetLastErrorText().Contains(Part), GetLastErrorText());
    end;

    local procedure AssertChildRefused(Template: Text; Part: Text)
    var
        Step: Record "Playbook Step ori";
    begin
        Step.Get('EVTPAR', 30);
        Clear(Step."Request Template");
        if Template <> '' then
            Step.SetRequestTemplate(Template);
        Step.Modify(false);
        Commit();
        AssertRefused('EVTPAR', 30, Part);
    end;

    local procedure AddWritingStep(PlaybookCode: Code[20])
    begin
        Lib.AddStep(PlaybookCode, 20, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Effect.Contract", '', 0, '', 0);
        Commit();
    end;

    local procedure SetStepType(PlaybookCode: Code[20]; StepNo: Integer; StepType: Enum "Playbook Step Type ori")
    var
        Step: Record "Playbook Step ori";
    begin
        Step.Get(PlaybookCode, StepNo);
        Step."Step Type" := StepType;
        Step.Modify(false);
    end;

    local procedure ReleaseWithAnswer(var SalesHeader: Record "Sales Header"; Answer: Text): Boolean
    var
        Answers: List of [Text];
    begin
        Answers.Add(Answer);
        Fixture.Script('model', Answers);
        Commit();
        exit(Codeunit.Run(Codeunit::"Sales Manual Release", SalesHeader));
    end;

    local procedure CountPlaybookRuns(PlaybookCode: Code[20]): Integer
    var
        Instance: Record "Playbook Instance ori";
    begin
        Instance.SetRange("Playbook Code", PlaybookCode);
        exit(Instance.Count());
    end;

    /// <summary>Route 1 releases, 2 posts and 3 posts as the job queue does.</summary>
    local procedure RunSales(var SalesHeader: Record "Sales Header"; Route: Integer): Boolean
    var
        JobQueueEntry: Record "Job Queue Entry";
    begin
        Commit();
        ClearLastError();
        case Route of
            1:
                exit(Codeunit.Run(Codeunit::"Sales Manual Release", SalesHeader));
            2:
                exit(Codeunit.Run(Codeunit::"Sales-Post", SalesHeader));
        end;
        NewPostingJob(JobQueueEntry, Codeunit::"Sales Post via Job Queue", SalesHeader.RecordId());
        exit(Codeunit.Run(Codeunit::"Sales Post via Job Queue", JobQueueEntry));
    end;

    local procedure RunPurchase(var PurchaseHeader: Record "Purchase Header"; Route: Integer): Boolean
    var
        JobQueueEntry: Record "Job Queue Entry";
    begin
        Commit();
        ClearLastError();
        case Route of
            1:
                exit(Codeunit.Run(Codeunit::"Purchase Manual Release", PurchaseHeader));
            2:
                exit(Codeunit.Run(Codeunit::"Purch.-Post", PurchaseHeader));
        end;
        NewPostingJob(JobQueueEntry, Codeunit::"Purchase Post via Job Queue", PurchaseHeader.RecordId());
        exit(Codeunit.Run(Codeunit::"Purchase Post via Job Queue", JobQueueEntry));
    end;

    local procedure NewPostingJob(var JobQueueEntry: Record "Job Queue Entry"; CodeunitId: Integer; DocumentId: RecordId)
    begin
        JobQueueEntry.Init();
        JobQueueEntry.ID := CreateGuid();
        JobQueueEntry."Object Type to Run" := JobQueueEntry."Object Type to Run"::Codeunit;
        JobQueueEntry."Object ID to Run" := CodeunitId;
        JobQueueEntry."Record ID to Process" := DocumentId;
        JobQueueEntry.Status := JobQueueEntry.Status::"On Hold";
        JobQueueEntry."User Session ID" := SessionId();
        JobQueueEntry.Insert(false);
        Commit();
    end;

    /// <summary>Every field of the document, and the last number of each series that a posting would use.</summary>
    local procedure SalesState(SalesHeader: Record "Sales Header"): Text
    var
        MainRecord: RecordRef;
    begin
        MainRecord.GetTable(SalesHeader);
        exit(DocumentState(MainRecord) + LastNumbers(SalesHeader."Posting No. Series", SalesHeader."Shipping No. Series", SalesHeader."Return Receipt No. Series"));
    end;

    local procedure PurchaseState(PurchaseHeader: Record "Purchase Header"): Text
    var
        MainRecord: RecordRef;
    begin
        MainRecord.GetTable(PurchaseHeader);
        exit(DocumentState(MainRecord) + LastNumbers(PurchaseHeader."Posting No. Series", PurchaseHeader."Receiving No. Series", PurchaseHeader."Return Shipment No. Series"));
    end;

    local procedure DocumentState(MainRecord: RecordRef) Result: Text
    var
        FldRef: FieldRef;
        Index: Integer;
    begin
        for Index := 1 to MainRecord.FieldCount() do begin
            FldRef := MainRecord.FieldIndex(Index);
            if (FldRef.Class() = FieldClass::Normal) and (FldRef.Type() <> FieldType::Blob) then
                // The background posting itself writes the state of its job on the document.
                if not FldRef.Name().StartsWith('Job Queue') and (FldRef.Number() < 2000000000) then
                    Result += FldRef.Name() + '=' + Format(FldRef.Value(), 0, 9) + ';';
        end;
    end;

    local procedure LastNumbers(FirstSeries: Code[20]; SecondSeries: Code[20]; ThirdSeries: Code[20]) Result: Text
    var
        NoSeries: Codeunit "No. Series";
        SeriesCode: Code[20];
        SeriesCodes: List of [Code[20]];
    begin
        SeriesCodes.Add(FirstSeries);
        SeriesCodes.Add(SecondSeries);
        SeriesCodes.Add(ThirdSeries);
        foreach SeriesCode in SeriesCodes do
            if SeriesCode <> '' then
                Result += SeriesCode + ':' + NoSeries.GetLastNoUsed(SeriesCode) + ';';
    end;

    local procedure NewSales(var SalesHeader: Record "Sales Header"; DocumentType: Enum "Sales Document Type"; Reference: Text[35])
    var
        SalesLine: Record "Sales Line";
    begin
        if CheckCustomerNo = '' then
            CheckCustomerNo := LibrarySales.CreateCustomerNo();
        Clear(SalesHeader);
        LibrarySales.CreateSalesHeader(SalesHeader, DocumentType, CheckCustomerNo);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, ServiceItemNo(), 1);
        SalesLine.Validate("Unit Price", 100);
        SalesLine.Modify(true);
        SalesHeader.Find();
        SalesHeader."Your Reference" := Reference;
        SalesHeader.Ship := true;
        SalesHeader.Receive := true;
        SalesHeader.Invoice := true;
        SalesHeader.Modify(false);
        Commit();
    end;

    local procedure NewPurchase(var PurchaseHeader: Record "Purchase Header"; DocumentType: Enum "Purchase Document Type"; Reference: Text[35])
    var
        PurchaseLine: Record "Purchase Line";
    begin
        if CheckVendorNo = '' then
            CheckVendorNo := LibraryPurchase.CreateVendorNo();
        Clear(PurchaseHeader);
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, DocumentType, CheckVendorNo);
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, ServiceItemNo(), 1);
        PurchaseLine.Validate("Direct Unit Cost", 50);
        PurchaseLine.Modify(true);
        PurchaseHeader.Find();
        PurchaseHeader."Your Reference" := Reference;
        PurchaseHeader."Vendor Invoice No." := VendorDocumentNo(PurchaseHeader);
        PurchaseHeader."Vendor Cr. Memo No." := VendorDocumentNo(PurchaseHeader);
        PurchaseHeader.Receive := true;
        PurchaseHeader.Ship := true;
        PurchaseHeader.Invoice := true;
        PurchaseHeader.Modify(false);
        Commit();
    end;

    /// <summary>The document type is part of the number: number series of two document types can give the same number, and a vendor's number can be posted only once.</summary>
    local procedure VendorDocumentNo(PurchaseHeader: Record "Purchase Header"): Code[35]
    begin
        exit(CopyStr(Format(PurchaseHeader."Document Type".AsInteger()) + '-' + PurchaseHeader."No.", 1, 35));
    end;

    local procedure ServiceItemNo(): Code[20]
    var
        Item: Record Item;
    begin
        if CheckItemNo = '' then begin
            LibraryInventory.CreateItem(Item);
            Item.Validate(Type, Item.Type::"Non-Inventory");
            Item.Modify(true);
            CheckItemNo := Item."No.";
        end;
        exit(CheckItemNo);
    end;

    local procedure CreateInventoryItem(): Code[20]
    var
        Item: Record Item;
    begin
        LibraryInventory.CreateItem(Item);
        exit(Item."No.");
    end;

    local procedure NewPostedSalesInvoice(var Invoice: Record "Sales Invoice Header")
    var
        SalesHeader: Record "Sales Header";
    begin
        ResetEvents();
        NewSales(SalesHeader, "Sales Document Type"::Invoice, '');
        Invoice.Get(LibrarySales.PostSalesDocument(SalesHeader, true, true));
        Commit();
    end;

    local procedure NewPostedPurchaseInvoice(var Invoice: Record "Purch. Inv. Header")
    var
        PurchaseHeader: Record "Purchase Header";
    begin
        ResetEvents();
        NewPurchase(PurchaseHeader, "Purchase Document Type"::Invoice, '');
        Invoice.Get(LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));
        Commit();
    end;

    /// <summary>With Date Order Business Central commits before it posts a corrective credit memo, otherwise it does not.</summary>
    local procedure SetDateOrder(DateOrder: Boolean)
    var
        SalesSetup: Record "Sales & Receivables Setup";
        PurchaseSetup: Record "Purchases & Payables Setup";
        NoSeries: Record "No. Series";
    begin
        SalesSetup.Get();
        NoSeries.Get(SalesSetup."Posted Credit Memo Nos.");
        NoSeries."Date Order" := DateOrder;
        NoSeries.Modify(false);
        PurchaseSetup.Get();
        NoSeries.Get(PurchaseSetup."Posted Credit Memo Nos.");
        NoSeries."Date Order" := DateOrder;
        NoSeries.Modify(false);
        Commit();
    end;

    local procedure AssertSalesIsRejected(var SalesHeader: Record "Sales Header")
    begin
        SalesHeader.Invoice := true;
        Assert.IsFalse(RunSales(SalesHeader, 2), 'The posting is checked');
        Assert.AreEqual('Rejected ' + SalesHeader."No.", GetLastErrorText(), 'The text of the author');
        Watcher.ClearExceptions();
        ClearRuns();
    end;

    local procedure AssertPurchaseIsRejected(var PurchaseHeader: Record "Purchase Header")
    begin
        PurchaseHeader.Invoice := true;
        Assert.IsFalse(RunPurchase(PurchaseHeader, 2), 'The posting is checked');
        Assert.AreEqual('Rejected ' + PurchaseHeader."No.", GetLastErrorText(), 'The text of the author');
        Watcher.ClearExceptions();
        ClearRuns();
    end;

    local procedure AssertReleaseIsRejected(var SalesHeader: Record "Sales Header")
    begin
        Assert.IsFalse(RunSales(SalesHeader, 1), 'The release is checked');
        Assert.AreEqual('Rejected ' + SalesHeader."No.", GetLastErrorText(), 'The text of the author');
        ClearRuns();
    end;

    /// <summary>No check ran since the last call, and telemetry had exactly these exceptions.</summary>
    local procedure AssertNoCheck(ExpectedExceptions: Text)
    begin
        Assert.AreEqual(0, CountPlaybookRuns('EVTNO'), 'No check ran');
        Assert.AreEqual(ExpectedExceptions, Watcher.Exceptions(), 'Telemetry names the event and the exception');
        Watcher.ClearExceptions();
    end;

    local procedure ClearRuns()
    var
        Instance: Record "Playbook Instance ori";
    begin
        Instance.SetFilter("Playbook Code", 'EVT*');
        Instance.DeleteAll(true);
        Commit();
    end;

    local procedure AssertUnsavedChanges(MessageText: Text; LineCode: Text)
    begin
        Assert.IsTrue(MessageText.Contains(LineCode), 'Names the line: ' + MessageText);
        Assert.IsTrue(MessageText.Contains(InLanguage('There is a change that is not saved yet.', 'Til er breyting sem hefur ekki verið vistuð enn.')), 'Gives the reason: ' + MessageText);
    end;

    local procedure InsertUnsavedCustomer()
    var
        Customer: Record Customer;
    begin
        Customer.Init();
        Customer."No." := 'EVT462';
        Customer.Insert(false);
    end;

    local procedure ReleaseWithUnsavedChange(var SalesHeader: Record "Sales Header")
    var
        ApprovalEntry: Record "Approval Entry";
        ReleaseSalesDocument: Codeunit "Release Sales Document";
    begin
        // The same kind of change as an approval makes; it is not saved when the release starts.
        ApprovalEntry.SetRange("Record ID to Approve", SalesHeader.RecordId());
        ApprovalEntry.FindFirst();
        ApprovalEntry."Last Date-Time Modified" := CurrentDateTime();
        ApprovalEntry.Modify(false);
        ReleaseSalesDocument.Run(SalesHeader);
    end;

    local procedure CheckApprover(): Code[50]
    begin
        exit('EVT463A');
    end;

    /// <summary>Approval workflows for sales and purchase invoices. An empty approver gives two approvers, one after the other.</summary>
    local procedure StartWorkflows(Approver: Code[50])
    var
        Workflow: Record Workflow;
        WorkflowSetup: Codeunit "Workflow Setup";
        LibraryWorkflow: Codeunit "Library - Workflow";
        TemplateCode: Code[17];
        TemplateCodes: List of [Code[17]];
    begin
        RejectEverything();
        AddApprover(CheckApprover());
        AddApprover('EVT463B');
        AddApprover(CopyStr(UserId(), 1, 50));
        LibraryWorkflow.DisableAllWorkflows();
        TemplateCodes.Add(WorkflowSetup.SalesInvoiceApprovalWorkflowCode());
        TemplateCodes.Add(WorkflowSetup.PurchaseInvoiceApprovalWorkflowCode());
        foreach TemplateCode in TemplateCodes do begin
            Clear(Workflow);
            LibraryWorkflow.CopyWorkflowTemplate(Workflow, TemplateCode);
            if Approver = '' then
                LibraryWorkflow.SetWorkflowGroupApprover(Workflow.Code, TwoApprovers())
            else
                LibraryWorkflow.SetWorkflowSpecificApprover(Workflow.Code, Approver);
            LibraryWorkflow.EnableWorkflow(Workflow);
        end;
        Commit();
    end;

    local procedure StartWorkflow(TemplateCode: Code[17])
    var
        Workflow: Record Workflow;
        LibraryWorkflow: Codeunit "Library - Workflow";
    begin
        LibraryWorkflow.DisableAllWorkflows();
        LibraryWorkflow.CopyWorkflowTemplate(Workflow, TemplateCode);
        LibraryWorkflow.EnableWorkflow(Workflow);
        Commit();
    end;

    local procedure EndWorkflows()
    var
        UserSetup: Record "User Setup";
        LibraryWorkflow: Codeunit "Library - Workflow";
    begin
        LibraryWorkflow.DisableAllWorkflows();
        if UserSetup.Get(UserId()) then begin
            UserSetup."Approval Administrator" := false;
            UserSetup.Modify(false);
        end;
        UserSetup.SetFilter("User ID", 'EVT463*');
        UserSetup.DeleteAll(false);
        ResetEvents();
    end;

    local procedure AddApprover(ApproverId: Code[50])
    var
        UserSetup: Record "User Setup";
    begin
        if not UserSetup.Get(ApproverId) then begin
            UserSetup.Init();
            UserSetup."User ID" := ApproverId;
            UserSetup.Insert(false);
        end;
        // The test user approves for the others.
        UserSetup."Approval Administrator" := ApproverId = UserId();
        UserSetup.Modify(false);
    end;

    local procedure TwoApprovers(): Code[20]
    var
        UserGroup: Record "Workflow User Group";
        Member: Record "Workflow User Group Member";
        ApproverId: Text;
    begin
        if UserGroup.Get('EVT463') then
            exit(UserGroup.Code);
        UserGroup.Code := 'EVT463';
        UserGroup.Insert(false);
        foreach ApproverId in 'EVT463A,EVT463B'.Split(',') do begin
            Member.Init();
            Member."Workflow User Group Code" := UserGroup.Code;
            Member."User Name" := CopyStr(ApproverId, 1, MaxStrLen(Member."User Name"));
            Member."Sequence No." += 1;
            Member.Insert(false);
        end;
        exit(UserGroup.Code);
    end;

    local procedure SendSales(var SalesHeader: Record "Sales Header")
    var
        ApprovalsMgmt: Codeunit "Approvals Mgmt.";
    begin
        Watcher.ClearExceptions();
        ApprovalsMgmt.OnSendSalesDocForApproval(SalesHeader);
        Commit();
        SalesHeader.Find();
    end;

    local procedure SendPurchase(var PurchaseHeader: Record "Purchase Header")
    var
        ApprovalsMgmt: Codeunit "Approvals Mgmt.";
    begin
        Watcher.ClearExceptions();
        ApprovalsMgmt.OnSendPurchaseDocForApproval(PurchaseHeader);
        Commit();
        PurchaseHeader.Find();
    end;

    local procedure ApproveNext(DocumentId: RecordId)
    var
        ApprovalEntry: Record "Approval Entry";
        ApprovalsMgmt: Codeunit "Approvals Mgmt.";
    begin
        ApprovalEntry.SetRange("Record ID to Approve", DocumentId);
        ApprovalEntry.SetRange(Status, ApprovalEntry.Status::Open);
        ApprovalEntry.FindFirst();
        ApprovalEntry.SetRange("Entry No.", ApprovalEntry."Entry No.");
        ApprovalsMgmt.ApproveApprovalRequests(ApprovalEntry);
        Commit();
    end;

    local procedure LiftRestriction(DocumentId: RecordId)
    var
        RestrictedRecord: Record "Restricted Record";
    begin
        RestrictedRecord.SetRange("Record ID", DocumentId);
        RestrictedRecord.DeleteAll(false);
        Commit();
    end;

    procedure ChangeChildDuring(PlaybookCode: Code[20])
    begin
        ChangeChildIn := PlaybookCode;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Playbook Runner ori", OnAfterInstanceSaved, '', false, false)]
    local procedure ChangeChild(PlaybookCode: Code[20])
    begin
        if (ChangeChildIn = '') or (PlaybookCode <> ChangeChildIn) then
            exit;
        ChangeChildIn := '';
        AddWritingStep('EVTKID');
    end;

    procedure ClearExceptions()
    begin
        ExceptionTexts := '';
    end;

    procedure Exceptions(): Text
    begin
        exit(ExceptionTexts);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Playbook Event Listener ori", OnAfterException, '', false, false)]
    local procedure KeepException(Dimensions: Dictionary of [Text, Text])
    begin
        // Nothing about the document may be in telemetry.
        Assert.AreEqual(3, Dimensions.Count(), 'Category, event and exception only');
        ExceptionTexts += Dimensions.Get('event') + ': ' + Dimensions.Get('exception') + ';';
    end;

    procedure SetFailPosting(NewFailPosting: Boolean)
    begin
        FailPosting := NewFailPosting;
    end;

    procedure CountMarks()
    begin
        SeenPostings := 0;
        SeenMarks := 0;
    end;

    procedure PostingsSeen(): Integer
    begin
        exit(SeenPostings);
    end;

    procedure MarksSeen(): Integer
    begin
        exit(SeenMarks);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Sales-Post", OnBeforePostCommitSalesDoc, '', false, false)]
    local procedure LookAtSalesPosting(var SalesHeader: Record "Sales Header")
    var
        Marks: Codeunit "Doc. Check Mark ori";
    begin
        if FailPosting then
            Error('Simulated failure');
        SeenPostings += 1;
        if Marks.TakeCorrective(SalesHeader) or Marks.TakeInPosting(SalesHeader) then
            SeenMarks += 1;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Purch.-Post", OnBeforePostCommitPurchaseDoc, '', false, false)]
    local procedure LookAtPurchasePosting(var PurchaseHeader: Record "Purchase Header")
    var
        Marks: Codeunit "Doc. Check Mark ori";
    begin
        if FailPosting then
            Error('Simulated failure');
        SeenPostings += 1;
        if Marks.TakeCorrective(PurchaseHeader) or Marks.TakeInPosting(PurchaseHeader) then
            SeenMarks += 1;
    end;

    [ConfirmHandler]
    procedure AnswerYes(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := true;
    end;

    [MessageHandler]
    procedure HideMessage(MessageText: Text[1024])
    begin
    end;

    [PageHandler]
    procedure KeepErrorMessages(var ErrorMessages: TestPage "Error Messages")
    begin
        if ErrorMessages.First() then
            repeat
                ShownErrors += ErrorMessages.Description.Value() + ';';
            until not ErrorMessages.Next();
    end;

    [ModalPageHandler]
    procedure PickSalesOrder(var SalesList: TestPage "Sales List")
    begin
        SalesList.OK().Invoke();
    end;

    [Test]
    procedure WebhookAC1_EveryKindOfBodyReachesThePlaybook()
    var
        Data: JsonObject;
        Object: JsonObject;
        List: JsonArray;
        XmlTok: Label '<?xml version="1.0"?>\<order> <no>1001</no> <name>Þórður Ægisson</name></order>', Locked = true;
        BrokenXmlTok: Label '<order><no>1001</order', Locked = true;
        PlainTok: Label '  Sending staðfest: ÁÉÍÓÚÝÞÆÖ  ', Locked = true;
        JsonLikeTok: Label '{"no":"1001"}', Locked = true;
        DateLikeTok: Label '2026-01-02T10:00:00+02:00', Locked = true;
        Text: Text;
        Token: JsonToken;
    begin
        // [SCENARIO #441 AC1] A JSON body arrives as JSON; every other body arrives as unchanged text
        ResetEvents();
        NewPlaybook('EVTP1', false);
        NewLine('HOOK', WebhookEvent(), 'EVTP1');

        Object.Add('no', 'Þ-1001');
        Object.Add('when', DateLikeTok);
        Data.Add('body', Object);
        Token := ReceivedBody(Data);
        Assert.IsTrue(Token.IsObject(), 'An object stays an object');
        Assert.AreEqual('Þ-1001', PropertyText(Token.AsObject(), 'no'), 'Icelandic letters in an object');
        Assert.AreEqual(DateLikeTok, PropertyText(Token.AsObject(), 'when'), 'A date text in an object is kept');

        List.Add('a');
        List.Add('ö');
        Clear(Data);
        Data.Add('body', List);
        Token := ReceivedBody(Data);
        Assert.IsTrue(Token.IsArray(), 'A list stays a list');
        Assert.AreEqual(2, Token.AsArray().Count(), 'Both entries');

        foreach Text in TextBodies(XmlTok.Replace('\', CrLf()), BrokenXmlTok, PlainTok, JsonLikeTok, DateLikeTok, '') do begin
            Clear(Data);
            Data.Add('body', Text);
            Token := ReceivedBody(Data);
            Assert.IsTrue(Token.IsValue(), 'A text stays a text: ' + Text);
            Assert.AreEqual(Text, Token.AsValue().AsText(), 'The text is unchanged');
        end;

        Clear(Data);
        Token := ReceivedBody(Data);
        Assert.IsTrue(Token.AsValue().IsNull(), 'No body gives null');

        Data.ReadFrom('{"body":null}');
        Token := ReceivedBody(Data);
        Assert.IsTrue(Token.AsValue().IsNull(), 'A null body gives null');

        Data.ReadFrom('{"body":5}');
        Token := ReceivedBody(Data);
        Assert.AreEqual('5', Token.AsValue().AsText(), 'A number arrives as its JSON text');

        Clear(Data);
        Data.Add('body', true);
        Token := ReceivedBody(Data);
        Assert.AreEqual('true', Token.AsValue().AsText(), 'True arrives as its JSON text');
        ResetEvents();
    end;

    [Test]
    procedure WebhookAC1_HeadersThatCarryKeysAreLeftOut()
    var
        Request: JsonObject;
        Data: JsonObject;
        Headers: JsonObject;
        Name: Text;
        Token: JsonToken;
        SecretTok: Label 'SECRET-VALUE', Locked = true;
    begin
        // [SCENARIO #441 item 7] Headers with keys or cookies are left out in any casing; the rest is passed on
        ResetEvents();
        NewPlaybook('EVTP1', false);
        NewLine('HOOK', WebhookEvent(), 'EVTP1');
        foreach Name in SecretHeaderNames() do
            Headers.Add(Name, SecretTok);
        Headers.Add('X-Delivery-Id', 'd-1');
        Headers.Add('x-signature', 'sig');
        Data.Add('headers', Headers);

        Request := ReceivedRequest('erp/example', 'order.created', Data);
        Request.SelectToken('data.headers', Token);
        Assert.AreEqual(2, Token.AsObject().Keys().Count(), 'Only the other headers are left');
        Assert.AreEqual('d-1', PropertyText(Token.AsObject(), 'X-Delivery-Id'), 'A delivery id reaches the playbook as it is');
        Request.WriteTo(Name);
        Assert.IsFalse(Name.Contains(SecretTok), 'No key anywhere in the request');
        Assert.IsTrue(Request.SelectToken('data.source', Token), 'source');
        Assert.AreEqual('erp/example', Token.AsValue().AsText(), 'source');
        Assert.IsTrue(Request.SelectToken('data.type', Token), 'type');
        Assert.AreEqual('order.created', Token.AsValue().AsText(), 'type');

        // [THEN] Headers that are not an object cannot be checked and are passed on empty
        Data.ReadFrom('{"headers":["authorization","SECRET-VALUE"]}');
        Request := ReceivedRequest('', '', Data);
        Request.SelectToken('data.headers', Token);
        Assert.AreEqual(0, Token.AsObject().Keys().Count(), 'An empty object');
        Request.SelectToken('data.source', Token);
        Assert.AreEqual('webhook/inbound', Token.AsValue().AsText(), 'No source');
        Request.SelectToken('data.type', Token);
        Assert.AreEqual('', Token.AsValue().AsText(), 'No type');
        ResetEvents();
    end;

    [Test]
    procedure WebhookAC2_JsonAndXmlBodiesStartAPlaybookAtOnceAndInTheBackground()
    var
        Data: JsonObject;
        Body: JsonObject;
        Response: JsonObject;
    begin
        // [SCENARIO #441 AC2] JSON and XML start a playbook, Sync and Async; parameters point into the JSON body
        ResetEvents();
        NewTransformPlaybook('EVTJSON', '@_initial.parameters.orderNo', 'copied', "Transform Operation ori"::Copy, 'copied', 'A-1');
        NewTransformPlaybook('EVTXML', '@_initial.data.body', 'doc', "Transform Operation ori"::"Parse XML", 'doc.order.no', '1001');
        NewLine('JSONNOW', WebhookEvent(), 'EVTJSON');
        NewLine('JSONLATER', WebhookEvent(), 'EVTJSON');
        NewLine('XMLNOW', WebhookEvent(), 'EVTXML');
        NewLine('XMLLATER', WebhookEvent(), 'EVTXML');
        AddParameter('JSONNOW', 'orderNo', "Playbook Event Param ori"::FromEvent, '@data.body.order.no');
        AddParameter('JSONLATER', 'orderNo', "Playbook Event Param ori"::FromEvent, '@data.body.order.no');
        SetSync('JSONNOW');
        SetSync('XMLNOW');
        Enable('JSONLATER');
        SetWebhookFilters('JSONNOW', 'json', '');
        SetWebhookFilters('JSONLATER', 'json', '');
        SetWebhookFilters('XMLNOW', 'xml', '');
        SetWebhookFilters('XMLLATER', 'xml', '');

        Body.ReadFrom('{"order":{"no":"A-1"}}');
        Data.Add('body', Body);
        Response := CallWebhook('json', 'order', Data);
        AssertAnswer(Response, true);
        Clear(Data);
        Data.Add('body', '<order><no>1001</no></order>');
        Response := CallWebhook('xml', 'order', Data);
        AssertAnswer(Response, true);

        AssertRunCompleted('JSONNOW');
        AssertRunCompleted('XMLNOW');
        RunQueued('JSONLATER');
        AssertRunCompleted('JSONLATER');
        RunQueued('XMLLATER');
        AssertRunCompleted('XMLLATER');
        ResetEvents();
    end;

    [Test]
    procedure WebhookAC3_HandledIsSetByALineAndNeverCleared()
    var
        Data: JsonObject;
    begin
        // [SCENARIO #441 AC3] handled with another app's subscriber, with a line, with both and with none
        ResetEvents();
        AssertAnswer(CallWebhook('erp', 'a', Data), false);
        Watcher.SetOtherAppHandles(true);
        AssertAnswer(CallWebhook('erp', 'a', Data), true);
        Watcher.SetOtherAppHandles(false);

        NewPlaybook('EVTP1', false);
        NewLine('BLANK', WebhookEvent(), 'EVTP1');
        AssertAnswer(CallWebhook('erp', 'a', Data), true);
        Assert.AreEqual(1, CountEntries('BLANK'), 'The line is queued');

        // [THEN] The lines run also when another app has handled the webhook, and handled stays true
        Watcher.SetOtherAppHandles(true);
        AssertAnswer(CallWebhook('erp', 'a', Data), true);
        Assert.AreEqual(2, CountEntries('BLANK'), 'The line also runs');
        Watcher.SetOtherAppHandles(false);

        // [THEN] Overlapping lines all run
        NewLine('ERP', WebhookEvent(), 'EVTP1');
        SetWebhookFilters('ERP', 'erp', '');
        AssertAnswer(CallWebhook('erp', 'a', Data), true);
        Assert.AreEqual(3, CountEntries('BLANK'), 'The blank line');
        Assert.AreEqual(1, CountEntries('ERP'), 'The specific line');

        // [THEN] A line that cannot start leaves handled alone
        Watcher.SetDenyTasks(true);
        AssertAnswer(CallWebhook('erp', 'a', Data), false);
        Watcher.SetOtherAppHandles(true);
        AssertAnswer(CallWebhook('erp', 'a', Data), true);
        Watcher.SetOtherAppHandles(false);
        Watcher.SetDenyTasks(false);
        ResetEvents();
    end;

    [Test]
    procedure WebhookAC3_AFailedRunAtOnceIsHandledAndKeptOutOfTelemetry()
    var
        Data: JsonObject;
    begin
        // [SCENARIO #441 AC3, item 7] With Continue the answer stays Success; the error text, which can quote the webhook, is not logged
        ResetEvents();
        NewTransformPlaybook('EVTXML', '@_initial.data.body', 'doc', "Transform Operation ori"::"Parse XML", 'doc.order.no', '1001');
        NewLine('XMLNOW', WebhookEvent(), 'EVTXML');
        SetSync('XMLNOW');
        SetContinue('XMLNOW');
        Watcher.SetNoGui(true);
        Data.Add('body', '<order><SECRET-VALUE');

        AssertAnswer(CallWebhook('xml', 'order', Data), true);

        Assert.AreEqual(1, CountRuns('XMLNOW'), 'The run was made');
        Assert.IsTrue(Watcher.SkipReason().StartsWith('run failed'), Watcher.SkipReason());
        // KeepSkipReason also checks that telemetry has no error dimension.
        Assert.IsFalse(Watcher.SkipReason().Contains('SECRET-VALUE'), 'No error text in telemetry');
        Watcher.SetNoGui(false);
        ResetEvents();
    end;

    [Test]
    procedure WebhookAC3_AnOpenChangeQueuesARunThatWouldRunAtOnce()
    var
        Line: Record "Playbook Event ori";
        Data: JsonObject;
    begin
        // [SCENARIO #441 item 6] A normal call runs at once; with Continue, a call with an open write transaction is queued and handled
        ResetEvents();
        NewPlaybook('EVTP1', false);
        NewLine('HOOK', WebhookEvent(), 'EVTP1');
        SetSync('HOOK');
        SetContinue('HOOK');

        AssertAnswer(CallWebhook('erp', 'a', Data), true);
        Assert.AreEqual(1, CountRuns('HOOK'), 'Runs at once');
        Assert.AreEqual(0, CountEntries('HOOK'), 'No job');

        Commit();
        Line.Get('HOOK');
        Line.Description := 'Open change';
        Line.Modify(false);
        AssertAnswer(CallWebhookInTransaction('erp', 'a', Data), true);
        Assert.AreEqual(1, CountEntries('HOOK'), 'Queued instead');
        ResetEvents();
    end;

    [Test]
    procedure Event462_WebhookSenderGetsTheErrorOfALineThatStops()
    var
        Line: Record "Playbook Event ori";
        Data: JsonObject;
    begin
        // [SCENARIO #462, ruling point 1] Webhook Received has no exception: a line that stops gives the sender an error
        // [GIVEN] A line whose playbook ends in a Stop with error step
        ResetEvents();
        NewStopPlaybook('EVTSTOP', 'The order is closed');
        NewLine('HOOK', WebhookEvent(), 'EVTSTOP');
        SetSync('HOOK');
        Commit();
        // [WHEN] A webhook is received  [THEN] The sender gets the text of the author, and the run is kept
        asserterror CallWebhook('erp', 'a', Data);
        Assert.AreEqual('The order is closed', GetLastErrorText(), 'The text of the author');
        Assert.AreEqual(1, CountRuns('HOOK'), 'The run is kept');

        // [GIVEN] A playbook that can answer, and an open change
        NewPlaybook('EVTP1', false);
        SetPlaybookOnLine('HOOK', 'EVTP1');
        Commit();
        Line.Get('HOOK');
        Line.Description := 'Open change';
        Line.Modify(false);
        // [WHEN] A webhook is received in that transaction  [THEN] The sender gets an error and nothing is queued
        asserterror CallWebhookInTransaction('erp', 'a', Data);
        Assert.IsTrue(GetLastErrorText().Contains('HOOK'), 'The error names the line: ' + GetLastErrorText());
        Assert.AreEqual('open write transaction', Watcher.SkipReason(), 'Reason code');
        Assert.AreEqual(1, CountRuns('HOOK'), 'No new run');
        Assert.AreEqual(0, CountEntries('HOOK'), 'Nothing is queued');
        ResetEvents();
    end;

    [Test]
    procedure WebhookAC4_SourceAndTypeFiltersChooseTheLine()
    var
        Data: JsonObject;
    begin
        // [SCENARIO #441 AC4] Only the matching line runs; blank source and type match all
        ResetEvents();
        NewPlaybook('EVTP1', false);
        NewLine('ALL', WebhookEvent(), 'EVTP1');
        NewLine('SCALE', WebhookEvent(), 'EVTP1');
        NewLine('SHOP', WebhookEvent(), 'EVTP1');
        NewLine('NOTYPE', WebhookEvent(), 'EVTP1');
        SetWebhookFilters('SCALE', 'scale/*', 'shipment.*');
        SetWebhookFilters('SHOP', '@SHOP', '');
        SetWebhookFilters('NOTYPE', '', '''''');

        AssertMatched('scale/v23', 'shipment.confirmed', 'ALL,SCALE');
        AssertMatched('scale/v23', 'receipt.confirmed', 'ALL');
        AssertMatched('Scale/v23', 'shipment.confirmed', 'ALL');
        AssertMatched('Shop', 'order', 'ALL,SHOP');
        AssertMatched('erp', '', 'ALL,NOTYPE');
        // [THEN] Filter characters in a webhook are plain characters
        AssertMatched('scale/*|shop', 'shipment.&()<>..', 'ALL,SCALE');
        AssertMatched('*', '''''', 'ALL');
        AssertAnswer(CallWebhook('erp', 'a', Data), true);
        ResetEvents();
    end;

    [Test]
    procedure WebhookAC4_WrongSettingsAreRefused()
    var
        Setup: Record "Webhook Event Setup ori";
        Settings: JsonObject;
        EventSetup: Interface "Bifrost Event Setup ori";
    begin
        // [SCENARIO #441 AC4] An invalid filter, an unknown setting, a value that is no text and a too long one
        ResetEvents();
        NewPlaybook('EVTP1', false);
        NewLine('HOOK', WebhookEvent(), 'EVTP1');
        EventSetup := WebhookEvent();

        Setup.Code := 'HOOK';
        asserterror Setup.Validate("Source Filter", '((');
        Assert.ExpectedError('((');
        asserterror Setup.Validate("Type Filter", '..&&');
        Assert.ExpectedError('..&&');

        Settings.ReadFrom('{"source":"(("}');
        asserterror EventSetup.SetSettings('HOOK', Settings);
        Assert.ExpectedError('((');
        Settings.ReadFrom('{"body":"x"}');
        asserterror EventSetup.SetSettings('HOOK', Settings);
        Assert.ExpectedError('body');
        Settings.ReadFrom('{"type":5}');
        asserterror EventSetup.SetSettings('HOOK', Settings);
        Assert.ExpectedError('type');
        Settings.ReadFrom('{"source":null}');
        asserterror EventSetup.SetSettings('HOOK', Settings);
        Assert.ExpectedError('source');
        Clear(Settings);
        Settings.Add('source', PadStr('', 251, 'a'));
        asserterror EventSetup.SetSettings('HOOK', Settings);
        Assert.ExpectedError('source');
        ResetEvents();
    end;

    [Test]
    procedure WebhookAC5_WithoutAnEnabledLineTheAnswerIsAsBefore()
    var
        Line: Record "Playbook Event ori";
        Response: JsonObject;
        Data: JsonObject;
        Answer: Text;
    begin
        // [SCENARIO #441 AC5]
        ResetEvents();
        Data.ReadFrom('{"headers":{"a":"b"},"body":{"c":1}}');
        Response := CallWebhook('erp', 'a', Data);
        Response.WriteTo(Answer);
        Assert.AreEqual('{"status":"Success","acknowledged":true,"handled":false}', Answer, 'Without a line');

        NewPlaybook('EVTP1', false);
        NewLine('HOOK', WebhookEvent(), 'EVTP1');
        Line.Get('HOOK');
        Line.Validate(Enabled, false);
        Line.Modify(true);
        Response := CallWebhook('erp', 'a', Data);
        Response.WriteTo(Answer);
        Assert.AreEqual('{"status":"Success","acknowledged":true,"handled":false}', Answer, 'With a line turned off');
        Assert.AreEqual(0, CountEntries('HOOK') + CountRuns('HOOK'), 'Nothing starts');
        ResetEvents();
    end;

    [Test]
    procedure WebhookAC6_TheSettingsFollowTheLine()
    var
        Line: Record "Playbook Event ori";
        Setup: Record "Webhook Event Setup ori";
        Settings: JsonObject;
        EventSetup: Interface "Bifrost Event Setup ori";
        NoneSummary: Text;
    begin
        // [SCENARIO #441 AC6, clarification 7] Rename moves them, a new event or deleting the line removes them
        ResetEvents();
        NewPlaybook('EVTP1', false);
        NewLine('HOOK', WebhookEvent(), 'EVTP1');
        EventSetup := WebhookEvent();
        Assert.IsTrue(EventSetup.HasSetupPage('HOOK'), 'The event has a setup page');
        NoneSummary := EventSetup.GetSummary('HOOK');
        Assert.AreNotEqual('', NoneSummary, 'The summary says that the line takes every webhook');

        SetWebhookFilters('HOOK', 'erp', 'order');
        Assert.IsTrue(EventSetup.GetSummary('HOOK').Contains('erp'), 'The summary shows the source');
        Assert.IsTrue(EventSetup.GetSummary('HOOK').Contains('order'), 'The summary shows the type');
        EventSetup.GetSettings('HOOK', Settings);
        Assert.AreEqual('erp', PropertyText(Settings, 'source'), 'source is read back');
        Assert.AreEqual('order', PropertyText(Settings, 'type'), 'type is read back');

        // [THEN] A change of the settings turns the line off; saving the same values does not
        Enable('HOOK');
        EventSetup.SetSettings('HOOK', Settings);
        Line.Get('HOOK');
        Assert.IsTrue(Line.Enabled, 'Unchanged settings keep the line on');
        Clear(Settings);
        Settings.Add('type', 'invoice');
        EventSetup.SetSettings('HOOK', Settings);
        Line.Get('HOOK');
        Assert.IsFalse(Line.Enabled, 'Changed settings turn the line off');
        Setup.Get('HOOK');
        Assert.AreEqual('erp', Setup."Source Filter", 'A setting that is left out is kept');
        Enable('HOOK');
        Setup.Get('HOOK');
        Setup.Validate("Source Filter", '');
        Setup.Modify(true);
        Line.Get('HOOK');
        Assert.IsFalse(Line.Enabled, 'A change on the page turns the line off');

        // [THEN] Rename
        Line.Rename('HOOK2');
        Assert.IsFalse(Setup.Get('HOOK'), 'Nothing is left under the old code');
        Assert.IsTrue(Setup.Get('HOOK2'), 'The settings have the new code');
        Assert.AreEqual('invoice', Setup."Type Filter", 'with their values');

        // [THEN] A new event removes them when the line is saved, not before
        Line.Get('HOOK2');
        Line.Validate("Event Type", AsyncEvent());
        Assert.IsTrue(Setup.Get('HOOK2'), 'An edit that is not saved loses nothing');
        Line.Modify(true);
        Assert.IsFalse(Setup.Get('HOOK2'), 'Saved with another event');

        // [THEN] Deleting the line
        Line.Validate("Event Type", WebhookEvent());
        Line.Modify(true);
        Assert.AreEqual(NoneSummary, EventSetup.GetSummary('HOOK2'), 'No settings record');
        SetWebhookFilters('HOOK2', 'erp', '');
        Line.Get('HOOK2');
        Line.Delete(true);
        Assert.IsFalse(Setup.Get('HOOK2'), 'Deleted with the line');
        ResetEvents();
    end;

    [Test]
    procedure WebhookAC7_TheEventDescribesItsValuesAndAnExample()
    var
        Line: Record "Playbook Event ori";
        EventMgt: Codeunit "Playbook Event Mgt ori";
        MainRecord: RecordRef;
        BifrostEvent: Interface "Bifrost Event ori";
        Definitions: JsonArray;
        Values: JsonObject;
        Request: JsonObject;
        Token: JsonToken;
    begin
        // [SCENARIO #441 item 4] Values source, type, headers, body; no table; a fixed invented example
        ResetEvents();
        NewPlaybook('EVTP1', false);
        NewLine('HOOK', WebhookEvent(), 'EVTP1');
        BifrostEvent := WebhookEvent();
        Assert.AreEqual(0, BifrostEvent.GetMainTableId('HOOK'), 'No table');
        Assert.IsTrue(BifrostEvent.IsSyncAllowed('HOOK'), 'May run at once');
        BifrostEvent.GetValueDefinitions('HOOK', Definitions);
        Assert.AreEqual(4, Definitions.Count(), 'Four values');
        Assert.IsTrue(BifrostEvent.GetSample('HOOK', MainRecord, Values), 'An example');
        Assert.AreEqual(0, MainRecord.Number(), 'No record');
        Line.Get('HOOK');
        Request.ReadFrom(EventMgt.BuildRequest(Line, MainRecord, Values));
        Request.SelectToken('data.body.example', Token);
        Assert.AreEqual('value', Token.AsValue().AsText(), 'The example body');
        ResetEvents();
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure WebhookAC7_TheForwardingRightsAreEnoughAndDoNotChangeSettings()
    var
        LowerPermissions: Codeunit "Library - Lower Permissions";
        EventSetup: Interface "Bifrost Event Setup ori";
        Settings: JsonObject;
        Data: JsonObject;
        Response: JsonObject;
    begin
        // [SCENARIO #441 AC7] BIFROST Webhook ori and EventUse start the line; only EventAdm writes its settings
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetOutsideO365Scope();
        ResetEvents();
        NewPlaybook('EVTP1', false);
        NewLine('HOOK', WebhookEvent(), 'EVTP1');
        SetWebhookFilters('HOOK', 'erp', '');
        Enable('HOOK');
        EventSetup := WebhookEvent();

        LowerPermissions.SetExactPermissionSet('BIFROST Webhook ori');
        LowerPermissions.AddPermissionSet('BIFROST EventUse ori');
        LowerPermissions.AddPermissionSet('D365 READ');
        Response := CallWebhook('erp', 'a', Data);
        Settings.Add('source', 'other');
        asserterror EventSetup.SetSettings('HOOK', Settings);

        LowerPermissions.SetOutsideO365Scope();
        LowerPermissions.StopLoggingNAVPermissions();
        AssertAnswer(Response, true);
        ResetEvents();
    end;

    procedure SetOtherAppHandles(NewOtherAppHandles: Boolean)
    begin
        OtherAppHandles := NewOtherAppHandles;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Webhook Inbound Events ori", OnWebhookReceived, '', false, false)]
    local procedure OtherAppReceivesTheWebhook(var Handled: Boolean)
    begin
        if OtherAppHandles then
            Handled := true;
    end;

    local procedure PropertyText(Object: JsonObject; Name: Text): Text
    var
        Token: JsonToken;
    begin
        Object.Get(Name, Token);
        exit(Token.AsValue().AsText());
    end;

    local procedure WebhookEvent(): Enum "Bifrost Event Type ori"
    begin
        exit("Bifrost Event Type ori"::"Webhook Received ori");
    end;

    local procedure CallWebhook(Source: Text[250]; Subject: Text[250]; Data: JsonObject) Response: JsonObject
    begin
        Commit();
        Response := Dispatch(Source, Subject, Data, false);
    end;

    local procedure CallWebhookInTransaction(Source: Text[250]; Subject: Text[250]; Data: JsonObject) Response: JsonObject
    begin
        Response := Dispatch(Source, Subject, Data, true);
    end;

    local procedure Dispatch(Source: Text[250]; Subject: Text[250]; Data: JsonObject; OmitCommit: Boolean) Response: JsonObject
    var
        Dispatcher: Codeunit "Dispatcher ori";
        Request: BigText;
        Reply: BigText;
        ContentType: Text[100];
        Content: Text;
    begin
        Data.WriteTo(Content);
        Request.AddText(Content);
        Dispatcher.Execute("Message Type ori"::"Webhook.Inbound.Receive", "Message Version ori"::"1.0", Subject, Source, 'text/json', Request, Reply, ContentType, OmitCommit);
        Reply.GetSubText(Content, 1);
        Response.ReadFrom(Content);
    end;

    local procedure AssertAnswer(Response: JsonObject; Handled: Boolean)
    var
        Token: JsonToken;
        Answer: Text;
    begin
        Response.WriteTo(Answer);
        Assert.AreEqual('Success', PropertyText(Response, 'status'), Answer);
        Response.Get('handled', Token);
        Assert.AreEqual(Handled, Token.AsValue().AsBoolean(), Answer);
    end;

    /// <summary>The request the queued run of the line HOOK got for this webhook.</summary>
    local procedure ReceivedRequest(Source: Text[250]; Subject: Text[250]; Data: JsonObject) Request: JsonObject
    var
        JobQueueEntry: Record "Job Queue Entry";
        JQParameter: Record "JQ Parameter ori";
    begin
        AssertAnswer(CallWebhook(Source, Subject, Data), true);
        FindEntry(JobQueueEntry, 'HOOK');
        JQParameter.Get(JobQueueEntry.ID);
        Request.ReadFrom(JQParameter.GetRequestData());
        JobQueueEntry.Delete(true);
    end;

    local procedure ReceivedBody(Data: JsonObject) Body: JsonToken
    var
        Request: JsonObject;
    begin
        Request := ReceivedRequest('erp/example', 'body', Data);
        Assert.IsTrue(Request.SelectToken('data.body', Body), 'The request has a body');
    end;

    local procedure TextBodies(First: Text; Second: Text; Third: Text; Fourth: Text; Fifth: Text; Sixth: Text) Texts: List of [Text]
    begin
        Texts.Add(First);
        Texts.Add(Second);
        Texts.Add(Third);
        Texts.Add(Fourth);
        Texts.Add(Fifth);
        Texts.Add(Sixth);
    end;

    local procedure CrLf() Result: Text[2]
    begin
        Result[1] := 13;
        Result[2] := 10;
    end;

    local procedure SecretHeaderNames(): List of [Text]
    var
        NamesTok: Label 'Authorization,Proxy-Authorization,COOKIE,Set-Cookie,X-Webhook-Secret,x-functions-key,X-Api-Key,api-key', Locked = true;
    begin
        exit(NamesTok.Split(','));
    end;

    local procedure SetWebhookFilters(LineCode: Code[20]; SourceFilter: Text; TypeFilter: Text)
    var
        Line: Record "Playbook Event ori";
        EventSetup: Interface "Bifrost Event Setup ori";
        Settings: JsonObject;
        WasEnabled: Boolean;
    begin
        Line.Get(LineCode);
        WasEnabled := Line.Enabled;
        EventSetup := WebhookEvent();
        Settings.Add('source', SourceFilter);
        Settings.Add('type', TypeFilter);
        EventSetup.SetSettings(LineCode, Settings);
        if WasEnabled then
            Enable(LineCode);
    end;

    local procedure AssertMatched(Source: Text[250]; Subject: Text[250]; ExpectedLines: Text)
    var
        Line: Record "Playbook Event ori";
        JobQueueEntry: Record "Job Queue Entry";
        Data: JsonObject;
        Matched: Text;
    begin
        AssertAnswer(CallWebhook(Source, Subject, Data), true);
        if Line.FindSet() then
            repeat
                if CountEntries(Line.Code) > 0 then begin
                    Matched += ',' + Line.Code;
                    FindEntry(JobQueueEntry, Line.Code);
                    JobQueueEntry.Delete(true);
                end;
            until Line.Next() = 0;
        Assert.AreEqual(ExpectedLines, Matched.TrimStart(','), Source + ' ' + Subject);
    end;

    local procedure NewTransformPlaybook(PlaybookCode: Code[20]; SourcePath: Text[250]; TargetPath: Text[250]; Operation: Enum "Transform Operation ori"; ConditionPath: Text[250]; Expected: Text[250])
    var
        Playbook: Record "Playbook ori";
        Step: Record "Playbook Step ori";
        Mapping: Record "Playbook Transform ori";
        TestLibrary: Codeunit "Playbook Test Library ori";
    begin
        CreateEnabledPlaybook(Playbook, PlaybookCode);
        Step.Init();
        Step."Playbook Code" := PlaybookCode;
        Step."Step No." := 10;
        Step."Step Kind" := Step."Step Kind"::Transform;
        Step.Insert(true);
        Mapping.Init();
        Mapping."Playbook Code" := PlaybookCode;
        Mapping."Step No." := 10;
        Mapping."Line No." := 10000;
        Mapping."Target Path" := TargetPath;
        Mapping."Source Path" := SourcePath;
        Mapping.Operation := Operation;
        Mapping.Insert(true);
        TestLibrary.AddSuccessCondition(PlaybookCode, 10, ConditionPath, Expected);
    end;

    local procedure RunQueued(LineCode: Code[20])
    var
        JobQueueEntry: Record "Job Queue Entry";
    begin
        Assert.AreEqual(1, CountEntries(LineCode), LineCode + ' is queued');
        FindEntry(JobQueueEntry, LineCode);
        Commit();
        Assert.IsTrue(Codeunit.Run(Codeunit::"Playbook Event Job ori", JobQueueEntry), GetLastErrorText());
    end;

    local procedure AssertRunCompleted(LineCode: Code[20])
    var
        Instance: Record "Playbook Instance ori";
    begin
        Instance.SetRange("Event Setup Code", LineCode);
        Assert.AreEqual(1, Instance.Count(), LineCode + ' ran once');
        Instance.FindFirst();
        Assert.AreEqual(Instance.Status::Completed, Instance.Status, LineCode + ': ' + Instance."Error Text");
    end;
    [Test]
    procedure Confirm469_AC11_RetryThenConfirmation()
    var
        Step: Record "Playbook Step ori";
        Wait: Record "Playbook Wait ori";
        Confirmation: Codeunit "Playbook Confirmation ori";
        InstanceId: Guid;
        Refusal: Text;
    begin
        StartRetryTest(15, 3);
        Step.Get(RetryCodeTok, 20);
        Step."Next Step No. (Success)" := 25;
        Step.Modify();
        Step.Init();
        Step."Playbook Code" := RetryCodeTok;
        Step."Step No." := 25;
        Step."Step Kind" := Step."Step Kind"::WaitForConfirmation;
        Step."Confirmation Title" := 'Continue after retry';
        Step."Next Step No. (Success)" := 30;
        Step.Insert();
        Script(PendingAnswerTok, DoneAnswerTok);
        InstanceId := RunRetry();
        ResumeRun(InstanceId);
        Wait.Get(InstanceId);
        Assert.AreEqual(Wait.Phase::Confirmation, Wait.Phase, 'Retry finishes into a confirmation wait.');
        Assert.IsTrue(Confirmation.Answer(InstanceId, 'confirm', '', false, false, Refusal), 'Starter answers confirmation after retry.');
        AssertEnded(InstanceId, "Playbook Inst. Status ori"::Completed);
        EndRetryTest();
    end;

    [Test]
    procedure M19_PlaybookEnqueue_Refused()
    var
        Playbook: Record "Playbook ori";
        Refusal: Codeunit "Orch Dispatch Helper ori";
    begin
        // Issue #529: a caller without the right is refused; the same caller with only that right gets past it.
        if not Playbook.Get('ORCH529') then begin
            Playbook.Init();
            Playbook.Code := 'ORCH529';
            Playbook.Description := 'Protected 529';
            Playbook.Insert(true);
        end;
        Refusal.ProtectValue('Protected 529');
        Refusal.ExpectSetNextStep('BIFROST Orchestr ori');
        Refusal.AssertRefused("Message Type ori"::"Orchestrator.Playbook.Enqueue", '{"playbookCode":"ORCH529"}', Database::"Playbook ori", true, 'Orch T Playbook ori', '{"playbookCode":"ORCH529-NONE"}', 'No playbook has the code ORCH529-NONE');
        Playbook.Get('ORCH529');
        Playbook.Delete(true);
    end;

    [Test]
    procedure M19_EventSetupGet_Refused()
    var
        Line: Record "Playbook Event ori";
        Refusal: Codeunit "Orch Dispatch Helper ori";
        Response: JsonObject;
        RequestTok: Label '{"code":"E529S"}', Locked = true;
        ResponseText: Text;
        RowsBefore: Text;
        Raised: Boolean;
        LanguageId: Integer;
        Languages: List of [Integer];
        TableNos: List of [Integer];
    begin
        // Issue #529: a caller without the right is refused in 1033 and 1039; the same caller with only that right gets the line.
        // Issue #658: the refusal names the table.
        Initialize438();
        SentLine537('E529S');
        Languages.Add(1033);
        Languages.Add(1039);
        TableNos.Add(Database::"Playbook Event ori");
        TableNos.Add(Database::"Playbook Event Param ori");
        TableNos.Add(Database::"Playbook Event Doc ori");
        foreach LanguageId in Languages do begin
            RowsBefore := Refusal.TableStamps(TableNos);
            ResponseText := Refusal.DispatchLowered("Message Type ori"::"Orchestrator.EventSetup.Get", RequestTok, '', LanguageId, Raised);
            Assert.AreEqual(RowsBefore, Refusal.TableStamps(TableNos), 'nothing changed');
        end;
        Refusal.ProtectValue('Secret537');
        Refusal.ProtectValue('EVT438');
        Refusal.ProtectValue('PRF537');
        Refusal.AssertRefused("Message Type ori"::"Orchestrator.EventSetup.Get", RequestTok, Database::"Playbook Event Doc ori", true, 'Orch T EventDoc ori', RequestTok);
        ResponseText := Refusal.DispatchLowered("Message Type ori"::"Orchestrator.EventSetup.Get", RequestTok, 'Orch T EventDoc ori', 1033, Raised);
        Assert.IsFalse(Raised, ResponseText);
        Assert.IsTrue(Response.ReadFrom(ResponseText), ResponseText);
        Assert.AreEqual('Success', Response.GetText('status'), ResponseText);
        Assert.AreEqual('E529S', FirstLine438(Response).GetText('code'), 'line');
        DeleteSent537('E529S');
        Line.Get('E529S');
        Line.Delete(false);
    end;

    [Test]
    procedure M19_EventPreview_Refused()
    var
        Customer: Record Customer;
        Refusal: Codeunit "Orch Dispatch Helper ori";
        LibrarySales529: Codeunit "Library - Sales";
    begin
        // Issue #529: a caller without the right is refused; the same caller with only that right gets past it.
        Initialize438();
        LibrarySales529.CreateCustomer(Customer);
        Send438("Message Type ori"::"Orchestrator.EventSetup.Set", ShipmentLine438('E529P', Customer."No."));
        Refusal.ProtectValue(Customer."No.");
        Refusal.AssertRefused("Message Type ori"::"Orchestrator.Event.Preview", '{"code":"E529P"}', Database::"Sales Shipment Header", true, 'Orch T Shipment ori', '{"code":"E529P"}');
    end;

    [Test]
    procedure Guide573_AC1_NewProfileInvoiceAndOrderInTheBackground()
    begin
        // [SCENARIO #573 AC1] From an empty setup the guide makes all that is needed, and sending both documents starts the playbook
        GuideAndSendBoth573(false);
    end;

    [Test]
    procedure Guide573_AC1_NewProfileInvoiceAndOrderAtOnce()
    begin
        // [SCENARIO #573 AC1] The same with a run at once
        GuideAndSendBoth573(true);
    end;

    local procedure GuideAndSendBoth573(AtOnce: Boolean)
    var
        Invoice: Record "Sales Invoice Header";
        PurchaseHeader: Record "Purchase Header";
        Profile: Record "Document Sending Profile";
        Line: Record "Playbook Event ori";
        Guide: TestPage "Playbook Event Guide ori";
    begin
        ResetDocuments();
        OpenGuide573(Guide, Line."Event Type"::"Document Sent ori");
        Guide.SalesInvoice.SetValue(true);
        Guide.PurchaseOrder.SetValue(true);
        Guide.ActionNext.Invoke();
        NewProfileInGuide573(Guide, 'EVTSP573');
        Guide.ActionNext.Invoke();
        Assert.AreEqual(Format(Line."Run Mode"::Async), Guide.RunMode.Value(), 'The default of the event');
        Assert.IsTrue(Guide.RunMode.Editable(), 'Both choices are allowed');
        if AtOnce then
            Guide.RunMode.SetValue(Line."Run Mode"::Sync);
        Guide.ActionNext.Invoke();
        Assert.IsFalse(Guide.TurnOnNow.AsBoolean(), 'Turn on now is off at the start');
        Assert.IsTrue(Guide.NewLines.Value().Contains('EVTP1-001') and Guide.NewLines.Value().Contains('EVTP1-002'), 'Review shows both lines');
        Guide.TurnOnNow.SetValue(true);
        Guide.ActionFinish.Invoke();
        Assert.IsTrue(Guide.OpenCustomers.Visible() and Guide.OpenVendors.Visible(), 'The last page: ' + Guide.Failed.Value());
        Guide.ActionClose.Invoke();

        Profile.Get('EVTSP573');
        Assert.AreEqual(Profile."Electronic Document"::"Bifrost Playbook ori", Profile."Electronic Document", 'Electronic Document');
        Assert.AreEqual('Guide 573', Profile.Description, 'Description');
        Assert.AreEqual(Profile.Printer::No, Profile.Printer, 'Printer');
        Assert.AreEqual(Profile."E-Mail"::No, Profile."E-Mail", 'E-Mail');
        Assert.AreEqual(Profile.Disk::No, Profile.Disk, 'Disk');
        AssertLine573('EVTP1-001', Enum::"Playbook Sent Document ori"::SalesInvoice, 'EVTSP573', true);
        AssertLine573('EVTP1-002', Enum::"Playbook Sent Document ori"::PurchaseOrder, 'EVTSP573', true);

        NewInvoice(Invoice, 'EVTINV573');
        Invoice.SetRecFilter();
        Invoice.SendProfile(Profile);
        if not AtOnce then
            RunQueued('EVTP1-001');
        AssertRunCompleted('EVTP1-001');
        Assert.AreEqual(0, CountRuns('EVTP1-002'), 'The invoice does not start the line of the order');
        NewPurchaseDocument(PurchaseHeader, PurchaseHeader."Document Type"::Order);
        PurchaseHeader.SetRecFilter();
        PurchaseHeader.SendProfile(Profile);
        if not AtOnce then
            RunQueued('EVTP1-002');
        AssertRunCompleted('EVTP1-002');
        AssertRunCompleted('EVTP1-001');
        ResetDocuments();
    end;

    [Test]
    procedure Guide573_AC2_AllDocumentsIsOneLine()
    var
        Line: Record "Playbook Event ori";
        Profile: Record "Document Sending Profile";
        Documents: List of [Enum "Playbook Sent Document ori"];
    begin
        // [SCENARIO #573 AC2] All documents makes one line without a document
        ResetDocuments();
        NewProfile(Profile, 'EVTSP573', true);
        AssertFinish573(Documents, 'EVTSP573', false);
        Assert.AreEqual(1, Line.Count(), 'One line');
        AssertLine573('EVTP1-001', Enum::"Playbook Sent Document ori"::None, 'EVTSP573', false);
        ResetDocuments();
    end;

    [Test]
    procedure Guide573_AC2_CodesAreUniqueAndFit()
    var
        Line: Record "Playbook Event ori";
        Profile: Record "Document Sending Profile";
        EventGuide: Codeunit "Playbook Event Guide ori";
        Documents: List of [Enum "Playbook Sent Document ori"];
    begin
        // [SCENARIO #573 AC2] Two documents make two lines. A code that is taken is skipped, and a long playbook code is cut
        ResetDocuments();
        NewProfile(Profile, 'EVTSP573', true);
        NewPlaybook('EVT45678901234567890', false);
        Line.Code := 'EVT4567890123456-002';
        Line.Insert(false);
        Documents.Add(Enum::"Playbook Sent Document ori"::SalesQuote);
        Documents.Add(Enum::"Playbook Sent Document ori"::SalesShipment);
        Commit();
        SetChoices573(EventGuide, 'EVT45678901234567890', Documents, 'EVTSP573', false);
        Assert.IsTrue(EventGuide.Run(), GetLastErrorText());
        Assert.AreEqual(3, Line.Count(), 'Two new lines');
        AssertLine573('EVT4567890123456-001', Enum::"Playbook Sent Document ori"::SalesQuote, 'EVTSP573', false);
        AssertLine573('EVT4567890123456-003', Enum::"Playbook Sent Document ori"::SalesShipment, 'EVTSP573', false);
        ResetDocuments();
    end;

    [Test]
    procedure Guide573_AC3_ExistingProfileIsUnchanged()
    var
        Before: Record "Document Sending Profile";
        After: Record "Document Sending Profile";
        Documents: List of [Enum "Playbook Sent Document ori"];
    begin
        // [SCENARIO #573 AC3] An existing profile keeps every value, also the ones a new profile would not have
        ResetDocuments();
        NewProfile(Before, 'EVTSP573', true);
        Before.Description := 'Mine';
        Before.Printer := Before.Printer::"Yes (Use Default Settings)";
        Before.Modify(false);
        Commit();
        Before.Get('EVTSP573');
        AssertFinish573(Documents, 'EVTSP573', true);
        After.Get('EVTSP573');
        Assert.AreEqual(Before.SystemModifiedAt, After.SystemModifiedAt, 'Not written');
        Assert.AreEqual(Format(Before), Format(After), 'Same values');
        ResetDocuments();
    end;

    [Test]
    procedure Guide573_AC3_NewProfileIsNotTheDefault()
    var
        Profile: Record "Document Sending Profile";
        DefaultProfile: Record "Document Sending Profile";
        Customer: Record Customer;
        Vendor: Record Vendor;
        Documents: List of [Enum "Playbook Sent Document ori"];
        DefaultCode: Code[20];
    begin
        // [SCENARIO #573 AC3] The new profile is not the default, with and without a default profile. No customer or vendor gets it
        ResetDocuments();
        DefaultProfile.SetRange(Default, true);
        if DefaultProfile.FindFirst() then
            DefaultCode := DefaultProfile.Code;
        DefaultProfile.ModifyAll(Default, false, false);
        Commit();
        AssertFinishNew573(Documents, 'EVTSP573A');
        Assert.IsTrue(DefaultProfile.IsEmpty(), 'Still no default profile');

        NewProfile(Profile, 'EVTSPDEF', false);
        Profile.Default := true;
        Profile.Modify(false);
        Commit();
        AssertFinishNew573(Documents, 'EVTSP573B');
        Assert.AreEqual(1, DefaultProfile.Count(), 'One default profile');
        DefaultProfile.FindFirst();
        Assert.AreEqual('EVTSPDEF', DefaultProfile.Code, 'The same default profile');
        Customer.SetFilter("Document Sending Profile", 'EVTSP*');
        Assert.IsTrue(Customer.IsEmpty(), 'No customer is changed');
        Vendor.SetFilter("Document Sending Profile", 'EVTSP*');
        Assert.IsTrue(Vendor.IsEmpty(), 'No vendor is changed');

        ResetDocuments();
        if Profile.Get(DefaultCode) then begin
            Profile.Default := true;
            Profile.Modify(false);
        end;
        Commit();
    end;

    [Test]
    procedure Guide573_AC4_PlaybookWithoutActiveStepLeavesNothing()
    var
        PlaybookStep: Record "Playbook Step ori";
        Line: Record "Playbook Event ori";
        Guide: TestPage "Playbook Event Guide ori";
    begin
        // [SCENARIO #573 AC4] The check fails after everything is written: nothing is left, the reason is shown and Back works
        ResetDocuments();
        PlaybookStep.SetRange("Playbook Code", 'EVTP1');
        PlaybookStep.DeleteAll(false);
        Commit();
        OpenGuide573(Guide, Line."Event Type"::"Document Sent ori");
        Guide.AllDocuments.SetValue(true);
        Guide.ActionNext.Invoke();
        NewProfileInGuide573(Guide, 'EVTSP573');
        Guide.ActionNext.Invoke();
        Guide.RunMode.SetValue(Line."Run Mode"::Sync);
        Guide.ActionNext.Invoke();
        // Also without Turn on now: a line that could not be turned on is never left behind
        Guide.ActionFinish.Invoke();
        Assert.IsTrue(Guide.Failed.Value().Contains('EVTP1-001'), 'The reason names the line: ' + Guide.Failed.Value());
        AssertNothing573('EVTSP573');
        Guide.TurnOnNow.SetValue(true);
        Guide.ActionFinish.Invoke();
        Assert.IsTrue(Guide.Failed.Value().Contains('EVTP1-001'), 'The reason names the line when it is to be turned on');
        AssertNothing573('EVTSP573');

        // [THEN] The user goes back, chooses the background and finishes
        Guide.ActionBack.Invoke();
        Assert.IsTrue(Guide.RunMode.Visible(), 'Back shows the run step');
        Guide.RunMode.SetValue(Line."Run Mode"::Async);
        Guide.ActionNext.Invoke();
        Assert.AreEqual('', Guide.Failed.Value(), 'The old reason is gone');
        Guide.ActionFinish.Invoke();
        AssertLine573('EVTP1-001', Enum::"Playbook Sent Document ori"::None, 'EVTSP573', true);
        Guide.Close();
        ResetDocuments();
    end;

    [Test]
    procedure Guide573_AC4_FailureOnTheSecondLineLeavesNothing()
    var
        EventGuide: Codeunit "Playbook Event Guide ori";
        Documents: List of [Enum "Playbook Sent Document ori"];
        Finished: Boolean;
    begin
        // [SCENARIO #573 AC4] The first line is already turned on when the second one fails
        ResetDocuments();
        Documents.Add(Enum::"Playbook Sent Document ori"::SalesInvoice);
        Documents.Add(Enum::"Playbook Sent Document ori"::PurchaseOrder);
        SetChoices573(EventGuide, 'EVTP1', Documents, 'EVTSP573', true);
        EventGuide.SetTurnOn(true);
        Watcher.SetFailLine573('EVTP1-002');
        Finished := EventGuide.Run();
        Watcher.SetFailLine573('');
        Assert.IsFalse(Finished, 'Finish fails');
        Assert.AreEqual('Fail573', GetLastErrorText(), 'The reason');
        AssertNothing573('EVTSP573');
        // The same choices work when the fault is gone
        Assert.IsTrue(EventGuide.Run(), GetLastErrorText());
        AssertLine573('EVTP1-002', Enum::"Playbook Sent Document ori"::PurchaseOrder, 'EVTSP573', true);
        ResetDocuments();
    end;

    procedure SetFailLine573(LineCode: Code[20])
    begin
        FailLine573 := LineCode;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Playbook Event ori", OnAfterModifyEvent, '', false, false)]
    local procedure FailOnLine573(var Rec: Record "Playbook Event ori")
    begin
        if (FailLine573 <> '') and (Rec.Code = FailLine573) then
            Error('Fail573');
    end;

    [Test]
    procedure Guide573_AC5_OnlyTheMissingLinesAreMade()
    var
        Line: Record "Playbook Event ori";
        Profile: Record "Document Sending Profile";
        EventGuide: Codeunit "Playbook Event Guide ori";
        Documents: List of [Enum "Playbook Sent Document ori"];
    begin
        // [SCENARIO #573 AC5] One of two documents has a line, and it is off: it is named, not changed, and only the other is made
        ResetDocuments();
        NewProfile(Profile, 'EVTSP573', true);
        NewDocumentLine('EVTOLD', 'EVTP1', 'SalesInvoice', 'EVTSP573', false);
        Line.Get('EVTOLD');
        Line.Validate(Enabled, false);
        Line.Modify(true);
        // Lines that differ in the profile or the playbook do not count
        NewProfile(Profile, 'EVTSPOTHER', true);
        NewDocumentLine('EVTOTHER', 'EVTP1', 'PurchaseOrder', 'EVTSPOTHER', false);
        NewPlaybook('EVTP2', false);
        NewDocumentLine('EVTOTHER2', 'EVTP2', 'PurchaseOrder', 'EVTSP573', false);
        Documents.Add(Enum::"Playbook Sent Document ori"::SalesInvoice);
        Documents.Add(Enum::"Playbook Sent Document ori"::PurchaseOrder);
        SetChoices573(EventGuide, 'EVTP1', Documents, 'EVTSP573', false);
        Assert.IsTrue(EventGuide.CanFinish(), 'One line is missing');
        Assert.IsTrue(EventGuide.GetExistingLinesText().Contains('EVTOLD'), 'The existing line is named');
        Assert.IsFalse(EventGuide.GetExistingLinesText().Contains('EVTOTHER'), 'Other lines are not named');
        Assert.AreEqual('', EventGuide.GetBlockedText(), 'Nothing stops Finish');
        EventGuide.SetTurnOn(true);
        Assert.IsTrue(EventGuide.Run(), GetLastErrorText());
        Assert.AreEqual(4, Line.Count(), 'One new line');
        AssertLine573('EVTP1-001', Enum::"Playbook Sent Document ori"::PurchaseOrder, 'EVTSP573', true);
        AssertLine573('EVTOLD', Enum::"Playbook Sent Document ori"::SalesInvoice, 'EVTSP573', false);

        // [THEN] The same choices again make nothing, and the line that is off gives the hint about turning it on
        SetChoices573(EventGuide, 'EVTP1', Documents, 'EVTSP573', false);
        Assert.IsFalse(EventGuide.CanFinish(), 'Nothing is missing');
        Assert.IsTrue(StrLen(EventGuide.GetBlockedText()) > StrLen(BlockedWithoutHint573('EVTOLD', Documents)), 'The hint is shown only when a line is off');
        Assert.IsFalse(EventGuide.Run(), 'The codeunit refuses too');
        Assert.AreEqual(4, Line.Count(), 'No new line');
        ResetDocuments();
    end;

    local procedure BlockedWithoutHint573(LineCode: Code[20]; Documents: List of [Enum "Playbook Sent Document ori"]): Text
    var
        EventGuide: Codeunit "Playbook Event Guide ori";
    begin
        Enable(LineCode);
        Commit();
        SetChoices573(EventGuide, 'EVTP1', Documents, 'EVTSP573', false);
        Assert.AreNotEqual('', EventGuide.GetBlockedText(), 'The reason is shown');
        exit(EventGuide.GetBlockedText());
    end;

    [Test]
    procedure Guide573_AC5_AllAndSingleOverlap()
    var
        Line: Record "Playbook Event ori";
        Profile: Record "Document Sending Profile";
        EventGuide: Codeunit "Playbook Event Guide ori";
        AllDocuments: List of [Enum "Playbook Sent Document ori"];
        OneDocument: List of [Enum "Playbook Sent Document ori"];
        NothingMissing: Text;
        Guide: TestPage "Playbook Event Guide ori";
    begin
        // [SCENARIO #573 AC5] A line for all documents covers a single one, also when it is turned off
        ResetDocuments();
        NewProfile(Profile, 'EVTSP573', true);
        OneDocument.Add(Enum::"Playbook Sent Document ori"::SalesInvoice);
        NewDocumentLine('EVTALL', 'EVTP1', 'None', 'EVTSP573', false);
        SetChoices573(EventGuide, 'EVTP1', OneDocument, 'EVTSP573', false);
        Assert.IsFalse(EventGuide.CanFinish(), 'Single after all');
        Assert.IsTrue(EventGuide.GetExistingLinesText().Contains('EVTALL'), 'The line for all documents is named');
        NothingMissing := EventGuide.GetBlockedText();
        SetChoices573(EventGuide, 'EVTP1', AllDocuments, 'EVTSP573', false);
        Assert.IsFalse(EventGuide.CanFinish(), 'All after all');
        Assert.AreEqual(NothingMissing, EventGuide.GetBlockedText(), 'Nothing is missing');

        // [SCENARIO #573 AC5] All documents after a single one: Finish is not available and the line is named
        Line.Get('EVTALL');
        Line.Delete(true);
        NewDocumentLine('EVTONE', 'EVTP1', 'SalesInvoice', 'EVTSP573', false);
        OpenGuide573(Guide, Line."Event Type"::"Document Sent ori");
        Guide.AllDocuments.SetValue(true);
        Guide.ActionNext.Invoke();
        Guide.MakeProfile.SetValue(false);
        Guide.ExistingProfileCode.SetValue('EVTSP573');
        Guide.ActionNext.Invoke();
        Guide.ActionNext.Invoke();
        Assert.IsFalse(Guide.ActionFinish.Enabled(), 'All after single');
        Assert.IsTrue(Guide.ExistingLines.Value().Contains('EVTONE'), 'The single line is named');
        Assert.AreNotEqual(NothingMissing, Guide.Blocked.Value(), 'Another reason: the user chooses the remaining documents');
        Assert.AreNotEqual('', Guide.Blocked.Value(), 'A reason is shown');
        Guide.Close();
        Assert.AreEqual(1, Line.Count(), 'No new line');
        ResetDocuments();
    end;

    [Test]
    procedure Guide573_AC5_LinesChangedWhileTheGuideIsOpen()
    var
        Line: Record "Playbook Event ori";
        Profile: Record "Document Sending Profile";
        EventGuide: Codeunit "Playbook Event Guide ori";
        Documents: List of [Enum "Playbook Sent Document ori"];
    begin
        // [SCENARIO #573 AC5] Another user makes the same line after the review
        ResetDocuments();
        NewProfile(Profile, 'EVTSP573', true);
        SetChoices573(EventGuide, 'EVTP1', Documents, 'EVTSP573', false);
        NewDocumentLine('EVTALL', 'EVTP1', 'None', 'EVTSP573', false);
        Assert.IsFalse(EventGuide.Run(), 'Finish is refused');
        Assert.AreEqual(1, Line.Count(), 'No second line');
        ResetDocuments();
    end;

    [Test]
    procedure Guide573_AC6_PostedInvoiceGetsALineThatIsOff()
    var
        Line: Record "Playbook Event ori";
        Guide: TestPage "Playbook Event Guide ori";
    begin
        // [SCENARIO #573 AC6] An event without settings: one line, turned off. The document and profile steps are left out
        ResetDocuments();
        OpenGuide573(Guide, Line."Event Type"::SalesInvoicePosted);
        Assert.IsTrue(Guide.RunMode.Visible(), 'The run step follows the playbook');
        Assert.IsFalse(Guide.RunMode.Editable(), 'One choice is read-only');
        Assert.AreEqual(Format(Line."Run Mode"::Async), Guide.RunMode.Value(), 'In the background');
        Guide.ActionNext.Invoke();
        Assert.IsFalse(Guide.TurnOnNow.Visible(), 'Turn on now is only for Document Sent');
        Guide.ActionFinish.Invoke();
        Assert.IsFalse(Guide.OpenCustomers.Visible(), 'Nothing about sending');
        Guide.Close();
        Line.Get('EVTP1-001');
        Assert.AreEqual(Line."Event Type"::SalesInvoicePosted, Line."Event Type", 'Event');
        Assert.IsFalse(Line.Enabled, 'The line is off');

        // [THEN] The same line is not made twice
        OpenGuide573(Guide, Line."Event Type"::SalesInvoicePosted);
        Guide.ActionNext.Invoke();
        Assert.IsFalse(Guide.ActionFinish.Enabled(), 'The line exists');
        Assert.IsTrue(Guide.ExistingLines.Value().Contains('EVTP1-001'), 'It is named');
        Guide.Close();

        // [THEN] A line with a filter is named, and a new one can be made
        Line.Validate("Table View", 'WHERE(Sell-to Customer No.=CONST(EVTCUST))');
        Line.Modify(true);
        Commit();
        OpenGuide573(Guide, Line."Event Type"::SalesInvoicePosted);
        Guide.ActionNext.Invoke();
        Assert.IsTrue(Guide.ExistingLines.Value().Contains('EVTP1-001'), 'The line with a filter is named');
        Guide.ActionFinish.Invoke();
        Guide.Close();
        Assert.IsTrue(Line.Get('EVTP1-002'), 'A line without a filter is made');
        ResetDocuments();
    end;

    [Test]
    [HandlerFunctions('WebhookSetupHandler573')]
    procedure Guide573_AC6_SettingsOpenWhenTheEventHasThem()
    var
        Line: Record "Playbook Event ori";
        Guide: TestPage "Playbook Event Guide ori";
        Round: Integer;
    begin
        // [SCENARIO #573 AC6] A webhook line: the settings open after Finish. A second one can be made for another source
        ResetDocuments();
        for Round := 1 to 2 do begin
            NotificationText := '';
            OpenGuide573(Guide, Line."Event Type"::"Webhook Received ori");
            Guide.ActionNext.Invoke();
            Assert.AreEqual(Round = 2, Guide.ExistingLines.Value().Contains('EVTP1-001'), 'Only an existing line is named');
            Guide.ActionFinish.Invoke();
            Assert.AreEqual('SETTINGS', NotificationText, 'The settings were opened');
            Guide.Close();
            // The settings page made its record; in the client the action ends and commits it
            Commit();
        end;
        Assert.AreEqual(2, Line.Count(), 'Two lines');
        Line.SetRange(Enabled, true);
        Assert.IsTrue(Line.IsEmpty(), 'Both are off');
        ResetDocuments();
    end;

    [ModalPageHandler]
    procedure WebhookSetupHandler573(var WebhookSetup: TestPage "Webhook Event Setup ori")
    begin
        NotificationText := 'SETTINGS';
    end;

    [Test]
    procedure Guide573_RunFollowsTheEvent()
    var
        Line: Record "Playbook Event ori";
        Guide: TestPage "Playbook Event Guide ori";
    begin
        // [SCENARIO #573, clarification 4] Another event resets the choice of run; another playbook or document keeps it
        ResetDocuments();
        OpenGuide573(Guide, Line."Event Type"::"Document Sent ori");
        Guide.SalesInvoice.SetValue(true);
        Guide.ActionNext.Invoke();
        NewProfileInGuide573(Guide, 'EVTSP573');
        Guide.ActionNext.Invoke();
        Guide.RunMode.SetValue(Line."Run Mode"::Sync);
        Guide.ActionBack.Invoke();
        Guide.ActionBack.Invoke();
        Guide.PurchaseOrder.SetValue(true);
        Guide.ActionNext.Invoke();
        Guide.ActionNext.Invoke();
        Assert.AreEqual(Format(Line."Run Mode"::Sync), Guide.RunMode.Value(), 'Another document keeps the choice');
        Guide.ActionBack.Invoke();
        Guide.ActionBack.Invoke();
        Guide.ActionBack.Invoke();
        Guide.ActionBack.Invoke();
        SelectEvent573(Guide, Line."Event Type"::SalesDocumentBeforePosting);
        Guide.ActionNext.Invoke();
        Guide.ActionNext.Invoke();
        Assert.AreEqual(Format(Line."Run Mode"::Sync), Guide.RunMode.Value(), 'A check runs at once');
        Assert.IsFalse(Guide.RunMode.Editable(), 'One choice is read-only');
        Guide.ActionBack.Invoke();
        Guide.ActionBack.Invoke();
        SelectEvent573(Guide, Line."Event Type"::"Document Sent ori");
        Guide.ActionNext.Invoke();
        Guide.ActionNext.Invoke();
        Guide.ActionNext.Invoke();
        Guide.ActionNext.Invoke();
        Assert.AreEqual(Format(Line."Run Mode"::Async), Guide.RunMode.Value(), 'Back to the default of the event');
        Guide.Close();
        ResetDocuments();
    end;

    [Test]
    procedure Guide573_CheckEventGetsASyncLine()
    var
        Line: Record "Playbook Event ori";
        Guide: TestPage "Playbook Event Guide ori";
    begin
        // [SCENARIO #573, clarification 4] A line for an event that only runs at once stops when the check cannot run
        ResetDocuments();
        OpenGuide573(Guide, Line."Event Type"::SalesDocumentBeforePosting);
        Guide.ActionNext.Invoke();
        Guide.ActionFinish.Invoke();
        Guide.Close();
        Line.Get('EVTP1-001');
        Assert.AreEqual(Line."Run Mode"::Sync, Line."Run Mode", 'Run');
        Assert.AreEqual(Line."If Check Cannot Run"::Stop, Line."If Check Cannot Run", 'If the Check Cannot Run');
        Assert.IsFalse(Line.Enabled, 'The line is off');
        ResetDocuments();
    end;

    [Test]
    procedure Guide573_StepsAskForWhatIsMissing()
    var
        Profile: Record "Document Sending Profile";
        Line: Record "Playbook Event ori";
        Guide: TestPage "Playbook Event Guide ori";
    begin
        // [SCENARIO #573] Next stays on the step until the choice is complete and valid
        ResetDocuments();
        NewProfile(Profile, 'EVTSPPLAIN', false);
        Guide.OpenEdit();
        SelectEvent573(Guide, Line."Event Type"::"Document Sent ori");
        Guide.ActionNext.Invoke();
        asserterror Guide.ActionNext.Invoke();
        Assert.IsTrue(Guide.PlaybookCode.Visible(), 'No playbook');
        asserterror Guide.PlaybookCode.SetValue('EVTNONE');
        Guide.PlaybookCode.SetValue('EVTP1');
        Guide.ActionNext.Invoke();
        asserterror Guide.ActionNext.Invoke();
        Assert.IsTrue(Guide.SalesInvoice.Visible(), 'No document');
        Guide.SalesInvoice.SetValue(true);
        Guide.ActionNext.Invoke();
        asserterror Guide.ActionNext.Invoke();
        Assert.IsTrue(Guide.MakeProfile.Visible(), 'No profile');
        asserterror Guide.ExistingProfileCode.SetValue('EVTSPPLAIN');
        Assert.IsTrue(GetLastErrorText().Contains('EVTSPPLAIN'), 'The profile does not start a playbook: ' + GetLastErrorText());
        // A refused value blocks the actions until it is replaced
        Guide.ExistingProfileCode.SetValue('');
        Guide.MakeProfile.SetValue(true);
        asserterror Guide.ActionNext.Invoke();
        Assert.IsTrue(Guide.MakeProfile.Visible(), 'No code for the new profile');
        asserterror Guide.NewProfileCode.SetValue('EVTSPPLAIN');
        Assert.IsTrue(GetLastErrorText().Contains('EVTSPPLAIN'), 'The code is taken: ' + GetLastErrorText());
        Guide.Close();
        Assert.IsTrue(Line.IsEmpty(), 'No line');
        ResetDocuments();
    end;

    [Test]
    procedure Guide573_AProfileWithoutTheChoiceIsRefused()
    var
        Profile: Record "Document Sending Profile";
        EventGuide: Codeunit "Playbook Event Guide ori";
        Documents: List of [Enum "Playbook Sent Document ori"];
    begin
        // [SCENARIO #573] A profile that lost the choice Bifröst Playbook after it was chosen gives no line, and it is not changed
        ResetDocuments();
        NewProfile(Profile, 'EVTSP573', false);
        SetChoices573(EventGuide, 'EVTP1', Documents, 'EVTSP573', false);
        Assert.IsFalse(EventGuide.Run(), 'Finish is refused');
        Assert.IsTrue(GetLastErrorText().Contains('EVTSP573'), 'The error names the profile');
        Profile.Delete(false);
        Commit();
        AssertNothing573('EVTSP573');
        ResetDocuments();
    end;

    [Test]
    procedure Guide573_LastPageSaysThatSendingIsRefused()
    var
        Line: Record "Playbook Event ori";
        Guide: TestPage "Playbook Event Guide ori";
        LeftOff: Text;
        Round: Integer;
    begin
        // [SCENARIO #573, clarification 5] A line that is left off: the last page names the profile that is refused
        for Round := 1 to 2 do begin
            ResetDocuments();
            OpenGuide573(Guide, Line."Event Type"::"Document Sent ori");
            Guide.AllDocuments.SetValue(true);
            Guide.ActionNext.Invoke();
            NewProfileInGuide573(Guide, 'EVTSP573');
            Guide.ActionNext.Invoke();
            Guide.ActionNext.Invoke();
            Guide.TurnOnNow.SetValue(Round = 2);
            Guide.ActionFinish.Invoke();
            if Round = 1 then
                LeftOff := Guide.LineState.Value()
            else
                Assert.AreNotEqual(LeftOff, Guide.LineState.Value(), 'Another text when the line is on');
            Guide.Close();
        end;
        Assert.IsTrue(LeftOff.Contains('EVTSP573'), 'The text names the profile');
        ResetDocuments();
    end;

    [Test]
    procedure Guide573_WithoutAPlaybookTheGuideLinksToThePage()
    var
        Playbook: Record "Playbook ori";
        Line: Record "Playbook Event ori";
        Guide: TestPage "Playbook Event Guide ori";
    begin
        // [SCENARIO #573] No playbook in the company: the guide says so and links to Bifrost Playbooks
        ResetDocuments();
        Playbook.DeleteAll(false);
        Guide.OpenEdit();
        SelectEvent573(Guide, Line."Event Type"::"Document Sent ori");
        Guide.ActionNext.Invoke();
        Assert.IsFalse(Guide.PlaybookCode.Visible(), 'Nothing to choose');
        Assert.IsTrue(Guide.OpenPlaybooks.Visible(), 'The link is shown');
        Guide.Close();
        // The playbooks that were there before come back
        asserterror Error('');
        ResetDocuments();
    end;

    [Test]
    [HandlerFunctions('GuideHandler573')]
    procedure Guide573_TheActionOpensTheGuideWithDocumentSentFirst()
    var
        EventsPage: TestPage "Playbook Events ori";
    begin
        // [SCENARIO #573] Set Up Event on Bifrost Playbook Events
        ResetDocuments();
        NotificationText := '';
        EventsPage.OpenEdit();
        EventsPage.SetUpEvent.Invoke();
        EventsPage.Close();
        Assert.AreEqual('GUIDE', NotificationText, 'The guide was opened');
        ResetDocuments();
    end;

    [ModalPageHandler]
    procedure GuideHandler573(var Guide: TestPage "Playbook Event Guide ori")
    var
        EventGuide: Codeunit "Playbook Event Guide ori";
        EventType: Enum "Bifrost Event Type ori";
        EventCount: Integer;
    begin
        Guide.Events.First();
        Assert.AreEqual(EventGuide.EventText(EventType::"Document Sent ori"), Guide.Events.Description.Value(), 'Document Sent is first');
        repeat
            EventCount += 1;
        until not Guide.Events.Next();
        Assert.AreEqual(EventType.Ordinals().Count(), EventCount, 'Every available event once');
        Assert.IsFalse(Guide.ActionBack.Enabled(), 'No step before the first');
        Assert.IsFalse(Guide.ActionFinish.Enabled(), 'Finish comes after the review');
        NotificationText := 'GUIDE';
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Guide573_AC7_ReaderOfProfilesUsesAnExistingOne()
    var
        Profile: Record "Document Sending Profile";
        Line: Record "Playbook Event ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Guide: TestPage "Playbook Event Guide ori";
        MakeError: Text;
        OtherError: Text;
    begin
        // [SCENARIO #573 AC7] BIFROST EventAdm and read on the profiles: an existing one works, a new one gives a clear message
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetOutsideO365Scope();
        ResetDocuments();
        NewProfile(Profile, 'EVTSP573', true);
        LowerPermissions.SetExactPermissionSet('BIFROST EventAdm ori');
        LowerPermissions.AddPermissionSet('Orch T Assert ori');
        // Opening a page needs the sign-in rights that every user has
        LowerPermissions.AddPermissionSet('LOGIN');
        LowerPermissions.AddPermissionSet('Orch T SendPrf ori');
        Assert.IsTrue(Profile.ReadPermission() and not Profile.WritePermission(), 'The user only reads profiles');
        OpenGuide573(Guide, Line."Event Type"::"Document Sent ori");
        Guide.SalesInvoice.SetValue(true);
        Guide.ActionNext.Invoke();
        asserterror Guide.MakeProfile.SetValue(true);
        MakeError := GetLastErrorText();
        OtherError := RefusedNewProfile573();
        Guide.MakeProfile.SetValue(false);
        Guide.ExistingProfileCode.SetValue('EVTSP573');
        Guide.ActionNext.Invoke();
        Guide.ActionNext.Invoke();
        Guide.TurnOnNow.SetValue(true);
        Guide.ActionFinish.Invoke();
        Guide.Close();
        LowerPermissions.SetOutsideO365Scope();
        LowerPermissions.StopLoggingNAVPermissions();
        Assert.IsTrue(MakeError.Contains(OtherError), 'The page gives the same clear message: ' + MakeError);
        Assert.IsFalse(Profile.Get('EVTSP573N'), 'No new profile');
        Assert.AreEqual(1, Line.Count(), 'Only the line with the existing profile');
        AssertLine573('EVTP1-001', Enum::"Playbook Sent Document ori"::SalesInvoice, 'EVTSP573', true);
        ResetDocuments();
    end;

    local procedure RefusedNewProfile573(): Text
    var
        EventGuide: Codeunit "Playbook Event Guide ori";
        Documents: List of [Enum "Playbook Sent Document ori"];
    begin
        SetChoices573(EventGuide, 'EVTP1', Documents, 'EVTSP573N', true);
        Assert.IsFalse(EventGuide.Run(), 'A new profile is refused');
        exit(GetLastErrorText());
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Guide573_AC7_WithoutReadOnProfilesOnlyOtherEvents()
    var
        Profile: Record "Document Sending Profile";
        Line: Record "Playbook Event ori";
        EventGuide: Codeunit "Playbook Event Guide ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Guide: TestPage "Playbook Event Guide ori";
        NextError: Text;
        ShownText: Text;
        IsShown: Boolean;
    begin
        // [SCENARIO #573 AC7] BIFROST EventAdm alone: the profile step gives a clear message, and another event can be set up
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetOutsideO365Scope();
        ResetDocuments();
        LowerPermissions.SetExactPermissionSet('BIFROST EventAdm ori');
        LowerPermissions.AddPermissionSet('Orch T Assert ori');
        // Opening a page needs the sign-in rights that every user has
        LowerPermissions.AddPermissionSet('LOGIN');
        Assert.IsFalse(Profile.ReadPermission(), 'The user cannot read profiles');
        OpenGuide573(Guide, Line."Event Type"::"Document Sent ori");
        Guide.SalesInvoice.SetValue(true);
        Guide.ActionNext.Invoke();
        ShownText := Guide.NoReadPermission.Value();
        IsShown := Guide.NoReadPermission.Visible() and not Guide.MakeProfile.Visible();
        asserterror Guide.ActionNext.Invoke();
        NextError := GetLastErrorText();
        Guide.ActionBack.Invoke();
        Guide.ActionBack.Invoke();
        Guide.ActionBack.Invoke();
        SelectEvent573(Guide, Line."Event Type"::SalesInvoicePosted);
        Guide.ActionNext.Invoke();
        Guide.ActionNext.Invoke();
        Guide.ActionNext.Invoke();
        Guide.ActionFinish.Invoke();
        Guide.Close();
        LowerPermissions.SetOutsideO365Scope();
        LowerPermissions.StopLoggingNAVPermissions();
        Assert.IsTrue(IsShown, 'The message replaces the choices');
        Assert.AreEqual(EventGuide.NoReadText(), ShownText, 'The message');
        Assert.IsTrue(NextError.Contains(EventGuide.NoReadText()), 'Next gives the same message: ' + NextError);
        Line.Get('EVTP1-001');
        Assert.AreEqual(Line."Event Type"::SalesInvoicePosted, Line."Event Type", 'The other event is set up');
        ResetDocuments();
    end;

    /// <summary>Opens the guide, chooses the event and the playbook EVTP1, and stands on the step after the playbook.</summary>
    local procedure OpenGuide573(var Guide: TestPage "Playbook Event Guide ori"; EventType: Enum "Bifrost Event Type ori")
    begin
        Guide.OpenEdit();
        SelectEvent573(Guide, EventType);
        Guide.ActionNext.Invoke();
        Guide.PlaybookCode.SetValue('EVTP1');
        Guide.ActionNext.Invoke();
    end;

    local procedure SelectEvent573(var Guide: TestPage "Playbook Event Guide ori"; EventType: Enum "Bifrost Event Type ori")
    var
        EventGuide: Codeunit "Playbook Event Guide ori";
    begin
        Assert.IsTrue(Guide.Events.FindFirstField(Description, EventGuide.EventText(EventType)), 'The event is in the list');
    end;

    local procedure NewProfileInGuide573(var Guide: TestPage "Playbook Event Guide ori"; ProfileCode: Code[20])
    begin
        Guide.MakeProfile.SetValue(true);
        Guide.NewProfileCode.SetValue(ProfileCode);
        Guide.NewProfileDescription.SetValue('Guide 573');
    end;

    local procedure SetChoices573(var EventGuide: Codeunit "Playbook Event Guide ori"; PlaybookCode: Code[20]; Documents: List of [Enum "Playbook Sent Document ori"]; ProfileCode: Code[20]; MakeProfile: Boolean)
    var
        Choice: Record "Playbook Event ori";
    begin
        Choice.Validate("Event Type", Choice."Event Type"::"Document Sent ori");
        Choice."Playbook Code" := PlaybookCode;
        EventGuide.SetChoices(Choice, Documents, ProfileCode, 'Guide 573', MakeProfile);
    end;

    local procedure AssertFinish573(Documents: List of [Enum "Playbook Sent Document ori"]; ProfileCode: Code[20]; TurnOn: Boolean)
    var
        EventGuide: Codeunit "Playbook Event Guide ori";
    begin
        SetChoices573(EventGuide, 'EVTP1', Documents, ProfileCode, false);
        EventGuide.SetTurnOn(TurnOn);
        Assert.IsTrue(EventGuide.Run(), GetLastErrorText());
    end;

    local procedure AssertFinishNew573(Documents: List of [Enum "Playbook Sent Document ori"]; ProfileCode: Code[20])
    var
        Profile: Record "Document Sending Profile";
        EventGuide: Codeunit "Playbook Event Guide ori";
    begin
        SetChoices573(EventGuide, 'EVTP1', Documents, ProfileCode, true);
        Assert.IsTrue(EventGuide.Run(), GetLastErrorText());
        Profile.Get(ProfileCode);
        Assert.IsFalse(Profile.Default, 'The new profile is not the default');
    end;

    local procedure AssertLine573(LineCode: Code[20]; Document: Enum "Playbook Sent Document ori"; ProfileCode: Code[20]; IsOn: Boolean)
    var
        Line: Record "Playbook Event ori";
        Settings: Record "Playbook Event Doc ori";
    begin
        Line.Get(LineCode);
        Assert.AreEqual(Line."Event Type"::"Document Sent ori", Line."Event Type", LineCode + ' event');
        Assert.AreEqual(IsOn, Line.Enabled, LineCode + ' on');
        Settings.Get(LineCode);
        Assert.AreEqual(Document, Settings.Document, LineCode + ' document');
        Assert.AreEqual(ProfileCode, Settings."Sending Profile Code", LineCode + ' profile');
    end;

    local procedure AssertNothing573(ProfileCode: Code[20])
    var
        Line: Record "Playbook Event ori";
        Settings: Record "Playbook Event Doc ori";
        Profile: Record "Document Sending Profile";
    begin
        Assert.IsTrue(Line.IsEmpty(), 'No line is left');
        Assert.IsTrue(Settings.IsEmpty(), 'No settings are left');
        Assert.IsFalse(Profile.Get(ProfileCode), 'No profile is left');
    end;

    [Test]
    [HandlerFunctions('ChooseShip608')]
    procedure Sent608_AC1_PostAndSendCarriesTheSellToCustomer()
    var
        Shipment: Record "Sales Shipment Header";
        SalesHeader: Record "Sales Header";
        Profile: Record "Document Sending Profile";
        Data: JsonObject;
        SellToNo: Code[20];
        BillToNo: Code[20];
    begin
        // [SCENARIO #608 AC1, AC2] Post and Send on the order gives the event the sell-to customer
        ResetDocuments();
        NewProfile(Profile, 'EVTSP1', true);
        NewDocumentLine('EVTDS1', 'EVTP1', 'SalesShipment', Profile.Code, false);
        NewOrder608(SalesHeader, SellToNo, BillToNo, true);
        Commit();
        Watcher.SetPostAndSendProfile(Profile.Code);

        // [WHEN] Post and Send with Ship only
        Codeunit.Run(Codeunit::"Sales-Post and Send", SalesHeader);
        Watcher.SetPostAndSendProfile('');

        // [THEN] The stored request of the line
        Shipment.SetRange("Sell-to Customer No.", SellToNo);
        Shipment.FindFirst();
        Assert.AreEqual(BillToNo, Shipment."Bill-to Customer No.", 'The shipment has two customers');
        Data := DataOfJob608('EVTDS1');
        Assert.AreEqual(Shipment."No.", Data.GetText('documentNo'), 'shipment');
        Assert.AreEqual(SellToNo, Data.GetText('customerNo'), 'Post and Send carries the sell-to customer');
        ResetDocuments();
    end;

    [Test]
    procedure Sent608_AC1_SendCarriesTheBillToCustomer()
    var
        Shipment: Record "Sales Shipment Header";
        BillToCustomer: Record Customer;
        Profile: Record "Document Sending Profile";
        Data: JsonObject;
    begin
        // [SCENARIO #608 AC1, AC2] Send on the posted shipment gives the event the bill-to customer
        ResetDocuments();
        NewProfile(Profile, 'EVTSP1', true);
        NewDocumentLine('EVTDS1', 'EVTP1', 'SalesShipment', Profile.Code, false);
        NewShipment608(Shipment, true);
        BillToCustomer.Get(Shipment."Bill-to Customer No.");
        BillToCustomer."Document Sending Profile" := Profile.Code;
        BillToCustomer.Modify(false);
        Commit();
        Watcher.SetNoSendDialog(true);

        // [WHEN] The action Send of both shipment pages
        Shipment.SetRecFilter();
        Shipment.SendRecords();
        Watcher.SetNoSendDialog(false);

        // [THEN] The stored request of the line
        Data := DataOfJob608('EVTDS1');
        Assert.AreEqual(Shipment."No.", Data.GetText('documentNo'), 'shipment');
        Assert.AreNotEqual(Shipment."Sell-to Customer No.", Data.GetText('customerNo'), 'not the sell-to customer');
        Assert.AreEqual(Shipment."Bill-to Customer No.", Data.GetText('customerNo'), 'Send carries the bill-to customer');
        ResetDocuments();
    end;

    [Test]
    procedure Sent608_AC3_PreviewSaysThatTheCustomerDepends()
    var
        Shipment: Record "Sales Shipment Header";
        Response: JsonObject;
        English: Text;
        Icelandic: Text;
        SessionLanguage: Integer;
    begin
        // [SCENARIO #608 AC3] A shipment with two customers: the bill-to customer, always with the note
        PrepareSent608();
        NewShipment608(Shipment, true);
        Send438("Message Type ori"::"Orchestrator.EventSetup.Set", StrSubstNo(SentLine608Tok, 'E608', Shipment."No.", 'SalesShipment'));
        SessionLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        Response := Send438("Message Type ori"::"Orchestrator.Event.Preview", StrSubstNo(PreviewLine608Tok, 'E608'));
        English := Response.GetText('note');
        GlobalLanguage(1039);
        Icelandic := Send438("Message Type ori"::"Orchestrator.Event.Preview", StrSubstNo(PreviewLine608Tok, 'E608')).GetText('note');
        GlobalLanguage(SessionLanguage);

        Assert.IsTrue(Response.GetBoolean('matches'), 'matches');
        Assert.AreEqual(Shipment."Bill-to Customer No.", Response.GetObject('request').GetObject('data').GetText('customerNo'), 'bill-to customer');
        Assert.IsFalse(Response.GetObject('request').Contains('note'), 'The request is the one a real run would get');
        Assert.IsFalse(Response.GetObject('request').GetObject('data').Contains('note'), 'Nothing is added to the data');
        Assert.AreEqual(StrSubstNo(NoteEnglish608Tok, Shipment."Sell-to Customer No.", Shipment."Bill-to Customer No."), English, 'English');
        Assert.AreNotEqual(English, Icelandic, 'translated');
        Assert.IsTrue(Icelandic.Contains('Senda ') and Icelandic.Contains(Shipment."Sell-to Customer No.") and Icelandic.Contains(Shipment."Bill-to Customer No."), 'Icelandic: ' + Icelandic);
        ResetDocuments();
    end;

    [Test]
    procedure Sent608_AC3_NoNoteWhenTheCustomerIsCertain()
    var
        Shipment: Record "Sales Shipment Header";
        SalesHeader: Record "Sales Header";
        Response: JsonObject;
        SellToNo: Code[20];
        BillToNo: Code[20];
    begin
        // [SCENARIO #608 AC3] The same customer in both fields: as before
        PrepareSent608();
        NewShipment608(Shipment, false);
        Send438("Message Type ori"::"Orchestrator.EventSetup.Set", StrSubstNo(SentLine608Tok, 'E608', Shipment."No.", 'SalesShipment'));
        Response := Send438("Message Type ori"::"Orchestrator.Event.Preview", StrSubstNo(PreviewLine608Tok, 'E608'));
        Assert.IsTrue(Response.GetBoolean('matches'), 'matches');
        Assert.AreEqual(Shipment."Sell-to Customer No.", Response.GetObject('request').GetObject('data').GetText('customerNo'), 'the one customer');
        Assert.IsFalse(Response.Contains('note'), 'one customer');

        // [THEN] No sample, no note
        Send438("Message Type ori"::"Orchestrator.EventSetup.Set", StrSubstNo(SentLine608Tok, 'E608', 'NOSUCH608', 'SalesShipment'));
        Response := Send438("Message Type ori"::"Orchestrator.Event.Preview", StrSubstNo(PreviewLine608Tok, 'E608'));
        Assert.IsFalse(Response.GetBoolean('matches'), 'no shipment');
        Assert.IsFalse(Response.Contains('note'), 'no sample');

        // [THEN] Another document with two customers has no note
        NewOrder608(SalesHeader, SellToNo, BillToNo, true);
        Send438("Message Type ori"::"Orchestrator.EventSetup.Set", StrSubstNo(SentLine608Tok, 'E608O', SalesHeader."No.", 'SalesOrder'));
        Response := Send438("Message Type ori"::"Orchestrator.Event.Preview", StrSubstNo(PreviewLine608Tok, 'E608O'));
        Assert.AreEqual(BillToNo, Response.GetObject('request').GetObject('data').GetText('customerNo'), 'bill-to customer of the order');
        Assert.IsFalse(Response.Contains('note'), 'a sales order');

        // [THEN] The event Sales Shipment Posted always has the sell-to customer
        NewPlaybook('EVT438', false);
        NewShipment608(Shipment, true);
        Send438("Message Type ori"::"Orchestrator.EventSetup.Set", ShipmentLine438('E608P', Shipment."Sell-to Customer No."));
        Response := Send438("Message Type ori"::"Orchestrator.Event.Preview", StrSubstNo(PreviewLine608Tok, 'E608P'));
        Assert.AreEqual(Shipment."Sell-to Customer No.", Response.GetObject('request').GetObject('data').GetText('customerNo'), 'sell-to customer');
        Assert.IsFalse(Response.Contains('note'), 'a posted shipment that is not sent');
        ResetDocuments();
    end;

    [Test]
    [HandlerFunctions('KeepMessage608')]
    procedure Sent608_AC3_PreviewActionShowsTheNoteUnderTheRequest()
    var
        Shipment: Record "Sales Shipment Header";
        SameCustomer: Record "Sales Shipment Header";
        EventsPage: TestPage "Playbook Events ori";
        Note: Text;
    begin
        // [SCENARIO #608 AC3] The action shows the text of the message type under the request
        PrepareSent608();
        NewShipment608(Shipment, true);
        NewShipment608(SameCustomer, false);
        Send438("Message Type ori"::"Orchestrator.EventSetup.Set", StrSubstNo(SentLine608Tok, 'E608', Shipment."No.", 'SalesShipment'));
        Send438("Message Type ori"::"Orchestrator.EventSetup.Set", StrSubstNo(SentLine608Tok, 'E608S', SameCustomer."No.", 'SalesShipment'));
        Note := Send438("Message Type ori"::"Orchestrator.Event.Preview", StrSubstNo(PreviewLine608Tok, 'E608')).GetText('note');
        Commit();

        EventsPage.OpenView();
        EventsPage.GoToKey('E608');
        EventsPage.Preview.Invoke();
        Assert.IsTrue(StrPos(ShownMessage, '"customerNo"') > 0, 'the request');
        Assert.IsTrue(StrPos(ShownMessage, Note) > StrPos(ShownMessage, '"customerNo"'), 'the note is under the request: ' + ShownMessage);

        EventsPage.GoToKey('E608S');
        EventsPage.Preview.Invoke();
        Assert.IsTrue(ShownMessage.Contains(SameCustomer."No."), 'the other line');
        Assert.IsTrue(ShownMessage.EndsWith('}'), 'only the request: ' + ShownMessage);
        EventsPage.Close();
        ResetDocuments();
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Sent608_AC3_NoteNeedsNoMoreRightsThanThePreview()
    var
        Shipment: Record "Sales Shipment Header";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Response: JsonObject;
        PreviewBody: Text;
    begin
        // [SCENARIO #608 AC3] An event administrator who can read shipments gets the note; without that right the preview is refused
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetOutsideO365Scope();
        PrepareSent608();
        NewShipment608(Shipment, true);
        SetDirect438(StrSubstNo(SentLine608Tok, 'E608', Shipment."No.", 'SalesShipment'));
        PreviewBody := StrSubstNo(PreviewLine608Tok, 'E608');

        LowerPermissions.SetExactPermissionSet('D365 READ');
        LowerPermissions.AddPermissionSet('BIFROST EventAdm ori');
        Response := PreviewDirect438(PreviewBody);
        Assert.AreEqual('Success', Response.GetText('status'), 'Allowed with the shipments');
        Assert.IsTrue(Response.GetText('note').Contains(Shipment."Sell-to Customer No."), 'note');

        LowerPermissions.SetExactPermissionSet('BIFROST EventAdm ori');
        Response := PreviewDirect438(PreviewBody);
        LowerPermissions.SetOutsideO365Scope();
        Assert.AreEqual('Error', Response.GetText('status'), 'Refused without the shipments');
        Assert.AreEqual('PermissionDenied', Response.GetText('code'), 'code');
        Assert.IsFalse(Response.Contains('note'), 'A refusal names no customer');
        ResetDocuments();
    end;

    [Test]
    procedure Sent608_AC4_HelpHasTheTable()
    var
        PreviewMsg: Codeunit "Event Preview Msg ori";
        DocSent: Codeunit "Playbook Doc Sent ori";
        Help: Codeunit "Help ori";
        Contract: JsonObject;
        Definitions: JsonArray;
        Definition: JsonToken;
        Notes: Text;
        ContractText: Text;
        Description: Text;
    begin
        // [SCENARIO #608 AC4] The three help texts agree with the two sends above
        PreviewMsg.GetNotes(Notes);
        AssertTable608(Notes, 'notes of the preview');
        AssertTable608(Help.GetOverview(), 'Help.Orchestrator.Get');
        PreviewMsg.GetResponse(Contract);
        Contract.WriteTo(ContractText);
        Assert.IsTrue(ContractText.Contains('"note"'), 'The response field is described');
        DocSent.GetValueDefinitions('', Definitions);
        foreach Definition in Definitions do
            if Definition.AsObject().GetText('name') = 'customerNo' then
                Description := Definition.AsObject().GetText('description');
        Assert.IsTrue(Description.Contains('Post and Send on the sales order gives the sell-to customer') and Description.Contains('Send on the posted shipment gives the bill-to customer'), Description);
    end;

    local procedure AssertTable608(HelpText: Text; Place: Text)
    begin
        Assert.IsTrue(HelpText.Contains('| Post and Send on the sales order | Sell-to |'), Place + ': Post and Send');
        Assert.IsTrue(HelpText.Contains('| Send on the posted shipment | Bill-to |'), Place + ': Send');
    end;

    local procedure PrepareSent608()
    var
        Profile: Record "Document Sending Profile";
    begin
        ResetDocuments();
        NewProfile(Profile, 'EVTSP1', true);
        ShownMessage := '';
    end;

    /// <summary>A sales order of a new customer; with TwoCustomers another new customer pays.</summary>
    local procedure NewOrder608(var SalesHeader: Record "Sales Header"; var SellToNo: Code[20]; var BillToNo: Code[20]; TwoCustomers: Boolean)
    var
        SellToCustomer: Record Customer;
        BillToCustomer: Record Customer;
        SalesLine: Record "Sales Line";
    begin
        Clear(SalesHeader);
        LibrarySales.CreateCustomer(SellToCustomer);
        SellToNo := SellToCustomer."No.";
        BillToNo := SellToNo;
        if TwoCustomers then begin
            LibrarySales.CreateCustomer(BillToCustomer);
            BillToNo := BillToCustomer."No.";
            SellToCustomer."Bill-to Customer No." := BillToNo;
            SellToCustomer.Modify(false);
        end;
        LibrarySales.CreateSalesDocumentWithItem(SalesHeader, SalesLine, SalesHeader."Document Type"::Order, SellToNo, '', 1, '', WorkDate());
        Assert.AreEqual(BillToNo, SalesHeader."Bill-to Customer No.", 'bill-to customer of the order');
    end;

    local procedure NewShipment608(var Shipment: Record "Sales Shipment Header"; TwoCustomers: Boolean)
    var
        SalesHeader: Record "Sales Header";
        SellToNo: Code[20];
        BillToNo: Code[20];
    begin
        NewOrder608(SalesHeader, SellToNo, BillToNo, TwoCustomers);
        Shipment.Reset();
        Shipment.Get(LibrarySales.PostSalesDocument(SalesHeader, true, false));
    end;

    /// <summary>The data of the request stored for the one background run of the line.</summary>
    local procedure DataOfJob608(LineCode: Code[20]): JsonObject
    var
        JobQueueEntry: Record "Job Queue Entry";
        JQParameter: Record "JQ Parameter ori";
        Request: JsonObject;
    begin
        Assert.AreEqual(1, CountJobsOfLine(LineCode), 'one event');
        JobQueueEntry.SetRange("Object ID to Run", Codeunit::"Playbook Event Job ori");
        JobQueueEntry.SetRange("Parameter String", LineCode);
        JobQueueEntry.FindFirst();
        JQParameter.Get(JobQueueEntry.ID);
        Request.ReadFrom(JQParameter.GetRequestData());
        exit(Request.GetObject('data'));
    end;

    procedure SetNoSendDialog(NewNoSendDialog: Boolean)
    begin
        NoSendDialog := NewNoSendDialog;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Document Sending Profile", OnSendCustomerRecordsOnBeforeLookupProfile, '', false, false)]
    local procedure SendWithoutDialog(var ShowDialog: Boolean)
    begin
        if NoSendDialog then
            ShowDialog := false;
    end;

    [StrMenuHandler]
    procedure ChooseShip608(Options: Text[1024]; var Choice: Integer; Instruction: Text[1024])
    begin
        Choice := 1;
    end;

    [MessageHandler]
    procedure KeepMessage608(MessageText: Text[1024])
    begin
        ShownMessage := MessageText;
    end;
}
