/// <summary>
/// Management codeunit for the Job Queue Orchestrator: scheduling, cancellation, and status.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

using Microsoft.Utilities;
using System.Environment;
using System.Environment.Configuration;
using System.Security.AccessControl;
using System.Threading;
using System.Utilities;

codeunit 10035536 "Scheduler Mgt ori"
{
    Access = Internal;

    var
        ExecuteBeginMsg: Label 'Executing job queue entry...', Comment = 'is-IS=Keyri vinnsluraðafærslu...';
        ExecuteEndErrorMsg: Label 'Job finished executing.\Status: %1\Error: %2', Comment = '%1 is a status value, e.g. Success, %2=Error message, is-IS=Verk lokið.\Staða: %1\Villa: %2';
        ExecuteEndSuccessMsg: Label 'Job finished executing.\Status: %1', Comment = '%1 is a status value, e.g. Success, is-IS=Verk lokið.\Staða: %1';
        JobQueueErrorColorTok: Label 'Unfavorable', Locked = true;
        JobQueueExpiredErr: Label 'Job Queue execution has expired, please restart', Comment = 'is-IS=Keyrsla vinnsluraðar er útrunnið, vinsamlegast endurræstu';
        JobQueueFailedErr: Label 'Job Queue execution has failed, please restart', Comment = 'is-IS=Keyrsla vinnsluraðar mistókst, vinsamlegast endurræstu';
        JobQueueIsRunningTok: Label 'Job Queue is running', Comment = 'is-IS=Vinnsluröð er í keyrslu';
        JobQueueNotConfiguredErr: Label 'Job Queue has not been configured', Comment = 'is-IS=Vinnsluröð hefur ekki verið stillt';
        JobQueueNotScheduledQst: Label 'Job Queue has not been scheduled, schedule now?', Comment = 'is-IS=Vinnsluröð hefur ekki verið tímasett, tímasetja núna?';
        JobQueueRunningColorTok: Label 'Favorable', Locked = true;
        HoursFromMsg: Label 'The job that starts schedules runs only from %1 to midnight. The first run of this schedule, and a restart after an error, can wait until that job runs. To change the hours, open Job Queue Orchestrator Status on the page Bifrost Orchestrator Setup.', Comment = '%1 = starting time, is-IS=Verkið sem ræsir tímaáætlanir keyrir aðeins frá %1 til miðnættis. Fyrsta keyrsla þessarar tímaáætlunar, og endurræsing eftir villu, geta beðið þar til það verk keyrir. Til að breyta tímunum skaltu opna Staða vinnsluraðara á síðunni Uppsetning Bifröst stjórnanda.';
        HoursFromToMsg: Label 'The job that starts schedules runs only from %1 to %2. The first run of this schedule, and a restart after an error, can wait until that job runs. To change the hours, open Job Queue Orchestrator Status on the page Bifrost Orchestrator Setup.', Comment = '%1 = starting time, %2 = ending time, is-IS=Verkið sem ræsir tímaáætlanir keyrir aðeins frá %1 til %2. Fyrsta keyrsla þessarar tímaáætlunar, og endurræsing eftir villu, geta beðið þar til það verk keyrir. Til að breyta tímunum skaltu opna Staða vinnsluraðara á síðunni Uppsetning Bifröst stjórnanda.';
        HoursToMsg: Label 'The job that starts schedules runs only from midnight to %1. The first run of this schedule, and a restart after an error, can wait until that job runs. To change the hours, open Job Queue Orchestrator Status on the page Bifrost Orchestrator Setup.', Comment = '%1 = ending time, is-IS=Verkið sem ræsir tímaáætlanir keyrir aðeins frá miðnætti til %1. Fyrsta keyrsla þessarar tímaáætlunar, og endurræsing eftir villu, geta beðið þar til það verk keyrir. Til að breyta tímunum skaltu opna Staða vinnsluraðara á síðunni Uppsetning Bifröst stjórnanda.';
        RearmFailedErr: Label 'The Orchestrator management job could not be re-armed after upgrade (%1). Run Orchestrator.Status.Restart.', Comment = '%1 = reason, is-IS=Ekki tókst að endurvekja stjórnunarverk Orchestrator eftir uppfærslu (%1). Keyrðu Orchestrator.Status.Restart.';
        RunOnceQst: Label 'This will create a temporary non-recurrent copy of this job and will run it once in the foreground.\Do you want to continue?', Comment = 'is-IS=Þetta mun stofna tímabundinn einskiptisafrit af þessu verki og keyra það einu sinni í forgrunni.\Viltu halda áfram?';

    /// <summary>
    /// Cancels the management Job Queue Entry if it exists.
    /// </summary>
    procedure CancelJobQueueEntry()
    var
        JobQueueEntry: Record "Job Queue Entry";
    begin
        if JobQueueEntry.Get(GetManagementJobQueueId()) then
            JobQueueEntry.Cancel();
    end;

    /// <summary>
    /// Returns the fixed Job Queue Category token used by the orchestrator.
    /// </summary>
    /// <returns>The orchestrator category token.</returns>
    procedure GetJobQueueOrchestratorTok(): Text[10]
    var
        JobQueueOrchestratorTok: Label 'JOBSSCHDLR', MaxLength = 10, Locked = true;
    begin
        exit(JobQueueOrchestratorTok);
    end;

    /// <summary>
    /// Gets the current status and style expression for the management Job Queue Entry.
    /// </summary>
    /// <param name="JobQueueStatus">Returns a descriptive status text.</param>
    /// <param name="JobQueueStyleExpr">Returns the style expression for the status indicator.</param>
    /// <returns>True if the Job Queue Entry is ready to start.</returns>
    procedure GetJobQueueStatus(var JobQueueStatus: Text; var JobQueueStyleExpr: Text) ReadyToStart: Boolean
    var
        JobQueueEntry: Record "Job Queue Entry";
    begin
        if JobQueueEntry.Get(GetManagementJobQueueId()) then begin
            if JobQueueEntry.IsExpired(CurrentDateTime - 60000) then begin
                JobQueueStyleExpr := JobQueueErrorColorTok;
                JobQueueStatus := JobQueueExpiredErr;
                exit;
            end;
            if JobQueueEntry.IsReadyToStart() then
                if JobQueueEntry."Earliest Start Date/Time" < (CurrentDateTime - 60000) then begin
                    JobQueueStyleExpr := JobQueueErrorColorTok;
                    JobQueueStatus := JobQueueExpiredErr;
                    exit;
                end else begin
                    JobQueueStyleExpr := JobQueueRunningColorTok;
                    JobQueueStatus := JobQueueIsRunningTok;
                    exit(true);
                end;
            JobQueueStyleExpr := JobQueueErrorColorTok;
            JobQueueStatus := JobQueueFailedErr;
            exit;
        end;
        JobQueueStatus := JobQueueNotConfiguredErr;
        JobQueueStyleExpr := JobQueueErrorColorTok;
    end;

    /// <summary>
    /// Returns the fixed Guid used for the management Job Queue Entry.
    /// </summary>
    /// <returns>The management Job Queue Entry ID.</returns>
    /// <remarks>
    /// This must NOT be the same Guid as the predecessor app's (<c>Origo Cloud Events
    /// Orchestrator</c>) management job queue entry - both apps are installed side by side and
    /// share the single base-application "Job Queue Entry" table, so an identical id would make
    /// Bifrost Orchestrator find and reuse the legacy app's entry (which still points at the legacy
    /// handler codeunit) instead of scheduling its own. Freshly generated for this app.
    /// </remarks>
    procedure GetManagementJobQueueId(): Guid
    begin
        exit('461b5088-cc5f-4b4a-9e5e-b4cde335df66');
    end;

    /// <summary>
    /// Triggers registration of job queue codeunits via the orchestrator entry event.
    /// </summary>
    procedure RegisterJobQueues()
    var
        "Scheduled Entry ori": Record "Scheduled Entry ori";
    begin
        "Scheduled Entry ori".RegisterJobQueueCodeunits();
    end;

    /// <summary>
    /// Runs a temporary non-recurrent copy of the selected orchestrator entry once in the foreground.
    /// </summary>
    /// <param name="SelectedJobQueueOrchestratorEntry">The orchestrator entry to execute.</param>
    procedure RunJobQueueEntryOnce(var SelectedJobQueueOrchestratorEntry: Record "Scheduled Entry ori")
    var
        JobQueueLogEntry: Record "Job Queue Log Entry";
        ConfirmManagement: Codeunit "Confirm Management";
        Window: Dialog;
        Success: Boolean;
        ErrorText: Text;
        LogEntryFound: Boolean;
    begin
        if not ConfirmManagement.GetResponseOrDefault(RunOnceQst, false) then
            exit;

        Window.Open(ExecuteBeginMsg);
        RunJobQueueEntryOnceCore(SelectedJobQueueOrchestratorEntry, Success, ErrorText, JobQueueLogEntry, LogEntryFound);
        Window.Close();
        if LogEntryFound then
            if JobQueueLogEntry.Status = JobQueueLogEntry.Status::Success then
                Message(ExecuteEndSuccessMsg, JobQueueLogEntry.Status)
            else
                Message(ExecuteEndErrorMsg, JobQueueLogEntry.Status, JobQueueLogEntry."Error Message");
    end;

    /// <summary>
    /// Runs a temporary non-recurrent copy of the selected orchestrator entry once, with no confirmation and no dialog.
    /// </summary>
    /// <param name="SelectedJobQueueOrchestratorEntry">The orchestrator entry to execute.</param>
    /// <param name="Success">True only when the dispatcher completed the job. A job that errors returns false.</param>
    /// <param name="ErrorText">This run's error text when Success is false.</param>
    procedure RunJobQueueEntryOnceHeadless(var SelectedJobQueueOrchestratorEntry: Record "Scheduled Entry ori"; var Success: Boolean; var ErrorText: Text)
    var
        JobQueueLogEntry: Record "Job Queue Log Entry";
        LogEntryFound: Boolean;
    begin
        RunJobQueueEntryOnceCore(SelectedJobQueueOrchestratorEntry, Success, ErrorText, JobQueueLogEntry, LogEntryFound);
    end;

    local procedure RunJobQueueEntryOnceCore(var SelectedJobQueueOrchestratorEntry: Record "Scheduled Entry ori"; var Success: Boolean; var ErrorText: Text; var JobQueueLogEntry: Record "Job Queue Log Entry"; var LogEntryFound: Boolean)
    var
        JobQueueEntry: Record "Job Queue Entry";
        SuccessDispatcher: Boolean;
        SuccessErrorHandler: Boolean;
        CustomDimensions: Dictionary of [Text, Text];
        CapturedErrorText: Text;
        JobQueueEntryExecutedTok: Label 'Job Queue Entry Executed', Locked = true;
    begin
        Success := false;
        ErrorText := '';
        LogEntryFound := false;
        Clear(JobQueueLogEntry);

        JobQueueEntry.Init();
        JobQueueEntry.ID := CreateGuid();
        JobQueueEntry."Object Type to Run" := SelectedJobQueueOrchestratorEntry."Object Type to Run";
        JobQueueEntry."Object ID to Run" := SelectedJobQueueOrchestratorEntry."Object ID to Run";
        JobQueueEntry."User ID" := CopyStr(UserId(), 1, MaxStrLen(JobQueueEntry."User ID"));
        JobQueueEntry."Recurring Job" := false;
        JobQueueEntry.Status := JobQueueEntry.Status::Ready;
        JobQueueEntry."Job Queue Category Code" := '';
        JobQueueEntry."Record ID to Process" := SelectedJobQueueOrchestratorEntry."Record ID to Process";
        Clear(JobQueueEntry."Expiration Date/Time");
        Clear(JobQueueEntry."System Task ID");
        JobQueueEntry.Insert(true);

        SelectedJobQueueOrchestratorEntry.CopyToCustomDimensions(CustomDimensions);
        SelectedJobQueueOrchestratorEntry.CopyLastExecutionInformationToCustomDimensions(CustomDimensions);
        Log('O4NJQS-0005', JobQueueEntryExecutedTok, Verbosity::Normal, CustomDimensions);
        Commit();

        // Run the job queue
        SuccessDispatcher := Codeunit.Run(Codeunit::"Job Queue Dispatcher", JobQueueEntry);

        // If JQ fails, run the error handler. Capture the job error first: the handler replaces it.
        if not SuccessDispatcher then begin
            CapturedErrorText := GetLastErrorText();
            SuccessErrorHandler := Codeunit.Run(Codeunit::"Job Queue Error Handler", JobQueueEntry);

            // If the error handler fails, save the error (Non-AL errors will automatically surface to end-user)
            // If it is unable to save the error (No permission etc), it should also just be surfaced to the end-user.
            if not SuccessErrorHandler then begin
                JobQueueEntry.SetError(CapturedErrorText);
                JobQueueEntry.InsertLogEntry(JobQueueLogEntry);
                JobQueueEntry.FinalizeLogEntry(JobQueueLogEntry, GetLastErrorCallStack());
                Commit();
            end;
        end;

        if JobQueueEntry.Find() then
            if JobQueueEntry.Delete() then;
        JobQueueLogEntry.SetLoadFields(Status, "Error Message");
        JobQueueLogEntry.ReadIsolation := IsolationLevel::ReadCommitted;
        JobQueueLogEntry.SetRange(ID, JobQueueEntry.ID);
        if not SuccessDispatcher then
            JobQueueLogEntry.SetRange(Status, JobQueueLogEntry.Status::Error);
        // Newest row for this entry ID. The status filter drops the dispatcher's leftover In Process row.
        LogEntryFound := JobQueueLogEntry.FindLast();

        Success := SuccessDispatcher;
        if not Success then
            if LogEntryFound and (JobQueueLogEntry."Error Message" <> '') then
                ErrorText := JobQueueLogEntry."Error Message"
            else
                ErrorText := CapturedErrorText;
    end;

    /// <summary>
    /// Creates and enqueues the management Job Queue Entry with the specified category and user.
    /// An existing entry is cancelled first; the new one keeps its starting and ending time (#590).
    /// </summary>
    /// <param name="JobQueueCategoryCode">The category code for the entry.</param>
    /// <param name="JobQueueUserId">The user ID to run the entry as.</param>
    procedure ScheduleJobQueueEntry(JobQueueCategoryCode: Code[10]; JobQueueUserId: Code[50])
    var
        JobQueueEntry: Record "Job Queue Entry";
        JobQueueScheduleEntry: Record "Scheduled Entry ori";
        ScheduledTask: Record "Scheduled Task";
        User: Record User;
        CustomDimensions: Dictionary of [Text, Text];
        EndingTime: Time;
        StartingTime: Time;
        JobQueueEntryCreatedTok: Label 'Job Queue Entry for Orchestrator Created', Locked = true;
    begin
        // The administrator's own hours are read before the cancel. Without an entry there are none, and the job runs around the clock.
        if JobQueueEntry.Get(GetManagementJobQueueId()) then begin
            StartingTime := JobQueueEntry."Starting Time";
            EndingTime := JobQueueEntry."Ending Time";
        end;
        CancelJobQueueEntry();
        InitManagementEntry(JobQueueEntry, JobQueueCategoryCode, StartingTime, EndingTime);
        JobQueueEntry.Insert(true);
        Codeunit.Run(Codeunit::"Job Queue - Enqueue", JobQueueEntry);

        CustomDimensions.Add(DelChr(JobQueueScheduleEntry.FieldName("Job Queue Category Code"), '=', ' '), JobQueueCategoryCode);
        CustomDimensions.Add(DelChr(JobQueueScheduleEntry.FieldName("Job Queue User ID"), '=', ' '), JobQueueUserId);
        Log('O4NJQS-0000', JobQueueEntryCreatedTok, Verbosity::Normal, CustomDimensions);
        Commit();
        if JobQueueUserId = '' then exit;
        User.SetLoadFields(State, "User Security ID", "User Name");
        User.SetRange("User Name", JobQueueUserId);
        if not User.FindFirst() then exit;
        if User.State = User.State::Disabled then exit;
        if not ScheduledTask.Get(JobQueueEntry."System Task ID") then exit;
        ApplyRunAsUser(ScheduledTask, User);
        ScheduledTask.Modify();
        JobQueueEntry."User ID" := JobQueueUserId;
        JobQueueEntry.Modify();
        Commit();
    end;

    local procedure InitManagementEntry(var JobQueueEntry: Record "Job Queue Entry"; JobQueueCategoryCode: Code[10]; StartingTime: Time; EndingTime: Time)
    var
        JobQueueEntryDescTxt: Label 'Job Queue Orchestrator - Handler', MaxLength = 250, Comment = 'is-IS=Vinnsluraðari - Meðhöndlun';
    begin
        JobQueueEntry.Init();
        JobQueueEntry.ID := GetManagementJobQueueId();
        JobQueueEntry."Recurring Job" := true;
        JobQueueEntry."Run on Mondays" := true;
        JobQueueEntry."Run on Tuesdays" := true;
        JobQueueEntry."Run on Wednesdays" := true;
        JobQueueEntry."Run on Thursdays" := true;
        JobQueueEntry."Run on Fridays" := true;
        JobQueueEntry."Run on Saturdays" := true;
        JobQueueEntry."Run on Sundays" := true;
        JobQueueEntry."No. of Minutes between Runs" := 5;
        JobQueueEntry."Earliest Start Date/Time" := CurrentDateTime();
        JobQueueEntry."Object Type to Run" := JobQueueEntry."Object Type to Run"::Codeunit;
        JobQueueEntry."Object ID to Run" := Codeunit::"Scheduler Handler ori";
        JobQueueEntry.Validate("Starting Time", StartingTime);
        JobQueueEntry.Validate("Ending Time", EndingTime);
        JobQueueEntry."Maximum No. of Attempts to Run" := 3;
        JobQueueEntry."Job Queue Category Code" := JobQueueCategoryCode;
        JobQueueEntry.Description := JobQueueEntryDescTxt;
    end;

    /// <summary>
    /// Tells whether a schedule starts outside the hours of the management job, and with which text to say so (#590).
    /// No starting time on the schedule, no management job, or no right to read it gives no warning.
    /// </summary>
    /// <param name="ScheduleStartingTime">The starting time of the schedule.</param>
    /// <param name="StartingTime">Receives the starting time of the management job, or 0T when it has none.</param>
    /// <param name="EndingTime">Receives the ending time of the management job, or 0T when it has none.</param>
    /// <returns>The translated warning, or an empty text.</returns>
    internal procedure GetHoursWarning(ScheduleStartingTime: Time; var StartingTime: Time; var EndingTime: Time): Text
    var
        JobQueueEntry: Record "Job Queue Entry";
    begin
        Clear(StartingTime);
        Clear(EndingTime);
        if ScheduleStartingTime = 0T then
            exit('');
        if not JobQueueEntry.ReadPermission() then
            exit('');
        JobQueueEntry.SecurityFiltering(SecurityFilter::Filtered);
        JobQueueEntry.SetLoadFields("Starting Time", "Ending Time");
        if not JobQueueEntry.Get(GetManagementJobQueueId()) then
            exit('');
        if IsWithinHours(ScheduleStartingTime, JobQueueEntry."Starting Time", JobQueueEntry."Ending Time") then
            exit('');

        StartingTime := JobQueueEntry."Starting Time";
        // The Job Queue reads an ending time equal to the starting time as no ending time.
        if JobQueueEntry."Ending Time" <> StartingTime then
            EndingTime := JobQueueEntry."Ending Time";
        case true of
            EndingTime = 0T:
                exit(StrSubstNo(HoursFromMsg, FormatHour(StartingTime)));
            StartingTime = 0T:
                exit(StrSubstNo(HoursToMsg, FormatHour(EndingTime)));
            else
                exit(StrSubstNo(HoursFromToMsg, FormatHour(StartingTime), FormatHour(EndingTime)));
        end;
    end;

    local procedure FormatHour(Hour: Time): Text
    begin
        // The standard format can start with a space, which would show as two spaces in the text.
        exit(DelChr(Format(Hour), '<', ' '));
    end;

    /// <summary>
    /// The rule of IsWithinStartEndTime in codeunit "Job Queue Dispatcher", for a given time: the bounds are inclusive, an
    /// empty bound is open, equal bounds are only a start, and a start later than the end spans midnight.
    /// </summary>
    /// <param name="TimeToCheck">The time to compare.</param>
    /// <param name="StartingTime">The first time of the hours, or 0T.</param>
    /// <param name="EndingTime">The last time of the hours, or 0T.</param>
    /// <returns>True when the time is within the hours.</returns>
    internal procedure IsWithinHours(TimeToCheck: Time; StartingTime: Time; EndingTime: Time): Boolean
    begin
        if (EndingTime = 0T) or (EndingTime = StartingTime) then
            exit((StartingTime = 0T) or (TimeToCheck >= StartingTime));
        if StartingTime = 0T then
            exit(TimeToCheck <= EndingTime);
        if StartingTime > EndingTime then
            exit((TimeToCheck >= StartingTime) or (TimeToCheck <= EndingTime));
        exit((TimeToCheck >= StartingTime) and (TimeToCheck <= EndingTime));
    end;

    local procedure ApplyRunAsUser(var ScheduledTask: Record "Scheduled Task"; User: Record User)
    var
        UserPersonalization: Record "User Personalization";
    begin
        ScheduledTask."User ID" := User."User Security ID";
        ScheduledTask."User Name" := User."User Name";
        UserPersonalization.SetLoadFields("Locale ID");
        if UserPersonalization.Get(User."User Security ID") then
            if UserPersonalization."Locale ID" <> 0 then
                ScheduledTask."User Format ID" := UserPersonalization."Locale ID";
    end;

    /// <summary>
    /// Issue #302: after an upgrade, re-arms the management Job Queue Entry when it is in Error (for example after it
    /// ran a codeunit ID that did not exist yet). Its starting and ending time are kept (#590). Entries that are missing, Ready, In Process or On Hold are left alone.
    /// Every precheck runs before the first write; a refused precheck writes nothing and logs telemetry. There is no
    /// Commit here: the upgrade owns the transaction.
    /// </summary>
    procedure RearmManagementJobAfterUpgrade()
    var
        JobQueueEntry: Record "Job Queue Entry";
        Setup: Record "Scheduler Setup ori";
        ScheduledTask: Record "Scheduled Task";
        User: Record User;
        CustomDimensions: Dictionary of [Text, Text];
        EndingTime: Time;
        StartingTime: Time;
        RearmedTok: Label 'Orchestrator management job re-armed after upgrade', Locked = true;
    begin
        if not JobQueueEntry.Get(GetManagementJobQueueId()) then
            exit;
        if JobQueueEntry.Status <> JobQueueEntry.Status::Error then
            exit;
        if not CanCreateTask() then begin
            LogRearmRefused('CannotCreateTask');
            exit;
        end;
        Setup.GetRecordOnce();
        if Setup."Job Queue User ID" = '' then begin
            LogRearmRefused('NoJobQueueUser');
            exit;
        end;
        User.SetLoadFields(State, "User Security ID", "User Name");
        User.SetRange("User Name", Setup."Job Queue User ID");
        if not User.FindFirst() then begin
            LogRearmRefused('UserNotFound');
            exit;
        end;
        if User.State = User.State::Disabled then begin
            LogRearmRefused('UserDisabled');
            exit;
        end;

        StartingTime := JobQueueEntry."Starting Time";
        EndingTime := JobQueueEntry."Ending Time";
        CancelJobQueueEntry();
        InitManagementEntry(JobQueueEntry, Setup.GetJobQueueCategoryCode(), StartingTime, EndingTime);
        JobQueueEntry.Insert(true);
        Codeunit.Run(Codeunit::"Job Queue - Enqueue", JobQueueEntry);
        if not ScheduledTask.Get(JobQueueEntry."System Task ID") then begin
            MarkRearmFailed(JobQueueEntry, 'NoLiveTask');
            exit;
        end;
        ApplyRunAsUser(ScheduledTask, User);
        if not ScheduledTask.Modify() then begin
            MarkRearmFailed(JobQueueEntry, 'RunAsAssignmentFailed');
            exit;
        end;
        JobQueueEntry."User ID" := Setup."Job Queue User ID";
        JobQueueEntry.Modify();
        CustomDimensions.Add('JobQueueUserId', Setup."Job Queue User ID");
        Log('O4NJQS-0015', RearmedTok, Verbosity::Normal, CustomDimensions);
    end;

    /// <summary>
    /// Records that the re-arm after upgrade did not produce a live, correctly assigned task: the entry goes to Error
    /// with a message that points at Orchestrator.Status.Restart, so Orchestrator.Status.Get shows it.
    /// </summary>
    /// <param name="JobQueueEntry">The management Job Queue Entry.</param>
    /// <param name="Reason">NoLiveTask or RunAsAssignmentFailed.</param>
    procedure MarkRearmFailed(var JobQueueEntry: Record "Job Queue Entry"; Reason: Text)
    var
        CustomDimensions: Dictionary of [Text, Text];
        RearmFailedTok: Label 'Orchestrator management job re-arm after upgrade failed', Locked = true;
    begin
        JobQueueEntry.Status := JobQueueEntry.Status::Error;
        JobQueueEntry."Error Message" := CopyStr(StrSubstNo(RearmFailedErr, Reason), 1, MaxStrLen(JobQueueEntry."Error Message"));
        JobQueueEntry.Modify(false);
        CustomDimensions.Add('Reason', Reason);
        Log('O4NJQS-0016', RearmFailedTok, Verbosity::Warning, CustomDimensions);
    end;

    /// <summary>True when this user can create a scheduled task.</summary>
    internal procedure CanCreateTask() CanCreate: Boolean
    begin
        CanCreate := TaskScheduler.CanCreateTask();
        OnAfterCanCreateTask(CanCreate);
    end;

    /// <summary>Test seam: lets the test app override the task scheduler capability check. Internal, not part of the public surface.</summary>
    [InternalEvent(false)]
    internal procedure OnAfterCanCreateTask(var CanCreate: Boolean)
    begin
    end;

    local procedure LogRearmRefused(Reason: Text)
    var
        CustomDimensions: Dictionary of [Text, Text];
        RearmRefusedTok: Label 'Orchestrator management job re-arm after upgrade refused', Locked = true;
    begin
        CustomDimensions.Add('Reason', Reason);
        Log('O4NJQS-0014', RearmRefusedTok, Verbosity::Warning, CustomDimensions);
    end;

    /// <summary>
    /// Shows the Activity Log entries for a orchestrator entry.
    /// </summary>
    /// <param name="Rec">The orchestrator entry to show logs for.</param>
    procedure ShowActivityLog(var Rec: Record "Scheduled Entry ori")
    var
        ActivityLog: Record "Activity Log";
    begin
        ActivityLog.ShowEntries(Rec);
    end;

    /// <summary>
    /// Opens the Job Queue Entries page for the management entry, offering to schedule if missing.
    /// </summary>
    /// <param name="JobQueueGeneralSetup">The orchestrator setup record.</param>
    procedure ShowJobQueueEntry(JobQueueGeneralSetup: Record "Scheduler Setup ori")
    var
        JobQueueEntry: Record "Job Queue Entry";
        ConfirmManagement: Codeunit "Confirm Management";
    begin
        if not JobQueueEntry.Get(GetManagementJobQueueId()) then
            if ConfirmManagement.GetResponseOrDefault(JobQueueNotScheduledQst, true) then
                ScheduleJobQueueEntry(JobQueueGeneralSetup.GetJobQueueCategoryCode(), JobQueueGeneralSetup."Job Queue User ID");
        if JobQueueEntry.Get(GetManagementJobQueueId()) then
            Page.RunModal(Page::"Job Queue Entries", JobQueueEntry);
    end;

    local procedure Log(EventId: Text; Message: Text; Verbosity: Verbosity; CustomDimensions: Dictionary of [Text, Text])
    begin
        Session.LogMessage(EventId, Message, Verbosity, DataClassification::SystemMetadata, TelemetryScope::All, CustomDimensions);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Scheduled Entry ori", 'OnAfterDeleteEvent', '', false, false)]
    local procedure OnAfterDeleteJob(var Rec: Record "Scheduled Entry ori")
    var
        ActivityLog: Record "Activity Log";
    begin
        ActivityLog.SetRange("Record ID", Rec.RecordId);
        if not ActivityLog.IsEmpty() then
            ActivityLog.DeleteAll();
    end;

    /// <summary>
    /// Reports whether the administrator has allowed this extension to make outgoing HTTP calls.
    /// Without it the API client cannot reach the scheduling service, so the setup page raises its
    /// notification on this rather than letting the first call fail.
    /// </summary>
    /// <returns>Boolean. True when Allow HttpClient Requests is set for this app.</returns>
    procedure IsHttpClientEnabled(): Boolean
    var
        NAVAppSetting: Record "NAV App Setting";
        AppInfo: ModuleInfo;
    begin
        NavApp.GetCurrentModuleInfo(AppInfo);
        exit(NAVAppSetting.Get(AppInfo.Id()) and NAVAppSetting."Allow HttpClient Requests");
    end;
}
