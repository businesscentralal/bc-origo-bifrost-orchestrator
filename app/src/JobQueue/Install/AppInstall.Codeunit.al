namespace Origo.Bifrost.Orchestrator;

using System.DataAdministration;
using System.Upgrade;

/// <summary>
/// Handles fresh installation of the Bifrost Orchestrator extension: initialises the setup record,
/// lets subscribers register their job queue codeunits and registers the retention policies.
/// </summary>
codeunit 10035537 "App Install ori"
{
    Access = Internal;
    Subtype = Install;

    trigger OnInstallAppPerCompany()
    var
        SchedulerSetup: Record "Scheduler Setup ori";
        JobQueueManagement: Codeunit "Scheduler Mgt ori";
        Secrets: Codeunit "Secrets ori";
        AppUpgrade: Codeunit "App Upgrade ori";
        UpgradeTag: Codeunit "Upgrade Tag";
    begin
        SchedulerSetup.OnOpenEmptyRec();
        JobQueueManagement.RegisterJobQueues();
        RegisterRetentionPolicies();
        Secrets.RegisterAll();
        // Fresh installs have no legacy mappings. Do not migrate their future atomic mappings.
        if not UpgradeTag.HasUpgradeTag(AppUpgrade.GetCopyAtomicUpgradeTag()) then
            UpgradeTag.SetUpgradeTag(AppUpgrade.GetCopyAtomicUpgradeTag());
    end;

    local procedure RegisterRetentionPolicies()
    var
        RetenPolAllowedTables: Codeunit "Reten. Pol. Allowed Tables";
        Filters: JsonArray;
    begin
        // field 30 = "Started At" on Playbook Instance ori; min 28 days
        RetenPolAllowedTables.AddAllowedTable(Database::"Playbook Instance ori", 30, 28,
            Enum::"Reten. Pol. Filtering"::"Playbook Run ori", Enum::"Reten. Pol. Deleting"::Default, Filters);
        RetenPolAllowedTables.AddAllowedTable(Database::"Playbook Step Log ori");
    end;
}
