namespace Origo.Bifrost.Orchestrator;

using Microsoft.Finance.GeneralLedger.Preview;
using Origo.Bifrost;
using System.Reflection;
using System.Security.AccessControl;
using System.Security.User;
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
        SkippedTok: Label 'A playbook event line did not run or did not complete: %1', Locked = true;
        ExceptionTok: Label 'The event %1 was left out: %2', Locked = true;
        DescriptionTok: Label '%1: %2', Locked = true;
        NoAnswerErr: Label 'The check %1 (%2) could not be done, so the action was stopped. Reason: %3', Comment = '%1 = line code, %2 = line description, %3 = reason|is-IS=Ekki tókst að framkvæma athugunina %1 (%2) og því var aðgerðin stöðvuð. Ástæða: %3';
        NoAnswerShortErr: Label 'The check %1 could not be done, so the action was stopped. Reason: %2', Comment = '%1 = line code, %2 = reason|is-IS=Ekki tókst að framkvæma athugunina %1 og því var aðgerðin stöðvuð. Ástæða: %2';
        PlaybookMissingErr: Label 'The playbook %1 does not exist.', Comment = '%1 = playbook code|is-IS=Keðjan %1 er ekki til.';
        NoActiveStepErr: Label 'The playbook %1 has no active step.', Comment = '%1 = playbook code|is-IS=Keðjan %1 er ekki með neitt virkt skref.';
        SamePlaybookErr: Label 'The playbook %1 is already running and caused this event itself.', Comment = '%1 = playbook code|is-IS=Keðjan %1 er þegar í keyrslu og olli þessum atburði sjálf.';
        DepthErr: Label 'The event was caused by a chain of %1 playbooks, and a chain cannot be longer.', Comment = '%1 = number of playbooks|is-IS=Atburðurinn varð vegna raðar af %1 keðjum sem ræstu hver aðra og röðin getur ekki orðið lengri.';
        OpenChangeErr: Label 'There is a change that is not saved yet.', Comment = 'is-IS=Til er breyting sem hefur ekki verið vistuð enn.';
        NotAtOnceErr: Label 'The event cannot run a playbook at once here.', Comment = 'is-IS=Atburðurinn getur ekki keyrt keðju strax hér.';
        NotCompletedErr: Label 'The run of the playbook %1 did not finish. Its status is %2.', Comment = '%1 = playbook code, %2 = status|is-IS=Keyrslu keðjunnar %1 lauk ekki. Staða hennar er %2.';
        NoResultErr: Label 'The playbook %1 gave no result.', Comment = '%1 = playbook code|is-IS=Keðjan %1 gaf enga niðurstöðu.';
        ProbeReachedTok: Label 'ORI-ORC-EVT-PROBE', Locked = true;
        RanLbl: Label '%1: the playbook %2 has run.', Comment = '%1 = line code, %2 = playbook code|is-IS=%1: keðjan %2 hefur keyrt.';
        QueuedLbl: Label '%1: the playbook %2 is queued and runs in the background.', Comment = '%1 = line code, %2 = playbook code|is-IS=%1: keðjan %2 er komin í biðröð og keyrir í bakgrunni.';

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Bifrost Events ori", OnBifrostEvent, '', false, false)]
    local procedure OnBifrostEvent(EventType: Enum "Bifrost Event Type ori"; MainRecord: RecordRef; Values: JsonObject; var Handled: Boolean)
    var
        Line: Record "Playbook Event ori";
        TempLine: Record "Playbook Event ori" temporary;
        DocSending: Codeunit "Playbook Doc Sending ori";
        EventMgt: Codeunit "Playbook Event Mgt ori";
        SyncLines: List of [Code[20]];
        AsyncLines: List of [Code[20]];
        LimitLines: List of [Code[20]];
        Requests: Dictionary of [Code[20], Text];
        QueuedInstead: List of [Code[20]];
        Envelopes: Dictionary of [Code[20], Text];
        StopTexts: Dictionary of [Code[20], Text];
        SyncErrors: Dictionary of [Code[20], Text];
        Collect: Boolean;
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

        // A send gathers the results of all documents and lines in one notification.
        Collect := (EventType = EventType::"Document Sent ori") and DocSending.IsCollecting();

        // Everything that only reads is done for all lines before anything is written or run.
        if TempLine.FindSet() then
            repeat
                // A check of a document that a stored line would run in the background is still made at once (#463).
                if (TempLine."Run Mode" = TempLine."Run Mode"::Sync) or EventMgt.IsDocumentCheck(EventType) then
                    PrepareSync(TempLine, MainRecord, Values, SyncLines, AsyncLines, LimitLines, QueuedInstead, Requests, Envelopes, StopTexts, SyncErrors)
                else
                    PrepareAsync(TempLine, MainRecord, Values, AsyncLines, LimitLines, Requests, Envelopes);
            until TempLine.Next() = 0;

        if SyncLines.Count() > 0 then begin
            RunSyncLines(TempLine, SyncLines, Requests, StopTexts, SyncErrors);
            Handled := true;
        end;
        // The runs are committed by now, and nothing of this event has been written, so the error loses only the caller's own work.
        RaiseStops(TempLine, StopTexts);

        foreach LineCode in LimitLines do begin
            TempLine.Get(LineCode);
            TurnOff(TempLine);
        end;
        if Collect then
            CollectResults(TempLine, SyncLines, SyncErrors);
        foreach LineCode in AsyncLines do begin
            TempLine.Get(LineCode);
            if Queue(TempLine, MainRecord, Requests.Get(LineCode), Envelopes.Get(LineCode)) then begin
                Handled := true;
                if Collect and QueuedInstead.Contains(LineCode) then
                    DocSending.AddResult(StrSubstNo(QueuedLbl, LineCode, TempLine."Playbook Code"));
            end;
        end;
        if not Collect then
            NotifyErrors(TempLine, SyncErrors);
    end;

    /// <summary>Lets the source of an event leave out all work when no line is turned on for it.</summary>
    procedure HasEnabledLine(EventType: Enum "Bifrost Event Type ori"): Boolean
    var
        Line: Record "Playbook Event ori";
    begin
        Line.SetCurrentKey("Event Type", Enabled);
        Line.SetRange("Event Type", EventType);
        Line.SetRange(Enabled, true);
        exit(not Line.IsEmpty());
    end;

    /// <summary>Tells telemetry that a document was not checked because of an exception (#463). Names the event and the exception only.</summary>
    procedure LogException(EventType: Enum "Bifrost Event Type ori"; ExceptionName: Text)
    var
        Dimensions: Dictionary of [Text, Text];
        EventName: Text;
    begin
        EventName := EventType.Names().Get(EventType.Ordinals().IndexOf(EventType.AsInteger()));
        Dimensions.Add('Category', CategoryTok);
        Dimensions.Add('event', EventName);
        Dimensions.Add('exception', ExceptionName);
        Session.LogMessage('ORI-ORC-EVT2', StrSubstNo(ExceptionTok, EventName, ExceptionName), Verbosity::Normal, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, Dimensions);
        OnAfterException(Dimensions);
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

    local procedure PrepareAsync(Line: Record "Playbook Event ori"; MainRecord: RecordRef; Values: JsonObject; var AsyncLines: List of [Code[20]]; var LimitLines: List of [Code[20]]; var Requests: Dictionary of [Code[20], Text]; var Envelopes: Dictionary of [Code[20], Text])
    var
        JQParameter: Record "JQ Parameter ori";
        Merge: Codeunit "Playbook Event Merge ori";
        Check: Codeunit "Playbook Event Check ori";
        Request: Text;
        Envelope: Text;
        ReasonCode: Text;
        ReasonText: Text;
        Matches: Boolean;
        Waiting: Boolean;
    begin
        if not IsValidHere(Line) then
            exit;
        if IsStoppedByChain(Line, ReasonCode, ReasonText) then begin
            Skip(Line, ReasonCode);
            exit;
        end;
        if not Check.TryPrepare(Line, MainRecord, Values, Matches, Request, Envelope) then begin
            Skip(Line, CheckFailedCode());
            exit;
        end;
        if not Matches then
            exit;
        // A change that is merged into a waiting run starts nothing, so it does not count.
        if not Merge.TryFindWaiting(Merge.GroupKey(Line, MainRecord), JQParameter, Waiting) then
            Waiting := false;
        if not Waiting then
            if AtLimit(Line) then begin
                LimitLines.Add(Line.Code);
                exit;
            end;
        Requests.Add(Line.Code, Request);
        Envelopes.Add(Line.Code, Envelope);
        AsyncLines.Add(Line.Code);
    end;

    /// <summary>
    /// A line that runs at once and matches must end in an answer (issue #462). The match is asked first, so that a line that
    /// is not for this record never stops the user, whatever is wrong with its playbook.
    /// </summary>
    local procedure PrepareSync(Line: Record "Playbook Event ori"; MainRecord: RecordRef; Values: JsonObject; var SyncLines: List of [Code[20]]; var AsyncLines: List of [Code[20]]; var LimitLines: List of [Code[20]]; var QueuedInstead: List of [Code[20]]; var Requests: Dictionary of [Code[20], Text]; var Envelopes: Dictionary of [Code[20], Text]; var StopTexts: Dictionary of [Code[20], Text]; var SyncErrors: Dictionary of [Code[20], Text])
    var
        Check: Codeunit "Playbook Event Check ori";
        EventMgt: Codeunit "Playbook Event Mgt ori";
        Request: Text;
        Envelope: Text;
        ReasonCode: Text;
        ReasonText: Text;
        Matches: Boolean;
        CanRunAtOnce: Boolean;
        MustStop: Boolean;
    begin
        if not IsValidHere(Line) then
            exit;
        if not Check.TryMatch(Line, MainRecord, Values, Matches) then begin
            NoAnswer(Line, CheckFailedCode(), GetLastErrorText(), StopTexts, SyncErrors);
            exit;
        end;
        if not Matches then
            exit;
        if IsStoppedByChain(Line, ReasonCode, ReasonText) then begin
            NoAnswer(Line, ReasonCode, ReasonText, StopTexts, SyncErrors);
            exit;
        end;
        if not Check.PlaybookExists(Line."Playbook Code") then begin
            NoAnswer(Line, 'playbook missing', StrSubstNo(PlaybookMissingErr, Line."Playbook Code"), StopTexts, SyncErrors);
            exit;
        end;
        if not Check.TryBuildRequest(Line, MainRecord, Values, Request, Envelope) then begin
            NoAnswer(Line, CheckFailedCode(), GetLastErrorText(), StopTexts, SyncErrors);
            exit;
        end;
        MustStop := Line."If Check Cannot Run" = Line."If Check Cannot Run"::Stop;
        // Turning a check off without telling anyone would contradict Stop, so such a line has no limit.
        if not MustStop then
            if AtLimit(Line) then begin
                LimitLines.Add(Line.Code);
                exit;
            end;

        if Database.IsInWriteTransaction() then begin
            ReasonCode := 'open write transaction';
            ReasonText := OpenChangeErr;
        end else begin
            if not TryGetSyncAllowed(Line, CanRunAtOnce) then begin
                NoAnswer(Line, CheckFailedCode(), GetLastErrorText(), StopTexts, SyncErrors);
                exit;
            end;
            if not CanRunAtOnce then begin
                ReasonCode := 'event does not allow a run at once';
                ReasonText := NotAtOnceErr;
            end;
        end;
        if not CanRunAtOnce then begin
            // A check that runs after the release or the posting cannot stop it, so it is never queued (#463).
            if MustStop or EventMgt.IsDocumentCheck(Line."Event Type") then begin
                NoAnswer(Line, ReasonCode, ReasonText, StopTexts, SyncErrors);
                exit;
            end;
            Skip(Line, 'cannot run at once, queued instead');
            QueuedInstead.Add(Line.Code);
            Requests.Add(Line.Code, Request);
            Envelopes.Add(Line.Code, Envelope);
            AsyncLines.Add(Line.Code);
            exit;
        end;
        if not Check.HasActiveStep(Line."Playbook Code") then begin
            NoAnswer(Line, 'no active step', StrSubstNo(NoActiveStepErr, Line."Playbook Code"), StopTexts, SyncErrors);
            exit;
        end;
        Requests.Add(Line.Code, Request);
        SyncLines.Add(Line.Code);
    end;

    /// <summary>False for a line whose app is missing and for a copy; both count as turned off.</summary>
    local procedure IsValidHere(Line: Record "Playbook Event ori"): Boolean
    var
        EventMgt: Codeunit "Playbook Event Mgt ori";
    begin
        if not EventMgt.IsEventAvailable(Line."Event Type") then begin
            Skip(Line, 'event app missing');
            exit(false);
        end;
        if (Line."Enabled Company" <> CompanyName()) or (Line."Enabled Environment" <> EventMgt.EnvironmentKey()) then begin
            Skip(Line, 'turned on in another company or environment');
            exit(false);
        end;
        exit(true);
    end;

    local procedure IsStoppedByChain(Line: Record "Playbook Event ori"; var ReasonCode: Text; var ReasonText: Text): Boolean
    var
        Chain: Codeunit "Playbook Event Chain ori";
        ChainCodes: List of [Text];
    begin
        ChainCodes := Chain.Current();
        if ChainCodes.Contains(Line."Playbook Code") then begin
            ReasonCode := 'same playbook already in the chain';
            ReasonText := StrSubstNo(SamePlaybookErr, Line."Playbook Code");
            exit(true);
        end;
        if ChainCodes.Count() >= MaxDepth() then begin
            ReasonCode := 'chain depth reached';
            ReasonText := StrSubstNo(DepthErr, MaxDepth());
            exit(true);
        end;
        exit(false);
    end;

    /// <summary>Only the code: the error text can hold customer data.</summary>
    local procedure CheckFailedCode(): Text
    begin
        exit('check failed: ' + GetLastErrorCode());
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

    /// <summary>
    /// Runs the lines and puts the shared workspace back afterwards, because the event can come from a step of another run
    /// that still needs its own values.
    /// </summary>
    local procedure RunSyncLines(var TempLine: Record "Playbook Event ori" temporary; SyncLines: List of [Code[20]]; Requests: Dictionary of [Code[20], Text]; var StopTexts: Dictionary of [Code[20], Text]; var SyncErrors: Dictionary of [Code[20], Text])
    var
        Workspace: Codeunit "Playbook Workspace ori";
        OuterData: JsonObject;
        OuterStepDepth: Integer;
        LineCode: Code[20];
    begin
        OuterData := Workspace.GetData().Clone().AsObject();
        OuterStepDepth := Workspace.GetStepDepth();
        foreach LineCode in SyncLines do begin
            TempLine.Get(LineCode);
            RunSync(TempLine, Requests.Get(LineCode), StopTexts, SyncErrors);
        end;
        Workspace.SetData(OuterData);
        Workspace.SetStepDepth(OuterStepDepth);
    end;

    /// <summary>Completed is a yes, a Stop with error step is a no, and everything else is no answer.</summary>
    [InherentPermissions(PermissionObjectType::TableData, Database::"Playbook Instance ori", 'r')]
    local procedure RunSync(Line: Record "Playbook Event ori"; Request: Text; var StopTexts: Dictionary of [Code[20], Text]; var SyncErrors: Dictionary of [Code[20], Text])
    var
        Instance: Record "Playbook Instance ori";
        SyncRun: Codeunit "Playbook Event Sync ori";
        EventMgt: Codeunit "Playbook Event Mgt ori";
        ReadScope: Codeunit "Playbook Read Scope ori";
        InstanceId: Guid;
        ReasonCode: Text;
        Reason: Text;
        NoticeText: Text;
        HasInstance: Boolean;
    begin
        SyncRun.SetRun(Line."Playbook Code", Line.Code, Request);
        SyncRun.SetAtOnce();
        if EventMgt.IsDocumentCheck(Line."Event Type") then
            BindSubscription(ReadScope);
        ClearLastError();
        if not SyncRun.Run() then begin
            ReasonCode := 'run failed: ' + GetLastErrorCode();
            Reason := GetLastErrorText();
        end;
        if SyncRun.TryGetInstanceId(InstanceId) then begin
            Instance.SetLoadFields(Status, "Error Text", "Authored Stop");
            HasInstance := Instance.Get(InstanceId);
        end;
        if HasInstance and (Instance.Status = Instance.Status::Failed) and Instance."Authored Stop" then begin
            LogSkip(Line, 'stopped by the playbook', InstanceId);
            StopTexts.Add(Line.Code, Instance."Error Text");
            exit;
        end;

        // A playbook that was refused has not given an answer, also when the playbook that started it went on (#463).
        if ReadScope.GetRefusal() <> '' then begin
            AddNoAnswer(Line, 'the playbook can change data', ReadScope.GetRefusal(), ReadScope.GetRefusal(), InstanceId, StopTexts, SyncErrors);
            exit;
        end;
        if ReasonCode = '' then
            case true of
                not HasInstance:
                    ReasonCode := 'no run found';
                Instance.Status = Instance.Status::Completed:
                    exit;
                Instance.Status = Instance.Status::Failed:
                    begin
                        ReasonCode := 'run failed';
                        Reason := Instance."Error Text";
                        NoticeText := SyncRun.GetFailedText(Reason);
                    end;
                else begin
                    ReasonCode := 'run not completed';
                    Reason := StrSubstNo(NotCompletedErr, Line."Playbook Code", Instance.Status);
                end;
            end;
        if Reason = '' then
            Reason := StrSubstNo(NoResultErr, Line."Playbook Code");
        if NoticeText = '' then
            NoticeText := Reason;
        AddNoAnswer(Line, ReasonCode, Reason, NoticeText, InstanceId, StopTexts, SyncErrors);
    end;

    local procedure NoAnswer(Line: Record "Playbook Event ori"; ReasonCode: Text; Reason: Text; var StopTexts: Dictionary of [Code[20], Text]; var SyncErrors: Dictionary of [Code[20], Text])
    var
        NoInstanceId: Guid;
    begin
        AddNoAnswer(Line, ReasonCode, Reason, Reason, NoInstanceId, StopTexts, SyncErrors);
    end;

    /// <summary>The line decides: Stop gives the user an error, Continue a notification.</summary>
    local procedure AddNoAnswer(Line: Record "Playbook Event ori"; ReasonCode: Text; Reason: Text; NoticeText: Text; InstanceId: Guid; var StopTexts: Dictionary of [Code[20], Text]; var SyncErrors: Dictionary of [Code[20], Text])
    begin
        LogSkip(Line, ReasonCode, InstanceId);
        if Line."If Check Cannot Run" = Line."If Check Cannot Run"::Continue then begin
            SyncErrors.Add(Line.Code, StrSubstNo(DescriptionTok, Line.Code, NoticeText));
            exit;
        end;
        if Line.Description = '' then
            StopTexts.Add(Line.Code, StrSubstNo(NoAnswerShortErr, Line.Code, Reason))
        else
            StopTexts.Add(Line.Code, StrSubstNo(NoAnswerErr, Line.Code, Line.Description, Reason));
    end;

    /// <summary>One error with the texts of all lines that stop, in the order of their codes.</summary>
    local procedure RaiseStops(var TempLine: Record "Playbook Event ori" temporary; StopTexts: Dictionary of [Code[20], Text])
    var
        TypeHelper: Codeunit "Type Helper";
        StopError: ErrorInfo;
    begin
        if StopTexts.Count() = 0 then
            exit;
        // An ErrorInfo message is shown as it is; Error(Text) would read %1 and a backslash in the author's text.
        StopError.Message := JoinTexts(TempLine, StopTexts, TypeHelper.LFSeparator());
        StopError.DataClassification := DataClassification::CustomerContent;
        Error(StopError);
    end;

    local procedure JoinTexts(var TempLine: Record "Playbook Event ori" temporary; Texts: Dictionary of [Code[20], Text]; Separator: Text) Result: Text
    begin
        if TempLine.FindSet() then
            repeat
                if Texts.ContainsKey(TempLine.Code) then begin
                    if Result <> '' then
                        Result += Separator;
                    Result += Texts.Get(TempLine.Code);
                end;
            until TempLine.Next() = 0;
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
        if not TryGetEntryRights(HasTableRights) then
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

    /// <summary>
    /// The standard check above asks WritePermission, which does not tell the right to insert from the right to modify, and it
    /// has let through a user who may not insert. Queueing needs both; indirect rights are enough.
    /// </summary>
    [TryFunction]
    local procedure TryGetEntryRights(var HasEntryRights: Boolean)
    var
        TempPermission: Record "Expanded Permission" temporary;
        UserPermissions: Codeunit "User Permissions";
    begin
        TempPermission := UserPermissions.GetEffectivePermission(TempPermission."Object Type"::"Table Data", Database::"Job Queue Entry");
        HasEntryRights :=
            (TempPermission."Insert Permission" <> TempPermission."Insert Permission"::" ") and
            (TempPermission."Modify Permission" <> TempPermission."Modify Permission"::" ");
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
    local procedure AtLimit(Line: Record "Playbook Event ori"): Boolean
    var
        Instance: Record "Playbook Instance ori";
        JobQueueEntry: Record "Job Queue Entry";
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
        exit(Started >= MaxPerHour());
    end;

    /// <summary>Written after the runs at once and after a possible error: it opens a transaction in which they could not run.</summary>
    [InherentPermissions(PermissionObjectType::TableData, Database::"Playbook Event ori", 'rm')]
    local procedure TurnOff(Line: Record "Playbook Event ori")
    var
        Stored: Record "Playbook Event ori";
    begin
        if Stored.Get(Line.Code) then begin
            Stored.Enabled := false;
            Stored.Modify(false);
        end;
        Skip(Line, 'more than 1000 events in an hour, the line is turned off');
    end;

    local procedure NotifyErrors(var TempLine: Record "Playbook Event ori" temporary; SyncErrors: Dictionary of [Code[20], Text])
    var
        ErrorNotification: Notification;
    begin
        if (SyncErrors.Count() = 0) or not IsGuiAllowed() then
            exit;
        ErrorNotification.Message := JoinTexts(TempLine, SyncErrors, ' ');
        ErrorNotification.Send();
    end;

    /// <summary>The results of a sent document, for its one notification per send. No line has stopped, so a line without an error is completed.</summary>
    local procedure CollectResults(var TempLine: Record "Playbook Event ori" temporary; SyncLines: List of [Code[20]]; SyncErrors: Dictionary of [Code[20], Text])
    var
        DocSending: Codeunit "Playbook Doc Sending ori";
    begin
        if TempLine.FindSet() then
            repeat
                if SyncErrors.ContainsKey(TempLine.Code) then
                    DocSending.AddResult(SyncErrors.Get(TempLine.Code))
                else
                    if SyncLines.Contains(TempLine.Code) then
                        DocSending.AddResult(StrSubstNo(RanLbl, TempLine.Code, TempLine."Playbook Code"));
            until TempLine.Next() = 0;
    end;

    /// <summary>Writes to telemetry why a line, or a part of its request, was left out.</summary>
    procedure Skip(Line: Record "Playbook Event ori"; ReasonCode: Text)
    var
        NoInstanceId: Guid;
    begin
        LogSkip(Line, ReasonCode, NoInstanceId);
    end;

    /// <summary>Reason codes only. The text of an error can hold customer data; it is in the run log.</summary>
    local procedure LogSkip(Line: Record "Playbook Event ori"; ReasonCode: Text; InstanceId: Guid)
    var
        Chain: Codeunit "Playbook Event Chain ori";
        Dimensions: Dictionary of [Text, Text];
    begin
        Dimensions.Add('Category', CategoryTok);
        Dimensions.Add('setupCode', Line.Code);
        Dimensions.Add('playbookCode', Line."Playbook Code");
        Dimensions.Add('reason', ReasonCode);
        Dimensions.Add('chain', Chain.CurrentAsText());
        if not IsNullGuid(InstanceId) then
            Dimensions.Add('instanceId', Format(InstanceId, 0, 4));
        Session.LogMessage('ORI-ORC-EVT1', StrSubstNo(SkippedTok, ReasonCode), Verbosity::Warning, DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, Dimensions);
        OnAfterSkip(Line.Code, ReasonCode, Dimensions);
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

    /// <summary>Lets tests read which exception was used.</summary>
    [InternalEvent(false)]
    local procedure OnAfterException(Dimensions: Dictionary of [Text, Text])
    begin
    end;

    /// <summary>Lets tests read why a line did not start.</summary>
    [InternalEvent(false)]
    local procedure OnAfterSkip(SetupCode: Code[20]; Reason: Text; Dimensions: Dictionary of [Text, Text])
    begin
    end;
}
