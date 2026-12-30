namespace Origo.Bifrost.Orchestrator;

/// <summary>
/// Operations role for Bifrost Orchestrator: monitor, run and restart scheduled entries
/// and read the scheduler setup, without being able to change the setup
/// or the recurring templates. Assign it together with a Bifröst Foundation permission
/// set; playbook execution is granted separately by <c>BIFROST PlaybVw ori</c>.
/// </summary>
permissionset 10035537 "BIFROST OrchMgt ori"
{
    Assignable = true;
    IncludedPermissionSets = "BIFROST CopyAuth ori";
    Caption = 'Bifrost Orchestrator Mgt.', MaxLength = 30, Comment = 'is-IS=Stjórnun Bifröst stjórnanda';

    Permissions =
        codeunit "Orchestrator App Status ori" = X,
        tabledata "Playbook Transform ori" = RIMD,
        page "Playbook Transforms ori" = X,
        page "Playbook Stylesheet ori" = X,
        codeunit "Playbook Transform Exec ori" = X,
        codeunit "Playbook Transform Verify ori" = X,
        // #286: retain grants for the released Copy Plan tables and pages while Pending (AL0432; removal #332).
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
        page "Copy Tables Mapping ori" = X,
        page "Copy Table Mapping Card ori" = X,
        page "Copy Fields Mapping ori" = X,
        page "Copy Tbl. Fields Selection ori" = X,
        page "Copy Table Templates ori" = X,
        codeunit "Copy Table Events ori" = X,
        codeunit "Copy Table Task ori" = X,
        codeunit "Copy Table Job Queue ori" = X,
        codeunit "Copy Table Progress Dialog ori" = X,
        codeunit "Internal Copy Table ori" = X,
        codeunit "Swap Amount Sign ori" = X,

        tabledata "Scheduled Entry ori" = RIMD,
        tabledata "Scheduler Setup ori" = R,
        tabledata "Recurring Template ori" = R,
        tabledata "JQ Parameter ori" = RIMD,
        page "Scheduled Entry Card ori" = X,
        page "Sched. Entry Subform ori" = X,
        // AL0432: Obsolete Pending API page (#331, removal #332); the grant stays only for external callers of scheduledEntries until #332 removes the page (no in-app path calls it since #350).
#pragma warning disable AL0432
        page "Scheduler Status ori" = X,
#pragma warning restore AL0432
        page "Recurring Templates ori" = X,
        page "Recurring Template ori" = X,
        // AL0432: Obsolete Pending API page (#331, removal #332); the grant stays only for external callers of scheduledEntries until #332 removes the page (no in-app path calls it since #350).
#pragma warning disable AL0432
        page "Log Entry ori" = X,
#pragma warning restore AL0432
        // AL0432: Obsolete Pending API page (#331, removal #332); the grant stays only for external callers of scheduledEntries until #332 removes the page (no in-app path calls it since #350).
#pragma warning disable AL0432
        page "Categories ori" = X,
#pragma warning restore AL0432
        // AL0432: Obsolete Pending API page (#331, removal #332); the grant stays only for external callers of scheduledEntries until #332 removes the page (no in-app path calls it since #350).
#pragma warning disable AL0432
        page "Entries API ori" = X,
#pragma warning restore AL0432
        // AL0432: Obsolete Pending API page (#331, removal #332); the grant stays only for external callers of scheduledEntries until #332 removes the page (no in-app path calls it since #350).
#pragma warning disable AL0432
        page "Scheduled Entry API ori" = X,
#pragma warning restore AL0432
        codeunit "Scheduler Mgt ori" = X,
        codeunit "Copy Suppress Commit ori" = X,
        codeunit "Playbook XML ori" = X,
        codeunit "Playbook XSLT ori" = X,
        codeunit "XSLT Check ori" = X,
        codeunit "Scheduler Handler ori" = X,
        codeunit "Scheduler Events ori" = X,
        codeunit "Scheduler Manual Evt ori" = X,
        codeunit "Schedule Calc ori" = X,
        codeunit "Email Send ori" = X,
        codeunit "Email Restart Send ori" = X,
        codeunit "Email Notification ori" = X,
        codeunit "None Notification ori" = X,
        codeunit "Telegram Send ori" = X,
        page "Transform Cultures ori" = X,
        codeunit "Transform Format ori" = X,
        codeunit "Transform Date ori" = X,
        codeunit "Transform Text ori" = X,
        codeunit "Telegram Notif. ori" = X;
}
