namespace Origo.Bifrost.Orchestrator;

/// <summary>
/// The one rule on who reads the stored content of a playbook run (#533): the user who started the run
/// (Initiated By), and holders of "BIFROST PlaybLog ori" for every run. The check is made when the content is read,
/// so runs logged before the rule existed are covered too.
/// </summary>
codeunit 10035124 "Playbook Log Access ori"
{
    Access = Internal;
    InherentPermissions = X;
    InherentEntitlements = X;

    var
        RestrictedTxt: Label 'This content is shown only to the user who started the run and to users with the permission set BIFROST PlaybLog ori.', Comment = 'is-IS=Þetta innihald er aðeins sýnt þeim sem keyrði keðjuna og notendum með heimildasafnið BIFROST PlaybLog ori.';

    /// <summary>Whether the current user may read the content of every run.</summary>
    internal procedure CanReadAll(): Boolean
    var
        ReadRight: Record "Playbook Log Read Right ori";
    begin
        exit(ReadRight.ReadPermission());
    end;

    /// <summary>Whether the current user may read the content of one run.</summary>
    [InherentPermissions(PermissionObjectType::TableData, Database::"Playbook Instance ori", 'R')]
    internal procedure CanRead(InstanceId: Guid): Boolean
    var
        Instance: Record "Playbook Instance ori";
    begin
        if CanReadAll() then
            exit(true);
        Instance.SetLoadFields("Initiated By");
        if not Instance.Get(InstanceId) then
            exit(false);
        exit(Instance."Initiated By" = UserSecurityId());
    end;

    /// <summary>The line shown in place of content the current user may not read.</summary>
    internal procedure RestrictedText(): Text
    begin
        exit(RestrictedTxt);
    end;
}
