namespace Origo.Bifrost.Orchestrator.Test;

using System.Environment.Configuration;
using System.Reflection;

/// <summary>Issue #529: the rights on the one table the refused caller lacks.</summary>
permissionset 96425 "Orch T Layout ori"
{
    Assignable = true;
    Caption = 'Orch T Layout ori', Locked = true;
    Permissions = tabledata "Tenant Report Layout" = RIMD;
}
