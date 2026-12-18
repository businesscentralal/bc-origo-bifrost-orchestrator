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
            exit('### Taka verkflæði úr notkun');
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
        Assert.IsFalse(Overview.Contains('**Related > Bifrost Orchestrator Setup**'), 'No pre-#364 English path');
        Assert.IsFalse(Overview.Contains('On **Bifrost Setup**, open **Related > Bifrost Playbooks**'), 'No obsolete English path');
        Assert.IsTrue(Overview.Contains('**Related** lists only the setup pages, under **Related > Setup**'), 'English Related holds only setup');
        Assert.IsFalse(Overview.Contains('**Related** has the same groups'), 'No claim that Related repeats the Tools group');
        GlobalLanguage(1039);
        Overview := Help.GetOverview();
        Assert.IsTrue(Overview.Contains('Á síðunni **Bifröst**'), 'Icelandic overview entry');
        Assert.IsTrue(Overview.Contains('**Uppsetning > Uppsetning Bifröst stjórnanda**'), 'Icelandic setup entry');
        Assert.IsFalse(Overview.Contains('**Tengt > Uppsetning Bifröst stjórnanda**'), 'No pre-#364 Icelandic path');
        Assert.IsFalse(Overview.Contains('Á síðunni **Uppsetning Bifröst** skaltu opna **Tengt > Bifröst keðjur**'), 'No obsolete Icelandic path');
        Assert.IsTrue(Overview.Contains('**Tengt** sýnir aðeins uppsetningarsíðurnar, undir **Tengt > Uppsetning**'), 'Icelandic Related holds only setup');
        Assert.IsFalse(Overview.Contains('**Tengt** hefur sömu hópa'), 'No Icelandic claim that Related repeats the Tools group');
        GlobalLanguage(PreviousLanguage);
    end;

    /// <summary>Issue #286 AC2: compatibility actions stay hidden and inert while Copy Mapping remains available.</summary>
    [Test]
    procedure AC286_AC2_CopyPlanActionsStayHidden()
    var
        PageAction: Record "Page Action";
        Overview: TestPage "Bifrost ori";
        Setup: TestPage "Setup ori";
        CopyPlanCard: TestPage "Copy Plan Card ori";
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
            Assert.IsTrue(Overview.CopyTablesMapping.Visible(), 'Replacement Copy Tables Mapping stays visible');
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
    local procedure TryReadGeneratePlaybookAction(var CopyPlanCard: TestPage "Copy Plan Card ori"; var ActionVisible: Boolean; var ActionEnabled: Boolean)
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
        VerifyPromoted('OrchestratorSetup');
        VerifyPromoted('Playbooks');
        VerifyPromoted('PlaybookInstances');
        VerifyPromoted('TableData');
        VerifyPromoted('TableDataWorksheet');
        VerifyPromoted('CopyTablesMapping');
        VerifyPromoted('CopyPlans');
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
        Worksheet: TestPage "Table Data ori";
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
        Overview.PlaybookInstances.Invoke();
        Instances.Close();
        Management.Trap();
        Overview.TableData.Invoke();
        Assert.IsTrue(Management.ShowAuditFieldsField.Visible(), 'Table Data opens the management page');
        Management.Close();
        Worksheet.Trap();
        Overview.TableDataWorksheet.Invoke();
        Worksheet.PageSizeField.AssertEquals(50);
        Worksheet.Close();
        Mapping.Trap();
        Overview.CopyTablesMapping.Invoke();
        Mapping.Close();
        Overview.Close();
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure VerifyMetadata(LanguageId: Integer)
    var
        FoundationSetupAction: Record "Page Action";
        SetupAction: Record "Page Action";
        PlaybooksAction: Record "Page Action";
        ToolsAction: Record "Page Action";
        InstancesAction: Record "Page Action";
        NavSetupGroup: Record "Page Action";
        NavToolsGroup: Record "Page Action";
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        GetAction(FoundationSetupAction, 'BifrostSetup');
        GetAction(SetupAction, 'OrchestratorSetup');
        GetAction(PlaybooksAction, 'Playbooks');
        GetAction(ToolsAction, 'Tools');
        GetAction(InstancesAction, 'PlaybookInstances');
        GetAction(NavSetupGroup, 'NavSetup');
        GetAction(NavToolsGroup, 'NavTools');
        // #364: setup sits with Bifrost Setup in Foundation's Setup group; Playbooks and the app's Tools group sit in Foundation's Tools group.
        Assert.IsTrue(FoundationSetupAction."Action Index" < SetupAction."Action Index", 'Orchestrator setup follows Foundation setup');
        Assert.AreEqual(NavSetupGroup."Action ID", FoundationSetupAction."Parent Action ID", 'Bifrost Setup is in the Setup group');
        Assert.AreEqual(NavSetupGroup."Action ID", SetupAction."Parent Action ID", 'Orchestrator setup is in the Setup group');
        Assert.AreEqual(NavToolsGroup."Action ID", PlaybooksAction."Parent Action ID", 'Playbooks is in the Tools group');
        Assert.AreEqual(NavToolsGroup."Action ID", ToolsAction."Parent Action ID", 'The app Tools group is in the Tools group');
        Assert.AreEqual(ToolsAction."Action ID", InstancesAction."Parent Action ID", 'The app Tools group keeps its actions');
        Assert.IsTrue(PlaybooksAction."Action Index" < ToolsAction."Action Index", 'Tools follows Playbooks');
        Assert.AreEqual(Page::"Scheduler Setup ori", SetupAction.RunObjectID, 'Setup RunObject');
        if LanguageId = 1033 then begin
            Assert.AreEqual('Bifrost Orchestrator Setup', SetupAction.Caption, 'English setup action');
            Assert.AreEqual('Bifrost Playbooks', PlaybooksAction.Caption, 'English playbooks action');
            Assert.AreEqual('Tools', ToolsAction.Caption, 'English tools group');
            Assert.IsTrue(SetupAction.ToolTip1.StartsWith('Configure Bifrost Orchestrator:'), 'English setup tooltip');
        end else begin
            Assert.AreEqual('Uppsetning Bifröst stjórnanda', SetupAction.Caption, 'Icelandic setup action');
            Assert.AreEqual('Bifröst keðjur', PlaybooksAction.Caption, 'Icelandic playbooks action');
            Assert.AreEqual('Verkfæri', ToolsAction.Caption, 'Icelandic tools group');
            Assert.IsTrue(SetupAction.ToolTip1.StartsWith('Stilla Bifröst stjórnandann:'), 'Icelandic setup tooltip');
        end;
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure GetAction(var PageAction: Record "Page Action"; ActionName: Text)
    begin
        PageAction.SetRange("Page ID", Page::"Bifrost ori");
        PageAction.SetRange(Name, ActionName);
        Assert.IsTrue(PageAction.FindFirst(), 'Related action exists: ' + ActionName);
    end;
}
