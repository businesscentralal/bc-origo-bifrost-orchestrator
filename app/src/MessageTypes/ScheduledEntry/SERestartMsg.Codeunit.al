/// <summary>
/// Implements the Orchestrator.Entry.Restart message type: restarts a failed or held
/// orchestrator entry by re-enqueuing it.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

codeunit 10035556 "SE Restart Msg ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori"
{
    Access = Internal;

    /// <summary>
    /// Determines whether this message type is enabled.
    /// </summary>
    /// <returns>True; this message type is always enabled.</returns>
    procedure IsEnabled(): Boolean
    begin
        exit(true);
    end;

    /// <summary>
    /// Returns the table ID used to filter records for this message type.
    /// </summary>
    /// <returns>Zero; this message type is not bound to a table.</returns>
    procedure GetFilterTableNo(): Integer
    begin
        exit(0);
    end;

    /// <summary>
    /// Returns a human-readable description of this message type.
    /// </summary>
    /// <returns>Description text.</returns>
    procedure GetDescription(): Text[250]
    var
        DescriptionLbl: Label 'Restart a failed or held orchestrator entry.', Comment = 'is-IS=Endurræsa áætlunarfærslu sem mistókst eða er í bið.';
    begin
        exit(DescriptionLbl);
    end;

    procedure GetKeywords(): Text
    var
        KeywordsLbl: Label 'restart orchestrator entry, retry entry, requeue entry, restart failed schedule', Comment = 'is-IS=endurræsa áætlunarfærslu, reyna færslu aftur, setja færslu aftur í bið, endurræsa bilaða áætlun';
    begin
        exit(KeywordsLbl);
    end;

    procedure GetSelectionDescription(): Text
    var
        SelectionLbl: Label 'Restart a failed or held orchestrator entry according to its retry policy. Writes. Use Orchestrator.Entry.Run for a one-time foreground run.', Comment = 'is-IS=Endurræstu bilaða eða stöðvaða áætlunarfærslu samkvæmt endurtekningarstefnu hennar. Skrifar. Notaðu Orchestrator.Entry.Run fyrir einskiptis keyrslu í forgrunni.';
    begin
        exit(SelectionLbl);
    end;

    procedure GetEnvelope(var Envelope: JsonObject): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
        Forms: List of [Text];
    begin
        Forms.Add('guid');
        Envelope := Parts.Envelope(Forms, 'The Scheduled Entry SystemId in data.id or as subject.', false);
        exit(true);
    end;

    procedure GetTarget(var Target: JsonArray): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
    begin
        Target := Parts.ScheduledEntryTarget();
        exit(true);
    end;

    procedure GetParameters(var Parameters: JsonArray): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        CountParts: Codeunit "Orch B1 Contract Parts ori";
    begin
        Parameters.Add(ContractMgt.Parameter('id', 'string', false, 'SystemId, or ID, of the orchestrator entry (Job Queue Orchestrator Entry). Required unless subject carries it.'));
        Parameters.Add(CountParts.IgnoredExpectedCountParameter());
        exit(true);
    end;

    procedure GetResponse(var Response: JsonObject): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
        Fields: JsonArray;
    begin
        Parts.AddResponseField(Fields, 'status', 'string', 'Success.');
        Parts.AddResponseField(Fields, 'id', 'string', 'SystemId of the orchestrator entry.');
        Parts.AddResponseField(Fields, 'blocked', 'boolean', 'Whether the entry is blocked.');
        Parts.AddResponseField(Fields, 'message', 'string', 'Always Orchestrator entry restarted. (translated), also when the retry policy suppressed the restart.');
        Response := Parts.Response(Fields, 'text/json');
        exit(true);
    end;

    procedure GetErrors(var Errors: JsonArray): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
        CannotRestartLbl: Label 'The Job Queue Entry cannot be restarted or created.', Comment = 'is-IS=Ekki er hægt að endurræsa eða stofna vinnsluraðarfærsluna.';
        CannotRestartFixLbl: Label 'Check the entry''s object to run and the scheduler setup.', Comment = 'is-IS=Athugaðu hlutinn sem færslan keyrir og uppsetningu tímasetningar.';
    begin
        Parts.AddScheduledEntryErrors(Errors);
        Parts.AddRuntimeError(Errors, CannotRestartLbl, CannotRestartFixLbl);
        Parts.AddReadDeniedError(Errors, Database::"Scheduled Entry ori", 'Scheduled Entry ori', 'Ask an administrator to assign the permission set BIFROST Orchestr ori.');
        exit(true);
    end;

    procedure GetEffect(var Effect: JsonObject): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
        EffectLbl: Label 'Requeues the orchestrator entry and applies its retry and notification rules. An e-mail restart notification commits before it is sent, and a Telegram notification is sent outside this transaction.', Comment = 'is-IS=Setur áætlunarfærsluna aftur í bið og beitir endurtekningar- og tilkynningarreglum hennar. Tilkynning í tölvupósti er vistuð áður en hún er send og Telegram-tilkynning er send utan þessarar færslu.';
    begin
        Effect := Parts.CommittingEffect(EffectLbl, false);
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
        Parts.Related(Related, 'Orchestrator.Entry.Run', 'Use this to run once without changing the recurring schedule.');
        exit(true);
    end;

    procedure GetWorkflow(var Workflow: JsonObject): Boolean
    begin
        exit(false);
    end;

    procedure GetExamples(var Examples: JsonArray): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
    begin
        Parts.Example(Examples, 'Restart an entry', '{"type":"Orchestrator.Entry.Restart","data":{"id":"<systemId>"}}', '{"status":"Success","id":"<systemId>","blocked":false,"message":"Orchestrator entry restarted."}');
        exit(true);
    end;

    procedure GetOverview(var Overview: Text): Boolean
    begin
        Overview := 'Restarts a failed or held orchestrator entry by applying its retry policy and notification rules: the policy decides whether it is requeued and the notification rules decide who is told. It requeues the entry on its schedule; it does not run the job in the foreground, which Orchestrator.Entry.Run does.';
        exit(true);
    end;

    procedure GetNotes(var Notes: Text): Boolean
    var
        NotesLbl: Label 'What happens depends on the entry''s Job Queue Entry: **Error**: restarted unless the retry policy forbids it (Never, or ThreeTimes after three errors since the last success); the error counter goes up and the restart notification is sent. **On Hold**: set to Ready. **Ready or In Process**: left alone; the error counter is reset. **None**: one is created when the entry''s earliest start has passed.', Comment = 'is-IS=Hvað gerist fer eftir vinnsluraðarfærslu áætlunarfærslunnar: **Error**: endurræst nema endurtekningarstefnan banni það (Never, eða ThreeTimes eftir þrjár villur frá síðasta árangri); villuteljarinn hækkar og endurræsingartilkynning er send. **On Hold**: sett í Ready. **Ready eða In Process**: látin vera; villuteljarinn er núllstilltur. **None**: ný er stofnuð þegar fyrsti upphafstími færslunnar er liðinn.';
        OwnerLbl: Label 'The restart runs in the session of the caller; the entry is then owned by its configured Job Queue User ID when one is set, otherwise by the user who restarted it, and that user''s rights apply to the background run.', Comment = 'is-IS=Endurræsingin keyrir í lotu þess sem kallar; færslan er þá í eigu vinnsluraðarnotanda sínum (Job Queue User ID) ef hann er stilltur, annars þess notanda sem endurræsti hana, og réttindi þess notanda gilda fyrir bakgrunnskeyrsluna.';
        SameAnswerLbl: Label 'The answer is the same in every case. Use Orchestrator.Entry.Run to run once without touching the schedule.', Comment = 'is-IS=Svarið er það sama í öllum tilvikum. Notaðu Orchestrator.Entry.Run til að keyra einu sinni án þess að breyta tímasetningunni.';
    begin
        Notes := NotesLbl + ' ' + OwnerLbl + ' ' + SameAnswerLbl;
        exit(true);
    end;

    /// <summary>
    /// Returns the message direction for this message type.
    /// </summary>
    /// <returns>Inbound direction.</returns>
    procedure GetMessageDirection(): Enum "Msg Direction ori"
    begin
        exit("Msg Direction ori"::Inbound);
    end;

    /// <summary>
    /// Executes the message type.
    /// </summary>
    /// <param name="Argument">Message argument carrying the request and receiving the response.</param>
    procedure ExecuteBifrostTask(var Argument: Record "Message Argument ori")
    begin
        Argument.AssertVersion1();
        Argument.AssertIsLicensed();
        Handler.ExecuteRestart(Argument);
    end;

    var
        Handler: Codeunit "SE Msg Handler ori";
}
