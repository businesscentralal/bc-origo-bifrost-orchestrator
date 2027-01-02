namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.Apps;
using System.Environment.Configuration;
using System.TestLibraries.Utilities;

/// <summary>Checks the help overview, workspace preview and unlicensed direct-call boundaries.</summary>
codeunit 96422 "Misc Msg Smoke Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        DispatchHelper: Codeunit "Orch Dispatch Helper ori";
        Assert: Codeunit Assert;
        IsInitialized: Boolean;

    /// <summary>Issue #623 AC01: HttpOff refuses before sending, in both languages.</summary>
    [Test]
    procedure Scenario623_AC01_HttpOff()
    begin
        // Time: independent of Today/WorkDate | Risk: settings restored before assertions; dummy token only.
        VerifyTelegramSetupRefusal(1, 1033);
        VerifyTelegramSetupRefusal(1, 1039);
    end;

    /// <summary>Issue #623 AC01: NoToken refuses before sending, in both languages.</summary>
    [Test]
    procedure Scenario623_AC01_NoToken()
    begin
        // Time: independent of Today/WorkDate | Risk: settings restored before assertions; dummy token only.
        VerifyTelegramSetupRefusal(2, 1033);
        VerifyTelegramSetupRefusal(2, 1039);
    end;

    /// <summary>Issue #623 AC01: EmptyChatId refuses before sending, in both languages.</summary>
    [Test]
    procedure Scenario623_AC01_EmptyChatId()
    begin
        // Time: independent of Today/WorkDate | Risk: settings restored before assertions; dummy token only.
        VerifyTelegramSetupRefusal(3, 1033);
        VerifyTelegramSetupRefusal(3, 1039);
    end;

    /// <summary>Issue #623 AC02: MissingUserSetup refuses before sending, in both languages.</summary>
    [Test]
    procedure Scenario623_AC02_MissingUserSetup()
    begin
        // Time: independent of Today/WorkDate | Risk: settings restored before assertions; dummy token only.
        VerifyTelegramSetupRefusal(4, 1033);
        VerifyTelegramSetupRefusal(4, 1039);
    end;

    [NonDebuggable]
    local procedure VerifyTelegramSetupRefusal(Scenario: Integer; LanguageId: Integer)
    var
        UserSetup: Record "User Setup ori";
        SavedUserSetup: Record "User Setup ori";
        AppSetting: Record "NAV App Setting";
        SavedAppSetting: Record "NAV App Setting";
        TempArgument: Record "Message Argument ori" temporary;
        Secrets: Codeunit "Secrets ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Request: JsonObject;
        Response: JsonObject;
        Entry: JsonObject;
        SavedToken: SecretText;
        DummyToken: SecretText;
        HadUserSetup: Boolean;
        HadAppSetting: Boolean;
        HadToken: Boolean;
        PreviousLanguage: Integer;
        DummyTokenText: Text;
        ExpectedError: Text;
        ExpectedNextStep: Text;
    begin
        // [GIVEN] All other prerequisites are set; no fixture can address a real Telegram chat.
        PreviousLanguage := GlobalLanguage();
        HadUserSetup := SavedUserSetup.Get(UserSecurityId());
        HadAppSetting := SavedAppSetting.Get(Secrets.GetAppId());
        HadToken := Secrets.TryGetSecret(Secrets.TelegramBotTokenCode(), SavedToken);
        if HadAppSetting then
            AppSetting := SavedAppSetting
        else begin
            AppSetting.Init();
            AppSetting."App ID" := Secrets.GetAppId();
            AppSetting.Insert();
        end;
        AppSetting."Allow HttpClient Requests" := Scenario <> 1;
        AppSetting.Modify();
        DummyTokenText := 'X623-DUMMY-NOT-A-TELEGRAM-TOKEN';
        DummyToken := DummyTokenText;
        if Scenario = 2 then
            Secrets.ClearTelegramBotToken()
        else
            Secrets.SetSecret(Secrets.TelegramBotTokenCode(), DummyToken);
        if UserSetup.Get(UserSecurityId()) then
            UserSetup.Delete(false);
        if Scenario <> 4 then begin
            UserSetup.Init();
            UserSetup."User Security ID" := UserSecurityId();
            if Scenario < 3 then
                UserSetup."Telegram Chat ID ori" := 'X623-NOT-A-CHAT';
            UserSetup.Insert(false);
        end;
        Commit();
        TempArgument.Init();
        TempArgument.Insert();
        Request.Add('message', 'X623 setup refusal');
        TempArgument.SetRequestJson(Request);

        // [WHEN] The public dispatcher runs a valid request in the requested language.
        if Scenario = 3 then begin
            LowerPermissions.StartLoggingNAVPermissions();
            LowerPermissions.SetExactPermissionSet('LOGIN');
            LowerPermissions.AddPermissionSet('BIFROST API ori');
            LowerPermissions.AddPermissionSet('BIFROST Orchestr ori');
            LowerPermissions.AddPermissionSet('Orch T Execute ori');
            LowerPermissions.AddPermissionSet('Orch T AppSet ori');
        end;
        asserterror DispatchHelper.ExecuteInLanguage("Message Type ori"::"Orchestrator.Telegram.Message", TempArgument, LanguageId);
        TempArgument.RespondWithLastError();
        if Scenario = 3 then begin
            LowerPermissions.StopLoggingNAVPermissions();
            LowerPermissions.SetExactPermissionSet('SUPER');
        end;
        Response := TempArgument.GetResponseJson();
        GlobalLanguage(PreviousLanguage);

        // Restore all fixtures before checking the answer, including when the implementation regresses.
        if UserSetup.Get(UserSecurityId()) then
            UserSetup.Delete(false);
        if HadUserSetup then begin
            UserSetup := SavedUserSetup;
            UserSetup.Insert(false);
        end;
        if HadToken then
            Secrets.SetSecret(Secrets.TelegramBotTokenCode(), SavedToken)
        else
            Secrets.ClearTelegramBotToken();
        AppSetting.Get(Secrets.GetAppId());
        if HadAppSetting then begin
            AppSetting."Allow HttpClient Requests" := SavedAppSetting."Allow HttpClient Requests";
            AppSetting.Modify();
        end else
            AppSetting.Delete();
        Commit();

        // [THEN] One exact structured refusal proves execution stopped before the only send call.
        GetTelegramSetupExpectation(Scenario, LanguageId, ExpectedError, ExpectedNextStep);
        Assert.AreEqual('Error', Response.GetText('status'), 'Setup must refuse');
        Assert.AreEqual('PreconditionFailed', Response.GetText('code'), Response.GetText('error'));
        Assert.IsFalse(Response.Contains('errors'), 'One refusal is at the top level');
        Entry := Response;
        Assert.AreEqual('PreconditionFailed', Entry.GetText('code'), 'Collected setup code');
        Assert.AreEqual(ExpectedError, Entry.GetText('error'), 'Existing error text is preserved');
        Assert.AreEqual(ExpectedNextStep, Entry.GetText('nextStep'), 'Translated page, action, actor and retry instruction');
        Assert.IsFalse(Entry.Contains('parameter'), 'No parameter is at fault');
        Assert.IsFalse(Entry.Contains('received'), 'No received value');
        Assert.IsFalse(Entry.Contains('expected'), 'No expected value');
    end;

    local procedure GetTelegramSetupExpectation(Scenario: Integer; LanguageId: Integer; var ExpectedError: Text; var ExpectedNextStep: Text)
    begin
        if LanguageId = 1033 then
            case Scenario of
                1:
                    begin
                        ExpectedError := 'HTTP client requests are not enabled for this extension. Enable Allow HttpClient Requests in Extension Settings before sending Telegram messages.';
                        ExpectedNextStep := 'Ask an administrator to turn on Allow HttpClient Requests for Bifrost Orchestrator in Extension Settings. Then send the same call again.';
                    end;
                2:
                    begin
                        ExpectedError := 'Telegram Bot Token is not configured in Orchestrator Setup.';
                        ExpectedNextStep := 'Ask an administrator to open Bifrost Orchestrator Setup and choose Set Telegram Bot Token. Then send the same call again.';
                    end;
                3, 4:
                    begin
                        ExpectedError := 'No Telegram Chat ID configured for the current user. Set it in Bifrost User Setup.';
                        ExpectedNextStep := 'Enter the Telegram Chat ID of the calling user in Bifrost User Setup, or ask a Bifrost administrator to do it. Then send the same call again.';
                    end;
            end
        else
            case Scenario of
                1:
                    begin
                        ExpectedError := 'HTTP-biðlarabeiðnir eru ekki virkar fyrir þessa viðbót. Virkjaðu Leyfa HttpClient-beiðnir í stillingum viðbótar áður en Telegram-skilaboð eru send.';
                        ExpectedNextStep := 'Biddu stjórnanda um að kveikja á Leyfa HttpClient-beiðnir fyrir Bifröst stjórnanda í Stillingum viðbótar. Sendu síðan sömu beiðni aftur.';
                    end;
                2:
                    begin
                        ExpectedError := 'Telegram-vélmennislykill er ekki stilltur í uppsetningu vinnsluraðara.';
                        ExpectedNextStep := 'Biddu stjórnanda um að opna Uppsetningu Bifröst stjórnanda og velja Skrá Telegram-vélmennislykil. Sendu síðan sömu beiðni aftur.';
                    end;
                3, 4:
                    begin
                        ExpectedError := 'Ekkert Telegram-spjallauðkenni stillt fyrir núverandi notanda. Stilltu það í uppsetningu Bifröst notanda.';
                        ExpectedNextStep := 'Skráðu Telegram-spjallauðkenni notandans sem sendir beiðnina í Uppsetningu notanda Bifröst eða biddu kerfisstjóra Bifröst um að gera það. Sendu síðan sömu beiðni aftur.';
                    end;
            end;
    end;

    local procedure Initialize()
    begin
        if IsInitialized then
            exit;
        IsInitialized := true;
    end;

    /// <summary>Runtime help explains both Tools locations and role boundaries in both languages.</summary>
    [Test]
    procedure Scenario_AC04_ToolsHelp_IsBilingual()
    var
        Help: Codeunit "Help ori";
        Overview: Text;
        PreviousLanguage: Integer;
    begin
        // Story #199, AC04 | Time: independent of Today/WorkDate | Risk: None.
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        Overview := Help.GetOverview();
        Assert.IsTrue(Overview.Contains('**Related > Tools**'), 'English navigation');
        Assert.IsTrue(Overview.Contains('**Bifrost Playbooks** stands directly after **Dashboards**'), 'English playbooks next to Dashboards (#572)');
        Assert.IsTrue(Overview.Contains('**Bifrost Playbook View**'), 'English role boundary');
        GlobalLanguage(1039);
        Overview := Help.GetOverview();
        Assert.IsTrue(Overview.Contains('**Tengt > Verkfæri**'), 'Icelandic navigation');
        Assert.IsTrue(Overview.Contains('**Bifröst keðjur** er beint á eftir **Mælaborð**'), 'Icelandic playbooks next to Dashboards (#572)');
        Assert.IsTrue(Overview.Contains('**Bifröst keðjuskoðun**'), 'Icelandic role boundary');
        GlobalLanguage(PreviousLanguage);
    end;

    /// <summary>Issue #228 AC01 / #277 AC01: the count in the overview equals the types enabled for the caller, every enabled type has a table row and no disabled type has one.</summary>
    [Test]
    procedure Scenario_228_AC01_OverviewCountAndRosterMatchEnum()
    var
        Help: Codeunit "Help ori";
        MessageType: Enum "Message Type ori";
        Names: List of [Text];
        Ordinals: List of [Integer];
        Overview: Text;
        Index: Integer;
        RosterCount: Integer;
        EnabledCount: Integer;
        Enabled: Boolean;
    begin
        Names := MessageType.Names();
        Ordinals := MessageType.Ordinals();
        Overview := Help.GetOverview();
        for Index := 1 to Names.Count() do
            if (Ordinals.Get(Index) >= 10035485) and (Ordinals.Get(Index) <= 10035634) then begin
                RosterCount += 1;
                Enabled := false;
                if TryIsEnabled("Message Type ori".FromInteger(Ordinals.Get(Index)), Enabled) then;
                if Enabled then begin
                    EnabledCount += 1;
                    Assert.IsTrue(Overview.Contains('| `' + Names.Get(Index) + '` |'), Names.Get(Index) + ' has a row in the overview table');
                end else
                    Assert.IsFalse(Overview.Contains('| `' + Names.Get(Index) + '` |'), Names.Get(Index) + ' is disabled for the caller and has no row');
            end;
        Assert.IsTrue(RosterCount >= 29, 'The roster holds at least the 29 known types');
        Assert.IsTrue(EnabledCount > 0, 'At least Help.Orchestrator.Get is enabled');
        Assert.IsTrue(Overview.Contains(Format(EnabledCount) + ' Bifrost message types for'), 'Intro sentence carries the enabled count');
        Assert.IsTrue(Overview.Contains('## Message Types (' + Format(EnabledCount) + ')'), 'Table heading carries the enabled count');
        Assert.IsFalse(Overview.Contains('26 Bifrost message types'), 'No stale count');
    end;

    /// <summary>Issue #277 AC01 edge: Orchestrator.Telegram.Message is disabled without a Telegram chat for the user, so the overview lists it only when it is enabled.</summary>
    [Test]
    procedure Scenario_277_AC01_TelegramRowFollowsIsEnabled()
    var
        Help: Codeunit "Help ori";
        Enabled: Boolean;
        Overview: Text;
    begin
        // [GIVEN] Whether the Telegram type is enabled for the test user (it needs a bot token and a Telegram chat id)
        Assert.IsTrue(TryIsEnabled("Message Type ori"::"Orchestrator.Telegram.Message", Enabled), 'IsEnabled answers');
        // [WHEN] The overview is built
        Overview := Help.GetOverview();
        // [THEN] The Telegram row is present exactly when the type is enabled, and the prefix note is present
        Assert.AreEqual(Enabled, Overview.Contains('| `Orchestrator.Telegram.Message` | `message` |'), 'Telegram row follows IsEnabled');
        Assert.IsTrue(Overview.Contains('Not every type uses the `Orchestrator.` prefix'), 'The overview explains the non-Orchestrator prefixes');
        Assert.IsTrue(Overview.Contains('| `Help.Orchestrator.Get` | none |'), 'The always-enabled help type keeps its row');
    end;

    [TryFunction]
    local procedure TryIsEnabled(MessageType: Enum "Message Type ori"; var Enabled: Boolean)
    var
        MessageTypeInterface: Interface "Msg Interface ori";
    begin
        MessageTypeInterface := MessageType;
        Enabled := MessageTypeInterface.IsEnabled();
    end;

    /// <summary>Issue #228 AC02: the overview table names the required parameters, including name for ReportLayout.Get.</summary>
    [Test]
    procedure Scenario_228_AC02_OverviewNamesRequiredParameters()
    var
        Help: Codeunit "Help ori";
        Overview: Text;
    begin
        Overview := Help.GetOverview();
        Assert.IsTrue(Overview.Contains('| Type | Required parameters | Description |'), 'Table has a Required parameters column');
        Assert.IsTrue(Overview.Contains('| `Orchestrator.ReportLayout.Get` | `reportId`, `name` |'), 'ReportLayout.Get names reportId and name');
        Assert.IsTrue(Overview.Contains('| `Orchestrator.Report.SaveAs` | `reportId` (`format` optional'), 'Report.SaveAs names reportId and format');
        Assert.IsTrue(Overview.Contains('| `Orchestrator.ReportLayout.Set` | `reportId` + one of:'), 'ReportLayout.Set lists alternatives');
        Assert.IsTrue(Overview.Contains('import `name`, `layoutFormat` and `layoutBase64` or `stagingId`'), 'ReportLayout.Set describes the import path');
        Assert.IsTrue(Overview.Contains('select default `name` and `setAsDefault: true` (no `layoutFormat`)'), 'ReportLayout.Set describes select-default');
        Assert.IsTrue(Overview.Contains('clear default `clearDefault: true` (no `name`, `layoutFormat` or layout source)'), 'ReportLayout.Set describes clear-default');
        Assert.IsTrue(Overview.Contains('| `Orchestrator.Report.Get` | `reportId` |'), 'Report.Get names reportId');
        Assert.IsTrue(Overview.Contains('| `Orchestrator.Entry.Run` | `id` |'), 'Entry.Run names id');
        Assert.IsTrue(Overview.Contains('| `Orchestrator.Status.Get` | none |'), 'A type without required parameters says none');
    end;

    [Test]
    procedure HelpGetReturnsNonEmptyMarkdown()
    var
        TempArgument: Record "Message Argument ori" temporary;
        ResponseJson: JsonObject;
        Token: JsonToken;
        ResultObj: JsonObject;
    begin
        // [SCENARIO] #395 AC3: Help.Orchestrator.Get through Foundation's dispatcher (licensed path) returns a non-empty markdown document
        Initialize();
        CreateArgument(TempArgument, '{}');

        DispatchHelper.Execute("Message Type ori"::"Help.Orchestrator.Get", TempArgument);

        ResponseJson := TempArgument.GetResponseJson();
        ResponseJson.Get('status', Token);
        Assert.AreEqual('Success', Token.AsValue().AsText(), 'Status should be Success');

        ResponseJson.Get('result', Token);
        ResultObj := Token.AsObject();
        ResultObj.Get('markdown', Token);
        Assert.AreNotEqual('', Token.AsValue().AsText(), 'Markdown should not be empty');
    end;

    [Test]
    procedure HelpGetRefusesUnlicensedDirectCall()
    var
        TempArgument: Record "Message Argument ori" temporary;
        HelpImpl: Codeunit "Help Get Impl ori";
        ResponseJson: JsonObject;
        LicenceErr: Label 'This operation requires a valid license.', Locked = true;
        LicenceIsErr: Label 'Þessi aðgerð krefst gilds leyfis.', Locked = true;
    begin
        // [SCENARIO] #395 AC2: a direct call of the Help.Orchestrator.Get implementation is refused before any work
        // [GIVEN] A temporary argument that did not come through Foundation's dispatcher (never marked as licensed)
        Initialize();
        CreateArgument(TempArgument, '{}');

        // [WHEN] The implementation is called directly
        asserterror HelpImpl.ExecuteBifrostTask(TempArgument);

        // [THEN] The licence error is raised and the argument carries no response
        Assert.ExpectedError(SessionText(LicenceErr, LicenceIsErr));
        ResponseJson := TempArgument.GetResponseJson();
        Assert.IsFalse(ResponseJson.Contains('status'), 'A refused direct call must not write a status');
        Assert.IsFalse(ResponseJson.Contains('result'), 'A refused direct call must not write a result');
        Assert.AreEqual('', TempArgument."Content Type", 'A refused direct call must not set a content type');
    end;

    [Test]
    procedure WorkspacePreviewReturnsSysNamespace()
    var
        TempArgument: Record "Message Argument ori" temporary;
        ResponseJson: JsonObject;
        Token: JsonToken;
    begin
        // [SCENARIO] Workspace.Preview returns seeded workspace with _sys namespace
        Initialize();
        CreateArgument(TempArgument, '{}');

        DispatchHelper.Execute("Message Type ori"::"Orchestrator.Workspace.Preview", TempArgument);

        ResponseJson := TempArgument.GetResponseJson();
        ResponseJson.Get('status', Token);
        Assert.AreEqual('Success', Token.AsValue().AsText(), 'Status should be Success');
        Assert.IsTrue(ResponseJson.Contains('_sys'), 'Missing _sys namespace');
    end;

    [Test]
    procedure WorkspacePreviewPassesThroughInitialRequest()
    var
        TempArgument: Record "Message Argument ori" temporary;
        ResponseJson: JsonObject;
        InitialToken: JsonToken;
    begin
        // [SCENARIO] Workspace.Preview injects initialRequest into _initial
        Initialize();
        CreateArgument(TempArgument, '{"initialRequest": {"customerId": "C001"}}');

        DispatchHelper.Execute("Message Type ori"::"Orchestrator.Workspace.Preview", TempArgument);

        ResponseJson := TempArgument.GetResponseJson();
        Assert.IsTrue(ResponseJson.Get('_initial', InitialToken), 'Missing _initial from initialRequest');
    end;

    [Test]
    procedure EveryOrchestratorMessageTypeRefusesAnUnlicensedDirectCall()
    begin
        // [SCENARIO] AssertVersion1 then AssertIsLicensed run before any business work in every Orchestrator message type (#148)
        // [GIVEN] A call that did not come through Foundation's dispatcher is never marked as licensed
        // [WHEN/THEN] Each implementation refuses with the licence error before touching its handler
        Initialize();
        AssertDirectCallRefused("Message Type ori"::"Orchestrator.Entry.Run");
        AssertDirectCallRefused("Message Type ori"::"Orchestrator.Entry.Restart");
        AssertDirectCallRefused("Message Type ori"::"Orchestrator.Status.Get");
        AssertDirectCallRefused("Message Type ori"::"Orchestrator.Status.Restart");
        AssertDirectCallRefused("Message Type ori"::"Orchestrator.Status.RestartIfNeeded");
        AssertDirectCallRefused("Message Type ori"::"Orchestrator.Playbook.Run");
        AssertDirectCallRefused("Message Type ori"::"Orchestrator.JobQueueEntry.Restart");
        AssertDirectCallRefused("Message Type ori"::"Orchestrator.JobQueueEntry.RestartIfNeeded");
        AssertDirectCallRefused("Message Type ori"::"Orchestrator.Playbook.Schedule");
        AssertDirectCallRefused("Message Type ori"::"Orchestrator.Entry.Register");
        AssertDirectCallRefused("Message Type ori"::"Orchestrator.Entry.Schedule");
        AssertDirectCallRefused("Message Type ori"::"Orchestrator.Email.Send");
        AssertDirectCallRefused("Message Type ori"::"Orchestrator.Playbook.Enqueue");
        AssertDirectCallRefused("Message Type ori"::"Orchestrator.Telegram.Message");
        AssertDirectCallRefused("Message Type ori"::"Orchestrator.Report.List");
        AssertDirectCallRefused("Message Type ori"::"Orchestrator.Report.Get");
        AssertDirectCallRefused("Message Type ori"::"Orchestrator.Report.SaveAs");
        AssertDirectCallRefused("Message Type ori"::"Orchestrator.Report.Run");
        AssertDirectCallRefused("Message Type ori"::"Orchestrator.Workspace.Preview");
        AssertDirectCallRefused("Message Type ori"::"Orchestrator.ReportLayout.Set");
        AssertDirectCallRefused("Message Type ori"::"Orchestrator.ReportLayout.List");
        AssertDirectCallRefused("Message Type ori"::"Orchestrator.ReportLayout.Get");
        AssertDirectCallRefused("Message Type ori"::"Orchestrator.Playbook.Verify");
        AssertDirectCallRefused("Message Type ori"::"Purchase.Order.Send");
        AssertDirectCallRefused("Message Type ori"::"Sales.Quote.Send");
        AssertDirectCallRefused("Message Type ori"::"Sales.OrderConfirmation.Send");
        AssertDirectCallRefused("Message Type ori"::"Help.Orchestrator.Get");
    end;

    local procedure AssertDirectCallRefused(MessageType: Enum "Message Type ori")
    var
        TempArgument: Record "Message Argument ori" temporary;
        Implementation: Interface "Msg Interface ori";
        LicenceErr: Label 'This operation requires a valid license.', Locked = true;
        LicenceIsErr: Label 'Þessi aðgerð krefst gilds leyfis.', Locked = true;
    begin
        CreateArgument(TempArgument, '{}');
        Implementation := MessageType;
        asserterror Implementation.ExecuteBifrostTask(TempArgument);
        Assert.ExpectedError(SessionText(LicenceErr, LicenceIsErr));
    end;

    local procedure CreateArgument(var TempArgument: Record "Message Argument ori" temporary; RequestJsonText: Text)
    var
        RequestJson: JsonObject;
    begin
        TempArgument.Init();
        TempArgument.Insert();
        RequestJson.ReadFrom(RequestJsonText);
        TempArgument.SetRequestJson(RequestJson);
    end;

    /// <summary>Returns the text a check expects in the language of the test session.</summary>
    /// <param name="EnglishText">The text shown in an English session.</param>
    /// <param name="IcelandicText">The text shown in an Icelandic (1039) session.</param>
    /// <returns>The Icelandic text in an Icelandic session, otherwise the English text.</returns>
    local procedure SessionText(EnglishText: Text; IcelandicText: Text): Text
    begin
        if GlobalLanguage() = 1039 then
            exit(IcelandicText);
        exit(EnglishText);
    end;

    [Test]
    procedure M19_TelegramMessage_Refused()
    var
        AppSetting: Record "NAV App Setting";
        Saved: Record "NAV App Setting";
        UserSetup: Record "User Setup ori";
        Refusal: Codeunit "Orch Dispatch Helper ori";
        Secrets: Codeunit "Secrets ori";
        ModuleInfo529: ModuleInfo;
        HadSetting: Boolean;
        HadSetup: Boolean;
        HadToken: Boolean;
        SavedChatId: Text;
        TokenText: Text;
        SavedToken: SecretText;
        Token: SecretText;
    begin
        // Issue #529: a caller without the right is refused; the same caller with only that right gets past it.
        // A dummy token and an empty chat ID: the control call stops before it can send, also when the test user has a chat ID.
        NavApp.GetModuleInfo('7da3f512-5c19-47cd-bbe4-4c2bc713f1db', ModuleInfo529);
        HadSetting := AppSetting.Get(ModuleInfo529.Id());
        Saved := AppSetting;
        AppSetting."App ID" := ModuleInfo529.Id();
        AppSetting."Allow HttpClient Requests" := true;
        if HadSetting then
            AppSetting.Modify()
        else
            AppSetting.Insert();
        TokenText := 'orch529-dummy';
        Token := TokenText;
        Secrets.RegisterAll();
        HadToken := Secrets.IsTelegramBotTokenSet();
        if HadToken then
            SavedToken := Secrets.GetTelegramBotToken();
        Secrets.SetSecret(Secrets.TelegramBotTokenCode(), Token);
        HadSetup := UserSetup.Get(UserSecurityId());
        if not HadSetup then begin
            UserSetup.Init();
            UserSetup."User Security ID" := UserSecurityId();
            UserSetup.Insert();
        end;
        SavedChatId := UserSetup."Telegram Chat ID ori";
        UserSetup."Telegram Chat ID ori" := '';
        UserSetup.Modify();
        Refusal.ProtectValue(TokenText);
        Refusal.ExpectSetNextStep('BIFROST Read ori');
        Refusal.AssertRefused("Message Type ori"::"Orchestrator.Telegram.Message", '{"message":"Orch 529"}', Database::"User Setup ori", true, 'Orch T UserSet ori', '{"message":"Orch 529"}', 'No Telegram Chat ID configured');
        if HadToken then
            Secrets.SetSecret(Secrets.TelegramBotTokenCode(), SavedToken)
        else
            Secrets.ClearTelegramBotToken();
        if HadSetup then begin
            UserSetup."Telegram Chat ID ori" := CopyStr(SavedChatId, 1, MaxStrLen(UserSetup."Telegram Chat ID ori"));
            UserSetup.Modify();
        end else
            UserSetup.Delete();
        if HadSetting then
            Saved.Modify()
        else
            AppSetting.Delete();
    end;

    [Test]
    procedure M19_WorkspacePreview_Refused()
    var
        Playbook: Record "Playbook ori";
        Refusal: Codeunit "Orch Dispatch Helper ori";
    begin
        // Issue #529: a caller without the right is refused; the same caller with only that right gets past it.
        if not Playbook.Get('ORCH529') then begin
            Playbook.Init();
            Playbook.Code := 'ORCH529';
            Playbook.Description := 'Protected 529';
            Playbook.Insert(true);
        end;
        Refusal.ProtectValue('Protected 529');
        Refusal.ExpectSetNextStep('BIFROST PlaybVw ori');
        Refusal.AssertRefused("Message Type ori"::"Orchestrator.Workspace.Preview", '{"playbookCode":"ORCH529"}', Database::"Playbook ori", true, 'Orch T Playbook ori', '{"playbookCode":"ORCH529-NONE"}', 'No playbook has the code ORCH529-NONE');
        Refusal.AssertNamedSetAnswers("Message Type ori"::"Orchestrator.Workspace.Preview", '{"playbookCode":"ORCH529"}');
        Playbook.Get('ORCH529');
        Playbook.Delete(true);
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC24_PreviewCodeOmitted()
    begin
        // [SCENARIO #552] Without the right to Playbook ori a preview that names no playbook answers as before.
        AssertPreviewNotRefused('{}');
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC30_PreviewCodeNull()
    begin
        // [SCENARIO #552] Without the right to Playbook ori a preview that names no playbook answers as before.
        AssertPreviewNotRefused('{"playbookCode":null}');
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC31_PreviewCodeEmpty()
    begin
        // [SCENARIO #552] Without the right to Playbook ori a preview that names no playbook answers as before.
        AssertPreviewNotRefused('{"playbookCode":""}');
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC32_PreviewCodeObject()
    begin
        // [SCENARIO #552] Without the right to Playbook ori a preview that names no playbook answers as before.
        AssertPreviewNotRefused('{"playbookCode":{}}');
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC33_PreviewCodeArray()
    begin
        // [SCENARIO #552] Without the right to Playbook ori a preview that names no playbook answers as before.
        AssertPreviewNotRefused('{"playbookCode":[]}');
    end;

    local procedure AssertPreviewNotRefused(RequestText: Text)
    var
        Refusal: Codeunit "Orch Dispatch Helper ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Response: Text;
        LanguageId: Integer;
        Raised: Boolean;
    begin
        LowerPermissions.SetOutsideO365Scope();
        for LanguageId := 1033 to 1039 do
            if LanguageId in [1033, 1039] then begin
                Response := Refusal.DispatchLowered("Message Type ori"::"Orchestrator.Workspace.Preview", RequestText, '', LanguageId, Raised);
                Assert.IsFalse(Raised, Response);
                Assert.IsTrue(Response.Contains('"Success"'), Response);
                Assert.IsFalse(Response.Contains('PermissionDenied'), Response);
            end;
    end;
}
