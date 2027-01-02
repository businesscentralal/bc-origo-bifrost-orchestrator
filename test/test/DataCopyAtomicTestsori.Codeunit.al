namespace Origo.Bifrost.Orchestrator.Test;

using Microsoft.Finance.GeneralLedger.Journal;
using Microsoft.Purchases.Payables;
using Microsoft.Purchases.Vendor;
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
/// #355 atomic copy and #348 restricted-table enqueue.
/// Shared fixtures and event subscribers: codeunit 96476 "Data Copy Tests ori".
/// </summary>
codeunit 96475 "Data Copy Atomic Tests ori"
{
    Subtype = Test;
    RequiredTestIsolation = Disabled;
    TestPermissions = Disabled;

    var
        CopyLib: Codeunit "Data Copy Tests ori";
        Assert: Codeunit "Library Assert";
        Scenario509Txt: Label 'customer %1, atomic %2, amount first %3, constant %4', Locked = true;
        ForegroundOnlyExpectedLbl: Label 'Setup mode is on. Turn it off to queue the copy, or run the copy in the foreground with Orchestrator.CopyMapping.Run.', Locked = true;
        ForegroundOnlyIcelandicTok: Label 'Kveikt er á uppsetningarham. Slökktu á honum til að setja afritun í biðröð eða keyrðu hana í forgrunni með Orchestrator.CopyMapping.Run.', Locked = true;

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
        CopyLib.MsgSetup(Mapping, 2);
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
                    Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", CopyLib.MsgConfirm(Mapping, 2));
                    UnbindSubscription(Bound);
                    CopyLib.MsgAssertRefused(Response, 'SetupModeRequired');
                    Response.WriteTo(Written);
                    Assert.IsTrue(Written.Contains('PreconditionFailed'), 'Stable error code');
                    Assert.IsTrue(Written.Contains('setup') or Written.Contains('uppsetningar'), 'Foreground recovery action');
                    Assert.IsFalse(Written.Contains('jobQueueEntryId'), 'Nothing queued');
                    CopyLib.MsgAssertNoLeak(Written, CopyLib.MsgSourceIds(), 'Restricted Enqueue');
                end;
        end;
        GlobalLanguage(SavedLanguage);
        CopyLib.MsgCleanup();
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
        CopyLib.MsgSetup(Mapping, 2);
        Mapping.Get(Mapping.ID);
        RunsBefore := CopyRun.Count();
        JobsBefore := Entry.Count();
        SavedLanguage := GlobalLanguage();
        Wizard.OpenEdit();
        Wizard.Next.Invoke();
        Wizard.Finish.Invoke();
        Commit();
        ApprovalRequest.Add('action', 'Approve');
        ApprovalResponse := CopyLib.MsgDispatchFrom("Message Type ori"::"Session.Source.Approve", ApprovalRequest, false, 'X-COPY348');
        Languages.Add(1033);
        Languages.Add(1039);
        foreach LanguageId in Languages do begin
            GlobalLanguage(LanguageId);
            // [WHEN] An otherwise open mapping is queued, then the same mapping with a protected source.
            Responses.Add(CopyLib.MsgDispatchFrom("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", CopyLib.MsgConfirm(Mapping, 2), false, 'X-COPY348'));
            Bound.NativeSetPolicyCase(1);
            BindSubscription(Bound);
            Responses.Add(CopyLib.MsgDispatchFrom("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", CopyLib.MsgConfirm(Mapping, 2), false, 'X-COPY348'));
            UnbindSubscription(Bound);
        end;
        // End the window before assertions, including when the response is wrong.
        GlobalLanguage(SavedLanguage);
        Wizard.OpenEdit();
        Wizard.EndSetupMode.Invoke();
        Commit();
        // [THEN] Every refusal is value-free, uses the exact recovery text and creates no copy job, run or business row.
        CopyLib.MsgAssertSuccess(ApprovalResponse);
        foreach Response in Responses do begin
            ResponseIndex += 1;
            CopyLib.MsgAssertRefused(Response, 'ForegroundOnly');
            Response.WriteTo(Written);
            Assert.IsTrue(Written.Contains('PreconditionFailed'), 'Stable error code');
            if ResponseIndex <= 2 then
                Assert.IsTrue(Written.Contains(ForegroundOnlyExpectedLbl), 'English recovery text')
            else
                Assert.IsTrue(Written.Contains(ForegroundOnlyIcelandicTok), 'Icelandic recovery text');
            Assert.IsFalse(Written.Contains('jobQueueEntryId'), 'Nothing queued');
            CopyLib.MsgAssertNoLeak(Written, CopyLib.MsgSourceIds(), 'Setup-on Enqueue');
        end;
        Assert.AreEqual(JobsBefore, Entry.Count(), 'Setup-on Enqueue creates no job');
        Assert.AreEqual(RunsBefore, CopyRun.Count(), 'Setup-on Enqueue creates no run');
        Assert.IsTrue(Target.IsEmpty(), 'Setup-on Enqueue writes no target row');
        CopyLib.MsgCleanup();
    end;

    /// <summary>#456: a stored mapping to an ODBC write table is refused by Preview, Run and Enqueue with setup mode off.</summary>
    [Test]
    procedure AC456_OdbcWriteTablesRefusedSetupOff()
    begin
        OdbcWriteTablesRefused(false);
    end;

    /// <summary>#456: a stored mapping to an ODBC write table is refused by Preview, Run and Enqueue with setup mode on.</summary>
    [Test]
    procedure AC456_OdbcWriteTablesRefusedSetupOn()
    begin
        OdbcWriteTablesRefused(true);
    end;

    local procedure OdbcWriteTablesRefused(SetupOn: Boolean)
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record "Copy Table Run ori";
        Entry: Record "Job Queue Entry";
        Source: Record "Copy Marker Source ori";
        Target: Record "Copy Marker Target ori";
        MappingCheck: Codeunit "Copy Mapping Check ori";
        Wizard: TestPage "Setup Mode Wizard ori";
        ApprovalRequest: JsonObject;
        ApprovalResponse: JsonObject;
        Response: JsonObject;
        CopyResponses: List of [JsonObject];
        ControlResponses: List of [JsonObject];
        EnqueueResponses: List of [JsonObject];
        ContextErrors: List of [Text];
        Tables: List of [Integer];
        Languages: List of [Integer];
        LanguageId: Integer;
        SavedLanguage: Integer;
        TableNo: Integer;
        RunsBefore: Integer;
        JobsBefore: Integer;
        EnqueueCode: Text;
        ContextError: Text;
        SourceTok: Label 'X-COPY456', Locked = true;
    begin
        // [GIVEN] A mapping without field rules that only modifies, so the classifier never opens the target table.
        CopyLib.MsgSetup(Mapping, 2);
        Mapping.Get(Mapping.ID);
        RunsBefore := CopyRun.Count();
        JobsBefore := Entry.Count();
        SavedLanguage := GlobalLanguage();
        if SetupOn then begin
            Wizard.OpenEdit();
            Wizard.Next.Invoke();
            Wizard.Finish.Invoke();
            Commit();
            ApprovalRequest.Add('action', 'Approve');
            ApprovalResponse := CopyLib.MsgDispatchFrom("Message Type ori"::"Session.Source.Approve", ApprovalRequest, false, SourceTok);
        end;
        Languages.Add(1033);
        Languages.Add(1039);
        Tables.AddRange(73741260, 73741261, 73741262, 73741263, 73741264, 73741265);
        // Control: a denied table that is always installed takes the same route up to the deny check of the engine.
        Tables.Add(Database::"App Secret ori");
        foreach TableNo in Tables do begin
            // [GIVEN] The denied target is stored without triggers, because the normal save refuses it.
            Mapping."Conflict Mode" := Mapping."Conflict Mode"::ModifyOnly;
            Mapping."Destination Table ID" := TableNo;
            Mapping.Modify(false);
            Commit();
            asserterror MappingCheck.CheckCopyContext(Mapping, false);
            ContextErrors.Add(GetLastErrorText());
            // [WHEN] The mapping is previewed, run and queued.
            foreach LanguageId in Languages do begin
                GlobalLanguage(LanguageId);
                Response := CopyLib.MsgDispatchFrom("Message Type ori"::"Orchestrator.CopyMapping.Preview", CopyLib.MsgRequest(Mapping.Code, ''), false, SourceTok);
                if IsInstalledTable(TableNo) then
                    ControlResponses.Add(Response)
                else
                    CopyResponses.Add(Response);
                Response := CopyLib.MsgDispatchFrom("Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLib.MsgConfirm(Mapping, 2), false, SourceTok);
                if IsInstalledTable(TableNo) then
                    ControlResponses.Add(Response)
                else
                    CopyResponses.Add(Response);
                EnqueueResponses.Add(CopyLib.MsgDispatchFrom("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", CopyLib.MsgConfirm(Mapping, 2), false, SourceTok));
            end;
        end;
        // End the window and restore an allowed target before assertions, so that a wrong response leaves nothing behind.
        GlobalLanguage(SavedLanguage);
        Mapping."Destination Table ID" := Database::"Copy Marker Target ori";
        Mapping.Modify(false);
        Commit();
        if SetupOn then begin
            Wizard.OpenEdit();
            Wizard.EndSetupMode.Invoke();
            Commit();
            CopyLib.MsgAssertSuccess(ApprovalResponse);
        end;
        // [THEN] Each request has a stable refusal, and nothing is written or queued.
        Assert.AreEqual(Tables.Count(), ContextErrors.Count(), 'The engine check refuses each table');
        foreach ContextError in ContextErrors do
            Assert.IsTrue(ContextError.Contains('Policy'), 'Engine deny check: ' + ContextError);
        Assert.AreNotEqual(0, ControlResponses.Count(), 'The installed control table was sent');
        foreach Response in ControlResponses do
            AssertStableRefusal(Response, '"Policy"', 'PreconditionFailed');
        // An absent target stops one step earlier, at the parameter check that opens the target table.
        foreach Response in CopyResponses do
            AssertStableRefusal(Response, 'ParameterType', 'InvalidParameter');
        // Foundation classifies these tables as write-restricted. The two Enqueue codes also prove the setup mode of the requests.
        EnqueueCode := 'SetupModeRequired';
        if SetupOn then
            EnqueueCode := 'ForegroundOnly';
        foreach Response in EnqueueResponses do
            AssertStableRefusal(Response, '"' + EnqueueCode + '"', 'PreconditionFailed');
        Assert.AreEqual(RunsBefore, CopyRun.Count(), 'No run is created');
        Assert.AreEqual(JobsBefore, Entry.Count(), 'No job is created');
        Assert.AreEqual(2, Source.Count(), 'The source rows are unchanged');
        Assert.IsTrue(Target.IsEmpty(), 'No target row is written');
        CopyLib.MsgCleanup();
    end;

    local procedure IsInstalledTable(TableNo: Integer): Boolean
    var
        AllObj: Record AllObj;
    begin
        exit(AllObj.Get(AllObj."Object Type"::Table, TableNo));
    end;

    local procedure AssertStableRefusal(Response: JsonObject; IssueCode: Text; ErrorCode: Text)
    var
        Written: Text;
    begin
        CopyLib.MsgAssertRefused(Response, IssueCode);
        Response.WriteTo(Written);
        Assert.IsTrue(Written.Contains(ErrorCode), 'Stable error code: ' + Written);
        Assert.IsFalse(Written.Contains('7374126'), 'No platform error about a missing table: ' + Written);
        Assert.IsFalse(Written.Contains('jobQueueEntryId'), 'Nothing queued');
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
        CopyLib.NativeSetup(Mapping, 1);
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Run completed');
        Assert.AreEqual(UserSecurityId(), CopyRun.SystemCreatedBy, 'Audit keeps the executing user');
        Mapping.Get(Mapping.ID);
        Mapping."Source Table ID" := Database::"Copy Marker Target ori";
        Mapping."Destination Table ID" := Database::"Copy Marker Source ori";
        Mapping.Modify(false);
        Commit();
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyRun.Get", CopyLib.MsgRunIdRequest(Format(CopyRun.ID, 0, 4)));
        CopyLib.MsgAssertSuccess(Response);
        Response.Get('runs', RunsToken);
        RunsToken.AsArray().Get(0, RunToken);
        Assert.AreEqual(Database::"Copy Marker Source ori", CopyLib.MsgTokenInt(RunToken, 'sourceTableId'), 'Historical source remains fixed');
        Assert.AreEqual(Database::"Copy Marker Target ori", CopyLib.MsgTokenInt(RunToken, 'destinationTableId'), 'Historical destination remains fixed');
        Assert.AreEqual(1, CopyLib.MsgTokenInt(RunToken, 'inserted'), 'Committed count is audited');
        CopyLib.NativeAssertSafe(CopyRun.ID);
        Mapping."Source Table ID" := Database::"Copy Marker Source ori";
        Mapping."Destination Table ID" := Database::"Copy Marker Target ori";
        Mapping.Modify(false);
        CopyLib.NativeCleanup();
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
        CopyLib.NativeSetup(Mapping, 2);
        CopyLib.CreateMapping(Restricted, Database::"Copy Marker Line Source ori", Database::"Job Queue Entry", 0, false);
        Selection.SetFilter(ID, '%1|%2', Mapping.ID, Restricted.ID);
        Commit();
        asserterror Task.CheckMappingsContext(Selection);
        Assert.ExpectedError('ORI-COPY-SetupModeRequired');
        Assert.IsTrue(Target.IsEmpty(), 'No earlier open table was copied');
        CopyLib.NativeCleanup();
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
        CopyLib.NativeSetup(Mapping, 1);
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
        CopyLib.NativeCleanup();
    end;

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
        CopyLib.ResetFixtures();
        Source.Init();
        Source.Code := 'X348-SECRET-KEY';
        Source.Description := 'ZX-LEAK-348-VALUE';
        Source.Insert();
        CopyLib.CreateMapping(Mapping, Database::"Test Copy Parent ori", Database::"Test Copy Child ori", 0, false);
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
        Response := CopyLib.MsgDispatchText("Message Type ori"::"Orchestrator.CopyMapping.Preview", CopyLib.MsgRequest(Mapping.Code, 'simulate'));
        Assert.IsFalse(Response.Contains(Source.Code), 'Preview hides protected key');
        Assert.IsFalse(Response.Contains(Source.Description), 'Preview hides protected value');
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Read-protected target remains writable');
        CopyLib.NativeAssertSafe(CopyRun.ID);
        Source.Description := 'ZX-LEAK-348-FAIL';
        Source.Modify();
        Commit();
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Assert.AreEqual(CopyRun.Status::Failed, CopyRun.Status, 'Native trigger failure is recorded');
        CopyLib.NativeAssertSafe(CopyRun.ID);
        Response := CopyLib.MsgDispatchText("Message Type ori"::"Orchestrator.CopyRun.Get", CopyLib.MsgRunIdRequest(Format(CopyRun.ID, 0, 4)));
        Assert.IsFalse(Response.Contains(Source.Code), 'Run response hides protected key');
        Assert.IsFalse(Response.Contains(Source.Description), 'Run response hides native error value');
        Assert.IsFalse(Response.Contains('Synthetic validation'), 'Native error text is discarded');
        UnbindSubscription(Bound);
        Target.Get(Source.Code);
        Assert.AreEqual('ZX-LEAK-348-VALUE', Target.Description, 'Failed native write was rolled back');
        Target.Delete();
        Source.Delete();
        CopyLib.DeleteMapping(Mapping);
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
        CopyLib.MsgSetup(Mapping, 1);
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
        Response := CopyLib.MsgDispatchText("Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLib.MsgConfirm(Mapping, 1));
        Assert.IsTrue(Response.Contains('ClassificationFailed'), 'Run returns stable failure');
        Assert.IsFalse(Response.Contains('CLASSIFIER_348') or Response.Contains('ZX-CLASSIFIER-348'), 'Run discards subscriber text');
        Assert.IsFalse(Response.Contains('SetupModeRequired'), 'Failure is not a restriction');
        Assert.IsFalse(Response.Contains('ForegroundOnly'), 'An error is not a restricted classification');
        Response := CopyLib.MsgDispatchText("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", CopyLib.MsgConfirm(Mapping, 1));
        Assert.IsTrue(Response.Contains('ClassificationFailed'), 'Enqueue returns stable failure');
        Assert.IsFalse(Response.Contains('CLASSIFIER_348') or Response.Contains('ZX-CLASSIFIER-348'), 'Enqueue discards subscriber text');
        Assert.IsFalse(Response.Contains('SetupModeRequired'), 'Failure is not a restriction');
        Assert.IsFalse(Response.Contains('ForegroundOnly'), 'An error is not a restricted classification');
        Response := CopyLib.MsgDispatchText("Message Type ori"::"Orchestrator.CopyMapping.Preview", CopyLib.MsgRequest(Mapping.Code, 'schema'));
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
        CopyLib.MsgCleanup();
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
        CopyLib.NativeSetup(Mapping, 2);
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
        CopyLib.NativeAssertSafe(CopyRun.ID);
        CopyLib.NativeCleanup();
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
        CopyLib.NativeSetup(Mapping, 1);
        CopyLib.CreateMapping(Second, Database::"Copy Marker Line Source ori", Database::"Copy Marker Line Target ori", 0, false);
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
        CopyLib.NativeAssertSafe(CopyRun.ID);
        CopyRun.SetRange("Mapping ID", Second.ID);
        Assert.IsTrue(CopyRun.IsEmpty(), 'Second mapping starts no run');
        Issue.SetRange(Code, Issue.Code::Failed);
        Assert.IsTrue(Issue.IsEmpty(), 'No native error issue created by classifier');
        CopyLib.NativeCleanup();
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
        CopyLib.NativeSetup(Mapping, 2);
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
        CopyLib.NativeCleanup();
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
        CopyLib.NativeSetup(Mapping, 1);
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
        CopyLib.NativeCleanup();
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
        CopyLib.NativeSetup(Mapping, 1);
        Bound.NativeSetPolicyCase(1);
        BindSubscription(Bound);
        asserterror Codeunit.Run(Codeunit::"Copy Table Job Queue ori", Entry);
        if GlobalLanguage() = 1039 then
            Assert.ExpectedError('ORI-COPY-SetupModeRequired')
        else
            Assert.ExpectedError('ORI-COPY-SetupModeRequired');
        UnbindSubscription(Bound);
        Assert.IsTrue(Target.IsEmpty(), 'Catch-all preflight writes no rows');
        CopyLib.NativeCleanup();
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
        CopyLib.NativeSetup(Mapping, 1000);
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
        CopyLib.NativeCleanup();
    end;

    /// <summary>#509: a vendor payment keeps Amount and the applied invoice, from Remaining Amount or a constant, in both validation orders.</summary>
    [Test]
    procedure AC509_VendorPaymentAtomic()
    var
        AmountFirst: Boolean;
        ConstantAmount: Boolean;
        Variant509: Integer;
    begin
        for Variant509 := 0 to 3 do begin
            AmountFirst := Variant509 mod 2 = 1;
            ConstantAmount := Variant509 >= 2;
            RunPayment509(false, true, AmountFirst, ConstantAmount);
        end;
    end;

    /// <summary>#509: the same path writes customer payments.</summary>
    [Test]
    procedure AC509_CustomerPaymentAtomic()
    begin
        RunPayment509(true, true, false, false);
        RunPayment509(true, true, true, false);
    end;

    /// <summary>#509: a run in batches writes applied payments too.</summary>
    [Test]
    procedure AC509_PaymentInBatches()
    begin
        RunPayment509(false, false, false, false);
    end;

    /// <summary>#509: a later failing row in an atomic run leaves no journal line and no change on the ledger entries.</summary>
    [Test]
    procedure AC509_LaterRowRollsBack()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Issue: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori";
        GenLine: Record "Gen. Journal Line";
        Vendor: Record Vendor;
        Engine: Codeunit "Internal Copy Table ori";
        Before: List of [BigInteger];
        EmptyId: Guid;
    begin
        // [GIVEN] Two open invoices; the vendor of the second one is blocked.
        Setup509(Mapping, false, false, false);
        Vendor.Get('ZX509-2');
        Vendor.Blocked := Vendor.Blocked::All;
        Vendor.Modify(false);
        Commit();
        Before := LedgerVersions509();
        // [WHEN] The atomic copy runs.
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        // [THEN] The first row is rolled back with the second.
        Assert.AreEqual(CopyRun.Status::Failed, CopyRun.Status, 'Run fails');
        Assert.AreEqual(0, CopyRun.Inserted, 'Nothing reported as written');
        Issue.SetRange("Run ID", CopyRun.ID);
        Issue.FindFirst();
        Assert.AreEqual(GenLine.FieldNo("Account No."), Issue."Target Field No.", 'The blocked account is refused');
        GenLine.SetRange("Journal Template Name", 'ZX509');
        Assert.IsTrue(GenLine.IsEmpty(), 'No journal line');
        Assert.AreEqual(Format(Before.Get(1)), Format(LedgerVersions509().Get(1)), 'First ledger entry unchanged');
        Assert.AreEqual(Format(Before.Get(2)), Format(LedgerVersions509().Get(2)), 'Second ledger entry unchanged');
        Cleanup509();
    end;

    /// <summary>#509: Orchestrator.CopyMapping.Run completes for an applied payment in English and Icelandic sessions.</summary>
    [Test]
    procedure AC509_SupportedCallBothLanguages()
    var
        Mapping: Record "Copy Table Mapping ori";
        GenLine: Record "Gen. Journal Line";
        Response: JsonObject;
        Token: JsonToken;
        Languages: List of [Integer];
        LanguageId: Integer;
        SavedLanguage: Integer;
        Written: Text;
    begin
        SavedLanguage := GlobalLanguage();
        Languages.Add(1033);
        Languages.Add(1039);
        foreach LanguageId in Languages do begin
            Setup509(Mapping, false, false, false);
            GlobalLanguage(LanguageId);
            Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLib.MsgConfirm(Mapping, 2));
            GlobalLanguage(SavedLanguage);
            CopyLib.MsgAssertSuccess(Response);
            Response.WriteTo(Written);
            Assert.IsTrue(Response.Get('runStatus', Token), Written);
            Assert.AreEqual('Completed', Token.AsValue().AsText(), Written);
            GenLine.SetRange("Journal Template Name", 'ZX509');
            Assert.AreEqual(2, GenLine.Count(), Written);
            Cleanup509();
        end;
    end;

    local procedure RunPayment509(Customer: Boolean; Atomic: Boolean; AmountFirst: Boolean; ConstantAmount: Boolean)
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        GenLine: Record "Gen. Journal Line";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
        Expected: Decimal;
        Index: Integer;
        Scenario: Text;
    begin
        Scenario := StrSubstNo(Scenario509Txt, Customer, Atomic, AmountFirst, ConstantAmount);
        Setup509(Mapping, Customer, AmountFirst, ConstantAmount);
        if not Atomic then begin
            Mapping.Atomic := false;
            Mapping."Batch Size" := 1;
            Mapping.Modify(true);
            Commit();
        end;
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Completed: ' + Scenario);
        Assert.AreEqual(2, CopyRun.Inserted, 'Both lines inserted: ' + Scenario);
        if not Atomic then
            Assert.AreEqual(2, CopyRun.Batches, 'One batch per row: ' + Scenario);
        Expected := 100;
        if ConstantAmount then
            Expected := 40;
        if Customer then
            Expected := -Expected;
        for Index := 1 to 2 do begin
            GenLine.SetRange("Journal Template Name", 'ZX509');
            GenLine.SetRange("Applies-to Doc. No.", 'ZX509-' + Format(Index));
            Assert.IsTrue(GenLine.FindFirst(), 'Applied invoice: ' + Scenario);
            Assert.AreEqual(GenLine."Applies-to Doc. Type"::Invoice, GenLine."Applies-to Doc. Type", 'Applied type: ' + Scenario);
            Assert.AreEqual(Expected, GenLine.Amount, 'Amount: ' + Scenario);
        end;
        Cleanup509();
    end;

    local procedure Setup509(var Mapping: Record "Copy Table Mapping ori"; Customer: Boolean; AmountFirst: Boolean; ConstantAmount: Boolean)
    var
        JnlTemplate: Record "Gen. Journal Template";
        Batch: Record "Gen. Journal Batch";
        GenLine: Record "Gen. Journal Line";
        Vle: Record "Vendor Ledger Entry";
        Cle: Record "Cust. Ledger Entry";
        AmountSequence: Integer;
        AmountText: Text[250];
        AccountType: Text[250];
        SourceTable: Integer;
        AccountNoField: Integer;
        DocumentNoField: Integer;
        EntryNoField: Integer;
        RemainingField: Integer;
    begin
        Cleanup509();
        JnlTemplate.Name := 'ZX509';
        JnlTemplate.Insert(false);
        Batch."Journal Template Name" := 'ZX509';
        Batch.Name := 'ZX509';
        Batch.Insert(false);
        AddEntry509(Customer, 1);
        AddEntry509(Customer, 2);
        if Customer then begin
            SourceTable := Database::"Cust. Ledger Entry";
            AccountNoField := Cle.FieldNo("Customer No.");
            DocumentNoField := Cle.FieldNo("Document No.");
            EntryNoField := Cle.FieldNo("Entry No.");
            RemainingField := Cle.FieldNo("Remaining Amount");
            AccountType := 'Customer';
            AmountText := '-40';
        end else begin
            SourceTable := Database::"Vendor Ledger Entry";
            AccountNoField := Vle.FieldNo("Vendor No.");
            DocumentNoField := Vle.FieldNo("Document No.");
            EntryNoField := Vle.FieldNo("Entry No.");
            RemainingField := Vle.FieldNo("Remaining Amount");
            AccountType := 'Vendor';
            AmountText := '40';
        end;
        Mapping.Init();
        Mapping.ID := CreateGuid();
        Mapping.Code := 'BIFT-509';
        Mapping."Source Table ID" := SourceTable;
        Mapping."Destination Table ID" := Database::"Gen. Journal Line";
        Mapping."Conflict Mode" := Mapping."Conflict Mode"::InsertOnly;
        Mapping.Atomic := true;
        Mapping."Validate Fields" := true;
        Mapping."Run Insert Trigger" := true;
        Mapping.Insert(true);
        Rule509(Mapping, GenLine.FieldNo("Journal Template Name"), 0, 'ZX509', 1);
        Rule509(Mapping, GenLine.FieldNo("Journal Batch Name"), 0, 'ZX509', 1);
        Rule509(Mapping, GenLine.FieldNo("Line No."), EntryNoField, '', 1);
        Rule509(Mapping, GenLine.FieldNo("Account Type"), 0, AccountType, 2);
        Rule509(Mapping, GenLine.FieldNo("Account No."), AccountNoField, '', 3);
        Rule509(Mapping, GenLine.FieldNo("Posting Date"), 0, Format(WorkDate(), 0, 9), 4);
        Rule509(Mapping, GenLine.FieldNo("Document Type"), 0, 'Payment', 5);
        AmountSequence := 17;
        if AmountFirst then
            AmountSequence := 6;
        Rule509(Mapping, GenLine.FieldNo("Applies-to Doc. Type"), 0, 'Invoice', 10);
        Rule509(Mapping, GenLine.FieldNo("Applies-to Doc. No."), DocumentNoField, '', 11);
        if ConstantAmount then
            Rule509(Mapping, GenLine.FieldNo(Amount), 0, AmountText, AmountSequence)
        else
            Rule509(Mapping, GenLine.FieldNo(Amount), RemainingField, '', AmountSequence);
        if Customer then begin
            Cle.SetFilter("Customer No.", 'ZX509*');
            Mapping.SetViewAsFilter(Cle.GetView(false));
        end else begin
            Vle.SetFilter("Vendor No.", 'ZX509*');
            Mapping.SetViewAsFilter(Vle.GetView(false));
        end;
        Mapping.Modify(true);
        Commit();
        Mapping.Get(Mapping.ID);
    end;

    local procedure Rule509(Mapping: Record "Copy Table Mapping ori"; TargetNo: Integer; SourceNo: Integer; Constant: Text; Sequence: Integer)
    var
        Rule: Record "Copy Field Rule ori";
    begin
        Rule.Init();
        Rule."Mapping ID" := Mapping.ID;
        Rule."Destination Field ID" := TargetNo;
        Rule."Source Field ID" := SourceNo;
        Rule."Sequence No." := Sequence;
        if Constant <> '' then begin
            Rule.Transform := Rule.Transform::Constant;
            Rule."Argument 1" := CopyStr(Constant, 1, MaxStrLen(Rule."Argument 1"));
        end else
            if Mapping."Destination Table ID" = Database::"Gen. Journal Line" then
                if TargetNo = 13 then
                    Rule.Transform := Rule.Transform::Negate;
        Rule.Insert(true);
    end;

    local procedure AddEntry509(Customer: Boolean; Index: Integer)
    var
        Vendor: Record Vendor;
        CustomerRecord: Record Customer;
        Vle: Record "Vendor Ledger Entry";
        Dvle: Record "Detailed Vendor Ledg. Entry";
        Cle: Record "Cust. Ledger Entry";
        Dcle: Record "Detailed Cust. Ledg. Entry";
        EntryNo: Integer;
        DetailNo: Integer;
        No: Code[20];
    begin
        No := CopyStr('ZX509-' + Format(Index), 1, MaxStrLen(No));
        if Customer then begin
            CustomerRecord."No." := No;
            CustomerRecord.Insert(false);
            if Cle.FindLast() then
                EntryNo := Cle."Entry No.";
            if Dcle.FindLast() then
                DetailNo := Dcle."Entry No.";
            Cle.Init();
            Cle."Entry No." := EntryNo + 1;
            Cle."Customer No." := No;
            Cle."Document Type" := Cle."Document Type"::Invoice;
            Cle."Document No." := No;
            Cle."Posting Date" := WorkDate();
            Cle."Due Date" := WorkDate();
            Cle.Open := true;
            Cle.Positive := true;
            Cle.Insert(false);
            Dcle."Entry No." := DetailNo + 1;
            Dcle."Cust. Ledger Entry No." := Cle."Entry No.";
            Dcle."Customer No." := No;
            Dcle."Posting Date" := WorkDate();
            Dcle."Entry Type" := Dcle."Entry Type"::"Initial Entry";
            Dcle.Amount := 100;
            Dcle."Amount (LCY)" := 100;
            Dcle.Insert(false);
        end else begin
            Vendor."No." := No;
            Vendor.Insert(false);
            if Vle.FindLast() then
                EntryNo := Vle."Entry No.";
            if Dvle.FindLast() then
                DetailNo := Dvle."Entry No.";
            Vle.Init();
            Vle."Entry No." := EntryNo + 1;
            Vle."Vendor No." := No;
            Vle."Document Type" := Vle."Document Type"::Invoice;
            Vle."Document No." := No;
            Vle."Posting Date" := WorkDate();
            Vle."Due Date" := WorkDate();
            Vle.Open := true;
            Vle.Insert(false);
            Dvle."Entry No." := DetailNo + 1;
            Dvle."Vendor Ledger Entry No." := Vle."Entry No.";
            Dvle."Vendor No." := No;
            Dvle."Posting Date" := WorkDate();
            Dvle."Entry Type" := Dvle."Entry Type"::"Initial Entry";
            Dvle.Amount := -100;
            Dvle."Amount (LCY)" := -100;
            Dvle.Insert(false);
        end;
    end;

    local procedure LedgerVersions509() Versions: List of [BigInteger]
    var
        Vle: Record "Vendor Ledger Entry";
        Source: RecordRef;
    begin
        Vle.SetFilter("Vendor No.", 'ZX509*');
        Vle.FindSet();
        repeat
            Source.GetTable(Vle);
            Versions.Add(Source.Field(0).Value);
            Source.Close();
        until Vle.Next() = 0;
    end;

    local procedure Cleanup509()
    var
        Mapping: Record "Copy Table Mapping ori";
        JnlTemplate: Record "Gen. Journal Template";
        Batch: Record "Gen. Journal Batch";
        GenLine: Record "Gen. Journal Line";
        Vendor: Record Vendor;
        CustomerRecord: Record Customer;
        Vle: Record "Vendor Ledger Entry";
        Dvle: Record "Detailed Vendor Ledg. Entry";
        Cle: Record "Cust. Ledger Entry";
        Dcle: Record "Detailed Cust. Ledg. Entry";
    begin
        Mapping.SetRange(Code, 'BIFT-509');
        Mapping.DeleteAll(true);
        GenLine.SetRange("Journal Template Name", 'ZX509');
        GenLine.DeleteAll(false);
        Batch.SetRange("Journal Template Name", 'ZX509');
        Batch.DeleteAll(false);
        JnlTemplate.SetRange(Name, 'ZX509');
        JnlTemplate.DeleteAll(false);
        Vendor.SetFilter("No.", 'ZX509*');
        Vendor.DeleteAll(false);
        CustomerRecord.SetFilter("No.", 'ZX509*');
        CustomerRecord.DeleteAll(false);
        Vle.SetFilter("Vendor No.", 'ZX509*');
        Vle.DeleteAll(false);
        Dvle.SetFilter("Vendor No.", 'ZX509*');
        Dvle.DeleteAll(false);
        Cle.SetFilter("Customer No.", 'ZX509*');
        Cle.DeleteAll(false);
        Dcle.SetFilter("Customer No.", 'ZX509*');
        Dcle.DeleteAll(false);
        Commit();
    end;

    /// <summary>#355 AC3: a write-only trigger error on row 800 rolls back earlier batches.</summary>
    [Test]
    procedure AC355_AC3_TriggerRollback()
    begin
        CopyLib.AtomicFailure355(false);
    end;

    /// <summary>#355 AC3: validation is deferred to the write pass and rolls back all rows.</summary>
    [Test]
    procedure AC355_AC3_ValidateRollback()
    begin
        CopyLib.AtomicFailure355(true);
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
        CopyLib.NativeSetup(Mapping, 1000);
        Mapping.Atomic := true;
        Mapping.Modify(true);
        TransformCode := CopyLib.CreateSwapRule();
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
        CopyLib.NativeAssertSafe(CopyRun.ID);
        CopyLib.NativeCleanup();
        CopyLib.DeleteRule(TransformCode);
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
        CopyLib.NativeSetup(Mapping, 3);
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
        CopyLib.NativeCleanup();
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
        CopyLib.MsgSetup(Mapping, 2);
        Request := CopyLib.MsgConfirm(Mapping, 2);
        Request.Add('atomic', true);
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Request);
        CopyLib.MsgAssertSuccess(Response);
        Response.Get('atomic', Token);
        Assert.IsTrue(Token.AsValue().AsBoolean(), 'Explicit true overrides legacy mapping');
        Mapping.Get(Mapping.ID);
        Assert.IsFalse(Mapping.Atomic, 'Override is not stored');
        Request := CopyLib.MsgConfirm(Mapping, 2);
        Request.Add('atomic', true);
        Request.Add('onError', 'SkipRow');
        CopyLib.MsgAssertRefused(CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Request), 'InvalidParameter');
        CopyLib.MsgCleanup();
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
        CopyLib.NativeSetup(Mapping, 0);
        Mapping.Atomic := true;
        Mapping.Modify(true);
        Commit();
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Empty atomic run completes');
        Assert.AreEqual(0, CopyRun.Inserted, 'No inserted rows');
        CopyLib.NativeCleanup();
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
                CopyLib.StopMeasureRuns355(Mapping);
            until Mapping.Next() = 0;
        Mapping.Reset();
        Mapping.SetRange("Source Table ID", Database::"Atomic Measure Source ori");
        if Mapping.FindSet(true) then
            repeat
                CopyLib.StopMeasureRuns355(Mapping);
                CopyRun.SetRange("Mapping ID", Mapping.ID);
                if CopyRun.FindSet() then
                    repeat
                        Issue.SetRange("Run ID", CopyRun.ID);
                        Issue.DeleteAll();
                    until CopyRun.Next() = 0;
                CopyRun.DeleteAll();
                KeyMap.SetRange("Mapping ID", Mapping.ID);
                KeyMap.DeleteAll();
                CopyLib.DeleteMeasureJobs355(Mapping);
                Mapping.Delete(true);
            until Mapping.Next() = 0;
        Mapping.Reset();
        Mapping.SetRange("Data Exch. Def Code", 'T355W7');
        if Mapping.FindSet(true) then
            repeat
                CopyLib.StopMeasureRuns355(Mapping);
                CopyRun.SetRange("Mapping ID", Mapping.ID);
                if CopyRun.FindSet() then
                    repeat
                        Issue.SetRange("Run ID", CopyRun.ID);
                        Issue.DeleteAll();
                    until CopyRun.Next() = 0;
                CopyRun.DeleteAll();
                KeyMap.SetRange("Mapping ID", Mapping.ID);
                KeyMap.DeleteAll();
                CopyLib.DeleteMeasureJobs355(Mapping);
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
        CopyLib.NativeSetup(Mapping, 1000);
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
        CopyLib.NativeCleanup();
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
        CopyLib.ExchCleanup();
        CopyLib.ExchCreateDef('T353A', false, 'LINE', 2);
        EntryNo := CopyLib.ExchNewEntry('T353A', false);
        CopyLib.ExchField(EntryNo, 'LINE', 1, 1, '', '', 'X355-GOOD');
        CopyLib.ExchField(EntryNo, 'LINE', 1, 2, '', '', 'good');
        CopyLib.ExchField(EntryNo, 'LINE', 2, 1, '', '', 'X355-BAD');
        CopyLib.ExchField(EntryNo, 'LINE', 2, 2, '', '', PadStr('bad', 101, 'X'));
        CopyLib.ExchMapping(Mapping, 'T353A', 'T353A', 'LINE');
        CopyLib.ExchRule(Mapping, 1, 1, 0, '', '');
        CopyLib.ExchRule(Mapping, 2, 3, 0, '', '');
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
        CopyLib.ExchCleanup();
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
        CopyLib.NativeSetup(Mapping, 0);
        Mapping.Atomic := true;
        Mapping.Modify(true);

        Upgrade.PreserveExistingCopyAtomicity();

        Mapping.Get(Mapping.ID);
        Assert.IsTrue(Mapping.Atomic, 'First later upgrade preserves a new atomic mapping');
        Upgrade.PreserveExistingCopyAtomicity();
        Mapping.Get(Mapping.ID);
        Assert.IsTrue(Mapping.Atomic, 'Repeated upgrades preserve the atomic choice');
        CopyLib.NativeCleanup();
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
        CopyLib.NativeSetup(Mapping, 0);
        Mapping.Atomic := true;
        Mapping.Modify(true);
        CopyLib.ExchCleanup();
        CopyLib.ExchCreateDef('T353A', false, 'LINE', 1);
        CopyLib.ExchMapping(Exchange, 'T353A', 'T353A', 'LINE');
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
        CopyLib.ExchCleanup();
        CopyLib.NativeCleanup();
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
        CopyLib.MsgSetup(Mapping, 2);
        Mapping.Atomic := true;
        Mapping."On Error" := Mapping."On Error"::SkipRow;
        Mapping.Modify(true);
        Commit();
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", CopyLib.MsgRequest(Mapping.Code, 'simulate'));
        CopyLib.MsgAssertSuccess(Response);
        Response.Get('onErrorIgnored', Token);
        Assert.IsTrue(Token.AsValue().AsBoolean(), 'Preview explains ignored stored SkipRow');
        Request := CopyLib.MsgConfirm(Mapping, 2);
        Request.Add('atomic', false);
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Request);
        CopyLib.MsgAssertSuccess(Response);
        Response.Get('atomic', Token);
        Assert.IsFalse(Token.AsValue().AsBoolean(), 'Explicit false overrides true mapping');
        Mapping.Get(Mapping.ID);
        Assert.IsTrue(Mapping.Atomic, 'False override stays local to run');
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLib.MsgConfirm(Mapping, 2));
        CopyLib.MsgAssertSuccess(Response);
        Response.Get('atomic', Token);
        Assert.IsTrue(Token.AsValue().AsBoolean(), 'Omitted uses the true mapping');
        Request := CopyLib.MsgConfirm(Mapping, 2);
        Request.Add('atomic', 'true');
        CopyLib.MsgAssertRefused(CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Request), 'InvalidParameter');
        CopyLib.MsgCleanup();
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
        CopyLib.MsgSetup(Mapping, 2);
        Mapping.Atomic := true;
        Mapping.Modify(true);
        Commit();
        Request := CopyLib.MsgConfirm(Mapping, 2);
        Request.Add('atomic', false);
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", Request);
        CopyLib.MsgAssertSuccess(Response);
        JobText := CopyLib.MsgGetText(Response, 'jobQueueEntryId');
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
        CopyLib.MsgCleanup();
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
        CopyLib.ExchCleanup();
        CopyLib.ExchCreateDef('T353Q', false, 'LINE', 1);
        EntryNo := CopyLib.ExchNewEntry('T353Q', false);
        CopyLib.ExchField(EntryNo, 'LINE', 1, 1, '', '', 'X355-QUEUE');
        CopyLib.ExchMapping(Mapping, 'T353Q', 'T353Q', 'LINE');
        CopyLib.ExchRule(Mapping, 1, 1, 0, '', '');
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
        CopyLib.ExchCleanup();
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
        CopyLib.NativeCleanup();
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

    /// <summary>#482: every refusal that Run returns for atomic, onError and Atomic Max Rows has its own entry in the errors chapter.</summary>
    [Test]
    procedure AC482_RunErrorsNameAtomicRefusals()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        RunMsg: Codeunit "Copy Run Msg ori";
        Errors: JsonArray;
        Request: JsonObject;
        Response: JsonObject;
        Fix: Text;
    begin
        // [GIVEN] A two-row table mapping and the published Run errors chapter.
        CopyLib.MsgSetup(Mapping, 2);
        Mapping.Get(Mapping.ID);
        RunMsg.GetErrors(Errors);
        // [WHEN] atomic is not a boolean. [THEN] The chapter names the code and the parameter.
        Request := CopyLib.MsgConfirm(Mapping, 2);
        Request.Add('atomic', 'true');
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Request);
        AssertRefusal482(Response, 'InvalidParameter', 'atomic', '');
        ErrorFix482(Errors, 'InvalidParameter', 'atomic');
        // [WHEN] An atomic run asks for SkipRow. [THEN] The chapter names the code and the parameter.
        Request := CopyLib.MsgConfirm(Mapping, 2);
        Request.Add('atomic', true);
        Request.Add('onError', 'SkipRow');
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Request);
        AssertRefusal482(Response, 'InvalidParameter', 'onError', 'SkipRow');
        ErrorFix482(Errors, 'InvalidParameter', 'onError');
        // [WHEN] An atomic run is above the bound. [THEN] The chapter names AtomicLimit.
        Request := CopyLib.MsgConfirm(Mapping, 2);
        Request.Add('atomic', true);
        Response := DispatchAtBound482("Message Type ori"::"Orchestrator.CopyMapping.Run", Request, 1);
        AssertRefusal482(Response, 'PreconditionFailed', 'atomic', 'AtomicLimit');
        Assert.IsTrue(Target.IsEmpty(), 'Refusals write nothing');
        Fix := ErrorFix482(Errors, 'PreconditionFailed', 'AtomicLimit');
        Assert.IsTrue(Fix.Contains('Narrow the source filter'), 'Run: filter step');
        Assert.IsTrue(Fix.Contains('atomic:false'), 'Run: opt-out step');
        Assert.IsTrue(Fix.Contains('does not delete its source'), 'Run: opt-out is not for a deleting mapping');
        Assert.IsTrue(Fix.Contains('not in a Commit After Step group'), 'Run: opt-out is not for a group');
        Assert.IsTrue(Fix.Contains('split the import'), 'Run: Data Exchange step');
        // [THEN] The advised opt-out works for this mapping, and a run exactly at the bound is accepted.
        Request := CopyLib.MsgConfirm(Mapping, 2);
        Request.Add('atomic', false);
        CopyLib.MsgAssertSuccess(DispatchAtBound482("Message Type ori"::"Orchestrator.CopyMapping.Run", Request, 1));
        Request := CopyLib.MsgConfirm(Mapping, 2);
        Request.Add('atomic', true);
        CopyLib.MsgAssertSuccess(DispatchAtBound482("Message Type ori"::"Orchestrator.CopyMapping.Run", Request, 2));
        CopyLib.MsgCleanup();
    end;

    /// <summary>#482: Enqueue names atomic and AtomicLimit. It does not declare onError, so its chapter has no entry for it.</summary>
    [Test]
    procedure AC482_EnqueueErrorsNameAtomicRefusals()
    var
        Mapping: Record "Copy Table Mapping ori";
        EnqueueMsg: Codeunit "Copy Enqueue Msg ori";
        Errors: JsonArray;
        Request: JsonObject;
        Response: JsonObject;
        Fix: Text;
        Written: Text;
    begin
        CopyLib.MsgSetup(Mapping, 2);
        Mapping.Get(Mapping.ID);
        EnqueueMsg.GetErrors(Errors);
        // [WHEN] atomic is not a boolean. [THEN] The chapter names the code and the parameter.
        Request := CopyLib.MsgConfirm(Mapping, 2);
        Request.Add('atomic', 'true');
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", Request);
        AssertRefusal482(Response, 'InvalidParameter', 'atomic', '');
        ErrorFix482(Errors, 'InvalidParameter', 'atomic');
        // [WHEN] An atomic job is above the bound. [THEN] The chapter names AtomicLimit.
        Request := CopyLib.MsgConfirm(Mapping, 2);
        Request.Add('atomic', true);
        Response := DispatchAtBound482("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", Request, 1);
        AssertRefusal482(Response, 'PreconditionFailed', 'atomic', 'AtomicLimit');
        Fix := ErrorFix482(Errors, 'PreconditionFailed', 'AtomicLimit');
        Assert.IsTrue(Fix.Contains('Narrow the source filter'), 'Enqueue: filter step');
        Assert.IsTrue(Fix.Contains('atomic:false'), 'Enqueue: opt-out step');
        Assert.IsTrue(Fix.Contains('split the import'), 'Enqueue: Data Exchange step');
        // [WHEN] onError is sent. [THEN] Foundation refuses the undeclared parameter, and the chapter does not name it.
        Request := CopyLib.MsgConfirm(Mapping, 2);
        Request.Add('atomic', true);
        Request.Add('onError', 'SkipRow');
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", Request);
        Assert.AreEqual('UnknownParameter', CopyLib.MsgGetText(Response, 'code'), 'Enqueue does not declare onError');
        Errors.WriteTo(Written);
        Assert.IsFalse(Written.Contains('onError'), 'Enqueue chapter does not name onError');
        CopyLib.MsgCleanup();
    end;

    /// <summary>#482: Preview names atomic, onError and, for a mapping that deletes its source, AtomicLimit.</summary>
    [Test]
    procedure AC482_PreviewErrorsNameAtomicRefusals()
    var
        Mapping: Record "Copy Table Mapping ori";
        Unused: Record "Copy Table Mapping ori";
        Source: Record "Copy Marker Source ori";
        PreviewMsg: Codeunit "Copy Preview Msg ori";
        Errors: JsonArray;
        Request: JsonObject;
        Response: JsonObject;
        Fix: Text;
    begin
        PreviewMsg.GetErrors(Errors);
        // [GIVEN] A two-row table mapping that keeps its source.
        CopyLib.MsgSetup(Mapping, 2);
        // [WHEN] atomic is not a boolean. [THEN] The chapter names the code and the parameter.
        Request := CopyLib.MsgRequest(Mapping.Code, 'simulate');
        Request.Add('atomic', 'true');
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", Request);
        AssertRefusal482(Response, 'InvalidParameter', 'atomic', '');
        ErrorFix482(Errors, 'InvalidParameter', 'atomic');
        // [WHEN] An atomic preview has SkipRow. [THEN] The chapter names the code and the parameter, and tells the caller to leave it out.
        Request := CopyLib.MsgRequest(Mapping.Code, 'simulate');
        Request.Add('atomic', true);
        Request.Add('onError', 'SkipRow');
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", Request);
        AssertRefusal482(Response, 'InvalidParameter', 'onError', 'SkipRow');
        Fix := ErrorFix482(Errors, 'InvalidParameter', 'onError');
        Assert.IsTrue(Fix.Contains('Leave onError out'), 'Preview: leave onError out');
        // [WHEN] The source is above the bound and is kept. [THEN] Preview answers.
        Request := CopyLib.MsgRequest(Mapping.Code, 'simulate');
        Request.Add('atomic', true);
        CopyLib.MsgAssertSuccess(DispatchAtBound482("Message Type ori"::"Orchestrator.CopyMapping.Preview", Request, 1));
        CopyLib.MsgCleanup();
        // [GIVEN] A mapping with Delete Source After Copy and two source rows.
        CopyLib.PostingSetup384(Mapping, Unused, false);
        Source.SetRange("No.", 1, 99);
        Mapping.SetViewAsFilter(Source.GetView(false));
        Mapping.Modify(true);
        Commit();
        // [WHEN] It is above the bound. [THEN] The chapter names AtomicLimit and says that atomic:false is refused.
        Response := DispatchAtBound482("Message Type ori"::"Orchestrator.CopyMapping.Preview", PostingPreview482(Mapping), 1);
        AssertRefusal482(Response, 'PreconditionFailed', 'atomic', 'AtomicLimit');
        Fix := ErrorFix482(Errors, 'PreconditionFailed', 'AtomicLimit');
        Assert.IsTrue(Fix.Contains('Narrow the source filter'), 'Preview: filter step');
        Assert.IsTrue(Fix.Contains('DeleteSourceNotAllowed'), 'Preview: atomic:false is refused');
        Assert.IsFalse(Fix.Contains('Data Exchange'), 'Preview: deletion needs a table source');
        // [THEN] The runtime refuses atomic:false as the chapter says.
        Request := PostingPreview482(Mapping);
        Request.Add('atomic', false);
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", Request);
        CopyLib.MsgAssertRefused(Response, 'DeleteSourceNotAllowed');
        CopyLib.PostingCleanup384();
    end;

    /// <summary>#482: a Data Exchange copy cannot opt out of the bound, as the Run and Enqueue chapters say.</summary>
    [Test]
    procedure AC482_DataExchangeCannotOptOut()
    var
        Mapping: Record "Copy Table Mapping ori";
        Request: JsonObject;
        Response: JsonObject;
        EntryA: Integer;
        EntryB: Integer;
        Version: Integer;
    begin
        // [GIVEN] A Data Exchange mapping with two rows in the entry.
        CopyLib.Exch354Setup(Mapping, EntryA, EntryB, 'A', 'B');
        Commit();
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", CopyLib.Exch354Request(Mapping, EntryA, -1, 0));
        CopyLib.MsgAssertSuccess(Response);
        Version := CopyLib.MsgGetInt(Response, 'version');
        // [WHEN] atomic:false is sent above the bound. [THEN] Run and Enqueue still answer AtomicLimit.
        Request := CopyLib.Exch354Request(Mapping, EntryA, 2, Version);
        Request.Add('atomic', false);
        Response := DispatchAtBound482("Message Type ori"::"Orchestrator.CopyMapping.Run", Request, 1);
        AssertRefusal482(Response, 'PreconditionFailed', 'atomic', 'AtomicLimit');
        Response := DispatchAtBound482("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", Request, 1);
        AssertRefusal482(Response, 'PreconditionFailed', 'atomic', 'AtomicLimit');
        CopyLib.ExchCleanup();
    end;

    /// <summary>#486 AC1: for a mapping that deletes its source, Run and Preview suggest only the source filter, and that step works.</summary>
    [Test]
    procedure AC486_DeletingMappingNextStep()
    var
        Mapping: Record "Copy Table Mapping ori";
        Unused: Record "Copy Table Mapping ori";
        Source: Record "Copy Marker Source ori";
        Target: Record "Copy Marker Target ori";
        Request: JsonObject;
        Response: JsonObject;
        SavedLanguage: Integer;
        LanguageId: Integer;
    begin
        // [GIVEN] A mapping with Delete Source After Copy and two source rows.
        CopyLib.PostingSetup384(Mapping, Unused, false);
        Source.SetRange("No.", 1, 99);
        Mapping.SetViewAsFilter(Source.GetView(false));
        Mapping.Modify(true);
        Commit();
        Mapping.Get(Mapping.ID);
        SavedLanguage := GlobalLanguage();
        foreach LanguageId in Languages486() do begin
            GlobalLanguage(LanguageId);
            // [WHEN] Preview and Run are above the bound. [THEN] The next step is only the filter.
            Response := DispatchAtBound482("Message Type ori"::"Orchestrator.CopyMapping.Preview", PostingPreview482(Mapping), 1);
            AssertNextStep486(Response, NarrowOnly486(LanguageId));
            Response := DispatchAtBound482("Message Type ori"::"Orchestrator.CopyMapping.Run", PostingRun486(Mapping, 2), 1);
            AssertNextStep486(Response, NarrowOnly486(LanguageId));
        end;
        GlobalLanguage(SavedLanguage);
        Assert.IsTrue(Target.IsEmpty(), 'Refusals write nothing');
        // [THEN] The runtime refuses atomic:false for this mapping.
        Request := PostingRun486(Mapping, 2);
        Request.Add('atomic', false);
        CopyLib.MsgAssertRefused(DispatchAtBound482("Message Type ori"::"Orchestrator.CopyMapping.Run", Request, 1), 'DeleteSourceNotAllowed');
        // [WHEN] The filter is narrowed to one row. [THEN] The run is accepted at the same bound.
        Source.SetRange("No.", 1);
        Mapping.SetViewAsFilter(Source.GetView(false));
        Mapping.Modify(true);
        Commit();
        Mapping.Get(Mapping.ID);
        CopyLib.MsgAssertSuccess(DispatchAtBound482("Message Type ori"::"Orchestrator.CopyMapping.Run", PostingRun486(Mapping, 1), 1));
        CopyLib.PostingCleanup384();
    end;

    /// <summary>#486 AC2: for a Run in a Commit After Step group (Omit Commit) the next step is only the source filter.</summary>
    [Test]
    procedure AC486_GroupNextStep()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        Request: JsonObject;
        Response: JsonObject;
        SavedLanguage: Integer;
        LanguageId: Integer;
    begin
        // [GIVEN] A two-row atomic mapping that keeps its source.
        CopyLib.MsgSetup(Mapping, 2);
        Mapping.Get(Mapping.ID);
        SavedLanguage := GlobalLanguage();
        foreach LanguageId in Languages486() do begin
            GlobalLanguage(LanguageId);
            // [WHEN] A group member is above the bound, with and without a confirmation. [THEN] The next step is only the filter.
            Request := CopyLib.MsgConfirm(Mapping, 2);
            Request.Add('atomic', true);
            Response := DispatchAtBound486("Message Type ori"::"Orchestrator.CopyMapping.Run", Request, 1, true);
            AssertNextStep486(Response, NarrowOnly486(LanguageId));
            Clear(Request);
            Request.Add('code', Mapping.Code);
            Request.Add('atomic', true);
            Response := DispatchAtBound486("Message Type ori"::"Orchestrator.CopyMapping.Run", Request, 1, true);
            AssertNextStep486(Response, NarrowOnly486(LanguageId));
        end;
        GlobalLanguage(SavedLanguage);
        // [THEN] The runtime refuses atomic:false in a group.
        Request := CopyLib.MsgConfirm(Mapping, 2);
        Request.Add('atomic', false);
        CopyLib.MsgAssertRefused(DispatchAtBound486("Message Type ori"::"Orchestrator.CopyMapping.Run", Request, 1, true), 'OpenTransaction');
        Assert.IsTrue(Target.IsEmpty(), 'Refusals write nothing');
        CopyLib.MsgCleanup();
    end;

    /// <summary>#486 AC3: other table mappings keep the atomic:false step in Run and Enqueue, and Data Exchange keeps its own step.</summary>
    [Test]
    procedure AC486_OtherNextStepsUnchanged()
    var
        Mapping: Record "Copy Table Mapping ori";
        Request: JsonObject;
        Response: JsonObject;
        SavedLanguage: Integer;
        LanguageId: Integer;
        EntryA: Integer;
        EntryB: Integer;
        Version: Integer;
    begin
        SavedLanguage := GlobalLanguage();
        // [GIVEN] A two-row table mapping that keeps its source.
        CopyLib.MsgSetup(Mapping, 2);
        Mapping.Get(Mapping.ID);
        foreach LanguageId in Languages486() do begin
            GlobalLanguage(LanguageId);
            Request := CopyLib.MsgConfirm(Mapping, 2);
            Request.Add('atomic', true);
            // [WHEN] Run and Enqueue are above the bound. [THEN] The step still names atomic:false.
            Response := DispatchAtBound482("Message Type ori"::"Orchestrator.CopyMapping.Run", Request, 1);
            AssertNextStep486(Response, TableStep486(LanguageId));
            Response := DispatchAtBound482("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", Request, 1);
            AssertNextStep486(Response, TableStep486(LanguageId));
        end;
        GlobalLanguage(SavedLanguage);
        CopyLib.MsgCleanup();
        // [GIVEN] A Data Exchange mapping with two rows in the entry.
        CopyLib.Exch354Setup(Mapping, EntryA, EntryB, 'A', 'B');
        Commit();
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", CopyLib.Exch354Request(Mapping, EntryA, -1, 0));
        CopyLib.MsgAssertSuccess(Response);
        Version := CopyLib.MsgGetInt(Response, 'version');
        foreach LanguageId in Languages486() do begin
            GlobalLanguage(LanguageId);
            // [WHEN] It runs alone and in a group above the bound. [THEN] The step is the Data Exchange step.
            Request := CopyLib.Exch354Request(Mapping, EntryA, 2, Version);
            Response := DispatchAtBound486("Message Type ori"::"Orchestrator.CopyMapping.Run", Request, 1, false);
            AssertNextStep486(Response, ExchangeStep486(LanguageId));
            Response := DispatchAtBound486("Message Type ori"::"Orchestrator.CopyMapping.Run", Request, 1, true);
            AssertNextStep486(Response, ExchangeStep486(LanguageId));
        end;
        GlobalLanguage(SavedLanguage);
        CopyLib.ExchCleanup();
    end;

    /// <summary>#486: the engine checks the bound again after the first check. Its AtomicLimit gives the same choice of next step, and other codes are unchanged.</summary>
    [Test]
    procedure AC486_EngineLimitNextStep()
    var
        Mapping: Record "Copy Table Mapping ori";
        SavedLanguage: Integer;
        LanguageId: Integer;
    begin
        SavedLanguage := GlobalLanguage();
        foreach LanguageId in Languages486() do begin
            GlobalLanguage(LanguageId);
            // [WHEN] The engine raises AtomicLimit for a deleting mapping. [THEN] Only the filter is suggested.
            Mapping."Delete Source After Copy" := true;
            Assert.AreEqual(NarrowOnly486(LanguageId), CopyLib.MsgText(RunCodeAnswer486(Mapping, 'AtomicLimit'), 'nextStep'), 'Engine limit, deleting mapping');
            Assert.AreEqual('AtomicLimit', CopyLib.MsgText(RunCodeAnswer486(Mapping, 'AtomicLimit'), 'received'), 'Detail is kept');
            Assert.IsFalse(CopyLib.MsgText(RunCodeAnswer486(Mapping, 'VersionChanged'), 'nextStep') = NarrowOnly486(LanguageId), 'Another code keeps its own step');
            // [WHEN] The mapping keeps its source. [THEN] atomic:false is still suggested.
            Mapping."Delete Source After Copy" := false;
            Assert.IsTrue(CopyLib.MsgText(RunCodeAnswer486(Mapping, 'AtomicLimit'), 'nextStep').Contains('atomic:false'), 'Engine limit, other mapping');
        end;
        GlobalLanguage(SavedLanguage);
    end;

    local procedure RunCodeAnswer486(Mapping: Record "Copy Table Mapping ori"; IssueCodeName: Text): JsonObject
    var
        TempArgument: Record "Message Argument ori" temporary;
        Common: Codeunit "Copy Msg Common ori";
    begin
        TempArgument.ID := CreateGuid();
        TempArgument.Insert();
        Common.RespondRunCode(TempArgument, Mapping, IssueCodeName);
        exit(TempArgument.GetResponseJson());
    end;

    local procedure PostingRun486(Mapping: Record "Copy Table Mapping ori"; ExpectedCount: Integer) Request: JsonObject
    var
        Parameters: JsonObject;
    begin
        Request := CopyLib.MsgConfirm(Mapping, ExpectedCount);
        Parameters.Add('postingNo', 'POST486');
        Request.Add('parameters', Parameters);
    end;

    local procedure AssertNextStep486(Response: JsonObject; Expected: Text)
    begin
        AssertRefusal482(Response, 'PreconditionFailed', 'atomic', 'AtomicLimit');
        Assert.AreEqual(Expected, CopyLib.MsgText(Response, 'nextStep'), 'Next step');
    end;

    local procedure Languages486() Languages: List of [Integer]
    begin
        Languages.Add(1033);
        Languages.Add(1039);
    end;

    local procedure NarrowOnly486(LanguageId: Integer): Text
    begin
        if LanguageId = 1039 then
            exit('Þrengdu upprunasíuna.');
        exit('Narrow the source filter.');
    end;

    local procedure TableStep486(LanguageId: Integer): Text
    begin
        if LanguageId = 1039 then
            exit('Þrengdu upprunasíuna eða sendu atomic:false til að staðfesta hverja lotu.');
        exit('Narrow the source filter or send atomic:false to commit per batch.');
    end;

    local procedure ExchangeStep486(LanguageId: Integer): Text
    begin
        if LanguageId = 1039 then
            exit('Skiptu innflutningnum eða hafðu samband við kerfisstjóra. Gagnaskiptakeyrslur verða að vera allt eða ekkert.');
        exit('Split the import or contact the administrator. Data Exchange runs cannot opt out of atomicity.');
    end;

    /// <summary>Dispatches with a lowered Atomic Max Rows and restores the setting before anything is asserted.</summary>
    local procedure DispatchAtBound482(MessageType: Enum "Message Type ori"; Request: JsonObject; Bound: Integer): JsonObject
    begin
        exit(DispatchAtBound486(MessageType, Request, Bound, false));
    end;

    /// <summary>As above; OmitCommit dispatches like a member of a Commit After Step group.</summary>
    local procedure DispatchAtBound486(MessageType: Enum "Message Type ori"; Request: JsonObject; Bound: Integer; OmitCommit: Boolean) Response: JsonObject
    var
        Setup: Record "Scheduler Setup ori";
        PreviousLimit: Integer;
    begin
        Setup.Get();
        PreviousLimit := Setup."Atomic Max Rows";
        Setup."Atomic Max Rows" := Bound;
        Setup.Modify();
        Commit();
        if OmitCommit then
            Response := CopyLib.MsgDispatchOmit(MessageType, Request)
        else
            Response := CopyLib.MsgDispatch(MessageType, Request);
        Setup.Get();
        Setup."Atomic Max Rows" := PreviousLimit;
        Setup.Modify();
        Commit();
    end;

    /// <summary>#578 AC1/AC2/AC3: onError alone in batches is not saved, and a later run stops as the mapping says.</summary>
    [Test]
    procedure AC578_OnErrorNotSaved()
    begin
        BatchedOverride578('SkipRow', 0);
    end;

    /// <summary>#578 AC1/AC2/AC3: batchSize alone in batches is not saved, and a later run commits in the batches of the mapping.</summary>
    [Test]
    procedure AC578_BatchSizeNotSaved()
    begin
        BatchedOverride578('', 1);
    end;

    /// <summary>#578 AC1/AC2/AC3: onError and batchSize together in batches are not saved.</summary>
    [Test]
    procedure AC578_BothNotSaved()
    begin
        BatchedOverride578('SkipRow', 1);
    end;

    /// <summary>#578 AC1/AC3: an atomic run does not save onError and batchSize on the mapping.</summary>
    [Test]
    procedure AC578_AtomicNotSaved()
    var
        Mapping: Record "Copy Table Mapping ori";
        Response: JsonObject;
    begin
        Setup578(Mapping, "Copy On Error ori"::SkipRow, true);
        Response := Run578(Mapping, 'Stop', 3, '');
        CopyLib.MsgAssertSuccess(Response);
        Assert.AreEqual('Completed', CopyLib.MsgText(Response, 'runStatus'), 'The atomic run completes');
        AssertMappingKept578(Mapping);
        CopyLib.MsgCleanup();
    end;

    /// <summary>#578 AC1/AC3: a run that fails after a committed batch and is resumed with both parameters leaves the mapping alone.</summary>
    [Test]
    procedure AC578_ResumeNotSaved()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Response: JsonObject;
    begin
        Setup578(Mapping, "Copy On Error ori"::Stop, false);
        BreakRow578();
        Response := Run578(Mapping, '', 0, '');
        CopyLib.MsgAssertSuccess(Response);
        Assert.AreEqual('Failed', CopyLib.MsgText(Response, 'runStatus'), 'The first run stops');
        GetRun578(Response, CopyRun);
        Assert.AreEqual(1, CopyRun.Batches, 'One batch committed before the failure');
        AssertMappingKept578(Mapping);
        Response := Run578(Mapping, 'SkipRow', 1, CopyLib.MsgText(Response, 'runId'));
        CopyLib.MsgAssertSuccess(Response);
        Assert.AreEqual('Completed', CopyLib.MsgText(Response, 'runStatus'), 'The resume uses its own onError');
        AssertMappingKept578(Mapping);
        CopyLib.MsgCleanup();
    end;

    /// <summary>#629 AC3: onError on a run still takes SkipRow in any case and skips the failing row; the caption Skip Row is not a value.</summary>
    [Test]
    procedure AC629_OnErrorTakesNameNotCaption()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        Response: JsonObject;
        SavedLanguage: Integer;
        Token: Text;
        Tokens: List of [Text];
    begin
        SavedLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        Tokens.Add('SkipRow');
        Tokens.Add('skiprow');
        Tokens.Add('SKIPROW');
        foreach Token in Tokens do begin
            // [GIVEN] A mapping that stops on errors, and a fourth row that fails.
            Setup578(Mapping, "Copy On Error ori"::Stop, false);
            BreakRow578();
            // [WHEN] The run sends the name. [THEN] The failing row is skipped and the other four are copied.
            Response := Run578(Mapping, Token, 0, '');
            CopyLib.MsgAssertSuccess(Response);
            Assert.AreEqual('Completed', CopyLib.MsgText(Response, 'runStatus'), 'Run with ' + Token);
            Assert.AreEqual(4, Target.Count(), 'Rows copied with ' + Token);
        end;
        // [WHEN] The run sends the caption. [THEN] It is refused and nothing is copied.
        Setup578(Mapping, "Copy On Error ori"::Stop, false);
        Response := Run578(Mapping, 'Skip Row', 0, '');
        AssertRefusal482(Response, 'InvalidParameter', 'onError', '');
        Assert.AreEqual(0, Target.Count(), 'A refused run copies nothing');
        CopyLib.MsgCleanup();
        GlobalLanguage(SavedLanguage);
    end;

    local procedure BatchedOverride578(OnError: Text; BatchSize: Integer)
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Response: JsonObject;
    begin
        Setup578(Mapping, "Copy On Error ori"::Stop, false);
        Response := Run578(Mapping, OnError, BatchSize, '');
        CopyLib.MsgAssertSuccess(Response);
        Assert.AreEqual('Completed', CopyLib.MsgText(Response, 'runStatus'), 'The run with parameters completes');
        AssertMappingKept578(Mapping);
        // The later run sends neither parameter: the stored Stop and Batch Size 2 apply to the bad fourth row.
        BreakRow578();
        Response := Run578(Mapping, '', 0, '');
        CopyLib.MsgAssertSuccess(Response);
        Assert.AreEqual('Failed', CopyLib.MsgText(Response, 'runStatus'), 'The later run stops');
        GetRun578(Response, CopyRun);
        Assert.AreEqual(1, CopyRun.Batches, 'The later run commits in the batches of the mapping');
        AssertMappingKept578(Mapping);
        CopyLib.MsgCleanup();
    end;

    local procedure Setup578(var Mapping: Record "Copy Table Mapping ori"; OnError: Enum "Copy On Error ori"; Atomic: Boolean)
    begin
        CopyLib.MsgSetup(Mapping, 5);
        CopyLib.NativeOrderSource();
        Mapping.Get(Mapping.ID);
        Mapping."On Error" := OnError;
        Mapping."Batch Size" := 2;
        Mapping.Atomic := Atomic;
        Mapping."Validate Fields" := true;
        Mapping.Modify(true);
        Commit();
        Mapping.Get(Mapping.ID);
    end;

    local procedure BreakRow578()
    var
        Source: Record "Copy Marker Source ori";
    begin
        Source.Get(4);
        Source.Value := 'ZX-LEAK-VALIDATE-4';
        Source.Modify();
        Commit();
    end;

    local procedure Run578(Mapping: Record "Copy Table Mapping ori"; OnError: Text; BatchSize: Integer; ResumeId: Text): JsonObject
    var
        Request: JsonObject;
    begin
        Request := CopyLib.MsgConfirm(Mapping, 5);
        if OnError <> '' then
            Request.Add('onError', OnError);
        if BatchSize > 0 then
            Request.Add('batchSize', BatchSize);
        if ResumeId <> '' then
            Request.Add('resume', ResumeId);
        exit(CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Request));
    end;

    local procedure GetRun578(Response: JsonObject; var CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori")
    var
        RunId: Guid;
    begin
        Evaluate(RunId, CopyLib.MsgText(Response, 'runId'));
        CopyRun.Get(RunId);
    end;

    /// <summary>Reads the mapping from the database and compares it with the copy taken before the runs.</summary>
    local procedure AssertMappingKept578(Before: Record "Copy Table Mapping ori")
    var
        Stored: Record "Copy Table Mapping ori";
    begin
        Stored.Get(Before.ID);
        Assert.AreEqual(Before."On Error", Stored."On Error", 'On Error is not saved by a run');
        Assert.AreEqual(Before."Batch Size", Stored."Batch Size", 'Batch Size is not saved by a run');
        Assert.AreEqual(Before.Version, Stored.Version, 'Version does not change');
    end;

    local procedure PostingPreview482(Mapping: Record "Copy Table Mapping ori") Request: JsonObject
    var
        Parameters: JsonObject;
    begin
        Request := CopyLib.MsgRequest(Mapping.Code, 'simulate');
        Parameters.Add('postingNo', 'POST482');
        Request.Add('parameters', Parameters);
    end;

    local procedure AssertRefusal482(Response: JsonObject; ErrorCode: Text; Parameter: Text; Received: Text)
    var
        Written: Text;
    begin
        Response.WriteTo(Written);
        Assert.AreEqual(ErrorCode, CopyLib.MsgText(Response, 'code'), 'Code: ' + Written);
        Assert.AreEqual(Parameter, CopyLib.MsgText(Response, 'parameter'), 'Parameter: ' + Written);
        if Received <> '' then
            Assert.AreEqual(Received, CopyLib.MsgText(Response, 'received'), 'Received: ' + Written);
    end;

    /// <summary>Finds the one entry with this code whose error text starts with this name, and returns its fix text.</summary>
    local procedure ErrorFix482(Errors: JsonArray; ErrorCode: Text; Name: Text) Fix: Text
    var
        Entry: JsonToken;
        Matches: Integer;
    begin
        foreach Entry in Errors do
            if (CopyLib.MsgText(Entry.AsObject(), 'code') = ErrorCode) and CopyLib.MsgText(Entry.AsObject(), 'error').StartsWith(Name + ':') then begin
                Matches += 1;
                Fix := CopyLib.MsgText(Entry.AsObject(), 'fix');
            end;
        Assert.AreEqual(1, Matches, 'Entries in the errors chapter for ' + ErrorCode + ' ' + Name);
        Assert.AreNotEqual('', Fix, 'Fix text for ' + Name);
    end;
}
