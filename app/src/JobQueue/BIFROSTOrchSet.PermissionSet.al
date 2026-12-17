namespace Origo.Bifrost.Orchestrator;

/// <summary>
/// Setup role for Bifrost Orchestrator: full access to the scheduler setup
/// and the recurring templates, plus the pages and codeunits needed to run
/// the setup wizard and register secrets. Assign it together with a Bifröst Foundation
/// permission set; playbook authoring is granted separately by
/// <c>BIFROST PlaybAdm ori</c>.
/// </summary>
permissionset 10035536 "BIFROST OrchSet ori"
{
    Assignable = true;
    Caption = 'Bifrost Orchestrator Setup', MaxLength = 30, Comment = 'is-IS=Uppsetning Bifröst stjórnanda';

    Permissions =
        codeunit "Orchestrator App Status ori" = X,
        tabledata "Scheduled Entry ori" = RIMD,
        tabledata "Scheduler Setup ori" = RIMD,
        tabledata "Recurring Template ori" = RIMD,
        tabledata "JQ Parameter ori" = RIMD,
        page "Scheduler Setup ori" = X,
        page "Scheduler Setup Wizard ori" = X,
        // AL0432: Obsolete Pending API page (#331, removal #332); the grant stays only for external callers of scheduledEntries until #332 removes the page (no in-app path calls it since #350).
#pragma warning disable AL0432
        page "Scheduler Status ori" = X,
#pragma warning restore AL0432
        // AL0432: Obsolete Pending retired table (#350, removal #332); read-only source of the two retired pages below.
#pragma warning disable AL0432
        tabledata "Client Credentials ori" = R,
#pragma warning restore AL0432
        // AL0432: Obsolete Pending retired page (#350, removal #332); granted until the Removed step so the permission coverage check passes.
#pragma warning disable AL0432
        page "Credentials Card ori" = X,
#pragma warning restore AL0432
        // AL0432: Obsolete Pending retired page (#350, removal #332); granted until the Removed step so the permission coverage check passes.
#pragma warning disable AL0432
        page "Credentials List ori" = X,
#pragma warning restore AL0432
        page "Recurring Templates ori" = X,
        page "Recurring Template ori" = X,
        page "Scheduled Entry Card ori" = X,
        page "Sched. Entry Subform ori" = X,
        codeunit "Secrets ori" = X,
        codeunit "Scheduler Wizard Reg. ori" = X,
        codeunit "Scheduler Mgt ori" = X,
        codeunit "Scheduler Handler ori" = X,
        codeunit "Scheduler Events ori" = X,
        codeunit "Scheduler Manual Evt ori" = X,
        codeunit "Schedule Calc ori" = X,
        codeunit "Email Send ori" = X,
        codeunit "Email Restart Send ori" = X,
        codeunit "Email Notification ori" = X,
        codeunit "None Notification ori" = X,
        codeunit "Telegram Send ori" = X,
        codeunit "Telegram Notif. ori" = X;
}
