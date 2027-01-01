/// <summary>
/// Implements the Orchestrator.CopyMapping.Run message type (#285): runs a Copy Table Mapping in the foreground.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

codeunit 10035485 "Copy Run Msg ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori"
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
        DescriptionLbl: Label 'Run a copy mapping in the foreground (up to 5000 source rows unless the call comes through the dispatcher, a playbook step or MCP). An outer timeout still applies.', Comment = 'is-IS=Keyra afritunarvörpun í forgrunni (allt að 5000 upprunafærslur nema kallið komi í gegnum miðlarann, keðjuskref eða MCP). Ytra tímamark gildir áfram.';
    begin
        exit(DescriptionLbl);
    end;

    procedure GetKeywords(): Text
    var
        KeywordsLbl: Label 'copy mapping run, take over legacy data, copy table, foreground copy', Comment = 'is-IS=keyra afritun, taka yfir eldri gögn, afrita töflu, afritun í forgrunni';
    begin
        exit(KeywordsLbl);
    end;

    procedure GetSelectionDescription(): Text
    var
        SelectionLbl: Label 'Run a Copy Table Mapping you own in the foreground after Preview. Requires expectedCount and version from Preview. Refuses a Blocked mapping. Writes the destination table.', Comment = 'is-IS=Keyrðu afritunarvörpun sem þú átt í forgrunni eftir forskoðun. Krefst expectedCount og version úr forskoðun. Hafnar lokaðri vörpun. Skrifar í viðtökutöfluna.';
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
        Parameters.Add(ContractMgt.Parameter('parameters', 'object', false, PostingText1Lbl));
        Parameters.Add(ContractMgt.Parameter('code', 'string', false, 'Code of your own copy mapping (Code[20]). One of code and id is required; code is used when both are sent.'));
        Parameters.Add(ContractMgt.Parameter('atomic', 'boolean', false, 'Override the mapping atomicity for this operation; Data Exchange always remains atomic.'));
        Parameters.Add(ContractMgt.Parameter('sourceFilter', 'object', false, SourceFilterLbl));
        Parameters.Add(ContractMgt.Parameter('id', 'string', false, 'Mapping ID as a GUID, instead of code. One of code and id is required.'));
        Parameters.Add(ContractMgt.Parameter('expectedCount', 'integer', true, 'Source rows in scope, as returned by Orchestrator.CopyMapping.Preview. Required unless the call is a Commit After Step group member, where the atomic trial pass is the check.'));
        Parameters.Add(ContractMgt.Parameter('version', 'integer', true, ScopedVersionLbl + ' Required unless the call is a Commit After Step group member, where the atomic trial pass is the check.'));
        Parameters.Add(ContractMgt.Parameter('onError', 'string', false, 'Stop or SkipRow for this run only; the mapping is not changed.'));
        Parameters.Add(ContractMgt.Parameter('batchSize', 'integer', false, 'Rows per committed batch for this run only, 1 to 5000.'));
        Parameters.Add(ContractMgt.Parameter('resume', 'string', false, 'runId of a stopped or failed run in batches of this mapping to resume from its checkpoint. Send expectedCount and version from a new Preview. Setting and clearing Blocked, or a new Description, does not prevent it; any other change to the mapping, its rules or its value maps does.'));
        exit(true);
    end;

    procedure GetResponse(var Response: JsonObject): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
        Fields: JsonArray;
        Children: JsonArray;
        IssueFields: JsonArray;
        ColumnDescriptionLbl: Label 'Data Exchange only: columnNo and definition name, when known.', Comment = 'is-IS=Aðeins gagnaskipti: columnNo og heiti úr skilgreiningu, þegar dálkur er þekktur.';
        SampleDescriptionLbl: Label 'Data Exchange only: first 20 distinct stored line numbers, ascending; count stays exact.', Comment = 'is-IS=Aðeins gagnaskipti: fyrstu 20 ólíku vistuðu línunúmerin í hækkandi röð; fjöldinn er áfram nákvæmur.';
        IssuesDescriptionLbl: Label 'Issue codes, field names and counts, plus bounded line samples for Data Exchange sources.', Comment = 'is-IS=Villukóðar, reitarheiti og fjöldi ásamt takmörkuðum línudæmum úr gagnaskiptum.';
    begin
        Parts.AddResponseField(Fields, 'atomic', 'boolean', 'Effective atomicity for this operation.');
        Parts.AddResponseField(Fields, 'status', 'string', 'Success.');
        Parts.AddResponseField(Fields, 'runId', 'string', 'Run ID; read it with Orchestrator.CopyRun.Get.');
        Parts.AddResponseField(Fields, 'runStatus', 'string', 'Running, Completed, Stopped or Failed.');
        Parts.AddResponseField(Fields, 'options', 'object', 'Effective atomic, validation, insertTrigger and modifyTrigger switches.');
        Parts.AddResponseField(Children, 'inserted', 'integer', 'Rows inserted.');
        Parts.AddResponseField(Children, 'modified', 'integer', 'Rows modified.');
        Parts.AddResponseField(Children, 'skipped', 'integer', 'Rows skipped.');
        Parts.AddResponseField(Children, 'failed', 'integer', 'Rows failed.');
        Parts.AddResponseField(Fields, 'counts', 'object', 'Row counts.', Children);
        Parts.AddResponseField(IssueFields, 'code', 'string', 'Aggregate issue code, for example Validation, DuplicateKey, RelatedRecord or Failed.');
        Parts.AddResponseField(IssueFields, 'targetField', 'string', 'Name of the target field the issue is about; absent when not field specific.');
        Parts.AddResponseField(IssueFields, 'sourceField', 'string', 'Name of the source field the issue is about; absent when not field specific.');
        Parts.AddResponseField(IssueFields, 'sourceColumn', 'object', ColumnDescriptionLbl);
        Parts.AddResponseField(IssueFields, 'sampleLines', 'array', SampleDescriptionLbl);
        Parts.AddResponseField(IssueFields, 'count', 'integer', 'Number of rows with this issue.');
        Parts.AddResponseField(Fields, 'issues', 'array', IssuesDescriptionLbl, IssueFields);
        Parts.AddResponseField(Fields, 'nextStep', 'string', 'Only when a lock stopped the run (RecordLocked): how to resume it.');
        Response := Parts.Response(Fields, 'text/json');
        exit(true);
    end;

    procedure GetErrors(var Errors: JsonArray): Boolean
    var
        CopyCommon: Codeunit "Copy Msg Common ori";
        Parts: Codeunit "Orch B1 Contract Parts ori";
        AtomicErrorLbl: Label 'atomic: must be a boolean; nothing was written.', Locked = true;
        AtomicCauseLbl: Label 'atomic was sent with a value other than true or false, for example a text or null.', Locked = true;
        AtomicFixLbl: Label 'Send true or false for atomic, or omit it to use the mapping.', Locked = true;
        OnErrorErrorLbl: Label 'onError: an atomic run cannot use SkipRow; nothing was written.', Locked = true;
        OnErrorCauseLbl: Label 'The request has onError:SkipRow while the operation is atomic, from the request, the mapping or a Data Exchange source. A SkipRow stored on the mapping is ignored, not refused.', Locked = true;
        OnErrorFixLbl: Label 'Leave onError out of an atomic run. To skip failing rows, send atomic:false for a table mapping that does not delete its source and is not in a Commit After Step group.', Locked = true;
        AtomicLimitErrorLbl: Label 'AtomicLimit: the filtered source exceeds Atomic Max Rows; nothing was written.', Locked = true;
        AtomicLimitCauseLbl: Label 'The run is atomic and the filtered source has more rows than Atomic Max Rows in Scheduler Setup.', Locked = true;
        AtomicLimitFixLbl: Label 'Narrow the source filter, Preview again and send the new version and expectedCount. Or send atomic:false to commit per batch, only for a table mapping that does not delete its source and is not in a Commit After Step group. A Data Exchange run cannot opt out: split the import or contact the administrator.', Locked = true;
        OnErrorValueErrorLbl: Label 'onError value: not supported.', Locked = true;
        OnErrorValueCauseLbl: Label 'onError was sent with a value other than Stop or SkipRow.', Locked = true;
        OnErrorValueFixLbl: Label 'Send onError Stop or SkipRow, or leave it out to use the mapping.', Locked = true;
        FormatErrorLbl: Label 'expectedCount, version or batchSize: not a whole number.', Locked = true;
        FormatCauseLbl: Label 'The parameter was sent as a fractional number such as 1.5, a text, true or false, an object or an array.', Locked = true;
        FormatFixLbl: Label 'Send the parameter as a JSON whole number. expectedCount and version come from Orchestrator.CopyMapping.Preview.', Locked = true;
        BatchErrorLbl: Label 'batchSize: outside 1 to 5000.', Locked = true;
        BatchCauseLbl: Label 'batchSize is a whole number below 1 or above 5000.', Locked = true;
        BatchFixLbl: Label 'Send a batchSize from 1 to 5000, or leave it out to use the mapping.', Locked = true;
        ResumeErrorLbl: Label 'resume: the run was not found.', Locked = true;
        ResumeCauseLbl: Label 'resume is not a GUID, or it names no run of your own for this mapping with a checkpoint. A newer run of the mapping replaces the checkpoint.', Locked = true;
        ResumeFixLbl: Label 'Read your runs with Orchestrator.CopyRun.Get and send the runId of the last stopped or failed run. Or leave resume out to start a new run.', Locked = true;
        BlockedRunErrorLbl: Label 'Blocked: the run cannot start or resume, and the mapping itself is not Blocked.', Locked = true;
        BlockedRunCauseLbl: Label 'Another run of the mapping is still active. Or resume was sent for an atomic run, for a run that is not stopped or failed, or in a Commit After Step group.', Locked = true;
        BlockedRunFixLbl: Label 'Wait until the active run has ended. Send resume with atomic:false, for a run that was not atomic and outside a group. Otherwise leave resume out.', Locked = true;
    begin
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::InvalidParameter, PostingText3Lbl, PostingText4Lbl, PostingText5Lbl);
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::PreconditionFailed, PostingText6Lbl, PostingText7Lbl, PostingText8Lbl);
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::RecordNotFound, 'The copy mapping or run was not found.', 'The mapping does not exist or belongs to another user.', 'Send the code of a mapping you saved yourself.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::PreconditionFailed, 'Blocked / VersionChanged / OpenTransaction / NoFieldRules / Policy / ClassificationDowngrade: nothing was written.', 'The mapping is Blocked, changed after Preview, has no rules, is refused by permissions or protection, copies a sensitive field into an open field, or the call is inside an open transaction.', 'Resolve the reported precondition, Preview again and send the new version and expectedCount. A request with resume that answers VersionChanged because the mapping changed after the run began cannot be resumed: nextStep says how to copy the remaining rows.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::PreconditionFailed, 'UseEnqueue: nothing was written.', 'The mapping has more than 5000 source rows for a foreground run that did not come through the dispatcher (a playbook step or MCP). An outer timeout still applies.', 'Use Orchestrator.CopyMapping.Enqueue only for an open mapping while setup mode is off. Otherwise narrow the source filter to at most 5000 rows, Preview again, then use Orchestrator.CopyMapping.Run with that preview''s version and expectedCount; restricted mappings need setup mode. Repeat for each part.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::PreconditionFailed, 'PreconditionFailed: expectedCount does not match.', 'The number of source rows differs from expectedCount.', 'Preview again and send the returned expectedCount.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::InvalidParameter, AtomicErrorLbl, AtomicCauseLbl, AtomicFixLbl);
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::InvalidParameter, OnErrorErrorLbl, OnErrorCauseLbl, OnErrorFixLbl);
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::PreconditionFailed, AtomicLimitErrorLbl, AtomicLimitCauseLbl, AtomicLimitFixLbl);
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::Retryable, 'RecordLocked: another session holds a lock on the same records. Nothing was written.', 'A deadlock or a lock timeout stopped the start checks or an atomic run, for example while another session saves a mapping or runs a copy.', 'Send the same call again after a moment.');
        CopyCommon.AddLookupErrors(Errors);
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::MissingParameter, 'expectedCount or version is missing.', 'The confirmation from Preview is incomplete. In a Commit After Step group both can be left out, but not only one of them.', 'Preview the mapping and send its expectedCount and version.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::InvalidParameterFormat, FormatErrorLbl, FormatCauseLbl, FormatFixLbl);
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::InvalidParameter, OnErrorValueErrorLbl, OnErrorValueCauseLbl, OnErrorValueFixLbl);
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::InvalidParameter, BatchErrorLbl, BatchCauseLbl, BatchFixLbl);
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::RecordNotFound, ResumeErrorLbl, ResumeCauseLbl, ResumeFixLbl);
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::PreconditionFailed, BlockedRunErrorLbl, BlockedRunCauseLbl, BlockedRunFixLbl);
        CopyCommon.AddStartErrors(Errors);
        CopyCommon.AddForegroundErrors(Errors);
        exit(true);
    end;

    procedure GetEffect(var Effect: JsonObject): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
        Preconditions: JsonArray;
    begin
        Effect := Parts.Effect('write', 'Copies source rows into the destination table in committed batches and writes a run and its aggregate issues. A non-atomic run commits and cannot be rolled back with the caller, so Orchestrator''s Omit Commit guard refuses it in a rollback chain. An atomic run is allowed in a Commit After Step group: it joins the caller''s transaction and the trial pass checks every row before any target row is written.', false, '', Preconditions);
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
        Parts.Related(Related, 'Orchestrator.CopyMapping.Enqueue', 'Use this only above 5000 source rows for an open mapping while setup mode is off. A call through the dispatcher (a playbook step or MCP) is not capped at 5000 rows; an outer timeout still applies. Restricted mappings and setup-mode sessions are refused, so slice those into foreground Runs.');
        Parts.Related(Related, 'Orchestrator.CopyRun.Get', 'Use this to read a run.');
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
        Parts.Example(Examples, 'Run', '{"type":"Orchestrator.CopyMapping.Run","data":{"code":"LEGACY1","expectedCount":120,"version":3}}', '{"status":"Success","runId":"<guid>","runStatus":"Completed","counts":{"inserted":120,"modified":0,"skipped":0,"failed":0},"issues":[]}');
        Parts.Example(Examples, 'Run one Data Exchange entry', '{"type":"Orchestrator.CopyMapping.Run","data":{"code":"CUSTCSV","expectedCount":2,"version":1000000050,"sourceFilter":{"dataExchEntryNo":42}}}', '{"status":"Success","runId":"<guid>","runStatus":"Completed","counts":{"inserted":2,"modified":0,"skipped":0,"failed":0},"issues":[]}');
        exit(true);
    end;

    procedure GetOverview(var Overview: Text): Boolean
    begin
        Overview := 'Runs one Copy Table Mapping that you own in the foreground, in committed batches, after you confirmed expectedCount and version from Preview. A Blocked mapping is refused and nothing is written. Above 5000 source rows the call answers UseEnqueue unless it comes through the dispatcher (a playbook step or MCP); an outer timeout still applies. Its nextStep names Enqueue only for an open mapping while setup mode is off, otherwise it tells you to slice the source filter into foreground runs of at most 5000 rows.';
        exit(true);
    end;

    procedure GetNotes(var Notes: Text): Boolean
    var
        CopyCommon: Codeunit "Copy Msg Common ori";
        SetupModeLbl: Label 'Restricted mappings run through Orchestrator.CopyMapping.Run in an approved setup-mode session. Copy Table Data refuses a selection containing a restricted mapping before writing. While setup mode is on, Enqueue refuses every mapping with ForegroundOnly. Turn setup mode off to queue an open mapping. Restricted mappings are then refused with SetupModeRequired; jobs check restrictions again at start. ClassificationFailed means a protection check failed; no owning app error text is returned.', Comment = 'is-IS=Takmarkaðar varpanir eru keyrðar með Orchestrator.CopyMapping.Run í samþykktri lotu í uppsetningarham. Afrita töflugögn hafnar vali sem inniheldur takmarkaða vörpun áður en nokkuð er skrifað. Í uppsetningarham hafnar Enqueue öllum vörpunum með ForegroundOnly. Slökktu á uppsetningarham til að setja opna vörpun í biðröð. Takmörkuðum vörpunum er þá hafnað með SetupModeRequired; verk skoða takmarkanir aftur við ræsingu. ClassificationFailed merkir að verndarskoðun mistókst; villutexti appsins sem á töfluna er ekki birtur.';
    begin
        Notes := 'The header is re-read under lock: a different version answers VersionChanged, then the source rows are counted again and a different expectedCount answers PreconditionFailed. onError and batchSize apply to this run only. Atomic runs commit all target rows together; atomic:false commits per batch. Under Omit Commit a non-atomic Run answers OpenTransaction and is refused in a rollback chain; an atomic Run is allowed there only as a Commit After Step group member, where the trial pass is the check. A run in batches that meets a deadlock or a lock timeout tries the same batch up to three more times, after about 1, 2 and 4 seconds, and checks version, Blocked and policy again each time. If the lock stays, the run is Stopped with RecordLocked, keeps its finished batches and its checkpoint, and nextStep names resume with the run ID. An atomic run is not repeated: it writes nothing and answers Retryable. ' + SetupModeLbl + CommonNotes() + CopyCommon.DataExchangeNotes() + ' ' + CopyCommon.PostingNotes();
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
        Handler.ExecuteRun(Argument);
    end;

    var
        Handler: Codeunit "Copy Msg Handler ori";
    var
        PostingText1Lbl: Label 'Case-insensitive named scalar parameters; dates use ISO yyyy-MM-dd. Each member validates its parameters through the normal transforms before writing.', Comment = 'is-IS=Nefnd einföld viðföng án tillits til hástafa; dagsetningar nota ISO yyyy-MM-dd. Hver hluti sannprófar viðföng sín með venjulegum umbreytingum áður en skrifað er.';
        PostingText3Lbl: Label 'ParameterMissing / ParameterUnknown / ParameterType: parameter name only; nothing was written.', Comment = 'is-IS=ParameterMissing / ParameterUnknown / ParameterType: aðeins heiti viðfangs; engu var skrifað.';
        PostingText4Lbl: Label 'A used scalar parameter is missing, unused or duplicated by case, or cannot pass its normal transform and assignment.', Comment = 'is-IS=Einfalt viðfang vantar, er ónotað eða tvítekið með mismunandi hástöfum, eða stenst ekki venjulega umbreytingu og úthlutun.';
        PostingText5Lbl: Label 'Supply exactly the mapping parameters, using JSON scalars and ISO yyyy-MM-dd for dates.', Comment = 'is-IS=Sendu nákvæmlega viðföng vörpunarinnar sem einföld JSON-gildi og ISO yyyy-MM-dd fyrir dagsetningar.';
        PostingText6Lbl: Label 'DeleteSourceNotAllowed / SourceChanged: transaction refused or rolled back.', Comment = 'is-IS=DeleteSourceNotAllowed / SourceChanged: færslu hafnað eða bakkað.';
        PostingText7Lbl: Label 'Deletion requires an atomic Table source, UpdLock, delete permission and a group owner under Omit Commit; copied rows must still have their captured SystemRowVersion.', Comment = 'is-IS=Eyðing krefst heildarkeyrslu úr töflu, UpdLock, eyðingarheimildar og eiganda hóps þegar Omit Commit er notað; afritaðar færslur verða enn að hafa skráð SystemRowVersion.';
        PostingText8Lbl: Label 'Keep deletion atomic, put parent copies before child copies in the group, and investigate source subscribers before retrying.', Comment = 'is-IS=Hafðu eyðingu í heildarkeyrslu, settu foreldraafritun á undan barnaafritun í hópnum og skoðaðu áskrifendur upprunans áður en reynt er aftur.';
}
