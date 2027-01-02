namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

codeunit 10035595 "Report SaveAs Msg ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori"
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
        DescriptionLbl: Label 'Generates report output (PDF, Excel, Word, XML) using saved preset or provided parameters.', Comment = 'is-IS=Býr til skýrsluúttak (PDF, Excel, Word, XML) út frá vistuðum forsendum eða uppgefnum breytum.';
    begin
        exit(DescriptionLbl);
    end;

    procedure GetKeywords(): Text
    var
        KeywordsLbl: Label 'save report, render report, report PDF, report Excel, report Word, report XML, report output', Comment = 'is-IS=vista skýrslu, birta skýrslu, PDF skýrslu, Excel skýrslu, Word skýrslu, XML skýrslu, úttak skýrslu';
    begin
        exit(KeywordsLbl);
    end;

    procedure GetSelectionDescription(): Text
    var
        Builder: TextBuilder;
        SelectionLbl: Label 'Render a non-processing-only report as PDF, Excel, Word or XML. Read-only with binary output. Use Orchestrator.Report.Run for processing-only reports.', Comment = 'is-IS=Birttu skýrslu sem er ekki eingöngu vinnsluskýrsla sem PDF, Excel, Word eða XML. Lesaðgerð með tvíundarúttaki. Notaðu Orchestrator.Report.Run fyrir vinnsluskýrslur.';
    begin
        Builder.AppendLine(SelectionLbl);
        Builder.AppendLine(TableViewHelpLbl);
        Builder.AppendLine(OutputHelpLbl);
        exit(Builder.ToText());
    end;

    procedure GetEnvelope(var Envelope: JsonObject): Boolean
    var
        Parts: Codeunit "Orch B2 Contract Parts ori";
    begin
        Envelope := Parts.NoSubjectEnvelope(true, 'application/pdf');
        Envelope.Add('contentTypesByFormat', ContentTypesByFormat());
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
        Parts: Codeunit "Orch B2 Contract Parts ori";
        Formats: List of [Text];
        OutputModes: List of [Text];
    begin
        OutputModes.Add('inline');
        OutputModes.Add('staged');
        Formats.Add('PDF');
        Formats.Add('Excel');
        Formats.Add('Word');
        Formats.Add('XML');
        Parameters.Add(ContractMgt.Parameter('reportId', 'integer', true, 'Report object ID; must not be a processing-only report.'));
        Parameters.Add(Parts.WithChoices(ContractMgt.Parameter('format', 'string', false, 'Output format. Case-insensitive.'), Formats, 'PDF'));
        Parameters.Add(ContractMgt.Parameter('parameters', 'object', false, 'Explicit scalar option values over caller requestPageXml or a registered template. Never reads or changes saved settings. Unknown names fail. Report 1316 has a built-in template; see notes.'));
        Parameters.Add(ContractMgt.Parameter('requestPageXml', 'string', false, 'Caller XML takes precedence over registered templates. parameters overlays its named options. Without parameters, existing raw XML / saved-preset behavior is retained.'));
        Parameters.Add(ContractMgt.Parameter('layoutName', 'string', false, 'Temporary layout override from Orchestrator.ReportLayout.List. The prior session selection and stored defaults are preserved.'));
        Parameters.Add(ContractMgt.Parameter('appId', 'string', false, 'Extension layout application GUID; omitted means a user-defined layout. Used with layoutName.'));
        Parameters.Add(ContractMgt.Parameter('tableView', 'string', false, TableViewHelpLbl));
        Parameters.Add(Parts.WithChoices(ContractMgt.Parameter('output', 'string', false, OutputParameterHelpLbl), OutputModes, 'inline'));
        exit(true);
    end;

    procedure GetResponse(var Response: JsonObject): Boolean
    var
        Parts: Codeunit "Orch B2 Contract Parts ori";
        Fields: JsonArray;
    begin
        Parts.AddResponseField(Fields, 'binary', 'binary', BinaryHelpLbl);
        Parts.AddResponseField(Fields, 'status', 'string', 'Success. Only present when the file was saved for later use (staged is true).');
        Parts.AddResponseField(Fields, 'staged', 'boolean', 'true when the file was saved for later use instead of being returned inline. Only present then.');
        Parts.AddResponseField(Fields, 'stagingId', 'string', 'Id of the saved file (lowercase GUID). Pass it to a later step. List it in the step''s Result Log Paths to read it as @N.stagingId.');
        Parts.AddResponseField(Fields, 'contentType', 'string', 'MIME type of the saved file.');
        Parts.AddResponseField(Fields, 'byteSize', 'integer', 'Size of the saved file in bytes.');
        Parts.AddResponseField(Fields, 'fileName', 'string', 'Report name plus .pdf, .xlsx, .docx or .xml.');
        Parts.AddResponseField(Fields, 'format', 'string', 'The format used: PDF, Excel, Word or XML.');
        Parts.AddResponseField(Fields, 'warnings', 'array', 'Only present when the file was saved for later use and the request has an unknown data key or a subject, which this message type does not use. Each warning names what was ignored.');
        Response := Parts.Response(Fields, 'application/pdf');
        Response.Add('contentTypesByFormat', ContentTypesByFormat());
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
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::InvalidParameter, 'Request page parameter <name> must be one of: <values>.', 'A choice option of the report has a value outside its choices.', 'Send one of the values. parameter: parameters.<name>.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::InvalidParameter, 'Report <reportId> is processing-only and cannot be saved.', 'The report is a batch job that produces no document.', 'Use Orchestrator.Report.Run for it.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::InvalidParameter, 'Unsupported format "<FORMAT>". Use PDF, Excel, Word, or XML.', 'data.format is not one of the four formats.', 'Send PDF, Excel, Word or XML, or leave format out.');
        Parts.AddRuntimeError(Errors, 'The report fails while rendering, or tableView is not a valid view.', 'Read the text; check the request page XML and the view.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::RecordNotFound, 'Layout <layoutName> not found on report <reportId>.', 'No layout with that name exists for the selected report and appId.', 'Send the name of a layout of this report. Orchestrator.ReportLayout.List lists them.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::InvalidParameterFormat, 'appId must be a valid GUID.', 'data.appId is not a valid GUID.', 'Send the app ID of the layout as a GUID, or leave appId out.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::InvalidParameter, 'Unsupported output "<output>". Use inline or staged.', 'data.output is not inline or staged.', 'Send inline or staged, or leave output out.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::PreconditionFailed, 'The rendered file is <size> bytes, more than the <limit> bytes that can be saved. Nothing was saved.', 'The rendered file is larger than 25 MB.', 'Narrow the report with tableView or the request page options so the file is smaller, or split it into several calls.');
        Parts.AddReportDeniedError(Errors);
        exit(true);
    end;

    procedure GetEffect(var Effect: JsonObject): Boolean
    var
        Parts: Codeunit "Orch B2 Contract Parts ori";
        Preconditions: JsonArray;
    begin
        Effect := Parts.Effect('read', 'Renders report output without changing the report definition.', true, '', Preconditions);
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
        Parts.Related(Related, 'Orchestrator.Report.Get', 'Use this to inspect metadata and layouts first.');
        Parts.Related(Related, 'Orchestrator.Report.Run', 'Use this instead for a processing-only report.');
        exit(true);
    end;

    procedure GetWorkflow(var Workflow: JsonObject): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Steps: JsonArray;
    begin
        Steps.Add(ContractMgt.WorkflowStep('Data.Records.Get', 'Read the customers to send to.'));
        Steps.Add(ContractMgt.WorkflowStep('Orchestrator.Report.SaveAs', 'forEach customer: {"reportId":206,"format":"PDF","tableView":"WHERE(Sell-to Customer No.=CONST(@_current.no))"}.'));
        Steps.Add(ContractMgt.WorkflowStep('Email.Draft.Set', 'forEach: create the draft with the rendered document as attachment.'));
        Steps.Add(ContractMgt.WorkflowStep('Orchestrator.Email.Send', 'forEach: send the draft.'));
        Steps.Add(ContractMgt.WorkflowStep('Orchestrator.Report.SaveAs', 'With "output":"staged" the step answers with stagingId instead of the file. List stagingId in the step''s Result Log Paths (stagingId>stagingId); a later step reads @N.stagingId, and the step log holds the id, never the document.'));
        Workflow.Add('steps', Steps);
        Workflow.Add('text', 'A playbook that sends a report to each customer by email.');
        exit(true);
    end;

    procedure GetExamples(var Examples: JsonArray): Boolean
    var
        Parts: Codeunit "Orch B2 Contract Parts ori";
    begin
        Parts.Example(Examples, 'Render a PDF', '{"type":"Orchestrator.Report.SaveAs","data":{"reportId":50100,"format":"PDF"}}', '{"contentType":"application/pdf","size":1024,"base64":"<base64>"}');
        Parts.Example(Examples, 'Save a PDF for a later step', '{"type":"Orchestrator.Report.SaveAs","data":{"reportId":50100,"format":"PDF","output":"staged"}}', '{"status":"Success","staged":true,"stagingId":"0b6f2a52-6a0e-4c8e-9a53-2f0d3f1d7c11","contentType":"application/pdf","byteSize":182044,"fileName":"Standard Sales - Invoice.pdf","format":"PDF"}');
        exit(true);
    end;

    procedure GetOverview(var Overview: Text): Boolean
    begin
        Overview := 'Renders a report that produces a document into a binary PDF, Excel, Word or XML response, using the request page XML or option values you send, or the calling user''s saved preset. Does not change the report. Use Orchestrator.Report.Run for a processing-only report.';
        exit(true);
    end;

    procedure GetNotes(var Notes: Text): Boolean
    var
        Builder: TextBuilder;
    begin
        Notes := 'The report 1316 template accepts StartDate, EndDate (ISO dates), DateChoice (Due Date/Posting Date), PrintAging, AgingBandPeriodLength, PrintAllHavingBalance and StatementStyle (Balance/Open Item). PrintEntriesNotDue is not a BC 28.5 control and is rejected. Processing-only reports do not produce a document and must be run with Orchestrator.Report.Run. layoutName and appId temporarily select an installed layout for this call; stored defaults and the prior session selection are unchanged on success or rendering failure. Omit layoutName to retain the existing default selection. ';
        Builder.AppendLine(Notes);
        Builder.AppendLine(OutputHelpLbl);
        Notes := Builder.ToText();
        exit(true);
    end;

    procedure GetMessageDirection(): Enum "Msg Direction ori"
    begin
        exit("Msg Direction ori"::Outbound);
    end;

    procedure ExecuteBifrostTask(var Argument: Record "Message Argument ori")
    begin
        Argument.AssertVersion1();
        Argument.AssertIsLicensed();
        Handler.ExecuteSaveAs(Argument);
    end;

    local procedure ContentTypesByFormat() ContentTypes: JsonObject
    begin
        ContentTypes.Add('PDF', 'application/pdf');
        ContentTypes.Add('Word', 'application/vnd.openxmlformats-officedocument.wordprocessingml.document');
        ContentTypes.Add('Excel', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');
        ContentTypes.Add('XML', 'application/xml');
    end;

    var
        Handler: Codeunit "Report Msg Handler ori";
        OutputHelpLbl: Label 'For document reports, tableView must select the document. The file comes back inline up to 1 MiB (1,048,576 bytes); a larger file, or output = staged, is saved for later use and the answer carries stagingId instead of the bytes. A slow tenant may require a longer client timeout. The response MIME type matches the requested format. File size is the rendered stream byte length; the MCP reply size field depends on the MCP runtime (mcp-stateless#265), not on this binary response.', Comment = 'is-IS=Fyrir skjalaskýrslur verður tableView að velja skjalið. Skráin kemur beint í svari upp að 1 MiB (1.048.576 bætum); stærri skrá, eða output = staged, er vistuð til síðari nota og svarið inniheldur stagingId í stað gagnanna. Hægur leigjandi getur krafist lengri biðtíma biðlara. MIME-gerð svarsins samsvarar umbeðnu sniði. Skráarstærð er bætafjöldi myndaðs gagnastraums; stærðarreitur MCP-svarsins er háður MCP-keyrsluumhverfinu (mcp-stateless#265), ekki þessu tvíundarsvari.';
        OutputParameterHelpLbl: Label 'inline returns the file in the response (default). staged saves the file and returns stagingId. A file above 1 MiB is saved automatically. Case-insensitive.', Comment = 'is-IS=inline skilar skránni í svarinu (sjálfgefið). staged vistar skrána og skilar stagingId. Skrá yfir 1 MiB er vistuð sjálfkrafa. Há- og lágstafir skipta ekki máli.';
        BinaryHelpLbl: Label 'Inline document bytes (up to 1 MiB, otherwise or on request the file is saved and stagingId is returned); datacontenttype is application/pdf (PDF), application/vnd.openxmlformats-officedocument.wordprocessingml.document (Word), application/vnd.openxmlformats-officedocument.spreadsheetml.sheet (Excel), or application/xml (XML).', Comment = 'is-IS=Skjalsgögn beint í svari (upp að 1 MiB, annars eða sé þess óskað er skráin vistuð og stagingId skilað); datacontenttype er application/pdf (PDF), application/vnd.openxmlformats-officedocument.wordprocessingml.document (Word), application/vnd.openxmlformats-officedocument.spreadsheetml.sheet (Excel) eða application/xml (XML).';
        TableViewHelpLbl: Label 'For a document report, send tableView to select the document, for example WHERE(No.=CONST(XINV001)). Applied to the first data item; ignored when there is no data item table.', Comment = 'is-IS=Fyrir skjalaskýrslu skaltu senda tableView til að velja skjalið, til dæmis WHERE(No.=CONST(XINV001)). Gildir fyrir fyrsta gagnalið; hunsað þegar engin gagnaliðstafla er til.';
}
