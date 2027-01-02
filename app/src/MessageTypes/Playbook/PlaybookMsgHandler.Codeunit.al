/// <summary>
/// Executes the Orchestrator.Playbook.* message types: run, schedule, and enqueue for Bifrost Playbooks.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;
using System.Threading;

codeunit 10035552 "Playbook Msg Handler ori"
{
    Access = Internal;
    Permissions =
        tabledata "Playbook ori" = RM,
        tabledata "Playbook Instance ori" = R,
        tabledata "Scheduled Entry ori" = RIMD,
        tabledata "Recurring Template ori" = R,
        tabledata "JQ Parameter ori" = RIM,
        tabledata "Job Queue Entry" = RIMD;

    /// <summary>
    /// Executes a Bifrost Playbook immediately and returns the execution result.
    /// </summary>
    /// <param name="Argument">Message argument carrying the request and receiving the response.</param>
    procedure ExecuteRun(var Argument: Record "Message Argument ori")
    var
        Playbook: Record "Playbook ori";
        Instance: Record "Playbook Instance ori";
        Runner: Codeunit "Playbook Runner ori";
        RunScope: Codeunit "Playbook Run Scope ori";
        Workspace: Codeunit "Playbook Workspace ori";
        Verify: Codeunit "Playbook Verify ori";
        WaitMgt: Codeunit "Playbook Wait Mgt ori";
        Parts: Codeunit "Orch B1 Contract Parts ori";
        InitialRequest: BigText;
        FinalResponse: BigText;
        RequestJson: JsonObject;
        ResponseJson: JsonObject;
        InitialRequestToken: JsonToken;
        InstanceId: Guid;
        FailedStepNo: Integer;
        RefusalText: Text;
        NextStepText: Text;
        LockNextStepText: Text;
        RecordLockedTok: Label 'RecordLocked', Locked = true;
    begin
        if not Playbook.ReadPermission() then begin
            Parts.RespondReadDenied(Argument, Database::"Playbook ori", Parts.PermissionSetNextStep('BIFROST Orchestr ori'));
            exit;
        end;
        RequestJson := Argument.GetRequestJson();
        GetPlaybook(Argument, RequestJson, Playbook);

        // A playbook that does not verify is not started: errors always refuse, warnings unless ignoreWarnings is true.
        if Verify.RefuseIfUnsafe(Argument, Playbook.Code, GetJsonBool(RequestJson, 'ignoreWarnings')) then
            exit;

        // #430: a run that cannot wait is refused before step 1.
        RefusalText := WaitMgt.GetStartRefusal(Playbook.Code, Workspace.IsInsideStep(), false, NextStepText);
        if RefusalText <> '' then begin
            Argument.RespondWithError("Bifrost Error Code ori"::PreconditionFailed, RefusalText, 'playbookCode', Playbook.Code, '', NextStepText);
            exit;
        end;

        if RequestJson.Get('initialRequest', InitialRequestToken) then
            InitialRequest.AddText(Format(InitialRequestToken));
        // #559: the calling step has filled in its template. The request it sends is data from here on.
        if Workspace.IsInsideStep() then begin
            Runner.SetRequestFilledIn();
            RunScope.SetRequestFilledIn();
        end;

        // A lock error that stops the run outside a step is answered with the instance, not raised (#425).
        Commit();
        if Database.IsInWriteTransaction() then begin
            Runner.Run(Playbook.Code, InitialRequest, FinalResponse, InstanceId);
            FailedStepNo := Runner.GetRunFailedStepNo();
            LockNextStepText := Runner.GetLockNextStep();
        end else begin
            RunScope.SetRun(Playbook.Code, InitialRequest);
            if not RunScope.Run() then begin
                AnswerFailedRun(Argument, Playbook.Code, RunScope);
                exit;
            end;
            InstanceId := RunScope.GetInstanceId();
            FailedStepNo := RunScope.GetFailedStepNo();
            LockNextStepText := RunScope.GetLockNextStep();
        end;

        Instance.SetLoadFields(Status, "Steps Executed", "Steps Failed", "Items Processed", "Attempt No.", "Next Attempt At", "Authored Stop", "Error Text");
        Instance.Get(InstanceId);

        ResponseJson.Add('status', 'Success');
        ResponseJson.Add('instanceId', Format(InstanceId, 0, 4));
        ResponseJson.Add('playbookCode', Playbook.Code);
        // StatusToText, not Format: this is a published API response, and plain Format returns the
        // localised caption ("Lokið" on an is-IS tenant) instead of the invariant enum name.
        ResponseJson.Add('playbookStatus', Workspace.StatusToText(Instance.Status));
        ResponseJson.Add('stepsExecuted', Instance."Steps Executed");
        ResponseJson.Add('stepsFailed', Instance."Steps Failed");
        ResponseJson.Add('itemsProcessed', Instance."Items Processed");
        if Instance.Status = Instance.Status::Waiting then begin
            ResponseJson.Add('attempt', Instance."Attempt No.");
            ResponseJson.Add('nextAttemptAt', Instance."Next Attempt At");
        end;
        if Instance."Authored Stop" then begin
            ResponseJson.Add('error', Instance."Error Text");
            ResponseJson.Add('authoredStop', true);
        end else
            if (Instance.Status = Instance.Status::Failed) and (FailedStepNo <> 0) then begin
                ResponseJson.Add('failedStepNo', FailedStepNo);
                ResponseJson.Add('error', Instance."Error Text");
                if LockNextStepText <> '' then begin
                    ResponseJson.Add('errorCode', RecordLockedTok);
                    ResponseJson.Add('nextStep', LockNextStepText);
                end;
            end;
        Argument.SetResponseJson(ResponseJson);
    end;

    /// <summary>
    /// Answers a run that Codeunit.Run rolled back. A lock error gives a status Error answer with the instance;
    /// any other error is raised again, as before.
    /// </summary>
    local procedure AnswerFailedRun(var Argument: Record "Message Argument ori"; PlaybookCode: Code[20]; var RunScope: Codeunit "Playbook Run Scope ori")
    var
        Instance: Record "Playbook Instance ori";
        Workspace: Codeunit "Playbook Workspace ori";
        WaitMgt: Codeunit "Playbook Wait Mgt ori";
        ResponseJson: JsonObject;
        InstanceIdValue: JsonValue;
        InstanceId: Guid;
        ErrorText: Text;
    begin
        ErrorText := GetLastErrorText();
        if not RunScope.IsLockErrorCode(GetLastErrorCode()) then begin
            // #430: a run that has saved itself is closed, so that nothing continues it after this error.
            if WaitMgt.IsSaved(RunScope.GetInstanceId()) then
                RunScope.CloseFailedRun(ErrorText);
            Error(ErrorText);
        end;

        RunScope.CloseFailedRun(ErrorText);
        InstanceId := RunScope.GetInstanceId();

        ResponseJson.Add('status', 'Error');
        ResponseJson.Add('error', ErrorText);
        if IsNullGuid(InstanceId) then
            InstanceIdValue.SetValueToNull()
        else
            InstanceIdValue.SetValue(Format(InstanceId, 0, 4));
        ResponseJson.Add('instanceId', InstanceIdValue);
        ResponseJson.Add('playbookCode', PlaybookCode);
        // Only a stored status is reported.
        Instance.ReadIsolation := IsolationLevel::ReadCommitted;
        Instance.SetLoadFields(Status);
        if not IsNullGuid(InstanceId) then
            if Instance.Get(InstanceId) then
                ResponseJson.Add('playbookStatus', Workspace.StatusToText(Instance.Status));
        ResponseJson.Add('anyStepExecuted', not IsNullGuid(InstanceId) and RunScope.IsAnyStepDispatched());
        Argument.SetResponseJson(ResponseJson);
    end;

    /// <summary>
    /// Creates an Orchestrator Entry for the playbook using the specified recurring template and notification settings.
    /// </summary>
    /// <param name="Argument">Message argument carrying the request and receiving the response.</param>
    procedure ExecuteSchedule(var Argument: Record "Message Argument ori")
    var
        Playbook: Record "Playbook ori";
        RecurringTemplate: Record "Recurring Template ori";
        ExistingEntry: Record "Scheduled Entry ori";
        Verify: Codeunit "Playbook Verify ori";
        Parts: Codeunit "Orch B1 Contract Parts ori";
        RequestJson: JsonObject;
        ResponseJson: JsonObject;
        EntrySystemId: Guid;
        OrchestratorEntryPkId: Guid;
        RecurringTemplateCode: Code[20];
        RecurringTemplateCodeText: Text;
        NotificationType: Enum "Notif. Type ori";
        NotificationRecipient: Text[2048];
        JobQueueCategoryCode: Code[10];
        EmitTelemetry: Boolean;
        RetryPolicy: Enum "Retry Policy ori";
        IgnoreWarnings: Boolean;
    begin
        if not Playbook.ReadPermission() then begin
            Parts.RespondReadDenied(Argument, Database::"Playbook ori", Parts.PermissionSetNextStep('BIFROST Orchestr ori'));
            exit;
        end;
        RequestJson := Argument.GetRequestJson();
        GetPlaybook(Argument, RequestJson, Playbook);

        // Enabling a schedule runs the same verification as Orchestrator.Playbook.Run.
        IgnoreWarnings := GetJsonBool(RequestJson, 'ignoreWarnings');
        if Verify.RefuseIfUnsafe(Argument, Playbook.Code, IgnoreWarnings) then
            exit;

        // #526: a code that is too long names no template. Cutting it off could schedule with another template.
        RecurringTemplateCodeText := GetJsonText(RequestJson, 'recurringTemplateCode');
        if StrLen(RecurringTemplateCodeText) > MaxStrLen(RecurringTemplateCode) then
            RaiseTemplateNotFound(Argument, RecurringTemplateCodeText);
        RecurringTemplateCode := CopyStr(RecurringTemplateCodeText, 1, MaxStrLen(RecurringTemplateCode));
        if RecurringTemplateCode = '' then
            RaiseParameterError(Argument, "Bifrost Error Code ori"::MissingParameter, MissingTemplateCodeErr, 'recurringTemplateCode', '', TemplateExpectedTok, MissingTemplateNextStepTok);
        if not RecurringTemplate.Get(RecurringTemplateCode) then
            RaiseTemplateNotFound(Argument, RecurringTemplateCode);
        if not RecurringTemplate.HasRecurringSchedule() then
            RaiseParameterError(Argument, "Bifrost Error Code ori"::PreconditionFailed, StrSubstNo(TemplateNoScheduleErr, RecurringTemplateCode), 'recurringTemplateCode', RecurringTemplateCode, TemplateWithScheduleExpectedTok, TemplateNoScheduleNextStepTok);
        // #527: the table refuses this too, but without a code, a parameter and a next step.
        if Playbook.FindOrchestratorEntry(ExistingEntry) then
            RaiseParameterError(Argument, "Bifrost Error Code ori"::PreconditionFailed, Playbook.AlreadyScheduledText(), 'playbookCode', Playbook.Code, UnscheduledExpectedTok, StrSubstNo(AlreadyScheduledNextStepTok, Format(ExistingEntry.SystemId, 0, 4)));

        NotificationType := ParseNotificationType(GetJsonText(RequestJson, 'notificationType'));
        NotificationRecipient := CopyStr(GetJsonText(RequestJson, 'notificationRecipient'), 1, 2048);
        JobQueueCategoryCode := CopyStr(GetJsonText(RequestJson, 'jobQueueCategoryCode'), 1, 10);
        EmitTelemetry := GetJsonBool(RequestJson, 'emitTelemetry');
        RetryPolicy := ParseRetryPolicy(GetJsonText(RequestJson, 'retryPolicy'));

        EntrySystemId := Playbook.CreateOrchestratorEntry(
            RecurringTemplateCode, NotificationType, NotificationRecipient,
            JobQueueCategoryCode, EmitTelemetry, RetryPolicy, IgnoreWarnings, OrchestratorEntryPkId);

        ResponseJson.Add('status', 'Success');
        ResponseJson.Add('playbookCode', Playbook.Code);
        ResponseJson.Add('scheduled', true);
        ResponseJson.Add('orchestratorEntryId', Format(EntrySystemId, 0, 4));
        ResponseJson.Add('orchestratorEntryPkId', Format(OrchestratorEntryPkId, 0, 4));
        AddHoursWarning(ResponseJson, RecurringTemplate."Starting Time");
        Argument.SetResponseJson(ResponseJson);
    end;

    /// <summary>
    /// #590: adds warnings[] when the schedule starts outside the hours of the management job. Nothing is added otherwise.
    /// </summary>
    local procedure AddHoursWarning(var ResponseJson: JsonObject; ScheduleStartingTime: Time)
    var
        SchedulerMgt: Codeunit "Scheduler Mgt ori";
        Warnings: JsonArray;
        Warning: JsonObject;
        WarningText: Text;
        EndingTime: Time;
        StartingTime: Time;
        OutsideHoursTok: Label 'OutsideManagementJobHours', Locked = true;
    begin
        WarningText := SchedulerMgt.GetHoursWarning(ScheduleStartingTime, StartingTime, EndingTime);
        if WarningText = '' then
            exit;
        Warning.Add('code', OutsideHoursTok);
        Warning.Add('message', WarningText);
        if StartingTime <> 0T then
            Warning.Add('startingTime', Format(StartingTime, 0, 9));
        if EndingTime <> 0T then
            Warning.Add('endingTime', Format(EndingTime, 0, 9));
        Warnings.Add(Warning);
        ResponseJson.Add('warnings', Warnings);
    end;

    /// <summary>
    /// Queues a Bifrost Playbook for a one-off background run instead of executing it in the
    /// caller's session, and returns the id of the Job Queue Entry that will pick it up. The
    /// delay defaults to 60 seconds and is raised back to 60 when a shorter one is requested.
    /// </summary>
    /// <param name="Argument">Message argument carrying the request and receiving the response.</param>
    procedure ExecuteEnqueue(var Argument: Record "Message Argument ori")
    var
        Playbook: Record "Playbook ori";
        Workspace: Codeunit "Playbook Workspace ori";
        Parts: Codeunit "Orch B1 Contract Parts ori";
        RequestJson: JsonObject;
        ResponseJson: JsonObject;
        InitialRequestToken: JsonToken;
        CategoryToken: JsonToken;
        DelayToken: JsonToken;
        JQEntryId: Guid;
        RequestDataText: Text;
        CategoryCode: Code[10];
        DelaySeconds: Integer;
    begin
        if not Playbook.ReadPermission() then begin
            Parts.RespondReadDenied(Argument, Database::"Playbook ori", Parts.PermissionSetNextStep('BIFROST Orchestr ori'));
            exit;
        end;
        RequestJson := Argument.GetRequestJson();
        GetPlaybook(Argument, RequestJson, Playbook);

        if RequestJson.Get('initialRequest', InitialRequestToken) then
            RequestDataText := Format(InitialRequestToken);

        if RequestJson.Get('jobQueueCategory', CategoryToken) then
            CategoryCode := CopyStr(CategoryToken.AsValue().AsText(), 1, 10);

        DelaySeconds := 60;
        if RequestJson.Get('delaySeconds', DelayToken) then
            DelaySeconds := DelayToken.AsValue().AsInteger();
        if DelaySeconds < 60 then
            DelaySeconds := 60;

        // #559: a request from a step of another playbook is already filled in.
        JQEntryId := Playbook.EnqueuePlaybook(RequestDataText, CategoryCode, DelaySeconds, Workspace.IsInsideStep());

        ResponseJson.Add('status', 'Success');
        ResponseJson.Add('playbookCode', Playbook.Code);
        ResponseJson.Add('jobQueueEntryId', Format(JQEntryId, 0, 4));
        ResponseJson.Add('delaySeconds', DelaySeconds);
        if CategoryCode <> '' then
            ResponseJson.Add('jobQueueCategory', CategoryCode);
        Argument.SetResponseJson(ResponseJson);
    end;

    local procedure GetPlaybookCode(var Argument: Record "Message Argument ori"; RequestJson: JsonObject): Text
    var
        PlaybookCodeToken: JsonToken;
    begin
        if RequestJson.Get('playbookCode', PlaybookCodeToken) then
            exit(PlaybookCodeToken.AsValue().AsText());
        if Argument.Subject <> '' then
            exit(Argument.Subject);
        RaiseParameterError(Argument, "Bifrost Error Code ori"::MissingParameter, MissingPlaybookCodeErr, 'playbookCode', '', PlaybookExpectedTok, MissingPlaybookNextStepTok);
    end;

    local procedure GetPlaybook(var Argument: Record "Message Argument ori"; RequestJson: JsonObject; var Playbook: Record "Playbook ori")
    var
        PlaybookCode: Code[20];
        PlaybookCodeText: Text;
    begin
        PlaybookCodeText := GetPlaybookCode(Argument, RequestJson);
        // #526: a code that is too long names no playbook. Cutting it off could start another playbook.
        if StrLen(PlaybookCodeText) > MaxStrLen(PlaybookCode) then
            RaisePlaybookNotFound(Argument, PlaybookCodeText);
        PlaybookCode := CopyStr(PlaybookCodeText, 1, MaxStrLen(PlaybookCode));
        if not Playbook.Get(PlaybookCode) then
            RaisePlaybookNotFound(Argument, PlaybookCode);
    end;

    local procedure RaisePlaybookNotFound(var Argument: Record "Message Argument ori"; ReceivedCode: Text)
    begin
        RaiseParameterError(Argument, "Bifrost Error Code ori"::RecordNotFound, StrSubstNo(PlaybookNotFoundErr, ReceivedCode), 'playbookCode', ReceivedCode, PlaybookExpectedTok, PlaybookNotFoundNextStepTok);
    end;

    local procedure RaiseTemplateNotFound(var Argument: Record "Message Argument ori"; ReceivedCode: Text)
    begin
        RaiseParameterError(Argument, "Bifrost Error Code ori"::RecordNotFound, StrSubstNo(TemplateNotFoundErr, ReceivedCode), 'recurringTemplateCode', ReceivedCode, TemplateExpectedTok, TemplateNotFoundNextStepTok);
    end;

    /// <summary>
    /// Raises one structured parameter error: the answer carries this code, the parameter, the received value,
    /// what was expected and the next step, instead of BusinessCentralError.
    /// </summary>
    local procedure RaiseParameterError(var Argument: Record "Message Argument ori"; ErrorCode: Enum "Bifrost Error Code ori"; Message: Text; Parameter: Text; Received: Text; Expected: Text; NextStep: Text)
    begin
        Argument.AddError(ErrorCode, Message, Parameter, Received, Expected, NextStep);
        Argument.RaiseCollectedErrors(ErrorCode, Message);
    end;

    var
        MissingPlaybookCodeErr: Label 'Request must include "playbookCode" in the data payload or as the subject.', Comment = 'is-IS=Beiðni verður að innihalda "playbookCode" í gagnahleðslunni eða sem viðfang.';
        MissingTemplateCodeErr: Label 'Request must include "recurringTemplateCode".', Comment = 'is-IS=Beiðni verður að innihalda "recurringTemplateCode".';
        PlaybookExpectedTok: Label 'the code of a playbook', Comment = 'is-IS=kóði keðju';
        MissingPlaybookNextStepTok: Label 'Send the playbook code in data.playbookCode or as the subject.', Comment = 'is-IS=Sendu kóða keðjunnar í data.playbookCode eða sem viðfang.';
        PlaybookNotFoundErr: Label 'No playbook has the code %1.', Comment = '%1 = the playbook code received, is-IS=Engin keðja hefur kóðann %1.';
        PlaybookNotFoundNextStepTok: Label 'Send the code of an existing playbook.', Comment = 'is-IS=Sendu kóða keðju sem er til.';
        TemplateExpectedTok: Label 'the code of a recurring template', Comment = 'is-IS=kóði endurtekningarsniðmáts';
        MissingTemplateNextStepTok: Label 'Send the code of a recurring template in data.recurringTemplateCode.', Comment = 'is-IS=Sendu kóða endurtekningarsniðmáts í data.recurringTemplateCode.';
        TemplateNotFoundErr: Label 'No recurring template has the code %1.', Comment = '%1 = the template code received, is-IS=Ekkert endurtekningarsniðmát hefur kóðann %1.';
        TemplateNotFoundNextStepTok: Label 'Send the code of an existing recurring template.', Comment = 'is-IS=Sendu kóða endurtekningarsniðmáts sem er til.';
        TemplateNoScheduleErr: Label 'Recurring template %1 has no schedule.', Comment = '%1 = the template code received, is-IS=Endurtekningarsniðmát %1 hefur enga tímaáætlun.';
        TemplateWithScheduleExpectedTok: Label 'the code of a recurring template with at least one weekday or a next run date formula', Comment = 'is-IS=kóði endurtekningarsniðmáts með að minnsta kosti einn vikudag eða formúlu næsta keyrsludags';
        TemplateNoScheduleNextStepTok: Label 'Set at least one weekday or a next run date formula on the template, or send the code of a template that has a schedule.', Comment = 'is-IS=Stilltu að minnsta kosti einn vikudag eða formúlu næsta keyrsludags á sniðmátinu eða sendu kóða sniðmáts sem hefur tímaáætlun.';
        UnscheduledExpectedTok: Label 'a playbook without a schedule', Comment = 'is-IS=keðja án tímaáætlunar';
        AlreadyScheduledNextStepTok: Label 'Open the playbook on the Playbook Card and choose Orchestrator Entry (SystemId %1). To replace the schedule, set Blocked on that card, then delete the entry and send the call again. To keep the schedule, do nothing.', Comment = '%1 = SystemId of the orchestrator entry, is-IS=Opnaðu spjald keðjunnar og veldu Vinnsluraðarstjórafærsla (SystemId %1). Til að skipta um tímaáætlun skaltu haka við Lokað á spjaldi færslunnar, eyða síðan færslunni og senda kallið aftur. Ekkert þarf að gera til að halda tímaáætluninni.';

    local procedure GetJsonText(RequestJson: JsonObject; PropertyName: Text): Text
    var
        Token: JsonToken;
    begin
        if RequestJson.Get(PropertyName, Token) then
            exit(Token.AsValue().AsText());
    end;

    local procedure GetJsonBool(RequestJson: JsonObject; PropertyName: Text): Boolean
    var
        Token: JsonToken;
    begin
        if RequestJson.Get(PropertyName, Token) then
            exit(Token.AsValue().AsBoolean());
    end;

    local procedure ParseNotificationType(Value: Text): Enum "Notif. Type ori"
    begin
        case UpperCase(Value) of
            'EMAIL':
                exit("Notif. Type ori"::EMail);
            'TELEGRAM':
                exit("Notif. Type ori"::Telegram);
            else
                exit("Notif. Type ori"::None);
        end;
    end;

    local procedure ParseRetryPolicy(Value: Text): Enum "Retry Policy ori"
    begin
        case UpperCase(Value) of
            'NEVER':
                exit("Retry Policy ori"::Never);
            'THREETIMES':
                exit("Retry Policy ori"::"Three Times");
            else
                exit("Retry Policy ori"::Always);
        end;
    end;
}
