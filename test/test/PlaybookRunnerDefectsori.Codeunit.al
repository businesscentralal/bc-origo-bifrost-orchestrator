namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.IO;
using System.TestLibraries.Utilities;

/// <summary>
/// Issue #183: playbook runner defects found on a customer replay. Exists ignores empty values, a reference
/// keeps the JSON type of its source, a Failed step always carries an error text, and Transform steps do not
/// log a message type of "0". Issue #288 (Commit After Step) adds the commit-group cases at the end. Unit-level, no live calls; the step scenarios run in en-US (1033) and is-IS (1039).
/// </summary>
codeunit 96485 "Playbook Runner Defects ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        Lib: Codeunit "Playbook Test Library ori";
        PlaybookCodeTok: Label 'RUN-183', Locked = true;
        FailingReportErrTxt: Label 'Deliberate failure from the test report.', Locked = true;
        RequestFormat1Tok: Label '{"reportId":%1,"expectedCount":1}', Locked = true;
        ConditionNotMetEnTxt: Label 'condition not met: path "isReady" Equals "true", actual (missing)', Locked = true;
        ConditionNotMetIsTxt: Label 'skilyrði ekki uppfyllt: slóð "isReady" Equals "true", raunverulegt gildi (missing)', Locked = true;
        CommitGroupCodeTok: Label 'CG-288', Locked = true;
        ListTemplateTok: Label '{"mode":"list"}', Locked = true;
        WriteTemplateTok: Label '{"mode":"write","source":"%1","item":"@_current.n","failOn":"%2"}', Locked = true;
        SingleTemplateTok: Label '{"mode":"write","source":"%1","item":"0","failOn":"%2"}', Locked = true;
        DeleteTemplate358Tok: Label '{"mode":"write","source":"CGD","item":"0","failOn":"%1","entryNo":"@30.entryNo"}', Locked = true;

    // ---- AC01: Exists ----------------------------------------------------------------------

    /// <summary>Exists is false for a missing path, null, an empty string, an empty array and an empty object.</summary>
    [Test]
    procedure Exists_IsFalseForMissingNullAndEmptyValues()
    var
        Helper: Codeunit "Playbook JSON Helper ori";
        Source: JsonObject;
    begin
        Source.ReadFrom('{"empty":"","nothing":null,"list":[],"obj":{}}');
        Assert.IsFalse(Helper.EvaluateCondition(Source, 'absent', "Playbook Cond. Operator ori"::Exists, ''), 'missing path');
        Assert.IsFalse(Helper.EvaluateCondition(Source, 'empty', "Playbook Cond. Operator ori"::Exists, ''), 'empty string');
        Assert.IsFalse(Helper.EvaluateCondition(Source, 'nothing', "Playbook Cond. Operator ori"::Exists, ''), 'null');
        Assert.IsFalse(Helper.EvaluateCondition(Source, 'list', "Playbook Cond. Operator ori"::Exists, ''), 'empty array');
        Assert.IsFalse(Helper.EvaluateCondition(Source, 'obj', "Playbook Cond. Operator ori"::Exists, ''), 'empty object');
    end;

    /// <summary>Exists is true for text, numbers (also 0), booleans (also false), and non-empty arrays and objects.</summary>
    [Test]
    procedure Exists_IsTrueForValues()
    var
        Helper: Codeunit "Playbook JSON Helper ori";
        Source: JsonObject;
    begin
        Source.ReadFrom('{"text":"x","blank":" ","zero":0,"no":false,"list":[1],"obj":{"a":1},"who":{"telegramChatId":"123"}}');
        Assert.IsTrue(Helper.EvaluateCondition(Source, 'text', "Playbook Cond. Operator ori"::Exists, ''), 'text');
        Assert.IsTrue(Helper.EvaluateCondition(Source, 'blank', "Playbook Cond. Operator ori"::Exists, ''), 'a space is a value');
        Assert.IsTrue(Helper.EvaluateCondition(Source, 'zero', "Playbook Cond. Operator ori"::Exists, ''), 'zero');
        Assert.IsTrue(Helper.EvaluateCondition(Source, 'no', "Playbook Cond. Operator ori"::Exists, ''), 'false');
        Assert.IsTrue(Helper.EvaluateCondition(Source, 'list', "Playbook Cond. Operator ori"::Exists, ''), 'array');
        Assert.IsTrue(Helper.EvaluateCondition(Source, 'obj', "Playbook Cond. Operator ori"::Exists, ''), 'object');
        Assert.IsTrue(Helper.EvaluateCondition(Source, 'who.telegramChatId', "Playbook Cond. Operator ori"::Exists, ''), 'nested text');
    end;

    // ---- AC02: references keep the JSON type -----------------------------------------------

    /// <summary>A digit-only Code stays a string, an Integer stays a number, a boolean stays a boolean.</summary>
    [Test]
    procedure Reference_KeepsJsonTypeOfSource()
    var
        Workspace: Codeunit "Playbook Workspace ori";
        Helper: Codeunit "Playbook JSON Helper ori";
        Item: JsonObject;
        Request: JsonObject;
        RequestText: Text;
    begin
        Workspace.Reset();
        Item.ReadFrom('{"primaryKey":{"No_":"1001","EntryNo_":42},"fields":{"Code":"007","Amount":1.5,"Open":true,"Name":"Bob"}}');
        Workspace.SetToken('_current', Item.AsToken());
        Request.ReadFrom('{"invoiceNo":"@_current.primaryKey.No_","entryNo":"@_current.primaryKey.EntryNo_","code":"@_current.fields.Code","amount":"@_current.fields.Amount","open":"@_current.fields.Open","name":"@_current.fields.Name","text":"No @_current.primaryKey.No_"}');
        Helper.ResolveWorkspaceRefs(Request);
        Request.WriteTo(RequestText);
        Assert.AreEqual('{"invoiceNo":"1001","entryNo":42,"code":"007","amount":1.5,"open":true,"name":"Bob","text":"No 1001"}', RequestText, 'types kept');
        Workspace.Reset();
    end;

    /// <summary>A reference to a missing value is still rejected before dispatch (edge case).</summary>
    [Test]
    procedure Reference_ToMissingValueIsRejected()
    var
        Workspace: Codeunit "Playbook Workspace ori";
        Helper: Codeunit "Playbook JSON Helper ori";
        Request: JsonObject;
        ErrorText: Text;
    begin
        Workspace.Reset();
        Request.ReadFrom('{"invoiceNo":"@_current.primaryKey.No_"}');
        Assert.IsFalse(Helper.TryResolveWorkspaceRefs(Request, ErrorText), 'missing reference fails');
        Assert.AreNotEqual('', ErrorText, 'error text');
        Workspace.Reset();
    end;

    // ---- AC03: a Failed step says why ------------------------------------------------------

    /// <summary>A failed Success condition is named, in English.</summary>
    [Test]
    procedure FailedCondition_NamesTheCondition_1033()
    begin
        VerifyConditionFailure(1033, ConditionNotMetEnTxt);
    end;

    /// <summary>A failed Success condition is named, in Icelandic.</summary>
    [Test]
    procedure FailedCondition_NamesTheCondition_1039()
    begin
        VerifyConditionFailure(1039, ConditionNotMetIsTxt);
    end;

    /// <summary>A message that answered status Error gives code: error, in English.</summary>
    [Test]
    procedure MessageError_GivesTheResponseError_1033()
    begin
        VerifyMessageError(1033);
    end;

    /// <summary>A message that answered status Error gives code: error, in Icelandic.</summary>
    [Test]
    procedure MessageError_GivesTheResponseError_1039()
    begin
        VerifyMessageError(1039);
    end;

    /// <summary>Every failed iteration of a forEach step carries an error text.</summary>
    [Test]
    procedure ForEachFailedCondition_NamesTheCondition()
    var
        StepLog: Record "Playbook Step Log ori";
        InstanceId: Guid;
    begin
        Lib.CreatePlaybook(PlaybookCodeTok);
        Lib.AddLayoutSourceStep(PlaybookCodeTok, 10);
        Lib.AddStep(PlaybookCodeTok, 30, "Playbook Step Type ori"::Action, "Message Type ori"::"Help.Implementation.Get", HelpRequest(), 10, 'layouts', 0);
        Lib.AddSuccessCondition(PlaybookCodeTok, 30, 'isReady', 'true');
        Lib.RunPlaybook(PlaybookCodeTok, InstanceId);
        StepLog.SetRange("Instance ID", InstanceId);
        StepLog.SetRange("Step No.", 30);
        StepLog.SetRange(Status, StepLog.Status::Failed);
        Assert.IsTrue(StepLog.FindSet(), 'Failed iterations expected');
        repeat
            Assert.IsTrue(StepLog."Error Text".Contains('isReady'), 'Iteration error text names the path: ' + StepLog."Error Text");
        until StepLog.Next() = 0;
        Lib.Cleanup(PlaybookCodeTok);
    end;

    /// <summary>The explanation is never empty, also for an empty response and when nothing explains the failure.</summary>
    [Test]
    procedure DescribeStepFailure_IsNeverEmpty()
    var
        Helper: Codeunit "Playbook JSON Helper ori";
    begin
        Lib.CreatePlaybook(PlaybookCodeTok);
        Lib.AddStep(PlaybookCodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Help.Implementation.Get", HelpRequest(), 0, '', 0);
        Assert.AreNotEqual('', Helper.DescribeStepFailure('', PlaybookCodeTok, 10, "Playbook Cond. Type ori"::Success), 'empty response');
        Assert.AreNotEqual('', Helper.DescribeStepFailure('not json', PlaybookCodeTok, 10, "Playbook Cond. Type ori"::Success), 'not JSON');
        Assert.AreNotEqual('', Helper.DescribeStepFailure('{"status":"Success"}', PlaybookCodeTok, 10, "Playbook Cond. Type ori"::Success), 'no condition');
        Assert.AreEqual('ConfirmationRequired: Confirm first.', Helper.DescribeStepFailure('{"status":"Error","code":"ConfirmationRequired","error":"Confirm first."}', PlaybookCodeTok, 10, "Playbook Cond. Type ori"::Success), 'code: error');
        Lib.Cleanup(PlaybookCodeTok);
    end;

    // ---- AC04: Transform steps do not log a message type -----------------------------------

    /// <summary>A Transform step reports its step type, and its log keeps a blank message type, never "0".</summary>
    [Test]
    procedure Transform_LogsStepTypeNotZero()
    var
        Step: Record "Playbook Step ori";
        Mapping: Record "Playbook Transform ori";
        StepLog: Record "Playbook Step Log ori";
        Runner: Codeunit "Playbook Runner ori";
        Workspace: Codeunit "Playbook Workspace ori";
        InitialRequest: BigText;
        Response: BigText;
        InstanceId: Guid;
        Result: Text;
    begin
        Lib.CreatePlaybook(PlaybookCodeTok);
        Step.Init();
        Step."Playbook Code" := PlaybookCodeTok;
        Step."Step No." := 10;
        Step."Step Kind" := Step."Step Kind"::Transform;
        Step.Insert(true);
        Step.SetRequestTemplate('{"value":"A"}');
        Step.Disabled := false;
        Step.Modify(true);
        Mapping.Init();
        Mapping."Playbook Code" := PlaybookCodeTok;
        Mapping."Step No." := 10;
        Mapping."Line No." := 10000;
        Mapping."Target Path" := 'out';
        Mapping."Source Path" := 'value';
        Mapping.Operation := "Transform Operation ori"::Copy;
        Mapping.Insert(true);
        Commit();
        Runner.Run(PlaybookCodeTok, InitialRequest, Response, InstanceId);
        Assert.IsTrue(Workspace.GetValue('_steps.10.messageType', Result), '_steps.10.messageType exists');
        Assert.AreEqual('Transform', Result, 'step type');
        StepLog.SetRange("Instance ID", InstanceId);
        Assert.IsTrue(StepLog.FindFirst(), 'step log');
        Assert.AreEqual(0, StepLog."Message Type".AsInteger(), 'no message type stored');
        Assert.AreEqual('', StepLog.GetMessageTypeText(), 'the log shows blank, never 0');
        Lib.Cleanup(PlaybookCodeTok);
        Commit();
    end;

    local procedure VerifyConditionFailure(LanguageId: Integer; ExpectedText: Text)
    var
        StepLog: Record "Playbook Step Log ori";
        InstanceId: Guid;
        PreviousLanguage: Integer;
    begin
        // [SCENARIO] A step whose Success condition does not hold is Failed with the condition named
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        Lib.CreatePlaybook(PlaybookCodeTok);
        Lib.AddStep(PlaybookCodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Help.Implementation.Get", HelpRequest(), 0, '', 0);
        Lib.AddSuccessCondition(PlaybookCodeTok, 10, 'isReady', 'true');
        Lib.RunPlaybook(PlaybookCodeTok, InstanceId);
        StepLog.Get(InstanceId, 10, 0);
        Assert.AreEqual(StepLog.Status::Failed, StepLog.Status, 'Step is Failed');
        Assert.IsTrue(StepLog."Error Text".Contains(ExpectedText), 'Expected "' + ExpectedText + '" in: ' + StepLog."Error Text");
        Assert.IsTrue(StepLog."Error Text".StartsWith('Success') or (StepLog."Error Text".Contains('Success')), 'Condition type named: ' + StepLog."Error Text");
        Lib.Cleanup(PlaybookCodeTok);
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure VerifyMessageError(LanguageId: Integer)
    var
        StepLog: Record "Playbook Step Log ori";
        InstanceId: Guid;
        PreviousLanguage: Integer;
    begin
        // [SCENARIO] A step whose message answered status Error is Failed with the response's error text
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        Lib.CreatePlaybook(PlaybookCodeTok);
        Lib.AddStep(PlaybookCodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.Report.Run", StrSubstNo(RequestFormat1Tok, Report::"Test Failing Report"), 0, '', 0);
        Lib.AddSuccessCondition(PlaybookCodeTok, 10, 'status', 'Success');
        Lib.RunPlaybook(PlaybookCodeTok, InstanceId);
        StepLog.Get(InstanceId, 10, 0);
        Assert.AreEqual(StepLog.Status::Failed, StepLog.Status, 'Step is Failed');
        Assert.IsTrue(StepLog."Error Text".Contains(FailingReportErrTxt), 'The response error is the error text: ' + StepLog."Error Text");
        Assert.AreNotEqual('', StepLog.GetMessageTypeText(), 'A message step keeps its message type text');
        Lib.Cleanup(PlaybookCodeTok);
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure HelpRequest(): Text
    begin
        exit('{"messageTypes":["Orchestrator.Playbook.Schedule"],"chapters":["parameters"]}');
    end;

    // ---- Issue #288: Commit After Step. Linked steps run row-wise per item inside one isolated scope and commit once;
    // a failing member rolls the item back. The fixture writes a Test Run Marker per call, so the marker rows show the
    // execution order and exactly what was committed. Moved from 96479 (object ID clash, Claude Code 04.12.2026). ----

    /// <summary>AC1: the field defaults to true and a playbook without it runs column-wise exactly as before.</summary>
    [Test]
    procedure NoFlag_RunsColumnWiseAsBefore()
    var
        Step: Record "Playbook Step ori";
        InstanceId: Guid;
    begin
        BuildIterating('', '');
        Step.Get(CommitGroupCodeTok, 30);
        Assert.IsTrue(Step."Commit After Step", 'Default is true');

        Lib.RunPlaybook(CommitGroupCodeTok, InstanceId);

        AssertMarkers('CGA1|CGA2|CGA3|CGB1|CGB2|CGB3');
        Cleanup();
    end;

    /// <summary>AC2 + AC9: linked steps run A1 B1 A2 B2 A3 B3 and every member has its own step log row per item.</summary>
    [Test]
    procedure Linked_RunsRowWisePerItem()
    var
        StepLog: Record "Playbook Step Log ori";
        InstanceId: Guid;
    begin
        BuildIterating('', '');
        SetFlag(30);

        Lib.RunPlaybook(CommitGroupCodeTok, InstanceId);

        AssertMarkers('CGA1|CGB1|CGA2|CGB2|CGA3|CGB3');
        StepLog.SetRange("Instance ID", InstanceId);
        StepLog.SetFilter("Step No.", '30|40');
        StepLog.SetRange(Status, StepLog.Status::Completed);
        Assert.AreEqual(6, StepLog.Count(), 'One Completed log row per member per item');
        AssertInstanceStatus(InstanceId, "Playbook Inst. Status ori"::Completed);
        Cleanup();
    end;

    /// <summary>AC3: B fails for item 2: A's write for item 2 is rolled back, items 1 and 3 commit, the log shows failure and rollback.</summary>
    [Test]
    procedure LastMemberFails_RollsBackOnlyThatItem()
    var
        StepLog: Record "Playbook Step Log ori";
        InstanceId: Guid;
    begin
        BuildIterating('', '2');
        SetFlag(30);

        Lib.RunPlaybook(CommitGroupCodeTok, InstanceId);

        AssertMarkers('CGA1|CGB1|CGA3|CGB3');
        StepLog.Get(InstanceId, 40, 1);
        Assert.AreEqual(StepLog.Status::Failed, StepLog.Status, 'B item 2 failed');
        Assert.IsTrue(StepLog."Error Text".Contains('Forced failure at CGB2'), 'B carries its error: ' + StepLog."Error Text");
        StepLog.Get(InstanceId, 30, 1);
        Assert.AreEqual(StepLog.Status::Cancelled, StepLog.Status, 'A item 2 is not shown as succeeded');
        Assert.IsTrue(StepLog."Error Text".Contains('40'), 'A item 2 names the failed step: ' + StepLog."Error Text");
        AssertInstanceStatus(InstanceId, "Playbook Inst. Status ori"::Failed);
        Cleanup();
    end;

    /// <summary>AC4: A fails for item 2: B is not called for item 2, items 1 and 3 complete.</summary>
    [Test]
    procedure FirstMemberFails_NextMemberNotCalled()
    var
        StepLog: Record "Playbook Step Log ori";
        InstanceId: Guid;
    begin
        BuildIterating('2', '');
        SetFlag(30);

        Lib.RunPlaybook(CommitGroupCodeTok, InstanceId);

        AssertMarkers('CGA1|CGB1|CGA3|CGB3');
        StepLog.Get(InstanceId, 30, 1);
        Assert.AreEqual(StepLog.Status::Failed, StepLog.Status, 'A item 2 failed');
        StepLog.Get(InstanceId, 40, 1);
        Assert.AreEqual(StepLog.Status::Cancelled, StepLog.Status, 'B item 2 not run');
        StepLog.CalcFields("Request Sent");
        Assert.IsFalse(StepLog."Request Sent".HasValue(), 'B was not called for item 2');
        Cleanup();
    end;

    /// <summary>AC5: Stop On Item Error on the failing member stops after the rollback; item 1 stays committed.</summary>
    [Test]
    procedure StopOnItemError_StopsAfterRollback()
    var
        Step: Record "Playbook Step ori";
        StepLog: Record "Playbook Step Log ori";
        InstanceId: Guid;
    begin
        BuildIterating('', '2');
        SetFlag(30);
        Step.Get(CommitGroupCodeTok, 40);
        Step."Stop On Item Error" := true;
        Step.Modify();

        Lib.RunPlaybook(CommitGroupCodeTok, InstanceId);

        AssertMarkers('CGA1|CGB1');
        Assert.IsFalse(StepLog.Get(InstanceId, 30, 2), 'Item 3 is not run');
        AssertInstanceStatus(InstanceId, "Playbook Inst. Status ori"::Failed);
        Cleanup();
    end;

    /// <summary>AC6: a non-iterating group runs A then B and commits once; B failing rolls A back.</summary>
    [Test]
    procedure NonIterating_CommitsOnceOrRollsBack()
    var
        InstanceId: Guid;
    begin
        BuildSingle('');
        SetFlag(30);
        Lib.RunPlaybook(CommitGroupCodeTok, InstanceId);
        AssertMarkers('CGA0|CGB0');
        AssertInstanceStatus(InstanceId, "Playbook Inst. Status ori"::Completed);
        Cleanup();

        BuildSingle('0');
        SetFlag(30);
        Lib.RunPlaybook(CommitGroupCodeTok, InstanceId);
        AssertMarkers('');
        AssertInstanceStatus(InstanceId, "Playbook Inst. Status ori"::Failed);
        Cleanup();
    end;

    /// <summary>AC7: mismatched iteration is a Verify finding and a run-time refusal.</summary>
    [Test]
    procedure IterationMismatch_FindingAndRefusal()
    var
        Step: Record "Playbook Step ori";
    begin
        BuildIterating('', '');
        SetFlag(30);
        Step.Get(CommitGroupCodeTok, 40);
        Step."Iterate Array Path" := 'other';
        Step.Modify();
        AssertFindingAndRefusal('CommitGroupIterationMismatch', 40);
    end;

    /// <summary>AC7: the flag on the last enabled step.</summary>
    [Test]
    procedure FlagOnLastStep_FindingAndRefusal()
    begin
        BuildIterating('', '');
        SetFlag(40);
        // Step 30 runs and commits on its own before the run reaches the refused flag on step 40.
        AssertFindingAndRefusal('CommitGroupLastStep', 40, 'CGA1|CGA2|CGA3');
    end;

    /// <summary>AC7: an explicit next step on a flagged step.</summary>
    [Test]
    procedure ExplicitNextStep_FindingAndRefusal()
    var
        Step: Record "Playbook Step ori";
    begin
        BuildIterating('', '');
        SetFlag(30);
        Step.Get(CommitGroupCodeTok, 30);
        Step."Next Step No. (Success)" := 40;
        Step.Modify();
        AssertFindingAndRefusal('CommitGroupExplicitNextStep', 30);
    end;

    /// <summary>AC7: a self-committing member.</summary>
    [Test]
    procedure SelfCommittingMember_FindingAndRefusal()
    var
        Step: Record "Playbook Step ori";
    begin
        BuildSingle('');
        SetFlag(30);
        Step.Get(CommitGroupCodeTok, 40);
        Step."Message Type" := "Message Type ori"::"Orchestrator.Email.Send";
        Step.Modify();
        AssertFindingAndRefusal('CommitGroupSelfCommitting', 40);
    end;

    /// <summary>AC7: an irreversible (posting) member.</summary>
    [Test]
    procedure IrreversibleMember_FindingAndRefusal()
    var
        Step: Record "Playbook Step ori";
        Fixture: Codeunit "Effect Contract Fixture ori";
    begin
        // Step 30 is a read member, so it may start the group; step 40 is the fixture declaring irreversible.
        BuildSingle('');
        SetFlag(30);
        Step.Get(CommitGroupCodeTok, 30);
        Step."Message Type" := "Message Type ori"::"Test.Orchestrator.ConditionResponse";
        Step.Modify();
        Fixture.SetCommitGroupWrite(true);
        AssertFindingAndRefusal('CommitGroupIrreversible', 40);
    end;

    /// <summary>AC7: a non-message member, and the flag refused on a non-message step when it is set.</summary>
    [Test]
    procedure NonMessageMember_FindingAndRefusal()
    var
        Step: Record "Playbook Step ori";
    begin
        BuildSingle('');
        SetFlag(30);
        Step.Get(CommitGroupCodeTok, 40);
        Step."Step Kind" := Step."Step Kind"::Transform;
        Step.Modify();
        AssertFindingAndRefusal('CommitGroupNotMessage', 40);

        BuildSingle('');
        Step.Get(CommitGroupCodeTok, 30);
        Step."Step Kind" := Step."Step Kind"::Transform;
        asserterror Step.Validate("Commit After Step", false);
        if GlobalLanguage() = 1039 then
            Assert.ExpectedError('er ekki skilaboðaskref')
        else
            Assert.ExpectedError('is not a Message step');
        Cleanup();
    end;

    /// <summary>AC7: the flag inside a paged block.</summary>
    [Test]
    procedure FlagInPagedBlock_FindingAndRefusal()
    var
        Step: Record "Playbook Step ori";
    begin
        BuildIterating('', '');
        SetFlag(30);
        Step.Get(CommitGroupCodeTok, 10);
        Step.Paged := true;
        Step."Page Through Step No." := 40;
        Step.Modify();
        AssertFindingAndRefusal('CommitGroupPaged', 30);
    end;

    /// <summary>AC13: every finding code of the feature is in the help table, and the help names the field and the known limit.</summary>
    [Test]
    procedure HelpListsEveryFindingCode()
    var
        Help: Codeunit "Help ori";
        OverviewText: Text;
        FindingCode: Text;
        Expected: List of [Text];
    begin
        OverviewText := Help.GetOverview();
        Expected.AddRange('CommitGroupNotMessage', 'CommitGroupLastStep', 'CommitGroupExplicitNextStep', 'CommitGroupIterationMismatch',
            'CommitGroupIrreversible', 'CommitGroupSelfCommitting', 'CommitGroupNoEffectContract', 'CommitGroupPaged',
            'CommitGroupExternalNotLast', 'CommitGroupExternalTwice', 'CommitGroupProcessTrue', 'CommitGroupCopyNotAtomic', 'CommitGroupModeUnresolved');
        foreach FindingCode in Expected do
            Assert.IsTrue(OverviewText.Contains('| `' + FindingCode + '` |'), 'Help lists ' + FindingCode);
        Assert.IsTrue(OverviewText.Contains('| Commit After Step | CommitAfterStep | Boolean |'), 'Field table row');
        Assert.IsTrue(OverviewText.Contains('### Known limit'), 'Known limit section');
        Assert.IsFalse(OverviewText.Contains('**No rollback** of previous steps on failure'), 'Old sentence replaced');
    end;

    /// <summary>AC-R1: steps that read false before the upgrade (a new field on existing rows) read true after it and run as before.</summary>
    [Test]
    procedure Upgrade_SetsCommitAfterStepOnExistingSteps()
    var
        Step: Record "Playbook Step ori";
        CommitGroup: Codeunit "Playbook Effect Guard ori";
        InstanceId: Guid;
    begin
        BuildIterating('', '');
        Step.SetRange("Playbook Code", CommitGroupCodeTok);
        Step.ModifyAll("Commit After Step", false);

        CommitGroup.SetCommitAfterStepOnExistingSteps();

        Step.SetRange("Commit After Step", false);
        Assert.RecordIsEmpty(Step);
        Lib.RunPlaybook(CommitGroupCodeTok, InstanceId);
        AssertMarkers('CGA1|CGA2|CGA3|CGB1|CGB2|CGB3');
        Cleanup();
    end;

    /// <summary>AC-R2: false is refused on a step whose message type is irreversible; the error names the type and the effect.</summary>
    [Test]
    procedure IrreversibleStep_FalseRefusedOnValidate()
    var
        Step: Record "Playbook Step ori";
        GroupFixture: Codeunit "Effect Contract Fixture ori";
    begin
        BuildSingle('');
        GroupFixture.SetCommitGroupWrite(true);
        Step.Get(CommitGroupCodeTok, 30);
        asserterror Step.Validate("Commit After Step", false);
        if GlobalLanguage() = 1039 then
            Assert.ExpectedError('ekki er hægt að afturkalla')
        else
            Assert.ExpectedError('irreversible');
        Assert.IsTrue(GetLastErrorText().Contains('Test.Orchestrator.CommitGroupWrite'), 'The error names the message type: ' + GetLastErrorText());
        Step.Validate("Commit After Step", true);
        Cleanup();
    end;

    /// <summary>AC-R3: a stored false on an irreversible step is a Verify error, and the runner commits after that step anyway.</summary>
    [Test]
    procedure IrreversibleStoredFalse_VerifyErrorAndCommitsAfterStep()
    var
        Step: Record "Playbook Step ori";
        CommitGroup: Codeunit "Playbook Effect Guard ori";
        GroupFixture: Codeunit "Effect Contract Fixture ori";
        Verify: Codeunit "Playbook Verify ori";
        Findings: JsonArray;
        Finding: JsonToken;
        Token: JsonToken;
        Found: Boolean;
        InstanceId: Guid;
    begin
        BuildSingle('0');
        SetFlag(30);
        GroupFixture.SetCommitGroupWrite(true);

        Verify.GetFindings(CommitGroupCodeTok, Findings);
        foreach Finding in Findings do
            if Finding.AsObject().Get('code', Token) then
                if Token.AsValue().AsText() = 'CommitGroupIrreversible' then begin
                    Finding.AsObject().Get('stepNo', Token);
                    Found := Found or (Token.AsValue().AsInteger() = 30);
                end;
        Assert.IsTrue(Found, 'Verify reports the stored false on irreversible step 30');
        Step.Get(CommitGroupCodeTok, 30);
        Assert.IsFalse(CommitGroup.CommitsWithNext(Step), 'An irreversible step never starts a commit group');

        Lib.RunPlaybook(CommitGroupCodeTok, InstanceId);
        // Step 40 fails, but step 30 committed after itself, so its write stays.
        AssertMarkers('CGA0');
        Cleanup();
    end;

    // ---- Issue #358: single-file import template. Stand-ins: DataExchange.Import.Test (writes one Data Exch. entry, returns entryNo),
    // DataExchange.Entry.Delete.Test and DataExchange.Entry.Get.Test; the Copy Run is the real atomic run on a Data Exchange mapping. ----

    /// <summary>AC1/AC6: the template shape (import, atomic copy, entry delete) passes Verify without errors, runs in one group and commits once.</summary>
    [Test]
    procedure Import358_TemplateShape_PassesVerifyAndCompletes()
    var
        Target: Record "Copy Exch Target ori";
        InstanceId: Guid;
    begin
        BuildImportTemplate358('"@30.entryNo"', true, true);
        AssertNoImportFindings358();
        Lib.RunPlaybook(CommitGroupCodeTok, InstanceId);
        AssertImportStatus358(InstanceId, "Playbook Inst. Status ori"::Completed);
        Assert.AreEqual(3, Target.Count(), 'Target rows written');
        AssertMarkers('CGI0|CGD0');
        ImportCleanup358();
    end;

    /// <summary>The entry delete is not required to be last: a later commit-free member is accepted.</summary>
    [Test]
    procedure Import358_MemberAfterDelete_IsAccepted()
    var
        InstanceId: Guid;
    begin
        BuildImportTemplate358('"@30.entryNo"', true, true);
        Lib.AddStep(CommitGroupCodeTok, 60, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.CommitGroupWrite", StrSubstNo(SingleTemplateTok, 'CGE', ''), 0, '', 0);
        SetFlag(40);
        SetFlag(50);
        AssertNoImportFindings358();
        Lib.RunPlaybook(CommitGroupCodeTok, InstanceId);
        AssertImportStatus358(InstanceId, "Playbook Inst. Status ori"::Completed);
        AssertMarkers('CGI0|CGD0|CGE0');
        ImportCleanup358();
    end;

    /// <summary>AC4: a failure in the delete member rolls the entry and the target rows back; the run ends Failed.</summary>
    [Test]
    procedure Import358_AC4_DeleteFailureRollsBack()
    var
        Target: Record "Copy Exch Target ori";
        DataExch: Record "Data Exch.";
        InstanceId: Guid;
        EntriesBefore: Integer;
    begin
        EntriesBefore := DataExch.Count();
        BuildImportTemplate358('"@30.entryNo"', true, false);
        Lib.AddStep(CommitGroupCodeTok, 50, "Playbook Step Type ori"::Action, "Message Type ori"::"DataExchange.Entry.Delete.Test", StrSubstNo(DeleteTemplate358Tok, '0'), 0, '', 0);
        SetFlag(40);
        Lib.RunPlaybook(CommitGroupCodeTok, InstanceId);
        AssertImportStatus358(InstanceId, "Playbook Inst. Status ori"::Failed);
        Assert.AreEqual(0, Target.Count(), 'No target rows after the rollback');
        Assert.AreEqual(EntriesBefore, DataExch.Count(), 'No entry of this test is left after the rollback; other entries are untouched');
        AssertMarkers('');
        ImportCleanup358();
    end;

    /// <summary>(b) A literal entry number is an error and refuses the run before anything runs.</summary>
    [Test]
    procedure Import358_LiteralEntryNo_Refused()
    begin
        BuildImportTemplate358('12345', true, true);
        AssertFindingAndRefusal('CommitGroupEntryNotBound', 40);
        ImportCleanup358();
    end;

    /// <summary>AC2: the atomic group trial failure names the line number of the failing source row (line 2 of the entry), never a value.</summary>
    [Test]
    procedure Import358_AC2_TrialFailureNamesLine()
    var
        Mapping: Record "Copy Table Mapping ori";
        Existing: Record "Copy Exch Target ori";
        StepLog: Record "Playbook Step Log ori";
        Target: Record "Copy Exch Target ori";
        InstanceId: Guid;
    begin
        BuildImportTemplate358('"@30.entryNo"', true, true);
        Mapping.SetRange(Code, 'T358M');
        Mapping.FindFirst();
        Mapping."Conflict Mode" := Mapping."Conflict Mode"::InsertOnly;
        Mapping.Modify(true);
        Existing.Init();
        Existing.Code := 'X361-2';
        Existing.Insert();
        Commit();
        Lib.RunPlaybook(CommitGroupCodeTok, InstanceId);
        StepLog.SetRange("Instance ID", InstanceId);
        StepLog.SetRange("Step No.", 40);
        StepLog.FindFirst();
        if GlobalLanguage() = 1039 then begin
            Assert.IsTrue(StepLog."Error Text".Contains('Tvítekinn lykill'), 'Duplicate-key failure in the log: ' + StepLog."Error Text");
            Assert.IsTrue(StepLog."Error Text".Contains(', línur 2'), 'Line number in the log: ' + StepLog."Error Text");
        end else begin
            Assert.IsTrue(StepLog."Error Text".Contains('DuplicateKey'), 'Code in the log: ' + StepLog."Error Text");
            Assert.IsTrue(StepLog."Error Text".Contains(', lines 2'), 'Line number in the log: ' + StepLog."Error Text");
        end;
        Assert.IsFalse(StepLog."Error Text".Contains('X361'), 'No source value in the log: ' + StepLog."Error Text");
        Assert.AreEqual(1, Target.Count(), 'Only the pre-existing row remains');
        Existing.Delete();
        Commit();
        ImportCleanup358();
    end;

    /// <summary>(b) A Copy Run on a Data Exchange mapping without sourceFilter, with a non-object sourceFilter or without dataExchEntryNo is not bound: error, not an approval.</summary>
    [Test]
    procedure Import358_MissingBinding_Refused()
    var
        Variant: Integer;
    begin
        for Variant := 1 to 3 do begin
            BuildImportTemplate358('"@30.entryNo"', true, true);
            ReplaceCopyRequest358(Variant);
            AssertFindingAndRefusal('CommitGroupEntryNotBound', 40);
            ImportCleanup358();
        end;
    end;

    /// <summary>(c) A missing delete is an error.</summary>
    [Test]
    procedure Import358_MissingDelete_Refused()
    begin
        BuildImportTemplate358('"@30.entryNo"', true, false);
        AssertFindingAndRefusal('CommitGroupEntryNotDeleted', 40);
        ImportCleanup358();
    end;

    /// <summary>(c) A delete of a different entry (bound to another step) is an error.</summary>
    [Test]
    procedure Import358_DeleteOfOtherEntry_Refused()
    begin
        BuildImportTemplate358('"@30.entryNo"', true, false);
        Lib.AddStep(CommitGroupCodeTok, 50, "Playbook Step Type ori"::Action, "Message Type ori"::"DataExchange.Entry.Delete.Test", '{"mode":"write","source":"CGD","item":"0","entryNo":"@40.entryNo"}', 0, '', 0);
        SetFlag(40);
        AssertFindingAndRefusal('CommitGroupEntryNotDeleted', 40);
        ImportCleanup358();
    end;

    /// <summary>(c) A delete that comes before the Copy Run is an error.</summary>
    [Test]
    procedure Import358_DeleteBeforeCopy_Refused()
    begin
        BuildImportTemplate358('"@30.entryNo"', true, false);
        Lib.AddStep(CommitGroupCodeTok, 35, "Playbook Step Type ori"::Action, "Message Type ori"::"DataExchange.Entry.Delete.Test", StrSubstNo(DeleteTemplate358Tok, ''), 0, '', 0);
        SetFlag(30);
        SetFlag(35);
        AssertFindingAndRefusal('CommitGroupEntryNotDeleted', 40);
        ImportCleanup358();
    end;

    /// <summary>(a)/(d) The import commits on its own (Commit After Step on), so the Copy Run is in another group: error.</summary>
    [Test]
    procedure Import358_ImportInOtherGroup_Refused()
    var
        Step: Record "Playbook Step ori";
    begin
        BuildImportTemplate358('"@30.entryNo"', true, true);
        Step.Get(CommitGroupCodeTok, 30);
        Step."Commit After Step" := true;
        Step."Next Step No. (Success)" := 40;
        Step.Modify();
        AssertFindingAndRefusal('CommitGroupImportNotInGroup', 40, 'CGI0', 40);
        ImportCleanup358();
    end;

    /// <summary>(e) Preview in the group is an error.</summary>
    [Test]
    procedure Import358_PreviewInGroup_Refused()
    begin
        BuildImportTemplate358('"@30.entryNo"', true, true);
        Lib.AddStep(CommitGroupCodeTok, 35, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.CopyMapping.Preview", '{"code":"T358M"}', 0, '', 0);
        SetFlag(30);
        SetFlag(35);
        AssertFindingAndRefusal('CommitGroupPreviewEnqueue', 35);
        ImportCleanup358();
    end;

    /// <summary>(f) DataExchange.Entry.Get anywhere in the playbook is an error.</summary>
    [Test]
    procedure Import358_EntryGet_Refused()
    begin
        BuildImportTemplate358('"@30.entryNo"', true, true);
        Lib.AddStep(CommitGroupCodeTok, 60, "Playbook Step Type ori"::Action, "Message Type ori"::"DataExchange.Entry.Get.Test", '{"mode":"write","source":"CGG","item":"0","entryNo":"@30.entryNo"}', 0, '', 0);
        AssertFindingAndRefusal('CommitGroupRowValueRead', 60);
        ImportCleanup358();
    end;

    /// <summary>(f) Data.Records.Get of Data Exch. Field is an error; a run-time table is only informational and does not refuse.</summary>
    [Test]
    procedure Import358_RecordsGetOfDataExchField_Refused_Unresolved_Info()
    var
        Step: Record "Playbook Step ori";
        CommitGroup: Codeunit "Playbook Effect Guard ori";
    begin
        BuildImportTemplate358('"@30.entryNo"', true, true);
        Lib.AddStep(CommitGroupCodeTok, 60, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Records.Get", '{"tableName":"Data Exch. Field"}', 0, '', 0);
        AssertFindingAndRefusal('CommitGroupRowValueRead', 60);
        ImportCleanup358();

        BuildImportTemplate358('"@30.entryNo"', true, true);
        Lib.AddStep(CommitGroupCodeTok, 60, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Records.Get", '{"tableName":"@_initial.table"}', 0, '', 0);
        Step.Get(CommitGroupCodeTok, 60);
        AssertInfoFinding358('CommitGroupModeUnresolved', 60);
        Step.Get(CommitGroupCodeTok, 30);
        Assert.AreEqual('', CommitGroup.GetRunRefusal(Step), 'An unresolved table never refuses the run');
        ImportCleanup358();
    end;

    /// <summary>(b) A step reference that names another property than entryNo is not a binding to the entry.</summary>
    [Test]
    procedure Import358_LineCountBinding_Refused()
    begin
        BuildImportTemplate358('"@30.lineCount"', true, true);
        AssertFindingAndRefusal('CommitGroupEntryNotBound', 40);
        ImportCleanup358();
    end;

    /// <summary>(f) The table-number form of the Data Exch. Field read is refused like the name form.</summary>
    [Test]
    procedure Import358_RecordsGetByTableNumber_Refused()
    begin
        BuildImportTemplate358('"@30.entryNo"', true, true);
        Lib.AddStep(CommitGroupCodeTok, 60, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Records.Get", '{"tableNumber":1221}', 0, '', 0);
        AssertFindingAndRefusal('CommitGroupRowValueRead', 60);
        ImportCleanup358();
    end;

    /// <summary>(f) The tableNo alias of the Data Exch. Field read is refused like the name form.</summary>
    [Test]
    procedure Import358_RecordsGetByTableNo_Refused()
    begin
        BuildImportTemplate358('"@30.entryNo"', true, true);
        Lib.AddStep(CommitGroupCodeTok, 60, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Records.Get", '{"tableNo":1221}', 0, '', 0);
        AssertFindingAndRefusal('CommitGroupRowValueRead', 60);
        ImportCleanup358();
    end;

    /// <summary>(b) A Copy Run bound to the entryNo of a member that is not a Data Exchange import is not a valid binding.</summary>
    [Test]
    procedure Import358_BindingToNonImportMember_Refused()
    var
        Step: Record "Playbook Step ori";
    begin
        BuildImportTemplate358('"@30.entryNo"', true, false);
        Step.Get(CommitGroupCodeTok, 30);
        Step."Message Type" := "Message Type ori"::"Test.Orchestrator.CommitGroupWrite";
        Step.Modify();
        Commit();
        AssertFindingAndRefusal('CommitGroupEntryNotBound', 40);
        ImportCleanup358();
    end;

    /// <summary>(a) Commit After Step on every member forms no group: the Copy Run is reported as not in one group with the import.</summary>
    [Test]
    procedure Import358_CommitOnEveryMember_Refused()
    var
        Verify: Codeunit "Playbook Verify ori";
        Findings: JsonArray;
        Finding: JsonToken;
        Token: JsonToken;
        Found: Boolean;
    begin
        BuildImportTemplate358('"@30.entryNo"', false, true);
        Verify.GetFindings(CommitGroupCodeTok, Findings);
        foreach Finding in Findings do
            if Finding.AsObject().Get('code', Token) then
                if Token.AsValue().AsText() = 'CommitGroupImportNotInGroup' then
                    Found := true;
        Assert.IsTrue(Found, 'Verify reports a Copy Run that commits on its own');
        ImportCleanup358();
        Cleanup();
    end;

    /// <summary>(b) A mapping code built at run time is still checked: a literal entry number is refused.</summary>
    [Test]
    procedure Import358_ParameterizedMapping_LiteralEntryNo_Refused()
    var
        Step: Record "Playbook Step ori";
    begin
        BuildImportTemplate358('12345', true, true);
        Step.Get(CommitGroupCodeTok, 40);
        Step.Delete();
        Lib.AddStep(CommitGroupCodeTok, 40, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.CopyMapping.Run", '{"code":"@_initial.copyMappingCode","sourceFilter":{"dataExchEntryNo":12345}}', 0, '', 0);
        SetFlag(30);
        SetFlag(40);
        Commit();
        AssertFindingAndRefusal('CommitGroupEntryNotBound', 40);
        ImportCleanup358();
    end;

    /// <summary>AC6: the refusal text is Icelandic under 1039 and English under 1033.</summary>
    [Test]
    procedure Import358_RefusalText_1033_1039()
    var
        Step: Record "Playbook Step ori";
        Guard: Codeunit "Playbook Effect Guard ori";
        Saved: Integer;
        English: Text;
        Icelandic: Text;
    begin
        BuildImportTemplate358('12345', true, true);
        Step.Get(CommitGroupCodeTok, 30);
        Saved := GlobalLanguage();
        GlobalLanguage(1033);
        English := Guard.GetRunRefusal(Step);
        GlobalLanguage(1039);
        Icelandic := Guard.GetRunRefusal(Step);
        GlobalLanguage(Saved);
        Assert.IsTrue(English.StartsWith('Step 40'), 'en-US: ' + English);
        Assert.IsTrue(Icelandic.StartsWith('Skref 40'), 'is-IS: ' + Icelandic);
        ImportCleanup358();
    end;

    /// <summary>The five new finding codes are in the help table.</summary>
    [Test]
    procedure Import358_HelpListsNewCodes()
    var
        Help: Codeunit "Help ori";
        OverviewText: Text;
        FindingCode: Text;
        Expected: List of [Text];
    begin
        OverviewText := Help.GetOverview();
        Expected.AddRange('CommitGroupEntryNotBound', 'CommitGroupImportNotInGroup', 'CommitGroupEntryNotDeleted', 'CommitGroupPreviewEnqueue', 'CommitGroupRowValueRead');
        foreach FindingCode in Expected do
            Assert.IsTrue(OverviewText.Contains('| `' + FindingCode + '` |'), 'Help lists ' + FindingCode);
    end;

    local procedure BuildImportTemplate358(EntryNoJson: Text; Flags: Boolean; WithDelete: Boolean)
    var
        Mapping: Record "Copy Table Mapping ori";
        Step: Record "Playbook Step ori";
        DataCopy: Codeunit "Data Copy Tests ori";
        GroupFixture: Codeunit "Effect Contract Fixture ori";
    begin
        ImportCleanup358();
        DataCopy.ExchCreateDef('T353X361', false, 'LINE', 2);
        DataCopy.ExchMapping(Mapping, 'T358M', 'T353X361', 'LINE');
        DataCopy.ExchRule(Mapping, 1, 1, 0, '', '');
        GroupFixture.SetCommitGroupWrite(false);
        Lib.CreatePlaybook(CommitGroupCodeTok);
        Lib.AddStep(CommitGroupCodeTok, 30, "Playbook Step Type ori"::Action, "Message Type ori"::"DataExchange.Import.Test", '{"mode":"write","source":"CGI","item":"0","exchDef":"T353X361"}', 0, '', 0);
        Lib.AddStep(CommitGroupCodeTok, 40, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.CopyMapping.Run", '{"code":"T358M","sourceFilter":{"dataExchEntryNo":' + EntryNoJson + '}}', 0, '', 0);
        if WithDelete then
            Lib.AddStep(CommitGroupCodeTok, 50, "Playbook Step Type ori"::Action, "Message Type ori"::"DataExchange.Entry.Delete.Test", StrSubstNo(DeleteTemplate358Tok, ''), 0, '', 0);
        if Flags then begin
            SetFlag(30);
            SetFlag(40);
        end;
        Step.Get(CommitGroupCodeTok, 30);
        Step."Result Log Paths" := 'entryNo';
        Step.Modify();
        Commit();
    end;

    local procedure ReplaceCopyRequest358(Variant: Integer)
    var
        Step: Record "Playbook Step ori";
        Request: Text;
    begin
        case Variant of
            1:
                Request := '{"code":"T358M"}';
            2:
                Request := '{"code":"T358M","sourceFilter":"x"}';
            else
                Request := '{"code":"T358M","sourceFilter":{"other":1}}';
        end;
        Step.Get(CommitGroupCodeTok, 40);
        Step.SetRequestTemplate(Request);
        Step.Description := Step.Description;
        Step.Modify(true);
        Commit();
    end;

    local procedure AssertImportStatus358(InstanceId: Guid; Expected: Enum "Playbook Inst. Status ori")
    var
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        Errors: Text;
    begin
        Instance.Get(InstanceId);
        if Instance.Status <> Expected then begin
            StepLog.SetRange("Instance ID", InstanceId);
            if StepLog.FindSet() then
                repeat
                    Errors += ' [' + Format(StepLog."Step No.") + ' ' + Format(StepLog.Status) + ': ' + StepLog."Error Text" + ']';
                until StepLog.Next() = 0;
        end;
        Assert.AreEqual(Expected, Instance.Status, 'Run status' + Errors);
    end;

    local procedure ImportCleanup358()
    var
        DataCopy: Codeunit "Data Copy Tests ori";
    begin
        DataCopy.ExchCleanup();
        Cleanup();
    end;

    local procedure AssertNoImportFindings358()
    var
        Verify: Codeunit "Playbook Verify ori";
        Findings: JsonArray;
        Finding: JsonToken;
        Token: JsonToken;
        Severity: Text;
    begin
        Verify.GetFindings(CommitGroupCodeTok, Findings);
        foreach Finding in Findings do
            if Finding.AsObject().Get('code', Token) then
                if Token.AsValue().AsText().StartsWith('CommitGroup') then begin
                    Finding.AsObject().Get('severity', Token);
                    Severity := Token.AsValue().AsText();
                    Assert.AreNotEqual('error', Severity, 'No commit group error on the template shape');
                end;
    end;

    local procedure AssertInfoFinding358(FindingCode: Text; StepNo: Integer)
    var
        Verify: Codeunit "Playbook Verify ori";
        Findings: JsonArray;
        Finding: JsonToken;
        Token: JsonToken;
        Found: Boolean;
    begin
        Verify.GetFindings(CommitGroupCodeTok, Findings);
        foreach Finding in Findings do
            if Finding.AsObject().Get('code', Token) then
                if Token.AsValue().AsText() = FindingCode then begin
                    Finding.AsObject().Get('stepNo', Token);
                    if Token.AsValue().AsInteger() = StepNo then begin
                        Finding.AsObject().Get('severity', Token);
                        Found := Token.AsValue().AsText() = 'info';
                    end;
                end;
        Assert.IsTrue(Found, 'Info finding ' + FindingCode + ' on step ' + Format(StepNo));
    end;

    local procedure AssertFindingAndRefusal(FindingCode: Text; StepNo: Integer)
    begin
        AssertFindingAndRefusal(FindingCode, StepNo, '');
    end;

    local procedure AssertFindingAndRefusal(FindingCode: Text; StepNo: Integer; ExpectedMarkers: Text)
    begin
        AssertFindingAndRefusal(FindingCode, StepNo, ExpectedMarkers, StepNo);
    end;

    local procedure AssertFindingAndRefusal(FindingCode: Text; StepNo: Integer; ExpectedMarkers: Text; RefusalStepNo: Integer)
    var
        Verify: Codeunit "Playbook Verify ori";
        Findings: JsonArray;
        Finding: JsonToken;
        Token: JsonToken;
        Found: Boolean;
        InstanceId: Guid;
    begin
        Verify.GetFindings(CommitGroupCodeTok, Findings);
        foreach Finding in Findings do
            if Finding.AsObject().Get('code', Token) then
                if Token.AsValue().AsText() = FindingCode then begin
                    Finding.AsObject().Get('stepNo', Token);
                    if Token.AsValue().AsInteger() = StepNo then
                        Found := true;
                end;
        Assert.IsTrue(Found, 'Verify finding ' + FindingCode + ' on step ' + Format(StepNo));

        asserterror Lib.RunPlaybook(CommitGroupCodeTok, InstanceId);
        Assert.IsTrue(GetLastErrorText().Contains(Format(RefusalStepNo)), 'Run-time refusal names the step: ' + GetLastErrorText());
        AssertMarkers(ExpectedMarkers);
        Cleanup();
    end;

    local procedure BuildIterating(FailA: Text; FailB: Text)
    var
        GroupFixture: Codeunit "Effect Contract Fixture ori";
    begin
        Cleanup();
        GroupFixture.SetCommitGroupWrite(false);
        Lib.CreatePlaybook(CommitGroupCodeTok);
        Lib.AddStep(CommitGroupCodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.CommitGroupWrite", ListTemplateTok, 0, '', 0);
        Lib.AddStep(CommitGroupCodeTok, 30, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.CommitGroupWrite",
            StrSubstNo(WriteTemplateTok, 'CGA', FailA), 10, 'items', 0);
        Lib.AddStep(CommitGroupCodeTok, 40, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.CommitGroupWrite",
            StrSubstNo(WriteTemplateTok, 'CGB', FailB), 10, 'items', 0);
    end;

    local procedure BuildSingle(FailB: Text)
    var
        GroupFixture: Codeunit "Effect Contract Fixture ori";
    begin
        Cleanup();
        GroupFixture.SetCommitGroupWrite(false);
        Lib.CreatePlaybook(CommitGroupCodeTok);
        Lib.AddStep(CommitGroupCodeTok, 30, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.CommitGroupWrite",
            StrSubstNo(SingleTemplateTok, 'CGA', ''), 0, '', 0);
        Lib.AddStep(CommitGroupCodeTok, 40, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.CommitGroupWrite",
            StrSubstNo(SingleTemplateTok, 'CGB', FailB), 0, '', 0);
    end;

    local procedure SetFlag(StepNo: Integer)
    var
        Step: Record "Playbook Step ori";
    begin
        Step.Get(CommitGroupCodeTok, StepNo);
        Step."Commit After Step" := false;
        Step."Next Step No. (Success)" := 0;
        Step."Next Step No. (Failure)" := 0;
        Step.Modify();
    end;

    local procedure AssertMarkers(Expected: Text)
    var
        Marker: Record "Test Run Marker";
        Actual: Text;
    begin
        Marker.SetFilter(Source, 'CG*');
        if Marker.FindSet() then
            repeat
                if Actual <> '' then
                    Actual += '|';
                Actual += Marker.Source;
            until Marker.Next() = 0;
        Assert.AreEqual(Expected, Actual, 'Committed markers in execution order');
    end;

    local procedure AssertInstanceStatus(InstanceId: Guid; Expected: Enum "Playbook Inst. Status ori")
    var
        Instance: Record "Playbook Instance ori";
    begin
        Instance.Get(InstanceId);
        Assert.AreEqual(Expected, Instance.Status, 'Run status');
    end;

    local procedure Cleanup()
    var
        Marker: Record "Test Run Marker";
        GroupFixture: Codeunit "Effect Contract Fixture ori";
    begin
        GroupFixture.Configure('', false);
        Marker.SetFilter(Source, 'CG*');
        Marker.DeleteAll();
        Lib.Cleanup(CommitGroupCodeTok);
        Commit();
    end;
}
