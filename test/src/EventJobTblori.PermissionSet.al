namespace Origo.Bifrost.Orchestrator.Test;

using System.Automation;
using System.Threading;
using System.Utilities;

/// <summary>Issue #434: every table right of the job queue, but no execute right on codeunit Job Queue - Enqueue.</summary>
permissionset 96476 "Event Job Tbl ori"
{
    Assignable = true;
    Caption = 'Event job table rights', Locked = true;
    Permissions = table "Job Queue Entry" = X,
                  tabledata "Job Queue Entry" = RIMD,
                  tabledata "Job Queue Log Entry" = RIMD,
                  tabledata "Error Message" = RIMD,
                  tabledata "Error Message Register" = RIMD,
                  tabledata Workflow = R,
                  tabledata "Workflow Step" = R,
                  tabledata "Workflow Event" = R;
}
