namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using System.TestLibraries.Utilities;

/// <summary>
/// Issue #391: lets the permission tests dispatch the document PDF message types while the caller has no read
/// permission on Sales Header or Purchase Header. It grants only test-harness objects, never the document tables.
/// </summary>
permissionset 96407 "PDF Denied Probe ori"
{
    Assignable = true;
    Caption = 'PDF denied probe test', Locked = true;
    Permissions = codeunit "Library Assert" = X,
                  codeunit "Orch Dispatch Helper ori" = X,
                  codeunit "Sales Order Conf Pdf Tests ori" = X,
                  codeunit "Purch Order Pdf Tests ori" = X,
                  table "Message Argument ori" = X,
                  tabledata "Message Argument ori" = RIMD;
}
