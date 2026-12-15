namespace Origo.Bifrost.Orchestrator;

using System.Threading;

/// <summary>
/// Job queue entry point of Copy Table Data. When "Record ID to Process" points to a table mapping, that mapping is
/// copied; otherwise every mapping not marked Manual Copy is copied (port of Tools for Power Users "Copy Table Job Queue").
/// </summary>
codeunit 10035591 "Copy Table Job Queue ori"
{
    Access = Public;
    TableNo = "Job Queue Entry";

    trigger OnRun()
    var
        CopyTableMapping: Record "Copy Table Mapping ori";
        Progress: Codeunit "Copy Table Progress Dialog ori";
        CopyTask: Codeunit "Copy Table Task ori";
        MappingCheck: Codeunit "Copy Mapping Check ori";
    begin
        TableMappingEvents.BeforeUsingTableMapping(Progress);
        TableMappingEvents.BeforeDataCopy();
        if Rec."Record ID to Process".TableNo() = Database::"Copy Table Mapping ori" then begin
            if not CopyTableMapping.Get(Rec."Record ID to Process") then
                Error('ORI-COPY-NotFound');
            MappingCheck.CheckExecutionOwner(CopyTableMapping.ID);
            if MappingCheck.IsRestrictedMapping(CopyTableMapping) then
                Error(ForegroundOnlyErr);
            // #285: Enqueue records the confirmed version; a changed or blocked header stops the job before any copy.
            if Rec."Parameter String".StartsWith(VersionTok) then begin
                if Format(CopyTableMapping.Version, 0, 9) <> CopyStr(Rec."Parameter String", StrLen(VersionTok) + 1) then
                    Error('ORI-COPY-VersionChanged');
                if CopyTableMapping.Blocked then
                    Error('ORI-COPY-Blocked');
            end;
            CopyTableMapping.CopyTableData(true);
        end else begin
            CopyTableMapping.SetRange(SystemModifiedBy, MappingCheck.GetCallerUserSecurityId());
            CopyTableMapping.SetRange("Manual Copy", false);
            if CopyTableMapping.FindSet() then
                repeat
                    if MappingCheck.IsRestrictedMapping(CopyTableMapping) then
                        Error(ForegroundOnlyErr);
                until CopyTableMapping.Next() = 0;
            CopyTask.StartDataTransfer();
        end;
        TableMappingEvents.AfterDataCopy();
    end;

    var
        TableMappingEvents: Codeunit "Copy Table Events ori";
        ForegroundOnlyErr: Label 'Copy Table runs only in setup mode, which background jobs do not have. Run it in the foreground with Orchestrator.CopyMapping.Run while setup mode is on.', Comment = 'is-IS=Copy Table keyrist aðeins í uppsetningarham, sem bakgrunnsverk hafa ekki. Keyrðu það í forgrunni með Orchestrator.CopyMapping.Run á meðan kveikt er á uppsetningarham.';
        VersionTok: Label 'ORI-VERSION=', Locked = true;
}
