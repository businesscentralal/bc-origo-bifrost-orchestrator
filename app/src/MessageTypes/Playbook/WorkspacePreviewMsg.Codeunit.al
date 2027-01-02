namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

codeunit 10035596 "Workspace Preview Msg ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori"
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
        DescriptionLbl: Label 'Returns the seeded workspace (_sys dates, _who user context) without running any steps.', Comment = 'is-IS=Skilar forsendum vinnusvæðis (_sys dagsetningar, _who notandaupplýsingar) án þess að keyra skref.';
    begin
        exit(DescriptionLbl);
    end;

    procedure GetKeywords(): Text
    var
        KeywordsLbl: Label 'workspace preview, preview workspace, seed workspace, sys dates, user context', Comment = 'is-IS=forskoða vinnusvæði, forskoðun vinnusvæðis, upphafsstilla vinnusvæði, kerfisdagsetningar, notandasamhengi';
    begin
        exit(KeywordsLbl);
    end;

    procedure GetSelectionDescription(): Text
    var
        SelectionLbl: Label 'Preview the seeded Playbook workspace without running steps. Writes. Seeding _who dispatches Help.WhoAmI.Get, which commits its own queue entry. Use Orchestrator.Playbook.Run to execute a playbook.', Comment = 'is-IS=Forskoðaðu upphafsstillt vinnusvæði keðju án þess að keyra skref. Skrifar. Upphafsstilling _who sendir Help.WhoAmI.Get, sem staðfestir eigin biðraðarfærslu. Notaðu Orchestrator.Playbook.Run til að keyra keðju.';
    begin
        exit(SelectionLbl);
    end;

    procedure GetEnvelope(var Envelope: JsonObject): Boolean
    var
        Parts: Codeunit "Orch B2 Contract Parts ori";
    begin
        Envelope := Parts.NoSubjectEnvelope(false, 'text/json');
        exit(true);
    end;

    procedure GetTarget(var Target: JsonArray): Boolean
    begin
        exit(false);
    end;

    procedure GetParameters(var Parameters: JsonArray): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        CountParts: Codeunit "Orch B1 Contract Parts ori";
    begin
        Parameters.Add(ContractMgt.Parameter('initialRequest', 'object', false, 'Simulates a run''s initial request: stored at _initial. A JSON string that holds an object is accepted too; any other string, number or boolean is ignored.'));
        Parameters.Add(ContractMgt.Parameter('playbookCode', 'string', false, PlaybookCodeParamLbl));
        Parameters.Add(CountParts.IgnoredExpectedCountParameter());
        exit(true);
    end;

    procedure GetResponse(var Response: JsonObject): Boolean
    var
        Parts: Codeunit "Orch B2 Contract Parts ori";
        Fields: JsonArray;
        SysFields: JsonArray;
        LastRunFields: JsonArray;
        LastSuccessFields: JsonArray;
    begin
        Parts.AddResponseField(LastRunFields, 'instanceId', 'string', InstanceOfRunLbl);
        Parts.AddResponseField(LastRunFields, 'status', 'string', StatusOfRunLbl);
        Parts.AddResponseField(LastRunFields, 'startedAt', 'string', RunStartedLbl);
        Parts.AddResponseField(LastRunFields, 'finishedAt', 'string', RunFinishedLbl);
        Parts.AddResponseField(LastSuccessFields, 'instanceId', 'string', InstanceOfRunLbl);
        Parts.AddResponseField(LastSuccessFields, 'startedAt', 'string', SuccessStartedLbl);
        Parts.AddResponseField(LastSuccessFields, 'finishedAt', 'string', RunFinishedLbl);
        Parts.AddResponseField(SysFields, 'today', 'string', 'Today''s date.');
        Parts.AddResponseField(SysFields, 'workDate', 'string', 'The work date.');
        Parts.AddResponseField(SysFields, 'now', 'string', 'The current date and time.');
        Parts.AddResponseField(SysFields, 'year', 'integer', 'The current year.');
        Parts.AddResponseField(SysFields, 'lastMonthStart', 'string', 'First day of the previous month.');
        Parts.AddResponseField(SysFields, 'lastMonthEnd', 'string', 'Last day of the previous month.');
        Parts.AddResponseField(SysFields, 'thisMonthStart', 'string', 'First day of this month.');
        Parts.AddResponseField(SysFields, 'thisQuarterStart', 'string', 'First day of this quarter.');
        Parts.AddResponseField(SysFields, 'thisYearStart', 'string', 'First day of this year.');
        Parts.AddResponseField(SysFields, 'companyName', 'string', 'The company.');
        Parts.AddResponseField(SysFields, 'userId', 'string', 'The calling user.');
        Parts.AddResponseField(SysFields, 'lastRun', 'object', LastRunFieldLbl, LastRunFields);
        Parts.AddResponseField(SysFields, 'lastSuccessfulRun', 'object', LastSuccessFieldLbl, LastSuccessFields);
        Parts.AddResponseField(Fields, 'status', 'string', 'Success.');
        Parts.AddResponseField(Fields, '_sys', 'object', 'System constants, as @_sys.<key>. Dates are ISO 8601.', SysFields);
        Parts.AddResponseField(Fields, '_who', 'object', 'The Help.WhoAmI.Get answer without its status (user, userSetup, salesperson, companyInfo, telegramChatId and more), as @_who.<path>. Left out when Help.WhoAmI.Get fails.');
        Parts.AddResponseField(Fields, '_initial', 'object', 'The initialRequest, when one was sent.');
        Response := Parts.Response(Fields, 'text/json');
        exit(true);
    end;

    procedure GetErrors(var Errors: JsonArray): Boolean
    var
        Parts: Codeunit "Orch B2 Contract Parts ori";
    begin
        Parts.AddRuntimeError(Errors, 'initialRequest is a JSON array.', 'Send an object, a string that holds one, or leave initialRequest out.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::RecordNotFound, StrSubstNo(PlaybookNotFoundErr, '<playbookCode>'), PlaybookNotFoundCauseLbl, PlaybookNotFoundNextStepTok);
        Parts.AddReadDeniedError(Errors, Database::"Playbook ori", 'Playbook ori', 'Ask an administrator to assign the permission set BIFROST Orchestr ori.');
        exit(true);
    end;

    procedure GetEffect(var Effect: JsonObject): Boolean
    var
        Parts: Codeunit "Orch B2 Contract Parts ori";
    begin
        Effect := Parts.CommittingEffect('Builds a temporary workspace, but seeds _who through a nested Help.WhoAmI.Get dispatch that writes and commits its queue entry and may create the caller''s Bifrost user setup.', true);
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
        Parts.Related(Related, 'Orchestrator.Playbook.Run', 'Use this to execute the playbook once its templates are written.');
        Parts.Related(Related, 'Help.WhoAmI.Get', 'Use this for the user context alone.');
        exit(true);
    end;

    procedure GetWorkflow(var Workflow: JsonObject): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Steps: JsonArray;
    begin
        Steps.Add(ContractMgt.WorkflowStep('Orchestrator.Workspace.Preview', WorkflowPreviewLbl));
        Steps.Add(ContractMgt.WorkflowStep('Orchestrator.Playbook.Verify', 'Check the request templates that use those paths.'));
        Steps.Add(ContractMgt.WorkflowStep('Orchestrator.Playbook.Run', 'Run the playbook once it verifies.'));
        Workflow.Add('steps', Steps);
        exit(true);
    end;

    procedure GetExamples(var Examples: JsonArray): Boolean
    var
        Parts: Codeunit "Orch B2 Contract Parts ori";
    begin
        Parts.Example(Examples, 'Preview the workspace', '{"type":"Orchestrator.Workspace.Preview","data":{"initialRequest":{"invoiceNo":"103002"}}}', '{"status":"Success","_sys":{"today":"2026-09-30","lastMonthStart":"2026-08-01","lastMonthEnd":"2026-08-31","companyName":"CRONUS"},"_who":{"salesperson":{"email":"<email>"},"telegramChatId":"<chatId>"},"_initial":{"invoiceNo":"103002"}}');
        Parts.Example(Examples, ExamplePreviousRunsLbl, '{"type":"Orchestrator.Workspace.Preview","data":{"playbookCode":"CUST-SYNC"}}', '{"status":"Success","_sys":{"today":"2026-12-13","now":"2026-12-13T08:00:00Z","lastRun":{"instanceId":"4f6c2a0e-1b2c-4d3e-8f90-112233445566","status":"Failed","startedAt":"2026-12-12T02:00:03Z","finishedAt":"2026-12-12T02:01:10Z"},"lastSuccessfulRun":{"instanceId":"9b1d7c33-5e6f-4a7b-8c9d-aabbccddeeff","startedAt":"2026-12-11T02:00:02Z","finishedAt":"2026-12-11T02:00:58Z"}}}');
        exit(true);
    end;

    procedure GetOverview(var Overview: Text): Boolean
    begin
        Overview := 'Returns the seeded workspace context that the playbook runner would provide without executing any step: the _sys dates and company, the _who user context and, when sent, the _initial request. Use it to find the paths a request template can reference before building a playbook.';
        exit(true);
    end;

    procedure GetNotes(var Notes: Text): Boolean
    var
        DirectionNoteLbl: Label 'It changes no business data.', Comment = 'is-IS=Það breytir engum viðskiptagögnum.';
    begin
        Notes := 'The workspace is temporary; this message does not create a playbook instance or step log.' +
            ' Seeding _who dispatches Help.WhoAmI.Get in its own committed scope. Its queue entry and a possible first-use user setup cannot roll back with an outer transaction, so the effect is write, the Omit Commit guard refuses the type, and it cannot run inside an open write transaction. ' + DirectionNoteLbl +
            ' ' + NotesPreviousRunsLbl +
            ' Call it before building a playbook to find the paths the request templates can use, such as @_sys.lastMonthStart and @_sys.lastMonthEnd for monthly filters, @_who.companyInfo.registrationNo, @_who.userSetup.email for recipients and @_who.telegramChatId. When debugging, compare it with the workspace snapshot of a failed step in the Bifrost Playbook Step Log.';
        exit(true);
    end;

    procedure GetMessageDirection(): Enum "Msg Direction ori"
    begin
        exit("Msg Direction ori"::Both);
    end;

    procedure ExecuteBifrostTask(var Argument: Record "Message Argument ori")
    var
        Workspace: Codeunit "Playbook Workspace ori";
        InitialToken: JsonToken;
        InitialJson: JsonObject;
        ResponseJson: JsonObject;
    begin
        Argument.AssertVersion1();
        Argument.AssertIsLicensed();
        Workspace.Reset();
        if not SeedPreviousRuns(Argument, Workspace) then
            exit;

        if Argument.GetRequestJson().Get('initialRequest', InitialToken) then
            if InitialToken.IsObject() then
                Workspace.SetToken('_initial', InitialToken)
            else
                if InitialJson.ReadFrom(InitialToken.AsValue().AsText()) then
                    Workspace.SetToken('_initial', InitialJson.AsToken());

        ResponseJson := Workspace.GetData();
        ResponseJson.Add('status', 'Success');
        Argument.SetResponseJson(ResponseJson);
    end;

    // Returns false after a refusal, which is the final answer.
    local procedure SeedPreviousRuns(var Argument: Record "Message Argument ori"; var Workspace: Codeunit "Playbook Workspace ori"): Boolean
    var
        Playbook: Record "Playbook ori";
        Parts: Codeunit "Orch B1 Contract Parts ori";
        CodeToken: JsonToken;
        CodeText: Text;
        EmptyGuid: Guid;
    begin
        if not Argument.GetRequestJson().Get('playbookCode', CodeToken) then
            exit(true);
        if not CodeToken.IsValue() then
            exit(true);
        if CodeToken.AsValue().IsNull() then
            exit(true);
        CodeText := CodeToken.AsValue().AsText();
        if CodeText = '' then
            exit(true);
        if not Playbook.ReadPermission() then begin
            Parts.RespondReadDenied(Argument, Database::"Playbook ori", Parts.PermissionSetNextStep('BIFROST Orchestr ori'));
            exit(false);
        end;
        Playbook.SetLoadFields(Code);
        if (StrLen(CodeText) > MaxStrLen(Playbook.Code)) or not Playbook.Get(CopyStr(CodeText, 1, MaxStrLen(Playbook.Code))) then begin
            Argument.AddError("Bifrost Error Code ori"::RecordNotFound, StrSubstNo(PlaybookNotFoundErr, CodeText), 'playbookCode', CodeText, PlaybookExpectedTok, PlaybookNotFoundNextStepTok);
            Argument.RaiseCollectedErrors("Bifrost Error Code ori"::RecordNotFound, StrSubstNo(PlaybookNotFoundErr, CodeText));
        end;
        Workspace.SeedPreviousRuns(Playbook.Code, EmptyGuid);
        exit(true);
    end;

    var
        PlaybookCodeParamLbl: Label 'A playbook code. When sent, _sys also holds lastRun and lastSuccessfulRun of that playbook in this company, as a run of it would see them. Left out: both blocks are left out.', Comment = 'is-IS=Kóði keðju. Þegar hann er sendur geymir _sys einnig lastRun og lastSuccessfulRun þeirrar keðju í þessu fyrirtæki, eins og keyrsla hennar sæi þá. Sleppt: báðum bálkum er sleppt.';
        InstanceOfRunLbl: Label 'The playbook instance of that run.', Comment = 'is-IS=Tilvik keðju fyrir þá keyrslu.';
        StatusOfRunLbl: Label 'Completed, Failed or Cancelled (the enum name, the same in every language).', Comment = 'is-IS=Completed, Failed eða Cancelled (heiti í upptalningu, eins á öllum tungumálum).';
        RunStartedLbl: Label 'When that run started, ISO 8601 UTC.', Comment = 'is-IS=Hvenær sú keyrsla hófst, ISO 8601 UTC.';
        RunFinishedLbl: Label 'When that run ended, ISO 8601 UTC. Left out when the instance has no end time.', Comment = 'is-IS=Hvenær sú keyrsla endaði, ISO 8601 UTC. Sleppt þegar tilvikið hefur engan lokatíma.';
        SuccessStartedLbl: Label 'When that run started, ISO 8601 UTC. The cut-off for changed-since filters.', Comment = 'is-IS=Hvenær sú keyrsla hófst, ISO 8601 UTC. Viðmiðunartíminn fyrir síur á breytingar frá síðustu keyrslu.';
        LastRunFieldLbl: Label 'The newest ended run (Completed, Failed or Cancelled) of playbookCode in this company. Left out without playbookCode or when there is none.', Comment = 'is-IS=Nýjasta keyrsla playbookCode sem lauk (Completed, Failed eða Cancelled) í þessu fyrirtæki. Sleppt án playbookCode eða þegar engin er til.';
        LastSuccessFieldLbl: Label 'The newest Completed run of playbookCode in this company. Left out without playbookCode or when there is none.', Comment = 'is-IS=Nýjasta Completed keyrsla playbookCode í þessu fyrirtæki. Sleppt án playbookCode eða þegar engin er til.';
        PlaybookNotFoundCauseLbl: Label 'playbookCode is sent, but no playbook in this company has that code.', Comment = 'is-IS=playbookCode er sendur, en engin keðja í þessu fyrirtæki hefur þann kóða.';
        WorkflowPreviewLbl: Label 'Read the _sys and _who paths, optionally with a sample initialRequest and the playbookCode whose previous runs to show.', Comment = 'is-IS=Lestu _sys- og _who-slóðirnar, valfrjálst með sýnishorni af initialRequest og playbookCode keðjunnar sem sýna á fyrri keyrslur fyrir.';
        ExamplePreviousRunsLbl: Label 'Preview the previous runs of a playbook', Comment = 'is-IS=Forskoða fyrri keyrslur keðju';
        NotesPreviousRunsLbl: Label 'With playbookCode, _sys.lastRun and _sys.lastSuccessfulRun show the previous runs of that playbook as its next run would see them (no current run is excluded); without it, or when the playbook has no ended run, they are left out.', Comment = 'is-IS=Með playbookCode sýna _sys.lastRun og _sys.lastSuccessfulRun fyrri keyrslur þeirrar keðju eins og næsta keyrsla hennar sæi þær (engin núverandi keyrsla er undanskilin); án hans, eða þegar keðjan hefur enga keyrslu sem lauk, er þeim sleppt.';
        PlaybookExpectedTok: Label 'the code of a playbook', Comment = 'is-IS=kóði keðju';
        PlaybookNotFoundErr: Label 'No playbook has the code %1.', Comment = '%1 = the playbook code received, is-IS=Engin keðja hefur kóðann %1.';
        PlaybookNotFoundNextStepTok: Label 'Send the code of an existing playbook, or leave playbookCode out.', Comment = 'is-IS=Sendu kóða keðju sem er til, eða slepptu playbookCode.';
}
