/// <summary>
/// Implements the Orchestrator.Playbook.Run message type: executes a Bifrost Playbook immediately and
/// returns the execution result.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

codeunit 10035562 "Playbook Run Msg ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori"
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
        DescriptionLbl: Label 'Execute a Bifrost Playbook immediately and return results.', Comment = 'is-IS=Keyra Bifröst keðju strax og skila niðurstöðum.';
    begin
        exit(DescriptionLbl);
    end;

    procedure GetKeywords(): Text
    var
        KeywordsLbl: Label 'run playbook, execute playbook, playbook now, run workflow, execute workflow', Comment = 'is-IS=keyra keðju, framkvæma keðju, keðja núna, keyra verkflæði, framkvæma verkflæði';
    begin
        exit(KeywordsLbl);
    end;

    procedure GetSelectionDescription(): Text
    var
        SelectionLbl: Label 'Execute a Bifrost Playbook immediately and return its results. Writes. Use Orchestrator.Playbook.Enqueue for background execution.', Comment = 'is-IS=Keyrðu Bifröst-keðju strax og skilaðu niðurstöðum. Skrifar. Notaðu Orchestrator.Playbook.Enqueue fyrir bakgrunnsvinnslu.';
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
        CountParts: Codeunit "Orch B1 Contract Parts ori";
    begin
        Parameters.Add(ContractMgt.Parameter('playbookCode', 'string', false, 'Code of the playbook to execute (Code[20]). Required unless subject carries the code.'));
        Parameters.Add(ContractMgt.Parameter('initialRequest', 'object', false, 'JSON payload stored in the workspace at _initial for the steps to reference as @_initial.<key>. When it is left out, the playbook''s own initial request template is used.'));
        Parameters.Add(ContractMgt.Parameter('ignoreWarnings', 'boolean', false, 'True accepts the warnings of the verification on purpose, for example an ungated per-item write you really want. Never waives an error. Default false: warnings refuse the run like errors.'));
        Parameters.Add(CountParts.IgnoredExpectedCountParameter());
        exit(true);
    end;

    procedure GetResponse(var Response: JsonObject): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
        Fields: JsonArray;
    begin
        Parts.AddResponseField(Fields, 'status', 'string', 'Success, also when a step failed. Error when a deadlock, a lock timeout or a change by another user stopped the run outside a step.');
        Parts.AddResponseField(Fields, 'error', 'string', 'When status is Error: the text of the lock error. When authoredStop is true: exactly the error text of the Stop with error step, with its references filled in (status is then Success). When playbookStatus is Failed for another reason: the error text of the run, which names the first failed step (status is then Success).');
        Parts.AddResponseField(Fields, 'failedStepNo', 'integer', 'Only when playbookStatus is Failed without authoredStop: the number of the first step that failed the run.');
        Parts.AddResponseField(Fields, 'errorCode', 'string', 'RecordLocked, only when the step named by failedStepNo failed on a deadlock or a lock timeout. Left out for every other answer. The step is never run again automatically.');
        Parts.AddResponseField(Fields, 'nextStep', 'string', 'Only with errorCode, in the language of the call: either that the whole run can be started again, or that part of the run may be done, naming the first step that did not complete.');
        Parts.AddResponseField(Fields, 'authoredStop', 'boolean', 'True only when a Stop with error step ended the run (also a stop in a called playbook that nothing handled). Left out for a technical failure.');
        Parts.AddResponseField(Fields, 'instanceId', 'string', 'ID of the playbook instance of this run (table Bifrost Playbook Instance); filter the Bifrost Playbook Step Log on it. With status Error it is null only when the instance itself could not be saved.');
        Parts.AddResponseField(Fields, 'playbookCode', 'string', 'Executed playbook code.');
        Parts.AddResponseField(Fields, 'playbookStatus', 'string', 'Status of the instance as the enum name: Completed, Failed, Cancelled (stopped by a person) or Waiting. Waiting is not a final result: a step tries again later and the job queue continues the run; read the final status from the instance. With status Error it is the stored status (Failed, or Running when the instance could not be closed) and is left out when no instance was saved.');
        Parts.AddResponseField(Fields, 'anyStepExecuted', 'boolean', 'Only when status is Error: true when a step was dispatched, also when it failed or was rolled back. It does not promise saved changes. stepsExecuted, stepsFailed and itemsProcessed are not in this answer.');
        Parts.AddResponseField(Fields, 'stepsExecuted', 'integer', 'Number of executed steps.');
        Parts.AddResponseField(Fields, 'stepsFailed', 'integer', 'Number of failed steps.');
        Parts.AddResponseField(Fields, 'itemsProcessed', 'integer', 'forEach iterations summed over every step, not distinct items.');
        Parts.AddResponseField(Fields, 'attempt', 'integer', 'Only when playbookStatus is Waiting: the attempts made so far of the step that tries again.');
        Parts.AddResponseField(Fields, 'nextAttemptAt', 'string', 'Only when playbookStatus is Waiting: the earliest time of the next attempt (UTC date and time).');
        Response := Parts.Response(Fields, 'text/json');
        exit(true);
    end;

    procedure GetErrors(var Errors: JsonArray): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Parts: Codeunit "Orch B1 Contract Parts ori";
    begin
        Parts.AddPlaybookErrors(Errors);
        Parts.AddContractError(Errors, 'Step <stepNo> not found in playbook <playbookCode>.', 'A Next Step No. of a step that ran points to a step that does not exist.', 'Fix the step chain of the playbook.');
        Parts.AddContractError(Errors, '<lock error text>, answered with status Error, instanceId, playbookCode, playbookStatus and anyStepExecuted.', 'A deadlock, a lock timeout or a change by another user stopped the run outside a step. No step is run again automatically. A lock error inside a step is a failed step instead.', 'Read the Bifrost Playbook Step Log for instanceId to see what was saved, then decide whether running the playbook again is safe.');
        Errors.Add(ContractMgt.ErrorEntry("Bifrost Error Code ori"::PreconditionFailed, 'Playbook <playbookCode> was not started: errors on enabled steps: <n>, warnings: <m>. <findings>', 'The playbook does not verify: an enabled step has an error, or a warning while ignoreWarnings is not true. The answer names the findings in findings[] and the summary lists them.', 'Call Orchestrator.Playbook.Verify with the same playbookCode, fix the findings, then call again. A warning can be accepted on purpose with ignoreWarnings true; an error cannot.'));
        Errors.Add(ContractMgt.ErrorEntry("Bifrost Error Code ori"::PreconditionFailed, 'Playbook <playbookCode> has a step that tries again, and you cannot create a job queue entry. Nothing was run.', 'A step has Retry Until Done and the caller lacks permission for job queue entries or scheduled tasks. The same code answers a playbook with such a step that is run inside another playbook.', 'Get the permission, or start the playbook with Orchestrator.Playbook.Enqueue instead of from a step.'));
        Parts.AddReadDeniedError(Errors, Database::"Playbook ori", 'Playbook ori', 'Ask an administrator to assign the permission set BIFROST Orchestr ori.');
        exit(true);
    end;

    procedure GetEffect(var Effect: JsonObject): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
    begin
        Effect := Parts.CommittingEffect('Runs the playbook and writes its instance and step log. The playbook runner commits before every step, so the writes of the steps that ran stay when a later step fails.', false);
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
        Parts.Related(Related, 'Orchestrator.Playbook.Enqueue', 'Use this for a background run that should not depend on the caller session.');
        exit(true);
    end;

    procedure GetWorkflow(var Workflow: JsonObject): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Steps: JsonArray;
    begin
        Steps.Add(ContractMgt.WorkflowStep('Orchestrator.Playbook.Verify', 'Check the playbook; a finding with severity error, or a warning without ignoreWarnings, stops the run.'));
        Steps.Add(ContractMgt.WorkflowStep('Orchestrator.Playbook.Run', 'Execute the playbook steps in the configured order.'));
        Workflow.Add('steps', Steps);
        Workflow.Add('text', 'Run verifies again and refuses a playbook that does not verify, so the Verify step is for reading the findings before the call. A failed step does not fail the call: check playbookStatus and stepsFailed in the answer.');
        exit(true);
    end;

    procedure GetExamples(var Examples: JsonArray): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
    begin
        Parts.Example(Examples, 'Run a playbook', '{"type":"Orchestrator.Playbook.Run","data":{"playbookCode":"MYPLAYBOOK","initialRequest":{"invoiceNo":"103002"}}}', '{"status":"Success","instanceId":"<guid>","playbookCode":"MYPLAYBOOK","playbookStatus":"Completed","stepsExecuted":3,"stepsFailed":0,"itemsProcessed":10}');
        Parts.Example(Examples, 'Run a playbook named by subject', '{"type":"Orchestrator.Playbook.Run","subject":"MYPLAYBOOK"}', '{"status":"Success","instanceId":"<guid>","playbookCode":"MYPLAYBOOK","playbookStatus":"Failed","stepsExecuted":2,"stepsFailed":1,"itemsProcessed":0}');
        exit(true);
    end;

    procedure GetOverview(var Overview: Text): Boolean
    begin
        Overview := 'Runs a configured Bifröst Playbook inline, step by step, in the calling session and returns the counters of its completed instance: status, steps executed and failed, and forEach iterations. The playbook is verified first and refused when it does not verify. Use Orchestrator.Playbook.Enqueue for a run that must not depend on the caller session. Writes: the runner commits before every step.';
        exit(true);
    end;

    procedure GetNotes(var Notes: Text): Boolean
    begin
        Notes := 'The playbook is verified first (Orchestrator.Playbook.Verify). An enabled step with an error always refuses the call, and so does a warning unless ignoreWarnings is true; the answer is PreconditionFailed with the blocking findings in findings[]. Nothing runs and no instance is written.' +
            ' Each step runs in-process through the dispatcher and has no request timeout of its own. A timeout belongs to an external caller of Orchestrator.Playbook.Run: the answer is written only when the whole playbook finishes. External callers must use Orchestrator.Playbook.Enqueue for long playbooks and read the step log to follow progress. Enqueue, a schedule and Run Now in the BC client have no client timeout; a Job Queue Entry''s Job Timeout is the only outer bound for a background run.' +
            ' A failing step does not fail the call: the answer is Success with playbookStatus Failed, stepsFailed above 0, failedStepNo and error. Read the Bifrost Playbook Step Log filtered on instanceId for all step errors.' +
            ' A Stop with error step ends the run at once: the answer is Success with playbookStatus Failed, authoredStop true and error holding exactly the author''s text; do not retry it as a technical failure. Orchestrator.Playbook.Enqueue, a schedule and Run Now do not raise for it. A step that runs this playbook fails with the same text and follows its failure path. Earlier steps are not undone.' +
            ' itemsProcessed counts forEach iterations summed over every step, not distinct items. Do not present it to a user as a record count.' +
            ' A deadlock, a lock timeout or a change by another user outside a step is answered with status Error and the instance; check anyStepExecuted and the step log before running again.' +
            ' A playbook without steps completes at once with every counter 0.' +
            ' The internal executor refuses Omit Commit for irreversible, missing or unknown effect contracts and for types that commit when they run: those whose effect contract says commits true (for example a send to an authority) and the Orchestrator types that do so. Only posting types declare irreversible, and committing or external-write types declare write. Only explicit read and write types that do not commit are allowed. This runner still commits each step independently and does not expose a roll-back-together signal.';
        Notes += LockNotesTok;
        Notes += LanguageNotesTok;
        Notes += RetryNotesTok;
        Notes += CalledPlaybookNotesTok;
        Notes += ConfirmationNotesTok;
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
        Handler.ExecuteRun(Argument);
    end;

    var
        Handler: Codeunit "Playbook Msg Handler ori";
    var
        LockNotesTok: Label ' A step that fails on a deadlock or a lock timeout adds errorCode RecordLocked and nextStep. nextStep says that the whole run can be started again only when nothing from the run was saved and no step that ran reaches outside Business Central. Inside are: Transform steps, Help.Tables.Get, Help.Fields.Get, Help.MessageTypes.Get, Help.Implementation.Get, Help.Permissions.Get, Help.NextLineNo.Get, Help.TableRelations.Get, Help.WhoAmI.Get, Help.PageUrl.Get, Help.Bifrost.Get, Help.Namespaces.Get, Help.Orchestrator.Get, Data.Records.Get, Data.Records.Set, Orchestrator.CopyMapping.Preview, Orchestrator.CopyMapping.Run, Orchestrator.CopyRun.Get, Orchestrator.Playbook.Verify, and DataExchange.Import.Run without storageCode, path and process true; every other type gets the careful text, also other Help types such as Help.Apps.Get, which can call an outside service. A step saved nothing when it only reads, when its commit group was rolled back, or when a single Data.Records.Set or atomic Copy Run answered the lock itself. The list judges the message type, not code that other extensions attach to table triggers. A step with Retry Until Done, a called playbook and a lock that the platform raised in a single writing step get the careful text.', Locked = true;
        LanguageNotesTok: Label ' Each step uses the caller language (lcid), including grouped steps.', Locked = true;
        CalledPlaybookNotesTok: Label ' A playbook step can run another playbook with this message type. The called playbook has its own workspace: the calling playbook keeps its own values after every call, whatever the outcome, and reads the result of the called playbook from the response of its step, for example with Result Log Paths playbookStatus>called. The step results of the called playbook are in the step log of its instanceId. When the called playbook ends Failed without a Stop with error step, the execution result and the Success conditions of the calling step determine its status and path. If the step is not already Failed, the failure of the called playbook marks the calling run Failed and its error names the calling step with the error of the called run, unless the step has Exclude From Run Status.', Locked = true;
        RetryNotesTok: Label ' A step with Retry Until Done that is not done yet ends the call: the answer has playbookStatus Waiting, attempt and nextAttemptAt, and the job queue continues the run as the same user and language. Waiting is not a final result; read Status of the Bifrost Playbook Instance with instanceId. Calling Run again starts a second run.', Locked = true;
    var
        ConfirmationNotesTok: Label ' A Wait for Confirmation step returns playbookStatus Waiting for Confirmation and instanceId without an error. Inspect Orchestrator.Playbook.GetRun and answer with Orchestrator.Playbook.Resume as the starter. Named files move to the run until answered; an MCP blob reference is not kept alive.', Locked = true;
}
