/// <summary>
/// Implements the Orchestrator.CopyMapping.Enqueue message type (#285): enqueues a Copy Table Mapping as a Job Queue job running as the caller.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

codeunit 10035486 "Copy Enqueue Msg ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori"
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
        DescriptionLbl: Label 'Enqueue a copy mapping as a job queue job that runs as you.', Comment = 'is-IS=Setja afritunarvörpun í vinnsluröð sem keyrir sem þú.';
    begin
        exit(DescriptionLbl);
    end;

    procedure GetKeywords(): Text
    var
        KeywordsLbl: Label 'copy mapping enqueue, take over legacy data, copy table, job queue copy', Comment = 'is-IS=setja afritun í röð, taka yfir eldri gögn, afrita töflu, afritun í vinnsluröð';
    begin
        exit(KeywordsLbl);
    end;

    procedure GetSelectionDescription(): Text
    var
        SelectionLbl: Label 'Start a Copy Table Mapping you own as a Job Queue job running as you, after Preview. Requires expectedCount and version. Refuses a Blocked mapping.', Comment = 'is-IS=Ræstu afritunarvörpun sem þú átt sem verk í vinnsluröð sem keyrir sem þú, eftir forskoðun. Krefst expectedCount og version. Hafnar lokaðri vörpun.';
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
        SourceFilterLbl: Label 'Required for a mapping with the source kind Data Exchange Line, refused for a table source: exactly {"dataExchEntryNo": n}, n a JSON integer 1 to 2147483647, the entry number of your own imported Data Exch. entry of the mapping''s definition. Only that entry''s lines are read; no other key is supported.', Comment = 'is-IS=Nauðsynlegt þegar upprunategund vörpunar er Data Exchange Line; óheimilt fyrir töfluuppruna: nákvæmlega {"dataExchEntryNo": n}, þar sem n er JSON-heiltala frá 1 til 2147483647 og númer eigin innflutningsfærslu í Data Exch. með skilgreiningu vörpunarinnar. Aðeins línur þeirrar færslu eru lesnar; aðrir lyklar eru ekki studdir.';
        ScopedVersionLbl: Label 'Mapping version, as returned by Orchestrator.CopyMapping.Preview. For a Data Exchange Line mapping the value also covers the entry: send it unchanged from the Preview with the same sourceFilter.', Comment = 'is-IS=Útgáfa vörpunar sem Orchestrator.CopyMapping.Preview skilar. Fyrir Data Exchange Line nær gildið einnig yfir færsluna: sendu það óbreytt úr Preview með sama sourceFilter.';
    begin
        Parameters.Add(ContractMgt.Parameter('code', 'string', false, 'Code of your own copy mapping (Code[20]). Send code or id.'));
        Parameters.Add(ContractMgt.Parameter('atomic', 'boolean', false, 'Override the mapping atomicity for this operation; Data Exchange always remains atomic.'));
        Parameters.Add(ContractMgt.Parameter('sourceFilter', 'object', false, SourceFilterLbl));
        Parameters.Add(ContractMgt.Parameter('id', 'string', false, 'Mapping ID as a GUID, instead of code.'));
        Parameters.Add(ContractMgt.Parameter('expectedCount', 'integer', true, 'Source rows in scope, as returned by Orchestrator.CopyMapping.Preview.'));
        Parameters.Add(ContractMgt.Parameter('version', 'integer', true, ScopedVersionLbl));
        exit(true);
    end;

    procedure GetResponse(var Response: JsonObject): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
        Fields: JsonArray;
    begin
        Parts.AddResponseField(Fields, 'atomic', 'boolean', 'Effective atomicity for this operation.');
        Parts.AddResponseField(Fields, 'status', 'string', 'Success.');
        Parts.AddResponseField(Fields, 'code', 'string', 'Mapping code.');
        Parts.AddResponseField(Fields, 'jobQueueEntryId', 'string', 'ID of the Job Queue Entry that runs the copy as the caller.');
        Parts.AddResponseField(Fields, 'options', 'object', 'Effective atomic, validation, insertTrigger and modifyTrigger switches.');
        Parts.AddResponseField(Fields, 'version', 'integer', 'The confirmed version the job carries.');
        Parts.AddResponseField(Fields, 'nextStep', 'string', 'What to call next.');
        Response := Parts.Response(Fields, 'text/json');
        exit(true);
    end;

    procedure GetErrors(var Errors: JsonArray): Boolean
    var
        CopyCommon: Codeunit "Copy Msg Common ori";
        Parts: Codeunit "Orch B1 Contract Parts ori";
        PreconditionFailedLbl: Label 'Blocked / VersionChanged / OpenTransaction / NoFieldRules / Policy / ClassificationDowngrade: nothing was enqueued.', Comment = 'is-IS=Blocked / VersionChanged / OpenTransaction / NoFieldRules / Policy / ClassificationDowngrade: ekkert var sett í verkröð.';
        PreconditionFailedCauseLbl: Label 'The mapping is Blocked, changed after Preview, has no rules, is refused by permissions or protection, copies a sensitive field into an open field, or the call is inside an open transaction (Omit Commit).', Comment = 'is-IS=Vörpunin er lokuð, breyttist eftir Preview, hefur engar reglur, heimildir eða vernd hafna henni, hún afritar viðkvæman reit í opinn reit, eða kallið er innan opinnar færslu (Omit Commit).';
        PreconditionFailedFixLbl: Label 'Preview again and send the new version and expectedCount, or call without Omit Commit.', Comment = 'is-IS=Forskoðaðu aftur og sendu nýju útgáfuna og expectedCount, eða kallaðu án Omit Commit.';
        AtomicErrorLbl: Label 'atomic: must be a boolean; nothing was enqueued.', Locked = true;
        AtomicCauseLbl: Label 'atomic was sent with a value other than true or false, for example a text or null.', Locked = true;
        AtomicFixLbl: Label 'Send true or false for atomic, or omit it to use the mapping.', Locked = true;
        AtomicLimitErrorLbl: Label 'AtomicLimit: the filtered source exceeds Atomic Max Rows; nothing was enqueued.', Locked = true;
        AtomicLimitCauseLbl: Label 'The job would be atomic and the filtered source has more rows than Atomic Max Rows in Scheduler Setup.', Locked = true;
        AtomicLimitFixLbl: Label 'Narrow the source filter, Preview again and send the new version and expectedCount. Or send atomic:false to commit per batch, only for a table mapping. A Data Exchange copy cannot opt out: split the import or contact the administrator.', Locked = true;
        DeleteErrorLbl: Label 'DeleteSourceNotAllowed: a mapping that deletes its source cannot be queued.', Locked = true;
        DeleteCauseLbl: Label 'The mapping has Delete Source After Copy.', Locked = true;
        DeleteFixLbl: Label 'Copy it in the foreground with Orchestrator.CopyMapping.Run.', Locked = true;
        CountErrorLbl: Label 'PreconditionFailed: expectedCount does not match.', Locked = true;
        CountCauseLbl: Label 'The number of source rows differs from expectedCount.', Locked = true;
        CountFixLbl: Label 'Preview again and send the returned expectedCount.', Locked = true;
        FormatErrorLbl: Label 'expectedCount or version: not a whole number.', Locked = true;
        FormatCauseLbl: Label 'The parameter was sent as a fractional number such as 1.5, a text, true or false, an object or an array.', Locked = true;
        FormatFixLbl: Label 'Send the parameter as a JSON whole number, as Orchestrator.CopyMapping.Preview returned it.', Locked = true;
        SetupErrorLbl: Label 'SetupModeRequired: the mapping is restricted and setup mode is off.', Locked = true;
        SetupCauseLbl: Label 'The mapping reads a protected source or writes a restricted target, itself or through a mapping that belongs to it. A restricted mapping cannot be queued.', Locked = true;
        SetupFixLbl: Label 'Turn on setup mode and copy in the foreground with Orchestrator.CopyMapping.Run.', Locked = true;
        ForegroundErrorLbl: Label 'ForegroundOnly: setup mode is on.', Locked = true;
        ForegroundCauseLbl: Label 'While setup mode is on, no copy can be queued.', Locked = true;
        ForegroundFixLbl: Label 'Turn off setup mode to queue the copy, or copy in the foreground with Orchestrator.CopyMapping.Run. A restricted mapping needs setup mode, so only Run can copy it.', Locked = true;
    begin
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::RecordNotFound, 'The copy mapping or run was not found.', 'The mapping does not exist or belongs to another user.', 'Send the code of a mapping you saved yourself.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::PreconditionFailed, PreconditionFailedLbl, PreconditionFailedCauseLbl, PreconditionFailedFixLbl);
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::InvalidParameter, AtomicErrorLbl, AtomicCauseLbl, AtomicFixLbl);
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::PreconditionFailed, AtomicLimitErrorLbl, AtomicLimitCauseLbl, AtomicLimitFixLbl);
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::Retryable, 'RecordLocked: another session holds a lock on the same records. Nothing was written.', 'A deadlock or a lock timeout stopped the start checks, for example while another session saves a mapping or runs a copy. No job was created.', 'Send the same call again after a moment.');
        CopyCommon.AddLookupErrors(Errors);
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::MissingParameter, 'expectedCount or version is missing.', 'The confirmation from Preview is incomplete.', 'Preview the mapping and send its expectedCount and version.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::PreconditionFailed, DeleteErrorLbl, DeleteCauseLbl, DeleteFixLbl);
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::PreconditionFailed, CountErrorLbl, CountCauseLbl, CountFixLbl);
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::InvalidParameterFormat, FormatErrorLbl, FormatCauseLbl, FormatFixLbl);
        CopyCommon.AddStartErrors(Errors);
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::PreconditionFailed, SetupErrorLbl, SetupCauseLbl, SetupFixLbl);
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::PreconditionFailed, ForegroundErrorLbl, ForegroundCauseLbl, ForegroundFixLbl);
        exit(true);
    end;

    procedure GetEffect(var Effect: JsonObject): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
        Preconditions: JsonArray;
    begin
        Effect := Parts.Effect('write', 'Three outcomes. Setup mode off and an open mapping: creates one Job Queue Entry for the copy job that runs as the caller and carries the confirmed version; the job then copies in committed batches. Setup mode on: refused with ForegroundOnly, nothing queued. Setup mode off and a restricted mapping: refused with SetupModeRequired, nothing queued.', false, '', Preconditions);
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
        Parts.Related(Related, 'Orchestrator.CopyMapping.Preview', 'Use this first to read expectedCount and version.');
        Parts.Related(Related, 'Orchestrator.CopyRun.Get', 'Use this to follow the run the job creates.');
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
        Parts.Example(Examples, 'Enqueue an open mapping (setup mode off)', '{"type":"Orchestrator.CopyMapping.Enqueue","data":{"code":"LEGACY1","expectedCount":20000,"version":3}}', '{"status":"Success","code":"LEGACY1","jobQueueEntryId":"<guid>","version":3,"nextStep":"Orchestrator.CopyRun.Get"}');
        Parts.Example(Examples, 'Enqueue while setup mode is on (setup-on refusal, not universal)', '{"type":"Orchestrator.CopyMapping.Enqueue","data":{"code":"LEGACY1","expectedCount":20000,"version":3}}', '{"status":"Error","code":"PreconditionFailed","error":"ForegroundOnly: the request was refused and nothing was written.","parameter":"code","received":"ForegroundOnly","nextStep":"Setup mode is on. Turn it off to queue the copy, or run the copy in the foreground with Orchestrator.CopyMapping.Run."}');
        Parts.Example(Examples, 'Enqueue a restricted mapping (setup mode off)', '{"type":"Orchestrator.CopyMapping.Enqueue","data":{"code":"LEGACY2","expectedCount":20000,"version":3}}', '{"status":"Error","code":"PreconditionFailed","error":"SetupModeRequired: the request was refused and nothing was written.","parameter":"code","received":"SetupModeRequired","nextStep":"Copy Table runs only in setup mode. Turn on setup mode to import data."}');
        exit(true);
    end;

    procedure GetOverview(var Overview: Text): Boolean
    begin
        Overview := 'Only for an open mapping while setup mode is off: creates a Job Queue Entry that copies one Copy Table Mapping you own, running as you (not as the scheduler user). While setup mode is on it answers ForegroundOnly; a restricted mapping answers SetupModeRequired. expectedCount and version from Preview must still match. The job rechecks Blocked, version, permissions and ownership at start and before every batch. Open-table import (#356): a Data Exchange mapping carries sourceFilter.dataExchEntryNo and atomic into the job, which reads only that entry, runs atomically under the atomic row limit (AtomicLimit fails before any write) and never deletes the entry. Follow the job with Orchestrator.CopyRun.Get by jobQueueEntryId (with waitSeconds); a job refused at start answers Failed with its issue code. In a playbook, turn Commit After Step on for this step so the Job Queue sees the entry.';
        exit(true);
    end;

    procedure GetNotes(var Notes: Text): Boolean
    var
        CopyCommon: Codeunit "Copy Msg Common ori";
        NotesLbl: Label 'Nothing is copied by this call; follow the job with Orchestrator.CopyRun.Get using the mapping code. A mapping that is Blocked while the job runs stops at the next batch. Without Omit Commit Enqueue is playbook-safe: it writes only the Job Queue Entry and echoes no value. Under Omit Commit (or any open write transaction) it answers OpenTransaction and queues nothing, because its checks need their own transaction. A queued copy runs in a Job Queue session where Setup Mode does not apply. While Setup Mode is on, every mapping is refused with PreconditionFailed / ForegroundOnly: turn it off to queue a copy or run in the foreground. With Setup Mode off, open mappings can be queued and restricted mappings are refused with SetupModeRequired. The job checks restrictions again at start. A failed protection check answers ClassificationFailed without exposing the owning app error text.', Comment = 'is-IS=Þetta kall afritar ekkert; fylgstu með verkinu með Orchestrator.CopyRun.Get og kóða vörpunarinnar. Vörpun sem er lokuð meðan verkið keyrir stöðvast við næstu runu. Án Omit Commit er Enqueue öruggt í keðju: það skrifar aðeins verkraðarfærsluna og skilar engu gildi. Með Omit Commit (eða í hvaða opinni skrifafærslu sem er) svarar það OpenTransaction og setur ekkert í verkröð, því athuganir þess þurfa eigin færslu. Afritun í verkröð keyrir í verkraðarlotu þar sem uppsetningarhamur gildir ekki. Í uppsetningarham er öllum vörpunum hafnað með PreconditionFailed / ForegroundOnly: slökktu á honum til að setja afritun í biðröð eða keyrðu hana í forgrunni. Án uppsetningarhams má setja opnar varpanir í biðröð en takmörkuðum vörpunum er hafnað með SetupModeRequired. Verkið skoðar takmarkanir aftur við ræsingu. Ef verndarskoðun mistekst fæst ClassificationFailed án villutexta appsins sem á töfluna.';
        LockNotesTok: Label ' A job with atomic:false that meets a deadlock or a lock timeout tries the same batch up to three more times. If the lock stays, the run is Stopped with RecordLocked and Orchestrator.CopyRun.Get returns a nextStep that names resume with the run ID. An atomic job is not repeated: it writes nothing, and nextStep says to run it again.', Locked = true;
    begin
        Notes := NotesLbl + LockNotesTok + CommonNotes() + CopyCommon.DataExchangeNotes();
        exit(true);
    end;

    local procedure CommonNotes(): Text
    begin
        exit(' Zero exposure: a response holds counts, codes and field names only, never a source or target value, key or SystemId. Strict isolation: only the user who last saved a mapping (SystemModifiedBy) can use it or see its runs; another user, SUPER included, gets the same NotFound as for a missing mapping. BC permissions and the config/security deny-list are rechecked on every call. Data.Records policy classifies the mapping only: protected sources or restricted targets require setup mode and foreground execution; open mappings can run without setup mode and can use Enqueue. Protected values are never returned.');
    end;

    procedure GetMessageDirection(): Enum "Msg Direction ori"
    begin
        exit("Msg Direction ori"::Inbound);
    end;

    procedure ExecuteBifrostTask(var Argument: Record "Message Argument ori")
    begin
        Argument.AssertVersion1();
        Argument.AssertIsLicensed();
        Handler.ExecuteEnqueue(Argument);
    end;

    var
        Handler: Codeunit "Copy Msg Handler ori";
}
