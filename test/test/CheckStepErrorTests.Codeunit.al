namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.TestLibraries.Utilities;
using System.Threading;

/// <summary>
/// Issue #106: a technical error inside a Check step (the message type raising an error or answering
/// status Error) is a failure of the step and of the run, never the answer "no". An answer of no and
/// an answer of yes keep their meaning. Every scenario runs in en-US (1033) and is-IS (1039).
/// Issue #461: the Stop with error step (scenarios Stop461_*).
/// </summary>
codeunit 96430 "Check Step Error Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        Lib: Codeunit "Playbook Test Library ori";
        RequestFormat1Tok: Label '{"reportId":%1,"expectedCount":1}', Locked = true;
        PlaybookCodeTok: Label 'CHK-106', Locked = true;
        FailingReportErrTxt: Label 'Deliberate failure from the test report.', Locked = true;
        ReportNotFoundTxt: Label 'not found', Locked = true;
        ReportNotFoundIsTxt: Label 'finnst ekki', Locked = true;
        AnsweredNoTxt: Label 'Check answered no.', Locked = true;
        AnsweredNoIsTxt: Label 'Athugun svaraði nei.', Locked = true;
        StopCodeTok: Label 'STOP-461', Locked = true;
        ChildCodeTok: Label 'STOP-461-C', Locked = true;
        StopInitialTok: Label '{"data":{"primaryKey":{"No_":"101001"}},"text":"abc","number":12.5,"date":"2026-12-24","flag":true,"nothing":null,"mail":"a@b","at":"see @_initial.text"}', Locked = true;
        DueDateTok: Label 'Due Date @_initial.date on document @_initial.data.primaryKey.No_ is not a working day.', Locked = true;
        DueDateFilledTok: Label 'Due Date 2026-12-24 on document 101001 is not a working day.', Locked = true;
        RunPrefix534EnTok: Label 'Step %1 failed: ', Locked = true;
        RunPrefix534IsTok: Label 'Skref %1 mistókst: ', Locked = true;
        More534EnTok: Label ' (%1 more)', Locked = true;
        More534IsTok: Label ' (%1 til viðbótar)', Locked = true;

    // #534 extends this codeunit because the test codeunit range is full.
    /// <summary>Issue #534: OneSeveralAndDuplicate.</summary>
    [Test]
    procedure Problems534_OneSeveralAndDuplicate()
    var
        LanguageId: Integer;
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        foreach LanguageId in Stop461Languages() do begin
            GlobalLanguage(LanguageId);
            AssertProblem534('[{"error":"Vendor is blocked.","parameter":"SECRET-PARAM","nextStep":"SECRET-NEXT","value":"SECRET-VALUE"}]', 'InvalidLine: Nothing created. Vendor is blocked.');
            AssertProblem534('[{"error":"Vendor is blocked."},{"error":"Vendor is blocked."}]', 'InvalidLine: Nothing created. Vendor is blocked.' + More534(1));
            AssertProblem534('[{},null,{"error":" "},{"message":"Readable problem."},{}]', 'InvalidLine: Nothing created. Readable problem.' + More534(4));
            AssertProblem534('["Plain problem.",{}]', 'InvalidLine: Nothing created. Plain problem.' + More534(1));
            AssertProblem534('[{"error":"","message":"Do not use fallback."},{"error":"Readable problem."}]', 'InvalidLine: Nothing created. Readable problem.' + More534(1));
            AssertProblem534('[{"error":{},"message":"Do not use fallback."},{"error":[1]},{"error":"Readable problem."}]', 'InvalidLine: Nothing created. Readable problem.' + More534(2));
        end;
        GlobalLanguage(PreviousLanguage);
    end;

    /// <summary>Issue #534: MissingEmptyAndMalformed.</summary>
    [Test]
    procedure Problems534_MissingEmptyAndMalformed()
    var
        Shape: Text;
        Shapes: List of [Text];
    begin
        Shapes.Add('[]');
        Shapes.Add('null');
        Shapes.Add('{}');
        Shapes.Add('"not an array"');
        Shapes.Add('5');
        Shapes.Add('true');
        Shapes.Add('[null,{},[],true,5,{"error":null},{"error":5},{"error":" "}]');
        foreach Shape in Shapes do
            AssertProblem534(Shape, 'InvalidLine: Nothing created');
        AssertProblem534('', 'InvalidLine: Nothing created');
    end;

    /// <summary>Issue #534: PunctuationAndExistingText.</summary>
    [Test]
    procedure Problems534_PunctuationAndExistingText()
    var
        Helper: Codeunit "Playbook JSON Helper ori";
        Headline: Text;
        Punctuation: Text;
        Marks: Text;
        ErrorText: Text;
        Suffix: Text;
    begin
        Marks := '.,!,?,:,;,…';
        foreach Punctuation in Marks.Split(',') do begin
            Headline := 'Headline' + Punctuation;
            Assert.IsTrue(Helper.IsErrorResponse('{"status":"Error","error":"' + Headline + '","errors":["First problem."]}', ErrorText), 'Error classified');
            Assert.AreEqual(Headline + ' First problem.', ErrorText, 'Existing punctuation kept');
        end;
        Suffix := More534(1);
        Assert.IsTrue(Helper.IsErrorResponse('{"status":"Error","error":"First problem. Already named.","errors":["First problem.",{}]}', ErrorText), 'Error classified');
        Assert.AreEqual('First problem. Already named.' + Suffix, ErrorText, 'No duplicate problem; count still present');
    end;

    /// <summary>Issue #534: SuccessAndCondition.</summary>
    [Test]
    procedure Problems534_SuccessAndCondition()
    var
        Helper: Codeunit "Playbook JSON Helper ori";
        ErrorText: Text;
        Headline: Text;
        Response: Text;
        LanguageId: Integer;
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        foreach LanguageId in Stop461Languages() do begin
            GlobalLanguage(LanguageId);
            Lib.CreatePlaybook('X534');
            Lib.AddStep('X534', 150, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.ConditionResponse", '{"step":"X534"}', 0, '', 0);
            Lib.AddSuccessCondition('X534', 150, 'validationResult', 'Ready');
            Response := '{"status":"Success","validationResult":"NotReady"';
            Headline := Helper.DescribeStepFailure(Response + '}', 'X534', 150, "Playbook Cond. Type ori"::Success);
            Response += ',"errors":["Vendor is blocked.",{}]}';
            Assert.IsFalse(Helper.IsErrorResponse(Response, ErrorText), 'Success remains a success answer');
            Assert.AreEqual('', ErrorText, 'Success classifier leaves error empty');
            Assert.AreEqual(Headline + ' Vendor is blocked.' + More534(1), Helper.DescribeStepFailure(Response, 'X534', 150, "Playbook Cond. Type ori"::Success), 'The failed condition also names the problem');
            Lib.Cleanup('X534');
        end;
        GlobalLanguage(PreviousLanguage);
    end;

    /// <summary>Issue #534: LongProblemKeepsHeadlineAndCount.</summary>
    [Test]
    procedure Problems534_LongProblemKeepsHeadlineAndCount()
    var
        LanguageId: Integer;
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        foreach LanguageId in Stop461Languages() do begin
            GlobalLanguage(LanguageId);
            RunProblem534(false, false, PadStr('', 3000, 'x'));
        end;
        GlobalLanguage(PreviousLanguage);
    end;

    /// <summary>Issue #534: RunAndConditionSurfaces.</summary>
    [Test]
    procedure Problems534_RunAndConditionSurfaces()
    var
        LanguageId: Integer;
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        foreach LanguageId in Stop461Languages() do begin
            GlobalLanguage(LanguageId);
            RunProblem534(false, false, 'Vendor is blocked.');
            RunProblem534(true, false, 'Vendor is blocked.');
            RunProblem534(false, true, 'Vendor is blocked.');
        end;
        GlobalLanguage(PreviousLanguage);
    end;

    /// <summary>Issue #534: RestrictedCaller.</summary>
    [Test]
    procedure Problems534_RestrictedCaller()
    begin
        RunProblem534(false, false, 'Vendor is blocked.', true);
    end;

    /// <summary>Issue #534: ResumeSurfaces.</summary>
    [Test]
    procedure Problems534_ResumeSurfaces()
    var
        LanguageId: Integer;
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        foreach LanguageId in Stop461Languages() do begin
            GlobalLanguage(LanguageId);
            RunProblem534(false, false, 'Vendor is blocked.', false, true);
        end;
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure AssertProblem534(ErrorsJson: Text; Expected: Text)
    var
        Helper: Codeunit "Playbook JSON Helper ori";
        Response: Text;
        ErrorText: Text;
    begin
        Response := '{"status":"Error","code":"InvalidLine","error":"Nothing created"';
        if ErrorsJson <> '' then
            Response += ',"errors":' + ErrorsJson;
        Response += '}';
        Assert.IsTrue(Helper.IsErrorResponse(Response, ErrorText), 'Refusal remains a failure');
        Assert.AreEqual(Expected, ErrorText, 'First readable problem only; no parameter, value or nextStep');
    end;

    /// <summary>Issue #534: exact problem budget and overflowing headline remain safe.</summary>
    [Test]
    procedure Problems534_LengthBoundaries()
    var
        Helper: Codeunit "Playbook JSON Helper ori";
        Response: JsonObject;
        Problems: JsonArray;
        ResponseText: Text;
        ErrorText: Text;
        Headline: Text;
        LanguageId: Integer;
        PreviousLanguage: Integer;
        ProblemLength: Integer;
        Boundary: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        foreach LanguageId in Stop461Languages() do begin
            GlobalLanguage(LanguageId);
            Clear(Response);
            Clear(Problems);
            Response.Add('status', 'Error');
            Response.Add('error', 'Headline');
            Problems.Add(PadStr('', 3000, 'x'));
            Problems.Add('Other');
            Response.Add('errors', Problems);
            Response.WriteTo(ResponseText);
            Assert.IsTrue(Helper.IsErrorResponse(ResponseText, ErrorText), 'Long problem classified');
            Boundary := StrLen(ErrorText) - StrLen('Headline. ') - StrLen(More534(1));
            for ProblemLength := Boundary - 1 to Boundary + 1 do begin
                Clear(Problems);
                Problems.Add(PadStr('', ProblemLength, 'x'));
                Problems.Add('Other');
                Response.Replace('errors', Problems);
                Response.WriteTo(ResponseText);
                Assert.IsTrue(Helper.IsErrorResponse(ResponseText, ErrorText), 'Boundary problem classified');
                Assert.AreEqual('Headline. ' + PadStr('', Minimum534(ProblemLength, Boundary), 'x') + More534(1), ErrorText, 'Only the problem is shortened at the exact budget');
            end;
            Headline := PadStr('', 2050, 'H');
            Response.Replace('error', Headline);
            Response.WriteTo(ResponseText);
            Assert.IsTrue(Helper.IsErrorResponse(ResponseText, ErrorText), 'Oversized headline classified');
            Assert.AreEqual(Headline, ErrorText, 'An oversized headline keeps the existing downstream truncation behavior');
        end;
        GlobalLanguage(PreviousLanguage);
    end;

    /// <summary>Issue #534 amendment: a contained first problem keeps its complete count at the actual run-prefix boundary.</summary>
    [Test]
    procedure Problems534_ContainedProblemBoundary()
    var
        Helper: Codeunit "Playbook JSON Helper ori";
        Response: JsonObject;
        Problems: JsonArray;
        ResponseText: Text;
        ErrorText: Text;
        Headline: Text;
        Prefix: Text;
        StepNo: Integer;
        StepNumbers: List of [Integer];
        Boundary: Integer;
        HeadlineLength: Integer;
        LanguageId: Integer;
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        StepNumbers.Add(150);
        StepNumbers.Add(-2147483647 - 1);
        foreach LanguageId in Stop461Languages() do begin
            GlobalLanguage(LanguageId);
            foreach StepNo in StepNumbers do begin
                if LanguageId = 1039 then
                    Prefix := StrSubstNo(RunPrefix534IsTok, StepNo)
                else
                    Prefix := StrSubstNo(RunPrefix534EnTok, StepNo);
                Boundary := 2048 - StrLen(Prefix) - StrLen(More534(1));
                for HeadlineLength := Boundary - 1 to Boundary + 1 do begin
                    Headline := PadStr('First problem.', HeadlineLength, 'H');
                    Clear(Response);
                    Clear(Problems);
                    Response.Add('status', 'Error');
                    Response.Add('error', Headline);
                    Problems.Add('First problem.');
                    Problems.Add('Other problem.');
                    Response.Add('errors', Problems);
                    Response.WriteTo(ResponseText);
                    Assert.IsTrue(Helper.IsErrorResponse(ResponseText, ErrorText, StepNo), 'Contained problem classified');
                    if HeadlineLength <= Boundary then begin
                        Assert.AreEqual(Headline + More534(1), ErrorText, 'The whole headline and whole count fit with the actual prefix');
                        Assert.IsTrue(StrLen(Prefix + ErrorText) <= 2048, 'The complete run text fits');
                    end else
                        Assert.AreEqual(Headline, ErrorText, 'Insufficient space keeps the headline without a partial count');
                    Assert.AreEqual(ErrorText, Helper.DescribeStepFailure(ResponseText, 'X534', StepNo, "Playbook Cond. Type ori"::Success), 'Both error entry points use the same budget');
                    if StepNo = -2147483647 - 1 then begin
                        Assert.IsTrue(Helper.IsErrorResponse(ResponseText, ErrorText), 'The original helper signature remains supported');
                        if HeadlineLength <= Boundary then
                            Assert.AreEqual(Headline + More534(1), ErrorText, 'Unknown step keeps a whole suffix with the conservative budget')
                        else
                            Assert.AreEqual(Headline, ErrorText, 'Unknown step never cuts the count mid-token');
                    end;
                end;
            end;
        end;
        GlobalLanguage(PreviousLanguage);
    end;

    /// <summary>Issue #534 amendment: the reported long-headline cases survive Run, Resume, GetRun and the run card.</summary>
    [Test]
    procedure Problems534_ContainedProblemSurfaces()
    var
        Headline: Text;
        LanguageId: Integer;
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        foreach LanguageId in Stop461Languages() do begin
            GlobalLanguage(LanguageId);
            if LanguageId = 1039 then
                Headline := PadStr('First problem.', 2011, 'H')
            else
                Headline := PadStr('First problem.', 2020, 'H');
            RunProblem534(false, false, 'First problem.', false, false, Headline);
            RunProblem534(false, true, 'First problem.', false, false, Headline);
            RunProblem534(false, false, 'First problem.', false, true, Headline);
        end;
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure Minimum534(First: Integer; Second: Integer): Integer
    begin
        if First < Second then
            exit(First);
        exit(Second);
    end;

    /// <summary>Issue #534: errors in a successful answer do not fail a step, including a Check answering no.</summary>
    [Test]
    procedure Problems534_SuccessAndAnsweredNo()
    var
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        Fixture: Codeunit "Condition Response Msg ori";
        Answers: List of [Text];
        InstanceId: Guid;
        StepType: Enum "Playbook Step Type ori";
        Ordinal: Integer;
        LanguageId: Integer;
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        Answers.Add('{"status":"Success","errors":["A problem.","Another."]}');
        foreach LanguageId in Stop461Languages() do begin
            GlobalLanguage(LanguageId);
            foreach Ordinal in StepType.Ordinals() do begin
                StepType := "Playbook Step Type ori".FromInteger(Ordinal);
                Lib.CreatePlaybook('X534');
                Lib.AddStep('X534', 150, StepType, "Message Type ori"::"Test.Orchestrator.ConditionResponse", '{"step":"X534"}', 0, '', 0);
                if StepType = StepType::Check then
                    Lib.AddSuccessCondition('X534', 150, 'status', 'No');
                Fixture.Script('X534', Answers);
                Lib.RunPlaybook('X534', InstanceId);
                Instance.Get(InstanceId);
                Assert.AreEqual(Instance.Status::Completed, Instance.Status, 'Successful step or answered-no Check completes run');
                Assert.AreEqual('', Instance."Error Text", 'No run error');
                StepLog.SetRange("Instance ID", InstanceId);
                StepLog.FindFirst();
                Assert.AreEqual('', StepLog."Error Text", 'No step error');
                Fixture.ResetScript();
                Lib.Cleanup('X534');
            end;
        end;
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure More534(Count: Integer): Text
    begin
        if GlobalLanguage() = 1039 then
            exit(StrSubstNo(More534IsTok, Count));
        exit(StrSubstNo(More534EnTok, Count));
    end;

    local procedure RunProblem534(ConditionFailure: Boolean; CheckStep: Boolean; FirstProblem: Text)
    begin
        RunProblem534(ConditionFailure, CheckStep, FirstProblem, false);
    end;

    local procedure RunProblem534(ConditionFailure: Boolean; CheckStep: Boolean; FirstProblem: Text; Restricted: Boolean)
    begin
        RunProblem534(ConditionFailure, CheckStep, FirstProblem, Restricted, false);
    end;

    local procedure RunProblem534(ConditionFailure: Boolean; CheckStep: Boolean; FirstProblem: Text; Restricted: Boolean; WaitFirst: Boolean)
    begin
        RunProblem534(ConditionFailure, CheckStep, FirstProblem, Restricted, WaitFirst, '');
    end;

    local procedure RunProblem534(ConditionFailure: Boolean; CheckStep: Boolean; FirstProblem: Text; Restricted: Boolean; WaitFirst: Boolean; Headline: Text)
    var
        TempArgument: Record "Message Argument ori" temporary;
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        Step: Record "Playbook Step ori";
        Fixture: Codeunit "Condition Response Msg ori";
        Handler: Codeunit "Playbook Msg Handler ori";
        ConfirmHandler: Codeunit "Playbook Confirm Handler ori";
        Helper: Codeunit "Playbook JSON Helper ori";
        Lower: Codeunit "Library - Lower Permissions";
        Card: TestPage "Playbook Instance Card ori";
        Request: JsonObject;
        Response: JsonObject;
        Problems: JsonArray;
        Answer: JsonObject;
        Answers: List of [Text];
        InstanceId: Guid;
        AnswerText: Text;
        ExpectedStep: Text;
        ExpectedRun: Text;
    begin
        Lib.CreatePlaybook('X534');
        if WaitFirst then begin
            Lib.AddStep('X534', 100, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.ConditionResponse", '{}', 0, '', 0);
            Step.Get('X534', 100);
            Step."Step Kind" := Step."Step Kind"::WaitForConfirmation;
            Step."Confirmation Title" := 'X534 confirm';
            Step.Modify();
        end;
        if CheckStep then
            Lib.AddStep('X534', 150, "Playbook Step Type ori"::Check, "Message Type ori"::"Test.Orchestrator.ConditionResponse", '{"step":"X534"}', 0, '', 0)
        else
            Lib.AddStep('X534', 150, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.ConditionResponse", '{"step":"X534"}', 0, '', 0);
        if ConditionFailure then begin
            Answer.Add('status', 'Success');
            Answer.Add('validationResult', 'NotReady');
            Lib.AddSuccessCondition('X534', 150, 'validationResult', 'Ready');
        end else begin
            Lib.AddStatusSuccessCondition('X534', 150);
            Answer.Add('status', 'Error');
            Answer.Add('code', 'InvalidLine');
            Answer.Add('error', 'Nothing created');
        end;
        if Headline <> '' then begin
            Answer.Remove('code');
            Answer.Replace('error', Headline);
        end;
        Problems.Add(FirstProblem);
        Problems.Add(FirstProblem);
        Answer.Add('errors', Problems);
        Answer.WriteTo(AnswerText);
        ExpectedStep := Helper.DescribeStepFailure(AnswerText, 'X534', 150, "Playbook Cond. Type ori"::Success);
        if Headline <> '' then
            Assert.AreEqual(Headline + More534(1), ExpectedStep, 'Reported long headline keeps the entire remaining-problem count');
        Answers.Add(AnswerText);
        Fixture.Script('X534', Answers);
        Request.Add('playbookCode', 'X534');
        Request.Add('ignoreWarnings', true);
        TempArgument.Init();
        // Reusing this argument for Resume/GetRun requires a persisted temporary row:
        // Foundation's ModifyIfExists deliberately does nothing when ID is empty.
        TempArgument.ID := CreateGuid();
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
        Commit();
        if Restricted then begin
            Lower.SetExactPermissionSet('BIFROST Full ori');
            Lower.AddPermissionSet('BIFROST API ori');
            Lower.AddPermissionSet('BIFROST Orchestr ori');
        end;
        Handler.ExecuteRun(TempArgument);
        Response := TempArgument.GetResponseJson();
        Evaluate(InstanceId, Response.GetText('instanceId'));
        Instance.Get(InstanceId);
        if Restricted then
            Lower.SetOutsideO365Scope();
        if WaitFirst then begin
            Assert.AreEqual(Instance.Status::"Waiting for Confirmation", Instance.Status, 'Run waits before failing step');
            Clear(Request);
            Request.Add('instanceId', Format(InstanceId, 0, 4));
            Request.Add('decision', 'confirm');
            TempArgument.SetRequestJson(Request);
            ConfirmHandler.ExecuteResume(TempArgument);
            Response := TempArgument.GetResponseJson();
            Instance.Get(InstanceId);
        end;
        Assert.AreEqual(Instance.Status::Failed, Instance.Status, 'Run failed: ' + Format(Response));
        StepLog.SetRange("Instance ID", InstanceId);
        StepLog.SetRange("Step No.", 150);
        StepLog.FindFirst();
        Assert.AreEqual(ExpectedStep, StepLog."Error Text", 'Step text stored without losing the tail');
        Assert.AreEqual(More534(1), CopyStr(StepLog."Error Text", StrLen(StepLog."Error Text") - StrLen(More534(1)) + 1), 'Count kept');
        if GlobalLanguage() = 1039 then
            ExpectedRun := 'Skref 150 mistókst: ' + ExpectedStep
        else
            ExpectedRun := 'Step 150 failed: ' + ExpectedStep;
        Assert.AreEqual(ExpectedRun, Instance."Error Text", 'Run keeps the same headline and problem/count tail');
        Assert.IsTrue(StrLen(ExpectedRun) <= 2048, 'Run fits its field');
        Assert.AreEqual(ExpectedRun, Response.GetText('error'), 'Run or Resume response');
        if not WaitFirst then
            Assert.AreEqual(150, Response.GetInteger('failedStepNo'), 'Run names the failed step');
        Clear(Request);
        Request.Add('instanceId', Format(InstanceId, 0, 4));
        TempArgument.SetRequestJson(Request);
        ConfirmHandler.ExecuteGetRun(TempArgument);
        Response := TempArgument.GetResponseJson();
        Assert.AreEqual(ExpectedRun, Response.GetText('error'), 'GetRun response');
        Card.OpenView();
        Card.GoToRecord(Instance);
        Card."Error Text".AssertEquals(ExpectedRun);
        Card.Close();
        Fixture.ResetScript();
        Lib.Cleanup('X534');
    end;

    // ---- the error classifier --------------------------------------------------------------

    /// <summary>A refusal with a code and an Icelandic error text keeps both.</summary>
    [Test]
    procedure ErrorResponseKeepsCodeAndError()
    var
        JsonHelper: Codeunit "Playbook JSON Helper ori";
        ErrorText: Text;
    begin
        // [GIVEN] A refusal shaped like the one in issue 106
        // [WHEN] It is classified
        // [THEN] It is an error and its text names the code and the error
        Assert.IsTrue(JsonHelper.IsErrorResponse('{"status":"Error","code":"RecordNotFound","error":"Bifröst mállíkanið \"HAIKU\" fannst ekki.","parameter":"roleCode"}', ErrorText), 'refusal is an error');
        Assert.AreEqual('RecordNotFound: Bifröst mállíkanið "HAIKU" fannst ekki.', ErrorText, 'code and error kept');
    end;

    /// <summary>A plain Error answer without a code gives just the error text; message is the fallback key.</summary>
    [Test]
    procedure ErrorResponseWithoutCodeUsesErrorOrMessage()
    var
        JsonHelper: Codeunit "Playbook JSON Helper ori";
        ErrorText: Text;
    begin
        Assert.IsTrue(JsonHelper.IsErrorResponse('{"status":"Error","error":"Boom"}', ErrorText), 'error key');
        Assert.AreEqual('Boom', ErrorText, 'error text');
        Assert.IsTrue(JsonHelper.IsErrorResponse('{"status":"error","message":"Bang"}', ErrorText), 'message key, any case');
        Assert.AreEqual('Bang', ErrorText, 'message text');
        Assert.IsTrue(JsonHelper.IsErrorResponse('{"status":"Refused"}', ErrorText), 'status alone');
        Assert.AreEqual('Refused', ErrorText, 'status becomes the text');
    end;

    /// <summary>Success, other statuses without an error text, missing status and non-JSON are not errors.</summary>
    [Test]
    procedure NonErrorResponsesAreNotErrors()
    var
        JsonHelper: Codeunit "Playbook JSON Helper ori";
        ErrorText: Text;
    begin
        Assert.IsFalse(JsonHelper.IsErrorResponse('{"status":"Success","noOfRecords":0}', ErrorText), 'Success');
        Assert.AreEqual('', ErrorText, 'no text on Success');
        Assert.IsFalse(JsonHelper.IsErrorResponse('{"status":"Replaced","id":"x"}', ErrorText), 'Replaced is a success answer');
        Assert.IsFalse(JsonHelper.IsErrorResponse('{"result":[]}', ErrorText), 'no status');
        Assert.IsFalse(JsonHelper.IsErrorResponse('not json', ErrorText), 'not JSON');
        Assert.IsFalse(JsonHelper.IsErrorResponse('', ErrorText), 'empty');
        Assert.IsFalse(JsonHelper.IsErrorResponse('{"status":"Success","error":"ignored"}', ErrorText), 'Success wins');
    end;

    /// <summary>An errored iteration counts in failed and errored, never in checkFailed.</summary>
    [Test]
    procedure ErroredIterationsAreCountedApartFromNo()
    var
        Workspace: Codeunit "Playbook Workspace ori";
        ItemObj: JsonObject;
        Result: Text;
    begin
        Workspace.Reset();
        Workspace.BeginRun('P', 'desc', CreateGuid());
        ItemObj.Add('no', '10000');

        Workspace.RecordIteration(30, 0, 'Completed', ItemObj.AsToken(), '', false);
        Workspace.RecordIteration(30, 1, 'CheckFailed', ItemObj.AsToken(), 'Check answered no.', false);
        Workspace.RecordIteration(30, 2, 'Errored', ItemObj.AsToken(), 'RecordNotFound: gone', false);

        Workspace.GetValue('_steps.30.items.total', Result);
        Assert.AreEqual('3', Result, 'items.total');
        Workspace.GetValue('_steps.30.items.checkFailed', Result);
        Assert.AreEqual('1', Result, 'checkFailed means only answered no');
        Workspace.GetValue('_steps.30.items.errored', Result);
        Assert.AreEqual('1', Result, 'items.errored');
        Workspace.GetValue('_steps.30.items.failed', Result);
        Assert.AreEqual('1', Result, 'an errored item is a failed item');
        Workspace.GetValue('_steps.30.failures[1].outcome', Result);
        Assert.AreEqual('Errored', Result, 'the failure list tells the two apart');
        Workspace.GetValue('_steps.30.failures[1].error', Result);
        Assert.AreEqual('RecordNotFound: gone', Result, 'error text carried');
    end;

    // ---- single Check step -----------------------------------------------------------------

    [Test]
    procedure SingleCheck_ErrorAnswer_FailsStepAndRun()
    begin
        VerifySingleCheckErrorAnswer(1033);
    end;

    [Test]
    procedure SingleCheck_ErrorAnswer_FailsStepAndRun_Icelandic()
    begin
        VerifySingleCheckErrorAnswer(1039);
    end;

    [Test]
    procedure SingleCheck_RaisedError_FailsStepAndRun()
    begin
        VerifySingleCheckRaisedError(1033, ReportNotFoundTxt);
    end;

    [Test]
    procedure SingleCheck_RaisedError_FailsStepAndRun_Icelandic()
    begin
        VerifySingleCheckRaisedError(1039, ReportNotFoundIsTxt);
    end;

    [Test]
    procedure SingleCheck_AnsweredNo_DoesNotFailTheRun()
    begin
        VerifySingleCheckAnswer(1033, 'NoSuchStatus', AnsweredNoTxt);
    end;

    [Test]
    procedure SingleCheck_AnsweredNo_DoesNotFailTheRun_Icelandic()
    begin
        VerifySingleCheckAnswer(1039, 'NoSuchStatus', AnsweredNoIsTxt);
    end;

    [Test]
    procedure SingleCheck_AnsweredYes_Completes()
    begin
        VerifySingleCheckAnswer(1033, 'Success', '');
    end;

    [Test]
    procedure SingleCheck_AnsweredYes_Completes_Icelandic()
    begin
        VerifySingleCheckAnswer(1039, 'Success', '');
    end;

    // ---- forEach Check step ----------------------------------------------------------------

    [Test]
    procedure ForEachCheck_ErrorAnswers_AreFailuresNotNo()
    begin
        VerifyForEachCheckErrors(1033);
    end;

    [Test]
    procedure ForEachCheck_ErrorAnswers_AreFailuresNotNo_Icelandic()
    begin
        VerifyForEachCheckErrors(1039);
    end;

    [Test]
    procedure ForEachCheck_RaisedErrors_AreFailuresNotNo()
    begin
        VerifyForEachCheckRaisedErrors(1033, ReportNotFoundTxt);
    end;

    [Test]
    procedure ForEachCheck_RaisedErrors_AreFailuresNotNo_Icelandic()
    begin
        VerifyForEachCheckRaisedErrors(1039, ReportNotFoundIsTxt);
    end;

    [Test]
    procedure ForEachCheck_AnsweredNo_IsCheckFailedAndDoesNotFailTheRun()
    begin
        VerifyForEachCheckAnswer(1033, 'NoSuchStatus', AnsweredNoTxt);
    end;

    [Test]
    procedure ForEachCheck_AnsweredNo_IsCheckFailedAndDoesNotFailTheRun_Icelandic()
    begin
        VerifyForEachCheckAnswer(1039, 'NoSuchStatus', AnsweredNoIsTxt);
    end;

    [Test]
    procedure ForEachCheck_AnsweredYes_Succeeds()
    begin
        VerifyForEachCheckAnswer(1033, 'Success', '');
    end;

    [Test]
    procedure ForEachCheck_AnsweredYes_Succeeds_Icelandic()
    begin
        VerifyForEachCheckAnswer(1039, 'Success', '');
    end;

    /// <summary>An Action step keeps its rule: an error answer without a Success condition is not changed by #106.</summary>
    [Test]
    procedure ActionStep_ErrorAnswerWithSuccessCondition_StillFails()
    var
        Instance: Record "Playbook Instance ori";
        InstanceId: Guid;
    begin
        Lib.CreatePlaybook(PlaybookCodeTok);
        Lib.AddStep(PlaybookCodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.Report.Run", FailingReportRequest(), 0, '', 0);
        Lib.AddSuccessCondition(PlaybookCodeTok, 10, 'status', 'Success');

        Lib.RunPlaybook(PlaybookCodeTok, InstanceId);

        Instance.Get(InstanceId);
        Assert.AreEqual(Instance.Status::Failed, Instance.Status, 'An Action with a false Success condition fails the run');
        Assert.AreEqual(1, Instance."Steps Failed", 'One step failed');
        Lib.Cleanup(PlaybookCodeTok);
    end;

    local procedure VerifySingleCheckErrorAnswer(LanguageId: Integer)
    var
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        Workspace: Codeunit "Playbook Workspace ori";
        InstanceId: Guid;
        PreviousLanguage: Integer;
        Result: Text;
    begin
        // [SCENARIO] A Check step whose message type answers status Error is Failed and fails the run
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        // [GIVEN] A Check step with a Success condition, calling a report that always fails
        Lib.CreatePlaybook(PlaybookCodeTok);
        Lib.AddStep(PlaybookCodeTok, 10, "Playbook Step Type ori"::Check, "Message Type ori"::"Orchestrator.Report.Run", FailingReportRequest(), 0, '', 0);
        Lib.AddSuccessCondition(PlaybookCodeTok, 10, 'status', 'Success');
        // [WHEN] The playbook runs
        Lib.RunPlaybook(PlaybookCodeTok, InstanceId);
        // [THEN] The run and the step failed, and the error text is on the step log
        Instance.Get(InstanceId);
        Assert.AreEqual(Instance.Status::Failed, Instance.Status, 'The run fails');
        Assert.AreEqual(1, Instance."Steps Failed", 'StepsFailed counts the Check');
        StepLog.Get(InstanceId, 10, 0);
        Assert.AreEqual(StepLog.Status::Failed, StepLog.Status, 'Step log status is Failed, not Cancelled');
        Assert.IsTrue(StepLog."Error Text".Contains(FailingReportErrTxt), 'The error text is on the step log: ' + StepLog."Error Text");
        Assert.IsFalse(StepLog."Error Text".Contains(AnsweredNoTxt), 'It is not recorded as an answer of no');
        Workspace.GetValue('_steps.10.status', Result);
        Assert.AreEqual('Failed', Result, '_steps status');
        Workspace.GetValue('_run.stepsFailed', Result);
        Assert.AreEqual('1', Result, '_run.stepsFailed');
        Lib.Cleanup(PlaybookCodeTok);
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure VerifySingleCheckRaisedError(LanguageId: Integer; ExpectedText: Text)
    var
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        InstanceId: Guid;
        PreviousLanguage: Integer;
    begin
        // [SCENARIO] A Check step whose message type raises an error shows the localized error text
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        Lib.CreatePlaybook(PlaybookCodeTok);
        Lib.AddStep(PlaybookCodeTok, 10, "Playbook Step Type ori"::Check, "Message Type ori"::"Orchestrator.Report.Run", '{"reportId":999999999,"expectedCount":1}', 0, '', 0);
        Lib.AddSuccessCondition(PlaybookCodeTok, 10, 'status', 'Success');
        Lib.RunPlaybook(PlaybookCodeTok, InstanceId);
        Instance.Get(InstanceId);
        Assert.AreEqual(Instance.Status::Failed, Instance.Status, 'The run fails');
        Assert.AreEqual(1, Instance."Steps Failed", 'StepsFailed counts the Check');
        StepLog.Get(InstanceId, 10, 0);
        Assert.AreEqual(StepLog.Status::Failed, StepLog.Status, 'Step log status is Failed');
        Assert.IsTrue(HasReportNotFoundText(StepLog."Error Text", ExpectedText), 'Report-not-found text expected (' + ExpectedText + ') got: ' + StepLog."Error Text");
        Lib.Cleanup(PlaybookCodeTok);
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure VerifySingleCheckAnswer(LanguageId: Integer; ConditionValue: Text[250]; ExpectedLogText: Text)
    var
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        InstanceId: Guid;
        PreviousLanguage: Integer;
    begin
        // [SCENARIO] A Check step that gets a Success answer evaluates its Success condition; no or yes, the run does not fail
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        Lib.CreatePlaybook(PlaybookCodeTok);
        Lib.AddStep(PlaybookCodeTok, 10, "Playbook Step Type ori"::Check, "Message Type ori"::"Help.Implementation.Get", HelpRequest(), 0, '', 0);
        Lib.AddSuccessCondition(PlaybookCodeTok, 10, 'status', ConditionValue);
        Lib.RunPlaybook(PlaybookCodeTok, InstanceId);
        Instance.Get(InstanceId);
        Assert.AreEqual(Instance.Status::Completed, Instance.Status, 'An answer never fails the run');
        Assert.AreEqual(0, Instance."Steps Failed", 'No step failed');
        StepLog.Get(InstanceId, 10, 0);
        Assert.AreEqual(StepLog.Status::Completed, StepLog.Status, 'Step log status');
        Assert.AreEqual('', StepLog."Error Text", 'An answer is not an error: Error Text stays empty');
        Assert.AreEqual(ExpectedLogText, StepLog."Outcome Note", 'Step log tells no from yes');
        Lib.Cleanup(PlaybookCodeTok);
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure VerifyForEachCheckErrors(LanguageId: Integer)
    var
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        Workspace: Codeunit "Playbook Workspace ori";
        InstanceId: Guid;
        PreviousLanguage: Integer;
        Result: Text;
        Total: Integer;
    begin
        // [SCENARIO] Every iteration of a forEach Check whose type answers status Error is Failed and counted as errored
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        // [GIVEN] A forEach Check with a Success condition over the sample report layouts, calling a failing report
        Lib.CreatePlaybook(PlaybookCodeTok);
        Lib.AddLayoutSourceStep(PlaybookCodeTok, 10);
        Lib.AddStep(PlaybookCodeTok, 30, "Playbook Step Type ori"::Check, "Message Type ori"::"Orchestrator.Report.Run", FailingReportRequest(), 10, 'layouts', 0);
        Lib.AddSuccessCondition(PlaybookCodeTok, 30, 'status', 'Success');
        // [WHEN] The playbook runs
        Lib.RunPlaybook(PlaybookCodeTok, InstanceId);
        // [THEN] The iterations failed, the error text is on the log and the run failed
        Instance.Get(InstanceId);
        Workspace.GetValue('_steps.30.items.total', Result);
        Evaluate(Total, Result);
        Assert.IsTrue(Total > 0, 'The check iterated');
        Assert.AreEqual(Instance.Status::Failed, Instance.Status, 'The run fails');
        Assert.AreEqual(Total, Instance."Steps Failed", 'Every iteration is a failed step');
        StepLog.Get(InstanceId, 30, 0);
        Assert.AreEqual(StepLog.Status::Failed, StepLog.Status, 'Iteration status is Failed, not Cancelled');
        Assert.IsTrue(StepLog."Error Text".Contains(FailingReportErrTxt), 'The error text is on the iteration log: ' + StepLog."Error Text");
        Workspace.GetValue('_steps.30.items.errored', Result);
        Assert.AreEqual(Format(Total), Result, 'items.errored');
        Assert.IsFalse(Workspace.GetValue('_steps.30.items.checkFailed', Result), 'checkFailed means only answered no');
        Workspace.GetValue('_steps.30.failures[0].error', Result);
        Assert.IsTrue(Result.Contains(FailingReportErrTxt), '_steps failure carries the error text');
        Lib.Cleanup(PlaybookCodeTok);
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure VerifyForEachCheckRaisedErrors(LanguageId: Integer; ExpectedText: Text)
    var
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        Workspace: Codeunit "Playbook Workspace ori";
        InstanceId: Guid;
        PreviousLanguage: Integer;
        Result: Text;
    begin
        // [SCENARIO] A forEach Check whose type raises an error carries the localized text on the log and in _steps
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        Lib.CreatePlaybook(PlaybookCodeTok);
        Lib.AddLayoutSourceStep(PlaybookCodeTok, 10);
        Lib.AddStep(PlaybookCodeTok, 30, "Playbook Step Type ori"::Check, "Message Type ori"::"Orchestrator.Report.Run", '{"reportId":999999999,"expectedCount":1}', 10, 'layouts', 0);
        Lib.AddSuccessCondition(PlaybookCodeTok, 30, 'status', 'Success');
        Lib.RunPlaybook(PlaybookCodeTok, InstanceId);
        Instance.Get(InstanceId);
        Assert.AreEqual(Instance.Status::Failed, Instance.Status, 'The run fails');
        StepLog.Get(InstanceId, 30, 0);
        Assert.AreEqual(StepLog.Status::Failed, StepLog.Status, 'Iteration status is Failed');
        Assert.IsTrue(HasReportNotFoundText(StepLog."Error Text", ExpectedText), 'Report-not-found text expected (' + ExpectedText + ') got: ' + StepLog."Error Text");
        Workspace.GetValue('_steps.30.failures[0].error', Result);
        Assert.IsTrue(HasReportNotFoundText(Result, ExpectedText), '_steps failure carries the error text');
        Assert.IsTrue(Workspace.GetValue('_steps.30.items.errored', Result), 'items.errored present');
        Lib.Cleanup(PlaybookCodeTok);
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure VerifyForEachCheckAnswer(LanguageId: Integer; ConditionValue: Text[250]; ExpectedLogText: Text)
    var
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        Workspace: Codeunit "Playbook Workspace ori";
        InstanceId: Guid;
        PreviousLanguage: Integer;
        Result: Text;
        Total: Integer;
    begin
        // [SCENARIO] A forEach Check that gets Success answers is no or yes per its condition; the run does not fail
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        Lib.CreatePlaybook(PlaybookCodeTok);
        Lib.AddLayoutSourceStep(PlaybookCodeTok, 10);
        Lib.AddStep(PlaybookCodeTok, 30, "Playbook Step Type ori"::Check, "Message Type ori"::"Help.Implementation.Get", HelpRequest(), 10, 'layouts', 0);
        Lib.AddSuccessCondition(PlaybookCodeTok, 30, 'status', ConditionValue);
        Lib.RunPlaybook(PlaybookCodeTok, InstanceId);
        Instance.Get(InstanceId);
        Workspace.GetValue('_steps.30.items.total', Result);
        Evaluate(Total, Result);
        Assert.IsTrue(Total > 0, 'The check iterated');
        Assert.AreEqual(Instance.Status::Completed, Instance.Status, 'An answer never fails the run');
        Assert.AreEqual(0, Instance."Steps Failed", 'No step failed');
        StepLog.Get(InstanceId, 30, 0);
        Assert.AreEqual('', StepLog."Error Text", 'An answer is not an error: Error Text stays empty');
        Assert.AreEqual(ExpectedLogText, StepLog."Outcome Note", 'Step log tells no from yes');
        Assert.IsFalse(Workspace.GetValue('_steps.30.items.errored', Result), 'Nothing errored');
        if ExpectedLogText = '' then begin
            Assert.AreEqual(StepLog.Status::Completed, StepLog.Status, 'yes is Completed');
            Workspace.GetValue('_steps.30.items.succeeded', Result);
            Assert.AreEqual(Format(Total), Result, 'items.succeeded');
            Assert.IsFalse(Workspace.GetValue('_steps.30.items.checkFailed', Result), 'no checkFailed on yes');
        end else begin
            Assert.AreEqual(StepLog.Status::Cancelled, StepLog.Status, 'no is Cancelled');
            Workspace.GetValue('_steps.30.items.checkFailed', Result);
            Assert.AreEqual(Format(Total), Result, 'items.checkFailed');
        end;
        Lib.Cleanup(PlaybookCodeTok);
        GlobalLanguage(PreviousLanguage);
    end;

    /// <summary>
    /// The dispatcher answers a raised error in the language of the session it runs in, which is not always the
    /// test's GlobalLanguage, so the text is accepted in the language asked for or in en-US; what the assertion
    /// proves is that the raised error's own text reached the log instead of an empty ErrorText.
    /// </summary>
    local procedure HasReportNotFoundText(ErrorText: Text; ExpectedText: Text): Boolean
    begin
        exit(ErrorText.Contains(ExpectedText) or ErrorText.Contains(ReportNotFoundTxt));
    end;

    local procedure FailingReportRequest(): Text
    begin
        exit(StrSubstNo(RequestFormat1Tok, Report::"Test Failing Report"));
    end;

    // ---- #461 Stop with error ----------------------------------------------------------------

    /// <summary>AC1/AC3: the run ends Failed with exactly the filled-in text and nothing after the step runs.</summary>
    [Test]
    procedure Stop461_EndsTheRunWithExactlyTheFilledText()
    var
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        InstanceId: Guid;
    begin
        NewStopPlaybook(StopCodeTok);
        AddStop(StopCodeTok, 10, DueDateTok);
        Lib.AddStep(StopCodeTok, 20, "Playbook Step Type ori"::Action, "Message Type ori"::"Help.Implementation.Get", HelpRequest(), 0, '', 0);
        Lib.SetNextSteps(StopCodeTok, 10, 20, 0);
        Lib.RunPlaybook(StopCodeTok, InstanceId);
        Instance.Get(InstanceId);
        Assert.AreEqual(Instance.Status::Failed, Instance.Status, 'status');
        Assert.AreEqual(DueDateFilledTok, Instance."Error Text", 'exact text');
        Assert.IsTrue(Instance."Authored Stop", 'flag');
        Assert.AreEqual(1, Instance."Steps Executed", 'executed');
        Assert.AreEqual(1, Instance."Steps Failed", 'failed');
        StepLog.Get(InstanceId, 10, 0);
        Assert.AreEqual(StepLog.Status::Failed, StepLog.Status, 'step status');
        Assert.AreEqual(DueDateFilledTok, StepLog."Error Text", 'step log text');
        Assert.IsFalse(StepLog.Get(InstanceId, 20, 0), 'no later step');
        CleanupStop();
    end;

    /// <summary>AC3: types in their JSON form, null as nothing, inserted @ values not scanned, an e-mail left alone.</summary>
    [Test]
    procedure Stop461_ValuesOfEveryType()
    begin
        Assert.AreEqual('t=abc n=12.5 d=2026-12-24 b=true z=() m=a@b x@y see @_initial.text.',
            RunStop('t=@_initial.text n=@_initial.number d=@_initial.date b=@_initial.flag z=(@_initial.nothing) m=@_initial.mail x@y @_initial.at.'), 'filled');
        CleanupStop();
    end;

    /// <summary>AC3: a missing reference stays as written and is named; a long text keeps that sentence.</summary>
    [Test]
    procedure Stop461_MissingReferenceAndLongText()
    var
        PreviousLanguage: Integer;
        Result: Text;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        Assert.AreEqual('No @_initial.gone and abc. The reference @_initial.gone could not be filled in.',
            RunStop('No @_initial.gone and @_initial.text.'), 'en-US');
        Result := RunStop('@_initial.gone ' + PadStr('', 2030, 'x'));
        Assert.AreEqual(2048, StrLen(Result), 'cut');
        Assert.IsTrue(Result.EndsWith(' The reference @_initial.gone could not be filled in.'), 'sentence kept');
        Assert.AreEqual(2048, StrLen(RunStop(PadStr('', 2040, 'x') + '@_initial.date')), 'long value cut');
        GlobalLanguage(1039);
        Assert.AreEqual('@9.x Ekki tókst að fylla út tilvísunina @9.x.', RunStop('@9.x'), 'is-IS');
        GlobalLanguage(PreviousLanguage);
        CleanupStop();
    end;

    /// <summary>AC1: the Run answer carries error and authoredStop, in 1033 and 1039, and the job queue path does not raise.</summary>
    [Test]
    procedure Stop461_RunAnswerAndJobQueue()
    var
        Instance: Record "Playbook Instance ori";
        Playbook: Record "Playbook ori";
        JobQueueEntry: Record "Job Queue Entry";
        Response: JsonObject;
        LanguageId: Integer;
    begin
        NewStopPlaybook(StopCodeTok);
        AddStop(StopCodeTok, 10, DueDateTok);
        foreach LanguageId in Stop461Languages() do begin
            Response := DispatchRun(StopCodeTok, LanguageId);
            Assert.AreEqual('Success', JsonText(Response, 'status'), 'status');
            Assert.AreEqual('Failed', JsonText(Response, 'playbookStatus'), 'playbookStatus');
            Assert.AreEqual(DueDateFilledTok, JsonText(Response, 'error'), 'error');
            Assert.AreEqual('true', JsonText(Response, 'authoredStop'), 'authoredStop');
        end;
        Playbook.Get(StopCodeTok);
        JobQueueEntry.ID := CreateGuid();
        JobQueueEntry."Record ID to Process" := Playbook.RecordId();
        Instance.SetRange("Playbook Code", StopCodeTok);
        Instance.DeleteAll(true);
        Commit();
        Codeunit.Run(Codeunit::"Playbook JQ Dispatcher ori", JobQueueEntry);
        Instance.FindFirst();
        Assert.AreEqual(DueDateFilledTok, Instance."Error Text", 'job queue run');
        CleanupStop();
    end;

    /// <summary>AC2: a run that does not reach the step, and a technical failure, set no flag and no new answer field.</summary>
    [Test]
    procedure Stop461_NotReachedOrTechnicalFailureSetsNoFlag()
    var
        Response: JsonObject;
    begin
        NewStopPlaybook(StopCodeTok);
        Lib.AddStep(StopCodeTok, 10, "Playbook Step Type ori"::Check, "Message Type ori"::"Help.Implementation.Get", HelpRequest(), 0, '', 0);
        Lib.AddSuccessCondition(StopCodeTok, 10, 'status', 'Success');
        AddStop(StopCodeTok, 20, 'never');
        Lib.SetNextSteps(StopCodeTok, 10, 0, 20);
        Response := DispatchRun(StopCodeTok, 1033);
        Assert.AreEqual('Completed', JsonText(Response, 'playbookStatus'), 'not reached');
        Assert.IsFalse(Response.Contains('authoredStop') or Response.Contains('error'), 'no new fields');

        NewStopPlaybook(StopCodeTok);
        Lib.AddStep(StopCodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.Report.Run", FailingReportRequest(), 0, '', 0);
        Lib.AddStatusSuccessCondition(StopCodeTok, 10);
        Response := DispatchRun(StopCodeTok, 1033);
        Assert.AreEqual('Failed', JsonText(Response, 'playbookStatus'), 'technical');
        Assert.IsFalse(Response.Contains('authoredStop'), 'not an authored stop on a technical failure');
        // #501: a technical failure answers the failed step and the run error.
        Assert.IsTrue(Response.Contains('failedStepNo') and Response.Contains('error'), 'failed step and run error on a technical failure');
        CleanupStop();
    end;

    /// <summary>The step reached by a failure path gives its own text, without the earlier step's; a start condition guards it.</summary>
    [Test]
    procedure Stop461_AfterAFailedStepAndStartCondition()
    var
        Instance: Record "Playbook Instance ori";
        InstanceId: Guid;
    begin
        NewStopPlaybook(StopCodeTok);
        Lib.AddStep(StopCodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.Report.Run", FailingReportRequest(), 0, '', 0);
        AddStop(StopCodeTok, 20, 'Stopped.');
        Lib.AddStatusSuccessCondition(StopCodeTok, 10);
        Lib.RunPlaybook(StopCodeTok, InstanceId);
        Instance.Get(InstanceId);
        Assert.AreEqual('Stopped.', Instance."Error Text", 'own text');
        Assert.AreEqual(2, Instance."Steps Failed", 'both failed');

        NewStopPlaybook(StopCodeTok);
        AddStop(StopCodeTok, 10, 'never');
        Lib.AddCondition(StopCodeTok, 10, "Playbook Cond. Type ori"::Start, 10000, '_initial.text', "Playbook Cond. Operator ori"::Equals, 'zzz');
        Lib.RunPlaybook(StopCodeTok, InstanceId);
        Instance.Get(InstanceId);
        Assert.AreEqual(Instance.Status::Completed, Instance.Status, 'skipped');
        Assert.IsFalse(Instance."Authored Stop", 'no flag');
        CleanupStop();
    end;

    /// <summary>A stop inside a paged block ends the whole run, also when the paged step has a failure path.</summary>
    [Test]
    procedure Stop461_InsideAPagedBlock()
    var
        Step: Record "Playbook Step ori";
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        InstanceId: Guid;
    begin
        NewStopPlaybook(StopCodeTok);
        Lib.AddStep(StopCodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Records.Get", '{"tableName":"Payment Terms"}', 0, '', 0);
        AddStop(StopCodeTok, 20, 'Paged stop.');
        AddStop(StopCodeTok, 30, 'Failure path of the paged step.');
        Lib.SetNextSteps(StopCodeTok, 10, 20, 30);
        Lib.SetNextSteps(StopCodeTok, 20, 30, 0);
        Step.Get(StopCodeTok, 10);
        Step.Paged := true;
        Step."Page Through Step No." := 20;
        Step.Modify(true);
        Lib.RunPlaybook(StopCodeTok, InstanceId);
        Instance.Get(InstanceId);
        StepLog.Get(InstanceId, 10, 0);
        Assert.AreEqual(StepLog.Status::Completed, StepLog.Status, 'page: ' + StepLog."Error Text");
        Assert.AreEqual('Paged stop.', Instance."Error Text", 'text');
        Assert.IsFalse(StepLog.Get(InstanceId, 30, 0), 'nothing after the stop');
        CleanupStop();
    end;

    /// <summary>AC4: without a failure path the parent stops with the child's text, also from a Check step.</summary>
    [Test]
    procedure Stop461_ParentStopsWithTheChildText()
    var
        Instance: Record "Playbook Instance ori";
        InstanceId: Guid;
        StepType: Enum "Playbook Step Type ori";
        Ordinal: Integer;
    begin
        BuildChild();
        foreach Ordinal in StepType.Ordinals() do begin
            NewStopPlaybook(StopCodeTok);
            Lib.AddStep(StopCodeTok, 10, "Playbook Step Type ori".FromInteger(Ordinal), "Message Type ori"::"Orchestrator.Playbook.Run", ChildRequest(), 0, '', 0);
            Lib.RunPlaybook(StopCodeTok, InstanceId);
            Instance.Get(InstanceId);
            Assert.AreEqual('Child stop for child.', Instance."Error Text", 'child text');
            Assert.IsTrue(Instance."Authored Stop", 'flag');
        end;
        CleanupStop();
    end;

    /// <summary>AC4: the parent's failure path runs and reads the parent's own _initial; its own stop wins.</summary>
    [Test]
    procedure Stop461_ParentFailurePathReadsItsOwnValues()
    var
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        InstanceId: Guid;
    begin
        BuildChild();
        NewStopPlaybook(StopCodeTok);
        Lib.AddStep(StopCodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.Playbook.Run", ChildRequest(), 0, '', 0);
        AddStop(StopCodeTok, 20, 'Parent saw @_initial.text.');
        Lib.RunPlaybook(StopCodeTok, InstanceId);
        Instance.Get(InstanceId);
        Assert.AreEqual('Parent saw abc.', Instance."Error Text", 'parent values');
        StepLog.Get(InstanceId, 10, 0);
        Assert.AreEqual('Child stop for child.', StepLog."Error Text", 'calling step has the child text');

        // A failure path that does not stop: the run goes on, so it was not stopped.
        Lib.Cleanup(StopCodeTok);
        NewStopPlaybook(StopCodeTok);
        Lib.AddStep(StopCodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.Playbook.Run", ChildRequest(), 0, '', 0);
        Lib.AddStep(StopCodeTok, 20, "Playbook Step Type ori"::Action, "Message Type ori"::"Help.Implementation.Get", HelpRequest(), 0, '', 0);
        Lib.RunPlaybook(StopCodeTok, InstanceId);
        Instance.Get(InstanceId);
        Assert.IsFalse(Instance."Authored Stop", 'handled');
        Assert.IsTrue(Instance."Error Text".Contains('Child stop for child.') and (Instance."Error Text" <> 'Child stop for child.'), 'the usual run text: ' + Instance."Error Text");
        CleanupStop();
    end;

    /// <summary>A technical failure in a called playbook sets no flag.</summary>
    [Test]
    procedure Stop461_TechnicalChildFailureSetsNoFlag()
    var
        Instance: Record "Playbook Instance ori";
        InstanceId: Guid;
    begin
        NewStopPlaybook(ChildCodeTok);
        Lib.AddStep(ChildCodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.Report.Run", FailingReportRequest(), 0, '', 0);
        NewStopPlaybook(StopCodeTok);
        Lib.AddStep(StopCodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.Playbook.Run", ChildRequest(), 0, '', 0);
        Lib.RunPlaybook(StopCodeTok, InstanceId);
        Instance.Get(InstanceId);
        Assert.IsFalse(Instance."Authored Stop", 'no flag');
        CleanupStop();
    end;

    /// <summary>AC5: Verify finds an empty text, bad references, settings that do not apply and a commit group.</summary>
    [Test]
    procedure Stop461_VerifyFindings()
    var
        Step: Record "Playbook Step ori";
        LanguageId: Integer;
        PreviousLanguage: Integer;
        Codes: Text;
    begin
        NewStopPlaybook(StopCodeTok);
        Lib.AddStep(StopCodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Help.Implementation.Get", HelpRequest(), 0, '', 0);
        AddStop(StopCodeTok, 20, '');
        AddStop(StopCodeTok, 30, '@99.x and @40.y');
        AddStop(StopCodeTok, 40, 'x');
        Lib.SetNextSteps(StopCodeTok, 30, 0, 0);
        Step.Get(StopCodeTok, 40);
        Step."Summary Paths" := 'a';
        Step.Modify(true);
        Step.Get(StopCodeTok, 10);
        Step."Commit After Step" := false;
        Step."Next Step No. (Success)" := 0;
        Step."Next Step No. (Failure)" := 0;
        Step.Modify(true);
        PreviousLanguage := GlobalLanguage();
        foreach LanguageId in Stop461Languages() do begin
            GlobalLanguage(LanguageId);
            Codes := VerifyCodes(StopCodeTok);
            Assert.IsTrue(Codes.Contains('20:StopWithoutErrorText;'), Codes);
            Assert.IsTrue(Codes.Contains('20:StopSettingNotApplicable;'), 'failure path: ' + Codes);
            Assert.IsTrue(Codes.Contains('20:StopStepInCommitGroup;'), Codes);
            Assert.IsTrue(Codes.Contains('30:StepReferenceNotFound;'), Codes);
            Assert.IsTrue(Codes.Contains('30:StepReferenceNotEarlier;'), Codes);
            Assert.IsTrue(Codes.Contains('40:StopSettingNotApplicable;'), Codes);
            Assert.IsFalse(Codes.Contains('30:StopSettingNotApplicable;'), 'a clean setting list: ' + Codes);
        end;
        GlobalLanguage(PreviousLanguage);
        CleanupStop();
    end;

    /// <summary>The table refuses what does not apply; choosing the kind clears the message type. Captions in both languages.</summary>
    [Test]
    procedure Stop461_TableRefusesSettingsThatDoNotApply()
    var
        Step: Record "Playbook Step ori";
        PreviousLanguage: Integer;
    begin
        Step."Step No." := 10;
        Step."Message Type" := "Message Type ori"::"Help.Implementation.Get";
        Step.Validate("Step Kind", Step."Step Kind"::StopWithError);
        Assert.AreEqual(0, Step."Message Type".AsInteger(), 'message type cleared');
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        Assert.AreEqual('Stop with error', Format(Step."Step Kind"), 'en-US');
        asserterror Step.Validate("Exclude From Run Status", true);
        Assert.ExpectedError('Exclude From Run Status');
        asserterror Step.Validate(Paged, true);
        Assert.ExpectedError('does not apply');
        asserterror Step.Validate("Iterate Array Path", 'result');
        Assert.ExpectedError('does not apply');
        asserterror Step.Validate("Next Step No. (Failure)", 20);
        Assert.ExpectedError('does not apply');
        asserterror Step.Validate("Commit After Step", false);
        Assert.ExpectedError('10');
        GlobalLanguage(1039);
        Assert.AreEqual('Stöðva með villu', Format(Step."Step Kind"), 'is-IS');
        asserterror Step.Validate("Exclude From Run Status", true);
        Assert.ExpectedError('stöðvar keyrsluna með villu');
        Step."Step Kind" := Step."Step Kind"::Message;
        Step."Exclude From Run Status" := true;
        asserterror Step.Validate("Step Kind", Step."Step Kind"::StopWithError);
        Assert.ExpectedError('stöðvar keyrsluna með villu');
        GlobalLanguage(PreviousLanguage);
    end;

    /// <summary>AC6: export and import keep the step.</summary>
    [Test]
    procedure Stop461_ExportImportKeepsTheStep()
    var
        Step: Record "Playbook Step ori";
        TableJSONExport: Codeunit "Table JSON Export ori";
        TableJSONImport: Codeunit "Table JSON Import ori";
        Envelope: JsonObject;
    begin
        NewStopPlaybook(StopCodeTok);
        AddStop(StopCodeTok, 10, DueDateTok);
        Envelope := TableJSONExport.ExportPlaybook(StopCodeTok);
        Lib.Cleanup(StopCodeTok);
        TableJSONImport.ImportPlaybookFromUI(Envelope);
        Step.Get(StopCodeTok, 10);
        Assert.AreEqual(Step."Step Kind"::StopWithError, Step."Step Kind", 'kind');
        Assert.AreEqual(DueDateTok, Step."Error Text", 'text');
        CleanupStop();
    end;

    /// <summary>AC6: Data.Records.Set writes the step and is refused like the page.</summary>
    [Test]
    procedure Stop461_DataRecordsSetWithTheSameChecks()
    var
        Step: Record "Playbook Step ori";
        SetupPage: TestPage "Setup ori";
        SavedGuard: Text;
        Response: JsonObject;
        Fields: JsonObject;
        PreviousLanguage: Integer;
    begin
        NewStopPlaybook(StopCodeTok);
        // The guard option is set by its English caption, whatever language the test session runs in.
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        SetupPage.OpenEdit();
        SavedGuard := SetupPage."ChangeLog Write Guard ori".Value();
        SetupPage."ChangeLog Write Guard ori".SetValue('Open');
        SetupPage.Close();
        Commit();
        Fields.Add('StepKind', 'StopWithError');
        Fields.Add('ErrorText', DueDateTok);
        Response := SetStepRecord(Fields);
        Assert.AreEqual('Success', JsonText(Response, 'status'), Format(Response));
        Step.Get(StopCodeTok, 10);
        Assert.AreEqual(Step."Step Kind"::StopWithError, Step."Step Kind", 'kind');
        Assert.AreEqual(DueDateTok, Step."Error Text", 'text');

        Clear(Fields);
        Fields.Add('ExcludeFromRunStatus', true);
        Response := SetStepRecord(Fields);
        Step.Get(StopCodeTok, 10);
        SetupPage.OpenEdit();
        SetupPage."ChangeLog Write Guard ori".SetValue(SavedGuard);
        SetupPage.Close();
        Assert.IsFalse(Step."Exclude From Run Status", 'refused: ' + Format(Response));
        GlobalLanguage(PreviousLanguage);
        CleanupStop();
    end;

    /// <summary>A stop run works with the app's own permission sets only.</summary>
    [Test]
    procedure Stop461_RunsWithRestrictedPermissions()
    var
        Instance: Record "Playbook Instance ori";
        Lower: Codeunit "Library - Lower Permissions";
        InstanceId: Guid;
    begin
        NewStopPlaybook(StopCodeTok);
        AddStop(StopCodeTok, 10, 'Restricted stop.');
        Commit();
        Lower.SetExactPermissionSet('BIFROST Full ori');
        Lower.AddPermissionSet('BIFROST API ori');
        Lower.AddPermissionSet('BIFROST Orchestr ori');
        Lib.RunPlaybook(StopCodeTok, InstanceId);
        Instance.Get(InstanceId);
        Lower.SetOutsideO365Scope();
        Assert.AreEqual('Restricted stop.', Instance."Error Text", 'text');
        CleanupStop();
    end;

    local procedure Stop461Languages() Languages: List of [Integer]
    begin
        Languages.Add(1033);
        Languages.Add(1039);
    end;

    local procedure NewStopPlaybook(PlaybookCode: Code[20])
    var
        Playbook: Record "Playbook ori";
    begin
        Lib.CreatePlaybook(PlaybookCode);
        Playbook.Get(PlaybookCode);
        Playbook.Description := 'Stop with error test';
        Playbook.SetInitialRequestTemplate(StopInitialTok);
        Playbook.Modify(true);
    end;

    local procedure AddStop(PlaybookCode: Code[20]; StepNo: Integer; ErrorText: Text)
    var
        Step: Record "Playbook Step ori";
    begin
        Lib.AddStep(PlaybookCode, StepNo, "Playbook Step Type ori"::Action, "Message Type ori".FromInteger(0), '', 0, '', 0);
        Step.Get(PlaybookCode, StepNo);
        Step.Validate("Step Kind", Step."Step Kind"::StopWithError);
        Step."Error Text" := CopyStr(ErrorText, 1, MaxStrLen(Step."Error Text"));
        Step.Modify(true);
    end;

    local procedure BuildChild()
    begin
        NewStopPlaybook(ChildCodeTok);
        AddStop(ChildCodeTok, 10, 'Child stop for @_initial.who.');
    end;

    local procedure ChildRequest(): Text
    begin
        exit('{"playbookCode":"' + ChildCodeTok + '","initialRequest":{"who":"child"},"ignoreWarnings":true}');
    end;

    local procedure RunStop(ErrorText: Text): Text
    var
        Instance: Record "Playbook Instance ori";
        InstanceId: Guid;
    begin
        NewStopPlaybook(StopCodeTok);
        AddStop(StopCodeTok, 10, ErrorText);
        Lib.RunPlaybook(StopCodeTok, InstanceId);
        Instance.Get(InstanceId);
        exit(Instance."Error Text");
    end;

    local procedure DispatchRun(PlaybookCode: Code[20]; LanguageId: Integer): JsonObject
    var
        TempArgument: Record "Message Argument ori" temporary;
        Helper: Codeunit "Orch Dispatch Helper ori";
        Request: JsonObject;
    begin
        Request.Add('playbookCode', PlaybookCode);
        Request.Add('ignoreWarnings', true);
        TempArgument.ID := CreateGuid();
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
        Commit();
        Helper.ExecuteInLanguage("Message Type ori"::"Orchestrator.Playbook.Run", TempArgument, LanguageId);
        exit(TempArgument.GetResponseJson());
    end;

    local procedure SetStepRecord(Fields: JsonObject): JsonObject
    var
        TempArgument: Record "Message Argument ori" temporary;
        Helper: Codeunit "Orch Dispatch Helper ori";
        Request: JsonObject;
        Entry: JsonObject;
        PrimaryKey: JsonObject;
        Rows: JsonArray;
    begin
        PrimaryKey.Add('PlaybookCode', StopCodeTok);
        PrimaryKey.Add('StepNo_', 10);
        Entry.Add('primaryKey', PrimaryKey);
        Entry.Add('fields', Fields);
        Rows.Add(Entry);
        Request.Add('tableId', Database::"Playbook Step ori");
        Request.Add('data', Rows);
        TempArgument.ID := CreateGuid();
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
        Commit();
        Helper.ExecuteOnce("Message Type ori"::"Data.Records.Set", TempArgument);
        exit(TempArgument.GetResponseJson());
    end;

    local procedure VerifyCodes(PlaybookCode: Code[20]) Codes: Text
    var
        Verify: Codeunit "Playbook Verify ori";
        Findings: JsonArray;
        Token: JsonToken;
    begin
        Verify.GetFindings(PlaybookCode, Findings);
        foreach Token in Findings do
            Codes += JsonText(Token.AsObject(), 'stepNo') + ':' + JsonText(Token.AsObject(), 'code') + ';';
    end;

    local procedure JsonText(Json: JsonObject; KeyName: Text): Text
    var
        Token: JsonToken;
    begin
        if not Json.Get(KeyName, Token) then
            exit('');
        exit(Token.AsValue().AsText());
    end;

    local procedure CleanupStop()
    begin
        Lib.Cleanup(StopCodeTok);
        Lib.Cleanup(ChildCodeTok);
    end;

    local procedure HelpRequest(): Text
    begin
        exit('{"messageTypes":["Orchestrator.Playbook.Schedule"],"chapters":["parameters"]}');
    end;
}
