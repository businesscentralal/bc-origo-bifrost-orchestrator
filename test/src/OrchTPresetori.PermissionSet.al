namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost.Orchestrator;

/// <summary>Issue #529: the rights on the one table the refused caller lacks.</summary>
permissionset 96424 "Orch T Preset ori"
{
    Assignable = true;
    Caption = 'Orch T Preset ori', Locked = true;
    Permissions = tabledata "Report Request Preset ori" = RIMD;
}
