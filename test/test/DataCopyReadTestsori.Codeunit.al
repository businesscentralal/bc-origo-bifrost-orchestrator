namespace Origo.Bifrost.Orchestrator.Test;

using Microsoft.Purchases.Payables;
using Microsoft.Sales.Customer;
using Microsoft.Sales.Receivables;
using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.Diagnostics;
using System.Environment;
using System.IO;
using System.TestLibraries.Utilities;
using System.Threading;
using System.Upgrade;
using System.Reflection;
using System.Security.AccessControl;
using System.Utilities;

/// <summary>
/// #262 mapping and copy basics, #301, #379 read growth and #414 batch boundaries.
/// Shared fixtures and event subscribers: codeunit 96476 "Data Copy Tests ori".
/// </summary>
codeunit 96470 "Data Copy Read Tests ori"
{
    Subtype = Test;
    RequiredTestIsolation = Disabled;
    TestPermissions = Disabled;

    var
        CopyLib: Codeunit "Data Copy Tests ori";
        Assert: Codeunit "Library Assert";
        BaselineErrorSummary379Lbl: Label 'Conversion/1/1/3 ', Comment = 'Issue code/target field/source field/count at the 3482aa4 reader', Locked = true;
        ReadCounts379Lbl: Label 'count pass %1/%2, statements %3/%4, rows read %5/%6 (200/2,000 lines)', Locked = true;

    /// <summary>AC05: setting the tables creates one line per normal field and matches the destination by number and type.</summary>
    [Test]
    procedure AC05_SelectAllFieldsAutoFillsAndMatches()
    var
        Mapping: Record "Copy Table Mapping ori";
        FieldMapping: Record "Copy Field Rule ori";
        TableField: Record Field;
        FieldNo: Integer;
    begin
        CopyLib.ResetFixtures();
        // [GIVEN] A mapping between two tables with the same field numbers and types
        CopyLib.CreateMapping(Mapping, Database::"Test Copy Parent ori", Database::"Test Copy Child ori", 0, false);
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
        CopyLib.DeleteMapping(Mapping);
    end;

    /// <summary>AC05 edge: a destination field with the same number but an incompatible type is not matched.</summary>
    [Test]
    procedure AC05_IncompatibleTypeIsNotMatched()
    var
        Mapping: Record "Copy Table Mapping ori";
        FieldMapping: Record "Copy Field Rule ori";
    begin
        CopyLib.ResetFixtures();
        // [GIVEN] Destination fields 1..3 are Guid/Code[20]/Code[20], source fields are Code[20]/Text[100]/Decimal
        CopyLib.CreateMapping(Mapping, Database::"Test Copy Parent ori", Database::"Test Copy Author Target ori", 0, false);
        // [THEN] No destination field is matched
        FieldMapping.SetRange("Mapping ID", Mapping.ID);
        Assert.IsTrue(FieldMapping.IsEmpty(), 'Incompatible pairs create no rules');
        CopyLib.DeleteMapping(Mapping);
    end;

    /// <summary>AC05 invalid input: a mapping cannot be its own parent.</summary>
    [Test]
    procedure AC05_ParentEqualToSourceIsRefused()
    var
        Mapping: Record "Copy Table Mapping ori";
    begin
        CopyLib.ResetFixtures();
        CopyLib.CreateMapping(Mapping, Database::"Test Copy Parent ori", Database::"Test Copy Child ori", 0, false);
        asserterror Mapping.Validate("Parent Source Table ID", Database::"Test Copy Parent ori");
        Assert.ExpectedError('can not be the same table Id');
        CopyLib.DeleteMapping(Mapping);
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
        CopyLib.ResetFixtures();
        SavedLanguage := GlobalLanguage();
        GlobalLanguage(1039);
        // [GIVEN] Change-log coverage for both owned scratch tables; the production write guard stays on
        CopyLib.AddCoverage(Database::"Test Copy Parent ori");
        CopyLib.AddCoverage(Database::"Test Copy Child ori");
        Prefix := CopyLib.NewPrefix();
        for RowNo := 1 to 3 do
            CopyLib.InsertParent(Prefix + Format(RowNo, 0, 9), 'Source', 100 * RowNo);
        CopyLib.InsertParent('Y' + Prefix, 'Outside the filter', 1);
        TemplateCode := CopyLib.CreateTemplate(Database::"Test Copy Child ori", 2, 'TPL');
        RuleCode := CopyLib.CreateSwapRule();

        // [GIVEN] Parent mapping Parent -> Child: filter, template for Description, Swap Amount Sign on Amount
        CopyLib.CreateMapping(ParentMapping, Database::"Test Copy Parent ori", Database::"Test Copy Child ori", 0, false);
        CopyLib.SetPrefixFilter(ParentMapping, Prefix);
        ParentMapping."Data Template Code" := TemplateCode;
        ParentMapping.Modify(true);
        CopyLib.ClearDestination(ParentMapping, 2);
        CopyLib.SetRule(ParentMapping, 3, RuleCode);
        // [GIVEN] Child mapping Child -> Parent copies the Description back (Amount not mapped)
        CopyLib.CreateMapping(ChildMapping, Database::"Test Copy Child ori", Database::"Test Copy Parent ori", Database::"Test Copy Parent ori", false);
        CopyLib.SetPrefixFilter(ChildMapping, Prefix);
        CopyLib.ClearDestination(ChildMapping, 3);
        ParentMapping.Find();
        ChildMapping.Find();
        Assert.AreEqual(1, ChildMapping.Indentation, 'The child mapping is indented under its parent');
        Assert.AreEqual('Strong', ParentMapping.GetStyleText(), 'The root mapping is shown in bold');
        Commit();

        // [WHEN] The non-manual mappings are copied (parents before children)
        CopyLib.RunCopyTask();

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
        ModificationsBefore := CopyLib.CountModifications(Prefix + '1');
        UntouchedBefore := CopyLib.CountModifications(Prefix + '2');
        ParentMapping.CopyTableData(true);
        // [THEN] No change: nothing is written (the change log records every guarded modification)
        Assert.AreEqual(ModificationsBefore, CopyLib.CountModifications(Prefix + '1'), 'No change: no write');
        Parent.Get(Prefix + '1');
        Parent.Amount := 555;
        Parent.Modify(true);
        Commit();

        // [WHEN] One source amount changed
        ParentMapping.CopyTableData(true);

        // [THEN] Only the changed record is modified
        Child.Get(Prefix + '1');
        Assert.AreEqual(-555, Child.Amount, 'Modified value copied with swapped sign');
        Assert.IsTrue(CopyLib.CountModifications(Prefix + '1') > ModificationsBefore, 'Changed record written through the guarded path');
        Assert.AreEqual('TPL', Child.Description, 'Template is not re-applied on modify');
        Assert.AreEqual(UntouchedBefore, CopyLib.CountModifications(Prefix + '2'), 'Unchanged record not written');

        CopyLib.DeleteMapping(ChildMapping);
        CopyLib.DeleteMapping(ParentMapping);
        CopyLib.CleanupRows(Prefix);
        CopyLib.DeleteTemplate(TemplateCode);
        CopyLib.DeleteRule(RuleCode);
        CopyLib.RemoveCoverage(Database::"Test Copy Parent ori");
        CopyLib.RemoveCoverage(Database::"Test Copy Child ori");
        GlobalLanguage(SavedLanguage);
        Commit();
    end;

    /// <summary>AC5 (#283): a stale mapping to a HARD-restricted destination is refused before native writes.</summary>
    [Test]
    procedure AC04_GuardedDestinationIsRefused()
    var
        Mapping: Record "Copy Table Mapping ori";
        Parent: Record "Test Copy Parent ori";
        Child: Record "Test Copy Child ori";
        Prefix: Code[10];
    begin
        CopyLib.ResetFixtures();
        // #283 AC5 replaces the guarded writer with a native, runtime policy refusal.
        Prefix := CopyLib.NewPrefix();
        Child.Init();
        Child.Code := Prefix + '1';
        Child.Description := 'Must not be copied';
        Child.Insert(true);
        CopyLib.CreateMapping(Mapping, Database::"Test Copy Child ori", Database::"Test Copy Parent ori", 0, true);
        CopyLib.SetPrefixFilter(Mapping, Prefix);
        // Simulate stale authoring metadata: the runtime must recheck this HARD target.
        Mapping."Destination Table ID" := Database::"Job Queue Entry";
        Mapping.Modify(false);
        Commit();
        asserterror Mapping.CopyTableData(true);
        Assert.ExpectedError('ORI-COPY-SetupModeRequired');
        Assert.IsFalse(Parent.Get(Prefix + '1'), 'Refused destination remains absent');
        Mapping.Get(Mapping.ID);
        Assert.AreEqual(0DT, Mapping."Last Copy Time", 'A refused copy is not stamped');
        Mapping."Destination Table ID" := Database::"Test Copy Parent ori";
        Mapping.Modify(false);
        CopyLib.DeleteMapping(Mapping);
        Child.Get(Prefix + '1');
        Child.Delete(true);
        Commit();
    end;

    /// <summary>Swap Amount Sign negates invariant and local amounts and keeps text that is not a number.</summary>
    [Test]
    procedure SwapAmountSignTransformsText()
    var
        TransformationRule: Record "Transformation Rule";
        RuleCode: Code[20];
    begin
        RuleCode := CopyLib.CreateSwapRule();
        TransformationRule.Get(RuleCode);
        Assert.AreEqual('-12.5', TransformationRule.TransformText('12.5'), 'Positive becomes negative');
        Assert.AreEqual('100', TransformationRule.TransformText('-100'), 'Negative becomes positive');
        Assert.AreEqual('abc', TransformationRule.TransformText('abc'), 'Not a number is kept');
        Assert.AreEqual('', TransformationRule.TransformText(''), 'Empty stays empty');
        CopyLib.DeleteRule(RuleCode);
    end;

    /// <summary>#301 AC2/AC3: upgrade preserves existing page rules; retained legacy rows have no effect on inserts or updates.</summary>
    [Test]
    procedure AC301_UpgradePreservesPageCopyRules()
    var
        Mapping: Record "Copy Table Mapping ori";
        Rule: Record "Copy Field Rule ori";
        // #301: the test exercises the Pending Copy Field Mapping table (AL0432; removal #332).
#pragma warning disable AL0432
        Legacy: Record "Copy Field Mapping ori";
#pragma warning restore AL0432
        Child: Record "Test Copy Child ori";
        Upgrade: Codeunit "App Upgrade ori";
        SavedTag: RecordRef;
        Fields: TestPage "Copy Fields Mapping ori";
        Prefix: Code[10];
    begin
        // Story #301 AC2 | Time: none | Risk: owned scratch rows and Foundation write guards.
        CopyLib.ResetFixtures();
        CopyLib.SaveAndRemoveFieldRulesTag(SavedTag);
        CopyLib.AddCoverage(Database::"Test Copy Child ori");
        Prefix := CopyLib.NewPrefix();
        CopyLib.InsertParent(Prefix + '1', 'Source', 10);
        CopyLib.CreateMapping(Mapping, Database::"Test Copy Parent ori", Database::"Test Copy Child ori", 0, true);
        CopyLib.SetPrefixFilter(Mapping, Prefix);
        Rule.Get(Mapping.ID, 2);
        Fields.OpenEdit();
        Fields.GoToRecord(Rule);
        Fields.Transform.SetValue(Rule.Transform::Constant);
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
        CopyLib.RestoreFieldRulesTag(SavedTag);
        CopyLib.DeleteMapping(Mapping);
        CopyLib.CleanupRows(Prefix);
        CopyLib.RemoveCoverage(Database::"Test Copy Child ori");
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
        CopyLib.ResetFixtures();
        CopyLib.AddCoverage(Database::"Test Copy Child ori");
        Prefix := CopyLib.NewPrefix();
        CopyLib.InsertParent(Prefix + '1', 'Unmapped', 10);
        CopyLib.InsertParent(Prefix + '2', 'Unmapped', 20);
        Child.Init();
        Child.Code := Prefix + '2';
        Child.Description := 'Keep';
        Child.Amount := 99;
        Child.Insert(true);
        CopyLib.CreateMapping(Mapping, Database::"Test Copy Parent ori", Database::"Test Copy Child ori", 0, true);
        CopyLib.SetPrefixFilter(Mapping, Prefix);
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
        CopyLib.DeleteMapping(Mapping);
        CopyLib.CleanupRows(Prefix);
        CopyLib.RemoveCoverage(Database::"Test Copy Child ori");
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
        CopyLib.ResetFixtures();
        CopyLib.AddCoverage(Database::"Test Copy Child ori");
        Prefix := CopyLib.NewPrefix();
        CopyLib.InsertParent(Prefix + '1', 'X301-PRIVATE-VALUE', 10);
        CopyLib.CreateMapping(Mapping, Database::"Test Copy Parent ori", Database::"Test Copy Child ori", 0, true);
        CopyLib.SetPrefixFilter(Mapping, Prefix);
        Rule.Get(Mapping.ID, 3);
        Rule.Transform := Rule.Transform::AutoIncrement;
        Rule."Source Field ID" := 0;
        // Seed an invalid converted rule without triggers so the run-time refusal is exercised.
        Rule.Modify(false);
        Commit();
        Mapping.Find();
        asserterror Mapping.CopyTableData(true);
        Assert.ExpectedError('ORI-COPY-Policy');
        Assert.IsFalse(GetLastErrorText().Contains('X301-PRIVATE-VALUE'), 'No source value in error');
        Rule.Get(Mapping.ID, 3);
        Rule.Transform := Rule.Transform::Copy;
        Rule."Source Field ID" := 2;
        Rule.Modify(false);
        Commit();
        Mapping.Find();
        asserterror Mapping.CopyTableData(true);
        Assert.ExpectedError('ORI-COPY-Policy');
        Assert.IsFalse(GetLastErrorText().Contains('X301-PRIVATE-VALUE'), 'Invalid converted line contains no value');
        Assert.IsFalse(Child.Get(Prefix + '1'), 'Neither failure creates a destination');
        Rule.Get(Mapping.ID, 3);
        Rule.Delete(true);
        CopyLib.DeleteMapping(Mapping);
        CopyLib.CleanupRows(Prefix);
        CopyLib.RemoveCoverage(Database::"Test Copy Child ori");
        Commit();
    end;

    /// <summary>#301 AC3: conversion is idempotent and preserves header ownership/version, including under a foreign caller.</summary>
    [Test]
    procedure AC301_UpgradePreservesHeaderAndRules()
    var
        Mapping: Record "Copy Table Mapping ori";
        ExistingMapping: Record "Copy Table Mapping ori";
        Rule: Record "Copy Field Rule ori";
        // #301: the test exercises the Pending Copy Field Mapping table (AL0432; removal #332).
#pragma warning disable AL0432
        Legacy: Record "Copy Field Mapping ori";
#pragma warning restore AL0432
        Upgrade: Codeunit "App Upgrade ori";
        Hooks: Codeunit "Copy Mapping Author Tests ori";
        Tag: RecordRef;
        SavedTag: RecordRef;
        SavedOwner: Guid;
        SavedVersion: Integer;
        SwapCode: Code[20];
    begin
        // Story #301 AC3 | Time: none | Risk: restore only this upgrade tag, retain legacy rows.
        CopyLib.ResetFixtures();
        CopyLib.SaveAndRemoveFieldRulesTag(SavedTag);
        CopyLib.CreateMapping(Mapping, Database::"Test Copy Parent ori", Database::"Test Copy Child ori", 0, true);
        Rule.SetRange("Mapping ID", Mapping.ID);
        Rule.DeleteAll(false);
        Mapping.Find();
        SavedVersion := Mapping.Version;
        SavedOwner := Mapping.SystemModifiedBy;
        SwapCode := CopyLib.CreateSwapRule();
        CopyLib.InsertLegacyLine(Mapping.ID, 1, 1, '');
        CopyLib.InsertLegacyLine(Mapping.ID, 2, 2, '');
        CopyLib.InsertLegacyLine(Mapping.ID, 3, 3, SwapCode);
        CopyLib.InsertLegacyLine(Mapping.ID, 4, 0, '');
        CopyLib.CreateMapping(ExistingMapping, Database::"Test Copy Parent ori", Database::"Test Copy Child ori", 0, true);
        CopyLib.InsertLegacyLine(ExistingMapping.ID, 3, 2, SwapCode);
        Legacy.SetRange("Copy Table Mapping ID", Mapping.ID);
        Assert.AreEqual(4, Legacy.Count(), 'Four retained old lines');
        Hooks.SetCaller(CreateGuid());
        BindSubscription(Hooks);
        Upgrade.ConvertLegacyFieldMappings();
        Upgrade.ConvertLegacyFieldMappings();
        CopyLib.OpenFieldRulesTag(Tag);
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
        CopyLib.DeleteMapping(Mapping);
        CopyLib.DeleteMapping(ExistingMapping);
        CopyLib.DeleteRule(SwapCode);
        CopyLib.RestoreFieldRulesTag(SavedTag);
    end;

    /// <summary>#301 AC3: duplicate destinations keep the last source field; orphan mappings are never converted.</summary>
    [Test]
    procedure AC301_UpgradeDuplicateAndOrphan()
    var
        Mapping: Record "Copy Table Mapping ori";
        Rule: Record "Copy Field Rule ori";
        // #301: the test exercises the Pending Copy Field Mapping table (AL0432; removal #332).
#pragma warning disable AL0432
        Legacy: Record "Copy Field Mapping ori";
#pragma warning restore AL0432
        Upgrade: Codeunit "App Upgrade ori";
        SavedTag: RecordRef;
        OrphanId: Guid;
    begin
        // Story #301 AC3 | Time: none | Risk: metadata-only legacy fixtures.
        CopyLib.ResetFixtures();
        CopyLib.SaveAndRemoveFieldRulesTag(SavedTag);
        CopyLib.CreateMapping(Mapping, Database::"Test Copy Parent ori", Database::"Test Copy Child ori", 0, true);
        Rule.SetRange("Mapping ID", Mapping.ID);
        Rule.DeleteAll(false);
        CopyLib.InsertLegacyLine(Mapping.ID, 1, 1, '');
        CopyLib.InsertLegacyLine(Mapping.ID, 2, 2, '');
        CopyLib.InsertLegacyLine(Mapping.ID, 3, 2, '');
        OrphanId := CreateGuid();
        CopyLib.InsertLegacyLine(OrphanId, 1, 1, '');
        Upgrade.ConvertLegacyFieldMappings();
        Rule.Get(Mapping.ID, 2);
        Assert.AreEqual(3, Rule."Source Field ID", 'Last legacy source wins');
        Rule.SetRange("Mapping ID", OrphanId);
        Assert.IsTrue(Rule.IsEmpty(), 'Orphan ignored');
        Legacy.SetRange("Copy Table Mapping ID", OrphanId);
        Legacy.DeleteAll(false);
        CopyLib.DeleteMapping(Mapping);
        CopyLib.RestoreFieldRulesTag(SavedTag);
    end;

    /// <summary>#379 AC4: the Data Exchange source read (count pass, batch load and column load in a trial) costs no more statements or rows per line at 2,000 lines than at 200 lines.</summary>
    [Test]
    procedure AC379_AC4_ReadPerLineDoesNotGrow()
    var
        Mapping: Record "Copy Table Mapping ori";
        SmallEntry: Integer;
        LargeEntry: Integer;
        SmallCountStatements: BigInteger;
        LargeCountStatements: BigInteger;
        SmallStatements: BigInteger;
        LargeStatements: BigInteger;
        SmallRows: BigInteger;
        LargeRows: BigInteger;
        Raw: Text;
    begin
        CopyLib.ExchCleanup();
        CopyLib.ExchCreateDef('T353R', false, 'LINE', 20);
        SmallEntry := CopyLib.ExchReadFixture379('T353R', 200);
        LargeEntry := CopyLib.ExchReadFixture379('T353R', 2000);
        CopyLib.ExchMapping(Mapping, 'T353R', 'T353R', 'LINE');
        CopyLib.ExchRule(Mapping, 1, 1, 0, '', '');
        CopyLib.ExchRule(Mapping, 2, 3, 0, '', '');
        CopyLib.ExchRule(Mapping, 3, 4, 0, '', '');
        Commit();
        CopyLib.MeasureRead379(Mapping, SmallEntry, 200, SmallCountStatements, SmallStatements, SmallRows);
        CopyLib.MeasureRead379(Mapping, LargeEntry, 2000, LargeCountStatements, LargeStatements, LargeRows);
        Raw := StrSubstNo(ReadCounts379Lbl, SmallCountStatements, LargeCountStatements, SmallStatements, LargeStatements, SmallRows, LargeRows);
        // The count pass is one ordered read: its statements do not follow the number of lines.
        Assert.IsTrue(LargeCountStatements <= SmallCountStatements + 10, 'Count pass statements stay flat: ' + Raw);
        // Per line, the larger file may cost at most the smaller file's value plus a fixed tolerance of one statement / twenty rows.
        Assert.IsTrue(LargeStatements * 200 <= (SmallStatements + 200) * 2000, 'Statements per line do not grow: ' + Raw);
        Assert.IsTrue(LargeRows * 200 <= (SmallRows + 4000) * 2000, 'Rows read per line do not grow: ' + Raw);
        CopyLib.ExchCleanup();
    end;

    /// <summary>#379 AC3: a valid file gives the same Customer-style values and row count as the baseline reader at 3482aa4.</summary>
    [Test]
    procedure AC379_AC3_ValidFileSameResult()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Target: Record "Copy Exch Target ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
        EntryNo: Integer;
        LineNo: Integer;
    begin
        CopyLib.ExchCleanup();
        EntryNo := CopyLib.ExchEquivalenceFixture379(false);
        CopyLib.ExchMapping(Mapping, 'T353V', 'T353V', 'LINE');
        CopyLib.ExchRule(Mapping, 1, 1, 0, '', '');
        CopyLib.ExchRule(Mapping, 2, 3, 0, '', '');
        CopyLib.ExchRule(Mapping, 3, 4, 0, '', '');
        Commit();
        Engine.SetDataExchEntry(EntryNo);
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Valid file completes ' + Format(CopyRun."Issue Code"));
        Assert.AreEqual(9, CopyRun.Inserted, 'Baseline: nine rows inserted');
        Assert.AreEqual(0, CopyRun.Failed, 'Baseline: no failed rows');
        Assert.AreEqual(9, Target.Count(), 'Baseline: nine target rows');
        for LineNo := 1 to 9 do begin
            Target.Get('V379-' + Format(LineNo));
            Assert.AreEqual('Name ' + Format(LineNo) + ' Þóra Ægisdóttir', Target."Text 1", 'Column 2 value');
            if LineNo in [4, 8] then
                Assert.AreEqual('', Target."Text 2", 'Absent cell reads empty')
            else
                Assert.AreEqual('City ' + Format(LineNo), Target."Text 2", 'Column 3 value');
        end;
        CopyLib.ExchCleanup();
    end;

    /// <summary>#379 AC3: errors in the first, middle and last row give the same aggregated issue, codes, fields and counts as the baseline reader at 3482aa4; the run fails and writes nothing.</summary>
    [Test]
    procedure AC379_AC3_ErrorRowsSameResult()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Issue: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori";
        Target: Record "Copy Exch Target ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
        EntryNo: Integer;
        Summary: Text;
    begin
        CopyLib.ExchCleanup();
        EntryNo := CopyLib.ExchEquivalenceFixture379(true);
        CopyLib.ExchMapping(Mapping, 'T353V', 'T353V', 'LINE');
        CopyLib.ExchRule(Mapping, 1, 1, 0, '', '');
        CopyLib.ExchRule(Mapping, 2, 3, 0, '', '');
        CopyLib.ExchRule(Mapping, 3, 4, 0, '', '');
        Commit();
        Engine.SetDataExchEntry(EntryNo);
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Assert.AreEqual(CopyRun.Status::Failed, CopyRun.Status, 'Error file fails');
        Assert.AreEqual(0, CopyRun.Inserted, 'Atomic: nothing inserted');
        Assert.AreEqual(0, Target.Count(), 'Atomic: zero target writes');
        Issue.SetRange("Run ID", CopyRun.ID);
        if Issue.FindSet() then
            repeat
                // Invariant enum name, so the comparison holds in 1033 and 1039.
                Summary += Issue.Code.Names().Get(Issue.Code.Ordinals().IndexOf(Issue.Code.AsInteger())) + '/' + Format(Issue."Target Field No.") + '/' + Format(Issue."Source Field No.") + '/' + Format(Issue."Count") + ' ';
            until Issue.Next() = 0;
        Assert.AreEqual(BaselineErrorSummary379Lbl, Summary, 'Same aggregated issues as the baseline reader');
        Assert.AreEqual(3, CopyRun.Failed, 'Baseline: three failed rows');
        CopyLib.ExchCleanup();
    end;

    /// <summary>#379 AC3 (clarification 4): the valid file copied into the real Customer table gives the baseline Customer values and count of the 3482aa4 reader.</summary>
    [Test]
    procedure AC379_AC3_CustomerValidFileSameResult()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Customer: Record Customer;
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
        EntryNo: Integer;
        LineNo: Integer;
    begin
        // [GIVEN] The nine-line valid fixture and a Customer mapping (No., Name, City)
        CopyLib.ExchCleanup();
        CopyLib.CustomerCleanup379();
        EntryNo := CopyLib.ExchEquivalenceFixture379(false);
        CopyLib.CustomerMapping379(Mapping);
        // [WHEN] The copy runs
        Engine.SetDataExchEntry(EntryNo);
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Engine.SetDataExchEntry(0);
        // [THEN] Baseline (3482aa4): completed, nine Customers with the same values
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Valid file completes into Customer');
        Assert.AreEqual(9, CopyRun.Inserted, 'Baseline: nine Customers inserted');
        Assert.AreEqual(0, CopyRun.Failed, 'Baseline: no failed rows');
        Customer.SetFilter("No.", 'V379-*');
        Assert.AreEqual(9, Customer.Count(), 'Baseline: nine Customer rows');
        for LineNo := 1 to 9 do begin
            Customer.SetLoadFields(Name, City);
            Customer.Get('V379-' + Format(LineNo));
            Assert.AreEqual('Name ' + Format(LineNo) + ' Þóra Ægisdóttir', Customer.Name, 'Column 2 into Customer Name');
            if LineNo in [4, 8] then
                Assert.AreEqual('', Customer.City, 'Absent cell reads empty')
            else
                Assert.AreEqual('City ' + Format(LineNo), Customer.City, 'Column 3 into Customer City');
        end;
        CopyLib.CustomerCleanup379();
        CopyLib.ExchCleanup();
    end;

    /// <summary>#379 AC3 (clarification 4): errors in the first, middle and last row give the baseline aggregated issues; the Customer run fails and writes no Customer.</summary>
    [Test]
    procedure AC379_AC3_CustomerErrorRowsSameResult()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Issue: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori";
        Customer: Record Customer;
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
        EntryNo: Integer;
        CustomersBefore: Integer;
        Summary: Text;
    begin
        // [GIVEN] The error fixture (rows 1, 5 and 9 carry a code too long for Customer No.) and a Customer mapping
        CopyLib.ExchCleanup();
        CopyLib.CustomerCleanup379();
        EntryNo := CopyLib.ExchEquivalenceFixture379(true);
        CopyLib.CustomerMapping379(Mapping);
        CustomersBefore := Customer.Count();
        // [WHEN] The copy runs
        Engine.SetDataExchEntry(EntryNo);
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Engine.SetDataExchEntry(0);
        // [THEN] Baseline (3482aa4): failed, the same aggregated issue, zero Customer writes
        Assert.AreEqual(CopyRun.Status::Failed, CopyRun.Status, 'Error file fails');
        Assert.AreEqual(0, CopyRun.Inserted, 'Atomic: no Customer inserted');
        Assert.AreEqual(CustomersBefore, Customer.Count(), 'Atomic: zero Customer writes');
        Customer.SetFilter("No.", 'V379-*');
        Assert.IsTrue(Customer.IsEmpty(), 'Atomic: no fixture Customer exists');
        Issue.SetRange("Run ID", CopyRun.ID);
        if Issue.FindSet() then
            repeat
                // Invariant enum name, so the comparison holds in 1033 and 1039.
                Summary += Issue.Code.Names().Get(Issue.Code.Ordinals().IndexOf(Issue.Code.AsInteger())) + '/' + Format(Issue."Target Field No.") + '/' + Format(Issue."Source Field No.") + '/' + Format(Issue."Count") + ' ';
            until Issue.Next() = 0;
        Assert.AreEqual(BaselineErrorSummary379Lbl, Summary, 'Same aggregated issues as the baseline reader');
        Assert.AreEqual(3, CopyRun.Failed, 'Baseline: three failed rows');
        CopyLib.CustomerCleanup379();
        CopyLib.ExchCleanup();
    end;

    /// <summary>#414 AC1/AC5: the bounded loader gives every line once, in the same batches, across gaps in the line numbers. Ten lines, so it cannot load a shared server.</summary>
    [Test]
    procedure AC414_AC1_GappedLineNumbersSameBatches()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Target: Record "Copy Exch Target ori";
        Engine: Codeunit "Internal Copy Table ori";
        LineNumbers: List of [Integer];
        BatchSizes: List of [Integer];
        EmptyId: Guid;
        EntryNo: Integer;
        LineNo: Integer;
        BatchSize: Integer;
        Batches: Integer;
    begin
        CopyLib.ExchCleanup();
        CopyLib.ExchCreateDef('T353G414', false, 'LINE', 4);
        CopyLib.ExchCreateLineDef('T353G414', 'OTHER', 4);
        EntryNo := CopyLib.ExchNewEntry('T353G414', false);
        LineNumbers.AddRange(1, 2, 3, 7, 8, 500, 501, 10000, 20000, 2147483647);
        foreach LineNo in LineNumbers do begin
            CopyLib.ExchField(EntryNo, 'LINE', LineNo, 1, '', '', 'G414-' + Format(LineNo, 0, 9));
            CopyLib.ExchField(EntryNo, 'LINE', LineNo, 2, '', '', 'Name ' + Format(LineNo, 0, 9));
            CopyLib.ExchField(EntryNo, 'LINE', LineNo, 3, '', '', 'City ' + Format(LineNo, 0, 9));
        end;
        CopyLib.ExchField(EntryNo, 'OTHER', 4, 1, '', '', 'OTHER-4');
        CopyLib.ExchField(EntryNo, 'OTHER', 9000, 1, '', '', 'OTHER-9000');
        CopyLib.ExchMapping(Mapping, 'T353G414', 'T353G414', 'LINE');
        CopyLib.ExchRule(Mapping, 1, 1, 0, '', '');
        CopyLib.ExchRule(Mapping, 2, 3, 0, '', '');
        CopyLib.ExchRule(Mapping, 3, 4, 0, '', '');
        BatchSizes.AddRange(1, 3, 5, 10, 500);
        foreach BatchSize in BatchSizes do begin
            Target.DeleteAll();
            Mapping.Get(Mapping.ID);
            Mapping."Batch Size" := BatchSize;
            Mapping.Modify(true);
            Commit();
            Clear(CopyRun);
            Engine.SetDataExchEntry(EntryNo);
            Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
            Batches := (LineNumbers.Count() + BatchSize - 1) div BatchSize;
            Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Completes at batch size ' + Format(BatchSize) + ' ' + Format(CopyRun."Issue Code"));
            Assert.AreEqual(LineNumbers.Count(), CopyRun.Inserted, 'Every line once at batch size ' + Format(BatchSize));
            Assert.AreEqual(Batches, CopyRun.Batches, 'Same batches at batch size ' + Format(BatchSize));
            foreach LineNo in LineNumbers do begin
                Target.Get('G414-' + Format(LineNo, 0, 9));
                Assert.AreEqual('Name ' + Format(LineNo, 0, 9), Target."Text 1", 'Values of the same line');
            end;
        end;
        CopyLib.ExchCleanup();
    end;

    /// <summary>#414 AC1: an entry without lines of the line definition runs no batch, and a batch size that divides the lines runs no empty batch.</summary>
    [Test]
    procedure AC414_AC1_EmptyAndExactBatches()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
        EmptyEntry: Integer;
        ExactEntry: Integer;
        LineNo: Integer;
    begin
        CopyLib.ExchCleanup();
        CopyLib.ExchCreateDef('T353E414', false, 'LINE', 4);
        CopyLib.ExchCreateLineDef('T353E414', 'OTHER', 4);
        EmptyEntry := CopyLib.ExchNewEntry('T353E414', false);
        CopyLib.ExchField(EmptyEntry, 'OTHER', 1, 1, '', '', 'OTHER-1');
        ExactEntry := CopyLib.ExchNewEntry('T353E414', false);
        for LineNo := 1 to 6 do
            CopyLib.ExchField(ExactEntry, 'LINE', LineNo, 1, '', '', 'E414-' + Format(LineNo));
        CopyLib.ExchMapping(Mapping, 'T353E414', 'T353E414', 'LINE');
        CopyLib.ExchRule(Mapping, 1, 1, 0, '', '');
        Mapping."Batch Size" := 3;
        Mapping.Modify(true);
        Commit();
        Engine.SetDataExchEntry(EmptyEntry);
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Empty entry completes');
        Assert.AreEqual(0, CopyRun.Inserted, 'Nothing to insert');
        Assert.AreEqual(0, CopyRun.Batches, 'No batch for an empty entry');
        Clear(CopyRun);
        Engine.SetDataExchEntry(ExactEntry);
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Assert.AreEqual(6, CopyRun.Inserted, 'All six lines');
        Assert.AreEqual(2, CopyRun.Batches, 'Exactly two batches');
        CopyLib.ExchCleanup();
    end;

    /// <summary>#414 AC3: the table reader still answers whether the saved filter has a record, and leaves the reference on it.</summary>
    [Test]
    procedure AC414_AC3_RecRefWithFiltersFoundAndEmpty()
    var
        Mapping: Record "Copy Table Mapping ori";
        Source: Record "Copy Marker Source ori";
        SourceRef: RecordRef;
    begin
        Source.DeleteAll();
        CopyLib.CreateMapping(Mapping, Database::"Copy Marker Source ori", Database::"Copy Marker Target ori", 0, false);
        Assert.IsFalse(Mapping.GetRecRefWithFilters(SourceRef), 'Empty source has no record');
        SourceRef.Close();
        Source."No." := 41401;
        Source.Insert();
        Source."No." := 41402;
        Source.Insert();
        Assert.IsTrue(Mapping.GetRecRefWithFilters(SourceRef), 'Records are found');
        Assert.AreEqual(41401, SourceRef.Field(Source.FieldNo("No.")).Value, 'Positioned on the first record');
        SourceRef.Close();
        Source.DeleteAll();
        Mapping.Delete(true);
    end;
}
