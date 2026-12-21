namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.Environment;
using System.TestTools.TestRunner;

codeunit 96401 "Workspace Test"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit Assert;
        Lib: Codeunit "Playbook Test Library ori";
        DispatchHelper: Codeunit "Orch Dispatch Helper ori";
        IsInitialized: Boolean;
        PlaybookATok: Label 'PREVRUN-346A', Locked = true;
        PlaybookBTok: Label 'PREVRUN-346B', Locked = true;
        OtherCompanyTok: Label 'ORCH346 Other Co', Locked = true;
        LastRunTok: Label '_sys.lastRun', Locked = true;
        LastSuccessTok: Label '_sys.lastSuccessfulRun', Locked = true;
        PreviewRequestTok: Label '{"playbookCode":"%1"}', Locked = true;
        HasSucceededTemplateTok: Label '{"tableName":"Playbook Instance ori","fieldNumbers":[1],"tableView":"WHERE(Playbook Code=CONST(%1),Status=CONST(Completed))"}', Locked = true;
        ChangedSinceTemplateTok: Label '{"tableName":"Customer","fieldNumbers":[1],"tableView":"WHERE(SystemModifiedAt=FILTER(>=@_sys.lastSuccessfulRun.startedAt))"}', Locked = true;
        FullLoadTemplateTok: Label '{"tableName":"Customer","fieldNumbers":[1]}', Locked = true;
        ParamInLanguageMsg: Label 'playbookCode description in %1: %2', Locked = true;
        FieldInLanguageMsg: Label 'lastRun.instanceId description in %1', Locked = true;
        ErrorInLanguageMsg: Label 'RecordNotFound message in %1: %2', Locked = true;
        ExampleInLanguageMsg: Label 'example title in %1', Locked = true;
        HelpRowInLanguageMsg: Label '_sys.lastRun.instanceId row in %1', Locked = true;

    local procedure Initialize()
    begin
        if IsInitialized then
            exit;
        IsInitialized := true;
    end;

    [Test]
    procedure SetValueAndGetValue()
    var
        Workspace: Codeunit "Playbook Workspace ori";
        Result: Text;
    begin
        Initialize();
        Workspace.Reset();
        Workspace.SetValue('name', 'hello');
        Assert.IsTrue(Workspace.GetValue('name', Result), 'GetValue should return true');
        Assert.AreEqual('hello', Result, 'Value mismatch');
    end;

    [Test]
    procedure SetTokenAtNestedPath()
    var
        Workspace: Codeunit "Playbook Workspace ori";
        JValue: JsonValue;
        Result: Text;
    begin
        Initialize();
        Workspace.Reset();
        JValue.SetValue('test-value');
        Workspace.SetToken('a.b.c', JValue.AsToken());
        Assert.IsTrue(Workspace.GetValue('a.b.c', Result), 'Nested path should resolve');
        Assert.AreEqual('test-value', Result, 'Nested value mismatch');
    end;

    [Test]
    procedure SetTokenPreservesArray()
    var
        Workspace: Codeunit "Playbook Workspace ori";
        Arr: JsonArray;
        Token: JsonToken;
    begin
        Initialize();
        Workspace.Reset();
        Arr.Add('one');
        Arr.Add('two');
        Workspace.SetToken('items', Arr.AsToken());
        Assert.IsTrue(Workspace.GetToken('items', Token), 'Should get token');
        Assert.IsTrue(Token.IsArray(), 'Token should be array');
        Assert.AreEqual(2, Token.AsArray().Count(), 'Array should have 2 elements');
    end;

    [Test]
    procedure WriteFromResponseWithRename()
    var
        Workspace: Codeunit "Playbook Workspace ori";
        Result: Text;
    begin
        Initialize();
        Workspace.Reset();
        Workspace.WriteFromResponse(10, 0, false,
            '{"result":[{"name":"A"}],"count":1}',
            'result>data,count>total');
        Assert.IsTrue(Workspace.GetValue('10.data', Result), 'Should have 10.data');
        Assert.IsTrue(Workspace.GetValue('10.total', Result), 'Should have 10.total');
        Assert.AreEqual('1', Result, 'Total should be 1');
    end;

    [Test]
    procedure WriteFromResponseIteratedKeying()
    var
        Workspace: Codeunit "Playbook Workspace ori";
        Result: Text;
    begin
        Initialize();
        Workspace.Reset();
        Workspace.WriteFromResponse(20, 0, true, '{"valid":true}', 'valid');
        Workspace.WriteFromResponse(20, 1, true, '{"valid":false}', 'valid');
        Assert.IsTrue(Workspace.GetValue('20.0.valid', Result), 'Iteration 0');
        Assert.AreEqual('true', Result, 'First should be true');
        Assert.IsTrue(Workspace.GetValue('20.1.valid', Result), 'Iteration 1');
        Assert.AreEqual('false', Result, 'Second should be false');
    end;

    [Test]
    procedure WriteFromResponseFirstElement()
    var
        Workspace: Codeunit "Playbook Workspace ori";
        Token: JsonToken;
    begin
        Initialize();
        Workspace.Reset();
        Workspace.WriteFromResponse(10, 0, false,
            '{"result":[{"id":"rec1","fields":{"Name":"Test"}}]}',
            'result[0]>record');
        Assert.IsTrue(Workspace.GetToken('10.record', Token), 'Should have 10.record');
        Assert.IsTrue(Token.IsObject(), 'Should be object, not array');
    end;

    [Test]
    procedure CollectGathersIterations()
    var
        Workspace: Codeunit "Playbook Workspace ori";
        Arr: JsonArray;
    begin
        Initialize();
        Workspace.Reset();
        Workspace.WriteFromResponse(30, 0, true, '{"code":"EA"}', 'code');
        Workspace.WriteFromResponse(30, 1, true, '{"code":"KG"}', 'code');
        Workspace.WriteFromResponse(30, 2, true, '{"code":"HR"}', 'code');
        Assert.IsTrue(Workspace.Collect('30', Arr), 'Collect should succeed');
        Assert.AreEqual(3, Arr.Count(), 'Should have 3 items');
    end;

    [Test]
    procedure ToFilteredTextOnlyIncludesRequestedKeys()
    var
        Workspace: Codeunit "Playbook Workspace ori";
        Filtered: Text;
    begin
        Initialize();
        Workspace.Reset();
        Workspace.SetValue('a', '1');
        Workspace.SetValue('b', '2');
        Workspace.SetValue('c', '3');
        Filtered := Workspace.ToFilteredText('a,c');
        Assert.IsTrue(Filtered.Contains('"a"'), 'Should contain key a');
        Assert.IsTrue(Filtered.Contains('"c"'), 'Should contain key c');
        Assert.IsFalse(Filtered.Contains('"b"'), 'Should not contain key b');
    end;

    [Test]
    procedure ResetClearsAllData()
    var
        Workspace: Codeunit "Playbook Workspace ori";
        Result: Text;
    begin
        Initialize();
        Workspace.Reset();
        Workspace.SetValue('keep', 'data');
        Initialize();
        Workspace.Reset();
        Assert.IsFalse(Workspace.GetValue('keep', Result), 'Data should be cleared after Reset');
    end;

    // ---------------------------------------------------------------------
    // _sys month boundaries (issue #11). Helpers take an explicit date so
    // SeedSystemConstants (Today) is not required for deterministic coverage.
    // ---------------------------------------------------------------------

    [Test]
    procedure LastMonthEnd_TC001_September31DayMonth()
    begin
        // TC001: 2026-09-10 → lastMonthEnd 2026-08-31
        AssertSysMonthBoundaries(DMY2Date(10, 9, 2026), DMY2Date(1, 8, 2026), DMY2Date(31, 8, 2026), DMY2Date(1, 9, 2026));
    end;

    [Test]
    procedure LastMonthEnd_TC002_LeapYearFebruary()
    begin
        // TC002: 2024-03-01 → lastMonthEnd 2024-02-29
        AssertSysMonthBoundaries(DMY2Date(1, 3, 2024), DMY2Date(1, 2, 2024), DMY2Date(29, 2, 2024), DMY2Date(1, 3, 2024));
    end;

    [Test]
    procedure LastMonthEnd_TC003_JanuaryCrossYear()
    begin
        // TC003: 2026-01-15 → lastMonthEnd 2025-12-31
        AssertSysMonthBoundaries(DMY2Date(15, 1, 2026), DMY2Date(1, 12, 2025), DMY2Date(31, 12, 2025), DMY2Date(1, 1, 2026));
    end;

    [Test]
    procedure LastMonthEnd_TC004_May31ToApril30()
    begin
        // TC004: 2026-05-31 → lastMonthEnd 2026-04-30
        AssertSysMonthBoundaries(DMY2Date(31, 5, 2026), DMY2Date(1, 4, 2026), DMY2Date(30, 4, 2026), DMY2Date(1, 5, 2026));
    end;

    [Test]
    procedure LastMonthStartThisMonthStart_TC005_FormulasUnchanged()
    var
        Workspace: Codeunit "Playbook Workspace ori";
        ReferenceDate: Date;
    begin
        // TC005: lastMonthStart / thisMonthStart still use <-CM-1M> and <-CM>
        Initialize();
        ReferenceDate := DMY2Date(10, 9, 2026);
        Assert.AreEqual(CalcDate('<-CM-1M>', ReferenceDate), Workspace.GetFirstDayOfPreviousMonth(ReferenceDate), 'lastMonthStart formula <-CM-1M>');
        Assert.AreEqual(CalcDate('<-CM>', ReferenceDate), Workspace.GetFirstDayOfThisMonth(ReferenceDate), 'thisMonthStart formula <-CM>');
        ReferenceDate := DMY2Date(1, 3, 2024);
        Assert.AreEqual(CalcDate('<-CM-1M>', ReferenceDate), Workspace.GetFirstDayOfPreviousMonth(ReferenceDate), 'lastMonthStart leap');
        Assert.AreEqual(CalcDate('<-CM>', ReferenceDate), Workspace.GetFirstDayOfThisMonth(ReferenceDate), 'thisMonthStart leap');
        ReferenceDate := DMY2Date(15, 1, 2026);
        Assert.AreEqual(CalcDate('<-CM-1M>', ReferenceDate), Workspace.GetFirstDayOfPreviousMonth(ReferenceDate), 'lastMonthStart Jan');
        Assert.AreEqual(CalcDate('<-CM>', ReferenceDate), Workspace.GetFirstDayOfThisMonth(ReferenceDate), 'thisMonthStart Jan');
        ReferenceDate := DMY2Date(31, 5, 2026);
        Assert.AreEqual(CalcDate('<-CM-1M>', ReferenceDate), Workspace.GetFirstDayOfPreviousMonth(ReferenceDate), 'lastMonthStart May31');
        Assert.AreEqual(CalcDate('<-CM>', ReferenceDate), Workspace.GetFirstDayOfThisMonth(ReferenceDate), 'thisMonthStart May31');
    end;

    local procedure AssertSysMonthBoundaries(ReferenceDate: Date; ExpectedLastMonthStart: Date; ExpectedLastMonthEnd: Date; ExpectedThisMonthStart: Date)
    var
        Workspace: Codeunit "Playbook Workspace ori";
    begin
        Initialize();
        Assert.AreEqual(ExpectedLastMonthEnd, Workspace.GetLastDayOfPreviousMonth(ReferenceDate), 'lastMonthEnd');
        Assert.AreEqual(ExpectedLastMonthStart, Workspace.GetFirstDayOfPreviousMonth(ReferenceDate), 'lastMonthStart');
        Assert.AreEqual(ExpectedThisMonthStart, Workspace.GetFirstDayOfThisMonth(ReferenceDate), 'thisMonthStart');
        // Production formulas for starts (regression): helpers must match CalcDate
        Assert.AreEqual(CalcDate('<-CM-1M>', ReferenceDate), Workspace.GetFirstDayOfPreviousMonth(ReferenceDate), 'lastMonthStart CalcDate');
        Assert.AreEqual(CalcDate('<-CM>', ReferenceDate), Workspace.GetFirstDayOfThisMonth(ReferenceDate), 'thisMonthStart CalcDate');
        Assert.AreEqual(CalcDate('<-CM-1D>', ReferenceDate), Workspace.GetLastDayOfPreviousMonth(ReferenceDate), 'lastMonthEnd CalcDate');
    end;

    // ---------------------------------------------------------------------
    // Issue #346: _sys.lastRun and _sys.lastSuccessfulRun. Every scenario runs in
    // en-US (1033) and is-IS (1039); status values are enum names in both.
    // ---------------------------------------------------------------------

    [Test]
    procedure PreviousRuns_T1_FirstRun_BlocksLeftOut()
    begin
        VerifyFirstRun(1033);
        VerifyFirstRun(1039);
    end;

    [Test]
    procedure PreviousRuns_T2_PreviousSuccess_BothBlocks()
    begin
        VerifyPreviousSuccess(1033);
        VerifyPreviousSuccess(1039);
    end;

    [Test]
    procedure PreviousRuns_T3_FailureAfterSuccess()
    begin
        VerifyFailureAfterSuccess(1033);
        VerifyFailureAfterSuccess(1039);
    end;

    [Test]
    procedure PreviousRuns_T4_Cancelled()
    begin
        VerifyCancelled(1033);
        VerifyCancelled(1039);
    end;

    [Test]
    procedure PreviousRuns_T5_RunningIgnored()
    begin
        VerifyRunningIgnored(1033);
        VerifyRunningIgnored(1039);
    end;

    [Test]
    procedure PreviousRuns_T6_CurrentRunExcluded_EndToEnd()
    begin
        VerifyCurrentRunExcluded(1033);
        VerifyCurrentRunExcluded(1039);
    end;

    [Test]
    procedure PreviousRuns_T7_OtherPlaybookIgnored()
    begin
        VerifyOtherPlaybookIgnored(1033);
        VerifyOtherPlaybookIgnored(1039);
    end;

    [Test]
    procedure PreviousRuns_T8_OtherCompanyIgnored()
    begin
        VerifyOtherCompanyIgnored(1033);
        VerifyOtherCompanyIgnored(1039);
    end;

    [Test]
    procedure PreviousRuns_T9_Preview()
    begin
        VerifyPreview(1033);
        VerifyPreview(1039);
    end;

    /// <summary>
    /// AC8: the help's worked example, run end to end. Step 5 (Check) asks whether the playbook has a Completed
    /// run, step 10 reads the customers changed since _sys.lastSuccessfulRun.startedAt (Start condition Exists),
    /// step 20 is the full load. The first run takes the full load; the second takes the changed-since step, which
    /// proves that the DateTime FILTER in tableView accepts the ISO 8601 UTC value as written.
    /// </summary>
    [Test]
    procedure PreviousRuns_WorkedExample_ChangedSinceLastSuccess()
    begin
        VerifyWorkedExample(1033);
        VerifyWorkedExample(1039);
    end;

    [Test]
    procedure PreviousRuns_LegacyRowWithoutEnd_FinishedAtLeftOut()
    var
        Workspace: Codeunit "Playbook Workspace ori";
        PreviousId: Guid;
    begin
        // [GIVEN] A Completed instance with no Completed At (legacy row)
        Initialize();
        CleanupHistory();
        PreviousId := InsertInstance(PlaybookATok, "Playbook Inst. Status ori"::Completed, Stamp(-1, 020000T), 0DT);
        // [WHEN] A run starts
        Workspace.Reset();
        Workspace.BeginRun(PlaybookATok, '', CreateGuid());
        // [THEN] Both blocks name it, without finishedAt
        AssertBlock(Workspace, LastRunTok, PreviousId, 'Completed', Stamp(-1, 020000T), 0DT);
        AssertBlock(Workspace, LastSuccessTok, PreviousId, '', Stamp(-1, 020000T), 0DT);
        CleanupHistory();
    end;

    [Test]
    procedure PreviousRuns_UnresolvedReferenceWhenNoSuccess()
    var
        Workspace: Codeunit "Playbook Workspace ori";
        JsonHelper: Codeunit "Playbook JSON Helper ori";
    begin
        // [GIVEN] Only a failed run: lastRun exists, lastSuccessfulRun is left out (AC4)
        Initialize();
        CleanupHistory();
        InsertInstance(PlaybookATok, "Playbook Inst. Status ori"::Failed, Stamp(-1, 020000T), Stamp(-1, 020100T));
        Workspace.Reset();
        Workspace.BeginRun(PlaybookATok, '', CreateGuid());
        // [THEN] An Exists condition on the success block is false and on lastRun true
        Assert.IsFalse(JsonHelper.EvaluateCondition(Workspace.GetData(), '_sys.lastSuccessfulRun.startedAt', "Playbook Cond. Operator ori"::Exists, ''), 'lastSuccessfulRun Exists is false');
        Assert.IsTrue(JsonHelper.EvaluateCondition(Workspace.GetData(), '_sys.lastRun.startedAt', "Playbook Cond. Operator ori"::Exists, ''), 'lastRun Exists is true');
        CleanupHistory();
    end;

    [Test]
    procedure PreviousRuns_HelpAndContract_Translated()
    begin
        // [SCENARIO] #346 amend: the new help rows and Preview contract text answer in the language of the call (1033 and 1039)
        VerifyHelpAndContractLanguage(1033, 'A playbook code. When sent, _sys also holds lastRun', 'The playbook instance of that run.', 'No playbook has the code <playbookCode>.', 'Instance of the newest ended run (Completed, Failed or Cancelled)', 'Preview the previous runs of a playbook');
        VerifyHelpAndContractLanguage(1039, 'Kóði verkáætlunar. Þegar hann er sendur geymir _sys einnig lastRun', 'Tilvik verkáætlunar fyrir þá keyrslu.', 'Engin verkáætlun hefur kóðann <playbookCode>.', 'Tilvik nýjustu keyrslu sem lauk (Completed, Failed eða Cancelled)', 'Forskoða fyrri keyrslur verkáætlunar');
    end;

    local procedure VerifyHelpAndContractLanguage(LanguageId: Integer; ExpectedParameter: Text; ExpectedResponseField: Text; ExpectedError: Text; ExpectedHelpRow: Text; ExpectedExample: Text)
    var
        TempArgument: Record "Message Argument ori" temporary;
        PreviewMsg: Codeunit "Workspace Preview Msg ori";
        Parameters: JsonArray;
        Errors: JsonArray;
        Examples: JsonArray;
        Response: JsonObject;
        ResponseJson: JsonObject;
        Token: JsonToken;
        ContractText: Text;
        Markdown: Text;
        PreviousLanguage: Integer;
    begin
        // [GIVEN] The session language
        Initialize();
        PreviousLanguage := SwitchLanguage(LanguageId);

        // [WHEN] The Preview contract is read
        PreviewMsg.GetParameters(Parameters);
        PreviewMsg.GetResponse(Response);
        PreviewMsg.GetErrors(Errors);
        PreviewMsg.GetExamples(Examples);
        // [THEN] The playbookCode parameter, the lastRun fields, the RecordNotFound error and the example title are in that language
        Parameters.WriteTo(ContractText);
        Assert.IsTrue(ContractText.Contains(ExpectedParameter), StrSubstNo(ParamInLanguageMsg, LanguageId, ContractText));
        Response.WriteTo(ContractText);
        Assert.IsTrue(ContractText.Contains(ExpectedResponseField), StrSubstNo(FieldInLanguageMsg, LanguageId));
        Errors.WriteTo(ContractText);
        Assert.IsTrue(ContractText.Contains(ExpectedError), StrSubstNo(ErrorInLanguageMsg, LanguageId, ContractText));
        Examples.WriteTo(ContractText);
        Assert.IsTrue(ContractText.Contains(ExpectedExample), StrSubstNo(ExampleInLanguageMsg, LanguageId));

        // [WHEN] Help.Orchestrator.Get runs through the dispatcher with the message language set to that language (#395)
        CreateArgument(TempArgument, '{}');
        DispatchHelper.ExecuteInLanguage("Message Type ori"::"Help.Orchestrator.Get", TempArgument, LanguageId);
        ResponseJson := TempArgument.GetResponseJson();
        ResponseJson.SelectToken('result.markdown', Token);
        Markdown := Token.AsValue().AsText();
        // [THEN] The new _sys.lastRun.instanceId row is in that language; the path and status names stay invariant
        Assert.IsTrue(Markdown.Contains('| `_sys.lastRun.instanceId` | `4f6c2a0e-…` | ' + ExpectedHelpRow), StrSubstNo(HelpRowInLanguageMsg, LanguageId));

        GlobalLanguage(PreviousLanguage);
    end;

    local procedure VerifyFirstRun(LanguageId: Integer)
    var
        Workspace: Codeunit "Playbook Workspace ori";
        JsonHelper: Codeunit "Playbook JSON Helper ori";
        PreviousLanguage: Integer;
    begin
        // [GIVEN] No instance of the playbook
        Initialize();
        PreviousLanguage := SwitchLanguage(LanguageId);
        CleanupHistory();
        // [WHEN] A run starts
        Workspace.Reset();
        Workspace.BeginRun(PlaybookATok, '', CreateGuid());
        // [THEN] Both blocks are left out, the rest of _sys is unchanged, and Exists is false
        AssertNoBlock(Workspace, LastRunTok);
        AssertNoBlock(Workspace, LastSuccessTok);
        AssertHasPath(Workspace, '_sys.today');
        Assert.IsFalse(JsonHelper.EvaluateCondition(Workspace.GetData(), '_sys.lastRun', "Playbook Cond. Operator ori"::Exists, ''), '_sys.lastRun Exists is false');
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure VerifyPreviousSuccess(LanguageId: Integer)
    var
        Workspace: Codeunit "Playbook Workspace ori";
        PreviousId: Guid;
        PreviousLanguage: Integer;
    begin
        // [GIVEN] One Completed instance
        Initialize();
        PreviousLanguage := SwitchLanguage(LanguageId);
        CleanupHistory();
        PreviousId := InsertInstance(PlaybookATok, "Playbook Inst. Status ori"::Completed, Stamp(-1, 020002T), Stamp(-1, 020058T));
        // [WHEN] A run starts
        Workspace.Reset();
        Workspace.BeginRun(PlaybookATok, '', CreateGuid());
        // [THEN] Both blocks are that instance, with ISO 8601 timestamps
        AssertBlock(Workspace, LastRunTok, PreviousId, 'Completed', Stamp(-1, 020002T), Stamp(-1, 020058T));
        AssertBlock(Workspace, LastSuccessTok, PreviousId, '', Stamp(-1, 020002T), Stamp(-1, 020058T));
        CleanupHistory();
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure VerifyFailureAfterSuccess(LanguageId: Integer)
    var
        Workspace: Codeunit "Playbook Workspace ori";
        SuccessId: Guid;
        FailedId: Guid;
        PreviousLanguage: Integer;
    begin
        // [GIVEN] An older Completed and a newer Failed instance
        Initialize();
        PreviousLanguage := SwitchLanguage(LanguageId);
        CleanupHistory();
        SuccessId := InsertInstance(PlaybookATok, "Playbook Inst. Status ori"::Completed, Stamp(-2, 020002T), Stamp(-2, 020058T));
        FailedId := InsertInstance(PlaybookATok, "Playbook Inst. Status ori"::Failed, Stamp(-1, 020003T), Stamp(-1, 020110T));
        // [WHEN] A run starts
        Workspace.Reset();
        Workspace.BeginRun(PlaybookATok, '', CreateGuid());
        // [THEN] lastRun is the failure, lastSuccessfulRun the older success
        AssertBlock(Workspace, LastRunTok, FailedId, 'Failed', Stamp(-1, 020003T), Stamp(-1, 020110T));
        AssertBlock(Workspace, LastSuccessTok, SuccessId, '', Stamp(-2, 020002T), Stamp(-2, 020058T));
        CleanupHistory();
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure VerifyCancelled(LanguageId: Integer)
    var
        Workspace: Codeunit "Playbook Workspace ori";
        SuccessId: Guid;
        CancelledId: Guid;
        PreviousLanguage: Integer;
    begin
        // [GIVEN] An older Completed and a newer Cancelled instance
        Initialize();
        PreviousLanguage := SwitchLanguage(LanguageId);
        CleanupHistory();
        SuccessId := InsertInstance(PlaybookATok, "Playbook Inst. Status ori"::Completed, Stamp(-2, 020000T), Stamp(-2, 020100T));
        CancelledId := InsertInstance(PlaybookATok, "Playbook Inst. Status ori"::Cancelled, Stamp(-1, 020000T), Stamp(-1, 020005T));
        // [WHEN] A run starts
        Workspace.Reset();
        Workspace.BeginRun(PlaybookATok, '', CreateGuid());
        // [THEN] lastRun is Cancelled, lastSuccessfulRun the earlier success
        AssertBlock(Workspace, LastRunTok, CancelledId, 'Cancelled', Stamp(-1, 020000T), Stamp(-1, 020005T));
        AssertBlock(Workspace, LastSuccessTok, SuccessId, '', Stamp(-2, 020000T), Stamp(-2, 020100T));
        CleanupHistory();
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure VerifyRunningIgnored(LanguageId: Integer)
    var
        Workspace: Codeunit "Playbook Workspace ori";
        SuccessId: Guid;
        PreviousLanguage: Integer;
    begin
        // [GIVEN] A Completed instance, then a newer Running and a newer Draft instance
        Initialize();
        PreviousLanguage := SwitchLanguage(LanguageId);
        CleanupHistory();
        SuccessId := InsertInstance(PlaybookATok, "Playbook Inst. Status ori"::Completed, Stamp(-2, 020000T), Stamp(-2, 020100T));
        InsertInstance(PlaybookATok, "Playbook Inst. Status ori"::Running, Stamp(-1, 020000T), 0DT);
        InsertInstance(PlaybookATok, "Playbook Inst. Status ori"::Draft, Stamp(-1, 030000T), 0DT);
        // [WHEN] A run starts
        Workspace.Reset();
        Workspace.BeginRun(PlaybookATok, '', CreateGuid());
        // [THEN] Both blocks ignore Running and Draft
        AssertBlock(Workspace, LastRunTok, SuccessId, 'Completed', Stamp(-2, 020000T), Stamp(-2, 020100T));
        AssertBlock(Workspace, LastSuccessTok, SuccessId, '', Stamp(-2, 020000T), Stamp(-2, 020100T));
        CleanupHistory();
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure VerifyCurrentRunExcluded(LanguageId: Integer)
    var
        Workspace: Codeunit "Playbook Workspace ori";
        FirstInstanceId: Guid;
        SecondInstanceId: Guid;
        PreviousLanguage: Integer;
    begin
        // [GIVEN] A playbook without steps, run once through the runner
        Initialize();
        PreviousLanguage := SwitchLanguage(LanguageId);
        CleanupHistory();
        Lib.CreatePlaybook(PlaybookATok);
        Lib.RunPlaybook(PlaybookATok, FirstInstanceId);
        // [THEN] The first run saw no previous run
        AssertNoBlock(Workspace, LastRunTok);
        // [WHEN] It runs again
        Lib.RunPlaybook(PlaybookATok, SecondInstanceId);
        // [THEN] The second run sees the first, never itself
        Assert.AreNotEqual(FirstInstanceId, SecondInstanceId, 'Two runs, two instances');
        AssertTextAt(Workspace, '_sys.lastRun.instanceId', Format(FirstInstanceId, 0, 4));
        AssertTextAt(Workspace, '_sys.lastRun.status', 'Completed');
        AssertTextAt(Workspace, '_sys.lastSuccessfulRun.instanceId', Format(FirstInstanceId, 0, 4));
        AssertTextAt(Workspace, '_run.instanceId', Format(SecondInstanceId, 0, 4));
        Lib.Cleanup(PlaybookATok);
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure VerifyOtherPlaybookIgnored(LanguageId: Integer)
    var
        Workspace: Codeunit "Playbook Workspace ori";
        PreviousLanguage: Integer;
    begin
        // [GIVEN] Ended instances of playbook B only
        Initialize();
        PreviousLanguage := SwitchLanguage(LanguageId);
        CleanupHistory();
        InsertInstance(PlaybookBTok, "Playbook Inst. Status ori"::Completed, Stamp(-1, 020000T), Stamp(-1, 020100T));
        InsertInstance(PlaybookBTok, "Playbook Inst. Status ori"::Failed, Stamp(-1, 030000T), Stamp(-1, 030100T));
        // [WHEN] Playbook A starts
        Workspace.Reset();
        Workspace.BeginRun(PlaybookATok, '', CreateGuid());
        // [THEN] B's history does not count for A
        AssertNoBlock(Workspace, LastRunTok);
        AssertNoBlock(Workspace, LastSuccessTok);
        CleanupHistory();
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure VerifyOtherCompanyIgnored(LanguageId: Integer)
    var
        Company: Record Company;
        OtherInstance: Record "Playbook Instance ori";
        Workspace: Codeunit "Playbook Workspace ori";
        OtherCompanyName: Text[30];
        CreatedCompany: Boolean;
        PreviousLanguage: Integer;
    begin
        // [GIVEN] A Completed instance of the same playbook code in another company
        Initialize();
        PreviousLanguage := SwitchLanguage(LanguageId);
        CleanupHistory();
        Company.SetFilter(Name, '<>%1', CompanyName());
        if Company.FindFirst() then
            OtherCompanyName := Company.Name
        else begin
            Company.Init();
            Company.Name := OtherCompanyTok;
            Company.Insert();
            OtherCompanyName := Company.Name;
            CreatedCompany := true;
        end;
        OtherInstance.ChangeCompany(OtherCompanyName);
        OtherInstance.Init();
        OtherInstance.ID := CreateGuid();
        OtherInstance."Playbook Code" := PlaybookATok;
        OtherInstance.Status := OtherInstance.Status::Completed;
        OtherInstance."Started At" := Stamp(-1, 020000T);
        OtherInstance."Completed At" := Stamp(-1, 020100T);
        OtherInstance.Insert();
        Commit();
        // [WHEN] The playbook starts in this company
        Workspace.Reset();
        Workspace.BeginRun(PlaybookATok, '', CreateGuid());
        // [THEN] The other company's run does not count
        AssertNoBlock(Workspace, LastRunTok);
        AssertNoBlock(Workspace, LastSuccessTok);
        OtherInstance.Delete();
        if CreatedCompany then
            if Company.Get(OtherCompanyName) then
                Company.Delete();
        Commit();
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure VerifyPreview(LanguageId: Integer)
    var
        TempArgument: Record "Message Argument ori" temporary;
        TempArgument2: Record "Message Argument ori" temporary;
        TempArgument3: Record "Message Argument ori" temporary;
        SuccessId: Guid;
        FailedId: Guid;
        ResponseJson: JsonObject;
        SysToken: JsonToken;
        Token: JsonToken;
        PreviousLanguage: Integer;
    begin
        // [GIVEN] A playbook with a Completed and a newer Failed instance
        Initialize();
        PreviousLanguage := SwitchLanguage(LanguageId);
        CleanupHistory();
        Lib.CreatePlaybook(PlaybookATok);
        SuccessId := InsertInstance(PlaybookATok, "Playbook Inst. Status ori"::Completed, Stamp(-2, 020000T), Stamp(-2, 020100T));
        FailedId := InsertInstance(PlaybookATok, "Playbook Inst. Status ori"::Failed, Stamp(-1, 020000T), Stamp(-1, 020100T));
        Commit();

        // [WHEN] Workspace.Preview is called with playbookCode
        CreateArgument(TempArgument, StrSubstNo(PreviewRequestTok, PlaybookATok));
        DispatchHelper.Execute("Message Type ori"::"Orchestrator.Workspace.Preview", TempArgument);
        // [THEN] _sys holds both blocks
        ResponseJson := TempArgument.GetResponseJson();
        ResponseJson.Get('status', Token);
        Assert.AreEqual('Success', Token.AsValue().AsText(), 'Preview with playbookCode succeeds');
        ResponseJson.Get('_sys', SysToken);
        Assert.IsTrue(SysToken.SelectToken('lastRun.instanceId', Token), 'lastRun in preview');
        Assert.AreEqual(Format(FailedId, 0, 4), Token.AsValue().AsText(), 'preview lastRun.instanceId');
        Assert.IsTrue(SysToken.SelectToken('lastRun.status', Token), 'lastRun.status in preview');
        Assert.AreEqual('Failed', Token.AsValue().AsText(), 'preview lastRun.status');
        Assert.IsTrue(SysToken.SelectToken('lastSuccessfulRun.instanceId', Token), 'lastSuccessfulRun in preview');
        Assert.AreEqual(Format(SuccessId, 0, 4), Token.AsValue().AsText(), 'preview lastSuccessfulRun.instanceId');

        // [WHEN] Workspace.Preview is called without playbookCode
        CreateArgument(TempArgument2, '{}');
        DispatchHelper.Execute("Message Type ori"::"Orchestrator.Workspace.Preview", TempArgument2);
        // [THEN] Both blocks are left out
        ResponseJson := TempArgument2.GetResponseJson();
        ResponseJson.Get('_sys', SysToken);
        Assert.IsFalse(SysToken.AsObject().Contains('lastRun'), 'no lastRun without playbookCode');
        Assert.IsFalse(SysToken.AsObject().Contains('lastSuccessfulRun'), 'no lastSuccessfulRun without playbookCode');

        // [WHEN] Workspace.Preview is called with an unknown playbookCode
        CreateArgument(TempArgument3, '{"playbookCode":"NO-SUCH-346"}');
        asserterror DispatchHelper.Execute("Message Type ori"::"Orchestrator.Workspace.Preview", TempArgument3);
        // [THEN] The standard not-found error names the code (en-US and is-IS)
        Assert.IsTrue(GetLastErrorText().Contains('NO-SUCH-346'), 'the error names the code: ' + GetLastErrorText());

        Lib.Cleanup(PlaybookATok);
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure VerifyWorkedExample(LanguageId: Integer)
    var
        Instance: Record "Playbook Instance ori";
        FirstInstanceId: Guid;
        SecondInstanceId: Guid;
        PreviousLanguage: Integer;
    begin
        // [GIVEN] The worked example playbook, never run
        Initialize();
        PreviousLanguage := SwitchLanguage(LanguageId);
        CleanupHistory();
        Lib.CreatePlaybook(PlaybookATok);
        Lib.AddStep(PlaybookATok, 5, "Playbook Step Type ori"::Check, "Message Type ori"::"Data.Records.Get", StrSubstNo(HasSucceededTemplateTok, PlaybookATok), 0, '', 0);
        Lib.AddNoOfRecordsCondition(PlaybookATok, 5);
        Lib.AddStep(PlaybookATok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Records.Get", ChangedSinceTemplateTok, 0, '', 0);
        Lib.AddCondition(PlaybookATok, 10, "Playbook Cond. Type ori"::Start, 10000, '_sys.lastSuccessfulRun.startedAt', "Playbook Cond. Operator ori"::Exists, '');
        Lib.AddStatusSuccessCondition(PlaybookATok, 10);
        Lib.AddStep(PlaybookATok, 20, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Records.Get", FullLoadTemplateTok, 0, '', 0);
        Lib.AddStatusSuccessCondition(PlaybookATok, 20);
        Lib.SetNextSteps(PlaybookATok, 5, 10, 20);
        Lib.SetNextSteps(PlaybookATok, 10, 0, 0);

        // [WHEN] It runs the first time
        Lib.RunPlaybook(PlaybookATok, FirstInstanceId);
        // [THEN] The check answers no, the full load runs, the changed-since step does not, and the run is Completed
        Instance.Get(FirstInstanceId);
        Assert.AreEqual(Instance.Status::Completed, Instance.Status, 'First run Completed: ' + Instance."Error Text");
        Assert.IsFalse(HasStepLog(FirstInstanceId, 10), 'First run: changed-since step not reached');
        AssertStepCompleted(FirstInstanceId, 20, 'First run: full load');

        // [WHEN] It runs again
        Lib.RunPlaybook(PlaybookATok, SecondInstanceId);
        // [THEN] The check answers yes and the changed-since step succeeds with the ISO 8601 filter; no full load
        Instance.Get(SecondInstanceId);
        Assert.AreEqual(Instance.Status::Completed, Instance.Status, 'Second run Completed: ' + Instance."Error Text");
        AssertStepCompleted(SecondInstanceId, 10, 'Second run: changed since the last successful run');
        Assert.IsFalse(HasStepLog(SecondInstanceId, 20), 'Second run: no full load');

        Lib.Cleanup(PlaybookATok);
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure HasStepLog(InstanceId: Guid; StepNo: Integer): Boolean
    var
        StepLog: Record "Playbook Step Log ori";
    begin
        StepLog.SetRange("Instance ID", InstanceId);
        StepLog.SetRange("Step No.", StepNo);
        exit(not StepLog.IsEmpty());
    end;

    local procedure AssertStepCompleted(InstanceId: Guid; StepNo: Integer; What: Text)
    var
        StepLog: Record "Playbook Step Log ori";
    begin
        StepLog.SetRange("Instance ID", InstanceId);
        StepLog.SetRange("Step No.", StepNo);
        Assert.IsTrue(StepLog.FindFirst(), What + ': no step log');
        Assert.AreEqual(StepLog.Status::Completed, StepLog.Status, What + ': ' + StepLog."Error Text");
    end;

    local procedure InsertInstance(PlaybookCode: Code[20]; Status: Enum "Playbook Inst. Status ori"; StartedAt: DateTime; CompletedAt: DateTime): Guid
    var
        Instance: Record "Playbook Instance ori";
    begin
        Instance.Init();
        Instance.ID := CreateGuid();
        Instance."Playbook Code" := PlaybookCode;
        Instance.Status := Status;
        Instance."Started At" := StartedAt;
        Instance."Completed At" := CompletedAt;
        Instance.Insert();
        // Workspace.Reset seeds _who through a Codeunit.Run dispatch, which needs no open write transaction.
        Commit();
        exit(Instance.ID);
    end;

    local procedure Stamp(DaysFromToday: Integer; AtTime: Time): DateTime
    begin
        exit(CreateDateTime(Today() + DaysFromToday, AtTime));
    end;

    local procedure CleanupHistory()
    var
        Instance: Record "Playbook Instance ori";
    begin
        Instance.SetFilter("Playbook Code", '%1|%2', PlaybookATok, PlaybookBTok);
        Instance.DeleteAll();
        Lib.Cleanup(PlaybookATok);
        Lib.Cleanup(PlaybookBTok);
    end;

    local procedure SwitchLanguage(LanguageId: Integer) PreviousLanguage: Integer
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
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

    local procedure AssertBlock(var Workspace: Codeunit "Playbook Workspace ori"; BlockPath: Text; ExpectedId: Guid; ExpectedStatus: Text; ExpectedStart: DateTime; ExpectedFinish: DateTime)
    var
        Token: JsonToken;
    begin
        AssertTextAt(Workspace, BlockPath + '.instanceId', Format(ExpectedId, 0, 4));
        if ExpectedStatus <> '' then
            AssertTextAt(Workspace, BlockPath + '.status', ExpectedStatus)
        else
            Assert.IsFalse(Workspace.GetToken(BlockPath + '.status', Token), BlockPath + ' has no status');
        AssertTextAt(Workspace, BlockPath + '.startedAt', Format(ExpectedStart, 0, 9));
        if ExpectedFinish <> 0DT then
            AssertTextAt(Workspace, BlockPath + '.finishedAt', Format(ExpectedFinish, 0, 9))
        else
            Assert.IsFalse(Workspace.GetToken(BlockPath + '.finishedAt', Token), BlockPath + ' has no finishedAt');
    end;

    local procedure AssertTextAt(var Workspace: Codeunit "Playbook Workspace ori"; Path: Text; Expected: Text)
    var
        Token: JsonToken;
    begin
        Assert.IsTrue(Workspace.GetToken(Path, Token), 'Missing ' + Path);
        Assert.AreEqual(Expected, Token.AsValue().AsText(), Path);
    end;

    local procedure AssertNoBlock(var Workspace: Codeunit "Playbook Workspace ori"; Path: Text)
    var
        Token: JsonToken;
    begin
        Assert.IsFalse(Workspace.GetToken(Path, Token), Path + ' must be left out');
    end;

    local procedure AssertHasPath(var Workspace: Codeunit "Playbook Workspace ori"; Path: Text)
    var
        Token: JsonToken;
    begin
        Assert.IsTrue(Workspace.GetToken(Path, Token), 'Missing ' + Path);
    end;
}
