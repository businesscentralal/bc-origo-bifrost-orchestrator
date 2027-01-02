namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;

codeunit 96421 "Playbook Run Msg Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit Assert;
        Lib: Codeunit "Playbook Test Library ori";
        IsInitialized: Boolean;
        CurrentCodeTok: Label 'XCUR-575', Locked = true;
        PlaybookRequestTok: Label '{"playbookCode":"%1"}', Locked = true;
        PagedCodeTok: Label 'XPAGE-442', Locked = true;
        PagedErrorEnTok: Label 'Step 10 cannot read %1 in pages: the answer has no whole number in noOfRecords, or in total beside skip and take, so the playbook cannot know that it has read everything.', Locked = true;
        PagedErrorIsTok: Label 'Skref 10 getur ekki lesið %1 í síðum: svarið er hvorki með heila tölu í noOfRecords né í total ásamt skip og take, svo keðjan getur ekki vitað hvort hún hefur lesið allt.', Locked = true;

    local procedure Initialize()
    begin
        if IsInitialized then
            exit;
        IsInitialized := true;
    end;

    [Test]
    procedure RunErrorsWhenPlaybookCodeMissing()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Playbook Msg Handler ori";
    begin
        // [SCENARIO] Playbook.Run errors when playbookCode is missing
        CreateArgument(TempArgument, '{}');

        asserterror Handler.ExecuteRun(TempArgument);
        Assert.ExpectedError('playbookCode');
    end;

    [Test]
    procedure RunErrorsForUnknownPlaybookCode()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Playbook Msg Handler ori";
    begin
        // [SCENARIO] Playbook.Run errors for a non-existent playbook code
        CreateArgument(TempArgument, '{"playbookCode": "DOES-NOT-EXIST"}');

        asserterror Handler.ExecuteRun(TempArgument);
        Assert.ExpectedError('DOES-NOT-EXIST');
    end;

    // Requires live MCP server — run manually only
    procedure RunEmptyPlaybookReturnsCompleted()
    var
        Playbook: Record "Playbook ori";
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Playbook Msg Handler ori";
        ResponseJson: JsonObject;
        Token: JsonToken;
    begin
        // [SCENARIO] Running a playbook with no steps completes successfully
        Initialize();
        CreateMinimalPlaybook(Playbook, 'PB-RUN-T1');

        CreateArgument(TempArgument, '{"playbookCode": "' + Playbook.Code + '"}');
        Handler.ExecuteRun(TempArgument);

        ResponseJson := TempArgument.GetResponseJson();
        ResponseJson.Get('status', Token);
        Assert.AreEqual('Success', Token.AsValue().AsText(), 'Status should be Success');
        ResponseJson.Get('playbookStatus', Token);
        Assert.AreEqual('Completed', Token.AsValue().AsText(), 'Empty playbook should complete');
        Assert.IsTrue(ResponseJson.Contains('instanceId'), 'Missing instanceId');
        Assert.IsTrue(ResponseJson.Contains('stepsExecuted'), 'Missing stepsExecuted');

        CleanupPlaybook(Playbook.Code);
    end;

    // Requires live MCP server — run manually only
    procedure RunAcceptsPlaybookCodeInSubject()
    var
        Playbook: Record "Playbook ori";
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Playbook Msg Handler ori";
        RequestJson: JsonObject;
        ResponseJson: JsonObject;
        Token: JsonToken;
    begin
        // [SCENARIO] Playbook.Run accepts playbookCode via Subject fallback
        Initialize();
        CreateMinimalPlaybook(Playbook, 'PB-RUN-T2');

        TempArgument.Init();
        TempArgument.Subject := Playbook.Code;
        TempArgument.Insert();
        RequestJson.ReadFrom('{}');
        TempArgument.SetRequestJson(RequestJson);

        Handler.ExecuteRun(TempArgument);

        ResponseJson := TempArgument.GetResponseJson();
        ResponseJson.Get('playbookCode', Token);
        Assert.AreEqual(Playbook.Code, Token.AsValue().AsText(), 'Should resolve code from Subject');

        CleanupPlaybook(Playbook.Code);
    end;

    // RunEmptyPlaybookReturnsCompleted and RunAcceptsPlaybookCodeInSubject
    // require a live MCP server (Runner → SeedWhoAmI → CallTool → session-starting log)
    // and cannot run in CI.  Kept as local-only manual tests below.

    [Test]
    procedure CurrentAlone_OverTexts_VerifiesAndRunsEachElement()
    var
        TempVerifyArgument: Record "Message Argument ori" temporary;
        TempRunArgument: Record "Message Argument ori" temporary;
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        VerifyHandler: Codeunit "Playbook Verify ori";
        Handler: Codeunit "Playbook Msg Handler ori";
        Fixture: Codeunit "Condition Response Msg ori";
        Answers: List of [Text];
        ResponseJson: JsonObject;
        Token: JsonToken;
        Sent: Text;
    begin
        // [SCENARIO #575] A repeating step with @_current on its own verifies, and the run sends the current element
        Lib.CreatePlaybook(CurrentCodeTok);
        // A repeating step reads its list from an earlier step: the scripted step 10 answers the two texts
        Answers.Add('{"status":"Success","result":["A","B"]}');
        Fixture.ResetScript();
        Fixture.Script('list', Answers);
        Lib.AddStep(CurrentCodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.ConditionResponse", '{"step":"list"}', 0, '', 0);
        Lib.AddStatusSuccessCondition(CurrentCodeTok, 10);
        Lib.AddStep(CurrentCodeTok, 20, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Content.Convert", '{"text":"@_current","output":"text"}', 10, 'result', 0);
        Lib.SetResultLogPaths(CurrentCodeTok, 20, 'text');
        Lib.AddStatusSuccessCondition(CurrentCodeTok, 20);
        Commit();

        CreateArgument(TempVerifyArgument, StrSubstNo(PlaybookRequestTok, CurrentCodeTok));
        VerifyHandler.ExecuteVerify(TempVerifyArgument);
        ResponseJson := TempVerifyArgument.GetResponseJson();
        ResponseJson.Get('status', Token);
        Assert.AreEqual('Success', Token.AsValue().AsText(), 'Verify answers');
        ResponseJson.Get('errorCount', Token);
        Assert.AreEqual(0, Token.AsValue().AsInteger(), 'No finding of severity error');

        CreateArgument(TempRunArgument, StrSubstNo(PlaybookRequestTok, CurrentCodeTok));
        Handler.ExecuteRun(TempRunArgument);
        ResponseJson := TempRunArgument.GetResponseJson();
        ResponseJson.Get('status', Token);
        Assert.AreEqual('Success', Token.AsValue().AsText(), 'The run was started');

        Instance.SetRange("Playbook Code", CurrentCodeTok);
        Instance.FindFirst();
        StepLog.SetRange("Instance ID", Instance.ID);
        StepLog.SetRange("Step No.", 20);
        Assert.AreEqual(2, StepLog.Count(), 'One iteration per element');
        StepLog.FindSet();
        Sent := StepLog.GetRequestSent();
        Assert.IsTrue(Sent.Contains('"text":"A"'), 'The first iteration sends A');
        StepLog.Next();
        Sent := StepLog.GetRequestSent();
        Assert.IsTrue(Sent.Contains('"text":"B"'), 'The second iteration sends B');
        Fixture.ResetScript();
        Lib.Cleanup(CurrentCodeTok);
    end;

    /// <summary>Paging injects skip/take into the outgoing request and preserves the caller payload.</summary>
    [Test]
    procedure Scenario_AC07_PagedStep_ReceivesItsOwnSkipAndTake()
    var
        Playbook: Record "Playbook ori";
        PlaybookStep: Record "Playbook Step ori";
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        Runner: Codeunit "Playbook Runner ori";
        InitialRequest: BigText;
        FinalResponse: BigText;
        InstanceId: Guid;
        Request: JsonObject;
        Value: JsonToken;
        InitialText: Text;
    begin
        // Story #68, AC07 | Time: independent of Today/WorkDate | Risk: dispatcher transaction boundary.
        Initialize();
        // [GIVEN] A self-created paged step with stale skip/take in its outgoing template.
        CreateMinimalPlaybook(Playbook, 'PB-GUARD-68');
        PlaybookStep.Init();
        PlaybookStep."Playbook Code" := Playbook.Code;
        PlaybookStep."Step No." := 10;
        PlaybookStep."Message Type" := "Message Type ori"::"Test.Orchestrator.Ask";
        PlaybookStep.Paged := true;
        PlaybookStep."Page Size" := 2;
        PlaybookStep.SetRequestTemplate('{"skip":99,"take":99,"marker":"outgoing"}');
        PlaybookStep.Insert(true);
        InitialText := '{"marker":"caller"}';
        InitialRequest.AddText(InitialText);
        Commit();
        // [WHEN] The real runner dispatches the only page (the fixture returns a total of 2, the page size).
        Runner.Run(Playbook.Code, InitialRequest, FinalResponse, InstanceId);
        // [THEN] Only the outgoing step request receives paging keys; its other fields survive.
        StepLog.Get(InstanceId, 10, 0);
        Assert.IsTrue(Request.ReadFrom(StepLog.GetRequestSent()), 'Valid logged page request');
        Request.Get('skip', Value);
        Assert.AreEqual(0, Value.AsValue().AsInteger(), 'First page starts at zero');
        Request.Get('take', Value);
        Assert.AreEqual(2, Value.AsValue().AsInteger(), 'Configured page size replaces stale take');
        Request.Get('marker', Value);
        Assert.AreEqual('outgoing', Value.AsValue().AsText(), 'Outgoing step template is preserved');
        Assert.IsTrue(Request.ReadFrom(StepLog.GetResponseReceived()), 'Valid fixture response');
        Request.Get('status', Value);
        Assert.AreEqual('Success', Value.AsValue().AsText(), 'The paged step returns a successful response');
        InitialRequest.GetSubText(InitialText, 1);
        Assert.AreEqual('{"marker":"caller"}', InitialText, 'Caller request remains unchanged');
        Instance.Get(InstanceId);
        Assert.AreEqual(1, Instance."Steps Executed", 'One dispatch for a total within one page');
        Assert.AreEqual(0, Instance."Steps Failed", 'The paged dispatch succeeds');
        Assert.AreEqual("Playbook Inst. Status ori"::Completed, Instance.Status, 'Paged step completes');
        // Remove only this test's owned playbook and execution records across committed dispatch.
        StepLog.SetRange("Instance ID", InstanceId);
        StepLog.DeleteAll(true);
        Instance.Delete(true);
        CleanupPlaybook(Playbook.Code);
        Commit();
    end;

    /// <summary>#442 AC1: a type that returns no total fails the paged step and the run, and names the step and the type.</summary>
    [Test]
    procedure PagedStep_TypeWithoutTotal_FailsNamingStepAndType()
    var
        Instance: Record "Playbook Instance ori";
        InstanceId: Guid;
    begin
        BuildPaged("Message Type ori"::"Help.Implementation.Get", '{"messageTypes":["Orchestrator.Playbook.Schedule"],"chapters":["parameters"]}');
        Lib.RunPlaybook(PagedCodeTok, InstanceId);
        AssertPageRefused(InstanceId, 0, 'Help.Implementation.Get');
        Assert.AreEqual(1, LogCount(InstanceId, 10), 'One page');
        Assert.AreEqual(0, LogCount(InstanceId, 20), 'No downstream step');
        Instance.Get(InstanceId);
        Assert.AreEqual(Instance.Status::Failed, Instance.Status, 'The run fails');
        Assert.IsTrue(Instance."Error Text".Contains(PagedError('Help.Implementation.Get')), 'The run names the reason: ' + Instance."Error Text");
        Lib.Cleanup(PagedCodeTok);
    end;

    /// <summary>#442 AC1: every value that is not a whole number from 0 to the largest Integer gets the refusal, never a conversion error.</summary>
    [Test]
    procedure PagedStep_TotalNotWholeNumber_Fails()
    var
        InstanceId: Guid;
        BadTotals: List of [Text];
        BadTotal: Text;
    begin
        BadTotals.AddRange('-', 'null', 'true', '{}', '[1]', '2.5', '-1', '2147483648', '1e40', '"abc"', '""', '" "', '"2.5"', '"1,000"');
        foreach BadTotal in BadTotals do begin
            BuildPagedAsk(BadTotal);
            Lib.RunPlaybook(PagedCodeTok, InstanceId);
            AssertPageRefused(InstanceId, 0, 'Test.Orchestrator.Ask');
            Assert.AreEqual(0, LogCount(InstanceId, 20), 'No downstream step for ' + BadTotal);
        end;
        Lib.Cleanup(PagedCodeTok);
    end;

    /// <summary>#442 AC1: a later page without the total fails; earlier work stays, the failure path runs, no further page is read.</summary>
    [Test]
    procedure PagedStep_LaterPageWithoutTotal_FailsAndFollowsFailurePath()
    var
        StepLog: Record "Playbook Step Log ori";
        Instance: Record "Playbook Instance ori";
        InstanceId: Guid;
    begin
        BuildPagedAsk('5|-|5');
        Lib.AddStep(PagedCodeTok, 40, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.ConditionResponse", '', 0, '', 0);
        Lib.SetNextSteps(PagedCodeTok, 10, 20, 40);
        Lib.SetNextSteps(PagedCodeTok, 20, 0, 0);
        Lib.RunPlaybook(PagedCodeTok, InstanceId);
        StepLog.Get(InstanceId, 10, 0);
        Assert.AreEqual(StepLog.Status::Completed, StepLog.Status, 'The first page stays completed');
        AssertPageRefused(InstanceId, 1, 'Test.Orchestrator.Ask');
        Assert.AreEqual(2, LogCount(InstanceId, 10), 'No page after the refused one');
        Assert.AreEqual(1, LogCount(InstanceId, 20), 'Downstream ran for the first page only');
        Assert.AreEqual(1, LogCount(InstanceId, 40), 'The failure path ran');
        Instance.Get(InstanceId);
        Assert.AreEqual(Instance.Status::Failed, Instance.Status, 'The run fails');
        Lib.Cleanup(PagedCodeTok);
    end;

    /// <summary>#442 AC2: a total of 0 is an empty result; the step completes and downstream runs once with the empty page, as before.</summary>
    [Test]
    procedure PagedStep_ZeroTotal_Completes()
    begin
        AssertPages('0', 1);
        AssertPages('"0"', 1);
    end;

    /// <summary>#442 AC3: the same pages, step log and downstream runs as before for a total as a number, as text or written with a decimal zero.</summary>
    [Test]
    procedure PagedStep_WholeTotal_ReadsEveryPage()
    begin
        AssertPages('2', 1);
        AssertPages('3|3', 2);
        AssertPages('5|5|5', 3);
        AssertPages('"5"|"5"|"5"', 3);
        AssertPages('5.0|5.0|5.0', 3);
    end;

    /// <summary>#442: the refusal is the same for a caller with the playbook permission sets only.</summary>
    [Test]
    procedure PagedStep_WithoutTotal_RestrictedPermissions()
    var
        LowerPermissions: Codeunit "Library - Lower Permissions";
        InstanceId: Guid;
    begin
        BuildPagedAsk('-');
        Commit();
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetExactPermissionSet('BIFROST Full ori');
        LowerPermissions.AddPermissionSet('BIFROST API ori');
        LowerPermissions.AddPermissionSet('BIFROST Orchestr ori');
        LowerPermissions.AddPermissionSet('BIFROST PlaybAdm ori');
        Lib.RunPlaybook(PagedCodeTok, InstanceId);
        LowerPermissions.StopLoggingNAVPermissions();
        LowerPermissions.SetOutsideO365Scope();
        AssertPageRefused(InstanceId, 0, 'Test.Orchestrator.Ask');
        Lib.Cleanup(PagedCodeTok);
    end;

    /// <summary>#442 AC5: the help says that a paged message type must return the total of all matching records.</summary>
    [Test]
    procedure Help_PagedStepsNeedTheTotal()
    var
        Help: Codeunit "Help ori";
        OverviewText: Text;
    begin
        OverviewText := Help.GetOverview();
        Assert.IsTrue(OverviewText.Contains('return the total of all matching records as a whole number, not the count of the page: in `noOfRecords`, or in `total` beside `skip` and `take`'), 'Execution semantics');
        Assert.IsTrue(OverviewText.Contains('| Paged | Paged | Boolean | Enable auto-paging (skip/take). The message type must return the total'), 'Field table');
    end;

    /// <summary>#604 AC2, AC5: without noOfRecords, total beside skip and take is the row count.</summary>
    [Test]
    procedure PagedStep_TotalBesideSkipAndTake_ReadsBothPages()
    var
        Instance: Record "Playbook Instance ori";
        InstanceId: Guid;
    begin
        BuildPagedExtra('-|-', '{"total":101,"skip":0,"take":100}', 100);
        Lib.RunPlaybook(PagedCodeTok, InstanceId);
        Instance.Get(InstanceId);
        Assert.AreEqual(Instance.Status::Completed, Instance.Status, 'The run completes: ' + Instance."Error Text");
        Assert.AreEqual(2, LogCount(InstanceId, 10), '101 rows are two pages of 100');
        Assert.AreEqual(2, LogCount(InstanceId, 20), 'Downstream ran for both pages');
        Lib.Cleanup(PagedCodeTok);
    end;

    /// <summary>#604 AC2: total without whole numbers in skip and take is not a row count.</summary>
    [Test]
    procedure PagedStep_TotalWithoutSkipAndTake_Refused()
    var
        InstanceId: Guid;
        Extras: List of [Text];
        Extra: Text;
    begin
        Extras.AddRange('{"total":101}', '{"total":101,"skip":0}', '{"total":101,"take":100}', '{"total":101,"skip":"x","take":100}', '{"total":101,"skip":0,"take":2.5}', '{"total":1.5,"skip":0,"take":100}', '{"skip":0,"take":100}');
        foreach Extra in Extras do begin
            BuildPagedExtra('-', Extra, 100);
            Lib.RunPlaybook(PagedCodeTok, InstanceId);
            AssertPageRefused(InstanceId, 0, 'Test.Orchestrator.Ask');
            Assert.AreEqual(0, LogCount(InstanceId, 20), 'No downstream step for ' + Extra);
        end;
        Lib.Cleanup(PagedCodeTok);
    end;

    /// <summary>#604 AC1: an invalid noOfRecords fails the page, also beside a valid total.</summary>
    [Test]
    procedure PagedStep_InvalidNoOfRecordsBesideTotal_Refused()
    var
        InstanceId: Guid;
    begin
        BuildPagedExtra('"abc"', '{"total":101,"skip":0,"take":100}', 100);
        Lib.RunPlaybook(PagedCodeTok, InstanceId);
        AssertPageRefused(InstanceId, 0, 'Test.Orchestrator.Ask');
        Assert.AreEqual(0, LogCount(InstanceId, 20), 'No downstream step');
        Lib.Cleanup(PagedCodeTok);
    end;

    /// <summary>#604 AC5: a total of 0 beside skip and take completes.</summary>
    [Test]
    procedure PagedStep_ZeroInTotal_Completes()
    var
        Instance: Record "Playbook Instance ori";
        InstanceId: Guid;
    begin
        BuildPagedExtra('-', '{"total":0,"skip":0,"take":100}', 100);
        Lib.RunPlaybook(PagedCodeTok, InstanceId);
        Instance.Get(InstanceId);
        Assert.AreEqual(Instance.Status::Completed, Instance.Status, 'The run completes: ' + Instance."Error Text");
        Assert.AreEqual(1, LogCount(InstanceId, 10), 'One page');
        Lib.Cleanup(PagedCodeTok);
    end;

    local procedure BuildPagedExtra(PageTotals: Text; PageExtra: Text; PageSize: Integer)
    var
        Step: Record "Playbook Step ori";
        Request: JsonObject;
        RequestText: Text;
    begin
        Request.Add('pageTotals', PageTotals);
        Request.Add('pageExtra', PageExtra);
        Request.WriteTo(RequestText);
        BuildPaged("Message Type ori"::"Test.Orchestrator.Ask", RequestText);
        Step.Get(PagedCodeTok, 10);
        Step."Page Size" := PageSize;
        Step.Modify(true);
    end;

    local procedure BuildPagedAsk(PageTotals: Text)
    var
        Request: JsonObject;
        RequestText: Text;
    begin
        Request.Add('pageTotals', PageTotals);
        Request.WriteTo(RequestText);
        BuildPaged("Message Type ori"::"Test.Orchestrator.Ask", RequestText);
    end;

    local procedure BuildPaged(MessageType: Enum "Message Type ori"; Template: Text)
    var
        Step: Record "Playbook Step ori";
    begin
        Lib.Cleanup(PagedCodeTok);
        Lib.CreatePlaybook(PagedCodeTok);
        Lib.AddStep(PagedCodeTok, 10, "Playbook Step Type ori"::Action, MessageType, Template, 0, '', 0);
        Lib.AddStep(PagedCodeTok, 20, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.ConditionResponse", '', 0, '', 0);
        Lib.SetNextSteps(PagedCodeTok, 10, 20, 0);
        Step.Get(PagedCodeTok, 10);
        Step.Paged := true;
        Step."Page Size" := 2;
        Step."Page Through Step No." := 20;
        Step.Modify(true);
    end;

    local procedure AssertPages(PageTotals: Text; ExpectedPages: Integer)
    var
        StepLog: Record "Playbook Step Log ori";
        Instance: Record "Playbook Instance ori";
        Request: JsonObject;
        Value: JsonToken;
        InstanceId: Guid;
        PageNo: Integer;
    begin
        BuildPagedAsk(PageTotals);
        Lib.RunPlaybook(PagedCodeTok, InstanceId);
        Instance.Get(InstanceId);
        Assert.AreEqual(Instance.Status::Completed, Instance.Status, PageTotals + ' completes: ' + Instance."Error Text");
        Assert.AreEqual(ExpectedPages, LogCount(InstanceId, 10), 'Pages for ' + PageTotals);
        Assert.AreEqual(ExpectedPages, LogCount(InstanceId, 20), 'Downstream runs for ' + PageTotals);
        for PageNo := 0 to ExpectedPages - 1 do begin
            StepLog.Get(InstanceId, 10, PageNo);
            Assert.AreEqual(StepLog.Status::Completed, StepLog.Status, 'Page completed');
            Assert.AreEqual('', StepLog."Error Text", 'No error on a completed page');
            Clear(Request);
            Request.ReadFrom(StepLog.GetRequestSent());
            Request.Get('skip', Value);
            Assert.AreEqual(PageNo * 2, Value.AsValue().AsInteger(), 'Page offset');
        end;
        Lib.Cleanup(PagedCodeTok);
    end;

    local procedure AssertPageRefused(InstanceId: Guid; PageNo: Integer; MessageTypeName: Text)
    var
        StepLog: Record "Playbook Step Log ori";
    begin
        StepLog.Get(InstanceId, 10, PageNo);
        Assert.AreEqual(StepLog.Status::Failed, StepLog.Status, 'The page fails: ' + StepLog.GetResponseReceived());
        Assert.AreEqual(PagedError(MessageTypeName), StepLog."Error Text", 'The refusal names the step and the message type');
    end;

    local procedure PagedError(MessageTypeName: Text): Text
    begin
        if GlobalLanguage() = 1039 then
            exit(StrSubstNo(PagedErrorIsTok, MessageTypeName));
        exit(StrSubstNo(PagedErrorEnTok, MessageTypeName));
    end;

    local procedure LogCount(InstanceId: Guid; StepNo: Integer): Integer
    var
        StepLog: Record "Playbook Step Log ori";
    begin
        StepLog.SetRange("Instance ID", InstanceId);
        StepLog.SetRange("Step No.", StepNo);
        exit(StepLog.Count());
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

    local procedure CreateMinimalPlaybook(var Playbook: Record "Playbook ori"; PlaybookCode: Code[20])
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
        Instance: Record "Playbook Instance ori";
    begin
        Instance.SetRange("Playbook Code", PlaybookCode);
        Instance.DeleteAll(true);
        if Playbook.Get(PlaybookCode) then
            Playbook.Delete(true);
    end;

    [Test]
    procedure M19_PlaybookRun_Refused()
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
        Refusal.AssertRefused("Message Type ori"::"Orchestrator.Playbook.Run", '{"playbookCode":"ORCH529"}', Database::"Playbook ori", true, 'Orch T Playbook ori', '{"playbookCode":"ORCH529-NONE"}', 'No playbook has the code ORCH529-NONE');
        Playbook.Get('ORCH529');
        Playbook.Delete(true);
    end;
}
