namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.Environment.Configuration;
using System.Threading;
using System.Upgrade;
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
        FirstCodeTok: Label 'BIFT350-A', Locked = true;
        SecondCodeTok: Label 'BIFT350-B', Locked = true;
        ThirdCodeTok: Label 'BIFT350-C', Locked = true;
        FourthCodeTok: Label 'BIFT350-D', Locked = true;
        OrphanSecretCodeTok: Label 'CREDENTIAL-BIFT350-ORPHAN-CLIENT-ID', Locked = true;
        FirstIdCodeTok: Label 'CREDENTIAL-BIFT350-A-CLIENT-ID', Locked = true;
        FirstSecretCodeTok: Label 'CREDENTIAL-BIFT350-A-CLIENT-SECRET', Locked = true;
        SecondIdCodeTok: Label 'CREDENTIAL-BIFT350-B-CLIENT-ID', Locked = true;
        SecondSecretCodeTok: Label 'CREDENTIAL-BIFT350-B-CLIENT-SECRET', Locked = true;
        FakeValueTok: Label 'bift350-fake-value', Locked = true;
        ConfiguredUserTok: Label 'BIFT350USER', Locked = true;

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
        ExpectedNotSet: Text;
        ExpectedSet: Text;
    begin
        // [SCENARIO] The application setup page tells the administrator whether the value is entered
        if GlobalLanguage() = 1039 then begin
            ExpectedNotSet := 'Ekki skráð';
            ExpectedSet := 'Skráð';
        end else begin
            ExpectedNotSet := 'Not set';
            ExpectedSet := 'Set';
        end;

        // [GIVEN] a registered but empty Telegram bot token
        Initialize();
        Secrets.RegisterTelegramBotToken();

        // [WHEN] the application setup page is opened
        SetupPage.OpenEdit();

        // [THEN] the status field reports the missing value
        Assert.AreEqual(ExpectedNotSet, SetupPage.TelegramBotTokenStatusField.Value(), 'The setup page must report a missing bot token in the session language');
        SetupPage.Close();

        // [WHEN] a value is stored and the page is reopened
        StoreSecret(Secrets.TelegramBotTokenCode());
        SetupPage.OpenEdit();

        // [THEN] the status field reports the stored value
        Assert.AreEqual(ExpectedSet, SetupPage.TelegramBotTokenStatusField.Value(), 'The setup page must report a stored bot token in the session language');
        SetupPage.Close();
        Secrets.ClearTelegramBotToken();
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
        Assert.IsTrue(Overview.PlaybookExecutionLog.Enabled(), 'The playbook execution log must be available on Bifröst');
        Assert.IsTrue(BifrostSetup.OrchestratorSetup.Enabled(), 'The Bifrost Orchestrator Setup action must be available on Bifrost Setup');
        Overview.Playbooks.Invoke();
        Overview.PlaybookExecutionLog.Invoke();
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

    local procedure BlockOutboundHttp()
    begin
        // The in-process scheduler must not send any request: with HttpClient requests disabled for this
        // application a request attempt raises an error and fails the scenario (Cloud-compatible).
        DisableHttpClientRequests(Secrets.GetAppId());
    end;

    [Test]
    procedure UpgradeRemovesStoredSecretsFieldAndRows()
    var
        AppSecret: Record "App Secret ori";
        EntryA: Record "Scheduled Entry ori";
        EntryB: Record "Scheduled Entry ori";
#pragma warning disable AL0432
        ClientCredentials: Record "Client Credentials ori";
#pragma warning restore AL0432
        AppUpgrade: Codeunit "App Upgrade ori";
        RowCountAfterFirstRun: Integer;
    begin
        // [SCENARIO] Row cleanup removes referenced secrets; the independent orphan step removes unreferenced secrets.

        // [GIVEN] two credential rows with set fake secrets, an orphan registration, a Telegram token, two entries with field 280 set
        CleanUpClientCred();
        SeedCredential(FirstCodeTok, FirstIdCodeTok, FirstSecretCodeTok);
        SeedCredential(SecondCodeTok, SecondIdCodeTok, SecondSecretCodeTok);
        RegisterAndStoreClientCred(OrphanSecretCodeTok);
        Secrets.RegisterTelegramBotToken();
        StoreFakeClientCred(Secrets.TelegramBotTokenCode());
        CreateClientCredEntry(EntryA, FirstCodeTok);
        CreateClientCredEntry(EntryB, SecondCodeTok);

        // [WHEN] the upgrade step runs
        AppUpgrade.ClearClientCredentials();
        Assert.IsTrue(IsClientCredSecretSet(OrphanSecretCodeTok), 'Row cleanup leaves the orphan for the separate step');
        AppUpgrade.RemoveOrphanClientCredentials(Secrets.GetAppId(), NewOrphanUpgradeTag());

        // [THEN] no CREDENTIAL-* registry row is left for this app and no code is set
        AppSecret.SetRange("App Id", Secrets.GetAppId());
        AppSecret.SetFilter("Secret Code", 'CREDENTIAL-*');
        Assert.IsTrue(AppSecret.IsEmpty(), 'No CREDENTIAL-* registration may remain');
        Assert.IsFalse(IsClientCredSecretSet(FirstIdCodeTok), 'First client id must be cleared');
        Assert.IsFalse(IsClientCredSecretSet(FirstSecretCodeTok), 'First client secret must be cleared');
        Assert.IsFalse(IsClientCredSecretSet(SecondIdCodeTok), 'Second client id must be cleared');
        Assert.IsFalse(IsClientCredSecretSet(SecondSecretCodeTok), 'Second client secret must be cleared');
        Assert.IsFalse(IsClientCredSecretSet(OrphanSecretCodeTok), 'The orphan secret must be cleared');

        // [THEN] the Telegram bot token is untouched
        Assert.IsTrue(Secrets.IsTelegramBotTokenSet(), 'The Telegram bot token must stay set');

        // [THEN] field 280 is blank on both entries and the table is empty
        EntryA.Get(EntryA.ID);
        EntryB.Get(EntryB.ID);
#pragma warning disable AL0432
        Assert.AreEqual('', EntryA."Client Credentials Code", 'Field 280 must be blank on entry A');
        Assert.AreEqual('', EntryB."Client Credentials Code", 'Field 280 must be blank on entry B');
        Assert.IsTrue(ClientCredentials.IsEmpty(), 'The Client Credentials table must be empty');
#pragma warning restore AL0432

        // [WHEN] a second run happens
        AppSecret.SetRange("Secret Code");
        RowCountAfterFirstRun := AppSecret.Count();
        AppUpgrade.ClearClientCredentials();

        // [THEN] nothing changes
        Assert.AreEqual(RowCountAfterFirstRun, AppSecret.Count(), 'A second run must change nothing');
        Assert.IsTrue(Secrets.IsTelegramBotTokenSet(), 'The Telegram bot token must still be set after the second run');
        CleanUpClientCred();
    end;

    /// <summary>AC1/AC3/AC4: a restricted upgrade removes only this app's credential orphans after the old tag.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_481_AC01_AC03_AC04_RestrictedUpgrade()
    var
        AppSecret: Record "App Secret ori";
        AppUpgrade: Codeunit "App Upgrade ori";
        UpgradeTag: Codeunit "Upgrade Tag";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        OtherAppId: Guid;
        TagCode: Code[250];
        EmptySecretCode: Code[50];
        OtherSecretCode: Code[50];
    begin
        // Story #481 AC1/AC3/AC4 | Time: independent | Risk: permission boundary; upgrade has no UI entry point.
        // [GIVEN] The old cleanup is complete, with new orphan registrations and unrelated secrets.
        LowerPermissions.SetOutsideO365Scope();
        CleanUpClientCred();
        AppUpgrade.RemoveClientCredentials();
        RegisterAndStoreClientCred(OrphanSecretCodeTok);
        EmptySecretCode := PadStr('CREDENTIAL-BIFT350-BOUNDARY-', 50, 'X');
        RegisterAndStoreClientCred(EmptySecretCode);
        Secrets.ClearSecret(EmptySecretCode);
        OtherSecretCode := 'CREDENTIALX-BIFT481-KEEP';
        RegisterAndStoreClientCred(OtherSecretCode);
        Secrets.RegisterTelegramBotToken();
        StoreFakeClientCred(Secrets.TelegramBotTokenCode());
        OtherAppId := CreateGuid();
        SeedOtherAppRegistration(OtherAppId);
        TagCode := NewOrphanUpgradeTag();

        // [WHEN] The step runs with Orchestrator permission but no Foundation registry read.
        LowerOrphanUpgradePermissions(LowerPermissions);
        Assert.IsFalse(AppSecret.ReadPermission(), 'The upgrade caller must not have registry read');
        AppUpgrade.RemoveClientCredentials();
        AppUpgrade.RemoveOrphanClientCredentials(Secrets.GetAppId(), TagCode);

        // [THEN] Both set and unset orphans are unregistered; every unrelated secret remains.
        LowerPermissions.SetOutsideO365Scope();
        Assert.IsTrue(UpgradeTag.HasUpgradeTag(TagCode), 'Successful orphan removal must set its own tag');
        Assert.IsFalse(AppSecret.Get(Secrets.GetAppId(), OrphanSecretCodeTok), 'The orphan registration must be removed');
        Assert.IsFalse(IsClientCredSecretSet(OrphanSecretCodeTok), 'The orphan value must be removed');
        Assert.IsFalse(AppSecret.Get(Secrets.GetAppId(), EmptySecretCode), 'An unset maximum-length registration must be removed');
        Assert.IsTrue(AppSecret.Get(OtherAppId, OrphanSecretCodeTok), 'The same code of another app must remain');
        Assert.IsTrue(IsClientCredSecretSet(OtherSecretCode), 'A similar non-credential prefix must remain set');
        Assert.IsTrue(Secrets.IsTelegramBotTokenSet(), 'The Telegram token must remain set');

        AppSecret.Get(OtherAppId, OrphanSecretCodeTok);
        AppSecret.Delete(false);
        Secrets.ClearSecret(OtherSecretCode);
        AppSecret.Get(Secrets.GetAppId(), OtherSecretCode);
        AppSecret.Delete(false);
        Secrets.ClearTelegramBotToken();
        CleanUpClientCred();
    end;

    /// <summary>AC2: a null app id refuses listing, leaves the tag open, and allows a later retry.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_481_AC02_EmptyAppRetry()
    var
        EmptyAppId: Guid;
    begin
        // Story #481 AC2 | Time: independent | Risk: refused read must not complete the step.
        AssertOrphanListingFailureAndRetry(EmptyAppId);
    end;

    /// <summary>AC2/AC4: an unrelated app id refuses listing and its registrations remain untouched.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_481_AC02_AC04_OtherAppRetry()
    begin
        // Story #481 AC2/AC4 | Time: independent | Risk: Foundation caller ownership.
        AssertOrphanListingFailureAndRetry(CreateGuid());
    end;

    /// <summary>AC1: an empty listing completes the step without changing the Telegram token.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_481_AC01_EmptyListing()
    var
        AppSecret: Record "App Secret ori";
        AppUpgrade: Codeunit "App Upgrade ori";
        UpgradeTag: Codeunit "Upgrade Tag";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        TagCode: Code[250];
    begin
        // Story #481 AC1 | Time: independent | Risk: empty list still completes the upgrade.
        // [GIVEN] There are no credential registrations after an initial cleanup.
        LowerPermissions.SetOutsideO365Scope();
        AppUpgrade.RemoveOrphanClientCredentials(Secrets.GetAppId(), NewOrphanUpgradeTag());
        Secrets.RegisterTelegramBotToken();
        StoreFakeClientCred(Secrets.TelegramBotTokenCode());
        TagCode := PadStr(NewOrphanUpgradeTag(), MaxStrLen(TagCode), 'X');
        // [WHEN] A different, maximum-length tag runs against the empty credential list.
        LowerOrphanUpgradePermissions(LowerPermissions);
        Assert.IsFalse(AppSecret.ReadPermission(), 'The upgrade caller must not have registry read');
        AppUpgrade.RemoveOrphanClientCredentials(Secrets.GetAppId(), TagCode);
        // [THEN] The empty step is done and the unrelated token stays set.
        LowerPermissions.SetOutsideO365Scope();
        Assert.IsTrue(UpgradeTag.HasUpgradeTag(TagCode), 'An empty listing must complete the step');
        Assert.IsTrue(Secrets.IsTelegramBotTokenSet(), 'The Telegram token must remain set');
        Secrets.ClearTelegramBotToken();
    end;

    /// <summary>AC3: an already completed synthetic tag prevents the step from running again.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_481_AC03_CompletedTag()
    var
        AppSecret: Record "App Secret ori";
        AppUpgrade: Codeunit "App Upgrade ori";
        UpgradeTag: Codeunit "Upgrade Tag";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        TagCode: Code[250];
    begin
        // Story #481 AC3 | Time: independent | Risk: tag idempotence.
        // [GIVEN] A completed tag and a subsequently registered synthetic orphan.
        LowerPermissions.SetOutsideO365Scope();
        CleanUpClientCred();
        TagCode := NewOrphanUpgradeTag();
        UpgradeTag.SetUpgradeTag(TagCode);
        RegisterAndStoreClientCred(OrphanSecretCodeTok);
        // [WHEN] The step is called again.
        LowerOrphanUpgradePermissions(LowerPermissions);
        Assert.IsFalse(AppSecret.ReadPermission(), 'The upgrade caller must not have registry read');
        AppUpgrade.RemoveOrphanClientCredentials(Secrets.GetAppId(), TagCode);
        // [THEN] The completed step does not touch the new registration.
        LowerPermissions.SetOutsideO365Scope();
        Assert.IsTrue(AppSecret.Get(Secrets.GetAppId(), OrphanSecretCodeTok), 'A completed step must not run again');
        Assert.IsTrue(IsClientCredSecretSet(OrphanSecretCodeTok), 'A completed step must leave the new value set');
        CleanUpClientCred();
    end;

    local procedure AssertOrphanListingFailureAndRetry(RefusedAppId: Guid)
    var
        AppSecret: Record "App Secret ori";
        AppUpgrade: Codeunit "App Upgrade ori";
        UpgradeTag: Codeunit "Upgrade Tag";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        TagCode: Code[250];
    begin
        // [GIVEN] A known orphan and a fresh tag; the invalid app id forces Foundation's read-only listing to fail.
        LowerPermissions.SetOutsideO365Scope();
        CleanUpClientCred();
        RegisterAndStoreClientCred(OrphanSecretCodeTok);
        if not IsNullGuid(RefusedAppId) then
            SeedOtherAppRegistration(RefusedAppId);
        TagCode := NewOrphanUpgradeTag();
        // [WHEN] Listing refuses under restricted permissions, no exception escapes the step.
        LowerOrphanUpgradePermissions(LowerPermissions);
        Assert.IsFalse(AppSecret.ReadPermission(), 'The upgrade caller must not have registry read');
        AppUpgrade.RemoveOrphanClientCredentials(RefusedAppId, TagCode);
        // [THEN] The step stays pending and the orphan is still set.
        LowerPermissions.SetOutsideO365Scope();
        Assert.IsFalse(UpgradeTag.HasUpgradeTag(TagCode), 'A refused listing must not complete the step');
        Assert.IsTrue(IsClientCredSecretSet(OrphanSecretCodeTok), 'A refused listing must leave the orphan set');
        if not IsNullGuid(RefusedAppId) then
            Assert.IsTrue(AppSecret.Get(RefusedAppId, OrphanSecretCodeTok), 'The other app registration must remain');
        // [WHEN] A later upgrade retries the same tag with the correct app id.
        LowerOrphanUpgradePermissions(LowerPermissions);
        AppUpgrade.RemoveOrphanClientCredentials(Secrets.GetAppId(), TagCode);
        // [THEN] The retry removes the orphan and completes the same tag.
        LowerPermissions.SetOutsideO365Scope();
        Assert.IsTrue(UpgradeTag.HasUpgradeTag(TagCode), 'A successful retry must complete the pending step');
        Assert.IsFalse(AppSecret.Get(Secrets.GetAppId(), OrphanSecretCodeTok), 'The retry must remove the registration');
        Assert.IsFalse(IsClientCredSecretSet(OrphanSecretCodeTok), 'The retry must remove the value');
        if not IsNullGuid(RefusedAppId) then begin
            AppSecret.Get(RefusedAppId, OrphanSecretCodeTok);
            AppSecret.Delete(false);
        end;
        CleanUpClientCred();
    end;

    local procedure LowerOrphanUpgradePermissions(var LowerPermissions: Codeunit "Library - Lower Permissions")
    begin
        LowerPermissions.SetO365Basic();
        LowerPermissions.AddPermissionSet('BIFROST Orchestr ori');
    end;

    local procedure NewOrphanUpgradeTag(): Code[250]
    begin
        exit(CopyStr('BIFT-481-' + Format(CreateGuid(), 0, 4), 1, 250));
    end;

    local procedure SeedOtherAppRegistration(AppId: Guid)
    var
        AppSecret: Record "App Secret ori";
    begin
        AppSecret.Init();
        AppSecret."App Id" := AppId;
        AppSecret."Secret Code" := OrphanSecretCodeTok;
        AppSecret.Description := 'BIFT481 other app registration';
        AppSecret.Scope := "Secret Scope ori"::Company;
        AppSecret.Insert(false);
    end;

    [Test]
    procedure UpgradeClearsCredentialsWithoutRegisteredSecrets()
    var
        AppSecret: Record "App Secret ori";
        Entry: Record "Scheduled Entry ori";
#pragma warning disable AL0432
        ClientCredentials: Record "Client Credentials ori";
#pragma warning restore AL0432
        AppUpgrade: Codeunit "App Upgrade ori";
        RegistrationsBefore: Integer;
    begin
        // [SCENARIO] main CI fix: the secret codes come from the app's own rows, and a credential whose secrets were never
        // registered (or were already removed) does not stop the upgrade step

        // [GIVEN] a credential row and an entry pointing at a code that has no registered secret, and a Telegram token
        CleanUpClientCred();
        ClientCredentials.Init();
        ClientCredentials.Code := ThirdCodeTok;
        ClientCredentials.Description := ThirdCodeTok;
#pragma warning disable AL0432
        ClientCredentials.Insert(false);
#pragma warning restore AL0432
        CreateClientCredEntry(Entry, FourthCodeTok);
        Secrets.RegisterTelegramBotToken();
        StoreFakeClientCred(Secrets.TelegramBotTokenCode());
        AppSecret.SetRange("App Id", Secrets.GetAppId());
        RegistrationsBefore := AppSecret.Count();

        // [WHEN] the upgrade step runs
        AppUpgrade.ClearClientCredentials();

        // [THEN] it completes, blanks field 280, empties the table and leaves every other registration alone
        Entry.Get(Entry.ID);
#pragma warning disable AL0432
        Assert.AreEqual('', Entry."Client Credentials Code", 'Field 280 must be blank');
        Assert.IsTrue(ClientCredentials.IsEmpty(), 'The Client Credentials table must be empty');
#pragma warning restore AL0432
        Assert.AreEqual(RegistrationsBefore, AppSecret.Count(), 'No other registration may be removed');
        Assert.IsTrue(Secrets.IsTelegramBotTokenSet(), 'The Telegram bot token must stay set');
        CleanUpClientCred();
    end;

    [Test]
    procedure ErroredEntryRestartsInProcessAndCountsTheError()
    var
        Entry: Record "Scheduled Entry ori";
        JobQueueEntry: Record "Job Queue Entry";
        Handler: Codeunit "Scheduler Handler ori";
        ErrorsBefore: Integer;
    begin
        // [SCENARIO] An entry whose Job Queue Entry is in Error is restarted in-process, without any HTTP request

        // [GIVEN] an entry that used to carry a credential code (now blank) and an errored Job Queue Entry
        CleanUpClientCred();
        BlockOutboundHttp();
        CreateClientCredEntry(Entry, '');
        Entry."Retry Policy" := Entry."Retry Policy"::Always;
        Entry.Modify();
        InsertClientCredJobQueueEntry(Entry, JobQueueEntry, JobQueueEntry.Status::Error);
        ErrorsBefore := Entry."Errors Since Last Success";

        // [WHEN] the scheduler handles the entry
        Handler.ScheduleTask(Entry);

        // [THEN] the Job Queue Entry has left Error and the error counter grew by one
        JobQueueEntry.Get(Entry.ID);
        Assert.AreNotEqual(JobQueueEntry.Status::Error, JobQueueEntry.Status, 'The Job Queue Entry must leave Error');
        Entry.Get(Entry.ID);
        Assert.AreEqual(ErrorsBefore + 1, Entry."Errors Since Last Success", 'Errors Since Last Success must grow by one');
        CleanUpClientCred();
    end;

    [Test]
    procedure OnHoldEntryBecomesReadyInProcess()
    var
        Entry: Record "Scheduled Entry ori";
        JobQueueEntry: Record "Job Queue Entry";
        Handler: Codeunit "Scheduler Handler ori";
    begin
        // [SCENARIO] An On Hold Job Queue Entry is set to Ready in-process

        // [GIVEN] an entry with an On Hold Job Queue Entry
        CleanUpClientCred();
        BlockOutboundHttp();
        CreateClientCredEntry(Entry, '');
        InsertClientCredJobQueueEntry(Entry, JobQueueEntry, JobQueueEntry.Status::"On Hold");

        // [WHEN] the scheduler handles the entry
        Handler.ScheduleTask(Entry);

        // [THEN] the Job Queue Entry is no longer On Hold
        JobQueueEntry.Get(Entry.ID);
        Assert.AreNotEqual(JobQueueEntry.Status::"On Hold", JobQueueEntry.Status, 'The Job Queue Entry must leave On Hold');
        CleanUpClientCred();
    end;

    [Test]
    procedure ScheduleNowRecreatesTheJobQueueEntry()
    var
        Entry: Record "Scheduled Entry ori";
        JobQueueEntry: Record "Job Queue Entry";
        Handler: Codeunit "Scheduler Handler ori";
    begin
        // [SCENARIO] Schedule Now drops and creates the Job Queue Entry in-process

        // [GIVEN] an entry without a Job Queue Entry
        CleanUpClientCred();
        BlockOutboundHttp();
        CreateClientCredEntry(Entry, '');
        Assert.IsFalse(JobQueueEntry.Get(Entry.ID), 'No Job Queue Entry may exist before scheduling');

        // [WHEN] Schedule Now runs
        Entry.DeleteJobQueueEntry();
        Handler.ScheduleTask(Entry, true);

        // [THEN] a Job Queue Entry exists for the entry
        Assert.IsTrue(JobQueueEntry.Get(Entry.ID), 'A Job Queue Entry must be created');
        CleanUpClientCred();
    end;

    [Test]
    procedure ErroredEntryWithConfiguredUserRestartsAsThatUser()
    var
        Entry: Record "Scheduled Entry ori";
        JobQueueEntry: Record "Job Queue Entry";
        Handler: Codeunit "Scheduler Handler ori";
    begin
        // [SCENARIO] Ruling 13.12.2026 point 3: a restart keeps the configured Job Queue User ID as owner of the background run

        // [GIVEN] an entry with a configured Job Queue User ID and an errored Job Queue Entry
        CleanUpClientCred();
        BlockOutboundHttp();
        CreateClientCredEntry(Entry, '');
        Entry."Job Queue User ID" := ConfiguredUserTok;
        Entry."Retry Policy" := Entry."Retry Policy"::Always;
        Entry.Modify();
        InsertClientCredJobQueueEntry(Entry, JobQueueEntry, JobQueueEntry.Status::Error);

        // [WHEN] the scheduler handles the entry
        Handler.ScheduleTask(Entry);

        // [THEN] the Job Queue Entry left Error and is owned by the configured user
        JobQueueEntry.Get(Entry.ID);
        Assert.AreNotEqual(JobQueueEntry.Status::Error, JobQueueEntry.Status, 'The Job Queue Entry must leave Error');
        Assert.AreEqual(ConfiguredUserTok, JobQueueEntry."User ID", 'The configured Job Queue User ID must own the restarted entry');
        CleanUpClientCred();
    end;

    [Test]
    procedure ErroredEntryWithBlankUserIsNotOwnedByTheConfiguredUser()
    var
        Entry: Record "Scheduled Entry ori";
        JobQueueEntry: Record "Job Queue Entry";
        Handler: Codeunit "Scheduler Handler ori";
    begin
        // [SCENARIO] Ruling 13.12.2026 point 3: with a blank Job Queue User ID the user who restarts owns the entry

        // [GIVEN] an entry with a blank Job Queue User ID and an errored Job Queue Entry
        CleanUpClientCred();
        BlockOutboundHttp();
        CreateClientCredEntry(Entry, '');
        Entry."Retry Policy" := Entry."Retry Policy"::Always;
        Entry.Modify();
        InsertClientCredJobQueueEntry(Entry, JobQueueEntry, JobQueueEntry.Status::Error);

        // [WHEN] the scheduler handles the entry
        Handler.ScheduleTask(Entry);

        // [THEN] the entry is not owned by the configured test user
        JobQueueEntry.Get(Entry.ID);
        Assert.AreNotEqual(JobQueueEntry.Status::Error, JobQueueEntry.Status, 'The Job Queue Entry must leave Error');
        Assert.AreNotEqual(ConfiguredUserTok, JobQueueEntry."User ID", 'A blank Job Queue User ID must not assign the configured user');
        CleanUpClientCred();
    end;

    local procedure CreateClientCredEntry(var Entry: Record "Scheduled Entry ori"; CredentialCode: Code[50])
    begin
        Entry.Init();
        Entry.ID := CreateGuid();
        Entry."Object Type to Run" := Entry."Object Type to Run"::Codeunit;
        Entry."Object ID to Run" := Codeunit::"Scheduler Handler ori";
        Entry."Run on Mondays" := true;
        Entry."Run on Tuesdays" := true;
        Entry."Run on Wednesdays" := true;
        Entry."Run on Thursdays" := true;
        Entry."Run on Fridays" := true;
        Entry."Run on Saturdays" := true;
        Entry."Run on Sundays" := true;
        Entry."No. of Minutes between Runs" := 60;
        Entry."Earliest Start Date/Time" := CurrentDateTime() - 60000;
        Entry.Description := 'BIFT350';
        if CredentialCode <> '' then
#pragma warning disable AL0432
            Entry."Client Credentials Code" := CredentialCode;
#pragma warning restore AL0432
        Entry.Insert();
    end;

    local procedure InsertClientCredJobQueueEntry(Entry: Record "Scheduled Entry ori"; var JobQueueEntry: Record "Job Queue Entry"; Status: Option)
    begin
        JobQueueEntry.Init();
        JobQueueEntry.ID := Entry.ID;
        JobQueueEntry."Object Type to Run" := Entry."Object Type to Run";
        JobQueueEntry."Object ID to Run" := Entry."Object ID to Run";
        JobQueueEntry."Recurring Job" := true;
        JobQueueEntry."Run on Mondays" := true;
        JobQueueEntry."Run on Tuesdays" := true;
        JobQueueEntry."Run on Wednesdays" := true;
        JobQueueEntry."Run on Thursdays" := true;
        JobQueueEntry."Run on Fridays" := true;
        JobQueueEntry."Run on Saturdays" := true;
        JobQueueEntry."Run on Sundays" := true;
        JobQueueEntry."No. of Minutes between Runs" := 60;
        JobQueueEntry.Status := Status;
        JobQueueEntry.Insert(false);
    end;

    local procedure SeedCredential(CredentialCode: Code[50]; IdCode: Code[50]; SecretCode: Code[50])
    var
#pragma warning disable AL0432
        ClientCredentials: Record "Client Credentials ori";
#pragma warning restore AL0432
    begin
        ClientCredentials.Init();
        ClientCredentials.Code := CredentialCode;
        ClientCredentials.Description := CredentialCode;
#pragma warning disable AL0432
        ClientCredentials.Insert(false);
#pragma warning restore AL0432
        RegisterAndStoreClientCred(IdCode);
        RegisterAndStoreClientCred(SecretCode);
    end;

    local procedure RegisterAndStoreClientCred(SecretCode: Code[50])
    var
        AppSecret: Record "App Secret ori";
    begin
        // The secret store only lets an app register its own secrets, so the registry row is seeded directly.
        AppSecret.Init();
        AppSecret."App Id" := Secrets.GetAppId();
        AppSecret."Secret Code" := SecretCode;
        AppSecret.Description := 'BIFT350 test secret';
        AppSecret.Scope := "Secret Scope ori"::Company;
        if not AppSecret.Insert(false) then
            AppSecret.Modify(false);
        StoreFakeClientCred(SecretCode);
    end;

    local procedure IsClientCredSecretSet(SecretCode: Code[50]): Boolean
    var
        Value: SecretText;
    begin
        exit(Secrets.TryGetSecret(SecretCode, Value));
    end;

    local procedure StoreFakeClientCred(SecretCode: Code[50])
    var
        Value: SecretText;
        ValueText: Text;
    begin
        ValueText := FakeValueTok;
        Value := ValueText;
        Secrets.SetSecret(SecretCode, Value);
    end;

    local procedure CleanUpClientCred()
    var
        Entry: Record "Scheduled Entry ori";
        JobQueueEntry: Record "Job Queue Entry";
#pragma warning disable AL0432
        ClientCredentials: Record "Client Credentials ori";
#pragma warning restore AL0432
        AppSecret: Record "App Secret ori";
    begin
        Entry.SetRange(Description, 'BIFT350');
        if Entry.FindSet() then
            repeat
                if JobQueueEntry.Get(Entry.ID) then
                    JobQueueEntry.Delete(false);
            until Entry.Next() = 0;
        Entry.DeleteAll(false);
#pragma warning disable AL0432
        ClientCredentials.DeleteAll(false);
#pragma warning restore AL0432
        AppSecret.SetRange("App Id", Secrets.GetAppId());
        AppSecret.SetFilter("Secret Code", 'CREDENTIAL-BIFT350-*');
        if AppSecret.FindSet() then
            repeat
                Secrets.ClearSecret(AppSecret."Secret Code");
                AppSecret.Delete(false);
            until AppSecret.Next() = 0;
    end;
}
