namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost.Orchestrator;
using System.Diagnostics;
using System.IO;
using System.TestLibraries.Utilities;
using System.Threading;
using System.Upgrade;
using System.Reflection;

/// <summary>
/// #262 Data Copy (port of Tools for Power Users): field auto-fill and auto-match, Copy Table Data through Foundation's
/// guarded Data.Records.Set (parent and child mapping, filter, data template, Swap Amount Sign, insert, modify only on
/// change, no change), the guard refusal, and the job-queue copy of one or all non-manual mappings.
/// </summary>
codeunit 96476 "Data Copy Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";

    /// <summary>AC05: setting the tables creates one line per normal field and matches the destination by number and type.</summary>
    [Test]
    procedure AC05_SelectAllFieldsAutoFillsAndMatches()
    var
        Mapping: Record "Copy Table Mapping ori";
        FieldMapping: Record "Copy Field Rule ori";
        TableField: Record Field;
        FieldNo: Integer;
    begin
        ResetFixtures();
        // [GIVEN] A mapping between two tables with the same field numbers and types
        CreateMapping(Mapping, Database::"Test Copy Parent ori", Database::"Test Copy Child ori", 0, false);
        // [THEN] Every normal source field has a line, matched to the same destination field
        FieldMapping.SetRange("Mapping ID", Mapping.ID);
        Assert.AreEqual(3, FieldMapping.Count(), 'One line per normal, enabled source field');
        for FieldNo := 1 to 3 do begin
            FieldMapping.Get(Mapping.ID, FieldNo);
            Assert.AreEqual(FieldNo, FieldMapping."Destination Field ID", 'Matched by number and compatible type');
        end;
        FieldMapping.Get(Mapping.ID, 1);
        TableField.Get(Mapping."Destination Table ID", FieldMapping."Destination Field ID");
        Assert.IsTrue(TableField.IsPartOfPrimaryKey, 'Code is the destination primary key');
        DeleteMapping(Mapping);
    end;

    /// <summary>AC05 edge: a destination field with the same number but an incompatible type is not matched.</summary>
    [Test]
    procedure AC05_IncompatibleTypeIsNotMatched()
    var
        Mapping: Record "Copy Table Mapping ori";
        FieldMapping: Record "Copy Field Rule ori";
    begin
        ResetFixtures();
        // [GIVEN] Destination fields 1..3 are Guid/Code[20]/Code[20], source fields are Code[20]/Text[100]/Decimal
        CreateMapping(Mapping, Database::"Test Copy Parent ori", Database::"Test Copy Author Target ori", 0, false);
        // [THEN] No destination field is matched
        FieldMapping.SetRange("Mapping ID", Mapping.ID);
        Assert.IsTrue(FieldMapping.IsEmpty(), 'Incompatible pairs create no rules');
        DeleteMapping(Mapping);
    end;

    /// <summary>AC05 invalid input: a mapping cannot be its own parent.</summary>
    [Test]
    procedure AC05_ParentEqualToSourceIsRefused()
    var
        Mapping: Record "Copy Table Mapping ori";
    begin
        ResetFixtures();
        CreateMapping(Mapping, Database::"Test Copy Parent ori", Database::"Test Copy Child ori", 0, false);
        asserterror Mapping.Validate("Parent Source Table ID", Database::"Test Copy Parent ori");
        Assert.ExpectedError('can not be the same table Id');
        DeleteMapping(Mapping);
    end;

    /// <summary>AC03: parent and child mapping with filter, data template and Swap Amount Sign; insert, then modify only on change.</summary>
    [Test]
    procedure AC03_ParentChildCopyInsertModifyNoChange()
    var
        ParentMapping: Record "Copy Table Mapping ori";
        ChildMapping: Record "Copy Table Mapping ori";
        Parent: Record "Test Copy Parent ori";
        Child: Record "Test Copy Child ori";
        Outside: Record "Test Copy Parent ori";
        TemplateCode: Code[10];
        RuleCode: Code[20];
        Prefix: Code[10];
        ModificationsBefore: Integer;
        UntouchedBefore: Integer;
        RowNo: Integer;
        SavedLanguage: Integer;
    begin
        ResetFixtures();
        SavedLanguage := GlobalLanguage();
        GlobalLanguage(1039);
        // [GIVEN] Change-log coverage for both owned scratch tables; the production write guard stays on
        AddCoverage(Database::"Test Copy Parent ori");
        AddCoverage(Database::"Test Copy Child ori");
        Prefix := NewPrefix();
        for RowNo := 1 to 3 do
            InsertParent(Prefix + Format(RowNo, 0, 9), 'Source', 100 * RowNo);
        InsertParent('Y' + Prefix, 'Outside the filter', 1);
        TemplateCode := CreateTemplate(Database::"Test Copy Child ori", 2, 'TPL');
        RuleCode := CreateSwapRule();

        // [GIVEN] Parent mapping Parent -> Child: filter, template for Description, Swap Amount Sign on Amount
        CreateMapping(ParentMapping, Database::"Test Copy Parent ori", Database::"Test Copy Child ori", 0, false);
        SetPrefixFilter(ParentMapping, Prefix);
        ParentMapping."Data Template Code" := TemplateCode;
        ParentMapping.Modify(true);
        ClearDestination(ParentMapping, 2);
        SetRule(ParentMapping, 3, RuleCode);
        // [GIVEN] Child mapping Child -> Parent copies the Description back (Amount not mapped)
        CreateMapping(ChildMapping, Database::"Test Copy Child ori", Database::"Test Copy Parent ori", Database::"Test Copy Parent ori", false);
        SetPrefixFilter(ChildMapping, Prefix);
        ClearDestination(ChildMapping, 3);
        ParentMapping.Find();
        ChildMapping.Find();
        Assert.AreEqual(1, ChildMapping.Indentation, 'The child mapping is indented under its parent');
        Assert.AreEqual('Strong', ParentMapping.GetStyleText(), 'The root mapping is shown in bold');
        Commit();

        // [WHEN] The non-manual mappings are copied (parents before children)
        RunCopyTask();

        // [THEN] Insert: template value and swapped sign; the filter kept the outside row out
        for RowNo := 1 to 3 do begin
            Assert.IsTrue(Child.Get(Prefix + Format(RowNo, 0, 9)), 'Inserted through Data.Records.Set');
            Assert.AreEqual('TPL', Child.Description, 'Data template applied on insert');
            Assert.AreEqual(-100 * RowNo, Child.Amount, 'Swap Amount Sign applied');
            Parent.Get(Prefix + Format(RowNo, 0, 9));
            Assert.AreEqual('TPL', Parent.Description, 'Child mapping modified the changed Description');
            Assert.AreEqual(100 * RowNo, Parent.Amount, 'Unmapped Amount untouched by the child mapping');
        end;
        Assert.IsFalse(Child.Get('Y' + Prefix), 'Source filter excludes the outside row');
        Outside.Get('Y' + Prefix);
        ParentMapping.Find();
        ChildMapping.Find();
        Assert.AreNotEqual(0DT, ParentMapping."Last Copy Time", 'Parent Last Copy Time stamped');
        Assert.AreNotEqual(0DT, ChildMapping."Last Copy Time", 'Child Last Copy Time stamped');

        // [WHEN] Copied again without source changes
        ModificationsBefore := CountModifications(Prefix + '1');
        UntouchedBefore := CountModifications(Prefix + '2');
        ParentMapping.CopyTableData(true);
        // [THEN] No change: nothing is written (the change log records every guarded modification)
        Assert.AreEqual(ModificationsBefore, CountModifications(Prefix + '1'), 'No change: no write');
        Parent.Get(Prefix + '1');
        Parent.Amount := 555;
        Parent.Modify(true);
        Commit();

        // [WHEN] One source amount changed
        ParentMapping.CopyTableData(true);

        // [THEN] Only the changed record is modified
        Child.Get(Prefix + '1');
        Assert.AreEqual(-555, Child.Amount, 'Modified value copied with swapped sign');
        Assert.IsTrue(CountModifications(Prefix + '1') > ModificationsBefore, 'Changed record written through the guarded path');
        Assert.AreEqual('TPL', Child.Description, 'Template is not re-applied on modify');
        Assert.AreEqual(UntouchedBefore, CountModifications(Prefix + '2'), 'Unchanged record not written');

        DeleteMapping(ChildMapping);
        DeleteMapping(ParentMapping);
        CleanupRows(Prefix);
        DeleteTemplate(TemplateCode);
        DeleteRule(RuleCode);
        RemoveCoverage(Database::"Test Copy Parent ori");
        RemoveCoverage(Database::"Test Copy Child ori");
        GlobalLanguage(SavedLanguage);
        Commit();
    end;

    /// <summary>AC04: a copy into a destination the change log write guard does not cover is refused by Foundation; nothing is written.</summary>
    [Test]
    procedure AC04_GuardedDestinationIsRefused()
    var
        Mapping: Record "Copy Table Mapping ori";
        Parent: Record "Test Copy Parent ori";
        Child: Record "Test Copy Child ori";
        Coverage: Record "Change Log Setup (Table)";
        Prefix: Code[10];
    begin
        ResetFixtures();
        // [GIVEN] The destination table has no change-log coverage; the production guard is on
        Assert.IsFalse(Coverage.Get(Database::"Test Copy Parent ori"), 'Negative fixture destination has no coverage');
        Prefix := NewPrefix();
        Child.Init();
        Child.Code := Prefix + '1';
        Child.Description := 'Must not be copied';
        Child.Insert(true);
        CreateMapping(Mapping, Database::"Test Copy Child ori", Database::"Test Copy Parent ori", 0, true);
        SetPrefixFilter(Mapping, Prefix);
        Commit();

        // [WHEN] Copy Table Data runs
        asserterror Mapping.CopyTableData(true);

        // [THEN] Foundation's own refusal stops the copy and the destination stays empty
        Assert.ExpectedError('BlockedByWriteGuard');
        Assert.IsFalse(Parent.Get(Prefix + '1'), 'Refused destination remains absent');
        Mapping.Find();
        Assert.AreEqual(0DT, Mapping."Last Copy Time", 'A refused copy is not stamped');
        DeleteMapping(Mapping);
        Child.Get(Prefix + '1');
        Child.Delete(true);
        Commit();
    end;

    /// <summary>AC06: the job queue copies the mapping in Record ID to Process, or every non-manual mapping.</summary>
    [Test]
    procedure AC06_JobQueueCopiesOneOrAllNonManual()
    var
        ManualMapping: Record "Copy Table Mapping ori";
        Child: Record "Test Copy Child ori";
        JobQueueEntry: Record "Job Queue Entry";
        Prefix: Code[10];
    begin
        ResetFixtures();
        // [GIVEN] One manual mapping Parent -> Child with coverage
        AddCoverage(Database::"Test Copy Child ori");
        Prefix := NewPrefix();
        InsertParent(Prefix + '1', 'Job', 7);
        CreateMapping(ManualMapping, Database::"Test Copy Parent ori", Database::"Test Copy Child ori", 0, true);
        SetPrefixFilter(ManualMapping, Prefix);
        Commit();

        // [WHEN] The job runs for all mappings
        JobQueueEntry.Init();
        Codeunit.Run(Codeunit::"Copy Table Job Queue ori", JobQueueEntry);
        // [THEN] The manual mapping is skipped
        Assert.IsFalse(Child.Get(Prefix + '1'), 'Manual Copy mappings are not part of the all-mappings job');

        // [WHEN] The job runs for that one mapping
        JobQueueEntry."Record ID to Process" := ManualMapping.RecordId();
        Codeunit.Run(Codeunit::"Copy Table Job Queue ori", JobQueueEntry);
        // [THEN] It is copied
        Assert.IsTrue(Child.Get(Prefix + '1'), 'The job copies the mapping in Record ID to Process');
        Assert.AreEqual(7, Child.Amount, 'Mapped value copied');

        DeleteMapping(ManualMapping);
        CleanupRows(Prefix);
        RemoveCoverage(Database::"Test Copy Child ori");
        Commit();
    end;

    /// <summary>Swap Amount Sign negates invariant and local amounts and keeps text that is not a number.</summary>
    [Test]
    procedure SwapAmountSignTransformsText()
    var
        TransformationRule: Record "Transformation Rule";
        RuleCode: Code[20];
    begin
        RuleCode := CreateSwapRule();
        TransformationRule.Get(RuleCode);
        Assert.AreEqual('-12.5', TransformationRule.TransformText('12.5'), 'Positive becomes negative');
        Assert.AreEqual('100', TransformationRule.TransformText('-100'), 'Negative becomes positive');
        Assert.AreEqual('abc', TransformationRule.TransformText('abc'), 'Not a number is kept');
        Assert.AreEqual('', TransformationRule.TransformText(''), 'Empty stays empty');
        DeleteRule(RuleCode);
    end;

    /// <summary>#301 AC2/AC3: upgrade preserves existing page rules; retained legacy rows have no effect on inserts or updates.</summary>
    [Test]
    procedure AC301_UpgradePreservesPageCopyRules()
    var
        Mapping: Record "Copy Table Mapping ori";
        Rule: Record "Copy Field Rule ori";
        Legacy: Record "Copy Field Mapping ori";
        Child: Record "Test Copy Child ori";
        Upgrade: Codeunit "App Upgrade ori";
        SavedTag: RecordRef;
        Fields: TestPage "Copy Fields Mapping ori";
        Prefix: Code[10];
    begin
        // Story #301 AC2 | Time: none | Risk: owned scratch rows and Foundation write guards.
        ResetFixtures();
        SaveAndRemoveFieldRulesTag(SavedTag);
        AddCoverage(Database::"Test Copy Child ori");
        Prefix := NewPrefix();
        InsertParent(Prefix + '1', 'Source', 10);
        CreateMapping(Mapping, Database::"Test Copy Parent ori", Database::"Test Copy Child ori", 0, true);
        SetPrefixFilter(Mapping, Prefix);
        Rule.Get(Mapping.ID, 2);
        Fields.OpenEdit();
        Fields.GoToRecord(Rule);
        Fields.Transform.SetValue('Constant');
        Fields."Source Field ID".SetValue(0);
        Fields."Argument 1".SetValue('X301-CONSTANT');
        Fields.Close();
        Legacy.Init();
        Legacy."Copy Table Mapping ID" := Mapping.ID;
        Legacy."Source Field ID" := 3;
        Legacy."Destination Field ID" := 2;
        Legacy.Insert(false);
        Upgrade.ConvertLegacyFieldMappings();
        Rule.Get(Mapping.ID, 2);
        Assert.AreEqual(Rule.Transform::Constant, Rule.Transform, 'Upgrade preserves existing page-authored rules');
        Commit();
        Mapping.Find();
        Mapping.CopyTableData(true);
        Child.Get(Prefix + '1');
        Assert.AreEqual('X301-CONSTANT', Child.Description, 'Insert uses page constant, ignoring legacy row');
        Rule.Get(Mapping.ID, 2);
        Fields.OpenEdit();
        Fields.GoToRecord(Rule);
        Fields."Argument 1".SetValue('X301-UPDATED');
        Fields.Close();
        Commit();
        Mapping.Find();
        Mapping.CopyTableData(true);
        Child.Get(Prefix + '1');
        Assert.AreEqual('X301-UPDATED', Child.Description, 'Existing row uses changed page constant');
        RestoreFieldRulesTag(SavedTag);
        DeleteMapping(Mapping);
        CleanupRows(Prefix);
        RemoveCoverage(Database::"Test Copy Child ori");
        Commit();
    end;

    /// <summary>#301 AC2: a missing value-map entry with SkipRow writes neither a new nor an existing row.</summary>
    [Test]
    procedure AC301_SkipRowLeavesRowsUnchanged()
    var
        Mapping: Record "Copy Table Mapping ori";
        Rule: Record "Copy Field Rule ori";
        ValueMap: Record "Copy Value Map ori";
        Child: Record "Test Copy Child ori";
        Engine: Codeunit "Internal Copy Table ori";
        Progress: Codeunit "Copy Table Progress Dialog ori";
        Prefix: Code[10];
        Inserted: Integer;
        Modified: Integer;
        Unchanged: Integer;
    begin
        // Story #301 AC2 | Time: none | Risk: no real data or provider calls.
        ResetFixtures();
        AddCoverage(Database::"Test Copy Child ori");
        Prefix := NewPrefix();
        InsertParent(Prefix + '1', 'Unmapped', 10);
        InsertParent(Prefix + '2', 'Unmapped', 20);
        Child.Init();
        Child.Code := Prefix + '2';
        Child.Description := 'Keep';
        Child.Amount := 99;
        Child.Insert(true);
        CreateMapping(Mapping, Database::"Test Copy Parent ori", Database::"Test Copy Child ori", 0, true);
        SetPrefixFilter(Mapping, Prefix);
        ValueMap.Init();
        ValueMap."Mapping ID" := Mapping.ID;
        ValueMap.Code := 'X301-SKIP';
        ValueMap."Default Behaviour" := ValueMap."Default Behaviour"::SkipRow;
        ValueMap.Insert(true);
        Rule.Get(Mapping.ID, 2);
        Rule.Transform := Rule.Transform::ValueMap;
        Rule."Value Map Code" := ValueMap.Code;
        Rule.Modify(true);
        Commit();
        Mapping.Find();
        Engine.TransferTableData(Mapping, Progress, false);
        Engine.GetLastCounts(Inserted, Modified, Unchanged);
        Assert.AreEqual(0, Inserted, 'Skipped new row not inserted');
        Assert.AreEqual(0, Modified, 'Skipped existing row not modified');
        Assert.AreEqual(2, Unchanged, 'Every skipped row counted unchanged once');
        Assert.IsFalse(Child.Get(Prefix + '1'), 'No new row');
        Child.Get(Prefix + '2');
        Assert.AreEqual('Keep', Child.Description, 'Existing value unchanged');
        Assert.AreEqual(99, Child.Amount, 'Other mapped field unchanged');
        DeleteMapping(Mapping);
        CleanupRows(Prefix);
        RemoveCoverage(Database::"Test Copy Child ori");
        Commit();
    end;

    /// <summary>#301 AC2/9: unsupported keys and invalid converted rules fail with metadata-only InvalidRule.</summary>
    [Test]
    procedure AC301_InvalidRuleNeverCopiesValue()
    var
        Mapping: Record "Copy Table Mapping ori";
        Rule: Record "Copy Field Rule ori";
        Child: Record "Test Copy Child ori";
        Prefix: Code[10];
    begin
        // Story #301 AC2/9 | Time: none | Risk: error text must not reveal fixture value.
        ResetFixtures();
        AddCoverage(Database::"Test Copy Child ori");
        Prefix := NewPrefix();
        InsertParent(Prefix + '1', 'X301-PRIVATE-VALUE', 10);
        CreateMapping(Mapping, Database::"Test Copy Parent ori", Database::"Test Copy Child ori", 0, true);
        SetPrefixFilter(Mapping, Prefix);
        Rule.Get(Mapping.ID, 3);
        Rule.Transform := Rule.Transform::AutoIncrement;
        Rule."Source Field ID" := 0;
        // Seed an invalid converted rule without triggers so the run-time refusal is exercised.
        Rule.Modify(false);
        Commit();
        Mapping.Find();
        asserterror Mapping.CopyTableData(true);
        Assert.ExpectedError('InvalidRule');
        Assert.IsFalse(GetLastErrorText().Contains('X301-PRIVATE-VALUE'), 'No source value in error');
        Rule.Get(Mapping.ID, 3);
        Rule.Transform := Rule.Transform::Copy;
        Rule."Source Field ID" := 2;
        Rule.Modify(false);
        Commit();
        Mapping.Find();
        asserterror Mapping.CopyTableData(true);
        Assert.ExpectedError('InvalidRule');
        Assert.IsFalse(GetLastErrorText().Contains('X301-PRIVATE-VALUE'), 'Invalid converted line contains no value');
        Assert.IsFalse(Child.Get(Prefix + '1'), 'Neither failure creates a destination');
        Rule.Get(Mapping.ID, 3);
        Rule.Delete(true);
        DeleteMapping(Mapping);
        CleanupRows(Prefix);
        RemoveCoverage(Database::"Test Copy Child ori");
        Commit();
    end;

    /// <summary>#301 AC3: conversion is idempotent and preserves header ownership/version, including under a foreign caller.</summary>
    [Test]
    procedure AC301_UpgradePreservesHeaderAndRules()
    var
        Mapping: Record "Copy Table Mapping ori";
        ExistingMapping: Record "Copy Table Mapping ori";
        Rule: Record "Copy Field Rule ori";
        Legacy: Record "Copy Field Mapping ori";
        Upgrade: Codeunit "App Upgrade ori";
        Hooks: Codeunit "Copy Mapping Author Tests ori";
        Tag: RecordRef;
        SavedTag: RecordRef;
        SavedOwner: Guid;
        SavedVersion: Integer;
        SwapCode: Code[20];
    begin
        // Story #301 AC3 | Time: none | Risk: restore only this upgrade tag, retain legacy rows.
        ResetFixtures();
        SaveAndRemoveFieldRulesTag(SavedTag);
        CreateMapping(Mapping, Database::"Test Copy Parent ori", Database::"Test Copy Child ori", 0, true);
        Rule.SetRange("Mapping ID", Mapping.ID);
        Rule.DeleteAll(false);
        Mapping.Find();
        SavedVersion := Mapping.Version;
        SavedOwner := Mapping.SystemModifiedBy;
        SwapCode := CreateSwapRule();
        InsertLegacyLine(Mapping.ID, 1, 1, '');
        InsertLegacyLine(Mapping.ID, 2, 2, '');
        InsertLegacyLine(Mapping.ID, 3, 3, SwapCode);
        InsertLegacyLine(Mapping.ID, 4, 0, '');
        CreateMapping(ExistingMapping, Database::"Test Copy Parent ori", Database::"Test Copy Child ori", 0, true);
        InsertLegacyLine(ExistingMapping.ID, 3, 2, SwapCode);
        Legacy.SetRange("Copy Table Mapping ID", Mapping.ID);
        Assert.AreEqual(4, Legacy.Count(), 'Four retained old lines');
        Hooks.SetCaller(CreateGuid());
        BindSubscription(Hooks);
        Upgrade.ConvertLegacyFieldMappings();
        Upgrade.ConvertLegacyFieldMappings();
        OpenFieldRulesTag(Tag);
        if Tag.FindFirst() then
            Tag.Delete(false);
        Tag.Close();
        Upgrade.ConvertLegacyFieldMappings();
        UnbindSubscription(Hooks);
        Rule.Get(Mapping.ID, 1);
        Assert.AreEqual(Rule.Transform::Copy, Rule.Transform, 'Plain line');
        Assert.AreEqual(10, Rule."Sequence No.", 'Primary key first');
        Rule.Get(Mapping.ID, 3);
        Assert.AreEqual(Rule.Transform::BCRule, Rule.Transform, 'Transformation line');
        Assert.AreEqual(SwapCode, Rule."BC Transformation Rule", 'Transformation rule kept');
        Assert.AreEqual(30, Rule."Sequence No.", 'Source processing order kept');
        Assert.AreEqual(Rule."Validate Field"::Default, Rule."Validate Field", 'Default validation override');
        Assert.IsFalse(Rule."Require Related", 'No relation requirement added');
        Rule.SetRange("Mapping ID", Mapping.ID);
        Assert.AreEqual(3, Rule.Count(), 'Zero destination ignored; reruns create no duplicates');
        Rule.Get(ExistingMapping.ID, 2);
        Assert.AreEqual(Rule.Transform::Copy, Rule.Transform, 'Existing rules untouched');
        Mapping.Find();
        Assert.AreEqual(SavedVersion, Mapping.Version, 'Upgrade leaves version unchanged');
        Assert.AreEqual(SavedOwner, Mapping.SystemModifiedBy, 'Upgrade does not take ownership');
        Assert.AreEqual(4, Legacy.Count(), 'Legacy rows retained');
        DeleteMapping(Mapping);
        DeleteMapping(ExistingMapping);
        DeleteRule(SwapCode);
        RestoreFieldRulesTag(SavedTag);
    end;

    /// <summary>#301 AC3: duplicate destinations keep the last source field; orphan mappings are never converted.</summary>
    [Test]
    procedure AC301_UpgradeDuplicateAndOrphan()
    var
        Mapping: Record "Copy Table Mapping ori";
        Rule: Record "Copy Field Rule ori";
        Legacy: Record "Copy Field Mapping ori";
        Upgrade: Codeunit "App Upgrade ori";
        SavedTag: RecordRef;
        OrphanId: Guid;
    begin
        // Story #301 AC3 | Time: none | Risk: metadata-only legacy fixtures.
        ResetFixtures();
        SaveAndRemoveFieldRulesTag(SavedTag);
        CreateMapping(Mapping, Database::"Test Copy Parent ori", Database::"Test Copy Child ori", 0, true);
        Rule.SetRange("Mapping ID", Mapping.ID);
        Rule.DeleteAll(false);
        InsertLegacyLine(Mapping.ID, 1, 1, '');
        InsertLegacyLine(Mapping.ID, 2, 2, '');
        InsertLegacyLine(Mapping.ID, 3, 2, '');
        OrphanId := CreateGuid();
        InsertLegacyLine(OrphanId, 1, 1, '');
        Upgrade.ConvertLegacyFieldMappings();
        Rule.Get(Mapping.ID, 2);
        Assert.AreEqual(3, Rule."Source Field ID", 'Last legacy source wins');
        Rule.SetRange("Mapping ID", OrphanId);
        Assert.IsTrue(Rule.IsEmpty(), 'Orphan ignored');
        Legacy.SetRange("Copy Table Mapping ID", OrphanId);
        Legacy.DeleteAll(false);
        DeleteMapping(Mapping);
        RestoreFieldRulesTag(SavedTag);
    end;

    local procedure InsertLegacyLine(MappingId: Guid; SourceFieldNo: Integer; DestinationFieldNo: Integer; TransformCode: Code[20])
    var
        Legacy: Record "Copy Field Mapping ori";
    begin
        Legacy.Init();
        Legacy."Copy Table Mapping ID" := MappingId;
        Legacy."Source Field ID" := SourceFieldNo;
        Legacy."Destination Field ID" := DestinationFieldNo;
        Legacy."Transformation Rule" := TransformCode;
        Legacy.Insert(false);
    end;

    local procedure SaveAndRemoveFieldRulesTag(var Saved: RecordRef)
    var
        Tag: RecordRef;
        FieldIndex: Integer;
    begin
        OpenFieldRulesTag(Tag);
        Saved.Open(Tag.Number, true);
        if Tag.FindFirst() then begin
            for FieldIndex := 1 to Tag.FieldCount() do
                if (Tag.FieldIndex(FieldIndex).Class = FieldClass::Normal) and
                    (Tag.FieldIndex(FieldIndex).Number < 2000000000) then
                    Saved.FieldIndex(FieldIndex).Value := Tag.FieldIndex(FieldIndex).Value;
            Saved.Insert(false);
            Tag.Delete(false);
        end;
        Tag.Close();
    end;

    local procedure RestoreFieldRulesTag(var Saved: RecordRef)
    var
        Tag: RecordRef;
        FieldIndex: Integer;
    begin
        OpenFieldRulesTag(Tag);
        if Tag.FindFirst() then
            Tag.Delete(false);
        if Saved.FindFirst() then begin
            Tag.Init();
            for FieldIndex := 1 to Saved.FieldCount() do
                if (Saved.FieldIndex(FieldIndex).Class = FieldClass::Normal) and
                    (Saved.FieldIndex(FieldIndex).Number < 2000000000) then
                    Tag.FieldIndex(FieldIndex).Value := Saved.FieldIndex(FieldIndex).Value;
            Tag.Insert(false);
        end;
        Tag.Close();
        Saved.Close();
    end;

    local procedure OpenFieldRulesTag(var Tag: RecordRef)
    var
        Metadata: Record AllObjWithCaption;
    begin
        // The system table is internal; generic access removes only this fixture's company/tag row.
        Metadata.SetRange("Object Type", Metadata."Object Type"::Table);
        Metadata.SetRange("Object Name", 'Upgrade Tags');
        Metadata.FindFirst();
        Tag.Open(Metadata."Object ID");
        Tag.Field(1).SetRange('ORI-301-FIELD-RULES-20261207');
        Tag.Field(3).SetRange(CompanyName());
    end;

    local procedure CountModifications(Code: Code[20]): Integer
    var
        ChangeLogEntry: Record "Change Log Entry";
    begin
        ChangeLogEntry.SetRange("Table No.", Database::"Test Copy Child ori");
        ChangeLogEntry.SetRange("Primary Key Field 1 Value", Code);
        ChangeLogEntry.SetRange("Type of Change", ChangeLogEntry."Type of Change"::Modification);
        exit(ChangeLogEntry.Count());
    end;

    /// <summary>Removes mappings and coverage that an earlier failed test in this codeunit may have left behind.</summary>
    local procedure ResetFixtures()
    var
        Mapping: Record "Copy Table Mapping ori";
    begin
        Mapping.SetFilter("Source Table ID", '%1|%2', Database::"Test Copy Parent ori", Database::"Test Copy Child ori");
        Mapping.DeleteAll(true);
        RemoveCoverage(Database::"Test Copy Parent ori");
        RemoveCoverage(Database::"Test Copy Child ori");
    end;

    local procedure RunCopyTask()
    var
        CopyTask: Codeunit "Copy Table Task ori";
    begin
        CopyTask.StartDataTransfer();
    end;

    local procedure NewPrefix(): Code[10]
    begin
        exit(CopyStr('D' + DelChr(Format(CreateGuid(), 0, 4), '=', '{}-'), 1, 8) + '-');
    end;

    local procedure InsertParent(Code: Code[20]; Description: Text[100]; Amount: Decimal)
    var
        Parent: Record "Test Copy Parent ori";
    begin
        Parent.Init();
        Parent.Code := Code;
        Parent.Description := Description;
        Parent.Amount := Amount;
        Parent.Insert(true);
    end;

    local procedure CreateMapping(var Mapping: Record "Copy Table Mapping ori"; SourceTableId: Integer; DestinationTableId: Integer; ParentSourceTableId: Integer; ManualCopy: Boolean)
    begin
        Clear(Mapping);
        Mapping.Init();
        Mapping.ID := CreateGuid();
        Mapping.Validate("Source Table ID", SourceTableId);
        Mapping.Validate("Destination Table ID", DestinationTableId);
        Mapping."Parent Source Table ID" := ParentSourceTableId;
        Mapping."Manual Copy" := ManualCopy;
        Mapping.Insert(true);
        Mapping.SelectAllFields();
    end;

    local procedure SetPrefixFilter(var Mapping: Record "Copy Table Mapping ori"; Prefix: Code[10])
    var
        Parent: Record "Test Copy Parent ori";
        Child: Record "Test Copy Child ori";
    begin
        if Mapping."Source Table ID" = Database::"Test Copy Parent ori" then begin
            Parent.SetFilter(Code, '%1', Prefix + '*');
            Mapping.SetViewAsFilter(Parent.GetView(false));
        end else begin
            Child.SetFilter(Code, '%1', Prefix + '*');
            Mapping.SetViewAsFilter(Child.GetView(false));
        end;
        Mapping.Modify(true);
        Assert.AreNotEqual('', Mapping.GetFiltersAsTextDisplay(), 'The saved filter is readable');
    end;

    local procedure ClearDestination(Mapping: Record "Copy Table Mapping ori"; SourceFieldNo: Integer)
    var
        FieldMapping: Record "Copy Field Rule ori";
    begin
        FieldMapping.Get(Mapping.ID, SourceFieldNo);
        FieldMapping.Delete(true);
    end;

    local procedure SetRule(Mapping: Record "Copy Table Mapping ori"; SourceFieldNo: Integer; RuleCode: Code[20])
    var
        FieldMapping: Record "Copy Field Rule ori";
    begin
        FieldMapping.Get(Mapping.ID, SourceFieldNo);
        FieldMapping.Transform := FieldMapping.Transform::BCRule;
        FieldMapping."BC Transformation Rule" := RuleCode;
        FieldMapping.Modify(true);
    end;

    local procedure CreateSwapRule(): Code[20]
    var
        TransformationRule: Record "Transformation Rule";
    begin
        TransformationRule.Init();
        TransformationRule.Code := CopyStr('SWAP' + DelChr(Format(CreateGuid(), 0, 4), '=', '{}-'), 1, MaxStrLen(TransformationRule.Code));
        TransformationRule."Transformation Type" := TransformationRule."Transformation Type"::"Swap Amount Sign ori";
        TransformationRule.Insert(false);
        exit(TransformationRule.Code);
    end;

    local procedure DeleteRule(RuleCode: Code[20])
    var
        TransformationRule: Record "Transformation Rule";
    begin
        if TransformationRule.Get(RuleCode) then
            TransformationRule.Delete(false);
    end;

    local procedure CreateTemplate(TableId: Integer; FieldId: Integer; DefaultValue: Text[250]): Code[10]
    var
        ConfigTemplateHeader: Record "Config. Template Header";
        ConfigTemplateLine: Record "Config. Template Line";
    begin
        ConfigTemplateHeader.Init();
        ConfigTemplateHeader.Code := CopyStr('T' + DelChr(Format(CreateGuid(), 0, 4), '=', '{}-'), 1, MaxStrLen(ConfigTemplateHeader.Code));
        ConfigTemplateHeader."Table ID" := TableId;
        ConfigTemplateHeader.Enabled := true;
        ConfigTemplateHeader.Insert(false);
        ConfigTemplateLine.Init();
        ConfigTemplateLine."Data Template Code" := ConfigTemplateHeader.Code;
        ConfigTemplateLine."Line No." := 10000;
        ConfigTemplateLine.Type := ConfigTemplateLine.Type::Field;
        ConfigTemplateLine."Table ID" := TableId;
        ConfigTemplateLine."Field ID" := FieldId;
        ConfigTemplateLine."Default Value" := DefaultValue;
        ConfigTemplateLine.Insert(false);
        exit(ConfigTemplateHeader.Code);
    end;

    local procedure DeleteTemplate(TemplateCode: Code[10])
    var
        ConfigTemplateHeader: Record "Config. Template Header";
        ConfigTemplateLine: Record "Config. Template Line";
    begin
        ConfigTemplateLine.SetRange("Data Template Code", TemplateCode);
        ConfigTemplateLine.DeleteAll(false);
        if ConfigTemplateHeader.Get(TemplateCode) then
            ConfigTemplateHeader.Delete(false);
    end;

    local procedure DeleteMapping(var Mapping: Record "Copy Table Mapping ori")
    begin
        if Mapping.Find() then
            Mapping.Delete(true);
    end;

    local procedure CleanupRows(Prefix: Code[10])
    var
        Parent: Record "Test Copy Parent ori";
        Child: Record "Test Copy Child ori";
    begin
        Parent.SetFilter(Code, '%1|%2', Prefix + '*', 'Y' + Prefix);
        Parent.DeleteAll(true);
        Child.SetFilter(Code, '%1', Prefix + '*');
        Child.DeleteAll(true);
    end;

    local procedure AddCoverage(TableId: Integer)
    var
        ChangeLogSetup: Record "Change Log Setup";
        ChangeLogTable: Record "Change Log Setup (Table)";
    begin
        if not ChangeLogSetup.Get() then begin
            ChangeLogSetup.Init();
            ChangeLogSetup.Insert(true);
        end;
        if not ChangeLogSetup."Change Log Activated" then begin
            ChangeLogSetup."Change Log Activated" := true;
            ChangeLogSetup.Modify(true);
            WasActivatedByTest := true;
        end;
        if ChangeLogTable.Get(TableId) then
            exit;
        ChangeLogTable.Init();
        ChangeLogTable."Table No." := TableId;
        ChangeLogTable."Log Insertion" := ChangeLogTable."Log Insertion"::"All Fields";
        ChangeLogTable."Log Modification" := ChangeLogTable."Log Modification"::"All Fields";
        ChangeLogTable.Insert(true);
    end;

    local procedure RemoveCoverage(TableId: Integer)
    var
        ChangeLogSetup: Record "Change Log Setup";
        ChangeLogTable: Record "Change Log Setup (Table)";
    begin
        if ChangeLogTable.Get(TableId) then
            ChangeLogTable.Delete(true);
        if WasActivatedByTest and ChangeLogSetup.Get() then begin
            ChangeLogTable.Reset();
            if ChangeLogTable.IsEmpty() then begin
                ChangeLogSetup."Change Log Activated" := false;
                ChangeLogSetup.Modify(true);
                WasActivatedByTest := false;
            end;
        end;
    end;

    var
        WasActivatedByTest: Boolean;
}
