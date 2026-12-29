namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.Threading;

codeunit 96415 "Schedule Playbook Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit Assert;

    [Test]
    procedure CreateOrchestratorEntryCreatesEntry()
    var
        Playbook: Record "Playbook ori";
        Entry: Record "Scheduled Entry ori";
        RecurringTemplate: Record "Recurring Template ori";
        EntrySystemId: Guid;
        EntryPkId: Guid;
    begin
        // [SCENARIO] CreateOrchestratorEntry inserts an orchestrator entry for the playbook
        CreatePlaybook(Playbook, 'SCHED-01');
        CreateRecurringTemplate(RecurringTemplate, 'SCHED-TPL1');

        EntrySystemId := Playbook.CreateOrchestratorEntry(
            RecurringTemplate.Code,
            "Notif. Type ori"::None, '', '', false,
            "Retry Policy ori"::Always, EntryPkId);

        Assert.IsTrue(Entry.Get(EntryPkId), 'Orchestrator entry should exist by PK');
        Assert.AreEqual(EntrySystemId, Entry.SystemId, 'Return value should be SystemId');
        Assert.AreEqual(
            Codeunit::"Playbook JQ Dispatcher ori",
            Entry."Object ID to Run",
            'Should run the playbook dispatcher');
        Assert.IsFalse(Entry.Blocked, 'Entry should not be blocked');

        Cleanup(Playbook.Code);
    end;

    [Test]
    procedure CreateOrchestratorEntryStoresIdOnPlaybook()
    var
        Playbook: Record "Playbook ori";
        RecurringTemplate: Record "Recurring Template ori";
        EntrySystemId: Guid;
        EntryPkId: Guid;
    begin
        // [SCENARIO] The orchestrator entry primary-key ID is stored on the playbook record
        CreatePlaybook(Playbook, 'SCHED-02');
        CreateRecurringTemplate(RecurringTemplate, 'SCHED-TPL2');

        EntrySystemId := Playbook.CreateOrchestratorEntry(
            RecurringTemplate.Code,
            "Notif. Type ori"::None, '', '', false,
            "Retry Policy ori"::Always, EntryPkId);

        Playbook.Get(Playbook.Code);
        Assert.AreEqual(EntryPkId, Playbook."Orchestrator Entry ID", 'Playbook should store the entry PK');
        Assert.AreNotEqual(EntrySystemId, EntryPkId, 'SystemId and PK should differ');

        Cleanup(Playbook.Code);
    end;

    [Test]
    procedure ScheduledFlowFieldReflectsOrchestratorEntry()
    var
        Playbook: Record "Playbook ori";
        RecurringTemplate: Record "Recurring Template ori";
        EntryPkId: Guid;
    begin
        // [SCENARIO] Scheduled FlowField returns true when orchestrator entry exists
        CreatePlaybook(Playbook, 'SCHED-03');
        CreateRecurringTemplate(RecurringTemplate, 'SCHED-TPL3');

        Playbook.CalcFields(Scheduled);
        Assert.IsFalse(Playbook.Scheduled, 'Should not be scheduled before creating entry');

        Playbook.CreateOrchestratorEntry(
            RecurringTemplate.Code,
            "Notif. Type ori"::None, '', '', false,
            "Retry Policy ori"::Always, EntryPkId);

        Playbook.Get(Playbook.Code);
        Playbook.CalcFields(Scheduled);
        Assert.IsTrue(Playbook.Scheduled, 'Should be scheduled after creating entry');

        Cleanup(Playbook.Code);
    end;

    [Test]
    procedure CreateOrchestratorEntryCopiesRecurringTemplate()
    var
        Playbook: Record "Playbook ori";
        Entry: Record "Scheduled Entry ori";
        RecurringTemplate: Record "Recurring Template ori";
        EntrySystemId: Guid;
        EntryPkId: Guid;
    begin
        // [SCENARIO] Schedule fields are copied from the recurring template
        CreatePlaybook(Playbook, 'SCHED-04');
        CreateRecurringTemplate(RecurringTemplate, 'SCHED-TPL4');

        EntrySystemId := Playbook.CreateOrchestratorEntry(
            RecurringTemplate.Code,
            "Notif. Type ori"::None, '', '', false,
            "Retry Policy ori"::Always, EntryPkId);

        Entry.Get(EntryPkId);
        Assert.AreEqual(EntrySystemId, Entry.SystemId, 'Return value should be SystemId');
        Assert.IsTrue(Entry."Run on Mondays", 'Run on Mondays should be copied from template');
        Assert.AreEqual(60, Entry."No. of Minutes between Runs", 'Minutes between runs should be copied');
        Assert.AreEqual(RecurringTemplate.Code, Entry."Recurring Template Code", 'Template code should match');

        Cleanup(Playbook.Code);
    end;

    [Test]
    procedure CreateOrchestratorEntrySetsNotification()
    var
        Playbook: Record "Playbook ori";
        Entry: Record "Scheduled Entry ori";
        RecurringTemplate: Record "Recurring Template ori";
        EntryPkId: Guid;
    begin
        // [SCENARIO] Notification type and recipient are set on the entry
        CreatePlaybook(Playbook, 'SCHED-05');
        CreateRecurringTemplate(RecurringTemplate, 'SCHED-TPL5');

        Playbook.CreateOrchestratorEntry(
            RecurringTemplate.Code,
            "Notif. Type ori"::EMail, 'test@example.com', '', false,
            "Retry Policy ori"::Always, EntryPkId);

        Entry.Get(EntryPkId);
        Assert.AreEqual("Notif. Type ori"::EMail, Entry."Notification Type", 'Notification type mismatch');
        Assert.AreEqual('test@example.com', Entry."Notification Recipient", 'Recipient mismatch');

        Cleanup(Playbook.Code);
    end;

    [Test]
    procedure CreateOrchestratorEntrySetsRetryPolicy()
    var
        Playbook: Record "Playbook ori";
        Entry: Record "Scheduled Entry ori";
        RecurringTemplate: Record "Recurring Template ori";
        EntryPkId: Guid;
    begin
        // [SCENARIO] Retry policy is forwarded to the entry
        CreatePlaybook(Playbook, 'SCHED-06');
        CreateRecurringTemplate(RecurringTemplate, 'SCHED-TPL6');

        Playbook.CreateOrchestratorEntry(
            RecurringTemplate.Code,
            "Notif. Type ori"::None, '', '', false,
            "Retry Policy ori"::Never, EntryPkId);

        Entry.Get(EntryPkId);
        Assert.AreEqual("Retry Policy ori"::Never, Entry."Retry Policy", 'Retry policy mismatch');

        Cleanup(Playbook.Code);
    end;

    [Test]
    procedure CreateOrchestratorEntrySetsEmitTelemetry()
    var
        Playbook: Record "Playbook ori";
        Entry: Record "Scheduled Entry ori";
        RecurringTemplate: Record "Recurring Template ori";
        EntryPkId: Guid;
    begin
        // [SCENARIO] Emit Telemetry flag is forwarded to the entry
        CreatePlaybook(Playbook, 'SCHED-07');
        CreateRecurringTemplate(RecurringTemplate, 'SCHED-TPL7');

        Playbook.CreateOrchestratorEntry(
            RecurringTemplate.Code,
            "Notif. Type ori"::None, '', '', true,
            "Retry Policy ori"::Always, EntryPkId);

        Entry.Get(EntryPkId);
        Assert.IsTrue(Entry."Emit Telemetry", 'Emit Telemetry should be true');

        Cleanup(Playbook.Code);
    end;

    [Test]
    procedure CreateOrchestratorEntrySetsJobQueueCategory()
    var
        Playbook: Record "Playbook ori";
        Entry: Record "Scheduled Entry ori";
        RecurringTemplate: Record "Recurring Template ori";
        EntryPkId: Guid;
    begin
        // [SCENARIO] Job Queue Category Code is forwarded to the entry
        CreatePlaybook(Playbook, 'SCHED-08');
        CreateRecurringTemplate(RecurringTemplate, 'SCHED-TPL8');

        Playbook.CreateOrchestratorEntry(
            RecurringTemplate.Code,
            "Notif. Type ori"::None, '', 'NRN-ORCH', false,
            "Retry Policy ori"::Always, EntryPkId);

        Entry.Get(EntryPkId);
        Assert.AreEqual('NRN-ORCH', Format(Entry."Job Queue Category Code"), 'Category mismatch');

        Cleanup(Playbook.Code);
    end;

    [Test]
    procedure CreateOrchestratorEntryBlocksDoubleSchedule()
    var
        Playbook: Record "Playbook ori";
        RecurringTemplate: Record "Recurring Template ori";
        EntryPkId: Guid;
    begin
        // [SCENARIO] Scheduling a playbook that is already scheduled errors
        CreatePlaybook(Playbook, 'SCHED-09');
        CreateRecurringTemplate(RecurringTemplate, 'SCHED-TPL9');

        Playbook.CreateOrchestratorEntry(
            RecurringTemplate.Code,
            "Notif. Type ori"::None, '', '', false,
            "Retry Policy ori"::Always, EntryPkId);

        Playbook.Get(Playbook.Code);
        asserterror Playbook.CreateOrchestratorEntry(
            RecurringTemplate.Code,
            "Notif. Type ori"::None, '', '', false,
            "Retry Policy ori"::Always, EntryPkId);
        Assert.ExpectedErrorCode('Dialog');

        Cleanup(Playbook.Code);
    end;

    [Test]
    procedure CreateOrchestratorEntrySetsRecordIdAndSystemId()
    var
        Playbook: Record "Playbook ori";
        PlaybookFromEntry: Record "Playbook ori";
        Entry: Record "Scheduled Entry ori";
        RecurringTemplate: Record "Recurring Template ori";
        TempArgument: Record "Message Argument ori" temporary;
        TempArgumentByPk: Record "Message Argument ori" temporary;
        TempArgumentUnknown: Record "Message Argument ori" temporary;
        Handler: Codeunit "SE Msg Handler ori";
        RecRef: RecordRef;
        ResponseJson: JsonObject;
        Token: JsonToken;
        EntrySystemId: Guid;
        EntryPkId: Guid;
        UnknownId: Guid;
    begin
        // [SCENARIO] Record ID / SystemId are set; both IDs round-trip through Entry.Run; unknown GUID errors
        CreatePlaybook(Playbook, 'SCHED-10');
        CreateRecurringTemplate(RecurringTemplate, 'SCHED-TP10');

        EntrySystemId := Playbook.CreateOrchestratorEntry(
            RecurringTemplate.Code,
            "Notif. Type ori"::None, '', '', false,
            "Retry Policy ori"::Always, EntryPkId);

        Entry.Get(EntryPkId);
        Assert.AreEqual(EntrySystemId, Entry.SystemId, 'Return value should be SystemId');
        Assert.AreEqual(EntryPkId, Entry.ID, 'Out-param should be primary key');
        Assert.AreNotEqual(EntrySystemId, EntryPkId, 'SystemId and PK must both be present and distinct');

        RecRef.Get(Entry."Record ID to Process");
        RecRef.SetTable(PlaybookFromEntry);
        Assert.AreEqual(Playbook.Code, PlaybookFromEntry.Code, 'Record ID should resolve to the playbook');
        Assert.AreEqual(Playbook.SystemId, Entry."Related Record System Id", 'System ID should match');

        // TC001: Entry.Run with SystemId (orchestratorEntryId) succeeds
        CreateArgument(TempArgument, '{"id": "' + Format(EntrySystemId, 0, 4) + '"}');
        Handler.ExecuteRun(TempArgument);
        ResponseJson := TempArgument.GetResponseJson();
        ResponseJson.Get('status', Token);
        Assert.AreEqual('Success', Token.AsValue().AsText(), 'Entry.Run with SystemId should succeed');
        ResponseJson.Get('id', Token);
        Assert.AreEqual(Format(EntrySystemId, 0, 4), Token.AsValue().AsText(), 'Response id should be SystemId');

        // TC002: Entry.Run with PK (orchestratorEntryPkId) succeeds via FindEntry fallback
        CreateArgument(TempArgumentByPk, '{"id": "' + Format(EntryPkId, 0, 4) + '"}');
        Handler.ExecuteRun(TempArgumentByPk);
        ResponseJson := TempArgumentByPk.GetResponseJson();
        ResponseJson.Get('status', Token);
        Assert.AreEqual('Success', Token.AsValue().AsText(), 'Entry.Run with PK should succeed via fallback');
        ResponseJson.Get('id', Token);
        Assert.AreEqual(Format(EntrySystemId, 0, 4), Token.AsValue().AsText(), 'Response id should still be SystemId');

        // TC003: unknown GUID still errors
        UnknownId := CreateGuid();
        CreateArgument(TempArgumentUnknown, '{"id": "' + Format(UnknownId, 0, 4) + '"}');
        asserterror Handler.ExecuteRun(TempArgumentUnknown);
        Assert.AreEqual(1, TempArgumentUnknown.GetCollectedErrorsJson().Count(), 'One unknown-ID error');
        TempArgumentUnknown.GetCollectedErrorsJson().Get(0, Token);
        ResponseJson := Token.AsObject();
        ResponseJson.Get('code', Token);
        Assert.AreEqual('RecordNotFound', Token.AsValue().AsText(), 'Unknown ID error code');
        ResponseJson.Get('parameter', Token);
        Assert.AreEqual('id', Token.AsValue().AsText(), 'Unknown ID parameter');
        ResponseJson.Get('received', Token);
        Assert.AreEqual(Format(UnknownId, 0, 4), Token.AsValue().AsText(), 'Unknown ID received');
        ResponseJson.Get('nextStep', Token);
        Assert.AreNotEqual('', Token.AsValue().AsText(), 'Unknown ID recovery instruction');

        Cleanup(Playbook.Code);
    end;

    [Test]
    procedure CreateOrchestratorEntryAllowsRescheduleAfterOrphan()
    var
        Playbook: Record "Playbook ori";
        Entry: Record "Scheduled Entry ori";
        RecurringTemplate: Record "Recurring Template ori";
        FirstEntrySystemId: Guid;
        FirstEntryPkId: Guid;
        SecondEntrySystemId: Guid;
        SecondEntryPkId: Guid;
    begin
        // [SCENARIO] If the orchestrator entry was deleted externally, scheduling again succeeds
        CreatePlaybook(Playbook, 'SCHED-11');
        CreateRecurringTemplate(RecurringTemplate, 'SCHED-TP11');

        FirstEntrySystemId := Playbook.CreateOrchestratorEntry(
            RecurringTemplate.Code,
            "Notif. Type ori"::None, '', '', false,
            "Retry Policy ori"::Always, FirstEntryPkId);

        // Simulate external deletion of the orchestrator entry
        Entry.Get(FirstEntryPkId);
        Entry.Delete(true);

        // Should succeed because the entry no longer exists
        Playbook.Get(Playbook.Code);
        SecondEntrySystemId := Playbook.CreateOrchestratorEntry(
            RecurringTemplate.Code,
            "Notif. Type ori"::None, '', '', false,
            "Retry Policy ori"::Always, SecondEntryPkId);

        Assert.AreNotEqual(FirstEntryPkId, SecondEntryPkId, 'Should create a new entry PK');
        Assert.AreNotEqual(FirstEntrySystemId, SecondEntrySystemId, 'Should create a new SystemId');
        Assert.IsTrue(Entry.Get(SecondEntryPkId), 'New entry should exist');

        Cleanup(Playbook.Code);
    end;

    [Test]
    procedure ScheduleResponseEmitsSystemIdAndPkId()
    var
        Playbook: Record "Playbook ori";
        Entry: Record "Scheduled Entry ori";
        RecurringTemplate: Record "Recurring Template ori";
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Playbook Msg Handler ori";
        ResponseJson: JsonObject;
        Token: JsonToken;
        ResponseSystemId: Guid;
        ResponsePkId: Guid;
    begin
        // [SCENARIO] Playbook.Schedule returns orchestratorEntryId=SystemId and orchestratorEntryPkId=PK
        CreatePlaybook(Playbook, 'SCHED-12');
        CreateRecurringTemplate(RecurringTemplate, 'SCHED-TP12');

        CreateArgument(
            TempArgument,
            '{"playbookCode": "' + Playbook.Code + '", "recurringTemplateCode": "' + RecurringTemplate.Code + '"}');
        Handler.ExecuteSchedule(TempArgument);

        ResponseJson := TempArgument.GetResponseJson();
        ResponseJson.Get('status', Token);
        Assert.AreEqual('Success', Token.AsValue().AsText(), 'Schedule should succeed');
        Assert.IsTrue(ResponseJson.Contains('orchestratorEntryId'), 'Missing orchestratorEntryId');
        Assert.IsTrue(ResponseJson.Contains('orchestratorEntryPkId'), 'Missing orchestratorEntryPkId');

        ResponseJson.Get('orchestratorEntryId', Token);
        Evaluate(ResponseSystemId, Token.AsValue().AsText());
        ResponseJson.Get('orchestratorEntryPkId', Token);
        Evaluate(ResponsePkId, Token.AsValue().AsText());

        Entry.Get(ResponsePkId);
        Assert.AreEqual(Entry.SystemId, ResponseSystemId, 'orchestratorEntryId must be SystemId');
        Assert.AreEqual(Entry.ID, ResponsePkId, 'orchestratorEntryPkId must be PK');
        Assert.AreNotEqual(ResponseSystemId, ResponsePkId, 'Both IDs must be consistent and distinct');

        Cleanup(Playbook.Code);
    end;

    [Test]
    procedure ScheduleRefusesTemplateWithoutSchedule1033()
    begin
        // [SCENARIO] #322 AC02: Playbook.Schedule refuses a template without a schedule (en-US)
        VerifyScheduleRefusesTemplateWithoutSchedule(1033, 'Recurring template SCHED-NOSCH has no schedule.', 'Set at least one weekday or a next run date formula on the template');
    end;

    [Test]
    procedure ScheduleRefusesTemplateWithoutSchedule1039()
    begin
        // [SCENARIO] #322 AC02: Playbook.Schedule refuses a template without a schedule (is-IS)
        VerifyScheduleRefusesTemplateWithoutSchedule(1039, 'Endurtekningarsniðmát SCHED-NOSCH hefur enga tímaáætlun.', 'Stilltu að minnsta kosti einn vikudag eða formúlu næsta keyrsludags á sniðmátinu');
    end;

    [Test]
    procedure CreateOrchestratorEntryRefusesTemplateWithoutSchedule()
    var
        Playbook: Record "Playbook ori";
        Entry: Record "Scheduled Entry ori";
        EntryPkId: Guid;
        PreviousLanguage: Integer;
    begin
        // [SCENARIO] #322 AC02: scheduling a playbook from the UI path refuses a template without a schedule, names it and the next step
        // The expected text is en-US: run in 1033 whatever the runner session language is
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        CreatePlaybook(Playbook, 'SCHED-NOS2');
        CreateTemplateWithoutSchedule('SCHED-NOSCH');

        asserterror Playbook.CreateOrchestratorEntry(
            'SCHED-NOSCH',
            "Notif. Type ori"::None, '', '', false,
            "Retry Policy ori"::Always, EntryPkId);

        Assert.ExpectedError('Recurring template SCHED-NOSCH has no schedule');
        Assert.IsTrue(GetLastErrorText().Contains('select at least one weekday or enter a next run date formula'), 'The error names the next step: ' + GetLastErrorText());
        // asserterror rolled the write transaction back: no Scheduled Entry ori uses the template
        Entry.SetRange("Recurring Template Code", 'SCHED-NOSCH');
        Assert.IsTrue(Entry.IsEmpty(), 'No Scheduled Entry ori was created');

        Cleanup(Playbook.Code);
        GlobalLanguage(PreviousLanguage);
    end;

    [Test]
    procedure ScheduleAcceptsTemplateWithDateFormulaOnly()
    var
        Playbook: Record "Playbook ori";
        RecurringTemplate: Record "Recurring Template ori";
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Playbook Msg Handler ori";
        ResponseJson: JsonObject;
        Token: JsonToken;
    begin
        // [SCENARIO] #322 AC02 edge: a next run date formula alone is a schedule, so the template is accepted
        CreatePlaybook(Playbook, 'SCHED-NOS3');
        CreateTemplateWithoutSchedule('SCHED-FORM');
        RecurringTemplate.Get('SCHED-FORM');
        Evaluate(RecurringTemplate."Next Run Date Formula", '<1M>');
        RecurringTemplate.Modify(true);

        CreateArgument(TempArgument, '{"playbookCode": "' + Playbook.Code + '", "recurringTemplateCode": "SCHED-FORM"}');
        Handler.ExecuteSchedule(TempArgument);

        ResponseJson := TempArgument.GetResponseJson();
        ResponseJson.Get('status', Token);
        Assert.AreEqual('Success', Token.AsValue().AsText(), 'A template with only a date formula schedules');

        Cleanup(Playbook.Code);
    end;

    [Test]
    procedure AC527_ScheduleRefusesAnAlreadyScheduledPlaybook1033()
    begin
        // [SCENARIO #527] Playbook.Schedule refuses a playbook that has a schedule with a code, a parameter and a next step (en-US)
        VerifyScheduleRefusesAlreadyScheduled(1033,
            'Playbook SCHED-527 is already scheduled. Remove the existing orchestrator entry first.',
            'a playbook without a schedule',
            'Open the playbook on the Playbook Card and choose Orchestrator Entry (SystemId %1). To replace the schedule, set Blocked on that card, then delete the entry and send the call again. To keep the schedule, do nothing.');
    end;

    [Test]
    procedure AC527_ScheduleRefusesAnAlreadyScheduledPlaybook1039()
    begin
        // [SCENARIO #527] Playbook.Schedule refuses a playbook that has a schedule with a code, a parameter and a next step (is-IS)
        VerifyScheduleRefusesAlreadyScheduled(1039,
            'Keðja SCHED-527 er þegar tímasett. Fjarlægðu núverandi vinnsluraðarstjórafærslu fyrst.',
            'keðja án tímaáætlunar',
            'Opnaðu spjald keðjunnar og veldu Vinnsluraðarstjórafærsla (SystemId %1). Til að skipta um tímaáætlun skaltu haka við Lokað á spjaldi færslunnar, eyða síðan færslunni og senda kallið aftur. Ekkert þarf að gera til að halda tímaáætluninni.');
    end;

    [Test]
    procedure AC527_ScheduleAcceptsAPlaybookWhoseEntryWasDeleted()
    var
        Playbook: Record "Playbook ori";
        Entry: Record "Scheduled Entry ori";
        RecurringTemplate: Record "Recurring Template ori";
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Playbook Msg Handler ori";
        DeletedEntryId: Guid;
    begin
        // [SCENARIO #527] An ID that points to a deleted entry does not block a new schedule
        // [GIVEN] A playbook whose orchestrator entry was deleted; the playbook still has its ID
        CreatePlaybook(Playbook, 'SCHED-527');
        CreateRecurringTemplate(RecurringTemplate, 'SCHED-TP527');
        Playbook.CreateOrchestratorEntry(RecurringTemplate.Code, "Notif. Type ori"::None, '', '', false, "Retry Policy ori"::Always, DeletedEntryId);
        Entry.Get(DeletedEntryId);
        Entry.Delete(true);
        // [WHEN] The playbook is scheduled again
        CreateArgument(TempArgument, '{"playbookCode": "SCHED-527", "recurringTemplateCode": "SCHED-TP527"}');
        Handler.ExecuteSchedule(TempArgument);
        // [THEN] It has a new entry
        Playbook.Get('SCHED-527');
        Assert.AreNotEqual(DeletedEntryId, Playbook."Orchestrator Entry ID", 'A new entry');
        Assert.IsTrue(Entry.Get(Playbook."Orchestrator Entry ID"), 'The new entry exists');

        Cleanup(Playbook.Code);
    end;

    [Test]
    procedure AC527_TemplateIsCheckedBeforeTheExistingSchedule()
    var
        Playbook: Record "Playbook ori";
        RecurringTemplate: Record "Recurring Template ori";
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Playbook Msg Handler ori";
        Token: JsonToken;
        EntryId: Guid;
    begin
        // [SCENARIO #527] The order of the refusals is unchanged: an unknown template comes before the existing schedule
        CreatePlaybook(Playbook, 'SCHED-527');
        CreateRecurringTemplate(RecurringTemplate, 'SCHED-TP527');
        Playbook.CreateOrchestratorEntry(RecurringTemplate.Code, "Notif. Type ori"::None, '', '', false, "Retry Policy ori"::Always, EntryId);
        Commit();

        CreateArgument(TempArgument, '{"playbookCode": "SCHED-527", "recurringTemplateCode": "SCHED-NONE"}');
        asserterror Handler.ExecuteSchedule(TempArgument);

        TempArgument.GetCollectedErrorsJson().Get(0, Token);
        Assert.AreEqual('RecordNotFound', Token.AsObject().GetText('code'), 'code');
        Assert.AreEqual('recurringTemplateCode', Token.AsObject().GetText('parameter'), 'parameter');

        Cleanup('SCHED-527');
    end;

    local procedure VerifyScheduleRefusesAlreadyScheduled(LanguageId: Integer; ExpectedMessage: Text; ExpectedExpected: Text; ExpectedNextStep: Text)
    var
        Playbook: Record "Playbook ori";
        Entry: Record "Scheduled Entry ori";
        RecurringTemplate: Record "Recurring Template ori";
        OtherTemplate: Record "Recurring Template ori";
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Playbook Msg Handler ori";
        ErrorJson: JsonObject;
        Token: JsonToken;
        EntryId: Guid;
        EntriesBefore: Integer;
        PreviousLanguage: Integer;
    begin
        // [GIVEN] A scheduled playbook, and another template
        CreatePlaybook(Playbook, 'SCHED-527');
        CreateRecurringTemplate(RecurringTemplate, 'SCHED-TP527');
        CreateRecurringTemplate(OtherTemplate, 'SCHED-TP527B');
        Playbook.CreateOrchestratorEntry(RecurringTemplate.Code, "Notif. Type ori"::None, '', '', false, "Retry Policy ori"::Always, EntryId);
        EntriesBefore := Entry.Count();
        Commit();

        // [WHEN] It is scheduled again with the other template
        CreateArgument(TempArgument, '{"playbookCode": "sched-527", "recurringTemplateCode": "SCHED-TP527B"}');
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        asserterror Handler.ExecuteSchedule(TempArgument);
        GlobalLanguage(PreviousLanguage);

        // [THEN] One coded error names the parameter, the playbook, what is expected and the entry to open
        Assert.AreEqual(1, TempArgument.GetCollectedErrorsJson().Count(), 'One error');
        TempArgument.GetCollectedErrorsJson().Get(0, Token);
        ErrorJson := Token.AsObject();
        Entry.Get(EntryId);
        Assert.AreEqual('PreconditionFailed', ErrorJson.GetText('code'), 'code');
        Assert.AreEqual('playbookCode', ErrorJson.GetText('parameter'), 'parameter');
        Assert.AreEqual('SCHED-527', ErrorJson.GetText('received'), 'received');
        Assert.AreEqual(ExpectedMessage, ErrorJson.GetText('error'), 'error');
        Assert.AreEqual(ExpectedExpected, ErrorJson.GetText('expected'), 'expected');
        Assert.AreEqual(StrSubstNo(ExpectedNextStep, Format(Entry.SystemId, 0, 4)), ErrorJson.GetText('nextStep'), 'nextStep');
        // [THEN] The schedule and the playbook are as before
        Assert.AreEqual(EntriesBefore, Entry.Count(), 'No new entry');
        Assert.AreEqual('SCHED-TP527', Entry."Recurring Template Code", 'The template of the entry');
        Playbook.Get('SCHED-527');
        Assert.AreEqual(EntryId, Playbook."Orchestrator Entry ID", 'The entry of the playbook');

        Cleanup('SCHED-527');
    end;

    local procedure VerifyScheduleRefusesTemplateWithoutSchedule(LanguageId: Integer; ExpectedMessage: Text; ExpectedNextStepStart: Text)
    var
        Playbook: Record "Playbook ori";
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Playbook Msg Handler ori";
        ErrorJson: JsonObject;
        Token: JsonToken;
        LastErrorText: Text;
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        CreatePlaybook(Playbook, 'SCHED-NOS1');
        CreateTemplateWithoutSchedule('SCHED-NOSCH');
        CreateArgument(TempArgument, '{"playbookCode": "' + Playbook.Code + '", "recurringTemplateCode": "SCHED-NOSCH"}');

        GlobalLanguage(LanguageId);
        asserterror Handler.ExecuteSchedule(TempArgument);
        LastErrorText := GetLastErrorText();
        GlobalLanguage(PreviousLanguage);

        Assert.AreEqual(1, TempArgument.GetCollectedErrorsJson().Count(), 'One no-schedule error');
        TempArgument.GetCollectedErrorsJson().Get(0, Token);
        ErrorJson := Token.AsObject();
        ErrorJson.Get('code', Token);
        Assert.AreEqual('PreconditionFailed', Token.AsValue().AsText(), 'No-schedule error code');
        ErrorJson.Get('parameter', Token);
        Assert.AreEqual('recurringTemplateCode', Token.AsValue().AsText(), 'No-schedule parameter');
        Assert.IsTrue(LastErrorText.Contains(ExpectedMessage), 'No-schedule message expected: ' + ExpectedMessage + ' got: ' + LastErrorText);
        ErrorJson.Get('nextStep', Token);
        Assert.IsTrue(Token.AsValue().AsText().StartsWith(ExpectedNextStepStart), 'Next step expected: ' + ExpectedNextStepStart + ' got: ' + Token.AsValue().AsText());

        Cleanup(Playbook.Code);
    end;

    local procedure CreateTemplateWithoutSchedule(TemplateCode: Code[20])
    var
        RecurringTemplate: Record "Recurring Template ori";
    begin
        if RecurringTemplate.Get(TemplateCode) then
            RecurringTemplate.Delete(true);
        RecurringTemplate.Init();
        RecurringTemplate.Code := TemplateCode;
        RecurringTemplate.Description := 'Template without schedule';
        RecurringTemplate.Insert(true);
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

    local procedure CreatePlaybook(var Playbook: Record "Playbook ori"; PlaybookCode: Code[20])
    begin
        if Playbook.Get(PlaybookCode) then begin
            Playbook.Description := 'Schedule test playbook';
            Playbook.Modify(true);
            exit;
        end;
        Playbook.Init();
        Playbook.Code := PlaybookCode;
        Playbook.Description := 'Schedule test playbook';
        Playbook.Insert(true);
    end;

    local procedure CreateRecurringTemplate(var RecurringTemplate: Record "Recurring Template ori"; TemplateCode: Code[20])
    begin
        if RecurringTemplate.Get(TemplateCode) then
            exit;
        RecurringTemplate.Init();
        RecurringTemplate.Code := TemplateCode;
        RecurringTemplate.Description := 'Test template';
        RecurringTemplate."Run on Mondays" := true;
        RecurringTemplate."No. of Minutes between Runs" := 60;
        RecurringTemplate.Insert(true);
    end;

    local procedure Cleanup(PlaybookCode: Code[20])
    var
        Playbook: Record "Playbook ori";
        Entry: Record "Scheduled Entry ori";
    begin
        if Playbook.Get(PlaybookCode) then begin
            if not IsNullGuid(Playbook."Orchestrator Entry ID") then
                if Entry.Get(Playbook."Orchestrator Entry ID") then
                    Entry.Delete(true);
            Playbook.Delete(true);
        end;
        CleanupTemplates();
    end;

    local procedure CleanupTemplates()
    var
        RecurringTemplate: Record "Recurring Template ori";
    begin
        RecurringTemplate.SetFilter(Code, 'SCHED-*');
        RecurringTemplate.DeleteAll(true);
    end;

    [Test]
    procedure M19_PlaybookSchedule_Refused()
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
        Refusal.AssertRefused("Message Type ori"::"Orchestrator.Playbook.Schedule", '{"playbookCode":"ORCH529","recurringTemplateCode":"ORCH529-NONE"}', Database::"Playbook ori", false, 'Orch T Playbook ori', '{"playbookCode":"ORCH529-NONE","recurringTemplateCode":"ORCH529-NONE"}', 'No playbook has the code ORCH529-NONE');
        Playbook.Get('ORCH529');
        Playbook.Delete(true);
    end;
}
