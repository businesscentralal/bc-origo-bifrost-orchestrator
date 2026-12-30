namespace Origo.Bifrost.Orchestrator.Test;

/// <summary>
/// What a test itself needs to run under lowered rights (#573): the assert library and the test codeunit. It grants no app object
/// and no table data, so a right that is missing in the role under test still fails the test, also when the test runs alone.
/// </summary>
permissionset 96433 "Orch T Assert ori"
{
    Assignable = true;
    Caption = 'Orchestrator test assert', Locked = true;
    Permissions = codeunit Assert = X,
                  codeunit "Enqueue Playbook Tests" = X;
}
