/// <summary>
/// Implements the Orchestrator.CopyMapping.Preview message type (#285): previews a Copy Table Mapping without writing.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

codeunit 10035569 "Copy Preview Msg ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori"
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
        DescriptionLbl: Label 'Preview a copy mapping: counts, issues and version, no row values.', Comment = 'is-IS=Forskoða afritunarvörpun: fjölda, villur og útgáfu, engin gildi.';
    begin
        exit(DescriptionLbl);
    end;

    procedure GetKeywords(): Text
    var
        KeywordsLbl: Label 'copy mapping preview, take over legacy data, copy table, would insert, would modify', Comment = 'is-IS=forskoða afritun, taka yfir eldri gögn, afrita töflu, myndi stofna, myndi breyta';
    begin
        exit(KeywordsLbl);
    end;

    procedure GetSelectionDescription(): Text
    var
        SelectionLbl: Label 'Preview a Copy Table Mapping you own: checks, counts of rows that would be inserted, modified or skipped, issues and the version to confirm in Run or Enqueue. Read-only; never returns row values.', Comment = 'is-IS=Forskoðaðu afritunarvörpun sem þú átt: athuganir, fjölda færslna sem yrðu stofnaðar, breyttar eða sleppt, villur og útgáfuna sem staðfesta þarf í Run eða Enqueue. Lesaðgerð; skilar aldrei gildum.';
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
        CountParts: Codeunit "Orch B1 Contract Parts ori";
        OnErrorLbl: Label 'Checked only: SkipRow is refused when the preview is atomic. Any other value is ignored, and onError never changes the preview. Leave it out.', Locked = true;
        SourceFilterLbl: Label 'Required for a mapping with the source kind Data Exchange Line, refused for a table source: exactly {"dataExchEntryNo": n}, n a JSON integer 1 to 2147483647, the entry number of your own imported Data Exch. entry of the mapping''s definition. Only that entry''s lines are read; no other key is supported.', Comment = 'is-IS=Nauðsynlegt þegar upprunategund vörpunar er Data Exchange Line; óheimilt fyrir töfluuppruna: nákvæmlega {"dataExchEntryNo": n}, þar sem n er JSON-heiltala frá 1 til 2147483647 og númer eigin innflutningsfærslu í Data Exch. með skilgreiningu vörpunarinnar. Aðeins línur þeirrar færslu eru lesnar; aðrir lyklar eru ekki studdir.';
    begin
        Parameters.Add(ContractMgt.Parameter('parameters', 'object', false, PostingText1Lbl));
        Parameters.Add(ContractMgt.Parameter('code', 'string', false, 'Code of your own copy mapping (Code[20]). One of code and id is required; code is used when both are sent.'));
        Parameters.Add(ContractMgt.Parameter('atomic', 'boolean', false, 'Override the mapping atomicity for this operation; Data Exchange always remains atomic.'));
        Parameters.Add(ContractMgt.Parameter('sourceFilter', 'object', false, SourceFilterLbl));
        Parameters.Add(ContractMgt.Parameter('id', 'string', false, 'Mapping ID as a GUID, instead of code. One of code and id is required.'));
        Parameters.Add(ContractMgt.Parameter('level', 'string', false, 'schema (permission, protection and rule checks only), simulate (default: plus rows in scope and destination existence; it does not compare values, so it counts every existing row that the Conflict Mode lets the run modify as wouldModify, also an unchanged row) or trial (simulate plus a field plan; it compares values and counts an unchanged row as wouldSkip, but it runs no field validation and no table trigger, so a value that changes only there is not seen; needs its own transaction).'));
        Parameters.Add(ContractMgt.Parameter('sampleSize', 'integer', false, 'Rows evaluated per mapping by simulate and trial, 1 to 1000, default 200. sourceMatched and expectedCount always cover every row in scope.'));
        Parameters.Add(ContractMgt.Parameter('onError', 'string', false, OnErrorLbl));
        Parameters.Add(CountParts.IgnoredExpectedCountParameter());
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
        ScopedVersionLbl: Label 'Mapping version, as returned by Orchestrator.CopyMapping.Preview. For a Data Exchange Line mapping the value also covers the entry: send it unchanged from the Preview with the same sourceFilter.', Comment = 'is-IS=Útgáfa vörpunar sem Orchestrator.CopyMapping.Preview skilar. Fyrir Data Exchange Line nær gildið einnig yfir færsluna: sendu það óbreytt úr Preview með sama sourceFilter.';
    begin
        Parts.AddResponseField(Fields, 'wouldDelete', 'integer', PostingText2Lbl);
        Parts.AddResponseField(Fields, 'atomicMaxRows', 'integer', 'Maximum filtered source rows for an atomic run.');
        Parts.AddResponseField(Fields, 'onErrorIgnored', 'boolean', 'Stored SkipRow is ignored when atomic.');
        Parts.AddResponseField(Fields, 'atomic', 'boolean', 'Effective atomicity for this operation.');
        Parts.AddResponseField(Fields, 'status', 'string', 'Success.');
        Parts.AddResponseField(Fields, 'code', 'string', 'Mapping code.');
        Parts.AddResponseField(Fields, 'level', 'string', 'schema, simulate or trial.');
        Parts.AddResponseField(Fields, 'blocked', 'boolean', 'True when the mapping is Blocked: Run and Enqueue refuse it.');
        Parts.AddResponseField(Fields, 'version', 'integer', ScopedVersionLbl);
        Parts.AddResponseField(Fields, 'expectedCount', 'integer', 'Source rows in scope; send it unchanged to Run or Enqueue.');
        Parts.AddResponseField(Children, 'sourceMatched', 'integer', 'Source rows in scope.');
        Parts.AddResponseField(Children, 'evaluated', 'integer', 'Rows evaluated (simulate and trial).');
        Parts.AddResponseField(Children, 'wouldInsert', 'integer', 'Rows that would be inserted.');
        Parts.AddResponseField(Children, 'wouldModify', 'integer', 'Rows that would be modified. Level simulate counts every existing row here, also an unchanged one; level trial counts only rows with a changed value, and every existing row when Delete Source After Copy is on.');
        Parts.AddResponseField(Children, 'wouldSkip', 'integer', 'Rows that would be skipped (unchanged or ignored). Level simulate does not know which rows are unchanged.');
        Parts.AddResponseField(Children, 'wouldFail', 'integer', 'Rows that would fail.');
        Parts.AddResponseField(Children, 'mappings', 'object', 'For a tree, the same counts per mapping, keyed by mapping code.');
        Parts.AddResponseField(Fields, 'counts', 'object', 'Row counts.', Children);
        Parts.AddResponseField(IssueFields, 'code', 'string', 'Aggregate issue code, for example Validation, DuplicateKey, RelatedRecord or Failed.');
        Parts.AddResponseField(IssueFields, 'targetField', 'string', 'Name of the target field the issue is about; absent when not field specific.');
        Parts.AddResponseField(IssueFields, 'sourceField', 'string', 'Name of the source field the issue is about; absent when not field specific.');
        Parts.AddResponseField(IssueFields, 'sourceColumn', 'object', ColumnDescriptionLbl);
        Parts.AddResponseField(IssueFields, 'sampleLines', 'array', SampleDescriptionLbl);
        Parts.AddResponseField(IssueFields, 'count', 'integer', 'Number of rows with this issue.');
        Parts.AddResponseField(Fields, 'issues', 'array', IssuesDescriptionLbl, IssueFields);
        Parts.AddResponseField(Fields, 'fields', 'array', 'One entry per field rule: targetField, sourceField and sensitive (read-restricted).');
        Parts.AddResponseField(Fields, 'options', 'object', 'Effective atomic, validation, insertTrigger and modifyTrigger switches.');
        Parts.AddResponseField(Fields, 'checks', 'object', 'Gate results: schema, permissions, protection, ownership, blocked, setupModeActive and classification, and warnings: an array, empty when none, with one entry per mapping (the root and every descendant) and Sequence No. that more than one rule shares when Copy Table validates at least one of them (mapping, sequenceNo, fields with fieldNo and caption, localized message), sorted by mapping and sequenceNo. A warning never changes status, issues or counts.');
        Parts.AddResponseField(Fields, 'routing', 'array', 'Router mapping only (additive): per line, {line, outcome (matched, unmatched or ambiguous), route, targets} or {line, outcome, routes}. The line is the Data Exch. line number; imported values are never returned. At most 200 lines; routingTruncated says when more exist.');
        Parts.AddResponseField(Fields, 'plan', 'object', 'trial only: action counts and destination field numbers and names. For a tree, plan.mappings gives each mapping its own action plan, keyed by mapping code.');
        Parts.AddResponseField(Fields, 'nextStep', 'string', 'What to call next.');
        Response := Parts.Response(Fields, 'text/json');
        exit(true);
    end;

    procedure GetErrors(var Errors: JsonArray): Boolean
    var
        CopyCommon: Codeunit "Copy Msg Common ori";
        Parts: Codeunit "Orch B1 Contract Parts ori";
        PreconditionFailedLbl: Label 'NoFieldRules / Policy / ClassificationDowngrade / OpenTransaction: the request was refused and nothing was written.', Comment = 'is-IS=NoFieldRules / Policy / ClassificationDowngrade / OpenTransaction: beiðninni var hafnað og ekkert var skrifað.';
        PreconditionFailedCauseLbl: Label 'The mapping has no field rules, a protected or permission-denied table, a rule that copies a sensitive field into an open field (ClassificationDowngrade), or the call is inside an open transaction (Omit Commit), at any level.', Comment = 'is-IS=Vörpunin hefur engar reitareglur, varða töflu eða töflu sem heimildir hafna, reglu sem afritar viðkvæman reit í opinn reit (ClassificationDowngrade), eða kallið er innan opinnar færslu (Omit Commit), á hvaða stigi sem er.';
        PreconditionFailedFixLbl: Label 'Fix the mapping or call again without Omit Commit.', Comment = 'is-IS=Lagaðu vörpunina eða kallaðu aftur án Omit Commit.';
        AtomicErrorLbl: Label 'atomic: must be a boolean.', Locked = true;
        AtomicCauseLbl: Label 'atomic was sent with a value other than true or false, for example a text or null.', Locked = true;
        AtomicFixLbl: Label 'Send true or false for atomic, or omit it to use the mapping.', Locked = true;
        OnErrorErrorLbl: Label 'onError: an atomic preview cannot use SkipRow.', Locked = true;
        OnErrorCauseLbl: Label 'The request has onError:SkipRow while the operation is atomic, from the request, the mapping or a Data Exchange source. A SkipRow stored on the mapping is ignored, not refused.', Locked = true;
        OnErrorFixLbl: Label 'Leave onError out of the request.', Locked = true;
        AtomicLimitErrorLbl: Label 'AtomicLimit: the filtered source exceeds Atomic Max Rows; no counts are returned.', Locked = true;
        AtomicLimitCauseLbl: Label 'The mapping has Delete Source After Copy and the filtered source has more rows than Atomic Max Rows in Scheduler Setup. Other mappings are not refused by Preview.', Locked = true;
        AtomicLimitFixLbl: Label 'Narrow the source filter and Preview again. atomic:false is refused with DeleteSourceNotAllowed for a mapping that deletes its source.', Locked = true;
        LevelErrorLbl: Label 'level: the value is not supported.', Locked = true;
        LevelCauseLbl: Label 'level was sent with a value other than schema, simulate or trial.', Locked = true;
        LevelFixLbl: Label 'Send level schema, simulate or trial, or leave it out for simulate.', Locked = true;
        SampleErrorLbl: Label 'sampleSize: outside 1 to 1000.', Locked = true;
        SampleCauseLbl: Label 'sampleSize is a whole number below 1 or above 1000.', Locked = true;
        SampleFixLbl: Label 'Send a sampleSize from 1 to 1000, or leave it out for 200.', Locked = true;
        FormatErrorLbl: Label 'sampleSize: not a whole number.', Locked = true;
        FormatCauseLbl: Label 'sampleSize was sent as a fractional number such as 1.5, a text, true or false, an object or an array.', Locked = true;
        FormatFixLbl: Label 'Send sampleSize as a JSON whole number, or leave it out for 200.', Locked = true;
        ChangedErrorLbl: Label 'VersionChanged: the mapping was changed while the preview started.', Locked = true;
        ChangedCauseLbl: Label 'Another session saved the mapping or its rules between the first read and the checks of this call.', Locked = true;
        ChangedFixLbl: Label 'Send the same call again. Use the version of the new answer.', Locked = true;
    begin
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::InvalidParameter, PostingText3Lbl, PostingText4Lbl, PostingText5Lbl);
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::PreconditionFailed, PostingText6Lbl, PostingText7Lbl, PostingText8Lbl);
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::RecordNotFound, 'The copy mapping or run was not found.', 'The mapping does not exist or belongs to another user; the answer is the same.', 'Send the code of a mapping you saved yourself.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::PreconditionFailed, PreconditionFailedLbl, PreconditionFailedCauseLbl, PreconditionFailedFixLbl);
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::InvalidParameter, AtomicErrorLbl, AtomicCauseLbl, AtomicFixLbl);
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::InvalidParameter, OnErrorErrorLbl, OnErrorCauseLbl, OnErrorFixLbl);
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::PreconditionFailed, AtomicLimitErrorLbl, AtomicLimitCauseLbl, AtomicLimitFixLbl);
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::Retryable, 'RecordLocked: another session holds a lock on the same records. Nothing was written.', 'A deadlock or a lock timeout stopped the preview, for example while another session saves a mapping or runs a copy.', 'Send the same call again after a moment.');
        CopyCommon.AddLookupErrors(Errors);
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::InvalidParameter, LevelErrorLbl, LevelCauseLbl, LevelFixLbl);
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::InvalidParameterFormat, FormatErrorLbl, FormatCauseLbl, FormatFixLbl);
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::InvalidParameter, SampleErrorLbl, SampleCauseLbl, SampleFixLbl);
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::PreconditionFailed, ChangedErrorLbl, ChangedCauseLbl, ChangedFixLbl);
        CopyCommon.AddStartErrors(Errors);
        CopyCommon.AddForegroundErrors(Errors);
        exit(true);
    end;

    procedure GetEffect(var Effect: JsonObject): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
        Preconditions: JsonArray;
    begin
        Effect := Parts.Effect('read', 'Reads the mapping, its rules and the source rows; no table is written. Level trial assigns values into a temporary record only.', true, '', Preconditions);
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
        Parts.Related(Related, 'Orchestrator.CopyMapping.Run', 'Use this next after a clean preview: a foreground copy of up to 5000 source rows unless the call comes through the dispatcher (a playbook step or MCP); an outer timeout still applies. Restricted mappings need setup mode.');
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
        Parts.Example(Examples, 'Preview', '{"type":"Orchestrator.CopyMapping.Preview","data":{"code":"LEGACY1","level":"simulate"}}', '{"status":"Success","code":"LEGACY1","level":"simulate","blocked":false,"version":3,"expectedCount":120,"counts":{"sourceMatched":120,"evaluated":120,"wouldInsert":120,"wouldModify":0,"wouldSkip":0,"wouldFail":0},"issues":[],"nextStep":"Orchestrator.CopyMapping.Run"}');
        exit(true);
    end;

    procedure GetOverview(var Overview: Text): Boolean
    begin
        Overview := 'Previews one Copy Table Mapping that you own: the permission, protection and rule checks, the number of source rows in scope and, for simulate and trial, how many rows would be inserted, modified, skipped or fail. Nothing is written and no row value is returned. A Blocked mapping is still previewed and answers blocked true.';
        exit(true);
    end;

    procedure GetNotes(var Notes: Text): Boolean
    var
        CopyCommon: Codeunit "Copy Msg Common ori";
        SequenceNotesLbl: Label ' Sequence No. is the validation order: rules run in ascending Sequence No. (for example Account No. before Amount in a journal line). Rules that share a number currently run in destination field number order, which is not a contract; checks.warnings lists each such group when Copy Table validates at least one of its fields, and it never blocks a run.', Locked = true;
        NotesLbl: Label 'level schema runs the checks only; simulate adds the rows in scope and whether each destination exists; trial also assigns every rule into a temporary record without Validate, Insert or Modify, and reports conversion and length failures as issue codes with field names. Every level runs its checks in an isolated scope that needs its own transaction, so under Omit Commit (or any open write transaction) schema, simulate and trial answer OpenTransaction and write nothing. Without Omit Commit Preview is playbook-safe: it writes nothing and echoes no value. Child mappings are separate mappings: preview each by its own code. includeSystemIds is not supported and is refused.', Comment = 'is-IS=level schema keyrir aðeins athuganirnar; simulate bætir við línunum í umfangi og hvort hver áfangastaður sé til; trial úthlutar auk þess hverri reglu í tímabundna línu án Validate, Insert eða Modify og skilar umbreytingar- og lengdarvillum sem villukóðum með reitarheitum. Hvert stig keyrir athuganir sínar í einangruðu umfangi sem þarf eigin færslu, svo með Omit Commit (eða í hvaða opinni skrifafærslu sem er) svara schema, simulate og trial OpenTransaction og skrifa ekkert. Án Omit Commit er Preview öruggt í keðju: það skrifar ekkert og skilar engu gildi. Undirvarpanir eru sérstakar varpanir: forskoðaðu hverja með eigin kóða. includeSystemIds er ekki stutt og er hafnað.';
    begin
        Notes := NotesLbl + SequenceNotesLbl + CommonNotes() + CopyCommon.DataExchangeNotes() + ' ' + CopyCommon.PostingNotes();
        exit(true);
    end;

    local procedure CommonNotes(): Text
    begin
        exit(' Zero exposure: a response holds counts, codes and field names only, never a source or target value, key or SystemId. Strict isolation: only the user who last saved a mapping (SystemModifiedBy) can use it or see its runs; another user, SUPER included, gets the same NotFound as for a missing mapping. BC permissions and the config/security deny-list are rechecked on every call. Data.Records policy classifies the mapping only: protected sources or restricted targets require setup mode and foreground execution; open mappings can run without setup mode and can use Enqueue. Protected values are never returned.');
    end;

    procedure GetMessageDirection(): Enum "Msg Direction ori"
    begin
        exit("Msg Direction ori"::Outbound);
    end;

    procedure ExecuteBifrostTask(var Argument: Record "Message Argument ori")
    begin
        Argument.AssertVersion1();
        Argument.AssertIsLicensed();
        Handler.ExecutePreview(Argument);
    end;

    var
        Handler: Codeunit "Copy Msg Handler ori";
    var
        PostingText1Lbl: Label 'Case-insensitive named scalar parameters; dates use ISO yyyy-MM-dd. Each member validates its parameters through the normal transforms before writing.', Comment = 'is-IS=Nefnd einföld viðföng án tillits til hástafa; dagsetningar nota ISO yyyy-MM-dd. Hver hluti sannprófar viðföng sín með venjulegum umbreytingum áður en skrifað er.';
        PostingText2Lbl: Label 'Source rows in expectedCount scope when Delete Source After Copy is on, otherwise zero. Preview deletes nothing.', Comment = 'is-IS=Upprunafærslur innan expectedCount þegar kveikt er á Eyða uppruna eftir afritun, annars núll. Forskoðun eyðir engu.';
        PostingText3Lbl: Label 'ParameterMissing / ParameterUnknown / ParameterType: parameter name only; nothing was written.', Comment = 'is-IS=ParameterMissing / ParameterUnknown / ParameterType: aðeins heiti viðfangs; engu var skrifað.';
        PostingText4Lbl: Label 'A used scalar parameter is missing, unused or duplicated by case, or cannot pass its normal transform and assignment.', Comment = 'is-IS=Einfalt viðfang vantar, er ónotað eða tvítekið með mismunandi hástöfum, eða stenst ekki venjulega umbreytingu og úthlutun.';
        PostingText5Lbl: Label 'Supply exactly the mapping parameters, using JSON scalars and ISO yyyy-MM-dd for dates.', Comment = 'is-IS=Sendu nákvæmlega viðföng vörpunarinnar sem einföld JSON-gildi og ISO yyyy-MM-dd fyrir dagsetningar.';
        PostingText6Lbl: Label 'DeleteSourceNotAllowed / SourceChanged: transaction refused or rolled back.', Comment = 'is-IS=DeleteSourceNotAllowed / SourceChanged: færslu hafnað eða bakkað.';
        PostingText7Lbl: Label 'Deletion requires an atomic Table source, UpdLock, delete permission and a group owner under Omit Commit; copied rows must still have their captured SystemRowVersion.', Comment = 'is-IS=Eyðing krefst heildarkeyrslu úr töflu, UpdLock, eyðingarheimildar og eiganda hóps þegar Omit Commit er notað; afritaðar færslur verða enn að hafa skráð SystemRowVersion.';
        PostingText8Lbl: Label 'Keep deletion atomic, put parent copies before child copies in the group, and investigate source subscribers before retrying.', Comment = 'is-IS=Hafðu eyðingu í heildarkeyrslu, settu foreldraafritun á undan barnaafritun í hópnum og skoðaðu áskrifendur upprunans áður en reynt er aftur.';
}
