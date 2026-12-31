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
        StartIgnoredCodeTok: Label 'CommitGroupStartConditionIgnored', Locked = true;
        StartIgnoredMsgEnTok: Label 'Step 40 has Start conditions, but it is a later member of the commit group that starts at step 30. They are ignored: only the Start conditions of step 30 decide whether the group starts.', Locked = true;
        StartIgnoredMsgIsTok: Label 'Skref 40 er með upphafsskilyrði en er síðara skref í bókunarhópnum sem byrjar í skrefi 30. Þau eru hunsuð: aðeins upphafsskilyrði í skrefi 30 ráða því hvort hópurinn fer af stað.', Locked = true;
        StartIgnoredNextEnTok: Label 'Move the Start conditions to step 30 if they should decide for the whole group. When they do not hold, the group is skipped and the run ends there. Or take step 40 out of the group: on the enabled step before it, turn Commit After Step on and set Next Step No. (Success) to 40. If step 40 then fails, the steps before it are no longer rolled back.', Locked = true;
        StartIgnoredNextIsTok: Label 'Færðu upphafsskilyrðin í skref 30 ef þau eiga að gilda fyrir allan hópinn. Ef þau standast ekki er hópnum sleppt og keyrslunni lýkur þar. Eða taktu skref 40 úr hópnum: í virka skrefinu á undan skaltu kveikja á Bóka eftir skref og stilla Næsta skref (árangur) á 40. Ef skref 40 mistekst er skrefunum á undan þá ekki lengur bakkað.', Locked = true;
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
            'CommitGroupExternalNotLast', 'CommitGroupExternalTwice', 'CommitGroupProcessTrue', 'CommitGroupCopyNotAtomic', 'CommitGroupModeUnresolved',
            'CommitGroupStartConditionIgnored');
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

    // ---- Issue #359: ODBC import template. The stand-in ODBC.Query.Run.Test answers a stagingId (step 20, commits on its own) before the
    // #358 group 30-50; the marker CGO0 shows that it ran. ----

    /// <summary>AC1/AC4: the template shape (staged query with failOnTruncate, then the import group) passes Verify without errors and completes.</summary>
    [Test]
    procedure Odbc359_AC1_TemplateShape_PassesVerifyAndCompletes()
    var
        Target: Record "Copy Exch Target ori";
        InstanceId: Guid;
    begin
        BuildOdbcTemplate359('"output":"staged","failOnTruncate":true');
        AssertNoImportFindings358();
        Lib.RunPlaybook(CommitGroupCodeTok, InstanceId);
        AssertImportStatus358(InstanceId, "Playbook Inst. Status ori"::Completed);
        Assert.AreEqual(3, Target.Count(), 'Target rows written');
        AssertMarkers('CGO0|CGI0|CGD0');
        ImportCleanup358();
    end;

    /// <summary>AC1: the gate can also be the Success condition truncated Equals false; a complete result passes it.</summary>
    [Test]
    procedure Odbc359_AC1_ConditionGate_Completes()
    var
        InstanceId: Guid;
    begin
        BuildOdbcTemplate359('"output":"staged"');
        AddOdbcCondition359(1, 30000, 'truncated', 'false');
        AssertNoImportFindings358();
        Lib.RunPlaybook(CommitGroupCodeTok, InstanceId);
        AssertImportStatus358(InstanceId, "Playbook Inst. Status ori"::Completed);
        AssertMarkers('CGO0|CGI0|CGD0');
        ImportCleanup358();
    end;

    /// <summary>AC2: a truncated result ends the run Failed before the import, for both gate forms; nothing is written.</summary>
    [Test]
    procedure Odbc359_AC2_TruncatedResult_FailsBeforeImport()
    var
        Target: Record "Copy Exch Target ori";
        InstanceId: Guid;
        ConditionGate: Boolean;
    begin
        for ConditionGate := false to true do begin
            if ConditionGate then begin
                BuildOdbcTemplate359('"output":"staged","rowsLeftOut":true');
                AddOdbcCondition359(1, 30000, 'truncated', 'false');
            end else
                BuildOdbcTemplate359('"output":"staged","rowsLeftOut":true,"failOnTruncate":true');
            Lib.RunPlaybook(CommitGroupCodeTok, InstanceId);
            AssertImportStatus358(InstanceId, "Playbook Inst. Status ori"::Failed);
            Assert.AreEqual(0, Target.Count(), 'No target rows, condition gate ' + Format(ConditionGate));
            AssertMarkers('CGO0');
            ImportCleanup358();
        end;
    end;

    /// <summary>AC3: a failure in the import member rolls the group back; the committed ODBC step stays and the run ends Failed.</summary>
    [Test]
    procedure Odbc359_AC3_ImportFailure_RollsBackGroup()
    var
        Step: Record "Playbook Step ori";
        Target: Record "Copy Exch Target ori";
        DataExch: Record "Data Exch.";
        InstanceId: Guid;
        EntriesBefore: Integer;
    begin
        EntriesBefore := DataExch.Count();
        BuildOdbcTemplate359('"output":"staged","failOnTruncate":true');
        Step.Get(CommitGroupCodeTok, 30);
        Step.SetRequestTemplate('{"mode":"write","source":"CGI","item":"0","failOn":"0","exchDef":"T353X361","stagingId":"@20.stagingId"}');
        Step."Result Log Paths" := 'entryNo';
        Step.Modify();
        Commit();
        Lib.RunPlaybook(CommitGroupCodeTok, InstanceId);
        AssertImportStatus358(InstanceId, "Playbook Inst. Status ori"::Failed);
        Assert.AreEqual(0, Target.Count(), 'No target rows after the rollback');
        Assert.AreEqual(EntriesBefore, DataExch.Count(), 'No entry of this test is left');
        AssertMarkers('CGO0');
        ImportCleanup358();
    end;

    /// <summary>AC3: a row the atomic trial refuses rolls back the entry and the target rows; the run ends Failed.</summary>
    [Test]
    procedure Odbc359_AC3_TrialFailure_RollsBackGroup()
    var
        Mapping: Record "Copy Table Mapping ori";
        Existing: Record "Copy Exch Target ori";
        Target: Record "Copy Exch Target ori";
        DataExch: Record "Data Exch.";
        InstanceId: Guid;
        EntriesBefore: Integer;
    begin
        EntriesBefore := DataExch.Count();
        BuildOdbcTemplate359('"output":"staged","failOnTruncate":true');
        Mapping.SetRange(Code, 'T358M');
        Mapping.FindFirst();
        Mapping."Conflict Mode" := Mapping."Conflict Mode"::InsertOnly;
        Mapping.Modify(true);
        Existing.Init();
        Existing.Code := 'X361-2';
        Existing.Insert();
        Commit();
        Lib.RunPlaybook(CommitGroupCodeTok, InstanceId);
        AssertImportStatus358(InstanceId, "Playbook Inst. Status ori"::Failed);
        Assert.AreEqual(1, Target.Count(), 'Only the pre-existing row remains');
        Assert.AreEqual(EntriesBefore, DataExch.Count(), 'No entry of this test is left');
        AssertMarkers('CGO0');
        Existing.Delete();
        Commit();
        ImportCleanup358();
    end;

    /// <summary>AC4: output that is missing, inline or not a literal string is refused; the run stops before the import group.</summary>
    [Test]
    procedure Odbc359_AC4_OutputNotStaged_Refused()
    begin
        BuildOdbcTemplate359('"failOnTruncate":true');
        AssertOdbcRefusal359('CommitGroupOdbcNotStaged');
        ImportCleanup358();

        BuildOdbcTemplate359('"output":true,"failOnTruncate":true');
        AssertOdbcRefusal359('CommitGroupOdbcNotStaged');
        ImportCleanup358();

        BuildOdbcTemplate359('"output":"inline","failOnTruncate":true');
        AssertOdbcRefusal359('CommitGroupOdbcNotStaged');
        AssertFindingAndRefusal('CommitGroupOdbcNotStaged', 20, 'CGO0');
        ImportCleanup358();
    end;

    /// <summary>AC4: without a gate on a truncated result the run is refused. A false flag, a text "true" and other conditions are not a gate.</summary>
    [Test]
    procedure Odbc359_AC4_NoTruncationGate_Refused()
    begin
        BuildOdbcTemplate359('"output":"staged","failOnTruncate":false');
        AssertOdbcRefusal359('CommitGroupOdbcNoTruncationGate');
        AssertFindingAndRefusal('CommitGroupOdbcNoTruncationGate', 20, 'CGO0');
        ImportCleanup358();

        BuildOdbcTemplate359('"output":"staged","failOnTruncate":"true"');
        AssertOdbcRefusal359('CommitGroupOdbcNoTruncationGate');
        ImportCleanup358();

        BuildOdbcTemplate359('"output":"staged"');
        AddOdbcCondition359(1, 30000, 'truncated', 'true');
        AssertOdbcRefusal359('CommitGroupOdbcNoTruncationGate');
        ImportCleanup358();
    end;

    /// <summary>AC4: the condition groups are ORed, so the gate must be in each of them, first and last alike.</summary>
    [Test]
    procedure Odbc359_AC4_GateInEveryOrGroup()
    begin
        BuildOdbcTemplate359('"output":"staged"');
        AddOdbcCondition359(2, 10000, 'truncated', 'false');
        AssertOdbcRefusal359('CommitGroupOdbcNoTruncationGate');
        AddOdbcCondition359(1, 30000, 'truncated', 'false');
        AssertNoImportFindings358();
        AddOdbcCondition359(3, 10000, 'status', 'Success');
        AssertOdbcRefusal359('CommitGroupOdbcNoTruncationGate');
        ImportCleanup358();
    end;

    /// <summary>AC4: a playbook without any Success condition on the ODBC step has no gate.</summary>
    [Test]
    procedure Odbc359_AC4_NoConditions_Refused()
    var
        Condition: Record "Playbook Condition ori";
    begin
        BuildOdbcTemplate359('"output":"staged"');
        Condition.FilterForStep(CommitGroupCodeTok, 20, "Playbook Cond. Type ori"::Success);
        Condition.DeleteAll();
        AssertOdbcRefusal359('CommitGroupOdbcNoTruncationGate');
        ImportCleanup358();
    end;

    /// <summary>AC4: an ODBC step inside a paged block is refused, as the paging step itself and as a later step of the block.</summary>
    [Test]
    procedure Odbc359_AC4_PagedBlock_Refused()
    var
        Step: Record "Playbook Step ori";
    begin
        BuildOdbcTemplate359('"output":"staged","failOnTruncate":true');
        Step.Get(CommitGroupCodeTok, 20);
        Step.Paged := true;
        Step.Modify();
        AssertOdbcRefusal359('CommitGroupOdbcPaged');

        Step.Paged := false;
        Step.Modify();
        Lib.AddStep(CommitGroupCodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.CommitGroupWrite", ListTemplateTok, 0, '', 0);
        Step.Get(CommitGroupCodeTok, 10);
        Step.Paged := true;
        Step."Page Through Step No." := 20;
        Step.Modify();
        AssertOdbcRefusal359('CommitGroupOdbcPaged');
        ImportCleanup358();
    end;

    /// <summary>A value built at run time is informational: it never refuses the run. A condition gate makes a run-time failOnTruncate irrelevant.</summary>
    [Test]
    procedure Odbc359_RunTimeValues_AreInformational()
    begin
        BuildOdbcTemplate359('"output":"@_initial.output","failOnTruncate":true');
        AssertInfoFinding358('CommitGroupModeUnresolved', 20);
        AssertNoOdbcRefusal359();
        ImportCleanup358();

        BuildOdbcTemplate359('"output":"staged","failOnTruncate":"@_initial.failOnTruncate"');
        AssertInfoFinding358('CommitGroupModeUnresolved', 20);
        AssertNoOdbcRefusal359();
        AddOdbcCondition359(1, 30000, 'truncated', 'false');
        Assert.IsFalse(HasFinding359('CommitGroupModeUnresolved', 20), 'The condition is the gate');
        ImportCleanup358();
    end;

    /// <summary>The rules are bounded: a disabled ODBC step, an ODBC step no import reads (gate only) and a playbook without a Data Exchange copy are not refused.</summary>
    [Test]
    procedure Odbc359_OutsideTheRules_NoFinding()
    var
        Step: Record "Playbook Step ori";
    begin
        BuildOdbcTemplate359('"output":"inline"');
        Step.Get(CommitGroupCodeTok, 20);
        Step.Disabled := true;
        Step.Modify();
        AssertNoOdbcRefusal359();

        BuildOdbcTemplate359('"output":"staged"');
        Step.Get(CommitGroupCodeTok, 30);
        Step.SetRequestTemplate('{"mode":"write","source":"CGI","item":"0","exchDef":"T353X361","stagingId":"@_initial.stagingId"}');
        Step.Modify();
        AssertNoOdbcRefusal359();

        BuildOdbcTemplate359('"output":"inline"');
        Step.Get(CommitGroupCodeTok, 40);
        Step.Delete();
        AssertNoOdbcRefusal359();
        ImportCleanup358();
    end;

    /// <summary>AC4: a step that returns row values, a missing delete and a copy outside the group are refused in an ODBC import too.</summary>
    [Test]
    procedure Odbc359_AC4_SharedImportRules_StillRefuse()
    var
        Step: Record "Playbook Step ori";
    begin
        BuildOdbcTemplate359('"output":"staged","failOnTruncate":true');
        Lib.AddStep(CommitGroupCodeTok, 60, "Playbook Step Type ori"::Action, "Message Type ori"::"DataExchange.Entry.Get.Test", '{"mode":"write","source":"CGG","item":"0","entryNo":"@30.entryNo"}', 0, '', 0);
        AssertFindingAndRefusal('CommitGroupRowValueRead', 60, 'CGO0');
        ImportCleanup358();

        BuildOdbcTemplate359('"output":"staged","failOnTruncate":true');
        Step.Get(CommitGroupCodeTok, 50);
        Step."Message Type" := "Message Type ori"::"Test.Orchestrator.CommitGroupWrite";
        Step.Modify();
        Commit();
        AssertFindingAndRefusal('CommitGroupEntryNotDeleted', 40, 'CGO0');
        ImportCleanup358();
    end;

    /// <summary>The three new finding codes are in the help table.</summary>
    [Test]
    procedure Odbc359_HelpListsNewCodes()
    var
        Help: Codeunit "Help ori";
        OverviewText: Text;
        FindingCode: Text;
        Expected: List of [Text];
    begin
        OverviewText := Help.GetOverview();
        Expected.AddRange('CommitGroupOdbcNotStaged', 'CommitGroupOdbcNoTruncationGate', 'CommitGroupOdbcPaged');
        foreach FindingCode in Expected do
            Assert.IsTrue(OverviewText.Contains('| `' + FindingCode + '` |'), 'Help lists ' + FindingCode);
    end;

    /// <summary>A user with only the API, Orchestrator and Copy execution roles gets the ODBC findings: the check needs no other permission.</summary>
    [Test]
    procedure Odbc359_OrchestratorRole_GetsFindings()
    var
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Found: Boolean;
    begin
        BuildOdbcTemplate359('"output":"staged"');
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetExactPermissionSet('BIFROST API ori');
        LowerPermissions.AddPermissionSet('BIFROST Orchestr ori');
        LowerPermissions.AddPermissionSet('BIFROST CopyExec ori');
        Found := HasFinding359('CommitGroupOdbcNoTruncationGate', 20);
        LowerPermissions.StopLoggingNAVPermissions();
        LowerPermissions.SetOutsideO365Scope();
        Assert.IsTrue(Found, 'The Orchestrator role sees the finding');
        ImportCleanup358();
    end;

    // ---- Issue #626: Start conditions on a later member of a commit group are ignored by the run; Verify warns about them. ----

    /// <summary>AC01: a second member with Start conditions gives one warning, on that step.</summary>
    [Test]
    procedure Scenario_AC01_LaterMemberStartConditionWarns()
    var
        Finding: JsonObject;
    begin
        BuildGroup626(false);
        AddStartCondition626(40);

        Assert.AreEqual(1, CountIgnored626(0), 'One finding in the playbook');
        Assert.IsTrue(FindFinding359(StartIgnoredCodeTok, 40, Finding), 'The finding is on step 40');
        Assert.AreEqual('warning', Finding.GetText('severity'), 'Severity');
        Cleanup();
    end;

    /// <summary>AC02: in a group of three, Start conditions on members two and three give one finding on each.</summary>
    [Test]
    procedure Scenario_AC02_EveryLaterMemberIsReported()
    begin
        BuildGroup626(true);
        AddStartCondition626(40);
        AddStartCondition626(50);

        Assert.AreEqual(1, CountIgnored626(40), 'One finding on step 40');
        Assert.AreEqual(1, CountIgnored626(50), 'One finding on step 50');
        Assert.AreEqual(2, CountIgnored626(0), 'No other finding');
        Cleanup();
    end;

    /// <summary>AC03: Start conditions on the first member decide for the group and are not reported.</summary>
    [Test]
    procedure Scenario_AC03_FirstMemberStartConditionIsValid()
    begin
        BuildGroup626(false);
        AddStartCondition626(30);

        Assert.AreEqual(0, CountIgnored626(0), 'The first member is valid');
        Cleanup();
    end;

    /// <summary>AC04: Start conditions on an ordinary step (it and the step before it commit on their own) are not reported.</summary>
    [Test]
    procedure Scenario_AC04_OrdinaryStepIsNotReported()
    var
        Step: Record "Playbook Step ori";
    begin
        BuildSingle('');
        AddStartCondition626(40);
        Step.Get(CommitGroupCodeTok, 30);
        Assert.IsTrue(Step."Commit After Step", 'Step 30 commits on its own');
        Step.Get(CommitGroupCodeTok, 40);
        Assert.IsTrue(Step."Commit After Step", 'Step 40 commits on its own');

        Assert.AreEqual(0, CountIgnored626(0), 'An ordinary step reads its own Start conditions');
        Cleanup();
    end;

    /// <summary>AC05: a disabled step opens no group and is no member: disabled before the group, disabled between two members, and every step disabled.</summary>
    [Test]
    procedure Scenario_AC05_DisabledStepOpensNoGroup()
    var
        Finding: JsonObject;
    begin
        // The only step before step 40 is disabled with Commit After Step off.
        BuildGroup626(false);
        AddStartCondition626(40);
        Lib.SetStepDisabled(CommitGroupCodeTok, 30, true);
        Assert.AreEqual(0, CountIgnored626(0), 'A disabled step opens no group');

        // A disabled step between two members is not reported; the next enabled member names the first one.
        BuildGroup626(true);
        AddStartCondition626(40);
        AddStartCondition626(50);
        Lib.SetStepDisabled(CommitGroupCodeTok, 40, true);
        Assert.AreEqual(1, CountIgnored626(0), 'Only the enabled later member');
        Assert.IsTrue(FindFinding359(StartIgnoredCodeTok, 50, Finding), 'The finding is on step 50');
        Assert.IsTrue(Finding.GetText('message').Contains('50'), 'Names the later member: ' + Finding.GetText('message'));
        Assert.IsTrue(Finding.GetText('message').Contains('30'), 'Names the first member: ' + Finding.GetText('message'));

        // Every step disabled: there is no group yet.
        Lib.SetStepDisabled(CommitGroupCodeTok, 30, true);
        Lib.SetStepDisabled(CommitGroupCodeTok, 50, true);
        Assert.AreEqual(0, CountIgnored626(0), 'No enabled step, no group');
        Cleanup();
    end;

    /// <summary>AC06: a later member with a Success condition and no Start condition is not reported.</summary>
    [Test]
    procedure Scenario_AC06_OtherConditionTypesAreNotReported()
    var
        Step: Record "Playbook Step ori";
    begin
        BuildGroup626(false);
        Step.Get(CommitGroupCodeTok, 40);
        Assert.IsTrue(Step.HasConditions("Playbook Cond. Type ori"::Success), 'Step 40 has a Success condition');

        Assert.AreEqual(0, CountIgnored626(0), 'Only Start conditions are reported');
        Cleanup();
    end;

    /// <summary>AC07: the message and the next step in en-US, with both step numbers.</summary>
    [Test]
    procedure Scenario_AC07_FindingText1033()
    begin
        AssertText626(1033, StartIgnoredMsgEnTok, StartIgnoredNextEnTok);
    end;

    /// <summary>AC08: the message and the next step in is-IS, with both step numbers.</summary>
    [Test]
    procedure Scenario_AC08_FindingText1039()
    begin
        AssertText626(1039, StartIgnoredMsgIsTok, StartIgnoredNextIsTok);
    end;

    /// <summary>AC09: the run is unchanged: a later member whose Start condition does not hold still runs, and the run completes.</summary>
    [Test]
    procedure Scenario_AC09_RuntimeStillIgnoresLaterStartCondition()
    var
        InstanceId: Guid;
    begin
        BuildSingle('');
        SetFlag(30);
        AddStartCondition626(40);

        Lib.RunPlaybook(CommitGroupCodeTok, InstanceId);

        AssertInstanceStatus(InstanceId, "Playbook Inst. Status ori"::Completed);
        AssertMarkers('CGA0|CGB0');
        Cleanup();
    end;

    /// <summary>AC10: Run without ignoreWarnings refuses the playbook because of this warning alone, and starts nothing.</summary>
    [Test]
    procedure Scenario_AC10_RunRefusesWithoutIgnoreWarnings()
    var
        Instance: Record "Playbook Instance ori";
        Response: JsonObject;
        Findings: JsonArray;
        Finding: JsonToken;
    begin
        BuildGroup626(false);
        AddStartCondition626(40);
        AssertOnlyIgnored626();

        Response := Run626(false);

        Assert.AreEqual('Error', Response.GetText('status'), 'Status');
        Assert.AreEqual('PreconditionFailed', Response.GetText('code'), 'Code');
        Assert.AreEqual('playbookCode', Response.GetText('parameter'), 'Parameter');
        Findings := Response.GetArray('findings');
        Assert.AreEqual(1, Findings.Count(), 'One blocking finding');
        Findings.Get(0, Finding);
        Assert.AreEqual(StartIgnoredCodeTok, Finding.AsObject().GetText('code'), 'The blocking finding');
        Instance.SetRange("Playbook Code", CommitGroupCodeTok);
        Assert.RecordIsEmpty(Instance);
        AssertMarkers('');
        Cleanup();
    end;

    /// <summary>AC11: Run with ignoreWarnings true starts the same playbook, and every member runs.</summary>
    [Test]
    procedure Scenario_AC11_RunStartsWithIgnoreWarnings()
    var
        Response: JsonObject;
        InstanceId: Guid;
    begin
        BuildGroup626(false);
        AddStartCondition626(40);
        AssertOnlyIgnored626();

        Response := Run626(true);

        Assert.AreEqual('Success', Response.GetText('status'), 'Status');
        Evaluate(InstanceId, Response.GetText('instanceId'));
        AssertInstanceStatus(InstanceId, "Playbook Inst. Status ori"::Completed);
        AssertMarkers('CGA0|CGB0');
        Cleanup();
    end;

    /// <summary>AC12: the finding table of the commit-group help lists the code as a warning, and the text above it no longer calls every finding an error.</summary>
    [Test]
    procedure Scenario_AC12_HelpListsTheWarning()
    var
        Help: Codeunit "Help ori";
        OverviewText: Text;
    begin
        OverviewText := Help.GetOverview();
        Assert.IsTrue(OverviewText.Contains('| `' + StartIgnoredCodeTok + '` | A warning (severity warning)'), 'Table row');
        Assert.IsTrue(OverviewText.Contains('`' + StartIgnoredCodeTok + '` is a warning'), 'Severity text above the table');
        Assert.IsFalse(OverviewText.Contains('All are errors;'), 'Old sentence replaced');
    end;

    /// <summary>AC13: the notes of Verify list the code under Warnings.</summary>
    [Test]
    procedure Scenario_AC13_VerifyNotesListTheWarning()
    var
        VerifyMsg: Codeunit "Playbook Verify Msg ori";
        Notes: Text;
        WarningsAt: Integer;
        CodeAt: Integer;
        NextParagraphAt: Integer;
    begin
        Assert.IsTrue(VerifyMsg.GetNotes(Notes), 'Verify has notes');
        WarningsAt := Notes.IndexOf(' Warnings: ');
        CodeAt := Notes.IndexOf(StartIgnoredCodeTok);
        NextParagraphAt := Notes.IndexOf(' A write-type message type is one');
        Assert.IsTrue((WarningsAt > 0) and (CodeAt > WarningsAt) and (CodeAt < NextParagraphAt), 'Listed under Warnings');
    end;

    /// <summary>A user with only the API and Orchestrator roles gets the warning: the check needs no other permission.</summary>
    [Test]
    procedure Scenario626_OrchestratorRole_GetsTheWarning()
    var
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Found: Boolean;
    begin
        BuildGroup626(false);
        AddStartCondition626(40);
        Commit();
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetExactPermissionSet('BIFROST API ori');
        LowerPermissions.AddPermissionSet('BIFROST Orchestr ori');
        Found := HasFinding359(StartIgnoredCodeTok, 40);
        LowerPermissions.StopLoggingNAVPermissions();
        LowerPermissions.SetOutsideO365Scope();
        Assert.IsTrue(Found, 'The Orchestrator role sees the warning');
        Cleanup();
    end;

    /// <summary>A valid commit group of steps 30 and 40, or 30, 40 and 50, each with the Success condition status Equals Success, so that Verify has no finding.</summary>
    local procedure BuildGroup626(ThreeMembers: Boolean)
    begin
        BuildSingle('');
        if ThreeMembers then begin
            Lib.AddStep(CommitGroupCodeTok, 50, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.CommitGroupWrite",
                StrSubstNo(SingleTemplateTok, 'CGC', ''), 0, '', 0);
            Lib.AddStatusSuccessCondition(CommitGroupCodeTok, 50);
            SetFlag(40);
        end;
        Lib.AddStatusSuccessCondition(CommitGroupCodeTok, 30);
        Lib.AddStatusSuccessCondition(CommitGroupCodeTok, 40);
        SetFlag(30);
    end;

    /// <summary>Adds a Start condition that never holds.</summary>
    local procedure AddStartCondition626(StepNo: Integer)
    begin
        Lib.AddCondition(CommitGroupCodeTok, StepNo, "Playbook Cond. Type ori"::Start, 10000, 'neverSent', "Playbook Cond. Operator ori"::Equals, 'yes');
    end;

    /// <summary>Counts the findings of #626 on a step; step 0 counts the whole playbook.</summary>
    local procedure CountIgnored626(StepNo: Integer) Result: Integer
    var
        Verify: Codeunit "Playbook Verify ori";
        Findings: JsonArray;
        Finding: JsonToken;
    begin
        Verify.GetFindings(CommitGroupCodeTok, Findings);
        foreach Finding in Findings do
            if Finding.AsObject().GetText('code') = StartIgnoredCodeTok then
                if (StepNo = 0) or (Finding.AsObject().GetInteger('stepNo') = StepNo) then
                    Result += 1;
    end;

    /// <summary>Verify gives exactly one finding of any kind, and it is the one of #626.</summary>
    local procedure AssertOnlyIgnored626()
    var
        Verify: Codeunit "Playbook Verify ori";
        Findings: JsonArray;
        FindingsText: Text;
    begin
        Verify.GetFindings(CommitGroupCodeTok, Findings);
        Findings.WriteTo(FindingsText);
        Assert.AreEqual(1, Findings.Count(), 'One finding in all: ' + FindingsText);
        Assert.AreEqual(1, CountIgnored626(40), 'It is the ignored Start condition: ' + FindingsText);
    end;

    local procedure AssertText626(LanguageId: Integer; ExpectedMessage: Text; ExpectedNextStep: Text)
    var
        Finding: JsonObject;
        Saved: Integer;
        Found: Boolean;
    begin
        BuildGroup626(false);
        AddStartCondition626(40);
        Saved := GlobalLanguage();
        GlobalLanguage(LanguageId);
        Found := FindFinding359(StartIgnoredCodeTok, 40, Finding);
        GlobalLanguage(Saved);
        Assert.IsTrue(Found, 'The finding is on step 40');
        Assert.AreEqual(ExpectedMessage, Finding.GetText('message'), 'Message');
        Assert.AreEqual(ExpectedNextStep, Finding.GetText('nextStep'), 'Next step');
        Cleanup();
    end;

    /// <summary>Calls Orchestrator.Playbook.Run on the playbook and returns the answer.</summary>
    local procedure Run626(IgnoreWarnings: Boolean): JsonObject
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Playbook Msg Handler ori";
        Request: JsonObject;
    begin
        TempArgument.Init();
        TempArgument.Insert();
        Request.Add('playbookCode', CommitGroupCodeTok);
        if IgnoreWarnings then
            Request.Add('ignoreWarnings', true);
        TempArgument.SetRequestJson(Request);
        Commit();
        Handler.ExecuteRun(TempArgument);
        exit(TempArgument.GetResponseJson());
    end;

    local procedure BuildOdbcTemplate359(RequestValues: Text)
    var
        Step: Record "Playbook Step ori";
    begin
        BuildImportTemplate358('"@30.entryNo"', true, true);
        Lib.AddStep(CommitGroupCodeTok, 20, "Playbook Step Type ori"::Action, "Message Type ori"::"ODBC.Query.Run.Test", '{"mode":"write","source":"CGO","item":"0",' + RequestValues + '}', 0, '', 0);
        Step.Get(CommitGroupCodeTok, 20);
        Step."Commit After Step" := true;
        Step."Next Step No. (Success)" := 30;
        Step."Next Step No. (Failure)" := 0;
        Step."Result Log Paths" := 'stagingId>stagingId,rowCount>rowCount,truncated>truncated';
        Step.Modify();
        Step.Get(CommitGroupCodeTok, 30);
        Step.SetRequestTemplate('{"mode":"write","source":"CGI","item":"0","exchDef":"T353X361","stagingId":"@20.stagingId"}');
        Step.Modify();
        AddOdbcCondition359(1, 10000, 'status', 'Success');
        Lib.AddCondition(CommitGroupCodeTok, 20, "Playbook Cond. Type ori"::Success, 20000, 'rowCount', "Playbook Cond. Operator ori"::GreaterThan, '0');
        Commit();
    end;

    local procedure AddOdbcCondition359(GroupNo: Integer; LineNo: Integer; Path: Text[250]; ConditionValue: Text[250])
    var
        Condition: Record "Playbook Condition ori";
    begin
        Condition.Init();
        Condition."Playbook Code" := CommitGroupCodeTok;
        Condition."Step No." := 20;
        Condition."Condition Type" := Condition."Condition Type"::Success;
        Condition."Group No." := GroupNo;
        Condition."Line No." := LineNo;
        Condition.Path := Path;
        Condition.Operator := Condition.Operator::Equals;
        Condition."Value" := ConditionValue;
        Condition.Insert(true);
        Commit();
    end;

    local procedure HasFinding359(FindingCode: Text; StepNo: Integer): Boolean
    var
        Finding: JsonObject;
    begin
        exit(FindFinding359(FindingCode, StepNo, Finding));
    end;

    local procedure FindFinding359(FindingCode: Text; StepNo: Integer; var Found: JsonObject): Boolean
    var
        Verify: Codeunit "Playbook Verify ori";
        Findings: JsonArray;
        Finding: JsonToken;
    begin
        Verify.GetFindings(CommitGroupCodeTok, Findings);
        foreach Finding in Findings do
            if (Finding.AsObject().GetText('code') = FindingCode) and (Finding.AsObject().GetInteger('stepNo') = StepNo) then begin
                Found := Finding.AsObject();
                exit(true);
            end;
        exit(false);
    end;

    /// <summary>Verify reports the code as an error on step 20 with a next step, and the group refusal is the same text, in en-US and is-IS.</summary>
    local procedure AssertOdbcRefusal359(FindingCode: Text)
    var
        Step: Record "Playbook Step ori";
        Guard: Codeunit "Playbook Effect Guard ori";
        Finding: JsonObject;
        LanguageId: Integer;
        Saved: Integer;
        Prefix: Text;
    begin
        Step.Get(CommitGroupCodeTok, 30);
        Saved := GlobalLanguage();
        foreach LanguageId in LanguageIds359() do begin
            GlobalLanguage(LanguageId);
            Prefix := 'Step 20';
            if LanguageId = 1039 then
                Prefix := 'Skref 20';
            Assert.IsTrue(FindFinding359(FindingCode, 20, Finding), 'Verify reports ' + FindingCode);
            Assert.AreEqual('error', Finding.GetText('severity'), FindingCode + ' is an error');
            Assert.IsTrue(Finding.GetText('message').StartsWith(Prefix), Format(LanguageId) + ': ' + Finding.GetText('message'));
            Assert.IsTrue(Finding.GetText('nextStep').ToLower().Contains(Prefix.ToLower()), Format(LanguageId) + ': ' + Finding.GetText('nextStep'));
            Assert.AreEqual(Finding.GetText('message'), Guard.GetRunRefusal(Step), 'The run refuses with the same text');
        end;
        GlobalLanguage(Saved);
    end;

    local procedure LanguageIds359() Ids: List of [Integer]
    begin
        Ids.Add(1033);
        Ids.Add(1039);
    end;

    local procedure AssertNoOdbcRefusal359()
    var
        Step: Record "Playbook Step ori";
        Guard: Codeunit "Playbook Effect Guard ori";
        FindingCode: Text;
        OdbcCodes: List of [Text];
    begin
        OdbcCodes.AddRange('CommitGroupOdbcNotStaged', 'CommitGroupOdbcNoTruncationGate', 'CommitGroupOdbcPaged');
        foreach FindingCode in OdbcCodes do
            Assert.IsFalse(HasFinding359(FindingCode, 20), 'No finding ' + FindingCode);
        Step.Get(CommitGroupCodeTok, 30);
        Assert.IsFalse(Guard.GetRunRefusal(Step).Contains('ODBC'), 'No ODBC refusal: ' + Guard.GetRunRefusal(Step));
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
