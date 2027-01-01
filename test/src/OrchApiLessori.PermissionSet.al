namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using System.Environment.Configuration;

/// <summary>Issue #529: the API rights without Bifrost User Setup, Email Outbox and Tenant Report Layout.</summary>
permissionset 96412 "Orch Api Less ori"
{
    Assignable = true;
    Caption = 'Orch Api Less ori', Locked = true;
    IncludedPermissionSets = "BIFROST API ori";
    ExcludedPermissionSets = "Orch No User ori";
    Permissions = tabledata "NAV App Setting" = R;
}
