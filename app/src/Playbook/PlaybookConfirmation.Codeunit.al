namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;
using System.Security.AccessControl;

/// <summary>The single policy and transaction boundary for all confirmation answers.</summary>
codeunit 10035116 "Playbook Confirmation ori"
{
    Access = Internal;
    Permissions = tabledata "Playbook Wait ori" = RIMD,
                  tabledata "Playbook Instance ori" = RM,
                  tabledata User = r,
                  tabledata "Playbook Confirm File ori" = RIMD;

    var
        UnknownErr: Label 'The run is unknown or is not waiting for confirmation.', Comment = 'is-IS=Keyrslan er óþekkt eða bíður ekki staðfestingar.';
        ContextErr: Label 'Call Orchestrator.Playbook.Resume directly, not through a playbook step, queue or background job.', Comment = 'is-IS=Kallaðu beint á Orchestrator.Playbook.Resume, ekki í gegnum keðjuskref, biðröð eða bakgrunnsverk.';
        ChangedErr: Label 'The playbook changed while waiting. Confirm is refused; reject the run or let it expire.', Comment = 'is-IS=Keðjan breyttist meðan beðið var. Staðfestingu er hafnað; hafnaðu keyrslunni eða láttu hana renna út.';
        ExpiredErr: Label 'The confirmation expired at %1. No later step was run.', Comment = '%1 = expiration time as YYYY-MM-DD HH:mm UTC, is-IS=Staðfestingin rann út %1. Ekkert síðara skref var keyrt.';
        DecisionErr: Label 'decision must be confirm or reject; no default is allowed.', Comment = 'is-IS=decision verður að vera confirm eða reject; ekkert sjálfgefið gildi er leyft.';
        NoJobErr: Label 'You cannot create a background job. The run is still waiting; call again with background false.', Comment = 'is-IS=Þú getur ekki stofnað bakgrunnsverk. Keyrslan bíður enn; kallaðu aftur með background false.';
        HoursErr: Label 'Confirmation expiry must be between 1 and 720 hours (30 days).', Comment = 'is-IS=Gildistími staðfestingar verður að vera frá 1 til 720 klukkustunda (30 daga).';
        RejectedTxt: Label 'The run was rejected. %1', Comment = '%1 = reason, is-IS=Keyrslunni var hafnað. %1';
        InlineTxt: Label 'You cannot create background jobs. The confirmed run will continue in this session.', Comment = 'is-IS=Þú getur ekki stofnað bakgrunnsverk. Staðfesta keyrslan heldur áfram í þessari setu.';
        AnsweredErr: Label 'The run has already been answered. Refresh the page to see its status.', Comment = 'is-IS=Keyrslunni hefur þegar verið svarað. Endurnýjaðu síðuna til að sjá stöðu hennar.';
        NoRightErr: Label 'You may not answer a run that another user started. The permission set Bifrost Confirm Prepared Runs is needed to confirm it.', Comment = 'is-IS=Þú mátt ekki svara keyrslu sem annar notandi ræsti. Heimildasamstæðuna Bifröst staðfesta tilbúnar keyrslur þarf til að staðfesta hana.';
        OtherStarterQst: Label '%1 started this run. If you confirm, the rest of the run uses your permissions, not the permissions of the user who started it. Do you want to confirm?', Comment = '%1 = name of the user who started the run, is-IS=%1 ræsti þessa keyrslu. Ef þú staðfestir notar afgangur keyrslunnar þínar heimildir en ekki heimildir þess sem ræsti hana. Viltu staðfesta?';
        SessionRunTxt: Label 'Copying data cannot run in a background job while setup mode is on. The confirmed run will continue in this session.', Comment = 'is-IS=Ekki er hægt að afrita gögn í bakgrunnsverki meðan kveikt er á uppsetningarham. Staðfesta keyrslan heldur áfram í þessari setu.';
        SessionOnlyErr: Label 'Copying data cannot run in a background job while setup mode is on. The run is still waiting.', Comment = 'is-IS=Ekki er hægt að afrita gögn í bakgrunnsverki meðan kveikt er á uppsetningarham. Keyrslan bíður enn.';
        UpdateContextErr: Label 'Call Orchestrator.Playbook.UpdateRun directly, not through a playbook step, queue or background job.', Comment = 'is-IS=Kallaðu beint á Orchestrator.Playbook.UpdateRun, ekki í gegnum keðjuskref, biðröð eða bakgrunnsverk.';
        UpdateChangedErr: Label 'The playbook changed while waiting, so the run cannot be confirmed and its lines cannot be changed. Reject the run or let it expire.', Comment = 'is-IS=Keðjan breyttist meðan beðið var. Því er hvorki hægt að staðfesta keyrsluna né breyta línum hennar. Hafnaðu keyrslunni eða láttu hana renna út.';
        UpdateRightErr: Label 'You may not change the lines of a run that another user started. The permission set Bifrost Confirm Prepared Runs is needed.', Comment = 'is-IS=Þú mátt ekki breyta línum keyrslu sem annar notandi ræsti. Heimildasamstæðuna Bifröst staðfesta tilbúnar keyrslur þarf til þess.';
        NoLinesToShowErr: Label 'This run has no prepared lines that you can change.', Comment = 'is-IS=Þessi keyrsla er ekki með tilbúnar línur sem þú getur breytt.';
        NewerLinesTxt: Label 'Someone else changed the lines while the page was open, so nothing was saved. The page now shows the newest saved lines with your changes on top. Check the lines and choose OK again.', Comment = 'is-IS=Annar notandi breytti línunum meðan síðan var opin og því var ekkert vistað. Síðan sýnir nú nýjustu vistuðu línurnar með þínum breytingum ofan á. Yfirfarðu línurnar og veldu aftur Í lagi.';
        SharedChangesTxt: Label '%1 You both changed these values: %2. Your values are shown and replace the other ones when you choose OK.', Comment = '%1 = the sentences about the newest lines, %2 = the lines with the names of the properties, is-IS=%1 Þið breyttuð bæði þessum gildum: %2. Þín gildi sjást og koma í stað hinna þegar þú velur Í lagi.';
        ConfirmedNoteTxt: Label 'Confirmed by %1 at %2. The run was started by %3.', Comment = '%1 = confirming user, %2 = time, %3 = starting user, is-IS=Staðfest af %1 %2. Keyrslan var ræst af %3.';

    var
        SaveStep: Record "Playbook Step ori";
        Question: Codeunit "Playbook Question ori";
        EditLines: Codeunit "Playbook Edit Lines ori";
        SaveInstanceId: Guid;
        SaveState: JsonObject;
        ShownPreparedAt: DateTime;
        SessionRefused: Boolean;

    trigger OnRun()
    begin
        SaveCore(SaveInstanceId, SaveStep, SaveState);
    end;

    /// <summary>Isolates file transfer so every failed move rolls back and closes the run as Failed.</summary>
    internal procedure Save(InstanceId: Guid; Step: Record "Playbook Step ori"; State: JsonObject)
    var
        WaitMgt: Codeunit "Playbook Wait Mgt ori";
        FailureText: Text;
    begin
        SaveInstanceId := InstanceId;
        SaveStep := Step;
        SaveState := State;
        Commit();
        if not Run() then begin
            FailureText := GetLastErrorText();
            WaitMgt.CloseAfterError(InstanceId, FailureText);
        end;
    end;

    /// <summary>Saves one confirmation on the existing Wait record; the runner's Codeunit.Run scope rolls back a failed move.</summary>
    local procedure SaveCore(InstanceId: Guid; Step: Record "Playbook Step ori"; State: JsonObject)
    var
        Wait: Record "Playbook Wait ori";
        Instance: Record "Playbook Instance ori";
        WaitMgt: Codeunit "Playbook Wait Mgt ori";
        Files: Codeunit "Playbook Confirm Files ori";
        HeaderStamp: Codeunit "Playbook Header Stamp ori";
    begin
        if not (Step."Confirmation Hours" in [1 .. 720]) then
            Error(HoursErr);
        WaitMgt.Release(InstanceId);
        if Step."Editable File" = '' then begin
            if EditLines.GetWithoutListError(Step) <> '' then
                Error(EditLines.GetWithoutListError(Step));
            Files.HoldFiles(InstanceId, Step."Confirmation Files");
        end else
            // The editable file is held like the others, once also when Confirmation Files names it too.
            if Step."Confirmation Files".Trim() = '' then
                Files.HoldFiles(InstanceId, Step."Editable File")
            else
                Files.HoldFiles(InstanceId, Step."Confirmation Files" + ',' + Step."Editable File");
        Wait.Init();
        Wait."Instance ID" := InstanceId;
        Wait."Playbook Code" := Step."Playbook Code";
        Wait."Step No." := Step."Step No.";
        Wait.Phase := Wait.Phase::Confirmation;
        Wait."User Security ID" := UserSecurityId();
        Wait."Language ID" := GlobalLanguage();
        Wait."First Attempt At" := CurrentDateTime();
        Wait."Confirmation Expires At" := CurrentDateTime() + Step."Confirmation Hours" * 3600000L;
        Wait."Confirmation Title" := CopyStr(FillText(Step, Step."Confirmation Title"), 1, MaxStrLen(Wait."Confirmation Title"));
        Wait."Confirmation Text" := CopyStr(FillText(Step, Step."Confirmation Text"), 1, MaxStrLen(Wait."Confirmation Text"));
        Wait.Fingerprint := WaitMgt.GetFingerprint(Step."Playbook Code");
        Question.AddQuestion(Step, CopyStr(FillText(Step, Step."Answer Label"), 1, 2048), State);
        if EditLines.StepHasList(Step) then begin
            // The version goes on through the whole run, so that it never names the list of an earlier step.
            Instance.Get(InstanceId);
            Instance."List Version" += 1;
            EditLines.AddList(Step, InstanceId, Instance."List Version", State);
            Instance.Modify();
            LogList(InstanceId, Step."Step No.", State);
        end;
        Wait.SetState(State);
        Wait.Insert();
        WaitMgt.UpdateInstance(Wait, State, "Playbook Inst. Status ori"::"Waiting for Confirmation", 0DT);
        HeaderStamp.StampAndCommit(Wait."Playbook Code");
    end;

    local procedure FillText(Step: Record "Playbook Step ori"; Value: Text): Text
    var
        Runner: Codeunit "Playbook Runner ori";
    begin
        if Value = '' then
            exit('');
        Step."Error Text" := CopyStr(Value, 1, MaxStrLen(Step."Error Text"));
        exit(Runner.BuildStopText(Step));
    end;

    /// <summary>
    /// The one rule for who may answer. The starter may always answer. Another user needs a BC page and the right to
    /// confirm (confirm or reject) or the right to reject (reject only).
    /// </summary>
    internal procedure CanAnswer(Instance: Record "Playbook Instance ori"; Decision: Text; FromPage: Boolean): Boolean
    var
        ConfirmRight: Record "Playbook Confirm Right ori";
        RejectRight: Record "Playbook Reject Right ori";
    begin
        if Instance."Initiated By" = UserSecurityId() then
            exit(true);
        if not FromPage then
            exit(false);
        if ConfirmRight.ReadPermission() then
            exit(true);
        exit((Decision = 'reject') and RejectRight.ReadPermission());
    end;

    /// <summary>Marks the live confirmation waits the signed-in user may confirm and returns their number.</summary>
    internal procedure MarkRunsToConfirm(var Instance: Record "Playbook Instance ori") Total: Integer
    var
        Wait: Record "Playbook Wait ori";
    begin
        if not Instance.ReadPermission() then
            exit;
        Wait.SetLoadFields("Instance ID");
        Wait.SetRange(Phase, Wait.Phase::Confirmation);
        Wait.SetFilter("Confirmation Expires At", '>%1', CurrentDateTime());
        if Wait.FindSet() then
            repeat
                if Instance.Get(Wait."Instance ID") then
                    if CanAnswer(Instance, 'confirm', true) then begin
                        Instance.Mark(true);
                        Total += 1;
                    end;
            until Wait.Next() = 0;
    end;

    /// <summary>The user name of a run's starter or answerer; empty when it cannot be read.</summary>
    internal procedure GetUserName(UserId: Guid): Text
    var
        User: Record User;
    begin
        if IsNullGuid(UserId) then
            exit('');
        User.SetLoadFields("User Name");
        if User.Get(UserId) then
            exit(User."User Name");
        exit('');
    end;

    /// <summary>The answer to the question of the step, as sent; call before Answer.</summary>
    internal procedure SetAnswer(NewAnswer: JsonToken)
    begin
        Question.SetAnswer(NewAnswer);
    end;

    /// <summary>The version of the editable list the caller has seen, as sent; call before Answer or UpdateLines.</summary>
    internal procedure SetVersion(NewVersion: JsonToken)
    begin
        EditLines.SetVersion(NewVersion);
    end;

    /// <summary>True when the last refusal was about the version or the lines; then the parameter, what was expected and what to do next.</summary>
    internal procedure GetListRefusal(var Parameter: Text; var Expected: Text; var NextStep: Text): Boolean
    begin
        exit(EditLines.GetRefusalDetails(Parameter, Expected, NextStep));
    end;

    /// <summary>True when the last refusal was about the answer to the question; then what was expected and what to do next.</summary>
    internal procedure GetAnswerRefusal(var Expected: Text; var NextStep: Text): Boolean
    begin
        exit(Question.GetRefusalDetails(Expected, NextStep));
    end;

    /// <summary>Locks the saved state and decides exactly once. Refusals do not alter the wait except expiry.</summary>
    internal procedure Answer(InstanceId: Guid; Decision: Text; Reason: Text; Background: Boolean; FromPage: Boolean; var Refusal: Text): Boolean
    var
        Wait: Record "Playbook Wait ori";
        Instance: Record "Playbook Instance ori";
        WaitMgt: Codeunit "Playbook Wait Mgt ori";
        Workspace: Codeunit "Playbook Workspace ori";
        Files: Codeunit "Playbook Confirm Files ori";
        Runner: Codeunit "Playbook Runner ori";
        HeaderStamp: Codeunit "Playbook Header Stamp ori";
        State: JsonObject;
        NeedsSession: Boolean;
    begin
        Refusal := '';
        SessionRefused := false;
        EditLines.ClearRefusal();
        if not (Decision in ['confirm', 'reject']) then begin
            Refusal := DecisionErr;
            exit(false);
        end;
        if Workspace.IsInsideStep() or (CurrentClientType() = ClientType::Background) then begin
            Refusal := ContextErr;
            exit(false);
        end;
        // Asked before the wait is locked: the question is a message dispatch, which may commit.
        if Background and (Decision = 'confirm') then
            NeedsSession := MustContinueInSession(InstanceId, FromPage);
        Wait.ReadIsolation := IsolationLevel::UpdLock;
        if not Wait.Get(InstanceId) then begin
            // The other answer has ended the run and removed its wait.
            Refusal := UnknownErr;
            if Instance.Get(InstanceId) then
                if (Instance."Answered At" <> 0DT) and CanAnswer(Instance, Decision, FromPage) then
                    Refusal := AnsweredErr;
            exit(false);
        end;
        Instance.Get(InstanceId);
        if not CanAnswer(Instance, Decision, FromPage) then begin
            if FromPage then
                Refusal := NoRightErr
            else
                Refusal := UnknownErr;
            exit(false);
        end;
        if Wait.Phase <> Wait.Phase::Confirmation then begin
            if Instance."Answered At" <> 0DT then
                Refusal := AnsweredErr
            else
                Refusal := UnknownErr;
            exit(false);
        end;
        // A page that still shows an earlier confirmation step must not answer a later one that nobody has seen on it.
        if (ShownPreparedAt <> 0DT) and (ShownPreparedAt <> Wait."First Attempt At") then begin
            Refusal := AnsweredErr;
            exit(false);
        end;
        if CloseIfExpired(Wait) then begin
            Refusal := ExpiredText(Wait."Confirmation Expires At");
            exit(false);
        end;
        if Decision = 'confirm' then begin
            if Wait.Fingerprint <> WaitMgt.GetFingerprint(Wait."Playbook Code") then begin
                Refusal := ChangedErr;
                exit(false);
            end;
            if Background and not WaitMgt.CanBookJob() then begin
                Refusal := NoJobErr;
                exit(false);
            end;
            if Background and NeedsSession then begin
                SessionRefused := true;
                Refusal := SessionOnlyErr;
                exit(false);
            end;
        end;
        // #559: the last check before the first write, so a refused answer leaves the run as it was.
        State := Wait.GetState();
        if not EditLines.CheckAnswerVersion(State, Decision = 'reject', Refusal) then
            exit(false);
        if not Question.CheckAnswer(State, Decision = 'reject', Refusal) then
            exit(false);
        Instance."Answered By" := UserSecurityId();
        Instance."Answered At" := CurrentDateTime();
        Instance."Answer Reason" := CopyStr(Reason, 1, MaxStrLen(Instance."Answer Reason"));
        if FromPage then
            Instance."Answer Source" := 'Run log'
        else
            Instance."Answer Source" := 'Message type';
        Instance.Modify();
        if Decision = 'reject' then begin
            WaitMgt.CloseRun(Wait, "Playbook Inst. Status ori"::Rejected, StrSubstNo(RejectedTxt, Reason));
            HeaderStamp.StampAndCommit(Wait."Playbook Code");
            exit(true);
        end;
        Question.StoreAnswer(Wait."Step No.", State);
        LogConfirmation(Instance, Wait."Step No.", State);
        Files.ApplyEdits(InstanceId, State);
        EditLines.StoreList(Wait."Step No.", State);
        Files.ReturnFiles(InstanceId, State);
        Wait.SetState(State);
        // The rest of the run, in this session or in its job, belongs to the user who confirmed.
        Wait."User Security ID" := UserSecurityId();
        if Background then begin
            WaitMgt.BookJob(Wait, 0);
            Wait.Phase := Wait.Phase::"Confirmation Queued";
        end else begin
            WaitMgt.SetClaim(Wait);
            Wait.Phase := Wait.Phase::"Confirmation Claimed";
        end;
        Wait.Modify();
        WaitMgt.UpdateInstance(Wait, State, "Playbook Inst. Status ori"::Running, 0DT);
        HeaderStamp.StampAndCommit(Wait."Playbook Code");
        if not Background then begin
            Runner.SetupResumedRun(InstanceId, false);
            if not Runner.Run() then
                WaitMgt.CloseAfterError(InstanceId, GetLastErrorText());
        end;
        exit(true);
    end;

    /// <summary>
    /// Changes lines in the editable list of a waiting run, all or nothing, and gives the list a new version. The run keeps
    /// waiting, and the time when it expires stays. The version the caller has seen comes from SetVersion.
    /// </summary>
    /// <param name="InstanceId">The run.</param>
    /// <param name="Changes">The changed lines.</param>
    /// <param name="FromPage">True from the run pages, where another user with the confirm right may change the lines.</param>
    /// <param name="NewVersion">Receives the version after the update.</param>
    /// <param name="ChangedLines">Receives the number of lines with a changed value.</param>
    /// <param name="Refusal">Receives why the update is refused.</param>
    internal procedure UpdateLines(InstanceId: Guid; Changes: JsonToken; FromPage: Boolean; var NewVersion: Integer; var ChangedLines: Integer; var Refusal: Text): Boolean
    var
        Remove: JsonToken;
        RemovedLines: Integer;
        Remaining: Integer;
    begin
        exit(UpdateRun(InstanceId, true, Changes, false, Remove, FromPage, NewVersion, ChangedLines, RemovedLines, Remaining, Refusal));
    end;

    /// <summary>UpdateLines with the complete list of removed lines; also answers how many are out and left.</summary>
    internal procedure UpdateRun(InstanceId: Guid; HasChanges: Boolean; Changes: JsonToken; HasRemove: Boolean; Remove: JsonToken; FromPage: Boolean; var NewVersion: Integer; var ChangedLines: Integer; var RemovedLines: Integer; var Remaining: Integer; var Refusal: Text): Boolean
    var
        Wait: Record "Playbook Wait ori";
        Instance: Record "Playbook Instance ori";
        Workspace: Codeunit "Playbook Workspace ori";
        State: JsonObject;
        Changed: Boolean;
    begin
        Refusal := '';
        EditLines.ClearRefusal();
        if Workspace.IsInsideStep() or (CurrentClientType() = ClientType::Background) then begin
            Refusal := UpdateContextErr;
            exit(false);
        end;
        // The same row lock as an answer, so an update and a confirmation never both go through.
        Wait.ReadIsolation := IsolationLevel::UpdLock;
        if not Wait.Get(InstanceId) then begin
            Refusal := UnknownErr;
            if Instance.Get(InstanceId) then
                if (Instance."Answered At" <> 0DT) and CanAnswer(Instance, 'confirm', FromPage) then
                    Refusal := AnsweredErr;
            exit(false);
        end;
        Instance.Get(InstanceId);
        Refusal := GetUpdateRefusal(Wait, Instance, FromPage);
        if Refusal <> '' then
            exit(false);
        State := Wait.GetState();
        if not EditLines.ApplyUpdate(State, HasChanges, Changes, HasRemove, Remove, ChangedLines, Changed, Refusal) then
            exit(false);
        NewVersion := EditLines.GetVersion(State);
        EditLines.GetCounts(State, RemovedLines, Remaining);
        if Changed then begin
            Wait.SetState(State);
            Wait.Modify();
            Instance."List Version" := NewVersion;
            Instance.Modify();
            LogList(InstanceId, Wait."Step No.", State);
        end;
        Commit();
        exit(true);
    end;

    local procedure GetUpdateRefusal(Wait: Record "Playbook Wait ori"; Instance: Record "Playbook Instance ori"; FromPage: Boolean): Text
    var
        WaitMgt: Codeunit "Playbook Wait Mgt ori";
    begin
        if not CanAnswer(Instance, 'confirm', FromPage) then begin
            if FromPage then
                exit(UpdateRightErr);
            exit(UnknownErr);
        end;
        if Wait.Phase <> Wait.Phase::Confirmation then begin
            if Instance."Answered At" <> 0DT then
                exit(AnsweredErr);
            exit(UnknownErr);
        end;
        if (ShownPreparedAt <> 0DT) and (ShownPreparedAt <> Wait."First Attempt At") then
            exit(AnsweredErr);
        // A refusal changes nothing: Resume and the expiry check close the run, not an update.
        if CurrentDateTime() >= Wait."Confirmation Expires At" then
            exit(ExpiredText(Wait."Confirmation Expires At"));
        if Wait.Fingerprint <> WaitMgt.GetFingerprint(Wait."Playbook Code") then
            exit(UpdateChangedErr);
        exit('');
    end;

    /// <summary>The log row of the waiting step: the original list in Request Sent and every change in Response Received.</summary>
    local procedure LogList(InstanceId: Guid; StepNo: Integer; State: JsonObject)
    var
        LogMgt: Codeunit "Playbook Log Mgt ori";
    begin
        LogMgt.LogStep(InstanceId, StepNo, 0, Enum::"Message Type ori".FromInteger(0), EditLines.GetRequestLogText(State),
            EditLines.GetResponseLogText(State, ''), 0, "Playbook Inst. Status ori"::"Waiting for Confirmation", '', '', '');
    end;

    local procedure LogConfirmation(Instance: Record "Playbook Instance ori"; StepNo: Integer; State: JsonObject)
    var
        LogMgt: Codeunit "Playbook Log Mgt ori";
        Note: Text;
    begin
        Note := StrSubstNo(ConfirmedNoteTxt, GetUserName(Instance."Answered By"), Instance."Answered At", GetUserName(Instance."Initiated By"));
        LogMgt.LogStep(Instance.ID, StepNo, 0, Enum::"Message Type ori".FromInteger(0), EditLines.GetRequestLogText(State),
            EditLines.GetResponseLogText(State, Question.GetLogText()), 0, "Playbook Inst. Status ori"::Completed, '', '', '', Note);
    end;

    /// <summary>Closes an expired confirmation while holding the same row lock used for an answer.</summary>
    internal procedure CloseIfExpired(var Wait: Record "Playbook Wait ori"): Boolean
    var
        WaitMgt: Codeunit "Playbook Wait Mgt ori";
        HeaderStamp: Codeunit "Playbook Header Stamp ori";
    begin
        if Wait.Phase <> Wait.Phase::Confirmation then
            exit(false);
        if CurrentDateTime() < Wait."Confirmation Expires At" then
            exit(false);
        WaitMgt.CloseRun(Wait, "Playbook Inst. Status ori"::Cancelled, ExpiredText(Wait."Confirmation Expires At"));
        HeaderStamp.StampAndCommit(Wait."Playbook Code");
        exit(true);
    end;

    /// <summary>
    /// The expiry sentence, with the time as "YYYY-MM-DD HH:mm UTC" so that it reads the same whatever
    /// regional format the session has. Seconds are cut off.
    /// </summary>
    internal procedure ExpiredText(ExpiresAt: DateTime): Text
    var
        XmlValue: Text;
    begin
        XmlValue := Format(ExpiresAt, 0, 9); // UTC: yyyy-MM-ddTHH:mm:ss[.fff]Z
        exit(StrSubstNo(ExpiredErr, CopyStr(XmlValue, 1, 10) + ' ' + CopyStr(XmlValue, 12, 5) + ' UTC'));
    end;

    /// <summary>Page actions share the answer policy, prefer a job, and explain an inline fallback.</summary>
    internal procedure AnswerFromPage(InstanceId: Guid; Decision: Text; PreparedAt: DateTime)
    var
        Instance: Record "Playbook Instance ori";
        WaitMgt: Codeunit "Playbook Wait Mgt ori";
        Background: Boolean;
        Refusal: Text;
    begin
        if (Decision = 'confirm') and IsWaiting(InstanceId) then
            if Instance.Get(InstanceId) then
                if (Instance."Initiated By" <> UserSecurityId()) and CanAnswer(Instance, Decision, true) then
                    if not Confirm(OtherStarterQst, false, GetUserName(Instance."Initiated By")) then
                        exit;
        ShownPreparedAt := PreparedAt;
        if Decision = 'confirm' then begin
            if not ReviewLines(InstanceId) then
                exit;
            if not AskQuestion(InstanceId) then
                exit;
        end;
        Background := (Decision = 'confirm') and WaitMgt.CanBookJob();
        if (Decision = 'confirm') and not Background then
            Message(InlineTxt);
        if Background then
            if MustContinueInSession(InstanceId, true) then begin
                Background := false;
                Message(SessionRunTxt);
            end;
        if not Answer(InstanceId, Decision, '', Background, true, Refusal) then
            Error(Refusal);
    end;

    /// <summary>
    /// Shows the question of the step the page showed. False when the user cancels. A run that cannot be confirmed now is not
    /// asked about: Answer then gives the reason.
    /// </summary>
    local procedure AskQuestion(InstanceId: Guid): Boolean
    var
        Wait: Record "Playbook Wait ori";
        SavedQuestion: JsonObject;
    begin
        if not CanConfirmNow(InstanceId, Wait) then
            exit(true);
        if not Question.GetQuestion(Wait.GetState(), SavedQuestion) then
            exit(true);
        // The answer belongs to this question, also when the page did not say which step it showed.
        ShownPreparedAt := Wait."First Attempt At";
        exit(Question.Ask(SavedQuestion, Wait."Confirmation Title"));
    end;

    /// <summary>True when the signed-in user may confirm the step the page showed, and it has not expired.</summary>
    local procedure CanConfirmNow(InstanceId: Guid; var Wait: Record "Playbook Wait ori"): Boolean
    var
        Instance: Record "Playbook Instance ori";
    begin
        if not Wait.Get(InstanceId) or not Instance.Get(InstanceId) then
            exit(false);
        if (Wait.Phase <> Wait.Phase::Confirmation) or (CurrentDateTime() >= Wait."Confirmation Expires At") then
            exit(false);
        if (ShownPreparedAt <> 0DT) and (ShownPreparedAt <> Wait."First Attempt At") then
            exit(false);
        exit(CanAnswer(Instance, 'confirm', true));
    end;

    /// <summary>
    /// Shows the prepared lines before a confirmation. OK saves the edits as one update, and the run is then confirmed at the
    /// version the page showed. False when the user cancels. A run without an editable list, or one that cannot be
    /// confirmed now, shows nothing: Answer then gives the reason.
    /// When someone else saved the lines while the page was open, it opens again with the newest lines and the edits on top.
    /// </summary>
    local procedure ReviewLines(InstanceId: Guid): Boolean
    var
        Wait: Record "Playbook Wait ori";
        WaitMgt: Codeunit "Playbook Wait Mgt ori";
        State: JsonObject;
        Changes: JsonArray;
        Remove: JsonArray;
        TakenOut: List of [Integer];
        PutBack: List of [Integer];
        RemovalChanged: Boolean;
        NewVersion: Integer;
        ChangedLines: Integer;
        RemovedLines: Integer;
        Remaining: Integer;
        Notice: Text;
        Refusal: Text;
        Saved: Boolean;
    begin
        if not CanConfirmNow(InstanceId, Wait) then
            exit(true);
        State := Wait.GetState();
        if not EditLines.HasList(State) then
            exit(true);
        if Wait.Fingerprint <> WaitMgt.GetFingerprint(Wait."Playbook Code") then
            exit(true);
        // The lines belong to this step, also when the page did not say which step it showed.
        ShownPreparedAt := Wait."First Attempt At";
        repeat
            if not ShowLines(Wait."Confirmation Title", State, Notice, Changes, TakenOut, PutBack, Remove, RemovalChanged) then
                exit(false);
            NewVersion := EditLines.GetVersion(State);
            EditLines.SetVersion(NewVersion);
            Saved := (Changes.Count() = 0) and not RemovalChanged;
            if not Saved then
                Saved := UpdateRun(InstanceId, Changes.Count() > 0, Changes.AsToken(), RemovalChanged, Remove.AsToken(), true, NewVersion, ChangedLines, RemovedLines, Remaining, Refusal);
            if not Saved then begin
                // Only newer lines can be corrected on the page. After the other refusals nothing can be saved any more.
                if not EditLines.IsVersionRefusal() then
                    Error(Refusal);
                Notice := ReadNewerLines(InstanceId, Changes, State);
            end;
        until Saved;
        EditLines.SetVersion(NewVersion);
        exit(true);
    end;

    /// <summary>Opens the page. Changes are the edits to put on top of the saved lines, and receives the edits after OK. False on Cancel.</summary>
    local procedure ShowLines(Title: Text; State: JsonObject; Notice: Text; var Changes: JsonArray; var TakenOut: List of [Integer]; var PutBack: List of [Integer]; var Remove: JsonArray; var RemovalChanged: Boolean): Boolean
    var
        PreparedLines: Page "Playbook Prepared Lines ori";
    begin
        PreparedLines.SetList(Title, EditLines.GetPageList(State));
        if Notice <> '' then begin
            PreparedLines.SetEdits(Changes, Notice);
            PreparedLines.SetRemovals(TakenOut, PutBack);
        end;
        PreparedLines.LookupMode(true);
        if PreparedLines.RunModal() <> Action::LookupOK then
            exit(false);
        Changes := PreparedLines.GetChanges();
        RemovalChanged := PreparedLines.GetRemovals(TakenOut, PutBack, Remove);
        exit(true);
    end;

    /// <summary>
    /// Replaces State with the newest saved state after UpdateLines refused the version, and gives the notice for the page.
    /// UpdateLines still holds the row lock, so this is the state it refused. The lock is released here, before the page opens.
    /// </summary>
    local procedure ReadNewerLines(InstanceId: Guid; Changes: JsonArray; var State: JsonObject): Text
    var
        Wait: Record "Playbook Wait ori";
        ShownState: JsonObject;
        SharedChanges: Text;
    begin
        ShownState := State;
        Wait.ReadIsolation := IsolationLevel::UpdLock;
        Wait.Get(InstanceId);
        State := Wait.GetState();
        Commit();
        SharedChanges := EditLines.GetSharedChanges(ShownState, State, Changes);
        if SharedChanges = '' then
            exit(NewerLinesTxt);
        exit(StrSubstNo(SharedChangesTxt, NewerLinesTxt, SharedChanges));
    end;

    /// <summary>True when the signed-in user can open the prepared lines of the run now.</summary>
    /// <param name="InstanceId">The run.</param>
    internal procedure CanOpenLines(InstanceId: Guid): Boolean
    var
        Wait: Record "Playbook Wait ori";
    begin
        if not CanConfirmNow(InstanceId, Wait) then
            exit(false);
        exit(EditLines.HasList(Wait.GetState()));
    end;

    /// <summary>Opens the prepared lines from a run page. OK saves the edits as one update; the run keeps waiting.</summary>
    /// <param name="InstanceId">The run.</param>
    /// <param name="PreparedAt">When the step the page shows was prepared.</param>
    internal procedure OpenLines(InstanceId: Guid; PreparedAt: DateTime)
    var
        Wait: Record "Playbook Wait ori";
        WaitMgt: Codeunit "Playbook Wait Mgt ori";
    begin
        ShownPreparedAt := PreparedAt;
        if not CanOpenLines(InstanceId) then
            Error(NoLinesToShowErr);
        Wait.Get(InstanceId);
        if Wait.Fingerprint <> WaitMgt.GetFingerprint(Wait."Playbook Code") then
            Error(UpdateChangedErr);
        ReviewLines(InstanceId);
    end;

    /// <summary>True when the last refusal of Answer was that the run cannot continue in a background job.</summary>
    internal procedure IsSessionRefusal(): Boolean
    begin
        exit(SessionRefused);
    end;

    /// <summary>
    /// True when a confirmed run must not continue in a job: a copy mapping step can follow the confirmation and setup
    /// mode is on, or cannot be read, for the playbook source and the user who confirms. The copy engine refuses such a
    /// step in a background session. The page actions and Resume both ask here.
    /// </summary>
    local procedure MustContinueInSession(InstanceId: Guid; FromPage: Boolean): Boolean
    var
        Wait: Record "Playbook Wait ori";
        Instance: Record "Playbook Instance ori";
        WaitMgt: Codeunit "Playbook Wait Mgt ori";
        State: JsonObject;
        SeenPlaybooks: List of [Code[20]];
    begin
        if not WaitMgt.CanBookJob() then
            exit(false);
        if not Wait.Get(InstanceId) then
            exit(false);
        if Wait.Phase <> Wait.Phase::Confirmation then
            exit(false);
        if not Instance.Get(InstanceId) then
            exit(false);
        if not CanAnswer(Instance, 'confirm', FromPage) then
            exit(false);
        State := Wait.GetState();
        if not CanReachCopyStep(Wait."Playbook Code", State.GetInteger('confirmationNextStep'), SeenPlaybooks) then
            exit(false);
        exit(SetupModeMayBeActive());
    end;

    /// <summary>
    /// Walks every step that can follow StartStepNo, over both links, up to the next confirmation. Start conditions are
    /// not evaluated. A called playbook whose code is only known when the run gets there counts as copying.
    /// </summary>
    local procedure CanReachCopyStep(PlaybookCode: Code[20]; StartStepNo: Integer; var SeenPlaybooks: List of [Code[20]]): Boolean
    var
        Step: Record "Playbook Step ori";
        Pending: List of [Integer];
        SeenSteps: List of [Integer];
        StepNo: Integer;
        Index: Integer;
    begin
        Index := 0;
        Pending.Add(StartStepNo);
        while Index < Pending.Count() do begin
            Index += 1;
            StepNo := Pending.Get(Index);
            if (StepNo > 0) and not SeenSteps.Contains(StepNo) then begin
                SeenSteps.Add(StepNo);
                if Step.Get(PlaybookCode, StepNo) then
                    if Step.Disabled then
                        Pending.Add(Step."Next Step No. (Success)")
                    else
                        if Step."Step Kind" <> Step."Step Kind"::WaitForConfirmation then begin
                            if Step."Step Kind" = Step."Step Kind"::Message then
                                case Step."Message Type" of
                                    "Message Type ori"::"Orchestrator.CopyMapping.Run",
                                    "Message Type ori"::"Orchestrator.CopyMapping.Preview":
                                        exit(true);
                                    "Message Type ori"::"Orchestrator.Playbook.Run":
                                        if CanChildReachCopyStep(Step, SeenPlaybooks) then
                                            exit(true);
                                end;
                            Pending.Add(Step."Next Step No. (Success)");
                            Pending.Add(Step."Next Step No. (Failure)");
                            Pending.Add(Step."Page Through Step No.");
                        end;
            end;
        end;
        exit(false);
    end;

    local procedure CanChildReachCopyStep(Step: Record "Playbook Step ori"; var SeenPlaybooks: List of [Code[20]]): Boolean
    var
        ChildStep: Record "Playbook Step ori";
        ReadCheck: Codeunit "Playbook Read Check ori";
        ChildCode: Code[20];
    begin
        if not ReadCheck.GetChildCode(Step, ChildCode) then
            exit(true);
        if SeenPlaybooks.Contains(ChildCode) then
            exit(false);
        SeenPlaybooks.Add(ChildCode);
        ChildStep.SetRange("Playbook Code", ChildCode);
        if not ChildStep.FindFirst() then
            exit(false);
        exit(CanReachCopyStep(ChildCode, ChildStep."Step No.", SeenPlaybooks));
    end;

    /// <summary>
    /// Setup mode is per user and message source, and a page has no running message, so the question is sent the way a
    /// step is sent. An answer that cannot be read counts as on: continuing in the session is always possible.
    /// </summary>
    local procedure SetupModeMayBeActive(): Boolean
    var
        Executor: Codeunit "Playbook Step Executor ori";
        Response: JsonObject;
        Token: JsonToken;
        ResponseText: Text;
        ErrorText: Text;
    begin
        Commit();
        if not Executor.Execute("Message Type ori"::"Help.WhoAmI.Get", '', '', ResponseText, ErrorText) then
            exit(true);
        if not Response.ReadFrom(ResponseText) then
            exit(true);
        if not Response.SelectToken('setupMode.active', Token) then
            exit(true);
        exit(Token.AsValue().AsBoolean());
    end;

    local procedure IsWaiting(InstanceId: Guid): Boolean
    var
        Wait: Record "Playbook Wait ori";
    begin
        if not Wait.Get(InstanceId) then
            exit(false);
        exit(Wait.Phase = Wait.Phase::Confirmation);
    end;

    /// <summary>Metadata only for BC run pages, including users who may reject another starter's run.</summary>
    internal procedure CopyFileMetadata(Id: Guid; var TempFile: Record "Playbook Confirm File ori" temporary)
    var
        File: Record "Playbook Confirm File ori";
    begin
        File.SetRange("Instance ID", Id);
        File.SetLoadFields("Instance ID", "Sequence No.", "File Name", "Content Type", Size, "Row Count");
        if File.FindSet() then
            repeat
                TempFile.Init();
                TempFile."Instance ID" := Id;
                TempFile."Sequence No." := File."Sequence No.";
                TempFile."File Name" := File."File Name";
                TempFile."Content Type" := File."Content Type";
                TempFile.Size := File.Size;
                TempFile."Row Count" := File."Row Count";
                TempFile.Insert();
            until File.Next() = 0;
    end;

    /// <summary>Shared confirmation text for the run pages; the masked workspace only for those who may confirm.</summary>
    internal procedure GetPageDetails(Id: Guid; var Title: Text; var Body: Text; var Expiry: DateTime; var WorkspaceText: Text; var PreparedAt: DateTime)
    var
        Wait: Record "Playbook Wait ori";
        Instance: Record "Playbook Instance ori";
        LogMgt: Codeunit "Playbook Log Mgt ori";
        State: JsonObject;
    begin
        Clear(Title);
        Clear(Body);
        Clear(Expiry);
        Clear(WorkspaceText);
        Clear(PreparedAt);
        if not Wait.Get(Id) then
            exit;
        if Wait.Phase <> Wait.Phase::Confirmation then
            exit;
        Title := Wait."Confirmation Title";
        Body := Wait."Confirmation Text";
        Expiry := Wait."Confirmation Expires At";
        PreparedAt := Wait."First Attempt At";
        Instance.Get(Id);
        if CanAnswer(Instance, 'confirm', true) then begin
            State := Wait.GetState();
            State.GetObject('workspace').WriteTo(WorkspaceText);
            WorkspaceText := LogMgt.MaskSecrets(WorkspaceText);
        end;
    end;
}
