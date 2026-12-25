namespace Origo.Bifrost.Orchestrator.Test;

using System.Security.AccessControl;

/// <summary>Issue #436: a user with the rights to post who may not queue background jobs.</summary>
permissionset 96450 "Orch NoJQ Post ori"
{
    Assignable = true;
    Caption = 'Post without background jobs', Locked = true;
    IncludedPermissionSets = "D365 FULL ACCESS";
    ExcludedPermissionSets = "Orch JQ Only ori";
}
