namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

/// <summary>
/// Runs the members of one Commit With Next Step group for one item inside a single Codeunit.Run scope (issue #288).
/// Every member is dispatched through <see cref="Msg Executor ori"/> with Omit Commit, and with a plain Codeunit.Run
/// (no return value), so a failing member raises and the runner's scope rolls back the whole item. The runner
/// commits once after the scope succeeds and writes the step log after a rollback. SingleInstance keeps the
/// per-member results readable after a failed run.
/// </summary>
codeunit 10035569 "Playbook Group Exec ori"
{
    Access = Internal;
    SingleInstance = true;

    trigger OnRun()
    var
        Step: Record "Playbook Step ori";
        MsgExecutor: Codeunit "Msg Executor ori";
        JsonHelper: Codeunit "Playbook JSON Helper ori";
        Workspace: Codeunit "Playbook Workspace ori";
        ResponseScrub: Codeunit "Playbook Response Scrub ori";
        RequestJson: JsonObject;
        ResponseJson: JsonObject;
        RequestText: Text;
        ResponseText: Text;
        ErrorText: Text;
        StartTime: DateTime;
        Index: Integer;
    begin
        for Index := 1 to Members.Count() do begin
            CurrentIndex := Index;
            Step.Get(PlaybookCode, Members.Get(Index));

            Clear(RequestJson);
            RequestText := Step.GetRequestTemplate();
            if (RequestText = '') and not IsIterated then
                RequestText := InitialRequestText;
            if RequestText <> '' then
                RequestJson.ReadFrom(RequestText);
            ErrorText := '';
            if not JsonHelper.TryResolveWorkspaceRefs(RequestJson, ErrorText) then
                Error(ErrorText);
            RequestJson.WriteTo(RequestText);
            RequestTexts.Set(Index, RequestText);

            StartTime := CurrentDateTime();
            MsgExecutor.SetParameters(Step."Message Type", '', RequestText);
            MsgExecutor.SetOmitCommit(true, Step."Playbook Code", Step."Step No.");
            MsgExecutor.Run();
            ResponseText := MsgExecutor.GetResponseText();
            ResponseScrub.Scrub(Workspace.MessageTypeToText(Step."Message Type"), ResponseText);
            ResponseTexts.Set(Index, ResponseText);
            Durations.Set(Index, CurrentDateTime() - StartTime);

            // A member that answers status Error fails the item: the group is all or nothing.
            ErrorText := '';
            if JsonHelper.IsErrorResponse(ResponseText, ErrorText) then
                Error(ErrorText);
            if Step.HasConditions("Playbook Cond. Type ori"::Success) then begin
                Clear(ResponseJson);
                if not ((ResponseText <> '') and ResponseJson.ReadFrom(ResponseText)) then
                    Error(JsonHelper.DescribeStepFailure(ResponseText, Step."Playbook Code", Step."Step No.", "Playbook Cond. Type ori"::Success));
                if not JsonHelper.EvaluateConditionSet(ResponseJson, Step."Playbook Code", Step."Step No.", "Playbook Cond. Type ori"::Success) then
                    Error(JsonHelper.DescribeStepFailure(ResponseText, Step."Playbook Code", Step."Step No.", "Playbook Cond. Type ori"::Success));
            end;

            // The next member may refer to this member's result for the same item.
            Workspace.WriteFromResponse(Step."Step No.", IterationNo, IsIterated, ResponseText, Step."Result Log Paths");
        end;
        CurrentIndex := 0;
    end;

    /// <summary>Prepares the scope for one item; call before Run.</summary>
    /// <param name="NewPlaybookCode">The playbook.</param>
    /// <param name="NewMembers">The member step numbers in run order.</param>
    /// <param name="NewIterationNo">The item index, or the page number when the group does not iterate.</param>
    /// <param name="NewIsIterated">True when the members iterate.</param>
    /// <param name="NewInitialRequestText">The run's initial request, used by a non-iterating member without a template.</param>
    procedure Setup(NewPlaybookCode: Code[20]; NewMembers: List of [Integer]; NewIterationNo: Integer; NewIsIterated: Boolean; NewInitialRequestText: Text)
    begin
        PlaybookCode := NewPlaybookCode;
        Members := NewMembers;
        IterationNo := NewIterationNo;
        IsIterated := NewIsIterated;
        InitialRequestText := NewInitialRequestText;
        Clear(RequestTexts);
        Clear(ResponseTexts);
        Clear(Durations);
        CurrentIndex := 0;
    end;

    /// <summary>The 1-based position of the member that failed in the last run, or 0 when the run succeeded.</summary>
    /// <returns>The member position.</returns>
    procedure GetFailedIndex(): Integer
    begin
        exit(CurrentIndex);
    end;

    /// <summary>The resolved request of a member in the last run.</summary>
    /// <param name="Index">The 1-based member position.</param>
    /// <returns>The request text, or an empty text when the member did not get that far.</returns>
    procedure GetRequestText(Index: Integer): Text
    begin
        if RequestTexts.ContainsKey(Index) then
            exit(RequestTexts.Get(Index));
    end;

    /// <summary>The response of a member in the last run.</summary>
    /// <param name="Index">The 1-based member position.</param>
    /// <returns>The response text, or an empty text.</returns>
    procedure GetResponseText(Index: Integer): Text
    begin
        if ResponseTexts.ContainsKey(Index) then
            exit(ResponseTexts.Get(Index));
    end;

    /// <summary>The run time of a member in the last run.</summary>
    /// <param name="Index">The 1-based member position.</param>
    /// <returns>The duration, or 0.</returns>
    procedure GetDuration(Index: Integer): Duration
    begin
        if Durations.ContainsKey(Index) then
            exit(Durations.Get(Index));
    end;

    var
        Members: List of [Integer];
        RequestTexts: Dictionary of [Integer, Text];
        ResponseTexts: Dictionary of [Integer, Text];
        Durations: Dictionary of [Integer, Duration];
        PlaybookCode: Code[20];
        InitialRequestText: Text;
        IterationNo: Integer;
        CurrentIndex: Integer;
        IsIterated: Boolean;
}
