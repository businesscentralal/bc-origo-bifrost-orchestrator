namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.TestLibraries.Utilities;
using System.Threading;

/// <summary>
/// Issue #107: every run type (Orchestrator.Playbook.Run, Orchestrator.Playbook.Enqueue and a scheduled
/// run) leaves the same trace on the playbook header: LastRunInstanceID, LastRunAt and LastRunStatus,
/// Running while in flight and Completed or Failed when the run ends. Each scenario runs in en-US
/// (1033) and is-IS (1039) and asserts the localized status caption.
/// </summary>
codeunit 96432 "Playbook Last Run Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;
    // Bound only by the issue #425 tests, to act inside a run.
    EventSubscriberInstance = Manual;

    var
        Assert: Codeunit "Library Assert";
        Lib: Codeunit "Playbook Test Library ori";
        RequestFormat1Tok: Label '{"playbookCode":"%1","ignoreWarnings":true}', Locked = true;
        RequestFormat2Tok: Label '{"tableName":"Playbook ori","tableView":"WHERE(Code=CONST(%1))"}', Locked = true;
        RequestFormat3Tok: Label '{"playbookCode":"%1","initialRequest":{"marker":"enqueued"}}', Locked = true;
        RequestFormat4Tok: Label '{"reportId":%1}', Locked = true;
        PlaybookCodeTok: Label 'LASTRUN-107', Locked = true;
        CompletedTxt: Label 'Completed', Locked = true;
        CompletedIsTxt: Label 'Lokið', Locked = true;
        FailedTxt: Label 'Failed', Locked = true;
        FailedIsTxt: Label 'Mistókst', Locked = true;
        PlainErrorTxt: Label 'Forced error that is not a lock error', Locked = true;
        HookAction: Option None,OverlappingRun,RecordChanged,PlainError;
        HookBeforeSteps: Boolean;
        OverlapInstanceId: Guid;

    [Test]
    procedure PlaybookRun_StampsHeader()
    begin
        VerifyRunStampsHeader(1033, CompletedTxt);
    end;

    [Test]
    procedure PlaybookRun_StampsHeader_Icelandic()
    begin
        VerifyRunStampsHeader(1039, CompletedIsTxt);
    end;

    [Test]
    procedure PlaybookEnqueue_ThenJobQueueRun_StampsHeader()
    begin
        VerifyEnqueueStampsHeader(1033, CompletedTxt);
    end;

    [Test]
    procedure PlaybookEnqueue_ThenJobQueueRun_StampsHeader_Icelandic()
    begin
        VerifyEnqueueStampsHeader(1039, CompletedIsTxt);
    end;

    [Test]
    procedure ScheduledRun_StampsHeader()
    begin
        VerifyScheduledStampsHeader(1033, CompletedTxt);
    end;

    [Test]
    procedure ScheduledRun_StampsHeader_Icelandic()
    begin
        VerifyScheduledStampsHeader(1039, CompletedIsTxt);
    end;

    [Test]
    procedure FailedRun_StampsHeaderFailed()
    begin
        VerifyFailedRunStampsHeader(1033, FailedTxt);
    end;

    [Test]
    procedure FailedRun_StampsHeaderFailed_Icelandic()
    begin
        VerifyFailedRunStampsHeader(1039, FailedIsTxt);
    end;

    /// <summary>A second run replaces the first run's instance on the header (edge case).</summary>
    [Test]
    procedure SecondRun_ReplacesTheFirst()
    var
        Playbook: Record "Playbook ori";
        FirstInstanceId: Guid;
        SecondInstanceId: Guid;
    begin
        Lib.CreatePlaybook(PlaybookCodeTok);
        Lib.AddStep(PlaybookCodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Help.Implementation.Get", HelpRequest(), 0, '', 0);

        Lib.RunPlaybook(PlaybookCodeTok, FirstInstanceId);
        Lib.RunPlaybook(PlaybookCodeTok, SecondInstanceId);

        Playbook.Get(PlaybookCodeTok);
        Assert.AreNotEqual(FirstInstanceId, SecondInstanceId, 'Two runs, two instances');
        Assert.AreEqual(SecondInstanceId, Playbook."Last Run Instance ID", 'The header points at the latest run');
        Lib.Cleanup(PlaybookCodeTok);
    end;

    /// <summary>A playbook without steps still stamps its header (edge case).</summary>
    [Test]
    procedure EmptyPlaybook_StampsHeaderCompleted()
    var
        Playbook: Record "Playbook ori";
        InstanceId: Guid;
    begin
        Lib.CreatePlaybook(PlaybookCodeTok);

        Lib.RunPlaybook(PlaybookCodeTok, InstanceId);

        Playbook.Get(PlaybookCodeTok);
        Assert.AreEqual(InstanceId, Playbook."Last Run Instance ID", 'Instance on the header');
        Assert.AreEqual(Playbook."Last Run Status"::Completed, Playbook."Last Run Status", 'Completed');
        Lib.Cleanup(PlaybookCodeTok);
    end;

    /// <summary>
    /// While a run is in flight the header says Running and points at that instance, so a run that is
    /// abandoned mid-flight never leaves the previous run's Completed behind (AC2). A step reads the header
    /// through Data.Records.Get while the run is still going.
    /// </summary>
    [Test]
    procedure HeaderIsRunningWhileTheRunIsInFlight()
    var
        Playbook: Record "Playbook ori";
        StepLog: Record "Playbook Step Log ori";
        InstanceId: Guid;
        PreviousInstanceId: Guid;
        Response: Text;
    begin
        // [GIVEN] A playbook whose header still shows an earlier, completed run, and whose only step reads that header
        Lib.CreatePlaybook(PlaybookCodeTok);
        Lib.AddStep(PlaybookCodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Records.Get",
            StrSubstNo(RequestFormat2Tok, PlaybookCodeTok), 0, '', 0);
        PreviousInstanceId := CreateGuid();
        Playbook.Get(PlaybookCodeTok);
        Playbook."Last Run Status" := Playbook."Last Run Status"::Completed;
        Playbook."Last Run Instance ID" := PreviousInstanceId;
        Playbook.Modify();
        // [WHEN] It runs; the step reads the header mid-run
        Lib.RunPlaybook(PlaybookCodeTok, InstanceId);
        // [THEN] The step saw Running and its own instance, not the earlier Completed
        StepLog.Get(InstanceId, 10, 0);
        Response := StepLog.GetResponseReceived();
        Assert.IsTrue(Response.Contains(RunningStatusCaption()), 'The header reads Running in flight: ' + Response);
        Assert.IsFalse(Response.ToLower().Contains(Format(PreviousInstanceId, 0, 4).ToLower()), 'The earlier instance is gone from the header');
        Assert.IsTrue(Response.ToLower().Contains(Format(InstanceId, 0, 4).ToLower()), 'The header points at the run in flight');
        // [THEN] After the run the header says Completed
        Playbook.Get(PlaybookCodeTok);
        Assert.AreEqual(Playbook."Last Run Status"::Completed, Playbook."Last Run Status", 'Completed after the run');
        Lib.Cleanup(PlaybookCodeTok);
    end;

    [Test]
    procedure Overlap_OlderRunFinishingLastKeepsTheNewestStartedRun()
    var
        Older: Record "Playbook Instance ori";
        Newer: Record "Playbook Instance ori";
        Hooks: Codeunit "Playbook Last Run Tests";
        InstanceId: Guid;
    begin
        // [SCENARIO] #425 AC2: run A starts first and finishes after run B; the header shows B
        CreateHelpPlaybook();
        Hooks.SetHook(HookAction::OverlappingRun, false);
        BindSubscription(Hooks);
        Lib.RunPlaybook(PlaybookCodeTok, InstanceId);
        UnbindSubscription(Hooks);

        Older.Get(InstanceId);
        Newer.Get(Hooks.GetOverlapInstanceId());
        Assert.AreEqual(Older.Status::Completed, Older.Status, 'The older run completed');
        Assert.AreEqual(Newer.Status::Completed, Newer.Status, 'The newer run completed');
        Assert.IsTrue(Older."Completed At" >= Newer."Completed At", 'The older run finished last');
        AssertHeaderIsOf(Newer.ID, Newer.Status::Completed, Newer."Completed At");
        Lib.Cleanup(PlaybookCodeTok);
    end;

    [Test]
    procedure Stamp_NewestRunningRunShowsItsStart()
    var
        StartedAt: DateTime;
        NewestId: Guid;
    begin
        // [SCENARIO] #425 AC2: the newest started run is still Running: Last Run At is its start
        Lib.CreatePlaybook(PlaybookCodeTok);
        StartedAt := CurrentDateTime();
        InsertInstance(CreateGuid(), "Playbook Inst. Status ori"::Completed, StartedAt - 60000, StartedAt + 60000);
        NewestId := CreateGuid();
        InsertInstance(NewestId, "Playbook Inst. Status ori"::Running, StartedAt, 0DT);

        StampHeader();

        AssertHeaderIsOf(NewestId, "Playbook Inst. Status ori"::Running, StartedAt);
        Lib.Cleanup(PlaybookCodeTok);
    end;

    [Test]
    procedure Stamp_TieOnStartTakesTheHighestIdAlsoWhenFailed()
    var
        StartedAt: DateTime;
        LowId: Guid;
        HighId: Guid;
    begin
        // [SCENARIO] #425 AC2: equal Started At is settled by the highest ID, in any status
        Lib.CreatePlaybook(PlaybookCodeTok);
        StartedAt := CurrentDateTime();
        Evaluate(LowId, '{42500000-0000-0000-0000-000000000001}');
        Evaluate(HighId, '{42500000-0000-0000-0000-000000000002}');
        InsertInstance(HighId, "Playbook Inst. Status ori"::Failed, StartedAt, StartedAt + 1000);
        InsertInstance(LowId, "Playbook Inst. Status ori"::Completed, StartedAt, StartedAt + 2000);

        StampHeader();

        AssertHeaderIsOf(HighId, "Playbook Inst. Status ori"::Failed, StartedAt + 1000);
        Lib.Cleanup(PlaybookCodeTok);
    end;

    [Test]
    procedure Stamp_PlaybookWithoutRunsKeepsEmptyHeader()
    var
        Playbook: Record "Playbook ori";
    begin
        // [SCENARIO] #425 AC2: no runs, so the header keeps its empty defaults
        Lib.CreatePlaybook(PlaybookCodeTok);

        StampHeader();

        Playbook.Get(PlaybookCodeTok);
        Assert.IsTrue(IsNullGuid(Playbook."Last Run Instance ID"), 'No instance');
        Assert.AreEqual(0DT, Playbook."Last Run At", 'No time');
        Lib.Cleanup(PlaybookCodeTok);
    end;

    [Test]
    procedure CloseAbandoned_KeepsTheNewestRunOnTheHeader()
    var
        Instance: Record "Playbook Instance ori";
        LogMgt: Codeunit "Playbook Log Mgt ori";
        Now: DateTime;
        NewestId: Guid;
    begin
        // [SCENARIO] #425: closing an older abandoned run does not move the header to it
        Lib.CreatePlaybook(PlaybookCodeTok);
        Now := CurrentDateTime();
        InsertInstance(CreateGuid(), "Playbook Inst. Status ori"::Running, Now - 30 * 3600000L, 0DT);
        NewestId := CreateGuid();
        InsertInstance(NewestId, "Playbook Inst. Status ori"::Completed, Now - 60000, Now);
        Instance.SetRange("Playbook Code", PlaybookCodeTok);

        Assert.AreEqual(1, LogMgt.CloseAbandonedInstances(Instance, 24), 'One run closed');

        AssertHeaderIsOf(NewestId, "Playbook Inst. Status ori"::Completed, Now);
        Lib.Cleanup(PlaybookCodeTok);
    end;

    [Test]
    procedure LockErrorBeforeFirstStep_AnswersWithTheInstance()
    begin
        VerifyLockErrorAnswer(1033, true);
    end;

    [Test]
    procedure LockErrorBeforeFirstStep_AnswersWithTheInstance_Icelandic()
    begin
        VerifyLockErrorAnswer(1039, true);
    end;

    [Test]
    procedure LockErrorAfterAStep_SaysAStepWasExecuted()
    begin
        VerifyLockErrorAnswer(1033, false);
    end;

    [Test]
    procedure LockErrorAfterAStep_SaysAStepWasExecuted_Icelandic()
    begin
        VerifyLockErrorAnswer(1039, false);
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure LockError_WithPlaybookPermissionSet_AnswersWithTheInstance()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Playbook Msg Handler ori";
        Hooks: Codeunit "Playbook Last Run Tests";
        LowerPermissions: Codeunit "Library - Lower Permissions";
    begin
        // [SCENARIO] #425 AC3: the playbook administrator set is enough for the failed-run answer
        LowerPermissions.StartLoggingNAVPermissions();
        CreateHelpPlaybook();
        CreateArgument(TempArgument, StrSubstNo(RequestFormat1Tok, PlaybookCodeTok));
        LowerPermissions.SetExactPermissionSet('BIFROST PlaybAdm ori');
        LowerPermissions.AddPermissionSet('BIFROST API ori');
        LowerPermissions.AddPermissionSet('LOGIN');
        Hooks.SetHook(HookAction::RecordChanged, false);
        BindSubscription(Hooks);

        Handler.ExecuteRun(TempArgument);

        UnbindSubscription(Hooks);
        Assert.AreEqual('Error', GetText(TempArgument.GetResponseJson(), 'status'), 'status');
        Assert.AreEqual('Failed', GetText(TempArgument.GetResponseJson(), 'playbookStatus'), 'playbookStatus');
        LowerPermissions.SetOutsideO365Scope();
        LowerPermissions.StopLoggingNAVPermissions();
        Lib.Cleanup(PlaybookCodeTok);
    end;

    [Test]
    procedure OtherErrorOutsideAStep_IsRaisedAsBefore()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Playbook Msg Handler ori";
        Hooks: Codeunit "Playbook Last Run Tests";
    begin
        // [SCENARIO] #425 AC3: an error that is not a lock error gives no lock answer
        CreateHelpPlaybook();
        CreateArgument(TempArgument, StrSubstNo(RequestFormat1Tok, PlaybookCodeTok));
        Commit();
        Hooks.SetHook(HookAction::PlainError, true);
        BindSubscription(Hooks);

        asserterror Handler.ExecuteRun(TempArgument);

        Assert.ExpectedError(PlainErrorTxt);
        UnbindSubscription(Hooks);
        Lib.Cleanup(PlaybookCodeTok);
    end;

    [Test]
    procedure LockErrorCodes_AreRecognisedByCode()
    var
        RunScope: Codeunit "Playbook Run Scope ori";
    begin
        // [SCENARIO] #425 AC3: the three lock codes of BC 29, and no others
        Assert.IsTrue(RunScope.IsLockErrorCode('NDBCS:Deadlock'), 'deadlock');
        Assert.IsTrue(RunScope.IsLockErrorCode('NDBCS:LockTimeout'), 'lock timeout');
        Assert.IsTrue(RunScope.IsLockErrorCode('DB:RecordChanged'), 'record changed');
        Assert.IsFalse(RunScope.IsLockErrorCode('Dialog'), 'an Error call');
        Assert.IsFalse(RunScope.IsLockErrorCode('DB:RecordNotFound'), 'a missing record');
        Assert.IsFalse(RunScope.IsLockErrorCode(''), 'empty');
    end;

    /// <summary>Sets what the bound instance does inside the next run.</summary>
    procedure SetHook(NewAction: Option None,OverlappingRun,RecordChanged,PlainError; NewBeforeSteps: Boolean)
    begin
        HookAction := NewAction;
        HookBeforeSteps := NewBeforeSteps;
    end;

    /// <summary>The instance of the run that the hook started.</summary>
    procedure GetOverlapInstanceId(): Guid
    begin
        exit(OverlapInstanceId);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Playbook Runner ori", OnAfterInstanceSaved, '', false, false)]
    local procedure ActBeforeSteps(PlaybookCode: Code[20])
    begin
        if HookBeforeSteps then
            Act(PlaybookCode);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Playbook Runner ori", OnBeforeCompleteRun, '', false, false)]
    local procedure ActAfterSteps(PlaybookCode: Code[20])
    begin
        if not HookBeforeSteps then
            Act(PlaybookCode);
    end;

    local procedure Act(PlaybookCode: Code[20])
    var
        First: Record "Playbook ori";
        Second: Record "Playbook ori";
        Runner: Codeunit "Playbook Runner ori";
        InitialRequest: BigText;
        FinalResponse: BigText;
        CurrentAction: Option None,OverlappingRun,RecordChanged,PlainError;
    begin
        CurrentAction := HookAction;
        // Once: the run that the hook starts, and the retried header stamp, must not act again.
        HookAction := HookAction::None;
        case CurrentAction of
            CurrentAction::OverlappingRun:
                begin
                    // Another session would not see this one's open transaction.
                    Commit();
                    Sleep(50);
                    Runner.Run(PlaybookCode, InitialRequest, FinalResponse, OverlapInstanceId);
                    Sleep(50);
                end;
            CurrentAction::RecordChanged:
                begin
                    // A real "changed by another user" error: the second copy is stale.
                    First.Get(PlaybookCode);
                    Second.Get(PlaybookCode);
                    First.Description := 'First writer';
                    First.Modify();
                    Second.Description := 'Stale writer';
                    Second.Modify();
                end;
            CurrentAction::PlainError:
                Error(PlainErrorTxt);
        end;
    end;

    local procedure VerifyLockErrorAnswer(LanguageId: Integer; BeforeSteps: Boolean)
    var
        TempArgument: Record "Message Argument ori" temporary;
        Instance: Record "Playbook Instance ori";
        Handler: Codeunit "Playbook Msg Handler ori";
        Hooks: Codeunit "Playbook Last Run Tests";
        ResponseJson: JsonObject;
        Token: JsonToken;
        InstanceId: Guid;
        PreviousLanguage: Integer;
    begin
        // [SCENARIO] #425 AC3: a lock error outside a step is answered with the instance and whether a step ran
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        CreateHelpPlaybook();
        CreateArgument(TempArgument, StrSubstNo(RequestFormat1Tok, PlaybookCodeTok));
        Commit();
        Hooks.SetHook(HookAction::RecordChanged, BeforeSteps);
        BindSubscription(Hooks);

        Handler.ExecuteRun(TempArgument);

        UnbindSubscription(Hooks);
        ResponseJson := TempArgument.GetResponseJson();
        Assert.AreEqual('Error', GetText(ResponseJson, 'status'), 'status');
        Assert.AreNotEqual('', GetText(ResponseJson, 'error'), 'error text');
        Assert.AreEqual(PlaybookCodeTok, GetText(ResponseJson, 'playbookCode'), 'playbookCode');
        Assert.AreEqual('Failed', GetText(ResponseJson, 'playbookStatus'), 'playbookStatus');
        ResponseJson.Get('anyStepExecuted', Token);
        Assert.AreEqual(not BeforeSteps, Token.AsValue().AsBoolean(), 'anyStepExecuted');
        Evaluate(InstanceId, GetText(ResponseJson, 'instanceId'));
        Instance.Get(InstanceId);
        Assert.AreEqual(Instance.Status::Failed, Instance.Status, 'The instance is closed');
        Assert.AreEqual(GetText(ResponseJson, 'error'), Instance."Error Text", 'The instance has the error');
        AssertHeaderIsOf(InstanceId, Instance.Status::Failed, Instance."Completed At");
        Lib.Cleanup(PlaybookCodeTok);
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure CreateHelpPlaybook()
    begin
        Lib.CreatePlaybook(PlaybookCodeTok);
        Lib.AddStep(PlaybookCodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Help.Implementation.Get", HelpRequest(), 0, '', 0);
    end;

    local procedure InsertInstance(Id: Guid; Status: Enum "Playbook Inst. Status ori"; StartedAt: DateTime; CompletedAt: DateTime)
    var
        Instance: Record "Playbook Instance ori";
    begin
        Instance.Init();
        Instance.ID := Id;
        Instance."Playbook Code" := PlaybookCodeTok;
        Instance.Status := Status;
        Instance."Started At" := StartedAt;
        Instance."Completed At" := CompletedAt;
        Instance.Insert();
    end;

    local procedure StampHeader()
    var
        HeaderStamp: Codeunit "Playbook Header Stamp ori";
    begin
        HeaderStamp.Stamp(PlaybookCodeTok);
    end;

    local procedure AssertHeaderIsOf(InstanceId: Guid; Status: Enum "Playbook Inst. Status ori"; RunAt: DateTime)
    var
        Playbook: Record "Playbook ori";
    begin
        Playbook.Get(PlaybookCodeTok);
        Assert.AreEqual(InstanceId, Playbook."Last Run Instance ID", 'Instance on the header');
        Assert.AreEqual(Status, Playbook."Last Run Status", 'Status on the header');
        Assert.AreEqual(RunAt, Playbook."Last Run At", 'Time on the header');
    end;

    local procedure GetText(Json: JsonObject; PropertyName: Text): Text
    var
        Token: JsonToken;
    begin
        Assert.IsTrue(Json.Get(PropertyName, Token), 'Missing property ' + PropertyName);
        exit(Token.AsValue().AsText());
    end;

    local procedure RunningStatusCaption(): Text
    var
        Playbook: Record "Playbook ori";
        PlaybookRef: RecordRef;
        StatusField: FieldRef;
        Index: Integer;
    begin
        PlaybookRef.GetTable(Playbook);
        StatusField := PlaybookRef.Field(Playbook.FieldNo("Last Run Status"));
        for Index := 1 to StatusField.EnumValueCount() do
            if StatusField.GetEnumValueOrdinal(Index) = "Playbook Inst. Status ori"::Running.AsInteger() then
                exit(StatusField.GetEnumValueCaption(Index));
    end;

    local procedure VerifyRunStampsHeader(LanguageId: Integer; ExpectedCaption: Text)
    var
        Playbook: Record "Playbook ori";
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Playbook Msg Handler ori";
        ResponseJson: JsonObject;
        Token: JsonToken;
        StartedAt: DateTime;
        PreviousLanguage: Integer;
    begin
        // [SCENARIO] Orchestrator.Playbook.Run leaves instance, status and time on the header
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        Lib.CreatePlaybook(PlaybookCodeTok);
        Lib.AddStep(PlaybookCodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Help.Implementation.Get", HelpRequest(), 0, '', 0);
        Commit();
        CreateArgument(TempArgument, StrSubstNo(RequestFormat1Tok, PlaybookCodeTok));
        StartedAt := CurrentDateTime();

        Handler.ExecuteRun(TempArgument);

        ResponseJson := TempArgument.GetResponseJson();
        ResponseJson.Get('instanceId', Token);
        Playbook.Get(PlaybookCodeTok);
        AssertHeader(Playbook, Token.AsValue().AsText(), StartedAt, ExpectedCaption);
        Lib.Cleanup(PlaybookCodeTok);
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure VerifyEnqueueStampsHeader(LanguageId: Integer; ExpectedCaption: Text)
    var
        Playbook: Record "Playbook ori";
        JQEntry: Record "Job Queue Entry";
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Playbook Msg Handler ori";
        LibraryOrchestrator: Codeunit "Library Orchestrator";
        ResponseJson: JsonObject;
        Token: JsonToken;
        StartedAt: DateTime;
        PreviousLanguage: Integer;
    begin
        // [SCENARIO] Orchestrator.Playbook.Enqueue followed by the Job Queue run leaves the same trace
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        Lib.CreatePlaybook(PlaybookCodeTok);
        Lib.AddStep(PlaybookCodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Help.Implementation.Get", HelpRequest(), 0, '', 0);
        Commit();
        CreateArgument(TempArgument, StrSubstNo(RequestFormat3Tok, PlaybookCodeTok));

        // [GIVEN] The playbook is enqueued (the enqueue itself is intercepted; no real job is scheduled)
        LibraryOrchestrator.SetDoNotHandleCodeunitJobQueueEnqueueEvent(true);
        BindSubscription(LibraryOrchestrator);
        Handler.ExecuteEnqueue(TempArgument);
        UnbindSubscription(LibraryOrchestrator);
        ResponseJson := TempArgument.GetResponseJson();
        Assert.IsTrue(ResponseJson.Get('jobQueueEntryId', Token), 'The enqueue answers with the Job Queue Entry');
        Playbook.Get(PlaybookCodeTok);
        JQEntry.SetRange("Record ID to Process", Playbook.RecordId());
        JQEntry.FindFirst();
        Commit();
        StartedAt := CurrentDateTime();

        // [WHEN] The Job Queue fires the dispatcher for that entry
        Codeunit.Run(Codeunit::"Playbook JQ Dispatcher ori", JQEntry);

        // [THEN] The header points at the instance of that run
        Playbook.Get(PlaybookCodeTok);
        AssertHeader(Playbook, Format(Playbook."Last Run Instance ID", 0, 4), StartedAt, ExpectedCaption);
        AssertInstanceOfPlaybook(Playbook);
        JQEntry.Delete(true);
        Lib.Cleanup(PlaybookCodeTok);
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure VerifyScheduledStampsHeader(LanguageId: Integer; ExpectedCaption: Text)
    var
        Playbook: Record "Playbook ori";
        JQEntry: Record "Job Queue Entry";
        StartedAt: DateTime;
        PreviousLanguage: Integer;
    begin
        // [SCENARIO] A scheduled run (the Job Queue entry of the orchestrator entry, with no parameter row) leaves the same trace
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        Lib.CreatePlaybook(PlaybookCodeTok);
        Lib.AddStep(PlaybookCodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Help.Implementation.Get", HelpRequest(), 0, '', 0);
        Playbook.Get(PlaybookCodeTok);
        JQEntry.Init();
        JQEntry.ID := CreateGuid();
        JQEntry."Object Type to Run" := JQEntry."Object Type to Run"::Codeunit;
        JQEntry."Object ID to Run" := Codeunit::"Playbook JQ Dispatcher ori";
        JQEntry."Record ID to Process" := Playbook.RecordId();
        Commit();
        StartedAt := CurrentDateTime();

        Codeunit.Run(Codeunit::"Playbook JQ Dispatcher ori", JQEntry);

        Playbook.Get(PlaybookCodeTok);
        AssertHeader(Playbook, Format(Playbook."Last Run Instance ID", 0, 4), StartedAt, ExpectedCaption);
        AssertInstanceOfPlaybook(Playbook);
        Lib.Cleanup(PlaybookCodeTok);
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure VerifyFailedRunStampsHeader(LanguageId: Integer; ExpectedCaption: Text)
    var
        Playbook: Record "Playbook ori";
        Instance: Record "Playbook Instance ori";
        InstanceId: Guid;
        StartedAt: DateTime;
        PreviousLanguage: Integer;
    begin
        // [SCENARIO] A run that fails leaves Failed on the header
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        Lib.CreatePlaybook(PlaybookCodeTok);
        Lib.AddStep(PlaybookCodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.Report.Run",
            StrSubstNo(RequestFormat4Tok, Report::"Test Failing Report"), 0, '', 0);
        Lib.AddSuccessCondition(PlaybookCodeTok, 10, 'status', 'Success');
        StartedAt := CurrentDateTime();

        Lib.RunPlaybook(PlaybookCodeTok, InstanceId);

        Instance.Get(InstanceId);
        Assert.AreEqual(Instance.Status::Failed, Instance.Status, 'The run failed');
        Playbook.Get(PlaybookCodeTok);
        Assert.AreEqual(InstanceId, Playbook."Last Run Instance ID", 'Instance on the header');
        Assert.AreEqual(Playbook."Last Run Status"::Failed, Playbook."Last Run Status", 'Failed on the header');
        Assert.AreEqual(ExpectedCaption, Format(Playbook."Last Run Status"), 'Localized caption');
        Assert.IsTrue(Playbook."Last Run At" >= StartedAt - 1000, 'Last Run At is set');
        Lib.Cleanup(PlaybookCodeTok);
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure AssertHeader(Playbook: Record "Playbook ori"; ExpectedInstanceId: Text; StartedAt: DateTime; ExpectedCaption: Text)
    var
        Instance: Record "Playbook Instance ori";
    begin
        Assert.AreEqual(ExpectedInstanceId.ToLower(), Format(Playbook."Last Run Instance ID", 0, 4).ToLower(), 'LastRunInstanceID points at the run');
        Assert.AreEqual(Playbook."Last Run Status"::Completed, Playbook."Last Run Status", 'LastRunStatus is the instance status');
        Assert.AreEqual(ExpectedCaption, Format(Playbook."Last Run Status"), 'LastRunStatus caption is localized');
        Assert.IsTrue(Playbook."Last Run At" >= StartedAt - 1000, 'LastRunAt is set by the run');
        Instance.Get(Playbook."Last Run Instance ID");
        Assert.AreEqual(Instance.Status, Playbook."Last Run Status", 'Header and instance agree');
    end;

    local procedure AssertInstanceOfPlaybook(Playbook: Record "Playbook ori")
    var
        Instance: Record "Playbook Instance ori";
    begin
        Instance.Get(Playbook."Last Run Instance ID");
        Assert.AreEqual(Playbook.Code, Instance."Playbook Code", 'The instance belongs to the playbook');
    end;

    local procedure CreateArgument(var TempArgument: Record "Message Argument ori" temporary; RequestJsonText: Text)
    var
        RequestJson: JsonObject;
    begin
        TempArgument.Init();
        TempArgument.Insert();
        RequestJson.ReadFrom(RequestJsonText);
        TempArgument.SetRequestJson(RequestJson);
    end;

    local procedure HelpRequest(): Text
    begin
        exit('{"messageTypes":["Orchestrator.Playbook.Schedule"],"chapters":["parameters"]}');
    end;
}
