namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.Threading;
using System.Upgrade;
using System.TestLibraries.Utilities;

/// <summary>
/// Issue #350: the Client Credentials feature is removed. Covers the upgrade step (stored secrets, field 280, obsolete
/// table) and the in-process restart, release and schedule paths of an entry that used to carry a credential code.
/// Test-only literal values are stored and never printed. TestHttpRequestPolicy blocks every outbound request, so a scheduling path that called an API would fail (the HttpClientHandler attribute is OnPrem-only).
/// </summary>
codeunit 96465 "Client Cred Removal Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;
    TestHttpRequestPolicy = BlockOutboundRequests;

    var
        Assert: Codeunit "Library Assert";
        Secrets: Codeunit "Secrets ori";
        FirstCodeTok: Label 'BIFT350-A', Locked = true;
        SecondCodeTok: Label 'BIFT350-B', Locked = true;
        OrphanSecretCodeTok: Label 'CREDENTIAL-BIFT350-ORPHAN-CLIENT-ID', Locked = true;
        FirstIdCodeTok: Label 'CREDENTIAL-BIFT350-A-CLIENT-ID', Locked = true;
        FirstSecretCodeTok: Label 'CREDENTIAL-BIFT350-A-CLIENT-SECRET', Locked = true;
        SecondIdCodeTok: Label 'CREDENTIAL-BIFT350-B-CLIENT-ID', Locked = true;
        SecondSecretCodeTok: Label 'CREDENTIAL-BIFT350-B-CLIENT-SECRET', Locked = true;
        FakeValueTok: Label 'bift350-fake-value', Locked = true;
        RemoveClientCredentialsTagTok: Label 'ORI-350-REMOVE-CLIENT-CREDENTIALS-20261215', Locked = true;

    [Test]
    procedure UpgradeRemovesStoredSecretsFieldAndRows()
    var
        AppSecret: Record "App Secret ori";
        EntryA: Record "Scheduled Entry ori";
        EntryB: Record "Scheduled Entry ori";
#pragma warning disable AL0432
        ClientCredentials: Record "Client Credentials ori";
#pragma warning restore AL0432
        AppUpgrade: Codeunit "App Upgrade ori";
        UpgradeTag: Codeunit "Upgrade Tag";
        RowCountAfterFirstRun: Integer;
    begin
        // [SCENARIO] The upgrade step clears every CREDENTIAL-* secret, blanks field 280 and empties the table, once

        // [GIVEN] two credential rows with set fake secrets, an orphan registration, a Telegram token, two entries with field 280 set
        CleanUp();
        SeedCredential(FirstCodeTok, FirstIdCodeTok, FirstSecretCodeTok);
        SeedCredential(SecondCodeTok, SecondIdCodeTok, SecondSecretCodeTok);
        RegisterAndStore(OrphanSecretCodeTok);
        Secrets.RegisterTelegramBotToken();
        StoreFake(Secrets.TelegramBotTokenCode());
        CreateEntry(EntryA, FirstCodeTok);
        CreateEntry(EntryB, SecondCodeTok);
        if UpgradeTag.HasUpgradeTag(RemoveClientCredentialsTagTok) then
            UpgradeTag.SetSkippedUpgrade(RemoveClientCredentialsTagTok, false);

        // [WHEN] the upgrade step runs
        AppUpgrade.RemoveClientCredentials();

        // [THEN] no CREDENTIAL-* registry row is left for this app and no code is set
        AppSecret.SetRange("App Id", Secrets.GetAppId());
        AppSecret.SetFilter("Secret Code", 'CREDENTIAL-*');
        Assert.IsTrue(AppSecret.IsEmpty(), 'No CREDENTIAL-* registration may remain');
        Assert.IsFalse(IsSecretSet(FirstIdCodeTok), 'First client id must be cleared');
        Assert.IsFalse(IsSecretSet(FirstSecretCodeTok), 'First client secret must be cleared');
        Assert.IsFalse(IsSecretSet(SecondIdCodeTok), 'Second client id must be cleared');
        Assert.IsFalse(IsSecretSet(SecondSecretCodeTok), 'Second client secret must be cleared');
        Assert.IsFalse(IsSecretSet(OrphanSecretCodeTok), 'The orphan secret must be cleared');

        // [THEN] the Telegram bot token is untouched
        Assert.IsTrue(Secrets.IsTelegramBotTokenSet(), 'The Telegram bot token must stay set');

        // [THEN] field 280 is blank on both entries and the table is empty
        EntryA.Get(EntryA.ID);
        EntryB.Get(EntryB.ID);
#pragma warning disable AL0432
        Assert.AreEqual('', EntryA."Client Credentials Code", 'Field 280 must be blank on entry A');
        Assert.AreEqual('', EntryB."Client Credentials Code", 'Field 280 must be blank on entry B');
        Assert.IsTrue(ClientCredentials.IsEmpty(), 'The Client Credentials table must be empty');
#pragma warning restore AL0432

        // [WHEN] a second run happens
        AppSecret.SetRange("Secret Code");
        RowCountAfterFirstRun := AppSecret.Count();
        AppUpgrade.RemoveClientCredentials();

        // [THEN] nothing changes
        Assert.AreEqual(RowCountAfterFirstRun, AppSecret.Count(), 'A second run must change nothing');
        Assert.IsTrue(Secrets.IsTelegramBotTokenSet(), 'The Telegram bot token must still be set after the second run');
        CleanUp();
    end;

    [Test]
    procedure ErroredEntryRestartsInProcessAndCountsTheError()
    var
        Entry: Record "Scheduled Entry ori";
        JobQueueEntry: Record "Job Queue Entry";
        Handler: Codeunit "Scheduler Handler ori";
        ErrorsBefore: Integer;
    begin
        // [SCENARIO] An entry whose Job Queue Entry is in Error is restarted in-process, without any HTTP request

        // [GIVEN] an entry that used to carry a credential code (now blank) and an errored Job Queue Entry
        CleanUp();
        CreateEntry(Entry, '');
        Entry."Retry Policy" := Entry."Retry Policy"::Always;
        Entry.Modify();
        InsertJobQueueEntry(Entry, JobQueueEntry, JobQueueEntry.Status::Error);
        ErrorsBefore := Entry."Errors Since Last Success";

        // [WHEN] the scheduler handles the entry
        Handler.ScheduleTask(Entry);

        // [THEN] the Job Queue Entry has left Error and the error counter grew by one
        JobQueueEntry.Get(Entry.ID);
        Assert.AreNotEqual(JobQueueEntry.Status::Error, JobQueueEntry.Status, 'The Job Queue Entry must leave Error');
        Entry.Get(Entry.ID);
        Assert.AreEqual(ErrorsBefore + 1, Entry."Errors Since Last Success", 'Errors Since Last Success must grow by one');
        CleanUp();
    end;

    [Test]
    procedure OnHoldEntryBecomesReadyInProcess()
    var
        Entry: Record "Scheduled Entry ori";
        JobQueueEntry: Record "Job Queue Entry";
        Handler: Codeunit "Scheduler Handler ori";
    begin
        // [SCENARIO] An On Hold Job Queue Entry is set to Ready in-process

        // [GIVEN] an entry with an On Hold Job Queue Entry
        CleanUp();
        CreateEntry(Entry, '');
        InsertJobQueueEntry(Entry, JobQueueEntry, JobQueueEntry.Status::"On Hold");

        // [WHEN] the scheduler handles the entry
        Handler.ScheduleTask(Entry);

        // [THEN] the Job Queue Entry is no longer On Hold
        JobQueueEntry.Get(Entry.ID);
        Assert.AreNotEqual(JobQueueEntry.Status::"On Hold", JobQueueEntry.Status, 'The Job Queue Entry must leave On Hold');
        CleanUp();
    end;

    [Test]
    procedure ScheduleNowRecreatesTheJobQueueEntry()
    var
        Entry: Record "Scheduled Entry ori";
        JobQueueEntry: Record "Job Queue Entry";
        Handler: Codeunit "Scheduler Handler ori";
    begin
        // [SCENARIO] Schedule Now drops and creates the Job Queue Entry in-process

        // [GIVEN] an entry without a Job Queue Entry
        CleanUp();
        CreateEntry(Entry, '');
        Assert.IsFalse(JobQueueEntry.Get(Entry.ID), 'No Job Queue Entry may exist before scheduling');

        // [WHEN] Schedule Now runs
        Entry.DeleteJobQueueEntry();
        Handler.ScheduleTask(Entry, true);

        // [THEN] a Job Queue Entry exists for the entry
        Assert.IsTrue(JobQueueEntry.Get(Entry.ID), 'A Job Queue Entry must be created');
        CleanUp();
    end;

    local procedure CreateEntry(var Entry: Record "Scheduled Entry ori"; CredentialCode: Code[50])
    begin
        Entry.Init();
        Entry.ID := CreateGuid();
        Entry."Object Type to Run" := Entry."Object Type to Run"::Codeunit;
        Entry."Object ID to Run" := Codeunit::"Scheduler Handler ori";
        Entry."Run on Mondays" := true;
        Entry."Run on Tuesdays" := true;
        Entry."Run on Wednesdays" := true;
        Entry."Run on Thursdays" := true;
        Entry."Run on Fridays" := true;
        Entry."Run on Saturdays" := true;
        Entry."Run on Sundays" := true;
        Entry."No. of Minutes between Runs" := 60;
        Entry."Earliest Start Date/Time" := CurrentDateTime() - 60000;
        Entry.Description := 'BIFT350';
        if CredentialCode <> '' then
#pragma warning disable AL0432
            Entry."Client Credentials Code" := CredentialCode;
#pragma warning restore AL0432
        Entry.Insert();
    end;

    local procedure InsertJobQueueEntry(Entry: Record "Scheduled Entry ori"; var JobQueueEntry: Record "Job Queue Entry"; Status: Option)
    begin
        JobQueueEntry.Init();
        JobQueueEntry.ID := Entry.ID;
        JobQueueEntry."Object Type to Run" := Entry."Object Type to Run";
        JobQueueEntry."Object ID to Run" := Entry."Object ID to Run";
        JobQueueEntry."Recurring Job" := true;
        JobQueueEntry."Run on Mondays" := true;
        JobQueueEntry."Run on Tuesdays" := true;
        JobQueueEntry."Run on Wednesdays" := true;
        JobQueueEntry."Run on Thursdays" := true;
        JobQueueEntry."Run on Fridays" := true;
        JobQueueEntry."Run on Saturdays" := true;
        JobQueueEntry."Run on Sundays" := true;
        JobQueueEntry."No. of Minutes between Runs" := 60;
        JobQueueEntry.Status := Status;
        JobQueueEntry.Insert(false);
    end;

    local procedure SeedCredential(CredentialCode: Code[50]; IdCode: Code[50]; SecretCode: Code[50])
    var
#pragma warning disable AL0432
        ClientCredentials: Record "Client Credentials ori";
#pragma warning restore AL0432
    begin
        ClientCredentials.Init();
        ClientCredentials.Code := CredentialCode;
        ClientCredentials.Description := CredentialCode;
#pragma warning disable AL0432
        ClientCredentials.Insert(false);
#pragma warning restore AL0432
        RegisterAndStore(IdCode);
        RegisterAndStore(SecretCode);
    end;

    local procedure RegisterAndStore(SecretCode: Code[50])
    var
        AppSecret: Record "App Secret ori";
    begin
        // The secret store only lets an app register its own secrets, so the registry row is seeded directly.
        AppSecret.Init();
        AppSecret."App Id" := Secrets.GetAppId();
        AppSecret."Secret Code" := SecretCode;
        AppSecret.Description := 'BIFT350 test secret';
        AppSecret.Scope := "Secret Scope ori"::Company;
        if not AppSecret.Insert(false) then
            AppSecret.Modify(false);
        StoreFake(SecretCode);
    end;

    local procedure IsSecretSet(SecretCode: Code[50]): Boolean
    var
        Value: SecretText;
    begin
        exit(Secrets.TryGetSecret(SecretCode, Value));
    end;

    local procedure StoreFake(SecretCode: Code[50])
    var
        Value: SecretText;
        ValueText: Text;
    begin
        ValueText := FakeValueTok;
        Value := ValueText;
        Secrets.SetSecret(SecretCode, Value);
    end;

    local procedure CleanUp()
    var
        Entry: Record "Scheduled Entry ori";
        JobQueueEntry: Record "Job Queue Entry";
#pragma warning disable AL0432
        ClientCredentials: Record "Client Credentials ori";
#pragma warning restore AL0432
        AppSecret: Record "App Secret ori";
    begin
        Entry.SetRange(Description, 'BIFT350');
        if Entry.FindSet() then
            repeat
                if JobQueueEntry.Get(Entry.ID) then
                    JobQueueEntry.Delete(false);
            until Entry.Next() = 0;
        Entry.DeleteAll(false);
#pragma warning disable AL0432
        ClientCredentials.DeleteAll(false);
#pragma warning restore AL0432
        AppSecret.SetRange("App Id", Secrets.GetAppId());
        AppSecret.SetFilter("Secret Code", 'CREDENTIAL-BIFT350-*');
        if AppSecret.FindSet() then
            repeat
                Secrets.ClearSecret(AppSecret."Secret Code");
                AppSecret.Delete(false);
            until AppSecret.Next() = 0;
    end;
}
