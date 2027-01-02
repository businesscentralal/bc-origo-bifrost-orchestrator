namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;
using System.Utilities;

/// <summary>Starter-only run reads and direct confirmation answers.</summary>
codeunit 10035118 "Playbook Confirm Handler ori"
{
    Access = Internal;
    Permissions = tabledata "Playbook Instance ori" = R,
                  tabledata "Playbook Wait ori" = R,
                  tabledata "Playbook Confirm File ori" = R,
                  tabledata "Playbook Step Log ori" = R;

    var
        UnknownErr: Label 'The run is unknown or is not waiting for confirmation.', Comment = 'is-IS=Keyrslan er óþekkt eða bíður ekki staðfestingar.';
        IdErr: Label 'instanceId must be a non-empty GUID.', Comment = 'is-IS=instanceId verður að vera gilt GUID-auðkenni.';
        ParameterErr: Label 'Invalid %1. Allowed: %2.', Comment = '%1 = parameter, %2 = allowed range, is-IS=Ógilt %1. Leyfilegt: %2.';
        DirectNextTxt: Label 'Read your run with Orchestrator.Playbook.GetRun, then call Resume directly as its starter.', Comment = 'is-IS=Lestu keyrsluna þína með Orchestrator.Playbook.GetRun og kallaðu síðan beint á Resume sem upphafsnotandi.';
        RunFileTxt: Label 'a file of this run', Comment = 'is-IS=skrá úr þessari keyrslu';
        WaitingRunTxt: Label 'a run you started that waits for confirmation', Comment = 'is-IS=keyrsla sem þú ræstir og bíður staðfestingar';
        UpdateNextTxt: Label 'Read your run with Orchestrator.Playbook.GetRun, then call UpdateRun directly as its starter while it waits.', Comment = 'is-IS=Lestu keyrsluna þína með Orchestrator.Playbook.GetRun og kallaðu síðan beint á UpdateRun sem upphafsnotandi meðan hún bíður.';
        SessionNextTxt: Label 'Call Orchestrator.Playbook.Resume again with background false.', Comment = 'is-IS=Kallaðu aftur á Orchestrator.Playbook.Resume með background false.';
        EditableAloneTok: Label 'workspace,workspaceSize,nextStep,files', Locked = true;
        LargeLineTxt: Label 'Line %1 of the list does not fit in an answer of 1 MB. Open Prepared Lines in Business Central to see it. The run is still waiting.', Comment = '%1 = position of the line, is-IS=Lína %1 í listanum rúmast ekki í 1 MB svari. Opnaðu Tilbúnar línur í Business Central til að sjá hana. Keyrslan bíður enn.';
        EditableAloneTxt: Label 'The answer is larger than 1 MB, but the lines fit without the workspace and the files. Send the call again with include ["editable"] and the same skip and take. The run is still waiting.', Comment = 'is-IS=Svarið er stærra en 1 MB en línurnar rúmast án vinnusvæðisins og skránna. Sendu kallið aftur með include ["editable"] og sama skip og take. Keyrslan bíður enn.';
        SmallerNextTxt: Label 'Request fewer rows with take, or ask for files without workspace. The complete result was not returned.', Comment = 'is-IS=Biðja skal um færri raðir með take eða skrár án vinnusvæðis. Heildarniðurstöðunni var ekki skilað.';
        WorkspaceNextTxt: Label 'Workspace exceeds 1 MB; ask with include files. workspaceSize gives its complete size in bytes.', Comment = 'is-IS=Vinnusvæðið er stærra en 1 MB; biddu um include files. workspaceSize gefur alla stærð þess í bætum.';
        LargeStepLogTxt: Label 'The step log answer is larger than 1 MB. Request fewer entries with take. Download a single entry that is too large on the run card.', Comment = 'is-IS=Svar atburðaskrárinnar er stærra en 1 MB. Biddu um færri færslur með take. Sæktu staka færslu sem er of stór á keyrsluspjaldinu.';
        StepLogAloneTxt: Label 'omit stagingId with include stepLog', Comment = 'is-IS=slepptu stagingId með include stepLog';
        TotalsAloneTxt: Label 'include totals must be used alone and without stagingId', Comment = 'is-IS=include totals verður að vera eitt og sér og án stagingId';
        TotalsNextTxt: Label 'Totals are omitted because of the answer size. Read them with include ["totals"], using skip and take to page the groups.', Comment = 'is-IS=Samtölum er sleppt vegna stærðar svarsins. Lestu þær með include ["totals"] og notaðu skip og take til að fletta hópunum.';
        StepNoOnlyTxt: Label 'stepNo only with include stepLog', Comment = 'is-IS=stepNo aðeins með include stepLog';

    /// <summary>Returns run summary and, only during a live confirmation wait, masked workspace and named files.</summary>
    internal procedure ExecuteGetRun(var Argument: Record "Message Argument ori")
    var
        Instance: Record "Playbook Instance ori";
        Wait: Record "Playbook Wait ori";
        File: Record "Playbook Confirm File ori";
        Confirmation: Codeunit "Playbook Confirmation ori";
        LogMgt: Codeunit "Playbook Log Mgt ori";
        Question: Codeunit "Playbook Question ori";
        EditLines: Codeunit "Playbook Edit Lines ori";
        SavedQuestion: JsonObject;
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
        IncludeStepLog: Boolean;
        IncludeEditable: Boolean;
        IncludeTotals: Boolean;
        StepNo: Integer;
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
        IncludeEditable := true;
        if Request.Get('include', Include) then begin
            IncludeWorkspace := false;
            IncludeFiles := false;
            IncludeEditable := false;
            if not Include.IsArray() then begin
                Refuse(Argument, StrSubstNo(ParameterErr, 'include', '["workspace","files","stepLog","editable","totals"]'), 'include', 'array');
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
                    'stepLog': IncludeStepLog := true;
                    'editable': IncludeEditable := true;
                    'totals': IncludeTotals := true;
                    else begin
                        Refuse(Argument, StrSubstNo(ParameterErr, 'include', 'workspace, files, stepLog, editable, totals'), 'include', 'workspace, files, stepLog, editable, totals');
                        exit;
                    end;
                end;
            end;
        end;
        if IncludeTotals then
            if (Include.AsArray().Count() <> 1) or Request.Contains('stagingId') then begin
                Refuse(Argument, StrSubstNo(ParameterErr, 'include', TotalsAloneTxt), 'include', TotalsAloneTxt);
                exit;
            end;
        if Request.Contains('stagingId') then
            if not ReadGuid(Request, 'stagingId', FileId) then begin
                Refuse(Argument, StrSubstNo(ParameterErr, 'stagingId', 'GUID'), 'stagingId', 'GUID');
                exit;
            end;
        if IncludeStepLog then begin
            if not Request.Contains('stepNo') or not ReadInteger(Request, 'stepNo', StepNo, 2147483647) then begin
                Refuse(Argument, StrSubstNo(ParameterErr, 'stepNo', 'stepNo >= 0'), 'stepNo', 'stepNo >= 0');
                exit;
            end;
            // skip and take page one thing at a time: the step log or the rows of a file.
            if Request.Contains('stagingId') then begin
                Refuse(Argument, StrSubstNo(ParameterErr, 'stagingId', StepLogAloneTxt), 'stagingId', StepLogAloneTxt);
                exit;
            end;
        end else
            if Request.Contains('stepNo') then begin
                Refuse(Argument, StrSubstNo(ParameterErr, 'stepNo', StepNoOnlyTxt), 'stepNo', StepNoOnlyTxt);
                exit;
            end;
        Response := Summary(Instance);
        if IncludeStepLog then begin
            // Only the starter gets this far, so this is the starter's own run.
            AddStepLog(Instance, StepNo, Skip, Take, Response);
            Response.WriteTo(Value);
            if Utf8Size(Value) > 1048576 then begin
                Refuse(Argument, LargeStepLogTxt, 'take', 'smaller page');
                exit;
            end;
        end;
        if Instance.Status <> Instance.Status::"Waiting for Confirmation" then begin
            Argument.SetResponseJson(Response);
            exit;
        end;
        if not Wait.Get(Id) then begin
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
            Response.Replace('error', Confirmation.ExpiredText(Wait."Confirmation Expires At"));
            Response.Add('expired', true);
            Argument.SetResponseJson(Response);
            exit;
        end;
        State := Wait.GetState();
        if Question.GetQuestion(State, SavedQuestion) then
            Response.Add('question', SavedQuestion);
        // skip and take page the lines, unless they page the step log or the rows of a file.
        if IncludeEditable and EditLines.HasList(State) then
            Response.Add('editable', EditLines.GetRunObject(State, Skip, Take, not IncludeStepLog and IsNullGuid(FileId)));
        if IncludeTotals and EditLines.HasList(State) then
            Response.Add('totals', EditLines.GetTotalsPage(State, Skip, Take));
        if IncludeWorkspace then begin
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
                Refuse(Argument, UnknownErr, 'stagingId', RunFileTxt);
                exit;
            end;
            AddRows(File, Skip, Take, Response);
        end;
        Response.WriteTo(Value);
        if Utf8Size(Value) > 1048576 then begin
            OmitEditableTotals(Response);
            Response.WriteTo(Value);
        end;
        if Utf8Size(Value) > 1048576 then begin
            if IncludeStepLog then
                Refuse(Argument, LargeStepLogTxt, 'take', 'smaller page')
            else
                if not IncludeEditable or not IsNullGuid(FileId) or not EditLines.HasList(State) then
                    Refuse(Argument, SmallerNextTxt, 'take', 'smaller page')
                else
                    case true of
                        EditableAloneFits(Response):
                            Refuse(Argument, EditableAloneTxt, 'include', 'editable');
                        Take = 1:
                            // One line alone does not fit: the page Prepared Lines still shows it.
                            Refuse(Argument, StrSubstNo(LargeLineTxt, Skip + 1), 'take', '');
                        else
                            Refuse(Argument, SmallerNextTxt, 'take', 'smaller page');
                    end;
            exit;
        end;
        Argument.SetResponseJson(Response);
    end;

    local procedure OmitEditableTotals(var Response: JsonObject)
    var
        Token: JsonToken;
        Editable: JsonObject;
    begin
        if not Response.Get('editable', Token) then
            exit;
        Editable := Token.AsObject();
        if not Editable.Contains('totals') then
            exit;
        Editable.Remove('totals');
        Editable.Add('nextStep', TotalsNextTxt);
        Response.Replace('editable', Editable);
    end;

    // The answer that include ["editable"] gives: the same one without the workspace and the files.
    local procedure EditableAloneFits(Response: JsonObject): Boolean
    var
        Alone: JsonObject;
        Name: Text;
        Value: Text;
    begin
        Alone := Response.Clone().AsObject();
        foreach Name in EditableAloneTok.Split(',') do
            if Alone.Contains(Name) then
                Alone.Remove(Name);
        Alone.WriteTo(Value);
        exit(Utf8Size(Value) <= 1048576);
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
        Parameter: Text;
        Expected: Text;
        NextStep: Text;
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
        if Request.Get('answer', Token) then
            Confirmation.SetAnswer(Token);
        if Request.Get('version', Token) then
            Confirmation.SetVersion(Token);
        if not Confirmation.Answer(Id, Decision, Reason, Background, false, Refusal) then begin
            if Confirmation.GetListRefusal(Parameter, Expected, NextStep) then begin
                Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, Refusal, Parameter, '', Expected, NextStep);
                exit;
            end;
            if Confirmation.GetAnswerRefusal(Expected, NextStep) then begin
                Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, Refusal, 'answer', '', Expected, NextStep);
                exit;
            end;
            if Confirmation.IsSessionRefusal() then
                Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, Refusal, 'background', 'true', 'false', SessionNextTxt)
            else
                Refuse(Argument, Refusal, 'instanceId', WaitingRunTxt);
            exit;
        end;
        Argument.SetResponseJson(GetSummary(Id));
    end;

    /// <summary>Changes lines in the editable list of the caller's own waiting run and answers with the new version.</summary>
    internal procedure ExecuteUpdateRun(var Argument: Record "Message Argument ori")
    var
        Instance: Record "Playbook Instance ori";
        Confirmation: Codeunit "Playbook Confirmation ori";
        Workspace: Codeunit "Playbook Workspace ori";
        Request: JsonObject;
        Response: JsonObject;
        Token: JsonToken;
        Lines: JsonToken;
        Remove: JsonToken;
        RemovedLines: Integer;
        Remaining: Integer;
        HasLines: Boolean;
        HasRemove: Boolean;
        Id: Guid;
        NewVersion: Integer;
        ChangedLines: Integer;
        Refusal: Text;
        Parameter: Text;
        Expected: Text;
        NextStep: Text;
    begin
        Request := Argument.GetRequestJson();
        if not ReadId(Request, Id) then begin
            Refuse(Argument, IdErr, 'instanceId', 'GUID');
            exit;
        end;
        if Request.Get('version', Token) then
            Confirmation.SetVersion(Token);
        HasLines := Request.Get('lines', Lines);
        HasRemove := Request.Get('remove', Remove);
        if not Confirmation.UpdateRun(Id, HasLines, Lines, HasRemove, Remove, false, NewVersion, ChangedLines, RemovedLines, Remaining, Refusal) then begin
            if Confirmation.GetListRefusal(Parameter, Expected, NextStep) then
                Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, Refusal, Parameter, '', Expected, NextStep)
            else
                Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, Refusal, 'instanceId', '', WaitingRunTxt, UpdateNextTxt);
            exit;
        end;
        Instance.Get(Id);
        Response.Add('status', 'Success');
        Response.Add('instanceId', Format(Id, 0, 4));
        Response.Add('playbookStatus', Workspace.StatusToText(Instance.Status));
        Response.Add('version', NewVersion);
        Response.Add('changedLines', ChangedLines);
        Response.Add('removedLines', RemovedLines);
        Response.Add('remaining', Remaining);
        Argument.SetResponseJson(Response);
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

    local procedure AddStepLog(Instance: Record "Playbook Instance ori"; StepNo: Integer; Skip: Integer; Take: Integer; var Result: JsonObject)
    var
        StepLog: Record "Playbook Step Log ori";
        Workspace: Codeunit "Playbook Workspace ori";
        PageJson: JsonObject;
        Entry: JsonObject;
        Entries: JsonArray;
        InStr: InStream;
        StartRequest: Text;
        Total: Integer;
        Index: Integer;
    begin
        Instance.CalcFields(Context);
        if Instance.Context.HasValue() then begin
            Instance.Context.CreateInStream(InStr, TextEncoding::UTF8);
            InStr.ReadText(StartRequest);
        end;
        AddContent(PageJson, 'context', StartRequest);
        PageJson.Add('stepNo', StepNo);
        StepLog.SetRange("Instance ID", Instance.ID);
        StepLog.SetRange("Step No.", StepNo);
        Total := StepLog.Count();
        if (Take > 0) and (Skip < Total) then
            if StepLog.FindSet() then
                if (Skip = 0) or (StepLog.Next(Skip) = Skip) then
                    repeat
                        Clear(Entry);
                        Entry.Add('iterationNo', StepLog."Iteration No.");
                        Entry.Add('messageType', StepLog.GetMessageTypeText());
                        Entry.Add('status', Workspace.StatusToText(StepLog.Status));
                        Entry.Add('durationMs', StepLog.Duration / 1);
                        AddContent(Entry, 'requestSent', StepLog.GetRequestSent());
                        AddContent(Entry, 'responseReceived', StepLog.GetResponseReceived());
                        AddContent(Entry, 'iteratorElement', GetIteratorElement(StepLog));
                        AddContent(Entry, 'workspaceSnapshot', StepLog.GetWorkspaceSnapshot());
                        Entry.Add('errorText', StepLog."Error Text");
                        Entry.Add('outcomeNote', StepLog."Outcome Note");
                        Entry.Add('confirmationNote', StepLog."Confirmation Note");
                        Entries.Add(Entry);
                        Index += 1;
                    until (Index >= Take) or (StepLog.Next() = 0);
        PageJson.Add('total', Total);
        PageJson.Add('skip', Skip);
        PageJson.Add('take', Take);
        PageJson.Add('returned', Entries.Count());
        PageJson.Add('entries', Entries);
        Result.Add('stepLog', PageJson);
    end;

    /// <summary>Stored JSON is returned as JSON, other stored text as a string; nothing stored leaves the property out.</summary>
    local procedure AddContent(var Target: JsonObject; Name: Text; Content: Text)
    var
        Token: JsonToken;
    begin
        if Content = '' then
            exit;
        if Token.ReadFrom(Content) then
            Target.Add(Name, Token)
        else
            Target.Add(Name, Content);
    end;

    local procedure GetIteratorElement(var StepLog: Record "Playbook Step Log ori") Result: Text
    var
        InStr: InStream;
    begin
        StepLog.CalcFields("Iterator Element");
        if not StepLog."Iterator Element".HasValue() then
            exit('');
        StepLog."Iterator Element".CreateInStream(InStr, TextEncoding::UTF8);
        InStr.ReadText(Result);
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
