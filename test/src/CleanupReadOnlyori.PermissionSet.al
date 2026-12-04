namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost.Orchestrator;
using System.TestLibraries.Utilities;

/// <summary>Supplies BC 29 table-object execute rights to the read-only viewer for the cleanup action test, without write grants.</summary>
permissionset 96483 "Cleanup ReadOnly ori"
{
    Assignable = true;
    Caption = 'Cleanup read-only test', Locked = true;
    Permissions = table "Playbook ori" = X,
                  table "Playbook Step ori" = X,
                  table "Playbook Condition ori" = X,
                  table "Playbook Transform ori" = X,
                  table "Playbook Instance ori" = X,
                  table "Playbook Step Log ori" = X,
                  codeunit "Library Assert" = X;
}
