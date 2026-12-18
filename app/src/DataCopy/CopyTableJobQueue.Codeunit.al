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
        Engine: Codeunit "Internal Copy Table ori";
        Parameters: List of [Text];
        Parameter: Text;
        EntryNo: Integer;
    begin
        TableMappingEvents.BeforeUsingTableMapping(Progress);
        TableMappingEvents.BeforeDataCopy();
        if Rec."Record ID to Process".TableNo() = Database::"Copy Table Mapping ori" then begin
            if not CopyTableMapping.Get(Rec."Record ID to Process") then
                Error('ORI-COPY-NotFound');
            MappingCheck.CheckExecutionOwner(CopyTableMapping.ID);
            if MappingCheck.IsRestrictedMapping(CopyTableMapping) then
                MappingCheck.CheckRestrictedRunContext(true);
            // #285: Enqueue records the confirmed version; a changed or blocked header stops the job before any copy.
            Parameters := Rec."Parameter String".Split('|');
            if Rec."Parameter String".StartsWith(VersionTok) then begin
                if Format(CopyTableMapping.Version, 0, 9) <> CopyStr(Parameters.Get(1), StrLen(VersionTok) + 1) then
                    Error('ORI-COPY-VersionChanged');
                if CopyTableMapping.Blocked then
                    Error('ORI-COPY-Blocked');
            end;
            Engine.SetAtomicOverride(false, false);
            Engine.SetDataExchEntry(0);
            foreach Parameter in Parameters do begin
                if Parameter.StartsWith('atomic=') then
                    Engine.SetAtomicOverride(true, CopyStr(Parameter, 8) = 'true');
                if Parameter.StartsWith('entry=') then begin
                    if not Evaluate(EntryNo, CopyStr(Parameter, 7), 9) then
                        Error('ORI-COPY-NotFound');
                    Engine.SetDataExchEntry(EntryNo);
                end;
            end;
            CopyTableMapping.CopyTableData(true);
            Engine.SetAtomicOverride(false, false);
            Engine.SetDataExchEntry(0);
        end else begin
            CopyTableMapping.SetRange(SystemModifiedBy, MappingCheck.GetCallerUserSecurityId());
            CopyTableMapping.SetRange("Manual Copy", false);
            if CopyTask.IsRestrictedSelection(CopyTableMapping) then
                MappingCheck.CheckRestrictedRunContext(true);
            CopyTask.StartDataTransfer();
        end;
        TableMappingEvents.AfterDataCopy();
    end;

    var
        TableMappingEvents: Codeunit "Copy Table Events ori";
        VersionTok: Label 'ORI-VERSION=', Locked = true;
}
