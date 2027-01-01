namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost.Orchestrator;

/// <summary>Issue #529: the rights on the one table the refused caller lacks.</summary>
permissionset 96427 "Orch T SchSetup ori"
{
    Assignable = true;
    Caption = 'Orch T SchSetup ori', Locked = true;
    Permissions = tabledata "Scheduler Setup ori" = RIMD;
}
