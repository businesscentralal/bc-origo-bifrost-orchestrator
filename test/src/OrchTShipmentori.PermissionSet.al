namespace Origo.Bifrost.Orchestrator.Test;

using Microsoft.Sales.History;

/// <summary>Issue #529: the rights on the one table the refused caller lacks.</summary>
permissionset 96420 "Orch T Shipment ori"
{
    Assignable = true;
    Caption = 'Orch T Shipment ori', Locked = true;
    Permissions = tabledata "Sales Shipment Header" = RIMD;
}
