namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;

/// <summary>Issue #529: the rights on the one table the refused caller lacks.</summary>
permissionset 96426 "Orch T UserSet ori"
{
    Assignable = true;
    Caption = 'Orch T UserSet ori', Locked = true;
    Permissions = tabledata "User Setup ori" = RIMD;
}
