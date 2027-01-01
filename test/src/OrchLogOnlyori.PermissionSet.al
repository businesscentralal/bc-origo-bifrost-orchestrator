namespace Origo.Bifrost.Orchestrator.Test;

using Microsoft.Utilities;

/// <summary>Issue #630: what "Orch NoLog Sched ori" leaves out.</summary>
permissionset 96428 "Orch Log Only ori"
{
    Assignable = false;
    Permissions = tabledata "Activity Log" = RIMD;
}
