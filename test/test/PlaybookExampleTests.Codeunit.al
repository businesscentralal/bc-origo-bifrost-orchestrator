namespace Origo.Bifrost.Orchestrator.Test;

using Microsoft.Foundation.UOM;
using Microsoft.Sales.Customer;
using Microsoft.Sales.History;
using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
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
