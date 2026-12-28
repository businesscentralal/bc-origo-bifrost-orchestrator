namespace Origo.Bifrost.Orchestrator.Test;

using Microsoft.Sales.Customer;

/// <summary>Issue #529: the rights on the one table the refused caller lacks.</summary>
permissionset 96422 "Orch T Customer ori"
{
    Assignable = true;
    Caption = 'Orch T Customer ori', Locked = true;
    Permissions = tabledata Customer = RIMD;
}
