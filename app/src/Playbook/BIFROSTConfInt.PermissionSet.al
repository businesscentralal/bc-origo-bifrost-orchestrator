namespace Origo.Bifrost.Orchestrator;

/// <summary>Indirect access to protected confirmation state through its policy codeunits.</summary>
permissionset 10035105 "BIFROST ConfInt ori"
{
    Assignable = false;
    Caption = 'Bifrost Confirmation Internal', Comment = 'is-IS=Bifröst innri staðfesting';
    Permissions = tabledata "Playbook Event ori" = r,
                  tabledata "Playbook Confirm File ori" = rimd,
                  tabledata "Playbook Wait ori" = rimd,
                  table "Playbook Confirm File ori" = X,
                  table "Playbook Wait ori" = X,
                  codeunit "Playbook Confirmation ori" = X,
                  codeunit "Playbook Run Retention ori" = X,
                  codeunit "Playbook Confirm Files ori" = X,
                  codeunit "Playbook Confirm Handler ori" = X,
                  codeunit "Playbook Confirm Verify ori" = X,
                  codeunit "Playbook Question ori" = X,
                  codeunit "Playbook Question Verify ori" = X,
                  codeunit "Playbook Edit Lines ori" = X,
                  codeunit "Playbook Edit Verify ori" = X,
                  codeunit "Playbook GetRun Msg ori" = X,
                  codeunit "Playbook UpdateRun Msg ori" = X,
                  codeunit "Playbook Resume Msg ori" = X,
                  page "Playbook Answer ori" = X,
                  page "Playbook Answer Choices ori" = X,
                  page "Playbook Confirm Details ori" = X,
                  page "Playbook Prepared Lines ori" = X,
                  page "Playbook Confirm Files ori" = X;
}
