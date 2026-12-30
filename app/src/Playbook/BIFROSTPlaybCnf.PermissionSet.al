namespace Origo.Bifrost.Orchestrator;

/// <summary>
/// Confirms or rejects another user's prepared run on the BC run pages. It grants what is needed to continue a run,
/// but no rights to the data the steps use: the rest of the run uses the rights of the user who confirms.
/// </summary>
permissionset 10035107 "BIFROST PlaybCnf ori"
{
    Assignable = true;
    Caption = 'Bifrost Confirm Prepared Runs', Comment = 'is-IS=Bifröst staðfesta tilbúnar keyrslur';
    IncludedPermissionSets = "BIFROST PlaybVw ori";
    Permissions = tabledata "Playbook Confirm Right ori" = R,
                  table "Playbook Confirm Right ori" = X,
                  tabledata "Playbook Instance ori" = rm,
                  tabledata "Playbook Step Log ori" = rimd,
                  tabledata "Playbook ori" = rm,
                  codeunit "Playbook Header Stamp ori" = X,
                  codeunit "Playbook Runner ori" = X,
                  codeunit "Playbook Run Scope ori" = X,
                  codeunit "Playbook Wait Mgt ori" = X,
                  codeunit "Playbook Wait Job ori" = X,
                  codeunit "Playbook Retry Verify ori" = X,
                  codeunit "Playbook Step Executor ori" = X,
                  codeunit "Playbook Response Scrub ori" = X,
                  codeunit "Msg Executor ori" = X,
                  codeunit "Playbook Effect Guard ori" = X,
                  codeunit "Playbook Log Mgt ori" = X,
                  codeunit "Playbook Transform Exec ori" = X,
                  codeunit "Playbook Integrity ori" = X,
                  codeunit "Playbook Integrity Events ori" = X,
                  codeunit "Table Data Restriction ori" = X;
}
