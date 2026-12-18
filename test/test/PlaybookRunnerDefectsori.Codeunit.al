namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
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
        MappingId361: Guid;
        CommitGroupCodeTok: Label 'CG-288', Locked = true;
        ListTemplateTok: Label '{"mode":"list"}', Locked = true;
        WriteTemplateTok: Label '{"mode":"write","source":"%1","item":"@_current.n","failOn":"%2"}', Locked = true;
        SingleTemplateTok: Label '{"mode":"write","source":"%1","item":"0","failOn":"%2"}', Locked = true;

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

    // ---- Issue #361: import chains in one rollback scope. Stand-in types: Storage.Test.External (unknown Storage.* name,
    // external by the fail-closed rule) and DataExchange.Import.Test; the real Copy Run runs atomic on the Copy Marker tables. ----

    /// <summary>AC4: an external-effect step that is not last is a Verify finding and a run-time refusal; nothing runs.</summary>
    [Test]
    procedure Import361_AC4_ExternalNotLast()
    begin
        BuildChain361("Message Type ori"::"Test.Orchestrator.CommitGroupWrite", "Message Type ori"::"Storage.Test.External", "Message Type ori"::"Test.Orchestrator.CommitGroupWrite", '{"mode":"write","source":"CGX","item":"0"}');
        SetFlag(30);
        SetFlag(40);
        AssertFindingAndRefusal('CommitGroupExternalNotLast', 40);
    end;

    /// <summary>AC4: two external-effect steps in one group are refused.</summary>
    [Test]
    procedure Import361_AC4_TwoExternals()
    begin
        BuildChain361("Message Type ori"::"Test.Orchestrator.CommitGroupWrite", "Message Type ori"::"Storage.Test.External", "Message Type ori"::"Storage.Test.External", '{"mode":"write","source":"CGX","item":"0"}');
        SetFlag(30);
        SetFlag(40);
        AssertFindingAndRefusal('CommitGroupExternalTwice', 50, '', 40);
    end;

    /// <summary>AC1/AC3: an external-effect step as the last member is allowed; when it fails the earlier write is rolled back.</summary>
    [Test]
    procedure Import361_ExternalLast_RunsAndRollsBack()
    var
        InstanceId: Guid;
    begin
        BuildChain361("Message Type ori"::"Test.Orchestrator.CommitGroupWrite", "Message Type ori"::"Test.Orchestrator.CommitGroupWrite", "Message Type ori"::"Storage.Test.External", '{"mode":"write","source":"CGX","item":"0"}');
        SetFlag(30);
        SetFlag(40);
        Lib.RunPlaybook(CommitGroupCodeTok, InstanceId);
        AssertMarkers('CGA0|CGB0|CGX0');
        Cleanup();

        BuildChain361("Message Type ori"::"Test.Orchestrator.CommitGroupWrite", "Message Type ori"::"Test.Orchestrator.CommitGroupWrite", "Message Type ori"::"Storage.Test.External", '{"mode":"write","source":"CGX","item":"0","failOn":"0"}');
        SetFlag(30);
        SetFlag(40);
        Lib.RunPlaybook(CommitGroupCodeTok, InstanceId);
        AssertMarkers('');
        AssertInstanceStatus(InstanceId, "Playbook Inst. Status ori"::Failed);
        Cleanup();
    end;

    /// <summary>AC6: process true on a Data Exchange import member is a Verify finding and refused before anything runs.</summary>
    [Test]
    procedure Import361_AC6_ProcessTrueRefused()
    var
        Guard: Codeunit "Playbook Effect Guard ori";
        Request: JsonObject;
    begin
        BuildChain361("Message Type ori"::"DataExchange.Import.Test", "Message Type ori"::"Test.Orchestrator.CommitGroupWrite", "Message Type ori"::"Test.Orchestrator.CommitGroupWrite", '{"mode":"write","source":"CGX","item":"0"}');
        SetImportTemplate361('{"mode":"write","source":"CGI","item":"0","process":true}');
        SetFlag(30);
        SetFlag(40);
        AssertFindingAndRefusal('CommitGroupProcessTrue', 30);

        // The resolved request is checked before the handler runs, also when the value was built at run time.
        Request.ReadFrom('{"process":true}');
        asserterror Guard.CheckResolvedImportRequest(30, "Message Type ori"::"DataExchange.Import.Test", Request);
        Assert.ExpectedError('process true');
        Request.ReadFrom('{"process":false}');
        Guard.CheckResolvedImportRequest(30, "Message Type ori"::"DataExchange.Import.Test", Request);
    end;

    /// <summary>AC6: a process value that cannot be resolved at Verify time is an informational note, never an error.</summary>
    [Test]
    procedure Import361_ProcessUnresolved_IsInformational()
    var
        Verify: Codeunit "Playbook Verify ori";
        Findings: JsonArray;
        Finding: JsonToken;
        Token: JsonToken;
        Found: Boolean;
    begin
        BuildChain361("Message Type ori"::"DataExchange.Import.Test", "Message Type ori"::"Test.Orchestrator.CommitGroupWrite", "Message Type ori"::"Test.Orchestrator.CommitGroupWrite", '{"mode":"write","source":"CGX","item":"0"}');
        SetImportTemplate361('{"mode":"write","source":"CGI","item":"0","process":"@10.flag"}');
        SetFlag(30);
        SetFlag(40);
        Verify.GetFindings(CommitGroupCodeTok, Findings);
        foreach Finding in Findings do
            if Finding.AsObject().Get('code', Token) then
                if Token.AsValue().AsText() = 'CommitGroupModeUnresolved' then begin
                    Found := true;
                    Finding.AsObject().Get('severity', Token);
                    Assert.AreEqual('info', Token.AsValue().AsText(), 'Informational severity');
                end;
        Assert.IsTrue(Found, 'Unresolved process is noted');
        Cleanup();
    end;

    /// <summary>AC1: import stand-in, atomic Copy Run and a last write member in one group: one commit, target rows written, run Completed.</summary>
    [Test]
    procedure Import361_AC1_AtomicCopyRunInGroup()
    var
        Target: Record "Copy Marker Target ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        InstanceId: Guid;
    begin
        BuildCopyChain361(5, '', true);
        Lib.RunPlaybook(CommitGroupCodeTok, InstanceId);
        AssertInstanceStatus(InstanceId, "Playbook Inst. Status ori"::Completed);
        Assert.AreEqual(5, Target.Count(), 'Target rows written');
        CopyRun.SetRange("Mapping ID", MappingId361);
        Assert.AreEqual(1, CopyRun.Count(), 'One run row');
        CopyRun.FindFirst();
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Run Completed');
        Assert.AreEqual(5, CopyRun.Inserted, 'Inserted');
        AssertMarkers('CGI0|CGB0');
        CopyCleanup361();
    end;

    /// <summary>AC2: a failure in the Copy Run write pass (row 3) leaves no target rows, no run row and no import marker; the log carries the first write error.</summary>
    [Test]
    procedure Import361_AC2_WritePassFailureRollsBack()
    var
        Target: Record "Copy Marker Target ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        StepLog: Record "Playbook Step Log ori";
        InstanceId: Guid;
    begin
        BuildCopyChain361(5, 'ZX-LEAK-TRIGGER-800', true);
        Lib.RunPlaybook(CommitGroupCodeTok, InstanceId);
        AssertInstanceStatus(InstanceId, "Playbook Inst. Status ori"::Failed);
        Assert.IsTrue(Target.IsEmpty(), 'No target rows');
        CopyRun.SetRange("Mapping ID", MappingId361);
        Assert.IsTrue(CopyRun.IsEmpty(), 'No run row');
        AssertMarkers('');
        StepLog.SetRange("Instance ID", InstanceId);
        StepLog.SetRange("Step No.", 40);
        StepLog.FindFirst();
        Assert.AreEqual(StepLog.Status::Failed, StepLog.Status, 'Copy Run failed');
        Assert.IsTrue(StepLog."Error Text".Contains('Insert rejected'), 'The first write error propagates: ' + StepLog."Error Text");
        StepLog.SetRange("Step No.", 30);
        StepLog.FindFirst();
        Assert.AreEqual(StepLog.Status::Cancelled, StepLog.Status, 'Import member shown as rolled back');
        CopyCleanup361();
    end;

    /// <summary>AC3: the last member fails after a good Copy Run: target rows, run row and earlier markers are all rolled back.</summary>
    [Test]
    procedure Import361_AC3_LastMemberFailureRollsBack()
    var
        Target: Record "Copy Marker Target ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        InstanceId: Guid;
    begin
        BuildCopyChain361(5, '', false);
        Lib.RunPlaybook(CommitGroupCodeTok, InstanceId);
        AssertInstanceStatus(InstanceId, "Playbook Inst. Status ori"::Failed);
        Assert.IsTrue(Target.IsEmpty(), 'No target rows');
        CopyRun.SetRange("Mapping ID", MappingId361);
        Assert.IsTrue(CopyRun.IsEmpty(), 'No run row');
        AssertMarkers('');
        CopyCleanup361();
    end;

    /// <summary>The trial pass aggregates every issue (code, field, count; no values) into the raised error before any target write.</summary>
    [Test]
    procedure Import361_TrialAggregatesBeforeWrite()
    var
        Target: Record "Copy Marker Target ori";
        Mapping: Record "Copy Table Mapping ori";
        StepLog: Record "Playbook Step Log ori";
        InstanceId: Guid;
    begin
        BuildCopyChain361(5, '', true);
        Mapping.Get(MappingId361);
        Mapping."Conflict Mode" := Mapping."Conflict Mode"::InsertOnly;
        Mapping.Modify(true);
        InsertTarget361(2);
        InsertTarget361(4);
        SyncCopyVersion361();
        Lib.RunPlaybook(CommitGroupCodeTok, InstanceId);
        StepLog.SetRange("Instance ID", InstanceId);
        StepLog.SetRange("Step No.", 40);
        StepLog.FindFirst();
        Assert.IsTrue(StepLog."Error Text".Contains('DuplicateKey'), 'Code in the log: ' + StepLog."Error Text");
        Assert.IsTrue(StepLog."Error Text".Contains('2 row(s)'), 'Count in the log: ' + StepLog."Error Text");
        Assert.AreEqual(2, Target.Count(), 'Only the pre-existing rows remain');
        CopyCleanup361();
    end;

    /// <summary>AC5: a Copy Run that is not atomic in a group is a Verify finding and refused at run time; nothing executed.</summary>
    [Test]
    procedure Import361_AC5_NonAtomicCopyRunRefused()
    var
        Target: Record "Copy Marker Target ori";
    begin
        BuildCopyChain361(3, '', true);
        SetCopyTemplate361(3, false);
        AssertFindingAndRefusal('CommitGroupCopyNotAtomic', 40);
        Assert.IsTrue(Target.IsEmpty(), 'Nothing written');
        CopyCleanup361();
    end;

    local procedure BuildChain361(First: Enum "Message Type ori"; Second: Enum "Message Type ori"; Third: Enum "Message Type ori"; ThirdTemplate: Text)
    var
        GroupFixture: Codeunit "Effect Contract Fixture ori";
    begin
        Cleanup();
        GroupFixture.SetCommitGroupWrite(false);
        Lib.CreatePlaybook(CommitGroupCodeTok);
        Lib.AddStep(CommitGroupCodeTok, 30, "Playbook Step Type ori"::Action, First, StrSubstNo(SingleTemplateTok, 'CGA', ''), 0, '', 0);
        Lib.AddStep(CommitGroupCodeTok, 40, "Playbook Step Type ori"::Action, Second, StrSubstNo(SingleTemplateTok, 'CGB', ''), 0, '', 0);
        Lib.AddStep(CommitGroupCodeTok, 50, "Playbook Step Type ori"::Action, Third, ThirdTemplate, 0, '', 0);
    end;

    local procedure SetImportTemplate361(Template: Text)
    var
        Step: Record "Playbook Step ori";
    begin
        Step.Get(CommitGroupCodeTok, 30);
        Step.SetRequestTemplate(Template);
        Step.Disabled := false;
        Step.Modify(true);
    end;

    /// <summary>Import stand-in (30, writes marker CGI0), atomic Copy Run on the Copy Marker tables (40), last member (50, marker CGB0, fails when asked).</summary>
    local procedure BuildCopyChain361(Rows: Integer; RowThreeValue: Text; CompleteGroup: Boolean)
    var
        Source: Record "Copy Marker Source ori";
        Mapping: Record "Copy Table Mapping ori";
        GroupFixture: Codeunit "Effect Contract Fixture ori";
        Index: Integer;
        FailOn: Text;
    begin
        CopyCleanup361();
        Cleanup();
        for Index := 1 to Rows do begin
            Source.Init();
            Source."No." := Index;
            Source.Value := 'ZX-LEAK-' + Format(Index, 0, 9);
            if (Index = 3) and (RowThreeValue <> '') then
                Source.Value := CopyStr(RowThreeValue, 1, MaxStrLen(Source.Value));
            Source.Amount := Index;
            Source.Insert();
        end;
        Mapping.Init();
        Mapping.ID := CreateGuid();
        Mapping.Validate("Source Table ID", Database::"Copy Marker Source ori");
        Mapping.Validate("Destination Table ID", Database::"Copy Marker Target ori");
        Mapping."Conflict Mode" := Mapping."Conflict Mode"::InsertOrModify;
        Mapping.Atomic := true;
        Mapping.Insert(true);
        Mapping.SelectAllFields();
        Mapping.Code := 'T361';
        Mapping.Modify(true);
        MappingId361 := Mapping.ID;
        GroupFixture.SetCommitGroupWrite(false);
        Lib.CreatePlaybook(CommitGroupCodeTok);
        Lib.AddStep(CommitGroupCodeTok, 30, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.CommitGroupWrite", StrSubstNo(SingleTemplateTok, 'CGI', ''), 0, '', 0);
        Lib.AddStep(CommitGroupCodeTok, 40, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.CopyMapping.Run", '{}', 0, '', 0);
        if CompleteGroup then
            FailOn := ''
        else
            FailOn := '0';
        Lib.AddStep(CommitGroupCodeTok, 50, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.CommitGroupWrite", StrSubstNo(SingleTemplateTok, 'CGB', FailOn), 0, '', 0);
        SetCopyTemplate361(Rows, true);
        SetFlag(30);
        SetFlag(40);
        Commit();
    end;

    local procedure SetCopyTemplate361(Rows: Integer; Atomic: Boolean)
    var
        Step: Record "Playbook Step ori";
        Mapping: Record "Copy Table Mapping ori";
        Template: JsonObject;
    begin
        Mapping.Get(MappingId361);
        Template.Add('code', 'T361');
        Template.Add('atomic', Atomic);
        Template.Add('expectedCount', Rows);
        Template.Add('version', Mapping.Version);
        Step.Get(CommitGroupCodeTok, 40);
        Step.SetRequestTemplate(Format(Template));
        Step.Disabled := false;
        Step.Modify(true);
    end;

    local procedure SyncCopyVersion361()
    var
        Source: Record "Copy Marker Source ori";
    begin
        SetCopyTemplate361(Source.Count(), true);
        Commit();
    end;

    local procedure InsertTarget361(No: Integer)
    var
        Target: Record "Copy Marker Target ori";
    begin
        Target.Init();
        Target."No." := No;
        Target.Insert();
        Commit();
    end;

    local procedure CopyCleanup361()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Issue: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori";
        KeyMap: Record Origo.Bifrost.Orchestrator."Copy Key Map ori";
        Source: Record "Copy Marker Source ori";
        Target: Record "Copy Marker Target ori";
    begin
        Mapping.SetRange("Source Table ID", Database::"Copy Marker Source ori");
        if Mapping.FindSet() then
            repeat
                CopyRun.SetRange("Mapping ID", Mapping.ID);
                if CopyRun.FindSet() then
                    repeat
                        Issue.SetRange("Run ID", CopyRun.ID);
                        Issue.DeleteAll();
                    until CopyRun.Next() = 0;
                CopyRun.DeleteAll();
                KeyMap.SetRange("Mapping ID", Mapping.ID);
                KeyMap.DeleteAll();
            until Mapping.Next() = 0;
        Mapping.DeleteAll(true);
        Source.DeleteAll();
        Target.DeleteAll();
        Cleanup();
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
