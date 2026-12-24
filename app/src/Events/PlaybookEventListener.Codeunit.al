namespace Origo.Bifrost.Orchestrator;

using Microsoft.Finance.GeneralLedger.Preview;
using Origo.Bifrost;
using System.Threading;

/// <summary>Listens to Foundation's event and starts the playbooks of the matching lines.</summary>
codeunit 10035503 "Playbook Event Listener ori"
{
    Access = Internal;
    InherentPermissions = X;
    InherentEntitlements = X;
    // Lets a user who has only indirect rights (BIFROST EventUse ori), or none to the app's own tables, queue the job.
    Permissions = tabledata "Job Queue Entry" = ri,
                  tabledata "JQ Parameter ori" = rim,
                  tabledata "Playbook ori" = r,
                  tabledata "Playbook Event ori" = rm,
                  tabledata "Playbook Instance ori" = r;

    var
        CategoryTok: Label 'Bifrost Orchestrator events', Locked = true;
        SkippedTok: Label 'A playbook event line did not start: %1', Locked = true;
        DescriptionTok: Label '%1: %2', Locked = true;
        ProbeReachedTok: Label 'ORI-ORC-EVT-PROBE', Locked = true;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Bifrost Events ori", OnBifrostEvent, '', false, false)]
    local procedure OnBifrostEvent(EventType: Enum "Bifrost Event Type ori"; MainRecord: RecordRef; Values: JsonObject; var Handled: Boolean)
    var
        Line: Record "Playbook Event ori";
        TempLine: Record "Playbook Event ori" temporary;
        SyncLines: List of [Code[20]];
        AsyncLines: List of [Code[20]];
        Requests: Dictionary of [Code[20], Text];
        Envelopes: Dictionary of [Code[20], Text];
        SyncErrors: List of [Text];
        LineCode: Code[20];
    begin
        if IsPostingPreview() then
            exit;
        Line.SetCurrentKey("Event Type", Enabled);
        Line.SetRange("Event Type", EventType);
        Line.SetRange(Enabled, true);
        if not Line.FindSet() then
            exit;
        repeat
            TempLine := Line;
            TempLine.Insert(false);
        until Line.Next() = 0;

        // Everything that only reads is done for all lines before anything is written or run.
        if TempLine.FindSet() then
            repeat
                Prepare(TempLine, MainRecord, Values, SyncLines, AsyncLines, Requests, Envelopes);
            until TempLine.Next() = 0;

        foreach LineCode in SyncLines do begin
            TempLine.Get(LineCode);
            RunSync(TempLine, Requests.Get(LineCode), SyncErrors);
            Handled := true;
        end;
        foreach LineCode in AsyncLines do begin
            TempLine.Get(LineCode);
            if Queue(TempLine, MainRecord, Requests.Get(LineCode), Envelopes.Get(LineCode)) then
                Handled := true;
        end;
        NotifyErrors(SyncErrors);
    end;

    /// <summary>A preview runs codeunit 19 itself, so a user who may not execute it is not in one; the event must not stop that user.</summary>
    local procedure IsPostingPreview(): Boolean
    var
        Active: Boolean;
    begin
        if not TryGetPostingPreview(Active) then
            exit(false);
        exit(Active);
    end;

    [TryFunction]
    local procedure TryGetPostingPreview(var Active: Boolean)
    var
        GenJnlPostPreview: Codeunit "Gen. Jnl.-Post Preview";
    begin
        Active := GenJnlPostPreview.IsActive();
    end;

    local procedure Prepare(Line: Record "Playbook Event ori"; MainRecord: RecordRef; Values: JsonObject; var SyncLines: List of [Code[20]]; var AsyncLines: List of [Code[20]]; var Requests: Dictionary of [Code[20], Text]; var Envelopes: Dictionary of [Code[20], Text])
    var
        JQParameter: Record "JQ Parameter ori";
        Merge: Codeunit "Playbook Event Merge ori";
        EventMgt: Codeunit "Playbook Event Mgt ori";
        Check: Codeunit "Playbook Event Check ori";
        Chain: Codeunit "Playbook Event Chain ori";
        ChainCodes: List of [Text];
        Request: Text;
        Envelope: Text;
        Matches: Boolean;
        Sync: Boolean;
        Waiting: Boolean;
    begin
        if not EventMgt.IsEventAvailable(Line."Event Type") then begin
            Skip(Line, 'event app missing');
            exit;
        end;
        if (Line."Enabled Company" <> CompanyName()) or (Line."Enabled Environment" <> EventMgt.EnvironmentKey()) then begin
            Skip(Line, 'turned on in another company or environment');
            exit;
        end;
        ChainCodes := Chain.Current();
        if ChainCodes.Contains(Line."Playbook Code") then begin
            Skip(Line, 'same playbook already in the chain');
            exit;
        end;
        if ChainCodes.Count() >= MaxDepth() then begin
            Skip(Line, 'chain depth reached');
            exit;
        end;
        if not Check.TryPrepare(Line, MainRecord, Values, Matches, Request, Envelope) then begin
            Skip(Line, 'check failed: ' + GetLastErrorCode());
            exit;
        end;
        if not Matches then
            exit;
        // A change that is merged into a waiting run starts nothing, so it does not count.
        if not Merge.TryFindWaiting(Merge.GroupKey(Line, MainRecord), JQParameter, Waiting) then
            Waiting := false;
        if not Waiting then
            if AtLimit(Line) then
                exit;

        if Line."Run Mode" = Line."Run Mode"::Sync then begin
            if not Database.IsInWriteTransaction() then
                if not TryGetSyncAllowed(Line, Sync) then begin
                    Skip(Line, 'check failed: ' + GetLastErrorCode());
                    exit;
                end;
            if not Sync then
                Skip(Line, 'cannot run at once, queued instead');
        end;
        Requests.Add(Line.Code, Request);
        Envelopes.Add(Line.Code, Envelope);
        if Sync then
            SyncLines.Add(Line.Code)
        else
            AsyncLines.Add(Line.Code);
    end;

    /// <summary>The event's app answers this, so an error in it skips the line and does not stop the caller.</summary>
    [TryFunction]
    local procedure TryGetSyncAllowed(Line: Record "Playbook Event ori"; var Allowed: Boolean)
    var
        BifrostEvent: Interface "Bifrost Event ori";
    begin
        BifrostEvent := Line."Event Type";
        Allowed := BifrostEvent.IsSyncAllowed(Line.Code);
    end;

    local procedure RunSync(Line: Record "Playbook Event ori"; Request: Text; var SyncErrors: List of [Text])
    var
        SyncRun: Codeunit "Playbook Event Sync ori";
        Failure: Text;
    begin
        // An earlier line can leave a write transaction open only if it failed to end it.
        SyncRun.SetRun(Line."Playbook Code", Line.Code, Request);
        ClearLastError();
        if not SyncRun.Run() then begin
            Failure := GetLastErrorText();
            SyncErrors.Add(StrSubstNo(DescriptionTok, Line.Code, Failure));
            // With a user interface the notification shows the text; without one, telemetry is the only place for it.
            // The error text of a run for a webhook can quote the webhook, so it never goes to telemetry.
            if IsGuiAllowed() or (Line."Event Type" = Line."Event Type"::"Webhook Received ori") then
                Failure := '';
            LogSkip(Line, 'run failed: ' + GetLastErrorCode(), Failure);
        end;
    end;

    [InherentPermissions(PermissionObjectType::TableData, Database::"Playbook ori", 'r')]
    [InherentPermissions(PermissionObjectType::TableData, Database::"JQ Parameter ori", 'rim')]
    local procedure Queue(Line: Record "Playbook Event ori"; MainRecord: RecordRef; Request: Text; Envelope: Text): Boolean
    var
        Playbook: Record "Playbook ori";
        JobQueueEntry: Record "Job Queue Entry";
        JQParameter: Record "JQ Parameter ori";
        Chain: Codeunit "Playbook Event Chain ori";
        Merge: Codeunit "Playbook Event Merge ori";
        RecordText: Text;
        Group: Text[64];
    begin
        Group := Merge.GroupKey(Line, MainRecord);
        if MergeIntoWaiting(Line, Group, Envelope) then
            exit(true);
        if not HasJobRights() then begin
            Skip(Line, 'the user may not start background jobs');
            exit(false);
        end;
        if not CanCreateTask() then begin
            Skip(Line, 'tasks cannot be created in this session');
            exit(false);
        end;
        Playbook.SetLoadFields(Code);
        if not Playbook.Get(Line."Playbook Code") then
            exit(false);
        if MainRecord.Number() <> 0 then
            RecordText := Format(MainRecord.RecordId());

        JobQueueEntry.Init();
        JobQueueEntry.ID := CreateGuid();
        JobQueueEntry."Object Type to Run" := JobQueueEntry."Object Type to Run"::Codeunit;
        JobQueueEntry."Object ID to Run" := Codeunit::"Playbook Event Job ori";
        JobQueueEntry."Parameter String" := Line.Code;
        JobQueueEntry.Description := CopyStr(StrSubstNo(DescriptionTok, Line.Code, RecordText), 1, MaxStrLen(JobQueueEntry.Description));
        JobQueueEntry."Record ID to Process" := Playbook.RecordId();
        JobQueueEntry."Recurring Job" := false;
        JobQueueEntry."Earliest Start Date/Time" := CurrentDateTime() + (Line."Delay Seconds" * 1000);
        JobQueueEntry.Insert(true);

        JQParameter.Init();
        JQParameter.ID := JobQueueEntry.ID;
        JQParameter."Language ID" := GlobalLanguage();
        JQParameter."Event Chain" := CopyStr(Chain.CurrentAsText(), 1, MaxStrLen(JQParameter."Event Chain"));
        JQParameter."Event Company" := CopyStr(CompanyName(), 1, MaxStrLen(JQParameter."Event Company"));
        JQParameter."Event Environment" := Line."Enabled Environment";
        JQParameter.SetRequestData(Request);
        JQParameter."Event Group" := Group;
        if (Group <> '') and Line."Send Parameters Only" then
            JQParameter.SetEventData(Envelope);
        JQParameter.Insert(false);

        Codeunit.Run(Codeunit::"Job Queue - Enqueue", JobQueueEntry);
        if Group <> '' then begin
            // A restarted entry gets another task, and then nothing is merged into it.
            JQParameter."Event Task ID" := JobQueueEntry."System Task ID";
            JQParameter.Modify(false);
        end;
        exit(true);
    end;

    /// <summary>Adds the change to a run that still waits. The write is in the caller's transaction, so a rollback undoes it.</summary>
    [InherentPermissions(PermissionObjectType::TableData, Database::"JQ Parameter ori", 'rim')]
    local procedure MergeIntoWaiting(Line: Record "Playbook Event ori"; Group: Text[64]; NewEnvelope: Text): Boolean
    var
        JQParameter: Record "JQ Parameter ori";
        Merge: Codeunit "Playbook Event Merge ori";
        Request: Text;
        Envelope: Text;
        Found: Boolean;
    begin
        if not Merge.TryFindWaiting(Group, JQParameter, Found) then
            exit(false);
        if not Found then
            exit(false);
        if not Merge.TryMerge(Line, JQParameter, NewEnvelope, Request, Envelope) then
            exit(false);
        if (Request = JQParameter.GetRequestData()) and (not Line."Send Parameters Only" or (Envelope = JQParameter.GetEventData())) then
            exit(true);
        JQParameter.SetRequestData(Request);
        if Line."Send Parameters Only" then
            JQParameter.SetEventData(Envelope);
        JQParameter.Modify(false);
        exit(true);
    end;

    /// <summary>
    /// True when the user has every right that queueing needs. Asked before the first write, because an error after it would
    /// stop the user. Nothing is written: the entry is temporary, and the probe ends before a task is made.
    /// </summary>
    local procedure HasJobRights(): Boolean
    var
        HasTableRights: Boolean;
    begin
        if not TryGetTableRights(HasTableRights) then
            exit(false);
        if not HasTableRights then
            exit(false);
        ClearLastError();
        if TryProbeEnqueue() then
            exit(false);
        exit(GetLastErrorText() = ProbeReachedTok);
    end;

    [TryFunction]
    local procedure TryGetTableRights(var HasTableRights: Boolean)
    var
        JobQueueEntry: Record "Job Queue Entry";
    begin
        HasTableRights := JobQueueEntry.HasRequiredPermissions();
    end;

    [TryFunction]
    local procedure TryProbeEnqueue()
    var
        TempJobQueueEntry: Record "Job Queue Entry" temporary;
    begin
        TempJobQueueEntry.ID := CreateGuid();
        TempJobQueueEntry."Object Type to Run" := TempJobQueueEntry."Object Type to Run"::Codeunit;
        TempJobQueueEntry."Object ID to Run" := Codeunit::"Playbook Event Job ori";
        TempJobQueueEntry.Insert(true);
        Codeunit.Run(Codeunit::"Job Queue - Enqueue", TempJobQueueEntry);
    end;

    /// <summary>
    /// The codeunit raises this event before and after it modifies the entry. The first time marks the temporary entry, the
    /// second time ends the probe, so the rights that the modification needs are covered too. Real entries are never temporary.
    /// </summary>
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Job Queue - Enqueue", OnBeforeJobQueueScheduleTask, '', false, false)]
    local procedure StopProbe(var JobQueueEntry: Record "Job Queue Entry"; var DoNotScheduleTask: Boolean)
    begin
        if not JobQueueEntry.IsTemporary() then
            exit;
        if JobQueueEntry."Object ID to Run" <> Codeunit::"Playbook Event Job ori" then
            exit;
        DoNotScheduleTask := true;
        if JobQueueEntry."Error Message" = ProbeReachedTok then
            Error(ProbeReachedTok);
        JobQueueEntry."Error Message" := ProbeReachedTok;
    end;

    /// <summary>At most 1000 started runs per line in 60 minutes. Read without locks, so the limit is approximate.</summary>
    [InherentPermissions(PermissionObjectType::TableData, Database::"Playbook Instance ori", 'r')]
    [InherentPermissions(PermissionObjectType::TableData, Database::"Playbook Event ori", 'rm')]
    local procedure AtLimit(Line: Record "Playbook Event ori"): Boolean
    var
        Instance: Record "Playbook Instance ori";
        JobQueueEntry: Record "Job Queue Entry";
        Stored: Record "Playbook Event ori";
        Started: Integer;
    begin
        Instance.ReadIsolation(IsolationLevel::ReadUncommitted);
        Instance.SetCurrentKey("Event Setup Code", "Started At");
        Instance.SetRange("Event Setup Code", Line.Code);
        Instance.SetFilter("Started At", '>=%1', CurrentDateTime() - 3600000);
        Started := Instance.Count();
        if JobQueueEntry.ReadPermission() then begin
            JobQueueEntry.ReadIsolation(IsolationLevel::ReadUncommitted);
            JobQueueEntry.SetRange("Object Type to Run", JobQueueEntry."Object Type to Run"::Codeunit);
            JobQueueEntry.SetRange("Object ID to Run", Codeunit::"Playbook Event Job ori");
            JobQueueEntry.SetRange("Parameter String", Line.Code);
            JobQueueEntry.SetFilter(Status, '%1|%2', JobQueueEntry.Status::Ready, JobQueueEntry.Status::"On Hold");
            Started += JobQueueEntry.Count();
        end;
        if Started < MaxPerHour() then
            exit(false);
        if Stored.Get(Line.Code) then begin
            Stored.Enabled := false;
            Stored.Modify(false);
        end;
        Skip(Line, 'more than 1000 events in an hour, the line is turned off');
        exit(true);
    end;

    local procedure NotifyErrors(SyncErrors: List of [Text])
    var
        ErrorNotification: Notification;
        Message: Text;
        ErrorText: Text;
    begin
        if (SyncErrors.Count() = 0) or not IsGuiAllowed() then
            exit;
        foreach ErrorText in SyncErrors do
            Message += ErrorText + ' ';
        ErrorNotification.Message := Message.TrimEnd();
        ErrorNotification.Send();
    end;

    /// <summary>Writes to telemetry why a line, or a part of its request, was left out.</summary>
    procedure Skip(Line: Record "Playbook Event ori"; Reason: Text)
    begin
        LogSkip(Line, Reason, '');
    end;

    local procedure LogSkip(Line: Record "Playbook Event ori"; Reason: Text; Failure: Text)
    var
        Chain: Codeunit "Playbook Event Chain ori";
        Dimensions: Dictionary of [Text, Text];
    begin
        Dimensions.Add('Category', CategoryTok);
        Dimensions.Add('setupCode', Line.Code);
        Dimensions.Add('playbookCode', Line."Playbook Code");
        Dimensions.Add('reason', Reason);
        Dimensions.Add('chain', Chain.CurrentAsText());
        if Failure <> '' then
            Dimensions.Add('error', Failure);
        Session.LogMessage('ORI-ORC-EVT1', StrSubstNo(SkippedTok, Reason), Verbosity::Warning, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, Dimensions);
        OnAfterSkip(Line.Code, Reason, Dimensions);
    end;

    local procedure CanCreateTask() CanCreate: Boolean
    begin
        CanCreate := TaskScheduler.CanCreateTask();
        OnAfterCanCreateTask(CanCreate);
    end;

    /// <summary>Test sessions report that no task can be created; tests override the answer.</summary>
    [InternalEvent(false)]
    local procedure OnAfterCanCreateTask(var CanCreate: Boolean)
    begin
    end;

    local procedure IsGuiAllowed() Allowed: Boolean
    begin
        Allowed := GuiAllowed();
        OnAfterIsGuiAllowed(Allowed);
    end;

    /// <summary>Test sessions have a user interface; tests override the answer.</summary>
    [InternalEvent(false)]
    local procedure OnAfterIsGuiAllowed(var Allowed: Boolean)
    begin
    end;

    local procedure MaxDepth(): Integer
    begin
        exit(5);
    end;

    local procedure MaxPerHour(): Integer
    begin
        exit(1000);
    end;

    /// <summary>Lets tests read why a line did not start.</summary>
    [InternalEvent(false)]
    local procedure OnAfterSkip(SetupCode: Code[20]; Reason: Text; Dimensions: Dictionary of [Text, Text])
    begin
    end;
}
