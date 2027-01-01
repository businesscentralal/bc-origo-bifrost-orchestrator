namespace Origo.Bifrost.Orchestrator.Test;

using System.Threading;

/// <summary>Issue #529: the rights on the one table the refused caller lacks.</summary>
permissionset 96415 "Orch T JQ ori"
{
    Assignable = true;
    Caption = 'Orch T JQ ori', Locked = true;
    Permissions = tabledata "Job Queue Entry" = RIMD;
}
