namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;
using System.Environment;
using System.IO;
using System.Reflection;
using System.Threading;
using System.Utilities;

/// <summary>Copies typed AL values atomically or in isolated batches; public results contain aggregates only.</summary>
codeunit 10035624 "Internal Copy Table ori" implements "Copy Table Data Transfer ori"
{
    Access = Internal;
    SingleInstance = true;

    trigger OnRun()
    begin
        if not Armed then
            CopyMsgCommon.RaiseCode('NotFound', '');
        Armed := false;
        case WorkMode of
            'open':
                OpenRun();
            'time':
                StampCopyTime();
            else
                ExecuteWork();
        end;
    end;

    var
        WorkMapping: Record "Copy Table Mapping ori";
        // The mapping that writes the current row: the run's own mapping, or the route target.
        EntryMapping: Record "Copy Table Mapping ori";
        TempColumn: Record "Copy Column Buffer ori" temporary;
        CopyTableEvents: Codeunit "Copy Table Events ori";
        MappingCheck: Codeunit "Copy Mapping Check ori";
        CopyMsgCommon: Codeunit "Copy Msg Common ori";
        Parameters: Codeunit "Copy Parameters ori";
        Deletes: Codeunit "Copy Delete Registry ori";
        RouteMgt: Codeunit "Copy Route Mgt ori";
        ColumnRef: RecordRef;
        PostingRead: Boolean;
        WorkRows: List of [Guid];
        WorkRunId: Guid;
        // #498: the checkpoint of the run that mode 'open' created or resumed.
        WorkCheckpoint: Guid;
        WorkVersion: Integer;
        WorkMode: Text[10];
        Armed: Boolean;
        PreviewAllowsBlocked: Boolean;
        PreviewSample: Integer;
        HasAtomicOverride: Boolean;
        AtomicOverride: Boolean;
        HasOnErrorOverride: Boolean;
        OnErrorOverride: Enum "Copy On Error ori";
        BatchSizeOverride: Integer;
        SkipCurrentRow: Boolean;
        DataExchEntryNo: Integer;
        JobQueueEntryId: Guid;
        WorkInserted: Integer;
        WorkModified: Integer;
        WorkSkipped: Integer;
        LastInsertedCount: Integer;
        LastModifiedCount: Integer;
        LastUnchangedCount: Integer;
        FailureCode: Enum "Copy Issue Code ori";
        FailureTarget: Integer;
        FailureSource: Integer;
        FailureLine: Integer;
        FailureRoutes: List of [Integer];
        // #410: the route target that wrote when the row failed; empty for a mapping that runs on its own.
        FailureMapping: Guid;
        LoggedTables: List of [Integer];
        InGroupWrite: Boolean;
        WriteLeakArmed: Boolean;
        DeferKeyValidation: Boolean;
        DeferredKeyTargets: List of [Integer];
        DeferredKeySources: List of [Integer];
        RuleTargets: List of [Integer];
        RuleSources: List of [Integer];
        RuleValidates: List of [Boolean];
        IssueLineTxt: Label '%1 (mapping %2, %3): %4 row(s)', Comment = '%1 = issue name, %2 = mapping code, %3 = target and source fields, %4 = count, is-IS=%1 (vörpun %2, %3): %4 færslur';
        IssueLinesTxt: Label ', lines %1', Comment = '%1 = up to 20 line numbers, is-IS=, línur %1';
        GroupTrialFailedErr: Label 'The atomic copy failed its trial pass and wrote nothing. The reason from Business Central is left out because it can contain values from the row. To see it, enter the same value in the named field in Business Central. Issues: %1.', Comment = '%1 = aggregate issues, is-IS=Heildarafritunin féll á prófun og engu var skrifað. Skýringu Business Central er sleppt þar sem hún getur innihaldið gildi úr færslunni. Til að sjá hana skaltu slá sama gildi inn í tilgreinda reitinn í Business Central. Vandamál: %1.';
        WriteLeakErr: Label 'The atomic copy write failed and was rolled back: %1 (mapping %2, %3). The reason from Business Central is left out because it can contain values from the row. To see it, enter the same value in the named field in Business Central.', Comment = '%1 = issue name, %2 = mapping code, %3 = target and source fields, is-IS=Heildarskriftin mistókst og var afturkölluð: %1 (vörpun %2, %3). Skýringu Business Central er sleppt þar sem hún getur innihaldið gildi úr færslunni. Til að sjá hana skaltu slá sama gildi inn í tilgreinda reitinn í Business Central.';
        TargetTableTxt: Label 'target %1', Comment = '%1 = target table caption, is-IS=markmið %1';
        TargetFieldTxt: Label 'target %1, %2 (field %3)', Comment = '%1 = target table caption, %2 = field caption, %3 = field no., is-IS=markmið %1, %2 (reitur %3)';
        SourceFieldTxt: Label ', source %1, %2 (field %3)', Comment = '%1 = source table caption, %2 = field caption, %3 = field no., is-IS=, uppruni %1, %2 (reitur %3)';
        SourceColumnTxt: Label ', source column %1 (column %2)', Comment = '%1 = data exchange column name, %2 = column no., is-IS=, upprunadálkur %1 (dálkur %2)';
        SourceColumnNoTxt: Label ', source column %1', Comment = '%1 = column no., is-IS=, upprunadálkur %1';
        IssueEntryTxt: Label ', entry %1', Comment = '%1 = Data Exch. entry no., is-IS=, færsla %1';
        IssueTargetTxt: Label ', target mapping %1', Comment = '%1 = mapping code, is-IS=, skotmarksvörpun %1';
        IssueRoutesTxt: Label ', routes %1', Comment = '%1 = route numbers, is-IS=, leiðir %1';
        RouteRowTxt: Label 'entry %1 line %2 routes %3', Locked = true;
        VersionTok: Label 'ORI-VERSION=', Locked = true;
        EntryTok: Label 'ORI-ENTRY=', Locked = true;

    /// <summary>Raises the released pre-transfer event.</summary>
    procedure StartDataTransfer(var Progress: Codeunit "Copy Table Progress Dialog ori")
    begin
        CopyTableEvents.BeforeUsingTableMapping(Progress);
    end;

    /// <summary>Runs one mapping without opening dialogs or exposing row values.</summary>
    procedure TransferTableData(var TableMapping: Record "Copy Table Mapping ori"; var Progress: Codeunit "Copy Table Progress Dialog ori"; UpdateCopyCount: Boolean)
    var
        CopyRun: Record "Copy Table Run ori";
        EmptyId: Guid;
    begin
        Execute(TableMapping.ID, EmptyId, false, CopyRun);
        LastInsertedCount := CopyRun.Inserted;
        LastModifiedCount := CopyRun.Modified;
        LastUnchangedCount := CopyRun.Skipped;
        TableMapping.Get(TableMapping.ID);
        if CopyRun.Status <> CopyRun.Status::Completed then
            RaiseCode(CopyRun."Issue Code");
        OnAfterTransferTableData(TableMapping);
    end;

    /// <summary>Returns aggregate counts from the last released transfer call.</summary>
    internal procedure GetLastCounts(var Inserted: Integer; var Modified: Integer; var Unchanged: Integer)
    begin
        Inserted := LastInsertedCount;
        Modified := LastModifiedCount;
        Unchanged := LastUnchangedCount;
    end;

    /// <summary>Starts or resumes a native run. OmitCommit is refused before any write.</summary>
    internal procedure Execute(MappingId: Guid; ResumeId: Guid; OmitCommit: Boolean; var CopyRun: Record "Copy Table Run ori")
    var
        Mapping: Record "Copy Table Mapping ori";
        Rows: List of [Guid];
        LastSource: Guid;
        Code: Enum "Copy Issue Code ori";
        TargetNo: Integer;
        SourceNo: Integer;
        LockTries: Integer;
        ExpectedVersion: Integer;
    begin
        if OmitCommit or Database.IsInWriteTransaction() then
            RaiseCode(Code::OpenTransaction);
        // CheckStart locks and rechecks the header in its isolated scope.
        // No boolean Codeunit.Run may be nested under a caller-held write lock.
        // #498: the row limit is therefore counted without a lock here; WriteAtomic counts again under the mapping's isolation.
        PostingRead := false;
        PreviewAllowsBlocked := false;
        // The version of the first try applies to every try: a mapping that changes during the wait is refused, not copied.
        ExpectedVersion := -1;
        while StartLocked(MappingId, ExpectedVersion, Mapping) do
            // #498: a run in batches waits for the lock; an atomic run is never repeated here.
            if EffectiveAtomic(Mapping) or not WaitForLock(LockTries) then
                RaiseCode(Code::RecordLocked);
        if HasOnErrorOverride then
            Mapping."On Error" := OnErrorOverride;
        if BatchSizeOverride > 0 then
            Mapping."Batch Size" := BatchSizeOverride;
        Mapping.Atomic := EffectiveAtomic(Mapping);
        MappingCheck.CheckPostingConfiguration(Mapping);
        CheckAtomicLimit(Mapping);
        if Mapping.Atomic and HasOnErrorOverride and (OnErrorOverride = OnErrorOverride::SkipRow) then
            CopyMsgCommon.RaiseCode('InvalidParameter', '');
        LockTries := 0;
        while OpenRunLocked(Mapping, ResumeId, CopyRun, LastSource) do
            if Mapping.Atomic or not WaitForLock(LockTries) then
                RaiseCode(Code::RecordLocked);
        if Mapping.Atomic then begin
            ExecuteAtomic(Mapping, CopyRun);
            exit;
        end;
        while LoadRunBatch(Mapping, CopyRun, LastSource, Rows) do begin
            if RunWork(Mapping, CopyRun, Rows, 'run', Code, TargetNo, SourceNo) then begin
                // The work scope has already saved the counts and the checkpoint.
                CopyRun.Get(CopyRun.ID);
                LastSource := Rows.Get(Rows.Count());
            end else begin
                CopyRun.Get(CopyRun.ID);
                if StopsRun(Code) then begin
                    CopyRun.Status := CopyRun.Status::Stopped;
                    CopyRun."Issue Code" := Code;
                    AddIssue(CopyRun.ID, Code, TargetNo, SourceNo);
                end else
                    if Mapping."On Error" = Mapping."On Error"::SkipRow then
                        ProcessRowsSeparately(Mapping, CopyRun, Rows, LastSource)
                    else begin
                        CopyRun.Status := CopyRun.Status::Failed;
                        CopyRun.Failed += 1;
                        CopyRun."Issue Code" := Code;
                        AddIssue(CopyRun.ID, Code, TargetNo, SourceNo);
                    end;
                CopyRun.Modify();
                Commit();
            end;
            if CopyRun.Status <> CopyRun.Status::Running then
                exit;
            OnAfterCopyBatch(MappingId, CopyRun.ID, CopyRun.Batches);
        end;
        if CopyRun.Status <> CopyRun.Status::Running then
            exit;
        Clear(Rows);
        if not RunWork(Mapping, CopyRun, Rows, 'finish', Code, TargetNo, SourceNo) then begin
            CopyRun.Get(CopyRun.ID);
            CopyRun.Status := CopyRun.Status::Stopped;
            CopyRun."Issue Code" := Code;
            AddIssue(CopyRun.ID, Code, TargetNo, SourceNo);
            CopyRun.Modify();
            Commit();
        end;
        CopyRun.Get(CopyRun.ID);
    end;

    /// <summary>#498: creates or resumes the run row in its own scope, so a lock leaves no half-open run. WorkRunId is empty for a new run.</summary>
    local procedure OpenRun()
    var
        CopyRun: Record "Copy Table Run ori";
        RunningRun: Record "Copy Table Run ori";
        Checkpoint: Record "Copy Key Map ori";
        RunningIds: List of [Guid];
        RunningId: Guid;
        EmptyId: Guid;
        Code: Enum "Copy Issue Code ori";
    begin
        // This codeunit is single instance: a new run must not start at the checkpoint of an earlier resume.
        Clear(WorkCheckpoint);
        PurgeStaleKeyMapRows(WorkMapping);
        // #519: no table lock. An open group of another mapping has an uncommitted row here. Find the Running runs of this
        // mapping without waiting, then lock each one by its key and check it again.
        RunningRun.ReadIsolation := IsolationLevel::ReadUncommitted;
        RunningRun.SetCurrentKey("Mapping ID", Status);
        RunningRun.SetRange("Mapping ID", WorkMapping.ID);
        RunningRun.SetRange(Status, RunningRun.Status::Running);
        RunningRun.SetLoadFields(ID);
        if RunningRun.FindSet() then
            repeat
                RunningIds.Add(RunningRun.ID);
            until RunningRun.Next() = 0;
        CopyRun.ReadIsolation := IsolationLevel::UpdLock;
        foreach RunningId in RunningIds do
            if CopyRun.Get(RunningId) then
                if (CopyRun."Mapping ID" = WorkMapping.ID) and (CopyRun.Status = CopyRun.Status::Running) then begin
                    // Check ownership before recovery updates SystemModifiedBy.
                    if (CopyRun.ID = WorkRunId) and (CopyRun.SystemModifiedBy <> MappingCheck.GetCallerUserSecurityId()) then
                        RaiseCode(Code::NotFound);
                    if IsRunSessionActive(CopyRun) then
                        CopyMsgCommon.RaiseActiveRunBlocked();
                    // A closed session cannot return to this run. Keep its committed checkpoint.
                    CopyRun.Status := CopyRun.Status::Stopped;
                    CopyRun.Modify();
                end;
        CopyRun.Reset();
        if IsNullGuid(WorkRunId) then begin
            CopyRun.Init();
            CopyRun.ID := CreateGuid();
            CopyRun."Mapping ID" := WorkMapping.ID;
            CopyRun.Version := WorkMapping.Version;
            CopyRun.Atomic := WorkMapping.Atomic;
            // #282 D4: keep the switches this run uses, so run history does not report later mapping edits.
            CopyRun."Validate Fields" := WorkMapping."Validate Fields";
            CopyRun."Run Insert Trigger" := WorkMapping."Run Insert Trigger";
            CopyRun."Run Modify Trigger" := WorkMapping."Run Modify Trigger";
            CopyRun."Source Table ID" := WorkMapping."Source Table ID";
            CopyRun."Destination Table ID" := WorkMapping."Destination Table ID";
            // #354 scope 6: run history records which Data Exch. entry the run read (an integer, not data).
            if MappingCheck.IsDataExch(WorkMapping) then
                CopyRun."Data Exch. Entry No." := DataExchEntryNo;
            // #356 (ruling 7832189086 point 1): a queued job stamps its Job Queue Entry ID so CopyRun.Get can find the run.
            CopyRun."Job Queue Entry ID" := JobQueueEntryId;
            CopyRun."Started At" := CurrentDateTime();
            CopyRun.Status := CopyRun.Status::Running;
            SetRunSession(CopyRun);
            CopyRun.Insert();
            if not WorkMapping.Atomic then
                InitCheckpoint(WorkMapping.ID, CopyRun.ID);
        end else begin
            if not CopyRun.Get(WorkRunId) then
                RaiseCode(Code::NotFound);
            if (CopyRun."Mapping ID" <> WorkMapping.ID) or (CopyRun.SystemModifiedBy <> MappingCheck.GetCallerUserSecurityId()) then
                RaiseCode(Code::NotFound);
            if CopyRun.Atomic or WorkMapping.Atomic then
                CopyMsgCommon.RaiseResumeBlocked();
            if not (CopyRun.Status in [CopyRun.Status::Failed, CopyRun.Status::Stopped]) then
                CopyMsgCommon.RaiseResumeBlocked();
            if CopyRun.Version <> WorkMapping.Version then
                RaiseCode(Code::VersionChanged);
            if not Checkpoint.Get(WorkMapping.ID, EmptyId) then
                RaiseCode(Code::NotFound);
            if Checkpoint."Run ID" <> CopyRun.ID then
                RaiseCode(Code::NotFound);
            WorkCheckpoint := Checkpoint.Checkpoint;
            CopyRun.Status := CopyRun.Status::Running;
            CopyRun."Issue Code" := Code::None;
            SetRunSession(CopyRun);
            CopyRun.Modify();
        end;
        WorkRunId := CopyRun.ID;
    end;

    /// <summary>#498: opens the run. True when another session holds the lock; every other refusal is raised unchanged.</summary>
    local procedure OpenRunLocked(Mapping: Record "Copy Table Mapping ori"; ResumeId: Guid; var CopyRun: Record "Copy Table Run ori"; var LastSource: Guid): Boolean
    var
        Runner: Codeunit "Internal Copy Table ori";
        NoRows: List of [Guid];
        ErrorText: Text;
    begin
        CopyMsgCommon.ClearRaisedCode();
        Runner.Prepare(Mapping, ResumeId, Mapping.Version, NoRows, 'open');
        ClearLastError();
        if Runner.Run() then begin
            Runner.GetOpenedRun(CopyRun, LastSource);
            exit(false);
        end;
        if CopyMsgCommon.IsLockCode(GetLastErrorCode()) then begin
            ClearLastError();
            exit(true);
        end;
        if CopyMsgCommon.RaisedCode() <> '' then
            CopyMsgCommon.RaiseCode(CopyMsgCommon.RaisedCode(), '');
        ErrorText := GetLastErrorText();
        Error(ErrorText);
    end;

    /// <summary>Returns the run row and the checkpoint of the last 'open' scope.</summary>
    internal procedure GetOpenedRun(var CopyRun: Record "Copy Table Run ori"; var LastSource: Guid)
    begin
        CopyRun.Get(WorkRunId);
        LastSource := WorkCheckpoint;
    end;

    /// <summary>#498: runs one isolated scope of a run in batches. A deadlock or lock timeout rolls the scope back and is tried again; each try checks version, Blocked and policy again.</summary>
    local procedure RunWork(Mapping: Record "Copy Table Mapping ori"; CopyRun: Record "Copy Table Run ori"; Rows: List of [Guid]; Mode: Text[10]; var Code: Enum "Copy Issue Code ori"; var TargetNo: Integer; var SourceNo: Integer): Boolean
    var
        Runner: Codeunit "Internal Copy Table ori";
        TryRows: List of [Guid];
        RowId: Guid;
        RuntimeCode: Text;
        Inserted: Integer;
        Modified: Integer;
        Skipped: Integer;
        LockTries: Integer;
    begin
        repeat
            // Mode 'load' replaces the list it is given, so every try gets its own copy.
            Clear(TryRows);
            foreach RowId in Rows do
                TryRows.Add(RowId);
            Runner.Prepare(Mapping, CopyRun.ID, CopyRun.Version, TryRows, Mode);
            ClearLastError();
            if Runner.Run() then begin
                if Mode = 'run' then
                    Runner.GetWorkResult(Inserted, Modified, Skipped, Code, TargetNo, SourceNo);
                exit(true);
            end;
            RuntimeCode := GetLastErrorCode();
            Runner.GetWorkResult(Inserted, Modified, Skipped, Code, TargetNo, SourceNo);
            Code := Classify(RuntimeCode, Code);
            ClearLastError();
            if Code <> Code::RecordLocked then
                exit(false);
        until not WaitForLock(LockTries);
        // A lock is not about one field.
        TargetNo := 0;
        SourceNo := 0;
        exit(false);
    end;

    /// <summary>#498: pauses 1, 2 and 4 seconds before the three extra tries; false when they are used up.</summary>
    local procedure WaitForLock(var LockTries: Integer): Boolean
    begin
        if LockTries >= 3 then
            exit(false);
        LockTries += 1;
        Sleep(500 * Power(2, LockTries));
        exit(true);
    end;

    /// <summary>Codes that end a run in batches as Stopped, also under SkipRow.</summary>
    local procedure StopsRun(Code: Enum "Copy Issue Code ori"): Boolean
    begin
        exit(Code in [Code::NotFound, Code::Blocked, Code::VersionChanged, Code::Policy, Code::ClassificationDowngrade, Code::SetupModeRequired, Code::ForegroundOnly, Code::RecordLocked]);
    end;

    /// <summary>Overrides atomicity for the next operation; callers reset this after execution.</summary>
    internal procedure SetAtomicOverride(Present: Boolean; Value: Boolean)
    begin
        HasAtomicOverride := Present;
        AtomicOverride := Value;
    end;

    /// <summary>Data Exchange is always atomic, otherwise the request overrides the mapping.</summary>
    internal procedure EffectiveAtomic(Mapping: Record "Copy Table Mapping ori"): Boolean
    begin
        if MappingCheck.IsDataExch(Mapping) then
            exit(true);
        if HasAtomicOverride then
            exit(AtomicOverride);
        exit(Mapping.Atomic);
    end;

    /// <summary>Reads the configured atomic bound without creating setup or writing data.</summary>
    internal procedure AtomicMaxRows(): Integer
    var
        Setup: Record "Scheduler Setup ori";
    begin
        Setup.SetLoadFields("Atomic Max Rows");
        if Setup.Get() then
            if Setup."Atomic Max Rows" > 0 then
                exit(Setup."Atomic Max Rows");
        exit(100000);
    end;

    /// <summary>Counts filtered logical source rows, including one row per Data Exchange line.</summary>
    internal procedure AtomicSourceCount(Mapping: Record "Copy Table Mapping ori"): Integer
    var
        Source: RecordRef;
        Count: Integer;
    begin
        if not MappingCheck.IsDataExch(Mapping) then begin
            Mapping.GetRecRefWithFilters(Source);
        MappingCheck.SetSourceIsolation(Mapping, Source, not PostingRead);
            Count := Source.Count();
            Source.Close();
            exit(Count);
        end;
        CheckDataExchEntry(Mapping);
        exit(CountDataExchLines(Mapping));
    end;

    /// <summary>#379: counts the entry's lines in one ordered pass that reads only Line No.; no query per line.</summary>
    local procedure CountDataExchLines(Mapping: Record "Copy Table Mapping ori") Count: Integer
    var
        DataExchField: Record "Data Exch. Field";
        LastLine: Integer;
        HasLast: Boolean;
    begin
        LastLine := 0;
        HasLast := false;
        DataExchField.SetLoadFields("Line No.");
        DataExchField.SetRange("Data Exch. No.", DataExchEntryNo);
        DataExchField.SetRange("Data Exch. Line Def Code", Mapping."Data Exch. Line Def Code");
        if DataExchField.FindSet() then
            repeat
                if not HasLast or (DataExchField."Line No." <> LastLine) then begin
                    Count += 1;
                    LastLine := DataExchField."Line No.";
                    HasLast := true;
                end;
            until DataExchField.Next() = 0;
    end;

    /// <summary>Rechecks the bound before a foreground or queued run writes anything.</summary>
    internal procedure CheckAtomicLimit(Mapping: Record "Copy Table Mapping ori")
    begin
        if EffectiveAtomic(Mapping) then
            if AtomicSourceCount(Mapping) > AtomicMaxRows() then
                RaiseCode(FailureCode::AtomicLimit);
    end;

    /// <summary>
    /// Runs an atomic copy inside the caller's write transaction (issue #361, Commit After Step group under Omit Commit).
    /// It never commits and never calls a boolean Codeunit.Run, because that is a runtime error after an earlier group
    /// member has written. The trial pass runs in-process, row by row in a TryFunction that writes nothing, and every
    /// issue is aggregated (code, field numbers, count; no values) into one raised error before any target row is written.
    /// The write pass calls the work directly (a TryFunction cannot write inside the open group transaction). A trigger
    /// or Validate error is classified (code and field numbers, no values) for the runner to log; the group rolls back.
    /// The run row belongs to the caller's transaction and is rolled back with the group on any failure.
    /// </summary>
    /// <param name="MappingId">The mapping to run.</param>
    /// <param name="CopyRun">Receives the completed run.</param>
    internal procedure ExecuteInGroup(MappingId: Guid; var CopyRun: Record "Copy Table Run ori")
    var
        Mapping: Record "Copy Table Mapping ori";
        TempIssues: Record "Copy Table Run Issue ori" temporary;
        Source: RecordRef;
        Rows: List of [Guid];
        SourceId: Guid;
        LastSource: Guid;
        EmptyId: Guid;
        Code: Enum "Copy Issue Code ori";
        StartedAt: DateTime;
        TrialDuration: Duration;
        RuntimeCode: Text;
        IssueText: Text;
    begin
        WriteLeakArmed := false;
        InGroupWrite := false;
        PostingRead := true;
        MappingCheck.CheckExecutionOwner(MappingId);
        Mapping.Get(MappingId);
        MappingCheck.CheckCopyContext(Mapping, IsBackgroundSession());
        if HasOnErrorOverride then
            Mapping."On Error" := OnErrorOverride;
        if BatchSizeOverride > 0 then
            Mapping."Batch Size" := BatchSizeOverride;
        Mapping.Atomic := EffectiveAtomic(Mapping);
        if Mapping."Delete Source After Copy" and not Deletes.IsActive() then
            RaiseCode(Code::DeleteSourceNotAllowed);
        MappingCheck.CheckPostingConfiguration(Mapping);
        if not Mapping.Atomic then
            RaiseCode(Code::OpenTransaction);
        if HasOnErrorOverride and (OnErrorOverride = OnErrorOverride::SkipRow) then
            CopyMsgCommon.RaiseCode('InvalidParameter', '');
        CheckAtomicLimit(Mapping);
        // Header, policy and entry checks of the engine, in-process (mode 'check' writes nothing).
        Prepare(Mapping, EmptyId, Mapping.Version, Rows, 'check');
        Armed := false;
        ExecuteWork();

        StartedAt := CurrentDateTime();
        Prepare(Mapping, EmptyId, Mapping.Version, Rows, 'trial');
        Armed := false;
        Source.Open(Mapping."Source Table ID");
        MappingCheck.SetSourceIsolation(Mapping, Source, false);
        while LoadBatch(Mapping, LastSource, Rows) do begin
            foreach SourceId in Rows do begin
                ClearLastError();
                if not TryTrialRow(Source, SourceId) then begin
                    RuntimeCode := GetLastErrorCode();
                    Code := Classify(RuntimeCode, FailureCode);
                    ClearLastError();
                    // #498: the other rows would wait for the same lock.
                    if Code = Code::RecordLocked then
                        RaiseCode(Code);
                    AggregateIssue(TempIssues, EmptyId, Code, FailureTarget, FailureSource);
                end;
            end;
            LastSource := Rows.Get(Rows.Count());
        end;
        Source.Close();
        TrialDuration := CurrentDateTime() - StartedAt;
        if TempIssues.FindSet() then begin
            repeat
                AddIssueText(IssueText, TempIssues);
            until TempIssues.Next() = 0;
            Error(GroupTrialFailedErr, IssueText);
        end;

        CopyRun.Init();
        CopyRun.ID := CreateGuid();
        CopyRun."Mapping ID" := MappingId;
        CopyRun.Version := Mapping.Version;
        CopyRun.Atomic := true;
        CopyRun."Validate Fields" := Mapping."Validate Fields";
        CopyRun."Run Insert Trigger" := Mapping."Run Insert Trigger";
        CopyRun."Run Modify Trigger" := Mapping."Run Modify Trigger";
        CopyRun."Source Table ID" := Mapping."Source Table ID";
        CopyRun."Destination Table ID" := Mapping."Destination Table ID";
        if MappingCheck.IsDataExch(Mapping) then
            CopyRun."Data Exch. Entry No." := DataExchEntryNo;
        CopyRun."Started At" := CurrentDateTime();
        CopyRun.Status := CopyRun.Status::Running;
        SetRunSession(CopyRun);
        CopyRun.Insert();

        Clear(Rows);
        Prepare(Mapping, CopyRun.ID, CopyRun.Version, Rows, 'atomic');
        Armed := false;
        StartedAt := CurrentDateTime();
        // A TryFunction cannot write inside the open group transaction, so the write pass runs directly.
        // Trigger and Validate errors keep their code and field numbers on this instance; the runner logs that, not the raw text.
        ClearLastError();
        InGroupWrite := true;
        WriteAtomic();
        InGroupWrite := false;
        WriteLeakArmed := false;
        CopyRun.Get(CopyRun.ID);
        CopyRun."Trial Duration" := TrialDuration;
        CopyRun."Write Duration" := CurrentDateTime() - StartedAt;
        CopyRun.Modify();
    end;

    /// <summary>The classified write-pass failure (code and field numbers, no values), or empty when the last group failure was not a raw trigger or Validate error.</summary>
    /// <returns>The text the runner stores, or an empty text.</returns>
    internal procedure TakeWriteLeakText(): Text
    var
        TargetNo: Integer;
        SourceNo: Integer;
        Code: Enum "Copy Issue Code ori";
    begin
        if not WriteLeakArmed then begin
            InGroupWrite := false;
            exit('');
        end;
        Code := FailureCode;
        TargetNo := FailureTarget;
        SourceNo := FailureSource;
        // #498: the caller reads this right after the failure, so the platform code is still there.
        if CopyMsgCommon.IsLockCode(GetLastErrorCode()) then
            Code := Code::RecordLocked;
        WriteLeakArmed := false;
        InGroupWrite := false;
        exit(StrSubstNo(WriteLeakErr, Format(Code), WorkMapping.Code, FieldsText(FailureMapping, TargetNo, SourceNo) + TargetMappingText(FailureMapping)));
    end;

    /// <summary>#501: names the target table and field, and the source field or column, by caption with the number; no row values.</summary>
    local procedure FieldsText(TargetMappingId: Guid; TargetNo: Integer; SourceNo: Integer) Result: Text
    var
        Target: Record "Copy Table Mapping ori";
    begin
        Target.ReadIsolation := IsolationLevel::ReadCommitted;
        Target := WorkMapping;
        if not IsNullGuid(TargetMappingId) then
            if Target.Get(TargetMappingId) then;
        Result := TargetText(Target."Destination Table ID", TargetNo);
        if SourceNo <> 0 then
            Result += SourceText(SourceNo);
    end;

    local procedure TargetText(TableNo: Integer; FieldNo: Integer): Text
    var
        TableRef: RecordRef;
    begin
        TableRef.Open(TableNo);
        if not TableRef.FieldExist(FieldNo) then
            exit(StrSubstNo(TargetTableTxt, TableRef.Caption()));
        exit(StrSubstNo(TargetFieldTxt, TableRef.Caption(), TableRef.Field(FieldNo).Caption(), FieldNo));
    end;

    local procedure SourceText(SourceNo: Integer): Text
    var
        ColumnDef: Record "Data Exch. Column Def";
        TableRef: RecordRef;
    begin
        // #353: the source of a Data Exchange mapping is a column number, never a field number.
        if MappingCheck.IsDataExch(WorkMapping) then begin
            ColumnDef.SetLoadFields(Name);
            if ColumnDef.ReadPermission() then
                if ColumnDef.Get(WorkMapping."Data Exch. Def Code", WorkMapping."Data Exch. Line Def Code", SourceNo) then
                    if ColumnDef.Name <> '' then
                        exit(StrSubstNo(SourceColumnTxt, ColumnDef.Name, SourceNo));
            exit(StrSubstNo(SourceColumnNoTxt, SourceNo));
        end;
        TableRef.Open(WorkMapping."Source Table ID");
        if not TableRef.FieldExist(SourceNo) then
            exit('');
        exit(StrSubstNo(SourceFieldTxt, TableRef.Caption(), TableRef.Field(SourceNo).Caption(), SourceNo));
    end;

    /// <summary>Adds an aggregate issue to the commit group error; an issue of a router is written once per route target.</summary>
    local procedure AddIssueText(var IssueText: Text; var Issue: Record "Copy Table Run Issue ori")
    var
        Details: JsonObject;
        TargetKey: Text;
        TargetId: Guid;
    begin
        Details := Issue.TargetDetails();
        if Details.Keys().Count() = 0 then
            AddIssueLine(IssueText, Issue, TargetId, Issue."Count", Issue."Sample Lines");
        foreach TargetKey in Details.Keys() do begin
            Evaluate(TargetId, TargetKey);
            AddIssueLine(IssueText, Issue, TargetId, Details.GetObject(TargetKey).GetInteger('count'), Details.GetObject(TargetKey).GetText('lines'));
        end;
    end;

    local procedure AddIssueLine(var IssueText: Text; Issue: Record "Copy Table Run Issue ori"; TargetId: Guid; RowCount: Integer; Lines: Text)
    begin
        if IssueText <> '' then
            IssueText += '; ';
        IssueText += StrSubstNo(IssueLineTxt, Format(Issue.Code), WorkMapping.Code, FieldsText(TargetId, Issue."Target Field No.", Issue."Source Field No."), RowCount);
        IssueText += TargetMappingText(TargetId);
        if Lines <> '' then
            IssueText += StrSubstNo(IssueLinesTxt, Lines);
        if Issue."Data Exch. Entry No." <> 0 then
            IssueText += StrSubstNo(IssueEntryTxt, Issue."Data Exch. Entry No.");
        if Issue."Route Nos." <> '' then
            IssueText += StrSubstNo(IssueRoutesTxt, Issue."Route Nos.");
    end;

    /// <summary>#410: names the route target an issue belongs to, or empty text when the mapping ran on its own.</summary>
    local procedure TargetMappingText(TargetMappingId: Guid): Text
    var
        Target: Record "Copy Table Mapping ori";
    begin
        Target.ReadIsolation := IsolationLevel::ReadCommitted;
        Target.SetLoadFields(Code);
        if not IsNullGuid(TargetMappingId) then
            if Target.Get(TargetMappingId) then
                exit(StrSubstNo(IssueTargetTxt, Target.Code));
        exit('');
    end;

    [TryFunction]
    local procedure TryTrialRow(var Source: RecordRef; SourceId: Guid)
    begin
        FailureCode := FailureCode::Failed;
        FailureTarget := 0;
        FailureSource := 0;
        FailureLine := 0;
        Clear(FailureRoutes);
        Clear(FailureMapping);
        if not Source.GetBySystemId(SourceId) then
            RaiseCode(FailureCode::NotFound);
        if MappingCheck.IsDataExch(WorkMapping) then
            CheckLineBelongsToEntry(WorkMapping, Source);
        CopyEntry(WorkMapping, Source);
    end;

    local procedure ExecuteAtomic(Mapping: Record "Copy Table Mapping ori"; var CopyRun: Record "Copy Table Run ori")
    var
        TempIssues: Record "Copy Table Run Issue ori" temporary;
        SavedIssue: Record "Copy Table Run Issue ori";
        Runner: Codeunit "Internal Copy Table ori";
        Rows: List of [Guid];
        Inserted: Integer;
        Modified: Integer;
        Skipped: Integer;
        TargetNo: Integer;
        SourceNo: Integer;
        Code: Enum "Copy Issue Code ori";
        StartedAt: DateTime;
        TrialDuration: Duration;
        RuntimeCode: Text;
    begin
        SetPreviewSample(0);
        StartedAt := CurrentDateTime();
        Preview(Mapping.ID, true, false, Inserted, Modified, Skipped, TempIssues);
        TrialDuration := CurrentDateTime() - StartedAt;
        CopyRun.Get(CopyRun.ID);
        CopyRun."Trial Duration" := TrialDuration;
        if TempIssues.FindSet() then begin
            repeat
                TempIssues.CalcFields("Target Details");
                SavedIssue := TempIssues;
                SavedIssue."Run ID" := CopyRun.ID;
                SavedIssue.Insert();
                if TempIssues.Code <> TempIssues.Code::RecordLocked then
                    CopyRun.Failed += TempIssues."Count";
            until TempIssues.Next() = 0;
            CopyRun.Status := CopyRun.Status::Failed;
            CopyRun."Issue Code" := TempIssues.Code;
            CopyRun."Finished At" := CurrentDateTime();
            CopyRun.Modify();
            Commit();
            exit;
        end;
        // No write transaction may surround boolean Codeunit.Run. The timing above stays in memory.
        Runner.Prepare(Mapping, CopyRun.ID, CopyRun.Version, Rows, 'atomic');
        StartedAt := CurrentDateTime();
        ClearLastError();
        if not Runner.Run() then begin
            RuntimeCode := GetLastErrorCode();
            Runner.GetWorkResult(Inserted, Modified, Skipped, Code, TargetNo, SourceNo);
            Code := Classify(RuntimeCode, Code);
            ClearLastError();
            CopyRun.Get(CopyRun.ID);
            CopyRun.Status := CopyRun.Status::Failed;
            CopyRun.Inserted := 0;
            CopyRun.Modified := 0;
            CopyRun.Skipped := 0;
            CopyRun.Failed := 1;
            if Code = Code::RecordLocked then begin
                CopyRun.Failed := 0;
                TargetNo := 0;
                SourceNo := 0;
            end;
            CopyRun."Issue Code" := Code;
            CopyRun."Finished At" := CurrentDateTime();
            AddIssue(CopyRun.ID, Code, TargetNo, SourceNo);
        end else
            CopyRun.Get(CopyRun.ID);
        CopyRun."Trial Duration" := TrialDuration;
        CopyRun."Write Duration" := CurrentDateTime() - StartedAt;
        CopyRun.Modify();
        Commit();
    end;

    [CommitBehavior(CommitBehavior::Error)]
    local procedure WriteAtomic()
    var
        CopyRun: Record "Copy Table Run ori";
        Source: RecordRef;
        LastSource: Guid;
        SourceId: Guid;
        Batches: Integer;
        CopiedRows: List of [Guid];
        Versions: Dictionary of [Guid, BigInteger];
    begin
        PostingRead := true;
        MappingCheck.CheckPostingConfiguration(WorkMapping);
        CheckAtomicLimit(WorkMapping);
        WorkMode := 'run';
        if not RouteMgt.HasRoutes(WorkMapping.ID) then
            LogSetupWrite(WorkMapping."Destination Table ID");
        Source.Open(WorkMapping."Source Table ID");
        MappingCheck.SetSourceIsolation(WorkMapping, Source, false);
        // #354 ruling 7806172738 point 2b: the entry is rechecked before every batch; a gone entry fails the whole atomic write with NotFound.
        if MappingCheck.IsDataExch(WorkMapping) then
            CheckDataExchEntry(WorkMapping);
        if WorkMapping."Delete Source After Copy" then
            WritePostingRows(Source, Batches, CopiedRows, Versions)
        else
        while LoadBatch(WorkMapping, LastSource, WorkRows) do begin
            foreach SourceId in WorkRows do begin
                FailureCode := FailureCode::Failed;
                FailureTarget := 0;
                FailureSource := 0;
                FailureLine := 0;
                Clear(FailureRoutes);
                Clear(FailureMapping);
                if not Source.GetBySystemId(SourceId) then
                    RaiseCode(FailureCode::NotFound);
                if MappingCheck.IsDataExch(WorkMapping) then
                    CheckLineBelongsToEntry(WorkMapping, Source);
                CopyEntry(WorkMapping, Source);
            end;
            LastSource := WorkRows.Get(WorkRows.Count());
            Batches += 1;
            OnAfterCopyBatch(WorkMapping.ID, WorkRunId, Batches);
            FailureLine := 0;
            Clear(FailureRoutes);
            Clear(FailureMapping);
            if MappingCheck.IsDataExch(WorkMapping) then
                CheckDataExchEntry(WorkMapping);
        end;
        if WorkMapping."Delete Source After Copy" then
            if InGroupWrite then
                Deletes.RegisterRows(WorkMapping."Source Table ID", CopiedRows, Versions)
            else
                foreach SourceId in CopiedRows do
                    Deletes.DeleteRow(Source, SourceId, Versions.Get(SourceId), FailureCode);
        Source.Close();
        PostingRead := false;
        CopyRun.Get(WorkRunId);
        CopyRun.Inserted := WorkInserted;
        CopyRun.Modified := WorkModified;
        CopyRun.Skipped := WorkSkipped;
        CopyRun.Batches := Batches;
        CopyRun.Status := CopyRun.Status::Completed;
        CopyRun."Finished At" := CurrentDateTime();
        CopyRun.Modify();
        // #519: a group member does not write its mapping row before the group commits. Without that write the group holds
        // only an update lock on the row, and the committed read of another run does not wait for an update lock.
        if InGroupWrite and Deletes.IsActive() then
            Deletes.RegisterCopyTime(WorkMapping.ID, CopyRun."Finished At")
        else begin
            WorkMapping."Last Copy Time" := CurrentDateTime();
            SaveWorkMapping();
        end;
    end;

    /// <summary>#519: writes the copy times of a committed group, each in its own short scope. The caller has committed.</summary>
    internal procedure WriteGroupCopyTimes()
    var
        Mapping: Record "Copy Table Mapping ori";
        Runner: Codeunit "Internal Copy Table ori";
        CopyTimes: Dictionary of [Guid, DateTime];
        NoRows: List of [Guid];
        MappingId: Guid;
        NoRunId: Guid;
    begin
        Deletes.GetCopyTimes(CopyTimes);
        foreach MappingId in CopyTimes.Keys() do begin
            Clear(Mapping);
            Mapping.ID := MappingId;
            Mapping."Last Copy Time" := CopyTimes.Get(MappingId);
            Runner.Prepare(Mapping, NoRunId, 0, NoRows, 'time');
            // The copied data is committed and the run row holds the finish time, so a failed stamp does not fail the item.
            if not Runner.Run() then
                ClearLastError();
        end;
    end;

    local procedure StampCopyTime()
    var
        Stored: Record "Copy Table Mapping ori";
    begin
        Stored.ReadIsolation := IsolationLevel::UpdLock;
        if not Stored.Get(WorkMapping.ID) then
            exit;
        // SystemModifiedBy is the owner: a write by anyone else would take the mapping over.
        if Stored.SystemModifiedBy <> MappingCheck.GetCallerUserSecurityId() then
            exit;
        if Stored."Last Copy Time" >= WorkMapping."Last Copy Time" then
            exit;
        Stored."Last Copy Time" := WorkMapping."Last Copy Time";
        Stored.Modify(false);
    end;

    local procedure SaveWorkMapping()
    var
        Stored: Record "Copy Table Mapping ori";
    begin
        // The atomic, onError and batchSize overrides are for this run only (#355 AC7, #578): the mapping keeps its stored values.
        Stored.Get(WorkMapping.ID);
        WorkMapping.Atomic := Stored.Atomic;
        WorkMapping."On Error" := Stored."On Error";
        WorkMapping."Batch Size" := Stored."Batch Size";
        WorkMapping.Modify(false);
    end;

    local procedure WritePostingRows(var Source: RecordRef; var Batches: Integer; var CopiedRows: List of [Guid]; var Versions: Dictionary of [Guid, BigInteger])
    var
        ScopeRows: List of [Guid];
        Batch: List of [Guid];
        RowId: Guid;
        LastId: Guid;
        RowVersion: BigInteger;
        Index: Integer;
    begin
        // Freeze the bounded scope and capture versions under UpdLock before the first target trigger.
        // A source row inserted by a subscriber after this read can never enter the copy/delete set.
        while LoadBatch(WorkMapping, LastId, Batch) do begin
            foreach RowId in Batch do begin
                if not Source.GetBySystemId(RowId) then begin
                    FailureCode := FailureCode::SourceChanged;
                    RaiseCode(FailureCode);
                end;
                RowVersion := Source.Field(0).Value;
                ScopeRows.Add(RowId);
                Versions.Add(RowId, RowVersion);
                if ScopeRows.Count() > AtomicMaxRows() then begin
                    FailureCode := FailureCode::AtomicLimit;
                    RaiseCode(FailureCode);
                end;
            end;
            LastId := Batch.Get(Batch.Count());
        end;
        foreach RowId in ScopeRows do begin
            FailureCode := FailureCode::SourceChanged;
            FailureTarget := 0;
            FailureSource := 0;
            if not Source.GetBySystemId(RowId) then
                RaiseCode(FailureCode);
            RowVersion := Source.Field(0).Value;
            if RowVersion <> Versions.Get(RowId) then
                RaiseCode(FailureCode);
            if CopyEntry(WorkMapping, Source) then
                CopiedRows.Add(RowId);
            Index += 1;
            if (Index mod WorkMapping."Batch Size" = 0) or (Index = ScopeRows.Count()) then begin
                Batches += 1;
                OnAfterCopyBatch(WorkMapping.ID, WorkRunId, Batches);
            end;
        end;
    end;

    local procedure SetRunSession(var CopyRun: Record "Copy Table Run ori")
    var
        SessionUniqueId: Guid;
    begin
        FindRunSession(ServiceInstanceId(), SessionId(), SessionUniqueId);
        CopyRun."Session ID" := SessionId();
        CopyRun."Server Instance ID" := ServiceInstanceId();
        CopyRun."Session Unique ID" := SessionUniqueId;
    end;

    /// <summary>False only when the session of the run has ended; true when that cannot be told, because the session belongs to another server instance.</summary>
    internal procedure IsRunSessionActive(CopyRun: Record "Copy Table Run ori"): Boolean
    var
        SessionUniqueId: Guid;
    begin
        if FindRunSession(CopyRun."Server Instance ID", CopyRun."Session ID", SessionUniqueId) then begin
            // Session numbers can be reused after an NST restart.
            if IsNullGuid(CopyRun."Session Unique ID") then
                exit(true);
            exit(SessionUniqueId = CopyRun."Session Unique ID");
        end;
        if not IsNullGuid(CopyRun."Session Unique ID") then
            exit(false);
        // API sessions may be absent from Active Session. Probe the owning NST directly.
        if CopyRun."Server Instance ID" = ServiceInstanceId() then
            exit(Session.IsSessionActive(CopyRun."Session ID"));
        // The local probe cannot establish liveness on another NST: keep ownership until it can.
        exit(true);
    end;

    local procedure FindRunSession(ServerInstanceId: Integer; RunSessionId: Integer; var SessionUniqueId: Guid): Boolean
    var
        ActiveSession: Record "Active Session";
        Found: Boolean;
    begin
        Clear(SessionUniqueId);
        ActiveSession.SetLoadFields("Session Unique ID");
        Found := ActiveSession.Get(ServerInstanceId, RunSessionId);
        if Found then
            SessionUniqueId := ActiveSession."Session Unique ID";
        OnAfterFindRunSession(ServerInstanceId, RunSessionId, Found, SessionUniqueId);
        exit(Found);
    end;

    local procedure LoadRunBatch(Mapping: Record "Copy Table Mapping ori"; var CopyRun: Record "Copy Table Run ori"; LastSource: Guid; var Rows: List of [Guid]): Boolean
    var
        Runner: Codeunit "Internal Copy Table ori";
        Code: Enum "Copy Issue Code ori";
        TargetNo: Integer;
        SourceNo: Integer;
    begin
        Clear(Rows);
        Rows.Add(LastSource);
        if not RunWork(Mapping, CopyRun, Rows, 'load', Code, TargetNo, SourceNo) then begin
            CopyRun.Get(CopyRun.ID);
            CopyRun.Status := CopyRun.Status::Stopped;
            CopyRun."Issue Code" := Code;
            AddIssue(CopyRun.ID, CopyRun."Issue Code", 0, 0);
            CopyRun.Modify();
            Commit();
            exit(false);
        end;
        Runner.GetLoadedRows(Rows);
        exit(Rows.Count() <> 0);
    end;

    /// <summary>Returns source identifiers from the isolated batch-loading scope.</summary>
    internal procedure GetLoadedRows(var Rows: List of [Guid])
    begin
        Rows := WorkRows;
    end;

    local procedure ProcessRowsSeparately(Mapping: Record "Copy Table Mapping ori"; var CopyRun: Record "Copy Table Run ori"; Rows: List of [Guid]; var LastSource: Guid)
    var
        OneRow: List of [Guid];
        SourceId: Guid;
        Code: Enum "Copy Issue Code ori";
        TargetNo: Integer;
        SourceNo: Integer;
    begin
        // The failed batch has rolled back. Retry each row in a separate clean scope.
        foreach SourceId in Rows do begin
            Clear(OneRow);
            OneRow.Add(SourceId);
            if RunWork(Mapping, CopyRun, OneRow, 'run', Code, TargetNo, SourceNo) then
                CopyRun.Get(CopyRun.ID)
            else begin
                // #498: a locked row did not fail; resume starts with it.
                if Code <> Code::RecordLocked then
                    CopyRun.Failed += 1;
                AddIssue(CopyRun.ID, Code, TargetNo, SourceNo);
                if StopsRun(Code) then begin
                    CopyRun.Status := CopyRun.Status::Stopped;
                    CopyRun."Issue Code" := Code;
                    Commit();
                    exit;
                end;
                Commit();
            end;
            LastSource := SourceId;
            SaveCheckpoint(Mapping.ID, CopyRun.ID, LastSource);
            CopyRun.Modify();
            Commit();
        end;
        CopyRun.Batches += 1;
    end;

    /// <summary>Plans without durable writes or trigger/validation calls. Trial also assigns every rule into a temporary record.</summary>
    internal procedure Preview(MappingId: Guid; Trial: Boolean; OmitCommit: Boolean; var WouldInsert: Integer; var WouldModify: Integer; var WouldSkip: Integer; var Issues: Record "Copy Table Run Issue ori" temporary)
    var
        Mapping: Record "Copy Table Mapping ori";
        Source: RecordRef;
        Rows: List of [Guid];
        NoRows: List of [Guid];
        LastSource: Guid;
        SourceId: Guid;
        EmptyId: Guid;
        Code: Enum "Copy Issue Code ori";
        Inserted: Integer;
        Modified: Integer;
        Skipped: Integer;
        TargetNo: Integer;
        SourceNo: Integer;
        RuntimeCode: Text;
        Mode: Text[10];
        Evaluated: Integer;
        ExpectedVersion: Integer;
    begin
        PostingRead := false;
        if OmitCommit and Trial then
            RaiseCode(Code::OpenTransaction);
        Clear(WouldInsert);
        Clear(WouldModify);
        Clear(WouldSkip);
        Issues.Reset();
        Issues.DeleteAll();
        // #498: a lock ends the preview with one RecordLocked issue; every other row would wait for the same lock.
        ExpectedVersion := -1;
        if StartLocked(MappingId, ExpectedVersion, Mapping) then begin
            AggregateIssue(Issues, EmptyId, Code::RecordLocked, 0, 0);
            exit;
        end;
        Mode := 'simulate';
        if Trial then
            Mode := 'trial';
        Evaluated := 0;
        // #500: CheckStart checked the mapping, once for the whole preview. The rows are then tried in-process as in the run's
        // own trial (ExecuteInGroup): no row is written and a failed row does not stop the others.
        Source.Open(WorkMapping."Source Table ID");
        MappingCheck.SetSourceIsolation(WorkMapping, Source, true);
        while not SampleReached(Evaluated) do begin
            if not LoadBatch(Mapping, LastSource, Rows) then
                break;
            foreach SourceId in Rows do begin
                if SampleReached(Evaluated) then
                    break;
                Evaluated += 1;
                // Resets the counters and failure details of the previous row.
                Prepare(WorkMapping, EmptyId, WorkMapping.Version, NoRows, Mode);
                Armed := false;
                ClearLastError();
                if TryPreviewRow(Source, SourceId) then begin
                    GetWorkResult(Inserted, Modified, Skipped, Code, TargetNo, SourceNo);
                    WouldInsert += Inserted;
                    WouldModify += Modified;
                    WouldSkip += Skipped;
                end else begin
                    RuntimeCode := GetLastErrorCode();
                    GetWorkResult(Inserted, Modified, Skipped, Code, TargetNo, SourceNo);
                    Code := Classify(RuntimeCode, Code);
                    ClearLastError();
                    if Code = Code::RecordLocked then begin
                        AggregateIssue(Issues, EmptyId, Code, 0, 0);
                        exit;
                    end;
                    AggregateIssue(Issues, EmptyId, Code, TargetNo, SourceNo);
                end;
                LastSource := SourceId;
            end;
        end;
        Source.Close();
    end;

    [CommitBehavior(CommitBehavior::Error)]
    local procedure TryPreviewRow(var Source: RecordRef; SourceId: Guid): Boolean
    begin
        exit(TryTrialRow(Source, SourceId));
    end;

    /// <summary>#285: limits how many source rows the next Preview evaluates (0 = all). Counts of rows in scope are not affected.</summary>
    internal procedure SetPreviewSample(Sample: Integer)
    begin
        PreviewSample := Sample;
    end;

    local procedure SampleReached(Evaluated: Integer): Boolean
    begin
        exit((PreviewSample > 0) and (Evaluated >= PreviewSample));
    end;

    /// <summary>#285: lets the next Preview report a Blocked mapping instead of refusing it. Execute and Enqueue clear it.</summary>
    internal procedure SetPreviewAllowsBlocked(Allow: Boolean)
    begin
        PreviewAllowsBlocked := Allow;
    end;

    /// <summary>#285: per-run overrides for the next Execute only; they are never saved on the mapping.</summary>
    internal procedure SetRunOverrides(UseOnError: Boolean; OnError: Enum "Copy On Error ori"; BatchSize: Integer)
    begin
        HasOnErrorOverride := UseOnError;
        OnErrorOverride := OnError;
        BatchSizeOverride := BatchSize;
    end;

    /// <summary>#353: the Data Exch. entry that a Data Exchange Line mapping reads. Without it (or for a foreign entry) the answer is NotFound.</summary>
    internal procedure SetDataExchEntry(EntryNo: Integer)
    begin
        DataExchEntryNo := EntryNo;
    end;

    /// <summary>#356: the Job Queue Entry that runs the next copy; the run row records it. Null outside a job; the job clears it after the copy.</summary>
    internal procedure SetJobQueueEntryId(EntryId: Guid)
    begin
        JobQueueEntryId := EntryId;
    end;

    /// <summary>#285: runs the full start checks (owner, Blocked, permissions, protection, rules) and writes nothing.</summary>
    internal procedure CheckSchema(MappingId: Guid)
    var
        Mapping: Record "Copy Table Mapping ori";
    begin
        CheckStart(MappingId, Mapping);
    end;

    /// <summary>Enqueues only an owned, permitted mapping. The platform stamps the creating caller on the job.</summary>
    internal procedure Enqueue(MappingId: Guid): Guid
    var
        Mapping: Record "Copy Table Mapping ori";
    begin
        MappingCheck.CheckExecutionOwner(MappingId);
        Mapping.Get(MappingId);
        MappingCheck.CheckCopyContext(Mapping, true);
        CheckStart(MappingId, Mapping);
        CheckAtomicLimit(Mapping);
        exit(EnqueueVersion(Mapping, 0));
    end;

    /// <summary>#285: enqueues for the caller and records the confirmed version; the job refuses to start when the header changed.</summary>
    internal procedure EnqueueConfirmed(MappingId: Guid; ConfirmedVersion: Integer): Guid
    var
        Mapping: Record "Copy Table Mapping ori";
    begin
        PreviewAllowsBlocked := false;
        MappingCheck.CheckExecutionOwner(MappingId);
        Mapping.Get(MappingId);
        MappingCheck.CheckCopyContext(Mapping, true);
        CheckStart(MappingId, Mapping);
        if Mapping.Version <> ConfirmedVersion then
            RaiseCode(FailureCode::VersionChanged);
        CheckAtomicLimit(Mapping);
        exit(EnqueueVersion(Mapping, ConfirmedVersion));
    end;

    local procedure EnqueueVersion(Mapping: Record "Copy Table Mapping ori"; ConfirmedVersion: Integer): Guid
    var
        Entry: Record "Job Queue Entry";
    begin
        if Mapping."Delete Source After Copy" then
            RaiseCode(FailureCode::DeleteSourceNotAllowed);
        MappingCheck.CheckCopyContext(Mapping, true);
        Entry.Init();
        Entry.ID := CreateGuid();
        Entry.Status := Entry.Status::"On Hold";
        Entry."Object Type to Run" := Entry."Object Type to Run"::Codeunit;
        Entry."Object ID to Run" := Codeunit::"Copy Table Job Queue ori";
        Entry."Record ID to Process" := Mapping.RecordId();
        Entry."User ID" := CopyStr(UserId(), 1, MaxStrLen(Entry."User ID"));
        // #354 ruling 7806172738 point 1: a Data Exchange job stores ORI-VERSION=<mapping Version>;ORI-ENTRY=<entry no>.
        if MappingCheck.IsDataExch(Mapping) then
            Entry."Parameter String" := CopyStr(VersionTok + Format(Mapping.Version, 0, 9) + ';' + EntryTok + Format(DataExchEntryNo, 0, 9), 1, MaxStrLen(Entry."Parameter String"))
        else
            if ConfirmedVersion <> 0 then
                Entry."Parameter String" := CopyStr(VersionTok + Format(ConfirmedVersion, 0, 9), 1, MaxStrLen(Entry."Parameter String"));
        if HasAtomicOverride then
            Entry."Parameter String" += '|atomic=' + Format(AtomicOverride, 0, 9);
        Entry."Earliest Start Date/Time" := CurrentDateTime();
        Entry.Insert(true);
        Entry.SetStatus(Entry.Status::Ready);
        exit(Entry.ID);
    end;

    local procedure IsBackgroundSession(): Boolean
    var
        CurrentSession: Record "Active Session";
    begin
        if CurrentSession.Get(ServiceInstanceId(), SessionId()) then
            exit(CurrentSession."Client Type" in [CurrentSession."Client Type"::Background, CurrentSession."Client Type"::NAS]);
        exit(false);
    end;

    local procedure CheckStart(MappingId: Guid; var Mapping: Record "Copy Table Mapping ori")
    var
        ExpectedVersion: Integer;
    begin
        ExpectedVersion := -1;
        if StartLocked(MappingId, ExpectedVersion, Mapping) then
            RaiseCode(FailureCode::RecordLocked);
    end;

    /// <summary>#498: runs the start checks. True when another session holds the lock; every other refusal is raised. A negative ExpectedVersion takes the current version; the caller passes it back on the next try.</summary>
    local procedure StartLocked(MappingId: Guid; var ExpectedVersion: Integer; var Mapping: Record "Copy Table Mapping ori"): Boolean
    var
        Runner: Codeunit "Internal Copy Table ori";
        Rows: List of [Guid];
        EmptyId: Guid;
        Code: Enum "Copy Issue Code ori";
        Inserted: Integer;
        Modified: Integer;
        Skipped: Integer;
        TargetNo: Integer;
        SourceNo: Integer;
        RuntimeCode: Text;
    begin
        MappingCheck.CheckExecutionOwner(MappingId);
        Mapping.Get(MappingId);
        if ExpectedVersion < 0 then
            ExpectedVersion := Mapping.Version;
        MappingCheck.CheckCopyContext(Mapping, IsBackgroundSession());
        CopyMsgCommon.ClearRaisedCode();
        Runner.Prepare(Mapping, EmptyId, ExpectedVersion, Rows, 'check');
        if not Runner.Run() then begin
            RuntimeCode := GetLastErrorCode();
            ClearLastError();
            Runner.GetWorkResult(Inserted, Modified, Skipped, Code, TargetNo, SourceNo);
            if Classify(RuntimeCode, Code) = Code::RecordLocked then
                exit(true);
            if CopyMsgCommon.RaisedCode() <> '' then
                CopyMsgCommon.RaiseCode(CopyMsgCommon.RaisedCode(), '');
            RaiseCode(Code);
        end;
    end;

    local procedure ValidateStart(var Mapping: Record "Copy Table Mapping ori")
    var
        Rule: Record "Copy Field Rule ori";
    begin
        // Header/rule validation takes locks (including named ParentKey mappings).
        // Keep the complete chain in Codeunit.Run, outside every TryFunction.
        OnValidateStart(Mapping.ID);
        FailureCode := FailureCode::Policy;
        MappingCheck.ValidateExecutionHeader(Mapping);
        Rule.SetRange("Mapping ID", Mapping.ID);
        // #410: a router only routes; its targets carry the field rules.
        if RouteMgt.HasRoutes(Mapping.ID) then
            ValidateRouteTargets(Mapping)
        else
            if Rule.IsEmpty() then begin
                FailureCode := FailureCode::NoFieldRules;
                RaiseCode(FailureCode);
            end;
        FailureCode := FailureCode::None;
    end;

    local procedure LoadBatch(Mapping: Record "Copy Table Mapping ori"; LastSource: Guid; var Rows: List of [Guid]): Boolean
    var
        Source: RecordRef;
        SourceId: FieldRef;
        SystemIdKey: KeyRef;
        Index: Integer;
        FoundKey: Boolean;
    begin
        Clear(Rows);
        if MappingCheck.IsDataExch(Mapping) then
            exit(LoadDataExchBatch(Mapping, LastSource, Rows));
        Mapping.GetRecRefWithFilters(Source);
        for Index := 1 to Source.KeyCount() do begin
            SystemIdKey := Source.KeyIndex(Index);
            if SystemIdKey.FieldIndex(1).Number() = 2000000000 then begin
                Source.CurrentKeyIndex(Index);
                FoundKey := true;
            end;
        end;
        if not FoundKey then
            RaiseCode(FailureCode::Policy);
        Source.FilterGroup(10);
        SourceId := Source.Field(2000000000);
        if not IsNullGuid(LastSource) then
            SourceId.SetFilter('>%1', LastSource);
        Source.FilterGroup(0);
        // #414: the batch ends before the source does. FindSet would leave its read open (one SQL worker thread per batch); Find('-') reads in bounded pages.
        if Source.Find('-') then
            repeat
                Rows.Add(Source.Field(2000000000).Value);
            until (Source.Next() = 0) or (Rows.Count() >= Mapping."Batch Size");
        Source.Close();
        exit(Rows.Count() <> 0);
    end;

    /// <summary>Primes one private Codeunit.Run scope; no row values cross the codeunit boundary.</summary>
    internal procedure Prepare(Mapping: Record "Copy Table Mapping ori"; RunId: Guid; Version: Integer; Rows: List of [Guid]; Mode: Text[10])
    begin
        WorkMapping := Mapping;
        WorkRunId := RunId;
        WorkVersion := Version;
        WorkRows := Rows;
        WorkMode := Mode;
        WorkInserted := 0;
        WorkModified := 0;
        WorkSkipped := 0;
        FailureCode := FailureCode::None;
        MappingCheck.ResetClassificationDowngrade();
        FailureTarget := 0;
        FailureSource := 0;
        FailureLine := 0;
        Clear(FailureRoutes);
        Clear(FailureMapping);
        Clear(LoggedTables);
        Armed := true;
    end;

    /// <summary>Returns aggregate state after rollback; classification failures terminate the run with metadata only.</summary>
    internal procedure GetWorkResult(var Inserted: Integer; var Modified: Integer; var Skipped: Integer; var Code: Enum "Copy Issue Code ori"; var TargetNo: Integer; var SourceNo: Integer)
    var
        CopyRun: Record "Copy Table Run ori";
    begin
        Inserted := WorkInserted;
        Modified := WorkModified;
        Skipped := WorkSkipped;
        Code := FailureCode;
        if MappingCheck.WasClassificationFailed() then
            Code := Code::ClassificationFailed;
        if MappingCheck.WasClassificationLocked() then
            Code := Code::RecordLocked;
        if (Code = Code::Policy) and MappingCheck.WasClassificationDowngrade() then
            Code := Code::ClassificationDowngrade;
        TargetNo := FailureTarget;
        SourceNo := FailureSource;
        if Code = Code::ClassificationFailed then begin
            ClearLastError();
            // A protection failure is never a row error, even under SkipRow. Earlier committed batches remain.
            if not IsNullGuid(WorkRunId) then
                if CopyRun.Get(WorkRunId) then begin
                    CopyRun.Status := CopyRun.Status::Failed;
                    CopyRun."Issue Code" := Code;
                    AddIssue(CopyRun.ID, Code, TargetNo, SourceNo);
                    CopyRun.Modify();
                    Commit();
                end;
            MappingCheck.RaiseClassificationFailed(WorkMapping.Code);
        end;
    end;

    [CommitBehavior(CommitBehavior::Error)]
    local procedure ExecuteWork()
    var
        CopyRun: Record "Copy Table Run ori";
        Source: RecordRef;
        SourceId: Guid;
    begin
        FailureCode := FailureCode::NotFound;
        WorkMapping.ReadIsolation := IsolationLevel::UpdLock;
        WorkMapping.Get(WorkMapping.ID);
        if WorkMapping.SystemModifiedBy <> MappingCheck.GetCallerUserSecurityId() then
            RaiseCode(FailureCode);
        // #285: per-run overrides are never saved on the mapping, so they are applied again after every re-read.
        if HasOnErrorOverride then
            WorkMapping."On Error" := OnErrorOverride;
        if BatchSizeOverride > 0 then
            WorkMapping."Batch Size" := BatchSizeOverride;
        WorkMapping.Atomic := EffectiveAtomic(WorkMapping);
        if WorkMapping.Version <> WorkVersion then begin
            FailureCode := FailureCode::VersionChanged;
            RaiseCode(FailureCode);
        end;
        if WorkMapping.Blocked and not (PreviewAllowsBlocked and (WorkMode in ['check', 'simulate', 'trial'])) then begin
            FailureCode := FailureCode::Blocked;
            RaiseCode(FailureCode);
        end;
        FailureCode := FailureCode::SetupModeRequired;
        MappingCheck.CheckCopyContext(WorkMapping, IsBackgroundSession());
        FailureCode := FailureCode::Policy;
        ValidateStart(WorkMapping);
        if MappingCheck.IsDataExch(WorkMapping) then begin
            FailureCode := FailureCode::NotFound;
            CheckDataExchEntry(WorkMapping);
            FailureCode := FailureCode::Policy;
        end;
        if WorkMode = 'check' then
            exit;
        if WorkMode = 'load' then begin
            // Read permissions and policy are rechecked before any source scan.
            FailureCode := FailureCode::Policy;
            SourceId := WorkRows.Get(1);
            LoadBatch(WorkMapping, SourceId, WorkRows);
            FailureCode := FailureCode::None;
            exit;
        end;
        if WorkMode = 'atomic' then begin
            WriteAtomic();
            exit;
        end;
        if WorkMode = 'finish' then begin
            WorkMapping."Last Copy Time" := CurrentDateTime();
            SaveWorkMapping();
            CopyRun.Get(WorkRunId);
            CopyRun.Status := CopyRun.Status::Completed;
            CopyRun."Finished At" := CurrentDateTime();
            CopyRun.Modify();
            exit;
        end;
        if WorkMode = 'run' then
            if not RouteMgt.HasRoutes(WorkMapping.ID) then
                LogSetupWrite(WorkMapping."Destination Table ID");
        Source.Open(WorkMapping."Source Table ID");
        MappingCheck.SetSourceIsolation(WorkMapping, Source, WorkMode <> 'run');
        foreach SourceId in WorkRows do begin
            FailureCode := FailureCode::Failed;
            FailureSource := 0;
            FailureTarget := 0;
            FailureLine := 0;
            Clear(FailureRoutes);
            Clear(FailureMapping);
            if not Source.GetBySystemId(SourceId) then
                RaiseCode(FailureCode::NotFound);
            if MappingCheck.IsDataExch(WorkMapping) then
                CheckLineBelongsToEntry(WorkMapping, Source);
            CopyEntry(WorkMapping, Source);
        end;
        Source.Close();
        if WorkMode = 'run' then begin
            CopyRun.Get(WorkRunId);
            CopyRun.Inserted += WorkInserted;
            CopyRun.Modified += WorkModified;
            CopyRun.Skipped += WorkSkipped;
            CopyRun.Batches += 1;
            CopyRun.Modify();
            SaveCheckpoint(WorkMapping.ID, WorkRunId, WorkRows.Get(WorkRows.Count()));
        end;
    end;

    local procedure CopyEntry(var TableMapping: Record "Copy Table Mapping ori"; SourceRecRef: RecordRef): Boolean
    var
        KeyMap: Record "Copy Key Map ori";
        SuppressCommit: Codeunit "Copy Suppress Commit ori";
        Destination: RecordRef;
        Existing: RecordRef;
        Mapped: RecordRef;
        FieldNos: List of [Integer];
        IsHandled: Boolean;
        Exists: Boolean;
        Changed: Boolean;
        SourceId: Guid;
        KeptFields: List of [Integer];
    begin
        if WorkMode = 'run' then
            OnBeforeCopyEntry(TableMapping, SourceRecRef, IsHandled);
        if IsHandled then
            exit;
        SkipCurrentRow := false;
        if MappingCheck.IsDataExch(TableMapping) then
            if RouteMgt.HasRoutes(TableMapping.ID) then begin
                RouteEntry(TableMapping, SourceRecRef);
                exit(true);
            end;
        // #509: the binding ends with this instance, also when the row fails.
        BindSubscription(SuppressCommit);
        EntryMapping := TableMapping;
        SourceId := SourceRecRef.Field(2000000000).Value;
        if MappingCheck.IsDataExch(TableMapping) then
            LoadColumns(TableMapping, SourceRecRef);
        Destination.Open(TableMapping."Destination Table ID", WorkMode <> 'run');
        Destination.Init();
        Clear(RuleTargets);
        Clear(RuleSources);
        Clear(RuleValidates);
        // #405: key values are only assigned here; their Validate runs after the lookup, against the stored record when it exists.
        Clear(DeferredKeyTargets);
        Clear(DeferredKeySources);
        DeferKeyValidation := true;
        CopyFields(TableMapping.ID, SourceRecRef, Destination, true, false, FieldNos);
        DeferKeyValidation := false;
        if SkipCurrentRow then begin
            WorkSkipped += 1;
            exit;
        end;
        if TableMapping."Match Strategy" = TableMapping."Match Strategy"::KeyMap then begin
            Exists := KeyMap.Get(TableMapping.ID, SourceId);
            if Exists then begin
                OpenMappedTarget(KeyMap, TableMapping."Destination Table ID", Existing);
                CopyExistingValues(Existing, Destination);
            end;
        end else begin
            Exists := FindExisting(Destination, Existing);
            if Exists then
                CopyExistingValues(Existing, Destination);
        end;
        if Exists and (TableMapping."Conflict Mode" = TableMapping."Conflict Mode"::InsertOnly) then begin
            FailureCode := FailureCode::DuplicateKey;
            RaiseCode(FailureCode);
        end;
        if (Exists and (TableMapping."Conflict Mode" = TableMapping."Conflict Mode"::SkipExisting)) or
            (not Exists and (TableMapping."Conflict Mode" = TableMapping."Conflict Mode"::ModifyOnly))
        then begin
            // #353 ruling 7781981424 2(c): an unchanged target keeps its line identity, so child ParentKey rules resolve.
            if Exists and (WorkMode = 'run') and MappingCheck.IsDataExch(TableMapping) then
                StoreSnapshot(TableMapping.ID, SourceId, Existing);
            WorkSkipped += 1;
            exit;
        end;
        if WorkMode = 'simulate' then begin
            if Exists then
                WorkModified += 1
            else
                WorkInserted += 1;
            exit;
        end;
        ValidateDeferredKeys(Destination, Exists);
        if not Exists then
            ApplyConfigurationPackage(Destination, TableMapping."Data Template Code", FieldNos);
        Changed := CopyFields(TableMapping.ID, SourceRecRef, Destination, false, Exists, FieldNos);
        if SkipCurrentRow then begin
            WorkSkipped += 1;
            exit;
        end;
        if WorkMode = 'trial' then begin
            // #494: the same condition as the write below.
            if not Exists then
                WorkInserted += 1
            else
                if Changed or TableMapping."Delete Source After Copy" then
                    WorkModified += 1
                else
                    WorkSkipped += 1;
            exit;
        end;
        FailureTarget := 0;
        FailureSource := 0;
        FailureCode := FailureCode::"Trigger";
        if not Exists then begin
            OnBeforeInsertNewEntry(TableMapping, SourceRecRef, Destination, IsHandled);
            if not IsHandled then begin
                ArmWriteLeak();
                RememberRuleValues(Destination, Mapped, KeptFields);
                Destination.Insert(TableMapping."Run Insert Trigger");
                DisarmWriteLeak();
                if TableMapping."Run Insert Trigger" then
                    RestoreRuleValues(Destination, Mapped, KeptFields);
                WorkInserted += 1;
            end;
        end else begin
            OnBeforeUpdateExistingEntry(TableMapping, SourceRecRef, Destination, IsHandled);
            if not IsHandled then
                if Changed or TableMapping."Delete Source After Copy" then begin
                    ArmWriteLeak();
                    Destination.Modify(TableMapping."Run Modify Trigger");
                    DisarmWriteLeak();
                    WorkModified += 1;
                end else
                    WorkSkipped += 1;
        end;
        if ((TableMapping."Match Strategy" = TableMapping."Match Strategy"::KeyMap) or MappingCheck.IsDataExch(TableMapping)) and not IsHandled then
            StoreSnapshot(TableMapping.ID, SourceId, Destination);
        OnAfterCopyEntry(not Exists, Destination, TableMapping, SourceRecRef);
        Destination.Close();
        exit(not IsHandled);
    end;

    /// <summary>#410: exactly one route must match the line; its targets then write the line in Sequence order. Errors name line and route numbers, never a value.</summary>
    local procedure RouteEntry(var Router: Record "Copy Table Mapping ori"; SourceRecRef: RecordRef)
    var
        Target: Record "Copy Table Mapping ori";
        Matched: List of [Integer];
        Targets: List of [Guid];
        TargetId: Guid;
        RouteNo: Integer;
        RouteList: Text;
    begin
        LoadColumns(Router, SourceRecRef);
        RouteMgt.MatchRoutes(Router.ID, TempColumn, Matched);
        if Matched.Count() <> 1 then begin
            if Matched.Count() = 0 then
                FailureCode := FailureCode::RouteUnmatched
            else begin
                FailureCode := FailureCode::RouteAmbiguous;
                FailureRoutes := Matched;
                foreach RouteNo in Matched do begin
                    if RouteList <> '' then
                        RouteList += ',';
                    RouteList += Format(RouteNo);
                end;
            end;
            CopyMsgCommon.RaiseCode(IssueName(FailureCode), StrSubstNo(RouteRowTxt, DataExchEntryNo, FailureLine, RouteList));
        end;
        RouteMgt.TargetsOf(Router.ID, Matched.Get(1), Targets);
        Target.ReadIsolation := IsolationLevel::ReadCommitted;
        foreach TargetId in Targets do begin
            FailureMapping := TargetId;
            FailureCode := FailureCode::Policy;
            MappingCheck.CheckExecutionOwner(TargetId);
            if RouteMgt.TargetProblem(Router, TargetId) <> '' then
                RaiseCode(FailureCode::Policy);
            Target.Get(TargetId);
            FailureCode := FailureCode::Failed;
            FailureTarget := 0;
            FailureSource := 0;
            if WorkMode = 'run' then
                LogSetupWrite(Target."Destination Table ID");
            CopyEntry(Target, SourceRecRef);
        end;
        Clear(FailureMapping);
    end;

    /// <summary>#410: logs a table this run writes under setup mode, once per run or batch. A router logs the tables of the targets it uses, never its own.</summary>
    local procedure LogSetupWrite(TableNo: Integer)
    var
        SetupMode: Codeunit "Bifrost Setup Mode ori";
    begin
        if LoggedTables.Contains(TableNo) then
            exit;
        LoggedTables.Add(TableNo);
        SetupMode.LogWrite(TableNo);
        OnAfterLogSetupWrite(TableNo);
    end;

    /// <summary>Lets the test app see which tables were logged; Foundation's telemetry event is internal.</summary>
    [InternalEvent(false)]
    local procedure OnAfterLogSetupWrite(TableNo: Integer)
    begin
    end;

    /// <summary>#410: a target writes under the router's run, so it passes the same start checks as a mapping that runs on its own. Every route needs a target.</summary>
    local procedure ValidateRouteTargets(Router: Record "Copy Table Mapping ori")
    var
        Route: Record "Copy Mapping Route ori";
        Rule: Record "Copy Field Rule ori";
        Target: Record "Copy Table Mapping ori";
        LookupTables: List of [Integer];
        Targets: List of [Guid];
        TargetId: Guid;
        LookupTableNo: Integer;
    begin
        if not MappingCheck.IsDataExch(Router) then
            RaiseCode(FailureCode::Policy);
        // IsEmpty answers true without read permission, so an unreadable lookup would look like "not exists".
        RouteMgt.LookupTables(Router.ID, LookupTables);
        foreach LookupTableNo in LookupTables do
            MappingCheck.CheckTable(LookupTableNo, false);
        Target.ReadIsolation := IsolationLevel::ReadCommitted;
        Route.SetRange("Router Mapping ID", Router.ID);
        if Route.FindSet() then
            repeat
                RouteMgt.TargetsOf(Router.ID, Route."Route No.", Targets);
                if Targets.Count() = 0 then
                    RaiseCode(FailureCode::Policy);
                if RouteMgt.ConditionProblem(Router, Route."Route No.") <> '' then
                    RaiseCode(FailureCode::Policy);
                foreach TargetId in Targets do begin
                    if RouteMgt.TargetProblem(Router, TargetId) <> '' then
                        RaiseCode(FailureCode::Policy);
                    MappingCheck.CheckExecutionOwner(TargetId);
                    Target.Get(TargetId);
                    MappingCheck.CheckCopyContext(Target, IsBackgroundSession());
                    MappingCheck.ValidateExecutionHeader(Target);
                    Rule.SetRange("Mapping ID", TargetId);
                    if Rule.IsEmpty() then begin
                        FailureCode := FailureCode::NoFieldRules;
                        RaiseCode(FailureCode);
                    end;
                end;
            until Route.Next() = 0;
    end;

    /// <summary>
    /// #405: runs the key-field Validate deferred by the key pass. A new record validates each mapped key value from its
    /// initial value in rule order, as before. An existing record validates its stored key value against the stored record,
    /// so a key such as Purchase Header "No." is not checked as a manual number against a blank record.
    /// </summary>
    local procedure ValidateDeferredKeys(var Destination: RecordRef; Exists: Boolean)
    var
        Mapped: RecordRef;
        Initial: RecordRef;
        Target: FieldRef;
        NewValue: Variant;
        Index: Integer;
    begin
        if DeferredKeyTargets.Count() = 0 then
            exit;
        if not Exists then begin
            Mapped := Destination.Duplicate();
            Initial.Open(Destination.Number(), true);
            Initial.Init();
            foreach Index in DeferredKeyTargets do
                Destination.Field(Index).Value := Initial.Field(Index).Value;
            Initial.Close();
        end;
        for Index := 1 to DeferredKeyTargets.Count() do begin
            FailureTarget := DeferredKeyTargets.Get(Index);
            FailureSource := DeferredKeySources.Get(Index);
            FailureCode := FailureCode::Validation;
            Target := Destination.Field(FailureTarget);
            if Exists then
                NewValue := Target.Value
            else
                NewValue := Mapped.Field(FailureTarget).Value;
            ArmWriteLeak();
            Target.Validate(NewValue);
            DisarmWriteLeak();
        end;
        Clear(DeferredKeyTargets);
        Clear(DeferredKeySources);
    end;

    /// <summary>#497: keeps the record as it is just before the insert, and the fields whose rule values must survive it. Primary key, blob and empty values are left to the insert trigger.</summary>
    local procedure RememberRuleValues(Destination: RecordRef; var Mapped: RecordRef; var KeptFields: List of [Integer])
    var
        Target: FieldRef;
        FieldNo: Integer;
    begin
        Clear(KeptFields);
        foreach FieldNo in RuleTargets do begin
            Target := Destination.Field(FieldNo);
            if not (KeptFields.Contains(FieldNo) or IsPrimaryKeyField(Destination, FieldNo) or (Target.Type = FieldType::Blob)) then
                if not IsEmptyValue(Target) then
                    KeptFields.Add(FieldNo);
        end;
        if KeptFields.Count() > 0 then
            Mapped := Destination.Duplicate();
    end;

    /// <summary>
    /// #497: an insert trigger can replace a mapped value (Purchase Header sets Document Date to the work date). Changed fields are set again
    /// in rule order, validated when the rule validates. A field that still differs, for example because a later validation changed it,
    /// is assigned directly. The record is then saved once, without the modify trigger, in the same transaction as the insert.
    /// </summary>
    local procedure RestoreRuleValues(var Destination: RecordRef; Mapped: RecordRef; KeptFields: List of [Integer])
    var
        Stored: RecordRef;
        Target: FieldRef;
        FieldNo: Integer;
        Index: Integer;
    begin
        if not AnyFieldDiffers(Destination, Mapped, KeptFields) then
            exit;
        // Read the inserted record again: an event after the insert may have saved its own change.
        Stored.Open(Destination.Number());
        if Stored.GetBySystemId(Destination.Field(Destination.SystemIdNo()).Value) then
            Destination := Stored;
        for Index := 1 to RuleTargets.Count() do begin
            FieldNo := RuleTargets.Get(Index);
            if KeptFields.Contains(FieldNo) then begin
                Target := Destination.Field(FieldNo);
                if ScalarText(Target) <> ScalarText(Mapped.Field(FieldNo)) then begin
                    FailureTarget := FieldNo;
                    FailureSource := RuleSources.Get(Index);
                    FailureCode := FailureCode::Validation;
                    ArmWriteLeak();
                    if RuleValidates.Get(Index) then
                        Target.Validate(Mapped.Field(FieldNo).Value)
                    else
                        Target.Value := Mapped.Field(FieldNo).Value;
                    DisarmWriteLeak();
                end;
            end;
        end;
        foreach FieldNo in KeptFields do begin
            Target := Destination.Field(FieldNo);
            if ScalarText(Target) <> ScalarText(Mapped.Field(FieldNo)) then
                Target.Value := Mapped.Field(FieldNo).Value;
        end;
        FailureTarget := 0;
        FailureSource := 0;
        FailureCode := FailureCode::"Trigger";
        ArmWriteLeak();
        Destination.Modify(false);
        DisarmWriteLeak();
    end;

    local procedure AnyFieldDiffers(Destination: RecordRef; Mapped: RecordRef; KeptFields: List of [Integer]): Boolean
    var
        FieldNo: Integer;
    begin
        foreach FieldNo in KeptFields do
            if ScalarText(Destination.Field(FieldNo)) <> ScalarText(Mapped.Field(FieldNo)) then
                exit(true);
        exit(false);
    end;

    /// <summary>#497: an empty date, time, text, number or ID lets the insert trigger fill in its default. No and the first option value are values.</summary>
    local procedure IsEmptyValue(Target: FieldRef): Boolean
    var
        Value: Text;
    begin
        if Target.Type in [FieldType::Boolean, FieldType::Option] then
            exit(false);
        Value := Format(Target.Value, 0, 9);
        case Target.Type of
            FieldType::Integer, FieldType::Decimal, FieldType::BigInteger, FieldType::Duration:
                exit(Value = '0');
            FieldType::Guid:
                exit(DelChr(Value, '=', '{}-0') = '');
        end;
        exit(Value = '');
    end;

    local procedure IsPrimaryKeyField(Destination: RecordRef; FieldNo: Integer): Boolean
    var
        PrimaryKey: KeyRef;
        Index: Integer;
    begin
        PrimaryKey := Destination.KeyIndex(1);
        for Index := 1 to PrimaryKey.FieldCount() do
            if PrimaryKey.FieldIndex(Index).Number() = FieldNo then
                exit(true);
        exit(false);
    end;

    local procedure FindExisting(DestRecRef: RecordRef; var ExistingRecRef: RecordRef): Boolean
    var
        PrimaryKey: KeyRef;
        Index: Integer;
        FieldNo: Integer;
        Name: Text;
        Names: List of [Text];
    begin
        // #338: this lookup is part of the write path and returns no row values. A Foundation read
        // restriction must not survive as the Conversion label left on the last key field.
        FailureCode := FailureCode::Policy;
        FailureTarget := 0;
        FailureSource := 0;
        MappingCheck.CheckTable(DestRecRef.Number(), true);
        ExistingRecRef.Open(DestRecRef.Number());
        if not ExistingRecRef.ReadPermission() then
            RaiseCode(FailureCode::Policy);
        if EntryMapping."Match Strategy" = EntryMapping."Match Strategy"::Fields then begin
            Names := EntryMapping."Match Fields".Split(',');
            foreach Name in Names do begin
                FieldNo := ResolveFieldNo(DestRecRef, Name.Trim());
                ExistingRecRef.Field(FieldNo).SetRange(DestRecRef.Field(FieldNo).Value());
            end;
        end else begin
            PrimaryKey := DestRecRef.KeyIndex(1);
            for Index := 1 to PrimaryKey.FieldCount() do begin
                FieldNo := PrimaryKey.FieldIndex(Index).Number();
                ExistingRecRef.Field(FieldNo).SetRange(DestRecRef.Field(FieldNo).Value());
            end;
        end;
        exit(ExistingRecRef.FindFirst());
    end;

    local procedure CopyExistingValues(ExistingRecRef: RecordRef; var DestRecRef: RecordRef)
    var
        TempBlob: Codeunit "Temp Blob";
        Source: FieldRef;
        Target: FieldRef;
        Index: Integer;
    begin
        for Index := 1 to ExistingRecRef.FieldCount() do begin
            Source := ExistingRecRef.FieldIndex(Index);
            if Source.Active() and (Source.Class = FieldClass::Normal) and (Source.Number < 2000000000) then begin
                Target := DestRecRef.Field(Source.Number);
                case Source.Type of
                    FieldType::Media, FieldType::MediaSet:
                        ;
                    FieldType::Blob:
                        begin
                            Source.CalcField();
                            TempBlob.FromFieldRef(Source);
                            TempBlob.ToFieldRef(Target);
                        end;
                    else
                        Target.Value := Source.Value;
                end;
            end;
        end;
    end;

    local procedure ApplyConfigurationPackage(var LocalRecRef: RecordRef; DataTemplateCode: Code[10]; var WriteFieldNos: List of [Integer])
    var
        Line: Record "Config. Template Line";
        Convert: Codeunit "Config. Validate Management";
        TargetField: FieldRef;
    begin
        if DataTemplateCode = '' then
            exit;
        Line.SetLoadFields("Field ID", "Default Value", "Language ID");
        Line.SetRange("Data Template Code", DataTemplateCode);
        Line.SetRange(Type, Line.Type::Field);
        Line.SetFilter("Field ID", '<>%1', 0);
        if Line.FindSet() then
            repeat
                FailureTarget := Line."Field ID";
                FailureSource := 0;
                FailureCode := FailureCode::Conversion;
                TargetField := LocalRecRef.Field(Line."Field ID");
                ArmWriteLeak();
                Convert.ValidateFieldValue(LocalRecRef, TargetField, Line."Default Value", false, Line."Language ID");
                DisarmWriteLeak();
                WriteFieldNos.Add(Line."Field ID");
            until Line.Next() = 0;
        if WorkMode = 'run' then
            OnAfterApplyConfigurationPackage(LocalRecRef, DataTemplateCode);
    end;

    local procedure CopyFields(TableMappingID: Guid; var SourceRecRef: RecordRef; var DestRecRef: RecordRef; PrimaryKeyFields: Boolean; ExistingRecord: Boolean; var WriteFieldNos: List of [Integer]) HasChangedValue: Boolean
    var
        Rule: Record "Copy Field Rule ori";
        TempSequences: Record Integer temporary;
        Target: FieldRef;
        IsHandled: Boolean;
        Changed: Boolean;
    begin
        if WorkMode = 'run' then
            OnBeforeCopyFields(TableMappingID, SourceRecRef, DestRecRef, IsHandled);
        if IsHandled then
            exit;
        Rule.SetRange("Mapping ID", TableMappingID);
        if Rule.FindSet() then
            repeat
                if not TempSequences.Get(Rule."Sequence No.") then begin
                    TempSequences.Number := Rule."Sequence No.";
                    TempSequences.Insert();
                end;
            until Rule.Next() = 0;
        if TempSequences.FindSet() then
            repeat
                Rule.SetRange("Sequence No.", TempSequences.Number);
                // #414: a skipped row leaves this loop early, so the rules are read in bounded pages.
                if Rule.Find('-') then
                    repeat
                        if IsMatchField(DestRecRef, Rule."Destination Field ID") = PrimaryKeyFields then begin
                            Target := DestRecRef.Field(Rule."Destination Field ID");
                            Changed := CopyValue(Rule, SourceRecRef, Target);
                            if SkipCurrentRow then
                                exit(false);
                            if (not ExistingRecord) or Changed then
                                WriteFieldNos.Add(Rule."Destination Field ID");
                            HasChangedValue := HasChangedValue or Changed;
                        end;
                    until Rule.Next() = 0;
            until TempSequences.Next() = 0;
        if WorkMode = 'run' then
            OnAfterCopyFields(TableMappingID, SourceRecRef, DestRecRef, PrimaryKeyFields, ExistingRecord, HasChangedValue);
    end;

    local procedure IsMatchField(Destination: RecordRef; FieldNo: Integer): Boolean
    var
        PrimaryKey: KeyRef;
        Names: List of [Text];
        Name: Text;
        Index: Integer;
    begin
        if EntryMapping."Match Strategy" = EntryMapping."Match Strategy"::Fields then begin
            Names := EntryMapping."Match Fields".Split(',');
            foreach Name in Names do
                if ResolveFieldNo(Destination, Name.Trim()) = FieldNo then
                    exit(true);
        end;
        PrimaryKey := Destination.KeyIndex(1);
        for Index := 1 to PrimaryKey.FieldCount() do
            if PrimaryKey.FieldIndex(Index).Number() = FieldNo then
                exit(true);
        exit(false);
    end;

    local procedure CopyValue(FieldMapping: Record "Copy Field Rule ori"; var SourceRecRef: RecordRef; var DestFldRef: FieldRef) HasChangedValue: Boolean
    var
        TempBlob: Codeunit "Temp Blob";
        Source: FieldRef;
        OldValue: Variant;
        NewValue: Variant;
        OldValueText: Text;
        IsHandled: Boolean;
        Validate: Boolean;
    begin
        if WorkMode = 'run' then
            OnBeforeCopyValue(FieldMapping, SourceRecRef, DestFldRef, IsHandled);
        if IsHandled then
            exit;
        FailureTarget := FieldMapping."Destination Field ID";
        FailureSource := FieldMapping."Source Field ID";
        FailureCode := FailureCode::Conversion;
        if FieldMapping."Value Source" = FieldMapping."Value Source"::Parameter then
            Source := Parameters.SourceField(FieldMapping, DestFldRef)
        else
        if FieldMapping."Source Field ID" <> 0 then
            if MappingCheck.IsDataExch(WorkMapping) then begin
                // #353: column values come through the adapter, never through SourceRecRef.Field(n).
                Source := ReadColumn(FieldMapping."Source Field ID", DestFldRef.Type = FieldType::Blob);
                if (DestFldRef.Type <> FieldType::Blob) and TempColumn.Overflow then
                    RaiseCode(FailureCode::Conversion);
            end else
                Source := SourceRecRef.Field(FieldMapping."Source Field ID");
        if DestFldRef.Type in [FieldType::Media, FieldType::MediaSet] then begin
            FailureCode := FailureCode::UnsupportedFieldType;
            RaiseCode(FailureCode);
        end;
        if DestFldRef.Type = FieldType::Blob then begin
            Source.CalcField();
            TempBlob.FromFieldRef(Source);
            TempBlob.ToFieldRef(DestFldRef);
            exit(true);
        end;
        OldValue := DestFldRef.Value;
        OldValueText := ScalarText(DestFldRef);
        case FieldMapping.Transform of
            FieldMapping.Transform::AutoIncrement:
                DestFldRef.Value := 0;
            FieldMapping.Transform::ParentKey:
                ResolveParentKey(FieldMapping, SourceRecRef, DestFldRef);
            FieldMapping.Transform::Parse:
                begin
                    FailureCode := FailureCode::ParseFailed;
                    // An empty value under Empty Handling = Blank assigns nothing; the row and its other rules continue.
                    if not MappingCheck.ApplyParse(FieldMapping, Source, DestFldRef) then begin
                        FailureCode := FailureCode::Conversion;
                        exit(false);
                    end;
                    FailureCode := FailureCode::Conversion;
                    if FieldMapping."Require Related" then begin
                        FailureCode := FailureCode::RelatedRecord;
                        MappingCheck.CheckRelated(DestFldRef);
                        FailureCode := FailureCode::Conversion;
                    end;
                end;
            else begin
                if FieldMapping."Require Related" then
                    FailureCode := FailureCode::RelatedRecord;
                SkipCurrentRow := not MappingCheck.ApplyRule(FieldMapping, Source, DestFldRef);
                if SkipCurrentRow then
                    exit(false);
            end;
        end;
        NewValue := DestFldRef.Value;
        HasChangedValue := OldValueText <> ScalarText(DestFldRef);
        Validate := EntryMapping."Validate Fields";
        case FieldMapping."Validate Field" of
            FieldMapping."Validate Field"::Yes:
                Validate := true;
            FieldMapping."Validate Field"::No:
                Validate := false;
        end;
        if (WorkMode = 'run') and (FieldMapping.Transform <> FieldMapping.Transform::AutoIncrement) then begin
            RuleTargets.Add(FieldMapping."Destination Field ID");
            RuleSources.Add(FieldMapping."Source Field ID");
            RuleValidates.Add(Validate);
        end;
        if Validate and (WorkMode = 'run') and (FieldMapping.Transform <> FieldMapping.Transform::AutoIncrement) and DeferKeyValidation then begin
            DeferredKeyTargets.Add(FieldMapping."Destination Field ID");
            DeferredKeySources.Add(FieldMapping."Source Field ID");
            Validate := false;
        end;
        if Validate and (WorkMode = 'run') and (FieldMapping.Transform <> FieldMapping.Transform::AutoIncrement) then begin
            FailureCode := FailureCode::Validation;
            DestFldRef.Value := OldValue;
            ArmWriteLeak();
            DestFldRef.Validate(NewValue);
            DisarmWriteLeak();
        end;
        if WorkMode = 'run' then
            OnAfterCopyValue(FieldMapping, SourceRecRef, DestFldRef);
        if FieldMapping."Value Source" = FieldMapping."Value Source"::Parameter then
            Parameters.Disarm();
    end;

    local procedure ScalarText(Field: FieldRef): Text
    var
        Ordinal: Integer;
    begin
        if Field.Type = FieldType::Option then begin
            Ordinal := Field.Value;
            exit(Format(Ordinal, 0, 9));
        end;
        exit(Format(Field.Value, 0, 9));
    end;

    local procedure ResolveParentKey(Rule: Record "Copy Field Rule ori"; Source: RecordRef; var Target: FieldRef)
    var
        Parent: Record "Copy Table Mapping ori";
        Map: Record "Copy Key Map ori";
        ParentSource: RecordRef;
        ParentTarget: RecordRef;
        PrimaryKey: KeyRef;
        SourceId: Guid;
    begin
        FailureCode := FailureCode::MissingKeyMap;
        Parent.ReadIsolation := IsolationLevel::ReadCommitted;
        Parent.SetCurrentKey(Code);
        Parent.SetRange(Code, Rule."Argument 1");
        Parent.SetRange(SystemModifiedBy, MappingCheck.GetCallerUserSecurityId());
        if not Parent.FindFirst() then
            RaiseCode(FailureCode::NotFound);
        if MappingCheck.IsDataExch(WorkMapping) then begin
            ResolveDataExchParent(Parent, Rule, Source, Target);
            exit;
        end;
        if Rule."Source Field ID" = 0 then
            RaiseCode(FailureCode);
        ParentSource.Open(Parent."Source Table ID");
        PrimaryKey := ParentSource.KeyIndex(1);
        if PrimaryKey.FieldCount <> 1 then
            RaiseCode(FailureCode);
        PrimaryKey.FieldIndex(1).SetRange(Source.Field(Rule."Source Field ID").Value);
        if not ParentSource.FindFirst() then
            RaiseCode(FailureCode);
        SourceId := ParentSource.Field(2000000000).Value;
        if not Map.Get(Parent.ID, SourceId) then
            RaiseCode(FailureCode);
        OpenMappedTarget(Map, Parent."Destination Table ID", ParentTarget);
        Target.Value := ParentTarget.Field(ResolveFieldNo(ParentTarget, Rule."Argument 2")).Value;
        ParentTarget.Close();
        ParentSource.Close();
    end;

    /// <summary>#353: owner check on the Data Exch. header only; no Data Exch. Field row is read before it passes.</summary>
    local procedure CheckDataExchEntry(Mapping: Record "Copy Table Mapping ori")
    begin
        if not DataExchEntryAccessible(Mapping) then begin
            // #354: the work result reports NotFound, not the code of the last row step.
            FailureCode := FailureCode::NotFound;
            RaiseCode(FailureCode::NotFound);
        end;
    end;

    /// <summary>#354: the header-only check without raising: the entry exists, the caller owns it and its Def Code is the mapping's.</summary>
    internal procedure DataExchEntryAccessible(Mapping: Record "Copy Table Mapping ori"): Boolean
    var
        DataExch: Record "Data Exch.";
        Owner: Guid;
    begin
        DataExch.SetLoadFields("Data Exch. Def Code");
        if (DataExchEntryNo = 0) or not DataExch.Get(DataExchEntryNo) then
            exit(false);
        Owner := DataExch.SystemCreatedBy;
        OnAfterGetDataExchOwner(DataExchEntryNo, Owner);
        exit((Owner = MappingCheck.GetCallerUserSecurityId()) and (DataExch."Data Exch. Def Code" = Mapping."Data Exch. Def Code"));
    end;

    /// <summary>#354 AC5 (ruling 7806172738 point 2a): a queued Data Exchange job whose entry is gone records one Failed run row with NotFound and the entry number, commits it, then raises ORI-COPY-NotFound. Nothing is read or written.</summary>
    internal procedure FailQueuedDataExchEntry(Mapping: Record "Copy Table Mapping ori")
    var
        CopyRun: Record "Copy Table Run ori";
    begin
        CopyRun.Init();
        CopyRun.ID := CreateGuid();
        CopyRun."Mapping ID" := Mapping.ID;
        CopyRun.Version := Mapping.Version;
        CopyRun.Atomic := true;
        CopyRun."Source Table ID" := Mapping."Source Table ID";
        CopyRun."Destination Table ID" := Mapping."Destination Table ID";
        CopyRun."Data Exch. Entry No." := DataExchEntryNo;
        CopyRun."Job Queue Entry ID" := JobQueueEntryId;
        CopyRun."Started At" := CurrentDateTime();
        CopyRun."Finished At" := CopyRun."Started At";
        CopyRun.Status := CopyRun.Status::Failed;
        CopyRun."Issue Code" := FailureCode::NotFound;
        CopyRun.Insert();
        Commit();
        RaiseCode(FailureCode::NotFound);
    end;

    /// <summary>#353: lets two-user isolation tests present a foreign entry owner without changing sign-in state.</summary>
    [IntegrationEvent(false, false)]
    local procedure OnAfterGetDataExchOwner(EntryNo: Integer; var Owner: Guid)
    begin
    end;

    local procedure CheckLineBelongsToEntry(Mapping: Record "Copy Table Mapping ori"; Source: RecordRef)
    var
        DataExchField: Record "Data Exch. Field";
    begin
        Source.SetTable(DataExchField);
        if (DataExchField."Data Exch. No." <> DataExchEntryNo) or (DataExchField."Data Exch. Line Def Code" <> Mapping."Data Exch. Line Def Code") then
            RaiseCode(FailureCode::NotFound);
        FailureLine := DataExchField."Line No.";
    end;

    /// <summary>#353: pages by Line No. in whole lines; the row identity is the line's first Data Exch. Field row in key order.</summary>
    local procedure LoadDataExchBatch(Mapping: Record "Copy Table Mapping ori"; LastSource: Guid; var Rows: List of [Guid]): Boolean
    var
        DataExchField: Record "Data Exch. Field";
        LastLine: Integer;
        ToLine: Integer;
        NextLine: Integer;
        Factor: BigInteger;
        HasLast: Boolean;
    begin
        Clear(Rows);
        if not IsNullGuid(LastSource) then begin
            if not DataExchField.GetBySystemId(LastSource) then
                RaiseCode(FailureCode::NotFound);
            if (DataExchField."Data Exch. No." <> DataExchEntryNo) or (DataExchField."Data Exch. Line Def Code" <> Mapping."Data Exch. Line Def Code") then
                RaiseCode(FailureCode::NotFound);
            LastLine := DataExchField."Line No.";
            HasLast := true;
        end;
        // #379: one ordered pass per batch instead of a FindFirst per line. The first row of each line in key order stays its identity.
        Clear(DataExchField);
        DataExchField.SetLoadFields("Line No.");
        DataExchField.SetRange("Data Exch. No.", DataExchEntryNo);
        DataExchField.SetRange("Data Exch. Line Def Code", Mapping."Data Exch. Line Def Code");
        // #414: a batch ends before the entry does, and a result set left before its end holds a SQL worker thread.
        // Each pass therefore reads a window of line numbers to its end. A gap in the numbers moves and widens the window.
        ToLine := WindowEnd(LastLine, Mapping."Batch Size");
        if HasLast then
            DataExchField.SetFilter("Line No.", '>%1&<=%2', LastLine, ToLine)
        else
            DataExchField.SetFilter("Line No.", '..%1', ToLine);
        Factor := 1;
        repeat
            if DataExchField.FindSet() then
                repeat
                    if not HasLast or (DataExchField."Line No." <> LastLine) then
                        if Rows.Count() < Mapping."Batch Size" then begin
                            Rows.Add(DataExchField.SystemId);
                            LastLine := DataExchField."Line No.";
                            HasLast := true;
                        end;
                until DataExchField.Next() = 0;
            if Rows.Count() >= Mapping."Batch Size" then
                exit(true);
            DataExchField.SetFilter("Line No.", '>%1', ToLine);
            if not DataExchField.FindFirst() then
                exit(Rows.Count() <> 0);
            NextLine := DataExchField."Line No.";
            Factor := Factor * 2;
            if Factor < NextLine - ToLine then
                Factor := NextLine - ToLine;
            ToLine := WindowEnd(NextLine - 1, (Mapping."Batch Size" - Rows.Count()) * Factor);
            DataExchField.SetRange("Line No.", NextLine, ToLine);
        until false;
    end;

    /// <summary>#414: the last line number of a window of the given width after a line, within the Integer range.</summary>
    local procedure WindowEnd(AfterLine: Integer; Width: BigInteger): Integer
    var
        LastPossible: BigInteger;
    begin
        LastPossible := 2147483647;
        if Width >= LastPossible - AfterLine then
            exit(2147483647);
        exit(AfterLine + Width);
    end;

    /// <summary>#353: fills the temporary buffer with the columns (Column No. above 0) of the current line, BLOB aware. It holds one line at a time.</summary>
    local procedure LoadColumns(Mapping: Record "Copy Table Mapping ori"; SourceRecRef: RecordRef)
    var
        Representative: Record "Data Exch. Field";
    begin
        SourceRecRef.SetTable(Representative);
        RouteMgt.LoadLineColumns(DataExchEntryNo, Mapping."Data Exch. Line Def Code", Representative."Line No.", TempColumn);
    end;

    /// <summary>#353: positions the buffer on the column (a missing column reads as empty text) and returns its Value or Value Blob field.</summary>
    local procedure ReadColumn(ColumnNo: Integer; AsBlob: Boolean): FieldRef
    begin
        if not TempColumn.Get(ColumnNo) then begin
            TempColumn.Init();
            TempColumn."Column No." := ColumnNo;
            TempColumn.Insert();
        end;
        if ColumnRef.Number <> 0 then
            ColumnRef.Close();
        ColumnRef.GetTable(TempColumn);
        if AsBlob then
            exit(ColumnRef.Field(TempColumn.FieldNo("Value Blob")));
        exit(ColumnRef.Field(TempColumn.FieldNo(Value)));
    end;

    /// <summary>#353: links a child line to its header by Node ID / Parent Node ID, then reads the parent's key map row.</summary>
    local procedure ResolveDataExchParent(Parent: Record "Copy Table Mapping ori"; Rule: Record "Copy Field Rule ori"; Source: RecordRef; var Target: FieldRef)
    var
        ChildLine: Record "Data Exch. Field";
        ParentLine: Record "Data Exch. Field";
        Representative: Record "Data Exch. Field";
        Map: Record "Copy Key Map ori";
        ParentTarget: RecordRef;
        ParentNodeId: Text[250];
    begin
        Source.SetTable(Representative);
        ChildLine.SetRange("Data Exch. No.", DataExchEntryNo);
        ChildLine.SetRange("Data Exch. Line Def Code", WorkMapping."Data Exch. Line Def Code");
        ChildLine.SetRange("Line No.", Representative."Line No.");
        ChildLine.SetRange("Column No.", -1);
        if not ChildLine.FindFirst() then
            RaiseCode(FailureCode);
        ParentNodeId := ChildLine."Parent Node ID";
        if ParentNodeId = '' then
            RaiseCode(FailureCode);
        ParentLine.SetRange("Data Exch. No.", DataExchEntryNo);
        ParentLine.SetRange("Data Exch. Line Def Code", Parent."Data Exch. Line Def Code");
        ParentLine.SetRange("Column No.", -1);
        ParentLine.SetRange("Node ID", ParentNodeId);
        if not ParentLine.FindFirst() then
            RaiseCode(FailureCode);
        Clear(Representative);
        Representative.SetRange("Data Exch. No.", DataExchEntryNo);
        Representative.SetRange("Data Exch. Line Def Code", Parent."Data Exch. Line Def Code");
        Representative.SetRange("Line No.", ParentLine."Line No.");
        Representative.FindFirst();
        if not Map.Get(Parent.ID, Representative.SystemId) then
            RaiseCode(FailureCode);
        OpenMappedTarget(Map, Parent."Destination Table ID", ParentTarget);
        Target.Value := ParentTarget.Field(ResolveFieldNo(ParentTarget, Rule."Argument 2")).Value;
        ParentTarget.Close();
    end;

    /// <summary>#353: backstop for retention deletes: a mapping's rows of entries that no longer exist are removed on its next run.</summary>
    local procedure PurgeStaleKeyMapRows(Mapping: Record "Copy Table Mapping ori")
    var
        Map: Record "Copy Key Map ori";
        DataExch: Record "Data Exch.";
    begin
        if not MappingCheck.IsDataExch(Mapping) then
            exit;
        Map.SetRange("Mapping ID", Mapping.ID);
        Map.SetFilter("Data Exch. Entry No.", '<>0');
        if Map.FindSet(true) then
            repeat
                if not DataExch.Get(Map."Data Exch. Entry No.") then
                    Map.Delete();
            until Map.Next() = 0;
    end;

    local procedure ResolveFieldNo(TableRef: RecordRef; Name: Text): Integer
    var
        TargetField: FieldRef;
        Index: Integer;
        Number: Integer;
    begin
        if Evaluate(Number, Name, 9) then
            if TableRef.FieldExist(Number) then
                exit(Number);
        for Index := 1 to TableRef.FieldCount() do begin
            TargetField := TableRef.FieldIndex(Index);
            if LowerCase(TargetField.Name) = LowerCase(Name) then
                exit(TargetField.Number);
        end;
        RaiseCode(FailureCode::Policy);
    end;

    local procedure InitCheckpoint(MappingId: Guid; RunId: Guid)
    var
        Map: Record "Copy Key Map ori";
        EmptyId: Guid;
    begin
        if not Map.Get(MappingId, EmptyId) then begin
            Map.Init();
            Map."Mapping ID" := MappingId;
            Map.Insert();
        end;
        Map."Run ID" := RunId;
        Clear(Map.Checkpoint);
        Map.Modify();
    end;

    local procedure SaveCheckpoint(MappingId: Guid; RunId: Guid; SourceId: Guid)
    var
        Map: Record "Copy Key Map ori";
        EmptyId: Guid;
    begin
        Map.Get(MappingId, EmptyId);
        Map."Run ID" := RunId;
        Map.Checkpoint := SourceId;
        Map.Modify();
    end;

    local procedure StoreSnapshot(MappingId: Guid; SourceId: Guid; Target: RecordRef)
    var
        Map: Record "Copy Key Map ori";
        TargetId: Guid;
    begin
        TargetId := Target.Field(2000000000).Value;
        // #379: insert first. A Get that misses inside the open atomic write transaction slowed every
        // later row (8,000 lines: 69 s write with Get first, 21 s with insert first). Only an existing row
        // (resume or a repeated run) is read and updated.
        Map.Init();
        Map."Mapping ID" := MappingId;
        Map."Source SystemId" := SourceId;
        if MappingCheck.IsDataExch(WorkMapping) then
            Map."Data Exch. Entry No." := DataExchEntryNo;
        if not IsNullGuid(TargetId) then
            Map."Target SystemId" := TargetId;
        if Map.Insert() then
            exit;
        Map.Get(MappingId, SourceId);
        if MappingCheck.IsDataExch(WorkMapping) then
            Map."Data Exch. Entry No." := DataExchEntryNo;
        if not IsNullGuid(TargetId) then
            Map."Target SystemId" := TargetId;
        // Checkpoints contain identity only. Read existing values natively under BC permissions.
        Clear(Map."Target Snapshot");
        Map.Modify();
    end;

    local procedure OpenMappedTarget(var Map: Record "Copy Key Map ori"; TableNo: Integer; var Target: RecordRef)
    begin
        MappingCheck.CheckTable(TableNo, false);
        Target.Open(TableNo);
        if IsNullGuid(Map."Target SystemId") then begin
            // Released checkpoints could lose the SystemId during a modify. Recover their key once.
            RestoreSnapshot(Map, Target);
            if not Target.Find('=') then
                RaiseCode(FailureCode::MissingKeyMap);
            Map."Target SystemId" := Target.Field(2000000000).Value;
            Map.Modify();
        end else
            if not Target.GetBySystemId(Map."Target SystemId") then
                RaiseCode(FailureCode::MissingKeyMap);
    end;

    local procedure RestoreSnapshot(var Map: Record "Copy Key Map ori"; var Target: RecordRef)
    var
        Convert: Codeunit "Config. Validate Management";
        SnapshotField: FieldRef;
        Stream: InStream;
        Number: Integer;
        Ordinal: Integer;
        Value: Text;
    begin
        Map.CalcFields("Target Snapshot");
        Map."Target Snapshot".CreateInStream(Stream, TextEncoding::UTF8);
        while not Stream.EOS() do begin
            Stream.Read(Number);
            Stream.Read(Value);
            SnapshotField := Target.Field(Number);
            if SnapshotField.Type = FieldType::Option then begin
                Evaluate(Ordinal, Value, 9);
                SnapshotField.Value := Ordinal;
            end else
                if SnapshotField.Type in [FieldType::Text, FieldType::Code] then
                    SnapshotField.Value := Value
                else
                    Convert.EvaluateTextToFieldRef(Value, SnapshotField, false);
        end;
    end;

    local procedure AddIssue(RunId: Guid; Code: Enum "Copy Issue Code ori"; TargetNo: Integer; SourceNo: Integer)
    var
        Issue: Record "Copy Table Run Issue ori";
    begin
        AggregateIssue(Issue, RunId, Code, TargetNo, SourceNo);
    end;

    local procedure AggregateIssue(var Issue: Record "Copy Table Run Issue ori"; RunId: Guid; Code: Enum "Copy Issue Code ori"; TargetNo: Integer; SourceNo: Integer)
    begin
        if not Issue.Get(RunId, Code, TargetNo, SourceNo) then begin
            Issue.Init();
            Issue."Run ID" := RunId;
            Issue.Code := Code;
            Issue."Target Field No." := TargetNo;
            Issue."Source Field No." := SourceNo;
            Issue.Insert();
        end;
        Issue.Count += 1;
        if MappingCheck.IsDataExch(WorkMapping) then
            Issue.AddSample(FailureLine);
        if RouteMgt.HasRoutes(WorkMapping.ID) then
            Issue.AddTargetDetail(FailureMapping, FailureLine);
        if Code in [Code::RouteUnmatched, Code::RouteAmbiguous] then begin
            Issue."Data Exch. Entry No." := DataExchEntryNo;
            Issue.AddRoutes(FailureRoutes);
        end;
        Issue.Modify();
    end;

    local procedure Classify(RuntimeCode: Text; Code: Enum "Copy Issue Code ori"): Enum "Copy Issue Code ori"
    begin
        // #498: a lock can hit any phase, so it is checked before the phase code.
        if CopyMsgCommon.IsLockCode(RuntimeCode) then
            exit(Code::RecordLocked);
        if RuntimeCode.Contains('DuplicateKey') then
            exit(Code::DuplicateKey);
        if Code = Code::None then
            exit(Code::Failed);
        exit(Code);
    end;

    local procedure ArmWriteLeak()
    begin
        WriteLeakArmed := InGroupWrite and (WorkMode = 'run');
    end;

    local procedure DisarmWriteLeak()
    begin
        WriteLeakArmed := false;
    end;

    local procedure IssueName(Code: Enum "Copy Issue Code ori"): Text
    var
        Index: Integer;
    begin
        Index := Code.Ordinals().IndexOf(Code.AsInteger());
        if Index = 0 then
            exit('Failed');
        exit(Code.Names().Get(Index));
    end;

    local procedure RaiseCode(Code: Enum "Copy Issue Code ori")
    begin
        CopyMsgCommon.RaiseCode(Code.Names().Get(Code.Ordinals().IndexOf(Code.AsInteger())), '');
    end;

    /// <summary>#500: raised for each check of a mapping, so a test can count the checks of a preview.</summary>
    [InternalEvent(false)]
    local procedure OnValidateStart(MappingId: Guid)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterFindRunSession(ServerInstanceId: Integer; RunSessionId: Integer; var Found: Boolean; var SessionUniqueId: Guid)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterCopyBatch(MappingId: Guid; RunId: Guid; BatchNo: Integer)
    begin
    end;
    [IntegrationEvent(false, false)]
    local procedure OnAfterApplyConfigurationPackage(var LocalRecRef: RecordRef; DataTemplateCode: Code[10])
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterCopyEntry(EntryCreated: Boolean; DestRecRef: RecordRef; var TableMapping: Record "Copy Table Mapping ori"; SourceRecRef: RecordRef)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterCopyFields(TableMappingID: Guid; var SourceRecRef: RecordRef; var DestRecRef: RecordRef; PrimaryKeyFields: Boolean; ExistingRecord: Boolean; var HasChangedValue: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterCopyValue(FieldMapping: Record "Copy Field Rule ori"; var SourceRecRef: RecordRef; var DestFldRef: FieldRef)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeCopyEntry(var TableMapping: Record "Copy Table Mapping ori"; SourceRecRef: RecordRef; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeCopyFields(TableMappingID: Guid; var SourceRecRef: RecordRef; var DestRecRef: RecordRef; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeCopyValue(FieldMapping: Record "Copy Field Rule ori"; var SourceRecRef: RecordRef; var DestFldRef: FieldRef; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeInsertNewEntry(var TableMapping: Record "Copy Table Mapping ori"; SourceRecRef: RecordRef; var DestRecRef: RecordRef; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeUpdateExistingEntry(TableMapping: Record "Copy Table Mapping ori"; var SourceRecRef: RecordRef; var ExistingRecRef: RecordRef; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterTransferTableData(var TableMapping: Record "Copy Table Mapping ori")
    begin
    end;
}
