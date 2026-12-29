namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.TestLibraries.Utilities;

/// <summary>
/// Issue #109: Orchestrator.Playbook.Run and the enabling of a schedule verify first and refuse with
/// PreconditionFailed, naming the findings: an error always, a warning unless ignoreWarnings is true. The refusals are
/// tested in en-US (1033) and is-IS (1039). A finding about a disabled step does not block, a scheduled playbook with
/// errors is reported, and a run started by the Job Queue is not gated.
/// </summary>
codeunit 96437 "Playbook Gate Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        Lib: Codeunit "Playbook Test Library ori";
        Mock: Codeunit "Condition Response Msg ori";
        LoopOnTheFailurePath: Boolean;
        RequestFormat1Tok: Label '{"playbookCode":"%1","ignoreWarnings":true}', Locked = true;
        RequestFormat2Tok: Label '{"playbookCode":"%1"}', Locked = true;
        RequestFormat3Tok: Label '{"playbookCode":"%1","recurringTemplateCode":"%2"}', Locked = true;
        RequestFormat4Tok: Label '{"playbookCode":"%1","recurringTemplateCode":"%2","ignoreWarnings":true}', Locked = true;
        PlaybookCodeTok: Label 'GATE-109', Locked = true;
        TemplateCodeTok: Label 'GATE-109-TPL', Locked = true;
        RefusedStartTxt: Label 'Playbook GATE-109 was not started: errors on enabled steps: 1, warnings: 0.', Locked = true;
        RefusedStartIsTxt: Label 'Keðjan GATE-109 var ekki ræst: villur í virkum skrefum: 1, viðvaranir: 0.', Locked = true;
        RefusedWarningStartTxt: Label 'Playbook GATE-109 was not started: errors on enabled steps: 0, warnings: 1.', Locked = true;
        RefusedWarningStartIsTxt: Label 'Keðjan GATE-109 var ekki ræst: villur í virkum skrefum: 0, viðvaranir: 1.', Locked = true;
        NextStepStartTxt: Label 'Call Orchestrator.Playbook.Verify with the same playbookCode, fix the findings, then call again.', Locked = true;
        NextStepStartIsTxt: Label 'Kallaðu á Orchestrator.Playbook.Verify með sama playbookCode, lagaðu niðurstöðurnar og kallaðu svo aftur.', Locked = true;

    [Test]
    procedure Run_RefusesAnError()
    begin
        VerifyRunRefusesError(1033, RefusedStartTxt, NextStepStartTxt);
    end;

    [Test]
    procedure Run_RefusesAnError_Icelandic()
    begin
        VerifyRunRefusesError(1039, RefusedStartIsTxt, NextStepStartIsTxt);
    end;

    [Test]
    procedure Run_RefusesAWarning_UnlessIgnoreWarnings()
    begin
        VerifyRunWarning(1033, RefusedWarningStartTxt);
    end;

    [Test]
    procedure Run_RefusesAWarning_UnlessIgnoreWarnings_Icelandic()
    begin
        VerifyRunWarning(1039, RefusedWarningStartIsTxt);
    end;

    [Test]
    procedure Run_IgnoreWarnings_NeverWaivesAnError()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Playbook Msg Handler ori";
        ResponseJson: JsonObject;
        Findings: JsonArray;
        Token: JsonToken;
    begin
        // [SCENARIO] A playbook with an error and a warning: ignoreWarnings waives the warning, never the error
        BuildErrorPlaybook();
        Lib.AddStep(PlaybookCodeTok, 20, "Playbook Step Type ori"::Action, "Message Type ori"::"Help.Implementation.Get", HelpRequest(), 0, '', 0);
        Commit();
        CreateArgument(TempArgument, StrSubstNo(RequestFormat1Tok, PlaybookCodeTok));

        Handler.ExecuteRun(TempArgument);

        ResponseJson := TempArgument.GetResponseJson();
        Assert.AreEqual('PreconditionFailed', TextOf(ResponseJson, 'code'), 'Refused');
        ResponseJson.Get('findings', Token);
        Findings := Token.AsArray();
        Assert.AreEqual(1, Findings.Count(), 'Only the error blocks');
        Findings.Get(0, Token);
        Assert.AreEqual('error', TextOf(Token.AsObject(), 'severity'), 'The blocking finding is the error');
        Lib.Cleanup(PlaybookCodeTok);
    end;

    [Test]
    procedure Run_ErrorOnDisabledStep_DoesNotBlock()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Playbook Msg Handler ori";
        ResponseJson: JsonObject;
    begin
        // [SCENARIO] Rule 15 of the help: a disabled step is how a step is switched off; its mistakes do not stop the rest
        BuildCleanPlaybook();
        Lib.AddStep(PlaybookCodeTok, 20, "Playbook Step Type ori"::Check, "Message Type ori"::"Help.Implementation.Get", HelpRequest(), 0, '', 0);
        Lib.SetStepDisabled(PlaybookCodeTok, 20, true);
        Commit();
        CreateArgument(TempArgument, StrSubstNo(RequestFormat2Tok, PlaybookCodeTok));

        Handler.ExecuteRun(TempArgument);

        ResponseJson := TempArgument.GetResponseJson();
        Assert.AreEqual('Success', TextOf(ResponseJson, 'status'), 'The run was started');
        Assert.IsTrue(ResponseJson.Contains('instanceId'), 'An instance was written');
        Lib.Cleanup(PlaybookCodeTok);
    end;

    [Test]
    procedure Run_CleanPlaybook_Runs()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Playbook Msg Handler ori";
        ResponseJson: JsonObject;
    begin
        BuildCleanPlaybook();
        Commit();
        CreateArgument(TempArgument, StrSubstNo(RequestFormat2Tok, PlaybookCodeTok));

        Handler.ExecuteRun(TempArgument);

        ResponseJson := TempArgument.GetResponseJson();
        Assert.AreEqual('Success', TextOf(ResponseJson, 'status'), 'A clean playbook runs');
        Assert.IsTrue(ResponseJson.Contains('playbookStatus'), 'The run answered its status');
        Lib.Cleanup(PlaybookCodeTok);
    end;

    [Test]
    procedure Schedule_RefusesAnError_AndCreatesNoEntry()
    begin
        VerifyScheduleRefusesError(1033, RefusedStartTxt);
    end;

    [Test]
    procedure Schedule_RefusesAnError_AndCreatesNoEntry_Icelandic()
    begin
        VerifyScheduleRefusesError(1039, RefusedStartIsTxt);
    end;

    [Test]
    procedure Schedule_CleanPlaybook_IsScheduled()
    var
        Playbook: Record "Playbook ori";
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Playbook Msg Handler ori";
        ResponseJson: JsonObject;
    begin
        BuildCleanPlaybook();
        CreateTemplate();
        CreateArgument(TempArgument, StrSubstNo(RequestFormat3Tok, PlaybookCodeTok, TemplateCodeTok));

        Handler.ExecuteSchedule(TempArgument);

        ResponseJson := TempArgument.GetResponseJson();
        Assert.AreEqual('Success', TextOf(ResponseJson, 'status'), 'Scheduled');
        Playbook.Get(PlaybookCodeTok);
        Assert.IsFalse(IsNullGuid(Playbook."Orchestrator Entry ID"), 'The entry id is on the playbook');
        CleanupAll();
    end;

    [Test]
    procedure VerifyScheduleAndRun_AfterAnUncommittedWrite_StillVerify()
    var
        Playbook: Record "Playbook ori";
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Playbook Msg Handler ori";
        VerifyHandler: Codeunit "Playbook Verify ori";
        ResponseJson: JsonObject;
        Token: JsonToken;
    begin
        // [SCENARIO] Each entry point is called with a real uncommitted write behind it, so Business Central would refuse
        // a Codeunit.Run with a used result. The verification must not raise a runtime error and must still judge the
        // playbook. This covers the entry points and the gate; the role lookup itself is covered with an LLM.* type name
        // in Playbook Verify Template Tests (the test app has no LLM.* message type to put in a step).
        BuildCleanPlaybook();
        CreateTemplate();
        Commit();

        // [WHEN] Verify is called after an uncommitted write
        MakeUncommittedWrite();
        Assert.IsTrue(Database.IsInWriteTransaction(), 'The transaction has written before Verify');
        CreateArgument(TempArgument, StrSubstNo(RequestFormat2Tok, PlaybookCodeTok));
        VerifyHandler.ExecuteVerify(TempArgument);
        ResponseJson := TempArgument.GetResponseJson();
        // [THEN] It answers, the findings are intact and the transaction is still open
        Assert.AreEqual('Success', TextOf(ResponseJson, 'status'), 'Verify answers');
        ResponseJson.Get('findings', Token);
        Assert.AreEqual(0, Token.AsArray().Count(), 'The clean playbook has no findings');
        Assert.IsTrue(Database.IsInWriteTransaction(), 'Verify did not commit');

        // [WHEN] Schedule is called after an uncommitted write
        Assert.IsTrue(Database.IsInWriteTransaction(), 'The transaction has written before Schedule');
        CreateArgument(TempArgument, StrSubstNo(RequestFormat3Tok, PlaybookCodeTok, TemplateCodeTok));
        Handler.ExecuteSchedule(TempArgument);
        ResponseJson := TempArgument.GetResponseJson();
        // [THEN] The gate passed and the playbook is scheduled
        Assert.AreEqual('Success', TextOf(ResponseJson, 'status'), 'Schedule answers');
        Playbook.Get(PlaybookCodeTok);
        Assert.IsFalse(IsNullGuid(Playbook."Orchestrator Entry ID"), 'Scheduled');

        // [WHEN] Run is called after an uncommitted write, on the playbook with an error added. The runner itself needs a
        // committed transaction (it seeds the workspace through Codeunit.Run before its first Commit), so the gate is
        // proven by the refusal: it judged the playbook inside the write transaction and answered, without an error
        Lib.AddStep(PlaybookCodeTok, 20, "Playbook Step Type ori"::Check, "Message Type ori"::"Help.Implementation.Get", HelpRequest(), 0, '', 0);
        MakeUncommittedWrite();
        Assert.IsTrue(Database.IsInWriteTransaction(), 'The transaction has written before Run');
        CreateArgument(TempArgument, StrSubstNo(RequestFormat2Tok, PlaybookCodeTok));
        Handler.ExecuteRun(TempArgument);
        ResponseJson := TempArgument.GetResponseJson();
        // [THEN] Run refused with the finding, nothing ran and the transaction is still open
        Assert.AreEqual('PreconditionFailed', TextOf(ResponseJson, 'code'), 'The gate refused inside the write transaction');
        Assert.IsTrue(TextOf(ResponseJson, 'error').Contains('CheckWithoutSuccessCondition'), 'The refusal names the finding');
        Assert.IsTrue(Database.IsInWriteTransaction(), 'The gate did not commit');
        CleanupAll();
    end;

    /// <summary>Changes the playbook header and does not commit, so the transaction has written.</summary>
    local procedure MakeUncommittedWrite()
    var
        Playbook: Record "Playbook ori";
    begin
        Playbook.Get(PlaybookCodeTok);
        Playbook.Description := CopyStr(Format(CurrentDateTime(), 0, 9), 1, MaxStrLen(Playbook.Description));
        Playbook.Modify();
    end;

    [Test]
    procedure Schedule_RefusesAWarning_UnlessIgnoreWarnings()
    var
        Playbook: Record "Playbook ori";
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Playbook Msg Handler ori";
        ResponseJson: JsonObject;
    begin
        // [SCENARIO] An Action without a Success condition is a warning: it refuses the schedule until ignoreWarnings says it is meant
        BuildWarningPlaybook();
        CreateTemplate();
        CreateArgument(TempArgument, StrSubstNo(RequestFormat3Tok, PlaybookCodeTok, TemplateCodeTok));
        Handler.ExecuteSchedule(TempArgument);
        ResponseJson := TempArgument.GetResponseJson();
        Assert.AreEqual('PreconditionFailed', TextOf(ResponseJson, 'code'), 'A warning refuses the schedule');

        CreateArgument(TempArgument, StrSubstNo(RequestFormat4Tok, PlaybookCodeTok, TemplateCodeTok));
        Handler.ExecuteSchedule(TempArgument);
        ResponseJson := TempArgument.GetResponseJson();
        Assert.AreEqual('Success', TextOf(ResponseJson, 'status'), 'ignoreWarnings accepts the warning');
        Playbook.Get(PlaybookCodeTok);
        Assert.IsFalse(IsNullGuid(Playbook."Orchestrator Entry ID"), 'Scheduled');
        CleanupAll();
    end;

    [Test]
    procedure CreateOrchestratorEntry_RefusesAnError()
    var
        Playbook: Record "Playbook ori";
        EntryPkId: Guid;
    begin
        // [SCENARIO] The table procedure, used by the Schedule action of the card, verifies too
        BuildErrorPlaybook();
        CreateTemplate();
        Playbook.Get(PlaybookCodeTok);

        asserterror Playbook.CreateOrchestratorEntry(TemplateCodeTok, "Notif. Type ori"::None, '', '', false, "Retry Policy ori"::Always, true, EntryPkId);

        Assert.ExpectedError(SessionText('was not started', 'var ekki ræst'));
        Assert.ExpectedError('CheckWithoutSuccessCondition');
        CleanupAll();
    end;

    [Test]
    procedure CreateOrchestratorEntry_WarningNeedsIgnoreWarnings()
    var
        Playbook: Record "Playbook ori";
        EntryPkId: Guid;
    begin
        BuildWarningPlaybook();
        CreateTemplate();
        Commit();
        Playbook.Get(PlaybookCodeTok);

        asserterror Playbook.CreateOrchestratorEntry(TemplateCodeTok, "Notif. Type ori"::None, '', '', false, "Retry Policy ori"::Always, false, EntryPkId);
        Assert.ExpectedError(SessionText('was not started', 'var ekki ræst'));
        Assert.ExpectedError('ActionWithoutSuccessCondition');

        // The old signature keeps accepting warnings, so existing callers are not refused for them
        Playbook.CreateOrchestratorEntry(TemplateCodeTok, "Notif. Type ori"::None, '', '', false, "Retry Policy ori"::Always, EntryPkId);
        Assert.IsFalse(IsNullGuid(EntryPkId), 'The old signature accepts the warning');
        CleanupAll();
    end;

    [Test]
    procedure ScheduledPlaybookWithErrors_IsReported()
    var
        Playbook: Record "Playbook ori";
        Verify: Codeunit "Playbook Verify ori";
        Findings: JsonArray;
        EntryPkId: Guid;
    begin
        // [SCENARIO] A playbook that was scheduled while clean and has an error since says so
        BuildCleanPlaybook();
        CreateTemplate();
        Playbook.Get(PlaybookCodeTok);
        Playbook.CreateOrchestratorEntry(TemplateCodeTok, "Notif. Type ori"::None, '', '', false, "Retry Policy ori"::Always, EntryPkId);
        Verify.GetFindings(PlaybookCodeTok, Findings);
        Assert.AreEqual(0, Findings.Count(), 'Scheduled and clean: nothing to report');

        Lib.AddStep(PlaybookCodeTok, 20, "Playbook Step Type ori"::Check, "Message Type ori"::"Help.Implementation.Get", HelpRequest(), 0, '', 0);
        Verify.GetFindings(PlaybookCodeTok, Findings);

        Assert.AreEqual(2, Findings.Count(), 'The error and the schedule finding');
        Assert.AreEqual(1, CountFindings(Findings, 'CheckWithoutSuccessCondition', 20), 'The error');
        Assert.AreEqual(1, CountFindings(Findings, 'ScheduledWithErrors', 0), 'The schedule finding is about the playbook as a whole');
        CleanupAll();
    end;

    [Test]
    procedure UnscheduledPlaybookWithErrors_HasNoScheduleFinding()
    var
        Verify: Codeunit "Playbook Verify ori";
        Findings: JsonArray;
    begin
        BuildErrorPlaybook();
        Verify.GetFindings(PlaybookCodeTok, Findings);
        Assert.AreEqual(1, Findings.Count(), 'Only the error');
        Assert.AreEqual(0, CountFindings(Findings, 'ScheduledWithErrors', -1), 'Not scheduled, so nothing to say about a schedule');
        Lib.Cleanup(PlaybookCodeTok);
    end;

    [Test]
    procedure VerifyMessageType_ReportsValidAndCounts()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Playbook Verify ori";
        ResponseJson: JsonObject;
        Token: JsonToken;
    begin
        // [SCENARIO] The answer of Orchestrator.Playbook.Verify: valid, errorCount, warningCount and findings
        BuildErrorPlaybook();
        Lib.AddStep(PlaybookCodeTok, 20, "Playbook Step Type ori"::Action, "Message Type ori"::"Help.Implementation.Get", HelpRequest(), 0, '', 0);
        CreateArgument(TempArgument, StrSubstNo(RequestFormat2Tok, PlaybookCodeTok));

        Handler.ExecuteVerify(TempArgument);

        ResponseJson := TempArgument.GetResponseJson();
        Assert.AreEqual('Success', TextOf(ResponseJson, 'status'), 'status');
        ResponseJson.Get('valid', Token);
        Assert.IsFalse(Token.AsValue().AsBoolean(), 'valid is false with an error');
        ResponseJson.Get('errorCount', Token);
        Assert.AreEqual(1, Token.AsValue().AsInteger(), 'errorCount');
        ResponseJson.Get('warningCount', Token);
        Assert.AreEqual(1, Token.AsValue().AsInteger(), 'warningCount');
        ResponseJson.Get('findings', Token);
        Assert.AreEqual(2, Token.AsArray().Count(), 'findings');
        Lib.Cleanup(PlaybookCodeTok);
    end;

    [Test]
    procedure VerifyMessageType_CleanPlaybook_IsValid()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Playbook Verify ori";
        ResponseJson: JsonObject;
        Token: JsonToken;
    begin
        BuildCleanPlaybook();
        CreateArgument(TempArgument, StrSubstNo(RequestFormat2Tok, PlaybookCodeTok));

        Handler.ExecuteVerify(TempArgument);

        ResponseJson := TempArgument.GetResponseJson();
        ResponseJson.Get('valid', Token);
        Assert.IsTrue(Token.AsValue().AsBoolean(), 'valid');
        ResponseJson.Get('findings', Token);
        Assert.AreEqual(0, Token.AsArray().Count(), 'No findings');
        Lib.Cleanup(PlaybookCodeTok);
    end;

    local procedure VerifyRunRefusesError(LanguageId: Integer; ExpectedStart: Text; ExpectedNextStepStart: Text)
    var
        TempArgument: Record "Message Argument ori" temporary;
        Instance: Record "Playbook Instance ori";
        Handler: Codeunit "Playbook Msg Handler ori";
        ResponseJson: JsonObject;
        Findings: JsonArray;
        Token: JsonToken;
        PreviousLanguage: Integer;
    begin
        // [SCENARIO] Run refuses a playbook with an error: PreconditionFailed on playbookCode, the findings in the answer, nothing runs
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        BuildErrorPlaybook();
        Commit();
        CreateArgument(TempArgument, StrSubstNo(RequestFormat2Tok, PlaybookCodeTok));

        Handler.ExecuteRun(TempArgument);

        ResponseJson := TempArgument.GetResponseJson();
        Assert.AreEqual('Error', TextOf(ResponseJson, 'status'), 'status');
        Assert.AreEqual('PreconditionFailed', TextOf(ResponseJson, 'code'), 'code');
        Assert.AreEqual('playbookCode', TextOf(ResponseJson, 'parameter'), 'parameter');
        Assert.AreEqual(CodeText(), TextOf(ResponseJson, 'received'), 'received');
        Assert.IsTrue(TextOf(ResponseJson, 'error').StartsWith(ExpectedStart), 'Localized start expected: ' + ExpectedStart + ' got: ' + TextOf(ResponseJson, 'error'));
        Assert.IsTrue(TextOf(ResponseJson, 'error').Contains('CheckWithoutSuccessCondition'), 'The text names the finding');
        Assert.IsTrue(TextOf(ResponseJson, 'nextStep').StartsWith(ExpectedNextStepStart), 'Localized next step expected: ' + ExpectedNextStepStart + ' got: ' + TextOf(ResponseJson, 'nextStep'));
        ResponseJson.Get('findings', Token);
        Findings := Token.AsArray();
        Assert.AreEqual(1, Findings.Count(), 'The blocking finding is listed');
        Findings.Get(0, Token);
        Assert.AreEqual('CheckWithoutSuccessCondition', TextOf(Token.AsObject(), 'code'), 'finding code');
        Instance.SetRange("Playbook Code", PlaybookCodeTok);
        Assert.IsTrue(Instance.IsEmpty(), 'Nothing ran: no instance was written');
        Lib.Cleanup(PlaybookCodeTok);
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure VerifyRunWarning(LanguageId: Integer; ExpectedStart: Text)
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Playbook Msg Handler ori";
        ResponseJson: JsonObject;
        PreviousLanguage: Integer;
    begin
        // [SCENARIO] A warning refuses the run too, until ignoreWarnings says the caller means it
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        BuildWarningPlaybook();
        Commit();
        CreateArgument(TempArgument, StrSubstNo(RequestFormat2Tok, PlaybookCodeTok));
        Handler.ExecuteRun(TempArgument);
        ResponseJson := TempArgument.GetResponseJson();
        Assert.AreEqual('PreconditionFailed', TextOf(ResponseJson, 'code'), 'A warning refuses the run');
        Assert.IsTrue(TextOf(ResponseJson, 'error').StartsWith(ExpectedStart), 'Localized start expected: ' + ExpectedStart + ' got: ' + TextOf(ResponseJson, 'error'));

        CreateArgument(TempArgument, StrSubstNo(RequestFormat1Tok, PlaybookCodeTok));
        Handler.ExecuteRun(TempArgument);
        ResponseJson := TempArgument.GetResponseJson();
        Assert.AreEqual('Success', TextOf(ResponseJson, 'status'), 'ignoreWarnings accepts the warning');
        Assert.IsTrue(ResponseJson.Contains('instanceId'), 'The run happened');
        Lib.Cleanup(PlaybookCodeTok);
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure VerifyScheduleRefusesError(LanguageId: Integer; ExpectedStart: Text)
    var
        Playbook: Record "Playbook ori";
        Entry: Record "Scheduled Entry ori";
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Playbook Msg Handler ori";
        ResponseJson: JsonObject;
        PreviousLanguage: Integer;
    begin
        // [SCENARIO] Enabling a schedule runs the same verification: PreconditionFailed, and no Scheduled Entry ori
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        BuildErrorPlaybook();
        CreateTemplate();
        CreateArgument(TempArgument, StrSubstNo(RequestFormat3Tok, PlaybookCodeTok, TemplateCodeTok));

        Handler.ExecuteSchedule(TempArgument);

        ResponseJson := TempArgument.GetResponseJson();
        Assert.AreEqual('PreconditionFailed', TextOf(ResponseJson, 'code'), 'code');
        Assert.IsTrue(TextOf(ResponseJson, 'error').StartsWith(ExpectedStart), 'Localized start expected: ' + ExpectedStart + ' got: ' + TextOf(ResponseJson, 'error'));
        Assert.IsTrue(ResponseJson.Contains('findings'), 'The findings are in the answer');
        Playbook.Get(PlaybookCodeTok);
        Assert.IsTrue(IsNullGuid(Playbook."Orchestrator Entry ID"), 'No entry id on the playbook');
        Entry.SetRange("Related Record System Id", Playbook.SystemId);
        Assert.IsTrue(Entry.IsEmpty(), 'No Scheduled Entry ori was created');
        CleanupAll();
        GlobalLanguage(PreviousLanguage);
    end;

    /// <summary>Step 10 is an Action with its Success condition: nothing to find.</summary>
    local procedure BuildCleanPlaybook()
    begin
        Lib.CreatePlaybook(PlaybookCodeTok);
        Lib.AddStep(PlaybookCodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Help.Implementation.Get", HelpRequest(), 0, '', 0);
        Lib.AddStatusSuccessCondition(PlaybookCodeTok, 10);
    end;

    /// <summary>Step 10 is an Action without a Success condition: one warning.</summary>
    local procedure BuildWarningPlaybook()
    begin
        Lib.CreatePlaybook(PlaybookCodeTok);
        Lib.AddStep(PlaybookCodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Help.Implementation.Get", HelpRequest(), 0, '', 0);
    end;

    /// <summary>Step 10 is a Check without a Success condition: one error.</summary>
    local procedure BuildErrorPlaybook()
    begin
        Lib.CreatePlaybook(PlaybookCodeTok);
        Lib.AddStep(PlaybookCodeTok, 10, "Playbook Step Type ori"::Check, "Message Type ori"::"Help.Implementation.Get", HelpRequest(), 0, '', 0);
    end;

    local procedure CreateTemplate()
    var
        RecurringTemplate: Record "Recurring Template ori";
    begin
        if RecurringTemplate.Get(TemplateCodeTok) then
            exit;
        RecurringTemplate.Init();
        RecurringTemplate.Code := TemplateCodeTok;
        RecurringTemplate.Description := 'Gate test template';
        RecurringTemplate."Run on Mondays" := true;
        RecurringTemplate."No. of Minutes between Runs" := 60;
        RecurringTemplate.Insert(true);
    end;

    local procedure CleanupAll()
    var
        Playbook: Record "Playbook ori";
        Entry: Record "Scheduled Entry ori";
        RecurringTemplate: Record "Recurring Template ori";
    begin
        if Playbook.Get(PlaybookCodeTok) then
            if not IsNullGuid(Playbook."Orchestrator Entry ID") then
                if Entry.Get(Playbook."Orchestrator Entry ID") then
                    Entry.Delete(true);
        Lib.Cleanup(PlaybookCodeTok);
        if RecurringTemplate.Get(TemplateCodeTok) then
            RecurringTemplate.Delete(true);
        Commit();
    end;

    // ---- #558: Stop At First Success -------------------------------------------------------

    [Test]
    procedure S558_HitOnTheFirstItem_1033And1039()
    var
        OriginalLanguage: Integer;
    begin
        OriginalLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        VerifyHitAt(1, 'The search stopped. Items not tried: 2.');
        GlobalLanguage(1039);
        VerifyHitAt(1, 'Leitin var stöðvuð. Fjöldi hluta sem ekki var reyndur: 2.');
        GlobalLanguage(OriginalLanguage);
    end;

    [Test]
    procedure S558_HitOnTheMiddleItem()
    begin
        VerifyHitAt(2, SessionText('The search stopped. Items not tried: 1.', 'Leitin var stöðvuð. Fjöldi hluta sem ekki var reyndur: 1.'));
    end;

    [Test]
    procedure S558_HitOnTheLastItem_WritesNoUntriedLine()
    begin
        VerifyHitAt(3, '');
    end;

    [Test]
    procedure S558_NoHit_TakesTheFailurePathAndDoesNotFailTheRun()
    var
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        InstanceId: Guid;
    begin
        BuildSearch(ItemText('A', NoAnswer()) + ',' + ItemText('B', NotFoundAnswer()) + ',' + ItemText('C', NoAnswer()));
        RunSearch(InstanceId);

        Instance.Get(InstanceId);
        Assert.AreEqual(Instance.Status::Completed, Instance.Status, 'No hit does not fail the run');
        Assert.AreEqual(3, Mock.Calls('S'), 'Every item is tried');
        Assert.AreEqual(1, Mock.Calls('MISS'), 'The failure path is taken');
        Assert.AreEqual(0, Mock.Calls('HIT'), 'The success path is not taken');
        AssertStepValue('_steps.20.checkResult', 'false');
        AssertStepValue('_steps.20.items.checkFailed', '3');
        AssertStepValue('_steps.20.status', 'Completed');
        Assert.IsFalse(HasValue('20.first'), 'first does not exist without a hit');
        StepLog.Get(InstanceId, 20, 1);
        Assert.AreEqual(StepLog.Status::Cancelled, StepLog.Status, 'RecordNotFound is the answer no');
        Assert.AreEqual('', StepLog."Error Text", 'No error text on an answer of no');
        Assert.AreNotEqual('', StepLog."Outcome Note", 'The note says the answer was no');
        DropSearch();
    end;

    [Test]
    procedure S558_EmptyListAndMissingPath_AreNoHitWithDifferentLines()
    var
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        Step: Record "Playbook Step ori";
        InstanceId: Guid;
        EmptyNote: Text;
    begin
        BuildSearch('');
        RunSearch(InstanceId);
        Instance.Get(InstanceId);
        Assert.AreEqual(Instance.Status::Completed, Instance.Status, 'An empty list is no failure');
        Assert.AreEqual(1, Mock.Calls('MISS'), 'An empty list takes the failure path');
        AssertStepValue('_steps.20.checkResult', 'false');
        StepLog.Get(InstanceId, 20, 0);
        EmptyNote := StepLog."Outcome Note";
        Assert.AreNotEqual('', EmptyNote, 'One line says there was nothing to try');

        Step.Get(PlaybookCodeTok, 20);
        Step."Iterate Array Path" := 'lsit';
        Step.Modify(true);
        RunSearch(InstanceId);
        Instance.Get(InstanceId);
        Assert.AreEqual(Instance.Status::Completed, Instance.Status, 'A missing path is no failure');
        Assert.AreEqual(1, Mock.Calls('MISS'), 'A missing path takes the failure path');
        StepLog.Get(InstanceId, 20, 0);
        Assert.AreNotEqual(EmptyNote, StepLog."Outcome Note", 'A mistyped path can be seen');
        AssertContains(StepLog."Outcome Note", 'lsit');
        DropSearch();
    end;

    [Test]
    procedure S558_OtherErrorStopsTheStep()
    begin
        VerifyHardError(ErrorAnswer(), 'Service down', false);
    end;

    [Test]
    procedure S558_RaisedErrorStopsTheStep()
    begin
        VerifyHardError('"RAISE"', 'Scripted failure', false);
    end;

    [Test]
    procedure S558_EmptyAnswerStopsTheStep()
    begin
        VerifyHardError('"EMPTY"', '20', false);
    end;

    [Test]
    procedure S558_UnresolvedReferenceStopsTheStep()
    var
        Instance: Record "Playbook Instance ori";
        InstanceId: Guid;
    begin
        BuildSearch(ItemText('A', HitAnswer()) + ',' + ItemText('B', HitAnswer()));
        SetTemplate(20, '{"step":"S","subject":"@_current.nothing","answer":"@_current.answer"}');
        RunSearch(InstanceId);
        Instance.Get(InstanceId);
        Assert.AreEqual(Instance.Status::Failed, Instance.Status, 'An unresolved reference is a hard error');
        Assert.AreEqual(0, Mock.Calls('S'), 'Nothing is sent');
        Assert.AreEqual(1, Mock.Calls('MISS'), 'The failure path is taken');
        AssertContains(Instance."Error Text", '_current.nothing');
        DropSearch();
    end;

    [Test]
    procedure S558_ExcludedSearchStepIsReportedUnderTail()
    begin
        VerifyHardError(ErrorAnswer(), 'Service down', true);
    end;

    [Test]
    procedure S558_NoSuccessConditionIsNeverAHit()
    var
        Condition: Record "Playbook Condition ori";
        Instance: Record "Playbook Instance ori";
        InstanceId: Guid;
    begin
        BuildSearch(ItemText('A', HitAnswer()) + ',' + ItemText('B', HitAnswer()));
        Condition.SetRange("Playbook Code", PlaybookCodeTok);
        Condition.SetRange("Step No.", 20);
        Condition.DeleteAll(true);
        RunSearch(InstanceId);
        Instance.Get(InstanceId);
        Assert.AreEqual(Instance.Status::Failed, Instance.Status, 'Without Success conditions there is no hit');
        Assert.AreEqual(1, Mock.Calls('S'), 'The next item is not tried');
        DropSearch();
    end;

    [Test]
    procedure S558_SourceWithoutStoredAnswerFailsTheStep()
    var
        Step: Record "Playbook Step ori";
        Instance: Record "Playbook Instance ori";
        InstanceId: Guid;
    begin
        BuildSearch(ItemText('A', HitAnswer()));
        Step.Get(PlaybookCodeTok, 20);
        Step."Iterate Source Step No." := 15;
        Step.Modify(true);
        RunSearch(InstanceId);
        Instance.Get(InstanceId);
        Assert.AreEqual(Instance.Status::Failed, Instance.Status, 'An unsearched list is not the answer no');
        Assert.AreEqual(0, Mock.Calls('S'), 'Nothing is called');
        AssertContains(Instance."Error Text", '15');
        DropSearch();
    end;

    [Test]
    procedure S558_SkipIfStepFailedHandlesOnlyTheHit()
    var
        InstanceId: Guid;
    begin
        BuildSearch(ItemText('A', NotFoundAnswer()) + ',' + ItemText('B', HitAnswer()) + ',' + ItemText('C', HitAnswer()));
        Lib.AddStep(PlaybookCodeTok, 50, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.ConditionResponse",
            '{"step":"W","value":"@_current.value"}', 10, 'list', 20);
        Lib.SetNextSteps(PlaybookCodeTok, 30, 50, 0);
        Lib.SetNextSteps(PlaybookCodeTok, 40, 0, 0);
        RunSearch(InstanceId);
        Assert.AreEqual(1, Mock.Calls('W'), 'Only the hit is handled');
        DropSearch();
    end;

    [Test]
    procedure S558_AStepThatRunsAgainForgetsTheEarlierHit()
    var
        Instance: Record "Playbook Instance ori";
        Answers: List of [Text];
        InstanceId: Guid;
    begin
        // [SCENARIO] Step 30 sends the run back to the search once; the second search finds nothing
        BuildSearch(ItemText('A', HitAnswer()));
        SetTemplate(20, '{"step":"S"}');
        SetTemplate(30, '{"step":"AGAIN"}');
        Lib.AddCondition(PlaybookCodeTok, 30, "Playbook Cond. Type ori"::Start, 10000, '20.first.item.value', "Playbook Cond. Operator ori"::Equals, 'A');
        Lib.SetNextSteps(PlaybookCodeTok, 30, 20, 0);
        Answers.Add(HitAnswer());
        Answers.Add(NoAnswer());
        Mock.Script('S', Answers);
        Lib.RunPlaybook(PlaybookCodeTok, InstanceId);

        Instance.Get(InstanceId);
        Assert.AreEqual(2, Mock.Calls('S'), 'The search ran twice');
        Assert.AreEqual(1, Mock.Calls('MISS'), 'The second search found nothing');
        Assert.IsFalse(HasValue('20.first'), 'The old hit is gone');
        DropSearch();
    end;

    [Test]
    procedure S558_SettingOff_EveryItemIsCalled()
    var
        Step: Record "Playbook Step ori";
        InstanceId: Guid;
    begin
        BuildSearch(ItemText('A', HitAnswer()) + ',' + ItemText('B', HitAnswer()) + ',' + ItemText('C', HitAnswer()));
        Step.Get(PlaybookCodeTok, 20);
        Step."Stop At First Success" := false;
        Step.Modify(true);
        RunSearch(InstanceId);
        Assert.AreEqual(3, Mock.Calls('S'), 'A repeating step runs for every item');
        Assert.IsFalse(HasValue('20.first'), 'No first without the setting');
        DropSearch();
    end;

    [Test]
    procedure S558_VehicleExample_SendsEachPlateAsSubject()
    var
        StepLog: Record "Playbook Step Log ori";
        InstanceId: Guid;
    begin
        // [SCENARIO] AC7: the Iceland.Vehicle.Get example with a read-only mock of the service
        BuildSearch(ItemText('AA001', NotFoundAnswer()) + ',' + ItemText('BB002', HitAnswer()) + ',' + ItemText('CC003', HitAnswer()));
        SetTemplate(20, '{"step":"S","subject":"@_current.value","answer":"@_current.answer"}');
        RunSearch(InstanceId);
        Assert.AreEqual(2, Mock.Calls('S'), 'The third plate is not asked for');
        StepLog.Get(InstanceId, 20, 1);
        AssertContains(StepLog.GetRequestSent(), '"subject":"BB002"');
        AssertStepValue('20.first.item.value', 'BB002');
        AssertStepValue('20.first.response.found', 'yes');
        DropSearch();
    end;

    [Test]
    procedure S558_Paged_HitOnThePageTwoReadsNoFurtherPage()
    var
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        InstanceId: Guid;
    begin
        RunPagedSearch(NoAnswer(), HitAnswer(), InstanceId);
        Instance.Get(InstanceId);
        Assert.AreEqual(Instance.Status::Completed, Instance.Status, 'Completed');
        Assert.AreEqual(2, Mock.Calls('SRC'), 'Page 3 is not requested');
        Assert.AreEqual(3, Mock.Calls('S'), 'Two items of page 1 and the hit');
        Assert.AreEqual(1, Mock.Calls('HIT'), 'The success path after the block');
        AssertStepValue('20.first.item.value', 'C');
        AssertStepValue('_steps.20.checkResult', 'true');
        StepLog.Get(InstanceId, 20, 3);
        Assert.AreEqual(
            SessionText('The search stopped. Items not tried: 1. Later pages were not read.', 'Leitin var stöðvuð. Fjöldi hluta sem ekki var reyndur: 1. Síðari síður voru ekki lesnar.'),
            StepLog."Outcome Note", 'The line names the untried items and the unread pages');
        DropSearch();
    end;

    [Test]
    procedure S558_Paged_NoHitOnAnyPageTakesTheFailurePathOfTheSearchStep()
    var
        Instance: Record "Playbook Instance ori";
        InstanceId: Guid;
    begin
        RunPagedSearch(NoAnswer(), NoAnswer(), InstanceId);
        Instance.Get(InstanceId);
        Assert.AreEqual(Instance.Status::Completed, Instance.Status, 'No hit does not fail the run');
        Assert.AreEqual(3, Mock.Calls('SRC'), 'Every page is read');
        Assert.AreEqual(5, Mock.Calls('S'), 'Every item is tried');
        Assert.AreEqual(1, Mock.Calls('MISS'), 'The failure path of the search step');
        Assert.AreEqual(0, Mock.Calls('HIT'), 'Not the success path');
        AssertStepValue('_steps.20.checkResult', 'false');
        DropSearch();
    end;

    [Test]
    procedure S558_Paged_HardErrorEndsTheBlock()
    var
        Instance: Record "Playbook Instance ori";
        InstanceId: Guid;
    begin
        RunPagedSearch(NoAnswer(), ErrorAnswer(), InstanceId);
        Instance.Get(InstanceId);
        Assert.AreEqual(Instance.Status::Failed, Instance.Status, 'Failed');
        Assert.AreEqual(2, Mock.Calls('SRC'), 'Page 3 is not requested');
        Assert.AreEqual(1, Mock.Calls('MISS'), 'The failure path of the search step');
        DropSearch();
    end;

    [Test]
    procedure S558_Paged_NoHitThenNumbersTheNextLoopFromZero()
    var
        InstanceId: Guid;
    begin
        LoopOnTheFailurePath := true;
        RunPagedSearch(NoAnswer(), NoAnswer(), InstanceId);
        VerifyLoopNumberedFromZero(InstanceId, 'E');
    end;

    [Test]
    procedure S558_Paged_HardErrorThenNumbersTheNextLoopFromZero()
    var
        InstanceId: Guid;
    begin
        LoopOnTheFailurePath := true;
        RunPagedSearch(NoAnswer(), ErrorAnswer(), InstanceId);
        VerifyLoopNumberedFromZero(InstanceId, 'C');
    end;

    [Test]
    procedure S558_MoreThanTheLimitKeepsTheNoteAndCountsTheFailure()
    var
        Step: Record "Playbook Step ori";
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        InstanceId: Guid;
        Items: TextBuilder;
        Pages: List of [Text];
        i: Integer;
    begin
        for i := 1 to 10001 do begin
            if i > 1 then
                Items.Append(',');
            Items.Append(ItemText('A', NoAnswer()));
        end;
        BuildSearch('');
        SetTemplate(10, '{"step":"SRC"}');
        // Every item is skipped (step 10 has no per-item success), so the run reaches the limit without 10000 calls.
        Step.Get(PlaybookCodeTok, 20);
        Step."Skip If Step Failed" := 10;
        Step.Modify(true);
        Pages.Add('{"status":"Success","list":[' + Items.ToText() + ']}');
        Mock.Script('SRC', Pages);
        Lib.RunPlaybook(PlaybookCodeTok, InstanceId);

        Instance.Get(InstanceId);
        Assert.AreEqual(Instance.Status::Failed, Instance.Status, 'The rest of the list was not searched');
        Assert.AreEqual(1, Instance."Steps Failed", 'The limit counts as a failed step');
        Assert.AreEqual(0, Mock.Calls('S'), 'No item is called');
        StepLog.Get(InstanceId, 20, 10000);
        Assert.AreEqual(StepLog.Status::Failed, StepLog.Status, 'The limit row');
        AssertContains(StepLog."Error Text", '10000');
        Assert.AreNotEqual('', StepLog."Outcome Note", 'The line that says how many were not tried');
        AssertContains(StepLog."Outcome Note", '1.');
        DropSearch();
    end;

    [Test]
    procedure S558_ExportImportAndDataRecordsKeepTheSetting()
    var
        Step: Record "Playbook Step ori";
        TableJSONExport: Codeunit "Table JSON Export ori";
        TableJSONImport: Codeunit "Table JSON Import ori";
        Envelope: JsonObject;
        EnvelopeText: Text;
    begin
        BuildSearch(ItemText('A', HitAnswer()));
        Envelope := TableJSONExport.ExportPlaybook(PlaybookCodeTok);
        Lib.Cleanup(PlaybookCodeTok);
        TableJSONImport.ImportPlaybookFromUI(Envelope);
        Step.Get(PlaybookCodeTok, 20);
        Assert.IsTrue(Step."Stop At First Success", 'On survives the round trip');
        Step.Get(PlaybookCodeTok, 30);
        Assert.IsFalse(Step."Stop At First Success", 'Off survives the round trip');

        // A file from before the field existed
        Envelope.WriteTo(EnvelopeText);
        AssertContains(EnvelopeText, '"StopAtFirstSuccess":');
        EnvelopeText := EnvelopeText.Replace('"StopAtFirstSuccess":', '"NotAFieldOfThisTable":');
        Clear(Envelope);
        Envelope.ReadFrom(RemoveProperty(EnvelopeText, 'NotAFieldOfThisTable'));
        Lib.Cleanup(PlaybookCodeTok);
        TableJSONImport.ImportPlaybookFromUI(Envelope);
        Step.Get(PlaybookCodeTok, 20);
        Assert.IsFalse(Step."Stop At First Success", 'A file without the field imports as off');
        DropSearch();
    end;

    [Test]
    procedure S558_DataRecordsSetAndGetTheSetting()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Step: Record "Playbook Step ori";
        Helper: Codeunit "Orch Dispatch Helper ori";
        SetupPage: TestPage "Setup ori";
        SavedGuard: Text;
        ResponseText: Text;
        PreviousLanguage: Integer;
    begin
        BuildSearch(ItemText('A', HitAnswer()));
        // The guard option is set by its English caption, whatever language the test session runs in.
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        SetupPage.OpenEdit();
        SavedGuard := SetupPage."ChangeLog Write Guard ori".Value();
        SetupPage."ChangeLog Write Guard ori".SetValue('Open');
        SetupPage.Close();
        Commit();
        CreateArgument(TempArgument, '{"tableName":"Playbook Step ori","data":[{"primaryKey":{"PlaybookCode":"GATE-109","StepNo_":20},"fields":{"StopAtFirstSuccess":false}}]}');
        Helper.Execute("Message Type ori"::"Data.Records.Set", TempArgument);
        Step.Get(PlaybookCodeTok, 20);
        TempArgument.GetResponseJson().WriteTo(ResponseText);
        Assert.IsFalse(Step."Stop At First Success", 'Data.Records.Set writes the field: ' + ResponseText);
        CreateArgument(TempArgument, '{"tableName":"Playbook Step ori","tableView":"WHERE(Playbook Code=CONST(GATE-109),Step No.=CONST(20))"}');
        Helper.Execute("Message Type ori"::"Data.Records.Get", TempArgument);
        TempArgument.GetResponseJson().WriteTo(ResponseText);
        AssertContains(ResponseText, '"StopAtFirstSuccess":');
        SetupPage.OpenEdit();
        SetupPage."ChangeLog Write Guard ori".SetValue(SavedGuard);
        SetupPage.Close();
        GlobalLanguage(PreviousLanguage);
        DropSearch();
    end;

    [Test]
    procedure S558_Verify_ReportsWhereTheSettingDoesNotApply()
    var
        Step: Record "Playbook Step ori";
    begin
        BuildSearch(ItemText('A', HitAnswer()));
        AssertFinding('StopAtFirstSuccessNotApplicable', 20, 0);
        AssertFinding('StopOnItemErrorIgnored', 20, 0);

        Step.Get(PlaybookCodeTok, 20);
        Step."Stop On Item Error" := true;
        Step.Modify(true);
        AssertFinding('StopOnItemErrorIgnored', 20, 1);

        Step."Stop On Item Error" := false;
        Step."Step Type" := Step."Step Type"::Action;
        Step.Modify(true);
        AssertFinding('StopAtFirstSuccessNotApplicable', 20, 1);
        Step."Step Type" := Step."Step Type"::Check;
        Step."Iterate Array Path" := '';
        Step.Modify(true);
        AssertFinding('StopAtFirstSuccessNotApplicable', 20, 1);
        Step."Iterate Array Path" := 'list';
        Step."Retry Until Done" := true;
        Step.Modify(true);
        AssertFinding('StopAtFirstSuccessNotApplicable', 20, 1);
        Step."Retry Until Done" := false;
        Step.Paged := true;
        Step.Modify(true);
        AssertFinding('StopAtFirstSuccessNotApplicable', 20, 1);
        Step.Paged := false;
        Step."Commit After Step" := false;
        Step.Modify();
        AssertFinding('StopAtFirstSuccessNotApplicable', 20, 1);
        DropSearch();
    end;

    [Test]
    procedure S558_Verify_PagedBlockRules()
    var
        Step: Record "Playbook Step ori";
    begin
        BuildSearch(ItemText('A', HitAnswer()));
        Step.Get(PlaybookCodeTok, 10);
        Step.Paged := true;
        Step."Page Through Step No." := 30;
        Step.Modify(true);
        AssertFinding('StopAtFirstSuccessFailureInBlock', 20, 0);
        Lib.SetNextSteps(PlaybookCodeTok, 20, 30, 30);
        AssertFinding('StopAtFirstSuccessFailureInBlock', 20, 1);
        Step.Get(PlaybookCodeTok, 30);
        Step."Step Type" := Step."Step Type"::Check;
        Step."Iterate Source Step No." := 10;
        Step."Iterate Array Path" := 'list';
        Step."Stop At First Success" := true;
        Step.Modify(true);
        AssertFinding('StopAtFirstSuccessTwiceInBlock', 30, 1);
        DropSearch();
    end;

    [Test]
    procedure S558_Verify_ReferencesToFirst_1033And1039()
    var
        Step: Record "Playbook Step ori";
        OriginalLanguage: Integer;
    begin
        BuildSearch(ItemText('A', HitAnswer()));
        AssertFinding('FirstReferenceNotAvailable', 30, 0);
        SetTemplate(30, '{"step":"HIT","a":"@20.first.other"}');
        AssertFinding('FirstReferenceNotAvailable', 30, 1);
        SetTemplate(30, '{"step":"HIT","a":"@20.first.response.found"}');
        AssertFinding('FirstReferenceNotAvailable', 30, 0);
        Step.Get(PlaybookCodeTok, 20);
        Step."Stop At First Success" := false;
        Step.Modify(true);
        OriginalLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        AssertFinding('FirstReferenceNotAvailable', 30, 1);
        AssertContains(FindingText('FirstReferenceNotAvailable', 'message'), 'only a step with Stop At First Success');
        GlobalLanguage(1039);
        AssertContains(FindingText('FirstReferenceNotAvailable', 'message'), 'aðeins skref með Hætta við fyrsta árangur');
        AssertContains(FindingText('FirstReferenceNotAvailable', 'nextStep'), 'Kveiktu á Hætta við fyrsta árangur');
        GlobalLanguage(OriginalLanguage);
        DropSearch();
    end;

    [Test]
    procedure S558_StopStepRefusesTheSetting()
    var
        Step: Record "Playbook Step ori";
    begin
        Lib.CreatePlaybook(PlaybookCodeTok);
        Lib.AddStep(PlaybookCodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Help.Implementation.Get", HelpRequest(), 0, '', 0);
        Step.Get(PlaybookCodeTok, 10);
        Step.Validate("Step Kind", Step."Step Kind"::StopWithError);
        asserterror Step.Validate("Stop At First Success", true);
        Assert.ExpectedError(Step.FieldCaption("Stop At First Success"));
        Lib.Cleanup(PlaybookCodeTok);
    end;

    [Test]
    procedure S558_HitWithAssignedPermissionSetsOnly()
    var
        Instance: Record "Playbook Instance ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        InstanceId: Guid;
    begin
        BuildSearch(ItemText('A', NotFoundAnswer()) + ',' + ItemText('B', HitAnswer()));
        LowerPermissions.SetExactPermissionSet('BIFROST Full ori');
        LowerPermissions.AddPermissionSet('BIFROST API ori');
        LowerPermissions.AddPermissionSet('BIFROST Orchestr ori');
        RunSearch(InstanceId);
        LowerPermissions.SetOutsideO365Scope();
        Instance.Get(InstanceId);
        Assert.AreEqual(Instance.Status::Completed, Instance.Status, 'The run completes with the assigned sets');
        Assert.AreEqual(2, Mock.Calls('S'), 'Both items are tried');
        DropSearch();
    end;

    local procedure VerifyHitAt(HitNo: Integer; ExpectedNote: Text)
    var
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        InstanceId: Guid;
        Items: Text;
        Values: List of [Text];
        i: Integer;
    begin
        Values := 'A,B,C'.Split(',');
        for i := 1 to 3 do begin
            if Items <> '' then
                Items += ',';
            if i < HitNo then
                Items += ItemText(Values.Get(i), NotFoundAnswer())
            else
                Items += ItemText(Values.Get(i), HitAnswer());
        end;
        BuildSearch(Items);
        RunSearch(InstanceId);

        Instance.Get(InstanceId);
        Assert.AreEqual(Instance.Status::Completed, Instance.Status, 'Not found does not fail the run');
        Assert.AreEqual(HitNo, Mock.Calls('S'), 'Items after the hit are not called');
        Assert.AreEqual(1, Mock.Calls('HIT'), 'The success path is taken');
        Assert.AreEqual(0, Mock.Calls('MISS'), 'The failure path is not taken');
        AssertStepValue('20.first.item.value', Values.Get(HitNo));
        AssertStepValue('20.first.response.found', 'yes');
        AssertStepValue('_steps.20.checkResult', 'true');
        AssertStepValue('_steps.20.items.total', '3');
        if HitNo < 3 then begin
            AssertStepValue('_steps.20.items.skipped', Format(3 - HitNo));
            StepLog.Get(InstanceId, 20, HitNo);
            Assert.AreEqual(ExpectedNote, StepLog."Outcome Note", 'One line says how many were not tried');
            Assert.AreEqual('', StepLog."Error Text", 'The line is a note');
        end else
            Assert.IsFalse(StepLog.Get(InstanceId, 20, HitNo), 'Nothing left untried, no line');
        DropSearch();
    end;

    local procedure VerifyHardError(SecondAnswer: Text; ExpectedErrorPart: Text; Excluded: Boolean)
    var
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        InstanceId: Guid;
    begin
        BuildSearch(ItemText('A', NotFoundAnswer()) + ',' + ItemText('B', HitAnswer()) + ',' + ItemText('C', HitAnswer()));
        SetSecondAnswer(SecondAnswer);
        if Excluded then
            Lib.SetExcludeFromRunStatus(PlaybookCodeTok, 20);
        RunSearch(InstanceId);

        Instance.Get(InstanceId);
        Assert.AreEqual(1, Mock.Calls('MISS'), 'The failure path is taken');
        Assert.AreEqual(0, Mock.Calls('HIT'), 'The success path is not taken');
        StepLog.Get(InstanceId, 20, 1);
        Assert.AreEqual(StepLog.Status::Failed, StepLog.Status, 'The log shows the failed item');
        AssertContains(StepLog."Error Text", ExpectedErrorPart);
        Assert.IsTrue(StepLog.Get(InstanceId, 20, 2), 'The untried line');
        Assert.AreEqual(StepLog.Status::Cancelled, StepLog.Status, 'The third item is not tried');
        Assert.IsFalse(HasValue('20.first'), 'No first after an error');
        if Excluded then
            AssertStepValue('_tail.20.status', 'Failed')
        else begin
            AssertStepValue('_steps.20.status', 'Failed');
            Assert.AreEqual(Instance.Status::Failed, Instance.Status, 'The run is Failed');
        end;
        DropSearch();
    end;

    /// <summary>Replaces the answer of the second item (B) in the source step of BuildSearch.</summary>
    local procedure SetSecondAnswer(Answer: Text)
    var
        Step: Record "Playbook Step ori";
        Template: Text;
    begin
        Step.Get(PlaybookCodeTok, 10);
        Template := Step.GetRequestTemplate();
        Template := Template.Replace(ItemText('B', HitAnswer()), ItemText('B', Answer));
        SetTemplate(10, Template);
    end;

    /// <summary>10 lists the items, 20 searches them, 30 is the success path and 40 the failure path.</summary>
    local procedure BuildSearch(Items: Text)
    var
        Step: Record "Playbook Step ori";
    begin
        Lib.CreatePlaybook(PlaybookCodeTok);
        Lib.AddStep(PlaybookCodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.ConditionResponse",
            '{"step":"SRC","answer":{"status":"Success","list":[' + Items + ']}}', 0, '', 0);
        Lib.AddStatusSuccessCondition(PlaybookCodeTok, 10);
        Lib.AddStep(PlaybookCodeTok, 20, "Playbook Step Type ori"::Check, "Message Type ori"::"Test.Orchestrator.ConditionResponse",
            '{"step":"S","answer":"@_current.answer"}', 10, 'list', 0);
        Lib.AddSuccessCondition(PlaybookCodeTok, 20, 'found', 'yes');
        Step.Get(PlaybookCodeTok, 20);
        Step.Validate("Stop At First Success", true);
        Step.Modify(true);
        Lib.AddStep(PlaybookCodeTok, 30, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.ConditionResponse",
            '{"step":"HIT"}', 0, '', 0);
        Lib.AddStatusSuccessCondition(PlaybookCodeTok, 30);
        Lib.AddStep(PlaybookCodeTok, 40, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.ConditionResponse",
            '{"step":"MISS"}', 0, '', 0);
        Lib.AddStatusSuccessCondition(PlaybookCodeTok, 40);
        Lib.SetNextSteps(PlaybookCodeTok, 20, 30, 40);
        Lib.SetNextSteps(PlaybookCodeTok, 30, 0, 0);
    end;

    /// <summary>Three pages of two, two and one item; page 2 holds the given answer for its first item.</summary>
    local procedure RunPagedSearch(PageOneAnswer: Text; PageTwoAnswer: Text; var InstanceId: Guid)
    var
        Step: Record "Playbook Step ori";
        Pages: List of [Text];
    begin
        BuildSearch('');
        SetTemplate(10, '{"step":"SRC"}');
        Step.Get(PlaybookCodeTok, 10);
        Step.Paged := true;
        Step."Page Size" := 2;
        Step."Page Through Step No." := 20;
        Step.Modify(true);
        Pages.Add(PageText(ItemText('A', PageOneAnswer) + ',' + ItemText('B', NoAnswer())));
        Pages.Add(PageText(ItemText('C', PageTwoAnswer) + ',' + ItemText('D', NoAnswer())));
        Pages.Add(PageText(ItemText('E', NoAnswer())));
        Mock.Script('SRC', Pages);
        if LoopOnTheFailurePath then
            BuildLoopOnTheFailurePath();
        Lib.RunPlaybook(PlaybookCodeTok, InstanceId);
    end;

    /// <summary>Makes step 40 of the paged search a loop over the last page, followed by a step that reads item 0.</summary>
    local procedure BuildLoopOnTheFailurePath()
    var
        Step: Record "Playbook Step ori";
    begin
        LoopOnTheFailurePath := false;
        Step.Get(PlaybookCodeTok, 40);
        Step."Iterate Source Step No." := 10;
        Step."Iterate Array Path" := 'list';
        Step.Modify(true);
        Lib.AddStep(PlaybookCodeTok, 50, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.ConditionResponse",
            '{"step":"NEXT","value":"@40.0._item.value"}', 0, '', 0);
        Lib.AddStatusSuccessCondition(PlaybookCodeTok, 50);
        Lib.SetNextSteps(PlaybookCodeTok, 40, 50, 0);
    end;

    local procedure VerifyLoopNumberedFromZero(InstanceId: Guid; FirstValue: Text)
    var
        StepLog: Record "Playbook Step Log ori";
    begin
        Assert.IsTrue(StepLog.Get(InstanceId, 40, 0), 'The loop logs its first item as iteration 0');
        AssertStepValue('40.0._item.value', FirstValue);
        StepLog.Get(InstanceId, 50, 0);
        Assert.AreEqual(StepLog.Status::Completed, StepLog.Status, 'The numbered reference resolves');
        Assert.AreEqual(1, Mock.Calls('NEXT'), 'The step after the loop runs');
        DropSearch();
    end;

    local procedure PageText(Items: Text): Text
    begin
        exit('{"status":"Success","noOfRecords":5,"list":[' + Items + ']}');
    end;

    local procedure RunSearch(var InstanceId: Guid)
    var
        NotScripted: List of [Text];
    begin
        NotScripted.Add('{"status":"Success"}');
        Mock.Script('-', NotScripted);
        Lib.RunPlaybook(PlaybookCodeTok, InstanceId);
    end;

    local procedure DropSearch()
    begin
        Mock.ResetScript();
        Lib.Cleanup(PlaybookCodeTok);
    end;

    local procedure ItemText(Value: Text; Answer: Text): Text
    begin
        exit('{"value":"' + Value + '","answer":' + Answer + '}');
    end;

    local procedure HitAnswer(): Text
    begin
        exit('{"status":"Success","found":"yes"}');
    end;

    local procedure NoAnswer(): Text
    begin
        exit('{"status":"Success","found":"no"}');
    end;

    local procedure NotFoundAnswer(): Text
    begin
        exit('{"status":"Error","code":"RecordNotFound","error":"No vehicle"}');
    end;

    local procedure ErrorAnswer(): Text
    begin
        exit('{"status":"Error","code":"BusinessCentralError","error":"Service down"}');
    end;

    local procedure SetTemplate(StepNo: Integer; Template: Text)
    var
        Step: Record "Playbook Step ori";
    begin
        Step.Get(PlaybookCodeTok, StepNo);
        Clear(Step."Request Template");
        Step.SetRequestTemplate(Template);
        Step.Modify(true);
    end;

    local procedure AssertContains(Actual: Text; Part: Text)
    begin
        Assert.IsTrue(Actual.Contains(Part), '"' + Actual + '" does not contain "' + Part + '"');
    end;

    local procedure HasValue(Path: Text): Boolean
    var
        Workspace: Codeunit "Playbook Workspace ori";
        Token: JsonToken;
    begin
        exit(Workspace.GetToken(Path, Token));
    end;

    local procedure AssertStepValue(Path: Text; Expected: Text)
    var
        Workspace: Codeunit "Playbook Workspace ori";
        Token: JsonToken;
    begin
        Assert.IsTrue(Workspace.GetToken(Path, Token), Path);
        Assert.AreEqual(Expected, Token.AsValue().AsText(), Path);
    end;

    local procedure AssertFinding(FindingCode: Text; StepNo: Integer; Expected: Integer)
    var
        Verify: Codeunit "Playbook Verify ori";
        Findings: JsonArray;
    begin
        Verify.GetFindings(CopyStr(CodeText(), 1, 20), Findings);
        Assert.AreEqual(Expected, CountFindings(Findings, FindingCode, StepNo), FindingCode);
    end;

    local procedure FindingText(FindingCode: Text; PropertyName: Text): Text
    var
        Verify: Codeunit "Playbook Verify ori";
        Findings: JsonArray;
        Token: JsonToken;
    begin
        Verify.GetFindings(CopyStr(CodeText(), 1, 20), Findings);
        foreach Token in Findings do
            if TextOf(Token.AsObject(), 'code') = FindingCode then
                exit(TextOf(Token.AsObject(), PropertyName));
    end;

    local procedure RemoveProperty(Source: Text; PropertyName: Text) Result: Text
    var
        Start: Integer;
        Stop: Integer;
    begin
        // The properties are booleans written as "name":true, or "name":false,
        Result := Source;
        Start := Result.IndexOf('"' + PropertyName + '":');
        while Start > 0 do begin
            Stop := Start + StrLen(PropertyName) + 3;
            while not (CopyStr(Result, Stop, 1) in [',', '}']) do
                Stop += 1;
            if CopyStr(Result, Stop, 1) = ',' then
                Result := DelStr(Result, Start, Stop - Start + 1)
            else
                Result := DelStr(Result, Start - 1, Stop - Start + 1);
            Start := Result.IndexOf('"' + PropertyName + '":');
        end;
    end;

    local procedure CodeText(): Text
    begin
        exit(PlaybookCodeTok);
    end;

    local procedure HelpRequest(): Text
    begin
        exit('{"messageTypes":["Orchestrator.Playbook.Schedule"],"chapters":["parameters"]}');
    end;

    local procedure CreateArgument(var TempArgument: Record "Message Argument ori" temporary; RequestJsonText: Text)
    var
        RequestJson: JsonObject;
    begin
        TempArgument.Reset();
        TempArgument.DeleteAll();
        TempArgument.Init();
        TempArgument.Insert();
        RequestJson.ReadFrom(RequestJsonText);
        TempArgument.SetRequestJson(RequestJson);
    end;

    local procedure CountFindings(Findings: JsonArray; FindingCode: Text; StepNo: Integer): Integer
    var
        Token: JsonToken;
        Count: Integer;
    begin
        foreach Token in Findings do
            if (TextOf(Token.AsObject(), 'code') = FindingCode) and ((StepNo = -1) or (IntOf(Token.AsObject(), 'stepNo') = StepNo)) then
                Count += 1;
        exit(Count);
    end;

    local procedure TextOf(Source: JsonObject; PropertyName: Text): Text
    var
        Token: JsonToken;
    begin
        if Source.Get(PropertyName, Token) then
            exit(Token.AsValue().AsText());
    end;

    local procedure IntOf(Source: JsonObject; PropertyName: Text): Integer
    var
        Token: JsonToken;
    begin
        if Source.Get(PropertyName, Token) then
            exit(Token.AsValue().AsInteger());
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
