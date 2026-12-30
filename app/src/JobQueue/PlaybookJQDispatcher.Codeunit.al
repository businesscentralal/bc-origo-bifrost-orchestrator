/// <summary>
/// Job Queue entry point for playbook execution. When the Job Queue fires, this
/// codeunit reads the playbook record from the Job Queue Entry's Record ID to Process,
/// then delegates to the Bifrost Playbook Runner, which stamps the last-run fields on the
/// playbook header (instance, status, time) for every run type.
///
/// Also subscribes to the Bifrost Orchestrator registration event to automatically
/// create orchestrator entries for enabled playbooks.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

using System.Threading;
using System.Utilities;

codeunit 10035548 "Playbook JQ Dispatcher ori"
{
    TableNo = "Job Queue Entry";
    Permissions = tabledata "Playbook ori" = RM,
                  tabledata "Playbook Instance ori" = R,
                  tabledata "JQ Parameter ori" = RD;

    trigger OnRun()
    var
        Playbook: Record "Playbook ori";
        JQParameter: Record "JQ Parameter ori";
        Runner: Codeunit "Playbook Runner ori";
        EventChain: Codeunit "Playbook Event Chain ori";
        WaitMgt: Codeunit "Playbook Wait Mgt ori";
        InitialRequestText: Text;
        PreviousLanguageId: Integer;
        RunErrorText: Text;
        RunSucceeded: Boolean;
    begin
        Playbook.Get(GetPlaybookCodeFromJobQueueEntry(Rec));

        PreviousLanguageId := GlobalLanguage();
        if JQParameter.Get(Rec.ID) then begin
            InitialRequestText := JQParameter.GetRequestData();
            if JQParameter."Language ID" <> 0 then
                GlobalLanguage(JQParameter."Language ID");
            if JQParameter."Request Filled In" then
                Runner.SetRequestFilledIn();
            EventChain.AddChain(JQParameter."Event Chain");
        end;
        BindSubscription(EventChain);
        if InitialRequestText = '' then
            InitialRequestText := Playbook.GetInitialRequestTemplate();
        Runner.SetupQueuedRun(Playbook.Code, InitialRequestText);
        Commit();
        RunSucceeded := Runner.Run();
        if not RunSucceeded then begin
            RunErrorText := GetLastErrorText();
            // #430: a run that has saved itself is closed here, so that nothing continues it after this error.
            if Runner.IsInstanceSaved() then
                if WaitMgt.IsSaved(Runner.GetSavedInstanceId()) then
                    WaitMgt.CloseAfterError(Runner.GetSavedInstanceId(), RunErrorText);
        end;
        UnbindSubscription(EventChain);
        GlobalLanguage(PreviousLanguageId);
        if not RunSucceeded then
            Error(RunErrorText);
    end;

    local procedure GetPlaybookCodeFromJobQueueEntry(JobQueueEntry: Record "Job Queue Entry"): Code[20]
    var
        Playbook: Record "Playbook ori";
        RecRef: RecordRef;
    begin
        RecRef.Open(Database::"Playbook ori");
        RecRef.Get(JobQueueEntry."Record ID to Process");
        RecRef.SetTable(Playbook);
        exit(Playbook.Code);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Job Queue Entry", OnAfterDeleteEvent, '', false, false)]
    [InherentPermissions(PermissionObjectType::TableData, Database::"JQ Parameter ori", 'rd')]
    local procedure OnAfterDeleteJobQueueEntry(var Rec: Record "Job Queue Entry"; RunTrigger: Boolean)
    var
        JQParameter: Record "JQ Parameter ori";
    begin
        JQParameter.SetRange(ID, Rec.ID);
        if not JQParameter.IsEmpty() then
            JQParameter.DeleteAll();
    end;
}
