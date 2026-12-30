namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using System.Text;
using System.TestLibraries.Utilities;
using System.Utilities;

/// <summary>
/// Runs an Orchestrator message type through Foundation's dispatcher, the only path that marks a call as licensed
/// (Argument.SetLicensed is internal to Foundation). Calling the implementation directly is refused by AssertIsLicensed.
/// </summary>
codeunit 96457 "Orch Dispatch Helper ori"
{
    /// <summary>Dispatches the request held in the argument and writes the response back into it.</summary>
    /// <param name="MessageType">The registered message type to run.</param>
    /// <param name="TempArgument">Temporary argument carrying the request JSON; receives the response and content type.</param>
    procedure Execute(MessageType: Enum "Message Type ori"; var TempArgument: Record "Message Argument ori" temporary)
    var
        RequestJson: JsonObject;
        ExpectedCount: Integer;
    begin
        RequestJson := TempArgument.GetRequestJson();
        Dispatch(MessageType, RequestJson, TempArgument, 1033);
        // Foundation refuses an irreversible call until the caller repeats it with the announced expectedCount.
        // Callers do exactly that, so the helper repeats the request once with the count the refusal names.
        if not GetExpectedCountFromConfirmation(TempArgument, ExpectedCount) then
            exit;
        if RequestJson.Contains('expectedCount') then
            RequestJson.Replace('expectedCount', ExpectedCount)
        else
            RequestJson.Add('expectedCount', ExpectedCount);
        Dispatch(MessageType, RequestJson, TempArgument, 1033);
    end;

    /// <summary>Dispatches in the language of the session, for tests that check translated answers. No confirmation repeat.</summary>
    procedure ExecuteInSessionLanguage(MessageType: Enum "Message Type ori"; var TempArgument: Record "Message Argument ori" temporary)
    begin
        Dispatch(MessageType, TempArgument.GetRequestJson(), TempArgument, GlobalLanguage());
    end;

    local procedure GetExpectedCountFromConfirmation(var TempArgument: Record "Message Argument ori" temporary; var ExpectedCount: Integer): Boolean
    var
        ResponseJson: JsonObject;
        Token: JsonToken;
    begin
        // Binary and XML success responses are not JSON confirmation envelopes.
        if not (TempArgument."Content Type" in ['text/json', 'application/json']) then
            exit(false);
        ResponseJson := TempArgument.GetResponseJson();
        if not ResponseJson.Get('code', Token) then
            exit(false);
        if Token.AsValue().AsText() <> 'ConfirmationRequired' then
            exit(false);
        if not ResponseJson.Get('expected', Token) then
            exit(false);
        exit(Evaluate(ExpectedCount, Token.AsValue().AsText()));
    end;

    /// <summary>
    /// Checks the one coded refusal a handler raised: code, parameter, the raised error text and the next step (#579).
    /// </summary>
    procedure AssertRefusal(var TempArgument: Record "Message Argument ori" temporary; ExpectedCode: Text; ExpectedParameter: Text; ExpectedError: Text; NextStepPart: Text)
    var
        Assert: Codeunit "Library Assert";
        Errors: JsonArray;
        Entry: JsonToken;
    begin
        // The raised text is the error text, followed by the same text once per parameter.
        Assert.IsTrue(GetLastErrorText().StartsWith(ExpectedError), GetLastErrorText());
        Errors := TempArgument.GetCollectedErrorsJson();
        Assert.AreEqual(1, Errors.Count(), 'One collected error');
        Errors.Get(0, Entry);
        Assert.AreEqual(ExpectedCode, Entry.AsObject().GetText('code'), ExpectedError);
        Assert.AreEqual(ExpectedParameter, Entry.AsObject().GetText('parameter'), ExpectedError);
        Assert.IsTrue(Entry.AsObject().GetText('nextStep').Contains(NextStepPart), Entry.AsObject().GetText('nextStep'));
        Assert.AreNotEqual('', Entry.AsObject().GetText('expected'), ExpectedError);
    end;

    local procedure Dispatch(MessageType: Enum "Message Type ori"; RequestJson: JsonObject; var TempArgument: Record "Message Argument ori" temporary; LanguageId: Integer)
    var
        Dispatcher: Codeunit "Dispatcher ori";
        ResponseTempBlob: Codeunit "Temp Blob";
        RequestContent: BigText;
        ResponseBigText: BigText;
        ResponseText: Text;
        ResponseContentType: Text[100];
        ResponseTime: Duration;
        EmptyTaskId: Guid;
        MessageId: Guid;
        RequestText: Text;
        ResponseJson: JsonObject;
        ResponseInStr: InStream;
        ContentOutStr: OutStream;
    begin
        RequestJson.WriteTo(RequestText);
        RequestContent.AddText(RequestText);

        Dispatcher.EnqueueAndProcess(MessageType, "Message Version ori"::"1.0", TempArgument.Subject, '', 'text/json', RequestContent, EmptyTaskId, LanguageId, MessageId, ResponseTempBlob, ResponseContentType, ResponseTime);

        TempArgument."Content Type" := ResponseContentType;
        if IsTextContent(ResponseContentType) then begin
            ResponseTempBlob.CreateInStream(ResponseInStr, TextEncoding::UTF8);
            ResponseBigText.Read(ResponseInStr);
            if ResponseBigText.Length() > 0 then
                ResponseBigText.GetSubText(ResponseText, 1);
            if ResponseJson.ReadFrom(ResponseText) then
                TempArgument.SetResponseJson(ResponseJson)
            else
                TempArgument.SetResponseText(ResponseText);
            TempArgument."Content Type" := ResponseContentType;
        end else begin
            ResponseTempBlob.CreateInStream(ResponseInStr);
            TempArgument."Response Content".CreateOutStream(ContentOutStr);
            CopyStream(ContentOutStr, ResponseInStr);
        end;
        TempArgument.Modify();
    end;

    /// <summary>Dispatches the request once, without repeating it after a ConfirmationRequired answer (issue #257).</summary>
    /// <param name="MessageType">The registered message type to run.</param>
    /// <param name="TempArgument">Temporary argument carrying the request JSON; receives the response and content type.</param>
    procedure ExecuteOnce(MessageType: Enum "Message Type ori"; var TempArgument: Record "Message Argument ori" temporary)
    begin
        Dispatch(MessageType, TempArgument.GetRequestJson(), TempArgument, 1033);
    end;

    /// <summary>Dispatches the request once with the given Windows language id, so the message runs in that language (issue #395).</summary>
    /// <param name="MessageType">The registered message type to run.</param>
    /// <param name="TempArgument">Temporary argument carrying the request JSON; receives the response and content type.</param>
    /// <param name="LanguageId">Windows language id of the message, for example 1033 or 1039.</param>
    procedure ExecuteInLanguage(MessageType: Enum "Message Type ori"; var TempArgument: Record "Message Argument ori" temporary; LanguageId: Integer)
    begin
        Dispatch(MessageType, TempArgument.GetRequestJson(), TempArgument, LanguageId);
    end;

    /// <summary>Dispatches like Execute and raises the response error text when the dispatcher returns a failure.</summary>
    /// <param name="MessageType">The registered message type to run.</param>
    /// <param name="TempArgument">Temporary argument carrying the request JSON.</param>
    procedure ExecuteExpectingError(MessageType: Enum "Message Type ori"; var TempArgument: Record "Message Argument ori" temporary)
    var
        ResponseJson: JsonObject;
        Token: JsonToken;
    begin
        Execute(MessageType, TempArgument);
        ResponseJson := TempArgument.GetResponseJson();
        if ResponseJson.Get('status', Token) then
            if Token.AsValue().AsText() = 'Error' then begin
                ResponseJson.Get('error', Token);
                Error(Token.AsValue().AsText());
            end;
    end;

    local procedure IsTextContent(ContentType: Text): Boolean
    begin
        exit((ContentType = '') or ContentType.StartsWith('text/') or (ContentType in ['application/json', 'application/xml']));
    end;
}
