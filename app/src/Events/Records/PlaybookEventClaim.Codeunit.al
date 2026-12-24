namespace Origo.Bifrost.Orchestrator;

/// <summary>Takes a waiting run for the job: no later change can be merged into a request that is about to be read.</summary>
codeunit 10035517 "Playbook Event Claim ori"
{
    Access = Internal;
    TableNo = "JQ Parameter ori";
    InherentPermissions = X;
    InherentEntitlements = X;
    Permissions = tabledata "JQ Parameter ori" = rm;

    trigger OnRun()
    begin
        Claim(Rec);
    end;

    [InherentPermissions(PermissionObjectType::TableData, Database::"JQ Parameter ori", 'rm')]
    local procedure Claim(var JQParameter: Record "JQ Parameter ori")
    begin
        JQParameter.ReadIsolation(IsolationLevel::UpdLock);
        JQParameter.Get(JQParameter.ID);
        if JQParameter."Event Group" = '' then
            exit;
        JQParameter."Event Group" := '';
        Clear(JQParameter."Event Data");
        JQParameter.Modify(false);
    end;
}
