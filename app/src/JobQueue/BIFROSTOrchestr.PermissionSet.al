namespace Origo.Bifrost.Orchestrator;

/// <summary>
/// Full scheduling and playbook role, including confirmation of the starter's own runs.
/// Copy mapping, events, Table Data and answering other users' runs have separate sets.
/// Assign with a Bifröst Foundation set (<c>BIFROST Full ori</c> or <c>BIFROST Read ori</c>).
/// The message loop, request log and secret store live in Foundation; scheduling
/// additionally needs the base-application job queue permissions.
/// </summary>
permissionset 10035535 "BIFROST Orchestr ori"
{
    Assignable = true;
    Caption = 'Bifrost Orchestrator', MaxLength = 30, Comment = 'is-IS=Bifröst stjórnandi';
    IncludedPermissionSets = "BIFROST ConfInt ori";
    Permissions =
        codeunit "Playbook Integrity ori" = X,
        codeunit "Playbook Integrity Events ori" = X,
        codeunit "Orchestrator App Status ori" = X,
        tabledata "Playbook Transform ori" = RIMD,
        page "Playbook Transforms ori" = X,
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

        codeunit "Report Parameters ori" = X,
        codeunit "Report Layout Read Handler ori" = X,
        codeunit "Report Layout List Msg ori" = X,
        codeunit "Report Layout Get Msg ori" = X,
        tabledata "JQ Parameter ori" = RIMD,
        // AL0432: Obsolete Pending table (#350, removal #332); AS0103 requires a grant until the Removed step. The upgrade empties the table.
#pragma warning disable AL0432
        tabledata "Client Credentials ori" = RIMD,
#pragma warning restore AL0432
        tabledata "Playbook Condition ori" = RIMD,
        tabledata "Playbook Instance ori" = RIMD,
        tabledata "Playbook Step Log ori" = RIMD,
        tabledata "Playbook Step ori" = RIMD,
        tabledata "Playbook ori" = RIMD,
        tabledata "Recurring Template ori" = RIMD,
        tabledata "Report Request Preset ori" = RIMD,
        tabledata "Scheduled Entry ori" = RIMD,
        tabledata "Scheduler Setup ori" = RIMD,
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
        page "Log Entry ori" = X,
#pragma warning restore AL0432
        page "Playbook Card ori" = X,
        page "Playbook Cond. Subpage ori" = X,
        page "Playbook Instance Card ori" = X,
        page "Playbook Instances ori" = X,
        page "Playbook Last Run FB ori" = X,
        page "Playbook Step Log Dtl. FB ori" = X,
        page "Playbook Step Logs Sub. ori" = X,
        page "Playbook Step Template FB ori" = X,
        page "Playbook Steps Subpage ori" = X,
        page "Playbook Template Editor ori" = X,
        page "Playbooks ori" = X,
        page "Recurring Template ori" = X,
        page "Recurring Templates ori" = X,
        page "Report Preset Card ori" = X,
        page "Sched. Entry Subform ori" = X,
        page "Schedule Playbook ori" = X,
        // AL0432: Obsolete Pending API page (#331, removal #332); the grant stays only for external callers of scheduledEntries until #332 removes the page (no in-app path calls it since #350).
#pragma warning disable AL0432
        page "Scheduled Entry API ori" = X,
#pragma warning restore AL0432
        page "Scheduled Entry Card ori" = X,
        page "Scheduler Setup Wizard ori" = X,
        page "Scheduler Setup ori" = X,
        // AL0432: Obsolete Pending API page (#331, removal #332); the grant stays only for external callers of scheduledEntries until #332 removes the page (no in-app path calls it since #350).
#pragma warning disable AL0432
        page "Scheduler Status ori" = X,
#pragma warning restore AL0432
        page "Playbook Cues ori" = X,
        codeunit "Playbook Run Cues ori" = X,
        codeunit "App Install ori" = X,
        codeunit "App Upgrade ori" = X,
        codeunit "Email Notification ori" = X,
        codeunit "Email Send Msg ori" = X,
        codeunit "Email Send ori" = X,
        codeunit "Email Restart Send ori" = X,
        codeunit "Entry Msg Handler ori" = X,
        codeunit "Entry Restart Msg ori" = X,
        codeunit "Entry RestartIf Msg ori" = X,
        codeunit "Help Get Impl ori" = X,
        codeunit "Help ori" = X,
        codeunit "Msg Executor ori" = X,
        codeunit "Playbook Effect Guard ori" = X,
        codeunit "None Notification ori" = X,
        codeunit "Orch B1 Contract Parts ori" = X,
        codeunit "Orch B2 Contract Parts ori" = X,
        codeunit "Overview Subscriber ori" = X,
        codeunit "Playbook Enqueue Msg ori" = X,
        codeunit "Playbook JQ Dispatcher ori" = X,
        codeunit "Playbook JSON Helper ori" = X,
        codeunit "Playbook Log Mgt ori" = X,
        codeunit "Playbook Msg Handler ori" = X,
        codeunit "Playbook Run Msg ori" = X,
        codeunit "Playbook Runner ori" = X,
        codeunit "Playbook Header Stamp ori" = X,
        codeunit "Playbook Run Scope ori" = X,
        codeunit "Playbook Wait Mgt ori" = X,
        codeunit "Playbook Wait Job ori" = X,
        codeunit "Playbook Retry Verify ori" = X,
        tabledata "Playbook Wait ori" = RIMD,
        codeunit "Playbook Schedule Msg ori" = X,
        codeunit "Playbook Verify Lookup ori" = X,
        codeunit "Playbook Verify Msg ori" = X,
        codeunit "Playbook Verify Step ori" = X,
        codeunit "Playbook Verify Template ori" = X,
        codeunit "Playbook Verify ori" = X,
        codeunit "Playbook Step Executor ori" = X,
        codeunit "Playbook Response Scrub ori" = X,
        codeunit "Playbook Workspace ori" = X,
        codeunit "Playbook XML ori" = X,
        codeunit "Playbook XSLT ori" = X,
        codeunit "XSLT Check ori" = X,
        page "Playbook Stylesheet ori" = X,
        codeunit "Report Data Restriction ori" = X,
        codeunit "Purch Order Pdf Msg ori" = X,
        codeunit "Report Get Msg ori" = X,
        codeunit "Report List Msg ori" = X,
        codeunit "Report Msg Handler ori" = X,
        codeunit "Report Run Exec ori" = X,
        codeunit "Report Run Msg ori" = X,
        codeunit "Report SaveAs Msg ori" = X,
        codeunit "Sales Order Conf Pdf Msg ori" = X,
        codeunit "Sales Quote Pdf Msg ori" = X,
        codeunit "SE Msg Handler ori" = X,
        codeunit "Event Msg Handler ori" = X,
        codeunit "Event List Msg ori" = X,
        codeunit "Event Setup Get Msg ori" = X,
        codeunit "Event Setup Set Msg ori" = X,
        codeunit "Event Preview Msg ori" = X,
        codeunit "SE Register Msg ori" = X,
        codeunit "SE Restart Msg ori" = X,
        codeunit "SE Run Msg ori" = X,
        codeunit "SE Schedule Msg ori" = X,
        codeunit "Schedule Calc ori" = X,
        codeunit "Scheduler Events ori" = X,
        codeunit "Scheduler Handler ori" = X,
        codeunit "Scheduler Manual Evt ori" = X,
        codeunit "Scheduler Mgt ori" = X,
        codeunit "Scheduler Wizard Reg. ori" = X,
        codeunit "Secrets ori" = X,
        codeunit "Copy Enqueue Msg ori" = X,
        codeunit "Copy Msg Common ori" = X,
        codeunit "Copy Msg Handler ori" = X,
        codeunit "Copy Preview Msg ori" = X,
        codeunit "Copy Run Get Msg ori" = X,
        codeunit "Copy Run Msg ori" = X,
        codeunit "Status Get Msg ori" = X,
        codeunit "Status Msg Handler ori" = X,
        codeunit "Status Restart Msg ori" = X,
        codeunit "Status RestartIf Msg ori" = X,
        codeunit "Telegram Msg ori" = X,
        codeunit "Telegram Notif. ori" = X,
        codeunit "Telegram Send ori" = X,
        codeunit "WhoAmI Subscriber ori" = X,
        codeunit "Doc Send Contract ori" = X,
        codeunit "Doc Send Process ori" = X,
        codeunit "Doc Send Resolver ori" = X,
        codeunit "Order Conf Send Msg ori" = X,
        codeunit "Purch Order Send Msg ori" = X,
        codeunit "Sales Quote Send Msg ori" = X,
        page "Transform Cultures ori" = X,
        codeunit "Transform Format ori" = X,
        codeunit "Transform Date ori" = X,
        codeunit "Transform Text ori" = X,
        codeunit "Workspace Preview Msg ori" = X;
}
