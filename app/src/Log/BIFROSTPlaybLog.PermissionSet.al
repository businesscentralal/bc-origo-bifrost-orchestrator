namespace Origo.Bifrost.Orchestrator;

/// <summary>
/// Lets a user read the stored content of every playbook run: the request, answer, iterated element and workspace
/// snapshot of each step, and the start request of the run (#533). Without it only the user who started a run reads
/// its content. No other permission set includes this one.
///
/// The rule covers the Bifrost ways in (run card, downloads, message types and record tools). The content stays in
/// "Playbook Step Log ori" and "Playbook Instance ori", so code of another installed app that runs as a viewer can
/// still read those tables.
/// </summary>
permissionset 10035108 "BIFROST PlaybLog ori"
{
    Assignable = true;
    Caption = 'Bifrost Read All Run Content', Comment = 'is-IS=Bifröst lesa innihald allra keyrslna';
    IncludedPermissionSets = "BIFROST PlaybVw ori";
    Permissions = tabledata "Playbook Log Read Right ori" = R,
                  table "Playbook Log Read Right ori" = X;
}
