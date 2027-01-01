namespace Origo.Bifrost.Orchestrator.Test;

using Microsoft.Inventory.Item;
using Microsoft.Inventory.Item.Catalog;
using Microsoft.Pricing.PriceList;
using Microsoft.Purchases.Vendor;
using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
// folder-import-fragment: import-chain-1.fragment
using System.IO;
using System.TestLibraries.Utilities;
// folder-import-fragment: import-chain-2.fragment

/// <summary>
/// Issue #361: import chains in one rollback scope. Runs with test isolation disabled (real commits), so a stray Commit between
/// the first write and the group commit would leave rows behind and fail AC2/AC3. Every test cleans up after itself and commits the cleanup.
/// </summary>
codeunit 96466 "Playbook Import Chain ori"
{
    Subtype = Test;
    TestPermissions = Disabled;
    RequiredTestIsolation = Disabled;

    var
        Assert: Codeunit "Library Assert";
        Lib: Codeunit "Playbook Test Library ori";
        MappingId361: Guid;
// folder-import-fragment: import-chain-3.fragment
        CommitGroupCodeTok: Label 'CG-288', Locked = true;
        ForeignDefCodeTok: Label 'F394FOREIGN', Locked = true;
        SingleTemplateTok: Label '{"mode":"write","source":"%1","item":"0","failOn":"%2"}', Locked = true;

    /// <summary>AC362 path binding preserves a listed folder and JSON-escaped filename in both member requests.</summary>
    [Test]
    procedure Folder362_AC_PathBinding()
    var
        Workspace: Codeunit "Playbook Workspace ori";
        Helper: Codeunit "Playbook JSON Helper ori";
        Item: JsonObject;
        Request: JsonObject;
        Token: JsonToken;
        Path: Text;
        ErrorText: Text;
    begin
        // [GIVEN] A listed path containing a folder and a JSON quote.
        Path := 'inbox/a"quoted.csv';
        Item.Add('path', Path);
        Workspace.Reset();
        Workspace.SetToken('_current', Item.AsToken());
        // [WHEN] Both storage-consuming member templates resolve the current item.
        Request.ReadFrom('{"path":"@_current.path"}');
        Assert.IsTrue(Helper.TryResolveWorkspaceRefs(Request, ErrorText), ErrorText);
        // [THEN] The path is a literal JSON value, not the index or an escaped replacement string.
        Request.Get('path', Token);
        Assert.AreEqual(Path, Token.AsValue().AsText(), 'Exact listed path');
        Workspace.Reset();
    end;

    // ---- Issue #361: import chains in one rollback scope. Stand-in types: Storage.Test.External (unknown Storage.* name,
    // external by the fail-closed rule) and DataExchange.Import.Test; the real Copy Run runs atomic on the Copy Marker tables. ----

    /// <summary>AC4: an external-effect step that is not last is a Verify finding and a run-time refusal; nothing runs.</summary>
    [Test]
    procedure Import361_AC4_ExternalNotLast()
    begin
        BuildChain361("Message Type ori"::"Test.Orchestrator.CommitGroupWrite", "Message Type ori"::"Storage.Test.External", "Message Type ori"::"Test.Orchestrator.CommitGroupWrite", '{"mode":"write","source":"CGX","item":"0"}');
        SetFlag(30);
        SetFlag(40);
        AssertFindingAndRefusal('CommitGroupExternalNotLast', 40);
    end;

    /// <summary>AC4: two external-effect steps in one group are refused.</summary>
    [Test]
    procedure Import361_AC4_TwoExternals()
    begin
        BuildChain361("Message Type ori"::"Test.Orchestrator.CommitGroupWrite", "Message Type ori"::"Storage.Test.External", "Message Type ori"::"Storage.Test.External", '{"mode":"write","source":"CGX","item":"0"}');
        SetFlag(30);
        SetFlag(40);
        AssertFindingAndRefusal('CommitGroupExternalTwice', 50, '', 40);
    end;

    /// <summary>AC1/AC3: an external-effect step as the last member is allowed; when it fails the earlier write is rolled back.</summary>
    [Test]
    procedure Import361_ExternalLast_RunsAndRollsBack()
    var
        InstanceId: Guid;
    begin
        BuildChain361("Message Type ori"::"Test.Orchestrator.CommitGroupWrite", "Message Type ori"::"Test.Orchestrator.CommitGroupWrite", "Message Type ori"::"Storage.Test.External", '{"mode":"write","source":"CGX","item":"0"}');
        SetFlag(30);
        SetFlag(40);
        Lib.RunPlaybook(CommitGroupCodeTok, InstanceId);
        AssertMarkers('CGA0|CGB0|CGX0');
        Cleanup();

        BuildChain361("Message Type ori"::"Test.Orchestrator.CommitGroupWrite", "Message Type ori"::"Test.Orchestrator.CommitGroupWrite", "Message Type ori"::"Storage.Test.External", '{"mode":"write","source":"CGX","item":"0","failOn":"0"}');
        SetFlag(30);
        SetFlag(40);
        Lib.RunPlaybook(CommitGroupCodeTok, InstanceId);
        AssertMarkers('');
        AssertInstanceStatus(InstanceId, "Playbook Inst. Status ori"::Failed);
        Cleanup();
    end;

    /// <summary>AC6: process true on a Data Exchange import member is a Verify finding and refused before anything runs.</summary>
    [Test]
    procedure Import361_AC6_ProcessTrueRefused()
    var
        Guard: Codeunit "Playbook Effect Guard ori";
        Request: JsonObject;
    begin
        BuildChain361("Message Type ori"::"DataExchange.Import.Test", "Message Type ori"::"Test.Orchestrator.CommitGroupWrite", "Message Type ori"::"Test.Orchestrator.CommitGroupWrite", '{"mode":"write","source":"CGX","item":"0"}');
        SetImportTemplate361('{"mode":"write","source":"CGI","item":"0","process":true}');
        SetFlag(30);
        SetFlag(40);
        AssertFindingAndRefusal('CommitGroupProcessTrue', 30);

        // The resolved request is checked before the handler runs, also when the value was built at run time.
        Request.ReadFrom('{"process":true}');
        asserterror Guard.CheckResolvedImportRequest(30, "Message Type ori"::"DataExchange.Import.Test", Request);
        Assert.ExpectedError('process true');
        Request.ReadFrom('{"process":false}');
        Guard.CheckResolvedImportRequest(30, "Message Type ori"::"DataExchange.Import.Test", Request);
    end;

    /// <summary>AC6: a process value that cannot be resolved at Verify time is an informational note, never an error.</summary>
    [Test]
    procedure Import361_ProcessUnresolved_IsInformational()
    var
        Verify: Codeunit "Playbook Verify ori";
        Findings: JsonArray;
        Finding: JsonToken;
        Token: JsonToken;
        Found: Boolean;
    begin
        BuildChain361("Message Type ori"::"DataExchange.Import.Test", "Message Type ori"::"Test.Orchestrator.CommitGroupWrite", "Message Type ori"::"Test.Orchestrator.CommitGroupWrite", '{"mode":"write","source":"CGX","item":"0"}');
        SetImportTemplate361('{"mode":"write","source":"CGI","item":"0","process":"@10.flag"}');
        SetFlag(30);
        SetFlag(40);
        Verify.GetFindings(CommitGroupCodeTok, Findings);
        foreach Finding in Findings do
            if Finding.AsObject().Get('code', Token) then
                if Token.AsValue().AsText() = 'CommitGroupModeUnresolved' then begin
                    Found := true;
                    Finding.AsObject().Get('severity', Token);
                    Assert.AreEqual('info', Token.AsValue().AsText(), 'Informational severity');
                end;
        Assert.IsTrue(Found, 'Unresolved process is noted');
        Cleanup();
    end;

    /// <summary>AC1: import stand-in, atomic Copy Run and a last write member in one group: one commit, target rows written, run Completed.</summary>
    [Test]
    procedure Import361_AC1_AtomicCopyRunInGroup()
    var
        Target: Record "Copy Marker Target ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        InstanceId: Guid;
    begin
        BuildCopyChain361(5, '', true);
        Lib.RunPlaybook(CommitGroupCodeTok, InstanceId);
        AssertInstanceStatus(InstanceId, "Playbook Inst. Status ori"::Completed);
        Assert.AreEqual(5, Target.Count(), 'Target rows written');
        CopyRun.SetRange("Mapping ID", MappingId361);
        Assert.AreEqual(1, CopyRun.Count(), 'One run row');
        CopyRun.FindFirst();
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Run Completed');
        Assert.AreEqual(5, CopyRun.Inserted, 'Inserted');
        AssertMarkers('CGI0|CGB0');
        CopyCleanup361();
    end;

    /// <summary>AC1: the atomic Copy Run member, dispatched under Omit Commit inside CommitBehavior::Error, never commits (a Commit would raise an error).</summary>
    [Test]
    procedure Import361_AC1_CopyRunMemberNeverCommits()
    var
        Target: Record "Copy Marker Target ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Step: Record "Playbook Step ori";
    begin
        BuildCopyChain361(5, '', true);
        Step.Get(CommitGroupCodeTok, 40);
        RunCopyMemberWithoutCommit(Step.GetRequestTemplate());
        Assert.AreEqual(5, Target.Count(), 'Target rows written without any inner Commit');
        CopyRun.SetRange("Mapping ID", MappingId361);
        Assert.AreEqual(1, CopyRun.Count(), 'One run row');
        CopyCleanup361();
    end;

    /// <summary>AC2: a failure in the Copy Run write pass (row 3) leaves no target rows, no run row and no import marker; the log carries the classified code and field numbers, not the copied value.</summary>
    [Test]
    procedure Import361_AC2_WritePassFailureRollsBack()
    var
        Target: Record "Copy Marker Target ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        StepLog: Record "Playbook Step Log ori";
        InstanceId: Guid;
    begin
        BuildCopyChain361(5, 'ZX-LEAK-TRIGGER-800', true);
        Lib.RunPlaybook(CommitGroupCodeTok, InstanceId);
        AssertInstanceStatus(InstanceId, "Playbook Inst. Status ori"::Failed);
        Assert.IsTrue(Target.IsEmpty(), 'No target rows');
        CopyRun.SetRange("Mapping ID", MappingId361);
        Assert.IsTrue(CopyRun.IsEmpty(), 'No run row');
        AssertMarkers('');
        StepLog.SetRange("Instance ID", InstanceId);
        StepLog.SetRange("Step No.", 40);
        StepLog.FindFirst();
        Assert.AreEqual(StepLog.Status::Failed, StepLog.Status, 'Copy Run failed');
        Assert.IsFalse(StepLog."Error Text".Contains('ZX-LEAK'), 'No copied value in the log: ' + StepLog."Error Text");
        Assert.IsFalse(StepLog."Error Text".Contains('Insert rejected'), 'Raw trigger text is not stored: ' + StepLog."Error Text");
        Assert.IsTrue(StepLog."Error Text".Contains(Format("Copy Issue Code ori"::"Trigger")), 'Classified code, by its caption in the session language, in the log: ' + StepLog."Error Text");
        // #501: the mapping and the target table by caption; a trigger error has no field.
        Assert.IsTrue(StepLog."Error Text".Contains('T361') and StepLog."Error Text".Contains(Target.TableCaption()), 'Mapping and target in the log: ' + StepLog."Error Text");
        StepLog.SetRange("Step No.", 30);
        StepLog.FindFirst();
        Assert.AreEqual(StepLog.Status::Cancelled, StepLog.Status, 'Import member shown as rolled back');
        CopyCleanup361();
    end;

    /// <summary>AC3: the last member fails after a good Copy Run: target rows, run row and earlier markers are all rolled back.</summary>
    [Test]
    procedure Import361_AC3_LastMemberFailureRollsBack()
    var
        Target: Record "Copy Marker Target ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        InstanceId: Guid;
    begin
        BuildCopyChain361(5, '', false);
        Lib.RunPlaybook(CommitGroupCodeTok, InstanceId);
        AssertInstanceStatus(InstanceId, "Playbook Inst. Status ori"::Failed);
        Assert.IsTrue(Target.IsEmpty(), 'No target rows');
        CopyRun.SetRange("Mapping ID", MappingId361);
        Assert.IsTrue(CopyRun.IsEmpty(), 'No run row');
        AssertMarkers('');
        CopyCleanup361();
    end;

    /// <summary>The trial pass aggregates every issue (code, field, count; no values) into the raised error before any target write.</summary>
    [Test]
    procedure Import361_TrialAggregatesBeforeWrite()
    var
        Target: Record "Copy Marker Target ori";
        Mapping: Record "Copy Table Mapping ori";
        StepLog: Record "Playbook Step Log ori";
        InstanceId: Guid;
    begin
        BuildCopyChain361(5, '', true);
        Mapping.Get(MappingId361);
        Mapping."Conflict Mode" := Mapping."Conflict Mode"::InsertOnly;
        Mapping.Modify(true);
        InsertTarget361(2);
        InsertTarget361(4);
        SyncCopyVersion361();
        Lib.RunPlaybook(CommitGroupCodeTok, InstanceId);
        StepLog.SetRange("Instance ID", InstanceId);
        StepLog.SetRange("Step No.", 40);
        StepLog.FindFirst();
        // The copy issue text follows the step language (caller session). Same split as 96485 Import358_AC2_TrialFailureNamesLine.
        if GlobalLanguage() = 1039 then begin
            Assert.IsTrue(StepLog."Error Text".Contains('Tvítekinn lykill'), 'Duplicate-key failure in the log: ' + StepLog."Error Text");
            Assert.IsTrue(StepLog."Error Text".Contains('2 færslur'), 'Count in the log: ' + StepLog."Error Text");
        end else begin
            Assert.IsTrue(StepLog."Error Text".Contains('DuplicateKey'), 'Code in the log: ' + StepLog."Error Text");
            Assert.IsTrue(StepLog."Error Text".Contains('2 row(s)'), 'Count in the log: ' + StepLog."Error Text");
        end;
        Assert.AreEqual(2, Target.Count(), 'Only the pre-existing rows remain');
        CopyCleanup361();
    end;

    /// <summary>AC5: a Copy Run that is not atomic in a group is a Verify finding and refused at run time; nothing executed.</summary>
    [Test]
    procedure Import361_AC5_NonAtomicCopyRunRefused()
    var
        Target: Record "Copy Marker Target ori";
    begin
        BuildCopyChain361(3, '', true);
        SetCopyTemplate361(3, false);
        AssertFindingAndRefusal('CommitGroupCopyNotAtomic', 40);
        Assert.IsTrue(Target.IsEmpty(), 'Nothing written');
        CopyCleanup361();
    end;

    /// <summary>#361 ruling 7853199723, AC1: a Data Exchange import stand-in, an atomic Copy Run without version and expectedCount, and a last member in one group: one commit, rows copied, entry kept.</summary>
    [Test]
    procedure Import361_AC1_DataExchangeCopyRunWithoutConfirmation()
    var
        Target: Record "Copy Exch Target ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        DataExch: Record "Data Exch.";
        InstanceId: Guid;
    begin
        BuildExchChain361(true);
        Lib.RunPlaybook(CommitGroupCodeTok, InstanceId);
        AssertInstanceStatus(InstanceId, "Playbook Inst. Status ori"::Completed);
        Assert.AreEqual(3, Target.Count(), 'Target rows written from the entry');
        DataExch.SetRange("Data Exch. Def Code", 'T353X361');
        Assert.AreEqual(1, DataExch.Count(), 'The import entry is committed with the group');
        CopyRun.SetRange("Mapping ID", MappingId361);
        Assert.AreEqual(1, CopyRun.Count(), 'One run row');
        CopyRun.FindFirst();
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Run Completed');
        Assert.AreEqual(3, CopyRun.Inserted, 'Inserted');
        AssertMarkers('CGI0|CGD0|CGB0');
        ExchCleanup361();
    end;

    /// <summary>A Data Exchange Copy Run stays atomic when the request says atomic:false: Verify has no CommitGroupCopyNotAtomic finding, the run is not refused, and the group commits.</summary>
    [Test]
    procedure Import361_DataExchangeAtomicFalseStillRuns()
    var
        Target: Record "Copy Exch Target ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        DataExch: Record "Data Exch.";
        Step: Record "Playbook Step ori";
        Guard: Codeunit "Playbook Effect Guard ori";
        Verify: Codeunit "Playbook Verify ori";
        Findings: JsonArray;
        Finding: JsonToken;
        Token: JsonToken;
        InstanceId: Guid;
    begin
        BuildExchChain361(true);
        Step.Get(CommitGroupCodeTok, 40);
        Step.SetRequestTemplate('{"code":"T361M","atomic":false,"sourceFilter":{"dataExchEntryNo":"@30.entryNo"}}');
        Step.Disabled := false;
        Step.Modify(true);
        Commit();

        Verify.GetFindings(CommitGroupCodeTok, Findings);
        foreach Finding in Findings do
            if Finding.AsObject().Get('code', Token) then
                Assert.AreNotEqual('CommitGroupCopyNotAtomic', Token.AsValue().AsText(), 'Verify keeps a Data Exchange run atomic');
        Step.Get(CommitGroupCodeTok, 30);
        Assert.AreEqual('', Guard.GetRunRefusal(Step), 'Runtime does not refuse the Data Exchange group');

        Lib.RunPlaybook(CommitGroupCodeTok, InstanceId);
        AssertInstanceStatus(InstanceId, "Playbook Inst. Status ori"::Completed);
        Assert.AreEqual(3, Target.Count(), 'Target rows written from the entry');
        DataExch.SetRange("Data Exch. Def Code", 'T353X361');
        Assert.AreEqual(1, DataExch.Count(), 'The import entry is committed with the group');
        CopyRun.SetRange("Mapping ID", MappingId361);
        Assert.AreEqual(1, CopyRun.Count(), 'One run row');
        CopyRun.FindFirst();
        Assert.IsTrue(CopyRun.Atomic, 'The run is atomic');
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Run Completed');
        AssertMarkers('CGI0|CGD0|CGB0');
        ExchCleanup361();
    end;

    /// <summary>#361 AC3 with a Data Exchange source: the last member fails; entry, target rows and run row are all gone.</summary>
    [Test]
    procedure Import361_AC3_DataExchangeLastMemberFailureRollsBack()
    var
        Target: Record "Copy Exch Target ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        DataExch: Record "Data Exch.";
        DataExchField: Record "Data Exch. Field";
        DataCopy: Codeunit "Data Copy Tests ori";
        InstanceId: Guid;
        MaxEntryNo: Integer;
        ForeignEntryNo: Integer;
    begin
        ForeignExchCleanup394();
        ForeignEntryNo := DataCopy.ExchNewEntry(ForeignDefCodeTok, false);
        DataCopy.ExchField(ForeignEntryNo, 'LINE', 1, 1, '', '', 'F394');
        Commit();
        BuildExchChain361(false);
        MaxEntryNo := 0;
        if DataExch.FindLast() then
            MaxEntryNo := DataExch."Entry No.";
        Clear(DataExch);
        Lib.RunPlaybook(CommitGroupCodeTok, InstanceId);
        AssertInstanceStatus(InstanceId, "Playbook Inst. Status ori"::Failed);
        Assert.IsTrue(Target.IsEmpty(), 'No target rows');
        DataExch.SetRange("Data Exch. Def Code", 'T353X361');
        Assert.IsTrue(DataExch.IsEmpty(), 'The import entry is gone');
        DataExchField.SetFilter("Data Exch. No.", '>%1', MaxEntryNo);
        Assert.IsTrue(DataExchField.IsEmpty(), 'The import fields are gone');
        CopyRun.SetRange("Mapping ID", MappingId361);
        Assert.IsTrue(CopyRun.IsEmpty(), 'No run row');
        AssertMarkers('');
        AssertForeignExchIntact394(ForeignEntryNo);
        ExchCleanup361();
        AssertForeignExchIntact394(ForeignEntryNo);
        ForeignExchCleanup394();
    end;

    /// <summary>#394 AC04: a Data Exchange entry that belongs to another definition is neither counted by nor removed by the import chain; the test deletes only the rows it created.</summary>
    [Test]
    procedure Scenario_AC04_ForeignDataExchRowDoesNotAffectImportChain()
    var
        Target: Record "Copy Exch Target ori";
        DataExch: Record "Data Exch.";
        DataCopy: Codeunit "Data Copy Tests ori";
        InstanceId: Guid;
        ForeignEntryNo: Integer;
    begin
        ForeignExchCleanup394();
        ForeignEntryNo := DataCopy.ExchNewEntry(ForeignDefCodeTok, false);
        DataCopy.ExchField(ForeignEntryNo, 'LINE', 1, 1, '', '', 'F394');
        Commit();

        BuildExchChain361(true);
        Lib.RunPlaybook(CommitGroupCodeTok, InstanceId);
        AssertInstanceStatus(InstanceId, "Playbook Inst. Status ori"::Completed);
        Assert.AreEqual(3, Target.Count(), 'Target rows written from the entry');
        DataExch.SetRange("Data Exch. Def Code", 'T353X361');
        Assert.AreEqual(1, DataExch.Count(), 'Exactly one import entry of the chain');
        DataExch.Reset();
        AssertForeignExchIntact394(ForeignEntryNo);
        ExchCleanup361();
        AssertForeignExchIntact394(ForeignEntryNo);
        ForeignExchCleanup394();
    end;

    /// <summary>The foreign header and its field, with the field value, are still there.</summary>
    local procedure AssertForeignExchIntact394(ForeignEntryNo: Integer)
    var
        DataExch: Record "Data Exch.";
        DataExchField: Record "Data Exch. Field";
    begin
        Assert.IsTrue(DataExch.Get(ForeignEntryNo), 'The foreign entry is still there');
        Assert.AreEqual(ForeignDefCodeTok, DataExch."Data Exch. Def Code", 'The foreign entry keeps its definition');
        DataExchField.SetRange("Data Exch. No.", ForeignEntryNo);
        Assert.AreEqual(1, DataExchField.Count(), 'The foreign field is still there');
        DataExchField.FindFirst();
        Assert.AreEqual('F394', DataExchField.GetValue(), 'The foreign field keeps its value');
    end;

    /// <summary>Deletes only the foreign rows of this test (marker definition code), never tenant-wide.</summary>
    local procedure ForeignExchCleanup394()
    var
        DataExch: Record "Data Exch.";
        DataExchField: Record "Data Exch. Field";
    begin
        DataExch.SetRange("Data Exch. Def Code", ForeignDefCodeTok);
        if DataExch.FindSet() then
            repeat
                DataExchField.SetRange("Data Exch. No.", DataExch."Entry No.");
                DataExchField.DeleteAll();
            until DataExch.Next() = 0;
        DataExch.DeleteAll();
        Commit();
    end;

    /// <summary>#361 AC5: outside Omit Commit a foreground Run without version and expectedCount still answers MissingParameter.</summary>
    [Test]
    procedure Import361_ForegroundRunWithoutConfirmationIsMissingParameter()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Copy Msg Handler ori";
        Request: JsonObject;
        Response: Text;
    begin
        BuildCopyChain361(3, '', true);
        Request.Add('code', 'T361');
        TempArgument.ID := CreateGuid();
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
        Handler.ExecuteRun(TempArgument);
        TempArgument.GetResponseJson().WriteTo(Response);
        Assert.IsTrue(Response.Contains('MissingParameter'), 'Foreground Run needs the confirmation: ' + Response);
        Assert.IsFalse(Response.Contains('"status":"Success"'), 'Nothing ran: ' + Response);
        Assert.IsTrue(Target361IsEmpty(), 'Nothing written');
        CopyCleanup361();
    end;

    local procedure Target361IsEmpty(): Boolean
    var
        Target: Record "Copy Marker Target ori";
    begin
        exit(Target.IsEmpty());
    end;

    /// <summary>Import stand-in (30, inserts a Data Exch. entry and returns entryNo), atomic Copy Run bound to it with no version or expectedCount (40), last member (50).</summary>
    local procedure BuildExchChain361(CompleteGroup: Boolean)
    var
        Mapping: Record "Copy Table Mapping ori";
        Step: Record "Playbook Step ori";
        DataCopy: Codeunit "Data Copy Tests ori";
        GroupFixture: Codeunit "Effect Contract Fixture ori";
        FailOn: Text;
    begin
        ExchCleanup361();
        DataCopy.ExchCreateDef('T353X361', false, 'LINE', 2);
        DataCopy.ExchMapping(Mapping, 'T361M', 'T353X361', 'LINE');
        DataCopy.ExchRule(Mapping, 1, 1, 0, '', '');
        MappingId361 := Mapping.ID;
        GroupFixture.SetCommitGroupWrite(false);
        Lib.CreatePlaybook(CommitGroupCodeTok);
        Lib.AddStep(CommitGroupCodeTok, 30, "Playbook Step Type ori"::Action, "Message Type ori"::"DataExchange.Import.Test", '{"mode":"write","source":"CGI","item":"0","exchDef":"T353X361"}', 0, '', 0);
        Lib.AddStep(CommitGroupCodeTok, 40, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.CopyMapping.Run", '{"code":"T361M","sourceFilter":{"dataExchEntryNo":"@30.entryNo"}}', 0, '', 0);
        Lib.AddStep(CommitGroupCodeTok, 45, "Playbook Step Type ori"::Action, "Message Type ori"::"DataExchange.Entry.Delete.Test", '{"mode":"write","source":"CGD","item":"0","entryNo":"@30.entryNo"}', 0, '', 0);
        if not CompleteGroup then
            FailOn := '0';
        Lib.AddStep(CommitGroupCodeTok, 50, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.CommitGroupWrite", StrSubstNo(SingleTemplateTok, 'CGB', FailOn), 0, '', 0);
        SetFlag(30);
        SetFlag(40);
        SetFlag(45);
        Step.Get(CommitGroupCodeTok, 30);
        Step."Result Log Paths" := 'entryNo';
        Step.Modify();
        Commit();
    end;

    local procedure ExchCleanup361()
    var
        DataCopy: Codeunit "Data Copy Tests ori";
    begin
        DataCopy.ExchCleanup();
        Cleanup();
    end;

    [CommitBehavior(CommitBehavior::Error)]
    local procedure RunCopyMemberWithoutCommit(RequestJson: Text)
    var
        Executor: Codeunit "Msg Executor ori";
    begin
        Executor.SetParameters("Message Type ori"::"Orchestrator.CopyMapping.Run", Format(CreateGuid(), 0, 4), RequestJson);
        Executor.SetOmitCommit(true, CommitGroupCodeTok, 40);
        Executor.Run();
    end;

    local procedure BuildChain361(First: Enum "Message Type ori"; Second: Enum "Message Type ori"; Third: Enum "Message Type ori"; ThirdTemplate: Text)
    var
        GroupFixture: Codeunit "Effect Contract Fixture ori";
    begin
        Cleanup();
        GroupFixture.SetCommitGroupWrite(false);
        Lib.CreatePlaybook(CommitGroupCodeTok);
        Lib.AddStep(CommitGroupCodeTok, 30, "Playbook Step Type ori"::Action, First, StrSubstNo(SingleTemplateTok, 'CGA', ''), 0, '', 0);
        Lib.AddStep(CommitGroupCodeTok, 40, "Playbook Step Type ori"::Action, Second, StrSubstNo(SingleTemplateTok, 'CGB', ''), 0, '', 0);
        Lib.AddStep(CommitGroupCodeTok, 50, "Playbook Step Type ori"::Action, Third, ThirdTemplate, 0, '', 0);
    end;

    local procedure SetImportTemplate361(Template: Text)
    var
        Step: Record "Playbook Step ori";
    begin
        Step.Get(CommitGroupCodeTok, 30);
        Step.SetRequestTemplate(Template);
        Step.Disabled := false;
        Step.Modify(true);
    end;

    /// <summary>Import stand-in (30, writes marker CGI0), atomic Copy Run on the Copy Marker tables (40), last member (50, marker CGB0, fails when asked).</summary>
    local procedure BuildCopyChain361(Rows: Integer; RowThreeValue: Text; CompleteGroup: Boolean)
    var
        Source: Record "Copy Marker Source ori";
        Mapping: Record "Copy Table Mapping ori";
        GroupFixture: Codeunit "Effect Contract Fixture ori";
        Index: Integer;
        FailOn: Text;
    begin
        CopyCleanup361();
        Cleanup();
        for Index := 1 to Rows do begin
            Source.Init();
            Source."No." := Index;
            Source.Value := 'ZX-LEAK-' + Format(Index, 0, 9);
            if (Index = 3) and (RowThreeValue <> '') then
                Source.Value := CopyStr(RowThreeValue, 1, MaxStrLen(Source.Value));
            Source.Amount := Index;
            Source.Insert();
        end;
        Mapping.Init();
        Mapping.ID := CreateGuid();
        Mapping.Validate("Source Table ID", Database::"Copy Marker Source ori");
        Mapping.Validate("Destination Table ID", Database::"Copy Marker Target ori");
        Mapping."Conflict Mode" := Mapping."Conflict Mode"::InsertOrModify;
        Mapping.Atomic := true;
        Mapping.Insert(true);
        Mapping.SelectAllFields();
        Mapping.Code := 'T361';
        Mapping.Modify(true);
        MappingId361 := Mapping.ID;
        GroupFixture.SetCommitGroupWrite(false);
        Lib.CreatePlaybook(CommitGroupCodeTok);
        Lib.AddStep(CommitGroupCodeTok, 30, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.CommitGroupWrite", StrSubstNo(SingleTemplateTok, 'CGI', ''), 0, '', 0);
        Lib.AddStep(CommitGroupCodeTok, 40, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.CopyMapping.Run", '{}', 0, '', 0);
        if CompleteGroup then
            FailOn := ''
        else
            FailOn := '0';
        Lib.AddStep(CommitGroupCodeTok, 50, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.CommitGroupWrite", StrSubstNo(SingleTemplateTok, 'CGB', FailOn), 0, '', 0);
        SetCopyTemplate361(Rows, true);
        SetFlag(30);
        SetFlag(40);
        Commit();
    end;

    local procedure SetCopyTemplate361(Rows: Integer; Atomic: Boolean)
    var
        Step: Record "Playbook Step ori";
        Mapping: Record "Copy Table Mapping ori";
        Template: JsonObject;
    begin
        Mapping.Get(MappingId361);
        Template.Add('code', 'T361');
        Template.Add('atomic', Atomic);
        Template.Add('expectedCount', Rows);
        Template.Add('version', Mapping.Version);
        Step.Get(CommitGroupCodeTok, 40);
        Step.SetRequestTemplate(Format(Template));
        Step.Disabled := false;
        Step.Modify(true);
    end;

    local procedure SyncCopyVersion361()
    var
        Source: Record "Copy Marker Source ori";
    begin
        SetCopyTemplate361(Source.Count(), true);
        Commit();
    end;

    local procedure InsertTarget361(No: Integer)
    var
        Target: Record "Copy Marker Target ori";
    begin
        Target.Init();
        Target."No." := No;
        Target.Insert();
        Commit();
    end;

    local procedure CopyCleanup361()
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
        Mapping.DeleteAll(true);
        Source.DeleteAll();
        Target.DeleteAll();
        Cleanup();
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
        StepLog: Record "Playbook Step Log ori";
        ErrorText: Text;
    begin
        Instance.Get(InstanceId);
        if Instance.Status <> Expected then begin
            StepLog.SetRange("Instance ID", InstanceId);
            StepLog.SetFilter("Error Text", '<>%1', '');
            if StepLog.FindSet() then
                repeat
                    ErrorText += StepLog."Error Text" + ' | ';
                until StepLog.Next() = 0;
        end;
        Assert.AreEqual(Expected, Instance.Status, 'Run status. ' + ErrorText);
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
// folder-import-fragment: import-chain-4.fragment

    /// <summary>#410: the import, a router Copy Run and the entry delete are one commit group; Verify has no finding and the lines are routed to their targets.</summary>
    [Test]
    procedure AC410_RouterInOneCommitGroup()
    var
        Router: Record "Copy Table Mapping ori";
        Known: Record "Copy Table Mapping ori";
        Other: Record "Copy Table Mapping ori";
        Route: Record "Copy Mapping Route ori";
        RouteTarget: Record "Copy Mapping Route Target ori";
        Condition: Record "Copy Mapping Route Cond ori";
        Target: Record "Copy Exch Target ori";
        DataCopy: Codeunit "Data Copy Tests ori";
        InstanceId: Guid;
    begin
        BuildExchChain361(true);
        Router.Get(MappingId361);
        DataCopy.ExchDeleteRule(Router, 1);
        DataCopy.ExchMapping(Known, 'T410K', 'T353X361', 'LINE');
        DataCopy.ExchRule(Known, 1, 1, 0, '', '');
        DataCopy.ExchRule(Known, 2, 3, 0, '', '');
        DataCopy.ExchMapping(Other, 'T410O', 'T353X361', 'LINE');
        DataCopy.ExchRule(Other, 1, 1, 0, '', '');
        DataCopy.ExchRule(Other, 2, 4, 0, '', '');
        Route.Init();
        Route."Router Mapping ID" := Router.ID;
        Route."Route No." := 1;
        Route.Insert(true);
        RouteTarget.Init();
        RouteTarget."Router Mapping ID" := Router.ID;
        RouteTarget."Route No." := 1;
        RouteTarget.Sequence := 1;
        RouteTarget."Target Mapping ID" := Known.ID;
        RouteTarget.Insert(true);
        Condition.Init();
        Condition."Router Mapping ID" := Router.ID;
        Condition."Route No." := 1;
        Condition."Line No." := 1;
        Condition."Rule Type" := "Copy Route Rule Type ori"::FieldValue;
        Condition."Column No." := 2;
        Condition.Operator := "Copy Route Operator ori"::Equals;
        Condition."Compare Value" := 'V1';
        Condition.Insert(true);
        Route."Route No." := 2;
        Route.Insert(true);
        RouteTarget."Route No." := 2;
        RouteTarget."Target Mapping ID" := Other.ID;
        RouteTarget.Insert(true);
        Condition."Route No." := 2;
        Condition.Operator := "Copy Route Operator ori"::NotEquals;
        Condition.Insert(true);
        Commit();
        Lib.RunPlaybook(CommitGroupCodeTok, InstanceId);
        AssertInstanceStatus(InstanceId, "Playbook Inst. Status ori"::Completed);
        Assert.AreEqual(3, Target.Count(), 'Every line is written by exactly one route');
        Target.Get('X361-1');
        Assert.AreEqual('V1', Target."Text 1", 'Route 1 target wrote line 1');
        Target.Get('X361-2');
        Assert.AreEqual('V2', Target."Text 2", 'Route 2 target wrote line 2');
        ExchCleanup361();
    end;

    /// <summary>#410 AC3/AC4 (ruling point 7): when the router refuses a line, the group rolls back the header record that an earlier member modified, the import and every target row. The last pass proves that the header is written when all lines are routed.</summary>
    [Test]
    procedure AC410_AC3_AC4_GroupRollsBackModifiedHeader()
    begin
        // Route 2 matches: only value Z (line 2 has no route), every line (line 1 has two routes), every line except V1 (valid).
        RunHeaderAndRouter410("Copy Route Operator ori"::Equals, 'Z', false);
        RunHeaderAndRouter410("Copy Route Operator ori"::NotEquals, 'Z', false);
        RunHeaderAndRouter410("Copy Route Operator ori"::NotEquals, 'V1', true);
    end;

    local procedure RunHeaderAndRouter410(SecondOperator: Enum "Copy Route Operator ori"; SecondValue: Text[250]; Succeeds: Boolean)
    var
        Router: Record "Copy Table Mapping ori";
        Header: Record "Copy Table Mapping ori";
        Known: Record "Copy Table Mapping ori";
        Vendor: Record Vendor;
        Target: Record "Copy Exch Target ori";
        DataExch: Record "Data Exch.";
        Step: Record "Playbook Step ori";
        DataCopy: Codeunit "Data Copy Tests ori";
        InstanceId: Guid;
        BeforeVersion: BigInteger;
    begin
        BuildExchChain361(true);
        if Vendor.Get('X361-1') then
            Vendor.Delete();
        Vendor.Init();
        Vendor."No." := 'X361-1';
        Vendor.Name := 'Before';
        Vendor."Name 2" := 'Untouched';
        Vendor.Insert();
        DataCopy.ExchMapping(Header, 'T410H', 'T353X361', 'LINE');
        Header.Validate("Destination Table ID", Database::Vendor);
        Header."Match Fields" := 'No.';
        Header."Conflict Mode" := Header."Conflict Mode"::ModifyOnly;
        Header.Modify(true);
        DataCopy.ExchRule(Header, 1, Vendor.FieldNo("No."), 0, '', '');
        DataCopy.ExchRule(Header, 2, Vendor.FieldNo(Name), 0, '', '');
        Router.Get(MappingId361);
        DataCopy.ExchDeleteRule(Router, 1);
        DataCopy.ExchMapping(Known, 'T410K', 'T353X361', 'LINE');
        DataCopy.ExchRule(Known, 1, 1, 0, '', '');
        DataCopy.ExchRule(Known, 2, 3, 0, '', '');
        AddValueRoute410(Router.ID, 1, Known.ID, "Copy Route Operator ori"::Equals, 'V1');
        AddValueRoute410(Router.ID, 2, Known.ID, SecondOperator, SecondValue);
        Lib.AddStep(CommitGroupCodeTok, 35, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.CopyMapping.Run", '{"code":"T410H","sourceFilter":{"dataExchEntryNo":"@30.entryNo"}}', 0, '', 0);
        SetFlag(35);
        // AddStep links every new step to the last one; a group runs by step number and refuses explicit links.
        Step.SetRange("Playbook Code", CommitGroupCodeTok);
        Step.ModifyAll("Next Step No. (Success)", 0);
        Step.ModifyAll("Next Step No. (Failure)", 0);
        Commit();
        Vendor.Get('X361-1');
        BeforeVersion := Vendor.SystemRowVersion;

        Lib.RunPlaybook(CommitGroupCodeTok, InstanceId);

        Vendor.Get('X361-1');
        Assert.AreEqual('Untouched', Vendor."Name 2", 'A field without a rule is never written');
        if Succeeds then begin
            AssertInstanceStatus(InstanceId, "Playbook Inst. Status ori"::Completed);
            Assert.AreEqual('V1', Vendor.Name, 'The header step writes the vendor');
            Assert.AreEqual(3, Target.Count(), 'Every line is routed');
        end else begin
            AssertInstanceStatus(InstanceId, "Playbook Inst. Status ori"::Failed);
            Assert.AreEqual('Before', Vendor.Name, 'The modified header is rolled back');
            Assert.AreEqual(BeforeVersion, Vendor.SystemRowVersion, 'The header row is not written at all');
            Assert.IsTrue(Target.IsEmpty(), 'No target row persists, not even for a valid line');
            DataExch.SetRange("Data Exch. Def Code", 'T353X361');
            Assert.IsTrue(DataExch.IsEmpty(), 'The import is rolled back');
        end;
        Vendor.Delete();
        ExchCleanup361();
        Commit();
    end;

    /// <summary>#410 AC7: the catalogue fixture. A known item is written to the price list line (7001) and then the item reference (5777), an unknown one to the catalogue item (5718), with the vendor header, the import and the entry delete in one commit group; Verify has no finding.</summary>
    [Test]
    procedure AC410_AC7_CatalogueFixtureInOneCommitGroup()
    var
        Verify: Codeunit "Playbook Verify ori";
        Findings: JsonArray;
        InstanceId: Guid;
    begin
        BuildCatalogue410(false);
        Verify.GetFindings(CommitGroupCodeTok, Findings);
        Assert.AreEqual(0, Findings.Count(), 'Verify has no finding: ' + Format(Findings));
        Lib.RunPlaybook(CommitGroupCodeTok, InstanceId);
        AssertInstanceStatus(InstanceId, "Playbook Inst. Status ori"::Completed);
        AssertCatalogue410('V1', 'V2', true);
        CleanupCatalogue410();
    end;

    /// <summary>#410 AC3/AC4/AC7: a refused line rolls back the vendor header, the import and all three catalogue tables; contents are compared.</summary>
    [Test]
    procedure AC410_AC7_CatalogueFixtureRollsBack()
    var
        DataExch: Record "Data Exch.";
        InstanceId: Guid;
        Before: Text;
    begin
        BuildCatalogue410(true);
        Before := CatalogueSnapshot410();
        Lib.RunPlaybook(CommitGroupCodeTok, InstanceId);
        AssertInstanceStatus(InstanceId, "Playbook Inst. Status ori"::Failed);
        Assert.AreEqual(Before, CatalogueSnapshot410(), 'The header and catalogue records are unchanged');
        AssertCatalogue410('Before', 'Before', false);
        DataExch.SetRange("Data Exch. Def Code", 'T353X361');
        Assert.IsTrue(DataExch.IsEmpty(), 'The import is rolled back');
        CleanupCatalogue410();
    end;

    local procedure BuildCatalogue410(LeaveLineUnrouted: Boolean)
    var
        Router: Record "Copy Table Mapping ori";
        Header: Record "Copy Table Mapping ori";
        Price: Record "Copy Table Mapping ori";
        Reference: Record "Copy Table Mapping ori";
        Catalogue: Record "Copy Table Mapping ori";
        Vendor: Record Vendor;
        Item: Record Item;
        PriceLine: Record "Price List Line";
        ItemReference: Record "Item Reference";
        NonstockItem: Record "Nonstock Item";
        Route: Record "Copy Mapping Route ori";
        RouteTarget: Record "Copy Mapping Route Target ori";
        Condition: Record "Copy Mapping Route Cond ori";
        Step: Record "Playbook Step ori";
        DataCopy: Codeunit "Data Copy Tests ori";
    begin
        CleanupCatalogue410();
        BuildExchChain361(true);
        Vendor.Init();
        Vendor."No." := 'X361-1';
        Vendor.Name := 'Before';
        Vendor."Name 2" := 'Untouched';
        Vendor.Insert();
        // Only the first imported item is known.
        Item.Init();
        Item."No." := 'X361-1';
        Item.Insert();
        PriceLine."Price List Code" := 'X361-1';
        PriceLine."Line No." := 10000;
        PriceLine."Asset No." := 'X361-1';
        PriceLine.Description := 'Before';
        PriceLine.Insert();
        ItemReference."Item No." := 'X361-1';
        ItemReference."Reference No." := 'X361-1';
        ItemReference.Description := 'Before';
        ItemReference.Insert();
        NonstockItem."Entry No." := 'X361-2';
        NonstockItem.Description := 'Before';
        NonstockItem.Insert();

        CatalogueMapping410(Header, 'T410H', Database::Vendor, 'No.');
        DataCopy.ExchRule(Header, 1, Vendor.FieldNo("No."), 0, '', '');
        DataCopy.ExchRule(Header, 2, Vendor.FieldNo(Name), 0, '', '');
        Header."Conflict Mode" := Header."Conflict Mode"::ModifyOnly;
        Header.Modify(true);
        CatalogueMapping410(Price, 'T410P', Database::"Price List Line", 'Price List Code,Asset No.');
        DataCopy.ExchRule(Price, 1, PriceLine.FieldNo("Price List Code"), 0, '', '');
        DataCopy.ExchRule(Price, 1, PriceLine.FieldNo("Asset No."), 0, '', '');
        DataCopy.ExchRule(Price, 2, PriceLine.FieldNo(Description), 0, '', '');
        CatalogueMapping410(Reference, 'T410F', Database::"Item Reference", 'Item No.,Reference No.');
        DataCopy.ExchRule(Reference, 1, ItemReference.FieldNo("Item No."), 0, '', '');
        DataCopy.ExchRule(Reference, 1, ItemReference.FieldNo("Reference No."), 0, '', '');
        DataCopy.ExchRule(Reference, 2, ItemReference.FieldNo(Description), 0, '', '');
        CatalogueMapping410(Catalogue, 'T410C', Database::"Nonstock Item", 'Entry No.');
        DataCopy.ExchRule(Catalogue, 1, NonstockItem.FieldNo("Entry No."), 0, '', '');
        DataCopy.ExchRule(Catalogue, 2, NonstockItem.FieldNo(Description), 0, '', '');

        Router.Get(MappingId361);
        DataCopy.ExchDeleteRule(Router, 1);
        Route."Router Mapping ID" := Router.ID;
        Route."Route No." := 1;
        Route.Insert(true);
        Route."Route No." := 2;
        Route.Insert(true);
        RouteTarget."Router Mapping ID" := Router.ID;
        RouteTarget."Route No." := 1;
        RouteTarget.Sequence := 1;
        RouteTarget."Target Mapping ID" := Price.ID;
        RouteTarget.Insert(true);
        RouteTarget.Sequence := 2;
        RouteTarget."Target Mapping ID" := Reference.ID;
        RouteTarget.Insert(true);
        RouteTarget."Route No." := 2;
        RouteTarget.Sequence := 1;
        RouteTarget."Target Mapping ID" := Catalogue.ID;
        RouteTarget.Insert(true);
        Condition."Router Mapping ID" := Router.ID;
        Condition."Route No." := 1;
        Condition."Line No." := 1;
        Condition."Column No." := 1;
        Condition."Rule Type" := "Copy Route Rule Type ori"::LookupExists;
        Condition."Lookup Table ID" := Database::Item;
        Condition."Lookup Field ID" := Item.FieldNo("No.");
        Condition.Insert(true);
        Condition."Route No." := 2;
        Condition."Rule Type" := "Copy Route Rule Type ori"::LookupNotExists;
        Condition.Insert(true);
        if LeaveLineUnrouted then begin
            // Line 3 (value V3) then matches no route, after lines 1 and 2 have been routed.
            Condition."Line No." := 2;
            Condition."Rule Type" := "Copy Route Rule Type ori"::FieldValue;
            Condition."Column No." := 2;
            Condition.Operator := "Copy Route Operator ori"::NotEquals;
            Condition."Compare Value" := 'V3';
            Condition."Lookup Table ID" := 0;
            Condition."Lookup Field ID" := 0;
            Condition.Insert(true);
        end;

        Lib.AddStep(CommitGroupCodeTok, 35, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.CopyMapping.Run", '{"code":"T410H","sourceFilter":{"dataExchEntryNo":"@30.entryNo"}}', 0, '', 0);
        SetFlag(35);
        // AddStep links every new step to the last one; a group runs by step number and refuses explicit links.
        Step.SetRange("Playbook Code", CommitGroupCodeTok);
        Step.ModifyAll("Next Step No. (Success)", 0);
        Step.ModifyAll("Next Step No. (Failure)", 0);
        if Step.FindSet() then
            repeat
                Lib.AddStatusSuccessCondition(CommitGroupCodeTok, Step."Step No.");
            until Step.Next() = 0;
        Commit();
    end;

    local procedure CatalogueMapping410(var Mapping: Record "Copy Table Mapping ori"; MappingCode: Code[20]; TableNo: Integer; MatchFields: Text)
    var
        DataCopy: Codeunit "Data Copy Tests ori";
    begin
        DataCopy.ExchMapping(Mapping, MappingCode, 'T353X361', 'LINE');
        Mapping.Validate("Destination Table ID", TableNo);
        Mapping."Match Fields" := CopyStr(MatchFields, 1, MaxStrLen(Mapping."Match Fields"));
        // The fixture writes catalogue rows without a price list header; field validation is not what it tests.
        Mapping."Validate Fields" := false;
        Mapping.Modify(true);
    end;

    local procedure CatalogueSnapshot410() Result: Text
    var
        Vendor: Record Vendor;
        PriceLine: Record "Price List Line";
        ItemReference: Record "Item Reference";
        NonstockItem: Record "Nonstock Item";
    begin
        Vendor.Get('X361-1');
        Result := Vendor.Name + '|' + Vendor."Name 2" + '|' + Format(Vendor.SystemRowVersion) + ';';
        PriceLine.SetFilter("Price List Code", 'X361-*');
        if PriceLine.FindSet() then
            repeat
                Result += PriceLine."Price List Code" + '|' + PriceLine."Asset No." + '|' + PriceLine.Description + '|' + Format(PriceLine.SystemRowVersion) + ';';
            until PriceLine.Next() = 0;
        ItemReference.SetFilter("Item No.", 'X361-*');
        if ItemReference.FindSet() then
            repeat
                Result += ItemReference."Item No." + '|' + ItemReference."Reference No." + '|' + ItemReference.Description + '|' + Format(ItemReference.SystemRowVersion) + ';';
            until ItemReference.Next() = 0;
        NonstockItem.SetFilter("Entry No.", 'X361-*');
        if NonstockItem.FindSet() then
            repeat
                Result += NonstockItem."Entry No." + '|' + NonstockItem.Description + '|' + Format(NonstockItem.SystemRowVersion) + ';';
            until NonstockItem.Next() = 0;
    end;

    local procedure AssertCatalogue410(KnownText: Text; UnknownText: Text; Written: Boolean)
    var
        PriceLine: Record "Price List Line";
        ItemReference: Record "Item Reference";
        NonstockItem: Record "Nonstock Item";
    begin
        PriceLine.SetRange("Price List Code", 'X361-1');
        Assert.AreEqual(1, PriceLine.Count(), 'One price line for the known item');
        PriceLine.FindFirst();
        Assert.AreEqual(KnownText, PriceLine.Description, 'Price line of the known item');
        ItemReference.SetRange("Item No.", 'X361-1');
        Assert.AreEqual(1, ItemReference.Count(), 'One reference for the known item');
        ItemReference.FindFirst();
        Assert.AreEqual(KnownText, ItemReference.Description, 'Reference of the known item');
        NonstockItem.Get('X361-2');
        Assert.AreEqual(UnknownText, NonstockItem.Description, 'Catalogue item of an unknown line');
        Assert.AreEqual(Written, NonstockItem.Get('X361-3'), 'Catalogue item created for the other unknown line');
    end;

    local procedure CleanupCatalogue410()
    var
        Vendor: Record Vendor;
        Item: Record Item;
        PriceLine: Record "Price List Line";
        ItemReference: Record "Item Reference";
        NonstockItem: Record "Nonstock Item";
    begin
        ExchCleanup361();
        if Vendor.Get('X361-1') then
            Vendor.Delete();
        if Item.Get('X361-1') then
            Item.Delete();
        PriceLine.SetFilter("Price List Code", 'X361-*');
        PriceLine.DeleteAll();
        ItemReference.SetFilter("Item No.", 'X361-*');
        ItemReference.DeleteAll();
        NonstockItem.SetFilter("Entry No.", 'X361-*');
        NonstockItem.DeleteAll();
        Commit();
    end;

    local procedure AddValueRoute410(RouterId: Guid; RouteNo: Integer; TargetId: Guid; Operator: Enum "Copy Route Operator ori"; CompareValue: Text[250])
    var
        Route: Record "Copy Mapping Route ori";
        RouteTarget: Record "Copy Mapping Route Target ori";
        Condition: Record "Copy Mapping Route Cond ori";
    begin
        Route."Router Mapping ID" := RouterId;
        Route."Route No." := RouteNo;
        Route.Insert(true);
        RouteTarget."Router Mapping ID" := RouterId;
        RouteTarget."Route No." := RouteNo;
        RouteTarget.Sequence := 1;
        RouteTarget."Target Mapping ID" := TargetId;
        RouteTarget.Insert(true);
        Condition."Router Mapping ID" := RouterId;
        Condition."Route No." := RouteNo;
        Condition."Line No." := 1;
        Condition."Rule Type" := "Copy Route Rule Type ori"::FieldValue;
        Condition."Column No." := 2;
        Condition.Operator := Operator;
        Condition."Compare Value" := CompareValue;
        Condition.Insert(true);
    end;
}
