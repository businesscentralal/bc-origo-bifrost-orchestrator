namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using System.Email;
using System.Environment.Configuration;
using System.Reflection;

/// <summary>Issue #529: taken out of the API rights of callers whose right LOGIN would otherwise give.</summary>
permissionset 96411 "Orch No User ori"
{
    Assignable = true;
    Caption = 'Orch No User ori', Locked = true;
    Permissions = tabledata "User Setup ori" = RIMD,
                  tabledata "Email Outbox" = RIMD,
                  tabledata "Tenant Report Layout" = RIMD;
}
