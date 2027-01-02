namespace Origo.Bifrost.Orchestrator.Test;

using Microsoft.Foundation.Address;
using Microsoft.Foundation.Company;

/// <summary>Issue #552: an indirect right to Test Run Marker, and the two setup tables a report with a layout reads first.</summary>
permissionset 96429 "Orch T MarkInd ori"
{
    Assignable = true;
    Caption = 'Orch T MarkInd ori', Locked = true;
    Permissions = tabledata "Test Run Marker" = r,
                  tabledata "Company Information" = R,
                  tabledata "Country/Region" = R;
}
