/// <summary>
/// Implements the Orchestrator.Entry.Schedule message type: schedules an
/// orchestrator entry for immediate execution.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

codeunit 10035581 "SE Schedule Msg ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori"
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
        DescriptionLbl: Label 'Rebuild the Job Queue schedule of an orchestrator entry.', Comment = 'is-IS=Endurbyggja vinnsluraðaráætlun áætlunarfærslu.';
    begin
        exit(DescriptionLbl);
    end;

    procedure GetKeywords(): Text
    var
        KeywordsLbl: Label 'schedule entry, reschedule entry, rebuild job queue schedule, run entry now', Comment = 'is-IS=áætlun færslu, enduráætlun færslu, endurbyggja vinnsluraðaráætlun, keyra færslu núna';
    begin
        exit(KeywordsLbl);
    end;

    procedure GetSelectionDescription(): Text
    var
        SelectionLbl: Label 'Rebuild the Job Queue schedule of an orchestrator entry from its recurrence settings. Writes. A blocked entry is refused. Use Orchestrator.Entry.Run for a foreground run that leaves the schedule intact.', Comment = 'is-IS=Endurbyggðu vinnsluraðaráætlun áætlunarfærslu út frá endurtekningarstillingum hennar. Skrifar. Læstri færslu er hafnað. Notaðu Orchestrator.Entry.Run fyrir keyrslu í forgrunni sem skilur áætlunina eftir.';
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
        Parts.AddResponseField(Fields, 'message', 'string', 'Orchestrator entry scheduled. (translated).');
        Response := Parts.Response(Fields, 'text/json');
        exit(true);
    end;

    procedure GetErrors(var Errors: JsonArray): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
        BlockedLbl: Label 'The entry is blocked (Business Central''s TestField error on Blocked).', Comment = 'is-IS=Færslan er læst (TestField-villa Business Central á Blocked).';
        BlockedFixLbl: Label 'Unblock the entry first.', Comment = 'is-IS=Opnaðu færsluna fyrst.';
        FailsLbl: Label 'The local scheduling fails.', Comment = 'is-IS=Staðbundin tímasetning mistekst.';
        FailsFixLbl: Label 'Check the entry''s object to run and the scheduler setup.', Comment = 'is-IS=Athugaðu hlutinn sem færslan keyrir og uppsetningu tímasetningar.';
    begin
        Parts.AddScheduledEntryErrors(Errors);
        Parts.AddRuntimeError(Errors, BlockedLbl, BlockedFixLbl);
        Parts.AddRuntimeError(Errors, FailsLbl, FailsFixLbl);
        Parts.AddReadDeniedError(Errors, Database::"Scheduled Entry ori", 'Scheduled Entry ori', 'Ask an administrator to assign the permission set BIFROST Orchestr ori.');
        exit(true);
    end;

    procedure GetEffect(var Effect: JsonObject): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
        EffectLbl: Label 'Rebuilds the Job Queue schedule of the orchestrator entry. The Job Queue Entry is deleted and created again in the session of the caller.', Comment = 'is-IS=Endurbyggir vinnsluraðartímasetningu áætlunarfærslunnar. Vinnsluraðarfærslunni er eytt og hún stofnuð aftur í lotu þess sem kallar.';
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
        Parts.Related(Related, 'Orchestrator.Entry.Run', 'Use this for an immediate foreground execution without rebuilding the recurring schedule.');
        exit(true);
    end;

    procedure GetWorkflow(var Workflow: JsonObject): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Steps: JsonArray;
    begin
        Steps.Add(ContractMgt.WorkflowStep('Orchestrator.Entry.Register', 'Bring a Job Queue Entry under orchestrator control, or skip this when the orchestrator entry already exists.'));
        Steps.Add(ContractMgt.WorkflowStep('Data.Records.Set', 'To resume a blocked entry, ask an administrator to set Blocked = false on the Scheduled Entry Card in Business Central. Data.Records.Set remains subject to the change log write guard.'));
        Steps.Add(ContractMgt.WorkflowStep('Orchestrator.Entry.Schedule', 'Rebuild its Job Queue schedule with data.id = the Scheduled Entry row''s SystemId, not its ID primary key. The Job Queue Entry is created immediately, also for a future earliest start; it then runs at that start, not before.'));
        Steps.Add(ContractMgt.WorkflowStep('Orchestrator.Status.Get', 'Check that the orchestrator itself is running.'));
        Workflow.Add('steps', Steps);
        exit(true);
    end;

    procedure GetExamples(var Examples: JsonArray): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
    begin
        Parts.Example(Examples, 'Schedule an entry', '{"type":"Orchestrator.Entry.Schedule","data":{"id":"<systemId>"}}', '{"status":"Success","id":"<systemId>","blocked":false,"message":"Orchestrator entry scheduled."}');
        exit(true);
    end;

    procedure GetOverview(var Overview: Text): Boolean
    begin
        Overview := 'Rebuilds the Job Queue Entry of an existing orchestrator entry from its current recurrence settings. Use it after the recurrence settings of the entry changed. A blocked entry is refused. Writes: the call commits.';
        exit(true);
    end;

    procedure GetNotes(var Notes: Text): Boolean
    var
        PauseLbl: Label 'To pause, ask an administrator to set Blocked = true on the Scheduled Entry Card in Business Central. Generic writes to ID and Blocked remain under the change log write guard. This deletes the linked Job Queue Entry, not the schedule row. Never write or delete the Job Queue Entry directly. Confirm Blocked = true, Scheduled = false and zero matching Job Queue Entry rows with Data.Records.Get.', Comment = 'is-IS=Til að gera hlé skaltu biðja stjórnanda um að stilla Blocked = true á Scheduled Entry Card í Business Central. Almennar skrifaðgerðir á ID og Blocked eru áfram undir skrifvörn breytingaskrár. Þetta eyðir tengdri vinnsluraðarfærslu, ekki tímasetningarlínunni. Skrifaðu aldrei í vinnsluraðarfærsluna eða eyddu henni beint. Staðfestu Blocked = true, Scheduled = false og engar samsvarandi vinnsluraðarfærslur með Data.Records.Get.';
        ResumeLbl: Label 'To resume, ask an administrator to clear Blocked = false on the Scheduled Entry Card in Business Central, then call Orchestrator.Entry.Schedule with data.id = the schedule row''s SystemId, not its ID. Blocked entries are refused.', Comment = 'is-IS=Til að halda áfram skaltu biðja stjórnanda um að hreinsa Blocked = false á Scheduled Entry Card í Business Central og kalla síðan á Orchestrator.Entry.Schedule með data.id = SystemId tímasetningarlínunnar, ekki ID hennar. Læstum færslum er hafnað.';
        BuildLbl: Label 'The Job Queue Entry is deleted and created again at once from the entry''s recurrence, also when its earliest start lies in the future: the new Job Queue Entry exists immediately and runs at that earliest start, not before.', Comment = 'is-IS=Vinnsluraðarfærslunni er eytt og hún stofnuð strax aftur út frá endurtekningu færslunnar, einnig þegar fyrsti upphafstími hennar er í framtíðinni: nýja vinnsluraðarfærslan er til strax og keyrir á þeim upphafstíma, ekki fyrr.';
        OwnerLbl: Label 'The Job Queue Entry is created in the session of the caller; it is then owned by the entry''s configured Job Queue User ID when one is set, otherwise by the user who scheduled it, and that user''s rights apply to the background run.', Comment = 'is-IS=Vinnsluraðarfærslan er stofnuð í lotu þess sem kallar; hún er þá í eigu vinnsluraðarnotanda færslunnar (Job Queue User ID) ef hann er stilltur, annars þess notanda sem tímasetti hana, og réttindi þess notanda gilda fyrir bakgrunnskeyrsluna.';
    begin
        Notes := PauseLbl + ' ' + ResumeLbl + ' ' + BuildLbl + ' ' + OwnerLbl;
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
        Handler.ExecuteSchedule(Argument);
    end;

    var
        Handler: Codeunit "SE Msg Handler ori";
}
