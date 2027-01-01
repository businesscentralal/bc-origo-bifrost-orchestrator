namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost.Orchestrator;

/// <summary>Issue #529: the rights on the one table the refused caller lacks.</summary>
permissionset 96413 "Orch T CopyRun ori"
{
    Assignable = true;
    Caption = 'Orch T CopyRun ori', Locked = true;
    Permissions = tabledata Origo.Bifrost.Orchestrator."Copy Table Run ori" = RIMD;
}
