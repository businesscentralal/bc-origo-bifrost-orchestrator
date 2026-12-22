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
/// #353/#354 Copy Table from a Data Exchange source.
/// Shared fixtures and event subscribers: codeunit 96407 "Data Copy Test Library ori".
/// </summary>
codeunit 96476 "Data Copy Tests ori"
{
    Subtype = Test;
    RequiredTestIsolation = Disabled;
    TestPermissions = Disabled;

    var
        CopyLib: Codeunit "Data Copy Test Library ori";
        Assert: Codeunit "Library Assert";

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
        CopyLib.ExchCleanup();
        CopyLib.ExchCreateDef('T353X', true, 'HDR', 2);
        CopyLib.ExchCreateLineDef('T353X', 'LIN', 2);
        EntryNo := CopyLib.ExchNewEntry('T353X', false);
        // Three headers (Line No. 1..3) and 2, 3 and 1 lines (Line No. 1..6 of the other line definition).
        for HeaderNo := 1 to 3 do begin
            CopyLib.ExchField(EntryNo, 'HDR', HeaderNo, -1, 'H' + Format(HeaderNo), '', '');
            CopyLib.ExchField(EntryNo, 'HDR', HeaderNo, 1, 'H' + Format(HeaderNo), '', 'HK' + Format(HeaderNo));
            CopyLib.ExchField(EntryNo, 'HDR', HeaderNo, 2, 'H' + Format(HeaderNo), '', 'Header ' + Format(HeaderNo));
        end;
        Owners.Add(1);
        Owners.Add(1);
        Owners.Add(2);
        Owners.Add(2);
        Owners.Add(2);
        Owners.Add(3);
        for LineCount := 1 to Owners.Count() do begin
            CopyLib.ExchField(EntryNo, 'LIN', LineCount, -1, 'L' + Format(LineCount), 'H' + Format(Owners.Get(LineCount)), '');
            CopyLib.ExchField(EntryNo, 'LIN', LineCount, 1, 'L' + Format(LineCount), 'H' + Format(Owners.Get(LineCount)), 'LK' + Format(LineCount));
            CopyLib.ExchField(EntryNo, 'LIN', LineCount, 2, 'L' + Format(LineCount), 'H' + Format(Owners.Get(LineCount)), 'Line ' + Format(LineCount));
        end;
        CopyLib.ExchMapping(Header, 'T353H', 'T353X', 'HDR');
        CopyLib.ExchRule(Header, 1, 1, 0, '', '');
        CopyLib.ExchRule(Header, 2, 3, 0, '', '');
        CopyLib.ExchMapping(Line, 'T353L', 'T353X', 'LIN');
        CopyLib.ExchRule(Line, 1, 1, 0, '', '');
        CopyLib.ExchRule(Line, 2, 3, 0, '', '');
        CopyLib.ExchRule(Line, 0, 2, 1, 'T353H', 'Code');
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
        CopyLib.ExchCleanup();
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
        CopyLib.ExchCleanup();
        CopyLib.ExchCreateDef('T353X', true, 'HDR', 2);
        CopyLib.ExchCreateLineDef('T353X', 'LIN', 2);
        EntryNo := CopyLib.ExchNewEntry('T353X', false);
        CopyLib.ExchField(EntryNo, 'HDR', 1, -1, 'H1', '', '');
        CopyLib.ExchField(EntryNo, 'HDR', 1, 1, 'H1', '', 'HK1');
        CopyLib.ExchField(EntryNo, 'HDR', 1, 2, 'H1', '', 'Header 1');
        CopyLib.ExchField(EntryNo, 'LIN', 1, -1, 'L1', 'H1', '');
        CopyLib.ExchField(EntryNo, 'LIN', 1, 1, 'L1', 'H1', 'LK1');
        CopyLib.ExchField(EntryNo, 'LIN', 1, 2, 'L1', 'H1', 'Line 1');
        // The parent is already present in the target before the entry is copied.
        Target.Init();
        Target.Code := 'HK1';
        Target."Text 1" := 'Existing header';
        Target.Insert();
        CopyLib.ExchMapping(Header, 'T353H', 'T353X', 'HDR');
        Header."Conflict Mode" := Header."Conflict Mode"::SkipExisting;
        Header.Modify();
        CopyLib.ExchRule(Header, 1, 1, 0, '', '');
        CopyLib.ExchRule(Header, 2, 3, 0, '', '');
        CopyLib.ExchMapping(Line, 'T353L', 'T353X', 'LIN');
        CopyLib.ExchRule(Line, 1, 1, 0, '', '');
        CopyLib.ExchRule(Line, 2, 3, 0, '', '');
        CopyLib.ExchRule(Line, 0, 2, 1, 'T353H', 'Code');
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
        CopyLib.ExchCleanup();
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
        CopyLib.ExchCleanup();
        CopyLib.ExchCreateDef('T353C', false, 'LINE', 5);
        EntryNo := CopyLib.ExchNewEntry('T353C', false);
        for Index := 1 to 1000 do begin
            CopyLib.ExchField(EntryNo, 'LINE', Index, 1, '', '', 'K' + Format(Index, 4, '<Integer,4><Filler Character,0>'));
            CopyLib.ExchField(EntryNo, 'LINE', Index, 2, '', '', 'new ' + Format(Index));
            CopyLib.ExchField(EntryNo, 'LINE', Index, 3, '', '', 'two ' + Format(Index));
        end;
        CopyLib.ExchMapping(Mapping, 'T353F', 'T353C', 'LINE');
        CopyLib.ExchRule(Mapping, 1, 1, 0, '', '');
        CopyLib.ExchRule(Mapping, 2, 3, 0, '', '');
        CopyLib.ExchRule(Mapping, 3, 4, 0, '', '');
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
        CopyLib.ExchCleanup();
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
        CopyLib.ExchCleanup();
        Target.DeleteAll();
        CopyLib.ExchCreateDef('T353Q', false, 'QUERY', 3);
        CopyLib.ExchNameColumn('T353Q', 'QUERY', 1, 'No');
        CopyLib.ExchNameColumn('T353Q', 'QUERY', 2, 'Name');
        CopyLib.ExchNameColumn('T353Q', 'QUERY', 3, 'City');
        EntryNo := CopyLib.ExchNewEntry('T353Q', false);
        CopyLib.ExchField(EntryNo, 'QUERY', 1, 1, '', '', 'Q10000');
        CopyLib.ExchField(EntryNo, 'QUERY', 1, 2, '', '', 'Adatum Corporation');
        CopyLib.ExchField(EntryNo, 'QUERY', 1, 3, '', '', 'Reykjavik');
        CopyLib.ExchField(EntryNo, 'QUERY', 2, 1, '', '', 'Q20000');
        CopyLib.ExchField(EntryNo, 'QUERY', 2, 2, '', '', 'Trey Research');
        CopyLib.ExchField(EntryNo, 'QUERY', 2, 3, '', '', 'Akureyri');
        CopyLib.ExchField(EntryNo, 'QUERY', 3, 1, '', '', 'Q30000');
        CopyLib.ExchField(EntryNo, 'QUERY', 3, 2, '', '', 'School of Fine Art');
        CopyLib.ExchMapping(Mapping, 'T353QM', 'T353Q', 'QUERY');
        CopyLib.ExchRule(Mapping, 1, 1, 0, '', '');
        CopyLib.ExchRule(Mapping, 2, 3, 0, '', '');
        CopyLib.ExchRule(Mapping, 3, 4, 0, '', '');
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
        CopyLib.ExchCleanup();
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
        CopyLib.ExchCleanup();
        CopyLib.ExchCreateDef('T353L3', false, 'LINE', 5);
        EntryNo := CopyLib.ExchNewEntry('T353L3', false);
        Medium := PadStr('', 600, 'm');
        Huge := PadStr('', 3000, 'h');
        CopyLib.ExchField(EntryNo, 'LINE', 1, 1, '', '', 'LONG1');
        CopyLib.ExchField(EntryNo, 'LINE', 1, 2, '', '', Medium);
        CopyLib.ExchField(EntryNo, 'LINE', 1, 3, '', '', Huge);
        CopyLib.ExchMapping(Mapping, 'T353V', 'T353L3', 'LINE');
        CopyLib.ExchRule(Mapping, 1, 1, 0, '', '');
        CopyLib.ExchRule(Mapping, 2, 5, 0, '', '');
        CopyLib.ExchRule(Mapping, 2, 6, 0, '', '');
        CopyLib.ExchRule(Mapping, 3, 3, 0, '', '');
        // Column 5 is in the definition but absent in the line.
        CopyLib.ExchRule(Mapping, 5, 4, 0, '', '');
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
        CopyLib.ExchDeleteRule(Mapping, 3);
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
        CopyLib.ExchCleanup();
    end;

    /// <summary>#353 AC4: a foreign entry, a missing entry and a definition mismatch all answer NotFound.</summary>
    [Test]
    procedure AC353_AC4_ForeignMissingMismatchedEntry()
    var
        Mapping: Record "Copy Table Mapping ori";
        TempIssues: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori" temporary;
        Engine: Codeunit "Internal Copy Table ori";
        Bound: Codeunit "Data Copy Test Library ori";
        Own: Integer;
        Foreign: Integer;
        Other: Integer;
        WouldInsert: Integer;
        WouldModify: Integer;
        WouldSkip: Integer;
    begin
        CopyLib.ExchCleanup();
        CopyLib.ExchCreateDef('T353A', false, 'LINE', 2);
        CopyLib.ExchCreateDef('T353B', false, 'LINE', 2);
        Own := CopyLib.ExchNewEntry('T353A', false);
        Foreign := CopyLib.ExchNewEntry('T353A', false);
        Bound.ExchSetForeignEntry(Foreign);
        BindSubscription(Bound);
        Other := CopyLib.ExchNewEntry('T353B', false);
        CopyLib.ExchField(Own, 'LINE', 1, 1, '', '', 'A1');
        CopyLib.ExchMapping(Mapping, 'T353O', 'T353A', 'LINE');
        CopyLib.ExchRule(Mapping, 1, 1, 0, '', '');
        Commit();
        Engine.SetDataExchEntry(Own);
        Engine.Preview(Mapping.ID, false, false, WouldInsert, WouldModify, WouldSkip, TempIssues);
        Assert.AreEqual(1, WouldInsert, 'Own entry previews ' + CopyLib.ExchIssues(TempIssues));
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
        CopyLib.ExchCleanup();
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
        CopyLib.Exch354Setup(Mapping, EntryA, EntryB, 'X354-A', 'X354-B');
        CopyLib.ExchField(EntryB, 'LINE', 3, 1, '', '', 'X354-B3');
        Commit();
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", CopyLib.Exch354Request(Mapping, EntryA, -1, 0));
        CopyLib.MsgAssertSuccess(Response);
        Assert.AreEqual(2, CopyLib.Exch354Int(Response, 'expectedCount'), 'Preview counts only entry A lines');
        Version := CopyLib.Exch354Int(Response, 'version');
        Assert.AreEqual(CopyLib.Exch354Scoped(Mapping.Version, EntryA), Version, 'Preview returns the entry-scoped version');
        Assert.AreNotEqual(Mapping.Version, Version, 'Scoped version differs from the header version');
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLib.Exch354Request(Mapping, EntryA, 2, Version));
        CopyLib.MsgAssertSuccess(Response);
        Assert.AreEqual(2, Target.Count(), 'Run wrote entry A lines only');
        Assert.IsTrue(Target.Get('X354-A1') and Target.Get('X354-A2'), 'Entry A lines written');
        Target.SetFilter(Code, 'X354-B*');
        Assert.IsTrue(Target.IsEmpty(), 'Entry B untouched by Run');
        Target.Reset();
        CopyRun.SetRange("Mapping ID", Mapping.ID);
        CopyRun.FindFirst();
        Assert.AreEqual(EntryA, CopyRun."Data Exch. Entry No.", 'Run history records the entry number');

        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", CopyLib.Exch354Request(Mapping, EntryB, -1, 0));
        CopyLib.MsgAssertSuccess(Response);
        Assert.AreEqual(3, CopyLib.Exch354Int(Response, 'expectedCount'), 'Preview counts only entry B lines');
        Version := CopyLib.Exch354Int(Response, 'version');
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", CopyLib.Exch354Request(Mapping, EntryB, 3, Version));
        CopyLib.MsgAssertSuccess(Response);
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
        CopyLib.ExchCleanup();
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
        CopyLib.Exch354Setup(Mapping, EntryA, EntryB, 'X354-A', 'X354-B');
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
            CopyLib.Exch354AssertInvalid(Mapping.Code, Shape);
        // A table mapping refuses any sourceFilter, including null and {}.
        CopyLib.MsgSetup(Table, 1);
        Commit();
        CopyLib.Exch354AssertInvalid(Table.Code, ',"sourceFilter":null');
        CopyLib.Exch354AssertInvalid(Table.Code, ',"sourceFilter":{}');
        CopyLib.Exch354AssertInvalid(Table.Code, ',"sourceFilter":{"dataExchEntryNo":' + Format(EntryA, 0, 9) + '}');
        Assert.IsTrue(Target.IsEmpty(), 'Nothing written');
        CopyLib.MsgCleanup();
        CopyLib.ExchCleanup();
    end;

    /// <summary>#354 AC3: a foreign, deleted or other-definition entry answers the same RecordNotFound as an unknown entry; nothing is read or written.</summary>
    [Test]
    procedure AC354_AC3_ForeignDeletedMismatch()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Target: Record "Copy Exch Target ori";
        Bound: Codeunit "Data Copy Test Library ori";
        Types: List of [Enum "Message Type ori"];
        MessageType: Enum "Message Type ori";
        EntryA: Integer;
        Foreign: Integer;
        Other: Integer;
        Unknown: Text;
    begin
        CopyLib.Exch354Setup(Mapping, EntryA, Foreign, 'X354-A', 'X354-F');
        CopyLib.ExchCreateDef('T353Z', false, 'LINE', 2);
        Other := CopyLib.ExchNewEntry('T353Z', false);
        CopyLib.ExchField(Other, 'LINE', 1, 1, '', '', 'X354-Z1');
        Bound.ExchSetForeignEntry(Foreign);
        BindSubscription(Bound);
        Commit();
        Types.Add("Message Type ori"::"Orchestrator.CopyMapping.Preview");
        Types.Add("Message Type ori"::"Orchestrator.CopyMapping.Run");
        Types.Add("Message Type ori"::"Orchestrator.CopyMapping.Enqueue");
        foreach MessageType in Types do begin
            Unknown := CopyLib.MsgDispatchText(MessageType, CopyLib.Exch354Request(Mapping, 2000000000, 1, 1));
            CopyLib.MsgAssertSameNotFound(CopyLib.MsgDispatchText(MessageType, CopyLib.Exch354Request(Mapping, Foreign, 2, Mapping.Version)), Unknown);
            CopyLib.MsgAssertSameNotFound(CopyLib.MsgDispatchText(MessageType, CopyLib.Exch354Request(Mapping, Other, 1, Mapping.Version)), Unknown);
        end;
        UnbindSubscription(Bound);
        Assert.IsFalse(Unknown.Contains('X354'), 'No entry contents in the answer');
        CopyRun.SetRange("Mapping ID", Mapping.ID);
        Assert.IsTrue(CopyRun.IsEmpty(), 'No run row for a foreground refusal');
        Assert.IsTrue(Target.IsEmpty(), 'Nothing written');
        CopyLib.ExchCleanup();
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
        CopyLib.Exch354Setup(Mapping, EntryA, EntryB, 'X354-S', 'X354-S');
        Commit();
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", CopyLib.Exch354Request(Mapping, EntryA, -1, 0));
        CopyLib.MsgAssertSuccess(Response);
        Version := CopyLib.Exch354Int(Response, 'version');
        CopyLib.MsgAssertRefused(CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLib.Exch354Request(Mapping, EntryB, 2, Version)), 'VersionChanged');
        CopyLib.MsgAssertRefused(CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", CopyLib.Exch354Request(Mapping, EntryB, 2, Version)), 'VersionChanged');
        Assert.IsTrue(Target.IsEmpty(), 'Nothing written after a mismatched entry');
        CopyLib.ExchField(EntryA, 'LINE', 3, 1, '', '', 'X354-S3');
        Commit();
        CopyLib.MsgAssertRefused(CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLib.Exch354Request(Mapping, EntryA, 2, Version)), 'PreconditionFailed');
        Assert.IsTrue(Target.IsEmpty(), 'Nothing written after a changed count');
        CopyLib.MsgAssertSuccess(CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLib.Exch354Request(Mapping, EntryA, 3, Version)));
        Assert.AreEqual(3, Target.Count(), 'Unchanged Preview confirmation runs');
        CopyLib.ExchCleanup();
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
        CopyLib.Exch354Setup(Mapping, EntryA, EntryB, 'X354-A', 'X354-B');
        Commit();
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", CopyLib.Exch354Request(Mapping, EntryA, -1, 0));
        Version := CopyLib.Exch354Int(Response, 'version');
        CopyLib.MsgAssertSuccess(CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", CopyLib.Exch354Request(Mapping, EntryA, 2, Version)));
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
        CopyLib.ExchCleanup();
    end;

    /// <summary>#354 ruling 7806172738 point 2b/2c with #355 on main: an entry deleted between batches fails the atomic run with NotFound and leaves the target unchanged.</summary>
    [Test]
    procedure AC354_AC5_EntryDeletedBetweenBatches()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Target: Record "Copy Exch Target ori";
        Engine: Codeunit "Internal Copy Table ori";
        Bound: Codeunit "Data Copy Test Library ori";
        EmptyId: Guid;
        EntryA: Integer;
        EntryB: Integer;
    begin
        CopyLib.Exch354Setup(Mapping, EntryA, EntryB, 'X354-A', 'X354-B');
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
        CopyLib.ExchCleanup();
    end;
}
