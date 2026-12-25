namespace Origo.Bifrost.Orchestrator;

/// <summary>Authors mapping definitions without access to execution history.</summary>
permissionset 10035541 "BIFROST CopyAuth ori"
{
    Assignable = true;
    Caption = 'Bifrost Copy Mapping Author', Comment = 'is-IS=Bifröst höfundur afritunarvarpana';
    Permissions = table "Copy Table Mapping ori" = X,
        table "Copy Field Rule ori" = X,
        table "Copy Value Map ori" = X,
        table "Copy Value Map Entry ori" = X,
        table "Copy Mapping Route ori" = X,
        table "Copy Mapping Route Target ori" = X,
        table "Copy Mapping Route Cond ori" = X,
        tabledata "Copy Table Mapping ori" = RIMD,
        tabledata "Copy Field Rule ori" = RIMD,
        tabledata "Copy Value Map ori" = RIMD,
        tabledata "Copy Value Map Entry ori" = RIMD,
        tabledata "Copy Mapping Route ori" = RIMD,
        tabledata "Copy Mapping Route Target ori" = RIMD,
        tabledata "Copy Mapping Route Cond ori" = RIMD,
        codeunit "Copy Mapping Check ori" = X,
        codeunit "Copy Route Mgt ori" = X,
        codeunit "Copy Parse ori" = X,
        codeunit "Copy Parameters ori" = X,
        page "Copy Tables Mapping ori" = X,
        page "Copy Table Mapping Card ori" = X,
        page "Copy Fields Mapping ori" = X,
        page "Copy Mapping Routes ori" = X,
        page "Copy Mapping Route Targets ori" = X,
        page "Copy Mapping Route Conds ori" = X,
        page "Copy Tbl. Fields Selection ori" = X;
}
