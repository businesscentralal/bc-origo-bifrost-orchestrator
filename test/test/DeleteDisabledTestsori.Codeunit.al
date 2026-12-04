namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost.Orchestrator;
using System.TestLibraries.Utilities;

/// <summary>Issue #289: disabled-step cleanup preserves navigation, references, history and page confirmation.</summary>
codeunit 96483 "Delete Disabled Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        Lib: Codeunit "Playbook Test Library ori";
        ConfirmAnswer: Boolean;
        ExpectedConfirm: Text;
        ExpectedMessage: Text;

    /// <summary>AC1/2/7: delete the disabled family, rewire both branches and preserve logs and other playbooks.</summary>
    [Test]
    procedure Scenario_AC01_CascadeKeepsHistoryAndOthers()
    var
        Playbook: Record "Playbook ori";
        Step: Record "Playbook Step ori";
        Condition: Record "Playbook Condition ori";
        Mapping: Record "Playbook Transform ori";
        StepLog: Record "Playbook Step Log ori";
        LogId: Guid;
    begin
        // Story #289 AC1/2/7 | Time: independent of Today/WorkDate | Risk: None
        Initialize();
        Seed();
        AddStep('X289OTHER', 20, true, 0, 0);
        Condition."Playbook Code" := 'X289';
        Condition."Step No." := 20;
        Condition."Line No." := 10000;
        Condition.Insert();
        LogId := CreateGuid();
        StepLog."Instance ID" := LogId;
        StepLog."Step No." := 20;
        StepLog.Insert();
        Playbook.Get('X289');
        Assert.AreEqual(1, Playbook.DeleteDisabledSteps(), 'one disabled step removed');
        Assert.IsFalse(Step.Get('X289', 20), 'disabled step deleted');
        Step.Get('X289', 10);
        Assert.AreEqual(30, Step."Next Step No. (Success)", 'success bypasses disabled step');
        Assert.AreEqual(30, Step."Next Step No. (Failure)", 'failure bypasses disabled step');
        Step.Get('X289', 30);
        Assert.AreEqual('enabled 30', Step.Description, 'remaining step unchanged');
        Condition.SetRange("Playbook Code", 'X289');
        Condition.SetRange("Step No.", 20);
        Assert.RecordIsEmpty(Condition);
        Mapping.SetRange("Playbook Code", 'X289');
        Mapping.SetRange("Step No.", 20);
        Assert.RecordIsEmpty(Mapping);
        Assert.IsTrue(StepLog.Get(LogId, 20, 0), 'run history kept');
        Assert.IsTrue(Step.Get('X289OTHER', 20), 'other playbook disabled step kept');
        AssertVerifyHasNoErrors();
        StepLog.Delete();
        Lib.Cleanup('X289');
        Lib.Cleanup('X289OTHER');
    end;

    /// <summary>AC2: a chain on either branch resolves to its first remaining success target.</summary>
    [Test]
    procedure Scenario_AC02_ChainResolvesBothBranches()
    var
        Playbook: Record "Playbook ori";
        Step: Record "Playbook Step ori";
    begin
        // Story #289 AC2 | Time: independent of Today/WorkDate | Risk: None
        Initialize();
        Seed();
        AddStep('X289', 25, true, 30, 10);
        SetEdges(20, 25, 10);
        Playbook.Get('X289');
        Assert.AreEqual(2, Playbook.DeleteDisabledSteps(), 'chain deleted');
        Step.Get('X289', 10);
        Assert.AreEqual(30, Step."Next Step No. (Success)", 'follow only disabled success paths');
        Assert.AreEqual(30, Step."Next Step No. (Failure)", 'same resolution for failure branch');
        AssertVerifyHasNoErrors();
        Lib.Cleanup('X289');
    end;

    /// <summary>AC2: zero is the terminal target, never an implicit next line.</summary>
    [Test]
    procedure Scenario_AC02_ZeroTargetRemainsZero()
    var
        Playbook: Record "Playbook ori";
        Step: Record "Playbook Step ori";
    begin
        // Story #289 AC2 | Time: independent of Today/WorkDate | Risk: None
        Initialize();
        Seed();
        SetEdges(20, 0, 30);
        Playbook.Get('X289');
        Playbook.DeleteDisabledSteps();
        Step.Get('X289', 10);
        Assert.AreEqual(0, Step."Next Step No. (Success)", 'zero stays terminal');
        Assert.AreEqual(0, Step."Next Step No. (Failure)", 'disabled failure target is ignored');
        Lib.Cleanup('X289');
    end;

    /// <summary>AC3: every remaining reference is reported together before anything changes.</summary>
    [Test]
    procedure Scenario_AC03_AllReferenceBlockersAreListed()
    var
        Playbook: Record "Playbook ori";
        Step: Record "Playbook Step ori";
        Condition: Record "Playbook Condition ori";
        Mapping: Record "Playbook Transform ori";
        ErrorText: Text;
    begin
        // Story #289 AC3 | Time: independent of Today/WorkDate | Risk: None
        Initialize();
        Seed();
        Step.Get('X289', 30);
        Step."Iterate Source Step No." := 20;
        Step."Skip If Step Failed" := 20;
        Step."Page Through Step No." := 20;
        Step.SetRequestTemplate('{"nested":[{"output":"@20.@_iter.value"}],"collect":"@collect:20","combined":"@10,20","summary":"@_steps.20.result"}');
        Step.Modify();
        Condition."Playbook Code" := 'X289';
        Condition."Step No." := 30;
        Condition."Line No." := 10000;
        Condition.Path := '20.value';
        Condition.Value := '@20.value';
        Condition.Insert();
        Mapping.Get('X289', 30, 10000);
        Mapping.Operation := Mapping.Operation::Copy;
        Mapping."Source Path" := '@20.value';
        Mapping.Modify();
        Playbook.Get('X289');
        // Persist the fixture: BC rolls the current transaction back on the expected error.
        Commit();
        asserterror Playbook.DeleteDisabledSteps();
        ErrorText := GetLastErrorText();
        Assert.IsTrue(ErrorText.Contains(Step.FieldCaption("Iterate Source Step No.")), ErrorText);
        Assert.IsTrue(ErrorText.Contains(Step.FieldCaption("Skip If Step Failed")), ErrorText);
        Assert.IsTrue(ErrorText.Contains(Step.FieldCaption("Page Through Step No.")), ErrorText);
        Assert.IsTrue(ErrorText.Contains(Condition.TableCaption()), ErrorText);
        Assert.IsTrue(ErrorText.Contains(Mapping.FieldCaption("Source Path")), ErrorText);
        Assert.IsTrue(ErrorText.Contains('nested.output'), ErrorText);
        Assert.IsTrue(ErrorText.Contains('collect'), ErrorText);
        Assert.IsTrue(ErrorText.Contains('combined'), ErrorText);
        Assert.IsTrue(ErrorText.Contains('summary'), ErrorText);
        AssertUnchanged();
        Lib.Cleanup('X289');
    end;

    /// <summary>AC3: references from steps being deleted do not block their own cleanup.</summary>
    [Test]
    procedure Scenario_AC03_DisabledReferencesAreRemoved()
    var
        Playbook: Record "Playbook ori";
        Step: Record "Playbook Step ori";
    begin
        // Story #289 AC3 | Time: independent of Today/WorkDate | Risk: None
        Initialize();
        Seed();
        Step.Get('X289', 20);
        Step."Iterate Source Step No." := 20;
        Step."Skip If Step Failed" := 20;
        Step.SetRequestTemplate('{"self":"@20.value"}');
        Step.Modify();
        Playbook.Get('X289');
        Assert.AreEqual(1, Playbook.DeleteDisabledSteps(), 'references on removed step ignored');
        Lib.Cleanup('X289');
    end;

    /// <summary>AC3: step numbers are exact; 200 and constant text do not refer to step 20.</summary>
    [Test]
    procedure Scenario_AC03_ExactNumbersAndConstants()
    var
        Playbook: Record "Playbook ori";
        Step: Record "Playbook Step ori";
        Mapping: Record "Playbook Transform ori";
    begin
        // Story #289 AC3 | Time: independent of Today/WorkDate | Risk: None
        Initialize();
        Seed();
        Step.Get('X289', 30);
        Step.Description := 'constant reference fixture';
        Step.SetRequestTemplate('{"plain":"20","other":"@200.value","null":null}');
        Step.Modify();
        Mapping.Get('X289', 30, 10000);
        Mapping."Source Path" := '@20.value';
        Mapping.Modify();
        Playbook.Get('X289');
        Assert.AreEqual(1, Playbook.DeleteDisabledSteps(), 'constant mappings and other numbers are safe');
        Lib.Cleanup('X289');
    end;

    /// <summary>AC2/3: cycles through disabled steps are refused without writes.</summary>
    [Test]
    procedure Scenario_AC02_DisabledCycleRollsBack()
    var
        Playbook: Record "Playbook ori";
    begin
        // Story #289 AC2/3 | Time: independent of Today/WorkDate | Risk: None
        Initialize();
        Seed();
        SetEdges(20, 20, 0);
        Playbook.Get('X289');
        // Persist the fixture: BC rolls the current transaction back on the expected error.
        Commit();
        asserterror Playbook.DeleteDisabledSteps();
        Assert.ExpectedError('loop');
        AssertUnchanged();
        Lib.Cleanup('X289');
    end;

    /// <summary>AC2/3: repoints that lead back through remaining success or failure edges are refused.</summary>
    [Test]
    procedure Scenario_AC02_RepointCycleRollsBack()
    var
        Playbook: Record "Playbook ori";
    begin
        // Story #289 AC2/3 | Time: independent of Today/WorkDate | Risk: None
        Initialize();
        Seed();
        SetEdges(30, 0, 10);
        Playbook.Get('X289');
        // Persist the fixture: BC rolls the current transaction back on the expected error.
        Commit();
        asserterror Playbook.DeleteDisabledSteps();
        Assert.ExpectedError('loop');
        AssertUnchanged();
        Lib.Cleanup('X289');
    end;

    /// <summary>AC2: deleting an entry chain must preserve the runner's first target.</summary>
    [Test]
    procedure Scenario_AC02_FirstDisabledChainKeepsEntry()
    var
        Playbook: Record "Playbook ori";
    begin
        // Story #289 AC2 | Time: independent of Today/WorkDate | Risk: None
        Initialize();
        Seed();
        AddStep('X289', 5, true, 10, 0);
        Playbook.Get('X289');
        Assert.AreEqual(2, Playbook.DeleteDisabledSteps(), 'entry resolves to first remaining step');
        Lib.Cleanup('X289');
    end;

    /// <summary>AC2: cleanup cannot turn a terminal disabled entry into enabled execution.</summary>
    [Test]
    procedure Scenario_AC02_ChangedEntryIsRefused()
    var
        Playbook: Record "Playbook ori";
    begin
        // Story #289 AC2 | Time: independent of Today/WorkDate | Risk: None
        Initialize();
        Seed();
        AddStep('X289', 5, true, 0, 0);
        Playbook.Get('X289');
        // Persist the fixture: BC rolls the current transaction back on the expected error.
        Commit();
        asserterror Playbook.DeleteDisabledSteps();
        Assert.ExpectedError('entry path');
        AssertUnchanged();
        Lib.Cleanup('X289');
    end;

    /// <summary>AC4: the direct table call returns zero and the action is disabled.</summary>
    [Test]
    procedure Scenario_AC04_NoDisabledStepsReturnsZero()
    var
        Playbook: Record "Playbook ori";
        Card: TestPage "Playbook Card ori";
    begin
        // Story #289 AC4 | Time: independent of Today/WorkDate | Risk: None
        Initialize();
        Lib.CreatePlaybook('X289');
        AddStep('X289', 10, false, 0, 0);
        Playbook.Get('X289');
        Assert.AreEqual(0, Playbook.DeleteDisabledSteps(), 'no confirm or message from procedure');
        Card.OpenEdit();
        Card.GoToRecord(Playbook);
        Assert.IsFalse(Card.Steps.DeleteDisabledSteps.Enabled(), 'no disabled steps disables action');
        Card.Close();
        Lib.Cleanup('X289');
    end;

    /// <summary>AC4: an empty playbook is also a no-op.</summary>
    [Test]
    procedure Scenario_AC04_EmptyPlaybookReturnsZero()
    var
        Playbook: Record "Playbook ori";
        Card: TestPage "Playbook Card ori";
    begin
        // Story #289 AC4 | Time: independent of Today/WorkDate | Risk: None
        Initialize();
        Lib.CreatePlaybook('X289');
        Playbook.Get('X289');
        Assert.AreEqual(0, Playbook.DeleteDisabledSteps(), 'empty playbook no-op');
        Card.OpenEdit();
        Card.GoToRecord(Playbook);
        Assert.IsFalse(Card.Steps.DeleteDisabledSteps.Enabled(), 'empty part disables action');
        Card.Close();
        Lib.Cleanup('X289');
    end;

    /// <summary>AC1/5/8: the real card action confirms count and numbers, deletes, reports and disables itself.</summary>
    [Test]
    [HandlerFunctions('ConfirmCleanup,RemovedMessage')]
    procedure Scenario_AC01_PageYesDeletesWholePlaybook()
    begin
        // Story #289 AC1/5/8 | Time: independent of Today/WorkDate | Risk: None
        VerifyPageAction(1033, true);
    end;

    /// <summary>AC5: No leaves the complete playbook unchanged.</summary>
    [Test]
    [HandlerFunctions('ConfirmCleanup')]
    procedure Scenario_AC05_PageNoChangesNothing()
    begin
        // Story #289 AC5 | Time: independent of Today/WorkDate | Risk: None
        VerifyPageAction(1033, false);
    end;

    /// <summary>AC8: the Icelandic card confirmation and result are translated.</summary>
    [Test]
    [HandlerFunctions('ConfirmCleanup,RemovedMessage')]
    procedure Scenario_AC08_PageActionIsIcelandic()
    begin
        // Story #289 AC8 | Time: independent of Today/WorkDate | Risk: None
        VerifyPageAction(1039, true);
    end;

    /// <summary>AC6: a viewer can read the card but cannot invoke the delete action.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC06_ViewerCannotDelete()
    var
        Playbook: Record "Playbook ori";
        Step: Record "Playbook Step ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Card: TestPage "Playbook Card ori";
    begin
        // Story #289 AC6 | Time: independent of Today/WorkDate | Risk: permission mock must be active
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetExactPermissionSet('BIFROST PlaybAdm ori');
        LowerPermissions.AddPermissionSet('LOGIN');
        Initialize();
        Seed();
        Playbook.Get('X289');
        LowerPermissions.SetExactPermissionSet('BIFROST PlaybVw ori');
        LowerPermissions.AddPermissionSet('Cleanup ReadOnly ori');
        LowerPermissions.AddPermissionSet('LOGIN');
        Assert.IsTrue(LowerPermissions.HasChangedPermissions(), 'permissions lowered');
        Assert.IsFalse(Step.WritePermission(), 'viewer has no step write permission');
        Card.OpenView();
        Card.GoToRecord(Playbook);
        Card.Steps.First();
        Assert.AreEqual('10', Card.Steps."Step No.".Value(), 'viewer can read the part before action is refused');
        asserterror Card.Steps.DeleteDisabledSteps.Invoke();
        Assert.ExpectedError('The action with ID');
        ClearLastError();
        Card.Close();
        LowerPermissions.StopLoggingNAVPermissions();
    end;

    /// <summary>AC7: the same Verify errors exist before and after an ordinary cleanup.</summary>
    [Test]
    procedure Scenario_AC07_VerifyStaysClean()
    var
        Playbook: Record "Playbook ori";
    begin
        // Story #289 AC7 | Time: independent of Today/WorkDate | Risk: None
        Initialize();
        Seed();
        AssertVerifyHasNoErrors();
        Playbook.Get('X289');
        Playbook.DeleteDisabledSteps();
        AssertVerifyHasNoErrors();
        Lib.Cleanup('X289');
    end;

    /// <summary>AC4: the procedure refuses an unbound playbook record.</summary>
    [Test]
    procedure Scenario_AC04_EmptyCodeIsRefused()
    var
        Playbook: Record "Playbook ori";
    begin
        // Story #289 AC4 | Time: independent of Today/WorkDate | Risk: None
        Initialize();
        asserterror Playbook.DeleteDisabledSteps();
        Assert.ExpectedError(Playbook.FieldCaption(Code));
    end;

    /// <summary>AC1/4: a wholly disabled playbook can become empty.</summary>
    [Test]
    procedure Scenario_AC01_AllDisabledBecomesEmpty()
    var
        Playbook: Record "Playbook ori";
        Step: Record "Playbook Step ori";
    begin
        // Story #289 AC1/4 | Time: independent of Today/WorkDate | Risk: None
        Initialize();
        Lib.CreatePlaybook('X289');
        AddStep('X289', 10, true, 20, 0);
        AddStep('X289', 20, true, 0, 0);
        Playbook.Get('X289');
        Assert.AreEqual(2, Playbook.DeleteDisabledSteps(), 'all disabled steps removed');
        Step.SetRange("Playbook Code", 'X289');
        Assert.RecordIsEmpty(Step);
        Assert.AreEqual(0, Playbook.DeleteDisabledSteps(), 'repeat call is a no-op');
        Lib.Cleanup('X289');
    end;

    /// <summary>AC7: a dangling disabled successor cannot become a new enabled Verify error.</summary>
    [Test]
    procedure Scenario_AC07_NewVerifyErrorRollsBack()
    var
        Playbook: Record "Playbook ori";
    begin
        // Story #289 AC7 | Time: independent of Today/WorkDate | Risk: transaction rollback after postflight
        Initialize();
        Seed();
        SetEdges(20, 999, 0);
        Playbook.Get('X289');
        Commit();
        asserterror Playbook.DeleteDisabledSteps();
        Assert.ExpectedError('999');
        AssertUnchanged();
        Lib.Cleanup('X289');
    end;

    /// <summary>Confirms the real action's full warning.</summary>
    [ConfirmHandler]
    procedure ConfirmCleanup(Question: Text[1024]; var Reply: Boolean)
    begin
        Assert.AreEqual(ExpectedConfirm, Question, 'count, numbers, playbook and history warning');
        Reply := ConfirmAnswer;
    end;

    /// <summary>Checks the removed-step count.</summary>
    [MessageHandler]
    procedure RemovedMessage(MessageText: Text[1024])
    begin
        Assert.AreEqual(ExpectedMessage, MessageText, 'removed count');
    end;

    local procedure VerifyPageAction(LanguageId: Integer; Answer: Boolean)
    var
        Playbook: Record "Playbook ori";
        Step: Record "Playbook Step ori";
        Card: TestPage "Playbook Card ori";
        OldLanguage: Integer;
    begin
        Initialize();
        Seed();
        AddStep('X289', 25, true, 30, 0);
        ConfirmAnswer := Answer;
        ExpectedConfirm := 'Delete 2 disabled steps (20, 25) from playbook X289? Their conditions and Transform mappings are deleted too. Run history is kept.';
        ExpectedMessage := '2 disabled steps deleted.';
        if LanguageId = 1039 then begin
            ExpectedConfirm := 'Eyða 2 óvirkum skrefum (20, 25) úr keðju X289? Skilyrðum þeirra og umbreytingarvörpunum verður einnig eytt. Keyrslusaga er varðveitt.';
            ExpectedMessage := '2 óvirkum skrefum var eytt.';
        end;
        OldLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        Playbook.Get('X289');
        Card.OpenEdit();
        Card.GoToRecord(Playbook);
        Card.Steps.First();
        Assert.IsTrue(Card.Steps.DeleteDisabledSteps.Enabled(), 'whole playbook, selected line is enabled');
        Card.Steps.DeleteDisabledSteps.Invoke();
        if Answer then begin
            Assert.IsFalse(Step.Get('X289', 20), '20 deleted');
            Assert.IsFalse(Step.Get('X289', 25), '25 deleted');
            Assert.IsFalse(Card.Steps.DeleteDisabledSteps.Enabled(), 'state refreshed after cleanup');
        end else
            AssertUnchanged();
        Card.Close();
        GlobalLanguage(OldLanguage);
        Lib.Cleanup('X289');
    end;

    local procedure Initialize()
    begin
        GlobalLanguage(1033);
        Lib.Cleanup('X289');
        Lib.Cleanup('X289OTHER');
    end;

    local procedure Seed()
    begin
        Lib.CreatePlaybook('X289');
        AddStep('X289', 10, false, 20, 20);
        AddStep('X289', 20, true, 30, 0);
        AddStep('X289', 30, false, 0, 0);
    end;

    local procedure AddStep(PlaybookCode: Code[20]; StepNo: Integer; IsDisabled: Boolean; SuccessNo: Integer; FailureNo: Integer)
    var
        Step: Record "Playbook Step ori";
        Mapping: Record "Playbook Transform ori";
    begin
        Step."Playbook Code" := PlaybookCode;
        Step."Step No." := StepNo;
        Step.Description := CopyStr('enabled ' + Format(StepNo), 1, MaxStrLen(Step.Description));
        Step."Step Kind" := Step."Step Kind"::Transform;
        Step.Disabled := IsDisabled;
        Step."Next Step No. (Success)" := SuccessNo;
        Step."Next Step No. (Failure)" := FailureNo;
        Step.Insert(true);
        Mapping."Playbook Code" := PlaybookCode;
        Mapping."Step No." := StepNo;
        Mapping."Line No." := 10000;
        Mapping."Target Path" := 'value';
        Mapping.Operation := Mapping.Operation::Constant;
        Mapping."Argument 1" := 'demo';
        Mapping.Insert(true);
    end;

    local procedure SetEdges(StepNo: Integer; SuccessNo: Integer; FailureNo: Integer)
    var
        Step: Record "Playbook Step ori";
    begin
        Step.Get('X289', StepNo);
        Step."Next Step No. (Success)" := SuccessNo;
        Step."Next Step No. (Failure)" := FailureNo;
        Step.Modify();
    end;

    local procedure AssertUnchanged()
    var
        Step: Record "Playbook Step ori";
        Mapping: Record "Playbook Transform ori";
    begin
        Assert.IsTrue(Step.Get('X289', 20), 'disabled step remains after refusal');
        Assert.IsTrue(Mapping.Get('X289', 20, 10000), 'child mapping remains after refusal');
        Step.Get('X289', 10);
        Assert.AreEqual(20, Step."Next Step No. (Success)", 'no partial success repoint');
        Assert.AreEqual(20, Step."Next Step No. (Failure)", 'no partial failure repoint');
    end;

    local procedure AssertVerifyHasNoErrors()
    var
        Verify: Codeunit "Playbook Verify ori";
        Findings: JsonArray;
    begin
        Verify.GetFindings('X289', Findings);
        Assert.AreEqual(0, Verify.CountFindings(Findings, 'error'), 'Verify has no errors');
    end;
}
