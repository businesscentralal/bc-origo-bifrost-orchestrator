namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.Reflection;
using System.TestLibraries.Utilities;

/// <summary>Issues #273/#295: bilingual navigation, configuration-only Setup and safe scheduled-playbook help.</summary>
codeunit 96467 "Overview Navigation Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        Lib: Codeunit "Playbook Test Library ori";

    /// <summary>AC01/AC03: every Related action opens its destination in both languages.</summary>
    [Test]
    procedure AC01_RelatedActionsOpenTheirPages()
    begin
        VerifyNavigation(1033);
        VerifyNavigation(1039);
    end;

    /// <summary>AC01/AC03: Setup retains configuration and keeps legacy operational actions hidden.</summary>
    [Test]
    procedure AC03_SetupContainsOnlyConfiguration()
    begin
        VerifyHiddenSetupActions(1033);
        VerifyHiddenSetupActions(1039);
    end;

    /// <summary>Issue #295 AC01: PauseHelp stays accurate in both help languages.</summary>
    [Test]
    procedure Scenario_AC01_PauseHelp()
    begin
        VerifyLifecycleHelp(1033, 1);
        VerifyLifecycleHelp(1039, 1);
    end;

    /// <summary>Issue #295 AC02: ResumeHelp stays accurate in both help languages.</summary>
    [Test]
    procedure Scenario_AC02_ResumeHelp()
    begin
        VerifyLifecycleHelp(1033, 2);
        VerifyLifecycleHelp(1039, 2);
    end;

    /// <summary>Issue #295 AC03: RetireHelp stays accurate in both help languages.</summary>
    [Test]
    procedure Scenario_AC03_RetireHelp()
    begin
        VerifyLifecycleHelp(1033, 3);
        VerifyLifecycleHelp(1039, 3);
    end;

    /// <summary>Issue #295 AC04: StepRemovalHelp stays accurate in both help languages.</summary>
    [Test]
    procedure Scenario_AC04_StepRemovalHelp()
    begin
        VerifyLifecycleHelp(1033, 4);
        VerifyLifecycleHelp(1039, 4);
    end;

    /// <summary>Issue #295 AC07: ScheduledPlaybookHelp stays accurate in both help languages.</summary>
    [Test]
    procedure Scenario_AC07_ScheduledPlaybookHelp()
    begin
        VerifyLifecycleHelp(1033, 7);
        VerifyLifecycleHelp(1039, 7);
    end;

    local procedure VerifyLifecycleHelp(LanguageId: Integer; ScenarioNo: Integer)
    var
        PreviousLanguage: Integer;
        FailureText: Text;
    begin
        // [GIVEN] Technical help in either language; no schedule or live-provider data is needed.
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        // [WHEN] Read-only help is inspected. Restore the caller's language even after an assertion.
        if not TryVerifyLifecycleHelp(ScenarioNo) then
            FailureText := GetLastErrorText();
        GlobalLanguage(PreviousLanguage);
        if FailureText <> '' then
            Error(FailureText);
    end;

    [TryFunction]
    local procedure TryVerifyLifecycleHelp(ScenarioNo: Integer)
    var
        Help: Codeunit "Help ori";
        ScheduleMessage: Codeunit "SE Schedule Msg ori";
        VerifyMessage: Codeunit "Playbook Verify Msg ori";
        Workflow: JsonObject;
        Overview: Text;
        DecisionTree: Text;
        Retirement: Text;
        StepRule: Text;
        Notes: Text;
        WorkflowText: Text;
    begin
        // These are the overview and contract chapters exposed by the two Help message types.
        Overview := Help.GetOverview();
        DecisionTree := HelpSection(Overview, '## Quick Decision Tree', '## Building');
        Retirement := HelpSection(Overview, RetirementHeading(), '## Using LLM.Prompt.Complete');
        StepRule := HelpSection(Overview, '15. **Use `Disabled=true`', '16. ');
        // [THEN] The relevant section, not an unrelated mention, carries each safety instruction.
        case ScenarioNo of
            1:
                begin
                    AssertContains(DecisionTree, '- Pause a scheduled playbook or entry');
                    AssertContains(DecisionTree, 'Scheduled Entry Card in Business Central');
                    AssertContains(DecisionTree, '`Blocked = true`');
                    Assert.IsFalse(DecisionTree.Contains('authorized `force`'), 'Pause help must not suggest force');
                    AssertContains(DecisionTree, 'Validation deletes the linked Job Queue Entry, not the schedule row');
                    AssertContains(DecisionTree, 'Never write or delete the Job Queue Entry yourself');
                end;
            2:
                begin
                    AssertContains(DecisionTree, '- Resume a paused entry');
                    AssertContains(DecisionTree, '`Blocked = false`');
                    AssertContains(DecisionTree, '`data.id` = the schedule row''s `SystemId` (not its `ID`)');
                    AssertContains(DecisionTree, 'future earliest start');
                    AssertContains(DecisionTree, 'The Job Queue Entry is created immediately');
                    Assert.IsFalse(DecisionTree.Contains('does not guarantee immediate queue creation'), 'Resume help must not suggest deferred queue creation');
                    ScheduleMessage.GetWorkflow(Workflow);
                    Workflow.WriteTo(WorkflowText);
                    AssertContains(WorkflowText, 'Blocked = false');
                    AssertContains(DecisionTree, 'Scheduled Entry Card in Business Central');
                    AssertContains(WorkflowText, 'Scheduled Entry Card in Business Central');
                    Assert.IsFalse(WorkflowText.Contains('authorized force'), 'Resume workflow must not suggest force');
                    AssertContains(WorkflowText, 'SystemId, not its ID primary key');
                    AssertContains(WorkflowText, 'The Job Queue Entry is created immediately');
                    Assert.IsFalse(WorkflowText.Contains('defer queue creation'), 'Schedule workflow must not suggest deferred queue creation');
                    ScheduleMessage.GetNotes(Notes);
                    if GlobalLanguage() = 1039 then begin
                        AssertContains(Notes, 'hreinsa Blocked = false');
                        AssertContains(Notes, 'SystemId tímasetningarlínunnar, ekki ID hennar');
                        AssertContains(Notes, 'ekki fyrr');
                    end else begin
                        AssertContains(Notes, 'clear Blocked = false');
                        AssertContains(Notes, 'data.id = the schedule row''s SystemId, not its ID');
                        AssertContains(Notes, 'exists immediately');
                    end;
                end;
            3:
                begin
                    AssertOrdered(Retirement, '1. Block every scheduled entry', '2. Find and resolve other playbooks');
                    AssertOrdered(Retirement, '2. Find and resolve other playbooks', '3. Delete the playbook from');
                    AssertOrdered(Retirement, '3. Delete the playbook from', '4. Optionally delete the blocked');
                    AssertContains(Retirement, '`Data.Records.Get`');
                    AssertContains(Retirement, '`Blocked = true` and `Scheduled = false`');
                    AssertContains(Retirement, 'count of `Job Queue Entry` rows matching the schedule''s `ID` is 0');
                    AssertContains(Retirement, '`Orchestrator.Playbook.Run` and `Orchestrator.Playbook.Enqueue`');
                    AssertContains(Retirement, '**Playbook Card**');
                    AssertContains(Retirement, 'steps, conditions and transform mappings and retains execution history');
                    AssertContains(Retirement, 'older deployments without the #275 cascade');
                    AssertContains(Retirement, 'Never delete a playbook header while a scheduled entry is live');
                    AssertContains(Retirement, 'Never edit, put on hold or delete the Job Queue Entry directly');
                    AssertContains(Retirement, 'The Job Queue Entry is created immediately');
                    Assert.IsFalse(Retirement.Contains('defer queue creation'), 'Retirement resume must not suggest deferred queue creation');
                end;
            4:
                begin
                    AssertRemovalGuidance(StepRule);
                    AssertContains(StepRule, '`Disabled=true`');
                    VerifyMessage.GetNotes(Notes);
                    AssertRemovalGuidance(Notes);
                    AssertContains(Notes, 'Prefer Disabled = true');
                end;
            7:
                begin
                    AssertContains(DecisionTree, '`Blocked = true`');
                    AssertContains(StepRule, '`NextStepNotFound`');
                    AssertOrdered(Overview, '## Scheduling Playbooks', RetirementHeading());
                    AssertContains(Retirement, RetirementHeading());
                    if GlobalLanguage() = 1039 then
                        Assert.IsFalse(Overview.Contains('### Retiring a playbook'), 'Icelandic help must not use the English retirement heading');
                end;
        end;
    end;

    local procedure RetirementHeading(): Text
    begin
        if GlobalLanguage() = 1039 then
            exit('### Taka keðju úr notkun');
        exit('### Retiring a playbook');
    end;

    local procedure HelpSection(Overview: Text; StartHeading: Text; EndHeading: Text): Text
    var
        SectionText: Text;
        EndPosition: Integer;
    begin
        AssertContains(Overview, StartHeading);
        SectionText := CopyStr(Overview, StrPos(Overview, StartHeading));
        EndPosition := StrPos(SectionText, EndHeading);
        Assert.IsTrue(EndPosition > 0, 'Section ends at ' + EndHeading);
        exit(CopyStr(SectionText, 1, EndPosition - 1));
    end;

    local procedure AssertRemovalGuidance(HelpText: Text)
    begin
        AssertContains(HelpText, 'NextStepNo_Success');
        AssertContains(HelpText, 'NextStepNo_Failure');
        AssertContains(HelpText, 'SkipIfStepFailed');
        AssertContains(HelpText, 'IterateSourceStepNo_');
        AssertContains(HelpText, 'Orchestrator.Playbook.Verify');
        AssertContains(HelpText, 'NextStepNotFound');
        AssertContains(HelpText, 'InvalidSkipGate');
        AssertContains(HelpText, 'IterateSourceInvalid');
        AssertContains(HelpText, 'A run that reaches a missing step fails the job queue entry');
    end;

    local procedure AssertContains(HelpText: Text; Expected: Text)
    begin
        Assert.IsTrue(HelpText.Contains(Expected), 'Help must contain: ' + Expected);
    end;

    local procedure AssertOrdered(HelpText: Text; Earlier: Text; Later: Text)
    begin
        AssertContains(HelpText, Earlier);
        AssertContains(HelpText, Later);
        Assert.IsTrue(StrPos(HelpText, Earlier) < StrPos(HelpText, Later), 'Help order: ' + Earlier + ' before ' + Later);
    end;

    local procedure VerifyHiddenSetupActions(LanguageId: Integer)
    var
        Setup: TestPage "Setup ori";
        OrchestratorSetup: TestPage "Scheduler Setup ori";
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        Setup.OpenView();
        Assert.IsFalse(Setup.Playbooks.Visible(), 'Legacy Playbooks stays hidden on Setup');
        Assert.IsFalse(Setup.PlaybookInstances.Visible(), 'Legacy PlaybookInstances stays hidden on Setup');
        Assert.IsFalse(Setup.TableData.Visible(), 'Legacy TableData stays hidden on Setup');
        Assert.IsFalse(Setup.TableDataWorksheet.Visible(), 'Legacy TableDataWorksheet stays hidden on Setup');
        Assert.IsFalse(Setup.CopyTablesMapping.Visible(), 'Legacy CopyTablesMapping stays hidden on Setup');
        Assert.IsTrue(Setup.OrchestratorSetup.Enabled(), 'Setup retains its Orchestrator configuration entry');
        OrchestratorSetup.Trap();
        Setup.OrchestratorSetup.Invoke();
        Assert.IsTrue(OrchestratorSetup.Editable(), 'The configuration page opens');
        OrchestratorSetup.Close();
        Setup.Close();
        GlobalLanguage(PreviousLanguage);
    end;

    /// <summary>AC01/AC02: placement, captions and tooltips remain correct in both locales.</summary>
    [Test]
    procedure AC02_RelatedMetadataIsBilingualAndOrdered()
    begin
        VerifyMetadata(1033);
        VerifyMetadata(1039);
    end;

    /// <summary>AC01: a read user cannot bypass the existing setup permission through the new action.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure AC01_ReadRoleCannotOpenSetup()
    var
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Overview: TestPage "Bifrost ori";
    begin
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetExactPermissionSet('LOGIN');
        LowerPermissions.AddPermissionSet('BIFROST Read ori');
        LowerPermissions.AddPermissionSet('Orch NoTools ori');
        Assert.IsTrue(LowerPermissions.HasChangedPermissions(), 'Test uses restricted permissions');
        Overview.OpenView();
        asserterror Overview.OrchestratorSetup.Invoke();
        Assert.IsTrue(GetLastErrorText() <> '', 'Setup permission is enforced');
        ClearLastError();
        Overview.Close();
        LowerPermissions.StopLoggingNAVPermissions();
    end;

    /// <summary>AC02: runtime help uses Bifröst for operations and preserves the setup path.</summary>
    [Test]
    procedure AC02_HelpDescribesNewNavigation()
    var
        Help: Codeunit "Help ori";
        Overview: Text;
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        Overview := Help.GetOverview();
        Assert.IsTrue(Overview.Contains('On **Bifröst**'), 'English overview entry');
        Assert.IsTrue(Overview.Contains('**Setup > Bifrost Orchestrator Setup**'), 'English setup entry');
        Assert.IsFalse(Overview.Contains('**Related > Bifrost Orchestrator Setup**') or Overview.Contains('On **Bifrost Setup**, open **Related > Bifrost Playbooks**') or Overview.Contains('**Related** has the same groups'), 'No pre-#364, obsolete or Related-repeats-Tools English path');
        Assert.IsTrue(Overview.Contains('**Playbook Execution Log** sits next to **Request Log**'), 'English execution log placement');
        Assert.IsFalse(Overview.Contains('**Table Data Worksheet**, **Copy Tables Mapping**. The menu bar'), 'English help does not list the worksheet on Bifröst');
        GlobalLanguage(1039);
        Overview := Help.GetOverview();
        Assert.IsTrue(Overview.Contains('Á síðunni **Bifröst**'), 'Icelandic overview entry');
        Assert.IsTrue(Overview.Contains('**Uppsetning > Uppsetning Bifröst stjórnanda**'), 'Icelandic setup entry');
        Assert.IsFalse(Overview.Contains('**Tengt > Uppsetning Bifröst stjórnanda**') or Overview.Contains('Á síðunni **Uppsetning Bifröst** skaltu opna **Tengt > Bifröst keðjur**') or Overview.Contains('**Tengt** hefur sömu hópa'), 'No pre-#364, obsolete or Related-repeats-Tools Icelandic path');
        Assert.IsTrue(Overview.Contains('**Keyrsluskrá keðju** er við hlið beiðnaskrárinnar'), 'Icelandic execution log placement');
        GlobalLanguage(PreviousLanguage);
    end;

    /// <summary>Issue #286 AC2: compatibility actions stay hidden and inert while Copy Mapping remains available.</summary>
    [Test]
    procedure AC286_AC2_CopyPlanActionsStayHidden()
    var
        PageAction: Record "Page Action";
        Overview: TestPage "Bifrost ori";
        Setup: TestPage "Setup ori";
        // #286: the test exercises the Pending Copy Plan Card page (AL0432; removal #332).
#pragma warning disable AL0432
        CopyPlanCard: TestPage "Copy Plan Card ori";
#pragma warning restore AL0432
        LanguageIds: List of [Integer];
        LanguageId: Integer;
        PreviousLanguage: Integer;
        ActionVisible: Boolean;
        ActionEnabled: Boolean;
    begin
        // Story #286, AC2 | Time: independent of Today/WorkDate | Risk: None.
        PreviousLanguage := GlobalLanguage();
        LanguageIds.Add(1033);
        LanguageIds.Add(1039);
        foreach LanguageId in LanguageIds do begin
            GlobalLanguage(LanguageId);
            Overview.OpenView();
            PageAction.SetRange("Page ID", Page::"Bifrost ori");
            PageAction.SetRange(Name, 'CopyPlans');
            Assert.IsTrue(PageAction.FindFirst(), 'Released Overview action remains in metadata');
            Assert.AreEqual(0, PageAction.RunObjectID, 'Retired Overview action has no run target');
            if TryReadOverviewAction(Overview, ActionVisible, ActionEnabled) then begin
                Assert.IsFalse(ActionVisible, 'Retired Overview action stays hidden');
                Assert.IsFalse(ActionEnabled, 'Retired Overview action stays disabled');
            end else
                Assert.IsTrue(GetLastErrorText().Contains(Format(PageAction."Action ID", 0, 9)), 'Only the hidden action may be absent from the TestPage');
            ClearLastError();
            Assert.IsTrue(Overview.CopyTablesMappingTool.Visible(), 'Replacement Copy Tables Mapping stays visible');
            Overview.Close();
            Setup.OpenView();
            PageAction.SetRange("Page ID", Page::"Setup ori");
            Assert.IsTrue(PageAction.FindFirst(), 'Released Setup action remains in metadata');
            Assert.AreEqual(0, PageAction.RunObjectID, 'Retired Setup action has no run target');
            if TryReadSetupAction(Setup, ActionVisible, ActionEnabled) then begin
                Assert.IsFalse(ActionVisible, 'Retired Setup action stays hidden');
                Assert.IsFalse(ActionEnabled, 'Retired Setup action stays disabled');
            end else
                Assert.IsTrue(GetLastErrorText().Contains(Format(PageAction."Action ID", 0, 9)), 'Only the hidden action may be absent from the TestPage');
            ClearLastError();
            Setup.Close();
            // Assert the retained generator is hidden and disabled in both languages.
            PageAction.SetRange("Page ID", 10035604);
            PageAction.SetRange(Name, 'GeneratePlaybook');
            Assert.IsTrue(PageAction.FindFirst(), 'Released GeneratePlaybook action remains for compatibility');
            Assert.AreEqual(0, PageAction.RunObjectID, 'Retired generator action has no run target');
            CopyPlanCard.OpenView();
            if TryReadGeneratePlaybookAction(CopyPlanCard, ActionVisible, ActionEnabled) then begin
                Assert.IsFalse(ActionVisible, 'Retired generator action stays hidden');
                Assert.IsFalse(ActionEnabled, 'Retired generator action stays disabled');
            end else
                Assert.IsTrue(GetLastErrorText().Contains(Format(PageAction."Action ID", 0, 9)), 'Only the hidden generator action may be absent from the TestPage');
            ClearLastError();
            CopyPlanCard.Close();
            PageAction.SetRange("Page ID", Page::"Playbooks ori");
            PageAction.SetRange(Name, 'CopyPlans');
            Assert.IsTrue(PageAction.IsEmpty(), 'Unreleased Playbooks action is removed');
        end;
        GlobalLanguage(PreviousLanguage);
    end;

    /// <summary>#368: the hidden worksheet action is absent from the TestPage or reports Visible = false.</summary>
    [Test]
    procedure AC368_WorksheetHiddenToolsVisible()
    var
        Overview: TestPage "Bifrost ori";
        WorksheetVisible: Boolean;
        LanguageId: Integer;
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        foreach LanguageId in GetLanguages() do begin
            GlobalLanguage(LanguageId);
            Overview.OpenView();
            Assert.IsTrue(Overview.TableDataTool.Visible(), 'Table Data is visible on Bifröst');
            Assert.IsTrue(Overview.CopyTablesMappingTool.Visible(), 'Copy Tables Mapping is visible on Bifröst');
            Assert.IsTrue(Overview.PlaybookExecutionLog.Visible(), 'The execution log is visible on Bifröst');
            if TryReadWorksheet(Overview, WorksheetVisible) then
                Assert.IsFalse(WorksheetVisible, 'The worksheet is hidden on Bifröst')
            else
                ClearLastError();
            Overview.Close();
        end;
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure GetLanguages() Languages: List of [Integer]
    begin
        Languages.Add(1033);
        Languages.Add(1039);
    end;

    [TryFunction]
    local procedure TryReadWorksheet(var Overview: TestPage "Bifrost ori"; var WorksheetVisible: Boolean)
    begin
        WorksheetVisible := Overview.TableDataWorksheetTool.Visible();
    end;

    [TryFunction]
    local procedure TryReadOverviewAction(var Overview: TestPage "Bifrost ori"; var ActionVisible: Boolean; var ActionEnabled: Boolean)
    begin
        ActionVisible := Overview.CopyPlans.Visible();
        ActionEnabled := Overview.CopyPlans.Enabled();
    end;

    [TryFunction]
    local procedure TryReadSetupAction(var Setup: TestPage "Setup ori"; var ActionVisible: Boolean; var ActionEnabled: Boolean)
    begin
        ActionVisible := Setup.CopyPlans.Visible();
        ActionEnabled := Setup.CopyPlans.Enabled();
    end;

    [TryFunction]
    // #286: the test exercises the Pending Copy Plan Card page (AL0432; removal #332).
#pragma warning disable AL0432
    local procedure TryReadGeneratePlaybookAction(var CopyPlanCard: TestPage "Copy Plan Card ori"; var ActionVisible: Boolean; var ActionEnabled: Boolean)
#pragma warning restore AL0432
    begin
        ActionVisible := CopyPlanCard.GeneratePlaybook.Visible();
        ActionEnabled := CopyPlanCard.GeneratePlaybook.Enabled();
    end;

    /// <summary>Issue #286 AC2: help describes the replacement and preserves standalone Transform guidance.</summary>
    [Test]
    procedure AC286_AC2_HelpUsesCopyMapping()
    var
        Help: Codeunit "Help ori";
        Overview: Text;
        LanguageIds: List of [Integer];
        LanguageId: Integer;
        PreviousLanguage: Integer;
    begin
        // Story #286, AC2 | Time: independent of Today/WorkDate | Risk: None.
        PreviousLanguage := GlobalLanguage();
        LanguageIds.Add(1033);
        LanguageIds.Add(1039);
        foreach LanguageId in LanguageIds do begin
            GlobalLanguage(LanguageId);
            Overview := Help.GetOverview();
            Assert.IsFalse(Overview.Contains('Copy Plans'), 'Help must not direct users to Copy Plans');
            Assert.IsFalse(Overview.Contains('Afritunaráætlanir'), 'Icelandic help must not direct users to Copy Plans');
            Assert.IsFalse(Overview.Contains('Generate Playbook'), 'Help must not offer the retired generator');
            AssertContains(Overview, 'Orchestrator.CopyMapping.Preview');
            AssertContains(Overview, 'Orchestrator.CopyMapping.Run');
            AssertContains(Overview, 'Orchestrator.CopyMapping.Enqueue');
            AssertContains(Overview, 'Orchestrator.CopyRun.Get');
            AssertContains(Overview, '### Authoring a Transform');
        end;
        GlobalLanguage(PreviousLanguage);
    end;

    /// <summary>#364 AC1/AC5: Foundation's Setup and Tools menu-bar groups exist; the setup action, Playbooks and every tool are promoted (the Web Client captures show which group). The retired Copy Plans action stays hidden and disabled.</summary>
    [Test]
    procedure AC364_PromotedSetupAndTools()
    var
        Category: Record "Page Action";
    begin
        GetAction(Category, 'Category_Setup');
        GetAction(Category, 'Category_Tools');
        GetAction(Category, 'Category_Messages');
        VerifyPromoted('OrchestratorSetup');
        VerifyPromoted('Playbooks');
        VerifyPromoted('PlaybookExecutionLog');
        VerifyPromoted('TableDataTool');
        VerifyPromoted('CopyTablesMappingTool');
    end;

    local procedure VerifyPromoted(ActionName: Text)
    var
        PageAction: Record "Page Action";
    begin
        GetAction(PageAction, ActionName);
        Assert.IsTrue(PageAction.Promoted, ActionName + ' is promoted to the menu bar');
    end;

    local procedure VerifyNavigation(LanguageId: Integer)
    var
        Overview: TestPage "Bifrost ori";
        Setup: TestPage "Scheduler Setup ori";
        Playbooks: TestPage "Playbooks ori";
        Instances: TestPage "Playbook Instances ori";
        Management: TestPage "Table Data Management ori";
        Mapping: TestPage "Copy Tables Mapping ori";
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        Overview.OpenView();
        Assert.IsFalse(Overview.Editable(), 'Overview remains read-only');
        Setup.Trap();
        Overview.OrchestratorSetup.Invoke();
        if LanguageId = 1033 then
            Assert.AreEqual('Bifrost Orchestrator Setup', Setup.Caption(), 'English setup caption')
        else
            Assert.AreEqual('Uppsetning Bifröst stjórnanda', Setup.Caption(), 'Icelandic setup caption');
        Setup.Close();
        Playbooks.Trap();
        Overview.Playbooks.Invoke();
        Playbooks.Filter.SetFilter(Code, 'X273-NO-PLAYBOOK');
        Assert.IsFalse(Playbooks.First(), 'Empty-list navigation does not require a playbook');
        Playbooks.Close();
        Instances.Trap();
        Overview.PlaybookExecutionLog.Invoke();
        Instances.Close();
        Management.Trap();
        Overview.TableDataTool.Invoke();
        Assert.IsTrue(Management.ShowAuditFieldsField.Visible(), 'Table Data opens the management page');
        Management.Close();
        Mapping.Trap();
        Overview.CopyTablesMappingTool.Invoke();
        Mapping.Close();
        Overview.Close();
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure VerifyMetadata(LanguageId: Integer)
    var
        FoundationSetupAction: Record "Page Action";
        SetupAction: Record "Page Action";
        PlaybooksAction: Record "Page Action";
        DashboardsAction: Record "Page Action";
        ToolsAction: Record "Page Action";
        InstancesAction: Record "Page Action";
        NavSetupGroup: Record "Page Action";
        NavToolsGroup: Record "Page Action";
        RequestLogAction: Record "Page Action";
        TableDataAction: Record "Page Action";
        WorksheetAction: Record "Page Action";
        MappingAction: Record "Page Action";
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        GetAction(FoundationSetupAction, 'BifrostSetup');
        GetAction(SetupAction, 'OrchestratorSetup');
        GetAction(PlaybooksAction, 'Playbooks');
        GetAction(ToolsAction, 'Tools');
        GetAction(InstancesAction, 'PlaybookExecutionLog');
        GetAction(RequestLogAction, 'RequestLog');
        GetAction(NavSetupGroup, 'NavSetup');
        GetAction(NavToolsGroup, 'NavTools');
        GetAction(TableDataAction, 'TableDataTool');
        GetAction(WorksheetAction, 'TableDataWorksheetTool');
        GetAction(MappingAction, 'CopyTablesMappingTool');
        // #368: setup stays in Setup; the execution log follows Request Log; the table tools sit in Foundation's Tools group.
        Assert.IsTrue(FoundationSetupAction."Action Index" < SetupAction."Action Index", 'Orchestrator setup follows Foundation setup');
        Assert.AreEqual(NavSetupGroup."Action ID", SetupAction."Parent Action ID", 'Orchestrator setup is in the Setup group');
        // #572 AC6: playbooks stands next to Dashboards.
        GetAction(DashboardsAction, 'BifrostDashboards');
        Assert.AreEqual(DashboardsAction."Parent Action ID", PlaybooksAction."Parent Action ID", 'Playbooks has the same parent as Dashboards');
        VerifyNextVisibleAction(DashboardsAction, PlaybooksAction);
        Assert.AreEqual(RequestLogAction."Parent Action ID", InstancesAction."Parent Action ID", 'The execution log sits with Request Log');
        Assert.IsTrue(RequestLogAction."Action Index" < InstancesAction."Action Index", 'The execution log follows Request Log');
        Assert.AreEqual(NavToolsGroup."Action ID", TableDataAction."Parent Action ID", 'Table Data is in the Tools group');
        Assert.AreEqual(NavToolsGroup."Action ID", WorksheetAction."Parent Action ID", 'The worksheet is in the Tools group');
        Assert.AreEqual(NavToolsGroup."Action ID", MappingAction."Parent Action ID", 'Copy Tables Mapping is in the Tools group');
        Assert.AreNotEqual(NavToolsGroup."Action ID", ToolsAction."Parent Action ID", 'The retired app Tools group is not in the Tools group');
        Assert.AreEqual(NavSetupGroup."Action ID", ToolsAction."Parent Action ID", 'The retired app Tools group keeps its released parent');
        Assert.AreEqual(Page::"Scheduler Setup ori", SetupAction.RunObjectID, 'Setup RunObject');
        if LanguageId = 1033 then begin
            Assert.AreEqual('Bifrost Orchestrator Setup', SetupAction.Caption, 'English setup action');
            Assert.AreEqual('Bifrost Playbooks', PlaybooksAction.Caption, 'English playbooks action');
            Assert.AreEqual('Tools', ToolsAction.Caption, 'English tools group');
            Assert.AreEqual('Playbook Execution Log', InstancesAction.Caption, 'English execution log');
            Assert.AreEqual('Table Data', TableDataAction.Caption, 'English Table Data');
            Assert.AreEqual('Table Data Worksheet', WorksheetAction.Caption, 'English worksheet');
            Assert.AreEqual('Copy Tables Mapping', MappingAction.Caption, 'English mapping');
            Assert.IsTrue(SetupAction.ToolTip1.StartsWith('Configure Bifrost Orchestrator:'), 'English setup tooltip');
        end else begin
            Assert.AreEqual('Uppsetning Bifröst stjórnanda', SetupAction.Caption, 'Icelandic setup action');
            Assert.AreEqual('Bifröst keðjur', PlaybooksAction.Caption, 'Icelandic playbooks action');
            Assert.AreEqual('Verkfæri', ToolsAction.Caption, 'Icelandic tools group');
            Assert.AreEqual('Keyrsluskrá keðju', InstancesAction.Caption, 'Icelandic execution log');
            Assert.AreEqual('Töflugögn', TableDataAction.Caption, 'Icelandic Table Data');
            Assert.AreEqual('Vinnublað töflugagna', WorksheetAction.Caption, 'Icelandic worksheet');
            Assert.AreEqual('Töfluafritun - vörpun', MappingAction.Caption, 'Icelandic mapping');
            Assert.IsTrue(SetupAction.ToolTip1.StartsWith('Stilla Bifröst stjórnandann:'), 'Icelandic setup tooltip');
        end;
        GlobalLanguage(PreviousLanguage);
    end;

    /// <summary>Issue #572 AC1: the Playbook Events action on every host page opens the page.</summary>
    [Test]
    procedure AC572_01_EveryHostPageOpensPlaybookEvents()
    var
        Playbook: Record "Playbook ori";
        Events: TestPage "Playbook Events ori";
        Setup: TestPage "Scheduler Setup ori";
        Overview: TestPage "Bifrost ori";
        Playbooks: TestPage "Playbooks ori";
        Card: TestPage "Playbook Card ori";
        PlaybookCode: Code[20];
    begin
        PlaybookCode := NewCode();
        Lib.CreatePlaybook(PlaybookCode);
        Playbook.Get(PlaybookCode);

        Setup.OpenView();
        Assert.IsTrue(Setup.Playbooks.Visible(), 'The Playbooks action stays visible on the setup page');
        Events.Trap();
        Setup.PlaybookEvents.Invoke();
        Events.Close();
        Setup.Close();

        Overview.OpenView();
        Assert.IsTrue(Overview.Playbooks.Visible(), 'The Playbooks action stays visible on the Bifröst page');
        Events.Trap();
        Overview.PlaybookEvents.Invoke();
        Events.Close();
        Overview.Close();

        Playbooks.OpenView();
        Events.Trap();
        Playbooks.PlaybookEvents.Invoke();
        Events.Close();
        Playbooks.Close();

        Card.OpenView();
        Card.GoToRecord(Playbook);
        Assert.IsTrue(Card.PlaybookEvents.Enabled(), 'Enabled on a saved playbook');
        Events.Trap();
        Card.PlaybookEvents.Invoke();
        Events.Close();
        Card.Close();

        Lib.Cleanup(PlaybookCode);
    end;

    /// <summary>Issue #572: a playbook without a code has no lines to open.</summary>
    [Test]
    procedure AC572_02_CardActionIsDisabledBeforeThePlaybookIsSaved()
    var
        Card: TestPage "Playbook Card ori";
    begin
        Card.OpenNew();
        Assert.IsFalse(Card.PlaybookEvents.Enabled(), 'Disabled while Code is empty');
        Card.Close();
    end;

    /// <summary>Issue #572 AC2: the card shows only the lines of its playbook and a new line gets it.</summary>
    [Test]
    procedure AC572_03_CardShowsOwnLinesAndFillsThePlaybook()
    var
        Playbook: Record "Playbook ori";
        EventLine: Record "Playbook Event ori";
        OtherLine: Record "Playbook Event ori";
        Events: TestPage "Playbook Events ori";
        Card: TestPage "Playbook Card ori";
        OwnCode: Code[20];
        OtherCode: Code[20];
        NewLineCode: Code[20];
    begin
        OwnCode := NewCode();
        OtherCode := NewCode();
        NewLineCode := NewCode();
        Lib.CreatePlaybook(OwnCode);
        Lib.CreatePlaybook(OtherCode);
        CreateEventLine(EventLine, OwnCode, 'Own line');
        CreateEventLine(OtherLine, OtherCode, 'Other line');
        Playbook.Get(OwnCode);

        Card.OpenView();
        Card.GoToRecord(Playbook);
        Events.Trap();
        Card.PlaybookEvents.Invoke();
        Assert.IsTrue(Events.First(), 'The line of the playbook is shown');
        Assert.AreEqual(OwnCode, Events."Playbook Code".Value(), 'Own playbook');
        Assert.IsFalse(Events.GoToRecord(OtherLine), 'No line of another playbook');
        Events.New();
        Events.Code.SetValue(NewLineCode);
        Events.Description.SetValue('New line');
        Events.Close();
        Card.Close();

        EventLine.Get(NewLineCode);
        Assert.AreEqual(OwnCode, EventLine."Playbook Code", 'A new line gets the playbook of the card');

        DeleteEventLines(OwnCode);
        DeleteEventLines(OtherCode);
        Lib.Cleanup(OwnCode);
        Lib.Cleanup(OtherCode);
    end;

    /// <summary>Issue #572: only a filter on exactly one playbook fills a new line.</summary>
    [Test]
    procedure AC572_04_OtherFiltersDoNotFillThePlaybook()
    var
        FirstCode: Code[20];
        SecondCode: Code[20];
    begin
        FirstCode := NewCode();
        SecondCode := NewCode();
        Lib.CreatePlaybook(FirstCode);
        Lib.CreatePlaybook(SecondCode);

        VerifyNewLinePlaybook('', '');
        VerifyNewLinePlaybook(FirstCode, FirstCode);
        VerifyNewLinePlaybook(FirstCode + '|' + SecondCode, '');
        VerifyNewLinePlaybook(CopyStr(FirstCode, 1, 10) + '*', '');

        Lib.Cleanup(FirstCode);
        Lib.Cleanup(SecondCode);
    end;

    local procedure LowerToHostPages(var LowerPermissions: Codeunit "Library - Lower Permissions")
    begin
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetExactPermissionSet('LOGIN');
        LowerPermissions.AddPermissionSet('BIFROST Read ori');
        LowerPermissions.AddPermissionSet('BIFROST PlaybVw ori');
        LowerPermissions.AddPermissionSet('BIFROST OrchSet ori');
        LowerPermissions.AddPermissionSet('Orch NoTools ori');
        Assert.IsTrue(LowerPermissions.HasChangedPermissions(), 'Test uses restricted permissions');
    end;

    /// <summary>Issue #572 AC4: the chat context is the current line, and no line leaves no context.</summary>
    [Test]
    procedure AC572_06_ChatContextFollowsTheCurrentLine()
    var
        FirstLine: Record "Playbook Event ori";
        SecondLine: Record "Playbook Event ori";
        Subscriber: Codeunit "Playbook Chat Host Sub ori";
        Events: TestPage "Playbook Events ori";
        PlaybookCode: Code[20];
        EmptyCode: Code[20];
        PreviousProvider: Enum "Chat Provider Type ori";
    begin
        PlaybookCode := NewCode();
        EmptyCode := NewCode();
        Lib.CreatePlaybook(PlaybookCode);
        Lib.CreatePlaybook(EmptyCode);
        CreateEventLine(FirstLine, PlaybookCode, 'Alpha line');
        CreateEventLine(SecondLine, PlaybookCode, '');
        // Ordered codes, so that First() is always the first line.
        RenameLine(FirstLine, 'A');
        RenameLine(SecondLine, 'B');
        PreviousProvider := UseChatVisibility(true);
        Subscriber.Reset();
        BindSubscription(Subscriber);

        Events.OpenEdit();
        Events.Filter.SetFilter("Playbook Code", PlaybookCode);
        Events.GoToRecord(FirstLine);
        Assert.IsTrue(Events.BifrostChat.Visible(), 'Chat FactBox is shown when ShowBifrostChat is true');
        AssertContext(Subscriber, FirstLine.SystemId, FirstLine.Code + ' Alpha line');
        Events.GoToRecord(SecondLine);
        AssertContext(Subscriber, SecondLine.SystemId, SecondLine.Code);
        Events.New();
        AssertNoContext(Subscriber);
        Assert.IsTrue(Events.First(), 'Back to the first line');
        AssertContext(Subscriber, FirstLine.SystemId, FirstLine.Code + ' Alpha line');
        Events.Filter.SetFilter("Playbook Code", EmptyCode);
        AssertNoContext(Subscriber);
        Events.Close();

        UnbindSubscription(Subscriber);
        RestoreChatProvider(PreviousProvider);
        DeleteEventLines(PlaybookCode);
        DeleteEventLines(EmptyCode);
        Lib.Cleanup(PlaybookCode);
        Lib.Cleanup(EmptyCode);
    end;

    /// <summary>Issue #572 AC4: the chat FactBox is hidden when the chat is not available.</summary>
    [Test]
    procedure AC572_07_ChatIsHiddenWhenNotAvailable()
    var
        EventLine: Record "Playbook Event ori";
        Subscriber: Codeunit "Playbook Chat Host Sub ori";
        Events: TestPage "Playbook Events ori";
        PlaybookCode: Code[20];
        PreviousProvider: Enum "Chat Provider Type ori";
    begin
        PlaybookCode := NewCode();
        Lib.CreatePlaybook(PlaybookCode);
        CreateEventLine(EventLine, PlaybookCode, 'Hidden');
        PreviousProvider := UseChatVisibility(false);
        Subscriber.Reset();
        BindSubscription(Subscriber);

        Events.OpenEdit();
        Events.GoToRecord(EventLine);
        Assert.IsFalse(Events.BifrostChat.Visible(), 'Chat FactBox is hidden');
        Assert.AreEqual(0, Subscriber.GetAppliedCount(), 'A hidden FactBox gets no context');
        Events.Close();

        UnbindSubscription(Subscriber);
        RestoreChatProvider(PreviousProvider);
        DeleteEventLines(PlaybookCode);
        Lib.Cleanup(PlaybookCode);
    end;

    /// <summary>Issue #572 AC5: action and page captions and tooltips in both languages.</summary>
    [Test]
    procedure AC572_08_PlaybookEventsActionIsBilingual()
    begin
        VerifyEventsAction(1033, 'Playbook Events', 'View and set up the events that start a playbook.', 'Bifrost Playbook Events');
        VerifyEventsAction(1039, 'Keðjuatburðir', 'Skoða og setja upp atburðina sem ræsa keðju.', 'Keðjuatburðir Bifrastar');
    end;

    /// <summary>Issue #572 clarification 1 answer 3: the refusal of a profile without an event line names the way to the page in both languages.</summary>
    [Test]
    procedure AC572_10_NoLineRefusalNamesTheWayInBothLanguages()
    begin
        VerifyNoLineText(1033, '(from Bifrost Playbooks, action Playbook Events)');
        VerifyNoLineText(1039, '(frá Bifröst keðjum, aðgerðin Keðjuatburðir)');
    end;

    /// <summary>Issue #572 AC3: without the right to the page the actions are not on the host pages.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure AC572_05_NoRightHidesTheActions()
    var
        LowerPermissions: Codeunit "Library - Lower Permissions";
    begin
        LowerToHostPages(LowerPermissions);
        VerifyActionsVisible(false);
        LowerPermissions.StopLoggingNAVPermissions();
    end;

    /// <summary>Issue #572 AC1 and AC3: the same user with BIFROST EventAdm ori sees the actions and opens the page.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure AC572_09_EventAdminSeesAndOpensTheActions()
    var
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Events: TestPage "Playbook Events ori";
        Setup: TestPage "Scheduler Setup ori";
    begin
        LowerToHostPages(LowerPermissions);
        LowerPermissions.AddPermissionSet('BIFROST EventAdm ori');
        VerifyActionsVisible(true);
        Setup.OpenView();
        Events.Trap();
        Setup.PlaybookEvents.Invoke();
        Events.Close();
        Setup.Close();
        LowerPermissions.StopLoggingNAVPermissions();
    end;

    local procedure VerifyEventsAction(LanguageId: Integer; Caption: Text; Tooltip: Text; PageCaption: Text)
    var
        PageAction: Record "Page Action";
        AllObj: Record AllObjWithCaption;
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        GetAction(PageAction, 'PlaybookEvents');
        Assert.AreEqual(Page::"Playbook Events ori", PageAction.RunObjectID, 'RunObject');
        Assert.AreEqual(Caption, PageAction.Caption, 'Action caption');
        Assert.AreEqual(Tooltip, PageAction.ToolTip1, 'Action tooltip');
        AllObj.Get(AllObj."Object Type"::Page, Page::"Playbook Events ori");
        Assert.AreEqual(PageCaption, AllObj."Object Caption", 'Page caption');
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure VerifyNoLineText(LanguageId: Integer; Way: Text)
    var
        DocSending: Codeunit "Playbook Doc Sending ori";
        RefusalText: Text;
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        RefusalText := DocSending.NoLineText('AC572');
        GlobalLanguage(PreviousLanguage);
        Assert.IsTrue(RefusalText.Contains('AC572'), 'The refusal names the profile');
        Assert.IsTrue(RefusalText.Contains(Way), 'The refusal names the way to the page: ' + RefusalText);
    end;

    local procedure VerifyActionsVisible(Expected: Boolean)
    var
        Setup: TestPage "Scheduler Setup ori";
        Overview: TestPage "Bifrost ori";
        Playbooks: TestPage "Playbooks ori";
        Card: TestPage "Playbook Card ori";
    begin
        // An action hidden by AccessByPermission is removed from the page, so reading it fails.
        Setup.OpenView();
        Assert.AreEqual(Expected, IsShownOnSetup(Setup), 'Setup page');
        Setup.Close();
        Overview.OpenView();
        Assert.AreEqual(Expected, IsShownOnOverview(Overview), 'Bifröst page');
        Overview.Close();
        Playbooks.OpenView();
        Assert.AreEqual(Expected, IsShownOnPlaybooks(Playbooks), 'Playbooks list');
        Playbooks.Close();
        Card.OpenView();
        Assert.AreEqual(Expected, IsShownOnCard(Card), 'Playbook card');
        Card.Close();
        ClearLastError();
    end;

    [TryFunction]
    local procedure IsShownOnSetup(var Setup: TestPage "Scheduler Setup ori")
    begin
        if not Setup.PlaybookEvents.Visible() then
            Error('');
    end;

    [TryFunction]
    local procedure IsShownOnOverview(var Overview: TestPage "Bifrost ori")
    begin
        if not Overview.PlaybookEvents.Visible() then
            Error('');
    end;

    [TryFunction]
    local procedure IsShownOnPlaybooks(var Playbooks: TestPage "Playbooks ori")
    begin
        if not Playbooks.PlaybookEvents.Visible() then
            Error('');
    end;

    [TryFunction]
    local procedure IsShownOnCard(var Card: TestPage "Playbook Card ori")
    begin
        if not Card.PlaybookEvents.Visible() then
            Error('');
    end;

    local procedure VerifyNewLinePlaybook(PlaybookFilter: Text; Expected: Text)
    var
        EventLine: Record "Playbook Event ori";
        Events: TestPage "Playbook Events ori";
        LineCode: Code[20];
    begin
        LineCode := NewCode();
        Events.OpenEdit();
        Events.Filter.SetFilter("Playbook Code", PlaybookFilter);
        Events.New();
        Events.Code.SetValue(LineCode);
        Events.Close();
        EventLine.Get(LineCode);
        Assert.AreEqual(Expected, EventLine."Playbook Code", 'Filter: ' + PlaybookFilter);
        EventLine.Delete(true);
    end;

    local procedure CreateEventLine(var EventLine: Record "Playbook Event ori"; PlaybookCode: Code[20]; Description: Text)
    begin
        EventLine.Init();
        EventLine.Code := NewCode();
        EventLine.Description := CopyStr(Description, 1, MaxStrLen(EventLine.Description));
        EventLine."Playbook Code" := PlaybookCode;
        EventLine.Insert(true);
    end;

    local procedure RenameLine(var EventLine: Record "Playbook Event ori"; Prefix: Text[1])
    var
        NewLineCode: Code[20];
    begin
        NewLineCode := CopyStr(Prefix + NewCode(), 1, MaxStrLen(NewLineCode));
        EventLine.Rename(NewLineCode);
    end;

    local procedure DeleteEventLines(PlaybookCode: Code[20])
    var
        EventLine: Record "Playbook Event ori";
    begin
        EventLine.SetRange("Playbook Code", PlaybookCode);
        EventLine.DeleteAll(true);
    end;

    local procedure AssertContext(Subscriber: Codeunit "Playbook Chat Host Sub ori"; ExpectedId: Guid; ExpectedCaption: Text)
    var
        TableId: Integer;
        RecordSystemId: Guid;
        DataCaption: Text;
    begin
        Subscriber.GetLast(TableId, RecordSystemId, DataCaption);
        Assert.AreEqual(Database::"Playbook Event ori", TableId, 'Context table');
        Assert.AreEqual(ExpectedId, RecordSystemId, 'Context record');
        Assert.AreEqual(ExpectedCaption, DataCaption, 'Context caption');
    end;

    local procedure AssertNoContext(Subscriber: Codeunit "Playbook Chat Host Sub ori")
    var
        TableId: Integer;
        RecordSystemId: Guid;
        DataCaption: Text;
    begin
        Subscriber.GetLast(TableId, RecordSystemId, DataCaption);
        Assert.AreEqual(0, TableId, 'No context table');
        Assert.IsTrue(IsNullGuid(RecordSystemId), 'No context record');
        Assert.AreEqual('', DataCaption, 'No context caption');
    end;

    local procedure NewCode(): Code[20]
    begin
        exit(CopyStr('E' + DelChr(Format(CreateGuid(), 0, 4), '=', '{}-'), 1, 20));
    end;

    local procedure UseChatVisibility(Shown: Boolean) PreviousProvider: Enum "Chat Provider Type ori"
    var
        BifrostSetup: Record "Setup ori";
        Provider: Codeunit "Chat Host Provider ori";
    begin
        if not BifrostSetup.Get() then begin
            BifrostSetup.Init();
            BifrostSetup.Insert(true);
        end;
        PreviousProvider := BifrostSetup."Chat Provider Type";
        if Shown then
            BifrostSetup."Chat Provider Type" := "Chat Provider Type ori"::"Orch Test Chat"
        else
            BifrostSetup."Chat Provider Type" := "Chat Provider Type ori"::None;
        BifrostSetup.Modify(true);
        Provider.SetConfigured(Shown);
    end;

    local procedure RestoreChatProvider(PreviousProvider: Enum "Chat Provider Type ori")
    var
        BifrostSetup: Record "Setup ori";
        Provider: Codeunit "Chat Host Provider ori";
    begin
        Provider.SetConfigured(false);
        if not BifrostSetup.Get() then
            exit;
        BifrostSetup."Chat Provider Type" := PreviousProvider;
        BifrostSetup.Modify(true);
    end;

    local procedure VerifyNextVisibleAction(First: Record "Page Action"; Second: Record "Page Action")
    var
        Between: Record "Page Action";
    begin
        Assert.IsTrue(First."Action Index" < Second."Action Index", 'Playbooks follows Dashboards');
        Between.SetRange("Page ID", Page::"Bifrost ori");
        Between.SetRange("Parent Action ID", First."Parent Action ID");
        Between.SetFilter("Action Index", '>%1&<%2', First."Action Index", Second."Action Index");
        Assert.IsTrue(Between.IsEmpty(), 'Nothing stands between Dashboards and Playbooks');
    end;

    local procedure GetAction(var PageAction: Record "Page Action"; ActionName: Text)
    begin
        PageAction.SetRange("Page ID", Page::"Bifrost ori");
        PageAction.SetRange(Name, ActionName);
        Assert.IsTrue(PageAction.FindFirst(), 'Related action exists: ' + ActionName);
    end;
}
