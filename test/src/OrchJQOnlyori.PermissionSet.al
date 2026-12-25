namespace Origo.Bifrost.Orchestrator.Test;

using System.Threading;

/// <summary>Issue #436: what "Orch NoJQ Post ori" leaves out.</summary>
permissionset 96449 "Orch JQ Only ori"
{
    Assignable = false;
    Permissions = tabledata "Job Queue Entry" = RIMD;
}
