/// <summary>
/// Job Queue entry point of a waiting playbook run (issue #430): claims the run whose job this is, and continues it
/// with the language it was started in. A job that finds no run, or a run another session holds, ends without a call.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

using System.Threading;

codeunit 10035511 "Playbook Wait Job ori"
{
    Access = Internal;
    TableNo = "Job Queue Entry";
    Permissions = tabledata "Playbook Wait ori" = R;

    trigger OnRun()
    var
        Wait: Record "Playbook Wait ori";
        WaitMgt: Codeunit "Playbook Wait Mgt ori";
        Runner: Codeunit "Playbook Runner ori";
        PreviousLanguageId: Integer;
        InstanceId: Guid;
        SkipCall: Boolean;
        RunSucceeded: Boolean;
        RunErrorText: Text;
    begin
        Wait.SetLoadFields("Language ID");
        Wait.SetRange("Job Queue Entry ID", Rec.ID);
        if not Wait.FindFirst() then
            exit;

        PreviousLanguageId := GlobalLanguage();
        if Wait."Language ID" <> 0 then
            GlobalLanguage(Wait."Language ID");
        if WaitMgt.ClaimForJob(Wait."Instance ID", Rec.ID, SkipCall) then begin
            InstanceId := Wait."Instance ID";
            Runner.SetupResumedRun(InstanceId, SkipCall);
            RunSucceeded := Runner.Run();
            if not RunSucceeded then begin
                RunErrorText := GetLastErrorText();
                WaitMgt.CloseAfterError(InstanceId, RunErrorText);
            end;
        end else
            RunSucceeded := true;
        GlobalLanguage(PreviousLanguageId);
        if not RunSucceeded then
            Error(RunErrorText);
    end;
}
