namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
#if FOLDER_IMPORT_INTEGRATION
using Origo.Bifrost.Attachments;
using Origo.Bifrost.Attachments.Test;
#endif
using System.IO;
using System.TestLibraries.Utilities;
#if FOLDER_IMPORT_INTEGRATION
using System.Text;
using System.Utilities;
#endif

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
#if FOLDER_IMPORT_INTEGRATION
        FolderBeforeStage362: Guid;
        FolderDef362: Code[20];
        FolderBeforeEntry362: Integer;
#endif
        CommitGroupCodeTok: Label 'CG-288', Locked = true;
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
        Assert.IsTrue(StepLog."Error Text".Contains('Trigger'), 'Classified code in the log: ' + StepLog."Error Text");
        Assert.IsTrue(StepLog."Error Text".Contains('target field 0') or StepLog."Error Text".Contains('markreitur 0'), 'Field metadata in the log: ' + StepLog."Error Text");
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
        Assert.IsTrue(StepLog."Error Text".Contains('DuplicateKey'), 'Code in the log: ' + StepLog."Error Text");
        Assert.IsTrue(StepLog."Error Text".Contains('2 row(s)'), 'Count in the log: ' + StepLog."Error Text");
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
        Assert.AreEqual(1, DataExch.Count(), 'The import entry is committed with the group');
        CopyRun.SetRange("Mapping ID", MappingId361);
        Assert.AreEqual(1, CopyRun.Count(), 'One run row');
        CopyRun.FindFirst();
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Run Completed');
        Assert.AreEqual(3, CopyRun.Inserted, 'Inserted');
        AssertMarkers('CGI0|CGB0');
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
        Assert.AreEqual(1, DataExch.Count(), 'The import entry is committed with the group');
        CopyRun.SetRange("Mapping ID", MappingId361);
        Assert.AreEqual(1, CopyRun.Count(), 'One run row');
        CopyRun.FindFirst();
        Assert.IsTrue(CopyRun.Atomic, 'The run is atomic');
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Run Completed');
        AssertMarkers('CGI0|CGB0');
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
        InstanceId: Guid;
    begin
        BuildExchChain361(false);
        Lib.RunPlaybook(CommitGroupCodeTok, InstanceId);
        AssertInstanceStatus(InstanceId, "Playbook Inst. Status ori"::Failed);
        Assert.IsTrue(Target.IsEmpty(), 'No target rows');
        Assert.IsTrue(DataExch.IsEmpty(), 'The import entry is gone');
        Assert.IsTrue(DataExchField.IsEmpty(), 'The import fields are gone');
        CopyRun.SetRange("Mapping ID", MappingId361);
        Assert.IsTrue(CopyRun.IsEmpty(), 'No run row');
        AssertMarkers('');
        ExchCleanup361();
    end;

    /// <summary>#361 AC5: outside Omit Commit a foreground Run without version and expectedCount still answers MissingParameter.</summary>
    [Test]
    procedure Import361_ForegroundRunWithoutConfirmationIsMissingParameter()
    var
        TempArgument: Record "Message Argument ori";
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
        Lib.AddStep(CommitGroupCodeTok, 30, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.CommitGroupWrite", '{"mode":"write","source":"CGI","item":"0","exchDef":"T353X361"}', 0, '', 0);
        Lib.AddStep(CommitGroupCodeTok, 40, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.CopyMapping.Run", '{"code":"T361M","sourceFilter":{"dataExchEntryNo":"@30.entryNo"}}', 0, '', 0);
        if not CompleteGroup then
            FailOn := '0';
        Lib.AddStep(CommitGroupCodeTok, 50, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.CommitGroupWrite", StrSubstNo(SingleTemplateTok, 'CGB', FailOn), 0, '', 0);
        SetFlag(30);
        SetFlag(40);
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
#if FOLDER_IMPORT_INTEGRATION
    /// <summary>AC1–AC5: all successful CSV files; the .txt stays, in English.</summary>
    [Test]
    procedure Folder362_AC1_English()
    begin
        RunFolder362(1033, 0, '');
    end;

    /// <summary>AC1–AC5: successful folder import in Icelandic.</summary>
    [Test]
    procedure Folder362_AC1_Icelandic()
    begin
        RunFolder362(1039, 0, '');
    end;

    /// <summary>AC2: invalid middle file rolls back and the third file still completes.</summary>
    [Test]
    procedure Folder362_AC2_English()
    begin
        RunFolder362(1033, 1, '');
    end;

    /// <summary>AC2: invalid middle file, safe failure projection, Icelandic.</summary>
    [Test]
    procedure Folder362_AC2_Icelandic()
    begin
        RunFolder362(1039, 1, '');
    end;

    /// <summary>AC3: provider refuses only file 2 without deleting it; other files commit.</summary>
    [Test]
    procedure Folder362_AC3_English()
    begin
        RunFolder362(1033, 2, '');
    end;

    /// <summary>AC3: non-transactional delete refusal in Icelandic.</summary>
    [Test]
    procedure Folder362_AC3_Icelandic()
    begin
        RunFolder362(1039, 2, '');
    end;

    /// <summary>AC4: one folder only and exact JSON-escaped path binding.</summary>
    [Test]
    procedure Folder362_AC4_FolderEnglish()
    begin
        RunFolder362(1033, 0, 'inbox');
    end;

    /// <summary>AC4: folder path with a failed middle item and later-file continuation.</summary>
    [Test]
    procedure Folder362_AC4_FolderIcelandic()
    begin
        RunFolder362(1039, 2, 'inbox');
    end;

    /// <summary>AC4: empty listing completes with zero iterations and no deletes.</summary>
    [Test]
    procedure Folder362_AC4_EmptyEnglish()
    begin
        RunFolder362(1033, 3, '');
    end;

    /// <summary>AC4: empty listing in Icelandic.</summary>
    [Test]
    procedure Folder362_AC4_EmptyIcelandic()
    begin
        RunFolder362(1039, 3, '');
    end;

    /// <summary>A truncated listing with every attempted item successful still completes.</summary>
    [Test]
    procedure Folder362_TruncatedEnglish()
    begin
        RunFolder362(1033, 4, '');
    end;

    /// <summary>A truncated listing exposes the flag in the step summary in Icelandic.</summary>
    [Test]
    procedure Folder362_TruncatedIcelandic()
    begin
        RunFolder362(1039, 4, '');
    end;

    /// <summary>Explicit cleanup entry point after an interrupted acceptance test.</summary>
    [Test]
    procedure Folder362_Cleanup()
    begin
        CleanupFolder362();
    end;

    /// <summary>Creates the owned persisted storage fixture for MCP and Web Client checks; explicitly cleaned by Folder362_Cleanup.</summary>
    [Test]
    procedure Mcp362_Prepare()
    var
        Setup: Record "Storage Setup ori";
    begin
        InitializeFolder362('', false, true);
        Setup.Get('X362-STORAGE');
        Setup."Storage Type" := Setup."Storage Type"::"MCP Fixture";
        Setup.Modify();
        SeedMcpFile362(Setup, 'a.csv', 'X362-A,alpha,1.25');
        SeedMcpFile362(Setup, 'b.csv', 'X362-B,beta,2.50');
        SeedMcpFile362(Setup, 'c.csv', 'X362-C,gamma,3.75');
        SeedMcpFile362(Setup, 'keep.txt', 'leave this file');
        Commit();
    end;

    local procedure SeedMcpFile362(Setup: Record "Storage Setup ori"; Path: Text; Content: Text)
    var
        Connector: Codeunit "Storage MCP Connector ori";
        TempBlob: Codeunit "Temp Blob";
        ContentOut: OutStream;
    begin
        TempBlob.CreateOutStream(ContentOut, TextEncoding::UTF8);
        ContentOut.WriteText(Content);
        Connector.CreateFile(Setup, Path, TempBlob);
    end;

    local procedure RunFolder362(LanguageId: Integer; Failure: Integer; Folder: Text)
    var
        Entry: Record "Data Exch.";
        Target: Record "Copy Exch Target ori";
        Instance: Record "Playbook Instance ori";
        Log: Record "Playbook Step Log ori";
        State: Codeunit "Storage Mock State";
        External: Codeunit "Storage External 282 ori";
        Fixture: Codeunit "Effect Contract Fixture ori";
        Workspace: Codeunit "Playbook Workspace ori";
        Staging: Codeunit "Blob Staging ori";
        StageRows: RecordRef;
        InstanceId: Guid;
        PreviousLanguage: Integer;
        BeforeStageCount: Integer;
        ExpectedRows: Integer;
        Prefix: Text;
        WorkspaceText: Text;
        Request: JsonObject;
        Token: JsonToken;
        IteratorText: Text;
        IteratorStream: InStream;
    begin
        // [GIVEN] Three CSV files, one .txt and unrelated files in another level.
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        InitializeFolder362(Folder, Failure = 1, Failure = 3);
        if Folder <> '' then
            Prefix := Folder + '/';
        External.Configure(false, Failure = 4);
        Fixture.ConfigureFolderDelete362(Failure = 2);
        StageRows.Open(10078382);
        BeforeStageCount := StageRows.Count();
        StageRows.Close();
        // [WHEN] The real runner executes the shipped requests as one group per file.
        Lib.RunPlaybook('X362-FOLDER', InstanceId);
        Fixture.ConfigureFolderDelete362(false);
        External.Configure(false, false);
        // [THEN] Only attempted successful files have target rows and are deleted.
        Instance.Get(InstanceId);
        if Failure in [1, 2] then
            AssertInstanceStatus(InstanceId, "Playbook Inst. Status ori"::Failed)
        else
            AssertInstanceStatus(InstanceId, "Playbook Inst. Status ori"::Completed);
        ExpectedRows := 3;
        if Failure in [1, 2] then
            ExpectedRows := 2;
        if Failure = 3 then
            ExpectedRows := 0;
        Target.SetFilter(Code, 'X362-A|X362-B|X362-C');
        Assert.AreEqual(ExpectedRows, Target.Count(), 'Committed target rows');
        Assert.IsTrue(Target.Get('X362-OLD'), 'Pre-existing target stays');
        if Failure <> 3 then begin
            Assert.IsFalse(State.HasFile(Prefix + 'a"quoted.csv'), 'First file was deleted');
            Assert.AreEqual(Failure in [1, 2], State.HasFile(Prefix + 'b.csv'), 'Middle file state');
            Assert.IsFalse(State.HasFile(Prefix + 'c.csv'), 'Third file completed after middle failure');
            Assert.IsTrue(State.HasFile(Prefix + 'keep.txt'), 'Non-matching extension stays');
            Assert.IsTrue(State.HasFile(Prefix + 'child/hidden.csv'), 'No recursion');
            Assert.IsTrue(State.HasFile('other/unrelated.csv'), 'Other folder stays');
        end else
            Assert.AreEqual(0, State.FilePaths().Count(), 'Empty result deletes nothing');
        Entry.SetRange("Data Exch. Def Code", 'X362-DEF');
        Assert.AreEqual(1, Entry.Count(), 'Only pre-existing entry remains');
        Assert.IsTrue(Entry.Get(FolderBeforeEntry362), 'Pre-existing entry is preserved');
        Assert.IsTrue(Staging.Exists(FolderBeforeStage362), 'Pre-existing staging row stays');
        StageRows.Open(10078382);
        Assert.AreEqual(BeforeStageCount, StageRows.Count(), 'No staging rows left by this run');
        StageRows.Close();
        WorkspaceText := Workspace.ToText();
        Assert.IsFalse(WorkspaceText.Contains('X362-BAD-CELL'), 'No cell value in workspace failure');
        Assert.IsFalse(Instance."Error Text".Contains('X362-BAD-CELL'), 'No cell value in instance error');
        Log.SetRange("Instance ID", InstanceId);
        if Log.FindSet() then
            repeat
                Assert.IsFalse(Log."Error Text".Contains('X362-BAD-CELL'), 'No bad value in step error');
                Assert.IsFalse(Log.GetResponseReceived().Contains('X362-BAD-CELL'), 'No bad value in response log');
                if (Log."Step No." in [20, 50]) and (Log.Status = Log.Status::Completed) then begin
                    Request.ReadFrom(Log.GetRequestSent());
                    Request.Get('path', Token);
                    Assert.IsTrue(Token.AsValue().AsText().StartsWith(Prefix), 'Folder prefix reaches import and delete');
                    if Log."Iteration No." = 0 then
                        Assert.AreEqual(Prefix + 'a"quoted.csv', Token.AsValue().AsText(), 'Exact escaped listed path');
                end;
                if (Log.Status = Log.Status::Failed) and (Log."Step No." in [30, 50]) then begin
                    Log.CalcFields("Iterator Element");
                    Log."Iterator Element".CreateInStream(IteratorStream);
                    IteratorStream.ReadText(IteratorText);
                    Assert.IsTrue(IteratorText.Contains(Prefix + 'b.csv'), 'Failed iteration names the file');
                end;
            until Log.Next() = 0;
        if Failure in [1, 2] then
            Assert.IsTrue(WorkspaceText.Contains(Prefix + 'b.csv'), 'Workspace failure names middle file');
        if Failure = 4 then
            Assert.IsTrue(WorkspaceText.Contains('"truncated":true'), 'Truncated flag reaches summary');
        CleanupFolder362();
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure InitializeFolder362(Folder: Text; BadCell: Boolean; Empty: Boolean)
    var
        Setup: Record "Storage Setup ori";
        Definition: Record "Data Exch. Def";
        Mapping: Record "Copy Table Mapping ori";
        ParseRule: Record "Copy Field Rule ori";
        Playbook: Record "Playbook ori";
        Step: Record "Playbook Step ori";
        Target: Record "Copy Exch Target ori";
        DataCopy: Codeunit "Data Copy Tests ori";
        State: Codeunit "Storage Mock State";
        External: Codeunit "Storage External 282 ori";
        Staging: Codeunit "Blob Staging ori";
        TempBlob: Codeunit "Temp Blob";
        ContentOut: OutStream;
        ContentIn: InStream;
        Parameters: JsonObject;
        ParametersText: Text;
        Prefix: Text;
        MiddleAmount: Text;
        Number: Integer;
    begin
        CleanupFolder362();
        State.Reset();
        External.Configure(false, false);
        Setup.Init();
        Setup.Code := 'X362-STORAGE';
        Setup."Storage Type" := Setup."Storage Type"::"External 282";
        Setup.Enabled := true;
        Setup.Insert();
        FolderDef362 := 'X362-DEF';
        DataCopy.ExchCreateDef(FolderDef362, false, 'LINE', 3);
        Definition.Get(FolderDef362);
        Definition.Type := Definition.Type::"Generic Import";
        Definition."Column Separator" := Definition."Column Separator"::Comma;
        Definition."File Encoding" := Definition."File Encoding"::"UTF-8";
        Definition."Reading/Writing XMLport" := Xmlport::"Data Exch. Import - CSV";
        Definition.Modify();
        DataCopy.ExchMapping(Mapping, 'X362-M', FolderDef362, 'LINE');
        MappingId361 := Mapping.ID;
        DataCopy.ExchRule(Mapping, 1, 1, 0, '', '');
        DataCopy.ExchRule(Mapping, 2, 3, 0, '', '');
        ParseRule.Init();
        ParseRule."Mapping ID" := Mapping.ID;
        ParseRule."Source Field ID" := 3;
        ParseRule."Destination Field ID" := 7;
        ParseRule.Transform := ParseRule.Transform::Parse;
        ParseRule.Insert(true);
        FolderBeforeEntry362 := DataCopy.ExchNewEntry(FolderDef362, false);
        Target.Init();
        Target.Code := 'X362-OLD';
        Target.Insert();
        TempBlob.CreateOutStream(ContentOut, TextEncoding::UTF8);
        ContentOut.WriteText('pre-existing');
        TempBlob.CreateInStream(ContentIn, TextEncoding::UTF8);
        FolderBeforeStage362 := Staging.Create(ContentIn, 'X362-old.txt', 'text/plain', 'X362');
        Lib.CreatePlaybook('X362-FOLDER');
        Playbook.Get('X362-FOLDER');
        Parameters.Add('storageCode', Setup.Code);
        Parameters.Add('path', Folder);
        Parameters.Add('nameFilter', '*.csv');
        Parameters.Add('dataExchDefCode', FolderDef362);
        Parameters.Add('copyMappingCode', Mapping.Code);
        Parameters.WriteTo(ParametersText);
        Playbook.SetInitialRequestTemplate(ParametersText);
        Playbook.Description := 'X362 folder import acceptance fixture';
        Playbook.Modify();
        AddFolderStep362(10, "Message Type ori"::"Storage.File.List", 'SAMPLE362_STEP10', 0, '', true, 'data.truncated>truncated');
        AddFolderStep362(20, "Message Type ori"::"DataExchange.Import.Run", 'SAMPLE362_STEP20', 10, 'data.entries', false, 'data.entryNo>entryNo,data.lineCount>lineCount,data.fieldCount>fieldCount');
        AddFolderStep362(30, "Message Type ori"::"Orchestrator.CopyMapping.Run", 'SAMPLE362_STEP30', 10, 'data.entries', false, 'counts.inserted>inserted,counts.modified>modified,counts.skipped>skipped,counts.failed>failed');
        AddFolderStep362(40, "Message Type ori"::"DataExchange.Entry.Delete", 'SAMPLE362_STEP40', 10, 'data.entries', false, 'data.entryNo>entryNo');
        AddFolderStep362(50, "Message Type ori"::"Storage.File.Delete", 'SAMPLE362_STEP50', 10, 'data.entries', true, 'data.path>path');
        // A list failure stops before the group; member failures are handled per item.
        for Number := 1 to 5 do begin
            Step.Get('X362-FOLDER', Number * 10);
            Step."Next Step No. (Failure)" := 0;
            if not Step."Commit After Step" then
                Step."Next Step No. (Success)" := 0;
            Step.Modify();
        end;
        if not Empty then begin
            if Folder <> '' then
                Prefix := Folder + '/';
            SeedFolderFile362(Prefix + 'a"quoted.csv', 'X362-A,alpha,1.25');
            MiddleAmount := '2.50';
            if BadCell then
                MiddleAmount := 'X362-BAD-CELL';
            SeedFolderFile362(Prefix + 'b.csv', 'X362-B,beta,' + MiddleAmount);
            SeedFolderFile362(Prefix + 'c.csv', 'X362-C,gamma,3.75');
            SeedFolderFile362(Prefix + 'keep.txt', 'leave this file');
            SeedFolderFile362(Prefix + 'child/hidden.csv', 'never imported');
            SeedFolderFile362('other/unrelated.csv', 'never imported');
        end;
        Commit();
    end;

    local procedure AddFolderStep362(Number: Integer; MessageType: Enum "Message Type ori"; Template: Text; Source: Integer; ArrayPath: Text[250]; CommitAfter: Boolean; LogPaths: Text[250])
    var
        Step: Record "Playbook Step ori";
    begin
        Lib.AddStep('X362-FOLDER', Number, "Playbook Step Type ori"::Action, MessageType, Template, Source, ArrayPath, 0);
        Lib.AddStatusSuccessCondition('X362-FOLDER', Number);
        Step.Get('X362-FOLDER', Number);
        Step.Disabled := false;
        Step."Commit After Step" := CommitAfter;
        Step."Stop On Item Error" := false;
        Step."Result Log Paths" := LogPaths;
        Step."Summary Paths" := LogPaths;
        Step.Modify();
    end;

    local procedure SeedFolderFile362(Path: Text; Content: Text)
    var
        State: Codeunit "Storage Mock State";
        Base64: Codeunit "Base64 Convert";
    begin
        State.PutFile(Path, Base64.ToBase64(Content, TextEncoding::UTF8));
    end;

    local procedure CleanupFolder362()
    var
        Definition: Record "Data Exch. Def";
        Entry: Record "Data Exch.";
        Field: Record "Data Exch. Field";
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Target: Record "Copy Exch Target ori";
        PersistedFile: Record "Storage MCP File ori";
        Staging: Codeunit "Blob Staging ori";
        TempBlob: Codeunit "Temp Blob";
        Fixture: Codeunit "DataExch Fixture ori";
        GroupFixture: Codeunit "Effect Contract Fixture ori";
        State: Codeunit "Storage Mock State";
        External: Codeunit "Storage External 282 ori";
    begin
        GroupFixture.ConfigureFolderDelete362(false);
        External.Configure(false, false);
        PersistedFile.SetRange("Storage Code", 'X362-STORAGE');
        PersistedFile.DeleteAll();
        Fixture.CleanupStorage('X362-STORAGE');
        State.Reset();
        Mapping.SetRange(Code, 'X362-M');
        if Mapping.FindSet() then
            repeat
                CopyRun.SetRange("Mapping ID", Mapping.ID);
                CopyRun.DeleteAll(true);
            until Mapping.Next() = 0;
        Mapping.DeleteAll(true);
        Entry.SetRange("Data Exch. Def Code", 'X362-DEF');
        if Entry.FindSet() then
            repeat
                Field.SetRange("Data Exch. No.", Entry."Entry No.");
                Field.DeleteAll();
            until Entry.Next() = 0;
        Entry.DeleteAll();
        if Definition.Get('X362-DEF') then
            Definition.Delete(true);
        Target.SetFilter(Code, 'X362-*');
        Target.DeleteAll();
        if not IsNullGuid(FolderBeforeStage362) then
            Staging.Take(FolderBeforeStage362, TempBlob);
        Clear(FolderBeforeStage362);
        Lib.Cleanup('X362-FOLDER');
        Commit();
    end;
#endif

}
