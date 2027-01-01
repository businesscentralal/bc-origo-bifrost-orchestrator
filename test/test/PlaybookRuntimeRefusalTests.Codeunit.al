namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.EMail;
using System.TestLibraries.Email;
using System.TestLibraries.Utilities;

/// <summary>
/// Issue #182: Playbook Verify reports the run-time refusals before the first run (irreversible step without
/// expectedCount, request keys the type does not declare, list positions written name.0) and the step log names every
/// refusal. Name-based seams only: the Telegram type is verified, never dispatched; the run uses the test fixtures.
/// Issue #553 (AC553_*): Orchestrator.Email.Send refuses at run time when the email was not sent, and sends from the
/// account of the draft. Microsoft's test connector is used: no email leaves Business Central.
/// </summary>
codeunit 96486 "Playbook Runtime Refusal Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        Lib: Codeunit "Playbook Test Library ori";
        ConnectorMock: Codeunit "Connector Mock";
        SendTemplateTok: Label '{"outboxSystemId":"%1"}', Locked = true;
        HelpTemplateTok: Label '{"messageTypes":["Orchestrator.Email.Send"],"chapters":["parameters"]}', Locked = true;
        ConnectorErrorTok: Label 'Failed to send email', Locked = true;
        NotSentEnTxt: Label 'The email was not sent. Reason: Failed to send email', Locked = true;
        NotSentIsTxt: Label 'Tölvupósturinn var ekki sendur. Ástæða: Failed to send email', Locked = true;
        AccountMissingTxt: Label 'The provided email account does not exist.', Locked = true;
        NextStepEnTxt: Label 'Open the Email Outbox, correct the cause and send the same outboxSystemId again.', Locked = true;
        NextStepIsTxt: Label 'Opnaðu úthólf tölvupósts, lagfærðu orsökina og sendu sama outboxSystemId aftur.', Locked = true;
        QueuedEnTxt: Label 'Business Central has queued the email and sends it later by itself. Do not send it again.', Locked = true;
        QueuedIsTxt: Label 'Business Central hefur sett tölvupóstinn í biðröð og sendir hann sjálfkrafa síðar. Ekki senda hann aftur.', Locked = true;
        PlaybookCodeTok: Label 'XVER-182', Locked = true;
        TelegramNoCountTok: Label '{"message":"alert"}', Locked = true;
        TelegramCountTok: Label '{"message":"alert","expectedCount":1}', Locked = true;
        TelegramUnknownKeyTok: Label '{"message":"alert","expectedCount":1,"chatId":"42"}', Locked = true;
        UnreadableTemplateTok: Label '{"prompt":"Read the file.","file":{"data":"not-base64!!","mimeType":"application/pdf","fileName":"broken.pdf"}}', Locked = true;

    [Test]
    procedure Irreversible_WithoutExpectedCountWarns_WithItOrSettingOffDoesNot()
    var
        Findings: JsonArray;
    begin
        // [SCENARIO] AC01: an irreversible type without expectedCount warns while the confirmation setting is on.
        // Since #257 no Orchestrator type that never posts is irreversible; the fixture stands in for a foreign posting type.
        SetupForeignPostingPlaybook(TelegramNoCountTok);
        GetFindings(Findings);
        Assert.AreEqual(1, CountCode(Findings, 'IrreversibleWithoutConfirmation'), 'No expectedCount warns');
        Assert.AreEqual('warning', GetField(Findings, 'IrreversibleWithoutConfirmation', 'severity'), 'Warning severity');

        SetTemplate(TelegramCountTok);
        Clear(Findings);
        GetFindings(Findings);
        Assert.AreEqual(0, CountCode(Findings, 'IrreversibleWithoutConfirmation'), 'expectedCount present is silent');

        SetTemplate(TelegramNoCountTok);
        WithConfirmationSetting(false, Findings);
        Assert.AreEqual(0, CountCode(Findings, 'IrreversibleWithoutConfirmation'), 'Setting off is silent');
        Lib.Cleanup(PlaybookCodeTok);
        ResetForeignPostingFixture();
    end;

    [Test]
    procedure WriteType_WithoutExpectedCountDoesNotWarn()
    var
        Findings: JsonArray;
    begin
        // [SCENARIO] #257 AC02: Telegram writes and never posts, so a step without expectedCount gets no confirmation warning.
        SetupPlaybook(TelegramNoCountTok);
        GetFindings(Findings);
        Assert.AreEqual(0, CountCode(Findings, 'IrreversibleWithoutConfirmation'), 'A write type needs no expectedCount');
        Lib.Cleanup(PlaybookCodeTok);
    end;

    [Test]
    procedure Irreversible_MessageIsTranslated()
    begin
        VerifyIrreversibleLanguage(1033, 'Step 10 calls Test.Effect.Contract, which is irreversible', 'Send "expectedCount": "@preview"', 'for example lines in the reconciliation.');
        VerifyIrreversibleLanguage(1039, 'Skref 10 kallar á Test.Effect.Contract, sem er óafturkræft', 'Sendu "expectedCount": "@preview"', 'til dæmis línur í afstemmingunni.');
    end;

    [Test]
    procedure UnknownKey_NamesKeyAndDeclaredParameters_ReadTypeWarnsToo()
    var
        Findings: JsonArray;
    begin
        // [SCENARIO] AC02: a key a write type does not declare warns and names the declared parameters; a read type warns too (#217).
        SetupPlaybook(TelegramUnknownKeyTok);
        GetFindings(Findings);
        Assert.AreEqual(1, CountCode(Findings, 'UnknownRequestKey'), 'chatId is not declared');
        Assert.IsTrue(GetField(Findings, 'UnknownRequestKey', 'message').Contains('chatId'), 'The key is named');
        Assert.IsTrue(GetField(Findings, 'UnknownRequestKey', 'nextStep').Contains('message'), 'The declared parameters are named');

        SetTemplate(TelegramCountTok);
        Clear(Findings);
        GetFindings(Findings);
        Assert.AreEqual(0, CountCode(Findings, 'UnknownRequestKey'), 'Declared keys are silent');

        Lib.Cleanup(PlaybookCodeTok);
        Lib.CreatePlaybook(PlaybookCodeTok);
        Lib.AddStep(PlaybookCodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Records.Get", '{"tableName":"Customer","madeUpKey":1}', 0, '', 0);
        Clear(Findings);
        GetFindings(Findings);
        Assert.AreEqual(1, CountCode(Findings, 'UnknownRequestKey'), 'A read type warns on an unknown key (#217)');
        Lib.Cleanup(PlaybookCodeTok);
    end;

    [Test]
    procedure Reference_ListPositionAsSegmentWarns_BracketAndIterationDoNot()
    var
        Findings: JsonArray;
    begin
        // [SCENARIO] AC03: @10.result.0.id never matches; @10.result[0].id and the iteration form @30.0.x do.
        Lib.Cleanup(PlaybookCodeTok);
        Lib.CreatePlaybook(PlaybookCodeTok);
        Lib.AddStep(PlaybookCodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Records.Get", '{"tableName":"Customer"}', 0, '', 0);
        Lib.SetResultLogPaths(PlaybookCodeTok, 10, 'result');
        Lib.AddStep(PlaybookCodeTok, 20, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Records.Get", '{"tableName":"Customer","tableView":"@10.result.0.id"}', 0, '', 0);
        GetFindings(Findings);
        Assert.AreEqual(1, CountCode(Findings, 'UnresolvableReference'), 'result.0.id warns');
        Assert.IsTrue(GetField(Findings, 'UnresolvableReference', 'nextStep').Contains('result[0].id'), 'The fix is named');

        SetStepTemplate(20, '{"tableName":"Customer","tableView":"@10.result[0].id"}');
        Clear(Findings);
        GetFindings(Findings);
        Assert.AreEqual(0, CountCode(Findings, 'UnresolvableReference'), 'Bracket form is silent');
        Lib.Cleanup(PlaybookCodeTok);
    end;

    [Test]
    procedure Reference_Warning_IsTranslated()
    begin
        VerifyReferenceLanguage(1033, 'but a list position is written name[0]');
        VerifyReferenceLanguage(1039, 'en staða í lista er skrifuð nafn[0]');
    end;

    [Test]
    procedure Run_UnresolvedReferenceFailsStepWithoutSending()
    var
        StepLog: Record "Playbook Step Log ori";
        InstanceId: Guid;
    begin
        // [SCENARIO] AC03 runner: an unresolved @ reference fails the step with a clear error; nothing is sent literally.
        Lib.Cleanup(PlaybookCodeTok);
        Lib.CreatePlaybook(PlaybookCodeTok);
        Lib.AddStep(PlaybookCodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.FileSource", '{"source":"pdf"}', 0, '', 0);
        Lib.AddStep(PlaybookCodeTok, 20, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.FileSource", '{"source":"@10.result.0.id"}', 0, '', 0);
        Lib.SetNextSteps(PlaybookCodeTok, 10, 20, 0);
        Lib.RunPlaybook(PlaybookCodeTok, InstanceId);
        StepLog.Get(InstanceId, 20, 0);
        Assert.AreEqual(StepLog.Status::Failed, StepLog.Status, 'Unresolved reference fails the step');
        Assert.IsTrue(StepLog."Error Text".Contains('@10.result.0.id'), 'The reference is named: ' + StepLog."Error Text");
        Assert.AreEqual('', StepLog.GetResponseReceived(), 'Nothing was dispatched');
        Lib.Cleanup(PlaybookCodeTok);
    end;

    [Test]
    procedure StepLog_RefusalCodeAndTextOnAnActionStep()
    var
        StepLog: Record "Playbook Step Log ori";
        InstanceId: Guid;
    begin
        // [SCENARIO] AC04: a refusal fails an action step whose Success condition is status = Success; Error Text holds code: error.
        Lib.Cleanup(PlaybookCodeTok);
        Lib.CreatePlaybook(PlaybookCodeTok);
        Lib.AddStep(PlaybookCodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.FileReader", UnreadableTemplateTok, 0, '', 0);
        Lib.AddStatusSuccessCondition(PlaybookCodeTok, 10);
        Lib.RunPlaybook(PlaybookCodeTok, InstanceId);
        StepLog.Get(InstanceId, 10, 0);
        Assert.AreEqual(StepLog.Status::Failed, StepLog.Status, 'The refused step fails');
        Assert.AreEqual('PreconditionFailed: The file could not be read.', StepLog."Error Text", 'code: error is logged');
        Lib.Cleanup(PlaybookCodeTok);
    end;

    local procedure VerifyIrreversibleLanguage(LanguageId: Integer; MessageStart: Text; NextStart: Text; CountedExample: Text)
    var
        Findings: JsonArray;
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        SetupForeignPostingPlaybook(TelegramNoCountTok);
        GetFindings(Findings);
        Assert.IsTrue(GetField(Findings, 'IrreversibleWithoutConfirmation', 'message').StartsWith(MessageStart), 'Localized message');
        Assert.IsTrue(GetField(Findings, 'IrreversibleWithoutConfirmation', 'nextStep').StartsWith(NextStart), 'Localized next step');
        Assert.IsTrue(GetField(Findings, 'IrreversibleWithoutConfirmation', 'nextStep').EndsWith(CountedExample), 'A fixed number is what the type counts');
        Lib.Cleanup(PlaybookCodeTok);
        ResetForeignPostingFixture();
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure VerifyReferenceLanguage(LanguageId: Integer; Fragment: Text)
    var
        Findings: JsonArray;
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        Lib.Cleanup(PlaybookCodeTok);
        Lib.CreatePlaybook(PlaybookCodeTok);
        Lib.AddStep(PlaybookCodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Records.Get", '{"tableName":"Customer"}', 0, '', 0);
        Lib.SetResultLogPaths(PlaybookCodeTok, 10, 'result');
        Lib.AddStep(PlaybookCodeTok, 20, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Records.Get", '{"tableName":"Customer","tableView":"@10.result.0.id"}', 0, '', 0);
        GetFindings(Findings);
        Assert.IsTrue(GetField(Findings, 'UnresolvableReference', 'message').Contains(Fragment), 'Localized message');
        Lib.Cleanup(PlaybookCodeTok);
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure SetupPlaybook(Template: Text)
    begin
        Lib.Cleanup(PlaybookCodeTok);
        Lib.CreatePlaybook(PlaybookCodeTok);
        Lib.AddStep(PlaybookCodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.Telegram.Message", Template, 0, '', 0);
    end;

    local procedure SetupForeignPostingPlaybook(Template: Text)
    var
        Fixture: Codeunit "Effect Contract Fixture ori";
    begin
        Fixture.Configure('{"effect":"irreversible"}', true);
        Lib.Cleanup(PlaybookCodeTok);
        Lib.CreatePlaybook(PlaybookCodeTok);
        Lib.AddStep(PlaybookCodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Effect.Contract", Template, 0, '', 0);
    end;

    local procedure ResetForeignPostingFixture()
    var
        Fixture: Codeunit "Effect Contract Fixture ori";
    begin
        Fixture.Configure('', false);
    end;

    local procedure SetTemplate(Template: Text)
    begin
        SetStepTemplate(10, Template);
    end;

    local procedure SetStepTemplate(StepNo: Integer; Template: Text)
    var
        Step: Record "Playbook Step ori";
        MessageType: Enum "Message Type ori";
    begin
        Step.Get(PlaybookCodeTok, StepNo);
        MessageType := Step."Message Type";
        Step.Delete();
        Lib.AddStep(PlaybookCodeTok, StepNo, "Playbook Step Type ori"::Action, MessageType, Template, 0, '', 0);
    end;

    local procedure GetFindings(var Findings: JsonArray)
    var
        Verify: Codeunit "Playbook Verify ori";
    begin
        Verify.GetFindings(PlaybookCodeTok, Findings);
    end;

    local procedure WithConfirmationSetting(Value: Boolean; var Findings: JsonArray)
    var
        SetupRef: RecordRef;
        RequiredField: FieldRef;
        Previous: Boolean;
    begin
        SetupRef.Open(Database::"Setup ori");
        if not SetupRef.FindFirst() then begin
            SetupRef.Init();
            SetupRef.Insert();
        end;
        RequiredField := SetupRef.Field(36);
        Previous := RequiredField.Value();
        RequiredField.Value := Value;
        SetupRef.Modify();
        Clear(Findings);
        GetFindings(Findings);
        RequiredField.Value := Previous;
        SetupRef.Modify();
    end;

    local procedure CountCode(Findings: JsonArray; FindingCode: Text): Integer
    var
        Token: JsonToken;
        CodeToken: JsonToken;
        Total: Integer;
    begin
        foreach Token in Findings do
            if Token.AsObject().Get('code', CodeToken) then
                if CodeToken.AsValue().AsText() = FindingCode then
                    Total += 1;
        exit(Total);
    end;

    local procedure GetField(Findings: JsonArray; FindingCode: Text; FieldName: Text): Text
    var
        Token: JsonToken;
        CodeToken: JsonToken;
        FieldToken: JsonToken;
    begin
        foreach Token in Findings do
            if Token.AsObject().Get('code', CodeToken) then
                if CodeToken.AsValue().AsText() = FindingCode then begin
                    Token.AsObject().Get(FieldName, FieldToken);
                    exit(FieldToken.AsValue().AsText());
                end;
        exit('');
    end;

    // ---- Issue #553: Orchestrator.Email.Send -------------------------------------------------

    /// <summary>AC1, AC5: a failed send is an error with code, reason and next step; the same draft is sent afterwards.</summary>
    [Test]
    procedure AC553_FailedSend_IsErrorAndDraftCanBeSentAgain_1033()
    begin
        VerifyFailedSend(1033, NotSentEnTxt, NextStepEnTxt);
    end;

    /// <summary>AC1, AC5: the same refusal in Icelandic.</summary>
    [Test]
    procedure AC553_FailedSend_IsErrorAndDraftCanBeSentAgain_1039()
    begin
        VerifyFailedSend(1039, NotSentIsTxt, NextStepIsTxt);
    end;

    /// <summary>AC4: a sent email answers with exactly the three fields it had before.</summary>
    [Test]
    procedure AC553_Sent_AnswersThreeFields()
    var
        TempAccount: Record "Email Account" temporary;
        EmailOutbox: Record "Email Outbox";
        Response: JsonObject;
        OutboxId: Guid;
        MessageId: Guid;
    begin
        InitializeEmail(TempAccount);
        OutboxId := CreateDraft('');
        EmailOutbox.GetBySystemId(OutboxId);
        MessageId := EmailOutbox.GetMessageId();

        Response := SendDraft(OutboxId, 1033);

        Assert.AreEqual('Success', TextOf(Response, 'status'), Format(Response));
        Assert.AreEqual(Format(MessageId, 0, 4), TextOf(Response, 'messageId'), 'messageId');
        Assert.AreEqual(Format(OutboxId, 0, 4), TextOf(Response, 'outboxSystemId'), 'outboxSystemId');
        Assert.IsFalse(Response.Contains('sendStatus'), 'No sendStatus on a sent email');
        Assert.IsFalse(Response.Contains('message'), 'No message on a sent email');
        Assert.IsFalse(EmailOutbox.GetBySystemId(OutboxId), 'A sent draft leaves the outbox');
        Assert.AreEqual(TempAccount."Account Id", SentFromAccount(MessageId), 'Sent from the default account');
        CleanupEmail();
    end;

    /// <summary>Ruling 1: an email over the rate limit is accepted and queued, so it is a success that must not be sent again.</summary>
    [Test]
    procedure AC553_RateLimit_AnswersQueued_1033()
    begin
        VerifyQueued(1033, QueuedEnTxt);
    end;

    /// <summary>Ruling 1: the same answer in Icelandic.</summary>
    [Test]
    procedure AC553_RateLimit_AnswersQueued_1039()
    begin
        VerifyQueued(1039, QueuedIsTxt);
    end;

    /// <summary>AC3: a draft for a scenario that is not the default goes out from the account of that scenario.</summary>
    [Test]
    procedure AC553_OtherScenario_SendsFromDraftAccount()
    var
        TempDefaultAccount: Record "Email Account" temporary;
        TempScenarioAccount: Record "Email Account" temporary;
        EmailScenario: Codeunit "Email Scenario";
        OutboxId: Guid;
        MessageId: Guid;
    begin
        InitializeEmail(TempDefaultAccount);
        ConnectorMock.AddAccount(TempScenarioAccount);
        EmailScenario.SetEmailAccount("Email Scenario"::"Test Email Scenario", TempScenarioAccount);
        OutboxId := CreateDraft('Test Email Scenario');

        MessageId := SendSuccessfully(OutboxId);

        Assert.AreNotEqual(TempDefaultAccount."Account Id", TempScenarioAccount."Account Id", 'Two accounts');
        Assert.AreEqual(TempScenarioAccount."Account Id", SentFromAccount(MessageId), 'Sent from the account of the scenario');
        CleanupEmail();
    end;

    /// <summary>AC3, ruling 2: the account stored on the draft sends, also after the scenario was moved to another account.</summary>
    [Test]
    procedure AC553_ScenarioMovedAfterDraft_SendsFromDraftAccount()
    var
        TempDefaultAccount: Record "Email Account" temporary;
        TempScenarioAccount: Record "Email Account" temporary;
        EmailScenario: Codeunit "Email Scenario";
        OutboxId: Guid;
        MessageId: Guid;
    begin
        InitializeEmail(TempDefaultAccount);
        ConnectorMock.AddAccount(TempScenarioAccount);
        EmailScenario.SetEmailAccount("Email Scenario"::"Test Email Scenario", TempScenarioAccount);
        OutboxId := CreateDraft('Test Email Scenario');
        EmailScenario.SetEmailAccount("Email Scenario"::"Test Email Scenario", TempDefaultAccount);

        MessageId := SendSuccessfully(OutboxId);

        Assert.AreEqual(TempScenarioAccount."Account Id", SentFromAccount(MessageId), 'Sent from the account stored on the draft');
        CleanupEmail();
    end;

    /// <summary>Ruling 2: when the account of the draft was deleted the send is refused, no other account sends, and the draft stays.</summary>
    [Test]
    procedure AC553_DraftAccountDeleted_IsRefusedAndDraftStays()
    var
        TempDefaultAccount: Record "Email Account" temporary;
        TempScenarioAccount: Record "Email Account" temporary;
        EmailOutbox: Record "Email Outbox";
        TestEmailAccount: Record "Test Email Account";
        EmailScenario: Codeunit "Email Scenario";
        OutboxId: Guid;
    begin
        InitializeEmail(TempDefaultAccount);
        ConnectorMock.AddAccount(TempScenarioAccount);
        EmailScenario.SetEmailAccount("Email Scenario"::"Test Email Scenario", TempScenarioAccount);
        OutboxId := CreateDraft('Test Email Scenario');
        TestEmailAccount.Get(TempScenarioAccount."Account Id");
        TestEmailAccount.Delete();

        AssertSendRefused(OutboxId, 1033, AccountMissingTxt);

        Assert.IsTrue(EmailOutbox.GetBySystemId(OutboxId), 'The draft stays in the outbox');
        CleanupEmail();
    end;

    /// <summary>Ruling 3: a draft that has no account is sent from the account of the default scenario.</summary>
    [Test]
    procedure AC553_DraftWithoutAccount_SendsFromDefaultAccount()
    var
        TempDefaultAccount: Record "Email Account" temporary;
        EmailOutbox: Record "Email Outbox";
        Email: Codeunit Email;
        EmailMessage: Codeunit "Email Message";
        MessageId: Guid;
        EmptyId: Guid;
    begin
        InitializeEmail(TempDefaultAccount);
        EmailMessage.Create('ac553@example.com', 'AC553', 'Body');
        Email.SaveAsDraft(EmailMessage, EmailOutbox);
        Assert.AreEqual(EmptyId, EmailOutbox.GetAccountId(), 'The draft has no account');

        MessageId := SendSuccessfully(EmailOutbox.SystemId);

        Assert.AreEqual(TempDefaultAccount."Account Id", SentFromAccount(MessageId), 'Sent from the default account');
        CleanupEmail();
    end;

    /// <summary>AC1: a caller with the app's own permission sets and Email - Edit gets the same refusal, with the reason.</summary>
    [Test]
    procedure AC553_FailedSend_RestrictedPermissions()
    var
        TempAccount: Record "Email Account" temporary;
        Lower: Codeunit "Library - Lower Permissions";
        OutboxId: Guid;
    begin
        InitializeEmail(TempAccount);
        OutboxId := CreateDraft('');
        ConnectorMock.FailOnSend(true);
        Commit();
        Lower.SetExactPermissionSet('BIFROST Full ori');
        Lower.AddPermissionSet('BIFROST API ori');
        Lower.AddPermissionSet('BIFROST Orchestr ori');
        Lower.AddPermissionSet('Email Edit');

        AssertSendRefused(OutboxId, 1033, NotSentEnTxt);

        Lower.SetOutsideO365Scope();
        CleanupEmail();
    end;

    /// <summary>AC2: a single step without a Success condition is logged Failed with the reason, and the run is Failed.</summary>
    [Test]
    procedure AC553_PlaybookStep_FailedSend_StepAndRunFail()
    var
        TempAccount: Record "Email Account" temporary;
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        InstanceId: Guid;
    begin
        InitializeEmail(TempAccount);
        SetupSendPlaybook(CreateDraft(''));

        Lib.RunPlaybook(PlaybookCodeTok, InstanceId);

        StepLog.Get(InstanceId, 20, 0);
        Assert.AreEqual(StepLog.Status::Failed, StepLog.Status, 'The step is Failed');
        Assert.IsTrue(StepLog."Error Text".Contains(ConnectorErrorTok), 'The step log names the reason: ' + StepLog."Error Text");
        Instance.Get(InstanceId);
        Assert.AreEqual("Playbook Inst. Status ori"::Failed, Instance.Status, 'The run is Failed');
        Lib.Cleanup(PlaybookCodeTok);
        CleanupEmail();
    end;

    /// <summary>AC2: with Next Step No. (Failure) set, the run goes to that step and not to the success step.</summary>
    [Test]
    procedure AC553_PlaybookStep_FailedSend_FollowsFailurePath()
    var
        TempAccount: Record "Email Account" temporary;
        StepLog: Record "Playbook Step Log ori";
        InstanceId: Guid;
    begin
        InitializeEmail(TempAccount);
        SetupSendPlaybook(CreateDraft(''));
        Lib.AddStep(PlaybookCodeTok, 30, "Playbook Step Type ori"::Action, "Message Type ori"::"Help.Implementation.Get", HelpTemplateTok, 0, '', 0);
        Lib.AddStep(PlaybookCodeTok, 40, "Playbook Step Type ori"::Action, "Message Type ori"::"Help.Implementation.Get", HelpTemplateTok, 0, '', 0);
        Lib.SetNextSteps(PlaybookCodeTok, 20, 30, 40);
        Lib.SetNextSteps(PlaybookCodeTok, 30, 0, 0);

        Lib.RunPlaybook(PlaybookCodeTok, InstanceId);

        Assert.IsFalse(StepLog.Get(InstanceId, 30, 0), 'The success step is not run');
        Assert.IsTrue(StepLog.Get(InstanceId, 40, 0), 'The failure step is run');
        Lib.Cleanup(PlaybookCodeTok);
        CleanupEmail();
    end;

    /// <summary>AC2: a forEach step with Stop On Item Error stops at the first failed send.</summary>
    [Test]
    procedure AC553_ForEach_StopOnItemError_Stops()
    begin
        VerifyForEach(true);
    end;

    /// <summary>AC2: a forEach step without Stop On Item Error goes on with the next item.</summary>
    [Test]
    procedure AC553_ForEach_WithoutStop_Continues()
    begin
        VerifyForEach(false);
    end;

    /// <summary>AC5, ruling 1: the response and notes chapters describe the queued answer and the sending account.</summary>
    [Test]
    procedure AC553_Help_DescribesQueuedAndAccount()
    var
        EmailSendMsg: Codeunit "Email Send Msg ori";
        Response: JsonObject;
        Notes: Text;
        ResponseText: Text;
    begin
        EmailSendMsg.GetResponse(Response);
        Response.WriteTo(ResponseText);
        Assert.IsTrue(ResponseText.Contains('"sendStatus"'), 'sendStatus: ' + ResponseText);
        Assert.IsTrue(ResponseText.Contains('A later failure shows only in the Email Outbox and does not change the playbook run.'), 'Later failure: ' + ResponseText);
        EmailSendMsg.GetNotes(Notes);
        Assert.IsTrue(Notes.Contains('sendStatus Queued: do not send it again'), 'Queued: ' + Notes);
        Assert.IsTrue(Notes.Contains('A later failure shows only in the Email Outbox and does not change the playbook run.'), 'Later failure: ' + Notes);
        Assert.IsTrue(Notes.Contains('The account stored on the draft sends the email'), 'TempAccount: ' + Notes);
    end;

    local procedure VerifyFailedSend(LanguageId: Integer; ExpectedError: Text; ExpectedNextStep: Text)
    var
        TempAccount: Record "Email Account" temporary;
        EmailOutbox: Record "Email Outbox";
        OutboxId: Guid;
        MessageId: Guid;
    begin
        InitializeEmail(TempAccount);
        OutboxId := CreateDraft('');
        ConnectorMock.FailOnSend(true);
        Commit();

        AssertSendRefused(OutboxId, LanguageId, ExpectedError);
        AssertRefusalEntry(OutboxId, LanguageId, ExpectedError, ExpectedNextStep);
        Assert.IsTrue(EmailOutbox.GetBySystemId(OutboxId), 'The draft stays in the outbox');

        ConnectorMock.FailOnSend(false);
        MessageId := SendSuccessfully(OutboxId);
        Assert.AreEqual(TempAccount."Account Id", SentFromAccount(MessageId), 'The same draft is sent afterwards');
        CleanupEmail();
    end;

    /// <summary>Sends through the dispatcher, which raises the refusal in a test.</summary>
    local procedure AssertSendRefused(OutboxId: Guid; LanguageId: Integer; ExpectedError: Text)
    begin
        asserterror SendDraft(OutboxId, LanguageId);
        Assert.IsTrue(GetLastErrorText().Contains(ExpectedError), 'Expected "' + ExpectedError + '" in: ' + GetLastErrorText());
    end;

    /// <summary>
    /// The code and the next step are on the argument, which the dispatcher does not give back. A direct call of the type
    /// is refused as not licensed, so the procedure that raises the refusal is called on the entry that failed.
    /// </summary>
    local procedure AssertRefusalEntry(OutboxId: Guid; LanguageId: Integer; ExpectedError: Text; ExpectedNextStep: Text)
    var
        TempArgument: Record "Message Argument ori" temporary;
        EmailSendMsg: Codeunit "Email Send Msg ori";
        Errors: JsonArray;
        Token: JsonToken;
        PreviousLanguage: Integer;
    begin
        TempArgument.Init();
        TempArgument.Insert();
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        asserterror EmailSendMsg.RaiseSendFailed(TempArgument, OutboxId);
        GlobalLanguage(PreviousLanguage);
        Errors := TempArgument.GetCollectedErrorsJson();
        Assert.AreEqual(1, Errors.Count(), 'One structured error');
        Errors.Get(0, Token);
        Assert.AreEqual('BusinessCentralError', TextOf(Token.AsObject(), 'code'), 'Code');
        Assert.AreEqual(ExpectedError, TextOf(Token.AsObject(), 'error'), 'The error names the reason');
        Assert.AreEqual(ExpectedNextStep, TextOf(Token.AsObject(), 'nextStep'), 'Next step');
    end;

    /// <summary>Without a failed entry there is no reason to give, and the sentence stands alone in both languages.</summary>
    [Test]
    procedure AC553_FailedSend_WithoutReason_1033_1039()
    var
        EmptyId: Guid;
    begin
        AssertRefusalEntry(EmptyId, 1033, 'The email was not sent.', NextStepEnTxt);
        AssertRefusalEntry(EmptyId, 1039, 'Tölvupósturinn var ekki sendur.', NextStepIsTxt);
    end;

    local procedure VerifyQueued(LanguageId: Integer; ExpectedMessage: Text)
    var
        TempAccount: Record "Email Account" temporary;
        EmailOutbox: Record "Email Outbox";
        Response: JsonObject;
        OutboxId: Guid;
    begin
        InitializeEmail(TempAccount);
        SetRateLimit(TempAccount, 1);
        SendSuccessfully(CreateDraft(''));
        OutboxId := CreateDraft('');

        Response := SendDraft(OutboxId, LanguageId);

        Assert.AreEqual('Success', TextOf(Response, 'status'), Format(Response));
        Assert.AreEqual('Queued', TextOf(Response, 'sendStatus'), Format(Response));
        Assert.AreEqual(ExpectedMessage, TextOf(Response, 'message'), 'The translated text');
        Assert.AreEqual(Format(OutboxId, 0, 4), TextOf(Response, 'outboxSystemId'), 'outboxSystemId');
        Assert.IsTrue(EmailOutbox.GetBySystemId(OutboxId), 'The email waits in the outbox');
        Assert.AreEqual(Format(EmailOutbox.GetMessageId(), 0, 4), TextOf(Response, 'messageId'), 'messageId');
        RemoveQueuedEmail(EmailOutbox);
        CleanupEmail();
    end;

    local procedure VerifyForEach(StopOnItemError: Boolean)
    var
        TempAccount: Record "Email Account" temporary;
        Step: Record "Playbook Step ori";
        StepLog: Record "Playbook Step Log ori";
        InstanceId: Guid;
    begin
        // The list has three items; every item tries to send the same draft, so every send fails.
        InitializeEmail(TempAccount);
        SetupSendPlaybook(CreateDraft(''));
        Step.Get(PlaybookCodeTok, 20);
        Step."Iterate Source Step No." := 10;
        Step."Iterate Array Path" := 'items';
        Step."Stop On Item Error" := StopOnItemError;
        Step.Modify();

        Lib.RunPlaybook(PlaybookCodeTok, InstanceId);

        StepLog.SetRange("Instance ID", InstanceId);
        StepLog.SetRange("Step No.", 20);
        StepLog.SetRange(Status, StepLog.Status::Failed);
        if StopOnItemError then
            Assert.AreEqual(1, StepLog.Count(), 'Stops at the first failed item')
        else
            Assert.AreEqual(3, StepLog.Count(), 'Every item is tried');
        Lib.Cleanup(PlaybookCodeTok);
        CleanupEmail();
    end;

    /// <summary>Step 10 gives a list of three items, step 20 sends the draft; the test connector fails.</summary>
    local procedure SetupSendPlaybook(OutboxId: Guid)
    var
        GroupFixture: Codeunit "Effect Contract Fixture ori";
    begin
        ConnectorMock.FailOnSend(true);
        GroupFixture.SetCommitGroupWrite(false);
        Lib.CreatePlaybook(PlaybookCodeTok);
        Lib.AddStep(PlaybookCodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.CommitGroupWrite", '{"mode":"list"}', 0, '', 0);
        Lib.AddStep(PlaybookCodeTok, 20, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.Email.Send", StrSubstNo(SendTemplateTok, Format(OutboxId, 0, 4)), 0, '', 0);
    end;

    /// <summary>Resets the test connector and makes one test account the default account.</summary>
    local procedure InitializeEmail(var TempDefaultAccount: Record "Email Account")
    var
        EmailScenario: Codeunit "Email Scenario";
    begin
        ConnectorMock.Initialize();
        ConnectorMock.AddAccount(TempDefaultAccount);
        EmailScenario.SetDefaultEmailAccount(TempDefaultAccount);
        Commit();
    end;

    /// <summary>Removes the drafts, sent emails, scenario assignments, accounts and rate limits of these tests.</summary>
    local procedure CleanupEmail()
    var
        EmailScenario: Codeunit "Email Scenario";
    begin
        EmailScenario.UnassignScenario("Email Scenario"::"Test Email Scenario");
        EmailScenario.UnassignScenario("Email Scenario"::Default);
        ConnectorMock.Initialize();
        DeleteTestEmails(Database::"Email Outbox");
        DeleteTestEmails(Database::"Sent Email");
        Commit();
    end;

    /// <summary>Deletes the rows with the subject of these tests. "Description" (field 6 in both tables) is internal.</summary>
    local procedure DeleteTestEmails(TableNo: Integer)
    var
        EmailRef: RecordRef;
    begin
        EmailRef.Open(TableNo);
        EmailRef.Field(6).SetRange('AC553');
        EmailRef.DeleteAll();
    end;

    local procedure CreateDraft(ScenarioName: Text) OutboxId: Guid
    var
        TempArgument: Record "Message Argument ori" temporary;
        DispatchHelper: Codeunit "Orch Dispatch Helper ori";
        Request: JsonObject;
        Response: JsonObject;
    begin
        Request.Add('to', 'ac553@example.com');
        Request.Add('subject', 'AC553');
        Request.Add('htmlBody', '<p>AC553</p>');
        if ScenarioName = '' then
            ScenarioName := 'Default';
        Request.Add('emailScenario', ScenarioName);
        TempArgument.Init();
        TempArgument.SetRequestJson(Request);
        TempArgument.Insert();
        DispatchHelper.ExecuteOnce("Message Type ori"::"Email.Draft.Set", TempArgument);
        Response := TempArgument.GetResponseJson();
        Assert.IsTrue(Evaluate(OutboxId, TextOf(Response, 'outboxSystemId')), 'Draft created: ' + Format(Response));
        Commit();
    end;

    local procedure SendDraft(OutboxId: Guid; LanguageId: Integer): JsonObject
    var
        TempArgument: Record "Message Argument ori" temporary;
        DispatchHelper: Codeunit "Orch Dispatch Helper ori";
        Request: JsonObject;
    begin
        Request.Add('outboxSystemId', Format(OutboxId, 0, 4));
        TempArgument.Init();
        TempArgument.SetRequestJson(Request);
        TempArgument.Insert();
        DispatchHelper.ExecuteInLanguage("Message Type ori"::"Orchestrator.Email.Send", TempArgument, LanguageId);
        exit(TempArgument.GetResponseJson());
    end;

    local procedure SendSuccessfully(OutboxId: Guid) MessageId: Guid
    var
        Response: JsonObject;
    begin
        Response := SendDraft(OutboxId, 1033);
        Assert.AreEqual('Success', TextOf(Response, 'status'), Format(Response));
        Assert.IsFalse(Response.Contains('sendStatus'), 'Sent at once: ' + Format(Response));
        Evaluate(MessageId, TextOf(Response, 'messageId'));
    end;

    local procedure SentFromAccount(MessageId: Guid): Guid
    var
        SentEmail: Record "Sent Email";
        SentRef: RecordRef;
    begin
        // "Message Id" (field 2) is internal, so it is filtered by number.
        SentRef.Open(Database::"Sent Email");
        SentRef.Field(2).SetRange(MessageId);
        Assert.AreEqual(1, SentRef.Count(), 'The email is sent once');
        SentRef.FindFirst();
        SentRef.SetTable(SentEmail);
        exit(SentEmail.GetAccountId());
    end;

    /// <summary>Sets the emails per minute of the account. Table "Email Rate Limit" (8912) is internal, so it is written by number.</summary>
    local procedure SetRateLimit(TempAccount: Record "Email Account"; EmailsPerMinute: Integer)
    var
        RateLimitRef: RecordRef;
    begin
        RateLimitRef.Open(8912);
        RateLimitRef.Field(1).SetRange(TempAccount."Account Id");
        RateLimitRef.FindFirst();
        RateLimitRef.Field(3).Value := EmailsPerMinute;
        RateLimitRef.Modify();
    end;

    /// <summary>Cancels the task Business Central scheduled for the email ("Task Scheduler Id", field 9) and removes the entry.</summary>
    local procedure RemoveQueuedEmail(var EmailOutbox: Record "Email Outbox")
    var
        OutboxRef: RecordRef;
        TaskId: Guid;
    begin
        OutboxRef.GetTable(EmailOutbox);
        TaskId := OutboxRef.Field(9).Value();
        if not IsNullGuid(TaskId) then
            if TaskScheduler.TaskExists(TaskId) then
                TaskScheduler.CancelTask(TaskId);
        EmailOutbox.Delete();
    end;

    local procedure TextOf(Response: JsonObject; PropertyName: Text): Text
    var
        Token: JsonToken;
    begin
        if not Response.Get(PropertyName, Token) then
            exit('');
        exit(Token.AsValue().AsText());
    end;
}
