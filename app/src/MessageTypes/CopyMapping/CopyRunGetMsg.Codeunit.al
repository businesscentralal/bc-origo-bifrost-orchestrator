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
        Parts.AddResponseField(Children, 'runStatus', 'string', 'Running, Completed, Stopped or Failed.');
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
        Parts.AddResponseField(Fields, 'runs', 'array', 'The runs.', Children);
        Response := Parts.Response(Fields, 'text/json');
        exit(true);
    end;

    procedure GetErrors(var Errors: JsonArray): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
    begin
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::RecordNotFound, 'The copy mapping or run was not found.', 'The run or mapping does not exist or belongs to another user; the answer is the same.', 'Send a runId or code of your own.');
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
        Steps.Add(ContractMgt.WorkflowStep('Orchestrator.CopyRun.Get', 'Follow the run by runId.'));
        Workflow.Add('steps', Steps);
        exit(true);
    end;

    procedure GetExamples(var Examples: JsonArray): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
    begin
        Parts.Example(Examples, 'Last runs', '{"type":"Orchestrator.CopyRun.Get","data":{"code":"LEGACY1","last":1}}', '{"status":"Success","runs":[{"runId":"<guid>","runStatus":"Completed","atomic":false,"trialMilliseconds":0,"writeMilliseconds":0,"batches":40,"inserted":20000,"modified":0,"skipped":0,"failed":0,"issueCode":"None","checkpoint":true,"issues":[]}]}');
        exit(true);
    end;

    procedure GetOverview(var Overview: Text): Boolean
    begin
        Overview := 'Reads copy runs you own: by runId, or the last N runs of a mapping by code. Returns status, counts, aggregate issues, batches as progress, duration, whether the run was atomic, the trial and write times in milliseconds, and whether a checkpoint exists. A run that is not yours is answered as not found.';
        exit(true);
    end;

    procedure GetNotes(var Notes: Text): Boolean
    var
        NotesLbl: Label 'Ownership is the user who last saved the run (SystemModifiedBy); no admin exception. issues hold codes, field names and counts; Data Exchange issues also hold bounded line samples and column names. CopyRun.Get also works under Omit Commit, and so does an atomic Run as a Commit After Step group member; Preview, Enqueue and a non-atomic Run answer OpenTransaction there.', Comment = 'is-IS=Eigandi er notandinn sem síðast vistaði keyrsluna (SystemModifiedBy); engin undanþága fyrir stjórnendur. issues innihalda kóða, reitarheiti og fjölda; villur í gagnaskiptum innihalda einnig takmörkuð línudæmi og dálkaheiti. CopyRun.Get virkar líka með Omit Commit, og heildarkeyrsla með Run sem hluti af Commit After Step hóp; Preview, Enqueue og Run með atomic:false svara þar OpenTransaction.';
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
