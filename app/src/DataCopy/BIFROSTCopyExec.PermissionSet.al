namespace Origo.Bifrost.Orchestrator;

using System.Environment;

/// <summary>Grants execution and private history access without granting base-table data permissions.</summary>
permissionset 10035542 "BIFROST CopyExec ori"
{
    Assignable = true;
    Caption = 'Copy mapping execution', Comment = 'is-IS=Keyrsla afritunarvörpunar';
    Permissions =
        codeunit "Internal Copy Table ori" = X,
        codeunit "Copy Suppress Commit ori" = X,
        codeunit "Copy Mapping Check ori" = X,
        codeunit "Copy Parse ori" = X,
        codeunit "Copy Parameters ori" = X,
        codeunit "Copy Delete Registry ori" = X,
        codeunit "Copy Table Task ori" = X,
        codeunit "Copy Table Job Queue ori" = X,
        codeunit "Copy Msg Common ori" = X,
        codeunit "Copy Msg Handler ori" = X,
        tabledata "Copy Table Mapping ori" = RM,
        tabledata "Copy Field Rule ori" = R,
        tabledata "Copy Value Map ori" = R,
        tabledata "Copy Value Map Entry ori" = R,
        tabledata "Copy Mapping Route ori" = R,
        tabledata "Copy Mapping Route Target ori" = R,
        tabledata "Copy Mapping Route Cond ori" = R,
        codeunit "Copy Route Mgt ori" = X,
        tabledata "Copy Table Run ori" = RIM,
        tabledata "Copy Table Run Issue ori" = RIM,
        tabledata "Copy Key Map ori" = RIM,
        tabledata "Scheduler Setup ori" = R,
        tabledata "Active Session" = R;
}
