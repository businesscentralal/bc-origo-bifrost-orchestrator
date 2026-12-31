namespace Origo.Bifrost.Orchestrator.Test;

using Microsoft.Purchases.Payables;
using Microsoft.Sales.Customer;
using Microsoft.Sales.Receivables;
using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.Diagnostics;
using System.Environment;
using System.IO;
using System.TestLibraries.Utilities;
using System.Threading;
using System.Upgrade;
using System.Reflection;
using System.Security.AccessControl;
using System.Utilities;

/// <summary>
/// Copy Table scenarios (preview, run and setup mode) and #407 FlowField sources.
/// Shared fixtures and event subscribers: codeunit 96476 "Data Copy Tests ori".
/// </summary>
codeunit 96424 "Data Copy Run Tests ori"
{
    Subtype = Test;
    RequiredTestIsolation = Disabled;
    TestPermissions = Disabled;

    var
        CopyLib: Codeunit "Data Copy Tests ori";
        Assert: Codeunit "Library Assert";
        SliceExpectedLbl: Label 'Too many source rows for one foreground run. Narrow the mapping''s source filter to at most 5000 rows, run Orchestrator.CopyMapping.Preview again, then run Orchestrator.CopyMapping.Run in setup mode with that preview''s version and expectedCount. Repeat for each part.', Locked = true;
        SliceIcelandicTok: Label 'Of margar upprunafærslur fyrir eina keyrslu í forgrunni. Þrengdu upprunasíu vörpunarinnar í mest 5000 færslur, keyrðu Orchestrator.CopyMapping.Preview aftur og keyrðu svo Orchestrator.CopyMapping.Run í uppsetningarham með version og expectedCount úr þeirri forskoðun. Endurtaktu fyrir hvern hluta.', Locked = true;
        RunAboveCapTemplateTok: Label '{"code":"%1","expectedCount":%2,"version":%3,"batchSize":5000}', Locked = true;
        RestrictedRunTemplateTok: Label '{"code":"%1","expectedCount":%2,"version":%3}', Locked = true;
        Lookup407TableNo: Integer;
        Lookup407FieldNo: Integer;
        Lookup407Found: Boolean;

    /// <summary>#360 AC4: a direct Run at or below 5000 rows still copies. The exemption adds no commit and no enqueue of its own.</summary>
    [Test]
    procedure Scenario_AC360_DirectAtOrBelowCap_Unchanged()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        Response: JsonObject;
    begin
        CopyLib.MsgSetup(Mapping, 2);
        Mapping.Get(Mapping.ID);
        Response := CopyLib.MsgRunDirect(CopyLib.MsgConfirm(Mapping, 2));
        CopyLib.MsgAssertSuccess(Response);
        Assert.AreEqual(2, Target.Count(), 'Direct run below the cap still copies');
        CopyLib.MsgCleanup();
    end;

    /// <summary>#282 §4.4 / §4.5: Preview, Run and Run.Get state the effective options; Preview also answers the checks object.</summary>
    [Test]
    procedure Scenario_282_OptionsAndChecksInResponses()
    var
        Mapping: Record "Copy Table Mapping ori";
        Response: JsonObject;
        Runs: JsonArray;
        Token: JsonToken;
        RunToken: JsonToken;
        Checks: JsonObject;
    begin
        CopyLib.MsgSetup(Mapping, 2);
        Mapping.Get(Mapping.ID);
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", CopyLib.MsgRequest(Mapping.Code, 'simulate'));
        CopyLib.MsgAssertSuccess(Response);
        CopyLib.MsgAssertOptions(Response, Mapping);
        Assert.IsTrue(Response.Get('checks', Token), 'Preview answers checks');
        Checks := Token.AsObject();
        Assert.IsTrue(Checks.Get('schema', Token) and Checks.Get('permissions', Token) and Checks.Get('protection', Token) and Checks.Get('ownership', Token) and Checks.Get('classification', Token), 'Gate results present');
        Assert.IsTrue(Checks.Get('blocked', Token), 'blocked present');
        Assert.IsFalse(Token.AsValue().AsBoolean(), 'Mapping is not blocked');
        Assert.IsTrue(Checks.Get('setupModeActive', Token), 'setupModeActive present');
        Response := CopyLib.MsgRunDirect(CopyLib.MsgConfirm(Mapping, 2));
        CopyLib.MsgAssertSuccess(Response);
        CopyLib.MsgAssertOptions(Response, Mapping);
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyRun.Get", CopyLib.MsgRunIdRequest(CopyLib.MsgGetText(Response, 'runId')));
        CopyLib.MsgAssertSuccess(Response);
        Assert.IsTrue(Response.Get('runs', Token), 'runs');
        Runs := Token.AsArray();
        Runs.Get(0, RunToken);
        CopyLib.MsgAssertOptions(RunToken.AsObject(), Mapping);
        Assert.IsTrue(RunToken.AsObject().Get('atomic', Token), 'run atomic');
        Assert.AreEqual(Mapping.Atomic, Token.AsValue().AsBoolean(), 'run atomic value');
        Assert.IsTrue(RunToken.AsObject().Get('trialMilliseconds', Token), 'trialMilliseconds');
        Assert.AreEqual(0, Token.AsValue().AsInteger(), 'non-atomic trial time');
        Assert.IsTrue(RunToken.AsObject().Get('writeMilliseconds', Token), 'writeMilliseconds');
        Assert.AreEqual(0, Token.AsValue().AsInteger(), 'non-atomic write time');
        CopyLib.MsgCleanup();
    end;

    /// <summary>#282 §4.4 / D4 (receipt F1): CopyRun.Get reports the switches the run used, not the mapping's switches after a later edit.</summary>
    [Test]
    procedure Scenario_282_RunGetKeepsHistoricalOptions()
    var
        Mapping: Record "Copy Table Mapping ori";
        UsedMapping: Record "Copy Table Mapping ori";
        Response: JsonObject;
        Runs: JsonArray;
        Token: JsonToken;
        RunToken: JsonToken;
        RunId: Text;
    begin
        // [GIVEN] A completed run of an owned mapping
        CopyLib.MsgSetup(Mapping, 2);
        Mapping.Get(Mapping.ID);
        UsedMapping := Mapping;
        Response := CopyLib.MsgRunDirect(CopyLib.MsgConfirm(Mapping, 2));
        CopyLib.MsgAssertSuccess(Response);
        RunId := CopyLib.MsgGetText(Response, 'runId');

        // [WHEN] The owner flips every switch on the mapping afterwards
        Mapping.Get(Mapping.ID);
        Mapping.Validate("Validate Fields", not UsedMapping."Validate Fields");
        Mapping.Validate("Run Insert Trigger", not UsedMapping."Run Insert Trigger");
        Mapping.Validate("Run Modify Trigger", not UsedMapping."Run Modify Trigger");
        Mapping.Modify(true);

        // [THEN] The run history still states the switches the run used
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyRun.Get", CopyLib.MsgRunIdRequest(RunId));
        CopyLib.MsgAssertSuccess(Response);
        Assert.IsTrue(Response.Get('runs', Token), 'runs');
        Runs := Token.AsArray();
        Runs.Get(0, RunToken);
        CopyLib.MsgAssertOptions(RunToken.AsObject(), UsedMapping);
        CopyLib.MsgCleanup();
    end;

    /// <summary>#360 AC2 and AC3: a playbook step above 5000 rows on an open table runs. MCP uses the same Dispatcher source, so an MCP call above 5000 rows runs too. The run still commits per batch.</summary>
    [Test]
    procedure Scenario_AC360_PlaybookAbove5000_Runs()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Job: Record "Job Queue Entry";
        Lib: Codeunit "Playbook Test Library ori";
        JobsBefore: Integer;
        InstanceId: Guid;
    begin
        CopyLib.MsgSetup(Mapping, 5001);
        Mapping.Get(Mapping.ID);
        Job.SetRange("Object ID to Run", Codeunit::"Copy Table Job Queue ori");
        JobsBefore := Job.Count();
        Lib.CreatePlaybook('BIFT-360-RUN');
        Lib.AddStep('BIFT-360-RUN', 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.CopyMapping.Run",
            StrSubstNo(RunAboveCapTemplateTok, Mapping.Code, Format(5001, 0, 9), Format(Mapping.Version, 0, 9)),
            0, '', 0);
        Lib.RunPlaybook('BIFT-360-RUN', InstanceId);
        Assert.AreEqual(5001, Target.Count(), 'Playbook step copied every open row');
        CopyRun.SetRange("Mapping ID", Mapping.ID);
        Assert.AreEqual(1, CopyRun.Count(), 'One run');
        CopyRun.FindFirst();
        Assert.AreEqual(5001, CopyRun.Inserted, 'Inserted count');
        Assert.AreEqual(2, CopyRun.Batches, 'Committed per batch');
        Assert.AreEqual(JobsBefore, Job.Count(), 'The exemption did not enqueue');
        Lib.Cleanup('BIFT-360-RUN');
        CopyLib.MsgCleanup();
    end;

    /// <summary>#360: a restricted mapping run as a playbook step above 5000 rows answers SetupModeRequired, not UseEnqueue and not Success.</summary>
    [Test]
    procedure Scenario_AC360_RestrictedPlaybookAbove5000_Refuses()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        StepLog: Record "Playbook Step Log ori";
        Bound: Codeunit "Data Copy Tests ori";
        Lib: Codeunit "Playbook Test Library ori";
        InstanceId: Guid;
        Answer: Text;
    begin
        // The runner keeps an Action step that returns a JSON refusal; the answer is the step response.
        CopyLib.MsgSetup(Mapping, 5001);
        Mapping.Get(Mapping.ID);
        Lib.CreatePlaybook('BIFT-360-RST');
        Lib.AddStep('BIFT-360-RST', 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.CopyMapping.Run",
            StrSubstNo(RestrictedRunTemplateTok, Mapping.Code, Format(5001, 0, 9), Format(Mapping.Version, 0, 9)),
            0, '', 0);
        Bound.NativeSetPolicyCase(1);
        BindSubscription(Bound);
        Lib.RunPlaybook('BIFT-360-RST', InstanceId);
        UnbindSubscription(Bound);
        StepLog.SetRange("Instance ID", InstanceId);
        Assert.AreEqual(1, StepLog.Count(), 'One playbook step');
        StepLog.FindFirst();
        Answer := StepLog.GetResponseReceived();
        if Answer = '' then
            Answer := StepLog."Error Text";
        Assert.IsTrue(Answer.Contains('SetupModeRequired'), Answer);
        Assert.IsFalse(Answer.Contains('UseEnqueue'), Answer);
        Assert.IsFalse(Answer.Contains('"status":"Success"'), Answer);
        Assert.IsTrue(Target.IsEmpty(), 'Restricted playbook step wrote nothing');
        Lib.Cleanup('BIFT-360-RST');
        CopyLib.MsgCleanup();
    end;

    /// <summary>#349 AC25 (ruling 7692003213 p.3): a clean Preview of an open 3-row mapping points to foreground Run.</summary>
    [Test]
    procedure Scenario_AC25_CleanPreviewOpen_NextStepRun()
    begin
        CopyLib.AssertCleanPreviewNextStep(3, 'Orchestrator.CopyMapping.Run');
    end;

    /// <summary>#349 clarify 5 (7679692315): at exactly the foreground cap of 5000 rows a clean Preview still points to Run.</summary>
    [Test]
    procedure Scenario_AC349_CleanPreviewOpen5000_NextStepRun()
    begin
        CopyLib.AssertCleanPreviewNextStep(5000, 'Orchestrator.CopyMapping.Run');
    end;

    /// <summary>#349 (ruling 7692003213 p.3): above the cap, a clean Preview of an open mapping points to Enqueue.</summary>
    [Test]
    procedure Scenario_AC349_CleanPreviewOpen5001_NextStepEnqueue()
    begin
        CopyLib.AssertCleanPreviewNextStep(5001, 'Orchestrator.CopyMapping.Enqueue');
    end;

    /// <summary>#349 and #360 AC1: a direct Run above 5000 rows on an open mapping keeps UseEnqueue with the Enqueue next step, in 1033 and 1039. Queue and Task take this same non-dispatcher branch.</summary>
    [Test]
    procedure Scenario_AC349_RunOpen5001_UseEnqueueNextStep()
    var
        Mapping: Record "Copy Table Mapping ori";
        Response: JsonObject;
        SavedLanguage: Integer;
    begin
        CopyLib.MsgSetup(Mapping, 5001);
        Mapping.Get(Mapping.ID);
        SavedLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        Response := CopyLib.MsgRunDirect(CopyLib.MsgConfirm(Mapping, 5001));
        GlobalLanguage(SavedLanguage);
        Assert.AreEqual('UseEnqueue', CopyLib.MsgText(Response, 'received'), 'received');
        Assert.AreEqual('Too many source rows for a foreground run. Use Orchestrator.CopyMapping.Enqueue.', CopyLib.MsgText(Response, 'nextStep'), 'English nextStep');
        SavedLanguage := GlobalLanguage();
        GlobalLanguage(1039);
        Response := CopyLib.MsgRunDirect(CopyLib.MsgConfirm(Mapping, 5001));
        GlobalLanguage(SavedLanguage);
        Assert.AreEqual('Of margar upprunafærslur fyrir keyrslu í forgrunni. Notaðu Orchestrator.CopyMapping.Enqueue.', CopyLib.MsgText(Response, 'nextStep'), 'is-IS nextStep');
        CopyLib.MsgCleanup();
    end;

    /// <summary>#349 receipt 7769586032: the clean 120-row help example agrees with a real simulate Preview below the foreground cap.</summary>
    [Test]
    procedure Scenario_AC25_HelpExample120Rows_MatchesPreviewRun()
    var
        Mapping: Record "Copy Table Mapping ori";
        PreviewMsg: Codeunit "Copy Preview Msg ori";
        Examples: JsonArray;
        ExampleToken: JsonToken;
        ResponseToken: JsonToken;
        ExampleResponse: JsonObject;
        ActualResponse: JsonObject;
        Rows: Integer;
    begin
        // Story #349, AC25 | Time: None | Risk: Preview example must follow the runtime cap.
        // [GIVEN] The published clean simulate example, including its effective row count.
        PreviewMsg.GetExamples(Examples);
        Assert.AreEqual(1, Examples.Count(), 'One Preview example');
        Examples.Get(0, ExampleToken);
        ExampleToken.AsObject().Get('response', ResponseToken);
        ExampleResponse := ResponseToken.AsObject();
        Rows := ExampleResponse.GetInteger('expectedCount');
        Assert.AreEqual(120, Rows, 'Example row count');
        Assert.IsTrue(Rows <= 5000, 'Example is inside the foreground cap');
        Assert.IsFalse(ExampleResponse.GetBoolean('blocked'), 'Example is unblocked');
        Assert.AreEqual(0, ExampleResponse.GetArray('issues').Count(), 'Example is clean');
        CopyLib.MsgSetup(Mapping, Rows);
        // [WHEN] The same number of rows is previewed with simulate.
        ActualResponse := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", CopyLib.MsgRequest(Mapping.Code, 'simulate'));
        // [THEN] The example and the runtime both direct this clean result to foreground Run.
        CopyLib.MsgAssertSuccess(ActualResponse);
        Assert.AreEqual(Rows, ActualResponse.GetInteger('expectedCount'), 'Runtime row count');
        Assert.AreEqual(0, ActualResponse.GetArray('issues').Count(), 'Runtime is clean');
        Assert.AreEqual('Orchestrator.CopyMapping.Run', CopyLib.MsgText(ExampleResponse, 'nextStep'), 'Help example next step');
        Assert.AreEqual(CopyLib.MsgText(ActualResponse, 'nextStep'), CopyLib.MsgText(ExampleResponse, 'nextStep'), 'Example follows runtime guidance');
        CopyLib.MsgCleanup();
    end;

    /// <summary>#349 receipt 7769586032: queue recovery is confined to oversized open/setup-off copies, with foreground slicing otherwise.</summary>
    [Test]
    procedure Scenario_AC26_RunHelpRecovery_QueuesOnlyEligibleOversize()
    var
        RunMsg: Codeunit "Copy Run Msg ori";
        Errors: JsonArray;
        Entry: JsonToken;
        Recovery: Text;
        QueueErrors: Integer;
    begin
        // Story #349, AC26 | Time: None | Risk: Shared recovery must not bypass a policy refusal.
        // [GIVEN] All published Run error/recovery pairs.
        RunMsg.GetErrors(Errors);
        // [WHEN] Each recovery is inspected, including the shared preconditions and count mismatch.
        foreach Entry in Errors do begin
            Recovery := CopyLib.MsgText(Entry.AsObject(), 'fix');
            // [THEN] Only UseEnqueue recommends queueing, with all eligibility conditions and a slice fallback.
            if Recovery.Contains('Enqueue') then begin
                QueueErrors += 1;
                Assert.AreEqual('UseEnqueue: nothing was written.', CopyLib.MsgText(Entry.AsObject(), 'error'), 'Queue advice belongs only to the oversized refusal');
                Assert.AreEqual('The mapping has more than 5000 source rows for a foreground run that did not come through the dispatcher (a playbook step or MCP). An outer timeout still applies.', CopyLib.MsgText(Entry.AsObject(), 'when'), 'Queue advice applies only above the cap');
                Assert.IsTrue(Recovery.Contains('only for an open mapping while setup mode is off'), 'Queue eligibility');
                Assert.IsTrue(Recovery.Contains('Otherwise narrow the source filter to at most 5000 rows'), 'Ineligible copies use bounded slices');
                Assert.IsTrue(Recovery.Contains('Preview again, then use Orchestrator.CopyMapping.Run'), 'Slices use fresh Preview and foreground Run');
                Assert.IsTrue(Recovery.Contains('restricted mappings need setup mode'), 'Restricted slices require setup mode');
            end;
        end;
        Assert.AreEqual(1, QueueErrors, 'Exactly one oversized-copy recovery mentions Enqueue');
    end;

    /// <summary>#349 AC26 (ruling 7766502249 §5) and #360: with setup mode on, a clean Preview above 5000 rows stays on the slice text, in 1033 and 1039. A dispatcher Run is no longer capped and is covered by Scenario_AC360_PlaybookAbove5000_Runs.</summary>
    [Test]
    procedure Scenario_AC26_SetupOn5001_PreviewAndRunPointToSlice()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        Wizard: TestPage "Setup Mode Wizard ori";
        ApprovalRequest: JsonObject;
        ApprovalResponse: JsonObject;
        PreviewEn: JsonObject;
        PreviewIs: JsonObject;
        SavedLanguage: Integer;
    begin
        // [GIVEN] An open mapping with 5001 source rows and real setup mode with an approved source.
        CopyLib.MsgSetup(Mapping, 5001);
        Mapping.Get(Mapping.ID);
        SavedLanguage := GlobalLanguage();
        Wizard.OpenEdit();
        Wizard.Next.Invoke();
        Wizard.Finish.Invoke();
        Commit();
        ApprovalRequest.Add('action', 'Approve');
        ApprovalResponse := CopyLib.MsgDispatchFrom("Message Type ori"::"Session.Source.Approve", ApprovalRequest, false, 'X-COPY349');
        // [WHEN] Preview is called in 1033 and 1039. Preview nextStep stays classification-based.
        GlobalLanguage(1033);
        PreviewEn := CopyLib.MsgDispatchFrom("Message Type ori"::"Orchestrator.CopyMapping.Preview", CopyLib.MsgRequest(Mapping.Code, 'schema'), false, 'X-COPY349');
        GlobalLanguage(1039);
        PreviewIs := CopyLib.MsgDispatchFrom("Message Type ori"::"Orchestrator.CopyMapping.Preview", CopyLib.MsgRequest(Mapping.Code, 'schema'), false, 'X-COPY349');
        // End the window before assertions, including when a response is wrong.
        GlobalLanguage(SavedLanguage);
        Wizard.OpenEdit();
        Wizard.EndSetupMode.Invoke();
        Commit();
        // [THEN] Preview points to the slice text and writes nothing.
        CopyLib.MsgAssertSuccess(ApprovalResponse);
        Assert.AreEqual('Success', CopyLib.MsgText(PreviewEn, 'status'), 'Setup-on Preview succeeds');
        Assert.AreEqual(SliceExpectedLbl, CopyLib.MsgText(PreviewEn, 'nextStep'), 'English Preview slice next step');
        Assert.AreEqual(SliceIcelandicTok, CopyLib.MsgText(PreviewIs, 'nextStep'), 'is-IS Preview slice next step');
        Assert.IsTrue(Target.IsEmpty(), 'Preview wrote nothing');
        CopyLib.MsgCleanup();
    end;

    /// <summary>#349 AC27-AC29 and AC35 (ruling 7766502249 §5): Preview, Run and CopyRun.Get guidance names foreground Run, limits Enqueue to open mappings with setup mode off, and never says 'Start the copy as a job'.</summary>
    [Test]
    procedure Scenario_AC27_AC29_RelatedAndWorkflowGuidance()
    var
        PreviewMsg: Codeunit "Copy Preview Msg ori";
        RunMsg: Codeunit "Copy Run Msg ori";
        RunGetMsg: Codeunit "Copy Run Get Msg ori";
        EnqueueMsg: Codeunit "Copy Enqueue Msg ori";
        Related: JsonArray;
        Workflow: JsonObject;
        Written: Text;
    begin
        PreviewMsg.GetRelated(Related);
        PreviewMsg.GetWorkflow(Workflow);
        CopyLib.AssertGuidance(Related, Workflow, 'Preview');
        Clear(Related);
        Clear(Workflow);
        RunMsg.GetRelated(Related);
        RunMsg.GetWorkflow(Workflow);
        CopyLib.AssertGuidance(Related, Workflow, 'Run');
        Clear(Related);
        Clear(Workflow);
        RunGetMsg.GetRelated(Related);
        RunGetMsg.GetWorkflow(Workflow);
        CopyLib.AssertGuidance(Related, Workflow, 'CopyRun.Get');
        Clear(Workflow);
        EnqueueMsg.GetWorkflow(Workflow);
        Workflow.WriteTo(Written);
        Assert.IsFalse(Written.Contains('Start the copy as a job'), 'Enqueue workflow: no job-start step');
        Assert.IsTrue(Written.Contains('Orchestrator.CopyMapping.Run'), 'Enqueue workflow names Run');
    end;

    /// <summary>#349 AC30-AC35 (ruling 7766502249 §5): Run notes and the Help overview route the take-over through foreground Run; Enqueue appears only with its setup-off/open condition and the ForegroundOnly refusal.</summary>
    [Test]
    procedure Scenario_AC30_AC35_HelpAndNotesGuidance()
    var
        RunMsg: Codeunit "Copy Run Msg ori";
        Help: Codeunit "Help ori";
        Notes: Text;
        Overview: Text;
        SavedLanguage: Integer;
    begin
        SavedLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        RunMsg.GetNotes(Notes);
        Overview := Help.GetOverview();
        GlobalLanguage(SavedLanguage);
        Assert.IsFalse(Notes.Contains('Enqueue accepts'), 'AC30: SetupModeLbl has no Enqueue accepts');
        Assert.IsFalse(Overview.Contains('then Orchestrator.CopyMapping.Enqueue'), 'AC31: no Enqueue as the step after Preview');
        Assert.IsTrue(Overview.Contains('call Orchestrator.CopyMapping.Preview and then Orchestrator.CopyMapping.Run in setup mode'), 'AC32: Step5 names Run');
        Assert.IsFalse(Overview.Contains('→ `Orchestrator.CopyMapping.Enqueue`'), 'AC33: take-over line has no Enqueue arrow');
        Assert.IsTrue(Overview.Contains('→ fix → `Orchestrator.CopyMapping.Run` in the foreground'), 'AC33: take-over line routes to Run');
        Assert.IsTrue(Overview.Contains('refused with ForegroundOnly while setup mode is on'), 'AC34: Enqueue roster row names ForegroundOnly');
        Assert.IsFalse(Overview.Contains('Start the copy as a job'), 'AC35: no job-start text in help');
        Assert.IsFalse(Overview.Contains('Start a copy mapping as a job'), 'AC34: roster row no longer an unconditional job start');
    end;

    /// <summary>#349 AC36-AC37 (ruling 7766502249 §5): the Enqueue effect keeps kind write and describes all three queue outcomes; the ForegroundOnly example is labelled setup-on.</summary>
    [Test]
    procedure Scenario_AC36_AC37_EnqueueEffectAndExamples()
    var
        EnqueueMsg: Codeunit "Copy Enqueue Msg ori";
        Effect: JsonObject;
        Examples: JsonArray;
        Written: Text;
    begin
        EnqueueMsg.GetEffect(Effect);
        Effect.WriteTo(Written);
        Assert.IsTrue(Written.Contains('"write"'), 'AC36: effect kind stays write');
        Assert.IsTrue(Written.Contains('Setup mode off and an open mapping: creates one Job Queue Entry'), 'AC36: open, setup-off outcome');
        Assert.IsTrue(Written.Contains('Setup mode on: refused with ForegroundOnly, nothing queued.'), 'AC36: setup-on outcome');
        Assert.IsTrue(Written.Contains('Setup mode off and a restricted mapping: refused with SetupModeRequired, nothing queued.'), 'AC36: restricted outcome');
        EnqueueMsg.GetExamples(Examples);
        Examples.WriteTo(Written);
        Written := Written.Replace('\"', '"');
        Assert.IsTrue(Written.Contains('Enqueue while setup mode is on (setup-on refusal, not universal)'), 'AC37: ForegroundOnly example labelled setup-on');
        Assert.IsTrue(Written.Contains('"received":"ForegroundOnly"'), 'AC37: example carries received ForegroundOnly');
        Assert.IsTrue(Written.Contains('"received":"SetupModeRequired"'), 'AC37: restricted setup-off example');
        Assert.IsTrue(Written.Contains('Enqueue an open mapping (setup mode off)'), 'AC37: accepted example labelled setup-off');
    end;

    /// <summary>#349 AC10-AC15 (ruling 7766502249 §3): with setup mode off, direct EnqueueConfirmed, the single-mapping job after an open mapping becomes restricted, and the no-record-ID job over a restricted non-manual selection all raise the localized SetupModeRequired error before transfer; no job, run or fixture row is written.</summary>
    [Test]
    procedure Scenario_AC10_AC15_RestrictedStartupSetupOff()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Target: Record "Copy Marker Target ori";
        Entry: Record "Job Queue Entry";
        EmptyEntry: Record "Job Queue Entry";
        Engine: Codeunit "Internal Copy Table ori";
        Bound: Codeunit "Data Copy Tests ori";
        Languages: List of [Integer];
        LanguageId: Integer;
        SavedLanguage: Integer;
        JobsBefore: Integer;
        RunsBefore: Integer;
        Expected: Text;
    begin
        // [GIVEN] An owned, open, non-manual mapping that was valid when it was queued, then classified restricted; setup mode off.
        CopyLib.NativeSetup(Mapping, 1);
        Mapping.Get(Mapping.ID);
        Mapping.TestField("Manual Copy", false);
        Entry."Record ID to Process" := Mapping.RecordId();
        JobsBefore := Entry.Count();
        RunsBefore := CopyRun.Count();
        SavedLanguage := GlobalLanguage();
        Languages.Add(1033);
        Languages.Add(1039);
        Bound.NativeSetPolicyCase(1);
        BindSubscription(Bound);
        foreach LanguageId in Languages do begin
            GlobalLanguage(LanguageId);
            if LanguageId = 1039 then
                Expected := 'ORI-COPY-SetupModeRequired: Copy Table keyrist aðeins í uppsetningarham. Kveiktu á uppsetningarham til að flytja inn gögn.'
            else
                Expected := 'ORI-COPY-SetupModeRequired: Copy Table runs only in setup mode. Turn on setup mode to import data.';
            // [WHEN] Direct EnqueueConfirmed. [THEN] Localized SetupModeRequired, no queue entry.
            asserterror Engine.EnqueueConfirmed(Mapping.ID, Mapping.Version);
            Assert.AreEqual(Expected, GetLastErrorText(), 'AC10 EnqueueConfirmed ' + Format(LanguageId));
            // [WHEN] The single-mapping job starts. [THEN] Same error before transfer.
            asserterror Codeunit.Run(Codeunit::"Copy Table Job Queue ori", Entry);
            Assert.AreEqual(Expected, GetLastErrorText(), 'AC11/AC12 single-mapping job ' + Format(LanguageId));
            // [WHEN] The no-record-ID job starts over the owned non-manual selection. [THEN] Same error before transfer.
            asserterror Codeunit.Run(Codeunit::"Copy Table Job Queue ori", EmptyEntry);
            Assert.AreEqual(Expected, GetLastErrorText(), 'AC14 no-record-ID job ' + Format(LanguageId));
        end;
        GlobalLanguage(SavedLanguage);
        UnbindSubscription(Bound);
        Assert.AreEqual(JobsBefore, Entry.Count(), 'AC10: no queue entry');
        Assert.AreEqual(RunsBefore, CopyRun.Count(), 'AC13/AC15: no run record');
        Assert.IsTrue(Target.IsEmpty(), 'AC13/AC15: no fixture write');
        CopyLib.NativeCleanup();
    end;

    /// <summary>#338 AC01: a PrimaryKey trial on an empty read-restricted write-open target plans every insert.</summary>
    [Test]
    procedure Scenario_AC01_RestrictedTrialWouldInsert()
    var
        Mapping: Record "Copy Table Mapping ori";
        TempIssues: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori" temporary;
        Bound: Codeunit "Data Copy Tests ori";
        Engine: Codeunit "Internal Copy Table ori";
        WouldInsert: Integer;
        WouldModify: Integer;
        WouldSkip: Integer;
    begin
        CopyLib.BindRestrictedTarget(Bound, Mapping, CopyLib.RestrictedRows());
        Engine.Preview(Mapping.ID, true, false, WouldInsert, WouldModify, WouldSkip, TempIssues);
        CopyLib.UnbindRestrictedTarget(Bound);
        Assert.AreEqual(CopyLib.RestrictedRows(), WouldInsert, 'Trial would insert every source row');
        CopyLib.NativeCleanup();
    end;

    /// <summary>#338 AC02: that trial records no issue rows.</summary>
    [Test]
    procedure Scenario_AC02_RestrictedTrialNoIssues()
    var
        Mapping: Record "Copy Table Mapping ori";
        TempIssues: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori" temporary;
        Bound: Codeunit "Data Copy Tests ori";
        Engine: Codeunit "Internal Copy Table ori";
        WouldInsert: Integer;
        WouldModify: Integer;
        WouldSkip: Integer;
    begin
        CopyLib.BindRestrictedTarget(Bound, Mapping, CopyLib.RestrictedRows());
        Engine.Preview(Mapping.ID, true, false, WouldInsert, WouldModify, WouldSkip, TempIssues);
        CopyLib.UnbindRestrictedTarget(Bound);
        Assert.AreEqual(0, TempIssues.Count(), 'Trial wouldFail 0');
        CopyLib.NativeCleanup();
    end;

    /// <summary>#338 AC03: the first run inserts every source row on the restricted target.</summary>
    [Test]
    procedure Scenario_AC03_RestrictedRunInsertsRows()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Bound: Codeunit "Data Copy Tests ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
    begin
        CopyLib.BindRestrictedTarget(Bound, Mapping, CopyLib.RestrictedRows());
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        CopyLib.UnbindRestrictedTarget(Bound);
        Assert.AreEqual(CopyLib.RestrictedRows(), Target.Count(), 'Run inserted every source row');
        CopyLib.NativeCleanup();
    end;

    /// <summary>#338 AC04: the first run completes.</summary>
    [Test]
    procedure Scenario_AC04_RestrictedRunCompleted()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Bound: Codeunit "Data Copy Tests ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
    begin
        CopyLib.BindRestrictedTarget(Bound, Mapping, CopyLib.RestrictedRows());
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        CopyLib.UnbindRestrictedTarget(Bound);
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Run completed');
        CopyLib.NativeCleanup();
    end;

    /// <summary>#338 AC05: after the insert, a changed non-key field trials as a modify.</summary>
    [Test]
    procedure Scenario_AC05_RestrictedTrialWouldModify()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        TempIssues: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori" temporary;
        Bound: Codeunit "Data Copy Tests ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
        WouldInsert: Integer;
        WouldModify: Integer;
        WouldSkip: Integer;
    begin
        CopyLib.BindRestrictedTarget(Bound, Mapping, CopyLib.RestrictedRows());
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        CopyLib.ChangeRestrictedSourceAmounts();
        Commit();
        Engine.Preview(Mapping.ID, true, false, WouldInsert, WouldModify, WouldSkip, TempIssues);
        CopyLib.UnbindRestrictedTarget(Bound);
        Assert.AreEqual(CopyLib.RestrictedRows(), WouldModify, 'Trial would modify every row');
        CopyLib.NativeCleanup();
    end;

    /// <summary>#338 AC06: that rerun trial plans no inserts.</summary>
    [Test]
    procedure Scenario_AC06_RestrictedTrialNoInsert()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        TempIssues: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori" temporary;
        Bound: Codeunit "Data Copy Tests ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
        WouldInsert: Integer;
        WouldModify: Integer;
        WouldSkip: Integer;
    begin
        CopyLib.BindRestrictedTarget(Bound, Mapping, CopyLib.RestrictedRows());
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        CopyLib.ChangeRestrictedSourceAmounts();
        Commit();
        Engine.Preview(Mapping.ID, true, false, WouldInsert, WouldModify, WouldSkip, TempIssues);
        CopyLib.UnbindRestrictedTarget(Bound);
        Assert.AreEqual(0, WouldInsert, 'Trial would insert nothing on the rerun');
        CopyLib.NativeCleanup();
    end;

    /// <summary>#338 AC07: the rerun modifies every row.</summary>
    [Test]
    procedure Scenario_AC07_RestrictedRerunModified()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Bound: Codeunit "Data Copy Tests ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
    begin
        CopyLib.BindRestrictedTarget(Bound, Mapping, CopyLib.RestrictedRows());
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        CopyLib.ChangeRestrictedSourceAmounts();
        Commit();
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        CopyLib.UnbindRestrictedTarget(Bound);
        Assert.AreEqual(CopyLib.RestrictedRows(), CopyRun.Modified, 'Rerun modified every row');
        CopyLib.NativeCleanup();
    end;

    /// <summary>#338 AC08: the rerun completes.</summary>
    [Test]
    procedure Scenario_AC08_RestrictedRerunCompleted()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Bound: Codeunit "Data Copy Tests ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
    begin
        CopyLib.BindRestrictedTarget(Bound, Mapping, CopyLib.RestrictedRows());
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        CopyLib.ChangeRestrictedSourceAmounts();
        Commit();
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        CopyLib.UnbindRestrictedTarget(Bound);
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Rerun completed');
        CopyLib.NativeCleanup();
    end;

    /// <summary>#338 AC09: Preview of the restricted target does not return marker text.</summary>
    [Test]
    procedure Scenario_AC09_RestrictedPreviewResponseNoValues()
    var
        Mapping: Record "Copy Table Mapping ori";
        Bound: Codeunit "Data Copy Tests ori";
        Response: JsonObject;
        Text: Text;
    begin
        CopyLib.BindRestrictedTarget(Bound, Mapping, CopyLib.RestrictedRows());
        Mapping.Code := 'BIFT-338';
        Mapping.Modify(true);
        Commit();
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", CopyLib.MsgRequest(Mapping.Code, 'trial'));
        CopyLib.UnbindRestrictedTarget(Bound);
        CopyLib.MsgAssertSuccess(Response);
        Response.WriteTo(Text);
        Assert.IsFalse(Text.Contains('ZX-LEAK'), 'No marker in Preview');
        CopyLib.MsgCleanup();
    end;

    /// <summary>#338 AC10: Run of the restricted target does not return marker text.</summary>
    [Test]
    procedure Scenario_AC10_RestrictedRunResponseNoValues()
    var
        Mapping: Record "Copy Table Mapping ori";
        Bound: Codeunit "Data Copy Tests ori";
        Response: JsonObject;
        Text: Text;
    begin
        CopyLib.BindRestrictedTarget(Bound, Mapping, CopyLib.RestrictedRows());
        Mapping.Code := 'BIFT-338';
        Mapping.Modify(true);
        Commit();
        Mapping.Get(Mapping.ID);
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLib.MsgConfirm(Mapping, CopyLib.RestrictedRows()));
        CopyLib.UnbindRestrictedTarget(Bound);
        CopyLib.MsgAssertSuccess(Response);
        Response.WriteTo(Text);
        Assert.IsFalse(Text.Contains('ZX-LEAK'), 'No marker in Run');
        CopyLib.MsgCleanup();
    end;

    /// <summary>#338 AC11: missing Business Central read permission stops the run.</summary>
    [Test]
    procedure Scenario_AC11_NoTargetReadStopped()
    var
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
    begin
        CopyLib.ExecuteWithoutTargetRead(CopyRun);
        Assert.AreEqual(CopyRun.Status::Stopped, CopyRun.Status, 'Run stopped');
        CopyLib.NativeCleanup();
    end;

    /// <summary>#338 AC12: missing Business Central read permission is issue code Policy.</summary>
    [Test]
    procedure Scenario_AC12_NoTargetReadIssuePolicy()
    var
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
    begin
        CopyLib.ExecuteWithoutTargetRead(CopyRun);
        Assert.AreEqual(CopyRun."Issue Code"::Policy, CopyRun."Issue Code", 'Issue code Policy');
        CopyLib.NativeCleanup();
    end;

    /// <summary>#338 AC13: the Policy issue is stored at target field 0 and source field 0.</summary>
    [Test]
    procedure Scenario_AC13_NoTargetReadIssueFieldsZero()
    var
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Issue: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori";
    begin
        CopyLib.ExecuteWithoutTargetRead(CopyRun);
        Assert.IsTrue(Issue.Get(CopyRun.ID, Issue.Code::Policy, 0, 0), 'Policy issue at field 0/0');
        CopyLib.NativeCleanup();
    end;

    /// <summary>#338 AC14: the refused run writes no target row.</summary>
    [Test]
    procedure Scenario_AC14_NoTargetReadNoWrite()
    var
        Target: Record "Copy Marker Target ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
    begin
        CopyLib.ExecuteWithoutTargetRead(CopyRun);
        Assert.IsTrue(Target.IsEmpty(), 'Target stays empty');
        CopyLib.NativeCleanup();
    end;

    /// <summary>#338 AC15: the restricted trial insert holds under language 1039.</summary>
    [Test]
    procedure Scenario_AC15_RestrictedTrialWouldInsert1039()
    var
        SavedLanguage: Integer;
    begin
        SavedLanguage := GlobalLanguage();
        GlobalLanguage(1039);
        Scenario_AC01_RestrictedTrialWouldInsert();
        GlobalLanguage(SavedLanguage);
    end;

    /// <summary>#338 AC16: the restricted rerun modify holds under language 1039.</summary>
    [Test]
    procedure Scenario_AC16_RestrictedRerunModified1039()
    var
        SavedLanguage: Integer;
    begin
        SavedLanguage := GlobalLanguage();
        GlobalLanguage(1039);
        Scenario_AC07_RestrictedRerunModified();
        GlobalLanguage(SavedLanguage);
    end;

    /// <summary>#369 AC01: a Blob field is sensitive by type although Foundation reports nothing.</summary>
    [Test]
    procedure Scenario_AC01_ClassifierBlob()
    var
        Check: Codeunit "Copy Mapping Check ori";
    begin
        Assert.IsTrue(Check.IsSensitiveField(Database::"Copy Marker Source ori", 5), 'Blob is sensitive');
    end;

    /// <summary>#369 AC02: a Media field is sensitive by type.</summary>
    [Test]
    procedure Scenario_AC02_ClassifierMedia()
    var
        Check: Codeunit "Copy Mapping Check ori";
    begin
        Assert.IsTrue(Check.IsSensitiveField(Database::"Copy Marker Source ori", 6), 'Media is sensitive');
    end;

    /// <summary>#369 AC03: a MediaSet field is sensitive by type.</summary>
    [Test]
    procedure Scenario_AC03_ClassifierMediaSet()
    var
        Check: Codeunit "Copy Mapping Check ori";
    begin
        Assert.IsTrue(Check.IsSensitiveField(Database::"Copy Marker Source ori", 7), 'MediaSet is sensitive');
    end;

    /// <summary>#369 AC04: an open Text field is not sensitive.</summary>
    [Test]
    procedure Scenario_AC04_ClassifierOpenText()
    var
        Check: Codeunit "Copy Mapping Check ori";
    begin
        Assert.IsFalse(Check.IsSensitiveField(Database::"Copy Marker Source ori", 2), 'Open text is not sensitive');
    end;

    /// <summary>#369 AC05: a field that Foundation restricts is sensitive.</summary>
    [Test]
    procedure Scenario_AC05_ClassifierFoundation()
    var
        Bound: Codeunit "Data Copy Tests ori";
        Check: Codeunit "Copy Mapping Check ori";
    begin
        Bound.NativeSetPolicyCase(3);
        BindSubscription(Bound);
        Assert.IsTrue(Check.IsSensitiveField(Database::"Copy Marker Source ori", 2), 'Foundation restriction is sensitive');
        UnbindSubscription(Bound);
    end;

    /// <summary>#369 AC06: a probe failure fails closed.</summary>
    [Test]
    procedure Scenario_AC06_ProbeFailureFailsClosed()
    var
        Bound: Codeunit "Data Copy Tests ori";
        Check: Codeunit "Copy Mapping Check ori";
    begin
        Bound.NativeSetPolicyCase(4);
        BindSubscription(Bound);
        asserterror Check.IsSensitiveField(Database::"Copy Marker Source ori", 2);
        Assert.ExpectedError('ORI-COPY-ClassificationFailed');
        UnbindSubscription(Bound);
    end;

    /// <summary>#369 AC07: the failure text discards the subscriber text.</summary>
    [Test]
    procedure Scenario_AC07_ProbeFailureSanitised()
    var
        Bound: Codeunit "Data Copy Tests ori";
        Check: Codeunit "Copy Mapping Check ori";
    begin
        Bound.NativeSetPolicyCase(4);
        BindSubscription(Bound);
        asserterror Check.IsSensitiveField(Database::"Copy Marker Source ori", 2);
        Assert.IsFalse(GetLastErrorText().Contains('CLASSIFIER_348'), 'Subscriber text is discarded');
        UnbindSubscription(Bound);
    end;

    /// <summary>#369 AC08: authoring a header whose view filters a Media field is refused with InvalidFilter (parser or type branch).</summary>
    [Test]
    procedure Scenario_AC08_MediaFilterAuthoring()
    var
        Mapping: Record "Copy Table Mapping ori";
        Check: Codeunit "Copy Mapping Check ori";
    begin
        CopyLib.MsgSetup(Mapping, 1);
        Mapping.Get(Mapping.ID);
        Mapping."Source Table View" := 'WHERE(Picture=FILTER(<>''''))';
        asserterror Check.ValidateHeader(Mapping);
        Assert.ExpectedError('InvalidFilter');
        CopyLib.MsgCleanup();
    end;

    /// <summary>#369 AC09: Preview of a stored restricted-field filter answers Policy.</summary>
    [Test]
    procedure Scenario_AC09_FilterPreviewRefused()
    var
        Mapping: Record "Copy Table Mapping ori";
    begin
        CopyLib.Z4StoredFilter(Mapping, 'Value');
        CopyLib.Z4AssertPolicy(CopyLib.Z4Dispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", CopyLib.MsgRequest(Mapping.Code, 'simulate')));
        CopyLib.MsgCleanup();
    end;

    /// <summary>#369 AC10: the refused Preview carries no counts.</summary>
    [Test]
    procedure Scenario_AC10_RefusedPreviewNoCounts()
    var
        Mapping: Record "Copy Table Mapping ori";
        Text: Text;
    begin
        CopyLib.Z4StoredFilter(Mapping, 'Value');
        Text := CopyLib.MsgJsonText(CopyLib.Z4Dispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", CopyLib.MsgRequest(Mapping.Code, 'simulate')));
        Assert.IsTrue(Text.Contains('Policy'), Text);
        Assert.IsFalse(Text.Contains('expectedCount') or Text.Contains('sourceMatched') or Text.Contains('wouldInsert'), 'No counts: ' + Text);
        CopyLib.MsgCleanup();
    end;

    /// <summary>#369 AC11: Run of the same view answers Policy.</summary>
    [Test]
    procedure Scenario_AC11_FilterRunRefused()
    var
        Mapping: Record "Copy Table Mapping ori";
    begin
        CopyLib.Z4StoredFilter(Mapping, 'Value');
        CopyLib.Z4AssertPolicy(CopyLib.Z4Dispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLib.MsgConfirm(Mapping, 1)));
        CopyLib.MsgCleanup();
    end;

    /// <summary>#369 AC12: the refused Run writes nothing.</summary>
    [Test]
    procedure Scenario_AC12_RefusedRunWritesNothing()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        Before: Integer;
    begin
        CopyLib.Z4StoredFilter(Mapping, 'Value');
        Before := Target.Count();
        CopyLib.Z4AssertPolicy(CopyLib.Z4Dispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLib.MsgConfirm(Mapping, 1)));
        Assert.AreEqual(Before, Target.Count(), 'Refused Run writes nothing');
        CopyLib.MsgCleanup();
    end;

    /// <summary>#369 AC13: Enqueue of the same view answers Policy.</summary>
    [Test]
    procedure Scenario_AC13_FilterEnqueueRefused()
    var
        Mapping: Record "Copy Table Mapping ori";
    begin
        CopyLib.Z4StoredFilter(Mapping, 'Value');
        CopyLib.Z4AssertPolicy(CopyLib.Z4Dispatch("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", CopyLib.MsgConfirm(Mapping, 1)));
        CopyLib.MsgCleanup();
    end;

    /// <summary>#369 AC14: the refused Enqueue creates no job.</summary>
    [Test]
    procedure Scenario_AC14_RefusedEnqueueNoJob()
    var
        Mapping: Record "Copy Table Mapping ori";
        Job: Record "Job Queue Entry";
        Before: Integer;
    begin
        CopyLib.Z4StoredFilter(Mapping, 'Value');
        Before := Job.Count();
        CopyLib.Z4AssertPolicy(CopyLib.Z4Dispatch("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", CopyLib.MsgConfirm(Mapping, 1)));
        Assert.AreEqual(Before, Job.Count(), 'Refused Enqueue creates no job');
        CopyLib.MsgCleanup();
    end;

    /// <summary>#369 AC15: a filter on the open No. field keeps today's Preview count.</summary>
    [Test]
    procedure Scenario_AC15_OpenFilterPreserved()
    var
        Mapping: Record "Copy Table Mapping ori";
        Bound: Codeunit "Data Copy Tests ori";
        Response: JsonObject;
    begin
        CopyLib.Z4StoredFilter(Mapping, 'No.');
        Bound.NativeSetPolicyCase(3);
        BindSubscription(Bound);
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", CopyLib.MsgRequest(Mapping.Code, 'simulate'));
        UnbindSubscription(Bound);
        CopyLib.MsgAssertSuccess(Response);
        Assert.AreEqual(1, CopyLib.MsgGetInt(Response, 'expectedCount'), 'Open filter keeps the count');
        CopyLib.MsgCleanup();
    end;

    /// <summary>#369 AC25: a stored Constant rule with a Media source makes Run answer Policy.</summary>
    [Test]
    procedure Scenario_AC25_StoredZ5RunRefused()
    var
        Mapping: Record "Copy Table Mapping ori";
    begin
        CopyLib.Z5StoredRule(Mapping);
        CopyLib.Z4AssertPolicy(CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLib.MsgConfirm(Mapping, 2)));
        CopyLib.MsgCleanup();
    end;

    /// <summary>#369 AC26: that refused Run writes nothing.</summary>
    [Test]
    procedure Scenario_AC26_StoredZ5WritesNothing()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
    begin
        CopyLib.Z5StoredRule(Mapping);
        CopyLib.Z4AssertPolicy(CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLib.MsgConfirm(Mapping, 2)));
        Assert.IsTrue(Target.IsEmpty(), 'Refused Run writes nothing');
        CopyLib.MsgCleanup();
    end;

    /// <summary>#369 AC27: a Media to Media Copy rule is reported sensitive in the Preview schema.</summary>
    [Test]
    procedure Scenario_AC27_MediaFlaggedSensitive()
    var
        Mapping: Record "Copy Table Mapping ori";
        Response: JsonObject;
    begin
        CopyLib.MediaMapping(Mapping);
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", CopyLib.MsgRequest(Mapping.Code, 'schema'));
        CopyLib.MsgAssertSuccess(Response);
        Assert.IsTrue(CopyLib.MsgJsonText(Response).Contains('"sourceField":"Picture","sensitive":true'), CopyLib.MsgJsonText(Response));
        CopyLib.MsgCleanup();
    end;

    /// <summary>#369 AC28: classifying a Media field as sensitive does not make the mapping restricted.</summary>
    [Test]
    procedure Scenario_AC28_TypeKeepsEligibility()
    var
        Mapping: Record "Copy Table Mapping ori";
        Check: Codeunit "Copy Mapping Check ori";
    begin
        CopyLib.MediaMapping(Mapping);
        Assert.IsFalse(Check.IsRestrictedMapping(Mapping), 'Type classification keeps eligibility');
        CopyLib.MsgCleanup();
    end;

    /// <summary>#369 AC29: Preview trial with an insert candidate leaves the target row count unchanged.</summary>
    [Test]
    procedure Scenario_AC29_TrialInsertNoRow()
    var
        Target: Record "Copy Marker Target ori";
        Bound: Codeunit "Data Copy Tests ori";
    begin
        CopyLib.TrialPreview(false, Bound);
        Assert.AreEqual(0, Target.Count(), 'Trial inserts no row');
        CopyLib.MsgCleanup();
    end;

    /// <summary>#369 AC30: trial fires no OnBeforeInsertEvent on the target.</summary>
    [Test]
    procedure Scenario_AC30_TrialNoInsertTrigger()
    var
        Bound: Codeunit "Data Copy Tests ori";
    begin
        CopyLib.TrialPreview(false, Bound);
        Assert.AreEqual(0, Bound.TrialInserts(), 'Trial fires no OnBeforeInsert');
        CopyLib.MsgCleanup();
    end;

    /// <summary>#369 AC31: trial with a modify candidate fires no OnBeforeModifyEvent.</summary>
    [Test]
    procedure Scenario_AC31_TrialNoModifyTrigger()
    var
        Bound: Codeunit "Data Copy Tests ori";
    begin
        CopyLib.TrialPreview(true, Bound);
        Assert.AreEqual(0, Bound.TrialModifies(), 'Trial fires no OnBeforeModify');
        CopyLib.MsgCleanup();
    end;

    /// <summary>#369 AC32: trial leaves the stored target Value unchanged.</summary>
    [Test]
    procedure Scenario_AC32_TrialModifyNoChange()
    var
        Target: Record "Copy Marker Target ori";
        Bound: Codeunit "Data Copy Tests ori";
    begin
        CopyLib.TrialPreview(true, Bound);
        Target.Get(1);
        Assert.AreEqual('ZX-OLD', Target.Value, 'Stored value is unchanged');
        Assert.AreEqual(1, Target.Count(), 'No row added');
        CopyLib.MsgCleanup();
    end;

    /// <summary>#369 AC33: trial fires no OnBeforeValidateEvent on the target.</summary>
    [Test]
    procedure Scenario_AC33_TrialNoValidation()
    var
        Bound: Codeunit "Data Copy Tests ori";
    begin
        CopyLib.TrialPreview(false, Bound);
        Assert.AreEqual(0, Bound.TrialValidates(), 'Trial fires no OnBeforeValidate');
        CopyLib.MsgCleanup();
    end;

    /// <summary>#407 AC1/AC4: Remaining Amount and Remaining Amt. (LCY) of open, partly paid and closed entries arrive; one FlowField feeds two targets; atomic and non-atomic.</summary>
    [Test]
    procedure AC407_AC1_RemainingAmountOpenPartlyClosed()
    var
        Mapping: Record "Copy Table Mapping ori";
    begin
        CopyLib.Setup407Vendor(Mapping, 3);
        CopyLib.Run407Vendor(Mapping, true, 3);
        CopyLib.Setup407Vendor(Mapping, 3);
        CopyLib.Run407Vendor(Mapping, false, 3);
        CopyLib.Cleanup407();
    end;

    /// <summary>#407 AC4: 1 000 rows with FlowFields in several ID batches, exact values and counts.</summary>
    [Test]
    procedure AC407_AC4_ThousandRowsFlowFields()
    var
        Mapping: Record "Copy Table Mapping ori";
    begin
        CopyLib.Setup407Vendor(Mapping, 1000);
        Mapping."Batch Size" := 300;
        Mapping.Modify(true);
        Commit();
        CopyLib.Run407Vendor(Mapping, true, 1000);
        CopyLib.Cleanup407();
    end;

    /// <summary>#407 AC2: the Date Filter FlowFilter reaches the RecordRef that reads the values (100 at the cutoff, 140 unfiltered), atomic and non-atomic; the check shows it.</summary>
    [Test]
    procedure AC407_AC2_CustomerNetChangeDateFilter()
    begin
        CopyLib.Run407Customer(true);
        CopyLib.Run407Customer(false);
        CopyLib.Cleanup407();
    end;

    /// <summary>#407 review: adding FlowFilters keeps the ordinary row filter, so a one-row mapping is counted as one row against a bound of 1.</summary>
    [Test]
    procedure AC407_FilteredAtomicBoundKeepsRowFilter()
    var
        Mapping: Record "Copy Table Mapping ori";
        Vle: Record "Vendor Ledger Entry";
        Setup: Record "Scheduler Setup ori";
        Engine: Codeunit "Internal Copy Table ori";
        HadSetup: Boolean;
        OldMax: Integer;
    begin
        CopyLib.Setup407Vendor(Mapping, 3);
        Vle.SetRange("Vendor No.", 'ZX407V');
        Vle.SetRange("Document No.", 'ZX407-1');
        Mapping.Get(Mapping.ID);
        Mapping.SetViewAsFilter(Vle.GetView(false));
        Mapping.Modify(true);
        HadSetup := Setup.Get();
        OldMax := Setup."Atomic Max Rows";
        Setup."Atomic Max Rows" := 1;
        if HadSetup then
            Setup.Modify(false)
        else
            Setup.Insert(false);
        Mapping.Get(Mapping.ID);
        Assert.AreEqual(1, Engine.AtomicSourceCount(Mapping), 'Only the filtered row is counted');
        Setup."Atomic Max Rows" := OldMax;
        if HadSetup then
            Setup.Modify(false)
        else
            Setup.Delete(false);
        CopyLib.Cleanup407();
    end;

    /// <summary>#407 review: replacing only the saved FlowFilter changes the configuration, so Version increases and an earlier preview is stale.</summary>
    [Test]
    procedure AC407_FlowFilterReplacementBumpsVersion()
    var
        Mapping: Record "Copy Table Mapping ori";
        Customer: Record Customer;
        OldVersion: Integer;
    begin
        CopyLib.Cleanup407();
        CopyLib.NewMapping407(Mapping, 'BIFT-407-C', Database::Customer);
        CopyLib.Add407Rule(Mapping, 1, 1);
        Customer.SetRange("No.", 'ZX407C');
        Customer.SetFilter("Date Filter", '..%1', 20261130D);
        Mapping.SetViewAsFilter(Customer.GetView(false));
        Mapping.Modify(true);
        Commit();
        Mapping.Get(Mapping.ID);
        OldVersion := Mapping.Version;
        Customer.SetRange("Date Filter");
        Mapping.SetViewAsFilter(Customer.GetView(false));
        Mapping.Modify(true);
        Mapping.Get(Mapping.ID);
        Assert.IsTrue(Mapping.Version > OldVersion, 'Version increases when only the FlowFilter is replaced');
        CopyLib.Cleanup407();
    end;

    /// <summary>#407 review: the source lookup of the rule page offers a FlowField and saves it; the destination lookup offers Normal fields only.</summary>
    [Test]
    [HandlerFunctions('FieldLookup407Handler')]
    procedure AC407_SourceLookupOffersFlowFields()
    var
        Mapping: Record "Copy Table Mapping ori";
        Rule: Record "Copy Field Rule ori";
        RulePage: TestPage "Copy Fields Mapping ori";
        RemainingAmountNo: Integer;
    begin
        CopyLib.Cleanup407();
        CopyLib.NewMapping407(Mapping, 'BIFT-407-L', Database::"Vendor Ledger Entry");
        CopyLib.Add407Rule(Mapping, CopyLib.FieldNo407(Database::"Vendor Ledger Entry", 'Inv. Discount (LCY)'), 12);
        Commit();
        RemainingAmountNo := CopyLib.FieldNo407(Database::"Vendor Ledger Entry", 'Remaining Amount');
        Rule.Get(Mapping.ID, 12);
        RulePage.OpenEdit();
        RulePage.GoToRecord(Rule);

        Lookup407TableNo := Database::"Vendor Ledger Entry";
        Lookup407FieldNo := RemainingAmountNo;
        RulePage."Source Field ID".Lookup();
        Assert.IsTrue(Lookup407Found, 'The source lookup offers the FlowField Remaining Amount');
        RulePage."Source Field ID".AssertEquals(RemainingAmountNo);

        Lookup407TableNo := Database::"Test Copy Parse Target ori";
        Lookup407FieldNo := 14;
        RulePage."Destination Field ID".Lookup();
        Assert.IsFalse(Lookup407Found, 'The destination lookup does not offer a FlowField');
        RulePage.Close();

        Rule.Get(Mapping.ID, 12);
        Assert.AreEqual(RemainingAmountNo, Rule."Source Field ID", 'The FlowField chosen in the lookup is saved as the source field');
        CopyLib.Cleanup407();
    end;

    /// <summary>Selects the field under test in the field lookup when it is offered, and cancels when it is not.</summary>
    [ModalPageHandler]
    procedure FieldLookup407Handler(var FieldSelection: TestPage "Copy Tbl. Fields Selection ori")
    begin
        Lookup407Found := FieldSelection.GoToKey(Lookup407TableNo, Lookup407FieldNo);
        if Lookup407Found then
            FieldSelection.OK().Invoke()
        else
            FieldSelection.Cancel().Invoke();
    end;

    /// <summary>#407 AC3: a FlowField is still refused as a destination.</summary>
    [Test]
    procedure AC407_AC3_FlowFieldDestinationRefused()
    var
        Mapping: Record "Copy Table Mapping ori";
        Rule: Record "Copy Field Rule ori";
    begin
        CopyLib.Cleanup407();
        Clear(Mapping);
        Mapping.Init();
        Mapping.ID := CreateGuid();
        Mapping.Code := 'BIFT-407-D';
        Mapping."Source Table ID" := Database::"Vendor Ledger Entry";
        Mapping."Destination Table ID" := Database::"Test Copy Parse Target ori";
        Mapping.Insert(true);
        Rule.Init();
        Rule."Mapping ID" := Mapping.ID;
        Rule."Destination Field ID" := 14;
        Rule."Source Field ID" := CopyLib.FieldNo407(Database::"Vendor Ledger Entry", 'Document No.');
        asserterror Rule.Insert(true);
        Assert.ExpectedError('R1-field');
    end;

    // ---- #496, #499 and #494: resume, ended session and trial counts. ----

    /// <summary>#496 AC1: Blocked stops a run with its own code; block, a new Description, unblock and resume copies every row once (InsertOnly refuses a second copy).</summary>
    [Test]
    procedure AC496_BlockUnblockResume()
    begin
        BlockUnblockResume496('');
    end;

    /// <summary>#496 AC1: the same for a mapping with a stored source view.</summary>
    [Test]
    procedure AC496_FilteredBlockUnblockResume()
    begin
        BlockUnblockResume496('WHERE(No.=FILTER(1..5))');
    end;

    /// <summary>#496 AC2/AC3: a changed option, filter or rule still refuses resume, and the next step says how to copy the rest, in 1033 and 1039.</summary>
    [Test]
    procedure AC496_RealChangeRefusesResume()
    var
        Mapping: Record "Copy Table Mapping ori";
        Rule: Record "Copy Field Rule ori";
        Source: Record "Copy Marker Source ori";
        Target: Record "Copy Marker Target ori";
        Request: JsonObject;
        RunId: Guid;
        SavedLanguage: Integer;
        LanguageId: Integer;
        Change: Integer;
        OldVersion: Integer;
    begin
        SavedLanguage := GlobalLanguage();
        for Change := 1 to 3 do begin
            RunId := StoppedRun496(Mapping, '');
            SetBlocked496(Mapping, false);
            OldVersion := Mapping.Version;
            // [GIVEN] A run that can be resumed. [WHEN] Only the version in the request is wrong. [THEN] The present advice stays
            Request := Resume496(Mapping, RunId);
            Request.Replace('version', OldVersion + 5);
            AssertVersionStep496(Request, false);
            // [WHEN] The mapping really changed
            case Change of
                1:
                    Mapping."Conflict Mode" := Mapping."Conflict Mode"::SkipExisting;
                2:
                    begin
                        Source.SetFilter("No.", '1..5');
                        Mapping.SetViewAsFilter(Source.GetView(false));
                    end;
                3:
                    begin
                        Rule.Get(Mapping.ID, 2);
                        Rule."Validate Field" := Rule."Validate Field"::No;
                        Rule.Modify(true);
                        Mapping.Get(Mapping.ID);
                    end;
            end;
            SetBlocked496(Mapping, false);
            Assert.AreNotEqual(OldVersion, Mapping.Version, 'A real change raises the version');
            // [THEN] The new version does not resume the run, and the advice names what works
            AssertVersionStep496(Resume496(Mapping, RunId), true);
            Assert.AreEqual(2, Target.Count(), 'Refusals write nothing');
        end;
        // [THEN] The same for the old version and in both languages; without resume the present advice stays
        foreach LanguageId in Languages496() do begin
            GlobalLanguage(LanguageId);
            Request := Resume496(Mapping, RunId);
            AssertVersionStep496(Request, true);
            Request.Replace('version', OldVersion);
            AssertVersionStep496(Request, true);
            Request.Remove('resume');
            AssertVersionStep496(Request, false);
        end;
        GlobalLanguage(SavedLanguage);
        // [WHEN] The advice is followed: SkipExisting and a new run. [THEN] The remaining rows are copied
        Mapping."Conflict Mode" := Mapping."Conflict Mode"::SkipExisting;
        SetBlocked496(Mapping, false);
        CopyLib.MsgAssertSuccess(CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLib.MsgConfirm(Mapping, 5)));
        Assert.AreEqual(5, Target.Count(), 'The advice copies the rest');
        CopyLib.MsgCleanup();
    end;

    /// <summary>#496 ruling: a new Description does not stop a running copy, and a queued job runs when its mapping was blocked and unblocked before it started.</summary>
    [Test]
    procedure AC496_DescriptionAndQueuedJob()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        Job: Record "Job Queue Entry";
        Bound: Codeunit "Data Copy Tests ori";
        Response: JsonObject;
    begin
        Setup496(Mapping, 5);
        Bound.NativeSetBoundary(Mapping.ID, 10);
        BindSubscription(Bound);
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLib.MsgConfirm(Mapping, 5));
        UnbindSubscription(Bound);
        Mapping.Get(Mapping.ID);
        Assert.AreEqual('X496-CHANGED', Mapping.Description, 'Description changed during the run');
        Assert.AreEqual('Completed', CopyLib.MsgGetText(Response, 'runStatus'), 'The run goes on');
        Target.DeleteAll();
        Commit();
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", CopyLib.MsgConfirm(Mapping, 5));
        CopyLib.MsgAssertSuccess(Response);
        Job.Get(CopyLib.MsgGetText(Response, 'jobQueueEntryId'));
        Job.SetStatus(Job.Status::"On Hold");
        SetBlocked496(Mapping, true);
        SetBlocked496(Mapping, false);
        Assert.IsTrue(Codeunit.Run(Codeunit::"Copy Table Job Queue ori", Job), 'The job runs');
        Assert.AreEqual(5, Target.Count(), 'The job copied the rows');
        Job.Delete(true);
        Commit();
        CopyLib.MsgCleanup();
    end;

    /// <summary>#499 AC1/AC3: a Running run whose session has ended is answered as Stopped by run, by job and in the list; the stored row is unchanged and resume works. The caller has the copy execution permission set only.</summary>
    [Test]
    procedure AC499_EndedSessionStopped()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Target: Record "Copy Marker Target ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        RunItem: JsonObject;
        Request: JsonObject;
        SavedLanguage: Integer;
        LanguageId: Integer;
        NextStep: Text;
    begin
        SavedLanguage := GlobalLanguage();
        // [GIVEN] A run in batches that is stored as Running, but its session is gone
        CopyRun.Get(StoppedRun496(Mapping, ''));
        SetBlocked496(Mapping, false);
        StoreRunning499(CopyRun, false);
        foreach Request in Reads499(CopyRun) do begin
            // [WHEN] It is read. [THEN] Stopped, with resume and the run ID, the issue code as stored
            LowerPermissions.SetExactPermissionSet('BIFROST Full ori');
            LowerPermissions.AddPermissionSet('BIFROST API ori');
            LowerPermissions.AddPermissionSet('BIFROST Orchestr ori');
            LowerPermissions.AddPermissionSet('BIFROST CopyExec ori');
            RunItem := Read499(Request, 'Stopped');
            LowerPermissions.SetOutsideO365Scope();
            Assert.AreEqual('None', CopyLib.MsgGetText(RunItem, 'issueCode'), 'issueCode as stored');
            foreach LanguageId in Languages496() do begin
                GlobalLanguage(LanguageId);
                NextStep := CopyLib.MsgGetText(Read499(Request, 'Stopped'), 'nextStep');
                Assert.IsTrue(NextStep.Contains('resume ' + Format(CopyRun.ID, 0, 4)), 'nextStep names resume: ' + NextStep);
                Assert.AreEqual(LanguageId = 1039, NextStep.StartsWith('Lotu þessarar keyrslu er lokið'), 'Language of nextStep: ' + NextStep);
            end;
            GlobalLanguage(SavedLanguage);
        end;
        CopyRun.Get(CopyRun.ID);
        Assert.AreEqual(CopyRun.Status::Running, CopyRun.Status, 'The read changes nothing');
        // [WHEN] The advice is followed. [THEN] The run completes
        CopyLib.MsgAssertSuccess(CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Resume496(Mapping, CopyRun.ID)));
        CopyRun.Get(CopyRun.ID);
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Resumed after the answer');
        Assert.AreEqual(5, Target.Count(), 'Every row once');
        // [WHEN] The mapping changed, or the run was atomic. [THEN] resume is not advised
        StoreRunning499(CopyRun, false);
        Mapping.Get(Mapping.ID);
        Mapping."On Error" := Mapping."On Error"::SkipRow;
        SetBlocked496(Mapping, false);
        foreach Request in Reads499(CopyRun) do
            Assert.IsTrue(CopyLib.MsgGetText(Read499(Request, 'Stopped'), 'nextStep').Contains('SkipExisting'), 'A changed mapping cannot be resumed');
        CopyRun.Atomic := true;
        CopyRun.Modify();
        Commit();
        foreach Request in Reads499(CopyRun) do
            Assert.IsFalse(CopyLib.MsgGetText(Read499(Request, 'Stopped'), 'nextStep').Contains('resume'), 'An atomic run starts again');
        CopyLib.MsgCleanup();
    end;

    /// <summary>#499 AC2: a run whose session is active, or cannot be seen because it belongs to another server instance, stays Running without a next step.</summary>
    [Test]
    procedure AC499_LiveSessionRunning()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Request: JsonObject;
        Token: JsonToken;
        OtherServer: Boolean;
    begin
        CopyRun.Get(StoppedRun496(Mapping, ''));
        foreach OtherServer in BothValues499() do begin
            StoreRunning499(CopyRun, true);
            if OtherServer then begin
                CopyRun."Server Instance ID" := ServiceInstanceId() + 1000;
                Clear(CopyRun."Session Unique ID");
                CopyRun.Modify();
                Commit();
            end;
            foreach Request in Reads499(CopyRun) do
                Assert.IsFalse(Read499(Request, 'Running').Get('nextStep', Token), 'No next step while it runs');
        end;
        CopyLib.MsgCleanup();
    end;

    /// <summary>#494 AC1: 30 existing rows, 10 with a changed amount: trial counts 10 and 20, the same as the run. AC2: simulate still counts 30 and its help says so.</summary>
    [Test]
    procedure AC494_TrialCountsUnchangedAsSkipped()
    var
        Mapping: Record "Copy Table Mapping ori";
        Source: Record "Copy Marker Source ori";
        PreviewMsg: Codeunit "Copy Preview Msg ori";
        Response: JsonObject;
        Parameters: JsonArray;
        Token: JsonToken;
        Help: Text;
    begin
        CopyLib.MsgSetup(Mapping, 30);
        Mapping.Get(Mapping.ID);
        CopyLib.MsgAssertSuccess(CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLib.MsgConfirm(Mapping, 30)));
        Source.SetRange("No.", 1, 10);
        Source.ModifyAll(Amount, 500);
        Commit();
        AssertCounts494(Mapping, 'trial', 10, 20);
        AssertCounts494(Mapping, 'simulate', 30, 0);
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLib.MsgConfirm(Mapping, 30));
        Assert.AreEqual(10, CopyLib.MsgGetCount(Response, 'modified'), 'Run modified');
        Assert.AreEqual(20, CopyLib.MsgGetCount(Response, 'skipped'), 'Run skipped');
        CopyLib.MsgCleanup();
        PreviewMsg.GetParameters(Parameters);
        foreach Token in Parameters do
            if CopyLib.MsgText(Token.AsObject(), 'name') = 'level' then
                Token.WriteTo(Help);
        Assert.IsTrue(Help.Contains('counts every existing row') and Help.Contains('runs no field validation'), 'Help of level: ' + Help);
    end;

    /// <summary>#494 ruling: an unchanged row counts as modified in trial when Delete Source After Copy is on.</summary>
    [Test]
    procedure AC494_TrialDeleteSourceCountsModified()
    var
        Mapping: Record "Copy Table Mapping ori";
        Unused: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        Request: JsonObject;
        Response: JsonObject;
    begin
        CopyLib.PostingSetup384(Mapping, Unused, false);
        Mapping."Conflict Mode" := Mapping."Conflict Mode"::InsertOrModify;
        Mapping.Modify(true);
        Target."No." := 1;
        Target.Value := 'POST494';
        Target.Insert();
        Commit();
        Request := CopyLib.PostingRequest384(Mapping, 'postingNo', 'POST494');
        Request.Add('level', 'trial');
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", Request);
        CopyLib.MsgAssertSuccess(Response);
        Assert.AreEqual(1, CopyLib.MsgGetCount(Response, 'wouldModify'), 'Counted as modified');
        Assert.AreEqual(0, CopyLib.MsgGetCount(Response, 'wouldSkip'), 'Not skipped');
        CopyLib.PostingCleanup384();
    end;

    /// <summary>An InsertOnly mapping in batches of two.</summary>
    local procedure Setup496(var Mapping: Record "Copy Table Mapping ori"; Rows: Integer)
    begin
        CopyLib.MsgSetup(Mapping, Rows);
        Mapping.Get(Mapping.ID);
        Mapping."Conflict Mode" := Mapping."Conflict Mode"::InsertOnly;
        Mapping."Batch Size" := 2;
        SetBlocked496(Mapping, false);
    end;

    local procedure BlockUnblockResume496(TableView: Text[2048])
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Copy Marker Target ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Response: JsonObject;
        RunId: Guid;
        Version: Integer;
    begin
        // [GIVEN] A run of five rows in batches of two that Blocked stopped after the first batch
        RunId := StoppedRun496(Mapping, TableView);
        Version := Mapping.Version;
        CopyRun.Get(RunId);
        Assert.AreEqual(CopyRun."Issue Code"::Blocked, CopyRun."Issue Code", 'The run names Blocked');
        Assert.AreEqual(2, Target.Count(), 'One batch is kept');
        // [WHEN] It is resumed while the mapping is blocked. [THEN] Blocked refuses it
        CopyLib.MsgAssertRefused(CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Resume496(Mapping, RunId)), 'Blocked');
        // [WHEN] The mapping is described, unblocked and resumed
        Mapping.Description := 'X496-NEW';
        SetBlocked496(Mapping, false);
        Assert.AreEqual(Version, Mapping.Version, 'Blocked and Description keep the version');
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Resume496(Mapping, RunId));
        // [THEN] The same run completes
        CopyLib.MsgAssertSuccess(Response);
        Assert.AreEqual('Completed', CopyLib.MsgGetText(Response, 'runStatus'), 'Resumed run');
        CopyRun.Get(RunId);
        Assert.AreEqual(5, CopyRun.Inserted, 'Every row once');
        Assert.AreEqual(5, Target.Count(), 'All rows copied');
        CopyLib.MsgCleanup();
    end;

    /// <summary>A run of five rows that the user stopped with Blocked after the first batch; the mapping is still blocked.</summary>
    local procedure StoppedRun496(var Mapping: Record "Copy Table Mapping ori"; TableView: Text[2048]) RunId: Guid
    var
        Bound: Codeunit "Data Copy Tests ori";
        Response: JsonObject;
    begin
        Setup496(Mapping, 5);
        if TableView <> '' then begin
            Mapping."Source Table View" := TableView;
            SetBlocked496(Mapping, false);
        end;
        Bound.NativeSetBoundary(Mapping.ID, 1);
        BindSubscription(Bound);
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", CopyLib.MsgConfirm(Mapping, 5));
        UnbindSubscription(Bound);
        Assert.AreEqual('Stopped', CopyLib.MsgGetText(Response, 'runStatus'), 'Blocked stops the run');
        Evaluate(RunId, CopyLib.MsgGetText(Response, 'runId'));
        Mapping.Get(Mapping.ID);
    end;

    local procedure SetBlocked496(var Mapping: Record "Copy Table Mapping ori"; Blocked: Boolean)
    begin
        Mapping.Blocked := Blocked;
        Mapping.Modify(true);
        Commit();
        Mapping.Get(Mapping.ID);
    end;

    local procedure Resume496(Mapping: Record "Copy Table Mapping ori"; RunId: Guid) Request: JsonObject
    begin
        Request := CopyLib.MsgConfirm(Mapping, 5);
        Request.Add('atomic', false);
        Request.Add('resume', Format(RunId, 0, 4));
    end;

    local procedure AssertVersionStep496(Request: JsonObject; NoResume: Boolean)
    var
        Response: JsonObject;
        Expected: Text;
        NextStep: Text;
    begin
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Request);
        CopyLib.MsgAssertRefused(Response, 'VersionChanged');
        Assert.AreEqual('PreconditionFailed', CopyLib.MsgText(Response, 'code'), 'Code');
        NextStep := CopyLib.MsgText(Response, 'nextStep');
        case true of
            NoResume and (GlobalLanguage() = 1039):
                Expected := 'Ekki er hægt að halda þessari keyrslu áfram';
            NoResume:
                Expected := 'This run cannot be resumed';
            GlobalLanguage() = 1039:
                Expected := 'Vörpunin breyttist eftir forskoðun.';
            else
                Expected := 'The mapping changed after Preview.';
        end;
        Assert.IsTrue(NextStep.StartsWith(Expected), 'Next step: ' + NextStep);
        Assert.AreEqual(NoResume, NextStep.Contains('SkipExisting'), 'Names the way to copy the rest: ' + NextStep);
    end;

    local procedure Languages496() Languages: List of [Integer]
    begin
        Languages.AddRange(1033, 1039);
    end;

    /// <summary>Stores the run as Running with a job ID, in this session or in one that has ended.</summary>
    local procedure StoreRunning499(var CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori"; Live: Boolean)
    begin
        CopyRun.Get(CopyRun.ID);
        CopyRun.Status := CopyRun.Status::Running;
        CopyRun."Issue Code" := CopyRun."Issue Code"::None;
        CopyRun."Job Queue Entry ID" := CreateGuid();
        CopyLib.NativeStampActiveSession(CopyRun);
        if not Live then
            CopyRun."Session Unique ID" := CreateGuid();
        CopyRun.Modify();
        Commit();
    end;

    /// <summary>The four ways to read one run: run ID, run ID with a wait, job, and the list of the mapping.</summary>
    local procedure Reads499(CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori") Requests: List of [JsonObject]
    var
        Request: JsonObject;
    begin
        Requests.Add(CopyLib.MsgRunIdRequest(Format(CopyRun.ID, 0, 4)));
        Request := CopyLib.MsgRunIdRequest(Format(CopyRun.ID, 0, 4));
        Request.Add('waitSeconds', 0);
        Requests.Add(Request);
        Requests.Add(CopyLib.JobRequest356(CopyRun."Job Queue Entry ID", 0));
        Requests.Add(CopyLib.MsgLastRequest('BIFT-285'));
    end;

    local procedure Read499(Request: JsonObject; ExpectedStatus: Text) RunItem: JsonObject
    var
        Response: JsonObject;
        Token: JsonToken;
    begin
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyRun.Get", Request);
        CopyLib.MsgAssertSuccess(Response);
        RunItem := CopyLib.FirstRun356(Response);
        Assert.AreEqual(ExpectedStatus, CopyLib.MsgGetText(RunItem, 'runStatus'), 'Status of the run');
        if not Response.Get('stopPolling', Token) then
            exit;
        Assert.AreEqual(ExpectedStatus, CopyLib.MsgGetText(Response, 'runStatus'), 'Status of the poll');
        Assert.AreEqual(ExpectedStatus = 'Stopped', Token.AsValue().AsBoolean(), 'stopPolling');
        Assert.AreEqual(ExpectedStatus = 'Stopped', CopyLib.MsgGetBool(Response, 'terminal'), 'terminal');
    end;

    local procedure BothValues499() Values: List of [Boolean]
    begin
        Values.AddRange(false, true);
    end;

    local procedure AssertCounts494(Mapping: Record "Copy Table Mapping ori"; Level: Text; WouldModify: Integer; WouldSkip: Integer)
    var
        Response: JsonObject;
    begin
        Response := CopyLib.MsgDispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", CopyLib.MsgRequest(Mapping.Code, Level));
        CopyLib.MsgAssertSuccess(Response);
        Assert.AreEqual(0, CopyLib.MsgGetCount(Response, 'wouldInsert'), Level + ' wouldInsert');
        Assert.AreEqual(WouldModify, CopyLib.MsgGetCount(Response, 'wouldModify'), Level + ' wouldModify');
        Assert.AreEqual(WouldSkip, CopyLib.MsgGetCount(Response, 'wouldSkip'), Level + ' wouldSkip');
    end;

    /// <summary>#506 (ruling 27.12.2026 points 1-4): a wrong id is refused as id, a missing key names code and id, a code wins over an id. Restricted permission sets, 1033 and 1039.</summary>
    [Test]
    procedure AC506_MappingLookupKeys()
    var
        Mapping: Record "Copy Table Mapping ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Request: JsonObject;
        Response: JsonObject;
        MessageType: Enum "Message Type ori";
        SavedLanguage: Integer;
        LanguageId: Integer;
        UnknownId: Text;
    begin
        SavedLanguage := GlobalLanguage();
        CopyLib.MsgSetup(Mapping, 2);
        Commit();
        UnknownId := Format(CreateGuid(), 0, 4);
        foreach LanguageId in Languages496() do
            foreach MessageType in LookupTypes506() do begin
                GlobalLanguage(LanguageId);
                LowerPermissions.SetExactPermissionSet('BIFROST Full ori');
                LowerPermissions.AddPermissionSet('BIFROST API ori');
                LowerPermissions.AddPermissionSet('BIFROST Orchestr ori');
                LowerPermissions.AddPermissionSet('BIFROST CopyExec ori');

                // Not a GUID
                Clear(Request);
                Request.Add('id', 'abc');
                AssertRefusal506(MessageType, Request, 'InvalidParameter', 'id', 'abc', LanguageId);

                // Neither key, both empty, both null
                Clear(Request);
                Response := AssertRefusal506(MessageType, Request, 'MissingParameter', 'code', '', LanguageId);
                Assert.AreEqual(MessageType = "Message Type ori"::"Orchestrator.CopyRun.Get", CopyLib.MsgGetText(Response, 'nextStep').Contains('data.jobQueueEntryId'), 'Only CopyRun.Get names a run');
                Assert.IsTrue(CopyLib.MsgGetText(Response, 'nextStep').Contains('data.id'), 'nextStep names id');
                Request.Add('code', '');
                Request.Add('id', '');
                AssertRefusal506(MessageType, Request, 'MissingParameter', 'code', '', LanguageId);
                Request.ReadFrom('{"code":null,"id":null}');
                AssertRefusal506(MessageType, Request, 'MissingParameter', 'code', '', LanguageId);

                // A GUID of no mapping, also the empty GUID
                Clear(Request);
                Request.Add('id', UnknownId);
                AssertRefusal506(MessageType, Request, 'RecordNotFound', 'id', UnknownId, LanguageId);
                Clear(Request);
                Request.Add('id', '00000000-0000-0000-0000-000000000000');
                AssertRefusal506(MessageType, Request, 'RecordNotFound', 'id', '00000000-0000-0000-0000-000000000000', LanguageId);

                // A code wins: id is not read
                Clear(Request);
                Request.Add('code', 'NO-SUCH-506');
                Request.Add('id', 'abc');
                AssertRefusal506(MessageType, Request, 'RecordNotFound', 'code', '', LanguageId);
                LowerPermissions.SetOutsideO365Scope();
                GlobalLanguage(SavedLanguage);
            end;
        CopyLib.MsgCleanup();
    end;

    /// <summary>#506 (ruling point 5): the help of the four lookup types lists every code the lookup returns.</summary>
    [Test]
    procedure AC506_HelpListsLookupCodes()
    var
        Preview: Codeunit "Copy Preview Msg ori";
        RunMsg: Codeunit "Copy Run Msg ori";
        Enqueue: Codeunit "Copy Enqueue Msg ori";
        RunGet: Codeunit "Copy Run Get Msg ori";
        Errors: JsonArray;
    begin
        Preview.GetErrors(Errors);
        AssertLists506(Errors, 'Preview');
        Clear(Errors);
        RunMsg.GetErrors(Errors);
        AssertLists506(Errors, 'Run');
        Clear(Errors);
        Enqueue.GetErrors(Errors);
        AssertLists506(Errors, 'Enqueue');
        Clear(Errors);
        RunGet.GetErrors(Errors);
        AssertLists506(Errors, 'CopyRun.Get');
    end;

    local procedure AssertLists506(Errors: JsonArray; TypeName: Text)
    var
        Written: Text;
    begin
        Errors.WriteTo(Written);
        Assert.IsTrue(Written.Contains('MissingParameter'), TypeName + ' MissingParameter: ' + Written);
        Assert.IsTrue(Written.Contains('id: not a GUID.'), TypeName + ' InvalidParameter id: ' + Written);
        Assert.IsTrue(Written.Contains('RecordNotFound'), TypeName + ' RecordNotFound: ' + Written);
    end;

    local procedure LookupTypes506() Types: List of [Enum "Message Type ori"]
    begin
        Types.Add("Message Type ori"::"Orchestrator.CopyMapping.Preview");
        Types.Add("Message Type ori"::"Orchestrator.CopyMapping.Run");
        Types.Add("Message Type ori"::"Orchestrator.CopyMapping.Enqueue");
        Types.Add("Message Type ori"::"Orchestrator.CopyRun.Get");
    end;

    local procedure AssertRefusal506(MessageType: Enum "Message Type ori"; Request: JsonObject; ErrorCode: Text; ParameterName: Text; Received: Text; LanguageId: Integer) Response: JsonObject
    var
        Token: JsonToken;
        Written: Text;
    begin
        Response := CopyLib.MsgDispatch(MessageType, Request);
        Response.WriteTo(Written);
        Assert.AreEqual(ErrorCode, CopyLib.MsgGetText(Response, 'code'), Written);
        Assert.AreEqual(ParameterName, CopyLib.MsgGetText(Response, 'parameter'), Written);
        if Received <> '' then
            Assert.AreEqual(Received, CopyLib.MsgGetText(Response, 'received'), Written);
        Assert.IsTrue(Response.Get('nextStep', Token), Written);
        if ErrorCode <> 'RecordNotFound' then
            Assert.AreEqual(LanguageId = 1039, Token.AsValue().AsText().StartsWith('Sendu'), Written);
    end;
}
