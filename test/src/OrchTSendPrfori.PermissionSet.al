namespace Origo.Bifrost.Orchestrator.Test;

using Microsoft.Foundation.Reporting;

/// <summary>Reads document sending profiles and nothing else (#573).</summary>
permissionset 96432 "Orch T SendPrf ori"
{
    Assignable = true;
    Caption = 'Orch Test Sending Profile Read', Locked = true;

    Permissions = tabledata "Document Sending Profile" = R;
}
