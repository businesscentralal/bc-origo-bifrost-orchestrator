namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.DataAdministration;
using System.Security.AccessControl;
using System.Threading;
using System.Utilities;

/// <summary>Issue 426: public-dispatch regressions for foreground and queued playbook languages.</summary>
codeunit 96407 "Playbook Language Tests ori"
{
    Subtype = Test;
    RequiredTestIsolation = Disabled;
    TestPermissions = Disabled;

    var
        Assert: Codeunit Assert;
        Library: Codeunit "Playbook Test Library ori";
        Dispatch: Codeunit "Orch Dispatch Helper ori";

    [Test]
    procedure AC1AC3_RunUsesBothCallerLanguages()
    var
        Playbook: Record "Playbook ori";
        EnglishResponse: Text;
        IcelandicResponse: Text;
    begin
        CreatePlaybook(Playbook, false);
        EnglishResponse := RunAndRead(Playbook, 1033);
        IcelandicResponse := RunAndRead(Playbook, 1039);
        Assert.AreNotEqual(EnglishResponse, IcelandicResponse, 'A step returns different translated catalogue text');
        Library.Cleanup(Playbook.Code);
    end;

    [Test]
    procedure AC1_GroupedStepsUseCallerLanguage()
    var
        Playbook: Record "Playbook ori";
    begin
        CreatePlaybook(Playbook, true);
        RunAndRead(Playbook, 1033);
        RunAndRead(Playbook, 1039);
        Library.Cleanup(Playbook.Code);
    end;

    [Test]
    procedure AC1_EnqueuePreservesLanguageWithoutInitialRequest()
    begin
        VerifyEnqueued(1033, false, false);
        VerifyEnqueued(1039, false, false);
    end;

    [Test]
    procedure AC1_EnqueuePreservesLanguageWithInitialRequest()
    begin
        VerifyEnqueued(1033, true, false);
        VerifyEnqueued(1039, true, false);
    end;

    [Test]
    procedure AC2_LegacyQueuedRunUsesJobSessionLanguage()
    begin
        VerifyEnqueued(1033, false, true);
        VerifyEnqueued(1039, false, true);
    end;

    [Test]
    procedure AC2_RecurringRunUsesJobSessionLanguage()
    var
        Playbook: Record "Playbook ori";
        Job: Record "Job Queue Entry";
        PreviousLanguageId: Integer;
    begin
        CreatePlaybook(Playbook, false);
        Job.Init();
        Job.ID := CreateGuid();
        Job."Record ID to Process" := Playbook.RecordId();
        PreviousLanguageId := GlobalLanguage();
        GlobalLanguage(1039);
        Codeunit.Run(Codeunit::"Playbook JQ Dispatcher ori", Job);
        GlobalLanguage(PreviousLanguageId);
        Playbook.Get(Playbook.Code);
        AssertStepLanguage(Playbook."Last Run Instance ID", 1039);
        Library.Cleanup(Playbook.Code);
    end;

    [Test]
    procedure AC1_RunRefusalIsTranslatedAndCreatesNoInstance()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Instance: Record "Playbook Instance ori";
        Playbook: Record "Playbook ori";
        Condition: Record "Playbook Condition ori";
        Request: JsonObject;
        EnglishResponse: Text;
        IcelandicResponse: Text;
    begin
        CreatePlaybook(Playbook, false);
        Condition.SetRange("Playbook Code", Playbook.Code);
        Condition.DeleteAll(true);
        Commit();
        Request.Add('playbookCode', Playbook.Code);
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
        Dispatch.ExecuteInLanguage("Message Type ori"::"Orchestrator.Playbook.Run", TempArgument, 1033);
        EnglishResponse := TempArgument.GetResponseText();
        Dispatch.ExecuteInLanguage("Message Type ori"::"Orchestrator.Playbook.Run", TempArgument, 1039);
        IcelandicResponse := TempArgument.GetResponseText();
        Assert.AreNotEqual(EnglishResponse, IcelandicResponse, 'Refusal text follows each caller');
        Assert.IsTrue(EnglishResponse.Contains('PreconditionFailed'), 'English refusal code');
        Assert.IsTrue(IcelandicResponse.Contains('PreconditionFailed'), 'Icelandic refusal code');
        Instance.SetRange("Playbook Code", CopyStr(Request.GetText('playbookCode'), 1, 20));
        Assert.RecordIsEmpty(Instance);
        TempArgument.Delete();
        Library.Cleanup(Playbook.Code);
    end;

    [Test]
    procedure AC1_RunUsesRestrictedPlaybookRole()
    var
        Playbook: Record "Playbook ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
    begin
        CreatePlaybook(Playbook, false);
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetO365Basic();
        LowerPermissions.AddPermissionSet('BIFROST API ori');
        LowerPermissions.AddPermissionSet('BIFROST Orchestr ori');
        LowerPermissions.AddPermissionSet('BIFROST PlaybAdm ori');
        RunAndRead(Playbook, 1033);
        RunAndRead(Playbook, 1039);
        LowerPermissions.SetOutsideO365Scope();
        LowerPermissions.StopLoggingNAVPermissions();
        Library.Cleanup(Playbook.Code);
    end;

    [Test]
    procedure AC1_QueuedErrorRestoresSessionLanguage()
    var
        Playbook: Record "Playbook ori";
        Step: Record "Playbook Step ori";
        Job: Record "Job Queue Entry";
        EnqueueLibrary: Codeunit "Library Orchestrator";
        PreviousLanguageId: Integer;
        JobId: Guid;
    begin
        CreatePlaybook(Playbook, false);
        Step.Get(Playbook.Code, 10);
        Step.Description := 'X426 invalid JSON fixture';
        Step.SetRequestTemplate('{');
        Step.Modify();
        PreviousLanguageId := GlobalLanguage();
        GlobalLanguage(1039);
        EnqueueLibrary.SetDoNotHandleCodeunitJobQueueEnqueueEvent(true);
        BindSubscription(EnqueueLibrary);
        JobId := Playbook.EnqueuePlaybook('');
        UnbindSubscription(EnqueueLibrary);
        GlobalLanguage(1033);
        Job.Get(JobId);
        Commit();
        asserterror Codeunit.Run(Codeunit::"Playbook JQ Dispatcher ori", Job);
        Assert.AreEqual(1033, GlobalLanguage(), 'An error restores the background language');
        Assert.IsTrue(GetLastErrorText() <> '', 'The original execution error is propagated');
        GlobalLanguage(PreviousLanguageId);
        Job.Delete(true);
        Library.Cleanup(Playbook.Code);
    end;

    local procedure CreatePlaybook(var Playbook: Record "Playbook ori"; Grouped: Boolean)
    var
        Step: Record "Playbook Step ori";
    begin
        Playbook.Code := CopyStr('X' + DelChr(Format(CreateGuid(), 0, 4), '=', '-'), 1, 20);
        Library.CreatePlaybook(Playbook.Code);
        Playbook.Get(Playbook.Code);
        Playbook.Modify();
        Library.AddStep(Playbook.Code, 10, "Playbook Step Type ori"::Action,
            "Message Type ori"::"Help.Implementation.Get", SummaryRequest(), 0, '', 0);
        Library.AddSuccessCondition(Playbook.Code, 10, 'status', 'Success');
        if Grouped then begin
            Library.AddStep(Playbook.Code, 20, "Playbook Step Type ori"::Action,
                "Message Type ori"::"Help.Implementation.Get", SummaryRequest(), 0, '', 0);
            Library.AddSuccessCondition(Playbook.Code, 20, 'status', 'Success');
            Step.Get(Playbook.Code, 10);
            Step."Next Step No. (Success)" := 0;
            Step."Next Step No. (Failure)" := 0;
            Step."Commit After Step" := false;
            Step.Modify();
        end;
        Commit();
    end;

    local procedure RunAndRead(Playbook: Record "Playbook ori"; LanguageId: Integer): Text
    var
        TempArgument: Record "Message Argument ori" temporary;
        StepLog: Record "Playbook Step Log ori";
        Request: JsonObject;
        Response: JsonObject;
        InstanceId: Guid;
        PreviousLanguageId: Integer;
    begin
        Request.Add('playbookCode', Playbook.Code);
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
        PreviousLanguageId := GlobalLanguage();
        Dispatch.ExecuteInLanguage("Message Type ori"::"Orchestrator.Playbook.Run", TempArgument, LanguageId);
        Assert.AreEqual(PreviousLanguageId, GlobalLanguage(), 'Run restores the caller session language');
        Response := TempArgument.GetResponseJson();
        Assert.AreEqual('Success', Response.GetText('status'), TempArgument.GetResponseText());
        Assert.AreEqual('Completed', Response.GetText('playbookStatus'), 'The playbook completes');
        Evaluate(InstanceId, Response.GetText('instanceId'));
        AssertStepLanguage(InstanceId, LanguageId);
        StepLog.Get(InstanceId, 10, 0);
        TempArgument.Delete();
        exit(StepLog.GetResponseReceived());
    end;

    local procedure VerifyEnqueued(LanguageId: Integer; WithInitialRequest: Boolean; Legacy: Boolean)
    var
        Playbook: Record "Playbook ori";
        Job: Record "Job Queue Entry";
        Parameter: Record "JQ Parameter ori";
        TempArgument: Record "Message Argument ori" temporary;
        EnqueueLibrary: Codeunit "Library Orchestrator";
        Request: JsonObject;
        InitialRequest: JsonObject;
        Response: JsonObject;
        JobId: Guid;
        PreviousLanguageId: Integer;
    begin
        CreatePlaybook(Playbook, false);
        Request.Add('playbookCode', Playbook.Code);
        if WithInitialRequest then begin
            InitialRequest.Add('marker', 'X426');
            Request.Add('initialRequest', InitialRequest);
        end;
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
        EnqueueLibrary.SetDoNotHandleCodeunitJobQueueEnqueueEvent(true);
        BindSubscription(EnqueueLibrary);
        Dispatch.ExecuteInLanguage("Message Type ori"::"Orchestrator.Playbook.Enqueue", TempArgument, LanguageId);
        UnbindSubscription(EnqueueLibrary);
        Response := TempArgument.GetResponseJson();
        Assert.AreEqual('Success', Response.GetText('status'), TempArgument.GetResponseText());
        Evaluate(JobId, Response.GetText('jobQueueEntryId'));
        Parameter.Get(JobId);
        Assert.AreEqual(LanguageId, Parameter."Language ID", 'Enqueue stores the caller LCID');
        if Legacy then begin
            Parameter."Language ID" := 0;
            Parameter.Modify();
        end;
        Job.Get(JobId);
        Commit();
        PreviousLanguageId := GlobalLanguage();
        if Legacy then
            GlobalLanguage(LanguageId)
        else
            if LanguageId = 1033 then
                GlobalLanguage(1039)
            else
                GlobalLanguage(1033);
        Codeunit.Run(Codeunit::"Playbook JQ Dispatcher ori", Job);
        if Legacy then
            Assert.AreEqual(LanguageId, GlobalLanguage(), 'Legacy job preserves its session language')
        else
            Assert.AreNotEqual(LanguageId, GlobalLanguage(), 'Queued job restores its different session language');
        GlobalLanguage(PreviousLanguageId);
        Playbook.Get(Playbook.Code);
        AssertStepLanguage(Playbook."Last Run Instance ID", LanguageId);
        Job.Delete(true);
        TempArgument.Delete();
        Library.Cleanup(Playbook.Code);
    end;

    local procedure AssertStepLanguage(InstanceId: Guid; LanguageId: Integer)
    var
        StepLog: Record "Playbook Step Log ori";
        TempArgument: Record "Message Argument ori" temporary;
        Request: JsonObject;
        DirectResponse: Text;
    begin
        Request.ReadFrom(SummaryRequest());
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
        Dispatch.ExecuteInLanguage("Message Type ori"::"Help.Implementation.Get", TempArgument, LanguageId);
        DirectResponse := TempArgument.GetResponseText();
        Assert.IsTrue(DirectResponse.Contains('Orchestrator.Playbook.Run'), 'Direct catalogue response names the message type');
        StepLog.SetRange("Instance ID", InstanceId);
        Assert.IsTrue(StepLog.FindSet(), 'The run logged at least one step');
        repeat
            Assert.AreEqual(DirectResponse, StepLog.GetResponseReceived(), 'Every step matches the directly dispatched language-dependent catalogue response');
        until StepLog.Next() = 0;
        TempArgument.Delete();
    end;

    /// <summary>#543 AC2: start a prepared confirmation using only Foundation and the full Orchestrator role.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Confirm543_AC2_Start()
    begin
        ExerciseFullRole543('start');
    end;

    /// <summary>#543 AC2: inspect the title and file through the card and GetRun, and see the own cue.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Confirm543_AC2_Inspect()
    begin
        ExerciseFullRole543('inspect');
    end;

    /// <summary>#543 AC2: confirm the starter's prepared run from its card.</summary>
    [Test]
    [HandlerFunctions('Confirm543Message')]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Confirm543_AC2_CardConfirm()
    begin
        ExerciseFullRole543('card-confirm');
    end;

    /// <summary>#543: the restricted card explicitly reports continuation in the current session.</summary>
    [MessageHandler]
    procedure Confirm543Message(MessageText: Text[1024])
    begin
        AssertHasText(MessageText, 'You cannot create background jobs. The confirmed run will continue in this session.', 'Þú getur ekki stofnað bakgrunnsverk. Staðfesta keyrslan heldur áfram í þessari setu.');
    end;

    /// <summary>#543 AC2: reject the starter's prepared run from its card.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Confirm543_AC2_CardReject()
    begin
        ExerciseFullRole543('card-reject');
    end;

    /// <summary>#543 AC2: confirm the starter's prepared run through Resume in the same session.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Confirm543_AC2_ResumeConfirm()
    begin
        ExerciseFullRole543('resume-confirm');
    end;

    /// <summary>#543 AC2: reject the starter's prepared run through Resume.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Confirm543_AC2_ResumeReject()
    begin
        ExerciseFullRole543('resume-reject');
    end;

    local procedure ExerciseFullRole543(Action: Text)
    var
        Playbook: Record "Playbook ori";
        Step: Record "Playbook Step ori";
        Instance: Record "Playbook Instance ori";
        Lower: Codeunit "Library - Lower Permissions";
        Card: TestPage "Playbook Instance Card ori";
        Cues: TestPage "Playbook Cues ori";
        Request: JsonObject;
        Response: JsonObject;
        Id: Guid;
        FileId: Guid;
    begin
        // [GIVEN] All fixture writes and file staging precede the restricted scope.
        Lower.SetOutsideO365Scope();
        Lib.Cleanup(CodeTok);
        FileId := Stage('[{"value":"X543"}]');
        Build('{"file":"' + Format(FileId, 0, 4) + '"}', '_initial.file', false, Id);
        Playbook.Get(CodeTok);
        Step.Get(CodeTok, 10);
        Assert.AreEqual(Step."Step Kind"::WaitForConfirmation, Step."Step Kind", 'Fixture is a confirmation step.');
        AssertStillWaiting(Id);
        if Action = 'start' then begin
            FileId := Stage('[{"value":"X543"}]');
            Playbook.SetInitialRequestTemplate('{"file":"' + Format(FileId, 0, 4) + '"}');
            Playbook.Description := 'X543 restricted start';
            Playbook.Modify();
        end;
        Commit();
        Lower.SetExactPermissionSet('BIFROST Full ori');
        Lower.AddPermissionSet('BIFROST API ori');
        Lower.AddPermissionSet('BIFROST Orchestr ori');
        // [WHEN] Each action has its own test and therefore its own permission result.
        case Action of
            'start':
                begin
                    Request.Add('playbookCode', Playbook.Code);
                    Request.Add('ignoreWarnings', true);
                    Response := Dispatch543("Message Type ori"::"Orchestrator.Playbook.Run", Request);
                    Assert.AreEqual('Success', Response.GetText('status'), 'Restricted start: ' + Format(Response));
                    Evaluate(Id, Response.GetText('instanceId'));
                    Instance.Get(Id);
                    Assert.AreEqual(Instance.Status::"Waiting for Confirmation", Instance.Status, 'Restricted start reaches the confirmation: ' + Instance."Error Text");
                end;
            'inspect':
                begin
                    Card.OpenView();
                    Card.GoToKey(Id);
                    Card.ConfirmationTitle.AssertEquals('Confirm prepared data');
                    Assert.IsTrue(Card.ConfirmationFiles.First(), 'The card shows the prepared file.');
                    Card.ConfirmationFiles."File Name".AssertEquals('X469.json');
                    Card.Close();
                    Request.Add('instanceId', Format(Id, 0, 4));
                    Response := Dispatch543("Message Type ori"::"Orchestrator.Playbook.GetRun", Request);
                    Assert.AreEqual('Success', Response.GetText('status'), 'GetRun: ' + Format(Response));
                    Assert.AreEqual('Confirm prepared data', Response.GetText('title'), 'GetRun title.');
                    Assert.AreEqual(1, Response.GetArray('files').Count(), 'GetRun file metadata.');
                    Request.Add('stagingId', Format(FileId, 0, 4));
                    Response := Dispatch543("Message Type ori"::"Orchestrator.Playbook.GetRun", Request);
                    Assert.AreEqual('Success', Response.GetText('status'), 'GetRun file: ' + Format(Response));
                    Assert.AreEqual(1, Response.GetArray('rows').Count(), 'Prepared file contents are readable.');
                    Cues.OpenView();
                    Assert.IsTrue(Cues.RunsToConfirm.AsInteger() > 0, 'The starter sees the own waiting run in the cue.');
                    Cues.Close();
                end;
            'card-confirm', 'card-reject':
                begin
                    Card.OpenView();
                    Card.GoToKey(Id);
                    if Action = 'card-confirm' then
                        Card.ConfirmRun.Invoke()
                    else
                        Card.RejectRun.Invoke();
                    Card.Close();
                end;
            'resume-confirm', 'resume-reject':
                begin
                    Request.Add('instanceId', Format(Id, 0, 4));
                    if Action = 'resume-confirm' then
                        Request.Add('decision', 'confirm')
                    else
                        Request.Add('decision', 'reject');
                    Request.Add('background', false);
                    Response := Dispatch543("Message Type ori"::"Orchestrator.Playbook.Resume", Request);
                    Assert.AreEqual('Success', Response.GetText('status'), 'Resume: ' + Format(Response));
                end;
        end;
        // [THEN] No Job Queue role is required: accepted confirmation completes in this session.
        if Action.Contains('confirm') or Action.Contains('reject') then begin
            Instance.Get(Id);
            if Action.Contains('confirm') then
                Assert.AreEqual(Instance.Status::Completed, Instance.Status, 'Own confirmation completes synchronously.')
            else
                Assert.AreEqual(Instance.Status::Rejected, Instance.Status, 'Own rejection ends the run.');
        end;
        Lower.SetOutsideO365Scope();
        Lib.Cleanup(CodeTok);
    end;

    local procedure Dispatch543(MessageType: Enum "Message Type ori"; Request: JsonObject): JsonObject
    var
        TempArgument: Record "Message Argument ori" temporary;
    begin
        TempArgument.Init();
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
        Dispatch.ExecuteInSessionLanguage(MessageType, TempArgument);
        exit(TempArgument.GetResponseJson());
    end;

    /// <summary>#543 AC1: legacy stored values are translated for each reader; blank and unknown values are preserved.</summary>
    [Test]
    procedure Confirm543_AC1_StoredSources()
    var
        Instance: Record "Playbook Instance ori";
        Card: TestPage "Playbook Instance Card ori";
        Id: Guid;
        LanguageId: Integer;
        SavedLanguage: Integer;
        Sources: List of [Text];
        Source: Text;
        Expected: Text;
    begin
        Sources.Add('Run log');
        Sources.Add('Message type');
        Sources.Add('');
        Sources.Add('X543 unknown');
        SavedLanguage := GlobalLanguage();
        Build('', '', false, Id);
        foreach LanguageId in Languages548() do begin
            GlobalLanguage(LanguageId);
            foreach Source in Sources do begin
                Instance.Get(Id);
                Instance."Answer Source" := CopyStr(Source, 1, MaxStrLen(Instance."Answer Source"));
                Instance."Answered At" := CurrentDateTime();
                Instance.Modify();
                Expected := Source;
                case Source of
                    'Run log': Expected := Pick(LanguageId, 'Run log', 'Keyrsluskrá');
                    'Message type': Expected := Pick(LanguageId, 'Message type', 'Skilaboðagerð');
                end;
                Card.OpenView();
                Card.GoToKey(Id);
                Card."Answer Source".AssertEquals(Expected);
                Card.Close();
                Instance.Get(Id);
                Assert.AreEqual(Source, Instance."Answer Source", 'Reading the card never changes stored audit text.');
            end;
        end;
        GlobalLanguage(SavedLanguage);
        Lib.Cleanup(CodeTok);
    end;

    /// <summary>#543 AC3, AC5: the full set never grants answering another user's run, from card or Resume.</summary>
    [Test]
    [HandlerFunctions('Confirm543Message')]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Confirm543_AC3_ForeignRunRefused()
    var
        Instance: Record "Playbook Instance ori";
        Lower: Codeunit "Library - Lower Permissions";
        Card: TestPage "Playbook Instance Card ori";
        Request: JsonObject;
        Response: JsonObject;
        Id: Guid;
    begin
        Lower.SetOutsideO365Scope();
        Lib.Cleanup(CodeTok);
        Build('', '', false, Id);
        MakeForeign(Id);
        Lower.SetExactPermissionSet('BIFROST Full ori');
        Lower.AddPermissionSet('BIFROST API ori');
        Lower.AddPermissionSet('BIFROST Orchestr ori');
        Card.OpenView();
        Card.GoToKey(Id);
        asserterror Card.ConfirmRun.Invoke();
        AssertHasText(GetLastErrorText(), 'You may not answer a run that another user started.', 'Þú mátt ekki svara keyrslu sem annar notandi ræsti.');
        asserterror Card.RejectRun.Invoke();
        AssertHasText(GetLastErrorText(), 'You may not answer a run that another user started.', 'Þú mátt ekki svara keyrslu sem annar notandi ræsti.');
        Card.Close();
        Request.Add('instanceId', Format(Id, 0, 4));
        Request.Add('decision', 'confirm');
        Request.Add('background', false);
        Response := Dispatch543("Message Type ori"::"Orchestrator.Playbook.Resume", Request);
        Assert.AreEqual('Error', Response.GetText('status'), 'Resume refuses another user''s confirmation.');
        AssertHasText(Response.GetText('error'), 'The run is unknown or is not waiting for confirmation.', 'Keyrslan er óþekkt eða bíður ekki staðfestingar.');
        Request.Replace('decision', 'reject');
        Response := Dispatch543("Message Type ori"::"Orchestrator.Playbook.Resume", Request);
        Assert.AreEqual('Error', Response.GetText('status'), 'Resume refuses another user''s rejection.');
        AssertHasText(Response.GetText('error'), 'The run is unknown or is not waiting for confirmation.', 'Keyrslan er óþekkt eða bíður ekki staðfestingar.');
        Instance.Get(Id);
        Assert.AreEqual(Instance.Status::"Waiting for Confirmation", Instance.Status, 'No foreign answer changes the run.');
        Assert.AreEqual(0DT, Instance."Answered At", 'No foreign answer is audited.');
        Lower.SetOutsideO365Scope();
        Lib.Cleanup(CodeTok);
    end;

    local procedure SummaryRequest(): Text
    begin
        exit('{"messageTypes":["Orchestrator.Playbook.Run"],"detail":"summary"}');
    end;
    var
        Lib: Codeunit "Playbook Test Library ori";
        CodeTok: Label 'XCONFIRM-469', Locked = true;
        ChildTok: Label 'XCONFIRM-548C', Locked = true;
        PlaybookSourceTok: Label 'Bifrost Orchestrator Playbook', Locked = true;
        SessionRunLbl: Label 'Copying data cannot run in a background job while setup mode is on. The confirmed run will continue in this session.', Locked = true;
        SessionRunIsTok: Label 'Ekki er hægt að afrita gögn í bakgrunnsverki meðan kveikt er á uppsetningarham. Staðfesta keyrslan heldur áfram í þessari setu.', Locked = true;
        SessionOnlyLbl: Label 'Copying data cannot run in a background job while setup mode is on. The run is still waiting.', Locked = true;
        SessionOnlyIsTok: Label 'Ekki er hægt að afrita gögn í bakgrunnsverki meðan kveikt er á uppsetningarham. Keyrslan bíður enn.', Locked = true;
        SessionNextLbl: Label 'Call Orchestrator.Playbook.Resume again with background false.', Locked = true;
        SessionNextIsTok: Label 'Kallaðu aftur á Orchestrator.Playbook.Resume með background false.', Locked = true;
        Messages548: List of [Text];
        DrillDownRows: Integer;
        CueCodeTok: Label 'XCUES-574', Locked = true;
        RowsReadTok: Label 'Rows read: %1 with 100 old runs, %2 with 5000', Locked = true;

    [Test]
    procedure Confirm469_AC01_WaitsWithoutContinuing()
    var
        Instance: Record "Playbook Instance ori";
        Wait: Record "Playbook Wait ori";
        Id: Guid;
    begin
        Build('', '', true, Id);
        Instance.Get(Id);
        Wait.Get(Id);
        Assert.AreEqual(Instance.Status::"Waiting for Confirmation", Instance.Status, 'Confirmation is not an error.');
        Assert.AreEqual(10, Wait."Step No.", 'Later steps must not run.');
        Assert.IsTrue(IsNullGuid(Wait."Job Queue Entry ID"), 'No retry job for confirmation.');
        Lib.Cleanup(CodeTok);
    end;

    [Test]
    procedure Confirm469_AC02_BytesAndEveryGuidFormSurvive()
    var
        Wait: Record "Playbook Wait ori";
        Staging: Codeunit "Blob Staging ori";
        Blob: Codeunit "Temp Blob";
        InStr: InStream;
        State: JsonObject;
        Id: Guid;
        OldId: Guid;
        NewId: Guid;
        StateText: Text;
        BytesText: Text;
        Request: JsonObject;
    begin
        OldId := Stage('[{"amount":1},{"amount":2}]');
        Request.Add('file', Format(OldId, 0, 4));
        Request.Add('braced', '{' + UpperCase(Format(OldId, 0, 4)) + '}');
        Request.Add('compact', DelChr(Format(OldId, 0, 4), '=', '-'));
        Request.WriteTo(StateText);
        Build(StateText, '_initial.file', true, Id);
        Assert.IsFalse(Staging.Exists(OldId), 'Named bytes must not remain in staging.');
        AssertDecision(Id, 'confirm', true);
        Wait.Get(Id);
        Assert.AreEqual(20, Wait."Step No.", 'The same run reaches its next wait.');
        State := Wait.GetState();
        State.WriteTo(StateText);
        Assert.IsFalse(LowerCase(StateText).Contains(LowerCase(Format(OldId, 0, 4))), 'Old GUID must leave every saved field.');
        Assert.IsFalse(LowerCase(StateText).Contains(DelChr(LowerCase(Format(OldId, 0, 4)), '=', '-')), 'Compact GUID must leave saved state.');
        Evaluate(NewId, State.GetObject('workspace').GetObject('_initial').GetText('file'));
        Assert.IsTrue(Staging.Take(NewId, Blob), 'Starter receives a fresh staged file.');
        Blob.CreateInStream(InStr, TextEncoding::UTF8);
        InStr.ReadText(BytesText);
        Assert.AreEqual('[{"amount":1},{"amount":2}]', BytesText, 'Bytes must match.');
        Lib.Cleanup(CodeTok);
    end;

    [Test]
    procedure Confirm469_AC03_RejectDeletesFilesAndAudits()
    var
        Instance: Record "Playbook Instance ori";
        File: Record "Playbook Confirm File ori";
        Id: Guid;
        FileId: Guid;
    begin
        FileId := Stage('[1,2]');
        Build('{"file":"' + Format(FileId, 0, 4) + '"}', '_initial.file', true, Id);
        AssertDecision(Id, 'reject', true);
        Instance.Get(Id);
        Assert.AreEqual(Instance.Status::Rejected, Instance.Status, 'No failure path on rejection.');
        AssertConfirmationHeader(Id, Instance.Status::Rejected);
        Assert.AreEqual(UserSecurityId(), Instance."Answered By", 'Answer identity is audited.');
        File.SetRange("Instance ID", Id);
        Assert.IsTrue(File.IsEmpty(), 'Rejected file copies must be deleted.');
        Lib.Cleanup(CodeTok);
    end;

    [Test]
    procedure Confirm469_AC03_ExpiryClosesOnAnswer()
    var
        Wait: Record "Playbook Wait ori";
        Instance: Record "Playbook Instance ori";
        Id: Guid;
    begin
        Build('', '', true, Id);
        Wait.Get(Id);
        Wait."Confirmation Expires At" := CurrentDateTime() - 1;
        Wait.Modify();
        Commit();
        AssertDecision(Id, 'confirm', false);
        Instance.Get(Id);
        Assert.AreEqual(Instance.Status::Cancelled, Instance.Status, 'Expired confirmation is Cancelled.');
        AssertConfirmationHeader(Id, Instance.Status::Cancelled);
        Assert.IsFalse(Wait.Get(Id), 'Expiry removes saved state.');
        Assert.IsTrue(Instance."Error Text" <> '', 'Expiry includes a reason.');
        Lib.Cleanup(CodeTok);
    end;

    [Test]
    procedure Confirm469_AC03_WatchdogExpiresWithoutAJob()
    var
        Wait: Record "Playbook Wait ori";
        Instance: Record "Playbook Instance ori";
        WaitMgt: Codeunit "Playbook Wait Mgt ori";
        Id: Guid;
    begin
        Build('', '', true, Id);
        WaitMgt.CheckWaitingRuns();
        Assert.IsTrue(Wait.Get(Id), 'Watchdog leaves a live confirmation waiting without a job.');
        Wait."Confirmation Expires At" := CurrentDateTime() - 1;
        Wait.Modify();
        Commit();
        WaitMgt.CheckWaitingRuns();
        Instance.Get(Id);
        Assert.AreEqual(Instance.Status::Cancelled, Instance.Status, 'Watchdog enforces expiry.');
        AssertConfirmationHeader(Id, Instance.Status::Cancelled);
        Lib.Cleanup(CodeTok);
    end;

    [Test]
    procedure Confirm469_AC04_SecondAnswerRefused()
    var
        Id: Guid;
    begin
        Build('', '', false, Id);
        AssertDecision(Id, 'confirm', true);
        AssertDecision(Id, 'confirm', false);
        AssertDecision(Id, 'reject', false);
        Lib.Cleanup(CodeTok);
    end;

    [Test]
    procedure Confirm469_AC04_ForeignStarterUnknownEvenSuper()
    var
        Instance: Record "Playbook Instance ori";
        Id: Guid;
        Request: JsonObject;
        Response: JsonObject;
    begin
        Build('', '', false, Id);
        Instance.Get(Id);
        Instance."Initiated By" := CreateGuid();
        Instance.Modify();
        Commit();
        AssertDecision(Id, 'confirm', false);
        AssertDecision(Id, 'reject', false);
        Request.Add('instanceId', Format(Id, 0, 4));
        Response := CallGet(Request);
        Assert.AreEqual('Error', Response.GetText('status'), 'Foreign run must look unknown.');
        Lib.Cleanup(CodeTok);
    end;

    [Test]
    procedure Confirm469_AC04_ChangedStepRejectStillWorks()
    var
        Step: Record "Playbook Step ori";
        Id: Guid;
    begin
        Build('', '', false, Id);
        Step.Get(CodeTok, 10);
        Step.Description := 'Changed while waiting';
        Step.Modify();
        Commit();
        AssertDecision(Id, 'confirm', false);
        AssertDecision(Id, 'reject', true);
        Lib.Cleanup(CodeTok);
    end;

    [Test]
    procedure Confirm469_AC04_HeaderDescriptionMayChange()
    var
        Playbook: Record "Playbook ori";
        Id: Guid;
    begin
        Build('', '', false, Id);
        Playbook.Get(CodeTok);
        Playbook.Description := 'Header is outside fingerprint';
        Playbook.Modify();
        Commit();
        AssertDecision(Id, 'confirm', true);
        Lib.Cleanup(CodeTok);
    end;

    [Test]
    procedure Confirm469_AC04_ResumeInsideStepRefused()
    var
        Workspace: Codeunit "Playbook Workspace ori";
        Id: Guid;
    begin
        Build('', '', false, Id);
        Workspace.EnterStep();
        AssertDecision(Id, 'confirm', false);
        Workspace.LeaveStep();
        AssertDecision(Id, 'confirm', true);
        Lib.Cleanup(CodeTok);
    end;

    [Test]
    procedure Confirm469_AC05_PageActionsAvailableOnlyWaiting()
    var
        Card: TestPage "Playbook Instance Card ori";
        Id: Guid;
    begin
        Build('', '', false, Id);
        Card.OpenView();
        Card.GoToKey(Id);
        Assert.IsTrue(Card.ConfirmRun.Enabled(), 'Confirm available while waiting.');
        Assert.IsTrue(Card.RejectRun.Enabled(), 'Reject available while waiting.');
        Card.Close();
        AssertDecision(Id, 'reject', true);
        Card.OpenView();
        Card.GoToKey(Id);
        Assert.IsFalse(Card.ConfirmRun.Enabled(), 'Confirmed/rejected run cannot be answered.');
        Card.Close();
        Lib.Cleanup(CodeTok);
    end;

    [Test]
    procedure Confirm469_AC06_IterationPagingAndGroupsRefused()
    var
        Step: Record "Playbook Step ori";
        Verify: Codeunit "Playbook Verify ori";
        Findings: JsonArray;
        Id: Guid;
    begin
        Build('', '', false, Id);
        Step.Get(CodeTok, 10);
        Step."Iterate Array Path" := 'rows';
        Step.Paged := true;
        Step."Commit After Step" := false;
        Step.Modify();
        Verify.GetFindings(CodeTok, Findings);
        Assert.IsTrue(HasFinding(Findings, 'ConfirmationContextInvalid'), 'Verify must report unsafe confirmation context.');
        Lib.Cleanup(CodeTok);
    end;

    [Test]
    procedure Confirm469_AC06_ExpiryBoundaryInvalid()
    var
        Step: Record "Playbook Step ori";
        Verify: Codeunit "Playbook Verify ori";
        Findings: JsonArray;
        Id: Guid;
    begin
        Build('', '', false, Id);
        Step.Get(CodeTok, 10);
        Step."Confirmation Hours" := 0;
        Step.Modify();
        Verify.GetFindings(CodeTok, Findings);
        Assert.IsTrue(HasFinding(Findings, 'ConfirmationExpiryInvalid'), 'Zero expiry is invalid.');
        Step."Confirmation Hours" := 721;
        Step.Modify();
        Verify.GetFindings(CodeTok, Findings);
        Assert.IsTrue(HasFinding(Findings, 'ConfirmationExpiryInvalid'), 'More than 30 days is invalid.');
        Lib.Cleanup(CodeTok);
    end;

    [Test]
    procedure Confirm469_AC07_MissingFileMovesNone()
    var
        Instance: Record "Playbook Instance ori";
        Staging: Codeunit "Blob Staging ori";
        Id: Guid;
        FileId: Guid;
        MissingId: Guid;
    begin
        FileId := Stage('[1]');
        MissingId := CreateGuid();
        Build('{"files":["' + Format(FileId, 0, 4) + '","' + Format(MissingId, 0, 4) + '"]}', '_initial.files', false, Id);
        Instance.Get(Id);
        Assert.AreEqual(Instance.Status::Failed, Instance.Status, 'Failed transfer closes the run.');
        Assert.IsTrue(Staging.Exists(FileId), 'Preflight must not consume a valid sibling.');
        Consume(FileId);
        Lib.Cleanup(CodeTok);
    end;

    [Test]
    procedure Confirm469_AC07_DuplicateFilesAreOne()
    var
        File: Record "Playbook Confirm File ori";
        Id: Guid;
        FileId: Guid;
    begin
        FileId := Stage('[1]');
        Build('{"file":"' + Format(FileId, 0, 4) + '"}', '_initial.file,_initial.file', false, Id);
        File.SetRange("Instance ID", Id);
        Assert.AreEqual(1, File.Count(), 'A repeated id is one held file.');
        AssertDecision(Id, 'reject', true);
        Lib.Cleanup(CodeTok);
    end;

    [Test]
    procedure Confirm469_AC09_GetRunPagesUnmaskedRows()
    var
        Id: Guid;
        FileId: Guid;
        Request: JsonObject;
        Response: JsonObject;
        Rows: JsonArray;
        Row: JsonToken;
    begin
        FileId := Stage('[{"token":"exact1"},{"token":"exact2"},{"token":"exact3"}]');
        Build('{"file":"' + Format(FileId, 0, 4) + '","password":"secret"}', '_initial.file', false, Id);
        Request.Add('instanceId', Format(Id, 0, 4));
        Request.Add('stagingId', Format(FileId, 0, 4));
        Request.Add('skip', 1);
        Request.Add('take', 1);
        Response := CallGet(Request);
        Assert.AreEqual(3, Response.GetInteger('total'), 'Full file count accompanies page.');
        Assert.AreEqual(1, Response.GetInteger('returned'), 'Page has exactly one row.');
        Rows := Response.GetArray('rows');
        Rows.Get(0, Row);
        Assert.AreEqual('exact2', Row.AsObject().GetText('token'), 'Rows are not masked or changed.');
        Assert.AreNotEqual('secret', Response.GetObject('workspace').GetObject('_initial').GetText('password'), 'Workspace must mask secrets.');
        AssertDecision(Id, 'reject', true);
        Lib.Cleanup(CodeTok);
    end;

    [Test]
    procedure Confirm469_AC09_ClaimRowsAndBytesSurvive()
    var
        File: Record "Playbook Confirm File ori";
        Wait: Record "Playbook Wait ori";
        Blob: Codeunit "Temp Blob";
        ExpectedBlob: Codeunit "Temp Blob";
        Staging: Codeunit "Blob Staging ori";
        RunCard: TestPage "Playbook Instance Card ori";
        Request: JsonObject;
        Response: JsonObject;
        State: JsonObject;
        Row: JsonToken;
        InStr: InStream;
        ExpectedInStr: InStream;
        OutStr: OutStream;
        Id: Guid;
        FileId: Guid;
        NewId: Guid;
        Value: Text;
        ExpectedByte: Byte;
        ActualByte: Byte;
        Index: Integer;
    begin
        // Given a claim export envelope, including formatting and non-ASCII text.
        Value := '{ "rows" : [{"amount":12.5,"note":"Halló"},{"amount":0},{"amount":-2}], "count":999 }';
        FileId := Stage(Value);
        Build('{"file":"' + Format(FileId, 0, 4) + '"}', '_initial.file', true, Id);
        File.SetRange("Instance ID", Id);
        File.FindFirst();
        Assert.AreEqual(3, File."Row Count", 'Held row count uses rows, not envelope metadata.');
        RunCard.OpenView();
        RunCard.GoToKey(Id);
        RunCard.ConfirmationFiles.First();
        RunCard.ConfirmationFiles."Row Count".AssertEquals(3);
        RunCard.Close();
        Request.Add('instanceId', Format(Id, 0, 4));
        Request.Add('stagingId', Format(FileId, 0, 4));
        Request.Add('skip', 0);
        Request.Add('take', 1);
        // When each page is inspected, file metadata and total agree with the exact rows.
        for Index := 0 to 2 do begin
            Request.Replace('skip', Index);
            Response := CallGet(Request);
            Assert.AreEqual('Success', Response.GetText('status'), 'Claim file is readable.');
            Assert.AreEqual(3, Response.GetObject('file').GetInteger('rows'), 'Requested file row count.');
            Response.GetArray('files').Get(0, Row);
            Assert.AreEqual(3, Row.AsObject().GetInteger('rows'), 'File list row count.');
            Assert.AreEqual(3, Response.GetInteger('total'), 'Every page reports the full rows total.');
            Assert.AreEqual(Index, Response.GetInteger('skip'), 'Page starts at requested row.');
            Assert.AreEqual(1, Response.GetInteger('returned'), 'Exactly one row per page.');
            Response.GetArray('rows').Get(0, Row);
            case Index of
                0:
                    begin
                        Assert.AreEqual(12.5, Row.AsObject().GetDecimal('amount'), 'First exact claim amount.');
                        Assert.AreEqual('Halló', Row.AsObject().GetText('note'), 'Unmasked exact claim text.');
                    end;
                1:
                    Assert.AreEqual(0, Row.AsObject().GetDecimal('amount'), 'Second exact claim amount.');
                2:
                    Assert.AreEqual(-2, Row.AsObject().GetDecimal('amount'), 'Third exact claim amount.');
            end;
        end;
        Request.Replace('skip', 3);
        Response := CallGet(Request);
        Assert.AreEqual(3, Response.GetInteger('total'), 'Past-end page keeps full total.');
        Assert.AreEqual(0, Response.GetInteger('returned'), 'Past-end page is empty.');
        // Then Confirm restages every original byte, including the envelope and spacing.
        AssertDecision(Id, 'confirm', true);
        Wait.Get(Id);
        State := Wait.GetState();
        Evaluate(NewId, State.GetObject('workspace').GetObject('_initial').GetText('file'));
        Assert.AreNotEqual(FileId, NewId, 'Confirm assigns a new staging id.');
        Assert.IsTrue(Staging.Take(NewId, Blob), 'Confirmed claim file is returned.');
        ExpectedBlob.CreateOutStream(OutStr, TextEncoding::UTF8);
        OutStr.WriteText(Value);
        Assert.AreEqual(ExpectedBlob.Length(), Blob.Length(), 'Original byte length is unchanged.');
        ExpectedBlob.CreateInStream(ExpectedInStr);
        Blob.CreateInStream(InStr);
        while not ExpectedInStr.EOS() do begin
            ExpectedInStr.Read(ExpectedByte);
            InStr.Read(ActualByte);
            Assert.AreEqual(ExpectedByte, ActualByte, 'Every byte survives inspection and Confirm.');
        end;
        Assert.IsTrue(InStr.EOS(), 'No bytes appended.');
        AssertDecision(Id, 'reject', true);
        Lib.Cleanup(CodeTok);
    end;

    [Test]
    procedure Confirm469_AC09_ObjectWithoutRowListMetadata()
    begin
        AssertObjectMetadataOnly('{"amount":1}');
        AssertObjectMetadataOnly('{"rows":{"amount":1}}');
        AssertObjectMetadataOnly('{"rows":"not a list"}');
        AssertObjectMetadataOnly('{"rows":null}');
        AssertObjectMetadataOnly('{"nested":{"rows":[1,2]}}');
    end;

    local procedure AssertObjectMetadataOnly(Value: Text)
    var
        File: Record "Playbook Confirm File ori";
        Request: JsonObject;
        Response: JsonObject;
        Id: Guid;
        FileId: Guid;
    begin
        FileId := Stage(Value);
        Build('{"file":"' + Format(FileId, 0, 4) + '"}', '_initial.file', false, Id);
        File.SetRange("Instance ID", Id);
        File.FindFirst();
        Assert.AreEqual(0, File."Row Count", 'Object without a root rows array has no row count.');
        Request.Add('instanceId', Format(Id, 0, 4));
        Request.Add('stagingId', Format(FileId, 0, 4));
        Response := CallGet(Request);
        Assert.AreEqual('Success', Response.GetText('status'), 'Metadata remains available.');
        Assert.AreEqual('X469.json', Response.GetObject('file').GetText('name'), 'Original file name.');
        Assert.AreEqual('application/json', Response.GetObject('file').GetText('contentType'), 'Original type.');
        Assert.AreEqual(File.Size, Response.GetObject('file').GetInteger('size'), 'Original byte size.');
        Assert.IsFalse(Response.Contains('rows'), 'No rows exposed for non-row object.');
        Assert.IsFalse(Response.Contains('total'), 'No paging total for non-row object.');
        Assert.IsFalse(Response.Contains('returned'), 'No paging for non-row object.');
        AssertDecision(Id, 'reject', true);
        Lib.Cleanup(CodeTok);
    end;

    [Test]
    procedure Confirm469_AC09_NonJsonReturnsOnlyMetadata()
    var
        Id: Guid;
        FileId: Guid;
        Request: JsonObject;
        Response: JsonObject;
    begin
        FileId := Stage('not a JSON list');
        Build('{"file":"' + Format(FileId, 0, 4) + '"}', '_initial.file', false, Id);
        Request.Add('instanceId', Format(Id, 0, 4));
        Request.Add('stagingId', Format(FileId, 0, 4));
        Response := CallGet(Request);
        Assert.IsTrue(Response.Contains('file'), 'Non-row file has metadata.');
        Assert.IsFalse(Response.Contains('rows'), 'No content through non-row fallback.');
        Lib.Cleanup(CodeTok);
    end;

    [Test]
    procedure Confirm469_AC09_InvalidParametersRefused()
    var
        Id: Guid;
        Request: JsonObject;
        Response: JsonObject;
    begin
        Build('', '', false, Id);
        Request.Add('instanceId', Format(Id, 0, 4));
        Request.Add('take', 1001);
        Response := CallGet(Request);
        Assert.AreEqual('Error', Response.GetText('status'), 'take above maximum refused.');
        Request.Replace('take', -1);
        Response := CallGet(Request);
        Assert.AreEqual('Error', Response.GetText('status'), 'Negative take refused.');
        Request.Replace('take', '100');
        Response := CallGet(Request);
        Assert.AreEqual('Error', Response.GetText('status'), 'String is not an integer.');
        Request.Remove('take');
        Request.Add('skip', -1);
        Response := CallGet(Request);
        Assert.AreEqual('Error', Response.GetText('status'), 'Negative skip refused.');
        Lib.Cleanup(CodeTok);
    end;

    [Test]
    procedure Confirm469_AC09_GetRunExpiryDoesNotWrite()
    var
        Wait: Record "Playbook Wait ori";
        Instance: Record "Playbook Instance ori";
        Id: Guid;
        Request: JsonObject;
        Response: JsonObject;
    begin
        Build('', '', false, Id);
        Wait.Get(Id);
        Wait."Confirmation Expires At" := CurrentDateTime() - 1;
        Wait.Modify();
        Commit();
        Request.Add('instanceId', Format(Id, 0, 4));
        Response := CallGet(Request);
        Assert.AreEqual('Cancelled', Response.GetText('playbookStatus'), 'Read reports effective expiry.');
        Instance.Get(Id);
        Assert.AreEqual(Instance.Status::"Waiting for Confirmation", Instance.Status, 'GetRun must not write.');
        Assert.IsTrue(Wait.Get(Id), 'GetRun does not delete state.');
        Lib.Cleanup(CodeTok);
    end;

    [Test]
    procedure AC546_ExpiryTextInEnglish()
    begin
        VerifyExpiryText(1033, 'The confirmation expired at 2026-04-03 08:32 UTC. No later step was run.');
    end;

    [Test]
    procedure AC546_ExpiryTextInIcelandic()
    begin
        VerifyExpiryText(1039, 'Staðfestingin rann út 2026-04-03 08:32 UTC. Ekkert síðara skref var keyrt.');
    end;

    [Test]
    procedure AC546_WatchdogStoresSameExpiryText()
    var
        Instance: Record "Playbook Instance ori";
        WaitMgt: Codeunit "Playbook Wait Mgt ori";
        Id: Guid;
        PreviousLanguageId: Integer;
    begin
        Build('', '', true, Id);
        SetPastDeadline(Id);
        PreviousLanguageId := GlobalLanguage();
        GlobalLanguage(1033);
        WaitMgt.CheckWaitingRuns();
        GlobalLanguage(PreviousLanguageId);
        Instance.Get(Id);
        Assert.AreEqual('The confirmation expired at 2026-04-03 08:32 UTC. No later step was run.', Instance."Error Text", 'The watchdog stores the same sentence.');
        Lib.Cleanup(CodeTok);
    end;

    local procedure VerifyExpiryText(LanguageId: Integer; ExpectedText: Text)
    var
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        Id: Guid;
        Request: JsonObject;
        Response: JsonObject;
    begin
        Build('', '', true, Id);
        SetPastDeadline(Id);
        Request.Add('instanceId', Format(Id, 0, 4));
        Response := CallInLanguage("Message Type ori"::"Orchestrator.Playbook.GetRun", Request, LanguageId);
        Assert.AreEqual(ExpectedText, Response.GetText('error'), 'GetRun before the run is closed.');

        Request.Add('decision', 'confirm');
        Response := CallInLanguage("Message Type ori"::"Orchestrator.Playbook.Resume", Request, LanguageId);
        Assert.AreEqual('Error', Response.GetText('status'), 'An expired confirmation is refused.');
        Assert.AreEqual(ExpectedText, Response.GetText('error'), 'Resume answer.');

        Instance.Get(Id);
        Assert.AreEqual(Instance.Status::Cancelled, Instance.Status, 'Expired confirmation is Cancelled.');
        Assert.AreEqual(ExpectedText, Instance."Error Text", 'Stored error.');
        StepLog.SetRange("Instance ID", Id);
        StepLog.SetRange("Step No.", 20);
        Assert.IsTrue(StepLog.IsEmpty(), 'No later step is run.');
        Lib.Cleanup(CodeTok);
    end;

    local procedure SetPastDeadline(Id: Guid)
    var
        Wait: Record "Playbook Wait ori";
    begin
        Wait.Get(Id);
        // A day below 13, and seconds that would round up if they were not cut off.
        Evaluate(Wait."Confirmation Expires At", '2026-04-03T08:32:59Z', 9);
        Wait.Modify();
        Commit();
    end;

    local procedure CallInLanguage(MessageType: Enum "Message Type ori"; Request: JsonObject; LanguageId: Integer): JsonObject
    var
        TempArgument: Record "Message Argument ori" temporary;
    begin
        TempArgument.Init();
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
        Dispatch.ExecuteInLanguage(MessageType, TempArgument, LanguageId);
        exit(TempArgument.GetResponseJson());
    end;

    [Test]
    procedure Confirm469_AC10_GenericRestrictionEvenSuper()
    var
        TempArgument: Record "Message Argument ori" temporary;
    begin
        Assert.IsTrue(TempArgument.IsTableReadRestrictedForDataRecords(Database::"Playbook Confirm File ori"), 'Generic reads must refuse files even for SUPER.');
        Assert.IsTrue(TempArgument.IsTableWriteRestrictedForDataRecords(Database::"Playbook Confirm File ori", false), 'Generic writes must refuse files.');
        Assert.IsTrue(TempArgument.IsTableReadRestrictedForDataRecords(Database::"Playbook Wait ori"), 'Generic reads must refuse saved workspace.');
    end;

    [Test]
    procedure Confirm469_AC03_DeleteCascadesStateAndFiles()
    var
        Instance: Record "Playbook Instance ori";
        Wait: Record "Playbook Wait ori";
        File: Record "Playbook Confirm File ori";
        Id: Guid;
        FileId: Guid;
    begin
        FileId := Stage('[1]');
        Build('{"file":"' + Format(FileId, 0, 4) + '"}', '_initial.file', false, Id);
        Instance.Get(Id);
        Instance.Delete(true);
        Assert.IsFalse(Wait.Get(Id), 'Run deletion removes state.');
        File.SetRange("Instance ID", Id);
        Assert.IsTrue(File.IsEmpty(), 'Run deletion removes bytes.');
        Lib.Cleanup(CodeTok);
    end;

    /// <summary>The header and its timestamp follow the run as soon as confirmation waits.</summary>
    [Test]
    procedure Confirm469_AC01_WaitStampsHeader()
    var
        Id: Guid;
    begin
        // [GIVEN] A playbook started through its public Run handler.
        // [WHEN] The run stops at its first confirmation step.
        Build('', '', false, Id);
        // [THEN] The header refers to that waiting instance and its start time.
        AssertConfirmationHeader(Id, "Playbook Inst. Status ori"::"Waiting for Confirmation");
        Lib.Cleanup(CodeTok);
    end;

    /// <summary>All confirmation settings can be entered through the playbook card.</summary>
    [Test]
    procedure Confirm469_AC05_EditConfirmationFields()
    var
        Playbook: Record "Playbook ori";
        Step: Record "Playbook Step ori";
        Card: TestPage "Playbook Card ori";
    begin
        // [GIVEN] A confirmation step that has not been configured.
        Lib.CreatePlaybook(CodeTok);
        Step.Init();
        Step."Playbook Code" := CodeTok;
        Step."Step No." := 10;
        Step."Step Kind" := Step."Step Kind"::WaitForConfirmation;
        Step.Insert();
        Playbook.Get(CodeTok);
        // [WHEN] An author opens the card and selects the confirmation step.
        Card.OpenEdit();
        Card.GoToRecord(Playbook);
        Card.Steps.GoToKey(CodeTok, 10);
        // [THEN] Every setting is visible and can be persisted from that page.
        Assert.IsTrue(Card.Steps."Confirmation Title".Visible(), 'Confirmation title is visible.');
        Assert.IsTrue(Card.Steps."Confirmation Text".Visible(), 'Confirmation text is visible.');
        Assert.IsTrue(Card.Steps."Confirmation Files".Visible(), 'Confirmation files are visible.');
        Assert.IsTrue(Card.Steps."Confirmation Hours".Visible(), 'Confirmation expiry is visible.');
        Card.Steps."Confirmation Title".SetValue('X469 page title');
        Card.Steps."Confirmation Text".SetValue('X469 page explanation');
        Card.Steps."Confirmation Files".SetValue('_initial.file');
        Card.Steps."Confirmation Hours".SetValue(48);
        Card.Close();
        Step.Get(CodeTok, 10);
        Assert.AreEqual('X469 page title', Step."Confirmation Title", 'Title is saved.');
        Assert.AreEqual('X469 page explanation', Step."Confirmation Text", 'Explanation is saved.');
        Assert.AreEqual('_initial.file', Step."Confirmation Files", 'File paths are saved.');
        Assert.AreEqual(48, Step."Confirmation Hours", 'Expiry is saved.');
        Lib.Cleanup(CodeTok);
    end;

    local procedure AssertConfirmationHeader(Id: Guid; ExpectedStatus: Enum "Playbook Inst. Status ori")
    var
        Playbook: Record "Playbook ori";
        Instance: Record "Playbook Instance ori";
        ExpectedAt: DateTime;
    begin
        Instance.SetLoadFields("Playbook Code", Status, "Started At", "Completed At");
        Instance.Get(Id);
        Playbook.SetLoadFields("Last Run Instance ID", "Last Run Status", "Last Run At");
        Playbook.Get(Instance."Playbook Code");
        Assert.AreEqual(Id, Playbook."Last Run Instance ID", 'Header points to the waiting or answered run.');
        Assert.AreEqual(ExpectedStatus, Playbook."Last Run Status", 'Header status follows the confirmation state.');
        ExpectedAt := Instance."Started At";
        if Instance."Completed At" <> 0DT then
            ExpectedAt := Instance."Completed At";
        Assert.AreEqual(ExpectedAt, Playbook."Last Run At", 'Header uses start time while waiting and completion time after an answer.');
    end;

    local procedure Build(Initial: Text; Paths: Text; SecondWait: Boolean; var Id: Guid)
    var
        Playbook: Record "Playbook ori";
        Step: Record "Playbook Step ori";
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Playbook Msg Handler ori";
        Request: JsonObject;
        Response: JsonObject;
    begin
        Lib.CreatePlaybook(CodeTok);
        Playbook.Get(CodeTok);
        if Initial <> '' then begin
            Playbook.Description := 'Confirmation test';
            Playbook.SetInitialRequestTemplate(Initial);
            Playbook.Modify();
        end;
        Step.Init();
        Step."Playbook Code" := CodeTok;
        Step."Step No." := 10;
        Step."Step Kind" := Step."Step Kind"::WaitForConfirmation;
        Step."Confirmation Title" := 'Confirm prepared data';
        Step."Confirmation Text" := 'Review files before continuing';
        Step."Confirmation Files" := CopyStr(Paths, 1, MaxStrLen(Step."Confirmation Files"));
        if SecondWait then
            Step."Next Step No. (Success)" := 20;
        Step.Insert();
        if SecondWait then begin
            Step."Step No." := 20;
            Step."Next Step No. (Success)" := 0;
            Step."Confirmation Files" := '';
            Step.Insert();
        end;
        Commit();
        TempArgument.Init();
        TempArgument.Insert();
        Request.Add('playbookCode', CodeTok);
        Request.Add('ignoreWarnings', true);
        TempArgument.SetRequestJson(Request);
        Handler.ExecuteRun(TempArgument);
        Response := TempArgument.GetResponseJson();
        Assert.AreEqual('Success', Response.GetText('status'), 'Run request accepted.');
        Evaluate(Id, Response.GetText('instanceId'));
    end;

    local procedure AssertDecision(Id: Guid; Decision: Text; Expected: Boolean)
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Playbook Confirm Handler ori";
        Request: JsonObject;
        Response: JsonObject;
    begin
        TempArgument.Init();
        TempArgument.Insert();
        Request.Add('instanceId', Format(Id, 0, 4));
        Request.Add('decision', Decision);
        Request.Add('reason', 'X469 test answer');
        TempArgument.SetRequestJson(Request);
        Handler.ExecuteResume(TempArgument);
        Response := TempArgument.GetResponseJson();
        if Expected then
            Assert.AreEqual('Success', Response.GetText('status'), 'Expected answer accepted.')
        else
            Assert.AreEqual('Error', Response.GetText('status'), 'Expected refusal.');
    end;

    local procedure CallGet(Request: JsonObject): JsonObject
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Playbook Confirm Handler ori";
    begin
        TempArgument.Init();
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
        Handler.ExecuteGetRun(TempArgument);
        exit(TempArgument.GetResponseJson());
    end;

    local procedure Stage(Value: Text): Guid
    var
        Blob: Codeunit "Temp Blob";
        Staging: Codeunit "Blob Staging ori";
        InStr: InStream;
        OutStr: OutStream;
    begin
        Blob.CreateOutStream(OutStr, TextEncoding::UTF8);
        OutStr.WriteText(Value);
        Blob.CreateInStream(InStr);
        exit(Staging.Create(InStr, 'X469.json', 'application/json', 'Orchestrator'));
    end;

    local procedure Consume(Id: Guid)
    var
        Blob: Codeunit "Temp Blob";
        Staging: Codeunit "Blob Staging ori";
    begin
        Staging.Take(Id, Blob);
    end;

    local procedure HasFinding(Findings: JsonArray; Code: Text): Boolean
    var
        Finding: JsonToken;
    begin
        foreach Finding in Findings do
            if Finding.AsObject().GetText('code') = Code then
                exit(true);
        exit(false);
    end;
    [Test]
    procedure Confirm469_AC07_SkippedMiddleIterationKeepsEveryFile()
    var
        Step: Record "Playbook Step ori";
        File: Record "Playbook Confirm File ori";
        Instance: Record "Playbook Instance ori";
        Log: Record "Playbook Step Log ori";
        Script: Codeunit "Condition Response Msg ori";
        Staging: Codeunit "Blob Staging ori";
        Blob: Codeunit "Temp Blob";
        InStr: InStream;
        NewId: Guid;
        Answers: List of [Text];
        Batches: JsonArray;
        Rows: JsonArray;
        Source: JsonObject;
        Response: JsonObject;
        Request: JsonObject;
        View: JsonObject;
        Row: JsonToken;
        Id: Guid;
        Index: Integer;
        Expected: Integer;
        Value: Text;
        RowsFormatTok: Label '[{"iteration":%1}]', Locked = true;
    begin
        // [GIVEN] Twelve iterations, with the check failing only for the second item.
        Lib.CreatePlaybook(CodeTok);
        for Index := 0 to 11 do
            Batches.Add(StrSubstNo(RowsFormatTok, Index));
        Source.Add('status', 'Success');
        Source.Add('batches', Batches);
        Source.WriteTo(Value);
        Answers.Add(Value);
        for Index := 0 to 11 do begin
            Clear(Response);
            Response.Add('status', 'Success');
            Response.Add('ready', Index <> 1);
            Response.WriteTo(Value);
            Answers.Add(Value);
        end;
        Script.Script('X469GAP', Answers);
        Lib.AddStep(CodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.ConditionResponse", '{"step":"X469GAP"}', 0, '', 0);
        Lib.SetResultLogPaths(CodeTok, 10, 'batches');
        Lib.AddStep(CodeTok, 20, "Playbook Step Type ori"::Check, "Message Type ori"::"Test.Orchestrator.ConditionResponse", '{"step":"X469GAP"}', 10, 'batches', 0);
        Lib.AddSuccessCondition(CodeTok, 20, 'ready', 'true');
        Lib.AddStep(CodeTok, 30, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Content.Convert", '{"text":"@_current","output":"staged","fileName":"X469-gap.json","contentType":"application/json"}', 10, 'batches', 20);
        Lib.SetResultLogPaths(CodeTok, 30, 'stagingId');
        Lib.AddStep(CodeTok, 40, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.ConditionResponse", '', 0, '', 0);
        Step.Get(CodeTok, 40);
        Step."Step Kind" := Step."Step Kind"::WaitForConfirmation;
        Step."Confirmation Files" := '30.stagingId';
        Step.Modify();
        Lib.AddStep(CodeTok, 50, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.ConditionResponse", '', 0, '', 0);
        Step.Get(CodeTok, 50);
        Step."Step Kind" := Step."Step Kind"::WaitForConfirmation;
        Step.Modify();

        // [WHEN] Skip If Step Failed leaves iteration 1 absent from step 30's workspace.
        Lib.RunPlaybook(CodeTok, Id);
        Log.Get(Id, 30, 1);
        Assert.AreEqual(Log.Status::Cancelled, Log.Status, 'The middle iteration was actually skipped.');
        Instance.Get(Id);
        Assert.AreEqual(Instance.Status::"Waiting for Confirmation", Instance.Status, 'All prepared files wait together.');
        File.SetRange("Instance ID", Id);
        Assert.AreEqual(11, File.Count(), 'Every existing iteration is held, including those after the gap.');

        // [THEN] GetRun exposes all files in numeric iteration order, including 10 and 11.
        Expected := 0;
        if File.FindSet() then
            repeat
                Clear(Request);
                Request.Add('instanceId', Format(Id, 0, 4));
                Request.Add('stagingId', Format(File."Staging ID", 0, 4));
                View := CallGet(Request);
                Assert.AreEqual(1, View.GetInteger('total'), 'The complete one-row file is available for review.');
                View.GetArray('rows').Get(0, Row);
                Assert.AreEqual(Expected, Row.AsObject().GetInteger('iteration'), 'Held files follow numeric iteration order.');
                Expected += 1;
                if Expected = 1 then
                    Expected += 1;
            until File.Next() = 0;
        Assert.AreEqual(12, Expected, 'The last iteration is visible.');
        AssertDecision(Id, 'confirm', true);
        Instance.Get(Id);
        Assert.AreEqual(Instance.Status::"Waiting for Confirmation", Instance.Status, 'The saved run continues to the next step.');
        Clear(Request);
        Request.Add('instanceId', Format(Id, 0, 4));
        View := CallGet(Request);
        for Index := 0 to 11 do
            if Index <> 1 then begin
                Evaluate(NewId, View.GetObject('workspace').GetObject('30').GetObject(Format(Index, 0, 9)).GetText('stagingId'));
                Assert.IsTrue(Staging.Take(NewId, Blob), 'Every file after the gap is restored for the starter.');
                Blob.CreateInStream(InStr, TextEncoding::UTF8);
                Rows.ReadFrom(InStr);
                Rows.Get(0, Row);
                Assert.AreEqual(Index, Row.AsObject().GetInteger('iteration'), 'Each restored file keeps its original contents.');
            end;
        AssertDecision(Id, 'reject', true);
        Script.ResetScript();
        Lib.Cleanup(CodeTok);
    end;

    [Test]
    [HandlerFunctions('RunConfirmationMessage')]
    procedure Confirm469_AC05_RunNowExplainsConfirmationWait()
    var
        Playbook: Record "Playbook ori";
        Instance: Record "Playbook Instance ori";
        Card: TestPage "Playbook Card ori";
        Id: Guid;
    begin
        Build('', '', false, Id);
        Playbook.Get(CodeTok);
        Card.OpenEdit();
        Card.GoToRecord(Playbook);
        Card.RunNow.Invoke();
        Card.Close();
        Playbook.Get(CodeTok);
        Instance.Get(Playbook."Last Run Instance ID");
        Assert.AreEqual(Instance.Status::"Waiting for Confirmation", Instance.Status, 'Run Now reports a confirmation wait.');
        Lib.Cleanup(CodeTok);
    end;

    [MessageHandler]
    procedure RunConfirmationMessage(MessageText: Text[1024])
    begin
        if GlobalLanguage() = 1039 then
            Assert.AreEqual('Keðja XCONFIRM-469 bíður eftir svari í keyrsluskránni. Staðfestu eða hafnaðu tilbúnum gögnum þar.', MessageText, 'The localized message points to the answer in the execution log.')
        else
            Assert.AreEqual('Playbook XCONFIRM-469 is waiting for an answer in the execution log. Confirm or reject the prepared data there.', MessageText, 'The message points to the answer in the execution log.');
    end;

    [Test]
    procedure Confirm469_AC07_TenThousandRowsFromForEach()
    begin
        ConfirmTenThousandRows('{"files":"@collect:20"}', 'files');
    end;

    [Test]
    procedure Confirm549_AC07_DirectCollectSourcePath()
    begin
        ConfirmTenThousandRows('', '@collect:20');
    end;

    local procedure ConfirmTenThousandRows(FilesTemplate: Text; FilesSourcePath: Text[250])
    var
        Step: Record "Playbook Step ori";
        Mapping: Record "Playbook Transform ori";
        File: Record "Playbook Confirm File ori";
        Instance: Record "Playbook Instance ori";
        Log: Record "Playbook Step Log ori";
        Script: Codeunit "Condition Response Msg ori";
        Answers: List of [Text];
        Batches: JsonArray;
        Rows: JsonArray;
        Source: JsonObject;
        Row: JsonObject;
        Id: Guid;
        Batch: Integer;
        Index: Integer;
        TotalRows: Integer;
        TotalAmount: Decimal;
        RowToken: JsonToken;
        Response: JsonObject;
        Value: Text;
    begin
        Lib.CreatePlaybook(CodeTok);
        for Batch := 1 to 10 do begin
            Clear(Rows);
            for Index := 1 to 1000 do begin
                Clear(Row);
                Row.Add('line', Index);
                Row.Add('amount', Batch);
                Rows.Add(Row);
            end;
            Rows.WriteTo(Value);
            Batches.Add(Value);
        end;
        Source.Add('status', 'Success');
        Source.Add('batches', Batches);
        Source.WriteTo(Value);
        Answers.Add(Value);
        Script.Script('X469', Answers);
        Lib.AddStep(CodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.ConditionResponse", '{"step":"X469"}', 0, '', 0);
        Step.Get(CodeTok, 10);
        Step."Result Log Paths" := 'batches';
        Step.Modify();
        Lib.AddStep(CodeTok, 20, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Content.Convert", '{"text":"@_current","output":"staged","fileName":"X469.json","contentType":"application/json"}', 10, 'batches', 0);
        Step.Get(CodeTok, 20);
        Step."Result Log Paths" := 'stagingId';
        Step.Modify();
        Lib.AddStep(CodeTok, 30, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.ConditionResponse", '', 0, '', 0);
        Step.Get(CodeTok, 30);
        Step."Step Kind" := Step."Step Kind"::WaitForConfirmation;
        Step."Confirmation Files" := '20.stagingId';
        Step.Modify();
        Lib.AddStep(CodeTok, 40, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.ConditionResponse", FilesTemplate, 0, '', 0);
        Step.Get(CodeTok, 40);
        Step."Step Kind" := Step."Step Kind"::Transform;
        Step."Message Type" := Enum::"Message Type ori".FromInteger(0);
        Step.Modify();
        Mapping.Init();
        Mapping."Playbook Code" := CodeTok;
        Mapping."Step No." := 40;
        Mapping."Line No." := 10;
        Mapping."Source Path" := FilesSourcePath;
        Mapping."Target Path" := 'files';
        Mapping.Insert();
        Lib.AddStep(CodeTok, 50, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Content.Convert", '{"stagingId":"@_current.stagingId","output":"text"}', 40, 'files', 0);
        Lib.RunPlaybook(CodeTok, Id);
        File.SetRange("Instance ID", Id);
        Assert.AreEqual(10, File.Count(), 'Ten iteration files wait together.');
        if File.FindSet() then
            repeat
                TotalRows += File."Row Count";
            until File.Next() = 0;
        Assert.AreEqual(10000, TotalRows, 'Exactly 10,000 prepared rows.');
        AssertDecision(Id, 'confirm', true);
        Instance.Get(Id);
        Assert.AreEqual(Instance.Status::Completed, Instance.Status, 'One confirmation continues every file.');
        Log.SetRange("Instance ID", Id);
        Log.SetRange("Step No.", 50);
        Assert.AreEqual(10, Log.Count(), 'Each returned file is consumed once.');
        Batch := 0;
        if Log.FindSet() then
            repeat
                Batch += 1;
                Response.ReadFrom(Log.GetResponseReceived());
                Rows.ReadFrom(Response.GetText('text'));
                Assert.AreEqual(1000, Rows.Count(), 'Every consumed file retains 1,000 rows.');
                TotalAmount := 0;
                Index := 0;
                foreach RowToken in Rows do begin
                    Index += 1;
                    Assert.AreEqual(Index, RowToken.AsObject().GetInteger('line'), 'Row ordering is unchanged.');
                    Assert.AreEqual(Batch, RowToken.AsObject().GetInteger('amount'), 'Each original amount is unchanged.');
                    TotalAmount += RowToken.AsObject().GetDecimal('amount');
                end;
                Assert.AreEqual(Batch * 1000, TotalAmount, 'Per-file totals remain identical.');
            until Log.Next() = 0;
        Script.ResetScript();
        Lib.Cleanup(CodeTok);
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Confirm469_AC09_GetRunRestrictedPermissions()
    var
        Verify: Codeunit "Playbook Verify ori";
        Lower: Codeunit "Library - Lower Permissions";
        Findings: JsonArray;
        Id: Guid;
        Request: JsonObject;
        Response: JsonObject;
    begin
        Lower.SetOutsideO365Scope();
        Build('', '', false, Id);
        Lower.SetExactPermissionSet('BIFROST Full ori');
        Lower.AddPermissionSet('BIFROST API ori');
        Lower.AddPermissionSet('BIFROST Orchestr ori');
        Lower.AddPermissionSet('BIFROST PlaybAdm ori');
        Request.Add('instanceId', Format(Id, 0, 4));
        Response := CallGet(Request);
        Assert.AreEqual('Success', Response.GetText('status'), 'Restricted starter can inspect the prepared run.');
        Verify.GetFindings(CodeTok, Findings);
        Assert.IsFalse(HasFinding(Findings, 'ConfirmationInSyncEvent'), 'A playbook administrator can verify without the event administration role.');
        AssertDecision(Id, 'confirm', true);
        Lower.SetOutsideO365Scope();
        Lib.Cleanup(CodeTok);
    end;

    [Test]
    procedure Confirm469_AC09_BackgroundClaimIsOnce()
    var
        Playbook: Record "Playbook ori";
        Wait: Record "Playbook Wait ori";
        Entry: Record "Job Queue Entry";
        Instance: Record "Playbook Instance ori";
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Playbook Confirm Handler ori";
        WaitMgt: Codeunit "Playbook Wait Mgt ori";
        Request: JsonObject;
        Id: Guid;
        Skip: Boolean;
    begin
        Build('', '', true, Id);
        TempArgument.Init();
        TempArgument.Insert();
        Request.Add('instanceId', Format(Id, 0, 4));
        Request.Add('decision', 'confirm');
        Request.Add('background', true);
        TempArgument.SetRequestJson(Request);
        Handler.ExecuteResume(TempArgument);
        Assert.AreEqual('Success', TempArgument.GetResponseJson().GetText('status'), 'Background booking accepted.');
        Playbook.Get(CodeTok);
        Assert.AreEqual(Playbook."Last Run Status"::Running, Playbook."Last Run Status", 'A queued confirmed run no longer asks for an answer on its header.');
        Assert.AreEqual(Id, Playbook."Last Run Instance ID", 'The running header belongs to the confirmed instance.');
        Wait.Get(Id);
        Assert.AreEqual(Wait.Phase::"Confirmation Queued", Wait.Phase, 'Answer and booked job saved together.');
        Entry.Get(Wait."Job Queue Entry ID");
        Entry.Status := Entry.Status::"On Hold";
        Entry.Modify();
        Commit();
        Codeunit.Run(Codeunit::"Playbook Wait Job ori", Entry);
        Wait.Get(Id);
        Assert.AreEqual(20, Wait."Step No.", 'Background worker continues at the next step.');
        Assert.IsFalse(WaitMgt.ClaimForJob(Id, Entry.ID, Skip), 'Old job cannot claim the second wait.');
        Instance.Get(Id);
        Assert.AreEqual(Instance.Status::"Waiting for Confirmation", Instance.Status, 'Second confirmation still requires a new answer.');
        if Entry.Get(Entry.ID) then
            Entry.Delete(true);
        Lib.Cleanup(CodeTok);
    end;
    [Test]
    procedure Confirm469_AC08_DemoExampleEndToEnd()
    var
        Step: Record "Playbook Step ori";
        Mapping: Record "Playbook Transform ori";
        Instance: Record "Playbook Instance ori";
        Log: Record "Playbook Step Log ori";
        Id: Guid;
        Response: JsonObject;
    begin
        Lib.CreatePlaybook(CodeTok);
        Lib.AddStep(CodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Records.Get", '{"tableNo":18,"fieldNumbers":[1,2],"take":3}', 0, '', 0);
        Step.Get(CodeTok, 10);
        Step."Result Log Paths" := 'result';
        Step.Modify();
        Lib.AddStep(CodeTok, 20, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Content.Convert", '{"text":" @10.result","output":"staged","fileName":"demo-customers.json","contentType":"application/json"}', 0, '', 0);
        Step.Get(CodeTok, 20);
        Step."Result Log Paths" := 'stagingId';
        Step.Modify();
        Lib.AddStep(CodeTok, 30, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Content.Convert", '', 0, '', 0);
        Step.Get(CodeTok, 30);
        Step."Step Kind" := Step."Step Kind"::WaitForConfirmation;
        Step."Confirmation Title" := 'Review demo customers';
        Step."Confirmation Files" := '20.stagingId';
        Step.Modify();
        Lib.AddStep(CodeTok, 40, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Content.Convert", '{"stagingId":"@20.stagingId","output":"text"}', 0, '', 0);
        Step.Get(CodeTok, 40);
        Step."Result Log Paths" := 'text';
        Step.Modify();
        Lib.AddStep(CodeTok, 50, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Content.Convert", '{"rows":"@40.text"}', 0, '', 0);
        Step.Get(CodeTok, 50);
        Step."Step Kind" := Step."Step Kind"::Transform;
        Step."Message Type" := Enum::"Message Type ori".FromInteger(0);
        Step."Result Log Paths" := 'rows';
        Step.Modify();
        Mapping.Init();
        Mapping."Playbook Code" := CodeTok;
        Mapping."Step No." := 50;
        Mapping."Line No." := 10;
        Mapping."Source Path" := 'rows';
        Mapping."Target Path" := 'rows';
        Mapping.Operation := Mapping.Operation::"Parse JSON";
        Mapping.Insert();
        Lib.AddStep(CodeTok, 60, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Content.Convert", '{"rows":"@50.rows"}', 0, '', 0);
        Step.Get(CodeTok, 60);
        Step."Step Kind" := Step."Step Kind"::Transform;
        Step."Message Type" := Enum::"Message Type ori".FromInteger(0);
        Step.Modify();
        Mapping."Step No." := 60;
        Mapping."Target Path" := 'count';
        Mapping.Operation := Mapping.Operation::Count;
        Mapping.Insert();
        Lib.RunPlaybook(CodeTok, Id);
        Instance.Get(Id);
        Assert.AreEqual(Instance.Status::"Waiting for Confirmation", Instance.Status, 'Demo pauses with its prepared file.');
        AssertDecision(Id, 'confirm', true);
        Instance.Get(Id);
        Assert.AreEqual(Instance.Status::Completed, Instance.Status, 'Harmless demo completes.');
        Log.Get(Id, 60, 0);
        Response.ReadFrom(Log.GetResponseReceived());
        Assert.AreEqual(3, Response.GetInteger('count'), 'Demo consumed exactly the prepared three rows.');
        Lib.Cleanup(CodeTok);
    end;
    [Test]
    procedure Confirm469_AC04_BackgroundSessionCannotAnswer()
    var
        Marker: Record "Test Run Marker";
        Wait: Record "Playbook Wait ori";
        Id: Guid;
        ChildSession: Integer;
        Attempts: Integer;
    begin
        Build('', '', false, Id);
        Marker.Init();
        Marker.Source := Format(Id, 0, 4);
        Marker.Insert();
        Commit();
        Assert.IsTrue(Session.StartSession(ChildSession, Codeunit::"Condition Response Msg ori", CompanyName(), Marker), 'Child session starts as this starter.');
        repeat
            Sleep(100);
            Marker.Get(Marker."Entry No.");
            Attempts += 1;
        until (Marker.Source = 'Error') or (Attempts >= 150);
        Assert.AreEqual('Error', Marker.Source, 'Resume is refused in the actual background session.');
        Wait.Get(Id);
        Assert.AreEqual(Wait.Phase::Confirmation, Wait.Phase, 'Background refusal leaves the run waiting.');
        Marker.Delete();
        Lib.Cleanup(CodeTok);
    end;
    [Test]
    procedure Confirm511_AC07_StarterIsRecognisedByInitiatedByAlone()
    var
        Wait: Record "Playbook Wait ori";
        Id: Guid;
        Request: JsonObject;
    begin
        // [GIVEN] Another user confirmed an earlier step, so the saved wait carries that user.
        Build('', '', false, Id);
        Wait.Get(Id);
        Wait."User Security ID" := CreateGuid();
        Wait.Modify();
        Commit();
        // [THEN] The starter still reads and confirms the run.
        Request.Add('instanceId', Format(Id, 0, 4));
        Assert.AreEqual('Success', CallGet(Request).GetText('status'), 'The starter reads the run.');
        AssertDecision(Id, 'confirm', true);
        Lib.Cleanup(CodeTok);
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Confirm469_AC04_ForeignPageRejectPermission()
    var
        Wait: Record "Playbook Wait ori";
        Instance: Record "Playbook Instance ori";
        Lower: Codeunit "Library - Lower Permissions";
        Confirmation: Codeunit "Playbook Confirmation ori";
        Id: Guid;
        Refusal: Text;
    begin
        Lower.SetOutsideO365Scope();
        Build('', '', false, Id);
        Instance.Get(Id);
        Instance."Initiated By" := CreateGuid();
        Instance.Modify();
        Wait.Get(Id);
        Wait."User Security ID" := Instance."Initiated By";
        Wait.Modify();
        Commit();
        Lower.SetExactPermissionSet('BIFROST Full ori');
        Lower.AddPermissionSet('BIFROST API ori');
        Lower.AddPermissionSet('BIFROST PlaybVw ori');
        Assert.IsFalse(Confirmation.Answer(Id, 'reject', '', false, true, Refusal), 'Foreign page rejection requires the separate capability.');
        Lower.AddPermissionSet('BIFROST PlaybRej ori');
        Assert.IsFalse(Confirmation.Answer(Id, 'confirm', '', false, true, Refusal), 'Rejection capability never grants confirmation.');
        AssertDecision(Id, 'reject', false);
        Assert.IsTrue(Confirmation.Answer(Id, 'reject', 'X469 delegated rejection', false, true, Refusal), 'Permitted foreign user can reject only through the run log.');
        Lower.SetOutsideO365Scope();
        Instance.Get(Id);
        Assert.AreEqual(Instance.Status::Rejected, Instance.Status, 'Rejected run never continues.');
        Assert.AreEqual('Run log', Instance."Answer Source", 'Audit identifies the page channel.');
        AssertConfirmationHeader(Id, Instance.Status::Rejected);
        Lib.Cleanup(CodeTok);
    end;

    [Test]
    procedure Confirm469_AC05_ListDetailsAndAudit()
    var
        Runs: TestPage "Playbook Instances ori";
        Card: TestPage "Playbook Instance Card ori";
        Id: Guid;
    begin
        Build('', '', false, Id);
        Runs.OpenView();
        Runs.GoToKey(Id);
        Assert.AreEqual('Confirm prepared data', Runs.ConfirmationDetails.ConfirmationTitle.Value(), 'Selected run title is visible on the list.');
        Assert.IsTrue(Runs.ConfirmRun.Enabled(), 'List uses waiting action state.');
        Runs.Close();
        AssertDecision(Id, 'reject', true);
        Card.OpenView();
        Card.GoToKey(Id);
        Assert.AreEqual('X469 test answer', Card."Answer Reason".Value(), 'Answer audit remains visible after the wait ends.');
        Card.Close();
        Lib.Cleanup(CodeTok);
    end;

    /// <summary>Issue 535 AC1, AC2: a waiting run shows its confirmation and no answer; the second wait also keeps the first answer.</summary>
    [Test]
    procedure AC535_WaitingRunShowsConfirmationAndOnlyGivenAnswers()
    var
        Id: Guid;
    begin
        Build('', '', true, Id);
        AssertCardSections(Id, true, false, 'first wait');
        AssertDecision(Id, 'confirm', true);
        AssertCardSections(Id, true, true, 'second wait after one answer');
        AssertDecision(Id, 'confirm', true);
        AssertCardSections(Id, false, true, 'completed after two answers');
        Lib.Cleanup(CodeTok);
    end;

    /// <summary>Issue 535 AC2: a rejected run shows its answer.</summary>
    [Test]
    procedure AC535_RejectedRunShowsAnswer()
    var
        Id: Guid;
    begin
        Build('', '', false, Id);
        AssertDecision(Id, 'reject', true);
        AssertCardSections(Id, false, true, 'rejected');
        Lib.Cleanup(CodeTok);
    end;

    /// <summary>Issue 535 AC2: an expired confirmation was never answered, so no answer is shown.</summary>
    [Test]
    procedure AC535_ExpiredRunShowsNoAnswer()
    var
        Wait: Record "Playbook Wait ori";
        Instance: Record "Playbook Instance ori";
        Id: Guid;
    begin
        Build('', '', false, Id);
        Wait.Get(Id);
        Wait."Confirmation Expires At" := CurrentDateTime() - 1;
        Wait.Modify();
        Commit();
        AssertDecision(Id, 'confirm', false);
        Instance.Get(Id);
        Assert.AreEqual(Instance.Status::Cancelled, Instance.Status, 'The expired run is cancelled.');
        AssertCardSections(Id, false, false, 'expired');
        Lib.Cleanup(CodeTok);
    end;

    /// <summary>Issue 535 AC2, AC3: a completed run without a confirmation step shows neither section.</summary>
    [Test]
    procedure AC535_CompletedRunWithoutConfirmationShowsNeither()
    var
        Playbook: Record "Playbook ori";
        Instance: Record "Playbook Instance ori";
    begin
        CreatePlaybook(Playbook, false);
        RunAndRead(Playbook, GlobalLanguage());
        Instance.SetRange("Playbook Code", Playbook.Code);
        Instance.FindFirst();
        AssertCardSections(Instance.ID, false, false, 'completed without a confirmation');
        Library.Cleanup(Playbook.Code);
    end;

    /// <summary>Issue 535: the sections follow the same rules for a starter with restricted rights.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure AC535_RestrictedStarterSeesConfirmation()
    var
        Lower: Codeunit "Library - Lower Permissions";
        Id: Guid;
    begin
        Lower.SetOutsideO365Scope();
        Build('', '', false, Id);
        Lower.SetExactPermissionSet('BIFROST Full ori');
        Lower.AddPermissionSet('BIFROST API ori');
        Lower.AddPermissionSet('BIFROST Orchestr ori');
        Lower.AddPermissionSet('BIFROST PlaybAdm ori');
        AssertCardSections(Id, true, false, 'restricted starter, waiting');
        AssertDecision(Id, 'reject', true);
        AssertCardSections(Id, false, true, 'restricted starter, rejected');
        Lower.SetOutsideO365Scope();
        Lib.Cleanup(CodeTok);
    end;

    local procedure AssertCardSections(Id: Guid; ConfirmationShown: Boolean; AnswerShown: Boolean; Situation: Text)
    var
        Card: TestPage "Playbook Instance Card ori";
    begin
        Card.OpenView();
        Card.GoToKey(Id);
        Assert.AreEqual(ConfirmationShown, Card.ConfirmationTitle.Visible(), 'Confirmation title: ' + Situation);
        Assert.AreEqual(ConfirmationShown, Card.ConfirmationText.Visible(), 'Confirmation text: ' + Situation);
        Assert.AreEqual(ConfirmationShown, Card.ConfirmationExpiry.Visible(), 'Confirmation expiry: ' + Situation);
        Assert.AreEqual(ConfirmationShown, Card.ConfirmRun.Enabled(), 'Confirm action: ' + Situation);
        if ConfirmationShown then begin
            Assert.AreEqual('Confirm prepared data', Card.ConfirmationTitle.Value(), 'Title of the open confirmation: ' + Situation);
            Assert.AreEqual('Review files before continuing', Card.ConfirmationText.Value(), 'Text of the open confirmation: ' + Situation);
            Assert.AreNotEqual('', Card.ConfirmationExpiry.Value(), 'Expiry of the open confirmation: ' + Situation);
        end;
        Assert.AreEqual(AnswerShown, Card."Answered By".Visible(), 'Answered by: ' + Situation);
        Assert.AreEqual(AnswerShown, Card."Answered At".Visible(), 'Answered at: ' + Situation);
        Assert.AreEqual(AnswerShown, Card."Answer Reason".Visible(), 'Answer reason: ' + Situation);
        Assert.AreEqual(AnswerShown, Card."Answer Source".Visible(), 'Answer source: ' + Situation);
        if AnswerShown then
            Assert.AreEqual('X469 test answer', Card."Answer Reason".Value(), 'The given answer stays visible: ' + Situation);
        Card.Close();
    end;

    /// <summary>Issue 545 AC1, AC2: Answered By is empty while the first confirmation waits and is the answerer's user name afterwards.</summary>
    [Test]
    procedure AC545_AnsweredByShowsUserNameOnlyAfterConfirm()
    var
        Id: Guid;
    begin
        Build('', '', true, Id);
        AssertAnsweredBy(Id, '', 'first wait');
        AssertDecision(Id, 'confirm', true);
        AssertAnsweredBy(Id, CurrentUserName(), 'second wait keeps the first answer');
        Lib.Cleanup(CodeTok);
    end;

    /// <summary>Issue 545 AC2: a rejected run shows the user name of the user who rejected it.</summary>
    [Test]
    procedure AC545_AnsweredByShowsUserNameAfterReject()
    var
        Id: Guid;
    begin
        Build('', '', false, Id);
        AssertDecision(Id, 'reject', true);
        AssertAnsweredBy(Id, CurrentUserName(), 'rejected');
        Lib.Cleanup(CodeTok);
    end;

    /// <summary>Issue 545 AC3: an expired run was never answered, so no name is shown.</summary>
    [Test]
    procedure AC545_ExpiredRunHasNoAnsweredBy()
    var
        Wait: Record "Playbook Wait ori";
        Id: Guid;
    begin
        Build('', '', false, Id);
        Wait.Get(Id);
        Wait."Confirmation Expires At" := CurrentDateTime() - 1;
        Wait.Modify();
        Commit();
        AssertDecision(Id, 'confirm', false);
        AssertAnsweredBy(Id, '', 'expired');
        Lib.Cleanup(CodeTok);
    end;

    /// <summary>Issue 545: a deleted or unknown answerer is shown as empty, never as a security ID.</summary>
    [Test]
    procedure AC545_UnknownAnswererIsEmpty()
    var
        Instance: Record "Playbook Instance ori";
        Id: Guid;
    begin
        Build('', '', false, Id);
        AssertDecision(Id, 'reject', true);
        Instance.Get(Id);
        Instance."Answered By" := CreateGuid();
        Instance.Modify();
        AssertAnsweredBy(Id, '', 'unknown user');
        Lib.Cleanup(CodeTok);
    end;

    /// <summary>Issue 545 AC4: a user with only playbook view rights opens an answered run.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure AC545_ViewerOpensAnsweredRun()
    var
        Lower: Codeunit "Library - Lower Permissions";
        ExpectedName: Text;
        Id: Guid;
    begin
        Lower.SetOutsideO365Scope();
        Build('', '', false, Id);
        AssertDecision(Id, 'reject', true);
        ExpectedName := CurrentUserName();
        Lower.SetExactPermissionSet('BIFROST Full ori');
        Lower.AddPermissionSet('BIFROST API ori');
        Lower.AddPermissionSet('BIFROST PlaybVw ori');
        AssertAnsweredBy(Id, ExpectedName, 'viewer');
        Lower.SetOutsideO365Scope();
        Lib.Cleanup(CodeTok);
    end;

    local procedure CurrentUserName(): Text
    var
        User: Record User;
    begin
        User.Get(UserSecurityId());
        Assert.AreNotEqual('', User."User Name", 'The test user has a user name.');
        exit(User."User Name");
    end;

    local procedure AssertAnsweredBy(Id: Guid; ExpectedName: Text; Situation: Text)
    var
        Card: TestPage "Playbook Instance Card ori";
    begin
        Card.OpenView();
        Card.GoToKey(Id);
        Assert.AreEqual(ExpectedName, Card."Answered By".Value(), 'Answered By: ' + Situation);
        Card.Close();
    end;

    /// <summary>AC9: the card actions book the starter's continuation and reject the next wait.</summary>
    [Test]
    procedure Confirm469_AC09_CardAnswersContinueSameRun()
    begin
        VerifyPageAnswers(false, false);
    end;

    /// <summary>AC9: the list actions book the starter's continuation and reject the next wait.</summary>
    [Test]
    procedure Confirm469_AC09_ListAnswersContinueSameRun()
    begin
        VerifyPageAnswers(true, false);
    end;

    /// <summary>AC9: no task capability refuses background Resume without consuming the wait; both pages explain and continue inline.</summary>
    [Test]
    [HandlerFunctions('InlineContinuationMessage')]
    procedure Confirm469_AC09_NoJobPageFallback()
    begin
        VerifyPageAnswers(false, true);
        VerifyPageAnswers(true, true);
    end;

    /// <summary>Accepts the localized notice that the confirmed run continues in this session.</summary>
    [MessageHandler]
    procedure InlineContinuationMessage(MessageText: Text[1024])
    begin
        Assert.IsTrue(MessageText <> '', 'The page explains its inline continuation in the caller language.');
    end;

    local procedure VerifyPageAnswers(UseList: Boolean; ForceInline: Boolean)
    var
        Wait: Record "Playbook Wait ori";
        Entry: Record "Job Queue Entry";
        Instance: Record "Playbook Instance ori";
        TempArgument: Record "Message Argument ori" temporary;
        Hooks: Codeunit "Enqueue Playbook Tests";
        WaitMgt: Codeunit "Playbook Wait Mgt ori";
        Runs: TestPage "Playbook Instances ori";
        Card: TestPage "Playbook Instance Card ori";
        Id: Guid;
        Request: JsonObject;
    begin
        Build('', '', true, Id);
        if ForceInline then begin
            Hooks.SetHook(5);
            BindSubscription(Hooks);
            Assert.IsFalse(WaitMgt.CanBookJob(), 'The fixture removes task creation capability.');
            TempArgument.Init();
            TempArgument.Insert();
            Request.Add('instanceId', Format(Id, 0, 4));
            Request.Add('decision', 'confirm');
            Request.Add('background', true);
            TempArgument.SetRequestJson(Request);
            Dispatch.ExecuteInLanguage("Message Type ori"::"Orchestrator.Playbook.Resume", TempArgument, GlobalLanguage());
            Assert.AreEqual('Error', TempArgument.GetResponseJson().GetText('status'), 'Background Resume is refused before recording an answer.');
            TempArgument.Delete();
            Wait.Get(Id);
            Assert.AreEqual(Wait.Phase::Confirmation, Wait.Phase, 'A refused background answer leaves the run waiting.');
            Assert.IsTrue(IsNullGuid(Wait."Job Queue Entry ID"), 'A refused answer books no job.');
        end;
        if UseList then begin
            Runs.OpenView();
            Runs.GoToKey(Id);
            Runs.ConfirmRun.Invoke();
            Runs.Close();
        end else begin
            Card.OpenView();
            Card.GoToKey(Id);
            Card.ConfirmRun.Invoke();
            Card.Close();
        end;
        if not ForceInline then begin
            Wait.Get(Id);
            Assert.AreEqual(Wait.Phase::"Confirmation Queued", Wait.Phase, 'Page confirmation books the same run.');
            Entry.Get(Wait."Job Queue Entry ID");
            Entry.Status := Entry.Status::"On Hold";
            Entry.Modify();
            Commit();
            Codeunit.Run(Codeunit::"Playbook Wait Job ori", Entry);
        end;
        Wait.Get(Id);
        Assert.AreEqual(20, Wait."Step No.", 'The page continuation reaches the next confirmation exactly once.');
        if UseList then begin
            Runs.OpenView();
            Runs.GoToKey(Id);
            Runs.RejectRun.Invoke();
            Assert.IsFalse(Runs.ConfirmRun.Enabled(), 'The list disables answers after rejection.');
            Runs.Close();
        end else begin
            Card.OpenView();
            Card.GoToKey(Id);
            Card.RejectRun.Invoke();
            Assert.IsFalse(Card.ConfirmRun.Enabled(), 'The card disables answers after rejection.');
            Card.Close();
        end;
        Instance.Get(Id);
        Assert.AreEqual(Instance.Status::Rejected, Instance.Status, 'The page rejects the same saved run.');
        Assert.AreEqual('Run log', Instance."Answer Source", 'The permanent audit names the page channel.');
        Assert.IsFalse(Wait.Get(Id), 'Rejection deletes the saved state.');
        if Entry.Get(Entry.ID) then
            Entry.Delete(true);
        if ForceInline then
            UnbindSubscription(Hooks);
        Lib.Cleanup(CodeTok);
    end;

    [Test]
    procedure Confirm469_AC06_IndividualContextsAndLimits()
    var
        Step: Record "Playbook Step ori";
        Verify: Codeunit "Playbook Verify ori";
        Findings: JsonArray;
        Id: Guid;
        Kind: Integer;
    begin
        Build('', '', false, Id);
        Step.Get(CodeTok, 10);
        for Kind := 1 to 3 do begin
            Step."Iterate Array Path" := '';
            Step.Paged := false;
            Step."Commit After Step" := true;
            case Kind of
                1: Step."Iterate Array Path" := 'rows';
                2: Step.Paged := true;
                3: Step."Commit After Step" := false;
            end;
            Step.Modify();
            Clear(Findings);
            Verify.GetFindings(CodeTok, Findings);
            Assert.IsTrue(HasFinding(Findings, 'ConfirmationContextInvalid'), 'Each unsupported context is independently refused.');
        end;
        Step."Commit After Step" := true;
        Step."Confirmation Hours" := 1;
        Step.Modify();
        Clear(Findings);
        Verify.GetFindings(CodeTok, Findings);
        Assert.IsFalse(HasFinding(Findings, 'ConfirmationExpiryInvalid'), 'One hour is valid.');
        Step."Confirmation Hours" := 720;
        Step.Modify();
        Clear(Findings);
        Verify.GetFindings(CodeTok, Findings);
        Assert.IsFalse(HasFinding(Findings, 'ConfirmationExpiryInvalid'), 'Thirty days is valid.');
        Lib.Cleanup(CodeTok);
    end;

    [Test]
    procedure Confirm469_AC09_ZeroMaxAndPastEndPaging()
    var
        Id: Guid;
        FileId: Guid;
        Request: JsonObject;
        Response: JsonObject;
    begin
        FileId := Stage('[1,2,3]');
        Build('{"file":"' + Format(FileId, 0, 4) + '"}', '_initial.file', false, Id);
        Request.Add('instanceId', Format(Id, 0, 4));
        Request.Add('stagingId', Format(FileId, 0, 4));
        Request.Add('take', 0);
        Response := CallGet(Request);
        Assert.AreEqual(0, Response.GetInteger('returned'), 'Zero take returns no rows.');
        Assert.AreEqual(3, Response.GetInteger('total'), 'Zero take retains total.');
        Request.Replace('take', 1000);
        Request.Add('skip', 0);
        Response := CallGet(Request);
        Assert.AreEqual(3, Response.GetInteger('returned'), 'Maximum take is accepted.');
        Request.Replace('skip', 2147483647);
        Response := CallGet(Request);
        Assert.AreEqual(0, Response.GetInteger('returned'), 'Skip past end returns an empty page.');
        Request.Remove('take');
        Request.Replace('skip', 0);
        Response := CallGet(Request);
        Assert.AreEqual(100, Response.GetInteger('take'), 'Default take is 100.');
        Lib.Cleanup(CodeTok);
    end;

    [Test]
    procedure Confirm469_AC09_IncludeAndLargeWorkspace()
    var
        Wait: Record "Playbook Wait ori";
        Id: Guid;
        State: JsonObject;
        Workspace: JsonObject;
        Request: JsonObject;
        Response: JsonObject;
        Included: JsonArray;
    begin
        Build('', '', false, Id);
        Wait.Get(Id);
        State := Wait.GetState();
        Workspace := State.GetObject('workspace');
        Workspace.Add('large', PadStr('', 1048577, 'x'));
        State.Replace('workspace', Workspace);
        Wait.SetState(State);
        Wait."First Attempt At" := CurrentDateTime();
        Wait.Modify();
        Commit();
        Request.Add('instanceId', Format(Id, 0, 4));
        Response := CallGet(Request);
        Assert.AreEqual('Success', Response.GetText('status'), 'Large workspace gives metadata rather than truncation.');
        Assert.IsFalse(Response.Contains('workspace'), 'Oversized workspace is omitted.');
        Assert.IsTrue(Response.GetInteger('workspaceSize') > 1048576, 'Complete workspace size is reported.');
        Assert.IsTrue(Response.Contains('nextStep'), 'Large workspace has an actionable next step.');
        Included.Add('files');
        Request.Add('include', Included);
        Response := CallGet(Request);
        Assert.IsTrue(Response.Contains('files'), 'Files-only request remains usable.');
        Assert.IsFalse(Response.Contains('workspace'), 'Files-only excludes workspace.');
        Clear(Included);
        Request.Replace('include', Included);
        Response := CallGet(Request);
        Assert.IsFalse(Response.Contains('files'), 'Empty include requests summary only.');
        Included.Add('invalid');
        Request.Replace('include', Included);
        Response := CallGet(Request);
        Assert.AreEqual('Error', Response.GetText('status'), 'Unknown include refused.');
        Request.Replace('include', 'files');
        Response := CallGet(Request);
        Assert.AreEqual('Error', Response.GetText('status'), 'Scalar include refused.');
        Lib.Cleanup(CodeTok);
    end;

    [Test]
    procedure Confirm469_AC09_ResumeParameterShapes()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Playbook Confirm Handler ori";
        Request: JsonObject;
        Id: Guid;
        Index: Integer;
    begin
        Build('', '', false, Id);
        Request.Add('instanceId', Format(Id, 0, 4));
        TempArgument.Init();
        TempArgument.Insert();
        for Index := 1 to 6 do begin
            case Index of
                1: Request.Add('decision', '');
                2: Request.Replace('decision', 'yes');
                3: Request.Replace('decision', 1);
                4: begin
                    Request.Replace('decision', 'confirm');
                    Request.Add('reason', PadStr('', 2049, 'x'));
                end;
                5: Request.Replace('reason', 123);
                6: begin
                    Request.Remove('reason');
                    Request.Add('background', 'true');
                end;
            end;
            TempArgument.DeleteAll();
            Clear(TempArgument);
            TempArgument.Init();
            TempArgument.Insert();
            TempArgument.SetRequestJson(Request);
            Handler.ExecuteResume(TempArgument);
            Assert.AreEqual('Error', TempArgument.GetResponseJson().GetText('status'), 'Invalid answer shape leaves run waiting.');
        end;
        TempArgument.DeleteAll();
        Clear(TempArgument);
        TempArgument.Init();
        TempArgument.Insert();
        Clear(Request);
        Request.Add('instanceId', Format(Id, 0, 4));
        Request.Add('decision', 'confirm');
        Request.Add('background', false);
        Request.Replace('decision', 'reject');
        Request.Add('reason', PadStr('', 2048, 'x'));
        TempArgument.SetRequestJson(Request);
        Handler.ExecuteResume(TempArgument);
        Assert.AreEqual('Success', TempArgument.GetResponseJson().GetText('status'), 'Maximum reason length is accepted. ' + TempArgument.GetResponseJson().GetText('error'));
        Lib.Cleanup(CodeTok);
    end;

    [Test]
    procedure Confirm469_AC07_ReturnFailureRollsBack()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Wait: Record "Playbook Wait ori";
        File: Record "Playbook Confirm File ori";
        Instance: Record "Playbook Instance ori";
        Script: Codeunit "Condition Response Msg ori";
        Handler: Codeunit "Playbook Confirm Handler ori";
        Request: JsonObject;
        Id: Guid;
        FileId: Guid;
    begin
        FileId := Stage('[1,2,3]');
        Build('{"file":"' + Format(FileId, 0, 4) + '"}', '_initial.file', false, Id);
        Script.FailConfirmationClaim(Id);
        Request.Add('instanceId', Format(Id, 0, 4));
        Request.Add('decision', 'confirm');
        TempArgument.Init();
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
        Commit();
        asserterror Handler.ExecuteResume(TempArgument);
        Assert.ExpectedError('X469 claim failure');
        Wait.Get(Id);
        Assert.AreEqual(Wait.Phase::Confirmation, Wait.Phase, 'Failed move-back leaves the run waiting.');
        Instance.Get(Id);
        Assert.AreEqual(0DT, Instance."Answered At", 'Failed answer has no audit write.');
        File.SetRange("Instance ID", Id);
        Assert.AreEqual(1, File.Count(), 'Protected file survives rollback.');
        AssertDecision(Id, 'reject', true);
        Script.ResetScript();
        Lib.Cleanup(CodeTok);
    end;

    [Test]
    procedure Confirm469_AC02_StagingRetentionDuringWait()
    var
        Wait: Record "Playbook Wait ori";
        Policy: Record "Retention Policy Setup";
        ApplyPolicy: Codeunit "Apply Retention Policy";
        PolicyMgt: Codeunit "Retention Policy Setup";
        Allowed: Codeunit "Reten. Pol. Allowed Tables";
        Staging: Codeunit "Blob Staging ori";
        CreatedPolicy: Boolean;
        Filters: JsonArray;
        Id: Guid;
        FileId: Guid;
        ReturnedId: Guid;
    begin
        FileId := Stage('[1,2,3]');
        Build('{"file":"' + Format(FileId, 0, 4) + '"}', '_initial.file', true, Id);
        Assert.IsFalse(Staging.Exists(FileId), 'Named file is outside staging before retention.');
        if not Policy.Get(10078382) then begin
            Allowed.AddAllowedTable(10078382, 2000000001, 7,
                Enum::"Reten. Pol. Filtering"::"Blob Staging ori", Enum::"Reten. Pol. Deleting"::Default, Filters);
            Policy.Init();
            Policy.Validate("Table Id", 10078382);
            Policy.Validate("Date Field No.", 2000000001);
            Policy.Validate("Retention Period", PolicyMgt.FindOrCreateRetentionPeriod(Enum::"Retention Period Enum"::"1 Week"));
            Policy.Validate(Enabled, true);
            Policy.Insert(true);
            CreatedPolicy := true;
        end;
        Commit();
        ApplyPolicy.ApplyRetentionPolicy(Policy, false);
        AssertDecision(Id, 'confirm', true);
        Wait.Get(Id);
        Evaluate(ReturnedId, Wait.GetState().GetObject('workspace').GetObject('_initial').GetText('file'));
        Consume(ReturnedId);
        Lib.Cleanup(CodeTok);
        if CreatedPolicy then
            Policy.Delete(true);
    end;

    [Test]
    procedure Confirm469_AC10_PublicReadExportCopyRefused()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Mapping: Record "Copy Table Mapping ori";
        Rule: Record "Copy Field Rule ori";
        Exporter: Codeunit "Table JSON Export ori";
        CopyLib: Codeunit "Data Copy Tests ori";
        Tables: List of [Integer];
        Fields: List of [Integer];
        Types: List of [Enum "Message Type ori"];
        Kind: Enum "Message Type ori";
        Request: JsonObject;
        Response: JsonObject;
        TableNo: Integer;
    begin
        Mapping.SetRange(Code, 'BIFT-285');
        Mapping.SetFilter("Source Table ID", '%1|%2', Database::"Playbook Confirm File ori", Database::"Playbook Wait ori");
        if Mapping.FindSet() then
            repeat
                Rule.SetRange("Mapping ID", Mapping.ID);
                Rule.DeleteAll(false);
                Mapping.Delete(false);
            until Mapping.Next() = 0;
        Mapping.Reset();
        CopyLib.MsgSetup(Mapping, 2);
        Tables.Add(Database::"Playbook Confirm File ori");
        Tables.Add(Database::"Playbook Wait ori");
        Types.Add("Message Type ori"::"Data.Records.Get");
        Types.Add("Message Type ori"::"Data.RecordIds.Get");
        Types.Add("Message Type ori"::"CSV.Records.Get");
        foreach TableNo in Tables do begin
            foreach Kind in Types do begin
                Clear(Request);
                Request.Add('tableNo', TableNo);
                Request.Add('take', 1);
                Request.Add('search', 'X469');
                TempArgument.DeleteAll();
                Clear(TempArgument);
                TempArgument.Init();
                TempArgument.Insert();
                TempArgument.SetRequestJson(Request);
                Dispatch.ExecuteInLanguage(Kind, TempArgument, GlobalLanguage());
                Response := TempArgument.GetResponseJson();
                Assert.AreEqual('Error', Response.GetText('status'), 'Generic row, id and CSV read entry points refuse protected tables.');
            end;
            Commit();
            asserterror Exporter.ExportTable(TableNo, '', Fields);
            Assert.IsTrue(GetLastErrorText() <> '', 'Table JSON export refuses protected content.');
            Mapping.Get(Mapping.ID);
            Mapping."Source Table ID" := TableNo;
            Mapping.Modify();
            Commit();
            Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", CopyLib.MsgRequest(Mapping.Code, 'schema'));
            CopyLib.MsgAssertRefused(Response, 'Policy');
            Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLib.MsgConfirm(Mapping, 2));
            CopyLib.MsgAssertRefused(Response, 'Policy');
        end;
        Mapping.Get(Mapping.ID);
        Rule.SetRange("Mapping ID", Mapping.ID);
        Rule.DeleteAll(false);
        Mapping.Delete(false);
        CopyLib.MsgCleanup();
    end;

    [Test]
    procedure Confirm469_AC02_ContinueFromDifferentSession()
    var
        Marker: Record "Test Run Marker";
        Step: Record "Playbook Step ori";
        Wait: Record "Playbook Wait ori";
        Instance: Record "Playbook Instance ori";
        Id: Guid;
        ChildSession: Integer;
        Attempts: Integer;
        State: JsonObject;
    begin
        Lib.CreatePlaybook('X469-SESSION');
        Step.Init();
        Step."Playbook Code" := 'X469-SESSION';
        Step."Step No." := 10;
        Step."Step Kind" := Step."Step Kind"::WaitForConfirmation;
        Step.Insert();
        Marker.Init();
        Marker.Source := 'X469PREPARE';
        Marker.Insert();
        Commit();
        Assert.IsTrue(Session.StartSession(ChildSession, Codeunit::"Condition Response Msg ori", CompanyName(), Marker), 'A separate session prepares the run.');
        repeat
            Sleep(100);
            Marker.Get(Marker."Entry No.");
            Attempts += 1;
        until (Marker.Source <> 'X469PREPARE') or (Attempts >= 150);
        Assert.IsTrue(Evaluate(Id, Marker.Source), 'Separate preparer persisted a run ID.');
        Wait.Get(Id);
        State := Wait.GetState();
        Assert.AreNotEqual(SessionId(), State.GetObject('workspace').GetObject('_initial').GetInteger('preparedSession'), 'Confirmation uses a genuinely different server session.');
        AssertDecision(Id, 'confirm', true);
        Instance.Get(Id);
        Assert.AreEqual(Instance.Status::Completed, Instance.Status, 'Only database state is needed to continue.');
        Marker.Delete();
        Lib.Cleanup('X469-SESSION');
    end;

    /// <summary>Files created after the wait need no retention claim and can be read after confirmation.</summary>
    [Test]
    procedure Confirm469_AC06_FileCreatedAfterWait()
    var
        Step: Record "Playbook Step ori";
        Instance: Record "Playbook Instance ori";
        TempArgument: Record "Message Argument ori" temporary;
        Verify: Codeunit "Playbook Verify ori";
        Handler: Codeunit "Playbook Msg Handler ori";
        Findings: JsonArray;
        Request: JsonObject;
        Response: JsonObject;
        Id: Guid;
    begin
        Build('', '', false, Id);
        Lib.AddStep(CodeTok, 20, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Content.Convert", '{"text":"prepared after confirmation","output":"staged","fileName":"X469-later.txt"}', 0, '', 0);
        Step.Get(CodeTok, 20);
        Step."Result Log Paths" := 'stagingId';
        Step.Modify();
        Lib.AddStep(CodeTok, 30, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Content.Convert", '{"stagingId":"@20.stagingId","output":"text"}', 0, '', 0);
        Lib.AddStatusSuccessCondition(CodeTok, 20);
        Lib.AddStatusSuccessCondition(CodeTok, 30);
        Verify.GetFindings(CodeTok, Findings);
        Assert.IsFalse(HasFinding(Findings, 'ConfirmationFileNotNamed'), 'A file created after the wait cannot expire during that wait.');
        Commit();
        TempArgument.Init();
        TempArgument.Insert();
        Request.Add('playbookCode', CodeTok);
        TempArgument.SetRequestJson(Request);
        Handler.ExecuteRun(TempArgument);
        Response := TempArgument.GetResponseJson();
        Assert.AreEqual('Success', Response.GetText('status'), 'Run accepts the playbook without ignoring warnings.');
        Evaluate(Id, Response.GetText('instanceId'));
        Instance.Get(Id);
        Assert.AreEqual(Instance.Status::"Waiting for Confirmation", Instance.Status, 'Run waits before creating the file.');
        AssertDecision(Id, 'confirm', true);
        Instance.Get(Id);
        Assert.AreEqual(Instance.Status::Completed, Instance.Status, 'Confirmation continues through file creation and consumption.');
        Lib.Cleanup(CodeTok);
    end;

    /// <summary>Earlier and initial files still need retention; iteration references use their producer step.</summary>
    [Test]
    procedure Confirm469_AC06_FileRetentionBoundaries()
    var
        Step: Record "Playbook Step ori";
        Verify: Codeunit "Playbook Verify ori";
        Findings: JsonArray;
        Id: Guid;
    begin
        Build('', '', false, Id);
        Lib.AddStep(CodeTok, 5, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Content.Convert", '{"text":"before wait","output":"staged"}', 0, '', 0);
        Lib.AddStep(CodeTok, 20, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Content.Convert", '{"stagingId":"@5.stagingId","output":"text"}', 0, '', 0);
        Verify.GetFindings(CodeTok, Findings);
        Assert.IsTrue(HasFinding(Findings, 'ConfirmationFileNotNamed'), 'A file produced before the wait must be retained.');
        Step.Get(CodeTok, 10);
        Step."Confirmation Files" := '5.stagingId';
        Step.Modify();
        Verify.GetFindings(CodeTok, Findings);
        Assert.IsFalse(HasFinding(Findings, 'ConfirmationFileNotNamed'), 'Naming the earlier file removes the retention warning.');
        Step.Get(CodeTok, 20);
        Step.SetRequestTemplate('{"stagingId":"@_initial.file","output":"text"}');
        Step.Modify();
        Verify.GetFindings(CodeTok, Findings);
        Assert.IsTrue(HasFinding(Findings, 'ConfirmationFileNotNamed'), 'An initial file still needs retention.');
        Step.SetRequestTemplate('{"stagingId":"@5.@_iter.stagingId","output":"text"}');
        Step."Iterate Source Step No." := 5;
        Step.Modify();
        Verify.GetFindings(CodeTok, Findings);
        Assert.IsFalse(HasFinding(Findings, 'ConfirmationFileNotNamed'), 'An iteration reference to the named earlier producer is retained.');
        Lib.AddStep(CodeTok, 15, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Content.Convert", '{"text":"after wait","output":"staged"}', 0, '', 0);
        Step.Get(CodeTok, 20);
        Step."Iterate Source Step No." := 15;
        Step.SetRequestTemplate('{"stagingId":"@15.@_iter.stagingId","output":"text"}');
        Step.Modify();
        Verify.GetFindings(CodeTok, Findings);
        Assert.IsFalse(HasFinding(Findings, 'ConfirmationFileNotNamed'), 'Iteration files produced after the wait need no retention.');
        Lib.Cleanup(CodeTok);
    end;

    /// <summary>Documented numbered iteration references pass Run and consume every held file.</summary>
    [Test]
    procedure Confirm469_AC06_NumberedIterationFiles()
    begin
        CheckIteratedConfirmationFiles(false);
    end;

    /// <summary>Current items retain their file origin through a Transform collecting the producer.</summary>
    [Test]
    procedure Confirm469_AC06_CollectedCurrentFiles()
    begin
        CheckIteratedConfirmationFiles(true);
    end;

    local procedure CheckIteratedConfirmationFiles(Collected: Boolean)
    var
        Step: Record "Playbook Step ori";
        Mapping: Record "Playbook Transform ori";
        Instance: Record "Playbook Instance ori";
        File: Record "Playbook Confirm File ori";
        Log: Record "Playbook Step Log ori";
        TempArgument: Record "Message Argument ori" temporary;
        Verify: Codeunit "Playbook Verify ori";
        Handler: Codeunit "Playbook Msg Handler ori";
        Findings: JsonArray;
        Request: JsonObject;
        Response: JsonObject;
        ResponseText: Text;
        Id: Guid;
    begin
        // [GIVEN] Two files prepared by forEach before one confirmation.
        Lib.CreatePlaybook(CodeTok);
        Lib.AddStep(CodeTok, 10, "Playbook Step Type ori"::Action, Enum::"Message Type ori".FromInteger(0), '{"batches":[{"text":"first file"},{"text":"second file"}]}', 0, '', 0);
        Step.Get(CodeTok, 10);
        Step."Step Kind" := Step."Step Kind"::Transform;
        Step."Result Log Paths" := 'batches';
        Step.Modify();
        Mapping.Init();
        Mapping."Playbook Code" := CodeTok;
        Mapping."Step No." := 10;
        Mapping."Line No." := 10;
        Mapping."Source Path" := 'batches';
        Mapping."Target Path" := 'batches';
        Mapping.Insert();
        Lib.AddStep(CodeTok, 20, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Content.Convert", '{"text":"@_current.text","output":"staged","fileName":"X469-iter.txt"}', 10, 'batches', 0);
        Step.Get(CodeTok, 20);
        Step."Result Log Paths" := 'stagingId';
        Step.Modify();
        Lib.AddStep(CodeTok, 30, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.ConditionResponse", '', 0, '', 0);
        Step.Get(CodeTok, 30);
        Step."Step Kind" := Step."Step Kind"::WaitForConfirmation;
        Step.Modify();
        if Collected then begin
            Lib.AddStep(CodeTok, 40, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.ConditionResponse", '{"files":"@collect:20"}', 0, '', 0);
            Step.Get(CodeTok, 40);
            Step."Step Kind" := Step."Step Kind"::Transform;
            Step."Message Type" := Enum::"Message Type ori".FromInteger(0);
            Step.Modify();
            Mapping.Init();
            Mapping."Playbook Code" := CodeTok;
            Mapping."Step No." := 40;
            Mapping."Line No." := 10;
            Mapping."Source Path" := 'files';
            Mapping."Target Path" := 'files';
            Mapping.Insert();
            Lib.AddStep(CodeTok, 50, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Content.Convert", '{"stagingId":"@_current.stagingId","output":"text"}', 40, 'files', 0);
        end else
            Lib.AddStep(CodeTok, 50, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Content.Convert", '{"stagingId":"@20.@_iter.stagingId","output":"text"}', 10, 'batches', 0);
        Lib.AddStatusSuccessCondition(CodeTok, 20);
        Lib.AddStatusSuccessCondition(CodeTok, 50);
        // [WHEN] Verify checks the consumer before and after naming the producer's files.
        Verify.GetFindings(CodeTok, Findings);
        Assert.IsTrue(HasFinding(Findings, 'ConfirmationFileNotNamed'), 'An earlier producer still needs retention, even through collect after the wait.');
        Step.Get(CodeTok, 30);
        Step."Confirmation Files" := '20.stagingId';
        Step.Modify();
        Verify.GetFindings(CodeTok, Findings);
        Assert.IsFalse(HasFinding(Findings, 'ConfirmationFileNotNamed'), 'The documented iteration form names the retained producer.');
        // [THEN] Public Run accepts without ignoreWarnings and Resume consumes both original files.
        Commit();
        TempArgument.Init();
        TempArgument.Insert();
        Request.Add('playbookCode', CodeTok);
        TempArgument.SetRequestJson(Request);
        Handler.ExecuteRun(TempArgument);
        Response := TempArgument.GetResponseJson();
        Response.WriteTo(ResponseText);
        Assert.AreEqual('Success', Response.GetText('status'), 'Run accepts named iteration files without warning overrides: ' + ResponseText);
        Evaluate(Id, Response.GetText('instanceId'));
        File.SetRange("Instance ID", Id);
        Assert.AreEqual(2, File.Count(), 'Both original files are held together.');
        AssertDecision(Id, 'confirm', true);
        Instance.Get(Id);
        Assert.AreEqual(Instance.Status::Completed, Instance.Status, 'Both documented iteration forms complete after confirmation.');
        Log.SetRange("Instance ID", Id);
        Log.SetRange("Step No.", 50);
        Assert.AreEqual(2, Log.Count(), 'Each held file is consumed exactly once.');
        Log.FindFirst();
        Response.ReadFrom(Log.GetResponseReceived());
        Assert.AreEqual('first file', Response.GetText('text'), 'First file bytes survive the wait.');
        Log.FindLast();
        Response.ReadFrom(Log.GetResponseReceived());
        Assert.AreEqual('second file', Response.GetText('text'), 'Second file bytes survive the wait.');
        Lib.Cleanup(CodeTok);
    end;

    /// <summary>Nested attachments warn once per consumer; unknown current-item origins are not guessed.</summary>
    [Test]
    procedure Confirm469_AC06_NestedAndUnknownFiles()
    var
        Step: Record "Playbook Step ori";
        Verify: Codeunit "Playbook Verify ori";
        Findings: JsonArray;
        Id: Guid;
    begin
        // [GIVEN] A prior producer and a file reference inside nested objects and arrays.
        Build('', '', false, Id);
        Lib.AddStep(CodeTok, 5, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Content.Convert", '{"text":"before wait","output":"staged"}', 0, '', 0);
        Lib.AddStep(CodeTok, 20, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.ConditionResponse", '{"message":{"attachments":[{"metadata":{"stagingId":null}},{"stagingId":"@5.stagingId"}]}}', 0, '', 0);
        // [WHEN] Verify checks unnamed, named and initial nested files.
        Verify.GetFindings(CodeTok, Findings);
        Assert.IsTrue(HasFinding(Findings, 'ConfirmationFileNotNamed'), 'Nested attachments require the same retention as root files.');
        Step.Get(CodeTok, 10);
        Step."Confirmation Files" := '5.stagingId';
        Step.Modify();
        Verify.GetFindings(CodeTok, Findings);
        Assert.IsFalse(HasFinding(Findings, 'ConfirmationFileNotNamed'), 'Naming a nested file removes the warning.');
        Step.Get(CodeTok, 20);
        Step.SetRequestTemplate('{"attachments":[{"stagingId":"@_initial.file"}]}');
        Step.Modify();
        Verify.GetFindings(CodeTok, Findings);
        Assert.IsTrue(HasFinding(Findings, 'ConfirmationFileNotNamed'), 'Nested initial files still require retention.');
        Step.SetRequestTemplate('{"attachments":[{"stagingId":"@_current.stagingId"}]}');
        Step."Iterate Source Step No." := 5;
        Step."Iterate Array Path" := 'files';
        Step.Modify();
        // [THEN] An opaque action response cannot prove that its current item is an unretained file.
        Verify.GetFindings(CodeTok, Findings);
        Assert.IsFalse(HasFinding(Findings, 'ConfirmationFileNotNamed'), 'An unknown current-item origin is not guessed.');
        Lib.Cleanup(CodeTok);
    end;

    [Test]
    procedure Confirm469_AC06_ChildEventAndUnnamedFiles()
    var
        EventSetup: Record "Playbook Event ori";
        Step: Record "Playbook Step ori";
        Verify: Codeunit "Playbook Verify ori";
        Findings: JsonArray;
        Id: Guid;
    begin
        Build('', '', false, Id);
        Lib.AddStep(CodeTok, 20, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Content.Convert", '{"stagingId":"@_initial.file","output":"text"}', 0, '', 0);
        Verify.GetFindings(CodeTok, Findings);
        Assert.IsTrue(HasFinding(Findings, 'ConfirmationFileNotNamed'), 'Later unnamed file reference is reported.');
        Step.Get(CodeTok, 10);
        Step."Confirmation Files" := '_initial.file';
        Step.Modify();
        Verify.GetFindings(CodeTok, Findings);
        Assert.IsFalse(HasFinding(Findings, 'ConfirmationFileNotNamed'), 'Naming the later file removes that warning.');
        EventSetup.Init();
        EventSetup.Code := 'X469-SYNC';
        EventSetup."Playbook Code" := CodeTok;
        EventSetup."Run Mode" := EventSetup."Run Mode"::Sync;
        EventSetup.Enabled := true;
        EventSetup.Insert();
        Verify.GetFindings(CodeTok, Findings);
        Assert.IsTrue(HasFinding(Findings, 'ConfirmationInSyncEvent'), 'Verify reports confirmation in an enabled immediate event.');
        EventSetup.Delete();
        Lib.CreatePlaybook('X469-PARENT');
        Lib.AddStep('X469-PARENT', 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.Playbook.Run", '{"playbookCode":"XCONFIRM-469"}', 0, '', 0);
        Verify.GetFindings('X469-PARENT', Findings);
        Assert.IsTrue(HasFinding(Findings, 'ConfirmationInSubPlaybook'), 'Verify reports a child that needs confirmation.');
        Lib.Cleanup('X469-PARENT');
        Lib.Cleanup(CodeTok);
    end;

    [Test]
    [HandlerFunctions('OtherStarterYes')]
    procedure Confirm511_AC01_OtherUserConfirmsFromListThenStarterFromCard()
    var
        Instance: Record "Playbook Instance ori";
        Wait: Record "Playbook Wait ori";
        Log: Record "Playbook Step Log ori";
        Runs: TestPage "Playbook Instances ori";
        Card: TestPage "Playbook Instance Card ori";
        Starter: Guid;
        Id: Guid;
    begin
        // [GIVEN] Another user's run with two confirmation steps.
        Build('', '', true, Id);
        Starter := MakeForeign(Id);
        // [WHEN] A user with the right confirms from the list and accepts the question.
        Runs.OpenView();
        Runs.GoToKey(Id);
        Runs.ConfirmRun.Invoke();
        Runs.Close();
        // [THEN] The saved wait and its job belong to the confirmer, the starter stays, and the log names both.
        Wait.Get(Id);
        Assert.AreEqual(UserSecurityId(), Wait."User Security ID", 'The rest of the run belongs to the confirmer.');
        Instance.Get(Id);
        Assert.AreEqual(Starter, Instance."Initiated By", 'Initiated By never changes.');
        Assert.AreEqual(UserSecurityId(), Instance."Answered By", 'The confirmer is recorded.');
        Assert.AreNotEqual(0DT, Instance."Answered At", 'The time is recorded.');
        Log.Get(Id, 10, 0);
        Assert.IsTrue(Log."Confirmation Note".Contains(UserId()), 'The step log names the confirmer.');
        // [WHEN] The job continues the run to the second confirmation step.
        RunWaitJob(Id);
        Wait.Get(Id);
        Assert.AreEqual(20, Wait."Step No.", 'The job of the confirmer continued the run once.');
        // [THEN] The starter answers the second one, without a question.
        Instance.Get(Id);
        Instance."Initiated By" := UserSecurityId();
        Instance.Modify();
        Commit();
        Card.OpenView();
        Card.GoToKey(Id);
        Card.ConfirmRun.Invoke();
        Card.Close();
        RunWaitJob(Id);
        Instance.Get(Id);
        Assert.AreEqual(Instance.Status::Completed, Instance.Status, 'Both confirmations completed the run.');
        Log.Get(Id, 20, 0);
        Lib.Cleanup(CodeTok);
    end;

    [Test]
    [HandlerFunctions('OtherStarterNo')]
    procedure Confirm511_AC01_DeclinedQuestionRunsNothing()
    var
        Wait: Record "Playbook Wait ori";
        Card: TestPage "Playbook Instance Card ori";
        Id: Guid;
    begin
        Build('', '', false, Id);
        MakeForeign(Id);
        Card.OpenView();
        Card.GoToKey(Id);
        Card.ConfirmRun.Invoke();
        Card.Close();
        Wait.Get(Id);
        Assert.AreEqual(Wait.Phase::Confirmation, Wait.Phase, 'No answer was recorded.');
        Lib.Cleanup(CodeTok);
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Confirm511_AC02_AC03_OnlyTheConfirmRightConfirmsAndSeesTheWorkspace()
    var
        Instance: Record "Playbook Instance ori";
        Confirmation: Codeunit "Playbook Confirmation ori";
        Lower: Codeunit "Library - Lower Permissions";
        Title: Text;
        Body: Text;
        Workspace: Text;
        Refusal: Text;
        Expiry: DateTime;
        PreparedAt: DateTime;
        Id: Guid;
    begin
        Lower.SetOutsideO365Scope();
        Build('{"apiKey":"X511-secret-value","note":"X511-visible"}', '', false, Id);
        MakeForeign(Id);
        Lower.SetExactPermissionSet('BIFROST Full ori');
        Lower.AddPermissionSet('BIFROST API ori');
        Lower.AddPermissionSet('BIFROST PlaybRej ori');
        // [THEN] The reject right alone neither confirms nor shows the workspace.
        Assert.IsFalse(Confirmation.Answer(Id, 'confirm', '', false, true, Refusal), 'The reject right does not confirm.');
        Assert.IsTrue(Refusal.Contains('Bifrost Confirm Prepared Runs') or Refusal.Contains('Bifröst staðfesta tilbúnar keyrslur'), Refusal);
        Confirmation.GetPageDetails(Id, Title, Body, Expiry, Workspace, PreparedAt);
        Assert.AreEqual('', Workspace, 'No workspace without the confirm right.');
        // [THEN] The confirm right shows the same text and the masked workspace.
        Lower.AddPermissionSet('BIFROST PlaybCnf ori');
        Confirmation.GetPageDetails(Id, Title, Body, Expiry, Workspace, PreparedAt);
        Assert.AreEqual('Confirm prepared data', Title, 'Title is shown.');
        Assert.IsTrue(Workspace.Contains('X511-visible'), 'The workspace is shown.');
        Assert.IsFalse(Workspace.Contains('X511-secret-value'), 'Masked values stay masked.');
        // [THEN] The message type still answers the starter only.
        AssertDecision(Id, 'confirm', false);
        Assert.IsTrue(Confirmation.Answer(Id, 'confirm', '', false, true, Refusal), Refusal);
        Lower.SetOutsideO365Scope();
        Instance.Get(Id);
        Assert.AreEqual(Instance.Status::Completed, Instance.Status, 'The run continued with the confirmer''s rights.');
        Lib.Cleanup(CodeTok);
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Confirm511_AC04_StepWithoutTheConfirmersRightFailsAndIsLogged()
    var
        PaymentTerms: Record Microsoft.Foundation.PaymentTerms."Payment Terms";
        Instance: Record "Playbook Instance ori";
        Log: Record "Playbook Step Log ori";
        Confirmation: Codeunit "Playbook Confirmation ori";
        Lower: Codeunit "Library - Lower Permissions";
        Refusal: Text;
        Id: Guid;
    begin
        Lower.SetOutsideO365Scope();
        BuildThenStep('{"tableName":"Payment Terms","data":[{"primaryKey":{"Code":"X511"},"fields":{"Description":"X511"}}]}', "Message Type ori"::"Data.Records.Set", 0, Id);
        MakeForeign(Id);
        Lower.SetExactPermissionSet('BIFROST Full ori');
        Lower.AddPermissionSet('BIFROST API ori');
        Lower.AddPermissionSet('BIFROST PlaybCnf ori');
        Assert.IsTrue(Confirmation.Answer(Id, 'confirm', '', false, true, Refusal), Refusal);
        Lower.SetOutsideO365Scope();
        Instance.Get(Id);
        Assert.AreEqual(Instance.Status::Failed, Instance.Status, 'The step needs a right the confirmer lacks.');
        Log.Get(Id, 20, 0);
        Assert.AreEqual(Log.Status::Failed, Log.Status, 'The log shows the failed step.');
        Assert.AreNotEqual('', Log."Error Text", 'The log says why.');
        Assert.IsFalse(PaymentTerms.Get('X511'), 'Nothing was written without the right.');
        Lib.Cleanup(CodeTok);
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Confirm511_AC01_ConfirmRightContinuesARunThatRepeatsSteps()
    var
        Log: Record "Playbook Step Log ori";
        Wait: Record "Playbook Wait ori";
        Confirmation: Codeunit "Playbook Confirmation ori";
        Lower: Codeunit "Library - Lower Permissions";
        FirstConfirmLogId: Guid;
        FirstStepLogId: Guid;
        Id: Guid;
        Refusal: Text;
    begin
        // [GIVEN] Another user's run where step 20 returns to the confirmation in step 10, and a user with only the confirm right.
        Lower.SetOutsideO365Scope();
        BuildThenStep('', "Message Type ori"::"Test.Orchestrator.ConditionResponse", 10, Id);
        MakeForeign(Id);
        Lower.SetExactPermissionSet('BIFROST Full ori');
        Lower.AddPermissionSet('BIFROST API ori');
        Lower.AddPermissionSet('BIFROST PlaybCnf ori');
        // [WHEN] The user confirms, and the run comes back to the same confirmation.
        Assert.IsTrue(Confirmation.Answer(Id, 'confirm', '', false, true, Refusal), Refusal);
        Wait.Get(Id);
        Assert.AreEqual(Wait.Phase::Confirmation, Wait.Phase, 'The run waits again.');
        Log.Get(Id, 10, 0);
        FirstConfirmLogId := Log.SystemId;
        Log.Get(Id, 20, 0);
        FirstStepLogId := Log.SystemId;
        // [THEN] The second round is confirmed too, and its log rows replace those of the first.
        Assert.IsTrue(Confirmation.Answer(Id, 'confirm', '', false, true, Refusal), Refusal);
        Wait.Get(Id);
        Assert.AreEqual(Wait.Phase::Confirmation, Wait.Phase, 'The run waits for the third time.');
        Log.Get(Id, 10, 0);
        Assert.AreNotEqual(FirstConfirmLogId, Log.SystemId, 'The log row of the confirmation was replaced.');
        Log.Get(Id, 20, 0);
        Assert.AreNotEqual(FirstStepLogId, Log.SystemId, 'The log row of the repeated step was replaced.');
        Lower.SetOutsideO365Scope();
        Lib.Cleanup(CodeTok);
    end;

    [Test]
    procedure Confirm511_AC06_SecondAnswerSaysAlreadyAnswered1033And1039()
    var
        Confirmation: Codeunit "Playbook Confirmation ori";
        PreviousLanguage: Integer;
        Refusal: Text;
        Id: Guid;
    begin
        PreviousLanguage := GlobalLanguage();
        // [GIVEN] The starter's run was confirmed once and has ended.
        Build('', '', false, Id);
        AssertDecision(Id, 'confirm', true);
        GlobalLanguage(1033);
        Assert.IsFalse(Confirmation.Answer(Id, 'reject', '', false, false, Refusal), 'The first answer wins.');
        Assert.IsTrue(Refusal.Contains('already been answered'), Refusal);
        GlobalLanguage(1039);
        Assert.IsFalse(Confirmation.Answer(Id, 'confirm', '', false, true, Refusal), 'The first answer wins.');
        Assert.IsTrue(Refusal.Contains('þegar verið svarað'), Refusal);
        GlobalLanguage(PreviousLanguage);
        Lib.Cleanup(CodeTok);
    end;

    [Test]
    [HandlerFunctions('OtherStarterYes')]
    procedure Confirm511_AC06_PageOfAnEarlierStepDoesNotAnswerTheNextOne()
    var
        Wait: Record "Playbook Wait ori";
        Confirmation: Codeunit "Playbook Confirmation ori";
        Title: Text;
        Body: Text;
        Workspace: Text;
        Expiry: DateTime;
        PreparedAt: DateTime;
        Refusal: Text;
        Id: Guid;
    begin
        // [GIVEN] A page showed step 10; the starter then answered it and step 20 now waits.
        Build('', '', true, Id);
        Confirmation.GetPageDetails(Id, Title, Body, Expiry, Workspace, PreparedAt);
        Sleep(20);
        Assert.IsTrue(Confirmation.Answer(Id, 'confirm', '', false, false, Refusal), Refusal);
        MakeForeign(Id);
        // [THEN] The stale page does not confirm the step nobody has seen on it.
        asserterror Confirmation.AnswerFromPage(Id, 'confirm', PreparedAt);
        Wait.Get(Id);
        Assert.AreEqual(Wait.Phase::Confirmation, Wait.Phase, 'Step 20 still waits.');
        Assert.AreEqual(20, Wait."Step No.", 'Step 20 was not answered.');
        Lib.Cleanup(CodeTok);
    end;

    [Test]
    [HandlerFunctions('RunsToConfirmHandler')]
    procedure Confirm511_AC09_AC10_CueAndDrillDownAgree()
    var
        Wait: Record "Playbook Wait ori";
        Overview: TestPage "Bifrost ori";
        Before: Integer;
        Id: Guid;
    begin
        Overview.OpenView();
        Before := Overview.PlaybookCues.RunsToConfirm.AsInteger();
        Overview.Close();
        Build('', '', false, Id);
        Overview.OpenView();
        Assert.AreEqual(Before + 1, Overview.PlaybookCues.RunsToConfirm.AsInteger(), 'The starter''s waiting run is counted.');
        DrillDownRows := 0;
        Overview.PlaybookCues.RunsToConfirm.Drilldown();
        Assert.AreEqual(Before + 1, DrillDownRows, 'The drill-down list has the same number of runs.');
        Overview.Close();
        // [THEN] A run that expired and is not closed yet is not counted.
        Wait.Get(Id);
        Wait."Confirmation Expires At" := CurrentDateTime() - 1000;
        Wait.Modify();
        Commit();
        Overview.OpenView();
        Assert.AreEqual(Before, Overview.PlaybookCues.RunsToConfirm.AsInteger(), 'An expired run is not counted.');
        Overview.Close();
        // [THEN] An answered run leaves the count.
        Wait."Confirmation Expires At" := CurrentDateTime() + 3600000;
        Wait.Modify();
        Commit();
        AssertDecision(Id, 'reject', true);
        Overview.OpenView();
        Assert.AreEqual(Before, Overview.PlaybookCues.RunsToConfirm.AsInteger(), 'An answered run is not counted.');
        Overview.Close();
        Lib.Cleanup(CodeTok);
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Confirm511_AC09_AC11_CountByPermission()
    var
        Instance: Record "Playbook Instance ori";
        Confirmation: Codeunit "Playbook Confirmation ori";
        Lower: Codeunit "Library - Lower Permissions";
        Overview: TestPage "Bifrost ori";
        Before: Integer;
        Id: Guid;
    begin
        Lower.SetOutsideO365Scope();
        Build('', '', false, Id);
        MakeForeign(Id);
        Lower.SetExactPermissionSet('BIFROST Full ori');
        Lower.AddPermissionSet('BIFROST API ori');
        // The overview page reads notification preferences; this set grants that read and no access to playbook runs.
        Lower.AddPermissionSet('Orch NoTools ori');
        Assert.IsFalse(Instance.ReadPermission(), 'The role has no access to playbook runs.');
        // [THEN] Without access to playbook runs the page opens and nothing is counted.
        Overview.OpenView();
        Overview.Close();
        Assert.AreEqual(0, Confirmation.MarkRunsToConfirm(Instance), 'Nothing is read without access.');
        Lower.AddPermissionSet('BIFROST PlaybVw ori');
        Instance.Reset();
        Instance.ClearMarks();
        Before := Confirmation.MarkRunsToConfirm(Instance);
        Lower.AddPermissionSet('BIFROST PlaybCnf ori');
        Instance.ClearMarks();
        Assert.AreEqual(Before + 1, Confirmation.MarkRunsToConfirm(Instance), 'Only the confirm right counts another user''s run.');
        Lower.SetOutsideO365Scope();
        Lib.Cleanup(CodeTok);
    end;

    [ConfirmHandler]
    procedure OtherStarterYes(Question: Text[1024]; var Reply: Boolean)
    begin
        Assert.IsTrue(Question.Contains('your permissions') or Question.Contains('þínar heimildir'), Question);
        Reply := true;
    end;

    [ConfirmHandler]
    procedure OtherStarterNo(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := false;
    end;

    [PageHandler]
    procedure RunsToConfirmHandler(var Runs: TestPage "Playbook Instances ori")
    begin
        if Runs.First() then
            repeat
                DrillDownRows += 1;
            until not Runs.Next();
    end;

    local procedure MakeForeign(Id: Guid) Starter: Guid
    var
        Instance: Record "Playbook Instance ori";
        Wait: Record "Playbook Wait ori";
    begin
        Starter := CreateGuid();
        Instance.Get(Id);
        Instance."Initiated By" := Starter;
        Instance.Modify();
        Wait.Get(Id);
        Wait."User Security ID" := Starter;
        Wait.Modify();
        Commit();
    end;

    local procedure RunWaitJob(Id: Guid)
    var
        Wait: Record "Playbook Wait ori";
        Entry: Record "Job Queue Entry";
    begin
        Wait.Get(Id);
        Entry.Get(Wait."Job Queue Entry ID");
        Entry.Status := Entry.Status::"On Hold";
        Entry.Modify();
        Commit();
        Codeunit.Run(Codeunit::"Playbook Wait Job ori", Entry);
        if Entry.Get(Entry.ID) then
            Entry.Delete(true);
        Commit();
    end;

    local procedure BuildThenStep(RequestText: Text; MessageType: Enum "Message Type ori"; ReturnToStepNo: Integer; var Id: Guid)
    var
        Step: Record "Playbook Step ori";
    begin
        Lib.CreatePlaybook(CodeTok);
        Lib.AddStep(CodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.ConditionResponse", '', 0, '', 0);
        Step.Get(CodeTok, 10);
        Step."Step Kind" := Step."Step Kind"::WaitForConfirmation;
        Step."Next Step No. (Success)" := 20;
        Step.Modify();
        Lib.AddStep(CodeTok, 20, "Playbook Step Type ori"::Action, MessageType, RequestText, 0, '', 0);
        Lib.AddSuccessCondition(CodeTok, 20, 'status', 'Success');
        if ReturnToStepNo <> 0 then
            Lib.SetNextSteps(CodeTok, 20, ReturnToStepNo, ReturnToStepNo);
        Commit();
        Lib.RunPlaybook(CodeTok, Id);
    end;

    // ---- Issue 559: the question of a confirmation step ----

    var
        QCodeTok: Label 'XQ559', Locked = true;
        QChildTok: Label 'XQ559-CHILD', Locked = true;
        QDimensionTok: Label 'XQ559PLATE', Locked = true;
        DialogValue: Text;
        DialogPick: Boolean;
        DialogCancel: Boolean;
        DialogOpened: Integer;
        DialogTitle: Text;
        DialogQuestion: Text;
        DialogChoices: Integer;

    /// <summary>AC1: a choice and another value through Resume reach the next step, and the log row shows the answer and who gave it.</summary>
    [Test]
    procedure Q559_AC1_ResumeWithChoiceAndWithAnotherValue()
    begin
        VerifyResumeAnswer('{"plate":"BB222"}', 'BB222');
        VerifyResumeAnswer('{"plate":"  ZZ999 "}', 'ZZ999');
    end;

    /// <summary>AC1: the dialog on the card and on the list gives the same result as Resume.</summary>
    [Test]
    [HandlerFunctions('AnswerDialog,ChoicesDialog')]
    procedure Q559_AC1_DialogWithChoiceAndWithAnotherValue()
    begin
        VerifyDialogAnswer(false, true, 'CC333');
        VerifyDialogAnswer(true, false, 'ZZ999');
    end;

    /// <summary>AC2: every refusal of Resume leaves the run waiting and unchanged, in both languages, and the run can be answered afterwards.</summary>
    [Test]
    procedure Q559_AC2_ResumeRefusalsChangeNothing()
    var
        PreviousLanguage: Integer;
        LanguageId: Integer;
        Id: Guid;
    begin
        PreviousLanguage := GlobalLanguage();
        foreach LanguageId in GetLanguages() do begin
            GlobalLanguage(LanguageId);
            BuildQuestion(ThreePlates(), true, true, '[A-Z]{2}[0-9]{3}', Id);
            AssertRefused(Id, 'confirm', '', Pick(LanguageId, 'A value is needed for License plate', 'Gildi vantar fyrir License plate'));
            AssertRefused(Id, 'confirm', '{}', Pick(LanguageId, 'A value is needed', 'Gildi vantar'));
            AssertRefused(Id, 'confirm', 'null', Pick(LanguageId, 'A value is needed', 'Gildi vantar'));
            AssertRefused(Id, 'confirm', '{"plate":null}', Pick(LanguageId, 'A value is needed', 'Gildi vantar'));
            AssertRefused(Id, 'confirm', '{"plate":"   "}', Pick(LanguageId, 'A value is needed', 'Gildi vantar'));
            AssertRefused(Id, 'confirm', '{"Plate":"AA111"}', Pick(LanguageId, 'unknown name Plate', 'óþekkta heitið Plate'));
            AssertRefused(Id, 'confirm', '{"plate":"AA111","other":"x"}', Pick(LanguageId, 'unknown name other', 'óþekkta heitið other'));
            AssertRefused(Id, 'confirm', '{"plate":12}', Pick(LanguageId, 'must be text', 'verður að vera texti'));
            AssertRefused(Id, 'confirm', '{"plate":true}', Pick(LanguageId, 'must be text', 'verður að vera texti'));
            AssertRefused(Id, 'confirm', '{"plate":["AA111"]}', Pick(LanguageId, 'must be text', 'verður að vera texti'));
            AssertRefused(Id, 'confirm', '"AA111"', Pick(LanguageId, 'must be an object', 'verður að vera hlutur'));
            AssertRefused(Id, 'confirm', '{"plate":"xAA999"}', Pick(LanguageId, 'does not match the pattern', 'passar ekki við mynstrið'));
            AssertRefused(Id, 'confirm', '{"plate":"AA999x"}', Pick(LanguageId, 'does not match the pattern', 'passar ekki við mynstrið'));
            AssertRefused(Id, 'confirm', '{"plate":"AA999\nAA999"}', Pick(LanguageId, 'does not match the pattern', 'passar ekki við mynstrið'));
            AssertRefused(Id, 'confirm', '{"plate":"' + PadStr('', 251, 'A') + '"}', Pick(LanguageId, 'more than 250', 'lengra en 250'));
            AssertRefused(Id, 'reject', '{"plate":"AA111"}', Pick(LanguageId, 'together with reject', 'með reject'));
            AssertRefused(Id, 'reject', '{}', Pick(LanguageId, 'together with reject', 'með reject'));
            AssertAccepted(Id, 'confirm', '{"plate":"AA999"}');
            AssertStepGot(Id, 'AA999');

            BuildQuestion(ThreePlates(), false, false, '', Id);
            AssertRefused(Id, 'confirm', '{"plate":"ZZ999"}', Pick(LanguageId, 'is not in the list', 'er ekki í listanum'));
            AssertAccepted(Id, 'reject', 'null');
        end;
        GlobalLanguage(PreviousLanguage);
        CleanQuestion();
    end;

    /// <summary>AC2: the dialog uses the same check. Each refusal leaves the run waiting; Cancel asks and changes nothing.</summary>
    [Test]
    [HandlerFunctions('AnswerDialog')]
    procedure Q559_AC2_DialogRefusalsAndCancelChangeNothing()
    var
        Id: Guid;
    begin
        BuildQuestion(ThreePlates(), true, true, '[A-Z]{2}[0-9]{3}', Id);
        AssertDialogRefused(Id, '');
        AssertDialogRefused(Id, 'nonsense');
        AssertDialogRefused(Id, PadStr('', 251, 'A'));
        DialogCancel := true;
        DialogOpened := 0;
        ConfirmOnCard(Id);
        DialogCancel := false;
        Assert.AreEqual(1, DialogOpened, 'The question was shown.');
        Assert.AreEqual('Which plate?', DialogTitle, 'The dialog shows the title of the confirmation.');
        Assert.AreEqual('License plate', DialogQuestion, 'The dialog shows the label.');
        Assert.AreEqual(3, DialogChoices, 'The dialog tells how many choices there are.');
        AssertStillWaiting(Id);
        BuildQuestion(ThreePlates(), false, true, '', Id);
        AssertDialogRefused(Id, 'ZZ999');
        AssertAccepted(Id, 'confirm', '{"plate":"AA111"}');
        AssertStepGot(Id, 'AA111');
        CleanQuestion();
    end;

    /// <summary>Rule 3: Reject asks no question, and the page of an earlier step does not ask the question of a later one.</summary>
    [Test]
    procedure Q559_RejectAndStalePageAskNothing()
    var
        Instance: Record "Playbook Instance ori";
        Confirmation: Codeunit "Playbook Confirmation ori";
        Id: Guid;
    begin
        BuildQuestion(ThreePlates(), true, true, '', Id);
        asserterror Confirmation.AnswerFromPage(Id, 'confirm', CurrentDateTime() - 60000);
        AssertStillWaiting(Id);
        Confirmation.AnswerFromPage(Id, 'reject', 0DT);
        Instance.Get(Id);
        Assert.AreEqual(Instance.Status::Rejected, Instance.Status, 'Rejected without a question.');
        CleanQuestion();
    end;

    /// <summary>AC3: an empty list with another value allowed, with a required answer, and with an optional answer.</summary>
    [Test]
    procedure Q559_AC3_EmptyList()
    var
        Id: Guid;
    begin
        BuildQuestion('[]', true, true, '', Id);
        AssertAccepted(Id, 'confirm', '{"plate":"ZZ999"}');
        AssertStepGot(Id, 'ZZ999');

        BuildQuestion('[]', false, true, '', Id);
        AssertFailedBeforeWait(Id, 'nothing to choose from', 'ekkert til að velja');

        BuildQuestion('[]', false, false, '', Id);
        AssertAccepted(Id, 'confirm', '');
        AssertStepGot(Id, '');
        CleanQuestion();
    end;

    /// <summary>Rule 1: order, trimmed texts, duplicates, the limit of 1,000 and every bad list. The failed run never waits.</summary>
    [Test]
    procedure Q559_Rule1_ChoiceList()
    var
        Response: JsonObject;
        Question: JsonObject;
        Choices: JsonArray;
        Serialized: Text;
        Id: Guid;
    begin
        BuildQuestion('[{"v":{"code":" B "}},{"v":{"code":"A"}},{"v":{"code":"B"}},{"v":{"code":"a"}}]', 'v.code', false, true, '', Id);
        Response := GetRun(Id);
        Question := Response.GetObject('question');
        Question.WriteTo(Serialized);
        Assert.AreEqual('{"name":"plate","label":"License plate","choices":["B","A","a"],"allowOther":false,"required":true,"pattern":""}', Serialized, 'GetRun returns the saved question.');
        AssertAccepted(Id, 'confirm', '{"plate":"B"}');
        Assert.IsFalse(GetRun(Id).Contains('question'), 'No question after the answer.');

        BuildQuestion('["A","B"]', '', false, true, '', Id);
        AssertAccepted(Id, 'confirm', '{"plate":"B"}');

        BuildQuestion(ManyPlates(1000, true), '', false, true, '', Id);
        Choices := GetRun(Id).GetObject('question').GetArray('choices');
        Assert.AreEqual(1000, Choices.Count(), '1,000 different choices, with a duplicate, are accepted.');
        AssertAccepted(Id, 'reject', '');
        BuildQuestion(ManyPlates(1001, false), '', false, true, '', Id);
        AssertFailedBeforeWait(Id, 'more than 1', 'fleiri en 1');

        BuildQuestion('"AA111"', '', true, true, '', Id);
        AssertFailedBeforeWait(Id, 'is not a list', 'er ekki listi');
        BuildQuestion('["AA111",12]', '', true, true, '', Id);
        AssertFailedBeforeWait(Id, 'entry 2', 'færsla 2');
        BuildQuestion('["AA111","  "]', '', true, true, '', Id);
        AssertFailedBeforeWait(Id, 'entry 2', 'færsla 2');
        BuildQuestion('["' + PadStr('', 251, 'A') + '"]', '', true, true, '', Id);
        AssertFailedBeforeWait(Id, 'entry 1', 'færsla 1');
        BuildQuestion('[{"value":"AA111"},{"other":"BB222"}]', 'value', true, true, '', Id);
        AssertFailedBeforeWait(Id, 'entry 2', 'færsla 2');
        BuildQuestion('["AA111"]', 'value', true, true, '', Id);
        AssertFailedBeforeWait(Id, 'entry 1', 'færsla 1');
        BuildQuestion('', '', true, true, '', Id);
        AssertFailedBeforeWait(Id, 'is not in the workspace', 'er ekki í vinnusvæðinu');
        CleanQuestion();
    end;

    /// <summary>AC4: the three texts arrive unchanged as a whole value, inside a longer text and through a Transform copy.</summary>
    [Test]
    procedure Q559_AC4_AnswerIsNeverAReference()
    var
        Log: Record "Playbook Step Log ori";
        Typed: Text;
        Id: Guid;
    begin
        foreach Typed in ReferenceTexts() do begin
            BuildQuestion(ThreePlates(), true, true, '', Id);
            AssertAccepted(Id, 'confirm', AnswerJson(Typed));
            AssertStepGot(Id, Typed);
            Log.Get(Id, 30, 0);
            Assert.AreEqual(Typed, ReadText(Log.GetResponseReceived(), 'copied'), 'A Transform copy keeps the text.');
            Log.Get(Id, 40, 0);
            Assert.AreEqual('Copy ' + Typed + '.', ReadText(Log.GetRequestSent(), 'step'), 'The copy is not expanded either.');
        end;
        CleanQuestion();
    end;

    /// <summary>AC4: a called playbook, with and without a request template on its step, gets the text unchanged.</summary>
    [Test]
    procedure Q559_AC4_CalledPlaybookGetsTheText()
    var
        Log: Record "Playbook Step Log ori";
        Child: Record "Playbook Instance ori";
        Typed: Text;
        WithTemplate: Boolean;
        Round: Integer;
        Id: Guid;
    begin
        for Round := 1 to 2 do begin
            WithTemplate := Round = 1;
            foreach Typed in ReferenceTexts() do begin
                BuildChild(WithTemplate, false);
                BuildCaller("Message Type ori"::"Orchestrator.Playbook.Run", Id);
                AssertAccepted(Id, 'confirm', AnswerJson(Typed));
                Child.SetRange("Playbook Code", QChildTok);
                Assert.IsTrue(Child.FindLast(), 'The called playbook ran.');
                Assert.AreEqual(Child.Status::Completed, Child.Status, Child."Error Text");
                Log.Get(Child.ID, 10, 0);
                Assert.AreEqual(Typed, ReadText(Log.GetRequestSent(), 'step'), 'The called step sends the text.');
            end;
        end;
        CleanQuestion();
    end;

    /// <summary>AC4: an enqueued playbook keeps the text unchanged, also at the attempt after a saved wait.</summary>
    [Test]
    procedure Q559_AC4_EnqueuedPlaybookKeepsTheTextAfterASavedWait()
    var
        Log: Record "Playbook Step Log ori";
        Child: Record "Playbook Instance ori";
        Entry: Record "Job Queue Entry";
        Script: Codeunit "Condition Response Msg ori";
        Answers: List of [Text];
        Typed: Text;
        Id: Guid;
        JobId: Guid;
    begin
        foreach Typed in ReferenceTexts() do begin
            Clear(Answers);
            Answers.Add('{"status":"Success","done":"no"}');
            Answers.Add('{"status":"Success","done":"yes"}');
            Script.ResetScript();
            Script.Script(Typed, Answers);
            Script.ScriptEffect('{"effect":"read"}');
            BuildChild(false, true);
            BuildCaller("Message Type ori"::"Orchestrator.Playbook.Enqueue", Id);
            AssertAccepted(Id, 'confirm', AnswerJson(Typed));
            Log.Get(Id, 20, 0);
            Evaluate(JobId, ReadText(Log.GetResponseReceived(), 'jobQueueEntryId'));
            Entry.Get(JobId);
            Entry.Status := Entry.Status::"On Hold";
            Entry.Modify();
            Commit();
            Codeunit.Run(Codeunit::"Playbook JQ Dispatcher ori", Entry);
            Child.SetRange("Playbook Code", QChildTok);
            Assert.IsTrue(Child.FindLast(), 'The enqueued playbook ran.');
            Assert.AreEqual(Child.Status::Waiting, Child.Status, 'Attempt 1 was not done. ' + Child."Error Text");
            RunWaitJob(Child.ID);
            Child.Get(Child.ID);
            Assert.AreEqual(Child.Status::Completed, Child.Status, Child."Error Text");
            Log.Get(Child.ID, 10, 1);
            Assert.AreEqual(Typed, ReadText(Log.GetRequestSent(), 'step'), 'Attempt 1 sends the text.');
            Log.Get(Child.ID, 10, 2);
            Assert.AreEqual(Typed, ReadText(Log.GetRequestSent(), 'step'), 'Attempt 2, after the saved wait, sends the text.');
            if Entry.Get(JobId) then
                Entry.Delete(true);
            Script.ResetScript();
        end;
        CleanQuestion();
    end;

    /// <summary>A request from outside and the Initial Request JSON of the playbook are filled in as before.</summary>
    [Test]
    procedure Q559_OutsideRequestIsStillFilledIn()
    var
        Playbook: Record "Playbook ori";
        Log: Record "Playbook Step Log ori";
        Request: JsonObject;
        Id: Guid;
    begin
        BuildChild(false, false);
        Request.ReadFrom('{"step":"@_sys.today"}');
        Id := StartPlaybook(QChildTok, Request);
        Log.Get(Id, 10, 0);
        Assert.IsFalse(ReadText(Log.GetRequestSent(), 'step').Contains('@'), 'A request from outside is filled in.');
        Playbook.Get(QChildTok);
        Playbook.Description := 'Initial Request JSON';
        Playbook.SetInitialRequestTemplate('{"step":"@_sys.today"}');
        Playbook.Modify();
        Commit();
        Clear(Request);
        Id := StartPlaybook(QChildTok, Request);
        Log.Get(Id, 10, 0);
        Assert.IsFalse(ReadText(Log.GetRequestSent(), 'step').Contains('@'), 'The Initial Request JSON is filled in.');
        CleanQuestion();
    end;

    /// <summary>AC5: the second answer is refused, and the run keeps the first one. The page says the same.</summary>
    [Test]
    procedure Q559_AC5_FirstAnswerWins()
    var
        Confirmation: Codeunit "Playbook Confirmation ori";
        Response: JsonObject;
        Id: Guid;
    begin
        BuildQuestion(ThreePlates(), false, true, '', Id);
        AssertAccepted(Id, 'confirm', '{"plate":"AA111"}');
        Response := Resume(Id, 'confirm', '{"plate":"BB222"}');
        Assert.AreEqual('Error', Response.GetText('status'), 'The second answer is refused.');
        AssertHasText(Response.GetText('error'), 'already been answered', 'þegar verið svarað');
        asserterror Confirmation.AnswerFromPage(Id, 'confirm', 0DT);
        AssertHasText(GetLastErrorText(), 'already been answered', 'þegar verið svarað');
        AssertStepGot(Id, 'AA111');
        CleanQuestion();
    end;

    /// <summary>AC6: a step without a question answers as before, also when answer is sent empty. A value is refused.</summary>
    [Test]
    procedure Q559_AC6_StepWithoutQuestion()
    var
        Log: Record "Playbook Step Log ori";
        Id: Guid;
    begin
        Build('', '', false, Id);
        Assert.IsFalse(GetRun(Id).Contains('question'), 'GetRun has no question.');
        AssertRefused(Id, 'confirm', '{"plate":"AA111"}', Pick(GlobalLanguage(), 'asks no question', 'spyr einskis'));
        AssertRefused(Id, 'confirm', '5', Pick(GlobalLanguage(), 'must be an object', 'verður að vera hlutur'));
        AssertAccepted(Id, 'confirm', '{}');
        Log.Get(Id, 10, 0);
        Assert.AreEqual('', Log.GetResponseReceived(), 'The log row holds no answer.');
        Lib.Cleanup(CodeTok);
    end;

    /// <summary>AC6: empty question fields do not change the fingerprint of a waiting run; a changed question does.</summary>
    [Test]
    procedure Q559_AC6_ChangedQuestionRefusesConfirm()
    var
        Step: Record "Playbook Step ori";
        Id: Guid;
    begin
        BuildQuestion(ThreePlates(), false, true, '', Id);
        Step.Get(QCodeTok, 10);
        Step."Allow Another Value" := true;
        Step.Modify();
        Commit();
        AssertRefused(Id, 'confirm', '{"plate":"AA111"}', Pick(GlobalLanguage(), 'playbook changed', 'Keðjan breyttist'));
        AssertAccepted(Id, 'reject', '');
        CleanQuestion();
    end;

    /// <summary>AC7: export and import keep all seven settings.</summary>
    [Test]
    procedure Q559_AC7_ExportImportKeepTheSettings()
    var
        Step: Record "Playbook Step ori";
        Exporter: Codeunit "Table JSON Export ori";
        Importer: Codeunit "Table JSON Import ori";
        Envelope: JsonObject;
        Id: Guid;
    begin
        BuildQuestion(ThreePlates(), true, true, '[A-Z]{2}[0-9]{3}', Id);
        AssertAccepted(Id, 'reject', '');
        Envelope := Exporter.ExportPlaybook(QCodeTok);
        Lib.Cleanup(QCodeTok);
        Assert.IsFalse(Step.Get(QCodeTok, 10), 'The playbook is gone.');
        Importer.ImportPlaybookFromUI(Envelope);
        Step.Get(QCodeTok, 10);
        Assert.AreEqual('plate', Step."Answer Name", 'Answer Name');
        Assert.AreEqual('@_initial.label', Step."Answer Label", 'Answer Label');
        Assert.AreEqual('@_initial.plates', Step."Choices From", 'Choices From');
        Assert.AreEqual('value', Step."Choice Property", 'Choice Property');
        Assert.IsTrue(Step."Allow Another Value", 'Allow Another Value');
        Assert.IsTrue(Step."Answer Required", 'Answer Required');
        Assert.AreEqual('[A-Z]{2}[0-9]{3}', Step."Answer Pattern", 'Answer Pattern');
        CleanQuestion();
    end;

    /// <summary>AC7: Verify reports each wrong setting, and nothing on a correct question.</summary>
    [Test]
    procedure Q559_AC7_VerifyFindings()
    var
        Id: Guid;
    begin
        BuildQuestion(ThreePlates(), true, true, '[A-Z]{2}[0-9]{3}', Id);
        AssertAccepted(Id, 'reject', '');
        AssertNoAnswerFinding();
        AssertSetting('1plate', '@_initial.plates', true, true, '', 'AnswerNameInvalid', 'error');
        AssertSetting('númer', '@_initial.plates', true, true, '', 'AnswerNameInvalid', 'error');
        AssertSetting('my plate', '@_initial.plates', true, true, '', 'AnswerNameInvalid', 'error');
        AssertSetting('plate', '_initial.plates', true, true, '', 'AnswerChoicesPathInvalid', 'error');
        AssertSetting('plate', '@collect:5', true, true, '', 'AnswerChoicesPathInvalid', 'error');
        AssertSetting('plate', '@_initial.plates', true, true, '[A-Z', 'AnswerPatternInvalid', 'error');
        AssertSetting('plate', '@_initial.plates', true, true, 'A)(B', 'AnswerPatternInvalid', 'error');
        AssertSetting('plate', '', false, true, '', 'AnswerWithoutChoices', 'error');
        AssertSetting('plate', '', false, false, '', 'AnswerWithoutChoices', 'warning');
        AssertSetting('', '@_initial.plates', false, false, '', 'AnswerSettingsWithoutName', 'warning');
        // Step 20 still reads @10.answer.plate.
        AssertSetting('other', '@_initial.plates', true, true, '', 'UnknownFieldReference', 'error');
        AssertSetting('Plate', '@_initial.plates', true, true, '', 'UnknownFieldReference', 'error');
        AssertSetting('', '', false, false, '', 'UnknownFieldReference', 'error');
        AssertSetting('plate', '@20.list', true, true, '', 'StepReferenceNotEarlier', 'error');
        CleanQuestion();
    end;

    /// <summary>AC7: a start condition on an answer that the confirmation step does not give is reported.</summary>
    [Test]
    procedure Q559_AC7_VerifyStartCondition()
    var
        Verify: Codeunit "Playbook Verify ori";
        Findings: JsonArray;
        Id: Guid;
    begin
        BuildQuestion(ThreePlates(), true, true, '', Id);
        AssertAccepted(Id, 'reject', '');
        Lib.AddCondition(QCodeTok, 20, "Playbook Cond. Type ori"::Start, 90000, '10.answer.plate', "Playbook Cond. Operator ori"::Exists, '');
        AssertNoAnswerFinding();
        Lib.AddCondition(QCodeTok, 30, "Playbook Cond. Type ori"::Start, 90000, '10.answer.wrong', "Playbook Cond. Operator ori"::Exists, '');
        Verify.GetFindings(QCodeTok, Findings);
        Assert.IsTrue(HasFindingWith(Findings, 'UnknownFieldReference', 'error', 30), 'The start condition of step 30 is reported.');
        CleanQuestion();
    end;

    /// <summary>AC8: one plate found, three found, none found, and a typed plate that does not exist.</summary>
    [Test]
    procedure Q559_AC8_PlateExample()
    var
        Id: Guid;
    begin
        BuildPlateExample();
        // One plate: no confirmation.
        Id := StartPlates('[{"value":"AB123"}]');
        AssertPlateResult(Id, 'AB123', true);
        // Three: the user picks.
        Id := StartPlates('[{"value":"AB123"},{"value":"CD456"},{"value":"EF789"}]');
        AssertStillWaiting(Id);
        AssertAccepted(Id, 'confirm', '{"plate":"CD456"}');
        AssertPlateResult(Id, 'CD456', true);
        // None: the user types.
        Id := StartPlates('[]');
        AssertStillWaiting(Id);
        AssertAccepted(Id, 'confirm', '{"plate":"EF789"}');
        AssertPlateResult(Id, 'EF789', true);
        // A typed plate that does not exist: the failure path.
        Id := StartPlates('[]');
        AssertAccepted(Id, 'confirm', '{"plate":"XX999"}');
        AssertPlateResult(Id, 'XX999', false);
        CleanQuestion();
    end;

    /// <summary>Rule 8: a secret-like answer name is masked in the log; the next step still gets the value.</summary>
    [Test]
    procedure Q559_Rule8_SecretAnswerIsMaskedInTheLog()
    var
        Step: Record "Playbook Step ori";
        Log: Record "Playbook Step Log ori";
        Request: JsonObject;
        Id: Guid;
    begin
        BuildQuestion(ThreePlates(), true, true, '', Id);
        AssertAccepted(Id, 'reject', '');
        Step.Get(QCodeTok, 10);
        Step."Answer Name" := 'password';
        Step.Modify();
        Step.Get(QCodeTok, 20);
        Step.SetRequestTemplate('{"step":"@10.answer.password"}');
        Step.Modify();
        Step.Get(QCodeTok, 30);
        Step.SetRequestTemplate('{"text":"@10.answer.password"}');
        Step.Modify();
        Commit();
        Request.ReadFrom('{"label":"License plate","plates":[]}');
        Id := StartPlaybook(QCodeTok, Request);
        AssertAccepted(Id, 'confirm', '{"password":"Q559-hidden"}');
        Log.Get(Id, 10, 0);
        Assert.IsTrue(Log.GetResponseReceived().Contains('"password"'), 'The log row names the answer.');
        Assert.IsFalse(Log.GetResponseReceived().Contains('Q559-hidden'), 'The value is masked.');
        Log.Get(Id, 20, 0);
        Assert.AreEqual('Q559-hidden', ReadText(Log.GetRequestSent(), 'step'), 'The next step gets the value.');
        CleanQuestion();
    end;

    /// <summary>The starter answers in the dialog and through Resume with restricted rights.</summary>
    [Test]
    [HandlerFunctions('AnswerDialog,ChoicesDialog,InlineRunMessage')]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Q559_RestrictedStarterAnswers()
    var
        Lower: Codeunit "Library - Lower Permissions";
        Id: Guid;
        SecondId: Guid;
        Request: JsonObject;
    begin
        Lower.SetOutsideO365Scope();
        BuildQuestion(ThreePlates(), true, true, '[A-Z]{2}[0-9]{3}', Id);
        Request.ReadFrom('{"label":"License plate","plates":' + ThreePlates() + '}');
        SecondId := StartPlaybook(QCodeTok, Request);
        Lower.SetExactPermissionSet('BIFROST Full ori');
        Lower.AddPermissionSet('BIFROST API ori');
        Lower.AddPermissionSet('BIFROST Orchestr ori');
        Lower.AddPermissionSet('BIFROST PlaybAdm ori');
        Assert.IsTrue(GetRun(Id).Contains('question'), 'The question can be read.');
        AssertDialogRefused(Id, 'nonsense');
        AssertAccepted(Id, 'confirm', '{"plate":"AA999"}');
        DialogPick := true;
        DialogValue := 'BB222';
        DialogCancel := true;
        ConfirmOnCard(SecondId);
        DialogCancel := false;
        DialogPick := false;
        AssertStillWaiting(SecondId);
        Lower.SetOutsideO365Scope();
        AssertStepGot(Id, 'AA999');
        CleanQuestion();
    end;

    [ModalPageHandler]
    procedure AnswerDialog(var AnswerPage: TestPage "Playbook Answer ori")
    begin
        DialogOpened += 1;
        DialogTitle := AnswerPage.Title.Value();
        DialogQuestion := AnswerPage.Question.Value();
        DialogChoices := AnswerPage.NumberOfChoices.AsInteger();
        if DialogPick then
            AnswerPage.Answer.Lookup()
        else
            AnswerPage.Answer.SetValue(DialogValue);
        if DialogCancel then
            AnswerPage.Cancel().Invoke()
        else
            AnswerPage.OK().Invoke();
    end;

    [MessageHandler]
    procedure InlineRunMessage(MessageText: Text[1024])
    begin
        Assert.IsTrue(MessageText <> '', 'The user is told that the run continues in this session.');
    end;

    [ModalPageHandler]
    procedure ChoicesDialog(var ChoicesPage: TestPage "Playbook Answer Choices ori")
    begin
        ChoicesPage.First();
        while ChoicesPage.Choice.Value() <> DialogValue do
            Assert.IsTrue(ChoicesPage.Next(), 'The choice is in the list.');
        ChoicesPage.OK().Invoke();
    end;

    local procedure VerifyResumeAnswer(AnswerText: Text; Expected: Text)
    var
        Instance: Record "Playbook Instance ori";
        Log: Record "Playbook Step Log ori";
        Id: Guid;
    begin
        BuildQuestion(ThreePlates(), true, true, '', Id);
        AssertAccepted(Id, 'confirm', AnswerText);
        Instance.Get(Id);
        Assert.AreEqual(Instance.Status::Completed, Instance.Status, Instance."Error Text");
        AssertStepGot(Id, Expected);
        Log.Get(Id, 10, 0);
        Assert.AreEqual('{"answer":{"plate":"' + Expected + '"}}', Log.GetResponseReceived(), 'The log row shows the answer.');
        Assert.IsTrue(Log."Confirmation Note".Contains(UserId()), 'The log row names who answered.');
        CleanQuestion();
    end;

    local procedure VerifyDialogAnswer(UseList: Boolean; PickFromList: Boolean; Value: Text)
    var
        Runs: TestPage "Playbook Instances ori";
        Id: Guid;
    begin
        BuildQuestion(ThreePlates(), true, true, '', Id);
        DialogPick := PickFromList;
        DialogValue := Value;
        if UseList then begin
            Runs.OpenView();
            Runs.GoToKey(Id);
            Runs.ConfirmRun.Invoke();
            Runs.Close();
        end else
            ConfirmOnCard(Id);
        DialogPick := false;
        RunWaitJob(Id);
        AssertStepGot(Id, Value);
        CleanQuestion();
    end;

    local procedure ConfirmOnCard(Id: Guid)
    var
        Card: TestPage "Playbook Instance Card ori";
    begin
        Card.OpenView();
        Card.GoToKey(Id);
        Card.ConfirmRun.Invoke();
        Card.Close();
    end;

    local procedure AssertDialogRefused(Id: Guid; Value: Text)
    var
        Confirmation: Codeunit "Playbook Confirmation ori";
    begin
        DialogPick := false;
        DialogValue := Value;
        asserterror Confirmation.AnswerFromPage(Id, 'confirm', 0DT);
        AssertHasText(GetLastErrorText(), 'still waiting', 'bíður enn');
        AssertStillWaiting(Id);
    end;

    /// <summary>Step 10 asks, step 20 sends the answer whole and inside a text, step 30 copies it and step 40 sends the copy.</summary>
    local procedure BuildQuestion(PlatesJson: Text; AllowOther: Boolean; Required: Boolean; Pattern: Text[250]; var Id: Guid)
    begin
        BuildQuestion(PlatesJson, 'value', AllowOther, Required, Pattern, Id);
    end;

    local procedure BuildQuestion(PlatesJson: Text; ChoiceProperty: Text[250]; AllowOther: Boolean; Required: Boolean; Pattern: Text[250]; var Id: Guid)
    var
        Step: Record "Playbook Step ori";
        Request: JsonObject;
    begin
        CleanQuestion();
        Lib.CreatePlaybook(QCodeTok);
        AddQuestionStep(QCodeTok, 10, '@_initial.plates', ChoiceProperty, AllowOther, Required, Pattern);
        Step.Get(QCodeTok, 10);
        Step."Answer Label" := '@_initial.label';
        Step.Modify();
        Lib.AddStep(QCodeTok, 20, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.ConditionResponse", '{"step":"@10.answer.plate","text":"Plate @10.answer.plate."}', 0, '', 0);
        Lib.AddStatusSuccessCondition(QCodeTok, 20);
        AddTransformStep(QCodeTok, 30, '{"text":"@10.answer.plate"}', 'copied');
        AddMapping(QCodeTok, 30, 10, '@10.answer.plate', 'copied', "Transform Operation ori"::Copy, '');
        Lib.AddStep(QCodeTok, 40, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.ConditionResponse", '{"step":"Copy @30.copied."}', 0, '', 0);
        Lib.AddStatusSuccessCondition(QCodeTok, 40);
        Commit();
        Request.ReadFrom('{"label":"License plate"' + PlatesProperty(PlatesJson) + '}');
        Id := StartPlaybook(QCodeTok, Request);
    end;

    local procedure PlatesProperty(PlatesJson: Text): Text
    begin
        if PlatesJson = '' then
            exit('');
        exit(',"plates":' + PlatesJson);
    end;

    local procedure AddQuestionStep(PlaybookCode: Code[20]; StepNo: Integer; ChoicesFrom: Text[250]; ChoiceProperty: Text[250]; AllowOther: Boolean; Required: Boolean; Pattern: Text[250])
    var
        Step: Record "Playbook Step ori";
    begin
        Lib.AddStep(PlaybookCode, StepNo, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.ConditionResponse", '', 0, '', 0);
        Step.Get(PlaybookCode, StepNo);
        Step.Validate("Step Kind", Step."Step Kind"::WaitForConfirmation);
        Step."Confirmation Title" := 'Which plate?';
        Step."Answer Name" := 'plate';
        Step."Answer Label" := 'License plate';
        Step."Choices From" := ChoicesFrom;
        Step."Choice Property" := ChoiceProperty;
        Step."Allow Another Value" := AllowOther;
        Step."Answer Required" := Required;
        Step."Answer Pattern" := Pattern;
        Step.Modify();
    end;

    local procedure AddTransformStep(PlaybookCode: Code[20]; StepNo: Integer; RequestText: Text; ResultLogPaths: Text[2048])
    var
        Step: Record "Playbook Step ori";
    begin
        Lib.AddStep(PlaybookCode, StepNo, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.ConditionResponse", RequestText, 0, '', 0);
        Step.Get(PlaybookCode, StepNo);
        Step.Validate("Step Kind", Step."Step Kind"::Transform);
        Step."Result Log Paths" := ResultLogPaths;
        Step.Modify();
    end;

    local procedure AddMapping(PlaybookCode: Code[20]; StepNo: Integer; LineNo: Integer; SourcePath: Text[2048]; TargetPath: Text[250]; Operation: Enum "Transform Operation ori"; Argument: Text[250])
    var
        Mapping: Record "Playbook Transform ori";
    begin
        Mapping.Init();
        Mapping."Playbook Code" := PlaybookCode;
        Mapping."Step No." := StepNo;
        Mapping."Line No." := LineNo;
        Mapping."Source Path" := CopyStr(SourcePath, 1, MaxStrLen(Mapping."Source Path"));
        Mapping."Target Path" := TargetPath;
        Mapping.Operation := Operation;
        Mapping."Argument 1" := Argument;
        Mapping.Insert();
    end;

    local procedure BuildChild(WithTemplate: Boolean; Retry: Boolean)
    var
        Step: Record "Playbook Step ori";
        Template: Text;
    begin
        DeleteRuns(QChildTok);
        Lib.Cleanup(QChildTok);
        Lib.CreatePlaybook(QChildTok);
        if WithTemplate then
            Template := '{"step":"@_initial.step"}';
        Lib.AddStep(QChildTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.ConditionResponse", Template, 0, '', 0);
        Lib.AddStatusSuccessCondition(QChildTok, 10);
        if Retry then begin
            Step.Get(QChildTok, 10);
            Step."Retry Until Done" := true;
            Step."Retry Every (Minutes)" := 1;
            Step."Max Attempts" := 3;
            Step.Modify();
            Lib.AddCondition(QChildTok, 10, "Playbook Cond. Type ori"::Done, 90000, 'done', "Playbook Cond. Operator ori"::Equals, 'yes');
        end;
        Commit();
    end;

    local procedure BuildCaller(MessageType: Enum "Message Type ori"; var Id: Guid)
    var
        Request: JsonObject;
    begin
        DeleteRuns(QCodeTok);
        Lib.Cleanup(QCodeTok);
        Lib.CreatePlaybook(QCodeTok);
        AddQuestionStep(QCodeTok, 10, '', '', true, true, '');
        Lib.AddStep(QCodeTok, 20, "Playbook Step Type ori"::Action, MessageType,
            '{"playbookCode":"' + QChildTok + '","initialRequest":{"step":"@10.answer.plate"}}', 0, '', 0);
        Lib.AddStatusSuccessCondition(QCodeTok, 20);
        Commit();
        Id := StartPlaybook(QCodeTok, Request);
    end;

    /// <summary>The PLATE-QUESTION example of assets/playbooks on an own dimension.</summary>
    local procedure BuildPlateExample()
    var
        Dimension: Record Microsoft.Finance.Dimension.Dimension;
        DimensionValue: Record Microsoft.Finance.Dimension."Dimension Value";
        PlateCode: Text;
    begin
        CleanQuestion();
        Dimension.Init();
        Dimension.Code := QDimensionTok;
        Dimension.Insert();
        foreach PlateCode in 'AB123,CD456,EF789'.Split(',') do begin
            DimensionValue.Init();
            DimensionValue."Dimension Code" := QDimensionTok;
            DimensionValue.Code := CopyStr(PlateCode, 1, MaxStrLen(DimensionValue.Code));
            DimensionValue.Insert(true);
        end;
        Lib.CreatePlaybook(QCodeTok);
        AddTransformStep(QCodeTok, 50, '{"plates":"@_initial.plates"}', 'result,count');
        AddMapping(QCodeTok, 50, 10, 'plates', 'result', "Transform Operation ori"::Copy, '');
        AddMapping(QCodeTok, 50, 20, 'plates', 'count', "Transform Operation ori"::Count, '');
        AddQuestionStep(QCodeTok, 60, '@50.result', 'value', true, true, '[A-Z]{2}[A-Z0-9][0-9]{2}');
        Lib.AddCondition(QCodeTok, 60, "Playbook Cond. Type ori"::Start, 90000, '50.count', "Playbook Cond. Operator ori"::NotEquals, '1');
        AddTransformStep(QCodeTok, 70, '{"found":"@50.result"}', 'plate');
        AddMapping(QCodeTok, 70, 10, '@60.answer.plate', 'plate', "Transform Operation ori"::Default, '@50.result[0].value');
        Lib.AddStep(QCodeTok, 80, "Playbook Step Type ori"::Check, "Message Type ori"::"Data.Records.Get",
            '{"tableName":"Dimension Value","tableView":"WHERE(Dimension Code=CONST(' + QDimensionTok + '),Code=CONST(@70.plate))"}', 0, '', 0);
        Lib.AddStatusSuccessCondition(QCodeTok, 80);
        Lib.AddCondition(QCodeTok, 80, "Playbook Cond. Type ori"::Success, 90000, 'noOfRecords', "Playbook Cond. Operator ori"::Equals, '1');
        AddTransformStep(QCodeTok, 90, '{"plate":"@70.plate"}', 'known');
        AddMapping(QCodeTok, 90, 10, 'plate', 'known', "Transform Operation ori"::Copy, '');
        AddTransformStep(QCodeTok, 100, '{"plate":"@70.plate"}', 'unknown');
        AddMapping(QCodeTok, 100, 10, 'plate', 'unknown', "Transform Operation ori"::Copy, '');
        Lib.SetNextSteps(QCodeTok, 80, 90, 100);
        Lib.SetNextSteps(QCodeTok, 90, 0, 0);
        Commit();
    end;

    local procedure StartPlates(PlatesJson: Text): Guid
    var
        Request: JsonObject;
    begin
        DeleteRuns(QCodeTok);
        Request.ReadFrom('{"plates":' + PlatesJson + '}');
        exit(StartPlaybook(QCodeTok, Request));
    end;

    local procedure AssertPlateResult(Id: Guid; Plate: Text; Known: Boolean)
    var
        Instance: Record "Playbook Instance ori";
        Log: Record "Playbook Step Log ori";
    begin
        Instance.Get(Id);
        Assert.AreEqual(Instance.Status::Completed, Instance.Status, Instance."Error Text");
        Assert.AreEqual(Known, Log.Get(Id, 90, 0), 'The step for a known plate: ' + Plate);
        Assert.AreEqual(not Known, Log.Get(Id, 100, 0), 'The failure path: ' + Plate);
        if Known then
            Log.Get(Id, 90, 0);
        Assert.AreEqual(Plate, ReadText(Log.GetRequestSent(), 'plate'), 'The plate reaches the last step.');
    end;

    local procedure StartPlaybook(PlaybookCode: Code[20]; InitialRequest: JsonObject) Id: Guid
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Playbook Msg Handler ori";
        Request: JsonObject;
        Response: JsonObject;
        Serialized: Text;
    begin
        TempArgument.Init();
        TempArgument.Insert();
        Request.Add('playbookCode', PlaybookCode);
        Request.Add('ignoreWarnings', true);
        if InitialRequest.Keys().Count() > 0 then
            Request.Add('initialRequest', InitialRequest);
        TempArgument.SetRequestJson(Request);
        Handler.ExecuteRun(TempArgument);
        Response := TempArgument.GetResponseJson();
        Response.WriteTo(Serialized);
        Assert.AreEqual('Success', Response.GetText('status'), Serialized);
        Evaluate(Id, Response.GetText('instanceId'));
    end;

    local procedure Resume(Id: Guid; Decision: Text; AnswerText: Text): JsonObject
    var
        TempArgument: Record "Message Argument ori" temporary;
        Request: JsonObject;
        AnswerToken: JsonToken;
    begin
        TempArgument.Init();
        TempArgument.Insert();
        Request.Add('instanceId', Format(Id, 0, 4));
        Request.Add('decision', Decision);
        if AnswerText <> '' then begin
            AnswerToken.ReadFrom(AnswerText);
            Request.Add('answer', AnswerToken);
        end;
        TempArgument.SetRequestJson(Request);
        Dispatch.ExecuteInLanguage("Message Type ori"::"Orchestrator.Playbook.Resume", TempArgument, GlobalLanguage());
        exit(TempArgument.GetResponseJson());
    end;

    local procedure GetRun(Id: Guid): JsonObject
    var
        Request: JsonObject;
    begin
        Request.Add('instanceId', Format(Id, 0, 4));
        exit(CallGet(Request));
    end;

    local procedure AssertAccepted(Id: Guid; Decision: Text; AnswerText: Text)
    var
        Response: JsonObject;
        Serialized: Text;
    begin
        Response := Resume(Id, Decision, AnswerText);
        Response.WriteTo(Serialized);
        Assert.AreEqual('Success', Response.GetText('status'), Serialized);
    end;

    local procedure AssertRefused(Id: Guid; Decision: Text; AnswerText: Text; Expected: Text)
    var
        Wait: Record "Playbook Wait ori";
        Response: JsonObject;
        Before: Text;
        After: Text;
    begin
        Wait.Get(Id);
        Wait.GetState().WriteTo(Before);
        Response := Resume(Id, Decision, AnswerText);
        Assert.AreEqual('Error', Response.GetText('status'), 'Refused: ' + AnswerText);
        Assert.IsTrue(Response.GetText('error').Contains(Expected), AnswerText + ' -> ' + Response.GetText('error'));
        Assert.AreNotEqual('', Response.GetText('nextStep'), 'A refusal says what to do next.');
        Wait.Get(Id);
        Wait.GetState().WriteTo(After);
        Assert.AreEqual(Before, After, 'The saved state is unchanged: ' + AnswerText);
        AssertStillWaiting(Id);
    end;

    local procedure AssertStillWaiting(Id: Guid)
    var
        Instance: Record "Playbook Instance ori";
        Wait: Record "Playbook Wait ori";
    begin
        Instance.Get(Id);
        Assert.AreEqual(Instance.Status::"Waiting for Confirmation", Instance.Status, 'The run still waits. ' + Instance."Error Text");
        Assert.AreEqual(0DT, Instance."Answered At", 'No answer was recorded.');
        Wait.Get(Id);
        Assert.AreEqual(Wait.Phase::Confirmation, Wait.Phase, 'The wait is open.');
    end;

    local procedure AssertListNotStarted(ListPath: Text[250]; LineKey: Text[250]; PropertyNames: Text[2048]; English: Text; Icelandic: Text)
    var
        TempArgument: Record "Message Argument ori" temporary;
        Instance: Record "Playbook Instance ori";
        Handler: Codeunit "Playbook Msg Handler ori";
        Request: JsonObject;
    begin
        BuildListSteps(ListPath, LineKey, PropertyNames);
        TempArgument.Init();
        TempArgument.Insert();
        Request.Add('playbookCode', LCodeTok);
        Request.Add('ignoreWarnings', true);
        TempArgument.SetRequestJson(Request);
        Handler.ExecuteRun(TempArgument);
        Assert.AreEqual('Error', TempArgument.GetResponseJson().GetText('status'), 'Verify stops the run: ' + English);
        AssertHasText(TempArgument.GetResponseJson().GetText('error'), English, Icelandic);
        Instance.SetRange("Playbook Code", LCodeTok);
        Assert.RecordIsEmpty(Instance);
    end;

    local procedure AssertFailedBeforeWait(Id: Guid; English: Text; Icelandic: Text)
    var
        Instance: Record "Playbook Instance ori";
        Wait: Record "Playbook Wait ori";
    begin
        Instance.Get(Id);
        Assert.AreEqual(Instance.Status::Failed, Instance.Status, 'The run failed: ' + English);
        AssertHasText(Instance."Error Text", English, Icelandic);
        Assert.IsFalse(Instance."Error Text".Contains('AA111'), 'The reason never repeats a value.');
        Assert.IsFalse(Wait.Get(Id), 'The run does not wait.');
    end;

    local procedure AssertStepGot(Id: Guid; Expected: Text)
    var
        Log: Record "Playbook Step Log ori";
    begin
        Log.Get(Id, 20, 0);
        Assert.AreEqual(Expected, ReadText(Log.GetRequestSent(), 'step'), 'The whole value.');
        Assert.AreEqual('Plate ' + Expected + '.', ReadText(Log.GetRequestSent(), 'text'), 'Inside a longer text.');
    end;

    local procedure AssertSetting(AnswerName: Text[50]; ChoicesFrom: Text[250]; AllowOther: Boolean; Required: Boolean; Pattern: Text[250]; Code: Text; Severity: Text)
    var
        Step: Record "Playbook Step ori";
        Verify: Codeunit "Playbook Verify ori";
        Findings: JsonArray;
        Serialized: Text;
        StepNo: Integer;
    begin
        Step.Get(QCodeTok, 10);
        Step."Answer Name" := AnswerName;
        Step."Answer Label" := '';
        Step."Choice Property" := '';
        Step."Choices From" := ChoicesFrom;
        Step."Allow Another Value" := AllowOther;
        Step."Answer Required" := Required;
        Step."Answer Pattern" := Pattern;
        Step.Modify();
        Verify.GetFindings(QCodeTok, Findings);
        Findings.WriteTo(Serialized);
        StepNo := 10;
        if Code = 'UnknownFieldReference' then
            StepNo := 20;
        Assert.IsTrue(HasFindingWith(Findings, Code, Severity, StepNo), Code + ' for ' + AnswerName + ' ' + ChoicesFrom + ': ' + Serialized);
    end;

    local procedure AssertNoAnswerFinding()
    var
        Verify: Codeunit "Playbook Verify ori";
        Findings: JsonArray;
        Serialized: Text;
    begin
        Verify.GetFindings(QCodeTok, Findings);
        Findings.WriteTo(Serialized);
        Assert.IsFalse(Serialized.Contains('"Answer') or Serialized.Contains('UnknownFieldReference'), Serialized);
    end;

    local procedure HasFindingWith(Findings: JsonArray; Code: Text; Severity: Text; StepNo: Integer): Boolean
    var
        Finding: JsonToken;
    begin
        foreach Finding in Findings do
            if (Finding.AsObject().GetText('code') = Code) and (Finding.AsObject().GetText('severity') = Severity) and (Finding.AsObject().GetInteger('stepNo') = StepNo) then
                exit(true);
        exit(false);
    end;

    local procedure AssertHasText(Actual: Text; English: Text; Icelandic: Text)
    begin
        Assert.IsTrue(Actual.Contains(English) or Actual.Contains(Icelandic), Actual);
    end;

    local procedure ThreePlates(): Text
    begin
        exit('[{"value":"AA111"},{"value":"BB222"},{"value":"CC333"}]');
    end;

    local procedure ManyPlates(NumberOf: Integer; WithDuplicate: Boolean) Result: Text
    var
        Plates: JsonArray;
        Index: Integer;
    begin
        for Index := 1 to NumberOf do
            Plates.Add('P' + Format(Index, 0, 9));
        if WithDuplicate then
            Plates.Add('P1');
        Plates.WriteTo(Result);
    end;

    local procedure ReferenceTexts() Texts: List of [Text]
    begin
        Texts.Add('@10.x');
        Texts.Add('@_who');
        Texts.Add('{{plate}}');
    end;

    local procedure AnswerJson(Value: Text) Result: Text
    var
        AnswerObject: JsonObject;
    begin
        AnswerObject.Add('plate', Value);
        AnswerObject.WriteTo(Result);
    end;

    local procedure ReadText(JsonText: Text; PropertyName: Text): Text
    var
        Content: JsonObject;
    begin
        Content.ReadFrom(JsonText);
        exit(Content.GetText(PropertyName));
    end;

    local procedure GetLanguages() Languages: List of [Integer]
    begin
        Languages.Add(1033);
        Languages.Add(1039);
    end;

    local procedure Pick(LanguageId: Integer; English: Text; Icelandic: Text): Text
    begin
        if LanguageId = 1039 then
            exit(Icelandic);
        exit(English);
    end;

    local procedure DeleteRuns(PlaybookCode: Code[20])
    var
        Instance: Record "Playbook Instance ori";
    begin
        Instance.SetRange("Playbook Code", PlaybookCode);
        Instance.DeleteAll(true);
    end;

    local procedure CleanQuestion()
    var
        Dimension: Record Microsoft.Finance.Dimension.Dimension;
        DimensionValue: Record Microsoft.Finance.Dimension."Dimension Value";
    begin
        DeleteRuns(QCodeTok);
        DeleteRuns(QChildTok);
        Lib.Cleanup(QCodeTok);
        Lib.Cleanup(QChildTok);
        DimensionValue.SetRange("Dimension Code", QDimensionTok);
        DimensionValue.DeleteAll();
        if Dimension.Get(QDimensionTok) then
            Dimension.Delete();
        Commit();
    end;

    /// <summary>#548 AC1, AC4: the card continues a copy run in the session while setup mode is on, in both languages.</summary>
    [Test]
    [HandlerFunctions('Issue548Message')]
    procedure Issue548_AC1_CardContinuesInSession()
    var
        Instance: Record "Playbook Instance ori";
        Target: Record "Copy Marker Target ori";
        Bound: Codeunit "Data Copy Tests ori";
        Card: TestPage "Playbook Instance Card ori";
        Statuses: List of [Enum "Playbook Inst. Status ori"];
        Rows: List of [Integer];
        Jobs: List of [Integer];
        LanguageId: Integer;
        SavedLanguage: Integer;
        JobsBefore: Integer;
        Id: Guid;
    begin
        Clear(Messages548);
        SavedLanguage := GlobalLanguage();
        SetupModeOn548();
        foreach LanguageId in Languages548() do begin
            Build548('Run', Id);
            JobsBefore := WaitJobs548();
            // [GIVEN] In Icelandic the mapping is also restricted when setup mode is off.
            if LanguageId = 1039 then begin
                Bound.NativeSetPolicyCase(1);
                BindSubscription(Bound);
            end;
            GlobalLanguage(LanguageId);
            Card.OpenView();
            Card.GoToKey(Id);
            Card.ConfirmRun.Invoke();
            Card.Close();
            GlobalLanguage(SavedLanguage);
            if LanguageId = 1039 then
                UnbindSubscription(Bound);
            Instance.Get(Id);
            Statuses.Add(Instance.Status);
            Rows.Add(Target.Count());
            Jobs.Add(WaitJobs548() - JobsBefore);
            Cleanup548();
        end;
        SetupModeOff548();
        Assert.AreEqual(Instance.Status::Completed, Statuses.Get(1), 'en-US run completes from the card.');
        Assert.AreEqual(Instance.Status::Completed, Statuses.Get(2), 'is-IS run with a restricted mapping completes from the card.');
        Assert.AreEqual(2, Rows.Get(1), 'en-US rows are copied.');
        Assert.AreEqual(2, Rows.Get(2), 'is-IS rows are copied.');
        Assert.AreEqual(0, Jobs.Get(1) + Jobs.Get(2), 'A test session is not a job: no job may have been booked.');
        Assert.AreEqual(2, Messages548.Count(), 'One message per answer.');
        Assert.AreEqual(SessionRunLbl, Messages548.Get(1), 'en-US message.');
        Assert.AreEqual(SessionRunIsTok, Messages548.Get(2), 'is-IS message.');
    end;

    /// <summary>#548 AC1, AC4: the list does the same, also when only a copy preview follows the confirmation.</summary>
    [Test]
    [HandlerFunctions('Issue548Message')]
    procedure Issue548_AC1_ListContinuesInSessionForPreview()
    var
        Instance: Record "Playbook Instance ori";
        Log: Record "Playbook Step Log ori";
        Runs: TestPage "Playbook Instances ori";
        Statuses: List of [Enum "Playbook Inst. Status ori"];
        Previews: List of [Text];
        LanguageId: Integer;
        SavedLanguage: Integer;
        JobsBefore: Integer;
        Booked: Integer;
        Id: Guid;
    begin
        Clear(Messages548);
        SavedLanguage := GlobalLanguage();
        SetupModeOn548();
        foreach LanguageId in Languages548() do begin
            Build548('Preview', Id);
            JobsBefore := WaitJobs548();
            GlobalLanguage(LanguageId);
            Runs.OpenView();
            Runs.GoToKey(Id);
            Runs.ConfirmRun.Invoke();
            Runs.Close();
            GlobalLanguage(SavedLanguage);
            Instance.Get(Id);
            Statuses.Add(Instance.Status);
            Booked += WaitJobs548() - JobsBefore;
            Log.Get(Id, 20, 0);
            Previews.Add(Log.GetResponseReceived());
            Cleanup548();
        end;
        SetupModeOff548();
        Assert.AreEqual(Instance.Status::Completed, Statuses.Get(1), 'en-US preview run completes from the list.');
        Assert.AreEqual(Instance.Status::Completed, Statuses.Get(2), 'is-IS preview run completes from the list.');
        Assert.IsFalse(Previews.Get(1).Contains('ForegroundOnly'), Previews.Get(1));
        Assert.IsFalse(Previews.Get(2).Contains('ForegroundOnly'), Previews.Get(2));
        Assert.AreEqual(0, Booked, 'No job was booked.');
        Assert.AreEqual(SessionRunLbl, Messages548.Get(1), 'en-US message.');
        Assert.AreEqual(SessionRunIsTok, Messages548.Get(2), 'is-IS message.');
    end;

    /// <summary>#548 AC2, AC4: Resume refuses background true without changing anything, and the same run then completes.</summary>
    [Test]
    procedure Issue548_AC2_ResumeRefusesBackground()
    var
        Wait: Record "Playbook Wait ori";
        Instance: Record "Playbook Instance ori";
        Target: Record "Copy Marker Target ori";
        File: Record "Playbook Confirm File ori";
        Refusals: List of [Text];
        Untouched: List of [Boolean];
        Completions: List of [Text];
        Response: JsonObject;
        Written: Text;
        LanguageId: Integer;
        SavedLanguage: Integer;
        JobsBefore: Integer;
        Id: Guid;
    begin
        SavedLanguage := GlobalLanguage();
        SetupModeOn548();
        foreach LanguageId in Languages548() do begin
            Build548('Files', Id);
            JobsBefore := WaitJobs548();
            GlobalLanguage(LanguageId);
            Response := Resume548(Id, true);
            Response.WriteTo(Written);
            Refusals.Add(Written);
            Instance.Get(Id);
            File.SetRange("Instance ID", Id);
            Untouched.Add(
              Wait.Get(Id) and (Wait.Phase = Wait.Phase::Confirmation) and (Instance."Answered At" = 0DT) and
              IsNullGuid(Instance."Answered By") and (Instance."Answer Source" = '') and (Instance."Answer Reason" = '') and
              (File.Count() = 1) and (WaitJobs548() = JobsBefore) and (Target.Count() = 0));
            Response := Resume548(Id, false);
            Response.WriteTo(Written);
            Completions.Add(Written);
            GlobalLanguage(SavedLanguage);
            Untouched.Add(Target.Count() = 2);
            Cleanup548();
        end;
        SetupModeOff548();
        Assert.IsTrue(Refusals.Get(1).Contains(SessionOnlyLbl), Refusals.Get(1));
        Assert.IsTrue(Refusals.Get(1).Contains(SessionNextLbl), Refusals.Get(1));
        Assert.IsTrue(Refusals.Get(2).Contains(SessionOnlyIsTok), Refusals.Get(2));
        Assert.IsTrue(Refusals.Get(2).Contains(SessionNextIsTok), Refusals.Get(2));
        foreach Written in Refusals do begin
            Response.ReadFrom(Written);
            Assert.AreEqual('Error', Response.GetText('status'), Written);
            Assert.IsTrue(Written.Contains('"background"') and Written.Contains('"false"'), Written);
            Assert.IsTrue(Written.Contains('PreconditionFailed'), Written);
        end;
        foreach Written in Completions do begin
            Response.ReadFrom(Written);
            Assert.AreEqual('Completed', Response.GetText('playbookStatus'), Written);
        end;
        Assert.IsFalse(Untouched.Contains(false), 'The refusal changes nothing and the same run then copies both rows.');
    end;

    /// <summary>#548 AC3: with setup mode off the job is booked as before, also for a copy step, and it finishes the run.</summary>
    [Test]
    procedure Issue548_AC3_SetupOffBooksJob()
    var
        Wait: Record "Playbook Wait ori";
        Entry: Record "Job Queue Entry";
        Card: TestPage "Playbook Instance Card ori";
        SavedLanguage: Integer;
        LanguageId: Integer;
        Id: Guid;
    begin
        SavedLanguage := GlobalLanguage();
        // [GIVEN] The playbook source was approved in an earlier window, which is closed now.
        SetupModeOn548();
        SetupModeOff548();
        foreach LanguageId in Languages548() do begin
            // [WHEN] The card confirms. No message handler: a message would fail the test.
            Build548('Run', Id);
            GlobalLanguage(LanguageId);
            Card.OpenView();
            Card.GoToKey(Id);
            Card.ConfirmRun.Invoke();
            Card.Close();
            GlobalLanguage(SavedLanguage);
            Wait.Get(Id);
            Assert.AreEqual(Wait.Phase::"Confirmation Queued", Wait.Phase, 'The job takes the run.');
            Assert.IsTrue(Entry.Get(Wait."Job Queue Entry ID"), 'A job is booked.');
            if Entry.Delete(true) then;
            Cleanup548();
        end;
    end;

    /// <summary>#548 AC2, AC3: only a copy step that can follow this confirmation keeps the run in the session.</summary>
    [Test]
    procedure Issue548_AC3_OnlyReachableCopySteps()
    var
        Wait: Record "Playbook Wait ori";
        Entry: Record "Job Queue Entry";
        Shapes: List of [Text];
        Expected: List of [Boolean];
        Refused: List of [Boolean];
        Response: JsonObject;
        Shape: Text;
        Index: Integer;
        Id: Guid;
    begin
        AddShape548(Shapes, Expected, 'Failure', true);
        AddShape548(Shapes, Expected, 'Child', true);
        AddShape548(Shapes, Expected, 'UnnamedChild', true);
        AddShape548(Shapes, Expected, 'PastDisabled', true);
        AddShape548(Shapes, Expected, 'None', false);
        AddShape548(Shapes, Expected, 'Disabled', false);
        AddShape548(Shapes, Expected, 'SecondConfirm', false);
        AddShape548(Shapes, Expected, 'ChildCircle', false);
        SetupModeOn548();
        foreach Shape in Shapes do begin
            Build548(Shape, Id);
            Response := Resume548(Id, true);
            Refused.Add(Response.GetText('status') = 'Error');
            if Wait.Get(Id) then
                if Entry.Get(Wait."Job Queue Entry ID") then
                    Entry.Delete(true);
            Cleanup548();
        end;
        SetupModeOff548();
        for Index := 1 to Shapes.Count() do
            Assert.AreEqual(Expected.Get(Index), Refused.Get(Index), 'Background refused for playbook shape ' + Shapes.Get(Index));
    end;

    /// <summary>#548: the setup mode question and the step walk work for a starter without SUPER.</summary>
    [Test]
    procedure Issue548_AC2_RestrictedStarterIsRefused()
    var
        Lower: Codeunit "Library - Lower Permissions";
        Confirmation: Codeunit "Playbook Confirmation ori";
        Refusal: Text;
        Answered: Boolean;
        Session: Boolean;
        Id: Guid;
    begin
        Lower.SetOutsideO365Scope();
        SetupModeOn548();
        Build548('Run', Id);
        Lower.SetExactPermissionSet('BIFROST Full ori');
        Lower.AddPermissionSet('BIFROST API ori');
        Lower.AddPermissionSet('BIFROST Orchestr ori');
        Lower.AddPermissionSet('BIFROST PlaybAdm ori');
        Lower.AddPermissionSet('D365 BASIC');
        Answered := Confirmation.Answer(Id, 'confirm', '', true, false, Refusal);
        Session := Confirmation.IsSessionRefusal();
        Lower.SetOutsideO365Scope();
        Cleanup548();
        SetupModeOff548();
        Assert.IsFalse(Answered, 'Refused.');
        Assert.IsTrue(Session, Refusal);
    end;

    /// <summary>#559 with #548: a question before a copy step in setup mode. Resume refuses background true without storing the answer; the dialog asks first, and the run then continues in the session with the answer.</summary>
    [Test]
    [HandlerFunctions('AnswerDialog,Issue548Message')]
    procedure Q559_QuestionBeforeCopyStepInSetupMode()
    var
        Instance: Record "Playbook Instance ori";
        Wait: Record "Playbook Wait ori";
        Target: Record "Copy Marker Target ori";
        Log: Record "Playbook Step Log ori";
        Card: TestPage "Playbook Instance Card ori";
        Refusals: List of [Text];
        Untouched: List of [Boolean];
        Statuses: List of [Enum "Playbook Inst. Status ori"];
        Answers: List of [Text];
        Rows: List of [Integer];
        Written: Text;
        LanguageId: Integer;
        SavedLanguage: Integer;
        JobsBefore: Integer;
        Booked: Integer;
        Id: Guid;
    begin
        Clear(Messages548);
        DialogOpened := 0;
        DialogPick := false;
        DialogCancel := false;
        DialogValue := 'ZZ999';
        SavedLanguage := GlobalLanguage();
        SetupModeOn548();
        foreach LanguageId in Languages548() do begin
            Build548('Question', Id);
            JobsBefore := WaitJobs548();
            GlobalLanguage(LanguageId);
            Resume548(Id, true, 'AA111').WriteTo(Written);
            Refusals.Add(Written);
            Instance.Get(Id);
            Untouched.Add(Wait.Get(Id) and (Wait.Phase = Wait.Phase::Confirmation) and (Instance."Answered At" = 0DT) and not Log.Get(Id, 10, 0));
            Card.OpenView();
            Card.GoToKey(Id);
            Card.ConfirmRun.Invoke();
            Card.Close();
            GlobalLanguage(SavedLanguage);
            Instance.Get(Id);
            Statuses.Add(Instance.Status);
            Log.Get(Id, 10, 0);
            Answers.Add(Log.GetResponseReceived());
            Rows.Add(Target.Count());
            Booked += WaitJobs548() - JobsBefore;
            Cleanup548();
        end;
        SetupModeOff548();
        Assert.IsTrue(Refusals.Get(1).Contains(SessionOnlyLbl) and Refusals.Get(1).Contains(SessionNextLbl), Refusals.Get(1));
        Assert.IsTrue(Refusals.Get(2).Contains(SessionOnlyIsTok) and Refusals.Get(2).Contains(SessionNextIsTok), Refusals.Get(2));
        Assert.IsFalse(Untouched.Contains(false), 'The refusal stores no answer.');
        Assert.AreEqual(2, DialogOpened, 'The dialog asked once per run.');
        Assert.AreEqual(2, Messages548.Count(), 'One message per run.');
        Assert.AreEqual(SessionRunLbl, Messages548.Get(1), 'en-US message.');
        Assert.AreEqual(SessionRunIsTok, Messages548.Get(2), 'is-IS message.');
        Assert.AreEqual(Instance.Status::Completed, Statuses.Get(1), 'en-US run completes.');
        Assert.AreEqual(Instance.Status::Completed, Statuses.Get(2), 'is-IS run completes.');
        Assert.AreEqual('{"answer":{"plate":"ZZ999"}}', Answers.Get(1), 'en-US answer.');
        Assert.AreEqual('{"answer":{"plate":"ZZ999"}}', Answers.Get(2), 'is-IS answer.');
        Assert.AreEqual(2, Rows.Get(1), 'en-US run copies both rows.');
        Assert.AreEqual(2, Rows.Get(2), 'is-IS run copies both rows.');
        Assert.AreEqual(0, Booked, 'No job was booked.');
    end;

    [MessageHandler]
    procedure Issue548Message(MessageText: Text[1024])
    begin
        Messages548.Add(MessageText);
    end;

    local procedure Languages548() Languages: List of [Integer]
    begin
        Languages.Add(1033);
        Languages.Add(1039);
    end;

    local procedure AddShape548(var Shapes: List of [Text]; var Expected: List of [Boolean]; Shape: Text; Refused: Boolean)
    begin
        Shapes.Add(Shape);
        Expected.Add(Refused);
    end;

    local procedure SetupModeOn548()
    var
        CopyLib: Codeunit "Data Copy Tests ori";
        Wizard: TestPage "Setup Mode Wizard ori";
        Request: JsonObject;
    begin
        Wizard.OpenEdit();
        Wizard.Next.Invoke();
        Wizard.Finish.Invoke();
        Commit();
        Request.Add('action', 'Approve');
        CopyLib.MsgAssertSuccess(CopyLib.MsgDispatchFrom("Message Type ori"::"Session.Source.Approve", Request, false, PlaybookSourceTok));
    end;

    local procedure SetupModeOff548()
    var
        Wizard: TestPage "Setup Mode Wizard ori";
    begin
        Wizard.OpenEdit();
        Wizard.EndSetupMode.Invoke();
        Commit();
    end;

    local procedure Cleanup548()
    var
        CopyLib: Codeunit "Data Copy Tests ori";
    begin
        Lib.Cleanup(ChildTok);
        Lib.Cleanup(CodeTok);
        CopyLib.MsgCleanup();
    end;

    local procedure WaitJobs548(): Integer
    var
        Entry: Record "Job Queue Entry";
    begin
        Entry.SetRange("Object ID to Run", Codeunit::"Playbook Wait Job ori");
        exit(Entry.Count());
    end;

    local procedure Resume548(Id: Guid; Background: Boolean): JsonObject
    begin
        exit(Resume548(Id, Background, ''));
    end;

    local procedure Resume548(Id: Guid; Background: Boolean; Plate: Text): JsonObject
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Playbook Confirm Handler ori";
        Request: JsonObject;
        AnswerObject: JsonObject;
    begin
        TempArgument.Init();
        TempArgument.Insert();
        Request.Add('instanceId', Format(Id, 0, 4));
        Request.Add('decision', 'confirm');
        if Plate <> '' then begin
            AnswerObject.Add('plate', Plate);
            Request.Add('answer', AnswerObject);
        end;
        Request.Add('background', Background);
        TempArgument.SetRequestJson(Request);
        Handler.ExecuteResume(TempArgument);
        exit(TempArgument.GetResponseJson());
    end;

    /// <summary>A marker copy mapping and a playbook that waits for confirmation at step 10, run up to that wait.</summary>
    local procedure Build548(Shape: Text; var Id: Guid)
    var
        Mapping: Record "Copy Table Mapping ori";
        TempArgument: Record "Message Argument ori" temporary;
        CopyLib: Codeunit "Data Copy Tests ori";
        Handler: Codeunit "Playbook Msg Handler ori";
        Request: JsonObject;
        Response: JsonObject;
        CopyRequest: Text;
        PreviewRequest: Text;
        Written: Text;
    begin
        Cleanup548();
        CopyLib.MsgSetup(Mapping, 2);
        Mapping.Get(Mapping.ID);
        CopyLib.MsgConfirm(Mapping, 2).WriteTo(CopyRequest);
        CopyLib.MsgRequest(Mapping.Code, '').WriteTo(PreviewRequest);
        Lib.CreatePlaybook(CodeTok);
        if Shape = 'Files' then begin
            Lib.AddStep(CodeTok, 5, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Content.Convert", '{"text":"x548","output":"staged","fileName":"x548.txt","contentType":"text/plain"}', 0, '', 0);
            SetResultPath548(5, 'stagingId');
        end;
        AddConfirmation548(10);
        if Shape = 'Question' then
            AskPlate548(10);
        case Shape of
            'Run', 'Files', 'Question':
                AddMessage548(CodeTok, 20, "Message Type ori"::"Orchestrator.CopyMapping.Run", CopyRequest);
            'Preview':
                AddMessage548(CodeTok, 20, "Message Type ori"::"Orchestrator.CopyMapping.Preview", PreviewRequest);
            'None':
                AddMessage548(CodeTok, 20, "Message Type ori"::"Data.Content.Convert", '{"text":"x548"}');
            'Disabled', 'PastDisabled':
                begin
                    AddMessage548(CodeTok, 20, "Message Type ori"::"Orchestrator.CopyMapping.Run", CopyRequest);
                    DisableStep548(20);
                    if Shape = 'PastDisabled' then
                        AddMessage548(CodeTok, 30, "Message Type ori"::"Orchestrator.CopyMapping.Run", CopyRequest);
                end;
            'Failure':
                begin
                    AddMessage548(CodeTok, 20, "Message Type ori"::"Data.Content.Convert", '{"text":"x548"}');
                    AddMessage548(CodeTok, 30, "Message Type ori"::"Orchestrator.CopyMapping.Run", CopyRequest);
                    Lib.SetNextSteps(CodeTok, 20, 0, 30);
                end;
            'SecondConfirm':
                begin
                    AddConfirmation548(20);
                    AddMessage548(CodeTok, 30, "Message Type ori"::"Orchestrator.CopyMapping.Run", CopyRequest);
                end;
            'Child', 'ChildCircle':
                begin
                    Lib.CreatePlaybook(ChildTok);
                    if Shape = 'Child' then
                        AddMessage548(ChildTok, 10, "Message Type ori"::"Orchestrator.CopyMapping.Run", CopyRequest)
                    else
                        AddMessage548(ChildTok, 10, "Message Type ori"::"Orchestrator.Playbook.Run", '{"playbookCode":"' + ChildTok + '"}');
                    AddMessage548(CodeTok, 20, "Message Type ori"::"Orchestrator.Playbook.Run", '{"playbookCode":"' + ChildTok + '"}');
                end;
            'UnnamedChild':
                AddMessage548(CodeTok, 20, "Message Type ori"::"Orchestrator.Playbook.Run", '{"playbookCode":"@_initial.data.code"}');
        end;
        Commit();
        TempArgument.Init();
        TempArgument.Insert();
        Request.Add('playbookCode', CodeTok);
        Request.Add('ignoreWarnings', true);
        TempArgument.SetRequestJson(Request);
        Handler.ExecuteRun(TempArgument);
        Response := TempArgument.GetResponseJson();
        Response.WriteTo(Written);
        Assert.AreEqual('Success', Response.GetText('status'), Written);
        Id := Response.GetText('instanceId');
    end;

    local procedure AddMessage548(PlaybookCode: Code[20]; StepNo: Integer; MessageType: Enum "Message Type ori"; Template: Text)
    begin
        Lib.AddStep(PlaybookCode, StepNo, "Playbook Step Type ori"::Action, MessageType, Template, 0, '', 0);
    end;

    local procedure AddConfirmation548(StepNo: Integer)
    var
        Step: Record "Playbook Step ori";
    begin
        Lib.AddStep(CodeTok, StepNo, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Content.Convert", '', 0, '', 0);
        Step.Get(CodeTok, StepNo);
        Step."Step Kind" := Step."Step Kind"::WaitForConfirmation;
        Step."Confirmation Title" := 'Confirm the copy';
        if HasStagedStep548() then
            Step."Confirmation Files" := '5.stagingId';
        Step.Modify();
    end;

    local procedure HasStagedStep548(): Boolean
    var
        Step: Record "Playbook Step ori";
    begin
        exit(Step.Get(CodeTok, 5));
    end;

    local procedure SetResultPath548(StepNo: Integer; Path: Text[250])
    var
        Step: Record "Playbook Step ori";
    begin
        Step.Get(CodeTok, StepNo);
        Step."Result Log Paths" := Path;
        Step.Modify();
    end;

    local procedure AskPlate548(StepNo: Integer)
    var
        Step: Record "Playbook Step ori";
    begin
        Step.Get(CodeTok, StepNo);
        Step."Answer Name" := 'plate';
        Step."Answer Label" := 'License plate';
        Step."Allow Another Value" := true;
        Step."Answer Required" := true;
        Step.Modify();
    end;

    local procedure DisableStep548(StepNo: Integer)
    var
        Step: Record "Playbook Step ori";
    begin
        Step.Get(CodeTok, StepNo);
        Step.Disabled := true;
        Step.Modify();
    end;

    [Test]
    procedure Cue574_AC01_WindowLimitAndStatuses()
    var
        RunCues: Codeunit "Playbook Run Cues ori";
        WindowStart: DateTime;
        CountedAt: DateTime;
        Recent: Integer;
        Failed: Integer;
        Running: Integer;
        Waiting: Integer;
        RunningBefore: Integer;
        WaitingBefore: Integer;
        Status: Integer;
    begin
        DeleteCueRuns();
        CountedAt := RoundDateTime(CurrentDateTime(), 1000);
        Assert.AreEqual(CountedAt - 86400000, RunCues.WindowStartAt(CountedAt), 'The window is exactly 24 hours.');
        // [GIVEN] A window start that no other run on the tenant has reached.
        WindowStart := CountedAt + 30 * 86400000L;
        RunCues.CountRuns(WindowStart, Recent, Failed, RunningBefore, WaitingBefore);
        Assert.AreEqual(0, Recent, 'No runs in the window');
        Assert.AreEqual(0, Failed, 'No failed runs in the window');
        // [WHEN] Every status has a run before, at and after the limit.
        for Status := 0 to 7 do begin
            InsertCueRun("Playbook Inst. Status ori".FromInteger(Status), WindowStart - 1000);
            InsertCueRun("Playbook Inst. Status ori".FromInteger(Status), WindowStart);
            InsertCueRun("Playbook Inst. Status ori".FromInteger(Status), WindowStart + 3600000);
        end;
        RunCues.CountRuns(WindowStart, Recent, Failed, Running, Waiting);
        // [THEN] The limit is included, drafts and earlier runs are not; rejected and cancelled are not failed.
        Assert.AreEqual(14, Recent, 'Seven statuses, at and after the limit');
        Assert.AreEqual(2, Failed, 'Failed runs, at and after the limit');
        Assert.AreEqual(RunningBefore + 3, Running, 'Running has no time limit');
        Assert.AreEqual(WaitingBefore + 3, Waiting, 'Waiting has no time limit and no confirmations');
        DeleteCueRuns();
    end;

    [Test]
    [HandlerFunctions('CueRunsHandler')]
    procedure Cue574_AC01_AC04_CuesAndListsAgree()
    var
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        VerifyCues574('Runs (24 h)', 'Failed Runs (24 h)', 'Running Now', 'Waiting');
        GlobalLanguage(1039);
        VerifyCues574('Keyrslur (24 klst.)', 'Misheppnaðar keyrslur (24 klst.)', 'Í keyrslu núna', 'Bíða næstu tilraunar');
        GlobalLanguage(PreviousLanguage);
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Cue574_AC02_CountByPermission()
    var
        Instance: Record "Playbook Instance ori";
        Lower: Codeunit "Library - Lower Permissions";
        RunCues: Codeunit "Playbook Run Cues ori";
        WindowStart: DateTime;
        Set: Text;
        Recent: Integer;
        Failed: Integer;
        Running: Integer;
        Waiting: Integer;
    begin
        Lower.SetOutsideO365Scope();
        DeleteCueRuns();
        WindowStart := RoundDateTime(CurrentDateTime(), 1000) + 30 * 86400000L;
        InsertCueRun(Instance.Status::Failed, WindowStart);
        Commit();
        // [THEN] Without access to the runs nothing is counted and the Bifröst page opens.
        SetCueRole(Lower, '');
        Assert.IsFalse(Instance.ReadPermission(), 'The role has no access to playbook runs.');
        RunCues.CountRuns(WindowStart, Recent, Failed, Running, Waiting);
        Assert.AreEqual(0, Recent + Failed + Running + Waiting, 'Nothing is read without access.');
        OpenOverview574();
        // [THEN] An event administrator reads the runs but has no access to the part page; the Bifröst page opens.
        // TestPage does not apply AccessByPermission for a mocked permission set, so only the opening is asserted.
        SetCueRole(Lower, 'BIFROST EventAdm ori');
        OpenOverview574();
        // [THEN] A viewer and an administrator count the runs, also those they did not start.
        foreach Set in 'BIFROST PlaybVw ori,BIFROST Orchestr ori'.Split(',') do begin
            SetCueRole(Lower, CopyStr(Set, 1, 20));
            RunCues.CountRuns(WindowStart, Recent, Failed, Running, Waiting);
            Assert.AreEqual(1, Recent, Set);
            Assert.AreEqual(1, Failed, Set);
            OpenOverview574();
        end;
        Lower.SetOutsideO365Scope();
        DeleteCueRuns();
    end;

    [Test]
    procedure Cue574_AC03_RowsReadDoNotGrowWithOldRuns()
    var
        Instance: Record "Playbook Instance ori";
        RowsAt100: BigInteger;
        RowsAt5000: BigInteger;
        OldStart: DateTime;
        No: Integer;
    begin
        DeleteCueRuns();
        InsertCueRun(Instance.Status::Completed, CurrentDateTime());
        InsertCueRun(Instance.Status::Failed, CurrentDateTime());
        InsertCueRun(Instance.Status::Running, CurrentDateTime());
        InsertCueRun(Instance.Status::Waiting, CurrentDateTime());
        OldStart := CurrentDateTime() - 2 * 86400000L;
        for No := 1 to 100 do
            InsertCueRun(Instance.Status::Completed, OldStart - No * 1000);
        Commit();
        RowsAt100 := CueRowsRead();
        for No := 101 to 5000 do
            InsertCueRun(Instance.Status::Completed, OldStart - No * 1000);
        Commit();
        RowsAt5000 := CueRowsRead();
        Assert.IsTrue(RowsAt5000 - RowsAt100 <= 10, StrSubstNo(RowsReadTok, RowsAt100, RowsAt5000));
        DeleteCueRuns();
    end;

    local procedure VerifyCues574(RecentCaption: Text; FailedCaption: Text; RunningCaption: Text; WaitingCaption: Text)
    var
        Overview: TestPage "Bifrost ori";
        Before: array[4] of Integer;
        Status: Integer;
    begin
        DeleteCueRuns();
        Overview.OpenView();
        Assert.AreEqual(RecentCaption, Overview.PlaybookCues.RecentRuns.Caption, 'Runs caption');
        Assert.AreEqual(FailedCaption, Overview.PlaybookCues.FailedRuns.Caption, 'Failed caption');
        Assert.AreEqual(RunningCaption, Overview.PlaybookCues.RunningRuns.Caption, 'Running caption');
        Assert.AreEqual(WaitingCaption, Overview.PlaybookCues.WaitingRuns.Caption, 'Waiting caption');
        Before[1] := Overview.PlaybookCues.RecentRuns.AsInteger();
        Before[2] := Overview.PlaybookCues.FailedRuns.AsInteger();
        Before[3] := Overview.PlaybookCues.RunningRuns.AsInteger();
        Before[4] := Overview.PlaybookCues.WaitingRuns.AsInteger();
        Overview.Close();
        for Status := 0 to 7 do begin
            InsertCueRun("Playbook Inst. Status ori".FromInteger(Status), CurrentDateTime() - 3600000 - Status * 1000);
            InsertCueRun("Playbook Inst. Status ori".FromInteger(Status), CurrentDateTime() - 25 * 3600000L);
        end;
        Commit();
        Overview.OpenView();
        Assert.AreEqual(Before[1] + 7, Overview.PlaybookCues.RecentRuns.AsInteger(), 'Runs of the last 24 hours');
        Assert.AreEqual(Before[2] + 1, Overview.PlaybookCues.FailedRuns.AsInteger(), 'Failed runs of the last 24 hours');
        Assert.AreEqual(Before[3] + 2, Overview.PlaybookCues.RunningRuns.AsInteger(), 'Running now');
        Assert.AreEqual(Before[4] + 2, Overview.PlaybookCues.WaitingRuns.AsInteger(), 'Waiting');
        DrillDownRows := 0;
        Overview.PlaybookCues.RecentRuns.Drilldown();
        Assert.AreEqual(Before[1] + 7, DrillDownRows, 'Runs list');
        DrillDownRows := 0;
        Overview.PlaybookCues.FailedRuns.Drilldown();
        Assert.AreEqual(Before[2] + 1, DrillDownRows, 'Failed list');
        DrillDownRows := 0;
        Overview.PlaybookCues.RunningRuns.Drilldown();
        Assert.AreEqual(Before[3] + 2, DrillDownRows, 'Running list');
        DrillDownRows := 0;
        Overview.PlaybookCues.WaitingRuns.Drilldown();
        Assert.AreEqual(Before[4] + 2, DrillDownRows, 'Waiting list');
        Overview.Close();
        DeleteCueRuns();
    end;

    [PageHandler]
    procedure CueRunsHandler(var Runs: TestPage "Playbook Instances ori")
    var
        Previous: DateTime;
    begin
        Previous := 0DT;
        if Runs.First() then
            repeat
                if DrillDownRows > 0 then
                    Assert.IsTrue(Runs."Started At".AsDateTime() <= Previous, 'Newest run first');
                Previous := Runs."Started At".AsDateTime();
                DrillDownRows += 1;
            until not Runs.Next();
    end;

    local procedure SetCueRole(var Lower: Codeunit "Library - Lower Permissions"; RoleId: Code[20])
    begin
        Lower.SetExactPermissionSet('BIFROST Full ori');
        Lower.AddPermissionSet('BIFROST API ori');
        // The overview page reads notification preferences; this set grants that read and no access to playbook runs.
        Lower.AddPermissionSet('Orch NoTools ori');
        if RoleId <> '' then
            Lower.AddPermissionSet(RoleId);
    end;

    local procedure OpenOverview574()
    var
        Overview: TestPage "Bifrost ori";
    begin
        Overview.OpenView();
        Overview.Close();
    end;

    local procedure InsertCueRun(Status: Enum "Playbook Inst. Status ori"; StartedAt: DateTime)
    var
        Instance: Record "Playbook Instance ori";
    begin
        Instance.Init();
        Instance.ID := CreateGuid();
        Instance."Playbook Code" := CueCodeTok;
        Instance.Status := Status;
        Instance."Started At" := StartedAt;
        Instance."Initiated By" := CreateGuid();
        Instance.Insert(false);
    end;

    local procedure DeleteCueRuns()
    var
        Instance: Record "Playbook Instance ori";
    begin
        Instance.SetRange("Playbook Code", CueCodeTok);
        Instance.DeleteAll(false);
        Commit();
    end;

    local procedure CueRowsRead(): BigInteger
    var
        RunCues: Codeunit "Playbook Run Cues ori";
        StartRows: BigInteger;
        Recent: Integer;
        Failed: Integer;
        Running: Integer;
        Waiting: Integer;
    begin
        SelectLatestVersion();
        StartRows := SessionInformation.SqlRowsRead();
        RunCues.CountRuns(RunCues.WindowStartAt(CurrentDateTime()), Recent, Failed, Running, Waiting);
        exit(SessionInformation.SqlRowsRead() - StartRows);
    end;

    /// <summary>Issue 600 AC2, AC3: each waiting run shows its own title, text, expiry and files, also when it has no files.</summary>
    [Test]
    procedure AC600_WaitingRunsShowTheirOwnDetailsAndFiles()
    var
        Runs: TestPage "Playbook Instances ori";
        SavedLanguage: Integer;
        LanguageId: Integer;
        FirstId: Guid;
        SecondId: Guid;
    begin
        SavedLanguage := GlobalLanguage();
        BuildTwoWaiting600(FirstId, SecondId);
        foreach LanguageId in Languages548() do begin
            GlobalLanguage(LanguageId);
            Runs.OpenView();
            AssertShown600(Runs, FirstId, 'Confirm prepared data', 'Review files before continuing', 2);
            AssertShown600(Runs, SecondId, 'Second run title', 'Second run text', 0);
            AssertShown600(Runs, FirstId, 'Confirm prepared data', 'Review files before continuing', 2);
            Assert.AreEqual(ByLanguage600(LanguageId, 'Title', 'Titill'), Runs.ConfirmationDetails.ConfirmationTitle.Caption(), 'Title caption');
            Assert.AreEqual(ByLanguage600(LanguageId, 'Text', 'Texti'), Runs.ConfirmationDetails.ConfirmationText.Caption(), 'Text caption');
            Assert.AreEqual(ByLanguage600(LanguageId, 'Expires At', 'Rennur út'), Runs.ConfirmationDetails.ConfirmationExpiry.Caption(), 'Expiry caption');
            Runs.Close();
            GlobalLanguage(SavedLanguage);
        end;
        Lib.Cleanup(CodeTok);
    end;

    /// <summary>Issue 600 AC2: moving from a waiting run to a run in any other status hides both parts.</summary>
    [Test]
    procedure AC600_EveryOtherStatusHidesBothParts()
    var
        Other: Record "Playbook Instance ori";
        Runs: TestPage "Playbook Instances ori";
        StatusNo: Integer;
        SavedLanguage: Integer;
        LanguageId: Integer;
        Id: Guid;
    begin
        SavedLanguage := GlobalLanguage();
        Build('', '', false, Id);
        Other.Init();
        Other.ID := CreateGuid();
        Other."Playbook Code" := CodeTok;
        Other."Started At" := CurrentDateTime();
        Other."Initiated By" := UserSecurityId();
        Other.Insert(false);
        foreach LanguageId in Languages548() do
            foreach StatusNo in Enum::"Playbook Inst. Status ori".Ordinals() do
                if StatusNo <> Enum::"Playbook Inst. Status ori"::"Waiting for Confirmation".AsInteger() then begin
                    Other.Status := Enum::"Playbook Inst. Status ori".FromInteger(StatusNo);
                    Other.Modify(false);
                    Commit();
                    GlobalLanguage(LanguageId);
                    Runs.OpenView();
                    AssertShown600(Runs, Id, 'Confirm prepared data', 'Review files before continuing', 0);
                    Runs.GoToKey(Other.ID);
                    AssertHidden600(Runs, Format(Other.Status));
                    Assert.IsFalse(Runs.ConfirmRun.Enabled(), 'Confirm is disabled: ' + Format(Other.Status));
                    Assert.IsFalse(Runs.RejectRun.Enabled(), 'Reject is disabled: ' + Format(Other.Status));
                    Runs.Close();
                    GlobalLanguage(SavedLanguage);
                end;
        Lib.Cleanup(CodeTok);
    end;

    /// <summary>Issue 600 AC2: a list that is empty from the start shows neither part, and a list that gets its runs back shows the selected one.</summary>
    [Test]
    procedure AC600_ListEmptyFromTheStartHidesBothParts()
    var
        NoRuns: Record "Playbook Instance ori";
        Runs: TestPage "Playbook Instances ori";
        SavedLanguage: Integer;
        LanguageId: Integer;
        Id: Guid;
    begin
        SavedLanguage := GlobalLanguage();
        Build('', '', false, Id);
        NoRuns.SetRange("Playbook Code", 'X600-NONE');
        foreach LanguageId in Languages548() do begin
            GlobalLanguage(LanguageId);
            Runs.Trap();
            Page.Run(Page::"Playbook Instances ori", NoRuns);
            AssertHidden600(Runs, 'empty from the start');
            Runs.Close();
            Runs.OpenView();
            AssertShown600(Runs, Id, 'Confirm prepared data', 'Review files before continuing', 0);
            Runs.Filter.SetFilter("Playbook Code", 'X600-NONE');
            Assert.IsFalse(Runs.First(), 'The filter empties the list.');
            Runs.Filter.SetFilter("Playbook Code", CodeTok);
            AssertShown600(Runs, Id, 'Confirm prepared data', 'Review files before continuing', 0);
            Runs.Close();
            GlobalLanguage(SavedLanguage);
        end;
        Lib.Cleanup(CodeTok);
    end;

    /// <summary>Issue 600 AC2: a filter that empties the list leaves nothing of the selected run in the parts, and the run card still lists its own files.</summary>
    [Test]
    procedure AC600_FilterThatEmptiesTheListClearsBothParts()
    var
        Runs: TestPage "Playbook Instances ori";
        SavedLanguage: Integer;
        LanguageId: Integer;
        FirstId: Guid;
        SecondId: Guid;
    begin
        SavedLanguage := GlobalLanguage();
        BuildTwoWaiting600(FirstId, SecondId);
        foreach LanguageId in Languages548() do begin
            GlobalLanguage(LanguageId);
            // [GIVEN] A waiting run with two files is selected.
            Runs.OpenView();
            AssertShown600(Runs, FirstId, 'Confirm prepared data', 'Review files before continuing', 2);
            // [WHEN] A filter empties the list.
            Runs.Filter.SetFilter("Playbook Code", 'X600-NONE');
            Assert.IsFalse(Runs.First(), 'The filter empties the list.');
            // [THEN] No title, text, expiry or file of the run is left.
            Assert.IsFalse(Runs.ConfirmationDetails.ConfirmationTitle.Visible(), 'The title is hidden.');
            Assert.IsFalse(Runs.ConfirmationDetails.ConfirmationText.Visible(), 'The text is hidden.');
            Assert.IsFalse(Runs.ConfirmationDetails.ConfirmationExpiry.Visible(), 'The expiry is hidden.');
            Assert.IsFalse(Runs.ConfirmationFiles.First(), 'No file is listed.');
            // [WHEN] The filter is removed [THEN] the run is shown again.
            Runs.Filter.SetFilter("Playbook Code", CodeTok);
            AssertShown600(Runs, FirstId, 'Confirm prepared data', 'Review files before continuing', 2);
            Runs.Close();
            // [THEN] The run card, which has no link, lists the files of its own run.
            Assert.AreEqual(2, CardFiles600(FirstId), 'Files on the run card.');
            Assert.AreEqual(0, CardFiles600(SecondId), 'A run without files on the run card.');
            GlobalLanguage(SavedLanguage);
        end;
        Lib.Cleanup(CodeTok);
    end;

    /// <summary>Issue 600 AC4: the list refuses an answer for a step that was prepared after the line was selected, and answers the version it shows.</summary>
    [Test]
    procedure AC600_ListAnswersOnlyTheVersionItShows()
    var
        Wait: Record "Playbook Wait ori";
        Instance: Record "Playbook Instance ori";
        Confirmation: Codeunit "Playbook Confirmation ori";
        Runs: TestPage "Playbook Instances ori";
        Decision: Text;
        Refusal: Text;
        SavedLanguage: Integer;
        LanguageId: Integer;
        Id: Guid;
    begin
        SavedLanguage := GlobalLanguage();
        foreach LanguageId in Languages548() do begin
            foreach Decision in 'confirm,reject'.Split(',') do begin
                // [GIVEN] The list shows step 10, and the run is answered elsewhere and now waits in step 20.
                Build('', '', true, Id);
                GlobalLanguage(LanguageId);
                Runs.OpenView();
                Runs.GoToKey(Id);
                Sleep(20);
                Assert.IsTrue(Confirmation.Answer(Id, 'confirm', '', false, false, Refusal), Refusal);
                Commit();
                // [THEN] The answer from the list is refused and step 20 still waits.
                if Decision = 'confirm' then
                    asserterror Runs.ConfirmRun.Invoke()
                else
                    asserterror Runs.RejectRun.Invoke();
                Assert.AreNotEqual('', GetLastErrorText(), 'The refusal says why.');
                Wait.Get(Id);
                Assert.AreEqual(Wait.Phase::Confirmation, Wait.Phase, 'Step 20 still waits: ' + Decision);
                Assert.AreEqual(20, Wait."Step No.", 'Step 20 was not answered: ' + Decision);
                Runs.Close();
                GlobalLanguage(SavedLanguage);
            end;
            // [WHEN] The list shows step 20 [THEN] its answer is accepted, and the parts of the answered run are hidden.
            GlobalLanguage(LanguageId);
            Runs.OpenView();
            Runs.GoToKey(Id);
            Runs.RejectRun.Invoke();
            Runs.GoToKey(Id);
            AssertHidden600(Runs, 'rejected from the list');
            Runs.Close();
            GlobalLanguage(SavedLanguage);
            Instance.Get(Id);
            Assert.AreEqual(Instance.Status::Rejected, Instance.Status, 'The shown version was rejected.');
            Assert.AreEqual('Run log', Instance."Answer Source", 'The answer came from the page.');
        end;
        Lib.Cleanup(CodeTok);
    end;

    /// <summary>Issue 600 AC5: another user's run shows title, text, expiry and files as before with the view, reject and confirm rights, never the workspace.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure AC600_RestrictedUsersSeeNoMoreThanBefore()
    var
        Lower: Codeunit "Library - Lower Permissions";
        Runs: TestPage "Playbook Instances ori";
        Card: TestPage "Playbook Instance Card ori";
        RightSet: Text;
        SavedLanguage: Integer;
        LanguageId: Integer;
        Id: Guid;
    begin
        SavedLanguage := GlobalLanguage();
        Lower.SetOutsideO365Scope();
        Build('{"note":"X600-workspace","file":"' + Format(Stage('[1,2]'), 0, 4) + '"}', '_initial.file', false, Id);
        MakeForeign(Id);
        foreach LanguageId in Languages548() do
            foreach RightSet in 'BIFROST PlaybVw ori,BIFROST PlaybRej ori,BIFROST PlaybCnf ori'.Split(',') do begin
                Lower.SetExactPermissionSet('BIFROST Full ori');
                Lower.AddPermissionSet('BIFROST API ori');
                Lower.AddPermissionSet(CopyStr(RightSet, 1, 20));
                GlobalLanguage(LanguageId);
                Runs.OpenView();
                AssertShown600(Runs, Id, 'Confirm prepared data', 'Review files before continuing', 1);
                Runs.Close();
                // The run card still shows the workspace to those who may confirm, and to nobody else.
                Card.OpenView();
                Card.GoToKey(Id);
                Assert.AreEqual(RightSet = 'BIFROST PlaybCnf ori', Card.ConfirmationWorkspace.Value().Contains('X600-workspace'), 'Workspace on the run card: ' + RightSet);
                Card.Close();
                GlobalLanguage(SavedLanguage);
            end;
        Lower.SetOutsideO365Scope();
        Lib.Cleanup(CodeTok);
    end;

    local procedure BuildTwoWaiting600(var FirstId: Guid; var SecondId: Guid)
    var
        Step: Record "Playbook Step ori";
        Wait: Record "Playbook Wait ori";
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Playbook Msg Handler ori";
        Request: JsonObject;
    begin
        Build('{"one":"' + Format(Stage('[1,2]'), 0, 4) + '","two":"' + Format(Stage('[3]'), 0, 4) + '"}', '_initial.one,_initial.two', false, FirstId);
        Step.Get(CodeTok, 10);
        Step."Confirmation Title" := 'Second run title';
        Step."Confirmation Text" := 'Second run text';
        Step."Confirmation Files" := '';
        Step.Modify();
        Commit();
        TempArgument.Init();
        TempArgument.Insert();
        Request.Add('playbookCode', CodeTok);
        Request.Add('ignoreWarnings', true);
        TempArgument.SetRequestJson(Request);
        Handler.ExecuteRun(TempArgument);
        Evaluate(SecondId, TempArgument.GetResponseJson().GetText('instanceId'));
        Wait.Get(SecondId);
        Wait."Confirmation Expires At" := CreateDateTime(Today() + 3, 120000T);
        Wait.Modify();
        Commit();
    end;

    local procedure AssertShown600(var Runs: TestPage "Playbook Instances ori"; Id: Guid; Title: Text; Body: Text; FileCount: Integer)
    var
        Wait: Record "Playbook Wait ori";
        Files: Integer;
    begin
        Runs.GoToKey(Id);
        Wait.Get(Id);
        Assert.IsTrue(Runs.ConfirmationDetails.Visible(), 'The confirmation part is shown: ' + Title);
        Assert.IsTrue(Runs.ConfirmationFiles.Visible(), 'The files part is shown: ' + Title);
        Assert.IsTrue(Runs.ConfirmationDetails.ConfirmationTitle.Visible(), 'The title is shown: ' + Title);
        Assert.AreEqual(Title, Runs.ConfirmationDetails.ConfirmationTitle.Value(), 'Title of the selected run');
        Assert.AreEqual(Body, Runs.ConfirmationDetails.ConfirmationText.Value(), 'Text of the selected run');
        Assert.AreEqual(Format(Wait."Confirmation Expires At"), Format(Runs.ConfirmationDetails.ConfirmationExpiry.AsDateTime()), 'Expiry of the selected run');
        if Runs.ConfirmationFiles.First() then
            repeat
                Files += 1;
                Assert.AreEqual('X469.json', Runs.ConfirmationFiles."File Name".Value(), 'File name of the selected run');
            until not Runs.ConfirmationFiles.Next();
        Assert.AreEqual(FileCount, Files, 'Number of files: ' + Title);
    end;

    local procedure CardFiles600(Id: Guid) Files: Integer
    var
        Card: TestPage "Playbook Instance Card ori";
    begin
        Card.OpenView();
        Card.GoToKey(Id);
        if Card.ConfirmationFiles.First() then
            repeat
                Files += 1;
                Assert.AreEqual('X469.json', Card.ConfirmationFiles."File Name".Value(), 'File name on the run card');
            until not Card.ConfirmationFiles.Next();
        Card.Close();
    end;

    local procedure AssertHidden600(var Runs: TestPage "Playbook Instances ori"; Situation: Text)
    begin
        Assert.IsFalse(Runs.ConfirmationDetails.Visible(), 'The confirmation part is hidden: ' + Situation);
        Assert.IsFalse(Runs.ConfirmationFiles.Visible(), 'The files part is hidden: ' + Situation);
    end;

    local procedure ByLanguage600(LanguageId: Integer; EnglishText: Text; IcelandicText: Text): Text
    begin
        if LanguageId = 1039 then
            exit(IcelandicText);
        exit(EnglishText);
    end;

    // ---- #628: prepared-line help and permission terminology ----

    var
        C628CodeTok: Label 'X628', Locked = true;
        C628LinesTok: Label '[{"lineNo":10000,"accountNo":"8110","dimensionCode":"SALES","description":"Paper","amount":120},{"lineNo":20000,"accountNo":"8120","dimensionCode":"SALES","description":"Ink","amount":80},{"lineNo":30000,"accountNo":"8130","dimensionCode":"PROD","description":"Folders","amount":50}]', Locked = true;

    /// <summary>AC1: a protected amount is absent from Prepared Lines and retained in Workspace.</summary>
    [Test]
    [HandlerFunctions('PreparedLinesDialog')]
    procedure C628_AC1_AmountExcluded()
    begin
        // Story #628, AC1 | Time: no date dependency | Risk: None
        ReviewC628Columns(false);
    end;

    /// <summary>AC1: an explicitly editable amount is a visible column.</summary>
    [Test]
    [HandlerFunctions('PreparedLinesDialog')]
    procedure C628_AC1_AmountIncluded()
    begin
        // Story #628, AC1 | Time: no date dependency | Risk: None
        ReviewC628Columns(true);
    end;

    /// <summary>AC2: both locales return the same accurate English confirmation help through the public type.</summary>
    [Test]
    procedure C628_AC2_OverviewInBothLanguages()
    var
        Request: JsonObject;
        Response: JsonObject;
        Overview: Text;
        EnglishOverview: Text;
        LanguageId: Integer;
    begin
        // Story #628, AC2 | Time: no date dependency | Risk: None
        foreach LanguageId in GetLanguages() do begin
            Response := CallInLanguage("Message Type ori"::"Help.Orchestrator.Get", Request, LanguageId);
            Assert.AreEqual('Success', Response.GetText('status'), 'The overview is available.');
            Overview := Response.GetObject('result').GetText('markdown');
            Assert.IsTrue(Overview.Contains('shows the shown properties (locked), the editable properties and the line key'), 'The displayed columns are named.');
            Assert.IsTrue(Overview.Contains('Other properties of the line are kept unchanged and can be read in **Workspace** on the run.'), 'The retained values are explained.');
            Assert.IsTrue(Overview.Contains('Name the properties that tell the reader what the line is about in Shown Properties.'), 'The author is advised to explain each line.');
            Assert.IsTrue(Overview.Contains('Never make a property editable only to show it.'), 'Visibility alone does not justify editing.');
            Assert.IsFalse(Overview.Contains('The amount is shown but cannot change'), 'The false amount promise is gone.');
            Assert.IsFalse(Overview.Contains('opens the same lines'), 'The page is not described as showing every property.');
            Overview := CopyStr(Overview, StrPos(Overview, '## Wait for Confirmation'));
            if LanguageId = 1033 then
                EnglishOverview := Overview
            else
                Assert.AreEqual(EnglishOverview, Overview, 'Help remains English in both locales.');
        end;
    end;

    /// <summary>AC3: restricted page callers get the exact localized refusals, and the foreign run stays unchanged.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure C628_AC3_ConfirmationRefusals()
    var
        Confirmation: Codeunit "Playbook Confirmation ori";
        Lower: Codeunit "Library - Lower Permissions";
        Changes: JsonToken;
        Version: JsonToken;
        Refusal: Text;
        Before: Text;
        Id: Guid;
        LanguageId: Integer;
        PreviousLanguage: Integer;
        NewVersion: Integer;
        ChangedLines: Integer;
    begin
        // Story #628, AC3 | Time: no date dependency | Risk: None
        PreviousLanguage := GlobalLanguage();
        foreach LanguageId in GetLanguages() do begin
            GlobalLanguage(LanguageId);
            Lower.SetOutsideO365Scope();
            Id := BuildC628('accountNo,dimensionCode,description');
            MakeForeign(Id);
            Before := Snapshot(Id);
            SetRunRole(Lower, 'BIFROST PlaybVw ori');
            Assert.IsFalse(Confirmation.Answer(Id, 'confirm', '', false, true, Refusal), 'A viewer cannot answer another user''s run on the page.');
            Assert.AreEqual(Pick(LanguageId,
                'You may not answer a run that another user started. The permission set Bifrost Confirm Prepared Runs is needed to confirm it.',
                'Þú mátt ekki svara keyrslu sem annar notandi ræsti. Heimildasamstæðuna Bifröst staðfesta tilbúnar keyrslur þarf til að staðfesta hana.'), Refusal, 'The answer refusal uses the supported term and grammar.');
            Version.ReadFrom('1');
            Changes.ReadFrom('[{"lineNo":10000,"accountNo":"9001"}]');
            Confirmation.SetVersion(Version);
            Assert.IsFalse(Confirmation.UpdateLines(Id, Changes, true, NewVersion, ChangedLines, Refusal), 'A viewer cannot change another user''s lines on the page.');
            Assert.AreEqual(Pick(LanguageId,
                'You may not change the lines of a run that another user started. The permission set Bifrost Confirm Prepared Runs is needed.',
                'Þú mátt ekki breyta línum keyrslu sem annar notandi ræsti. Heimildasamstæðuna Bifröst staðfesta tilbúnar keyrslur þarf til þess.'), Refusal, 'The update refusal uses the supported term and grammar.');
            Lower.SetOutsideO365Scope();
            Assert.AreEqual(Before, Snapshot(Id), 'Both refusals leave the run, list and log unchanged.');
            CleanC628();
        end;
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure ReviewC628Columns(IncludeAmount: Boolean)
    var
        Confirmation: Codeunit "Playbook Confirmation ori";
        Id: Guid;
        LanguageId: Integer;
        PreviousLanguage: Integer;
        PropertyNames: Text[2048];
        Title: Text;
        Body: Text;
        WorkspaceText: Text;
        Before: Text;
        Expiry: DateTime;
        PreparedAt: DateTime;
    begin
        PreviousLanguage := GlobalLanguage();
        foreach LanguageId in GetLanguages() do begin
            GlobalLanguage(LanguageId);
            PropertyNames := 'accountNo,dimensionCode,description';
            LinesMode := '628hidden';
            if IncludeAmount then begin
                PropertyNames += ',amount';
                LinesMode := '628shown';
            end;
            Id := BuildC628(PropertyNames);
            Before := Snapshot(Id);
            Confirmation.GetPageDetails(Id, Title, Body, Expiry, WorkspaceText, PreparedAt);
            Assert.IsTrue(WorkspaceText.Contains('"amount":120'), 'Workspace retains the first amount.');
            Assert.IsTrue(WorkspaceText.Contains('"amount":80'), 'Workspace retains the second amount.');
            Assert.IsTrue(WorkspaceText.Contains('"amount":50'), 'Workspace retains the third amount.');
            LinesOpened := 0;
            Confirmation.OpenLines(Id, PreparedAt);
            Assert.AreEqual(1, LinesOpened, 'The real Prepared Lines page opened.');
            Assert.AreEqual(Before, Snapshot(Id), 'Review without edits preserves all properties.');
            CleanC628();
        end;
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure BuildC628(PropertyNames: Text[2048]): Guid
    var
        Request: JsonObject;
    begin
        CleanC628();
        Lib.CreatePlaybook(C628CodeTok);
        AddEditStep(C628CodeTok, 10, '@_initial.lines', 'lineNo', PropertyNames);
        Commit();
        Request.ReadFrom('{"lines":' + C628LinesTok + '}');
        exit(StartPlaybook(C628CodeTok, Request));
    end;

    local procedure CleanC628()
    begin
        DeleteRuns(C628CodeTok);
        Lib.Cleanup(C628CodeTok);
        Commit();
    end;

    local procedure InspectC628Columns(var LinesPage: TestPage "Playbook Prepared Lines ori")
    var
        LineNo: Integer;
        ExpectedAmount: Integer;
        ExpectedDescription: Text;
    begin
        Assert.AreEqual('lineNo', LinesPage.LineKey.Caption(), 'The line key identifies the line.');
        Assert.AreEqual('accountNo', LinesPage.Column1.Caption(), 'The account is shown.');
        Assert.AreEqual('dimensionCode', LinesPage.Column2.Caption(), 'The dimension is shown.');
        Assert.AreEqual('description', LinesPage.Column3.Caption(), 'The description explains the line.');
        Assert.IsFalse(LinesPage.LineKey.Editable(), 'The line key stays protected.');
        Assert.AreEqual(LinesMode = '628shown', LinesPage.Column4.Visible(), 'Amount is shown only when named in Editable Properties.');
        Assert.IsFalse(LinesPage.Column5.Visible(), 'No other property column is shown.');
        LinesPage.First();
        for LineNo := 1 to 3 do begin
            case LineNo of
                1:
                    begin
                        ExpectedDescription := 'Paper';
                        ExpectedAmount := 120;
                    end;
                2:
                    begin
                        ExpectedDescription := 'Ink';
                        ExpectedAmount := 80;
                    end;
                3:
                    begin
                        ExpectedDescription := 'Folders';
                        ExpectedAmount := 50;
                    end;
            end;
            Assert.AreEqual(Format(LineNo * 10000, 0, 9), LinesPage.LineKey.Value(), 'All three line keys are shown.');
            Assert.AreEqual(ExpectedDescription, LinesPage.Column3.Value(), 'Each description identifies its line.');
            if LinesMode = '628shown' then begin
                Assert.AreEqual('amount', LinesPage.Column4.Caption(), 'Amount is the fourth editable property.');
                Assert.IsTrue(LinesPage.Column4.Editable(), 'An included amount is editable.');
                LinesPage.Column4.AssertEquals(ExpectedAmount);
            end;
            if LineNo < 3 then
                Assert.IsTrue(LinesPage.Next(), 'The next fixture line is present.');
        end;
        Assert.IsFalse(LinesPage.Next(), 'There are exactly three lines.');
    end;

    // ---- #560: editable lines ----

    var
        Confirmation644: Codeunit "Playbook Confirmation ori";
        LCodeTok: Label 'XL560', Locked = true;
        ThreeLinesTok: Label '[{"lineNo":10000,"accountNo":"8110","dimensionCode":null,"description":"Paper","quantity":2.5,"blocked":false,"amount":120},{"lineNo":20000,"accountNo":"8120","dimensionCode":"SALES","description":"Ink","quantity":1,"blocked":true,"amount":80,"note":{"a":1}},{"lineNo":"X3","accountNo":"8130","dimensionCode":"PROD","description":"[redacted]","quantity":3,"blocked":false,"amount":50,"apiKey":"hush"}]', Locked = true;
        PropertiesLbl: Label 'accountNo, dimensionCode ,description,quantity,blocked,extra', Locked = true;
        LogFailedLbl: Label 'XL560 log row refused', Locked = true;
        LinesMode: Text;
        LinesOpened: Integer;
        StaleRunId: Guid;

    /// <summary>AC1: three lines, two changed over UpdateRun and confirmed at the new version. Later steps get the changed values, the original stays.</summary>
    [Test]
    procedure L560_AC1_FullRunOverMessageTypes()
    var
        Instance: Record "Playbook Instance ori";
        Log: Record "Playbook Step Log ori";
        Editable: JsonObject;
        Response: JsonObject;
        Change: JsonToken;
        LanguageId: Integer;
        PreviousLanguage: Integer;
        Expiry: DateTime;
        Id: Guid;
    begin
        PreviousLanguage := GlobalLanguage();
        foreach LanguageId in GetLanguages() do begin
            GlobalLanguage(LanguageId);
            BuildLines(ThreeLinesTok, Id);
            Expiry := ExpiryOf(Id);
            Editable := GetRun(Id).GetObject('editable');
            Assert.AreEqual(1, Editable.GetInteger('version'), 'The first version.');
            Assert.AreEqual('lineNo', Editable.GetText('lineKey'), 'The line key.');
            Assert.AreEqual(6, Editable.GetArray('properties').Count(), 'The properties that may change.');
            Assert.AreEqual(3, Editable.GetArray('lines').Count(), 'All lines are returned.');
            Assert.AreEqual(0, Editable.GetArray('changes').Count(), 'Nothing has changed.');

            Response := Update(Id, 1, '[{"lineNo":10000,"accountNo":"9001"},{"lineNo":"20000","accountNo":"9002","description":"Toner"}]');
            AssertUpdated(Response, 2, 2);
            Assert.AreEqual('Waiting for Confirmation', Response.GetText('playbookStatus'), 'The run keeps waiting.');
            AssertStillWaiting(Id);
            Assert.AreEqual(Expiry, ExpiryOf(Id), 'Rule 10: the expiry does not move.');

            Editable := GetRun(Id).GetObject('editable');
            Assert.AreEqual(2, Editable.GetInteger('version'), 'The new version.');
            Assert.AreEqual(3, Editable.GetArray('changes').Count(), 'One entry per changed property.');
            Editable.GetArray('changes').Get(0, Change);
            Assert.AreEqual(10000, Change.AsObject().GetInteger('line'), 'The line.');
            Assert.AreEqual('accountNo', Change.AsObject().GetText('property'), 'The property.');
            Assert.AreEqual('8110', Change.AsObject().GetText('original'), 'The original value.');
            Assert.AreEqual('9001', Change.AsObject().GetText('current'), 'The current value.');
            Assert.AreEqual(UserId(), Change.AsObject().GetText('changedBy'), 'Who changed it.');
            Assert.IsTrue(Change.AsObject().Contains('changedAt'), 'When it was changed.');
            Assert.IsFalse(Change.AsObject().Contains('changeCount'), 'It was changed once.');

            Response := ResumeLines(Id, 'confirm', '2');
            Assert.AreEqual('Success', Response.GetText('status'), AsText(Response));
            Instance.Get(Id);
            Assert.AreEqual(Instance.Status::Completed, Instance.Status, Instance."Error Text");
            AssertLinesReachSteps(Id, '9001', '9002');
            Log.Get(Id, 10, 0);
            Assert.AreEqual('8110', FirstLine(Log.GetRequestSent(), 'lines').GetText('accountNo'), 'Request Sent keeps the original list.');
            Assert.AreEqual(3, ReadArray(Log.GetResponseReceived(), 'changes').Count(), 'Response Received has every change.');
            Assert.AreEqual(Log.Status::Completed, Log.Status, 'The row is completed by the confirmation.');
            Assert.IsTrue(Log."Confirmation Note".Contains(UserId()), 'The row names who confirmed.');
        end;
        GlobalLanguage(PreviousLanguage);
        CleanLines();
    end;

    /// <summary>Rule 1: later steps read @step.data also when nobody changed the list, and an empty list waits too.</summary>
    [Test]
    procedure L560_Rule1_UnchangedAndEmptyList()
    var
        Instance: Record "Playbook Instance ori";
        Id: Guid;
    begin
        BuildLines(ThreeLinesTok, Id);
        Assert.AreEqual('Success', ResumeLines(Id, 'confirm', '1').GetText('status'), 'Confirmed without a change.');
        AssertLinesReachSteps(Id, '8110', '8120');

        BuildLines('[]', Id);
        Assert.AreEqual(0, GetRun(Id).GetObject('editable').GetInteger('total'), 'An empty list waits with no lines.');
        Assert.AreEqual('Error', Update(Id, 1, '[{"lineNo":1,"accountNo":"1"}]').GetText('status'), 'There is no line to change.');
        Assert.AreEqual('Success', ResumeLines(Id, 'reject', '').GetText('status'), 'Rejected.');
        Instance.Get(Id);
        Assert.AreEqual(Instance.Status::Rejected, Instance.Status, 'Reject needs no version.');
        CleanLines();
    end;

    /// <summary>AC2: the same from the card and from the list. Confirm opens the lines first, and OK saves them as one update.</summary>
    [Test]
    [HandlerFunctions('PreparedLinesDialog')]
    procedure L560_AC2_ConfirmFromThePage()
    var
        LanguageId: Integer;
        PreviousLanguage: Integer;
        UseList: Boolean;
    begin
        PreviousLanguage := GlobalLanguage();
        foreach LanguageId in GetLanguages() do begin
            GlobalLanguage(LanguageId);
            ConfirmLinesOnPage(UseList);
            UseList := true;
        end;
        GlobalLanguage(PreviousLanguage);
        CleanLines();
    end;

    /// <summary>AC2: Prepared Lines saves without confirming, shows marks and originals, and Cancel saves nothing.</summary>
    [Test]
    [HandlerFunctions('PreparedLinesDialog')]
    procedure L560_AC2_PreparedLinesActionAndCancel()
    var
        Card: TestPage "Playbook Instance Card ori";
        Before: Text;
        Id: Guid;
    begin
        BuildLines(ThreeLinesTok, Id);
        Before := Snapshot(Id);
        Card.OpenView();
        Card.GoToKey(Id);
        Assert.IsTrue(Card.PreparedLines.Enabled(), 'The action is available while the run waits.');
        LinesMode := 'cancel';
        Card.PreparedLines.Invoke();
        Assert.AreEqual(Before, Snapshot(Id), 'Cancel on the action saves nothing.');
        Card.ConfirmRun.Invoke();
        Assert.AreEqual(Before, Snapshot(Id), 'Cancel on Confirm saves nothing and does not confirm.');
        LinesMode := 'edit';
        Card.PreparedLines.Invoke();
        AssertStillWaiting(Id);
        Assert.AreEqual(2, GetRun(Id).GetObject('editable').GetInteger('version'), 'One update for all edits.');
        LinesMode := 'review';
        Card.PreparedLines.Invoke();
        Assert.AreEqual(2, GetRun(Id).GetObject('editable').GetInteger('version'), 'OK without an edit is no update.');
        LinesMode := 'back';
        Card.PreparedLines.Invoke();
        Assert.AreEqual(3, GetRun(Id).GetObject('editable').GetInteger('version'), 'Setting values back is an update.');
        Assert.AreEqual(1, GetRun(Id).GetObject('editable').GetArray('changes').Count(), 'Only the value that still differs is a change.');
        LinesMode := 'wrong';
        Card.PreparedLines.Invoke();
        Assert.AreEqual(3, GetRun(Id).GetObject('editable').GetInteger('version'), 'A refused value is not saved.');
        Card.Close();
        Assert.AreEqual(6, LinesOpened, 'The page opened each time.');
        Assert.AreEqual('Success', ResumeLines(Id, 'reject', '').GetText('status'), 'Rejected.');
        Card.OpenView();
        Card.GoToKey(Id);
        Assert.IsFalse(Card.PreparedLines.Enabled(), 'The action is off when the run has ended.');
        Card.Close();
        CleanLines();
    end;

    /// <summary>
    /// AC2, rule 7: when somebody else changed the lines while the page was open, OK without an edit is refused and nothing is
    /// confirmed. With an edit the page opens again (#644), and the run is confirmed with both changes.
    /// </summary>
    [Test]
    [HandlerFunctions('PreparedLinesDialog')]
    procedure L560_AC2_StalePageIsRefused()
    var
        Log: Record "Playbook Step Log ori";
        Confirmation: Codeunit "Playbook Confirmation ori";
        Line: JsonToken;
        Id: Guid;
    begin
        BuildLines(ThreeLinesTok, Id);
        StaleRunId := Id;
        LinesMode := 'stale';
        asserterror Confirmation.AnswerFromPage(Id, 'confirm', 0DT);
        AssertHasText(GetLastErrorText(), 'not version 1', 'ekki útgáfu 1');
        AssertStillWaiting(Id);
        Assert.AreEqual(2, GetRun(Id).GetObject('editable').GetInteger('version'), 'Only the other update was saved.');
        LinesMode := 'staleedit';
        LinesOpened := 0;
        Confirmation.AnswerFromPage(Id, 'confirm', 0DT);
        Assert.AreEqual(2, LinesOpened, 'The page opened again once.');
        RunWaitJob(Id);
        AssertLinesReachSteps(Id, '9001', '8120');
        Log.Get(Id, 20, 0);
        ReadArray(Log.GetRequestSent(), 'lines').Get(2, Line);
        Assert.AreEqual('7778', Line.AsObject().GetText('accountNo'), 'The change of the other user is kept.');
        CleanLines();
    end;

    /// <summary>#644 AC5: a playbook that changed while the run waits gives the reason instead of an action that does nothing.</summary>
    [Test]
    [HandlerFunctions('PreparedLinesDialog')]
    procedure L644_AC5_ChangedPlaybookSaysWhy()
    var
        Step: Record "Playbook Step ori";
        Card: TestPage "Playbook Instance Card ori";
        Runs: TestPage "Playbook Instances ori";
        Expected: Text;
        Before: Text;
        LanguageId: Integer;
        PreviousLanguage: Integer;
        Id: Guid;
    begin
        PreviousLanguage := GlobalLanguage();
        foreach LanguageId in GetLanguages() do begin
            GlobalLanguage(LanguageId);
            BuildLines(ThreeLinesTok, Id);
            LinesMode := 'untouched';
            Confirmation644.OpenLines(Id, 0DT);
            Assert.AreEqual(1, LinesOpened, 'The page opens before the playbook changes.');
            Before := Snapshot(Id);
            Step.Get(LCodeTok, 20);
            Step.Description := 'Changed';
            Step.Modify();
            Commit();
            Expected := Pick(LanguageId,
                'The playbook changed while waiting, so the run cannot be confirmed and its lines cannot be changed. Reject the run or let it expire.',
                'Keðjan breyttist meðan beðið var. Því er hvorki hægt að staðfesta keyrsluna né breyta línum hennar. Hafnaðu keyrslunni eða láttu hana renna út.');

            Card.OpenView();
            Card.GoToKey(Id);
            asserterror Card.PreparedLines.Invoke();
            Assert.AreEqual(Expected, GetLastErrorText(), 'The run card says why.');
            Card.Close();
            Runs.OpenView();
            Runs.GoToKey(Id);
            asserterror Runs.PreparedLines.Invoke();
            Assert.AreEqual(Expected, GetLastErrorText(), 'The list says why.');
            Runs.Close();
            Assert.AreEqual(1, LinesOpened, 'The page did not open again.');
            AssertStillWaiting(Id);
            Assert.AreEqual(Before, Snapshot(Id), 'Nothing changed.');
        end;
        GlobalLanguage(PreviousLanguage);
        CleanLines();
    end;

    /// <summary>#644 AC6: the page opens again with the newest lines and the edits on top, in both languages and as often as needed.</summary>
    [Test]
    [HandlerFunctions('PreparedLinesDialog')]
    procedure L644_AC6_EditsAreKeptAfterAConflict()
    var
        LanguageId: Integer;
        PreviousLanguage: Integer;
        Id: Guid;
    begin
        PreviousLanguage := GlobalLanguage();
        foreach LanguageId in GetLanguages() do begin
            GlobalLanguage(LanguageId);
            BuildLines(ThreeLinesTok, Id);
            StaleRunId := Id;
            LinesMode := 'conflict1';
            Confirmation644.OpenLines(Id, 0DT);
            Assert.AreEqual(3, LinesOpened, 'The page opened again after each conflict.');
            AssertStillWaiting(Id);
            Assert.AreEqual(4, VersionOf(Id), 'Two updates of the other user and one from the page.');
            AssertLine(Id, 0, 'accountNo', '9001');
            AssertLine(Id, 0, 'description', 'Mine');
            AssertLine(Id, 0, 'dimensionCode', 'THEIRS');
            AssertLine(Id, 0, 'extra', '6110');
            AssertLine(Id, 1, 'accountNo', '7002');
            AssertLine(Id, 2, 'accountNo', '7003');
        end;
        GlobalLanguage(PreviousLanguage);
        CleanLines();
    end;

    /// <summary>#644 AC6: Cancel after a conflict saves nothing, and another refusal still closes the page with its reason.</summary>
    [Test]
    [HandlerFunctions('PreparedLinesDialog')]
    procedure L644_AC6_CancelAndOtherRefusals()
    var
        Step: Record "Playbook Step ori";
        Id: Guid;
    begin
        BuildLines(ThreeLinesTok, Id);
        StaleRunId := Id;
        LinesMode := 'conflictcancel';
        Confirmation644.AnswerFromPage(Id, 'confirm', 0DT);
        Assert.AreEqual(2, LinesOpened, 'The page opened again.');
        AssertStillWaiting(Id);
        Assert.AreEqual(2, VersionOf(Id), 'Only the other update was saved.');
        AssertLine(Id, 0, 'accountNo', '7001');

        // The same value from both leaves nothing to save.
        LinesMode := 'conflictsame';
        LinesOpened := 0;
        Confirmation644.OpenLines(Id, 0DT);
        Assert.AreEqual(2, LinesOpened, 'The page opened again.');
        Assert.AreEqual(3, VersionOf(Id), 'No update without a difference.');

        LinesMode := 'conflictchanged';
        LinesOpened := 0;
        asserterror Confirmation644.OpenLines(Id, 0DT);
        AssertHasText(GetLastErrorText(), 'The playbook changed while waiting', 'Keðjan breyttist meðan beðið var');
        Assert.AreEqual(1, LinesOpened, 'The page did not open again.');
        Assert.AreEqual(4, VersionOf(Id), 'The edit was not saved.');
        Step.Get(LCodeTok, 20);
        Assert.AreEqual('Changed', Step.Description, 'The playbook changed while the page was open.');
        AssertStillWaiting(Id);
        CleanLines();
    end;

    /// <summary>#644 AC6: the confirm right alone is enough for the page to open again and save.</summary>
    [Test]
    [HandlerFunctions('PreparedLinesDialog')]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure L644_AC6_ConfirmRightIsEnough()
    var
        Lower: Codeunit "Library - Lower Permissions";
        Id: Guid;
    begin
        Lower.SetOutsideO365Scope();
        BuildLines(ThreeLinesTok, Id);
        MakeForeign(Id);
        StaleRunId := Id;
        SetRunRole(Lower, 'BIFROST PlaybCnf ori');
        LinesMode := 'conflictrights';
        Confirmation644.OpenLines(Id, 0DT);
        Lower.SetOutsideO365Scope();
        Assert.AreEqual(2, LinesOpened, 'The page opened again.');
        Assert.AreEqual(3, VersionOf(Id), 'Both updates were saved.');
        AssertLine(Id, 0, 'accountNo', '9001');
        AssertLine(Id, 2, 'accountNo', '7003');
        CleanLines();
    end;

    local procedure AssertLine(Id: Guid; Index: Integer; Name: Text; Expected: Text)
    var
        Wait: Record "Playbook Wait ori";
        Line: JsonToken;
    begin
        Wait.Get(Id);
        Wait.GetState().GetObject('editable').GetArray('lines').Get(Index, Line);
        Assert.AreEqual(Expected, Line.AsObject().GetText(Name), Name + ' of line ' + Format(Index + 1));
    end;

    /// <summary>Another session saves a change while the page is open.</summary>
    local procedure OtherUpdate(Version: Integer; LinesJson: Text)
    var
        OtherConfirmation: Codeunit "Playbook Confirmation ori";
        VersionToken: JsonToken;
        Changes: JsonToken;
        Refusal: Text;
        NewVersion: Integer;
        ChangedLines: Integer;
    begin
        VersionToken.ReadFrom(Format(Version, 0, 9));
        Changes.ReadFrom(LinesJson);
        OtherConfirmation.SetVersion(VersionToken);
        Assert.IsTrue(OtherConfirmation.UpdateLines(StaleRunId, Changes, true, NewVersion, ChangedLines, Refusal), Refusal);
    end;

    local procedure AssertNotice(var LinesPage: TestPage "Playbook Prepared Lines ori"; SharedChanges: Text)
    var
        English: Text;
        Icelandic: Text;
    begin
        English := 'Someone else changed the lines while the page was open, so nothing was saved. The page now shows the newest saved lines with your changes on top. Check the lines and choose OK again.';
        Icelandic := 'Annar notandi breytti línunum meðan síðan var opin og því var ekkert vistað. Síðan sýnir nú nýjustu vistuðu línurnar með þínum breytingum ofan á. Yfirfarðu línurnar og veldu aftur Í lagi.';
        if SharedChanges <> '' then begin
            English += ' You both changed these values: ' + SharedChanges + '. Your values are shown and replace the other ones when you choose OK.';
            Icelandic += ' Þið breyttuð bæði þessum gildum: ' + SharedChanges + '. Þín gildi sjást og koma í stað hinna þegar þú velur Í lagi.';
        end;
        Assert.IsTrue(LinesPage.Notice.Visible(), 'The notice is shown.');
        Assert.AreEqual(Pick(GlobalLanguage(), English, Icelandic), LinesPage.Notice.Value(), 'The notice.');
    end;

    local procedure ConflictStep(var LinesPage: TestPage "Playbook Prepared Lines ori")
    var
        Step: Record "Playbook Step ori";
    begin
        LinesPage.First();
        case LinesMode of
            'untouched':
                Assert.IsFalse(LinesPage.Notice.Visible(), 'No notice the first time.');
            'conflict1':
                begin
                    Assert.IsFalse(LinesPage.Notice.Visible(), 'No notice the first time.');
                    LinesPage.Column1.SetValue('9001');
                    LinesPage.Column3.SetValue('Mine');
                    OtherUpdate(1, '[{"lineNo":10000,"accountNo":"7001","dimensionCode":"THEIRS"},{"lineNo":20000,"accountNo":"7002"}]');
                    LinesMode := 'conflict2';
                end;
            'conflict2':
                begin
                    // The property only one of them changed is not named.
                    AssertNotice(LinesPage, 'lineNo 10000 (accountNo)');
                    Assert.AreEqual('9001', LinesPage.Column1.Value(), 'The edit is on top.');
                    Assert.AreEqual('THEIRS', LinesPage.Column2.Value(), 'The newest value of the other user.');
                    Assert.AreEqual('Mine', LinesPage.Column3.Value(), 'The second edit is on top.');
                    LinesPage.Column6.SetValue('6110');
                    LinesPage.Next();
                    Assert.AreEqual('7002', LinesPage.Column1.Value(), 'The newest value of another line.');
                    OtherUpdate(2, '[{"lineNo":"X3","accountNo":"7003"}]');
                    LinesMode := 'conflict3';
                end;
            'conflict3':
                begin
                    AssertNotice(LinesPage, '');
                    Assert.AreEqual('9001', LinesPage.Column1.Value(), 'The edit is still on top.');
                    Assert.AreEqual('6110', LinesPage.Column6.Value(), 'The edit from the second time is on top.');
                end;
            'conflictcancel':
                begin
                    LinesPage.Column1.SetValue('9001');
                    OtherUpdate(1, '[{"lineNo":10000,"accountNo":"7001"}]');
                    LinesMode := 'cancelagain';
                end;
            'cancelagain':
                AssertNotice(LinesPage, 'lineNo 10000 (accountNo)');
            'conflictsame':
                begin
                    LinesPage.Column1.SetValue('7009');
                    OtherUpdate(2, '[{"lineNo":10000,"accountNo":"7009"}]');
                    LinesMode := 'sameagain';
                end;
            'sameagain':
                AssertNotice(LinesPage, 'lineNo 10000 (accountNo)');
            'conflictchanged':
                begin
                    LinesPage.Column1.SetValue('9001');
                    OtherUpdate(3, '[{"lineNo":10000,"accountNo":"7001"}]');
                    Step.Get(LCodeTok, 20);
                    Step.Description := 'Changed';
                    Step.Modify();
                    Commit();
                end;
            'conflictrights':
                begin
                    LinesPage.Column1.SetValue('9001');
                    OtherUpdate(1, '[{"lineNo":"X3","accountNo":"7003"}]');
                    LinesMode := 'rightsagain';
                end;
            'rightsagain':
                AssertNotice(LinesPage, '');
        end;
    end;

    /// <summary>Ruling 1: fourteen properties. Next Columns shows the rest, and edits in hidden columns are kept.</summary>
    [Test]
    [HandlerFunctions('PreparedLinesDialog')]
    procedure L560_Rule9_MoreThanTenProperties()
    var
        Confirmation: Codeunit "Playbook Confirmation ori";
        Line: JsonObject;
        Id: Guid;
    begin
        BuildList('[{"lineNo":1,"p1":"a","p11":"k","p14":"n"}]', '@_initial.lines', 'lineNo', 'p1,p2,p3,p4,p5,p6,p7,p8,p9,p10,p11,p12,p13,p14', Id);
        LinesMode := 'many';
        Confirmation.OpenLines(Id, 0DT);
        Line := FirstLine(AsText(GetRun(Id).GetObject('editable')), 'lines');
        Assert.AreEqual('first', Line.GetText('p1'), 'The edit in the first set of columns.');
        Assert.AreEqual('last', Line.GetText('p14'), 'The edit in the second set of columns.');
        Assert.AreEqual('k', Line.GetText('p11'), 'A value that was only shown is unchanged.');
        Assert.AreEqual(2, GetRun(Id).GetObject('editable').GetInteger('version'), 'One update.');
        CleanLines();
    end;

    /// <summary>AC3: each refusal of a version or a line, in both languages, leaves the run and the list unchanged.</summary>
    [Test]
    procedure L560_AC3_LineRefusalsChangeNothing()
    var
        LanguageId: Integer;
        PreviousLanguage: Integer;
        Id: Guid;
    begin
        PreviousLanguage := GlobalLanguage();
        foreach LanguageId in GetLanguages() do begin
            GlobalLanguage(LanguageId);
            BuildLines(ThreeLinesTok, Id);
            AssertUpdated(Update(Id, 1, '[{"lineNo":10000,"accountNo":"9001"}]'), 2, 1);
            AssertVersionRefused(Id, '1', 'version 2', 'útgáfu 2');
            AssertVersionRefused(Id, '3', 'version 2', 'útgáfu 2');
            AssertVersionRefused(Id, '', 'version is needed', 'version vantar');
            AssertVersionRefused(Id, 'null', 'version is needed', 'version vantar');
            AssertVersionRefused(Id, '"2"', 'whole number', 'heiltala');
            AssertVersionRefused(Id, '2.5', 'whole number', 'heiltala');
            AssertVersionRefused(Id, '{}', 'whole number', 'heiltala');
            // #654 ruling 4: with lines and remove both left out the refusal names the two.
            AssertUpdateRefused(Id, Format(VersionOf(Id), 0, 9), '', 'lines, remove', 'lines, remove or both', 'lines, remove eða hvort tveggja');
            AssertLinesRefused(Id, '[]', 'at least one', 'að minnsta kosti einni');
            AssertLinesRefused(Id, '{"lineNo":10000}', 'at least one', 'að minnsta kosti einni');
            AssertLinesRefused(Id, '[5]', 'Entry 1', 'Færsla 1');
            AssertLinesRefused(Id, '[{"accountNo":"1"}]', 'needs lineNo', 'þarf lineNo');
            AssertLinesRefused(Id, '[{"lineNo":null,"accountNo":"1"}]', 'needs lineNo', 'þarf lineNo');
            AssertLinesRefused(Id, '[{"lineNo":30000,"accountNo":"1"}]', 'no line with lineNo 30000', 'Engin lína er með lineNo 30000');
            AssertLinesRefused(Id, '[{"lineNo":"x3","accountNo":"1"}]', 'no line with lineNo x3', 'Engin lína er með lineNo x3');
            AssertLinesRefused(Id, '[{"lineNo":10000,"accountNo":"1"},{"lineNo":"10000","accountNo":"2"}]', 'more than once', 'oftar en einu sinni');
            AssertLinesRefused(Id, '[{"lineNo":20000}]', 'names no property', 'nefnir enga eigind');
            AssertLinesRefused(Id, '[{"lineNo":20000,"amount":1}]', 'property amount in the line with lineNo 20000', 'eigindinni amount í línunni með lineNo 20000');
            AssertLinesRefused(Id, '[{"lineNo":20000,"AccountNo":"1"}]', 'property AccountNo', 'eigindinni AccountNo');
            AssertLinesRefused(Id, '[{"lineNo":20000,"accountNo":{"a":1}}]', 'accountNo in the line with lineNo 20000', 'accountNo í línunni með lineNo 20000');
            AssertLinesRefused(Id, '[{"lineNo":20000,"accountNo":["1"]}]', 'object or a list', 'hlut eða lista');
            AssertLinesRefused(Id, '[{"lineNo":20000,"accountNo":"' + PadStr('', 2049, 'A') + '"}]', '2,048', '2.048');
            AssertLinesRefused(Id, '[{"lineNo":20000,"accountNo":"[redacted]"}]', 'hidden value', 'hulið gildi');
            AssertLinesRefused(Id, '[{"lineNo":10000,"extra":"[redacted]"}]', 'hidden value', 'hulið gildi');
            // The first line is fine: all or nothing.
            AssertLinesRefused(Id, '[{"lineNo":20000,"accountNo":"9002"},{"lineNo":"X3","quantity":"many"}]', 'must be a number', 'verður að vera tala');
            AssertUpdated(Update(Id, 2, '[{"lineNo":20000,"accountNo":"' + PadStr('', 2048, 'A') + '"}]'), 3, 1);
        end;
        GlobalLanguage(PreviousLanguage);
        CleanLines();
    end;

    /// <summary>AC3: refusals of the run itself. An expired run is refused and left as it is; Resume then closes it.</summary>
    [Test]
    procedure L560_AC3_RunRefusalsChangeNothing()
    var
        Instance: Record "Playbook Instance ori";
        Step: Record "Playbook Step ori";
        Wait: Record "Playbook Wait ori";
        Workspace: Codeunit "Playbook Workspace ori";
        LanguageId: Integer;
        PreviousLanguage: Integer;
        Starter: Guid;
        Id: Guid;
    begin
        PreviousLanguage := GlobalLanguage();
        foreach LanguageId in GetLanguages() do begin
            GlobalLanguage(LanguageId);
            BuildLines(ThreeLinesTok, Id);
            Workspace.EnterStep();
            AssertRunRefused(Id, 'not through a playbook step', 'ekki í gegnum keðjuskref');
            Workspace.LeaveStep();
            Starter := MakeForeign(Id);
            Assert.IsFalse(IsNullGuid(Starter), 'Another user started the run.');
            AssertRunRefused(Id, 'is unknown', 'er óþekkt');
            Instance.Get(Id);
            Instance."Initiated By" := UserSecurityId();
            Instance.Modify();

            Step.Get(LCodeTok, 20);
            Step.Description := 'Changed';
            Step.Modify();
            Commit();
            AssertRunRefused(Id, 'playbook changed', 'Keðjan breyttist');
            Step.Description := '';
            Step.Modify();
            Commit();

            SetPastDeadline(Id);
            AssertRunRefused(Id, 'expired at 2026-04-03 08:32', 'rann út 2026-04-03 08:32');
            Assert.AreEqual('Error', ResumeLines(Id, 'confirm', '1').GetText('status'), 'Resume refuses the expired run.');
            Instance.Get(Id);
            Assert.AreEqual(Instance.Status::Cancelled, Instance.Status, 'Resume closes the expired run.');
            Assert.IsFalse(Wait.Get(Id), 'The saved state is gone.');

            BuildLines(ThreeLinesTok, Id);
            Assert.AreEqual('Success', ResumeLines(Id, 'confirm', '1').GetText('status'), 'Confirmed.');
            AssertHasText(Update(Id, 1, '[{"lineNo":10000,"accountNo":"1"}]').GetText('error'), 'already been answered', 'þegar verið svarað');
            AssertHasText(Update(CreateGuid(), 1, '[{"lineNo":10000,"accountNo":"1"}]').GetText('error'), 'is unknown', 'er óþekkt');
        end;
        GlobalLanguage(PreviousLanguage);
        CleanLines();
    end;

    /// <summary>AC3, rule 7: Resume needs the current version. Reject ignores one, also a wrong one.</summary>
    [Test]
    procedure L560_AC3_ResumeNeedsTheVersion()
    var
        LanguageId: Integer;
        PreviousLanguage: Integer;
        Before: Text;
        Id: Guid;
    begin
        PreviousLanguage := GlobalLanguage();
        foreach LanguageId in GetLanguages() do begin
            GlobalLanguage(LanguageId);
            BuildLines(ThreeLinesTok, Id);
            AssertUpdated(Update(Id, 1, '[{"lineNo":10000,"accountNo":"9001"}]'), 2, 1);
            Before := Snapshot(Id);
            AssertResumeRefused(Id, '', 'version is needed', 'version vantar');
            AssertResumeRefused(Id, 'null', 'version is needed', 'version vantar');
            AssertResumeRefused(Id, '1', 'Read the run again', 'Lestu keyrsluna aftur');
            AssertResumeRefused(Id, '"2"', 'whole number', 'heiltala');
            Assert.AreEqual(Before, Snapshot(Id), 'The refusals changed nothing.');
            Assert.AreEqual('Success', ResumeLines(Id, 'reject', '99').GetText('status'), 'Reject ignores the version.');
        end;
        GlobalLanguage(PreviousLanguage);
        CleanLines();
    end;

    /// <summary>AC3: an update from a background session is refused.</summary>
    [Test]
    procedure L560_AC3_BackgroundSessionIsRefused()
    var
        Marker: Record "Test Run Marker";
        Before: Text;
        ChildSession: Integer;
        Attempts: Integer;
        Id: Guid;
    begin
        BuildLines(ThreeLinesTok, Id);
        Before := Snapshot(Id);
        Marker.Init();
        Marker.Source := 'UPD' + Format(Id, 0, 4);
        Marker.Insert();
        Commit();
        Assert.IsTrue(Session.StartSession(ChildSession, Codeunit::"Condition Response Msg ori", CompanyName(), Marker), 'The child session starts.');
        repeat
            Sleep(100);
            Marker.Get(Marker."Entry No.");
            Attempts += 1;
        until (Marker.Source in ['Error', 'Success']) or (Attempts >= 150);
        Assert.AreEqual('Error', Marker.Source, 'The update is refused in a background session.');
        Assert.AreEqual(Before, Snapshot(Id), 'Nothing changed.');
        Marker.Delete();
        CleanLines();
    end;

    /// <summary>AC4: of two updates from one version the first wins; an update and a confirmation from one version never both go through.</summary>
    [Test]
    procedure L560_AC4_FirstOneWins()
    var
        Id: Guid;
    begin
        BuildLines(ThreeLinesTok, Id);
        AssertUpdated(Update(Id, 1, '[{"lineNo":10000,"accountNo":"9001"}]'), 2, 1);
        AssertVersionRefused(Id, '1', 'version 2', 'útgáfu 2');
        // The update came first: the confirmation of version 1 is refused.
        AssertResumeRefused(Id, '1', 'not version 1', 'ekki útgáfu 1');
        // The confirmation comes first: the update is refused.
        Assert.AreEqual('Success', ResumeLines(Id, 'confirm', '2').GetText('status'), 'Confirmed.');
        AssertHasText(Update(Id, 2, '[{"lineNo":10000,"accountNo":"9003"}]').GetText('error'), 'already been answered', 'þegar verið svarað');
        AssertLinesReachSteps(Id, '9001', '8120');
        CleanLines();
    end;

    /// <summary>AC5: a value keeps the type of the original. null is refused for every type, also where the original is null or missing.</summary>
    [Test]
    procedure L560_AC5_ValuesKeepTheirType()
    var
        Line: JsonObject;
        Id: Guid;
    begin
        BuildLines(ThreeLinesTok, Id);
        AssertUpdated(Update(Id, 1, '[{"lineNo":10000,"accountNo":"6110","quantity":7.25,"blocked":true,"dimensionCode":"ADM","extra":5}]'), 2, 1);
        Line := FirstLine(AsText(GetRun(Id).GetObject('editable')), 'lines');
        Assert.IsTrue(AsText(Line).Contains('"accountNo":"6110"'), 'A text stays a text.');
        Assert.IsTrue(AsText(Line).Contains('"quantity":7.25'), 'A number stays a number.');
        Assert.IsTrue(AsText(Line).Contains('"blocked":true'), 'true/false stays true/false.');
        Assert.IsTrue(AsText(Line).Contains('"dimensionCode":"ADM"'), 'A null takes a text.');
        Assert.IsTrue(AsText(Line).Contains('"extra":5'), 'A missing property takes a number.');
        // Where the original is null or missing, later updates may use any of the three types.
        AssertUpdated(Update(Id, 2, '[{"lineNo":10000,"dimensionCode":5,"extra":"five"}]'), 3, 1);
        AssertUpdated(Update(Id, 3, '[{"lineNo":10000,"dimensionCode":true,"extra":false}]'), 4, 1);
        AssertUpdated(Update(Id, 4, '[{"lineNo":10000,"accountNo":""}]'), 5, 1);

        AssertTypeRefused(Id, '"accountNo":5', 'must be a text', 'verður að vera texti');
        AssertTypeRefused(Id, '"accountNo":true', 'must be a text', 'verður að vera texti');
        AssertTypeRefused(Id, '"quantity":"5"', 'must be a number', 'verður að vera tala');
        AssertTypeRefused(Id, '"quantity":false', 'must be a number', 'verður að vera tala');
        AssertTypeRefused(Id, '"blocked":"true"', 'true or false', 'true eða false');
        AssertTypeRefused(Id, '"blocked":1', 'true or false', 'true eða false');
        AssertTypeRefused(Id, '"accountNo":null', 'null is not a value', 'null er ekki gildi');
        AssertTypeRefused(Id, '"quantity":null', 'null is not a value', 'null er ekki gildi');
        AssertTypeRefused(Id, '"blocked":null', 'null is not a value', 'null er ekki gildi');
        AssertTypeRefused(Id, '"dimensionCode":null', 'null is not a value', 'null er ekki gildi');
        AssertTypeRefused(Id, '"extra":null', 'null is not a value', 'null er ekki gildi');
        CleanLines();
    end;

    /// <summary>AC5, rule 6: a reference text is used as that text, in a template, in a list and in a forEach step.</summary>
    [Test]
    procedure L560_AC5_ReferencesAreText()
    var
        Lines: JsonArray;
        Change: JsonObject;
        Value: Text;
        Id: Guid;
    begin
        foreach Value in ReferenceTexts() do begin
            BuildLines(ThreeLinesTok, Id);
            Clear(Lines);
            Clear(Change);
            Change.Add('lineNo', 10000);
            Change.Add('accountNo', Value);
            Lines.Add(Change);
            AssertUpdated(Update(Id, 1, AsText(Lines)), 2, 1);
            Assert.AreEqual('Success', ResumeLines(Id, 'confirm', '2').GetText('status'), Value);
            AssertLinesReachSteps(Id, Value, '8120');
        end;
        CleanLines();
    end;

    /// <summary>Rule 3: what counts as a change, and changeCount.</summary>
    [Test]
    procedure L560_Rule3_EqualValuesAndSettingBack()
    var
        Log: Record "Playbook Step Log ori";
        Editable: JsonObject;
        Change: JsonToken;
        Id: Guid;
    begin
        BuildLines(ThreeLinesTok, Id);
        AssertUpdated(Update(Id, 1, '[{"lineNo":10000,"accountNo":"8110","quantity":2.50},{"lineNo":20000,"accountNo":"8120"}]'), 1, 0);
        AssertUpdated(Update(Id, 1, '[{"lineNo":10000,"accountNo":"8110"},{"lineNo":20000,"accountNo":"9002"}]'), 2, 1);
        AssertUpdated(Update(Id, 2, '[{"lineNo":20000,"accountNo":"9003"}]'), 3, 1);
        Editable := GetRun(Id).GetObject('editable');
        Assert.AreEqual(1, Editable.GetArray('changes').Count(), 'One property differs.');
        Editable.GetArray('changes').Get(0, Change);
        Assert.AreEqual(2, Change.AsObject().GetInteger('changeCount'), 'It was changed twice.');
        Assert.AreEqual('9003', Change.AsObject().GetText('current'), 'The last value.');
        AssertUpdated(Update(Id, 3, '[{"lineNo":20000,"accountNo":"8120"}]'), 4, 1);
        Assert.AreEqual(0, GetRun(Id).GetObject('editable').GetArray('changes').Count(), 'A value set back is no longer different.');
        Log.Get(Id, 10, 0);
        Assert.AreEqual(3, ReadArray(Log.GetResponseReceived(), 'changes').Count(), 'The log has every change.');
        CleanLines();
    end;

    /// <summary>AC6: 1,000 lines are paged, changed in one update and read by later steps. 1,001 lines also wait.</summary>
    [Test]
    procedure L560_AC6_ThousandLines()
    var
        Request: JsonObject;
        Editable: JsonObject;
        Id: Guid;
    begin
        BuildLines(ManyLines(1000, '8110'), Id);
        Editable := GetRun(Id).GetObject('editable');
        Assert.AreEqual(1000, Editable.GetInteger('total'), 'All lines are counted.');
        Assert.AreEqual(100, Editable.GetInteger('returned'), 'The default page.');
        AssertUpdated(Update(Id, 1, ManyChanges(1000, '9001')), 2, 1000);
        Request.Add('instanceId', Format(Id, 0, 4));
        Request.Add('skip', 990);
        Request.Add('take', 1000);
        Editable := CallGet(Request).GetObject('editable');
        Assert.AreEqual(10, Editable.GetInteger('returned'), 'The last page.');
        Assert.AreEqual(10, Editable.GetArray('changes').Count(), 'The changes of the returned lines only.');
        Assert.AreEqual(991, FirstLine(AsText(Editable), 'lines').GetInteger('lineNo'), 'The first line of the last page.');
        Request.Replace('skip', 1000);
        Assert.AreEqual(0, CallGet(Request).GetObject('editable').GetInteger('returned'), 'Past the end.');
        Assert.AreEqual('Success', ResumeLines(Id, 'reject', '').GetText('status'), 'Rejected.');

        // #654 rule 4b: there is no limit on the number of lines.
        BuildLines(ManyLines(1001, '8110'), Id);
        Assert.AreEqual(1001, GetRun(Id).GetObject('editable').GetInteger('total'), '1,001 lines wait.');
        AssertUpdated(Update(Id, VersionOf(Id), ManyChanges(1001, '9001')), VersionOf(Id), 1001);
        CleanLines();
    end;

    /// <summary>Clarification 8: skip and take page the lines, unless they page the log or a file; include decides what is returned.</summary>
    [Test]
    procedure L560_GetRunPagingAndInclude()
    var
        Request: JsonObject;
        Response: JsonObject;
        Editable: JsonObject;
        Include: JsonArray;
        Id: Guid;
    begin
        BuildLines(ThreeLinesTok, Id);
        AssertUpdated(Update(Id, 1, '[{"lineNo":10000,"accountNo":"9001"}]'), 2, 1);
        Request.Add('instanceId', Format(Id, 0, 4));
        Include.Add('editable');
        Request.Add('include', Include);
        Request.Add('skip', 1);
        Request.Add('take', 1);
        Response := CallGet(Request);
        Assert.IsFalse(Response.Contains('workspace') or Response.Contains('files'), 'Only editable is asked for.');
        Editable := Response.GetObject('editable');
        Assert.AreEqual(3, Editable.GetInteger('total'), 'total counts all lines.');
        Assert.AreEqual(1, Editable.GetInteger('returned'), 'One line is returned.');
        Assert.AreEqual(20000, FirstLine(AsText(Editable), 'lines').GetInteger('lineNo'), 'The second line.');
        Assert.AreEqual(0, Editable.GetArray('changes').Count(), 'The changed line is not on this page.');
        Include.Add('stepLog');
        Request.Replace('include', Include);
        Request.Add('stepNo', 10);
        Response := CallGet(Request);
        Assert.IsTrue(Response.Contains('stepLog'), 'The log is paged.');
        Editable := Response.GetObject('editable');
        Assert.IsFalse(Editable.Contains('lines') or Editable.Contains('changes'), 'With the log there are no lines.');
        Assert.AreEqual(2, Editable.GetInteger('version'), 'The version is there.');
        Clear(Request);
        Clear(Include);
        Request.Add('instanceId', Format(Id, 0, 4));
        Include.Add('files');
        Request.Add('include', Include);
        Assert.IsFalse(CallGet(Request).Contains('editable'), 'Without editable in include it is left out.');
        CleanLines();
    end;

    /// <summary>AC7: a step without an editable list works as before, and a version is refused there.</summary>
    [Test]
    procedure L560_AC7_StepWithoutList()
    var
        Log: Record "Playbook Step Log ori";
        Id: Guid;
    begin
        Build('', '', false, Id);
        Assert.IsFalse(GetRun(Id).Contains('editable'), 'GetRun has no editable.');
        Assert.IsFalse(Log.Get(Id, 10, 0), 'The log row is written on Confirm only.');
        AssertResumeRefused(Id, '1', 'has no editable list', 'ekki með breytanlegan lista');
        AssertHasText(Update(Id, 1, '[{"lineNo":1,"a":"b"}]').GetText('error'), 'has no editable list', 'ekki með breytanlegan lista');
        AssertStillWaiting(Id);
        AssertAccepted(Id, 'confirm', '');
        Log.Get(Id, 10, 0);
        Assert.AreEqual('', Log.GetRequestSent() + Log.GetResponseReceived(), 'The log row is as before.');
        Lib.Cleanup(CodeTok);
    end;

    /// <summary>AC8: another user with the confirm right changes the lines on the page only; the reject right and the view set give nothing.</summary>
    [Test]
    [HandlerFunctions('PreparedLinesDialog')]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure L560_AC8_WhoMayChangeTheLines()
    var
        Confirmation: Codeunit "Playbook Confirmation ori";
        Lower: Codeunit "Library - Lower Permissions";
        Id: Guid;
    begin
        Lower.SetOutsideO365Scope();
        BuildLines(ThreeLinesTok, Id);
        Lower.SetExactPermissionSet('BIFROST Full ori');
        Lower.AddPermissionSet('BIFROST API ori');
        Lower.AddPermissionSet('BIFROST Orchestr ori');
        Lower.AddPermissionSet('BIFROST PlaybAdm ori');
        AssertUpdated(Update(Id, 1, '[{"lineNo":10000,"accountNo":"9001"}]'), 2, 1);
        Lower.SetOutsideO365Scope();
        MakeForeign(Id);

        SetRunRole(Lower, 'BIFROST PlaybVw ori');
        AssertCannotChangeLines(Id);
        SetRunRole(Lower, 'BIFROST PlaybRej ori');
        AssertCannotChangeLines(Id);
        SetRunRole(Lower, 'BIFROST PlaybCnf ori');
        Assert.IsTrue(Confirmation.CanOpenLines(Id), 'The confirm right opens the lines.');
        LinesMode := 'review';
        Confirmation.OpenLines(Id, 0DT);
        LinesMode := 'edit';
        Confirmation.OpenLines(Id, 0DT);
        AssertHasText(Update(Id, 3, '[{"lineNo":10000,"accountNo":"1"}]').GetText('error'), 'is unknown', 'er óþekkt');
        Lower.SetOutsideO365Scope();
        Assert.AreEqual(3, VersionOf(Id), 'The page saved one update for the other user.');
        CleanLines();
    end;

    /// <summary>AC9: export and import keep the settings.</summary>
    [Test]
    procedure L560_AC9_ExportImportKeepTheSettings()
    var
        Step: Record "Playbook Step ori";
        Exporter: Codeunit "Table JSON Export ori";
        Importer: Codeunit "Table JSON Import ori";
        Envelope: JsonObject;
        Id: Guid;
    begin
        BuildLines(ThreeLinesTok, Id);
        Assert.AreEqual('Success', ResumeLines(Id, 'reject', '').GetText('status'), 'Rejected.');
        Envelope := Exporter.ExportPlaybook(LCodeTok);
        Lib.Cleanup(LCodeTok);
        Assert.IsFalse(Step.Get(LCodeTok, 10), 'The playbook is gone.');
        Importer.ImportPlaybookFromUI(Envelope);
        Step.Get(LCodeTok, 10);
        Assert.AreEqual('@_initial.lines', Step."Editable List", 'Editable List');
        Assert.AreEqual('lineNo', Step."Line Key", 'Line Key');
        Assert.AreEqual(PropertiesLbl, Step."Editable Properties", 'Editable Properties');
        CleanLines();
    end;

    /// <summary>AC9: Verify reports each wrong setting and a reference to data on a step without a list, and nothing on a correct step.</summary>
    [Test]
    procedure L560_AC9_VerifyFindings()
    var
        Step: Record "Playbook Step ori";
        LanguageId: Integer;
        PreviousLanguage: Integer;
        Id: Guid;
    begin
        PreviousLanguage := GlobalLanguage();
        foreach LanguageId in GetLanguages() do begin
            GlobalLanguage(LanguageId);
            BuildLines(ThreeLinesTok, Id);
            Assert.AreEqual('Success', ResumeLines(Id, 'reject', '').GetText('status'), 'Rejected.');
            Lib.AddCondition(LCodeTok, 40, "Playbook Cond. Type ori"::Start, 90000, '10.data[0].accountNo', "Playbook Cond. Operator ori"::Exists, '');
            AssertNoEditableFinding();
            AssertEditSetting('_initial.lines', 'lineNo', 'a', 'EditableListPathInvalid', 'error', 10, Pick(LanguageId, 'Editable List of step 10', 'Breytanlegur listi í skrefi 10'));
            AssertEditSetting('@collect:5', 'lineNo', 'a', 'EditableListPathInvalid', 'error', 10, '');
            AssertEditSetting('@20.lines', 'lineNo', 'a', 'StepReferenceNotEarlier', 'error', 10, '');
            AssertEditSetting('@_initial.lines', '', 'a', 'EditableLineKeyInvalid', 'error', 10, Pick(LanguageId, 'Line Key of step 10', 'Lykill línu í skrefi 10'));
            AssertEditSetting('@_initial.lines', 'a.b', 'a', 'EditableLineKeyInvalid', 'error', 10, '');
            AssertEditSetting('@_initial.lines', 'apiKey', 'a', 'EditableLineKeyInvalid', 'error', 10, Pick(LanguageId, 'is masked', 'er hulin'));
            AssertEditSetting('@_initial.lines', 'lineNo', '', 'EditablePropertiesInvalid', 'error', 10, Pick(LanguageId, 'is empty', 'eru auðar'));
            AssertEditSetting('@_initial.lines', 'lineNo', 'a,,b', 'EditablePropertiesInvalid', 'error', 10, Pick(LanguageId, 'empty name', 'autt heiti'));
            AssertEditSetting('@_initial.lines', 'lineNo', 'a.b', 'EditablePropertiesInvalid', 'error', 10, Pick(LanguageId, 'without dots', 'án punkta'));
            AssertEditSetting('@_initial.lines', 'lineNo', 'a, a', 'EditablePropertiesInvalid', 'error', 10, Pick(LanguageId, 'more than once', 'oftar en einu sinni'));
            AssertEditSetting('@_initial.lines', 'lineNo', 'a,lineNo', 'EditablePropertiesInvalid', 'error', 10, Pick(LanguageId, 'cannot be changed', 'Ekki er hægt að breyta'));
            AssertEditSetting('@_initial.lines', 'lineNo', 'a,userPassword', 'EditablePropertiesInvalid', 'error', 10, Pick(LanguageId, 'is masked', 'er hulin'));
            AssertEditSetting('', 'lineNo', '', 'EditableSettingsWithoutList', 'warning', 10, Pick(LanguageId, 'nothing can be changed', 'engu hægt að breyta'));
            // Step 20 reads it in its template, step 30 iterates it and step 40 has it in a start condition.
            AssertEditSetting('', '', '', 'UnknownFieldReference', 'error', 20, Pick(LanguageId, 'has no Editable List', 'ekki með Breytanlegan lista'));
            AssertEditSetting('', '', '', 'UnknownFieldReference', 'error', 30, '');
            AssertEditSetting('', '', '', 'UnknownFieldReference', 'error', 40, '');
            // A property under data is not judged.
            Step.Get(LCodeTok, 20);
            Step.SetRequestTemplate('{"step":"@10.data[0].whatever"}');
            Step.Description := 'Reads one property';
            Step.Modify();
            AssertEditSettingOk('@_initial.lines', 'lineNo', 'accountNo');
        end;
        GlobalLanguage(PreviousLanguage);
        CleanLines();
    end;

    /// <summary>Clarification 11: the source step must be enabled.</summary>
    [Test]
    procedure L560_AC9_VerifyDisabledSource()
    var
        Step: Record "Playbook Step ori";
        Id: Guid;
    begin
        BuildLines(ThreeLinesTok, Id);
        Assert.AreEqual('Success', ResumeLines(Id, 'reject', '').GetText('status'), 'Rejected.');
        AddTransformStep(LCodeTok, 5, '{"lines":"@_initial.lines"}', 'lines');
        AssertEditSettingOk('@5.lines', 'lineNo', 'accountNo');
        Step.Get(LCodeTok, 5);
        Step.Disabled := true;
        Step.Modify();
        AssertEditSetting('@5.lines', 'lineNo', 'accountNo', 'EditableListSourceDisabled', 'error', 10, Pick(GlobalLanguage(), 'is disabled', 'er óvirkt'));
        CleanLines();
    end;

    /// <summary>The step fails with a clear reason, before it waits, when the settings or the list cannot be used.</summary>
    [Test]
    procedure L560_ListIsCheckedBeforeTheRunWaits()
    var
        LanguageId: Integer;
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        foreach LanguageId in GetLanguages() do begin
            GlobalLanguage(LanguageId);
            AssertListFails('[]', '@_initial.nothing', 'lineNo', 'a', 'cannot find the editable list', 'finnur ekki breytanlega listann');
            AssertListFails('{"a":1}', '@_initial.lines', 'lineNo', 'a', 'is not a list of objects', 'er ekki listi af hlutum');
            AssertListFails('["AA111"]', '@_initial.lines', 'lineNo', 'a', 'Line 1 of the editable list of step 10 is not an object', 'Lína 1 í breytanlega listanum í skrefi 10 er ekki hlutur');
            AssertListFails('[{"lineNo":1},{"a":"AA111"}]', '@_initial.lines', 'lineNo', 'a', 'Line 2 of the editable list of step 10 needs lineNo', 'Lína 2 í breytanlega listanum í skrefi 10 þarf lineNo');
            AssertListFails('[{"lineNo":""}]', '@_initial.lines', 'lineNo', 'a', 'needs lineNo', 'þarf lineNo');
            AssertListFails('[{"lineNo":"' + PadStr('', 251, 'A') + '"}]', '@_initial.lines', 'lineNo', 'a', 'needs lineNo', 'þarf lineNo');
            AssertListFails('[{"lineNo":1.5}]', '@_initial.lines', 'lineNo', 'a', 'needs lineNo', 'þarf lineNo');
            AssertListFails('[{"lineNo":true}]', '@_initial.lines', 'lineNo', 'a', 'needs lineNo', 'þarf lineNo');
            AssertListFails('[{"lineNo":10},{"lineNo":11},{"lineNo":"10"}]', '@_initial.lines', 'lineNo', 'a', 'Lines 1 and 3', 'Línur 1 og 3');
            AssertListFails('[{"lineNo":1,"a":{"b":"AA111"}}]', '@_initial.lines', 'lineNo', 'a', 'has an object or a list in a', 'með hlut eða lista í a');
            AssertListNotStarted('_initial.lines', 'lineNo', 'a', 'Editable List of step 10', 'Breytanlegur listi í skrefi 10');
            AssertListNotStarted('@_initial.lines', '', 'a', 'Line Key of step 10', 'Lykill línu í skrefi 10');
            AssertListNotStarted('@_initial.lines', 'lineNo', '', 'Editable Properties of step 10', 'Breytanlegar eigindir í skrefi 10');
            AssertListNotStarted('@_initial.lines', 'lineNo', 'a,clientSecret', 'is masked', 'er hulin');
        end;
        GlobalLanguage(PreviousLanguage);
        CleanLines();
    end;

    /// <summary>Clarification 4: the version goes on through the run, so the version of an earlier step never confirms a later one.</summary>
    [Test]
    procedure L560_VersionGoesOnThroughTheRun()
    var
        Wait: Record "Playbook Wait ori";
        Id: Guid;
    begin
        CleanLines();
        Lib.CreatePlaybook(LCodeTok);
        AddEditStep(LCodeTok, 10, '@_initial.lines', 'lineNo', 'accountNo');
        AddEditStep(LCodeTok, 20, '@10.data', 'lineNo', 'accountNo');
        Commit();
        Id := StartLines(ThreeLinesTok);
        AssertUpdated(Update(Id, 1, '[{"lineNo":10000,"accountNo":"9001"}]'), 2, 1);
        Assert.AreEqual('Success', ResumeLines(Id, 'confirm', '2').GetText('status'), 'Step 10 is confirmed.');
        Wait.Get(Id);
        Assert.AreEqual(20, Wait."Step No.", 'Step 20 waits.');
        Assert.AreEqual(3, GetRun(Id).GetObject('editable').GetInteger('version'), 'The list of step 20 starts at the next version.');
        Assert.AreEqual('9001', FirstLine(AsText(GetRun(Id).GetObject('editable')), 'lines').GetText('accountNo'), 'Step 20 starts from the changed list.');
        Assert.AreEqual('Error', ResumeLines(Id, 'confirm', '2').GetText('status'), 'The version that step 10 was confirmed with is refused.');
        Wait.Get(Id);
        Assert.AreEqual(Wait.Phase::Confirmation, Wait.Phase, 'Step 20 still waits.');
        Assert.AreEqual('Success', ResumeLines(Id, 'confirm', '3').GetText('status'), 'Step 20 is confirmed.');
        CleanLines();
    end;

    /// <summary>Rule 12: the answer to a question and the version are checked together.</summary>
    [Test]
    procedure L560_Rule12_TogetherWithAQuestion()
    var
        Step: Record "Playbook Step ori";
        Log: Record "Playbook Step Log ori";
        Before: Text;
        Id: Guid;
    begin
        BuildLines(ThreeLinesTok, Id);
        Assert.AreEqual('Success', ResumeLines(Id, 'reject', '').GetText('status'), 'Rejected.');
        Step.Get(LCodeTok, 10);
        Step."Answer Name" := 'plate';
        Step."Answer Required" := true;
        Step."Allow Another Value" := true;
        Step.Modify();
        Commit();
        Id := StartLines(ThreeLinesTok);
        AssertUpdated(Update(Id, 1, '[{"lineNo":10000,"accountNo":"9001"}]'), 2, 1);
        Before := Snapshot(Id);
        AssertHasText(ResumeBoth(Id, '2', '').GetText('error'), 'A value is needed', 'Gildi vantar');
        AssertHasText(ResumeBoth(Id, '1', '{"plate":"AB123"}').GetText('error'), 'not version 1', 'ekki útgáfu 1');
        Assert.AreEqual(Before, Snapshot(Id), 'The refusals changed nothing.');
        Assert.AreEqual('Success', ResumeBoth(Id, '2', '{"plate":"AB123"}').GetText('status'), 'Both are right.');
        AssertLinesReachSteps(Id, '9001', '8120');
        Log.Get(Id, 10, 0);
        Assert.IsTrue(Log.GetResponseReceived().Contains('"answer":{"plate":"AB123"}'), 'The log row has the answer.');
        Assert.AreEqual(1, ReadArray(Log.GetResponseReceived(), 'changes').Count(), 'And the changes.');
        CleanLines();
    end;

    /// <summary>Rule 11: the log row exists while the run waits, stays after a rejection, and secrets are masked in it and in GetRun.</summary>
    [Test]
    procedure L560_Rule11_LogAndMask()
    var
        Log: Record "Playbook Step Log ori";
        Id: Guid;
    begin
        BuildLines(ThreeLinesTok, Id);
        Log.Get(Id, 10, 0);
        Assert.AreEqual(Log.Status::"Waiting for Confirmation", Log.Status, 'The row is written when the run stops.');
        Assert.AreEqual(3, ReadArray(Log.GetRequestSent(), 'lines').Count(), 'It has the original list.');
        Assert.IsFalse(Log.GetRequestSent().Contains('hush'), 'The secret is masked in the log.');
        Assert.IsFalse(AsText(GetRun(Id)).Contains('hush'), 'The secret is masked in GetRun.');
        AssertUpdated(Update(Id, 1, '[{"lineNo":10000,"accountNo":"9001"}]'), 2, 1);
        Assert.AreEqual('Success', ResumeLines(Id, 'reject', '').GetText('status'), 'Rejected.');
        Log.Get(Id, 10, 0);
        Assert.AreEqual('8110', FirstLine(Log.GetRequestSent(), 'lines').GetText('accountNo'), 'The original stays after a rejection.');
        Assert.AreEqual('9001', FirstLine(Log.GetResponseReceived(), 'changes').GetText('new'), 'The change stays after a rejection.');
        Assert.AreEqual(UserId(), FirstLine(Log.GetResponseReceived(), 'changes').GetText('user'), 'With who changed it.');

        // The saved state keeps the real value for later steps.
        BuildLines(ThreeLinesTok, Id);
        Assert.AreEqual('Success', ResumeLines(Id, 'confirm', '1').GetText('status'), 'Confirmed.');
        CleanLines();
    end;

    /// <summary>Clarification 7: when the log row cannot be written, the update is undone.</summary>
    [Test]
    procedure L560_Rule11_FailedLogRowUndoesTheUpdate()
    var
        Failing: Codeunit "Playbook Chat Host Sub ori";
        Confirmation: Codeunit "Playbook Confirmation ori";
        Changes: JsonToken;
        Before: Text;
        Refusal: Text;
        NewVersion: Integer;
        ChangedLines: Integer;
        Version: JsonToken;
        Id: Guid;
    begin
        BuildLines(ThreeLinesTok, Id);
        Before := Snapshot(Id);
        Commit();
        Version.ReadFrom('1');
        Changes.ReadFrom('[{"lineNo":10000,"accountNo":"9001"}]');
        Confirmation.SetVersion(Version);
        Failing.FailLogRows(LogFailedLbl);
        BindSubscription(Failing);
        asserterror Confirmation.UpdateLines(Id, Changes, false, NewVersion, ChangedLines, Refusal);
        UnbindSubscription(Failing);
        Failing.Reset();
        Assert.ExpectedError(LogFailedLbl);
        Assert.AreEqual(Before, Snapshot(Id), 'The list, the version and the log row are as before.');
        CleanLines();
    end;

    [ModalPageHandler]
    procedure PreparedLinesDialog(var LinesPage: TestPage "Playbook Prepared Lines ori")
    var
        CancelPage: Boolean;
    begin
        LinesOpened += 1;
        CancelPage := LinesMode in ['cancel', 'cancelagain'];
        case LinesMode of
            '628hidden', '628shown':
                InspectC628Columns(LinesPage);
            'edit', 'cancel':
                EditThreeLines(LinesPage);
            'review':
                ReviewThreeLines(LinesPage);
            'back':
                SetLinesBack(LinesPage);
            'wrong':
                EnterWrongValues(LinesPage);
            'stale':
                AssertUpdated(Update(StaleRunId, 1, '[{"lineNo":"X3","accountNo":"7777"}]'), 2, 1);
            'staleedit':
                begin
                    AssertUpdated(Update(StaleRunId, 2, '[{"lineNo":"X3","accountNo":"7778"}]'), 3, 1);
                    LinesPage.First();
                    LinesPage.Column1.SetValue('9001');
                    LinesMode := 'reopened';
                end;
            'reopened':
                AssertNotice(LinesPage, '');
            'many':
                EditManyColumns(LinesPage);
            '654':
                Remove654(LinesPage);
            '654total':
                LargeTotal654(LinesPage);
            '654filter':
                Filter654(LinesPage);
            '654search':
                Search654(LinesPage);
            '654conflict':
                begin
                    LinesPage.First();
                    LinesPage.RemoveLines.Invoke();
                    AssertUpdated(Change654(StaleRunId, 1, '', '[2]'), 2, 0);
                    LinesMode := '654reopened';
                end;
            '654reopened':
                begin
                    AssertNotice(LinesPage, '');
                    Assert.IsTrue(LinesPage.LinesLeft.Value().StartsWith('3'), 'Both removals count.');
                    LinesPage.First();
                    Assert.AreNotEqual('', LinesPage.LineStatus.Value(), 'The removal from this page is on top.');
                    LinesPage.Next();
                    Assert.AreNotEqual('', LinesPage.LineStatus.Value(), 'The removal of the other user.');
                end;
            else
                ConflictStep(LinesPage);
        end;
        if CancelPage then
            LinesPage.Cancel().Invoke()
        else
            LinesPage.OK().Invoke();
    end;

    local procedure EditThreeLines(var LinesPage: TestPage "Playbook Prepared Lines ori")
    begin
        Assert.IsTrue(LinesPage.ShownColumns.Value().StartsWith('1–6 '), LinesPage.ShownColumns.Value());
        Assert.IsFalse(LinesPage.NextColumns.Enabled(), 'All properties fit.');
        Assert.IsFalse(LinesPage.LineKey.Editable(), 'The line key cannot be changed.');
        LinesPage.First();
        Assert.AreEqual('10000', LinesPage.LineKey.Value(), 'The line key.');
        Assert.AreEqual('accountNo', LinesPage.Column1.Caption(), 'The property name is the caption.');
        LinesPage.Column1.SetValue('9001');
        Assert.AreEqual('accountNo: 8110', LinesPage.OriginalValue.Value(), 'The original value of the changed cell.');
        LinesPage.Column4.SetValue(Format(7.25));
        LinesPage.Column6.SetValue('6110');
        AssertHasText(LinesPage.OriginalValue.Value(), 'extra: (empty)', 'extra: (autt)');
        LinesPage.Next();
        LinesPage.Column1.SetValue('9002');
        LinesPage.Column5.SetValue(Format(false));
        LinesPage.Column3.AssistEdit();
        Assert.AreEqual('description: Ink', LinesPage.OriginalValue.Value(), 'The original of the chosen cell.');
    end;

    local procedure ReviewThreeLines(var LinesPage: TestPage "Playbook Prepared Lines ori")
    begin
        LinesPage.First();
        Assert.AreEqual('9001', LinesPage.Column1.Value(), 'The changed value is shown.');
        Assert.IsTrue(LinesPage.OriginalValue.Value().Contains('accountNo: 8110'), 'The line lists the originals of what changed: ' + LinesPage.OriginalValue.Value());
        LinesPage.Last();
        Assert.AreEqual('', LinesPage.OriginalValue.Value(), 'Nothing changed in the last line.');
    end;

    local procedure SetLinesBack(var LinesPage: TestPage "Playbook Prepared Lines ori")
    begin
        LinesPage.First();
        LinesPage.Column1.SetValue('8110');
        LinesPage.Column4.SetValue(Format(2.5));
        LinesPage.Next();
        LinesPage.Column1.SetValue('8120');
        LinesPage.Column5.SetValue(Format(true));
    end;

    local procedure EnterWrongValues(var LinesPage: TestPage "Playbook Prepared Lines ori")
    begin
        LinesPage.First();
        asserterror LinesPage.Column4.SetValue('many');
        AssertHasText(GetLastErrorText(), 'must be a number', 'verður að vera tala');
        asserterror LinesPage.Column5.SetValue('perhaps');
        AssertHasText(GetLastErrorText(), 'true or false', 'true eða false');
        asserterror LinesPage.Column1.SetValue('[redacted]');
        AssertHasText(GetLastErrorText(), 'hidden value', 'hulið gildi');
        asserterror LinesPage.Column1.SetValue(PadStr('', 2049, 'A'));
        // A page cell is a text of at most 2,048 characters, so the platform refuses it before the list does.
        AssertHasText(GetLastErrorText(), '2048', '2048');
    end;

    local procedure EditManyColumns(var LinesPage: TestPage "Playbook Prepared Lines ori")
    begin
        Assert.IsTrue(LinesPage.ShownColumns.Value().StartsWith('1–10 '), LinesPage.ShownColumns.Value());
        Assert.IsFalse(LinesPage.PreviousColumns.Enabled(), 'There is nothing before the first set.');
        LinesPage.First();
        LinesPage.Column1.SetValue('first');
        LinesPage.NextColumns.Invoke();
        Assert.IsTrue(LinesPage.ShownColumns.Value().StartsWith('11–14 '), LinesPage.ShownColumns.Value());
        Assert.IsTrue(LinesPage.ShownColumns.Value().EndsWith(' 14'), LinesPage.ShownColumns.Value());
        Assert.IsFalse(LinesPage.NextColumns.Enabled(), 'This is the last set.');
        Assert.AreEqual('k', LinesPage.Column1.Value(), 'Column 1 now shows p11.');
        Assert.IsFalse(LinesPage.Column5.Editable(), 'An empty column cannot be edited.');
        LinesPage.Column4.SetValue('last');
        LinesPage.PreviousColumns.Invoke();
        Assert.AreEqual('first', LinesPage.Column1.Value(), 'The edit in the first set is kept.');
    end;

    local procedure ConfirmLinesOnPage(UseList: Boolean)
    var
        Log: Record "Playbook Step Log ori";
        Runs: TestPage "Playbook Instances ori";
        Id: Guid;
    begin
        BuildLines(ThreeLinesTok, Id);
        LinesMode := 'edit';
        if UseList then begin
            Runs.OpenView();
            Runs.GoToKey(Id);
            Runs.ConfirmRun.Invoke();
            Runs.Close();
        end else
            ConfirmOnCard(Id);
        RunWaitJob(Id);
        AssertLinesReachSteps(Id, '9001', '9002');
        Log.Get(Id, 20, 0);
        Assert.IsTrue(Log.GetRequestSent().Contains('"quantity":7.25'), 'A number typed on the page is a number.');
        Assert.IsTrue(Log.GetRequestSent().Contains('"extra":"6110"'), 'Where the original is missing, the page saves a text.');
        Log.Get(Id, 10, 0);
        Assert.AreEqual(2, ReadInteger(Log.GetResponseReceived(), 'version'), 'All edits are one update.');
        Assert.AreEqual(5, ReadArray(Log.GetResponseReceived(), 'changes').Count(), 'Every edit is in the log.');
    end;

    local procedure SetRunRole(var Lower: Codeunit "Library - Lower Permissions"; RoleId: Code[20])
    begin
        Lower.SetExactPermissionSet('BIFROST Full ori');
        Lower.AddPermissionSet('BIFROST API ori');
        Lower.AddPermissionSet(RoleId);
    end;

    local procedure AssertCannotChangeLines(Id: Guid)
    var
        Confirmation: Codeunit "Playbook Confirmation ori";
        Version: JsonToken;
        Changes: JsonToken;
        NewVersion: Integer;
        ChangedLines: Integer;
        Refusal: Text;
    begin
        Assert.IsFalse(Confirmation.CanOpenLines(Id), 'The action is off.');
        asserterror Confirmation.OpenLines(Id, 0DT);
        AssertHasText(GetLastErrorText(), 'no prepared lines that you can change', 'ekki með tilbúnar línur');
        Version.ReadFrom('2');
        Changes.ReadFrom('[{"lineNo":10000,"accountNo":"1"}]');
        Confirmation.SetVersion(Version);
        Assert.IsFalse(Confirmation.UpdateLines(Id, Changes, true, NewVersion, ChangedLines, Refusal), 'The update is refused.');
        AssertHasText(Refusal, 'Bifrost Confirm Prepared Runs', 'staðfesta tilbúnar keyrslur');
    end;

    local procedure BuildLines(LinesJson: Text; var Id: Guid)
    begin
        BuildList(LinesJson, '@_initial.lines', 'lineNo', PropertiesLbl, Id);
    end;

    /// <summary>Step 10 has the editable list, step 20 sends the lines and the original, step 30 iterates the lines, step 40 only has a start condition.</summary>
    local procedure BuildList(LinesJson: Text; ListPath: Text[250]; LineKey: Text[250]; PropertyNames: Text[2048]; var Id: Guid)
    begin
        BuildListSteps(ListPath, LineKey, PropertyNames);
        Id := StartLines(LinesJson);
    end;

    local procedure BuildListSteps(ListPath: Text[250]; LineKey: Text[250]; PropertyNames: Text[2048])
    begin
        CleanLines();
        LinesOpened := 0;
        Lib.CreatePlaybook(LCodeTok);
        AddEditStep(LCodeTok, 10, ListPath, LineKey, PropertyNames);
        Lib.AddStep(LCodeTok, 20, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.ConditionResponse", '{"lines":"@10.data","original":"@_initial.lines"}', 0, '', 0);
        Lib.AddStatusSuccessCondition(LCodeTok, 20);
        Lib.AddStep(LCodeTok, 30, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.ConditionResponse", '{"account":"@_current.accountNo","text":"Account @_current.accountNo."}', 10, 'data', 0);
        Lib.AddStatusSuccessCondition(LCodeTok, 30);
        Lib.AddStep(LCodeTok, 40, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.ConditionResponse", '{}', 0, '', 0);
        Lib.AddStatusSuccessCondition(LCodeTok, 40);
        Commit();
    end;

    local procedure StartLines(LinesJson: Text): Guid
    var
        Request: JsonObject;
    begin
        Request.ReadFrom('{"lines":' + LinesJson + '}');
        exit(StartPlaybook(LCodeTok, Request));
    end;

    local procedure AddEditStep(PlaybookCode: Code[20]; StepNo: Integer; ListPath: Text[250]; LineKey: Text[250]; PropertyNames: Text[2048])
    var
        Step: Record "Playbook Step ori";
    begin
        Lib.AddStep(PlaybookCode, StepNo, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.ConditionResponse", '', 0, '', 0);
        Step.Get(PlaybookCode, StepNo);
        Step.Validate("Step Kind", Step."Step Kind"::WaitForConfirmation);
        Step."Confirmation Title" := 'Invoice lines';
        Step."Editable List" := ListPath;
        Step."Line Key" := LineKey;
        Step."Editable Properties" := PropertyNames;
        Step.Modify();
    end;

    local procedure Update(Id: Guid; Version: Integer; LinesJson: Text): JsonObject
    begin
        exit(UpdateRaw(Id, Format(Version, 0, 9), LinesJson));
    end;

    local procedure UpdateRaw(Id: Guid; VersionJson: Text; LinesJson: Text): JsonObject
    var
        Request: JsonObject;
        Token: JsonToken;
    begin
        Request.Add('instanceId', Format(Id, 0, 4));
        if VersionJson <> '' then begin
            Token.ReadFrom(VersionJson);
            Request.Add('version', Token);
        end;
        if LinesJson <> '' then begin
            Token.ReadFrom(LinesJson);
            Request.Add('lines', Token);
        end;
        exit(CallInLanguage("Message Type ori"::"Orchestrator.Playbook.UpdateRun", Request, GlobalLanguage()));
    end;

    local procedure ResumeLines(Id: Guid; Decision: Text; VersionJson: Text): JsonObject
    begin
        exit(ResumeBoth(Id, Decision, VersionJson, ''));
    end;

    local procedure ResumeBoth(Id: Guid; VersionJson: Text; AnswerText: Text): JsonObject
    begin
        exit(ResumeBoth(Id, 'confirm', VersionJson, AnswerText));
    end;

    local procedure ResumeBoth(Id: Guid; Decision: Text; VersionJson: Text; AnswerText: Text): JsonObject
    var
        Request: JsonObject;
        Token: JsonToken;
    begin
        Request.Add('instanceId', Format(Id, 0, 4));
        Request.Add('decision', Decision);
        if VersionJson <> '' then begin
            Token.ReadFrom(VersionJson);
            Request.Add('version', Token);
        end;
        if AnswerText <> '' then begin
            Token.ReadFrom(AnswerText);
            Request.Add('answer', Token);
        end;
        exit(CallInLanguage("Message Type ori"::"Orchestrator.Playbook.Resume", Request, GlobalLanguage()));
    end;

    local procedure AssertUpdated(Response: JsonObject; Version: Integer; ChangedLines: Integer)
    begin
        Assert.AreEqual('Success', Response.GetText('status'), AsText(Response));
        Assert.AreEqual(Version, Response.GetInteger('version'), 'The version after the update.');
        Assert.AreEqual(ChangedLines, Response.GetInteger('changedLines'), 'The number of changed lines.');
    end;

    local procedure AssertVersionRefused(Id: Guid; VersionJson: Text; English: Text; Icelandic: Text)
    begin
        AssertUpdateRefused(Id, VersionJson, '[{"lineNo":20000,"accountNo":"1"}]', 'version', English, Icelandic);
    end;

    local procedure AssertLinesRefused(Id: Guid; LinesJson: Text; English: Text; Icelandic: Text)
    begin
        AssertUpdateRefused(Id, Format(VersionOf(Id), 0, 9), LinesJson, 'lines', English, Icelandic);
    end;

    local procedure AssertTypeRefused(Id: Guid; PropertyJson: Text; English: Text; Icelandic: Text)
    begin
        AssertLinesRefused(Id, '[{"lineNo":10000,' + PropertyJson + '}]', English, Icelandic);
    end;

    local procedure AssertRunRefused(Id: Guid; English: Text; Icelandic: Text)
    begin
        AssertUpdateRefused(Id, '1', '[{"lineNo":20000,"accountNo":"1"}]', 'instanceId', English, Icelandic);
    end;

    local procedure AssertUpdateRefused(Id: Guid; VersionJson: Text; LinesJson: Text; Parameter: Text; English: Text; Icelandic: Text)
    var
        Response: JsonObject;
        Before: Text;
    begin
        Before := Snapshot(Id);
        Response := UpdateRaw(Id, VersionJson, LinesJson);
        Assert.AreEqual('Error', Response.GetText('status'), 'Refused: ' + CopyStr(LinesJson, 1, 200));
        Assert.IsTrue(Response.GetText('error').Contains(Pick(GlobalLanguage(), English, Icelandic)) or
            ((GlobalLanguage() <> 1039) and Response.GetText('error').Contains(Icelandic)), English + ' -> ' + Response.GetText('error'));
        Assert.IsTrue(AsText(Response).Contains('"' + Parameter + '"'), 'The parameter is named: ' + AsText(Response));
        Assert.AreNotEqual('', Response.GetText('nextStep'), 'A refusal says what to do next.');
        Assert.AreEqual(Before, Snapshot(Id), 'Nothing changed: ' + CopyStr(LinesJson, 1, 200));
    end;

    local procedure AssertResumeRefused(Id: Guid; VersionJson: Text; English: Text; Icelandic: Text)
    var
        Response: JsonObject;
    begin
        Response := ResumeLines(Id, 'confirm', VersionJson);
        Assert.AreEqual('Error', Response.GetText('status'), 'Refused: ' + VersionJson);
        AssertHasText(Response.GetText('error'), English, Icelandic);
        Assert.IsTrue(AsText(Response).Contains('"version"'), 'The parameter is named: ' + AsText(Response));
        AssertStillWaiting(Id);
    end;

    /// <summary>The changed values reach a template, a list and a forEach step; the original list stays.</summary>
    local procedure AssertLinesReachSteps(Id: Guid; FirstAccount: Text; SecondAccount: Text)
    var
        Log: Record "Playbook Step Log ori";
        Line: JsonToken;
    begin
        Log.Get(Id, 20, 0);
        Assert.AreEqual(FirstAccount, FirstLine(Log.GetRequestSent(), 'lines').GetText('accountNo'), 'The first line.');
        ReadArray(Log.GetRequestSent(), 'lines').Get(1, Line);
        Assert.AreEqual(SecondAccount, Line.AsObject().GetText('accountNo'), 'The second line.');
        Assert.AreEqual('8110', FirstLine(Log.GetRequestSent(), 'original').GetText('accountNo'), 'The original list is unchanged.');
        Log.Reset();
        Log.SetRange("Instance ID", Id);
        Log.SetRange("Step No.", 30);
        Assert.AreEqual(3, Log.Count(), 'The forEach step runs once for each line.');
        Log.FindFirst();
        Assert.AreEqual(FirstAccount, ReadText(Log.GetRequestSent(), 'account'), 'The forEach step reads the changed line.');
        Assert.AreEqual('Account ' + FirstAccount + '.', ReadText(Log.GetRequestSent(), 'text'), 'Inside a longer text.');
    end;

    local procedure AssertListFails(LinesJson: Text; ListPath: Text[250]; LineKey: Text[250]; PropertyNames: Text[2048]; English: Text; Icelandic: Text)
    var
        Id: Guid;
    begin
        BuildList(LinesJson, ListPath, LineKey, PropertyNames, Id);
        AssertFailedBeforeWait(Id, English, Icelandic);
    end;

    local procedure SetEditSettings(ListPath: Text[250]; LineKey: Text[250]; PropertyNames: Text[2048])
    var
        Step: Record "Playbook Step ori";
    begin
        Step.Get(LCodeTok, 10);
        Step."Editable List" := ListPath;
        Step."Line Key" := LineKey;
        Step."Editable Properties" := PropertyNames;
        Step.Modify();
    end;

    local procedure AssertEditSetting(ListPath: Text[250]; LineKey: Text[250]; PropertyNames: Text[2048]; Code: Text; Severity: Text; StepNo: Integer; Expected: Text)
    var
        Verify: Codeunit "Playbook Verify ori";
        Findings: JsonArray;
    begin
        SetEditSettings(ListPath, LineKey, PropertyNames);
        Verify.GetFindings(LCodeTok, Findings);
        Assert.IsTrue(HasFindingWith(Findings, Code, Severity, StepNo), Code + ' ' + ListPath + ' ' + LineKey + ' ' + PropertyNames + ': ' + AsText(Findings));
        Assert.IsTrue(AsText(Findings).Contains(Expected), Expected + ': ' + AsText(Findings));
    end;

    local procedure AssertEditSettingOk(ListPath: Text[250]; LineKey: Text[250]; PropertyNames: Text[2048])
    begin
        SetEditSettings(ListPath, LineKey, PropertyNames);
        AssertNoEditableFinding();
    end;

    local procedure AssertNoEditableFinding()
    var
        Verify: Codeunit "Playbook Verify ori";
        Findings: JsonArray;
    begin
        Verify.GetFindings(LCodeTok, Findings);
        Assert.IsFalse(AsText(Findings).Contains('"Editable') or AsText(Findings).Contains('UnknownFieldReference') or AsText(Findings).Contains('StepReference'), AsText(Findings));
    end;

    /// <summary>Everything a refusal must leave as it was: the saved state, the version, the expiry, the status and the log row.</summary>
    local procedure Snapshot(Id: Guid) Result: Text
    var
        Instance: Record "Playbook Instance ori";
        Wait: Record "Playbook Wait ori";
        Log: Record "Playbook Step Log ori";
    begin
        Instance.Get(Id);
        Wait.Get(Id);
        Log.Get(Id, 10, 0);
        Wait.GetState().WriteTo(Result);
        Result += '|' + Format(Instance."List Version") + '|' + Format(Instance.Status.AsInteger()) + '|' + Format(Wait.Phase.AsInteger());
        Result += '|' + Format(Wait."Confirmation Expires At", 0, 9) + '|' + Format(Instance."Answered At", 0, 9);
        Result += '|' + Log.GetRequestSent() + '|' + Log.GetResponseReceived() + '|' + Format(Log.SystemId);
    end;

    local procedure VersionOf(Id: Guid): Integer
    var
        Instance: Record "Playbook Instance ori";
    begin
        Instance.Get(Id);
        exit(Instance."List Version");
    end;

    local procedure ExpiryOf(Id: Guid): DateTime
    var
        Wait: Record "Playbook Wait ori";
    begin
        Wait.Get(Id);
        exit(Wait."Confirmation Expires At");
    end;

    local procedure ManyLines(NumberOf: Integer; Account: Text) Result: Text
    var
        Lines: JsonArray;
        Line: JsonObject;
        Index: Integer;
    begin
        for Index := 1 to NumberOf do begin
            Clear(Line);
            Line.Add('lineNo', Index);
            Line.Add('accountNo', Account);
            Line.Add('dimensionCode', 'SALES');
            Line.Add('description', 'Line');
            Line.Add('amount', Index);
            Lines.Add(Line);
        end;
        Lines.WriteTo(Result);
    end;

    local procedure ManyChanges(NumberOf: Integer; Account: Text) Result: Text
    var
        Lines: JsonArray;
        Line: JsonObject;
        Index: Integer;
    begin
        for Index := 1 to NumberOf do begin
            Clear(Line);
            Line.Add('lineNo', Index);
            Line.Add('accountNo', Account);
            Lines.Add(Line);
        end;
        Lines.WriteTo(Result);
    end;

    local procedure ReadArray(JsonText: Text; PropertyName: Text): JsonArray
    var
        Content: JsonObject;
    begin
        Content.ReadFrom(JsonText);
        exit(Content.GetArray(PropertyName));
    end;

    local procedure ReadInteger(JsonText: Text; PropertyName: Text): Integer
    var
        Content: JsonObject;
    begin
        Content.ReadFrom(JsonText);
        exit(Content.GetInteger(PropertyName));
    end;

    local procedure FirstLine(JsonText: Text; PropertyName: Text): JsonObject
    var
        Line: JsonToken;
    begin
        ReadArray(JsonText, PropertyName).Get(0, Line);
        exit(Line.AsObject());
    end;

    local procedure AsText(Content: JsonObject) Result: Text
    begin
        Content.WriteTo(Result);
    end;

    local procedure AsText(Content: JsonArray) Result: Text
    begin
        Content.WriteTo(Result);
    end;

    // ---- #654: remove lines and edit allowed columns in a staged file ----

    /// <summary>AC1 and rule 8: remove two of five lines and change one value; the next step reads a new file.</summary>
    [Test]
    procedure L654_AC1_StagedFileFullRun()
    var
        Log: Record "Playbook Step Log ori";
        Response: JsonObject;
        Editable: JsonObject;
        Total: JsonToken;
        Root: JsonObject;
        Line: JsonToken;
        FileId: Guid;
        NewId: Guid;
        Id: Guid;
        FileText: Text;
    begin
        BuildFileRun(FileId, Id);
        Assert.IsFalse(StagingExists(FileId), 'The file is held with the run.');
        Editable := GetRun(Id).GetObject('editable');
        Assert.IsTrue(Editable.GetBoolean('mayRemove'), 'Lines may be removed.');
        Assert.AreEqual(2, Editable.GetArray('shown').Count(), 'The shown properties.');
        Assert.AreEqual(5, Editable.GetInteger('remaining'), 'All lines are left.');
        Assert.AreEqual(2, Editable.GetArray('totals').Count(), 'One total per currency.');

        Response := Change654(Id, 1, '[{"lineNo":1,"amount":15.5}]', '[2,4]');
        AssertUpdated(Response, 2, 1);
        Assert.AreEqual(2, Response.GetInteger('removedLines'), 'Removed lines.');
        Assert.AreEqual(3, Response.GetInteger('remaining'), 'Lines left.');
        Editable := GetRun(Id).GetObject('editable');
        Assert.AreEqual(5, Editable.GetArray('lines').Count(), 'A removed line is still returned.');
        Assert.AreEqual(2, Editable.GetArray('removed').Count(), 'The removed lines are marked outside the line.');
        Editable.GetArray('totals').Get(0, Total);
        Assert.AreEqual('ISK', Total.AsObject().GetText('by'), 'The first group.');
        Assert.AreEqual(15.5 + 30 + 60, Total.AsObject().GetDecimal('total'), 'The total follows removal and change.');

        Assert.AreEqual('Success', ResumeLines(Id, 'confirm', '2').GetText('status'), 'Confirmed.');
        Log.Get(Id, 20, 0);
        Assert.AreEqual(3, ReadArray(Log.GetRequestSent(), 'left').Count(), 'The lines that are left.');
        Assert.AreEqual(2, ReadArray(Log.GetRequestSent(), 'out').Count(), 'The removed lines.');
        Evaluate(NewId, ReadText(Log.GetRequestSent(), 'file'));
        Assert.AreNotEqual(FileId, NewId, 'A new file.');
        FileText := ReadStaged(NewId);
        Root.ReadFrom(FileText);
        Assert.AreEqual(5, Root.GetInteger('rowCount'), 'A count elsewhere is not recalculated.');
        Assert.AreEqual('Þórður 0.1', Root.GetText('note'), 'Other values stay.');
        Assert.AreEqual(3, Root.GetArray('rows').Count(), 'Three lines.');
        Root.GetArray('rows').Get(0, Line);
        Assert.AreEqual(15.5, Line.AsObject().GetDecimal('amount'), 'The change is in place.');
        Root.GetArray('rows').Get(1, Line);
        Assert.AreEqual(3, Line.AsObject().GetInteger('lineNo'), 'The order stays.');
        Root.GetArray('rows').Get(2, Line);
        Assert.AreEqual(5, Line.AsObject().GetInteger('lineNo'), 'The last line.');
        CleanLines();
    end;

    /// <summary>AC3: a confirmation without a change, or with everything put back, gives the same bytes.</summary>
    [Test]
    procedure L654_AC3_UnchangedFileKeepsItsBytes()
    var
        Log: Record "Playbook Step Log ori";
        FileId: Guid;
        NewId: Guid;
        Id: Guid;
    begin
        BuildFileRun(FileId, Id);
        AssertUpdated(Change654(Id, 1, '', '[3]'), 2, 0);
        AssertUpdated(Change654(Id, 2, '', '[]'), 3, 0);
        Assert.AreEqual('Success', ResumeLines(Id, 'confirm', '3').GetText('status'), 'Confirmed.');
        Log.Get(Id, 20, 0);
        Evaluate(NewId, ReadText(Log.GetRequestSent(), 'file'));
        Assert.AreEqual(PaymentFile(), ReadStaged(NewId), 'Byte for byte the same.');
        CleanLines();
    end;

    /// <summary>AC4: every refused removal leaves the run as it was, in both languages.</summary>
    [Test]
    procedure L654_AC4_RemovalRefusals()
    var
        Response: JsonObject;
        FileId: Guid;
        Id: Guid;
        LanguageId: Integer;
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        foreach LanguageId in GetLanguages() do begin
            GlobalLanguage(LanguageId);
            BuildFileRun(FileId, Id);
            AssertRemovalRefused(Id, '', '[99]', 'to remove', 'til að fjarlægja');
            AssertRemovalRefused(Id, '', '[1,"1"]', 'more than once', 'oftar en einu sinni');
            AssertRemovalRefused(Id, '', 'null', 'list of line keys', 'listi af línulyklum');
            AssertRemovalRefused(Id, '', '[true]', 'in remove is not', 'í remove er ekki');
            AssertRemovalRefused(Id, '', '', 'lines, remove or both', 'lines, remove eða hvort tveggja');
            AssertRemovalRefused(Id, '[{"lineNo":2,"amount":1}]', '[2]', 'is removed', 'er fjarlægð');
            AssertRemovalRefused(Id, '[{"lineNo":2,"name":"x"}]', '', 'may not be changed', 'Ekki má breyta');
            AssertRemovalRefused(Id, '[{"lineNo":6,"amount":1}]', '', 'cannot be added', 'Ekki er hægt að bæta');

            AssertUpdated(Change654(Id, 1, '', '[1,2,3,4,5]'), 2, 0);
            Response := ResumeLines(Id, 'confirm', '2');
            Assert.AreEqual('Error', Response.GetText('status'), 'Nothing left to confirm.');
            AssertHasText(Response.GetText('error'), 'Every line is removed', 'Allar línur eru fjarlægðar');
            AssertStillWaiting(Id);
            Assert.AreEqual('Success', ResumeLines(Id, 'reject', '').GetText('status'), 'Reject works as before.');

            // A step that does not allow removal refuses remove, also an empty one.
            BuildLines(ThreeLinesTok, Id);
            AssertRemovalRefused(Id, '', '[]', 'does not allow lines to be removed', 'leyfir ekki að línur séu fjarlægðar');
        end;
        GlobalLanguage(PreviousLanguage);
        CleanLines();
    end;

    /// <summary>AC5: the same for a list in the workspace; an edit of a removed line is kept and back when it is put back.</summary>
    [Test]
    procedure L654_AC5_WorkspaceListRemoval()
    var
        Log: Record "Playbook Step Log ori";
        Id: Guid;
    begin
        BuildListSteps('@_initial.lines', 'lineNo', 'accountNo');
        SetRemovable(10);
        Commit();
        Id := StartLines(ThreeLinesTok);
        AssertUpdated(Change654(Id, 1, '[{"lineNo":20000,"accountNo":"9002"}]', ''), 2, 1);
        AssertUpdated(Change654(Id, 2, '', '[20000]'), 3, 0);
        AssertRemovalRefused(Id, '[{"lineNo":20000,"accountNo":"1"}]', '', 'is removed', 'er fjarlægð');
        // Put back and change in one request.
        AssertUpdated(Change654(Id, 3, '[{"lineNo":20000,"accountNo":"9003"}]', '["X3"]'), 4, 1);
        Assert.AreEqual('Success', ResumeLines(Id, 'confirm', '4').GetText('status'), 'Confirmed.');
        Log.Get(Id, 20, 0);
        Assert.AreEqual(2, ReadArray(Log.GetRequestSent(), 'lines').Count(), 'The lines that are left.');
        Assert.AreEqual(3, ReadArray(Log.GetRequestSent(), 'original').Count(), 'The original list is unchanged.');
        Log.Get(Id, 10, 0);
        Assert.IsTrue(Log.GetResponseReceived().Contains('"putBack"'), 'The log says who put back what.');
        CleanLines();
    end;

    /// <summary>AC2: remove and put back on the page, with the totals after each step.</summary>
    [Test]
    [HandlerFunctions('PreparedLinesDialog')]
    procedure L654_AC2_RemoveOnThePage()
    var
        Card: TestPage "Playbook Instance Card ori";
        FileId: Guid;
        Id: Guid;
        LanguageId: Integer;
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        foreach LanguageId in GetLanguages() do begin
            GlobalLanguage(LanguageId);
            BuildFileRun(FileId, Id);
            LinesMode := '654';
            Card.OpenView();
            Card.GoToKey(Id);
            Card.PreparedLines.Invoke();
            Card.Close();
            Assert.AreEqual(1, GetRun(Id).GetObject('editable').GetInteger('removedCount'), 'OK saved the removal.');
        end;
        GlobalLanguage(PreviousLanguage);
        CleanLines();
    end;

    local procedure Remove654(var LinesPage: TestPage "Playbook Prepared Lines ori")
    begin
        LinesPage.First();
        Assert.AreEqual('Anna', LinesPage.Column1.Value(), 'Shown properties come first.');
        Assert.IsFalse(LinesPage.Column1.Editable(), 'A shown property is locked.');
        Assert.IsTrue(LinesPage.Column3.Editable(), 'An editable property.');
        Assert.IsTrue(LinesPage.LinesLeft.Value().StartsWith('5'), 'Five left.');
        LinesPage.RemoveLines.Invoke();
        Assert.IsTrue(LinesPage.LinesLeft.Value().StartsWith('4'), 'Four left.');
        Assert.IsTrue(LinesPage.Totals.Value().Contains(Format(90)), 'The ISK total without line 1.');
        Assert.AreNotEqual('', LinesPage.LineStatus.Value(), 'Marked as removed.');
        LinesPage.PutBackLines.Invoke();
        Assert.IsTrue(LinesPage.LinesLeft.Value().StartsWith('5'), 'Five left again.');
        Assert.IsTrue(LinesPage.Totals.Value().Contains(Format(100)), 'The ISK total with line 1.');
        LinesPage.RemoveLines.Invoke();
    end;

    /// <summary>A name on no line or a total over a text fails the step before it waits; Verify reports wrong settings.</summary>
    [Test]
    procedure L654_SettingsThatCannotBeUsedFailBeforeTheWait()
    var
        Id: Guid;
    begin
        BuildListSteps('@_initial.lines', 'lineNo', 'accountNo');
        SetSettings(10, 'amout', '', '');
        Commit();
        Id := StartLines(ThreeLinesTok);
        AssertFailedBeforeWait(Id, 'on no line of the list', 'ekki í neinni línu');

        BuildListSteps('@_initial.lines', 'lineNo', 'accountNo');
        SetSettings(10, '', 'description', '');
        Commit();
        Id := StartLines(ThreeLinesTok);
        AssertFailedBeforeWait(Id, 'not a number', 'ekki tala');

        BuildListSteps('@_initial.lines', 'lineNo', 'accountNo');
        SetSettings(10, 'accountNo', '', '');
        Commit();
        AssertSettingsFinding();
        BuildListSteps('@_initial.lines', 'lineNo', 'accountNo');
        SetSettings(10, '', '', 'dimensionCode');
        Commit();
        AssertSettingsFinding();
        CleanLines();
    end;

    /// <summary>Ruling 6: what a changed file holds for numbers, dates, letters, null and nested values.</summary>
    [Test]
    procedure L654_Rule6_ValuesInAChangedFile()
    var
        Log: Record "Playbook Step Log ori";
        FileId: Guid;
        NewId: Guid;
        Id: Guid;
        FileText: Text;
    begin
        BuildFileRunWith('{"rows":[{"lineNo":1,"name":"A","currency":"ISK","amount":1},{"lineNo":2,"name":"Þórður æ","currency":"ISK","amount":1500.00,' +
            '"small":0.1,"whole":999999999999999,"long":1234567890.1234567891,"date":"2027-01-31","none":null,"nested":{"a":[1,{"b":"c"}]}}]}', FileId, Id);
        AssertUpdated(Change654(Id, 1, '', '[1]'), 2, 0);
        Assert.AreEqual('Success', ResumeLines(Id, 'confirm', '2').GetText('status'), 'Confirmed.');
        Log.Get(Id, 20, 0);
        Evaluate(NewId, ReadText(Log.GetRequestSent(), 'file'));
        FileText := ReadStaged(NewId);
        Assert.IsTrue(FileText.Contains('"name":"Þórður æ"'), FileText);
        Assert.IsTrue(FileText.Contains('"whole":999999999999999'), FileText);
        Assert.IsTrue(FileText.Contains('"small":0.1'), FileText);
        Assert.IsTrue(FileText.Contains('"date":"2027-01-31"'), FileText);
        Assert.IsTrue(FileText.Contains('"none":null'), FileText);
        Assert.IsTrue(FileText.Contains('"nested":{"a":[1,{"b":"c"}]}'), FileText);
        Assert.IsTrue(FileText.Contains('"long":1234567890.1234567,'), 'A number with more than 15 significant digits loses digits: ' + FileText);
        Assert.IsTrue(FileText.Contains('"amount":1500.0,'), 'How a number is written may differ: ' + FileText);
        CleanLines();
    end;

    /// <summary>Ruling 1: many removed lines are read in pages, and removed covers the returned lines only.</summary>
    [Test]
    procedure L654_Ruling1_ManyRemovedLinesArePaged()
    var
        Request: JsonObject;
        Editable: JsonObject;
        Remove: JsonArray;
        Id: Guid;
        Index: Integer;
    begin
        BuildListSteps('@_initial.lines', 'lineNo', 'accountNo');
        SetRemovable(10);
        Commit();
        Id := StartLines(ManyLines(5001, '8110'));
        for Index := 1 to 5000 do
            Remove.Add(Index);
        AssertUpdated(Change654(Id, 1, '', AsText(Remove)), 2, 0);
        Request.Add('instanceId', Format(Id, 0, 4));
        Request.Add('skip', 4000);
        Request.Add('take', 1000);
        Editable := CallGet(Request).GetObject('editable');
        Assert.AreEqual(1000, Editable.GetArray('removed').Count(), 'The removed lines of this page only.');
        Assert.AreEqual(5000, Editable.GetInteger('removedCount'), 'All removed lines.');
        Assert.AreEqual(1, Editable.GetInteger('remaining'), 'One line is left.');
        CleanLines();
    end;

    /// <summary>AC9: a run saved before #654, with the whole original list, is updated and confirmed as before.</summary>
    [Test]
    procedure L654_AC9_RunSavedBeforeTheUpgrade()
    var
        Wait: Record "Playbook Wait ori";
        State: JsonObject;
        Editable: JsonObject;
        PropertyName: Text;
        Id: Guid;
    begin
        BuildLines(ThreeLinesTok, Id);
        Wait.Get(Id);
        State := Wait.GetState();
        Editable := State.GetObject('editable');
        Editable.Add('original', Editable.GetArray('lines').Clone());
        foreach PropertyName in 'originals,removed,removals,mayRemove,shown,totalProperty,totalBy'.Split(',') do
            Editable.Remove(PropertyName);
        State.Replace('editable', Editable);
        SaveWaitState(Wait, State);
        Assert.AreEqual(0, GetRun(Id).GetObject('editable').GetInteger('removedCount'), 'Nothing removed.');
        AssertRemovalRefused(Id, '', '[]', 'does not allow lines to be removed', 'leyfir ekki að línur séu fjarlægðar');
        AssertUpdated(Update(Id, 1, '[{"lineNo":10000,"accountNo":"9001"}]'), 2, 1);
        Assert.AreEqual(1, GetRun(Id).GetObject('editable').GetArray('changes').Count(), 'The change against the saved original.');
        Assert.AreEqual('Success', ResumeLines(Id, 'confirm', '2').GetText('status'), 'Confirmed.');
        AssertLinesReachSteps(Id, '9001', '8120');
        CleanLines();
    end;

    /// <summary>Ruling 1: a page above 1 MB is refused and read with a smaller take; one line above it names its position.</summary>
    [Test]
    procedure L654_Ruling1_AnswerAboveOneMegabyte()
    var
        Request: JsonObject;
        Response: JsonObject;
        Id: Guid;
    begin
        BuildLines('[{"lineNo":1,"text":"' + PadStr('', 1100000, 'A') + '"},{"lineNo":2,"text":"b"}]', Id);
        Request.Add('instanceId', Format(Id, 0, 4));
        Request.Add('take', 2);
        Response := CallGet(Request);
        Assert.AreEqual('Error', Response.GetText('status'), 'Refused for its size.');
        Request.Replace('take', 1);
        Response := CallGet(Request);
        AssertHasText(Response.GetText('error'), 'Line 1 of the list does not fit', 'Lína 1 í listanum rúmast ekki');
        Request.Add('skip', 1);
        Assert.AreEqual('Success', CallGet(Request).GetText('status'), 'The next line is read alone.');
        AssertStillWaiting(Id);
        CleanLines();
    end;

    /// <summary>Ruling 1: when the workspace makes the answer too large, the refusal says how to read the line.</summary>
    [Test]
    procedure L654_Ruling1_WorkspaceMakesTheAnswerTooLarge()
    var
        Request: JsonObject;
        Response: JsonObject;
        Include: JsonArray;
        Id: Guid;
    begin
        BuildLines('[{"lineNo":1,"text":"' + PadStr('', 600000, 'A') + '"},{"lineNo":2,"text":"b"}]', Id);
        Request.Add('instanceId', Format(Id, 0, 4));
        Request.Add('take', 1);
        Response := CallGet(Request);
        Assert.AreEqual('Error', Response.GetText('status'), 'The line and the workspace do not fit together.');
        AssertHasText(Response.GetText('error'), 'the lines fit without the workspace', 'línurnar rúmast án vinnusvæðisins');
        Assert.AreEqual('include', Response.GetText('parameter'), 'The parameter that helps.');
        Request.Replace('take', 2);
        AssertHasText(CallGet(Request).GetText('error'), 'the lines fit without the workspace', 'línurnar rúmast án vinnusvæðisins');
        Include.Add('editable');
        Request.Add('include', Include);
        Response := CallGet(Request);
        Assert.AreEqual('Success', Response.GetText('status'), 'The advice works.');
        Assert.AreEqual(2, Response.GetObject('editable').GetInteger('returned'), 'Both lines are returned.');
        AssertStillWaiting(Id);
        CleanLines();
    end;

    /// <summary>Ruling 8288147097: 10,000 small lines remain readable when the complete grouped totals exceed 1 MB.</summary>
    [Test]
    procedure L654_TotalsPagingKeepsEveryGroupReachable()
    var
        Request: JsonObject;
        Editable: JsonObject;
        Include: JsonArray;
        Id: Guid;
    begin
        BuildListSteps('@_initial.lines', 'lineNo', 'description');
        SetRemovable(10);
        SetSettings(10, '', 'amount', 'group');
        Commit();
        Id := StartLines(GroupedLines654(10000));
        Include.Add('editable');
        Request.Add('instanceId', Format(Id, 0, 4));
        Request.Add('include', Include);
        Request.Add('take', 0);
        Editable := CallGet(Request).GetObject('editable');
        AssertTotalsOmitted654(Editable, 10000);
        Assert.AreEqual(0, Editable.GetInteger('returned'), 'No lines requested.');
        Request.Replace('take', 1);
        Editable := CallGet(Request).GetObject('editable');
        AssertTotalsOmitted654(Editable, 10000);
        Assert.AreEqual(1, Editable.GetInteger('returned'), 'One small line is reachable.');
        Request.Add('skip', 9999);
        Editable := CallGet(Request).GetObject('editable');
        AssertTotalsOmitted654(Editable, 10000);
        Assert.AreEqual(10000, FirstLine(AsText(Editable), 'lines').GetInteger('lineNo'), 'The last line is reachable.');
        AssertTotalPages654(Id, 10000, 1);
        AssertUpdated(Change654(Id, 1, '', '[1,5000,10000]'), 2, 0);
        Editable := CallGet(Request).GetObject('editable');
        AssertTotalsOmitted654(Editable, 9997);
        Assert.AreEqual(3, Editable.GetInteger('removedCount'), 'Removed lines stay in the line pages.');
        AssertTotalPages654(Id, 9997, 2);
        AssertStillWaiting(Id);
        CleanLines();
    end;

    local procedure GroupedLines654(Count: Integer): Text
    var
        Lines: JsonArray;
        Line: JsonObject;
        Position: Integer;
    begin
        for Position := 1 to Count do begin
            Clear(Line);
            Line.Add('lineNo', Position);
            Line.Add('amount', 1);
            Line.Add('group', PadStr('', 100 - StrLen(Format(Position, 0, 9)), '0') + Format(Position, 0, 9));
            Lines.Add(Line);
        end;
        exit(AsText(Lines));
    end;

    local procedure AssertTotalsOmitted654(Editable: JsonObject; ExpectedCount: Integer)
    begin
        Assert.AreEqual(ExpectedCount, Editable.GetInteger('totalsCount'), 'Every remaining group is counted.');
        Assert.IsFalse(Editable.Contains('totals'), 'No partial totals are returned.');
        AssertHasText(Editable.GetText('nextStep'), 'Read them with include ["totals"]', 'Lestu þær með include ["totals"]');
    end;

    local procedure AssertTotalPages654(Id: Guid; ExpectedCount: Integer; ExpectedVersion: Integer)
    var
        Seen: Dictionary of [Text, Boolean];
        Page: JsonObject;
        Group: JsonToken;
        Offset: Integer;
        Sum: Decimal;
    begin
        Offset := 0;
        repeat
            Page := ReadTotals654(Id, Offset, 1000);
            Assert.AreEqual(ExpectedVersion, Page.GetInteger('version'), 'All pages use the same saved list.');
            Assert.AreEqual(ExpectedCount, Page.GetInteger('total'), 'All remaining groups.');
            Assert.AreEqual(Offset, Page.GetInteger('skip'), 'Group offset.');
            Assert.AreEqual(1000, Page.GetInteger('take'), 'Requested page size.');
            Assert.AreEqual(Page.GetArray('groups').Count(), Page.GetInteger('returned'), 'Returned count.');
            Assert.IsTrue(Page.GetInteger('returned') > 0, 'Every group can be reached.');
            foreach Group in Page.GetArray('groups') do begin
                Assert.IsFalse(Seen.ContainsKey(Group.AsObject().GetText('by')), 'No group is repeated.');
                Seen.Add(Group.AsObject().GetText('by'), true);
                Sum += Group.AsObject().GetDecimal('total');
            end;
            Offset += Page.GetInteger('returned');
        until Offset >= ExpectedCount;
        Assert.AreEqual(ExpectedCount, Seen.Count(), 'Every distinct group was returned.');
        Assert.AreEqual(ExpectedCount, Sum, 'Every remaining amount is counted once.');
        Assert.AreEqual(0, ReadTotals654(Id, ExpectedCount + 1, 1000).GetInteger('returned'), 'Past the end.');
        Assert.AreEqual(0, ReadTotals654(Id, 0, 0).GetInteger('returned'), 'take zero.');
    end;

    local procedure ReadTotals654(Id: Guid; Skip: Integer; Take: Integer): JsonObject
    var
        Request: JsonObject;
        Response: JsonObject;
        Include: JsonArray;
    begin
        Include.Add('totals');
        Request.Add('instanceId', Format(Id, 0, 4));
        Request.Add('include', Include);
        Request.Add('skip', Skip);
        Request.Add('take', Take);
        Response := CallGet(Request);
        Assert.AreEqual('Success', Response.GetText('status'), AsText(Response));
        Assert.IsTrue(StrLen(AsText(Response)) <= 1048576, 'The whole group page fits.');
        Assert.IsFalse(Response.Contains('editable'), 'Totals page independently of lines.');
        exit(Response.GetObject('totals'));
    end;

    /// <summary>Complete small totals and long labels: do not merge equal prefixes, and mask before cutting.</summary>
    [Test]
    procedure L654_TotalsCutAfterMaskingAndKeepPositions()
    var
        Editable: JsonObject;
        Page: JsonObject;
        Line: JsonObject;
        Request: JsonObject;
        Group: JsonToken;
        Include: JsonArray;
        Id: Guid;
        Index: Integer;
        Prefix: Text;
    begin
        BuildListSteps('@_initial.lines', 'lineNo', 'description');
        SetRemovable(10);
        SetSettings(10, '', 'amount', 'group');
        Commit();
        Prefix := PadStr('', 250, 'X');
        Id := StartLines('[{"lineNo":1,"amount":1,"group":"' + Prefix + 'A"},' +
            '{"lineNo":2,"amount":2,"group":"' + Prefix + 'B"},' +
            '{"lineNo":3,"amount":4,"group":{"password":"synthetic-hidden-marker","padding":"' + Prefix + '"}},' +
            '{"lineNo":4,"amount":8,"group":"' + Prefix + 'A"},' +
            '{"lineNo":5,"amount":16,"group":"' + Prefix + '"}]');
        Editable := GetRun(Id).GetObject('editable');
        Assert.AreEqual(4, Editable.GetInteger('totalsCount'), 'Full labels, not their equal prefixes, define groups.');
        Assert.AreEqual(4, Editable.GetArray('totals').Count(), 'Small totals are complete.');
        Assert.IsFalse(Editable.Contains('nextStep'), 'No omission advice for complete totals.');
        Page := ReadTotals654(Id, 0, 1000);
        Assert.AreEqual(AsText(Editable.GetArray('totals')), AsText(Page.GetArray('groups')), 'Both representations use identical labels and sums.');
        Assert.IsFalse(AsText(Page).Contains('synthetic-hidden-marker'), 'Nested secrets are masked before cutting.');
        Include.Add('editable');
        Request.Add('instanceId', Format(Id, 0, 4));
        Request.Add('include', Include);
        Request.Add('take', 1);
        Request.Add('skip', 0);
        for Index := 0 to 2 do begin
            Page.GetArray('groups').Get(Index, Group);
            Assert.IsTrue(Group.AsObject().GetBoolean('byCut'), 'Only the first 250 masked characters.');
            Assert.AreEqual(250, StrLen(Group.AsObject().GetText('by')), 'Cut at 250.');
            Assert.AreEqual(Index, Group.AsObject().GetInteger('linePosition'), 'First remaining line, from zero.');
            Request.Replace('skip', Group.AsObject().GetInteger('linePosition'));
            Line := FirstLine(AsText(CallGet(Request).GetObject('editable')), 'lines');
            Assert.AreEqual(Index + 1, Line.GetInteger('lineNo'), 'The full value can be retrieved from the indicated line.');
        end;
        Page.GetArray('groups').Get(0, Group);
        Assert.AreEqual(9, Group.AsObject().GetDecimal('total'), 'A group spans all remaining lines.');
        Page.GetArray('groups').Get(2, Group);
        Assert.AreEqual(CopyStr(AsText(Line.GetObject('group')), 1, 250), Group.AsObject().GetText('by'), 'Cut the complete masked value read from its line.');
        Page.GetArray('groups').Get(3, Group);
        Assert.IsFalse(Group.AsObject().Contains('byCut'), 'Exactly 250 characters are complete.');
        Assert.IsFalse(Group.AsObject().Contains('linePosition'), 'Only cut entries carry a line position.');
        AssertUpdated(Change654(Id, 1, '', '[1]'), 2, 0);
        Page := ReadTotals654(Id, 0, 1000);
        Page.GetArray('groups').Get(2, Group);
        Assert.AreEqual(3, Group.AsObject().GetInteger('linePosition'), 'After removal the first remaining A is at position 3.');
        Assert.AreEqual(8, Group.AsObject().GetDecimal('total'), 'The removed amount is excluded.');
        CleanLines();
    end;

    /// <summary>Totals are exclusive, use the ordinary page bounds and are absent for steps without editable lists.</summary>
    [Test]
    procedure L654_TotalsParametersAndEmptyCases()
    var
        Request: JsonObject;
        Response: JsonObject;
        Include: JsonArray;
        Id: Guid;
        Choice: Text;
        Choices: Text;
    begin
        BuildLines('[{"lineNo":1,"text":"one"}]', Id);
        Assert.AreEqual(0, GetRun(Id).GetObject('editable').GetInteger('totalsCount'), 'No summed property.');
        Assert.AreEqual(0, ReadTotals654(Id, 0, 100).GetInteger('total'), 'No groups without Total Property.');
        Include.Add('totals');
        Request.Add('instanceId', Format(Id, 0, 4));
        Request.Add('include', Include);
        Response := CallGet(Request);
        Assert.AreEqual(100, Response.GetObject('totals').GetInteger('take'), 'Default take is 100.');
        Choices := 'editable,workspace,files,stepLog,totals';
        foreach Choice in Choices.Split(',') do begin
            Clear(Include);
            Include.Add('totals');
            Include.Add(Choice);
            Request.Replace('include', Include);
            AssertTotalsRefusal654(Request, 'include', 'include totals must be used alone', 'include totals verður að vera eitt og sér');
        end;
        Clear(Include);
        Include.Add('totals');
        Request.Replace('include', Include);
        Request.Add('stagingId', Format(CreateGuid(), 0, 4));
        AssertTotalsRefusal654(Request, 'include', 'without stagingId', 'án stagingId');
        Request.Remove('stagingId');
        Request.Add('stepNo', 10);
        AssertTotalsRefusal654(Request, 'stepNo', 'stepNo only with include stepLog', 'stepNo aðeins með include stepLog');
        Request.Remove('stepNo');
        Request.Add('take', 1001);
        AssertTotalsRefusal654(Request, 'skip/take', 'take', 'take');
        Request.Replace('take', -1);
        AssertTotalsRefusal654(Request, 'skip/take', 'take', 'take');
        Request.Replace('take', 1);
        Request.Add('skip', -1);
        AssertTotalsRefusal654(Request, 'skip/take', 'skip', 'skip');
        Request.Remove('skip');
        AssertAccepted(Id, 'reject', '');
        Assert.IsFalse(CallGet(Request).Contains('totals'), 'A run that does not wait has no totals object.');
        CleanLines();
        Build('', '', false, Id);
        Request.Replace('instanceId', Format(Id, 0, 4));
        Assert.IsFalse(CallGet(Request).Contains('totals'), 'A waiting step without an editable list has no totals object.');
        Lib.Cleanup(CodeTok);
    end;

    local procedure AssertTotalsRefusal654(Request: JsonObject; Parameter: Text; English: Text; Icelandic: Text)
    var
        Response: JsonObject;
    begin
        Response := CallGet(Request);
        Assert.AreEqual('Error', Response.GetText('status'), AsText(Response));
        Assert.AreEqual(Parameter, Response.GetText('parameter'), 'The invalid parameter.');
        AssertHasText(Response.GetText('error'), English, Icelandic);
        Assert.AreNotEqual('', Response.GetText('nextStep'), 'The refusal has a next step.');
    end;

    /// <summary>Totals are omitted before size checks also when skip/take page staged rows or a step log.</summary>
    [Test]
    procedure L654_TotalsOmittedWhilePagingOtherContent()
    var
        Request: JsonObject;
        Response: JsonObject;
        Include: JsonArray;
        FileId: Guid;
        Id: Guid;
        Content: Text;
    begin
        Content := GroupedLines654(10000).Replace('"group":', '"currency":').Replace('"amount":', '"name":"Synthetic","amount":');
        BuildFileRunWith('{"rows":' + Content + '}', FileId, Id);
        Request.Add('instanceId', Format(Id, 0, 4));
        Request.Add('stagingId', Format(FileId, 0, 4));
        Request.Add('take', 0);
        Response := CallGet(Request);
        Assert.AreEqual('Success', Response.GetText('status'), AsText(Response));
        AssertTotalsOmitted654(Response.GetObject('editable'), 10000);
        Assert.AreEqual(0, Response.GetArray('rows').Count(), 'take pages the staged rows.');
        Assert.IsFalse(Response.GetObject('editable').Contains('lines'), 'No editable lines on a staged-row page.');
        Request.Remove('stagingId');
        Include.Add('editable');
        Include.Add('stepLog');
        Request.Add('include', Include);
        Request.Add('stepNo', 10);
        Response := CallGet(Request);
        Assert.AreEqual('Success', Response.GetText('status'), AsText(Response));
        AssertTotalsOmitted654(Response.GetObject('editable'), 10000);
        Assert.AreEqual(0, Response.GetObject('stepLog').GetInteger('returned'), 'take pages the step log.');
        Assert.IsFalse(Response.GetObject('editable').Contains('lines'), 'No editable lines on a log page.');
        CleanLines();
    end;

    /// <summary>One oversized group value still has a reachable total, and empty/ungrouped lists use ordinary sums.</summary>
    [Test]
    procedure L654_TotalsSingleLargeValueAndUngrouped()
    var
        Request: JsonObject;
        Page: JsonObject;
        Group: JsonToken;
        Include: JsonArray;
        Id: Guid;
    begin
        BuildListSteps('@_initial.lines', 'lineNo', 'description');
        SetSettings(10, '', 'amount', 'group');
        Commit();
        Id := StartLines('[{"lineNo":1,"amount":3,"group":"' + PadStr('', 1100000, 'X') + '"}]');
        Page := ReadTotals654(Id, 0, 1);
        Assert.AreEqual(1, Page.GetInteger('returned'), 'A single cut group always fits.');
        Page.GetArray('groups').Get(0, Group);
        Assert.AreEqual(250, StrLen(Group.AsObject().GetText('by')), 'Only the bounded label is sent.');
        Assert.AreEqual(3, Group.AsObject().GetDecimal('total'), 'The complete sum.');
        Include.Add('editable');
        Request.Add('instanceId', Format(Id, 0, 4));
        Request.Add('include', Include);
        Request.Add('skip', Group.AsObject().GetInteger('linePosition'));
        Request.Add('take', 1);
        AssertHasText(CallGet(Request).GetText('error'), 'Line 1 of the list does not fit', 'Lína 1 í listanum rúmast ekki');
        CleanLines();
        BuildListSteps('@_initial.lines', 'lineNo', 'description');
        SetSettings(10, '', 'amount', '');
        Commit();
        Id := StartLines('[]');
        Assert.AreEqual(0, ReadTotals654(Id, 0, 100).GetInteger('total'), 'An empty list has no groups.');
        CleanLines();
        BuildListSteps('@_initial.lines', 'lineNo', 'description');
        SetSettings(10, '', 'amount', '');
        Commit();
        Id := StartLines('[{"lineNo":1,"amount":5},{"lineNo":2,"amount":7}]');
        Page := ReadTotals654(Id, 0, 100);
        Assert.AreEqual(1, Page.GetInteger('total'), 'One ungrouped total.');
        Page.GetArray('groups').Get(0, Group);
        Assert.AreEqual(12, Group.AsObject().GetDecimal('total'), 'All remaining lines are summed.');
        Assert.IsFalse(Group.AsObject().Contains('by'), 'No by without Total By.');
        CleanLines();
    end;

    /// <summary>Ruling 8288147097: escaped group labels can exceed the answer cap; a smaller totals page reaches them all.</summary>
    [Test]
    procedure L654_TotalsLargePageUsesSmallerTake()
    var
        Request: JsonObject;
        Response: JsonObject;
        Line: JsonObject;
        Lines: JsonArray;
        Include: JsonArray;
        Id: Guid;
        Index: Integer;
        ControlCharacter: Char;
    begin
        BuildListSteps('@_initial.lines', 'lineNo', 'description');
        SetSettings(10, '', 'amount', 'group');
        Commit();
        ControlCharacter := 1;
        for Index := 1 to 1000 do begin
            Clear(Line);
            Line.Add('lineNo', Index);
            Line.Add('amount', 1);
            Line.Add('group', PadStr('', 245, Format(ControlCharacter)) + Format(Index, 0, 9));
            Lines.Add(Line);
        end;
        Id := StartLines(AsText(Lines));
        Include.Add('totals');
        Request.Add('instanceId', Format(Id, 0, 4));
        Request.Add('include', Include);
        Request.Add('take', 1000);
        Response := CallGet(Request);
        Assert.AreEqual('Error', Response.GetText('status'), 'Escaped labels exceed the 1 MB answer cap.');
        Assert.AreEqual('take', Response.GetText('parameter'), 'A smaller page is the remedy.');
        AssertHasText(Response.GetText('error'), 'Request fewer rows with take', 'Biðja skal um færri raðir með take');
        Assert.AreEqual(500, ReadTotals654(Id, 0, 500).GetInteger('returned'), 'The first half fits.');
        Assert.AreEqual(500, ReadTotals654(Id, 500, 500).GetInteger('returned'), 'The second half fits.');
        AssertStillWaiting(Id);
        CleanLines();
    end;

    /// <summary>Total By over an object or a list: the totals hide what the lines hide.</summary>
    [Test]
    procedure L654_TotalByMasksNestedSecrets()
    var
        Editable: JsonObject;
        Total: JsonToken;
        Id: Guid;
    begin
        BuildListSteps('@_initial.lines', 'lineNo', 'description');
        SetSettings(10, '', 'amount', 'meta');
        Commit();
        Id := StartLines('[{"lineNo":1,"amount":5,"meta":{"bank":"A","password":"marker-one"}},{"lineNo":2,"amount":7,"meta":{"bank":"A","password":"marker-two"}},' +
            '{"lineNo":3,"amount":11,"meta":[{"deep":{"clientSecret":"marker-three"}}]},{"lineNo":4,"amount":13,"meta":{"bank":"B"}}]');
        Editable := GetRun(Id).GetObject('editable');
        Assert.IsFalse(AsText(Editable).Contains('marker-'), AsText(Editable));
        Assert.AreEqual(3, Editable.GetArray('totals').Count(), 'One total for each text that is shown.');
        Editable.GetArray('totals').Get(0, Total);
        Assert.AreEqual(12, Total.AsObject().GetDecimal('total'), 'Two lines that look the same share a total.');
        Assert.IsTrue(Total.AsObject().GetText('by').Contains('[redacted]'), Total.AsObject().GetText('by'));
        Editable.GetArray('totals').Get(1, Total);
        Assert.AreEqual(11, Total.AsObject().GetDecimal('total'), 'The list.');
        Editable.GetArray('totals').Get(2, Total);
        Assert.AreEqual('{"bank":"B"}', Total.AsObject().GetText('by'), 'Nothing to hide.');
        CleanLines();
    end;

    /// <summary>A number that cannot be added up is refused and never counted as 0; missing and null count as 0.</summary>
    [Test]
    [HandlerFunctions('PreparedLinesDialog')]
    procedure L654_NumbersTooLargeForATotal()
    var
        Total: JsonToken;
        Id: Guid;
    begin
        AssertTotalFails('[{"lineNo":1,"amount":5},{"lineNo":2,"amount":1e30}]', 'Line 2 of the list of step 10 has a number', 'Lína 2 í listanum í skrefi 10 er með tölu');
        AssertTotalFails('[{"lineNo":1,"amount":700000000000000},{"lineNo":2,"amount":-700000000000000}]',
            'The numbers in amount', 'Tölurnar í amount');

        BuildListSteps('@_initial.lines', 'lineNo', 'amount');
        SetSettings(10, 'ref', 'amount', '');
        Commit();
        Id := StartLines('[{"lineNo":1,"ref":12345678901234567,"amount":700000000000000},{"lineNo":2,"amount":5},{"lineNo":3,"amount":null},{"lineNo":4}]');
        AssertRemovalRefused(Id, '[{"lineNo":2,"amount":1e30}]', '', 'the number is too large', 'talan er of stór');
        AssertRemovalRefused(Id, '[{"lineNo":3,"amount":1e30}]', '', 'the number is too large', 'talan er of stór');
        AssertRemovalRefused(Id, '[{"lineNo":2,"amount":700000000000000}]', '', 'With the new value', 'Með nýja gildinu');
        LinesMode := '654total';
        Confirmation644.OpenLines(Id, 0DT);
        Assert.AreEqual(2, VersionOf(Id), 'Only the value that fits was saved.');
        AssertUpdated(Change654(Id, 2, '[{"lineNo":1,"amount":1}]', ''), 3, 1);
        GetRun(Id).GetObject('editable').GetArray('totals').Get(0, Total);
        Assert.AreEqual(7, Total.AsObject().GetDecimal('total'), 'Missing and null count as 0.');
        CleanLines();
    end;

    local procedure LargeTotal654(var LinesPage: TestPage "Playbook Prepared Lines ori")
    begin
        LinesPage.First();
        Assert.AreEqual('12345678901234567', LinesPage.Column1.Value(), 'Larger than Business Central can format.');
        LinesPage.Next();
        asserterror LinesPage.Column2.SetValue('700000000000000');
        AssertHasText(GetLastErrorText(), 'With the new value', 'Með nýja gildinu');
        LinesPage.Column2.SetValue('6');
    end;

    local procedure AssertTotalFails(LinesJson: Text; English: Text; Icelandic: Text)
    begin
        BuildListSteps('@_initial.lines', 'lineNo', 'description');
        SetSettings(10, '', 'amount', '');
        Commit();
        AssertFailedBeforeWait(StartLines(LinesJson), English, Icelandic);
    end;

    /// <summary>Ruling 8: the summed property takes only a number also where its original is null.</summary>
    [Test]
    procedure L654_Ruling8_NullInTheSummedPropertyTakesANumber()
    var
        Total: JsonToken;
        Id: Guid;
    begin
        BuildListSteps('@_initial.lines', 'lineNo', 'amount');
        SetSettings(10, '', 'amount', '');
        Commit();
        Id := StartLines('[{"lineNo":1,"amount":null},{"lineNo":2,"amount":5}]');
        AssertRemovalRefused(Id, '[{"lineNo":1,"amount":"7"}]', '', 'must be a number', 'verður að vera tala');
        AssertUpdated(Change654(Id, 1, '[{"lineNo":1,"amount":7}]', ''), 2, 1);
        GetRun(Id).GetObject('editable').GetArray('totals').Get(0, Total);
        Assert.AreEqual(12, Total.AsObject().GetDecimal('total'), 'The total follows the edit.');
        CleanLines();
    end;

    /// <summary>AC6: another user with the confirm right removes a line on the page and confirms; an old version is refused.</summary>
    [Test]
    [HandlerFunctions('PreparedLinesDialog')]
    procedure L654_AC6_AnotherUserRemovesLines()
    var
        Lower: Codeunit "Library - Lower Permissions";
        FileId: Guid;
        Id: Guid;
    begin
        Lower.SetOutsideO365Scope();
        BuildFileRun(FileId, Id);
        MakeForeign(Id);
        SetRunRole(Lower, 'BIFROST PlaybCnf ori');
        LinesMode := '654';
        Confirmation644.OpenLines(Id, 0DT);
        Lower.SetOutsideO365Scope();
        Assert.AreEqual(2, VersionOf(Id), 'The other user saved the removal.');
        CleanLines();
    end;

    /// <summary>AC10: export and import keep the new step settings.</summary>
    [Test]
    procedure L654_AC10_ExportImportKeepTheSettings()
    var
        Step: Record "Playbook Step ori";
        Exporter: Codeunit "Table JSON Export ori";
        Importer: Codeunit "Table JSON Import ori";
        Envelope: JsonObject;
        FileId: Guid;
        Id: Guid;
    begin
        BuildFileRun(FileId, Id);
        Assert.AreEqual('Success', ResumeLines(Id, 'reject', '').GetText('status'), 'Rejected.');
        Envelope := Exporter.ExportPlaybook(LCodeTok);
        Lib.Cleanup(LCodeTok);
        Importer.ImportPlaybookFromUI(Envelope);
        Step.Get(LCodeTok, 10);
        Assert.AreEqual('@_initial.stagingId', Step."Editable File", 'Editable File');
        Assert.IsTrue(Step."Lines May Be Removed", 'Lines May Be Removed');
        Assert.AreEqual('name,currency', Step."Shown Properties", 'Shown Properties');
        Assert.AreEqual('amount', Step."Total Property", 'Total Property');
        Assert.AreEqual('currency', Step."Total By", 'Total By');
        CleanLines();
    end;

    /// <summary>Rule 9: a filter on a shown column, and removal works on the filtered line.</summary>
    [Test]
    [HandlerFunctions('PreparedLinesDialog')]
    procedure L654_Rule9_RemoveInAFilteredList()
    var
        Card: TestPage "Playbook Instance Card ori";
        Line: JsonToken;
        FileId: Guid;
        Id: Guid;
    begin
        BuildFileRun(FileId, Id);
        LinesMode := '654filter';
        Card.OpenView();
        Card.GoToKey(Id);
        Card.PreparedLines.Invoke();
        Card.Close();
        GetRun(Id).GetObject('editable').GetArray('removed').Get(0, Line);
        Assert.AreEqual(3, Line.AsObject().GetInteger('line'), 'The filtered line is removed.');
        CleanLines();
    end;

    local procedure Filter654(var LinesPage: TestPage "Playbook Prepared Lines ori")
    begin
        LinesPage.Filter.SetFilter("Column 1", 'Cy');
        LinesPage.First();
        Assert.AreEqual('Cy', LinesPage.Column1.Value(), 'The filtered line.');
        Assert.IsFalse(LinesPage.Next(), 'Only one line is in the filter.');
        LinesPage.RemoveLines.Invoke();
    end;

    /// <summary>Rule 9: Search finds text in the shown columns and the line key, and the actions work on what it lists.</summary>
    [Test]
    [HandlerFunctions('PreparedLinesDialog')]
    procedure L654_Rule9_SearchOnThePage()
    var
        Card: TestPage "Playbook Instance Card ori";
        Removed: JsonArray;
        Line: JsonToken;
        FileId: Guid;
        Id: Guid;
    begin
        BuildFileRun(FileId, Id);
        LinesMode := '654search';
        Card.OpenView();
        Card.GoToKey(Id);
        Card.PreparedLines.Invoke();
        Card.Close();
        Removed := GetRun(Id).GetObject('editable').GetArray('removed');
        Assert.AreEqual(1, Removed.Count(), 'Only the line that was found is removed.');
        Removed.Get(0, Line);
        Assert.AreEqual(3, Line.AsObject().GetInteger('line'), 'The line that was found.');
        CleanLines();
    end;

    /// <summary>Rule 11: when someone else saved first, the page opens again with the removals of both, and nothing is lost.</summary>
    [Test]
    [HandlerFunctions('PreparedLinesDialog')]
    procedure L654_Rule11_RemovalsAreKeptAfterAConflict()
    var
        Editable: JsonObject;
        FileId: Guid;
        Id: Guid;
    begin
        BuildFileRun(FileId, Id);
        StaleRunId := Id;
        LinesMode := '654conflict';
        Confirmation644.OpenLines(Id, 0DT);
        Assert.AreEqual(2, LinesOpened, 'The page opened again after the conflict.');
        Editable := GetRun(Id).GetObject('editable');
        Assert.AreEqual(3, Editable.GetInteger('version'), 'One update of the other user and one from the page.');
        Assert.AreEqual(2, Editable.GetArray('removed').Count(), 'Both lines are removed.');
        Assert.AreEqual(3, Editable.GetInteger('remaining'), 'Three lines are left.');
        CleanLines();
    end;

    local procedure Search654(var LinesPage: TestPage "Playbook Prepared Lines ori")
    begin
        LinesPage.SearchFor.SetValue('eur');
        LinesPage.First();
        Assert.AreEqual('Bo', LinesPage.Column1.Value(), 'Found in another column, whatever the case.');
        Assert.IsTrue(LinesPage.Next(), 'Two lines are in EUR.');
        Assert.AreEqual('Di', LinesPage.Column1.Value(), 'The second line in EUR.');
        Assert.IsFalse(LinesPage.Next(), 'No other line.');
        LinesPage.SearchFor.SetValue('nothing has this');
        Assert.IsFalse(LinesPage.First(), 'No line has the text.');
        LinesPage.SearchFor.SetValue('CY');
        LinesPage.First();
        Assert.AreEqual('Cy', LinesPage.Column1.Value(), 'The line that was found.');
        LinesPage.RemoveLines.Invoke();
        Assert.IsTrue(LinesPage.LinesLeft.Value().StartsWith('4'), 'Lines Left counts the whole list.');
        LinesPage.SearchFor.SetValue('');
        LinesPage.First();
        Assert.AreEqual('Anna', LinesPage.Column1.Value(), 'Every line is listed again.');
        Assert.IsTrue(LinesPage.Next(), 'The second line.');
    end;

    local procedure SaveWaitState(var Wait: Record "Playbook Wait ori"; State: JsonObject)
    begin
        Wait.SetState(State);
        Wait.Modify();
        Commit();
    end;

    local procedure AssertSettingsFinding()
    var
        Request: JsonObject;
        Response: JsonObject;
    begin
        Request.Add('playbookCode', LCodeTok);
        Response := CallInLanguage("Message Type ori"::"Orchestrator.Playbook.Verify", Request, GlobalLanguage());
        Assert.IsTrue(AsText(Response).Contains('EditableSettingsInvalid'), AsText(Response));
    end;

    local procedure SetRemovable(StepNo: Integer)
    var
        Step: Record "Playbook Step ori";
    begin
        Step.Get(LCodeTok, StepNo);
        Step."Lines May Be Removed" := true;
        Step.Modify();
    end;

    local procedure SetSettings(StepNo: Integer; Shown: Text[2048]; Total: Text[250]; TotalBy: Text[250])
    var
        Step: Record "Playbook Step ori";
    begin
        Step.Get(LCodeTok, StepNo);
        Step."Shown Properties" := Shown;
        Step."Total Property" := Total;
        Step."Total By" := TotalBy;
        Step.Modify();
    end;

    local procedure PaymentFile(): Text
    begin
        exit('{ "definition":"X", "rowCount":5, "note":"Þórður 0.1", "rows":[' +
            '{"lineNo":1,"name":"Anna","currency":"ISK","amount":10.00},' +
            '{"lineNo":2,"name":"Bo","currency":"EUR","amount":20},' +
            '{"lineNo":3,"name":"Cy","currency":"ISK","amount":30},' +
            '{"lineNo":4,"name":"Di","currency":"EUR","amount":40,"extra":{"a":[null]}},' +
            '{"lineNo":5,"name":"Ed","currency":"ISK","amount":60}]}');
    end;

    local procedure BuildFileRun(var FileId: Guid; var Id: Guid)
    begin
        BuildFileRunWith(PaymentFile(), FileId, Id);
    end;

    local procedure BuildFileRunWith(Content: Text; var FileId: Guid; var Id: Guid)
    var
        Step: Record "Playbook Step ori";
        Request: JsonObject;
    begin
        CleanLines();
        LinesOpened := 0;
        FileId := Stage(Content);
        Lib.CreatePlaybook(LCodeTok);
        AddEditStep(LCodeTok, 10, 'rows', 'lineNo', 'amount');
        Step.Get(LCodeTok, 10);
        Step."Editable File" := '@_initial.stagingId';
        Step."Lines May Be Removed" := true;
        Step."Shown Properties" := 'name,currency';
        Step."Total Property" := 'amount';
        Step."Total By" := 'currency';
        Step.Modify();
        Lib.AddStep(LCodeTok, 20, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.ConditionResponse", '{"file":"@_initial.stagingId","left":"@10.data","out":"@10.removed"}', 0, '', 0);
        Lib.AddStatusSuccessCondition(LCodeTok, 20);
        Commit();
        Request.Add('stagingId', Format(FileId, 0, 4));
        Id := StartPlaybook(LCodeTok, Request);
    end;

    local procedure StagingExists(FileId: Guid): Boolean
    var
        Staging: Codeunit "Blob Staging ori";
    begin
        exit(Staging.Exists(FileId));
    end;

    local procedure ReadStaged(FileId: Guid) Result: Text
    var
        Blob: Codeunit "Temp Blob";
        Staging: Codeunit "Blob Staging ori";
        InStr: InStream;
    begin
        Assert.IsTrue(Staging.Take(FileId, Blob), 'The new file is staged.');
        Blob.CreateInStream(InStr, TextEncoding::UTF8);
        InStr.Read(Result);
    end;

    local procedure Change654(Id: Guid; Version: Integer; LinesJson: Text; RemoveJson: Text): JsonObject
    var
        Request: JsonObject;
        Token: JsonToken;
    begin
        Request.Add('instanceId', Format(Id, 0, 4));
        Request.Add('version', Version);
        if LinesJson <> '' then begin
            Token.ReadFrom(LinesJson);
            Request.Add('lines', Token);
        end;
        if RemoveJson <> '' then begin
            Token.ReadFrom(RemoveJson);
            Request.Add('remove', Token);
        end;
        exit(CallInLanguage("Message Type ori"::"Orchestrator.Playbook.UpdateRun", Request, GlobalLanguage()));
    end;

    local procedure AssertRemovalRefused(Id: Guid; LinesJson: Text; RemoveJson: Text; English: Text; Icelandic: Text)
    var
        Response: JsonObject;
        Before: Text;
    begin
        Before := Snapshot(Id);
        Response := Change654(Id, VersionOf(Id), LinesJson, RemoveJson);
        Assert.AreEqual('Error', Response.GetText('status'), 'Refused: ' + LinesJson + RemoveJson);
        AssertHasText(Response.GetText('error'), English, Icelandic);
        Assert.AreNotEqual('', Response.GetText('nextStep'), 'A refusal says what to do next.');
        Assert.AreEqual(Before, Snapshot(Id), 'Nothing changed.');
    end;

    local procedure CleanLines()
    begin
        DeleteRuns(LCodeTok);
        Lib.Cleanup(LCodeTok);
        Commit();
    end;
}
