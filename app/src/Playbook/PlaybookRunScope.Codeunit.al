/// <summary>
/// Runs a playbook for a caller that must still get an answer when the run stops on a lock error outside a step
/// (issue #425). Codeunit.Run rolls the failed transaction back; this instance keeps what the runner had done, so
/// that the instance can then be closed as Failed in a new transaction. No step is ever run again here.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

codeunit 10035498 "Playbook Run Scope ori"
{
    Access = Internal;
    Permissions = tabledata "Playbook Instance ori" = RM;

    var
        Runner: Codeunit "Playbook Runner ori";
        InitialRequest: BigText;
        FinalResponse: BigText;
        PlaybookCode: Code[20];
        InstanceId: Guid;
        CloseErrorText: Text;
        CloseMode: Boolean;

    trigger OnRun()
    var
        LogMgt: Codeunit "Playbook Log Mgt ori";
    begin
        if CloseMode then
            LogMgt.FailRunningInstance(InstanceId, CloseErrorText)
        else
            Runner.Run(PlaybookCode, InitialRequest, FinalResponse, InstanceId);
    end;

    /// <summary>Sets the playbook and request of the run; call before Run.</summary>
    /// <param name="NewPlaybookCode">The playbook.</param>
    /// <param name="NewInitialRequest">The initial request.</param>
    procedure SetRun(NewPlaybookCode: Code[20]; var NewInitialRequest: BigText)
    begin
        PlaybookCode := NewPlaybookCode;
        InitialRequest := NewInitialRequest;
        CloseMode := false;
    end;

    /// <summary>The initial request comes from a step of another playbook, so its references are already filled in (#559).</summary>
    procedure SetRequestFilledIn()
    begin
        Runner.SetRequestFilledIn();
    end;

    /// <summary>The instance of the run; after a failed run only when its row was saved, otherwise a null Guid.</summary>
    procedure GetInstanceId(): Guid
    var
        NullId: Guid;
    begin
        if Runner.IsInstanceSaved() then
            exit(Runner.GetSavedInstanceId());
        exit(NullId);
    end;

    /// <summary>The step that the run's error text names, or 0.</summary>
    procedure GetFailedStepNo(): Integer
    begin
        exit(Runner.GetRunFailedStepNo());
    end;

    /// <summary>True from the moment the first step was dispatched, also when that step failed or was rolled back.</summary>
    procedure IsAnyStepDispatched(): Boolean
    begin
        exit(Runner.IsAnyStepDispatched());
    end;

    /// <summary>
    /// Closes the saved instance as Failed in a new transaction and stamps the header. When that write fails too,
    /// the instance keeps its stored status. Call only after a failed Run.
    /// </summary>
    /// <param name="ErrorText">The error that stopped the run.</param>
    procedure CloseFailedRun(ErrorText: Text)
    var
        HeaderStamp: Codeunit "Playbook Header Stamp ori";
    begin
        InstanceId := GetInstanceId();
        if IsNullGuid(InstanceId) then
            exit;
        CloseErrorText := ErrorText;
        CloseMode := true;
        if Run() then
            HeaderStamp.StampAndCommit(PlaybookCode)
        else
            ClearLastError();
        CloseMode := false;
    end;

    /// <summary>
    /// True for the error codes of a deadlock, a lock timeout and a record changed by another user. The code is
    /// invariant; the error text is translated and is never read.
    /// </summary>
    /// <param name="ErrorCode">GetLastErrorCode of the failed operation.</param>
    procedure IsLockErrorCode(ErrorCode: Text): Boolean
    begin
        exit(ErrorCode.Contains(':Deadlock') or ErrorCode.Contains(':LockTimeout') or ErrorCode.Contains(':RecordChanged'));
    end;

    /// <summary>#612: the next step of a run that a lock ended; empty for every other run.</summary>
    internal procedure GetLockNextStep(): Text
    begin
        exit(Runner.GetLockNextStep());
    end;
}
