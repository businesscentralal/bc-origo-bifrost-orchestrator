/// <summary>
/// Implements the Orchestrator.EventSetup.Get message type.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

codeunit 10035113 "Event Setup Get Msg ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori"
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
        DescriptionLbl: Label 'Read the playbook event lines.', Comment = 'is-IS=Lesa atburðalínur keðja.';
    begin
        exit(DescriptionLbl);
    end;

    procedure GetKeywords(): Text
    var
        KeywordsLbl: Label 'event setup, event line, read playbook event, why does the playbook not start', Comment = 'is-IS=uppsetning atburða, atburðalína, lesa keðjuatburð, af hverju ræsist keðjan ekki';
    begin
        exit(KeywordsLbl);
    end;

    procedure GetSelectionDescription(): Text
    var
        SelectionLbl: Label 'Read playbook event lines with their filter, settings, parameters and what stops a line from being turned on. Reads only.', Comment = 'is-IS=Lesa atburðalínur keðja með síu, stillingum, færibreytum og því sem hindrar virkjun. Les aðeins.';
    begin
        exit(SelectionLbl);
    end;

    procedure GetEnvelope(var Envelope: JsonObject): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
    begin
        Envelope := Parts.NoSubjectEnvelope(false, 'application/json');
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
        Parameters.Add(ContractMgt.Parameter('code', 'string', false, 'Code of one line. Without it every line is returned.'));
        exit(true);
    end;

    procedure GetResponse(var Response: JsonObject): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
        Fields: JsonArray;
    begin
        Parts.AddResponseField(Fields, 'status', 'string', 'Success.');
        Parts.AddResponseField(Fields, 'count', 'integer', 'Number of lines.');
        Parts.AddResponseField(Fields, 'lines', 'array', 'Per line: code, description, enabled, event, playbookCode, runMode, tableView, sendParametersOnly, delaySeconds, ifCheckCannotRun, settings, parameters, readyToEnable, problem.');
        Response := Parts.Response(Fields, 'application/json');
        exit(true);
    end;

    procedure GetErrors(var Errors: JsonArray): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
    begin
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::PermissionDenied, 'You do not have permission to read the table Playbook Event Document.', 'The answer includes a line with the event Document Sent, and the caller cannot read its settings. Without data.code this refuses the whole list.', 'Ask for the permission set Bifrost Event Admin.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::MissingParameter, 'Send the code of the event line in data.code.', 'data.code is null, empty or blank. Without the property the answer lists every line.', 'Call without data to list the lines.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::InvalidParameterFormat, 'The property code must be a text of at most 20 characters.', 'data.code is an object or a list.', 'Call without data to list the lines.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::InvalidParameter, 'The code of an event line has at most 20 characters.', 'data.code is longer than 20 characters.', 'Correct data.code and send the call again.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::RecordNotFound, 'There is no event line with the code <code>.', 'data.code names no line.', 'Call without data to list the lines.');
        exit(true);
    end;

    procedure GetEffect(var Effect: JsonObject): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
        Preconditions: JsonArray;
    begin
        Effect := Parts.Effect('read', 'Changes nothing.', true, '', Preconditions);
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
        Parts.Related(Related, 'Orchestrator.EventSetup.Set', 'Use this to change a line.');
        exit(true);
    end;

    procedure GetWorkflow(var Workflow: JsonObject): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Steps: JsonArray;
    begin
        Steps.Add(ContractMgt.WorkflowStep('Orchestrator.EventSetup.Get', 'Read the line.'));
        Steps.Add(ContractMgt.WorkflowStep('Orchestrator.EventSetup.Set', 'Correct what problem names.'));
        Workflow.Add('steps', Steps);
        exit(true);
    end;

    procedure GetExamples(var Examples: JsonArray): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
    begin
        Parts.Example(Examples, 'Read one line', '{"type":"Orchestrator.EventSetup.Get","data":{"code":"SHPT-DESADV"}}', '{"status":"Success","count":1,"lines":[{"code":"SHPT-DESADV","enabled":false,"event":"SalesShipmentPosted","playbookCode":"DESADV","readyToEnable":true}]}');
        exit(true);
    end;

    procedure GetOverview(var Overview: Text): Boolean
    begin
        Overview := 'Reads the event lines. readyToEnable and problem show the result of the checks that run when a person turns the line on.';
        exit(true);
    end;

    procedure GetNotes(var Notes: Text): Boolean
    begin
        Notes := 'tableView is stored with field numbers, so it does not depend on the language.';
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
        Handler.ExecuteGet(Argument);
    end;
}
