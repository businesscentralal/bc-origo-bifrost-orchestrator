namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;
using System.Environment;
using System.Threading;

/// <summary>
/// Restricts Data.Records access to Report Request Preset ori and supplies dedicated
/// message-type companion hints for Orchestrator-owned restricted tables (#19 / core#20).
/// Job Queue Entry and Scheduled Task are write-restricted by Foundation; this app names
/// the Orchestrator.* types to use instead. Preset writes open for approved setup-mode sources;
/// preset reads, run state, logs and mapping system fields remain restricted.
/// </summary>
codeunit 10035590 "Report Data Restriction ori"
{
    Access = Internal;
    InherentPermissions = X;
    InherentEntitlements = X;
    SingleInstance = true;

    var
        MappingCheck: Codeunit "Copy Mapping Check ori";
        JobQueueEntryWriteHintTxt: Label 'Orchestrator.Entry.Register / Orchestrator.Entry.Schedule / Orchestrator.JobQueueEntry.Restart', Locked = true;
        ScheduledTaskWriteHintTxt: Label 'Orchestrator.Status.Restart', Locked = true;
        ReportPresetHintTxt: Label 'Orchestrator.Report.Get / Orchestrator.Report.Run / Orchestrator.Report.SaveAs', Locked = true;
        SetupScopeTxt: Label 'Orchestrator: Report Request Preset writes open in setup mode; reads stay closed. Ordinary copy mapping fields stay writable. Mapping Version, Version Pending and system fields, playbook run state and logs stay closed. Business Central permissions and explicit Field Access restrictions still apply.', Comment = 'is-IS=Stjórnandi: Skýrsluforsendur opnast fyrir skrif í uppsetningarham en lestur er áfram lokaður. Venjulegir reitir afritunarvarpana eru áfram skrifanlegir. Útgáfa, útgáfa í bið og kerfisreitir varpana, keyrslustaða keðja og annálar eru áfram lokuð. Heimildir Business Central og skráðar takmarkanir á aðgangi að reitum gilda áfram.';

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Bifrost Setup Mode ori", OnCollectSetupModeScope, '', false, false)]
    local procedure CollectSetupModeScope(var ScopeText: TextBuilder)
    begin
        ScopeText.AppendLine(SetupScopeTxt);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Message Argument ori", OnAfterIsTableReadRestrictedForDataRecords, '', false, false)]
    local procedure RestrictPresetTableRead(TableNo: Integer; var IsRestricted: Boolean)
    begin
        if (TableNo in [Database::"Report Request Preset ori", Database::"Playbook Wait ori", Database::"Playbook Confirm File ori"]) or MappingCheck.IsRunTable(TableNo) then
            IsRestricted := true;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Message Argument ori", OnAfterIsTableWriteRestrictedForDataRecords, '', false, false)]
    local procedure RestrictPresetTableWrite(TableNo: Integer; var IsRestricted: Boolean)
    var
        SetupMode: Codeunit "Bifrost Setup Mode ori";
    begin
        // Only preset writes open; preserve any restriction an earlier subscriber added.
        if (TableNo = Database::"Report Request Preset ori") and SetupMode.IsActive() then
            exit;
        if (TableNo in [Database::"Report Request Preset ori", Database::"Playbook Wait ori", Database::"Playbook Confirm File ori"]) or MappingCheck.IsRunTable(TableNo) then
            IsRestricted := true;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Message Argument ori", OnAfterIsFieldReadRestrictedForDataRecords, '', false, false)]
    local procedure RestrictRunContentFields(TableNo: Integer; FieldNo: Integer; var IsRestricted: Boolean)
    var
        StepLog: Record "Playbook Step Log ori";
        Instance: Record "Playbook Instance ori";
        LogAccess: Codeunit "Playbook Log Access ori";
    begin
        // #533: this check never sees the record, so the starter is refused here too and reads on the run card or with GetRun.
        case TableNo of
            Database::"Playbook Step Log ori":
                if not (FieldNo in [StepLog.FieldNo("Request Sent"), StepLog.FieldNo("Response Received"),
                    StepLog.FieldNo("Iterator Element"), StepLog.FieldNo("Workspace Snapshot")])
                then
                    exit;
            Database::"Playbook Instance ori":
                if FieldNo <> Instance.FieldNo(Context) then
                    exit;
            else
                exit;
        end;
        if not LogAccess.CanReadAll() then
            IsRestricted := true;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Message Argument ori", OnGetDedicatedMessageTypeHintForRead, '', false, false)]
    local procedure HintPresetTableRead(TableNo: Integer; var Hint: Text)
    begin
        if TableNo = Database::"Report Request Preset ori" then
            Hint := ReportPresetHintTxt;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Message Argument ori", OnGetDedicatedMessageTypeHintForWrite, '', false, false)]
    local procedure HintOwnedTablesWrite(TableNo: Integer; var Hint: Text)
    begin
        case TableNo of
            Database::"Job Queue Entry":
                Hint := JobQueueEntryWriteHintTxt;
            Database::"Scheduled Task":
                Hint := ScheduledTaskWriteHintTxt;
            Database::"Report Request Preset ori":
                Hint := ReportPresetHintTxt;
        end;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Message Argument ori", OnGetDedicatedMessageTypeHintForField, '', false, false)]
    local procedure HintOwnedTablesField(TableNo: Integer; FieldNo: Integer; var Hint: Text)
    begin
        // Field-level blocks fall back to table write hint when blank; supply the same
        // dedicated types so a future field restriction on these tables stays consistent.
        if FieldNo < 0 then
            exit;
        case TableNo of
            Database::"Job Queue Entry":
                Hint := JobQueueEntryWriteHintTxt;
            Database::"Scheduled Task":
                Hint := ScheduledTaskWriteHintTxt;
            Database::"Report Request Preset ori":
                Hint := ReportPresetHintTxt;
        end;
    end;
    [EventSubscriber(ObjectType::Table, Database::"Message Argument ori", OnAfterIsFieldWriteRestrictedForDataRecords, '', false, false)]
    local procedure RestrictMappingSystemFields(TableNo: Integer; FieldNo: Integer; Force: Boolean; var IsRestricted: Boolean)
    begin
        // Runtime ownership is immutable through generic record tools, including Force/SUPER.
        if (TableNo = Database::"Playbook Instance ori") and (FieldNo = 50) then
            IsRestricted := true;
        if TableNo in [Database::"Copy Table Mapping ori", Database::"Copy Field Rule ori",
            Database::"Copy Value Map ori", Database::"Copy Value Map Entry ori",
            Database::"Copy Mapping Route ori", Database::"Copy Mapping Route Target ori", Database::"Copy Mapping Route Cond ori"]
        then
            if (FieldNo >= 2000000000) or
               ((TableNo = Database::"Copy Table Mapping ori") and (FieldNo = 22)) or
               ((TableNo = Database::"Copy Value Map ori") and (FieldNo = 5))
            then
                IsRestricted := true;
    end;
}
