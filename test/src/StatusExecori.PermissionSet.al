namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;

/// <summary>Issue #302: lets the permission tests run the dispatch helper without granting any Job Queue Entry access.</summary>
permissionset 96402 "Status Exec ori"
{
    Assignable = true;
    Caption = 'Status dispatch helper', Locked = true;
    Permissions = codeunit "Orch Dispatch Helper ori" = X,
                  table "Message Argument ori" = X,
                  tabledata "Message Argument ori" = RIMD;
}
