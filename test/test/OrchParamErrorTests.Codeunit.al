namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.Reflection;
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;
using System.Threading;

/// <summary>
/// Issue #244: a missing or unknown parameter of the Entry, JobQueueEntry, Playbook and Report types answers
/// MissingParameter, RecordNotFound, InvalidParameter or InvalidParameterFormat with the parameter name and a
/// nextStep, not the generic BusinessCentralError.
/// Issue #527: Event.Preview refuses a bad days or webhook in the same form.
/// Issue #526: a playbook or recurring template code that is too long is refused, never cut off to another record's code.
/// </summary>
codeunit 96447 "Orch Param Error Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        PlaybookLib: Codeunit "Playbook Test Library ori";
        LongCodePlaybookTok: Label 'TST526-ABCDEFGHIJKLM', Locked = true;
        LongCodeTemplateTok: Label 'TPL526-ABCDEFGHIJKLM', Locked = true;
        ParentPlaybookTok: Label 'TST526-PARENT', Locked = true;
        ShortPlaybookTok: Label 'TST526-SHORT', Locked = true;
        PreviewLineTok: Label 'TST527-LINE', Locked = true;

    /// <summary>Playbook.Run without playbookCode or subject answers MissingParameter on playbookCode.</summary>
    [Test]
    procedure Scenario_PlaybookRun_MissingCode_AnswersMissingParameter()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Playbook Msg Handler ori";
    begin
        // [GIVEN] A request with no playbookCode and no subject.
        CreateArgument(TempArgument, '{}');
        // [WHEN] Playbook.Run executes.
        asserterror Handler.ExecuteRun(TempArgument);
        // [THEN] One structured MissingParameter error names playbookCode and says what to do.
        AssertSingleError(TempArgument, 'MissingParameter', 'playbookCode', '');
    end;

    /// <summary>Playbook.Run with a code that no playbook has answers RecordNotFound with the code received.</summary>
    [Test]
    procedure Scenario_PlaybookRun_UnknownCode_AnswersRecordNotFound()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Playbook Msg Handler ori";
    begin
        // [GIVEN] A playbook code that does not exist.
        CreateArgument(TempArgument, '{"playbookCode":"NOSUCH-244"}');
        // [WHEN] Playbook.Run executes.
        asserterror Handler.ExecuteRun(TempArgument);
        // [THEN] RecordNotFound on playbookCode, with the received code.
        AssertSingleError(TempArgument, 'RecordNotFound', 'playbookCode', 'NOSUCH-244');
    end;

    /// <summary>Playbook.Verify with an unknown code answers RecordNotFound too.</summary>
    [Test]
    procedure Scenario_PlaybookVerify_UnknownCode_AnswersRecordNotFound()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Verify: Codeunit "Playbook Verify ori";
    begin
        // [GIVEN] A playbook code that does not exist, sent as the subject.
        CreateArgument(TempArgument, '{}');
        TempArgument.Subject := 'NOSUCH-244';
        TempArgument.Modify();
        // [WHEN] Playbook.Verify executes.
        asserterror Verify.ExecuteVerify(TempArgument);
        // [THEN] RecordNotFound on playbookCode.
        AssertSingleError(TempArgument, 'RecordNotFound', 'playbookCode', 'NOSUCH-244');
    end;

    /// <summary>Entry.Run without an id answers MissingParameter on id.</summary>
    [Test]
    procedure Scenario_EntryRun_MissingId_AnswersMissingParameter()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "SE Msg Handler ori";
    begin
        // [GIVEN] A request without id and without a GUID subject.
        CreateArgument(TempArgument, '{}');
        // [WHEN] Entry.Run executes.
        asserterror Handler.ExecuteRun(TempArgument);
        // [THEN] MissingParameter on id.
        AssertSingleError(TempArgument, 'MissingParameter', 'id', '');
    end;

    /// <summary>Entry.Restart with a GUID that no orchestrator entry has answers RecordNotFound (edge: well-formed but unknown).</summary>
    [Test]
    procedure Scenario_EntryRestart_UnknownId_AnswersRecordNotFound()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "SE Msg Handler ori";
        UnknownId: Guid;
    begin
        // [GIVEN] A new GUID that no entry has.
        UnknownId := CreateGuid();
        CreateArgument(TempArgument, '{"id":"' + Format(UnknownId, 0, 4) + '"}');
        // [WHEN] Entry.Restart executes.
        asserterror Handler.ExecuteRestart(TempArgument);
        // [THEN] RecordNotFound on id, with the GUID received.
        AssertSingleError(TempArgument, 'RecordNotFound', 'id', Format(UnknownId, 0, 4));
    end;

    /// <summary>JobQueueEntry.Restart with an unknown SystemId answers RecordNotFound.</summary>
    [Test]
    procedure Scenario_JobQueueEntryRestart_UnknownId_AnswersRecordNotFound()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Entry Msg Handler ori";
        UnknownId: Guid;
    begin
        // [GIVEN] A new GUID that no Job Queue Entry has.
        UnknownId := CreateGuid();
        CreateArgument(TempArgument, '{"id":"' + Format(UnknownId, 0, 4) + '"}');
        // [WHEN] JobQueueEntry.Restart executes.
        asserterror Handler.ExecuteRestart(TempArgument);
        // [THEN] RecordNotFound on id.
        AssertSingleError(TempArgument, 'RecordNotFound', 'id', Format(UnknownId, 0, 4));
    end;

    /// <summary>Report.Get without reportId answers MissingParameter on reportId.</summary>
    [Test]
    procedure Scenario_ReportGet_MissingReportId_AnswersMissingParameter()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Report Msg Handler ori";
    begin
        CreateArgument(TempArgument, '{}');
        asserterror Handler.ExecuteGet(TempArgument);
        AssertSingleError(TempArgument, 'MissingParameter', 'reportId', '');
    end;

    /// <summary>Report.Get with a report ID that does not exist answers RecordNotFound.</summary>
    [Test]
    procedure Scenario_ReportGet_UnknownReport_AnswersRecordNotFound()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Report Msg Handler ori";
    begin
        CreateArgument(TempArgument, '{"reportId":999999999}');
        asserterror Handler.ExecuteGet(TempArgument);
        AssertSingleError(TempArgument, 'RecordNotFound', 'reportId', '999999999');
        Assert.ExpectedError(SessionText('Report 999999999 not found', 'Skýrsla 999999999 finnst ekki'));
    end;

    /// <summary>Report.Get with a reportId that is not a number answers InvalidParameterFormat (invalid input).</summary>
    [Test]
    procedure Scenario_ReportGet_TextReportId_AnswersInvalidParameterFormat()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Report Msg Handler ori";
    begin
        CreateArgument(TempArgument, '{"reportId":"abc"}');
        asserterror Handler.ExecuteGet(TempArgument);
        AssertSingleError(TempArgument, 'InvalidParameterFormat', 'reportId', '"abc"');
    end;

    /// <summary>Report.SaveAs with an unknown format answers InvalidParameter on format.</summary>
    [Test]
    procedure Scenario_ReportSaveAs_UnknownFormat_AnswersInvalidParameter()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Report Msg Handler ori";
    begin
        CreateArgument(TempArgument, '{"reportId":' + Format(FindAnyNonProcessingReport()) + ',"format":"BANANA"}');
        asserterror Handler.ExecuteSaveAs(TempArgument);
        AssertSingleError(TempArgument, 'InvalidParameter', 'format', 'BANANA');
    end;

    /// <summary>In is-IS (1039) the error and nextStep of a missing parameter are Icelandic.</summary>
    [Test]
    procedure Scenario_PlaybookRun_MissingCode_Icelandic()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Playbook Msg Handler ori";
        Entry: JsonObject;
        PreviousLanguage: Integer;
    begin
        // [GIVEN] The session language is Icelandic.
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1039);
        CreateArgument(TempArgument, '{}');
        // [WHEN] Playbook.Run executes without playbookCode.
        asserterror Handler.ExecuteRun(TempArgument);
        Entry := AssertSingleError(TempArgument, 'MissingParameter', 'playbookCode', '');
        GlobalLanguage(PreviousLanguage);
        // [THEN] The texts are the Icelandic ones.
        Assert.AreEqual('Beiðni verður að innihalda "playbookCode" í gagnahleðslunni eða sem viðfang.', GetText(Entry, 'error'), 'is-IS error');
        Assert.AreEqual('Sendu kóða keðjunnar í data.playbookCode eða sem viðfang.', GetText(Entry, 'nextStep'), 'is-IS nextStep');
    end;

    /// <summary>Entry.Register asks for the primary ID in both languages, matching its lookup.</summary>
    [Test]
    procedure Scenario_EntryRegister_MissingId_RequestsPrimaryId()
    var
        TempArgument: Record "Message Argument ori" temporary;
        TempArgumentIcelandic: Record "Message Argument ori" temporary;
        Handler: Codeunit "SE Msg Handler ori";
        Entry: JsonObject;
        OriginalLanguage: Integer;
    begin
        // [GIVEN] No Job Queue Entry ID; independent of tenant data and date.
        OriginalLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        CreateArgument(TempArgument, '{}');
        // [WHEN] Register rejects the missing primary ID.
        asserterror Handler.ExecuteRegister(TempArgument);
        Entry := AssertSingleError(TempArgument, 'MissingParameter', 'jobQueueEntryId', '');
        // [THEN] Recovery names ID, never SystemId.
        Assert.AreEqual('Send the ID of the Job Queue Entry in data.jobQueueEntryId or as the subject.', GetText(Entry, 'nextStep'), 'English primary ID instruction');
        GlobalLanguage(1039);
        CreateArgument(TempArgumentIcelandic, '{}');
        asserterror Handler.ExecuteRegister(TempArgumentIcelandic);
        Entry := AssertSingleError(TempArgumentIcelandic, 'MissingParameter', 'jobQueueEntryId', '');
        GlobalLanguage(OriginalLanguage);
        Assert.AreEqual('Sendu auðkenni vinnsluraðarfærslunnar í data.jobQueueEntryId eða sem viðfang.', GetText(Entry, 'nextStep'), 'Icelandic primary ID instruction');
    end;

    /// <summary>Issue #528: the Run, Enqueue, Schedule and Verify refusals of an unknown code use "keðja" in is-IS; en-US is unchanged.</summary>
    [Test]
    procedure Scenario_UnknownPlaybook_HandlerPaths_BothLanguages()
    var
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1039);
        AssertUnknownPlaybookTexts('Engin keðja hefur kóðann M19-NOPE.', 'kóði keðju', 'Sendu kóða keðju sem er til.');
        GlobalLanguage(1033);
        AssertUnknownPlaybookTexts('No playbook has the code M19-NOPE.', 'the code of a playbook', 'Send the code of an existing playbook.');
        GlobalLanguage(PreviousLanguage);
    end;

    /// <summary>Issue #528: Workspace.Preview refuses an unknown code with "keðja" in is-IS; en-US is unchanged.</summary>
    [Test]
    procedure Scenario_UnknownPlaybook_Preview_BothLanguages()
    begin
        AssertPreviewTexts(1039, 'Engin keðja hefur kóðann M19-NOPE.', 'Sendu kóða keðju sem er til, eða slepptu playbookCode.');
        AssertPreviewTexts(1033, 'No playbook has the code M19-NOPE.', 'Send the code of an existing playbook, or leave playbookCode out.');
    end;

    local procedure AssertPreviewTexts(LanguageId: Integer; ErrorText: Text; NextStep: Text)
    var
        TempArgument: Record "Message Argument ori" temporary;
        DispatchHelper: Codeunit "Orch Dispatch Helper ori";
        PreviewMsg: Codeunit "Workspace Preview Msg ori";
        Errors: JsonArray;
        ContractText: Text;
        PreviousLanguage: Integer;
    begin
        // Preview needs a licensed argument, so it is called through the dispatcher, which raises the refusal in a test.
        CreateArgument(TempArgument, '{"playbookCode":"M19-NOPE"}');
        asserterror DispatchHelper.ExecuteInLanguage("Message Type ori"::"Orchestrator.Workspace.Preview", TempArgument, LanguageId);
        Assert.IsTrue(GetLastErrorText().Contains(ErrorText), GetLastErrorText());
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        PreviewMsg.GetErrors(Errors);
        Errors.WriteTo(ContractText);
        GlobalLanguage(PreviousLanguage);
        Assert.IsTrue(ContractText.Contains(NextStep), ContractText);
    end;

    local procedure AssertUnknownPlaybookTexts(ErrorText: Text; Expected: Text; NextStep: Text)
    var
        TempRun: Record "Message Argument ori" temporary;
        TempEnqueue: Record "Message Argument ori" temporary;
        TempSchedule: Record "Message Argument ori" temporary;
        TempVerify: Record "Message Argument ori" temporary;
        Handler: Codeunit "Playbook Msg Handler ori";
        Verify: Codeunit "Playbook Verify ori";
        RequestTok: Label '{"playbookCode":"M19-NOPE"}', Locked = true;
    begin
        CreateArgument(TempRun, RequestTok);
        asserterror Handler.ExecuteRun(TempRun);
        AssertNotFoundTexts(TempRun, ErrorText, Expected, NextStep);
        CreateArgument(TempEnqueue, RequestTok);
        asserterror Handler.ExecuteEnqueue(TempEnqueue);
        AssertNotFoundTexts(TempEnqueue, ErrorText, Expected, NextStep);
        CreateArgument(TempSchedule, RequestTok);
        asserterror Handler.ExecuteSchedule(TempSchedule);
        AssertNotFoundTexts(TempSchedule, ErrorText, Expected, NextStep);
        CreateArgument(TempVerify, RequestTok);
        asserterror Verify.ExecuteVerify(TempVerify);
        AssertNotFoundTexts(TempVerify, ErrorText, Expected, NextStep);
    end;

    local procedure AssertNotFoundTexts(var TempArgument: Record "Message Argument ori" temporary; ErrorText: Text; Expected: Text; NextStep: Text)
    var
        Entry: JsonObject;
    begin
        Entry := AssertSingleError(TempArgument, 'RecordNotFound', 'playbookCode', 'M19-NOPE');
        Assert.AreEqual(ErrorText, GetText(Entry, 'error'), 'error');
        Assert.AreEqual(Expected, GetText(Entry, 'expected'), 'expected');
        Assert.AreEqual(NextStep, GetText(Entry, 'nextStep'), 'nextStep');
    end;

    /// <summary>#526 AC1, AC3: Playbook.Run refuses a playbookCode that is too long, in both languages, and nothing happens.</summary>
    [Test]
    procedure AC526_Run_LongCode_IsRefused()
    begin
        VerifyLongPlaybookCodeRefused("Message Type ori"::"Orchestrator.Playbook.Run", false);
    end;

    /// <summary>#526 AC2, AC3: Playbook.Run refuses a code that is too long when it is sent as the subject.</summary>
    [Test]
    procedure AC526_Run_LongSubject_IsRefused()
    begin
        VerifyLongPlaybookCodeRefused("Message Type ori"::"Orchestrator.Playbook.Run", true);
    end;

    /// <summary>#526 AC4: Playbook.Run still accepts the exact code of 20 characters, as data and as the subject, in any case.</summary>
    [Test]
    procedure AC526_Run_ExactCode_Works()
    begin
        VerifyExactPlaybookCodeWorks("Message Type ori"::"Orchestrator.Playbook.Run");
    end;

    /// <summary>#526 AC1, AC3: Playbook.Enqueue refuses a playbookCode that is too long, in both languages, and nothing happens.</summary>
    [Test]
    procedure AC526_Enqueue_LongCode_IsRefused()
    begin
        VerifyLongPlaybookCodeRefused("Message Type ori"::"Orchestrator.Playbook.Enqueue", false);
    end;

    /// <summary>#526 AC2, AC3: Playbook.Enqueue refuses a code that is too long when it is sent as the subject.</summary>
    [Test]
    procedure AC526_Enqueue_LongSubject_IsRefused()
    begin
        VerifyLongPlaybookCodeRefused("Message Type ori"::"Orchestrator.Playbook.Enqueue", true);
    end;

    /// <summary>#526 AC4: Playbook.Enqueue still accepts the exact code of 20 characters, as data and as the subject, in any case.</summary>
    [Test]
    procedure AC526_Enqueue_ExactCode_Works()
    begin
        VerifyExactPlaybookCodeWorks("Message Type ori"::"Orchestrator.Playbook.Enqueue");
    end;

    /// <summary>#526 AC1, AC3: Playbook.Schedule refuses a playbookCode that is too long, in both languages, and nothing happens.</summary>
    [Test]
    procedure AC526_Schedule_LongCode_IsRefused()
    begin
        VerifyLongPlaybookCodeRefused("Message Type ori"::"Orchestrator.Playbook.Schedule", false);
    end;

    /// <summary>#526 AC2, AC3: Playbook.Schedule refuses a code that is too long when it is sent as the subject.</summary>
    [Test]
    procedure AC526_Schedule_LongSubject_IsRefused()
    begin
        VerifyLongPlaybookCodeRefused("Message Type ori"::"Orchestrator.Playbook.Schedule", true);
    end;

    /// <summary>#526 AC4: Playbook.Schedule still accepts the exact code of 20 characters, as data and as the subject, in any case.</summary>
    [Test]
    procedure AC526_Schedule_ExactCode_Works()
    begin
        VerifyExactPlaybookCodeWorks("Message Type ori"::"Orchestrator.Playbook.Schedule");
    end;

    /// <summary>#526 AC1, AC3: Playbook.Verify refuses a playbookCode that is too long, in both languages, and nothing happens.</summary>
    [Test]
    procedure AC526_Verify_LongCode_IsRefused()
    begin
        VerifyLongPlaybookCodeRefused("Message Type ori"::"Orchestrator.Playbook.Verify", false);
    end;

    /// <summary>#526 AC2, AC3: Playbook.Verify refuses a code that is too long when it is sent as the subject.</summary>
    [Test]
    procedure AC526_Verify_LongSubject_IsRefused()
    begin
        VerifyLongPlaybookCodeRefused("Message Type ori"::"Orchestrator.Playbook.Verify", true);
    end;

    /// <summary>#526 AC4: Playbook.Verify still accepts the exact code of 20 characters, as data and as the subject, in any case.</summary>
    [Test]
    procedure AC526_Verify_ExactCode_Works()
    begin
        VerifyExactPlaybookCodeWorks("Message Type ori"::"Orchestrator.Playbook.Verify");
    end;

    /// <summary>#526: Playbook.Schedule refuses a recurringTemplateCode that is too long and schedules nothing.</summary>
    [Test]
    procedure AC526_Schedule_LongTemplateCode_IsRefused()
    var
        LongCode: Text;
        LanguageId: Integer;
    begin
        // [GIVEN] A template whose code is exactly 20 characters.
        SeedLongCodeRecords();
        foreach LongCode in LongCodes(LongCodeTemplateTok) do
            foreach LanguageId in Languages() do begin
                // [WHEN] Schedule is called with that code plus more characters.
                // [THEN] RecordNotFound names the full value, and the playbook is not scheduled.
                AssertRefused("Message Type ori"::"Orchestrator.Playbook.Schedule", LongCodePlaybookTok, LongCode, false, LanguageId,
                    'recurringTemplateCode', LongCode,
                    TextIn(LanguageId, 'No recurring template has the code %1.', 'Ekkert endurtekningarsniðmát hefur kóðann %1.'),
                    TextIn(LanguageId, 'Send the code of an existing recurring template.', 'Sendu kóða endurtekningarsniðmáts sem er til.'));
                AssertNothingHappened();
            end;
        CleanupLongCodeRecords();
    end;

    /// <summary>#526: the length is measured on the value as sent, so spaces count. Up to 20 characters nothing changes.</summary>
    [Test]
    procedure AC526_PaddedCode_IsMeasuredAsSent()
    var
        PaddedCode: Text;
    begin
        // [GIVEN] A playbook with a short code.
        PlaybookLib.CreatePlaybook(ShortPlaybookTok);
        // [WHEN] The code is padded with spaces to 20 characters. [THEN] It is accepted as before.
        PaddedCode := PadStr(ShortPlaybookTok, 20);
        Assert.AreEqual('Success', GetText(CallPlaybookType("Message Type ori"::"Orchestrator.Playbook.Verify", PaddedCode, '', false, 1033), 'status'), '20 characters with spaces');
        // [WHEN] It is padded to 21 characters. [THEN] It is refused.
        PaddedCode := PadStr(ShortPlaybookTok, 21);
        AssertRefused("Message Type ori"::"Orchestrator.Playbook.Verify", PaddedCode, '', false, 1033, 'playbookCode', PaddedCode, 'No playbook has the code %1.', 'Send the code of an existing playbook.');
        PlaybookLib.Cleanup(ShortPlaybookTok);
    end;

    /// <summary>#526: a playbook step that calls Playbook.Run with a code that is too long does not run the other playbook.</summary>
    [Test]
    procedure AC526_StepWithLongCode_DoesNotRunOtherPlaybook()
    var
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        LongCode: Text;
    begin
        // [GIVEN] A parent playbook whose step calls Playbook.Run with a code that is too long.
        SeedLongCodeRecords();
        LongCode := LongCodePlaybookTok + '-NOT-THIS-ONE';
        PlaybookLib.CreatePlaybook(ParentPlaybookTok);
        PlaybookLib.AddStep(ParentPlaybookTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.Playbook.Run", '{"playbookCode":"' + LongCode + '","ignoreWarnings":true}', 0, '', 0);
        // [WHEN] The parent runs.
        CallPlaybookType("Message Type ori"::"Orchestrator.Playbook.Run", ParentPlaybookTok, '', false, 1033);
        // [THEN] The step failed and its log names the full code. The other playbook has no instance.
        Instance.SetRange("Playbook Code", ParentPlaybookTok);
        Instance.FindFirst();
        StepLog.SetRange("Instance ID", Instance.ID);
        StepLog.SetRange("Step No.", 10);
        StepLog.FindFirst();
        Assert.AreEqual("Playbook Inst. Status ori"::Failed, StepLog.Status, 'The step failed');
        Assert.IsTrue(StepLog."Error Text".Contains(LongCode), 'The full code is named: ' + StepLog."Error Text");
        AssertNothingHappened();
        PlaybookLib.Cleanup(ParentPlaybookTok);
        CleanupLongCodeRecords();
    end;

    /// <summary>#526: a user with only the API and Orchestrator roles gets the same refusal.</summary>
    [Test]
    procedure AC526_OrchestratorRole_LongCode_IsRefused()
    var
        LowerPermissions: Codeunit "Library - Lower Permissions";
        LongCode: Text;
    begin
        SeedLongCodeRecords();
        LongCode := LongCodePlaybookTok + '-NOT-THIS-ONE';
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetO365Basic();
        LowerPermissions.AddPermissionSet('BIFROST API ori');
        LowerPermissions.AddPermissionSet('BIFROST Orchestr ori');
        AssertRefused("Message Type ori"::"Orchestrator.Playbook.Run", LongCode, '', false, 1033, 'playbookCode', LongCode, 'No playbook has the code %1.', 'Send the code of an existing playbook.');
        LowerPermissions.SetOutsideO365Scope();
        LowerPermissions.StopLoggingNAVPermissions();
        AssertNothingHappened();
        CleanupLongCodeRecords();
    end;

    /// <summary>#526: the target chapter of the four types says that a longer code is refused, not cut.</summary>
    [Test]
    procedure AC526_Help_SaysLongCodeIsRefused()
    var
        TempArgument: Record "Message Argument ori" temporary;
        DispatchHelper: Codeunit "Orch Dispatch Helper ori";
        ResponseText: Text;
        TypeName: Text;
    begin
        foreach TypeName in PlaybookTypeNames() do begin
            // [WHEN] The target chapter of the type is read.
            Clear(TempArgument);
            TempArgument.DeleteAll();
            CreateArgument(TempArgument, '{"messageTypes":["' + TypeName + '"],"chapters":["target"]}');
            DispatchHelper.ExecuteOnce("Message Type ori"::"Help.Implementation.Get", TempArgument);
            // [THEN] It states the refusal and no longer says that the code is cut.
            ResponseText := TempArgument.GetResponseText();
            Assert.IsTrue(ResponseText.Contains('a longer value is refused with RecordNotFound'), TypeName + ': ' + ResponseText);
            Assert.IsFalse(ResponseText.Contains('Cut to 20 characters'), TypeName + ' still says cut');
        end;
    end;

    /// <summary>#527: Event.Preview refuses a bad days with a code, the parameter, the value as sent and a next step, in both languages.</summary>
    [Test]
    procedure AC527_Preview_BadDays_IsRefused()
    begin
        // [GIVEN] A record line. [WHEN] Preview is called with a bad days. [THEN] The refusal is coded.
        SeedPreviewLine("Bifrost Event Type ori"::"RecordInserted ori");
        AssertDaysRefused('0', 'InvalidParameter', '0');
        AssertDaysRefused('-1', 'InvalidParameter', '-1');
        AssertDaysRefused('2147483648', 'InvalidParameter', '2147483648');
        AssertDaysRefused('"abc"', 'InvalidParameterFormat', '"abc"');
        AssertDaysRefused('"1"', 'InvalidParameterFormat', '"1"');
        AssertDaysRefused('""', 'InvalidParameterFormat', '""');
        AssertDaysRefused('1.5', 'InvalidParameterFormat', '1.5');
        AssertDaysRefused('null', 'InvalidParameterFormat', 'null');
        AssertDaysRefused('true', 'InvalidParameterFormat', 'true');
        AssertDaysRefused('{}', 'InvalidParameterFormat', '{}');
        AssertDaysRefused('[7]', 'InvalidParameterFormat', '[7]');
        CleanupPreviewLine();
    end;

    /// <summary>#527: Event.Preview takes a whole number of days from 1 up, and 7 when days is left out.</summary>
    [Test]
    procedure AC527_Preview_GoodDays_Works()
    begin
        SeedPreviewLine("Bifrost Event Type ori"::"Webhook Received ori");
        Assert.AreEqual(7, PreviewDays('{"code":"TST527-LINE","webhook":{}}'), 'Left out');
        Assert.AreEqual(1, PreviewDays('{"code":"TST527-LINE","webhook":{},"days":1}'), 'The smallest');
        Assert.AreEqual(2147483647, PreviewDays('{"code":"TST527-LINE","webhook":{},"days":2147483647}'), 'The largest');
        CleanupPreviewLine();
    end;

    /// <summary>#527: Event.Preview refuses a bad webhook, source or type in the same form.</summary>
    [Test]
    procedure AC527_Preview_BadWebhook_IsRefused()
    var
        LongText: Text;
    begin
        SeedPreviewLine("Bifrost Event Type ori"::"Webhook Received ori");
        LongText := PadStr('', 251, 'x');
        AssertPreviewRefused('"webhook":"x"', 'InvalidParameterFormat', 'data.webhook', '"x"',
            'The property webhook must be a JSON object.', 'Eiginleikinn webhook þarf að vera JSON-hlutur.', 'a JSON object', 'JSON-hlutur');
        AssertPreviewRefused('"webhook":[1]', 'InvalidParameterFormat', 'data.webhook', '[1]',
            'The property webhook must be a JSON object.', 'Eiginleikinn webhook þarf að vera JSON-hlutur.', 'a JSON object', 'JSON-hlutur');
        AssertWebhookTextRefused('source', '{}', 'InvalidParameterFormat', '{}');
        AssertWebhookTextRefused('type', '[1]', 'InvalidParameterFormat', '[1]');
        // Foundation shows at most 250 characters of the received value.
        AssertWebhookTextRefused('source', '"' + LongText + '"', 'InvalidParameter', CopyStr(LongText, 1, 250));
        AssertWebhookTextRefused('type', '"' + LongText + '"', 'InvalidParameter', CopyStr(LongText, 1, 250));
        CleanupPreviewLine();
    end;

    /// <summary>#527: Event.Preview still takes a text of 250 characters, a number and null as source and type.</summary>
    [Test]
    procedure AC527_Preview_WebhookTextsTakenBefore_StillWork()
    begin
        SeedPreviewLine("Bifrost Event Type ori"::"Webhook Received ori");
        Assert.AreEqual(7, PreviewDays('{"code":"TST527-LINE","webhook":{"source":"' + PadStr('', 250, 'x') + '","type":null}}'), '250 characters and null');
        Assert.AreEqual(7, PreviewDays('{"code":"TST527-LINE","webhook":{"source":5,"type":true}}'), 'A number and true');
        CleanupPreviewLine();
    end;

    /// <summary>#527: a user with only the viewer permission set gets the coded refusal too.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure AC527_Preview_BadDays_ViewerGetsTheCodedRefusal()
    var
        TempArgument: Record "Message Argument ori" temporary;
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Handler: Codeunit "Event Msg Handler ori";
    begin
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetOutsideO365Scope();
        SeedPreviewLine("Bifrost Event Type ori"::"Webhook Received ori");
        CreateArgument(TempArgument, '{"code":"TST527-LINE","webhook":{},"days":0}');
        Commit();
        LowerPermissions.SetExactPermissionSet('BIFROST PlaybVw ori');
        asserterror Handler.ExecutePreview(TempArgument);
        LowerPermissions.SetOutsideO365Scope();
        AssertSingleError(TempArgument, 'InvalidParameter', 'data.days', '0');
        CleanupPreviewLine();
    end;

    /// <summary>#527: the help of Event.Preview lists the coded errors and no BusinessCentralError.</summary>
    [Test]
    procedure AC527_Preview_HelpListsTheCodedErrors()
    var
        PreviewMsg: Codeunit "Event Preview Msg ori";
        Errors: JsonArray;
        ErrorsText: Text;
    begin
        PreviewMsg.GetErrors(Errors);
        Errors.WriteTo(ErrorsText);
        Assert.IsFalse(ErrorsText.Contains('BusinessCentralError'), 'No generic error');
        Assert.IsTrue(ErrorsText.Contains('"InvalidParameter"'), 'InvalidParameter');
        Assert.IsTrue(ErrorsText.Contains('"InvalidParameterFormat"'), 'InvalidParameterFormat');
        Assert.IsTrue(ErrorsText.Contains('data.days'), 'data.days');
        Assert.IsTrue(ErrorsText.Contains('data.webhook.source'), 'data.webhook.source');
    end;

    local procedure AssertDaysRefused(DaysJson: Text; ExpectedCode: Text; ExpectedReceived: Text)
    begin
        AssertPreviewRefused('"days":' + DaysJson, ExpectedCode, 'data.days', ExpectedReceived,
            'The property days must be a whole number from 1 to', 'Eiginleikinn days þarf að vera heil tala frá 1 til',
            'a whole number from 1 to', 'heil tala frá 1 til');
    end;

    local procedure AssertWebhookTextRefused(Name: Text; ValueJson: Text; ExpectedCode: Text; ExpectedReceived: Text)
    begin
        AssertPreviewRefused('"webhook":{"' + Name + '":' + ValueJson + '}', ExpectedCode, 'data.webhook.' + Name, ExpectedReceived,
            'The property ' + Name + ' must be a text of at most 250 characters.', 'Eiginleikinn ' + Name + ' þarf að vera texti, mest 250 stafir.',
            'a text of at most 250 characters', 'texti, mest 250 stafir');
    end;

    /// <summary>Asserts code, parameter, received value, error, expected and next step of one refusal in both languages.</summary>
    local procedure AssertPreviewRefused(Values: Text; ExpectedCode: Text; Parameter: Text; ExpectedReceived: Text; ErrorEnu: Text; ErrorIsl: Text; ExpectedEnu: Text; ExpectedIsl: Text)
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Event Msg Handler ori";
        Entry: JsonObject;
        LanguageId: Integer;
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        foreach LanguageId in Languages() do begin
            Clear(TempArgument);
            TempArgument.DeleteAll();
            CreateArgument(TempArgument, '{"code":"TST527-LINE",' + Values + '}');
            Commit();
            GlobalLanguage(LanguageId);
            asserterror Handler.ExecutePreview(TempArgument);
            GlobalLanguage(PreviousLanguage);
            Entry := AssertSingleError(TempArgument, ExpectedCode, Parameter, ExpectedReceived);
            Assert.IsTrue(GetText(Entry, 'error').StartsWith(TextIn(LanguageId, ErrorEnu, ErrorIsl)), 'Error text: ' + GetText(Entry, 'error'));
            Assert.IsTrue(GetText(Entry, 'expected').StartsWith(TextIn(LanguageId, ExpectedEnu, ExpectedIsl)), 'Expected: ' + GetText(Entry, 'expected'));
            Assert.AreEqual(
                StrSubstNo(TextIn(LanguageId, 'Correct %1 and send the call again. Nothing was saved.', 'Lagfærðu %1 og sendu kallið aftur. Ekkert var vistað.'), Parameter),
                GetText(Entry, 'nextStep'), 'Next step');
        end;
    end;

    /// <summary>Runs Preview and returns the days of the history in the answer.</summary>
    local procedure PreviewDays(RequestText: Text): Integer
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Event Msg Handler ori";
        Response: JsonObject;
    begin
        CreateArgument(TempArgument, RequestText);
        Handler.ExecutePreview(TempArgument);
        Response := TempArgument.GetResponseJson();
        Assert.AreEqual('Success', GetText(Response, 'status'), RequestText);
        exit(Response.GetObject('history').GetInteger('days'));
    end;

    local procedure SeedPreviewLine(EventType: Enum "Bifrost Event Type ori")
    var
        Line: Record "Playbook Event ori";
        Playbook: Record "Playbook ori";
    begin
        CleanupPreviewLine();
        Playbook.Init();
        Playbook.Code := PreviewLineTok;
        Playbook.Insert(true);
        Line.Init();
        Line.Code := PreviewLineTok;
        Line.Insert(true);
        Line.Validate("Event Type", EventType);
        Line.Validate("Playbook Code", Playbook.Code);
        Line.Modify(true);
    end;

    local procedure CleanupPreviewLine()
    var
        Line: Record "Playbook Event ori";
        Playbook: Record "Playbook ori";
    begin
        if Line.Get(PreviewLineTok) then
            Line.Delete(true);
        if Playbook.Get(PreviewLineTok) then
            Playbook.Delete(true);
    end;

    local procedure PlaybookTypeNames() Names: List of [Text]
    begin
        Names.AddRange('Orchestrator.Playbook.Run', 'Orchestrator.Playbook.Enqueue', 'Orchestrator.Playbook.Schedule', 'Orchestrator.Playbook.Verify');
    end;

    local procedure VerifyLongPlaybookCodeRefused(MessageType: Enum "Message Type ori"; AsSubject: Boolean)
    var
        LongCode: Text;
        LanguageId: Integer;
    begin
        // [GIVEN] A playbook and a recurring template whose codes are exactly 20 characters.
        SeedLongCodeRecords();
        foreach LongCode in LongCodes(LongCodePlaybookTok) do
            foreach LanguageId in Languages() do begin
                // [WHEN] The type is called with that code plus more characters, with ignoreWarnings true where the type has it.
                // [THEN] RecordNotFound names the full value, and nothing ran, was queued or was scheduled.
                AssertRefused(MessageType, LongCode, LongCodeTemplateTok, AsSubject, LanguageId,
                    'playbookCode', LongCode,
                    TextIn(LanguageId, 'No playbook has the code %1.', 'Engin keðja hefur kóðann %1.'),
                    TextIn(LanguageId, 'Send the code of an existing playbook.', 'Sendu kóða keðju sem er til.'));
                AssertNothingHappened();
            end;
        CleanupLongCodeRecords();
    end;

    local procedure VerifyExactPlaybookCodeWorks(MessageType: Enum "Message Type ori")
    var
        ResponseJson: JsonObject;
        ResponseText: Text;
        SentCode: Text;
        AsSubject: Boolean;
    begin
        foreach AsSubject in Booleans() do begin
            // [GIVEN] A playbook and a recurring template whose codes are exactly 20 characters.
            SeedLongCodeRecords();
            SentCode := LongCodePlaybookTok;
            if AsSubject then
                SentCode := SentCode.ToLower();
            // [WHEN] The type is called with exactly that code.
            ResponseJson := CallPlaybookType(MessageType, SentCode, LongCodeTemplateTok, AsSubject, 1033);
            // [THEN] It answers Success for that playbook and does its work.
            ResponseJson.WriteTo(ResponseText);
            Assert.AreEqual('Success', GetText(ResponseJson, 'status'), ResponseText);
            Assert.AreEqual(LongCodePlaybookTok, GetText(ResponseJson, 'playbookCode'), 'playbookCode');
            Assert.AreEqual(ExpectedCount(MessageType, "Message Type ori"::"Orchestrator.Playbook.Run"), CountInstances(LongCodePlaybookTok), 'Playbook instances');
            Assert.AreEqual(ExpectedCount(MessageType, "Message Type ori"::"Orchestrator.Playbook.Enqueue"), CountQueued(), 'Job queue entries');
            Assert.AreEqual(ExpectedCount(MessageType, "Message Type ori"::"Orchestrator.Playbook.Schedule"), CountScheduled(), 'Scheduled entries');
            Assert.AreEqual(MessageType = "Message Type ori"::"Orchestrator.Playbook.Verify", ResponseJson.Contains('findings'), 'Findings');
            CleanupLongCodeRecords();
        end;
    end;

    local procedure ExpectedCount(MessageType: Enum "Message Type ori"; CountedType: Enum "Message Type ori"): Integer
    begin
        if MessageType = CountedType then
            exit(1);
        exit(0);
    end;

    /// <summary>Calls one playbook type through the dispatcher, as a caller does, and returns its answer.</summary>
    local procedure CallPlaybookType(MessageType: Enum "Message Type ori"; PlaybookCode: Text; TemplateCode: Text; AsSubject: Boolean; LanguageId: Integer): JsonObject
    var
        TempArgument: Record "Message Argument ori" temporary;
        EnqueueLibrary: Codeunit "Library Orchestrator";
        DispatchHelper: Codeunit "Orch Dispatch Helper ori";
    begin
        CreatePlaybookArgument(TempArgument, MessageType, PlaybookCode, TemplateCode, AsSubject);
        Commit();
        // The job queue entry is created but no background session starts.
        EnqueueLibrary.SetDoNotHandleCodeunitJobQueueEnqueueEvent(true);
        BindSubscription(EnqueueLibrary);
        DispatchHelper.ExecuteInLanguage(MessageType, TempArgument, LanguageId);
        UnbindSubscription(EnqueueLibrary);
        exit(TempArgument.GetResponseJson());
    end;

    /// <summary>Builds a request with only the parameters the type declares; Foundation refuses others.</summary>
    local procedure CreatePlaybookArgument(var TempArgument: Record "Message Argument ori" temporary; MessageType: Enum "Message Type ori"; PlaybookCode: Text; TemplateCode: Text; AsSubject: Boolean)
    var
        RequestJson: JsonObject;
    begin
        if not AsSubject then
            RequestJson.Add('playbookCode', PlaybookCode);
        if MessageType in ["Message Type ori"::"Orchestrator.Playbook.Run", "Message Type ori"::"Orchestrator.Playbook.Schedule"] then
            RequestJson.Add('ignoreWarnings', true);
        if MessageType = "Message Type ori"::"Orchestrator.Playbook.Schedule" then
            RequestJson.Add('recurringTemplateCode', TemplateCode);
        TempArgument.Init();
        if AsSubject then
            TempArgument.Subject := CopyStr(PlaybookCode, 1, MaxStrLen(TempArgument.Subject));
        TempArgument.Insert();
        TempArgument.SetRequestJson(RequestJson);
    end;

    /// <summary>
    /// Asserts the refusal twice: through the dispatcher, which raises it with the text a caller gets, and on the
    /// handler, where the structured error can be read.
    /// </summary>
    local procedure AssertRefused(MessageType: Enum "Message Type ori"; PlaybookCode: Text; TemplateCode: Text; AsSubject: Boolean; LanguageId: Integer; ExpectedParameter: Text; ExpectedReceived: Text; ExpectedMessage: Text; ExpectedNextStep: Text)
    var
        TempArgument: Record "Message Argument ori" temporary;
        Entry: JsonObject;
        PreviousLanguage: Integer;
    begin
        ClearLastError();
        asserterror CallPlaybookType(MessageType, PlaybookCode, TemplateCode, AsSubject, LanguageId);
        Assert.ExpectedError(StrSubstNo(ExpectedMessage, ExpectedReceived));

        CreatePlaybookArgument(TempArgument, MessageType, PlaybookCode, TemplateCode, AsSubject);
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        asserterror ExecuteHandler(MessageType, TempArgument);
        Entry := AssertSingleError(TempArgument, 'RecordNotFound', ExpectedParameter, ExpectedReceived);
        GlobalLanguage(PreviousLanguage);
        Assert.AreEqual(StrSubstNo(ExpectedMessage, ExpectedReceived), GetText(Entry, 'error'), 'Error text');
        Assert.AreEqual(ExpectedNextStep, GetText(Entry, 'nextStep'), 'Next step');
        Assert.IsFalse(TempArgument.GetResponseJson().Contains('findings'), 'No findings of another playbook');
    end;

    local procedure ExecuteHandler(MessageType: Enum "Message Type ori"; var TempArgument: Record "Message Argument ori" temporary)
    var
        Handler: Codeunit "Playbook Msg Handler ori";
        Verify: Codeunit "Playbook Verify ori";
    begin
        case MessageType of
            "Message Type ori"::"Orchestrator.Playbook.Run":
                Handler.ExecuteRun(TempArgument);
            "Message Type ori"::"Orchestrator.Playbook.Enqueue":
                Handler.ExecuteEnqueue(TempArgument);
            "Message Type ori"::"Orchestrator.Playbook.Schedule":
                Handler.ExecuteSchedule(TempArgument);
            "Message Type ori"::"Orchestrator.Playbook.Verify":
                Verify.ExecuteVerify(TempArgument);
        end;
    end;

    local procedure AssertNothingHappened()
    begin
        Assert.AreEqual(0, CountInstances(LongCodePlaybookTok), 'No playbook instance');
        Assert.AreEqual(0, CountQueued(), 'No job queue entry');
        Assert.AreEqual(0, CountScheduled(), 'No scheduled entry');
    end;

    local procedure CountInstances(PlaybookCode: Code[20]): Integer
    var
        Instance: Record "Playbook Instance ori";
    begin
        Instance.SetRange("Playbook Code", PlaybookCode);
        exit(Instance.Count());
    end;

    local procedure CountQueued(): Integer
    var
        JobQueueEntry: Record "Job Queue Entry";
    begin
        FilterQueued(JobQueueEntry);
        exit(JobQueueEntry.Count());
    end;

    local procedure FilterQueued(var JobQueueEntry: Record "Job Queue Entry")
    var
        Playbook: Record "Playbook ori";
    begin
        Playbook.Get(LongCodePlaybookTok);
        // Entries of other sessions stay locked while they run; they are not read here.
        JobQueueEntry.ReadIsolation(IsolationLevel::ReadUncommitted);
        JobQueueEntry.SetRange("Object Type to Run", JobQueueEntry."Object Type to Run"::Codeunit);
        JobQueueEntry.SetRange("Object ID to Run", Codeunit::"Playbook JQ Dispatcher ori");
        JobQueueEntry.SetRange("Record ID to Process", Playbook.RecordId());
    end;

    local procedure CountScheduled(): Integer
    var
        Playbook: Record "Playbook ori";
        Entry: Record "Scheduled Entry ori";
    begin
        Playbook.Get(LongCodePlaybookTok);
        if IsNullGuid(Playbook."Orchestrator Entry ID") then
            exit(0);
        Entry.SetRange(ID, Playbook."Orchestrator Entry ID");
        exit(Entry.Count());
    end;

    local procedure SeedLongCodeRecords()
    var
        RecurringTemplate: Record "Recurring Template ori";
    begin
        CleanupLongCodeRecords();
        PlaybookLib.CreatePlaybook(LongCodePlaybookTok);
        PlaybookLib.AddStep(LongCodePlaybookTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Help.Implementation.Get", '{"messageTypes":["Orchestrator.Playbook.Run"],"chapters":["parameters"]}', 0, '', 0);
        RecurringTemplate.Init();
        RecurringTemplate.Code := LongCodeTemplateTok;
        RecurringTemplate.Description := 'Test template';
        RecurringTemplate."Run on Mondays" := true;
        RecurringTemplate."No. of Minutes between Runs" := 60;
        RecurringTemplate.Insert(true);
        Commit();
    end;

    local procedure CleanupLongCodeRecords()
    var
        Playbook: Record "Playbook ori";
        Entry: Record "Scheduled Entry ori";
        JobQueueEntry: Record "Job Queue Entry";
        JQParameter: Record "JQ Parameter ori";
        RecurringTemplate: Record "Recurring Template ori";
    begin
        if Playbook.Get(LongCodePlaybookTok) then begin
            FilterQueued(JobQueueEntry);
            if JobQueueEntry.FindSet() then
                repeat
                    if JQParameter.Get(JobQueueEntry.ID) then
                        JQParameter.Delete(true);
                    JobQueueEntry.Delete(true);
                until JobQueueEntry.Next() = 0;
            if not IsNullGuid(Playbook."Orchestrator Entry ID") then
                if Entry.Get(Playbook."Orchestrator Entry ID") then
                    Entry.Delete(true);
        end;
        PlaybookLib.Cleanup(LongCodePlaybookTok);
        if RecurringTemplate.Get(LongCodeTemplateTok) then
            RecurringTemplate.Delete(true);
        Commit();
    end;

    /// <summary>The code plus one character (the boundary), and the code plus many.</summary>
    local procedure LongCodes(ExactCode: Text) Codes: List of [Text]
    begin
        Assert.AreEqual(20, StrLen(ExactCode), 'The fixture code fills the field');
        Codes.Add(ExactCode + 'X');
        Codes.Add(ExactCode + '-NOT-THIS-ONE');
    end;

    local procedure Languages() LanguageIds: List of [Integer]
    begin
        LanguageIds.Add(1033);
        LanguageIds.Add(1039);
    end;

    local procedure Booleans() Values: List of [Boolean]
    begin
        Values.Add(false);
        Values.Add(true);
    end;

    local procedure TextIn(LanguageId: Integer; EnglishText: Text; IcelandicText: Text): Text
    begin
        if LanguageId = 1039 then
            exit(IcelandicText);
        exit(EnglishText);
    end;

    local procedure AssertSingleError(var TempArgument: Record "Message Argument ori" temporary; ExpectedCode: Text; ExpectedParameter: Text; ExpectedReceived: Text) Entry: JsonObject
    var
        Errors: JsonArray;
        Token: JsonToken;
    begin
        Errors := TempArgument.GetCollectedErrorsJson();
        Assert.AreEqual(1, Errors.Count(), 'Exactly one structured error is collected');
        Errors.Get(0, Token);
        Entry := Token.AsObject();
        Assert.AreEqual(ExpectedCode, GetText(Entry, 'code'), 'Error code');
        Assert.AreEqual(ExpectedParameter, GetText(Entry, 'parameter'), 'Parameter name');
        Assert.AreEqual(ExpectedReceived, GetText(Entry, 'received'), 'Received value');
        Assert.AreNotEqual('', GetText(Entry, 'nextStep'), 'A nextStep is given');
        Assert.AreNotEqual('', GetText(Entry, 'expected'), 'The expected value is described');
    end;

    local procedure GetText(Entry: JsonObject; KeyName: Text): Text
    var
        Token: JsonToken;
    begin
        if Entry.Get(KeyName, Token) then
            if Token.IsValue() then
                exit(Token.AsValue().AsText());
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

    local procedure FindAnyNonProcessingReport(): Integer
    var
        ReportMeta: Record "Report Metadata";
    begin
        ReportMeta.SetRange(ProcessingOnly, false);
        ReportMeta.SetLoadFields(ID);
        ReportMeta.FindFirst();
        exit(ReportMeta.ID);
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
}
