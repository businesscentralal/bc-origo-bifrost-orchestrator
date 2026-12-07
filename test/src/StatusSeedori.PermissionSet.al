namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost.Orchestrator;
using System.Threading;

/// <summary>Issue #302: lets the permission tests seed and remove the Job Queue Entry and Scheduled Entry fixtures.</summary>
permissionset 96401 "Status Seed ori"
{
    Assignable = true;
    Caption = 'Status fixture seeding', Locked = true;
    Permissions = tabledata "Scheduled Entry ori" = RIMD,
                  tabledata "Scheduler Setup ori" = RIMD,
                  tabledata "Job Queue Entry" = RIMD;
}
