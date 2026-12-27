namespace Origo.Bifrost.Orchestrator.Test;

using Microsoft.Sales.Customer;

/// <summary>Issue #512: what a caller without any Orchestrator permission set needs to read a customer. Grants no Orchestrator app object.</summary>
permissionset 96409 "Guard Caller ori"
{
    Assignable = true;
    Caption = 'Guard test caller', Locked = true;
    Permissions = codeunit "Orch Dispatch Helper ori" = X,
                  codeunit "Data Records Hint Tests" = X,
                  table Customer = X,
                  tabledata Customer = R;
}
