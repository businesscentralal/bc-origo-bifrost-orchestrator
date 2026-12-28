namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.Reflection;
using System.TestLibraries.Utilities;

/// <summary>
/// Issue #244: a missing or unknown parameter of the Entry, JobQueueEntry, Playbook and Report types answers
/// MissingParameter, RecordNotFound, InvalidParameter or InvalidParameterFormat with the parameter name and a
/// nextStep, not the generic BusinessCentralError.
/// </summary>
codeunit 96447 "Orch Param Error Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";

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
