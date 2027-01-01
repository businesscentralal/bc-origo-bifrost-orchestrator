/// <summary>
/// Playbook orchestrator. Reads a playbook definition, executes steps in sequence,
/// handles foreach iteration over response arrays, applies bindings between steps,
/// evaluates success conditions, and logs all execution detail.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;
using System.Utilities;

codeunit 10035547 "Playbook Runner ori"
{
    Access = Internal;
    Permissions = tabledata "Playbook ori" = RM,
                  tabledata "Playbook Step ori" = R,
                  tabledata "Playbook Condition ori" = R,
                  tabledata "Playbook Instance ori" = RIMD,
                  tabledata "Playbook Step Log ori" = RIMD,
                  tabledata "Playbook Wait ori" = R;

    var
        JsonHelper: Codeunit "Playbook JSON Helper ori";
        LogMgt: Codeunit "Playbook Log Mgt ori";
        Workspace: Codeunit "Playbook Workspace ori";
        PreviewCountMgt: Codeunit "Playbook Preview Count ori";
        CommitGroup: Codeunit "Playbook Effect Guard ori";
        CopyDeletes: Codeunit "Copy Delete Registry ori";
        HeaderStamp: Codeunit "Playbook Header Stamp ori";
        WaitMgt: Codeunit "Playbook Wait Mgt ori";
        CopyCommon: Codeunit "Copy Msg Common ori";
        PlaybookNotFoundErr: Label 'Playbook %1 not found.', Comment = '%1 = playbook code, is-IS=Keðja %1 fannst ekki.';
        StepNotFoundErr: Label 'Step %1 not found in playbook %2.', Comment = '%1 = step no, %2 = playbook code, is-IS=Skref %1 fannst ekki í keðju %2.';
        MaxIterationsErr: Label 'Step %1 exceeded max iterations (%2).', Comment = '%1 = step no, %2 = max, is-IS=Skref %1 fór yfir hámarksfjölda ítrana (%2).';
        CheckAnsweredNoTok: Label 'Check answered no.', Comment = 'is-IS=Athugun svaraði nei.';
        UnsupportedKindErr: Label 'This playbook step kind is not supported.', Comment = 'is-IS=Þessi tegund keðjuskrefs er ekki studd.';
        SkippedByStartCondTok: Label 'Skipped: start conditions not met.', Comment = 'is-IS=Sleppt: upphafsskilyrði ekki uppfyllt.';
        SkippedPriorFailedTok: Label 'Skipped: prior step failed for this item.', Comment = 'is-IS=Sleppt: fyrra skref mistókst fyrir þennan hlut.';
        RunFailedAtStepErr: Label 'Step %1 failed: %2', Comment = '%1 = step no, %2 = the error text of that step, is-IS=Skref %1 mistókst: %2';
        RunFailedAtStepNoReasonErr: Label 'Step %1 failed.', Comment = '%1 = step no, is-IS=Skref %1 mistókst.';
        GroupRolledBackTok: Label 'Rolled back: step %1 failed for this item, so the writes of this step for the item were undone.', Comment = '%1 = failed step no, is-IS=Bakkað: skref %1 mistókst fyrir þennan hlut, svo breytingar þessa skrefs fyrir hlutinn voru afturkallaðar.';
        GroupNotRunTok: Label 'Not run: step %1 failed for this item.', Comment = '%1 = failed step no, is-IS=Ekki keyrt: skref %1 mistókst fyrir þennan hlut.';
        GroupInPagedBlockErr: Label 'Step %1 has Commit After Step off inside a paged block. Groups inside paged blocks are not supported; turn Commit After Step back on or move the steps out of the block.', Comment = '%1 = step no, is-IS=Skref %1 er með slökkt á Bóka eftir skref innan síðaðrar blokkar. Hópar innan síðaðra blokka eru ekki studdir; kveiktu aftur á Bóka eftir skref eða færðu skrefin út úr blokkinni.';
        NotDoneYetTok: Label 'Attempt %1 of %2: not done yet.', Comment = '%1 = attempt no, %2 = largest number of attempts, is-IS=Tilraun %1 af %2: ekki lokið enn.';
        AttemptsUsedUpErr: Label 'Attempts used up: step %1 was not done after attempt %2 of %3.', Comment = '%1 = step no, %2 = attempt no, %3 = largest number of attempts, is-IS=Tilraunir uppurnar: skrefi %1 var ekki lokið eftir tilraun %2 af %3.';
        TimeUsedUpErr: Label 'Attempts used up: step %1 was not done within 7 days (attempt %2).', Comment = '%1 = step no, %2 = attempt no, is-IS=Tilraunir uppurnar: skrefi %1 var ekki lokið innan 7 daga (tilraun %2).';
        DonePathMissingErr: Label 'No answer had the path %1 of the Done condition; check the spelling.', Comment = '%1 = one or more paths, is-IS=Ekkert svar innihélt slóðina %1 í skilyrðinu Lokið; athugaðu stafsetninguna.';
        StoppedInAttemptTok: Label 'The run was stopped during this attempt.', Comment = 'is-IS=Keyrslan var stöðvuð meðan á þessari tilraun stóð.';
        PagedWithoutTotalErr: Label 'Step %1 cannot read %2 in pages: the answer has no whole number in noOfRecords, or in total beside skip and take, so the playbook cannot know that it has read everything.', Comment = '%1 = step no, %2 = message type, is-IS=Skref %1 getur ekki lesið %2 í síðum: svarið er hvorki með heila tölu í noOfRecords né í total ásamt skip og take, svo keðjan getur ekki vitað hvort hún hefur lesið allt.';
        SearchNoSourceErr: Label 'Step %1 cannot search: step %2 has no stored answer.', Comment = '%1 = step no, %2 = source step no, is-IS=Skref %1 getur ekki leitað: skref %2 er ekki með vistað svar.';
        SearchNoAnswerErr: Label 'Step %1 cannot judge the item: the answer is empty or not JSON.', Comment = '%1 = step no, is-IS=Skref %1 getur ekki metið hlutinn: svarið er autt eða ekki JSON.';
        SearchNoConditionErr: Label 'Step %1 cannot judge the item: the step has no Success conditions.', Comment = '%1 = step no, is-IS=Skref %1 getur ekki metið hlutinn: skrefið hefur engin skilyrði um árangur.';
        SearchNoListTxt: Label 'Nothing to try: the path %1 is not found in the answer of step %2 or is not a list.', Comment = '%1 = array path, %2 = source step no, is-IS=Ekkert að reyna: slóðin %1 finnst ekki í svari skrefs %2 eða er ekki listi.';
        SearchEmptyListTxt: Label 'Nothing to try: the list %1 from step %2 is empty.', Comment = '%1 = array path, %2 = source step no, is-IS=Ekkert að reyna: listinn %1 úr skrefi %2 er tómur.';
        NotTriedTxt: Label 'The search stopped. Items not tried: %1.', Comment = '%1 = number of items, is-IS=Leitin var stöðvuð. Fjöldi hluta sem ekki var reyndur: %1.';
        LaterPagesNotReadTxt: Label 'Later pages were not read.', Comment = 'is-IS=Síðari síður voru ekki lesnar.';
        LockRestartNextStepTok: Label 'Nothing from this run was saved and no step that ran reaches outside Business Central. You can start the whole run again.', Comment = 'is-IS=Ekkert úr þessari keyrslu var vistað og ekkert skref sem keyrði nær út fyrir Business Central. Hægt er að ræsa alla keyrsluna aftur.';
        LockCheckNextStepTok: Label 'Part of the run may be done. The first step that did not complete is step %1. Check what was saved or sent before you start the run again.', Comment = '%1 = step no, is-IS=Hluta keyrslunnar gæti verið lokið. Fyrsta skrefið sem kláraðist ekki er skref %1. Athugaðu hvað var vistað eða sent áður en þú ræsir keyrsluna aftur.';
        LockCheckItemsNextStepTok: Label 'Part of the run may be done, and some items of step %1 may be done. Step %1 is the first step that did not complete. Check what was saved or sent before you start the run again.', Comment = '%1 = step no, is-IS=Hluta keyrslunnar gæti verið lokið og sumum hlutum í skrefi %1 gæti verið lokið. Skref %1 er fyrsta skrefið sem kláraðist ekki. Athugaðu hvað var vistað eða sent áður en þú ræsir keyrsluna aftur.';
        CallMade: Boolean;
        CallLocked: Boolean;
        CallRaised: Boolean;
        GroupMemberLocked: Boolean;
        GroupDeleting: Boolean;
        UnsafeUnitRan: Boolean;
        // #612: by step number, for the first failed call of each step.
        FailedUnitUnsafe: Dictionary of [Integer, Boolean];
        LockCanRestart: Dictionary of [Integer, Boolean];
        LockFirstStepNos: Dictionary of [Integer, Integer];
        LockPerItemStepNos: List of [Integer];
        PerItemResults: Dictionary of [Text, Boolean];
        InPagedBlock: Boolean;
        PagedRecordsRemain: Boolean;
        SearchFailed: Boolean;
        SearchEndStepNo: Integer;
        PageItemOffset: Integer;
        CurrentPageNo: Integer;
        // #589: steps whose called playbook failed and that are not marked yet, and for each the number of steps that had failed the run before it.
        FailedCallStepNos: List of [Integer];
        FailedCallPositions: List of [Integer];
        RunStartTime: DateTime;
        GroupMembers: List of [Integer];
        GroupRequestTexts: Dictionary of [Integer, Text];
        GroupResponseTexts: Dictionary of [Integer, Text];
        GroupDurations: Dictionary of [Integer, Duration];
        GroupPlaybookCode: Code[20];
        GroupInitialRequestText: Text;
        GroupIterationNo: Integer;
        RunFailedStepNo: Integer;
        // #501: for each commit group member that ended Failed, the member that caused it the first time (itself when it failed on its own).
        GroupCauseStepNos: Dictionary of [Integer, Integer];
        GroupCurrentIndex: Integer;
        GroupIsIterated: Boolean;
        SavedInstanceId: Guid;
        InstanceSaved: Boolean;
        AnyStepDispatched: Boolean;
        ResumedInstanceId: Guid;
        ResumePending: Boolean;
        RetrySkipCall: Boolean;
        RetryAttemptNo: Integer;
        RunLeft: Boolean;
        RunStopped: Boolean;
        RunStopText: Text;
        ChildStopEndingText: Text;
        StopWithoutTextErr: Label 'Step %1 stopped the run without an error text.', Comment = '%1 = step no, is-IS=Skref %1 stöðvaði keyrsluna án villutexta.';
        StopMissingReferenceTok: Label 'The reference %1 could not be filled in.', Comment = '%1 = workspace reference, is-IS=Ekki tókst að fylla út tilvísunina %1.';
        QueuedRun: Boolean;
        EventSetupCode: Code[20];
        EventAtOnce: Boolean;
        QueuedPlaybookCode: Code[20];
        QueuedInitialRequest: Text;
        RequestFilledIn: Boolean;

    /// <summary>
    /// Runs the members of one Commit After Step group for one item (issue #288). RunGroupItem calls this trigger on a
    /// second instance of this codeunit inside a Codeunit.Run scope, after SetupGroupItem. Every member is dispatched through
    /// Msg Executor ori with Omit Commit and a plain Run (no return value), so a failing member raises and the scope rolls
    /// back the whole item; RunGroupItem commits once after the scope succeeds and writes the step log after a rollback.
    /// The per-member results stay readable on the instance after a failed run.
    /// </summary>
    trigger OnRun()
    var
        Step: Record "Playbook Step ori";
        MsgExecutor: Codeunit "Msg Executor ori";
        EffectGuard: Codeunit "Playbook Effect Guard ori";
        ResponseScrub: Codeunit "Playbook Response Scrub ori";
        InitialRequest: BigText;
        FinalResponse: BigText;
        RequestJson: JsonObject;
        ResponseJson: JsonObject;
        RequestText: Text;
        ResponseText: Text;
        ErrorText: Text;
        StartTime: DateTime;
        Index: Integer;
        InstanceId: Guid;
        UsesRunRequest: Boolean;
        CallCode: Text;
    begin
        if not IsNullGuid(ResumedInstanceId) then begin
            ResumeRun(ResumedInstanceId);
            exit;
        end;
        if QueuedRun then begin
            InitialRequest.AddText(QueuedInitialRequest);
            Run(QueuedPlaybookCode, InitialRequest, FinalResponse, InstanceId);
            exit;
        end;
        GroupMemberLocked := false;
        GroupDeleting := false;
        for Index := 1 to GroupMembers.Count() do begin
            GroupCurrentIndex := Index;
            CopyDeletes.SetMember(Index);
            Step.Get(GroupPlaybookCode, GroupMembers.Get(Index));

            Clear(RequestJson);
            RequestText := Step.GetRequestTemplate();
            UsesRunRequest := (RequestText = '') and not GroupIsIterated;
            if UsesRunRequest then
                RequestText := GroupInitialRequestText;
            if RequestText <> '' then
                RequestJson.ReadFrom(RequestText);
            ErrorText := '';
            if not (RequestFilledIn and UsesRunRequest) then
                if not JsonHelper.TryResolveWorkspaceRefs(RequestJson, ErrorText) then
                    Error(ErrorText);
            // #361: process true is refused on the resolved request, before the import handler runs.
            EffectGuard.CheckResolvedImportRequest(Step."Step No.", Step."Message Type", RequestJson);
            RequestJson.WriteTo(RequestText);
            GroupRequestTexts.Set(Index, RequestText);

            StartTime := CurrentDateTime();
            MsgExecutor.SetParameters(Step."Message Type", '', RequestText);
            MsgExecutor.SetOmitCommit(true, Step."Playbook Code", Step."Step No.");
            // RunGroupItem puts the depth back when a member fails.
            Workspace.EnterStep();
            ClearLastError();
            MsgExecutor.Run();
            CallCode := GetLastErrorCode();
            Workspace.LeaveStep();
            ResponseText := MsgExecutor.GetResponseText();
            ResponseScrub.Scrub(Workspace.MessageTypeToText(Step."Message Type"), ResponseText);
            GroupResponseTexts.Set(Index, ResponseText);
            GroupDurations.Set(Index, CurrentDateTime() - StartTime);

            // A member that answers status Error fails the item: the group is all or nothing.
            ErrorText := '';
            if JsonHelper.IsErrorResponse(ResponseText, ErrorText, Step."Step No.") then begin
                // #612: kept before the runner raises its own error, which replaces the platform code.
                GroupMemberLocked := JsonHelper.IsLockAnswer(Step."Message Type", ResponseText, CallCode, false);
                Error(ErrorText);
            end;
            if Step.HasConditions("Playbook Cond. Type ori"::Success) then begin
                Clear(ResponseJson);
                if not ((ResponseText <> '') and ResponseJson.ReadFrom(ResponseText)) then
                    Error(JsonHelper.DescribeStepFailure(ResponseText, Step."Playbook Code", Step."Step No.", "Playbook Cond. Type ori"::Success));
                if not JsonHelper.EvaluateConditionSet(ResponseJson, Step."Playbook Code", Step."Step No.", "Playbook Cond. Type ori"::Success) then
                    Error(JsonHelper.DescribeStepFailure(ResponseText, Step."Playbook Code", Step."Step No.", "Playbook Cond. Type ori"::Success));
            end;

            // The next member may refer to this member's result for the same item.
            Workspace.WriteFromResponse(Step."Step No.", GroupIterationNo, GroupIsIterated, ResponseText, Step."Result Log Paths");
        end;
        GroupDeleting := true;
        for Index := GroupMembers.Count() downto 1 do begin
            GroupCurrentIndex := Index;
            CopyDeletes.DeleteMember(Index);
        end;
        GroupCurrentIndex := 0;
    end;

    /// <summary>Marks the run as started by an event line; call before Run.</summary>
    /// <param name="NewSetupCode">The event line.</param>
    internal procedure SetEventSetupCode(NewSetupCode: Code[20])
    begin
        EventSetupCode := NewSetupCode;
    end;

    /// <summary>Marks that a user waits for the answer of the run (issue #462); call before Run. Such a run cannot wait for a later attempt.</summary>
    internal procedure SetEventAtOnce()
    begin
        EventAtOnce := true;
    end;

    /// <summary>Prepares a queued run in a Codeunit.Run scope so its caller can restore language after an error.</summary>
    /// <param name="PlaybookCode">The queued playbook.</param>
    /// <param name="InitialRequestText">The queued initial JSON request or template.</param>
    procedure SetupQueuedRun(PlaybookCode: Code[20]; InitialRequestText: Text)
    begin
        QueuedRun := true;
        QueuedPlaybookCode := PlaybookCode;
        QueuedInitialRequest := InitialRequestText;
    end;

    /// <summary>Prepares the continuation of a claimed waiting run in a Codeunit.Run scope (issue #430).</summary>
    /// <param name="InstanceId">The run.</param>
    /// <param name="SkipCall">True when no attempt is left and the step ends without a call.</param>
    procedure SetupResumedRun(InstanceId: Guid; SkipCall: Boolean)
    begin
        ResumedInstanceId := InstanceId;
        RetrySkipCall := SkipCall;
    end;

    /// <summary>
    /// Marks that a step of another playbook sent the initial request (#559); call before Run. That step has already
    /// filled in its references, so a step without a request template sends the request unchanged.
    /// </summary>
    internal procedure SetRequestFilledIn()
    begin
        RequestFilledIn := true;
    end;

    /// <summary>Prepares the scope for one item; call before Run.</summary>
    /// <param name="NewPlaybookCode">The playbook.</param>
    /// <param name="NewMembers">The member step numbers in run order.</param>
    /// <param name="NewIterationNo">The item index, or the page number when the group does not iterate.</param>
    /// <param name="NewIsIterated">True when the members iterate.</param>
    /// <param name="NewInitialRequestText">The run's initial request, used by a non-iterating member without a template.</param>
    procedure SetupGroupItem(NewPlaybookCode: Code[20]; NewMembers: List of [Integer]; NewIterationNo: Integer; NewIsIterated: Boolean; NewInitialRequestText: Text)
    begin
        GroupPlaybookCode := NewPlaybookCode;
        GroupMembers := NewMembers;
        GroupIterationNo := NewIterationNo;
        GroupIsIterated := NewIsIterated;
        GroupInitialRequestText := NewInitialRequestText;
        Clear(GroupRequestTexts);
        Clear(GroupResponseTexts);
        Clear(GroupDurations);
        GroupCurrentIndex := 0;
    end;

    /// <summary>The 1-based position of the member that failed in the last run, or 0 when the run succeeded.</summary>
    /// <returns>The member position.</returns>
    procedure GetGroupFailedIndex(): Integer
    begin
        exit(GroupCurrentIndex);
    end;

    /// <summary>The resolved request of a member in the last run.</summary>
    /// <param name="Index">The 1-based member position.</param>
    /// <returns>The request text, or an empty text when the member did not get that far.</returns>
    procedure GetGroupRequestText(Index: Integer): Text
    begin
        if GroupRequestTexts.ContainsKey(Index) then
            exit(GroupRequestTexts.Get(Index));
    end;

    /// <summary>The response of a member in the last run.</summary>
    /// <param name="Index">The 1-based member position.</param>
    /// <returns>The response text, or an empty text.</returns>
    procedure GetGroupResponseText(Index: Integer): Text
    begin
        if GroupResponseTexts.ContainsKey(Index) then
            exit(GroupResponseTexts.Get(Index));
    end;

    /// <summary>The run time of a member in the last run.</summary>
    /// <param name="Index">The 1-based member position.</param>
    /// <returns>The duration, or 0.</returns>
    procedure GetGroupDuration(Index: Integer): Duration
    begin
        if GroupDurations.ContainsKey(Index) then
            exit(GroupDurations.Get(Index));
    end;

    /// <summary>
    /// Runs a playbook to completion.
    /// </summary>
    /// <param name="PlaybookCode">The playbook to execute.</param>
    /// <param name="InitialRequest">Initial request parameters as BigText (JSON). Can be empty.</param>
    /// <param name="FinalResponse">Receives the last step's response as BigText.</param>
    /// <param name="InstanceId">Receives the execution instance ID.</param>
    procedure Run(PlaybookCode: Code[20]; var InitialRequest: BigText; var FinalResponse: BigText; var InstanceId: Guid)
    begin
        StartRun(PlaybookCode, InitialRequest, FinalResponse, InstanceId, 0);
    end;

    /// <summary>Runs a playbook starting from a specific step, using pre-loaded ResponseStore entries.</summary>
    procedure Run(PlaybookCode: Code[20]; var InitialRequest: BigText; var FinalResponse: BigText; var InstanceId: Guid; StartStepNo: Integer)
    begin
        StartRun(PlaybookCode, InitialRequest, FinalResponse, InstanceId, StartStepNo);
    end;

    local procedure StartRun(PlaybookCode: Code[20]; var InitialRequest: BigText; var FinalResponse: BigText; var InstanceId: Guid; StartStepNo: Integer)
    var
        Playbook: Record "Playbook ori";
        PlaybookStep: Record "Playbook Step ori";
        EventChain: Codeunit "Playbook Event Chain ori";
        ReadScope: Codeunit "Playbook Read Scope ori";
        ResponseStore: Dictionary of [Integer, JsonObject];
        InitialRequestText: Text;
        RefusalText: Text;
        NextStepText: Text;
        StepsExecuted: Integer;
        StepsFailed: Integer;
        ItemsProcessed: Integer;
    begin
        StepsExecuted := 0;
        StepsFailed := 0;
        ItemsProcessed := 0;
        EventChain.Add(PlaybookCode);
        BindSubscription(EventChain);
        if not Playbook.Get(PlaybookCode) then
            Error(PlaybookNotFoundErr, PlaybookCode);

        // #430: a run that could not wait is refused before anything is written or called.
        RefusalText := WaitMgt.GetStartRefusal(PlaybookCode, Workspace.IsInsideStep(), EventAtOnce, NextStepText);
        if RefusalText <> '' then
            Error('%1 %2', RefusalText, NextStepText);

        // #463: a playbook that checks a document may only read. Asked again for every playbook that it starts.
        ReadScope.CheckStart(PlaybookCode);

        InitialRequestText := BigTextToText(InitialRequest);
        if InitialRequestText = '' then begin
            InitialRequestText := Playbook.GetInitialRequestTemplate();
            RequestFilledIn := false;
        end;

        Workspace.Reset();
        StoreInitialRequest(InitialRequestText);
        InstanceSaved := false;
        AnyStepDispatched := false;
        ResumePending := false;
        RunStopped := false;
        RunStopText := '';
        Clear(UnsafeUnitRan);
        Clear(FailedUnitUnsafe);
        Clear(LockCanRestart);
        Clear(LockFirstStepNos);
        Clear(LockPerItemStepNos);
        InstanceId := LogMgt.CreateInstance(PlaybookCode, InitialRequestText);
        RunStartTime := CurrentDateTime();
        MarkEventRun(InstanceId);
        SaveInstance(PlaybookCode, InstanceId);
        OnAfterInstanceSaved(PlaybookCode, InstanceId);
        Workspace.BeginRun(PlaybookCode, Playbook.Description, InstanceId);

        if StartStepNo = 0 then begin
            PlaybookStep.SetRange("Playbook Code", PlaybookCode);
            PlaybookStep.SetCurrentKey("Playbook Code", "Step No.");
            if not PlaybookStep.FindFirst() then begin
                LogMgt.CompleteInstance(InstanceId, "Playbook Inst. Status ori"::Completed, 0, 0, 0, '');
                HeaderStamp.StampAndCommit(PlaybookCode);
                exit;
            end;
            StartStepNo := PlaybookStep."Step No.";
        end;

        RunSteps(PlaybookCode, InstanceId, InitialRequestText, StartStepNo, ResponseStore, StepsExecuted, StepsFailed, ItemsProcessed, FinalResponse);
    end;

    /// <summary>
    /// Continues a saved run at its waiting step (issue #430), only from what is saved in the database. The caller has
    /// claimed the run. Nothing before the waiting step is run again.
    /// </summary>
    local procedure ResumeRun(InstanceId: Guid)
    var
        Wait: Record "Playbook Wait ori";
        Instance: Record "Playbook Instance ori";
        EventChain: Codeunit "Playbook Event Chain ori";
        FinalResponse: BigText;
        ResponseStore: Dictionary of [Integer, JsonObject];
        State: JsonObject;
        Saved: JsonObject;
        Token: JsonToken;
        KeyName: Text;
        StepNo: Integer;
        StepsExecuted: Integer;
        StepsFailed: Integer;
        ItemsProcessed: Integer;
    begin
        Wait.Get(InstanceId);
        Instance.SetLoadFields("Started At");
        Instance.Get(InstanceId);
        State := Wait.GetState();

        // The job that continues a run is a new session: the playbooks that led to the run are read from the saved state.
        if State.Get('eventChain', Token) then
            EventChain.AddChain(Token.AsValue().AsText())
        else
            EventChain.Add(Wait."Playbook Code");
        BindSubscription(EventChain);

        Workspace.Restore(State.GetObject('workspace'));
        Saved := State.GetObject('responses');
        foreach KeyName in Saved.Keys() do begin
            Saved.Get(KeyName, Token);
            Evaluate(StepNo, KeyName, 9);
            ResponseStore.Add(StepNo, Token.AsObject());
        end;
        Clear(PerItemResults);
        Saved := State.GetObject('itemResults');
        foreach KeyName in Saved.Keys() do
            PerItemResults.Add(KeyName, Saved.GetBoolean(KeyName));
        // A run saved before #501 has no causes.
        if State.Get('groupCauses', Token) then begin
            Saved := Token.AsObject();
            foreach KeyName in Saved.Keys() do begin
                Evaluate(StepNo, KeyName, 9);
                GroupCauseStepNos.Set(StepNo, Saved.GetInteger(KeyName));
            end;
        end;
        // A run saved before #559 has no mark: its request is filled in as before.
        RequestFilledIn := State.Contains('requestFilledIn');
        StepsExecuted := State.GetInteger('stepsExecuted');
        StepsFailed := State.GetInteger('stepsFailed');
        ItemsProcessed := State.GetInteger('itemsProcessed');

        RunStartTime := Instance."Started At";
        SavedInstanceId := InstanceId;
        InstanceSaved := true;
        AnyStepDispatched := true;
        ResumePending := not (Wait.Phase in [Wait.Phase::"Confirmation Claimed", Wait.Phase::"Confirmation Queued"]);
        if not ResumePending then
            Wait."Step No." := State.GetInteger('confirmationNextStep');
        RunSteps(Wait."Playbook Code", InstanceId, State.GetText('initialRequest'), Wait."Step No.", ResponseStore, StepsExecuted, StepsFailed, ItemsProcessed, FinalResponse);
    end;

    /// <summary>Runs the steps from NextStepNo to the end of the playbook and closes the instance, or leaves a saved run at a step that tries again.</summary>
    local procedure RunSteps(PlaybookCode: Code[20]; InstanceId: Guid; InitialRequestText: Text; NextStepNo: Integer; var ResponseStore: Dictionary of [Integer, JsonObject]; StepsExecuted: Integer; StepsFailed: Integer; ItemsProcessed: Integer; var FinalResponse: BigText)
    var
        PlaybookStep: Record "Playbook Step ori";
        ChainEndStep: Record "Playbook Step ori";
        Confirmation: Codeunit "Playbook Confirmation ori";
        LastResponseText: Text;
        StepSuccess: Boolean;
        PlaybookFailed: Boolean;
        RefusalText: Text;
        State: JsonObject;
    begin
        // Step loop
        while NextStepNo > 0 do begin
            if not PlaybookStep.Get(PlaybookCode, NextStepNo) then begin
                FailRunAtMissingStep(PlaybookCode, InstanceId, NextStepNo, StepsExecuted, StepsFailed, ItemsProcessed);
                exit;
            end;

            if PlaybookStep.Disabled then
                NextStepNo := PlaybookStep."Next Step No. (Success)"
            else
                if not ResumePending and not StartConditionsHold(PlaybookStep) then begin
                    RecordSkippedStep(PlaybookStep, InstanceId);
                    NextStepNo := PlaybookStep."Next Step No. (Success)";
                end else begin
                    if PlaybookStep."Step Kind" = PlaybookStep."Step Kind"::WaitForConfirmation then begin
                        State := BuildSavedState(InitialRequestText, ResponseStore, StepsExecuted + 1, StepsFailed, ItemsProcessed);
                        State.Add('confirmationNextStep', PlaybookStep."Next Step No. (Success)");
                        Confirmation.Save(InstanceId, PlaybookStep, State);
                        exit;
                    end;
                    ChildStopEndingText := '';
                    if PlaybookStep."Step Kind" = PlaybookStep."Step Kind"::StopWithError then
                        ExecuteStopStep(PlaybookStep, InstanceId, StepSuccess, StepsExecuted, StepsFailed)
                    else begin
                    if PlaybookStep.Paged then
                        if CommitGroup.FindFlagInPagedBlock(PlaybookStep) <> 0 then
                            FailRunAtRefusedGroup(PlaybookCode, InstanceId, StrSubstNo(GroupInPagedBlockErr, CommitGroup.FindFlagInPagedBlock(PlaybookStep)),
                                StepsExecuted, StepsFailed, ItemsProcessed);
                    if CommitGroup.CommitsWithNext(PlaybookStep) then begin
                        RefusalText := CommitGroup.GetRunRefusal(PlaybookStep);
                        if RefusalText <> '' then
                            FailRunAtRefusedGroup(PlaybookCode, InstanceId, RefusalText, StepsExecuted, StepsFailed, ItemsProcessed);
                        // The group follows the last member's success or failure path.
                        ExecuteCommitGroup(PlaybookStep, InstanceId, InitialRequestText, ResponseStore, StepSuccess, StepsExecuted, StepsFailed, ItemsProcessed, LastResponseText);
                    end else
                    if PlaybookStep.Paged and (PlaybookStep."Step Kind" = PlaybookStep."Step Kind"::Message) then begin
                        ExecutePagedBlock(PlaybookStep, InstanceId, InitialRequestText, ResponseStore, StepSuccess, StepsExecuted, StepsFailed, ItemsProcessed, LastResponseText);
                        InPagedBlock := false;
                        PagedRecordsRemain := false;
                        MarkFailedCalls();
                        // The block can end inside a page. Steps after it number their items from 0 again.
                        PageItemOffset := 0;
                        CurrentPageNo := 0;
                        Clear(PerItemResults);
                        // #558: a search that failed or found nothing takes the failure path of the search step.
                        if not StepSuccess and (SearchEndStepNo <> 0) then
                            PlaybookStep.Get(PlaybookCode, SearchEndStepNo);
                        if StepSuccess then
                            if PlaybookStep."Page Through Step No." > 0 then
                                if ChainEndStep.Get(PlaybookCode, PlaybookStep."Page Through Step No.") then
                                    PlaybookStep := ChainEndStep;
                    end else
                    if PlaybookStep."Retry Until Done" then begin
                        // #430: the run either finishes the step here, or is saved and this session ends.
                        if not ExecuteRetryStep(PlaybookStep, InstanceId, InitialRequestText, ResponseStore, StepSuccess, StepsExecuted, StepsFailed, ItemsProcessed, LastResponseText) then
                            exit;
                    end else
                        ExecuteStep(PlaybookStep, InstanceId, InitialRequestText, ResponseStore, StepSuccess, StepsExecuted, StepsFailed, ItemsProcessed, LastResponseText);
                    end;

                    if StepSuccess then
                        NextStepNo := PlaybookStep."Next Step No. (Success)"
                    else
                        NextStepNo := PlaybookStep."Next Step No. (Failure)";
                    // The run of a playbook called from a step is stopped too when nothing follows that step's failure.
                    if not StepSuccess and (NextStepNo = 0) and (ChildStopEndingText <> '') and not RunStopped then begin
                        RunStopped := true;
                        RunStopText := ChildStopEndingText;
                    end;
                    if RunStopped then
                        NextStepNo := 0;
                end;
        end;

        OnBeforeCompleteRun(PlaybookCode, InstanceId);
        Workspace.CompleteRun(CurrentDateTime() - RunStartTime);
        PlaybookFailed := Workspace.RunFailed();
        if RunStopped then begin
            LogMgt.CompleteStoppedInstance(InstanceId, StepsExecuted, StepsFailed, ItemsProcessed, RunStopText);
            HeaderStamp.StampAndCommit(PlaybookCode);
        end else
        if PlaybookFailed then begin
            LogMgt.CompleteInstance(InstanceId, "Playbook Inst. Status ori"::Failed, StepsExecuted, StepsFailed, ItemsProcessed, BuildRunErrorText(InstanceId));
            HeaderStamp.StampAndCommit(PlaybookCode);
        end else begin
            LogMgt.CompleteInstance(InstanceId, "Playbook Inst. Status ori"::Completed, StepsExecuted, StepsFailed, ItemsProcessed, '');
            HeaderStamp.StampAndCommit(PlaybookCode);
        end;

        TextToBigText(LastResponseText, FinalResponse);
    end;

    /// <summary>
    /// Makes one attempt of a step that tries again (issue #430). The run is saved and claimed before the call. After
    /// the call an error answer takes the error path at once, a Done condition that holds finishes the step, and any
    /// other answer saves the run until its next attempt.
    /// </summary>
    /// <returns>True when the step is finished and the run goes on in this session; false when the run waits or was stopped.</returns>
    local procedure ExecuteRetryStep(PlaybookStep: Record "Playbook Step ori"; InstanceId: Guid; InitialRequestText: Text; var ResponseStore: Dictionary of [Integer, JsonObject]; var StepSuccess: Boolean; var StepsExecuted: Integer; var StepsFailed: Integer; ItemsProcessed: Integer; var LastResponseText: Text): Boolean
    begin
        if ResumePending then
            ResumePending := false
        else begin
            RetrySkipCall := false;
            WaitMgt.SaveFirstAttempt(InstanceId, PlaybookStep, BuildSavedState(InitialRequestText, ResponseStore, StepsExecuted, StepsFailed, ItemsProcessed));
            HeaderStamp.StampAndCommit(PlaybookStep."Playbook Code");
        end;
        RunLeft := false;
        ExecuteSingleStep(PlaybookStep, InstanceId, InitialRequestText, ResponseStore, StepSuccess, StepsExecuted, StepsFailed, LastResponseText);
        if RunLeft then
            HeaderStamp.StampAndCommit(PlaybookStep."Playbook Code");
        exit(not RunLeft);
    end;

    /// <summary>
    /// Decides what the answer of an attempt means, with the saved run locked: not StepSuccess is a real error, a Done
    /// set that holds is success, and otherwise the run is saved (RunLeft) or the attempts are used up.
    /// </summary>
    local procedure JudgeAttempt(PlaybookStep: Record "Playbook Step ori"; InstanceId: Guid; var Wait: Record "Playbook Wait ori"; RequestText: Text; var ResponseText: Text; StepDuration: Duration; ConfirmationNote: Text; var StepSuccess: Boolean; var ErrorText: Text)
    var
        State: JsonObject;
        ResponseJson: JsonObject;
        AnswerIsJson: Boolean;
    begin
        if not WaitMgt.LockAfterCall(InstanceId, Wait) then begin
            LogMgt.LogStep(InstanceId, PlaybookStep."Step No.", RetryAttemptNo, PlaybookStep."Message Type",
                RequestText, ResponseText, StepDuration, "Playbook Inst. Status ori"::Cancelled, '', '', '', ConfirmationNote, StoppedInAttemptTok);
            Commit();
            RunLeft := true;
            exit;
        end;
        State := Wait.GetState();
        if RetrySkipCall then begin
            // Taken over with no attempt left: the last saved answer is the answer of the step.
            StepSuccess := false;
            ResponseText := State.GetText('lastResponse');
            ErrorText := DescribeUsedUp(PlaybookStep, Wait, State);
            exit;
        end;
        if StepSuccess then
            if JsonHelper.IsErrorResponse(ResponseText, ErrorText, PlaybookStep."Step No.") then
                StepSuccess := false;
        if not StepSuccess then
            exit;

        AnswerIsJson := (ResponseText <> '') and ResponseJson.ReadFrom(ResponseText);
        if AnswerIsJson then
            if JsonHelper.EvaluateConditionSet(ResponseJson, PlaybookStep."Playbook Code", PlaybookStep."Step No.", "Playbook Cond. Type ori"::Done) then
                exit;

        State.Replace('missingPaths', JsonHelper.KeepMissingPaths(ResponseJson, PlaybookStep, State.GetText('lastResponse') = '', State.GetArray('missingPaths')));
        State.Replace('lastResponse', ResponseText);
        if not WaitMgt.HasAttemptLeft(Wait, PlaybookStep) then begin
            StepSuccess := false;
            ErrorText := DescribeUsedUp(PlaybookStep, Wait, State);
            exit;
        end;
        LogMgt.LogStep(InstanceId, PlaybookStep."Step No.", Wait."Attempt No.", PlaybookStep."Message Type",
            RequestText, ResponseText, StepDuration, "Playbook Inst. Status ori"::Completed, '', '', '', ConfirmationNote,
            StrSubstNo(NotDoneYetTok, Wait."Attempt No.", PlaybookStep."Max Attempts"));
        WaitMgt.SaveWaiting(Wait, PlaybookStep, State);
        RunLeft := true;
    end;

    /// <summary>The reason of a step that never got done, naming the Done paths that were missing in every answer.</summary>
    local procedure DescribeUsedUp(PlaybookStep: Record "Playbook Step ori"; Wait: Record "Playbook Wait ori"; State: JsonObject) Result: Text
    var
        PathToken: JsonToken;
        Paths: Text;
    begin
        if WaitMgt.IsTimeUsedUp(Wait) then
            Result := StrSubstNo(TimeUsedUpErr, PlaybookStep."Step No.", Wait."Attempt No.")
        else
            Result := StrSubstNo(AttemptsUsedUpErr, PlaybookStep."Step No.", Wait."Attempt No.", PlaybookStep."Max Attempts");
        foreach PathToken in State.GetArray('missingPaths') do begin
            if Paths <> '' then
                Paths += ', ';
            Paths += PathToken.AsValue().AsText();
        end;
        if Paths <> '' then
            Result += ' ' + StrSubstNo(DonePathMissingErr, Paths);
    end;

    /// <summary>Everything a run needs to continue at its waiting step in another session.</summary>
    local procedure BuildSavedState(InitialRequestText: Text; ResponseStore: Dictionary of [Integer, JsonObject]; StepsExecuted: Integer; StepsFailed: Integer; ItemsProcessed: Integer) State: JsonObject
    var
        EventChain: Codeunit "Playbook Event Chain ori";
        Responses: JsonObject;
        ItemResults: JsonObject;
        GroupCauses: JsonObject;
        MissingPaths: JsonArray;
        StepNo: Integer;
        ItemKey: Text;
    begin
        foreach StepNo in ResponseStore.Keys() do
            Responses.Add(Format(StepNo, 0, 9), ResponseStore.Get(StepNo));
        foreach ItemKey in PerItemResults.Keys() do
            ItemResults.Add(ItemKey, PerItemResults.Get(ItemKey));
        foreach StepNo in GroupCauseStepNos.Keys() do
            GroupCauses.Add(Format(StepNo, 0, 9), GroupCauseStepNos.Get(StepNo));
        State.Add('initialRequest', InitialRequestText);
        if RequestFilledIn then
            State.Add('requestFilledIn', true);
        State.Add('workspace', Workspace.GetData());
        State.Add('responses', Responses);
        State.Add('itemResults', ItemResults);
        State.Add('groupCauses', GroupCauses);
        State.Add('stepsExecuted', StepsExecuted);
        State.Add('stepsFailed', StepsFailed);
        State.Add('itemsProcessed', ItemsProcessed);
        State.Add('lastResponse', '');
        State.Add('missingPaths', MissingPaths);
        State.Add('eventChain', EventChain.CurrentAsText());
    end;

    // Before SaveInstance commits: a write after that commit would make the reads of other runs take update locks,
    // and runs side by side would deadlock.
    local procedure MarkEventRun(InstanceId: Guid)
    var
        Instance: Record "Playbook Instance ori";
    begin
        if EventSetupCode = '' then
            exit;
        Instance.Get(InstanceId);
        Instance."Event Setup Code" := EventSetupCode;
        Instance.Modify(false);
    end;

    /// <summary>
    /// Closes the instance as Failed when the step graph points at a step that does not exist, then
    /// raises the error. The instance, the playbook header and the log rows are committed first: the
    /// error would otherwise roll back the failure while the Commit() before an earlier step's message
    /// call had already persisted the instance as Running, which left it Running forever.
    /// </summary>
    local procedure FailRunAtMissingStep(PlaybookCode: Code[20]; InstanceId: Guid; MissingStepNo: Integer; StepsExecuted: Integer; StepsFailed: Integer; ItemsProcessed: Integer)
    var
        ErrorText: Text;
    begin
        ErrorText := StrSubstNo(StepNotFoundErr, MissingStepNo, PlaybookCode);
        Workspace.CompleteRun(CurrentDateTime() - RunStartTime);
        LogMgt.CompleteInstance(InstanceId, "Playbook Inst. Status ori"::Failed, StepsExecuted, StepsFailed, ItemsProcessed, ErrorText);
        HeaderStamp.StampAndCommit(PlaybookCode);
        Error(ErrorText);
    end;

    /// <summary>
    /// Closes the instance as Failed when a Commit After Step group may not run (issue #288), then raises the
    /// refusal. Like a missing step, the instance and the log rows are committed first so the run is not left Running.
    /// </summary>
    local procedure FailRunAtRefusedGroup(PlaybookCode: Code[20]; InstanceId: Guid; RefusalText: Text; StepsExecuted: Integer; StepsFailed: Integer; ItemsProcessed: Integer)
    begin
        Workspace.CompleteRun(CurrentDateTime() - RunStartTime);
        LogMgt.CompleteInstance(InstanceId, "Playbook Inst. Status ori"::Failed, StepsExecuted, StepsFailed, ItemsProcessed, RefusalText);
        HeaderStamp.StampAndCommit(PlaybookCode);
        Error(RefusalText);
    end;

    /// <summary>
    /// Runs a Commit After Step group row-wise (issue #288): for every item all members run in one isolated
    /// scope under Omit Commit, then one commit. A failing member rolls the item back; the step log is written after
    /// the rollback. On return PlaybookStep is the last member, so the main loop follows its success or failure path.
    /// </summary>
    local procedure ExecuteCommitGroup(var PlaybookStep: Record "Playbook Step ori"; InstanceId: Guid; InitialRequestText: Text; var ResponseStore: Dictionary of [Integer, JsonObject]; var StepSuccess: Boolean; var StepsExecuted: Integer; var StepsFailed: Integer; var ItemsProcessed: Integer; var LastResponseText: Text)
    var
        MemberStep: Record "Playbook Step ori";
        SourceResponseJson: JsonObject;
        ItemsArray: JsonArray;
        ElementToken: JsonToken;
        Members: List of [Integer];
        MemberItems: Dictionary of [Integer, Integer];
        MemberItemsFailed: Dictionary of [Integer, Integer];
        FirstErrors: Dictionary of [Integer, Text];
        ElementText: Text;
        i: Integer;
        Index: Integer;
        AnyFailed: Boolean;
        StopRun: Boolean;
        ItemOk: Boolean;
        AggregateStatus: Text;
    begin
        CommitGroup.GetMembers(PlaybookStep, Members);
        CopyDeletes.Reset();
        for Index := 1 to Members.Count() do begin
            MemberItems.Add(Index, 0);
            MemberItemsFailed.Add(Index, 0);
            FirstErrors.Add(Index, '');
        end;
        StepSuccess := true;
        i := 0;

        if PlaybookStep.IsForEach() then begin
            if not ResponseStore.ContainsKey(PlaybookStep."Iterate Source Step No.") then
                StepSuccess := false
            else begin
                SourceResponseJson := ResponseStore.Get(PlaybookStep."Iterate Source Step No.");
                if JsonHelper.ExtractArray(SourceResponseJson, PlaybookStep."Iterate Array Path", ItemsArray) then
                    while (i < ItemsArray.Count()) and (i < 10000) and not StopRun do begin
                        ItemsArray.Get(i, ElementToken);
                        ElementToken.WriteTo(ElementText);
                        if (PlaybookStep."Skip If Step Failed" <> 0) and not GetIterationSuccess(PlaybookStep."Skip If Step Failed", i) then
                            LogGroupItemSkipped(Members, PlaybookStep."Playbook Code", InstanceId, i, ElementToken, ElementText)
                        else begin
                            Workspace.SetToken('_current', ElementToken);
                            Workspace.SetValue('_iter', Format(i));
                            ItemOk := RunGroupItem(Members, PlaybookStep."Playbook Code", InstanceId, i, true, ElementToken, ElementText, InitialRequestText,
                                ResponseStore, MemberItems, MemberItemsFailed, FirstErrors, StepsExecuted, StepsFailed, ItemsProcessed, StopRun, LastResponseText);
                            if not ItemOk then
                                AnyFailed := true;
                        end;
                        i += 1;
                    end;
                StepSuccess := not StopRun;
            end;
        end else begin
            ItemOk := RunGroupItem(Members, PlaybookStep."Playbook Code", InstanceId, CurrentPageNo, false, ElementToken, '', InitialRequestText,
                ResponseStore, MemberItems, MemberItemsFailed, FirstErrors, StepsExecuted, StepsFailed, ItemsProcessed, StopRun, LastResponseText);
            AnyFailed := not ItemOk;
            StepSuccess := ItemOk;
        end;

        for Index := 1 to Members.Count() do begin
            MemberStep.Get(PlaybookStep."Playbook Code", Members.Get(Index));
            if MemberItemsFailed.Get(Index) > 0 then
                AggregateStatus := 'Failed'
            else
                if AnyFailed and not PlaybookStep.IsForEach() then
                    AggregateStatus := 'Cancelled'
                else
                    AggregateStatus := 'Completed';
            if PlaybookStep.IsForEach() then
                RecordStepOutcome(MemberStep, AggregateStatus, false, false, 0, FirstErrors.Get(Index), '', MemberItems.Get(Index), MemberItemsFailed.Get(Index))
            else
                RecordStepOutcome(MemberStep, AggregateStatus, false, false, 0, FirstErrors.Get(Index), LastResponseText, 0, 0);
            ApplyErrorConditions(MemberStep, false);
        end;
        PlaybookStep := MemberStep;
    end;

    /// <summary>Runs all members for one item in one isolated scope, commits once on success and logs every member afterwards.</summary>
    local procedure RunGroupItem(Members: List of [Integer]; PlaybookCode: Code[20]; InstanceId: Guid; IterationNo: Integer; IsIterated: Boolean; ElementToken: JsonToken; ElementText: Text; InitialRequestText: Text; var ResponseStore: Dictionary of [Integer, JsonObject]; var MemberItems: Dictionary of [Integer, Integer]; var MemberItemsFailed: Dictionary of [Integer, Integer]; var FirstErrors: Dictionary of [Integer, Text]; var StepsExecuted: Integer; var StepsFailed: Integer; var ItemsProcessed: Integer; var StopRun: Boolean; var LastResponseText: Text): Boolean
    var
        MemberStep: Record "Playbook Step ori";
        GroupExec: Codeunit "Playbook Runner ori";
        Engine: Codeunit "Internal Copy Table ori";
        CopyParameters: Codeunit "Copy Parameters ori";
        ResponseJson: JsonObject;
        StepStatus: Enum "Playbook Inst. Status ori";
        ErrorText: Text;
        LogErrorText: Text;
        OutcomeNote: Text;
        ItemOutcome: Text;
        ResponseText: Text;
        LeakText: Text;
        PlatformCode: Text;
        FailedStepNo: Integer;
        FailedIndex: Integer;
        Index: Integer;
        StepDepth: Integer;
        Ok: Boolean;
    begin
        // The runner's own state is committed before the scope; no Commit runs inside it.
        Commit();
        GroupExec.SetupGroupItem(PlaybookCode, Members, IterationNo, IsIterated, InitialRequestText);
        if RequestFilledIn then
            GroupExec.SetRequestFilledIn();
        CopyDeletes.BeginGroup();
        AnyStepDispatched := true;
        StepDepth := Workspace.GetStepDepth();
        Ok := GroupExec.Run();
        if not Ok then
            PlatformCode := GetLastErrorCode();
        Workspace.SetStepDepth(StepDepth);
        // Single-instance invocation overrides must not survive a failed member's rollback.
        Engine.SetAtomicOverride(false, false);
        Engine.SetRunOverrides(false, "Copy On Error ori"::Stop, 0);
        if Ok then begin
            Commit(); // the one commit for this item
            Engine.WriteGroupCopyTimes();
        end else begin
            ErrorText := GetLastErrorText();
            // A trigger or Validate error from the group write carries the copied value. Store the classified code and field numbers instead.
            LeakText := CopyDeletes.GetFailureText();
            if LeakText = '' then
                LeakText := Engine.TakeWriteLeakText();
            if LeakText <> '' then
                ErrorText := LeakText;
            FailedIndex := GroupExec.GetGroupFailedIndex();
            if FailedIndex = 0 then
                FailedIndex := 1;
            FailedStepNo := Members.Get(FailedIndex);
        end;
        NoteGroupUnits(GroupExec, Members, PlaybookCode, IsIterated, Ok, FailedIndex, CopyCommon.IsLockCode(PlatformCode));

        CopyDeletes.Reset();
        CopyParameters.Reset();
        for Index := 1 to Members.Count() do begin
            MemberStep.Get(PlaybookCode, Members.Get(Index));
            ResponseText := GroupExec.GetGroupResponseText(Index);
            LogErrorText := '';
            OutcomeNote := '';
            if not Ok and (Index <= FailedIndex) then
                if not GroupCauseStepNos.ContainsKey(MemberStep."Step No.") then
                    GroupCauseStepNos.Add(MemberStep."Step No.", FailedStepNo);
            if Ok then begin
                StepStatus := "Playbook Inst. Status ori"::Completed;
                ItemOutcome := 'Completed';
            end else
                if Index < FailedIndex then begin
                    StepStatus := "Playbook Inst. Status ori"::Cancelled;
                    ItemOutcome := 'Failed';
                    LogErrorText := StrSubstNo(GroupRolledBackTok, FailedStepNo);
                end else
                    if Index = FailedIndex then begin
                        StepStatus := "Playbook Inst. Status ori"::Failed;
                        ItemOutcome := 'Failed';
                        LogErrorText := ErrorText;
                        if LogErrorText = '' then
                            LogErrorText := StrSubstNo(RunFailedAtStepNoReasonErr, FailedStepNo);
                    end else begin
                        StepStatus := "Playbook Inst. Status ori"::Cancelled;
                        ItemOutcome := 'Skipped';
                        LogErrorText := StrSubstNo(GroupNotRunTok, FailedStepNo);
                    end;

            if Ok or (Index <= FailedIndex) then begin
                StepsExecuted += 1;
                if IsIterated then
                    ItemsProcessed += 1;
            end;
            if (Index = FailedIndex) and not Ok then
                StepsFailed += 1;
            if ItemOutcome = 'Failed' then begin
                MemberItemsFailed.Set(Index, MemberItemsFailed.Get(Index) + 1);
                if FirstErrors.Get(Index) = '' then
                    FirstErrors.Set(Index, LogErrorText);
            end;
            MemberItems.Set(Index, MemberItems.Get(Index) + 1);

            LogMgt.LogStep(InstanceId, MemberStep."Step No.", IterationNo, MemberStep."Message Type",
                GroupExec.GetGroupRequestText(Index), ResponseText, GroupExec.GetGroupDuration(Index), StepStatus, LogErrorText, ElementText, Workspace.ToText(), '', OutcomeNote);
            if IsIterated then begin
                SetIterationSuccess(MemberStep."Step No.", IterationNo, Ok);
                Workspace.SetToken(Format(MemberStep."Step No.") + '.' + Format(IterationNo) + '._item', ElementToken);
                Workspace.RecordIteration(MemberStep."Step No.", IterationNo, ItemOutcome, ElementToken, LogErrorText, MemberStep."Exclude From Run Status");
                Workspace.RecordStepSummary(MemberStep."Step No.", ResponseText, MemberStep."Summary Paths", MemberStep."Exclude From Run Status");
            end else
                if Ok and (ResponseText <> '') then begin
                    Clear(ResponseJson);
                    if ResponseJson.ReadFrom(ResponseText) then
                        if ResponseStore.ContainsKey(MemberStep."Step No.") then
                            ResponseStore.Set(MemberStep."Step No.", ResponseJson)
                        else
                            ResponseStore.Add(MemberStep."Step No.", ResponseJson);
                end;
            if (Index = FailedIndex) and not Ok and MemberStep."Stop On Item Error" then
                StopRun := true;
            if ResponseText <> '' then
                LastResponseText := ResponseText;
        end;
        exit(Ok);
    end;

    // ---- #612: whether a run that a lock ended can be started again ----

    /// <summary>
    /// Keeps what one dispatched call (a step, a page or an item) means for a restart: whether it stayed inside
    /// Business Central and only read, and for the first failed call of a step whether it failed on a lock.
    /// </summary>
    local procedure NoteRunUnit(Step: Record "Playbook Step ori"; RequestText: Text; Failed: Boolean; PerItem: Boolean)
    var
        Request: JsonObject;
        RequestKnown: Boolean;
        Safe: Boolean;
    begin
        RequestKnown := (RequestText <> '') and Request.ReadFrom(RequestText);
        Safe := (Step."Step Kind" = Step."Step Kind"::Transform) or not CallMade;
        if not Safe then
            Safe := CommitGroup.IsInsideBusinessCentral(Step."Message Type", Request, RequestKnown) and CommitGroup.DeclaresReadOnly(Step."Message Type");
        if Failed and not FailedUnitUnsafe.ContainsKey(Step."Step No.") then begin
            FailedUnitUnsafe.Add(Step."Step No.", not Safe);
            if CallLocked then
                NoteLock(Step."Step No.", Step."Step No.", PerItem, CanRestartSingle(Step, Request, RequestKnown));
        end else
            if not Safe then
                UnsafeUnitRan := true;
        CallMade := false;
        CallLocked := false;
        CallRaised := false;
    end;

    /// <summary>
    /// A single failed step saved nothing only when it reads, or when Data.Records.Set or an atomic Copy Run
    /// answered the lock itself. A lock that the platform raised in a writing step proves no rollback.
    /// </summary>
    local procedure CanRestartSingle(Step: Record "Playbook Step ori"; Request: JsonObject; RequestKnown: Boolean): Boolean
    begin
        if Step."Retry Until Done" then
            exit(false);
        if Step."Step Kind" = Step."Step Kind"::Transform then
            exit(true);
        if not CommitGroup.IsInsideBusinessCentral(Step."Message Type", Request, RequestKnown) then
            exit(false);
        if CommitGroup.DeclaresReadOnly(Step."Message Type") then
            exit(true);
        if CallRaised then
            exit(false);
        if Step."Message Type" = "Message Type ori"::"Data.Records.Set" then
            exit(true);
        exit((Step."Message Type" = "Message Type ori"::"Orchestrator.CopyMapping.Run") and RequestKnown and CommitGroup.IsAtomicCopyRequest(Request));
    end;

    /// <summary>
    /// The calls of one group item. The members of the rolled back group that failed saved nothing, so a restart is
    /// open when all of them stay inside Business Central; a committed item counts like any other step.
    /// </summary>
    local procedure NoteGroupUnits(var GroupExec: Codeunit "Playbook Runner ori"; Members: List of [Integer]; PlaybookCode: Code[20]; IsIterated: Boolean; Ok: Boolean; FailedIndex: Integer; RaisedLock: Boolean)
    var
        MemberStep: Record "Playbook Step ori";
        Request: JsonObject;
        RequestKnown: Boolean;
        Inside: Boolean;
        CanRestart: Boolean;
        Unsafe: Boolean;
        LastRun: Integer;
        Index: Integer;
    begin
        LastRun := Members.Count();
        if not Ok and not GroupExec.IsGroupDeleting() then
            LastRun := FailedIndex;
        CanRestart := true;
        for Index := 1 to LastRun do begin
            MemberStep.Get(PlaybookCode, Members.Get(Index));
            Clear(Request);
            RequestKnown := Request.ReadFrom(GroupExec.GetGroupRequestText(Index));
            Inside := CommitGroup.IsInsideBusinessCentral(MemberStep."Message Type", Request, RequestKnown);
            if not (Inside and CommitGroup.DeclaresReadOnly(MemberStep."Message Type")) then
                Unsafe := true;
            if not Inside or MemberStep."Retry Until Done" then
                CanRestart := false;
            if MemberStep."Message Type" = "Message Type ori"::"Orchestrator.CopyMapping.Run" then
                if not (RequestKnown and CommitGroup.IsAtomicCopyRequest(Request)) then
                    CanRestart := false;
        end;
        if not Ok then
            if not FailedUnitUnsafe.ContainsKey(Members.Get(FailedIndex)) then begin
                FailedUnitUnsafe.Add(Members.Get(FailedIndex), Unsafe);
                if RaisedLock or GroupExec.IsGroupMemberLocked() then
                    NoteLock(Members.Get(FailedIndex), Members.Get(1), IsIterated, CanRestart);
                exit;
            end;
        if Unsafe then
            UnsafeUnitRan := true;
    end;

    local procedure NoteLock(StepNo: Integer; FirstStepNo: Integer; PerItem: Boolean; CanRestart: Boolean)
    begin
        LockCanRestart.Add(StepNo, CanRestart);
        LockFirstStepNos.Add(StepNo, FirstStepNo);
        if PerItem then
            LockPerItemStepNos.Add(StepNo);
    end;

    /// <summary>
    /// #612: what to do next when the step that the run's error names failed on a lock; empty for every other run.
    /// The restart text is given only when nothing was saved and no step that ran reaches outside Business Central.
    /// </summary>
    internal procedure GetLockNextStep(): Text
    var
        StepNo: Integer;
        CanRestart: Boolean;
    begin
        if not LockCanRestart.ContainsKey(RunFailedStepNo) then
            exit('');
        CanRestart := LockCanRestart.Get(RunFailedStepNo) and not UnsafeUnitRan;
        foreach StepNo in FailedUnitUnsafe.Keys() do
            if (StepNo <> RunFailedStepNo) and FailedUnitUnsafe.Get(StepNo) then
                CanRestart := false;
        if CanRestart then
            exit(LockRestartNextStepTok);
        if LockPerItemStepNos.Contains(RunFailedStepNo) then
            exit(StrSubstNo(LockCheckItemsNextStepTok, LockFirstStepNos.Get(RunFailedStepNo)));
        exit(StrSubstNo(LockCheckNextStepTok, LockFirstStepNos.Get(RunFailedStepNo)));
    end;

    /// <summary>#612: true when a member of the group answered a lock with status Error.</summary>
    internal procedure IsGroupMemberLocked(): Boolean
    begin
        exit(GroupMemberLocked);
    end;

    /// <summary>#612: true when every member had run and the group was deleting the source rows.</summary>
    internal procedure IsGroupDeleting(): Boolean
    begin
        exit(GroupDeleting);
    end;

    local procedure LogGroupItemSkipped(Members: List of [Integer]; PlaybookCode: Code[20]; InstanceId: Guid; IterationNo: Integer; ElementToken: JsonToken; ElementText: Text)
    var
        MemberStep: Record "Playbook Step ori";
        StepNo: Integer;
    begin
        foreach StepNo in Members do begin
            MemberStep.Get(PlaybookCode, StepNo);
            LogMgt.LogStep(InstanceId, StepNo, IterationNo, MemberStep."Message Type",
                '', '', 0, "Playbook Inst. Status ori"::Cancelled, SkippedPriorFailedTok, ElementText, Workspace.ToText());
            Workspace.RecordIteration(StepNo, IterationNo, 'Skipped', ElementToken, '', MemberStep."Exclude From Run Status");
        end;
    end;

    /// <summary>
    /// Commits the new instance row, then stamps the header for the start of the run (Playbook Header Stamp ori).
    /// The header is never written in a transaction that also holds the run's own rows.
    /// </summary>
    local procedure SaveInstance(PlaybookCode: Code[20]; InstanceId: Guid)
    begin
        Commit();
        SavedInstanceId := InstanceId;
        InstanceSaved := true;
        HeaderStamp.StampAndCommit(PlaybookCode);
    end;

    /// <summary>True when the instance row of the last Run was saved.</summary>
    procedure IsInstanceSaved(): Boolean
    begin
        exit(InstanceSaved);
    end;

    /// <summary>The instance of the last Run whose row was saved.</summary>
    procedure GetSavedInstanceId(): Guid
    begin
        exit(SavedInstanceId);
    end;

    /// <summary>True from the moment the last Run dispatched its first step.</summary>
    procedure IsAnyStepDispatched(): Boolean
    begin
        exit(AnyStepDispatched);
    end;

    /// <summary>#501: the step that the last run's error text names, or 0 when the run did not fail at a step.</summary>
    procedure GetRunFailedStepNo(): Integer
    begin
        exit(RunFailedStepNo);
    end;

    /// <summary>Raised when the instance row is saved and the header stamped, before the first step.</summary>
    [InternalEvent(false)]
    local procedure OnAfterInstanceSaved(PlaybookCode: Code[20]; InstanceId: Guid)
    begin
    end;

    /// <summary>Raised when the steps are done, before the instance is closed.</summary>
    [InternalEvent(false)]
    local procedure OnBeforeCompleteRun(PlaybookCode: Code[20]; InstanceId: Guid)
    begin
    end;

    /// <summary>Raised when an attempt is claimed and committed, before the call (issue #430).</summary>
    [InternalEvent(false)]
    local procedure OnBeforeRetryCall(InstanceId: Guid; AttemptNo: Integer)
    begin
    end;

    /// <summary>Raised after the call of an attempt, before its answer is saved (issue #430).</summary>
    [InternalEvent(false)]
    local procedure OnAfterRetryCall(InstanceId: Guid; AttemptNo: Integer)
    begin
    end;

    local procedure ExecutePagedBlock(PagedStep: Record "Playbook Step ori"; InstanceId: Guid; InitialRequestText: Text; var ResponseStore: Dictionary of [Integer, JsonObject]; var StepSuccess: Boolean; var StepsExecuted: Integer; var StepsFailed: Integer; var ItemsProcessed: Integer; var LastResponseText: Text)
    var
        ChainStep: Record "Playbook Step ori";
        PageRequestJson: JsonObject;
        ResponseJson: JsonObject;
        BaseRequestText: Text;
        PagedRequestText: Text;
        CurrentSkip: Integer;
        PageSize: Integer;
        TotalRecords: Integer;
        PageNo: Integer;
        ChainStepNo: Integer;
        ChainSuccess: Boolean;
        PageResponseText: Text;
        PageErrorText: Text;
        PageSuccess: Boolean;
        PageStepStatus: Enum "Playbook Inst. Status ori";
        StartTime: DateTime;
        PreviewMode: Boolean;
        ConfirmationNote: Text;
        SearchHit: Boolean;
        SendUnchanged: Boolean;
        ChildStopped: Boolean;
    begin
        InPagedBlock := true;
        SearchEndStepNo := 0;
        ForgetSearchHits(PagedStep);
        PageSize := PagedStep."Page Size";
        if PageSize <= 0 then
            PageSize := 500;
        CurrentSkip := 0;
        PageNo := 0;
        StepSuccess := true;

        // Resolve the step's request template as the base for paging
        BaseRequestText := PagedStep.GetRequestTemplate();
        SendUnchanged := RequestFilledIn and (BaseRequestText = '');
        if BaseRequestText = '' then
            BaseRequestText := InitialRequestText;

        repeat
            // This is the outgoing step request, not the playbook caller's request.
            Clear(PageRequestJson);
            if BaseRequestText <> '' then
                PageRequestJson.ReadFrom(BaseRequestText);
            Clear(PageResponseText);
            Clear(ConfirmationNote);
            PreviewMode := false;
            PageSuccess := true;
            if not SendUnchanged then begin
                PreviewMode := PreviewCountMgt.TakeMarker(PageRequestJson);
                PageSuccess := JsonHelper.TryResolveWorkspaceRefs(PageRequestJson, PageErrorText);
            end;
            if PageRequestJson.Contains('skip') then PageRequestJson.Remove('skip');
            if PageRequestJson.Contains('take') then PageRequestJson.Remove('take');
            PageRequestJson.Add('skip', CurrentSkip);
            PageRequestJson.Add('take', PageSize);
            PageRequestJson.WriteTo(PagedRequestText);

            // Execute the paged data step directly (not through ExecuteStep to control logging)
            StartTime := CurrentDateTime();
            if PageSuccess then
                AnyStepDispatched := true;
            if PageSuccess then
                DispatchMessage(PagedStep, PreviewMode, PagedRequestText, PageResponseText, PageSuccess, PageErrorText, ConfirmationNote, ChildStopped);
            // Foundation may return a structured refusal without raising an AL error.
            // A paged source must fail visibly instead of treating that response as an empty page.
            if PageSuccess then
                if JsonHelper.IsErrorResponse(PageResponseText, PageErrorText, PagedStep."Step No.") then
                    PageSuccess := false;
            if PageSuccess and not PagedStep.IsCheck() and PagedStep.HasConditions("Playbook Cond. Type ori"::Success) then
                if ResponseJson.ReadFrom(PageResponseText) then
                    PageSuccess := JsonHelper.EvaluateConditionSet(ResponseJson, PagedStep."Playbook Code",
                        PagedStep."Step No.", "Playbook Cond. Type ori"::Success);
            // One check for the normal and the @preview dispatch, before the page is logged and any downstream step runs.
            if PageSuccess then
                if not TryGetRecordTotal(PageResponseText, TotalRecords) then begin
                    PageSuccess := false;
                    PageErrorText := StrSubstNo(PagedWithoutTotalErr, PagedStep."Step No.", PagedStep."Message Type");
                end;
            if (PageErrorText = '') and not PageSuccess then
                JsonHelper.IsErrorResponse(PageResponseText, PageErrorText, PagedStep."Step No.");
            LastResponseText := PageResponseText;
            StepsExecuted += 1;
            if not PageSuccess then begin
                StepsFailed += 1;
                if PageErrorText = '' then
                    PageErrorText := JsonHelper.DescribeStepFailure(PageResponseText, PagedStep."Playbook Code",
                        PagedStep."Step No.", "Playbook Cond. Type ori"::Success);
            end;

            if PageSuccess then
                PageStepStatus := "Playbook Inst. Status ori"::Completed
            else
                PageStepStatus := "Playbook Inst. Status ori"::Failed;

            LogMgt.LogStep(InstanceId, PagedStep."Step No.", PageNo, PagedStep."Message Type",
                PagedRequestText, PageResponseText, CurrentDateTime() - StartTime,
                PageStepStatus, PageErrorText, '', Workspace.ToText(), ConfirmationNote);
            NoteRunUnit(PagedStep, PagedRequestText, not PageSuccess, true);
            Workspace.RecordPage(PagedStep."Step No.", PagedStep."Exclude From Run Status");
            RecordStepOutcome(PagedStep, Workspace.StatusToText(PageStepStatus), false, false,
                CurrentDateTime() - StartTime, PageErrorText, PageResponseText, 0, 0);

            // Store response for downstream bindings
            if (PageResponseText <> '') and ResponseJson.ReadFrom(PageResponseText) then
                if ResponseStore.ContainsKey(PagedStep."Step No.") then
                    ResponseStore.Set(PagedStep."Step No.", ResponseJson)
                else
                    ResponseStore.Add(PagedStep."Step No.", ResponseJson);
            Workspace.WriteFromResponse(PagedStep."Step No.", PageNo, true, PageResponseText, PagedStep."Result Log Paths");

            if not PageSuccess then begin
                if ChildStopped and not PagedStep."Exclude From Run Status" then
                    if PagedStep."Next Step No. (Failure)" = 0 then
                        ChildStopEndingText := PageErrorText;
                StepSuccess := false;
                exit;
            end;

            // Execute downstream chain
            if PagedStep."Next Step No. (Success)" > 0 then begin
                PageItemOffset := CurrentSkip;
                CurrentPageNo := PageNo;
                PagedRecordsRemain := CurrentSkip + PageSize < TotalRecords;
                ChainStepNo := PagedStep."Next Step No. (Success)";
                while (ChainStepNo > 0) and (ChainStepNo <= PagedStep."Page Through Step No.") do begin
                    if not ChainStep.Get(PagedStep."Playbook Code", ChainStepNo) then
                        Error(StepNotFoundErr, ChainStepNo, PagedStep."Playbook Code");
                    ExecuteStep(ChainStep, InstanceId, '', ResponseStore, ChainSuccess, StepsExecuted, StepsFailed, ItemsProcessed, LastResponseText);
                    if RunStopped then begin
                        StepSuccess := false;
                        exit;
                    end;
                    // #558: no hit on a page only means that the next page is read; the rest of the block is
                    // not run for that page. After the last page, or after an error, the block ends here.
                    if ChainStep.StopsAtFirstSuccess() then begin
                        SearchHit := SearchHit or ChainSuccess;
                        if not ChainSuccess then begin
                            if SearchFailed or not PagedRecordsRemain then begin
                                SearchEndStepNo := ChainStep."Step No.";
                                StepSuccess := false;
                                exit;
                            end;
                            break;
                        end;
                    end;
                    if ChainSuccess then
                        ChainStepNo := ChainStep."Next Step No. (Success)"
                    else
                        if ChainStep."Next Step No. (Failure)" > 0 then
                            ChainStepNo := ChainStep."Next Step No. (Failure)"
                        else begin
                            StepSuccess := false;
                            exit;
                        end;
                end;
            end;

            // Clear per-item results for next page
            Clear(PerItemResults);
            PageItemOffset := 0;
            CurrentPageNo := 0;

            CurrentSkip += PageSize;
            PageNo += 1;
        until SearchHit or (CurrentSkip >= TotalRecords);
    end;

    /// <summary>
    /// The Error Text of a Failed instance: the first failed step's number and that step's own Error Text, in the
    /// language of the run. The step is the one that first failed the run; when the run failed without a Failed step
    /// row (an Error condition), the step that escalated is named on its own.
    /// </summary>
    local procedure BuildRunErrorText(InstanceId: Guid): Text
    var
        StepNo: Integer;
        StepErrorText: Text;
    begin
        StepNo := Workspace.FirstFailedStepNo();
        if StepNo = 0 then
            StepNo := LogMgt.GetFirstFailedStepNo(InstanceId);
        if StepNo = 0 then
            exit('');
        // A rolled back group member only says that another member failed; the run error names that one, with its reason.
        if GroupCauseStepNos.ContainsKey(StepNo) then
            StepNo := GroupCauseStepNos.Get(StepNo);
        RunFailedStepNo := StepNo;
        StepErrorText := LogMgt.GetStepErrorText(InstanceId, StepNo);
        // #589: a step whose called playbook failed has no Failed row of its own.
        if StepErrorText = '' then
            StepErrorText := LogMgt.GetCalledPlaybookErrorText(InstanceId, StepNo);
        if StepErrorText = '' then
            exit(StrSubstNo(RunFailedAtStepNoReasonErr, StepNo));
        exit(StrSubstNo(RunFailedAtStepErr, StepNo, StepErrorText));
    end;

    /// <summary>
    /// Reads the total of a paged answer: noOfRecords, or total beside skip and take when the answer has no noOfRecords.
    /// Without a total the run cannot know that it has read everything.
    /// </summary>
    /// <param name="ResponseText">The answer for the current page.</param>
    /// <param name="TotalRecords">Receives the total, or 0 when the answer has none.</param>
    /// <returns>True when the total is a whole number, as a number or as text, from 0 to the largest Integer.</returns>
    local procedure TryGetRecordTotal(ResponseText: Text; var TotalRecords: Integer): Boolean
    var
        ResponseJson: JsonObject;
        Skip: Integer;
        Take: Integer;
    begin
        TotalRecords := 0;
        if not ResponseJson.ReadFrom(ResponseText) then
            exit(false);
        // An invalid noOfRecords fails the page; it never falls back to total.
        if ResponseJson.Contains('noOfRecords') then
            exit(TryGetWholeNumber(ResponseJson, 'noOfRecords', TotalRecords));
        // total alone can be an amount; skip and take beside it say that it counts rows.
        if not TryGetWholeNumber(ResponseJson, 'skip', Skip) then
            exit(false);
        if not TryGetWholeNumber(ResponseJson, 'take', Take) then
            exit(false);
        exit(TryGetWholeNumber(ResponseJson, 'total', TotalRecords));
    end;

    local procedure TryGetWholeNumber(ResponseJson: JsonObject; PropertyName: Text; var Number: Integer): Boolean
    var
        NumberToken: JsonToken;
        NumberText: Text;
        NumberValue: Decimal;
    begin
        Number := 0;
        if not ResponseJson.Get(PropertyName, NumberToken) then
            exit(false);
        if not NumberToken.IsValue() then
            exit(false);
        if NumberToken.AsValue().IsNull() then
            exit(false);
        NumberText := NumberToken.AsValue().AsText().Trim();
        if NumberText = '' then
            exit(false);
        // Business Central can write a whole number as 20.0, so the value decides and not the notation.
        if not Evaluate(NumberValue, NumberText, 9) then
            exit(false);
        if (NumberValue < 0) or (NumberValue > 2147483647) or (NumberValue <> Round(NumberValue, 1)) then
            exit(false);
        Number := NumberValue;
        exit(true);
    end;

    local procedure ExecuteStep(PlaybookStep: Record "Playbook Step ori"; InstanceId: Guid; InitialRequestText: Text; var ResponseStore: Dictionary of [Integer, JsonObject]; var StepSuccess: Boolean; var StepsExecuted: Integer; var StepsFailed: Integer; var ItemsProcessed: Integer; var LastResponseText: Text)
    begin
        if PlaybookStep."Step Kind" = PlaybookStep."Step Kind"::StopWithError then begin
            // A paged chain does not look at Disabled or start conditions before it gets here; a stop step must.
            StepSuccess := true;
            if PlaybookStep.Disabled then
                exit;
            if not StartConditionsHold(PlaybookStep) then begin
                RecordSkippedStep(PlaybookStep, InstanceId);
                exit;
            end;
            ExecuteStopStep(PlaybookStep, InstanceId, StepSuccess, StepsExecuted, StepsFailed);
            exit;
        end;
        if PlaybookStep.IsForEach() then
            ExecuteForEachStep(PlaybookStep, InstanceId, ResponseStore, StepSuccess, StepsExecuted, StepsFailed, ItemsProcessed, LastResponseText)
        else
            ExecuteSingleStep(PlaybookStep, InstanceId, InitialRequestText, ResponseStore, StepSuccess, StepsExecuted, StepsFailed, LastResponseText);
    end;

    /// <summary>Ends the run with the author's text: the step fails, sends no message and no later step runs.</summary>
    local procedure ExecuteStopStep(PlaybookStep: Record "Playbook Step ori"; InstanceId: Guid; var StepSuccess: Boolean; var StepsExecuted: Integer; var StepsFailed: Integer)
    begin
        StepSuccess := false;
        RunStopped := true;
        RunStopText := BuildStopText(PlaybookStep);
        StepsExecuted += 1;
        StepsFailed += 1;
        LogMgt.LogStep(InstanceId, PlaybookStep."Step No.", CurrentPageNo, PlaybookStep."Message Type",
            '', '', 0, "Playbook Inst. Status ori"::Failed, RunStopText, '', Workspace.ToText());
        RecordStepOutcome(PlaybookStep, Workspace.StatusToText("Playbook Inst. Status ori"::Failed), false, false, 0, RunStopText, '', 0, 0);
    end;

    /// <summary>
    /// Fills the references of the author's Error Text in one pass, with the path rules of an embedded reference.
    /// An inserted value is never scanned again. A reference that cannot be resolved stays as written and a
    /// sentence naming the first one is added; when the text is too long, the author's part is cut.
    /// </summary>
    internal procedure BuildStopText(PlaybookStep: Record "Playbook Step ori"): Text
    var
        Template: Text;
        Result: TextBuilder;
        Token: JsonToken;
        Reference: Text;
        Missing: Text;
        Sentence: Text;
        Filled: Text;
        IterValue: Text;
        Position: Integer;
        RefEnd: Integer;
        IsReference: Boolean;
    begin
        Template := PlaybookStep."Error Text";
        if Template = '' then
            exit(StrSubstNo(StopWithoutTextErr, PlaybookStep."Step No."));
        if Workspace.GetValue('_iter', IterValue) then
            Template := Template.Replace('@_iter', IterValue);

        Position := 1;
        while Position <= StrLen(Template) do begin
            IsReference := false;
            if Template[Position] = '@' then begin
                RefEnd := Position + 1;
                while RefEnd <= StrLen(Template) do begin
                    if not JsonHelper.IsReferencePathChar(Template[RefEnd]) then
                        break;
                    RefEnd += 1;
                end;
                while RefEnd > Position + 1 do begin
                    if Template[RefEnd - 1] <> '.' then
                        break;
                    RefEnd -= 1;
                end;
                IsReference := RefEnd > Position + 1;
                // An e-mail address is not a reference.
                if IsReference and (Position > 1) then
                    IsReference := not JsonHelper.IsReferenceLetterOrDigit(Template[Position - 1]);
            end;
            if IsReference then begin
                Reference := CopyStr(Template, Position + 1, RefEnd - Position - 1);
                if Workspace.GetToken(Reference, Token) then
                    Result.Append(StopValueText(Token))
                else begin
                    Result.Append('@' + Reference);
                    if Missing = '' then
                        Missing := '@' + Reference;
                end;
                Position := RefEnd;
            end else begin
                Result.Append(CopyStr(Template, Position, 1));
                Position += 1;
            end;
        end;

        Filled := Result.ToText();
        if Missing = '' then
            exit(CopyStr(Filled, 1, MaxStrLen(PlaybookStep."Error Text")));
        Sentence := ' ' + StrSubstNo(StopMissingReferenceTok, Missing);
        exit(CopyStr(Filled, 1, MaxStrLen(PlaybookStep."Error Text") - StrLen(Sentence)) + Sentence);
    end;

    /// <summary>A text value as it is, null as empty, anything else (number, date, boolean, object, array) in its JSON form.</summary>
    local procedure StopValueText(Token: JsonToken): Text
    var
        JsonText: Text;
    begin
        Token.WriteTo(JsonText);
        if JsonText = 'null' then
            exit('');
        if Token.IsValue() and JsonText.StartsWith('"') then
            exit(Token.AsValue().AsText());
        exit(JsonText);
    end;

    local procedure ExecuteSingleStep(PlaybookStep: Record "Playbook Step ori"; InstanceId: Guid; InitialRequestText: Text; var ResponseStore: Dictionary of [Integer, JsonObject]; var StepSuccess: Boolean; var StepsExecuted: Integer; var StepsFailed: Integer; var LastResponseText: Text)
    var
        Wait: Record "Playbook Wait ori";
        RequestJson: JsonObject;
        ResponseJson: JsonObject;
        RequestText: Text;
        ResponseText: Text;
        ErrorText: Text;
        StartTime: DateTime;
        StepDuration: Duration;
        StepStatus: Enum "Playbook Inst. Status ori";
        ConditionHolds: Boolean;
        CheckAnswered: Boolean;
        TechnicalFailure: Boolean;
        LogErrorText: Text;
        OutcomeNote: Text;
        PreviewMode: Boolean;
        ConfirmationNote: Text;
        LogIterationNo: Integer;
        ChildStopped: Boolean;
        CalledRunFailed: Boolean;
        SendUnchanged: Boolean;
    begin
        LogIterationNo := CurrentPageNo;
        // Build request from template or initial request
        RequestText := PlaybookStep.GetRequestTemplate();
        SendUnchanged := RequestFilledIn and (RequestText = '');
        if RequestText = '' then
            RequestText := InitialRequestText;
        if RequestText <> '' then
            RequestJson.ReadFrom(RequestText);
        StepSuccess := true;
        if not SendUnchanged then begin
            PreviewMode := PreviewCountMgt.TakeMarker(RequestJson) and (PlaybookStep."Step Kind" = PlaybookStep."Step Kind"::Message);
            StepSuccess := JsonHelper.TryResolveWorkspaceRefs(RequestJson, ErrorText);
        end;
        RequestJson.WriteTo(RequestText);

        if PlaybookStep."Retry Until Done" then begin
            Wait.SetLoadFields("Attempt No.");
            Wait.Get(InstanceId);
            RetryAttemptNo := Wait."Attempt No.";
            LogIterationNo := RetryAttemptNo;
            Wait.SetLoadFields();
            OnBeforeRetryCall(InstanceId, RetryAttemptNo);
        end;

        StartTime := CurrentDateTime();
        if StepSuccess and not (PlaybookStep."Retry Until Done" and RetrySkipCall) then
            ExecuteStepKind(PlaybookStep, RequestJson, RequestText, PreviewMode, ResponseText, StepSuccess, ErrorText, ConfirmationNote, ChildStopped);
        StepDuration := CurrentDateTime() - StartTime;

        if PlaybookStep."Retry Until Done" then begin
            OnAfterRetryCall(InstanceId, RetryAttemptNo);
            JudgeAttempt(PlaybookStep, InstanceId, Wait, RequestText, ResponseText, StepDuration, ConfirmationNote, StepSuccess, ErrorText);
            if RunLeft then
                exit;
        end;

        // A Check step answers a question, but an error answer from the message type is not an
        // answer: it is a technical failure and is never evaluated against the Success conditions.
        if StepSuccess and PlaybookStep.IsCheck() then
            if JsonHelper.IsErrorResponse(ResponseText, ErrorText, PlaybookStep."Step No.") then
                StepSuccess := false;
        // A refusal (ConfirmationRequired, UnknownParameter...) is named in Error Text whatever the step kind.
        if ErrorText = '' then
            JsonHelper.IsErrorResponse(ResponseText, ErrorText, PlaybookStep."Step No.");

        // Store response for downstream bindings
        if (ResponseText <> '') and ResponseJson.ReadFrom(ResponseText) then begin
            if ResponseStore.ContainsKey(PlaybookStep."Step No.") then
                ResponseStore.Set(PlaybookStep."Step No.", ResponseJson)
            else
                ResponseStore.Add(PlaybookStep."Step No.", ResponseJson);

            // Evaluate success conditions before logging
            if StepSuccess and PlaybookStep.HasConditions("Playbook Cond. Type ori"::Success) then begin
                ConditionHolds := JsonHelper.EvaluateConditionSet(ResponseJson, PlaybookStep."Playbook Code",
                    PlaybookStep."Step No.", "Playbook Cond. Type ori"::Success);
                CheckAnswered := true;
                StepSuccess := ConditionHolds;
            end;
        end;

        // A Check step answers a question. A false condition routes down the failure
        // path exactly as before, but it is not a failure and must not fail the run.
        TechnicalFailure := not StepSuccess and not (PlaybookStep.IsCheck() and CheckAnswered);

        StepsExecuted += 1;
        LogErrorText := ErrorText;
        if not TechnicalFailure then begin
            StepStatus := "Playbook Inst. Status ori"::Completed;
            if PlaybookStep.IsCheck() and CheckAnswered and not ConditionHolds then
                OutcomeNote := CheckAnsweredNoTok;
        end else begin
            StepStatus := "Playbook Inst. Status ori"::Failed;
            StepsFailed += 1;
            // A Failed step always says why: the message type's own error, else the condition that did not hold.
            if LogErrorText = '' then begin
                ErrorText := DescribeFailedStep(PlaybookStep, ResponseText);
                LogErrorText := ErrorText;
            end;
        end;
        if not TechnicalFailure then
            CalledRunFailed := IsCalledRunFailed(PlaybookStep, ResponseText, ErrorText);
        if CalledRunFailed then
            LogErrorText := ErrorText;

        LogMgt.LogStep(InstanceId, PlaybookStep."Step No.", LogIterationNo, PlaybookStep."Message Type",
            RequestText, ResponseText, StepDuration, StepStatus, LogErrorText, '', Workspace.ToText(), ConfirmationNote, OutcomeNote);
        NoteRunUnit(PlaybookStep, RequestText, (StepStatus = "Playbook Inst. Status ori"::Failed) or CalledRunFailed, false);
        Workspace.WriteFromResponse(PlaybookStep."Step No.", CurrentPageNo, false, ResponseText, PlaybookStep."Result Log Paths");

        RecordStepOutcome(PlaybookStep, Workspace.StatusToText(StepStatus), PlaybookStep.IsCheck() and CheckAnswered, ConditionHolds, StepDuration, ErrorText, ResponseText, 0, 0);
        ApplyErrorConditions(PlaybookStep, CalledRunFailed);
        if ChildStopped and not PlaybookStep."Exclude From Run Status" then
            if PlaybookStep."Next Step No. (Failure)" = 0 then
                ChildStopEndingText := ErrorText;

        if PlaybookStep."Retry Until Done" then
            WaitMgt.SaveStepFinished(Wait, ResponseText);

        LastResponseText := ResponseText;
    end;

    local procedure ExecuteForEachStep(PlaybookStep: Record "Playbook Step ori"; InstanceId: Guid; var ResponseStore: Dictionary of [Integer, JsonObject]; var StepSuccess: Boolean; var StepsExecuted: Integer; var StepsFailed: Integer; var ItemsProcessed: Integer; var LastResponseText: Text)
    var
        Transform: Codeunit "Playbook Transform Exec ori";
        SourceResponseJson: JsonObject;
        ItemsArray: JsonArray;
        TransformedRows: JsonArray;
        ElementToken: JsonToken;
        ElementObj: JsonObject;
        RequestJson: JsonObject;
        ResponseJson: JsonObject;
        RequestText: Text;
        ResponseText: Text;
        RequestTemplate: Text;
        ElementText: Text;
        ErrorText: Text;
        StartTime: DateTime;
        StepDuration: Duration;
        StepStatus: Enum "Playbook Inst. Status ori";
        i: Integer;
        ItemSuccess: Boolean;
        AnyFailed: Boolean;
        ItemOutcome: Text;
        AggregateStatus: Text;
        ItemsHere: Integer;
        ItemsFailedHere: Integer;
        LogErrorText: Text;
        OutcomeNote: Text;
        FirstItemErrorText: Text;
        PreviewMode: Boolean;
        ConfirmationNote: Text;
        ChildStopped: Boolean;
        FirstErrorIsChildStop: Boolean;
        CalledRunFailed: Boolean;
        CalledErrorText: Text;
        RowErrorText: Text;
        CalledCheckText: Text;
    begin
        if PlaybookStep.StopsAtFirstSuccess() then begin
            ExecuteSearchStep(PlaybookStep, InstanceId, ResponseStore, StepSuccess, StepsExecuted, StepsFailed, ItemsProcessed, LastResponseText);
            exit;
        end;
        StepSuccess := true;
        RequestTemplate := PlaybookStep.GetRequestTemplate();
        // One executor for all rows of this step execution, so that a Lookup list is indexed once.
        Transform.KeepIndexesBetweenRows();

        // Get the source array
        if not ResponseStore.ContainsKey(PlaybookStep."Iterate Source Step No.") then begin
            StepSuccess := false;
            exit;
        end;

        SourceResponseJson := ResponseStore.Get(PlaybookStep."Iterate Source Step No.");
        if not JsonHelper.ExtractArray(SourceResponseJson, PlaybookStep."Iterate Array Path", ItemsArray) then begin
            StepSuccess := true; // Empty array = nothing to do, not a failure
            exit;
        end;

        // Iterate
        for i := 0 to ItemsArray.Count() - 1 do begin
            if i >= 10000 then begin
                LogMgt.LogStep(InstanceId, PlaybookStep."Step No.", PageItemOffset + i, PlaybookStep."Message Type",
                    '', '', 0, "Playbook Inst. Status ori"::Cancelled, StrSubstNo(MaxIterationsErr, PlaybookStep."Step No.", 10000), '', Workspace.ToText());
                if CalledRunFailed then
                    ApplyErrorConditions(PlaybookStep, true);
                StepSuccess := false;
                exit;
            end;

            // Skip if a prior step's same iteration failed
            if (PlaybookStep."Skip If Step Failed" <> 0) and
               not GetIterationSuccess(PlaybookStep."Skip If Step Failed", PageItemOffset + i)
            then begin
                ItemsArray.Get(i, ElementToken);
                ElementToken.WriteTo(ElementText);
                LogMgt.LogStep(InstanceId, PlaybookStep."Step No.", PageItemOffset + i, PlaybookStep."Message Type",
                    '', '', 0, "Playbook Inst. Status ori"::Cancelled, SkippedPriorFailedTok, ElementText, Workspace.ToText());
                Workspace.RecordIteration(PlaybookStep."Step No.", PageItemOffset + i, 'Skipped', ElementToken, '',
                    PlaybookStep."Exclude From Run Status");
            end else begin

                ItemsArray.Get(i, ElementToken);
                if ElementToken.IsObject() then
                    ElementObj := ElementToken.AsObject()
                else
                    Clear(ElementObj);

                ElementToken.WriteTo(ElementText);

                // Store current element and iteration index for template resolution
                Workspace.SetToken('_current', ElementToken);
                Workspace.SetValue('_iter', Format(PageItemOffset + i));

                // Build request from template
                Clear(RequestJson);
                if RequestTemplate <> '' then
                    RequestJson.ReadFrom(RequestTemplate);
                PreviewMode := PreviewCountMgt.TakeMarker(RequestJson) and (PlaybookStep."Step Kind" = PlaybookStep."Step Kind"::Message);
                Clear(ConfirmationNote);
                Clear(ResponseText);
                ItemSuccess := JsonHelper.TryResolveWorkspaceRefs(RequestJson, ErrorText);
                RequestJson.WriteTo(RequestText);

                StartTime := CurrentDateTime();
                ChildStopped := false;
                if ItemSuccess then
                    if PlaybookStep."Step Kind" = PlaybookStep."Step Kind"::Transform then
                        ItemSuccess := ExecuteTransform(Transform, PlaybookStep, ElementObj, ResponseText, ErrorText)
                    else
                        ExecuteStepKind(PlaybookStep, RequestJson, RequestText, PreviewMode, ResponseText, ItemSuccess, ErrorText, ConfirmationNote, ChildStopped);
                StepDuration := CurrentDateTime() - StartTime;

                // An error answer from the message type is a technical failure, not the answer
                // "no": a Check step must not evaluate its Success conditions against it.
                if ItemSuccess and PlaybookStep.IsCheck() then
                    if JsonHelper.IsErrorResponse(ResponseText, ErrorText, PlaybookStep."Step No.") then
                        ItemSuccess := false;
                if ErrorText = '' then
                    JsonHelper.IsErrorResponse(ResponseText, ErrorText, PlaybookStep."Step No.");

                StepsExecuted += 1;
                ItemsProcessed += 1;

                if ItemSuccess then
                    StepStatus := "Playbook Inst. Status ori"::Completed
                else begin
                    StepStatus := "Playbook Inst. Status ori"::Failed;
                    StepsFailed += 1;
                    AnyFailed := true;
                end;

                if ItemSuccess then
                    ItemOutcome := 'Completed'
                else
                    if PlaybookStep.IsCheck() then
                        ItemOutcome := 'Errored'
                    else
                        ItemOutcome := 'Failed';

                // Evaluate condition on successful execution
                if ItemSuccess and PlaybookStep.HasConditions("Playbook Cond. Type ori"::Success) then begin
                    Clear(ResponseJson);
                    if (ResponseText <> '') and ResponseJson.ReadFrom(ResponseText) then
                        if not JsonHelper.EvaluateConditionSet(ResponseJson, PlaybookStep."Playbook Code",
                            PlaybookStep."Step No.", "Playbook Cond. Type ori"::Success) then begin
                            ItemSuccess := false;
                            if PlaybookStep.IsCheck() then begin
                                StepStatus := "Playbook Inst. Status ori"::Cancelled;
                                ItemOutcome := 'CheckFailed';
                            end else begin
                                StepStatus := "Playbook Inst. Status ori"::Failed;
                                ItemOutcome := 'Failed';
                                StepsFailed += 1;
                                AnyFailed := true;
                            end;
                        end;
                end;

                if (PlaybookStep."Step Kind" = PlaybookStep."Step Kind"::Transform) and ItemSuccess then begin
                    Clear(ResponseJson);
                    ResponseJson.ReadFrom(ResponseText);
                    TransformedRows.Add(ResponseJson);
                end;

                LogErrorText := ErrorText;
                OutcomeNote := '';
                if ItemOutcome = 'CheckFailed' then begin
                    // The answer no is an outcome, not an error: it never goes to Error Text.
                    LogErrorText := '';
                    OutcomeNote := CheckAnsweredNoTok;
                end else
                    if (StepStatus = "Playbook Inst. Status ori"::Failed) and (LogErrorText = '') then
                        LogErrorText := DescribeFailedStep(PlaybookStep, ResponseText);
                if (StepStatus = "Playbook Inst. Status ori"::Failed) and (FirstItemErrorText = '') then begin
                    FirstItemErrorText := LogErrorText;
                    FirstErrorIsChildStop := ChildStopped;
                end;
                RowErrorText := LogErrorText;
                if StepStatus <> "Playbook Inst. Status ori"::Failed then
                    NoteCalledRun(PlaybookStep, ResponseText, RowErrorText, CalledRunFailed, CalledErrorText);

                LogMgt.LogStep(InstanceId, PlaybookStep."Step No.", PageItemOffset + i, PlaybookStep."Message Type",
                    RequestText, ResponseText, StepDuration, StepStatus, RowErrorText, ElementText, Workspace.ToText(), ConfirmationNote, OutcomeNote);
                NoteRunUnit(PlaybookStep, RequestText, (StepStatus = "Playbook Inst. Status ori"::Failed) or IsCalledRunFailed(PlaybookStep, ResponseText, CalledCheckText), true);
                SetIterationSuccess(PlaybookStep."Step No.", PageItemOffset + i, ItemSuccess);
                Workspace.WriteFromResponse(PlaybookStep."Step No.", PageItemOffset + i, true, ResponseText, PlaybookStep."Result Log Paths");
                Workspace.SetToken(Format(PlaybookStep."Step No.") + '.' + Format(PageItemOffset + i) + '._item', ElementToken);
                Workspace.RecordIteration(PlaybookStep."Step No.", PageItemOffset + i, ItemOutcome, ElementToken,
                    LogErrorText + OutcomeNote, PlaybookStep."Exclude From Run Status");
                Workspace.RecordStepSummary(PlaybookStep."Step No.", ResponseText, PlaybookStep."Summary Paths",
                    PlaybookStep."Exclude From Run Status");
                if ItemOutcome in ['Failed', 'Errored'] then
                    ItemsFailedHere += 1;
                ItemsHere += 1;

                if not ItemSuccess and PlaybookStep."Stop On Item Error" then begin
                    // Persist the aggregate before returning; otherwise a failed action can leave the run Completed.
                    if AnyFailed then
                        AggregateStatus := 'Failed'
                    else begin
                        AggregateStatus := 'Completed';
                        LogErrorText := CalledErrorText;
                    end;
                    RecordStepOutcome(PlaybookStep, AggregateStatus, false, false, StepDuration, LogErrorText,
                        ResponseText, ItemsHere, ItemsFailedHere);
                    ApplyErrorConditions(PlaybookStep, CalledRunFailed and not AnyFailed);
                    if FirstErrorIsChildStop and not PlaybookStep."Exclude From Run Status" then
                        if PlaybookStep."Next Step No. (Failure)" = 0 then
                            ChildStopEndingText := FirstItemErrorText;
                    LastResponseText := ResponseText;
                    StepSuccess := false;
                    exit;
                end;
            end; // else (not skipped)
        end;

        // A Transform produces an array for downstream forEach steps; message steps retain their prior behavior.
        if PlaybookStep."Step Kind" = PlaybookStep."Step Kind"::Transform then begin
            Clear(ResponseJson);
            ResponseJson.Add('result', TransformedRows);
            if ResponseStore.ContainsKey(PlaybookStep."Step No.") then
                ResponseStore.Set(PlaybookStep."Step No.", ResponseJson)
            else
                ResponseStore.Add(PlaybookStep."Step No.", ResponseJson);
            Workspace.SetToken(Format(PlaybookStep."Step No.", 0, 9) + '.result', TransformedRows.AsToken());
            ResponseJson.WriteTo(ResponseText);
        end;
        StepSuccess := not AnyFailed or not PlaybookStep."Stop On Item Error";

        if AnyFailed then
            AggregateStatus := 'Failed'
        else begin
            AggregateStatus := 'Completed';
            FirstItemErrorText := CalledErrorText;
        end;
        RecordStepOutcome(PlaybookStep, AggregateStatus, false, false, 0, FirstItemErrorText, '', ItemsHere, ItemsFailedHere);
        ApplyErrorConditions(PlaybookStep, CalledRunFailed and not AnyFailed);

        LastResponseText := ResponseText;
    end;

    /// <summary>
    /// A repeating Check step with Stop At First Success (#558): the items run in order until one meets the Success
    /// conditions. An answer of RecordNotFound, or a condition that is not met, is the answer "no" and the next item
    /// is tried; any other error fails the step. StepSuccess is true only for a hit.
    /// </summary>
    local procedure ExecuteSearchStep(PlaybookStep: Record "Playbook Step ori"; InstanceId: Guid; var ResponseStore: Dictionary of [Integer, JsonObject]; var StepSuccess: Boolean; var StepsExecuted: Integer; var StepsFailed: Integer; var ItemsProcessed: Integer; var LastResponseText: Text)
    var
        ItemsArray: JsonArray;
        SourceResponseJson: JsonObject;
        RequestJson: JsonObject;
        ResponseJson: JsonObject;
        ElementToken: JsonToken;
        RequestTemplate: Text;
        RequestText: Text;
        ResponseText: Text;
        ElementText: Text;
        ErrorText: Text;
        LogErrorText: Text;
        OutcomeNote: Text;
        ItemOutcome: Text;
        ConfirmationNote: Text;
        StartTime: DateTime;
        StepDuration: Duration;
        StepStatus: Enum "Playbook Inst. Status ori";
        i: Integer;
        ItemsHere: Integer;
        ItemsFailedHere: Integer;
        PreviewMode: Boolean;
        ItemSuccess: Boolean;
        ChildStopped: Boolean;
        Hit: Boolean;
        CalledRunFailed: Boolean;
        CalledErrorText: Text;
        RowErrorText: Text;
        CalledCheckText: Text;
    begin
        StepSuccess := false;
        SearchFailed := false;
        ItemsHere := 0;
        ItemsFailedHere := 0;
        // Inside a paged block the hit is forgotten once, when the block starts.
        if not InPagedBlock then
            Workspace.RemoveFirst(PlaybookStep."Step No.");

        if not ResponseStore.ContainsKey(PlaybookStep."Iterate Source Step No.") then begin
            StepsExecuted += 1;
            StepsFailed += 1;
            FailSearch(PlaybookStep, InstanceId, PageItemOffset, StrSubstNo(SearchNoSourceErr, PlaybookStep."Step No.", PlaybookStep."Iterate Source Step No."), '', 0, 0);
            exit;
        end;
        SourceResponseJson := ResponseStore.Get(PlaybookStep."Iterate Source Step No.");
        if not JsonHelper.ExtractArray(SourceResponseJson, PlaybookStep."Iterate Array Path", ItemsArray) then
            OutcomeNote := StrSubstNo(SearchNoListTxt, PlaybookStep."Iterate Array Path", PlaybookStep."Iterate Source Step No.")
        else
            if ItemsArray.Count() = 0 then
                OutcomeNote := StrSubstNo(SearchEmptyListTxt, PlaybookStep."Iterate Array Path", PlaybookStep."Iterate Source Step No.");
        if OutcomeNote <> '' then
            LogMgt.LogStep(InstanceId, PlaybookStep."Step No.", PageItemOffset, PlaybookStep."Message Type",
                '', '', 0, "Playbook Inst. Status ori"::Cancelled, '', '', Workspace.ToText(), '', OutcomeNote);

        RequestTemplate := PlaybookStep.GetRequestTemplate();
        for i := 0 to ItemsArray.Count() - 1 do begin
            if i >= 10000 then begin
                // The rest of the list was not searched, so the answer is not "no".
                // The Failed row carries the note: a second row on the same iteration would replace it.
                StepsFailed += 1;
                FailSearch(PlaybookStep, InstanceId, PageItemOffset + i, StrSubstNo(MaxIterationsErr, PlaybookStep."Step No.", 10000),
                    CountUntried(PlaybookStep, i, ItemsArray.Count() - i), ItemsHere, ItemsFailedHere);
                exit;
            end;
            ItemsArray.Get(i, ElementToken);
            ElementToken.WriteTo(ElementText);
            if (PlaybookStep."Skip If Step Failed" <> 0) and
               not GetIterationSuccess(PlaybookStep."Skip If Step Failed", PageItemOffset + i)
            then begin
                LogMgt.LogStep(InstanceId, PlaybookStep."Step No.", PageItemOffset + i, PlaybookStep."Message Type",
                    '', '', 0, "Playbook Inst. Status ori"::Cancelled, SkippedPriorFailedTok, ElementText, Workspace.ToText());
                Workspace.RecordIteration(PlaybookStep."Step No.", PageItemOffset + i, 'Skipped', ElementToken, '',
                    PlaybookStep."Exclude From Run Status");
                SetIterationSuccess(PlaybookStep."Step No.", PageItemOffset + i, false);
            end else begin
                Workspace.SetToken('_current', ElementToken);
                Workspace.SetValue('_iter', Format(PageItemOffset + i));
                Clear(RequestJson);
                if RequestTemplate <> '' then
                    RequestJson.ReadFrom(RequestTemplate);
                PreviewMode := PreviewCountMgt.TakeMarker(RequestJson);
                Clear(ConfirmationNote);
                Clear(ResponseText);
                Clear(ResponseJson);
                ErrorText := '';
                ChildStopped := false;
                ItemSuccess := JsonHelper.TryResolveWorkspaceRefs(RequestJson, ErrorText);
                RequestJson.WriteTo(RequestText);
                StartTime := CurrentDateTime();
                if ItemSuccess then
                    ExecuteStepKind(PlaybookStep, RequestJson, RequestText, PreviewMode, ResponseText, ItemSuccess, ErrorText, ConfirmationNote, ChildStopped);
                StepDuration := CurrentDateTime() - StartTime;

                StepsExecuted += 1;
                ItemsProcessed += 1;
                ItemsHere += 1;
                Hit := false;
                LogErrorText := '';
                OutcomeNote := '';
                StepStatus := "Playbook Inst. Status ori"::Cancelled;
                ItemOutcome := 'CheckFailed';
                if IsRecordNotFound(ResponseText) then
                    OutcomeNote := CheckAnsweredNoTok
                else begin
                    if ItemSuccess then
                        ItemSuccess := not JsonHelper.IsErrorResponse(ResponseText, ErrorText, PlaybookStep."Step No.");
                    if ItemSuccess then
                        if (ResponseText = '') or not ResponseJson.ReadFrom(ResponseText) then begin
                            ItemSuccess := false;
                            ErrorText := StrSubstNo(SearchNoAnswerErr, PlaybookStep."Step No.");
                        end else
                            if not PlaybookStep.HasConditions("Playbook Cond. Type ori"::Success) then begin
                                ItemSuccess := false;
                                ErrorText := StrSubstNo(SearchNoConditionErr, PlaybookStep."Step No.");
                            end else
                                Hit := JsonHelper.EvaluateConditionSet(ResponseJson, PlaybookStep."Playbook Code",
                                    PlaybookStep."Step No.", "Playbook Cond. Type ori"::Success);
                    if Hit then begin
                        StepStatus := "Playbook Inst. Status ori"::Completed;
                        ItemOutcome := 'Completed';
                    end else
                        if ItemSuccess then
                            OutcomeNote := CheckAnsweredNoTok
                        else begin
                            StepStatus := "Playbook Inst. Status ori"::Failed;
                            ItemOutcome := 'Errored';
                            StepsFailed += 1;
                            ItemsFailedHere += 1;
                            if ErrorText = '' then
                                if not JsonHelper.IsErrorResponse(ResponseText, ErrorText, PlaybookStep."Step No.") then
                                    ErrorText := JsonHelper.DescribeStepFailure(ResponseText, PlaybookStep."Playbook Code",
                                        PlaybookStep."Step No.", "Playbook Cond. Type ori"::Success);
                            LogErrorText := ErrorText;
                        end;
                end;
                RowErrorText := LogErrorText;
                if StepStatus <> "Playbook Inst. Status ori"::Failed then
                    NoteCalledRun(PlaybookStep, ResponseText, RowErrorText, CalledRunFailed, CalledErrorText);

                LogMgt.LogStep(InstanceId, PlaybookStep."Step No.", PageItemOffset + i, PlaybookStep."Message Type",
                    RequestText, ResponseText, StepDuration, StepStatus, RowErrorText, ElementText, Workspace.ToText(), ConfirmationNote, OutcomeNote);
                NoteRunUnit(PlaybookStep, RequestText, (StepStatus = "Playbook Inst. Status ori"::Failed) or IsCalledRunFailed(PlaybookStep, ResponseText, CalledCheckText), true);
                SetIterationSuccess(PlaybookStep."Step No.", PageItemOffset + i, Hit);
                Workspace.WriteFromResponse(PlaybookStep."Step No.", PageItemOffset + i, true, ResponseText, PlaybookStep."Result Log Paths");
                Workspace.SetToken(Format(PlaybookStep."Step No.") + '.' + Format(PageItemOffset + i) + '._item', ElementToken);
                Workspace.RecordIteration(PlaybookStep."Step No.", PageItemOffset + i, ItemOutcome, ElementToken,
                    LogErrorText + OutcomeNote, PlaybookStep."Exclude From Run Status");
                Workspace.RecordStepSummary(PlaybookStep."Step No.", ResponseText, PlaybookStep."Summary Paths",
                    PlaybookStep."Exclude From Run Status");
                LastResponseText := ResponseText;

                if Hit then begin
                    Workspace.SetFirst(PlaybookStep."Step No.", ElementToken, ResponseJson);
                    StepSuccess := true;
                end;
                if Hit or (StepStatus = "Playbook Inst. Status ori"::Failed) then begin
                    LogUntried(PlaybookStep, InstanceId, i + 1, ItemsArray.Count() - i - 1);
                    SearchFailed := not Hit;
                    if Hit then
                        LogErrorText := CalledErrorText;
                    RecordSearchOutcome(PlaybookStep, Hit, true, StepDuration, LogErrorText, ItemsHere, ItemsFailedHere, CalledRunFailed);
                    if ChildStopped and SearchFailed and not PlaybookStep."Exclude From Run Status" then
                        if PlaybookStep."Next Step No. (Failure)" = 0 then
                            ChildStopEndingText := LogErrorText;
                    exit;
                end;
            end;
        end;

        // No hit. Inside a paged block the answer "no" is given only after the last page.
        RecordSearchOutcome(PlaybookStep, false, not PagedRecordsRemain, 0, CalledErrorText, ItemsHere, ItemsFailedHere, CalledRunFailed);
    end;

    local procedure RecordSearchOutcome(PlaybookStep: Record "Playbook Step ori"; Hit: Boolean; IsAnswered: Boolean; StepDuration: Duration; ErrorText: Text; ItemsHere: Integer; ItemsFailedHere: Integer; CalledRunFailed: Boolean)
    var
        StatusText: Text;
    begin
        if SearchFailed then
            StatusText := 'Failed'
        else
            StatusText := 'Completed';
        RecordStepOutcome(PlaybookStep, StatusText, IsAnswered and not SearchFailed, Hit, StepDuration, ErrorText, '', ItemsHere, ItemsFailedHere);
        ApplyErrorConditions(PlaybookStep, CalledRunFailed and not SearchFailed);
        if IsAnswered then
            MarkFailedCall(PlaybookStep."Step No.");
    end;

    /// <summary>Fails a search step that cannot say whether there is a hit, with the reason on a Failed log row.</summary>
    local procedure FailSearch(PlaybookStep: Record "Playbook Step ori"; InstanceId: Guid; IterationNo: Integer; ReasonText: Text; OutcomeNote: Text; ItemsHere: Integer; ItemsFailedHere: Integer)
    begin
        SearchFailed := true;
        LogMgt.LogStep(InstanceId, PlaybookStep."Step No.", IterationNo, PlaybookStep."Message Type",
            '', '', 0, "Playbook Inst. Status ori"::Failed, ReasonText, '', Workspace.ToText(), '', OutcomeNote);
        RecordSearchOutcome(PlaybookStep, false, false, 0, ReasonText, ItemsHere, ItemsFailedHere, false);
    end;

    /// <summary>One log row for what a search did not try, with the count added to the skipped items.</summary>
    local procedure LogUntried(PlaybookStep: Record "Playbook Step ori"; InstanceId: Guid; FromIndex: Integer; UntriedCount: Integer)
    var
        NoteText: Text;
    begin
        NoteText := CountUntried(PlaybookStep, FromIndex, UntriedCount);
        if NoteText <> '' then
            LogMgt.LogStep(InstanceId, PlaybookStep."Step No.", PageItemOffset + FromIndex, PlaybookStep."Message Type",
                '', '', 0, "Playbook Inst. Status ori"::Cancelled, '', '', Workspace.ToText(), '', NoteText);
    end;

    /// <summary>Counts what a search did not try as skipped items and returns the note that says so.</summary>
    local procedure CountUntried(PlaybookStep: Record "Playbook Step ori"; FromIndex: Integer; UntriedCount: Integer) NoteText: Text
    var
        i: Integer;
    begin
        for i := FromIndex to FromIndex + UntriedCount - 1 do
            SetIterationSuccess(PlaybookStep."Step No.", PageItemOffset + i, false);
        if UntriedCount > 0 then begin
            Workspace.AddSkippedItems(PlaybookStep."Step No.", UntriedCount, PlaybookStep."Exclude From Run Status");
            NoteText := StrSubstNo(NotTriedTxt, UntriedCount);
        end;
        if PagedRecordsRemain then
            NoteText := (NoteText + ' ' + LaterPagesNotReadTxt).TrimStart();
    end;

    local procedure IsRecordNotFound(ResponseText: Text): Boolean
    var
        ResponseJson: JsonObject;
        CodeToken: JsonToken;
        ErrorText: Text;
    begin
        if not JsonHelper.IsErrorResponse(ResponseText, ErrorText) then
            exit(false);
        ResponseJson.ReadFrom(ResponseText);
        if not ResponseJson.Get('code', CodeToken) then
            exit(false);
        if not CodeToken.IsValue() then
            exit(false);
        exit(CodeToken.AsValue().AsText() = 'RecordNotFound');
    end;

    /// <summary>Removes the earlier hit of every search step of a paged block, before the block starts.</summary>
    local procedure ForgetSearchHits(PagedStep: Record "Playbook Step ori")
    var
        ChainStep: Record "Playbook Step ori";
    begin
        ChainStep.SetRange("Playbook Code", PagedStep."Playbook Code");
        ChainStep.SetRange("Step No.", PagedStep."Step No.", PagedStep."Page Through Step No.");
        ChainStep.SetRange("Stop At First Success", true);
        ChainStep.SetLoadFields("Step No.");
        if PagedStep."Page Through Step No." >= PagedStep."Step No." then
            if ChainStep.FindSet() then
                repeat
                    Workspace.RemoveFirst(ChainStep."Step No.");
                until ChainStep.Next() = 0;
    end;

    local procedure StepTypeName(Step: Record "Playbook Step ori"): Text
    begin
        case Step."Step Kind" of
            Step."Step Kind"::Transform:
                exit('Transform');
            Step."Step Kind"::StopWithError:
                exit('StopWithError');
            Step."Step Kind"::WaitForConfirmation:
                exit('WaitForConfirmation');
        end;
        exit(Workspace.MessageTypeToText(Step."Message Type"));
    end;

    local procedure ExecuteStepKind(Step: Record "Playbook Step ori"; Input: JsonObject; var RequestText: Text; PreviewMode: Boolean; var ResponseText: Text; var Success: Boolean; var ErrorText: Text; var ConfirmationNote: Text; var ChildStopped: Boolean)
    var
        Transform: Codeunit "Playbook Transform Exec ori";
    begin
        ConfirmationNote := '';
        ChildStopped := false;
        AnyStepDispatched := true;
        case Step."Step Kind" of
            Step."Step Kind"::Transform:
                Success := ExecuteTransform(Transform, Step, Input, ResponseText, ErrorText);
            Step."Step Kind"::Message:
                DispatchMessage(Step, PreviewMode, RequestText, ResponseText, Success, ErrorText, ConfirmationNote, ChildStopped);
            else begin
                Success := false;
                ErrorText := UnsupportedKindErr;
            end;
        end;
    end;

    /// <summary>Maps one row and, when that fails, keeps whether a lock was the reason (#612).</summary>
    local procedure ExecuteTransform(var Transform: Codeunit "Playbook Transform Exec ori"; Step: Record "Playbook Step ori"; Input: JsonObject; var ResponseText: Text; var ErrorText: Text): Boolean
    begin
        if Transform.Execute(Step, Input, ResponseText, ErrorText) then
            exit(true);
        CallRaised := true;
        CallLocked := JsonHelper.IsLockAnswer(Step."Message Type", ResponseText, Transform.GetPlatformErrorCode(), CallRaised);
        exit(false);
    end;

    /// <summary>
    /// Sends the message of a step. The workspace is one document per session and a called playbook starts with an
    /// empty one, so the caller's document is put back after every Orchestrator.Playbook.Run, whatever the outcome
    /// (#589). When the called playbook was stopped by its author the step fails with exactly the called run's text.
    /// </summary>
    local procedure DispatchMessage(Step: Record "Playbook Step ori"; PreviewMode: Boolean; var RequestText: Text; var ResponseText: Text; var StepSuccess: Boolean; var ErrorText: Text; var ConfirmationNote: Text; var ChildStopped: Boolean)
    var
        CallerData: JsonObject;
        ResponseJson: JsonObject;
        Token: JsonToken;
        IsPlaybookCall: Boolean;
    begin
        ChildStopped := false;
        IsPlaybookCall := Step."Message Type" = "Message Type ori"::"Orchestrator.Playbook.Run";
        if IsPlaybookCall then
            CallerData := Workspace.GetData().Clone().AsObject();
        CallMade := true;
        if PreviewMode then begin
            PreviewCountMgt.Run(Step, RequestText, ResponseText, StepSuccess, ErrorText, ConfirmationNote);
            CallRaised := PreviewCountMgt.DidRaise();
            CallLocked := JsonHelper.IsLockAnswer(Step."Message Type", ResponseText, PreviewCountMgt.GetPlatformErrorCode(), CallRaised);
        end else
            ExecuteMessageType(Step."Message Type", RequestText, ResponseText, StepSuccess, ErrorText);
        if not IsPlaybookCall then
            exit;

        Workspace.SetData(CallerData);
        if not ResponseJson.ReadFrom(ResponseText) then
            exit;
        if not ResponseJson.Get('authoredStop', Token) then
            exit;
        if not Token.AsValue().AsBoolean() then
            exit;
        ChildStopped := true;
        StepSuccess := false;
        if ResponseJson.Get('error', Token) then
            ErrorText := Token.AsValue().AsText();
    end;

    /// <summary>True when the step called a playbook and that run ended Failed. ErrorText receives the error of that run and is not changed otherwise.</summary>
    local procedure IsCalledRunFailed(Step: Record "Playbook Step ori"; ResponseText: Text; var ErrorText: Text): Boolean
    begin
        if Step."Step Kind" <> Step."Step Kind"::Message then
            exit(false);
        if Step."Message Type" <> "Message Type ori"::"Orchestrator.Playbook.Run" then
            exit(false);
        exit(JsonHelper.IsFailedPlaybookAnswer(ResponseText, ErrorText));
    end;

    /// <summary>
    /// The Error Text of a Failed step that has no error of its own: the condition that did not hold and, when the
    /// step called a playbook that failed, the error of that run (#639).
    /// </summary>
    local procedure DescribeFailedStep(Step: Record "Playbook Step ori"; ResponseText: Text): Text
    var
        ConditionText: Text;
        CalledErrorText: Text;
    begin
        ConditionText := JsonHelper.DescribeStepFailure(ResponseText, Step."Playbook Code", Step."Step No.", "Playbook Cond. Type ori"::Success);
        if not IsCalledRunFailed(Step, ResponseText, CalledErrorText) then
            exit(ConditionText);
        exit(JsonHelper.AddCalledRunError(ConditionText, CalledErrorText, Step."Step No."));
    end;

    /// <summary>Keeps, over the rounds of a step, that a called playbook failed and the error of the first one that did.</summary>
    local procedure NoteCalledRun(Step: Record "Playbook Step ori"; ResponseText: Text; var RowErrorText: Text; var CalledRunFailed: Boolean; var CalledErrorText: Text)
    begin
        if not IsCalledRunFailed(Step, ResponseText, RowErrorText) then
            exit;
        if not CalledRunFailed then
            CalledErrorText := RowErrorText;
        CalledRunFailed := true;
    end;

    local procedure ExecuteMessageType(MessageType: Enum "Message Type ori"; RequestText: Text; var ResponseText: Text; var StepSuccess: Boolean; var ErrorText: Text)
    var
        StepExecutor: Codeunit "Playbook Step Executor ori";
    begin
        Clear(ResponseText);
        ErrorText := '';
        Commit();
        StepSuccess := StepExecutor.Execute(MessageType, '', RequestText, ResponseText, ErrorText);
        CallRaised := StepExecutor.DidRaise();
        CallLocked := JsonHelper.IsLockAnswer(MessageType, ResponseText, StepExecutor.GetPlatformErrorCode(), CallRaised);
    end;

    /// <summary>
    /// Start conditions are evaluated against the workspace, before the step runs —
    /// unlike Success conditions, which see only the step's own response afterwards.
    /// </summary>
    local procedure StartConditionsHold(PlaybookStep: Record "Playbook Step ori"): Boolean
    begin
        if not PlaybookStep.HasConditions("Playbook Cond. Type ori"::Start) then
            exit(true);
        exit(JsonHelper.EvaluateConditionSet(Workspace.GetData(), PlaybookStep."Playbook Code",
            PlaybookStep."Step No.", "Playbook Cond. Type ori"::Start));
    end;

    /// <summary>
    /// A skipped step is Cancelled, never Failed — the run's failure total drives the
    /// instance status, and a skipped success-path report must not fail the playbook.
    /// </summary>
    local procedure RecordSkippedStep(PlaybookStep: Record "Playbook Step ori"; InstanceId: Guid)
    begin
        LogMgt.LogStep(InstanceId, PlaybookStep."Step No.", 0, PlaybookStep."Message Type",
            '', '', 0, "Playbook Inst. Status ori"::Cancelled, SkippedByStartCondTok, '', Workspace.ToText());
        Workspace.RecordStepSkipped(PlaybookStep."Step No.", PlaybookStep.Description,
            StepTypeName(PlaybookStep), SkippedByStartCondTok, PlaybookStep."Exclude From Run Status");
        Workspace.RollUpRun(PlaybookStep."Step No.", 'Cancelled', 0, 0, PlaybookStep."Exclude From Run Status");
    end;

    local procedure RecordStepOutcome(PlaybookStep: Record "Playbook Step ori"; StatusText: Text; IsCheckAnswered: Boolean; CheckResult: Boolean; StepDuration: Duration; ErrorText: Text; ResponseText: Text; ItemsHere: Integer; ItemsFailedHere: Integer)
    begin
        Workspace.RecordStep(PlaybookStep."Step No.", PlaybookStep.Description, StepTypeName(PlaybookStep),
            StatusText, IsCheckAnswered, CheckResult, StepDuration, ErrorText, PlaybookStep."Exclude From Run Status");
        Workspace.RecordStepSummary(PlaybookStep."Step No.", ResponseText, PlaybookStep."Summary Paths",
            PlaybookStep."Exclude From Run Status");
        Workspace.RollUpRun(PlaybookStep."Step No.", StatusText, ItemsHere, ItemsFailedHere,
            PlaybookStep."Exclude From Run Status");
    end;

    /// <summary>
    /// Error conditions fail the run without changing the branch — the step succeeded
    /// and the chain continues, but the outcome needs attention. A failed called playbook does the same (#589),
    /// once per step, unless the step is kept out of the run status. In a paged block the step runs once per page,
    /// so the failure is kept until the step has read its last page.
    /// </summary>
    local procedure ApplyErrorConditions(PlaybookStep: Record "Playbook Step ori"; CalledRunFailed: Boolean)
    begin
        if CalledRunFailed and not PlaybookStep."Exclude From Run Status" then
            NoteFailedCall(PlaybookStep."Step No.");
        if FailedCallStepNos.Contains(PlaybookStep."Step No.") then begin
            if not PagedRecordsRemain then
                MarkFailedCall(PlaybookStep."Step No.");
            exit;
        end;
        if not PlaybookStep.HasConditions("Playbook Cond. Type ori"::Error) then
            exit;
        if JsonHelper.EvaluateConditionSet(Workspace.GetData(), PlaybookStep."Playbook Code",
            PlaybookStep."Step No.", "Playbook Cond. Type ori"::Error)
        then
            Workspace.EscalateRunFailure(PlaybookStep."Step No.");
    end;

    /// <summary>Keeps that the called playbook of a step failed, with the place of that failure among the failed steps of the run.</summary>
    local procedure NoteFailedCall(StepNo: Integer)
    begin
        if FailedCallStepNos.Contains(StepNo) then
            exit;
        FailedCallStepNos.Add(StepNo);
        FailedCallPositions.Add(Workspace.FailedStepCount());
    end;

    /// <summary>Marks the run as failed at a step with a kept failure. Does nothing for other steps.</summary>
    local procedure MarkFailedCall(StepNo: Integer)
    var
        Index: Integer;
        LaterIndex: Integer;
    begin
        Index := FailedCallStepNos.IndexOf(StepNo);
        if Index = 0 then
            exit;
        if Workspace.EscalateRunFailureAt(StepNo, FailedCallPositions.Get(Index)) then
            for LaterIndex := Index + 1 to FailedCallPositions.Count() do
                FailedCallPositions.Set(LaterIndex, FailedCallPositions.Get(LaterIndex) + 1);
        FailedCallStepNos.RemoveAt(Index);
        FailedCallPositions.RemoveAt(Index);
    end;

    /// <summary>Marks the failures still kept when a paged block ends before its last page.</summary>
    local procedure MarkFailedCalls()
    begin
        while FailedCallStepNos.Count() > 0 do
            MarkFailedCall(FailedCallStepNos.Get(1));
    end;

    local procedure SetIterationSuccess(StepNo: Integer; IterationNo: Integer; Success: Boolean)
    begin
        PerItemResults.Set(StrSubstNo('%1-%2', StepNo, IterationNo), Success);
    end;

    local procedure GetIterationSuccess(StepNo: Integer; IterationNo: Integer): Boolean
    var
        Result: Boolean;
    begin
        if PerItemResults.Get(StrSubstNo('%1-%2', StepNo, IterationNo), Result) then
            exit(Result);
        exit(false);
    end;

    local procedure BigTextToText(var BT: BigText): Text
    var
        Result: Text;
    begin
        if BT.Length() = 0 then
            exit('');
        BT.GetSubText(Result, 1);
        exit(Result);
    end;

    local procedure TextToBigText(Source: Text; var Target: BigText)
    begin
        Clear(Target);
        if Source <> '' then
            Target.AddText(Source);
    end;

    local procedure StoreInitialRequest(InitialRequestText: Text)
    var
        InitialJson: JsonObject;
    begin
        if InitialRequestText = '' then
            exit;
        if not InitialJson.ReadFrom(InitialRequestText) then
            exit;
        Workspace.SetToken('_initial', InitialJson.AsToken());
    end;
}
