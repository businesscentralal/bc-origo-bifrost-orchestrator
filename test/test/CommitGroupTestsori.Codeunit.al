namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.TestLibraries.Utilities;

/// <summary>
/// Issue #288: "Commit After Step". Linked steps run row-wise per item inside one isolated scope and commit once;
/// a failing member rolls the item back. The fixture writes a Test Run Marker per call, so the marker rows show the
/// execution order and exactly what was committed. Unit-level, no live calls.
/// </summary>
codeunit 96479 "Commit Group Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        Lib: Codeunit "Playbook Test Library ori";
        PlaybookCodeTok: Label 'CG-288', Locked = true;
        ListTemplateTok: Label '{"mode":"list"}', Locked = true;
        WriteTemplateTok: Label '{"mode":"write","source":"%1","item":"@_current.n","failOn":"%2"}', Locked = true;
        SingleTemplateTok: Label '{"mode":"write","source":"%1","item":"0","failOn":"%2"}', Locked = true;

    /// <summary>AC1: the field defaults to true and a playbook without it runs column-wise exactly as before.</summary>
    [Test]
    procedure NoFlag_RunsColumnWiseAsBefore()
    var
        Step: Record "Playbook Step ori";
        InstanceId: Guid;
    begin
        BuildIterating('', '');
        Step.Get(PlaybookCodeTok, 30);
        Assert.IsTrue(Step."Commit After Step", 'Default is true');

        Lib.RunPlaybook(PlaybookCodeTok, InstanceId);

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

        Lib.RunPlaybook(PlaybookCodeTok, InstanceId);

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

        Lib.RunPlaybook(PlaybookCodeTok, InstanceId);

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

        Lib.RunPlaybook(PlaybookCodeTok, InstanceId);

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
        Step.Get(PlaybookCodeTok, 40);
        Step."Stop On Item Error" := true;
        Step.Modify();

        Lib.RunPlaybook(PlaybookCodeTok, InstanceId);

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
        Lib.RunPlaybook(PlaybookCodeTok, InstanceId);
        AssertMarkers('CGA0|CGB0');
        AssertInstanceStatus(InstanceId, "Playbook Inst. Status ori"::Completed);
        Cleanup();

        BuildSingle('0');
        SetFlag(30);
        Lib.RunPlaybook(PlaybookCodeTok, InstanceId);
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
        Step.Get(PlaybookCodeTok, 40);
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
        Step.Get(PlaybookCodeTok, 30);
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
        Step.Get(PlaybookCodeTok, 40);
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
        BuildSingle('');
        SetFlag(30);
        Step.Get(PlaybookCodeTok, 40);
        Step."Message Type" := "Message Type ori"::"Test.Effect.Contract";
        Step.Modify();
        Fixture.Configure('{"effect":"irreversible"}', true);
        AssertFindingAndRefusal('CommitGroupIrreversible', 40);
        Fixture.Configure('', false);
    end;

    /// <summary>AC7: a non-message member, and the flag refused on a non-message step when it is set.</summary>
    [Test]
    procedure NonMessageMember_FindingAndRefusal()
    var
        Step: Record "Playbook Step ori";
    begin
        BuildSingle('');
        SetFlag(30);
        Step.Get(PlaybookCodeTok, 40);
        Step."Step Kind" := Step."Step Kind"::Transform;
        Step.Modify();
        AssertFindingAndRefusal('CommitGroupNotMessage', 40);

        BuildSingle('');
        Step.Get(PlaybookCodeTok, 30);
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
        Step.Get(PlaybookCodeTok, 10);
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
            'CommitGroupIrreversible', 'CommitGroupSelfCommitting', 'CommitGroupNoEffectContract', 'CommitGroupPaged');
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
        CommitGroup: Codeunit "Playbook Commit Group ori";
        InstanceId: Guid;
    begin
        BuildIterating('', '');
        Step.SetRange("Playbook Code", PlaybookCodeTok);
        Step.ModifyAll("Commit After Step", false);

        CommitGroup.SetCommitAfterStepOnExistingSteps();

        Step.SetRange("Commit After Step", false);
        Assert.RecordIsEmpty(Step);
        Lib.RunPlaybook(PlaybookCodeTok, InstanceId);
        AssertMarkers('CGA1|CGA2|CGA3|CGB1|CGB2|CGB3');
        Cleanup();
    end;

    /// <summary>AC-R2: false is refused on a step whose message type is irreversible; the error names the type and the effect.</summary>
    [Test]
    procedure IrreversibleStep_FalseRefusedOnValidate()
    var
        Step: Record "Playbook Step ori";
        GroupFixture: Codeunit "Commit Group Fixture Msg ori";
    begin
        BuildSingle('');
        GroupFixture.SetIrreversible(true);
        Step.Get(PlaybookCodeTok, 30);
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
        CommitGroup: Codeunit "Playbook Commit Group ori";
        GroupFixture: Codeunit "Commit Group Fixture Msg ori";
        Verify: Codeunit "Playbook Verify ori";
        Findings: JsonArray;
        Finding: JsonToken;
        Token: JsonToken;
        Found: Boolean;
        InstanceId: Guid;
    begin
        BuildSingle('0');
        SetFlag(30);
        GroupFixture.SetIrreversible(true);

        Verify.GetFindings(PlaybookCodeTok, Findings);
        foreach Finding in Findings do
            if Finding.AsObject().Get('code', Token) then
                if Token.AsValue().AsText() = 'CommitGroupIrreversible' then begin
                    Finding.AsObject().Get('stepNo', Token);
                    Found := Found or (Token.AsValue().AsInteger() = 30);
                end;
        Assert.IsTrue(Found, 'Verify reports the stored false on irreversible step 30');
        Step.Get(PlaybookCodeTok, 30);
        Assert.IsFalse(CommitGroup.CommitsWithNext(Step), 'An irreversible step never starts a commit group');

        Lib.RunPlaybook(PlaybookCodeTok, InstanceId);
        // Step 40 fails, but step 30 committed after itself, so its write stays.
        AssertMarkers('CGA0');
        Cleanup();
    end;

    local procedure AssertFindingAndRefusal(FindingCode: Text; StepNo: Integer)
    begin
        AssertFindingAndRefusal(FindingCode, StepNo, '');
    end;

    local procedure AssertFindingAndRefusal(FindingCode: Text; StepNo: Integer; ExpectedMarkers: Text)
    var
        Verify: Codeunit "Playbook Verify ori";
        Findings: JsonArray;
        Finding: JsonToken;
        Token: JsonToken;
        Found: Boolean;
        InstanceId: Guid;
    begin
        Verify.GetFindings(PlaybookCodeTok, Findings);
        foreach Finding in Findings do
            if Finding.AsObject().Get('code', Token) then
                if Token.AsValue().AsText() = FindingCode then begin
                    Finding.AsObject().Get('stepNo', Token);
                    if Token.AsValue().AsInteger() = StepNo then
                        Found := true;
                end;
        Assert.IsTrue(Found, 'Verify finding ' + FindingCode + ' on step ' + Format(StepNo));

        asserterror Lib.RunPlaybook(PlaybookCodeTok, InstanceId);
        Assert.IsTrue(GetLastErrorText().Contains(Format(StepNo)), 'Run-time refusal names the step: ' + GetLastErrorText());
        AssertMarkers(ExpectedMarkers);
        Cleanup();
    end;

    local procedure BuildIterating(FailA: Text; FailB: Text)
    begin
        Cleanup();
        Lib.CreatePlaybook(PlaybookCodeTok);
        Lib.AddStep(PlaybookCodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.CommitGroupWrite", ListTemplateTok, 0, '', 0);
        Lib.AddStep(PlaybookCodeTok, 30, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.CommitGroupWrite",
            StrSubstNo(WriteTemplateTok, 'CGA', FailA), 10, 'items', 0);
        Lib.AddStep(PlaybookCodeTok, 40, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.CommitGroupWrite",
            StrSubstNo(WriteTemplateTok, 'CGB', FailB), 10, 'items', 0);
    end;

    local procedure BuildSingle(FailB: Text)
    begin
        Cleanup();
        Lib.CreatePlaybook(PlaybookCodeTok);
        Lib.AddStep(PlaybookCodeTok, 30, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.CommitGroupWrite",
            StrSubstNo(SingleTemplateTok, 'CGA', ''), 0, '', 0);
        Lib.AddStep(PlaybookCodeTok, 40, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.CommitGroupWrite",
            StrSubstNo(SingleTemplateTok, 'CGB', FailB), 0, '', 0);
    end;

    local procedure SetFlag(StepNo: Integer)
    var
        Step: Record "Playbook Step ori";
    begin
        Step.Get(PlaybookCodeTok, StepNo);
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
        GroupFixture: Codeunit "Commit Group Fixture Msg ori";
    begin
        GroupFixture.SetIrreversible(false);
        Marker.SetFilter(Source, 'CG*');
        Marker.DeleteAll();
        Lib.Cleanup(PlaybookCodeTok);
        Commit();
    end;
}
