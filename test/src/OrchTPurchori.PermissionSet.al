namespace Origo.Bifrost.Orchestrator.Test;

using Microsoft.Purchases.Document;

/// <summary>Issue #529: the rights on the one table the refused caller lacks.</summary>
permissionset 96419 "Orch T Purch ori"
{
    Assignable = true;
    Caption = 'Orch T Purch ori', Locked = true;
    Permissions = tabledata "Purchase Header" = RIMD;
}
