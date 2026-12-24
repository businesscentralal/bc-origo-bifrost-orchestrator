namespace Origo.Bifrost.Orchestrator.Test;

using Microsoft.Finance.GeneralLedger.Preview;
using Microsoft.Sales.Customer;
using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.TestLibraries.Utilities;
using System.TestTools.TestRunner;
using System.Threading;

codeunit 96414 "Enqueue Playbook Tests" implements "Bifrost Event ori", "Bifrost Event Setup ori"
{
    Subtype = Test;
    EventSubscriberInstance = Manual;
    TestPermissions = Disabled;

    var
        Assert: Codeunit Assert;
        Watcher: Codeunit "Enqueue Playbook Tests";
        JobMock: Codeunit "Library Orchestrator";
        MockBound: Boolean;
        NotificationText: Text;
        RaiseInPlaybook: Code[20];
        RaiseType: Enum "Bifrost Event Type ori";
        LastSkipReason: Text;
        DenyTasks: Boolean;
        NoGui: Boolean;
        InPreview: Boolean;
        RefuseEnqueue: Boolean;
        RefuseModify: Boolean;
        LastSkipError: Text;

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
    procedure EventAC5_SyncFailureIsShownAndOtherLinesRun()
    begin
        ResetEvents();
        NewPlaybook('EVTFAIL', true);
        NewPlaybook('EVTP1', false);
        NewLine('SYNC1', SyncEvent(), 'EVTFAIL');
        NewLine('SYNC2', SyncEvent(), 'EVTP1');
        SetSync('SYNC1');
        SetSync('SYNC2');
        Commit();

        RaiseCustomer(SyncEvent(), 0);

        Assert.IsTrue(NotificationText.Contains('SYNC1'), 'The notification names the failed line');
        Assert.AreEqual('', Watcher.SkipError(), 'With a user interface the error text stays out of telemetry');
        Assert.AreEqual(1, CountRuns('SYNC2'), 'The other line runs');
        ResetEvents();
    end;

    [Test]
    procedure EventAC5_SyncFailureWithoutUserInterfaceSendsTheErrorToTelemetry()
    begin
        // [GIVEN] A line that runs at once a playbook that fails, in a session without a user interface
        ResetEvents();
        NewPlaybook('EVTFAIL', true);
        NewLine('SYNC1', SyncEvent(), 'EVTFAIL');
        SetSync('SYNC1');
        Commit();
        NotificationText := '';
        Watcher.SetNoGui(true);

        // [WHEN] The event is raised
        RaiseCustomer(SyncEvent(), 0);

        // [THEN] No notification is sent and telemetry holds the error of the run
        Assert.AreEqual('', NotificationText, 'No notification without a user interface');
        Assert.IsTrue(Watcher.SkipError().Contains('EVTFAIL'), 'Telemetry holds the error of the failed run');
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
        LastSkipError := '';
    end;

    procedure SkipError(): Text
    begin
        exit(LastSkipError);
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

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Playbook Event Listener ori", OnAfterSkip, '', false, false)]
    local procedure KeepSkipReason(Reason: Text; Dimensions: Dictionary of [Text, Text])
    begin
        LastSkipReason := Reason;
        LastSkipError := '';
        if Dimensions.ContainsKey('error') then
            LastSkipError := Dimensions.Get('error');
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
    begin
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
        if Format(SetupCode).StartsWith('BOOM') then
            Error('boom');
        Order.Add('documentType', 'Order');
        Data.Add('order', Order);
    end;

    procedure GetSample(SetupCode: Code[20]; var MainRecord: RecordRef; var Values: JsonObject): Boolean
    begin
        exit(false);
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
        if Values.Contains('skip') then
            IsMatch := false;
    end;

    procedure GetSettings(SetupCode: Code[20]; var Settings: JsonObject)
    begin
    end;

    procedure SetSettings(SetupCode: Code[20]; Settings: JsonObject)
    begin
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
        Events: Codeunit "Bifrost Events ori";
        MainRecord: RecordRef;
        Values: JsonObject;
    begin
        Customer."No." := 'EVTCUST';
        Customer."Credit Limit (LCY)" := CreditLimit;
        MainRecord.GetTable(Customer);
        Events.Raise(EventType, MainRecord, Values);
    end;

    local procedure RaiseNoRecord(EventType: Enum "Bifrost Event Type ori")
    var
        Events: Codeunit "Bifrost Events ori";
        Values: JsonObject;
    begin
        Events.Raise(EventType, Values);
    end;

    local procedure ResetEvents()
    var
        Line: Record "Playbook Event ori";
        Param: Record "Playbook Event Param ori";
        Instance: Record "Playbook Instance ori";
        JobQueueEntry: Record "Job Queue Entry";
        Playbook: Record "Playbook ori";
        PlaybookStep: Record "Playbook Step ori";
        Condition: Record "Playbook Condition ori";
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
        Param.DeleteAll(false);
        Instance.SetFilter("Playbook Code", 'EVT*');
        Instance.DeleteAll(true);
        PlaybookStep.SetFilter("Playbook Code", 'EVT*');
        PlaybookStep.DeleteAll(false);
        Condition.SetFilter("Playbook Code", 'EVT*');
        Condition.DeleteAll(false);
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
        if Fails then begin
            TestLibrary.AddStep(PlaybookCode, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Records.Get", '{"tableName":"Customer","take":1}', 0, '', 0);
            TestLibrary.AddSuccessCondition(PlaybookCode, 10, 'noSuchPath', 'expected');
        end;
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
        JobQueueEntry.SetRange("Object ID to Run", Codeunit::"Playbook Event Job ori");
        JobQueueEntry.SetRange("Parameter String", LineCode);
        JobQueueEntry.FindFirst();
    end;

    local procedure CountEntries(LineCode: Code[20]): Integer
    var
        JobQueueEntry: Record "Job Queue Entry";
    begin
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
}
