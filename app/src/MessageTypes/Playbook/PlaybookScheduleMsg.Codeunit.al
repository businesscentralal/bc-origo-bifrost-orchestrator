/// <summary>
/// Implements the Orchestrator.Playbook.Schedule message type: creates an Orchestrator Entry
/// for a Bifrost Playbook using a recurring template and optional notification settings.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

codeunit 10035574 "Playbook Schedule Msg ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori"
{
    Access = Internal;

    /// <summary>
    /// Determines whether this message type is enabled.
    /// </summary>
    /// <returns>True; this message type is always enabled.</returns>
    procedure IsEnabled(): Boolean
    begin
        exit(true);
    end;

    /// <summary>
    /// Returns the table ID used to filter records for this message type.
    /// </summary>
    /// <returns>Zero; this message type is not bound to a table.</returns>
    procedure GetFilterTableNo(): Integer
    begin
        exit(0);
    end;

    /// <summary>
    /// Returns a human-readable description of this message type.
    /// </summary>
    /// <returns>Description text.</returns>
    procedure GetDescription(): Text[250]
    var
        DescriptionLbl: Label 'Schedule a Bifrost Playbook as an Orchestrator Entry with a recurring template.', Comment = 'is-IS=Áætla Bifröst keðju sem vinnsluraðarstjórafærslu með endurtekningarsniðmáti.';
    begin
        exit(DescriptionLbl);
    end;

    procedure GetKeywords(): Text
    var
        KeywordsLbl: Label 'schedule playbook, recurring playbook, recurring template, schedule workflow', Comment = 'is-IS=áætlun keðju, endurtekin keðja, endurtekningarsniðmát, áætlun verkflæðis';
    begin
        exit(KeywordsLbl);
    end;

    procedure GetSelectionDescription(): Text
    var
        SelectionLbl: Label 'Schedule a Bifrost Playbook as an orchestrator entry using a recurring template. Write operation. Use Orchestrator.Playbook.Enqueue for a one-time run.', Comment = 'is-IS=Áætlun Bifröst-keðju sem áætlunarfærslu með endurtekningarsniðmáti. Skrifaðgerð. Notaðu Orchestrator.Playbook.Enqueue fyrir einskiptiskeyrslu.';
    begin
        exit(SelectionLbl);
    end;

    procedure GetEnvelope(var Envelope: JsonObject): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
        Forms: List of [Text];
    begin
        Forms.Add('playbook code');
        Envelope := Parts.Envelope(Forms, 'The playbook code in data.playbookCode or as subject.', true);
        exit(true);
    end;

    procedure GetTarget(var Target: JsonArray): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
    begin
        Target := Parts.PlaybookTarget();
        exit(true);
    end;

    procedure GetParameters(var Parameters: JsonArray): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Parts: Codeunit "Orch B1 Contract Parts ori";
        NotificationTypes: List of [Text];
        RetryPolicies: List of [Text];
    begin
        NotificationTypes.Add('None');
        NotificationTypes.Add('EMail');
        NotificationTypes.Add('Telegram');
        RetryPolicies.Add('Never');
        RetryPolicies.Add('ThreeTimes');
        RetryPolicies.Add('Always');
        Parameters.Add(ContractMgt.Parameter('playbookCode', 'string', false, 'Code of the playbook to schedule (Code[20]). Required unless subject carries the code.'));
        Parameters.Add(ContractMgt.Parameter('recurringTemplateCode', 'string', true, 'Code of the Job Queue Recurring Template whose days, times and interval the entry takes. Must exist.'));
        Parameters.Add(Parts.WithChoices(ContractMgt.Parameter('notificationType', 'string', false, 'How the entry notifies. Case-insensitive; any other value means None.'), NotificationTypes, 'None'));
        Parameters.Add(ContractMgt.Parameter('notificationRecipient', 'string', false, 'Where the notification goes (up to 2048 characters). Stored as sent; not checked against notificationType.'));
        Parameters.Add(ContractMgt.Parameter('jobQueueCategoryCode', 'string', false, 'Job Queue Category Code (Code[10]) of the entry.'));
        Parameters.Add(ContractMgt.Parameter('emitTelemetry', 'boolean', false, 'Whether the entry emits telemetry. Default false.'));
        Parameters.Add(Parts.WithChoices(ContractMgt.Parameter('retryPolicy', 'string', false, 'Whether a failed run is restarted: Never, ThreeTimes (until three errors since the last success) or Always. Case-insensitive; any other value means Always.'), RetryPolicies, 'Always'));
        Parameters.Add(ContractMgt.Parameter('ignoreWarnings', 'boolean', false, 'True accepts the warnings of the verification on purpose. Never waives an error. Default false: warnings refuse the schedule like errors. It does not affect warnings[] in the answer.'));
        exit(true);
    end;

    procedure GetResponse(var Response: JsonObject): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
        Fields: JsonArray;
        WarningFields: JsonArray;
    begin
        Parts.AddResponseField(Fields, 'status', 'string', 'Success.');
        Parts.AddResponseField(Fields, 'playbookCode', 'string', 'Scheduled playbook code.');
        Parts.AddResponseField(Fields, 'scheduled', 'boolean', 'Always true.');
        Parts.AddResponseField(Fields, 'orchestratorEntryId', 'string', 'SystemId of the new orchestrator entry.');
        Parts.AddResponseField(Fields, 'orchestratorEntryPkId', 'string', 'ID (primary key) of the new orchestrator entry; its Job Queue Entry gets the same ID.');
        Parts.AddResponseField(WarningFields, 'code', 'string', 'OutsideManagementJobHours.');
        Parts.AddResponseField(WarningFields, 'message', 'string', 'What it means and where to change the hours, in the language of the caller.');
        Parts.AddResponseField(WarningFields, 'startingTime', 'string', 'Starting Time of the management job, hh:mm:ss. Absent when it has none.');
        Parts.AddResponseField(WarningFields, 'endingTime', 'string', 'Ending Time of the management job, hh:mm:ss. Absent when it has none or it equals the starting time.');
        Parts.AddResponseField(Fields, 'warnings', 'array', 'Present only when the Starting Time of the template is outside the hours of the orchestrator management job. The schedule is saved.', WarningFields);
        Response := Parts.Response(Fields, 'text/json');
        exit(true);
    end;

    procedure GetErrors(var Errors: JsonArray): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Parts: Codeunit "Orch B1 Contract Parts ori";
    begin
        Parts.AddPlaybookErrors(Errors);
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::MissingParameter, 'Request must include "recurringTemplateCode".', 'data.recurringTemplateCode is missing or empty.', 'Send the code of a Recurring Template ori.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::PreconditionFailed, 'Playbook <playbookCode> is already scheduled. Remove the existing orchestrator entry first.', 'The playbook already has an orchestrator entry.', 'Open the playbook on the Playbook Card and choose Orchestrator Entry. To replace the schedule, set Blocked on that card, then delete the entry and send the call again. To keep the schedule, do nothing. nextStep has the SystemId of the entry.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::RecordNotFound, 'No recurring template has the code <recurringTemplateCode>.', 'No Recurring Template ori has that code.', 'Check the code with Data.Records.Get on table Recurring Template ori.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::PreconditionFailed, 'Recurring template <recurringTemplateCode> has no schedule.', 'The template has no weekday and no Next Run Date Formula, so nothing was scheduled.', 'Set at least one weekday or a Next Run Date Formula on the template, or send the code of a template that has a schedule.');
        Errors.Add(ContractMgt.ErrorEntry("Bifrost Error Code ori"::PreconditionFailed, 'Playbook <playbookCode> was not started: errors on enabled steps: <n>, warnings: <m>. <findings>', 'The playbook does not verify: an enabled step has an error, or a warning while ignoreWarnings is not true. The answer names the findings in findings[] and the summary lists them.', 'Call Orchestrator.Playbook.Verify with the same playbookCode, fix the findings, then call again. A warning can be accepted on purpose with ignoreWarnings true; an error cannot.'));
        Parts.AddReadDeniedError(Errors, Database::"Playbook ori", 'Playbook ori', 'Ask an administrator to assign the permission set BIFROST Orchestr ori.');
        exit(true);
    end;

    procedure GetEffect(var Effect: JsonObject): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
        Preconditions: JsonArray;
    begin
        Effect := Parts.Effect('write', 'Creates an orchestrator entry and its Job Queue schedule.', true, '', Preconditions);
        exit(true);
    end;

    procedure GetMetering(var Metering: JsonObject): Boolean
    begin
        exit(false);
    end;

    procedure GetRelated(var Related: JsonArray): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
    begin
        Parts.Related(Related, 'Orchestrator.Playbook.Enqueue', 'Use this for a one-time delayed execution.');
        Parts.Related(Related, 'Orchestrator.Playbook.Run', 'Use this to run the playbook now, inline.');
        Parts.Related(Related, 'Orchestrator.Status.Get', 'Use this to check that the orchestrator, which creates the Job Queue Entry, is running.');
        exit(true);
    end;

    procedure GetWorkflow(var Workflow: JsonObject): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Steps: JsonArray;
    begin
        Steps.Add(ContractMgt.WorkflowStep('Orchestrator.Playbook.Verify', 'Check the playbook; Schedule verifies again and refuses one that does not verify.'));
        Steps.Add(ContractMgt.WorkflowStep('Orchestrator.Playbook.Schedule', 'Put the playbook on a recurring template; keep orchestratorEntryId from the answer.'));
        Steps.Add(ContractMgt.WorkflowStep('Orchestrator.Status.Get', 'Check that the orchestrator, which creates the Job Queue Entry, is running.'));
        Workflow.Add('steps', Steps);
        exit(true);
    end;

    procedure GetExamples(var Examples: JsonArray): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
    begin
        Parts.Example(Examples, 'Schedule a playbook', '{"type":"Orchestrator.Playbook.Schedule","data":{"playbookCode":"MYPLAYBOOK","recurringTemplateCode":"WORKDAYS","notificationType":"Telegram","retryPolicy":"Never"}}', '{"status":"Success","playbookCode":"MYPLAYBOOK","scheduled":true,"orchestratorEntryId":"<systemId>","orchestratorEntryPkId":"<guid>"}');
        Parts.Example(Examples, 'Schedule a playbook at 07:30 while the management job runs from 08:00', '{"type":"Orchestrator.Playbook.Schedule","data":{"playbookCode":"MYPLAYBOOK","recurringTemplateCode":"DAILY0730"}}', '{"status":"Success","playbookCode":"MYPLAYBOOK","scheduled":true,"orchestratorEntryId":"<systemId>","orchestratorEntryPkId":"<guid>","warnings":[{"code":"OutsideManagementJobHours","message":"<text>","startingTime":"08:00:00"}]}');
        exit(true);
    end;

    procedure GetOverview(var Overview: Text): Boolean
    begin
        Overview := 'Creates a recurring orchestrator entry for a configured Bifröst Playbook from a recurring template. The playbook is verified first. The entry then runs the playbook on the template''s days, times and interval, with the chosen notification and retry policy. A playbook has at most one orchestrator entry.';
        exit(true);
    end;

    procedure GetNotes(var Notes: Text): Boolean
    begin
        Notes := 'The playbook is verified first (Orchestrator.Playbook.Verify), exactly as Orchestrator.Playbook.Run does. An enabled step with an error always refuses the call, and so does a warning unless ignoreWarnings is true; the answer is PreconditionFailed with the blocking findings in findings[]. No orchestrator entry is created. A playbook that is already scheduled and then gets an error reports ScheduledWithErrors from Verify; its scheduled runs are not stopped by it.' +
            ' The call creates only the orchestrator entry: not blocked, earliest start now, running this playbook on the template''s schedule. The Job Queue Entry is created by the orchestrator management job on its next run, so the orchestrator must be running (Orchestrator.Status.Get, Orchestrator.Status.RestartIfNeeded).' +
            ' The management job only creates a missing Job Queue Entry and restarts one that is in Error or On Hold; an entry that is Ready runs at its own time. When the management job has a Starting Time or an Ending Time and the Starting Time of the template is outside those hours, the first run, and a restart after an error, can wait until the management job runs. The schedule is saved and the answer has warnings[] with code OutsideManagementJobHours. This is not a finding of the verification: it never refuses the call, and ignoreWarnings does not affect it. A caller without the right to read Job Queue Entry gets no such warning.' +
            ' A playbook has at most one orchestrator entry; a second call is refused until the first entry is deleted. notificationRecipient is not checked: a notificationType other than None with no recipient is accepted.';
        Notes += LanguageNotesTok;
        exit(true);
    end;

    /// <summary>
    /// Returns the message direction for this message type.
    /// </summary>
    /// <returns>Inbound direction.</returns>
    procedure GetMessageDirection(): Enum "Msg Direction ori"
    begin
        exit("Msg Direction ori"::Inbound);
    end;

    /// <summary>
    /// Executes the message type.
    /// </summary>
    /// <param name="Argument">Message argument carrying the request and receiving the response.</param>
    procedure ExecuteBifrostTask(var Argument: Record "Message Argument ori")
    begin
        Argument.AssertVersion1();
        Argument.AssertIsLicensed();
        Handler.ExecuteSchedule(Argument);
    end;

    var
        Handler: Codeunit "Playbook Msg Handler ori";
    var
        LanguageNotesTok: Label ' Recurring runs have no caller language: every step uses the language of the Job Queue background session. This also applies to legacy queued jobs without a stored language; Bifrost Setup does not override that session language.', Locked = true;
}
