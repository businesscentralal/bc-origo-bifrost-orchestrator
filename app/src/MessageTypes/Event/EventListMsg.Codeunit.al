/// <summary>
/// Implements the Orchestrator.Event.List message type.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

codeunit 10035112 "Event List Msg ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori"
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
        DescriptionLbl: Label 'List the events that can start a playbook.', Comment = 'is-IS=Lista atburðina sem geta ræst keðju.';
    begin
        exit(DescriptionLbl);
    end;

    procedure GetKeywords(): Text
    var
        KeywordsLbl: Label 'playbook events, event list, trigger playbook, when posted, webhook, approval, record changed', Comment = 'is-IS=keðjuatburðir, listi atburða, ræsa keðju, við bókun, vefkrókur, samþykkt, færslu breytt';
    begin
        exit(KeywordsLbl);
    end;

    procedure GetSelectionDescription(): Text
    var
        SelectionLbl: Label 'List the events that can start a playbook, with their values, table and run modes. Reads only. Use it first to choose an event.', Comment = 'is-IS=Lista atburði sem geta ræst keðju, með gildum, töflu og keyrsluháttum. Les aðeins. Notaðu fyrst til að velja atburð.';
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
    begin
        // The type takes no parameter; an empty list says so.
        Clear(Parameters);
        exit(true);
    end;

    procedure GetResponse(var Response: JsonObject): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
        Fields: JsonArray;
    begin
        Parts.AddResponseField(Fields, 'status', 'string', 'Success.');
        Parts.AddResponseField(Fields, 'count', 'integer', 'Number of events.');
        Parts.AddResponseField(Fields, 'events', 'array', 'Per event: event, caption, group, syncAllowed, syncRequired, tableNo, tableName, values (name, type, description).');
        Response := Parts.Response(Fields, 'application/json');
        exit(true);
    end;

    procedure GetErrors(var Errors: JsonArray): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
    begin
        Parts.AddRuntimeError(Errors, 'The call fails, for example because an installed app''s event cannot describe itself.', 'Read the error text and report it to an administrator.');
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
        Parts.Related(Related, 'Orchestrator.EventSetup.Set', 'Use this to create or change a line for the chosen event.');
        exit(true);
    end;

    procedure GetWorkflow(var Workflow: JsonObject): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Steps: JsonArray;
    begin
        Steps.Add(ContractMgt.WorkflowStep('Orchestrator.Event.List', 'Choose the event.'));
        Steps.Add(ContractMgt.WorkflowStep('Orchestrator.EventSetup.Set', 'Create the line.'));
        Steps.Add(ContractMgt.WorkflowStep('Orchestrator.Event.Preview', 'Check what the line would send.'));
        Workflow.Add('steps', Steps);
        exit(true);
    end;

    procedure GetExamples(var Examples: JsonArray): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
    begin
        Parts.Example(Examples, 'List the events', '{"type":"Orchestrator.Event.List"}', '{"status":"Success","count":1,"events":[{"event":"SalesShipmentPosted","group":"postedDocument","syncAllowed":false,"syncRequired":false,"tableNo":110,"tableName":"Sales Shipment Header"}]}');
        exit(true);
    end;

    procedure GetOverview(var Overview: Text): Boolean
    begin
        Overview := 'Lists every installed event that can start a playbook. Help.Orchestrator.Get explains what an event is, the filter, parameters, Sync and Async, the limits, and has one example for each group.';
        exit(true);
    end;

    procedure GetNotes(var Notes: Text): Boolean
    begin
        Notes := 'The groups are webhook, documentSent, postedDocument, releasedAndReopened, approval, recordChange and documentCheck. An event of another app has the group other. A record event has no table until the line has one in its settings.';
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
        Handler.ExecuteList(Argument);
    end;
}
