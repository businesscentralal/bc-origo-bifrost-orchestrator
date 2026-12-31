namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.TestLibraries.Utilities;

/// <summary>Issue #118: use primary-key paths, warn before execution and fail unresolved requests before dispatch.</summary>
codeunit 96444 "Playbook Ref 118 Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        Lib: Codeunit "Playbook Test Library ori";
        PlaybookCodeTok: Label 'XREF118', Locked = true;

    /// <summary>The wrong primary-key path warns in English.</summary>
    [Test]
    procedure PrimaryKeyUnderFieldsWarnsEnglish()
    begin
        VerifyPrimaryKeyWarning(1033, 'Step 30 reads @_current.fields.No_');
    end;

    /// <summary>The wrong primary-key path warns in Icelandic.</summary>
    [Test]
    procedure PrimaryKeyUnderFieldsWarnsIcelandic()
    begin
        VerifyPrimaryKeyWarning(1039, 'Skref 30 les @_current.fields.No_');
    end;

    /// <summary>A primary-key path and an ordinary field both resolve from the actual response shape.</summary>
    [Test]
    procedure CorrectPathsResolve()
    var
        Workspace: Codeunit "Playbook Workspace ori";
        Helper: Codeunit "Playbook JSON Helper ori";
        Request: JsonObject;
        Item: JsonObject;
        Value: JsonToken;
        ErrorText: Text;
    begin
        Workspace.Reset();
        Item.ReadFrom('{"id":"X118","primaryKey":{"No_":"X118"},"fields":{"Name":"Reference test"}}');
        Workspace.SetToken('_current', Item.AsToken());
        Request.ReadFrom('{"tableView":"WHERE(No.=CONST(@_current.primaryKey.No_))","name":"@_current.fields.Name"}');
        Assert.IsTrue(Helper.TryResolveWorkspaceRefs(Request, ErrorText), ErrorText);
        Request.Get('tableView', Value);
        Assert.AreEqual('WHERE(No.=CONST(X118))', Value.AsValue().AsText(), 'Filter uses the primary-key value');
        Request.Get('name', Value);
        Assert.AreEqual('Reference test', Value.AsValue().AsText(), 'Ordinary field resolves');
        Assert.AreEqual('', ErrorText, 'No error');
        Workspace.Reset();
    end;

    /// <summary>Missing embedded and standalone references fail, without partially rewriting the request.</summary>
    [Test]
    procedure UnresolvedRequestsAreRejected()
    var
        Workspace: Codeunit "Playbook Workspace ori";
        Helper: Codeunit "Playbook JSON Helper ori";
        Request: JsonObject;
        Value: JsonToken;
        ErrorText: Text;
    begin
        Workspace.Reset();
        Request.ReadFrom('{"tableView":"WHERE(No.=CONST(@_current.fields.No_))"}');
        Assert.IsFalse(Helper.TryResolveWorkspaceRefs(Request, ErrorText), 'Missing embedded key fails');
        Assert.IsTrue(ErrorText.Contains('@_current.fields.No_'), 'Error identifies the path');
        Request.Get('tableView', Value);
        Assert.AreEqual('WHERE(No.=CONST(@_current.fields.No_))', Value.AsValue().AsText(), 'Unsent request retained for diagnosis');
        Request.ReadFrom('{"nested":[{"value":"@10.missing"}]}');
        Assert.IsFalse(Helper.TryResolveWorkspaceRefs(Request, ErrorText), 'Nested standalone key fails');
        Assert.IsTrue(ErrorText.Contains('@10.missing'), 'Nested path identified');
        Workspace.Reset();
    end;

    /// <summary>Mail addresses and reference-looking text supplied as data are not rejected as template references.</summary>
    [Test]
    procedure LiteralMailAndResolvedDataRemainValid()
    var
        Workspace: Codeunit "Playbook Workspace ori";
        Helper: Codeunit "Playbook JSON Helper ori";
        Request: JsonObject;
        ErrorText: Text;
    begin
        Workspace.Reset();
        Workspace.SetValue('10.text', 'Mail support@example.com or quote @_current.missing');
        Request.ReadFrom('{"mail":"support@example.com","body":"@10.text"}');
        Assert.IsTrue(Helper.TryResolveWorkspaceRefs(Request, ErrorText), 'Only original template references are checked: ' + ErrorText);
        Workspace.Reset();
    end;

    /// <summary>Same-iteration references resolve before validation, preserving the published syntax.</summary>
    [Test]
    procedure SameIterationAndFilteredDumpResolve()
    var
        Workspace: Codeunit "Playbook Workspace ori";
        Helper: Codeunit "Playbook JSON Helper ori";
        Request: JsonObject;
        Value: JsonToken;
        ErrorText: Text;
    begin
        Workspace.Reset();
        Workspace.SetValue('_iter', '0');
        Workspace.SetValue('30.0.answer', 'yes');
        Request.ReadFrom('{"answer":"@30.@_iter.answer","dump":"@10,30"}');
        Assert.IsTrue(Helper.TryResolveWorkspaceRefs(Request, ErrorText), ErrorText);
        Request.Get('answer', Value);
        Assert.AreEqual('yes', Value.AsValue().AsText(), 'Iteration path resolves');
        Workspace.Reset();
    end;

    /// <summary>An unresolved Check is Failed rather than a successful answer of no.</summary>
    [Test]
    procedure SingleCheckMissingReferenceFails()
    begin
        VerifyRunnerRejects(1033, false, false);
    end;

    /// <summary>A forEach Check never dispatches an unresolved primary-key token.</summary>
    [Test]
    procedure ForEachCheckMissingReferenceFails()
    begin
        VerifyRunnerRejects(1033, true, false);
    end;

    /// <summary>A forEach Action also fails before dispatch, with an Icelandic diagnostic.</summary>
    [Test]
    procedure ForEachActionMissingReferenceFailsIcelandic()
    begin
        VerifyRunnerRejects(1039, true, true);
    end;

    local procedure VerifyPrimaryKeyWarning(LanguageId: Integer; ExpectedStart: Text)
    var
        Verify: Codeunit "Playbook Verify ori";
        Findings: JsonArray;
        Finding: JsonObject;
        Token: JsonToken;
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        Lib.CreatePlaybook(PlaybookCodeTok);
        Lib.AddStep(PlaybookCodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Records.Get", '{"tableName":"Customer","fieldNumbers":[1,2]}', 0, '', 0);
        Lib.AddStatusSuccessCondition(PlaybookCodeTok, 10);
        Lib.AddNoOfRecordsCondition(PlaybookCodeTok, 10);
        Lib.AddStep(PlaybookCodeTok, 30, "Playbook Step Type ori"::Check, "Message Type ori"::"Data.Records.Get", '{"tableView":"WHERE(No.=CONST(@_current.fields.No_)|No.=CONST(@_current.fields.No_))"}', 10, 'result', 0);
        Lib.AddStatusSuccessCondition(PlaybookCodeTok, 30);
        Verify.GetFindings(PlaybookCodeTok, Findings);
        Assert.AreEqual(1, Findings.Count(), 'Repeated wrong path warns once');
        Findings.Get(0, Token);
        Finding := Token.AsObject();
        Finding.Get('code', Token);
        Assert.AreEqual('UnknownFieldReference', Token.AsValue().AsText(), 'Warning code');
        Finding.Get('severity', Token);
        Assert.AreEqual('warning', Token.AsValue().AsText(), 'Severity');
        Finding.Get('message', Token);
        Assert.IsTrue(Token.AsValue().AsText().StartsWith(ExpectedStart), 'Localized explanation');
        Finding.Get('nextStep', Token);
        Assert.IsTrue(Token.AsValue().AsText().Contains('@_current.primaryKey.No_'), 'Corrective path');
        Lib.Cleanup(PlaybookCodeTok);
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure VerifyRunnerRejects(LanguageId: Integer; ForEachStep: Boolean; ActionStep: Boolean)
    var
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        StepType: Enum "Playbook Step Type ori";
        InstanceId: Guid;
        StepNo: Integer;
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        Lib.CreatePlaybook(PlaybookCodeTok);
        StepNo := 10;
        if ForEachStep then begin
            // This source reads only the playbook created by this test, never a shared customer fixture.
            Lib.AddStep(PlaybookCodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Records.Get", '{"tableName":"Playbook ori","tableView":"WHERE(Code=CONST(XREF118))"}', 0, '', 0);
            StepNo := 30;
        end;
        StepType := StepType::Check;
        if ActionStep then
            StepType := StepType::Action;
        if ForEachStep then
            Lib.AddStep(PlaybookCodeTok, StepNo, StepType, "Message Type ori"::"Data.Records.Get", '{"tableName":"Playbook ori","tableView":"WHERE(Code=CONST(@_current.fields.Code))"}', 10, 'result', 0)
        else
            Lib.AddStep(PlaybookCodeTok, StepNo, StepType, "Message Type ori"::"Data.Records.Get", '{"tableName":"Playbook ori","tableView":"WHERE(Code=CONST(@_initial.missing))"}', 0, '', 0);
        Lib.AddStatusSuccessCondition(PlaybookCodeTok, StepNo);
        Lib.RunPlaybook(PlaybookCodeTok, InstanceId);
        Instance.Get(InstanceId);
        Assert.AreEqual(Instance.Status::Failed, Instance.Status, 'Run fails on an unresolved token');
        Assert.AreEqual(1, Instance."Steps Failed", 'Exactly one failed request');
        StepLog.Get(InstanceId, StepNo, 0);
        Assert.AreEqual(StepLog.Status::Failed, StepLog.Status, 'Technical failure, never answered no');
        Assert.IsTrue(StepLog."Error Text".Contains('@_'), 'Log identifies unresolved reference');
        Assert.AreEqual('', StepLog.GetResponseReceived(), 'No response because dispatch never ran');
        Lib.Cleanup(PlaybookCodeTok);
        GlobalLanguage(PreviousLanguage);
    end;

    // ---- #401: CARD-CHARGE-MONTH and CARD-CHARGE-DAILY on scripted card charge types. No free test codeunit ID, so they are here. ----

    /// <summary>AC1: a line whose retryAfter has passed gets one more attempt; a line that is not due keeps its count and is not cancelled.</summary>
    [Test]
    procedure AC401_DailyRetriesOnlyDueLines()
    begin
        DailyRetriesOnlyDueLines(1033);
        DailyRetriesOnlyDueLines(1039);
    end;

    local procedure DailyRetriesOnlyDueLines(LanguageId: Integer)
    var
        Card: Record "Card Charge Fixture ori";
        BatchId: Guid;
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        BatchId := InitializeCards();
        Card.AddLine(BatchId, 1, 'Running', 'C1', 'RetryAllowed', 'PAID');
        Card.SetHistory(1, '05', '05', CurrentDateTime() - 60000);
        Card.AddLine(BatchId, 2, 'Running', 'C2', 'RetryAllowed', 'PAID');
        Card.SetHistory(1, '51', '51', CurrentDateTime() + 3600000);
        RunCards(DailyTok, '', "Playbook Inst. Status ori"::Completed);
        AssertLine(BatchId, 1, 'Paid', 2);
        AssertLine(BatchId, 2, 'RetryAllowed', 1);
        Assert.AreEqual(1, CountSteps(60), 'Run is called once per batch and day');
        CleanupCards();
        GlobalLanguage(PreviousLanguage);
    end;

    /// <summary>AC3: an Unknown line is reported, keeps its attempt count after two more runs and is never cancelled.</summary>
    [Test]
    procedure AC401_UnknownIsReportedAndNeverChargedAgain()
    var
        Card: Record "Card Charge Fixture ori";
        BatchId: Guid;
    begin
        BatchId := InitializeCards();
        Card.AddLine(BatchId, 1, 'Running', 'C1', 'Draft', 'UNKNOWN');
        Card.AddLine(BatchId, 2, 'Running', 'C2', 'RetryAllowed', '05');
        Card.SetHistory(1, '05', '05', CurrentDateTime() - 60000);
        RunCards(DailyTok, '', "Playbook Inst. Status ori"::Completed);
        AssertLine(BatchId, 1, 'Unknown', 1);
        RunCards(DailyTok, '', "Playbook Inst. Status ori"::Completed);
        AssertLine(BatchId, 1, 'Unknown', 1);
        Assert.AreEqual(1, AnswerOf(140).GetInteger('total'), 'The Unknown line is in the report');
        Assert.AreEqual(0, CountReleaseLogs(30, "Playbook Inst. Status ori"::Completed), 'Nothing is released');
        CleanupCards();
    end;

    /// <summary>Story #401, AC4: the delivered helper rereads and releases in one per-invoice commit group.</summary>
    [Test]
    procedure AC401_ReleaseUsesOneCommitGroup()
    var
        Step: Record "Playbook Step ori";
        CommitGroup: Codeunit "Playbook Effect Guard ori";
        Fixture: Codeunit "Condition Response Msg ori";
        Members: List of [Integer];
    begin
        InitializeCards();
        Fixture.ScriptResponse(CardContractTok);
        Examples.BuildCardChargeRelease();
        Step.Get('CARD-CHARGE-RELEASE', 20);
        Assert.IsFalse(Step."Commit After Step", 'The reread must share its transaction with Cancel');
        Assert.AreEqual(0, Step."Next Step No. (Success)", 'The group follows step-number order');
        Assert.AreEqual(0, Step."Next Step No. (Failure)", 'No explicit branch inside the group');
        Assert.IsTrue(CommitGroup.CommitsWithNext(Step), 'The runner must enter the commit-group path');
        CommitGroup.GetMembers(Step, Members);
        Assert.AreEqual(2, Members.Count(), 'The group contains exactly the reread and Cancel');
        Assert.AreEqual(20, Members.Get(1), 'Reread first');
        Assert.AreEqual(30, Members.Get(2), 'Cancel last');
        Assert.AreEqual('', CommitGroup.GetRunRefusal(Step), 'The group must be runnable');
        Assert.IsTrue(Step.HasConditions("Playbook Cond. Type ori"::Start), 'Start conditions belong on the first group member');
        Step.Get('CARD-CHARGE-RELEASE', 30);
        Assert.IsFalse(Step.HasConditions("Playbook Cond. Type ori"::Start), 'Cancel has no ignored Start conditions');
        Assert.IsTrue(Step."Commit After Step", 'Cancel ends the transaction group');
        AssertVerified('CARD-CHARGE-RELEASE');
        Fixture.ResetScript();
        CleanupCards();
    end;

    /// <summary>The scripted types cannot change a line between reads; assert both rules on the grouped reread instead.</summary>
    [Test]
    procedure AC401_RereadMustStillMatchReleaseRule()
    var
        ReleaseCondition: Record "Playbook Condition ori";
    begin
        InitializeCards();
        Examples.BuildCardChargeRelease();
        ReleaseCondition.FilterForStep('CARD-CHARGE-RELEASE', 20, "Playbook Cond. Type ori"::Success);
        Assert.AreEqual(7, ReleaseCondition.Count(), 'Exactly two complete alternatives, with no status-only group');
        AssertReleaseSuccess(1, 1, 'status', "Playbook Cond. Operator ori"::Equals, 'Success');
        AssertReleaseSuccess(1, 2, 'total', "Playbook Cond. Operator ori"::Equals, '1');
        AssertReleaseSuccess(1, 3, 'lines[0].status', "Playbook Cond. Operator ori"::Equals, 'Failed');
        AssertReleaseSuccess(2, 1, 'status', "Playbook Cond. Operator ori"::Equals, 'Success');
        AssertReleaseSuccess(2, 2, 'total', "Playbook Cond. Operator ori"::Equals, '1');
        AssertReleaseSuccess(2, 3, 'lines[0].statusReason', "Playbook Cond. Operator ori"::Equals, 'CARD_RETRY_DENIED');
        AssertReleaseSuccess(2, 4, 'lines[0].attemptCount', "Playbook Cond. Operator ori"::GreaterOrEqual, '4');
        CleanupCards();
    end;

    local procedure AssertReleaseSuccess(GroupNo: Integer; Position: Integer; ExpectedPath: Text; ExpectedOperator: Enum "Playbook Cond. Operator ori"; ExpectedValue: Text)
    var
        ReleaseCondition: Record "Playbook Condition ori";
    begin
        ReleaseCondition.SetLoadFields(Path, Operator, "Value");
        ReleaseCondition.Get('CARD-CHARGE-RELEASE', 20, "Playbook Cond. Type ori"::Success, GroupNo, Position * 10000);
        Assert.AreEqual(ExpectedPath, ReleaseCondition.Path, 'The predicate reads the current response');
        Assert.AreEqual(ExpectedOperator, ReleaseCondition.Operator, ExpectedPath);
        Assert.AreEqual(ExpectedValue, ReleaseCondition."Value", ExpectedPath);
    end;

    /// <summary>AC4: a Failed line is released with the payment method and due date of the parameters.</summary>
    [Test]
    procedure AC401_FailedIsReleased()
    var
        Card: Record "Card Charge Fixture ori";
        BatchId: Guid;
    begin
        BatchId := InitializeCards();
        Card.AddLine(BatchId, 1, 'Running', 'C1', 'Draft', 'NEVER');
        RunCards(DailyTok, '{"paymentMethodCode":"FALLBACK","dueDate":"2027-01-15"}', "Playbook Inst. Status ori"::Completed);
        AssertLine(BatchId, 1, 'Cancelled', 1);
        Card.Get(BatchId, 1);
        Assert.AreEqual('FALLBACK', Card."Payment Method Code", 'Payment method of the parameters');
        Assert.AreEqual(20270115D, Card."Due Date", 'Due date of the parameters');
        CleanupCards();
    end;

    /// <summary>AC4: a blank and a missing dueDate keep the due date of the invoice.</summary>
    [Test]
    procedure AC401_BlankDueDateKeepsTheDueDate()
    var
        Card: Record "Card Charge Fixture ori";
        BatchId: Guid;
        Parameters: Text;
    begin
        foreach Parameters in '{"paymentMethodCode":"FALLBACK","dueDate":""};{"paymentMethodCode":"FALLBACK"}'.Split(';') do begin
            BatchId := InitializeCards();
            Card.AddLine(BatchId, 1, 'Completed', 'C1', 'Failed', '');
            Card."Due Date" := 20261224D;
            Card.Modify(false);
            RunCards(DailyTok, Parameters, "Playbook Inst. Status ori"::Completed);
            AssertLine(BatchId, 1, 'Cancelled', 0);
            Card.Get(BatchId, 1);
            Assert.AreEqual(20261224D, Card."Due Date", Parameters);
        end;
        CleanupCards();
    end;

    /// <summary>AC4: a line whose four attempts with 05 or 51 are used up is denied and released in the same run.</summary>
    [Test]
    procedure AC401_UsedUpAttemptsAreReleased()
    var
        Card: Record "Card Charge Fixture ori";
        BatchId: Guid;
    begin
        BatchId := InitializeCards();
        Card.AddLine(BatchId, 1, 'Running', 'C1', 'RetryAllowed', 'PAID');
        Card.SetHistory(4, '05', '05', CurrentDateTime() - 60000);
        Card.AddLine(BatchId, 2, 'Running', 'C2', 'RetryAllowed', 'PAID');
        Card.SetHistory(4, '51', '51', CurrentDateTime() - 60000);
        RunCards(DailyTok, '', "Playbook Inst. Status ori"::Completed);
        AssertLine(BatchId, 1, 'Cancelled', 4);
        AssertLine(BatchId, 2, 'Cancelled', 4);
        CleanupCards();
    end;

    /// <summary>AC4: a RetryAllowed line that meets only some of the four conditions is reported and not released.</summary>
    [Test]
    procedure AC401_PartlyMatchingLinesAreOnlyReported()
    var
        Card: Record "Card Charge Fixture ori";
        BatchId: Guid;
        LineNo: Integer;
    begin
        BatchId := InitializeCards();
        // Not due yet, with an old denial.
        Card.AddLine(BatchId, 1, 'Running', 'C1', 'RetryAllowed', 'DENY');
        Card.SetHistory(4, 'CARD_RETRY_DENIED', '05', CurrentDateTime() + 3600000);
        // Denied with three attempts, as after a changed amount.
        Card.AddLine(BatchId, 2, 'Running', 'C2', 'RetryAllowed', 'DENY');
        Card.SetHistory(3, '05', '05', CurrentDateTime() - 60000);
        // Denied with a code that Treasury does not count.
        Card.AddLine(BatchId, 3, 'Running', 'C3', 'RetryAllowed', 'DENY');
        Card.SetHistory(4, '91', '91', CurrentDateTime() - 60000);
        // Four attempts and not denied yet.
        Card.AddLine(BatchId, 4, 'Running', 'C4', 'RetryAllowed', 'DENY');
        Card.SetHistory(4, '51', '51', CurrentDateTime() + 3600000);
        // Denied without a time for the next attempt.
        Card.AddLine(BatchId, 5, 'Running', 'C5', 'RetryAllowed', 'DENY');
        Card.SetHistory(4, 'CARD_RETRY_DENIED', '05', 0DT);
        RunCards(DailyTok, '', "Playbook Inst. Status ori"::Completed);
        for LineNo := 1 to 5 do begin
            Card.Get(BatchId, LineNo);
            Assert.AreEqual('RetryAllowed', Card."Line Status", StrSubstNo(LineTok, LineNo));
        end;
        Assert.AreEqual(5, AnswerOf(160).GetInteger('total'), 'All are in the report');
        CleanupCards();
    end;

    /// <summary>AC4: the lines of one customer are one charge. Both are released, the second is skipped and the run is Completed.</summary>
    [Test]
    procedure AC401_GroupedLinesAreReleasedOnce()
    var
        Card: Record "Card Charge Fixture ori";
        BatchId: Guid;
        LineNo: Integer;
    begin
        BatchId := InitializeCards();
        Card.AddLine(BatchId, 1, 'Running', 'C1', 'Draft', 'NEVER');
        Card.AddLine(BatchId, 2, 'Running', 'C1', 'Draft', 'NEVER');
        for LineNo := 3 to 4 do begin
            Card.AddLine(BatchId, LineNo, 'Running', 'C2', 'RetryAllowed', 'PAID');
            Card.SetHistory(4, '51', '51', CurrentDateTime() - 60000);
        end;
        RunCards(DailyTok, '', "Playbook Inst. Status ori"::Completed);
        for LineNo := 1 to 4 do begin
            Card.Get(BatchId, LineNo);
            Assert.AreEqual('Cancelled', Card."Line Status", StrSubstNo(LineTok, LineNo));
        end;
        Assert.AreEqual(2, CountReleaseLogs(30, "Playbook Inst. Status ori"::Completed), 'One release for each customer');
        Assert.AreEqual(2, CountReleaseLogs(20, "Playbook Inst. Status ori"::Cancelled), 'The second line of each customer is skipped');
        CleanupCards();
    end;

    /// <summary>AC4: a refused release makes the run Failed, and the other lines are still released.</summary>
    [Test]
    procedure AC401_RefusedReleaseFailsTheRun()
    var
        Card: Record "Card Charge Fixture ori";
        BatchId: Guid;
    begin
        BatchId := InitializeCards();
        Card.AddLine(BatchId, 1, 'Completed', 'C1', 'Failed', '');
        Card.Refuse('Test.CardCharge.Cancel');
        RunCards(DailyTok, '', "Playbook Inst. Status ori"::Failed);
        AssertLine(BatchId, 1, 'Failed', 0);
        AssertRunError(80, 'playbookStatus');
        Assert.AreEqual(1, CountReleaseLogs(30, "Playbook Inst. Status ori"::Failed), 'The refused release is in the log of the release run');
        CleanupCards();
    end;

    /// <summary>A list answers at most 100 rows. The reports reach the rows after the first 100 in the same run.</summary>
    [Test]
    procedure AC401_ReportsReachRowsAfterTheFirstPage()
    var
        Card: Record "Card Charge Fixture ori";
        BatchId: Guid;
        DraftBatchId: Guid;
        LineNo: Integer;
    begin
        BatchId := InitializeCards();
        for LineNo := 1 to 101 do begin
            Card.AddLine(BatchId, LineNo, 'Running', CopyStr('C' + Format(LineNo), 1, 20), 'Unknown', '');
            DraftBatchId := CreateGuid();
            Card.AddLine(DraftBatchId, 1000 + LineNo, 'Draft', CopyStr('D' + Format(LineNo), 1, 20), 'Draft', 'PAID');
        end;
        RunCards(DailyTok, '', "Playbook Inst. Status ori"::Completed);
        Assert.AreEqual(1, PageRows(140, 'lines'), 'The 101st unknown charge');
        Assert.AreEqual(1, PageRows(150, 'batches'), 'The 101st batch nobody started');
        CleanupCards();
    end;

    /// <summary>The 101st card that expires is on the second page of the report.</summary>
    [Test]
    procedure AC401_ExpiringCardsReachTheSecondPage()
    var
        Card: Record "Card Charge Fixture ori";
        BatchId: Guid;
        LineNo: Integer;
    begin
        BatchId := InitializeCards();
        for LineNo := 1 to 101 do
            Card.AddLine(BatchId, LineNo, 'Card', CopyStr('C' + Format(LineNo), 1, 20), 'Card', '');
        RunCards(DailyTok, '{"paymentMethodCode":"FALLBACK","expiringTo":"2027-01"}', "Playbook Inst. Status ori"::Completed);
        Assert.AreEqual(1, PageRows(40, 'cards'), 'The 101st card');
        CleanupCards();
    end;

    /// <summary>The 101st started batch is read and continued in the same run.</summary>
    [Test]
    procedure AC401_StartedBatchesReachTheSecondPage()
    var
        Card: Record "Card Charge Fixture ori";
        LineNo: Integer;
    begin
        InitializeCards();
        // The waiting time is not over, so every batch stays Running and the list does not get shorter.
        for LineNo := 1 to 101 do begin
            Card.AddLine(CreateGuid(), LineNo, 'Running', CopyStr('C' + Format(LineNo), 1, 20), 'RetryAllowed', 'PAID');
            Card.SetHistory(1, '51', '51', CurrentDateTime() + 86400000);
        end;
        RunCards(DailyTok, '', "Playbook Inst. Status ori"::Completed);
        Assert.AreEqual(1, PageRows(50, 'batches'), 'The 101st batch');
        CleanupCards();
    end;

    /// <summary>A line with no tries left is released when 100 lines that may not be released are listed before it.</summary>
    [Test]
    procedure AC401_ReleaseReachesLinesAfterTheFirstPage()
    var
        Card: Record "Card Charge Fixture ori";
        BatchId: Guid;
        LineNo: Integer;
    begin
        BatchId := InitializeCards();
        for LineNo := 1 to 101 do begin
            Card.AddLine(BatchId, LineNo, 'Running', CopyStr('C' + Format(LineNo), 1, 20), 'RetryAllowed', 'PAID');
            Card.SetHistory(1, '51', '51', CurrentDateTime() + 86400000);
        end;
        Card.Get(BatchId, 101);
        Card.SetHistory(4, 'CARD_RETRY_DENIED', '51', CurrentDateTime() - 60000);
        RunCards(DailyTok, '', "Playbook Inst. Status ori"::Completed);
        AssertLine(BatchId, 101, 'Cancelled', 4);
        AssertLine(BatchId, 100, 'RetryAllowed', 1);
        CleanupCards();
    end;

    /// <summary>A release shortens the list it came from. The lines a run passes over are released by the next run.</summary>
    [Test]
    procedure AC401_NextRunReleasesWhatARunPassedOver()
    var
        Card: Record "Card Charge Fixture ori";
        BatchId: Guid;
        LineNo: Integer;
    begin
        BatchId := InitializeCards();
        for LineNo := 1 to 102 do
            Card.AddLine(BatchId, LineNo, 'Completed', CopyStr('C' + Format(LineNo), 1, 20), 'Failed', '');
        RunCards(DailyTok, '', "Playbook Inst. Status ori"::Completed);
        Card.SetRange("Line Status", 'Failed');
        Assert.AreEqual(2, Card.Count(), 'The first run releases the first page');
        StartCards(DailyTok, '', "Playbook Inst. Status ori"::Completed);
        Assert.AreEqual(0, Card.Count(), 'The second run releases the rest');
        CleanupCards();
    end;

    // The rows the second page of a paged step answered.
    local procedure PageRows(StepNo: Integer; Name: Text): Integer
    var
        StepLog: Record "Playbook Step Log ori";
        Answer: JsonObject;
        Token: JsonToken;
    begin
        StepLog.Get(LastInstanceId, StepNo, 1);
        Answer.ReadFrom(StepLog.GetResponseReceived());
        Answer.Get(Name, Token);
        exit(Token.AsArray().Count());
    end;

    /// <summary>AC2: without BIFROST TToken ori the run ends before a card is charged.</summary>
    [Test]
    procedure AC401_TokenRefusalEndsTheRunBeforeCharging()
    var
        Card: Record "Card Charge Fixture ori";
        PlaybookStep: Record "Playbook Step ori";
        BatchId: Guid;
    begin
        BatchId := InitializeCards();
        Card.AddLine(BatchId, 1, 'Running', 'C1', 'Draft', 'PAID');
        Card.Refuse('Test.CardToken.List');
        RunCards(DailyTok, '', "Playbook Inst. Status ori"::Failed);
        AssertLine(BatchId, 1, 'Draft', 0);
        AssertRunError(30, 'CARD_CHARGE_ACCESS_DENIED');
        Assert.AreEqual(0, CountSteps(50) + CountSteps(60), 'No later step runs');
        PlaybookStep.Get(DailyTok, 30);
        Assert.IsTrue(PlaybookStep.HasConditions("Playbook Cond. Type ori"::Start), 'Without a Start condition the run is refused before there is a log');
        PlaybookStep.Get(DailyTok, 60);
        Assert.IsTrue(PlaybookStep.HasConditions("Playbook Cond. Type ori"::Start), 'The same for the charge');
        CleanupCards();
    end;

    /// <summary>AC2: without BIFROST TCharge ori the first Run is refused, there is no second try and nothing is released. The next run starts as usual.</summary>
    [Test]
    procedure AC401_ChargeRefusalEndsTheRunWithoutRetry()
    var
        Card: Record "Card Charge Fixture ori";
        BatchId: Guid;
        OtherBatchId: Guid;
    begin
        BatchId := InitializeCards();
        OtherBatchId := CreateGuid();
        Card.AddLine(BatchId, 1, 'Running', 'C1', 'Draft', 'PAID');
        Card.AddLine(OtherBatchId, 2, 'Running', 'C2', 'Draft', 'PAID');
        Card.AddLine(OtherBatchId, 3, 'Running', 'C3', 'Failed', '');
        Card.Refuse('Test.CardCharge.Run');
        RunCards(DailyTok, '', "Playbook Inst. Status ori"::Failed);
        AssertRunError(60, 'CARD_CHARGE_ACCESS_DENIED');
        Assert.AreEqual(1, CountSteps(60), 'No second try');
        Assert.AreEqual(0, CountSteps(70), 'The run ends at once');
        AssertLine(OtherBatchId, 3, 'Failed', 0);

        Card.SetFilter("Refused Type", '<>%1', '');
        Card.DeleteAll(false);
        RunCards(DailyTok, '', "Playbook Inst. Status ori"::Completed);
        AssertLine(BatchId, 1, 'Paid', 1);
        AssertLine(OtherBatchId, 2, 'Paid', 1);
        CleanupCards();
    end;

    /// <summary>AC4: a blank and a missing payment method stop the run with the text of the playbook before anything is read or charged.</summary>
    [Test]
    procedure AC401_MissingPaymentMethodStopsTheRun()
    var
        Card: Record "Card Charge Fixture ori";
        Instance: Record "Playbook Instance ori";
        BatchId: Guid;
        Parameters: Text;
    begin
        foreach Parameters in '{"paymentMethodCode":""};{"dueDate":""}'.Split(';') do begin
            BatchId := InitializeCards();
            Card.AddLine(BatchId, 1, 'Running', 'C1', 'Draft', 'PAID');
            RunCards(DailyTok, Parameters, "Playbook Inst. Status ori"::Failed);
            Instance.Get(LastInstanceId);
            Assert.IsTrue(Instance."Error Text".Contains(Examples.CardStopText()), Instance."Error Text");
            Assert.AreEqual(0, CountSteps(30), 'Nothing is called');
            AssertLine(BatchId, 1, 'Draft', 0);
        end;
        CleanupCards();
    end;

    /// <summary>A batch that nobody has run is reported and never started; a batch that a person started is continued.</summary>
    [Test]
    procedure AC401_OnlyStartedBatchesAreContinued()
    var
        Card: Record "Card Charge Fixture ori";
        BatchId: Guid;
        StartedBatchId: Guid;
    begin
        BatchId := InitializeCards();
        StartedBatchId := CreateGuid();
        Card.AddLine(BatchId, 1, 'Draft', 'C1', 'Draft', 'PAID');
        Card.AddLine(StartedBatchId, 2, 'Running', 'C2', 'Draft', 'PAID');
        RunCards(DailyTok, '', "Playbook Inst. Status ori"::Completed);
        AssertLine(BatchId, 1, 'Draft', 0);
        AssertLine(StartedBatchId, 2, 'Paid', 1);
        Assert.AreEqual(1, AnswerOf(150).GetInteger('total'), 'The batch that was not started is in the report');
        CleanupCards();
    end;

    /// <summary>The expiry report is skipped without expiringTo, has no lower limit without expiringFrom, and an invalid month is reported while cards are still charged.</summary>
    [Test]
    procedure AC401_ExpiryWindow()
    var
        Card: Record "Card Charge Fixture ori";
        StepLog: Record "Playbook Step Log ori";
        BatchId: Guid;
    begin
        InitializeCards();
        RunCards(DailyTok, '{"paymentMethodCode":"FALLBACK","expiringTo":""}', "Playbook Inst. Status ori"::Completed);
        StepLog.Get(LastInstanceId, 40, 0);
        Assert.AreEqual(StepLog.Status::Cancelled, StepLog.Status, 'Skipped');
        Assert.AreNotEqual('', StepLog."Error Text", 'The log says why');

        RunCards(DailyTok, '{"paymentMethodCode":"FALLBACK","expiringTo":"2027-01"}', "Playbook Inst. Status ori"::Completed);
        Assert.AreEqual('0001-01', RequestOf(40).GetText('expiringFrom'), 'No lower limit');
        Assert.AreEqual('2027-01', RequestOf(40).GetText('expiringTo'), 'The report shows its window');

        BatchId := InitializeCards();
        Card.AddLine(BatchId, 1, 'Running', 'C1', 'Draft', 'PAID');
        RunCards(DailyTok, '{"paymentMethodCode":"FALLBACK","expiringTo":"2027/1"}', "Playbook Inst. Status ori"::Failed);
        AssertRunError(40, 'expiringTo');
        AssertLine(BatchId, 1, 'Paid', 1);
        CleanupCards();
    end;

    /// <summary>AC1: the monthly playbook exports once and starts every batch of the selection; a finished batch is not run again.</summary>
    [Test]
    procedure AC401_MonthStartsEveryBatch()
    var
        Card: Record "Card Charge Fixture ori";
        BatchId: array[3] of Guid;
        Index: Integer;
    begin
        InitializeCards();
        for Index := 1 to 3 do begin
            BatchId[Index] := CreateGuid();
            Card.AddLine(BatchId[Index], Index, 'Staged', 'C1', 'Draft', 'PAID');
        end;
        RunCards(MonthTok, '', "Playbook Inst. Status ori"::Completed);
        for Index := 1 to 3 do
            AssertLine(BatchId[Index], Index, 'Paid', 1);
        Assert.AreEqual(1, CountSteps(10), 'One selection');
        Assert.AreEqual(2, CountSteps(40), 'The batch that is finished is not run again');
        CleanupCards();
    end;

    /// <summary>An empty selection ends as Completed and calls no Run.</summary>
    [Test]
    procedure AC401_MonthEmptySelectionCompletes()
    var
        StepLog: Record "Playbook Step Log ori";
    begin
        InitializeCards();
        RunCards(MonthTok, '', "Playbook Inst. Status ori"::Completed);
        StepLog.Get(LastInstanceId, 20, 0);
        Assert.AreEqual(StepLog.Status::Cancelled, StepLog.Status, 'Run is skipped');
        Assert.AreEqual('', StepLog.GetRequestSent(), 'Run is not called');
        CleanupCards();
    end;

    /// <summary>AC2: a monthly run without BIFROST TCharge ori ends as Failed and starts nothing. Without tableView nothing is selected.</summary>
    [Test]
    procedure AC401_MonthRefusals()
    var
        Card: Record "Card Charge Fixture ori";
        BatchId: Guid;
    begin
        BatchId := InitializeCards();
        Card.AddLine(BatchId, 1, 'Staged', 'C1', 'Draft', 'PAID');
        RunCards(MonthTok, '{"provider":"ValitorPay"}', "Playbook Inst. Status ori"::Failed);
        AssertRunError(10, 'tableView');
        Card.Refuse('Test.CardCharge.Run');
        RunCards(MonthTok, '', "Playbook Inst. Status ori"::Failed);
        AssertRunError(20, 'CARD_CHARGE_ACCESS_DENIED');
        Assert.AreEqual(1, CountSteps(20), 'No second try');
        AssertLine(BatchId, 1, 'Draft', 0);
        CleanupCards();
    end;

    /// <summary>Verify finds nothing wrong in either playbook when the types declare the fields of the Treasury contracts.</summary>
    [Test]
    procedure AC401_VerifyHasNoFindings()
    var
        Fixture: Codeunit "Condition Response Msg ori";
    begin
        Fixture.ScriptResponse(CardContractTok);
        Examples.BuildCardChargeMonth(MonthTok);
        AssertVerified(MonthTok);
        Examples.BuildCardChargeDaily(DailyTok);
        AssertVerified(DailyTok);
        AssertVerified('CARD-CHARGE-RELEASE');
        Fixture.ResetScript();
        CleanupCards();
    end;

    local procedure AssertVerified(PlaybookCode: Code[20])
    var
        Verify: Codeunit "Playbook Verify ori";
        Findings: JsonArray;
        FindingsText: Text;
    begin
        Verify.GetFindings(PlaybookCode, Findings);
        Findings.WriteTo(FindingsText);
        Assert.AreEqual('[]', FindingsText, PlaybookCode);
    end;

    /// <summary>The daily playbook runs with BIFROST PlaybAdm ori and without SUPER.</summary>
    [Test]
    procedure AC401_DailyRunsWithPlaybookPermissionSet()
    var
        Card: Record "Card Charge Fixture ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        BatchId: Guid;
    begin
        BatchId := InitializeCards();
        Card.AddLine(BatchId, 1, 'Running', 'C1', 'Draft', 'NEVER');
        Examples.BuildCardChargeDaily(DailyTok);
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetExactPermissionSet('BIFROST PlaybAdm ori');
        LowerPermissions.AddPermissionSet('BIFROST Read ori');
        LowerPermissions.AddPermissionSet('LOGIN');
        LowerPermissions.AddPermissionSet('Orch T Execute ori');
        Assert.IsTrue(LowerPermissions.HasChangedPermissions(), 'Permissions must be lowered');
        StartCards(DailyTok, '', "Playbook Inst. Status ori"::Completed);
        LowerPermissions.SetOutsideO365Scope();
        LowerPermissions.StopLoggingNAVPermissions();
        AssertLine(BatchId, 1, 'Cancelled', 1);
        CleanupCards();
    end;

    local procedure InitializeCards(): Guid
    var
        Card: Record "Card Charge Fixture ori";
        Fixture: Codeunit "Condition Response Msg ori";
    begin
        Fixture.ScriptResponse(CardContractTok);
        Card.ResetAll();
        exit(CreateGuid());
    end;

    local procedure CleanupCards()
    var
        Card: Record "Card Charge Fixture ori";
        Fixture: Codeunit "Condition Response Msg ori";
    begin
        Fixture.ResetScript();
        Card.ResetAll();
        Lib.Cleanup(MonthTok);
        Lib.Cleanup(DailyTok);
        Lib.Cleanup('CARD-CHARGE-RELEASE');
    end;

    // Builds the playbook and runs it. Blank parameters are the delivered parameters.json.
    local procedure RunCards(PlaybookCode: Code[20]; Parameters: Text; ExpectedStatus: Enum "Playbook Inst. Status ori")
    begin
        if PlaybookCode = MonthTok then
            Examples.BuildCardChargeMonth(PlaybookCode)
        else
            Examples.BuildCardChargeDaily(PlaybookCode);
        StartCards(PlaybookCode, Parameters, ExpectedStatus);
    end;

    local procedure StartCards(PlaybookCode: Code[20]; Parameters: Text; ExpectedStatus: Enum "Playbook Inst. Status ori")
    var
        Instance: Record "Playbook Instance ori";
        Runner: Codeunit "Playbook Runner ori";
        InitialRequest: BigText;
        FinalResponse: BigText;
    begin
        if Parameters = '' then
            Parameters := Examples.CardResource('parameters.json');
        InitialRequest.AddText(Parameters);
        Commit();
        Runner.Run(PlaybookCode, InitialRequest, FinalResponse, LastInstanceId);
        Instance.Get(LastInstanceId);
        Assert.AreEqual(ExpectedStatus, Instance.Status, Instance."Error Text");
    end;

    // Counts the step logs of CARD-CHARGE-RELEASE under all the runs it had since the test started.
    local procedure CountReleaseLogs(StepNo: Integer; Status: Enum "Playbook Inst. Status ori"): Integer
    var
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        Total: Integer;
    begin
        Instance.SetRange("Playbook Code", 'CARD-CHARGE-RELEASE');
        if Instance.FindSet() then
            repeat
                StepLog.SetRange("Instance ID", Instance.ID);
                StepLog.SetRange("Step No.", StepNo);
                StepLog.SetRange(Status, Status);
                Total += StepLog.Count();
            until Instance.Next() = 0;
        exit(Total);
    end;

    local procedure AssertLine(BatchId: Guid; LineNo: Integer; ExpectedStatus: Text; ExpectedAttempts: Integer)
    var
        Card: Record "Card Charge Fixture ori";
    begin
        Card.Get(BatchId, LineNo);
        Assert.AreEqual(ExpectedStatus, Card."Line Status", StrSubstNo(LineTok, LineNo));
        Assert.AreEqual(ExpectedAttempts, Card."Attempt Count", StrSubstNo(LineTok, LineNo));
    end;

    local procedure AssertRunError(StepNo: Integer; Expected: Text)
    var
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
    begin
        StepLog.Get(LastInstanceId, StepNo, 0);
        Assert.AreEqual(StepLog.Status::Failed, StepLog.Status, 'The step is Failed');
        Assert.IsTrue(StepLog."Error Text".Contains(Expected), StepLog."Error Text");
        Instance.Get(LastInstanceId);
        Assert.IsTrue(Instance."Error Text".Contains(Expected), Instance."Error Text");
    end;

    local procedure CountSteps(StepNo: Integer): Integer
    var
        StepLog: Record "Playbook Step Log ori";
    begin
        StepLog.SetRange("Instance ID", LastInstanceId);
        StepLog.SetRange("Step No.", StepNo);
        exit(StepLog.Count());
    end;

    local procedure AnswerOf(StepNo: Integer) Answer: JsonObject
    var
        StepLog: Record "Playbook Step Log ori";
    begin
        StepLog.Get(LastInstanceId, StepNo, 0);
        Answer.ReadFrom(StepLog.GetResponseReceived());
    end;

    local procedure RequestOf(StepNo: Integer) Request: JsonObject
    var
        StepLog: Record "Playbook Step Log ori";
    begin
        StepLog.Get(LastInstanceId, StepNo, 0);
        Request.ReadFrom(StepLog.GetRequestSent());
    end;

    var
        Examples: Codeunit "Playbook Example Library ori";
        LastInstanceId: Guid;
        MonthTok: Label 'XCARD-MONTH', Locked = true;
        DailyTok: Label 'XCARD-DAILY', Locked = true;
        LineTok: Label 'Line %1', Locked = true;
        CardContractTok: Label '{"contentType":"text/json","fields":[{"name":"status","type":"string"},{"name":"staged","type":"boolean"},{"name":"stagingId","type":"string"},{"name":"total","type":"integer"},{"name":"batches","type":"array"},{"name":"lines","type":"array"},{"name":"asOf","type":"string"}]}', Locked = true;
}
