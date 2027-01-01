namespace Origo.Bifrost.Orchestrator.Test;

using System.Environment.Configuration;

/// <summary>Supplies the standard platform read for the restricted Telegram setup-refusal caller.</summary>
permissionset 96435 "Orch T AppSet ori"
{
    Assignable = true;
    Caption = 'Orchestrator test app setting', Locked = true;
    Permissions = tabledata "NAV App Setting" = R;
}
