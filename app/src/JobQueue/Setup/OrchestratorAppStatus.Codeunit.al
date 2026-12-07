namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

/// <summary>Reports read-only Orchestrator setup readiness to Help.Apps.Get.</summary>
codeunit 10035573 "Orchestrator App Status ori"
{
    Access = Internal;
    InherentPermissions = X;
    InherentEntitlements = X;
    Permissions = tabledata "Scheduler Setup ori" = r;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Help Apps Events ori", OnGetAppStatus, '', false, false)]
    local procedure GetAppStatus(AppId: Guid; Detail: Boolean; var AppStatus: Codeunit "Help App Status ori")
    var
        Setup: Record "Scheduler Setup ori";
        AppInfo: ModuleInfo;
        HasSetup: Boolean;
        HasJobQueueUser: Boolean;
    begin
        NavApp.GetCurrentModuleInfo(AppInfo);
        if AppId <> AppInfo.Id() then
            exit;

        Setup.SetLoadFields("Job Queue User ID");
        HasSetup := Setup.Get();
        if HasSetup then
            HasJobQueueUser := Setup."Job Queue User ID" <> '';
        AppStatus.SetReady(HasSetup and HasJobQueueUser);
        if not HasSetup then
            AppStatus.SetNextStep(OpenSetupTxt, '', Page::"Scheduler Setup ori")
        else
            if not HasJobQueueUser then
                AppStatus.SetNextStep(ChooseUserTxt, '', Page::"Scheduler Setup ori")
            else
                AppStatus.SetNextStep(CheckStatusTxt, 'Orchestrator.Status.Get', 0);

        if not Detail then
            exit;
        AppStatus.AddStep('SETUP', SetupStepTxt, HasSetup);
        AppStatus.SetStepAction('SETUP', '', Page::"Scheduler Setup ori", OpenSetupTxt);
        AppStatus.AddStep('JOB-QUEUE-USER', UserStepTxt, HasJobQueueUser);
        AppStatus.SetStepAction('JOB-QUEUE-USER', '', Page::"Scheduler Setup ori", ChooseUserTxt);
        AppStatus.AddNote(SetupScopeTxt);
    end;

    var
        SetupStepTxt: Label 'Create Orchestrator setup', Comment = 'is-IS=Stofnaðu uppsetningu vinnsluraðara';
        UserStepTxt: Label 'Select the Job Queue user', Comment = 'is-IS=Veldu notanda vinnsluraða';
        OpenSetupTxt: Label 'Open Orchestrator Setup to create the setup record.', Comment = 'is-IS=Opnaðu uppsetningu vinnsluraðara til að stofna uppsetningarfærsluna.';
        ChooseUserTxt: Label 'Select the user who will run the Job Queue in Orchestrator Setup.', Comment = 'is-IS=Veldu notandann sem keyrir vinnsluraðir í uppsetningu vinnsluraðara.';
        CheckStatusTxt: Label 'Check Orchestrator health and scheduled entries with Orchestrator.Status.Get.', Comment = 'is-IS=Athugaðu stöðu vinnsluraðara og áætlaðar færslur með Orchestrator.Status.Get.';
        SetupScopeTxt: Label 'Setup readiness checks the setup record and configured Job Queue user. Use Orchestrator.Status.Get for running status. Notifications and client credentials are optional.', Comment = 'is-IS=Staða uppsetningar byggist á uppsetningarfærslu og völdum notanda vinnsluraða. Notaðu Orchestrator.Status.Get fyrir keyrslustöðu. Tilkynningar og biðlaraauðkenni eru valfrjáls.';
}
