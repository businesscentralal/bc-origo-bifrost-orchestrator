/// <summary>
/// Implements the Orchestrator.CopyRun.Get message type (#285): reads copy runs by runId or the last runs of a mapping.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

codeunit 10035487 "Copy Run Get Msg ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori"
{
    Access = Internal;

    procedure IsEnabled(): Boolean
    begin
        exit(true);
    end;

    procedure GetFilterTableNo(): Integer
    begin
        exit(0);
    end;

    procedure GetDescription(): Text[250]
    var
        DescriptionLbl: Label 'Read a copy run by runId or the last runs of a mapping: status, counts, issues.', Comment = 'is-IS=Lesa afritunarkeyrslu eftir runId eða síðustu keyrslur vörpunar: stöðu, fjölda, villur.';
    begin
        exit(DescriptionLbl);
    end;

    procedure GetKeywords(): Text
    var
        KeywordsLbl: Label 'copy run, copy progress, take over legacy data, copy status', Comment = 'is-IS=afritunarkeyrsla, framvinda afritunar, staða afritunar, afritunarsaga';
    begin
        exit(KeywordsLbl);
    end;

    procedure GetSelectionDescription(): Text
    var
        SelectionLbl: Label 'Read a copy run you own by runId, or the last N runs of a mapping you own: status, counts, issues, progress and duration. Read-only.', Comment = 'is-IS=Lestu afritunarkeyrslu sem þú átt eftir runId, eða síðustu N keyrslur vörpunar sem þú átt: stöðu, fjölda, villur, framvindu og tímalengd. Lesaðgerð.';
    begin
        exit(SelectionLbl);
    end;

    procedure GetEnvelope(var Envelope: JsonObject): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
    begin
        Envelope := Parts.NoSubjectEnvelope(true, 'text/json');
        exit(true);
    end;

    procedure GetTarget(var Target: JsonArray): Boolean
    begin
        exit(false);
    end;

    procedure GetParameters(var Parameters: JsonArray): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
    begin
        Parameters.Add(ContractMgt.Parameter('runId', 'string', false, 'Run ID as a GUID. Send runId or code.'));
        Parameters.Add(ContractMgt.Parameter('code', 'string', false, 'Code of your own mapping; returns its last runs.'));
        Parameters.Add(ContractMgt.Parameter('last', 'integer', false, 'Number of runs to return for code, 1 to 50, default 5.'));
        Parameters.Add(ContractMgt.Parameter('id', 'string', false, 'Mapping ID as a GUID, instead of code.'));
        Parameters.Add(ContractMgt.Parameter('jobQueueEntryId', 'string', false, 'Job Queue Entry ID from Orchestrator.CopyMapping.Enqueue. Send it alone, not with runId, code, id or last. Answers Queued until the job starts, then the run.'));
        Parameters.Add(ContractMgt.Parameter('waitSeconds', 'integer', false, 'With jobQueueEntryId or runId only: wait up to this many seconds (0 to 60, default 0), re-reading every 2 seconds, until the run is Completed, Failed or Stopped. Read-only; no wait inside an open write transaction.'));
        Parameters.Add(ContractMgt.Parameter('maxWaitMinutes', 'integer', false, 'With jobQueueEntryId or runId only: polling limit in minutes from the Job Queue Entry creation time (1 to 1440, default 60). After it, timedOut is true.'));
        exit(true);
    end;

    procedure GetResponse(var Response: JsonObject): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
        Fields: JsonArray;
        Children: JsonArray;
        IssuesDescriptionLbl: Label 'Issue codes, field names and count; Data Exchange sources also include sourceColumn when known and up to 20 sampleLines.', Comment = 'is-IS=Villukóðar, reitarheiti og fjöldi; gagnaskipti innihalda einnig sourceColumn þegar dálkur er þekktur og allt að 20 sampleLines.';
    begin
        Parts.AddResponseField(Fields, 'status', 'string', 'Success.');
        Parts.AddResponseField(Children, 'runId', 'string', 'Run ID.');
        Parts.AddResponseField(Children, 'runStatus', 'string', 'Running, Completed, Stopped or Failed. A run whose session has ended is answered as Stopped.');
        Parts.AddResponseField(Children, 'options', 'object', 'Effective atomic, validation, insertTrigger and modifyTrigger switches.');
        Parts.AddResponseField(Children, 'sourceTableId', 'integer', 'Source table captured when the run began; 0 for older runs without a captured table.');
        Parts.AddResponseField(Children, 'destinationTableId', 'integer', 'Destination table captured when the run began; 0 for older runs without a captured table.');
        Parts.AddResponseField(Children, 'version', 'integer', 'Mapping version the run started with.');
        Parts.AddResponseField(Children, 'dataExchEntryNo', 'integer', 'Data Exch. entry the run read (Data Exchange Line mappings only; absent for a table source).');
        Parts.AddResponseField(Children, 'startedAt', 'string', 'Start time (UTC, ISO 8601).');
        Parts.AddResponseField(Children, 'finishedAt', 'string', 'Finish time; absent while running.');
        Parts.AddResponseField(Children, 'durationSeconds', 'integer', 'Duration so far or total.');
        Parts.AddResponseField(Children, 'atomic', 'boolean', 'Effective atomicity of this run. Data Exchange runs are always atomic.');
        Parts.AddResponseField(Children, 'trialMilliseconds', 'integer', 'Milliseconds spent on the trial pass. Zero when the run did not trial.');
        Parts.AddResponseField(Children, 'writeMilliseconds', 'integer', 'Milliseconds spent on the write pass. Zero until the write finishes.');
        Parts.AddResponseField(Children, 'batches', 'integer', 'Committed batches (progress).');
        Parts.AddResponseField(Children, 'inserted', 'integer', 'Rows inserted.');
        Parts.AddResponseField(Children, 'modified', 'integer', 'Rows modified.');
        Parts.AddResponseField(Children, 'skipped', 'integer', 'Rows skipped.');
        Parts.AddResponseField(Children, 'failed', 'integer', 'Rows failed.');
        Parts.AddResponseField(Children, 'issueCode', 'string', 'Run level aggregate code; None when clean.');
        Parts.AddResponseField(Children, 'checkpoint', 'boolean', 'Whether a checkpoint exists to resume from.');
        Parts.AddResponseField(Children, 'issues', 'array', IssuesDescriptionLbl);
        Parts.AddResponseField(Children, 'jobQueueEntryId', 'string', 'Job Queue Entry that ran the copy; absent for a foreground run.');
        Parts.AddResponseField(Children, 'nextStep', 'string', 'When the session of the run has ended, or a lock ended the run or the job (RecordLocked): resume with the run ID for a run in batches, or a new run when nothing was saved or the mapping changed.');
        Parts.AddResponseField(Fields, 'runs', 'array', 'The runs.', Children);
        Parts.AddResponseField(Fields, 'runStatus', 'string', 'With jobQueueEntryId or waitSeconds: Queued, Running, Completed, Stopped or Failed of the one run.');
        Parts.AddResponseField(Fields, 'terminal', 'boolean', 'With jobQueueEntryId or waitSeconds: true when runStatus is Completed, Failed or Stopped.');
        Parts.AddResponseField(Fields, 'timedOut', 'boolean', 'With jobQueueEntryId or waitSeconds: true when the run is not terminal and maxWaitMinutes has passed. runStatus stays truthful (Queued or Running).');
        Parts.AddResponseField(Fields, 'stopPolling', 'boolean', 'terminal or timedOut: the condition for a playbook poll step.');
        Parts.AddResponseField(Fields, 'waitDeadline', 'string', 'End of maxWaitMinutes (UTC, ISO 8601).');
        Response := Parts.Response(Fields, 'text/json');
        exit(true);
    end;

    procedure GetErrors(var Errors: JsonArray): Boolean
    var
        CopyCommon: Codeunit "Copy Msg Common ori";
        Parts: Codeunit "Orch B1 Contract Parts ori";
        FormatErrorLbl: Label 'last, waitSeconds or maxWaitMinutes: not a whole number.', Locked = true;
        FormatCauseLbl: Label 'The parameter was sent as a fractional number such as 1.5, a text, true or false, an object or an array.', Locked = true;
        FormatFixLbl: Label 'Send last, waitSeconds or maxWaitMinutes as a JSON whole number, or leave the key out.', Locked = true;
    begin
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::InvalidParameterFormat, FormatErrorLbl, FormatCauseLbl, FormatFixLbl);
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::InvalidParameter, 'jobQueueEntryId combined with runId, code, id or last; waitSeconds or maxWaitMinutes without jobQueueEntryId or runId; or a value out of range.', 'The request mixes lookups or a wait value is out of range.', 'Send jobQueueEntryId alone (with waitSeconds 0 to 60 and maxWaitMinutes 1 to 1440), or runId, or code with last.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::RecordNotFound, 'The copy mapping or run was not found.', 'The run or mapping does not exist or belongs to another user; the answer is the same.', 'Send a runId or code of your own.');
        CopyCommon.AddLookupErrors(Errors);
        Parts.AddReadDeniedError(Errors, Database::"Copy Table Run ori", 'Copy Table Run ori', 'Ask an administrator to assign the permission set BIFROST CopyExec ori.');
        exit(true);
    end;

    procedure GetEffect(var Effect: JsonObject): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
        Preconditions: JsonArray;
    begin
        Effect := Parts.Effect('read', 'Reads runs and their aggregate issues; writes nothing.', true, '', Preconditions);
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
        Parts.Related(Related, 'Orchestrator.CopyMapping.Run', 'Use this to start the foreground copy this reads.');
        Parts.Related(Related, 'Orchestrator.CopyMapping.Enqueue', 'Use this only above 5000 source rows for an open mapping while setup mode is off. A call through the dispatcher (a playbook step or MCP) is not capped at 5000 rows; an outer timeout still applies. Restricted mappings and setup-mode sessions are refused, so slice those into foreground Runs.');
        exit(true);
    end;

    procedure GetWorkflow(var Workflow: JsonObject): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Steps: JsonArray;
    begin
        Steps.Add(ContractMgt.WorkflowStep('Data.Records.Set', 'Author the mapping header and its Copy Field Rule rows.'));
        Steps.Add(ContractMgt.WorkflowStep('Orchestrator.CopyMapping.Preview', 'Read counts, issues and the version without writing.'));
        Steps.Add(ContractMgt.WorkflowStep('Orchestrator.CopyMapping.Run', 'Copy in the foreground, confirming expectedCount and version: up to 5000 source rows per run unless the call comes through the dispatcher (a playbook step or MCP); an outer timeout still applies; restricted mappings need setup mode; slice larger copies by source filter.'));
        Steps.Add(ContractMgt.WorkflowStep('Orchestrator.CopyMapping.Enqueue', 'Optional above 5000 source rows for an open mapping while setup mode is off: queue the copy with the same expectedCount and version. A call through the dispatcher (a playbook step or MCP) is not capped at 5000 rows; an outer timeout still applies. Restricted mappings and setup-mode sessions are refused; slice them into foreground Runs.'));
        Steps.Add(ContractMgt.WorkflowStep('Orchestrator.CopyRun.Get', 'Follow the run by runId, or a queued job by jobQueueEntryId with waitSeconds until stopPolling is true.'));
        Workflow.Add('steps', Steps);
        exit(true);
    end;

    procedure GetExamples(var Examples: JsonArray): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
    begin
        Parts.Example(Examples, 'Last runs', '{"type":"Orchestrator.CopyRun.Get","data":{"code":"LEGACY1","last":1}}', '{"status":"Success","runs":[{"runId":"<guid>","runStatus":"Completed","atomic":false,"trialMilliseconds":0,"writeMilliseconds":0,"batches":40,"inserted":20000,"modified":0,"skipped":0,"failed":0,"issueCode":"None","checkpoint":true,"issues":[]}]}');
        Parts.Example(Examples, 'Poll a queued job', '{"type":"Orchestrator.CopyRun.Get","data":{"jobQueueEntryId":"<guid>","waitSeconds":30}}', '{"status":"Success","runs":[{"jobQueueEntryId":"<guid>","runStatus":"Queued","issueCode":"None","issues":[]}],"runStatus":"Queued","terminal":false,"timedOut":false,"stopPolling":false,"waitDeadline":"<utc>"}');
        Parts.Example(Examples, 'Job refused at start', '{"type":"Orchestrator.CopyRun.Get","data":{"jobQueueEntryId":"<guid>"}}', '{"status":"Success","runs":[{"jobQueueEntryId":"<guid>","runStatus":"Failed","issueCode":"AtomicLimit","issues":[{"code":"AtomicLimit","count":1}]}],"runStatus":"Failed","terminal":true,"timedOut":false,"stopPolling":true,"waitDeadline":"<utc>"}');
        exit(true);
    end;

    procedure GetOverview(var Overview: Text): Boolean
    begin
        Overview := 'Reads copy runs you own: by runId, by the jobQueueEntryId that Enqueue returned, or the last N runs of a mapping by code. A queued job without a run row answers Queued; a job refused before the copy began answers Failed with the issue code from its ORI-COPY code, never the error text. waitSeconds makes one call wait for the end (0 to 60 seconds), and terminal, timedOut and stopPolling let a playbook poll. Returns status, counts, aggregate issues, batches as progress, duration, whether the run was atomic, the trial and write times in milliseconds, and whether a checkpoint exists. A run whose session has ended, for example after a service restart, answers Stopped with stopPolling true and a nextStep. A run that is not yours is answered as not found.';
        exit(true);
    end;

    procedure GetNotes(var Notes: Text): Boolean
    var
        NotesLbl: Label 'Ownership is the user who last saved the run (SystemModifiedBy); no admin exception. issues hold codes, field names and counts; Data Exchange issues also hold bounded line samples and column names. CopyRun.Get also works under Omit Commit, and so does an atomic Run as a Commit After Step group member; Preview, Enqueue and a non-atomic Run answer OpenTransaction there. Playbook wait: Enqueue step with Commit After Step on (otherwise the job is not visible to the Job Queue), then a Check step CopyRun.Get with jobQueueEntryId and waitSeconds whose condition is stopPolling = true and whose failure path returns to the same step, then branch on runStatus. maxWaitMinutes (default 60) bounds the loop. Execution mode is not prescribed: an inline Run of the playbook is still bounded by the caller timeout, so long imports enqueue or schedule the playbook.', Comment = 'is-IS=Eigandi er notandinn sem síðast vistaði keyrsluna (SystemModifiedBy); engin undanþága fyrir stjórnendur. issues innihalda kóða, reitarheiti og fjölda; villur í gagnaskiptum innihalda einnig takmörkuð línudæmi og dálkaheiti. CopyRun.Get virkar líka með Omit Commit, og heildarkeyrsla með Run sem hluti af Commit After Step hóp; Preview, Enqueue og Run með atomic:false svara þar OpenTransaction. Bið í verkferli: Enqueue-skref með Commit After Step á (annars sér verkröðin ekki verkið), síðan Check-skref CopyRun.Get með jobQueueEntryId og waitSeconds þar sem skilyrðið er stopPolling = true og villuleiðin vísar á sama skref, síðan grein eftir runStatus. maxWaitMinutes (sjálfgefið 60) takmarkar lykkjuna. Keyrsluháttur er ekki fyrirskipaður: bein keyrsla verkferils takmarkast áfram af tímamörkum kallanda, svo stórir innflutningar setja verkferilinn í verkröð eða á áætlun.';
    begin
        Notes := NotesLbl + CommonNotes();
        exit(true);
    end;

    local procedure CommonNotes(): Text
    begin
        exit(' Zero exposure: a response holds counts, codes and field names only, never a source or target value, key or SystemId. Strict isolation: only the user who last saved a mapping (SystemModifiedBy) can use it or see its runs; another user, SUPER included, gets the same NotFound as for a missing mapping. Protected tables and BC permissions are re-checked on every call, also in Setup Mode.');
    end;

    procedure GetMessageDirection(): Enum "Msg Direction ori"
    begin
        exit("Msg Direction ori"::Outbound);
    end;

    procedure ExecuteBifrostTask(var Argument: Record "Message Argument ori")
    begin
        Argument.AssertVersion1();
        Argument.AssertIsLicensed();
        Handler.ExecuteRunGet(Argument);
    end;

    var
        Handler: Codeunit "Copy Msg Handler ori";
}
