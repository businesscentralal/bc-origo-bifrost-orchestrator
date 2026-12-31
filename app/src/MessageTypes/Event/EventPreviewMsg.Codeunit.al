/// <summary>
/// Implements the Orchestrator.Event.Preview message type.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

codeunit 10035115 "Event Preview Msg ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori"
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
        DescriptionLbl: Label 'Show what a playbook event line would send, without starting anything.', Comment = 'is-IS=Sýna hvað atburðalína keðju myndi senda, án þess að ræsa neitt.';
    begin
        exit(DescriptionLbl);
    end;

    procedure GetKeywords(): Text
    var
        KeywordsLbl: Label 'preview event, test event line, how many records match, how often would it run', Comment = 'is-IS=forskoða atburð, prófa atburðalínu, hve margar færslur passa, hve oft hefði hún keyrt';
    begin
        exit(KeywordsLbl);
    end;

    procedure GetSelectionDescription(): Text
    var
        SelectionLbl: Label 'Show the request a playbook event line would send for one record, how many records match and how often it would have run. Reads only; starts no playbook.', Comment = 'is-IS=Sýna kallið sem atburðalína myndi senda fyrir eina færslu, hve margar færslur passa og hve oft hún hefði keyrt. Les aðeins og ræsir enga keðju.';
    begin
        exit(SelectionLbl);
    end;

    procedure GetEnvelope(var Envelope: JsonObject): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
    begin
        Envelope := Parts.NoSubjectEnvelope(true, 'application/json');
        exit(true);
    end;

    procedure GetTarget(var Target: JsonArray): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
    begin
        Target.Add(ContractMgt.TargetEntry('data.code', 'code', 'Code of the event line.'));
        exit(true);
    end;

    procedure GetParameters(var Parameters: JsonArray): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
    begin
        Parameters.Add(ContractMgt.Parameter('code', 'string', true, 'Code of the line. It does not need to be turned on.'));
        Parameters.Add(ContractMgt.Parameter('days', 'integer', false, 'Period for history and actual runs. Default 7.'));
        Parameters.Add(ContractMgt.Parameter('webhook', 'object', false, 'Required for a webhook line: source, type, headers, body.'));
        exit(true);
    end;

    procedure GetResponse(var Response: JsonObject): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
        Fields: JsonArray;
    begin
        Parts.AddResponseField(Fields, 'status', 'string', 'Success.');
        Parts.AddResponseField(Fields, 'code', 'string', 'Line code.');
        Parts.AddResponseField(Fields, 'event', 'string', 'Event name.');
        Parts.AddResponseField(Fields, 'matches', 'boolean', 'True when a sample record matches the line.');
        Parts.AddResponseField(Fields, 'request', 'object', 'The request the playbook would get, built as in a real run. eventId and occurredAt differ in every run.');
        Parts.AddResponseField(Fields, 'note', 'string', 'Only for a sent posted shipment whose sell-to and bill-to customers differ: names both customers and the send action that gives each of them (translated).');
        Parts.AddResponseField(Fields, 'sampleSystemId', 'string', 'SystemId of the sample record.');
        Parts.AddResponseField(Fields, 'reason', 'string', 'Why there is no request (translated).');
        Parts.AddResponseField(Fields, 'matchingRecords', 'integer', 'Records that match the filter of the line now.');
        Parts.AddResponseField(Fields, 'history', 'object', 'days, available, and method and count, or reason (translated). Method createdRecords counts records created in the period that match the line now.');
        Parts.AddResponseField(Fields, 'actualRuns', 'integer', 'Playbook runs of this line in the period, from the run log.');
        Response := Parts.Response(Fields, 'application/json');
        exit(true);
    end;

    procedure GetErrors(var Errors: JsonArray): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
    begin
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::PermissionDenied, 'You do not have permission to read the table <table>.', 'The caller cannot read a table of the event. A Document Sent line without a document needs the tables of every kind of document.', 'Ask for read permission on the table.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::MissingParameter, 'A preview of a webhook needs the webhook in data.webhook, with source, type, headers and body.', 'A webhook line without data.webhook.', 'Send an example webhook.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::MissingParameter, 'Send the code of the event line in data.code.', 'data.code is left out, null, empty or blank.', 'Call Orchestrator.EventSetup.Get without data to list the lines.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::InvalidParameterFormat, 'The property code must be a text of at most 20 characters.', 'data.code is an object or a list.', 'Call Orchestrator.EventSetup.Get without data to list the lines.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::InvalidParameter, 'The code of an event line has at most 20 characters.', 'data.code is longer than 20 characters.', 'Correct data.code and send the call again.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::RecordNotFound, 'There is no event line with the code <code>.', 'data.code names no line.', 'Create the line with Orchestrator.EventSetup.Set.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::PreconditionFailed, 'Line <code> has no event, or the app that owns it is not installed.', 'The event of the line is empty or not installed.', 'Choose an event from Orchestrator.Event.List.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::PreconditionFailed, 'Line <code> has no playbook, so there is no request to show.', 'The line was saved without playbookCode.', 'Send data.playbookCode with Orchestrator.EventSetup.Set.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::InvalidParameter, 'The property days must be a whole number from 1 to 2147483647.', 'data.days is a whole number outside that range. The parameter is data.days.', 'Send a whole number of days, or leave it out for 7.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::InvalidParameterFormat, 'The property days must be a whole number from 1 to 2147483647.', 'data.days is a text, a decimal number, true, false, null, an object or a list. The parameter is data.days.', 'Send a whole number of days, or leave it out for 7.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::InvalidParameterFormat, 'The property webhook must be a JSON object.', 'data.webhook of a webhook line is not an object. The parameter is data.webhook.', 'Send an object with source, type, headers and body.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::InvalidParameterFormat, 'The property <property> must be a text of at most 250 characters.', 'source or type of the webhook is an object or a list. The parameter is data.webhook.source or data.webhook.type.', 'Send a text of at most 250 characters.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::InvalidParameter, 'The property <property> must be a text of at most 250 characters.', 'source or type of the webhook is longer than 250 characters. The parameter is data.webhook.source or data.webhook.type.', 'Send a text of at most 250 characters.');
        exit(true);
    end;

    procedure GetEffect(var Effect: JsonObject): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
        Preconditions: JsonArray;
    begin
        Effect := Parts.Effect('read', 'Changes nothing and starts no playbook.', true, '', Preconditions);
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
        Parts.Related(Related, 'Orchestrator.EventSetup.Set', 'Use this to change the line.');
        exit(true);
    end;

    procedure GetWorkflow(var Workflow: JsonObject): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Steps: JsonArray;
    begin
        Steps.Add(ContractMgt.WorkflowStep('Orchestrator.EventSetup.Set', 'Create or change the line.'));
        Steps.Add(ContractMgt.WorkflowStep('Orchestrator.Event.Preview', 'Check the request.'));
        Workflow.Add('steps', Steps);
        exit(true);
    end;

    procedure GetExamples(var Examples: JsonArray): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
    begin
        Parts.Example(Examples, 'Preview a line', '{"type":"Orchestrator.Event.Preview","data":{"code":"SHPT-DESADV","days":30}}', '{"status":"Success","code":"SHPT-DESADV","event":"SalesShipmentPosted","matches":true,"matchingRecords":3,"history":{"days":30,"available":true,"method":"createdRecords","count":1},"actualRuns":0}');
        exit(true);
    end;

    procedure GetOverview(var Overview: Text): Boolean
    begin
        Overview := 'One sample record, the request built from it by the code of a real run, the number of matching records and the history. No event log exists: where nothing keeps a creation time the history is not available, never 0.';
        exit(true);
    end;

    procedure GetNotes(var Notes: Text): Boolean
    var
        NotesText: TextBuilder;
    begin
        NotesText.AppendLine('No values from before a change are invented: a preview of a modified, deleted or renamed record shows the record as it is now. A Document Sent line without a document runs for every document in the list: matchingRecords counts all of them and the sample is one of the newest, named in data.documentType. An event of another app (group other) gives its own sample, or none, and its history is never available.');
        NotesText.AppendLine('');
        NotesText.AppendLine('The customer in data.customerNo of a sent posted shipment (Document Sent) depends on how it is sent:');
        NotesText.AppendLine('');
        NotesText.AppendLine('| How it is sent | Customer in the event |');
        NotesText.AppendLine('|---|---|');
        NotesText.AppendLine('| Post and Send on the sales order | Sell-to |');
        NotesText.AppendLine('| Send on the posted shipment | Bill-to |');
        NotesText.AppendLine('');
        NotesText.Append('The preview shows the bill-to customer. When the two customers differ, the answer has note, which names both.');
        Notes := NotesText.ToText();
        exit(true);
    end;

    procedure GetMessageDirection(): Enum "Msg Direction ori"
    begin
        exit("Msg Direction ori"::Outbound);
    end;

    procedure ExecuteBifrostTask(var Argument: Record "Message Argument ori")
    var
        Handler: Codeunit "Event Msg Handler ori";
    begin
        Argument.AssertVersion1();
        Argument.AssertIsLicensed();
        Handler.ExecutePreview(Argument);
    end;
}
