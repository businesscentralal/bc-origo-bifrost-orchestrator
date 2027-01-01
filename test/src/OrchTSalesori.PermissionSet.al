namespace Origo.Bifrost.Orchestrator.Test;

using Microsoft.Sales.Document;

/// <summary>Issue #529: the rights on the one table the refused caller lacks.</summary>
permissionset 96418 "Orch T Sales ori"
{
    Assignable = true;
    Caption = 'Orch T Sales ori', Locked = true;
    Permissions = tabledata "Sales Header" = RIMD;
}
