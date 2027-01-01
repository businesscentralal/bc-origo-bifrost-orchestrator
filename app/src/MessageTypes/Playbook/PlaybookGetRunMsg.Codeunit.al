namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

/// <summary>Reads a run started by the caller, including confirmation files.</summary>
codeunit 10035119 "Playbook GetRun Msg ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori"
{
    Access = Internal;

    /// <summary>Enables the confirmation message type.</summary>
    procedure IsEnabled(): Boolean
    begin
        exit(true);
    end;

    /// <summary>Returns no generic table filter for this policy-controlled operation.</summary>
    procedure GetFilterTableNo(): Integer
    begin
        exit(0);
    end;

    /// <summary>Returns the translated catalogue description.</summary>
    procedure GetDescription(): Text[250]
    var
        DescriptionTxt: Label 'Read a playbook run, its step log and its confirmation files.', Comment = 'is-IS=Lesa keðjukeyrslu, atburðaskrá hennar og staðfestingarskrár.';
    begin
        exit(DescriptionTxt);
    end;

    /// <summary>Returns translated discovery keywords.</summary>
    procedure GetKeywords(): Text
    var
        KeywordsTxt: Label 'playbook, confirmation, waiting run, files, step log', Comment = 'is-IS=keðja, staðfesting, keyrsla í bið, skrár, atburðaskrá';
    begin
        exit(KeywordsTxt);
    end;

    /// <summary>Explains when to select this operation.</summary>
    procedure GetSelectionDescription(): Text
    var
        SelectionTxt: Label 'Inspect the status, masked workspace and prepared file rows of your own run before confirming it, or read the stored step log of your own run. Read only. Use Resume to answer.', Comment = 'is-IS=Skoða stöðu, hulið vinnusvæði og tilbúnar skráarraðir eigin keyrslu áður en hún er staðfest, eða lesa vistaða atburðaskrá eigin keyrslu. Aðeins lesaðgangur. Notaðu Resume til að svara.';
    begin
        exit(SelectionTxt);
    end;

    /// <summary>Declares a required JSON data envelope without a subject.</summary>
    procedure GetEnvelope(var Envelope: JsonObject): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
    begin
        Envelope := Parts.NoSubjectEnvelope(true, 'text/json');
        exit(true);
    end;

    /// <summary>Declares that the run is selected by instanceId.</summary>
    procedure GetTarget(var Target: JsonArray): Boolean
    begin
        exit(false);
    end;

    /// <summary>Describes inspection followed by a direct confirmation answer.</summary>
    procedure GetWorkflow(var Workflow: JsonObject): Boolean
    var
        Steps: JsonArray;
        Step: JsonObject;
    begin
        Step.Add('messageType', 'Orchestrator.Playbook.GetRun');
        Step.Add('purpose', 'Inspect the prepared workspace and exact file rows as the starter.');
        Steps.Add(Step);
        Clear(Step);
        Step.Add('messageType', 'Orchestrator.Playbook.Resume');
        Step.Add('purpose', 'Confirm or reject the inspected run directly as its starter.');
        Steps.Add(Step);
        Workflow.Add('steps', Steps);
        exit(true);
    end;

    /// <summary>Returns examples of this message type.</summary>
    procedure GetExamples(var Examples: JsonArray): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
    begin
        Parts.Example(Examples, 'Inspect a prepared run', '{"type":"Orchestrator.Playbook.GetRun","data":{"instanceId":"<guid>","include":["files"]}}', '{"status":"Success","playbookStatus":"Waiting for Confirmation","files":[]}');
        Parts.Example(Examples, 'Read the stored log of one step of your own run', '{"type":"Orchestrator.Playbook.GetRun","data":{"instanceId":"<guid>","include":["stepLog"],"stepNo":10,"take":10}}', '{"status":"Success","playbookStatus":"Failed","stepLog":{"stepNo":10,"total":1,"returned":1,"entries":[]}}');
        Parts.Example(Examples, 'Read the first lines that may be changed', '{"type":"Orchestrator.Playbook.GetRun","data":{"instanceId":"<guid>","include":["editable"],"take":1}}', '{"status":"Success","playbookStatus":"Waiting for Confirmation","editable":{"version":2,"lineKey":"lineNo","properties":["accountNo","description"],"total":3,"skip":0,"take":1,"returned":1,"lines":[{"lineNo":10000,"accountNo":"8110","description":"Paper","amount":120}],"changes":[{"line":10000,"property":"accountNo","original":"8100","current":"8110","changedBy":"ANNA","changedAt":"2026-12-31T10:00:00Z"}]}}');
        Parts.Example(Examples, 'Read grouped totals independently of lines', '{"type":"Orchestrator.Playbook.GetRun","data":{"instanceId":"<guid>","include":["totals"],"skip":0,"take":100}}', '{"status":"Success","playbookStatus":"Waiting for Confirmation","totals":{"version":2,"total":2,"skip":0,"take":100,"returned":2,"groups":[{"by":"ISK","total":100},{"by":"EUR","total":60}]}}');
        exit(true);
    end;

    /// <summary>Returns the published direction.</summary>
    procedure GetMessageDirection(): Enum "Msg Direction ori"
    begin
        exit("Msg Direction ori"::Outbound);
    end;

    /// <summary>Calls the shared confirmation handler.</summary>
    procedure ExecuteBifrostTask(var Argument: Record "Message Argument ori")
    var
        Handler: Codeunit "Playbook Confirm Handler ori";
    begin
        Argument.AssertVersion1();
        Argument.AssertIsLicensed();
        Handler.ExecuteGetRun(Argument);
    end;

    /// <summary>Explains the public operation and when to use it.</summary>
    procedure GetOverview(var Overview: Text): Boolean
    begin
        Overview := OverviewTok;
        exit(true);
    end;

    /// <summary>Describes accepted parameters and their limits.</summary>
    procedure GetParameters(var Parameters: JsonArray): Boolean
    var
        Contract: Codeunit "Msg Contract Mgt ori";
    begin
        Parameters.Add(Contract.Parameter('instanceId', 'string', true, 'Run GUID.'));
        Parameters.Add(Contract.Parameter('include', 'array', false, 'workspace, files, editable and/or stepLog, or totals alone. Default workspace, files and editable. Files are metadata only unless stagingId is supplied. stepLog needs stepNo. totals must be the only include value and cannot be combined with stagingId.'));
        Parameters.Add(Contract.Parameter('stagingId', 'string', false, 'Read rows of this file without consuming it. Not with include stepLog or totals.'));
        Parameters.Add(Contract.Parameter('stepNo', 'integer', false, 'Step whose stored log to read. Required with include stepLog, refused without it.'));
        Parameters.Add(Contract.Parameter('skip', 'integer', false, 'Editable lines (or rows of the file with stagingId, step log entries, or groups with include totals) to skip, from zero. Default 0.'));
        Parameters.Add(Contract.Parameter('take', 'integer', false, 'Editable lines (or rows of the file with stagingId, step log entries, or groups with include totals) to return, from 0 to 1000. Default 100.'));
        exit(true);
    end;

    /// <summary>Describes invariant run fields and optional confirmation details.</summary>
    procedure GetResponse(var Response: JsonObject): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
        Fields: JsonArray;
    begin
        Parts.AddResponseField(Fields, 'instanceId', 'string', 'Run ID.');
        Parts.AddResponseField(Fields, 'playbookStatus', 'string', 'Invariant run status, including Waiting for Confirmation and Rejected.');
        Parts.AddResponseField(Fields, 'stepsExecuted', 'integer', 'Executed steps.');
        Parts.AddResponseField(Fields, 'stepsFailed', 'integer', 'Failed steps.');
        Parts.AddResponseField(Fields, 'itemsProcessed', 'integer', 'Total iterations.');
        Parts.AddResponseField(Fields, 'question', 'object', 'What the user must choose or type before the run is confirmed: name, label, choices (list of texts), allowOther (a value outside choices is accepted), required and pattern (a value outside choices must match it in full; empty means no check). Only while the run waits, and left out when the step asks nothing. Send the answer with Orchestrator.Playbook.Resume.');
        Parts.AddResponseField(Fields, 'editable', 'object', 'The lines that may be changed before the run is confirmed: version, lineKey (the property that identifies a line), properties (those that may change), total (all lines), mayRemove, shown (properties that are shown but locked), removedCount, remaining, totalsCount (all groups, 0 without a Total Property), totals (every group over the lines that are left: by and total, never partial), skip, take, returned, lines (every line, also the removed ones, as the whole current objects, masked like the workspace), removed (the removed ones among the returned lines: line, removedBy and removedAt) and changes. removed covers the returned lines only; removedCount, remaining and totalsCount cover the whole list. totals is complete when present. If the answer exceeds 1 MB, totals is left out and editable.nextStep advises include ["totals"]. Totals are omitted before the remaining answer is measured for size refusals, also when paging a file or step log. A by longer than 250 characters after masking is cut to its first 250, with byCut true and linePosition, the zero-based position of the first remaining line in the group. Grouping uses the full masked text, including for objects and arrays; identical prefixes remain separate entries. Read the full masked value with include ["editable"], skip linePosition and take 1; a single line above 1 MB must be read in Prepared Lines. Page through all lines before you send remove. At most 1,000 lines and 1 MB per call, the workspace and the files included: ask for the lines with include ["editable"] when the whole answer is too large. Changes covers the returned lines only: one entry per property that now differs from the original, with line, property, original, current, changedBy, changedAt and, when it was changed more than once, changeCount; the step log has every change. Only while the run waits, and left out when the step has no editable list. With stagingId or include stepLog, skip and take page those, and editable has no lines or changes. Change the lines with Orchestrator.Playbook.UpdateRun.');
        Parts.AddResponseField(Fields, 'totals', 'object', 'Only with include ["totals"], while waiting with an editable list: version, total (group count), skip, take, returned and groups. Each group has total, the sum over all remaining lines, and by only when Total By is set. Groups retain first-appearance order among remaining lines. No Total Property means total 0 and empty groups. Labels longer than 250 characters are cut after masking, with byCut true and linePosition as in editable.totals. Defaults: skip 0, take 100; take 0..1000, skip past the end returns no groups. The whole answer is limited to 1 MB; reduce take if refused. Start again from skip 0 if version differs between pages.');
        Parts.AddResponseField(Fields, 'workspace', 'object', 'Secret-masked workspace during confirmation; omitted above 1 MB with workspaceSize and nextStep.');
        Parts.AddResponseField(Fields, 'files', 'array', 'Original stagingId, name, contentType, size and row count, in preparation order. Row count includes a JSON array or an object with a root rows array.');
        Parts.AddResponseField(Fields, 'rows', 'array', 'Unmasked rows as stored, only for the starter and requested stagingId. total, skip, take and returned accompany the page. A JSON array or a JSON object with a root rows array is a list of rows. Other files return metadata only.');
        Parts.AddResponseField(Fields, 'stepLog', 'object', 'Only with include stepLog: stepNo, total, skip, take, returned, context (start request of the run) and entries with iterationNo, messageType, status, durationMs, requestSent, responseReceived, iteratorElement, workspaceSnapshot, errorText, outcomeNote and confirmationNote. errorText says why the step failed or was skipped and holds the error of a called playbook that failed, also when the step is Completed; outcomeNote holds a result that is not an error, such as a Check that answered no. Empty content is left out. The whole answer is limited to 1 MB.');
        Response := Parts.Response(Fields, 'text/json');
        exit(true);
    end;

    /// <summary>Describes refusals and actionable remedies.</summary>
    procedure GetErrors(var Errors: JsonArray): Boolean
    var
        Contract: Codeunit "Msg Contract Mgt ori";
    begin
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::PreconditionFailed, 'Request refused.', 'Unknown or foreign run, invalid parameters, expired wait, already answered, changed steps or forbidden invocation context.', 'Read GetRun as the starter and call Resume directly, outside a playbook step or background session.'));
        exit(true);
    end;

    /// <summary>Declares read or irreversible continuation effects.</summary>
    procedure GetEffect(var Effect: JsonObject): Boolean
    begin
        Effect.Add('effect', 'read');
        Effect.Add('changes', 'No records or files are changed; this reads only the caller''s saved run.');
        Effect.Add('idempotent', true);
        exit(true);
    end;

    /// <summary>Uses the platform default metering contract.</summary>
    procedure GetMetering(var Metering: JsonObject): Boolean
    begin
        exit(false);
    end;

    /// <summary>Names related playbook operations.</summary>
    procedure GetRelated(var Related: JsonArray): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
    begin
        Parts.Related(Related, 'Orchestrator.Playbook.Run', 'Start a playbook.');
        Parts.Related(Related, 'Orchestrator.Playbook.Resume', 'Inspect and answer a waiting run.');
        Parts.Related(Related, 'Orchestrator.Playbook.UpdateRun', 'Change the lines in editable before the run is confirmed.');
        exit(true);
    end;

    /// <summary>Explains ownership, retention and continuation rules.</summary>
    procedure GetNotes(var Notes: Text): Boolean
    begin
        Notes := NotesTok;
        exit(true);
    end;

    var
        OverviewTok: Label 'Read the status of a run you started, and with include stepLog the stored requests and answers of one of its steps. While it waits for confirmation, inspect its masked workspace, prepared file metadata and paged exact rows before deciding whether to continue. Reading never consumes or changes a file.', Locked = true;
        NotesTok: Label 'Through the message type only the starter may confirm, including an AI agent signed in as that user. In Business Central a user with the permission set Bifrost Confirm Prepared Runs may also confirm, and the run then continues with that user''s rights. Job queue runs belong to the user of the entry. Resume is refused in playbook steps and background sessions; call directly. background true records the answer before booking the continuation as the user who confirmed. On the run log, another user may reject with Bifrost Reject Prepared Runs or Bifrost Confirm Prepared Runs. The run card shows the masked workspace to the starter and to a user with Bifrost Confirm Prepared Runs. The stored content of a run (request, answer, iterated element and workspace snapshot of each step, and the run''s start request) is read by the user who started it, and for every run by holders of the permission set Bifrost Read All Run Content. This message type answers the starter only. Data.Records.Get leaves those fields out for everyone without that set, the starter included. Named staged files belong to the waiting run, then return with identical bytes and Source Orchestrator; their new IDs replace all GUID forms throughout saved state. MCP blob references are not kept alive. Default expiry is 24 hours; maximum 30 days. GetRun only reads and reports expiry without changing the run. Waiting files are unreadable after expiry until the next answer attempt or watchdog deletes them. Deleting a run also deletes its saved state and files; run-log retention excludes runs waiting for confirmation. No later step runs on rejection or expiry. A lost continuation session is failed and never replayed automatically. The choices in question were saved when the run stopped: what the user sees, what is checked and what GetRun returns are the same list. They are not masked.', Locked = true;
}
