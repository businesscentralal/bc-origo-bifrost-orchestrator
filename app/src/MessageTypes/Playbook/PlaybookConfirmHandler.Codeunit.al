namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;
using System.Utilities;

/// <summary>Starter-only run reads and direct confirmation answers.</summary>
codeunit 10035118 "Playbook Confirm Handler ori"
{
    Access = Internal;
    Permissions = tabledata "Playbook Instance ori" = R,
                  tabledata "Playbook Wait ori" = R,
                  tabledata "Playbook Confirm File ori" = R;

    var
        UnknownErr: Label 'The run is unknown or is not waiting for confirmation.', Comment = 'is-IS=Keyrslan er óþekkt eða bíður ekki staðfestingar.';
        IdErr: Label 'instanceId must be a non-empty GUID.', Comment = 'is-IS=instanceId verður að vera gilt GUID-auðkenni.';
        ParameterErr: Label 'Invalid %1. Allowed: %2.', Comment = '%1 = parameter, %2 = allowed range, is-IS=Ógilt %1. Leyfilegt: %2.';
        DirectNextTxt: Label 'Read your run with Orchestrator.Playbook.GetRun, then call Resume directly as its starter.', Comment = 'is-IS=Lestu keyrsluna þína með Orchestrator.Playbook.GetRun og kallaðu síðan beint á Resume sem upphafsnotandi.';
        SmallerNextTxt: Label 'Request fewer rows with take, or ask for files without workspace. The complete result was not returned.', Comment = 'is-IS=Biðja skal um færri raðir með take eða skrár án vinnusvæðis. Heildarniðurstöðunni var ekki skilað.';
        WorkspaceNextTxt: Label 'Workspace exceeds 1 MB; ask with include files. workspaceSize gives its complete size in bytes.', Comment = 'is-IS=Vinnusvæðið er stærra en 1 MB; biddu um include files. workspaceSize gefur alla stærð þess í bætum.';
        ExpiredTxt: Label 'The confirmation expired at %1. No later step was run.', Comment = '%1 = expiry time, is-IS=Staðfestingin rann út %1. Ekkert síðara skref var keyrt.';

    /// <summary>Returns run summary and, only during a live confirmation wait, masked workspace and named files.</summary>
    internal procedure ExecuteGetRun(var Argument: Record "Message Argument ori")
    var
        Instance: Record "Playbook Instance ori";
        Wait: Record "Playbook Wait ori";
        File: Record "Playbook Confirm File ori";
        LogMgt: Codeunit "Playbook Log Mgt ori";
        Request: JsonObject;
        Response: JsonObject;
        State: JsonObject;
        Masked: JsonToken;
        Include: JsonToken;
        Item: JsonToken;
        Files: JsonArray;
        Id: Guid;
        FileId: Guid;
        Skip: Integer;
        Take: Integer;
        IncludeWorkspace: Boolean;
        IncludeFiles: Boolean;
        Value: Text;
    begin
        Request := Argument.GetRequestJson();
        if not ReadId(Request, Id) then begin
            Refuse(Argument, IdErr, 'instanceId', 'GUID');
            exit;
        end;
        if not Instance.Get(Id) then begin
            Refuse(Argument, UnknownErr, 'instanceId', '');
            exit;
        end;
        if Instance."Initiated By" <> UserSecurityId() then begin
            Refuse(Argument, UnknownErr, 'instanceId', '');
            exit;
        end;
        Take := 100;
        if not ReadInteger(Request, 'skip', Skip, 2147483647) or not ReadInteger(Request, 'take', Take, 1000) then begin
            Refuse(Argument, StrSubstNo(ParameterErr, 'skip / take', 'skip >= 0, take 0..1000'), 'skip/take', 'skip >= 0; take 0..1000');
            exit;
        end;
        IncludeWorkspace := true;
        IncludeFiles := true;
        if Request.Get('include', Include) then begin
            IncludeWorkspace := false;
            IncludeFiles := false;
            if not Include.IsArray() then begin
                Refuse(Argument, StrSubstNo(ParameterErr, 'include', '["workspace","files"]'), 'include', 'array');
                exit;
            end;
            foreach Item in Include.AsArray() do begin
                Value := '';
                if Item.IsValue() then
                    if not Item.AsValue().IsNull() then
                        Value := Item.AsValue().AsText();
                case Value of
                    'workspace': IncludeWorkspace := true;
                    'files': IncludeFiles := true;
                    else begin
                        Refuse(Argument, StrSubstNo(ParameterErr, 'include', 'workspace, files'), 'include', 'workspace, files');
                        exit;
                    end;
                end;
            end;
        end;
        if Request.Contains('stagingId') then
            if not ReadGuid(Request, 'stagingId', FileId) then begin
                Refuse(Argument, StrSubstNo(ParameterErr, 'stagingId', 'GUID'), 'stagingId', 'GUID');
                exit;
            end;
        Response := Summary(Instance);
        if Instance.Status <> Instance.Status::"Waiting for Confirmation" then begin
            Argument.SetResponseJson(Response);
            exit;
        end;
        if not Wait.Get(Id) then begin
            Refuse(Argument, UnknownErr, 'instanceId', '');
            exit;
        end;
        if Wait."User Security ID" <> UserSecurityId() then begin
            Refuse(Argument, UnknownErr, 'instanceId', '');
            exit;
        end;
        Response.Add('stepNo', Wait."Step No.");
        Response.Add('title', Wait."Confirmation Title");
        Response.Add('text', Wait."Confirmation Text");
        Response.Add('preparedAt', Wait."First Attempt At");
        Response.Add('expiresAt', Wait."Confirmation Expires At");
        if CurrentDateTime() >= Wait."Confirmation Expires At" then begin
            Response.Replace('playbookStatus', 'Cancelled');
            Response.Replace('error', StrSubstNo(ExpiredTxt, Wait."Confirmation Expires At"));
            Response.Add('expired', true);
            Argument.SetResponseJson(Response);
            exit;
        end;
        if IncludeWorkspace then begin
            State := Wait.GetState();
            State.GetObject('workspace').WriteTo(Value);
            Value := LogMgt.MaskSecrets(Value);
            Response.Add('workspaceSize', Utf8Size(Value));
            if Utf8Size(Value) <= 1048576 then begin
                Masked.ReadFrom(Value);
                Response.Add('workspace', Masked);
            end else
                Response.Add('nextStep', WorkspaceNextTxt);
        end;
        File.SetRange("Instance ID", Id);
        if not IsNullGuid(FileId) then
            File.SetRange("Staging ID", FileId);
        if File.FindSet() then
            repeat
                if IncludeFiles or not IsNullGuid(FileId) then
                    Files.Add(FileInfo(File));
            until File.Next() = 0;
        if IncludeFiles then
            Response.Add('files', Files);
        if not IsNullGuid(FileId) then begin
            if not File.FindFirst() then begin
                Refuse(Argument, UnknownErr, 'stagingId', 'a file of this run');
                exit;
            end;
            AddRows(File, Skip, Take, Response);
        end;
        Response.WriteTo(Value);
        if Utf8Size(Value) > 1048576 then begin
            Refuse(Argument, SmallerNextTxt, 'take', 'smaller page');
            exit;
        end;
        Argument.SetResponseJson(Response);
    end;

    /// <summary>Records the direct starter answer, then returns the same invariant run summary as Run.</summary>
    internal procedure ExecuteResume(var Argument: Record "Message Argument ori")
    var
        Confirmation: Codeunit "Playbook Confirmation ori";
        Request: JsonObject;
        Token: JsonToken;
        Id: Guid;
        Decision: Text;
        Reason: Text;
        Refusal: Text;
        Background: Boolean;
        Serialized: Text;
    begin
        Request := Argument.GetRequestJson();
        if not ReadId(Request, Id) then begin
            Refuse(Argument, IdErr, 'instanceId', 'GUID');
            exit;
        end;
        if not ReadText(Request, 'decision', Decision) or not ReadText(Request, 'reason', Reason) then begin
            Refuse(Argument, StrSubstNo(ParameterErr, 'decision / reason', 'text'), 'decision', 'confirm, reject');
            exit;
        end;
        if StrLen(Reason) > 2048 then begin
            Refuse(Argument, StrSubstNo(ParameterErr, 'reason', '0..2048 characters'), 'reason', '0..2048');
            exit;
        end;
        if Request.Get('background', Token) then begin
            Token.WriteTo(Serialized);
            if not (Serialized in ['true', 'false']) then begin
                Refuse(Argument, StrSubstNo(ParameterErr, 'background', 'boolean'), 'background', 'boolean');
                exit;
            end;
            Background := Serialized = 'true';
        end;
        if not Confirmation.Answer(Id, Decision, Reason, Background, false, Refusal) then begin
            Refuse(Argument, Refusal, 'instanceId', 'waiting confirmation owned by caller');
            exit;
        end;
        Argument.SetResponseJson(GetSummary(Id));
    end;

    /// <summary>Run response after answering, without private state.</summary>
    internal procedure GetSummary(Id: Guid): JsonObject
    var
        Instance: Record "Playbook Instance ori";
    begin
        Instance.Get(Id);
        exit(Summary(Instance));
    end;

    local procedure Summary(Instance: Record "Playbook Instance ori") Result: JsonObject
    var
        Workspace: Codeunit "Playbook Workspace ori";
    begin
        Result.Add('status', 'Success');
        Result.Add('instanceId', Format(Instance.ID, 0, 4));
        Result.Add('playbookCode', Instance."Playbook Code");
        Result.Add('playbookStatus', Workspace.StatusToText(Instance.Status));
        Result.Add('startedAt', Instance."Started At");
        Result.Add('completedAt', Instance."Completed At");
        Result.Add('stepsExecuted', Instance."Steps Executed");
        Result.Add('stepsFailed', Instance."Steps Failed");
        Result.Add('itemsProcessed', Instance."Items Processed");
        Result.Add('error', Instance."Error Text");
        if Instance.Status = Instance.Status::Waiting then begin
            Result.Add('attempt', Instance."Attempt No.");
            Result.Add('nextAttemptAt', Instance."Next Attempt At");
        end;
    end;

    /// <summary>Metadata only; never returns the private content blob.</summary>
    internal procedure FileInfo(File: Record "Playbook Confirm File ori") Result: JsonObject
    begin
        Result.Add('stagingId', Format(File."Staging ID", 0, 4));
        Result.Add('name', File."File Name");
        Result.Add('contentType', File."Content Type");
        Result.Add('size', File.Size);
        Result.Add('rows', File."Row Count");
    end;

    local procedure AddRows(var File: Record "Playbook Confirm File ori"; Skip: Integer; Take: Integer; var Result: JsonObject)
    var
        ConfirmFiles: Codeunit "Playbook Confirm Files ori";
        InStr: InStream;
        Rows: JsonArray;
        PageRows: JsonArray;
        Row: JsonToken;
        Index: Integer;
        Last: Integer;
    begin
        Result.Add('file', FileInfo(File));
        File.CalcFields(Content);
        File.Content.CreateInStream(InStr, TextEncoding::UTF8);
        if not ConfirmFiles.ReadRows(InStr, Rows) then
            exit;
        Last := Skip;
        if Take > Rows.Count() - Skip then
            Last := Rows.Count()
        else
            Last := Skip + Take;
        for Index := Skip to Last - 1 do begin
            Rows.Get(Index, Row);
            PageRows.Add(Row);
        end;
        Result.Add('total', Rows.Count());
        Result.Add('skip', Skip);
        Result.Add('take', Take);
        Result.Add('returned', PageRows.Count());
        Result.Add('rows', PageRows);
    end;

    local procedure ReadId(Request: JsonObject; var Id: Guid): Boolean
    begin
        exit(ReadGuid(Request, 'instanceId', Id));
    end;

    local procedure ReadGuid(Request: JsonObject; Name: Text; var Id: Guid): Boolean
    var
        Value: Text;
    begin
        if not ReadText(Request, Name, Value) then
            exit(false);
        if not Evaluate(Id, Value) then
            exit(false);
        exit(not IsNullGuid(Id));
    end;

    local procedure ReadText(Request: JsonObject; Name: Text; var Value: Text): Boolean
    var
        Token: JsonToken;
    begin
        Value := '';
        if not Request.Get(Name, Token) then
            exit(true);
        if not Token.IsValue() then
            exit(false);
        Token.WriteTo(Value);
        if CopyStr(Value, 1, 1) <> '"' then
            exit(false);
        Value := Token.AsValue().AsText();
        exit(true);
    end;

    local procedure ReadInteger(Request: JsonObject; Name: Text; var Value: Integer; Maximum: Integer): Boolean
    var
        Token: JsonToken;
        Serialized: Text;
    begin
        if not Request.Get(Name, Token) then
            exit(true);
        if not Token.IsValue() then
            exit(false);
        Token.WriteTo(Serialized);
        if not Evaluate(Value, Serialized, 9) then
            exit(false);
        if Format(Value, 0, 9) <> Serialized then
            exit(false);
        exit((Value >= 0) and (Value <= Maximum));
    end;

    local procedure Utf8Size(Value: Text): Integer
    var
        Blob: Codeunit "Temp Blob";
        OutStr: OutStream;
    begin
        Blob.CreateOutStream(OutStr, TextEncoding::UTF8);
        OutStr.WriteText(Value);
        exit(Blob.Length());
    end;

    local procedure Refuse(var Argument: Record "Message Argument ori"; MessageText: Text; Parameter: Text; Expected: Text)
    begin
        Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, MessageText, Parameter, '', Expected, DirectNextTxt);
    end;
}
