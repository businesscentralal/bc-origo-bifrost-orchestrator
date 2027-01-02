namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

codeunit 10035597 "Report Run Msg ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori"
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
        DescriptionLbl: Label 'Runs a processing-only report (batch job) using saved preset or provided parameters.', Comment = 'is-IS=Keyrir vinnsluskýrslu (runuvinnslu) út frá vistuðum forsendum eða uppgefnum breytum.';
    begin
        exit(DescriptionLbl);
    end;

    procedure GetKeywords(): Text
    var
        KeywordsLbl: Label 'run report, processing-only report, batch report, processing report, report job', Comment = 'is-IS=keyra skýrslu, vinnsluskýrsla, runuvinnsla skýrslu, skýrsla í runu, skýrsluverk';
    begin
        exit(KeywordsLbl);
    end;

    procedure GetSelectionDescription(): Text
    var
        SelectionLbl: Label 'Run a processing-only report as a batch job and return its result. Irreversible. Use Orchestrator.Report.SaveAs for reports that produce output. expectedCount counts the one report run, not the records it processes.', Comment = 'is-IS=Keyrðu vinnsluskýrslu sem runuvinnslu og skilaðu niðurstöðu. Óafturkræft. Notaðu Orchestrator.Report.SaveAs fyrir skýrslur sem skila úttaki. expectedCount telur þá einu skýrslukeyrslu, ekki færslurnar sem hún vinnur.';
    begin
        exit(SelectionLbl);
    end;

    procedure GetEnvelope(var Envelope: JsonObject): Boolean
    var
        Parts: Codeunit "Orch B2 Contract Parts ori";
    begin
        Envelope := Parts.NoSubjectEnvelope(true, 'text/json');
        exit(true);
    end;

    procedure GetTarget(var Target: JsonArray): Boolean
    var
        Parts: Codeunit "Orch B2 Contract Parts ori";
    begin
        Target := Parts.Target('data.reportId', 'integer', 'The Report Metadata ID.');
        exit(true);
    end;

    procedure GetParameters(var Parameters: JsonArray): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        CountParts: Codeunit "Orch B1 Contract Parts ori";
    begin
        Parameters.Add(ContractMgt.Parameter('reportId', 'integer', true, 'Report object ID; must be a processing-only report (processingOnly true in Orchestrator.Report.List).'));
        Parameters.Add(ContractMgt.Parameter('parameters', 'object', false, 'Explicit scalar option values over caller requestPageXml or a registered template. Never reads or changes saved settings. Unknown names fail. Report 1316 has a built-in template; see notes.'));
        Parameters.Add(ContractMgt.Parameter('requestPageXml', 'string', false, 'Caller XML takes precedence over registered templates. parameters overlays its named options. Without parameters, existing raw XML / saved-preset behavior is retained.'));
        Parameters.Add(ContractMgt.Parameter('tableView', 'string', false, 'Table view applied to the report''s first data item. Ignored when the report has no data item table.'));
        Parameters.Add(CountParts.ExpectedCountParameter('the one report run (1), not the records the report processes'));
        exit(true);
    end;

    procedure GetResponse(var Response: JsonObject): Boolean
    var
        Parts: Codeunit "Orch B2 Contract Parts ori";
        Fields: JsonArray;
    begin
        Parts.AddResponseField(Fields, 'status', 'string', 'Success when the report raised no error, Error when it failed.');
        Parts.AddResponseField(Fields, 'reportId', 'integer', 'Report ID.');
        Parts.AddResponseField(Fields, 'reportName', 'string', 'Report object name (Success only).');
        Parts.AddResponseField(Fields, 'caption', 'string', 'Report caption (Success only).');
        Parts.AddResponseField(Fields, 'usedPreset', 'boolean', 'True only on the legacy path with neither parameters nor requestPageXml and a saved preset (Success only).');
        Parts.AddResponseField(Fields, 'tableView', 'string', 'The view that was sent, or empty (Success only).');
        Parts.AddResponseField(Fields, 'startedAt', 'string', 'Start time, ISO 8601 (Success only).');
        Parts.AddResponseField(Fields, 'durationMs', 'integer', 'Execution duration in milliseconds (Success only).');
        Parts.AddResponseField(Fields, 'error', 'string', 'The report''s error text (Error only).');
        Response := Parts.Response(Fields, 'text/json');
        exit(true);
    end;

    procedure GetErrors(var Errors: JsonArray): Boolean
    var
        Parts: Codeunit "Orch B2 Contract Parts ori";
    begin
        Parts.AddReportErrors(Errors);
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::InvalidParameter, 'Unknown request page parameter <name> on report <reportId>.', 'The option name is not in the selected base XML.', 'Use a known control name or register a report template.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::MissingParameter, 'No request page template is registered for report <reportId>. Provide requestPageXml.', 'Explicit parameters need a caller XML base or registered template.', 'Send requestPageXml containing the report options.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::InvalidParameterFormat, 'parameters must be an object.', 'data.parameters is not an object.', 'Send an object of option names and values, or leave parameters out.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::InvalidParameterFormat, 'requestPageXml must contain ReportParameters for report <reportId> with unique option names.', 'The base XML of data.parameters is not request page XML of this report.', 'Correct requestPageXml. parameter: requestPageXml.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::InvalidParameterFormat, 'Request page parameter <name> must be a non-null scalar value.', 'A value in data.parameters is null, an object or an array.', 'Send one value. parameter: parameters.<name>.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::InvalidParameter, 'Request page option <name> is specified more than once on report <reportId>.', 'Two names in data.parameters mean the same option.', 'Send the option once. parameter: parameters.<name>.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::InvalidParameter, 'Report <reportId> produces output and cannot be run as a batch job. Use Orchestrator.Report.SaveAs instead.', 'The report is not processing-only.', 'Use Orchestrator.Report.SaveAs for reports that produce output.');
        Parts.AddRuntimeError(Errors, 'tableView is not a valid view for the report''s data item table.', 'Fix the view or leave it out.');
        Parts.AddReportDeniedError(Errors);
        exit(true);
    end;

    procedure GetEffect(var Effect: JsonObject): Boolean
    var
        Parts: Codeunit "Orch B2 Contract Parts ori";
        CountParts: Codeunit "Orch B1 Contract Parts ori";
    begin
        Effect := Parts.PostingCapableEffect('Runs the processing-only report. Most batch reports commit as they go, and the work they committed stays when they fail.' + ' ' + CountParts.CountSentence('the one report run (1), not the records the report processes'), false);
        exit(true);
    end;

    procedure GetMetering(var Metering: JsonObject): Boolean
    begin
        exit(false);
    end;

    procedure GetRelated(var Related: JsonArray): Boolean
    var
        Parts: Codeunit "Orch B2 Contract Parts ori";
    begin
        Parts.Related(Related, 'Orchestrator.Report.SaveAs', 'Use this for a report that produces a document.');
        Parts.Related(Related, 'Orchestrator.Report.Get', 'Use this to inspect metadata and the saved preset.');
        exit(true);
    end;

    procedure GetWorkflow(var Workflow: JsonObject): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Steps: JsonArray;
    begin
        Steps.Add(ContractMgt.WorkflowStep('Orchestrator.Report.List', 'Find processing-only reports with processingOnly true.'));
        Steps.Add(ContractMgt.WorkflowStep('Orchestrator.Report.Get', 'Confirm what the report does before running it.'));
        Steps.Add(ContractMgt.WorkflowStep('Orchestrator.Report.Run', 'Run it; check the result with a following read of the register or ledger it writes to.'));
        Workflow.Add('steps', Steps);
        Workflow.Add('text', 'Run changes data and commits as it goes, so confirm the reportId first and do not retry automatically.');
        exit(true);
    end;

    procedure GetExamples(var Examples: JsonArray): Boolean
    var
        Parts: Codeunit "Orch B2 Contract Parts ori";
    begin
        Parts.Example(Examples, 'Run a processing-only report; the calling user has no saved preset content for it', '{"type":"Orchestrator.Report.Run","data":{"reportId":795,"expectedCount":1}}', '{"status":"Success","reportId":795,"reportName":"Adjust Cost - Item Entries","caption":"Adjust Cost - Item Entries","usedPreset":false,"tableView":"","startedAt":"2026-09-30T08:00:00Z","durationMs":41230}');
        Parts.Example(Examples, 'A report that fails: a required option is missing and no preset is saved', '{"type":"Orchestrator.Report.Run","data":{"reportId":99003805,"expectedCount":1}}', '{"status":"Error","reportId":99003805,"error":"The Starting Date field must not be blank.","code":"BusinessCentralError"}');
        exit(true);
    end;

    procedure GetOverview(var Overview: Text): Boolean
    begin
        Overview := 'Runs a processing-only report (a batch job that produces no document) through the report batch-job path and returns when it started and how long it ran. Success only means that no error was raised; read the notes before using it. Irreversible: most batch reports commit as they go.';
        exit(true);
    end;

    procedure GetNotes(var Notes: Text): Boolean
    begin
        Notes := 'Read this before using it:' +
            ' **Success only means no error was raised.** The report returns no result: a run that matched no records looks the same as one that adjusted 50,000 entries. Check with a following Data.Records.Get on the register or ledger the report writes to.' +
            ' **Effects are partial on failure.** A failing report is caught and answered with status Error without a call stack. Most batch reports commit as they go, and that work stays, so status Error does not mean nothing happened.' +
            ' **Do not auto-retry.** Set the retry policy of an orchestrator entry to Never for any chain that contains this step.' +
            ' **Check what you are calling first.** Orchestrator.Report.List with processingOnly true lists Date Compress G/L Entries and Delete Invoiced Sales Orders next to the harmless ones. Confirm a reportId with Orchestrator.Report.Get.' +
            ' **No request page is shown.** Explicit parameters overlay caller XML or a registered template without saved settings. Without parameters, values come from requestPageXml or the saved preset; capture a preset through the URL from Orchestrator.Report.Get.' +
            ' The built-in template of report 1316 accepts StartDate, EndDate (ISO dates), DateChoice (Due Date/Posting Date), PrintAging, AgingBandPeriodLength, PrintAllHavingBalance and StatementStyle (Balance/Open Item).' +
            ' **Long runs need the queue.** A batch job can outlive a synchronous request: run it from a playbook with Orchestrator.Playbook.Enqueue, or invoke this type asynchronously.';
        exit(true);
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
        Handler: Codeunit "Report Msg Handler ori";
}
