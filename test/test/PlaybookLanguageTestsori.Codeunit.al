namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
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

    local procedure SummaryRequest(): Text
    begin
        exit('{"messageTypes":["Orchestrator.Playbook.Run"],"detail":"summary"}');
    end;
    var
        Lib: Codeunit "Playbook Test Library ori";
        CodeTok: Label 'XCONFIRM-469', Locked = true;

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
    procedure Confirm469_AC07_TenThousandRowsFromForEach()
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
        Script.ResetScript();
        Lib.Cleanup(CodeTok);
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Confirm469_AC09_GetRunRestrictedPermissions()
    var
        Lower: Codeunit "Library - Lower Permissions";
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
        AssertDecision(Id, 'confirm', true);
        Lower.SetOutsideO365Scope();
        Lib.Cleanup(CodeTok);
    end;

    [Test]
    procedure Confirm469_AC09_BackgroundClaimIsOnce()
    var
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
    procedure Confirm469_AC04_PrivateOwnerMustAlsoMatch()
    var
        Wait: Record "Playbook Wait ori";
        Id: Guid;
        Request: JsonObject;
        Response: JsonObject;
    begin
        Build('', '', false, Id);
        Wait.Get(Id);
        Wait."User Security ID" := CreateGuid();
        Wait.Modify();
        Commit();
        AssertDecision(Id, 'confirm', false);
        Request.Add('instanceId', Format(Id, 0, 4));
        Response := CallGet(Request);
        Assert.AreEqual('Error', Response.GetText('status'), 'Mutable log ownership cannot disclose private saved state.');
        Lib.Cleanup(CodeTok);
    end;
}
