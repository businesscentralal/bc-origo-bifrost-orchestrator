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
/// #356 the 12,000-line job copy and the #262 job-queue copy of one or all mappings.
/// Shared fixtures and event subscribers: codeunit 96407 "Data Copy Test Library ori".
/// </summary>
codeunit 96408 "Data Copy Job Tests ori"
{
    Subtype = Test;
    RequiredTestIsolation = Disabled;
    TestPermissions = Disabled;

    var
        CopyLib: Codeunit "Data Copy Test Library ori";
        Assert: Codeunit "Library Assert";

    /// <summary>AC06: the job queue copies the mapping in Record ID to Process, or every non-manual mapping.</summary>
    [Test]
    procedure AC06_JobQueueCopiesOneOrAllNonManual()
    var
        ManualMapping: Record "Copy Table Mapping ori";
        Child: Record "Test Copy Child ori";
        JobQueueEntry: Record "Job Queue Entry";
        Prefix: Code[10];
    begin
        CopyLib.ResetFixtures();
        // [GIVEN] One manual mapping Parent -> Child with coverage
        CopyLib.AddCoverage(Database::"Test Copy Child ori");
        Prefix := CopyLib.NewPrefix();
        CopyLib.InsertParent(Prefix + '1', 'Job', 7);
        CopyLib.CreateMapping(ManualMapping, Database::"Test Copy Parent ori", Database::"Test Copy Child ori", 0, true);
        CopyLib.SetPrefixFilter(ManualMapping, Prefix);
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

        CopyLib.DeleteMapping(ManualMapping);
        CopyLib.CleanupRows(Prefix);
        CopyLib.RemoveCoverage(Database::"Test Copy Child ori");
        Commit();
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
        CopyLib.Exch354Setup(Mapping, EntryA, EntryB, 'X356-B', 'X356-C');
        for LineNo := 3 to 12000 do
            CopyLib.ExchField(EntryA, 'LINE', LineNo, 1, '', '', 'X356-A' + Format(LineNo, 0, 9));
        Commit();
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", CopyLib.Exch354Request(Mapping, EntryA, -1, 0));
        Matched := CopyLib.SourceMatched356(Response);
        Assert.AreEqual(12000, Matched, 'Preview sourceMatched is the full entry');
        // [WHEN] Enqueue with atomic:true, then the job runs with its Job Queue Entry
        JobId := CopyLib.Enqueue356(Mapping, EntryA, Matched, CopyLib.MsgGetInt(Response, 'version'), true);
        Job.Get(JobId);
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyRun.Get", CopyLib.JobRequest356(JobId, -1));
        CopyLib.MsgAssertSuccess(Response);
        Assert.AreEqual('Queued', CopyLib.MsgGetText(Response, 'runStatus'), 'No run row yet: Queued');
        Assert.IsFalse(CopyLib.MsgGetBool(Response, 'stopPolling'), 'Queued does not stop polling');
        Assert.IsTrue(Codeunit.Run(Codeunit::"Copy Table Job Queue ori", Job), 'Job runs: ' + GetLastErrorText());
        // [THEN] CopyRun.Get by jobQueueEntryId answers Completed, terminal, with the run counts
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyRun.Get", CopyLib.JobRequest356(JobId, 2));
        CopyLib.MsgAssertSuccess(Response);
        Assert.AreEqual('Completed', CopyLib.MsgGetText(Response, 'runStatus'), 'Completed');
        Assert.IsTrue(CopyLib.MsgGetBool(Response, 'terminal'), 'terminal');
        Assert.IsFalse(CopyLib.MsgGetBool(Response, 'timedOut'), 'not timed out');
        Assert.IsTrue(CopyLib.MsgGetBool(Response, 'stopPolling'), 'stopPolling');
        RunItem := CopyLib.FirstRun356(Response);
        Assert.IsTrue(CopyLib.MsgGetBool(RunItem, 'atomic'), 'atomic');
        Assert.AreEqual(Matched, CopyLib.MsgGetInt(RunItem, 'inserted') + CopyLib.MsgGetInt(RunItem, 'modified') + CopyLib.MsgGetInt(RunItem, 'skipped'), 'Counts equal Preview sourceMatched');
        Assert.AreEqual(Format(JobId, 0, 4), CopyLib.MsgGetText(RunItem, 'jobQueueEntryId'), 'Run names its job');
        CopyRun.SetRange("Job Queue Entry ID", JobId);
        Assert.AreEqual(1, CopyRun.Count(), 'The job stamped one run row');
        // AC4: only entry A was read
        Assert.AreEqual(12000, Target.Count(), 'Exactly entry A was written');
        Target.SetFilter(Code, 'X356-C*');
        Assert.IsTrue(Target.IsEmpty(), 'Entry B never read');
        CopyLib.Cleanup356(JobId);
    end;
}
