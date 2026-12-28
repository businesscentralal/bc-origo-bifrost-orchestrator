namespace Origo.Bifrost.Orchestrator.Test;

using Microsoft.Foundation.NoSeries;
using Microsoft.Foundation.PaymentTerms;
using Microsoft.Purchases.Vendor;
using Microsoft.Sales.Document;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.Payables;
using Microsoft.Sales.Customer;
using Microsoft.Sales.Receivables;
using Microsoft.Sales.Setup;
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
/// #283 native engine, #285 message types and #357 line samples.
/// Shared fixtures and event subscribers: codeunit 96476 "Data Copy Tests ori".
/// </summary>
codeunit 96459 "Data Copy Native Tests ori"
{
    Subtype = Test;
    RequiredTestIsolation = Disabled;
    TestPermissions = Disabled;

    var
        CopyLib: Codeunit "Data Copy Tests ori";
        Assert: Codeunit "Library Assert";
        Series405Tok: Label 'BIFT405-PINV', Locked = true;
        Reference405Tok: Label 'B405-REF', Locked = true;
        PlaybookTok: Label 'BIFT-285-PB', Locked = true;
        EnqueueTemplateTok: Label '{"code":"%1","expectedCount":2,"version":%2}', Locked = true;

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
        CopyLib.NativeSetup(Mapping, 3);
        BeforeMessages := CopyLib.NativeCountMessages();
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Native copy completes');
        Assert.AreEqual(3, CopyRun.Inserted, 'Three native inserts');
        Assert.AreEqual(3, Target.Count(), 'Three target records');
        Assert.AreEqual(BeforeMessages, CopyLib.NativeCountMessages(), 'No Message rows created');
        Assert.AreEqual(Mapping.Version, CopyRun.Version, 'Version captured');
        Mapping.Get(Mapping.ID);
        Assert.AreEqual(CopyRun.Version, Mapping.Version, 'Last Copy Time does not touch Version');
        Assert.AreNotEqual(0DT, Mapping."Last Copy Time", 'Completed copy stamped');
        CopyLib.NativeCleanup();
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
        CopyLib.NativeSetup(Mapping, 1);
        Mapping."Validate Fields" := true;
        Mapping."Run Insert Trigger" := true;
        Mapping.Modify(true);
        Commit();
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Target.Get(1);
        Assert.IsTrue(Target.Validated, 'Header validation runs');
        Assert.AreEqual(1, Target."Insert Marker", 'Insert trigger runs');
        CopyLib.NativeSetup(Mapping, 1);
        Mapping."Validate Fields" := false;
        Mapping."Run Insert Trigger" := false;
        Mapping.Modify(true);
        Commit();
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Target.Get(1);
        Assert.IsFalse(Target.Validated, 'Header disables validation');
        Assert.AreEqual(0, Target."Insert Marker", 'Insert trigger disabled');
        CopyLib.NativeCleanup();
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
        CopyLib.NativeSetup(Mapping, 1);
        Mapping."Validate Fields" := false;
        Mapping.Modify(true);
        Rule.Get(Mapping.ID, 2);
        Rule."Validate Field" := Rule."Validate Field"::Yes;
        Rule.Modify(true);
        Commit();
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Target.Get(1);
        Assert.IsTrue(Target.Validated, 'Rule Yes overrides header false');
        CopyLib.NativeSetup(Mapping, 1);
        Mapping."Validate Fields" := true;
        Mapping.Modify(true);
        Rule.Get(Mapping.ID, 2);
        Rule."Validate Field" := Rule."Validate Field"::No;
        Rule.Modify(true);
        Commit();
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Target.Get(1);
        Assert.IsFalse(Target.Validated, 'Rule No overrides header true');
        CopyLib.NativeCleanup();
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
        CopyLib.NativeSetup(Mapping, 1);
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
        CopyLib.NativeCleanup();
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
        CopyLib.NativeSetup(Mapping, 5);
        CopyLib.NativeOrderSource();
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
        CopyLib.NativeAssertSafe(CopyRun.ID);
        ResumeId := CopyRun.ID;
        Source.Value := 'Fixed';
        Source.Modify();
        Commit();
        Engine.Execute(Mapping.ID, ResumeId, false, CopyRun);
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Resume finishes');
        Assert.AreEqual(5, Target.Count(), 'All five targets now present');
        Assert.AreEqual(5, CopyRun.Inserted, 'Resume counts exactly five inserts');
        CopyLib.NativeCleanup();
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
        CopyLib.NativeSetup(Mapping, 5);
        CopyLib.NativeOrderSource();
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
        CopyLib.NativeAssertSafe(CopyRun.ID);
        CopyLib.NativeCleanup();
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
        CopyLib.NativeSetup(Mapping, 3);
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
        CopyLib.NativeCleanup();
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
        CopyLib.NativeSetup(Mapping, 1);
        Bound.NativeSetCaller(CreateGuid());
        BindSubscription(Bound);
        asserterror Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Assert.ExpectedError('ORI-COPY-NotFound');
        asserterror JobId := Engine.Enqueue(Mapping.ID);
        Assert.ExpectedError('ORI-COPY-NotFound');
        asserterror Engine.Execute(Mapping.ID, CreateGuid(), false, CopyRun);
        Assert.ExpectedError('ORI-COPY-NotFound');
        UnbindSubscription(Bound);
        CopyLib.NativeCleanup();
    end;

    /// <summary>#283 AC7: Blocked at a batch boundary stops and preserves the last committed checkpoint.</summary>
    [Test]
    procedure AC283_AC7_BlockedBoundary()
    begin
        CopyLib.NativeBoundaryCase(1, false);
    end;

    /// <summary>#283 AC7: a rule edit at a boundary invalidates the captured version.</summary>
    [Test]
    procedure AC283_AC7_VersionBoundary()
    begin
        CopyLib.NativeBoundaryCase(2, false);
    end;

    /// <summary>#283 AC7 edge: the last boundary still records Stopped instead of throwing.</summary>
    [Test]
    procedure AC283_AC7_FinalBoundary()
    begin
        CopyLib.NativeBoundaryCase(1, true);
    end;

    /// <summary>#283 AC7: a header edit stops the next batch and preserves its checkpoint.</summary>
    [Test]
    procedure AC283_AC7_HeaderBoundary()
    begin
        CopyLib.NativeBoundaryCase(3, false);
    end;

    /// <summary>#283 AC7: a value-map entry edit stops the next batch and preserves its checkpoint.</summary>
    [Test]
    procedure AC283_AC7_ValueMapBoundary()
    begin
        CopyLib.NativeBoundaryCase(4, false);
    end;

    /// <summary>#283 AC5: the public write-policy probe is rechecked before every batch.</summary>
    [Test]
    procedure AC283_AC5_PolicyBoundary()
    begin
        CopyLib.NativeBoundaryCase(5, false);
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
        CopyLib.NativeSetup(Mapping, 3);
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
        CopyLib.NativeCleanup();
    end;

    /// <summary>#283 AC13: the page action refuses an empty mapping before writes.</summary>
    [Test]
    procedure AC283_AC13_PageNoRules()
    begin
        CopyLib.NativeNoRules(1);
    end;

    /// <summary>#283 AC13: run-all refuses an empty mapping before writes.</summary>
    [Test]
    procedure AC283_AC13_RunAllNoRules()
    begin
        CopyLib.NativeNoRules(2);
    end;

    /// <summary>#283 AC13: Job Queue refuses an empty mapping before writes.</summary>
    [Test]
    procedure AC283_AC13_JobNoRules()
    begin
        CopyLib.NativeNoRules(3);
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
        CopyLib.NativeSetup(Mapping, 1);
        asserterror Engine.Execute(Mapping.ID, EmptyId, true, CopyRun);
        Assert.ExpectedError('ORI-COPY-OpenTransaction');
        CopyRun.SetRange("Mapping ID", Mapping.ID);
        Assert.IsTrue(CopyRun.IsEmpty(), 'No run created');
        CopyLib.NativeCleanup();
    end;

    /// <summary>#283 AC4: duplicate primary keys produce a coded aggregate without values.</summary>
    [Test]
    procedure AC283_AC4_DuplicateKey()
    begin
        CopyLib.NativeFailureCase(1);
    end;

    /// <summary>#283 AC4: bad transformed scalar text is caught as Conversion.</summary>
    [Test]
    procedure AC283_AC4_Conversion()
    begin
        CopyLib.NativeFailureCase(2);
    end;

    /// <summary>#283 AC4: a missing related row produces the RelatedRecord aggregate.</summary>
    [Test]
    procedure AC283_AC4_RelatedRecord()
    begin
        CopyLib.NativeFailureCase(3);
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
        CopyLib.NativeSetup(Mapping, 1);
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
        CopyLib.NativeCleanup();
    end;

    /// <summary>#283 AC5: execute rechecks the actual missing target-write permission.</summary>
    [Test]
    procedure AC283_AC5_NoWritePermission()
    begin
        CopyLib.NativePermissionCase(1);
    end;

    /// <summary>#283 AC5: execute rechecks the actual missing source-read permission.</summary>
    [Test]
    procedure AC283_AC5_NoReadPermission()
    begin
        CopyLib.NativePermissionCase(2);
    end;

    /// <summary>#283 AC8: KeyMap writes a target with no target read permission.</summary>
    [Test]
    procedure AC283_AC8_WriteOnlyTarget()
    begin
        CopyLib.NativePermissionCase(3);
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
        CopyLib.NativeSetup(Mapping, 1);
        Bound.NativeSetCaller(CreateGuid());
        BindSubscription(Bound);
        Task.StartDataTransfer();
        UnbindSubscription(Bound);
        Assert.IsTrue(Target.IsEmpty(), 'Foreign mappings excluded from run-all');
        CopyLib.NativeCleanup();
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
        CopyLib.NativeSetup(Mapping, 1);
        Entry."Record ID to Process" := Mapping.RecordId();
        Bound.NativeSetCaller(CreateGuid());
        BindSubscription(Bound);
        asserterror Codeunit.Run(Codeunit::"Copy Table Job Queue ori", Entry);
        Assert.ExpectedError('ORI-COPY-NotFound');
        UnbindSubscription(Bound);
        Assert.IsTrue(Target.IsEmpty(), 'Foreign Job Queue wrote nothing');
        CopyLib.NativeCleanup();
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
        CopyLib.NativeSetup(Mapping, 0);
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
        CopyLib.NativeCleanup();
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
        CopyLib.NativeSetup(Mapping, 1);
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
        CopyLib.NativeStampActiveSession(CopyRun);
        CopyRun.Insert();
        Commit();
        asserterror Engine.Execute(Mapping.ID, ResumeId, false, CopyRun);
        Assert.ExpectedError('ORI-COPY-Blocked');
        CopyRun.Get(ResumeId);
        Assert.AreEqual(CopyRun.Status::Failed, CopyRun.Status, 'Resume run unchanged');
        CopyLib.NativeCleanup();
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
        CopyLib.NativeSetup(Mapping, 3);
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
        CopyLib.NativeCleanup();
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
        CopyLib.NativeSetup(Mapping, 1);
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
        CopyLib.NativeCleanup();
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
        CopyLib.NativeSetup(Mapping, 1);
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
        CopyLib.NativeCleanup();
    end;

    /// <summary>PR312 F2: loss of source access between batches stops before another source scan.</summary>
    [Test]
    procedure AC283_SourcePolicyBoundary()
    begin
        CopyLib.NativeBoundaryCase(6, false);
    end;

    /// <summary>PR312 F2: a committed orphaned run resumes from its last successful batch.</summary>
    [Test]
    procedure AC283_InterruptedRunResumes()
    begin
        CopyLib.NativeInterruptedResume(false);
    end;

    /// <summary>PR312 F2: an NST restart may reuse session numbers but never the session unique ID.</summary>
    [Test]
    procedure AC283_ReusedSessionResumes()
    begin
        CopyLib.NativeInterruptedResume(true);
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
        CopyLib.NativeSetup(Mapping, 1);
        Orphan.Init();
        Orphan.ID := CreateGuid();
        Orphan."Mapping ID" := Mapping.ID;
        Orphan.Version := Mapping.Version;
        Orphan.Status := Orphan.Status::Running;
        CopyLib.NativeStampActiveSession(Orphan);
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
        CopyLib.NativeCleanup();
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
        CopyLib.NativeSetup(Header, 1);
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
        CopyLib.CreateMapping(Line, Database::"Copy Marker Line Source ori", Database::"Copy Marker Line Target ori", Database::"Copy Marker Source ori", false);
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
        CopyLib.NativeCleanup();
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
        CopyLib.MsgSetup(Mapping, 3);
        Levels.Add('schema');
        Levels.Add('simulate');
        Levels.Add('trial');
        foreach Level in Levels do begin
            Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", CopyLib.MsgRequest(Mapping.Code, Level));
            CopyLib.MsgAssertSuccess(Response);
            Response.WriteTo(Text);
            Assert.IsFalse(Text.Contains('ZX-LEAK'), 'No marker in Preview ' + Level);
            Assert.AreEqual(3, CopyLib.MsgGetInt(Response, 'expectedCount'), 'Rows in scope ' + Level);
        end;
        Assert.AreEqual(3, CopyLib.MsgGetCount(Response, 'wouldInsert'), 'Trial plans three inserts');
        Assert.IsTrue(Response.Contains('plan'), 'Trial returns the plan');
        Assert.IsTrue(Target.IsEmpty(), 'Preview wrote nothing');
        Response := CopyLib.MsgRequest(Mapping.Code, 'simulate');
        Response.Add('includeSystemIds', true);
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", Response);
        Response.WriteTo(Text);
        Assert.IsTrue(Text.Contains('includeSystemIds'), 'includeSystemIds is refused');
        CopyLib.MsgCleanup();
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
        CopyLib.MsgSetup(Mapping, 1);
        Rule.SetRange("Mapping ID", Mapping.ID);
        Rule.DeleteAll(true);
        Commit();
        Mapping.Get(Mapping.ID);
        Job.SetRange("Object ID to Run", Codeunit::"Copy Table Job Queue ori");
        JobsBefore := Job.Count();
        CopyLib.MsgAssertRefused(CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", CopyLib.MsgRequest(Mapping.Code, 'simulate')), 'NoFieldRules');
        CopyLib.MsgAssertRefused(CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLib.MsgConfirm(Mapping, 1)), 'NoFieldRules');
        CopyLib.MsgAssertRefused(CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", CopyLib.MsgConfirm(Mapping, 1)), 'NoFieldRules');
        Assert.IsTrue(Target.IsEmpty(), 'Nothing written');
        Assert.AreEqual(JobsBefore, Job.Count(), 'Nothing enqueued');
        CopyLib.MsgCleanup();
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
        CopyLib.MsgSetup(Mapping, 2);
        Mapping.Blocked := true;
        Mapping.Modify(true);
        Commit();
        Mapping.Get(Mapping.ID);
        Job.SetRange("Object ID to Run", Codeunit::"Copy Table Job Queue ori");
        JobsBefore := Job.Count();
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", CopyLib.MsgRequest(Mapping.Code, 'simulate'));
        CopyLib.MsgAssertSuccess(Response);
        Assert.IsTrue(CopyLib.MsgGetBool(Response, 'blocked'), 'Preview reports blocked');
        CopyLib.MsgAssertRefused(CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLib.MsgConfirm(Mapping, 2)), 'Blocked');
        CopyLib.MsgAssertRefused(CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", CopyLib.MsgConfirm(Mapping, 2)), 'Blocked');
        Assert.IsTrue(Target.IsEmpty(), 'Blocked wrote nothing');
        Assert.AreEqual(JobsBefore, Job.Count(), 'Blocked enqueued nothing');
        CopyLib.MsgCleanup();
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
        CopyLib.MsgSetup(Mapping, 2);
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", CopyLib.MsgRequest(Mapping.Code, 'simulate'));
        CopyLib.MsgAssertSuccess(Response);
        OldVersion := CopyLib.MsgGetInt(Response, 'version');
        Mapping.Get(Mapping.ID);
        Mapping."On Error" := Mapping."On Error"::SkipRow;
        Mapping.Modify(true);
        Commit();
        Response := CopyLib.MsgConfirm(Mapping, 2);
        Response.Replace('version', OldVersion);
        CopyLib.MsgAssertRefused(CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Response), 'VersionChanged');
        CopyLib.MsgAssertRefused(CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", Response), 'VersionChanged');
        Mapping.Get(Mapping.ID);
        CopyLib.MsgAssertRefused(CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLib.MsgConfirm(Mapping, 99)), 'expectedCount');
        Assert.IsTrue(Target.IsEmpty(), 'Nothing written');
        CopyLib.MsgCleanup();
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
        CopyLib.MsgSetup(Mapping, 3);
        Mapping.Get(Mapping.ID);
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLib.MsgConfirm(Mapping, 3));
        CopyLib.MsgAssertSuccess(Response);
        Response.WriteTo(Text);
        Assert.IsFalse(Text.Contains('ZX-LEAK'), 'No marker in Run');
        Assert.AreEqual('Completed', CopyLib.MsgGetText(Response, 'runStatus'), 'Run completed');
        Assert.AreEqual(3, CopyLib.MsgGetCount(Response, 'inserted'), 'Three inserts');
        Assert.AreEqual(3, Target.Count(), 'Three target rows');
        RunId := CopyLib.MsgGetText(Response, 'runId');
        RunResponse := CopyLib.MsgRequest('', '');
        RunResponse.Remove('code');
        RunResponse.Remove('level');
        RunResponse.Add('runId', RunId);
        RunResponse := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyRun.Get", RunResponse);
        CopyLib.MsgAssertSuccess(RunResponse);
        RunResponse.WriteTo(Text);
        Assert.IsFalse(Text.Contains('ZX-LEAK'), 'No marker in CopyRun.Get');
        Assert.IsTrue(Text.Contains(RunId), 'Run found by id');
        RunResponse := CopyLib.MsgRequest(Mapping.Code, '');
        RunResponse.Remove('level');
        RunResponse.Add('last', 1);
        RunResponse := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyRun.Get", RunResponse);
        CopyLib.MsgAssertSuccess(RunResponse);
        RunResponse.WriteTo(Text);
        Assert.IsTrue(Text.Contains(RunId), 'Run found by code');
        CopyLib.MsgCleanup();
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
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", CopyLib.MsgRequest('BIFT-NOPE', 'simulate'));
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
        CopyLib.MsgSetup(Mapping, 1);
        Mapping.Get(Mapping.ID);
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLib.MsgConfirm(Mapping, 1));
        RunId := CopyLib.MsgGetText(Response, 'runId');
        Target.DeleteAll();
        Commit();
        Missing := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", CopyLib.MsgRequest('BIFT-NOPE', 'simulate'));
        Missing.WriteTo(Expected);
        Bound.NativeSetCaller(CreateGuid());
        BindSubscription(Bound);
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", CopyLib.MsgRequest(Mapping.Code, 'simulate'));
        Response.WriteTo(Actual);
        Assert.AreEqual('RecordNotFound', CopyLib.MsgGetText(Response, 'code'), 'Foreign preview is NotFound');
        CopyLib.MsgAssertSameNotFound(Actual, Expected);
        CopyLib.MsgAssertSameNotFound(CopyLib.MsgDispatchText("Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLib.MsgConfirm(Mapping, 1)), Expected);
        CopyLib.MsgAssertSameNotFound(CopyLib.MsgDispatchText("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", CopyLib.MsgConfirm(Mapping, 1)), Expected);
        Response := CopyLib.MsgRequest('', '');
        Response.Remove('code');
        Response.Remove('level');
        Response.Add('runId', RunId);
        Actual := CopyLib.MsgDispatchText("Message Type ori"::"Orchestrator.CopyRun.Get", Response);
        Assert.IsTrue(Response.ReadFrom(Actual), 'Foreign run response is JSON');
        Assert.AreEqual('RecordNotFound', CopyLib.MsgGetText(Response, 'code'), 'Foreign run is NotFound');
        UnbindSubscription(Bound);
        Assert.IsTrue(Target.IsEmpty(), 'Foreign user wrote nothing');
        CopyLib.MsgCleanup();
    end;

    /// <summary>AC10: Omit Commit refuses Run and trial with OpenTransaction; schema and simulate still work.</summary>
    [Test]
    procedure AC285_OmitCommit_RunAndTrialRefused()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
    begin
        CopyLib.MsgSetup(Mapping, 1);
        Mapping.Get(Mapping.ID);
        CopyLib.MsgAssertRefused(CopyLib.MsgDispatchOmit("Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLib.MsgConfirm(Mapping, 1)), 'OpenTransaction');
        CopyLib.MsgAssertRefused(CopyLib.MsgDispatchOmit("Message Type ori"::"Orchestrator.CopyMapping.Preview", CopyLib.MsgRequest(Mapping.Code, 'trial')), 'OpenTransaction');
        Assert.IsTrue(Target.IsEmpty(), 'Nothing written');
        CopyLib.MsgCleanup();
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
        CopyLib.MsgSetup(Mapping, 1);
        Mapping.Get(Mapping.ID);
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", CopyLib.MsgConfirm(Mapping, 1));
        CopyLib.MsgAssertSuccess(Response);
        JobText := CopyLib.MsgGetText(Response, 'jobQueueEntryId');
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
        CopyLib.MsgCleanup();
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
        CopyLib.MsgSetup(Mapping, 5);
        Mapping.Get(Mapping.ID);
        Request := CopyLib.MsgConfirm(Mapping, 5);
        Request.Add('batchSize', 2);
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Request);
        CopyLib.MsgAssertSuccess(Response);
        RunId := CopyLib.MsgGetText(Response, 'runId');
        RunResponse := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyRun.Get", CopyLib.MsgRunIdRequest(RunId));
        RunResponse.WriteTo(Text);
        Assert.IsTrue(Text.Contains('"batches":3'), 'Three committed batches: ' + Text);
        CopyLib.MsgCleanup();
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
        CopyLib.MsgSetup(Mapping, 2);
        Mapping.Get(Mapping.ID);
        Job.SetRange("Object ID to Run", Codeunit::"Copy Table Job Queue ori");
        JobsBefore := Job.Count();
        // (i) a protected or write-restricted target
        Bound.NativeSetPolicyCase(1);
        BindSubscription(Bound);
        CopyLib.MsgAssertR1Refusal(Mapping, 'SetupModeRequired');
        UnbindSubscription(Bound);
        // (iii) a rule from a sensitive field to an open field
        Bound.NativeSetPolicyCase(3);
        BindSubscription(Bound);
        CopyLib.MsgAssertR1Refusal(Mapping, 'SetupModeRequired');
        UnbindSubscription(Bound);
        Assert.IsTrue(Target.IsEmpty(), 'R1 refusals wrote nothing');
        Assert.AreEqual(JobsBefore, Job.Count(), 'R1 refusals enqueued nothing');
        CopyLib.MsgCleanup();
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
        CopyLib.MsgSetup(Mapping, 2);
        Mapping.Get(Mapping.ID);
        Commit();
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetExactPermissionSet('BIFROST Full ori');
        LowerPermissions.AddPermissionSet('BIFROST API ori');
        LowerPermissions.AddPermissionSet('BIFROST Orchestr ori');
        LowerPermissions.AddPermissionSet('BIFROST CopyExec ori');
        LowerPermissions.AddPermissionSet('Copy Marker Wr ori');
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", CopyLib.MsgRequest(Mapping.Code, 'schema'));
        CopyLib.MsgAssertRefused(Response, 'Policy');
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLib.MsgConfirm(Mapping, 2));
        CopyLib.MsgAssertRefused(Response, 'Policy');
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", CopyLib.MsgConfirm(Mapping, 2));
        CopyLib.MsgAssertRefused(Response, 'Policy');
        LowerPermissions.StopLoggingNAVPermissions();
        LowerPermissions.SetOutsideO365Scope();
        Assert.IsTrue(Target.IsEmpty(), 'Denied caller wrote nothing');
        CopyLib.MsgCleanup();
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
        CopyLib.MsgSetup(Mapping, 5);
        LineSource.DeleteAll();
        for Index := 1 to 3 do begin
            LineSource.Init();
            LineSource."No." := Index;
            LineSource."Parent No." := 1;
            LineSource.Value := 'ZX-LEAK-TREE-LINE';
            LineSource.Insert();
        end;
        CopyLib.CreateMapping(Child, Database::"Copy Marker Line Source ori", Database::"Copy Marker Line Target ori", Database::"Copy Marker Source ori", false);
        Child.Code := 'BIFT-285L';
        Child.Modify(true);
        Commit();
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", CopyLib.MsgRequest(Mapping.Code, 'simulate'));
        CopyLib.MsgAssertSuccess(Response);
        Assert.IsTrue(Response.Get('counts', CountsToken), 'counts');
        Assert.IsTrue(CountsToken.AsObject().Get('mappings', MappingsToken), 'counts.mappings');
        Assert.IsTrue(MappingsToken.AsObject().Get(Mapping.Code, RootToken), 'Root keyed by code');
        Assert.IsTrue(MappingsToken.AsObject().Get(Child.Code, ChildToken), 'Child keyed by code');
        Assert.AreEqual(5, CopyLib.MsgTokenInt(RootToken, 'sourceMatched'), 'Root rows in scope');
        Assert.AreEqual(3, CopyLib.MsgTokenInt(ChildToken, 'sourceMatched'), 'Child rows in scope');
        Assert.AreEqual(5, CopyLib.MsgGetInt(Response, 'expectedCount'), 'expectedCount stays the root count');
        CopyLib.AssertTreeSample(Mapping.Code, Child.Code, 'simulate');
        Response := CopyLib.AssertTreeSample(Mapping.Code, Child.Code, 'trial');
        CopyLib.AssertTreeTrialPlan(Response, Child.Code, LineTarget.FieldNo("Parent No."));
        Assert.IsTrue(Target.IsEmpty(), 'Preview wrote no root rows');
        Assert.IsTrue(LineTarget.IsEmpty(), 'Preview wrote no child rows');
        Child.Get(Child.ID);
        Child.Delete(true);
        LineSource.DeleteAll();
        CopyLib.MsgCleanup();
    end;

    /// <summary>#285 AC8 and #360 AC1: a non-dispatcher Run above 5000 source rows answers UseEnqueue and writes nothing. Queue and Task share this branch; Foundation does not let this app stamp those sources, and a bare argument is Direct.</summary>
    [Test]
    procedure AC285_Run_Above5000Rows_UseEnqueue()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        Response: JsonObject;
    begin
        CopyLib.MsgSetup(Mapping, 5001);
        Mapping.Get(Mapping.ID);
        Response := CopyLib.MsgRunDirect(CopyLib.MsgConfirm(Mapping, 5001));
        CopyLib.MsgAssertRefused(Response, 'UseEnqueue');
        Assert.IsTrue(Target.IsEmpty(), 'UseEnqueue wrote nothing');
        CopyLib.MsgCleanup();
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
        CopyLib.MsgSetup(Mapping, 3);
        Source.Get(2);
        Source.Value := 'ZX-LEAK-TRIGGER-2';
        Source.Modify();
        Ids := CopyLib.MsgSourceIds();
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
            CopyLib.MsgAssertNoLeak(CopyLib.MsgDispatchText("Message Type ori"::"Orchestrator.CopyMapping.Preview", CopyLib.MsgRequest(Mapping.Code, Level)), Ids, 'Preview ' + Level);
        Mapping.Get(Mapping.ID);
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLib.MsgConfirm(Mapping, 3));
        CopyLib.MsgAssertSuccess(Response);
        CopyLib.MsgAssertNoLeak(CopyLib.MsgJsonText(Response), Ids, 'Run with a failing row');
        Assert.AreEqual(2, CopyLib.MsgGetCount(Response, 'inserted'), 'The two good rows are copied');
        RunId := CopyLib.MsgGetText(Response, 'runId');
        CopyLib.MsgAssertNoLeak(CopyLib.MsgDispatchText("Message Type ori"::"Orchestrator.CopyRun.Get", CopyLib.MsgRunIdRequest(RunId)), Ids, 'CopyRun.Get');
        // [WHEN] The same failing row runs through Enqueue and the job with On Error = Stop.
        Target.DeleteAll();
        Mapping.Get(Mapping.ID);
        Mapping."On Error" := Mapping."On Error"::Stop;
        Mapping.Modify(true);
        Commit();
        Mapping.Get(Mapping.ID);
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", CopyLib.MsgConfirm(Mapping, 3));
        CopyLib.MsgAssertSuccess(Response);
        CopyLib.MsgAssertNoLeak(CopyLib.MsgJsonText(Response), Ids, 'Enqueue');
        Assert.IsTrue(Evaluate(JobId, CopyLib.MsgGetText(Response, 'jobQueueEntryId')), 'Job id returned');
        Entry.Get(JobId);
        Entry.SetStatus(Entry.Status::"On Hold");
        Commit();
        ClearLastError();
        JobOk := Codeunit.Run(Codeunit::"Copy Table Job Queue ori", Entry);
        if not JobOk then
            CopyLib.MsgAssertNoLeak(GetLastErrorText() + GetLastErrorCallStack(), Ids, 'Job error text');
        Response := CopyLib.MsgRequest(Mapping.Code, '');
        Response.Add('last', 5);
        CopyLib.MsgAssertNoLeak(CopyLib.MsgDispatchText("Message Type ori"::"Orchestrator.CopyRun.Get", Response), Ids, 'CopyRun.Get after the job');
        // [THEN] No run or issue row and no persisted message holds a marker or SystemId.
        CopyRun.SetRange("Mapping ID", Mapping.ID);
        Assert.IsTrue(CopyRun.Count() >= 2, 'Run and job both recorded a run');
        if CopyRun.FindSet() then
            repeat
                CopyLib.NativeAssertSafe(CopyRun.ID);
                CopyLib.MsgAssertRunRowsSafe(CopyRun.ID, Ids);
            until CopyRun.Next() = 0;
        CopyLib.MsgAssertMessagesSafe(Since, Ids);
        if Entry.Get(JobId) then begin
            CopyLib.MsgAssertNoLeak(Entry."Error Message", Ids, 'Job Queue Entry error');
            Entry.SetStatus(Entry.Status::"On Hold");
            Entry.Delete(true);
        end;
        Commit();
        CopyLib.MsgCleanup();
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
        CopyLib.MsgSetup(Mapping, 2);
        Ids := CopyLib.MsgSourceIds();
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
            CopyLib.MsgAssertRowSafe(Row, Ids, 'Playbook Step Log');
        until StepLog.Next() = 0;
        Entry.SetRange("Object ID to Run", Codeunit::"Copy Table Job Queue ori");
        Entry.SetRange("Record ID to Process", Mapping.RecordId());
        Assert.AreEqual(1, Entry.Count(), 'The Enqueue step scheduled one job');
        Entry.FindFirst();
        Entry.SetStatus(Entry.Status::"On Hold");
        Entry.Delete(true);
        Lib.Cleanup(PlaybookTok);
        CopyLib.MsgCleanup();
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
        CopyLib.MsgSetup(Mapping, 1);
        Mapping.Get(Mapping.ID);
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLib.MsgConfirm(Mapping, 1));
        CopyLib.MsgAssertSuccess(Response);
        RunId := CopyLib.MsgGetText(Response, 'runId');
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
        Missing := CopyLib.MsgConfirm(Mapping, 1);
        Missing.Replace('code', 'BIFT-NOPE');
        Missing.Add('level', 'simulate');
        Response := CopyLib.MsgConfirm(Mapping, 1);
        Response.Add('level', 'simulate');
        Assert.AreEqual(CopyLib.MsgDispatchText("Message Type ori"::"Orchestrator.CopyMapping.Preview", Missing), CopyLib.MsgDispatchText("Message Type ori"::"Orchestrator.CopyMapping.Preview", Response), 'Preview: same answer as a missing mapping');
        Missing.Remove('level');
        Response.Remove('level');
        Assert.AreEqual(CopyLib.MsgDispatchText("Message Type ori"::"Orchestrator.CopyMapping.Run", Missing), CopyLib.MsgDispatchText("Message Type ori"::"Orchestrator.CopyMapping.Run", Response), 'Run: same answer as a missing mapping');
        Assert.AreEqual(CopyLib.MsgDispatchText("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", Missing), CopyLib.MsgDispatchText("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", Response), 'Enqueue: same answer as a missing mapping');
        Assert.AreEqual(CopyLib.MsgDispatchText("Message Type ori"::"Orchestrator.CopyRun.Get", CopyLib.MsgRunIdRequest(Format(CreateGuid(), 0, 4))), CopyLib.MsgDispatchText("Message Type ori"::"Orchestrator.CopyRun.Get", CopyLib.MsgRunIdRequest(RunId)), 'CopyRun.Get: same answer as a missing run');
        Assert.AreEqual(CopyLib.MsgDispatchText("Message Type ori"::"Orchestrator.CopyRun.Get", CopyLib.MsgLastRequest('BIFT-NOPE')), CopyLib.MsgDispatchText("Message Type ori"::"Orchestrator.CopyRun.Get", CopyLib.MsgLastRequest(Mapping.Code)), 'CopyRun.Get by code: same answer as a missing mapping');
        UnbindSubscription(Bound);
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", Missing);
        Assert.AreEqual('RecordNotFound', CopyLib.MsgGetText(Response, 'code'), 'The shared answer is NotFound');
        Assert.IsTrue(Target.IsEmpty(), 'SUPER user B wrote nothing');
        Assert.AreEqual(JobsBefore, Job.Count(), 'SUPER user B enqueued nothing');
        AccessControl.SetRange("User Security ID", UserB);
        AccessControl.DeleteAll();
        Commit();
        CopyLib.MsgCleanup();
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
        CopyLib.MsgSetup(Mapping, 1);
        Mapping.Get(Mapping.ID);
        Source.Init();
        Source."No." := 2;
        Source.Value := 'ZX-LEAK-PENDING';
        Source.Insert();
        CopyLib.MsgAssertRefused(CopyLib.MsgDispatchOmit("Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLib.MsgConfirm(Mapping, 2)), 'OpenTransaction');
        CopyLib.MsgAssertRefused(CopyLib.MsgDispatchOmit("Message Type ori"::"Orchestrator.CopyMapping.Preview", CopyLib.MsgRequest(Mapping.Code, 'trial')), 'OpenTransaction');
        Assert.IsTrue(Target.IsEmpty(), 'Nothing written');
        CopyLib.MsgCleanup();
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
        CopyLib.MsgSetup(Mapping, 1);
        Mapping.Get(Mapping.ID);
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLib.MsgConfirm(Mapping, 1));
        CopyLib.MsgAssertSuccess(Response);
        RunId := CopyLib.MsgGetText(Response, 'runId');
        Response := CopyLib.MsgDispatchOmit("Message Type ori"::"Orchestrator.CopyRun.Get", CopyLib.MsgRunIdRequest(RunId));
        CopyLib.MsgAssertSuccess(Response);
        Assert.IsTrue(CopyLib.MsgJsonText(Response).Contains(RunId), 'Run read by id under Omit Commit');
        Response := CopyLib.MsgDispatchOmit("Message Type ori"::"Orchestrator.CopyRun.Get", CopyLib.MsgLastRequest(Mapping.Code));
        CopyLib.MsgAssertSuccess(Response);
        Assert.IsTrue(CopyLib.MsgJsonText(Response).Contains(RunId), 'Run read by code under Omit Commit');
        CopyLib.MsgAssertNoLeak(CopyLib.MsgJsonText(Response), CopyLib.MsgSourceIds(), 'Omit Commit CopyRun.Get');
        CopyLib.MsgCleanup();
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
        CopyLib.MsgSetup(Mapping, 2);
        RunsBefore := CopyRun.Count();
        Levels.AddRange('schema', 'simulate', 'trial');
        foreach Level in Levels do begin
            Response := CopyLib.MsgDispatchOmit("Message Type ori"::"Orchestrator.CopyMapping.Preview", CopyLib.MsgRequest(Mapping.Code, Level));
            CopyLib.MsgAssertRefused(Response, 'OpenTransaction');
            CopyLib.MsgAssertNoLeak(CopyLib.MsgJsonText(Response), CopyLib.MsgSourceIds(), 'Omit Commit Preview ' + Level);
        end;
        Assert.AreEqual(RunsBefore, CopyRun.Count(), 'Preview under Omit Commit writes no run row');
        Assert.IsTrue(Target.IsEmpty(), 'Preview under Omit Commit writes no target row');
        CopyLib.MsgCleanup();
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
        CopyLib.MsgSetup(Mapping, 1);
        Mapping.Get(Mapping.ID);
        RunsBefore := CopyRun.Count();
        JobsBefore := Entry.Count();
        Response := CopyLib.MsgDispatchOmit("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", CopyLib.MsgConfirm(Mapping, 1));
        CopyLib.MsgAssertRefused(Response, 'OpenTransaction');
        CopyLib.MsgAssertNoLeak(CopyLib.MsgJsonText(Response), CopyLib.MsgSourceIds(), 'Omit Commit Enqueue');
        Assert.IsFalse(CopyLib.MsgJsonText(Response).Contains('jobQueueEntryId'), 'No job id under Omit Commit');
        Assert.AreEqual(JobsBefore, Entry.Count(), 'Enqueue under Omit Commit queues no job');
        Assert.AreEqual(RunsBefore, CopyRun.Count(), 'Enqueue under Omit Commit writes no run row');
        Assert.IsTrue(Target.IsEmpty(), 'Enqueue under Omit Commit writes no target row');
        CopyLib.MsgCleanup();
    end;

    /// <summary>#357 AC1/AC4: every response, history and persisted message reports lines 4/9/250, never cell values.</summary>
    [Test]
    procedure AC357_AC1_AC4_LineSamplesAndPrivacy()
    begin
        CopyLib.Samples357Scenario(250, 3, '4,9,250');
    end;

    /// <summary>#357 AC2: 25 failing lines retain an exact count and only the first twenty samples.</summary>
    [Test]
    procedure AC357_AC2_CapTwenty()
    begin
        CopyLib.Samples357Scenario(25, 25, '1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20');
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
        Assert.AreEqual(2, CopyLib.Exch354Int(Item, 'sourceFieldNo'), 'Original source field number');
        Assert.AreEqual('Value', CopyLib.MsgGetText(Item, 'sourceField'), 'Original source field name');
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
        CopyLib.Samples357Setup(Mapping, EntryNo, 2, 0);
        // Only line 2 fails on insertion; line 1 is rolled back with it.
        CopyLib.ExchFieldReplace357(EntryNo, 1, 3, 'X357_GOOD');
        Mapping."Run Insert Trigger" := true;
        Mapping.Modify(true);
        Commit();
        Since := CurrentDateTime();
        Sentinels.Add(LowerCase('X357_SOURCE_SENTINEL'));
        Sentinels.Add(LowerCase('X357_TARGET_SENTINEL'));
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", CopyLib.Exch354Request(Mapping, EntryNo, -1, 0));
        Version := CopyLib.Exch354Int(Response, 'version');
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLib.Exch354Request(Mapping, EntryNo, 2, Version));
        CopyLib.MsgAssertSuccess(Response);
        Response.Get('issues', Token);
        CopyLib.Samples357Assert(Token.AsArray(), 1, '2', false);
        Assert.IsTrue(Target.IsEmpty(), 'Earlier target row rolled back');
        CopyLib.MsgAssertNoLeak(CopyLib.MsgJsonText(Response) + GetLastErrorText(), Sentinels, 'Atomic write failure');
        Evaluate(CopyRun.ID, CopyLib.MsgGetText(Response, 'runId'));
        CopyLib.MsgAssertRunRowsSafe(CopyRun.ID, Sentinels);
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyRun.Get", CopyLib.MsgRunIdRequest(Format(CopyRun.ID, 0, 4)));
        CopyLib.MsgAssertNoLeak(CopyLib.MsgJsonText(Response), Sentinels, 'Write failure history');
        CopyLib.MsgAssertMessagesSafe(Since, Sentinels);
        CopyLib.ExchCleanup();
    end;

    /// <summary>#357 AC1/AC2/AC4: the same dispatcher paths and privacy checks run under Icelandic.</summary>
    [Test]
    procedure AC357_AC1_AC2_AC4_Icelandic()
    var
        SavedLanguage: Integer;
    begin
        SavedLanguage := GlobalLanguage();
        GlobalLanguage(1039);
        CopyLib.Samples357Scenario(250, 3, '4,9,250');
        CopyLib.Samples357Scenario(25, 25, '1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20');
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
        CopyLib.Samples357Setup(Mapping, EntryNo, 250, 3);
        Engine.SetDataExchEntry(EntryNo);
        Assert.AreEqual(250, Engine.AtomicSourceCount(Mapping), 'Seeded 250 distinct lines');
        Engine.SetDataExchEntry(0);
    end;

    /// <summary>#357 owned-tenant cleanup: removes only synthetic Data Exchange fixtures.</summary>
    [Test]
    procedure AC357_McpCleanup()
    begin
        CopyLib.ExchCleanup();
    end;

    /// <summary>
    /// #405 AC1: the aggregate Validation label on target field 3 is Purchase Header "No." validated against a blank record:
    /// a mapped number fails the number series manual check (real BC text captured here), in InsertOnly, and nothing is written.
    /// </summary>
    [Test]
    procedure AC405_AC1_InsertOnlyBlankKeyFailsManualNumberCheck()
    var
        Mapping: Record "Copy Table Mapping ori";
        PurchaseHeader: Record "Purchase Header";
        NoSeries: Codeunit "No. Series";
        Response: JsonObject;
        EntryNo: Integer;
        BlankRecordError: Text;
    begin
        CopyLib.Setup405(Mapping, EntryNo, false, Mapping."Conflict Mode"::InsertOnly);
        // The BC precondition: validating "No." on a new invoice runs the series manual check.
        PurchaseHeader.Init();
        PurchaseHeader."Document Type" := PurchaseHeader."Document Type"::Invoice;
        asserterror PurchaseHeader.Validate("No.", 'B405-NEW-1');
        BlankRecordError := GetLastErrorText();
        asserterror NoSeries.TestManual(Series405Tok);
        Assert.AreNotEqual('', BlankRecordError, 'Validate on a blank invoice fails');
        Assert.AreEqual(GetLastErrorText(), BlankRecordError, 'The failing BC precondition is the No. Series manual check');

        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLib.Request405(Mapping, EntryNo, 'B405-NEW-1'));
        CopyLib.AssertRunFailed405(Mapping, 3);
        Assert.IsFalse(PurchaseHeader.Get(PurchaseHeader."Document Type"::Invoice, 'B405-NEW-1'), 'Nothing is written');
        CopyLib.Cleanup405();
    end;

    /// <summary>#405 AC2: ModifyOnly with the number of an existing invoice validates the key against the stored header and updates only that invoice.</summary>
    [Test]
    procedure AC405_AC2_ModifyOnlyExistingNumberSucceeds()
    var
        Mapping: Record "Copy Table Mapping ori";
        PurchaseHeader: Record "Purchase Header";
        Other: Record "Purchase Header";
        Response: JsonObject;
        EntryNo: Integer;
        DocumentNo: Code[20];
    begin
        CopyLib.Setup405(Mapping, EntryNo, false, Mapping."Conflict Mode"::ModifyOnly);
        DocumentNo := CopyLib.CreateInvoice405();
        Other.SetRange("Your Reference", Reference405Tok);
        Assert.IsTrue(Other.IsEmpty(), 'No invoice carries the reference before the run');

        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLib.Request405(Mapping, EntryNo, DocumentNo));
        CopyLib.MsgAssertSuccess(Response);
        PurchaseHeader.Get(PurchaseHeader."Document Type"::Invoice, DocumentNo);
        Assert.AreEqual(Reference405Tok, PurchaseHeader."Your Reference", 'Existing invoice is modified');
        Assert.AreEqual(Series405Tok, PurchaseHeader."No. Series", 'Stored key is not re-entered as a manual number');
        Assert.AreEqual(1, Other.Count(), 'Only the intended invoice changes');
        CopyLib.Cleanup405();
    end;

    /// <summary>#405 AC2: InsertOnly with an explicit valid number succeeds when the series allows manual numbers (validation stays on).</summary>
    [Test]
    procedure AC405_AC2_InsertOnlyExplicitNumberManualSeries()
    var
        Mapping: Record "Copy Table Mapping ori";
        PurchaseHeader: Record "Purchase Header";
        Response: JsonObject;
        EntryNo: Integer;
    begin
        CopyLib.Setup405(Mapping, EntryNo, true, Mapping."Conflict Mode"::InsertOnly);
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLib.Request405(Mapping, EntryNo, 'B405-NEW-2'));
        CopyLib.MsgAssertSuccess(Response);
        PurchaseHeader.Get(PurchaseHeader."Document Type"::Invoice, 'B405-NEW-2');
        Assert.AreEqual(Reference405Tok, PurchaseHeader."Your Reference", 'Mapped field written');
        Assert.AreEqual('', PurchaseHeader."No. Series", 'Validated manual number clears the series');
        CopyLib.Cleanup405();
    end;

    /// <summary>#405 edge: ModifyOnly with an unknown number skips, InsertOnly with an existing number is refused as a duplicate; both write nothing.</summary>
    [Test]
    procedure AC405_ModifyOnlyUnknownAndInsertOnlyDuplicateWriteNothing()
    var
        Mapping: Record "Copy Table Mapping ori";
        PurchaseHeader: Record "Purchase Header";
        Response: JsonObject;
        EntryNo: Integer;
        DocumentNo: Code[20];
    begin
        CopyLib.Setup405(Mapping, EntryNo, false, Mapping."Conflict Mode"::ModifyOnly);
        DocumentNo := CopyLib.CreateInvoice405();
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLib.Request405(Mapping, EntryNo, 'B405-NONE'));
        CopyLib.MsgAssertSuccess(Response);
        Assert.IsFalse(PurchaseHeader.Get(PurchaseHeader."Document Type"::Invoice, 'B405-NONE'), 'ModifyOnly creates nothing');
        Mapping.Get(Mapping.ID);
        Mapping."Conflict Mode" := Mapping."Conflict Mode"::InsertOnly;
        Mapping.Modify(true);
        Commit();
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLib.Request405(Mapping, EntryNo, DocumentNo));
        CopyLib.AssertRunFailed405(Mapping, 0);
        PurchaseHeader.Get(PurchaseHeader."Document Type"::Invoice, DocumentNo);
        Assert.AreEqual('', PurchaseHeader."Your Reference", 'Existing invoice untouched');
        CopyLib.Cleanup405();
    end;

    /// <summary>#497: a new purchase invoice keeps the Document Date of the file, the due date follows it, and the run works with the copy permission sets.</summary>
    [Test]
    procedure AC497_InvoiceKeepsDocumentDateRestricted()
    var
        Mapping: Record "Copy Table Mapping ori";
        PurchaseHeader: Record "Purchase Header";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Response: JsonObject;
        EntryNo: Integer;
    begin
        Setup497(Mapping, EntryNo, Database::"Purchase Header", 'Invoice', false);
        AddLine497(EntryNo, 1, FileDate497(), FileDate497(), 'B405-497-1');
        Commit();
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetExactPermissionSet('BIFROST Full ori');
        LowerPermissions.AddPermissionSet('BIFROST API ori');
        LowerPermissions.AddPermissionSet('BIFROST Orchestr ori');
        LowerPermissions.AddPermissionSet('BIFROST CopyExec ori');
        LowerPermissions.AddPermissionSet('Copy Route Run ori');
        LowerPermissions.AddPermissionSet('D365 BASIC');
        LowerPermissions.AddPermissionSet('D365 PURCH DOC, EDIT');
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLib.Exch354Request(Mapping, EntryNo, 1, CopyLib.Exch354Scoped(Mapping.Version, EntryNo)));
        LowerPermissions.StopLoggingNAVPermissions();
        LowerPermissions.SetO365Full();
        CopyLib.MsgAssertSuccess(Response);
        PurchaseHeader.Get(PurchaseHeader."Document Type"::Invoice, 'B405-497-1');
        Assert.AreEqual(FileDate497(), PurchaseHeader."Posting Date", 'Posting Date');
        Assert.AreEqual(FileDate497(), PurchaseHeader."Document Date", 'Document Date from the file');
        Assert.AreEqual(CalcDate('<30D>', FileDate497()), PurchaseHeader."Due Date", 'Due date follows the document date');
        Cleanup497();
    end;

    /// <summary>#497: a credit memo keeps the Document Date and a mapped due date that the second validation would recalculate.</summary>
    [Test]
    procedure AC497_CreditMemoKeepsDocumentAndDueDate()
    var
        Mapping: Record "Copy Table Mapping ori";
        PurchaseHeader: Record "Purchase Header";
        Response: JsonObject;
        EntryNo: Integer;
    begin
        Setup497(Mapping, EntryNo, Database::"Purchase Header", 'Credit Memo', false);
        Rule497(Mapping, 24, 4, 5);
        Mapping.Get(Mapping.ID);
        AddLine497(EntryNo, 1, FileDate497(), FileDate497(), 'B497-CM1');
        CopyLib.ExchField(EntryNo, 'HDR', 1, 4, '', '', Format(FileDate497() + 7, 0, 9));
        Commit();
        Response := Run497(Mapping, EntryNo, 1);
        CopyLib.MsgAssertSuccess(Response);
        PurchaseHeader.Get(PurchaseHeader."Document Type"::"Credit Memo", 'B497-CM1');
        Assert.AreEqual(FileDate497(), PurchaseHeader."Document Date", 'Document Date from the file');
        Assert.AreEqual(FileDate497() + 7, PurchaseHeader."Due Date", 'Mapped due date');
        Cleanup497();
    end;

    /// <summary>
    /// #497: a sales order numbered by the insert trigger keeps the Document Date. With Link Doc. Date To Posting Date on, that trigger
    /// replaces it with the posting date. The order has no customer, which keeps the case to the header's own trigger.
    /// </summary>
    [Test]
    procedure AC497_SalesOrderKeepsDocumentDate()
    var
        Mapping: Record "Copy Table Mapping ori";
        SalesHeader: Record "Sales Header";
        SalesSetup: Record "Sales & Receivables Setup";
        Response: JsonObject;
        EntryNo: Integer;
        WasLinked: Boolean;
    begin
        Setup497(Mapping, EntryNo, Database::"Sales Header", 'Order', false);
        AddLine497(EntryNo, 1, FileDate497(), FileDate497() - 3, 'B497-SO1');
        SalesSetup.Get();
        WasLinked := SalesSetup."Link Doc. Date To Posting Date";
        SalesSetup."Link Doc. Date To Posting Date" := true;
        SalesSetup.Modify();
        Commit();
        Response := Run497(Mapping, EntryNo, 1);
        SalesSetup.Get();
        SalesSetup."Link Doc. Date To Posting Date" := WasLinked;
        SalesSetup.Modify();
        Commit();
        CopyLib.MsgAssertSuccess(Response);
        SalesHeader.SetRange("Document Type", SalesHeader."Document Type"::Order);
        SalesHeader.SetRange("Your Reference", 'B497-SO1');
        Assert.IsTrue(SalesHeader.FindFirst(), 'Order created');
        Assert.AreEqual(FileDate497(), SalesHeader."Posting Date", 'Posting Date');
        Assert.AreEqual(FileDate497() - 3, SalesHeader."Document Date", 'Document Date from the file');
        Assert.AreEqual(CalcDate('<30D>', FileDate497() - 3), SalesHeader."Due Date", 'Due date follows the document date');
        Cleanup497();
    end;

    /// <summary>#497 empty value: the insert trigger still fills in its default Document Date.</summary>
    [Test]
    procedure AC497_EmptyDocumentDateGivesTriggerDefault()
    var
        Mapping: Record "Copy Table Mapping ori";
        PurchaseHeader: Record "Purchase Header";
        Response: JsonObject;
        EntryNo: Integer;
    begin
        Setup497(Mapping, EntryNo, Database::"Purchase Header", 'Invoice', false);
        AddLine497(EntryNo, 1, FileDate497(), 0D, 'B405-497-2');
        Commit();
        Response := Run497(Mapping, EntryNo, 1);
        CopyLib.MsgAssertSuccess(Response);
        PurchaseHeader.Get(PurchaseHeader."Document Type"::Invoice, 'B405-497-2');
        Assert.AreEqual(FileDate497(), PurchaseHeader."Posting Date", 'Posting Date');
        Assert.AreEqual(WorkDate(), PurchaseHeader."Document Date", 'Trigger default');
        Cleanup497();
    end;

    /// <summary>#497: without the insert trigger the mapped values are written as before.</summary>
    [Test]
    procedure AC497_WithoutInsertTriggerUnchanged()
    var
        Mapping: Record "Copy Table Mapping ori";
        PurchaseHeader: Record "Purchase Header";
        Response: JsonObject;
        EntryNo: Integer;
    begin
        Setup497(Mapping, EntryNo, Database::"Purchase Header", 'Invoice', false);
        Mapping."Run Insert Trigger" := false;
        Mapping.Modify(true);
        Mapping.Get(Mapping.ID);
        AddLine497(EntryNo, 1, FileDate497(), FileDate497(), 'B405-497-3');
        Commit();
        Response := Run497(Mapping, EntryNo, 1);
        CopyLib.MsgAssertSuccess(Response);
        PurchaseHeader.Get(PurchaseHeader."Document Type"::Invoice, 'B405-497-3');
        Assert.AreEqual(FileDate497(), PurchaseHeader."Document Date", 'Document Date');
        Cleanup497();
    end;

    /// <summary>#497 refusal: a later row that fails in an atomic run also rolls back the restored first row.</summary>
    [Test]
    procedure AC497_AtomicFailingRowLeavesNothing()
    var
        Mapping: Record "Copy Table Mapping ori";
        PurchaseHeader: Record "Purchase Header";
        EntryNo: Integer;
    begin
        Setup497(Mapping, EntryNo, Database::"Purchase Header", 'Invoice', true);
        AddLine497(EntryNo, 1, FileDate497(), FileDate497(), 'B405-497-4');
        AddLine497(EntryNo, 2, FileDate497(), FileDate497(), 'B405-497-4');
        Commit();
        Run497(Mapping, EntryNo, 2);
        CopyLib.AssertRunFailed405(Mapping, 0);
        Assert.IsFalse(PurchaseHeader.Get(PurchaseHeader."Document Type"::Invoice, 'B405-497-4'), 'Nothing is left behind');
        Cleanup497();
    end;

    local procedure FileDate497(): Date
    begin
        exit(WorkDate() - 20);
    end;

    local procedure Run497(Mapping: Record "Copy Table Mapping ori"; EntryNo: Integer; Lines: Integer): JsonObject
    begin
        exit(CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLib.Exch354Request(Mapping, EntryNo, Lines, CopyLib.Exch354Scoped(Mapping.Version, EntryNo))));
    end;

    /// <summary>Columns: 1 posting date, 2 document date, 3 document number, 4 due date. Rules: type, number, partner, dates, payment terms.</summary>
    local procedure Setup497(var Mapping: Record "Copy Table Mapping ori"; var EntryNo: Integer; TableNo: Integer; DocumentType: Text; Atomic: Boolean)
    var
        Vendor: Record Vendor;
        PaymentTerms: Record "Payment Terms";
        Rule: Record "Copy Field Rule ori";
        PartnerNo: Code[20];
    begin
        Cleanup497();
        PaymentTerms.Init();
        PaymentTerms.Code := 'B497-30D';
        Evaluate(PaymentTerms."Due Date Calculation", '<30D>');
        PaymentTerms.Insert();
        if TableNo = Database::"Purchase Header" then begin
            Vendor.SetRange(Blocked, Vendor.Blocked::" ");
            Vendor.FindFirst();
            PartnerNo := Vendor."No.";
        end;
        CopyLib.ExchCreateDef('T353X497', false, 'HDR', 4);
        EntryNo := CopyLib.ExchNewEntry('T353X497', false);
        CopyLib.ExchMapping(Mapping, 'T497', 'T353X497', 'HDR');
        Mapping.Validate("Destination Table ID", TableNo);
        Mapping."Match Strategy" := Mapping."Match Strategy"::PrimaryKey;
        Mapping."Match Fields" := '';
        Mapping."Conflict Mode" := Mapping."Conflict Mode"::InsertOnly;
        Mapping."Validate Fields" := true;
        Mapping."Run Insert Trigger" := true;
        Mapping.Atomic := Atomic;
        Mapping.Modify(true);
        Constant497(Mapping, 1, DocumentType, 1, true);
        if PartnerNo <> '' then
            Constant497(Mapping, 2, PartnerNo, 2, true);
        // The sales order takes its number from the series and is found by Your Reference.
        if TableNo = Database::"Purchase Header" then begin
            Rule497(Mapping, 3, 3, 1);
            Rule.Get(Mapping.ID, 3);
            Rule."Validate Field" := Rule."Validate Field"::No;
            Rule.Modify(true);
        end else
            Rule497(Mapping, 11, 3, 1);
        Rule497(Mapping, 20, 1, 3);
        Rule497(Mapping, 99, 2, 3);
        Constant497(Mapping, 23, PaymentTerms.Code, 4, true);
        Mapping.Get(Mapping.ID);
    end;

    local procedure Rule497(Mapping: Record "Copy Table Mapping ori"; FieldNo: Integer; ColumnNo: Integer; SequenceNo: Integer)
    var
        Rule: Record "Copy Field Rule ori";
    begin
        Rule.Init();
        Rule."Mapping ID" := Mapping.ID;
        Rule."Destination Field ID" := FieldNo;
        Rule."Source Field ID" := ColumnNo;
        if not (FieldNo in [3, 11]) then begin
            Rule.Transform := Rule.Transform::Parse;
            Rule."Empty Handling" := Rule."Empty Handling"::Blank;
        end;
        Rule."Sequence No." := SequenceNo;
        Rule.Insert(true);
    end;

    local procedure Constant497(Mapping: Record "Copy Table Mapping ori"; FieldNo: Integer; Value: Text; SequenceNo: Integer; Validate: Boolean)
    var
        Rule: Record "Copy Field Rule ori";
    begin
        Rule.Init();
        Rule."Mapping ID" := Mapping.ID;
        Rule."Destination Field ID" := FieldNo;
        Rule.Transform := Rule.Transform::Constant;
        Rule."Argument 1" := CopyStr(Value, 1, MaxStrLen(Rule."Argument 1"));
        Rule."Sequence No." := SequenceNo;
        if not Validate then
            Rule."Validate Field" := Rule."Validate Field"::No;
        Rule.Insert(true);
    end;

    local procedure AddLine497(EntryNo: Integer; LineNo: Integer; PostingDate: Date; DocumentDate: Date; DocumentNo: Text)
    begin
        CopyLib.ExchField(EntryNo, 'HDR', LineNo, 1, '', '', Format(PostingDate, 0, 9));
        CopyLib.ExchField(EntryNo, 'HDR', LineNo, 2, '', '', Format(DocumentDate, 0, 9));
        CopyLib.ExchField(EntryNo, 'HDR', LineNo, 3, '', '', DocumentNo);
    end;

    local procedure Cleanup497()
    var
        PurchaseHeader: Record "Purchase Header";
        SalesHeader: Record "Sales Header";
        PaymentTerms: Record "Payment Terms";
    begin
        CopyLib.ExchCleanup();
        PurchaseHeader.SetFilter("No.", 'B405-497-*|B497-*');
        PurchaseHeader.DeleteAll(true);
        SalesHeader.SetFilter("Your Reference", 'B497-*');
        SalesHeader.DeleteAll(true);
        if PaymentTerms.Get('B497-30D') then
            PaymentTerms.Delete();
        Commit();
    end;
}
