namespace Origo.Bifrost.Orchestrator.Test;

using Microsoft.Finance.Dimension;
using Origo.Bifrost;

/// <summary>Issue #529: execute rights on every object and no table data, so that a refusal is never about a missing execute right.</summary>
permissionset 96410 "Orch Exec Only ori"
{
    Assignable = true;
    Caption = 'Orch Exec Only ori', Locked = true;
    Permissions = table * = X,
                  codeunit * = X,
                  page * = X,
                  report * = X,
                  tabledata "Message Argument ori" = RIMD,
                  tabledata Dimension = R,
                  tabledata "Dimension Translation" = R;
}
