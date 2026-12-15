namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.Environment.Configuration;
using System.TestLibraries.Utilities;

/// <summary>
/// Covers the move of the Bifrost Orchestrator secrets into the Bifröst Foundation secret store:
/// the composed secret codes, the registration done by install and upgrade, the set / is-set /
/// clear round trip of the Telegram bot token, and the Bifröst Setup page extension.
/// </summary>
codeunit 96403 "Orchestr Secret Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit Assert;
        Secrets: Codeunit "Secrets ori";
        SecretValueTok: Label 'bift-secret-value', Locked = true;
        IsInitialized: Boolean;

    local procedure Initialize()
    begin
        Secrets.ClearTelegramBotToken();

        if IsInitialized then
            exit;
        IsInitialized := true;
    end;

    /// <summary>Checks Telegram discovery for FoundationFull_Enabled under real lowered permissions.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC04_FoundationFull_Enabled()
    begin
        // Story #65 AC04 | Time: independent of Today/WorkDate | Risk: Foundation role permissions.
        // [GIVEN/WHEN/THEN] Set disposable fixtures, lower permissions and exercise the discovery interface.
        AssertTelegramDiscovery(true, 'XCHAT', true, false, true);
    end;

    /// <summary>Checks Telegram discovery for NoUserSetupRead_Disabled under real lowered permissions.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC05_NoUserSetupRead_Disabled()
    begin
        // Story #65 AC05 | Time: independent of Today/WorkDate | Risk: Foundation role permissions.
        // [GIVEN/WHEN/THEN] Set disposable fixtures, lower permissions and exercise the discovery interface.
        AssertTelegramDiscovery(true, 'XCHAT', false, false, false);
    end;

    /// <summary>Checks Telegram discovery for UnsetToken_Disabled under real lowered permissions.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC06_UnsetToken_Disabled()
    begin
        // Story #65 AC06 | Time: independent of Today/WorkDate | Risk: Foundation role permissions.
        // [GIVEN/WHEN/THEN] Set disposable fixtures, lower permissions and exercise the discovery interface.
        AssertTelegramDiscovery(false, 'XCHAT', true, false, false);
    end;

    /// <summary>Checks Telegram discovery for EmptyChat_Disabled under real lowered permissions.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC06_EmptyChat_Disabled()
    begin
        // Story #65 AC06 | Time: independent of Today/WorkDate | Risk: Foundation role permissions.
        // [GIVEN/WHEN/THEN] Set disposable fixtures, lower permissions and exercise the discovery interface.
        AssertTelegramDiscovery(true, '', true, false, false);
    end;

    /// <summary>Checks the documented codeunit grant with only indirect Foundation read permission.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC01_IndirectRead_Enabled()
    begin
        // [SCENARIO] #65: indirect table read succeeds only through the documented codeunit grant.
        AssertTelegramDiscovery(true, 'XCHAT', false, true, true);
    end;

    local procedure AssertTelegramDiscovery(TokenSet: Boolean; ChatId: Text; GrantFoundationRead: Boolean; GrantIndirectRead: Boolean; ExpectedEnabled: Boolean)
    var
        UserSetup: Record "User Setup ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Discovery: Interface "Msg Interface ori";
        CanRead: Boolean;
        Enabled: Boolean;
        OriginalChatId: Text;
        HadUserSetup: Boolean;
    begin
        LowerPermissions.SetOutsideO365Scope();
        Initialize();
        HadUserSetup := UserSetup.Get(UserSecurityId());
        if HadUserSetup then
            OriginalChatId := UserSetup."Telegram Chat ID ori"
        else begin
            UserSetup.Init();
            UserSetup."User Security ID" := UserSecurityId();
            UserSetup.Insert();
        end;
        UserSetup."Telegram Chat ID ori" := CopyStr(ChatId, 1, MaxStrLen(UserSetup."Telegram Chat ID ori"));
        UserSetup.Modify();
        Secrets.RegisterAll();
        if TokenSet then
            StoreSecret(Secrets.TelegramBotTokenCode());

        LowerPermissions.SetO365Basic();
        LowerPermissions.AddPermissionSet('BIFROST Orchestr ori');
        if GrantFoundationRead then
            LowerPermissions.AddPermissionSet('BIFROST Full ori');
        if GrantIndirectRead then
            LowerPermissions.AddPermissionSet('BIFROST Read ori');
        CanRead := UserSetup.ReadPermission();
        Discovery := "Message Type ori"::"Orchestrator.Telegram.Message";
        Enabled := Discovery.IsEnabled();

        LowerPermissions.SetOutsideO365Scope();
        Secrets.ClearTelegramBotToken();
        UserSetup.Get(UserSecurityId());
        if HadUserSetup then begin
            UserSetup."Telegram Chat ID ori" := CopyStr(OriginalChatId, 1, MaxStrLen(UserSetup."Telegram Chat ID ori"));
            UserSetup.Modify();
        end else
            UserSetup.Delete();
        Assert.AreEqual(GrantFoundationRead, CanRead, 'The test must actually add/remove User Setup read permission.');
        Assert.AreEqual(ExpectedEnabled, Enabled, 'Discovery must respect caller permissions, token and chat ID without sending.');
    end;

    // ---------- secret codes ----------

    [Test]
    procedure SecretCodesFollowTheDocumentedPattern()
    begin
        // [SCENARIO] The secret codes are the published contract of the application

        Initialize();

        // [THEN] the only code is the Telegram bot token
        Assert.AreEqual('TELEGRAM-BOT-TOKEN', Secrets.TelegramBotTokenCode(), 'Unexpected Telegram bot token secret code');
    end;

    // ---------- registration ----------

    [Test]
    procedure RegisterAllRegistersTheTelegramBotToken()
    var
        AppSecret: Record "App Secret ori";
    begin
        // [SCENARIO] Install and upgrade register the Telegram bot token so the administrator sees it

        // [GIVEN] a company where the registration row does not exist
        Initialize();
        DeleteRegistration(Secrets.TelegramBotTokenCode());

        // [WHEN] the application registers its secrets
        Secrets.RegisterAll();

        // [THEN] the registry row exists with scope Company
        Assert.IsTrue(AppSecret.Get(Secrets.GetAppId(), Secrets.TelegramBotTokenCode()), 'The Telegram bot token must be registered');
        Assert.AreEqual("Secret Scope ori"::Company.AsInteger(), AppSecret.Scope.AsInteger(), 'The Telegram bot token must use scope Company');
        Assert.AreNotEqual('', AppSecret.Description, 'A registered secret must carry a description');
    end;

    [Test]
    procedure RegisterAllRegistersNoCredentialCode()
    var
        AppSecret: Record "App Secret ori";
    begin
        // [SCENARIO] #350: the Client Credentials feature is removed, so no CREDENTIAL-* secret is registered

        // [GIVEN] no credential registration in this company
        Initialize();
        AppSecret.SetRange("App Id", Secrets.GetAppId());
        AppSecret.SetFilter("Secret Code", 'CREDENTIAL-*');
        AppSecret.DeleteAll(false);

        // [WHEN] the application registers its secrets
        Secrets.RegisterAll();

        // [THEN] only the Telegram bot token is registered
        Assert.IsTrue(AppSecret.IsEmpty(), 'RegisterAll must register no CREDENTIAL-* code');
        AppSecret.SetRange("Secret Code");
        Assert.AreEqual(1, AppSecret.Count(), 'RegisterAll must register only the Telegram bot token');
    end;

    [Test]
    procedure RegisterAllIsIdempotent()
    var
        AppSecret: Record "App Secret ori";
        FirstCount: Integer;
    begin
        // [SCENARIO] Install, upgrade and every opening of the setup page call RegisterAll

        // [GIVEN] the secrets are registered once
        Initialize();
        Secrets.RegisterAll();
        AppSecret.SetRange("App Id", Secrets.GetAppId());
        FirstCount := AppSecret.Count();

        // [WHEN] the registration runs again
        Secrets.RegisterAll();

        // [THEN] no duplicate rows are created
        Assert.AreEqual(FirstCount, AppSecret.Count(), 'Registering the secrets twice must not create duplicate rows');
    end;

    // ---------- Telegram bot token round trip ----------

    [Test]
    procedure TelegramBotTokenSetIsSetAndClearRoundTrip()
    var
        Value: SecretText;
    begin
        // [SCENARIO] The administrator enters the bot token once and can remove it again

        // [GIVEN] a registered but empty Telegram bot token
        Initialize();
        Secrets.RegisterTelegramBotToken();
        Assert.IsFalse(Secrets.IsTelegramBotTokenSet(), 'A freshly registered secret must have no value');

        // [WHEN] a value is stored
        StoreSecret(Secrets.TelegramBotTokenCode());

        // [THEN] the secret reads back
        Assert.IsTrue(Secrets.IsTelegramBotTokenSet(), 'The bot token must be reported as set');
        Assert.IsTrue(Secrets.TryGetSecret(Secrets.TelegramBotTokenCode(), Value), 'The bot token must read back');
        Assert.IsFalse(Value.IsEmpty(), 'The bot token must not read back empty');

        // [WHEN] the value is cleared
        Secrets.ClearTelegramBotToken();

        // [THEN] nothing is stored any more, but the registration survives
        Assert.IsFalse(Secrets.IsTelegramBotTokenSet(), 'The bot token must be reported as not set after Clear');
        Assert.IsFalse(Secrets.TryGetSecret(Secrets.TelegramBotTokenCode(), Value), 'The bot token must not read back after Clear');
        Assert.IsTrue(Secrets.CountMissingSecrets() > 0, 'The cleared bot token must be counted as a missing secret');
    end;

    // ---------- client credentials round trip ----------

    // ---------- pages ----------

    [Test]
    procedure AppSetupPageReportsTheTelegramSecretStatus()
    var
        SetupPage: TestPage "Scheduler Setup ori";
    begin
        // [SCENARIO] The application setup page tells the administrator whether the value is entered

        // [GIVEN] a registered but empty Telegram bot token
        Initialize();
        Secrets.RegisterTelegramBotToken();

        // [WHEN] the application setup page is opened
        SetupPage.OpenEdit();

        // [THEN] the status field reports the missing value
        Assert.AreEqual('Not set', SetupPage.TelegramBotTokenStatusField.Value(), 'The setup page must report a missing bot token');
        SetupPage.Close();

        // [WHEN] a value is stored and the page is reopened
        StoreSecret(Secrets.TelegramBotTokenCode());
        SetupPage.OpenEdit();

        // [THEN] the status field reports the stored value
        Assert.AreEqual('Set', SetupPage.TelegramBotTokenStatusField.Value(), 'The setup page must report a stored bot token');
        SetupPage.Close();
    end;

    [Test]
    [HandlerFunctions('SendNotificationHandler,SchedulerSetupPageHandler,PlaybooksPageHandler,PlaybookInstancesPageHandler')]
    procedure BifrostPagesExposeOrchestratorNavigation()
    var
        BifrostSetup: TestPage "Setup ori";
        Overview: TestPage "Bifrost ori";
    begin
        // [SCENARIO] Bifrost Setup opens Bifrost Orchestrator Setup from Apps.
        // Bifröst opens the playbook list and the playbook execution log from Related. Client credentials stay
        // on the application setup page. The setup notifications live on Bifröst Setup, raised
        // by Foundation for every application in the registry.

        // [GIVEN] the Bifröst Setup page, and outbound HTTP disabled for this application so that
        // Foundation's HTTP notification is raised deterministically (the SendNotificationHandler
        // must run; whether HTTP is enabled on a shared container is otherwise environment state)
        Initialize();
        DisableHttpClientRequests(Secrets.GetAppId());

        // [WHEN] the page is opened
        BifrostSetup.OpenView();

        // [THEN] Navigate opens the playbook pages, and Apps still opens the application setup page
        Overview.OpenView();
        Assert.IsTrue(Overview.Playbooks.Enabled(), 'Bifrost Playbooks must be available on Bifröst');
        Assert.IsTrue(Overview.PlaybookInstances.Enabled(), 'The playbook execution log must be available on Bifröst');
        Assert.IsTrue(BifrostSetup.OrchestratorSetup.Enabled(), 'The Bifrost Orchestrator Setup action must be available on Bifrost Setup');
        Overview.Playbooks.Invoke();
        Overview.PlaybookInstances.Invoke();
        Overview.Close();
        BifrostSetup.OrchestratorSetup.Invoke();
        BifrostSetup.Close();
    end;

    // ---------- handlers ----------

    [SendNotificationHandler]
    procedure SendNotificationHandler(var TheNotification: Notification): Boolean
    begin
        exit(true);
    end;

    [PageHandler]
    procedure SchedulerSetupPageHandler(var SchedulerSetup: TestPage "Scheduler Setup ori")
    begin
        SchedulerSetup.Close();
    end;

    [PageHandler]
    procedure PlaybooksPageHandler(var Playbooks: TestPage "Playbooks ori")
    begin
        Playbooks.Close();
    end;

    [PageHandler]
    procedure PlaybookInstancesPageHandler(var PlaybookInstances: TestPage "Playbook Instances ori")
    begin
        PlaybookInstances.Close();
    end;

    // ---------- helpers ----------

    local procedure DisableHttpClientRequests(AppId: Guid)
    var
        NavAppSetting: Record "NAV App Setting";
    begin
        if not NavAppSetting.Get(AppId) then begin
            NavAppSetting.Init();
            NavAppSetting."App ID" := AppId;
            NavAppSetting.Insert();
        end;
        NavAppSetting."Allow HttpClient Requests" := false;
        NavAppSetting.Modify();
    end;

    local procedure DeleteRegistration(SecretCode: Code[50])
    var
        AppSecret: Record "App Secret ori";
    begin
        Secrets.ClearSecret(SecretCode);
        if AppSecret.Get(Secrets.GetAppId(), SecretCode) then
            AppSecret.Delete(true);
    end;

    local procedure StoreSecret(SecretCode: Code[50])
    var
        Value: SecretText;
        ValueText: Text;
    begin
        ValueText := SecretValueTok;
        Value := ValueText;
        Secrets.SetSecret(SecretCode, Value);
    end;
}
