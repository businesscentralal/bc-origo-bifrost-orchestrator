namespace Origo.Bifrost.Orchestrator;

/// <summary>Runs one playbook for an event and errors when the run failed.</summary>
codeunit 10035502 "Playbook Event Sync ori"
{
    Access = Internal;
    InherentPermissions = X;
    InherentEntitlements = X;

    var
        PlaybookCode: Code[20];
        SetupCode: Code[20];
        Request: Text;
        RunFailedErr: Label 'The playbook %1 failed. %2', Comment = '%1 = playbook code, %2 = error|is-IS=Keðjan %1 mistókst. %2';

    procedure SetRun(NewPlaybookCode: Code[20]; NewSetupCode: Code[20]; NewRequest: Text)
    begin
        PlaybookCode := NewPlaybookCode;
        SetupCode := NewSetupCode;
        Request := NewRequest;
    end;

    trigger OnRun()
    var
        Instance: Record "Playbook Instance ori";
        Runner: Codeunit "Playbook Runner ori";
    begin
        Runner.SetEventSetupCode(SetupCode);
        Runner.SetupQueuedRun(PlaybookCode, Request);
        Runner.Run();
        Instance.SetLoadFields(Status, "Error Text");
        if Instance.Get(Runner.GetSavedInstanceId()) then
            if Instance.Status = Instance.Status::Failed then
                Error(RunFailedErr, PlaybookCode, Instance."Error Text");
    end;
}
