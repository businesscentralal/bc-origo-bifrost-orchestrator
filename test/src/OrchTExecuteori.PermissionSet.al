namespace Origo.Bifrost.Orchestrator.Test;

/// <summary>
/// Execute on objects only, no table data: a signed-in user gets this from the standard D365 sets, and a test
/// permission mock does not. Added to the lowered roles of the #533 tests so the role under test decides what is read.
/// </summary>
permissionset 96430 "Orch T Execute ori"
{
    Assignable = true;
    Caption = 'Orchestrator test execute', Locked = true;
    Permissions = table * = X,
                  page * = X,
                  codeunit * = X;
}
