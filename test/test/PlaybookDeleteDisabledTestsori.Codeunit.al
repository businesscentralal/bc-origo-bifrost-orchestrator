namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.TestLibraries.Utilities;

/// <summary>Issue #289: Delete Disabled Steps removes switched-off steps without changing where the playbook goes.</summary>
codeunit 96451 "Playbook Delete Disabled ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        Lib: Codeunit "Playbook Test Library ori";
        ConfirmAnswer: Boolean;
        LastConfirmText: Text;
        LastMessageText: Text;

    /// <summary>AC1: the disabled step goes with its conditions and transforms; the others and the run history stay.</summary>
    [Test]
    procedure Scenario_AC01_DeletesDisabledStepWithChildren()
    var
        Playbook: Record "Playbook ori";
        Step: Record "Playbook Step ori";
        Cond: Record "Playbook Condition ori";
        Transform: Record "Playbook Transform ori";
        StepLog: Record "Playbook Step Log ori";
        LogId: Guid;
    begin
        // Story #289 AC1
        Seed('T289A');
        AddChildren('T289A', 20);
        StepLog.Init();
        StepLog."Instance ID" := CreateGuid();
        StepLog."Step No." := 20;
        StepLog.Insert(true);
        LogId := StepLog."Instance ID";
        Lib.SetStepDisabled('T289A', 20, true);
        Playbook.Get('T289A');
        Assert.AreEqual(1, Playbook.DeleteDisabledSteps(), 'one step deleted');
        Assert.IsFalse(Step.Get('T289A', 20), 'step 20 deleted');
        Assert.IsTrue(Step.Get('T289A', 10), 'step 10 kept');
        Assert.IsTrue(Step.Get('T289A', 30), 'step 30 kept');
        Cond.SetRange("Playbook Code", 'T289A');
        Cond.SetRange("Step No.", 20);
        Assert.RecordIsEmpty(Cond);
        Transform.SetRange("Playbook Code", 'T289A');
        Transform.SetRange("Step No.", 20);
        Assert.RecordIsEmpty(Transform);
        Assert.IsTrue(StepLog.Get(LogId, 20, 0), 'step log kept');
        StepLog.Delete();
        Lib.Cleanup('T289A');
    end;

    /// <summary>AC2: next-step edges are re-pointed past a deleted step and past a chain of deleted steps.</summary>
    [Test]
    procedure Scenario_AC02_RepointsSuccessAndFailureEdges()
    var
        Playbook: Record "Playbook ori";
        Step: Record "Playbook Step ori";
    begin
        // Story #289 AC2
        Seed('T289B');
        Lib.AddStep('T289B', 40, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.Report.Run", '{}', 0, '', 0);
        // 10 -> 20 -> 30 -> 40; failure of 10 goes to 25
        Lib.AddStep('T289B', 25, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.Report.Run", '{}', 0, '', 0);
        Lib.SetNextSteps('T289B', 10, 20, 25);
        Lib.SetNextSteps('T289B', 20, 25, 0);
        Lib.SetNextSteps('T289B', 25, 30, 0);
        Lib.SetNextSteps('T289B', 30, 40, 0);
        Lib.SetStepDisabled('T289B', 20, true);
        Lib.SetStepDisabled('T289B', 25, true);
        Playbook.Get('T289B');
        Assert.AreEqual(2, Playbook.DeleteDisabledSteps(), 'two steps deleted');
        Step.Get('T289B', 10);
        Assert.AreEqual(30, Step."Next Step No. (Success)", 'success skips the chain 20, 25');
        Assert.AreEqual(30, Step."Next Step No. (Failure)", 'failure re-pointed the same way');
        Step.Get('T289B', 30);
        Assert.AreEqual(40, Step."Next Step No. (Success)", 'untouched edge');
        Lib.Cleanup('T289B');
    end;

    /// <summary>AC2: a deleted last step ends the path (0 stays 0).</summary>
    [Test]
    procedure Scenario_AC02_DisabledLastStepEndsPath()
    var
        Playbook: Record "Playbook ori";
        Step: Record "Playbook Step ori";
    begin
        Seed('T289C');
        Lib.SetStepDisabled('T289C', 30, true);
        Playbook.Get('T289C');
        Assert.AreEqual(1, Playbook.DeleteDisabledSteps(), 'deleted');
        Step.Get('T289C', 20);
        Assert.AreEqual(0, Step."Next Step No. (Success)", 'path ends');
        Lib.Cleanup('T289C');
    end;

    /// <summary>AC3: references that cannot be repaired block the action, list every blocker and change nothing.</summary>
    [Test]
    procedure Scenario_AC03_BlockersListedNothingDeleted()
    var
        Playbook: Record "Playbook ori";
        Step: Record "Playbook Step ori";
        Transform: Record "Playbook Transform ori";
    begin
        // Story #289 AC3
        Seed('T289D');
        Lib.AddStep('T289D', 40, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.Report.Run", '{"x":"@20.value"}', 20, 'result', 20);
        Lib.AddCondition('T289D', 40, "Playbook Cond. Type ori"::Start, 10000, '@20.status', "Playbook Cond. Operator ori"::Equals, 'ok');
        Transform.Init();
        Transform."Playbook Code" := 'T289D';
        Transform."Step No." := 40;
        Transform."Line No." := 10000;
        Transform."Source Path" := '@collect:20';
        Transform.Insert();
        Lib.SetStepDisabled('T289D', 20, true);
        Commit();
        Playbook.Get('T289D');
        asserterror Playbook.DeleteDisabledSteps();
        Assert.ExpectedError('Step 40');
        Assert.ExpectedError('Iterate Source Step No.');
        Assert.ExpectedError('Skip If Step Failed');
        Assert.ExpectedError('Request Template');
        Assert.ExpectedError('Source Path');
        Assert.IsTrue(Step.Get('T289D', 20), 'nothing deleted');
        Step.Get('T289D', 10);
        Assert.AreEqual(20, Step."Next Step No. (Success)", 'edges unchanged');
        ClearLastError();
        Lib.Cleanup('T289D');
    end;

    /// <summary>A step whose edge would loop is refused.</summary>
    [Test]
    procedure Scenario_AC02_LoopIsRefused()
    var
        Playbook: Record "Playbook ori";
    begin
        Seed('T289E');
        Lib.SetNextSteps('T289E', 10, 20, 0);
        Lib.SetNextSteps('T289E', 20, 10, 0);
        Lib.SetStepDisabled('T289E', 20, true);
        Playbook.Get('T289E');
        asserterror Playbook.DeleteDisabledSteps();
        Assert.ExpectedError('would loop');
        ClearLastError();
        Lib.Cleanup('T289E');
    end;

    /// <summary>AC4: no disabled steps: the procedure returns 0 and changes nothing.</summary>
    [Test]
    procedure Scenario_AC04_NothingDisabledReturnsZero()
    var
        Playbook: Record "Playbook ori";
        Step: Record "Playbook Step ori";
    begin
        // Story #289 AC4
        Seed('T289F');
        Playbook.Get('T289F');
        Assert.AreEqual(0, Playbook.DeleteDisabledSteps(), 'nothing to delete');
        Step.SetRange("Playbook Code", 'T289F');
        Assert.AreEqual(3, Step.Count(), 'steps unchanged');
        Lib.Cleanup('T289F');
    end;

    /// <summary>AC5 and the page: the action shows count and numbers, No changes nothing, Yes deletes and reports.</summary>
    [Test]
    [HandlerFunctions('ConfirmHandler,MessageHandler')]
    procedure Scenario_AC05_PageActionConfirmNoThenYes()
    var
        Step: Record "Playbook Step ori";
        Card: TestPage "Playbook Card ori";
    begin
        // Story #289 AC5
        Seed('T289G');
        Lib.SetStepDisabled('T289G', 20, true);
        Card.OpenEdit();
        Card.GoToKey('T289G');
        Card.Steps.First();
        Assert.IsTrue(Card.Steps.DeleteDisabledSteps.Enabled(), 'action enabled');
        ConfirmAnswer := false;
        Card.Steps.DeleteDisabledSteps.Invoke();
        Assert.IsTrue(LastConfirmText.Contains('(20)'), 'confirm names the step numbers: ');
        Assert.IsTrue(Step.Get('T289G', 20), 'No keeps the step');
        ConfirmAnswer := true;
        Card.Steps.DeleteDisabledSteps.Invoke();
        Assert.IsFalse(Step.Get('T289G', 20), 'Yes deletes the step');
        Assert.IsTrue(LastMessageText.Contains('1'), 'message reports the number');
        Card.Close();
        Lib.Cleanup('T289G');
    end;

    /// <summary>AC7: Verify reports no new error findings after the clean-up.</summary>
    [Test]
    procedure Scenario_AC07_VerifyNoNewErrors()
    var
        Playbook: Record "Playbook ori";
        Verify: Codeunit "Playbook Verify ori";
        Before: JsonArray;
        After: JsonArray;
    begin
        // Story #289 AC7
        Seed('T289H');
        Lib.SetStepDisabled('T289H', 20, true);
        Verify.GetFindings('T289H', Before);
        Playbook.Get('T289H');
        Playbook.DeleteDisabledSteps();
        Verify.GetFindings('T289H', After);
        Assert.IsTrue(Verify.CountFindings(After, Verify.ErrorSeverity()) <= Verify.CountFindings(Before, Verify.ErrorSeverity()), 'no new error findings');
        Lib.Cleanup('T289H');
    end;

    local procedure Seed(PlaybookCode: Code[20])
    begin
        Lib.CreatePlaybook(PlaybookCode);
        Lib.AddStep(PlaybookCode, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.Report.Run", '{}', 0, '', 0);
        Lib.AddStep(PlaybookCode, 20, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.Report.Run", '{}', 0, '', 0);
        Lib.AddStep(PlaybookCode, 30, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.Report.Run", '{}', 0, '', 0);
    end;

    local procedure AddChildren(PlaybookCode: Code[20]; StepNo: Integer)
    var
        Transform: Record "Playbook Transform ori";
    begin
        Lib.AddSuccessCondition(PlaybookCode, StepNo, 'status', 'Success');
        Transform.Init();
        Transform."Playbook Code" := PlaybookCode;
        Transform."Step No." := StepNo;
        Transform."Line No." := 10000;
        Transform.Insert();
    end;

    [ConfirmHandler]
    procedure ConfirmHandler(Question: Text[1024]; var Reply: Boolean)
    begin
        LastConfirmText := Question;
        Reply := ConfirmAnswer;
    end;

    [MessageHandler]
    procedure MessageHandler(Msg: Text[1024])
    begin
        LastMessageText := Msg;
    end;
}
