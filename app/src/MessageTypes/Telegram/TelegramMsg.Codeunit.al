namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;
using System.Apps;
using System.Environment.Configuration;

codeunit 10035588 "Telegram Msg ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori"
{
    Access = Internal;
    // Documented User Setup read exception: #65, Gunnar decision 5956399513.
    Permissions = tabledata "User Setup ori" = R;

    /// <summary>Reports whether the caller can read their Telegram setup and has a configured destination.</summary>
    /// <returns>True when the bot token and caller chat ID are available.</returns>
    procedure IsEnabled(): Boolean
    var
        UserSetup: Record "User Setup ori";
        Secrets: Codeunit "Secrets ori";
    begin
        if not Secrets.IsTelegramBotTokenSet() then
            exit(false);
        if not UserSetup.ReadPermission() then
            exit(false);
        UserSetup.SetLoadFields("Telegram Chat ID ori");
        if not UserSetup.Get(UserSecurityId()) then
            exit(false);
        exit(UserSetup."Telegram Chat ID ori" <> '');
    end;

    procedure GetFilterTableNo(): Integer
    begin
        exit(0);
    end;

    procedure GetDescription(): Text[250]
    var
        DescriptionLbl: Label 'Send a Telegram message to the current user.', Comment = 'is-IS=Senda Telegram-skilaboð á núverandi notanda.';
    begin
        exit(DescriptionLbl);
    end;

    procedure GetKeywords(): Text
    var
        KeywordsLbl: Label 'send Telegram, Telegram message, notify user, chat message, bot notification', Comment = 'is-IS=senda Telegram, Telegram-skilaboð, tilkynna notanda, spjallskilaboð, tilkynning frá Telegram-botni';
    begin
        exit(KeywordsLbl);
    end;

    procedure GetSelectionDescription(): Text
    var
        SelectionLbl: Label 'Send a Telegram message to the current user. Writes. Use Orchestrator.Email.Send for email delivery.', Comment = 'is-IS=Sendu Telegram-skilaboð til núverandi notanda. Skrifar. Notaðu Orchestrator.Email.Send fyrir tölvupóstsendingu.';
    begin
        exit(SelectionLbl);
    end;

    procedure GetEnvelope(var Envelope: JsonObject): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
    begin
        Envelope := Parts.NoSubjectEnvelope(true, 'text/json');
        exit(true);
    end;

    procedure GetTarget(var Target: JsonArray): Boolean
    begin
        exit(false);
    end;

    procedure GetParameters(var Parameters: JsonArray): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        CountParts: Codeunit "Orch B1 Contract Parts ori";
    begin
        Parameters.Add(ContractMgt.Parameter('message', 'string', true, 'Text sent to the current user''s Telegram chat, with parse mode HTML: Telegram''s HTML tags format it. There is no chat ID parameter.'));
        Parameters.Add(CountParts.IgnoredExpectedCountParameter());
        exit(true);
    end;

    procedure GetResponse(var Response: JsonObject): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
        Fields: JsonArray;
    begin
        Parts.AddResponseField(Fields, 'status', 'string', 'Success.');
        Parts.AddResponseField(Fields, 'chatId', 'string', 'Telegram Chat ID of the calling user that the message went to.');
        Response := Parts.Response(Fields, 'text/json');
        exit(true);
    end;

    procedure GetErrors(var Errors: JsonArray): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
    begin
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::PreconditionFailed, 'HTTP client requests are not enabled for this extension. Enable Allow HttpClient Requests in Extension Settings before sending Telegram messages.', 'Allow HttpClient Requests is off for Bifrost Orchestrator.', 'Enable it in Extension Settings (page 2500).');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::PreconditionFailed, 'Telegram Bot Token is not configured in Orchestrator Setup.', 'No bot token is stored.', 'Set the Telegram Bot Token in the Orchestrator setup.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::PreconditionFailed, 'No Telegram Chat ID configured for the current user. Set it in Bifrost User Setup.', 'The calling user has no Bifrost User Setup record or its Telegram Chat ID is empty.', 'Set the Telegram Chat ID in Bifrost User Setup.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::MissingParameter, '"message" is required in the request data.', 'data.message is missing or empty.', 'Send the text in data.message.');
        Parts.AddContractError(Errors, 'Failed to send Telegram message to Chat ID <chatId>. Response: <Telegram response>', 'Telegram rejected the request.', 'Read the Telegram response and correct the message or the configuration.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::InvalidParameterFormat, '"message" must be a text value, not an object or an array.', 'data.message is an object or array.', 'Send the text of the message in data.message.');
        Parts.AddReadDeniedError(Errors, Database::"User Setup ori", 'User Setup ori', 'Ask an administrator to assign the permission set BIFROST Read ori.');
        exit(true);
    end;

    procedure GetEffect(var Effect: JsonObject): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
    begin
        Effect := Parts.CommittingEffect('Sends a message to the current user through Telegram.', false);
        exit(true);
    end;

    procedure GetMetering(var Metering: JsonObject): Boolean
    begin
        exit(false);
    end;

    procedure GetRelated(var Related: JsonArray): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
    begin
        Parts.Related(Related, 'Orchestrator.Email.Send', 'Use this when the notification should be delivered by email.');
        exit(true);
    end;

    procedure GetWorkflow(var Workflow: JsonObject): Boolean
    begin
        exit(false);
    end;

    procedure GetExamples(var Examples: JsonArray): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
    begin
        Parts.Example(Examples, 'Send Telegram message', '{"type":"Orchestrator.Telegram.Message","data":{"message":"Job completed."}}', '{"status":"Success","chatId":"<chatId>"}');
        exit(true);
    end;

    procedure GetOverview(var Overview: Text): Boolean
    begin
        Overview := 'Sends a text message to the calling user''s own Telegram chat through the configured Bifröst bot. The chat ID always comes from the caller''s Bifrost User Setup, so it cannot message another user. Writes: a sent message cannot be recalled.';
        exit(true);
    end;

    procedure GetNotes(var Notes: Text): Boolean
    var
        RetryNotesLbl: Label 'A retry sends again. If you get no answer, look in the Telegram chat before sending again. If an error shows a connection failure instead of an answer from Telegram, the message may still have been delivered, so look in the chat first.', Locked = true;
    begin
        Notes := 'Sending needs three things: Allow HttpClient Requests for the extension (Extension Settings, page 2500), the Telegram Bot Token in the Orchestrator setup, and a Telegram Chat ID on the calling user''s Bifrost User Setup. The chat ID always comes from the caller''s setup.' +
            ' The type is listed for a user only when the bot token is set and that user has a Telegram Chat ID. Allow HttpClient Requests is not part of that check; it is checked when the message is sent.' +
            ' ' + RetryNotesLbl;
        exit(true);
    end;

    procedure GetMessageDirection(): Enum "Msg Direction ori"
    begin
        exit("Msg Direction ori"::Inbound);
    end;

    procedure ExecuteBifrostTask(var Argument: Record "Message Argument ori")
    var
        UserSetup: Record "User Setup ori";
        Secrets: Codeunit "Secrets ori";
        TelegramSend: Codeunit "Telegram Send ori";
        Parts: Codeunit "Orch B1 Contract Parts ori";
        RequestJson: JsonObject;
        ResponseJson: JsonObject;
        ChatId: Text;
        MessageText: Text;
        JsonToken: JsonToken;
    begin
        Argument.AssertVersion1();
        Argument.AssertIsLicensed();
        // The request is checked first, so a missing message is reported as MissingParameter whatever the setup.
        RequestJson := Argument.GetRequestJson();

        if not RequestJson.Get('message', JsonToken) then
            RaiseParameterError(Argument, "Bifrost Error Code ori"::MissingParameter, MissingMessageErr, 'message', '', MessageExpectedTok, MissingMessageNextStepTok);
        if not JsonToken.IsValue() then
            RaiseParameterError(Argument, "Bifrost Error Code ori"::InvalidParameterFormat, MessageNotTextErr, 'message', '', MessageExpectedTok, MissingMessageNextStepTok);
        MessageText := JsonToken.AsValue().AsText();
        if MessageText = '' then
            RaiseParameterError(Argument, "Bifrost Error Code ori"::MissingParameter, MissingMessageErr, 'message', '', MessageExpectedTok, MissingMessageNextStepTok);

        VerifyHttpClientEnabled(Argument);
        if not Secrets.IsTelegramBotTokenSet() then
            RaiseParameterError(Argument, "Bifrost Error Code ori"::PreconditionFailed, BotTokenNotConfiguredErr, '', '', '', BotTokenNextStepLbl);

        if not UserSetup.ReadPermission() then begin
            Parts.RespondReadDenied(Argument, Database::"User Setup ori", Parts.PermissionSetNextStep('BIFROST Read ori'));
            exit;
        end;
        UserSetup.SetLoadFields("Telegram Chat ID ori");
        if not UserSetup.Get(UserSecurityId()) then
            RaiseParameterError(Argument, "Bifrost Error Code ori"::PreconditionFailed, NoChatIdErr, '', '', '', ChatIdNextStepLbl);
        ChatId := UserSetup."Telegram Chat ID ori";
        if ChatId = '' then
            RaiseParameterError(Argument, "Bifrost Error Code ori"::PreconditionFailed, NoChatIdErr, '', '', '', ChatIdNextStepLbl);

        if not TelegramSend.SendMessage(Secrets.GetTelegramBotToken(), ChatId, MessageText) then
            Error(SendFailedErr, ChatId, TelegramSend.GetLastResponse());

        ResponseJson.Add('status', 'Success');
        ResponseJson.Add('chatId', ChatId);
        Argument.SetResponseJson(ResponseJson);
    end;

    var
        HttpClientNextStepLbl: Label 'Ask an administrator to turn on Allow HttpClient Requests for Bifrost Orchestrator in Extension Settings. Then send the same call again.', Comment = 'is-IS=Biddu stjórnanda um að kveikja á Leyfa HttpClient-beiðnir fyrir Bifröst stjórnanda í Stillingum viðbótar. Sendu síðan sömu beiðni aftur.';
        BotTokenNextStepLbl: Label 'Ask an administrator to open Bifrost Orchestrator Setup and choose Set Telegram Bot Token. Then send the same call again.', Comment = 'is-IS=Biddu stjórnanda um að opna Uppsetningu Bifröst stjórnanda og velja Skrá Telegram-vélmennislykil. Sendu síðan sömu beiðni aftur.';
        ChatIdNextStepLbl: Label 'Enter the Telegram Chat ID of the calling user in Bifrost User Setup, or ask a Bifrost administrator to do it. Then send the same call again.', Comment = 'is-IS=Skráðu Telegram-spjallauðkenni notandans sem sendir beiðnina í Uppsetningu notanda Bifröst eða biddu kerfisstjóra Bifröst um að gera það. Sendu síðan sömu beiðni aftur.';
        BotTokenNotConfiguredErr: Label 'Telegram Bot Token is not configured in Orchestrator Setup.', Comment = 'is-IS=Telegram-vélmennislykill er ekki stilltur í uppsetningu vinnsluraðara.';
        HttpClientNotEnabledErr: Label 'HTTP client requests are not enabled for this extension. Enable Allow HttpClient Requests in Extension Settings before sending Telegram messages.', Comment = 'is-IS=HTTP-biðlarabeiðnir eru ekki virkar fyrir þessa viðbót. Virkjaðu Leyfa HttpClient-beiðnir í stillingum viðbótar áður en Telegram-skilaboð eru send.';
        MissingMessageErr: Label '"message" is required in the request data.', Comment = 'is-IS="message" er nauðsynlegt í beiðnigögnum.';
        MessageExpectedTok: Label 'the message text as a JSON string', Comment = 'is-IS=texti skilaboðanna sem JSON-strengur';
        MissingMessageNextStepTok: Label 'Send the text of the message in data.message.', Comment = 'is-IS=Sendu texta skilaboðanna í data.message.';
        MessageNotTextErr: Label '"message" must be a text value, not an object or an array.', Comment = 'is-IS="message" verður að vera textagildi, ekki hlutur eða fylki.';
        NoChatIdErr: Label 'No Telegram Chat ID configured for the current user. Set it in Bifrost User Setup.', Comment = 'is-IS=Ekkert Telegram-spjallauðkenni stillt fyrir núverandi notanda. Stilltu það í uppsetningu Bifröst notanda.';
        SendFailedErr: Label 'Failed to send Telegram message to Chat ID %1. Response: %2', Comment = '%1 = chat id, %2 = API response, is-IS=Ekki tókst að senda Telegram-skilaboð á spjallauðkenni %1. Svar: %2';

    /// <summary>
    /// Raises one structured refusal with its code and next step. Parameter details are empty for setup failures.
    /// </summary>
    local procedure RaiseParameterError(var Argument: Record "Message Argument ori"; ErrorCode: Enum "Bifrost Error Code ori"; Message: Text; Parameter: Text; Received: Text; Expected: Text; NextStep: Text)
    begin
        Argument.AddError(ErrorCode, Message, Parameter, Received, Expected, NextStep);
        Argument.RaiseCollectedErrors(ErrorCode, Message);
    end;

    local procedure VerifyHttpClientEnabled(var Argument: Record "Message Argument ori")
    var
        NavAppSetting: Record "NAV App Setting";
        AppInfo: ModuleInfo;
    begin
        NavApp.GetCurrentModuleInfo(AppInfo);
        if not NavAppSetting.Get(AppInfo.Id()) or not NavAppSetting."Allow HttpClient Requests" then
            RaiseParameterError(Argument, "Bifrost Error Code ori"::PreconditionFailed, HttpClientNotEnabledErr, '', '', '', HttpClientNextStepLbl);
    end;
}
