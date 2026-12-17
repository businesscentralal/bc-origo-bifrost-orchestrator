namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

/// <summary>
/// Single access point for every secret Bifrost Orchestrator keeps in the Bifröst Foundation secret
/// store (codeunit <c>Secret Store ori</c>). The application registers its secret codes on install
/// and on upgrade, the administrator enters the values once through the shared masked dialog, and
/// the application reads them back with <c>TryGet</c>. Values live in IsolatedStorage under the
/// Bifröst Foundation module and never reach a table, a log, an error message or telemetry.
/// The only secret code is <c>TELEGRAM-BOT-TOKEN</c> for the Telegram bot token, with scope Company.
/// </summary>
codeunit 10035606 "Secrets ori"
{
    Access = Internal;

    var
        SecretStore: Codeunit "Secret Store ori";
        BotTokenNotSetErr: Label 'The Telegram Bot Token has not been entered yet. Open Bifrost Orchestrator Setup and set it.', Comment = 'is-IS=Telegram-vélmennislykill hefur ekki verið skráður. Opnaðu uppsetningu Bifröst stjórnandans og skráðu hann.';
        TelegramBotTokenDescriptionLbl: Label 'Telegram bot token used to send Bifrost Orchestrator notifications.', Comment = 'is-IS=Telegram-vélmennislykill sem notaður er til að senda tilkynningar Bifröst stjórnandans.';
        TelegramBotTokenCodeTok: Label 'TELEGRAM-BOT-TOKEN', Locked = true;

    /// <summary>
    /// Returns the application id of Bifrost Orchestrator, the owner of every secret handled here.
    /// </summary>
    /// <returns>Guid. The current module id.</returns>
    procedure GetAppId(): Guid
    var
        AppInfo: ModuleInfo;
    begin
        NavApp.GetCurrentModuleInfo(AppInfo);
        exit(AppInfo.Id());
    end;

    /// <summary>
    /// Returns the secret code of the Telegram bot token.
    /// </summary>
    /// <returns>Code[50]. The constant <c>TELEGRAM-BOT-TOKEN</c>.</returns>
    procedure TelegramBotTokenCode(): Code[50]
    begin
        exit(CopyStr(TelegramBotTokenCodeTok, 1, 50));
    end;

    /// <summary>
    /// Registers every secret the application needs: the Telegram bot token. Idempotent, so install
    /// and upgrade can both call it.
    /// </summary>
    procedure RegisterAll()
    begin
        RegisterTelegramBotToken();
    end;

    /// <summary>
    /// Registers the Telegram bot token secret. Idempotent.
    /// </summary>
    procedure RegisterTelegramBotToken()
    begin
        SecretStore.Register(
            GetAppId(), TelegramBotTokenCode(),
            CopyStr(TelegramBotTokenDescriptionLbl, 1, 100), "Secret Scope ori"::Company);
    end;

    /// <summary>
    /// Reports whether a Telegram bot token has been entered.
    /// </summary>
    /// <returns>Boolean. True when a value is stored.</returns>
    procedure IsTelegramBotTokenSet(): Boolean
    begin
        exit(SecretStore.IsSet(GetAppId(), TelegramBotTokenCode()));
    end;

    /// <summary>
    /// Reads the Telegram bot token and stamps the registry row as used.
    /// </summary>
    /// <returns>SecretText. The stored bot token.</returns>
    [NonDebuggable]
    procedure GetTelegramBotToken() BotToken: SecretText
    begin
        if not SecretStore.TryGet(GetAppId(), TelegramBotTokenCode(), BotToken) then
            Error(BotTokenNotSetErr);
        SecretStore.MarkUsed(GetAppId(), TelegramBotTokenCode());
    end;

    /// <summary>
    /// Opens the shared masked dialog so the administrator can enter the Telegram bot token.
    /// </summary>
    /// <returns>Boolean. True when a value was stored.</returns>
    procedure SetTelegramBotTokenFromDialog(): Boolean
    begin
        RegisterTelegramBotToken();
        exit(SecretStore.SetFromDialog(GetAppId(), TelegramBotTokenCode()));
    end;

    /// <summary>
    /// Removes the stored Telegram bot token.
    /// </summary>
    procedure ClearTelegramBotToken()
    begin
        SecretStore.Clear(GetAppId(), TelegramBotTokenCode());
    end;

    /// <summary>
    /// Stores a value under one of this application's secret codes without a dialog. Foundation's
    /// secret store only accepts calls from the owning application, so the test application reaches
    /// the store through this procedure instead of calling it directly.
    /// </summary>
    /// <param name="SecretCode">The secret code, as composed by this codeunit.</param>
    /// <param name="Value">The value to store.</param>
    [NonDebuggable]
    procedure SetSecret(SecretCode: Code[50]; Value: SecretText)
    begin
        SecretStore.Set(GetAppId(), SecretCode, Value);
    end;

    /// <summary>
    /// Reads the value stored under one of this application's secret codes without stamping it as used.
    /// </summary>
    /// <param name="SecretCode">The secret code, as composed by this codeunit.</param>
    /// <param name="Value">Receives the stored value.</param>
    /// <returns>Boolean. True when a value is stored.</returns>
    [NonDebuggable]
    procedure TryGetSecret(SecretCode: Code[50]; var Value: SecretText): Boolean
    begin
        exit(SecretStore.TryGet(GetAppId(), SecretCode, Value));
    end;

    /// <summary>
    /// Removes the value stored under one of this application's secret codes. The registration is kept.
    /// </summary>
    /// <param name="SecretCode">The secret code, as composed by this codeunit.</param>
    procedure ClearSecret(SecretCode: Code[50])
    begin
        SecretStore.Clear(GetAppId(), SecretCode);
    end;

    /// <summary>
    /// Counts the secrets Bifrost Orchestrator has registered that still have no value.
    /// Used to warn the administrator when registered secret values still need to be entered.
    /// </summary>
    /// <returns>Integer. The number of registered secrets without a stored value.</returns>
    procedure CountMissingSecrets() MissingCount: Integer
    var
        AppSecret: Record "App Secret ori";
    begin
        AppSecret.SetLoadFields("Secret Code");
        AppSecret.SetRange("App Id", GetAppId());
        AppSecret.ReadIsolation := IsolationLevel::ReadCommitted;
        if not AppSecret.FindSet() then
            exit(0);
        repeat
            if not SecretStore.IsSet(GetAppId(), AppSecret."Secret Code") then
                MissingCount += 1;
        until AppSecret.Next() = 0;
    end;

}
