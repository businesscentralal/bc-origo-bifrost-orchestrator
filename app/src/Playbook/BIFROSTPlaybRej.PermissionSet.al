namespace Origo.Bifrost.Orchestrator;

/// <summary>Allows rejection for another starter on the BC run log; never permits confirmation for others.</summary>
permissionset 10035106 "BIFROST PlaybRej ori"
{
    Assignable = true;
    Caption = 'Bifrost Reject Prepared Runs', Comment = 'is-IS=Bifröst hafna tilbúnum keyrslum';
    IncludedPermissionSets = "BIFROST PlaybVw ori";
    Permissions = tabledata "Playbook Reject Right ori" = R,
                  tabledata "Playbook Instance ori" = rm,
                  tabledata "Playbook ori" = rm,
                  codeunit "Playbook Header Stamp ori" = X,
                  table "Playbook Reject Right ori" = X;
}
