namespace Origo.Bifrost.Orchestrator.Test;

using Microsoft.CRM.Team;
using Microsoft.Foundation.UOM;
using Microsoft.Sales.Customer;
using Microsoft.Sales.History;
using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.Email;
using System.Security.AccessControl;
using System.Security.User;
using System.TestLibraries.Email;
using System.TestLibraries.Utilities;
using System.Text;

/// <summary>
/// Issue #109: the worked examples of Help.Orchestrator.Get are built step by step and verified. Examples 1 and 2 verify
/// with no findings in 1033 and 1039; example 3, the anti-pattern, verifies with exactly the UnsafeForEachWrite warning.
/// The help carries the base64 of every template and the chapters the issue asks for.
/// </summary>
codeunit 96436 "Playbook Example Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        TempDefaultEmailAccount: Record "Email Account" temporary;
        TempMockEmailAccount: Record "Email Account" temporary;
        TempMockConnectorSetup: Record "Test Email Connector Setup" temporary;
        Assert: Codeunit "Library Assert";
        Examples: Codeunit "Playbook Example Library ori";
        Lib: Codeunit "Playbook Test Library ori";
        CreditCodeTok: Label 'CREDIT-CTRL', Locked = true;
        ReportCodeTok: Label 'OVERDUE-REPORT', Locked = true;
        AntiPatternCodeTok: Label 'CUST-BLOCK-ALL', Locked = true;
        PostingAuditCodeTok: Label 'POSTING-AUDIT', Locked = true;
        CheckAnsweredNoTok: Label 'Check answered no.', Locked = true;
        ListCodeTok: Label 'LINE-LIST', Locked = true;
        LookupCodeTok: Label 'LINE-LOOKUP', Locked = true;
        ShipmentNoTok: Label 'T427SHPT', Locked = true;
        OwnedChatIdTok: Label '135135135', Locked = true;
        RecipientCodeTok: Label 'RECIPIENT-466', Locked = true;
        RecipientSubjectTok: Label 'T466 recipient draft', Locked = true;
        SetupNameTok: Label 'setup466', Locked = true;
        ContactNameTok: Label 'contact466', Locked = true;
        SalespersonNameTok: Label 'sales466', Locked = true;
        SenderNameTok: Label 'sender466', Locked = true;
        SalespersonCodeTok: Label 'T466', Locked = true;
        SendSubjectTok: Label 'T536 send rights draft', Locked = true;
        SendOthersSetTok: Label 'BIFROST EmailSnd ori', Locked = true;
        SuperTok: Label 'SUPER', Locked = true;
        SuperDataTok: Label 'SUPER (DATA)', Locked = true;
        OtherCompanyTok: Label 'T536 OTHER COMPANY', Locked = true;
        NotCreatorTxt: Label 'Only the user who created the draft, or a user with the permission set BIFROST EmailSnd ori, can send it.', Locked = true;
        NotCreatorIsTxt: Label 'Aðeins notandinn sem stofnaði drögin, eða notandi með heimildasamstæðuna BIFROST EmailSnd ori, getur sent þau.', Locked = true;
        HadDefaultEmailAccount: Boolean;
        HadMockConnectorSetup: Boolean;
        HadOwnedChatSetup: Boolean;
        OriginalChatId: Text[50];
        UnsafeStartTxt: Label 'Step 40 (Data.Records.Set) writes for every item of an array that an earlier forEach Check step 30 decides on', Locked = true;
        UnsafeStartIsTxt: Label 'Skref 40 (Data.Records.Set) skrifar fyrir öll atriði fylkis sem forEach-athugunarskref 30 á undan tekur ákvörðun um', Locked = true;

    [Test]
    procedure Example1_PerRecordDecisionThenWrite_VerifiesClean()
    begin
        VerifyCreditControlClean(1033);
    end;

    [Test]
    procedure Example1_PerRecordDecisionThenWrite_VerifiesClean_Icelandic()
    begin
        VerifyCreditControlClean(1039);
    end;

    [Test]
    procedure Example2_ReadOnlyReport_VerifiesClean()
    begin
        VerifyReportClean(1033);
    end;

    [Test]
    procedure Example2_ReadOnlyReport_VerifiesClean_Icelandic()
    begin
        VerifyReportClean(1039);
    end;

    [Test]
    procedure Example3_AntiPattern_WarnsExactlyOnce()
    begin
        VerifyAntiPattern(1033, UnsafeStartTxt);
    end;

    [Test]
    procedure Example3_AntiPattern_WarnsExactlyOnce_Icelandic()
    begin
        VerifyAntiPattern(1039, UnsafeStartIsTxt);
    end;

    [Test]
    procedure Example1_WithEveryStepDisabled_StillVerifiesWithoutErrors()
    var
        Verify: Codeunit "Playbook Verify ori";
        Findings: JsonArray;
        StepNos: List of [Integer];
        StepNo: Integer;
    begin
        // [SCENARIO] The build order of the help: create every step disabled, then verify
        Examples.BuildCreditControl(CreditCodeTok, 30);
        StepNos := StepNumbers();
        foreach StepNo in StepNos do
            Lib.SetStepDisabled(CreditCodeTok, StepNo, true);

        Verify.GetFindings(CreditCodeTok, Findings);

        Assert.AreEqual(0, Verify.CountFindings(Findings, 'error'), 'No errors with every step disabled');
        Lib.Cleanup(CreditCodeTok);
    end;

    [Test]
    procedure Help_CarriesTheWorkflowTheExamplesAndTheRules()
    var
        HelpMgt: Codeunit "Help ori";
        HelpText: Text;
    begin
        // [SCENARIO] AC1, AC2 and AC5: the chapter, the examples, the anti-pattern label and the new rules are in the help
        HelpText := HelpMgt.GetOverview();

        AssertContains(HelpText, '## Building a playbook safely');
        AssertContains(HelpText, '## Worked Playbook Examples');
        AssertContains(HelpText, '### Example 1');
        AssertContains(HelpText, '### Example 2');
        AssertContains(HelpText, '### Example 3');
        AssertContains(HelpText, '**Do not build this.**');
        AssertContains(HelpText, 'Create the header and the steps with every step `Disabled = true`');
        AssertContains(HelpText, '`describe_message_type`');
        AssertContains(HelpText, '`Bifrost Language Model ori`');
        AssertContains(HelpText, 'Enable the write steps one at a time');
        AssertContains(HelpText, '"SkipIfStepFailed": 30');
        AssertContains(HelpText, '"SkipIfStepFailed": 0');
        AssertContains(HelpText, '"ExcludeFromRunStatus": true');
        AssertContains(HelpText, '**Build with every step disabled.**');
        AssertContains(HelpText, '**Verify before every run, and before every schedule.**');
        AssertContains(HelpText, '**Never write in a forEach without a per-record gate.**');
        AssertContains(HelpText, '**Check that every message type and every role code you name exists.**');
        AssertContains(HelpText, 'read "Building a playbook safely"');
        Assert.IsTrue(HelpText.IndexOf('## Building a playbook safely') < HelpText.IndexOf('## Message Types ('), 'The chapter comes before the message type table');
        Assert.IsTrue(HelpText.IndexOf('**I need to...**') < HelpText.IndexOf('## Building a playbook safely'), 'The chapter comes after the Quick Decision Tree');
    end;

    [Test]
    procedure Help_CarriesTheBase64OfEveryExampleTemplate()
    var
        HelpMgt: Codeunit "Help ori";
        HelpText: Text;
    begin
        // [SCENARIO] The help is copy-pasteable: the base64 it prints is the base64 of the templates this test builds
        HelpText := HelpMgt.GetOverview();

        AssertContains(HelpText, ToBase64(Examples.CreditReadTemplate()));
        AssertContains(HelpText, ToBase64(Examples.CreditDecideTemplate()));
        AssertContains(HelpText, ToBase64(Examples.CreditBlockTemplate()));
        AssertContains(HelpText, ToBase64(Examples.CreditNoticeTemplate()));
        AssertContains(HelpText, ToBase64(Examples.ReportReadTemplate()));
        AssertContains(HelpText, ToBase64(Examples.ReportNoticeTemplate()));
        AssertContains(HelpText, ToBase64(Examples.PostingAuditReadTemplate()));
        AssertContains(HelpText, ToBase64(Examples.PostingAuditAskTemplate()));
        AssertContains(HelpText, ToBase64(Examples.PostingAuditNoticeTemplate()));
        // The decoded templates are printed beside them
        AssertContains(HelpText, Examples.CreditDecideTemplate());
        AssertContains(HelpText, Examples.CreditBlockTemplate());
        AssertContains(HelpText, Examples.ReportReadTemplate());
        AssertContains(HelpText, Examples.PostingAuditReadTemplate());
        AssertContains(HelpText, Examples.PostingAuditAskTemplate());
        AssertContains(Examples.PostingAuditAskTemplate(), 'posting sales invoices');
        AssertContains(Examples.PostingAuditAskTemplate(), 'Check the posting groups, the VAT business posting group, the payment terms');
        AssertContains(Examples.PostingAuditAskTemplate(), 'the posting groups have their accounts filled');
        AssertContains(Examples.PostingAuditAskTemplate(), 'list each problem with the field name');
        AssertContains(Examples.PostingAuditAskTemplate(), '"subject":{"table":"Customer","systemId":"@_current.id"}');
        AssertContains(HelpText, Examples.PostingAuditNoticeTemplate());
    end;

    [Test]
    procedure Example4_PostingAudit_VerifiesForTheInstalledAskType()
    begin
        VerifyPostingAudit(1033);
    end;

    [Test]
    procedure Example4_PostingAudit_VerifiesForTheInstalledAskType_Icelandic()
    begin
        VerifyPostingAudit(1039);
    end;

    [Test]
    procedure Example4_AskTemplateRaisesNoneOfTheAskWarnings()
    var
        Step: Record "Playbook Step ori";
        Checks: Codeunit "Playbook Verify Step ori";
        TemplateChecks: Codeunit "Playbook Verify Template ori";
        Verify: Codeunit "Playbook Verify ori";
        TemplateJson: JsonObject;
        Findings: JsonArray;
        Token: JsonToken;
    begin
        // [SCENARIO] #135 AC04: take, responseSchema and no includeTrace, proved even when Ask is not installed
        Verify.SetTestAskType('');
        Examples.BuildPostingAudit(PostingAuditCodeTok);
        Step.Get(PostingAuditCodeTok, 30);
        Checks.CheckAskForEach(Step, 'LLM.Prompt.Ask', Findings);
        Assert.AreEqual(0, Findings.Count(), 'take on step 10 bounds the Ask forEach');
        Assert.IsTrue(TemplateJson.ReadFrom(Step.GetRequestTemplate()), 'Step 30 template is JSON');
        TemplateChecks.CheckAskTemplate(Step, 'LLM.Prompt.Ask', TemplateJson, Findings);
        Assert.AreEqual(0, Findings.Count(), 'Schema is present and includeTrace is absent');
        Assert.IsTrue(TemplateJson.Contains('responseSchema'), 'responseSchema');
        Assert.IsFalse(TemplateJson.Contains('includeTrace'), 'includeTrace');
        Assert.IsFalse(TemplateJson.Contains('roleCode'), 'roleCode is omitted');
        Step.Get(PostingAuditCodeTok, 10);
        Assert.IsTrue(TemplateJson.ReadFrom(Step.GetRequestTemplate()), 'Step 10 template is JSON');
        Assert.IsTrue(TemplateJson.Contains('take'), 'take');

        Verify.GetFindings(PostingAuditCodeTok, Findings);
        foreach Token in Findings do
            AssertAskWarningAbsent(Token.AsObject());
        Lib.Cleanup(PostingAuditCodeTok);
        Verify.SetTestAskType('');
    end;

    [Test]
    procedure Help_CarriesThePostingAuditExample()
    var
        HelpMgt: Codeunit "Help ori";
        HelpText: Text;
    begin
        // [SCENARIO] #135 AC01, AC06 and AC07: the chapter, the why-text and the run guidance
        HelpText := HelpMgt.GetOverview();

        Assert.IsFalse(HelpText.Contains('Three complete playbooks'), 'The intro must not count the playbooks');
        AssertContains(HelpText, '### Example 4');
        AssertContains(HelpText, 'POSTING-AUDIT');
        AssertContains(HelpText, '`roleCode` is optional');
        AssertContains(HelpText, 'LanguageModelRoleNotFound');
        AssertContains(HelpText, 'cost grows with the customers read in step 10');
        AssertContains(HelpText, 'Summary Paths on a forEach holds only the last item');
        AssertContains(HelpText, '_steps.30.items');
        AssertContains(HelpText, 'external caller of `Orchestrator.Playbook.Run`');
        AssertContains(HelpText, 'Orchestrator.Playbook.Enqueue');
        AssertContains(HelpText, 'Run Now');
        Assert.IsTrue(HelpText.IndexOf('### Example 3') < HelpText.IndexOf('### Example 4'), 'Example 4 follows example 3');
        Assert.IsTrue(HelpText.IndexOf('### Example 4') < HelpText.IndexOf('### A decision that needs judgement'), 'Example 4 stays with the worked examples');
    end;

    [Test]
    procedure Example4_RunRecordsPassFailUnknownAndErrorThenAllPassNotice()
    var
        Instance: Record "Playbook Instance ori";
        Fixture: Codeunit "Posting Audit Ask Msg ori";
        Workspace: Codeunit "Playbook Workspace ori";
        MixedInstanceId: Guid;
        PreviousLanguage: Integer;
        PassInstanceId: Guid;
        Succeeded: Text;
        CheckFailed: Text;
        Errored: Text;
        FailFindings: Text;
        UnknownFindings: Text;
        PassNotice: Text;
        SawPass: Boolean;
        SawFail: Boolean;
        SawUnknown: Boolean;
        SawError: Boolean;
    begin
        // [SCENARIO] #135 AC05: one customer each of pass, fail, unknown and Error, then an all-pass notice
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        Fixture.Reset();
        DeleteOwnedCustomers();
        InsertOwnedCustomers();
        SetOwnedChatId();
        Examples.BuildPostingAudit(PostingAuditCodeTok);
        ReplaceAskStepWithFixture();

        Lib.RunPlaybook(PostingAuditCodeTok, MixedInstanceId);
        Assert.IsTrue(Workspace.GetValue('_steps.30.items.succeeded', Succeeded), 'succeeded is present');
        Assert.IsTrue(Workspace.GetValue('_steps.30.items.checkFailed', CheckFailed), 'checkFailed is present');
        Assert.IsTrue(Workspace.GetValue('_steps.30.items.errored', Errored), 'errored is present');
        ReadCustomerOutcomes(MixedInstanceId, SawPass, SawFail, SawUnknown, SawError, FailFindings, UnknownFindings);
        Instance.Get(MixedInstanceId);
        Assert.AreEqual("Playbook Inst. Status ori"::Failed, Instance.Status, 'The errored customer fails the run');

        Fixture.SetAllPass(true);
        Lib.RunPlaybook(PostingAuditCodeTok, PassInstanceId);
        PassNotice := NoticeRequest(PassInstanceId);
        Instance.Get(PassInstanceId);
        Assert.AreEqual("Playbook Inst. Status ori"::Completed, Instance.Status, 'An all-pass run completes; the excluded notice does not fail it');

        RestoreOwnedChatId();
        DeleteOwnedCustomers();
        Lib.Cleanup(PostingAuditCodeTok);
        Fixture.Reset();
        GlobalLanguage(PreviousLanguage);

        Assert.AreEqual('1', Succeeded, 'items.succeeded');
        Assert.AreEqual('2', CheckFailed, 'items.checkFailed');
        Assert.AreEqual('1', Errored, 'items.errored');
        Assert.IsTrue(SawPass and SawFail and SawUnknown and SawError, 'One customer of each answer');
        Assert.IsTrue(FailFindings.Contains('Payment Terms Code'), 'Fail findings name the field');
        Assert.IsTrue(UnknownFindings.Contains('Gen. Bus. Posting Group'), 'Unknown findings name the field');
        Assert.IsTrue(PassNotice.Contains('Posting audit finished'), 'The notice was resolved');
        Assert.IsFalse(PassNotice.Contains('@'), 'No literal @ remains in the notice');
    end;

    [Test]
    procedure Help_ListsEveryFindingCodeOfVerify()
    var
        HelpMgt: Codeunit "Help ori";
        HelpText: Text;
        FindingCode: Text;
        Codes: List of [Text];
    begin
        HelpText := HelpMgt.GetOverview();
        Codes.AddRange('MessageTypeUnavailable', 'LanguageModelRoleNotFound', 'TemplateNotJson', 'StepReferenceNotFound', 'StepReferenceNotEarlier',
            'CheckWithoutSuccessCondition', 'NextStepNotFound', 'IterateSourceInvalid', 'InvalidSkipGate', 'ScheduledWithErrors',
            'UnsafeForEachWrite', 'ActionWithoutSuccessCondition', 'ForEachSourceUnguarded', 'UnknownFieldReference');
        foreach FindingCode in Codes do
            AssertContains(HelpText, '`' + FindingCode + '`');
    end;

    [Test]
    procedure Scenario_427_AC1_HelpListExampleImportsAndRunsUnchanged()
    begin
        VerifyListExample(1033);
    end;

    [Test]
    procedure Scenario_427_AC1_HelpListExampleImportsAndRunsUnchanged_Icelandic()
    begin
        VerifyListExample(1039);
    end;

    [Test]
    procedure Scenario_427_ListExampleStopsOnShipmentWithoutItemLines()
    var
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
    begin
        // [SCENARIO] #427 refusal path: a shipment without item lines fails the first step, and no empty list is passed on
        CreateShipment(false);
        ImportListExample();

        RunListExample();

        Instance.SetRange("Playbook Code", ListCodeTok);
        Assert.IsTrue(Instance.FindFirst(), 'The playbook ran');
        StepLog.SetRange("Instance ID", Instance.ID);
        StepLog.SetRange("Step No.", 30);
        Assert.IsTrue(StepLog.IsEmpty(), 'Step 30 must not run without lines');
        Lib.Cleanup(ListCodeTok);
        DeleteShipment();
    end;

    [Test]
    procedure Scenario_427_HelpJoinTwoListsWorkaroundWorks()
    var
        Lines: JsonArray;
    begin
        // [SCENARIO] #427: steps 24 and 26, built as the help describes them, join the lists of steps 20 and 22
        CreateShipment(true);
        ImportListExample();
        AddTransformStep(22, 10, 'result');
        AddMapping(22, 10000, 'quantity', 'fields.Quantity', "Transform Operation ori"::Copy, '', '');
        AddTransformStep(24, 0, '');
        SetTemplate(24, '{"text":"@20.result@22.result"}');
        Lib.SetResultLogPaths(ListCodeTok, 24, 'joined');
        AddMapping(24, 10000, 'joined', 'text', "Transform Operation ori"::"Replace Text", '][', ',');
        AddTransformStep(26, 0, '');
        Lib.SetResultLogPaths(ListCodeTok, 26, 'lines');
        AddMapping(26, 10000, 'lines', '@24.joined', "Transform Operation ori"::"Parse JSON", '', '');
        Lib.SetNextSteps(ListCodeTok, 20, 22, 0);
        Lib.SetNextSteps(ListCodeTok, 22, 24, 0);
        Lib.SetNextSteps(ListCodeTok, 24, 26, 0);
        Lib.SetNextSteps(ListCodeTok, 26, 30, 0);
        SetTemplate(30, '{"initialRequest":{"lines":"@26.lines"}}');

        RunListExample();

        Lines := SentLines();
        Assert.AreEqual(4, Lines.Count(), 'Two lists of two rows are joined into one');
        Lib.Cleanup(ListCodeTok);
        DeleteShipment();
    end;

    [Test]
    procedure Scenario_427_HelpLeadsToTheListSectionAndNamesEveryOperation()
    var
        HelpMgt: Codeunit "Help ori";
        HelpGet: Codeunit "Help Get Impl ori";
        Operation: Enum "Transform Operation ori";
        PreviousLanguage: Integer;
        LanguageId: Integer;
        Overview: Text;
        Section: Text;
        Limits: Text;
        Word: Text;
        OperationName: Text;
    begin
        // [SCENARIO] #427 change 4 and 5: navigation, the words list, array, lines and document, and the operation set
        PreviousLanguage := GlobalLanguage();
        foreach LanguageId in ListLanguages() do begin
            GlobalLanguage(LanguageId);
            Overview := HelpMgt.GetOverview();
            AssertContains(Overview, 'read "Build a list for a later step" below');
            Section := ListSection(Overview);
            foreach Word in ListWords(1033) do
                Assert.IsTrue(Section.ToLower().Contains(Word), 'The section must use the word ' + Word);
            AssertContains(Section, 'no message call per line');
            AssertContains(Section, '@40.@_iter.unit');
            Limits := CopyStr(Section, StrPos(Section, '### What a Transform cannot do'));
            foreach OperationName in Operation.Names() do
                AssertContains(Limits, OperationName);
            foreach Word in ListWords(LanguageId) do
                Assert.IsTrue(HelpGet.GetKeywords().Contains(Word), 'The catalogue keywords must contain ' + Word);
        end;
        GlobalLanguage(PreviousLanguage);
    end;

    [Test]
    procedure Scenario_427_RestrictedViewerReadsTheListSection()
    var
        TempArgument: Record "Message Argument ori" temporary;
        DispatchHelper: Codeunit "Orch Dispatch Helper ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        ResponseText: Text;
    begin
        // [SCENARIO] #427: a restricted playbook viewer reads the section through Help.Orchestrator.Get
        CreateRequest(TempArgument, '{}');
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetExactPermissionSet('LOGIN');
        LowerPermissions.AddPermissionSet('BIFROST Read ori');
        LowerPermissions.AddPermissionSet('BIFROST PlaybVw ori');

        DispatchHelper.Execute("Message Type ori"::"Help.Orchestrator.Get", TempArgument);
        LowerPermissions.StopLoggingNAVPermissions();

        TempArgument.GetResponseJson().WriteTo(ResponseText);
        AssertContains(ResponseText, '## Build a list for a later step');
        AssertContains(ResponseText, '### E-mail recipients');
    end;

    [Test]
    procedure Scenario_466_HelpNamesTheUserSetupAddressAsRecipient()
    var
        HelpMgt: Codeunit "Help ori";
        LanguageId: Integer;
        PreviousLanguage: Integer;
        Overview: Text;
        Recipients: Text;
    begin
        // [SCENARIO] #466 AC1 and AC3: the reference tables, the recipients text and no salesperson address as recipient
        PreviousLanguage := GlobalLanguage();
        foreach LanguageId in ListLanguages() do begin
            GlobalLanguage(LanguageId);
            Overview := HelpMgt.GetOverview();
            AssertContains(Overview, '| `"@_who.userSetup.email"` →');
            AssertContains(Overview, '| `_who.userSetup.email` |');
            AssertContains(Overview, 'not Bifrost User Setup');
            AssertContains(Overview, '| `_who.user.contactEmail` |');
            AssertContains(Overview, 'Salesperson email. Can be empty');
            AssertContains(Overview, '`userSetup` is null when the user has no row');
            Assert.IsFalse(Overview.Contains('@_who.salesperson.email'), 'No example uses the salesperson address');

            Recipients := CopyStr(Overview, StrPos(Overview, '### E-mail recipients'));
            Recipients := CopyStr(Recipients, 1, StrPos(Recipients, '## Data Reference'));
            AssertContains(Recipients, '"to": "@_who.userSetup.email"');
            AssertContains(Recipients, 'the user the playbook runs as');
            AssertContains(Recipients, 'shared mailbox');
            AssertContains(Recipients, '`_who.userSetup.email` `Exists`');
            AssertContains(Recipients, 'Unresolved workspace reference');
            AssertContains(Recipients, '`MissingParameter` for `to`');
        end;
        GlobalLanguage(PreviousLanguage);
    end;

    [Test]
    procedure Scenario_466_PreviewReturnsTheThreeAddressesByPath()
    var
        TempSavedUserSetup: Record "User Setup" temporary;
        Salesperson: Record "Salesperson/Purchaser";
        User: Record User;
        SavedContactEmail: Text[250];
        SavedSalespersonCode: Code[20];
        SetupAddress: Text;
        ContactAddress: Text;
        SalespersonAddress: Text;
        NullSection: Text;
    begin
        // [SCENARIO] #466 AC1: three different addresses prove that each path of the help reads its own field
        // [GIVEN] A User Setup, a user card and a salesperson with an address each
        SaveUserSetup(TempSavedUserSetup);
        if Salesperson.Get(SalespersonCodeTok) then
            Salesperson.Delete(false);
        Salesperson.Init();
        Salesperson.Code := SalespersonCodeTok;
        Salesperson."E-Mail" := TestAddress(SalespersonNameTok);
        Salesperson.Insert(false);
        InsertUserSetup(TestAddress(SetupNameTok), SalespersonCodeTok);
        User.Get(UserSecurityId());
        SavedContactEmail := User."Contact Email";
        User."Contact Email" := TestAddress(ContactNameTok);
        User.Modify(false);
        SavedSalespersonCode := ExchangeBifrostSalesperson('');

        // [WHEN] The workspace is previewed with the row and without it
        SetupAddress := PreviewValue('_who.userSetup.email');
        ContactAddress := PreviewValue('_who.user.contactEmail');
        SalespersonAddress := PreviewValue('_who.salesperson.email');
        DeleteUserSetup();
        NullSection := PreviewValue('_who.userSetup');

        User.Get(UserSecurityId());
        User."Contact Email" := SavedContactEmail;
        User.Modify(false);
        ExchangeBifrostSalesperson(SavedSalespersonCode);
        Salesperson.Get(SalespersonCodeTok);
        Salesperson.Delete(false);
        RestoreUserSetup(TempSavedUserSetup);

        // [THEN] Every path returns its own address, and userSetup is null without a row
        Assert.AreEqual(TestAddress(SetupNameTok), SetupAddress, '_who.userSetup.email');
        Assert.AreEqual(TestAddress(ContactNameTok), ContactAddress, '_who.user.contactEmail');
        Assert.AreEqual(TestAddress(SalespersonNameTok), SalespersonAddress, '_who.salesperson.email');
        Assert.AreEqual('null', NullSection, '_who.userSetup without a row');
    end;

    [Test]
    procedure Scenario_466_DraftGoesToTheUserSetupAddress()
    var
        TempSavedUserSetup: Record "User Setup" temporary;
        Recipients: List of [Text];
        Drafts: Integer;
        Status: Enum "Playbook Inst. Status ori";
        StepStatus: Enum "Playbook Inst. Status ori";
        StepResult: Text;
    begin
        // [SCENARIO] #466 AC2: one draft, to the address on User Setup; nothing is sent
        SaveUserSetup(TempSavedUserSetup);
        InsertUserSetup(TestAddress(SetupNameTok), '');

        RunRecipientPlaybook(true, Status, StepStatus, StepResult, Drafts, Recipients);
        RestoreUserSetup(TempSavedUserSetup);

        Assert.AreEqual("Playbook Inst. Status ori"::Completed, Status, 'The run completes: ' + StepResult);
        Assert.AreEqual(1, Drafts, 'One draft');
        Assert.AreEqual(1, Recipients.Count(), 'One recipient');
        Assert.AreEqual(TestAddress(SetupNameTok), Recipients.Get(1), 'The recipient is the User Setup address');
    end;

    [Test]
    procedure Scenario_466_StartConditionSkipsTheStepWithoutAnAddress()
    var
        TempSavedUserSetup: Record "User Setup" temporary;
        Recipients: List of [Text];
        DraftsNoRow: Integer;
        DraftsBlank: Integer;
        StatusNoRow: Enum "Playbook Inst. Status ori";
        StatusBlank: Enum "Playbook Inst. Status ori";
        StepNoRow: Enum "Playbook Inst. Status ori";
        StepBlank: Enum "Playbook Inst. Status ori";
        StepResult: Text;
    begin
        // [SCENARIO] #466 AC2: no User Setup row, and a row with a blank E-Mail, both skip the guarded step
        SaveUserSetup(TempSavedUserSetup);
        DeleteUserSetup();
        RunRecipientPlaybook(true, StatusNoRow, StepNoRow, StepResult, DraftsNoRow, Recipients);
        InsertUserSetup('', '');
        RunRecipientPlaybook(true, StatusBlank, StepBlank, StepResult, DraftsBlank, Recipients);
        RestoreUserSetup(TempSavedUserSetup);

        Assert.AreEqual("Playbook Inst. Status ori"::Completed, StatusNoRow, 'No row: the run does not fail');
        Assert.AreEqual("Playbook Inst. Status ori"::Cancelled, StepNoRow, 'No row: the step is skipped');
        Assert.AreEqual(0, DraftsNoRow, 'No row: no draft');
        Assert.AreEqual("Playbook Inst. Status ori"::Completed, StatusBlank, 'Blank E-Mail: the run does not fail');
        Assert.AreEqual("Playbook Inst. Status ori"::Cancelled, StepBlank, 'Blank E-Mail: the step is skipped');
        Assert.AreEqual(0, DraftsBlank, 'Blank E-Mail: no draft');
    end;

    [Test]
    procedure Scenario_466_WithoutTheConditionTheStepFailsAndLeavesNoDraft()
    var
        TempSavedUserSetup: Record "User Setup" temporary;
        Recipients: List of [Text];
        DraftsNoRow: Integer;
        DraftsBlank: Integer;
        StatusNoRow: Enum "Playbook Inst. Status ori";
        StatusBlank: Enum "Playbook Inst. Status ori";
        StepNoRow: Enum "Playbook Inst. Status ori";
        StepBlank: Enum "Playbook Inst. Status ori";
        ResultNoRow: Text;
        ResultBlank: Text;
    begin
        // [SCENARIO] #466 AC2: what the help says happens without the Start condition
        SaveUserSetup(TempSavedUserSetup);
        DeleteUserSetup();
        RunRecipientPlaybook(false, StatusNoRow, StepNoRow, ResultNoRow, DraftsNoRow, Recipients);
        InsertUserSetup('', '');
        RunRecipientPlaybook(false, StatusBlank, StepBlank, ResultBlank, DraftsBlank, Recipients);
        RestoreUserSetup(TempSavedUserSetup);

        Assert.AreEqual("Playbook Inst. Status ori"::Failed, StatusNoRow, 'No row: the run fails');
        Assert.AreEqual("Playbook Inst. Status ori"::Failed, StepNoRow, 'No row: the step fails');
        Assert.IsTrue(ResultNoRow.Contains('_who.userSetup.email'), 'No row: the error names the reference: ' + ResultNoRow);
        Assert.IsFalse(ResultNoRow.Contains('MissingParameter'), 'No row: Email.Draft.Set was not called');
        Assert.AreEqual(0, DraftsNoRow, 'No row: no draft');
        Assert.AreEqual("Playbook Inst. Status ori"::Failed, StatusBlank, 'Blank E-Mail: the run fails');
        Assert.AreEqual("Playbook Inst. Status ori"::Failed, StepBlank, 'Blank E-Mail: the step fails');
        Assert.IsTrue(ResultBlank.Contains('MissingParameter'), 'Blank E-Mail: Email.Draft.Set refuses: ' + ResultBlank);
        Assert.IsFalse(ResultBlank.Contains('_who.userSetup.email'), 'Blank E-Mail: the reference resolves');
        Assert.AreEqual(0, DraftsBlank, 'Blank E-Mail: no draft');
    end;

    local procedure TestAddress(LocalPart: Text): Text[80]
    begin
        exit(CopyStr(LocalPart + '@example.com', 1, 80));
    end;

    // One Email.Draft.Set step and no send step. The draft is read and removed before the caller asserts.
    local procedure RunRecipientPlaybook(WithStartCondition: Boolean; var Status: Enum "Playbook Inst. Status ori"; var StepStatus: Enum "Playbook Inst. Status ori"; var StepResult: Text; var Drafts: Integer; var Recipients: List of [Text])
    var
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        EmailOutbox: Record "Email Outbox";
        EmailMessage: Codeunit "Email Message";
        InstanceId: Guid;
        LastOutboxId: BigInteger;
    begin
        AddMockEmailAccount();
        Clear(Recipients);
        Drafts := 0;
        if EmailOutbox.FindLast() then
            LastOutboxId := EmailOutbox.Id;
        Lib.Cleanup(RecipientCodeTok);
        Lib.CreatePlaybook(RecipientCodeTok);
        Lib.AddStep(RecipientCodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Email.Draft.Set",
            '{"to":"@_who.userSetup.email","subject":"' + RecipientSubjectTok + '","body":"Draft of a test"}', 0, '', 0);
        Lib.AddStatusSuccessCondition(RecipientCodeTok, 10);
        if WithStartCondition then
            Lib.AddCondition(RecipientCodeTok, 10, "Playbook Cond. Type ori"::Start, 10000, '_who.userSetup.email', "Playbook Cond. Operator ori"::Exists, '');

        Lib.RunPlaybook(RecipientCodeTok, InstanceId);

        Instance.Get(InstanceId);
        Status := Instance.Status;
        StepLog.SetRange("Instance ID", InstanceId);
        StepLog.SetRange("Step No.", 10);
        StepLog.FindLast();
        StepStatus := StepLog.Status;
        StepResult := StepLog."Error Text" + ' ' + StepLog.GetResponseReceived();
        EmailOutbox.SetFilter(Id, '>%1', LastOutboxId);
        if EmailOutbox.FindSet() then
            repeat
                if EmailMessage.Get(EmailOutbox.GetMessageId()) then
                    if EmailMessage.GetSubject() = RecipientSubjectTok then begin
                        Drafts += 1;
                        EmailMessage.GetRecipients(Enum::"Email Recipient Type"::"To", Recipients);
                        EmailOutbox.Delete(true);
                    end;
            until EmailOutbox.Next() = 0;
        RemoveMockEmailAccount();
        Lib.Cleanup(RecipientCodeTok);
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC01_CreatorSends()
    var
        Result: JsonObject;
        Creator: Guid;
    begin
        // [SCENARIO] #536: the creator of a draft, with neither the new set nor SUPER, sends it
        Creator := CreateGuid();
        Result := SendAs(Creator, Creator, '', '', '', 1033, false);
        AssertSent(Result);
    end;

    [Test]
    procedure Scenario_AC02_DispatchOwnDraft()
    var
        TempArgument: Record "Message Argument ori" temporary;
        EmailOutbox: Record "Email Outbox";
        DispatchHelper: Codeunit "Orch Dispatch Helper ori";
        Token: JsonToken;
        StartedAt: DateTime;
        SentCount: Integer;
        Status: Text;
    begin
        // [SCENARIO] #536: the message type sends the draft of the user who calls it
        AddMockEmailAccount();
        CreateDraft(EmailOutbox);
        CreateRequest(TempArgument, '{"outboxSystemId":"' + Format(EmailOutbox.SystemId, 0, 4) + '"}');
        StartedAt := CurrentDateTime();
        Commit();

        DispatchHelper.Execute("Message Type ori"::"Orchestrator.Email.Send", TempArgument);

        if TempArgument.GetResponseJson().Get('status', Token) then
            Status := Token.AsValue().AsText();
        SentCount := CountSent(EmailOutbox.GetMessageId(), StartedAt);
        RemoveDraft(EmailOutbox.SystemId, EmailOutbox.GetMessageId());
        RemoveMockEmailAccount();
        Commit();
        Assert.AreEqual('Success', Status, 'status');
        Assert.AreEqual(1, SentCount, 'Sent Email of the message');
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC03_OtherUserRefused()
    var
        Result: JsonObject;
    begin
        // [SCENARIO] #536: another user without the new set or SUPER is refused (1033)
        Result := SendAs(CreateGuid(), CreateGuid(), '', '', '', 1033, true);
        Assert.AreEqual(NotCreatorTxt, GetResult(Result, 'error'), 'Refusal text');
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC04_RefusalIcelandic()
    var
        Result: JsonObject;
    begin
        // [SCENARIO] #536: the refusal is Icelandic in 1039
        Result := SendAs(CreateGuid(), CreateGuid(), '', '', '', 1039, true);
        Assert.AreEqual(NotCreatorIsTxt, GetResult(Result, 'error'), 'Refusal text');
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC05_RefusalCode()
    var
        Result: JsonObject;
    begin
        // [SCENARIO] #536: the refusal has the code PermissionDenied
        Result := SendAs(CreateGuid(), CreateGuid(), '', '', '', 1033, true);
        Assert.AreEqual('PermissionDenied', GetResult(Result, 'code'), 'Code');
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC06_RefusalParameter()
    var
        Result: JsonObject;
    begin
        // [SCENARIO] #536: the refusal names the parameter and the received GUID
        Result := SendAs(CreateGuid(), CreateGuid(), '', '', '', 1033, true);
        Assert.AreEqual('outboxSystemId', GetResult(Result, 'parameter'), 'Parameter');
        Assert.AreEqual(GetResult(Result, 'outboxSystemId'), GetResult(Result, 'received'), 'Received value');
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC07_DraftUnchanged()
    var
        Result: JsonObject;
    begin
        // [SCENARIO] #536: a refusal leaves the Email Outbox row as it was
        Result := SendAs(CreateGuid(), CreateGuid(), '', '', '', 1033, true);
        Assert.AreEqual('true', GetResult(Result, 'unchanged'), 'Email Outbox row unchanged');
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC08_NothingSent()
    var
        Result: JsonObject;
    begin
        // [SCENARIO] #536: a refusal sends nothing
        Result := SendAs(CreateGuid(), CreateGuid(), '', '', '', 1033, true);
        Assert.AreEqual('0', GetResult(Result, 'sent'), 'Sent Email of the message');
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC09_SuperDataRefused()
    var
        Result: JsonObject;
    begin
        // [SCENARIO] #536: SUPER (DATA) gives every table right and is still not enough
        Result := SendAs(CreateGuid(), CreateGuid(), SuperDataTok, '', SuperDataTok, 1033, true);
        Assert.AreEqual('PermissionDenied', GetResult(Result, 'code'), 'Code');
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC10_SuperDataDraftUnchanged()
    var
        Result: JsonObject;
    begin
        // [SCENARIO] #536: the SUPER (DATA) refusal leaves the Email Outbox row as it was
        Result := SendAs(CreateGuid(), CreateGuid(), SuperDataTok, '', SuperDataTok, 1033, true);
        Assert.AreEqual('true', GetResult(Result, 'unchanged'), 'Email Outbox row unchanged');
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC11_SuperDataNothingSent()
    var
        Result: JsonObject;
    begin
        // [SCENARIO] #536: the SUPER (DATA) refusal sends nothing
        Result := SendAs(CreateGuid(), CreateGuid(), SuperDataTok, '', SuperDataTok, 1033, true);
        Assert.AreEqual('0', GetResult(Result, 'sent'), 'Sent Email of the message');
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC12_NewSetSends()
    var
        Result: JsonObject;
    begin
        // [SCENARIO] #536: another user with BIFROST EmailSnd ori sends the draft
        Result := SendAs(CreateGuid(), CreateGuid(), SendOthersSetTok, '', SendOthersSetTok, 1033, false);
        AssertSent(Result);
    end;

    [Test]
    procedure Scenario_AC13_SuperSends()
    var
        Result: JsonObject;
    begin
        // [SCENARIO] #536: another user with SUPER sends the draft
        Result := SendAs(CreateGuid(), CreateGuid(), SuperTok, '', '', 1033, false);
        AssertSent(Result);
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC14_EmptyCreatorRefused()
    var
        Result: JsonObject;
        NoUser: Guid;
    begin
        // [SCENARIO] #536: a draft with no creator is refused for a user without the new set or SUPER
        Result := SendAs(NoUser, CreateGuid(), '', '', '', 1033, true);
        Assert.AreEqual('PermissionDenied', GetResult(Result, 'code'), 'Code');
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC15_OtherCompanyRefused()
    var
        Result: JsonObject;
    begin
        // [SCENARIO] #536: the new set, or SUPER, assigned only in another company does not count
        Result := SendAs(CreateGuid(), CreateGuid(), SendOthersSetTok, OtherCompanyTok, '', 1033, true);
        Assert.AreEqual('PermissionDenied', GetResult(Result, 'code'), 'New set in another company');
        Result := SendAs(CreateGuid(), CreateGuid(), SuperTok, OtherCompanyTok, '', 1033, true);
        Assert.AreEqual('PermissionDenied', GetResult(Result, 'code'), 'SUPER in another company');
    end;

    // Saves a draft, gives the made-up sender its sets as Access Control rows, calls SendDraft and removes everything.
    // The answer says what happened: status or error, code, parameter and received value, whether the draft is
    // unchanged and how many Sent Email rows the message has. SessionSet lowers the test session together with the sender.
    local procedure SendAs(CreatedBy: Guid; SenderId: Guid; ExtraSet: Code[20]; ExtraCompany: Text[30]; SessionSet: Code[20]; LanguageId: Integer; ExpectRefusal: Boolean) Result: JsonObject
    var
        TempArgument: Record "Message Argument ori" temporary;
        EmailOutbox: Record "Email Outbox";
        AccessControl: Record "Access Control";
        EmailSend: Codeunit "Email Send Msg ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Token: JsonToken;
        OutboxSystemId: Guid;
        MessageId: Guid;
        StartedAt: DateTime;
        Before: Text;
        SavedLanguage: Integer;
        RefusalText: Text;
    begin
        // A restrictive test starts lowered: the draft and the sender's sets are made with full rights.
        LowerPermissions.SetExactPermissionSet('SUPER');
        AddMockEmailAccount();
        CreateDraft(EmailOutbox);
        OutboxSystemId := EmailOutbox.SystemId;
        MessageId := EmailOutbox.GetMessageId();
        Before := DescribeRow(OutboxSystemId);
        GrantSet(SenderId, 'LOGIN', '');
        GrantSet(SenderId, 'BIFROST API ori', '');
        GrantSet(SenderId, 'BIFROST Orchestr ori', '');
        if ExtraSet <> '' then
            GrantSet(SenderId, ExtraSet, ExtraCompany);
        CreateRequest(TempArgument, '{}');
        StartedAt := CurrentDateTime();
        Commit();
        SavedLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);

        if not IsFullRights(ExtraSet, ExtraCompany) then begin
            LowerPermissions.StartLoggingNAVPermissions();
            LowerPermissions.SetExactPermissionSet('LOGIN');
            LowerPermissions.AddPermissionSet('BIFROST API ori');
            LowerPermissions.AddPermissionSet('BIFROST Orchestr ori');
            LowerPermissions.AddPermissionSet('Orch Mock Email ori');
            if SessionSet <> '' then
                LowerPermissions.AddPermissionSet(SessionSet);
        end;
        ClearLastError();
        if ExpectRefusal then
            asserterror EmailSend.SendDraft(TempArgument, EmailOutbox, CreatedBy, SenderId)
        else
            EmailSend.SendDraft(TempArgument, EmailOutbox, CreatedBy, SenderId);
        RefusalText := GetLastErrorText();
        if not IsFullRights(ExtraSet, ExtraCompany) then begin
            LowerPermissions.StopLoggingNAVPermissions();
            LowerPermissions.SetExactPermissionSet('SUPER');
        end;
        GlobalLanguage(SavedLanguage);

        Result.Add('outboxSystemId', Format(OutboxSystemId, 0, 4));
        if ExpectRefusal then begin
            Result.Add('lastError', RefusalText);
            AddCollectedError(Result, TempArgument.GetCollectedErrorsJson());
        end else
            if TempArgument.GetResponseJson().Get('status', Token) then
                Result.Add('status', Token.AsValue().AsText());
        Result.Add('unchanged', Format(Before = DescribeRow(OutboxSystemId), 0, 9));
        Result.Add('sent', Format(CountSent(MessageId, StartedAt), 0, 9));

        RemoveDraft(OutboxSystemId, MessageId);
        RemoveMockEmailAccount();
        AccessControl.SetRange("User Security ID", SenderId);
        AccessControl.DeleteAll();
        Commit();
    end;

    // Restrictive tests lower the session; AC13 grants SUPER in every company and runs with the session's own rights.
    local procedure IsFullRights(ExtraSet: Code[20]; ExtraCompany: Text[30]): Boolean
    begin
        exit((ExtraSet = SuperTok) and (ExtraCompany = ''));
    end;

    local procedure GrantSet(UserSecurityIdToGrant: Guid; RoleId: Code[20]; InCompany: Text[30])
    var
        AggregatePermissionSet: Record "Aggregate Permission Set";
        UserPermissions: Codeunit "User Permissions";
    begin
        AggregatePermissionSet.SetRange("Role ID", RoleId);
        Assert.IsTrue(AggregatePermissionSet.FindFirst(), 'The permission set exists: ' + RoleId);
        AggregatePermissionSet.SetRecFilter();
        UserPermissions.AssignPermissionSets(UserSecurityIdToGrant, InCompany, AggregatePermissionSet);
    end;

    local procedure CreateDraft(var EmailOutbox: Record "Email Outbox")
    var
        Email: Codeunit Email;
        EmailMessage: Codeunit "Email Message";
    begin
        EmailMessage.Create(TestAddress(ContactNameTok), SendSubjectTok, SendSubjectTok);
        Email.SaveAsDraft(EmailMessage, EmailOutbox);
        EmailOutbox.Get(EmailOutbox.Id);
    end;

    // Every normal field of the outbox row, or an empty text when the row is gone.
    local procedure DescribeRow(OutboxSystemId: Guid) Description: Text
    var
        EmailOutbox: Record "Email Outbox";
        RowRef: RecordRef;
        RowField: FieldRef;
        Index: Integer;
    begin
        if not EmailOutbox.GetBySystemId(OutboxSystemId) then
            exit;
        RowRef.GetTable(EmailOutbox);
        for Index := 1 to RowRef.FieldCount() do begin
            RowField := RowRef.FieldIndex(Index);
            if RowField.Class = FieldClass::Normal then
                if not (RowField.Type in [FieldType::Blob, FieldType::Media, FieldType::MediaSet]) then
                    Description += Format(RowField.Value(), 0, 9) + '|';
        end;
    end;

    local procedure CountSent(MessageId: Guid; StartedAt: DateTime) Total: Integer
    var
        SentEmail: Record "Sent Email";
    begin
        SentEmail.SetFilter(SystemCreatedAt, '>=%1', StartedAt);
        if SentEmail.FindSet() then
            repeat
                if SentEmail.GetMessageId() = MessageId then
                    Total += 1;
            until SentEmail.Next() = 0;
    end;

    local procedure RemoveDraft(OutboxSystemId: Guid; MessageId: Guid)
    var
        EmailOutbox: Record "Email Outbox";
        SentEmail: Record "Sent Email";
    begin
        if EmailOutbox.GetBySystemId(OutboxSystemId) then
            EmailOutbox.Delete(true);
        if SentEmail.FindSet() then
            repeat
                if SentEmail.GetMessageId() = MessageId then
                    SentEmail.Delete(true);
            until SentEmail.Next() = 0;
    end;

    local procedure AddCollectedError(var Result: JsonObject; Errors: JsonArray)
    var
        Entry: JsonToken;
        Value: JsonToken;
        Name: Text;
        Names: List of [Text];
    begin
        if not Errors.Get(0, Entry) then
            exit;
        Names.Add('error');
        Names.Add('code');
        Names.Add('parameter');
        Names.Add('received');
        foreach Name in Names do
            if Entry.AsObject().Get(Name, Value) then
                Result.Add(Name, Value.AsValue().AsText());
    end;

    local procedure GetResult(Result: JsonObject; Name: Text): Text
    var
        Value: JsonToken;
    begin
        if Result.Get(Name, Value) then
            exit(Value.AsValue().AsText());
    end;

    local procedure AssertSent(Result: JsonObject)
    begin
        Assert.AreEqual('', GetResult(Result, 'lastError'), 'No error');
        Assert.AreEqual('Success', GetResult(Result, 'status'), 'status');
        Assert.AreEqual('1', GetResult(Result, 'sent'), 'Sent Email of the message');
    end;

    // The Microsoft connector requires a setup row even though it makes no external call.
    // The platform dispatcher archives a successful mock send in Sent Email.
    local procedure AddMockEmailAccount()
    var
        TestEmailAccount: Record "Test Email Account";
        TestEmailConnectorSetup: Record "Test Email Connector Setup";
        EmailScenario: Codeunit "Email Scenario";
    begin
        Clear(TempDefaultEmailAccount);
        Clear(TempMockEmailAccount);
        Clear(TempMockConnectorSetup);
        HadMockConnectorSetup := TestEmailConnectorSetup.FindFirst();
        if HadMockConnectorSetup then
            TempMockConnectorSetup := TestEmailConnectorSetup
        else begin
            TestEmailConnectorSetup.Id := CreateGuid();
            TestEmailConnectorSetup.Insert(false);
            TempMockConnectorSetup := TestEmailConnectorSetup;
        end;
        TestEmailConnectorSetup."Fail On Send" := false;
        TestEmailConnectorSetup.Modify(false);
        HadDefaultEmailAccount := EmailScenario.IsThereEmailAccountSetForScenario(Enum::"Email Scenario"::Default);
        if HadDefaultEmailAccount then
            EmailScenario.GetEmailAccount(Enum::"Email Scenario"::Default, TempDefaultEmailAccount);
        TestEmailAccount.Id := CreateGuid();
        TestEmailAccount.Name := RecipientSubjectTok;
        TestEmailAccount.Email := TestAddress(SenderNameTok);
        TestEmailAccount.Connector := Enum::"Email Connector"::"Test Email Connector";
        TestEmailAccount.Insert(false);
        TempMockEmailAccount."Account Id" := TestEmailAccount.Id;
        TempMockEmailAccount.Name := TestEmailAccount.Name;
        TempMockEmailAccount."Email Address" := TestEmailAccount.Email;
        TempMockEmailAccount.Connector := TestEmailAccount.Connector;
        EmailScenario.SetEmailAccount(Enum::"Email Scenario"::Default, TempMockEmailAccount);
    end;

    local procedure RemoveMockEmailAccount()
    var
        TestEmailAccount: Record "Test Email Account";
        TestEmailConnectorSetup: Record "Test Email Connector Setup";
        EmailScenario: Codeunit "Email Scenario";
    begin
        if HadDefaultEmailAccount then
            EmailScenario.SetEmailAccount(Enum::"Email Scenario"::Default, TempDefaultEmailAccount)
        else
            EmailScenario.UnassignScenario(Enum::"Email Scenario"::Default);
        TestEmailAccount.Get(TempMockEmailAccount."Account Id");
        TestEmailAccount.Delete(false);
        TestEmailConnectorSetup.Get(TempMockConnectorSetup.Id);
        if HadMockConnectorSetup then begin
            TestEmailConnectorSetup."Fail On Send" := TempMockConnectorSetup."Fail On Send";
            TestEmailConnectorSetup."Email Message ID" := TempMockConnectorSetup."Email Message ID";
            TestEmailConnectorSetup.Modify(false);
        end else
            TestEmailConnectorSetup.Delete(false);
    end;

    local procedure PreviewValue(Path: Text): Text
    var
        TempArgument: Record "Message Argument ori" temporary;
        DispatchHelper: Codeunit "Orch Dispatch Helper ori";
        Token: JsonToken;
        Result: Text;
    begin
        CreateRequest(TempArgument, '{}');
        Commit();
        DispatchHelper.Execute("Message Type ori"::"Orchestrator.Workspace.Preview", TempArgument);
        Assert.IsTrue(TempArgument.GetResponseJson().SelectToken(Path, Token), 'The workspace has the path ' + Path);
        if Token.IsValue() then
            if not Token.AsValue().IsNull() then
                exit(Token.AsValue().AsText());
        Token.WriteTo(Result);
        exit(Result);
    end;

    // A salesperson on Bifrost User Setup wins over User Setup. The field is internal to Foundation, so it is reached by number.
    local procedure ExchangeBifrostSalesperson(NewCode: Code[20]) PreviousCode: Code[20]
    var
        BifrostUserSetup: Record "User Setup ori";
        SetupRef: RecordRef;
        SalespersonField: FieldRef;
    begin
        if not BifrostUserSetup.Get(UserSecurityId()) then
            exit;
        SetupRef.GetTable(BifrostUserSetup);
        SalespersonField := SetupRef.Field(25);
        PreviousCode := SalespersonField.Value();
        if PreviousCode = NewCode then
            exit;
        SalespersonField.Value := NewCode;
        SetupRef.Modify(false);
    end;

    local procedure SaveUserSetup(var TempSavedUserSetup: Record "User Setup" temporary)
    var
        UserSetup: Record "User Setup";
    begin
        if not UserSetup.Get(UserId()) then
            exit;
        TempSavedUserSetup := UserSetup;
        TempSavedUserSetup.Insert(false);
    end;

    local procedure RestoreUserSetup(var TempSavedUserSetup: Record "User Setup" temporary)
    var
        UserSetup: Record "User Setup";
    begin
        DeleteUserSetup();
        if TempSavedUserSetup.FindFirst() then begin
            UserSetup := TempSavedUserSetup;
            UserSetup.Insert(false);
        end;
        Commit();
    end;

    local procedure InsertUserSetup(Address: Text[100]; SalespersonCode: Code[20])
    var
        UserSetup: Record "User Setup";
    begin
        DeleteUserSetup();
        UserSetup.Init();
        UserSetup."User ID" := CopyStr(UserId(), 1, MaxStrLen(UserSetup."User ID"));
        UserSetup."E-Mail" := Address;
        UserSetup."Salespers./Purch. Code" := SalespersonCode;
        UserSetup.Insert(false);
    end;

    local procedure DeleteUserSetup()
    var
        UserSetup: Record "User Setup";
    begin
        if UserSetup.Get(UserId()) then
            UserSetup.Delete(false);
    end;

    [Test]
    procedure Scenario_429_AC4_HelpLookupExampleImportsAndRunsUnchanged()
    begin
        VerifyLookupExample(1033);
    end;

    [Test]
    procedure Scenario_429_AC4_HelpLookupExampleImportsAndRunsUnchanged_Icelandic()
    begin
        VerifyLookupExample(1039);
    end;

    local procedure VerifyLookupExample(LanguageId: Integer)
    var
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        TempArgument: Record "Message Argument ori" temporary;
        DispatchHelper: Codeunit "Orch Dispatch Helper ori";
        Request: JsonObject;
        Token: JsonToken;
        Lines: JsonArray;
        PreviousLanguage: Integer;
    begin
        // [SCENARIO] #429 AC4: the complete example of the help, imported unchanged, finds the unit of every line with one read
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        CreateShipment(true);
        CreateShipmentLine(30000, 'Red widget', 1, 'T427A');
        CreateShipmentLine(40000, 'No such unit', 1, 'T427C');
        ImportExample(LookupCodeTok, '## Look up values from another table');

        CreateRequest(TempArgument, '{"playbookCode":"LINE-LOOKUP","initialRequest":{"shipmentNo":"T427SHPT"}}');
        Commit();
        DispatchHelper.Execute("Message Type ori"::"Orchestrator.Playbook.Run", TempArgument);

        Instance.SetRange("Playbook Code", LookupCodeTok);
        Assert.IsTrue(Instance.FindFirst(), 'The playbook ran');
        StepLog.SetRange("Instance ID", Instance.ID);
        StepLog.SetRange("Step No.", 30);
        Assert.AreEqual(1, StepLog.Count(), 'One read for all units');
        StepLog.SetRange("Step No.", 50);
        Assert.IsTrue(StepLog.FindFirst(), 'Step 50 ran');
        Request.ReadFrom(StepLog.GetRequestSent());
        Request.SelectToken('initialRequest.lines', Token);
        Lines := Token.AsArray();
        Assert.AreEqual(4, Lines.Count(), 'All lines arrive');
        Lines.Get(0, Token);
        AssertLine(Token.AsObject(), 10000, 'Blue widget', 2.5, 'C62');
        Lines.Get(1, Token);
        AssertLine(Token.AsObject(), 20000, 'Green widget', 7, 'KGM');
        Lines.Get(2, Token);
        AssertLine(Token.AsObject(), 30000, 'Red widget', 1, 'C62');
        Lines.Get(3, Token);
        AssertLine(Token.AsObject(), 40000, 'No such unit', 1, 'C62');
        Lib.Cleanup(LookupCodeTok);
        DeleteShipment();
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure VerifyListExample(LanguageId: Integer)
    var
        Lines: JsonArray;
        Token: JsonToken;
        PreviousLanguage: Integer;
    begin
        // [SCENARIO] #427 AC1: the JSON of the help, imported unchanged, hands every mapped line to one later request
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        CreateShipment(true);
        ImportListExample();

        RunListExample();

        Lines := SentLines();
        Assert.AreEqual(2, Lines.Count(), 'Both lines arrive in one request');
        Lines.Get(0, Token);
        AssertLine(Token.AsObject(), 10000, 'Blue widget', 2.5, 'C62');
        Lines.Get(1, Token);
        AssertLine(Token.AsObject(), 20000, 'Green widget', 7, 'KGM');
        Lib.Cleanup(ListCodeTok);
        DeleteShipment();
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure AssertLine(Line: JsonObject; LineId: Integer; ItemName: Text; Quantity: Decimal; UnitCode: Text)
    var
        Token: JsonToken;
    begin
        Line.Get('lineNo', Token);
        Assert.AreEqual(LineId, Token.AsValue().AsInteger(), 'lineNo');
        Line.Get('itemName', Token);
        Assert.AreEqual(ItemName, Token.AsValue().AsText(), 'itemName');
        Line.Get('quantity', Token);
        Assert.AreEqual(Quantity, Token.AsValue().AsDecimal(), 'quantity');
        Line.Get('unitCode', Token);
        Assert.AreEqual(UnitCode, Token.AsValue().AsText(), 'unitCode comes from step 15 of the same line');
    end;

    local procedure ListSection(Overview: Text): Text
    begin
        exit(HelpSection(Overview, '## Build a list for a later step'));
    end;

    local procedure HelpSection(Overview: Text; Heading: Text): Text
    var
        SectionText: Text;
        EndPosition: Integer;
    begin
        AssertContains(Overview, Heading);
        SectionText := CopyStr(Overview, StrPos(Overview, LineFeed() + Heading) + 1);
        EndPosition := StrPos(CopyStr(SectionText, 3), LineFeed() + '## ');
        if EndPosition > 0 then
            SectionText := CopyStr(SectionText, 1, EndPosition + 1);
        exit(SectionText);
    end;

    local procedure LineFeed() Result: Text[1]
    begin
        Result[1] := 10;
    end;

    local procedure ImportListExample()
    begin
        ImportExample(ListCodeTok, '## Build a list for a later step');
    end;

    local procedure ImportExample(PlaybookCode: Code[20]; Heading: Text)
    var
        TempArgument: Record "Message Argument ori" temporary;
        HelpMgt: Codeunit "Help ori";
        DispatchHelper: Codeunit "Orch Dispatch Helper ori";
        Token: JsonToken;
        DataToken: JsonToken;
        Request: JsonObject;
        Rest: Text;
        Block: Text;
        DataText: Text;
        Imported: Integer;
        SavedGuard: Integer;
        EndPosition: Integer;
    begin
        Lib.Cleanup(PlaybookCode);
        SavedGuard := SetWriteGuard(0);
        Rest := HelpSection(HelpMgt.GetOverview(), Heading);
        while StrPos(Rest, '```json') > 0 do begin
            Rest := CopyStr(Rest, StrPos(Rest, '```json') + 7);
            EndPosition := StrPos(Rest, '```');
            Block := CopyStr(Rest, 1, EndPosition - 1);
            Rest := CopyStr(Rest, EndPosition + 3);
            Assert.IsTrue(Request.ReadFrom(Block), 'The help block is JSON: ' + Block);
            Request.Get('data', Token);
            Token.WriteTo(DataText);
            CreateRequest(TempArgument, DataText);
            DispatchHelper.Execute("Message Type ori"::"Data.Records.Set", TempArgument);
            TempArgument.GetResponseJson().Get('status', DataToken);
            Assert.AreEqual('Success', DataToken.AsValue().AsText(), 'Import of ' + Block);
            Imported += 1;
        end;
        SetWriteGuard(SavedGuard);
        Assert.AreEqual(4, Imported, 'Header, steps, mappings and conditions');
    end;

    // The import is an ordinary Data.Records.Set, so the company write guard has to allow it, as for any caller.
    local procedure SetWriteGuard(NewValue: Integer) PreviousValue: Integer
    var
        SetupPage: TestPage "Setup ori";
    begin
        SetupPage.OpenEdit();
        PreviousValue := SetupPage."ChangeLog Write Guard ori".AsInteger();
        SetupPage."ChangeLog Write Guard ori".SetValue(NewValue);
        SetupPage.Close();
    end;

    local procedure RunListExample()
    var
        TempArgument: Record "Message Argument ori" temporary;
        DispatchHelper: Codeunit "Orch Dispatch Helper ori";
    begin
        CreateRequest(TempArgument, '{"playbookCode":"LINE-LIST","initialRequest":{"shipmentNo":"T427SHPT"}}');
        Commit();
        DispatchHelper.Execute("Message Type ori"::"Orchestrator.Playbook.Run", TempArgument);
    end;

    local procedure CreateRequest(var TempArgument: Record "Message Argument ori" temporary; RequestText: Text)
    var
        Request: JsonObject;
    begin
        Assert.IsTrue(Request.ReadFrom(RequestText), 'Request is JSON');
        TempArgument.Reset();
        TempArgument.DeleteAll();
        Clear(TempArgument);
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
    end;

    local procedure SentLines(): JsonArray
    var
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        Request: JsonObject;
        Token: JsonToken;
    begin
        Instance.SetRange("Playbook Code", ListCodeTok);
        Assert.IsTrue(Instance.FindFirst(), 'The playbook ran');
        StepLog.SetRange("Instance ID", Instance.ID);
        StepLog.SetRange("Step No.", 30);
        Assert.IsTrue(StepLog.FindLast(), 'Step 30 ran');
        Assert.IsTrue(Request.ReadFrom(StepLog.GetRequestSent()), 'The request is JSON');
        Request.SelectToken('initialRequest.lines', Token);
        Assert.IsTrue(Token.IsArray(), 'lines arrives as one array');
        exit(Token.AsArray());
    end;

    local procedure AddTransformStep(StepNo: Integer; SourceStepNo: Integer; ArrayPath: Text[250])
    var
        PlaybookStep: Record "Playbook Step ori";
    begin
        PlaybookStep.Init();
        PlaybookStep."Playbook Code" := ListCodeTok;
        PlaybookStep."Step No." := StepNo;
        PlaybookStep."Step Type" := "Playbook Step Type ori"::Action;
        PlaybookStep."Step Kind" := "Playbook Step Kind ori"::Transform;
        PlaybookStep."Iterate Source Step No." := SourceStepNo;
        PlaybookStep."Iterate Array Path" := ArrayPath;
        PlaybookStep.Insert(true);
    end;

    local procedure SetTemplate(StepNo: Integer; Template: Text)
    var
        PlaybookStep: Record "Playbook Step ori";
    begin
        PlaybookStep.Get(ListCodeTok, StepNo);
        PlaybookStep.SetRequestTemplate(Template);
        PlaybookStep.Description := 'Template replaced by the test';
        PlaybookStep.Modify(true);
    end;

    local procedure AddMapping(StepNo: Integer; LineNo: Integer; Target: Text[250]; Source: Text[250]; Operation: Enum "Transform Operation ori"; Argument1: Text[250]; Argument2: Text[250])
    var
        Mapping: Record "Playbook Transform ori";
    begin
        Mapping.Init();
        Mapping."Playbook Code" := ListCodeTok;
        Mapping."Step No." := StepNo;
        Mapping."Line No." := LineNo;
        Mapping."Target Path" := Target;
        Mapping."Source Path" := Source;
        Mapping.Operation := Operation;
        Mapping."Argument 1" := Argument1;
        Mapping."Argument 2" := Argument2;
        Mapping.Insert(true);
    end;

    local procedure CreateShipment(WithLines: Boolean)
    var
        Header: Record "Sales Shipment Header";
    begin
        DeleteShipment();
        CreateUnit('T427A', 'C62');
        CreateUnit('T427B', 'KGM');
        Header.Init();
        Header."No." := ShipmentNoTok;
        Header.Insert(false);
        if not WithLines then
            exit;
        CreateShipmentLine(10000, 'Blue widget', 2.5, 'T427A');
        CreateShipmentLine(20000, 'Green widget', 7, 'T427B');
    end;

    local procedure CreateUnit(UnitCode: Code[10]; StandardCode: Code[10])
    var
        UnitOfMeasure: Record "Unit of Measure";
    begin
        UnitOfMeasure.Init();
        UnitOfMeasure.Code := UnitCode;
        UnitOfMeasure."International Standard Code" := StandardCode;
        UnitOfMeasure.Insert(false);
    end;

    local procedure CreateShipmentLine(LineNo: Integer; Description: Text[100]; Quantity: Decimal; UnitCode: Code[10])
    var
        Line: Record "Sales Shipment Line";
    begin
        Line.Init();
        Line."Document No." := ShipmentNoTok;
        Line."Line No." := LineNo;
        Line.Type := Line.Type::Item;
        Line."No." := 'T427ITEM';
        Line.Description := Description;
        Line.Quantity := Quantity;
        Line."Unit of Measure Code" := UnitCode;
        Line.Insert(false);
    end;

    local procedure DeleteShipment()
    var
        Header: Record "Sales Shipment Header";
        Line: Record "Sales Shipment Line";
        UnitOfMeasure: Record "Unit of Measure";
    begin
        Line.SetRange("Document No.", ShipmentNoTok);
        Line.DeleteAll(false);
        Header.SetRange("No.", ShipmentNoTok);
        Header.DeleteAll(false);
        UnitOfMeasure.SetFilter(Code, '%1|%2', 'T427A', 'T427B');
        UnitOfMeasure.DeleteAll(false);
    end;

    local procedure ListLanguages() Languages: List of [Integer]
    begin
        Languages.AddRange(1033, 1039);
    end;

    local procedure ListWords(LanguageId: Integer) Words: List of [Text]
    begin
        if LanguageId = 1039 then
            Words.AddRange('listi', 'fylki', 'línur', 'skjal')
        else
            Words.AddRange('list', 'array', 'lines', 'document');
    end;

    local procedure VerifyPostingAudit(LanguageId: Integer)
    var
        Verify: Codeunit "Playbook Verify ori";
        Findings: JsonArray;
        Token: JsonToken;
        Finding: JsonObject;
        PreviousLanguage: Integer;
    begin
        // [SCENARIO] Example 4 verifies clean when Ask is installed, and reports only MessageTypeUnavailable when it is not
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        Verify.SetTestAskType('');
        Examples.BuildPostingAudit(PostingAuditCodeTok);
        Verify.GetFindings(PostingAuditCodeTok, Findings);

        if Examples.AskTypeIsRegistered() then
            Assert.AreEqual(0, Findings.Count(), 'Example 4 has no findings: ' + FindingsText(Findings))
        else begin
            Assert.AreEqual(1, Findings.Count(), 'Exactly one finding when Ask is absent: ' + FindingsText(Findings));
            Findings.Get(0, Token);
            Finding := Token.AsObject();
            Finding.Get('code', Token);
            Assert.AreEqual('MessageTypeUnavailable', Token.AsValue().AsText(), 'code');
            Finding.Get('stepNo', Token);
            Assert.AreEqual(30, Token.AsValue().AsInteger(), 'stepNo');
        end;

        Lib.Cleanup(PostingAuditCodeTok);
        Verify.SetTestAskType('');
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure AssertAskWarningAbsent(Finding: JsonObject)
    var
        Token: JsonToken;
    begin
        Finding.Get('code', Token);
        Assert.AreNotEqual('AskForEachUnbounded', Token.AsValue().AsText(), 'No unbounded warning');
        Assert.AreNotEqual('AskDataConditionWithoutSchema', Token.AsValue().AsText(), 'No schema warning');
        Assert.AreNotEqual('AskTraceDiscarded', Token.AsValue().AsText(), 'No trace warning');
    end;

    local procedure ReplaceAskStepWithFixture()
    var
        Step: Record "Playbook Step ori";
    begin
        Step.Get(PostingAuditCodeTok, 30);
        Step."Message Type" := "Message Type ori"::"Test.Orchestrator.PostingAudit";
        Step.Modify(true);
        Step.Get(PostingAuditCodeTok, 10);
        Step.SetRequestTemplate('{"tableName":"Customer","fieldNumbers":[1,2],"tableView":"WHERE(No.=FILTER(Z135A|Z135B|Z135C|Z135D))","take":4}');
        Step.Modify(true);
    end;

    local procedure ReadCustomerOutcomes(InstanceId: Guid; var SawPass: Boolean; var SawFail: Boolean; var SawUnknown: Boolean; var SawError: Boolean; var FailFindings: Text; var UnknownFindings: Text)
    var
        StepLog: Record "Playbook Step Log ori";
        Workspace: Codeunit "Playbook Workspace ori";
        Request: Text;
        Findings: Text;
        Customers: Integer;
    begin
        StepLog.SetRange("Instance ID", InstanceId);
        StepLog.SetRange("Step No.", 30);
        if StepLog.FindSet() then
            repeat
                Request := StepLog.GetRequestSent();
                AssertPostingAuditRecordContext(Request);
                Customers += 1;
                if Request.Contains('Z135A') then begin
                    SawPass := true;
                    Assert.AreEqual("Playbook Inst. Status ori"::Completed, StepLog.Status, 'pass');
                end;
                if Request.Contains('Z135B') then begin
                    SawFail := true;
                    Assert.AreEqual("Playbook Inst. Status ori"::Cancelled, StepLog.Status, 'fail is not a run failure');
                    Assert.AreEqual(CheckAnsweredNoTok, StepLog."Outcome Note", 'fail says the check answered no');
                    Assert.IsTrue(Workspace.GetValue(FindingsPath(StepLog."Iteration No."), Findings), 'fail findings stored');
                    FailFindings := Findings;
                end;
                if Request.Contains('Z135C') then begin
                    SawUnknown := true;
                    Assert.AreEqual("Playbook Inst. Status ori"::Cancelled, StepLog.Status, 'unknown is not a run failure');
                    Assert.AreEqual(CheckAnsweredNoTok, StepLog."Outcome Note", 'unknown says the check answered no');
                    Assert.IsTrue(Workspace.GetValue(FindingsPath(StepLog."Iteration No."), Findings), 'unknown findings stored');
                    UnknownFindings := Findings;
                end;
                if Request.Contains('Z135D') then begin
                    SawError := true;
                    Assert.AreEqual("Playbook Inst. Status ori"::Failed, StepLog.Status, 'status Error is a technical failure');
                end;
            until StepLog.Next() = 0;
        Assert.AreEqual(4, Customers, 'Step 30 ran once per owned customer');
    end;

    local procedure AssertPostingAuditRecordContext(RequestText: Text)
    var
        Customer: Record Customer;
        Request: JsonObject;
        RecordContext: JsonObject;
        Token: JsonToken;
        CustomerId: Guid;
    begin
        Assert.IsTrue(Request.ReadFrom(RequestText), 'The resolved Ask request is JSON');
        Assert.IsTrue(Request.Get('subject', Token), 'The Ask request includes the subject record context');
        Assert.IsTrue(Token.IsObject(), 'Record context must be an object, not a GUID string');
        RecordContext := Token.AsObject();
        Assert.IsTrue(RecordContext.Get('table', Token), 'Record context identifies the table');
        Assert.AreEqual('Customer', Token.AsValue().AsText(), 'Record context is a Customer');
        Assert.IsTrue(RecordContext.Get('systemId', Token), 'Record context identifies the customer SystemId');
        Assert.IsTrue(Evaluate(CustomerId, Token.AsValue().AsText()), 'The current customer id resolves to a GUID');
        Assert.IsTrue(Customer.GetBySystemId(CustomerId), 'Record context resolves to an existing owned customer');
        AssertContains(RequestText, Customer."No.");
        AssertContains(RequestText, Customer.Name);
    end;

    local procedure FindingsPath(IterationNo: Integer): Text
    begin
        exit('30.' + Format(IterationNo) + '.findings');
    end;

    local procedure NoticeRequest(InstanceId: Guid): Text
    var
        StepLog: Record "Playbook Step Log ori";
    begin
        StepLog.SetRange("Instance ID", InstanceId);
        StepLog.SetRange("Step No.", 90);
        StepLog.FindFirst();
        exit(StepLog.GetRequestSent());
    end;

    local procedure InsertOwnedCustomers()
    begin
        InsertOwnedCustomer('Z135A', 'Posting audit pass');
        InsertOwnedCustomer('Z135B', 'Posting audit fail');
        InsertOwnedCustomer('Z135C', 'Posting audit unknown');
        InsertOwnedCustomer('Z135D', 'Posting audit error');
    end;

    local procedure InsertOwnedCustomer(No: Code[20]; Name: Text[100])
    var
        Customer: Record Customer;
    begin
        Customer.Init();
        Customer."No." := No;
        Customer.Name := Name;
        Customer.Insert(false);
    end;

    local procedure DeleteOwnedCustomers()
    begin
        DeleteOwnedCustomer('Z135A');
        DeleteOwnedCustomer('Z135B');
        DeleteOwnedCustomer('Z135C');
        DeleteOwnedCustomer('Z135D');
    end;

    local procedure DeleteOwnedCustomer(No: Code[20])
    var
        Customer: Record Customer;
    begin
        if Customer.Get(No) then
            Customer.Delete(false);
    end;

    local procedure SetOwnedChatId()
    var
        UserSetup: Record "User Setup ori";
    begin
        HadOwnedChatSetup := UserSetup.Get(UserSecurityId());
        if HadOwnedChatSetup then
            OriginalChatId := UserSetup."Telegram Chat ID ori"
        else begin
            UserSetup.Init();
            UserSetup."User Security ID" := UserSecurityId();
            UserSetup.Insert(false);
        end;
        UserSetup."Telegram Chat ID ori" := OwnedChatIdTok;
        UserSetup.Modify(false);
    end;

    local procedure RestoreOwnedChatId()
    var
        UserSetup: Record "User Setup ori";
    begin
        if not UserSetup.Get(UserSecurityId()) then
            exit;
        if HadOwnedChatSetup then begin
            UserSetup."Telegram Chat ID ori" := OriginalChatId;
            UserSetup.Modify(false);
        end else
            UserSetup.Delete(false);
    end;

    local procedure VerifyCreditControlClean(LanguageId: Integer)
    var
        Verify: Codeunit "Playbook Verify ori";
        Findings: JsonArray;
        PreviousLanguage: Integer;
    begin
        // [SCENARIO] Example 1, the credit-control shape done right, verifies with no findings
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        Examples.BuildCreditControl(CreditCodeTok, 30);

        Verify.GetFindings(CreditCodeTok, Findings);

        Assert.AreEqual(0, Findings.Count(), 'Example 1 has no findings: ' + FindingsText(Findings));
        Lib.Cleanup(CreditCodeTok);
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure VerifyReportClean(LanguageId: Integer)
    var
        Verify: Codeunit "Playbook Verify ori";
        Findings: JsonArray;
        PreviousLanguage: Integer;
    begin
        // [SCENARIO] Example 2, the read-only report, verifies with no findings
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        Examples.BuildOverdueReport(ReportCodeTok);

        Verify.GetFindings(ReportCodeTok, Findings);

        Assert.AreEqual(0, Findings.Count(), 'Example 2 has no findings: ' + FindingsText(Findings));
        Lib.Cleanup(ReportCodeTok);
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure VerifyAntiPattern(LanguageId: Integer; ExpectedStart: Text)
    var
        Verify: Codeunit "Playbook Verify ori";
        Findings: JsonArray;
        Token: JsonToken;
        Finding: JsonObject;
        PreviousLanguage: Integer;
    begin
        // [SCENARIO] Example 3, the ungated forEach write, produces the UnsafeForEachWrite warning and nothing else
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        Examples.BuildCreditControl(AntiPatternCodeTok, 0);

        Verify.GetFindings(AntiPatternCodeTok, Findings);

        Assert.AreEqual(1, Findings.Count(), 'Exactly one finding: ' + FindingsText(Findings));
        Findings.Get(0, Token);
        Finding := Token.AsObject();
        Finding.Get('code', Token);
        Assert.AreEqual('UnsafeForEachWrite', Token.AsValue().AsText(), 'code');
        Finding.Get('severity', Token);
        Assert.AreEqual('warning', Token.AsValue().AsText(), 'severity');
        Finding.Get('stepNo', Token);
        Assert.AreEqual(40, Token.AsValue().AsInteger(), 'stepNo');
        Finding.Get('checkStepNo', Token);
        Assert.AreEqual(30, Token.AsValue().AsInteger(), 'checkStepNo');
        Finding.Get('message', Token);
        Assert.IsTrue(Token.AsValue().AsText().StartsWith(ExpectedStart), 'Localized start expected: ' + ExpectedStart + ' got: ' + Token.AsValue().AsText());
        Lib.Cleanup(AntiPatternCodeTok);
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure StepNumbers() StepNos: List of [Integer]
    begin
        StepNos.AddRange(10, 30, 40, 90);
    end;

    local procedure FindingsText(Findings: JsonArray): Text
    var
        Result: Text;
    begin
        Findings.WriteTo(Result);
        exit(Result);
    end;

    local procedure ToBase64(Value: Text): Text
    var
        Base64Convert: Codeunit "Base64 Convert";
    begin
        exit(Base64Convert.ToBase64(Value));
    end;

    local procedure AssertContains(HelpText: Text; Expected: Text)
    begin
        Assert.IsTrue(HelpText.Contains(Expected), 'The help must contain: ' + Expected);
    end;
}
