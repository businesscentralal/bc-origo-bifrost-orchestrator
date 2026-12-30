namespace Origo.Bifrost.Orchestrator;

/// <summary>Set up playbook events. An event can start a playbook for many users.</summary>
permissionset 10035499 "BIFROST EventAdm ori"
{
    Caption = 'Bifrost Event Admin', Comment = 'is-IS=Bifröst atburðastjórnandi';
    Assignable = true;

    Permissions =
        tabledata "Playbook Event ori" = RIMD,
        tabledata "Playbook Event Doc ori" = RIMD,
        tabledata "Playbook Event Param ori" = RIMD,
        tabledata "Record Event Setup ori" = RIMD,
        tabledata "Record Event Field ori" = RIMD,
        tabledata "Webhook Event Setup ori" = RIMD,
        tabledata "Playbook ori" = R,
        tabledata "Playbook Instance ori" = R,
        tabledata "Playbook Step ori" = R,
        table "Playbook Event ori" = X,
        page "Playbook Events ori" = X,
        page "Playbook Event Choices ori" = X,
        page "Playbook Event Guide ori" = X,
        page "Playbook Event Params ori" = X,
        page "Playbook Event Doc ori" = X,
        page "Record Event Setup ori" = X,
        page "Record Event Fields ori" = X,
        codeunit "Copy Mapping Check ori" = X,
        page "Webhook Event Setup ori" = X,
        codeunit "Playbook Event Guard ori" = X,
        codeunit "Playbook Event Guide ori" = X,
        codeunit "Playbook Retry Verify ori" = X,
        codeunit "Playbook Wait Mgt ori" = X;
}
