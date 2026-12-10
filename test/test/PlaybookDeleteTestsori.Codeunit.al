namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.TestLibraries.Utilities;
using System.Upgrade;

/// <summary>Issue #275: deleting a playbook cascades to its steps, conditions and Transform rows; orphans can be cleaned.</summary>
codeunit 96450 "Playbook Delete Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        AC321SavedNotification: Notification;
        AC321DeleteRows: Boolean;
        AC321NotificationSeen: Boolean;
        Assert: Codeunit "Library Assert";
        Lib: Codeunit "Playbook Test Library ori";

    /// <summary>AC01: delete with steps, conditions and transforms removes all children and leaves other playbooks alone.</summary>
    [Test]
    procedure Scenario_AC01_DeleteCascadesAndKeepsOthers()
    var
        Playbook: Record "Playbook ori";
        Step: Record "Playbook Step ori";
        Cond: Record "Playbook Condition ori";
        Transform: Record "Playbook Transform ori";
    begin
        // Story #275 AC01 | Time: independent | Risk: None
        Seed('T275A');
        Seed('T275B');
        Playbook.Get('T275A');
        Playbook.Delete(true);
        Step.SetRange("Playbook Code", 'T275A');
        Assert.RecordIsEmpty(Step);
        Cond.SetRange("Playbook Code", 'T275A');
        Assert.RecordIsEmpty(Cond);
        Transform.SetRange("Playbook Code", 'T275A');
        Assert.RecordIsEmpty(Transform);
        Step.SetRange("Playbook Code", 'T275B');
        Assert.AreEqual(2, Step.Count(), 'other playbook steps untouched');
        Cond.SetRange("Playbook Code", 'T275B');
        Assert.AreEqual(1, Cond.Count(), 'other playbook conditions untouched');
        Transform.SetRange("Playbook Code", 'T275B');
        Assert.AreEqual(1, Transform.Count(), 'other playbook transforms untouched');
        Lib.Cleanup('T275B');
    end;

    /// <summary>AC01: deleting a playbook with no children raises no error.</summary>
    [Test]
    procedure Scenario_AC01_DeleteWithoutChildren()
    var
        Playbook: Record "Playbook ori";
    begin
        Lib.CreatePlaybook('T275C');
        Playbook.Get('T275C');
        Playbook.Delete(true);
        Assert.IsFalse(Playbook.Get('T275C'), 'deleted');
    end;

    /// <summary>AC01: execution history is kept when the playbook is deleted.</summary>
    [Test]
    procedure Scenario_AC01_HistoryIsKept()
    var
        Playbook: Record "Playbook ori";
        Instance: Record "Playbook Instance ori";
        InstanceId: Guid;
    begin
        Lib.CreatePlaybook('T275H');
        Instance.Init();
        Instance.ID := CreateGuid();
        Instance."Playbook Code" := 'T275H';
        Instance.Insert();
        InstanceId := Instance.ID;
        Playbook.Get('T275H');
        Playbook.Delete(true);
        Assert.IsTrue(Instance.Get(InstanceId), 'instance history kept');
        Instance.Delete();
    end;

    /// <summary>AC02: orphan cleanup removes children without header and spares those with one.</summary>
    [Test]
    procedure Scenario_AC02_DeleteOrphanChildren()
    var
        Playbook: Record "Playbook ori";
        Step: Record "Playbook Step ori";
        Cond: Record "Playbook Condition ori";
        Transform: Record "Playbook Transform ori";
        Removed: Integer;
    begin
        // Story #275 AC02
        Seed('T275D');
        Seed('T275E');
        // simulate pre-fix orphans: remove header only
        Playbook.Get('T275D');
        Playbook.Delete(false);
        Removed := Playbook.DeleteOrphanChildren();
        // company-wide count: other orphans already in the database add to it, so only a lower bound is asserted
        Assert.IsTrue(Removed >= 4, 'at least the two orphan steps, one condition and one transform are counted');
        Cond.SetRange("Playbook Code", 'T275D');
        Assert.RecordIsEmpty(Cond);
        Transform.SetRange("Playbook Code", 'T275D');
        Assert.RecordIsEmpty(Transform);
        Step.SetRange("Playbook Code", 'T275D');
        Assert.RecordIsEmpty(Step);
        Step.SetRange("Playbook Code", 'T275E');
        Assert.AreEqual(2, Step.Count(), 'playbook with header untouched');
        Assert.AreEqual(0, Playbook.DeleteOrphanChildren(), 'second run finds nothing');
        Lib.Cleanup('T275E');
    end;

    /// <summary>Issue #321 AC1-AC9: repeats the integrity scenarios through table, import and TestPage entry points in English.</summary>
    [Test]
    [HandlerFunctions('AC321Notification,AC321Recall,AC321Confirm')]
    procedure AC321_Integrity1033()
    begin
        AC321RunInLanguage(1033);
    end;

    /// <summary>Issue #321 AC1-AC9: repeats the same integrity scenarios in Icelandic and restores the session language.</summary>
    [Test]
    [HandlerFunctions('AC321Notification,AC321Recall,AC321Confirm')]
    procedure AC321_Integrity1039()
    begin
        AC321RunInLanguage(1039);
    end;

    local procedure AC321RunInLanguage(LanguageId: Integer)
    var
        SavedLanguage: Integer;
    begin
        SavedLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        AC321OrphanWrites();
        AC321Rename();
        AC321ReferenceBoundaries();
        AC321Import(true);
        AC321Import(false);
        AC321VerifyAndCleanup();
        AC321UpgradeCleanup();
        AC321EmptyParts();
        AC321SavedRows(false);
        AC321SavedRows(true);
        GlobalLanguage(SavedLanguage);
    end;

    local procedure AC321OrphanWrites()
    var
        Condition: Record "Playbook Condition ori";
        Transform: Record "Playbook Transform ori";
        Step: Record "Playbook Step ori";
    begin
        // Story #321 AC1 | Time: independent | Risk: None
        Lib.CreatePlaybook('X321WRITE');
        Condition."Playbook Code" := 'X321WRITE';
        Condition."Step No." := 40;
        Condition."Line No." := 10000;
        Commit();
        asserterror Condition.Validate("Step No.", 40);
        Assert.ExpectedError('40');
        asserterror Condition.Insert(true);
        Assert.ExpectedError('40');
        asserterror Condition.Insert(false);
        Assert.ExpectedError('40');
        Transform."Playbook Code" := 'X321WRITE';
        Transform."Step No." := 40;
        Transform."Line No." := 10000;
        asserterror Transform.Insert(true);
        Assert.ExpectedError('40');
        asserterror Transform.Insert(false);
        Assert.ExpectedError('40');
        Lib.AddStep('X321WRITE', 40, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.Report.Run", '{}', 0, '', 0);
        Condition.Insert(true);
        Transform.Insert(true);
        Commit();
        asserterror Condition.Rename('X321WRITE', 50, Condition."Condition Type", Condition."Group No.", Condition."Line No.");
        Assert.ExpectedError('50');
        // Delete without triggers represents persisted legacy data from before the fix.
        Step.Get('X321WRITE', 40);
        Step.Delete(false);
        Commit();
        Condition.Get('X321WRITE', 40, Condition."Condition Type", Condition."Group No.", 10000);
        Condition.Description := 'X321';
        asserterror Condition.Modify(true);
        Assert.ExpectedError('40');
        Transform.Get('X321WRITE', 40, 10000);
        Transform."Source Path" := 'X321';
        asserterror Transform.Modify(false);
        Assert.ExpectedError('40');
        Lib.Cleanup('X321WRITE');
    end;

    local procedure AC321Rename()
    var
        Step: Record "Playbook Step ori";
        OtherStep: Record "Playbook Step ori";
        Condition: Record "Playbook Condition ori";
        Transform: Record "Playbook Transform ori";
    begin
        // Story #321 AC3 | Time: independent | Risk: None
        Seed('X321RENAME');
        OtherStep.Get('X321RENAME', 20);
        OtherStep."Next Step No. (Success)" := 10;
        OtherStep."Next Step No. (Failure)" := 10;
        OtherStep."Iterate Source Step No." := 10;
        OtherStep."Skip If Step Failed" := 10;
        OtherStep."Page Through Step No." := 10;
        OtherStep."Iterate Array Path" := '@10.data';
        OtherStep."Result Log Paths" := '10.data|100.data';
        OtherStep."Summary Paths" := '@_steps.10.result';
        OtherStep.SetRequestTemplate('{"a":"@10.data","b":"@100.data","n":10,"c":"@collect:10","@10":"literal key"}');
        OtherStep.Modify(true);
        Condition.SetRange("Playbook Code", 'X321RENAME');
        Condition.FindFirst();
        Condition.Path := '@10.data';
        Condition.Modify(true);
        Transform.Get('X321RENAME', 10, 10000);
        Transform."Source Path" := '@10.data';
        Transform.Modify(true);
        Step.Get('X321RENAME', 10);
        Step.Rename('X321RENAME', 40);
        Assert.IsFalse(Step.Get('X321RENAME', 10), 'Old step key no longer exists');
        Transform.Get('X321RENAME', 40, 10000);
        Assert.AreEqual('@40.data', Transform."Source Path", 'Transform path repointed');
        Condition.SetRange("Step No.", 40);
        Assert.IsTrue(Condition.FindFirst(), 'Condition moved');
        Assert.AreEqual('@40.data', Condition.Path, 'Condition path repointed');
        OtherStep.Get('X321RENAME', 20);
        Assert.AreEqual(40, OtherStep."Next Step No. (Success)", 'Success reference');
        Assert.AreEqual(40, OtherStep."Next Step No. (Failure)", 'Failure reference');
        Assert.AreEqual(40, OtherStep."Iterate Source Step No.", 'Iteration reference');
        Assert.AreEqual(40, OtherStep."Skip If Step Failed", 'Skip reference');
        Assert.AreEqual(40, OtherStep."Page Through Step No.", 'Paging reference');
        Assert.AreEqual('@40.data', OtherStep."Iterate Array Path", 'Array path');
        Assert.AreEqual('40.data|100.data', OtherStep."Result Log Paths", 'Result paths, longer step unchanged');
        Assert.AreEqual('@_steps.40.result', OtherStep."Summary Paths", 'Summary path');
        Assert.AreEqual('{"a":"@40.data","b":"@100.data","n":10,"c":"@collect:40","@10":"literal key"}', OtherStep.GetRequestTemplate(), 'Only reference tokens changed');
        Commit();
        Step.Get('X321RENAME', 40);
        asserterror Step.Rename('X321RENAME', 20);
        Assert.IsTrue(Step.Get('X321RENAME', 40), 'Collision keeps source step');
        Transform.Get('X321RENAME', 40, 10000);
        Lib.Cleanup('X321RENAME');
    end;

    local procedure AC321ReferenceBoundaries()
    var
        Integrity: Codeunit "Playbook Integrity ori";
    begin
        // Story #321 AC3 | Time: independent | Risk: None
        Assert.AreEqual('@40 @100 @1', Integrity.Repoint('@10 @100 @1', 10, 40, false), 'Whole step numbers only');
        Assert.AreEqual('', Integrity.Repoint('', 10, 40, false), 'Empty text');
        Assert.AreEqual('@10,40,200', Integrity.Repoint('@10,20,200', 20, 40, false), 'Combined response references');
        Assert.AreEqual('@10suffix', Integrity.Repoint('@10suffix', 10, 40, false), 'A literal suffix is not a numeric step reference');
        Assert.AreEqual('10', Integrity.Repoint('10', 10, 40, false), 'Literal number');
        Assert.AreEqual('@_excluded._steps.40.data', Integrity.Repoint('@_excluded._steps.10.data', 10, 40, false), 'Excluded step reference');
    end;

    local procedure AC321Import(Valid: Boolean)
    var
        Playbook: Record "Playbook ori";
        Step: Record "Playbook Step ori";
        Condition: Record "Playbook Condition ori";
        Transform: Record "Playbook Transform ori";
        Exporter: Codeunit "Table JSON Export ori";
        Importer: Codeunit "Table JSON Import ori";
        Envelope: JsonObject;
        Result: JsonObject;
        Tables: JsonArray;
        Reversed: JsonArray;
        TableFile: JsonObject;
        Token: JsonToken;
        TableNo: JsonToken;
        ImportedSteps: JsonArray;
        StepRows: JsonToken;
        KeptStep: JsonToken;
        Index: Integer;
    begin
        // Story #321 AC2/AC4 | Time: independent | Risk: None
        Seed('X321IMPORT');
        Envelope := Exporter.ExportPlaybook('X321IMPORT');
        Envelope.Get('tables', Token);
        Tables := Token.AsArray();
        // Put child tables before their parents: import must use dependency order, not file order.
        for Index := Tables.Count() - 1 downto 0 do begin
            Tables.Get(Index, Token);
            TableFile := Token.AsObject();
            TableFile.Get('tableNo', TableNo);
            if not Valid and (TableNo.AsValue().AsInteger() = Database::"Playbook Step ori") then begin
                TableFile.Get('rows', StepRows);
                StepRows.AsArray().Get(1, KeptStep);
                ImportedSteps.Add(KeptStep);
                TableFile.Replace('rows', ImportedSteps);
            end;
            Reversed.Add(TableFile);
        end;
        Envelope.Replace('tables', Reversed);
        Lib.Cleanup('X321IMPORT');
        Commit();
        if Valid then begin
            Result := Importer.ImportPlaybookFromUI(Envelope);
            Assert.IsTrue(Step.Get('X321IMPORT', 10), 'Parent imported before children');
            Condition.SetRange("Playbook Code", 'X321IMPORT');
            Assert.AreEqual(1, Condition.Count(), 'Condition imported');
            Transform.Get('X321IMPORT', 10, 10000);
        end else begin
            asserterror Importer.ImportPlaybookFromUI(Envelope);
            Assert.ExpectedError('10');
            Assert.IsFalse(Playbook.Get('X321IMPORT'), 'Failed import rolls back its header');
            Assert.IsFalse(Step.Get('X321IMPORT', 20), 'Failed import rolls back a previously imported step');
            Condition.SetRange("Playbook Code", 'X321IMPORT');
            Assert.RecordIsEmpty(Condition);
            Transform.SetRange("Playbook Code", 'X321IMPORT');
            Assert.RecordIsEmpty(Transform);
        end;
        Lib.Cleanup('X321IMPORT');
    end;

    local procedure AC321VerifyAndCleanup()
    var
        Step: Record "Playbook Step ori";
        Transform: Record "Playbook Transform ori";
        Verify: Codeunit "Playbook Verify ori";
        Integrity: Codeunit "Playbook Integrity ori";
        Findings: JsonArray;
        Finding: JsonToken;
        Code: JsonToken;
        Count: JsonToken;
        Found: Boolean;
        Card: TestPage "Playbook Card ori";
    begin
        // Story #321 AC5/AC6 | Time: independent | Risk: None
        Seed('X321CLEAN');
        Seed('X321KEEP');
        Step.Get('X321CLEAN', 10);
        Step.Delete(false);
        Verify.GetFindings('X321CLEAN', Findings);
        foreach Finding in Findings do
            if Finding.AsObject().Get('code', Code) then
                if Code.AsValue().AsText() = 'OrphanStepRows' then begin
                    Finding.AsObject().Get('conditionsCount', Count);
                    Assert.AreEqual(1, Count.AsValue().AsInteger(), 'One condition reported');
                    Finding.AsObject().Get('transformsCount', Count);
                    Assert.AreEqual(1, Count.AsValue().AsInteger(), 'One transform reported');
                    Found := true;
                end;
        Assert.IsTrue(Found, 'Verify reports missing step group');
        Card.OpenEdit();
        Card.GoToKey('X321CLEAN');
        Card.RemoveOrphanedRows.Invoke();
        Card.Close();
        Assert.AreEqual(0, Integrity.RemoveOrphans('X321CLEAN'), 'Cleanup is idempotent');
        Transform.Get('X321KEEP', 10, 10000);
        Lib.Cleanup('X321CLEAN');
        Lib.Cleanup('X321KEEP');
    end;

    local procedure AC321UpgradeCleanup()
    var
        Step: Record "Playbook Step ori";
        Transform: Record "Playbook Transform ori";
        Instance: Record "Playbook Instance ori";
        Upgrade: Codeunit "App Upgrade ori";
        UpgradeTag: Codeunit "Upgrade Tag";
        TagRef: RecordRef;
        TagField: FieldRef;
        InstanceId: Guid;
    begin
        // Story #321 AC5 | Time: independent | Risk: None. Remove only this story's tag in the isolated test company.
        TagRef.Open(9999);
        TagField := TagRef.Field(1);
        TagField.SetRange('ORI-321-OrphanStepRows-20261210');
        TagField := TagRef.Field(3);
        TagField.SetRange(CompanyName());
        TagRef.DeleteAll();
        TagRef.Close();
        Seed('X321UPGRADE');
        Instance.ID := CreateGuid();
        InstanceId := Instance.ID;
        Instance."Playbook Code" := 'X321UPGRADE';
        Instance.Insert();
        Step.Get('X321UPGRADE', 10);
        Step.Delete(false);
        Upgrade.RemoveOrphanStepRows();
        Assert.IsTrue(UpgradeTag.HasUpgradeTag('ORI-321-OrphanStepRows-20261210'), 'Upgrade stamped once per company');
        Transform.SetRange("Playbook Code", 'X321UPGRADE');
        Assert.RecordIsEmpty(Transform);
        Assert.IsTrue(Instance.Get(InstanceId), 'Cleanup preserves execution history');
        Upgrade.RemoveOrphanStepRows();
        Lib.Cleanup('X321UPGRADE');
    end;

    local procedure AC321EmptyParts()
    var
        Card: TestPage "Playbook Card ori";
    begin
        // Story #321 AC7 | Time: independent | Risk: None
        Lib.CreatePlaybook('X321EMPTY');
        Card.OpenEdit();
        Card.GoToKey('X321EMPTY');
        Card.Steps.New();
        Card.Steps."Step No.".SetValue(40);
        Assert.IsFalse(Card.Conditions.First(), 'Unsaved step shows no conditions');
        Assert.IsFalse(Card.Transforms.First(), 'Unsaved step shows no transforms');
        Card.Close();
        Lib.Cleanup('X321EMPTY');
    end;

    local procedure AC321SavedRows(DeleteRows: Boolean)
    var
        Step: Record "Playbook Step ori";
        Integrity: Codeunit "Playbook Integrity ori";
        Card: TestPage "Playbook Card ori";
        Conditions: Integer;
        Transforms: Integer;
        NewCondition: Record "Playbook Condition ori";
    begin
        // Story #321 AC7/AC8 | Time: independent | Risk: None
        Seed('X321NOTICE');
        Step.Get('X321NOTICE', 10);
        Step.Delete(false);
        AC321DeleteRows := DeleteRows;
        AC321NotificationSeen := false;
        Card.OpenEdit();
        Card.GoToKey('X321NOTICE');
        Card.Steps.New();
        Card.Steps."Step No.".SetValue(10);
        Assert.IsFalse(Card.Conditions.First(), 'Legacy conditions hidden before insert');
        Assert.IsFalse(Card.Transforms.First(), 'Legacy transforms hidden before insert');
        Card.Steps.Description.SetValue('X321 saved step');
        Card.Steps.Next();
        Card.Close();
        Assert.IsTrue(AC321NotificationSeen, 'Real page insertion sends notification');
        Assert.IsTrue(Step.Get('X321NOTICE', 10), 'Step saved');
        NewCondition.Init();
        NewCondition."Playbook Code" := 'X321NOTICE';
        NewCondition."Step No." := 10;
        NewCondition."Line No." := 30000;
        NewCondition.Insert(true);
        // A client clicks the saved notification after the page has completed its insert.
        if DeleteRows then
            Integrity.DeleteSavedRows(AC321SavedNotification)
        else
            Integrity.AttachSavedRows(AC321SavedNotification);
        Integrity.CountChildren('X321NOTICE', 10, Conditions, Transforms);
        if DeleteRows then
            Assert.AreEqual(1, Conditions + Transforms, 'Delete removes the notified rows and preserves a condition added later')
        else
            Assert.AreEqual(3, Conditions + Transforms, 'Attach action retains both kinds and the new condition');
        Lib.Cleanup('X321NOTICE');
    end;

    /// <summary>Captures the real step notification for its attach and delete callbacks without accepting unrelated notifications.</summary>
    [SendNotificationHandler]
    procedure AC321Notification(var SavedRows: Notification): Boolean
    begin
        Assert.AreEqual('bba0be2e-b8ee-4454-abed-b047ae81b321', LowerCase(Format(SavedRows.Id, 0, 4)), 'Only the legacy saved-rows notification');
        Assert.AreEqual('X321NOTICE', SavedRows.GetData('playbookCode'), 'Notification names selected playbook');
        Assert.AreEqual('10', SavedRows.GetData('stepNo'), 'Notification names selected step');
        AC321SavedNotification := SavedRows;
        AC321NotificationSeen := true;
        exit(false);
    end;

    /// <summary>Consumes the recall after the selected notification action.</summary>
    [RecallNotificationHandler]
    procedure AC321Recall(var SavedRows: Notification): Boolean
    begin
        exit(true);
    end;

    /// <summary>Confirms only the explicit cleanup action exercised through the card.</summary>
    [ConfirmHandler]
    procedure AC321Confirm(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := true;
    end;

    local procedure Seed(PlaybookCode: Code[20])
    var
        Cond: Record "Playbook Condition ori";
        Transform: Record "Playbook Transform ori";
    begin
        Lib.CreatePlaybook(PlaybookCode);
        Lib.AddStep(PlaybookCode, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.Report.Run", '{}', 0, '', 0);
        Lib.AddStep(PlaybookCode, 20, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.Report.Run", '{}', 0, '', 0);
        Cond.Init();
        Cond."Playbook Code" := PlaybookCode;
        Cond."Step No." := 10;
        Cond."Line No." := 10000;
        Cond.Insert();
        Transform.Init();
        Transform."Playbook Code" := PlaybookCode;
        Transform."Step No." := 10;
        Transform."Line No." := 10000;
        Transform.Insert();
    end;
}
