namespace Origo.Bifrost.Orchestrator.Test;

using System.Email;
using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.TestLibraries.Utilities;

/// <summary>
/// Contract and discovery conformance tests for Batch 1 message types.
/// </summary>
codeunit 96452 "Orch B1 Contract Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";

    [Test]
    procedure Batch1MessagesHaveContractChaptersAndDiscovery()
    begin
        AssertContract("Message Type ori"::"Orchestrator.Entry.Run", 'Orchestrator.Entry.Run');
        AssertContract("Message Type ori"::"Orchestrator.Entry.Restart", 'Orchestrator.Entry.Restart');
        AssertContract("Message Type ori"::"Orchestrator.Entry.Register", 'Orchestrator.Entry.Register');
        AssertContract("Message Type ori"::"Orchestrator.Entry.Schedule", 'Orchestrator.Entry.Schedule');
        AssertContract("Message Type ori"::"Orchestrator.Status.Get", 'Orchestrator.Status.Get');
        AssertContract("Message Type ori"::"Orchestrator.Status.Restart", 'Orchestrator.Status.Restart');
        AssertContract("Message Type ori"::"Orchestrator.Status.RestartIfNeeded", 'Orchestrator.Status.RestartIfNeeded');
        AssertContract("Message Type ori"::"Orchestrator.Playbook.Run", 'Orchestrator.Playbook.Run');
        AssertContract("Message Type ori"::"Orchestrator.Playbook.Schedule", 'Orchestrator.Playbook.Schedule');
        AssertContract("Message Type ori"::"Orchestrator.Playbook.Enqueue", 'Orchestrator.Playbook.Enqueue');
        AssertContract("Message Type ori"::"Orchestrator.Playbook.Verify", 'Orchestrator.Playbook.Verify');
        AssertContract("Message Type ori"::"Orchestrator.JobQueueEntry.Restart", 'Orchestrator.JobQueueEntry.Restart');
        AssertContract("Message Type ori"::"Orchestrator.JobQueueEntry.RestartIfNeeded", 'Orchestrator.JobQueueEntry.RestartIfNeeded');
        AssertContract("Message Type ori"::"Help.Orchestrator.Get", 'Help.Orchestrator.Get');
        AssertContract("Message Type ori"::"Orchestrator.Email.Send", 'Orchestrator.Email.Send');
        AssertContract("Message Type ori"::"Orchestrator.Telegram.Message", 'Orchestrator.Telegram.Message');
    end;

    [Test]
    procedure CommittingTypesDeclareTheirEffectAndNameTheCommit()
    begin
        // [SCENARIO #60, #257] Types that commit on their execute path name the commit; only Entry.Run, which can run a
        // posting job, stays irreversible; the others never post and declare write
        AssertEffect("Message Type ori"::"Orchestrator.Playbook.Run", 'Orchestrator.Playbook.Run', 'write', true);
        AssertEffect("Message Type ori"::"Orchestrator.Entry.Run", 'Orchestrator.Entry.Run', 'irreversible', true);
        AssertEffect("Message Type ori"::"Orchestrator.Entry.Register", 'Orchestrator.Entry.Register', 'write', true);
        AssertEffect("Message Type ori"::"Orchestrator.Status.Restart", 'Orchestrator.Status.Restart', 'write', true);
        AssertEffect("Message Type ori"::"Orchestrator.Status.RestartIfNeeded", 'Orchestrator.Status.RestartIfNeeded', 'write', true);
        AssertEffect("Message Type ori"::"Orchestrator.Entry.Restart", 'Orchestrator.Entry.Restart', 'write', true);
        AssertEffect("Message Type ori"::"Orchestrator.Entry.Schedule", 'Orchestrator.Entry.Schedule', 'write', true);
        AssertEffect("Message Type ori"::"Orchestrator.Email.Send", 'Orchestrator.Email.Send', 'write', true);
        AssertEffect("Message Type ori"::"Orchestrator.Telegram.Message", 'Orchestrator.Telegram.Message', 'write', true);
    end;

    [Test]
    procedure NonCommittingTypesKeepTheirEffect()
    begin
        // [SCENARIO #60] Types without a commit on their execute path keep write or read
        AssertEffect("Message Type ori"::"Orchestrator.Playbook.Schedule", 'Orchestrator.Playbook.Schedule', 'write', false);
        AssertEffect("Message Type ori"::"Orchestrator.Playbook.Enqueue", 'Orchestrator.Playbook.Enqueue', 'write', false);
        AssertEffect("Message Type ori"::"Orchestrator.JobQueueEntry.Restart", 'Orchestrator.JobQueueEntry.Restart', 'write', false);
        AssertEffect("Message Type ori"::"Orchestrator.JobQueueEntry.RestartIfNeeded", 'Orchestrator.JobQueueEntry.RestartIfNeeded', 'write', false);
        AssertEffect("Message Type ori"::"Orchestrator.Status.Get", 'Orchestrator.Status.Get', 'read', false);
        AssertEffect("Message Type ori"::"Help.Orchestrator.Get", 'Help.Orchestrator.Get', 'read', false);
        AssertEffect("Message Type ori"::"Orchestrator.Playbook.Verify", 'Orchestrator.Playbook.Verify', 'read', false);
    end;

    /// <summary>Preserves every field and position of the main choice entry.</summary>
    [Test]
    procedure Scenario_AC05_NotificationType_KeepsMainContract()
    begin
        // Story #68, AC05 | Time: independent of Today/WorkDate | Risk: #71 shared Parts helper.
        // [GIVEN] The choice entry captured from main 6413d705.
        // [WHEN] Its message contract is generated.
        // [THEN] Every entry field, its position and the chapter size remain unchanged.
        AssertChoiceParameter("Message Type ori"::"Orchestrator.Playbook.Schedule", 2, 8,
            '{"name":"notificationType","type":"string","required":false,"description":"How the entry notifies. Case-insensitive; any other value means None.","default":"None","allowed":["None","EMail","Telegram"]}');
    end;

    /// <summary>Preserves every field and position of the main choice entry.</summary>
    [Test]
    procedure Scenario_AC05_RetryPolicy_KeepsMainContract()
    begin
        // Story #68, AC05 | Time: independent of Today/WorkDate | Risk: #71 shared Parts helper.
        // [GIVEN] The choice entry captured from main 6413d705.
        // [WHEN] Its message contract is generated.
        // [THEN] Every entry field, its position and the chapter size remain unchanged.
        AssertChoiceParameter("Message Type ori"::"Orchestrator.Playbook.Schedule", 6, 8,
            '{"name":"retryPolicy","type":"string","required":false,"description":"Whether a failed run is restarted: Never, ThreeTimes (until three errors since the last success) or Always. Case-insensitive; any other value means Always.","default":"Always","allowed":["Never","ThreeTimes","Always"]}');
    end;

    local procedure AssertChoiceParameter(MessageType: Enum "Message Type ori"; Index: Integer; Count: Integer; ExpectedJson: Text)
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Contract: JsonObject;
        Chapter: JsonToken;
        Entry: JsonToken;
        Expected: JsonToken;
        ActualText: Text;
        ExpectedText: Text;
    begin
        Assert.IsTrue(ContractMgt.GetContract(MessageType, Contract), 'Contract exists');
        Assert.IsTrue(Contract.Get('parameters', Chapter), 'Parameters chapter exists');
        Assert.AreEqual(Count, Chapter.AsArray().Count(), 'Parameter count matches main');
        Assert.IsTrue(Chapter.AsArray().Get(Index, Entry), 'Entry position matches main');
        Assert.IsTrue(Expected.ReadFrom(ExpectedJson), 'Valid captured main fixture');
        Entry.WriteTo(ActualText);
        Expected.WriteTo(ExpectedText);
        Assert.AreEqual(ExpectedText, ActualText, 'Choice entry matches main byte for byte');
    end;

    /// <summary>Preserves the main errors chapter for Orchestrator.JobQueueEntry.RestartIfNeeded.</summary>
    [Test]
    procedure Scenario_AC04_JobQueueEntryRestartIfNeeded_KeepsMainErrors()
    begin
        // Story #71, AC04 | Time: independent of Today/WorkDate | Risk: shared contract helpers.
        // [GIVEN] The captured main errors plus Foundation Retryable, authorized by Gunnar on 2026-10-31 (#117).
        // [WHEN] The current contract is generated.
        // [THEN] All entries, their order, codes and text are identical.
        AssertMainErrors("Message Type ori"::"Orchestrator.JobQueueEntry.RestartIfNeeded",
            '[{"code":"MissingParameter","error":"Request must include \"id\" (GUID) in the data payload or as the subject.","when":"data.id is missing or not a GUID, and subject is not a GUID.","fix":"Send the SystemId of the Job Queue Entry in data.id or as subject."},{"code":"RecordNotFound","error":"No Job Queue Entry has the SystemId <id>.","when":"No Job Queue Entry has that SystemId.","fix":"Send the SystemId of the Job Queue Entry; its ID is not accepted."},{"code":"BusinessCentralError","error":"Business Central''s own error text","when":"Business Central refuses to set the Job Queue Entry to Ready.","fix":"Read the text and fix the Job Queue Entry."},{"code":"PermissionDenied","error":"Read permission denied for table 472.","when":"The caller has no right to read Job Queue Entry.","fix":"Ask an administrator for a permission set that reads the table."},{"code":"Retryable","when":"A transient lock or deadlock caught while writing or posting. The error preserves Business Central''s original text. Uncaught errors are Retryable only for types with effect write.","fix":"Retry the same call after a few seconds; nothing was changed."}]');
    end;

    /// <summary>Preserves the main errors chapter for Orchestrator.JobQueueEntry.Restart.</summary>
    [Test]
    procedure Scenario_AC04_JobQueueEntryRestart_KeepsMainErrors()
    begin
        // Story #71, AC04 | Time: independent of Today/WorkDate | Risk: shared contract helpers.
        // [GIVEN] The captured main errors plus Foundation Retryable, authorized by Gunnar on 2026-10-31 (#117).
        // [WHEN] The current contract is generated.
        // [THEN] All entries, their order, codes and text are identical.
        AssertMainErrors("Message Type ori"::"Orchestrator.JobQueueEntry.Restart",
            '[{"code":"MissingParameter","error":"Request must include \"id\" (GUID) in the data payload or as the subject.","when":"data.id is missing or not a GUID, and subject is not a GUID.","fix":"Send the SystemId of the Job Queue Entry in data.id or as subject."},{"code":"RecordNotFound","error":"No Job Queue Entry has the SystemId <id>.","when":"No Job Queue Entry has that SystemId.","fix":"Send the SystemId of the Job Queue Entry; its ID is not accepted."},{"code":"BusinessCentralError","error":"Business Central''s own error text","when":"Business Central refuses to set the Job Queue Entry to Ready.","fix":"Read the text and fix the Job Queue Entry."},{"code":"PermissionDenied","error":"Read permission denied for table 472.","when":"The caller has no right to read Job Queue Entry.","fix":"Ask an administrator for a permission set that reads the table."},{"code":"Retryable","when":"A transient lock or deadlock caught while writing or posting. The error preserves Business Central''s original text. Uncaught errors are Retryable only for types with effect write.","fix":"Retry the same call after a few seconds; nothing was changed."}]');
    end;

    /// <summary>Preserves the main errors chapter for Help.Orchestrator.Get.</summary>
    [Test]
    procedure Scenario_AC04_OrchestratorGet_KeepsMainErrors()
    begin
        // Story #71, AC04 | Time: independent of Today/WorkDate | Risk: shared contract helpers.
        // [GIVEN] The errors chapter captured from main 6413d705.
        // [WHEN] The current contract is generated.
        // [THEN] All entries, their order, codes and text are identical.
        AssertMainErrors("Message Type ori"::"Help.Orchestrator.Get",
            '[{"code":"BusinessCentralError","error":"Unsupported specification version <version>. Expected version 1.0.","when":"The request version is not 1.0.","fix":"Send version 1.0."}]');
    end;

    /// <summary>Preserves the main errors chapter for Orchestrator.Playbook.Enqueue.</summary>
    [Test]
    procedure Scenario_AC04_PlaybookEnqueue_KeepsMainErrors()
    begin
        // Story #71, AC04 | Time: independent of Today/WorkDate | Risk: shared contract helpers.
        // [GIVEN] The captured main errors plus Foundation Retryable, authorized by Gunnar on 2026-10-31 (#117).
        // [WHEN] The current contract is generated.
        // [THEN] All entries, their order, codes and text are identical.
        AssertMainErrors("Message Type ori"::"Orchestrator.Playbook.Enqueue",
            '[{"code":"MissingParameter","error":"Request must include \"playbookCode\" in the data payload or as the subject.","when":"Neither data.playbookCode nor subject was sent.","fix":"Send the playbook code in data.playbookCode or as subject."},{"code":"RecordNotFound","error":"No playbook has the code <playbookCode>.","when":"No Playbook ori exists with that code.","fix":"Send the code of an existing playbook."},{"code":"BusinessCentralError","error":"Business Central''s own error text","when":"delaySeconds is not a whole number, or Job Queue - Enqueue refuses the entry.","fix":"Send delaySeconds as an integer and check the Job Queue setup."},{"code":"PermissionDenied","error":"Read permission denied for table 10035539.","when":"The caller has no right to read Playbook ori.","fix":"Ask an administrator to assign the permission set BIFROST Orchestr ori."},{"code":"Retryable","when":"A transient lock or deadlock caught while writing or posting. The error preserves Business Central''s original text. Uncaught errors are Retryable only for types with effect write.","fix":"Retry the same call after a few seconds; nothing was changed."}]');
    end;

    /// <summary>Preserves the main errors chapter for Orchestrator.Playbook.Run and ends with the PreconditionFailed entry of #109 (verify before start).</summary>
    [Test]
    procedure Scenario_AC04_PlaybookRun_KeepsMainErrors()
    begin
        // Story #71, AC04 | Time: independent of Today/WorkDate | Risk: shared contract helpers.
        // [GIVEN] The errors chapter captured from main 6413d705.
        // [WHEN] The current contract is generated.
        // [THEN] All entries, their order, codes and text are identical; since #257 the type is write, so Foundation adds Retryable; #430 adds the PreconditionFailed entry for a step that tries again.
        AssertMainErrors("Message Type ori"::"Orchestrator.Playbook.Run",
            '[{"code":"MissingParameter","error":"Request must include \"playbookCode\" in the data payload or as the subject.","when":"Neither data.playbookCode nor subject was sent.","fix":"Send the playbook code in data.playbookCode or as subject."},{"code":"RecordNotFound","error":"No playbook has the code <playbookCode>.","when":"No Playbook ori exists with that code.","fix":"Send the code of an existing playbook."},{"code":"BusinessCentralError","error":"Step <stepNo> not found in playbook <playbookCode>.","when":"A Next Step No. of a step that ran points to a step that does not exist.","fix":"Fix the step chain of the playbook."},{"code":"BusinessCentralError","error":"<lock error text>, answered with status Error, instanceId, playbookCode, playbookStatus and anyStepExecuted.","when":"A deadlock, a lock timeout or a change by another user stopped the run outside a step. No step is run again automatically. A lock error inside a step is a failed step instead.","fix":"Read the Bifrost Playbook Step Log for instanceId to see what was saved, then decide whether running the playbook again is safe."},{"code":"PreconditionFailed","error":"Playbook <playbookCode> was not started: errors on enabled steps: <n>, warnings: <m>. <findings>","when":"The playbook does not verify: an enabled step has an error, or a warning while ignoreWarnings is not true. The answer names the findings in findings[] and the summary lists them.","fix":"Call Orchestrator.Playbook.Verify with the same playbookCode, fix the findings, then call again. A warning can be accepted on purpose with ignoreWarnings true; an error cannot."},{"code":"PreconditionFailed","error":"Playbook <playbookCode> has a step that tries again, and you cannot create a job queue entry. Nothing was run.","when":"A step has Retry Until Done and the caller lacks permission for job queue entries or scheduled tasks. The same code answers a playbook with such a step that is run inside another playbook.","fix":"Get the permission, or start the playbook with Orchestrator.Playbook.Enqueue instead of from a step."},{"code":"PermissionDenied","error":"Read permission denied for table 10035539.","when":"The caller has no right to read Playbook ori.","fix":"Ask an administrator to assign the permission set BIFROST Orchestr ori."},{"code":"Retryable","when":"A transient lock or deadlock caught while writing or posting. The error preserves Business Central''s original text. Uncaught errors are Retryable only for types with effect write.","fix":"Retry the same call after a few seconds; nothing was changed."}]');
    end;

    /// <summary>Preserves the main errors chapter for Orchestrator.Playbook.Schedule and ends with the PreconditionFailed entry of #109 (verify before start).</summary>
    [Test]
    procedure Scenario_AC04_PlaybookSchedule_KeepsMainErrors()
    begin
        // Story #71, AC04 | Time: independent of Today/WorkDate | Risk: shared contract helpers.
        // [GIVEN] The captured main errors plus Foundation Retryable, authorized by Gunnar on 2026-10-31 (#117),
        //         plus the use-time refusal of a template without a schedule (#322 AC02).
        // [WHEN] The current contract is generated.
        // [THEN] All entries, their order, codes and text are identical.
        AssertMainErrors("Message Type ori"::"Orchestrator.Playbook.Schedule",
            '[{"code":"MissingParameter","error":"Request must include \"playbookCode\" in the data payload or as the subject.","when":"Neither data.playbookCode nor subject was sent.","fix":"Send the playbook code in data.playbookCode or as subject."},{"code":"RecordNotFound","error":"No playbook has the code <playbookCode>.","when":"No Playbook ori exists with that code.","fix":"Send the code of an existing playbook."},{"code":"MissingParameter","error":"Request must include \"recurringTemplateCode\".","when":"data.recurringTemplateCode is missing or empty.","fix":"Send the code of a Recurring Template ori."},{"code":"PreconditionFailed","error":"Playbook <playbookCode> is already scheduled. Remove the existing orchestrator entry first.","when":"The playbook already has an orchestrator entry.","fix":"Open the playbook on the Playbook Card and choose Orchestrator Entry. To replace the schedule, set Blocked on that card, then delete the entry and send the call again. To keep the schedule, do nothing. nextStep has the SystemId of the entry."},{"code":"RecordNotFound","error":"No recurring template has the code <recurringTemplateCode>.","when":"No Recurring Template ori has that code.","fix":"Check the code with Data.Records.Get on table Recurring Template ori."},{"code":"PreconditionFailed","error":"Recurring template <recurringTemplateCode> has no schedule.","when":"The template has no weekday and no Next Run Date Formula, so nothing was scheduled.","fix":"Set at least one weekday or a Next Run Date Formula on the template, or send the code of a template that has a schedule."},{"code":"PreconditionFailed","error":"Playbook <playbookCode> was not started: errors on enabled steps: <n>, warnings: <m>. <findings>","when":"The playbook does not verify: an enabled step has an error, or a warning while ignoreWarnings is not true. The answer names the findings in findings[] and the summary lists them.","fix":"Call Orchestrator.Playbook.Verify with the same playbookCode, fix the findings, then call again. A warning can be accepted on purpose with ignoreWarnings true; an error cannot."},{"code":"PermissionDenied","error":"Read permission denied for table 10035539.","when":"The caller has no right to read Playbook ori.","fix":"Ask an administrator to assign the permission set BIFROST Orchestr ori."},{"code":"Retryable","when":"A transient lock or deadlock caught while writing or posting. The error preserves Business Central''s original text. Uncaught errors are Retryable only for types with effect write.","fix":"Retry the same call after a few seconds; nothing was changed."}]');
    end;

    /// <summary>Preserves the main errors chapter for Orchestrator.Email.Send.</summary>
    [Test]
    procedure Scenario_AC04_EmailSend_KeepsMainErrors()
    begin
        // Story #71, AC04 | Time: independent of Today/WorkDate | Risk: shared contract helpers.
        // [GIVEN] The errors chapter captured from main 6413d705.
        // [WHEN] The current contract is generated.
        // [THEN] All entries, their order, codes and text are identical; since #257 the type is write, so Foundation adds Retryable.
        AssertMainErrors("Message Type ori"::"Orchestrator.Email.Send",
            '[{"code":"MissingParameter","error":"\"outboxSystemId\" (GUID from Email.Draft.Set response) is required in data or as subject.","when":"data.outboxSystemId is missing or not a GUID, and subject is not a GUID.","fix":"Send the outboxSystemId of the draft."},{"code":"RecordNotFound","error":"No email draft in the outbox has the SystemId <outboxSystemId>.","when":"No Email Outbox entry has that SystemId.","fix":"Send the outboxSystemId from the Email.Draft.Set answer."},{"code":"PermissionDenied","error":"Only the user who created the draft, or a user with the permission set BIFROST EmailSnd ori, can send it.","when":"The caller did not create the draft and has neither the permission set BIFROST EmailSnd ori nor SUPER.","fix":"Ask the user who created the draft to send it, or ask an administrator to assign the permission set BIFROST EmailSnd ori."},{"code":"BusinessCentralError","error":"The email was not sent. Reason: <reason from the Email Outbox>","when":"Business Central tried to send the email and failed. Without a reason in the Email Outbox the text is only \"The email was not sent.\" The draft stays in the Email Outbox.","fix":"Open the Email Outbox, correct the cause and send the same outboxSystemId again."},{"code":"BusinessCentralError","error":"Business Central''s own error text","when":"Business Central refuses before it tries to send, for example because the email account of the draft was deleted or the email is already queued.","fix":"Correct what the error names. Do not send an email again that is already queued."},{"code":"PermissionDenied","error":"Read permission denied for table 8888.","when":"The caller has no right to read Email Outbox.","fix":"Ask an administrator for a permission set that reads the table."},{"code":"Retryable","when":"A transient lock or deadlock caught while writing or posting. The error preserves Business Central''s original text. Uncaught errors are Retryable only for types with effect write.","fix":"Retry the same call after a few seconds; nothing was changed."}]');
    end;

    /// <summary>Preserves the main errors chapter for Orchestrator.Entry.Register.</summary>
    [Test]
    procedure Scenario_AC04_EntryRegister_KeepsMainErrors()
    begin
        // Story #71, AC04 | Time: independent of Today/WorkDate | Risk: shared contract helpers.
        // [GIVEN] The errors chapter captured from main 6413d705.
        // [WHEN] The current contract is generated.
        // [THEN] All entries, their order, codes and text are identical; since #257 the type is write, so Foundation adds Retryable.
        AssertMainErrors("Message Type ori"::"Orchestrator.Entry.Register",
            '[{"code":"MissingParameter","error":"Request must include \"jobQueueEntryId\" (GUID) in the data payload or the Job Queue Entry ID as the subject.","when":"data.jobQueueEntryId is missing or not a GUID, and subject is not a GUID.","fix":"Send the ID of the Job Queue Entry."},{"code":"RecordNotFound","error":"No Job Queue Entry has the ID <jobQueueEntryId>.","when":"No Job Queue Entry has that ID.","fix":"Send the ID of the Job Queue Entry, not its SystemId."},{"code":"BusinessCentralError","error":"The Job Queue Orchestrator Management Job Queue Entry cannot be one of the Job Queue Orchestrator Entries.","when":"The ID is the orchestrator''s own management Job Queue Entry.","fix":"Register a different Job Queue Entry."},{"code":"PermissionDenied","error":"Read permission denied for table 472.","when":"The caller has no right to read Job Queue Entry.","fix":"Ask an administrator for a permission set that reads the table."},{"code":"Retryable","when":"A transient lock or deadlock caught while writing or posting. The error preserves Business Central''s original text. Uncaught errors are Retryable only for types with effect write.","fix":"Retry the same call after a few seconds; nothing was changed."}]');
    end;

    /// <summary>Preserves the main errors chapter for Orchestrator.Entry.Restart.</summary>
    [Test]
    procedure Scenario_AC04_EntryRestart_KeepsMainErrors()
    begin
        // Story #71, AC04 | Time: independent of Today/WorkDate | Risk: shared contract helpers.
        // [GIVEN] The errors chapter captured from main 6413d705.
        // [WHEN] The current contract is generated.
        // [THEN] All entries, their order, codes and text are identical; since #257 the type is write, so Foundation adds Retryable.
        AssertMainErrors("Message Type ori"::"Orchestrator.Entry.Restart",
            '[{"code":"MissingParameter","error":"Request must include \"id\" (GUID) in the data payload or as the subject.","when":"data.id is missing or not a GUID, and subject is not a GUID.","fix":"Send the SystemId of the Scheduled Entry ori in data.id or as subject."},{"code":"RecordNotFound","error":"No orchestrator entry has the ID <id>.","when":"No Scheduled Entry ori has that SystemId or ID.","fix":"Send the SystemId or ID of an existing orchestrator entry."},{"code":"BusinessCentralError","error":"Business Central''s own error text","when":"The Job Queue Entry cannot be restarted or created.","fix":"Check the entry''s object to run and the scheduler setup."},{"code":"PermissionDenied","error":"Read permission denied for table 10035535.","when":"The caller has no right to read Scheduled Entry ori.","fix":"Ask an administrator to assign the permission set BIFROST Orchestr ori."},{"code":"Retryable","when":"A transient lock or deadlock caught while writing or posting. The error preserves Business Central''s original text. Uncaught errors are Retryable only for types with effect write.","fix":"Retry the same call after a few seconds; nothing was changed."}]');
    end;

    /// <summary>Preserves the main errors chapter for Orchestrator.Entry.Run.</summary>
    [Test]
    procedure Scenario_AC04_EntryRun_KeepsMainErrors()
    begin
        // Story #71, AC04 | Time: independent of Today/WorkDate | Risk: shared contract helpers.
        // [GIVEN] The errors chapter captured from main 6413d705.
        // [WHEN] The current contract is generated.
        // [THEN] All entries, their order, codes and text are identical.
        AssertMainErrors("Message Type ori"::"Orchestrator.Entry.Run",
            '[{"code":"MissingParameter","error":"Request must include \"id\" (GUID) in the data payload or as the subject.","when":"data.id is missing or not a GUID, and subject is not a GUID.","fix":"Send the SystemId of the Scheduled Entry ori in data.id or as subject."},{"code":"RecordNotFound","error":"No orchestrator entry has the ID <id>.","when":"No Scheduled Entry ori has that SystemId or ID.","fix":"Send the SystemId or ID of an existing orchestrator entry."},{"code":"PermissionDenied","error":"Read permission denied for table 10035535.","when":"The caller has no right to read Scheduled Entry ori.","fix":"Ask an administrator to assign the permission set BIFROST Orchestr ori."}]');
    end;

    /// <summary>Preserves the main errors chapter for Orchestrator.Entry.Schedule.</summary>
    [Test]
    procedure Scenario_AC04_EntrySchedule_KeepsMainErrors()
    begin
        // Story #71, AC04 | Time: independent of Today/WorkDate | Risk: shared contract helpers.
        // [GIVEN] The errors chapter captured from main 6413d705.
        // [WHEN] The current contract is generated.
        // [THEN] All entries, their order, codes and text are identical; since #257 the type is write, so Foundation adds Retryable.
        AssertMainErrors("Message Type ori"::"Orchestrator.Entry.Schedule",
            '[{"code":"MissingParameter","error":"Request must include \"id\" (GUID) in the data payload or as the subject.","when":"data.id is missing or not a GUID, and subject is not a GUID.","fix":"Send the SystemId of the Scheduled Entry ori in data.id or as subject."},{"code":"RecordNotFound","error":"No orchestrator entry has the ID <id>.","when":"No Scheduled Entry ori has that SystemId or ID.","fix":"Send the SystemId or ID of an existing orchestrator entry."},{"code":"BusinessCentralError","error":"Business Central''s own error text","when":"The entry is blocked (Business Central''s TestField error on Blocked).","fix":"Unblock the entry first."},{"code":"BusinessCentralError","error":"Business Central''s own error text","when":"The local scheduling fails.","fix":"Check the entry''s object to run and the scheduler setup."},{"code":"PermissionDenied","error":"Read permission denied for table 10035535.","when":"The caller has no right to read Scheduled Entry ori.","fix":"Ask an administrator to assign the permission set BIFROST Orchestr ori."},{"code":"Retryable","when":"A transient lock or deadlock caught while writing or posting. The error preserves Business Central''s original text. Uncaught errors are Retryable only for types with effect write.","fix":"Retry the same call after a few seconds; nothing was changed."}]');
    end;

    /// <summary>Preserves the main errors chapter for Orchestrator.Status.Get.</summary>
    [Test]
    procedure Scenario_AC04_StatusGet_KeepsMainErrors()
    begin
        // Story #71, AC04 | Time: independent of Today/WorkDate | Risk: shared contract helpers.
        // [GIVEN] The errors chapter captured from main 6413d705.
        // [WHEN] The current contract is generated.
        // [THEN] All entries, their order, codes and text are identical.
        AssertMainErrors("Message Type ori"::"Orchestrator.Status.Get",
            '[{"code":"BusinessCentralError","error":"Business Central''s own error text","when":"The scheduler setup cannot be read.","fix":"Check the orchestrator setup."}]');
    end;

    /// <summary>Preserves the main errors chapter for Orchestrator.Status.RestartIfNeeded.</summary>
    [Test]
    procedure Scenario_AC04_StatusRestartIfNeeded_KeepsMainErrors()
    begin
        // Story #71, AC04 | Time: independent of Today/WorkDate | Risk: shared contract helpers.
        // [GIVEN] The errors chapter captured from main 6413d705.
        // [WHEN] The current contract is generated.
        // [THEN] All entries, their order, codes and text are identical; since #257 the type is write, so Foundation adds Retryable.
        AssertMainErrors("Message Type ori"::"Orchestrator.Status.RestartIfNeeded",
            '[{"code":"BusinessCentralError","error":"Business Central''s own error text","when":"The scheduler cannot be inspected or restarted.","fix":"Check scheduler setup and Job Queue permissions."},{"code":"PermissionDenied","error":"Read permission denied for table 10035536.","when":"The caller has no right to read Scheduler Setup ori.","fix":"Ask an administrator to assign the permission set BIFROST Orchestr ori."},{"code":"Retryable","when":"A transient lock or deadlock caught while writing or posting. The error preserves Business Central''s original text. Uncaught errors are Retryable only for types with effect write.","fix":"Retry the same call after a few seconds; nothing was changed."}]');
    end;

    /// <summary>Preserves the main errors chapter for Orchestrator.Status.Restart.</summary>
    [Test]
    procedure Scenario_AC04_StatusRestart_KeepsMainErrors()
    begin
        // Story #71, AC04 | Time: independent of Today/WorkDate | Risk: shared contract helpers.
        // [GIVEN] The errors chapter captured from main 6413d705.
        // [WHEN] The current contract is generated.
        // [THEN] All entries, their order, codes and text are identical; since #257 the type is write, so Foundation adds Retryable.
        AssertMainErrors("Message Type ori"::"Orchestrator.Status.Restart",
            '[{"code":"BusinessCentralError","error":"Business Central''s own error text","when":"The scheduler cannot be restarted.","fix":"Check scheduler setup and Job Queue permissions."},{"code":"PermissionDenied","error":"Read permission denied for table 10035536.","when":"The caller has no right to read Scheduler Setup ori.","fix":"Ask an administrator to assign the permission set BIFROST Orchestr ori."},{"code":"Retryable","when":"A transient lock or deadlock caught while writing or posting. The error preserves Business Central''s original text. Uncaught errors are Retryable only for types with effect write.","fix":"Retry the same call after a few seconds; nothing was changed."}]');
    end;

    /// <summary>Preserves the main errors chapter for Orchestrator.Telegram.Message.</summary>
    [Test]
    procedure Scenario_AC04_TelegramMessage_KeepsMainErrors()
    begin
        // Story #71, AC04 | Time: independent of Today/WorkDate | Risk: shared contract helpers.
        // [GIVEN] The existing help texts and the setup refusal contract of #623.
        // [WHEN] The current contract is generated.
        // [THEN] The three setup rows use PreconditionFailed; missing setup shares the chat ID row; other errors retain their texts and codes.
        AssertMainErrors("Message Type ori"::"Orchestrator.Telegram.Message",
            '[{"code":"PreconditionFailed","error":"HTTP client requests are not enabled for this extension. Enable Allow HttpClient Requests in Extension Settings before sending Telegram messages.","when":"Allow HttpClient Requests is off for Bifrost Orchestrator.","fix":"Enable it in Extension Settings (page 2500)."},{"code":"PreconditionFailed","error":"Telegram Bot Token is not configured in Orchestrator Setup.","when":"No bot token is stored.","fix":"Set the Telegram Bot Token in the Orchestrator setup."},{"code":"PreconditionFailed","error":"No Telegram Chat ID configured for the current user. Set it in Bifrost User Setup.","when":"The calling user has no Bifrost User Setup record or its Telegram Chat ID is empty.","fix":"Set the Telegram Chat ID in Bifrost User Setup."},{"code":"MissingParameter","error":"\"message\" is required in the request data.","when":"data.message is missing or empty.","fix":"Send the text in data.message."},{"code":"BusinessCentralError","error":"Failed to send Telegram message to Chat ID <chatId>. Response: <Telegram response>","when":"Telegram rejected the request.","fix":"Read the Telegram response and correct the message or the configuration."},{"code":"InvalidParameterFormat","error":"\"message\" must be a text value, not an object or an array.","when":"data.message is an object or array.","fix":"Send the text of the message in data.message."},{"code":"PermissionDenied","error":"Read permission denied for table USERSETUP.","when":"The caller has no right to read User Setup ori.","fix":"Ask an administrator to assign the permission set BIFROST Read ori."},{"code":"Retryable","when":"A transient lock or deadlock caught while writing or posting. The error preserves Business Central''s original text. Uncaught errors are Retryable only for types with effect write.","fix":"Retry the same call after a few seconds; nothing was changed."}]');
    end;

    local procedure AssertMainErrors(MessageType: Enum "Message Type ori"; ExpectedJson: Text)
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Contract: JsonObject;
        Actual: JsonToken;
        Expected: JsonToken;
        ActualText: Text;
        ExpectedText: Text;
    begin
        Assert.IsTrue(ContractMgt.GetContract(MessageType, Contract), 'Contract exists');
        Assert.IsTrue(Contract.Get('errors', Actual), 'Errors chapter exists');
        Assert.IsTrue(Expected.ReadFrom(ExpectedJson), 'Valid captured main fixture');
        // Foundation owns the shared Retryable entry; its when/fix wording changes with Foundation (#1458, core#1497).
        // Keep the entry (code, position) but compare only this app's own entries byte for byte.
        NormalizeFoundationRetryable(Actual);
        NormalizeFoundationRetryable(Expected);
        Actual.WriteTo(ActualText);
        Expected.WriteTo(ExpectedText);
        Assert.AreEqual(ExpectedText, ActualText, 'Errors chapter matches main byte for byte (Foundation Retryable wording excluded)');
    end;

    local procedure NormalizeFoundationRetryable(Errors: JsonToken)
    var
        Entry: JsonToken;
        CodeToken: JsonToken;
        EntryObject: JsonObject;
    begin
        foreach Entry in Errors.AsArray() do begin
            EntryObject := Entry.AsObject();
            if EntryObject.Get('code', CodeToken) then
                if CodeToken.AsValue().AsText() = 'Retryable' then begin
                    Assert.IsTrue(EntryObject.Contains('when'), 'Foundation Retryable entry has a when text');
                    EntryObject.Replace('when', '<Foundation text>');
                    if EntryObject.Contains('fix') then
                        EntryObject.Replace('fix', '<Foundation text>');
                end;
        end;
    end;

    local procedure AssertContract(MessageType: Enum "Message Type ori"; Name: Text)
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Discovery: Interface "Msg Discovery ori";
        Contract: JsonObject;
        EffectToken: JsonToken;
    begin
        Assert.IsTrue(ContractMgt.GetContract(MessageType, Contract), Name + ' contract');
        Assert.IsTrue(Contract.Contains('envelope'), Name + ' envelope');
        Assert.IsTrue(Contract.Contains('response'), Name + ' response');
        Assert.IsTrue(Contract.Contains('errors'), Name + ' errors');
        Assert.IsTrue(Contract.Get('effect', EffectToken), Name + ' effect');
        Assert.IsTrue(EffectToken.AsObject().Contains('effect'), Name + ' effect kind');
        Discovery := MessageType;
        Assert.AreNotEqual('', Discovery.GetKeywords(), Name + ' keywords');
        Assert.AreNotEqual('', Discovery.GetSelectionDescription(), Name + ' selection');
    end;

    local procedure AssertEffect(MessageType: Enum "Message Type ori"; Name: Text; ExpectedEffect: Text; NamesCommit: Boolean)
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Contract: JsonObject;
        EffectToken: JsonToken;
        ValueToken: JsonToken;
    begin
        Assert.IsTrue(ContractMgt.GetContract(MessageType, Contract), Name + ' contract');
        Contract.Get('effect', EffectToken);
        EffectToken.AsObject().Get('effect', ValueToken);
        Assert.AreEqual(ExpectedEffect, ValueToken.AsValue().AsText(), Name + ' effect');
        if NamesCommit then begin
            EffectToken.AsObject().Get('changes', ValueToken);
            Assert.IsTrue(ValueToken.AsValue().AsText().Contains('commit'), Name + ' changes names the commit');
            Assert.IsTrue(ValueToken.AsValue().AsText().Contains('Omit Commit guard'), Name + ' changes names the Omit Commit guard');
        end;
    end;

    [Test]
    procedure M19_EmailSend_Refused()
    var
        Outbox: Record "Email Outbox";
        Refusal: Codeunit "Orch Dispatch Helper ori";
        Email: Codeunit Email;
        EmailMessage: Codeunit "Email Message";
    begin
        // Issue #529: a caller without the right is refused; the same caller with only that right gets past it.
        EmailMessage.Create('orch529@example.com', 'Orch 529', 'Never sent');
        Email.SaveAsDraft(EmailMessage);
        Outbox.FindLast();
        Refusal.ProtectValue('orch529@example.com');
        Refusal.ProtectValue('Never sent');
        Refusal.ExpectStandardNextStep();
        Refusal.AssertRefused("Message Type ori"::"Orchestrator.Email.Send", '{"outboxSystemId":"' + Format(Outbox.SystemId) + '"}', Database::"Email Outbox", true, 'Orch T Outbox ori', '{"outboxSystemId":"{11111111-2222-3333-4444-555555555555}"}', 'No email draft in the outbox has the SystemId');
        if not Outbox.GetBySystemId(Outbox.SystemId) then
            Error('The draft was sent or removed');
        Outbox.Delete(true);
    end;
}
