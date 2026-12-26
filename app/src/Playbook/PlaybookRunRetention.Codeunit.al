namespace Origo.Bifrost.Orchestrator;

using System.DataAdministration;

/// <summary>Retains confirmation waits even when their preparation predates the run-log retention period.</summary>
codeunit 10035122 "Playbook Run Retention ori" implements "Reten. Pol. Filtering"
{
    Access = Internal;
    Permissions = tabledata "Playbook Instance ori" = R;

    /// <summary>Delegates date selection, then excludes runs awaiting confirmation.</summary>
    procedure ApplyRetentionPolicyAllRecordFilters(RetentionPolicySetup: Record "Retention Policy Setup"; var FilterRecordRef: RecordRef; var RetenPolFilteringParam: Record "Reten. Pol. Filtering Param" temporary): Boolean
    var
        DefaultFiltering: Interface "Reten. Pol. Filtering";
    begin
        DefaultFiltering := Enum::"Reten. Pol. Filtering"::Default;
        if not DefaultFiltering.ApplyRetentionPolicyAllRecordFilters(RetentionPolicySetup, FilterRecordRef, RetenPolFilteringParam) then
            exit(false);
        ExcludeConfirmation(FilterRecordRef);
        exit(not FilterRecordRef.IsEmpty());
    end;

    /// <summary>Preserves configured subset marks and excludes runs awaiting confirmation.</summary>
    procedure ApplyRetentionPolicySubSetFilters(RetentionPolicySetup: Record "Retention Policy Setup"; var FilterRecordRef: RecordRef; var RetenPolFilteringParam: Record "Reten. Pol. Filtering Param" temporary): Boolean
    var
        DefaultFiltering: Interface "Reten. Pol. Filtering";
    begin
        DefaultFiltering := Enum::"Reten. Pol. Filtering"::Default;
        if not DefaultFiltering.ApplyRetentionPolicySubSetFilters(RetentionPolicySetup, FilterRecordRef, RetenPolFilteringParam) then
            exit(false);
        ExcludeConfirmation(FilterRecordRef);
        exit(not FilterRecordRef.IsEmpty());
    end;

    /// <summary>Probes read permission through this table-specific adapter.</summary>
    procedure HasReadPermission(TableId: Integer): Boolean
    var
        Instance: Record "Playbook Instance ori";
    begin
        exit((TableId = Database::"Playbook Instance ori") and Instance.ReadPermission());
    end;

    /// <summary>Counts only selected run records.</summary>
    procedure Count(RecordRef: RecordRef): Integer
    begin
        exit(RecordRef.Count());
    end;

    local procedure ExcludeConfirmation(var Ref: RecordRef)
    var
        Instance: Record "Playbook Instance ori";
        StatusField: FieldRef;
        PreviousGroup: Integer;
    begin
        PreviousGroup := Ref.FilterGroup();
        Ref.FilterGroup(2);
        StatusField := Ref.Field(Instance.FieldNo(Status));
        StatusField.SetFilter('<>%1', Instance.Status::"Waiting for Confirmation".AsInteger());
        Ref.FilterGroup(PreviousGroup);
    end;
}
