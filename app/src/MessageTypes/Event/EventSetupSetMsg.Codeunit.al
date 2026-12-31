/// <summary>
/// Implements the Orchestrator.EventSetup.Set message type.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

codeunit 10035114 "Event Setup Set Msg ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori"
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
        DescriptionLbl: Label 'Create or change a playbook event line. It cannot turn the line on.', Comment = 'is-IS=Stofna eða breyta atburðalínu keðju. Getur ekki virkjað línuna.';
    begin
        exit(DescriptionLbl);
    end;

    procedure GetKeywords(): Text
    var
        KeywordsLbl: Label 'set up event, create event line, run playbook when posted, turn off event, send when shipped', Comment = 'is-IS=setja upp atburð, stofna atburðalínu, keyra keðju við bókun, slökkva á atburði, senda við afhendingu';
    begin
        exit(KeywordsLbl);
    end;

    procedure GetSelectionDescription(): Text
    var
        SelectionLbl: Label 'Create or change a playbook event line, or turn it off. Writes setup. It never turns a line on and never deletes one: a person turns it on.', Comment = 'is-IS=Stofna eða breyta atburðalínu keðju eða slökkva á henni. Skrifar uppsetningu. Virkjar aldrei og eyðir aldrei línu: notandi virkjar hana.';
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
        Parameters.Add(ContractMgt.Parameter('code', 'string', true, 'Code of the line, at most 20 characters. A new code creates the line.'));
        Parameters.Add(ContractMgt.Parameter('description', 'string', false, 'Description, at most 100 characters.'));
        Parameters.Add(ContractMgt.Parameter('event', 'string', false, 'Event name from Orchestrator.Event.List.'));
        Parameters.Add(ContractMgt.Parameter('playbookCode', 'string', false, 'Code of an existing playbook.'));
        Parameters.Add(ContractMgt.Parameter('runMode', 'string', false, 'Async or Sync.'));
        Parameters.Add(ContractMgt.Parameter('tableView', 'string', false, 'Filter on the table of the event, for example WHERE(Sell-to Customer No.=CONST(10000)).'));
        Parameters.Add(ContractMgt.Parameter('sendParametersOnly', 'boolean', false, 'Send only the parameters to the playbook.'));
        Parameters.Add(ContractMgt.Parameter('delaySeconds', 'integer', false, '0 to 86400.'));
        Parameters.Add(ContractMgt.Parameter('ifCheckCannotRun', 'string', false, 'Stop or Continue. Used by a Sync line.'));
        Parameters.Add(ContractMgt.Parameter('enabled', 'boolean', false, 'Only false. true is refused.'));
        Parameters.Add(ContractMgt.Parameter('parameters', 'array', false, 'Replaces every parameter. Each item: name, type (Text, Number, Boolean, FromEvent), value.'));
        Parameters.Add(ContractMgt.Parameter('settings', 'object', false, 'Event settings. Webhook: source, type. Document Sent: document, sendingProfileCode. Record events: tableNo, startsToMatch, fields (field numbers). Event of another app: the settings its app defines.'));
        exit(true);
    end;

    procedure GetResponse(var Response: JsonObject): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
        Fields: JsonArray;
    begin
        Parts.AddResponseField(Fields, 'status', 'string', 'Success.');
        Parts.AddResponseField(Fields, 'created', 'boolean', 'True when the line was new.');
        Parts.AddResponseField(Fields, 'line', 'object', 'The line as Orchestrator.EventSetup.Get returns it.');
        Parts.AddResponseField(Fields, 'nextStep', 'string', 'What the user must do to turn the line on (translated).');
        Response := Parts.Response(Fields, 'application/json');
        exit(true);
    end;

    procedure GetErrors(var Errors: JsonArray): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
    begin
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::PermissionDenied, 'You do not have permission to set up playbook events.', 'The caller cannot write event lines.', 'Ask for the permission set Bifrost Event Admin.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::PreconditionFailed, 'An event line cannot be turned on through a message. A person turns it on.', 'data.enabled is true.', 'Leave enabled out and ask the user to turn the line on in Bifrost Playbook Events (from Bifrost Playbooks, action Playbook Events).');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::MissingParameter, 'Send the code of the event line in data.code.', 'data.code is missing, null or empty.', 'Send a code. Call Orchestrator.EventSetup.Get without data to list the lines.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::InvalidParameter, 'Unknown property <name>.', 'data has a property the type does not know.', 'Send only the listed properties.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::RecordNotFound, 'The playbook <code> does not exist.', 'data.playbookCode names no playbook.', 'Create the playbook first.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::PreconditionFailed, 'The event of line <code> has no settings.', 'data.settings is sent for an event that has none. The parameter is data.settings.', 'Leave settings out. Nothing is saved.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::InvalidParameter, 'The value <value> of <property> is not allowed. Allowed: <values>.', 'event, runMode, ifCheckCannotRun, document or type has a value that is not in the list.', 'Send one of the values in expected. The answer names the parameter. Nothing is saved.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::InvalidParameterFormat, 'The property <property> must be <type>.', 'A property has the wrong JSON type, or its text cannot be read as that type.', 'Send the shape in expected. The answer names the parameter as data.<name>. Nothing is saved.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::InvalidParameter, 'The property <property> must be <type> <limit>.', 'A text is too long, or a whole number is outside its range.', 'Send a value within the limit in expected. Nothing is saved.');
        exit(true);
    end;

    procedure GetEffect(var Effect: JsonObject): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
        Preconditions: JsonArray;
    begin
        Effect := Parts.Effect('write', 'Creates or changes one event line, its settings and parameters, or turns it off. A changed line that was on is turned off.', true, '', Preconditions);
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
        Parts.Related(Related, 'Orchestrator.Event.Preview', 'Use this to see what the line would send.');
        exit(true);
    end;

    procedure GetWorkflow(var Workflow: JsonObject): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Steps: JsonArray;
    begin
        Steps.Add(ContractMgt.WorkflowStep('Orchestrator.Event.List', 'Choose the event.'));
        Steps.Add(ContractMgt.WorkflowStep('Orchestrator.EventSetup.Set', 'Create the line.'));
        Steps.Add(ContractMgt.WorkflowStep('Orchestrator.Event.Preview', 'Check the request and the number of matching records.'));
        Workflow.Add('steps', Steps);
        exit(true);
    end;

    procedure GetExamples(var Examples: JsonArray): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
    begin
        Parts.Example(Examples, 'Send every posted shipment of one customer to a playbook', '{"type":"Orchestrator.EventSetup.Set","data":{"code":"SHPT-DESADV","event":"SalesShipmentPosted","playbookCode":"DESADV","tableView":"WHERE(Sell-to Customer No.=CONST(10000))","parameters":[{"name":"shipmentNo","type":"FromEvent","value":"@data.primaryKey.No_"}]}}', '{"status":"Success","created":true,"nextStep":"Ask the user to open Bifrost Playbook Events, check line SHPT-DESADV and turn on Enabled."}');
        exit(true);
    end;

    procedure GetOverview(var Overview: Text): Boolean
    begin
        Overview := 'Creates or changes one event line with the same checks as the pages. A person turns the line on in the page Bifrost Playbook Events (from Bifrost Playbooks, action Playbook Events).';
        exit(true);
    end;

    procedure GetNotes(var Notes: Text): Boolean
    begin
        Notes := 'A value that a check refuses is returned as an error and nothing of the call is saved. Properties left out keep their value. A changed event removes the settings and the filter of the old one. There is no delete.';
        exit(true);
    end;

    procedure GetMessageDirection(): Enum "Msg Direction ori"
    begin
        exit("Msg Direction ori"::Inbound);
    end;

    procedure ExecuteBifrostTask(var Argument: Record "Message Argument ori")
    var
        Handler: Codeunit "Event Msg Handler ori";
    begin
        Argument.AssertVersion1();
        Argument.AssertIsLicensed();
        Handler.ExecuteSet(Argument);
    end;
}
