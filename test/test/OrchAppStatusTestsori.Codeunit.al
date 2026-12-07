namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.Environment.Configuration;
using System.TestLibraries.Utilities;
using System.Utilities;

/// <summary>Issue #305: app-owned setup status through the Dispatcher in both supported languages.</summary>
codeunit 96493 "Orch App Status Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;
    RequiredTestIsolation = Disabled;

    var
        Assert: Codeunit "Library Assert";

    /// <summary>Verifies MissingSetup through Help.Apps.Get in language 1033 and restores all fixtures.</summary>
    [Test]
    procedure MissingSetup1033()
    begin
        // #305 AC1-AC6 | Time: independent of Today/WorkDate | Risk: isolated subscriber and wrong-app answers.
        VerifyScenario(0, 1033);
    end;

    /// <summary>Verifies MissingSetup through Help.Apps.Get in language 1039 and restores all fixtures.</summary>
    [Test]
    procedure MissingSetup1039()
    begin
        // #305 AC1-AC6 | Time: independent of Today/WorkDate | Risk: isolated subscriber and wrong-app answers.
        VerifyScenario(0, 1039);
    end;

    /// <summary>Verifies MissingUser through Help.Apps.Get in language 1033 and restores all fixtures.</summary>
    [Test]
    procedure MissingUser1033()
    begin
        // #305 AC1-AC6 | Time: independent of Today/WorkDate | Risk: isolated subscriber and wrong-app answers.
        VerifyScenario(1, 1033);
    end;

    /// <summary>Verifies MissingUser through Help.Apps.Get in language 1039 and restores all fixtures.</summary>
    [Test]
    procedure MissingUser1039()
    begin
        // #305 AC1-AC6 | Time: independent of Today/WorkDate | Risk: isolated subscriber and wrong-app answers.
        VerifyScenario(1, 1039);
    end;

    /// <summary>Verifies Ready through Help.Apps.Get in language 1033 and restores all fixtures.</summary>
    [Test]
    procedure Ready1033()
    begin
        // #305 AC1-AC6 | Time: independent of Today/WorkDate | Risk: isolated subscriber and wrong-app answers.
        VerifyScenario(2, 1033);
    end;

    /// <summary>Verifies Ready through Help.Apps.Get in language 1039 and restores all fixtures.</summary>
    [Test]
    procedure Ready1039()
    begin
        // #305 AC1-AC6 | Time: independent of Today/WorkDate | Risk: isolated subscriber and wrong-app answers.
        VerifyScenario(2, 1039);
    end;

    /// <summary>Verifies OtherAppIgnored through Help.Apps.Get in language 1033 and restores all fixtures.</summary>
    [Test]
    procedure OtherAppIgnored1033()
    begin
        // #305 AC1-AC6 | Time: independent of Today/WorkDate | Risk: isolated subscriber and wrong-app answers.
        VerifyScenario(3, 1033);
    end;

    /// <summary>Verifies OtherAppIgnored through Help.Apps.Get in language 1039 and restores all fixtures.</summary>
    [Test]
    procedure OtherAppIgnored1039()
    begin
        // #305 AC1-AC6 | Time: independent of Today/WorkDate | Risk: isolated subscriber and wrong-app answers.
        VerifyScenario(3, 1039);
    end;

    local procedure VerifyScenario(Scenario: Integer; LanguageId: Integer)
    var
        Setup: Record "Scheduler Setup ori";
        SavedSetup: Record "Scheduler Setup ori";
        AppSetting: Record "NAV App Setting";
        SavedAppSetting: Record "NAV App Setting";
        Registry: Codeunit "App Registry ori";
        Entry: JsonObject;
        Overview: JsonObject;
        Token: JsonToken;
        Step: JsonObject;
        Steps: JsonArray;
        PreviousLanguage: Integer;
        HadSetup: Boolean;
        HadAppSetting: Boolean;
        SetupUnchanged: Boolean;
        FoundationId: Guid;
        Subject: Text[250];
        ExpectedNextStep: Text;
        ExpectedStep: Text;
    begin
        // [GIVEN] Our tenant's saved settings; no HTTP is permitted during the test.
        HadSetup := SavedSetup.Get();
        FoundationId := Registry.GetFoundationAppId();
        HadAppSetting := SavedAppSetting.Get(FoundationId);
        if HadAppSetting then
            AppSetting := SavedAppSetting
        else begin
            AppSetting.Init();
            AppSetting."App ID" := FoundationId;
            AppSetting.Insert();
        end;
        AppSetting."Allow HttpClient Requests" := false;
        AppSetting.Modify();
        if Setup.Get() then
            Setup.Delete(false);
        if Scenario <> 0 then begin
            Setup.Init();
            if Scenario >= 2 then
                Setup."Job Queue User ID" := CopyStr(UserId(), 1, MaxStrLen(Setup."Job Queue User ID"));
            Setup.Insert(false);
        end;
        Commit();
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        Subject := 'Bifrost Orchestrator';
        if Scenario = 3 then
            Subject := 'Bifrost Foundation';
        // [WHEN] The real Dispatcher invokes the installed status subscriber, without catalogue HTTP.
        Entry := Dispatch(Subject, LanguageId);
        Overview := Dispatch('', LanguageId);
        Setup.Reset();
        if Scenario = 0 then
            SetupUnchanged := not Setup.Get()
        else
            if Setup.Get() then
                SetupUnchanged := (Setup."Job Queue Category Code" = '') and
                    (Setup."Job Queue User ID" = CopyStr(UserId(), 1, MaxStrLen(Setup."Job Queue User ID")));
        if Scenario = 1 then
            SetupUnchanged := Setup.Get() and (Setup."Job Queue User ID" = '');
        // Restore fixtures before any assertion, including when the returned answer is wrong.
        GlobalLanguage(PreviousLanguage);
        if Setup.Get() then
            Setup.Delete(false);
        if HadSetup then begin
            Setup := SavedSetup;
            Setup.Insert(false, true);
        end;
        AppSetting.Get(FoundationId);
        if HadAppSetting then begin
            AppSetting := SavedAppSetting;
            AppSetting.Modify();
        end else
            AppSetting.Delete();
        Commit();
        // [THEN] The subscriber did not initialize setup, change fields or answer another app.
        Assert.IsTrue(SetupUnchanged, 'Help.Apps.Get must not create or change scheduler setup.');
        if Scenario = 3 then begin
            Assert.AreEqual('assistedSetup', TextOf(Entry, 'statusSource'), 'Another app must keep its own status source.');
            Assert.IsFalse(Entry.Contains('setupSteps'), 'Orchestrator steps must not leak into another app.');
            exit;
        end;
        Assert.AreEqual('app', TextOf(Entry, 'statusSource'), 'Orchestrator must answer the isolated event.');
        Assert.IsTrue(Entry.Get('ready', Token), 'Ready field is present.');
        Assert.AreEqual(Scenario = 2, Token.AsValue().AsBoolean(), 'Ready requires setup and the configured user.');
        Entry.Get('setupSteps', Token);
        Steps := Token.AsArray();
        Assert.AreEqual(2, Steps.Count(), 'There are exactly two minimum setup steps.');
        Steps.Get(0, Token);
        Step := Token.AsObject();
        Assert.AreEqual('SETUP', TextOf(Step, 'code'), 'Setup is the first step.');
        Step.Get('completed', Token);
        Assert.AreEqual(Scenario > 0, Token.AsValue().AsBoolean(), 'Setup completion comes from the singleton record.');
        Assert.IsTrue(Step.Contains('pageUrl'), 'Setup step points to the setup page.');
        Steps.Get(1, Token);
        Step := Token.AsObject();
        Assert.AreEqual('JOB-QUEUE-USER', TextOf(Step, 'code'), 'User follows setup.');
        Step.Get('completed', Token);
        Assert.AreEqual(Scenario = 2, Token.AsValue().AsBoolean(), 'The user step reads the configured user.');
        Assert.IsTrue(Step.Contains('pageUrl'), 'User step points to the setup page.');
        Entry.Get('notes', Token);
        Assert.AreEqual(1, Token.AsArray().Count(), 'Detail explains the setup scope.');
        if LanguageId = 1039 then
            ExpectedStep := 'Veldu notanda vinnsluraða'
        else
            ExpectedStep := 'Select the Job Queue user';
        Assert.AreEqual(ExpectedStep, TextOf(Step, 'name'), 'Step text follows lcid.');
        case Scenario of
            0:
                if LanguageId = 1039 then
                    ExpectedNextStep := 'Opnaðu uppsetningu vinnsluraðara til að stofna uppsetningarfærsluna.'
                else
                    ExpectedNextStep := 'Open Orchestrator Setup to create the setup record.';
            1:
                if LanguageId = 1039 then
                    ExpectedNextStep := 'Veldu notandann sem keyrir vinnsluraðir í uppsetningu vinnsluraðara.'
                else
                    ExpectedNextStep := 'Select the user who will run the Job Queue in Orchestrator Setup.';
            2:
                if LanguageId = 1039 then
                    ExpectedNextStep := 'Athugaðu stöðu vinnsluraðara og áætlaðar færslur með Orchestrator.Status.Get.'
                else
                    ExpectedNextStep := 'Check Orchestrator health and scheduled entries with Orchestrator.Status.Get.';
        end;
        Assert.AreEqual(ExpectedNextStep, TextOf(Entry, 'nextStep'), 'The single next action is localized and follows the first unfinished step.');
        if Scenario = 2 then
            Assert.AreEqual('Orchestrator.Status.Get', TextOf(Entry, 'nextMessageType'), 'Ready points to an enabled read type.');
        Entry := FindOverviewEntry(Overview, Scenario = 2);
        Assert.AreEqual('app', TextOf(Entry, 'statusSource'), 'Overview also uses the app answer.');
        Assert.AreEqual(ExpectedNextStep, TextOf(Entry, 'nextStep'), 'Overview keeps the same next action.');
        Assert.IsFalse(Entry.Contains('setupSteps'), 'Overview avoids detail steps.');
        Assert.IsFalse(Entry.Contains('notes'), 'Overview avoids detail notes.');
    end;

    local procedure Dispatch(Subject: Text[250]; LanguageId: Integer): JsonObject
    var
        Dispatcher: Codeunit "Dispatcher ori";
        ResponseBlob: Codeunit "Temp Blob";
        Request: BigText;
        Response: BigText;
        ResponseStream: InStream;
        ResponseJson: JsonObject;
        Result: JsonToken;
        ResponseText: Text;
        ContentType: Text[100];
        Elapsed: Duration;
        EmptyTaskId: Guid;
        MessageId: Guid;
    begin
        Request.AddText('{}');
        Dispatcher.EnqueueAndProcess("Message Type ori"::"Help.Apps.Get", "Message Version ori"::"1.0", Subject, '', 'text/json', Request, EmptyTaskId, LanguageId, MessageId, ResponseBlob, ContentType, Elapsed);
        ResponseBlob.CreateInStream(ResponseStream, TextEncoding::UTF8);
        Response.Read(ResponseStream);
        Response.GetSubText(ResponseText, 1);
        ResponseJson.ReadFrom(ResponseText);
        if ResponseJson.Get('result', Result) then
            exit(Result.AsObject());
        exit(ResponseJson);
    end;

    local procedure FindOverviewEntry(Overview: JsonObject; Ready: Boolean): JsonObject
    var
        Entries: JsonToken;
        Entry: JsonToken;
        Bucket: Text;
    begin
        Bucket := 'setupNotFinished';
        if Ready then
            Bucket := 'ready';
        if Overview.Get(Bucket, Entries) then
            foreach Entry in Entries.AsArray() do
                if TextOf(Entry.AsObject(), 'name') = 'Bifrost Orchestrator' then
                    exit(Entry.AsObject());
        Error('Orchestrator must appear in the expected overview bucket.');
    end;

    local procedure TextOf(Value: JsonObject; Name: Text): Text
    var
        Token: JsonToken;
    begin
        if Value.Get(Name, Token) then
            exit(Token.AsValue().AsText());
        exit('');
    end;
}
