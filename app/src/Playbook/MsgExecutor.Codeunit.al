namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;
using System.Text;
using System.Utilities;

/// <summary>
/// Executes a single Bifrost message type in its own Codeunit.Run scope so that message types
/// which commit or fail are isolated from the surrounding playbook run. Delegates the actual
/// dispatch to the Bifrost Foundation <c>Dispatcher ori</c> codeunit. Binary responses
/// (non-text content types) are base64-encoded and wrapped in a JSON envelope.
/// </summary>
codeunit 10035603 "Msg Executor ori"
{
    Access = Internal;
    SingleInstance = true;

    trigger OnRun()
    var
        Dispatcher: Codeunit "Dispatcher ori";
        EffectGuard: Codeunit "Playbook Effect Guard ori";
        ResponseTempBlob: Codeunit "Temp Blob";
        Base64Convert: Codeunit "Base64 Convert";
        RequestContent: BigText;
        ResponseBigText: BigText;
        ResponseInStr: InStream;
        MessageVersion: Enum "Message Version ori";
        RequestedOmitCommit: Boolean;
        RequestedPlaybookCode: Code[20];
        RequestedStepNo: Integer;
    begin
        Clear(ResponseText);
        Clear(ResponseContentType);
        IsBinaryResponse := false;

        // Consume the per-run signal before validation, including a failed run in this SingleInstance.
        RequestedOmitCommit := OmitCommit;
        RequestedPlaybookCode := PlaybookCode;
        RequestedStepNo := StepNo;
        Clear(OmitCommit);
        Clear(PlaybookCode);
        Clear(StepNo);
        if RequestedOmitCommit then
            EffectGuard.CheckOmitCommitAllowed(RequestedPlaybookCode, RequestedStepNo, MessageType);

        if RequestText <> '' then
            RequestContent.AddText(RequestText);

        Dispatcher.EnqueueAndProcess(MessageType, MessageVersion::"1.0", SubjectText, SourceText, 'application/json',
            RequestContent, EmptyTaskId, GlobalLanguage(), EmptyMessageId, ResponseTempBlob, ResponseContentType, ResponseTime, RequestedOmitCommit);

        if IsPassThroughContentType(ResponseContentType) then begin
            ResponseTempBlob.CreateInStream(ResponseInStr, TextEncoding::UTF8);
            ResponseBigText.Read(ResponseInStr);
            if ResponseBigText.Length() > 0 then
                ResponseBigText.GetSubText(ResponseText, 1);
        end else begin
            ResponseTempBlob.CreateInStream(ResponseInStr);
            ResponseText := BuildBinaryEnvelope(Base64Convert.ToBase64(ResponseInStr), ResponseContentType);
            IsBinaryResponse := true;
        end;
    end;

    /// <summary>
    /// Sets the message type, subject and request payload for the next run.
    /// </summary>
    /// <param name="NewMessageType">The registered Bifrost message type to dispatch.</param>
    /// <param name="NewSubject">Subject of the message. Pass an empty text when not applicable.</param>
    /// <param name="NewRequestText">JSON request payload. Pass an empty text when no payload is required.</param>
    procedure SetParameters(NewMessageType: Enum "Message Type ori"; NewSubject: Text; NewRequestText: Text)
    begin
        Clear(OmitCommit);
        Clear(PlaybookCode);
        Clear(StepNo);
        MessageType := NewMessageType;
        SubjectText := CopyStr(NewSubject, 1, MaxStrLen(SubjectText));
        SourceText := SourceTok;
        RequestText := NewRequestText;
        Clear(ResponseText);
        Clear(ResponseContentType);
        IsBinaryResponse := false;
    end;

    /// <summary>Sets explicit commit control for the next run, after SetParameters. This does not create a multi-step transaction.</summary>
    /// <param name="NewOmitCommit">True requires a safe effect contract before binary-preserving dispatch.</param>
    /// <param name="NewPlaybookCode">The owning playbook for refusal diagnostics.</param>
    /// <param name="NewStepNo">The step number for refusal diagnostics.</param>
    procedure SetOmitCommit(NewOmitCommit: Boolean; NewPlaybookCode: Code[20]; NewStepNo: Integer)
    begin
        OmitCommit := NewOmitCommit;
        PlaybookCode := NewPlaybookCode;
        StepNo := NewStepNo;
    end;

    /// <summary>
    /// Returns the response payload produced by the last run.
    /// </summary>
    /// <returns>Response text, or a JSON envelope with base64 content for binary responses.</returns>
    procedure GetResponseText(): Text
    begin
        exit(ResponseText);
    end;

    /// <summary>
    /// Returns the MIME type of the response produced by the last run.
    /// </summary>
    /// <returns>The response content type.</returns>
    procedure GetResponseContentType(): Text[100]
    begin
        exit(ResponseContentType);
    end;

    /// <summary>
    /// Indicates whether the last response was binary and therefore base64-encoded.
    /// </summary>
    /// <returns>True when the response was binary.</returns>
    procedure GetIsBinaryResponse(): Boolean
    begin
        exit(IsBinaryResponse);
    end;

    local procedure IsPassThroughContentType(ContentType: Text[100]): Boolean
    begin
        if ContentType = '' then
            exit(true);
        if ContentType.StartsWith('text/') then
            exit(true);
        if ContentType in ['application/json', 'application/xml'] then
            exit(true);
        exit(false);
    end;

    /// <summary>Wraps a binary response without truncating its MIME type.</summary>
    /// <param name="Base64Value">Base64-encoded response content.</param>
    /// <param name="ContentType">The full Foundation response MIME type.</param>
    /// <returns>JSON containing contentType, encoded size and base64.</returns>
    internal procedure BuildBinaryEnvelope(Base64Value: Text; ContentType: Text[100]) ResultJson: Text
    var
        ResultObject: JsonObject;
    begin
        ResultObject.Add('contentType', ContentType);
        ResultObject.Add('size', StrLen(Base64Value));
        ResultObject.Add('base64', Base64Value);
        ResultObject.WriteTo(ResultJson);
    end;

    var
        MessageType: Enum "Message Type ori";
        SubjectText: Text[250];
        SourceText: Text[250];
        RequestText: Text;
        ResponseText: Text;
        ResponseContentType: Text[100];
        ResponseTime: Duration;
        IsBinaryResponse: Boolean;
        OmitCommit: Boolean;
        PlaybookCode: Code[20];
        StepNo: Integer;
        EmptyTaskId: Guid;
        EmptyMessageId: Guid;
        SourceTok: Label 'Bifrost Orchestrator Playbook', Locked = true;
}
