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
        InitialRequest: BigText;
        FinalResponse: BigText;
        InstanceId: Guid;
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
        end;
        if InitialRequestText = '' then
            InitialRequestText := Playbook.GetInitialRequestTemplate();
        if InitialRequestText <> '' then
            InitialRequest.AddText(InitialRequestText);

        RunSucceeded := TryRunPlaybook(Playbook.Code, InitialRequest, FinalResponse, InstanceId);
        RunErrorText := GetLastErrorText();
        GlobalLanguage(PreviousLanguageId);
        if not RunSucceeded then
            Error(RunErrorText);
    end;

    [TryFunction]
    local procedure TryRunPlaybook(PlaybookCode: Code[20]; var InitialRequest: BigText; var FinalResponse: BigText; var InstanceId: Guid)
    var
        Runner: Codeunit "Playbook Runner ori";
    begin
        Runner.Run(PlaybookCode, InitialRequest, FinalResponse, InstanceId);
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
    local procedure OnAfterDeleteJobQueueEntry(var Rec: Record "Job Queue Entry"; RunTrigger: Boolean)
    var
        JQParameter: Record "JQ Parameter ori";
    begin
        JQParameter.SetRange(ID, Rec.ID);
        if not JQParameter.IsEmpty() then
            JQParameter.DeleteAll();
    end;
}
