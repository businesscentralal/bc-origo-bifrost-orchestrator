namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost.Orchestrator;

/// <summary>Issue #529: the rights on the one table the refused EventSetup.Get caller lacks.</summary>
permissionset 96437 "Orch T EventDoc ori"
{
    Assignable = true;
    Caption = 'Orch T EventDoc ori', Locked = true;
    Permissions = tabledata "Playbook Event Doc ori" = R;
}
