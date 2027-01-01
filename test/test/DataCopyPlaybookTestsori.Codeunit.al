namespace Origo.Bifrost.Orchestrator.Test;

using Microsoft.Foundation.NoSeries;
using Microsoft.Purchases.Document;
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
using Microsoft.Purchases.Vendor;
using Microsoft.Sales.Document;

/// <summary>
/// #356 Copy Table playbook polling and #384 posting-group copy.
/// Shared fixtures and event subscribers: codeunit 96476 "Data Copy Tests ori".
/// </summary>
codeunit 96455 "Data Copy Playbook Tests ori"
{
    Subtype = Test;
    RequiredTestIsolation = Disabled;
    TestPermissions = Disabled;

    var
        CopyLib: Codeunit "Data Copy Tests ori";
        Assert: Codeunit "Library Assert";
        PlaybookLib: Codeunit "Playbook Test Library ori";
        Series405Tok: Label 'BIFT405-PINV', Locked = true;
        Group405Tok: Label 'BIFT-405G', Locked = true;
        Poll356Tok: Label 'BIFT-356-PB', Locked = true;
        Playbook501Tok: Label 'BIFT-501', Locked = true;
        // The write fails when item equals failOn: for the even steps.
        Lock612Tok: Label 'BIFT-612', Locked = true;
        Child612Tok: Label 'BIFT-612C', Locked = true;
        CopyLine612Tok: Label 'BIFT-612-L%1', Locked = true;
        CopyTarget612Tok: Label 'BIFT-612-T', Locked = true;
        Call612Tok: Label '{"playbookCode":"%1","ignoreWarnings":true}', Locked = true;
        Update612Tok: Label '{"tableName":"Copy Marker Target ori","data":[{"primaryKey":{"No_":%1},"fields":{"Value":"L612"}}]}', Locked = true;
        RawLock612Tok: Label '{"mode":"write","source":"L612-RAW","item":"1","lock":"true"}', Locked = true;
        Outside612Tok: Label '{"mode":"write","source":"L612-OUT","item":"1"}', Locked = true;
        Read612Tok: Label '{"tableName":"Copy Marker Target ori","tableView":"WHERE(No.=FILTER(612001..612002))"}', Locked = true;
        List612Tok: Label '{"mode":"list"}', Locked = true;
        Fail612Tok: Label '{"mode":"write","source":"L612-ERR","item":"1","failOn":"1"}', Locked = true;
        Restart612EnTxt: Label 'Nothing from this run was saved and no step that ran reaches outside Business Central. You can start the whole run again.', Locked = true;
        Restart612IsTxt: Label 'Ekkert úr þessari keyrslu var vistað og ekkert skref sem keyrði nær út fyrir Business Central. Hægt er að ræsa alla keyrsluna aftur.', Locked = true;
        Check612EnTxt: Label 'Part of the run may be done. The first step that did not complete is step %1. Check what was saved or sent before you start the run again.', Locked = true;
        Check612IsTxt: Label 'Hluta keyrslunnar gæti verið lokið. Fyrsta skrefið sem kláraðist ekki er skref %1. Athugaðu hvað var vistað eða sent áður en þú ræsir keyrsluna aftur.', Locked = true;
        Items612EnTxt: Label 'Part of the run may be done, and some items of step %1 may be done. Step %1 is the first step that did not complete. Check what was saved or sent before you start the run again.', Locked = true;
        Items612IsTxt: Label 'Hluta keyrslunnar gæti verið lokið og sumum hlutum í skrefi %1 gæti verið lokið. Skref %1 er fyrsta skrefið sem kláraðist ekki. Athugaðu hvað var vistað eða sent áður en þú ræsir keyrsluna aftur.', Locked = true;
        SavedGuard612: Text;
        GroupWrite501Tok: Label '{"mode":"write","source":"CG501-%1","item":"0","failOn":"%2"}', Locked = true;
        Def501Tok: Label 'T353X501', Locked = true;
        Mapping501Tok: Label 'T501', Locked = true;
        Vendor501Tok: Label 'X361-1', Locked = true;
        Customer501Tok: Label 'X361-1', Locked = true;
        UnknownItem501Tok: Label 'X361-1', Locked = true;
        UnknownGln501Tok: Label 'X361-1', Locked = true;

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
        CopyLib.Exch354Setup(Mapping, EntryA, EntryB, 'X356-D', 'X356-E');
        CopyLib.ExchField(EntryA, 'LINE', 3, 1, '', '', 'X356-BAD-' + PadStr('', 40, 'Z'));
        Commit();
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", CopyLib.Exch354Request(Mapping, EntryA, -1, 0));
        Matched := CopyLib.SourceMatched356(Response);
        JobId := CopyLib.Enqueue356(Mapping, EntryA, Matched, CopyLib.MsgGetInt(Response, 'version'), true);
        Job.Get(JobId);
        // [WHEN] the job runs
        if Codeunit.Run(Codeunit::"Copy Table Job Queue ori", Job) then;
        ClearLastError();
        // [THEN] Failed, nothing written, and the aggregate issue is reported
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyRun.Get", CopyLib.JobRequest356(JobId, 0));
        CopyLib.MsgAssertSuccess(Response);
        Assert.AreEqual('Failed', CopyLib.MsgGetText(Response, 'runStatus'), 'Failed');
        Assert.IsTrue(CopyLib.MsgGetBool(Response, 'stopPolling'), 'Failed stops polling');
        RunItem := CopyLib.FirstRun356(Response);
        Assert.AreNotEqual('None', CopyLib.MsgGetText(RunItem, 'issueCode'), 'Aggregate issue code');
        Assert.IsTrue(RunItem.Get('issues', Issues), 'issues present');
        Assert.IsTrue(Issues.AsArray().Count() > 0, 'At least one aggregate issue');
        Assert.AreEqual(0, CopyLib.MsgGetInt(RunItem, 'inserted'), 'Nothing counted as inserted');
        Assert.IsTrue(Target.IsEmpty(), 'Nothing written');
        CopyLib.Cleanup356(JobId);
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
        CopyLib.Exch354Setup(Mapping, EntryA, EntryB, 'X356-F', 'X356-G');
        Commit();
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", CopyLib.Exch354Request(Mapping, EntryA, -1, 0));
        JobId := CopyLib.Enqueue356(Mapping, EntryA, 2, CopyLib.MsgGetInt(Response, 'version'), true);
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
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyRun.Get", CopyLib.JobRequest356(JobId, -1));
        CopyLib.MsgAssertSuccess(Response);
        Assert.AreEqual('Failed', CopyLib.MsgGetText(Response, 'runStatus'), 'Failed');
        Assert.IsTrue(CopyLib.MsgGetBool(Response, 'terminal'), 'terminal');
        RunItem := CopyLib.FirstRun356(Response);
        Assert.AreEqual('AtomicLimit', CopyLib.MsgGetText(RunItem, 'issueCode'), 'Issue from the ORI-COPY prefix');
        Assert.IsTrue(Target.IsEmpty(), 'Nothing written');
        // Unknown error text maps to Failed and is not echoed
        Job.Get(JobId);
        Job."Error Message" := 'X356 secret value text';
        Job.Modify();
        Commit();
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyRun.Get", CopyLib.JobRequest356(JobId, -1));
        RunItem := CopyLib.FirstRun356(Response);
        Assert.AreEqual('Failed', CopyLib.MsgGetText(RunItem, 'issueCode'), 'Unknown text is Failed');
        Response.WriteTo(Written);
        Assert.IsFalse(Written.Contains('X356 secret'), 'Error text never returned');
        CopyLib.Cleanup356(JobId);
    end;

    /// <summary>#356 ruling 7832189086 points 1-2: jobQueueEntryId is exclusive; wait parameters need jobQueueEntryId or runId and stay in range; an unknown or foreign entry is NotFound.</summary>
    [Test]
    procedure AC356_InvalidAndNotFound()
    var
        Request: JsonObject;
        Response: JsonObject;
    begin
        Assert.IsTrue(Request.ReadFrom('{"jobQueueEntryId":"' + Format(CreateGuid(), 0, 4) + '","runId":"' + Format(CreateGuid(), 0, 4) + '"}'), 'json');
        Assert.AreEqual('InvalidParameter', CopyLib.MsgGetText(CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyRun.Get", Request), 'code'), 'jobQueueEntryId + runId');
        Assert.IsTrue(Request.ReadFrom('{"jobQueueEntryId":"' + Format(CreateGuid(), 0, 4) + '","code":"X356","last":1}'), 'json');
        Assert.AreEqual('InvalidParameter', CopyLib.MsgGetText(CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyRun.Get", Request), 'code'), 'jobQueueEntryId + code/last');
        Assert.IsTrue(Request.ReadFrom('{"code":"X356","waitSeconds":5}'), 'json');
        Assert.AreEqual('InvalidParameter', CopyLib.MsgGetText(CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyRun.Get", Request), 'code'), 'waitSeconds with code');
        Assert.IsTrue(Request.ReadFrom('{"jobQueueEntryId":"' + Format(CreateGuid(), 0, 4) + '","waitSeconds":61}'), 'json');
        Assert.AreEqual('InvalidParameter', CopyLib.MsgGetText(CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyRun.Get", Request), 'code'), 'waitSeconds 61');
        Assert.IsTrue(Request.ReadFrom('{"jobQueueEntryId":"' + Format(CreateGuid(), 0, 4) + '","maxWaitMinutes":0}'), 'json');
        Assert.AreEqual('InvalidParameter', CopyLib.MsgGetText(CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyRun.Get", Request), 'code'), 'maxWaitMinutes 0');
        Assert.IsTrue(Request.ReadFrom('{"jobQueueEntryId":"' + Format(CreateGuid(), 0, 4) + '"}'), 'json');
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyRun.Get", Request);
        Assert.AreEqual('RecordNotFound', CopyLib.MsgGetText(Response, 'code'), 'Unknown entry is NotFound');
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
        CopyLib.Exch354Setup(Mapping, EntryA, EntryB, 'X356-H', 'X356-I');
        Commit();
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", CopyLib.Exch354Request(Mapping, EntryA, -1, 0));
        Bound.Job356Set(true);
        BindSubscription(Bound);
        CopyLib.ChainPlaybook356(Mapping, EntryA, CopyLib.MsgGetInt(Response, 'version'), 1, 'Completed', InstanceId);
        UnbindSubscription(Bound);
        JobId := Bound.Job356Get();
        Bound.Job356WaitForSession();
        CopyLib.AssertChain356(InstanceId, JobId);
        CopyLib.AssertBranch356(InstanceId, 'Completed', false);
        PlaybookLib.Cleanup(Poll356Tok);
        CopyLib.Cleanup356(JobId);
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
        CopyLib.Exch354Setup(Mapping, EntryA, EntryB, 'X356-J', 'X356-K');
        Commit();
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", CopyLib.Exch354Request(Mapping, EntryA, -1, 0));
        Bound.Job356Set(false);
        BindSubscription(Bound);
        CopyLib.ChainPlaybook356(Mapping, EntryA, CopyLib.MsgGetInt(Response, 'version'), 1, 'Queued', InstanceId);
        UnbindSubscription(Bound);
        JobId := Bound.Job356Get();
        CopyLib.AssertChain356(InstanceId, JobId);
        CopyLib.AssertBranch356(InstanceId, 'Queued', true);
        PlaybookLib.Cleanup(Poll356Tok);
        CopyLib.Cleanup356(JobId);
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
        CopyLib.ExchCleanup();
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

    // #384 posting regressions extend this codeunit because every test codeunit ID is allocated.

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
        CopyLib.PostingSetup384(Header, Lines, true);
        CopyLib.PostingGroup384(Header, Lines, 'POST384');
        Bound.PostingConfigure384(Header.ID, 0);
        BindSubscription(Bound);
        PlaybookLib.RunPlaybook('BIFT-384', InstanceId);
        UnbindSubscription(Bound);
        Assert.IsFalse(Deletes.IsActive(), 'Registry cleared after group commit');
        Instance.Get(InstanceId);
        Assert.AreEqual(Instance.Status::Completed, Instance.Status, 'Posting group completes');
        Header.Get(Header.ID);
        Assert.AreNotEqual(0DT, Header."Last Copy Time", '#519: written after the group commit');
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
        CopyLib.PostingCleanup384();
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
        CopyLib.PostingSetup384(Header, Lines, true);
        CopyLib.PostingGroup384(Header, Lines, 'ZX-LEAK-VALIDATE384');
        PlaybookLib.RunPlaybook('BIFT-384', InstanceId);
        Instance.Get(InstanceId);
        Assert.AreEqual(Instance.Status::Failed, Instance.Status, 'Second Validate fails group');
        Header.Get(Header.ID);
        Assert.AreEqual(0DT, Header."Last Copy Time", '#519: not written after a rolled-back group');
        Assert.IsTrue(Target.IsEmpty(), 'Header target rolled back');
        Assert.IsTrue(TargetLine.IsEmpty(), 'Line target rolled back');
        Assert.IsTrue(Source.Get(1), 'Source header remains');
        Assert.IsTrue(SourceLine.Get(1), 'Source line remains');
        StepLog.SetRange("Instance ID", InstanceId);
        StepLog.SetRange("Step No.", 20);
        Assert.IsTrue(StepLog.FindFirst(), 'Failing member logged after rollback');
        Text := StepLog."Error Text";
        Assert.IsTrue(Text.Contains(Format("Copy Issue Code ori"::Validation)), 'Coded Validate issue: ' + Text);
        Assert.IsFalse(Text.Contains('ZX-LEAK'), 'No subscriber text or parameter value');
        CopyLib.PostingCleanup384();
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
        CopyLib.PostingSetup384(Mapping, Other, false);
        Target."No." := 1;
        Target.Value := 'old';
        Target.Insert(false);
        Commit();
        Request := CopyLib.PostingRequest384(Mapping, 'postingNo', 'POST384');
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Request);
        CopyLib.MsgAssertSuccess(Response);
        Target.Get(1);
        Assert.AreEqual('POST384', Target.Value, 'Existing target receives parameter');
        Assert.IsTrue(Target.Validated, 'Validate ran');
        Assert.AreEqual(1, Target."Modify Marker", 'Modify trigger ran');
        Assert.IsFalse(Source.Get(1), 'Direct atomic run deletes copied source');
        CopyLib.PostingCleanup384();
    end;

    /// <summary>AC4: same-transaction mutation and deletion are detected by SystemRowVersion/existence and roll back.</summary>
    [Test]
    procedure AC384_AC4_SourceChangedRollsBack()
    var
        Mode: Integer;
    begin
        for Mode := 1 to 2 do
            CopyLib.PostingSourceChanged384(Mode);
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
        CopyLib.PostingSetup384(Mapping, Other, false);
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
        Request := CopyLib.PostingRequest384(Mapping, 'postingNo', 'POST384');
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Request);
        CopyLib.MsgAssertRefused(Response, 'DeleteSourceNotAllowed');
        Mapping.Get(Mapping.ID);
        Mapping."Source Read Isolation" := Mapping."Source Read Isolation"::Default;
        Mapping.Modify(false);
        Commit();
        CopyLib.PostingCleanup384();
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
        CopyLib.PostingSetup384(Mapping, Other, false);
        Request := CopyLib.MsgConfirm(Mapping, 1);
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Request);
        CopyLib.MsgAssertRefused(Response, 'ParameterMissing');
        CopyLib.MsgAssertRefused(Response, 'postingNo');
        Request := CopyLib.PostingRequest384(Mapping, 'unused', 'ZX-SECRET384');
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Request);
        CopyLib.MsgAssertRefused(Response, 'ParameterUnknown');
        Parameters.Add('postingNo', 42);
        Request.Replace('parameters', Parameters);
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Request);
        CopyLib.MsgAssertRefused(Response, 'ParameterType');
        Clear(Parameters);
        Parameters.Add('postingNo', 'ZX-SECRET384');
        Parameters.Add('POSTINGNO', 'ZX-SECRET384');
        Request.Replace('parameters', Parameters);
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Request);
        CopyLib.MsgAssertRefused(Response, 'ParameterUnknown');
        Clear(Parameters);
        Nested.Add('value', 'ZX-SECRET384');
        Parameters.Add('postingNo', Nested);
        Request.Replace('parameters', Parameters);
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Request);
        CopyLib.MsgAssertRefused(Response, 'ParameterType');
        Assert.IsTrue(Target.IsEmpty(), 'No target writes from any invalid parameter');
        Request := CopyLib.PostingRequest384(Mapping, 'POSTINGNO', 'POST384');
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Request);
        CopyLib.MsgAssertSuccess(Response);
        Target.Get(1);
        Assert.AreEqual('POST384', Target.Value, 'Case-insensitive parameter');
        CopyLib.PostingCleanup384();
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
        CopyLib.PostingSetup384(Mapping, Other, false);
        Request := CopyLib.PostingRequest384(Mapping, 'postingNo', 'POST384');
        Request.Add('level', 'trial');
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", Request);
        CopyLib.MsgAssertSuccess(Response);
        Assert.IsTrue(Response.Get('wouldDelete', Value), 'wouldDelete exists');
        Assert.AreEqual(1, Value.AsValue().AsInteger(), 'Deletion count uses expectedCount scope');
        Assert.IsTrue(Source.Get(1), 'Preview preserves source');
        Assert.IsTrue(Target.IsEmpty(), 'Preview does not write');
        Request := CopyLib.MsgConfirm(Mapping, 1);
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", Request);
        CopyLib.MsgAssertRefused(Response, 'DeleteSourceNotAllowed');
        Request := CopyLib.PostingRequest384(Mapping, 'postingNo', 'POST384');
        Response := CopyLib.MsgDispatchOmit("Message Type ori"::"Orchestrator.CopyMapping.Run", Request);
        CopyLib.MsgAssertRefused(Response, 'DeleteSourceNotAllowed');
        CopyLib.PostingCleanup384();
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
        CopyLib.PostingSetup384(Mapping, Other, false);
        Levels.Add('schema');
        Levels.Add('simulate');
        Levels.Add('trial');
        CopyLib.CreateMapping(Mapping, Database::"Copy Marker Source ori", Database::"Copy Marker Target ori", 0, false);
        Mapping.Code := 'BIFT-384-U';
        Mapping.Atomic := true;
        Mapping."Delete Source After Copy" := true;
        Mapping.Modify(true);
        CopyLib.PostingParameterRule384(Mapping);
        Mapping.GetRecRefWithFilters(SourceRef);
        Assert.AreEqual(2, SourceRef.Count(), 'Unfiltered source is two rows');
        Setup.Get();
        PreviousLimit := Setup."Atomic Max Rows";
        Setup."Atomic Max Rows" := 1;
        Setup.Modify();
        Commit();
        foreach Level in Levels do begin
            Request := CopyLib.PostingRequest384(Mapping, 'postingNo', 'POST384');
            Request.Add('level', Level);
            Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", Request);
            CopyLib.MsgAssertRefused(Response, 'AtomicLimit');
        end;
        Setup."Atomic Max Rows" := PreviousLimit;
        Setup.Modify();
        Commit();
        Assert.IsTrue(Source.Get(1), 'Preview preserves source');
        Assert.IsTrue(Target.IsEmpty(), 'Preview does not write');
        CopyLib.PostingCleanup384();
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
        CopyLib.PostingTypedRule384(Mapping, 2, 'quantity', false);
        CopyLib.PostingTypedRule384(Mapping, 4, 'amount', false);
        CopyLib.PostingTypedRule384(Mapping, 5, 'date', false);
        CopyLib.PostingTypedRule384(Mapping, 8, 'enabled', false);
        CopyLib.PostingTypedRule384(Mapping, 11, 'description', false);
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
        CopyLib.PostingSetup384(Mapping, Other, false);
        Request := CopyLib.PostingRequest384(Mapping, 'postingNo', 'POST384');
        Request.Add('atomic', false);
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Request);
        CopyLib.MsgAssertRefused(Response, 'DeleteSourceNotAllowed');
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", Request);
        CopyLib.MsgAssertRefused(Response, 'DeleteSourceNotAllowed');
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
        CopyLib.PostingCleanup384();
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
        CopyLib.PostingSetup384(Mapping, Other, false);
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
        CopyLib.PostingCleanup384();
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
        CopyLib.PostingSetup384(Mapping, Lines, true);
        CopyLib.PostingGroup384(Mapping, Lines, 'POST384');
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
        CopyLib.PostingCleanup384();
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
        CopyLib.PostingSetup384(Mapping, Other, false);
        Mapping."Source Table View" := '';
        Clear(Mapping."Source Table Filter");
        Mapping.Modify(true);
        // Only row 1 is in the initial source; the subscriber later adds row 100.
        Source.Get(99);
        Source.Delete(false);
        Commit();
        Request := CopyLib.PostingRequest384(Mapping, 'postingNo', 'POST384');
        Bound.PostingConfigure384(Mapping.ID, 3);
        BindSubscription(Bound);
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Request);
        UnbindSubscription(Bound);
        CopyLib.MsgAssertSuccess(Response);
        Assert.IsTrue(Source.Get(100), 'Late row remains');
        Assert.IsFalse(Target.Get(100), 'Late row was not copied');
        Assert.IsFalse(Source.Get(1), 'Copied row was deleted');
        CopyLib.PostingCleanup384();
    end;

    /// <summary>AC2/AC4: deferred delete trigger failure or an earlier source changed by a later member rolls the group back and logs the owning member.</summary>
    [Test]
    procedure AC384_AC2_DeferredDeletionFailureRollsBack()
    var
        Mode: Integer;
    begin
        for Mode := 4 to 5 do
            CopyLib.PostingDeferredFailure384(Mode);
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
        CopyLib.PostingSetup384(Header, Lines, true);
        CopyLib.PostingGroup384(Header, Lines, '@10.runId');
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
        CopyLib.PostingCleanup384();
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
        CopyLib.PostingSetup384(Mapping, Other, false);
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
        Request := CopyLib.MsgConfirm(Mapping, 1);
        Request.Add('parameters', Values);
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Request);
        CopyLib.MsgAssertSuccess(Response);
        Target.Get(1);
        Assert.AreEqual('mapped', Target.Value, 'Numeric scalar follows the normal ValueMap path');
        CopyLib.PostingCleanup384();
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
        CopyLib.PostingSetup384(Mapping, Other, false);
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
        CopyLib.PostingCleanup384();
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
        CopyLib.PostingSetup384(Mapping, Other, false);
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
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLib.PostingRequest384(Mapping, 'postingNo', 'POST384'));
        CopyLib.MsgAssertRefused(Response, 'DeleteSourceNotAllowed');
        Assert.IsTrue(Target.IsEmpty(), 'Raw stored bypass refused before target writes');
        Mapping.Get(Mapping.ID);
        Mapping."Validate Fields" := true;
        Mapping.Modify(false);
        Commit();
        CopyLib.PostingCleanup384();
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
        CopyLib.PostingSetup384(Mapping, Other, false);
        Target."No." := 1;
        Target.Value := 'POST384';
        Target.Insert(false);
        Commit();
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLib.PostingRequest384(Mapping, 'postingNo', 'POST384'));
        CopyLib.MsgAssertSuccess(Response);
        Target.Get(1);
        Assert.IsTrue(Target.Validated, 'Validate side effect is persisted even when the mapped value matched');
        Assert.AreEqual(1, Target."Modify Marker", 'Posting always runs the existing target modify trigger');
        CopyLib.PostingCleanup384();
    end;

    /// <summary>
    /// #405 AC3 (reviews 7922925943, 7924062618): a per-file commit group of the import stand-in (30), Purchase.Document.Create (35) and the
    /// ModifyOnly Copy Run (40) bound to @30.entryNo and the created invoice number, with the entry cleanup member (45), commits as one unit: the playbook completes and the
    /// created invoice carries the vendor from 35 and the value copied by 40.
    /// </summary>
    [Test]
    procedure AC405_AC3_GroupCommitsPurchaseCreateAndCopy()
    var
        PurchaseHeader: Record "Purchase Header";
        Instance: Record "Playbook Instance ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        DataExch: Record "Data Exch.";
        Mapping: Record "Copy Table Mapping ori";
        InstanceId: Guid;
        VendorNo: Code[20];
    begin
        VendorNo := CopyLib.Group405(Mapping, '');
        PurchaseHeader.SetRange("Document Type", PurchaseHeader."Document Type"::Invoice);
        PurchaseHeader.SetFilter("No.", 'B405-*');
        Assert.IsTrue(PurchaseHeader.IsEmpty(), 'No invoice from the series before the run');

        PlaybookLib.RunPlaybook(Group405Tok, InstanceId);
        Instance.Get(InstanceId);
        Assert.AreEqual(Instance.Status::Completed, Instance.Status, 'The group commits. ' + CopyLib.StepErrors405(InstanceId));
        Assert.AreEqual(1, PurchaseHeader.Count(), 'Purchase.Document.Create committed one invoice');
        PurchaseHeader.FindFirst();
        Assert.AreEqual('B405-S-0001', PurchaseHeader."No.", 'Number from the non-manual series');
        Assert.AreEqual(Series405Tok, PurchaseHeader."No. Series", 'Series kept: the stored key is not re-entered as a manual number');
        Assert.AreEqual(VendorNo, PurchaseHeader."Buy-from Vendor No.", 'Vendor from Purchase.Document.Create');
        Assert.AreEqual('V3', PurchaseHeader."Your Reference", 'Copy Run modified the created invoice from the import entry');
        CopyRun.SetRange("Mapping ID", Mapping.ID);
        Assert.AreEqual(1, CopyRun.Count(), 'One run row');
        CopyRun.FindFirst();
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Run Completed');
        DataExch.SetRange("Data Exch. Def Code", 'T353X405G');
        Assert.AreEqual(1, DataExch.Count(), 'The import entry is committed with the group');
        CopyLib.AssertMarkers405('CG405I0|CG405D0|CG405B0');
        CopyLib.Cleanup405();
    end;

    /// <summary>
    /// #405 AC3 (reviews 7922925943, 7924062618): the same group with a write failure in its last member rolls back the invoice created by
    /// Purchase.Document.Create, the Copy Run write, its run row and the import entry; the playbook fails and a committed invoice outside the group is unchanged.
    /// </summary>
    [Test]
    procedure AC405_AC3_GroupWriteFailureRollsBackPurchaseCreate()
    var
        PurchaseHeader: Record "Purchase Header";
        Outside: Record "Purchase Header";
        Instance: Record "Playbook Instance ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        DataExch: Record "Data Exch.";
        Mapping: Record "Copy Table Mapping ori";
        InstanceId: Guid;
        OutsideNo: Code[20];
        OutsideModified: DateTime;
    begin
        CopyLib.Group405(Mapping, '0');
        OutsideNo := CopyLib.CreateInvoice405();
        Outside.Get(Outside."Document Type"::Invoice, OutsideNo);
        OutsideModified := Outside.SystemModifiedAt;

        PlaybookLib.RunPlaybook(Group405Tok, InstanceId);
        Instance.Get(InstanceId);
        Assert.AreEqual(Instance.Status::Failed, Instance.Status, 'The playbook fails');
        PurchaseHeader.SetRange("Document Type", PurchaseHeader."Document Type"::Invoice);
        PurchaseHeader.SetFilter("No.", 'B405-*');
        Assert.AreEqual(1, PurchaseHeader.Count(), 'Only the outside invoice remains: the group invoice is rolled back');
        Outside.Get(Outside."Document Type"::Invoice, OutsideNo);
        Assert.AreEqual('', Outside."Your Reference", 'Outside invoice not modified');
        Assert.AreEqual(OutsideModified, Outside.SystemModifiedAt, 'Outside invoice unchanged');
        CopyRun.SetRange("Mapping ID", Mapping.ID);
        Assert.IsTrue(CopyRun.IsEmpty(), 'No run row');
        DataExch.SetRange("Data Exch. Def Code", 'T353X405G');
        Assert.IsTrue(DataExch.IsEmpty(), 'The import entry is gone');
        CopyLib.AssertMarkers405('');
        CopyLib.Cleanup405();
    end;

    [Test]
    procedure AC501_BlockedVendorNamesPurchaseHeaderField()
    begin
        BlockedVendor501(1033);
        BlockedVendor501(1039);
    end;

    [Test]
    procedure AC501_BlockedCustomerNamesSalesHeaderField()
    begin
        BlockedCustomer501(1033);
        BlockedCustomer501(1039);
    end;

    [Test]
    procedure AC501_UnknownItemNamesPurchaseLineField()
    begin
        UnknownItem501(1033);
        UnknownItem501(1039);
    end;

    [Test]
    procedure AC501_MissingValueMapEntryNamesField()
    begin
        MissingGln501(1033);
        MissingGln501(1039);
    end;

    [Test]
    procedure AC501_WriteFailureNamesMappingTableAndField()
    begin
        WriteFailure501(1033);
        WriteFailure501(1039);
    end;

    /// <summary>A failed group outside the run status does not decide which member a later failed group names: the answer is that group's own failing member and its reason.</summary>
    [Test]
    procedure AC501_ExcludedGroupBeforeFailedGroupNamesFailingMember()
    begin
        ExcludedGroup501(1033);
        ExcludedGroup501(1039);
    end;

    /// <summary>A run that waits for a confirmation after a failed group, and is continued from its saved state, still names the member that failed.</summary>
    [Test]
    procedure AC501_ConfirmedRunNamesFailingMember()
    begin
        ConfirmedGroup501(1033);
        ConfirmedGroup501(1039);
    end;

    [Test]
    procedure AC501_CompletedRunHasNoStepErrorFields()
    var
        Response: JsonObject;
    begin
        PlaybookLib.CreatePlaybook(Playbook501Tok);
        Commit();
        Response := RunMessage501(1033);
        Assert.AreEqual('Completed', TextOf501(Response, 'playbookStatus'), 'Completed run');
        Assert.IsFalse(Response.Contains('failedStepNo'), 'No failed step on a completed run');
        Assert.IsFalse(Response.Contains('error'), 'No error on a completed run');
        PlaybookLib.Cleanup(Playbook501Tok);
    end;

    local procedure BlockedVendor501(LanguageId: Integer)
    var
        Mapping: Record "Copy Table Mapping ori";
        PurchaseHeader: Record "Purchase Header";
        Vendor: Record Vendor;
        InvoiceNo: Code[20];
    begin
        Init501();
        InvoiceNo := CopyLib.CreateInvoice405();
        if Vendor.Get(Vendor501Tok) then
            Vendor.Delete();
        Vendor.Init();
        Vendor."No." := Vendor501Tok;
        Vendor.Blocked := Vendor.Blocked::All;
        Vendor.Insert();
        NewMapping501(Mapping, Database::"Purchase Header");
        Constant501(Mapping, 1, 'Invoice');
        Constant501(Mapping, 3, InvoiceNo);
        CopyLib.ExchRule(Mapping, 1, 2, 0, '', '');

        Language501(LanguageId);
        PurchaseHeader."Document Type" := PurchaseHeader."Document Type"::Invoice;
        AssertFailure501(LanguageId, PurchaseHeader.TableCaption(), PurchaseHeader.FieldCaption("Buy-from Vendor No."), 2, Vendor501Tok);

        PurchaseHeader.Get(PurchaseHeader."Document Type"::Invoice, InvoiceNo);
        PurchaseHeader.Delete();
        if Vendor.Get(Vendor501Tok) then
            Vendor.Delete();
        Cleanup501();
    end;

    local procedure BlockedCustomer501(LanguageId: Integer)
    var
        Mapping: Record "Copy Table Mapping ori";
        SalesHeader: Record "Sales Header";
        Customer: Record Customer;
    begin
        Init501();
        if Customer.Get(Customer501Tok) then
            Customer.Delete();
        Customer.Init();
        Customer."No." := Customer501Tok;
        Customer.Blocked := Customer.Blocked::All;
        Customer.Insert();
        if SalesHeader.Get(SalesHeader."Document Type"::Invoice, 'BIFT501-S') then
            SalesHeader.Delete();
        SalesHeader.Init();
        SalesHeader."Document Type" := SalesHeader."Document Type"::Invoice;
        SalesHeader."No." := 'BIFT501-S';
        SalesHeader.Insert();
        NewMapping501(Mapping, Database::"Sales Header");
        Constant501(Mapping, 1, 'Invoice');
        Constant501(Mapping, 3, 'BIFT501-S');
        CopyLib.ExchRule(Mapping, 1, 2, 0, '', '');

        Language501(LanguageId);
        AssertFailure501(LanguageId, SalesHeader.TableCaption(), SalesHeader.FieldCaption("Sell-to Customer No."), 2, Customer501Tok);

        SalesHeader.Delete();
        if Customer.Get(Customer501Tok) then
            Customer.Delete();
        Cleanup501();
    end;

    local procedure UnknownItem501(LanguageId: Integer)
    var
        Mapping: Record "Copy Table Mapping ori";
        PurchaseLine: Record "Purchase Line";
        PurchaseHeader: Record "Purchase Header";
        InvoiceNo: Code[20];
    begin
        Init501();
        InvoiceNo := CopyLib.CreateInvoice405();
        NewMapping501(Mapping, Database::"Purchase Line");
        Constant501(Mapping, 1, 'Invoice');
        Constant501(Mapping, 3, InvoiceNo);
        Constant501(Mapping, 4, '10000');
        Constant501(Mapping, 5, 'Item');
        CopyLib.ExchRule(Mapping, 1, 6, 0, '', '');

        Language501(LanguageId);
        AssertFailure501(LanguageId, PurchaseLine.TableCaption(), PurchaseLine.FieldCaption("No."), 6, UnknownItem501Tok);

        PurchaseHeader.Get(PurchaseHeader."Document Type"::Invoice, InvoiceNo);
        PurchaseHeader.Delete();
        Cleanup501();
    end;

    local procedure MissingGln501(LanguageId: Integer)
    var
        Mapping: Record "Copy Table Mapping ori";
        ValueMap: Record "Copy Value Map ori";
        Rule: Record "Copy Field Rule ori";
        PurchaseHeader: Record "Purchase Header";
    begin
        Init501();
        NewMapping501(Mapping, Database::"Purchase Header");
        ValueMap."Mapping ID" := Mapping.ID;
        ValueMap.Code := 'BIFT-501';
        ValueMap."Default Behaviour" := ValueMap."Default Behaviour"::Fail;
        ValueMap.Insert(true);
        Constant501(Mapping, 1, 'Invoice');
        Constant501(Mapping, 3, 'BIFT501-P');
        CopyLib.ExchRule(Mapping, 1, 2, 0, '', '');
        Rule.Get(Mapping.ID, 2);
        Rule.Transform := Rule.Transform::ValueMap;
        Rule."Value Map Code" := ValueMap.Code;
        Rule.Modify(true);

        Language501(LanguageId);
        AssertFailure501(LanguageId, PurchaseHeader.TableCaption(), PurchaseHeader.FieldCaption("Buy-from Vendor No."), 2, UnknownGln501Tok);
        Cleanup501();
    end;

    local procedure WriteFailure501(LanguageId: Integer)
    var
        Header: Record "Copy Table Mapping ori";
        Lines: Record "Copy Table Mapping ori";
        TargetLine: Record "Copy Marker Line Target ori";
        SourceLine: Record "Copy Marker Line Source ori";
        StepLog: Record "Playbook Step Log ori";
        Response: JsonObject;
        ErrorText: Text;
    begin
        CopyLib.PostingSetup384(Header, Lines, true);
        CopyLib.PostingGroup384(Header, Lines, 'ZX-LEAK-VALIDATE384');
        Language501(LanguageId);
        Response := RunMessage501(LanguageId, 'BIFT-384');
        Language501(LanguageId);
        StepLog.SetRange("Instance ID", InstanceOf501(Response));
        StepLog.SetRange("Step No.", 20);
        Assert.IsTrue(StepLog.FindFirst(), 'Failed member logged');
        ErrorText := StepLog."Error Text";
        Assert.IsTrue(ErrorText.Contains('BIFT-384-L'), 'Mapping code: ' + ErrorText);
        Assert.IsTrue(ErrorText.Contains(TargetLine.TableCaption()), 'Target table: ' + ErrorText);
        Assert.IsTrue(ErrorText.Contains(TargetLine.FieldCaption(Value) + ' ('), 'Target field: ' + ErrorText);
        Assert.IsTrue(ErrorText.Contains('Business Central'), 'Says where the reason is: ' + ErrorText);
        Assert.IsFalse(ErrorText.Contains('ZX-LEAK'), 'No value from the row');
        Assert.AreEqual('Failed', TextOf501(Response, 'playbookStatus'), 'Failed run');
        Assert.AreEqual('20', TextOf501(Response, 'failedStepNo'), 'Failed step number is the member that failed');
        Assert.IsTrue(TextOf501(Response, 'error').Contains(ErrorText), 'The answer carries the step error');
        Assert.IsFalse(Response.Contains('authoredStop'), 'Not an authored stop');
        Assert.IsTrue(SourceLine.Get(1), 'Source remains');
        CopyLib.PostingCleanup384();
    end;

    local procedure ExcludedGroup501(LanguageId: Integer)
    var
        Step: Record "Playbook Step ori";
        StepLog: Record "Playbook Step Log ori";
        GroupFixture: Codeunit "Effect Contract Fixture ori";
        Response: JsonObject;
        ErrorText: Text;
        InstanceId: Guid;
        StepNo: Integer;
    begin
        Cleanup501();
        GroupFixture.SetCommitGroupWrite(false);
        PlaybookLib.CreatePlaybook(Playbook501Tok);
        // Groups 10-20 and 30-40: the last member of each fails and rolls the first one back.
        for StepNo := 1 to 4 do
            PlaybookLib.AddStep(Playbook501Tok, StepNo * 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.CommitGroupWrite",
                StrSubstNo(GroupWrite501Tok, StepNo, StepNo mod 2), 0, '', 0);
        for StepNo := 1 to 4 do begin
            Step.Get(Playbook501Tok, StepNo * 10);
            Step."Exclude From Run Status" := StepNo <= 2;
            if StepNo mod 2 = 1 then begin
                Step."Commit After Step" := false;
                Step."Next Step No. (Success)" := 0;
                Step."Next Step No. (Failure)" := 0;
            end;
            Step.Modify();
        end;

        Response := RunMessage501(LanguageId);

        InstanceId := InstanceOf501(Response);
        StepLog.Get(InstanceId, 20, 0);
        Assert.AreEqual(StepLog.Status::Failed, StepLog.Status, 'The excluded group failed');
        StepLog.Get(InstanceId, 30, 0);
        Assert.AreEqual(StepLog.Status::Cancelled, StepLog.Status, 'Member 30 was rolled back');
        StepLog.Get(InstanceId, 40, 0);
        Assert.AreEqual(StepLog.Status::Failed, StepLog.Status, 'Member 40 failed');
        Assert.AreNotEqual('', StepLog."Error Text", 'Member 40 has a reason');
        ErrorText := TextOf501(Response, 'error');
        Assert.AreEqual('Failed', TextOf501(Response, 'playbookStatus'), 'Failed run: ' + ErrorText);
        Assert.AreEqual('40', TextOf501(Response, 'failedStepNo'), 'The member that failed, not the one that was rolled back: ' + ErrorText);
        Assert.IsTrue(ErrorText.Contains('40') and ErrorText.Contains(StepLog."Error Text"), 'The run error names member 40 with its reason: ' + ErrorText);
        Cleanup501();
    end;

    local procedure ConfirmedGroup501(LanguageId: Integer)
    var
        Step: Record "Playbook Step ori";
        StepLog: Record "Playbook Step Log ori";
        TempArgument: Record "Message Argument ori" temporary;
        Helper: Codeunit "Orch Dispatch Helper ori";
        GroupFixture: Codeunit "Effect Contract Fixture ori";
        Request: JsonObject;
        Response: JsonObject;
        ErrorText: Text;
        StepNo: Integer;
    begin
        Cleanup501();
        GroupFixture.SetCommitGroupWrite(false);
        PlaybookLib.CreatePlaybook(Playbook501Tok);
        for StepNo := 1 to 2 do
            PlaybookLib.AddStep(Playbook501Tok, StepNo * 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.CommitGroupWrite",
                StrSubstNo(GroupWrite501Tok, StepNo, StepNo mod 2), 0, '', 0);
        Step.Get(Playbook501Tok, 10);
        Step."Commit After Step" := false;
        Step."Next Step No. (Success)" := 0;
        Step."Next Step No. (Failure)" := 0;
        Step.Modify();
        Step.Get(Playbook501Tok, 20);
        Step."Next Step No. (Success)" := 30;
        Step."Next Step No. (Failure)" := 30;
        Step.Modify();
        Step.Init();
        Step."Playbook Code" := Playbook501Tok;
        Step."Step No." := 30;
        Step."Step Kind" := Step."Step Kind"::WaitForConfirmation;
        Step."Confirmation Title" := 'Confirm 501';
        Step."Confirmation Text" := 'Continue after the failed group';
        Step."Next Step No. (Success)" := 0;
        Step."Next Step No. (Failure)" := 0;
        Step.Insert();

        Response := RunMessage501(LanguageId);
        Assert.AreEqual('Waiting for Confirmation', TextOf501(Response, 'playbookStatus'), 'The run waits after the failed group');
        Assert.IsFalse(Response.Contains('failedStepNo'), 'A run that waits has not failed yet');

        Request.Add('instanceId', TextOf501(Response, 'instanceId'));
        Request.Add('decision', 'confirm');
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
        Commit();
        Helper.ExecuteInLanguage("Message Type ori"::"Orchestrator.Playbook.Resume", TempArgument, LanguageId);

        StepLog.Get(InstanceOf501(Response), 20, 0);
        Assert.AreNotEqual('', StepLog."Error Text", 'Member 20 has a reason');
        Response := TempArgument.GetResponseJson();
        ErrorText := TextOf501(Response, 'error');
        Assert.AreEqual('Failed', TextOf501(Response, 'playbookStatus'), 'The continued run failed: ' + ErrorText);
        Assert.IsTrue(ErrorText.Contains('20') and ErrorText.Contains(StepLog."Error Text"), 'The run error names member 20 with its reason: ' + ErrorText);
        Cleanup501();
    end;

    local procedure AssertFailure501(LanguageId: Integer; TableCaption: Text; FieldCaption: Text; FieldNo: Integer; RowValue: Text)
    var
        Response: JsonObject;
        ErrorText: Text;
    begin
        Commit();
        Response := RunMessage501(LanguageId);
        ErrorText := TextOf501(Response, 'error');
        Assert.AreEqual('Success', TextOf501(Response, 'status'), 'The call succeeds: ' + ErrorText);
        Assert.AreEqual('Failed', TextOf501(Response, 'playbookStatus'), 'Failed run: ' + ErrorText);
        Assert.AreEqual('20', TextOf501(Response, 'failedStepNo'), 'Failed step number is the copy, not the rolled back import');
        Assert.IsTrue(ErrorText.Contains(Mapping501Tok), 'Mapping code: ' + ErrorText);
        Assert.IsTrue(ErrorText.Contains(TableCaption + ', ' + FieldCaption), 'Target table and field: ' + ErrorText);
        Assert.IsTrue(ErrorText.Contains(Format(FieldNo) + ')'), 'Field number: ' + ErrorText);
        Assert.IsTrue(ErrorText.Contains('Buyer 501'), 'Source column name: ' + ErrorText);
        Assert.IsTrue(ErrorText.Contains('Business Central'), 'Says where the reason is: ' + ErrorText);
        Assert.IsFalse(ErrorText.Contains(RowValue), 'No value from the row: ' + ErrorText);
        Assert.IsFalse(ErrorText.Contains('X361-'), 'No value from any row: ' + ErrorText);
    end;

    local procedure Init501()
    var
        ColumnDef: Record "Data Exch. Column Def";
    begin
        Cleanup501();
        CopyLib.ExchCreateDef(Def501Tok, false, 'LINE', 2);
        ColumnDef.Get(Def501Tok, 'LINE', 1);
        ColumnDef.Name := 'Buyer 501';
        ColumnDef.Modify();
    end;

    /// <summary>Creates the mapping and a commit group playbook: the import fixture (three lines X361-1 to X361-3), then the copy.</summary>
    local procedure NewMapping501(var Mapping: Record "Copy Table Mapping ori"; DestinationTableNo: Integer)
    var
        Step: Record "Playbook Step ori";
        GroupFixture: Codeunit "Effect Contract Fixture ori";
        Members: List of [Integer];
        StepNo: Integer;
    begin
        Members.Add(10);
        Members.Add(20);
        CopyLib.ExchMapping(Mapping, Mapping501Tok, Def501Tok, 'LINE');
        Mapping.Validate("Destination Table ID", DestinationTableNo);
        Mapping."Match Strategy" := Mapping."Match Strategy"::PrimaryKey;
        Mapping."Match Fields" := '';
        Mapping."Validate Fields" := true;
        Mapping."Run Insert Trigger" := true;
        Mapping."Run Modify Trigger" := true;
        Mapping.Atomic := true;
        Mapping.Modify(true);
        GroupFixture.SetCommitGroupWrite(false);
        PlaybookLib.CreatePlaybook(Playbook501Tok);
        PlaybookLib.AddStep(Playbook501Tok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"DataExchange.Import.Test", '{"mode":"write","source":"CG501I","item":"0","exchDef":"T353X501"}', 0, '', 0);
        PlaybookLib.AddStep(Playbook501Tok, 20, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.CopyMapping.Run", '{"code":"T501","sourceFilter":{"dataExchEntryNo":"@10.entryNo"}}', 0, '', 0);
        PlaybookLib.AddStep(Playbook501Tok, 30, "Playbook Step Type ori"::Action, "Message Type ori"::"DataExchange.Entry.Delete.Test", '{"mode":"write","source":"CG501D","item":"0","entryNo":"@10.entryNo"}', 0, '', 0);
        foreach StepNo in Members do begin
            Step.Get(Playbook501Tok, StepNo);
            Step."Commit After Step" := false;
            Step."Next Step No. (Success)" := 0;
            Step."Next Step No. (Failure)" := 0;
            if StepNo = 10 then
                Step."Result Log Paths" := 'entryNo';
            Step.Modify();
        end;
    end;

    local procedure Constant501(Mapping: Record "Copy Table Mapping ori"; FieldNo: Integer; Value: Text)
    var
        Rule: Record "Copy Field Rule ori";
    begin
        Rule."Mapping ID" := Mapping.ID;
        Rule."Destination Field ID" := FieldNo;
        Rule.Transform := Rule.Transform::Constant;
        Rule."Argument 1" := CopyStr(Value, 1, MaxStrLen(Rule."Argument 1"));
        Rule."Sequence No." := 1;
        Rule.Insert(true);
    end;

    local procedure Cleanup501()
    var
        Marker: Record "Test Run Marker";
        GroupFixture: Codeunit "Effect Contract Fixture ori";
    begin
        PlaybookLib.Cleanup(Playbook501Tok);
        GroupFixture.Configure('', false);
        Marker.SetFilter(Source, 'CG501*');
        Marker.DeleteAll();
        CopyLib.ExchCleanup();
        Commit();
    end;

    local procedure RunMessage501(LanguageId: Integer): JsonObject
    begin
        exit(RunMessage501(LanguageId, Playbook501Tok));
    end;

    local procedure RunMessage501(LanguageId: Integer; PlaybookCode: Text): JsonObject
    var
        TempArgument: Record "Message Argument ori" temporary;
        Helper: Codeunit "Orch Dispatch Helper ori";
        Request: JsonObject;
    begin
        Request.Add('playbookCode', PlaybookCode);
        Request.Add('ignoreWarnings', true);
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
        Commit();
        Helper.ExecuteInLanguage("Message Type ori"::"Orchestrator.Playbook.Run", TempArgument, LanguageId);
        exit(TempArgument.GetResponseJson());
    end;

    local procedure Language501(LanguageId: Integer)
    begin
        GlobalLanguage(LanguageId);
    end;

    local procedure TextOf501(Response: JsonObject; Name: Text): Text
    var
        Token: JsonToken;
    begin
        if not Response.Get(Name, Token) then
            exit('');
        exit(Token.AsValue().AsText());
    end;

    local procedure InstanceOf501(Response: JsonObject) InstanceId: Guid
    begin
        Evaluate(InstanceId, TextOf501(Response, 'instanceId'));
    end;

    // ---- #612: a playbook run that a lock ended says whether it can be started again ----------

    /// <summary>AC1, AC2, AC4, AC7: the lock rolls back a group whose members stay inside Business Central.</summary>
    [Test]
    procedure Lock612_GroupWithNothingSaved_CanStartAgain()
    begin
        Init612();
        AddStep612(Lock612Tok, 10, "Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLine612(1), false);
        AddStep612(Lock612Tok, 20, "Message Type ori"::"Orchestrator.CopyMapping.Run", CopyTarget612(), true);
        AssertLocked612(20, Restart612EnTxt, 1033);
        AssertLocked612(20, Restart612IsTxt, 1039);
        AssertFirstMemberWrote612();
        Assert.AreEqual(0, CopiedLines612(), 'The group saved nothing');
        Assert.AreEqual(4, StepRows612(), 'Each member ran once per run; nothing is repeated');
        Cleanup612();
    end;

    /// <summary>AC2: the same rolled back group gives the careful text only because its last member reaches outside.</summary>
    [Test]
    procedure Lock612_GroupWithOutsideMember_Careful()
    var
        Fixture: Codeunit "Effect Contract Fixture ori";
    begin
        Init612();
        Fixture.SetCommitGroupWrite(false);
        AddStep612(Lock612Tok, 10, "Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLine612(1), false);
        AddStep612(Lock612Tok, 20, "Message Type ori"::"Storage.Test.External", RawLock612Tok, true);
        AssertLocked612(20, StrSubstNo(Check612EnTxt, 10), 1033);
        AssertLocked612(20, StrSubstNo(Check612IsTxt, 10), 1039);
        AssertFirstMemberWrote612();
        Assert.AreEqual(0, CopiedLines612(), 'The copy is rolled back with the group');
        Assert.AreEqual(0, Markers612(), 'The outside member is rolled back with the group');
        Cleanup612();
    end;

    /// <summary>AC2, AC7: an earlier group was saved.</summary>
    [Test]
    procedure Lock612_AfterSavedGroup_Careful()
    begin
        Init612();
        AddStep612(Lock612Tok, 10, "Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLine612(1), false);
        AddStep612(Lock612Tok, 20, "Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLine612(2), true);
        AddStep612(Lock612Tok, 30, "Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLine612(3), false);
        AddStep612(Lock612Tok, 40, "Message Type ori"::"Orchestrator.CopyMapping.Run", CopyTarget612(), true);
        AssertLocked612(40, StrSubstNo(Check612EnTxt, 30), 1033);
        Assert.AreEqual(2, CopiedLines612(), 'Both members of the first group stay saved, the second group does not');
        AssertLocked612(40, StrSubstNo(Check612IsTxt, 30), 1039);
        Cleanup612();
    end;

    /// <summary>AC2, AC7: a step that reaches outside ran before the lock.</summary>
    [Test]
    procedure Lock612_AfterOutsideStep_Careful()
    var
        Fixture: Codeunit "Effect Contract Fixture ori";
    begin
        Init612();
        Fixture.SetCommitGroupWrite(false);
        AddStep612(Lock612Tok, 10, "Message Type ori"::"Storage.Test.External", Outside612Tok, true);
        AddStep612(Lock612Tok, 20, "Message Type ori"::"Data.Records.Set", Update612(1), true);
        AssertLocked612(20, StrSubstNo(Check612EnTxt, 20), 1033);
        AssertLocked612(20, StrSubstNo(Check612IsTxt, 20), 1039);
        Cleanup612();
    end;

    /// <summary>AC2: a single Data.Records.Set that answers the lock itself saved nothing.</summary>
    [Test]
    procedure Lock612_SingleRecordsSet_CanStartAgain()
    begin
        Init612();
        AddStep612(Lock612Tok, 10, "Message Type ori"::"Data.Records.Set", Update612(1), true);
        AssertLocked612(10, Restart612EnTxt, 1033);
        AssertLocked612(10, Restart612IsTxt, 1039);
        Cleanup612();
    end;

    /// <summary>AC3: a lock that the platform raises in a single writing step proves no rollback.</summary>
    [Test]
    procedure Lock612_SingleWriteRawLock_Careful()
    var
        Fixture: Codeunit "Effect Contract Fixture ori";
    begin
        Init612();
        Fixture.SetCommitGroupWrite(false);
        AddStep612(Lock612Tok, 10, "Message Type ori"::"Test.Orchestrator.CommitGroupWrite", RawLock612Tok, true);
        AssertLocked612(10, StrSubstNo(Check612EnTxt, 10), 1033);
        AssertLocked612(10, StrSubstNo(Check612IsTxt, 10), 1039);
        Cleanup612();
    end;

    /// <summary>AC2: a repeating step names the step and says that some items may be done.</summary>
    [Test]
    procedure Lock612_ForEach_SaysSomeItemsMayBeDone()
    var
        Fixture: Codeunit "Effect Contract Fixture ori";
    begin
        Init612();
        Fixture.SetCommitGroupWrite(false);
        AddStep612(Lock612Tok, 10, "Message Type ori"::"Test.Orchestrator.CommitGroupWrite", List612Tok, true);
        PlaybookLib.AddStep(Lock612Tok, 20, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Records.Set", Update612(1), 10, 'items', 0);
        PlaybookLib.AddStatusSuccessCondition(Lock612Tok, 20);
        AssertLocked612(20, StrSubstNo(Items612EnTxt, 20), 1033);
        AssertLocked612(20, StrSubstNo(Items612IsTxt, 20), 1039);
        Cleanup612();
    end;

    /// <summary>Clarification 7: a lock in a called playbook gives the calling run the lock code and the careful text.</summary>
    [Test]
    procedure Lock612_CalledPlaybook_Careful()
    begin
        Init612();
        PlaybookLib.CreatePlaybook(Child612Tok);
        AddStep612(Child612Tok, 10, "Message Type ori"::"Data.Records.Set", Update612(1), true);
        AddStep612(Lock612Tok, 10, "Message Type ori"::"Orchestrator.Playbook.Run", StrSubstNo(Call612Tok, Child612Tok), true);
        AssertLocked612(10, StrSubstNo(Check612EnTxt, 10), 1033);
        AssertLocked612(10, StrSubstNo(Check612IsTxt, 10), 1039);
        Cleanup612();
    end;

    /// <summary>AC5, AC7: a failure that is not a lock answers without the new fields.</summary>
    [Test]
    procedure Lock612_OrdinaryError_NoNewFields()
    var
        Fixture: Codeunit "Effect Contract Fixture ori";
        Response: JsonObject;
        LanguageId: Integer;
    begin
        Init612();
        Fixture.SetCommitGroupWrite(false);
        AddStep612(Lock612Tok, 10, "Message Type ori"::"Test.Orchestrator.CommitGroupWrite", Fail612Tok, true);
        foreach LanguageId in Languages612() do begin
            Response := Run612(LanguageId);
            Assert.AreEqual('Failed', TextOf501(Response, 'playbookStatus'), 'playbookStatus');
            Assert.AreEqual('10', TextOf501(Response, 'failedStepNo'), 'failedStepNo');
            Assert.IsFalse(Response.Contains('errorCode'), 'errorCode');
            Assert.IsFalse(Response.Contains('nextStep'), 'nextStep');
        end;
        Cleanup612();
    end;

    /// <summary>AC1: the lock answer of a restricted user carries the same fields.</summary>
    [Test]
    procedure Lock612_RestrictedPermissions_CanStartAgain()
    var
        NoMapping: Record "Copy Table Mapping ori";
        Lower: Codeunit "Library - Lower Permissions";
        Holder: Codeunit "Ok Sample";
        Response: JsonObject;
        ResponseText: Text;
    begin
        Init612();
        AddStep612(Lock612Tok, 10, "Message Type ori"::"Data.Records.Set", Update612(1), true);
        Holder.StartHolder(NoMapping, 'TARGET', 60);
        Lower.SetExactPermissionSet('BIFROST Full ori');
        Lower.AddPermissionSet('BIFROST API ori');
        Lower.AddPermissionSet('BIFROST Orchestr ori');
        Lower.AddPermissionSet('Orch T Lock612 ori');
        Database.LockTimeoutDuration(1);
        Response := Run612(1033);
        Lower.SetOutsideO365Scope();
        Holder.StopHolder(NoMapping.ID);
        Response.WriteTo(ResponseText);
        Assert.AreEqual('RecordLocked', TextOf501(Response, 'errorCode'), ResponseText);
        Assert.AreEqual(Restart612EnTxt, TextOf501(Response, 'nextStep'), 'nextStep');
        Cleanup612();
    end;

    /// <summary>AC2, AC3: the closed list. No call is made.</summary>
    [Test]
    procedure Lock612_InsideList_FailsClosed()
    var
        Guard: Codeunit "Playbook Effect Guard ori";
        Request: JsonObject;
    begin
        Assert.IsTrue(Guard.IsInsideBusinessCentral("Message Type ori"::"Data.Records.Set", Request, false), 'Records.Set');
        Assert.IsTrue(Guard.IsInsideBusinessCentral("Message Type ori"::"Help.Tables.Get", Request, false), 'Help.Tables.Get');
        Assert.IsFalse(Guard.IsInsideBusinessCentral("Message Type ori"::"Help.Apps.Get", Request, true), 'Help.Apps.Get can call out');
        Assert.IsFalse(Guard.IsInsideBusinessCentral("Message Type ori"::"Storage.Test.External", Request, true), 'Storage');
        Assert.IsFalse(Guard.IsInsideBusinessCentral("Message Type ori"::"Orchestrator.Email.Send", Request, true), 'E-mail');
        Assert.IsFalse(Guard.IsInsideBusinessCentral("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", Request, true), 'Enqueue');
        Assert.IsTrue(Guard.IsImportRequestInside(Request, true), 'Plain import');
        Assert.IsFalse(Guard.IsImportRequestInside(Request, false), 'Unreadable request');
        Request.ReadFrom('{"storageCode":"X"}');
        Assert.IsFalse(Guard.IsImportRequestInside(Request, true), 'storageCode');
        Request.ReadFrom('{"path":""}');
        Assert.IsFalse(Guard.IsImportRequestInside(Request, true), 'path, also empty');
        Request.ReadFrom('{"process":true}');
        Assert.IsFalse(Guard.IsImportRequestInside(Request, true), 'process true');
        Request.ReadFrom('{"process":"@10.flag"}');
        Assert.IsFalse(Guard.IsImportRequestInside(Request, true), 'process unresolved');
        Request.ReadFrom('{"process":false}');
        Assert.IsTrue(Guard.IsImportRequestInside(Request, true), 'process false');
    end;

    /// <summary>AC6: the help notes name every type of the closed list, and name Help.Apps.Get as outside it.</summary>
    [Test]
    procedure Lock612_HelpNamesInsideList()
    var
        Guard: Codeunit "Playbook Effect Guard ori";
        RunMsg: Codeunit "Playbook Run Msg ori";
        MessageType: Enum "Message Type ori";
        Request: JsonObject;
        InsideCount: Integer;
        Ordinal: Integer;
        InsideText: Text;
        Notes: Text;
        TypeName: Text;
    begin
        Assert.IsTrue(RunMsg.GetNotes(Notes), 'Notes');
        InsideText := Notes.Substring(Notes.IndexOf('Inside are:'));
        InsideText := InsideText.Substring(1, InsideText.IndexOf('every other type') - 1);
        // An import without a request is judged by its request, so it is not in this loop.
        foreach Ordinal in Enum::"Message Type ori".Ordinals() do begin
            MessageType := Enum::"Message Type ori".FromInteger(Ordinal);
            TypeName := MessageType.Names().Get(MessageType.Ordinals().IndexOf(Ordinal));
            if Guard.IsInsideBusinessCentral(MessageType, Request, false) then begin
                InsideCount += 1;
                Assert.IsTrue(InsideText.Contains(' ' + TypeName + ','), TypeName + ' is on the list but not in the help');
            end;
        end;
        Assert.AreEqual(18, InsideCount, 'Types on the closed list');
        Assert.IsFalse(InsideText.Contains('Help.Apps.Get'), 'Help.Apps.Get is not inside');
        Assert.IsFalse(InsideText.Contains('Help types'), 'The list gives exact names, not a group');
        Assert.IsTrue(Notes.Contains('other Help types such as Help.Apps.Get'), 'Help.Apps.Get is named as outside');
    end;

    /// <summary>AC1, AC2: a returned lock is seen with "expectedCount": "@preview" when the type asks for no confirmation.</summary>
    [Test]
    procedure Lock612_PreviewReturnedLock_CanStartAgain()
    begin
        Init612();
        AddPreviewStep612("Message Type ori"::"Data.Records.Set", Update612(1));
        AssertLocked612(10, Restart612EnTxt, 1033);
        AssertLocked612(10, Restart612IsTxt, 1039);
        Cleanup612();
    end;

    /// <summary>AC1, AC3: a lock that a writing step raises with "@preview" proves no rollback.</summary>
    [Test]
    procedure Lock612_PreviewRaisedLock_Careful()
    var
        Fixture: Codeunit "Effect Contract Fixture ori";
    begin
        Init612();
        Fixture.SetCommitGroupWrite(false);
        AddPreviewStep612("Message Type ori"::"Test.Orchestrator.CommitGroupWrite", RawLock612Tok);
        AssertLocked612(10, StrSubstNo(Check612EnTxt, 10), 1033);
        AssertLocked612(10, StrSubstNo(Check612IsTxt, 10), 1039);
        Cleanup612();
    end;

    /// <summary>AC1: the lock is seen when the confirmed call answers it; the preview call before it asked for confirmation.</summary>
    [Test]
    procedure Lock612_PreviewConfirmedCallLocked_Careful()
    var
        PreviewFixture: Codeunit "Preview Count Fixture Msg ori";
    begin
        Init612();
        PreviewFixture.Configure('3', false);
        PreviewFixture.AnswerLocked();
        AddPreviewStep612("Message Type ori"::"Test.Orchestrator.PreviewCount", '{}');
        AssertLocked612(10, StrSubstNo(Check612EnTxt, 10), 1033);
        AssertLocked612(10, StrSubstNo(Check612IsTxt, 10), 1039);
        Assert.AreEqual(2, PreviewFixture.Previews(), 'One preview per run');
        Assert.AreEqual(0, PreviewFixture.Executed(), 'The locked call executed nothing');
        PreviewFixture.Configure('', false);
        Cleanup612();
    end;

    /// <summary>AC5: a count above Max Count is no lock, so the answer has no new fields.</summary>
    [Test]
    procedure Lock612_PreviewOverCap_NoNewFields()
    var
        PreviewFixture: Codeunit "Preview Count Fixture Msg ori";
        Response: JsonObject;
        LanguageId: Integer;
    begin
        Init612();
        PreviewFixture.Configure('6', false);
        AddPreviewStep612("Message Type ori"::"Test.Orchestrator.PreviewCount", '{}');
        foreach LanguageId in Languages612() do begin
            Response := Run612(LanguageId);
            Assert.AreEqual('Failed', TextOf501(Response, 'playbookStatus'), 'playbookStatus');
            Assert.IsFalse(Response.Contains('errorCode'), 'errorCode');
            Assert.IsFalse(Response.Contains('nextStep'), 'nextStep');
        end;
        PreviewFixture.Configure('', false);
        Cleanup612();
    end;

    /// <summary>Adds step 10 with "expectedCount": "@preview" and Max Count 5.</summary>
    /// <summary>AC1, AC2: a Transform that meets a lock on its mapping rows gives the lock code and, with nothing saved, the restart text.</summary>
    [Test]
    procedure Lock612_TransformLock_CanStartAgain()
    begin
        Init612();
        AddTransformStep612(10, 0, '', "Transform Operation ori"::Constant, '');
        AssertTransformLocked612(10, Restart612EnTxt, 1033);
        AssertTransformLocked612(10, Restart612IsTxt, 1039);
        Cleanup612();
    end;

    /// <summary>AC2: the same lock after a saved step gives the careful text.</summary>
    [Test]
    procedure Lock612_TransformLockAfterSavedStep_Careful()
    begin
        Init612();
        AddStep612(Lock612Tok, 10, "Message Type ori"::"Data.Records.Set", Insert612(), true);
        AddTransformStep612(20, 0, '', "Transform Operation ori"::Constant, '');
        AssertTransformLocked612(20, StrSubstNo(Check612EnTxt, 20), 1033);
        AssertTransformLocked612(20, StrSubstNo(Check612IsTxt, 20), 1039);
        Cleanup612();
    end;

    /// <summary>AC1, AC2: a repeating Transform takes another path in the runner and gives the same answer.</summary>
    [Test]
    procedure Lock612_ForEachTransformLock_CanStartAgain()
    begin
        Init612();
        AddStep612(Lock612Tok, 10, "Message Type ori"::"Data.Records.Get", Read612Tok, true);
        AddTransformStep612(20, 10, 'result', "Transform Operation ori"::Constant, '');
        AssertTransformLocked612(20, Restart612EnTxt, 1033);
        AssertTransformLocked612(20, Restart612IsTxt, 1039);
        Cleanup612();
    end;

    /// <summary>AC5: a Transform that fails on its data is not a lock.</summary>
    [Test]
    procedure Lock612_TransformDataError_NoNewFields()
    var
        Response: JsonObject;
        ResponseText: Text;
        LanguageId: Integer;
    begin
        Init612();
        AddStep612(Lock612Tok, 10, "Message Type ori"::"Data.Records.Get", Read612Tok, true);
        AddTransformStep612(20, 10, 'result', "Transform Operation ori"::Copy, 'missing612');
        foreach LanguageId in Languages612() do begin
            Response := Run612(LanguageId);
            Response.WriteTo(ResponseText);
            Assert.AreEqual('Failed', TextOf501(Response, 'playbookStatus'), ResponseText);
            Assert.AreEqual('20', TextOf501(Response, 'failedStepNo'), ResponseText);
            Assert.IsFalse(Response.Contains('errorCode'), ResponseText);
            Assert.IsFalse(Response.Contains('nextStep'), ResponseText);
        end;
        Cleanup612();
    end;

    local procedure AddTransformStep612(StepNo: Integer; SourceStepNo: Integer; ArrayPath: Text[250]; Operation: Enum "Transform Operation ori"; SourcePath: Text[250])
    var
        Step: Record "Playbook Step ori";
        Transform: Record "Playbook Transform ori";
    begin
        PlaybookLib.AddStep(Lock612Tok, StepNo, "Playbook Step Type ori"::Action, Enum::"Message Type ori".FromInteger(0), '', SourceStepNo, ArrayPath, 0);
        Step.Get(Lock612Tok, StepNo);
        Step."Step Kind" := Step."Step Kind"::Transform;
        Step.Modify(true);
        Transform.Init();
        Transform."Playbook Code" := Lock612Tok;
        Transform."Step No." := StepNo;
        Transform."Line No." := 10000;
        Transform."Target Path" := 'value';
        Transform."Source Path" := SourcePath;
        Transform.Operation := Operation;
        if Operation = Operation::Constant then
            Transform."Argument 1" := 'L612';
        Transform.Insert(true);
    end;

    local procedure AssertTransformLocked612(FailedStepNo: Integer; NextStep: Text; LanguageId: Integer)
    var
        NoMapping: Record "Copy Table Mapping ori";
        Holder: Codeunit "Ok Sample";
        Response: JsonObject;
    begin
        Holder.HookTransform612();
        BindSubscription(Holder);
        Response := Run612(LanguageId);
        UnbindSubscription(Holder);
        Holder.StopHolder(NoMapping.ID);
        AssertLockAnswer612(Response, FailedStepNo, NextStep);
    end;

    local procedure AddPreviewStep612(MessageType: Enum "Message Type ori"; Template: Text)
    var
        Step: Record "Playbook Step ori";
        Request: JsonObject;
    begin
        Request.ReadFrom(Template);
        Request.Add('expectedCount', '@preview');
        Request.WriteTo(Template);
        AddStep612(Lock612Tok, 10, MessageType, Template, true);
        Step.Get(Lock612Tok, 10);
        Step."Max Count" := 5;
        Step.Modify(false);
    end;

    local procedure Init612()
    var
        Target: Record "Copy Marker Target ori";
        Index: Integer;
    begin
        Cleanup612();
        for Index := 1 to 2 do begin
            Target.Init();
            Target."No." := 612000 + Index;
            Target.Insert(false);
        end;
        PlaybookLib.CreatePlaybook(Lock612Tok);
        // Data.Records.Set writes the fixture tables only with the change log write guard open.
        SavedGuard612 := SetWriteGuard612('Open');
        Commit();
    end;

    local procedure SetWriteGuard612(NewValue: Text) Previous: Text
    var
        SetupPage: TestPage "Setup ori";
        PreviousLanguage: Integer;
    begin
        // The option is set by its English caption, whatever language the test session runs in.
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        SetupPage.OpenEdit();
        Previous := SetupPage."ChangeLog Write Guard ori".Value();
        SetupPage."ChangeLog Write Guard ori".SetValue(NewValue);
        SetupPage.Close();
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure Cleanup612()
    var
        Target: Record "Copy Marker Target ori";
        Marker: Record "Test Run Marker";
    begin
        PlaybookLib.Cleanup(Lock612Tok);
        PlaybookLib.Cleanup(Child612Tok);
        // The mappings, their runs and the rows of the marker fixture tables.
        CopyLib.NativeCleanup();
        Target.SetRange("No.", 612001, 612002);
        Target.DeleteAll(false);
        Marker.SetFilter(Source, 'L612*');
        Marker.DeleteAll(false);
        if SavedGuard612 <> '' then
            SetWriteGuard612(SavedGuard612);
        SavedGuard612 := '';
        Commit();
    end;

    local procedure AddStep612(PlaybookCode: Code[20]; StepNo: Integer; MessageType: Enum "Message Type ori"; Template: Text; CommitAfter: Boolean)
    var
        Step: Record "Playbook Step ori";
    begin
        PlaybookLib.AddStep(PlaybookCode, StepNo, "Playbook Step Type ori"::Action, MessageType, Template, 0, '', 0);
        Step.Get(PlaybookCode, StepNo);
        Step."Commit After Step" := CommitAfter;
        Step.Modify(false);
        // An answer with status Error fails a step only through its Success condition.
        if not (MessageType in ["Message Type ori"::"Orchestrator.Playbook.Run"]) then
            PlaybookLib.AddStatusSuccessCondition(PlaybookCode, StepNo);
    end;

    /// <summary>A member of a commit group names no next step; the library links each new step to the one before it.</summary>
    local procedure Ungroup612()
    var
        Step: Record "Playbook Step ori";
    begin
        Step.SetRange("Playbook Code", Lock612Tok);
        Step.SetRange("Commit After Step", false);
        if Step.FindSet() then
            repeat
                PlaybookLib.SetNextSteps(Lock612Tok, Step."Step No.", 0, 0);
            until Step.Next() = 0;
    end;

    local procedure Insert612(): Text
    begin
        // A new row each time: the entry number is assigned by the table.
        exit('{"tableName":"Test Run Marker","data":[{"primaryKey":{"EntryNo_":0},"fields":{"Source":"L612-SET"}}]}');
    end;

    /// <summary>
    /// The request of an atomic Copy Run that copies one line row. Unlike Data.Records.Set, which commits on its own,
    /// an atomic Copy Run may be a member of a commit group and is rolled back with it.
    /// </summary>
    local procedure CopyLine612(Row: Integer): Text
    var
        SourceLine: Record "Copy Marker Line Source ori";
        Mapping: Record "Copy Table Mapping ori";
    begin
        SourceLine.Init();
        SourceLine."No." := Row;
        SourceLine.Value := 'L612-LINE';
        SourceLine.Insert(false);
        CopyLib.CreateMapping(Mapping, Database::"Copy Marker Line Source ori", Database::"Copy Marker Line Target ori", 0, false);
        SourceLine.SetRange("No.", Row);
        Mapping.SetViewAsFilter(SourceLine.GetView(false));
        exit(CopyRequest612(Mapping, StrSubstNo(CopyLine612Tok, Row)));
    end;

    /// <summary>The request of an atomic Copy Run on the target row that the other session holds.</summary>
    local procedure CopyTarget612(): Text
    var
        Source: Record "Copy Marker Source ori";
        Mapping: Record "Copy Table Mapping ori";
    begin
        Source.Init();
        Source."No." := 612001;
        Source.Value := 'L612';
        Source.Insert(false);
        CopyLib.CreateMapping(Mapping, Database::"Copy Marker Source ori", Database::"Copy Marker Target ori", 0, false);
        exit(CopyRequest612(Mapping, CopyTarget612Tok));
    end;

    local procedure CopyRequest612(var Mapping: Record "Copy Table Mapping ori"; MappingCode: Code[20]) RequestText: Text
    begin
        Mapping.Code := MappingCode;
        Mapping.Atomic := true;
        Mapping.Modify(true);
        Mapping.Get(Mapping.ID);
        CopyLib.MsgConfirm(Mapping, 1).WriteTo(RequestText);
    end;

    local procedure CopiedLines612(): Integer
    var
        TargetLine: Record "Copy Marker Line Target ori";
    begin
        TargetLine.SetRange(Value, 'L612-LINE');
        exit(TargetLine.Count());
    end;

    /// <summary>The rollback proves something only when the first member had written its row: its logged answer counts one.</summary>
    local procedure AssertFirstMemberWrote612()
    var
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        Response: JsonObject;
        ResponseText: Text;
    begin
        Instance.SetRange("Playbook Code", Lock612Tok);
        Instance.FindSet();
        repeat
            StepLog.Get(Instance.ID, 10, 0);
            ResponseText := StepLog.GetResponseReceived();
            Response.ReadFrom(ResponseText);
            Assert.AreEqual(1, CopyLib.MsgGetCount(Response, 'inserted'), ResponseText);
        until Instance.Next() = 0;
    end;

    local procedure Update612(Row: Integer): Text
    begin
        exit(StrSubstNo(Update612Tok, Format(612000 + Row, 0, 9)));
    end;

    local procedure Run612(LanguageId: Integer): JsonObject
    var
        TempArgument: Record "Message Argument ori" temporary;
        Helper: Codeunit "Orch Dispatch Helper ori";
        Request: JsonObject;
    begin
        Request.Add('playbookCode', Lock612Tok);
        Request.Add('ignoreWarnings', true);
        TempArgument.Init();
        TempArgument.ID := CreateGuid();
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
        Ungroup612();
        Commit();
        Helper.ExecuteInLanguage("Message Type ori"::"Orchestrator.Playbook.Run", TempArgument, LanguageId);
        exit(TempArgument.GetResponseJson());
    end;

    local procedure AssertLocked612(FailedStepNo: Integer; NextStep: Text; LanguageId: Integer)
    var
        NoMapping: Record "Copy Table Mapping ori";
        Holder: Codeunit "Ok Sample";
        Response: JsonObject;
    begin
        Holder.StartHolder(NoMapping, 'TARGET', 60);
        Database.LockTimeoutDuration(1);
        Response := Run612(LanguageId);
        Holder.StopHolder(NoMapping.ID);
        AssertLockAnswer612(Response, FailedStepNo, NextStep);
    end;

    local procedure AssertLockAnswer612(Response: JsonObject; FailedStepNo: Integer; NextStep: Text)
    var
        ResponseText: Text;
    begin
        Response.WriteTo(ResponseText);
        Assert.AreEqual('Success', TextOf501(Response, 'status'), ResponseText);
        Assert.AreEqual('Failed', TextOf501(Response, 'playbookStatus'), ResponseText);
        Assert.AreEqual(Format(FailedStepNo, 0, 9), TextOf501(Response, 'failedStepNo'), ResponseText);
        Assert.AreEqual('RecordLocked', TextOf501(Response, 'errorCode'), ResponseText);
        Assert.AreEqual(NextStep, TextOf501(Response, 'nextStep'), ResponseText);
    end;

    local procedure Languages612() Languages: List of [Integer]
    begin
        Languages.Add(1033);
        Languages.Add(1039);
    end;

    local procedure Markers612(): Integer
    var
        Marker: Record "Test Run Marker";
    begin
        Marker.SetFilter(Source, 'L612*');
        exit(Marker.Count());
    end;

    local procedure StepRows612(): Integer
    var
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        Rows: Integer;
    begin
        Instance.SetRange("Playbook Code", Lock612Tok);
        if Instance.FindSet() then
            repeat
                StepLog.SetRange("Instance ID", Instance.ID);
                Rows += StepLog.Count();
            until Instance.Next() = 0;
        exit(Rows);
    end;
}
