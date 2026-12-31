namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

/// <summary>Confirms or rejects a waiting run as its starter.</summary>
codeunit 10035120 "Playbook Resume Msg ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori"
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
        DescriptionTxt: Label 'Confirm or reject a waiting playbook run.', Comment = 'is-IS=Staðfesta eða hafna keðjukeyrslu sem bíður.';
    begin
        exit(DescriptionTxt);
    end;

    /// <summary>Returns translated discovery keywords.</summary>
    procedure GetKeywords(): Text
    var
        KeywordsTxt: Label 'playbook, confirmation, waiting run, files', Comment = 'is-IS=keðja, staðfesting, keyrsla í bið, skrár';
    begin
        exit(KeywordsTxt);
    end;

    /// <summary>Explains when to select this operation.</summary>
    procedure GetSelectionDescription(): Text
    var
        SelectionTxt: Label 'Answer your own waiting confirmation once and continue the same run, or reject it without later steps. Use GetRun to inspect the prepared data first.', Comment = 'is-IS=Svara eigin staðfestingu einu sinni og halda sömu keyrslu áfram eða hafna henni án síðari skrefa. Notaðu GetRun til að skoða tilbúin gögn fyrst.';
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
        Parts.Example(Examples, 'Confirm directly', '{"type":"Orchestrator.Playbook.Resume","data":{"instanceId":"<guid>","decision":"confirm","background":false}}', '{"status":"Success","playbookStatus":"Completed"}');
        Parts.Example(Examples, 'Confirm with an answer to the question of the step', '{"type":"Orchestrator.Playbook.Resume","data":{"instanceId":"<guid>","decision":"confirm","answer":{"plate":"AB123"}}}', '{"status":"Success","playbookStatus":"Completed"}');
        Parts.Example(Examples, 'Confirm the version of the prepared lines you have seen', '{"type":"Orchestrator.Playbook.Resume","data":{"instanceId":"<guid>","decision":"confirm","version":2}}', '{"status":"Success","playbookStatus":"Completed"}');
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
        Parameters.Add(Contract.Parameter('decision', 'string', true, 'confirm or reject; no default.'));
        Parameters.Add(Contract.Parameter('reason', 'string', false, 'Audit reason, at most 2048 characters.'));
        Parameters.Add(Contract.Parameter('answer', 'object', false, 'The answer to the question of the step, for example {"plate":"AB123"}. The one name is name in question of Orchestrator.Playbook.GetRun, compared with upper and lower case; the value is text of at most 250 characters. Left out, null, {} and an empty text mean no answer. Only with confirm, and only when the step asks a question.'));
        Parameters.Add(Contract.Parameter('version', 'integer', false, 'The version of the lines you have seen: version in editable of Orchestrator.Playbook.GetRun, or in the answer of Orchestrator.Playbook.UpdateRun. Required with confirm when the step has an editable list, refused when it has none, and ignored with reject.'));
        Parameters.Add(Contract.Parameter('background', 'boolean', false, 'Continue as the starter in a booked job; default false. Without job permission true is refused before recording an answer. True is also refused while setup mode is on and a later step can run or preview a copy mapping: call again with false.'));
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
        Response := Parts.Response(Fields, 'text/json');
        exit(true);
    end;

    /// <summary>Describes refusals and actionable remedies.</summary>
    procedure GetErrors(var Errors: JsonArray): Boolean
    var
        Contract: Codeunit "Msg Contract Mgt ori";
    begin
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::PreconditionFailed, 'The answer is refused (parameter answer).', 'A required value is missing, the value is not one of the choices and another value is not allowed, it does not match the pattern or has more than 250 characters, the name is unknown, the value is not text, the step asks no question, or answer is sent with reject.', 'The run still waits. Read question with Orchestrator.Playbook.GetRun and call Resume again.'));
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::PreconditionFailed, 'The version is refused (parameter version).', 'The step has an editable list and version is missing, not a whole number or older than the lines; or version is sent for a step without an editable list.', 'The run still waits. Read editable with Orchestrator.Playbook.GetRun and call Resume again with its version, or without version when there is no editable.'));
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::PreconditionFailed, 'Request refused.', 'Unknown or foreign run, invalid parameters, expired wait, already answered, changed steps or forbidden invocation context.', 'Read GetRun as the starter and call Resume directly, outside a playbook step or background session.'));
        exit(true);
    end;

    /// <summary>Declares read or irreversible continuation effects.</summary>
    procedure GetEffect(var Effect: JsonObject): Boolean
    begin
        Effect.Add('effect', 'irreversible');
        Effect.Add('changes', 'Records the answer once, restores or deletes held files, and may run later steps that send or post.');
        Effect.Add('idempotent', false);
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
        Parts.Related(Related, 'Orchestrator.Playbook.GetRun', 'Inspect a run and its prepared files.');
        Parts.Related(Related, 'Orchestrator.Playbook.UpdateRun', 'Change the prepared lines before you confirm.');
        exit(true);
    end;

    /// <summary>Explains ownership, retention and continuation rules.</summary>
    procedure GetNotes(var Notes: Text): Boolean
    begin
        Notes := NotesTok;
        exit(true);
    end;

    var
        OverviewTok: Label 'Confirm or reject a run you started after inspecting its prepared workspace and files with Orchestrator.Playbook.GetRun. Confirmation continues the same run and may send or post in later steps; rejection runs no later step.', Locked = true;
        NotesTok: Label 'Through the message type only the starter may confirm, including an AI agent signed in as that user. In Business Central a user with the permission set Bifrost Confirm Prepared Runs may also confirm, and the run then continues with that user''s rights. Job queue runs belong to the user of the entry. Resume is refused in playbook steps and background sessions; call directly. background true records the answer before booking the continuation as the user who confirmed. Copying data does not run in a background job while setup mode is on: when setup mode is on for the playbook source and an Orchestrator.CopyMapping.Run or Preview step can follow the confirmation, background true is refused, the run stays waiting and the run log continues it in the session. The same applies when the setup mode cannot be read. The copy step must not have Retry Until Done, and must not come after a step that tries again, because every later attempt runs in a job. On the run log, another user may reject with Bifrost Reject Prepared Runs or Bifrost Confirm Prepared Runs. The run card shows the masked workspace to the starter and to a user with Bifrost Confirm Prepared Runs. Named staged files belong to the waiting run, then return with identical bytes and Source Orchestrator; their new IDs replace all GUID forms throughout saved state. MCP blob references are not kept alive. Default expiry is 24 hours; maximum 30 days. GetRun only reads and reports expiry without changing the run. Waiting files are unreadable after expiry until the next answer attempt or watchdog deletes them. Deleting a run also deletes its saved state and files; run-log retention excludes runs waiting for confirmation. No later step runs on rejection or expiry. A lost continuation session is failed and never replayed automatically. When the step asks a question, send answer with confirm; a refused answer changes nothing and the run still waits. The first of two answers wins. Later steps read the value at @<step>.answer.<name>; it is used as text and never as a reference. When the step has an editable list, send version with confirm; when the lines changed after that version, the confirmation is refused and the run still waits. Version and answer are checked together. Later steps read the current list at @<step>.data, also when nobody changed it.', Locked = true;
}
