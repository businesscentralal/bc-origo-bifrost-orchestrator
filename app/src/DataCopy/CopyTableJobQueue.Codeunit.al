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
        EmptyId: Guid;
        EntryNo: Integer;
        Version: Integer;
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
            // #354 (ruling 7806172738 point 1): a Data Exchange job carries ORI-VERSION=<mapping Version>;ORI-ENTRY=<entry no>.
            // Version first, then the entry (exists, owned by the queuing user, same Def Code); a gone entry records a Failed run row.
            if MappingCheck.IsDataExch(CopyTableMapping) then begin
                ReadDataExchParameter(Parameters.Get(1), Version, EntryNo);
                if CopyTableMapping.Version <> Version then
                    Error('ORI-COPY-VersionChanged');
                if CopyTableMapping.Blocked then
                    Error('ORI-COPY-Blocked');
                Engine.SetDataExchEntry(EntryNo);
                Engine.SetJobQueueEntryId(Rec.ID);
                if not Engine.DataExchEntryAccessible(CopyTableMapping) then
                    Engine.FailQueuedDataExchEntry(CopyTableMapping);
                Engine.SetJobQueueEntryId(EmptyId);
            end else
                if Rec."Parameter String".StartsWith(VersionTok) then begin
                    if Format(CopyTableMapping.Version, 0, 9) <> CopyStr(Parameters.Get(1), StrLen(VersionTok) + 1) then
                        Error('ORI-COPY-VersionChanged');
                    if CopyTableMapping.Blocked then
                        Error('ORI-COPY-Blocked');
                end;
            if not MappingCheck.IsDataExch(CopyTableMapping) then
                Engine.SetDataExchEntry(0);
            Engine.SetAtomicOverride(false, false);
            foreach Parameter in Parameters do
                if Parameter.StartsWith('atomic=') then
                    Engine.SetAtomicOverride(true, CopyStr(Parameter, 8) = 'true');
            // #356: the run row records this entry, so CopyRun.Get(jobQueueEntryId) finds it.
            Engine.SetJobQueueEntryId(Rec.ID);
            CopyTableMapping.CopyTableData(true);
            Engine.SetJobQueueEntryId(EmptyId);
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

    /// <summary>#354: reads exactly ORI-VERSION=n;ORI-ENTRY=n (positive integers); anything else is ORI-COPY-NotFound.</summary>
    local procedure ReadDataExchParameter(Parameter: Text; var Version: Integer; var EntryNo: Integer)
    var
        Parts: List of [Text];
    begin
        Parts := Parameter.Split(';');
        if Parts.Count() <> 2 then
            Error('ORI-COPY-NotFound');
        if not Parts.Get(1).StartsWith(VersionTok) or not Parts.Get(2).StartsWith(EntryTok) then
            Error('ORI-COPY-NotFound');
        if not Evaluate(Version, CopyStr(Parts.Get(1), StrLen(VersionTok) + 1), 9) then
            Error('ORI-COPY-NotFound');
        if not Evaluate(EntryNo, CopyStr(Parts.Get(2), StrLen(EntryTok) + 1), 9) then
            Error('ORI-COPY-NotFound');
        if (Version < 1) or (EntryNo < 1) then
            Error('ORI-COPY-NotFound');
    end;

    var
        TableMappingEvents: Codeunit "Copy Table Events ori";
        VersionTok: Label 'ORI-VERSION=', Locked = true;
        EntryTok: Label 'ORI-ENTRY=', Locked = true;
}
