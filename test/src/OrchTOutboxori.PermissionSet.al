namespace Origo.Bifrost.Orchestrator.Test;

using System.Email;

/// <summary>Issue #529: the rights on the one table the refused caller lacks.</summary>
permissionset 96414 "Orch T Outbox ori"
{
    Assignable = true;
    Caption = 'Orch T Outbox ori', Locked = true;
    Permissions = tabledata "Email Outbox" = RIMD;
}
