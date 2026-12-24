namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.Threading;
using System.TestLibraries.Utilities;

/// <summary>
/// Issue #134: trace scrubbing at dispatch, all runner paths, debug logging, and run/help guidance.
/// Issue #454: secret-like values are masked in Context, Request Sent and the workspace snapshot, and only there.
/// </summary>
codeunit 96456 "Playbook Ask Scrub Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;
    TestType = IntegrationTest;
    RequiredTestIsolation = Disabled;

    var
        DispatchHelper: Codeunit "Orch Dispatch Helper ori";
        Assert: Codeunit "Library Assert";
        Lib: Codeunit "Playbook Test Library ori";
        Scrub: Codeunit "Playbook Response Scrub ori";
        PlaybookCodeTok: Label 'XASK-SCRUB', Locked = true;
        TraceMarkerTok: Label 'XASK-PRIVATE-TRACE', Locked = true;
        MaskCodeTok: Label 'X454-MASK', Locked = true;
        CardTokenTok: Label 'X454-CARD-TOKEN', Locked = true;
        RedactedTok: Label '[redacted]', Locked = true;

    [Test]
    procedure AskForEach_RunGateInBothLanguages()
    begin
        VerifyAskRunGate('AskForEachUnbounded', 1033);
        VerifyAskRunGate('AskForEachUnbounded', 1039);
    end;

    [Test]
    procedure AskDataCondition_RunGateInBothLanguages()
    begin
        VerifyAskRunGate('AskDataConditionWithoutSchema', 1033);
        VerifyAskRunGate('AskDataConditionWithoutSchema', 1039);
    end;

    [Test]
    procedure AskTrace_RunGateInBothLanguages()
    begin
        VerifyAskRunGate('AskTraceDiscarded', 1033);
        VerifyAskRunGate('AskTraceDiscarded', 1039);
    end;

    local procedure VerifyAskRunGate(FindingCode: Text; LanguageId: Integer)
    var
        TempArgument: Record "Message Argument ori" temporary;
        Instance: Record "Playbook Instance ori";
        Verify: Codeunit "Playbook Verify ori";
        Response: JsonObject;
        Request: JsonObject;
        Token: JsonToken;
        Findings: JsonArray;
        Finding: JsonObject;
        PreviousLanguage: Integer;
        SourceStepNo: Integer;
        ArrayPath: Text[250];
        Template: Text;
    begin
        // [SCENARIO] The real Run message handler refuses each Ask finding and executes only after explicit acceptance.
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        Verify.SetTestAskType('');
        Scrub.ClearTestTypes();
        Lib.CreatePlaybook('XASK-GATE');
        Template := '{}';
        if FindingCode = 'AskForEachUnbounded' then begin
            Lib.AddStep('XASK-GATE', 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Records.Get",
                '{"tableName":"Playbook ori","tableView":"WHERE(Code=CONST(XASK-GATE))"}', 0, '', 0);
            Lib.AddStatusSuccessCondition('XASK-GATE', 10);
            Lib.AddCondition('XASK-GATE', 10, "Playbook Cond. Type ori"::Success, 20000, 'noOfRecords', "Playbook Cond. Operator ori"::GreaterThan, '0');
            SourceStepNo := 10;
            ArrayPath := 'result';
        end;
        if FindingCode = 'AskTraceDiscarded' then
            Template := '{"includeTrace":true}';
        Lib.AddStep('XASK-GATE', 30, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.Ask", Template, SourceStepNo, ArrayPath, 0);
        Lib.AddStatusSuccessCondition('XASK-GATE', 30);
        Lib.AddCondition('XASK-GATE', 30, "Playbook Cond. Type ori"::Success, 19000, 'stopReason', "Playbook Cond. Operator ori"::Equals, 'completed');
        if FindingCode = 'AskDataConditionWithoutSchema' then
            Lib.AddCondition('XASK-GATE', 30, "Playbook Cond. Type ori"::Success, 20000, 'data.verdict', "Playbook Cond. Operator ori"::Equals, 'pass');
        Verify.SetTestAskType('Test.Orchestrator.Ask');
        Commit();
        Request.Add('playbookCode', 'XASK-GATE');
        TempArgument.Init();
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
        DispatchHelper.Execute("Message Type ori"::"Orchestrator.Playbook.Run", TempArgument);
        Response := TempArgument.GetResponseJson();
        Assert.AreEqual('PreconditionFailed', ResponseText(Response, 'code'), 'New finding must refuse Run');
        Response.Get('findings', Token);
        Findings := Token.AsArray();
        Assert.AreEqual(1, Findings.Count(), 'Only the intended warning blocks');
        Findings.Get(0, Token);
        Finding := Token.AsObject();
        Assert.AreEqual(FindingCode, ResponseText(Finding, 'code'), 'Run names the exact new finding');
        Assert.IsTrue(ResponseText(Finding, 'message') <> '', 'Finding message is present');
        Assert.IsTrue(ResponseText(Finding, 'nextStep') <> '', 'Finding next step is present');
        Instance.SetRange("Playbook Code", 'XASK-GATE');
        Assert.IsTrue(Instance.IsEmpty(), 'Refusal does not start an instance');
        TempArgument.DeleteAll();
        Clear(TempArgument);
        TempArgument.Init();
        TempArgument.Insert();
        Request.Add('ignoreWarnings', true);
        TempArgument.SetRequestJson(Request);
        DispatchHelper.Execute("Message Type ori"::"Orchestrator.Playbook.Run", TempArgument);
        Response := TempArgument.GetResponseJson();
        Assert.AreEqual('Success', ResponseText(Response, 'status'), 'Explicit acceptance permits the run');
        Assert.AreEqual('Completed', ResponseText(Response, 'playbookStatus'), 'Fixture actually completes');
        Assert.IsFalse(Instance.IsEmpty(), 'Accepted Run creates an actual instance');
        Verify.SetTestAskType('');
        Scrub.ClearTestTypes();
        Lib.Cleanup('XASK-GATE');
        GlobalLanguage(PreviousLanguage);
        Commit();
    end;

    local procedure ResponseText(Response: JsonObject; Name: Text): Text
    var
        Token: JsonToken;
    begin
        Assert.IsTrue(Response.Get(Name, Token), 'Expected response property: ' + Name);
        exit(Token.AsValue().AsText());
    end;

    [Test]
    procedure Scrub_PreservesAllOtherProperties()
    var
        Response: Text;
        Original: JsonObject;
        Actual: JsonObject;
        ExpectedToken: JsonToken;
        ActualToken: JsonToken;
        PropertyName: Text;
    begin
        Response := '{"trace":[{"prompt":"private"}],"answer":"done","data":{"trace":"nested"},"toolCalls":2,"schemaValid":true}';
        Original.ReadFrom(Response);
        Scrub.Scrub('LLM.Prompt.Ask', Response);
        Actual.ReadFrom(Response);
        Assert.IsFalse(Actual.Contains('trace'), 'Only top-level trace is discarded');
        Assert.AreEqual(Original.Keys().Count() - 1, Actual.Keys().Count(), 'Other properties remain');
        foreach PropertyName in Actual.Keys() do begin
            Original.Get(PropertyName, ExpectedToken);
            Actual.Get(PropertyName, ActualToken);
            Assert.AreEqual(TokenText(ExpectedToken), TokenText(ActualToken), 'Property preserved: ' + PropertyName);
        end;
    end;

    [Test]
    procedure Scrub_UnchangedPayloadsRetainBytes()
    begin
        AssertUnchanged('LLM.Prompt.Ask', 'not json');
        AssertUnchanged('LLM.Prompt.Ask', '[{"trace":"nested"}]');
        AssertUnchanged('LLM.Prompt.Ask', ' { "status" : "Error", "error" : "failure" } ');
        AssertUnchanged('LLM.Prompt.Ask', ' { "answer" : "yes", "data" : null } ');
        AssertUnchanged('LLM.Prompt.Complete', ' { "trace" : "other type" } ');
        AssertUnchanged('Test.Orchestrator.Ask', ' { "trace" : "unregistered seam" } ');
    end;

    [Test]
    [HandlerFunctions('DebugWarningHandler')]
    procedure SingleStep_NoTraceInAnyOrchestratorStore()
    begin
        VerifyPersistence(false, false, false, 1);
    end;

    [Test]
    [HandlerFunctions('DebugWarningHandler')]
    procedure FailedStep_WorkspaceSnapshotHasNoTrace()
    begin
        VerifyPersistence(false, false, true, 1);
    end;

    [Test]
    [HandlerFunctions('DebugWarningHandler')]
    procedure ForEach_NoTraceInLogsWorkspaceOrSummary()
    begin
        VerifyPersistence(true, false, false, 2);
    end;

    [Test]
    [HandlerFunctions('DebugWarningHandler')]
    procedure Paged_NoTraceAcrossPageAndIterationLogs()
    begin
        VerifyPersistence(true, true, false, 4);
    end;

    [Test]
    procedure FailedStepSnapshot_RedactsWhoAndKeepsStepResults()
    var
        StepLog: Record "Playbook Step Log ori";
        LogMgt: Codeunit "Playbook Log Mgt ori";
        Workspace: JsonObject;
        Who: JsonObject;
        Steps: JsonObject;
        Step10: JsonObject;
        Snapshot: JsonObject;
        Token: JsonToken;
        InstanceId: Guid;
        SnapshotText: Text;
        WorkspaceText: Text;
    begin
        // [GIVEN] A workspace with personal _who data, a secret-like key and a step result a later step references
        Who.Add('telegramChatId', 'XPII-CHAT-4711');
        Who.Add('systemPrompt', 'XPII-FREE-TEXT-PROMPT');
        Who.Add('email', 'xpii.user@example.invalid');
        Who.Add('fullName', 'XPII Full Name');
        Who.Add('notifications', 'XPII-NOTIFICATION-SUBJECT');
        Who.Add('approvals', 'XPII-APPROVAL-TEXT');
        Workspace.Add('_who', Who);
        Workspace.Add('_sys', JsonSysWithUser());
        Step10.Add('customerNo', '10000');
        Step10.Add('apiKey', 'XPII-SECRET-VALUE');
        Steps.Add('10', Step10);
        Workspace.Add('_steps', Steps);
        Workspace.Add('_run', JsonRun());
        Workspace.WriteTo(WorkspaceText);
        InstanceId := CreateGuid();

        // [WHEN] A failed step is logged
        LogMgt.LogStep(InstanceId, 20, 0, "Message Type ori"::"Data.Records.Get", '{}', '{}', 0, "Playbook Inst. Status ori"::Failed, 'boom', '', WorkspaceText);
        StepLog.Get(InstanceId, 20, 0);
        SnapshotText := StepLog.GetWorkspaceSnapshot();

        // [THEN] No personal field or secret value is stored (AC01)
        Assert.IsFalse(SnapshotText.Contains('XPII-CHAT-4711'), 'Telegram chat id');
        Assert.IsFalse(SnapshotText.Contains('XPII-FREE-TEXT-PROMPT'), 'System prompt');
        Assert.IsFalse(SnapshotText.Contains('xpii.user@example.invalid'), 'Email');
        Assert.IsFalse(SnapshotText.Contains('XPII Full Name'), 'Full name');
        Assert.IsFalse(SnapshotText.Contains('XPII-NOTIFICATION-SUBJECT'), 'Notification subject');
        Assert.IsFalse(SnapshotText.Contains('XPII-APPROVAL-TEXT'), 'Approval text');
        Assert.IsFalse(SnapshotText.Contains('XPII-SECRET-VALUE'), 'Secret-like value');
        Assert.IsFalse(SnapshotText.Contains('XPII-SYS-USER'), '_sys.userId');

        // [THEN] The debugging value stays (AC02)
        Assert.IsTrue(Snapshot.ReadFrom(SnapshotText), 'Snapshot is JSON');
        Snapshot.SelectToken('_steps.10.customerNo', Token);
        Assert.AreEqual('10000', Token.AsValue().AsText(), 'Step result kept');
        Snapshot.SelectToken('_sys.today', Token);
        Assert.AreEqual('2026-11-18', Token.AsValue().AsText(), '_sys kept');
        Snapshot.SelectToken('_run.status', Token);
        Assert.AreEqual('Failed', Token.AsValue().AsText(), '_run kept');

        StepLog.Delete();
    end;

    [Test]
    procedure RedactSnapshot_MasksSecretLikeKeysInNestedArraysAndLeavesPlainTextAlone()
    var
        LogMgt: Codeunit "Playbook Log Mgt ori";
        Result: Text;
    begin
        Result := LogMgt.RedactWorkspaceSnapshot('{"_steps":{"10":{"items":[{"password":"XPII-PW","name":"kept"}],"Authorization":"Bearer XPII-TOKEN","continuationToken":"page2"}}}');
        Assert.IsFalse(Result.Contains('XPII-PW'), 'Password inside array element masked');
        Assert.IsFalse(Result.Contains('XPII-TOKEN'), 'Authorization masked');
        Assert.IsTrue(Result.Contains('kept'), 'Neighbour kept');
        Assert.IsTrue(Result.Contains('page2'), 'Paging token is not a secret-like key');
        Assert.AreEqual('not json', LogMgt.RedactWorkspaceSnapshot('not json'), 'Non-JSON text is unchanged');
        Assert.AreEqual('{"_who":"[redacted]"}', LogMgt.RedactWorkspaceSnapshot('{"_who":{"email":"x"}}'), 'Whole _who replaced');
    end;

    [Test]
    procedure Help_DescribesWhatTheSnapshotKeeps()
    var
        Help: Codeunit "Help ori";
        Overview: Text;
    begin
        Overview := Help.GetOverview();
        Assert.IsTrue(Overview.Contains('WorkspaceSnapshot is redacted before it is stored'), 'Redaction documented');
        Assert.IsTrue(Overview.Contains('It keeps the step results'), 'Kept parts documented');
    end;

    [Test]
    procedure Mask454_AC1_Snapshot_CardTokenNamesMaskedAtAnyDepth()
    var
        StepLog: Record "Playbook Step Log ori";
        LogMgt: Codeunit "Playbook Log Mgt ori";
        Snapshot: JsonObject;
        InstanceId: Guid;
        WorkspaceText: Text;
    begin
        // [GIVEN] The three names at different depths, as scalar, object and array, also in an array in an array
        WorkspaceText := '{"_initial":{"token_id":"X454-A","payment":{"token_response":{"token_id":"X454-B","brand":"X454-C"},"AUTHENTICATION_TOKEN":["X454-D","X454-E"]}},' +
            '"_steps":{"10":{"rows":[[{"card_token_id":"X454-F","amount":100}]],"credentials":{"user":"X454-G"},"empty":{"token_id":null}}}}';
        InstanceId := CreateGuid();

        // [WHEN] A failed step is logged
        LogMgt.LogStep(InstanceId, 20, 0, "Message Type ori"::"Data.Records.Get", '{}', '{}', 0, "Playbook Inst. Status ori"::Failed, 'boom', '', WorkspaceText);
        StepLog.Get(InstanceId, 20, 0);
        WorkspaceText := StepLog.GetWorkspaceSnapshot();
        StepLog.Delete();

        // [THEN] Every value is masked whole, a neighbour and a null stay
        Assert.IsFalse(WorkspaceText.Contains('X454-'), 'No secret value is stored: ' + WorkspaceText);
        Assert.IsTrue(Snapshot.ReadFrom(WorkspaceText), 'Snapshot is JSON');
        Assert.AreEqual(RedactedTok, PathText(Snapshot, '_initial.token_id'), 'Scalar at depth 2');
        Assert.AreEqual(RedactedTok, PathText(Snapshot, '_initial.payment.token_response'), 'Object masked whole');
        Assert.AreEqual(RedactedTok, PathText(Snapshot, '_initial.payment.AUTHENTICATION_TOKEN'), 'Array masked whole, case ignored');
        Assert.AreEqual(RedactedTok, PathText(Snapshot, '_steps.10.rows[0][0].card_token_id'), 'Array in an array');
        Assert.AreEqual(RedactedTok, PathText(Snapshot, '_steps.10.credentials'), 'One rule for the existing names');
        Assert.AreEqual('100', PathText(Snapshot, '_steps.10.rows[0][0].amount'), 'Neighbour kept');
        Assert.IsTrue(WorkspaceText.Contains('"empty":{"token_id":null}'), 'null stays null');
    end;

    [Test]
    procedure Mask454_AC2_ContextAndRequestSent_SameList()
    begin
        // Masked: every shape, a root array, and the other values stay. A masked property is written last in its object
        AssertStored('{"n":1.5,"at":"2026-12-23T10:00:00Z","token_id":"X454-A"}', '{"n":1.5,"at":"2026-12-23T10:00:00Z","token_id":"[redacted]"}');
        AssertStored('[{"token_response":{"last4":"4242"}},[{"password":["X454-A"]}]]', '[{"token_response":"[redacted]"},[{"password":"[redacted]"}]]');
        AssertStored('{"a":{"apiKey":null,"Authentication_Token":true}}', '{"a":{"apiKey":null,"Authentication_Token":"[redacted]"}}');
        AssertStored('{"token_id":""}', '{"token_id":"[redacted]"}');
        // Only names are masked here: the _who and _sys.userId rules belong to the workspace snapshot
        AssertStored('{"_who":{"email":"x"},"_sys":{"userId":"u"},"secret":"s"}', '{"_who":{"email":"x"},"_sys":{"userId":"u"},"secret":"[redacted]"}');
    end;

    [Test]
    procedure Mask454_AC2_NothingToMask_StoredUnchanged()
    begin
        AssertStored('token_id=X454-A', 'token_id=X454-A');
        AssertStored(' { "a" : 1.0,  "token_id" : null } ', ' { "a" : 1.0,  "token_id" : null } ');
        AssertStored('{"text":"{\"token_id\":\"X454-A\"}"}', '{"text":"{\"token_id\":\"X454-A\"}"}');
        AssertStored('"token_id"', '"token_id"');
        AssertStored('{}', '{}');
        AssertStored('[]', '[]');
        AssertStored('', '');
    end;

    [Test]
    procedure Mask454_AC3_SimilarNamesNotMasked()
    var
        LogMgt: Codeunit "Playbook Log Mgt ori";
        Similar: Text;
    begin
        Similar := '{"tokenCount":3,"tokenReference":"R-1","continuationToken":"page2","tokens":{"used":5},"token":"t"}';
        AssertStored(Similar, Similar);
        Assert.AreEqual(Similar, LogMgt.RedactWorkspaceSnapshot(Similar), 'Snapshot keeps names that only resemble a marker');
    end;

    [Test]
    procedure Mask454_AC2_StepAndNewRunAfterFailureGetRealValue()
    var
        Step: Record "Playbook Step ori";
        FailedInstanceId: Guid;
        SecondInstanceId: Guid;
    begin
        // [GIVEN] Step 10 needs the token from the initial request; step 20 fails on its own condition
        CreateMaskPlaybook();
        Lib.AddStep(MaskCodeTok, 20, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.ConditionResponse", '{}', 0, '', 0);
        Lib.AddCondition(MaskCodeTok, 20, "Playbook Cond. Type ori"::Success, 10000, 'result.temporary', "Playbook Cond. Operator ori"::Equals, 'true');
        Commit();

        // [WHEN] The playbook runs through the message type and fails at step 20
        RunMaskPlaybook(FailedInstanceId, 'Failed');

        // [THEN] Step 10 got the real value, and nothing that is stored holds it
        AssertMaskedRun(FailedInstanceId);
        AssertFailedSnapshot(FailedInstanceId);

        // [WHEN] The cause is removed and the same request runs again
        Step.Get(MaskCodeTok, 10);
        Step."Next Step No. (Success)" := 0;
        Step.Modify();
        Commit();
        RunMaskPlaybook(SecondInstanceId, 'Completed');

        // [THEN] The new run got the real value as well
        Assert.AreNotEqual(FailedInstanceId, SecondInstanceId, 'A new instance');
        AssertMaskedRun(SecondInstanceId);
        Lib.Cleanup(MaskCodeTok);
    end;

    [Test]
    procedure Mask454_AC2_QueuedRunGetsRealValue()
    var
        Playbook: Record "Playbook ori";
        Job: Record "Job Queue Entry";
        Parameter: Record "JQ Parameter ori";
        TempArgument: Record "Message Argument ori" temporary;
        EnqueueLibrary: Codeunit "Library Orchestrator";
        Response: JsonObject;
        JobId: Guid;
    begin
        // [GIVEN] A queued run, held back from the real job queue
        CreateMaskPlaybook();
        Commit();
        TempArgument.Insert();
        TempArgument.SetRequestJson(MaskRunRequest());
        EnqueueLibrary.SetDoNotHandleCodeunitJobQueueEnqueueEvent(true);
        BindSubscription(EnqueueLibrary);
        DispatchHelper.Execute("Message Type ori"::"Orchestrator.Playbook.Enqueue", TempArgument);
        UnbindSubscription(EnqueueLibrary);
        Response := TempArgument.GetResponseJson();
        Assert.AreEqual('Success', ResponseText(Response, 'status'), TempArgument.GetResponseText());
        Evaluate(JobId, ResponseText(Response, 'jobQueueEntryId'));

        // [THEN] The run's input is not a log and stays as sent
        Parameter.Get(JobId);
        Assert.IsTrue(Parameter.GetRequestData().Contains(CardTokenTok), 'JQ Parameter keeps the input of the run');

        // [WHEN] The job runs
        Job.Get(JobId);
        Commit();
        Codeunit.Run(Codeunit::"Playbook JQ Dispatcher ori", Job);

        // [THEN] The step got the real value while the log is masked
        Playbook.Get(MaskCodeTok);
        Assert.AreEqual(Playbook."Last Run Status"::Completed, Playbook."Last Run Status", 'The queued run completes only with the real value');
        AssertMaskedRun(Playbook."Last Run Instance ID");
        Job.Delete(true);
        Lib.Cleanup(MaskCodeTok);
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Mask454_RestrictedRole_LogsMasked()
    var
        LowerPermissions: Codeunit "Library - Lower Permissions";
    begin
        // [GIVEN] A caller with the playbook administrator role only
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetExactPermissionSet('BIFROST PlaybAdm ori');
        LowerPermissions.AddPermissionSet('LOGIN');
        Assert.IsTrue(LowerPermissions.HasChangedPermissions(), 'Permissions lowered');

        // [THEN] Both fields are written and read masked
        AssertStored('{"payment":{"token_id":"X454-A"}}', '{"payment":{"token_id":"[redacted]"}}');
        LowerPermissions.StopLoggingNAVPermissions();
    end;

    [Test]
    procedure Mask454_HelpNamesTheMaskedFields()
    var
        Help: Codeunit "Help ori";
        Overview: Text;
    begin
        Overview := Help.GetOverview();
        Assert.IsTrue(Overview.Contains('token_id, token_response or authentication_token'), 'New names documented');
        Assert.IsTrue(Overview.Contains('`Context` on the instance and `RequestSent` on the step log are masked with the same list'), 'Masked fields documented');
        Assert.IsTrue(Overview.Contains('`ResponseReceived`, `IteratorElement` and `ErrorText` are not masked'), 'Unmasked fields documented');
    end;

    local procedure AssertStored(Original: Text; Expected: Text)
    var
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        LogMgt: Codeunit "Playbook Log Mgt ori";
        InstanceId: Guid;
        StoredContext: Text;
        StoredRequest: Text;
    begin
        InstanceId := LogMgt.CreateInstance(MaskCodeTok, Original);
        LogMgt.LogStep(InstanceId, 10, 0, "Message Type ori"::"Data.Records.Get", Original, '{}', 0, "Playbook Inst. Status ori"::Completed, '', '', '');
        StoredContext := ContextText(InstanceId);
        StepLog.Get(InstanceId, 10, 0);
        StoredRequest := StepLog.GetRequestSent();
        StepLog.Delete(true);
        Instance.Get(InstanceId);
        Instance.Delete(true);
        Assert.AreEqual(Expected, StoredContext, 'Context');
        Assert.AreEqual(Expected, StoredRequest, 'Request Sent');
    end;

    local procedure CreateMaskPlaybook()
    begin
        Lib.CreatePlaybook(MaskCodeTok);
        Lib.AddStep(MaskCodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.ConditionResponse",
            '{"token_id":"@_initial.payment.token_response.token_id"}', 0, '', 0);
        Lib.AddCondition(MaskCodeTok, 10, "Playbook Cond. Type ori"::Success, 10000, 'result.valid', "Playbook Cond. Operator ori"::Equals, 'true');
    end;

    local procedure MaskRunRequest() Request: JsonObject
    var
        InitialRequest: JsonObject;
    begin
        InitialRequest.ReadFrom('{"payment":{"tokenReference":"X454-REF","token_response":{"token_id":"' + CardTokenTok + '","last4":"4242"}}}');
        Request.Add('playbookCode', MaskCodeTok);
        Request.Add('initialRequest', InitialRequest);
    end;

    local procedure RunMaskPlaybook(var InstanceId: Guid; ExpectedStatus: Text)
    var
        TempArgument: Record "Message Argument ori" temporary;
        Response: JsonObject;
    begin
        TempArgument.Insert();
        TempArgument.SetRequestJson(MaskRunRequest());
        DispatchHelper.Execute("Message Type ori"::"Orchestrator.Playbook.Run", TempArgument);
        Response := TempArgument.GetResponseJson();
        Assert.IsTrue(Response.Contains('playbookStatus'), TempArgument.GetResponseText());
        Assert.AreEqual(ExpectedStatus, ResponseText(Response, 'playbookStatus'), TempArgument.GetResponseText());
        Evaluate(InstanceId, ResponseText(Response, 'instanceId'));
    end;

    local procedure AssertMaskedRun(InstanceId: Guid)
    var
        StepLog: Record "Playbook Step Log ori";
    begin
        StepLog.Get(InstanceId, 10, 0);
        Assert.AreEqual(StepLog.Status::Completed, StepLog.Status, 'Step 10 succeeds only with the real value: ' + StepLog.GetResponseReceived());
        Assert.AreEqual('{"token_id":"[redacted]"}', StepLog.GetRequestSent(), 'Request Sent masked');
        Assert.AreEqual('{"payment":{"tokenReference":"X454-REF","token_response":"[redacted]"}}', ContextText(InstanceId), 'Context masked');
    end;

    local procedure AssertFailedSnapshot(InstanceId: Guid)
    var
        StepLog: Record "Playbook Step Log ori";
        Snapshot: JsonObject;
    begin
        StepLog.Get(InstanceId, 20, 0);
        Assert.AreEqual(StepLog.Status::Failed, StepLog.Status, 'Step 20 fails');
        Assert.IsTrue(Snapshot.ReadFrom(StepLog.GetWorkspaceSnapshot()), 'Failed step has a snapshot');
        Assert.IsFalse(StepLog.GetWorkspaceSnapshot().Contains(CardTokenTok), 'Snapshot of a real run masked');
        Assert.AreEqual('X454-REF', PathText(Snapshot, '_initial.payment.tokenReference'), 'Reference kept');
    end;

    local procedure ContextText(InstanceId: Guid) Result: Text
    var
        Instance: Record "Playbook Instance ori";
        InStr: InStream;
    begin
        Instance.Get(InstanceId);
        Instance.CalcFields(Context);
        if not Instance.Context.HasValue() then
            exit('');
        Instance.Context.CreateInStream(InStr, TextEncoding::UTF8);
        InStr.Read(Result);
    end;

    local procedure PathText(Root: JsonObject; Path: Text): Text
    var
        Token: JsonToken;
    begin
        Assert.IsTrue(Root.SelectToken(Path, Token), 'Path exists: ' + Path);
        exit(Token.AsValue().AsText());
    end;

    local procedure JsonSysWithUser(): JsonObject
    var
        Sys: JsonObject;
    begin
        Sys.Add('today', '2026-11-18');
        Sys.Add('userId', 'XPII-SYS-USER');
        exit(Sys);
    end;

    local procedure JsonRun(): JsonObject
    var
        RunResult: JsonObject;
    begin
        RunResult.Add('status', 'Failed');
        exit(RunResult);
    end;

    [Test]
    procedure RunAndHelp_DescribeTimeoutAndRetentionBoundaries()
    var
        RunMessage: Codeunit "Playbook Run Msg ori";
        VerifyMessage: Codeunit "Playbook Verify Msg ori";
        Help: Codeunit "Help ori";
        Notes: Text;
        Overview: Text;
    begin
        RunMessage.GetNotes(Notes);
        Assert.IsTrue(Notes.Contains('in-process through the dispatcher'), 'Step execution boundary');
        Assert.IsTrue(Notes.Contains('external caller of Orchestrator.Playbook.Run'), 'Timeout owner');
        Assert.IsTrue(Notes.Contains('Run Now in the BC client have no client timeout'), 'Run Now boundary');
        Assert.IsTrue(Notes.Contains('Job Timeout'), 'Job queue outer bound');
        Overview := Help.GetOverview();
        Assert.IsTrue(Overview.Contains('Orchestrator stores no trace.'), 'Orchestrator trace boundary');
        Assert.IsTrue(Overview.Contains('message log keeps the request and response of every message until retention deletes it'), 'Foundation retention boundary');
        Assert.IsTrue(Overview.Contains('schemaValid'), 'Schema validation guidance');
        Assert.IsTrue(Overview.Contains('Every tool call Ask makes is a counted message'), 'Metering guidance');
        Assert.IsFalse(Overview.Contains('stuck in `Running` for ever'), 'Remove unsupported timeout claim');
        VerifyMessage.GetNotes(Notes);
        Assert.IsTrue(Notes.Contains('AskForEachUnbounded'), 'Bound warning documented');
        Assert.IsTrue(Notes.Contains('AskDataConditionWithoutSchema'), 'Schema warning documented');
        Assert.IsTrue(Notes.Contains('AskTraceDiscarded'), 'Trace warning documented');
    end;

    /// <summary>Consumes the known setup notifications without consenting to or changing licence state.</summary>
    /// <param name="DebugNotification">The notification raised by the real setup page.</param>
    /// <returns>False so the test owns the notification.</returns>
    [SendNotificationHandler]
    procedure DebugWarningHandler(var DebugNotification: Notification): Boolean
    begin
        Assert.IsTrue(
            (DebugNotification.Id = 'b8e2a714-5c3f-4d91-ae07-6f9d1c4b8e25') or
            (DebugNotification.Id = 'a7b3c91d-4e8f-4a2b-9c6d-1f5e8a3b7d02') or
            (DebugNotification.Id = 'd8e7f6a5-4b3c-4d2e-9f1a-8c7b6a5d4e3f'), 'Only known debug/setup notifications');
        exit(false);
    end;

    local procedure VerifyPersistence(ForEachStep: Boolean; PagedSource: Boolean; FailCondition: Boolean; ExpectedLogs: Integer)
    var
        Setup: Record "Setup ori";
        Step: Record "Playbook Step ori";
        StepLog: Record "Playbook Step Log ori";
        RequestLog: Record "Request Log ori";
        Workspace: Codeunit "Playbook Workspace ori";
        Runner: Codeunit "Playbook Runner ori";
        InitialRequest: BigText;
        FinalResponse: BigText;
        SetupPage: TestPage "Setup ori";
        InstanceId: Guid;
        OriginalDebugMode: Boolean;
        BeforeEntryNo: BigInteger;
        WaitAttempt: Integer;
        Response: JsonObject;
        Token: JsonToken;
        Value: Text;
        LogStream: InStream;
    begin
        Scrub.ClearTestTypes();
        Scrub.AddTestType('Test.Orchestrator.Ask');
        // Remove only this fixture's retained rows from a previous interrupted owned run.
        RequestLog.SetRange(Operation, 'Test.Orchestrator.Ask');
        RequestLog.SetRange(SystemCreatedBy, UserSecurityId());
        RequestLog.DeleteAll(true);
        RequestLog.Reset();
        OriginalDebugMode := Setup.GetRequestDebugMode();
        SetupPage.OpenEdit();
        SetupPage."Request Debug Mode".SetValue(true);
        SetupPage.Close();
        Commit();
        Assert.IsTrue(Setup.GetRequestDebugMode(), 'Actual debug mode enabled through UI');
        if RequestLog.FindLast() then
            BeforeEntryNo := RequestLog."Entry No.";
        Lib.CreatePlaybook(PlaybookCodeTok);
        Lib.AddStep(PlaybookCodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.Ask", '{}', 0, '', 0);
        Lib.AddStatusSuccessCondition(PlaybookCodeTok, 10);
        if ForEachStep then begin
            Lib.AddStep(PlaybookCodeTok, 30, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.Ask", '{}', 10, 'result', 0);
            Lib.AddStatusSuccessCondition(PlaybookCodeTok, 30);
        end;
        Step.SetRange("Playbook Code", PlaybookCodeTok);
        if Step.FindSet(true) then
            repeat
                Step."Result Log Paths" := 'trace>trace,answer>answer,data>data,toolCalls>toolCalls';
                Step."Summary Paths" := 'trace,answer,data,toolCalls';
                Step.Modify();
            until Step.Next() = 0;
        if PagedSource then begin
            Step.Get(PlaybookCodeTok, 10);
            Step.Paged := true;
            Step."Page Size" := 1;
            Step."Page Through Step No." := 30;
            Step.Modify();
        end;
        if FailCondition then
            Lib.AddCondition(PlaybookCodeTok, 10, "Playbook Cond. Type ori"::Success, 20000, 'answer', "Playbook Cond. Operator ori"::Equals, 'not this answer');
        Commit();
        Runner.Run(PlaybookCodeTok, InitialRequest, FinalResponse, InstanceId);
        // Restore environment settings before assertions so a failed assertion does not leave debugging on.
        SetupPage.OpenEdit();
        SetupPage."Request Debug Mode".SetValue(OriginalDebugMode);
        SetupPage.Close();
        Scrub.ClearTestTypes();
        Commit();
        StepLog.SetRange("Instance ID", InstanceId);
        Assert.AreEqual(ExpectedLogs, StepLog.Count(), 'Every expected dispatcher call wrote a log');
        Assert.IsTrue(StepLog.FindSet(), 'At least one real step executed');
        repeat
            Response.ReadFrom(StepLog.GetResponseReceived());
            Assert.IsFalse(Response.Contains('trace'), 'Trace absent from response log');
            Assert.IsTrue(Response.Contains('answer'), 'Fixture must execute through the real contract gate: ' + StepLog.GetResponseReceived());
            Response.Get('answer', Token);
            Assert.AreEqual('audit complete', Token.AsValue().AsText(), 'Answer retained');
            Response.Get('toolCalls', Token);
            Assert.AreEqual(2, Token.AsValue().AsInteger(), 'Counts retained');
            Response.Get('data', Token);
            Assert.IsTrue(Token.AsObject().Contains('trace'), 'Nested business field untouched');
            if FailCondition then begin
                Assert.AreEqual(StepLog.Status::Failed, StepLog.Status, 'Condition must fail the action');
                Assert.IsTrue(StepLog.GetWorkspaceSnapshot() <> '', 'Failed step must persist a real snapshot');
            end;
            Assert.IsFalse(StepLog.GetWorkspaceSnapshot().Contains(TraceMarkerTok), 'No trace in failed-step snapshot');
            StepLog.CalcFields("Iterator Element");
            StepLog."Iterator Element".CreateInStream(LogStream, TextEncoding::UTF8);
            LogStream.ReadText(Value);
            Assert.IsFalse(Value.Contains(TraceMarkerTok), 'No trace in iterator element');
        until StepLog.Next() = 0;
        Assert.IsFalse(Workspace.ToText().Contains(TraceMarkerTok), 'No trace in workspace or step summary');
        FinalResponse.GetSubText(Value, 1);
        Assert.IsFalse(Value.Contains(TraceMarkerTok), 'No trace in final response');
        RequestLog.SetFilter("Entry No.", '>%1', BeforeEntryNo);
        RequestLog.SetRange(Operation, 'Test.Orchestrator.Ask');
        RequestLog.SetRange(SystemCreatedBy, UserSecurityId());
        // Foundation writes debug logs in background sessions; wait for the actual rows.
        for WaitAttempt := 1 to 100 do begin
            SelectLatestVersion();
            if RequestLog.Count() = ExpectedLogs then
                break;
            Sleep(100);
        end;
        Assert.AreEqual(ExpectedLogs, RequestLog.Count(), 'Debug log written for every fixture call');
        VerifyDebugLogs(RequestLog);
        RequestLog.DeleteAll(true);
        Assert.IsTrue(RequestLog.IsEmpty(), 'Owned request logs removed');
        Lib.Cleanup(PlaybookCodeTok);
        Assert.IsTrue(StepLog.IsEmpty(), 'Owned step logs removed');
    end;

    local procedure VerifyDebugLogs(var RequestLog: Record "Request Log ori")
    var
        Executor: Codeunit "Msg Executor ori";
        Request: JsonObject;
        Response: JsonObject;
        Token: JsonToken;
        Entries: JsonArray;
        Body: JsonObject;
        RequestText: Text;
        RequestLogViewTok: Label 'WHERE(Entry No.=FILTER(%1),Operation=CONST(Test.Orchestrator.Ask))', Locked = true;
    begin
        Request.Add('take', 100);
        // Use public field names, not GetView's localised system-field captions.
        // Data.RequestLog.Get always applies its own mandatory creating-user filter.
        Request.Add('tableView', StrSubstNo(RequestLogViewTok, RequestLog.GetFilter("Entry No.")));
        Request.WriteTo(RequestText);
        // Let the public dispatcher evaluate the actual company and licence context.
        Executor.SetParameters("Message Type ori"::"Data.RequestLog.Get", '', RequestText);
        Assert.IsTrue(Executor.Run(), 'Read owned logs through the real dispatcher: ' + GetLastErrorText());
        Assert.IsTrue(Response.ReadFrom(Executor.GetResponseText()), 'Log response is JSON');
        Assert.IsTrue(Response.Get('entries', Token), 'Read owned logs through the public message interface: ' + Executor.GetResponseText());
        Entries := Token.AsArray();
        Assert.AreEqual(RequestLog.Count(), Entries.Count(), 'Every owned log was read');
        foreach Token in Entries do begin
            Token.AsObject().Get('responseBody', Token);
            Assert.IsTrue(Body.ReadFrom(Token.AsValue().AsText()), 'Debug response remains JSON');
            Assert.IsFalse(Body.Contains('trace'), 'Debug log has no trace');
            Assert.IsTrue(Body.Contains('answer') and Body.Contains('data') and Body.Contains('toolCalls'), 'Debug fields retained');
        end;
    end;

    local procedure AssertUnchanged(TypeName: Text; Original: Text)
    var
        Actual: Text;
    begin
        Scrub.ClearTestTypes();
        Actual := Original;
        Scrub.Scrub(TypeName, Actual);
        Assert.AreEqual(Original, Actual, 'Byte-for-byte response preservation');
    end;

    local procedure TokenText(Token: JsonToken) Result: Text
    begin
        Token.WriteTo(Result);
    end;
}
