namespace Origo.Bifrost.Orchestrator.Test;

/// <summary>Issue #529: the rights on the one table the refused caller lacks.</summary>
permissionset 96421 "Orch T Marker ori"
{
    Assignable = true;
    Caption = 'Orch T Marker ori', Locked = true;
    Permissions = tabledata "Test Run Marker" = RIMD;
}
