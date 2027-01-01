/// <summary>
/// Executes the Orchestrator.CopyMapping.Preview/Run/Enqueue and Orchestrator.CopyRun.Get message types (#285) on top of
/// the native copy engine (#283). Responses hold counts, codes and field names only.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;
using System.Threading;

codeunit 10035489 "Copy Msg Handler ori"
{
    Access = Internal;
    Permissions =
        tabledata "Copy Table Mapping ori" = R,
        tabledata "Copy Table Run ori" = R,
        tabledata "Copy Table Run Issue ori" = R,
        tabledata "Copy Key Map ori" = R;

    procedure ExecutePreview(var Argument: Record "Message Argument ori")
    var
        Mapping: Record "Copy Table Mapping ori";
        Child: Record "Copy Table Mapping ori";
        TempIssues: Record "Copy Table Run Issue ori" temporary;
        TempChildIssues: Record "Copy Table Run Issue ori" temporary;
        Common: Codeunit "Copy Msg Common ori";
        RouteMgt: Codeunit "Copy Route Mgt ori";
        RequestJson: JsonObject;
        ResponseJson: JsonObject;
        CountsJson: JsonObject;
        PlanJson: JsonObject;
        FieldsJson: JsonArray;
        Level: Text;
        ResultCode: Text;
        Sample: Integer;
        Inserted: Integer;
        Modified: Integer;
        Skipped: Integer;
        Failed: Integer;
        Matched: Integer;
        SamplePresent: Boolean;
        Children: List of [Guid];
        ChildId: Guid;
        IssuesJson: JsonArray;
        MappingsJson: JsonObject;
        PlanMappings: JsonObject;
        ChildInserted: Integer;
        ChildModified: Integer;
        ChildSkipped: Integer;
        ChildFailed: Integer;
        TotalIssues: Integer;
        EntryNo: Integer;
        RoutingTruncated: Boolean;
    begin
        Parameters.Reset();
        RequestJson := Argument.GetRequestJson();
        if not Common.ResolveMapping(Argument, RequestJson, Mapping, false) then
            exit;
        if not Common.ReadSourceFilter(Argument, RequestJson, Mapping, EntryNo) then
            exit;
        if not Common.CheckClassification(Argument, Mapping) then
            exit;
        if not ReadAtomic(Argument, RequestJson, Mapping) then
            exit;
        if not Common.CheckPosting(Argument, Mapping) then
            exit;
        if not Common.ReadParameters(Argument, RequestJson, Mapping.ID) then
            exit;
        Level := Common.ReadText(RequestJson, 'level').ToLower();
        if Level = '' then
            Level := 'simulate';
        if not (Level in ['schema', 'simulate', 'trial']) then begin
            Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameter, StrSubstNo(LevelErr, Level), 'level', Level, LevelExpectedTok, LevelNextTok);
            exit;
        end;
        if not Common.ReadInteger(Argument, RequestJson, 'sampleSize', Sample, SamplePresent) then
            exit;
        if SamplePresent and ((Sample < 1) or (Sample > 1000)) then begin
            Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameter, SampleErr, 'sampleSize', Format(Sample), SampleExpectedTok, SampleNextTok);
            exit;
        end;
        // #285 AC10 (ruling 7580774898): every level runs its checks through an isolated Codeunit.Run, which an open write transaction refuses.
        if Argument."Omit Commit" or Database.IsInWriteTransaction() then begin
            Common.RespondCode(Argument, 'OpenTransaction');
            exit;
        end;

        if not SamplePresent then
            Sample := DefaultSampleSize();
        ResultCode := PreviewMapping(Common, Mapping.ID, Level, Argument."Omit Commit", Sample, TempIssues, Inserted, Modified, Skipped);
        if ResultCode <> '' then begin
            Common.RespondCode(Argument, ResultCode);
            exit;
        end;
        Mapping.Get(Mapping.ID);
        if not ReadAtomic(Argument, RequestJson, Mapping) then
            exit;
        Matched := Common.SourceCount(Mapping);
        // #384 ruling 7849599866: a deleting mapping gets the same Atomic Max Rows precheck as Run, before any success answer.
        if Mapping."Delete Source After Copy" then
            if not CheckAtomicRows(Argument, Common, Mapping, Matched) then
                exit;
        Failed := IssueTotal(TempIssues);
        IssuesJson := Common.IssuesJson(TempIssues, Mapping);
        FieldsJson := Common.FieldsJson(Argument, Mapping);
        TotalIssues := Failed;

        // #285 D5: a root mapping answers counts per mapping in its tree, keyed by the mapping code.
        CollectDescendants(Mapping, Children);
        if Children.Count() > 0 then begin
            MappingsJson.Add(Mapping.Code, CountsFor(Level, Matched, Inserted, Modified, Skipped, Failed));
            if Level = 'trial' then
                PlanMappings.Add(Mapping.Code, PlanFor(Inserted, Modified, FieldsJson));
            foreach ChildId in Children do begin
                ResultCode := PreviewMapping(Common, ChildId, Level, Argument."Omit Commit", Sample, TempChildIssues, ChildInserted, ChildModified, ChildSkipped);
                if ResultCode <> '' then begin
                    Common.RespondCode(Argument, ResultCode);
                    exit;
                end;
                Child.Get(ChildId);
                ChildFailed := IssueTotal(TempChildIssues);
                TotalIssues += ChildFailed;
                MappingsJson.Add(Child.Code, CountsFor(Level, Common.SourceCount(Child), ChildInserted, ChildModified, ChildSkipped, ChildFailed));
                if Level = 'trial' then
                    PlanMappings.Add(Child.Code, PlanFor(ChildInserted, ChildModified, Common.FieldsJson(Argument, Child)));
                AppendIssues(IssuesJson, Common.IssuesJson(TempChildIssues, Child), Child.Code);
            end;
            TagIssues(IssuesJson, Mapping.Code, Children.Count());
        end;

        ResponseJson.Add('status', 'Success');
        ResponseJson.Add('code', Mapping.Code);
        ResponseJson.Add('level', Level);
        AddAtomicOptions(ResponseJson, Mapping);
        ResponseJson.Add('blocked', Mapping.Blocked);
        ResponseJson.Add('version', Common.ScopedVersion(Mapping, EntryNo));
        ResponseJson.Add('expectedCount', Matched);
        if Mapping."Delete Source After Copy" then
            ResponseJson.Add('wouldDelete', Matched)
        else
            ResponseJson.Add('wouldDelete', 0);
        CountsJson := CountsFor(Level, Matched, Inserted, Modified, Skipped, Failed);
        if Children.Count() > 0 then
            CountsJson.Add('mappings', MappingsJson);
        ResponseJson.Add('counts', CountsJson);
        ResponseJson.Add('issues', IssuesJson);
        ResponseJson.Add('fields', FieldsJson);
        ResponseJson.Add('options', OptionsFor(Mapping));
        ResponseJson.Add('checks', ChecksFor(Mapping, Children));
        // #410 AC5: a router reports the route chosen per line (line number only, never an imported value).
        if (Level <> 'schema') and (EntryNo <> 0) and RouteMgt.HasRoutes(Mapping.ID) then begin
            ResponseJson.Add('routing', RouteMgt.PreviewRouting(Mapping, EntryNo, 200, RoutingTruncated));
            ResponseJson.Add('routingTruncated', RoutingTruncated);
        end;
        if Level = 'trial' then begin
            PlanJson := PlanFor(Inserted, Modified, FieldsJson);
            if Children.Count() > 0 then
                PlanJson.Add('mappings', PlanMappings);
            ResponseJson.Add('plan', PlanJson);
        end;
        if Mapping.Blocked then
            ResponseJson.Add('nextStep', BlockedNextTok)
        else
            if TotalIssues = 0 then
                ResponseJson.Add('nextStep', Common.CleanPreviewNextStep(Mapping, Children, Matched))
            else
                ResponseJson.Add('nextStep', FixNextTok);
        Argument.SetResponseJson(ResponseJson);
        Parameters.Reset();
    end;

    local procedure PreviewMapping(var Common: Codeunit "Copy Msg Common ori"; MappingId: Guid; Level: Text; OmitCommit: Boolean; Sample: Integer; var Issues: Record "Copy Table Run Issue ori" temporary; var Inserted: Integer; var Modified: Integer; var Skipped: Integer): Text
    begin
        if Level = 'schema' then
            exit(Common.Check(MappingId, true));
        exit(Common.PreviewRows(MappingId, Level = 'trial', OmitCommit, Sample, Inserted, Modified, Skipped, Issues));
    end;

    local procedure IssueTotal(var Issues: Record "Copy Table Run Issue ori" temporary) Total: Integer
    begin
        if Issues.FindSet() then
            repeat
                Total += Issues."Count";
            until Issues.Next() = 0;
    end;

    local procedure CountsFor(Level: Text; Matched: Integer; Inserted: Integer; Modified: Integer; Skipped: Integer; Failed: Integer) Counts: JsonObject
    begin
        Counts.Add('sourceMatched', Matched);
        if Level <> 'schema' then begin
            Counts.Add('evaluated', Inserted + Modified + Skipped + Failed);
            Counts.Add('wouldInsert', Inserted);
            Counts.Add('wouldModify', Modified);
            Counts.Add('wouldSkip', Skipped);
            Counts.Add('wouldFail', Failed);
        end;
    end;

    local procedure DefaultSampleSize(): Integer
    begin
        exit(200);
    end;

    local procedure MaxTreeMappings(): Integer
    begin
        exit(50);
    end;

    local procedure PlanFor(Inserted: Integer; Modified: Integer; FieldsJson: JsonArray) Plan: JsonObject
    begin
        Plan.Add('insert', ActionPlan(Inserted, FieldsJson));
        Plan.Add('modify', ActionPlan(Modified, FieldsJson));
    end;

    /// <summary>Own mappings below the root, found through Parent Source Table ID. Bounded; cycles are refused by the engine.</summary>
    local procedure CollectDescendants(Root: Record "Copy Table Mapping ori"; var Found: List of [Guid])
    var
        Child: Record "Copy Table Mapping ori";
        MappingCheck: Codeunit "Copy Mapping Check ori";
        Queue: List of [Integer];
        Current: Integer;
        Index: Integer;
    begin
        Queue.Add(Root."Source Table ID");
        Index := 1;
        while (Index <= Queue.Count()) and (Found.Count() < MaxTreeMappings()) do begin
            Current := Queue.Get(Index);
            Index += 1;
            Child.Reset();
            Child.SetRange("Parent Source Table ID", Current);
            Child.SetRange(SystemModifiedBy, MappingCheck.GetCallerUserSecurityId());
            Child.SetFilter(ID, '<>%1', Root.ID);
            if Child.FindSet() then
                repeat
                    if not Found.Contains(Child.ID) then begin
                        Found.Add(Child.ID);
                        if not Queue.Contains(Child."Source Table ID") then
                            Queue.Add(Child."Source Table ID");
                    end;
                until Child.Next() = 0;
        end;
    end;

    local procedure AppendIssues(var Target: JsonArray; Source: JsonArray; MappingCode: Text)
    var
        Token: JsonToken;
    begin
        foreach Token in Source do begin
            Token.AsObject().Add('mapping', MappingCode);
            Target.Add(Token);
        end;
    end;

    local procedure TagIssues(var Issues: JsonArray; RootCode: Text; ChildCount: Integer)
    var
        Token: JsonToken;
        Existing: JsonToken;
    begin
        if ChildCount = 0 then
            exit;
        foreach Token in Issues do
            if not Token.AsObject().Get('mapping', Existing) then
                Token.AsObject().Add('mapping', RootCode);
    end;

    local procedure ActionPlan(Count: Integer; FieldsJson: JsonArray) Plan: JsonObject
    begin
        Plan.Add('count', Count);
        Plan.Add('fields', FieldsJson);
    end;

    procedure ExecuteRun(var Argument: Record "Message Argument ori")
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record "Copy Table Run ori";
        Issues: Record "Copy Table Run Issue ori";
        Common: Codeunit "Copy Msg Common ori";
        Engine: Codeunit "Internal Copy Table ori";
        RequestJson: JsonObject;
        ResponseJson: JsonObject;
        CountsJson: JsonObject;
        ExpectedCount: Integer;
        ConfirmedVersion: Integer;
        BatchSize: Integer;
        Matched: Integer;
        ResumeId: Guid;
        OnErrorText: Text;
        ResumeText: Text;
        ResultCode: Text;
        NextStep: Text;
        OnError: Enum "Copy On Error ori";
        HasOnError: Boolean;
        BatchPresent: Boolean;
        Confirmed: Boolean;
        EntryNo: Integer;
    begin
        Parameters.Reset();
        RequestJson := Argument.GetRequestJson();
        if not Common.ResolveMapping(Argument, RequestJson, Mapping, false) then
            exit;
        if not Common.ReadSourceFilter(Argument, RequestJson, Mapping, EntryNo) then
            exit;
        if not Common.CheckClassification(Argument, Mapping) then
            exit;
        if not ReadAtomic(Argument, RequestJson, Mapping) then
            exit;
        if not Common.CheckPosting(Argument, Mapping) then
            exit;
        if not Common.ReadParameters(Argument, RequestJson, Mapping.ID) then
            exit;
        if Argument."Omit Commit" then begin
            if Mapping."Delete Source After Copy" and not CopyDeletes.IsActive() then begin
                Common.RespondCode(Argument, 'DeleteSourceNotAllowed');
                exit;
            end;
            // #361: only an atomic run may join a rollback chain; it is re-resolved here before any write or any read of the confirmation.
            if not Mapping.Atomic then begin
                Common.RespondCode(Argument, 'OpenTransaction');
                exit;
            end;
            // #361 ruling 7853199723: in a group version and expectedCount are optional; the atomic trial pass is the check.
            if not ReadConfirmation(Argument, RequestJson, Common, ExpectedCount, ConfirmedVersion, true, Confirmed) then
                exit;
            ExecuteRunInGroup(Argument, Common, Mapping, RequestJson, EntryNo, ExpectedCount, ConfirmedVersion, Confirmed);
            exit;
        end;
        if not ReadConfirmation(Argument, RequestJson, Common, ExpectedCount, ConfirmedVersion, false, Confirmed) then
            exit;
        OnErrorText := Common.ReadText(RequestJson, 'onError').ToLower();
        case OnErrorText of
            '':
                ;
            'stop':
                begin
                    HasOnError := true;
                    OnError := OnError::Stop;
                end;
            'skiprow':
                begin
                    HasOnError := true;
                    OnError := OnError::SkipRow;
                end;
            else begin
                Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameter, StrSubstNo(OnErrorErr, OnErrorText), 'onError', OnErrorText, OnErrorExpectedTok, OnErrorNextTok);
                exit;
            end;
        end;
        if not Common.ReadInteger(Argument, RequestJson, 'batchSize', BatchSize, BatchPresent) then
            exit;
        if BatchPresent and ((BatchSize < 1) or (BatchSize > 5000)) then begin
            Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameter, BatchErr, 'batchSize', Format(BatchSize), BatchExpectedTok, BatchNextTok);
            exit;
        end;
        if not BatchPresent then
            BatchSize := 0;
        ResumeText := Common.ReadText(RequestJson, 'resume');
        if ResumeText <> '' then
            if not Evaluate(ResumeId, ResumeText) then begin
                Common.RespondNotFound(Argument);
                exit;
            end;

        ResultCode := Common.Check(Mapping.ID, false);
        if ResultCode <> '' then begin
            Common.RespondCode(Argument, ResultCode);
            exit;
        end;
        if not ConfirmedCheck(Argument, Common, Mapping, EntryNo, ExpectedCount, ConfirmedVersion, ResumeId, Matched) then
            exit;
        if not ReadAtomic(Argument, RequestJson, Mapping) then
            exit;
        if not CheckAtomicRows(Argument, Common, Mapping, Matched) then
            exit;
        // Dispatcher (a playbook step or MCP) skips the cap. This branch does not commit and does not enqueue.
        if (Matched > 5000) and (Argument.GetInvocationSource() <> "Invocation Source ori"::Dispatcher) then begin
            Common.RespondTooManyRows(Argument, Mapping);
            exit;
        end;

        Engine.SetAtomicOverride(true, Mapping.Atomic);
        Engine.SetRunOverrides(HasOnError, OnError, BatchSize);
        ResultCode := Common.Execute(Mapping.ID, ResumeId, false, CopyRun);
        Engine.SetRunOverrides(false, OnError, 0);
        Engine.SetAtomicOverride(false, false);
        if ResultCode = 'VersionChanged' then begin
            Mapping.Get(Mapping.ID);
            Common.RespondVersionChanged(Argument, Mapping, ResumeId);
            exit;
        end;
        if ResultCode <> '' then begin
            Common.RespondRunCode(Argument, Mapping, ResultCode);
            exit;
        end;
        // #498: an atomic run that met a lock wrote nothing, so the same call can be sent again.
        if CopyRun.Atomic and (CopyRun."Issue Code" = CopyRun."Issue Code"::RecordLocked) then begin
            Common.RespondCode(Argument, 'RecordLocked');
            exit;
        end;

        ResponseJson.Add('status', 'Success');
        ResponseJson.Add('runId', Format(CopyRun.ID, 0, 4));
        ResponseJson.Add('atomic', CopyRun.Atomic);
        ResponseJson.Add('runStatus', Common.StatusName(CopyRun.Status));
        ResponseJson.Add('options', OptionsFor(Mapping));
        CountsJson.Add('inserted', CopyRun.Inserted);
        CountsJson.Add('modified', CopyRun.Modified);
        CountsJson.Add('skipped', CopyRun.Skipped);
        CountsJson.Add('failed', CopyRun.Failed);
        ResponseJson.Add('counts', CountsJson);
        Issues.SetRange("Run ID", CopyRun.ID);
        ResponseJson.Add('issues', Common.IssuesJson(Issues, Mapping));
        NextStep := Common.LockNextStep(CopyRun);
        if NextStep <> '' then
            ResponseJson.Add('nextStep', NextStep);
        Argument.SetResponseJson(ResponseJson);
        Parameters.Reset();
    end;

    /// <summary>#361: the atomic run inside a Commit After Step group. No commit, no boolean Codeunit.Run; a failure raises and the group rolls back.</summary>
    local procedure ExecuteRunInGroup(var Argument: Record "Message Argument ori"; var Common: Codeunit "Copy Msg Common ori"; var Mapping: Record "Copy Table Mapping ori"; RequestJson: JsonObject; EntryNo: Integer; ExpectedCount: Integer; ConfirmedVersion: Integer; Confirmed: Boolean)
    var
        CopyRun: Record "Copy Table Run ori";
        Issues: Record "Copy Table Run Issue ori";
        Engine: Codeunit "Internal Copy Table ori";
        ResponseJson: JsonObject;
        CountsJson: JsonObject;
        Matched: Integer;
        NoResumeId: Guid;
    begin
        if Common.ReadText(RequestJson, 'resume') <> '' then begin
            Common.RespondResumeBlocked(Argument);
            exit;
        end;
        if Confirmed then begin
            if not ConfirmedCheck(Argument, Common, Mapping, EntryNo, ExpectedCount, ConfirmedVersion, NoResumeId, Matched) then
                exit;
        end else begin
            Mapping.Get(Mapping.ID);
            Matched := Common.SourceCount(Mapping);
        end;
        if not ReadAtomic(Argument, RequestJson, Mapping) then
            exit;
        if not CheckAtomicRows(Argument, Common, Mapping, Matched) then
            exit;
        Engine.SetAtomicOverride(true, true);
        Engine.ExecuteInGroup(Mapping.ID, CopyRun);
        Engine.SetAtomicOverride(false, false);
        ResponseJson.Add('status', 'Success');
        ResponseJson.Add('runId', Format(CopyRun.ID, 0, 4));
        ResponseJson.Add('atomic', true);
        ResponseJson.Add('runStatus', Common.StatusName(CopyRun.Status));
        ResponseJson.Add('options', OptionsFor(Mapping));
        CountsJson.Add('inserted', CopyRun.Inserted);
        CountsJson.Add('modified', CopyRun.Modified);
        CountsJson.Add('skipped', CopyRun.Skipped);
        CountsJson.Add('failed', CopyRun.Failed);
        ResponseJson.Add('counts', CountsJson);
        Issues.SetRange("Run ID", CopyRun.ID);
        ResponseJson.Add('issues', Common.IssuesJson(Issues, Mapping));
        Argument.SetResponseJson(ResponseJson);
        Parameters.Reset();
    end;

    procedure ExecuteEnqueue(var Argument: Record "Message Argument ori")
    var
        Mapping: Record "Copy Table Mapping ori";
        Engine: Codeunit "Internal Copy Table ori";
        Common: Codeunit "Copy Msg Common ori";
        RequestJson: JsonObject;
        ResponseJson: JsonObject;
        ExpectedCount: Integer;
        ConfirmedVersion: Integer;
        Confirmed: Boolean;
        Matched: Integer;
        JobId: Guid;
        NoResumeId: Guid;
        ResultCode: Text;
        EntryNo: Integer;
    begin
        Parameters.Reset();
        RequestJson := Argument.GetRequestJson();
        if not Common.ResolveMapping(Argument, RequestJson, Mapping, false) then
            exit;
        if Mapping."Delete Source After Copy" then begin
            Common.RespondCode(Argument, 'DeleteSourceNotAllowed');
            exit;
        end;
        if not Common.ReadSourceFilter(Argument, RequestJson, Mapping, EntryNo) then
            exit;
        if not Common.CheckClassification(Argument, Mapping) then
            exit;
        if not ReadAtomic(Argument, RequestJson, Mapping) then
            exit;
        if not ReadConfirmation(Argument, RequestJson, Common, ExpectedCount, ConfirmedVersion, false, Confirmed) then
            exit;
        // #285 AC10 (ruling 7580774898): Check and Enqueue run through an isolated Codeunit.Run, which an open write transaction refuses.
        if Argument."Omit Commit" or Database.IsInWriteTransaction() then begin
            Common.RespondCode(Argument, 'OpenTransaction');
            exit;
        end;
        if not Common.CheckQueueClassification(Argument, Mapping) then
            exit;
        ResultCode := Common.Check(Mapping.ID, false);
        if ResultCode <> '' then begin
            Common.RespondCode(Argument, ResultCode);
            exit;
        end;
        if not ConfirmedCheck(Argument, Common, Mapping, EntryNo, ExpectedCount, ConfirmedVersion, NoResumeId, Matched) then
            exit;
        if not ReadAtomic(Argument, RequestJson, Mapping) then
            exit;
        if not CheckAtomicRows(Argument, Common, Mapping, Matched) then
            exit;
        Engine.SetAtomicOverride(true, Mapping.Atomic);
        // #354: the handler confirmed the scoped version; the job stores the plain mapping Version and the entry separately.
        ResultCode := Common.Enqueue(Mapping.ID, Mapping.Version, JobId);
        Engine.SetAtomicOverride(false, false);
        if ResultCode <> '' then begin
            Common.RespondCode(Argument, ResultCode);
            exit;
        end;
        ResponseJson.Add('status', 'Success');
        ResponseJson.Add('code', Mapping.Code);
        ResponseJson.Add('jobQueueEntryId', Format(JobId, 0, 4));
        ResponseJson.Add('atomic', Mapping.Atomic);
        ResponseJson.Add('version', ConfirmedVersion);
        ResponseJson.Add('options', OptionsFor(Mapping));
        ResponseJson.Add('nextStep', 'Orchestrator.CopyRun.Get');
        Argument.SetResponseJson(ResponseJson);
        Parameters.Reset();
    end;

    procedure ExecuteRunGet(var Argument: Record "Message Argument ori")
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record "Copy Table Run ori";
        MappingCheck: Codeunit "Copy Mapping Check ori";
        Common: Codeunit "Copy Msg Common ori";
        Parts: Codeunit "Orch B1 Contract Parts ori";
        RequestJson: JsonObject;
        ResponseJson: JsonObject;
        RunsJson: JsonArray;
        Included: List of [Guid];
        RunIdText: Text;
        JobIdText: Text;
        RunId: Guid;
        JobId: Guid;
        Last: Integer;
        Index: Integer;
        WaitSeconds: Integer;
        MaxWaitMinutes: Integer;
        LastPresent: Boolean;
        WaitPresent: Boolean;
        MaxWaitPresent: Boolean;
        BestId: Guid;
        BestTime: DateTime;
    begin
        Parameters.Reset();
        if not CopyRun.ReadPermission() then begin
            Parts.RespondReadDenied(Argument, Database::"Copy Table Run ori", Parts.PermissionSetNextStep('BIFROST CopyExec ori'));
            exit;
        end;
        RequestJson := Argument.GetRequestJson();
        RunIdText := Common.ReadText(RequestJson, 'runId');
        JobIdText := Common.ReadText(RequestJson, 'jobQueueEntryId');
        // #356 (ruling 7832189086 point 1): jobQueueEntryId is exclusive with runId and with code/id/last.
        if (JobIdText <> '') and ((RunIdText <> '') or RequestJson.Contains('code') or RequestJson.Contains('id') or RequestJson.Contains('last')) then begin
            Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameter, JobExclusiveErr, 'jobQueueEntryId', JobIdText, JobExpectedTok, JobNextTok);
            exit;
        end;
        if not Common.ReadInteger(Argument, RequestJson, 'waitSeconds', WaitSeconds, WaitPresent) then
            exit;
        if not Common.ReadInteger(Argument, RequestJson, 'maxWaitMinutes', MaxWaitMinutes, MaxWaitPresent) then
            exit;
        if (WaitPresent or MaxWaitPresent) and (JobIdText = '') and (RunIdText = '') then begin
            Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameter, WaitScopeErr, 'waitSeconds', '', JobExpectedTok, WaitScopeNextTok);
            exit;
        end;
        if not WaitPresent then
            WaitSeconds := 0;
        if (WaitSeconds < 0) or (WaitSeconds > 60) then begin
            Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameter, WaitErr, 'waitSeconds', Format(WaitSeconds, 0, 9), WaitExpectedTok, WaitNextTok);
            exit;
        end;
        if not MaxWaitPresent then
            MaxWaitMinutes := 60;
        if (MaxWaitMinutes < 1) or (MaxWaitMinutes > 1440) then begin
            Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameter, MaxWaitErr, 'maxWaitMinutes', Format(MaxWaitMinutes, 0, 9), MaxWaitExpectedTok, MaxWaitNextTok);
            exit;
        end;
        if JobIdText <> '' then begin
            if not Evaluate(JobId, JobIdText) then begin
                Common.RespondNotFound(Argument);
                exit;
            end;
            PollJobRun(Argument, JobId, RunId, WaitSeconds, MaxWaitMinutes); // RunId is still null here
            exit;
        end;
        if RunIdText <> '' then begin
            if not Evaluate(RunId, RunIdText) or not CopyRun.Get(RunId) then begin
                Common.RespondNotFound(Argument);
                exit;
            end;
            if CopyRun.SystemModifiedBy <> MappingCheck.GetCallerUserSecurityId() then begin
                Common.RespondNotFound(Argument);
                exit;
            end;
            if WaitPresent or MaxWaitPresent then begin
                PollJobRun(Argument, CopyRun."Job Queue Entry ID", RunId, WaitSeconds, MaxWaitMinutes);
                exit;
            end;
            Mapping.SetLoadFields("Source Table ID", "Destination Table ID", Version);
            if not Mapping.Get(CopyRun."Mapping ID") then
                Clear(Mapping);
            RunsJson.Add(RunJson(CopyRun, Mapping));
        end else begin
            if not Common.ResolveMapping(Argument, RequestJson, Mapping, true) then
                exit;
            Last := 5;
            if not Common.ReadInteger(Argument, RequestJson, 'last', Last, LastPresent) then
                exit;
            if not LastPresent then
                Last := 5;
            if (Last < 1) or (Last > 50) then begin
                Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameter, LastErr, 'last', Format(Last), LastExpectedTok, LastNextTok);
                exit;
            end;
            for Index := 1 to Last do begin
                Clear(BestId);
                BestTime := 0DT;
                CopyRun.Reset();
                CopyRun.SetRange("Mapping ID", Mapping.ID);
                CopyRun.SetRange(SystemModifiedBy, MappingCheck.GetCallerUserSecurityId());
                if CopyRun.FindSet() then
                    repeat
                        if not Included.Contains(CopyRun.ID) then
                            if (CopyRun."Started At" >= BestTime) or IsNullGuid(BestId) then begin
                                BestTime := CopyRun."Started At";
                                BestId := CopyRun.ID;
                            end;
                    until CopyRun.Next() = 0;
                if not IsNullGuid(BestId) then begin
                    Included.Add(BestId);
                    CopyRun.Get(BestId);
                    RunsJson.Add(RunJson(CopyRun, Mapping));
                end;
            end;
        end;
        ResponseJson.Add('status', 'Success');
        ResponseJson.Add('runs', RunsJson);
        Argument.SetResponseJson(ResponseJson);
        Parameters.Reset();
    end;

    /// <summary>
    /// #356 (ruling 7832189086 points 1-2): answers one queued run by its Job Queue Entry (or by runId with a wait), re-reading every 2 s
    /// until the status is terminal or waitSeconds is used up. Read-only: it never writes, and it does not sleep inside a write transaction.
    /// </summary>
    local procedure PollJobRun(var Argument: Record "Message Argument ori"; JobId: Guid; RunId: Guid; WaitSeconds: Integer; MaxWaitMinutes: Integer)
    var
        Common: Codeunit "Copy Msg Common ori";
        ResponseJson: JsonObject;
        RunsJson: JsonArray;
        RunItem: JsonObject;
        StatusName: Text;
        Deadline: DateTime;
        WaitUntil: DateTime;
        Terminal: Boolean;
        TimedOut: Boolean;
    begin
        // An open write transaction would keep its locks while this sleeps: answer once instead.
        if Database.IsInWriteTransaction() then
            WaitSeconds := 0;
        WaitUntil := CurrentDateTime() + WaitSeconds * 1000;
        repeat
            Clear(RunItem);
            if not ReadJobRun(JobId, RunId, MaxWaitMinutes, RunItem, StatusName, Deadline) then begin
                Common.RespondNotFound(Argument);
                exit;
            end;
            Terminal := StatusName in ['Completed', 'Failed', 'Stopped'];
            if Terminal or (CurrentDateTime() >= WaitUntil) then
                break;
            Sleep(2000);
            SelectLatestVersion();
        until false;
        TimedOut := (not Terminal) and (Deadline <> 0DT) and (CurrentDateTime() > Deadline);
        RunsJson.Add(RunItem);
        ResponseJson.Add('status', 'Success');
        ResponseJson.Add('runs', RunsJson);
        ResponseJson.Add('runStatus', StatusName);
        ResponseJson.Add('terminal', Terminal);
        ResponseJson.Add('timedOut', TimedOut);
        ResponseJson.Add('stopPolling', Terminal or TimedOut);
        if Deadline <> 0DT then
            ResponseJson.Add('waitDeadline', Format(Deadline, 0, 9));
        Argument.SetResponseJson(ResponseJson);
        Parameters.Reset();
    end;

    /// <summary>#356: the caller's run row of the job, or the derived Queued/Failed state of a job that has no run row yet. False = NotFound.</summary>
    local procedure ReadJobRun(JobId: Guid; RunId: Guid; MaxWaitMinutes: Integer; var RunItem: JsonObject; var StatusName: Text; var Deadline: DateTime): Boolean
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record "Copy Table Run ori";
        JobEntry: Record "Job Queue Entry";
        MappingCheck: Codeunit "Copy Mapping Check ori";
        Common: Codeunit "Copy Msg Common ori";
        Issues: JsonArray;
        Issue: JsonObject;
        IssueName: Text;
        HasEntry: Boolean;
        HasRun: Boolean;
    begin
        Deadline := 0DT;
        if not IsNullGuid(JobId) then begin
            JobEntry.SetLoadFields("User ID", "Object Type to Run", "Object ID to Run", Status, "Error Message", SystemCreatedAt);
            HasEntry := JobEntry.Get(JobId);
            if HasEntry then
                HasEntry := (JobEntry."Object Type to Run" = JobEntry."Object Type to Run"::Codeunit) and (JobEntry."Object ID to Run" = Codeunit::"Copy Table Job Queue ori");
        end;
        if not IsNullGuid(RunId) then
            HasRun := CopyRun.Get(RunId)
        else
            if not IsNullGuid(JobId) then begin
                CopyRun.SetCurrentKey("Job Queue Entry ID");
                CopyRun.SetRange("Job Queue Entry ID", JobId);
                CopyRun.SetRange(SystemModifiedBy, MappingCheck.GetCallerUserSecurityId());
                // A one-off Job Queue Entry runs once, so it has one run row.
                HasRun := CopyRun.FindLast();
            end;
        if HasEntry then
            Deadline := JobEntry.SystemCreatedAt + MaxWaitMinutes * 60000
        else
            if HasRun and (CopyRun."Started At" <> 0DT) then
                Deadline := CopyRun."Started At" + MaxWaitMinutes * 60000;
        if HasRun then begin
            if CopyRun.SystemModifiedBy <> MappingCheck.GetCallerUserSecurityId() then
                exit(false);
            Mapping.SetLoadFields("Source Table ID", "Destination Table ID", Version);
            if not Mapping.Get(CopyRun."Mapping ID") then
                Clear(Mapping);
            RunItem := RunJson(CopyRun, Mapping);
            StatusName := Common.StatusName(CopyRun.Status);
            exit(true);
        end;
        if not HasEntry then
            exit(false);
        if JobEntry."User ID" <> UserId() then
            exit(false);
        RunItem.Add('jobQueueEntryId', Format(JobId, 0, 4));
        case JobEntry.Status of
            JobEntry.Status::Ready, JobEntry.Status::"On Hold", JobEntry.Status::"In Process", JobEntry.Status::Waiting:
                begin
                    StatusName := 'Queued';
                    IssueName := 'None';
                end;
            else begin
                // Error, or Finished without a run row: the job refused before the copy began.
                StatusName := 'Failed';
                IssueName := JobIssueName(JobEntry."Error Message");
            end;
        end;
        RunItem.Add('runStatus', StatusName);
        RunItem.Add('issueCode', IssueName);
        if IssueName <> 'None' then begin
            Issue.Add('code', IssueName);
            Issue.Add('count', 1);
            Issues.Add(Issue);
        end;
        RunItem.Add('issues', Issues);
        if IssueName = 'RecordLocked' then
            RunItem.Add('nextStep', Common.LockedJobNextStep());
        exit(true);
    end;

    /// <summary>#356 ruling 7832189086 point 1a: maps the ORI-COPY-&lt;Code&gt; prefix of a job error to a Copy Issue Code name; anything else is Failed. The error text itself is never returned.</summary>
    local procedure JobIssueName(ErrorText: Text): Text
    var
        IssueCode: Enum "Copy Issue Code ori";
        Token: Text;
        Separator: Integer;
    begin
        if not ErrorText.StartsWith(CopyPrefixTok) then
            exit('Failed');
        Token := CopyStr(ErrorText, StrLen(CopyPrefixTok) + 1);
        Separator := StrPos(Token, ':');
        if Separator > 0 then
            Token := CopyStr(Token, 1, Separator - 1);
        Token := Token.Trim();
        if (Token = '') or (Token = 'None') or not IssueCode.Names().Contains(Token) then
            exit('Failed');
        exit(Token);
    end;

    /// <summary>§4.4 / D4: the effective validation and table-trigger options, stated in every Preview, Run, Enqueue and run-history response.</summary>
    local procedure ReadAtomic(var Argument: Record "Message Argument ori"; Request: JsonObject; var Mapping: Record "Copy Table Mapping ori"): Boolean
    var
        MappingCheck: Codeunit "Copy Mapping Check ori";
        Token: JsonToken;
        Written: Text;
        Effective: Boolean;
        AtomicErr: Label 'atomic must be a boolean; atomic runs cannot use onError:SkipRow.', Comment = 'is-IS=atomic verður að vera rökbreyta; heildarkeyrslur geta ekki notað onError:SkipRow.';
        AtomicNextLbl: Label 'Send true or false for atomic, or omit it to use the mapping. Leave onError out for an atomic run.', Comment = 'is-IS=Sendu true eða false fyrir atomic eða slepptu því til að nota vörpunina. Slepptu onError fyrir heildarkeyrslu.';
    begin
        Effective := Mapping.Atomic;
        if Request.Get('atomic', Token) then begin
            Token.WriteTo(Written);
            if not (Written in ['true', 'false']) then begin
                Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameter, AtomicErr, 'atomic', '', 'boolean', AtomicNextLbl);
                exit(false);
            end;
            Effective := Written = 'true';
        end;
        if MappingCheck.IsDataExch(Mapping) then
            Effective := true;
        Mapping.Atomic := Effective;
        if Effective and Request.Get('onError', Token) then begin
            Token.WriteTo(Written);
            if Written.ToLower() = '"skiprow"' then begin
                Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameter, AtomicErr, 'onError', 'SkipRow', '', AtomicNextLbl);
                exit(false);
            end;
        end;
        exit(true);
    end;

    local procedure CheckAtomicRows(var Argument: Record "Message Argument ori"; var Common: Codeunit "Copy Msg Common ori"; Mapping: Record "Copy Table Mapping ori"; Matched: Integer): Boolean
    var
        Engine: Codeunit "Internal Copy Table ori";
    begin
        if Mapping.Atomic and (Matched > Engine.AtomicMaxRows()) then begin
            Common.RespondAtomicLimit(Argument, Mapping);
            exit(false);
        end;
        exit(true);
    end;

    local procedure AddAtomicOptions(var Response: JsonObject; Mapping: Record "Copy Table Mapping ori")
    var
        Engine: Codeunit "Internal Copy Table ori";
    begin
        Response.Add('atomic', Mapping.Atomic);
        Response.Add('atomicMaxRows', Engine.AtomicMaxRows());
        Response.Add('onErrorIgnored', Mapping.Atomic and (Mapping."On Error" = Mapping."On Error"::SkipRow));
    end;

    local procedure OptionsFor(Mapping: Record "Copy Table Mapping ori") Options: JsonObject
    begin
        Options.Add('atomic', Mapping.Atomic);
        Options.Add('validation', Mapping."Validate Fields");
        Options.Add('insertTrigger', Mapping."Run Insert Trigger");
        Options.Add('modifyTrigger', Mapping."Run Modify Trigger");
    end;

    /// <summary>§4.4 / D4: the switches a run used, from its own snapshot; later mapping edits or deletion do not change them.</summary>
    local procedure RunOptions(CopyRun: Record "Copy Table Run ori") Options: JsonObject
    begin
        Options.Add('atomic', CopyRun.Atomic);
        Options.Add('validation', CopyRun."Validate Fields");
        Options.Add('insertTrigger', CopyRun."Run Insert Trigger");
        Options.Add('modifyTrigger', CopyRun."Run Modify Trigger");
    end;

    /// <summary>§4.5: the gate results of a Preview that reached its answer. A failed gate answers with its code instead, so a passed gate is true.</summary>
    local procedure ChecksFor(Mapping: Record "Copy Table Mapping ori"; Children: List of [Guid]) Checks: JsonObject
    var
        SetupMode: Codeunit "Bifrost Setup Mode ori";
    begin
        Checks.Add('schema', true);
        Checks.Add('permissions', true);
        Checks.Add('protection', true);
        Checks.Add('ownership', true);
        Checks.Add('blocked', Mapping.Blocked);
        Checks.Add('setupModeActive', SetupMode.IsActive());
        Checks.Add('classification', true);
        Checks.Add('warnings', SequenceWarnings(Mapping, Children));
        AddCalculatedChecks(Checks, Mapping);
    end;

    /// <summary>#409: Sequence No. warnings of the root and every descendant Preview checked, sorted by mapping code and then Sequence No.; a warning never changes status, issues or counts.</summary>
    local procedure SequenceWarnings(Mapping: Record "Copy Table Mapping ori"; Children: List of [Guid]) Warnings: JsonArray
    var
        Child: Record "Copy Table Mapping ori";
        TempSorted: Record "Copy Table Mapping ori" temporary;
        MappingCheck: Codeunit "Copy Mapping Check ori";
        ChildId: Guid;
    begin
        TempSorted := Mapping;
        TempSorted.Insert(false);
        foreach ChildId in Children do
            if Child.Get(ChildId) then begin
                TempSorted := Child;
                TempSorted.Insert(false);
            end;
        TempSorted.SetCurrentKey(Code);
        if TempSorted.FindSet() then
            repeat
                MappingCheck.GetSequenceWarnings(TempSorted, Warnings);
            until TempSorted.Next() = 0;
    end;

    /// <summary>#407: names the calculated (FlowField) source fields and the saved FlowFilters of the mapping.</summary>
    local procedure AddCalculatedChecks(var Checks: JsonObject; Mapping: Record "Copy Table Mapping ori")
    var
        MappingCheck: Codeunit "Copy Mapping Check ori";
        Probe: RecordRef;
        Names: JsonArray;
        FieldNumber: Integer;
        FilterText: Text;
    begin
        if (Mapping."Source Table ID" <> 0) and not MappingCheck.IsDataExch(Mapping) then begin
            Probe.Open(Mapping."Source Table ID");
            foreach FieldNumber in MappingCheck.CalculatedSourceFields(Mapping, Mapping."Source Table ID") do
                Names.Add(Probe.Field(FieldNumber).Name());
            Probe.Close();
        end;
        Checks.Add('calculatedSourceFields', Names);
        FilterText := MappingCheck.FlowFilterText(Mapping);
        Checks.Add('sourceFlowFilters', FilterText);
    end;

    /// <summary>#499: answers a run that is stored as Running, but whose session has ended, as Stopped. Only the record in memory changes; the engine corrects the stored row when the mapping runs again.</summary>
    local procedure ShowEndedSession(var CopyRun: Record "Copy Table Run ori"): Boolean
    var
        Engine: Codeunit "Internal Copy Table ori";
    begin
        if CopyRun.Status <> CopyRun.Status::Running then
            exit(false);
        if Engine.IsRunSessionActive(CopyRun) then
            exit(false);
        // The run may have finished, or been resumed, between the read of its row and the look at its session.
        SelectLatestVersion();
        if not CopyRun.Get(CopyRun.ID) then
            exit(false);
        if CopyRun.Status <> CopyRun.Status::Running then
            exit(false);
        if Engine.IsRunSessionActive(CopyRun) then
            exit(false);
        CopyRun.Status := CopyRun.Status::Stopped;
        exit(true);
    end;

    /// <summary>One run as JSON. CopyRun is var: its Status is Stopped afterwards when the session of the run has ended.</summary>
    local procedure RunJson(var CopyRun: Record "Copy Table Run ori"; Mapping: Record "Copy Table Mapping ori") Result: JsonObject
    var
        Issues: Record "Copy Table Run Issue ori";
        Checkpoint: Record "Copy Key Map ori";
        Common: Codeunit "Copy Msg Common ori";
        EmptyId: Guid;
        EndTime: DateTime;
        SessionEnded: Boolean;
        NextStep: Text;
    begin
        SessionEnded := ShowEndedSession(CopyRun);
        Result.Add('runId', Format(CopyRun.ID, 0, 4));
        Result.Add('runStatus', Common.StatusName(CopyRun.Status));
        if not IsNullGuid(CopyRun."Job Queue Entry ID") then
            Result.Add('jobQueueEntryId', Format(CopyRun."Job Queue Entry ID", 0, 4));
        Result.Add('version', CopyRun.Version);
        if CopyRun."Data Exch. Entry No." <> 0 then
            Result.Add('dataExchEntryNo', CopyRun."Data Exch. Entry No.");
        Result.Add('options', RunOptions(CopyRun));
        Result.Add('sourceTableId', CopyRun."Source Table ID");
        Result.Add('destinationTableId', CopyRun."Destination Table ID");
        Result.Add('startedAt', Format(CopyRun."Started At", 0, 9));
        EndTime := CopyRun."Finished At";
        if EndTime <> 0DT then
            Result.Add('finishedAt', Format(EndTime, 0, 9))
        else
            EndTime := CurrentDateTime();
        if CopyRun."Started At" <> 0DT then
            Result.Add('durationSeconds', Round((EndTime - CopyRun."Started At") / 1000, 1, '='));
        Result.Add('atomic', CopyRun.Atomic);
        Result.Add('trialMilliseconds', CopyRun."Trial Duration");
        Result.Add('writeMilliseconds', CopyRun."Write Duration");
        Result.Add('batches', CopyRun.Batches);
        Result.Add('inserted', CopyRun.Inserted);
        Result.Add('modified', CopyRun.Modified);
        Result.Add('skipped', CopyRun.Skipped);
        Result.Add('failed', CopyRun.Failed);
        Result.Add('issueCode', Common.CodeName(CopyRun."Issue Code"));
        Result.Add('checkpoint', Checkpoint.Get(CopyRun."Mapping ID", EmptyId) and (Checkpoint."Run ID" = CopyRun.ID));
        Issues.SetRange("Run ID", CopyRun.ID);
        Result.Add('issues', Common.IssuesJson(Issues, Mapping));
        // #499 and #498: a run has at most one of the two next steps. A run that a lock stopped is no longer Running.
        if SessionEnded then
            NextStep := Common.EndedRunNextStep(CopyRun, Mapping)
        else
            NextStep := Common.LockNextStep(CopyRun);
        if NextStep <> '' then
            Result.Add('nextStep', NextStep);
    end;

    local procedure ReadConfirmation(var Argument: Record "Message Argument ori"; RequestJson: JsonObject; var Common: Codeunit "Copy Msg Common ori"; var ExpectedCount: Integer; var ConfirmedVersion: Integer; Optional: Boolean; var Given: Boolean): Boolean
    var
        CountPresent: Boolean;
        VersionPresent: Boolean;
    begin
        Given := false;
        if not Common.ReadInteger(Argument, RequestJson, 'expectedCount', ExpectedCount, CountPresent) then
            exit(false);
        if not Common.ReadInteger(Argument, RequestJson, 'version', ConfirmedVersion, VersionPresent) then
            exit(false);
        if Optional and not CountPresent and not VersionPresent then
            exit(true);
        if not CountPresent then begin
            Argument.RespondWithError("Bifrost Error Code ori"::MissingParameter, StrSubstNo(MissingErr, 'expectedCount'), 'expectedCount', '', CountExpectedTok, PreviewNextTok);
            exit(false);
        end;
        if not VersionPresent then begin
            Argument.RespondWithError("Bifrost Error Code ori"::MissingParameter, StrSubstNo(MissingErr, 'version'), 'version', '', VersionExpectedTok, PreviewNextTok);
            exit(false);
        end;
        Given := true;
        exit(true);
    end;

    /// <summary>Header version first (VersionChanged), then the recomputed count (PreconditionFailed).</summary>
    /// <summary>#354: for a Data Exchange Line mapping the version is scoped to the entry and the count is the entry's distinct lines.</summary>
    local procedure ConfirmedCheck(var Argument: Record "Message Argument ori"; var Common: Codeunit "Copy Msg Common ori"; var Mapping: Record "Copy Table Mapping ori"; EntryNo: Integer; ExpectedCount: Integer; ConfirmedVersion: Integer; ResumeId: Guid; var Matched: Integer): Boolean
    begin
        Mapping.Get(Mapping.ID);
        if Common.ScopedVersion(Mapping, EntryNo) <> ConfirmedVersion then begin
            Common.RespondVersionChanged(Argument, Mapping, ResumeId);
            exit(false);
        end;
        Matched := Common.SourceCount(Mapping);
        if Matched <> ExpectedCount then begin
            Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, CountMismatchErr, 'expectedCount', Format(ExpectedCount), Format(Matched), PreviewNextTok);
            exit(false);
        end;
        exit(true);
    end;

    var
        CopyDeletes: Codeunit "Copy Delete Registry ori";
        Parameters: Codeunit "Copy Parameters ori";
        LevelErr: Label 'Parameter "level" has value "%1", which is not supported.', Comment = '%1 = received value, is-IS=Færibreytan "level" hefur gildið "%1", sem er ekki stutt.';
        LevelExpectedTok: Label 'schema, simulate or trial', Comment = 'is-IS=schema, simulate eða trial';
        LevelNextTok: Label 'Send level schema, simulate or trial, or leave it out for simulate.', Comment = 'is-IS=Sendu level schema, simulate eða trial, eða slepptu því fyrir simulate.';
        SampleErr: Label 'Parameter "sampleSize" must be between 1 and 1000.', Comment = 'is-IS=Færibreytan "sampleSize" verður að vera á milli 1 og 1000.';
        SampleExpectedTok: Label '1 to 1000', Comment = 'is-IS=1 til 1000';
        SampleNextTok: Label 'Send a sampleSize from 1 to 1000, or leave it out.', Comment = 'is-IS=Sendu sampleSize frá 1 til 1000, eða slepptu því.';
        OnErrorErr: Label 'Parameter "onError" has value "%1", which is not supported.', Comment = '%1 = received value, is-IS=Færibreytan "onError" hefur gildið "%1", sem er ekki stutt.';
        OnErrorExpectedTok: Label 'Stop or SkipRow', Comment = 'is-IS=Stop eða SkipRow';
        OnErrorNextTok: Label 'Send onError Stop or SkipRow, or leave it out.', Comment = 'is-IS=Sendu onError Stop eða SkipRow, eða slepptu því.';
        BatchErr: Label 'Parameter "batchSize" must be between 1 and 5000.', Comment = 'is-IS=Færibreytan "batchSize" verður að vera á milli 1 og 5000.';
        BatchExpectedTok: Label '1 to 5000', Comment = 'is-IS=1 til 5000';
        BatchNextTok: Label 'Send a batchSize from 1 to 5000, or leave it out.', Comment = 'is-IS=Sendu batchSize frá 1 til 5000, eða slepptu því.';
        LastErr: Label 'Parameter "last" must be between 1 and 50.', Comment = 'is-IS=Færibreytan "last" verður að vera á milli 1 og 50.';
        LastExpectedTok: Label '1 to 50', Comment = 'is-IS=1 til 50';
        LastNextTok: Label 'Send last from 1 to 50, or leave it out.', Comment = 'is-IS=Sendu last frá 1 til 50, eða slepptu því.';
        JobExclusiveErr: Label 'Send jobQueueEntryId alone: not together with runId, code, id or last.', Comment = 'is-IS=Sendu jobQueueEntryId eitt og sér: ekki með runId, code, id eða last.';
        JobExpectedTok: Label 'jobQueueEntryId from Orchestrator.CopyMapping.Enqueue, or runId', Comment = 'is-IS=jobQueueEntryId úr Orchestrator.CopyMapping.Enqueue, eða runId';
        JobNextTok: Label 'Send jobQueueEntryId alone, or runId, or code with last.', Comment = 'is-IS=Sendu jobQueueEntryId eitt og sér, eða runId, eða code með last.';
        WaitScopeErr: Label 'waitSeconds and maxWaitMinutes work only with jobQueueEntryId or runId.', Comment = 'is-IS=waitSeconds og maxWaitMinutes virka aðeins með jobQueueEntryId eða runId.';
        WaitScopeNextTok: Label 'Send jobQueueEntryId or runId with waitSeconds, or leave waitSeconds and maxWaitMinutes out.', Comment = 'is-IS=Sendu jobQueueEntryId eða runId með waitSeconds, eða slepptu waitSeconds og maxWaitMinutes.';
        WaitErr: Label 'Parameter "waitSeconds" must be between 0 and 60.', Comment = 'is-IS=Færibreytan "waitSeconds" verður að vera á milli 0 og 60.';
        WaitExpectedTok: Label '0 to 60', Comment = 'is-IS=0 til 60';
        WaitNextTok: Label 'Send waitSeconds from 0 to 60, or leave it out.', Comment = 'is-IS=Sendu waitSeconds frá 0 til 60, eða slepptu því.';
        MaxWaitErr: Label 'Parameter "maxWaitMinutes" must be between 1 and 1440.', Comment = 'is-IS=Færibreytan "maxWaitMinutes" verður að vera á milli 1 og 1440.';
        MaxWaitExpectedTok: Label '1 to 1440', Comment = 'is-IS=1 til 1440';
        MaxWaitNextTok: Label 'Send maxWaitMinutes from 1 to 1440, or leave it out for 60.', Comment = 'is-IS=Sendu maxWaitMinutes frá 1 til 1440, eða slepptu því fyrir 60.';
        CopyPrefixTok: Label 'ORI-COPY-', Locked = true;
        MissingErr: Label 'Parameter "%1" is required.', Comment = '%1 = parameter name, is-IS=Færibreytan "%1" er nauðsynleg.';
        CountExpectedTok: Label 'expectedCount from Orchestrator.CopyMapping.Preview', Comment = 'is-IS=expectedCount úr Orchestrator.CopyMapping.Preview';
        VersionExpectedTok: Label 'version from Orchestrator.CopyMapping.Preview', Comment = 'is-IS=version úr Orchestrator.CopyMapping.Preview';
        PreviewNextTok: Label 'Call Orchestrator.CopyMapping.Preview and send its expectedCount and version unchanged.', Comment = 'is-IS=Kallaðu á Orchestrator.CopyMapping.Preview og sendu expectedCount og version óbreytt.';
        CountMismatchErr: Label 'PreconditionFailed: expectedCount does not match the source rows in scope; nothing was written.', Comment = 'is-IS=PreconditionFailed: expectedCount passar ekki við upprunafærslurnar; engu var skrifað.';
        BlockedNextTok: Label 'The mapping is Blocked: clear Blocked with Data.Records.Set when the copy may run, then call Preview again.', Comment = 'is-IS=Vörpunin er lokuð: hreinsaðu Blocked með Data.Records.Set þegar afritun má keyra og kallaðu aftur á Preview.';
        FixNextTok: Label 'Fix the issues (field rules, source filter, destination), then call Preview again.', Comment = 'is-IS=Lagaðu villurnar (reitareglur, upprunasíu, viðtökutöflu) og kallaðu aftur á Preview.';
}
