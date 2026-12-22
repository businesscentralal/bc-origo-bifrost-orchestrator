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
/// #262 Data Copy (port of Tools for Power Users): field auto-fill and auto-match, Copy Table Data through Foundation's
/// guarded Data.Records.Set (parent and child mapping, filter, data template, Swap Amount Sign, insert, modify only on
/// change, no change), the guard refusal, and the job-queue copy of one or all non-manual mappings.
/// </summary>
codeunit 96476 "Data Copy Tests ori"
{
    Subtype = Test;
    RequiredTestIsolation = Disabled;
    TestPermissions = Disabled;
    EventSubscriberInstance = Manual;
    var
        Assert: Codeunit "Library Assert";
        PlaybookLib: Codeunit "Playbook Test Library ori";
        BaselineErrorSummary379Lbl: Label 'Conversion/1/1/3 ', Comment = 'Issue code/target field/source field/count at the 3482aa4 reader', Locked = true;
        ReadCounts379Lbl: Label 'count pass %1/%2, statements %3/%4, rows read %5/%6 (200/2,000 lines)', Locked = true;
        ForegroundOnlyExpectedLbl: Label 'Setup mode is on. Turn it off to queue the copy, or run the copy in the foreground with Orchestrator.CopyMapping.Run.', Locked = true;
        ForegroundOnlyIcelandicTok: Label 'Kveikt er á uppsetningarham. Slökktu á honum til að setja afritun í biðröð eða keyrðu hana í forgrunni með Orchestrator.CopyMapping.Run.', Locked = true;
        SliceExpectedLbl: Label 'Too many source rows for one foreground run. Narrow the mapping''s source filter to at most 5000 rows, run Orchestrator.CopyMapping.Preview again, then run Orchestrator.CopyMapping.Run in setup mode with that preview''s version and expectedCount. Repeat for each part.', Locked = true;
        SliceIcelandicTok: Label 'Of margar upprunafærslur fyrir eina keyrslu í forgrunni. Þrengdu upprunasíu vörpunarinnar í mest 5000 færslur, keyrðu Orchestrator.CopyMapping.Preview aftur og keyrðu svo Orchestrator.CopyMapping.Run í uppsetningarham með version og expectedCount úr þeirri forskoðun. Endurtaktu fyrir hvern hluta.', Locked = true;
        ForeignEntryNo: Integer;
        BoundaryEntryNo: Integer;
        MeasureRunNumber: Integer;
        PlaybookTok: Label 'BIFT-285-PB', Locked = true;
        Poll356Tok: Label 'BIFT-356-PB', Locked = true;
        EnqueueTemplateTok: Label '{"code":"%1","expectedCount":2,"version":%2}', Locked = true;
        RunAboveCapTemplateTok: Label '{"code":"%1","expectedCount":%2,"version":%3,"batchSize":5000}', Locked = true;
        RestrictedRunTemplateTok: Label '{"code":"%1","expectedCount":%2,"version":%3}', Locked = true;
        Lookup407TableNo: Integer;
        Lookup407FieldNo: Integer;
        Lookup407Found: Boolean;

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

    /// <summary>AC5 (#283): a stale mapping to a HARD-restricted destination is refused before native writes.</summary>
    [Test]
    procedure AC04_GuardedDestinationIsRefused()
    var
        Mapping: Record "Copy Table Mapping ori";
        Parent: Record "Test Copy Parent ori";
        Child: Record "Test Copy Child ori";
        Prefix: Code[10];
    begin
        ResetFixtures();
        // #283 AC5 replaces the guarded writer with a native, runtime policy refusal.
        Prefix := NewPrefix();
        Child.Init();
        Child.Code := Prefix + '1';
        Child.Description := 'Must not be copied';
        Child.Insert(true);
        CreateMapping(Mapping, Database::"Test Copy Child ori", Database::"Test Copy Parent ori", 0, true);
        SetPrefixFilter(Mapping, Prefix);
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
        DeleteFixtureMappings(Mapping);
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
        Mapping."Conflict Mode" := Mapping."Conflict Mode"::InsertOrModify;
        Mapping.Atomic := false;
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

    var
        NativeCaller: Guid;
        Job356Id: Guid;
        Job356Active: Boolean;
        Job356RunJob: Boolean;
        Job356SessionId: Integer;
        BoundaryMapping: Guid;
        BoundaryAction: Integer;
        NativeRestrictTarget: Boolean;
        NativeReadRestrictTarget: Boolean;
        NativeRestrictSource: Boolean;
        NativeSensitiveSourceField: Boolean;
        NativeUnlistedSession: Boolean;
        NativeCompetingCalls: Integer;

    /// <summary>#283 AC1: native typed copy leaves the Foundation message queue unchanged.</summary>
    [Test]
    procedure AC283_AC1_NativeCopyThreeRows()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Target: Record "Copy Marker Target ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
        BeforeMessages: Integer;
    begin
        // Assumption: fixture tables are owned test data, never customer records.
        NativeSetup(Mapping, 3);
        BeforeMessages := NativeCountMessages();
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Native copy completes');
        Assert.AreEqual(3, CopyRun.Inserted, 'Three native inserts');
        Assert.AreEqual(3, Target.Count(), 'Three target records');
        Assert.AreEqual(BeforeMessages, NativeCountMessages(), 'No Message rows created');
        Assert.AreEqual(Mapping.Version, CopyRun.Version, 'Version captured');
        Mapping.Get(Mapping.ID);
        Assert.AreEqual(CopyRun.Version, Mapping.Version, 'Last Copy Time does not touch Version');
        Assert.AreNotEqual(0DT, Mapping."Last Copy Time", 'Completed copy stamped');
        NativeCleanup();
    end;

    /// <summary>#283 AC2/AC3: validation and insert trigger switches work without Setup Mode.</summary>
    [Test]
    procedure AC283_AC2_AC3_HeaderOptions()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Target: Record "Copy Marker Target ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
    begin
        NativeSetup(Mapping, 1);
        Mapping."Validate Fields" := true;
        Mapping."Run Insert Trigger" := true;
        Mapping.Modify(true);
        Commit();
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Target.Get(1);
        Assert.IsTrue(Target.Validated, 'Header validation runs');
        Assert.AreEqual(1, Target."Insert Marker", 'Insert trigger runs');
        NativeSetup(Mapping, 1);
        Mapping."Validate Fields" := false;
        Mapping."Run Insert Trigger" := false;
        Mapping.Modify(true);
        Commit();
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Target.Get(1);
        Assert.IsFalse(Target.Validated, 'Header disables validation');
        Assert.AreEqual(0, Target."Insert Marker", 'Insert trigger disabled');
        NativeCleanup();
    end;

    /// <summary>#283 AC2: the rule overrides the header in both directions.</summary>
    [Test]
    procedure AC283_AC2_RuleOverrides()
    var
        Mapping: Record "Copy Table Mapping ori";
        Rule: Record "Copy Field Rule ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Target: Record "Copy Marker Target ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
    begin
        NativeSetup(Mapping, 1);
        Mapping."Validate Fields" := false;
        Mapping.Modify(true);
        Rule.Get(Mapping.ID, 2);
        Rule."Validate Field" := Rule."Validate Field"::Yes;
        Rule.Modify(true);
        Commit();
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Target.Get(1);
        Assert.IsTrue(Target.Validated, 'Rule Yes overrides header false');
        NativeSetup(Mapping, 1);
        Mapping."Validate Fields" := true;
        Mapping.Modify(true);
        Rule.Get(Mapping.ID, 2);
        Rule."Validate Field" := Rule."Validate Field"::No;
        Rule.Modify(true);
        Commit();
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Target.Get(1);
        Assert.IsFalse(Target.Validated, 'Rule No overrides header true');
        NativeCleanup();
    end;

    /// <summary>#283 AC3: modify trigger runs only when enabled and a value changes.</summary>
    [Test]
    procedure AC283_AC3_ModifyOptions()
    var
        Mapping: Record "Copy Table Mapping ori";
        Source: Record "Copy Marker Source ori";
        Target: Record "Copy Marker Target ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
    begin
        NativeSetup(Mapping, 1);
        Mapping."Run Modify Trigger" := true;
        Mapping.Modify(true);
        Commit();
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Source.Get(1);
        Source.Value := 'Changed';
        Source.Modify();
        Commit();
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Target.Get(1);
        Assert.AreEqual(1, Target."Modify Marker", 'Modify trigger enabled');
        Mapping.Get(Mapping.ID);
        Mapping."Run Modify Trigger" := false;
        Mapping.Modify(true);
        Source.Value := 'Changed again';
        Source.Modify();
        Commit();
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Target.Get(1);
        Assert.AreEqual(1, Target."Modify Marker", 'Modify trigger disabled');
        Assert.AreEqual('Changed again', Target.Value, 'Native modify still writes');
        NativeCleanup();
    end;

    /// <summary>#283 AC4/AC9: Stop rolls back the failed batch and resume continues from its checkpoint.</summary>
    [Test]
    procedure AC283_AC4_AC9_StopResume()
    var
        Mapping: Record "Copy Table Mapping ori";
        Source: Record "Copy Marker Source ori";
        Target: Record "Copy Marker Target ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
        ResumeId: Guid;
    begin
        NativeSetup(Mapping, 5);
        NativeOrderSource();
        Mapping."Batch Size" := 2;
        Mapping."Validate Fields" := true;
        Mapping.Modify(true);
        Source.Get(4);
        Source.Value := 'ZX-LEAK-VALIDATE-4';
        Source.Modify();
        Commit();
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Assert.AreEqual(CopyRun.Status::Failed, CopyRun.Status, 'Stop fails one batch');
        Assert.AreEqual(2, Target.Count(), 'Only first committed batch survives');
        Assert.AreEqual(2, CopyRun.Inserted, 'Rolled back counters excluded');
        NativeAssertSafe(CopyRun.ID);
        ResumeId := CopyRun.ID;
        Source.Value := 'Fixed';
        Source.Modify();
        Commit();
        Engine.Execute(Mapping.ID, ResumeId, false, CopyRun);
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Resume finishes');
        Assert.AreEqual(5, Target.Count(), 'All five targets now present');
        Assert.AreEqual(5, CopyRun.Inserted, 'Resume counts exactly five inserts');
        NativeCleanup();
    end;

    /// <summary>#283 AC4/AC9: SkipRow catches an embedded marker and commits the other four rows.</summary>
    [Test]
    procedure AC283_AC4_AC9_SkipRow()
    var
        Mapping: Record "Copy Table Mapping ori";
        Source: Record "Copy Marker Source ori";
        Target: Record "Copy Marker Target ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Issue: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
    begin
        NativeSetup(Mapping, 5);
        NativeOrderSource();
        Mapping."Batch Size" := 2;
        Mapping."On Error" := Mapping."On Error"::SkipRow;
        Mapping."Run Insert Trigger" := true;
        Mapping.Modify(true);
        Source.Get(4);
        Source.Value := 'ZX-LEAK-TRIGGER-4';
        Source.Modify();
        Commit();
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'SkipRow completes');
        Assert.AreEqual(4, Target.Count(), 'Four good rows survive');
        Assert.AreEqual(4, CopyRun.Inserted, 'Only committed inserts counted');
        Assert.AreEqual(1, CopyRun.Failed, 'One failure counted');
        Issue.SetRange("Run ID", CopyRun.ID);
        Assert.AreEqual(1, Issue.Count(), 'One aggregate issue');
        Issue.FindFirst();
        Assert.AreEqual(1, Issue.Count, 'Issue occurrence count');
        NativeAssertSafe(CopyRun.ID);
        NativeCleanup();
    end;

    /// <summary>#283 AC10: both preview modes leave all durable tables and trigger markers unchanged.</summary>
    [Test]
    procedure AC283_AC10_DryModes()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        Source: Record "Copy Marker Source ori";
        Issue: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        KeyMap: Record Origo.Bifrost.Orchestrator."Copy Key Map ori";
        TempIssues: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori" temporary;
        Engine: Codeunit "Internal Copy Table ori";
        RunCount: Integer;
        IssueCount: Integer;
        KeyMapCount: Integer;
        WouldInsert: Integer;
        WouldModify: Integer;
        WouldSkip: Integer;
    begin
        NativeSetup(Mapping, 3);
        Target.Init();
        Target."No." := 1;
        Target.Value := 'Existing';
        Target.Insert(false);
        Commit();
        RunCount := CopyRun.Count();
        IssueCount := Issue.Count();
        KeyMapCount := KeyMap.Count();
        Engine.Preview(Mapping.ID, false, false, WouldInsert, WouldModify, WouldSkip, TempIssues);
        Assert.AreEqual(2, WouldInsert, 'Simulate predicts new rows');
        Assert.AreEqual(1, WouldModify, 'Simulate predicts existing row');
        Engine.Preview(Mapping.ID, true, false, WouldInsert, WouldModify, WouldSkip, TempIssues);
        Assert.AreEqual(2, WouldInsert, 'Trial predicts new rows');
        Assert.AreEqual(1, WouldModify, 'Trial predicts existing row');
        Assert.AreEqual(1, Target.Count(), 'No inserts in preview');
        Target.Get(1);
        Assert.AreEqual('Existing', Target.Value, 'Existing row unchanged');
        Assert.IsFalse(Target.Validated, 'No validation in preview');
        Assert.AreEqual(0, Target."Insert Marker", 'No insert trigger');
        Assert.AreEqual(0, Target."Modify Marker", 'No modify trigger');
        Assert.AreEqual(3, Source.Count(), 'Source rows unchanged');
        Assert.AreEqual(RunCount, CopyRun.Count(), 'Global run count unchanged');
        Assert.AreEqual(IssueCount, Issue.Count(), 'Global issue count unchanged');
        Assert.AreEqual(KeyMapCount, KeyMap.Count(), 'Global key-map count unchanged');
        CopyRun.SetRange("Mapping ID", Mapping.ID);
        KeyMap.SetRange("Mapping ID", Mapping.ID);
        Assert.IsTrue(CopyRun.IsEmpty(), 'No run persisted');
        Assert.IsTrue(KeyMap.IsEmpty(), 'No key-map persisted');
        NativeCleanup();
    end;

    /// <summary>#283 AC6: foreign callers cannot execute, resume or enqueue another user's mapping.</summary>
    [Test]
    procedure AC283_AC6_ForeignCaller()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Engine: Codeunit "Internal Copy Table ori";
        Bound: Codeunit "Data Copy Tests ori";
        EmptyId: Guid;
        JobId: Guid;
    begin
        NativeSetup(Mapping, 1);
        Bound.NativeSetCaller(CreateGuid());
        BindSubscription(Bound);
        asserterror Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Assert.ExpectedError('ORI-COPY-NotFound');
        asserterror JobId := Engine.Enqueue(Mapping.ID);
        Assert.ExpectedError('ORI-COPY-NotFound');
        asserterror Engine.Execute(Mapping.ID, CreateGuid(), false, CopyRun);
        Assert.ExpectedError('ORI-COPY-NotFound');
        UnbindSubscription(Bound);
        NativeCleanup();
    end;

    /// <summary>#283 AC7: Blocked at a batch boundary stops and preserves the last committed checkpoint.</summary>
    [Test]
    procedure AC283_AC7_BlockedBoundary()
    begin
        NativeBoundaryCase(1, false);
    end;

    /// <summary>#283 AC7: a rule edit at a boundary invalidates the captured version.</summary>
    [Test]
    procedure AC283_AC7_VersionBoundary()
    begin
        NativeBoundaryCase(2, false);
    end;

    /// <summary>#283 AC7 edge: the last boundary still records Stopped instead of throwing.</summary>
    [Test]
    procedure AC283_AC7_FinalBoundary()
    begin
        NativeBoundaryCase(1, true);
    end;

    /// <summary>#283 AC7: a header edit stops the next batch and preserves its checkpoint.</summary>
    [Test]
    procedure AC283_AC7_HeaderBoundary()
    begin
        NativeBoundaryCase(3, false);
    end;

    /// <summary>#283 AC7: a value-map entry edit stops the next batch and preserves its checkpoint.</summary>
    [Test]
    procedure AC283_AC7_ValueMapBoundary()
    begin
        NativeBoundaryCase(4, false);
    end;

    /// <summary>#283 AC5: the public write-policy probe is rechecked before every batch.</summary>
    [Test]
    procedure AC283_AC5_PolicyBoundary()
    begin
        NativeBoundaryCase(5, false);
    end;

    /// <summary>#283 AC8: KeyMap AutoIncrement is idempotent without primary-key lookup.</summary>
    [Test]
    procedure AC283_AC8_KeyMapRepeat()
    var
        Mapping: Record "Copy Table Mapping ori";
        Rule: Record "Copy Field Rule ori";
        Target: Record "Copy Marker Target ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
    begin
        NativeSetup(Mapping, 3);
        Mapping."Match Strategy" := Mapping."Match Strategy"::KeyMap;
        Mapping.Modify(true);
        Rule.Get(Mapping.ID, 1);
        Rule.Transform := Rule.Transform::AutoIncrement;
        Rule."Source Field ID" := 0;
        Rule.Modify(true);
        Commit();
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Assert.AreEqual(3, CopyRun.Inserted, 'First run inserts generated keys');
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Assert.AreEqual(0, CopyRun.Inserted, 'Second run uses key map');
        Assert.AreEqual(3, Target.Count(), 'No duplicates');
        NativeCleanup();
    end;

    /// <summary>#283 AC13: the page action refuses an empty mapping before writes.</summary>
    [Test]
    procedure AC283_AC13_PageNoRules()
    begin
        NativeNoRules(1);
    end;

    /// <summary>#283 AC13: run-all refuses an empty mapping before writes.</summary>
    [Test]
    procedure AC283_AC13_RunAllNoRules()
    begin
        NativeNoRules(2);
    end;

    /// <summary>#283 AC13: Job Queue refuses an empty mapping before writes.</summary>
    [Test]
    procedure AC283_AC13_JobNoRules()
    begin
        NativeNoRules(3);
    end;

    /// <summary>#283: the defensive entry refuses an open transaction before a run is written.</summary>
    [Test]
    procedure AC283_OpenTransaction()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
    begin
        NativeSetup(Mapping, 1);
        asserterror Engine.Execute(Mapping.ID, EmptyId, true, CopyRun);
        Assert.ExpectedError('ORI-COPY-OpenTransaction');
        CopyRun.SetRange("Mapping ID", Mapping.ID);
        Assert.IsTrue(CopyRun.IsEmpty(), 'No run created');
        NativeCleanup();
    end;


    // ---- #353: Data Exchange Line as a copy source ----

    /// <summary>#353 AC1: nested XML; Line No. repeats across the two line definitions, each line pairs with its own header by Node ID.</summary>
    [Test]
    procedure AC353_AC1_NestedXmlParentKey()
    var
        Header: Record "Copy Table Mapping ori";
        Line: Record "Copy Table Mapping ori";
        Target: Record "Copy Exch Target ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        KeyMap: Record Origo.Bifrost.Orchestrator."Copy Key Map ori";
        DataExch: Record "Data Exch.";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
        EntryNo: Integer;
        Owners: List of [Integer];
        LineCount: Integer;
        HeaderNo: Integer;
    begin
        ExchCleanup();
        ExchCreateDef('T353X', true, 'HDR', 2);
        ExchCreateLineDef('T353X', 'LIN', 2);
        EntryNo := ExchNewEntry('T353X', false);
        // Three headers (Line No. 1..3) and 2, 3 and 1 lines (Line No. 1..6 of the other line definition).
        for HeaderNo := 1 to 3 do begin
            ExchField(EntryNo, 'HDR', HeaderNo, -1, 'H' + Format(HeaderNo), '', '');
            ExchField(EntryNo, 'HDR', HeaderNo, 1, 'H' + Format(HeaderNo), '', 'HK' + Format(HeaderNo));
            ExchField(EntryNo, 'HDR', HeaderNo, 2, 'H' + Format(HeaderNo), '', 'Header ' + Format(HeaderNo));
        end;
        Owners.Add(1);
        Owners.Add(1);
        Owners.Add(2);
        Owners.Add(2);
        Owners.Add(2);
        Owners.Add(3);
        for LineCount := 1 to Owners.Count() do begin
            ExchField(EntryNo, 'LIN', LineCount, -1, 'L' + Format(LineCount), 'H' + Format(Owners.Get(LineCount)), '');
            ExchField(EntryNo, 'LIN', LineCount, 1, 'L' + Format(LineCount), 'H' + Format(Owners.Get(LineCount)), 'LK' + Format(LineCount));
            ExchField(EntryNo, 'LIN', LineCount, 2, 'L' + Format(LineCount), 'H' + Format(Owners.Get(LineCount)), 'Line ' + Format(LineCount));
        end;
        ExchMapping(Header, 'T353H', 'T353X', 'HDR');
        ExchRule(Header, 1, 1, 0, '', '');
        ExchRule(Header, 2, 3, 0, '', '');
        ExchMapping(Line, 'T353L', 'T353X', 'LIN');
        ExchRule(Line, 1, 1, 0, '', '');
        ExchRule(Line, 2, 3, 0, '', '');
        ExchRule(Line, 0, 2, 1, 'T353H', 'Code');
        Commit();
        Engine.SetDataExchEntry(EntryNo);
        Engine.Execute(Header.ID, EmptyId, false, CopyRun);
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Header run completes ' + Format(CopyRun."Issue Code"));
        Assert.AreEqual(3, CopyRun.Inserted, 'Three headers');
        Engine.Execute(Line.ID, EmptyId, false, CopyRun);
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Line run completes');
        Assert.AreEqual(6, CopyRun.Inserted, 'Six lines, each once');
        for LineCount := 1 to Owners.Count() do begin
            Target.Get('LK' + Format(LineCount));
            Assert.AreEqual('HK' + Format(Owners.Get(LineCount)), Target."Parent Code", 'Line pairs with its own header');
            Assert.AreEqual('Line ' + Format(LineCount), Target."Text 1", 'Columns are pivoted');
        end;
        KeyMap.SetRange("Data Exch. Entry No.", EntryNo);
        Assert.AreEqual(9, KeyMap.Count(), 'Identity key map rows for all nine lines');
        DataExch.Get(EntryNo);
        DataExch.Delete(true);
        Assert.AreEqual(0, KeyMap.Count(), 'Key map rows leave with the entry');
        ExchCleanup();
    end;

    /// <summary>#353 ruling 7781981424 2(c): a parent already in the target and skipped by SkipExisting keeps its line identity, so the child's ParentKey resolves.</summary>
    [Test]
    procedure AC353_AC1_SkipExistingParentKey()
    var
        Header: Record "Copy Table Mapping ori";
        Line: Record "Copy Table Mapping ori";
        Target: Record "Copy Exch Target ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        KeyMap: Record Origo.Bifrost.Orchestrator."Copy Key Map ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
        EntryNo: Integer;
    begin
        ExchCleanup();
        ExchCreateDef('T353X', true, 'HDR', 2);
        ExchCreateLineDef('T353X', 'LIN', 2);
        EntryNo := ExchNewEntry('T353X', false);
        ExchField(EntryNo, 'HDR', 1, -1, 'H1', '', '');
        ExchField(EntryNo, 'HDR', 1, 1, 'H1', '', 'HK1');
        ExchField(EntryNo, 'HDR', 1, 2, 'H1', '', 'Header 1');
        ExchField(EntryNo, 'LIN', 1, -1, 'L1', 'H1', '');
        ExchField(EntryNo, 'LIN', 1, 1, 'L1', 'H1', 'LK1');
        ExchField(EntryNo, 'LIN', 1, 2, 'L1', 'H1', 'Line 1');
        // The parent is already present in the target before the entry is copied.
        Target.Init();
        Target.Code := 'HK1';
        Target."Text 1" := 'Existing header';
        Target.Insert();
        ExchMapping(Header, 'T353H', 'T353X', 'HDR');
        Header."Conflict Mode" := Header."Conflict Mode"::SkipExisting;
        Header.Modify();
        ExchRule(Header, 1, 1, 0, '', '');
        ExchRule(Header, 2, 3, 0, '', '');
        ExchMapping(Line, 'T353L', 'T353X', 'LIN');
        ExchRule(Line, 1, 1, 0, '', '');
        ExchRule(Line, 2, 3, 0, '', '');
        ExchRule(Line, 0, 2, 1, 'T353H', 'Code');
        Commit();
        Engine.SetDataExchEntry(EntryNo);
        Engine.Execute(Header.ID, EmptyId, false, CopyRun);
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Header run completes ' + Format(CopyRun."Issue Code"));
        Assert.AreEqual(0, CopyRun.Inserted, 'Existing header is not inserted');
        Assert.AreEqual(1, CopyRun.Skipped, 'Existing header is skipped');
        Target.Get('HK1');
        Assert.AreEqual('Existing header', Target."Text 1", 'SkipExisting leaves the parent unchanged');
        KeyMap.SetRange("Mapping ID", Header.ID);
        KeyMap.SetRange("Data Exch. Entry No.", EntryNo);
        Assert.AreEqual(1, KeyMap.Count(), 'Skipped parent keeps its identity key map row');
        KeyMap.FindFirst();
        Assert.AreEqual(Target.SystemId, KeyMap."Target SystemId", 'Identity points at the existing parent');
        Engine.Execute(Line.ID, EmptyId, false, CopyRun);
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Line run resolves ParentKey ' + Format(CopyRun."Issue Code"));
        Assert.AreEqual(1, CopyRun.Inserted, 'One line');
        Target.Get('LK1');
        Assert.AreEqual('HK1', Target."Parent Code", 'Line pairs with the existing header');
        ExchCleanup();
    end;

    /// <summary>#353 AC2: flat CSV, 1,000 lines; Preview counts and no line lost or repeated for batch sizes 1, 7 and 500.</summary>
    [Test]
    procedure AC353_AC2_FlatCsvPaging()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Target: Record "Copy Exch Target ori";
        TempIssues: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori" temporary;
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
        EntryNo: Integer;
        Index: Integer;
        Sizes: List of [Integer];
        Size: Integer;
        WouldInsert: Integer;
        WouldModify: Integer;
        WouldSkip: Integer;
    begin
        ExchCleanup();
        ExchCreateDef('T353C', false, 'LINE', 5);
        EntryNo := ExchNewEntry('T353C', false);
        for Index := 1 to 1000 do begin
            ExchField(EntryNo, 'LINE', Index, 1, '', '', 'K' + Format(Index, 4, '<Integer,4><Filler Character,0>'));
            ExchField(EntryNo, 'LINE', Index, 2, '', '', 'new ' + Format(Index));
            ExchField(EntryNo, 'LINE', Index, 3, '', '', 'two ' + Format(Index));
        end;
        ExchMapping(Mapping, 'T353F', 'T353C', 'LINE');
        ExchRule(Mapping, 1, 1, 0, '', '');
        ExchRule(Mapping, 2, 3, 0, '', '');
        ExchRule(Mapping, 3, 4, 0, '', '');
        Sizes.Add(1);
        Sizes.Add(7);
        Sizes.Add(500);
        Engine.SetDataExchEntry(EntryNo);
        foreach Size in Sizes do begin
            Target.DeleteAll();
            for Index := 1 to 400 do begin
                Target.Init();
                Target.Code := 'K' + Format(Index, 4, '<Integer,4><Filler Character,0>');
                Target."Text 1" := 'old';
                Target.Insert();
            end;
            Commit();
            if Size = 1 then begin
                Engine.Preview(Mapping.ID, false, false, WouldInsert, WouldModify, WouldSkip, TempIssues);
                Assert.AreEqual(600, WouldInsert, 'Preview inserts');
                Assert.AreEqual(400, WouldModify, 'Preview modifies');
            end;
            Engine.SetRunOverrides(false, Mapping."On Error", Size);
            Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
            Engine.SetRunOverrides(false, Mapping."On Error", 0);
            Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Run completes');
            Assert.AreEqual(600, CopyRun.Inserted, 'Inserted for batch size ' + Format(Size));
            Assert.AreEqual(400, CopyRun.Modified, 'Modified for batch size ' + Format(Size));
            Assert.AreEqual(0, CopyRun.Skipped, 'No line repeated for batch size ' + Format(Size));
        end;
        Target.Get('K0777');
        Assert.AreEqual('new 777', Target."Text 1", 'Final target value');
        Assert.AreEqual('two 777', Target."Text 2", 'Final target value, third column');
        ExchCleanup();
    end;

    /// <summary>#353 added AC (comment 7692720485, ruling 7781981424 point 7): a flat CSV entry produced from a query result, whose definition carries the query column names, pivots, previews and runs like an uploaded CSV.</summary>
    [Test]
    procedure AC353_QueryCsvPivot()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Target: Record "Copy Exch Target ori";
        ColumnDef: Record "Data Exch. Column Def";
        TempIssues: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori" temporary;
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
        EntryNo: Integer;
        WouldInsert: Integer;
        WouldModify: Integer;
        WouldSkip: Integer;
    begin
        // [GIVEN] A flat definition whose columns are named after the columns of a query result (No, Name, City),
        // and an entry with three lines in the order the query returned them, one value missing.
        ExchCleanup();
        Target.DeleteAll();
        ExchCreateDef('T353Q', false, 'QUERY', 3);
        ExchNameColumn('T353Q', 'QUERY', 1, 'No');
        ExchNameColumn('T353Q', 'QUERY', 2, 'Name');
        ExchNameColumn('T353Q', 'QUERY', 3, 'City');
        EntryNo := ExchNewEntry('T353Q', false);
        ExchField(EntryNo, 'QUERY', 1, 1, '', '', 'Q10000');
        ExchField(EntryNo, 'QUERY', 1, 2, '', '', 'Adatum Corporation');
        ExchField(EntryNo, 'QUERY', 1, 3, '', '', 'Reykjavik');
        ExchField(EntryNo, 'QUERY', 2, 1, '', '', 'Q20000');
        ExchField(EntryNo, 'QUERY', 2, 2, '', '', 'Trey Research');
        ExchField(EntryNo, 'QUERY', 2, 3, '', '', 'Akureyri');
        ExchField(EntryNo, 'QUERY', 3, 1, '', '', 'Q30000');
        ExchField(EntryNo, 'QUERY', 3, 2, '', '', 'School of Fine Art');
        ExchMapping(Mapping, 'T353QM', 'T353Q', 'QUERY');
        ExchRule(Mapping, 1, 1, 0, '', '');
        ExchRule(Mapping, 2, 3, 0, '', '');
        ExchRule(Mapping, 3, 4, 0, '', '');
        Commit();
        ColumnDef.SetRange("Data Exch. Def Code", 'T353Q');
        ColumnDef.SetRange("Data Exch. Line Def Code", 'QUERY');
        ColumnDef.SetRange(Name, 'City');
        Assert.IsTrue(ColumnDef.FindFirst(), 'The definition carries the query column names');
        Assert.AreEqual(3, ColumnDef."Column No.", 'Query column City is column 3');
        // [WHEN] Preview and Run read the entry through the column buffer.
        Engine.SetDataExchEntry(EntryNo);
        Engine.Preview(Mapping.ID, false, false, WouldInsert, WouldModify, WouldSkip, TempIssues);
        Assert.AreEqual(3, WouldInsert, 'Preview inserts every query line');
        Assert.AreEqual(0, WouldModify, 'Preview modifies nothing');
        Assert.AreEqual(0, WouldSkip, 'Preview skips nothing');
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        // [THEN] Every query line arrives once with its column values; the missing City reads as empty text.
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Run completes');
        Assert.AreEqual(3, CopyRun.Inserted, 'Inserted query lines');
        Assert.AreEqual(0, CopyRun.Skipped, 'No query line repeated');
        Assert.AreEqual(3, Target.Count(), 'Three targets');
        Target.Get('Q20000');
        Assert.AreEqual('Trey Research', Target."Text 1", 'Name column');
        Assert.AreEqual('Akureyri', Target."Text 2", 'City column');
        Target.Get('Q30000');
        Assert.AreEqual('School of Fine Art', Target."Text 1", 'Name column, last line');
        Assert.AreEqual('', Target."Text 2", 'Missing City reads as empty text');
        ExchCleanup();
    end;

    /// <summary>#353 AC3 and AC5: a value over 250 and 2,048 characters arrives complete in a Blob; an absent column reads as empty text.</summary>
    [Test]
    procedure AC353_AC3_AC5_LongValueAndAbsentColumn()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Issue: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori";
        Target: Record "Copy Exch Target ori";
        Engine: Codeunit "Internal Copy Table ori";
        InStr: InStream;
        EmptyId: Guid;
        EntryNo: Integer;
        Medium: Text;
        Huge: Text;
        Back: Text;
    begin
        ExchCleanup();
        ExchCreateDef('T353L3', false, 'LINE', 5);
        EntryNo := ExchNewEntry('T353L3', false);
        Medium := PadStr('', 600, 'm');
        Huge := PadStr('', 3000, 'h');
        ExchField(EntryNo, 'LINE', 1, 1, '', '', 'LONG1');
        ExchField(EntryNo, 'LINE', 1, 2, '', '', Medium);
        ExchField(EntryNo, 'LINE', 1, 3, '', '', Huge);
        ExchMapping(Mapping, 'T353V', 'T353L3', 'LINE');
        ExchRule(Mapping, 1, 1, 0, '', '');
        ExchRule(Mapping, 2, 5, 0, '', '');
        ExchRule(Mapping, 2, 6, 0, '', '');
        ExchRule(Mapping, 3, 3, 0, '', '');
        // Column 5 is in the definition but absent in the line.
        ExchRule(Mapping, 5, 4, 0, '', '');
        Commit();
        Engine.SetDataExchEntry(EntryNo);
        // A 3,000 character value into a Text field is a Conversion row issue, never a silent truncation.
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Assert.AreEqual(CopyRun.Status::Failed, CopyRun.Status, 'Over-long value for a Text target fails the row');
        Issue.SetRange("Run ID", CopyRun.ID);
        Issue.FindFirst();
        Assert.AreEqual(Issue.Code::Conversion, Issue.Code, 'Conversion issue');
        Assert.IsTrue(Target.IsEmpty(), 'Nothing written');
        // Without the Text rule for column 3 the line copies; Payload and Long Text hold column 2 complete.
        ExchDeleteRule(Mapping, 3);
        Mapping.Get(Mapping.ID);
        Commit();
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Second run completes');
        Target.Get('LONG1');
        Assert.AreEqual(600, StrLen(Target."Long Text"), 'Text value arrives complete');
        Assert.AreEqual('', Target."Text 2", 'Absent column reads as empty text');
        Target.CalcFields(Payload);
        Target.Payload.CreateInStream(InStr, TextEncoding::UTF8);
        InStr.ReadText(Back);
        Assert.AreEqual(Medium, Back, 'Blob value arrives complete');
        ExchCleanup();
    end;

    /// <summary>#353 AC4: a foreign entry, a missing entry and a definition mismatch all answer NotFound.</summary>
    [Test]
    procedure AC353_AC4_ForeignMissingMismatchedEntry()
    var
        Mapping: Record "Copy Table Mapping ori";
        TempIssues: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori" temporary;
        Engine: Codeunit "Internal Copy Table ori";
        Bound: Codeunit "Data Copy Tests ori";
        Own: Integer;
        Foreign: Integer;
        Other: Integer;
        WouldInsert: Integer;
        WouldModify: Integer;
        WouldSkip: Integer;
    begin
        ExchCleanup();
        ExchCreateDef('T353A', false, 'LINE', 2);
        ExchCreateDef('T353B', false, 'LINE', 2);
        Own := ExchNewEntry('T353A', false);
        Foreign := ExchNewEntry('T353A', false);
        Bound.ExchSetForeignEntry(Foreign);
        BindSubscription(Bound);
        Other := ExchNewEntry('T353B', false);
        ExchField(Own, 'LINE', 1, 1, '', '', 'A1');
        ExchMapping(Mapping, 'T353O', 'T353A', 'LINE');
        ExchRule(Mapping, 1, 1, 0, '', '');
        Commit();
        Engine.SetDataExchEntry(Own);
        Engine.Preview(Mapping.ID, false, false, WouldInsert, WouldModify, WouldSkip, TempIssues);
        Assert.AreEqual(1, WouldInsert, 'Own entry previews ' + ExchIssues(TempIssues));
        Engine.SetDataExchEntry(Foreign);
        asserterror Engine.Preview(Mapping.ID, false, false, WouldInsert, WouldModify, WouldSkip, TempIssues);
        Assert.ExpectedError('ORI-COPY-NotFound');
        Engine.SetDataExchEntry(Other);
        asserterror Engine.Preview(Mapping.ID, false, false, WouldInsert, WouldModify, WouldSkip, TempIssues);
        Assert.ExpectedError('ORI-COPY-NotFound');
        Engine.SetDataExchEntry(2000000000);
        asserterror Engine.Preview(Mapping.ID, false, false, WouldInsert, WouldModify, WouldSkip, TempIssues);
        Assert.ExpectedError('ORI-COPY-NotFound');
        Engine.SetDataExchEntry(0);
        UnbindSubscription(Bound);
        ExchCleanup();
    end;

    // ---- #354: sourceFilter scopes a Data Exchange mapping to one entry ----

    /// <summary>#354 AC1: Preview, Run and Enqueue read only the sourceFilter entry; the second entry of the same definition is never touched.</summary>
    [Test]
    procedure AC354_AC1_TwoEntriesScoped()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Target: Record "Copy Exch Target ori";
        Job: Record "Job Queue Entry";
        Response: JsonObject;
        EntryA: Integer;
        EntryB: Integer;
        Version: Integer;
    begin
        Exch354Setup(Mapping, EntryA, EntryB, 'X354-A', 'X354-B');
        ExchField(EntryB, 'LINE', 3, 1, '', '', 'X354-B3');
        Commit();
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", Exch354Request(Mapping, EntryA, -1, 0));
        MsgAssertSuccess(Response);
        Assert.AreEqual(2, Exch354Int(Response, 'expectedCount'), 'Preview counts only entry A lines');
        Version := Exch354Int(Response, 'version');
        Assert.AreEqual(Exch354Scoped(Mapping.Version, EntryA), Version, 'Preview returns the entry-scoped version');
        Assert.AreNotEqual(Mapping.Version, Version, 'Scoped version differs from the header version');
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Exch354Request(Mapping, EntryA, 2, Version));
        MsgAssertSuccess(Response);
        Assert.AreEqual(2, Target.Count(), 'Run wrote entry A lines only');
        Assert.IsTrue(Target.Get('X354-A1') and Target.Get('X354-A2'), 'Entry A lines written');
        Target.SetFilter(Code, 'X354-B*');
        Assert.IsTrue(Target.IsEmpty(), 'Entry B untouched by Run');
        Target.Reset();
        CopyRun.SetRange("Mapping ID", Mapping.ID);
        CopyRun.FindFirst();
        Assert.AreEqual(EntryA, CopyRun."Data Exch. Entry No.", 'Run history records the entry number');

        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", Exch354Request(Mapping, EntryB, -1, 0));
        MsgAssertSuccess(Response);
        Assert.AreEqual(3, Exch354Int(Response, 'expectedCount'), 'Preview counts only entry B lines');
        Version := Exch354Int(Response, 'version');
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", Exch354Request(Mapping, EntryB, 3, Version));
        MsgAssertSuccess(Response);
        Job.SetRange("Object ID to Run", Codeunit::"Copy Table Job Queue ori");
        Job.SetRange("Record ID to Process", Mapping.RecordId());
        Job.FindFirst();
        Job.SetStatus(Job.Status::"On Hold");
        Mapping.Get(Mapping.ID);
        Assert.AreEqual('ORI-VERSION=' + Format(Mapping.Version, 0, 9) + ';ORI-ENTRY=' + Format(EntryB, 0, 9), Job."Parameter String".Split('|').Get(1), 'Job stores mapping version and entry separately');
        Commit();
        Codeunit.Run(Codeunit::"Copy Table Job Queue ori", Job);
        Assert.AreEqual(5, Target.Count(), 'Job wrote entry B lines');
        Target.SetFilter(Code, 'X354-A*');
        Assert.AreEqual(2, Target.Count(), 'Entry A rows unchanged by the job');
        CopyRun.SetRange("Data Exch. Entry No.", EntryB);
        CopyRun.FindFirst();
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Job run completed');
        Job.Delete(true);
        Commit();
        ExchCleanup();
    end;

    /// <summary>#354 AC2 (ruling 7806172738 point 4): every malformed or misplaced sourceFilter is refused with InvalidParameter and a nextStep.</summary>
    [Test]
    procedure AC354_AC2_SourceFilterShapes()
    var
        Mapping: Record "Copy Table Mapping ori";
        Table: Record "Copy Table Mapping ori";
        Target: Record "Copy Exch Target ori";
        Shapes: List of [Text];
        Shape: Text;
        EntryA: Integer;
        EntryB: Integer;
    begin
        Exch354Setup(Mapping, EntryA, EntryB, 'X354-A', 'X354-B');
        Commit();
        Shapes.Add('');
        Shapes.Add(',"sourceFilter":null');
        Shapes.Add(',"sourceFilter":{}');
        Shapes.Add(',"sourceFilter":[]');
        Shapes.Add(',"sourceFilter":' + Format(EntryA, 0, 9));
        Shapes.Add(',"sourceFilter":{"entryNo":' + Format(EntryA, 0, 9) + '}');
        Shapes.Add(',"sourceFilter":{"dataExchEntryNo":' + Format(EntryA, 0, 9) + ',"extra":1}');
        Shapes.Add(',"sourceFilter":{"dataExchEntryNo":"' + Format(EntryA, 0, 9) + '"}');
        Shapes.Add(',"sourceFilter":{"dataExchEntryNo":true}');
        Shapes.Add(',"sourceFilter":{"dataExchEntryNo":null}');
        Shapes.Add(',"sourceFilter":{"dataExchEntryNo":1.5}');
        Shapes.Add(',"sourceFilter":{"dataExchEntryNo":0}');
        Shapes.Add(',"sourceFilter":{"dataExchEntryNo":-1}');
        Shapes.Add(',"sourceFilter":{"dataExchEntryNo":2147483648}');
        foreach Shape in Shapes do
            Exch354AssertInvalid(Mapping.Code, Shape);
        // A table mapping refuses any sourceFilter, including null and {}.
        MsgSetup(Table, 1);
        Commit();
        Exch354AssertInvalid(Table.Code, ',"sourceFilter":null');
        Exch354AssertInvalid(Table.Code, ',"sourceFilter":{}');
        Exch354AssertInvalid(Table.Code, ',"sourceFilter":{"dataExchEntryNo":' + Format(EntryA, 0, 9) + '}');
        Assert.IsTrue(Target.IsEmpty(), 'Nothing written');
        MsgCleanup();
        ExchCleanup();
    end;

    /// <summary>#354 AC3: a foreign, deleted or other-definition entry answers the same RecordNotFound as an unknown entry; nothing is read or written.</summary>
    [Test]
    procedure AC354_AC3_ForeignDeletedMismatch()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Target: Record "Copy Exch Target ori";
        Bound: Codeunit "Data Copy Tests ori";
        Types: List of [Enum "Message Type ori"];
        MessageType: Enum "Message Type ori";
        EntryA: Integer;
        Foreign: Integer;
        Other: Integer;
        Unknown: Text;
    begin
        Exch354Setup(Mapping, EntryA, Foreign, 'X354-A', 'X354-F');
        ExchCreateDef('T353Z', false, 'LINE', 2);
        Other := ExchNewEntry('T353Z', false);
        ExchField(Other, 'LINE', 1, 1, '', '', 'X354-Z1');
        Bound.ExchSetForeignEntry(Foreign);
        BindSubscription(Bound);
        Commit();
        Types.Add("Message Type ori"::"Orchestrator.CopyMapping.Preview");
        Types.Add("Message Type ori"::"Orchestrator.CopyMapping.Run");
        Types.Add("Message Type ori"::"Orchestrator.CopyMapping.Enqueue");
        foreach MessageType in Types do begin
            Unknown := MsgDispatchText(MessageType, Exch354Request(Mapping, 2000000000, 1, 1));
            MsgAssertSameNotFound(MsgDispatchText(MessageType, Exch354Request(Mapping, Foreign, 2, Mapping.Version)), Unknown);
            MsgAssertSameNotFound(MsgDispatchText(MessageType, Exch354Request(Mapping, Other, 1, Mapping.Version)), Unknown);
        end;
        UnbindSubscription(Bound);
        Assert.IsFalse(Unknown.Contains('X354'), 'No entry contents in the answer');
        CopyRun.SetRange("Mapping ID", Mapping.ID);
        Assert.IsTrue(CopyRun.IsEmpty(), 'No run row for a foreground refusal');
        Assert.IsTrue(Target.IsEmpty(), 'Nothing written');
        ExchCleanup();
    end;

    /// <summary>#354 AC4 (ruling 7806172738 point 3): the Preview version binds the entry; a changed count is PreconditionFailed; an unchanged Run proceeds.</summary>
    [Test]
    procedure AC354_AC4_PreviewBindsEntry()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Exch Target ori";
        Response: JsonObject;
        EntryA: Integer;
        EntryB: Integer;
        Version: Integer;
    begin
        // Entry B has identical rows and an equal count.
        Exch354Setup(Mapping, EntryA, EntryB, 'X354-S', 'X354-S');
        Commit();
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", Exch354Request(Mapping, EntryA, -1, 0));
        MsgAssertSuccess(Response);
        Version := Exch354Int(Response, 'version');
        MsgAssertRefused(MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Exch354Request(Mapping, EntryB, 2, Version)), 'VersionChanged');
        MsgAssertRefused(MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", Exch354Request(Mapping, EntryB, 2, Version)), 'VersionChanged');
        Assert.IsTrue(Target.IsEmpty(), 'Nothing written after a mismatched entry');
        ExchField(EntryA, 'LINE', 3, 1, '', '', 'X354-S3');
        Commit();
        MsgAssertRefused(MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Exch354Request(Mapping, EntryA, 2, Version)), 'PreconditionFailed');
        Assert.IsTrue(Target.IsEmpty(), 'Nothing written after a changed count');
        MsgAssertSuccess(MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Exch354Request(Mapping, EntryA, 3, Version)));
        Assert.AreEqual(3, Target.Count(), 'Unchanged Preview confirmation runs');
        ExchCleanup();
    end;

    /// <summary>#354 AC5 (ruling 7806172738 point 2a): a job whose entry is gone before it starts writes one Failed/NotFound run row with the entry number and nothing else.</summary>
    [Test]
    procedure AC354_AC5_JobEntryDeleted()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Target: Record "Copy Exch Target ori";
        DataExch: Record "Data Exch.";
        Job: Record "Job Queue Entry";
        Response: JsonObject;
        EntryA: Integer;
        EntryB: Integer;
        Version: Integer;
    begin
        Exch354Setup(Mapping, EntryA, EntryB, 'X354-A', 'X354-B');
        Commit();
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", Exch354Request(Mapping, EntryA, -1, 0));
        Version := Exch354Int(Response, 'version');
        MsgAssertSuccess(MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", Exch354Request(Mapping, EntryA, 2, Version)));
        Job.SetRange("Object ID to Run", Codeunit::"Copy Table Job Queue ori");
        Job.SetRange("Record ID to Process", Mapping.RecordId());
        Job.FindFirst();
        Job.SetStatus(Job.Status::"On Hold");
        DataExch.Get(EntryA);
        DataExch.Delete(true);
        Commit();
        ClearLastError();
        Assert.IsFalse(Codeunit.Run(Codeunit::"Copy Table Job Queue ori", Job), 'Job fails');
        Assert.IsTrue(GetLastErrorText().Contains('ORI-COPY-NotFound'), 'Job log shows NotFound: ' + GetLastErrorText());
        CopyRun.SetRange("Mapping ID", Mapping.ID);
        Assert.AreEqual(1, CopyRun.Count(), 'One run row');
        CopyRun.FindFirst();
        Assert.AreEqual(CopyRun.Status::Failed, CopyRun.Status, 'Run row is Failed');
        Assert.AreEqual(CopyRun."Issue Code"::NotFound, CopyRun."Issue Code", 'Run row says NotFound');
        Assert.AreEqual(EntryA, CopyRun."Data Exch. Entry No.", 'Run row names the entry');
        Assert.IsTrue(Target.IsEmpty(), 'No write');
        // A malformed parameter string is refused with NotFound before any read.
        Job."Parameter String" := 'ORI-VERSION=' + Format(Mapping.Version, 0, 9) + ';ORI-ENTRY=x';
        Job.Modify();
        Commit();
        Assert.IsFalse(Codeunit.Run(Codeunit::"Copy Table Job Queue ori", Job), 'Malformed job fails');
        Assert.IsTrue(GetLastErrorText().Contains('ORI-COPY-NotFound'), 'Malformed parameter is NotFound');
        Job.Delete(true);
        Commit();
        ExchCleanup();
    end;

    /// <summary>#354 ruling 7806172738 point 2b/2c with #355 on main: an entry deleted between batches fails the atomic run with NotFound and leaves the target unchanged.</summary>
    [Test]
    procedure AC354_AC5_EntryDeletedBetweenBatches()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Target: Record "Copy Exch Target ori";
        Engine: Codeunit "Internal Copy Table ori";
        Bound: Codeunit "Data Copy Tests ori";
        EmptyId: Guid;
        EntryA: Integer;
        EntryB: Integer;
    begin
        Exch354Setup(Mapping, EntryA, EntryB, 'X354-A', 'X354-B');
        Mapping."Batch Size" := 1;
        Mapping.Modify(true);
        Bound.NativeSetBoundary(Mapping.ID, 9);
        Bound.Exch354SetBoundaryEntry(EntryA);
        BindSubscription(Bound);
        Commit();
        Engine.SetDataExchEntry(EntryA);
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Engine.SetDataExchEntry(0);
        UnbindSubscription(Bound);
        Assert.IsTrue(CopyRun.Atomic, 'Data Exchange run is atomic');
        Assert.AreEqual(CopyRun.Status::Failed, CopyRun.Status, 'Run is Failed, not Stopped');
        Assert.AreEqual(CopyRun."Issue Code"::NotFound, CopyRun."Issue Code", 'Run says NotFound');
        Assert.IsTrue(Target.IsEmpty(), 'First batch rolled back');
        ExchCleanup();
    end;

    local procedure Exch354Setup(var Mapping: Record "Copy Table Mapping ori"; var EntryA: Integer; var EntryB: Integer; PrefixA: Text; PrefixB: Text)
    begin
        ExchCleanup();
        ExchCreateDef('T353S', false, 'LINE', 2);
        EntryA := ExchNewEntry('T353S', false);
        EntryB := ExchNewEntry('T353S', false);
        ExchField(EntryA, 'LINE', 1, 1, '', '', PrefixA + '1');
        ExchField(EntryA, 'LINE', 2, 1, '', '', PrefixA + '2');
        ExchField(EntryB, 'LINE', 1, 1, '', '', PrefixB + '1');
        ExchField(EntryB, 'LINE', 2, 1, '', '', PrefixB + '2');
        ExchMapping(Mapping, 'T354S', 'T353S', 'LINE');
        ExchRule(Mapping, 1, 1, 0, '', '');
        Mapping.Get(Mapping.ID);
    end;

    /// <summary>Preview when ExpectedCount is -1; otherwise a Run/Enqueue confirmation.</summary>
    local procedure Exch354Request(Mapping: Record "Copy Table Mapping ori"; EntryNo: Integer; ExpectedCount: Integer; Version: Integer) Result: JsonObject
    var
        Filter: JsonObject;
    begin
        Result.Add('code', Mapping.Code);
        if ExpectedCount >= 0 then begin
            Result.Add('expectedCount', ExpectedCount);
            Result.Add('version', Version);
        end;
        Filter.Add('dataExchEntryNo', EntryNo);
        Result.Add('sourceFilter', Filter);
    end;

    local procedure Exch354AssertInvalid(MappingCode: Text; Shape: Text)
    var
        Types: List of [Enum "Message Type ori"];
        MessageType: Enum "Message Type ori";
        Request: JsonObject;
        Response: JsonObject;
        Written: Text;
    begin
        Types.Add("Message Type ori"::"Orchestrator.CopyMapping.Preview");
        Types.Add("Message Type ori"::"Orchestrator.CopyMapping.Run");
        Types.Add("Message Type ori"::"Orchestrator.CopyMapping.Enqueue");
        foreach MessageType in Types do begin
            Assert.IsTrue(Request.ReadFrom('{"code":"' + MappingCode + '","expectedCount":1,"version":1' + Shape + '}'), 'Request JSON ' + Shape);
            Response := MsgDispatch(MessageType, Request);
            Response.WriteTo(Written);
            Assert.AreEqual('InvalidParameter', MsgGetText(Response, 'code'), Format(MessageType) + ' ' + Shape + ': ' + Written);
            Assert.AreNotEqual('', MsgGetText(Response, 'nextStep'), 'nextStep for ' + Shape);
        end;
    end;

    local procedure Exch354Int(Response: JsonObject; KeyName: Text): Integer
    var
        Token: JsonToken;
    begin
        Assert.IsTrue(Response.Get(KeyName, Token), 'Response has ' + KeyName);
        exit(Token.AsValue().AsInteger());
    end;

    local procedure Exch354Scoped(Version: Integer; EntryNo: Integer): Integer
    var
        Value: BigInteger;
    begin
        Value := Version;
        Value := ((Value - 1) * 1000000007 + EntryNo) mod 2147483647 + 1;
        exit(Value);
    end;

    internal procedure Exch354SetBoundaryEntry(EntryNo: Integer)
    begin
        BoundaryEntryNo := EntryNo;
    end;

    local procedure DeleteBoundaryEntry()
    var
        DataExch: Record "Data Exch.";
    begin
        if DataExch.Get(BoundaryEntryNo) then
            DataExch.Delete(false);
    end;

    // Fixtures for the Data Exchange Line tests; also used by the authoring tests (96474).

    local procedure ExchIssues(var Issues: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori" temporary) Result: Text
    begin
        if Issues.FindSet() then
            repeat
                Result += Format(Issues.Code) + '/' + Format(Issues."Target Field No.") + '/' + Format(Issues."Source Field No.") + ' ';
            until Issues.Next() = 0;
    end;

    internal procedure ExchSetForeignEntry(EntryNo: Integer)
    begin
        ForeignEntryNo := EntryNo;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Internal Copy Table ori", 'OnAfterGetDataExchOwner', '', false, false)]
    local procedure ExchOwnerSeam(EntryNo: Integer; var Owner: Guid)
    begin
        if (ForeignEntryNo <> 0) and (EntryNo = ForeignEntryNo) then
            Owner := CreateGuid();
    end;

    internal procedure ExchCreateDef(DefCode: Code[20]; Xml: Boolean; LineDefCode: Code[20]; Columns: Integer)
    var
        DataExchDef: Record "Data Exch. Def";
    begin
        DataExchDef.Init();
        DataExchDef.Code := DefCode;
        DataExchDef.Name := DefCode;
        if Xml then
            DataExchDef."File Type" := DataExchDef."File Type"::Xml
        else
            DataExchDef."File Type" := DataExchDef."File Type"::"Variable Text";
        DataExchDef.Insert();
        ExchCreateLineDef(DefCode, LineDefCode, Columns);
    end;

    internal procedure ExchCreateLineDef(DefCode: Code[20]; LineDefCode: Code[20]; Columns: Integer)
    var
        LineDef: Record "Data Exch. Line Def";
        ColumnDef: Record "Data Exch. Column Def";
        Index: Integer;
    begin
        LineDef.Init();
        LineDef."Data Exch. Def Code" := DefCode;
        LineDef.Code := LineDefCode;
        LineDef.Name := LineDefCode;
        LineDef.Insert();
        for Index := 1 to Columns do begin
            ColumnDef.Init();
            ColumnDef."Data Exch. Def Code" := DefCode;
            ColumnDef."Data Exch. Line Def Code" := LineDefCode;
            ColumnDef."Column No." := Index;
            ColumnDef.Name := 'Column ' + Format(Index);
            ColumnDef.Insert();
        end;
    end;

    /// <summary>#353 fixture: names a column of a line definition, for example after a query column.</summary>
    internal procedure ExchNameColumn(DefCode: Code[20]; LineDefCode: Code[20]; ColumnNo: Integer; ColumnName: Text[250])
    var
        ColumnDef: Record "Data Exch. Column Def";
    begin
        ColumnDef.Get(DefCode, LineDefCode, ColumnNo);
        ColumnDef.Name := ColumnName;
        ColumnDef.Modify();
    end;

    internal procedure ExchNewEntry(DefCode: Code[20]; Unused: Boolean): Integer
    var
        DataExch: Record "Data Exch.";
    begin
        DataExch.Init();
        DataExch."Data Exch. Def Code" := DefCode;
        DataExch.Insert(true);
        exit(DataExch."Entry No.");
    end;

    internal procedure ExchField(EntryNo: Integer; LineDefCode: Code[20]; LineNo: Integer; ColumnNo: Integer; NodeId: Text[250]; ParentNodeId: Text[250]; Value: Text)
    var
        DataExchField: Record "Data Exch. Field";
    begin
        DataExchField.Init();
        DataExchField."Data Exch. No." := EntryNo;
        DataExchField."Line No." := LineNo;
        DataExchField."Column No." := ColumnNo;
        DataExchField."Node ID" := NodeId;
        DataExchField."Parent Node ID" := ParentNodeId;
        DataExchField."Data Exch. Line Def Code" := LineDefCode;
        DataExchField.Insert();
        if Value <> '' then
            DataExchField.SetValue(Value);
    end;

    internal procedure ExchMapping(var Mapping: Record "Copy Table Mapping ori"; MappingCode: Code[20]; DefCode: Code[20]; LineDefCode: Code[20])
    begin
        Clear(Mapping);
        Mapping.Init();
        Mapping.ID := CreateGuid();
        Mapping.Code := MappingCode;
        Mapping.Validate("Source Kind", Mapping."Source Kind"::"Data Exchange Line");
        Mapping."Data Exch. Def Code" := DefCode;
        Mapping."Data Exch. Line Def Code" := LineDefCode;
        Mapping.Validate("Destination Table ID", Database::"Copy Exch Target ori");
        Mapping."Match Strategy" := Mapping."Match Strategy"::Fields;
        Mapping."Match Fields" := 'Code';
        Mapping."Conflict Mode" := Mapping."Conflict Mode"::InsertOrModify;
        Mapping."Batch Size" := 500;
        Mapping.Insert(true);
    end;

    internal procedure ExchRule(Mapping: Record "Copy Table Mapping ori"; Column: Integer; DestinationFieldNo: Integer; ParentKey: Integer; ParentCode: Text; ParentField: Text)
    var
        Rule: Record "Copy Field Rule ori";
    begin
        Rule.Init();
        Rule."Mapping ID" := Mapping.ID;
        Rule."Destination Field ID" := DestinationFieldNo;
        Rule."Source Field ID" := Column;
        if ParentKey = 1 then begin
            Rule.Transform := Rule.Transform::ParentKey;
            Rule."Argument 1" := CopyStr(ParentCode, 1, MaxStrLen(Rule."Argument 1"));
            Rule."Argument 2" := CopyStr(ParentField, 1, MaxStrLen(Rule."Argument 2"));
        end else
            Rule.Transform := Rule.Transform::Copy;
        Rule."Sequence No." := 1;
        Rule.Insert(true);
    end;

    internal procedure ExchDeleteRule(Mapping: Record "Copy Table Mapping ori"; Column: Integer)
    var
        Rule: Record "Copy Field Rule ori";
    begin
        Rule.SetRange("Mapping ID", Mapping.ID);
        Rule.SetRange("Source Field ID", Column);
        Rule.DeleteAll(true);
    end;

    internal procedure ExchCleanup()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Issue: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori";
        KeyMap: Record Origo.Bifrost.Orchestrator."Copy Key Map ori";
        DataExch: Record "Data Exch.";
        DataExchField: Record "Data Exch. Field";
        DataExchDef: Record "Data Exch. Def";
        LineDef: Record "Data Exch. Line Def";
        ColumnDef: Record "Data Exch. Column Def";
        Target: Record "Copy Exch Target ori";
    begin
        Mapping.SetRange("Source Table ID", Database::"Data Exch. Field");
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
        Mapping.SetCurrentKey("Parent Source Table ID");
        while Mapping.FindLast() do
            Mapping.Delete(true);
        Mapping.Reset();
        DataExchDef.SetFilter(Code, 'T353*');
        DataExchDef.SetRange(Code);
        DataExch.SetFilter("Data Exch. Def Code", 'T353*');
        if DataExch.FindSet() then
            repeat
                DataExchField.SetRange("Data Exch. No.", DataExch."Entry No.");
                DataExchField.DeleteAll();
            until DataExch.Next() = 0;
        DataExch.DeleteAll(true);
        ColumnDef.SetFilter("Data Exch. Def Code", 'T353*');
        ColumnDef.DeleteAll();
        LineDef.SetFilter("Data Exch. Def Code", 'T353*');
        LineDef.DeleteAll();
        DataExchDef.SetFilter(Code, 'T353*');
        DataExchDef.DeleteAll();
        Target.DeleteAll();
        Commit();
    end;

    local procedure DeleteFixtureMappings(var Mapping: Record "Copy Table Mapping ori")
    begin
        Mapping.SetCurrentKey("Parent Source Table ID");
        while Mapping.FindLast() do
            Mapping.Delete(true);
    end;

    local procedure NativeCountMessages(): Integer
    var
        Metadata: Record AllObjWithCaption;
        Messages: RecordRef;
        Result: Integer;
    begin
        // Foundation keeps the table internal; inspect its count without consuming internals.
        Metadata.SetRange("Object Type", Metadata."Object Type"::Table);
        Metadata.SetRange("Object Name", 'Message ori');
        Metadata.FindFirst();
        Messages.Open(Metadata."Object ID");
        Result := Messages.Count();
        Messages.Close();
        exit(Result);
    end;

    local procedure NativeSetup(var Mapping: Record "Copy Table Mapping ori"; Rows: Integer)
    var
        Source: Record "Copy Marker Source ori";
        Index: Integer;
    begin
        NativeCleanup();
        for Index := 1 to Rows do begin
            Source.Init();
            Source."No." := Index;
            Source.Value := 'ZX-LEAK-' + Format(Index, 0, 9);
            Source.Amount := Index;
            Source.Insert();
        end;
        CreateMapping(Mapping, Database::"Copy Marker Source ori", Database::"Copy Marker Target ori", 0, false);
        Commit();
    end;

    local procedure NativeCleanup()
    var
        Mapping: Record "Copy Table Mapping ori";
        Source: Record "Copy Marker Source ori";
        SourceLine: Record "Copy Marker Line Source ori";
        TargetLine: Record "Copy Marker Line Target ori";
        Target: Record "Copy Marker Target ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Issue: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori";
        KeyMap: Record Origo.Bifrost.Orchestrator."Copy Key Map ori";
    begin
        Mapping.SetFilter("Source Table ID", '%1|%2', Database::"Copy Marker Source ori", Database::"Copy Marker Line Source ori");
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
        DeleteFixtureMappings(Mapping);
        SourceLine.DeleteAll();
        TargetLine.DeleteAll();
        Source.DeleteAll();
        Target.DeleteAll();
        Commit();
    end;

    local procedure NativeOrderSource()
    var
        Source: Record "Copy Marker Source ori";
        Index: Integer;
        OrderedId: Guid;
    begin
        // Set deterministic ascending SystemIds before the batch test, never expose them in results.
        Source.DeleteAll();
        for Index := 1 to 5 do begin
            Source.Init();
            Source."No." := Index;
            Source.Value := 'ZX-LEAK-' + Format(Index, 0, 9);
            Evaluate(OrderedId, '00000000-0000-0000-0000-00000000000' + Format(Index, 0, 9));
            Source.SystemId := OrderedId;
            Source.Insert(false, true);
        end;
    end;

    local procedure NativeNoRules(EntryPoint: Integer)
    var
        Mapping: Record "Copy Table Mapping ori";
        Rule: Record "Copy Field Rule ori";
        Target: Record "Copy Marker Target ori";
        Job: Record "Job Queue Entry";
        Task: Codeunit "Copy Table Task ori";
    begin
        NativeSetup(Mapping, 1);
        Rule.SetRange("Mapping ID", Mapping.ID);
        Rule.DeleteAll(true);
        Commit();
        case EntryPoint of
            1: asserterror Mapping.CopyTableData(true);
            2: asserterror Task.StartDataTransfer();
            3: begin
                Job."Record ID to Process" := Mapping.RecordId();
                asserterror Codeunit.Run(Codeunit::"Copy Table Job Queue ori", Job);
            end;
        end;
        Assert.ExpectedError('ORI-COPY-NoFieldRules');
        Assert.IsTrue(Target.IsEmpty(), 'Empty mapping writes nothing');
        NativeCleanup();
    end;

    local procedure NativeAssertSafe(RunId: Guid)
    var
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Issue: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori";
        Row: RecordRef;
        Index: Integer;
    begin
        CopyRun.Get(RunId);
        Row.GetTable(CopyRun);
        for Index := 1 to Row.FieldCount() do
            Assert.IsFalse(Format(Row.FieldIndex(Index).Value, 0, 9).Contains('ZX-LEAK-'), 'No marker in run');
        Issue.SetRange("Run ID", RunId);
        if Issue.FindSet() then
            repeat
                Row.GetTable(Issue);
                for Index := 1 to Row.FieldCount() do
                    Assert.IsFalse(Format(Row.FieldIndex(Index).Value, 0, 9).Contains('ZX-LEAK-'), 'No marker in issues');
            until Issue.Next() = 0;
    end;

    local procedure NativeBoundaryCase(Action: Integer; LastBatch: Boolean)
    var
        Mapping: Record "Copy Table Mapping ori";
        ValueMap: Record "Copy Value Map ori";
        Entry: Record "Copy Value Map Entry ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Target: Record "Copy Marker Target ori";
        KeyMap: Record Origo.Bifrost.Orchestrator."Copy Key Map ori";
        Engine: Codeunit "Internal Copy Table ori";
        Bound: Codeunit "Data Copy Tests ori";
        EmptyId: Guid;
    begin
        NativeSetup(Mapping, 3);
        Mapping."Batch Size" := 1;
        if LastBatch then
            Mapping."Batch Size" := 3;
        Mapping.Modify(true);
        if Action = 4 then begin
            ValueMap.Init();
            ValueMap."Mapping ID" := Mapping.ID;
            ValueMap.Code := 'X283-BOUNDARY';
            ValueMap.Insert(true);
            Entry.Init();
            Entry."Mapping ID" := Mapping.ID;
            Entry.Code := ValueMap.Code;
            Entry."From" := 'X283-FROM';
            Entry."To" := 'X283-INITIAL';
            Entry.Insert(true);
        end;
        Commit();
        Bound.NativeSetBoundary(Mapping.ID, Action);
        BindSubscription(Bound);
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        UnbindSubscription(Bound);
        Assert.AreEqual(CopyRun.Status::Stopped, CopyRun.Status, 'Boundary stop recorded');
        if Action = 6 then
            Assert.AreEqual(CopyRun."Issue Code"::SetupModeRequired, CopyRun."Issue Code", 'Source protection requires setup at the boundary');
        if LastBatch then
            Assert.AreEqual(3, Target.Count(), 'Last batch committed')
        else
            Assert.AreEqual(1, Target.Count(), 'First batch committed');
        KeyMap.Get(Mapping.ID, EmptyId);
        Assert.IsFalse(IsNullGuid(KeyMap.Checkpoint), 'Checkpoint preserved');
        Mapping.Get(Mapping.ID);
        Assert.AreEqual(0DT, Mapping."Last Copy Time", 'Stopped run not stamped');
        NativeCleanup();
    end;

    /// <summary>Configures the existing two-user seam for this test instance only.</summary>
    procedure NativeSetCaller(Caller: Guid)
    begin
        NativeCaller := Caller;
    end;

    /// <summary>Configures a change through the real batch-boundary event.</summary>
    procedure NativeSetBoundary(MappingId: Guid; Action: Integer)
    begin
        BoundaryMapping := MappingId;
        BoundaryAction := Action;
        NativeRestrictTarget := false;
        NativeRestrictSource := false;
        NativeReadRestrictTarget := false;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Copy Mapping Check ori", 'OnBeforeGetCallerUserSecurityId', '', false, false)]
    local procedure NativeCallerSeam(var CallerUserSecurityId: Guid)
    begin
        if not IsNullGuid(NativeCaller) then
            CallerUserSecurityId := NativeCaller;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Internal Copy Table ori", 'OnAfterCopyBatch', '', false, false)]
    local procedure NativeBatchBoundary(MappingId: Guid; RunId: Guid; BatchNo: Integer)
    var
        Mapping: Record "Copy Table Mapping ori";
        Rule: Record "Copy Field Rule ori";
        Entry: Record "Copy Value Map Entry ori";
    begin
        if (MappingId <> BoundaryMapping) or (BatchNo <> 1) then
            exit;
        // #354: delete the Data Exch. header inside the atomic write, without a commit, so the next batch check sees it gone.
        if BoundaryAction = 9 then begin
            DeleteBoundaryEntry();
            exit;
        end;
        Mapping.Get(MappingId);
        case BoundaryAction of
            1:
                begin
                    Mapping.Blocked := true;
                    Mapping.Modify(true);
                end;
            2:
                begin
                    Rule.Get(MappingId, 2);
                    Rule."Validate Field" := Rule."Validate Field"::No;
                    Rule.Modify(true);
                end;
            3:
                begin
                    Mapping.Description := 'X283-CHANGED';
                    Mapping.Modify(true);
                end;
            4:
                begin
                    Entry.Get(MappingId, 'X283-BOUNDARY', 'X283-FROM');
                    Entry."To" := 'X283-CHANGED';
                    Entry.Modify(true);
                end;
            5:
                NativeRestrictTarget := true;
            6:
                NativeRestrictSource := true;
            7:
                NativeCompeteBetweenBatches(MappingId, RunId);
            8:
                ClassifierFailure := true;
        end;
        Commit();
    end;


    [EventSubscriber(ObjectType::Table, Database::Origo.Bifrost."Message Argument ori", 'OnAfterIsTableWriteRestrictedForDataRecords', '', false, false)]
    local procedure NativeTargetPolicy(TableNo: Integer; Force: Boolean; var IsRestricted: Boolean)
    begin
        if NativeRestrictTarget and (TableNo = Database::"Copy Marker Target ori") then
            IsRestricted := true;
    end;

    /// <summary>#283 AC4: duplicate primary keys produce a coded aggregate without values.</summary>
    [Test]
    procedure AC283_AC4_DuplicateKey()
    begin
        NativeFailureCase(1);
    end;

    /// <summary>#283 AC4: bad transformed scalar text is caught as Conversion.</summary>
    [Test]
    procedure AC283_AC4_Conversion()
    begin
        NativeFailureCase(2);
    end;

    /// <summary>#283 AC4: a missing related row produces the RelatedRecord aggregate.</summary>
    [Test]
    procedure AC283_AC4_RelatedRecord()
    begin
        NativeFailureCase(3);
    end;

    /// <summary>#283 AC10 edge: trial catches expansion beyond the target length without a write.</summary>
    [Test]
    procedure AC283_AC10_TrialLength()
    var
        Mapping: Record "Copy Table Mapping ori";
        Source: Record "Copy Marker Source ori";
        Target: Record "Copy Marker Target ori";
        Rule: Record "Copy Field Rule ori";
        TempIssues: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori" temporary;
        Engine: Codeunit "Internal Copy Table ori";
        WouldInsert: Integer;
        WouldModify: Integer;
        WouldSkip: Integer;
    begin
        NativeSetup(Mapping, 1);
        Source.Get(1);
        Source.Value := PadStr('ZX-LEAK-', 100, 'X');
        Source.Modify();
        Rule.Get(Mapping.ID, 2);
        Rule.Transform := Rule.Transform::Template;
        Rule."Argument 1" := '{value}{value}';
        Rule.Modify(true);
        Commit();
        Engine.Preview(Mapping.ID, false, false, WouldInsert, WouldModify, WouldSkip, TempIssues);
        Assert.AreEqual(1, WouldInsert, 'Simulate counts without conversion');
        Assert.IsTrue(TempIssues.IsEmpty(), 'Simulate does not execute the transform');
        Engine.Preview(Mapping.ID, true, false, WouldInsert, WouldModify, WouldSkip, TempIssues);
        Assert.AreEqual(0, WouldInsert, 'Invalid trial row not counted');
        Assert.AreEqual(1, TempIssues.Count(), 'Trial captures one conversion issue');
        TempIssues.FindFirst();
        Assert.AreEqual(TempIssues.Code::Conversion, TempIssues.Code, 'Conversion aggregate');
        Assert.IsTrue(Target.IsEmpty(), 'Trial never writes');
        NativeCleanup();
    end;

    /// <summary>#283 AC5: execute rechecks the actual missing target-write permission.</summary>
    [Test]
    procedure AC283_AC5_NoWritePermission()
    begin
        NativePermissionCase(1);
    end;

    /// <summary>#283 AC5: execute rechecks the actual missing source-read permission.</summary>
    [Test]
    procedure AC283_AC5_NoReadPermission()
    begin
        NativePermissionCase(2);
    end;

    /// <summary>#283 AC8: KeyMap writes a target with no target read permission.</summary>
    [Test]
    procedure AC283_AC8_WriteOnlyTarget()
    begin
        NativePermissionCase(3);
    end;

    /// <summary>#283 AC6: run-all skips mappings belonging to the other caller.</summary>
    [Test]
    procedure AC283_AC6_RunAllSkipsForeign()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        Bound: Codeunit "Data Copy Tests ori";
        Task: Codeunit "Copy Table Task ori";
    begin
        NativeSetup(Mapping, 1);
        Bound.NativeSetCaller(CreateGuid());
        BindSubscription(Bound);
        Task.StartDataTransfer();
        UnbindSubscription(Bound);
        Assert.IsTrue(Target.IsEmpty(), 'Foreign mappings excluded from run-all');
        NativeCleanup();
    end;

    /// <summary>#283 AC6: the Job Queue start rejects a different caller before copying.</summary>
    [Test]
    procedure AC283_AC6_ForeignJobStart()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        Entry: Record "Job Queue Entry";
        Bound: Codeunit "Data Copy Tests ori";
    begin
        NativeSetup(Mapping, 1);
        Entry."Record ID to Process" := Mapping.RecordId();
        Bound.NativeSetCaller(CreateGuid());
        BindSubscription(Bound);
        asserterror Codeunit.Run(Codeunit::"Copy Table Job Queue ori", Entry);
        Assert.ExpectedError('ORI-COPY-NotFound');
        UnbindSubscription(Bound);
        Assert.IsTrue(Target.IsEmpty(), 'Foreign Job Queue wrote nothing');
        NativeCleanup();
    end;

    /// <summary>#283 AC6: enqueue records the caller as the job user; the test cancels its demo job immediately.</summary>
    [Test]
    procedure AC283_AC6_EnqueueCaller()
    var
        Mapping: Record "Copy Table Mapping ori";
        Entry: Record "Job Queue Entry";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Engine: Codeunit "Internal Copy Table ori";
        JobId: Guid;
        TaskId: Guid;
        Started: DateTime;
        TaskPublished: Boolean;
        RunCompleted: Boolean;
    begin
        NativeSetup(Mapping, 0);
        JobId := Engine.Enqueue(Mapping.ID);
        Entry.Get(JobId);
        Assert.AreEqual(UserId(), Entry."User ID", 'Enqueue job user is the caller');
        Assert.AreEqual(Mapping.RecordId(), Entry."Record ID to Process", 'Job bound to owned mapping');
        Assert.AreEqual(Entry.Status::Ready, Entry.Status, 'Empty-source job is ready');
        Assert.IsFalse(IsNullGuid(Entry."System Task ID"), 'Enqueue creates a scheduled task');
        TaskId := Entry."System Task ID";
        // The platform sees the task after commit; an empty job may finish before the next probe.
        Commit();
        Started := CurrentDateTime();
        CopyRun.SetRange("Mapping ID", Mapping.ID);
        CopyRun.SetRange(Status, CopyRun.Status::Completed);
        repeat
            TaskPublished := TaskScheduler.TaskExists(TaskId);
            RunCompleted := not CopyRun.IsEmpty();
            if not (TaskPublished or RunCompleted) then
                Sleep(50);
        until TaskPublished or RunCompleted or (CurrentDateTime() - Started > 10000);
        Assert.IsTrue(TaskPublished or RunCompleted, 'The committed platform task exists or has completed the owned copy');
        if Entry.Get(JobId) then begin
            Entry.SetStatus(Entry.Status::"On Hold");
            Entry.Delete(true);
        end;
        Commit();
        NativeCleanup();
    end;

    /// <summary>#283 AC7 edge: resume cannot overlap an existing active run.</summary>
    [Test]
    procedure AC283_AC7_ActiveResumeRefused()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        KeyMap: Record Origo.Bifrost.Orchestrator."Copy Key Map ori";
        Engine: Codeunit "Internal Copy Table ori";
        ResumeId: Guid;
    begin
        NativeSetup(Mapping, 1);
        CopyRun.Init();
        CopyRun.ID := CreateGuid();
        ResumeId := CopyRun.ID;
        CopyRun."Mapping ID" := Mapping.ID;
        CopyRun.Version := Mapping.Version;
        CopyRun.Status := CopyRun.Status::Failed;
        CopyRun.Insert();
        KeyMap.Init();
        KeyMap."Mapping ID" := Mapping.ID;
        KeyMap."Run ID" := ResumeId;
        KeyMap.Insert();
        CopyRun.ID := CreateGuid();
        CopyRun.Status := CopyRun.Status::Running;
        NativeStampActiveSession(CopyRun);
        CopyRun.Insert();
        Commit();
        asserterror Engine.Execute(Mapping.ID, ResumeId, false, CopyRun);
        Assert.ExpectedError('ORI-COPY-Blocked');
        CopyRun.Get(ResumeId);
        Assert.AreEqual(CopyRun.Status::Failed, CopyRun.Status, 'Resume run unchanged');
        NativeCleanup();
    end;

    /// <summary>PR326: an unlisted live API session retains its checkpoint between committed batches.</summary>
    [Test]
    procedure AC285_UnlistedLiveSessionProtected()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Target: Record "Copy Marker Target ori";
        Subscriber: Codeunit "Data Copy Tests ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
    begin
        NativeSetup(Mapping, 3);
        Mapping."Batch Size" := 1;
        Mapping.Modify(true);
        Commit();
        Subscriber.NativeSetUnlistedSession(Mapping.ID);
        BindSubscription(Subscriber);
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        UnbindSubscription(Subscriber);
        Assert.AreEqual(1, Subscriber.NativeGetCompetingCalls(), 'Second invocation ran between committed batches');
        Assert.IsTrue(IsNullGuid(CopyRun."Session Unique ID"), 'Run was recorded without an Active Session row');
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Original run completes');
        Assert.AreEqual(3, CopyRun.Inserted, 'Every batch belongs to the original run');
        Assert.AreEqual(3, Target.Count(), 'No row lost or duplicated');
        CopyRun.SetRange("Mapping ID", Mapping.ID);
        Assert.AreEqual(1, CopyRun.Count(), 'No replacement run was created');
        NativeCleanup();
    end;

    /// <summary>PR326: a dead unlisted session can still be recovered.</summary>
    [Test]
    procedure AC285_UnlistedDeadSessionRecovered()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Orphan: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
    begin
        NativeSetup(Mapping, 1);
        Orphan.Init();
        Orphan.ID := CreateGuid();
        Orphan."Mapping ID" := Mapping.ID;
        Orphan.Version := Mapping.Version;
        Orphan.Status := Orphan.Status::Running;
        Orphan."Session ID" := -1;
        Orphan."Server Instance ID" := ServiceInstanceId();
        Orphan.Insert();
        Commit();
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Orphan.Get(Orphan.ID);
        Assert.AreEqual(Orphan.Status::Stopped, Orphan.Status, 'Dead unlisted run recovered');
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Replacement completed');
        NativeCleanup();
    end;

    /// <summary>PR326: an unlisted session on another NST cannot be declared dead by a local probe.</summary>
    [Test]
    procedure AC285_UnlistedRemoteSessionProtected()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Orphan: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
    begin
        NativeSetup(Mapping, 1);
        Orphan.Init();
        Orphan.ID := CreateGuid();
        Orphan."Mapping ID" := Mapping.ID;
        Orphan.Version := Mapping.Version;
        Orphan.Status := Orphan.Status::Running;
        Orphan."Session ID" := SessionId();
        Orphan."Server Instance ID" := -1;
        Orphan.Insert();
        Commit();
        asserterror Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Assert.ExpectedError('ORI-COPY-Blocked');
        Orphan.Get(Orphan.ID);
        Assert.AreEqual(Orphan.Status::Running, Orphan.Status, 'Unknown remote owner remains protected');
        NativeCleanup();
    end;

    /// <summary>Configures absence from Active Session for a real batch-boundary competitor.</summary>
    procedure NativeSetUnlistedSession(MappingId: Guid)
    begin
        NativeSetBoundary(MappingId, 7);
        NativeUnlistedSession := true;
        NativeCompetingCalls := 0;
    end;

    /// <summary>Returns how many competing invocations were exercised by the boundary subscriber.</summary>
    procedure NativeGetCompetingCalls(): Integer
    begin
        exit(NativeCompetingCalls);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Internal Copy Table ori", 'OnAfterFindRunSession', '', false, false)]
    local procedure NativeUnlistedSessionSeam(ServerInstanceId: Integer; RunSessionId: Integer; var Found: Boolean; var SessionUniqueId: Guid)
    begin
        if not NativeUnlistedSession then
            exit;
        Found := false;
        Clear(SessionUniqueId);
    end;

    local procedure NativeCompeteBetweenBatches(MappingId: Guid; RunId: Guid)
    var
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        KeyMap: Record Origo.Bifrost.Orchestrator."Copy Key Map ori";
        Engine: Codeunit "Internal Copy Table ori";
        CheckpointId: Guid;
        EmptyId: Guid;
    begin
        KeyMap.Get(MappingId, EmptyId);
        CheckpointId := KeyMap.Checkpoint;
        Assert.IsFalse(IsNullGuid(CheckpointId), 'First batch committed its checkpoint');
        BoundaryAction := 0;
        asserterror Engine.Execute(MappingId, EmptyId, false, CopyRun);
        Assert.ExpectedError('ORI-COPY-Blocked');
        CopyRun.Get(RunId);
        Assert.AreEqual(CopyRun.Status::Running, CopyRun.Status, 'Live original owner remains Running');
        KeyMap.Get(MappingId, EmptyId);
        Assert.AreEqual(RunId, KeyMap."Run ID", 'Checkpoint still owned by original run');
        Assert.AreEqual(CheckpointId, KeyMap.Checkpoint, 'Competing request did not reset the checkpoint');
        NativeCompetingCalls += 1;
    end;

    /// <summary>PR312 F2: loss of source access between batches stops before another source scan.</summary>
    [Test]
    procedure AC283_SourcePolicyBoundary()
    begin
        NativeBoundaryCase(6, false);
    end;

    [EventSubscriber(ObjectType::Table, Database::Origo.Bifrost."Message Argument ori", 'OnAfterIsTableReadRestrictedForDataRecords', '', false, false)]
    local procedure NativeSourcePolicy(TableNo: Integer; var IsRestricted: Boolean)
    begin
        if BoundaryFailure and (TableNo = Database::"Copy Marker Line Source ori") then
            Error('CLASSIFIER_348 ZX-CLASSIFIER-348');
        if NativeRestrictSource and (TableNo = Database::"Copy Marker Source ori") then
            IsRestricted := true;
        // #338: read-restrict the copy target only. NativeRestrictTarget stays the write-restriction flag.
        if NativeReadRestrictTarget and (TableNo = Database::"Copy Marker Target ori") then
            IsRestricted := true;
    end;

    /// <summary>PR312 F2: a committed orphaned run resumes from its last successful batch.</summary>
    [Test]
    procedure AC283_InterruptedRunResumes()
    begin
        NativeInterruptedResume(false);
    end;

    /// <summary>PR312 F2: an NST restart may reuse session numbers but never the session unique ID.</summary>
    [Test]
    procedure AC283_ReusedSessionResumes()
    begin
        NativeInterruptedResume(true);
    end;

    local procedure NativeInterruptedResume(ReusedSession: Boolean)
    var
        Mapping: Record "Copy Table Mapping ori";
        Source: Record "Copy Marker Source ori";
        Target: Record "Copy Marker Target ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        KeyMap: Record Origo.Bifrost.Orchestrator."Copy Key Map ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
        ResumeId: Guid;
        CheckpointId: Guid;
    begin
        // Given one committed batch followed by an interrupted Running run.
        NativeSetup(Mapping, 5);
        NativeOrderSource();
        Mapping."Batch Size" := 2;
        Mapping."Validate Fields" := true;
        Mapping.Modify(true);
        Source.Get(4);
        Source.Value := 'ZX-LEAK-VALIDATE-4';
        Source.Modify();
        Commit();
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Assert.AreEqual(CopyRun.Status::Failed, CopyRun.Status, 'Interrupted fixture has committed first batch');
        Assert.AreEqual(2, Target.Count(), 'Two rows committed before interruption');
        KeyMap.Get(Mapping.ID, EmptyId);
        CheckpointId := KeyMap.Checkpoint;
        Assert.IsFalse(IsNullGuid(CheckpointId), 'Committed checkpoint exists');
        ResumeId := CopyRun.ID;
        CopyRun.Status := CopyRun.Status::Running;
        CopyRun."Session ID" := -1;
        if ReusedSession then
            NativeStampActiveSession(CopyRun);
        CopyRun."Session Unique ID" := CreateGuid();
        CopyRun.Modify();
        Source.Value := 'Fixed';
        Source.Modify();
        Commit();
        // When its owner resumes, the dead session is recovered without replaying the first batch.
        Engine.Execute(Mapping.ID, ResumeId, false, CopyRun);
        Assert.AreEqual(ResumeId, CopyRun.ID, 'Original run resumed');
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Orphaned run completed');
        Assert.AreEqual(5, Target.Count(), 'All five rows present');
        Assert.AreEqual(5, CopyRun.Inserted, 'Committed rows counted exactly once');
        Assert.AreEqual(3, CopyRun.Batches, 'Only remaining batches executed');
        Assert.AreEqual(SessionId(), CopyRun."Session ID", 'Resume takes session ownership');
        Assert.AreEqual(ServiceInstanceId(), CopyRun."Server Instance ID", 'Resume takes server ownership');
        NativeCleanup();
    end;

    /// <summary>PR312 F2: a new run closes an orphan but refuses a live session.</summary>
    [Test]
    procedure AC283_InterruptedRunReplaced()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Orphan: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Target: Record "Copy Marker Target ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
    begin
        NativeSetup(Mapping, 1);
        Orphan.Init();
        Orphan.ID := CreateGuid();
        Orphan."Mapping ID" := Mapping.ID;
        Orphan.Version := Mapping.Version;
        Orphan.Status := Orphan.Status::Running;
        NativeStampActiveSession(Orphan);
        Orphan.Insert();
        Commit();
        asserterror Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Assert.ExpectedError('ORI-COPY-Blocked');
        Orphan.Get(Orphan.ID);
        Assert.AreEqual(Orphan.Status::Running, Orphan.Status, 'Live run protected');
        Orphan."Session ID" := -1;
        Orphan.Modify();
        Commit();
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Orphan.Get(Orphan.ID);
        Assert.AreEqual(Orphan.Status::Stopped, Orphan.Status, 'Orphan closed');
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'New run completes');
        Assert.AreNotEqual(Orphan.ID, CopyRun.ID, 'New run has its own identity');
        Assert.AreEqual(1, Target.Count(), 'Mapping is usable again');
        NativeCleanup();
    end;

    local procedure NativeStampActiveSession(var CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori")
    var
        ActiveSession: Record "Active Session";
    begin
        ActiveSession.SetLoadFields("Session Unique ID");
        ActiveSession.Get(ServiceInstanceId(), SessionId());
        CopyRun."Session ID" := SessionId();
        CopyRun."Server Instance ID" := ServiceInstanceId();
        CopyRun."Session Unique ID" := ActiveSession."Session Unique ID";
    end;

    /// <summary>#283 AC8: a header/line tree resolves generated parent keys and is idempotent.</summary>
    [Test]
    procedure AC283_AC8_ParentKeyTree()
    var
        Header: Record "Copy Table Mapping ori";
        Line: Record "Copy Table Mapping ori";
        Rule: Record "Copy Field Rule ori";
        SourceLine: Record "Copy Marker Line Source ori";
        TargetHeader: Record "Copy Marker Target ori";
        TargetLine: Record "Copy Marker Line Target ori";
        Task: Codeunit "Copy Table Task ori";
        GeneratedNo: Integer;
    begin
        NativeSetup(Header, 1);
        Header.Code := 'X283-HEADER';
        Header."Match Strategy" := Header."Match Strategy"::KeyMap;
        Header.Modify(true);
        Rule.Get(Header.ID, 1);
        Rule.Transform := Rule.Transform::AutoIncrement;
        Rule."Source Field ID" := 0;
        Rule.Modify(true);
        TargetHeader.Init();
        TargetHeader."No." := 500;
        TargetHeader.Insert();
        SourceLine.Init();
        SourceLine."No." := 1;
        SourceLine."Parent No." := 1;
        SourceLine.Value := 'ZX-LEAK-LINE';
        SourceLine.Insert();
        CreateMapping(Line, Database::"Copy Marker Line Source ori", Database::"Copy Marker Line Target ori", Database::"Copy Marker Source ori", false);
        Line.Code := 'X283-LINE';
        Line."Match Strategy" := Line."Match Strategy"::KeyMap;
        Line.Modify(true);
        Rule.Get(Line.ID, 1);
        Rule.Transform := Rule.Transform::AutoIncrement;
        Rule."Source Field ID" := 0;
        Rule.Modify(true);
        Rule.Get(Line.ID, 4);
        Rule.Transform := Rule.Transform::ParentKey;
        Rule."Argument 1" := Header.Code;
        Rule."Argument 2" := '1';
        Rule.Modify(true);
        Commit();
        Task.StartDataTransfer();
        TargetHeader.FindLast();
        GeneratedNo := TargetHeader."No.";
        Assert.IsTrue(GeneratedNo > 500, 'Generated key differs from source key');
        TargetLine.FindFirst();
        Assert.AreEqual(GeneratedNo, TargetLine."Parent No.", 'Child points at generated header');
        Task.StartDataTransfer();
        Assert.AreEqual(2, TargetHeader.Count(), 'Second run inserts no header');
        Assert.AreEqual(1, TargetLine.Count(), 'Second run inserts no line');
        TargetLine.FindFirst();
        Assert.AreEqual(GeneratedNo, TargetLine."Parent No.", 'Parent key remains stable');
        NativeCleanup();
    end;

    local procedure NativeFailureCase(CaseNo: Integer)
    var
        Mapping: Record "Copy Table Mapping ori";
        Source: Record "Copy Marker Source ori";
        Target: Record "Copy Marker Target ori";
        Rule: Record "Copy Field Rule ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
        TransformCode: Code[20];
        ExpectedCode: Enum "Copy Issue Code ori";
    begin
        NativeSetup(Mapping, 1);
        case CaseNo of
            1: begin
                Target.Init();
                Target."No." := 1;
                Target.Insert();
                Mapping."Conflict Mode" := Mapping."Conflict Mode"::InsertOnly;
                Mapping.Modify(true);
                ExpectedCode := ExpectedCode::DuplicateKey;
            end;
            2: begin
                TransformCode := CreateSwapRule();
                Rule.Get(Mapping.ID, 3);
                Rule."Source Field ID" := 2;
                Rule.Transform := Rule.Transform::BCRule;
                Rule."BC Transformation Rule" := TransformCode;
                Rule.Modify(true);
                ExpectedCode := ExpectedCode::Conversion;
            end;
            3: begin
                Source.Get(1);
                Source."Parent No." := 999;
                Source.Modify();
                Rule.Get(Mapping.ID, 4);
                Rule."Require Related" := true;
                Rule.Modify(true);
                ExpectedCode := ExpectedCode::RelatedRecord;
            end;
        end;
        Commit();
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Assert.AreEqual(CopyRun.Status::Failed, CopyRun.Status, 'Failure recorded');
        Assert.AreEqual(ExpectedCode, CopyRun."Issue Code", 'Stable aggregate code');
        NativeAssertSafe(CopyRun.ID);
        NativeCleanup();
        if TransformCode <> '' then
            DeleteRule(TransformCode);
        Commit();
    end;

    local procedure NativePermissionCase(CaseNo: Integer)
    var
        Mapping: Record "Copy Table Mapping ori";
        Rule: Record "Copy Field Rule ori";
        Source: Record "Copy Marker Source ori";
        Target: Record "Copy Marker Target ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
        CanRead: Boolean;
        CanWrite: Boolean;
        CanReadTarget: Boolean;
    begin
        NativeSetup(Mapping, 1);
        Mapping."Match Strategy" := Mapping."Match Strategy"::KeyMap;
        Mapping.Modify(true);
        Rule.Get(Mapping.ID, 1);
        Rule.Transform := Rule.Transform::AutoIncrement;
        Rule."Source Field ID" := 0;
        Rule.Modify(true);
        Commit();
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetExactPermissionSet('BIFROST Full ori');
        LowerPermissions.AddPermissionSet('BIFROST API ori');
        LowerPermissions.AddPermissionSet('BIFROST Orchestr ori');
        LowerPermissions.AddPermissionSet('BIFROST CopyExec ori');
        if CaseNo <> 2 then
            LowerPermissions.AddPermissionSet('Copy Marker Read ori');
        if CaseNo <> 1 then
            LowerPermissions.AddPermissionSet('Copy Marker Wr ori');
        CanRead := Source.ReadPermission();
        CanWrite := Target.WritePermission();
        CanReadTarget := Target.ReadPermission();
        Commit();
        if CaseNo = 3 then
            Engine.Execute(Mapping.ID, EmptyId, false, CopyRun)
        else begin
            asserterror Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
            Assert.ExpectedError('ORI-COPY-Policy');
        end;
        LowerPermissions.StopLoggingNAVPermissions();
        LowerPermissions.SetOutsideO365Scope();
        Assert.AreEqual(CaseNo <> 2, CanRead, 'Exact source-read fixture');
        Assert.AreEqual(CaseNo <> 1, CanWrite, 'Exact target-write fixture');
        Assert.IsFalse(CanReadTarget, 'No target read permission');
        if CaseNo = 3 then begin
            Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Write-only copy completed');
            Assert.AreEqual(1, Target.Count(), 'Write-only target inserted');
        end else
            Assert.IsTrue(Target.IsEmpty(), 'Denied copy wrote nothing');
        NativeCleanup();
    end;

    /// <summary>#283: repeats native acceptance cases under 1033 and restores the session language.</summary>
    [Test]
    procedure AC283_BilingualRegression1033()
    var
        SavedLanguage: Integer;
    begin
        SavedLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        AC283_AC1_NativeCopyThreeRows();
        AC283_AC2_AC3_HeaderOptions();
        AC283_AC2_RuleOverrides();
        AC283_AC3_ModifyOptions();
        AC283_AC4_AC9_StopResume();
        AC283_AC4_AC9_SkipRow();
        AC283_AC10_DryModes();
        AC283_AC6_ForeignCaller();
        AC283_AC7_BlockedBoundary();
        AC283_AC7_VersionBoundary();
        AC283_AC7_FinalBoundary();
        AC283_AC7_HeaderBoundary();
        AC283_AC7_ValueMapBoundary();
        AC283_AC5_PolicyBoundary();
        AC283_AC8_KeyMapRepeat();
        AC283_AC13_PageNoRules();
        AC283_AC13_RunAllNoRules();
        AC283_AC13_JobNoRules();
        AC283_OpenTransaction();
        AC283_AC4_DuplicateKey();
        AC283_AC4_Conversion();
        AC283_AC4_RelatedRecord();
        AC283_AC10_TrialLength();
        AC283_AC5_NoWritePermission();
        AC283_AC5_NoReadPermission();
        AC283_AC8_WriteOnlyTarget();
        AC283_AC6_RunAllSkipsForeign();
        AC283_AC6_ForeignJobStart();
        AC283_AC6_EnqueueCaller();
        AC283_AC7_ActiveResumeRefused();
        AC283_SourcePolicyBoundary();
        AC283_InterruptedRunResumes();
        AC283_ReusedSessionResumes();
        AC283_InterruptedRunReplaced();
        AC283_AC8_ParentKeyTree();
        GlobalLanguage(SavedLanguage);
    end;

    /// <summary>#283: repeats native acceptance cases under 1039 and restores the session language.</summary>
    [Test]
    procedure AC283_BilingualRegression1039()
    var
        SavedLanguage: Integer;
    begin
        SavedLanguage := GlobalLanguage();
        GlobalLanguage(1039);
        AC283_AC1_NativeCopyThreeRows();
        AC283_AC2_AC3_HeaderOptions();
        AC283_AC2_RuleOverrides();
        AC283_AC3_ModifyOptions();
        AC283_AC4_AC9_StopResume();
        AC283_AC4_AC9_SkipRow();
        AC283_AC10_DryModes();
        AC283_AC6_ForeignCaller();
        AC283_AC7_BlockedBoundary();
        AC283_AC7_VersionBoundary();
        AC283_AC7_FinalBoundary();
        AC283_AC7_HeaderBoundary();
        AC283_AC7_ValueMapBoundary();
        AC283_AC5_PolicyBoundary();
        AC283_AC8_KeyMapRepeat();
        AC283_AC13_PageNoRules();
        AC283_AC13_RunAllNoRules();
        AC283_AC13_JobNoRules();
        AC283_OpenTransaction();
        AC283_AC4_DuplicateKey();
        AC283_AC4_Conversion();
        AC283_AC4_RelatedRecord();
        AC283_AC10_TrialLength();
        AC283_AC5_NoWritePermission();
        AC283_AC5_NoReadPermission();
        AC283_AC8_WriteOnlyTarget();
        AC283_AC6_RunAllSkipsForeign();
        AC283_AC6_ForeignJobStart();
        AC283_AC6_EnqueueCaller();
        AC283_AC7_ActiveResumeRefused();
        AC283_SourcePolicyBoundary();
        AC283_InterruptedRunResumes();
        AC283_ReusedSessionResumes();
        AC283_InterruptedRunReplaced();
        AC283_AC8_ParentKeyTree();
        GlobalLanguage(SavedLanguage);
    end;

    /// <summary>AC1, AC9: the three Preview levels write nothing, report counts and never echo a marker; includeSystemIds is refused.</summary>
    [Test]
    procedure AC285_Preview_ThreeLevels_NoWrites_NoLeak()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        Response: JsonObject;
        Text: Text;
        Level: Text;
        Levels: List of [Text];
    begin
        MsgSetup(Mapping, 3);
        Levels.Add('schema');
        Levels.Add('simulate');
        Levels.Add('trial');
        foreach Level in Levels do begin
            Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", MsgRequest(Mapping.Code, Level));
            MsgAssertSuccess(Response);
            Response.WriteTo(Text);
            Assert.IsFalse(Text.Contains('ZX-LEAK'), 'No marker in Preview ' + Level);
            Assert.AreEqual(3, MsgGetInt(Response, 'expectedCount'), 'Rows in scope ' + Level);
        end;
        Assert.AreEqual(3, MsgGetCount(Response, 'wouldInsert'), 'Trial plans three inserts');
        Assert.IsTrue(Response.Contains('plan'), 'Trial returns the plan');
        Assert.IsTrue(Target.IsEmpty(), 'Preview wrote nothing');
        Response := MsgRequest(Mapping.Code, 'simulate');
        Response.Add('includeSystemIds', true);
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", Response);
        Response.WriteTo(Text);
        Assert.IsTrue(Text.Contains('includeSystemIds'), 'includeSystemIds is refused');
        MsgCleanup();
    end;

    /// <summary>AC-NFR: Preview, Run and Enqueue refuse a mapping without rules and write or enqueue nothing.</summary>
    [Test]
    procedure AC285_NoFieldRules_AllEntryPoints()
    var
        Mapping: Record "Copy Table Mapping ori";
        Rule: Record "Copy Field Rule ori";
        Target: Record "Copy Marker Target ori";
        Job: Record "Job Queue Entry";
        JobsBefore: Integer;
    begin
        MsgSetup(Mapping, 1);
        Rule.SetRange("Mapping ID", Mapping.ID);
        Rule.DeleteAll(true);
        Commit();
        Mapping.Get(Mapping.ID);
        Job.SetRange("Object ID to Run", Codeunit::"Copy Table Job Queue ori");
        JobsBefore := Job.Count();
        MsgAssertRefused(MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", MsgRequest(Mapping.Code, 'simulate')), 'NoFieldRules');
        MsgAssertRefused(MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", MsgConfirm(Mapping, 1)), 'NoFieldRules');
        MsgAssertRefused(MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", MsgConfirm(Mapping, 1)), 'NoFieldRules');
        Assert.IsTrue(Target.IsEmpty(), 'Nothing written');
        Assert.AreEqual(JobsBefore, Job.Count(), 'Nothing enqueued');
        MsgCleanup();
    end;

    /// <summary>AC2: Run and Enqueue refuse a Blocked mapping; Preview answers blocked true.</summary>
    [Test]
    procedure AC285_Blocked_RunAndEnqueueRefused_PreviewWorks()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        Job: Record "Job Queue Entry";
        Response: JsonObject;
        JobsBefore: Integer;
    begin
        MsgSetup(Mapping, 2);
        Mapping.Blocked := true;
        Mapping.Modify(true);
        Commit();
        Mapping.Get(Mapping.ID);
        Job.SetRange("Object ID to Run", Codeunit::"Copy Table Job Queue ori");
        JobsBefore := Job.Count();
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", MsgRequest(Mapping.Code, 'simulate'));
        MsgAssertSuccess(Response);
        Assert.IsTrue(MsgGetBool(Response, 'blocked'), 'Preview reports blocked');
        MsgAssertRefused(MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", MsgConfirm(Mapping, 2)), 'Blocked');
        MsgAssertRefused(MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", MsgConfirm(Mapping, 2)), 'Blocked');
        Assert.IsTrue(Target.IsEmpty(), 'Blocked wrote nothing');
        Assert.AreEqual(JobsBefore, Job.Count(), 'Blocked enqueued nothing');
        MsgCleanup();
    end;

    /// <summary>AC3: an edited mapping answers VersionChanged; a wrong expectedCount answers PreconditionFailed; nothing is written.</summary>
    [Test]
    procedure AC285_Version_And_ExpectedCount()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        Response: JsonObject;
        OldVersion: Integer;
    begin
        MsgSetup(Mapping, 2);
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", MsgRequest(Mapping.Code, 'simulate'));
        MsgAssertSuccess(Response);
        OldVersion := MsgGetInt(Response, 'version');
        Mapping.Get(Mapping.ID);
        Mapping."On Error" := Mapping."On Error"::SkipRow;
        Mapping.Modify(true);
        Commit();
        Response := MsgConfirm(Mapping, 2);
        Response.Replace('version', OldVersion);
        MsgAssertRefused(MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Response), 'VersionChanged');
        MsgAssertRefused(MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", Response), 'VersionChanged');
        Mapping.Get(Mapping.ID);
        MsgAssertRefused(MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", MsgConfirm(Mapping, 99)), 'expectedCount');
        Assert.IsTrue(Target.IsEmpty(), 'Nothing written');
        MsgCleanup();
    end;

    /// <summary>Happy path: Run copies, CopyRun.Get reads the run by id and by code, no marker anywhere.</summary>
    [Test]
    procedure AC285_Run_CopiesRows_RunGet_NoLeak()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        Response: JsonObject;
        RunResponse: JsonObject;
        RunId: Text;
        Text: Text;
    begin
        MsgSetup(Mapping, 3);
        Mapping.Get(Mapping.ID);
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", MsgConfirm(Mapping, 3));
        MsgAssertSuccess(Response);
        Response.WriteTo(Text);
        Assert.IsFalse(Text.Contains('ZX-LEAK'), 'No marker in Run');
        Assert.AreEqual('Completed', MsgGetText(Response, 'runStatus'), 'Run completed');
        Assert.AreEqual(3, MsgGetCount(Response, 'inserted'), 'Three inserts');
        Assert.AreEqual(3, Target.Count(), 'Three target rows');
        RunId := MsgGetText(Response, 'runId');
        RunResponse := MsgRequest('', '');
        RunResponse.Remove('code');
        RunResponse.Remove('level');
        RunResponse.Add('runId', RunId);
        RunResponse := MsgDispatch("Message Type ori"::"Orchestrator.CopyRun.Get", RunResponse);
        MsgAssertSuccess(RunResponse);
        RunResponse.WriteTo(Text);
        Assert.IsFalse(Text.Contains('ZX-LEAK'), 'No marker in CopyRun.Get');
        Assert.IsTrue(Text.Contains(RunId), 'Run found by id');
        RunResponse := MsgRequest(Mapping.Code, '');
        RunResponse.Remove('level');
        RunResponse.Add('last', 1);
        RunResponse := MsgDispatch("Message Type ori"::"Orchestrator.CopyRun.Get", RunResponse);
        MsgAssertSuccess(RunResponse);
        RunResponse.WriteTo(Text);
        Assert.IsTrue(Text.Contains(RunId), 'Run found by code');
        MsgCleanup();
    end;

    /// <summary>AC11: the NotFound answer is translated into is-IS (1039) and the contract help lists the four types.</summary>
    [Test]
    procedure AC285_NotFound_Icelandic()
    var
        Response: JsonObject;
        Text: Text;
        SavedLanguage: Integer;
    begin
        SavedLanguage := GlobalLanguage();
        GlobalLanguage(1039);
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", MsgRequest('BIFT-NOPE', 'simulate'));
        GlobalLanguage(SavedLanguage);
        Response.WriteTo(Text);
        Assert.IsTrue(Text.Contains('Afritunarv'), 'Icelandic NotFound: ' + Text);
    end;

    /// <summary>AC5: another user gets the same NotFound as for a missing mapping from every type and for the run.</summary>
    [Test]
    procedure AC285_Isolation_ForeignUser_SameNotFound()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        Bound: Codeunit "Data Copy Tests ori";
        Response: JsonObject;
        Missing: JsonObject;
        RunId: Text;
        Expected: Text;
        Actual: Text;
    begin
        MsgSetup(Mapping, 1);
        Mapping.Get(Mapping.ID);
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", MsgConfirm(Mapping, 1));
        RunId := MsgGetText(Response, 'runId');
        Target.DeleteAll();
        Commit();
        Missing := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", MsgRequest('BIFT-NOPE', 'simulate'));
        Missing.WriteTo(Expected);
        Bound.NativeSetCaller(CreateGuid());
        BindSubscription(Bound);
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", MsgRequest(Mapping.Code, 'simulate'));
        Response.WriteTo(Actual);
        Assert.AreEqual('RecordNotFound', MsgGetText(Response, 'code'), 'Foreign preview is NotFound');
        MsgAssertSameNotFound(Actual, Expected);
        MsgAssertSameNotFound(MsgDispatchText("Message Type ori"::"Orchestrator.CopyMapping.Run", MsgConfirm(Mapping, 1)), Expected);
        MsgAssertSameNotFound(MsgDispatchText("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", MsgConfirm(Mapping, 1)), Expected);
        Response := MsgRequest('', '');
        Response.Remove('code');
        Response.Remove('level');
        Response.Add('runId', RunId);
        Actual := MsgDispatchText("Message Type ori"::"Orchestrator.CopyRun.Get", Response);
        Assert.IsTrue(Response.ReadFrom(Actual), 'Foreign run response is JSON');
        Assert.AreEqual('RecordNotFound', MsgGetText(Response, 'code'), 'Foreign run is NotFound');
        UnbindSubscription(Bound);
        Assert.IsTrue(Target.IsEmpty(), 'Foreign user wrote nothing');
        MsgCleanup();
    end;

    /// <summary>AC10: Omit Commit refuses Run and trial with OpenTransaction; schema and simulate still work.</summary>
    [Test]
    procedure AC285_OmitCommit_RunAndTrialRefused()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
    begin
        MsgSetup(Mapping, 1);
        Mapping.Get(Mapping.ID);
        MsgAssertRefused(MsgDispatchOmit("Message Type ori"::"Orchestrator.CopyMapping.Run", MsgConfirm(Mapping, 1)), 'OpenTransaction');
        MsgAssertRefused(MsgDispatchOmit("Message Type ori"::"Orchestrator.CopyMapping.Preview", MsgRequest(Mapping.Code, 'trial')), 'OpenTransaction');
        Assert.IsTrue(Target.IsEmpty(), 'Nothing written');
        MsgCleanup();
    end;

    /// <summary>Enqueue creates one job for the caller carrying the confirmed version, and a changed version stops the job.</summary>
    [Test]
    procedure AC285_Enqueue_JobRunsAsCaller_VersionGuard()
    var
        Mapping: Record "Copy Table Mapping ori";
        Entry: Record "Job Queue Entry";
        Response: JsonObject;
        JobId: Guid;
        JobText: Text;
    begin
        MsgSetup(Mapping, 1);
        Mapping.Get(Mapping.ID);
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", MsgConfirm(Mapping, 1));
        MsgAssertSuccess(Response);
        JobText := MsgGetText(Response, 'jobQueueEntryId');
        Assert.IsTrue(Evaluate(JobId, JobText), 'Job id returned');
        Entry.Get(JobId);
        Assert.AreEqual(UserId(), Entry."User ID", 'Job runs as the caller');
        Assert.IsTrue(Entry."Parameter String".StartsWith('ORI-VERSION='), 'Job carries the version');
        Assert.AreEqual(Entry.Status::Ready, Entry.Status, 'Confirmed job is ready');
        Assert.IsFalse(IsNullGuid(Entry."System Task ID"), 'Confirmed enqueue creates a scheduled task');
        Assert.IsTrue(TaskScheduler.TaskExists(Entry."System Task ID"), 'The platform task exists');
        // Hold the real task before committing the version change for the direct guard check.
        Entry.SetStatus(Entry.Status::"On Hold");
        Mapping.Get(Mapping.ID);
        Mapping."Batch Size" := 7;
        Mapping.Modify(true);
        Commit();
        asserterror Codeunit.Run(Codeunit::"Copy Table Job Queue ori", Entry);
        Assert.ExpectedError('ORI-COPY-VersionChanged');
        Entry.SetStatus(Entry.Status::"On Hold");
        Entry.Delete(true);
        Commit();
        MsgCleanup();
    end;

    /// <summary>AC8 (scaled): above 5000 source rows Run answers UseEnqueue; the batch override and per-batch commit are proven at batchSize 2.</summary>
    [Test]
    procedure AC285_Run_BatchSizeOverride_Commits_Per_Batch()
    var
        Mapping: Record "Copy Table Mapping ori";
        Response: JsonObject;
        Request: JsonObject;
        RunId: Text;
        RunResponse: JsonObject;
        Text: Text;
    begin
        MsgSetup(Mapping, 5);
        Mapping.Get(Mapping.ID);
        Request := MsgConfirm(Mapping, 5);
        Request.Add('batchSize', 2);
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Request);
        MsgAssertSuccess(Response);
        RunId := MsgGetText(Response, 'runId');
        RunResponse := MsgDispatch("Message Type ori"::"Orchestrator.CopyRun.Get", MsgRunIdRequest(RunId));
        RunResponse.WriteTo(Text);
        Assert.IsTrue(Text.Contains('"batches":3'), 'Three committed batches: ' + Text);
        MsgCleanup();
    end;

    /// <summary>#285 AC4: R1 refusals answer Policy or ClassificationDowngrade from Preview schema, Run and Enqueue, with nothing written or enqueued.</summary>
    [Test]
    procedure AC285_R1_Refusals_NothingWrittenOrEnqueued()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        Job: Record "Job Queue Entry";
        Bound: Codeunit "Data Copy Tests ori";
        JobsBefore: Integer;
    begin
        MsgSetup(Mapping, 2);
        Mapping.Get(Mapping.ID);
        Job.SetRange("Object ID to Run", Codeunit::"Copy Table Job Queue ori");
        JobsBefore := Job.Count();
        // (i) a protected or write-restricted target
        Bound.NativeSetPolicyCase(1);
        BindSubscription(Bound);
        MsgAssertR1Refusal(Mapping, 'SetupModeRequired');
        UnbindSubscription(Bound);
        // (iii) a rule from a sensitive field to an open field
        Bound.NativeSetPolicyCase(3);
        BindSubscription(Bound);
        MsgAssertR1Refusal(Mapping, 'SetupModeRequired');
        UnbindSubscription(Bound);
        Assert.IsTrue(Target.IsEmpty(), 'R1 refusals wrote nothing');
        Assert.AreEqual(JobsBefore, Job.Count(), 'R1 refusals enqueued nothing');
        MsgCleanup();
    end;

    /// <summary>#285 AC4 (ii): a caller without source read or target write permission is refused with Policy by Preview schema, Run and Enqueue.</summary>
    [Test]
    procedure AC285_R1_PermissionDenied_Policy()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Response: JsonObject;
    begin
        MsgSetup(Mapping, 2);
        Mapping.Get(Mapping.ID);
        Commit();
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetExactPermissionSet('BIFROST Full ori');
        LowerPermissions.AddPermissionSet('BIFROST API ori');
        LowerPermissions.AddPermissionSet('BIFROST Orchestr ori');
        LowerPermissions.AddPermissionSet('BIFROST CopyExec ori');
        LowerPermissions.AddPermissionSet('Copy Marker Wr ori');
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", MsgRequest(Mapping.Code, 'schema'));
        MsgAssertRefused(Response, 'Policy');
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", MsgConfirm(Mapping, 2));
        MsgAssertRefused(Response, 'Policy');
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", MsgConfirm(Mapping, 2));
        MsgAssertRefused(Response, 'Policy');
        LowerPermissions.StopLoggingNAVPermissions();
        LowerPermissions.SetOutsideO365Scope();
        Assert.IsTrue(Target.IsEmpty(), 'Denied caller wrote nothing');
        MsgCleanup();
    end;

    /// <summary>#285 D5: Preview on a root mapping counts per mapping in the tree, keyed by code; sampleSize limits only evaluated.</summary>
    [Test]
    procedure AC285_Preview_TreeCounts_And_SampleSize()
    var
        Mapping: Record "Copy Table Mapping ori";
        Child: Record "Copy Table Mapping ori";
        LineSource: Record "Copy Marker Line Source ori";
        LineTarget: Record "Copy Marker Line Target ori";
        Target: Record "Copy Marker Target ori";
        Response: JsonObject;
        CountsToken: JsonToken;
        MappingsToken: JsonToken;
        RootToken: JsonToken;
        ChildToken: JsonToken;
        Index: Integer;
    begin
        MsgSetup(Mapping, 5);
        LineSource.DeleteAll();
        for Index := 1 to 3 do begin
            LineSource.Init();
            LineSource."No." := Index;
            LineSource."Parent No." := 1;
            LineSource.Value := 'ZX-LEAK-TREE-LINE';
            LineSource.Insert();
        end;
        CreateMapping(Child, Database::"Copy Marker Line Source ori", Database::"Copy Marker Line Target ori", Database::"Copy Marker Source ori", false);
        Child.Code := 'BIFT-285L';
        Child.Modify(true);
        Commit();
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", MsgRequest(Mapping.Code, 'simulate'));
        MsgAssertSuccess(Response);
        Assert.IsTrue(Response.Get('counts', CountsToken), 'counts');
        Assert.IsTrue(CountsToken.AsObject().Get('mappings', MappingsToken), 'counts.mappings');
        Assert.IsTrue(MappingsToken.AsObject().Get(Mapping.Code, RootToken), 'Root keyed by code');
        Assert.IsTrue(MappingsToken.AsObject().Get(Child.Code, ChildToken), 'Child keyed by code');
        Assert.AreEqual(5, MsgTokenInt(RootToken, 'sourceMatched'), 'Root rows in scope');
        Assert.AreEqual(3, MsgTokenInt(ChildToken, 'sourceMatched'), 'Child rows in scope');
        Assert.AreEqual(5, MsgGetInt(Response, 'expectedCount'), 'expectedCount stays the root count');
        AssertTreeSample(Mapping.Code, Child.Code, 'simulate');
        Response := AssertTreeSample(Mapping.Code, Child.Code, 'trial');
        AssertTreeTrialPlan(Response, Child.Code, LineTarget.FieldNo("Parent No."));
        Assert.IsTrue(Target.IsEmpty(), 'Preview wrote no root rows');
        Assert.IsTrue(LineTarget.IsEmpty(), 'Preview wrote no child rows');
        Child.Get(Child.ID);
        Child.Delete(true);
        LineSource.DeleteAll();
        MsgCleanup();
    end;

    local procedure AssertTreeSample(RootCode: Code[20]; ChildCode: Code[20]; Level: Text) Response: JsonObject
    var
        Request: JsonObject;
        Counts: JsonToken;
        Mappings: JsonToken;
        Child: JsonToken;
    begin
        Request := MsgRequest(RootCode, Level);
        Request.Add('sampleSize', 2);
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", Request);
        MsgAssertSuccess(Response);
        Assert.AreEqual(2, MsgGetCount(Response, 'evaluated'), 'Only the root sample is evaluated');
        Assert.AreEqual(5, MsgGetCount(Response, 'sourceMatched'), 'sourceMatched counts every root row');
        Assert.AreEqual(5, MsgGetInt(Response, 'expectedCount'), 'expectedCount counts every root row');
        Assert.IsTrue(Response.Get('counts', Counts), 'counts');
        Assert.IsTrue(Counts.AsObject().Get('mappings', Mappings), 'counts.mappings');
        Assert.IsTrue(Mappings.AsObject().Get(ChildCode, Child), 'Child counts are keyed by code');
        Assert.AreEqual(2, MsgTokenInt(Child, 'evaluated'), 'Only the child sample is evaluated');
        Assert.AreEqual(3, MsgTokenInt(Child, 'sourceMatched'), 'sourceMatched counts every child row');
    end;

    local procedure AssertTreeTrialPlan(Response: JsonObject; ChildCode: Code[20]; ParentFieldNo: Integer)
    var
        Plan: JsonToken;
        Mappings: JsonToken;
        Child: JsonToken;
        Action: JsonToken;
        ResponseText: Text;
    begin
        Assert.IsTrue(Response.Get('plan', Plan), 'trial plan');
        Assert.IsTrue(Plan.AsObject().Get('mappings', Mappings), 'plan.mappings');
        Assert.IsTrue(Mappings.AsObject().Get(ChildCode, Child), 'Child plan is keyed by code');
        Assert.IsTrue(Child.AsObject().Get('insert', Action), 'Child insert action');
        Assert.AreEqual(2, MsgTokenInt(Action, 'count'), 'Trial plans the sampled child inserts');
        AssertActionHasChildField(Action.AsObject(), ParentFieldNo);
        Assert.IsTrue(Child.AsObject().Get('modify', Action), 'Child modify action');
        AssertActionHasChildField(Action.AsObject(), ParentFieldNo);
        Response.WriteTo(ResponseText);
        Assert.IsFalse(ResponseText.Contains('ZX-LEAK-'), 'Trial does not expose source values');
    end;

    local procedure AssertActionHasChildField(Action: JsonObject; ParentFieldNo: Integer)
    var
        Fields: JsonToken;
        Field: JsonToken;
        FieldName: JsonToken;
    begin
        Assert.IsTrue(Action.Get('fields', Fields), 'Child action has a field list');
        foreach Field in Fields.AsArray() do
            if MsgTokenInt(Field, 'targetFieldNo') = ParentFieldNo then begin
                Assert.IsTrue(Field.AsObject().Get('targetField', FieldName), 'Field name is included');
                Assert.AreEqual('Parent No.', FieldName.AsValue().AsText(), 'Only the child has a parent field');
                exit;
            end;
        Assert.IsTrue(false, 'The child action is missing its parent field');
    end;

    /// <summary>#285 AC8 and #360 AC1: a non-dispatcher Run above 5000 source rows answers UseEnqueue and writes nothing. Queue and Task share this branch; Foundation does not let this app stamp those sources, and a bare argument is Direct.</summary>
    [Test]
    procedure AC285_Run_Above5000Rows_UseEnqueue()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        Response: JsonObject;
    begin
        MsgSetup(Mapping, 5001);
        Mapping.Get(Mapping.ID);
        Response := MsgRunDirect(MsgConfirm(Mapping, 5001));
        MsgAssertRefused(Response, 'UseEnqueue');
        Assert.IsTrue(Target.IsEmpty(), 'UseEnqueue wrote nothing');
        MsgCleanup();
    end;

    /// <summary>#360 AC4: a direct Run at or below 5000 rows still copies. The exemption adds no commit and no enqueue of its own.</summary>
    [Test]
    procedure Scenario_AC360_DirectAtOrBelowCap_Unchanged()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        Response: JsonObject;
    begin
        MsgSetup(Mapping, 2);
        Mapping.Get(Mapping.ID);
        Response := MsgRunDirect(MsgConfirm(Mapping, 2));
        MsgAssertSuccess(Response);
        Assert.AreEqual(2, Target.Count(), 'Direct run below the cap still copies');
        MsgCleanup();
    end;

    /// <summary>#282 §4.4 / §4.5: Preview, Run and Run.Get state the effective options; Preview also answers the checks object.</summary>
    [Test]
    procedure Scenario_282_OptionsAndChecksInResponses()
    var
        Mapping: Record "Copy Table Mapping ori";
        Response: JsonObject;
        Runs: JsonArray;
        Token: JsonToken;
        RunToken: JsonToken;
        Checks: JsonObject;
    begin
        MsgSetup(Mapping, 2);
        Mapping.Get(Mapping.ID);
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", MsgRequest(Mapping.Code, 'simulate'));
        MsgAssertSuccess(Response);
        MsgAssertOptions(Response, Mapping);
        Assert.IsTrue(Response.Get('checks', Token), 'Preview answers checks');
        Checks := Token.AsObject();
        Assert.IsTrue(Checks.Get('schema', Token) and Checks.Get('permissions', Token) and Checks.Get('protection', Token) and Checks.Get('ownership', Token) and Checks.Get('classification', Token), 'Gate results present');
        Assert.IsTrue(Checks.Get('blocked', Token), 'blocked present');
        Assert.IsFalse(Token.AsValue().AsBoolean(), 'Mapping is not blocked');
        Assert.IsTrue(Checks.Get('setupModeActive', Token), 'setupModeActive present');
        Response := MsgRunDirect(MsgConfirm(Mapping, 2));
        MsgAssertSuccess(Response);
        MsgAssertOptions(Response, Mapping);
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyRun.Get", MsgRunIdRequest(MsgGetText(Response, 'runId')));
        MsgAssertSuccess(Response);
        Assert.IsTrue(Response.Get('runs', Token), 'runs');
        Runs := Token.AsArray();
        Runs.Get(0, RunToken);
        MsgAssertOptions(RunToken.AsObject(), Mapping);
        Assert.IsTrue(RunToken.AsObject().Get('atomic', Token), 'run atomic');
        Assert.AreEqual(Mapping.Atomic, Token.AsValue().AsBoolean(), 'run atomic value');
        Assert.IsTrue(RunToken.AsObject().Get('trialMilliseconds', Token), 'trialMilliseconds');
        Assert.AreEqual(0, Token.AsValue().AsInteger(), 'non-atomic trial time');
        Assert.IsTrue(RunToken.AsObject().Get('writeMilliseconds', Token), 'writeMilliseconds');
        Assert.AreEqual(0, Token.AsValue().AsInteger(), 'non-atomic write time');
        MsgCleanup();
    end;

    /// <summary>#282 §4.4 / D4 (receipt F1): CopyRun.Get reports the switches the run used, not the mapping's switches after a later edit.</summary>
    [Test]
    procedure Scenario_282_RunGetKeepsHistoricalOptions()
    var
        Mapping: Record "Copy Table Mapping ori";
        UsedMapping: Record "Copy Table Mapping ori";
        Response: JsonObject;
        Runs: JsonArray;
        Token: JsonToken;
        RunToken: JsonToken;
        RunId: Text;
    begin
        // [GIVEN] A completed run of an owned mapping
        MsgSetup(Mapping, 2);
        Mapping.Get(Mapping.ID);
        UsedMapping := Mapping;
        Response := MsgRunDirect(MsgConfirm(Mapping, 2));
        MsgAssertSuccess(Response);
        RunId := MsgGetText(Response, 'runId');

        // [WHEN] The owner flips every switch on the mapping afterwards
        Mapping.Get(Mapping.ID);
        Mapping.Validate("Validate Fields", not UsedMapping."Validate Fields");
        Mapping.Validate("Run Insert Trigger", not UsedMapping."Run Insert Trigger");
        Mapping.Validate("Run Modify Trigger", not UsedMapping."Run Modify Trigger");
        Mapping.Modify(true);

        // [THEN] The run history still states the switches the run used
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyRun.Get", MsgRunIdRequest(RunId));
        MsgAssertSuccess(Response);
        Assert.IsTrue(Response.Get('runs', Token), 'runs');
        Runs := Token.AsArray();
        Runs.Get(0, RunToken);
        MsgAssertOptions(RunToken.AsObject(), UsedMapping);
        MsgCleanup();
    end;

    local procedure MsgAssertOptions(Response: JsonObject; Mapping: Record "Copy Table Mapping ori")
    var
        Token: JsonToken;
        Options: JsonObject;
    begin
        Assert.IsTrue(Response.Get('options', Token), 'Response states the effective options');
        Options := Token.AsObject();
        Assert.IsTrue(Options.Get('validation', Token), 'validation');
        Assert.AreEqual(Mapping."Validate Fields", Token.AsValue().AsBoolean(), 'validation value');
        Assert.IsTrue(Options.Get('insertTrigger', Token), 'insertTrigger');
        Assert.AreEqual(Mapping."Run Insert Trigger", Token.AsValue().AsBoolean(), 'insertTrigger value');
        Assert.IsTrue(Options.Get('modifyTrigger', Token), 'modifyTrigger');
        Assert.AreEqual(Mapping."Run Modify Trigger", Token.AsValue().AsBoolean(), 'modifyTrigger value');
        Assert.IsTrue(Options.Get('atomic', Token), 'atomic');
        Assert.AreEqual(Mapping.Atomic, Token.AsValue().AsBoolean(), 'atomic value');
    end;

    /// <summary>#360 AC2 and AC3: a playbook step above 5000 rows on an open table runs. MCP uses the same Dispatcher source, so an MCP call above 5000 rows runs too. The run still commits per batch.</summary>
    [Test]
    procedure Scenario_AC360_PlaybookAbove5000_Runs()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Job: Record "Job Queue Entry";
        Lib: Codeunit "Playbook Test Library ori";
        JobsBefore: Integer;
        InstanceId: Guid;
    begin
        MsgSetup(Mapping, 5001);
        Mapping.Get(Mapping.ID);
        Job.SetRange("Object ID to Run", Codeunit::"Copy Table Job Queue ori");
        JobsBefore := Job.Count();
        Lib.CreatePlaybook('BIFT-360-RUN');
        Lib.AddStep('BIFT-360-RUN', 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.CopyMapping.Run",
            StrSubstNo(RunAboveCapTemplateTok, Mapping.Code, Format(5001, 0, 9), Format(Mapping.Version, 0, 9)),
            0, '', 0);
        Lib.RunPlaybook('BIFT-360-RUN', InstanceId);
        Assert.AreEqual(5001, Target.Count(), 'Playbook step copied every open row');
        CopyRun.SetRange("Mapping ID", Mapping.ID);
        Assert.AreEqual(1, CopyRun.Count(), 'One run');
        CopyRun.FindFirst();
        Assert.AreEqual(5001, CopyRun.Inserted, 'Inserted count');
        Assert.AreEqual(2, CopyRun.Batches, 'Committed per batch');
        Assert.AreEqual(JobsBefore, Job.Count(), 'The exemption did not enqueue');
        Lib.Cleanup('BIFT-360-RUN');
        MsgCleanup();
    end;

    /// <summary>#360: a restricted mapping run as a playbook step above 5000 rows answers SetupModeRequired, not UseEnqueue and not Success.</summary>
    [Test]
    procedure Scenario_AC360_RestrictedPlaybookAbove5000_Refuses()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        StepLog: Record "Playbook Step Log ori";
        Bound: Codeunit "Data Copy Tests ori";
        Lib: Codeunit "Playbook Test Library ori";
        InstanceId: Guid;
        Answer: Text;
    begin
        // The runner keeps an Action step that returns a JSON refusal; the answer is the step response.
        MsgSetup(Mapping, 5001);
        Mapping.Get(Mapping.ID);
        Lib.CreatePlaybook('BIFT-360-RST');
        Lib.AddStep('BIFT-360-RST', 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.CopyMapping.Run",
            StrSubstNo(RestrictedRunTemplateTok, Mapping.Code, Format(5001, 0, 9), Format(Mapping.Version, 0, 9)),
            0, '', 0);
        Bound.NativeSetPolicyCase(1);
        BindSubscription(Bound);
        Lib.RunPlaybook('BIFT-360-RST', InstanceId);
        UnbindSubscription(Bound);
        StepLog.SetRange("Instance ID", InstanceId);
        Assert.AreEqual(1, StepLog.Count(), 'One playbook step');
        StepLog.FindFirst();
        Answer := StepLog.GetResponseReceived();
        if Answer = '' then
            Answer := StepLog."Error Text";
        Assert.IsTrue(Answer.Contains('SetupModeRequired'), Answer);
        Assert.IsFalse(Answer.Contains('UseEnqueue'), Answer);
        Assert.IsFalse(Answer.Contains('"status":"Success"'), Answer);
        Assert.IsTrue(Target.IsEmpty(), 'Restricted playbook step wrote nothing');
        Lib.Cleanup('BIFT-360-RST');
        MsgCleanup();
    end;

    /// <summary>#349 AC25 (ruling 7692003213 p.3): a clean Preview of an open 3-row mapping points to foreground Run.</summary>
    [Test]
    procedure Scenario_AC25_CleanPreviewOpen_NextStepRun()
    begin
        AssertCleanPreviewNextStep(3, 'Orchestrator.CopyMapping.Run');
    end;

    /// <summary>#349 clarify 5 (7679692315): at exactly the foreground cap of 5000 rows a clean Preview still points to Run.</summary>
    [Test]
    procedure Scenario_AC349_CleanPreviewOpen5000_NextStepRun()
    begin
        AssertCleanPreviewNextStep(5000, 'Orchestrator.CopyMapping.Run');
    end;

    /// <summary>#349 (ruling 7692003213 p.3): above the cap, a clean Preview of an open mapping points to Enqueue.</summary>
    [Test]
    procedure Scenario_AC349_CleanPreviewOpen5001_NextStepEnqueue()
    begin
        AssertCleanPreviewNextStep(5001, 'Orchestrator.CopyMapping.Enqueue');
    end;

    /// <summary>#349 and #360 AC1: a direct Run above 5000 rows on an open mapping keeps UseEnqueue with the Enqueue next step, in 1033 and 1039. Queue and Task take this same non-dispatcher branch.</summary>
    [Test]
    procedure Scenario_AC349_RunOpen5001_UseEnqueueNextStep()
    var
        Mapping: Record "Copy Table Mapping ori";
        Response: JsonObject;
        SavedLanguage: Integer;
    begin
        MsgSetup(Mapping, 5001);
        Mapping.Get(Mapping.ID);
        SavedLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        Response := MsgRunDirect(MsgConfirm(Mapping, 5001));
        GlobalLanguage(SavedLanguage);
        Assert.AreEqual('UseEnqueue', MsgText(Response, 'received'), 'received');
        Assert.AreEqual('Too many source rows for a foreground run. Use Orchestrator.CopyMapping.Enqueue.', MsgText(Response, 'nextStep'), 'English nextStep');
        SavedLanguage := GlobalLanguage();
        GlobalLanguage(1039);
        Response := MsgRunDirect(MsgConfirm(Mapping, 5001));
        GlobalLanguage(SavedLanguage);
        Assert.AreEqual('Of margar upprunafærslur fyrir keyrslu í forgrunni. Notaðu Orchestrator.CopyMapping.Enqueue.', MsgText(Response, 'nextStep'), 'is-IS nextStep');
        MsgCleanup();
    end;

    /// <summary>#349 receipt 7769586032: the clean 120-row help example agrees with a real simulate Preview below the foreground cap.</summary>
    [Test]
    procedure Scenario_AC25_HelpExample120Rows_MatchesPreviewRun()
    var
        Mapping: Record "Copy Table Mapping ori";
        PreviewMsg: Codeunit "Copy Preview Msg ori";
        Examples: JsonArray;
        ExampleToken: JsonToken;
        ResponseToken: JsonToken;
        ExampleResponse: JsonObject;
        ActualResponse: JsonObject;
        Rows: Integer;
    begin
        // Story #349, AC25 | Time: None | Risk: Preview example must follow the runtime cap.
        // [GIVEN] The published clean simulate example, including its effective row count.
        PreviewMsg.GetExamples(Examples);
        Assert.AreEqual(1, Examples.Count(), 'One Preview example');
        Examples.Get(0, ExampleToken);
        ExampleToken.AsObject().Get('response', ResponseToken);
        ExampleResponse := ResponseToken.AsObject();
        Rows := ExampleResponse.GetInteger('expectedCount');
        Assert.AreEqual(120, Rows, 'Example row count');
        Assert.IsTrue(Rows <= 5000, 'Example is inside the foreground cap');
        Assert.IsFalse(ExampleResponse.GetBoolean('blocked'), 'Example is unblocked');
        Assert.AreEqual(0, ExampleResponse.GetArray('issues').Count(), 'Example is clean');
        MsgSetup(Mapping, Rows);
        // [WHEN] The same number of rows is previewed with simulate.
        ActualResponse := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", MsgRequest(Mapping.Code, 'simulate'));
        // [THEN] The example and the runtime both direct this clean result to foreground Run.
        MsgAssertSuccess(ActualResponse);
        Assert.AreEqual(Rows, ActualResponse.GetInteger('expectedCount'), 'Runtime row count');
        Assert.AreEqual(0, ActualResponse.GetArray('issues').Count(), 'Runtime is clean');
        Assert.AreEqual('Orchestrator.CopyMapping.Run', MsgText(ExampleResponse, 'nextStep'), 'Help example next step');
        Assert.AreEqual(MsgText(ActualResponse, 'nextStep'), MsgText(ExampleResponse, 'nextStep'), 'Example follows runtime guidance');
        MsgCleanup();
    end;

    /// <summary>#349 receipt 7769586032: queue recovery is confined to oversized open/setup-off copies, with foreground slicing otherwise.</summary>
    [Test]
    procedure Scenario_AC26_RunHelpRecovery_QueuesOnlyEligibleOversize()
    var
        RunMsg: Codeunit "Copy Run Msg ori";
        Errors: JsonArray;
        Entry: JsonToken;
        Recovery: Text;
        QueueErrors: Integer;
    begin
        // Story #349, AC26 | Time: None | Risk: Shared recovery must not bypass a policy refusal.
        // [GIVEN] All published Run error/recovery pairs.
        RunMsg.GetErrors(Errors);
        // [WHEN] Each recovery is inspected, including the shared preconditions and count mismatch.
        foreach Entry in Errors do begin
            Recovery := MsgText(Entry.AsObject(), 'fix');
            // [THEN] Only UseEnqueue recommends queueing, with all eligibility conditions and a slice fallback.
            if Recovery.Contains('Enqueue') then begin
                QueueErrors += 1;
                Assert.AreEqual('UseEnqueue: nothing was written.', MsgText(Entry.AsObject(), 'error'), 'Queue advice belongs only to the oversized refusal');
                Assert.AreEqual('The mapping has more than 5000 source rows for a foreground run that did not come through the dispatcher (a playbook step or MCP). An outer timeout still applies.', MsgText(Entry.AsObject(), 'when'), 'Queue advice applies only above the cap');
                Assert.IsTrue(Recovery.Contains('only for an open mapping while setup mode is off'), 'Queue eligibility');
                Assert.IsTrue(Recovery.Contains('Otherwise narrow the source filter to at most 5000 rows'), 'Ineligible copies use bounded slices');
                Assert.IsTrue(Recovery.Contains('Preview again, then use Orchestrator.CopyMapping.Run'), 'Slices use fresh Preview and foreground Run');
                Assert.IsTrue(Recovery.Contains('restricted mappings need setup mode'), 'Restricted slices require setup mode');
            end;
        end;
        Assert.AreEqual(1, QueueErrors, 'Exactly one oversized-copy recovery mentions Enqueue');
    end;

    /// <summary>#349 AC26 (ruling 7766502249 §5) and #360: with setup mode on, a clean Preview above 5000 rows stays on the slice text, in 1033 and 1039. A dispatcher Run is no longer capped and is covered by Scenario_AC360_PlaybookAbove5000_Runs.</summary>
    [Test]
    procedure Scenario_AC26_SetupOn5001_PreviewAndRunPointToSlice()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        Wizard: TestPage "Setup Mode Wizard ori";
        ApprovalRequest: JsonObject;
        ApprovalResponse: JsonObject;
        PreviewEn: JsonObject;
        PreviewIs: JsonObject;
        SavedLanguage: Integer;
    begin
        // [GIVEN] An open mapping with 5001 source rows and real setup mode with an approved source.
        MsgSetup(Mapping, 5001);
        Mapping.Get(Mapping.ID);
        SavedLanguage := GlobalLanguage();
        Wizard.OpenEdit();
        Wizard.Next.Invoke();
        Wizard.Finish.Invoke();
        Commit();
        ApprovalRequest.Add('action', 'Approve');
        ApprovalResponse := MsgDispatchFrom("Message Type ori"::"Session.Source.Approve", ApprovalRequest, false, 'X-COPY349');
        // [WHEN] Preview is called in 1033 and 1039. Preview nextStep stays classification-based.
        GlobalLanguage(1033);
        PreviewEn := MsgDispatchFrom("Message Type ori"::"Orchestrator.CopyMapping.Preview", MsgRequest(Mapping.Code, 'schema'), false, 'X-COPY349');
        GlobalLanguage(1039);
        PreviewIs := MsgDispatchFrom("Message Type ori"::"Orchestrator.CopyMapping.Preview", MsgRequest(Mapping.Code, 'schema'), false, 'X-COPY349');
        // End the window before assertions, including when a response is wrong.
        GlobalLanguage(SavedLanguage);
        Wizard.OpenEdit();
        Wizard.EndSetupMode.Invoke();
        Commit();
        // [THEN] Preview points to the slice text and writes nothing.
        MsgAssertSuccess(ApprovalResponse);
        Assert.AreEqual('Success', MsgText(PreviewEn, 'status'), 'Setup-on Preview succeeds');
        Assert.AreEqual(SliceExpectedLbl, MsgText(PreviewEn, 'nextStep'), 'English Preview slice next step');
        Assert.AreEqual(SliceIcelandicTok, MsgText(PreviewIs, 'nextStep'), 'is-IS Preview slice next step');
        Assert.IsTrue(Target.IsEmpty(), 'Preview wrote nothing');
        MsgCleanup();
    end;

    /// <summary>#349 AC27-AC29 and AC35 (ruling 7766502249 §5): Preview, Run and CopyRun.Get guidance names foreground Run, limits Enqueue to open mappings with setup mode off, and never says 'Start the copy as a job'.</summary>
    [Test]
    procedure Scenario_AC27_AC29_RelatedAndWorkflowGuidance()
    var
        PreviewMsg: Codeunit "Copy Preview Msg ori";
        RunMsg: Codeunit "Copy Run Msg ori";
        RunGetMsg: Codeunit "Copy Run Get Msg ori";
        EnqueueMsg: Codeunit "Copy Enqueue Msg ori";
        Related: JsonArray;
        Workflow: JsonObject;
        Written: Text;
    begin
        PreviewMsg.GetRelated(Related);
        PreviewMsg.GetWorkflow(Workflow);
        AssertGuidance(Related, Workflow, 'Preview');
        Clear(Related);
        Clear(Workflow);
        RunMsg.GetRelated(Related);
        RunMsg.GetWorkflow(Workflow);
        AssertGuidance(Related, Workflow, 'Run');
        Clear(Related);
        Clear(Workflow);
        RunGetMsg.GetRelated(Related);
        RunGetMsg.GetWorkflow(Workflow);
        AssertGuidance(Related, Workflow, 'CopyRun.Get');
        Clear(Workflow);
        EnqueueMsg.GetWorkflow(Workflow);
        Workflow.WriteTo(Written);
        Assert.IsFalse(Written.Contains('Start the copy as a job'), 'Enqueue workflow: no job-start step');
        Assert.IsTrue(Written.Contains('Orchestrator.CopyMapping.Run'), 'Enqueue workflow names Run');
    end;

    /// <summary>#349 AC30-AC35 (ruling 7766502249 §5): Run notes and the Help overview route the take-over through foreground Run; Enqueue appears only with its setup-off/open condition and the ForegroundOnly refusal.</summary>
    [Test]
    procedure Scenario_AC30_AC35_HelpAndNotesGuidance()
    var
        RunMsg: Codeunit "Copy Run Msg ori";
        Help: Codeunit "Help ori";
        Notes: Text;
        Overview: Text;
        SavedLanguage: Integer;
    begin
        SavedLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        RunMsg.GetNotes(Notes);
        Overview := Help.GetOverview();
        GlobalLanguage(SavedLanguage);
        Assert.IsFalse(Notes.Contains('Enqueue accepts'), 'AC30: SetupModeLbl has no Enqueue accepts');
        Assert.IsFalse(Overview.Contains('then Orchestrator.CopyMapping.Enqueue'), 'AC31: no Enqueue as the step after Preview');
        Assert.IsTrue(Overview.Contains('call Orchestrator.CopyMapping.Preview and then Orchestrator.CopyMapping.Run in setup mode'), 'AC32: Step5 names Run');
        Assert.IsFalse(Overview.Contains('→ `Orchestrator.CopyMapping.Enqueue`'), 'AC33: take-over line has no Enqueue arrow');
        Assert.IsTrue(Overview.Contains('→ fix → `Orchestrator.CopyMapping.Run` in the foreground'), 'AC33: take-over line routes to Run');
        Assert.IsTrue(Overview.Contains('refused with ForegroundOnly while setup mode is on'), 'AC34: Enqueue roster row names ForegroundOnly');
        Assert.IsFalse(Overview.Contains('Start the copy as a job'), 'AC35: no job-start text in help');
        Assert.IsFalse(Overview.Contains('Start a copy mapping as a job'), 'AC34: roster row no longer an unconditional job start');
    end;

    /// <summary>#349 AC36-AC37 (ruling 7766502249 §5): the Enqueue effect keeps kind write and describes all three queue outcomes; the ForegroundOnly example is labelled setup-on.</summary>
    [Test]
    procedure Scenario_AC36_AC37_EnqueueEffectAndExamples()
    var
        EnqueueMsg: Codeunit "Copy Enqueue Msg ori";
        Effect: JsonObject;
        Examples: JsonArray;
        Written: Text;
    begin
        EnqueueMsg.GetEffect(Effect);
        Effect.WriteTo(Written);
        Assert.IsTrue(Written.Contains('"write"'), 'AC36: effect kind stays write');
        Assert.IsTrue(Written.Contains('Setup mode off and an open mapping: creates one Job Queue Entry'), 'AC36: open, setup-off outcome');
        Assert.IsTrue(Written.Contains('Setup mode on: refused with ForegroundOnly, nothing queued.'), 'AC36: setup-on outcome');
        Assert.IsTrue(Written.Contains('Setup mode off and a restricted mapping: refused with SetupModeRequired, nothing queued.'), 'AC36: restricted outcome');
        EnqueueMsg.GetExamples(Examples);
        Examples.WriteTo(Written);
        Written := Written.Replace('\"', '"');
        Assert.IsTrue(Written.Contains('Enqueue while setup mode is on (setup-on refusal, not universal)'), 'AC37: ForegroundOnly example labelled setup-on');
        Assert.IsTrue(Written.Contains('"received":"ForegroundOnly"'), 'AC37: example carries received ForegroundOnly');
        Assert.IsTrue(Written.Contains('"received":"SetupModeRequired"'), 'AC37: restricted setup-off example');
        Assert.IsTrue(Written.Contains('Enqueue an open mapping (setup mode off)'), 'AC37: accepted example labelled setup-off');
    end;

    /// <summary>#349 AC10-AC15 (ruling 7766502249 §3): with setup mode off, direct EnqueueConfirmed, the single-mapping job after an open mapping becomes restricted, and the no-record-ID job over a restricted non-manual selection all raise the localized SetupModeRequired error before transfer; no job, run or fixture row is written.</summary>
    [Test]
    procedure Scenario_AC10_AC15_RestrictedStartupSetupOff()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Target: Record "Copy Marker Target ori";
        Entry: Record "Job Queue Entry";
        EmptyEntry: Record "Job Queue Entry";
        Engine: Codeunit "Internal Copy Table ori";
        Bound: Codeunit "Data Copy Tests ori";
        Languages: List of [Integer];
        LanguageId: Integer;
        SavedLanguage: Integer;
        JobsBefore: Integer;
        RunsBefore: Integer;
        Expected: Text;
    begin
        // [GIVEN] An owned, open, non-manual mapping that was valid when it was queued, then classified restricted; setup mode off.
        NativeSetup(Mapping, 1);
        Mapping.Get(Mapping.ID);
        Mapping.TestField("Manual Copy", false);
        Entry."Record ID to Process" := Mapping.RecordId();
        JobsBefore := Entry.Count();
        RunsBefore := CopyRun.Count();
        SavedLanguage := GlobalLanguage();
        Languages.Add(1033);
        Languages.Add(1039);
        Bound.NativeSetPolicyCase(1);
        BindSubscription(Bound);
        foreach LanguageId in Languages do begin
            GlobalLanguage(LanguageId);
            if LanguageId = 1039 then
                Expected := 'ORI-COPY-SetupModeRequired: Copy Table keyrist aðeins í uppsetningarham. Kveiktu á uppsetningarham til að flytja inn gögn.'
            else
                Expected := 'ORI-COPY-SetupModeRequired: Copy Table runs only in setup mode. Turn on setup mode to import data.';
            // [WHEN] Direct EnqueueConfirmed. [THEN] Localized SetupModeRequired, no queue entry.
            asserterror Engine.EnqueueConfirmed(Mapping.ID, Mapping.Version);
            Assert.AreEqual(Expected, GetLastErrorText(), 'AC10 EnqueueConfirmed ' + Format(LanguageId));
            // [WHEN] The single-mapping job starts. [THEN] Same error before transfer.
            asserterror Codeunit.Run(Codeunit::"Copy Table Job Queue ori", Entry);
            Assert.AreEqual(Expected, GetLastErrorText(), 'AC11/AC12 single-mapping job ' + Format(LanguageId));
            // [WHEN] The no-record-ID job starts over the owned non-manual selection. [THEN] Same error before transfer.
            asserterror Codeunit.Run(Codeunit::"Copy Table Job Queue ori", EmptyEntry);
            Assert.AreEqual(Expected, GetLastErrorText(), 'AC14 no-record-ID job ' + Format(LanguageId));
        end;
        GlobalLanguage(SavedLanguage);
        UnbindSubscription(Bound);
        Assert.AreEqual(JobsBefore, Entry.Count(), 'AC10: no queue entry');
        Assert.AreEqual(RunsBefore, CopyRun.Count(), 'AC13/AC15: no run record');
        Assert.IsTrue(Target.IsEmpty(), 'AC13/AC15: no fixture write');
        NativeCleanup();
    end;

    local procedure AssertGuidance(Related: JsonArray; Workflow: JsonObject; Context: Text)
    var
        Item: JsonToken;
        Written: Text;
        Text: Text;
    begin
        Related.WriteTo(Written);
        if Context <> 'Run' then
            Assert.IsTrue(Written.Contains('Orchestrator.CopyMapping.Run'), Context + ': Related names Run');
        foreach Item in Related do begin
            Item.WriteTo(Text);
            if Text.Contains('Orchestrator.CopyMapping.Enqueue') then
                Assert.IsTrue(Text.Contains('open mapping while setup mode is off'), Context + ': Related Enqueue is limited to open, setup-off mappings');
        end;
        Workflow.WriteTo(Written);
        Assert.IsTrue(Written.Contains('Orchestrator.CopyMapping.Run'), Context + ': Workflow names Run');
        Assert.IsFalse(Written.Contains('Start the copy as a job'), Context + ': no job-start step');
        Assert.IsTrue(Written.Contains('open mapping while setup mode is off'), Context + ': Workflow Enqueue step carries its condition');
    end;

    local procedure AssertCleanPreviewNextStep(Rows: Integer; Expected: Text)
    var
        Mapping: Record "Copy Table Mapping ori";
        Response: JsonObject;
    begin
        MsgSetup(Mapping, Rows);
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", MsgRequest(Mapping.Code, 'schema'));
        Assert.AreEqual('Success', MsgText(Response, 'status'), 'Preview succeeds');
        Assert.AreEqual(Expected, MsgText(Response, 'nextStep'), 'Clean Preview next step');
        MsgCleanup();
    end;

    local procedure MsgText(Response: JsonObject; Name: Text): Text
    var
        Token: JsonToken;
    begin
        if not Response.Get(Name, Token) then
            exit('');
        exit(Token.AsValue().AsText());
    end;

    /// <summary>AC1: failing rows, Run, CopyRun.Get, Enqueue plus a failing job, the run and issue rows and the persisted Message ori request/response hold no marker and no source SystemId.</summary>
    [Test]
    procedure AC285_AC1_ZeroExposure_FailingRows_Job_MessageLog()
    var
        Mapping: Record "Copy Table Mapping ori";
        Source: Record "Copy Marker Source ori";
        Target: Record "Copy Marker Target ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Entry: Record "Job Queue Entry";
        Response: JsonObject;
        Ids: List of [Text];
        Level: Text;
        Levels: List of [Text];
        RunId: Text;
        Since: DateTime;
        JobId: Guid;
        JobOk: Boolean;
    begin
        // Story #285 AC1 | Time: none | Risk: a value or SystemId of a failing row reaches a response, log or job error.
        MsgSetup(Mapping, 3);
        Source.Get(2);
        Source.Value := 'ZX-LEAK-TRIGGER-2';
        Source.Modify();
        Ids := MsgSourceIds();
        Mapping.Get(Mapping.ID);
        Mapping."Run Insert Trigger" := true;
        Mapping."On Error" := Mapping."On Error"::SkipRow;
        Mapping.Modify(true);
        Commit();
        Since := CurrentDateTime() - 1000;
        Levels.Add('schema');
        Levels.Add('simulate');
        Levels.Add('trial');
        foreach Level in Levels do
            MsgAssertNoLeak(MsgDispatchText("Message Type ori"::"Orchestrator.CopyMapping.Preview", MsgRequest(Mapping.Code, Level)), Ids, 'Preview ' + Level);
        Mapping.Get(Mapping.ID);
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", MsgConfirm(Mapping, 3));
        MsgAssertSuccess(Response);
        MsgAssertNoLeak(MsgJsonText(Response), Ids, 'Run with a failing row');
        Assert.AreEqual(2, MsgGetCount(Response, 'inserted'), 'The two good rows are copied');
        RunId := MsgGetText(Response, 'runId');
        MsgAssertNoLeak(MsgDispatchText("Message Type ori"::"Orchestrator.CopyRun.Get", MsgRunIdRequest(RunId)), Ids, 'CopyRun.Get');
        // [WHEN] The same failing row runs through Enqueue and the job with On Error = Stop.
        Target.DeleteAll();
        Mapping.Get(Mapping.ID);
        Mapping."On Error" := Mapping."On Error"::Stop;
        Mapping.Modify(true);
        Commit();
        Mapping.Get(Mapping.ID);
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", MsgConfirm(Mapping, 3));
        MsgAssertSuccess(Response);
        MsgAssertNoLeak(MsgJsonText(Response), Ids, 'Enqueue');
        Assert.IsTrue(Evaluate(JobId, MsgGetText(Response, 'jobQueueEntryId')), 'Job id returned');
        Entry.Get(JobId);
        Entry.SetStatus(Entry.Status::"On Hold");
        Commit();
        ClearLastError();
        JobOk := Codeunit.Run(Codeunit::"Copy Table Job Queue ori", Entry);
        if not JobOk then
            MsgAssertNoLeak(GetLastErrorText() + GetLastErrorCallStack(), Ids, 'Job error text');
        Response := MsgRequest(Mapping.Code, '');
        Response.Add('last', 5);
        MsgAssertNoLeak(MsgDispatchText("Message Type ori"::"Orchestrator.CopyRun.Get", Response), Ids, 'CopyRun.Get after the job');
        // [THEN] No run or issue row and no persisted message holds a marker or SystemId.
        CopyRun.SetRange("Mapping ID", Mapping.ID);
        Assert.IsTrue(CopyRun.Count() >= 2, 'Run and job both recorded a run');
        if CopyRun.FindSet() then
            repeat
                NativeAssertSafe(CopyRun.ID);
                MsgAssertRunRowsSafe(CopyRun.ID, Ids);
            until CopyRun.Next() = 0;
        MsgAssertMessagesSafe(Since, Ids);
        if Entry.Get(JobId) then begin
            MsgAssertNoLeak(Entry."Error Message", Ids, 'Job Queue Entry error');
            Entry.SetStatus(Entry.Status::"On Hold");
            Entry.Delete(true);
        end;
        Commit();
        MsgCleanup();
    end;

    /// <summary>AC1: a playbook that runs Preview and Enqueue logs no marker and no SystemId in Playbook Step Log ori.</summary>
    [Test]
    procedure AC285_AC1_PlaybookStepLog_NoMarker()
    var
        Mapping: Record "Copy Table Mapping ori";
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        Entry: Record "Job Queue Entry";
        Lib: Codeunit "Playbook Test Library ori";
        Row: RecordRef;
        Ids: List of [Text];
        InstanceId: Guid;
        Template: Text;
    begin
        // Story #285 AC1, scope item 7 | Time: none | Risk: a playbook step log stores row values.
        MsgSetup(Mapping, 2);
        Ids := MsgSourceIds();
        Mapping.Get(Mapping.ID);
        Lib.CreatePlaybook(PlaybookTok);
        Lib.AddStep(PlaybookTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.CopyMapping.Preview", '{"code":"' + Mapping.Code + '","level":"simulate"}', 0, '', 0);
        Template := StrSubstNo(EnqueueTemplateTok, Mapping.Code, Format(Mapping.Version, 0, 9));
        Lib.AddStep(PlaybookTok, 20, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.CopyMapping.Enqueue", Template, 0, '', 0);
        Lib.RunPlaybook(PlaybookTok, InstanceId);
        Instance.Get(InstanceId);
        StepLog.SetRange("Instance ID", InstanceId);
        Assert.AreEqual(2, StepLog.Count(), 'Both steps are logged');
        StepLog.SetRange(Status, StepLog.Status::Failed);
        Assert.IsTrue(StepLog.IsEmpty(), 'Preview and Enqueue are playbook-safe');
        StepLog.SetRange(Status);
        StepLog.FindSet();
        repeat
            Row.GetTable(StepLog);
            MsgAssertRowSafe(Row, Ids, 'Playbook Step Log');
        until StepLog.Next() = 0;
        Entry.SetRange("Object ID to Run", Codeunit::"Copy Table Job Queue ori");
        Entry.SetRange("Record ID to Process", Mapping.RecordId());
        Assert.AreEqual(1, Entry.Count(), 'The Enqueue step scheduled one job');
        Entry.FindFirst();
        Entry.SetStatus(Entry.Status::"On Hold");
        Entry.Delete(true);
        Lib.Cleanup(PlaybookTok);
        MsgCleanup();
    end;

    /// <summary>AC5 (D11): a caller with SUPER who did not save the mapping gets exactly the NotFound answer of a missing mapping from all four types, and for the run exactly that of a missing runId.</summary>
    [Test]
    procedure AC285_AC5_SuperUser_ExactNotFound()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        Job: Record "Job Queue Entry";
        AccessControl: Record "Access Control";
        Bound: Codeunit "Data Copy Tests ori";
        Response: JsonObject;
        Missing: JsonObject;
        UserB: Guid;
        RunId: Text;
        JobsBefore: Integer;
    begin
        // Story #285 AC5 | Time: none | Risk: SUPER sees or runs another user's mapping or run.
        MsgSetup(Mapping, 1);
        Mapping.Get(Mapping.ID);
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", MsgConfirm(Mapping, 1));
        MsgAssertSuccess(Response);
        RunId := MsgGetText(Response, 'runId');
        Target.DeleteAll();
        UserB := CreateGuid();
        AccessControl.Init();
        AccessControl."User Security ID" := UserB;
        AccessControl."Role ID" := 'SUPER';
        AccessControl.Scope := AccessControl.Scope::System;
        AccessControl.Insert();
        Commit();
        Job.SetRange("Object ID to Run", Codeunit::"Copy Table Job Queue ori");
        JobsBefore := Job.Count();
        Bound.NativeSetCaller(UserB);
        BindSubscription(Bound);
        Missing := MsgConfirm(Mapping, 1);
        Missing.Replace('code', 'BIFT-NOPE');
        Missing.Add('level', 'simulate');
        Response := MsgConfirm(Mapping, 1);
        Response.Add('level', 'simulate');
        Assert.AreEqual(MsgDispatchText("Message Type ori"::"Orchestrator.CopyMapping.Preview", Missing), MsgDispatchText("Message Type ori"::"Orchestrator.CopyMapping.Preview", Response), 'Preview: same answer as a missing mapping');
        Missing.Remove('level');
        Response.Remove('level');
        Assert.AreEqual(MsgDispatchText("Message Type ori"::"Orchestrator.CopyMapping.Run", Missing), MsgDispatchText("Message Type ori"::"Orchestrator.CopyMapping.Run", Response), 'Run: same answer as a missing mapping');
        Assert.AreEqual(MsgDispatchText("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", Missing), MsgDispatchText("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", Response), 'Enqueue: same answer as a missing mapping');
        Assert.AreEqual(MsgDispatchText("Message Type ori"::"Orchestrator.CopyRun.Get", MsgRunIdRequest(Format(CreateGuid(), 0, 4))), MsgDispatchText("Message Type ori"::"Orchestrator.CopyRun.Get", MsgRunIdRequest(RunId)), 'CopyRun.Get: same answer as a missing run');
        Assert.AreEqual(MsgDispatchText("Message Type ori"::"Orchestrator.CopyRun.Get", MsgLastRequest('BIFT-NOPE')), MsgDispatchText("Message Type ori"::"Orchestrator.CopyRun.Get", MsgLastRequest(Mapping.Code)), 'CopyRun.Get by code: same answer as a missing mapping');
        UnbindSubscription(Bound);
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", Missing);
        Assert.AreEqual('RecordNotFound', MsgGetText(Response, 'code'), 'The shared answer is NotFound');
        Assert.IsTrue(Target.IsEmpty(), 'SUPER user B wrote nothing');
        Assert.AreEqual(JobsBefore, Job.Count(), 'SUPER user B enqueued nothing');
        AccessControl.SetRange("User Security ID", UserB);
        AccessControl.DeleteAll();
        Commit();
        MsgCleanup();
    end;

    /// <summary>AC10, Run: an open write transaction (Omit Commit after a pending write) refuses Run and trial with OpenTransaction, writes nothing and echoes no value.</summary>
    [Test]
    procedure AC285_AC10_OpenWriteTransaction_Run()
    var
        Mapping: Record "Copy Table Mapping ori";
        Source: Record "Copy Marker Source ori";
        Target: Record "Copy Marker Target ori";
    begin
        // Story #285 AC10 | Time: none | Risk: Run commits a caller's half-done transaction.
        MsgSetup(Mapping, 1);
        Mapping.Get(Mapping.ID);
        Source.Init();
        Source."No." := 2;
        Source.Value := 'ZX-LEAK-PENDING';
        Source.Insert();
        MsgAssertRefused(MsgDispatchOmit("Message Type ori"::"Orchestrator.CopyMapping.Run", MsgConfirm(Mapping, 2)), 'OpenTransaction');
        MsgAssertRefused(MsgDispatchOmit("Message Type ori"::"Orchestrator.CopyMapping.Preview", MsgRequest(Mapping.Code, 'trial')), 'OpenTransaction');
        Assert.IsTrue(Target.IsEmpty(), 'Nothing written');
        MsgCleanup();
    end;

    /// <summary>AC10, CopyRun.Get: with Omit Commit, the run is read by runId and by code.</summary>
    [Test]
    procedure AC285_AC10_OmitCommit_RunGet()
    var
        Mapping: Record "Copy Table Mapping ori";
        Response: JsonObject;
        RunId: Text;
    begin
        // Story #285 AC10 | Time: none | Risk: CopyRun.Get refuses inside a playbook transaction.
        MsgSetup(Mapping, 1);
        Mapping.Get(Mapping.ID);
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", MsgConfirm(Mapping, 1));
        MsgAssertSuccess(Response);
        RunId := MsgGetText(Response, 'runId');
        Response := MsgDispatchOmit("Message Type ori"::"Orchestrator.CopyRun.Get", MsgRunIdRequest(RunId));
        MsgAssertSuccess(Response);
        Assert.IsTrue(MsgJsonText(Response).Contains(RunId), 'Run read by id under Omit Commit');
        Response := MsgDispatchOmit("Message Type ori"::"Orchestrator.CopyRun.Get", MsgLastRequest(Mapping.Code));
        MsgAssertSuccess(Response);
        Assert.IsTrue(MsgJsonText(Response).Contains(RunId), 'Run read by code under Omit Commit');
        MsgAssertNoLeak(MsgJsonText(Response), MsgSourceIds(), 'Omit Commit CopyRun.Get');
        MsgCleanup();
    end;

    /// <summary>AC10, Preview (ruling 7580774898): under Omit Commit, schema, simulate and trial answer OpenTransaction, write no run or target row and echo no value.</summary>
    [Test]
    procedure AC285_AC10_OmitCommit_Preview()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        CopyRun: Record "Copy Table Run ori";
        Response: JsonObject;
        Levels: List of [Text];
        Level: Text;
        RunsBefore: Integer;
    begin
        // Story #285 AC10 | Time: none | Risk: a Preview inside a playbook transaction fails uncoded or leaks a value.
        MsgSetup(Mapping, 2);
        RunsBefore := CopyRun.Count();
        Levels.AddRange('schema', 'simulate', 'trial');
        foreach Level in Levels do begin
            Response := MsgDispatchOmit("Message Type ori"::"Orchestrator.CopyMapping.Preview", MsgRequest(Mapping.Code, Level));
            MsgAssertRefused(Response, 'OpenTransaction');
            MsgAssertNoLeak(MsgJsonText(Response), MsgSourceIds(), 'Omit Commit Preview ' + Level);
        end;
        Assert.AreEqual(RunsBefore, CopyRun.Count(), 'Preview under Omit Commit writes no run row');
        Assert.IsTrue(Target.IsEmpty(), 'Preview under Omit Commit writes no target row');
        MsgCleanup();
    end;

    /// <summary>AC10, Enqueue (ruling 7580774898): under Omit Commit, Enqueue answers OpenTransaction, queues no job, writes no run or target row and echoes no value.</summary>
    [Test]
    procedure AC285_AC10_OmitCommit_Enqueue()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        CopyRun: Record "Copy Table Run ori";
        Entry: Record "Job Queue Entry";
        Response: JsonObject;
        RunsBefore: Integer;
        JobsBefore: Integer;
    begin
        // Story #285 AC10 | Time: none | Risk: an Enqueue step inside a playbook transaction fails uncoded or queues a job that the rollback removes.
        MsgSetup(Mapping, 1);
        Mapping.Get(Mapping.ID);
        RunsBefore := CopyRun.Count();
        JobsBefore := Entry.Count();
        Response := MsgDispatchOmit("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", MsgConfirm(Mapping, 1));
        MsgAssertRefused(Response, 'OpenTransaction');
        MsgAssertNoLeak(MsgJsonText(Response), MsgSourceIds(), 'Omit Commit Enqueue');
        Assert.IsFalse(MsgJsonText(Response).Contains('jobQueueEntryId'), 'No job id under Omit Commit');
        Assert.AreEqual(JobsBefore, Entry.Count(), 'Enqueue under Omit Commit queues no job');
        Assert.AreEqual(RunsBefore, CopyRun.Count(), 'Enqueue under Omit Commit writes no run row');
        Assert.IsTrue(Target.IsEmpty(), 'Enqueue under Omit Commit writes no target row');
        MsgCleanup();
    end;

    /// <summary>#348: protected-source and restricted-target Enqueue share the exact setup-required response in both languages.</summary>
    [Test]
    procedure AC348_RestrictedEnqueueContract()
    var
        Mapping: Record "Copy Table Mapping ori";
        Bound: Codeunit "Data Copy Tests ori";
        Response: JsonObject;
        LanguageId: Integer;
        SavedLanguage: Integer;
        PolicyCase: Integer;
        Languages: List of [Integer];
        Written: Text;
    begin
        MsgSetup(Mapping, 2);
        Mapping.Get(Mapping.ID);
        SavedLanguage := GlobalLanguage();
        Languages.Add(1033);
        Languages.Add(1039);
        foreach LanguageId in Languages do begin
            GlobalLanguage(LanguageId);
            for PolicyCase := 1 to 3 do
                if PolicyCase <> 2 then begin
                    Bound.NativeSetPolicyCase(PolicyCase);
                    BindSubscription(Bound);
                    Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", MsgConfirm(Mapping, 2));
                    UnbindSubscription(Bound);
                    MsgAssertRefused(Response, 'SetupModeRequired');
                    Response.WriteTo(Written);
                    Assert.IsTrue(Written.Contains('PreconditionFailed'), 'Stable error code');
                    Assert.IsTrue(Written.Contains('setup') or Written.Contains('uppsetningar'), 'Foreground recovery action');
                    Assert.IsFalse(Written.Contains('jobQueueEntryId'), 'Nothing queued');
                    MsgAssertNoLeak(Written, MsgSourceIds(), 'Restricted Enqueue');
                end;
        end;
        GlobalLanguage(SavedLanguage);
        MsgCleanup();
    end;

    /// <summary>#348: an approved setup session refuses both open and protected mappings with the bilingual foreground-only contract.</summary>
    [Test]
    procedure AC348_SetupOnEnqueueForegroundOnly()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record "Copy Table Run ori";
        Entry: Record "Job Queue Entry";
        Target: Record "Copy Marker Target ori";
        Bound: Codeunit "Data Copy Tests ori";
        Wizard: TestPage "Setup Mode Wizard ori";
        ApprovalRequest: JsonObject;
        ApprovalResponse: JsonObject;
        Response: JsonObject;
        Responses: List of [JsonObject];
        Languages: List of [Integer];
        LanguageId: Integer;
        SavedLanguage: Integer;
        RunsBefore: Integer;
        JobsBefore: Integer;
        ResponseIndex: Integer;
        Written: Text;
    begin
        // [GIVEN] Real setup mode started by its public wizard, and a source approved through the public dispatcher.
        MsgSetup(Mapping, 2);
        Mapping.Get(Mapping.ID);
        RunsBefore := CopyRun.Count();
        JobsBefore := Entry.Count();
        SavedLanguage := GlobalLanguage();
        Wizard.OpenEdit();
        Wizard.Next.Invoke();
        Wizard.Finish.Invoke();
        Commit();
        ApprovalRequest.Add('action', 'Approve');
        ApprovalResponse := MsgDispatchFrom("Message Type ori"::"Session.Source.Approve", ApprovalRequest, false, 'X-COPY348');
        Languages.Add(1033);
        Languages.Add(1039);
        foreach LanguageId in Languages do begin
            GlobalLanguage(LanguageId);
            // [WHEN] An otherwise open mapping is queued, then the same mapping with a protected source.
            Responses.Add(MsgDispatchFrom("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", MsgConfirm(Mapping, 2), false, 'X-COPY348'));
            Bound.NativeSetPolicyCase(1);
            BindSubscription(Bound);
            Responses.Add(MsgDispatchFrom("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", MsgConfirm(Mapping, 2), false, 'X-COPY348'));
            UnbindSubscription(Bound);
        end;
        // End the window before assertions, including when the response is wrong.
        GlobalLanguage(SavedLanguage);
        Wizard.OpenEdit();
        Wizard.EndSetupMode.Invoke();
        Commit();
        // [THEN] Every refusal is value-free, uses the exact recovery text and creates no copy job, run or business row.
        MsgAssertSuccess(ApprovalResponse);
        foreach Response in Responses do begin
            ResponseIndex += 1;
            MsgAssertRefused(Response, 'ForegroundOnly');
            Response.WriteTo(Written);
            Assert.IsTrue(Written.Contains('PreconditionFailed'), 'Stable error code');
            if ResponseIndex <= 2 then
                Assert.IsTrue(Written.Contains(ForegroundOnlyExpectedLbl), 'English recovery text')
            else
                Assert.IsTrue(Written.Contains(ForegroundOnlyIcelandicTok), 'Icelandic recovery text');
            Assert.IsFalse(Written.Contains('jobQueueEntryId'), 'Nothing queued');
            MsgAssertNoLeak(Written, MsgSourceIds(), 'Setup-on Enqueue');
        end;
        Assert.AreEqual(JobsBefore, Entry.Count(), 'Setup-on Enqueue creates no job');
        Assert.AreEqual(RunsBefore, CopyRun.Count(), 'Setup-on Enqueue creates no run');
        Assert.IsTrue(Target.IsEmpty(), 'Setup-on Enqueue writes no target row');
        MsgCleanup();
    end;

    /// <summary>#348: audit identity, tables and counts survive later mapping changes without storing row values.</summary>
    [Test]
    procedure AC348_RunAuditSnapshot()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
        Response: JsonObject;
        RunsToken: JsonToken;
        RunToken: JsonToken;
    begin
        NativeSetup(Mapping, 1);
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Run completed');
        Assert.AreEqual(UserSecurityId(), CopyRun.SystemCreatedBy, 'Audit keeps the executing user');
        Mapping.Get(Mapping.ID);
        Mapping."Source Table ID" := Database::"Copy Marker Target ori";
        Mapping."Destination Table ID" := Database::"Copy Marker Source ori";
        Mapping.Modify(false);
        Commit();
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyRun.Get", MsgRunIdRequest(Format(CopyRun.ID, 0, 4)));
        MsgAssertSuccess(Response);
        Response.Get('runs', RunsToken);
        RunsToken.AsArray().Get(0, RunToken);
        Assert.AreEqual(Database::"Copy Marker Source ori", MsgTokenInt(RunToken, 'sourceTableId'), 'Historical source remains fixed');
        Assert.AreEqual(Database::"Copy Marker Target ori", MsgTokenInt(RunToken, 'destinationTableId'), 'Historical destination remains fixed');
        Assert.AreEqual(1, MsgTokenInt(RunToken, 'inserted'), 'Committed count is audited');
        NativeAssertSafe(CopyRun.ID);
        Mapping."Source Table ID" := Database::"Copy Marker Source ori";
        Mapping."Destination Table ID" := Database::"Copy Marker Target ori";
        Mapping.Modify(false);
        NativeCleanup();
    end;

    /// <summary>#348: one restricted table makes a selected set restricted before any open table is copied.</summary>
    [Test]
    procedure AC348_MixedSelectionPreflight()
    var
        Mapping: Record "Copy Table Mapping ori";
        Restricted: Record "Copy Table Mapping ori";
        Selection: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        Task: Codeunit "Copy Table Task ori";
    begin
        NativeSetup(Mapping, 2);
        CreateMapping(Restricted, Database::"Copy Marker Line Source ori", Database::"Job Queue Entry", 0, false);
        Selection.SetFilter(ID, '%1|%2', Mapping.ID, Restricted.ID);
        Commit();
        asserterror Task.CheckMappingsContext(Selection);
        Assert.ExpectedError('ORI-COPY-SetupModeRequired');
        Assert.IsTrue(Target.IsEmpty(), 'No earlier open table was copied');
        NativeCleanup();
    end;

    /// <summary>#348: a job that became restricted is refused before any source row or target write.</summary>
    [Test]
    procedure AC348_QueuedMappingBecomesRestricted()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        Entry: Record "Job Queue Entry";
        Bound: Codeunit "Data Copy Tests ori";
        Languages: List of [Integer];
        LanguageId: Integer;
        SavedLanguage: Integer;
    begin
        NativeSetup(Mapping, 1);
        Entry.Init();
        Entry."Record ID to Process" := Mapping.RecordId();
        Entry."Object ID to Run" := Codeunit::"Copy Table Job Queue ori";
        Bound.NativeSetPolicyCase(1);
        BindSubscription(Bound);
        SavedLanguage := GlobalLanguage();
        Languages.Add(1033);
        Languages.Add(1039);
        foreach LanguageId in Languages do begin
            GlobalLanguage(LanguageId);
            asserterror Codeunit.Run(Codeunit::"Copy Table Job Queue ori", Entry);
            if LanguageId = 1033 then
                Assert.ExpectedError('ORI-COPY-SetupModeRequired')
            else
                Assert.ExpectedError('ORI-COPY-SetupModeRequired');
        end;
        GlobalLanguage(SavedLanguage);
        UnbindSubscription(Bound);
        Assert.IsTrue(Target.IsEmpty(), 'Reclassification prevents writes');
        NativeCleanup();
    end;

    local procedure MsgAssertR1Refusal(Mapping: Record "Copy Table Mapping ori"; Code: Text)
    var
        Response: JsonObject;
    begin
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", MsgRequest(Mapping.Code, 'schema'));
        MsgAssertRefused(Response, Code);
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", MsgConfirm(Mapping, 2));
        MsgAssertRefused(Response, Code);
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", MsgConfirm(Mapping, 2));
        MsgAssertRefused(Response, 'SetupModeRequired');
    end;

    local procedure MsgTokenInt(Token: JsonToken; KeyName: Text): Integer
    var
        Value: JsonToken;
    begin
        Assert.IsTrue(Token.AsObject().Get(KeyName, Value), 'Missing ' + KeyName);
        exit(Value.AsValue().AsInteger());
    end;

    /// <summary>Selects a R1 fixture for this test instance: 1 = protected target, 3 = sensitive source field.</summary>
    procedure NativeSetPolicyCase(CaseNo: Integer)
    begin
        NativeRestrictTarget := CaseNo = 1;
        NativeSensitiveSourceField := CaseNo = 3;
        ClassifierFailure := CaseNo = 4;
        ProtectedFixture := CaseNo = 5;
    end;

    var
        ClassifierFailure: Boolean;
        BoundaryFailure: Boolean;
        BoundaryArmed: Boolean;
        ProtectedFixture: Boolean;
        InsertEvents: Integer;
        ModifyEvents: Integer;
        ValidateEvents: Integer;

    /// <summary>#348: protected match keys, mapped values and native error text never reach copy responses or run logs.</summary>
    [Test]
    procedure AC348_ProtectedKeyAndNativeError()
    var
        Mapping: Record "Copy Table Mapping ori";
        Source: Record "Test Copy Parent ori";
        Target: Record "Test Copy Child ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Bound: Codeunit "Data Copy Tests ori";
        Check: Codeunit "Copy Mapping Check ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
        Response: Text;
    begin
        ResetFixtures();
        Source.Init();
        Source.Code := 'X348-SECRET-KEY';
        Source.Description := 'ZX-LEAK-348-VALUE';
        Source.Insert();
        CreateMapping(Mapping, Database::"Test Copy Parent ori", Database::"Test Copy Child ori", 0, false);
        Mapping.Code := 'X348-PROTECTED';
        Mapping."Match Strategy" := Mapping."Match Strategy"::Fields;
        Mapping."Match Fields" := 'Code';
        Mapping."Run Modify Trigger" := true;
        Mapping.Modify(true);
        Commit();
        Bound.NativeSetPolicyCase(5);
        BindSubscription(Bound);
        Assert.IsTrue(Check.IsSensitive(Database::"Test Copy Child ori", 1), 'Target match key is protected');
        Assert.IsTrue(Check.IsSensitive(Database::"Test Copy Child ori", 2), 'Target value is protected');
        Response := MsgDispatchText("Message Type ori"::"Orchestrator.CopyMapping.Preview", MsgRequest(Mapping.Code, 'simulate'));
        Assert.IsFalse(Response.Contains(Source.Code), 'Preview hides protected key');
        Assert.IsFalse(Response.Contains(Source.Description), 'Preview hides protected value');
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Read-protected target remains writable');
        NativeAssertSafe(CopyRun.ID);
        Source.Description := 'ZX-LEAK-348-FAIL';
        Source.Modify();
        Commit();
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Assert.AreEqual(CopyRun.Status::Failed, CopyRun.Status, 'Native trigger failure is recorded');
        NativeAssertSafe(CopyRun.ID);
        Response := MsgDispatchText("Message Type ori"::"Orchestrator.CopyRun.Get", MsgRunIdRequest(Format(CopyRun.ID, 0, 4)));
        Assert.IsFalse(Response.Contains(Source.Code), 'Run response hides protected key');
        Assert.IsFalse(Response.Contains(Source.Description), 'Run response hides native error value');
        Assert.IsFalse(Response.Contains('Synthetic validation'), 'Native error text is discarded');
        UnbindSubscription(Bound);
        Target.Get(Source.Code);
        Assert.AreEqual('ZX-LEAK-348-VALUE', Target.Description, 'Failed native write was rolled back');
        Target.Delete();
        Source.Delete();
        DeleteMapping(Mapping);
        Commit();
    end;

    /// <summary>#348: classifier failures are redacted from Run and Enqueue, with no business or job writes.</summary>
    [Test]
    procedure AC348_ClassifierFailureIsNotForegroundOnly()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        Entry: Record "Job Queue Entry";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Issue: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori";
        Bound: Codeunit "Data Copy Tests ori";
        Engine: Codeunit "Internal Copy Table ori";
        ListPage: TestPage "Copy Tables Mapping ori";
        EmptyId: Guid;
        IssuesBefore: Integer;
        JobsBefore: Integer;
        Response: Text;
    begin
        MsgSetup(Mapping, 1);
        Mapping.Get(Mapping.ID);
        JobsBefore := Entry.Count();
        IssuesBefore := Issue.Count();
        Bound.NativeSetPolicyCase(4);
        BindSubscription(Bound);
        asserterror Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Assert.ExpectedError('ORI-COPY-ClassificationFailed');
        Assert.IsFalse(GetLastErrorText().Contains('ZX-CLASSIFIER-348'), 'Engine discards marker');
        Assert.IsFalse(GetLastErrorText().Contains('CLASSIFIER_348'), 'Engine discards subscriber text');
        asserterror Engine.Enqueue(Mapping.ID);
        Assert.ExpectedError('ORI-COPY-ClassificationFailed');
        Assert.IsFalse(GetLastErrorText().Contains('ZX-CLASSIFIER-348'), 'Engine discards marker');
        Assert.IsFalse(GetLastErrorText().Contains('CLASSIFIER_348'), 'Engine discards subscriber text');
        Response := MsgDispatchText("Message Type ori"::"Orchestrator.CopyMapping.Run", MsgConfirm(Mapping, 1));
        Assert.IsTrue(Response.Contains('ClassificationFailed'), 'Run returns stable failure');
        Assert.IsFalse(Response.Contains('CLASSIFIER_348') or Response.Contains('ZX-CLASSIFIER-348'), 'Run discards subscriber text');
        Assert.IsFalse(Response.Contains('SetupModeRequired'), 'Failure is not a restriction');
        Assert.IsFalse(Response.Contains('ForegroundOnly'), 'An error is not a restricted classification');
        Response := MsgDispatchText("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", MsgConfirm(Mapping, 1));
        Assert.IsTrue(Response.Contains('ClassificationFailed'), 'Enqueue returns stable failure');
        Assert.IsFalse(Response.Contains('CLASSIFIER_348') or Response.Contains('ZX-CLASSIFIER-348'), 'Enqueue discards subscriber text');
        Assert.IsFalse(Response.Contains('SetupModeRequired'), 'Failure is not a restriction');
        Assert.IsFalse(Response.Contains('ForegroundOnly'), 'An error is not a restricted classification');
        Response := MsgDispatchText("Message Type ori"::"Orchestrator.CopyMapping.Preview", MsgRequest(Mapping.Code, 'schema'));
        Assert.IsTrue(Response.Contains('ClassificationFailed'), 'Preview returns stable failure');
        Assert.IsFalse(Response.Contains('CLASSIFIER_348') or Response.Contains('ZX-CLASSIFIER-348'), 'Preview discards subscriber text');
        ListPage.OpenView();
        ListPage.GoToRecord(Mapping);
        asserterror ListPage.CopyTableData.Invoke();
        Assert.ExpectedError('ORI-COPY-ClassificationFailed');
        Assert.IsFalse(GetLastErrorText().Contains('ZX-CLASSIFIER-348'), 'Page discards marker');
        ListPage.Close();
        Entry.Init();
        Entry."Record ID to Process" := Mapping.RecordId();
        asserterror Codeunit.Run(Codeunit::"Copy Table Job Queue ori", Entry);
        Assert.ExpectedError('ORI-COPY-ClassificationFailed');
        Assert.IsFalse(GetLastErrorText().Contains('ZX-CLASSIFIER-348'), 'Job discards marker');
        UnbindSubscription(Bound);
        Assert.AreEqual(IssuesBefore, Issue.Count(), 'No issue created');
        Assert.IsTrue(Target.IsEmpty(), 'No target write');
        Assert.AreEqual(JobsBefore, Entry.Count(), 'No job entry');
        CopyRun.SetRange("Mapping ID", Mapping.ID);
        Assert.IsTrue(CopyRun.IsEmpty(), 'No run created');
        MsgCleanup();
    end;

    /// <summary>#348: a classifier error after one committed batch fails the run even when row errors would be skipped.</summary>
    [Test]
    procedure AC348_ClassifierFailsAfterBatch()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Bound: Codeunit "Data Copy Tests ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
    begin
        NativeSetup(Mapping, 2);
        Mapping.Code := 'X348-BATCH';
        Mapping."Batch Size" := 1;
        Mapping."On Error" := Mapping."On Error"::SkipRow;
        Mapping.Modify(true);
        Commit();
        Bound.NativeSetBoundary(Mapping.ID, 8);
        BindSubscription(Bound);
        asserterror Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Assert.ExpectedError('ORI-COPY-ClassificationFailed');
        Assert.IsFalse(GetLastErrorText().Contains('CLASSIFIER_348') or GetLastErrorText().Contains('ZX-CLASSIFIER-348'), 'Batch failure discards subscriber text');
        UnbindSubscription(Bound);
        Assert.AreEqual(1, Target.Count(), 'Only the first committed batch remains');
        CopyRun.SetRange("Mapping ID", Mapping.ID);
        Assert.IsTrue(CopyRun.FindFirst(), 'Run audit remains');
        Assert.AreEqual(CopyRun.Status::Failed, CopyRun.Status, 'Protection errors cannot return a successful or stopped run');
        Assert.AreEqual(CopyRun."Issue Code"::ClassificationFailed, CopyRun."Issue Code", 'Stable run failure code');
        NativeAssertSafe(CopyRun.ID);
        NativeCleanup();
    end;

    /// <summary>#348: a second mapping boundary failure preserves the first committed copy and its completed run.</summary>
    [Test]
    procedure AC348_BoundaryClassifierFailure()
    var
        Mapping: Record "Copy Table Mapping ori";
        Second: Record "Copy Table Mapping ori";
        SourceLine: Record "Copy Marker Line Source ori";
        Target: Record "Copy Marker Target ori";
        TargetLine: Record "Copy Marker Line Target ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Issue: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori";
        Entry: Record "Job Queue Entry";
        Bound: Codeunit "Data Copy Tests ori";
    begin
        NativeSetup(Mapping, 1);
        CreateMapping(Second, Database::"Copy Marker Line Source ori", Database::"Copy Marker Line Target ori", 0, false);
        SourceLine.Init();
        SourceLine."No." := 1;
        SourceLine.Value := 'ZX-SECOND-348';
        SourceLine.Insert();
        Commit();
        Bound.NativeArmBoundaryFailure();
        BindSubscription(Bound);
        asserterror Codeunit.Run(Codeunit::"Copy Table Job Queue ori", Entry);
        Assert.ExpectedError('ORI-COPY-ClassificationFailed');
        Assert.IsFalse(GetLastErrorText().Contains('CLASSIFIER_348') or GetLastErrorText().Contains('ZX-CLASSIFIER-348'), 'Boundary error is value-free');
        UnbindSubscription(Bound);
        Assert.AreEqual(1, Target.Count(), 'First committed business row remains');
        Assert.IsTrue(TargetLine.IsEmpty(), 'Second mapping writes nothing');
        CopyRun.SetRange("Mapping ID", Mapping.ID);
        Assert.IsTrue(CopyRun.FindFirst(), 'First run remains');
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'First run stays completed');
        NativeAssertSafe(CopyRun.ID);
        CopyRun.SetRange("Mapping ID", Second.ID);
        Assert.IsTrue(CopyRun.IsEmpty(), 'Second mapping starts no run');
        Issue.SetRange(Code, Issue.Code::Failed);
        Assert.IsTrue(Issue.IsEmpty(), 'No native error issue created by classifier');
        NativeCleanup();
    end;

    /// <summary>Arms a synthetic classifier failure only after the first table completes.</summary>
    procedure NativeArmBoundaryFailure()
    begin
        BoundaryArmed := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Copy Table Task ori", 'OnAfterCopyTableData', '', false, false)]
    local procedure NativeFailNextBoundary(CopyTableDataInterface: Interface "Copy Table Data Transfer ori"; var CopyTableMapping: Record "Copy Table Mapping ori"; var Progress: Codeunit "Copy Table Progress Dialog ori")
    begin
        if BoundaryArmed and (CopyTableMapping."Source Table ID" = Database::"Copy Marker Source ori") then
            BoundaryFailure := true;
    end;

    /// <summary>#348: a protected filter is refused; removing only the filter permits the same open-field mapping.</summary>
    [Test]
    procedure AC348_ProtectedFilterRefusedWithoutOracle()
    var
        Mapping: Record "Copy Table Mapping ori";
        Rule: Record "Copy Field Rule ori";
        Target: Record "Copy Marker Target ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Bound: Codeunit "Data Copy Tests ori";
        Check: Codeunit "Copy Mapping Check ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
    begin
        NativeSetup(Mapping, 2);
        // The protected Value field is only a filter, not a copied field or match key.
        Rule.Get(Mapping.ID, 2);
        Rule.Delete(true);
        // The expected validation error rolls back its transaction; retain the unmapped-field fixture.
        Commit();
        Mapping.Get(Mapping.ID);
        Mapping."Source Table View" := 'WHERE(Value=CONST(ZX-LEAK-1))';
        Bound.NativeSetPolicyCase(3);
        BindSubscription(Bound);
        asserterror Check.ValidateHeader(Mapping);
        Assert.ExpectedError('InvalidFilter');
        Assert.IsTrue(Target.IsEmpty(), 'Protected filter writes nothing');
        Mapping."Source Table View" := '';
        Clear(Mapping."Source Table Filter");
        Mapping.Modify(true);
        Commit();
        Check.ValidateHeader(Mapping);
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'No-filter mapping completes');
        Assert.AreEqual(2, Target.Count(), 'No-filter mapping copies both source rows');
        UnbindSubscription(Bound);
        NativeCleanup();
    end;

    /// <summary>#348: the page action refuses a restricted selection before any copy or run write.</summary>
    [Test]
    procedure AC348_RestrictedPageSelectionWritesNothing()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Bound: Codeunit "Data Copy Tests ori";
        ListPage: TestPage "Copy Tables Mapping ori";
        SetupModeRequiredLbl: Label 'Copy Table runs only in setup mode. Turn on setup mode to import data.', Locked = true;
        SetupModeRequiredIcelandicTok: Label 'Copy Table keyrist aðeins í uppsetningarham. Kveiktu á uppsetningarham til að flytja inn gögn.', Locked = true;
    begin
        NativeSetup(Mapping, 1);
        Bound.NativeSetPolicyCase(1);
        BindSubscription(Bound);
        ListPage.OpenView();
        ListPage.GoToRecord(Mapping);
        asserterror ListPage.CopyTableData.Invoke();
        if GlobalLanguage() = 1039 then
            Assert.ExpectedError(SetupModeRequiredIcelandicTok)
        else
            Assert.ExpectedError(SetupModeRequiredLbl);
        ListPage.Close();
        UnbindSubscription(Bound);
        Assert.IsTrue(Target.IsEmpty(), 'Page preflight writes no target rows');
        CopyRun.SetRange("Mapping ID", Mapping.ID);
        Assert.IsTrue(CopyRun.IsEmpty(), 'Page preflight creates no run');
        NativeCleanup();
    end;

    /// <summary>#348: catch-all jobs refuse a restricted included mapping before copying an open one.</summary>
    [Test]
    procedure AC348_CatchAllJobPreflight()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        Entry: Record "Job Queue Entry";
        Bound: Codeunit "Data Copy Tests ori";
    begin
        NativeSetup(Mapping, 1);
        Bound.NativeSetPolicyCase(1);
        BindSubscription(Bound);
        asserterror Codeunit.Run(Codeunit::"Copy Table Job Queue ori", Entry);
        if GlobalLanguage() = 1039 then
            Assert.ExpectedError('ORI-COPY-SetupModeRequired')
        else
            Assert.ExpectedError('ORI-COPY-SetupModeRequired');
        UnbindSubscription(Bound);
        Assert.IsTrue(Target.IsEmpty(), 'Catch-all preflight writes no rows');
        NativeCleanup();
    end;

    /// <summary>#338: read-restricts Copy Marker Target ori on this bound test instance only.</summary>
    procedure NativeSetTargetReadRestricted(Restricted: Boolean)
    begin
        NativeReadRestrictTarget := Restricted;
    end;

    [EventSubscriber(ObjectType::Table, Database::Origo.Bifrost."Message Argument ori", 'OnAfterIsFieldReadRestrictedForDataRecords', '', false, false)]
    local procedure NativeSensitiveField(TableNo: Integer; FieldNo: Integer; var IsRestricted: Boolean)
    begin
        if ClassifierFailure and (TableNo = Database::"Copy Marker Source ori") then
            Error('CLASSIFIER_348 ZX-CLASSIFIER-348');
        if ProtectedFixture and (TableNo = Database::"Test Copy Child ori") and (FieldNo in [1, 2]) then
            IsRestricted := true;
        if NativeSensitiveSourceField and (TableNo = Database::"Copy Marker Source ori") and (FieldNo = 2) then
            IsRestricted := true;
    end;

    local procedure MsgSetup(var Mapping: Record "Copy Table Mapping ori"; Rows: Integer)
    var
        Source: Record "Copy Marker Source ori";
        Index: Integer;
    begin
        MsgCleanup();
        for Index := 1 to Rows do begin
            Source.Init();
            Source."No." := Index;
            Source.Value := 'ZX-LEAK-' + Format(Index, 0, 9);
            Source.Amount := Index;
            Source.Insert();
        end;
        Mapping.Init();
        Mapping.ID := CreateGuid();
        Mapping.Validate("Source Table ID", Database::"Copy Marker Source ori");
        Mapping.Validate("Destination Table ID", Database::"Copy Marker Target ori");
        Mapping."Conflict Mode" := Mapping."Conflict Mode"::InsertOrModify;
        Mapping.Atomic := false;
        Mapping.Insert(true);
        Mapping.SelectAllFields();
        Mapping.Code := 'BIFT-285';
        Mapping.Modify(true);
        Commit();
    end;

    local procedure MsgCleanup()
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
        Mapping.Reset();
        Mapping.SetRange("Source Table ID", Database::"Copy Marker Source ori");
        if Mapping.FindSet() then
            repeat
                Mapping.Delete(true);
            until Mapping.Next() = 0;
        Source.DeleteAll();
        Target.DeleteAll();
        Commit();
    end;

    local procedure MsgRequest(MappingCode: Text; Level: Text) Result: JsonObject
    begin
        if MappingCode <> '' then
            Result.Add('code', MappingCode);
        if Level <> '' then
            Result.Add('level', Level);
    end;

    local procedure MsgRunIdRequest(RunId: Text) Result: JsonObject
    begin
        Result.Add('runId', RunId);
    end;

    local procedure MsgConfirm(Mapping: Record "Copy Table Mapping ori"; ExpectedCount: Integer) Result: JsonObject
    begin
        Result.Add('code', Mapping.Code);
        Result.Add('expectedCount', ExpectedCount);
        Result.Add('version', Mapping.Version);
    end;

    local procedure MsgDispatch(MessageType: Enum "Message Type ori"; Body: JsonObject) Response: JsonObject
    begin
        Response := MsgDispatchWith(MessageType, Body, false);
    end;

    /// <summary>Runs CopyMapping.Run on a bare argument. GetInvocationSource is Direct, the same cap branch as Queue and Task.</summary>
    local procedure MsgRunDirect(Body: JsonObject) Response: JsonObject
    var
        TempArgument: Record "Message Argument ori";
        Handler: Codeunit "Copy Msg Handler ori";
    begin
        TempArgument.ID := CreateGuid();
        TempArgument.Insert();
        TempArgument.SetRequestJson(Body);
        Assert.AreEqual("Invocation Source ori"::Direct, TempArgument.GetInvocationSource(), 'A bare argument is Direct');
        Handler.ExecuteRun(TempArgument);
        Response := TempArgument.GetResponseJson();
    end;

    local procedure MsgDispatchOmit(MessageType: Enum "Message Type ori"; Body: JsonObject) Response: JsonObject
    begin
        Response := MsgDispatchWith(MessageType, Body, true);
    end;

    local procedure MsgDispatchText(MessageType: Enum "Message Type ori"; Body: JsonObject) Text: Text
    var
        Response: JsonObject;
    begin
        Response := MsgDispatchWith(MessageType, Body, false);
        Response.WriteTo(Text);
    end;

    local procedure MsgDispatchWith(MessageType: Enum "Message Type ori"; Body: JsonObject; OmitCommit: Boolean) Response: JsonObject
    begin
        Response := MsgDispatchFrom(MessageType, Body, OmitCommit, '');
    end;

    local procedure MsgDispatchFrom(MessageType: Enum "Message Type ori"; Body: JsonObject; OmitCommit: Boolean; Source: Text[250]) Response: JsonObject
    var
        Dispatcher: Codeunit "Dispatcher ori";
        ResponseTempBlob: Codeunit "Temp Blob";
        RequestBody: BigText;
        RequestText: Text;
        ResponseInStream: InStream;
        ContentType: Text[100];
        TaskId: Guid;
        MessageId: Guid;
        ResponseTime: Duration;
    begin
        Body.WriteTo(RequestText);
        RequestBody.AddText(RequestText);
        Dispatcher.EnqueueAndProcess(MessageType, "Message Version ori"::"1.0", '', Source, 'application/json', RequestBody,
            TaskId, GlobalLanguage(), MessageId, ResponseTempBlob, ContentType, ResponseTime, OmitCommit);
        ResponseTempBlob.CreateInStream(ResponseInStream, TextEncoding::UTF8);
        Assert.IsTrue(Response.ReadFrom(ResponseInStream), 'JSON response');
    end;

    local procedure MsgAssertSuccess(Response: JsonObject)
    var
        Token: JsonToken;
        Text: Text;
    begin
        Response.WriteTo(Text);
        Assert.IsTrue(Response.Get('status', Token), 'Response status: ' + Text);
        Assert.AreEqual('Success', Token.AsValue().AsText(), Text);
    end;

    local procedure MsgAssertRefused(Response: JsonObject; Snippet: Text)
    var
        Text: Text;
    begin
        Response.WriteTo(Text);
        Assert.IsFalse(Text.Contains('"status":"Success"'), 'Refused: ' + Text);
        Assert.IsTrue(Text.Contains(Snippet), 'Expected ' + Snippet + ' in ' + Text);
        Assert.IsFalse(Text.Contains('ZX-LEAK'), 'No marker in a refusal');
    end;

    local procedure MsgAssertSameNotFound(Actual: Text; Expected: Text)
    var
        ActualResponse: JsonObject;
        ExpectedResponse: JsonObject;
    begin
        Assert.IsTrue(ActualResponse.ReadFrom(Actual), 'Foreign response is JSON');
        Assert.IsTrue(ExpectedResponse.ReadFrom(Expected), 'Missing response is JSON');
        Assert.AreEqual('RecordNotFound', MsgGetText(ActualResponse, 'code'), 'Foreign response code');
        Assert.AreEqual('RecordNotFound', MsgGetText(ExpectedResponse, 'code'), 'Missing response code');
        Assert.AreEqual(MsgGetText(ExpectedResponse, 'error'), MsgGetText(ActualResponse, 'error'), 'Identical error');
        Assert.AreEqual(MsgGetText(ExpectedResponse, 'parameter'), MsgGetText(ActualResponse, 'parameter'), 'Identical parameter');
        Assert.AreEqual(MsgGetText(ExpectedResponse, 'expected'), MsgGetText(ActualResponse, 'expected'), 'Identical expected');
        Assert.AreEqual(MsgGetText(ExpectedResponse, 'nextStep'), MsgGetText(ActualResponse, 'nextStep'), 'Identical nextStep');
    end;

    local procedure MsgLastRequest(MappingCode: Text) Result: JsonObject
    begin
        Result.Add('code', MappingCode);
        Result.Add('last', 5);
    end;

    local procedure MsgJsonText(Response: JsonObject) Text: Text
    begin
        Response.WriteTo(Text);
    end;

    local procedure MsgSourceIds() Ids: List of [Text]
    var
        Source: Record "Copy Marker Source ori";
    begin
        if Source.FindSet() then
            repeat
                Ids.Add(LowerCase(Format(Source.SystemId, 0, 4)));
            until Source.Next() = 0;
    end;

    local procedure MsgAssertNoLeak(Content: Text; Ids: List of [Text]; Context: Text)
    var
        Lower: Text;
        Id: Text;
    begin
        Assert.IsFalse(Content.Contains('ZX-LEAK'), 'Marker in ' + Context);
        Lower := LowerCase(Content);
        foreach Id in Ids do
            Assert.IsFalse(Lower.Contains(Id), 'Source SystemId in ' + Context);
    end;

    local procedure MsgAssertRunRowsSafe(RunId: Guid; Ids: List of [Text])
    var
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Issue: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori";
        Row: RecordRef;
    begin
        CopyRun.Get(RunId);
        Row.GetTable(CopyRun);
        MsgAssertRowSafe(Row, Ids, 'Copy Table Run');
        Issue.SetRange("Run ID", RunId);
        if Issue.FindSet() then
            repeat
                Row.GetTable(Issue);
                MsgAssertRowSafe(Row, Ids, 'Copy Table Run Issue');
            until Issue.Next() = 0;
    end;

    local procedure MsgAssertMessagesSafe(Since: DateTime; Ids: List of [Text])
    var
        Metadata: Record AllObjWithCaption;
        Messages: RecordRef;
        Readable: Integer;
    begin
        // Foundation keeps Message ori internal; read the persisted request/response blobs without consuming internals.
        Metadata.SetRange("Object Type", Metadata."Object Type"::Table);
        Metadata.SetRange("Object Name", 'Message ori');
        Metadata.FindFirst();
        Messages.Open(Metadata."Object ID");
        Messages.Field(Messages.SystemCreatedAtNo()).SetFilter('>=%1', Since);
        Assert.IsTrue(Messages.FindSet(), 'The message types persisted their messages');
        repeat
            if MsgAssertRowSafe(Messages, Ids, 'Message ori') then
                Readable += 1;
        until Messages.Next() = 0;
        Messages.Close();
        Assert.IsTrue(Readable > 0, 'The persisted message bodies are readable text');
    end;

    /// <summary>Checks every field of a row, Blob content included; returns true when a Blob holds a JSON status (readable, not compressed).</summary>
    local procedure MsgAssertRowSafe(var Row: RecordRef; Ids: List of [Text]; Context: Text) HasStatus: Boolean
    var
        TempBlob: Codeunit "Temp Blob";
        Field: FieldRef;
        InStream: InStream;
        Content: Text;
        Chunk: Text;
        Index: Integer;
    begin
        for Index := 1 to Row.FieldCount() do begin
            Field := Row.FieldIndex(Index);
            if Field.Type = FieldType::Blob then begin
                Field.CalcField();
                Clear(TempBlob);
                TempBlob.FromFieldRef(Field);
                Content := '';
                if TempBlob.HasValue() then begin
                    TempBlob.CreateInStream(InStream, TextEncoding::UTF8);
                    while not InStream.EOS() do begin
                        InStream.ReadText(Chunk);
                        Content += Chunk;
                    end;
                end;
                if Content.Contains('"status"') then
                    HasStatus := true;
            end else
                Content := Format(Field.Value, 0, 9);
            MsgAssertNoLeak(Content, Ids, Context + ' field ' + Field.Name);
        end;
    end;

    local procedure MsgGetInt(Response: JsonObject; KeyName: Text): Integer
    var
        Token: JsonToken;
    begin
        Assert.IsTrue(Response.Get(KeyName, Token), 'Missing ' + KeyName);
        exit(Token.AsValue().AsInteger());
    end;

    local procedure MsgGetBool(Response: JsonObject; KeyName: Text): Boolean
    var
        Token: JsonToken;
    begin
        Assert.IsTrue(Response.Get(KeyName, Token), 'Missing ' + KeyName);
        exit(Token.AsValue().AsBoolean());
    end;

    local procedure MsgGetText(Response: JsonObject; KeyName: Text): Text
    var
        Token: JsonToken;
    begin
        Assert.IsTrue(Response.Get(KeyName, Token), 'Missing ' + KeyName);
        exit(Token.AsValue().AsText());
    end;

    local procedure MsgGetCount(Response: JsonObject; KeyName: Text): Integer
    var
        Token: JsonToken;
        Counts: JsonToken;
    begin
        Assert.IsTrue(Response.Get('counts', Counts), 'Missing counts');
        Assert.IsTrue(Counts.AsObject().Get(KeyName, Token), 'Missing count ' + KeyName);
        exit(Token.AsValue().AsInteger());
    end;

    /// <summary>#338 AC01: a PrimaryKey trial on an empty read-restricted write-open target plans every insert.</summary>
    [Test]
    procedure Scenario_AC01_RestrictedTrialWouldInsert()
    var
        Mapping: Record "Copy Table Mapping ori";
        TempIssues: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori" temporary;
        Bound: Codeunit "Data Copy Tests ori";
        Engine: Codeunit "Internal Copy Table ori";
        WouldInsert: Integer;
        WouldModify: Integer;
        WouldSkip: Integer;
    begin
        BindRestrictedTarget(Bound, Mapping, RestrictedRows());
        Engine.Preview(Mapping.ID, true, false, WouldInsert, WouldModify, WouldSkip, TempIssues);
        UnbindRestrictedTarget(Bound);
        Assert.AreEqual(RestrictedRows(), WouldInsert, 'Trial would insert every source row');
        NativeCleanup();
    end;

    /// <summary>#338 AC02: that trial records no issue rows.</summary>
    [Test]
    procedure Scenario_AC02_RestrictedTrialNoIssues()
    var
        Mapping: Record "Copy Table Mapping ori";
        TempIssues: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori" temporary;
        Bound: Codeunit "Data Copy Tests ori";
        Engine: Codeunit "Internal Copy Table ori";
        WouldInsert: Integer;
        WouldModify: Integer;
        WouldSkip: Integer;
    begin
        BindRestrictedTarget(Bound, Mapping, RestrictedRows());
        Engine.Preview(Mapping.ID, true, false, WouldInsert, WouldModify, WouldSkip, TempIssues);
        UnbindRestrictedTarget(Bound);
        Assert.AreEqual(0, TempIssues.Count(), 'Trial wouldFail 0');
        NativeCleanup();
    end;

    /// <summary>#338 AC03: the first run inserts every source row on the restricted target.</summary>
    [Test]
    procedure Scenario_AC03_RestrictedRunInsertsRows()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Bound: Codeunit "Data Copy Tests ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
    begin
        BindRestrictedTarget(Bound, Mapping, RestrictedRows());
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        UnbindRestrictedTarget(Bound);
        Assert.AreEqual(RestrictedRows(), Target.Count(), 'Run inserted every source row');
        NativeCleanup();
    end;

    /// <summary>#338 AC04: the first run completes.</summary>
    [Test]
    procedure Scenario_AC04_RestrictedRunCompleted()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Bound: Codeunit "Data Copy Tests ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
    begin
        BindRestrictedTarget(Bound, Mapping, RestrictedRows());
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        UnbindRestrictedTarget(Bound);
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Run completed');
        NativeCleanup();
    end;

    /// <summary>#338 AC05: after the insert, a changed non-key field trials as a modify.</summary>
    [Test]
    procedure Scenario_AC05_RestrictedTrialWouldModify()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        TempIssues: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori" temporary;
        Bound: Codeunit "Data Copy Tests ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
        WouldInsert: Integer;
        WouldModify: Integer;
        WouldSkip: Integer;
    begin
        BindRestrictedTarget(Bound, Mapping, RestrictedRows());
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        ChangeRestrictedSourceAmounts();
        Commit();
        Engine.Preview(Mapping.ID, true, false, WouldInsert, WouldModify, WouldSkip, TempIssues);
        UnbindRestrictedTarget(Bound);
        Assert.AreEqual(RestrictedRows(), WouldModify, 'Trial would modify every row');
        NativeCleanup();
    end;

    /// <summary>#338 AC06: that rerun trial plans no inserts.</summary>
    [Test]
    procedure Scenario_AC06_RestrictedTrialNoInsert()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        TempIssues: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori" temporary;
        Bound: Codeunit "Data Copy Tests ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
        WouldInsert: Integer;
        WouldModify: Integer;
        WouldSkip: Integer;
    begin
        BindRestrictedTarget(Bound, Mapping, RestrictedRows());
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        ChangeRestrictedSourceAmounts();
        Commit();
        Engine.Preview(Mapping.ID, true, false, WouldInsert, WouldModify, WouldSkip, TempIssues);
        UnbindRestrictedTarget(Bound);
        Assert.AreEqual(0, WouldInsert, 'Trial would insert nothing on the rerun');
        NativeCleanup();
    end;

    /// <summary>#338 AC07: the rerun modifies every row.</summary>
    [Test]
    procedure Scenario_AC07_RestrictedRerunModified()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Bound: Codeunit "Data Copy Tests ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
    begin
        BindRestrictedTarget(Bound, Mapping, RestrictedRows());
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        ChangeRestrictedSourceAmounts();
        Commit();
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        UnbindRestrictedTarget(Bound);
        Assert.AreEqual(RestrictedRows(), CopyRun.Modified, 'Rerun modified every row');
        NativeCleanup();
    end;

    /// <summary>#338 AC08: the rerun completes.</summary>
    [Test]
    procedure Scenario_AC08_RestrictedRerunCompleted()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Bound: Codeunit "Data Copy Tests ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
    begin
        BindRestrictedTarget(Bound, Mapping, RestrictedRows());
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        ChangeRestrictedSourceAmounts();
        Commit();
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        UnbindRestrictedTarget(Bound);
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Rerun completed');
        NativeCleanup();
    end;

    /// <summary>#338 AC09: Preview of the restricted target does not return marker text.</summary>
    [Test]
    procedure Scenario_AC09_RestrictedPreviewResponseNoValues()
    var
        Mapping: Record "Copy Table Mapping ori";
        Bound: Codeunit "Data Copy Tests ori";
        Response: JsonObject;
        Text: Text;
    begin
        BindRestrictedTarget(Bound, Mapping, RestrictedRows());
        Mapping.Code := 'BIFT-338';
        Mapping.Modify(true);
        Commit();
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", MsgRequest(Mapping.Code, 'trial'));
        UnbindRestrictedTarget(Bound);
        MsgAssertSuccess(Response);
        Response.WriteTo(Text);
        Assert.IsFalse(Text.Contains('ZX-LEAK'), 'No marker in Preview');
        MsgCleanup();
    end;

    /// <summary>#338 AC10: Run of the restricted target does not return marker text.</summary>
    [Test]
    procedure Scenario_AC10_RestrictedRunResponseNoValues()
    var
        Mapping: Record "Copy Table Mapping ori";
        Bound: Codeunit "Data Copy Tests ori";
        Response: JsonObject;
        Text: Text;
    begin
        BindRestrictedTarget(Bound, Mapping, RestrictedRows());
        Mapping.Code := 'BIFT-338';
        Mapping.Modify(true);
        Commit();
        Mapping.Get(Mapping.ID);
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", MsgConfirm(Mapping, RestrictedRows()));
        UnbindRestrictedTarget(Bound);
        MsgAssertSuccess(Response);
        Response.WriteTo(Text);
        Assert.IsFalse(Text.Contains('ZX-LEAK'), 'No marker in Run');
        MsgCleanup();
    end;

    /// <summary>#338 AC11: missing Business Central read permission stops the run.</summary>
    [Test]
    procedure Scenario_AC11_NoTargetReadStopped()
    var
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
    begin
        ExecuteWithoutTargetRead(CopyRun);
        Assert.AreEqual(CopyRun.Status::Stopped, CopyRun.Status, 'Run stopped');
        NativeCleanup();
    end;

    /// <summary>#338 AC12: missing Business Central read permission is issue code Policy.</summary>
    [Test]
    procedure Scenario_AC12_NoTargetReadIssuePolicy()
    var
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
    begin
        ExecuteWithoutTargetRead(CopyRun);
        Assert.AreEqual(CopyRun."Issue Code"::Policy, CopyRun."Issue Code", 'Issue code Policy');
        NativeCleanup();
    end;

    /// <summary>#338 AC13: the Policy issue is stored at target field 0 and source field 0.</summary>
    [Test]
    procedure Scenario_AC13_NoTargetReadIssueFieldsZero()
    var
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Issue: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori";
    begin
        ExecuteWithoutTargetRead(CopyRun);
        Assert.IsTrue(Issue.Get(CopyRun.ID, Issue.Code::Policy, 0, 0), 'Policy issue at field 0/0');
        NativeCleanup();
    end;

    /// <summary>#338 AC14: the refused run writes no target row.</summary>
    [Test]
    procedure Scenario_AC14_NoTargetReadNoWrite()
    var
        Target: Record "Copy Marker Target ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
    begin
        ExecuteWithoutTargetRead(CopyRun);
        Assert.IsTrue(Target.IsEmpty(), 'Target stays empty');
        NativeCleanup();
    end;

    /// <summary>#338 AC15: the restricted trial insert holds under language 1039.</summary>
    [Test]
    procedure Scenario_AC15_RestrictedTrialWouldInsert1039()
    var
        SavedLanguage: Integer;
    begin
        SavedLanguage := GlobalLanguage();
        GlobalLanguage(1039);
        Scenario_AC01_RestrictedTrialWouldInsert();
        GlobalLanguage(SavedLanguage);
    end;

    /// <summary>#338 AC16: the restricted rerun modify holds under language 1039.</summary>
    [Test]
    procedure Scenario_AC16_RestrictedRerunModified1039()
    var
        SavedLanguage: Integer;
    begin
        SavedLanguage := GlobalLanguage();
        GlobalLanguage(1039);
        Scenario_AC07_RestrictedRerunModified();
        GlobalLanguage(SavedLanguage);
    end;

    /// <summary>#369 AC01: a Blob field is sensitive by type although Foundation reports nothing.</summary>
    [Test]
    procedure Scenario_AC01_ClassifierBlob()
    var
        Check: Codeunit "Copy Mapping Check ori";
    begin
        Assert.IsTrue(Check.IsSensitiveField(Database::"Copy Marker Source ori", 5), 'Blob is sensitive');
    end;

    /// <summary>#369 AC02: a Media field is sensitive by type.</summary>
    [Test]
    procedure Scenario_AC02_ClassifierMedia()
    var
        Check: Codeunit "Copy Mapping Check ori";
    begin
        Assert.IsTrue(Check.IsSensitiveField(Database::"Copy Marker Source ori", 6), 'Media is sensitive');
    end;

    /// <summary>#369 AC03: a MediaSet field is sensitive by type.</summary>
    [Test]
    procedure Scenario_AC03_ClassifierMediaSet()
    var
        Check: Codeunit "Copy Mapping Check ori";
    begin
        Assert.IsTrue(Check.IsSensitiveField(Database::"Copy Marker Source ori", 7), 'MediaSet is sensitive');
    end;

    /// <summary>#369 AC04: an open Text field is not sensitive.</summary>
    [Test]
    procedure Scenario_AC04_ClassifierOpenText()
    var
        Check: Codeunit "Copy Mapping Check ori";
    begin
        Assert.IsFalse(Check.IsSensitiveField(Database::"Copy Marker Source ori", 2), 'Open text is not sensitive');
    end;

    /// <summary>#369 AC05: a field that Foundation restricts is sensitive.</summary>
    [Test]
    procedure Scenario_AC05_ClassifierFoundation()
    var
        Bound: Codeunit "Data Copy Tests ori";
        Check: Codeunit "Copy Mapping Check ori";
    begin
        Bound.NativeSetPolicyCase(3);
        BindSubscription(Bound);
        Assert.IsTrue(Check.IsSensitiveField(Database::"Copy Marker Source ori", 2), 'Foundation restriction is sensitive');
        UnbindSubscription(Bound);
    end;

    /// <summary>#369 AC06: a probe failure fails closed.</summary>
    [Test]
    procedure Scenario_AC06_ProbeFailureFailsClosed()
    var
        Bound: Codeunit "Data Copy Tests ori";
        Check: Codeunit "Copy Mapping Check ori";
    begin
        Bound.NativeSetPolicyCase(4);
        BindSubscription(Bound);
        asserterror Check.IsSensitiveField(Database::"Copy Marker Source ori", 2);
        Assert.ExpectedError('ORI-COPY-ClassificationFailed');
        UnbindSubscription(Bound);
    end;

    /// <summary>#369 AC07: the failure text discards the subscriber text.</summary>
    [Test]
    procedure Scenario_AC07_ProbeFailureSanitised()
    var
        Bound: Codeunit "Data Copy Tests ori";
        Check: Codeunit "Copy Mapping Check ori";
    begin
        Bound.NativeSetPolicyCase(4);
        BindSubscription(Bound);
        asserterror Check.IsSensitiveField(Database::"Copy Marker Source ori", 2);
        Assert.IsFalse(GetLastErrorText().Contains('CLASSIFIER_348'), 'Subscriber text is discarded');
        UnbindSubscription(Bound);
    end;

    /// <summary>#369 AC08: authoring a header whose view filters a Media field is refused with InvalidFilter (parser or type branch).</summary>
    [Test]
    procedure Scenario_AC08_MediaFilterAuthoring()
    var
        Mapping: Record "Copy Table Mapping ori";
        Check: Codeunit "Copy Mapping Check ori";
    begin
        MsgSetup(Mapping, 1);
        Mapping.Get(Mapping.ID);
        Mapping."Source Table View" := 'WHERE(Picture=FILTER(<>''''))';
        asserterror Check.ValidateHeader(Mapping);
        Assert.ExpectedError('InvalidFilter');
        MsgCleanup();
    end;

    /// <summary>#369 AC09: Preview of a stored restricted-field filter answers Policy.</summary>
    [Test]
    procedure Scenario_AC09_FilterPreviewRefused()
    var
        Mapping: Record "Copy Table Mapping ori";
    begin
        Z4StoredFilter(Mapping, 'Value');
        Z4AssertPolicy(Z4Dispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", MsgRequest(Mapping.Code, 'simulate')));
        MsgCleanup();
    end;

    /// <summary>#369 AC10: the refused Preview carries no counts.</summary>
    [Test]
    procedure Scenario_AC10_RefusedPreviewNoCounts()
    var
        Mapping: Record "Copy Table Mapping ori";
        Text: Text;
    begin
        Z4StoredFilter(Mapping, 'Value');
        Text := MsgJsonText(Z4Dispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", MsgRequest(Mapping.Code, 'simulate')));
        Assert.IsTrue(Text.Contains('Policy'), Text);
        Assert.IsFalse(Text.Contains('expectedCount') or Text.Contains('sourceMatched') or Text.Contains('wouldInsert'), 'No counts: ' + Text);
        MsgCleanup();
    end;

    /// <summary>#369 AC11: Run of the same view answers Policy.</summary>
    [Test]
    procedure Scenario_AC11_FilterRunRefused()
    var
        Mapping: Record "Copy Table Mapping ori";
    begin
        Z4StoredFilter(Mapping, 'Value');
        Z4AssertPolicy(Z4Dispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", MsgConfirm(Mapping, 1)));
        MsgCleanup();
    end;

    /// <summary>#369 AC12: the refused Run writes nothing.</summary>
    [Test]
    procedure Scenario_AC12_RefusedRunWritesNothing()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        Before: Integer;
    begin
        Z4StoredFilter(Mapping, 'Value');
        Before := Target.Count();
        Z4AssertPolicy(Z4Dispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", MsgConfirm(Mapping, 1)));
        Assert.AreEqual(Before, Target.Count(), 'Refused Run writes nothing');
        MsgCleanup();
    end;

    /// <summary>#369 AC13: Enqueue of the same view answers Policy.</summary>
    [Test]
    procedure Scenario_AC13_FilterEnqueueRefused()
    var
        Mapping: Record "Copy Table Mapping ori";
    begin
        Z4StoredFilter(Mapping, 'Value');
        Z4AssertPolicy(Z4Dispatch("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", MsgConfirm(Mapping, 1)));
        MsgCleanup();
    end;

    /// <summary>#369 AC14: the refused Enqueue creates no job.</summary>
    [Test]
    procedure Scenario_AC14_RefusedEnqueueNoJob()
    var
        Mapping: Record "Copy Table Mapping ori";
        Job: Record "Job Queue Entry";
        Before: Integer;
    begin
        Z4StoredFilter(Mapping, 'Value');
        Before := Job.Count();
        Z4AssertPolicy(Z4Dispatch("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", MsgConfirm(Mapping, 1)));
        Assert.AreEqual(Before, Job.Count(), 'Refused Enqueue creates no job');
        MsgCleanup();
    end;

    /// <summary>#369 AC15: a filter on the open No. field keeps today's Preview count.</summary>
    [Test]
    procedure Scenario_AC15_OpenFilterPreserved()
    var
        Mapping: Record "Copy Table Mapping ori";
        Bound: Codeunit "Data Copy Tests ori";
        Response: JsonObject;
    begin
        Z4StoredFilter(Mapping, 'No.');
        Bound.NativeSetPolicyCase(3);
        BindSubscription(Bound);
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", MsgRequest(Mapping.Code, 'simulate'));
        UnbindSubscription(Bound);
        MsgAssertSuccess(Response);
        Assert.AreEqual(1, MsgGetInt(Response, 'expectedCount'), 'Open filter keeps the count');
        MsgCleanup();
    end;

    /// <summary>#369 AC25: a stored Constant rule with a Media source makes Run answer Policy.</summary>
    [Test]
    procedure Scenario_AC25_StoredZ5RunRefused()
    var
        Mapping: Record "Copy Table Mapping ori";
    begin
        Z5StoredRule(Mapping);
        Z4AssertPolicy(MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", MsgConfirm(Mapping, 2)));
        MsgCleanup();
    end;

    /// <summary>#369 AC26: that refused Run writes nothing.</summary>
    [Test]
    procedure Scenario_AC26_StoredZ5WritesNothing()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
    begin
        Z5StoredRule(Mapping);
        Z4AssertPolicy(MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", MsgConfirm(Mapping, 2)));
        Assert.IsTrue(Target.IsEmpty(), 'Refused Run writes nothing');
        MsgCleanup();
    end;

    /// <summary>#369 AC27: a Media to Media Copy rule is reported sensitive in the Preview schema.</summary>
    [Test]
    procedure Scenario_AC27_MediaFlaggedSensitive()
    var
        Mapping: Record "Copy Table Mapping ori";
        Response: JsonObject;
    begin
        MediaMapping(Mapping);
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", MsgRequest(Mapping.Code, 'schema'));
        MsgAssertSuccess(Response);
        Assert.IsTrue(MsgJsonText(Response).Contains('"sourceField":"Picture","sensitive":true'), MsgJsonText(Response));
        MsgCleanup();
    end;

    /// <summary>#369 AC28: classifying a Media field as sensitive does not make the mapping restricted.</summary>
    [Test]
    procedure Scenario_AC28_TypeKeepsEligibility()
    var
        Mapping: Record "Copy Table Mapping ori";
        Check: Codeunit "Copy Mapping Check ori";
    begin
        MediaMapping(Mapping);
        Assert.IsFalse(Check.IsRestrictedMapping(Mapping), 'Type classification keeps eligibility');
        MsgCleanup();
    end;

    /// <summary>#369 AC29: Preview trial with an insert candidate leaves the target row count unchanged.</summary>
    [Test]
    procedure Scenario_AC29_TrialInsertNoRow()
    var
        Target: Record "Copy Marker Target ori";
        Bound: Codeunit "Data Copy Tests ori";
    begin
        TrialPreview(false, Bound);
        Assert.AreEqual(0, Target.Count(), 'Trial inserts no row');
        MsgCleanup();
    end;

    /// <summary>#369 AC30: trial fires no OnBeforeInsertEvent on the target.</summary>
    [Test]
    procedure Scenario_AC30_TrialNoInsertTrigger()
    var
        Bound: Codeunit "Data Copy Tests ori";
    begin
        TrialPreview(false, Bound);
        Assert.AreEqual(0, Bound.TrialInserts(), 'Trial fires no OnBeforeInsert');
        MsgCleanup();
    end;

    /// <summary>#369 AC31: trial with a modify candidate fires no OnBeforeModifyEvent.</summary>
    [Test]
    procedure Scenario_AC31_TrialNoModifyTrigger()
    var
        Bound: Codeunit "Data Copy Tests ori";
    begin
        TrialPreview(true, Bound);
        Assert.AreEqual(0, Bound.TrialModifies(), 'Trial fires no OnBeforeModify');
        MsgCleanup();
    end;

    /// <summary>#369 AC32: trial leaves the stored target Value unchanged.</summary>
    [Test]
    procedure Scenario_AC32_TrialModifyNoChange()
    var
        Target: Record "Copy Marker Target ori";
        Bound: Codeunit "Data Copy Tests ori";
    begin
        TrialPreview(true, Bound);
        Target.Get(1);
        Assert.AreEqual('ZX-OLD', Target.Value, 'Stored value is unchanged');
        Assert.AreEqual(1, Target.Count(), 'No row added');
        MsgCleanup();
    end;

    /// <summary>#369 AC33: trial fires no OnBeforeValidateEvent on the target.</summary>
    [Test]
    procedure Scenario_AC33_TrialNoValidation()
    var
        Bound: Codeunit "Data Copy Tests ori";
    begin
        TrialPreview(false, Bound);
        Assert.AreEqual(0, Bound.TrialValidates(), 'Trial fires no OnBeforeValidate');
        MsgCleanup();
    end;

    /// <summary>Seeds one insert or modify candidate, arms the counters after seeding, and asserts a successful exact trial first (#369 ruling).</summary>
    local procedure TrialPreview(ModifyCase: Boolean; var Bound: Codeunit "Data Copy Tests ori")
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        Response: JsonObject;
        Token: JsonToken;
    begin
        MsgSetup(Mapping, 1);
        Mapping.Get(Mapping.ID);
        Mapping."Match Strategy" := Mapping."Match Strategy"::PrimaryKey;
        Mapping."Validate Fields" := true;
        Mapping."Run Insert Trigger" := true;
        Mapping."Run Modify Trigger" := true;
        Mapping.Modify(true);
        if ModifyCase then begin
            Target.Init();
            Target."No." := 1;
            Target.Value := 'ZX-OLD';
            Target.Insert(false);
        end;
        Commit();
        BindSubscription(Bound);
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", MsgRequest(Mapping.Code, 'trial'));
        UnbindSubscription(Bound);
        MsgAssertSuccess(Response);
        if ModifyCase then begin
            Assert.AreEqual(1, MsgGetCount(Response, 'wouldModify'), 'Modify candidate');
            Assert.AreEqual(0, MsgGetCount(Response, 'wouldInsert'), 'No insert candidate');
        end else begin
            Assert.AreEqual(1, MsgGetCount(Response, 'wouldInsert'), 'Insert candidate');
            Assert.AreEqual(0, MsgGetCount(Response, 'wouldModify'), 'No modify candidate');
        end;
        Assert.AreEqual(0, MsgGetCount(Response, 'wouldFail'), 'No failures');
        if Response.Get('issues', Token) then
            Assert.AreEqual(0, Token.AsArray().Count(), 'No issues');
    end;

    procedure TrialInserts(): Integer
    begin
        exit(InsertEvents);
    end;

    procedure TrialModifies(): Integer
    begin
        exit(ModifyEvents);
    end;

    procedure TrialValidates(): Integer
    begin
        exit(ValidateEvents);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Copy Marker Target ori", 'OnBeforeInsertEvent', '', false, false)]
    local procedure CountInsert(var Rec: Record "Copy Marker Target ori"; RunTrigger: Boolean)
    begin
        InsertEvents += 1;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Copy Marker Target ori", 'OnBeforeModifyEvent', '', false, false)]
    local procedure CountModify(var Rec: Record "Copy Marker Target ori"; var xRec: Record "Copy Marker Target ori"; RunTrigger: Boolean)
    begin
        ModifyEvents += 1;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Copy Marker Target ori", 'OnBeforeValidateEvent', 'Amount', false, false)]
    local procedure CountValidateAmount(var Rec: Record "Copy Marker Target ori"; var xRec: Record "Copy Marker Target ori"; CurrFieldNo: Integer)
    begin
        ValidateEvents += 1;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Copy Marker Target ori", 'OnBeforeValidateEvent', 'Value', false, false)]
    local procedure CountValidate(var Rec: Record "Copy Marker Target ori"; var xRec: Record "Copy Marker Target ori"; CurrFieldNo: Integer)
    begin
        ValidateEvents += 1;
    end;

    /// <summary>Stored (Modify(false)) view filtering the named field; the copied Value rule is removed so only the filter is restricted.</summary>
    local procedure Z4StoredFilter(var Mapping: Record "Copy Table Mapping ori"; FilterField: Text)
    var
        Rule: Record "Copy Field Rule ori";
    begin
        MsgSetup(Mapping, 2);
        Rule.Get(Mapping.ID, 2);
        Rule.Delete(true);
        Mapping.Get(Mapping.ID);
        if FilterField = 'Value' then
            Mapping."Source Table View" := 'WHERE(Value=CONST(ZX-LEAK-1))'
        else
            Mapping."Source Table View" := 'WHERE(No.=CONST(1))';
        // An open view is authored normally so that it becomes the stored filter; the restricted view bypasses authoring.
        Mapping.Modify(FilterField <> 'Value');
        Commit();
        Mapping.Get(Mapping.ID);
    end;

    local procedure Z5StoredRule(var Mapping: Record "Copy Table Mapping ori")
    var
        Rule: Record "Copy Field Rule ori";
    begin
        MsgSetup(Mapping, 2);
        Rule.Get(Mapping.ID, 2);
        Rule.Delete(true);
        Rule.Init();
        Rule."Mapping ID" := Mapping.ID;
        Rule."Destination Field ID" := 2;
        Rule."Source Field ID" := 6;
        Rule.Transform := Rule.Transform::Constant;
        Rule."Argument 1" := 'X';
        Rule.Insert(false);
        Commit();
        Mapping.Get(Mapping.ID);
    end;

    local procedure MediaMapping(var Mapping: Record "Copy Table Mapping ori")
    var
        Rule: Record "Copy Field Rule ori";
    begin
        MsgSetup(Mapping, 1);
        Rule.Init();
        Rule."Mapping ID" := Mapping.ID;
        Rule."Source Field ID" := 6;
        Rule."Destination Field ID" := 13;
        Rule.Transform := Rule.Transform::Copy;
        Rule.Insert(true);
        Commit();
        Mapping.Get(Mapping.ID);
    end;

    /// <summary>Dispatches with the Value field read-restricted by Foundation (policy case 3).</summary>
    local procedure Z4Dispatch(MessageType: Enum "Message Type ori"; Body: JsonObject) Response: JsonObject
    var
        Bound: Codeunit "Data Copy Tests ori";
    begin
        Bound.NativeSetPolicyCase(3);
        BindSubscription(Bound);
        Response := MsgDispatch(MessageType, Body);
        UnbindSubscription(Bound);
    end;

    local procedure Z4AssertPolicy(Response: JsonObject)
    var
        Text: Text;
    begin
        Text := MsgJsonText(Response);
        Assert.IsFalse(Text.Contains('"status":"Success"'), 'Refused: ' + Text);
        Assert.IsTrue(Text.Contains('Policy'), 'Policy code: ' + Text);
        Assert.IsFalse(Text.Contains('VersionChanged') or Text.Contains('ClassificationFailed') or Text.Contains('expectedCount'), 'Only the policy refusal: ' + Text);
        Assert.IsFalse(Text.Contains('ZX-LEAK'), 'No marker in a refusal');
    end;

    local procedure RestrictedRows(): Integer
    begin
        exit(2);
    end;

    local procedure BindRestrictedTarget(var Bound: Codeunit "Data Copy Tests ori"; var Mapping: Record "Copy Table Mapping ori"; Rows: Integer)
    var
        TempArgument: Record "Message Argument ori" temporary;
    begin
        NativeSetup(Mapping, Rows);
        Mapping."Match Strategy" := Mapping."Match Strategy"::PrimaryKey;
        Mapping.Modify(true);
        Commit();
        Bound.NativeSetTargetReadRestricted(true);
        BindSubscription(Bound);
        Assert.IsTrue(
            TempArgument.IsTableReadRestrictedForDataRecords(Database::"Copy Marker Target ori"),
            'Precondition: target read-restricted');
        Assert.IsFalse(
            TempArgument.IsTableWriteRestrictedForDataRecords(Database::"Copy Marker Target ori", false),
            'Precondition: target write-open');
    end;

    local procedure UnbindRestrictedTarget(var Bound: Codeunit "Data Copy Tests ori")
    begin
        UnbindSubscription(Bound);
        Bound.NativeSetTargetReadRestricted(false);
    end;

    local procedure ChangeRestrictedSourceAmounts()
    var
        Source: Record "Copy Marker Source ori";
    begin
        Source.FindSet();
        repeat
            Source.Amount := Source.Amount + 10;
            Source.Modify();
        until Source.Next() = 0;
    end;

    local procedure ExecuteWithoutTargetRead(var CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori")
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
    begin
        // PrimaryKey, read-restriction flag off. The permission set can read the source and write the target, not read it.
        NativeSetup(Mapping, 1);
        Mapping."Match Strategy" := Mapping."Match Strategy"::PrimaryKey;
        Mapping.Modify(true);
        Commit();
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetExactPermissionSet('BIFROST Full ori');
        LowerPermissions.AddPermissionSet('BIFROST API ori');
        LowerPermissions.AddPermissionSet('BIFROST Orchestr ori');
        LowerPermissions.AddPermissionSet('BIFROST CopyExec ori');
        LowerPermissions.AddPermissionSet('Copy Marker Read ori');
        LowerPermissions.AddPermissionSet('Copy Marker Wr ori');
        Assert.IsFalse(Target.ReadPermission(), 'No target read permission');
        Commit();
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        LowerPermissions.StopLoggingNAVPermissions();
        LowerPermissions.SetOutsideO365Scope();
        CopyRun.Get(CopyRun.ID);
    end;
    /// <summary>#355 AC2: all target rows and completion are written together across batch boundaries.</summary>
    [Test]
    procedure AC355_AC2_AtomicHappyPath()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Target: Record "Copy Marker Target ori";
        Checkpoint: Record Origo.Bifrost.Orchestrator."Copy Key Map ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
    begin
        // Assumption: the fixture's synthetic source/target are open tables on our own tenant.
        NativeSetup(Mapping, 1000);
        Mapping.Atomic := true;
        Mapping."Batch Size" := 300;
        Mapping.Modify(true);
        Commit();
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Completed atomically');
        Assert.IsTrue(CopyRun.Atomic, 'Run snapshots atomicity');
        Assert.AreEqual(1000, Target.Count(), 'All rows persisted');
        Assert.AreEqual(1000, CopyRun.Inserted, 'All inserts reported');
        Assert.AreEqual(4, CopyRun.Batches, 'Four batches share one transaction');
        Assert.IsFalse(Checkpoint.Get(Mapping.ID, EmptyId), 'Atomic run has no checkpoint');
        NativeCleanup();
    end;

    /// <summary>#355 AC3: a write-only trigger error on row 800 rolls back earlier batches.</summary>
    [Test]
    procedure AC355_AC3_TriggerRollback()
    begin
        AtomicFailure355(false);
    end;

    /// <summary>#355 AC3: validation is deferred to the write pass and rolls back all rows.</summary>
    [Test]
    procedure AC355_AC3_ValidateRollback()
    begin
        AtomicFailure355(true);
    end;

    local procedure AtomicFailure355(Validation: Boolean)
    var
        Mapping: Record "Copy Table Mapping ori";
        Source: Record "Copy Marker Source ori";
        Target: Record "Copy Marker Target ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Issue: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
    begin
        NativeSetup(Mapping, 1000);
        Mapping.Atomic := true;
        Mapping."Batch Size" := 300;
        Mapping.Modify(true);
        Source.SetCurrentKey(SystemId);
        Source.FindSet();
        Assert.AreEqual(799, Source.Next(799), 'Fixture contains the row-800 write failure');
        if Validation then
            Source.Value := 'ZX-LEAK-VALIDATE-800'
        else
            Source.Value := 'ZX-LEAK-TRIGGER-800';
        Source.Modify();
        Commit();
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Assert.AreEqual(CopyRun.Status::Failed, CopyRun.Status, 'Write failed');
        Assert.IsTrue(Target.IsEmpty(), 'All prior batches rolled back');
        Assert.AreEqual(0, CopyRun.Inserted + CopyRun.Modified, 'No durable writes');
        Issue.SetRange("Run ID", CopyRun.ID);
        Assert.AreEqual(1, Issue.Count(), 'One aggregate write issue');
        Issue.FindFirst();
        Assert.AreEqual(1, Issue."Count", 'One failed row observed in write pass');
        NativeAssertSafe(CopyRun.ID);
        asserterror Engine.Execute(Mapping.ID, CopyRun.ID, false, CopyRun);
        Assert.ExpectedError('ORI-COPY-Blocked');
        NativeCleanup();
    end;

    /// <summary>#355 AC1: trial aggregates conversion errors over the full source and writes nothing.</summary>
    [Test]
    procedure AC355_AC1_FullTrialAggregates()
    var
        Mapping: Record "Copy Table Mapping ori";
        Rule: Record "Copy Field Rule ori";
        Target: Record "Copy Marker Target ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Issue: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
        TransformCode: Code[20];
    begin
        NativeSetup(Mapping, 1000);
        Mapping.Atomic := true;
        Mapping.Modify(true);
        TransformCode := CreateSwapRule();
        Rule.Get(Mapping.ID, 3);
        Rule."Source Field ID" := 2;
        Rule.Transform := Rule.Transform::BCRule;
        Rule."BC Transformation Rule" := TransformCode;
        Rule.Modify(true);
        Commit();
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Assert.AreEqual(CopyRun.Status::Failed, CopyRun.Status, 'Trial failed');
        Assert.IsTrue(Target.IsEmpty(), 'No writes after failed trial');
        Assert.AreEqual(1000, CopyRun.Failed, 'Every source row evaluated');
        Issue.SetRange("Run ID", CopyRun.ID);
        Issue.FindFirst();
        Assert.AreEqual(Issue.Code::Conversion, Issue.Code, 'Coded conversion issue');
        Assert.AreEqual(1000, Issue."Count", 'Aggregate includes every row');
        NativeAssertSafe(CopyRun.ID);
        NativeCleanup();
        DeleteRule(TransformCode);
        Commit();
    end;

    /// <summary>#355 AC6: the filtered threshold is inclusive and checked before any write.</summary>
    [Test]
    procedure AC355_AC6_ExactBoundAndOver()
    var
        Mapping: Record "Copy Table Mapping ori";
        Setup: Record "Scheduler Setup ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Target: Record "Copy Marker Target ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
        PreviousLimit: Integer;
    begin
        NativeSetup(Mapping, 3);
        Mapping.Atomic := true;
        Mapping.Modify(true);
        Setup.Get();
        PreviousLimit := Setup."Atomic Max Rows";
        Setup."Atomic Max Rows" := 2;
        Setup.Modify();
        Commit();
        asserterror Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Assert.ExpectedError('ORI-COPY-AtomicLimit');
        Assert.IsTrue(Target.IsEmpty(), 'Above bound writes nothing');
        Setup."Atomic Max Rows" := 3;
        Setup.Modify();
        Commit();
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Assert.AreEqual(3, Target.Count(), 'Exactly bound is accepted');
        Setup."Atomic Max Rows" := PreviousLimit;
        Setup.Modify();
        NativeCleanup();
    end;

    /// <summary>#355 AC7: new records default true and request overrides never change the stored mapping.</summary>
    [Test]
    procedure AC355_AC7_RequestOverrides()
    var
        Mapping: Record "Copy Table Mapping ori";
        NewMapping: Record "Copy Table Mapping ori";
        NewSetup: Record "Scheduler Setup ori";
        Request: JsonObject;
        Response: JsonObject;
        Token: JsonToken;
    begin
        NewSetup.Init();
        Assert.AreEqual(100000, NewSetup."Atomic Max Rows", 'Default is the largest qualifying measured size');
        NewMapping.Init();
        Assert.IsTrue(NewMapping.Atomic, 'New mapping defaults true');
        MsgSetup(Mapping, 2);
        Request := MsgConfirm(Mapping, 2);
        Request.Add('atomic', true);
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Request);
        MsgAssertSuccess(Response);
        Response.Get('atomic', Token);
        Assert.IsTrue(Token.AsValue().AsBoolean(), 'Explicit true overrides legacy mapping');
        Mapping.Get(Mapping.ID);
        Assert.IsFalse(Mapping.Atomic, 'Override is not stored');
        Request := MsgConfirm(Mapping, 2);
        Request.Add('atomic', true);
        Request.Add('onError', 'SkipRow');
        MsgAssertRefused(MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Request), 'InvalidParameter');
        MsgCleanup();
    end;

    /// <summary>#355 edge: an empty atomic mapping completes successfully without a checkpoint.</summary>
    [Test]
    procedure AC355_AC2_EmptySource()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
    begin
        NativeSetup(Mapping, 0);
        Mapping.Atomic := true;
        Mapping.Modify(true);
        Commit();
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Empty atomic run completes');
        Assert.AreEqual(0, CopyRun.Inserted, 'No inserted rows');
        NativeCleanup();
    end;

    /// <summary>#355 AC8: three actual Enqueue runs with 10000 rows and twenty fields.</summary>
    procedure AC355_Measure10000()
    begin
        MeasureAtomic355(10000, false);
    end;

    /// <summary>#355 AC8: three actual Enqueue runs with 50000 rows and twenty fields.</summary>
    procedure AC355_Measure50000()
    begin
        MeasureAtomic355(50000, false);
    end;

    /// <summary>#355 AC8: three actual Enqueue runs with 100000 rows and twenty fields.</summary>
    procedure AC355_Measure100000()
    begin
        MeasureAtomic355(100000, false);
    end;

    /// <summary>#355 AC8: the real Customer table receives fifty thousand synthetic rows through Enqueue.</summary>
    procedure AC355_MeasureCustomer50000()
    begin
        MeasureAtomic355(50000, true);
    end;

    local procedure MeasureAtomic355(Size: Integer; RealCustomer: Boolean)
    var
        Source: Record "Atomic Measure Source ori";
        Target: Record "Atomic Measure Target ori";
        Customer: Record Customer;
        Mapping: Record "Copy Table Mapping ori";
        Entry: Record "Job Queue Entry";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Setup: Record "Scheduler Setup ori";
        Engine: Codeunit "Internal Copy Table ori";
        JobId: Guid;
        TargetId: Integer;
        Index: Integer;
        RunIndex: Integer;
        RunCount: Integer;
        PreviousLimit: Integer;
        Completed: Boolean;
        WaitStarted: DateTime;
    begin
        // Assumption: this benchmark runs with test isolation Disabled on worker-7's own tenant.
        Source.DeleteAll();
        Target.DeleteAll();
        TargetId := Database::"Atomic Measure Target ori";
        if RealCustomer then
            TargetId := Database::Customer;
        for Index := 1 to Size do begin
            Source.Init();
            Source."No." := 'X355W7' + Format(Index, 6, '<Integer,6><Filler Character,0>');
            Source.Name := 'Synthetic atomic sizing';
            Source."Search Name" := 'SYNTHETIC';
            Source."Name 2" := 'Fixture';
            Source.Address := 'Test address';
            Source."Address 2" := 'Test address 2';
            Source.City := 'Test city';
            Source.Contact := 'Synthetic contact';
            Source."Statistics Group" := 1;
            Source."Budgeted Amount" := 10;
            Source."Credit Limit (LCY)" := 100;
            Source.Insert();
        end;
        CreateMapping(Mapping, Database::"Atomic Measure Source ori", TargetId, 0, true);
        Mapping.Code := 'X355W7-' + Format(Size, 0, 9);
        if RealCustomer then
            Mapping.Code := 'X355W7-CUSTOMER';
        if MeasureRunNumber > 0 then
            Mapping.Code += '-' + Format(MeasureRunNumber, 0, 9);
        Mapping.Atomic := true;
        Mapping."Batch Size" := 5000;
        Mapping."Validate Fields" := false;
        Mapping."Run Insert Trigger" := false;
        Mapping."Run Modify Trigger" := false;
        Mapping.Modify(true);
        Setup.Get();
        PreviousLimit := Setup."Atomic Max Rows";
        Setup."Atomic Max Rows" := Size;
        Setup.Modify();
        Commit();
        RunCount := 3;
        if MeasureRunNumber > 0 then
            RunCount := 1;
        for RunIndex := 1 to RunCount do begin
            Target.DeleteAll();
            if RealCustomer then begin
                Customer.SetFilter("No.", 'X355W7*');
                Customer.DeleteAll(false);
            end;
            Commit();
            JobId := Engine.EnqueueConfirmed(Mapping.ID, Mapping.Version);
            Commit();
            WaitStarted := CurrentDateTime();
            Completed := false;
            repeat
                Sleep(1000);
                CopyRun.Reset();
                CopyRun.SetRange("Mapping ID", Mapping.ID);
                CopyRun.SetRange(Status, CopyRun.Status::Completed);
                Completed := CopyRun.Count() >= RunIndex;
                if not Completed then begin
                    CopyRun.SetRange(Status, CopyRun.Status::Failed);
                    Assert.IsTrue(CopyRun.IsEmpty(), 'Benchmark must not fail');
                end;
            until Completed or (CurrentDateTime() - WaitStarted > 900000);
            Assert.IsTrue(Completed, 'Enqueue benchmark timed out');
            if RealCustomer then
                Assert.AreEqual(Size, Customer.Count(), 'All synthetic Customer rows persisted')
            else
                Assert.AreEqual(Size, Target.Count(), 'All benchmark rows persisted');
            if Entry.Get(JobId) then begin
                Entry.SetStatus(Entry.Status::"On Hold");
                Entry.Delete(true);
                Commit();
            end;
        end;
        Setup.Get();
        Setup."Atomic Max Rows" := PreviousLimit;
        Setup.Modify();
        Commit();
        // Keep this mapping and aggregate history temporarily for CopyRun.Get evidence; cleanup is explicit below.
    end;

    /// <summary>#355 evidence cleanup removes only this worker's synthetic benchmark records and mappings.</summary>
    [Test]
    procedure AC355_MeasureCleanup()
    var
        Source: Record "Atomic Measure Source ori";
        Target: Record "Atomic Measure Target ori";
        Customer: Record Customer;
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Issue: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori";
        KeyMap: Record Origo.Bifrost.Orchestrator."Copy Key Map ori";
        DataExch: Record "Data Exch.";
        DataExchField: Record "Data Exch. Field";
        Definition: Record "Data Exch. Def";
        LineDef: Record "Data Exch. Line Def";
        ColumnDef: Record "Data Exch. Column Def";
    begin
        // Stop tracked background work before taking update locks on its mapping.
        Mapping.SetRange("Data Exch. Def Code", 'T355W7');
        if Mapping.FindSet() then
            repeat
                StopMeasureRuns355(Mapping);
            until Mapping.Next() = 0;
        Mapping.Reset();
        Mapping.SetRange("Source Table ID", Database::"Atomic Measure Source ori");
        if Mapping.FindSet(true) then
            repeat
                StopMeasureRuns355(Mapping);
                CopyRun.SetRange("Mapping ID", Mapping.ID);
                if CopyRun.FindSet() then
                    repeat
                        Issue.SetRange("Run ID", CopyRun.ID);
                        Issue.DeleteAll();
                    until CopyRun.Next() = 0;
                CopyRun.DeleteAll();
                KeyMap.SetRange("Mapping ID", Mapping.ID);
                KeyMap.DeleteAll();
                DeleteMeasureJobs355(Mapping);
                Mapping.Delete(true);
            until Mapping.Next() = 0;
        Mapping.Reset();
        Mapping.SetRange("Data Exch. Def Code", 'T355W7');
        if Mapping.FindSet(true) then
            repeat
                StopMeasureRuns355(Mapping);
                CopyRun.SetRange("Mapping ID", Mapping.ID);
                if CopyRun.FindSet() then
                    repeat
                        Issue.SetRange("Run ID", CopyRun.ID);
                        Issue.DeleteAll();
                    until CopyRun.Next() = 0;
                CopyRun.DeleteAll();
                KeyMap.SetRange("Mapping ID", Mapping.ID);
                KeyMap.DeleteAll();
                DeleteMeasureJobs355(Mapping);
                Mapping.Delete(true);
            until Mapping.Next() = 0;
        DataExch.SetRange("Data Exch. Def Code", 'T355W7');
        if DataExch.FindSet() then
            repeat
                DataExchField.SetRange("Data Exch. No.", DataExch."Entry No.");
                DataExchField.DeleteAll();
            until DataExch.Next() = 0;
        DataExch.DeleteAll(true);
        ColumnDef.SetRange("Data Exch. Def Code", 'T355W7');
        ColumnDef.DeleteAll();
        LineDef.SetRange("Data Exch. Def Code", 'T355W7');
        LineDef.DeleteAll();
        Definition.SetRange(Code, 'T355W7');
        Definition.DeleteAll();
        Source.DeleteAll();
        Target.DeleteAll();
        Customer.SetFilter("No.", 'X355W7*');
        Customer.DeleteAll(false);
        Commit();
    end;

    /// <summary>#355 AC4: stop an actual Enqueue session during the target trigger; all writes roll back.</summary>
    [Test]
    procedure AC355_AC4_KillSession()
    var
        Mapping: Record "Copy Table Mapping ori";
        Source: Record "Copy Marker Source ori";
        Target: Record "Copy Marker Target ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        OriginalRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Entry: Record "Job Queue Entry";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
        JobId: Guid;
        RunSession: Integer;
        Started: DateTime;
    begin
        // Assumption: isolation Disabled permits the owned background session and its cancellation.
        NativeSetup(Mapping, 1000);
        Mapping.Atomic := true;
        Mapping."Batch Size" := 300;
        Mapping.Modify(true);
        Source.SetCurrentKey(SystemId);
        Source.FindSet();
        Assert.AreEqual(799, Source.Next(799), 'Fixture contains the row-800 write failure');
        Source.Value := 'ZX-KILL355';
        Source.Modify();
        Commit();
        JobId := Engine.EnqueueConfirmed(Mapping.ID, Mapping.Version);
        Commit();
        CopyRun.SetRange("Mapping ID", Mapping.ID);
        Started := CurrentDateTime();
        repeat
            Sleep(1000);
        until CopyRun.FindFirst() or (CurrentDateTime() - Started > 60000);
        Assert.IsTrue(CopyRun.FindFirst(), 'Queued run started');
        Assert.AreEqual(CopyRun.Status::Running, CopyRun.Status, 'Copy session is running');
        RunSession := CopyRun."Session ID";
        Assert.AreNotEqual(SessionId(), RunSession, 'Cancel only the owned background session');
        OriginalRun := CopyRun;
        // Trial and the first 799 writes take under five seconds in the measured fixture;
        // the row-800 OnInsert then sleeps for sixty seconds without committing.
        Sleep(10000);
        Assert.IsTrue(Session.StopSession(RunSession), 'Owned copy session stopped');
        Sleep(1000);
        Assert.IsTrue(Target.IsEmpty(), 'A killed write transaction leaves zero target rows');
        OriginalRun.Get(OriginalRun.ID);
        Assert.AreEqual(0, OriginalRun.Inserted + OriginalRun.Modified, 'No committed progress');
        Source.Value := 'Fixed';
        Source.Modify();
        if Entry.Get(JobId) then begin
            Entry.SetStatus(Entry.Status::"On Hold");
            Entry.Delete(true);
        end;
        Commit();
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        OriginalRun.Get(OriginalRun.ID);
        Assert.AreEqual(OriginalRun.Status::Stopped, OriginalRun.Status, 'Existing recovery closes the killed run');
        NativeCleanup();
    end;

    /// <summary>#355 Data Exchange addition: a stored false and an explicit false cannot permit partial writes.</summary>
    [Test]
    procedure AC355_DataExchangeAlwaysAtomic()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Target: Record "Copy Exch Target ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
        EntryNo: Integer;
    begin
        ExchCleanup();
        ExchCreateDef('T353A', false, 'LINE', 2);
        EntryNo := ExchNewEntry('T353A', false);
        ExchField(EntryNo, 'LINE', 1, 1, '', '', 'X355-GOOD');
        ExchField(EntryNo, 'LINE', 1, 2, '', '', 'good');
        ExchField(EntryNo, 'LINE', 2, 1, '', '', 'X355-BAD');
        ExchField(EntryNo, 'LINE', 2, 2, '', '', PadStr('bad', 101, 'X'));
        ExchMapping(Mapping, 'T353A', 'T353A', 'LINE');
        ExchRule(Mapping, 1, 1, 0, '', '');
        ExchRule(Mapping, 2, 3, 0, '', '');
        Mapping.Atomic := false;
        Mapping."Batch Size" := 1;
        Mapping.Modify(true);
        Engine.SetDataExchEntry(EntryNo);
        Engine.SetAtomicOverride(true, false);
        Commit();
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Engine.SetAtomicOverride(false, false);
        Engine.SetDataExchEntry(0);
        Assert.IsTrue(CopyRun.Atomic, 'Data Exchange ignores both false settings');
        Assert.AreEqual(CopyRun.Status::Failed, CopyRun.Status, 'Bad column fails trial');
        Assert.IsTrue(Target.IsEmpty(), 'Valid earlier line is not written');
        ExchCleanup();
    end;

    /// <summary>#355 AC7: install and company initialization prevent future upgrades from changing new atomic mappings.</summary>
    [Test]
    procedure AC355_AC7_InstallAndNewCompany()
    var
        Mapping: Record "Copy Table Mapping ori";
        Upgrade: Codeunit "App Upgrade ori";
        UpgradeTag: Codeunit "Upgrade Tag";
        PerCompanyUpgradeTags: List of [Code[250]];
    begin
        // The app install trigger must stamp the tag before the first mapping is created.
        Assert.IsTrue(UpgradeTag.HasUpgradeTag(Upgrade.GetCopyAtomicUpgradeTag()), 'Install records the migration tag');
        UpgradeTag.GetPerCompanyUpgradeTags(PerCompanyUpgradeTags);
        Assert.IsTrue(PerCompanyUpgradeTags.Contains(Upgrade.GetCopyAtomicUpgradeTag()), 'New companies register the migration tag');
        NativeSetup(Mapping, 0);
        Mapping.Atomic := true;
        Mapping.Modify(true);

        Upgrade.PreserveExistingCopyAtomicity();

        Mapping.Get(Mapping.ID);
        Assert.IsTrue(Mapping.Atomic, 'First later upgrade preserves a new atomic mapping');
        Upgrade.PreserveExistingCopyAtomicity();
        Mapping.Get(Mapping.ID);
        Assert.IsTrue(Mapping.Atomic, 'Repeated upgrades preserve the atomic choice');
        NativeCleanup();
    end;

    /// <summary>#355 AC7: migration runs once, preserves Data Exchange and keeps later choices.</summary>
    [Test]
    procedure AC355_AC7_UpgradeOnce()
    var
        Mapping: Record "Copy Table Mapping ori";
        Exchange: Record "Copy Table Mapping ori";
        NewMapping: Record "Copy Table Mapping ori";
        TempSavedMappings: Record "Copy Table Mapping ori" temporary;
        Metadata: Record AllObjWithCaption;
        Upgrade: Codeunit "App Upgrade ori";
        Tag: RecordRef;
        SavedTag: RecordRef;
        FieldIndex: Integer;
    begin
        NativeSetup(Mapping, 0);
        Mapping.Atomic := true;
        Mapping.Modify(true);
        ExchCleanup();
        ExchCreateDef('T353A', false, 'LINE', 1);
        ExchMapping(Exchange, 'T353A', 'T353A', 'LINE');
        Mapping.Reset();
        if Mapping.FindSet() then
            repeat
                TempSavedMappings := Mapping;
                TempSavedMappings.Insert();
            until Mapping.Next() = 0;
        Metadata.SetRange("Object Type", Metadata."Object Type"::Table);
        Metadata.SetRange("Object Name", 'Upgrade Tags');
        Metadata.FindFirst();
        Tag.Open(Metadata."Object ID");
        Tag.Field(1).SetRange('ORI-Orchestrator-CopyAtomic-355-20261217');
        Tag.Field(3).SetRange(CompanyName());
        SavedTag.Open(Tag.Number, true);
        if Tag.FindFirst() then begin
            for FieldIndex := 1 to Tag.FieldCount() do
                if (Tag.FieldIndex(FieldIndex).Class = FieldClass::Normal) and (Tag.FieldIndex(FieldIndex).Number < 2000000000) then
                    SavedTag.FieldIndex(FieldIndex).Value := Tag.FieldIndex(FieldIndex).Value;
            SavedTag.Insert(false);
            Tag.Delete(false);
        end;
        Upgrade.PreserveExistingCopyAtomicity();
        Mapping.Reset();
        Mapping.SetRange("Source Table ID", Database::"Copy Marker Source ori");
        Mapping.FindFirst();
        Assert.IsFalse(Mapping.Atomic, 'Existing table mapping migrated to legacy semantics');
        Exchange.Get(Exchange.ID);
        Assert.IsTrue(Exchange.Atomic, 'Data Exchange is untouched by migration');
        Mapping.Atomic := true;
        Mapping.Modify(true);
        Upgrade.PreserveExistingCopyAtomicity();
        Mapping.Get(Mapping.ID);
        Assert.IsTrue(Mapping.Atomic, 'Later choice survives repeated upgrades');
        NewMapping.Init();
        Assert.IsTrue(NewMapping.Atomic, 'Post-upgrade mapping defaults true');
        if TempSavedMappings.FindSet() then
            repeat
                Mapping.Get(TempSavedMappings.ID);
                Mapping.Atomic := TempSavedMappings.Atomic;
                Mapping.Modify(false);
            until TempSavedMappings.Next() = 0;
        if Tag.FindFirst() then
            Tag.Delete(false);
        if SavedTag.FindFirst() then begin
            Tag.Init();
            for FieldIndex := 1 to SavedTag.FieldCount() do
                if (SavedTag.FieldIndex(FieldIndex).Class = FieldClass::Normal) and (SavedTag.FieldIndex(FieldIndex).Number < 2000000000) then
                    Tag.FieldIndex(FieldIndex).Value := SavedTag.FieldIndex(FieldIndex).Value;
            Tag.Insert(false);
        end;
        Tag.Close();
        SavedTag.Close();
        ExchCleanup();
        NativeCleanup();
    end;

    /// <summary>#355 AC7: omitted/false requests and Preview consistently use the effective value.</summary>
    [Test]
    procedure AC355_AC7_FalseAndOmitted()
    var
        Mapping: Record "Copy Table Mapping ori";
        Request: JsonObject;
        Response: JsonObject;
        Token: JsonToken;
    begin
        MsgSetup(Mapping, 2);
        Mapping.Atomic := true;
        Mapping."On Error" := Mapping."On Error"::SkipRow;
        Mapping.Modify(true);
        Commit();
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", MsgRequest(Mapping.Code, 'simulate'));
        MsgAssertSuccess(Response);
        Response.Get('onErrorIgnored', Token);
        Assert.IsTrue(Token.AsValue().AsBoolean(), 'Preview explains ignored stored SkipRow');
        Request := MsgConfirm(Mapping, 2);
        Request.Add('atomic', false);
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Request);
        MsgAssertSuccess(Response);
        Response.Get('atomic', Token);
        Assert.IsFalse(Token.AsValue().AsBoolean(), 'Explicit false overrides true mapping');
        Mapping.Get(Mapping.ID);
        Assert.IsTrue(Mapping.Atomic, 'False override stays local to run');
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", MsgConfirm(Mapping, 2));
        MsgAssertSuccess(Response);
        Response.Get('atomic', Token);
        Assert.IsTrue(Token.AsValue().AsBoolean(), 'Omitted uses the true mapping');
        Request := MsgConfirm(Mapping, 2);
        Request.Add('atomic', 'true');
        MsgAssertRefused(MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Request), 'InvalidParameter');
        MsgCleanup();
    end;

    /// <summary>#355 AC7: Enqueue persists its override with the job; the worker does not edit the mapping.</summary>
    [Test]
    procedure AC355_AC7_EnqueueOverride()
    var
        Mapping: Record "Copy Table Mapping ori";
        Entry: Record "Job Queue Entry";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Request: JsonObject;
        Response: JsonObject;
        JobId: Guid;
        JobText: Text;
    begin
        MsgSetup(Mapping, 2);
        Mapping.Atomic := true;
        Mapping.Modify(true);
        Commit();
        Request := MsgConfirm(Mapping, 2);
        Request.Add('atomic', false);
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", Request);
        MsgAssertSuccess(Response);
        JobText := MsgGetText(Response, 'jobQueueEntryId');
        Evaluate(JobId, JobText);
        Entry.Get(JobId);
        Entry.SetStatus(Entry.Status::"On Hold");
        Commit();
        Codeunit.Run(Codeunit::"Copy Table Job Queue ori", Entry);
        CopyRun.SetRange("Mapping ID", Mapping.ID);
        CopyRun.FindFirst();
        Assert.IsFalse(CopyRun.Atomic, 'Worker used queued false override');
        Mapping.Get(Mapping.ID);
        Assert.IsTrue(Mapping.Atomic, 'Worker did not save the override');
        Entry.Get(JobId);
        Entry.Delete(true);
        Commit();
        MsgCleanup();
    end;

    /// <summary>#355 AC8: one bounded background measurement, run 1 of three.</summary>
    procedure AC355_Measure100000Run1()
    begin
        MeasureRunNumber := 1;
        MeasureAtomic355(100000, false);
    end;

    /// <summary>#355 AC8: one bounded background measurement, run 2 of three.</summary>
    procedure AC355_Measure100000Run2()
    begin
        MeasureRunNumber := 2;
        MeasureAtomic355(100000, false);
    end;

    /// <summary>#355 AC8: one bounded background measurement, run 3 of three.</summary>
    procedure AC355_Measure100000Run3()
    begin
        MeasureRunNumber := 3;
        MeasureAtomic355(100000, false);
    end;

    /// <summary>#355 AC8: one bounded background measurement, run 1 of three.</summary>
    procedure AC355_MeasureCustomer50000Run1()
    begin
        MeasureRunNumber := 1;
        MeasureAtomic355(50000, true);
    end;

    /// <summary>#355 AC8: one bounded background measurement, run 2 of three.</summary>
    procedure AC355_MeasureCustomer50000Run2()
    begin
        MeasureRunNumber := 2;
        MeasureAtomic355(50000, true);
    end;

    /// <summary>#355 AC8: one bounded background measurement, run 3 of three.</summary>
    procedure AC355_MeasureCustomer50000Run3()
    begin
        MeasureRunNumber := 3;
        MeasureAtomic355(50000, true);
    end;

    /// <summary>#355: a queued Data Exchange copy carries its private entry context and stays atomic.</summary>
    [Test]
    procedure AC355_AC7_DataExchangeEnqueue()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Entry: Record "Job Queue Entry";
        Target: Record "Copy Exch Target ori";
        Engine: Codeunit "Internal Copy Table ori";
        EntryNo: Integer;
        JobId: Guid;
    begin
        ExchCleanup();
        ExchCreateDef('T353Q', false, 'LINE', 1);
        EntryNo := ExchNewEntry('T353Q', false);
        ExchField(EntryNo, 'LINE', 1, 1, '', '', 'X355-QUEUE');
        ExchMapping(Mapping, 'T353Q', 'T353Q', 'LINE');
        ExchRule(Mapping, 1, 1, 0, '', '');
        Mapping.Atomic := false;
        Mapping.Modify(true);
        Engine.SetDataExchEntry(EntryNo);
        Engine.SetAtomicOverride(true, false);
        Commit();
        JobId := Engine.EnqueueConfirmed(Mapping.ID, Mapping.Version);
        Engine.SetDataExchEntry(0);
        Engine.SetAtomicOverride(false, false);
        Entry.Get(JobId);
        Entry.SetStatus(Entry.Status::"On Hold");
        Commit();
        Codeunit.Run(Codeunit::"Copy Table Job Queue ori", Entry);
        CopyRun.SetRange("Mapping ID", Mapping.ID);
        CopyRun.FindFirst();
        Assert.IsTrue(CopyRun.Atomic, 'Data Exchange worker remains atomic');
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Private entry was restored in worker');
        Assert.AreEqual(1, Target.Count(), 'Queued Data Exchange line written');
        Entry.Get(JobId);
        Entry.Delete(true);
        Commit();
        ExchCleanup();
    end;

    local procedure MeasureExchangeCustomer355(RunNumber: Integer)
    var
        Mapping: Record "Copy Table Mapping ori";
        Rule: Record "Copy Field Rule ori";
        DataExch: Record "Data Exch.";
        Customer: Record Customer;
        Setup: Record "Scheduler Setup ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Entry: Record "Job Queue Entry";
        Engine: Codeunit "Internal Copy Table ori";
        EntryNo: Integer;
        RowNo: Integer;
        ColumnNo: Integer;
        TargetNo: Integer;
        PreviousLimit: Integer;
        TargetFields: List of [Integer];
        JobId: Guid;
        Started: DateTime;
        Finished: Boolean;
        Value: Text;
    begin
        DataExch.SetRange("Data Exch. Def Code", 'T355W7');
        if DataExch.FindFirst() then
            EntryNo := DataExch."Entry No."
        else begin
            ExchCreateDef('T355W7', false, 'LINE', 20);
            EntryNo := ExchNewEntry('T355W7', false);
            for RowNo := 1 to 50000 do
                // Empty declared CSV columns are absent cells; the adapter supplies their empty values.
                for ColumnNo := 1 to 2 do begin
                    Value := '';
                    case ColumnNo of
                        1:
                            Value := 'X355W7' + Format(RowNo, 6, '<Integer,6><Filler Character,0>');
                        2:
                            Value := 'Synthetic atomic Customer';
                        3:
                            Value := 'SYNTHETIC';
                        4:
                            Value := 'Fixture';
                        5:
                            Value := 'Synthetic test address';
                        7:
                            Value := 'Test city';
                    end;
                    ExchField(EntryNo, 'LINE', RowNo, ColumnNo, '', '', Value);
                end;
            Commit();
        end;
        Mapping.SetRange(Code, 'X355W7-DE-CUST-' + Format(RunNumber, 0, 9));
        Mapping.SetRange("Data Exch. Def Code", 'T355W7');
        if Mapping.FindFirst() then begin
            CopyRun.SetRange("Mapping ID", Mapping.ID);
            Assert.IsTrue(CopyRun.IsEmpty(), 'Retry removes only an unstarted measurement mapping');
            Mapping.Delete(true);
        end;
        Mapping.Reset();
        Mapping.Init();
        Mapping.ID := CreateGuid();
        Mapping.Code := 'X355W7-DE-CUST-' + Format(RunNumber, 0, 9);
        Mapping.Validate("Source Kind", Mapping."Source Kind"::"Data Exchange Line");
        Mapping."Data Exch. Def Code" := 'T355W7';
        Mapping."Data Exch. Line Def Code" := 'LINE';
        Mapping.Validate("Destination Table ID", Database::Customer);
        Mapping."Conflict Mode" := Mapping."Conflict Mode"::InsertOnly;
        Mapping."Batch Size" := 5000;
        Mapping.Atomic := false;
        Mapping."Validate Fields" := false;
        Mapping."Run Insert Trigger" := false;
        Mapping."Run Modify Trigger" := false;
        Mapping.Insert(true);
        TargetFields.Add(1);
        TargetFields.Add(2);
        TargetFields.Add(3);
        TargetFields.Add(4);
        TargetFields.Add(5);
        TargetFields.Add(6);
        TargetFields.Add(7);
        TargetFields.Add(8);
        TargetFields.Add(9);
        TargetFields.Add(10);
        TargetFields.Add(16);
        TargetFields.Add(19);
        TargetFields.Add(20);
        TargetFields.Add(21);
        TargetFields.Add(22);
        TargetFields.Add(23);
        TargetFields.Add(24);
        TargetFields.Add(26);
        TargetFields.Add(27);
        TargetFields.Add(28);
        for ColumnNo := 1 to TargetFields.Count() do begin
            TargetNo := TargetFields.Get(ColumnNo);
            Rule.Init();
            Rule."Mapping ID" := Mapping.ID;
            Rule."Destination Field ID" := TargetNo;
            Rule."Sequence No." := 1;
            if TargetNo in [19, 20, 26] then begin
                // Numeric parsing belongs to #352. Source-free typed constants keep twenty mixed target fields here.
                Rule.Transform := Rule.Transform::Constant;
                Rule."Argument 1" := '0';
            end else begin
                Rule."Source Field ID" := ColumnNo;
                Rule.Transform := Rule.Transform::Copy;
            end;
            Rule.Insert(true);
        end;
        Customer.SetFilter("No.", 'X355W7*');
        Customer.DeleteAll(false);
        Setup.Get();
        PreviousLimit := Setup."Atomic Max Rows";
        Setup."Atomic Max Rows" := 50000;
        Setup.Modify();
        Commit();
        Mapping.Get(Mapping.ID);
        Engine.SetDataExchEntry(EntryNo);
        JobId := Engine.EnqueueConfirmed(Mapping.ID, Mapping.Version);
        Engine.SetDataExchEntry(0);
        Commit();
        Started := CurrentDateTime();
        repeat
            Sleep(1000);
            CopyRun.SetRange("Mapping ID", Mapping.ID);
            if CopyRun.FindFirst() then
                Finished := CopyRun.Status <> CopyRun.Status::Running;
        until Finished or (CurrentDateTime() - Started > 900000);
        Assert.IsTrue(Finished, 'Data Exchange Customer benchmark finished');
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Data Exchange Customer copy completed');
        Assert.IsTrue(CopyRun.Atomic, 'Data Exchange forces true despite stored false');
        Assert.AreEqual(50000, Customer.Count(), 'Real Customer holds all synthetic rows');
        if Entry.Get(JobId) then begin
            Entry.SetStatus(Entry.Status::"On Hold");
            Entry.Delete(true);
        end;
        Setup.Get();
        Setup."Atomic Max Rows" := PreviousLimit;
        Setup.Modify();
        Commit();
    end;

    /// <summary>#355 AC8: real Customer, fifty thousand Data Exchange lines, measurement 1.</summary>
    procedure AC355_MeasureDataExchangeCustomerRun1()
    begin
        MeasureExchangeCustomer355(1);
    end;

    /// <summary>#355 AC8: real Customer, fifty thousand Data Exchange lines, measurement 2.</summary>
    procedure AC355_MeasureDataExchangeCustomerRun2()
    begin
        MeasureExchangeCustomer355(2);
    end;

    /// <summary>#355 AC8: real Customer, fifty thousand Data Exchange lines, measurement 3.</summary>
    procedure AC355_MeasureDataExchangeCustomerRun3()
    begin
        MeasureExchangeCustomer355(3);
    end;

    /// <summary>#355 MCP evidence cleanup holds/deletes only our queued fixtures, then removes their rows.</summary>
    [Test]
    procedure AC355_AC9_McpCleanup()
    var
        Mapping: Record "Copy Table Mapping ori";
        Entry: Record "Job Queue Entry";
    begin
        Mapping.SetFilter(Code, 'X355W7-MCP*');
        Mapping.SetRange("Source Table ID", Database::"Copy Marker Source ori");
        if Mapping.FindSet() then
            repeat
                Entry.SetRange("Object ID to Run", Codeunit::"Copy Table Job Queue ori");
                Entry.SetRange("Record ID to Process", Mapping.RecordId());
                if Entry.FindSet(true) then
                    repeat
                        Entry.SetStatus(Entry.Status::"On Hold");
                        Entry.Delete(true);
                    until Entry.Next() = 0;
            until Mapping.Next() = 0;
        NativeCleanup();
    end;

    local procedure DeleteMeasureJobs355(Mapping: Record "Copy Table Mapping ori")
    var
        Entry: Record "Job Queue Entry";
    begin
        Entry.SetRange("Object ID to Run", Codeunit::"Copy Table Job Queue ori");
        Entry.SetRange("Record ID to Process", Mapping.RecordId());
        if Entry.FindSet(true) then
            repeat
                Entry.SetStatus(Entry.Status::"On Hold");
                Entry.Delete(true);
            until Entry.Next() = 0;
    end;

    local procedure StopMeasureRuns355(Mapping: Record "Copy Table Mapping ori")
    var
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Active: Record "Active Session";
        Customer: Record Customer;
    begin
        CopyRun.SetRange("Mapping ID", Mapping.ID);
        CopyRun.SetRange(Status, CopyRun.Status::Running);
        if CopyRun.FindSet() then
            repeat
                if Active.Get(CopyRun."Server Instance ID", CopyRun."Session ID") then
                    if Active."Session Unique ID" = CopyRun."Session Unique ID" then begin
                        Assert.AreNotEqual(SessionId(), CopyRun."Session ID", 'Never stop the cleanup session');
                        Assert.IsTrue(Session.StopSession(CopyRun."Session ID"), 'Stop only the tracked owned benchmark session');
                    end;
                if Mapping."Destination Table ID" = Database::Customer then begin
                    Customer.ReadIsolation := IsolationLevel::ReadCommitted;
                    Customer.SetFilter("No.", 'X355W7*');
                    Assert.IsTrue(Customer.IsEmpty(), 'Cancelled atomic Customer transaction leaves zero rows');
                end;
                CopyRun.Status := CopyRun.Status::Stopped;
                CopyRun."Finished At" := CurrentDateTime();
                CopyRun.Modify();
                Commit();
            until CopyRun.Next() = 0;
    end;

    /// <summary>#355 receipt: CopyRun.Get declares atomic and the phase times, and every copy options description names atomic.</summary>
    [Test]
    procedure AC355_CopyRunGetDeclaresAtomicTimings()
    var
        RunGet: Codeunit "Copy Run Get Msg ori";
        Preview: Codeunit "Copy Preview Msg ori";
        RunMsg: Codeunit "Copy Run Msg ori";
        Enqueue: Codeunit "Copy Enqueue Msg ori";
        Response: JsonObject;
        Written: Text;
        OptionsText: Text;
    begin
        OptionsText := 'Effective atomic, validation, insertTrigger and modifyTrigger switches.';
        RunGet.GetResponse(Response);
        Response.WriteTo(Written);
        Assert.IsTrue(Written.Contains('"name":"atomic"'), 'CopyRun.Get declares atomic');
        Assert.IsTrue(Written.Contains('"name":"trialMilliseconds"'), 'CopyRun.Get declares trialMilliseconds');
        Assert.IsTrue(Written.Contains('"name":"writeMilliseconds"'), 'CopyRun.Get declares writeMilliseconds');
        Assert.IsTrue(Written.Contains(OptionsText), 'CopyRun.Get options name atomic');
        Clear(Response);
        Preview.GetResponse(Response);
        Response.WriteTo(Written);
        Assert.IsTrue(Written.Contains(OptionsText), 'Preview options name atomic');
        Clear(Response);
        RunMsg.GetResponse(Response);
        Response.WriteTo(Written);
        Assert.IsTrue(Written.Contains(OptionsText), 'Run options name atomic');
        Clear(Response);
        Enqueue.GetResponse(Response);
        Response.WriteTo(Written);
        Assert.IsTrue(Written.Contains(OptionsText), 'Enqueue options name atomic');
    end;


    // ---- #356: open-table import as a background job, CopyRun.Get by jobQueueEntryId, and the playbook poll (ruling 7832189086). ----

    /// <summary>#356 AC1/AC4: a 12,000-row Data Exchange entry is queued with atomic:true, runs as the job without setup mode, ends Completed with Inserted = Preview sourceMatched, and never reads the second entry.</summary>
    [Test]
    procedure AC356_AC1_AC4_Job12000Completed()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Target: Record "Copy Exch Target ori";
        Job: Record "Job Queue Entry";
        Response: JsonObject;
        RunItem: JsonObject;
        JobId: Guid;
        EntryA: Integer;
        EntryB: Integer;
        LineNo: Integer;
        Matched: Integer;
    begin
        // [GIVEN] entry A with 12,000 lines and entry B with two lines of the same definition, an empty target
        Exch354Setup(Mapping, EntryA, EntryB, 'X356-B', 'X356-C');
        for LineNo := 3 to 12000 do
            ExchField(EntryA, 'LINE', LineNo, 1, '', '', 'X356-A' + Format(LineNo, 0, 9));
        Commit();
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", Exch354Request(Mapping, EntryA, -1, 0));
        Matched := SourceMatched356(Response);
        Assert.AreEqual(12000, Matched, 'Preview sourceMatched is the full entry');
        // [WHEN] Enqueue with atomic:true, then the job runs with its Job Queue Entry
        JobId := Enqueue356(Mapping, EntryA, Matched, MsgGetInt(Response, 'version'), true);
        Job.Get(JobId);
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyRun.Get", JobRequest356(JobId, -1));
        MsgAssertSuccess(Response);
        Assert.AreEqual('Queued', MsgGetText(Response, 'runStatus'), 'No run row yet: Queued');
        Assert.IsFalse(MsgGetBool(Response, 'stopPolling'), 'Queued does not stop polling');
        Assert.IsTrue(Codeunit.Run(Codeunit::"Copy Table Job Queue ori", Job), 'Job runs: ' + GetLastErrorText());
        // [THEN] CopyRun.Get by jobQueueEntryId answers Completed, terminal, with the run counts
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyRun.Get", JobRequest356(JobId, 2));
        MsgAssertSuccess(Response);
        Assert.AreEqual('Completed', MsgGetText(Response, 'runStatus'), 'Completed');
        Assert.IsTrue(MsgGetBool(Response, 'terminal'), 'terminal');
        Assert.IsFalse(MsgGetBool(Response, 'timedOut'), 'not timed out');
        Assert.IsTrue(MsgGetBool(Response, 'stopPolling'), 'stopPolling');
        RunItem := FirstRun356(Response);
        Assert.IsTrue(MsgGetBool(RunItem, 'atomic'), 'atomic');
        Assert.AreEqual(Matched, MsgGetInt(RunItem, 'inserted') + MsgGetInt(RunItem, 'modified') + MsgGetInt(RunItem, 'skipped'), 'Counts equal Preview sourceMatched');
        Assert.AreEqual(Format(JobId, 0, 4), MsgGetText(RunItem, 'jobQueueEntryId'), 'Run names its job');
        CopyRun.SetRange("Job Queue Entry ID", JobId);
        Assert.AreEqual(1, CopyRun.Count(), 'The job stamped one run row');
        // AC4: only entry A was read
        Assert.AreEqual(12000, Target.Count(), 'Exactly entry A was written');
        Target.SetFilter(Code, 'X356-C*');
        Assert.IsTrue(Target.IsEmpty(), 'Entry B never read');
        Cleanup356(JobId);
    end;

    /// <summary>#356 AC2: the same job with one bad row ends Failed with nothing written; CopyRun.Get by jobQueueEntryId shows Failed and the aggregate issue.</summary>
    [Test]
    procedure AC356_AC2_BadRowFailedNothingWritten()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Exch Target ori";
        Job: Record "Job Queue Entry";
        Response: JsonObject;
        RunItem: JsonObject;
        Issues: JsonToken;
        JobId: Guid;
        EntryA: Integer;
        EntryB: Integer;
        Matched: Integer;
    begin
        // [GIVEN] entry A whose third line does not fit the Code[20] key of the target
        Exch354Setup(Mapping, EntryA, EntryB, 'X356-D', 'X356-E');
        ExchField(EntryA, 'LINE', 3, 1, '', '', 'X356-BAD-' + PadStr('', 40, 'Z'));
        Commit();
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", Exch354Request(Mapping, EntryA, -1, 0));
        Matched := SourceMatched356(Response);
        JobId := Enqueue356(Mapping, EntryA, Matched, MsgGetInt(Response, 'version'), true);
        Job.Get(JobId);
        // [WHEN] the job runs
        if Codeunit.Run(Codeunit::"Copy Table Job Queue ori", Job) then;
        ClearLastError();
        // [THEN] Failed, nothing written, and the aggregate issue is reported
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyRun.Get", JobRequest356(JobId, 0));
        MsgAssertSuccess(Response);
        Assert.AreEqual('Failed', MsgGetText(Response, 'runStatus'), 'Failed');
        Assert.IsTrue(MsgGetBool(Response, 'stopPolling'), 'Failed stops polling');
        RunItem := FirstRun356(Response);
        Assert.AreNotEqual('None', MsgGetText(RunItem, 'issueCode'), 'Aggregate issue code');
        Assert.IsTrue(RunItem.Get('issues', Issues), 'issues present');
        Assert.IsTrue(Issues.AsArray().Count() > 0, 'At least one aggregate issue');
        Assert.AreEqual(0, MsgGetInt(RunItem, 'inserted'), 'Nothing counted as inserted');
        Assert.IsTrue(Target.IsEmpty(), 'Nothing written');
        Cleanup356(JobId);
    end;

    /// <summary>#356 ruling 7832189086 point 1a/3: a job refused at start (no run row) answers Failed with the code from its ORI-COPY prefix; unknown text answers Failed; the error text is never returned.</summary>
    [Test]
    procedure AC356_StartRefusalFromJobError()
    var
        Mapping: Record "Copy Table Mapping ori";
        Setup: Record "Scheduler Setup ori";
        Target: Record "Copy Exch Target ori";
        Job: Record "Job Queue Entry";
        Response: JsonObject;
        RunItem: JsonObject;
        Written: Text;
        JobId: Guid;
        EntryA: Integer;
        EntryB: Integer;
        PreviousLimit: Integer;
    begin
        // [GIVEN] a queued two-row job and an Atomic Max Rows lowered to 1 after Enqueue (own tenant only, restored below)
        Exch354Setup(Mapping, EntryA, EntryB, 'X356-F', 'X356-G');
        Commit();
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", Exch354Request(Mapping, EntryA, -1, 0));
        JobId := Enqueue356(Mapping, EntryA, 2, MsgGetInt(Response, 'version'), true);
        Setup.Get();
        PreviousLimit := Setup."Atomic Max Rows";
        Setup."Atomic Max Rows" := 1;
        Setup.Modify();
        Commit();
        // [WHEN] the job is refused at start and the Job Queue records the error
        Job.Get(JobId);
        Assert.IsFalse(Codeunit.Run(Codeunit::"Copy Table Job Queue ori", Job), 'Job refused');
        Assert.IsTrue(GetLastErrorText().StartsWith('ORI-COPY-AtomicLimit'), 'AtomicLimit: ' + GetLastErrorText());
        Job.Get(JobId);
        Job.Status := Job.Status::Error;
        Job."Error Message" := CopyStr(GetLastErrorText(), 1, MaxStrLen(Job."Error Message"));
        Job.Modify();
        ClearLastError();
        Setup.Get();
        Setup."Atomic Max Rows" := PreviousLimit;
        Setup.Modify();
        Commit();
        // [THEN] Failed / AtomicLimit, terminal, nothing written
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyRun.Get", JobRequest356(JobId, -1));
        MsgAssertSuccess(Response);
        Assert.AreEqual('Failed', MsgGetText(Response, 'runStatus'), 'Failed');
        Assert.IsTrue(MsgGetBool(Response, 'terminal'), 'terminal');
        RunItem := FirstRun356(Response);
        Assert.AreEqual('AtomicLimit', MsgGetText(RunItem, 'issueCode'), 'Issue from the ORI-COPY prefix');
        Assert.IsTrue(Target.IsEmpty(), 'Nothing written');
        // Unknown error text maps to Failed and is not echoed
        Job.Get(JobId);
        Job."Error Message" := 'X356 secret value text';
        Job.Modify();
        Commit();
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyRun.Get", JobRequest356(JobId, -1));
        RunItem := FirstRun356(Response);
        Assert.AreEqual('Failed', MsgGetText(RunItem, 'issueCode'), 'Unknown text is Failed');
        Response.WriteTo(Written);
        Assert.IsFalse(Written.Contains('X356 secret'), 'Error text never returned');
        Cleanup356(JobId);
    end;

    /// <summary>#356 ruling 7832189086 points 1-2: jobQueueEntryId is exclusive; wait parameters need jobQueueEntryId or runId and stay in range; an unknown or foreign entry is NotFound.</summary>
    [Test]
    procedure AC356_InvalidAndNotFound()
    var
        Request: JsonObject;
        Response: JsonObject;
    begin
        Assert.IsTrue(Request.ReadFrom('{"jobQueueEntryId":"' + Format(CreateGuid(), 0, 4) + '","runId":"' + Format(CreateGuid(), 0, 4) + '"}'), 'json');
        Assert.AreEqual('InvalidParameter', MsgGetText(MsgDispatch("Message Type ori"::"Orchestrator.CopyRun.Get", Request), 'code'), 'jobQueueEntryId + runId');
        Assert.IsTrue(Request.ReadFrom('{"jobQueueEntryId":"' + Format(CreateGuid(), 0, 4) + '","code":"X356","last":1}'), 'json');
        Assert.AreEqual('InvalidParameter', MsgGetText(MsgDispatch("Message Type ori"::"Orchestrator.CopyRun.Get", Request), 'code'), 'jobQueueEntryId + code/last');
        Assert.IsTrue(Request.ReadFrom('{"code":"X356","waitSeconds":5}'), 'json');
        Assert.AreEqual('InvalidParameter', MsgGetText(MsgDispatch("Message Type ori"::"Orchestrator.CopyRun.Get", Request), 'code'), 'waitSeconds with code');
        Assert.IsTrue(Request.ReadFrom('{"jobQueueEntryId":"' + Format(CreateGuid(), 0, 4) + '","waitSeconds":61}'), 'json');
        Assert.AreEqual('InvalidParameter', MsgGetText(MsgDispatch("Message Type ori"::"Orchestrator.CopyRun.Get", Request), 'code'), 'waitSeconds 61');
        Assert.IsTrue(Request.ReadFrom('{"jobQueueEntryId":"' + Format(CreateGuid(), 0, 4) + '","maxWaitMinutes":0}'), 'json');
        Assert.AreEqual('InvalidParameter', MsgGetText(MsgDispatch("Message Type ori"::"Orchestrator.CopyRun.Get", Request), 'code'), 'maxWaitMinutes 0');
        Assert.IsTrue(Request.ReadFrom('{"jobQueueEntryId":"' + Format(CreateGuid(), 0, 4) + '"}'), 'json');
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyRun.Get", Request);
        Assert.AreEqual('RecordNotFound', MsgGetText(Response, 'code'), 'Unknown entry is NotFound');
    end;

    /// <summary>#356 AC5 / ruling 7832189086 point 2: the whole playbook chain. Step 10 Enqueue (Commit After Step on) feeds its jobQueueEntryId to step 20, a Check step on CopyRun.Get(waitSeconds) whose failure path returns to itself until stopPolling, then step 30 branches on runStatus. The tenant scheduler never sees the entry (ruling point 6); the copy job runs in its own background session, so the poll waits for another session to finish it.</summary>
    [Test]
    procedure AC356_AC5_PlaybookPollsUntilCompleted()
    var
        Mapping: Record "Copy Table Mapping ori";
        Bound: Codeunit "Data Copy Tests ori";
        Response: JsonObject;
        JobId: Guid;
        InstanceId: Guid;
        EntryA: Integer;
        EntryB: Integer;
    begin
        Exch354Setup(Mapping, EntryA, EntryB, 'X356-H', 'X356-I');
        Commit();
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", Exch354Request(Mapping, EntryA, -1, 0));
        Bound.Job356Set(true);
        BindSubscription(Bound);
        ChainPlaybook356(Mapping, EntryA, MsgGetInt(Response, 'version'), 1, 'Completed', InstanceId);
        UnbindSubscription(Bound);
        JobId := Bound.Job356Get();
        Bound.Job356WaitForSession();
        AssertChain356(InstanceId, JobId);
        AssertBranch356(InstanceId, 'Completed', false);
        PlaybookLib.Cleanup(Poll356Tok);
        Cleanup356(JobId);
    end;

    /// <summary>#356 AC5 / ruling 7832189086 point 2: the poll loop is bounded in the product. The same playbook chain on a job the scheduler never picks up loops on the Check step until maxWaitMinutes has passed, then stopPolling with timedOut and a truthful Queued.</summary>
    [Test]
    procedure AC356_AC5_PlaybookPollTimesOut()
    var
        Mapping: Record "Copy Table Mapping ori";
        Bound: Codeunit "Data Copy Tests ori";
        Response: JsonObject;
        JobId: Guid;
        InstanceId: Guid;
        EntryA: Integer;
        EntryB: Integer;
    begin
        Exch354Setup(Mapping, EntryA, EntryB, 'X356-J', 'X356-K');
        Commit();
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", Exch354Request(Mapping, EntryA, -1, 0));
        Bound.Job356Set(false);
        BindSubscription(Bound);
        ChainPlaybook356(Mapping, EntryA, MsgGetInt(Response, 'version'), 1, 'Queued', InstanceId);
        UnbindSubscription(Bound);
        JobId := Bound.Job356Get();
        AssertChain356(InstanceId, JobId);
        AssertBranch356(InstanceId, 'Queued', true);
        PlaybookLib.Cleanup(Poll356Tok);
        Cleanup356(JobId);
    end;

    /// <summary>#356 MCP check cleanup on the own tenant: removes the M356 Data Exchange fixture (definition, two entries), its mapping, runs, jobs and target rows.</summary>
    [Test]
    procedure AC356_McpCleanup()
    var
        Mapping: Record "Copy Table Mapping ori";
        Entry: Record "Job Queue Entry";
        DataExch: Record "Data Exch.";
        DataExchField: Record "Data Exch. Field";
        DataExchDef: Record "Data Exch. Def";
        LineDef: Record "Data Exch. Line Def";
        ColumnDef: Record "Data Exch. Column Def";
    begin
        Mapping.SetRange(Code, 'M356');
        if Mapping.FindFirst() then begin
            Entry.SetRange("Object ID to Run", Codeunit::"Copy Table Job Queue ori");
            Entry.SetRange("Record ID to Process", Mapping.RecordId());
            if Entry.FindSet(true) then
                repeat
                    Entry.SetStatus(Entry.Status::"On Hold");
                    Entry.Delete(true);
                until Entry.Next() = 0;
        end;
        ExchCleanup();
        DataExch.SetRange("Data Exch. Def Code", 'M356');
        if DataExch.FindSet() then
            repeat
                DataExchField.SetRange("Data Exch. No.", DataExch."Entry No.");
                DataExchField.DeleteAll();
            until DataExch.Next() = 0;
        DataExch.DeleteAll(true);
        ColumnDef.SetRange("Data Exch. Def Code", 'M356');
        ColumnDef.DeleteAll();
        LineDef.SetRange("Data Exch. Def Code", 'M356');
        LineDef.DeleteAll();
        DataExchDef.SetRange(Code, 'M356');
        DataExchDef.DeleteAll();
        Commit();
        Assert.IsTrue(DataExchDef.IsEmpty(), 'M356 fixture removed');
    end;

    /// <summary>Playbook: 10 Enqueue (atomic, Commit After Step on, result path jobQueueEntryId); 20 Check CopyRun.Get(@10.jobQueueEntryId, waitSeconds 30, maxWaitMinutes) until stopPolling = true (failure path to itself); 30 Check runStatus = Expected.</summary>
    local procedure ChainPlaybook356(Mapping: Record "Copy Table Mapping ori"; EntryNo: Integer; Version: Integer; MaxWaitMinutes: Integer; Expected: Text[250]; var InstanceId: Guid)
    var
        Step: Record "Playbook Step ori";
        Request: JsonObject;
        Template: Text;
    begin
        PlaybookLib.Cleanup(Poll356Tok);
        PlaybookLib.CreatePlaybook(Poll356Tok);
        Request := Exch354Request(Mapping, EntryNo, 2, Version);
        Request.Add('atomic', true);
        Request.WriteTo(Template);
        PlaybookLib.AddStep(Poll356Tok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.CopyMapping.Enqueue", Template, 0, '', 0);
        PlaybookLib.AddStatusSuccessCondition(Poll356Tok, 10);
        PlaybookLib.SetResultLogPaths(Poll356Tok, 10, 'jobQueueEntryId');
        Step.Get(Poll356Tok, 10);
        Step.Validate("Commit After Step", true);
        Step.Modify(true);
        Template := '{"jobQueueEntryId":"@10.jobQueueEntryId","waitSeconds":30,"maxWaitMinutes":' + Format(MaxWaitMinutes, 0, 9) + '}';
        PlaybookLib.AddStep(Poll356Tok, 20, "Playbook Step Type ori"::Check, "Message Type ori"::"Orchestrator.CopyRun.Get", Template, 0, '', 0);
        PlaybookLib.AddSuccessCondition(Poll356Tok, 20, 'stopPolling', 'true');
        PlaybookLib.AddStep(Poll356Tok, 30, "Playbook Step Type ori"::Check, "Message Type ori"::"Orchestrator.CopyRun.Get", '{"jobQueueEntryId":"@10.jobQueueEntryId"}', 0, '', 0);
        PlaybookLib.AddSuccessCondition(Poll356Tok, 30, 'runStatus', Expected);
        PlaybookLib.SetNextSteps(Poll356Tok, 10, 20, 0);
        PlaybookLib.SetNextSteps(Poll356Tok, 20, 30, 20);
        PlaybookLib.SetNextSteps(Poll356Tok, 30, 0, 0);
        PlaybookLib.RunPlaybook(Poll356Tok, InstanceId);
    end;

    /// <summary>The Enqueue step ran inside the playbook and created the job; the poll step sent that job's id (resolved from @10.jobQueueEntryId).</summary>
    local procedure AssertChain356(InstanceId: Guid; JobId: Guid)
    var
        StepLog: Record "Playbook Step Log ori";
    begin
        Assert.IsFalse(IsNullGuid(JobId), 'The Enqueue step created the Job Queue Entry');
        StepLog.SetRange("Instance ID", InstanceId);
        StepLog.SetRange("Step No.", 10);
        Assert.IsTrue(StepLog.FindFirst(), 'The Enqueue step ran');
        Assert.AreEqual(StepLog.Status::Completed, StepLog.Status, 'Enqueue step succeeded: ' + StepLog."Error Text");
        StepLog.SetRange("Step No.", 20);
        Assert.IsTrue(StepLog.FindLast(), 'The poll step ran');
        Assert.IsTrue(StepLog.GetRequestSent().Contains(Format(JobId, 0, 4)), 'The poll step reads the job the Enqueue step created: ' + CopyStr(StepLog.GetRequestSent(), 1, 300));
    end;

    /// <summary>Arms the Job Queue seam on this bound instance: the entry is never handed to the tenant scheduler; RunJob starts the copy job in a background session.</summary>
    procedure Job356Set(RunJob: Boolean)
    begin
        Job356Active := true;
        Job356RunJob := RunJob;
    end;

    /// <summary>The Job Queue Entry the Enqueue step created while this instance was bound.</summary>
    procedure Job356Get(): Guid
    begin
        exit(Job356Id);
    end;

    /// <summary>Waits (at most 60 s) until the background copy session has ended, so cleanup does not race it.</summary>
    procedure Job356WaitForSession()
    var
        Tries: Integer;
    begin
        if Job356SessionId = 0 then
            exit;
        Tries := 0;
        while Session.IsSessionActive(Job356SessionId) and (Tries < 120) do begin
            Sleep(500);
            Tries += 1;
        end;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Job Queue Entry", 'OnBeforeScheduleTask', '', false, false)]
    local procedure Job356BeforeScheduleTask(var JobQueueEntry: Record "Job Queue Entry"; var TaskGUID: Guid; var IsHandled: Boolean)
    begin
        if not Job356Active then
            exit;
        if JobQueueEntry."Object ID to Run" <> Codeunit::"Copy Table Job Queue ori" then
            exit;
        // Ruling 7832189086 point 6: the tenant's scheduler never gets this entry; the test decides whether the job runs.
        IsHandled := true;
        Job356Id := JobQueueEntry.ID;
        if Job356RunJob then
            StartSession(Job356SessionId, Codeunit::"Copy Table Job Queue ori", CompanyName(), JobQueueEntry);
    end;

    local procedure AssertBranch356(InstanceId: Guid; Expected: Text; TimedOut: Boolean)
    var
        StepLog: Record "Playbook Step Log ori";
        InStr: InStream;
        Line: Text;
        ResponseText: Text;
    begin
        StepLog.SetRange("Instance ID", InstanceId);
        StepLog.SetRange("Step No.", 30);
        Assert.IsTrue(StepLog.FindLast(), 'The branch step ran after the poll stopped');
        Assert.AreEqual(StepLog.Status::Completed, StepLog.Status, 'Branch condition runStatus = ' + Expected + ' held: ' + StepLog."Error Text");
        StepLog.SetRange("Step No.", 20);
        Assert.IsTrue(StepLog.FindLast(), 'The poll step ran');
        StepLog.CalcFields("Response Received");
        StepLog."Response Received".CreateInStream(InStr, TextEncoding::UTF8);
        while not InStr.EOS() do begin
            InStr.ReadText(Line);
            ResponseText += Line;
        end;
        Assert.IsTrue(ResponseText.Contains('"stopPolling":true'), 'Last poll stopped polling: ' + CopyStr(ResponseText, 1, 500));
        if TimedOut then
            Assert.IsTrue(ResponseText.Contains('"timedOut":true'), 'Last poll timed out: ' + CopyStr(ResponseText, 1, 500));
    end;

    local procedure Enqueue356(Mapping: Record "Copy Table Mapping ori"; EntryNo: Integer; ExpectedCount: Integer; Version: Integer; Atomic: Boolean) JobId: Guid
    var
        Job: Record "Job Queue Entry";
        Request: JsonObject;
        Response: JsonObject;
    begin
        Request := Exch354Request(Mapping, EntryNo, ExpectedCount, Version);
        Request.Add('atomic', Atomic);
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", Request);
        MsgAssertSuccess(Response);
        Evaluate(JobId, MsgGetText(Response, 'jobQueueEntryId'));
        // Keep the tenant's scheduler away: the test runs the job itself (ruling 7832189086 point 6).
        Job.Get(JobId);
        Job.SetStatus(Job.Status::"On Hold");
        Commit();
    end;

    local procedure JobRequest356(JobId: Guid; WaitSeconds: Integer) Request: JsonObject
    begin
        Request.Add('jobQueueEntryId', Format(JobId, 0, 4));
        if WaitSeconds >= 0 then
            Request.Add('waitSeconds', WaitSeconds);
    end;

    /// <summary>Preview counts.sourceMatched (the full count, ruling 7832189086 point 4); expectedCount carries the same value.</summary>
    local procedure SourceMatched356(Response: JsonObject): Integer
    var
        Counts: JsonToken;
        Matched: Integer;
    begin
        MsgAssertSuccess(Response);
        Assert.IsTrue(Response.Get('counts', Counts), 'Preview counts');
        Matched := MsgGetInt(Counts.AsObject(), 'sourceMatched');
        Assert.AreEqual(Matched, MsgGetInt(Response, 'expectedCount'), 'expectedCount = sourceMatched');
        exit(Matched);
    end;

    local procedure FirstRun356(Response: JsonObject): JsonObject
    var
        Runs: JsonToken;
        RunItem: JsonToken;
    begin
        Assert.IsTrue(Response.Get('runs', Runs), 'runs');
        Assert.IsTrue(Runs.AsArray().Get(0, RunItem), 'one run');
        exit(RunItem.AsObject());
    end;

    local procedure Cleanup356(JobId: Guid)
    var
        Job: Record "Job Queue Entry";
    begin
        if Job.Get(JobId) then
            Job.Delete(true);
        Commit();
        ExchCleanup();
    end;

    /// <summary>#357 AC1/AC4: every response, history and persisted message reports lines 4/9/250, never cell values.</summary>
    [Test]
    procedure AC357_AC1_AC4_LineSamplesAndPrivacy()
    begin
        Samples357Scenario(250, 3, '4,9,250');
    end;

    /// <summary>#357 AC2: 25 failing lines retain an exact count and only the first twenty samples.</summary>
    [Test]
    procedure AC357_AC2_CapTwenty()
    begin
        Samples357Scenario(25, 25, '1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20');
    end;

    local procedure Samples357Scenario(Lines: Integer; BadLines: Integer; Expected: Text)
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Issue: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori";
        Target: Record "Copy Exch Target ori";
        Request: JsonObject;
        Response: JsonObject;
        PreviewIssues: JsonArray;
        RunIssues: JsonArray;
        HistoryIssues: JsonArray;
        Token: JsonToken;
        Sentinels: List of [Text];
        Levels: List of [Text];
        Level: Text;
        EntryNo: Integer;
        Version: Integer;
        Since: DateTime;
    begin
        // Story #357 AC1/AC2/AC4 | Time: none | Risk: failing cell contents leak across the dispatcher or history.
        Samples357Setup(Mapping, EntryNo, Lines, BadLines);
        Sentinels.Add(LowerCase('X357_SOURCE_SENTINEL'));
        Sentinels.Add(LowerCase('X357_TARGET_SENTINEL'));
        Since := CurrentDateTime();
        Levels.Add('simulate');
        Levels.Add('trial');
        foreach Level in Levels do begin
            Request := Exch354Request(Mapping, EntryNo, -1, 0);
            Request.Add('level', Level);
            Request.Add('sampleSize', 1000);
            Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", Request);
            MsgAssertSuccess(Response);
            Response.Get('issues', Token);
            PreviewIssues := Token.AsArray();
            if Level = 'trial' then
                Samples357Assert(PreviewIssues, BadLines, Expected, true)
            else
                Assert.AreEqual(0, PreviewIssues.Count(), 'Simulate checks matching fields only; trial checks the amount');
            MsgAssertNoLeak(MsgJsonText(Response), Sentinels, 'Preview');
            Version := Exch354Int(Response, 'version');
        end;
        Request := Exch354Request(Mapping, EntryNo, Lines, Version);
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Request);
        MsgAssertSuccess(Response);
        MsgAssertNoLeak(MsgJsonText(Response), Sentinels, 'Run');
        Response.Get('issues', Token);
        RunIssues := Token.AsArray();
        Samples357Assert(RunIssues, BadLines, Expected, true);
        Assert.IsTrue(Target.IsEmpty(), 'Failed atomic trial writes no targets');
        Assert.IsTrue(Evaluate(CopyRun.ID, MsgGetText(Response, 'runId')), 'Run ID');
        CopyRun.Get(CopyRun.ID);
        Assert.AreEqual(BadLines, CopyRun.Failed, 'Exact failing lines');
        Issue.SetRange("Run ID", CopyRun.ID);
        Assert.IsTrue(Issue.FindFirst(), 'Persisted issue');
        Assert.AreEqual(Expected, Issue."Sample Lines", 'Persisted sorted samples');
        Assert.AreEqual(Expected.Split(',').Count(), Issue."Sample Count", 'Persisted sample count');
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyRun.Get", MsgRunIdRequest(Format(CopyRun.ID, 0, 4)));
        MsgAssertSuccess(Response);
        MsgAssertNoLeak(MsgJsonText(Response), Sentinels, 'CopyRun.Get');
        Response.Get('runs', Token);
        Token.AsArray().Get(0, Token);
        Token.AsObject().Get('issues', Token);
        HistoryIssues := Token.AsArray();
        Samples357Assert(HistoryIssues, BadLines, Expected, true);
        MsgAssertNoLeak(GetLastErrorText(), Sentinels, 'Last error');
        MsgAssertRunRowsSafe(CopyRun.ID, Sentinels);
        MsgAssertMessagesSafe(Since, Sentinels);
        ExchCleanup();
    end;

    local procedure Samples357Setup(var Mapping: Record "Copy Table Mapping ori"; var EntryNo: Integer; Lines: Integer; BadLines: Integer)
    var
        Rule: Record "Copy Field Rule ori";
        Index: Integer;
        Value: Text;
    begin
        ExchCleanup();
        ExchCreateDef('T353X357', false, 'LINE', 3);
        ExchNameColumn('T353X357', 'LINE', 2, 'Amount from query');
        EntryNo := ExchNewEntry('T353X357', false);
        for Index := 1 to Lines do begin
            Value := '123';
            if (BadLines = Lines) or (Index in [4, 9, 250]) then
                Value := 'X357_SOURCE_SENTINEL';
            ExchField(EntryNo, 'LINE', Index, 1, '', '', 'X357-' + Format(Index, 0, 9));
            ExchField(EntryNo, 'LINE', Index, 2, '', '', Value);
            ExchField(EntryNo, 'LINE', Index, 3, '', '', 'X357_TARGET_SENTINEL');
        end;
        ExchMapping(Mapping, 'X357', 'T353X357', 'LINE');
        ExchRule(Mapping, 1, 1, 0, '', '');
        Rule.Init();
        Rule."Mapping ID" := Mapping.ID;
        Rule."Source Field ID" := 2;
        Rule."Destination Field ID" := 7;
        Rule.Transform := Rule.Transform::Parse;
        Rule.Insert(true);
        ExchRule(Mapping, 3, 3, 0, '', '');
        Mapping.Get(Mapping.ID);
        Commit();
    end;

    local procedure Samples357Assert(Issues: JsonArray; Count: Integer; Expected: Text; HasColumn: Boolean)
    var
        Issue: JsonObject;
        Column: JsonObject;
        Token: JsonToken;
        Samples: JsonArray;
        Values: List of [Text];
        Index: Integer;
        LineNo: Integer;
    begin
        Assert.AreEqual(1, Issues.Count(), 'One group');
        Issues.Get(0, Token);
        Issue := Token.AsObject();
        Assert.AreEqual(Count, Exch354Int(Issue, 'count'), 'Exact count');
        Assert.AreEqual(HasColumn, Issue.Get('sourceColumn', Token), 'Column attribution');
        if HasColumn then begin
            Column := Token.AsObject();
            Assert.AreEqual('ParseFailed', MsgGetText(Issue, 'code'), 'Parse issue code');
            Assert.AreEqual(2, Exch354Int(Column, 'columnNo'), 'Definition column, not Data Exch. Field field');
            Assert.AreEqual('Amount from query', MsgGetText(Column, 'name'), 'Definition name');
            Assert.AreEqual(7, Exch354Int(Issue, 'targetFieldNo'), 'Target field');
        end;
        Assert.IsFalse(Issue.Contains('sourceFieldNo'), 'No table source field number');
        Assert.IsFalse(Issue.Contains('sourceField'), 'No table source field name');
        Issue.Get('sampleLines', Token);
        Samples := Token.AsArray();
        Values := Expected.Split(',');
        Assert.AreEqual(Values.Count(), Samples.Count(), 'Sample cap');
        for Index := 1 to Values.Count() do begin
            Evaluate(LineNo, Values.Get(Index), 9);
            Samples.Get(Index - 1, Token);
            Assert.AreEqual(LineNo, Token.AsValue().AsInteger(), 'Numeric ascending sample');
        end;
    end;

    /// <summary>#357 AC2: insertion order, duplicates and maximum Integer cannot disturb the first twenty distinct samples.</summary>
    [Test]
    procedure AC357_AC2_SortedDistinctBoundary()
    var
        TempIssue: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori" temporary;
        Index: Integer;
    begin
        TempIssue.AddSample(0);
        TempIssue.AddSample(-1);
        Assert.AreEqual('', TempIssue."Sample Lines", 'Unknown lines omitted');
        TempIssue.AddSample(2147483647);
        for Index := 25 downto 1 do
            TempIssue.AddSample(Index);
        TempIssue.AddSample(1);
        Assert.AreEqual(20, TempIssue."Sample Count", 'Twenty distinct samples');
        Assert.AreEqual('1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20', TempIssue."Sample Lines", 'First twenty numerically');
    end;

    /// <summary>#357 AC3: a table issue retains exactly its old six properties and no samples, even with populated sample storage.</summary>
    [Test]
    procedure AC357_AC3_TableShapeUnchanged()
    var
        Mapping: Record "Copy Table Mapping ori";
        TempIssue: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori" temporary;
        Common: Codeunit "Copy Msg Common ori";
        Issues: JsonArray;
        Item: JsonObject;
        Token: JsonToken;
    begin
        Mapping."Source Table ID" := Database::"Copy Marker Source ori";
        Mapping."Destination Table ID" := Database::"Copy Marker Target ori";
        TempIssue.Code := TempIssue.Code::Failed;
        TempIssue."Source Field No." := 2;
        TempIssue."Target Field No." := 2;
        TempIssue.Count := 3;
        TempIssue.AddSample(4);
        TempIssue.Insert();
        Issues := Common.IssuesJson(TempIssue, Mapping);
        Issues.Get(0, Token);
        Item := Token.AsObject();
        Assert.AreEqual(6, Item.Keys().Count(), 'Original aggregate properties only');
        Assert.AreEqual(2, Exch354Int(Item, 'sourceFieldNo'), 'Original source field number');
        Assert.AreEqual('Value', MsgGetText(Item, 'sourceField'), 'Original source field name');
        Assert.IsFalse(Item.Contains('sampleLines'), 'No table line numbers');
        Assert.IsFalse(Item.Contains('sourceColumn'), 'No table column attribution');
    end;

    /// <summary>#357 AC1/AC4: a write trigger may fail after a clean trial; retain just its line and roll all writes back.</summary>
    [Test]
    procedure AC357_AC4_WriteFailureLineAndPrivacy()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Exch Target ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Response: JsonObject;
        Token: JsonToken;
        Sentinels: List of [Text];
        EntryNo: Integer;
        Version: Integer;
        Since: DateTime;
    begin
        // Story #357 AC4 | Time: none | Risk: an AL trigger leaks target-side text after the atomic trial succeeds.
        Samples357Setup(Mapping, EntryNo, 2, 0);
        // Only line 2 fails on insertion; line 1 is rolled back with it.
        ExchFieldReplace357(EntryNo, 1, 3, 'X357_GOOD');
        Mapping."Run Insert Trigger" := true;
        Mapping.Modify(true);
        Commit();
        Since := CurrentDateTime();
        Sentinels.Add(LowerCase('X357_SOURCE_SENTINEL'));
        Sentinels.Add(LowerCase('X357_TARGET_SENTINEL'));
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", Exch354Request(Mapping, EntryNo, -1, 0));
        Version := Exch354Int(Response, 'version');
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Exch354Request(Mapping, EntryNo, 2, Version));
        MsgAssertSuccess(Response);
        Response.Get('issues', Token);
        Samples357Assert(Token.AsArray(), 1, '2', false);
        Assert.IsTrue(Target.IsEmpty(), 'Earlier target row rolled back');
        MsgAssertNoLeak(MsgJsonText(Response) + GetLastErrorText(), Sentinels, 'Atomic write failure');
        Evaluate(CopyRun.ID, MsgGetText(Response, 'runId'));
        MsgAssertRunRowsSafe(CopyRun.ID, Sentinels);
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyRun.Get", MsgRunIdRequest(Format(CopyRun.ID, 0, 4)));
        MsgAssertNoLeak(MsgJsonText(Response), Sentinels, 'Write failure history');
        MsgAssertMessagesSafe(Since, Sentinels);
        ExchCleanup();
    end;

    local procedure ExchFieldReplace357(EntryNo: Integer; LineNo: Integer; ColumnNo: Integer; Value: Text)
    var
        Field: Record "Data Exch. Field";
    begin
        Field.SetRange("Data Exch. No.", EntryNo);
        Field.SetRange("Line No.", LineNo);
        Field.SetRange("Column No.", ColumnNo);
        Field.FindFirst();
        Field.Value := CopyStr(Value, 1, MaxStrLen(Field.Value));
        Field.Modify();
    end;

    /// <summary>#357 AC1/AC2/AC4: the same dispatcher paths and privacy checks run under Icelandic.</summary>
    [Test]
    procedure AC357_AC1_AC2_AC4_Icelandic()
    var
        SavedLanguage: Integer;
    begin
        SavedLanguage := GlobalLanguage();
        GlobalLanguage(1039);
        Samples357Scenario(250, 3, '4,9,250');
        Samples357Scenario(25, 25, '1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20');
        GlobalLanguage(SavedLanguage);
    end;

    /// <summary>#357 owned-tenant MCP fixture: leaves exactly 250 synthetic lines until explicit cleanup.</summary>
    [Test]
    procedure AC357_McpSeed()
    var
        Mapping: Record "Copy Table Mapping ori";
        Engine: Codeunit "Internal Copy Table ori";
        EntryNo: Integer;
    begin
        Samples357Setup(Mapping, EntryNo, 250, 3);
        Engine.SetDataExchEntry(EntryNo);
        Assert.AreEqual(250, Engine.AtomicSourceCount(Mapping), 'Seeded 250 distinct lines');
        Engine.SetDataExchEntry(0);
    end;

    /// <summary>#357 owned-tenant cleanup: removes only synthetic Data Exchange fixtures.</summary>
    [Test]
    procedure AC357_McpCleanup()
    begin
        ExchCleanup();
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
        ExchCleanup();
        ExchCreateDef('T353R', false, 'LINE', 20);
        SmallEntry := ExchReadFixture379('T353R', 200);
        LargeEntry := ExchReadFixture379('T353R', 2000);
        ExchMapping(Mapping, 'T353R', 'T353R', 'LINE');
        ExchRule(Mapping, 1, 1, 0, '', '');
        ExchRule(Mapping, 2, 3, 0, '', '');
        ExchRule(Mapping, 3, 4, 0, '', '');
        Commit();
        MeasureRead379(Mapping, SmallEntry, 200, SmallCountStatements, SmallStatements, SmallRows);
        MeasureRead379(Mapping, LargeEntry, 2000, LargeCountStatements, LargeStatements, LargeRows);
        Raw := StrSubstNo(ReadCounts379Lbl, SmallCountStatements, LargeCountStatements, SmallStatements, LargeStatements, SmallRows, LargeRows);
        // The count pass is one ordered read: its statements do not follow the number of lines.
        Assert.IsTrue(LargeCountStatements <= SmallCountStatements + 10, 'Count pass statements stay flat: ' + Raw);
        // Per line, the larger file may cost at most the smaller file's value plus a fixed tolerance of one statement / twenty rows.
        Assert.IsTrue(LargeStatements * 200 <= (SmallStatements + 200) * 2000, 'Statements per line do not grow: ' + Raw);
        Assert.IsTrue(LargeRows * 200 <= (SmallRows + 4000) * 2000, 'Rows read per line do not grow: ' + Raw);
        ExchCleanup();
    end;

    local procedure ExchReadFixture379(DefCode: Code[20]; Lines: Integer) EntryNo: Integer
    var
        LineNo: Integer;
        ColumnNo: Integer;
    begin
        EntryNo := ExchNewEntry(DefCode, false);
        for LineNo := 1 to Lines do
            for ColumnNo := 1 to 20 do
                ExchField(EntryNo, 'LINE', LineNo, ColumnNo, '', '', 'R' + Format(EntryNo) + '-' + Format(LineNo) + '-' + Format(ColumnNo));
    end;

    local procedure MeasureRead379(Mapping: Record "Copy Table Mapping ori"; EntryNo: Integer; Lines: Integer; var CountStatements: BigInteger; var Statements: BigInteger; var RowsRead: BigInteger)
    var
        TempIssues: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori" temporary;
        Engine: Codeunit "Internal Copy Table ori";
        StartStatements: BigInteger;
        StartRows: BigInteger;
        WouldInsert: Integer;
        WouldModify: Integer;
        WouldSkip: Integer;
    begin
        Mapping.Get(Mapping.ID);
        Engine.SetDataExchEntry(EntryNo);
        StartStatements := SessionInformation.SqlStatementsExecuted();
        StartRows := SessionInformation.SqlRowsRead();
        Assert.AreEqual(Lines, Engine.AtomicSourceCount(Mapping), 'One logical row per line');
        CountStatements := SessionInformation.SqlStatementsExecuted() - StartStatements;
        Engine.Preview(Mapping.ID, true, false, WouldInsert, WouldModify, WouldSkip, TempIssues);
        Statements := SessionInformation.SqlStatementsExecuted() - StartStatements;
        RowsRead := SessionInformation.SqlRowsRead() - StartRows;
        Assert.AreEqual(Lines, WouldInsert, 'Trial reads every line ' + ExchIssues(TempIssues));
        Engine.SetDataExchEntry(0);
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
        ExchCleanup();
        EntryNo := ExchEquivalenceFixture379(false);
        ExchMapping(Mapping, 'T353V', 'T353V', 'LINE');
        ExchRule(Mapping, 1, 1, 0, '', '');
        ExchRule(Mapping, 2, 3, 0, '', '');
        ExchRule(Mapping, 3, 4, 0, '', '');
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
        ExchCleanup();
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
        ExchCleanup();
        EntryNo := ExchEquivalenceFixture379(true);
        ExchMapping(Mapping, 'T353V', 'T353V', 'LINE');
        ExchRule(Mapping, 1, 1, 0, '', '');
        ExchRule(Mapping, 2, 3, 0, '', '');
        ExchRule(Mapping, 3, 4, 0, '', '');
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
        ExchCleanup();
    end;

    local procedure ExchEquivalenceFixture379(WithErrors: Boolean) EntryNo: Integer
    var
        LineNo: Integer;
        Code: Text;
    begin
        ExchCreateDef('T353V', false, 'LINE', 20);
        EntryNo := ExchNewEntry('T353V', false);
        for LineNo := 1 to 9 do begin
            Code := 'V379-' + Format(LineNo);
            if WithErrors and (LineNo in [1, 5, 9]) then
                Code := 'V379-TOO-LONG-FOR-A-CODE-' + Format(LineNo);
            ExchField(EntryNo, 'LINE', LineNo, 1, '', '', Code);
            ExchField(EntryNo, 'LINE', LineNo, 2, '', '', 'Name ' + Format(LineNo) + ' Þóra Ægisdóttir');
            if not (LineNo in [4, 8]) then
                ExchField(EntryNo, 'LINE', LineNo, 3, '', '', 'City ' + Format(LineNo));
        end;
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
        ExchCleanup();
        CustomerCleanup379();
        EntryNo := ExchEquivalenceFixture379(false);
        CustomerMapping379(Mapping);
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
        CustomerCleanup379();
        ExchCleanup();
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
        ExchCleanup();
        CustomerCleanup379();
        EntryNo := ExchEquivalenceFixture379(true);
        CustomerMapping379(Mapping);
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
        CustomerCleanup379();
        ExchCleanup();
    end;

    local procedure CustomerMapping379(var Mapping: Record "Copy Table Mapping ori")
    begin
        Clear(Mapping);
        Mapping.Init();
        Mapping.ID := CreateGuid();
        Mapping.Code := 'T353V-CUST';
        Mapping.Validate("Source Kind", Mapping."Source Kind"::"Data Exchange Line");
        Mapping."Data Exch. Def Code" := 'T353V';
        Mapping."Data Exch. Line Def Code" := 'LINE';
        Mapping.Validate("Destination Table ID", Database::Customer);
        Mapping."Conflict Mode" := Mapping."Conflict Mode"::InsertOnly;
        Mapping."Batch Size" := 500;
        Mapping."Validate Fields" := false;
        Mapping."Run Insert Trigger" := false;
        Mapping."Run Modify Trigger" := false;
        Mapping.Insert(true);
        ExchRule(Mapping, 1, 1, 0, '', '');
        ExchRule(Mapping, 2, 2, 0, '', '');
        ExchRule(Mapping, 3, 7, 0, '', '');
        Commit();
        Mapping.Get(Mapping.ID);
    end;

    local procedure CustomerCleanup379()
    var
        Customer: Record Customer;
    begin
        Customer.SetFilter("No.", 'V379-*');
        Customer.DeleteAll(false);
        Commit();
    end;

    /// <summary>#379 benchmark fixture generator (clarification 5, not a test): the #378 shape (20 declared CSV columns, 2 populated cells per line) for Lines lines under Data Exch. Def T379B&lt;Lines&gt;. Rerunning reuses the identical entry.</summary>
    procedure Benchmark379Fixture(Lines: Integer) EntryNo: Integer
    var
        DataExch: Record "Data Exch.";
        DefCode: Code[20];
        RowNo: Integer;
    begin
        DefCode := CopyStr('T379B' + Format(Lines, 0, 9), 1, MaxStrLen(DefCode));
        DataExch.SetRange("Data Exch. Def Code", DefCode);
        if DataExch.FindFirst() then
            exit(DataExch."Entry No.");
        ExchCreateDef(DefCode, false, 'LINE', 20);
        EntryNo := ExchNewEntry(DefCode, false);
        for RowNo := 1 to Lines do begin
            ExchField(EntryNo, 'LINE', RowNo, 1, '', '', 'X379B' + Format(RowNo, 6, '<Integer,6><Filler Character,0>'));
            ExchField(EntryNo, 'LINE', RowNo, 2, '', '', 'Synthetic atomic Customer');
        end;
        Commit();
    end;

    /// <summary>#379 benchmark mapping (not a test): Customer, twenty rules as in #378 (three typed constants), validation and triggers off, Insert Only.</summary>
    procedure Benchmark379Mapping(Lines: Integer; MappingCode: Code[20]; var Mapping: Record "Copy Table Mapping ori")
    var
        Rule: Record "Copy Field Rule ori";
        TargetFields: List of [Integer];
        TargetNo: Integer;
        ColumnNo: Integer;
    begin
        Mapping.SetRange(Code, MappingCode);
        if Mapping.FindFirst() then
            Mapping.Delete(true);
        Clear(Mapping);
        Mapping.Init();
        Mapping.ID := CreateGuid();
        Mapping.Code := MappingCode;
        Mapping.Validate("Source Kind", Mapping."Source Kind"::"Data Exchange Line");
        Mapping."Data Exch. Def Code" := CopyStr('T379B' + Format(Lines, 0, 9), 1, MaxStrLen(Mapping."Data Exch. Def Code"));
        Mapping."Data Exch. Line Def Code" := 'LINE';
        Mapping.Validate("Destination Table ID", Database::Customer);
        Mapping."Conflict Mode" := Mapping."Conflict Mode"::InsertOnly;
        Mapping."Batch Size" := 5000;
        Mapping."Validate Fields" := false;
        Mapping."Run Insert Trigger" := false;
        Mapping."Run Modify Trigger" := false;
        Mapping.Insert(true);
        TargetFields.AddRange(1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 16, 19, 20, 21, 22, 23, 24, 26, 27, 28);
        foreach TargetNo in TargetFields do begin
            ColumnNo += 1;
            Rule.Init();
            Rule."Mapping ID" := Mapping.ID;
            Rule."Destination Field ID" := TargetNo;
            Rule."Sequence No." := 1;
            if TargetNo in [19, 20, 26] then begin
                Rule.Transform := Rule.Transform::Constant;
                Rule."Argument 1" := '0';
            end else begin
                Rule."Source Field ID" := ColumnNo;
                Rule.Transform := Rule.Transform::Copy;
            end;
            Rule.Insert(true);
        end;
        Commit();
        Mapping.Get(Mapping.ID);
    end;

    /// <summary>#379 AC1 load phases (not a test): count pass (AtomicSourceCount), LoadBatch over the whole entry (engine 'load' mode) and the trial (LoadBatch + LoadColumns + rule transform, no write), each timed separately, with SQL statement counts.</summary>
    procedure Benchmark379Load(Lines: Integer) Result: Text
    var
        Mapping: Record "Copy Table Mapping ori";
        TempIssues: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori" temporary;
        Engine: Codeunit "Internal Copy Table ori";
        Runner: Codeunit "Internal Copy Table ori";
        Rows: List of [Guid];
        LastSource: Guid;
        EntryNo: Integer;
        Loaded: Integer;
        Batches: Integer;
        WouldInsert: Integer;
        WouldModify: Integer;
        WouldSkip: Integer;
        Started: DateTime;
        CountMs: Duration;
        LoadMs: Duration;
        TrialMs: Duration;
        Statements: BigInteger;
        CountStatements: BigInteger;
        LoadStatements: BigInteger;
        TrialStatements: BigInteger;
        Benchmark379LoadLbl: Label 'LOAD lines=%1 countPassMs=%2 countStmts=%3 loadBatchMs=%4 loadBatchStmts=%5 batches=%6', Comment = '%1 = lines, %2 = count pass ms, %3 = count pass SQL statements, %4 = LoadBatch ms, %5 = LoadBatch SQL statements, %6 = batches', Locked = true;
        Benchmark379TrialLbl: Label ' trialMs=%1 trialStmts=%2 wouldInsert=%3 issues=%4', Comment = '%1 = trial ms, %2 = trial SQL statements, %3 = would insert, %4 = issues', Locked = true;
    begin
        EntryNo := Benchmark379Fixture(Lines);
        Benchmark379Mapping(Lines, CopyStr('X379L-' + Format(Lines, 0, 9), 1, 20), Mapping);
        Engine.SetDataExchEntry(EntryNo);
        Statements := SessionInformation.SqlStatementsExecuted();
        Started := CurrentDateTime();
        Assert.AreEqual(Lines, Engine.AtomicSourceCount(Mapping), 'Count pass sees every line');
        CountMs := CurrentDateTime() - Started;
        CountStatements := SessionInformation.SqlStatementsExecuted() - Statements;
        Statements := SessionInformation.SqlStatementsExecuted();
        Started := CurrentDateTime();
        repeat
            Clear(Rows);
            Rows.Add(LastSource);
            Clear(Runner);
            Runner.SetDataExchEntry(EntryNo);
            Runner.Prepare(Mapping, CreateGuid(), Mapping.Version, Rows, 'load');
            Runner.Run();
            Runner.GetLoadedRows(Rows);
            if Rows.Count() > 0 then begin
                Batches += 1;
                Loaded += Rows.Count();
                LastSource := Rows.Get(Rows.Count());
            end;
        until Rows.Count() = 0;
        LoadMs := CurrentDateTime() - Started;
        LoadStatements := SessionInformation.SqlStatementsExecuted() - Statements;
        Assert.AreEqual(Lines, Loaded, 'LoadBatch reads every line once');
        Commit();
        Statements := SessionInformation.SqlStatementsExecuted();
        Started := CurrentDateTime();
        Engine.Preview(Mapping.ID, true, false, WouldInsert, WouldModify, WouldSkip, TempIssues);
        TrialMs := CurrentDateTime() - Started;
        TrialStatements := SessionInformation.SqlStatementsExecuted() - Statements;
        Engine.SetDataExchEntry(0);
        Mapping.Delete(true);
        Commit();
        Result := StrSubstNo(Benchmark379LoadLbl, Lines, DurationMs379(CountMs), CountStatements, DurationMs379(LoadMs), LoadStatements, Batches) +
            StrSubstNo(Benchmark379TrialLbl, DurationMs379(TrialMs), TrialStatements, WouldInsert, TempIssues.Count());
    end;

    local procedure DurationMs379(Elapsed: Duration): BigInteger
    begin
        exit(Elapsed);
    end;
    // #384 posting regressions extend this codeunit because every test codeunit ID is allocated.
    var
        PostingMapping384: Guid;
        PostingMutation384: Integer;
        PostingDeleted384: Integer;
        PostingActive384: Boolean;
        PostingParentObserved384: Boolean;

    /// <summary>AC1/AC3: header and child copies finish before reverse-order deletes, with the posting parameter and real triggers.</summary>
    [Test]
    procedure AC384_AC1_GroupCopiesThenDeletesChildrenFirst()
    var
        Header: Record "Copy Table Mapping ori";
        Lines: Record "Copy Table Mapping ori";
        Source: Record "Copy Marker Source ori";
        SourceLine: Record "Copy Marker Line Source ori";
        Target: Record "Copy Marker Target ori";
        TargetLine: Record "Copy Marker Line Target ori";
        Instance: Record "Playbook Instance ori";
        Bound: Codeunit "Data Copy Tests ori";
        Deletes: Codeunit "Copy Delete Registry ori";
        InstanceId: Guid;
    begin
        PostingSetup384(Header, Lines, true);
        PostingGroup384(Header, Lines, 'POST384');
        Bound.PostingConfigure384(Header.ID, 0);
        BindSubscription(Bound);
        PlaybookLib.RunPlaybook('BIFT-384', InstanceId);
        UnbindSubscription(Bound);
        Assert.IsFalse(Deletes.IsActive(), 'Registry cleared after group commit');
        Instance.Get(InstanceId);
        Assert.AreEqual(Instance.Status::Completed, Instance.Status, 'Posting group completes');
        Target.Get(1);
        TargetLine.Get(1);
        Assert.AreEqual('POST384', Target.Value, 'Header parameter');
        Assert.AreEqual('POST384', TargetLine.Value, 'Line parameter');
        Assert.IsTrue(Target.Validated, 'Header field Validate ran');
        Assert.AreEqual(1, Target."Insert Marker", 'Insert trigger ran');
        Assert.IsFalse(Source.Get(1), 'Copied header deleted');
        Assert.IsFalse(SourceLine.Get(1), 'Copied child deleted');
        Assert.IsTrue(Source.Get(99), 'Filtered-out header remains');
        Assert.IsTrue(SourceLine.Get(99), 'Filtered-out child remains');
        Assert.AreEqual(2, Bound.PostingGetDeleted384(), 'Both delete triggers ran; parent cascade saw no copied child');
        Assert.IsTrue(Bound.PostingGetObserved384(), 'Line copy observed its source parent before group deletions');
        PostingCleanup384();
    end;

    /// <summary>AC2: a real Validate error in the second member rolls back every target and every deferred deletion.</summary>
    [Test]
    procedure AC384_AC2_SecondMemberValidationRollsBack()
    var
        Header: Record "Copy Table Mapping ori";
        Lines: Record "Copy Table Mapping ori";
        Source: Record "Copy Marker Source ori";
        SourceLine: Record "Copy Marker Line Source ori";
        Target: Record "Copy Marker Target ori";
        TargetLine: Record "Copy Marker Line Target ori";
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        InstanceId: Guid;
        Text: Text;
    begin
        PostingSetup384(Header, Lines, true);
        PostingGroup384(Header, Lines, 'ZX-LEAK-VALIDATE384');
        PlaybookLib.RunPlaybook('BIFT-384', InstanceId);
        Instance.Get(InstanceId);
        Assert.AreEqual(Instance.Status::Failed, Instance.Status, 'Second Validate fails group');
        Assert.IsTrue(Target.IsEmpty(), 'Header target rolled back');
        Assert.IsTrue(TargetLine.IsEmpty(), 'Line target rolled back');
        Assert.IsTrue(Source.Get(1), 'Source header remains');
        Assert.IsTrue(SourceLine.Get(1), 'Source line remains');
        StepLog.SetRange("Instance ID", InstanceId);
        StepLog.SetRange("Step No.", 20);
        Assert.IsTrue(StepLog.FindFirst(), 'Failing member logged after rollback');
        Text := StepLog."Error Text";
        Assert.IsTrue(Text.Contains('Validation'), 'Coded Validate issue');
        Assert.IsFalse(Text.Contains('ZX-LEAK'), 'No subscriber text or parameter value');
        PostingCleanup384();
    end;

    /// <summary>AC3: existing primary key modifies with Validate and modify trigger, then the source is deleted.</summary>
    [Test]
    procedure AC384_AC3_DirectRunModifiesAndDeletes()
    var
        Mapping: Record "Copy Table Mapping ori";
        Other: Record "Copy Table Mapping ori";
        Source: Record "Copy Marker Source ori";
        Target: Record "Copy Marker Target ori";
        Request: JsonObject;
        Response: JsonObject;
    begin
        PostingSetup384(Mapping, Other, false);
        Target."No." := 1;
        Target.Value := 'old';
        Target.Insert(false);
        Commit();
        Request := PostingRequest384(Mapping, 'postingNo', 'POST384');
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Request);
        MsgAssertSuccess(Response);
        Target.Get(1);
        Assert.AreEqual('POST384', Target.Value, 'Existing target receives parameter');
        Assert.IsTrue(Target.Validated, 'Validate ran');
        Assert.AreEqual(1, Target."Modify Marker", 'Modify trigger ran');
        Assert.IsFalse(Source.Get(1), 'Direct atomic run deletes copied source');
        PostingCleanup384();
    end;

    /// <summary>AC4: same-transaction mutation and deletion are detected by SystemRowVersion/existence and roll back.</summary>
    [Test]
    procedure AC384_AC4_SourceChangedRollsBack()
    var
        Mode: Integer;
    begin
        for Mode := 1 to 2 do
            PostingSourceChanged384(Mode);
    end;

    local procedure PostingSourceChanged384(Mode: Integer)
    var
        Mapping: Record "Copy Table Mapping ori";
        Other: Record "Copy Table Mapping ori";
        Source: Record "Copy Marker Source ori";
        Target: Record "Copy Marker Target ori";
        Bound: Codeunit "Data Copy Tests ori";
        Request: JsonObject;
        Response: JsonObject;
        Text: Text;
    begin
        PostingSetup384(Mapping, Other, false);
        Request := PostingRequest384(Mapping, 'postingNo', 'POST384');
        Bound.PostingConfigure384(Mapping.ID, Mode);
        BindSubscription(Bound);
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Request);
        UnbindSubscription(Bound);
        Response.WriteTo(Text);
        Assert.IsTrue(Text.Contains('SourceChanged'), 'SourceChanged issue: ' + Text);
        Assert.IsTrue(Target.IsEmpty(), 'Target rolled back');
        Assert.IsTrue(Source.Get(1), 'Source mutation/deletion rolled back');
        Assert.AreEqual('source', Source.Value, 'Original source restored');
        Assert.IsFalse(Text.Contains('POST384'), 'No values in response');
        PostingCleanup384();
    end;

    /// <summary>AC4/AC6: weak isolation and non-atomic deletion are refused at save and raw run boundaries.</summary>
    [Test]
    procedure AC384_AC4_WeakerIsolationRefused()
    var
        Mapping: Record "Copy Table Mapping ori";
        Other: Record "Copy Table Mapping ori";
        Response: JsonObject;
        Request: JsonObject;
    begin
        PostingSetup384(Mapping, Other, false);
        Mapping."Source Read Isolation" := Mapping."Source Read Isolation"::ReadCommitted;
        asserterror Mapping.Modify(true);
        Assert.ExpectedError('DeleteSourceNotAllowed');
        Mapping.Get(Mapping.ID);
        Mapping.Atomic := false;
        asserterror Mapping.Modify(true);
        Assert.ExpectedError('DeleteSourceNotAllowed');
        Mapping.Get(Mapping.ID);
        Mapping."Source Read Isolation" := Mapping."Source Read Isolation"::RepeatableRead;
        Mapping.Modify(false);
        Commit();
        Request := PostingRequest384(Mapping, 'postingNo', 'POST384');
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Request);
        MsgAssertRefused(Response, 'DeleteSourceNotAllowed');
        Mapping.Get(Mapping.ID);
        Mapping."Source Read Isolation" := Mapping."Source Read Isolation"::Default;
        Mapping.Modify(false);
        Commit();
        PostingCleanup384();
    end;

    /// <summary>AC5: missing, unknown, nested, duplicate-case and wrong types refuse by name before any target write.</summary>
    [Test]
    procedure AC384_AC5_ParameterContract()
    var
        Mapping: Record "Copy Table Mapping ori";
        Other: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        Request: JsonObject;
        Parameters: JsonObject;
        Response: JsonObject;
        Nested: JsonObject;
    begin
        PostingSetup384(Mapping, Other, false);
        Request := MsgConfirm(Mapping, 1);
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Request);
        MsgAssertRefused(Response, 'ParameterMissing');
        MsgAssertRefused(Response, 'postingNo');
        Request := PostingRequest384(Mapping, 'unused', 'ZX-SECRET384');
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Request);
        MsgAssertRefused(Response, 'ParameterUnknown');
        Parameters.Add('postingNo', 42);
        Request.Replace('parameters', Parameters);
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Request);
        MsgAssertRefused(Response, 'ParameterType');
        Clear(Parameters);
        Parameters.Add('postingNo', 'ZX-SECRET384');
        Parameters.Add('POSTINGNO', 'ZX-SECRET384');
        Request.Replace('parameters', Parameters);
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Request);
        MsgAssertRefused(Response, 'ParameterUnknown');
        Clear(Parameters);
        Nested.Add('value', 'ZX-SECRET384');
        Parameters.Add('postingNo', Nested);
        Request.Replace('parameters', Parameters);
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Request);
        MsgAssertRefused(Response, 'ParameterType');
        Assert.IsTrue(Target.IsEmpty(), 'No target writes from any invalid parameter');
        Request := PostingRequest384(Mapping, 'POSTINGNO', 'POST384');
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Request);
        MsgAssertSuccess(Response);
        Target.Get(1);
        Assert.AreEqual('POST384', Target.Value, 'Case-insensitive parameter');
        PostingCleanup384();
    end;

    /// <summary>AC6: Preview reports deletion scope without deleting, and Enqueue/Omit Commit without an owner refuse.</summary>
    [Test]
    procedure AC384_AC6_PreviewAndQueueRefusals()
    var
        Mapping: Record "Copy Table Mapping ori";
        Other: Record "Copy Table Mapping ori";
        Source: Record "Copy Marker Source ori";
        Target: Record "Copy Marker Target ori";
        Request: JsonObject;
        Response: JsonObject;
        Value: JsonToken;
    begin
        PostingSetup384(Mapping, Other, false);
        Request := PostingRequest384(Mapping, 'postingNo', 'POST384');
        Request.Add('level', 'trial');
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", Request);
        MsgAssertSuccess(Response);
        Assert.IsTrue(Response.Get('wouldDelete', Value), 'wouldDelete exists');
        Assert.AreEqual(1, Value.AsValue().AsInteger(), 'Deletion count uses expectedCount scope');
        Assert.IsTrue(Source.Get(1), 'Preview preserves source');
        Assert.IsTrue(Target.IsEmpty(), 'Preview does not write');
        Request := MsgConfirm(Mapping, 1);
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", Request);
        MsgAssertRefused(Response, 'DeleteSourceNotAllowed');
        Request := PostingRequest384(Mapping, 'postingNo', 'POST384');
        Response := MsgDispatchOmit("Message Type ori"::"Orchestrator.CopyMapping.Run", Request);
        MsgAssertRefused(Response, 'DeleteSourceNotAllowed');
        PostingCleanup384();
    end;

    /// <summary>AC6 (ruling 7849599866): Preview of a deleting mapping refuses AtomicLimit at every level, like Run.</summary>
    [Test]
    procedure AC384_AC6_PreviewAtomicLimit()
    var
        Mapping: Record "Copy Table Mapping ori";
        Other: Record "Copy Table Mapping ori";
        Setup: Record "Scheduler Setup ori";
        Source: Record "Copy Marker Source ori";
        Target: Record "Copy Marker Target ori";
        SourceRef: RecordRef;
        Request: JsonObject;
        Response: JsonObject;
        Levels: List of [Text];
        Level: Text;
        PreviousLimit: Integer;
    begin
        PostingSetup384(Mapping, Other, false);
        Levels.Add('schema');
        Levels.Add('simulate');
        Levels.Add('trial');
        CreateMapping(Mapping, Database::"Copy Marker Source ori", Database::"Copy Marker Target ori", 0, false);
        Mapping.Code := 'BIFT-384-U';
        Mapping.Atomic := true;
        Mapping."Delete Source After Copy" := true;
        Mapping.Modify(true);
        PostingParameterRule384(Mapping);
        Mapping.GetRecRefWithFilters(SourceRef);
        Assert.AreEqual(2, SourceRef.Count(), 'Unfiltered source is two rows');
        Setup.Get();
        PreviousLimit := Setup."Atomic Max Rows";
        Setup."Atomic Max Rows" := 1;
        Setup.Modify();
        Commit();
        foreach Level in Levels do begin
            Request := PostingRequest384(Mapping, 'postingNo', 'POST384');
            Request.Add('level', Level);
            Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", Request);
            MsgAssertRefused(Response, 'AtomicLimit');
        end;
        Setup."Atomic Max Rows" := PreviousLimit;
        Setup.Modify();
        Commit();
        Assert.IsTrue(Source.Get(1), 'Preview preserves source');
        Assert.IsTrue(Target.IsEmpty(), 'Preview does not write');
        PostingCleanup384();
    end;

    /// <summary>AC7: the same contract and rollback checks run with Icelandic captions/errors.</summary>
    [Test]
    procedure AC384_AC7_Icelandic()
    var
        SavedLanguage: Integer;
    begin
        SavedLanguage := GlobalLanguage();
        GlobalLanguage(1039);
        AC384_AC1_GroupCopiesThenDeletesChildrenFirst();
        AC384_AC2_SecondMemberValidationRollsBack();
        AC384_AC4_SourceChangedRollsBack();
        AC384_AC5_ParameterContract();
        AC384_AC6_PreviewAndQueueRefusals();
        AC384_AC5_TypedParametersAndParse();
        AC384_AC6_RuntimeShapesAndProtectedSource();
        AC384_AC6_VerifyRequiresGroup();
        AC384_AC2_DeferredDeletionFailureRollsBack();
        AC384_AC5_BindsEarlierMemberParameter();
        AC384_AC5_NumericParameterValueMap();
        AC384_AC7_ParameterRulePage();
        AC384_AC3_PostingRequiresTriggersAndValidate();
        AC384_AC3_UnchangedTargetRunsModifyTrigger();
        GlobalLanguage(SavedLanguage);
    end;

    local procedure PostingSetup384(var Header: Record "Copy Table Mapping ori"; var Lines: Record "Copy Table Mapping ori"; IncludeLines: Boolean)
    var
        Source: Record "Copy Marker Source ori";
        SourceLine: Record "Copy Marker Line Source ori";
    begin
        PostingCleanup384();
        Source."No." := 1;
        Source.Value := 'source';
        Source.Insert();
        Source."No." := 99;
        Source.Insert();
        CreateMapping(Header, Database::"Copy Marker Source ori", Database::"Copy Marker Target ori", 0, false);
        Header.Code := 'BIFT-384-H';
        Header.Atomic := true;
        Header."Delete Source After Copy" := true;
        Source.SetRange("No.", 1);
        Header.SetViewAsFilter(Source.GetView(false));
        Header.Modify(true);
        PostingParameterRule384(Header);
        if IncludeLines then begin
            SourceLine."No." := 1;
            SourceLine."Parent No." := 1;
            SourceLine.Value := 'line';
            SourceLine.Insert();
            SourceLine."No." := 99;
            SourceLine."Parent No." := 99;
            SourceLine.Insert();
            CreateMapping(Lines, Database::"Copy Marker Line Source ori", Database::"Copy Marker Line Target ori", 0, false);
            Lines.Code := 'BIFT-384-L';
            Lines.Atomic := true;
            Lines."Delete Source After Copy" := true;
            SourceLine.SetRange("No.", 1);
            Lines.SetViewAsFilter(SourceLine.GetView(false));
            Lines.Modify(true);
            PostingParameterRule384(Lines);
        end;
        Header.Get(Header.ID);
        if IncludeLines then
            Lines.Get(Lines.ID);
        Commit();
    end;

    local procedure PostingParameterRule384(Mapping: Record "Copy Table Mapping ori")
    var
        Rule: Record "Copy Field Rule ori";
    begin
        Rule.Get(Mapping.ID, 2);
        Rule."Source Field ID" := 0;
        Rule."Value Source" := Rule."Value Source"::Parameter;
        Rule."Parameter Name" := 'postingNo';
        Rule.Modify(true);
    end;

    local procedure PostingRequest384(Mapping: Record "Copy Table Mapping ori"; Name: Text; Value: Text) Request: JsonObject
    var
        Parameters: JsonObject;
    begin
        Request := MsgConfirm(Mapping, 1);
        Parameters.Add(Name, Value);
        Request.Add('parameters', Parameters);
    end;

    local procedure PostingGroup384(Header: Record "Copy Table Mapping ori"; Lines: Record "Copy Table Mapping ori"; LineValue: Text)
    var
        Step: Record "Playbook Step ori";
        Request: JsonObject;
    begin
        PlaybookLib.CreatePlaybook('BIFT-384');
        Request := PostingRequest384(Header, 'postingNo', 'POST384');
        PlaybookLib.AddStep('BIFT-384', 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.CopyMapping.Run", Format(Request), 0, '', 0);
        Request := PostingRequest384(Lines, 'postingNo', LineValue);
        PlaybookLib.AddStep('BIFT-384', 20, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.CopyMapping.Run", Format(Request), 0, '', 0);
        Step.Get('BIFT-384', 10);
        Step."Commit After Step" := false;
        Step."Next Step No. (Success)" := 0;
        Step."Next Step No. (Failure)" := 0;
        Step.Modify();
        Commit();
    end;

    local procedure PostingCleanup384()
    var
        Deletes: Codeunit "Copy Delete Registry ori";
        Parameters: Codeunit "Copy Parameters ori";
    begin
        Deletes.Reset();
        Parameters.Reset();
        PlaybookLib.Cleanup('BIFT-384');
        NativeCleanup();
    end;

    /// <summary>Configures the manual subscriber used to prove deletion order and deterministic SourceChanged.</summary>
    procedure PostingConfigure384(MappingId: Guid; Mutation: Integer)
    begin
        PostingMapping384 := MappingId;
        PostingMutation384 := Mutation;
        PostingDeleted384 := 0;
        PostingActive384 := true;
        PostingParentObserved384 := false;
    end;

    /// <summary>Returns actual delete-trigger invocations.</summary>
    procedure PostingGetDeleted384(): Integer
    begin
        exit(PostingDeleted384);
    end;

    /// <summary>Returns whether a later member observed the undeleted earlier source.</summary>
    procedure PostingGetObserved384(): Boolean
    begin
        exit(PostingParentObserved384);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Copy Marker Source ori", 'OnAfterDeleteEvent', '', false, false)]
    local procedure PostingHeaderDelete384(var Rec: Record "Copy Marker Source ori"; RunTrigger: Boolean)
    var
        Lines: Record "Copy Marker Line Source ori";
    begin
        if not PostingActive384 or not RunTrigger then
            exit;
        PostingDeleted384 += 1;
        Lines.SetRange("Parent No.", Rec."No.");
        Lines.DeleteAll(true);
        if PostingMutation384 = 4 then
            Error('ZX-LEAK-DELETE384');
    end;

    [EventSubscriber(ObjectType::Table, Database::"Copy Marker Line Source ori", 'OnAfterDeleteEvent', '', false, false)]
    local procedure PostingLineDelete384(var Rec: Record "Copy Marker Line Source ori"; RunTrigger: Boolean)
    begin
        if PostingActive384 and RunTrigger then
            PostingDeleted384 += 1;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Copy Marker Line Target ori", 'OnAfterInsertEvent', '', false, false)]
    local procedure PostingObserveParent384(var Rec: Record "Copy Marker Line Target ori"; RunTrigger: Boolean)
    var
        Source: Record "Copy Marker Source ori";
    begin
        if PostingActive384 and RunTrigger then begin
            PostingParentObserved384 := Source.Get(Rec."Parent No.");
            if (PostingMutation384 = 5) and PostingParentObserved384 then begin
                Source.Value := 'changed by child';
                Source.Modify(true);
            end;
        end;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Internal Copy Table ori", 'OnAfterCopyBatch', '', false, false)]
    local procedure PostingMutateSource384(MappingId: Guid; RunId: Guid; BatchNo: Integer)
    var
        Source: Record "Copy Marker Source ori";
    begin
        if not PostingActive384 or (MappingId <> PostingMapping384) or (not (PostingMutation384 in [1, 2, 3])) then
            exit;
        Source.Get(1);
        case PostingMutation384 of
            1: begin
                Source.Value := 'changed';
                Source.Modify(true);
            end;
            2: Source.Delete(false);
            3: begin
                Source.Init();
                Source."No." := 100;
                Source.Value := 'late';
                Source.Insert();
            end;
        end;
    end;
    /// <summary>AC5: numeric, Boolean, ISO date and Parse parameter values use the existing assignment path, including an empty source.</summary>
    [Test]
    procedure AC384_AC5_TypedParametersAndParse()
    var
        Mapping: Record "Copy Table Mapping ori";
        Rule: Record "Copy Field Rule ori";
        Source: Record "Test Copy Parse Source ori";
        Target: Record "Test Copy Parse Target ori";
        Parameters: Codeunit "Copy Parameters ori";
        Values: JsonObject;
        Request: JsonObject;
    begin
        Source.DeleteAll();
        Target.DeleteAll();
        Mapping.SetRange(Code, 'BIFT-384-T');
        Mapping.DeleteAll(true);
        Mapping.Reset();
        Mapping.Init();
        Mapping.ID := CreateGuid();
        Mapping.Code := 'BIFT-384-T';
        Mapping."Source Table ID" := Database::"Test Copy Parse Source ori";
        Mapping."Destination Table ID" := Database::"Test Copy Parse Target ori";
        Mapping.Insert(true);
        PostingTypedRule384(Mapping, 2, 'quantity', false);
        PostingTypedRule384(Mapping, 4, 'amount', false);
        PostingTypedRule384(Mapping, 5, 'date', false);
        PostingTypedRule384(Mapping, 8, 'enabled', false);
        PostingTypedRule384(Mapping, 11, 'description', false);
        Values.Add('quantity', 2147483647);
        Values.Add('amount', 1.25);
        Values.Add('date', '2026-12-19');
        Values.Add('enabled', true);
        Values.Add('description', PadStr('', 50, 'a'));
        Request.Add('parameters', Values);
        Commit();
        Parameters.Load(Request, Mapping.ID);
        Parameters.ValidateAssignments(Mapping.ID);
        Values.Replace('quantity', 1.5);
        Request.Replace('parameters', Values);
        Parameters.Load(Request, Mapping.ID);
        asserterror Parameters.ValidateAssignments(Mapping.ID);
        Assert.ExpectedError('ParameterType');
        Values.Replace('quantity', 1);
        Values.Replace('enabled', 'true');
        Request.Replace('parameters', Values);
        Parameters.Load(Request, Mapping.ID);
        asserterror Parameters.ValidateAssignments(Mapping.ID);
        Assert.ExpectedError('ParameterType');
        Values.Replace('enabled', false);
        Values.Replace('date', '19.12.2026');
        Request.Replace('parameters', Values);
        Parameters.Load(Request, Mapping.ID);
        asserterror Parameters.ValidateAssignments(Mapping.ID);
        Assert.ExpectedError('ParameterType');
        Values.Replace('date', '2026-12-19');
        Values.Replace('description', PadStr('', 51, 'a'));
        Request.Replace('parameters', Values);
        Parameters.Load(Request, Mapping.ID);
        asserterror Parameters.ValidateAssignments(Mapping.ID);
        Assert.ExpectedError('ParameterType');
        Values.Replace('description', 'ok');
        Values.Replace('quantity', '42');
        Rule.Get(Mapping.ID, 2);
        Rule.Transform := Rule.Transform::Parse;
        Rule.Modify(true);
        Commit();
        Request.Replace('parameters', Values);
        Parameters.Load(Request, Mapping.ID);
        Parameters.ValidateAssignments(Mapping.ID);
        Values.Replace('quantity', 42);
        Request.Replace('parameters', Values);
        Parameters.Load(Request, Mapping.ID);
        asserterror Parameters.ValidateAssignments(Mapping.ID);
        Assert.ExpectedError('ParameterType');
        Assert.IsTrue(Target.IsEmpty(), 'All type checks used temporary assignment, even with no source rows');
        Parameters.Reset();
        Mapping.Delete(true);
        Commit();
    end;

    local procedure PostingTypedRule384(Mapping: Record "Copy Table Mapping ori"; FieldNo: Integer; Name: Text; Parse: Boolean)
    var
        Rule: Record "Copy Field Rule ori";
    begin
        Rule.Init();
        Rule."Mapping ID" := Mapping.ID;
        Rule."Destination Field ID" := FieldNo;
        Rule."Value Source" := Rule."Value Source"::Parameter;
        Rule."Parameter Name" := CopyStr(Name, 1, MaxStrLen(Rule."Parameter Name"));
        if Parse then
            Rule.Transform := Rule.Transform::Parse;
        Rule.Insert(true);
    end;

    /// <summary>AC6: non-atomic override and Data Exchange source deletion refuse before any writes.</summary>
    [Test]
    procedure AC384_AC6_RuntimeShapesAndProtectedSource()
    var
        Mapping: Record "Copy Table Mapping ori";
        Other: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        Check: Codeunit "Copy Mapping Check ori";
        Request: JsonObject;
        Response: JsonObject;
    begin
        PostingSetup384(Mapping, Other, false);
        Request := PostingRequest384(Mapping, 'postingNo', 'POST384');
        Request.Add('atomic', false);
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Request);
        MsgAssertRefused(Response, 'DeleteSourceNotAllowed');
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", Request);
        MsgAssertRefused(Response, 'DeleteSourceNotAllowed');
        Mapping."Source Kind" := Mapping."Source Kind"::"Data Exchange Line";
        asserterror Check.CheckPostingConfiguration(Mapping);
        Assert.ExpectedError('DeleteSourceNotAllowed');
        Mapping."Source Kind" := Mapping."Source Kind"::Table;
        Mapping."Source Table ID" := Database::"Copy Table Mapping ori";
        asserterror Check.CheckPostingConfiguration(Mapping);
        Assert.ExpectedError('CopyPolicy');
        Mapping."Source Table ID" := Mapping."Destination Table ID";
        asserterror Check.CheckPostingConfiguration(Mapping);
        Assert.ExpectedError('DeleteSourceNotAllowed');
        Assert.IsTrue(Target.IsEmpty(), 'No target writes');
        PostingCleanup384();
    end;

    /// <summary>AC6: direct source insert/modify rights do not imply delete permission.</summary>
    [Test]
    procedure AC384_AC6_MissingDeletePermission()
    var
        Mapping: Record "Copy Table Mapping ori";
        Other: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Lower: Codeunit "Library - Lower Permissions";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
    begin
        PostingSetup384(Mapping, Other, false);
        Lower.StartLoggingNAVPermissions();
        Lower.SetExactPermissionSet('BIFROST Full ori');
        Lower.AddPermissionSet('BIFROST API ori');
        Lower.AddPermissionSet('BIFROST Orchestr ori');
        Lower.AddPermissionSet('BIFROST CopyExec ori');
        Lower.AddPermissionSet('Copy Source Edit ori');
        Lower.AddPermissionSet('Copy Marker Wr ori');
        Commit();
        asserterror Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Assert.ExpectedError('Policy');
        Lower.StopLoggingNAVPermissions();
        Lower.SetOutsideO365Scope();
        PostingCleanup384();
    end;

    /// <summary>Scope 9: Verify rejects a standalone posting copy and accepts the same mapping in a proper group.</summary>
    [Test]
    procedure AC384_AC6_VerifyRequiresGroup()
    var
        Mapping: Record "Copy Table Mapping ori";
        Lines: Record "Copy Table Mapping ori";
        Step: Record "Playbook Step ori";
        Verify: Codeunit "Playbook Verify Step ori";
        Findings: JsonArray;
        Text: Text;
    begin
        PostingSetup384(Mapping, Lines, true);
        PostingGroup384(Mapping, Lines, 'POST384');
        Step.Get('BIFT-384', 10);
        Verify.CheckStep(Step, Findings);
        Findings.WriteTo(Text);
        Assert.IsFalse(Text.Contains('CopyDeleteRequiresGroup'), 'First member may defer commit');
        Clear(Findings);
        Step.Get('BIFT-384', 20);
        Verify.CheckStep(Step, Findings);
        Findings.WriteTo(Text);
        Assert.IsFalse(Text.Contains('CopyDeleteRequiresGroup'), 'Last member may commit');
        Step.Get('BIFT-384', 10);
        Step."Commit After Step" := true;
        Step.Modify();
        Clear(Findings);
        Verify.CheckStep(Step, Findings);
        Findings.WriteTo(Text);
        Assert.IsTrue(Text.Contains('CopyDeleteRequiresGroup'), 'Standalone deleting copy refused');
        PostingCleanup384();
    end;

    /// <summary>AC1: a subscriber inserts a new source after the bounded read; it is never copied or deleted.</summary>
    [Test]
    procedure AC384_AC1_NewSourceAfterReadIsPreserved()
    var
        Mapping: Record "Copy Table Mapping ori";
        Other: Record "Copy Table Mapping ori";
        Source: Record "Copy Marker Source ori";
        Target: Record "Copy Marker Target ori";
        Bound: Codeunit "Data Copy Tests ori";
        Request: JsonObject;
        Response: JsonObject;
    begin
        PostingSetup384(Mapping, Other, false);
        Mapping."Source Table View" := '';
        Clear(Mapping."Source Table Filter");
        Mapping.Modify(true);
        // Only row 1 is in the initial source; the subscriber later adds row 100.
        Source.Get(99);
        Source.Delete(false);
        Commit();
        Request := PostingRequest384(Mapping, 'postingNo', 'POST384');
        Bound.PostingConfigure384(Mapping.ID, 3);
        BindSubscription(Bound);
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Request);
        UnbindSubscription(Bound);
        MsgAssertSuccess(Response);
        Assert.IsTrue(Source.Get(100), 'Late row remains');
        Assert.IsFalse(Target.Get(100), 'Late row was not copied');
        Assert.IsFalse(Source.Get(1), 'Copied row was deleted');
        PostingCleanup384();
    end;
    /// <summary>AC2/AC4: deferred delete trigger failure or an earlier source changed by a later member rolls the group back and logs the owning member.</summary>
    [Test]
    procedure AC384_AC2_DeferredDeletionFailureRollsBack()
    var
        Mode: Integer;
    begin
        for Mode := 4 to 5 do
            PostingDeferredFailure384(Mode);
    end;

    local procedure PostingDeferredFailure384(Mode: Integer)
    var
        Header: Record "Copy Table Mapping ori";
        Lines: Record "Copy Table Mapping ori";
        Source: Record "Copy Marker Source ori";
        SourceLine: Record "Copy Marker Line Source ori";
        Target: Record "Copy Marker Target ori";
        TargetLine: Record "Copy Marker Line Target ori";
        Instance: Record "Playbook Instance ori";
        Log: Record "Playbook Step Log ori";
        Bound: Codeunit "Data Copy Tests ori";
        Deletes: Codeunit "Copy Delete Registry ori";
        InstanceId: Guid;
        Expected: Text;
    begin
        PostingSetup384(Header, Lines, true);
        PostingGroup384(Header, Lines, 'POST384');
        Bound.PostingConfigure384(Header.ID, Mode);
        BindSubscription(Bound);
        PlaybookLib.RunPlaybook('BIFT-384', InstanceId);
        UnbindSubscription(Bound);
        Assert.IsFalse(Deletes.IsActive(), 'Registry cleared after group rollback');
        Instance.Get(InstanceId);
        Assert.AreEqual(Instance.Status::Failed, Instance.Status, 'Deferred failure fails the group');
        Assert.IsTrue(Target.IsEmpty(), 'Header target rolled back');
        Assert.IsTrue(TargetLine.IsEmpty(), 'Line target rolled back');
        Assert.IsTrue(Source.Get(1), 'Header source remains');
        Assert.IsTrue(SourceLine.Get(1), 'Child deletion rolled back');
        Log.SetRange("Instance ID", InstanceId);
        Log.SetRange("Step No.", 10);
        Assert.IsTrue(Log.FindFirst(), 'Failure names the header member, not the final child');
        Expected := 'Trigger';
        if Mode = 5 then
            Expected := 'SourceChanged';
        Assert.IsTrue(Log."Error Text".Contains(Expected), 'Coded deferred failure');
        Assert.IsFalse(Log."Error Text".Contains('ZX-LEAK'), 'Subscriber text is redacted');
        PostingCleanup384();
    end;

    /// <summary>AC5: the next member resolves a parameter from the earlier response before its own preflight.</summary>
    [Test]
    procedure AC384_AC5_BindsEarlierMemberParameter()
    var
        Header: Record "Copy Table Mapping ori";
        Lines: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Line Target ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Step: Record "Playbook Step ori";
        Instance: Record "Playbook Instance ori";
        InstanceId: Guid;
    begin
        PostingSetup384(Header, Lines, true);
        PostingGroup384(Header, Lines, '@10.runId');
        Step.Get('BIFT-384', 10);
        Step."Result Log Paths" := 'runId';
        Step.Modify();
        Commit();
        PlaybookLib.RunPlaybook('BIFT-384', InstanceId);
        Instance.Get(InstanceId);
        Assert.AreEqual(Instance.Status::Completed, Instance.Status, 'Resolved member parameter succeeds');
        Target.Get(1);
        CopyRun.SetRange("Mapping ID", Header.ID);
        CopyRun.FindFirst();
        Assert.AreEqual(Format(CopyRun.ID, 0, 4), Target.Value, 'Earlier response bound through nested parameters');
        PostingCleanup384();
    end;
    /// <summary>AC5: a numeric parameter follows ValueMap scalar conversion; it is not incorrectly forced to text.</summary>
    [Test]
    procedure AC384_AC5_NumericParameterValueMap()
    var
        Mapping: Record "Copy Table Mapping ori";
        Other: Record "Copy Table Mapping ori";
        Rule: Record "Copy Field Rule ori";
        ValueMap: Record "Copy Value Map ori";
        Entry: Record "Copy Value Map Entry ori";
        Target: Record "Copy Marker Target ori";
        Values: JsonObject;
        Request: JsonObject;
        Response: JsonObject;
    begin
        PostingSetup384(Mapping, Other, false);
        ValueMap."Mapping ID" := Mapping.ID;
        ValueMap.Code := 'NUM384';
        ValueMap.Insert(true);
        Entry."Mapping ID" := Mapping.ID;
        Entry.Code := ValueMap.Code;
        Entry."From" := '1.25';
        Entry."To" := 'mapped';
        Entry.Insert(true);
        Rule.Get(Mapping.ID, 2);
        Rule.Transform := Rule.Transform::ValueMap;
        Rule."Value Map Code" := ValueMap.Code;
        Rule.Modify(true);
        Mapping.Get(Mapping.ID);
        Commit();
        Values.Add('postingNo', 1.25);
        Request := MsgConfirm(Mapping, 1);
        Request.Add('parameters', Values);
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Request);
        MsgAssertSuccess(Response);
        Target.Get(1);
        Assert.AreEqual('mapped', Target.Value, 'Numeric scalar follows the normal ValueMap path');
        PostingCleanup384();
    end;

    /// <summary>AC7: changing Value Source on the real rule page clears the source field before a parameter is entered.</summary>
    [Test]
    procedure AC384_AC7_ParameterRulePage()
    var
        Mapping: Record "Copy Table Mapping ori";
        Other: Record "Copy Table Mapping ori";
        Rule: Record "Copy Field Rule ori";
        RulePage: TestPage "Copy Fields Mapping ori";
    begin
        PostingSetup384(Mapping, Other, false);
        Rule.Get(Mapping.ID, 2);
        Rule."Value Source" := Rule."Value Source"::Field;
        Rule."Parameter Name" := '';
        Rule."Source Field ID" := 2;
        Rule.Modify(true);
        RulePage.OpenEdit();
        RulePage.GoToRecord(Rule);
        RulePage."Value Source".SetValue(Rule."Value Source"::Parameter);
        RulePage."Parameter Name".SetValue('postingNo');
        RulePage.Close();
        Rule.Get(Mapping.ID, 2);
        Assert.AreEqual(0, Rule."Source Field ID", 'Selecting Parameter clears the source field');
        Assert.AreEqual('postingNo', Rule."Parameter Name", 'Parameter name saved through the page');
        PostingCleanup384();
    end;
    /// <summary>AC3: posting cannot bypass Validate, insert/modify triggers, or a field rule validation override.</summary>
    [Test]
    procedure AC384_AC3_PostingRequiresTriggersAndValidate()
    var
        Mapping: Record "Copy Table Mapping ori";
        Other: Record "Copy Table Mapping ori";
        Rule: Record "Copy Field Rule ori";
        Target: Record "Copy Marker Target ori";
        Response: JsonObject;
    begin
        PostingSetup384(Mapping, Other, false);
        Mapping."Validate Fields" := false;
        asserterror Mapping.Modify(true);
        Assert.ExpectedError('DeleteSourceNotAllowed');
        Mapping.Get(Mapping.ID);
        Mapping."Run Insert Trigger" := false;
        asserterror Mapping.Modify(true);
        Assert.ExpectedError('DeleteSourceNotAllowed');
        Mapping.Get(Mapping.ID);
        Mapping."Run Modify Trigger" := false;
        asserterror Mapping.Modify(true);
        Assert.ExpectedError('DeleteSourceNotAllowed');
        Mapping.Get(Mapping.ID);
        Rule.Get(Mapping.ID, 2);
        Rule."Validate Field" := Rule."Validate Field"::No;
        asserterror Rule.Modify(true);
        Assert.ExpectedError('DeleteSourceNotAllowed');
        Mapping."Validate Fields" := false;
        Mapping.Modify(false);
        Commit();
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", PostingRequest384(Mapping, 'postingNo', 'POST384'));
        MsgAssertRefused(Response, 'DeleteSourceNotAllowed');
        Assert.IsTrue(Target.IsEmpty(), 'Raw stored bypass refused before target writes');
        Mapping.Get(Mapping.ID);
        Mapping."Validate Fields" := true;
        Mapping.Modify(false);
        Commit();
        PostingCleanup384();
    end;
    /// <summary>AC3: a posting upsert still validates and runs Modify when its mapped values already match the target.</summary>
    [Test]
    procedure AC384_AC3_UnchangedTargetRunsModifyTrigger()
    var
        Mapping: Record "Copy Table Mapping ori";
        Other: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        Response: JsonObject;
    begin
        PostingSetup384(Mapping, Other, false);
        Target."No." := 1;
        Target.Value := 'POST384';
        Target.Insert(false);
        Commit();
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", PostingRequest384(Mapping, 'postingNo', 'POST384'));
        MsgAssertSuccess(Response);
        Target.Get(1);
        Assert.IsTrue(Target.Validated, 'Validate side effect is persisted even when the mapped value matched');
        Assert.AreEqual(1, Target."Modify Marker", 'Posting always runs the existing target modify trigger');
        PostingCleanup384();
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
        ExchCleanup();
        ExchCreateDef('T353G414', false, 'LINE', 4);
        ExchCreateLineDef('T353G414', 'OTHER', 4);
        EntryNo := ExchNewEntry('T353G414', false);
        LineNumbers.AddRange(1, 2, 3, 7, 8, 500, 501, 10000, 20000, 2147483647);
        foreach LineNo in LineNumbers do begin
            ExchField(EntryNo, 'LINE', LineNo, 1, '', '', 'G414-' + Format(LineNo, 0, 9));
            ExchField(EntryNo, 'LINE', LineNo, 2, '', '', 'Name ' + Format(LineNo, 0, 9));
            ExchField(EntryNo, 'LINE', LineNo, 3, '', '', 'City ' + Format(LineNo, 0, 9));
        end;
        ExchField(EntryNo, 'OTHER', 4, 1, '', '', 'OTHER-4');
        ExchField(EntryNo, 'OTHER', 9000, 1, '', '', 'OTHER-9000');
        ExchMapping(Mapping, 'T353G414', 'T353G414', 'LINE');
        ExchRule(Mapping, 1, 1, 0, '', '');
        ExchRule(Mapping, 2, 3, 0, '', '');
        ExchRule(Mapping, 3, 4, 0, '', '');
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
        ExchCleanup();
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
        ExchCleanup();
        ExchCreateDef('T353E414', false, 'LINE', 4);
        ExchCreateLineDef('T353E414', 'OTHER', 4);
        EmptyEntry := ExchNewEntry('T353E414', false);
        ExchField(EmptyEntry, 'OTHER', 1, 1, '', '', 'OTHER-1');
        ExactEntry := ExchNewEntry('T353E414', false);
        for LineNo := 1 to 6 do
            ExchField(ExactEntry, 'LINE', LineNo, 1, '', '', 'E414-' + Format(LineNo));
        ExchMapping(Mapping, 'T353E414', 'T353E414', 'LINE');
        ExchRule(Mapping, 1, 1, 0, '', '');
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
        ExchCleanup();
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
        CreateMapping(Mapping, Database::"Copy Marker Source ori", Database::"Copy Marker Target ori", 0, false);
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

    /// <summary>#407 AC1/AC4: Remaining Amount and Remaining Amt. (LCY) of open, partly paid and closed entries arrive; one FlowField feeds two targets; atomic and non-atomic.</summary>
    [Test]
    procedure AC407_AC1_RemainingAmountOpenPartlyClosed()
    var
        Mapping: Record "Copy Table Mapping ori";
    begin
        Setup407Vendor(Mapping, 3);
        Run407Vendor(Mapping, true, 3);
        Setup407Vendor(Mapping, 3);
        Run407Vendor(Mapping, false, 3);
        Cleanup407();
    end;

    /// <summary>#407 AC4: 1 000 rows with FlowFields in several ID batches, exact values and counts.</summary>
    [Test]
    procedure AC407_AC4_ThousandRowsFlowFields()
    var
        Mapping: Record "Copy Table Mapping ori";
    begin
        Setup407Vendor(Mapping, 1000);
        Mapping."Batch Size" := 300;
        Mapping.Modify(true);
        Commit();
        Run407Vendor(Mapping, true, 1000);
        Cleanup407();
    end;

    /// <summary>#407 AC2: the Date Filter FlowFilter reaches the RecordRef that reads the values (100 at the cutoff, 140 unfiltered), atomic and non-atomic; the check shows it.</summary>
    [Test]
    procedure AC407_AC2_CustomerNetChangeDateFilter()
    begin
        Run407Customer(true);
        Run407Customer(false);
        Cleanup407();
    end;

    /// <summary>#407 review: adding FlowFilters keeps the ordinary row filter, so a one-row mapping is counted as one row against a bound of 1.</summary>
    [Test]
    procedure AC407_FilteredAtomicBoundKeepsRowFilter()
    var
        Mapping: Record "Copy Table Mapping ori";
        Vle: Record "Vendor Ledger Entry";
        Setup: Record "Scheduler Setup ori";
        Engine: Codeunit "Internal Copy Table ori";
        HadSetup: Boolean;
        OldMax: Integer;
    begin
        Setup407Vendor(Mapping, 3);
        Vle.SetRange("Vendor No.", 'ZX407V');
        Vle.SetRange("Document No.", 'ZX407-1');
        Mapping.Get(Mapping.ID);
        Mapping.SetViewAsFilter(Vle.GetView(false));
        Mapping.Modify(true);
        HadSetup := Setup.Get();
        OldMax := Setup."Atomic Max Rows";
        Setup."Atomic Max Rows" := 1;
        if HadSetup then
            Setup.Modify(false)
        else
            Setup.Insert(false);
        Mapping.Get(Mapping.ID);
        Assert.AreEqual(1, Engine.AtomicSourceCount(Mapping), 'Only the filtered row is counted');
        Setup."Atomic Max Rows" := OldMax;
        if HadSetup then
            Setup.Modify(false)
        else
            Setup.Delete(false);
        Cleanup407();
    end;

    /// <summary>#407 review: replacing only the saved FlowFilter changes the configuration, so Version increases and an earlier preview is stale.</summary>
    [Test]
    procedure AC407_FlowFilterReplacementBumpsVersion()
    var
        Mapping: Record "Copy Table Mapping ori";
        Customer: Record Customer;
        OldVersion: Integer;
    begin
        Cleanup407();
        NewMapping407(Mapping, 'BIFT-407-C', Database::Customer);
        Add407Rule(Mapping, 1, 1);
        Customer.SetRange("No.", 'ZX407C');
        Customer.SetFilter("Date Filter", '..%1', 20261130D);
        Mapping.SetViewAsFilter(Customer.GetView(false));
        Mapping.Modify(true);
        Commit();
        Mapping.Get(Mapping.ID);
        OldVersion := Mapping.Version;
        Customer.SetRange("Date Filter");
        Mapping.SetViewAsFilter(Customer.GetView(false));
        Mapping.Modify(true);
        Mapping.Get(Mapping.ID);
        Assert.IsTrue(Mapping.Version > OldVersion, 'Version increases when only the FlowFilter is replaced');
        Cleanup407();
    end;

    /// <summary>#407 review: the source lookup of the rule page offers a FlowField and saves it; the destination lookup offers Normal fields only.</summary>
    [Test]
    [HandlerFunctions('FieldLookup407Handler')]
    procedure AC407_SourceLookupOffersFlowFields()
    var
        Mapping: Record "Copy Table Mapping ori";
        Rule: Record "Copy Field Rule ori";
        RulePage: TestPage "Copy Fields Mapping ori";
        RemainingAmountNo: Integer;
    begin
        Cleanup407();
        NewMapping407(Mapping, 'BIFT-407-L', Database::"Vendor Ledger Entry");
        Add407Rule(Mapping, FieldNo407(Database::"Vendor Ledger Entry", 'Inv. Discount (LCY)'), 12);
        Commit();
        RemainingAmountNo := FieldNo407(Database::"Vendor Ledger Entry", 'Remaining Amount');
        Rule.Get(Mapping.ID, 12);
        RulePage.OpenEdit();
        RulePage.GoToRecord(Rule);

        Lookup407TableNo := Database::"Vendor Ledger Entry";
        Lookup407FieldNo := RemainingAmountNo;
        RulePage."Source Field ID".Lookup();
        Assert.IsTrue(Lookup407Found, 'The source lookup offers the FlowField Remaining Amount');
        RulePage."Source Field ID".AssertEquals(RemainingAmountNo);

        Lookup407TableNo := Database::"Test Copy Parse Target ori";
        Lookup407FieldNo := 14;
        RulePage."Destination Field ID".Lookup();
        Assert.IsFalse(Lookup407Found, 'The destination lookup does not offer a FlowField');
        RulePage.Close();

        Rule.Get(Mapping.ID, 12);
        Assert.AreEqual(RemainingAmountNo, Rule."Source Field ID", 'The FlowField chosen in the lookup is saved as the source field');
        Cleanup407();
    end;

    /// <summary>Selects the field under test in the field lookup when it is offered, and cancels when it is not.</summary>
    [ModalPageHandler]
    procedure FieldLookup407Handler(var FieldSelection: TestPage "Copy Tbl. Fields Selection ori")
    begin
        Lookup407Found := FieldSelection.GoToKey(Lookup407TableNo, Lookup407FieldNo);
        if Lookup407Found then
            FieldSelection.OK().Invoke()
        else
            FieldSelection.Cancel().Invoke();
    end;

    /// <summary>#407 AC3: a FlowField is still refused as a destination.</summary>
    [Test]
    procedure AC407_AC3_FlowFieldDestinationRefused()
    var
        Mapping: Record "Copy Table Mapping ori";
        Rule: Record "Copy Field Rule ori";
    begin
        Cleanup407();
        Clear(Mapping);
        Mapping.Init();
        Mapping.ID := CreateGuid();
        Mapping.Code := 'BIFT-407-D';
        Mapping."Source Table ID" := Database::"Vendor Ledger Entry";
        Mapping."Destination Table ID" := Database::"Test Copy Parse Target ori";
        Mapping.Insert(true);
        Rule.Init();
        Rule."Mapping ID" := Mapping.ID;
        Rule."Destination Field ID" := 14;
        Rule."Source Field ID" := FieldNo407(Database::"Vendor Ledger Entry", 'Document No.');
        asserterror Rule.Insert(true);
        Assert.ExpectedError('R1-field');
    end;

    local procedure FieldNo407(TableNo: Integer; FieldName: Text): Integer
    var
        TableField: Record Field;
    begin
        TableField.SetRange(TableNo, TableNo);
        TableField.SetRange(FieldName, FieldName);
        TableField.FindFirst();
        exit(TableField."No.");
    end;

    local procedure Add407Rule(Mapping: Record "Copy Table Mapping ori"; SourceFieldNo: Integer; DestinationFieldNo: Integer)
    var
        Rule: Record "Copy Field Rule ori";
    begin
        Rule.Init();
        Rule."Mapping ID" := Mapping.ID;
        Rule."Destination Field ID" := DestinationFieldNo;
        Rule."Source Field ID" := SourceFieldNo;
        Rule.Insert(true);
    end;

    local procedure NewMapping407(var Mapping: Record "Copy Table Mapping ori"; MappingCode: Code[20]; SourceTableNo: Integer)
    begin
        Clear(Mapping);
        Mapping.Init();
        Mapping.ID := CreateGuid();
        Mapping.Code := MappingCode;
        Mapping."Source Table ID" := SourceTableNo;
        Mapping."Destination Table ID" := Database::"Test Copy Parse Target ori";
        Mapping."Conflict Mode" := Mapping."Conflict Mode"::InsertOrModify;
        Mapping.Insert(true);
    end;

    local procedure Add407Dvle(var DvleNo: Integer; VleNo: Integer; Amount: Decimal)
    var
        Dvle: Record "Detailed Vendor Ledg. Entry";
    begin
        DvleNo += 1;
        Dvle.Init();
        Dvle."Entry No." := DvleNo;
        Dvle."Vendor Ledger Entry No." := VleNo;
        Dvle."Vendor No." := 'ZX407V';
        Dvle."Posting Date" := 20261201D;
        Dvle.Amount := Amount;
        Dvle."Amount (LCY)" := Amount;
        Dvle.Insert(false);
    end;

    local procedure Setup407Vendor(var Mapping: Record "Copy Table Mapping ori"; Rows: Integer)
    var
        Vle: Record "Vendor Ledger Entry";
        Dvle: Record "Detailed Vendor Ledg. Entry";
        Index: Integer;
        VleNo: Integer;
        DvleNo: Integer;
    begin
        Cleanup407();
        if Vle.FindLast() then
            VleNo := Vle."Entry No.";
        if Dvle.FindLast() then
            DvleNo := Dvle."Entry No.";
        for Index := 1 to Rows do begin
            VleNo += 1;
            Vle.Init();
            Vle."Entry No." := VleNo;
            Vle."Vendor No." := 'ZX407V';
            Vle."Document No." := CopyStr('ZX407-' + Format(Index), 1, MaxStrLen(Vle."Document No."));
            Vle.Open := Index mod 3 <> 0;
            Vle.Insert(false);
            Add407Dvle(DvleNo, VleNo, -100);
            if Index mod 3 = 2 then
                Add407Dvle(DvleNo, VleNo, 40);
            if Index mod 3 = 0 then
                Add407Dvle(DvleNo, VleNo, 100);
        end;
        NewMapping407(Mapping, 'BIFT-407-V', Database::"Vendor Ledger Entry");
        Add407Rule(Mapping, FieldNo407(Database::"Vendor Ledger Entry", 'Document No.'), 1);
        Add407Rule(Mapping, FieldNo407(Database::"Vendor Ledger Entry", 'Remaining Amount'), 4);
        Add407Rule(Mapping, FieldNo407(Database::"Vendor Ledger Entry", 'Remaining Amt. (LCY)'), 12);
        Add407Rule(Mapping, FieldNo407(Database::"Vendor Ledger Entry", 'Remaining Amount'), 13);
        Vle.Reset();
        Vle.SetRange("Vendor No.", 'ZX407V');
        Mapping.SetViewAsFilter(Vle.GetView(false));
        Mapping.Modify(true);
        Commit();
    end;

    local procedure Run407Vendor(var Mapping: Record "Copy Table Mapping ori"; Atomic: Boolean; Rows: Integer)
    var
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Target: Record "Test Copy Parse Target ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
        Index: Integer;
        Expected: Decimal;
        Checked: Integer;
    begin
        Target.DeleteAll();
        Mapping.Get(Mapping.ID);
        Mapping.Atomic := Atomic;
        Mapping.Modify(true);
        Commit();
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Copy completes');
        Assert.AreEqual(Rows, CopyRun.Inserted, 'Every row is inserted');
        Assert.AreEqual(Rows, Target.Count(), 'Every row arrives');
        for Index := 1 to Rows do begin
            Target.Get(CopyStr('ZX407-' + Format(Index), 1, MaxStrLen(Target.Code)));
            case Index mod 3 of
                1:
                    Expected := -100;
                2:
                    Expected := -60;
                0:
                    Expected := 0;
            end;
            Assert.AreEqual(Expected, Target."Decimal Value", 'Remaining Amount of row ' + Format(Index));
            Assert.AreEqual(Expected, Target."Decimal Value 2", 'Remaining Amt. (LCY) of row ' + Format(Index));
            Assert.AreEqual(Expected, Target."Decimal Value 3", 'Same FlowField mapped twice, row ' + Format(Index));
            Checked += 1;
        end;
        Assert.AreEqual(Rows, Checked, 'Every value was checked');
    end;

    local procedure Run407Customer(Atomic: Boolean)
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Customer: Record Customer;
        Dcle: Record "Detailed Cust. Ledg. Entry";
        Target: Record "Test Copy Parse Target ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
        Response: JsonObject;
        Request: JsonObject;
        Token: JsonToken;
        Checks: JsonObject;
        Text: Text;
        DcleNo: Integer;
    begin
        Cleanup407();
        Customer.Init();
        Customer."No." := 'ZX407C';
        Customer.Insert(false);
        if Dcle.FindLast() then
            DcleNo := Dcle."Entry No.";
        Add407Dcle(DcleNo, 20261101D, 100);
        Add407Dcle(DcleNo, 20261215D, 40);
        NewMapping407(Mapping, 'BIFT-407-C', Database::Customer);
        Add407Rule(Mapping, 1, 1);
        Add407Rule(Mapping, FieldNo407(Database::Customer, 'Net Change'), 4);
        Customer.Reset();
        Customer.SetRange("No.", 'ZX407C');
        Customer.SetFilter("Date Filter", '..%1', 20261130D);
        Mapping.SetViewAsFilter(Customer.GetView(false));
        Mapping.Atomic := Atomic;
        Mapping.Modify(true);
        Commit();
        Mapping.Get(Mapping.ID);
        Assert.IsTrue(Mapping.GetFiltersAsTextDisplay().Contains('Date'), 'The saved mapping shows the FlowFilter');
        Request := MsgConfirm(Mapping, 1);
        Request.Add('level', 'schema');
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", Request);
        Response.WriteTo(Text);
        Assert.IsTrue(Response.Get('checks', Token), Text);
        Checks := Token.AsObject();
        Checks.WriteTo(Text);
        Assert.IsTrue(Text.Contains('Net Change'), 'The check names the calculated source field');
        Assert.IsTrue(Text.Contains('Date Filter'), 'The check shows the FlowFilter');
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Filtered copy completes');
        Target.Get('ZX407C');
        Assert.AreEqual(100, Target."Decimal Value", 'Balance at the cutoff');
        Target.DeleteAll();
        Customer.Reset();
        Customer.SetRange("Date Filter");
        Customer.SetRange("No.", 'ZX407C');
        Assert.AreEqual('', Customer.GetFilter("Date Filter"), 'The Date Filter is cleared before it is saved');
        Mapping.Get(Mapping.ID);
        Mapping.SetViewAsFilter(Customer.GetView(false));
        Mapping.Modify(true);
        Commit();
        Mapping.Get(Mapping.ID);
        Assert.IsFalse(Mapping.GetFiltersAsTextDisplay().Contains('Date'), 'The reloaded mapping has no Date Filter: ' + Mapping.GetFiltersAsTextDisplay());
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Unfiltered copy completes');
        Target.Get('ZX407C');
        Assert.AreEqual(140, Target."Decimal Value", 'Unfiltered net change');
        Cleanup407();
    end;

    local procedure Add407Dcle(var DcleNo: Integer; PostingDate: Date; Amount: Decimal)
    var
        Dcle: Record "Detailed Cust. Ledg. Entry";
    begin
        DcleNo += 1;
        Dcle.Init();
        Dcle."Entry No." := DcleNo;
        Dcle."Customer No." := 'ZX407C';
        Dcle."Posting Date" := PostingDate;
        Dcle."Entry Type" := Dcle."Entry Type"::"Initial Entry";
        Dcle.Amount := Amount;
        Dcle."Amount (LCY)" := Amount;
        Dcle.Insert(false);
    end;

    local procedure Cleanup407()
    var
        Mapping: Record "Copy Table Mapping ori";
        Vle: Record "Vendor Ledger Entry";
        Dvle: Record "Detailed Vendor Ledg. Entry";
        Dcle: Record "Detailed Cust. Ledg. Entry";
        Customer: Record Customer;
        Target: Record "Test Copy Parse Target ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Issue: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori";
        KeyMap: Record Origo.Bifrost.Orchestrator."Copy Key Map ori";
    begin
        Mapping.SetFilter(Code, 'BIFT-407-*');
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
        Target.DeleteAll();
        Vle.SetRange("Vendor No.", 'ZX407V');
        Vle.DeleteAll(false);
        Dvle.SetRange("Vendor No.", 'ZX407V');
        Dvle.DeleteAll(false);
        Dcle.SetRange("Customer No.", 'ZX407C');
        Dcle.DeleteAll(false);
        if Customer.Get('ZX407C') then
            Customer.Delete(false);
        Commit();
    end;
}
