namespace Origo.Bifrost.Orchestrator.Test;

using System.Threading;

/// <summary>Issue #302: the base-application read right on Job Queue Entry that the Orchestrator role set documents as a separate prerequisite.</summary>
permissionset 96403 "Status JQ Read ori"
{
    Assignable = true;
    Caption = 'Status Job Queue read', Locked = true;
    Permissions = tabledata "Job Queue Entry" = R;
}
