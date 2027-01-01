namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost.Orchestrator;

/// <summary>Issue #529: the rights on the one table the refused caller lacks.</summary>
permissionset 96416 "Orch T Sched ori"
{
    Assignable = true;
    Caption = 'Orch T Sched ori', Locked = true;
    Permissions = tabledata "Scheduled Entry ori" = RIMD;
}
