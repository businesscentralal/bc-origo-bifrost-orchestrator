namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

/// <summary>
/// Executes a single message type through <see cref="Msg Executor ori"/>, which wraps the
/// Bifrost Foundation dispatcher in a Codeunit.Run scope. The isolation keeps a message type
/// that commits or fails from aborting the surrounding playbook run; binary responses are
/// returned base64-encoded in a JSON envelope.
/// </summary>
codeunit 10035572 "Playbook Step Executor ori"
{
    Access = Internal;

    /// <summary>
    /// Runs one playbook step by dispatching the given message type.
    /// </summary>
    /// <param name="MessageType">The Bifrost message type to execute.</param>
    /// <param name="Subject">Subject of the message. Pass an empty text when not applicable.</param>
    /// <param name="RequestText">JSON request payload. Pass an empty text when no payload is required.</param>
    /// <param name="ResponseText">Receives the response payload, or the error text when the step failed.</param>
    /// <param name="ErrorText">Receives the error text when the step failed.</param>
    /// <returns>True when the message type executed without raising an error.</returns>
    procedure Execute(MessageType: Enum "Message Type ori"; Subject: Text; RequestText: Text; var ResponseText: Text; var ErrorText: Text): Boolean
    var
        MsgExecutor: Codeunit "Msg Executor ori";
        Workspace: Codeunit "Playbook Workspace ori";
        ResponseScrub: Codeunit "Playbook Response Scrub ori";
        IsError: Boolean;
        StartTime: DateTime;
    begin
        StartTime := CurrentDateTime();

        MsgExecutor.SetParameters(MessageType, ResolveSubject(Subject, RequestText), RequestText);
        Workspace.EnterStep();
        // #612: the platform code of this call only, so an older error is never read.
        ClearLastError();
        if not MsgExecutor.Run() then begin
            ResponseText := GetLastErrorText();
            IsError := true;
        end else
            ResponseText := MsgExecutor.GetResponseText();
        PlatformErrorCode := GetLastErrorCode();
        CallRaised := IsError;
        Workspace.LeaveStep();

        if IsError then
            ErrorText := ResponseText
        else
            ResponseScrub.Scrub(Workspace.MessageTypeToText(MessageType), ResponseText);

        // MessageTypeToText, not Format: the request log stores the invariant dotted message-type
        // name ("Orchestrator.Report.Run"), while Format would store the localised caption.
        LogStep(Workspace.MessageTypeToText(MessageType), RequestText, ResponseText, not IsError, ErrorText, CurrentDateTime() - StartTime);
        exit(not IsError);
    end;

    /// <summary>#612: the platform error code read directly after the last call, empty when nothing raised.</summary>
    internal procedure GetPlatformErrorCode(): Text
    begin
        exit(PlatformErrorCode);
    end;

    /// <summary>#612: true when the last call raised an error instead of answering.</summary>
    internal procedure DidRaise(): Boolean
    begin
        exit(CallRaised);
    end;

    var
        PlatformErrorCode: Text;
        CallRaised: Boolean;

    local procedure LogStep(MessageType: Text; RequestText: Text; ResponseText: Text; Success: Boolean; ErrorText: Text; Elapsed: Duration)
    var
        Setup: Record "Setup ori";
        Logger: Codeunit "Request Logger ori";
    begin
        if not Setup.GetRequestDebugMode() then
            exit;

        Logger.Log(
            CopyStr(MessageType, 1, 50),
            'PLAY',
            '',
            'Bifrost Orchestrator Playbook Runner',
            0,
            Elapsed,
            Success,
            ErrorText,
            RequestText,
            ResponseText,
            Enum::"Request Log Type ori"::"Orchestrator Playbook");
        Logger.Insert();
    end;

    local procedure ResolveSubject(Subject: Text; RequestText: Text): Text
    var
        RequestJson: JsonObject;
        SubjectToken: JsonToken;
    begin
        if Subject <> '' then
            exit(Subject);
        if RequestText = '' then
            exit('');
        if not RequestJson.ReadFrom(RequestText) then
            exit('');
        if not RequestJson.Get('subject', SubjectToken) then
            exit('');
        if SubjectToken.IsValue() then
            exit(SubjectToken.AsValue().AsText());
    end;
}
