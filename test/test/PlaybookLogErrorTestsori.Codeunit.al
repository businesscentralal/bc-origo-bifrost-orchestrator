namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.TestLibraries.Utilities;

/// <summary>
/// Issue #218: playbook logs. Every Failed step and instance has an Error Text (error answer, raised error and
/// Success condition not met alike), Response Received is always JSON, and a Check that answers no is an
/// outcome in Outcome Note, never an Error Text. Scenarios run in en-US (1033) and is-IS (1039).
/// </summary>
codeunit 96495 "Playbook Log Error Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        Lib: Codeunit "Playbook Test Library ori";
        PlaybookCodeTok: Label 'LOG-218', Locked = true;
        RequestFormat1Tok: Label '{"reportId":%1,"expectedCount":1}', Locked = true;
        AnsweredNoTxt: Label 'Check answered no.', Locked = true;
        RequestMarkTok: Label 'REQ533MARK', Locked = true;
        PayMarkTok: Label 'PAY533MARK', Locked = true;
        ElementMarkTok: Label 'ELEM533MARK', Locked = true;
        SnapshotMarkTok: Label 'SNAP533MARK', Locked = true;
        ContextMarkTok: Label 'CTX533MARK', Locked = true;
        ErrorMarkTok: Label 'Authored error 533', Locked = true;
        GetRunTok: Label '{"instanceId":"%1",%2}', Locked = true;
        ViewTok: Label 'WHERE(%1=CONST(%2))', Locked = true;

    [Test]
    procedure RaisedError_StepAndInstanceHaveErrorText_ResponseIsJson()
    begin
        VerifyRaisedError(1033);
    end;

    [Test]
    procedure RaisedError_StepAndInstanceHaveErrorText_ResponseIsJson_Icelandic()
    begin
        VerifyRaisedError(1039);
    end;

    [Test]
    procedure ErrorAnswer_StepAndInstanceHaveErrorText()
    begin
        VerifyErrorAnswer(1033);
    end;

    [Test]
    procedure ErrorAnswer_StepAndInstanceHaveErrorText_Icelandic()
    begin
        VerifyErrorAnswer(1039);
    end;

    [Test]
    procedure ConditionNotMet_StepAndInstanceHaveErrorText()
    begin
        VerifyConditionNotMet(1033);
    end;

    [Test]
    procedure ConditionNotMet_StepAndInstanceHaveErrorText_Icelandic()
    begin
        VerifyConditionNotMet(1039);
    end;

    [Test]
    procedure ForEachFailure_StepSummaryHasErrorText()
    var
        Workspace: Codeunit "Playbook Workspace ori";
        InstanceId: Guid;
        Result: Text;
    begin
        // [SCENARIO] A forEach step with failed items names the first failure in its step summary, not an empty error
        Lib.CreatePlaybook(PlaybookCodeTok);
        Lib.AddLayoutSourceStep(PlaybookCodeTok, 10);
        Lib.AddStep(PlaybookCodeTok, 30, "Playbook Step Type ori"::Action, "Message Type ori"::"Help.Implementation.Get", HelpRequest(), 10, 'layouts', 0);
        Lib.AddSuccessCondition(PlaybookCodeTok, 30, 'isReady', 'true');
        Lib.RunPlaybook(PlaybookCodeTok, InstanceId);
        Assert.IsTrue(Workspace.GetValue('_steps.30.error', Result), 'the step summary has an error');
        Assert.AreNotEqual('', Result, 'the step error is not empty');
        Lib.Cleanup(PlaybookCodeTok);
    end;

    [Test]
    procedure CheckNo_IsANoteNotAnError_InLogAndSummary()
    var
        StepLog: Record "Playbook Step Log ori";
        Instance: Record "Playbook Instance ori";
        Workspace: Codeunit "Playbook Workspace ori";
        InstanceId: Guid;
        Result: Text;
    begin
        // [SCENARIO] A Check that answers no keeps Error Text empty and shows the outcome in Outcome Note
        Lib.CreatePlaybook(PlaybookCodeTok);
        Lib.AddLayoutSourceStep(PlaybookCodeTok, 10);
        Lib.AddStep(PlaybookCodeTok, 30, "Playbook Step Type ori"::Check, "Message Type ori"::"Help.Implementation.Get", HelpRequest(), 10, 'layouts', 0);
        Lib.AddSuccessCondition(PlaybookCodeTok, 30, 'status', 'NoSuchStatus');
        Lib.RunPlaybook(PlaybookCodeTok, InstanceId);
        Instance.Get(InstanceId);
        Assert.AreEqual('', Instance."Error Text", 'The instance has no error');
        StepLog.SetRange("Instance ID", InstanceId);
        StepLog.SetRange("Step No.", 30);
        StepLog.SetRange("Outcome Note", AnsweredNoTxt);
        Assert.IsTrue(StepLog.FindFirst(), 'The no is in Outcome Note');
        Assert.AreEqual('', StepLog."Error Text", 'Error Text stays empty');
        Assert.IsFalse(Workspace.GetValue('_steps.30.failures[0].error', Result), 'The summary has no error for a no');
        Assert.IsTrue(Workspace.GetValue('_steps.30.failures[0].note', Result), 'The summary has the note');
        Assert.AreEqual(AnsweredNoTxt, Result, 'note text');
        Lib.Cleanup(PlaybookCodeTok);
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure AC533_ViewerReadsNoContentOfAnothersRun()
    begin
        VerifyViewer(1033);
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure AC533_ViewerReadsNoContentOfAnothersRun_Icelandic()
    begin
        VerifyViewer(1039);
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure AC533_StarterReadsOwnContentOnCardAndGetRun()
    var
        LowerPermissions: Codeunit "Library - Lower Permissions";
        LogAccess: Codeunit "Playbook Log Access ori";
        Card: TestPage "Playbook Instance Card ori";
        InstanceId: Guid;
        Response: JsonObject;
        Text: Text;
    begin
        // [SCENARIO AC2] The starter, a viewer, reads the run card and GetRun; the record tools still leave the fields out.
        InstanceId := InsertRun(UserSecurityId());
        LowerToRole(LowerPermissions, 'BIFROST PlaybVw ori');
        Assert.IsTrue(LogAccess.CanRead(InstanceId), 'Starter reads');
        Assert.IsFalse(LogAccess.CanReadAll(), 'Not every run');
        OpenCard(Card, InstanceId);
        Assert.IsTrue(Card.StepLogDetail.RequestText.Value().Contains(RequestMarkTok), 'Request on card');
        Assert.IsTrue(Card.StepLogDetail.ResponseText.Value().Contains(PayMarkTok), 'Response on card');
        Assert.IsTrue(Card.StepLogDetail.WorkspaceText.Value().Contains(SnapshotMarkTok), 'Snapshot on card');
        Assert.IsFalse(Card.StepLogDetail.RestrictedText.Visible(), 'No restricted line');
        Card.Close();

        Response := GetRun(StrSubstNo(GetRunTok, Format(InstanceId, 0, 4), '"include":["stepLog"],"stepNo":10'));
        Response.WriteTo(Text);
        Assert.AreEqual('Success', Response.GetText('status'), Text);
        Assert.IsTrue(Text.Contains(RequestMarkTok) and Text.Contains(PayMarkTok) and Text.Contains(SnapshotMarkTok), Text);
        Assert.IsTrue(Text.Contains(ElementMarkTok) and Text.Contains(ContextMarkTok), Text);
        Assert.AreEqual(3, Response.GetObject('stepLog').GetInteger('total'), 'Iterations');
        Response := GetRun(StrSubstNo(GetRunTok, Format(InstanceId, 0, 4), '"include":["stepLog"],"stepNo":10,"skip":1,"take":1'));
        Assert.AreEqual(1, Response.GetObject('stepLog').GetInteger('returned'), 'One entry');
        Response.WriteTo(Text);
        Assert.IsTrue(Text.Contains('"iterationNo":2'), Text);
        Response := GetRun(StrSubstNo(GetRunTok, Format(InstanceId, 0, 4), '"include":["stepLog"],"stepNo":10,"skip":5'));
        Assert.AreEqual(0, Response.GetObject('stepLog').GetInteger('returned'), 'Past the end');
        Response := GetRun(StrSubstNo(GetRunTok, Format(InstanceId, 0, 4), '"include":["stepLog"],"stepNo":99'));
        Assert.AreEqual(0, Response.GetObject('stepLog').GetInteger('total'), 'Unknown step');
        Response := GetRun(StrSubstNo(GetRunTok, Format(InstanceId, 0, 4), '"take":1'));
        Assert.IsFalse(Response.Contains('stepLog'), 'Default answer unchanged');

        AssertRefused(InstanceId, '"include":["stepLog"]', 'stepNo');
        AssertRefused(InstanceId, '"include":["stepLog"],"stepNo":-1', 'stepNo');
        AssertRefused(InstanceId, '"include":["stepLog"],"stepNo":"10"', 'stepNo');
        AssertRefused(InstanceId, '"stepNo":10', 'stepNo');
        AssertRefused(InstanceId, '"include":["stepLog"],"stepNo":10,"stagingId":"' + Format(CreateGuid(), 0, 4) + '"', 'stagingId');

        Response := DataRecords('Playbook Step Log ori', 'Instance ID', InstanceId);
        AssertContentLeftOut(Response);
        RemoveRuns();
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure AC533_SetHolderReadsEveryRun()
    var
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Card: TestPage "Playbook Instance Card ori";
        InstanceId: Guid;
        Response: JsonObject;
        Text: Text;
    begin
        // [SCENARIO] BIFROST PlaybLog ori reads another user's run on the card and with Data.Records.Get.
        InstanceId := InsertRun(CreateGuid());
        LowerToRole(LowerPermissions, 'BIFROST PlaybLog ori');
        OpenCard(Card, InstanceId);
        Assert.IsTrue(Card.StepLogDetail.ResponseText.Value().Contains(PayMarkTok), 'Response on card');
        Assert.IsFalse(Card.StepLogDetail.RestrictedText.Visible(), 'No restricted line');
        Card.Close();
        Response := DataRecords('Playbook Step Log ori', 'Instance ID', InstanceId);
        Response.WriteTo(Text);
        Assert.IsTrue(Text.Contains('RequestSent') and Text.Contains('ResponseReceived') and Text.Contains('WorkspaceSnapshot'), Text);
        DataRecords('Playbook Instance ori', 'ID', InstanceId).WriteTo(Text);
        Assert.IsTrue(Text.Contains('"Context"'), Text);
        // GetRun stays the starter's own door.
        Response := GetRun(StrSubstNo(GetRunTok, Format(InstanceId, 0, 4), '"include":["stepLog"],"stepNo":10'));
        Assert.AreEqual('Error', Response.GetText('status'), 'GetRun answers the starter only');
        RemoveRuns();
    end;

    [Test]
    procedure AC533_HelpSaysWhoReadsTheStoredContent()
    var
        TempArgument: Record "Message Argument ori" temporary;
        DispatchHelper: Codeunit "Orch Dispatch Helper ori";
        Request: JsonObject;
        Text: Text;
    begin
        // [SCENARIO AC5]
        Request.ReadFrom('{"messageTypes":["Orchestrator.Playbook.GetRun"],"chapters":["overview","parameters","notes"]}');
        TempArgument.Init();
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
        DispatchHelper.Execute("Message Type ori"::"Help.Implementation.Get", TempArgument);
        TempArgument.GetResponseJson().WriteTo(Text);
        Assert.IsTrue(Text.Contains('Bifrost Read All Run Content') and Text.Contains('stepLog') and Text.Contains('stepNo'), Text);
    end;

    local procedure VerifyViewer(LanguageId: Integer)
    var
        StepLog: Record "Playbook Step Log ori";
        Instance: Record "Playbook Instance ori";
        TempArgument: Record "Message Argument ori" temporary;
        LowerPermissions: Codeunit "Library - Lower Permissions";
        LogAccess: Codeunit "Playbook Log Access ori";
        Card: TestPage "Playbook Instance Card ori";
        InstanceId: Guid;
        Response: JsonObject;
        Text: Text;
        FieldNo: Integer;
        PreviousLanguage: Integer;
    begin
        // [SCENARIO AC1, AC3, AC4] Exactly the viewer role, a run another user started; the rows are written directly,
        // as runs logged before the rule existed.
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        InstanceId := InsertRun(CreateGuid());
        LowerToRole(LowerPermissions, 'BIFROST PlaybVw ori');
        Assert.IsFalse(LogAccess.CanRead(InstanceId), 'Not the starter');
        Assert.IsFalse(LogAccess.CanRead(CreateGuid()), 'A run that does not exist');
        if LanguageId = 1039 then
            Assert.IsTrue(LogAccess.RestrictedText().Contains('heimildasafnið BIFROST PlaybLog ori'), LogAccess.RestrictedText())
        else
            Assert.IsTrue(LogAccess.RestrictedText().Contains('permission set BIFROST PlaybLog ori'), LogAccess.RestrictedText());

        foreach FieldNo in RestrictedFields() do
            Assert.IsTrue(TempArgument.IsFieldReadRestricted(Database::"Playbook Step Log ori", FieldNo), Format(FieldNo));
        Assert.IsTrue(TempArgument.IsFieldReadRestricted(Database::"Playbook Instance ori", Instance.FieldNo(Context)), 'Context');
        Assert.IsFalse(TempArgument.IsFieldReadRestricted(Database::"Playbook Step Log ori", StepLog.FieldNo(Status)), 'Status');
        Assert.IsFalse(TempArgument.IsFieldReadRestricted(Database::"Playbook Step Log ori", StepLog.FieldNo("Error Text")), 'Error Text');

        OpenCard(Card, InstanceId);
        Assert.IsTrue(Card.StepLogDetail.RestrictedText.Visible(), 'Restricted line shown');
        Assert.AreEqual(LogAccess.RestrictedText(), Card.StepLogDetail.RestrictedText.Value(), 'Restricted line');
        Assert.IsFalse(Card.StepLogDetail.RequestText.Visible(), 'Request hidden');
        Assert.IsFalse(Card.StepLogDetail.ResponseText.Visible(), 'Response hidden');
        Assert.IsFalse(Card.StepLogDetail.WorkspaceText.Visible(), 'Workspace hidden');
        // AC3: the list keeps its columns.
        Assert.AreEqual('10', Card.StepLogs."Step No.".Value(), 'Step number');
        Assert.AreNotEqual('', Card.StepLogs.Status.Value(), 'Status');
        Assert.AreNotEqual('', Card.StepLogs.MessageTypeText.Value(), 'Message type');
        Assert.AreNotEqual('', Card.StepLogs.Duration.Value(), 'Duration');
        Assert.AreEqual(ErrorMarkTok, Card.StepLogs."Error Text".Value(), 'Error text');
        asserterror Card.StepLogs.DownloadRequest.Invoke();
        Assert.ExpectedError(LogAccess.RestrictedText());
        asserterror Card.StepLogs.DownloadResponse.Invoke();
        Assert.ExpectedError(LogAccess.RestrictedText());
        asserterror Card.StepLogs.DownloadWorkspace.Invoke();
        Assert.ExpectedError(LogAccess.RestrictedText());
        Card.Close();
        Response := DataRecords('Playbook Step Log ori', 'Instance ID', InstanceId);
        AssertContentLeftOut(Response);
        Response.WriteTo(Text);
        Assert.IsTrue(Text.Contains(ErrorMarkTok), Text);
        DataRecords('Playbook Instance ori', 'ID', InstanceId).WriteTo(Text);
        Assert.IsFalse(Text.Contains('"Context"'), Text);
        Response := GetRun(StrSubstNo(GetRunTok, Format(InstanceId, 0, 4), '"include":["stepLog"],"stepNo":10'));
        Assert.AreEqual('Error', Response.GetText('status'), 'GetRun refuses a foreign run');
        Response.WriteTo(Text);
        Assert.IsFalse(Text.Contains(PayMarkTok), Text);
        RemoveRuns();
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure RestrictedFields() Fields: List of [Integer]
    var
        StepLog: Record "Playbook Step Log ori";
    begin
        Fields.Add(StepLog.FieldNo("Request Sent"));
        Fields.Add(StepLog.FieldNo("Response Received"));
        Fields.Add(StepLog.FieldNo("Iterator Element"));
        Fields.Add(StepLog.FieldNo("Workspace Snapshot"));
    end;

    local procedure InsertRun(InitiatedBy: Guid): Guid
    var
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        OutStr: OutStream;
        Iteration: Integer;
    begin
        // A Restrictive test starts with almost no rights: seed the run with the standard broad set, then lower.
        LowerPermissions.SetOutsideO365Scope();
        LowerPermissions.AddPermissionSet('BIFROST PlaybAdm ori');
        // Synthetic rows only; the test transaction rolls them back.
        Instance.Init();
        Instance.ID := CreateGuid();
        Instance."Playbook Code" := PlaybookCodeTok;
        Instance.Status := Instance.Status::Failed;
        Instance."Started At" := CurrentDateTime();
        Instance."Initiated By" := InitiatedBy;
        Instance.Context.CreateOutStream(OutStr, TextEncoding::UTF8);
        OutStr.WriteText('{"note":"' + ContextMarkTok + '"}');
        Instance.Insert(false);
        for Iteration := 1 to 3 do begin
            StepLog.Init();
            StepLog."Instance ID" := Instance.ID;
            StepLog."Step No." := 10;
            StepLog."Iteration No." := Iteration;
            StepLog."Message Type" := "Message Type ori"::"Help.Implementation.Get";
            StepLog.Status := StepLog.Status::Failed;
            StepLog.Duration := 1500;
            StepLog."Error Text" := ErrorMarkTok;
            StepLog.SetRequestSent('{"note":"' + RequestMarkTok + '"}');
            StepLog.SetResponseReceived('{"rows":[{"employee":"E1","netPay":"' + PayMarkTok + '"}]}');
            StepLog.SetIteratorElement('{"note":"' + ElementMarkTok + '"}');
            StepLog.SetWorkspaceSnapshot('{"note":"' + SnapshotMarkTok + '"}');
            StepLog.Insert(false);
        end;
        // An asserterror rolls back to the last commit: without this a refusal would be tested on a run that is gone.
        Commit();
        exit(Instance.ID);
    end;

    local procedure RemoveRuns()
    var
        LowerPermissions: Codeunit "Library - Lower Permissions";
    begin
        LowerPermissions.SetOutsideO365Scope();
        LowerPermissions.AddPermissionSet('BIFROST PlaybAdm ori');
        Lib.Cleanup(PlaybookCodeTok);
        LowerPermissions.StopLoggingNAVPermissions();
    end;

    local procedure LowerToRole(var LowerPermissions: Codeunit "Library - Lower Permissions"; RoleId: Code[20])
    begin
        // A Bifrost app set is always combined with a Foundation set; LOGIN is the standard sign-in baseline.
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetExactPermissionSet(RoleId);
        LowerPermissions.AddPermissionSet('BIFROST Read ori');
        LowerPermissions.AddPermissionSet('LOGIN');
        LowerPermissions.AddPermissionSet('Orch T Execute ori');
        Assert.IsTrue(LowerPermissions.HasChangedPermissions(), 'Permissions must be lowered');
    end;

    local procedure OpenCard(var Card: TestPage "Playbook Instance Card ori"; InstanceId: Guid)
    var
        Instance: Record "Playbook Instance ori";
    begin
        Instance.Get(InstanceId);
        Card.OpenView();
        Card.GoToRecord(Instance);
        Card.StepLogs.First();
    end;

    local procedure GetRun(RequestText: Text): JsonObject
    var
        TempArgument: Record "Message Argument ori" temporary;
        DispatchHelper: Codeunit "Orch Dispatch Helper ori";
        Request: JsonObject;
    begin
        Request.ReadFrom(RequestText);
        TempArgument.Init();
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
        DispatchHelper.Execute("Message Type ori"::"Orchestrator.Playbook.GetRun", TempArgument);
        exit(TempArgument.GetResponseJson());
    end;

    local procedure AssertRefused(InstanceId: Guid; Parameters: Text; ParameterName: Text)
    var
        Response: JsonObject;
        Text: Text;
    begin
        Response := GetRun(StrSubstNo(GetRunTok, Format(InstanceId, 0, 4), Parameters));
        Response.WriteTo(Text);
        Assert.AreEqual('Error', Response.GetText('status'), Text);
        Assert.IsTrue(Text.Contains(ParameterName), Text);
    end;

    local procedure DataRecords(TableName: Text; KeyName: Text; InstanceId: Guid): JsonObject
    var
        TempArgument: Record "Message Argument ori" temporary;
        DispatchHelper: Codeunit "Orch Dispatch Helper ori";
        Request: JsonObject;
    begin
        Request.Add('tableName', TableName);
        Request.Add('tableView', StrSubstNo(ViewTok, KeyName, Format(InstanceId)));
        TempArgument.Init();
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
        DispatchHelper.Execute("Message Type ori"::"Data.Records.Get", TempArgument);
        exit(TempArgument.GetResponseJson());
    end;

    local procedure AssertContentLeftOut(Response: JsonObject)
    var
        Text: Text;
    begin
        Response.WriteTo(Text);
        Assert.AreEqual('Success', Response.GetText('status'), Text);
        Assert.IsTrue(Text.Contains('ErrorText'), Text);
        Assert.IsFalse(Text.Contains('RequestSent') or Text.Contains('ResponseReceived') or Text.Contains('IteratorElement') or Text.Contains('WorkspaceSnapshot'), Text);
    end;

    local procedure VerifyRaisedError(LanguageId: Integer)
    var
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        Response: JsonObject;
        Token: JsonToken;
        InstanceId: Guid;
        PreviousLanguage: Integer;
    begin
        // [SCENARIO] A message type that raises a plain-text error: step and instance carry it, the response is JSON
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        Lib.CreatePlaybook(PlaybookCodeTok);
        Lib.AddStep(PlaybookCodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.Report.Run", '{"reportId":999999999,"expectedCount":1}', 0, '', 0);
        Lib.RunPlaybook(PlaybookCodeTok, InstanceId);
        Instance.Get(InstanceId);
        Assert.AreEqual(Instance.Status::Failed, Instance.Status, 'The run fails');
        Assert.AreNotEqual('', Instance."Error Text", 'The instance has an error text');
        StepLog.Get(InstanceId, 10, 0);
        Assert.AreEqual(StepLog.Status::Failed, StepLog.Status, 'Step Failed');
        Assert.AreNotEqual('', StepLog."Error Text", 'The step has an error text');
        Assert.IsTrue(Response.ReadFrom(StepLog.GetResponseReceived()), 'Response Received is JSON: ' + StepLog.GetResponseReceived());
        Assert.IsTrue(Response.Get('status', Token), 'status present');
        Assert.AreEqual('Error', Token.AsValue().AsText(), 'status Error');
        Assert.IsTrue(Response.Get('error', Token), 'error present');
        Assert.AreNotEqual('', Token.AsValue().AsText(), 'error text present');
        Lib.Cleanup(PlaybookCodeTok);
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure VerifyErrorAnswer(LanguageId: Integer)
    var
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        Response: JsonObject;
        InstanceId: Guid;
        PreviousLanguage: Integer;
    begin
        // [SCENARIO] A message type that answers status Error: step and instance carry the error, the response is JSON
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        Lib.CreatePlaybook(PlaybookCodeTok);
        Lib.AddStep(PlaybookCodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.Report.Run", StrSubstNo(RequestFormat1Tok, Report::"Test Failing Report"), 0, '', 0);
        Lib.AddSuccessCondition(PlaybookCodeTok, 10, 'status', 'Success');
        Lib.RunPlaybook(PlaybookCodeTok, InstanceId);
        Instance.Get(InstanceId);
        Assert.AreNotEqual('', Instance."Error Text", 'The instance has an error text');
        StepLog.Get(InstanceId, 10, 0);
        Assert.AreNotEqual('', StepLog."Error Text", 'The step has an error text');
        Assert.IsTrue(Response.ReadFrom(StepLog.GetResponseReceived()), 'Response Received is JSON');
        Lib.Cleanup(PlaybookCodeTok);
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure VerifyConditionNotMet(LanguageId: Integer)
    var
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        InstanceId: Guid;
        PreviousLanguage: Integer;
    begin
        // [SCENARIO] A successful answer whose Success condition does not hold: Failed with the condition named
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        Lib.CreatePlaybook(PlaybookCodeTok);
        Lib.AddStep(PlaybookCodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Help.Implementation.Get", HelpRequest(), 0, '', 0);
        Lib.AddSuccessCondition(PlaybookCodeTok, 10, 'isReady', 'true');
        Lib.RunPlaybook(PlaybookCodeTok, InstanceId);
        Instance.Get(InstanceId);
        Assert.AreEqual(Instance.Status::Failed, Instance.Status, 'The run fails');
        Assert.IsTrue(Instance."Error Text".Contains('isReady'), 'The instance names the condition: ' + Instance."Error Text");
        StepLog.Get(InstanceId, 10, 0);
        Assert.IsTrue(StepLog."Error Text".Contains('isReady'), 'The step names the condition: ' + StepLog."Error Text");
        Lib.Cleanup(PlaybookCodeTok);
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure HelpRequest(): Text
    begin
        exit('{"messageTypes":["Orchestrator.Playbook.Schedule"],"chapters":["parameters"]}');
    end;
}
