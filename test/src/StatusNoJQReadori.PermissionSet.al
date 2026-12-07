namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost.Orchestrator;

/// <summary>Issue #302: Status.Get without read access to Job Queue Entry (AC21).</summary>
permissionset 96400 "Status NoJQ Read ori"
{
    Assignable = true;
    Caption = 'Status without Job Queue read', Locked = true;
    Permissions = codeunit "Status Msg Handler ori" = X,
                  codeunit "Status Get Msg ori" = X,
                  tabledata "Scheduler Setup ori" = R,
                  tabledata "Scheduled Entry ori" = R;
}
