namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

/// <summary>Changes lines in the editable list of the caller's own run while it waits for confirmation (#560).</summary>
codeunit 10035133 "Playbook UpdateRun Msg ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori"
{
    Access = Internal;

    /// <summary>Enables the message type.</summary>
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
        DescriptionTxt: Label 'Change prepared lines of a playbook run that waits for confirmation.', Comment = 'is-IS=Breyta tilbúnum línum keðjukeyrslu sem bíður staðfestingar.';
    begin
        exit(DescriptionTxt);
    end;

    /// <summary>Returns translated discovery keywords.</summary>
    procedure GetKeywords(): Text
    var
        KeywordsTxt: Label 'playbook, confirmation, waiting run, change lines, mapping, editable list', Comment = 'is-IS=keðja, staðfesting, keyrsla í bið, breyta línum, vörpun, breytanlegur listi';
    begin
        exit(KeywordsTxt);
    end;

    /// <summary>Explains when to select this operation.</summary>
    procedure GetSelectionDescription(): Text
    var
        SelectionTxt: Label 'Correct the lines your own run has prepared, such as the accounts of a mapped invoice, before it is confirmed. Only the properties the playbook allows can change. The run keeps waiting; use Resume to answer.', Comment = 'is-IS=Leiðrétta línur sem eigin keyrsla hefur undirbúið, til dæmis fjárhagslykla á vörpuðum reikningi, áður en hún er staðfest. Aðeins er hægt að breyta þeim eigindum sem keðjan leyfir. Keyrslan bíður áfram; notaðu Resume til að svara.';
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

    /// <summary>Describes reading, changing and confirming.</summary>
    procedure GetWorkflow(var Workflow: JsonObject): Boolean
    var
        Steps: JsonArray;
    begin
        AddWorkflowStep(Steps, 'Orchestrator.Playbook.GetRun', 'Read editable: the version, the lines and the properties that may change.');
        AddWorkflowStep(Steps, 'Orchestrator.Playbook.UpdateRun', 'Send that version and only the changed lines. Repeat with the new version when more must change.');
        AddWorkflowStep(Steps, 'Orchestrator.Playbook.Resume', 'Confirm with the version from the last answer, or reject.');
        Workflow.Add('steps', Steps);
        exit(true);
    end;

    local procedure AddWorkflowStep(var Steps: JsonArray; TypeName: Text; Purpose: Text)
    var
        Step: JsonObject;
    begin
        Step.Add('messageType', TypeName);
        Step.Add('purpose', Purpose);
        Steps.Add(Step);
    end;

    /// <summary>Returns examples of this message type.</summary>
    procedure GetExamples(var Examples: JsonArray): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
    begin
        Parts.Example(Examples, 'Change two mapped invoice lines before the run is confirmed',
            '{"type":"Orchestrator.Playbook.UpdateRun","data":{"instanceId":"<guid>","version":1,"lines":[{"lineNo":10000,"accountNo":"8110"},{"lineNo":20000,"accountNo":"8120","dimensionCode":"SALES"}]}}',
            '{"status":"Success","instanceId":"<guid>","playbookStatus":"Waiting for Confirmation","version":2,"changedLines":2,"removedLines":0,"remaining":3}');
        Parts.Example(Examples, 'Take two payments out before the file is confirmed',
            '{"type":"Orchestrator.Playbook.UpdateRun","data":{"instanceId":"<guid>","version":1,"remove":[20000,40000]}}',
            '{"status":"Success","instanceId":"<guid>","playbookStatus":"Waiting for Confirmation","version":2,"changedLines":0,"removedLines":2,"remaining":3}');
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
        Handler.ExecuteUpdateRun(Argument);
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
        Parameters.Add(Contract.Parameter('instanceId', 'string', true, 'Run GUID. Only a run you started.'));
        Parameters.Add(Contract.Parameter('version', 'integer', true, 'version in editable of Orchestrator.Playbook.GetRun, or in the last answer of this message type. An older version is refused.'));
        Parameters.Add(Contract.Parameter('lines', 'array', false, 'lines or remove is required. Only the changed lines, at least one when sent. Each is an object with the line key (lineKey in editable) and one or more of the properties that may change (properties in editable), for example {"lineNo":10000,"accountNo":"8110"}. A value is a text of at most 2048 characters, a number or true/false, and keeps the type of the original value. Where the original is null or missing, any of the three is accepted. null, an object and a list are refused. Where the original of the summed property is null or missing, only a number is accepted.'));
        Parameters.Add(Contract.Parameter('remove', 'array', false, 'lines or remove is required. The complete list of line keys that are taken out, for example [20000,40000], on a step with Lines May Be Removed. Left out keeps what is removed, a shorter list puts lines back and [] puts all back. Before sending it, read all pages of editable.removed, because a key that is left out puts that line back. A line that is or becomes removed cannot be changed in the same call. Lines can never be added.'));
        exit(true);
    end;

    /// <summary>Describes the answer.</summary>
    procedure GetResponse(var Response: JsonObject): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
        Fields: JsonArray;
    begin
        Parts.AddResponseField(Fields, 'instanceId', 'string', 'Run ID.');
        Parts.AddResponseField(Fields, 'playbookStatus', 'string', 'Waiting for Confirmation: the run keeps waiting.');
        Parts.AddResponseField(Fields, 'version', 'integer', 'The version of the lines now. Send it with the next UpdateRun or with Resume. Unchanged when no value was different.');
        Parts.AddResponseField(Fields, 'changedLines', 'integer', 'Lines in which at least one value changed. A value equal to the current value is accepted and is not a change.');
        Parts.AddResponseField(Fields, 'removedLines', 'integer', 'Lines that are out now. Read the keys with GetRun.');
        Parts.AddResponseField(Fields, 'remaining', 'integer', 'Lines that are left.');
        Response := Parts.Response(Fields, 'text/json');
        exit(true);
    end;

    /// <summary>Describes refusals and actionable remedies.</summary>
    procedure GetErrors(var Errors: JsonArray): Boolean
    var
        Contract: Codeunit "Msg Contract Mgt ori";
    begin
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::PreconditionFailed, 'The version is refused (parameter version).', 'version is missing or not a whole number, or the lines have changed since that version.', 'Read editable with Orchestrator.Playbook.GetRun and send the call again with its version.'));
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::PreconditionFailed, 'The removal is refused (parameter remove).', 'The step does not allow removal (also for []), remove is not a list, a key is not a text or a whole number, is unknown or is sent twice.', 'Nothing was changed. Correct the list and send the whole call again.'));
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::PreconditionFailed, 'Neither lines nor remove was sent (parameter lines, remove).', 'Both are left out.', 'Send lines, remove or both.'));
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::PreconditionFailed, 'A line is refused (parameter lines). The message names the line and the property.', 'lines is empty, an entry has no line key, the line does not exist, the same line is sent twice, a line names no property, the property may not change, the line is or becomes removed, or the value is null, an object, a list, of another type than the original, longer than 2048 characters or the text [redacted].', 'Nothing was changed. Correct the entry and send the whole call again.'));
        Errors.Add(Contract.ErrorEntry("Bifrost Error Code ori"::PreconditionFailed, 'The run is refused (parameter instanceId).', 'The run is unknown, was started by another user, does not wait for confirmation, has expired, has no editable list, or its playbook changed while it waited; or the call comes from a playbook step or a background session.', 'Read the run with Orchestrator.Playbook.GetRun as its starter, and call UpdateRun directly.'));
        exit(true);
    end;

    /// <summary>Declares a write that changes only the saved run.</summary>
    procedure GetEffect(var Effect: JsonObject): Boolean
    begin
        Effect.Add('effect', 'write');
        Effect.Add('changes', 'The copy of the list that is saved with the waiting run, and its log row. The original list, business records and the time when the run expires are not changed.');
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
        Parts.Related(Related, 'Orchestrator.Playbook.GetRun', 'Read the lines, the version and what has changed.');
        Parts.Related(Related, 'Orchestrator.Playbook.Resume', 'Confirm the version you have seen, or reject.');
        exit(true);
    end;

    /// <summary>Explains the rules of an update.</summary>
    procedure GetNotes(var Notes: Text): Boolean
    begin
        Notes := NotesTok;
        exit(true);
    end;

    var
        OverviewTok: Label 'Change lines that your own playbook run has prepared, while it waits for confirmation. The confirmation step names one list and the properties that may change; everything else is protected. An update is all or nothing, gives the list a new version, and can be repeated.', Locked = true;
        NotesTok: Label 'The list is copied when the run stops, so the original stays unchanged where it was. After the confirmation later steps read the changed list at @<step>.data. A changed value is data: @10.x, @_who and {{...}} are used as that text and are never filled in. Lines cannot be added. On a step with Lines May Be Removed, remove takes lines out and puts them back; with every line removed Resume refuses to confirm. Later steps read the lines that are left at @<step>.data and the removed ones, with their current values, at @<step>.removed. When the list is in a staged file (Editable File), confirming makes a new file with the lines that are left and the changed values; name, content type and every other value stay the same, and a file without changes keeps its exact bytes. In a changed file spaces, escapes and the way a number is written may differ, and a number with more than about 15 significant digits can lose digits, also in a line that was not changed (a number written with two zero decimals, such as 1500.00, comes back with one, and a number with 20 significant digits keeps 17), so write such values as text. A count or a total elsewhere in the file is not recalculated. A changed value in a file is not written back to the record it came from: a removed payment keeps its journal line and comes with the next export. The number of lines has no limit; the suggested largest number is 10,000 lines in a file and 5,000 lines in a workspace list. Example for payments: Editable File @20.stagingId, Editable List rows, Line Key JournalLineId, Lines May Be Removed, Shown Properties RecipientName,Kennitala,Bank,Ledger,AccountNo,Amount,DueDate,Reference, Total Property Amount. The first of two updates from the same version wins and the other is refused; the same applies to an update and a confirmation at the same time. An update does not move the time when the confirmation expires, and an expired run is refused and left as it is. The run log keeps the original list and every change with who and when. In Business Central the same lines are changed on the page Prepared Lines, by the starter or by a user with the permission set Bifrost Confirm Prepared Runs. A later step should check that new accounts and dimensions exist before it posts or creates anything. When it is fine to have a document before the confirmation, a draft document that the user corrects is the better choice.', Locked = true;
}
