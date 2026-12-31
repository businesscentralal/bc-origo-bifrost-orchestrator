/// <summary>
/// Full administration permissions for Bifrost playbooks: the "BIFROST PlaybAdm ori" / "BIFROST
/// PlaybVw ori" pair implements a view-vs-run split for the Playbook feature.
///
/// This set (PlaybAdm) grants every playbook page, read/insert/modify/delete on every
/// playbook-related table, and execute on every codeunit that runs or dispatches a playbook:
/// "Playbook Runner ori" (foreground Run Now and the Job Queue path), "Playbook Step Executor ori"
/// and "Msg Executor ori" (per-step dispatch into Bifrost Foundation), "Playbook JQ Dispatcher ori"
/// (the Job Queue entry point) and "Playbook Log Mgt ori" (writes instance/step log records during
/// a run), plus "Table JSON Export ori" and "Table JSON Import ori" (table data files, #155). Assign it to users
/// who configure, schedule and execute playbooks.
///
/// See "BIFROST PlaybVw ori" for the read-only counterpart and why it withholds every one of these
/// codeunits plus the "Schedule Playbook ori" page.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

permissionset 10035538 "BIFROST PlaybAdm ori"
{
    Caption = 'Bifrost Playbook Admin', Comment = 'is-IS=Bifröst keðjustjórnandi';
    Assignable = true;
    IncludedPermissionSets = "BIFROST ConfInt ori", "BIFROST CopyAuth ori";

    Permissions =
        codeunit "Table Data Restriction ori" = X,
        codeunit "Playbook Integrity ori" = X,
        codeunit "Playbook Integrity Events ori" = X,
        tabledata "Playbook Transform ori" = RIMD,
        page "Playbook Transforms ori" = X,
        codeunit "Playbook Transform Exec ori" = X,
        codeunit "Playbook Transform Verify ori" = X,
        // The RunObject navigation check also requires Execute on the source table.
        // #286: retain grants for the released Copy Plan tables and pages while Pending (AL0432; removal #332).
#pragma warning disable AL0432
        table "Copy Plan ori" = X,
#pragma warning restore AL0432
#pragma warning disable AL0432
        page "Copy Plans ori" = X,
#pragma warning restore AL0432
#pragma warning disable AL0432
        page "Copy Plan Card ori" = X,
#pragma warning restore AL0432
#pragma warning disable AL0432
        page "Copy Plan Fields ori" = X,
#pragma warning restore AL0432
#pragma warning disable AL0432
        tabledata "Copy Plan ori" = RIMD,
#pragma warning restore AL0432
#pragma warning disable AL0432
        tabledata "Copy Plan Field ori" = RIMD,
#pragma warning restore AL0432
        table "Copy Table Mapping ori" = X,
        // #301: retain the grant for the released Copy Field Mapping table while Pending (AL0432; removal #332).
#pragma warning disable AL0432
        table "Copy Field Mapping ori" = X,
#pragma warning restore AL0432
        tabledata "Copy Table Mapping ori" = RIMD,
        // #301: retain the grant for the released Copy Field Mapping table while Pending (AL0432; removal #332).
#pragma warning disable AL0432
        tabledata "Copy Field Mapping ori" = RIMD,
#pragma warning restore AL0432
        page "Transform Cultures ori" = X,
        codeunit "Transform Format ori" = X,
        codeunit "Transform Date ori" = X,
        codeunit "Transform Text ori" = X,
        page "Copy Tables Mapping ori" = X,
        page "Copy Table Mapping Card ori" = X,
        page "Copy Fields Mapping ori" = X,
        page "Copy Mapping Routes ori" = X,
        page "Copy Mapping Route Targets ori" = X,
        page "Copy Mapping Route Conds ori" = X,
        page "Copy Tbl. Fields Selection ori" = X,
        page "Copy Table Templates ori" = X,
        codeunit "Copy Table Events ori" = X,
        codeunit "Playbook XML ori" = X,
        codeunit "Playbook XSLT ori" = X,
        codeunit "XSLT Check ori" = X,
        page "Playbook Stylesheet ori" = X,
        codeunit "Copy Table Task ori" = X,
        codeunit "Copy Table Job Queue ori" = X,
        codeunit "Copy Table Progress Dialog ori" = X,
        codeunit "Internal Copy Table ori" = X,
        codeunit "Copy Suppress Commit ori" = X,
        codeunit "Swap Amount Sign ori" = X,

        page "Playbook Card ori" = X,
        page "Playbook Cond. Subpage ori" = X,
        page "Playbook Instance Card ori" = X,
        page "Playbook Instances ori" = X,
        page "Playbook Cues ori" = X,
        codeunit "Playbook Run Cues ori" = X,
        page "Playbook Last Run FB ori" = X,
        page "Playbooks ori" = X,
        page "Playbook Step Log Dtl. FB ori" = X,
        page "Playbook Step Logs Sub. ori" = X,
        page "Playbook Steps Subpage ori" = X,
        page "Playbook Step Template FB ori" = X,
        page "Playbook Template Editor ori" = X,
        page "Schedule Playbook ori" = X,
        page "Table Data ori" = X,
        page "Table Data Fields ori" = X,
        tabledata "JQ Parameter ori" = RIMD,
        tabledata "Playbook ori" = RIMD,
        tabledata "Playbook Condition ori" = RIMD,
        tabledata "Playbook Step ori" = RIMD,
        tabledata "Playbook Instance ori" = RIMD,
        tabledata "Playbook Step Log ori" = RIMD,
        tabledata "Report Request Preset ori" = RIMD,
        codeunit "Playbook Runner ori" = X,
        codeunit "Playbook Event Sync ori" = X,
        codeunit "Playbook Event Job ori" = X,
        codeunit "Playbook Header Stamp ori" = X,
        codeunit "Playbook Run Scope ori" = X,
        codeunit "Playbook Wait Mgt ori" = X,
        codeunit "Playbook Wait Job ori" = X,
        codeunit "Playbook Retry Verify ori" = X,
        tabledata "Playbook Wait ori" = RIMD,
        codeunit "Playbook Step Executor ori" = X,
        codeunit "Playbook Response Scrub ori" = X,
        codeunit "Msg Executor ori" = X,
        codeunit "Playbook Effect Guard ori" = X,
        codeunit "Playbook JQ Dispatcher ori" = X,
        codeunit "Playbook Log Mgt ori" = X,
        codeunit "Table JSON Export ori" = X,
        codeunit "Table JSON Import ori" = X,
        codeunit "Table Data Mgt ori" = X,
        page "Table Data Management ori" = X,
        page "Table Data Editor ori" = X,
        page "Table Data Import ori" = X,
        page "Validated Fields ori" = X,
        page "Table Data Permissions ori" = X,
        table "Table Data Edit ori" = X,
        table "Table Data Access ori" = X,
        tabledata "Table Data Edit ori" = RIMD,
        tabledata "Table Data Access ori" = RIMD,
        codeunit "Table Data Filter Mgt ori" = X,
        codeunit "Table Data Edit Mgt ori" = X,
        codeunit "Table Data JSON Mgt ori" = X,
        codeunit "Table Data Excel Export ori" = X,
        codeunit "Table Data Excel Import ori" = X;
}
