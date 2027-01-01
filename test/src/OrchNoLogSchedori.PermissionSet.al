namespace Origo.Bifrost.Orchestrator.Test;

using System.Security.AccessControl;

/// <summary>Issue #630: a user with the rights to queue background jobs who may not write the Activity Log.</summary>
permissionset 96401 "Orch NoLog Sched ori"
{
    Assignable = true;
    Caption = 'Schedule without activity log', Locked = true;
    IncludedPermissionSets = "D365 FULL ACCESS";
    ExcludedPermissionSets = "Orch Log Only ori";
}
