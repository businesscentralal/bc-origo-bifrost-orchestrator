namespace Origo.Bifrost.Orchestrator.Test;

using System.Threading;

/// <summary>Issue #436: a user with the rights to post who may change background jobs but not add one.</summary>
permissionset 96477 "Orch JQMod Post ori"
{
    Assignable = true;
    Caption = 'Post and change background jobs', Locked = true;
    IncludedPermissionSets = "Orch NoJQ Post ori";
    Permissions = tabledata "Job Queue Entry" = RM;
}
