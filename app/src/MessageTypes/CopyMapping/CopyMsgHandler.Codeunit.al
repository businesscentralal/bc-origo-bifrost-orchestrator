/// <summary>
/// Executes the Orchestrator.CopyMapping.Preview/Run/Enqueue and Orchestrator.CopyRun.Get message types (#285) on top of
/// the native copy engine (#283). Responses hold counts, codes and field names only.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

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
        TempIssues: Record "Copy Table Run Issue ori" temporary;
        Common: Codeunit "Copy Msg Common ori";
        RequestJson: JsonObject;
        ResponseJson: JsonObject;
        CountsJson: JsonObject;
        OptionsJson: JsonObject;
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
    begin
        RequestJson := Argument.GetRequestJson();
        if not Common.ResolveMapping(Argument, RequestJson, Mapping) then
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
        if (Level = 'trial') and Argument."Omit Commit" then begin
            Common.RespondCode(Argument, 'OpenTransaction');
            exit;
        end;

        if Level = 'schema' then
            ResultCode := Common.Check(Mapping.ID, true)
        else
            ResultCode := Common.PreviewRows(Mapping.ID, Level = 'trial', Argument."Omit Commit", Inserted, Modified, Skipped, TempIssues);
        if ResultCode <> '' then begin
            Common.RespondCode(Argument, ResultCode);
            exit;
        end;
        Mapping.Get(Mapping.ID);
        Matched := Common.SourceCount(Mapping);
        if TempIssues.FindSet() then
            repeat
                Failed += TempIssues."Count";
            until TempIssues.Next() = 0;

        ResponseJson.Add('status', 'Success');
        ResponseJson.Add('code', Mapping.Code);
        ResponseJson.Add('level', Level);
        ResponseJson.Add('blocked', Mapping.Blocked);
        ResponseJson.Add('version', Mapping.Version);
        ResponseJson.Add('expectedCount', Matched);
        CountsJson.Add('sourceMatched', Matched);
        if Level <> 'schema' then begin
            CountsJson.Add('evaluated', Inserted + Modified + Skipped + Failed);
            CountsJson.Add('wouldInsert', Inserted);
            CountsJson.Add('wouldModify', Modified);
            CountsJson.Add('wouldSkip', Skipped);
            CountsJson.Add('wouldFail', Failed);
        end;
        ResponseJson.Add('counts', CountsJson);
        ResponseJson.Add('issues', Common.IssuesJson(TempIssues, Mapping));
        FieldsJson := Common.FieldsJson(Argument, Mapping);
        ResponseJson.Add('fields', FieldsJson);
        OptionsJson.Add('validation', Mapping."Validate Fields");
        OptionsJson.Add('insertTrigger', Mapping."Run Insert Trigger");
        OptionsJson.Add('modifyTrigger', Mapping."Run Modify Trigger");
        ResponseJson.Add('options', OptionsJson);
        if Level = 'trial' then begin
            PlanJson.Add('insert', ActionPlan(Inserted, FieldsJson));
            PlanJson.Add('modify', ActionPlan(Modified, FieldsJson));
            ResponseJson.Add('plan', PlanJson);
        end;
        if Mapping.Blocked then
            ResponseJson.Add('nextStep', BlockedNextTok)
        else
            if TempIssues.IsEmpty() then
                ResponseJson.Add('nextStep', 'Orchestrator.CopyMapping.Enqueue')
            else
                ResponseJson.Add('nextStep', FixNextTok);
        Argument.SetResponseJson(ResponseJson);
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
        OnError: Enum "Copy On Error ori";
        HasOnError: Boolean;
        BatchPresent: Boolean;
    begin
        RequestJson := Argument.GetRequestJson();
        if not Common.ResolveMapping(Argument, RequestJson, Mapping) then
            exit;
        if not ReadConfirmation(Argument, RequestJson, Common, ExpectedCount, ConfirmedVersion) then
            exit;
        if Argument."Omit Commit" then begin
            Common.RespondCode(Argument, 'OpenTransaction');
            exit;
        end;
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
        if not ConfirmedCheck(Argument, Common, Mapping, ExpectedCount, ConfirmedVersion, Matched) then
            exit;
        if Matched > 5000 then begin
            Common.RespondCode(Argument, 'UseEnqueue');
            exit;
        end;

        Engine.SetRunOverrides(HasOnError, OnError, BatchSize);
        ResultCode := Common.Execute(Mapping.ID, ResumeId, false, CopyRun);
        Engine.SetRunOverrides(false, OnError, 0);
        if ResultCode <> '' then begin
            Common.RespondCode(Argument, ResultCode);
            exit;
        end;

        ResponseJson.Add('status', 'Success');
        ResponseJson.Add('runId', Format(CopyRun.ID, 0, 4));
        ResponseJson.Add('runStatus', Common.StatusName(CopyRun.Status));
        CountsJson.Add('inserted', CopyRun.Inserted);
        CountsJson.Add('modified', CopyRun.Modified);
        CountsJson.Add('skipped', CopyRun.Skipped);
        CountsJson.Add('failed', CopyRun.Failed);
        ResponseJson.Add('counts', CountsJson);
        Issues.SetRange("Run ID", CopyRun.ID);
        ResponseJson.Add('issues', Common.IssuesJson(Issues, Mapping));
        Argument.SetResponseJson(ResponseJson);
    end;

    procedure ExecuteEnqueue(var Argument: Record "Message Argument ori")
    var
        Mapping: Record "Copy Table Mapping ori";
        Common: Codeunit "Copy Msg Common ori";
        RequestJson: JsonObject;
        ResponseJson: JsonObject;
        ExpectedCount: Integer;
        ConfirmedVersion: Integer;
        Matched: Integer;
        JobId: Guid;
        ResultCode: Text;
    begin
        RequestJson := Argument.GetRequestJson();
        if not Common.ResolveMapping(Argument, RequestJson, Mapping) then
            exit;
        if not ReadConfirmation(Argument, RequestJson, Common, ExpectedCount, ConfirmedVersion) then
            exit;
        ResultCode := Common.Check(Mapping.ID, false);
        if ResultCode <> '' then begin
            Common.RespondCode(Argument, ResultCode);
            exit;
        end;
        if not ConfirmedCheck(Argument, Common, Mapping, ExpectedCount, ConfirmedVersion, Matched) then
            exit;
        ResultCode := Common.Enqueue(Mapping.ID, ConfirmedVersion, JobId);
        if ResultCode <> '' then begin
            Common.RespondCode(Argument, ResultCode);
            exit;
        end;
        ResponseJson.Add('status', 'Success');
        ResponseJson.Add('code', Mapping.Code);
        ResponseJson.Add('jobQueueEntryId', Format(JobId, 0, 4));
        ResponseJson.Add('version', ConfirmedVersion);
        ResponseJson.Add('nextStep', 'Orchestrator.CopyRun.Get');
        Argument.SetResponseJson(ResponseJson);
    end;

    procedure ExecuteRunGet(var Argument: Record "Message Argument ori")
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record "Copy Table Run ori";
        MappingCheck: Codeunit "Copy Mapping Check ori";
        Common: Codeunit "Copy Msg Common ori";
        RequestJson: JsonObject;
        ResponseJson: JsonObject;
        RunsJson: JsonArray;
        Included: List of [Guid];
        RunIdText: Text;
        RunId: Guid;
        Last: Integer;
        Index: Integer;
        LastPresent: Boolean;
        BestId: Guid;
        BestTime: DateTime;
    begin
        RequestJson := Argument.GetRequestJson();
        RunIdText := Common.ReadText(RequestJson, 'runId');
        if RunIdText <> '' then begin
            if not Evaluate(RunId, RunIdText) or not CopyRun.Get(RunId) then begin
                Common.RespondNotFound(Argument);
                exit;
            end;
            if CopyRun.SystemModifiedBy <> MappingCheck.GetCallerUserSecurityId() then begin
                Common.RespondNotFound(Argument);
                exit;
            end;
            Mapping.SetLoadFields("Source Table ID", "Destination Table ID");
            if not Mapping.Get(CopyRun."Mapping ID") then
                Clear(Mapping);
            RunsJson.Add(RunJson(CopyRun, Mapping));
        end else begin
            if not Common.ResolveMapping(Argument, RequestJson, Mapping) then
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
    end;

    local procedure RunJson(CopyRun: Record "Copy Table Run ori"; Mapping: Record "Copy Table Mapping ori") Result: JsonObject
    var
        Issues: Record "Copy Table Run Issue ori";
        Checkpoint: Record "Copy Key Map ori";
        Common: Codeunit "Copy Msg Common ori";
        EmptyId: Guid;
        EndTime: DateTime;
    begin
        Result.Add('runId', Format(CopyRun.ID, 0, 4));
        Result.Add('runStatus', Common.StatusName(CopyRun.Status));
        Result.Add('version', CopyRun.Version);
        Result.Add('startedAt', Format(CopyRun."Started At", 0, 9));
        EndTime := CopyRun."Finished At";
        if EndTime <> 0DT then
            Result.Add('finishedAt', Format(EndTime, 0, 9))
        else
            EndTime := CurrentDateTime();
        if CopyRun."Started At" <> 0DT then
            Result.Add('durationSeconds', Round((EndTime - CopyRun."Started At") / 1000, 1, '='));
        Result.Add('batches', CopyRun.Batches);
        Result.Add('inserted', CopyRun.Inserted);
        Result.Add('modified', CopyRun.Modified);
        Result.Add('skipped', CopyRun.Skipped);
        Result.Add('failed', CopyRun.Failed);
        Result.Add('issueCode', Common.CodeName(CopyRun."Issue Code"));
        Result.Add('checkpoint', Checkpoint.Get(CopyRun."Mapping ID", EmptyId) and (Checkpoint."Run ID" = CopyRun.ID));
        Issues.SetRange("Run ID", CopyRun.ID);
        Result.Add('issues', Common.IssuesJson(Issues, Mapping));
    end;

    local procedure ReadConfirmation(var Argument: Record "Message Argument ori"; RequestJson: JsonObject; var Common: Codeunit "Copy Msg Common ori"; var ExpectedCount: Integer; var ConfirmedVersion: Integer): Boolean
    var
        Present: Boolean;
    begin
        if not Common.ReadInteger(Argument, RequestJson, 'expectedCount', ExpectedCount, Present) then
            exit(false);
        if not Present then begin
            Argument.RespondWithError("Bifrost Error Code ori"::MissingParameter, StrSubstNo(MissingErr, 'expectedCount'), 'expectedCount', '', CountExpectedTok, PreviewNextTok);
            exit(false);
        end;
        if not Common.ReadInteger(Argument, RequestJson, 'version', ConfirmedVersion, Present) then
            exit(false);
        if not Present then begin
            Argument.RespondWithError("Bifrost Error Code ori"::MissingParameter, StrSubstNo(MissingErr, 'version'), 'version', '', VersionExpectedTok, PreviewNextTok);
            exit(false);
        end;
        exit(true);
    end;

    /// <summary>Header version first (VersionChanged), then the recomputed count (PreconditionFailed).</summary>
    local procedure ConfirmedCheck(var Argument: Record "Message Argument ori"; var Common: Codeunit "Copy Msg Common ori"; var Mapping: Record "Copy Table Mapping ori"; ExpectedCount: Integer; ConfirmedVersion: Integer; var Matched: Integer): Boolean
    begin
        Mapping.Get(Mapping.ID);
        if Mapping.Version <> ConfirmedVersion then begin
            Common.RespondCode(Argument, 'VersionChanged');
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
        MissingErr: Label 'Parameter "%1" is required.', Comment = '%1 = parameter name, is-IS=Færibreytan "%1" er nauðsynleg.';
        CountExpectedTok: Label 'expectedCount from Orchestrator.CopyMapping.Preview', Comment = 'is-IS=expectedCount úr Orchestrator.CopyMapping.Preview';
        VersionExpectedTok: Label 'version from Orchestrator.CopyMapping.Preview', Comment = 'is-IS=version úr Orchestrator.CopyMapping.Preview';
        PreviewNextTok: Label 'Call Orchestrator.CopyMapping.Preview and send its expectedCount and version unchanged.', Comment = 'is-IS=Kallaðu á Orchestrator.CopyMapping.Preview og sendu expectedCount og version óbreytt.';
        CountMismatchErr: Label 'PreconditionFailed: expectedCount does not match the source rows in scope; nothing was written.', Comment = 'is-IS=PreconditionFailed: expectedCount passar ekki við upprunafærslurnar; engu var skrifað.';
        BlockedNextTok: Label 'The mapping is Blocked: clear Blocked with Data.Records.Set when the copy may run, then call Preview again.', Comment = 'is-IS=Vörpunin er lokuð: hreinsaðu Blocked með Data.Records.Set þegar afritun má keyra og kallaðu aftur á Preview.';
        FixNextTok: Label 'Fix the issues (field rules, source filter, destination), then call Preview again.', Comment = 'is-IS=Lagaðu villurnar (reitareglur, upprunasíu, viðtökutöflu) og kallaðu aftur á Preview.';
}
