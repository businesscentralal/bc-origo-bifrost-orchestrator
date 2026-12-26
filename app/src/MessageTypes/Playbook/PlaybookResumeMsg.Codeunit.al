namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

/// <summary>Confirms or rejects a waiting run as its starter.</summary>
codeunit 10035120 "Playbook Resume Msg ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori"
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
        DescriptionTxt: Label 'Confirm or reject a waiting playbook run.', Comment = 'is-IS=Staðfesta eða hafna keðjukeyrslu sem bíður.';
    begin
        exit(DescriptionTxt);
    end;

    procedure GetKeywords(): Text
    var
        KeywordsTxt: Label 'playbook, confirmation, waiting run, files', Comment = 'is-IS=keðja, staðfesting, keyrsla í bið, skrár';
    begin
        exit(KeywordsTxt);
    end;

    procedure GetSelectionDescription(): Text
    begin
        exit(GetDescription());
    end;

    procedure GetEnvelope(var Envelope: JsonObject): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
        Forms: List of [Text];
    begin
        Forms.Add('instanceId');
        Envelope := Parts.Envelope(Forms, 'Run GUID in data.instanceId.', true);
        exit(true);
    end;

    procedure GetTarget(var Target: JsonArray): Boolean
    begin
        exit(false);
    end;

    procedure GetWorkflow(var Workflow: JsonObject): Boolean
    begin
        Workflow.Add('text', 'Run CONFIRM-FILES, inspect GetRun, then call Resume directly as the starter.');
        exit(true);
    end;

    procedure GetExamples(var Examples: JsonArray): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
    begin
        Parts.Example(Examples, 'Inspect a prepared run', '{"type":"Orchestrator.Playbook.GetRun","data":{"instanceId":"<guid>","include":["files"]}}', '{"status":"Success","playbookStatus":"Waiting for Confirmation","files":[]}');
        Parts.Example(Examples, 'Confirm directly', '{"type":"Orchestrator.Playbook.Resume","data":{"instanceId":"<guid>","decision":"confirm","background":false}}', '{"status":"Success","playbookStatus":"Completed"}');
        exit(true);
    end;

    /// <summary>Returns the published direction.</summary>
    procedure GetMessageDirection(): Enum "Msg Direction ori"
    begin
        exit("Msg Direction ori"::Inbound);
    end;

    /// <summary>Calls the shared confirmation handler.</summary>
    procedure ExecuteBifrostTask(var Argument: Record "Message Argument ori")
    var
        Handler: Codeunit "Playbook Confirm Handler ori";
    begin
        Argument.AssertVersion1();
        Argument.AssertIsLicensed();
        Handler.ExecuteResume(Argument);
    end;

    procedure GetOverview(var Overview: Text): Boolean
    begin
        Overview := OverviewTok;
        exit(true);
    end;

    procedure GetParameters(var Parameters: JsonArray): Boolean
    var
        Contract: Codeunit "Msg Contract Mgt ori";
    begin
        Parameters.Add(Contract.Parameter('instanceId', 'string', true, 'Run GUID.'));
        Parameters.Add(Contract.Parameter('decision', 'string', true, 'confirm or reject; no default.'));
        Parameters.Add(Contract.Parameter('reason', 'string', false, 'Audit reason, at most 2048 characters.'));
        Parameters.Add(Contract.Parameter('background', 'boolean', false, 'Continue as the starter in a booked job; default false. Without job permission true is refused before recording an answer.'));
        exit(true);
    end;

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
        Response := Parts.Response(Fields, 'text/json');
        exit(true);
    end;

    procedure GetErrors(var Errors: JsonArray): Boolean
    var
        Contract: Codeunit "Msg Contract Mgt ori";
    begin
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::PreconditionFailed, 'Request refused.', 'Unknown or foreign run, invalid parameters, expired wait, already answered, changed steps or forbidden invocation context.', 'Read GetRun as the starter and call Resume directly, outside a playbook step or background session.'));
        exit(true);
    end;

    procedure GetEffect(var Effect: JsonObject): Boolean
    begin
        Effect.Add('effect', 'irreversible');
        Effect.Add('idempotent', false);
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
        Parts.Related(Related, 'Orchestrator.Playbook.Run', 'Start a playbook.');
        Parts.Related(Related, 'Orchestrator.Playbook.GetRun', 'Inspect and answer a waiting run.');
        exit(true);
    end;

    procedure GetNotes(var Notes: Text): Boolean
    begin
        Notes := NotesTok;
        exit(true);
    end;

    var
        OverviewTok: Label 'Confirms or rejects a waiting run as its starter.', Locked = true;
        NotesTok: Label 'Only the starter may confirm, including an AI agent signed in as that user. Job queue runs belong to the user of the entry. Resume is refused in playbook steps and background sessions; call directly. background true records the answer before booking the continuation as that starter. Run-log users may reject for others only with BIFROST PlaybRej ori; they never see another starter''s workspace. Named staged files belong to the waiting run, then return with identical bytes and Source Orchestrator; their new IDs replace all GUID forms throughout saved state. MCP blob references are not kept alive. Default expiry is 24 hours; maximum 30 days. GetRun only reads and reports expiry without changing the run. Waiting files are unreadable after expiry until the next answer attempt or watchdog deletes them. Deleting a run also deletes its saved state and files; a configured retention rule may delete a run before its confirmation expires. No later step runs on rejection or expiry. A lost continuation session is failed and never replayed automatically.', Locked = true;
}
