namespace Origo.Bifrost.Orchestrator;

/// <summary>Allows sending an e-mail draft that another user created (Orchestrator.Email.Send). No other set includes it.</summary>
permissionset 10035109 "BIFROST EmailSnd ori"
{
    Assignable = true;
    Caption = 'Bifrost Send Others'' Drafts', Comment = 'is-IS=Bifröst senda drög annarra';
    Permissions = codeunit "Email Send Msg ori" = X;
}
