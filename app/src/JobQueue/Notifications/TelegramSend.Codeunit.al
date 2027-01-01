namespace Origo.Bifrost.Orchestrator;

codeunit 10035586 "Telegram Send ori"
{
    Access = Internal;

    /// <summary>
    /// Posts one HTML-formatted message to the Telegram sendMessage endpoint. The bot token goes
    /// into the request URI through <c>SetSecretRequestUri</c>, so it never reaches the telemetry
    /// or the error text. A transport failure is not thrown: it is stored as the last response and
    /// reported as false, so a failing notification never brings down the job it reports on.
    /// </summary>
    /// <param name="BotToken">The bot token from the secret store; substituted into the API URL.</param>
    /// <param name="ChatId">The Telegram chat that receives the message.</param>
    /// <param name="MessageText">The message body. Sent with parse mode HTML.</param>
    /// <returns>Boolean. True when Telegram answered with a success status code.</returns>
    [NonDebuggable]
    procedure SendMessage(BotToken: SecretText; ChatId: Text; MessageText: Text): Boolean
    var
        HttpClient: HttpClient;
        HttpContent: HttpContent;
        HttpRequestMessage: HttpRequestMessage;
        HttpResponse: HttpResponseMessage;
        HttpHeaders: HttpHeaders;
        IsHandled: Boolean;
        HttpStatusCode: Integer;
        RequestJson: JsonObject;
        RequestText: Text;
        ResponseText: Text;
    begin
        RequestJson.Add('chat_id', ChatId);
        RequestJson.Add('text', MessageText);
        RequestJson.Add('parse_mode', 'HTML');
        RequestJson.WriteTo(RequestText);

        HttpContent.WriteFrom(RequestText);
        HttpContent.GetHeaders(HttpHeaders);
        HttpHeaders.Remove('Content-Type');
        HttpHeaders.Add('Content-Type', 'application/json');

        HttpRequestMessage.Method('POST');
        HttpRequestMessage.SetSecretRequestUri(SecretStrSubstNo(ApiUrlTok, BotToken));
        HttpRequestMessage.Content(HttpContent);

        OnBeforeSendRequest(HttpRequestMessage.Method(), RequestText, not BotToken.IsEmpty(), HttpStatusCode, ResponseText, IsHandled);
        if IsHandled then begin
            LastResponseText := ResponseText;
            exit(HttpStatusCode in [200 .. 299]);
        end;

        if not HttpClient.Send(HttpRequestMessage, HttpResponse) then begin
            LastResponseText := GetLastErrorText();
            exit(false);
        end;

        HttpResponse.Content.ReadAs(ResponseText);
        LastResponseText := ResponseText;
        exit(HttpResponse.IsSuccessStatusCode());
    end;

    /// <summary>
    /// Returns what the last <c>SendMessage</c> call left behind: the Telegram response body, or
    /// the error text when the request never got through. This is how the caller finds out why a
    /// send returned false.
    /// </summary>
    /// <returns>Text. The last response body or error text, empty before the first send.</returns>
    procedure GetLastResponse(): Text
    begin
        exit(LastResponseText);
    end;

    /// <summary>
    /// Raised just before the request is sent, so the test app can answer it instead of Telegram (#624).
    /// It never carries the bot token or the address, which contains the token.
    /// </summary>
    /// <param name="RequestMethod">The HTTP method of the request.</param>
    /// <param name="RequestBody">The JSON body of the request.</param>
    /// <param name="HasBotToken">True when the request has a bot token.</param>
    /// <param name="HttpStatusCode">The HTTP status of the answer, when handled.</param>
    /// <param name="ResponseBody">The body of the answer, when handled.</param>
    /// <param name="IsHandled">Set to true to answer the request; nothing is then sent.</param>
    [InternalEvent(false)]
    local procedure OnBeforeSendRequest(RequestMethod: Text; RequestBody: Text; HasBotToken: Boolean; var HttpStatusCode: Integer; var ResponseBody: Text; var IsHandled: Boolean)
    begin
    end;

    var
        ApiUrlTok: Label 'https://api.telegram.org/bot%1/sendMessage', Locked = true;
        LastResponseText: Text;
}
