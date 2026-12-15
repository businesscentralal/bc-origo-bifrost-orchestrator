namespace Origo.Bifrost.Orchestrator;

using System.Environment;

/// <summary>
/// Runs Copy Table Data for one mapping, or for every mapping not marked Manual Copy, parents before children
/// (port of Tools for Power Users "Copy Table Task").
/// </summary>
codeunit 10035578 "Copy Table Task ori"
{
    Access = Public;

    var
        MappingCheck: Codeunit "Copy Mapping Check ori";

    trigger OnRun()
    begin
        StartDataTransfer();
    end;

    /// <summary>Copies the data of one table mapping with its copy method.</summary>
    /// <param name="CopyTableMapping">The table mapping to copy.</param>
    /// <param name="Progress">The progress dialog of the run.</param>
    /// <param name="UpdateCopyCount">True to count every copied record.</param>
    procedure CopyTableData(var CopyTableMapping: Record "Copy Table Mapping ori"; var Progress: Codeunit "Copy Table Progress Dialog ori"; UpdateCopyCount: Boolean)
    var
        IsHandled: Boolean;
        CopyTableDataInterface: Interface "Copy Table Data Transfer ori";
    begin
        MappingCheck.CheckExecutionOwner(CopyTableMapping.ID);
        MappingCheck.CheckCopyContext(CopyTableMapping, IsBackgroundSession());
        OnBeforeCopyTableData(CopyTableMapping, Progress, IsHandled);
        if IsHandled then
            exit;

        CopyTableDataInterface := CopyTableMapping."Copy Method";
        CopyTableDataInterface.TransferTableData(CopyTableMapping, Progress, UpdateCopyCount);
        OnAfterCopyTableData(CopyTableDataInterface, CopyTableMapping, Progress);
    end;

    /// <summary>Checks ownership before confirmation and keeps the headless path free of dialogs.</summary>
    procedure ConfirmAndCopy(var Mapping: Record "Copy Table Mapping ori"; var Progress: Codeunit "Copy Table Progress Dialog ori"; HideDialog: Boolean; Confirmation: Text)
    begin
        MappingCheck.CheckExecutionOwner(Mapping.ID);
        MappingCheck.CheckCopyContext(Mapping, IsBackgroundSession());
        if not HideDialog then begin
            Mapping.CalcFields("Source Table Caption", "Destination Table Caption");
            if not Confirm(Confirmation, false, Mapping."Source Table Caption", Mapping."Destination Table Caption") then
                exit;
            Progress.OpenCopyCountMax(Mapping."Source Table Caption", Mapping.GetTableNoOfEntries());
        end;
        CopyTableData(Mapping, Progress, not HideDialog);
    end;

    /// <summary>Copies every table mapping not marked Manual Copy, parents before children.</summary>
    procedure StartDataTransfer()
    var
        CopyTableMapping: Record "Copy Table Mapping ori";
        Progress: Codeunit "Copy Table Progress Dialog ori";
        IsHandled: Boolean;
        RestrictedRun: Boolean;
        TableDataTok: Label 'Table Data', Comment = 'is-IS=Töflugögn';
    begin
        OnBeforeStartDataTransfer(IsHandled);
        if IsHandled then
            exit;

        CopyTableMapping.SetRange(SystemModifiedBy, MappingCheck.GetCallerUserSecurityId());
        CopyTableMapping.SetRange("Manual Copy", false);
        RestrictedRun := IsRestrictedSelection(CopyTableMapping);
        CheckMappingsContext(CopyTableMapping);
        Progress.OpenCopyCountMax(TableDataTok, CopyTableMapping.Count());
        CopyChildTables(0, Progress, RestrictedRun);
        OnAfterStartDataTransfer();
    end;

    /// <summary>Checks the entire selected set before any one mapping can read or commit business rows.</summary>
    procedure CheckMappingsContext(var Mappings: Record "Copy Table Mapping ori")
    begin
        if Mappings.FindSet() then
            repeat
                MappingCheck.CheckExecutionOwner(Mappings.ID);
                MappingCheck.CheckCopyContext(Mappings, IsBackgroundSession());
            until Mappings.Next() = 0;
    end;

    /// <summary>Classifies the entire selection before a run; errors propagate before any mapping writes.</summary>
    procedure IsRestrictedSelection(var Mappings: Record "Copy Table Mapping ori") Restricted: Boolean
    begin
        if Mappings.FindSet() then
            repeat
                MappingCheck.CheckExecutionOwner(Mappings.ID);
                if MappingCheck.IsRestrictedMapping(Mappings) then
                    Restricted := true;
            until Mappings.Next() = 0;
    end;

    /// <summary>Preserves the most restrictive context and rechecks the current mapping at a boundary.</summary>
    procedure CheckRunBoundary(Mapping: Record "Copy Table Mapping ori"; RestrictedRun: Boolean)
    begin
        if RestrictedRun then
            MappingCheck.CheckRestrictedRunContext(IsBackgroundSession());
        MappingCheck.CheckCopyContext(Mapping, IsBackgroundSession());
    end;

    local procedure IsBackgroundSession(): Boolean
    var
        CurrentSession: Record "Active Session";
    begin
        if CurrentSession.Get(ServiceInstanceId(), SessionId()) then
            exit(CurrentSession."Client Type" in [CurrentSession."Client Type"::Background, CurrentSession."Client Type"::NAS]);
        exit(false);
    end;

    local procedure CopyChildTables(ParentSourceTableID: Integer; var Progress: Codeunit "Copy Table Progress Dialog ori"; RestrictedRun: Boolean)
    var
        CopyTableMapping: Record "Copy Table Mapping ori";
    begin
        CopyTableMapping.SetCurrentKey("Parent Source Table ID", "Has Children", "Destination Table ID");
        CopyTableMapping.SetRange(SystemModifiedBy, MappingCheck.GetCallerUserSecurityId());
        CopyTableMapping.SetRange("Manual Copy", false);
        CopyTableMapping.SetRange("Parent Source Table ID", ParentSourceTableID);
        CopyTableMapping.SetAutoCalcFields("Source Table Caption");
        if CopyTableMapping.FindSet() then
            repeat
                CheckRunBoundary(CopyTableMapping, RestrictedRun);
                Progress.UpdateType(CopyTableMapping."Source Table Caption");
                CopyTableData(CopyTableMapping, Progress, false);
                Progress.UpdateCopyCount();
                Commit();
            until CopyTableMapping.Next() = 0;

        if CopyTableMapping.FindSet() then
            repeat
                CopyChildTables(CopyTableMapping."Source Table ID", Progress, RestrictedRun);
            until CopyTableMapping.Next() = 0;
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterCopyTableData(CopyTableDataInterface: Interface "Copy Table Data Transfer ori"; var CopyTableMapping: Record "Copy Table Mapping ori"; var Progress: Codeunit "Copy Table Progress Dialog ori")
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterStartDataTransfer()
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeCopyTableData(var CopyTableMapping: Record "Copy Table Mapping ori"; var Progress: Codeunit "Copy Table Progress Dialog ori"; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeStartDataTransfer(var IsHandled: Boolean)
    begin
    end;
}
