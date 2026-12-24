namespace Origo.Bifrost.Orchestrator;

/// <summary>
/// Runs one playbook for an event. A background run errors when the playbook failed; a run at once in the user's session
/// (issue #462) leaves the result to its caller, which reads it from the instance.
/// </summary>
codeunit 10035502 "Playbook Event Sync ori"
{
    Access = Internal;
    InherentPermissions = X;
    InherentEntitlements = X;

    var
        Runner: Codeunit "Playbook Runner ori";
        AtOnce: Boolean;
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

    /// <summary>The run is made while the user waits for the answer.</summary>
    procedure SetAtOnce()
    begin
        AtOnce := true;
    end;

    /// <summary>The instance of the run, also after a failed run. Empty when none was saved. Errors when the user may not execute the runner.</summary>
    [TryFunction]
    procedure TryGetInstanceId(var InstanceId: Guid)
    begin
        InstanceId := Runner.GetSavedInstanceId();
    end;

    procedure GetFailedText(Reason: Text): Text
    begin
        exit(StrSubstNo(RunFailedErr, PlaybookCode, Reason));
    end;

    trigger OnRun()
    var
        Instance: Record "Playbook Instance ori";
    begin
        if AtOnce then
            Runner.SetEventAtOnce();
        Runner.SetEventSetupCode(SetupCode);
        Runner.SetupQueuedRun(PlaybookCode, Request);
        Runner.Run();
        if AtOnce then
            exit;
        Instance.SetLoadFields(Status, "Error Text");
        if Instance.Get(Runner.GetSavedInstanceId()) then
            if Instance.Status = Instance.Status::Failed then
                Error(RunFailedErr, PlaybookCode, Instance."Error Text");
    end;
}
