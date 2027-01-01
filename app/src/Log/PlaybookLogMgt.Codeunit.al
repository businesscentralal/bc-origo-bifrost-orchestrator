/// <summary>
/// CRUD helpers for playbook instance and step log records.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

codeunit 10035549 "Playbook Log Mgt ori"
{
    Access = Internal;
    Permissions = tabledata "Playbook ori" = RM,
                  tabledata "Playbook Instance ori" = RIMD,
                  tabledata "Playbook Step Log ori" = RIMD;

    var
        AbandonedErr: Label 'Closed as abandoned: the run was still Running %1 hours after it started and never wrote its own completion.', Comment = '%1 = hours since the run started, is-IS=Lokað sem yfirgefið: keyrslan var enn í gangi %1 klukkustundum eftir að hún hófst og skráði aldrei lok sín.';
        RedactedTok: Label '[redacted]', Locked = true;
        SecretMarkersTok: Label 'password,secret,apikey,api_key,authorization,bearer,credential,accesstoken,refreshtoken,access_token,refresh_token,token_id,token_response,authentication_token', Locked = true;

    /// <summary>
    /// Creates a new playbook instance record and returns its ID. Context is stored with secret-like values masked
    /// (issue #454); the run itself keeps working with the caller's text.
    /// </summary>
    procedure CreateInstance(PlaybookCode: Code[20]; InitialRequestText: Text): Guid
    var
        Instance: Record "Playbook Instance ori";
        OutStr: OutStream;
    begin
        Instance.Init();
        Instance.ID := CreateGuid();
        Instance."Playbook Code" := PlaybookCode;
        Instance.Status := Instance.Status::Running;
        Instance."Started At" := CurrentDateTime();
        Instance."Initiated By" := UserSecurityId();

        if InitialRequestText <> '' then begin
            Instance.Context.CreateOutStream(OutStr, TextEncoding::UTF8);
            OutStr.WriteText(MaskSecrets(InitialRequestText));
        end;

        Instance.Insert(true);
        exit(Instance.ID);
    end;

    /// <summary>
    /// Marks an instance as completed or failed.
    /// </summary>
    procedure CompleteInstance(InstanceId: Guid; NewStatus: Enum "Playbook Inst. Status ori"; StepsExecuted: Integer; StepsFailed: Integer; ItemsProcessed: Integer; ErrorText: Text)
    var
        Instance: Record "Playbook Instance ori";
        WaitMgt: Codeunit "Playbook Wait Mgt ori";
    begin
        WaitMgt.Release(InstanceId);
        Instance.Get(InstanceId);
        Instance.Status := NewStatus;
        Instance."Next Attempt At" := 0DT;
        Instance."Completed At" := CurrentDateTime();
        Instance."Total Duration" := Instance."Completed At" - Instance."Started At";
        Instance."Steps Executed" := StepsExecuted;
        Instance."Steps Failed" := StepsFailed;
        Instance."Items Processed" := ItemsProcessed;
        Instance."Error Text" := CopyStr(ErrorText, 1, MaxStrLen(Instance."Error Text"));
        Instance.Modify(true);
    end;

    /// <summary>
    /// Closes an instance that a Stop with error step ended: Failed, with exactly the author's text.
    /// </summary>
    /// <param name="InstanceId">The playbook instance.</param>
    /// <param name="StepsExecuted">Executed steps.</param>
    /// <param name="StepsFailed">Failed steps.</param>
    /// <param name="ItemsProcessed">Items processed.</param>
    /// <param name="ErrorText">The author's text with its references filled in.</param>
    procedure CompleteStoppedInstance(InstanceId: Guid; StepsExecuted: Integer; StepsFailed: Integer; ItemsProcessed: Integer; ErrorText: Text)
    var
        Instance: Record "Playbook Instance ori";
    begin
        CompleteInstance(InstanceId, "Playbook Inst. Status ori"::Failed, StepsExecuted, StepsFailed, ItemsProcessed, ErrorText);
        Instance.Get(InstanceId);
        Instance."Authored Stop" := true;
        Instance.Modify(true);
    end;

    /// <summary>
    /// Closes an instance whose run was stopped by an error, when it is still Running. The counters stay as stored.
    /// </summary>
    /// <param name="InstanceId">The playbook instance.</param>
    /// <param name="ErrorText">The error that stopped the run.</param>
    procedure FailRunningInstance(InstanceId: Guid; ErrorText: Text)
    var
        Instance: Record "Playbook Instance ori";
    begin
        Instance.ReadIsolation := IsolationLevel::UpdLock;
        Instance.Get(InstanceId);
        if Instance.Status <> Instance.Status::Running then
            exit;
        CompleteInstance(InstanceId, "Playbook Inst. Status ori"::Failed, Instance."Steps Executed", Instance."Steps Failed", Instance."Items Processed", ErrorText);
    end;

    /// <summary>
    /// Closes instances that are still Running long after they started as Failed, with an error text and
    /// Completed At. Nothing is deleted; the step log rows stay. The header of each touched playbook is
    /// stamped again from its newest started instance. Only instances inside the record's filters and marks are touched.
    /// </summary>
    /// <param name="Instance">The instances to look at (filters and marks are kept).</param>
    /// <param name="OlderThanHours">Only instances that started more than this many hours ago are closed.</param>
    /// <returns>The number of instances closed.</returns>
    procedure CloseAbandonedInstances(var Instance: Record "Playbook Instance ori"; OlderThanHours: Integer): Integer
    var
        Candidate: Record "Playbook Instance ori";
        HeaderStamp: Codeunit "Playbook Header Stamp ori";
        WaitMgt: Codeunit "Playbook Wait Mgt ori";
        Closed: Integer;
    begin
        Candidate.Copy(Instance);
        // #652: a filter group of its own, so these limits narrow the caller's filters on the same fields instead of replacing them.
        Candidate.FilterGroup(10);
        Candidate.SetRange(Status, Candidate.Status::Running);
        Candidate.SetFilter("Started At", '<%1', CurrentDateTime() - OlderThanHours * 3600000L);
        Candidate.FilterGroup(0);
        if Candidate.FindSet(true) then
            repeat
                // #430: a run that waited for days is Running again while a session makes its attempt.
                if WaitMgt.IsHeldByLiveSession(Candidate.ID) then
                    continue;
                WaitMgt.Release(Candidate.ID);
                Candidate.Status := Candidate.Status::Failed;
                Candidate."Completed At" := CurrentDateTime();
                Candidate."Total Duration" := Candidate."Completed At" - Candidate."Started At";
                Candidate."Error Text" := CopyStr(StrSubstNo(AbandonedErr, OlderThanHours), 1, MaxStrLen(Candidate."Error Text"));
                Candidate.Modify(true);
                HeaderStamp.Stamp(Candidate."Playbook Code");
                Closed += 1;
            until Candidate.Next() = 0;
        exit(Closed);
    end;

    /// <summary>
    /// The Error Text of a failed step: the first of its Failed log rows (the lowest iteration) that has one.
    /// </summary>
    /// <param name="InstanceId">The playbook instance.</param>
    /// <param name="StepNo">The step.</param>
    /// <returns>The step's error text, or empty when the step logged none.</returns>
    procedure GetStepErrorText(InstanceId: Guid; StepNo: Integer): Text
    var
        StepLog: Record "Playbook Step Log ori";
    begin
        StepLog.SetLoadFields("Error Text");
        StepLog.SetRange("Instance ID", InstanceId);
        StepLog.SetRange("Step No.", StepNo);
        StepLog.SetRange(Status, StepLog.Status::Failed);
        StepLog.SetFilter("Error Text", '<>%1', '');
        if StepLog.FindFirst() then
            exit(StepLog."Error Text");
        exit('');
    end;

    /// <summary>
    /// The Error Text of a step that did not fail itself but called a playbook that did (#589): the first such row.
    /// </summary>
    /// <param name="InstanceId">The playbook instance.</param>
    /// <param name="StepNo">The step.</param>
    /// <returns>The error of the called run, or empty when no called run failed.</returns>
    procedure GetCalledPlaybookErrorText(InstanceId: Guid; StepNo: Integer): Text
    var
        StepLog: Record "Playbook Step Log ori";
        JsonHelper: Codeunit "Playbook JSON Helper ori";
        CalledErrorText: Text;
    begin
        StepLog.SetRange("Instance ID", InstanceId);
        StepLog.SetRange("Step No.", StepNo);
        StepLog.SetRange("Message Type", StepLog."Message Type"::"Orchestrator.Playbook.Run");
        StepLog.SetFilter("Error Text", '<>%1', '');
        if StepLog.FindSet() then
            repeat
                if JsonHelper.IsFailedPlaybookAnswer(StepLog.GetResponseReceived(), CalledErrorText) then
                    exit(StepLog."Error Text");
            until StepLog.Next() = 0;
        exit('');
    end;

    /// <summary>
    /// The number of the first step of an instance that logged a Failed row, or 0.
    /// </summary>
    /// <param name="InstanceId">The playbook instance.</param>
    /// <returns>The lowest failed step number, or 0.</returns>
    procedure GetFirstFailedStepNo(InstanceId: Guid): Integer
    var
        StepLog: Record "Playbook Step Log ori";
    begin
        StepLog.SetLoadFields("Step No.");
        StepLog.SetRange("Instance ID", InstanceId);
        StepLog.SetRange(Status, StepLog.Status::Failed);
        if StepLog.FindFirst() then
            exit(StepLog."Step No.");
        exit(0);
    end;

    /// <summary>
    /// The response as JSON: JSON text is kept as it is, a plain-text answer becomes {"status":"Error","error":"..."}.
    /// </summary>
    local procedure AsJsonResponse(ResponseText: Text; IsError: Boolean): Text
    var
        Token: JsonToken;
        Wrapped: JsonObject;
        Result: Text;
    begin
        if Token.ReadFrom(ResponseText) then
            if Token.IsObject() or Token.IsArray() then
                exit(ResponseText);
        if IsError then begin
            Wrapped.Add('status', 'Error');
            Wrapped.Add('error', ResponseText);
        end else begin
            Wrapped.Add('status', 'Success');
            Wrapped.Add('result', ResponseText);
        end;
        Wrapped.WriteTo(Result);
        exit(Result);
    end;

    /// <summary>
    /// Logs a single step execution (one Dispatcher call).
    /// </summary>
    procedure LogStep(InstanceId: Guid; StepNo: Integer; IterationNo: Integer; MessageType: Enum "Message Type ori"; RequestText: Text; ResponseText: Text; StepDuration: Duration; StepStatus: Enum "Playbook Inst. Status ori"; ErrorText: Text; ElementText: Text; WorkspaceText: Text)
    begin
        LogStep(InstanceId, StepNo, IterationNo, MessageType, RequestText, ResponseText, StepDuration, StepStatus, ErrorText, ElementText, WorkspaceText, '');
    end;

    /// <summary>
    /// Logs a single step execution with the line a step that confirms from the preview writes (issue #189).
    /// </summary>
    /// <param name="ConfirmationNote">The preview count and the confirmed count, or the refusal; empty for an ordinary step.</param>
    procedure LogStep(InstanceId: Guid; StepNo: Integer; IterationNo: Integer; MessageType: Enum "Message Type ori"; RequestText: Text; ResponseText: Text; StepDuration: Duration; StepStatus: Enum "Playbook Inst. Status ori"; ErrorText: Text; ElementText: Text; WorkspaceText: Text; ConfirmationNote: Text)
    begin
        LogStep(InstanceId, StepNo, IterationNo, MessageType, RequestText, ResponseText, StepDuration, StepStatus, ErrorText, ElementText, WorkspaceText, ConfirmationNote, '');
    end;

    /// <summary>
    /// Logs a single step execution with an outcome note (issue #218). An outcome that is not an error, such as a
    /// Check that answered no, goes in the note and never in Error Text. Response Received is always JSON: a
    /// plain-text error answer is stored as {"status":"Error","error":"..."}. Request Sent is stored with secret-like
    /// values masked (issue #454).
    /// </summary>
    /// <param name="OutcomeNote">The non-error outcome of the step, or empty.</param>
    procedure LogStep(InstanceId: Guid; StepNo: Integer; IterationNo: Integer; MessageType: Enum "Message Type ori"; RequestText: Text; ResponseText: Text; StepDuration: Duration; StepStatus: Enum "Playbook Inst. Status ori"; ErrorText: Text; ElementText: Text; WorkspaceText: Text; ConfirmationNote: Text; OutcomeNote: Text)
    var
        StepLog: Record "Playbook Step Log ori";
        PreviousLog: Record "Playbook Step Log ori";
        Instance: Record "Playbook Instance ori";
        Step: Record "Playbook Step ori";
    begin
        StepLog.Init();
        Instance.SetLoadFields("Playbook Code");
        Step.SetLoadFields("Step Kind");
        if Instance.Get(InstanceId) then
            if Step.Get(Instance."Playbook Code", StepNo) then
                StepLog."Step Kind" := Step."Step Kind";
        StepLog."Instance ID" := InstanceId;
        StepLog."Step No." := StepNo;
        StepLog."Iteration No." := IterationNo;
        StepLog."Message Type" := MessageType;
        StepLog.Status := StepStatus;
        StepLog.Duration := StepDuration;
        StepLog."Error Text" := CopyStr(ErrorText, 1, MaxStrLen(StepLog."Error Text"));
        StepLog."Confirmation Note" := CopyStr(ConfirmationNote, 1, MaxStrLen(StepLog."Confirmation Note"));
        StepLog."Outcome Note" := CopyStr(OutcomeNote, 1, MaxStrLen(StepLog."Outcome Note"));

        if RequestText <> '' then
            StepLog.SetRequestSent(MaskSecrets(RequestText));
        if ResponseText <> '' then
            StepLog.SetResponseReceived(AsJsonResponse(ResponseText, (StepStatus = StepStatus::Failed) or (ErrorText <> '')));
        if ElementText <> '' then
            StepLog.SetIteratorElement(ElementText);
        if (WorkspaceText <> '') and (StepStatus = StepStatus::Failed) then
            StepLog.SetWorkspaceSnapshot(RedactWorkspaceSnapshot(WorkspaceText));

        // #356: a step that the runner enters again (a Check step whose failure path returns to itself, as in a CopyRun.Get poll)
        // keeps one log row per step and iteration: the latest execution replaces the earlier one instead of failing on the key.
        PreviousLog.SetLoadFields("Instance ID");
        if PreviousLog.Get(InstanceId, StepNo, IterationNo) then
            PreviousLog.Delete(true);
        StepLog.Insert(true);
    end;

    /// <summary>
    /// Removes personal data and secret-like values from a workspace document before it is stored in a
    /// long-lived step log (issue #216). The whole <c>_who</c> context (user, salesperson, company contact
    /// data, Telegram chat ID, notifications, approvals, system prompt) is replaced by a marker, <c>_sys.userId</c>
    /// is masked, and the whole value of any property whose name looks like a secret is masked at every depth. Step results
    /// (<c>_steps</c>), <c>_run</c>, <c>_initial</c> and the other <c>_sys</c> values stay, so a failed step
    /// can still be debugged.
    /// </summary>
    /// <param name="WorkspaceText">The serialised workspace JSON.</param>
    /// <returns>Text. The redacted JSON, or the original text when it is not a JSON object.</returns>
    internal procedure RedactWorkspaceSnapshot(WorkspaceText: Text): Text
    var
        Root: JsonObject;
        SysToken: JsonToken;
        Result: Text;
    begin
        if not Root.ReadFrom(WorkspaceText) then
            exit(WorkspaceText);
        if Root.Contains('_who') then begin
            Root.Remove('_who');
            Root.Add('_who', RedactedTok);
        end;
        if Root.Get('_sys', SysToken) then
            if SysToken.IsObject() then
                if SysToken.AsObject().Contains('userId') then begin
                    SysToken.AsObject().Remove('userId');
                    SysToken.AsObject().Add('userId', RedactedTok);
                end;
        MaskSecretLikeKeys(Root.AsToken());
        Root.WriteTo(Result);
        exit(Result);
    end;

    /// <summary>
    /// Masks the value of every property named like a secret, at every depth, before a request is stored in the log
    /// (issue #454). Only names are looked at: JSON inside a string value is not parsed. The caller keeps the real text.
    /// </summary>
    /// <param name="JsonText">The request about to be stored.</param>
    /// <returns>The masked JSON, or the original text unchanged when it is not a JSON object or array, or when no name matches.</returns>
    internal procedure MaskSecrets(JsonText: Text): Text
    var
        Root: JsonToken;
        Result: Text;
    begin
        if not Root.ReadFrom(JsonText) then
            exit(JsonText);
        if not MaskSecretLikeKeys(Root) then
            exit(JsonText);
        Root.WriteTo(Result);
        exit(Result);
    end;

    /// <summary>
    /// Walks objects and arrays, also arrays in arrays, and replaces the whole value (scalar, object or array) under a
    /// secret-like name. A null value stays null.
    /// </summary>
    /// <param name="Node">The token to walk; its content is changed in place.</param>
    /// <returns>True when at least one value was replaced.</returns>
    local procedure MaskSecretLikeKeys(Node: JsonToken): Boolean
    var
        Child: JsonToken;
        NodeObject: JsonObject;
        KeyName: Text;
        Masked: Boolean;
    begin
        if Node.IsArray() then
            foreach Child in Node.AsArray() do
                if MaskSecretLikeKeys(Child) then
                    Masked := true;
        if not Node.IsObject() then
            exit(Masked);

        NodeObject := Node.AsObject();
        foreach KeyName in NodeObject.Keys() do begin
            NodeObject.Get(KeyName, Child);
            if IsSecretLikeKey(KeyName) then begin
                if not IsNullValue(Child) then begin
                    NodeObject.Replace(KeyName, RedactedTok);
                    Masked := true;
                end;
            end else
                if MaskSecretLikeKeys(Child) then
                    Masked := true;
        end;
        exit(Masked);
    end;

    /// <summary>The text that stands for a masked value.</summary>
    internal procedure MaskText(): Text
    begin
        exit(RedactedTok);
    end;

    local procedure IsNullValue(Token: JsonToken): Boolean
    begin
        if not Token.IsValue() then
            exit(false);
        exit(Token.AsValue().IsNull());
    end;

    /// <summary>True when a value under this name is masked in the log and in answers.</summary>
    /// <param name="KeyName">The property name.</param>
    internal procedure IsSecretLikeKey(KeyName: Text): Boolean
    var
        Marker: Text;
        Lower: Text;
    begin
        Lower := KeyName.ToLower();
        foreach Marker in SecretMarkersTok.Split(',') do
            if Lower.Contains(Marker) then
                exit(true);
        exit(false);
    end;
}
