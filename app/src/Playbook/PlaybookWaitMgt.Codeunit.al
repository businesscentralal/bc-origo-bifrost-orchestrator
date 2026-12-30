/// <summary>
/// Keeps a playbook run in the database between the attempts of a step that tries again (issue #430).
/// Every attempt is claimed, counted and committed before the call, and the job for the next attempt is booked in the
/// same transaction by the user of the run. That job is the next attempt after an answer "not done yet", and it is also
/// the takeover when the session dies during the call: it continues only when the session that holds the claim no
/// longer exists. No session waits, and no transaction or lock is held between attempts.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;
using System.Environment;
using System.Security.Encryption;
using System.Threading;
using System.Utilities;

codeunit 10035510 "Playbook Wait Mgt ori"
{
    Access = Internal;
    Permissions = tabledata "Playbook Wait ori" = RIMD,
                  tabledata "Playbook Confirm File ori" = RIMD,
                  tabledata "Playbook Instance ori" = RM,
                  tabledata "Playbook ori" = RM,
                  tabledata "Playbook Step ori" = R,
                  tabledata "Playbook Condition ori" = R,
                  tabledata "Playbook Transform ori" = R,
                  tabledata "Job Queue Entry" = RIMD,
                  tabledata "Active Session" = R;

    var
        NoJobQueueErr: Label 'Playbook %1 has a step that tries again, and you cannot create a job queue entry. Nothing was run.', Comment = '%1 = playbook code, is-IS=Keðjan %1 er með skref sem reynir aftur og þú getur ekki stofnað verkraðarfærslu. Ekkert var keyrt.';
        NoJobQueueNextTxt: Label 'Ask an administrator for permission to create job queue entries and scheduled tasks, then run the playbook again.', Comment = 'is-IS=Biddu kerfisstjóra um heimild til að stofna verkraðarfærslur og tímasett verk og keyrðu síðan keðjuna aftur.';
        NestedErr: Label 'Playbook %1 has a step that tries again, so it cannot run inside another playbook. Nothing was run.', Comment = '%1 = playbook code, is-IS=Keðjan %1 er með skref sem reynir aftur og getur því ekki keyrt innan annarrar keðju. Ekkert var keyrt.';
        NestedNextTxt: Label 'Start it with Orchestrator.Playbook.Enqueue instead.', Comment = 'is-IS=Ræstu hana með Orchestrator.Playbook.Enqueue í staðinn.';
        AtOnceErr: Label 'Step %1 of playbook %2 tries again later, so the playbook cannot run at once for an event. Nothing was run.', Comment = '%1 = step no, %2 = playbook code, is-IS=Skref %1 í keðjunni %2 reynir aftur síðar og því getur keðjan ekki keyrt strax fyrir atburð. Ekkert var keyrt.';
        AtOnceNextTxt: Label 'Select a background run on the event line, or use a playbook without such a step.', Comment = 'is-IS=Veldu bakgrunnskeyrslu á atburðarlínunni eða notaðu keðju án slíks skrefs.';
        JobDescriptionTxt: Label 'Playbook %1: next attempt', Comment = '%1 = playbook code, is-IS=Keðja %1: næsta tilraun';
        ChangedErr: Label 'The playbook changed while the run waited, so no more steps were run.', Comment = 'is-IS=Keðjunni var breytt meðan keyrslan beið, svo fleiri skref voru ekki keyrð.';
        DeletedErr: Label 'The playbook was deleted while the run waited.', Comment = 'is-IS=Keðjunni var eytt meðan keyrslan beið.';
        StoppedErr: Label 'The run was stopped by a person.', Comment = 'is-IS=Notandi stöðvaði keyrsluna.';
        OtherUserErr: Label 'The job of the waiting run was started by another user than the one who started the run.', Comment = 'is-IS=Verk keyrslunnar sem beið var ræst af öðrum notanda en þeim sem ræsti keyrsluna.';
        StagedFileErr: Label 'A staged file that a later step needs no longer exists (%1). It was used or it expired while the run waited.', Comment = '%1 = staging ID, is-IS=Skrá í bið sem síðara skref þarf er ekki lengur til (%1). Hún var notuð eða rann út meðan keyrslan beið.';
        JobGoneErr: Label 'The job that should continue the waiting run no longer exists.', Comment = 'is-IS=Verkið sem átti að halda keyrslunni áfram er ekki lengur til.';
        SessionGoneErr: Label 'The session ended after step %1 had finished. The later steps may have run in part, so the run is not continued.', Comment = '%1 = step no, is-IS=Setunni lauk eftir að skrefi %1 var lokið. Síðari skref kunna að hafa keyrt að hluta, svo keyrslunni er ekki haldið áfram.';
        NotWaitingErr: Label 'This run is not waiting for a next attempt, so it cannot be stopped here.', Comment = 'is-IS=Þessi keyrsla bíður ekki eftir næstu tilraun og því er ekki hægt að stöðva hana hér.';

    /// <summary>The watchdog, run by the orchestrator job in a scope of its own.</summary>
    trigger OnRun()
    begin
        CheckWaitingRuns();
    end;

    // ---- Before step 1 ----

    /// <summary>
    /// Why a playbook with a step that tries again may not start: a rule of Playbook Retry Verify ori, a run inside
    /// another playbook, a run at once for an event (issue #462), or a user who cannot create the job of the next attempt.
    /// Empty when it may start.
    /// </summary>
    /// <param name="PlaybookCode">The playbook about to run.</param>
    /// <param name="InsideStep">True when the run is started by a step of another run.</param>
    /// <param name="EventAtOnce">True when a user waits for the answer of the run, so it cannot be continued later.</param>
    /// <param name="NextStepText">Receives what to do about the refusal.</param>
    procedure GetStartRefusal(PlaybookCode: Code[20]; InsideStep: Boolean; EventAtOnce: Boolean; var NextStepText: Text): Text
    var
        Step: Record "Playbook Step ori";
        RetryVerify: Codeunit "Playbook Retry Verify ori";
        ConfirmVerify: Codeunit "Playbook Confirm Verify ori";
        Findings: JsonArray;
        Finding: JsonToken;
    begin
        NextStepText := '';
        if ConfirmVerify.HasConfirmation(PlaybookCode) and (InsideStep or EventAtOnce) then begin
            NextStepText := ConfirmVerify.GetMoveNextStep();
            exit(ConfirmVerify.GetStartError());
        end;
        if not RetryVerify.HasRetryStep(PlaybookCode) then
            exit('');
        Step.SetRange("Playbook Code", PlaybookCode);
        Step.SetRange(Disabled, false);
        Step.SetRange("Retry Until Done", true);
        if EventAtOnce then begin
            Step.FindFirst();
            NextStepText := AtOnceNextTxt;
            exit(StrSubstNo(AtOnceErr, Step."Step No.", PlaybookCode));
        end;
        if InsideStep then begin
            NextStepText := NestedNextTxt;
            exit(StrSubstNo(NestedErr, PlaybookCode));
        end;
        if Step.FindSet() then
            repeat
                RetryVerify.CheckStep(Step, Findings);
            until Step.Next() = 0;
        foreach Finding in Findings do begin
            NextStepText := Finding.AsObject().GetText('nextStep');
            exit(Finding.AsObject().GetText('message'));
        end;
        if not CanBookJob() then begin
            NextStepText := NoJobQueueNextTxt;
            exit(StrSubstNo(NoJobQueueErr, PlaybookCode));
        end;
        exit('');
    end;

    internal procedure CanBookJob(): Boolean
    var
        JobQueueEntry: Record "Job Queue Entry";
        SchedulerMgt: Codeunit "Scheduler Mgt ori";
    begin
        exit(JobQueueEntry.WritePermission() and SchedulerMgt.CanCreateTask());
    end;

    // ---- One attempt ----

    /// <summary>
    /// Saves the run before the first attempt of a step: state, claim, attempt 1, phase Attempt Started and the job of
    /// attempt 2. Commits, so that the call that follows can be taken over.
    /// </summary>
    /// <param name="InstanceId">The run.</param>
    /// <param name="Step">The step that tries again.</param>
    /// <param name="State">Everything needed to continue at the step.</param>
    procedure SaveFirstAttempt(InstanceId: Guid; Step: Record "Playbook Step ori"; State: JsonObject)
    var
        Wait: Record "Playbook Wait ori";
    begin
        Release(InstanceId);
        State.Add('stagedFiles', FindStagedFiles(Step, State));
        Wait.Init();
        Wait."Instance ID" := InstanceId;
        Wait."Playbook Code" := Step."Playbook Code";
        Wait."Step No." := Step."Step No.";
        Wait."Attempt No." := 1;
        Wait."First Attempt At" := CurrentDateTime();
        Wait."User Security ID" := UserSecurityId();
        Wait."Language ID" := GlobalLanguage();
        Wait.Fingerprint := GetFingerprint(Step."Playbook Code");
        Wait.SetState(State);
        SetClaim(Wait);
        BookJob(Wait, Step."Retry Every (Minutes)");
        Wait.Insert();
        UpdateInstance(Wait, State, "Playbook Inst. Status ori"::Running, 0DT);
        Commit();
    end;

    /// <summary>
    /// Claims a run for its job. False when there is nothing to do: the job is no longer the run's job, another session
    /// still holds the run, or the run was ended here with a reason.
    /// </summary>
    /// <param name="InstanceId">The run.</param>
    /// <param name="JobId">The job that runs.</param>
    /// <param name="SkipCall">Receives true when no attempt is left, so that the step ends as used up without a call.</param>
    procedure ClaimForJob(InstanceId: Guid; JobId: Guid; var SkipCall: Boolean): Boolean
    var
        Wait: Record "Playbook Wait ori";
        Step: Record "Playbook Step ori";
        MissingFile: Text;
    begin
        SkipCall := false;
        Wait.ReadIsolation := IsolationLevel::UpdLock;
        if not Wait.Get(InstanceId) then
            exit(false);
        if Wait."Job Queue Entry ID" <> JobId then
            exit(false);
        if Wait.Phase = Wait.Phase::Confirmation then
            exit(false);
        if Wait.Phase = Wait.Phase::"Confirmation Queued" then begin
            if Wait.Fingerprint <> GetFingerprint(Wait."Playbook Code") then
                exit(FailRun(Wait, ChangedErr));
            if Wait."User Security ID" <> UserSecurityId() then
                exit(FailRun(Wait, OtherUserErr));
            SetClaim(Wait);
            Wait.Phase := Wait.Phase::"Confirmation Claimed";
            Clear(Wait."Job Queue Entry ID");
            Wait.Modify();
            UpdateInstance(Wait, Wait.GetState(), "Playbook Inst. Status ori"::Running, 0DT);
            Commit();
            exit(true);
        end;
        if Wait.Phase <> Wait.Phase::Waiting then
            if IsClaimAlive(Wait) then begin
                // The call takes longer than the interval. Look again later; elapsed time alone never takes a run over.
                if Wait.Phase = Wait.Phase::"Attempt Started" then begin
                    BookJob(Wait, 1);
                    Wait.Modify();
                end;
                Commit();
                exit(false);
            end;
        if Wait.Phase = Wait.Phase::"Step Finished" then
            exit(FailRun(Wait, StrSubstNo(SessionGoneErr, Wait."Step No.")));
        if Wait."User Security ID" <> UserSecurityId() then
            exit(FailRun(Wait, OtherUserErr));
        if Wait.Fingerprint <> GetFingerprint(Wait."Playbook Code") then
            exit(FailRun(Wait, ChangedErr));
        MissingFile := FindMissingStagedFile(Wait.GetState());
        if MissingFile <> '' then
            exit(FailRun(Wait, StrSubstNo(StagedFileErr, MissingFile)));

        Step.Get(Wait."Playbook Code", Wait."Step No.");
        SkipCall := (Wait."Attempt No." >= Step."Max Attempts") or IsTimeUsedUp(Wait);
        if not SkipCall then
            Wait."Attempt No." += 1;
        SetClaim(Wait);
        BookJob(Wait, Step."Retry Every (Minutes)");
        Wait.Modify();
        UpdateInstance(Wait, Wait.GetState(), "Playbook Inst. Status ori"::Running, 0DT);
        Commit();
        exit(true);
    end;

    /// <summary>
    /// Locks the run after a call. False when the run was stopped, or its playbook deleted, during the call: the caller
    /// then ends without running anything more.
    /// </summary>
    /// <param name="InstanceId">The run.</param>
    /// <param name="Wait">Receives the locked row.</param>
    procedure LockAfterCall(InstanceId: Guid; var Wait: Record "Playbook Wait ori"): Boolean
    begin
        Wait.ReadIsolation := IsolationLevel::UpdLock;
        if not Wait.Get(InstanceId) then
            exit(false);
        exit((Wait.Phase = Wait.Phase::"Attempt Started") and (Wait."Claim Session ID" = SessionId()) and (Wait."Claim Server ID" = ServiceInstanceId()));
    end;

    /// <summary>True when the step may be tried again after the attempt that just ended.</summary>
    /// <param name="Wait">The locked row.</param>
    /// <param name="Step">The step.</param>
    procedure HasAttemptLeft(Wait: Record "Playbook Wait ori"; Step: Record "Playbook Step ori"): Boolean
    begin
        exit((Wait."Attempt No." < Step."Max Attempts") and not IsTimeUsedUp(Wait));
    end;

    /// <summary>True when 7 days have passed since attempt 1.</summary>
    /// <param name="Wait">The run.</param>
    procedure IsTimeUsedUp(Wait: Record "Playbook Wait ori"): Boolean
    var
        RetryVerify: Codeunit "Playbook Retry Verify ori";
    begin
        exit(CurrentDateTime() - Wait."First Attempt At" >= RetryVerify.MaxTotalMinutes() * 60000L);
    end;

    /// <summary>Saves an answer "not done yet": phase Waiting, the job one interval from now, no claim. Commits.</summary>
    /// <param name="Wait">The locked row.</param>
    /// <param name="Step">The step.</param>
    /// <param name="State">The state with the last answer.</param>
    procedure SaveWaiting(var Wait: Record "Playbook Wait ori"; Step: Record "Playbook Step ori"; State: JsonObject)
    begin
        DeleteJob(Wait."Job Queue Entry ID");
        Wait.Phase := Wait.Phase::Waiting;
        Clear(Wait."Claim Server ID");
        Clear(Wait."Claim Session ID");
        Clear(Wait."Claim Session Unique ID");
        Wait.SetState(State);
        UpdateInstance(Wait, State, "Playbook Inst. Status ori"::Waiting, BookJob(Wait, Step."Retry Every (Minutes)"));
        Wait.Modify();
        Commit();
    end;

    /// <summary>
    /// Saves that the step is finished: its job is removed and the saved workspace is replaced by the answer alone,
    /// because a run is never continued from here. Commits.
    /// </summary>
    /// <param name="Wait">The locked row.</param>
    /// <param name="ResponseText">The answer of the step.</param>
    procedure SaveStepFinished(var Wait: Record "Playbook Wait ori"; ResponseText: Text)
    var
        State: JsonObject;
        NullId: Guid;
    begin
        DeleteJob(Wait."Job Queue Entry ID");
        Wait."Job Queue Entry ID" := NullId;
        Wait.Phase := Wait.Phase::"Step Finished";
        State.Add('lastResponse', ResponseText);
        Wait.SetState(State);
        Wait.Modify();
        Commit();
    end;

    // ---- The end of a run ----

    /// <summary>Deletes the saved run and its job. Called whenever an instance is closed; does nothing for a run that never waited.</summary>
    /// <param name="InstanceId">The run.</param>
    procedure Release(InstanceId: Guid)
    var
        Wait: Record "Playbook Wait ori";
        File: Record "Playbook Confirm File ori";
    begin
        File.SetRange("Instance ID", InstanceId);
        File.DeleteAll();
        Wait.SetLoadFields("Job Queue Entry ID");
        if not Wait.Get(InstanceId) then
            exit;
        DeleteJob(Wait."Job Queue Entry ID");
        Wait.Delete();
    end;

    /// <summary>True when the run has a saved state.</summary>
    /// <param name="InstanceId">The run.</param>
    procedure IsSaved(InstanceId: Guid): Boolean
    var
        Wait: Record "Playbook Wait ori";
    begin
        Wait.SetRange("Instance ID", InstanceId);
        exit(not Wait.IsEmpty());
    end;

    /// <summary>True when a session that still exists is working on the saved run.</summary>
    /// <param name="InstanceId">The run.</param>
    procedure IsHeldByLiveSession(InstanceId: Guid): Boolean
    var
        Wait: Record "Playbook Wait ori";
    begin
        if not Wait.Get(InstanceId) then
            exit(false);
        exit((Wait.Phase <> Wait.Phase::Waiting) and IsClaimAlive(Wait));
    end;

    /// <summary>Closes a run as Failed after an error that was raised outside a step.</summary>
    /// <param name="InstanceId">The run.</param>
    /// <param name="ErrorText">The error.</param>
    procedure CloseAfterError(InstanceId: Guid; ErrorText: Text)
    var
        Instance: Record "Playbook Instance ori";
        LogMgt: Codeunit "Playbook Log Mgt ori";
        HeaderStamp: Codeunit "Playbook Header Stamp ori";
    begin
        Instance.SetLoadFields("Playbook Code");
        if not Instance.Get(InstanceId) then
            exit;
        LogMgt.FailRunningInstance(InstanceId, ErrorText);
        HeaderStamp.StampAndCommit(Instance."Playbook Code");
    end;

    /// <summary>
    /// Stops a waiting run: status Cancelled, the job removed, no error path. An attempt that is being made finishes its
    /// call, but nothing more is run.
    /// </summary>
    /// <param name="InstanceId">The run.</param>
    procedure Stop(InstanceId: Guid)
    var
        Wait: Record "Playbook Wait ori";
        HeaderStamp: Codeunit "Playbook Header Stamp ori";
    begin
        Wait.ReadIsolation := IsolationLevel::UpdLock;
        if not Wait.Get(InstanceId) then
            Error(NotWaitingErr);
        if Wait.Phase = Wait.Phase::"Step Finished" then
            Error(NotWaitingErr);
        CloseRun(Wait, "Playbook Inst. Status ori"::Cancelled, StoppedErr);
        HeaderStamp.StampAndCommit(Wait."Playbook Code");
    end;

    /// <summary>Cancels the waiting runs of a playbook that is being deleted. A run whose later steps are running ends on its own.</summary>
    /// <param name="PlaybookCode">The playbook.</param>
    procedure CancelForDeletedPlaybook(PlaybookCode: Code[20])
    var
        Candidate: Record "Playbook Wait ori";
        Wait: Record "Playbook Wait ori";
    begin
        Candidate.SetLoadFields("Instance ID");
        Candidate.SetRange("Playbook Code", PlaybookCode);
        if Candidate.FindSet() then
            repeat
                Wait.ReadIsolation := IsolationLevel::UpdLock;
                if Wait.Get(Candidate."Instance ID") then
                    if Wait.Phase <> Wait.Phase::"Step Finished" then
                        CloseRun(Wait, "Playbook Inst. Status ori"::Cancelled, DeletedErr);
            until Candidate.Next() = 0;
    end;

    // ---- Watchdog ----

    /// <summary>
    /// Looks at every saved run. A run whose job is gone gets a new job when this session belongs to the user of the
    /// run, because a job always runs as the user who creates it; otherwise the run ends as Failed with that reason. A
    /// run whose session ended after the step had finished ends as Failed. All other runs are left alone.
    /// </summary>
    procedure CheckWaitingRuns()
    var
        Candidate: Record "Playbook Wait ori";
        InstanceIds: List of [Guid];
        InstanceId: Guid;
    begin
        Candidate.SetLoadFields("Instance ID");
        Candidate.ReadIsolation := IsolationLevel::ReadCommitted;
        if Candidate.FindSet() then
            repeat
                InstanceIds.Add(Candidate."Instance ID");
            until Candidate.Next() = 0;
        foreach InstanceId in InstanceIds do
            CheckWaitingRun(InstanceId);
    end;

    local procedure CheckWaitingRun(InstanceId: Guid)
    var
        Wait: Record "Playbook Wait ori";
        NextAttemptAt: DateTime;
    begin
        Wait.ReadIsolation := IsolationLevel::UpdLock;
        if Wait.Get(InstanceId) then
            case true of
                Wait.Phase = Wait.Phase::Confirmation:
                    CheckConfirmationExpiry(Wait);
                (Wait.Phase in [Wait.Phase::"Confirmation Claimed", Wait.Phase::"Step Finished"]) and not IsClaimAlive(Wait):
                    FailRun(Wait, StrSubstNo(SessionGoneErr, Wait."Step No."));
                (Wait.Phase <> Wait.Phase::Waiting) and (Wait.Phase <> Wait.Phase::"Confirmation Queued") and IsClaimAlive(Wait):
                    ;
                Wait.Phase = Wait.Phase::"Step Finished":
                    FailRun(Wait, StrSubstNo(SessionGoneErr, Wait."Step No."));
                IsJobPending(Wait."Job Queue Entry ID"):
                    ;
                (Wait."User Security ID" = UserSecurityId()) and CanBookJob():
                    begin
                        DeleteJob(Wait."Job Queue Entry ID");
                        NextAttemptAt := BookJob(Wait, 1);
                        Wait.Modify();
                        if Wait.Phase = Wait.Phase::Waiting then
                            UpdateInstance(Wait, Wait.GetState(), "Playbook Inst. Status ori"::Waiting, NextAttemptAt);
                    end;
                else
                    FailRun(Wait, JobGoneErr);
            end;
        Commit();
    end;

    // ---- Helpers ----

    local procedure FailRun(var Wait: Record "Playbook Wait ori"; ReasonText: Text): Boolean
    var
        HeaderStamp: Codeunit "Playbook Header Stamp ori";
    begin
        CloseRun(Wait, "Playbook Inst. Status ori"::Failed, ReasonText);
        HeaderStamp.StampAndCommit(Wait."Playbook Code");
        exit(false);
    end;

    /// <summary>Closes the instance with its stored counters; closing it also deletes the saved run and its job.</summary>
    internal procedure CloseRun(Wait: Record "Playbook Wait ori"; NewStatus: Enum "Playbook Inst. Status ori"; ReasonText: Text)
    var
        Instance: Record "Playbook Instance ori";
        LogMgt: Codeunit "Playbook Log Mgt ori";
    begin
        Instance.SetLoadFields("Steps Executed", "Steps Failed", "Items Processed");
        if Instance.Get(Wait."Instance ID") then
            LogMgt.CompleteInstance(Wait."Instance ID", NewStatus, Instance."Steps Executed", Instance."Steps Failed", Instance."Items Processed", ReasonText)
        else
            Release(Wait."Instance ID");
    end;

    internal procedure UpdateInstance(Wait: Record "Playbook Wait ori"; State: JsonObject; NewStatus: Enum "Playbook Inst. Status ori"; NextAttemptAt: DateTime)
    var
        Instance: Record "Playbook Instance ori";
    begin
        Instance.Get(Wait."Instance ID");
        Instance.Status := NewStatus;
        Instance."Waiting Step No." := Wait."Step No.";
        Instance."Attempt No." := Wait."Attempt No.";
        Instance."Next Attempt At" := NextAttemptAt;
        Instance."Steps Executed" := State.GetInteger('stepsExecuted');
        Instance."Steps Failed" := State.GetInteger('stepsFailed');
        Instance."Items Processed" := State.GetInteger('itemsProcessed');
        Instance.Modify(true);
    end;

    internal procedure SetClaim(var Wait: Record "Playbook Wait ori")
    var
        ActiveSession: Record "Active Session";
    begin
        Wait.Phase := Wait.Phase::"Attempt Started";
        Wait."Claim Server ID" := ServiceInstanceId();
        Wait."Claim Session ID" := SessionId();
        Clear(Wait."Claim Session Unique ID");
        ActiveSession.SetLoadFields("Session Unique ID");
        if ActiveSession.Get(Wait."Claim Server ID", Wait."Claim Session ID") then
            Wait."Claim Session Unique ID" := ActiveSession."Session Unique ID";
    end;

    /// <summary>True when the session that holds the claim still exists. A claim without a session identity counts as alive: only proof ends a claim.</summary>
    local procedure IsClaimAlive(Wait: Record "Playbook Wait ori"): Boolean
    var
        ActiveSession: Record "Active Session";
    begin
        if IsNullGuid(Wait."Claim Session Unique ID") then
            exit(true);
        ActiveSession.SetLoadFields("Session Unique ID");
        if not ActiveSession.Get(Wait."Claim Server ID", Wait."Claim Session ID") then
            exit(false);
        exit(ActiveSession."Session Unique ID" = Wait."Claim Session Unique ID");
    end;

    /// <summary>Creates the one-off job of the next attempt as the current user and stores its ID in the record; the caller writes the record.</summary>
    internal procedure BookJob(var Wait: Record "Playbook Wait ori"; DelayMinutes: Integer): DateTime
    var
        JobQueueEntry: Record "Job Queue Entry";
        Instance: Record "Playbook Instance ori";
    begin
        JobQueueEntry.Init();
        JobQueueEntry.ID := CreateGuid();
        JobQueueEntry."Object Type to Run" := JobQueueEntry."Object Type to Run"::Codeunit;
        JobQueueEntry."Object ID to Run" := Codeunit::"Playbook Wait Job ori";
        JobQueueEntry.Description := CopyStr(StrSubstNo(JobDescriptionTxt, Wait."Playbook Code"), 1, MaxStrLen(JobQueueEntry.Description));
        Instance.ID := Wait."Instance ID";
        JobQueueEntry."Record ID to Process" := Instance.RecordId();
        JobQueueEntry."Recurring Job" := false;
        JobQueueEntry."Earliest Start Date/Time" := CurrentDateTime() + DelayMinutes * 60000L;
        JobQueueEntry.Insert(true);
        Codeunit.Run(Codeunit::"Job Queue - Enqueue", JobQueueEntry);
        Wait."Job Queue Entry ID" := JobQueueEntry.ID;
        exit(JobQueueEntry."Earliest Start Date/Time");
    end;

    /// <summary>Removes a job that has not started. A job that has started finds that it is no longer the run's job and ends.</summary>
    local procedure DeleteJob(JobId: Guid)
    var
        JobQueueEntry: Record "Job Queue Entry";
    begin
        if IsNullGuid(JobId) then
            exit;
        JobQueueEntry.ReadIsolation := IsolationLevel::UpdLock;
        if not JobQueueEntry.Get(JobId) then
            exit;
        if JobQueueEntry.Status <> JobQueueEntry.Status::"In Process" then
            JobQueueEntry.Delete(true);
    end;

    /// <summary>True when the job exists and can still run. A job on hold was put there by a person and is left alone.</summary>
    local procedure IsJobPending(JobId: Guid): Boolean
    var
        JobQueueEntry: Record "Job Queue Entry";
    begin
        JobQueueEntry.SetLoadFields(Status);
        if not JobQueueEntry.Get(JobId) then
            exit(false);
        exit(not (JobQueueEntry.Status in [JobQueueEntry.Status::Error, JobQueueEntry.Status::Finished]));
    end;

    // ---- Fingerprint ----

    /// <summary>
    /// A hash of the steps (with the retry settings and request templates), the conditions (Done included) and the
    /// transforms. A field at its empty value is left out, so an app update that adds a field does not end waiting runs.
    /// </summary>
    /// <param name="PlaybookCode">The playbook.</param>
    procedure GetFingerprint(PlaybookCode: Code[20]): Text[128]
    var
        Step: Record "Playbook Step ori";
        Condition: Record "Playbook Condition ori";
        Transform: Record "Playbook Transform ori";
        Cryptography: Codeunit "Cryptography Management";
        RecRef: RecordRef;
        Content: TextBuilder;
        HashAlgorithm: Option MD5,SHA1,SHA256,SHA384,SHA512;
    begin
        Step.SetRange("Playbook Code", PlaybookCode);
        if Step.FindSet() then
            repeat
                RecRef.GetTable(Step);
                AppendRecord(RecRef, Content);
                Content.AppendLine(Step.GetRequestTemplate());
            until Step.Next() = 0;
        Condition.SetRange("Playbook Code", PlaybookCode);
        if Condition.FindSet() then
            repeat
                RecRef.GetTable(Condition);
                AppendRecord(RecRef, Content);
            until Condition.Next() = 0;
        Transform.SetRange("Playbook Code", PlaybookCode);
        if Transform.FindSet() then
            repeat
                RecRef.GetTable(Transform);
                AppendRecord(RecRef, Content);
                // Left out when empty, so runs that wait while the app is updated are not ended.
                Transform.CalcFields(Stylesheet);
                if Transform.Stylesheet.HasValue() then
                    Content.AppendLine(Transform.GetStylesheet());
            until Transform.Next() = 0;
        exit(CopyStr(Cryptography.GenerateHash(Content.ToText(), HashAlgorithm::SHA256), 1, 128));
    end;

    local procedure AppendRecord(RecRef: RecordRef; var Content: TextBuilder)
    var
        FldRef: FieldRef;
        Index: Integer;
        ValueText: Text;
    begin
        Content.Append(Format(RecRef.Number(), 0, 9));
        for Index := 1 to RecRef.FieldCount() do begin
            FldRef := RecRef.FieldIndex(Index);
            // Field 1 is the playbook code, which a rename changes without changing the playbook.
            if (FldRef.Class() = FieldClass::Normal) and (FldRef.Type() <> FieldType::Blob) and (FldRef.Number() > 1) and (FldRef.Number() < 2000000000) then begin
                ValueText := Format(FldRef.Value(), 0, 9);
                if not (ValueText in ['', '0', 'false']) then
                    Content.Append(StrSubstNo('|%1:%2:%3', FldRef.Number(), StrLen(ValueText), ValueText));
            end;
        end;
        Content.AppendLine('');
    end;

    // ---- Staged files ----

    /// <summary>
    /// The staged files that this step and the steps it can lead to name in their requests, with the values known now.
    /// They are not copied or kept alive; the list only gives a clear reason when one is gone at the next attempt.
    /// </summary>
    local procedure FindStagedFiles(FirstStep: Record "Playbook Step ori"; State: JsonObject) StagedFiles: JsonArray
    var
        Step: Record "Playbook Step ori";
        JsonHelper: Codeunit "Playbook JSON Helper ori";
        Request: JsonObject;
        Responses: JsonObject;
        Source: JsonToken;
        Pending: List of [Integer];
        Seen: List of [Integer];
        StepNo: Integer;
    begin
        Responses := State.GetObject('responses');
        Pending.Add(FirstStep."Step No.");
        while Pending.Count() > 0 do begin
            StepNo := Pending.Get(1);
            Pending.RemoveAt(1);
            if (StepNo > 0) and not Seen.Contains(StepNo) then begin
                Seen.Add(StepNo);
                if Step.Get(FirstStep."Playbook Code", StepNo) then begin
                    if not Step.Disabled then begin
                        Clear(Request);
                        if Request.ReadFrom(Step.GetRequestTemplate()) then begin
                            JsonHelper.ResolveWorkspaceRefs(Request);
                            CollectStagedFiles(Request.AsToken(), StagedFiles);
                        end;
                        if Step.IsForEach() then
                            if Responses.Get(Format(Step."Iterate Source Step No.", 0, 9), Source) then
                                CollectStagedFiles(Source, StagedFiles);
                    end;
                    Pending.Add(Step."Next Step No. (Success)");
                    Pending.Add(Step."Next Step No. (Failure)");
                    // The members of a commit group follow each other by step number.
                    if not Step."Commit After Step" then begin
                        Step.SetRange("Playbook Code", FirstStep."Playbook Code");
                        if Step.Next() <> 0 then
                            Pending.Add(Step."Step No.");
                        Step.Reset();
                    end;
                end;
            end;
        end;
    end;

    local procedure CollectStagedFiles(Token: JsonToken; var StagedFiles: JsonArray)
    var
        Child: JsonToken;
        PropertyName: Text;
        ValueText: Text;
    begin
        case true of
            Token.IsObject():
                foreach PropertyName in Token.AsObject().Keys() do begin
                    Token.AsObject().Get(PropertyName, Child);
                    CollectStagedFiles(Child, StagedFiles);
                end;
            Token.IsArray():
                foreach Child in Token.AsArray() do
                    CollectStagedFiles(Child, StagedFiles);
            Token.IsValue():
                if not (Token.AsValue().IsNull() or Token.AsValue().IsUndefined()) then begin
                    ValueText := Token.AsValue().AsText();
                    if IsStagedFile(ValueText) then
                        StagedFiles.Add(ValueText);
                end;
        end;
    end;

    local procedure FindMissingStagedFile(State: JsonObject): Text
    var
        StagedFile: JsonToken;
    begin
        foreach StagedFile in State.GetArray('stagedFiles') do
            if not IsStagedFile(StagedFile.AsValue().AsText()) then
                exit(StagedFile.AsValue().AsText());
        exit('');
    end;

    local procedure IsStagedFile(ValueText: Text): Boolean
    var
        BlobStaging: Codeunit "Blob Staging ori";
        TempBlob: Codeunit "Temp Blob";
        StagingId: Guid;
    begin
        if not (StrLen(ValueText) in [32, 36, 38]) then
            exit(false);
        if not Evaluate(StagingId, ValueText) then
            exit(false);
        exit(BlobStaging.Read(StagingId, TempBlob));
    end;
    local procedure CheckConfirmationExpiry(var Wait: Record "Playbook Wait ori")
    var
        Confirmation: Codeunit "Playbook Confirmation ori";
    begin
        Confirmation.CloseIfExpired(Wait);
    end;
}
