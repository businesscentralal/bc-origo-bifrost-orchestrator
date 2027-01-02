namespace Origo.Bifrost.Orchestrator.Test;

using Microsoft.Foundation.NoSeries;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.Setup;
using Microsoft.Purchases.Vendor;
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
/// #353/#354 Copy Table from a Data Exchange source.
/// Also holds the fixtures, assertions, manual measuring procedures and event subscribers that the other Data Copy test
/// codeunits (96408, 96424, 96455, 96459, 96470, 96475) use. Bind an instance to activate the subscribers.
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
        Checks500: Integer;
        ForeignEntryNo: Integer;
        BoundaryEntryNo: Integer;
        MeasureRunNumber: Integer;
        Poll356Tok: Label 'BIFT-356-PB', Locked = true;
        WasActivatedByTest: Boolean;
        LoggedSetupTables: Text;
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
        NativeSensitiveLookupField: Boolean;
        NativeUnlistedSession: Boolean;
        NativeCompetingCalls: Integer;
        ClassifierFailure: Boolean;
        BoundaryFailure: Boolean;
        BoundaryArmed: Boolean;
        ProtectedFixture: Boolean;
        InsertEvents: Integer;
        ModifyEvents: Integer;
        ValidateEvents: Integer;
        PostingMapping384: Guid;
        PostingMutation384: Integer;
        PostingDeleted384: Integer;
        PostingActive384: Boolean;
        PostingParentObserved384: Boolean;

    internal procedure InsertLegacyLine(MappingId: Guid; SourceFieldNo: Integer; DestinationFieldNo: Integer; TransformCode: Code[20])
    var
        // #301: the test exercises the Pending Copy Field Mapping table (AL0432; removal #332).
#pragma warning disable AL0432
        Legacy: Record "Copy Field Mapping ori";
#pragma warning restore AL0432
    begin
        Legacy.Init();
        Legacy."Copy Table Mapping ID" := MappingId;
        Legacy."Source Field ID" := SourceFieldNo;
        Legacy."Destination Field ID" := DestinationFieldNo;
        Legacy."Transformation Rule" := TransformCode;
        Legacy.Insert(false);
    end;

    internal procedure SaveAndRemoveFieldRulesTag(var Saved: RecordRef)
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

    internal procedure RestoreFieldRulesTag(var Saved: RecordRef)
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

    internal procedure OpenFieldRulesTag(var Tag: RecordRef)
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

    internal procedure CountModifications(Code: Code[20]): Integer
    var
        ChangeLogEntry: Record "Change Log Entry";
    begin
        ChangeLogEntry.SetRange("Table No.", Database::"Test Copy Child ori");
        ChangeLogEntry.SetRange("Primary Key Field 1 Value", Code);
        ChangeLogEntry.SetRange("Type of Change", ChangeLogEntry."Type of Change"::Modification);
        exit(ChangeLogEntry.Count());
    end;

    /// <summary>Removes mappings and coverage that an earlier failed test in this codeunit may have left behind.</summary>
    internal procedure ResetFixtures()
    var
        Mapping: Record "Copy Table Mapping ori";
    begin
        Mapping.SetFilter("Source Table ID", '%1|%2', Database::"Test Copy Parent ori", Database::"Test Copy Child ori");
        DeleteFixtureMappings(Mapping);
        RemoveCoverage(Database::"Test Copy Parent ori");
        RemoveCoverage(Database::"Test Copy Child ori");
    end;

    internal procedure RunCopyTask()
    var
        CopyTask: Codeunit "Copy Table Task ori";
    begin
        CopyTask.StartDataTransfer();
    end;

    internal procedure NewPrefix(): Code[10]
    begin
        exit(CopyStr('D' + DelChr(Format(CreateGuid(), 0, 4), '=', '{}-'), 1, 8) + '-');
    end;

    internal procedure InsertParent(Code: Code[20]; Description: Text[100]; Amount: Decimal)
    var
        Parent: Record "Test Copy Parent ori";
    begin
        Parent.Init();
        Parent.Code := Code;
        Parent.Description := Description;
        Parent.Amount := Amount;
        Parent.Insert(true);
    end;

    internal procedure CreateMapping(var Mapping: Record "Copy Table Mapping ori"; SourceTableId: Integer; DestinationTableId: Integer; ParentSourceTableId: Integer; ManualCopy: Boolean)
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

    internal procedure SetPrefixFilter(var Mapping: Record "Copy Table Mapping ori"; Prefix: Code[10])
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

    internal procedure ClearDestination(Mapping: Record "Copy Table Mapping ori"; SourceFieldNo: Integer)
    var
        FieldMapping: Record "Copy Field Rule ori";
    begin
        FieldMapping.Get(Mapping.ID, SourceFieldNo);
        FieldMapping.Delete(true);
    end;

    internal procedure SetRule(Mapping: Record "Copy Table Mapping ori"; SourceFieldNo: Integer; RuleCode: Code[20])
    var
        FieldMapping: Record "Copy Field Rule ori";
    begin
        FieldMapping.Get(Mapping.ID, SourceFieldNo);
        FieldMapping.Transform := FieldMapping.Transform::BCRule;
        FieldMapping."BC Transformation Rule" := RuleCode;
        FieldMapping.Modify(true);
    end;

    internal procedure CreateSwapRule(): Code[20]
    var
        TransformationRule: Record "Transformation Rule";
    begin
        TransformationRule.Init();
        TransformationRule.Code := CopyStr('SWAP' + DelChr(Format(CreateGuid(), 0, 4), '=', '{}-'), 1, MaxStrLen(TransformationRule.Code));
        TransformationRule."Transformation Type" := TransformationRule."Transformation Type"::"Swap Amount Sign ori";
        TransformationRule.Insert(false);
        exit(TransformationRule.Code);
    end;

    internal procedure DeleteRule(RuleCode: Code[20])
    var
        TransformationRule: Record "Transformation Rule";
    begin
        if TransformationRule.Get(RuleCode) then
            TransformationRule.Delete(false);
    end;

    internal procedure CreateTemplate(TableId: Integer; FieldId: Integer; DefaultValue: Text[250]): Code[10]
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

    internal procedure DeleteTemplate(TemplateCode: Code[10])
    var
        ConfigTemplateHeader: Record "Config. Template Header";
        ConfigTemplateLine: Record "Config. Template Line";
    begin
        ConfigTemplateLine.SetRange("Data Template Code", TemplateCode);
        ConfigTemplateLine.DeleteAll(false);
        if ConfigTemplateHeader.Get(TemplateCode) then
            ConfigTemplateHeader.Delete(false);
    end;

    internal procedure DeleteMapping(var Mapping: Record "Copy Table Mapping ori")
    begin
        if Mapping.Find() then
            Mapping.Delete(true);
    end;

    internal procedure CleanupRows(Prefix: Code[10])
    var
        Parent: Record "Test Copy Parent ori";
        Child: Record "Test Copy Child ori";
    begin
        Parent.SetFilter(Code, '%1|%2', Prefix + '*', 'Y' + Prefix);
        Parent.DeleteAll(true);
        Child.SetFilter(Code, '%1', Prefix + '*');
        Child.DeleteAll(true);
    end;

    internal procedure AddCoverage(TableId: Integer)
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

    internal procedure RemoveCoverage(TableId: Integer)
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

    internal procedure Exch354Setup(var Mapping: Record "Copy Table Mapping ori"; var EntryA: Integer; var EntryB: Integer; PrefixA: Text; PrefixB: Text)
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
    internal procedure Exch354Request(Mapping: Record "Copy Table Mapping ori"; EntryNo: Integer; ExpectedCount: Integer; Version: Integer) Result: JsonObject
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

    internal procedure Exch354Int(Response: JsonObject; KeyName: Text): Integer
    var
        Token: JsonToken;
    begin
        Assert.IsTrue(Response.Get(KeyName, Token), 'Response has ' + KeyName);
        exit(Token.AsValue().AsInteger());
    end;

    internal procedure Exch354Scoped(Version: Integer; EntryNo: Integer): Integer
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
        RouteCondition: Record "Copy Mapping Route Cond ori";
        RouteTarget: Record "Copy Mapping Route Target ori";
        Route: Record "Copy Mapping Route ori";
    begin
        RouteCondition.DeleteAll(true);
        RouteTarget.DeleteAll(true);
        Route.DeleteAll(true);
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

    internal procedure NativeCountMessages(): Integer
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

    internal procedure NativeSetup(var Mapping: Record "Copy Table Mapping ori"; Rows: Integer)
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

    internal procedure NativeCleanup()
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

    internal procedure NativeOrderSource()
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

    internal procedure NativeNoRules(EntryPoint: Integer)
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

    internal procedure NativeAssertSafe(RunId: Guid)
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

    internal procedure NativeBoundaryCase(Action: Integer; LastBatch: Boolean)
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
                    // #496: Description no longer counts as a change (action 10), so this header edit is an option.
                    Mapping."On Error" := Mapping."On Error"::SkipRow;
                    Mapping.Modify(true);
                end;
            10:
                begin
                    Mapping.Description := 'X496-CHANGED';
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

    internal procedure NativeInterruptedResume(ReusedSession: Boolean)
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

    internal procedure NativeStampActiveSession(var CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori")
    var
        ActiveSession: Record "Active Session";
    begin
        ActiveSession.SetLoadFields("Session Unique ID");
        ActiveSession.Get(ServiceInstanceId(), SessionId());
        CopyRun."Session ID" := SessionId();
        CopyRun."Server Instance ID" := ServiceInstanceId();
        CopyRun."Session Unique ID" := ActiveSession."Session Unique ID";
    end;

    internal procedure NativeFailureCase(CaseNo: Integer)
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

    internal procedure NativePermissionCase(CaseNo: Integer)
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

    internal procedure AssertTreeSample(RootCode: Code[20]; ChildCode: Code[20]; Level: Text) Response: JsonObject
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

    internal procedure AssertTreeTrialPlan(Response: JsonObject; ChildCode: Code[20]; ParentFieldNo: Integer)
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

    internal procedure MsgAssertOptions(Response: JsonObject; Mapping: Record "Copy Table Mapping ori")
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

    internal procedure AssertGuidance(Related: JsonArray; Workflow: JsonObject; Context: Text)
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

    internal procedure AssertCleanPreviewNextStep(Rows: Integer; Expected: Text)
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

    internal procedure MsgText(Response: JsonObject; Name: Text): Text
    var
        Token: JsonToken;
    begin
        if not Response.Get(Name, Token) then
            exit('');
        exit(Token.AsValue().AsText());
    end;

    internal procedure MsgAssertR1Refusal(Mapping: Record "Copy Table Mapping ori"; Code: Text)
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

    internal procedure MsgTokenInt(Token: JsonToken; KeyName: Text): Integer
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

    /// <summary>#410: read-protects Code of Copy Exch Target ori on this bound test instance only.</summary>
    procedure NativeSetLookupFieldReadRestricted(Restricted: Boolean)
    begin
        NativeSensitiveLookupField := Restricted;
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
        if NativeSensitiveLookupField and (TableNo = Database::"Copy Exch Target ori") and (FieldNo = 1) then
            IsRestricted := true;
    end;

    internal procedure MsgSetup(var Mapping: Record "Copy Table Mapping ori"; Rows: Integer)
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

    internal procedure MsgCleanup()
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

    internal procedure MsgRequest(MappingCode: Text; Level: Text) Result: JsonObject
    begin
        if MappingCode <> '' then
            Result.Add('code', MappingCode);
        if Level <> '' then
            Result.Add('level', Level);
    end;

    internal procedure MsgRunIdRequest(RunId: Text) Result: JsonObject
    begin
        Result.Add('runId', RunId);
    end;

    internal procedure MsgConfirm(Mapping: Record "Copy Table Mapping ori"; ExpectedCount: Integer) Result: JsonObject
    begin
        Result.Add('code', Mapping.Code);
        Result.Add('expectedCount', ExpectedCount);
        Result.Add('version', Mapping.Version);
    end;

    internal procedure MsgDispatch(MessageType: Enum "Message Type ori"; Body: JsonObject) Response: JsonObject
    begin
        Response := MsgDispatchWith(MessageType, Body, false);
    end;

    /// <summary>Runs CopyMapping.Run on a bare argument. GetInvocationSource is Direct, the same cap branch as Queue and Task.</summary>
    internal procedure MsgRunDirect(Body: JsonObject) Response: JsonObject
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Copy Msg Handler ori";
    begin
        TempArgument.ID := CreateGuid();
        TempArgument.Insert();
        TempArgument.SetRequestJson(Body);
        Assert.AreEqual("Invocation Source ori"::Direct, TempArgument.GetInvocationSource(), 'A bare argument is Direct');
        Handler.ExecuteRun(TempArgument);
        Response := TempArgument.GetResponseJson();
    end;

    internal procedure MsgDispatchOmit(MessageType: Enum "Message Type ori"; Body: JsonObject) Response: JsonObject
    begin
        Response := MsgDispatchWith(MessageType, Body, true);
    end;

    internal procedure MsgDispatchText(MessageType: Enum "Message Type ori"; Body: JsonObject) Text: Text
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

    internal procedure MsgDispatchFrom(MessageType: Enum "Message Type ori"; Body: JsonObject; OmitCommit: Boolean; Source: Text[250]) Response: JsonObject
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

    internal procedure MsgAssertSuccess(Response: JsonObject)
    var
        Token: JsonToken;
        Text: Text;
    begin
        Response.WriteTo(Text);
        Assert.IsTrue(Response.Get('status', Token), 'Response status: ' + Text);
        Assert.AreEqual('Success', Token.AsValue().AsText(), Text);
    end;

    internal procedure MsgAssertRefused(Response: JsonObject; Snippet: Text)
    var
        Text: Text;
    begin
        Response.WriteTo(Text);
        Assert.IsFalse(Text.Contains('"status":"Success"'), 'Refused: ' + Text);
        Assert.IsTrue(Text.Contains(Snippet), 'Expected ' + Snippet + ' in ' + Text);
        Assert.IsFalse(Text.Contains('ZX-LEAK'), 'No marker in a refusal');
    end;

    internal procedure MsgAssertSameNotFound(Actual: Text; Expected: Text)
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

    internal procedure MsgLastRequest(MappingCode: Text) Result: JsonObject
    begin
        Result.Add('code', MappingCode);
        Result.Add('last', 5);
    end;

    internal procedure MsgJsonText(Response: JsonObject) Text: Text
    begin
        Response.WriteTo(Text);
    end;

    internal procedure MsgSourceIds() Ids: List of [Text]
    var
        Source: Record "Copy Marker Source ori";
    begin
        if Source.FindSet() then
            repeat
                Ids.Add(LowerCase(Format(Source.SystemId, 0, 4)));
            until Source.Next() = 0;
    end;

    internal procedure MsgAssertNoLeak(Content: Text; Ids: List of [Text]; Context: Text)
    var
        Lower: Text;
        Id: Text;
    begin
        Assert.IsFalse(Content.Contains('ZX-LEAK'), 'Marker in ' + Context);
        Lower := LowerCase(Content);
        foreach Id in Ids do
            Assert.IsFalse(Lower.Contains(Id), 'Source SystemId in ' + Context);
    end;

    internal procedure MsgAssertRunRowsSafe(RunId: Guid; Ids: List of [Text])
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

    internal procedure MsgAssertMessagesSafe(Since: DateTime; Ids: List of [Text])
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
    internal procedure MsgAssertRowSafe(var Row: RecordRef; Ids: List of [Text]; Context: Text) HasStatus: Boolean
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

    internal procedure MsgGetInt(Response: JsonObject; KeyName: Text): Integer
    var
        Token: JsonToken;
    begin
        Assert.IsTrue(Response.Get(KeyName, Token), 'Missing ' + KeyName);
        exit(Token.AsValue().AsInteger());
    end;

    internal procedure MsgGetBool(Response: JsonObject; KeyName: Text): Boolean
    var
        Token: JsonToken;
    begin
        Assert.IsTrue(Response.Get(KeyName, Token), 'Missing ' + KeyName);
        exit(Token.AsValue().AsBoolean());
    end;

    internal procedure MsgGetText(Response: JsonObject; KeyName: Text): Text
    var
        Token: JsonToken;
    begin
        Assert.IsTrue(Response.Get(KeyName, Token), 'Missing ' + KeyName);
        exit(Token.AsValue().AsText());
    end;

    internal procedure MsgGetCount(Response: JsonObject; KeyName: Text): Integer
    var
        Token: JsonToken;
        Counts: JsonToken;
    begin
        Assert.IsTrue(Response.Get('counts', Counts), 'Missing counts');
        Assert.IsTrue(Counts.AsObject().Get(KeyName, Token), 'Missing count ' + KeyName);
        exit(Token.AsValue().AsInteger());
    end;

    /// <summary>Seeds one insert or modify candidate, arms the counters after seeding, and asserts a successful exact trial first (#369 ruling).</summary>
    internal procedure TrialPreview(ModifyCase: Boolean; var Bound: Codeunit "Data Copy Tests ori")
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
    internal procedure Z4StoredFilter(var Mapping: Record "Copy Table Mapping ori"; FilterField: Text)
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

    internal procedure Z5StoredRule(var Mapping: Record "Copy Table Mapping ori")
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

    internal procedure MediaMapping(var Mapping: Record "Copy Table Mapping ori")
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
    internal procedure Z4Dispatch(MessageType: Enum "Message Type ori"; Body: JsonObject) Response: JsonObject
    var
        Bound: Codeunit "Data Copy Tests ori";
    begin
        Bound.NativeSetPolicyCase(3);
        BindSubscription(Bound);
        Response := MsgDispatch(MessageType, Body);
        UnbindSubscription(Bound);
    end;

    internal procedure Z4AssertPolicy(Response: JsonObject)
    var
        Text: Text;
    begin
        Text := MsgJsonText(Response);
        Assert.IsFalse(Text.Contains('"status":"Success"'), 'Refused: ' + Text);
        Assert.IsTrue(Text.Contains('Policy'), 'Policy code: ' + Text);
        Assert.IsFalse(Text.Contains('VersionChanged') or Text.Contains('ClassificationFailed') or Text.Contains('expectedCount'), 'Only the policy refusal: ' + Text);
        Assert.IsFalse(Text.Contains('ZX-LEAK'), 'No marker in a refusal');
    end;

    internal procedure RestrictedRows(): Integer
    begin
        exit(2);
    end;

    internal procedure BindRestrictedTarget(var Bound: Codeunit "Data Copy Tests ori"; var Mapping: Record "Copy Table Mapping ori"; Rows: Integer)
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

    internal procedure UnbindRestrictedTarget(var Bound: Codeunit "Data Copy Tests ori")
    begin
        UnbindSubscription(Bound);
        Bound.NativeSetTargetReadRestricted(false);
    end;

    internal procedure ChangeRestrictedSourceAmounts()
    var
        Source: Record "Copy Marker Source ori";
    begin
        Source.FindSet();
        repeat
            Source.Amount := Source.Amount + 10;
            Source.Modify();
        until Source.Next() = 0;
    end;

    internal procedure ExecuteWithoutTargetRead(var CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori")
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

    internal procedure AtomicFailure355(Validation: Boolean)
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

    internal procedure DeleteMeasureJobs355(Mapping: Record "Copy Table Mapping ori")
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

    internal procedure StopMeasureRuns355(Mapping: Record "Copy Table Mapping ori")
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

    /// <summary>Playbook: 10 Enqueue (atomic, Commit After Step on, result path jobQueueEntryId); 20 Check CopyRun.Get(@10.jobQueueEntryId, waitSeconds 30, maxWaitMinutes) until stopPolling = true (failure path to itself); 30 Check runStatus = Expected.</summary>
    internal procedure ChainPlaybook356(Mapping: Record "Copy Table Mapping ori"; EntryNo: Integer; Version: Integer; MaxWaitMinutes: Integer; Expected: Text[250]; var InstanceId: Guid)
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
    internal procedure AssertChain356(InstanceId: Guid; JobId: Guid)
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

    internal procedure AssertBranch356(InstanceId: Guid; Expected: Text; TimedOut: Boolean)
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

    internal procedure Enqueue356(Mapping: Record "Copy Table Mapping ori"; EntryNo: Integer; ExpectedCount: Integer; Version: Integer; Atomic: Boolean) JobId: Guid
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

    internal procedure JobRequest356(JobId: Guid; WaitSeconds: Integer) Request: JsonObject
    begin
        Request.Add('jobQueueEntryId', Format(JobId, 0, 4));
        if WaitSeconds >= 0 then
            Request.Add('waitSeconds', WaitSeconds);
    end;

    /// <summary>Preview counts.sourceMatched (the full count, ruling 7832189086 point 4); expectedCount carries the same value.</summary>
    internal procedure SourceMatched356(Response: JsonObject): Integer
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

    internal procedure FirstRun356(Response: JsonObject): JsonObject
    var
        Runs: JsonToken;
        RunItem: JsonToken;
    begin
        Assert.IsTrue(Response.Get('runs', Runs), 'runs');
        Assert.IsTrue(Runs.AsArray().Get(0, RunItem), 'one run');
        exit(RunItem.AsObject());
    end;

    internal procedure Cleanup356(JobId: Guid)
    var
        Job: Record "Job Queue Entry";
    begin
        if Job.Get(JobId) then
            Job.Delete(true);
        Commit();
        ExchCleanup();
    end;

    internal procedure Samples357Scenario(Lines: Integer; BadLines: Integer; Expected: Text)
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

    internal procedure Samples357Setup(var Mapping: Record "Copy Table Mapping ori"; var EntryNo: Integer; Lines: Integer; BadLines: Integer)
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

    internal procedure Samples357Assert(Issues: JsonArray; Count: Integer; Expected: Text; HasColumn: Boolean)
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

    internal procedure ExchFieldReplace357(EntryNo: Integer; LineNo: Integer; ColumnNo: Integer; Value: Text)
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

    internal procedure ExchReadFixture379(DefCode: Code[20]; Lines: Integer) EntryNo: Integer
    var
        LineNo: Integer;
        ColumnNo: Integer;
    begin
        EntryNo := ExchNewEntry(DefCode, false);
        for LineNo := 1 to Lines do
            for ColumnNo := 1 to 20 do
                ExchField(EntryNo, 'LINE', LineNo, ColumnNo, '', '', 'R' + Format(EntryNo) + '-' + Format(LineNo) + '-' + Format(ColumnNo));
    end;

    internal procedure MeasureRead379(Mapping: Record "Copy Table Mapping ori"; EntryNo: Integer; Lines: Integer; var CountStatements: BigInteger; var Statements: BigInteger; var RowsRead: BigInteger)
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

    internal procedure ExchEquivalenceFixture379(WithErrors: Boolean) EntryNo: Integer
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

    internal procedure CustomerMapping379(var Mapping: Record "Copy Table Mapping ori")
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

    internal procedure CustomerCleanup379()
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

    internal procedure PostingSourceChanged384(Mode: Integer)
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

    internal procedure PostingSetup384(var Header: Record "Copy Table Mapping ori"; var Lines: Record "Copy Table Mapping ori"; IncludeLines: Boolean)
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

    internal procedure PostingParameterRule384(Mapping: Record "Copy Table Mapping ori")
    var
        Rule: Record "Copy Field Rule ori";
    begin
        Rule.Get(Mapping.ID, 2);
        Rule."Source Field ID" := 0;
        Rule."Value Source" := Rule."Value Source"::Parameter;
        Rule."Parameter Name" := 'postingNo';
        Rule.Modify(true);
    end;

    internal procedure PostingRequest384(Mapping: Record "Copy Table Mapping ori"; Name: Text; Value: Text) Request: JsonObject
    var
        Parameters: JsonObject;
    begin
        Request := MsgConfirm(Mapping, 1);
        Parameters.Add(Name, Value);
        Request.Add('parameters', Parameters);
    end;

    internal procedure PostingGroup384(Header: Record "Copy Table Mapping ori"; Lines: Record "Copy Table Mapping ori"; LineValue: Text)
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

    internal procedure PostingCleanup384()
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

    internal procedure PostingTypedRule384(Mapping: Record "Copy Table Mapping ori"; FieldNo: Integer; Name: Text; Parse: Boolean)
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

    internal procedure PostingDeferredFailure384(Mode: Integer)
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

    internal procedure FieldNo407(TableNo: Integer; FieldName: Text): Integer
    var
        TableField: Record Field;
    begin
        TableField.SetRange(TableNo, TableNo);
        TableField.SetRange(FieldName, FieldName);
        TableField.FindFirst();
        exit(TableField."No.");
    end;

    internal procedure Add407Rule(Mapping: Record "Copy Table Mapping ori"; SourceFieldNo: Integer; DestinationFieldNo: Integer)
    var
        Rule: Record "Copy Field Rule ori";
    begin
        Rule.Init();
        Rule."Mapping ID" := Mapping.ID;
        Rule."Destination Field ID" := DestinationFieldNo;
        Rule."Source Field ID" := SourceFieldNo;
        Rule.Insert(true);
    end;

    internal procedure NewMapping407(var Mapping: Record "Copy Table Mapping ori"; MappingCode: Code[20]; SourceTableNo: Integer)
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

    internal procedure Setup407Vendor(var Mapping: Record "Copy Table Mapping ori"; Rows: Integer)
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

    internal procedure Run407Vendor(var Mapping: Record "Copy Table Mapping ori"; Atomic: Boolean; Rows: Integer)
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

    internal procedure Run407Customer(Atomic: Boolean)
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
        Assert.IsTrue(Mapping.GetFiltersAsTextDisplay().Contains(Customer.FieldCaption("Date Filter")), 'The saved mapping shows the FlowFilter');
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

    internal procedure Cleanup407()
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

    // ---- #410: atomic imported-row routing between validated target mappings ----

    local procedure Route410Setup(var Router: Record "Copy Table Mapping ori"; var Known: Record "Copy Table Mapping ori"; var Unknown: Record "Copy Table Mapping ori"; var EntryNo: Integer)
    begin
        ExchCleanup();
        ExchCreateDef('T353R', false, 'LINE', 4);
        EntryNo := ExchNewEntry('T353R', false);
        // Line 1 is a known item (EX1 exists in the target table), line 2 an unknown one (NEW1). Column 4 is the flag.
        ExchField(EntryNo, 'LINE', 1, 1, '', '', 'EX1');
        ExchField(EntryNo, 'LINE', 1, 2, '', '', 'price1');
        ExchField(EntryNo, 'LINE', 1, 4, '', '', 'K');
        ExchField(EntryNo, 'LINE', 2, 1, '', '', 'NEW1');
        ExchField(EntryNo, 'LINE', 2, 2, '', '', 'cat2');
        ExchField(EntryNo, 'LINE', 2, 4, '', '', 'U');
        ExchMapping(Known, 'T410K', 'T353R', 'LINE');
        ExchRule(Known, 1, 1, 0, '', '');
        ExchRule(Known, 2, 3, 0, '', '');
        ExchMapping(Unknown, 'T410U', 'T353R', 'LINE');
        ExchRule(Unknown, 1, 1, 0, '', '');
        ExchRule(Unknown, 2, 4, 0, '', '');
        ExchMapping(Router, 'T410R', 'T353R', 'LINE');
        SeedTarget410('EX1', 'old1', 'old2');
        Commit();
    end;

    local procedure SeedTarget410(CodeValue: Code[20]; Text1: Text; Text2: Text)
    var
        Target: Record "Copy Exch Target ori";
    begin
        Target.Init();
        Target.Code := CodeValue;
        Target."Text 1" := CopyStr(Text1, 1, MaxStrLen(Target."Text 1"));
        Target."Text 2" := CopyStr(Text2, 1, MaxStrLen(Target."Text 2"));
        Target.Insert();
    end;

    local procedure AddRoute410(Router: Record "Copy Table Mapping ori"; RouteNo: Integer; TargetId: Guid; TargetId2: Guid)
    var
        Route: Record "Copy Mapping Route ori";
        RouteTarget: Record "Copy Mapping Route Target ori";
    begin
        Route.Init();
        Route."Router Mapping ID" := Router.ID;
        Route."Route No." := RouteNo;
        Route.Insert(true);
        RouteTarget.Init();
        RouteTarget."Router Mapping ID" := Router.ID;
        RouteTarget."Route No." := RouteNo;
        RouteTarget.Sequence := 1;
        RouteTarget."Target Mapping ID" := TargetId;
        RouteTarget.Insert(true);
        if not IsNullGuid(TargetId2) then begin
            RouteTarget.Sequence := 2;
            RouteTarget."Target Mapping ID" := TargetId2;
            RouteTarget.Insert(true);
        end;
    end;

    local procedure AddCondition410(Router: Record "Copy Table Mapping ori"; RouteNo: Integer; LineNo: Integer; RuleType: Enum "Copy Route Rule Type ori"; ColumnNo: Integer; Operator: Enum "Copy Route Operator ori"; CompareValue: Text; LookupTableId: Integer; LookupFieldId: Integer)
    var
        Condition: Record "Copy Mapping Route Cond ori";
    begin
        Condition.Init();
        Condition."Router Mapping ID" := Router.ID;
        Condition."Route No." := RouteNo;
        Condition."Line No." := LineNo;
        Condition."Rule Type" := RuleType;
        Condition."Column No." := ColumnNo;
        Condition.Operator := Operator;
        Condition."Compare Value" := CopyStr(CompareValue, 1, MaxStrLen(Condition."Compare Value"));
        Condition."Lookup Table ID" := LookupTableId;
        Condition."Lookup Field ID" := LookupFieldId;
        Condition.Insert(true);
    end;

    local procedure TargetSnapshot410() Result: Text
    var
        Target: Record "Copy Exch Target ori";
    begin
        if Target.FindSet() then
            repeat
                Result += Target.Code + '|' + Target."Text 1" + '|' + Target."Text 2" + ';';
            until Target.Next() = 0;
    end;

    local procedure RunRouter410(Router: Record "Copy Table Mapping ori"; EntryNo: Integer; var CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori")
    var
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
    begin
        Commit();
        Engine.SetDataExchEntry(EntryNo);
        Engine.Execute(Router.ID, EmptyId, false, CopyRun);
    end;

    local procedure LookupRoutes410(Router: Record "Copy Table Mapping ori"; Known: Record "Copy Table Mapping ori"; Unknown: Record "Copy Table Mapping ori")
    var
        EmptyId: Guid;
    begin
        AddRoute410(Router, 1, Known.ID, EmptyId);
        AddCondition410(Router, 1, 1, "Copy Route Rule Type ori"::LookupExists, 1, "Copy Route Operator ori"::Equals, '', Database::"Copy Exch Target ori", 1);
        AddRoute410(Router, 2, Unknown.ID, EmptyId);
        AddCondition410(Router, 2, 1, "Copy Route Rule Type ori"::LookupNotExists, 1, "Copy Route Operator ori"::Equals, '', Database::"Copy Exch Target ori", 1);
    end;

    /// <summary>#410 AC2/AC7: a known row (lookup exists) and an unknown row (lookup does not exist) are routed to different targets in one atomic run, in 1033 and 1039.</summary>
    [Test]
    procedure AC410_AC2_MixedRowsRouted()
    var
        Router: Record "Copy Table Mapping ori";
        Known: Record "Copy Table Mapping ori";
        Unknown: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Target: Record "Copy Exch Target ori";
        EntryNo: Integer;
        SavedLanguage: Integer;
        Pass: Integer;
    begin
        SavedLanguage := GlobalLanguage();
        for Pass := 1 to 2 do begin
            if Pass = 1 then
                GlobalLanguage(1033)
            else
                GlobalLanguage(1039);
            Route410Setup(Router, Known, Unknown, EntryNo);
            LookupRoutes410(Router, Known, Unknown);
            RunRouter410(Router, EntryNo, CopyRun);
            Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Routed run completes');
            Assert.AreEqual(1, CopyRun.Inserted, 'One unknown row inserted');
            Assert.AreEqual(1, CopyRun.Modified, 'One known row modified');
            Target.Get('EX1');
            Assert.AreEqual('price1', Target."Text 1", 'Known row written by the known target');
            Assert.AreEqual('old2', Target."Text 2", 'Known row not written by the unknown target');
            Target.Get('NEW1');
            Assert.AreEqual('', Target."Text 1", 'Unknown row not written by the known target');
            Assert.AreEqual('cat2', Target."Text 2", 'Unknown row written by the unknown target');
            ExchCleanup();
        end;
        GlobalLanguage(SavedLanguage);
    end;

    /// <summary>#410 AC1/AC2: one route runs several targets for the row in Sequence order.</summary>
    [Test]
    procedure AC410_AC1_RouteWithTwoTargets()
    var
        Router: Record "Copy Table Mapping ori";
        Known: Record "Copy Table Mapping ori";
        Unknown: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Target: Record "Copy Exch Target ori";
        EntryNo: Integer;
    begin
        Route410Setup(Router, Known, Unknown, EntryNo);
        AddRoute410(Router, 1, Known.ID, Unknown.ID);
        RunRouter410(Router, EntryNo, CopyRun);
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'A route without conditions matches every row');
        Target.Get('EX1');
        Assert.AreEqual('price1', Target."Text 1", 'First target ran');
        Assert.AreEqual('price1', Target."Text 2", 'Second target ran after the first, for the same row');
        ExchCleanup();
    end;

    /// <summary>#410 AC1: a target writes with its own Match Strategy, Match Fields and Validate Fields, not the router's.</summary>
    [Test]
    procedure AC410_AC1_TargetUsesOwnMatchAndValidation()
    var
        Router: Record "Copy Table Mapping ori";
        Own: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Target: Record "Copy Exch Target ori";
        NoTarget: Guid;
        EntryNo: Integer;
    begin
        ExchCleanup();
        ExchCreateDef('T353R', false, 'LINE', 4);
        EntryNo := ExchNewEntry('T353R', false);
        ExchField(EntryNo, 'LINE', 1, 2, '', '', 'price1');
        ExchField(EntryNo, 'LINE', 1, 3, '', '', 'X410_VALIDATE_SENTINEL');
        ExchField(EntryNo, 'LINE', 1, 4, '', '', 'K');
        // The target matches on "Text 1" (not the primary key) and does not validate; the router keeps the defaults.
        ExchMapping(Own, 'T410O', 'T353R', 'LINE');
        Own."Match Fields" := 'Text 1';
        Own."Validate Fields" := false;
        Own.Modify(true);
        ExchRule(Own, 2, 3, 0, '', '');
        ExchRule(Own, 3, 5, 0, '', '');
        ExchRule(Own, 4, 4, 0, '', '');
        ExchMapping(Router, 'T410R', 'T353R', 'LINE');
        Router."Match Strategy" := Router."Match Strategy"::PrimaryKey;
        Router."Match Fields" := '';
        Router."Validate Fields" := true;
        Router.Modify(true);
        SeedTarget410('EX1', 'price1', 'old');
        AddRoute410(Router, 1, Own.ID, NoTarget);
        Commit();

        RunRouter410(Router, EntryNo, CopyRun);

        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'The target''s Validate Fields = false applies');
        Assert.AreEqual(1, CopyRun.Modified, 'The target''s Match Fields find the existing record');
        Assert.AreEqual(0, CopyRun.Inserted, 'No record is inserted');
        Target.Get('EX1');
        Assert.AreEqual('K', Target."Text 2", 'The matched record is updated');
        Assert.AreEqual(1, Target.Count(), 'Only the seeded record exists');
        ExchCleanup();
    end;

    /// <summary>#410 AC3: a row that no route matches fails the whole run; nothing persists, record contents are compared.</summary>
    [Test]
    procedure AC410_AC3_UnmatchedRowRollsBackEverything()
    var
        Router: Record "Copy Table Mapping ori";
        Known: Record "Copy Table Mapping ori";
        Unknown: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Issue: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori";
        EmptyId: Guid;
        EntryNo: Integer;
        Before: Text;
    begin
        Route410Setup(Router, Known, Unknown, EntryNo);
        AddRoute410(Router, 1, Known.ID, EmptyId);
        AddCondition410(Router, 1, 1, "Copy Route Rule Type ori"::FieldValue, 4, "Copy Route Operator ori"::Equals, 'K', 0, 0);
        Before := TargetSnapshot410();
        RunRouter410(Router, EntryNo, CopyRun);
        Assert.AreEqual(CopyRun.Status::Failed, CopyRun.Status, 'Unmatched row fails the run');
        Assert.IsTrue(CopyRun."Issue Code" = CopyRun."Issue Code"::RouteUnmatched, 'RouteUnmatched');
        Issue.SetRange("Run ID", CopyRun.ID);
        Issue.FindFirst();
        Assert.AreEqual('2', Issue."Sample Lines", 'The issue names the line, not the value');
        AssertRouteIssueJson410(Router, CopyRun.ID, EntryNo, '');
        Assert.AreEqual(Before, TargetSnapshot410(), 'Record contents are unchanged, including the valid first row');
        ExchCleanup();
    end;

    /// <summary>#410 AC4: a row that matches two routes fails the whole run.</summary>
    [Test]
    procedure AC410_AC4_AmbiguousRowRollsBackEverything()
    var
        Router: Record "Copy Table Mapping ori";
        Known: Record "Copy Table Mapping ori";
        Unknown: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        EmptyId: Guid;
        EntryNo: Integer;
        Before: Text;
    begin
        Route410Setup(Router, Known, Unknown, EntryNo);
        AddRoute410(Router, 1, Known.ID, EmptyId);
        AddCondition410(Router, 1, 1, "Copy Route Rule Type ori"::FieldValue, 4, "Copy Route Operator ori"::Equals, 'U', 0, 0);
        AddRoute410(Router, 2, Unknown.ID, EmptyId);
        AddCondition410(Router, 2, 1, "Copy Route Rule Type ori"::FieldValue, 4, "Copy Route Operator ori"::NotEquals, 'Z', 0, 0);
        Before := TargetSnapshot410();
        RunRouter410(Router, EntryNo, CopyRun);
        Assert.AreEqual(CopyRun.Status::Failed, CopyRun.Status, 'Ambiguous row fails the run');
        Assert.IsTrue(CopyRun."Issue Code" = CopyRun."Issue Code"::RouteAmbiguous, 'RouteAmbiguous');
        AssertRouteIssueJson410(Router, CopyRun.ID, EntryNo, '[1,2]');
        Assert.AreEqual(Before, TargetSnapshot410(), 'Nothing persists');
        ExchCleanup();
    end;

    local procedure AssertRouteIssueJson410(Router: Record "Copy Table Mapping ori"; RunId: Guid; EntryNo: Integer; ExpectedRoutes: Text)
    var
        Issue: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori";
        Common: Codeunit "Copy Msg Common ori";
        Issues: JsonArray;
        Token: JsonToken;
        Item: JsonObject;
        Written: Text;
    begin
        Issue.SetRange("Run ID", RunId);
        Issues := Common.IssuesJson(Issue, Router);
        Assert.AreEqual(1, Issues.Count(), 'One route issue');
        Issues.Get(0, Token);
        Item := Token.AsObject();
        Assert.IsTrue(Item.Get('dataExchEntryNo', Token), 'The response names the entry');
        Assert.AreEqual(EntryNo, Token.AsValue().AsInteger(), 'Entry number');
        if ExpectedRoutes = '' then
            Assert.IsFalse(Item.Contains('routes'), 'No route matched')
        else begin
            Assert.IsTrue(Item.Get('routes', Token), 'The response names the matching routes');
            Token.WriteTo(Written);
            Assert.AreEqual(ExpectedRoutes, Written, 'Matching route numbers');
        end;
    end;

    /// <summary>#410: a lookup compares the raw value as a constant; wildcard, range and operator characters are literal.</summary>
    [Test]
    procedure AC410_AC2_LookupValueIsLiteral()
    var
        Router: Record "Copy Table Mapping ori";
        Known: Record "Copy Table Mapping ori";
        Unknown: Record "Copy Table Mapping ori";
        DataExchField: Record "Data Exch. Field";
        RouteMgt: Codeunit "Copy Route Mgt ori";
        Value: Text;
        EntryNo: Integer;
        Truncated: Boolean;
    begin
        Route410Setup(Router, Known, Unknown, EntryNo);
        LookupRoutes410(Router, Known, Unknown);
        foreach Value in 'EX*,EX?,*,@ex1,E0..EZ,EX1|NEW1,<>NEW1,>A,EX1&EX1,''EX1'''.Split(',') do begin
            DataExchField.Get(EntryNo, 1, 1, '');
            DataExchField.Value := CopyStr(Value, 1, MaxStrLen(DataExchField.Value));
            DataExchField.Modify();
            AssertRoute410(RouteMgt.PreviewRouting(Router, EntryNo, 1, Truncated), 2, Value);
        end;
        DataExchField.Value := 'EX1';
        DataExchField.Modify();
        AssertRoute410(RouteMgt.PreviewRouting(Router, EntryNo, 1, Truncated), 1, 'EX1');
        ExchCleanup();
    end;

    local procedure AssertRoute410(Routing: JsonArray; RouteNo: Integer; Value: Text)
    var
        Token: JsonToken;
    begin
        Routing.Get(0, Token);
        Assert.IsTrue(Token.AsObject().Get('route', Token), 'One route for ' + Value);
        Assert.AreEqual(RouteNo, Token.AsValue().AsInteger(), 'Route for ' + Value);
    end;

    /// <summary>#410: the static lookup-table view narrows the lookup, also on the lookup field itself, and an invalid view is a finding and stops the run.</summary>
    [Test]
    procedure AC410_AC2_LookupTableViewNarrowsLookup()
    var
        Router: Record "Copy Table Mapping ori";
        Known: Record "Copy Table Mapping ori";
        Unknown: Record "Copy Table Mapping ori";
        Condition: Record "Copy Mapping Route Cond ori";
        RouteMgt: Codeunit "Copy Route Mgt ori";
        Findings: List of [Text];
        EntryNo: Integer;
        Truncated: Boolean;
    begin
        Route410Setup(Router, Known, Unknown, EntryNo);
        LookupRoutes410(Router, Known, Unknown);
        Condition.SetRange("Router Mapping ID", Router.ID);
        Condition.ModifyAll("Lookup Table View", 'WHERE(Text 1=CONST(old1))', true);
        AssertRoute410(RouteMgt.PreviewRouting(Router, EntryNo, 1, Truncated), 1, 'EX1');
        Condition.ModifyAll("Lookup Table View", 'WHERE(Text 1=CONST(other))', true);
        AssertRoute410(RouteMgt.PreviewRouting(Router, EntryNo, 1, Truncated), 2, 'EX1');
        // The view filters the lookup field itself: both filters apply.
        Condition.ModifyAll("Lookup Table View", 'WHERE(Code=CONST(OTHER))', true);
        AssertRoute410(RouteMgt.PreviewRouting(Router, EntryNo, 1, Truncated), 2, 'EX1');
        RouteMgt.VerifyRouter(Router, Findings);
        Assert.AreEqual(0, Findings.Count(), 'A valid view has no finding');
        Condition.ModifyAll("Lookup Table View", 'WHERE(No Such Field=CONST(1))', true);
        RouteMgt.VerifyRouter(Router, Findings);
        Assert.AreEqual(2, Findings.Count(), 'One finding per route with an invalid view');
        AssertRouterRefused410(Router, EntryNo, 'Policy', 'An invalid view writes nothing');
        ExchCleanup();
    end;

    /// <summary>#410 AC2: a read-protected lookup field is refused by Preview, Run and Verify, so the chosen route never reveals a value.</summary>
    [Test]
    procedure AC410_AC2_ProtectedLookupFieldRefused()
    var
        Router: Record "Copy Table Mapping ori";
        Known: Record "Copy Table Mapping ori";
        Unknown: Record "Copy Table Mapping ori";
        Bound: Codeunit "Data Copy Tests ori";
        RouteMgt: Codeunit "Copy Route Mgt ori";
        Findings: List of [Text];
        EntryNo: Integer;
    begin
        Route410Setup(Router, Known, Unknown, EntryNo);
        LookupRoutes410(Router, Known, Unknown);
        Commit();
        Bound.NativeSetLookupFieldReadRestricted(true);
        BindSubscription(Bound);
        RouteMgt.VerifyRouter(Router, Findings);
        Assert.AreEqual(2, Findings.Count(), 'One finding per route with a protected lookup field');
        AssertRouterRefused410(Router, EntryNo, 'Policy', 'A protected lookup field writes nothing');
        UnbindSubscription(Bound);
        ExchCleanup();
    end;

    /// <summary>#410 AC6: Verify findings for an ineligible target and for overlapping routes.</summary>
    [Test]
    procedure AC410_AC6_VerifyTargetsAndOverlap()
    var
        Router: Record "Copy Table Mapping ori";
        Known: Record "Copy Table Mapping ori";
        Unknown: Record "Copy Table Mapping ori";
        RouteMgt: Codeunit "Copy Route Mgt ori";
        EmptyId: Guid;
        EntryNo: Integer;
        Findings: List of [Text];
        Finding: Text;
        InvalidFound: Boolean;
        OverlapFound: Boolean;
    begin
        Route410Setup(Router, Known, Unknown, EntryNo);
        AddRoute410(Router, 1, Known.ID, EmptyId);
        AddCondition410(Router, 1, 1, "Copy Route Rule Type ori"::FieldValue, 4, "Copy Route Operator ori"::Equals, 'K', 0, 0);
        AddRoute410(Router, 2, Unknown.ID, EmptyId);
        AddCondition410(Router, 2, 1, "Copy Route Rule Type ori"::FieldValue, 4, "Copy Route Operator ori"::Equals, 'U', 0, 0);
        RouteMgt.VerifyRouter(Router, Findings);
        Assert.AreEqual(0, Findings.Count(), 'Disjoint Equals routes with eligible targets have no finding');
        AddRoute410(Router, 3, Known.ID, EmptyId);
        AddCondition410(Router, 3, 1, "Copy Route Rule Type ori"::FieldValue, 4, "Copy Route Operator ori"::Equals, 'K', 0, 0);
        Unknown.Get(Unknown.ID);
        Unknown.Blocked := true;
        Unknown.Modify();
        RouteMgt.VerifyRouter(Router, Findings);
        // The finding text is translated: assert the locked code and the route numbers only.
        foreach Finding in Findings do begin
            if Finding.StartsWith('CopyRouteOverlap|') and Finding.Contains(' 1 ') and Finding.Contains(' 3 ') then
                OverlapFound := true;
            if Finding.StartsWith('CopyRouteTargetInvalid|') and Finding.Contains(' 2: ') then
                InvalidFound := true;
        end;
        Assert.AreEqual(2, Findings.Count(), 'One overlap and one invalid target');
        Assert.IsTrue(OverlapFound, 'Identical conditions are an overlap');
        Assert.IsTrue(InvalidFound, 'A blocked target is invalid');
        ExchCleanup();
    end;

    /// <summary>#410 AC6: Playbook Verify checks the routes of a Copy Run step with Commit After Step on, once per step, also for a table-source mapping.</summary>
    [Test]
    procedure AC410_AC6_VerifyCommittedRouterStep()
    var
        Router: Record "Copy Table Mapping ori";
        Known: Record "Copy Table Mapping ori";
        Unknown: Record "Copy Table Mapping ori";
        TableRouter: Record "Copy Table Mapping ori";
        EmptyId: Guid;
        EntryNo: Integer;
        Request: Text;
    begin
        Route410Setup(Router, Known, Unknown, EntryNo);
        AddRoute410(Router, 1, Known.ID, EmptyId);
        AddCondition410(Router, 1, 1, "Copy Route Rule Type ori"::FieldValue, 4, "Copy Route Operator ori"::Equals, 'K', 0, 0);
        AddRoute410(Router, 2, Unknown.ID, EmptyId);
        AddCondition410(Router, 2, 1, "Copy Route Rule Type ori"::FieldValue, 4, "Copy Route Operator ori"::Equals, 'K', 0, 0);
        Request := '{"code":"T410R","sourceFilter":{"dataExchEntryNo":' + Format(EntryNo, 0, 9) + '}}';

        PlaybookLib.CreatePlaybook('T410V');
        AddCopyRunStep410(10, Request);
        Assert.AreEqual(1, CountFindings410('CopyRouteOverlap', 10), 'A standalone committed step has its routes checked');

        // Step 10 starts a group that step 20 ends: each step still has the finding once.
        AddCopyRunStep410(20, Request);
        SetCommitAfterStep410(10, false);
        Assert.AreEqual(1, CountFindings410('CopyRouteOverlap', 10), 'The first group member has the finding once');
        Assert.AreEqual(1, CountFindings410('CopyRouteOverlap', 20), 'The committed group member has the finding once');

        CreateMapping(TableRouter, Database::"Test Copy Parent ori", Database::"Test Copy Child ori", 0, true);
        TableRouter.Code := 'T410TAB';
        TableRouter.Modify(true);
        AddRoute410(TableRouter, 1, Known.ID, EmptyId);
        PlaybookLib.CreatePlaybook('T410V');
        AddCopyRunStep410(10, '{"code":"' + TableRouter.Code + '"}');
        Assert.AreNotEqual(0, CountFindings410('CopyRoute', 10), 'Routes on a table-source mapping are found on a committed step');

        PlaybookLib.Cleanup('T410V');
        ExchCleanup();
        TableRouter.Get(TableRouter.ID);
        TableRouter.Delete(true);
    end;

    local procedure AddCopyRunStep410(StepNo: Integer; Request: Text)
    begin
        PlaybookLib.AddStep('T410V', StepNo, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.CopyMapping.Run", Request, 0, '', 0);
    end;

    local procedure SetCommitAfterStep410(StepNo: Integer; Value: Boolean)
    var
        Step: Record "Playbook Step ori";
    begin
        Step.Get('T410V', StepNo);
        Step."Commit After Step" := Value;
        Step.Modify();
    end;

    local procedure CountFindings410(CodePrefix: Text; StepNo: Integer) Result: Integer
    var
        Verify: Codeunit "Playbook Verify ori";
        Findings: JsonArray;
        Finding: JsonToken;
        Token: JsonToken;
        StepToken: JsonToken;
    begin
        Verify.GetFindings('T410V', Findings);
        foreach Finding in Findings do
            if Finding.AsObject().Get('code', Token) and Finding.AsObject().Get('stepNo', StepToken) then
                if Token.AsValue().AsText().StartsWith(CodePrefix) and (StepToken.AsValue().AsInteger() = StepNo) then
                    Result += 1;
    end;

    /// <summary>#410 AC8: a mapping without routes behaves as before.</summary>
    [Test]
    procedure AC410_AC8_NoRoutesRunsAsToday()
    var
        Router: Record "Copy Table Mapping ori";
        Known: Record "Copy Table Mapping ori";
        Unknown: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Target: Record "Copy Exch Target ori";
        RouteMgt: Codeunit "Copy Route Mgt ori";
        EntryNo: Integer;
    begin
        Route410Setup(Router, Known, Unknown, EntryNo);
        Assert.IsFalse(RouteMgt.HasRoutes(Known.ID), 'No routes');
        RunRouter410(Known, EntryNo, CopyRun);
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Plain mapping completes');
        Target.Get('NEW1');
        Assert.AreEqual('cat2', Target."Text 1", 'Plain mapping writes every row');
        ExchCleanup();
    end;

    /// <summary>#410 AC5: Preview reports the route per line (line number, never a value) and writes nothing.</summary>
    [Test]
    procedure AC410_AC5_PreviewShowsRoutePerLine()
    var
        Router: Record "Copy Table Mapping ori";
        Known: Record "Copy Table Mapping ori";
        Unknown: Record "Copy Table Mapping ori";
        RouteMgt: Codeunit "Copy Route Mgt ori";
        EmptyId: Guid;
        EntryNo: Integer;
        Routing: JsonArray;
        Item: JsonObject;
        Token: JsonToken;
        Truncated: Boolean;
        Before: Text;
    begin
        Route410Setup(Router, Known, Unknown, EntryNo);
        AddRoute410(Router, 1, Known.ID, EmptyId);
        AddCondition410(Router, 1, 1, "Copy Route Rule Type ori"::FieldValue, 4, "Copy Route Operator ori"::Equals, 'K', 0, 0);
        Before := TargetSnapshot410();
        Routing := RouteMgt.PreviewRouting(Router, EntryNo, 200, Truncated);
        Assert.AreEqual(2, Routing.Count(), 'One item per line');
        Routing.Get(0, Token);
        Item := Token.AsObject();
        Item.Get('outcome', Token);
        Assert.AreEqual('matched', Token.AsValue().AsText(), 'Line 1 matched');
        Item.Get('route', Token);
        Assert.AreEqual(1, Token.AsValue().AsInteger(), 'Route 1');
        Routing.Get(1, Token);
        Item := Token.AsObject();
        Item.Get('line', Token);
        Assert.AreEqual(2, Token.AsValue().AsInteger(), 'Line number identifies the row');
        Item.Get('outcome', Token);
        Assert.AreEqual('unmatched', Token.AsValue().AsText(), 'Line 2 matches no route');
        Assert.IsFalse(Truncated, 'Not truncated');
        Routing.Get(1, Token);
        Assert.IsFalse(Format(Token).Contains('NEW1'), 'No imported value is echoed');
        Assert.AreEqual(Before, TargetSnapshot410(), 'Preview writes nothing');
        ExchCleanup();
    end;

    /// <summary>#410: editing a target field rule invalidates the router's confirmation before any write.</summary>
    [Test]
    procedure AC410_AC5_TargetRuleInvalidatesPreview()
    begin
        TargetEditInvalidatesPreview410(1);
    end;

    /// <summary>#410: editing a target header invalidates the router's confirmation.</summary>
    [Test]
    procedure AC410_AC5_TargetHeaderInvalidatesPreview()
    begin
        TargetEditInvalidatesPreview410(2);
    end;

    /// <summary>#410: editing a target value map default invalidates the router's confirmation.</summary>
    [Test]
    procedure AC410_AC5_TargetValueMapInvalidatesPreview()
    begin
        TargetEditInvalidatesPreview410(3);
    end;

    /// <summary>#410: editing a target value map entry invalidates the router's confirmation.</summary>
    [Test]
    procedure AC410_AC5_TargetMapEntryInvalidatesPreview()
    begin
        TargetEditInvalidatesPreview410(4);
    end;

    local procedure TargetEditInvalidatesPreview410(EditKind: Integer)
    var
        Router: Record "Copy Table Mapping ori";
        Known: Record "Copy Table Mapping ori";
        Unknown: Record "Copy Table Mapping ori";
        Rule: Record "Copy Field Rule ori";
        ValueMap: Record "Copy Value Map ori";
        MapEntry: Record "Copy Value Map Entry ori";
        Target: Record "Copy Exch Target ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        EmptyId: Guid;
        EntryNo: Integer;
        Version: Integer;
        Response: JsonObject;
        Before: Text;
    begin
        // [GIVEN] A confirmed router, with a target value map when that is the edited configuration.
        Route410Setup(Router, Known, Unknown, EntryNo);
        AddRoute410(Router, 1, Known.ID, EmptyId);
        Rule.Get(Known.ID, 3);
        if EditKind in [3, 4] then begin
            ValueMap."Mapping ID" := Known.ID;
            ValueMap.Code := 'BIFT-410';
            ValueMap."Default Behaviour" := ValueMap."Default Behaviour"::Constant;
            ValueMap."Default Value" := 'before-default';
            ValueMap.Insert(true);
            MapEntry."Mapping ID" := Known.ID;
            MapEntry.Code := ValueMap.Code;
            MapEntry."From" := 'price1';
            MapEntry."To" := 'before-entry';
            MapEntry.Insert(true);
            Rule.Transform := Rule.Transform::ValueMap;
            Rule."Value Map Code" := ValueMap.Code;
            Rule.Modify(true);
        end;
        Commit();
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", Exch354Request(Router, EntryNo, -1, 0));
        MsgAssertSuccess(Response);
        Version := Exch354Int(Response, 'version');
        Before := TargetSnapshot410();

        // [WHEN] The target changes through the same table triggers as the setup UI and Data.Records.Set.
        case EditKind of
            1:
                begin
                    Rule."Source Field ID" := 1;
                    Rule.Modify(true);
                end;
            2:
                begin
                    Known.Get(Known.ID);
                    Known."Validate Fields" := not Known."Validate Fields";
                    Known.Modify(true);
                end;
            3:
                begin
                    ValueMap."Default Value" := 'after-default';
                    ValueMap.Modify(true);
                end;
            4:
                begin
                    MapEntry."To" := 'after-entry';
                    MapEntry.Modify(true);
                end;
        end;
        Commit();

        // [THEN] Old confirmations refuse without a run or target write; a fresh confirmation executes the new rules.
        MsgAssertRefused(MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Exch354Request(Router, EntryNo, 2, Version)), 'VersionChanged');
        MsgAssertRefused(MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", Exch354Request(Router, EntryNo, 2, Version)), 'VersionChanged');
        Assert.AreEqual(Before, TargetSnapshot410(), 'A stale router confirmation writes nothing');
        CopyRun.SetRange("Mapping ID", Router.ID);
        Assert.IsTrue(CopyRun.IsEmpty(), 'No execution was started for the stale confirmation');
        Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", Exch354Request(Router, EntryNo, -1, 0));
        MsgAssertSuccess(Response);
        Assert.AreNotEqual(Version, Exch354Int(Response, 'version'), 'Target edit changes the router confirmation');
        MsgAssertSuccess(MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Exch354Request(Router, EntryNo, 2, Exch354Int(Response, 'version'))));
        Target.Get('EX1');
        case EditKind of
            1:
                Assert.AreEqual('EX1', Target."Text 1", 'New source column applied only after a fresh Preview');
            2:
                Assert.AreEqual('price1', Target."Text 1", 'Fresh confirmation accepts the changed header');
            3:
                begin
                    Target.Get('NEW1');
                    Assert.AreEqual('after-default', Target."Text 1", 'New value map default applied');
                end;
            4:
                Assert.AreEqual('after-entry', Target."Text 1", 'New value map entry applied');
        end;
        ExchCleanup();
    end;

    /// <summary>#410: no-op target edits keep confirmations; shared targets invalidate each router only once.</summary>
    [Test]
    procedure AC410_AC5_SharedTargetInvalidatesOnce()
    var
        Router: Record "Copy Table Mapping ori";
        Known: Record "Copy Table Mapping ori";
        Unknown: Record "Copy Table Mapping ori";
        OtherRouter: Record "Copy Table Mapping ori";
        Rule: Record "Copy Field Rule ori";
        EmptyId: Guid;
        EntryNo: Integer;
        Version: Integer;
        OtherVersion: Integer;
    begin
        // [GIVEN] Two routers refer to one target, the first twice.
        Route410Setup(Router, Known, Unknown, EntryNo);
        AddRoute410(Router, 1, Known.ID, Known.ID);
        ExchMapping(OtherRouter, 'T410R2', 'T353R', 'LINE');
        AddRoute410(OtherRouter, 1, Known.ID, EmptyId);
        Router.Get(Router.ID);
        OtherRouter.Get(OtherRouter.ID);
        Version := Router.Version;
        OtherVersion := OtherRouter.Version;
        Known.Get(Known.ID);
        Known.Modify(true);
        Rule.Get(Known.ID, 3);
        Rule.Modify(true);
        Router.Get(Router.ID);
        Assert.AreEqual(Version, Router.Version, 'No-op target edits preserve the confirmation');

        // [WHEN] One target rule changes.
        Rule."Source Field ID" := 1;
        Rule.Modify(true);

        // [THEN] Both routers are invalidated exactly once, regardless of the number of references.
        Router.Get(Router.ID);
        OtherRouter.Get(OtherRouter.ID);
        Assert.AreEqual(Version + 1, Router.Version, 'Duplicate targets invalidate once');
        Assert.AreEqual(OtherVersion + 1, OtherRouter.Version, 'Every referencing router is invalidated');
        ExchCleanup();
    end;

    local procedure AssertRouterRefused410(Router: Record "Copy Table Mapping ori"; EntryNo: Integer; ExpectedCode: Text; Reason: Text)
    var
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Before: Text;
    begin
        Before := TargetSnapshot410();
        asserterror RunRouter410(Router, EntryNo, CopyRun);
        Assert.ExpectedError(ExpectedCode);
        Assert.AreEqual(Before, TargetSnapshot410(), Reason);
    end;

    /// <summary>#410 AC1: a route without a target is refused before any row is read; a matched line is never dropped silently.</summary>
    [Test]
    procedure AC410_AC1_RouteWithoutTargetRefused()
    var
        Router: Record "Copy Table Mapping ori";
        Known: Record "Copy Table Mapping ori";
        Unknown: Record "Copy Table Mapping ori";
        RouteTarget: Record "Copy Mapping Route Target ori";
        EmptyId: Guid;
        EntryNo: Integer;
    begin
        Route410Setup(Router, Known, Unknown, EntryNo);
        AddRoute410(Router, 1, Known.ID, EmptyId);
        RouteTarget.SetRange("Router Mapping ID", Router.ID);
        RouteTarget.DeleteAll(true);
        AssertRouterRefused410(Router, EntryNo, 'ORI-COPY-Policy', 'A route without a target writes nothing');
        ExchCleanup();
    end;

    /// <summary>#410 AC6: a target passes the same start checks as a mapping that runs on its own: it is not blocked and has field rules.</summary>
    [Test]
    procedure AC410_AC6_InvalidTargetRefusedAtStart()
    var
        Router: Record "Copy Table Mapping ori";
        Known: Record "Copy Table Mapping ori";
        Unknown: Record "Copy Table Mapping ori";
        Rule: Record "Copy Field Rule ori";
        EntryNo: Integer;
    begin
        Route410Setup(Router, Known, Unknown, EntryNo);
        LookupRoutes410(Router, Known, Unknown);
        Unknown.Get(Unknown.ID);
        Unknown.Blocked := true;
        Unknown.Modify(true);
        AssertRouterRefused410(Router, EntryNo, 'ORI-COPY-Policy', 'A blocked target refuses the whole run');
        Unknown.Get(Unknown.ID);
        Unknown.Blocked := false;
        Unknown.Modify(true);
        Rule.SetRange("Mapping ID", Unknown.ID);
        Rule.DeleteAll(true);
        AssertRouterRefused410(Router, EntryNo, 'ORI-COPY-NoFieldRules', 'A target without field rules refuses the whole run');
        ExchCleanup();
    end;

    /// <summary>#410 AC5: a column that is repeated on a line counts with its first value in Preview and in Run, so both take the same route.</summary>
    [Test]
    procedure AC410_AC5_RepeatedColumnSameRoute()
    var
        Router: Record "Copy Table Mapping ori";
        Known: Record "Copy Table Mapping ori";
        Unknown: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        RouteMgt: Codeunit "Copy Route Mgt ori";
        EntryNo: Integer;
        Truncated: Boolean;
    begin
        Route410Setup(Router, Known, Unknown, EntryNo);
        FlagRoutes410(Router, Known, Unknown);
        ExchField(EntryNo, 'LINE', 1, 4, '00000002', '', 'U');
        AssertRoute410(RouteMgt.PreviewRouting(Router, EntryNo, 200, Truncated), 1, 'the first of K and U');
        RunRouter410(Router, EntryNo, CopyRun);
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'The run completes');
        Assert.AreEqual('EX1|price1|old2;NEW1||cat2;', TargetSnapshot410(), 'Line 1 is written by route 1, as Preview showed');
        ExchCleanup();
    end;

    /// <summary>#410: an issue of a route target names the target and a field of the target's table, and the same failure in two targets is two issues.</summary>
    [Test]
    procedure AC410_AC2_IssueNamesRouteTarget()
    var
        Router: Record "Copy Table Mapping ori";
        Known: Record "Copy Table Mapping ori";
        Unknown: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Issue: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori";
        TempIssues: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori" temporary;
        Common: Codeunit "Copy Msg Common ori";
        Engine: Codeunit "Internal Copy Table ori";
        EntryNo: Integer;
        Inserted: Integer;
        Modified: Integer;
        Skipped: Integer;
    begin
        Route410Setup(Router, Known, Unknown, EntryNo);
        FlagRoutes410(Router, Known, Unknown);
        VendorRouter410(Router);
        ExchRule(Known, 3, 2, 0, '', '');
        ExchRule(Unknown, 3, 2, 0, '', '');
        ExchField(EntryNo, 'LINE', 1, 3, '', '', 'LONGER-THAN-TWENTY-CHARACTERS');
        ExchField(EntryNo, 'LINE', 2, 3, '', '', 'LONGER-THAN-TWENTY-CHARACTERS');
        RunRouter410(Router, EntryNo, CopyRun);
        Assert.AreEqual(CopyRun.Status::Failed, CopyRun.Status, 'The run fails');
        Issue.SetRange("Run ID", CopyRun.ID);
        AssertTargetIssues410(Common.IssuesJson(Issue, Router), 'Run');
        Engine.SetDataExchEntry(EntryNo);
        Assert.AreEqual('', Common.PreviewRows(Router.ID, true, false, 0, Inserted, Modified, Skipped, TempIssues), 'Preview answers');
        AssertTargetIssues410(Common.IssuesJson(TempIssues, Router), 'Preview');
        Engine.SetDataExchEntry(EntryNo);
        asserterror Engine.ExecuteInGroup(Router.ID, CopyRun);
        Assert.IsTrue(GetLastErrorText().Contains('T410K') and GetLastErrorText().Contains('T410U'), 'The commit group error names both targets');
        ExchCleanup();
    end;

    local procedure AssertTargetIssues410(Issues: JsonArray; Caller: Text)
    var
        Token: JsonToken;
        Targets: Text;
    begin
        Assert.AreEqual(2, Issues.Count(), Caller + ': one issue per target');
        foreach Token in Issues do begin
            Assert.AreEqual('Parent Code', Token.AsObject().GetText('targetField'), Caller + ': the field name comes from the target table');
            Assert.AreEqual(1, Token.AsObject().GetInteger('count'), Caller + ': one line per target');
            Targets += Token.AsObject().GetText('targetMapping') + ';';
        end;
        Assert.IsTrue(Targets.Contains('T410K;') and Targets.Contains('T410U;'), Caller + ': both targets are named');
    end;

    /// <summary>#410: the setup-mode write log names each target table that was written once, and never the router's table.</summary>
    [Test]
    procedure AC410_AC2_SetupLogNamesTargetTables()
    var
        Router: Record "Copy Table Mapping ori";
        Known: Record "Copy Table Mapping ori";
        Unknown: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Bound: Codeunit "Data Copy Tests ori";
        EntryNo: Integer;
    begin
        Route410Setup(Router, Known, Unknown, EntryNo);
        FlagRoutes410(Router, Known, Unknown);
        VendorRouter410(Router);
        BindSubscription(Bound);
        RunRouter410(Router, EntryNo, CopyRun);
        UnbindSubscription(Bound);
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'The run completes');
        Assert.AreEqual(Format(Database::"Copy Exch Target ori", 0, 9) + ';', Bound.LoggedSetupTables410(), 'Only the target table is logged, once');
        ExchCleanup();
    end;

    /// <summary>#410 AC6: a condition with a column outside the line definition or a lookup table that does not exist is a Verify finding, and the run is refused.</summary>
    [Test]
    procedure AC410_AC6_InvalidConditionRefused()
    begin
        InvalidCondition410(0, Database::"Copy Exch Target ori", 'Column 0 ', 'Dálkur 0 ', 'ORI-COPY-Policy');
        InvalidCondition410(9, Database::"Copy Exch Target ori", 'Column 9 ', 'Dálkur 9 ', 'ORI-COPY-Policy');
        InvalidCondition410(1, 0, 'Lookup table 0 ', 'Uppflettitafla 0 ', 'ORI-COPY-Policy');
        // A table that does not exist has no known class, so the router counts as restricted and is refused one check earlier.
        InvalidCondition410(1, 1999999, 'Lookup table ', 'Uppflettitafla ', 'ORI-COPY-SetupModeRequired');
    end;

    local procedure InvalidCondition410(ColumnNo: Integer; LookupTableId: Integer; ExpectedEn: Text; ExpectedIs: Text; RunCode: Text)
    var
        Router: Record "Copy Table Mapping ori";
        Known: Record "Copy Table Mapping ori";
        Unknown: Record "Copy Table Mapping ori";
        RouteMgt: Codeunit "Copy Route Mgt ori";
        EmptyId: Guid;
        EntryNo: Integer;
        SavedLanguage: Integer;
        FindingsEn: List of [Text];
        FindingsIs: List of [Text];
    begin
        Route410Setup(Router, Known, Unknown, EntryNo);
        AddRoute410(Router, 1, Known.ID, EmptyId);
        AddCondition410(Router, 1, 1, "Copy Route Rule Type ori"::LookupNotExists, ColumnNo, "Copy Route Operator ori"::Equals, '', LookupTableId, 1);
        SavedLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        RouteMgt.VerifyRouter(Router, FindingsEn);
        GlobalLanguage(1039);
        RouteMgt.VerifyRouter(Router, FindingsIs);
        GlobalLanguage(SavedLanguage);
        Assert.AreEqual(1, FindingsEn.Count(), 'One finding');
        Assert.IsTrue(FindingsEn.Get(1).StartsWith('CopyRouteTargetInvalid|') and FindingsEn.Get(1).Contains(ExpectedEn), FindingsEn.Get(1));
        Assert.IsTrue(FindingsIs.Get(1).StartsWith('CopyRouteTargetInvalid|') and FindingsIs.Get(1).Contains(ExpectedIs), FindingsIs.Get(1));
        AssertRouterRefused410(Router, EntryNo, RunCode, 'A condition that cannot be evaluated writes nothing');
        ExchCleanup();
    end;

    local procedure FlagRoutes410(Router: Record "Copy Table Mapping ori"; Known: Record "Copy Table Mapping ori"; Unknown: Record "Copy Table Mapping ori")
    var
        EmptyId: Guid;
    begin
        AddRoute410(Router, 1, Known.ID, EmptyId);
        AddCondition410(Router, 1, 1, "Copy Route Rule Type ori"::FieldValue, 4, "Copy Route Operator ori"::Equals, 'K', 0, 0);
        AddRoute410(Router, 2, Unknown.ID, EmptyId);
        AddCondition410(Router, 2, 1, "Copy Route Rule Type ori"::FieldValue, 4, "Copy Route Operator ori"::Equals, 'U', 0, 0);
    end;

    local procedure VendorRouter410(var Router: Record "Copy Table Mapping ori")
    begin
        Router.Get(Router.ID);
        Router.Validate("Destination Table ID", Database::Vendor);
        Router."Match Fields" := 'No.';
        Router.Modify(true);
    end;

    internal procedure LoggedSetupTables410(): Text
    begin
        exit(LoggedSetupTables);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Internal Copy Table ori", 'OnAfterLogSetupWrite', '', false, false)]
    local procedure CaptureSetupLog410(TableNo: Integer)
    begin
        LoggedSetupTables += Format(TableNo, 0, 9) + ';';
    end;

    /// <summary>#410 AC6: circular routes are refused with an error; the restriction check does not follow them.</summary>
    [Test]
    procedure AC410_AC6_CircularRoutesRefused()
    var
        Router: Record "Copy Table Mapping ori";
        Known: Record "Copy Table Mapping ori";
        Unknown: Record "Copy Table Mapping ori";
        EmptyId: Guid;
        EntryNo: Integer;
    begin
        Route410Setup(Router, Known, Unknown, EntryNo);
        AddRoute410(Router, 1, Known.ID, EmptyId);
        AddRoute410(Known, 1, Router.ID, EmptyId);
        AssertRouterRefused410(Router, EntryNo, 'ORI-COPY-Policy', 'Two mappings that route to each other write nothing');
        ExchCleanup();
        Route410Setup(Router, Known, Unknown, EntryNo);
        AddRoute410(Router, 1, Router.ID, EmptyId);
        AssertRouterRefused410(Router, EntryNo, 'ORI-COPY-Policy', 'A mapping that routes to itself writes nothing');
        ExchCleanup();
    end;

    /// <summary>#410 AC2: the router runs with the execution permission set only; a lookup table the caller cannot read fails the run and is never "not exists".</summary>
    [Test]
    procedure AC410_AC2_RestrictedPermissions()
    begin
        RestrictedRouter410(true);
        RestrictedRouter410(false);
    end;

    local procedure RestrictedRouter410(LookupReadable: Boolean)
    var
        Router: Record "Copy Table Mapping ori";
        Known: Record "Copy Table Mapping ori";
        Unknown: Record "Copy Table Mapping ori";
        Marker: Record "Copy Marker Source ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        EmptyId: Guid;
        EntryNo: Integer;
        CanReadLookup: Boolean;
        Before: Text;
    begin
        Route410Setup(Router, Known, Unknown, EntryNo);
        AddRoute410(Router, 1, Known.ID, EmptyId);
        AddCondition410(Router, 1, 1, "Copy Route Rule Type ori"::LookupNotExists, 1, "Copy Route Operator ori"::Equals, '', Database::"Copy Marker Source ori", Marker.FieldNo(Value));
        Before := TargetSnapshot410();
        Commit();
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetExactPermissionSet('BIFROST Full ori');
        LowerPermissions.AddPermissionSet('BIFROST API ori');
        LowerPermissions.AddPermissionSet('BIFROST Orchestr ori');
        LowerPermissions.AddPermissionSet('BIFROST CopyExec ori');
        LowerPermissions.AddPermissionSet('Copy Route Run ori');
        if LookupReadable then
            LowerPermissions.AddPermissionSet('Copy Marker Read ori');
        CanReadLookup := Marker.ReadPermission();
        if LookupReadable then
            RunRouter410(Router, EntryNo, CopyRun)
        else begin
            asserterror RunRouter410(Router, EntryNo, CopyRun);
            Assert.ExpectedError('ORI-COPY-Policy');
        end;
        LowerPermissions.StopLoggingNAVPermissions();
        LowerPermissions.SetOutsideO365Scope();
        Assert.AreEqual(LookupReadable, CanReadLookup, 'Exact lookup-read fixture');
        if LookupReadable then
            Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'The execution permission set runs a router')
        else
            Assert.AreEqual(Before, TargetSnapshot410(), 'An unreadable lookup writes nothing');
        ExchCleanup();
    end;

    // #405 shared Purchase Header fixtures for native (96459) and playbook (96455) regressions.
    var
        SavedInvoiceNos405: Code[20];
        Series405Tok: Label 'BIFT405-PINV', Locked = true;
        Reference405Tok: Label 'B405-REF', Locked = true;
        Group405Tok: Label 'BIFT-405G', Locked = true;

    /// <summary>Group BIFT-405G on series BIFT405-PINV (no manual numbers). Returns the vendor used by step 35.</summary>
    internal procedure Group405(var Mapping: Record "Copy Table Mapping ori"; FailOn: Text) VendorNo: Code[20]
    var
        Vendor: Record Vendor;
        Step: Record "Playbook Step ori";
        GroupFixture: Codeunit "Effect Contract Fixture ori";
        StepNos: List of [Integer];
        EntryNo: Integer;
        StepNo: Integer;
    begin
        Setup405(Mapping, EntryNo, false, Mapping."Conflict Mode"::ModifyOnly);
        ExchCreateDef('T353X405G', false, 'LINE', 2);
        Mapping405(Mapping, 'T405G', 'T353X405G', 'LINE', 2, Mapping."Conflict Mode"::ModifyOnly);
        Vendor.SetRange(Blocked, Vendor.Blocked::" ");
        Vendor.FindFirst();
        VendorNo := Vendor."No.";
        GroupFixture.SetCommitGroupWrite(false);
        PlaybookLib.CreatePlaybook(Group405Tok);
        PlaybookLib.AddStep(Group405Tok, 30, "Playbook Step Type ori"::Action, "Message Type ori"::"DataExchange.Import.Test", '{"mode":"write","source":"CG405I","item":"0","exchDef":"T353X405G"}', 0, '', 0);
        PlaybookLib.AddStep(Group405Tok, 35, "Playbook Step Type ori"::Action, "Message Type ori"::"Purchase.Document.Create", '{"documentType":"Invoice","no":"' + VendorNo + '"}', 0, '', 0);
        PlaybookLib.AddStep(Group405Tok, 40, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.CopyMapping.Run", '{"code":"T405G","sourceFilter":{"dataExchEntryNo":"@30.entryNo"},"parameters":{"documentNo":"@35.result[0].primaryKey.No_"}}', 0, '', 0);
        PlaybookLib.AddStep(Group405Tok, 45, "Playbook Step Type ori"::Action, "Message Type ori"::"DataExchange.Entry.Delete.Test", '{"mode":"write","source":"CG405D","item":"0","entryNo":"@30.entryNo"}', 0, '', 0);
        PlaybookLib.AddStep(Group405Tok, 50, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.CommitGroupWrite", '{"mode":"write","source":"CG405B","item":"0","failOn":"' + FailOn + '"}', 0, '', 0);
        StepNos.Add(30);
        StepNos.Add(35);
        StepNos.Add(40);
        StepNos.Add(45);
        foreach StepNo in StepNos do begin
            Step.Get(Group405Tok, StepNo);
            Step."Commit After Step" := false;
            Step."Next Step No. (Success)" := 0;
            Step."Next Step No. (Failure)" := 0;
            case StepNo of
                30:
                    Step."Result Log Paths" := 'entryNo';
                35:
                    Step."Result Log Paths" := 'result';
            end;
            Step.Modify();
        end;
        Commit();
    end;

    /// <summary>Read the group step errors for the completion assertion.</summary>
    internal procedure StepErrors405(InstanceId: Guid) ErrorText: Text
    var
        StepLog: Record "Playbook Step Log ori";
    begin
        StepLog.SetRange("Instance ID", InstanceId);
        StepLog.SetFilter("Error Text", '<>%1', '');
        if StepLog.FindSet() then
            repeat
                ErrorText += Format(StepLog."Step No.") + ': ' + StepLog."Error Text" + ' | ';
            until StepLog.Next() = 0;
    end;

    /// <summary>Assert the exact committed markers for the Purchase Header group.</summary>
    internal procedure AssertMarkers405(Expected: Text)
    var
        Marker: Record "Test Run Marker";
        Actual: Text;
    begin
        Marker.SetFilter(Source, 'CG405*');
        if Marker.FindSet() then
            repeat
                if Actual <> '' then
                    Actual += '|';
                Actual += Marker.Source;
            until Marker.Next() = 0;
        Assert.AreEqual(Expected, Actual, 'Committed group markers');
    end;

    /// <summary>Prepare the Purchase Header copy fixture and preserve its original number series.</summary>
    internal procedure Setup405(var Mapping: Record "Copy Table Mapping ori"; var EntryNo: Integer; ManualNos: Boolean; ConflictMode: Enum "Copy Conflict Mode ori")
    var
        Series: Record "No. Series";
        SeriesLine: Record "No. Series Line";
        PurchSetup: Record "Purchases & Payables Setup";
    begin
        Cleanup405();
        Series.Init();
        Series.Code := Series405Tok;
        Series."Default Nos." := true;
        Series."Manual Nos." := ManualNos;
        Series.Insert();
        SeriesLine.Init();
        SeriesLine."Series Code" := Series405Tok;
        SeriesLine."Line No." := 10000;
        SeriesLine."Starting No." := 'B405-S-0001';
        SeriesLine.Insert();
        PurchSetup.Get();
        if PurchSetup."Invoice Nos." <> Series405Tok then
            SavedInvoiceNos405 := PurchSetup."Invoice Nos.";
        PurchSetup."Invoice Nos." := Series405Tok;
        PurchSetup.Modify();

        ExchCreateDef('T353X405', false, 'HDR', 1);
        EntryNo := ExchNewEntry('T353X405', false);
        ExchField(EntryNo, 'HDR', 1, 1, '', '', Reference405Tok);
        Mapping405(Mapping, 'T405', 'T353X405', 'HDR', 1, ConflictMode);
        Mapping.Get(Mapping.ID);
        Commit();
    end;

    local procedure Mapping405(var Mapping: Record "Copy Table Mapping ori"; MappingCode: Code[20]; DefCode: Code[20]; LineDefCode: Code[20]; Column: Integer; ConflictMode: Enum "Copy Conflict Mode ori")
    var
        Rule: Record "Copy Field Rule ori";
    begin
        ExchMapping(Mapping, MappingCode, DefCode, LineDefCode);
        Mapping.Validate("Destination Table ID", Database::"Purchase Header");
        Mapping."Match Strategy" := Mapping."Match Strategy"::PrimaryKey;
        Mapping."Match Fields" := '';
        Mapping."Conflict Mode" := ConflictMode;
        Mapping."Validate Fields" := true;
        Mapping."Run Insert Trigger" := true;
        Mapping."Run Modify Trigger" := true;
        Mapping.Atomic := true;
        Mapping.Modify(true);
        Rule.Init();
        Rule."Mapping ID" := Mapping.ID;
        Rule."Destination Field ID" := 1;
        Rule.Transform := Rule.Transform::Constant;
        Rule."Argument 1" := 'Invoice';
        Rule."Sequence No." := 1;
        Rule.Insert(true);
        Clear(Rule);
        Rule.Init();
        Rule."Mapping ID" := Mapping.ID;
        Rule."Destination Field ID" := 3;
        Rule."Value Source" := Rule."Value Source"::Parameter;
        Rule."Parameter Name" := 'documentNo';
        Rule."Sequence No." := 1;
        Rule.Insert(true);
        ExchRule(Mapping, Column, 11, 0, '', '');
        Mapping.Get(Mapping.ID);
    end;

    /// <summary>Create and commit an invoice outside the playbook group.</summary>
    internal procedure CreateInvoice405(): Code[20]
    var
        PurchaseHeader: Record "Purchase Header";
    begin
        PurchaseHeader.Init();
        PurchaseHeader."Document Type" := PurchaseHeader."Document Type"::Invoice;
        PurchaseHeader.Insert(true);
        Commit();
        exit(PurchaseHeader."No.");
    end;

    /// <summary>Build the scoped CopyMapping request with the invoice number parameter.</summary>
    internal procedure Request405(Mapping: Record "Copy Table Mapping ori"; EntryNo: Integer; DocumentNo: Text) Request: JsonObject
    var
        Parameters: JsonObject;
    begin
        Mapping.Get(Mapping.ID);
        Request := Exch354Request(Mapping, EntryNo, 1, Exch354Scoped(Mapping.Version, EntryNo));
        Parameters.Add('documentNo', DocumentNo);
        Request.Add('parameters', Parameters);
    end;

    /// <summary>Assert the failed copy run and its optional target-field validation issue.</summary>
    internal procedure AssertRunFailed405(Mapping: Record "Copy Table Mapping ori"; TargetFieldNo: Integer)
    var
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Issue: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori";
    begin
        CopyRun.SetRange("Mapping ID", Mapping.ID);
        CopyRun.SetCurrentKey("Started At");
        Assert.IsTrue(CopyRun.FindLast(), 'Run recorded');
        Assert.AreEqual(CopyRun.Status::Failed, CopyRun.Status, 'Run fails');
        if TargetFieldNo = 0 then
            exit;
        Assert.AreEqual(CopyRun."Issue Code"::Validation, CopyRun."Issue Code", 'Aggregate label is Validation');
        Issue.SetRange("Run ID", CopyRun.ID);
        Issue.SetRange("Target Field No.", TargetFieldNo);
        Assert.IsFalse(Issue.IsEmpty(), 'Issue names the key field');
    end;

    /// <summary>Remove the Purchase Header group fixtures and restore the invoice number series.</summary>
    internal procedure Cleanup405()
    var
        Marker: Record "Test Run Marker";
        PurchaseHeader: Record "Purchase Header";
        PurchSetup: Record "Purchases & Payables Setup";
        Series: Record "No. Series";
        SeriesLine: Record "No. Series Line";
        GroupFixture: Codeunit "Effect Contract Fixture ori";
    begin
        PlaybookLib.Cleanup(Group405Tok);
        GroupFixture.Configure('', false);
        Marker.SetFilter(Source, 'CG405*');
        Marker.DeleteAll();
        ExchCleanup();
        PurchaseHeader.SetRange("Document Type", PurchaseHeader."Document Type"::Invoice);
        PurchaseHeader.SetFilter("No.", 'B405-*');
        PurchaseHeader.DeleteAll(true);
        if SavedInvoiceNos405 <> '' then
            if PurchSetup.Get() then
                if PurchSetup."Invoice Nos." = Series405Tok then begin
                    PurchSetup."Invoice Nos." := SavedInvoiceNos405;
                    PurchSetup.Modify();
                end;
        SeriesLine.SetRange("Series Code", Series405Tok);
        SeriesLine.DeleteAll();
        if Series.Get(Series405Tok) then
            Series.Delete();
        Commit();
    end;

    [Test]
    procedure M19_CopyRunGet_Refused()
    var
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Refusal: Codeunit "Orch Dispatch Helper ori";
        Assert529Kept: Boolean;
    begin
        // Issue #529: a caller without the right is refused; the same caller with only that right gets past it.
        CopyRun.Init();
        CopyRun.ID := CreateGuid();
        CopyRun.Inserted := 529529;
        CopyRun.Insert(false);
        Refusal.ProtectValue('529529');
        Refusal.ExpectSetNextStep('BIFROST CopyExec ori');
        Refusal.AssertRefused("Message Type ori"::"Orchestrator.CopyRun.Get", '{"runId":"' + Format(CopyRun.ID) + '"}', Database::Origo.Bifrost.Orchestrator."Copy Table Run ori", true, 'Orch T CopyRun ori', '{"runId":"{11111111-2222-3333-4444-555555555555}"}', '"RecordNotFound"');
        Assert529Kept := CopyRun.Get(CopyRun.ID);
        CopyRun.Delete(false);
        if not Assert529Kept then
            Error('The run is gone');
    end;

    // ---- #500: the preview checks the mapping once, not once for each row ----

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Internal Copy Table ori", OnValidateStart, '', false, false)]
    local procedure CountMappingCheck500(MappingId: Guid)
    begin
        Checks500 += 1;
    end;

    internal procedure TakeChecks500() Result: Integer
    begin
        Result := Checks500;
        Checks500 := 0;
    end;

    /// <summary>#500 AC1/AC2: 10 and 50 rows, sampled and whole, simulate and trial, direct and by message: one check each.</summary>
    [Test]
    procedure AC500_AC1_AC2_OneCheckPerPreview()
    var
        Mapping: Record "Copy Table Mapping ori";
        TempIssues: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori" temporary;
        Bound: Codeunit "Data Copy Tests ori";
        Engine: Codeunit "Internal Copy Table ori";
        Response: JsonObject;
        Level: Text;
        Levels: List of [Text];
        Rows: List of [Integer];
        RowCount: Integer;
        Sample: Integer;
        Samples: List of [Integer];
        WouldInsert: Integer;
        WouldModify: Integer;
        WouldSkip: Integer;
        Sample500Tok: Label '%1 sample %2 rows %3', Locked = true;
        Message500Tok: Label 'Message %1 rows %2', Locked = true;
    begin
        Rows.Add(10);
        Rows.Add(50);
        Samples.Add(200);
        Samples.Add(0);
        Levels.Add('simulate');
        Levels.Add('trial');
        foreach RowCount in Rows do begin
            MsgSetup(Mapping, RowCount);
            Mapping."Batch Size" := 7;
            Mapping.Modify(true);
            Commit();
            BindSubscription(Bound);
            foreach Level in Levels do begin
                foreach Sample in Samples do begin
                    Engine.SetPreviewSample(Sample);
                    Engine.Preview(Mapping.ID, Level = 'trial', false, WouldInsert, WouldModify, WouldSkip, TempIssues);
                    Assert.AreEqual(1, Bound.TakeChecks500(), StrSubstNo(Sample500Tok, Level, Sample, RowCount));
                    Assert.AreEqual(RowCount, WouldInsert, 'Every row is planned ' + Level);
                end;
                Response := MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", MsgRequest(Mapping.Code, Level));
                MsgAssertSuccess(Response);
                Assert.AreEqual(1, Bound.TakeChecks500(), StrSubstNo(Message500Tok, Level, RowCount));
            end;
            UnbindSubscription(Bound);
        end;
        Engine.SetPreviewSample(0);
        MsgCleanup();
    end;

    /// <summary>#500 AC3: the first, a middle and the last row of a sample fail; counts, issues, sample limit and order hold, nothing is written.</summary>
    [Test]
    procedure AC500_AC3_FailingRowsInSample()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        TempIssues: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori" temporary;
        Engine: Codeunit "Internal Copy Table ori";
        Failing: List of [Integer];
        Number: Integer;
        Pass: Integer;
        WouldInsert: Integer;
        WouldModify: Integer;
        WouldSkip: Integer;
    begin
        NativeSetup(Mapping, 10);
        Mapping."Conflict Mode" := Mapping."Conflict Mode"::InsertOnly;
        Mapping."Batch Size" := 4;
        Mapping.Modify(true);
        Failing.Add(1);
        Failing.Add(5);
        Failing.Add(10);
        foreach Number in Failing do begin
            Target.Init();
            Target."No." := Number;
            Target.Value := 'Existing';
            Target.Insert(false);
        end;
        Commit();
        for Pass := 1 to 2 do begin
            // Whole mapping: every row is evaluated although three of them fail.
            Engine.SetPreviewSample(0);
            Engine.Preview(Mapping.ID, Pass = 2, false, WouldInsert, WouldModify, WouldSkip, TempIssues);
            Assert.AreEqual(7, WouldInsert, 'Rows that pass');
            Assert.AreEqual(0, WouldModify + WouldSkip, 'No other counts');
            Assert.AreEqual(1, TempIssues.Count(), 'One issue line');
            TempIssues.FindFirst();
            Assert.AreEqual(TempIssues.Code::DuplicateKey, TempIssues.Code, 'Issue code');
            Assert.AreEqual(3, TempIssues.Count, 'Every failed row is counted');
            // The sample limit counts failed rows too; which rows it holds follows the SystemId order.
            Engine.SetPreviewSample(5);
            Engine.Preview(Mapping.ID, Pass = 2, false, WouldInsert, WouldModify, WouldSkip, TempIssues);
            if TempIssues.FindFirst() then
                Assert.AreEqual(5, WouldInsert + TempIssues.Count, 'Sample limit')
            else
                Assert.AreEqual(5, WouldInsert, 'Sample limit');
        end;
        Engine.SetPreviewSample(0);
        Assert.AreEqual(3, Target.Count(), 'Preview wrote nothing');
        Target.Get(1);
        Assert.AreEqual('Existing', Target.Value, 'Existing row unchanged');
        NativeCleanup();
    end;

    /// <summary>#500 AC1/AC3: a router preview checks once, reports the unmatched line and writes nothing.</summary>
    [Test]
    procedure AC500_AC3_RouterPreview()
    var
        Router: Record "Copy Table Mapping ori";
        Known: Record "Copy Table Mapping ori";
        Unknown: Record "Copy Table Mapping ori";
        TempIssues: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori" temporary;
        Bound: Codeunit "Data Copy Tests ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
        EntryNo: Integer;
        Pass: Integer;
        WouldInsert: Integer;
        WouldModify: Integer;
        WouldSkip: Integer;
        Before: Text;
    begin
        Route410Setup(Router, Known, Unknown, EntryNo);
        AddRoute410(Router, 1, Known.ID, EmptyId);
        AddCondition410(Router, 1, 1, "Copy Route Rule Type ori"::FieldValue, 4, "Copy Route Operator ori"::Equals, 'K', 0, 0);
        Before := TargetSnapshot410();
        Commit();
        for Pass := 1 to 2 do begin
            Engine.SetDataExchEntry(EntryNo);
            BindSubscription(Bound);
            Engine.Preview(Router.ID, Pass = 2, false, WouldInsert, WouldModify, WouldSkip, TempIssues);
            Assert.AreEqual(1, Bound.TakeChecks500(), 'One check for a router preview');
            UnbindSubscription(Bound);
            Assert.AreEqual(1, WouldModify, 'The known line is planned');
            Assert.AreEqual(0, WouldInsert, 'The unmatched line is not planned');
            Assert.AreEqual(1, TempIssues.Count(), 'One issue line');
            TempIssues.FindFirst();
            Assert.AreEqual(TempIssues.Code::RouteUnmatched, TempIssues.Code, 'Issue code');
            Assert.AreEqual(1, TempIssues.Count, 'One failed line');
            Assert.AreEqual('2', TempIssues."Sample Lines", 'Sample names line 2');
        end;
        Engine.SetDataExchEntry(0);
        Assert.AreEqual(Before, TargetSnapshot410(), 'Preview writes nothing');
        ExchCleanup();
    end;
}
