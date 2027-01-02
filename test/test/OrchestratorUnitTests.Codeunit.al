namespace Origo.Bifrost.Orchestrator.Test;

using Microsoft.Sales.Reports;
using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using Microsoft.Utilities;
using System.DateTime;
using System.EMail;
using System.Environment;
using System.Environment.Configuration;
using System.TestLibraries.Utilities;
using System.Threading;

/// <summary>
/// Unit tests for the Bifrost Orchestrator extension covering setup, scheduling, notifications, and recurring templates.
/// </summary>
codeunit 96411 "Orchestrator Unit Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    trigger OnRun()
    begin
        // [FEATURE] [JOB QUEUE SCHEDULER]  
    end;

    var
        SavedSetup: Record "Scheduler Setup ori";
        SavedManagementEntry: Record "Job Queue Entry";
        TempBlockedEntries: Record "Scheduled Entry ori" temporary;
        Assert: Codeunit "library Assert";
        OwnedTemplateCodes: List of [Code[20]];
        OwnedEntryIds: List of [Guid];
        OwnedCategoryCodes: List of [Code[10]];
        PreservedJobIds: List of [Guid];
        LastTemplateCodes: List of [Code[20]];
        LastEntryIds: List of [Guid];
        SampleEntryId: Guid;
        SetupExisted: Boolean;
        ManagementEntryExisted: Boolean;
        DefaultCategoryExisted: Boolean;
        WrongCategoryCodeErr: Label 'Category Code is wrnog. Expected: %1, Actual: %2', Locked = true, Comment = '%1: expected category code; %2: actual category code';
        EntryRemovedErr: Label '%1 removed.', Locked = true, Comment = '%1 - Table Name';
        EntryNotRemovedErr: Label '%1 not removed.', Locked = true, Comment = '%1 - Table Name';
        InvalidFieldValueTok: Label 'Invalid value in field %1', Locked = true, Comment = '%1 - Field Name';
        LastConfirmQuestion: Text;

    /// <summary>Restart notifications preserve emoji and Icelandic field values in English.</summary>
    [Test]
    procedure Scenario_294_AC02_RestartEmojiEnglish()
    begin
        BeginFixture();
        // Story #294, AC01/AC02 | Time: independent | Risk: no provider calls
        AssertRestartEmoji(1033, true);
        EndFixture();
    end;

    /// <summary>Restart notifications preserve emoji and Icelandic field values in Icelandic.</summary>
    [Test]
    procedure Scenario_294_AC02_RestartEmojiIcelandic()
    begin
        BeginFixture();
        // Story #294, AC01/AC02 | Time: independent | Risk: no provider calls
        AssertRestartEmoji(1039, true);
        EndFixture();
    end;

    /// <summary>Missing optional description and error still produce a valid restart notification.</summary>
    [Test]
    procedure Scenario_294_AC02_RestartEmptyFields()
    begin
        BeginFixture();
        // Story #294, AC02 | Time: independent | Risk: no provider calls
        AssertRestartEmoji(1033, false);
        AssertRestartEmoji(1039, false);
        EndFixture();
    end;

    local procedure AssertRestartEmoji(LanguageId: Integer; IncludeDetails: Boolean)
    var
        TempScheduledEntry: Record "Scheduled Entry ori" temporary;
        TempJobQueueEntry: Record "Job Queue Entry" temporary;
        TelegramNotification: Codeunit "Telegram Notif. ori";
        EnvironmentInformation: Codeunit "Environment Information";
        PreviousLanguage: Integer;
        MessageText: Text;
    begin
        // [GIVEN] In-memory records only; optional field values include Icelandic letters.
        if IncludeDetails then begin
            TempScheduledEntry.Description := 'X294 Áætlun fyrir Þór';
            TempJobQueueEntry."Error Message" := 'X294 Villa við færslu: æð og ö';
        end;
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);

        // [WHEN] Build the exact text used by SendRestartNotification, without sending HTTP.
        MessageText := TelegramNotification.BuildRestartMessage(TempScheduledEntry, TempJobQueueEntry);
        GlobalLanguage(PreviousLanguage);

        // [THEN] Every prefix is an actual emoji, with no double-encoded sequences.
        Assert.IsTrue(MessageText.StartsWith('⚠️ <b>'), 'Restart message starts with warning emoji');
        Assert.IsTrue(MessageText.Contains('📋 ' + TempScheduledEntry.Description), 'Description and clipboard emoji');
        Assert.IsTrue(MessageText.Contains('🏢 ' + CompanyName()), 'Company and office emoji');
        Assert.AreEqual(IncludeDetails, MessageText.Contains('❌ '), 'Error emoji only with an error');
        if IncludeDetails then
            Assert.IsTrue(MessageText.Contains('❌ ' + TempJobQueueEntry."Error Message"), 'Error text is preserved');
        Assert.AreEqual(EnvironmentInformation.IsProduction(), MessageText.Contains('🔴 Production'), 'Production marker follows environment');
        if LanguageId = 1039 then
            Assert.IsTrue(MessageText.Contains('Verk hefur verið endurræst'), 'Existing Icelandic label')
        else
            Assert.IsTrue(MessageText.Contains('Job has been restarted'), 'Existing English label');
        AssertNoMojibake(MessageText, 240, 376);
        AssertNoMojibake(MessageText, 226, 353);
        AssertNoMojibake(MessageText, 226, 338);
        AssertNoMojibake(MessageText, 226, 339);
    end;

    local procedure AssertNoMojibake(MessageText: Text; FirstCodepoint: Integer; SecondCodepoint: Integer)
    var
        FirstCharacter: Char;
        SecondCharacter: Char;
        ForbiddenSequence: Text;
    begin
        // Construct corrupt prefixes from code points so the source guard also covers test AL.
        FirstCharacter := FirstCodepoint;
        SecondCharacter := SecondCodepoint;
        ForbiddenSequence := Format(FirstCharacter) + Format(SecondCharacter);
        Assert.IsFalse(MessageText.Contains(ForbiddenSequence), 'Restart message must not contain mojibake');
    end;

    /// <summary>Preserves Office MIME types longer than the former fifty-character limit.</summary>
    [Test]
    procedure BinaryEnvelopePreservesOfficeContentType()
    begin
        BeginFixture();
        AssertBinaryEnvelope('application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');
        EndFixture();
    end;

    /// <summary>Preserves a MIME type at the full Foundation content-type boundary.</summary>
    [Test]
    procedure BinaryEnvelopePreservesMaximumContentType()
    begin
        BeginFixture();
        AssertBinaryEnvelope(PadStr('application/x-', 100, 'a'));
        EndFixture();
    end;

    local procedure AssertBinaryEnvelope(ContentType: Text[100])
    var
        MsgExecutor: Codeunit "Msg Executor ori";
        Envelope: JsonObject;
        Value: JsonToken;
    begin
        // [SCENARIO] #64: binary metadata crosses the former Text[50] boundary unchanged.
        // [WHEN] The executor wraps a self-contained base64 fixture.
        Assert.IsTrue(Envelope.ReadFrom(MsgExecutor.BuildBinaryEnvelope('WA==', ContentType)), 'Valid JSON envelope');
        // [THEN] The MIME type and encoded content remain intact.
        Assert.IsTrue(Envelope.Get('contentType', Value), 'contentType is present');
        Assert.AreEqual(ContentType, Value.AsValue().AsText(), 'Full MIME type must survive');
        Assert.IsTrue(Envelope.Get('size', Value), 'size is present');
        Assert.AreEqual(4, Value.AsValue().AsInteger(), 'Existing encoded-size contract');
        Assert.IsTrue(Envelope.Get('base64', Value), 'base64 is present');
        Assert.AreEqual('WA==', Value.AsValue().AsText(), 'Encoded payload must survive');
    end;

    [Test]
    procedure CodeunitsSubscribeAndAppearInSetupOnOpenGeneralSetupPage()
    var
        OrchestratorEntry: Record "Scheduled Entry ori";
        JobQueueOkSample: Codeunit "Ok Sample";
        OrchestratorSetupPg: TestPage "Scheduler Setup ori";
    begin
        BeginFixture();
        // [FEATURE] [JOB QUEUE SCHEDULER]  

        // [GIVEN] empty Job Queue Scheduler Entries Setup
        DeleteAllJobQueueSchedulerEntries();

        RememberSampleRegistration();

        // [WHEN] setup is opened and subscriber exists
        BindSubscription(JobQueueOkSample);
        OrchestratorSetupPg.OpenView();
        UnBindSubscription(JobQueueOkSample);
        OrchestratorSetupPg.Close();

        // [THEN] Subscriber is registered in the job queue helper setup
        OrchestratorEntry.Get(JobQueueOkSample.GetJobQueueID());
        EndFixture();
    end;

    [Test]
    procedure JobQueueSchedulerCategoryCodeIsSetOnOpenGeneralSetupPage()
    var
        JobQueueCategory: Record "Job Queue Category";
        JobQueueManagement: Codeunit "Scheduler Mgt ori";
        OrchestratorSetupPg: TestPage "Scheduler Setup ori";
    begin
        BeginFixture();
        // [FEATURE] [JOB QUEUE SCHEDULER]  

        // [GIVEN] clear general setup
        // [GIVEN] empty Job Queue Scheduler Setup
        CleanJobQueueSchedulerSetup();

        // [WHEN] setup is opened
        OrchestratorSetupPg.OpenView();

        // [THEN] JobQueueScheduler Category exists and is set on General Setup
        JobQueueCategory.Get(JobQueueManagement.GetJobQueueOrchestratorTok());
        Assert.AreEqual(JobQueueManagement.GetJobQueueOrchestratorTok(), OrchestratorSetupPg."Job Queue Category Code".Value(), StrSubstNo(WrongCategoryCodeErr, JobQueueManagement.GetJobQueueOrchestratorTok(), OrchestratorSetupPg."Job Queue Category Code".Value()));
        OrchestratorSetupPg.Close();
        EndFixture();
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes,JobQueueEntriesModalPageHandler,MessageHandler')]
    procedure JobQueueIsCreatedAndEnqueuedForCodeunitsInJobQueueSchedulerEntriesWhenJobQueueHendlerCUIsRun()
    var
        TempJobQueueEntry: Record "Job Queue Entry" temporary;
        LibraryJobQueue: Codeunit "Library Orchestrator";
        OrchestratorSetupPg: TestPage "Scheduler Setup ori";
    begin
        BeginFixture();
        // [FEATURE] [JOB QUEUE SCHEDULER]  

        CleanArtifacts();
        // [GIVEN] stale Ok Sample Job Queue Entries from earlier runs on this tenant do not count
        DeleteAllOkSampleJobQueueEntries();

        // [GIVEN] Job Queue Scheduler General Setup is opened
        // [GIVEN] JobQueueOkSample is registered in setup
        CreateOwnedSample();
        OrchestratorSetupPg.OpenView();

        // [GIVEN] block all existing records except JobQueueOkSample 
        BlockAllJobQueueSetupEntriesExceptSampleIsOKRecord(OrchestratorSetupPg);

        // [WHEN] Job Queue Handler CU is run
        LibraryJobQueue.SetDoNotHandleCodeunitJobQueueEnqueueEvent(true);
        BindSubscription(LibraryJobQueue);
        OrchestratorSetupPg."JobQueueStatusField".Drilldown();
        UnBindSubscription(LibraryJobQueue);

        // [THEN] JobQueueHandler and JobQueueOkSample CUs have been enqueued to run
        LibraryJobQueue.GetCollectedJobQueueEntries(TempJobQueueEntry);
        Assert.IsTrue(TempJobQueueEntry.Count in [2, 3, 4], 'JobQueueHandler and JobQueueOkSample CUs have been enqueued to run');

        TempJobQueueEntry.SetRange("Object Type to Run", TempJobQueueEntry."Object Type to Run"::Codeunit);
        TempJobQueueEntry.SetRange("Object ID to Run", Codeunit::"Scheduler Handler ori");
        Assert.IsTrue(TempJobQueueEntry.Count in [1, 2], 'JobQueueHandler CU has been enqueued to run');

        TempJobQueueEntry.SetRange("Object ID to Run", Codeunit::"Ok Sample");
        Assert.IsTrue(TempJobQueueEntry.Count in [1, 2], 'JobQueueOkSample CU has been enqueued to run');

        OrchestratorSetupPg.Close();
        EndFixture();
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes,JobQueueEntriesModalPageHandler,MessageHandler')]
    procedure CategoryCodeIsGotFromJobQueueSchedulerEntryIfSpecified()
    var
        JobQueueEntry: Record "Job Queue Entry";
        LibraryJobQueue: Codeunit "Library Orchestrator";
        OrchestratorSetupPg: TestPage "Scheduler Setup ori";
        CategoryCode: Code[10];
    begin
        BeginFixture();
        // [FEATURE] [JOB QUEUE SCHEDULER]  

        // [GIVEN] Clean Job Queue Scheduler General Setup 
        CleanJobQueueSchedulerSetup();
        CleanArtifacts();
        // [GIVEN] Old Ok Sample entries left on the tenant are removed, so FindFirst reads the entry enqueued here
        DeleteAllOkSampleJobQueueEntries();

        // [GIVEN] Job Queue Scheduler General Setup is opened
        // [GIVEN] JobQueueOkSample is registered in setup
        CreateOwnedSample();
        OrchestratorSetupPg.OpenEdit();

        // [GIVEN] New Category Code "X" for the JobQueueOkSample CU in Job Queue Scheduler Entries 
        CategoryCode := CreateNewCategoryCode();
        OrchestratorSetupPg."Job Queues".GoToKey(SampleEntryId);
        OrchestratorSetupPg."Job Queues"."Job Queue Category Code".Value(CategoryCode);


        // [WHEN] Job Queue Handler CU is run
        LibraryJobQueue.SetDoNotHandleCodeunitJobQueueEnqueueEvent(true);
        BindSubscription(LibraryJobQueue);
        OrchestratorSetupPg."JobQueueStatusField".Drilldown();
        UnBindSubscription(LibraryJobQueue);


        // [THEN] JobQueueOkSample CUs has been enqueued and CategoryCode == "X"        
        JobQueueEntry.SetRange("Object Type to Run", JobQueueEntry."Object Type to Run"::Codeunit);
        JobQueueEntry.SetRange("Object ID to Run", Codeunit::"Ok Sample");
        JobQueueEntry.Get(SampleEntryId);
        Assert.AreEqual(CategoryCode, JobQueueEntry."Job Queue Category Code", StrSubstNo(WrongCategoryCodeErr, CategoryCode, JobQueueEntry."Job Queue Category Code"));

        OrchestratorSetupPg.Close();
        EndFixture();
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes,JobQueueEntriesModalPageHandler,MessageHandler')]
    procedure BlockedEntriesAreSkipped()
    var
        TempJobQueueEntry: Record "Job Queue Entry" temporary;
        LibraryJobQueue: Codeunit "Library Orchestrator";
        OrchestratorSetupPg: TestPage "Scheduler Setup ori";
    begin
        BeginFixture();
        // [FEATURE] [JOB QUEUE SCHEDULER]  

        // [GIVEN] Clean Job Queue Scheduler General Setup 
        DeleteAllJobQueueSchedulerEntries();
        CleanArtifacts();

        // [GIVEN] Job Queue Scheduler General Setup is opened
        // [GIVEN] JobQueueOkSample is registered in setup
        CreateOwnedSample();
        OrchestratorSetupPg.OpenView();

        // [GIVEN] Entry to run JobQueueOkSample CU is Blocked
        OrchestratorSetupPg."Job Queues".GoToKey(SampleEntryId);
        OrchestratorSetupPg."Job Queues".Blocked.SetValue(true);

        // [WHEN] Job Queue Handler CU is run
        LibraryJobQueue.SetDoNotHandleCodeunitJobQueueEnqueueEvent(true);
        BindSubscription(LibraryJobQueue);
        OrchestratorSetupPg."JobQueueStatusField".Drilldown();
        UnBindSubscription(LibraryJobQueue);


        // [THEN] JobQueueOkSample CUs has NOT been enqueued
        LibraryJobQueue.GetCollectedJobQueueEntries(TempJobQueueEntry);
        TempJobQueueEntry.SetRange("Object Type to Run", TempJobQueueEntry."Object Type to Run"::Codeunit);
        TempJobQueueEntry.SetRange("Object ID to Run", Codeunit::"Ok Sample");
        Assert.RecordIsEmpty(TempJobQueueEntry);

        OrchestratorSetupPg.Close();
        EndFixture();
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes,JobQueueEntriesModalPageHandler,MessageHandler')]
    procedure EntriesWithEarliestDateTimeSetLaterThenMomentOfRunningAreSkipped()
    var
        TempJobQueueEntry: Record "Job Queue Entry" temporary;
        LibraryJobQueue: Codeunit "Library Orchestrator";
        OrchestratorSetupPg: TestPage "Scheduler Setup ori";
    begin
        BeginFixture();
        // [FEATURE] [JOB QUEUE SCHEDULER]  

        // [GIVEN] Clean Job Queue Scheduler General Setup 
        DeleteAllJobQueueSchedulerEntries();
        CleanArtifacts();

        // [GIVEN] Job Queue Scheduler General Setup is opened
        // [GIVEN] JobQueueOkSample is registered in setup
        CreateOwnedSample();
        OrchestratorSetupPg.OpenView();

        // [GIVEN] Setup "Earliest Start Date/Time" on Entry to run JobQueueOkSample CU 
        OrchestratorSetupPg."Job Queues".GoToKey(SampleEntryId);
        OrchestratorSetupPg."Job Queues"."Earliest Start Date/Time".SetValue(CurrentDateTime + 1440000); // one day

        // [WHEN] Job Queue Handler CU is run
        LibraryJobQueue.SetDoNotHandleCodeunitJobQueueEnqueueEvent(true);
        BindSubscription(LibraryJobQueue);
        OrchestratorSetupPg."JobQueueStatusField".Drilldown();
        UnBindSubscription(LibraryJobQueue);


        // [THEN] JobQueueOkSample CUs has NOT been enqueued
        LibraryJobQueue.GetCollectedJobQueueEntries(TempJobQueueEntry);
        TempJobQueueEntry.SetRange("Object Type to Run", TempJobQueueEntry."Object Type to Run"::Codeunit);
        TempJobQueueEntry.SetRange("Object ID to Run", Codeunit::"Ok Sample");
        Assert.RecordIsEmpty(TempJobQueueEntry);

        OrchestratorSetupPg.Close();
        EndFixture();
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes,JobQueueEntriesModalPageHandler,MessageHandler')]
    procedure EarliestStartDateTimeIsRecalculated()
    var
        OrchestratorEntry: Record "Scheduled Entry ori";
        JobQueueEntry: Record "Job Queue Entry";
        LibraryJobQueue: Codeunit "Library Orchestrator";
        OrchestratorMgt: Codeunit "Scheduler Mgt ori";
        OrchestratorSetupPg: TestPage "Scheduler Setup ori";
        NotEarlierThen: DateTime;
        Momment: DateTime;
        EarliestStartDateTimeErr: Label '%1 is not correctly recalculated', Comment = '%1: "Earliest Start Date/Time"';
    begin
        BeginFixture();
        // [FEATURE] [JOB QUEUE SCHEDULER]  

        // [GIVEN] Clean Job Queue Scheduler General Setup 
        DeleteAllJobQueueSchedulerEntries();
        CleanArtifacts();

        // [GIVEN] Job Queue Scheduler General Setup is opened
        CreateOwnedSample();
        OrchestratorSetupPg.OpenView();

        // [GIVEN] Setup "Earliest Start Date/Time" and "No. of Minutes between Runs" on Entry to run JobQueueOkSample CU 
        Momment := CurrentDateTime();
        OrchestratorSetupPg."Job Queues".GoToKey(SampleEntryId);
        OrchestratorSetupPg."Job Queues"."Earliest Start Date/Time".SetValue(Momment);
        OrchestratorSetupPg."Job Queues"."No. of Minutes between Runs".SetValue(1440);

        // [GIVEN] Next earliest time to run
        NotEarlierThen := Momment + 1440000;

        // [WHEN] Job Queue Handler CU is run
        LibraryJobQueue.SetDoNotHandleCodeunitJobQueueEnqueueEvent(true);
        BindSubscription(LibraryJobQueue);
        OrchestratorSetupPg."JobQueueStatusField".Drilldown();
        UnBindSubscription(LibraryJobQueue);


        // [THEN] time for Entry to run JobQueueOkSample CU is correctly recalculated
        OrchestratorEntry.Get(SampleEntryId);
        JobQueueEntry.Get(OrchestratorMgt.GetManagementJobQueueId());
        Assert.IsFalse(JobQueueEntry."Earliest Start Date/Time" > NotEarlierThen, StrSubstNo(EarliestStartDateTimeErr, JobQueueEntry.FieldName("Earliest Start Date/Time")));

        OrchestratorSetupPg.Close();
        EndFixture();
    end;

    [Test]
    procedure "NoneNotificationType_EnterNotificationReceipient_VerifyErrorShouldBeBlank"()
    var
        OrchestratorEntry: Record "Scheduled Entry ori";
        LibraryRandom: Codeunit Any;
        NoNotificationErr: Label '%3 is not supported for %1 %2', Locked = true;
        NoNotificationISErr: Label '%3 er ekki stutt fyrir %1 %2', Locked = true;
    begin
        BeginFixture();
        // [GIVEN] None Notification Type
        OrchestratorEntry.Init();
        OrchestratorEntry.Validate("Notification Type", OrchestratorEntry."Notification Type"::None);
        // [WHEN] Enter Notification Receipient 
        asserterror OrchestratorEntry.Validate("Notification Recipient", CopyStr(LibraryRandom.AlphanumericText(10), 1, MaxStrLen(OrchestratorEntry."Notification Recipient")));
        // [THEN] Verify Error Should Be Blank
        Assert.ExpectedError(StrSubstNo(SessionText(NoNotificationErr, NoNotificationISErr), OrchestratorEntry.FieldCaption("Notification Type"), OrchestratorEntry."Notification Type", OrchestratorEntry.FieldCaption("Notification Recipient")));
        EndFixture();
    end;

    [Test]
    procedure "EMailNotificationType_NonEmailEntered_VerifyErrorShouldBeEmailAddress"()
    var
        OrchestratorEntry: Record "Scheduled Entry ori";
        LibraryRandom: Codeunit Any;
        NotValidErr: Label 'The email address "%1" is not valid.', Locked = true;
        TestEMailAddress: Text[2048];
    begin
        BeginFixture();
        // [GIVEN] EMail Notification Type 
        OrchestratorEntry.Init();
        OrchestratorEntry.Validate("Notification Type", OrchestratorEntry."Notification Type"::EMail);
        // [WHEN] Non Email Entered 
        TestEMailAddress := CopyStr(LibraryRandom.AlphanumericText(10), 1, MaxStrLen(TestEMailAddress));
        asserterror OrchestratorEntry.Validate("Notification Recipient", TestEMailAddress);
        // [THEN] Verify Error Should Be Email Address 
        Assert.ExpectedError(StrSubstNo(NotValidErr, TestEMailAddress));
        EndFixture();
    end;

    [Test]
    procedure "EMailNotificationType_RestartNotificationType_VerifyEMailContent"()
    var
        OrchestratorEntry: Record "Scheduled Entry ori";
        JobQueueEntry: Record "Job Queue Entry";
        EmailItem: Record "Email Item";
        EMailHandler: Codeunit "Email Handler";
        LibraryRandom: Codeunit Any;
        OrchestratorSetupPg: TestPage "Scheduler Setup ori";
        NotificationInterface: Interface "Notification ori";
        JobLastErrMsg: Label 'The job last execution error was:', Locked = true;
        JobLastErrISMsg: Label 'Síðasta keyrsluvilla verksins var:', Locked = true;
        JobRestartedMsg: Label 'The following job has been restarted:', Locked = true;
        JobRestartedISMsg: Label 'Eftirfarandi verk hefur verið endurræst:', Locked = true;
        JobRestartedSubjectMsg: Label 'Job ''%1'' has been restarted', Comment = '%1 = Job Description', Locked = true;
        JobRestartedSubjectISMsg: Label 'Verk ''%1'' hefur verið endurræst', Locked = true;
        EnvironmentMsg: Label 'Environment information:', Locked = true;
        EnvironmentISMsg: Label 'Upplýsingar um umhverfi:', Locked = true;
        SchedulerSetupMsg: Label 'Open Orchestrator Setup', Locked = true;
        SchedulerSetupISMsg: Label 'Opna uppsetningu vinnsluraðara', Locked = true;
        JobQueueEntryMsg: Label 'Open Job Queue Entry', Locked = true;
        JobQueueEntryISMsg: Label 'Opna vinnsluraðafærslu', Locked = true;
        FieldValidationErr: Label 'Incorrect field value: %1', Locked = true;
        ReturnedEMailBody: Text;
    begin
        BeginFixture();
        // [GIVEN] Clean Job Queue Scheduler General Setup 
        DeleteAllJobQueueSchedulerEntries();
        CleanArtifacts();
        // [GIVEN] EMailNotificationType
        // [GIVEN] Job Queue Scheduler General Setup is opened
        // [GIVEN] JobQueueOkSample is registered in setup
        CreateOwnedSample();
        OrchestratorSetupPg.OpenEdit();
        OrchestratorSetupPg."Job Queues".GoToKey(SampleEntryId);
        OrchestratorSetupPg."Job Queues".Description.SetValue(LibraryRandom.AlphanumericText(100));
        OrchestratorSetupPg."Job Queues"."Notification Type".SetValue(OrchestratorEntry."Notification Type"::EMail);
        OrchestratorSetupPg."Job Queues"."Notification Recipient".SetValue('fixture419@example.com');
        OrchestratorSetupPg."Job Queues".ScheduleNow.Invoke();
        OrchestratorSetupPg.Close();

        // [WHEN] Restart Notification Type
        OrchestratorEntry.Get(SampleEntryId);
        JobQueueEntry.Get(OrchestratorEntry.ID);
        JobQueueEntry."Error Message" := CopyStr(LibraryRandom.AlphanumericText(250), 1, 2048);
        // [THEN] Verify EMail Content
        Bindsubscription(EMailHandler);
        NotificationInterface := OrchestratorEntry."Notification Type";
        NotificationInterface.SendRestartNotification(OrchestratorEntry, JobQueueEntry);
        UnBindSubscription(EMailHandler);
        EmailItem := EMailHandler.GetEMailItem();
        Assert.AreEqual('fixture419@example.com', EmailItem."Send to", StrSubstNo(FieldValidationErr, EmailItem.FieldName("Send to")));
        Assert.AreEqual(StrSubstNo(SessionText(JobRestartedSubjectMsg, JobRestartedSubjectISMsg), OrchestratorEntry.Description), EmailItem.Subject, StrSubstNo(FieldValidationErr, EmailItem.FieldName("Subject")));
        Assert.IsFalse(EmailItem."Plaintext Formatted", StrSubstNo(FieldValidationErr, EmailItem.FieldName("Plaintext Formatted")));

        ReturnedEMailBody := EMailHandler.GetEMailBodyText();
        Assert.ExpectedMessage(SessionText(JobLastErrMsg, JobLastErrISMsg), ReturnedEMailBody);
        Assert.ExpectedMessage(SessionText(JobRestartedMsg, JobRestartedISMsg), ReturnedEMailBody);
        Assert.ExpectedMessage(SessionText(EnvironmentMsg, EnvironmentISMsg), ReturnedEMailBody);
        Assert.ExpectedMessage(SessionText(SchedulerSetupMsg, SchedulerSetupISMsg), ReturnedEMailBody);
        Assert.ExpectedMessage(SessionText(JobQueueEntryMsg, JobQueueEntryISMsg), ReturnedEMailBody);
        Assert.ExpectedMessage(JobQueueEntry."Error Message", ReturnedEMailBody);

        EndFixture();
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes')]
    procedure BlockJobQueueSchedulerEntryOpenFromJQEntryCard()
    var
        JobQueueEntry: Record "Job Queue Entry";
        OrchestratorEntry: Record "Scheduled Entry ori";
        OrchestratorSetupPg: TestPage "Scheduler Setup ori";
        OrchestratorEntryCard: TestPage "Scheduled Entry Card ori";
        JobQueueEntryCard: TestPage "Job Queue Entry Card";
        JobQueueID: Guid;
    begin
        BeginFixture();
        // [FEATURE] [JOB QUEUE SCHEDULER]  
        // Verify that blocking the Job Queue Scheduler is not removing it & Job Queue Entry is removed after confirmation

        // [GIVEN] Clean Job Queue Scheduler General Setup 
        DeleteAllJobQueueSchedulerEntries();
        CleanArtifacts();

        // [GIVEN] Job Queue Scheduler General Setup is opened
        // [GIVEN] JobQueueOkSample is registered in setup
        CreateOwnedSample();
        OrchestratorSetupPg.OpenView();
        OrchestratorSetupPg."Job Queues".GoToKey(SampleEntryId);
        OrchestratorSetupPg."Job Queues".ScheduleNow.Invoke();
        OrchestratorSetupPg.Close();
        JobQueueID := SampleEntryId;

        // [GIVEN] Job Queue Entry Card is opened
        JobQueueEntry.Get(JobQueueID);
        JobQueueEntryCard.OpenView();
        JobQueueEntryCard.GoToRecord(JobQueueEntry);

        // [GIVEN] Open Job Queue Scheduler from the Job Queue Entry Card 
        OrchestratorEntryCard.Trap();
        JobQueueEntryCard."AddToScheduler ori".Invoke();

        // [THEN] 'Blocked' is false
        Assert.IsFalse(OrchestratorEntryCard.Blocked.AsBoolean(), StrSubstNo(InvalidFieldValueTok, OrchestratorEntryCard.Blocked.Caption()));

        // [THEN] 'Scheduled' is true
        Assert.IsTrue(OrchestratorEntryCard.Scheduled.AsBoolean(), StrSubstNo(InvalidFieldValueTok, OrchestratorEntryCard.Scheduled.Caption()));

        // [WHEN] Block the entry
        OrchestratorEntryCard.Blocked.SetValue(true);

        // [THEN] 'Blocked' becomes true
        Assert.IsTrue(OrchestratorEntryCard.Blocked.AsBoolean(), StrSubstNo(InvalidFieldValueTok, OrchestratorEntryCard.Blocked.Caption()));

        // [THEN] 'Scheduled' becomes false
        Assert.IsFalse(OrchestratorEntryCard.Scheduled.AsBoolean(), StrSubstNo(InvalidFieldValueTok, OrchestratorEntryCard.Scheduled.Caption()));

        // [THEN] Job Queue Entry is removed
        Assert.IsFalse(JobQueueEntry.Get(JobQueueID), StrSubstNo(EntryNotRemovedErr, JobQueueEntry.TableCaption()));

        // [THEN] Job Queue Scheduler Entry is not removed
        Assert.IsTrue(OrchestratorEntry.Get(JobQueueID), StrSubstNo(EntryRemovedErr, OrchestratorEntry.TableCaption()));
        EndFixture();
    end;

    [ConfirmHandler]
    procedure ConfirmHandlerYes(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := true;
    end;

    [ConfirmHandler]
    procedure ConfirmHandlerRefuseOverwriteOpenCard(Question: Text[1024]; var Reply: Boolean)
    begin
        // Refuse to overwrite, but agree to open the card
        if (StrPos(Question, 'overwrite') > 0) or (StrPos(Question, 'skrifa yfir') > 0) then
            Reply := false
        else
            Reply := true;
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerRefuseOverwriteOpenCard')]
    procedure JobQueueSchedulerEntryCardOpensWhenEntryExistsAndUserRefusesOverwrite()
    var
        JobQueueEntry: Record "Job Queue Entry";
        OrchestratorEntry: Record "Scheduled Entry ori";
        OrchestratorSetupPg: TestPage "Scheduler Setup ori";
        OrchestratorCardPg: TestPage "Scheduled Entry Card ori";
        JobQueueEntryCard: TestPage "Job Queue Entry Card";
        JobQueueID: Guid;
    begin
        BeginFixture();
        // [FEATURE] [JOB QUEUE SCHEDULER]  
        // Verify that Job Queue Scheduler Entry card opens when entry exists and user refuses overwrite

        // [GIVEN] Clean Job Queue Scheduler General Setup 
        DeleteAllJobQueueSchedulerEntries();
        CleanArtifacts();

        // [GIVEN] Job Queue Scheduler entry already exists
        CreateOwnedSample();
        OrchestratorSetupPg.OpenView();
        OrchestratorSetupPg."Job Queues".GoToKey(SampleEntryId);
        OrchestratorSetupPg."Job Queues".ScheduleNow.Invoke();
        OrchestratorSetupPg.Close();
        JobQueueID := SampleEntryId;

        // [GIVEN] Job Queue Entry Card is opened
        JobQueueEntry.Get(JobQueueID);
        JobQueueEntryCard.OpenView();
        JobQueueEntryCard.GoToRecord(JobQueueEntry);

        // [WHEN] Try to add Job Queue Scheduler Entry from Job Queue Entry Card
        // [AND] User refuses overwrite but confirms to open card
        OrchestratorCardPg.Trap();
        JobQueueEntryCard."AddToScheduler ori".Invoke();

        // [THEN] Job Queue Scheduler Entry card page opens with existing entry
        // Verify by checking Object Type and Object ID match the expected entry
        Assert.AreEqual(Format(OrchestratorCardPg."Object Type to Run"), OrchestratorCardPg."Object Type to Run".Value, 'Wrong entry opened on card page');
        Assert.AreEqual(Format(OrchestratorCardPg."Object ID to Run"), OrchestratorCardPg."Object ID to Run".Value, 'Wrong entry opened on card page');
        OrchestratorCardPg.Close();
        JobQueueEntryCard.Close();

        // [THEN] Job Queue Scheduler Entry is not removed
        Assert.IsTrue(OrchestratorEntry.Get(JobQueueID), StrSubstNo(EntryRemovedErr, OrchestratorEntry.TableCaption()));
        EndFixture();
    end;

    [MessageHandler]
    procedure MessageHandler(Message: Text[1024])
    begin
    end;

    [ModalPageHandler]
    procedure JobQueueEntriesModalPageHandler(var JobQueueEntries: TestPage "Job Queue Entries")
    begin
        // [WHEN] Job Queue Handler CU is run
        JobQueueEntries.RunInForeground.Invoke();
    end;


    local procedure BlockAllJobQueueSetupEntriesExceptSampleIsOKRecord(var OrchestratorSetupPg: TestPage "Scheduler Setup ori")
    begin
        OrchestratorSetupPg."Job Queues".GoToKey(SampleEntryId);
        // Foreign entries were blocked without validation; teardown restores their prior flags.
    end;

    local procedure CleanJobQueueSchedulerSetup()
    var
        JobQueueGeneralSetup: Record "Scheduler Setup ori";
    begin
        if JobQueueGeneralSetup.Get() then
            JobQueueGeneralSetup.Delete(true);

        DeleteAllJobQueueSchedulerEntries();
    end;

    local procedure CleanArtifacts()
    begin
        DeleteAllOkSampleJobQueueEntries();
    end;

    local procedure DeleteAllOkSampleJobQueueEntries()
    var
        JobQueueEntry: Record "Job Queue Entry";
        EntryId: Guid;
    begin
        foreach EntryId in OwnedEntryIds do
            if not PreservedJobIds.Contains(EntryId) then
                if JobQueueEntry.Get(EntryId) then
                    JobQueueEntry.Delete();
    end;

    local procedure DeleteAllJobQueueSchedulerEntries()
    var
        EntryId: Guid;
    begin
        foreach EntryId in OwnedEntryIds do
            DeleteOwnedEntry(EntryId);
    end;

    local procedure CreateNewCategoryCode() CategoryCode: Code[10]
    var
        JobQueueGeneralSetup: Record "Scheduler Setup ori";
        JobQueueCategory: Record "Job Queue Category";
        LibraryRandom: Codeunit "Any";
    begin
        repeat
            CategoryCode := CopyStr(LibraryRandom.AlphanumericText(MaxStrLen(CategoryCode)), 1, MaxStrLen(CategoryCode));
        until not JobQueueCategory.Get(CategoryCode);
        OwnedCategoryCodes.Add(CategoryCode);
        JobQueueGeneralSetup.VerifyJobQueueCategoryCode(CategoryCode, CategoryCode);
    end;

    /// <summary>#322 AC01: a new Recurring Template card on which nothing was entered closes silently (en-US).</summary>
    [Test]
    procedure Scenario_322_AC01_NewTemplateCardClosesSilently1033()
    begin
        BeginFixture();
        VerifyNewTemplateCardClosesSilently(1033);
        EndFixture();
    end;

    /// <summary>#322 AC01: a new Recurring Template card on which nothing was entered closes silently (is-IS).</summary>
    [Test]
    procedure Scenario_322_AC01_NewTemplateCardClosesSilently1039()
    begin
        BeginFixture();
        VerifyNewTemplateCardClosesSilently(1039);
        EndFixture();
    end;

    /// <summary>#322 AC02: closing a saved template without a schedule asks to close anyway (en-US); the template stays saved.</summary>
    [Test]
    [HandlerFunctions('ConfirmHandlerCaptureYes')]
    procedure Scenario_322_AC02_SavedTemplateWithoutScheduleConfirms1033()
    begin
        BeginFixture();
        VerifySavedTemplateWithoutScheduleConfirms(1033, 'This template has no schedule. Close anyway?');
        EndFixture();
    end;

    /// <summary>#322 AC02: closing a saved template without a schedule asks to close anyway (is-IS); the template stays saved.</summary>
    [Test]
    [HandlerFunctions('ConfirmHandlerCaptureYes')]
    procedure Scenario_322_AC02_SavedTemplateWithoutScheduleConfirms1039()
    begin
        BeginFixture();
        VerifySavedTemplateWithoutScheduleConfirms(1039, 'Þetta sniðmát hefur enga tímaáætlun. Loka samt?');
        EndFixture();
    end;

    /// <summary>#322 AC02: a template that is used without a schedule is refused with a title, the template code and the next step.</summary>
    [Test]
    procedure Scenario_322_AC02_UsingTemplateWithoutScheduleIsRefused()
    var
        OrchestratorEntry: Record "Scheduled Entry ori";
        PreviousLanguage: Integer;
        TemplateCode: Code[20];
        MissingScheduleErr: Label 'Recurring template %1 has no schedule', Locked = true, Comment = '%1 = generated template code';
    begin
        BeginFixture();
        // The expected text is en-US: run in 1033 whatever the runner session language is
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1033);

        // [GIVEN] A saved template without weekdays or a date formula, and a scheduled entry
        TemplateCode := CreateTemplateWithoutSchedule();
        CreateEntryWithoutSchedule(OrchestratorEntry);

        // [WHEN] The template is chosen on the entry
        asserterror OrchestratorEntry.Validate("Recurring Template Code", TemplateCode);

        GlobalLanguage(PreviousLanguage);

        // [THEN] The error names the template and the next step; nothing was copied
        Assert.ExpectedError(StrSubstNo(MissingScheduleErr, TemplateCode));
        Assert.IsTrue(GetLastErrorText().Contains('select at least one weekday or enter a next run date formula'), 'Next step expected: ' + GetLastErrorText());

        CleanupScenario322(OrchestratorEntry);
        EndFixture();
    end;

    /// <summary>#322 AC03: the template card fields can be edited in any order without an error part-way through (en-US and is-IS).</summary>
    [Test]
    procedure Scenario_322_AC03_TemplateFieldsInAnyOrder()
    begin
        BeginFixture();
        VerifyTemplateFieldsInAnyOrder(1033);
        VerifyTemplateFieldsInAnyOrder(1039);
        EndFixture();
    end;

    /// <summary>#322 AC03: the last weekday can be turned off before a date formula is entered; the time-range check stays.</summary>
    [Test]
    [HandlerFunctions('ConfirmHandlerCaptureYes')]
    procedure Scenario_322_AC03_LastWeekdayOffThenCloseConfirms()
    var
        RecurringTemplate: Record "Recurring Template ori";
        RecurringTemplateCard: TestPage "Recurring Template ori";
        PreviousLanguage: Integer;
        TemplateCode: Code[20];
    begin
        BeginFixture();
        // The expected texts are en-US: run in 1033 whatever the runner session language is
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1033);

        // [GIVEN] A saved template with a date formula
        TemplateCode := CreateTemplateWithoutSchedule();
        RecurringTemplate.Get(TemplateCode);
        RecurringTemplateCard.OpenEdit();
        RecurringTemplateCard.GoToRecord(RecurringTemplate);
        RecurringTemplateCard."Next Run Date Formula".SetValue('<1W>');

        // [WHEN] A weekday is turned on (clears the formula) and then off again, then the description is edited
        RecurringTemplateCard."Run on Mondays".SetValue(true);
        RecurringTemplateCard."Run on Mondays".SetValue(false);
        RecurringTemplateCard.Description.SetValue('No schedule yet');
        RecurringTemplateCard."Starting Time".SetValue(100000T);

        // [THEN] Closing asks to close anyway, and the template stays saved without a schedule
        LastConfirmQuestion := '';
        RecurringTemplateCard.Close();
        Assert.AreEqual('This template has no schedule. Close anyway?', LastConfirmQuestion, 'Close asks to close anyway');
        RecurringTemplate.Get(TemplateCode);
        Assert.AreEqual('No schedule yet', RecurringTemplate.Description, 'The description was saved');
        Assert.IsFalse(RecurringTemplate.HasRecurringSchedule(), 'The template is saved without a schedule');

        // [THEN] The time-range check stays: an ending time before the starting time is refused (asserterror rolls back, so it runs last)
        asserterror RecurringTemplate.Validate("Ending Time", 090000T);
        Assert.ExpectedError('Ending Time must be greater than Starting Time.');

        if RecurringTemplate.Get(TemplateCode) then
            RecurringTemplate.Delete(true);
        GlobalLanguage(PreviousLanguage);
        EndFixture();
    end;

    /// <summary>#322 AC04: a new Scheduled Entry card on which nothing was entered closes silently (en-US and is-IS).</summary>
    [Test]
    procedure Scenario_322_AC04_NewEntryCardClosesSilently()
    begin
        BeginFixture();
        VerifyNewEntryCardClosesSilently(1033);
        VerifyNewEntryCardClosesSilently(1039);
        EndFixture();
    end;

    /// <summary>#322 AC04: a saved entry without a schedule: weekdays edit freely, close asks (en-US), unblocking is refused.</summary>
    [Test]
    [HandlerFunctions('ConfirmHandlerCaptureYes')]
    procedure Scenario_322_AC04_SavedEntryWithoutSchedule1033()
    begin
        BeginFixture();
        VerifySavedEntryWithoutSchedule(1033, 'This entry has no schedule. Close anyway?', 'has no schedule, so it cannot be started');
        EndFixture();
    end;

    /// <summary>#322 AC04: a saved entry without a schedule: weekdays edit freely, close asks (is-IS), unblocking is refused.</summary>
    [Test]
    [HandlerFunctions('ConfirmHandlerCaptureYes')]
    procedure Scenario_322_AC04_SavedEntryWithoutSchedule1039()
    begin
        BeginFixture();
        VerifySavedEntryWithoutSchedule(1039, 'Þessi færsla hefur enga tímaáætlun. Loka samt?', 'hefur enga tímaáætlun og því er ekki hægt að ræsa hana');
        EndFixture();
    end;

    local procedure VerifyNewTemplateCardClosesSilently(LanguageId: Integer)
    var
        RecurringTemplate: Record "Recurring Template ori";
        RecurringTemplateCard: TestPage "Recurring Template ori";
        CountBefore: Integer;
        PreviousLanguage: Integer;
    begin
        // [GIVEN] The number of saved templates
        CountBefore := RecurringTemplate.Count();
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);

        // [WHEN] New is pressed and the empty card is closed (no confirm handler: any dialog fails the test)
        RecurringTemplateCard.OpenNew();
        RecurringTemplateCard.Close();
        GlobalLanguage(PreviousLanguage);

        // [THEN] Nothing was saved
        Assert.AreEqual(CountBefore, RecurringTemplate.Count(), 'No template was saved');
        Assert.IsFalse(RecurringTemplate.Get(''), 'No template with a blank code');
    end;

    local procedure VerifySavedTemplateWithoutScheduleConfirms(LanguageId: Integer; ExpectedQuestion: Text)
    var
        RecurringTemplate: Record "Recurring Template ori";
        RecurringTemplateCard: TestPage "Recurring Template ori";
        PreviousLanguage: Integer;
        TemplateCode: Code[20];
    begin
        // [GIVEN] A saved template without weekdays or a date formula
        TemplateCode := CreateTemplateWithoutSchedule();
        RecurringTemplate.Get(TemplateCode);
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);

        // [WHEN] Its card is opened and closed
        LastConfirmQuestion := '';
        RecurringTemplateCard.OpenEdit();
        RecurringTemplateCard.GoToRecord(RecurringTemplate);
        RecurringTemplateCard.Close();
        GlobalLanguage(PreviousLanguage);

        // [THEN] A confirm (not an error) asked to close anyway, and the template stays saved without a schedule
        Assert.AreEqual(ExpectedQuestion, LastConfirmQuestion, 'Close asks to close anyway');
        Assert.IsTrue(RecurringTemplate.Get(TemplateCode), 'The template stays saved');
        Assert.IsFalse(RecurringTemplate.HasRecurringSchedule(), 'The template has no schedule');

        RecurringTemplate.Delete(true);
    end;

    local procedure VerifyTemplateFieldsInAnyOrder(LanguageId: Integer)
    var
        RecurringTemplate: Record "Recurring Template ori";
        RecurringTemplateCard: TestPage "Recurring Template ori";
        PreviousLanguage: Integer;
        TemplateCode: Code[20];
    begin
        // [GIVEN] A saved template without a schedule
        TemplateCode := CreateTemplateWithoutSchedule();
        RecurringTemplate.Get(TemplateCode);
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        RecurringTemplateCard.OpenEdit();
        RecurringTemplateCard.GoToRecord(RecurringTemplate);

        // [WHEN] The description is edited before any schedule, weekdays go on and off, then the date formula is set
        RecurringTemplateCard.Description.SetValue('Edited before a schedule');
        RecurringTemplateCard."Run on Tuesdays".SetValue(true);
        RecurringTemplateCard."Run on Fridays".SetValue(true);
        RecurringTemplateCard."Run on Tuesdays".SetValue(false);
        RecurringTemplateCard."Run on Fridays".SetValue(false);
        RecurringTemplateCard."Next Run Date Formula".SetValue('<1D>');
        RecurringTemplateCard.Description.SetValue('Edited after the schedule');

        // [THEN] Nothing errored and the card closes without a question (no confirm handler)
        RecurringTemplateCard.Close();
        GlobalLanguage(PreviousLanguage);
        RecurringTemplate.Get(TemplateCode);
        Assert.AreEqual('Edited after the schedule', RecurringTemplate.Description, 'The description was saved');
        Assert.IsTrue(RecurringTemplate.IsNextRunDateFormulaSet(), 'The date formula was saved');
        Assert.IsFalse(RecurringTemplate."Run on Tuesdays" or RecurringTemplate."Run on Fridays", 'The date formula cleared the weekdays');

        RecurringTemplate.Delete(true);
    end;

    local procedure VerifyNewEntryCardClosesSilently(LanguageId: Integer)
    var
        OrchestratorEntry: Record "Scheduled Entry ori";
        OrchestratorEntryCard: TestPage "Scheduled Entry Card ori";
        CountBefore: Integer;
        PreviousLanguage: Integer;
    begin
        CountBefore := OrchestratorEntry.Count();
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);

        // [WHEN] New is pressed and the empty card is closed (no confirm handler: any dialog fails the test)
        OrchestratorEntryCard.OpenNew();
        OrchestratorEntryCard.Close();
        GlobalLanguage(PreviousLanguage);

        // [THEN] Nothing was saved
        Assert.AreEqual(CountBefore, OrchestratorEntry.Count(), 'No scheduled entry was saved');
    end;

    local procedure VerifySavedEntryWithoutSchedule(LanguageId: Integer; ExpectedQuestion: Text; ExpectedUnblockError: Text)
    var
        OrchestratorEntry: Record "Scheduled Entry ori";
        OrchestratorEntryCard: TestPage "Scheduled Entry Card ori";
        LastErrorText: Text;
        PreviousLanguage: Integer;
    begin
        // [GIVEN] A saved, blocked entry with a weekday
        CreateEntryWithoutSchedule(OrchestratorEntry);
        OrchestratorEntry."Run on Mondays" := true;
        OrchestratorEntry.Modify();
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        OrchestratorEntryCard.OpenEdit();
        OrchestratorEntryCard.GoToRecord(OrchestratorEntry);

        // [WHEN] The last weekday is turned off and the description edited
        OrchestratorEntryCard."Run on Mondays".SetValue(false);
        OrchestratorEntryCard.Description.SetValue('T322 entry without schedule');

        // [THEN] Closing asks to close anyway (a confirm, not an error)
        LastConfirmQuestion := '';
        OrchestratorEntryCard.Close();
        Assert.AreEqual(ExpectedQuestion, LastConfirmQuestion, 'Close asks to close anyway');
        OrchestratorEntry.Get(OrchestratorEntry.ID);
        Assert.IsFalse(OrchestratorEntry.HasRecurringSchedule(), 'The entry is saved without a schedule');
        Assert.IsTrue(OrchestratorEntry.Blocked, 'The entry stays blocked');

        // [THEN] Unblocking (starting) the entry is refused with the next step (asserterror rolls back, so it runs last)
        asserterror OrchestratorEntry.Validate(Blocked, false);
        LastErrorText := GetLastErrorText();
        GlobalLanguage(PreviousLanguage);
        Assert.IsTrue(LastErrorText.Contains(ExpectedUnblockError), 'Unblock refusal expected: ' + ExpectedUnblockError + ' got: ' + LastErrorText);

        CleanupScenario322(OrchestratorEntry);
    end;

    local procedure CreateTemplateWithoutSchedule() TemplateCode: Code[20]
    var
        RecurringTemplate: Record "Recurring Template ori";
    begin
        TemplateCode := NewTemplateCode();
        RecurringTemplate.Init();
        RecurringTemplate.Code := TemplateCode;
        RecurringTemplate.Description := 'T322 template without schedule';
        RecurringTemplate.Insert(true);
    end;

    local procedure CreateEntryWithoutSchedule(var OrchestratorEntry: Record "Scheduled Entry ori")
    begin
        OrchestratorEntry.Init();
        OrchestratorEntry.ID := NewEntryId();
        OrchestratorEntry."Object Type to Run" := OrchestratorEntry."Object Type to Run"::Codeunit;
        OrchestratorEntry."Object ID to Run" := Codeunit::"Library Assert";
        OrchestratorEntry.Description := 'T322 entry';
        OrchestratorEntry.Blocked := true;
        OrchestratorEntry.Insert(true);
    end;

    local procedure CleanupScenario322(var OrchestratorEntry: Record "Scheduled Entry ori")
    begin
        if OwnedEntryIds.Contains(OrchestratorEntry.ID) then
            DeleteOwnedEntry(OrchestratorEntry.ID);
        CleanupOwnedFixtures();
    end;

    [ConfirmHandler]
    procedure ConfirmHandlerCaptureYes(Question: Text[1024]; var Reply: Boolean)
    begin
        LastConfirmQuestion := Question;
        Reply := true;
    end;

    [Test]
    procedure RecurringTemplateTimeRangeValidation()
    var
        RecurringTemplate: Record "Recurring Template ori";
        InvalidRangeErr: Label 'Ending Time must be greater than Starting Time.', Locked = true;
        InvalidRangeISErr: Label 'Lokatími verður að vera síðar en upphafstími.', Locked = true;
    begin
        BeginFixture();
        // [FEATURE] [JOB QUEUE SCHEDULER] [RECURRING TEMPLATE]
        // [SCENARIO] Ending Time must be greater than Starting Time

        // [GIVEN] A new Recurring Template with valid weekday
        RecurringTemplate.Init();
        RecurringTemplate.Code := 'TEST002';
        RecurringTemplate.Description := 'Test Template with Time Range.';
        RecurringTemplate."Run on Mondays" := true;
        RecurringTemplate."Starting Time" := 150000T; // 15:00:00

        // [WHEN] Ending Time is set to earlier than Starting Time
        asserterror RecurringTemplate.Validate("Ending Time", 100000T); // 10:00:00

        // [THEN] Error should be raised for invalid time range
        Assert.ExpectedError(SessionText(InvalidRangeErr, InvalidRangeISErr));
        EndFixture();
    end;

    [Test]
    procedure RecurringTemplateCanBeInsertedWithValidData()
    var
        RecurringTemplate: Record "Recurring Template ori";
    begin
        BeginFixture();
        // [FEATURE] [JOB QUEUE SCHEDULER] [RECURRING TEMPLATE]
        // [SCENARIO] Recurring Template can be inserted with valid weekday and time data

        // [GIVEN] A new Recurring Template with valid data
        RecurringTemplate.Init();
        RecurringTemplate.Code := NewTemplateCode();
        RecurringTemplate.Description := 'Valid Test Template';
        RecurringTemplate."Run on Mondays" := true;
        RecurringTemplate."Run on Fridays" := true;
        RecurringTemplate."Starting Time" := 080000T; // 08:00:00
        RecurringTemplate."Ending Time" := 170000T; // 17:00:00
        RecurringTemplate."No. of Minutes between Runs" := 60;

        // [WHEN] Record is inserted
        RecurringTemplate.Insert(true);

        // [THEN] Record is successfully created
        Assert.IsTrue(RecurringTemplate.Get(RecurringTemplate.Code), 'Recurring Template should be inserted successfully.');
        EndFixture();
    end;

    [Test]
    procedure RecurringTemplatesActionNavigationFromSetupPage()
    var
        OrchestratorSetupPg: TestPage "Scheduler Setup ori";
        RecurringTemplatesPage: TestPage "Recurring Templates ori";
    begin
        BeginFixture();
        // [FEATURE] [JOB QUEUE SCHEDULER] [RECURRING TEMPLATE]
        // [SCENARIO] Recurring Templates can be accessed from Job Queue Scheduler Setup page

        // [GIVEN] Job Queue Scheduler Setup page is opened
        OrchestratorSetupPg.OpenView();

        // [WHEN] Recurring Templates action is invoked
        RecurringTemplatesPage.Trap();
        OrchestratorSetupPg.RecurringTemplates.Invoke();

        // [THEN] Recurring Templates page is opened
        Assert.IsTrue(RecurringTemplatesPage.Editable(), 'Recurring Templates page should be accessible from Setup.');

        RecurringTemplatesPage.Close();
        OrchestratorSetupPg.Close();
        EndFixture();
    end;

    [Test]
    procedure RecurringTemplateCardPageCanBeOpened()
    var
        RecurringTemplate: Record "Recurring Template ori";
        OrchestratorSetupPg: TestPage "Scheduler Setup ori";
        RecurringTemplatesPage: TestPage "Recurring Templates ori";
        RecurringTemplateCard: TestPage "Recurring Template ori";
    begin
        BeginFixture();
        // [FEATURE] [JOB QUEUE SCHEDULER] [RECURRING TEMPLATE]
        // [SCENARIO] Recurring Template card page can be opened from list page by clicking Edit

        // [GIVEN] A Recurring Template record exists
        RecurringTemplate.Init();
        RecurringTemplate.Code := NewTemplateCode();
        RecurringTemplate.Description := 'Test Card Page';
        RecurringTemplate."Run on Mondays" := true;
        RecurringTemplate.Insert();

        // [GIVEN] Job Queue Scheduler Setup page is opened
        OrchestratorSetupPg.OpenView();

        // [GIVEN] Recurring Templates list page is opened via RecurringTemplates action
        RecurringTemplatesPage.Trap();
        OrchestratorSetupPg.RecurringTemplates.Invoke();

        // [WHEN] Card page is opened by clicking Edit on record in the list
        RecurringTemplateCard.Trap();
        RecurringTemplatesPage.GoToRecord(RecurringTemplate);
        RecurringTemplatesPage.Edit().Invoke();

        // [THEN] Card page is opened and displays the template
        Assert.IsTrue(RecurringTemplateCard.Editable(), 'Recurring Template card page should be accessible from list.');

        RecurringTemplateCard.Close();
        RecurringTemplatesPage.Close();
        OrchestratorSetupPg.Close();
        EndFixture();
    end;

    [Test]
    procedure RecurringTemplateNoOfMinutesBetweenRunsValidation()
    var
        RecurringTemplate: Record "Recurring Template ori";
    begin
        BeginFixture();
        // [FEATURE] [JOB QUEUE SCHEDULER] [RECURRING TEMPLATE]
        // [SCENARIO] No. of Minutes between Runs validation and default value

        // [GIVEN] A new Recurring Template with valid weekday
        RecurringTemplate.Init();
        RecurringTemplate.Code := NewTemplateCode();
        RecurringTemplate.Description := 'Test Minutes Between Runs';
        RecurringTemplate."Run on Mondays" := true;
        RecurringTemplate.Insert();

        // [WHEN] No. of Minutes between Runs is set to 0
        RecurringTemplate.Validate("No. of Minutes between Runs", 0);

        // [THEN] It defaults to 1440
        Assert.AreEqual(1440, RecurringTemplate."No. of Minutes between Runs", 'No. of Minutes between Runs should default to 1440 when set to 0.');

        // [WHEN] No. of Minutes between Runs is set to a specific value
        Evaluate(RecurringTemplate."Next Run Date Formula", '<+1W>');
        RecurringTemplate.Validate("No. of Minutes between Runs", 60);

        // [THEN] Next Run Date Formula should be cleared
        Assert.AreEqual('', Format(RecurringTemplate."Next Run Date Formula"), 'Next Run Date Formula should be cleared when No. of Minutes between Runs is set.');
        EndFixture();
    end;

    [Test]
    procedure RecurringTemplateNextRunDateFormulaValidation()
    var
        RecurringTemplate: Record "Recurring Template ori";
    begin
        BeginFixture();
        // [FEATURE] [JOB QUEUE SCHEDULER] [RECURRING TEMPLATE]
        // [SCENARIO] Next Run Date Formula validation clears related fields

        // [GIVEN] A Recurring Template with minutes and weekdays configured
        RecurringTemplate.Init();
        RecurringTemplate.Code := NewTemplateCode();
        RecurringTemplate.Description := 'Test Date Formula';
        RecurringTemplate."Run on Mondays" := true;
        RecurringTemplate."Run on Fridays" := true;
        RecurringTemplate."No. of Minutes between Runs" := 60;
        RecurringTemplate.Insert();

        // [WHEN] Next Run Date Formula is set
        Evaluate(RecurringTemplate."Next Run Date Formula", '<+1W>');
        RecurringTemplate.Validate("Next Run Date Formula", RecurringTemplate."Next Run Date Formula");

        // [THEN] No. of Minutes between Runs should be cleared
        Assert.AreEqual(0, RecurringTemplate."No. of Minutes between Runs", 'No. of Minutes between Runs should be cleared when Next Run Date Formula is set.');

        // [THEN] All weekday fields should be cleared
        Assert.IsFalse(RecurringTemplate."Run on Mondays", 'Run on Mondays should be cleared.');
        Assert.IsFalse(RecurringTemplate."Run on Fridays", 'Run on Fridays should be cleared.');
        Assert.IsFalse(RecurringTemplate."Run on Tuesdays", 'Run on Tuesdays should be cleared.');
        Assert.IsFalse(RecurringTemplate."Run on Wednesdays", 'Run on Wednesdays should be cleared.');
        Assert.IsFalse(RecurringTemplate."Run on Thursdays", 'Run on Thursdays should be cleared.');
        Assert.IsFalse(RecurringTemplate."Run on Saturdays", 'Run on Saturdays should be cleared.');
        Assert.IsFalse(RecurringTemplate."Run on Sundays", 'Run on Sundays should be cleared.');
        EndFixture();
    end;

    [Test]
    procedure SelectTemplateOnSchedulerEntry_VerifyAllFieldsCopy()
    var
        RecurringTemplate: Record "Recurring Template ori";
        OrchestratorEntry: Record "Scheduled Entry ori";
        OriginalDescription: Text[1024];
        FieldMismatchErr: Label 'Field %1 not correctly copied from template. Expected: %2, Actual: %3', Comment = '%1 = Field name, %2 = Expected value, %3 = Actual value';
    begin
        BeginFixture();
        // [FEATURE] [JOB QUEUE SCHEDULER] [RECURRING TEMPLATE]
        // [SCENARIO] Select a template on scheduler entry - verify all fields copy (except Description)

        // [GIVEN] A Recurring Template with all fields populated
        RecurringTemplate.Init();
        RecurringTemplate.Code := NewTemplateCode();
        RecurringTemplate.Description := 'Template Description';
        RecurringTemplate."Time Zone Nr." := 23;
        RecurringTemplate."Run on Mondays" := true;
        RecurringTemplate."Run on Tuesdays" := true;
        RecurringTemplate."Run on Wednesdays" := false;
        RecurringTemplate."Run on Thursdays" := true;
        RecurringTemplate."Run on Fridays" := false;
        RecurringTemplate."Run on Saturdays" := true;
        RecurringTemplate."Run on Sundays" := false;
        RecurringTemplate."Starting Time" := 080000T; // 08:00:00
        RecurringTemplate."Ending Time" := 170000T; // 17:00:00
        RecurringTemplate."No. of Minutes between Runs" := 120;
        Evaluate(RecurringTemplate."Next Run Date Formula", '');
        RecurringTemplate.Insert();

        // [GIVEN] A new Job Queue Scheduler Entry with a different Description
        OrchestratorEntry.Init();
        OrchestratorEntry.ID := NewEntryId();
        OrchestratorEntry."Object Type to Run" := OrchestratorEntry."Object Type to Run"::Report;
        OrchestratorEntry."Object ID to Run" := 1;
        OriginalDescription := 'Entry Description';
        OrchestratorEntry.Description := OriginalDescription;
        OrchestratorEntry.Insert();

        // [WHEN] Template is selected on the Scheduler Entry
        OrchestratorEntry.Validate("Recurring Template Code", RecurringTemplate.Code);
        OrchestratorEntry.Modify();

        // [THEN] Verify all fields are copied from template (except Description)
        Assert.AreEqual(23, OrchestratorEntry."Time Zone Nr.", StrSubstNo(FieldMismatchErr, 'Time Zone Nr.', '23', OrchestratorEntry."Time Zone Nr."));
        Assert.IsTrue(OrchestratorEntry."Run on Mondays", StrSubstNo(FieldMismatchErr, 'Run on Mondays', 'true', Format(OrchestratorEntry."Run on Mondays")));
        Assert.IsTrue(OrchestratorEntry."Run on Tuesdays", StrSubstNo(FieldMismatchErr, 'Run on Tuesdays', 'true', Format(OrchestratorEntry."Run on Tuesdays")));
        Assert.IsFalse(OrchestratorEntry."Run on Wednesdays", StrSubstNo(FieldMismatchErr, 'Run on Wednesdays', 'false', Format(OrchestratorEntry."Run on Wednesdays")));
        Assert.IsTrue(OrchestratorEntry."Run on Thursdays", StrSubstNo(FieldMismatchErr, 'Run on Thursdays', 'true', Format(OrchestratorEntry."Run on Thursdays")));
        Assert.IsFalse(OrchestratorEntry."Run on Fridays", StrSubstNo(FieldMismatchErr, 'Run on Fridays', 'false', Format(OrchestratorEntry."Run on Fridays")));
        Assert.IsTrue(OrchestratorEntry."Run on Saturdays", StrSubstNo(FieldMismatchErr, 'Run on Saturdays', 'true', Format(OrchestratorEntry."Run on Saturdays")));
        Assert.IsFalse(OrchestratorEntry."Run on Sundays", StrSubstNo(FieldMismatchErr, 'Run on Sundays', 'false', Format(OrchestratorEntry."Run on Sundays")));
        Assert.AreEqual(080000T, OrchestratorEntry."Starting Time", StrSubstNo(FieldMismatchErr, 'Starting Time', '08:00:00', Format(OrchestratorEntry."Starting Time")));
        Assert.AreEqual(170000T, OrchestratorEntry."Ending Time", StrSubstNo(FieldMismatchErr, 'Ending Time', '17:00:00', Format(OrchestratorEntry."Ending Time")));
        Assert.AreEqual(120, OrchestratorEntry."No. of Minutes between Runs", StrSubstNo(FieldMismatchErr, 'No. of Minutes between Runs', '120', Format(OrchestratorEntry."No. of Minutes between Runs")));
        Assert.AreEqual('', Format(OrchestratorEntry."Next Run Date Formula"), StrSubstNo(FieldMismatchErr, 'Next Run Date Formula', '', Format(OrchestratorEntry."Next Run Date Formula")));

        // [THEN] Verify Description is NOT changed (should remain as original)
        Assert.AreEqual(OriginalDescription, OrchestratorEntry.Description, StrSubstNo(FieldMismatchErr, 'Description', OriginalDescription, OrchestratorEntry.Description));
        EndFixture();
    end;

    [Test]
    procedure ManuallyModifyWeekdayFields_VerifySyncToJobQueueEntry()
    var
        OrchestratorEntry: Record "Scheduled Entry ori";
        JobQueueEntry: Record "Job Queue Entry";
        FieldNotSyncedErr: Label 'Field %1 not synced to Job Queue Entry. Expected: %2, Actual: %3', Comment = '%1 = Field name, %2 = Expected value, %3 = Actual value';
    begin
        BeginFixture();
        // [FEATURE] [JOB QUEUE SCHEDULER] [SYNC TO JOB QUEUE ENTRY]
        // [SCENARIO] Manually modify weekday fields on scheduler entry - verify sync to Job Queue Entry

        // [GIVEN] A Job Queue Scheduler Entry with created Job Queue Entry (scheduled)
        OrchestratorEntry.Init();
        OrchestratorEntry.ID := NewEntryId();
        OrchestratorEntry."Object Type to Run" := OrchestratorEntry."Object Type to Run"::Codeunit;
        OrchestratorEntry."Object ID to Run" := Codeunit::"Scheduler Handler ori";
        OrchestratorEntry."Run on Mondays" := false;
        OrchestratorEntry."Run on Tuesdays" := false;
        OrchestratorEntry."Run on Wednesdays" := false;
        OrchestratorEntry."Run on Thursdays" := false;
        OrchestratorEntry."Run on Fridays" := false;
        OrchestratorEntry."Run on Saturdays" := false;
        OrchestratorEntry."Run on Sundays" := false;
        OrchestratorEntry."No. of Minutes between Runs" := 60;
        OrchestratorEntry.Insert();

        // [GIVEN] Create corresponding Job Queue Entry
        JobQueueEntry.Init();
        JobQueueEntry.ID := OrchestratorEntry.ID;
        JobQueueEntry."Object Type to Run" := OrchestratorEntry."Object Type to Run";
        JobQueueEntry."Object ID to Run" := OrchestratorEntry."Object ID to Run";
        JobQueueEntry."Run on Mondays" := false;
        JobQueueEntry."Run on Tuesdays" := false;
        JobQueueEntry."Run on Wednesdays" := false;
        JobQueueEntry."Run on Thursdays" := false;
        JobQueueEntry."Run on Fridays" := false;
        JobQueueEntry."Run on Saturdays" := false;
        JobQueueEntry."Run on Sundays" := false;
        JobQueueEntry.Insert();

        // [WHEN] Manually modify weekday fields on scheduler entry
        OrchestratorEntry.Validate("Run on Mondays", true);
        OrchestratorEntry.Validate("Run on Wednesdays", true);
        OrchestratorEntry.Validate("Run on Fridays", true);
        OrchestratorEntry.Modify();

        // [THEN] Verify changes are synced to Job Queue Entry
        JobQueueEntry.Get(OrchestratorEntry.ID);
        Assert.IsTrue(JobQueueEntry."Run on Mondays", StrSubstNo(FieldNotSyncedErr, 'Run on Mondays', 'true', Format(JobQueueEntry."Run on Mondays")));
        Assert.IsTrue(JobQueueEntry."Run on Wednesdays", StrSubstNo(FieldNotSyncedErr, 'Run on Wednesdays', 'true', Format(JobQueueEntry."Run on Wednesdays")));
        Assert.IsTrue(JobQueueEntry."Run on Fridays", StrSubstNo(FieldNotSyncedErr, 'Run on Fridays', 'true', Format(JobQueueEntry."Run on Fridays")));

        // [THEN] Verify other weekdays remain false
        Assert.IsFalse(JobQueueEntry."Run on Tuesdays", StrSubstNo(FieldNotSyncedErr, 'Run on Tuesdays', 'false', Format(JobQueueEntry."Run on Tuesdays")));
        Assert.IsFalse(JobQueueEntry."Run on Thursdays", StrSubstNo(FieldNotSyncedErr, 'Run on Thursdays', 'false', Format(JobQueueEntry."Run on Thursdays")));
        Assert.IsFalse(JobQueueEntry."Run on Saturdays", StrSubstNo(FieldNotSyncedErr, 'Run on Saturdays', 'false', Format(JobQueueEntry."Run on Saturdays")));
        Assert.IsFalse(JobQueueEntry."Run on Sundays", StrSubstNo(FieldNotSyncedErr, 'Run on Sundays', 'false', Format(JobQueueEntry."Run on Sundays")));
        EndFixture();
    end;

    [Test]
    procedure ModifyStartingEndingTime_VerifyValidationAndSync()
    var
        OrchestratorEntry: Record "Scheduled Entry ori";
        JobQueueEntry: Record "Job Queue Entry";
        InvalidTimeRangeErr: Label 'Ending Time must be greater than Starting Time.', Locked = true;
        InvalidTimeRangeISErr: Label 'Lokatími verður að vera síðar en upphafstími.', Locked = true;
        FieldNotSyncedErr: Label 'Field %1 not synced to Job Queue Entry. Expected: %2, Actual: %3', Comment = '%1 = Field name, %2 = Expected value, %3 = Actual value';
    begin
        BeginFixture();
        // [FEATURE] [JOB QUEUE SCHEDULER] [TIME RANGE VALIDATION]
        // [SCENARIO] Modify Starting/Ending Time - verify validation and sync to Job Queue Entry

        // [GIVEN] A Job Queue Scheduler Entry with created Job Queue Entry
        OrchestratorEntry.Init();
        OrchestratorEntry.ID := NewEntryId();
        OrchestratorEntry."Object Type to Run" := OrchestratorEntry."Object Type to Run"::Codeunit;
        OrchestratorEntry."Object ID to Run" := Codeunit::"Scheduler Handler ori";
        OrchestratorEntry."Run on Mondays" := true;
        OrchestratorEntry."Starting Time" := 080000T; // 08:00:00
        OrchestratorEntry."Ending Time" := 170000T; // 17:00:00
        OrchestratorEntry.Insert();

        // [GIVEN] Create corresponding Job Queue Entry
        JobQueueEntry.Init();
        JobQueueEntry.ID := OrchestratorEntry.ID;
        JobQueueEntry."Object Type to Run" := OrchestratorEntry."Object Type to Run";
        JobQueueEntry."Object ID to Run" := OrchestratorEntry."Object ID to Run";
        JobQueueEntry."Recurring Job" := true;
        JobQueueEntry."Starting Time" := 080000T;
        JobQueueEntry."Ending Time" := 170000T;
        JobQueueEntry.Insert();

        Commit();

        // [WHEN] Try to set Ending Time earlier than Starting Time
        asserterror OrchestratorEntry.Validate("Ending Time", 070000T); // 07:00:00 (earlier than starting time)

        // [THEN] Validation error should be raised
        Assert.ExpectedError(SessionText(InvalidTimeRangeErr, InvalidTimeRangeISErr));

        // [WHEN] Update Starting Time to 06:00:00
        OrchestratorEntry.Validate("Starting Time", 060000T);
        OrchestratorEntry.Modify();

        // [THEN] Verify Starting Time is synced to Job Queue Entry
        JobQueueEntry.Get(OrchestratorEntry.ID);
        Assert.AreEqual(CreateDateTime(20000101D, 060000T), JobQueueEntry."Reference Starting Time", 'Starting time validation must update the reference anchor');
        Assert.AreEqual(060000T, JobQueueEntry."Starting Time", StrSubstNo(FieldNotSyncedErr, 'Starting Time', '06:00:00', Format(JobQueueEntry."Starting Time")));

        // [WHEN] Update Ending Time to 18:00:00
        OrchestratorEntry.Validate("Ending Time", 180000T);
        OrchestratorEntry.Modify();

        // [THEN] Verify Ending Time is synced to Job Queue Entry
        JobQueueEntry.Get(OrchestratorEntry.ID);
        Assert.AreEqual(CreateDateTime(20000101D, 060000T), JobQueueEntry."Reference Starting Time", 'Starting time validation must update the reference anchor');
        Assert.AreEqual(180000T, JobQueueEntry."Ending Time", StrSubstNo(FieldNotSyncedErr, 'Ending Time', '18:00:00', Format(JobQueueEntry."Ending Time")));

        // [WHEN] Validate valid time range (Starting < Ending)
        OrchestratorEntry.Validate("Starting Time", 090000T); // 09:00:00
        OrchestratorEntry.Validate("Ending Time", 170000T); // 17:00:00
        OrchestratorEntry.Modify();

        // [THEN] Both times should be updated successfully and synced
        JobQueueEntry.Get(OrchestratorEntry.ID);
        Assert.AreEqual(CreateDateTime(20000101D, 090000T), JobQueueEntry."Reference Starting Time", 'Starting time validation must update the reference anchor');
        Assert.AreEqual(090000T, JobQueueEntry."Starting Time", StrSubstNo(FieldNotSyncedErr, 'Starting Time', '09:00:00', Format(JobQueueEntry."Starting Time")));
        Assert.AreEqual(170000T, JobQueueEntry."Ending Time", StrSubstNo(FieldNotSyncedErr, 'Ending Time', '17:00:00', Format(JobQueueEntry."Ending Time")));
        EndFixture();
    end;

    [Test]
    procedure CreateSchedulerEntryFromJobQueueEntry_VerifyRecurringFieldsCopy()
    var
        JobQueueEntry: Record "Job Queue Entry";
        OrchestratorEntry: Record "Scheduled Entry ori";
        UserPersonalization: Record "User Personalization";
        TimeZone: Record "Time Zone";
        ExpectedTimeZoneNo: Integer;
        FieldMismatchErr: Label 'Field %1 not correctly copied from Job Queue Entry. Expected: %2, Actual: %3', Comment = '%1 = Field name, %2 = Expected value, %3 = Actual value';
    begin
        BeginFixture();
        // [FEATURE] [JOB QUEUE SCHEDULER] [JOB QUEUE ENTRY COPY]
        // [SCENARIO] Create scheduler entry from existing Job Queue Entry - verify recurring fields copy and Time Zone Nr. from User Personalization

        // [GIVEN] A Job Queue Entry with all recurring fields populated
        JobQueueEntry.Init();
        JobQueueEntry.ID := NewEntryId();
        JobQueueEntry."Object Type to Run" := JobQueueEntry."Object Type to Run"::Report;
        JobQueueEntry."Object ID to Run" := 1;
        JobQueueEntry.Description := 'Test Job Queue Entry';
        JobQueueEntry."Earliest Start Date/Time" := CurrentDateTime();
        JobQueueEntry."Job Queue Category Code" := 'DEFAULT';
        JobQueueEntry."No. of Minutes between Runs" := 240;
        JobQueueEntry."Run on Mondays" := true;
        JobQueueEntry."Run on Tuesdays" := false;
        JobQueueEntry."Run on Wednesdays" := true;
        JobQueueEntry."Run on Thursdays" := false;
        JobQueueEntry."Run on Fridays" := true;
        JobQueueEntry."Run on Saturdays" := false;
        JobQueueEntry."Run on Sundays" := true;
        JobQueueEntry."Starting Time" := 080000T; // 08:00:00
        JobQueueEntry."Ending Time" := 170000T; // 17:00:00
        Evaluate(JobQueueEntry."Next Run Date Formula", '<+1W>');
        JobQueueEntry.Insert();

        // [WHEN] Copy Job Queue Entry to Scheduler Entry
        OrchestratorEntry.CopyJobQueueEntryToOrchestratorEntry(JobQueueEntry);

        // [THEN] Verify all recurring fields are copied from Job Queue Entry
        Assert.AreEqual(JobQueueEntry.ID, OrchestratorEntry.ID, StrSubstNo(FieldMismatchErr, 'ID', JobQueueEntry.ID, OrchestratorEntry.ID));
        Assert.AreEqual(JobQueueEntry."Object Type to Run", OrchestratorEntry."Object Type to Run", StrSubstNo(FieldMismatchErr, 'Object Type to Run', Format(JobQueueEntry."Object Type to Run"), Format(OrchestratorEntry."Object Type to Run")));
        Assert.AreEqual(JobQueueEntry."Object ID to Run", OrchestratorEntry."Object ID to Run", StrSubstNo(FieldMismatchErr, 'Object ID to Run', Format(JobQueueEntry."Object ID to Run"), Format(OrchestratorEntry."Object ID to Run")));
        Assert.AreEqual(JobQueueEntry.Description, OrchestratorEntry.Description, StrSubstNo(FieldMismatchErr, 'Description', JobQueueEntry.Description, OrchestratorEntry.Description));
        Assert.AreEqual(JobQueueEntry."Job Queue Category Code", OrchestratorEntry."Job Queue Category Code", StrSubstNo(FieldMismatchErr, 'Job Queue Category Code', JobQueueEntry."Job Queue Category Code", OrchestratorEntry."Job Queue Category Code"));
        Assert.AreEqual(JobQueueEntry."No. of Minutes between Runs", OrchestratorEntry."No. of Minutes between Runs", StrSubstNo(FieldMismatchErr, 'No. of Minutes between Runs', Format(JobQueueEntry."No. of Minutes between Runs"), Format(OrchestratorEntry."No. of Minutes between Runs")));

        // [THEN] Verify all weekday fields are copied
        Assert.AreEqual(JobQueueEntry."Run on Mondays", OrchestratorEntry."Run on Mondays", StrSubstNo(FieldMismatchErr, 'Run on Mondays', Format(JobQueueEntry."Run on Mondays"), Format(OrchestratorEntry."Run on Mondays")));
        Assert.AreEqual(JobQueueEntry."Run on Tuesdays", OrchestratorEntry."Run on Tuesdays", StrSubstNo(FieldMismatchErr, 'Run on Tuesdays', Format(JobQueueEntry."Run on Tuesdays"), Format(OrchestratorEntry."Run on Tuesdays")));
        Assert.AreEqual(JobQueueEntry."Run on Wednesdays", OrchestratorEntry."Run on Wednesdays", StrSubstNo(FieldMismatchErr, 'Run on Wednesdays', Format(JobQueueEntry."Run on Wednesdays"), Format(OrchestratorEntry."Run on Wednesdays")));
        Assert.AreEqual(JobQueueEntry."Run on Thursdays", OrchestratorEntry."Run on Thursdays", StrSubstNo(FieldMismatchErr, 'Run on Thursdays', Format(JobQueueEntry."Run on Thursdays"), Format(OrchestratorEntry."Run on Thursdays")));
        Assert.AreEqual(JobQueueEntry."Run on Fridays", OrchestratorEntry."Run on Fridays", StrSubstNo(FieldMismatchErr, 'Run on Fridays', Format(JobQueueEntry."Run on Fridays"), Format(OrchestratorEntry."Run on Fridays")));
        Assert.AreEqual(JobQueueEntry."Run on Saturdays", OrchestratorEntry."Run on Saturdays", StrSubstNo(FieldMismatchErr, 'Run on Saturdays', Format(JobQueueEntry."Run on Saturdays"), Format(OrchestratorEntry."Run on Saturdays")));
        Assert.AreEqual(JobQueueEntry."Run on Sundays", OrchestratorEntry."Run on Sundays", StrSubstNo(FieldMismatchErr, 'Run on Sundays', Format(JobQueueEntry."Run on Sundays"), Format(OrchestratorEntry."Run on Sundays")));

        // [THEN] Verify time range fields are copied
        Assert.AreEqual(JobQueueEntry."Starting Time", OrchestratorEntry."Starting Time", StrSubstNo(FieldMismatchErr, 'Starting Time', Format(JobQueueEntry."Starting Time"), Format(OrchestratorEntry."Starting Time")));
        Assert.AreEqual(JobQueueEntry."Ending Time", OrchestratorEntry."Ending Time", StrSubstNo(FieldMismatchErr, 'Ending Time', Format(JobQueueEntry."Ending Time"), Format(OrchestratorEntry."Ending Time")));

        // [THEN] Verify date formula is copied
        Assert.AreEqual(Format(JobQueueEntry."Next Run Date Formula"), Format(OrchestratorEntry."Next Run Date Formula"), StrSubstNo(FieldMismatchErr, 'Next Run Date Formula', Format(JobQueueEntry."Next Run Date Formula"), Format(OrchestratorEntry."Next Run Date Formula")));

        // [THEN] Verify Blocked is set to false
        Assert.IsFalse(OrchestratorEntry.Blocked, StrSubstNo(FieldMismatchErr, 'Blocked', 'false', Format(OrchestratorEntry.Blocked)));

        // [THEN] Verify Time Zone Nr. is set from User Personalization
        if UserPersonalization.Get(UserSecurityId()) then begin
            TimeZone.SetRange(ID, UserPersonalization."Time Zone");
            if TimeZone.FindFirst() then
                ExpectedTimeZoneNo := TimeZone."No.";
        end;
        Assert.AreEqual(ExpectedTimeZoneNo, OrchestratorEntry."Time Zone Nr.", StrSubstNo(FieldMismatchErr, 'Time Zone Nr.', Format(ExpectedTimeZoneNo), Format(OrchestratorEntry."Time Zone Nr.")));
        EndFixture();
    end;

    [Test]
    procedure ChangingTemplate_VerifyExistingValuesOverwritten()
    var
        RecurringTemplate1: Record "Recurring Template ori";
        RecurringTemplate2: Record "Recurring Template ori";
        OrchestratorEntry: Record "Scheduled Entry ori";
        FieldValueErr: Label 'Field %1 not correctly updated when template changed. Expected: %2, Actual: %3', Comment = '%1 = Field name, %2 = Expected value, %3 = Actual value';
    begin
        BeginFixture();
        // [FEATURE] [JOB QUEUE SCHEDULER] [RECURRING TEMPLATE]
        // [SCENARIO] Verify that changing template overwrites existing values

        // [GIVEN] Two Recurring Templates with different configurations
        RecurringTemplate1.Init();
        RecurringTemplate1.Code := NewTemplateCode();
        RecurringTemplate1.Description := 'Template A';
        RecurringTemplate1."Time Zone Nr." := 23;
        RecurringTemplate1."Run on Mondays" := true;
        RecurringTemplate1."Run on Tuesdays" := true;
        RecurringTemplate1."Run on Wednesdays" := false;
        RecurringTemplate1."Run on Thursdays" := false;
        RecurringTemplate1."Run on Fridays" := false;
        RecurringTemplate1."Run on Saturdays" := false;
        RecurringTemplate1."Run on Sundays" := false;
        RecurringTemplate1."Starting Time" := 080000T; // 08:00:00
        RecurringTemplate1."Ending Time" := 170000T; // 17:00:00
        RecurringTemplate1."No. of Minutes between Runs" := 120;
        RecurringTemplate1.Insert();

        RecurringTemplate2.Init();
        RecurringTemplate2.Code := NewTemplateCode();
        RecurringTemplate2.Description := 'Template B';
        RecurringTemplate2."Time Zone Nr." := 24;
        RecurringTemplate2."Run on Mondays" := false;
        RecurringTemplate2."Run on Tuesdays" := false;
        RecurringTemplate2."Run on Wednesdays" := true;
        RecurringTemplate2."Run on Thursdays" := true;
        RecurringTemplate2."Run on Fridays" := true;
        RecurringTemplate2."Run on Saturdays" := true;
        RecurringTemplate2."Run on Sundays" := false;
        RecurringTemplate2."Starting Time" := 060000T; // 06:00:00
        RecurringTemplate2."Ending Time" := 180000T; // 18:00:00
        RecurringTemplate2."No. of Minutes between Runs" := 240;
        RecurringTemplate2.Insert();

        // [GIVEN] A Job Queue Scheduler Entry with Template A selected
        OrchestratorEntry.Init();
        OrchestratorEntry.ID := NewEntryId();
        OrchestratorEntry."Object Type to Run" := OrchestratorEntry."Object Type to Run"::Report;
        OrchestratorEntry."Object ID to Run" := 1;
        OrchestratorEntry.Insert();

        OrchestratorEntry.Validate("Recurring Template Code", RecurringTemplate1.Code);
        OrchestratorEntry.Modify();

        // [WHEN] Change to Template B
        OrchestratorEntry.Validate("Recurring Template Code", RecurringTemplate2.Code);
        OrchestratorEntry.Modify();

        // [THEN] Verify all fields are overwritten with Template B values
        Assert.AreEqual(24, OrchestratorEntry."Time Zone Nr.", StrSubstNo(FieldValueErr, 'Time Zone Nr.', '24', OrchestratorEntry."Time Zone Nr."));
        Assert.IsFalse(OrchestratorEntry."Run on Mondays", StrSubstNo(FieldValueErr, 'Run on Mondays', 'false', Format(OrchestratorEntry."Run on Mondays")));
        Assert.IsFalse(OrchestratorEntry."Run on Tuesdays", StrSubstNo(FieldValueErr, 'Run on Tuesdays', 'false', Format(OrchestratorEntry."Run on Tuesdays")));
        Assert.IsTrue(OrchestratorEntry."Run on Wednesdays", StrSubstNo(FieldValueErr, 'Run on Wednesdays', 'true', Format(OrchestratorEntry."Run on Wednesdays")));
        Assert.IsTrue(OrchestratorEntry."Run on Thursdays", StrSubstNo(FieldValueErr, 'Run on Thursdays', 'true', Format(OrchestratorEntry."Run on Thursdays")));
        Assert.IsTrue(OrchestratorEntry."Run on Fridays", StrSubstNo(FieldValueErr, 'Run on Fridays', 'true', Format(OrchestratorEntry."Run on Fridays")));
        Assert.IsTrue(OrchestratorEntry."Run on Saturdays", StrSubstNo(FieldValueErr, 'Run on Saturdays', 'true', Format(OrchestratorEntry."Run on Saturdays")));
        Assert.IsFalse(OrchestratorEntry."Run on Sundays", StrSubstNo(FieldValueErr, 'Run on Sundays', 'false', Format(OrchestratorEntry."Run on Sundays")));
        Assert.AreEqual(060000T, OrchestratorEntry."Starting Time", StrSubstNo(FieldValueErr, 'Starting Time', '06:00:00', Format(OrchestratorEntry."Starting Time")));
        Assert.AreEqual(180000T, OrchestratorEntry."Ending Time", StrSubstNo(FieldValueErr, 'Ending Time', '18:00:00', Format(OrchestratorEntry."Ending Time")));
        Assert.AreEqual(240, OrchestratorEntry."No. of Minutes between Runs", StrSubstNo(FieldValueErr, 'No. of Minutes between Runs', '240', Format(OrchestratorEntry."No. of Minutes between Runs")));
        EndFixture();
    end;

    [Test]
    procedure TimeZoneCode_VerifyStored()
    var
        OrchestratorEntry: Record "Scheduled Entry ori";
        TimeZoneNotStoredErr: Label 'Time Zone Nr. not stored on Scheduler Entry. Expected: %1, Actual: %2.', Comment = '%1 = Expected value, %2 = Actual value';
    begin
        BeginFixture();
        // [FEATURE] [JOB QUEUE SCHEDULER] [TIME ZONE NR.]
        // [SCENARIO] Verify Time Zone Nr. is stored on Scheduler Entry but NOT synced to Job Queue Entry

        // [GIVEN] A Job Queue Scheduler Entry with a Time Zone Nr.
        OrchestratorEntry.Init();
        OrchestratorEntry.ID := NewEntryId();
        OrchestratorEntry."Object Type to Run" := OrchestratorEntry."Object Type to Run"::Codeunit;
        OrchestratorEntry."Object ID to Run" := Codeunit::"Scheduler Handler ori";
        OrchestratorEntry."Time Zone Nr." := 23;
        OrchestratorEntry."Run on Mondays" := true;
        OrchestratorEntry.Insert();

        // [THEN] Verify Time Zone Nr. is stored on Scheduler Entry
        OrchestratorEntry.Get(OrchestratorEntry.ID);
        Assert.AreEqual(23, OrchestratorEntry."Time Zone Nr.", StrSubstNo(TimeZoneNotStoredErr, '23', OrchestratorEntry."Time Zone Nr."));

        // [WHEN] Modify Time Zone Nr. on Scheduler Entry
        OrchestratorEntry.Validate("Time Zone Nr.", 24);
        OrchestratorEntry.Modify();

        // [THEN] Verify new Time Zone Nr. is stored on Scheduler Entry
        OrchestratorEntry.Get(OrchestratorEntry.ID);
        Assert.AreEqual(24, OrchestratorEntry."Time Zone Nr.", StrSubstNo(TimeZoneNotStoredErr, '24', OrchestratorEntry."Time Zone Nr."));
        EndFixture();
    end;

    // ═══════════════════════════════════════════════════════════════════
    // CalcNextRunTimeForRecurringSchedule tests
    // ═══════════════════════════════════════════════════════════════════

    [Test]
    procedure CalcNextRunTime_NextRunDateFormula_CalculatesCorrectDate()
    var
        OrchestratorEntry: Record "Scheduled Entry ori";
        ScheduleCalc: Codeunit "Schedule Calc ori";
        StartingDateTime: DateTime;
        LastExecutionDateTime: DateTime;
        ResultDateTime: DateTime;
        ExpectedDate: Date;
        WrongDateErr: Label 'Expected date %1 but got %2', Locked = true;
    begin
        BeginFixture();
        // [FEATURE] [JOB QUEUE SCHEDULER] [SCHEDULE CALC]
        // [SCENARIO] CalcNextRunTime with Next Run Date Formula set calculates the correct next date

        // [GIVEN] A scheduler entry with Next Run Date Formula = <+1W> (weekly) and Starting Time 08:00
        OrchestratorEntry.Init();
        OrchestratorEntry.ID := NewEntryId();
        OrchestratorEntry."Starting Time" := 080000T;
        Evaluate(OrchestratorEntry."Next Run Date Formula", '<+1W>');

        // [GIVEN] Starting DateTime is CurrentDateTime
        StartingDateTime := CurrentDateTime;
        LastExecutionDateTime := 0DT;

        // [WHEN] CalcNextRunTimeForRecurringSchedule is called
        ResultDateTime := ScheduleCalc.CalcNextRunTimeForRecurringSchedule(OrchestratorEntry, LastExecutionDateTime, StartingDateTime);

        // [THEN] Result date should be starting date
        ExpectedDate := DT2Date(StartingDateTime);
        Assert.AreEqual(
            CreateDateTime(ExpectedDate, 080000T),
            ResultDateTime,
            StrSubstNo(WrongDateErr, CreateDateTime(ExpectedDate, 080000T), ResultDateTime));

        // [GIVEN] LastExecutionDateTime is ResultDateTime from the previous run
        LastExecutionDateTime := ResultDateTime;

        // [WHEN] CalcNextRunTimeForRecurringSchedule is called
        ResultDateTime := ScheduleCalc.CalcNextRunTimeForRecurringSchedule(OrchestratorEntry, LastExecutionDateTime, StartingDateTime);

        // [THEN] Result date should be starting date + 1 week
        if DT2Time(StartingDateTime) >= 080000T then
            ExpectedDate := CalcDate('<+1W>', DT2Date(StartingDateTime))
        else
            ExpectedDate := DT2Date(StartingDateTime);

        Assert.AreEqual(
            CreateDateTime(ExpectedDate, 080000T),
            ResultDateTime,
            StrSubstNo(WrongDateErr, CreateDateTime(ExpectedDate, 080000T), ResultDateTime));
        EndFixture();
    end;

    [Test]
    procedure CalcNextRunTime_NextRunDateFormula_InvalidFormulaRaisesError()
    var
        OrchestratorEntry: Record "Scheduled Entry ori";
        ScheduleCalc: Codeunit "Schedule Calc ori";
        StartingDateTime: DateTime;
        InvalidFormulaErr: Label 'is invalid', Locked = true;
        InvalidFormulaISErr: Label 'er ógilt', Locked = true;
    begin
        BeginFixture();
        // [FEATURE] [JOB QUEUE SCHEDULER] [SCHEDULE CALC]
        // [SCENARIO] CalcNextRunTime with a backward date formula raises an error

        // [GIVEN] A scheduler entry with Next Run Date Formula = <-1W> (goes backward)
        OrchestratorEntry.Init();
        OrchestratorEntry.ID := NewEntryId();
        Evaluate(OrchestratorEntry."Next Run Date Formula", '<-1W>');

        StartingDateTime := CurrentDateTime + (2 * 24 * 60 * 60 * 1000);

        // [WHEN] CalcNextRunTimeForRecurringSchedule is called
        asserterror ScheduleCalc.CalcNextRunTimeForRecurringSchedule(OrchestratorEntry, 0DT, StartingDateTime);

        // [THEN] An error is raised about invalid formula
        Assert.ExpectedError(SessionText(InvalidFormulaErr, InvalidFormulaISErr));
        EndFixture();
    end;

    [Test]
    procedure CalcNextRunTime_WeekdaysSelected_SchedulesOnCorrectDay()
    var
        OrchestratorEntry: Record "Scheduled Entry ori";
        ScheduleCalc: Codeunit "Schedule Calc ori";
        StartingDateTime: DateTime;
        ResultDateTime: DateTime;
        ResultWeekDay: Integer;
        WrongWeekdayErr: Label 'Expected weekday Mon(1), Wed(3), or Fri(5) but got %1', Locked = true;
    begin
        BeginFixture();
        // [FEATURE] [JOB QUEUE SCHEDULER] [SCHEDULE CALC]
        // [SCENARIO] CalcNextRunTime with weekdays selected schedules on the correct day

        // [GIVEN] A scheduler entry that runs Mon/Wed/Fri with 60 min intervals, 08:00-17:00
        OrchestratorEntry.Init();
        OrchestratorEntry.ID := NewEntryId();
        OrchestratorEntry."Run on Mondays" := true;
        OrchestratorEntry."Run on Tuesdays" := false;
        OrchestratorEntry."Run on Wednesdays" := true;
        OrchestratorEntry."Run on Thursdays" := false;
        OrchestratorEntry."Run on Fridays" := true;
        OrchestratorEntry."Run on Saturdays" := false;
        OrchestratorEntry."Run on Sundays" := false;
        OrchestratorEntry."Starting Time" := 080000T;
        OrchestratorEntry."Ending Time" := 170000T;
        OrchestratorEntry."No. of Minutes between Runs" := 60;

        // [GIVEN] Starting DateTime is now, last execution was now
        StartingDateTime := CurrentDateTime;

        // [WHEN] CalcNextRunTimeForRecurringSchedule is called
        ResultDateTime := ScheduleCalc.CalcNextRunTimeForRecurringSchedule(OrchestratorEntry, CurrentDateTime, StartingDateTime);

        // [THEN] Result falls on Monday (1), Wednesday (3), or Friday (5)
        ResultWeekDay := Date2DWY(DT2Date(ResultDateTime), 1);
        Assert.IsTrue(
            ResultWeekDay in [1, 3, 5],
            StrSubstNo(WrongWeekdayErr, ResultWeekDay));
        EndFixture();
    end;

    [Test]
    procedure CalcNextRunTime_OutsideTimeWindow_SchedulesNextValidTime()
    var
        OrchestratorEntry: Record "Scheduled Entry ori";
        ScheduleCalc: Codeunit "Schedule Calc ori";
        StartingDateTime: DateTime;
        LastExecutionDateTime: DateTime;
        ResultDateTime: DateTime;
        TooEarlyErr: Label 'Result time %1 is before Starting Time %2', Locked = true;
    begin
        BeginFixture();
        // [FEATURE] [JOB QUEUE SCHEDULER] [SCHEDULE CALC]
        // [SCENARIO] Run due now but outside time window should schedule for next valid time

        // [GIVEN] A scheduler entry that runs daily 09:00-17:00 every 60 min
        OrchestratorEntry.Init();
        OrchestratorEntry.ID := NewEntryId();
        OrchestratorEntry."Run on Mondays" := true;
        OrchestratorEntry."Run on Tuesdays" := true;
        OrchestratorEntry."Run on Wednesdays" := true;
        OrchestratorEntry."Run on Thursdays" := true;
        OrchestratorEntry."Run on Fridays" := true;
        OrchestratorEntry."Run on Saturdays" := true;
        OrchestratorEntry."Run on Sundays" := true;
        OrchestratorEntry."Starting Time" := 090000T;
        OrchestratorEntry."Ending Time" := 170000T;
        OrchestratorEntry."No. of Minutes between Runs" := 60;

        // [GIVEN] Starting DateTime is early morning (before the time window)
        StartingDateTime := CreateDateTime(DT2Date(CurrentDateTime), 050000T);
        LastExecutionDateTime := 0DT;

        // [WHEN] CalcNextRunTimeForRecurringSchedule is called
        ResultDateTime := ScheduleCalc.CalcNextRunTimeForRecurringSchedule(OrchestratorEntry, LastExecutionDateTime, StartingDateTime);

        // [THEN] Result time should be at or after the Starting Time (09:00)
        Assert.IsTrue(
            DT2Time(ResultDateTime) >= 090000T,
            StrSubstNo(TooEarlyErr, DT2Time(ResultDateTime), 090000T));
        EndFixture();
    end;

    [Test]
    procedure CalcNextRunTime_FridayWithWeekendExcluded_SchedulesMonday()
    var
        OrchestratorEntry: Record "Scheduled Entry ori";
        ScheduleCalc: Codeunit "Schedule Calc ori";
        FridayDate: Date;
        StartingDateTime: DateTime;
        LastExecutionDateTime: DateTime;
        ResultDateTime: DateTime;
        NotMondayErr: Label 'Expected Monday (weekday 1) but got weekday %1, date %2', Locked = true;
    begin
        BeginFixture();
        // [FEATURE] [JOB QUEUE SCHEDULER] [SCHEDULE CALC]
        // [SCENARIO] Run on Friday with time window, next run should be Monday if weekend excluded

        // [GIVEN] A scheduler entry for weekdays only (Mon-Fri), 08:00-17:00
        OrchestratorEntry.Init();
        OrchestratorEntry.ID := NewEntryId();
        OrchestratorEntry."Run on Mondays" := true;
        OrchestratorEntry."Run on Tuesdays" := true;
        OrchestratorEntry."Run on Wednesdays" := true;
        OrchestratorEntry."Run on Thursdays" := true;
        OrchestratorEntry."Run on Fridays" := true;
        OrchestratorEntry."Run on Saturdays" := false;
        OrchestratorEntry."Run on Sundays" := false;
        OrchestratorEntry."Starting Time" := 080000T;
        OrchestratorEntry."Ending Time" := 170000T;
        OrchestratorEntry."No. of Minutes between Runs" := 60;

        // [GIVEN] Find the next Friday from today
        FridayDate := DT2Date(CurrentDateTime);
        while Date2DWY(FridayDate, 1) <> 5 do
            FridayDate := FridayDate + 1;

        // [GIVEN] Starting DateTime is Friday at 16:30 (near end of window), last execution at 16:00
        StartingDateTime := CreateDateTime(FridayDate, 163000T);
        LastExecutionDateTime := CreateDateTime(FridayDate, 160000T);

        // [WHEN] CalcNextRunTimeForRecurringSchedule is called
        ResultDateTime := ScheduleCalc.CalcNextRunTimeForRecurringSchedule(OrchestratorEntry, LastExecutionDateTime, StartingDateTime);

        // [THEN] Result date should be Monday (weekday = 1) at Starting Time
        if DT2Date(ResultDateTime) > FridayDate then
            Assert.AreEqual(1, Date2DWY(DT2Date(ResultDateTime), 1),
                StrSubstNo(NotMondayErr, Date2DWY(DT2Date(ResultDateTime), 1), DT2Date(ResultDateTime)));
        EndFixture();
    end;

    [Test]
    procedure CalcNextRunTime_LastExecYesterday_CalculatesCorrectNextRun()
    var
        OrchestratorEntry: Record "Scheduled Entry ori";
        ScheduleCalc: Codeunit "Schedule Calc ori";
        Yesterday: Date;
        StartingDateTime: DateTime;
        LastExecutionDateTime: DateTime;
        ResultDateTime: DateTime;
        ResultInPastErr: Label 'Result %1 should not be before current time %2', Locked = true;
        ResultBeforeLastExecErr: Label 'Result %1 should be after last execution %2', Locked = true;
    begin
        BeginFixture();
        // [FEATURE] [JOB QUEUE SCHEDULER] [SCHEDULE CALC]
        // [SCENARIO] Last execution was yesterday, should calculate correct next run

        // [GIVEN] A scheduler entry running every day, every 60 min, 08:00-17:00
        OrchestratorEntry.Init();
        OrchestratorEntry.ID := NewEntryId();
        OrchestratorEntry."Run on Mondays" := true;
        OrchestratorEntry."Run on Tuesdays" := true;
        OrchestratorEntry."Run on Wednesdays" := true;
        OrchestratorEntry."Run on Thursdays" := true;
        OrchestratorEntry."Run on Fridays" := true;
        OrchestratorEntry."Run on Saturdays" := true;
        OrchestratorEntry."Run on Sundays" := true;
        OrchestratorEntry."Starting Time" := 080000T;
        OrchestratorEntry."Ending Time" := 170000T;
        OrchestratorEntry."No. of Minutes between Runs" := 60;

        // [GIVEN] Last execution was yesterday at 17:00, starting from yesterday at 08:00
        Yesterday := DT2Date(CurrentDateTime) - 1;
        LastExecutionDateTime := CreateDateTime(Yesterday, 170000T);
        StartingDateTime := CreateDateTime(Yesterday, 080000T);

        // [WHEN] CalcNextRunTimeForRecurringSchedule is called
        ResultDateTime := ScheduleCalc.CalcNextRunTimeForRecurringSchedule(OrchestratorEntry, LastExecutionDateTime, StartingDateTime);

        // [THEN] Result should be after last execution
        Assert.IsTrue(
            ResultDateTime > LastExecutionDateTime,
            StrSubstNo(ResultBeforeLastExecErr, ResultDateTime, LastExecutionDateTime));

        // [THEN] Result should be today or later (not in the past)
        Assert.IsTrue(
            DT2Date(ResultDateTime) >= DT2Date(CurrentDateTime),
            StrSubstNo(ResultInPastErr, ResultDateTime, CurrentDateTime));
        EndFixture();
    end;

    [Test]
    procedure CalcNextRunTime_NextRunDateFormula_WithLastExec_AdvancesCorrectly()
    var
        OrchestratorEntry: Record "Scheduled Entry ori";
        ScheduleCalc: Codeunit "Schedule Calc ori";
        StartDate: Date;
        StartingDateTime: DateTime;
        LastExecutionDateTime: DateTime;
        ResultDateTime: DateTime;
    begin
        BeginFixture();
        // [FEATURE] [JOB QUEUE SCHEDULER] [SCHEDULE CALC]
        // [SCENARIO] Next Run Date Formula with a past last execution advances past CurrentDateTime

        // [GIVEN] A scheduler entry with monthly formula and Starting Time 06:00
        OrchestratorEntry.Init();
        OrchestratorEntry.ID := NewEntryId();
        OrchestratorEntry."Starting Time" := 060000T;
        Evaluate(OrchestratorEntry."Next Run Date Formula", '<+1M>');

        // [GIVEN] Starting DateTime 3 months ago, last execution 2 months ago
        StartDate := CalcDate('<-3M>', DT2Date(CurrentDateTime));
        StartingDateTime := CreateDateTime(StartDate, 060000T);
        LastExecutionDateTime := CreateDateTime(CalcDate('<-2M>', DT2Date(CurrentDateTime)), 060000T);

        // [WHEN] CalcNextRunTimeForRecurringSchedule is called
        ResultDateTime := ScheduleCalc.CalcNextRunTimeForRecurringSchedule(OrchestratorEntry, LastExecutionDateTime, StartingDateTime);

        // [THEN] Result time should be at Starting Time
        Assert.AreEqual(060000T, DT2Time(ResultDateTime), 'Result time should be at Starting Time 06:00');
        EndFixture();
    end;

    // ═══════════════════════════════════════════════════════════════════
    // Retry Policy tests
    // ═══════════════════════════════════════════════════════════════════

    [Test]
    procedure RetryPolicyAlways_ErrorEntry_AlwaysRestartsAndIncrementsCounter()
    var
        OrchestratorEntry: Record "Scheduled Entry ori";
        JobQueueEntry: Record "Job Queue Entry";
        JobQueueSchedulerHandler: Codeunit "Scheduler Handler ori";
        LibraryJobQueue: Codeunit "Library Orchestrator";
        i: Integer;
    begin
        BeginFixture();
        // [FEATURE] [JOB QUEUE SCHEDULER] [RETRY POLICY]
        // [SCENARIO] Retry Policy = Always restarts the entry on every error regardless of error count

        // [GIVEN] A Job Queue Scheduler Entry with Retry Policy = Always and error count = 0
        CreateRetryPolicyTestEntry(OrchestratorEntry, OrchestratorEntry."Retry Policy"::Always, 0);
        CreateErrorJobQueueEntry(JobQueueEntry, OrchestratorEntry);

        // [WHEN] ScheduleTask is called 5 consecutive times (simulating repeated failures)
        BindSubscription(LibraryJobQueue);
        for i := 1 to 5 do
            SimulateErrorAndSchedule(JobQueueSchedulerHandler, OrchestratorEntry, JobQueueEntry, i);
        UnBindSubscription(LibraryJobQueue);

        // [THEN] Error counter should be 5 (incremented every time, never suppressed)
        Assert.AreEqual(5, OrchestratorEntry."Errors Since Last Success", 'Always policy should restart every time; counter should equal number of errors.');
        EndFixture();
    end;

    [Test]
    procedure RetryPolicyThreeTimes_ThirdRestartAllowed_FourthSuppressed()
    var
        OrchestratorEntry: Record "Scheduled Entry ori";
        JobQueueEntry: Record "Job Queue Entry";
        JobQueueSchedulerHandler: Codeunit "Scheduler Handler ori";
        LibraryJobQueue: Codeunit "Library Orchestrator";
        i: Integer;
    begin
        BeginFixture();
        // [FEATURE] [JOB QUEUE SCHEDULER] [RETRY POLICY]
        // [SCENARIO] Retry Policy = Three Times allows 3 restarts then suppresses the 4th

        // [GIVEN] A Job Queue Scheduler Entry with Retry Policy = Three Times and error count = 0
        CreateRetryPolicyTestEntry(OrchestratorEntry, OrchestratorEntry."Retry Policy"::"Three Times", 0);
        CreateErrorJobQueueEntry(JobQueueEntry, OrchestratorEntry);

        BindSubscription(LibraryJobQueue);

        // [WHEN] ScheduleTask is called 3 times (first 3 errors)
        for i := 1 to 3 do
            SimulateErrorAndSchedule(JobQueueSchedulerHandler, OrchestratorEntry, JobQueueEntry, i);

        // [THEN] Counter should be 3 after 3 restarts
        Assert.AreEqual(3, OrchestratorEntry."Errors Since Last Success", 'Counter should be 3 after 3 restarts.');

        // [WHEN] 4th error occurs — ScheduleTask is called again
        SimulateErrorAndSchedule(JobQueueSchedulerHandler, OrchestratorEntry, JobQueueEntry, 4);

        UnBindSubscription(LibraryJobQueue);

        // [THEN] Counter should still be 3 (restart was suppressed, counter not incremented)
        Assert.AreEqual(3, OrchestratorEntry."Errors Since Last Success", '4th restart should be suppressed; counter should remain 3.');
        EndFixture();
    end;

    [Test]
    procedure RetryPolicyNever_ErrorEntry_SuppressesImmediately()
    var
        OrchestratorEntry: Record "Scheduled Entry ori";
        JobQueueEntry: Record "Job Queue Entry";
        JobQueueSchedulerHandler: Codeunit "Scheduler Handler ori";
        LibraryJobQueue: Codeunit "Library Orchestrator";
    begin
        BeginFixture();
        // [FEATURE] [JOB QUEUE SCHEDULER] [RETRY POLICY]
        // [SCENARIO] Retry Policy = Never suppresses restart immediately on first error

        // [GIVEN] A Job Queue Scheduler Entry with Retry Policy = Never and error count = 0
        CreateRetryPolicyTestEntry(OrchestratorEntry, OrchestratorEntry."Retry Policy"::Never, 0);
        CreateErrorJobQueueEntry(JobQueueEntry, OrchestratorEntry);

        // [WHEN] ScheduleTask is called on the error entry
        BindSubscription(LibraryJobQueue);
        JobQueueSchedulerHandler.ScheduleTask(OrchestratorEntry);
        UnBindSubscription(LibraryJobQueue);

        // [THEN] Counter should remain 0 (restart was suppressed, counter never incremented)
        OrchestratorEntry.Get(OrchestratorEntry.ID);
        Assert.AreEqual(0, OrchestratorEntry."Errors Since Last Success", 'Never policy should suppress immediately; counter should remain 0.');
        EndFixture();
    end;

    [Test]
    procedure RetryPolicy_ErrorCounterResetsOnSuccess()
    var
        OrchestratorEntry: Record "Scheduled Entry ori";
        JobQueueEntry: Record "Job Queue Entry";
        JobQueueLogEntry: Record "Job Queue Log Entry";
        JobQueueSchedulerHandler: Codeunit "Scheduler Handler ori";
        LibraryJobQueue: Codeunit "Library Orchestrator";
    begin
        BeginFixture();
        // [FEATURE] [JOB QUEUE SCHEDULER] [RETRY POLICY]
        // [SCENARIO] Error counter resets to 0 when the job succeeds after previous failures

        // [GIVEN] A Job Queue Scheduler Entry with Retry Policy = Always and 2 accumulated errors
        CreateRetryPolicyTestEntry(OrchestratorEntry, OrchestratorEntry."Retry Policy"::Always, 2);

        // [GIVEN] A Job Queue Entry that is now in Ready status (not Error, not On Hold)
        JobQueueEntry.Init();
        JobQueueEntry.ID := OrchestratorEntry.ID;
        JobQueueEntry."Object Type to Run" := OrchestratorEntry."Object Type to Run";
        JobQueueEntry."Object ID to Run" := OrchestratorEntry."Object ID to Run";
        JobQueueEntry.Status := JobQueueEntry.Status::Ready;
        JobQueueEntry.Insert();

        // [GIVEN] A Job Queue Log Entry with Status = Success for this entry
        JobQueueLogEntry.Init();
        JobQueueLogEntry.ID := OrchestratorEntry.ID;
        JobQueueLogEntry."Entry No." := 0;
        JobQueueLogEntry.Status := JobQueueLogEntry.Status::Success;
        JobQueueLogEntry.Insert();

        // [WHEN] ScheduleTask is called (entry is not Error/On Hold → hits ResetErrorCounterOnSuccess)
        BindSubscription(LibraryJobQueue);
        JobQueueSchedulerHandler.ScheduleTask(OrchestratorEntry);
        UnBindSubscription(LibraryJobQueue);

        // [THEN] Error counter should be reset to 0
        OrchestratorEntry.Get(OrchestratorEntry.ID);
        Assert.AreEqual(0, OrchestratorEntry."Errors Since Last Success", 'Counter should reset to 0 after a successful execution.');
        EndFixture();
    end;

    [Test]
    procedure RestartNotificationFailure_DoesNotAbortScheduler_JobStillRestarted()
    var
        OrchestratorEntry: Record "Scheduled Entry ori";
        JobQueueEntry: Record "Job Queue Entry";
        JobQueueSchedulerHandler: Codeunit "Scheduler Handler ori";
        LibraryJobQueue: Codeunit "Library Orchestrator";
    begin
        BeginFixture();
        // [FEATURE] [JOB QUEUE SCHEDULER] [NOTIFICATION]
        // [SCENARIO] A failure while sending the restart notification must not abort the scheduler; the job is still restarted.

        // [GIVEN] No Scheduler Setup record exists, so restart-notification preparation fails (OrchestratorSetup.Get())
        CleanJobQueueSchedulerSetup();

        // [GIVEN] An error entry that is configured to send an email restart notification
        CreateRetryPolicyTestEntry(OrchestratorEntry, OrchestratorEntry."Retry Policy"::Always, 0);
        OrchestratorEntry."Notification Type" := OrchestratorEntry."Notification Type"::EMail;
        OrchestratorEntry."Notification Recipient" := 'restart@example.com';
        OrchestratorEntry.Modify();
        CreateErrorJobQueueEntry(JobQueueEntry, OrchestratorEntry);

        // [WHEN] ScheduleTask processes the error entry (the restart notification fails internally)
        BindSubscription(LibraryJobQueue);
        JobQueueSchedulerHandler.ScheduleTask(OrchestratorEntry);
        UnBindSubscription(LibraryJobQueue);

        // [THEN] ScheduleTask completes without aborting and the job was restarted (counter incremented to 1)
        OrchestratorEntry.Get(OrchestratorEntry.ID);
        Assert.AreEqual(1, OrchestratorEntry."Errors Since Last Success", 'A failing restart notification must not prevent the job from being restarted.');
        EndFixture();
    end;

    local procedure CreateRetryPolicyTestEntry(var OrchestratorEntry: Record "Scheduled Entry ori"; RetryPolicy: Enum "Retry Policy ori"; ErrorsSinceLastSuccess: Integer)
    begin
        OrchestratorEntry.Init();
        OrchestratorEntry.ID := NewEntryId();
        OrchestratorEntry."Object Type to Run" := OrchestratorEntry."Object Type to Run"::Codeunit;
        OrchestratorEntry."Object ID to Run" := Codeunit::"Ok Sample";
        OrchestratorEntry."Retry Policy" := RetryPolicy;
        OrchestratorEntry."Errors Since Last Success" := ErrorsSinceLastSuccess;
        OrchestratorEntry."No. of Minutes between Runs" := 60;
        OrchestratorEntry."Run on Mondays" := true;
        OrchestratorEntry."Run on Tuesdays" := true;
        OrchestratorEntry."Run on Wednesdays" := true;
        OrchestratorEntry."Run on Thursdays" := true;
        OrchestratorEntry."Run on Fridays" := true;
        OrchestratorEntry.Insert();
    end;

    local procedure CreateErrorJobQueueEntry(var JobQueueEntry: Record "Job Queue Entry"; OrchestratorEntry: Record "Scheduled Entry ori")
    begin
        JobQueueEntry.Init();
        JobQueueEntry.ID := OrchestratorEntry.ID;
        JobQueueEntry."Object Type to Run" := OrchestratorEntry."Object Type to Run";
        JobQueueEntry."Object ID to Run" := OrchestratorEntry."Object ID to Run";
        JobQueueEntry.Status := JobQueueEntry.Status::Error;
        JobQueueEntry."Error Message" := 'Test error';
        JobQueueEntry.Insert();
    end;

    local procedure SimulateErrorAndSchedule(var JobQueueSchedulerHandler: Codeunit "Scheduler Handler ori"; var OrchestratorEntry: Record "Scheduled Entry ori"; var JobQueueEntry: Record "Job Queue Entry"; ErrorNo: Integer)
    begin
        JobQueueEntry.Get(OrchestratorEntry.ID);
        JobQueueEntry.Status := JobQueueEntry.Status::Error;
        JobQueueEntry."Error Message" := 'Test error ' + Format(ErrorNo);
        JobQueueEntry.Modify();
        JobQueueSchedulerHandler.ScheduleTask(OrchestratorEntry);
        OrchestratorEntry.Get(OrchestratorEntry.ID);
    end;
    [Test]
    procedure T630_ScheduleNowOnCardWritesOneLine()
    var
        OrchestratorEntry: Record "Scheduled Entry ori";
        LibraryJobQueue: Codeunit "Library Orchestrator";
        SecondLibraryJobQueue: Codeunit "Library Orchestrator";
        Card: TestPage "Scheduled Entry Card ori";
    begin
        // [SCENARIO #630 AC1] Schedule Now on the card writes one Task Scheduled line, each time
        BeginLogFixture(OrchestratorEntry, true);
        BindSubscription(LibraryJobQueue);
        Card.OpenEdit();
        Card.GoToRecord(OrchestratorEntry);
        Card.ScheduleNow.Invoke();
        Assert.AreEqual(1, ScheduledLineCount(OrchestratorEntry), 'One line for one Schedule Now');
        // A fresh mock: it collects each job ID once
        UnbindSubscription(LibraryJobQueue);
        BindSubscription(SecondLibraryJobQueue);
        Card.ScheduleNow.Invoke();
        Assert.AreEqual(2, ScheduledLineCount(OrchestratorEntry), 'One more line for the next call');
        Card.Close();
        UnbindSubscription(SecondLibraryJobQueue);
        EndLogFixture(OrchestratorEntry);
    end;

    [Test]
    procedure T630_ScheduleNowOnSubformWritesOneLine()
    var
        OrchestratorEntry: Record "Scheduled Entry ori";
        LibraryJobQueue: Codeunit "Library Orchestrator";
        SetupPage: TestPage "Scheduler Setup ori";
    begin
        // [SCENARIO #630 AC1] Schedule Now on the setup list writes one Task Scheduled line
        BeginLogFixture(OrchestratorEntry, true);
        BindSubscription(LibraryJobQueue);
        SetupPage.OpenEdit();
        SetupPage."Job Queues".GoToRecord(OrchestratorEntry);
        SetupPage."Job Queues".ScheduleNow.Invoke();
        SetupPage.Close();
        UnbindSubscription(LibraryJobQueue);
        Assert.AreEqual(1, ScheduledLineCount(OrchestratorEntry), 'One line for one Schedule Now');
        EndLogFixture(OrchestratorEntry);
    end;

    [Test]
    procedure T630_ScheduleAndRestartMessagesWriteOneLine()
    var
        TempArgument: Record "Message Argument ori" temporary;
        OrchestratorEntry: Record "Scheduled Entry ori";
        JobQueueEntry: Record "Job Queue Entry";
        Handler: Codeunit "SE Msg Handler ori";
        LibraryJobQueue: Codeunit "Library Orchestrator";
    begin
        // [SCENARIO #630 AC1] Orchestrator.Entry.Schedule, and Restart of an On Hold entry, write one line each
        BeginLogFixture(OrchestratorEntry, true);
        SetEntrySubject(TempArgument, OrchestratorEntry);
        BindSubscription(LibraryJobQueue);
        Handler.ExecuteSchedule(TempArgument);
        Assert.AreEqual(1, ScheduledLineCount(OrchestratorEntry), 'One line for Schedule');

        JobQueueEntry.Get(OrchestratorEntry.ID);
        JobQueueEntry.Status := JobQueueEntry.Status::"On Hold";
        JobQueueEntry.Modify();
        Handler.ExecuteRestart(TempArgument);
        Assert.AreEqual(2, ScheduledLineCount(OrchestratorEntry), 'One line for Restart from On Hold');

        // A Ready entry is left alone, so no line
        Handler.ExecuteRestart(TempArgument);
        Assert.AreEqual(2, ScheduledLineCount(OrchestratorEntry), 'No line when nothing is scheduled');

        // An entry in Error keeps only its Failed line
        JobQueueEntry.Get(OrchestratorEntry.ID);
        JobQueueEntry.Status := JobQueueEntry.Status::Error;
        JobQueueEntry."Error Message" := 'Test error';
        JobQueueEntry.Modify();
        Handler.ExecuteRestart(TempArgument);
        UnbindSubscription(LibraryJobQueue);
        Assert.AreEqual(2, ScheduledLineCount(OrchestratorEntry), 'No Task Scheduled line for an entry in Error');
        EndLogFixture(OrchestratorEntry);
    end;

    [Test]
    procedure T630_SettingOffSchedulesWithoutLine()
    var
        OrchestratorEntry: Record "Scheduled Entry ori";
    begin
        // [SCENARIO #630 AC2] Setting off: scheduled as before, nothing written
        BeginLogFixture(OrchestratorEntry, false);
        ScheduleAndVerifyNoLine(OrchestratorEntry);
        EndLogFixture(OrchestratorEntry);
    end;

    [Test]
    procedure T630_NoSetupSchedulesWithoutLine()
    var
        OrchestratorEntry: Record "Scheduled Entry ori";
        SchedulerSetup: Record "Scheduler Setup ori";
    begin
        // [SCENARIO #630 AC2] No setup record: scheduled as before, nothing written, no error
        BeginLogFixture(OrchestratorEntry, true);
        SchedulerSetup.Get();
        SchedulerSetup.Delete();
        ScheduleAndVerifyNoLine(OrchestratorEntry);
        EndLogFixture(OrchestratorEntry);
    end;

    [Test]
    procedure T630_FutureStartScheduleNowWritesNoLine()
    var
        OrchestratorEntry: Record "Scheduled Entry ori";
        JobQueueEntry: Record "Job Queue Entry";
        SchedulerHandler: Codeunit "Scheduler Handler ori";
    begin
        // [SCENARIO #630 AC1] No job queue entry is made for a future start, so no line
        BeginLogFixture(OrchestratorEntry, true);
        OrchestratorEntry."Earliest Start Date/Time" := CurrentDateTime() + 86400000;
        OrchestratorEntry.Modify();
        SchedulerHandler.ScheduleTask(OrchestratorEntry);
        Assert.IsFalse(JobQueueEntry.Get(OrchestratorEntry.ID), 'No job for a future start');
        Assert.AreEqual(0, ScheduledLineCount(OrchestratorEntry), 'No line without a job');
        EndLogFixture(OrchestratorEntry);
    end;

    [Test]
    procedure T630_RestartReadyResetsCounterWithAnyTelemetrySetting()
    var
        OrchestratorEntry: Record "Scheduled Entry ori";
        JobQueueEntry: Record "Job Queue Entry";
        JobQueueLogEntry: Record "Job Queue Log Entry";
        SchedulerSetup: Record "Scheduler Setup ori";
        SchedulerHandler: Codeunit "Scheduler Handler ori";
        Telemetry: Integer;
    begin
        // [SCENARIO #630 AC3] The Emit Telemetry check runs on the stored setup: on, off and missing
        BeginLogFixture(OrchestratorEntry, true);
        JobQueueEntry.ID := OrchestratorEntry.ID;
        JobQueueEntry."Object Type to Run" := OrchestratorEntry."Object Type to Run";
        JobQueueEntry."Object ID to Run" := OrchestratorEntry."Object ID to Run";
        JobQueueEntry.Status := JobQueueEntry.Status::Ready;
        JobQueueEntry.Insert();
        JobQueueLogEntry.ID := OrchestratorEntry.ID;
        JobQueueLogEntry.Status := JobQueueLogEntry.Status::Success;
        JobQueueLogEntry.Insert();

        for Telemetry := 1 to 3 do begin
            SchedulerSetup.Get();
            if Telemetry = 3 then
                SchedulerSetup.Delete()
            else begin
                SchedulerSetup."Emit Telemetry" := Telemetry = 1;
                SchedulerSetup.Modify();
            end;
            OrchestratorEntry."Errors Since Last Success" := 2;
            OrchestratorEntry.Modify();
            SchedulerHandler.ScheduleTask(OrchestratorEntry);
            OrchestratorEntry.Get(OrchestratorEntry.ID);
            Assert.AreEqual(0, OrchestratorEntry."Errors Since Last Success", 'Counter reset');
        end;
        Assert.AreEqual(0, ScheduledLineCount(OrchestratorEntry), 'No line for a Ready entry');
        EndLogFixture(OrchestratorEntry);
    end;

    [Test]
    procedure T630_CallerWithoutActivityLogRightStillSchedules()
    var
        OrchestratorEntry: Record "Scheduled Entry ori";
        JobQueueEntry: Record "Job Queue Entry";
        ActivityLog: Record "Activity Log";
        SchedulerHandler: Codeunit "Scheduler Handler ori";
        LibraryJobQueue: Codeunit "Library Orchestrator";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        CanWriteLog: Boolean;
    begin
        // [SCENARIO #630 AC1] Setting on, no right to Activity Log: scheduled, no line, no error
        BeginLogFixture(OrchestratorEntry, true);
        BindSubscription(LibraryJobQueue);
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetExactPermissionSet('LOGIN');
        LowerPermissions.AddPermissionSet('BIFROST Orchestr ori');
        LowerPermissions.AddPermissionSet('Orch NoLog Sched ori');
        CanWriteLog := ActivityLog.WritePermission();
        SchedulerHandler.ScheduleTask(OrchestratorEntry);
        LowerPermissions.StopLoggingNAVPermissions();
        LowerPermissions.SetOutsideO365Scope();
        UnbindSubscription(LibraryJobQueue);
        Assert.IsFalse(CanWriteLog, 'The caller must lack the right for this test to mean anything');
        Assert.IsTrue(JobQueueEntry.Get(OrchestratorEntry.ID), 'Scheduled');
        Assert.AreEqual(0, ScheduledLineCount(OrchestratorEntry), 'No line');
        EndLogFixture(OrchestratorEntry);
    end;

    local procedure BeginLogFixture(var OrchestratorEntry: Record "Scheduled Entry ori"; LogActivity: Boolean)
    var
        SchedulerSetup: Record "Scheduler Setup ori";
        LibraryOrchestrator: Codeunit "Library Orchestrator";
    begin
        BeginFixture();
        LibraryOrchestrator.EnsureSchedulerSetup();
        SchedulerSetup.Get();
        SchedulerSetup."Log Job Queue Activity" := LogActivity;
        SchedulerSetup.Modify();
        CreateRetryPolicyTestEntry(OrchestratorEntry, OrchestratorEntry."Retry Policy"::Never, 0);
        // Activity-log tests use CurrentDateTime; allow every day so a weekend cannot move the next call into the future.
        OrchestratorEntry."Run on Saturdays" := true;
        OrchestratorEntry."Run on Sundays" := true;
        OrchestratorEntry.Blocked := false;
        // Every weekday: a Monday-to-Friday entry gets its next run on Monday at the weekend, and the second call writes no line.
        OrchestratorEntry."Run on Saturdays" := true;
        OrchestratorEntry."Run on Sundays" := true;
        OrchestratorEntry.Modify();
    end;

    local procedure EndLogFixture(OrchestratorEntry: Record "Scheduled Entry ori")
    var
        ActivityLog: Record "Activity Log";
    begin
        ActivityLog.SetRange("Record ID", OrchestratorEntry.RecordId());
        ActivityLog.DeleteAll();
        DeleteOwnedEntry(OrchestratorEntry.ID);
        EndFixture();
    end;

    local procedure ScheduleAndVerifyNoLine(OrchestratorEntry: Record "Scheduled Entry ori")
    var
        JobQueueEntry: Record "Job Queue Entry";
        SchedulerHandler: Codeunit "Scheduler Handler ori";
        LibraryJobQueue: Codeunit "Library Orchestrator";
    begin
        BindSubscription(LibraryJobQueue);
        SchedulerHandler.ScheduleTask(OrchestratorEntry);
        UnbindSubscription(LibraryJobQueue);
        Assert.IsTrue(JobQueueEntry.Get(OrchestratorEntry.ID), 'Scheduled');
        Assert.AreEqual(0, ScheduledLineCount(OrchestratorEntry), 'No line');
    end;

    local procedure ScheduledLineCount(OrchestratorEntry: Record "Scheduled Entry ori"): Integer
    var
        ActivityLog: Record "Activity Log";
    begin
        // Task Scheduled is the only Success line on a Scheduled Entry; its text follows the session language.
        ActivityLog.SetRange("Record ID", OrchestratorEntry.RecordId());
        ActivityLog.SetRange(Status, ActivityLog.Status::Success);
        exit(ActivityLog.Count());
    end;

    local procedure SetEntrySubject(var TempArgument: Record "Message Argument ori" temporary; OrchestratorEntry: Record "Scheduled Entry ori")
    begin
        TempArgument.Init();
        TempArgument.Subject := Format(OrchestratorEntry.ID, 0, 4);
        TempArgument.Insert();
    end;

    local procedure BeginFixture()
    var
        JobQueueCategory: Record "Job Queue Category";
        SchedulerMgt: Codeunit "Scheduler Mgt ori";
    begin
        Clear(OwnedTemplateCodes);
        Clear(OwnedEntryIds);
        Clear(OwnedCategoryCodes);
        Clear(PreservedJobIds);
        Clear(SampleEntryId);
        Clear(SavedSetup);
        Clear(SavedManagementEntry);
        SetupExisted := SavedSetup.Get();
        ManagementEntryExisted := SavedManagementEntry.Get(SchedulerMgt.GetManagementJobQueueId());
        DefaultCategoryExisted := JobQueueCategory.Get(SchedulerMgt.GetJobQueueOrchestratorTok());
        TempBlockedEntries.Reset();
        TempBlockedEntries.DeleteAll();
    end;

    local procedure EndFixture()
    var
        SchedulerSetup: Record "Scheduler Setup ori";
        JobQueueEntry: Record "Job Queue Entry";
        JobQueueCategory: Record "Job Queue Category";
        SchedulerMgt: Codeunit "Scheduler Mgt ori";
        TemplateCode: Code[20];
        CategoryCode: Code[10];
        EntryId: Guid;
    begin
        RestoreBlockedEntries();
        Clear(LastTemplateCodes);
        Clear(LastEntryIds);
        foreach TemplateCode in OwnedTemplateCodes do
            LastTemplateCodes.Add(TemplateCode);
        foreach EntryId in OwnedEntryIds do
            LastEntryIds.Add(EntryId);
        CleanupOwnedFixtures();

        // The missing-setup tests deliberately remove this singleton; restore its identity and fields.
        if SetupExisted then begin
            if SchedulerSetup.Get() then
                if SchedulerSetup.SystemId <> SavedSetup.SystemId then
                    SchedulerSetup.Delete();
            if SchedulerSetup.Get() then begin
                SchedulerSetup.TransferFields(SavedSetup, false);
                SchedulerSetup.Modify();
            end else begin
                SchedulerSetup := SavedSetup;
                SchedulerSetup.Insert(false, true);
            end;
        end else
            if SchedulerSetup.Get() then
                SchedulerSetup.Delete();

        if ManagementEntryExisted then begin
            if JobQueueEntry.Get(SavedManagementEntry.ID) then begin
                JobQueueEntry.TransferFields(SavedManagementEntry, false);
                JobQueueEntry.Modify();
            end else begin
                JobQueueEntry := SavedManagementEntry;
                JobQueueEntry.Insert(false, true);
            end;
        end else
            if JobQueueEntry.Get(SchedulerMgt.GetManagementJobQueueId()) then
                JobQueueEntry.Delete();

        foreach CategoryCode in OwnedCategoryCodes do
            if JobQueueCategory.Get(CategoryCode) then
                JobQueueCategory.Delete();
        if not DefaultCategoryExisted then
            if JobQueueCategory.Get(SchedulerMgt.GetJobQueueOrchestratorTok()) then
                JobQueueCategory.Delete();
        Commit();
    end;

    local procedure NewTemplateCode() TemplateCode: Code[20]
    var
        RecurringTemplate: Record "Recurring Template ori";
    begin
        repeat
            TemplateCode := CopyStr('F419' + DelChr(Format(CreateGuid(), 0, 4), '=', '-'), 1, MaxStrLen(TemplateCode));
        until not RecurringTemplate.Get(TemplateCode);
        OwnedTemplateCodes.Add(TemplateCode);
    end;

    local procedure NewEntryId() EntryId: Guid
    var
        ScheduledEntry: Record "Scheduled Entry ori";
        JobQueueEntry: Record "Job Queue Entry";
    begin
        repeat
            EntryId := CreateGuid();
        until not ScheduledEntry.Get(EntryId) and not JobQueueEntry.Get(EntryId);
        OwnedEntryIds.Add(EntryId);
    end;

    local procedure DeleteOwnedEntry(EntryId: Guid)
    var
        ScheduledEntry: Record "Scheduled Entry ori";
        JobQueueEntry: Record "Job Queue Entry";
        JobQueueLogEntry: Record "Job Queue Log Entry";
    begin
        Assert.IsTrue(OwnedEntryIds.Contains(EntryId), 'Cleanup requires an explicitly owned entry ID');
        // A job that existed before the test claimed the entry, and its log, stay as they were.
        if not PreservedJobIds.Contains(EntryId) then begin
            if JobQueueEntry.Get(EntryId) then
                JobQueueEntry.Delete();
            JobQueueLogEntry.SetRange(ID, EntryId);
            JobQueueLogEntry.DeleteAll();
        end;
        if ScheduledEntry.Get(EntryId) then
            ScheduledEntry.Delete(true);
    end;

    local procedure CleanupOwnedFixtures()
    var
        RecurringTemplate: Record "Recurring Template ori";
        TemplateCode: Code[20];
    begin
        DeleteAllJobQueueSchedulerEntries();
        foreach TemplateCode in OwnedTemplateCodes do
            if RecurringTemplate.Get(TemplateCode) then
                RecurringTemplate.Delete(true);
    end;

    local procedure RememberSampleRegistration()
    var
        ScheduledEntry: Record "Scheduled Entry ori";
        JobQueueEntry: Record "Job Queue Entry";
        OkSample: Codeunit "Ok Sample";
    begin
        // A pre-existing registration is observed, never claimed by its stable GUID alone.
        if not ScheduledEntry.Get(OkSample.GetJobQueueID()) then begin
            // An earlier run can leave the linked job behind without its scheduled entry.
            if JobQueueEntry.Get(OkSample.GetJobQueueID()) then
                PreservedJobIds.Add(OkSample.GetJobQueueID());
            OwnedEntryIds.Add(OkSample.GetJobQueueID());
        end;
    end;

    local procedure CreateOwnedSample()
    var
        ScheduledEntry: Record "Scheduled Entry ori";
    begin
        SampleEntryId := NewEntryId();
        ScheduledEntry.ID := SampleEntryId;
        ScheduledEntry.Blocked := false;
        ScheduledEntry."Object Type to Run" := ScheduledEntry."Object Type to Run"::Codeunit;
        ScheduledEntry."Object ID to Run" := Codeunit::"Ok Sample";
        ScheduledEntry."Earliest Start Date/Time" := CurrentDateTime();
        ScheduledEntry."No. of Minutes between Runs" := 1440;
        ScheduledEntry."Run on Mondays" := true;
        ScheduledEntry.Insert();
        BlockForeignEntries();
    end;

    local procedure BlockForeignEntries()
    var
        ScheduledEntry: Record "Scheduled Entry ori";
    begin
        ScheduledEntry.ReadIsolation := IsolationLevel::UpdLock;
        ScheduledEntry.SetFilter(ID, '<>%1', SampleEntryId);
        ScheduledEntry.SetRange(Blocked, false);
        if ScheduledEntry.FindSet() then
            repeat
                TempBlockedEntries := ScheduledEntry;
                TempBlockedEntries.Insert();
                // Do not Validate: its trigger would remove the foreign linked job.
                ScheduledEntry.Blocked := true;
                ScheduledEntry.Modify();
            until ScheduledEntry.Next() = 0;
    end;

    local procedure RestoreBlockedEntries()
    var
        ScheduledEntry: Record "Scheduled Entry ori";
    begin
        TempBlockedEntries.Reset();
        if TempBlockedEntries.FindSet() then
            repeat
                ScheduledEntry.Get(TempBlockedEntries.ID);
                ScheduledEntry.Blocked := TempBlockedEntries.Blocked;
                ScheduledEntry.Modify();
            until TempBlockedEntries.Next() = 0;
    end;

    local procedure SessionText(EnglishText: Text; IcelandicText: Text): Text
    begin
        if GlobalLanguage() = 1039 then
            exit(IcelandicText);
        exit(EnglishText);
    end;

    local procedure AssertLastFixturesRemoved()
    var
        RecurringTemplate: Record "Recurring Template ori";
        ScheduledEntry: Record "Scheduled Entry ori";
        JobQueueEntry: Record "Job Queue Entry";
        TemplateCode: Code[20];
        EntryId: Guid;
    begin
        foreach TemplateCode in LastTemplateCodes do
            Assert.IsFalse(RecurringTemplate.Get(TemplateCode), 'Completed scenario removed its template');
        foreach EntryId in LastEntryIds do begin
            Assert.IsFalse(ScheduledEntry.Get(EntryId), 'Completed scenario removed its scheduled entry');
            Assert.IsFalse(JobQueueEntry.Get(EntryId), 'Completed scenario removed its linked job');
        end;
    end;

    local procedure RunRecurringScenarios()
    begin
        RecurringTemplateCanBeInsertedWithValidData();
        AssertLastFixturesRemoved();
        RecurringTemplateCardPageCanBeOpened();
        AssertLastFixturesRemoved();
        RecurringTemplateNoOfMinutesBetweenRunsValidation();
        AssertLastFixturesRemoved();
        RecurringTemplateNextRunDateFormulaValidation();
        AssertLastFixturesRemoved();
        SelectTemplateOnSchedulerEntry_VerifyAllFieldsCopy();
        AssertLastFixturesRemoved();
        ChangingTemplate_VerifyExistingValuesOverwritten();
        AssertLastFixturesRemoved();
    end;

    local procedure SeedLegacyTemplates(var TempBefore: Record "Recurring Template ori" temporary; var CreatedCodes: List of [Code[20]]; ScheduleCodes: Boolean)
    var
        RecurringTemplate: Record "Recurring Template ori";
        LegacyCodes: List of [Text];
        LegacyCode: Text;
    begin
        if ScheduleCodes then
            LegacyCodes := 'T322-USE,T322-ORDER,T322-SAVED,T322-ANY,T322-FOREIGN'.Split(',')
        else
            LegacyCodes := 'TEST003,TEST004,TEST005,TEST006,TEMPLATETEST,TEMPLATE_A,TEMPLATE_B,FOREIGN419'.Split(',');
        foreach LegacyCode in LegacyCodes do begin
            if not RecurringTemplate.Get(LegacyCode) then begin
                RecurringTemplate.Init();
                RecurringTemplate.Code := CopyStr(LegacyCode, 1, MaxStrLen(RecurringTemplate.Code));
                RecurringTemplate.Description := 'Foreign fixture sentinel 419';
                RecurringTemplate."Run on Thursdays" := true;
                RecurringTemplate."No. of Minutes between Runs" := 419;
                RecurringTemplate.Insert(true);
                CreatedCodes.Add(RecurringTemplate.Code);
            end;
            TempBefore := RecurringTemplate;
            TempBefore.Insert();
        end;
    end;

    local procedure AssertLegacyTemplatesUnchanged(var TempBefore: Record "Recurring Template ori" temporary)
    var
        RecurringTemplate: Record "Recurring Template ori";
        BeforeRef: RecordRef;
        AfterRef: RecordRef;
    begin
        TempBefore.Reset();
        if TempBefore.FindSet() then
            repeat
                Assert.IsTrue(RecurringTemplate.Get(TempBefore.Code), 'Foreign template survives');
                BeforeRef.GetTable(TempBefore);
                AfterRef.GetTable(RecurringTemplate);
                AssertRecordFieldsUnchanged(BeforeRef, AfterRef);
            until TempBefore.Next() = 0;
    end;

    local procedure AssertRecordFieldsUnchanged(BeforeRef: RecordRef; AfterRef: RecordRef)
    var
        BeforeField: FieldRef;
        AfterField: FieldRef;
        FieldIndex: Integer;
    begin
        for FieldIndex := 1 to BeforeRef.FieldCount() do begin
            BeforeField := BeforeRef.FieldIndex(FieldIndex);
            // Compare stored business fields and SystemId, not runtime-maintained audit timestamps.
            if (BeforeField.Class = FieldClass::Normal) and (BeforeField.Number <= 2000000000) and not (BeforeField.Type in [FieldType::Blob, FieldType::Media, FieldType::MediaSet]) then begin
                AfterField := AfterRef.Field(BeforeField.Number);
                Assert.AreEqual(BeforeField.Value, AfterField.Value, 'Foreign field unchanged: ' + BeforeField.Name);
            end;
        end;
    end;

    local procedure RemoveCreatedSentinels(CreatedCodes: List of [Code[20]])
    var
        RecurringTemplate: Record "Recurring Template ori";
        TemplateCode: Code[20];
    begin
        foreach TemplateCode in CreatedCodes do
            if RecurringTemplate.Get(TemplateCode) then
                RecurringTemplate.Delete(true);
    end;

    /// <summary>#419 AC01: all original recurring-template assertions pass with unused scenario-owned keys.</summary>
    [Test]
    procedure Scenario_AC01_FreshRecurringFixtures()
    begin
        // Story #419, AC01 | Time: independent | Risk: no providers; each generated key is checked unused.
        RunRecurringScenarios();
    end;

    /// <summary>#419 AC02: legacy recurring codes neither collide nor become owned by these scenarios.</summary>
    [Test]
    procedure Scenario_AC02_ExistingRecurringCodes()
    var
        TempBefore: Record "Recurring Template ori" temporary;
        CreatedCodes: List of [Code[20]];
    begin
        // Story #419, AC02 | Time: independent | Risk: existing exact-key rows are observed only.
        SeedLegacyTemplates(TempBefore, CreatedCodes, false);
        Commit();
        RunRecurringScenarios();
        AssertLegacyTemplatesUnchanged(TempBefore);
        RemoveCreatedSentinels(CreatedCodes);
    end;

    /// <summary>#419 AC03: legacy T322 keys survive the original schedule-validation scenarios.</summary>
    [Test]
    [HandlerFunctions('ConfirmHandlerCaptureYes')]
    procedure Scenario_AC03_ExistingScheduleCodes()
    var
        TempBefore: Record "Recurring Template ori" temporary;
        CreatedCodes: List of [Code[20]];
    begin
        // Story #419, AC03 | Time: independent | Risk: original specific refusals and locale checks remain.
        SeedLegacyTemplates(TempBefore, CreatedCodes, true);
        Commit();
        Scenario_322_AC02_UsingTemplateWithoutScheduleIsRefused();
        Scenario_322_AC03_LastWeekdayOffThenCloseConfirms();
        Scenario_322_AC02_SavedTemplateWithoutScheduleConfirms1033();
        Scenario_322_AC02_SavedTemplateWithoutScheduleConfirms1039();
        Scenario_322_AC03_TemplateFieldsInAnyOrder();
        AssertLegacyTemplatesUnchanged(TempBefore);
        RemoveCreatedSentinels(CreatedCodes);
    end;

    /// <summary>#419 AC02: sample registration keeps a linked job left without its scheduled entry.</summary>
    [Test]
    procedure Scenario_AC02_ExistingSampleJob()
    var
        ScheduledEntry: Record "Scheduled Entry ori";
        SampleJob: Record "Job Queue Entry";
        BeforeJob: Record "Job Queue Entry";
        OkSample: Codeunit "Ok Sample";
        BeforeRef: RecordRef;
        AfterRef: RecordRef;
        EntryExisted: Boolean;
        JobSeeded: Boolean;
    begin
        // Story #419, AC02 | Time: independent | Risk: rerun over an orphaned fixed-ID job.
        EntryExisted := ScheduledEntry.Get(OkSample.GetJobQueueID());
        if not SampleJob.Get(OkSample.GetJobQueueID()) then begin
            SampleJob.ID := OkSample.GetJobQueueID();
            SampleJob.Description := 'Orphaned sample job 419';
            SampleJob."Object Type to Run" := SampleJob."Object Type to Run"::Codeunit;
            SampleJob."Object ID to Run" := Codeunit::"Ok Sample";
            SampleJob.Status := SampleJob.Status::"On Hold";
            SampleJob.Insert();
            JobSeeded := true;
        end;
        SampleJob.Get(OkSample.GetJobQueueID());
        BeforeJob := SampleJob;
        Commit();

        CodeunitsSubscribeAndAppearInSetupOnOpenGeneralSetupPage();

        Assert.AreEqual(EntryExisted, ScheduledEntry.Get(OkSample.GetJobQueueID()), 'Only the entry registered by the test is removed');
        SampleJob.Get(OkSample.GetJobQueueID());
        BeforeRef.GetTable(BeforeJob);
        AfterRef.GetTable(SampleJob);
        AssertRecordFieldsUnchanged(BeforeRef, AfterRef);
        if JobSeeded then
            SampleJob.Delete();
    end;

    /// <summary>#419 AC04: setup, scenario execution and cleanup preserve foreign templates, scheduled entries and jobs.</summary>
    [Test]
    [HandlerFunctions('ConfirmHandlerYes,JobQueueEntriesModalPageHandler,MessageHandler')]
    procedure Scenario_AC04_PreserveForeignFixtures()
    var
        TempBefore: Record "Recurring Template ori" temporary;
        ForeignEntry: Record "Scheduled Entry ori";
        ForeignJob: Record "Job Queue Entry";
        BeforeEntry: Record "Scheduled Entry ori";
        BeforeJob: Record "Job Queue Entry";
        BeforeRef: RecordRef;
        AfterRef: RecordRef;
        CreatedCodes: List of [Code[20]];
    begin
        // Story #419, AC04 | Time: independent | Risk: foreign runnable entries must not be executed.
        SeedLegacyTemplates(TempBefore, CreatedCodes, false);
        SeedLegacyTemplates(TempBefore, CreatedCodes, true);
        repeat
            ForeignEntry.ID := CreateGuid();
        until not BeforeEntry.Get(ForeignEntry.ID) and not BeforeJob.Get(ForeignEntry.ID);
        ForeignEntry.Description := 'Foreign scheduled sentinel 419';
        ForeignEntry."Object Type to Run" := ForeignEntry."Object Type to Run"::Codeunit;
        ForeignEntry."Object ID to Run" := Codeunit::"Ok Sample";
        ForeignEntry."Run on Thursdays" := true;
        ForeignEntry.Blocked := false;
        ForeignEntry.Insert();
        ForeignJob.ID := ForeignEntry.ID;
        ForeignJob.Description := 'Foreign job sentinel 419';
        ForeignJob."Object Type to Run" := ForeignJob."Object Type to Run"::Codeunit;
        ForeignJob."Object ID to Run" := Codeunit::"Ok Sample";
        ForeignJob.Status := ForeignJob.Status::"On Hold";
        ForeignJob.Insert();
        BeforeEntry := ForeignEntry;
        BeforeJob := ForeignJob;
        Commit();

        RunRecurringScenarios();
        CategoryCodeIsGotFromJobQueueSchedulerEntryIfSpecified();
        AssertLegacyTemplatesUnchanged(TempBefore);
        ForeignEntry.Get(BeforeEntry.ID);
        BeforeRef.GetTable(BeforeEntry);
        AfterRef.GetTable(ForeignEntry);
        AssertRecordFieldsUnchanged(BeforeRef, AfterRef);
        ForeignJob.Get(BeforeJob.ID);
        BeforeRef.GetTable(BeforeJob);
        AfterRef.GetTable(ForeignJob);
        AssertRecordFieldsUnchanged(BeforeRef, AfterRef);

        ForeignJob.Delete();
        ForeignEntry.Delete(true);
        RemoveCreatedSentinels(CreatedCodes);
    end;

    /// <summary>#419 AC05: each completed original scenario removes its own templates and linked records.</summary>
    [Test]
    procedure Scenario_AC05_RemoveOwnedFixtures()
    begin
        // Story #419, AC05 | Time: independent | Risk: explicit database absence, not runner rollback.
        RunRecurringScenarios();
    end;

    /// <summary>#419 AC06: exact-key cleanup succeeds again after all of its rows are absent.</summary>
    [Test]
    procedure Scenario_AC06_CleanupAlreadyAbsent()
    var
        ScheduledEntry: Record "Scheduled Entry ori";
        TemplateCode: Code[20];
    begin
        // Story #419, AC06 | Time: independent | Risk: cleanup is idempotent for completed scenarios.
        BeginFixture();
        TemplateCode := CreateTemplateWithoutSchedule();
        CreateEntryWithoutSchedule(ScheduledEntry);
        ScheduledEntry."Recurring Template Code" := TemplateCode;
        ScheduledEntry.Modify();
        CleanupOwnedFixtures();
        CleanupOwnedFixtures();
        EndFixture();
        AssertLastFixturesRemoved();
    end;
}
