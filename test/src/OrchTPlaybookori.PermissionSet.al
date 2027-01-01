namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost.Orchestrator;

/// <summary>Issue #529: the rights on the one table the refused caller lacks.</summary>
permissionset 96417 "Orch T Playbook ori"
{
    Assignable = true;
    Caption = 'Orch T Playbook ori', Locked = true;
    Permissions = tabledata "Playbook ori" = RIMD;
}
