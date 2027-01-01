namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.IO;
using System.TestLibraries.Utilities;

/// <summary>Validates only explicit safe effects and isolates chain fixtures by generated code.</summary>
codeunit 96461 "Playbook Effect Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        Guard: Codeunit "Playbook Effect Guard ori";
        LicenceEnTxt: Label 'This operation requires a valid license.', Locked = true;
        LicenceIsTxt: Label 'Þessi aðgerð krefst gilds leyfis.', Locked = true;
        FixtureNeverDispatchTxt: Label 'The effect-contract fixture must never dispatch.', Locked = true;
        StrictValidationTxt: Label 'Strict request validation could not be completed', Locked = true;

    /// <summary>Real read and write contracts are accepted without dispatch.</summary>
    [Test]
    procedure ReadAndWriteAllowed()
    begin
        Guard.CheckOmitCommitAllowed('XGUARD', 10, "Message Type ori"::"Orchestrator.Report.List");
        Guard.CheckOmitCommitAllowed('XGUARD', 20, "Message Type ori"::"Orchestrator.Playbook.Enqueue");
    end;

    /// <summary>
    /// Real external-write types are refused with exact playbook, step and type context. They declare write since
    /// issue #257, so the refusal comes from the committing-type list, not from the effect.
    /// </summary>
    [Test]
    procedure ExternalWritesRefused()
    begin
        GlobalLanguage(1033);
        asserterror Guard.CheckOmitCommitAllowed('XGUARD', 10, "Message Type ori"::"Orchestrator.Email.Send");
        Assert.AreEqual(CommitsRefusal('XGUARD', 10, 'Orchestrator.Email.Send'), GetLastErrorText(), 'Email refusal');
        asserterror Guard.CheckOmitCommitAllowed('XGUARD', 20, "Message Type ori"::"Orchestrator.Telegram.Message");
        Assert.AreEqual(CommitsRefusal('XGUARD', 20, 'Orchestrator.Telegram.Message'), GetLastErrorText(), 'Telegram refusal');
    end;

    /// <summary>
    /// Issue #257 AC03: every Orchestrator type that commits on its execute path is still refused under Omit Commit,
    /// whether it now declares write or stays irreversible, in English and Icelandic.
    /// </summary>
    [Test]
    procedure CommittingTypesStillRefusedUnderOmitCommit()
    begin
        AssertCommittingRefused("Message Type ori"::"Orchestrator.Email.Send");
        AssertCommittingRefused("Message Type ori"::"Orchestrator.Telegram.Message");
        AssertCommittingRefused("Message Type ori"::"Purchase.Order.Send");
        AssertCommittingRefused("Message Type ori"::"Sales.Quote.Send");
        AssertCommittingRefused("Message Type ori"::"Sales.OrderConfirmation.Send");
        AssertCommittingRefused("Message Type ori"::"Orchestrator.Playbook.Run");
        AssertCommittingRefused("Message Type ori"::"Orchestrator.Workspace.Preview");
        AssertCommittingRefused("Message Type ori"::"Orchestrator.Entry.Register");
        AssertCommittingRefused("Message Type ori"::"Orchestrator.Entry.Restart");
        AssertCommittingRefused("Message Type ori"::"Orchestrator.Entry.Schedule");
        AssertCommittingRefused("Message Type ori"::"Orchestrator.Entry.Run");
        AssertCommittingRefused("Message Type ori"::"Orchestrator.Status.Restart");
        AssertCommittingRefused("Message Type ori"::"Orchestrator.Status.RestartIfNeeded");
        AssertCommittingRefused("Message Type ori"::"Orchestrator.Report.Run");

        GlobalLanguage(1039);
        asserterror Guard.CheckOmitCommitAllowed('XGUARD', 10, "Message Type ori"::"Orchestrator.Status.Restart");
        Assert.IsTrue(GetLastErrorText().Contains('tegundin bókar þegar hún keyrir'), 'Icelandic committing refusal: ' + GetLastErrorText());
        GlobalLanguage(1033);
    end;

    /// <summary>Issue #257 AC03: a foreign type that declares irreversible (a posting type) is still refused.</summary>
    [Test]
    procedure ForeignIrreversibleTypeStillRefused()
    var
        Fixture: Codeunit "Effect Contract Fixture ori";
    begin
        GlobalLanguage(1033);
        Fixture.Configure('{"effect":"irreversible"}', true);
        asserterror Guard.CheckOmitCommitAllowed('XGUARD', 50, "Message Type ori"::"Test.Effect.Contract");
        Fixture.Configure('', false);
        Assert.AreEqual('Playbook XGUARD step 50 cannot run Test.Effect.Contract under Omit Commit: its contract declares effect irreversible, so it cannot be rolled back with the chain.', GetLastErrorText(), 'Foreign posting type refusal');
    end;

    /// <summary>Issue #257 edge: a write type that does not commit is still allowed under Omit Commit.</summary>
    [Test]
    procedure NonCommittingWriteTypeStillAllowed()
    var
        Fixture: Codeunit "Effect Contract Fixture ori";
    begin
        Fixture.Configure('{"effect":"write"}', true);
        Guard.CheckOmitCommitAllowed('XGUARD', 60, "Message Type ori"::"Test.Effect.Contract");
        Guard.CheckOmitCommitAllowed('XGUARD', 70, "Message Type ori"::"Orchestrator.JobQueueEntry.Restart");
        Fixture.Configure('', false);
        Assert.IsFalse(Guard.CommitsOnExecute("Message Type ori"::"Orchestrator.Playbook.Enqueue"), 'Enqueue only queues and does not commit on its execute path');
    end;

    /// <summary>#632: a foreign type that declares commits true is refused by the guard with the next step, in both languages.</summary>
    [Test]
    procedure DeclaredCommitsRefusedByGuard()
    var
        Fixture: Codeunit "Effect Contract Fixture ori";
        EffectName: Text;
        Language: Integer;
    begin
        Language := GlobalLanguage();
        foreach EffectName in 'write,read'.Split(',') do begin
            Fixture.Configure('{"effect":"' + EffectName + '","commits":true}', true);
            GlobalLanguage(1033);
            asserterror Guard.CheckOmitCommitAllowed('XGUARD', 30, "Message Type ori"::"Test.Effect.Contract");
            Assert.AreEqual(CommitsRefusal('XGUARD', 30, 'Test.Effect.Contract'), GetLastErrorText(), 'English refusal, ' + EffectName);
            GlobalLanguage(1039);
            asserterror Guard.CheckOmitCommitAllowed('XGUARD', 30, "Message Type ori"::"Test.Effect.Contract");
            Assert.AreEqual('Skref 30 í keðjunni XGUARD getur ekki keyrt Test.Effect.Contract í bókunarhópi: tegundin bókar þegar hún keyrir og því er ekki hægt að bakka henni með hópnum. Kveiktu á Bóka eftir skref í skrefi 30 og í skrefinu á undan.', GetLastErrorText(), 'Icelandic refusal, ' + EffectName);
        end;
        GlobalLanguage(Language);
        Assert.AreEqual('commits', Guard.GetOmitCommitRefusal("Message Type ori"::"Test.Effect.Contract"), 'Verify and groups see a type that commits');
        Fixture.Configure('', false);
    end;

    /// <summary>#632: commits false is the same as no key.</summary>
    [Test]
    procedure DeclaredCommitsFalseAllowed()
    var
        Fixture: Codeunit "Effect Contract Fixture ori";
    begin
        Fixture.Configure('{"effect":"write","commits":false}', true);
        Guard.CheckOmitCommitAllowed('XGUARD', 30, "Message Type ori"::"Test.Effect.Contract");
        Assert.AreEqual('', Guard.GetOmitCommitRefusal("Message Type ori"::"Test.Effect.Contract"), 'commits false is allowed');
        Fixture.Configure('', false);
    end;

    /// <summary>#632: a commits value that is not true or false is an invalid contract.</summary>
    [Test]
    procedure DeclaredCommitsWrongValueRefused()
    var
        Value: Text;
    begin
        foreach Value in '"true";"false";"";1;0;null;{};[true]'.Split(';') do begin
            AssertMalformedEffect('{"effect":"write","commits":' + Value + '}', true);
            AssertMalformedEffect('{"effect":"read","commits":' + Value + '}', true);
        end;
    end;

    /// <summary>#632: an irreversible type stays irreversible whatever commits says, so its step still commits after itself.</summary>
    [Test]
    procedure IrreversibleKeepsItsRefusalWithCommits()
    var
        Fixture: Codeunit "Effect Contract Fixture ori";
        Value: Text;
    begin
        foreach Value in 'true,false,1'.Split(',') do begin
            Fixture.Configure('{"effect":"irreversible","commits":' + Value + '}', true);
            Assert.AreEqual('irreversible', Guard.GetOmitCommitRefusal("Message Type ori"::"Test.Effect.Contract"), 'commits ' + Value);
        end;
        Fixture.Configure('', false);
    end;

    /// <summary>#632: the executor refuses a declared type before its handler, which always fails with another text, can run.</summary>
    [Test]
    procedure DeclaredCommitsRefusedByExecutor()
    var
        Fixture: Codeunit "Effect Contract Fixture ori";
    begin
        Fixture.Configure('{"effect":"write","commits":true}', true);
        AssertExecutorRefused("Message Type ori"::"Test.Effect.Contract", 'Test.Effect.Contract', 'commits when it runs');
        Assert.AreEqual(CommitsRefusal('XEXECUTOR', 70, 'Test.Effect.Contract'), GetLastErrorText(), 'Executor refusal');
        Fixture.Configure('', false);
    end;

    /// <summary>#632: Verify reports the existing finding, and the run is refused with the next step before any member runs.</summary>
    [Test]
    procedure DeclaredCommitsMemberVerifyAndRunRefused()
    var
        Playbook: Record "Playbook ori";
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        Fixture: Codeunit "Effect Contract Fixture ori";
        Lib: Codeunit "Playbook Test Library ori";
        Verify: Codeunit "Playbook Verify ori";
        Findings: JsonArray;
        Finding: JsonToken;
        Token: JsonToken;
        InstanceId: Guid;
        Language: Integer;
        Found: Boolean;
    begin
        Language := GlobalLanguage();
        CreatePlaybook(Playbook);
        AddStep(Playbook.Code, 10, "Message Type ori"::"Test.Effect.Contract", false, false);
        AddStep(Playbook.Code, 20, "Message Type ori"::"Test.Effect.Contract", false, false);
        Fixture.Configure('{"effect":"write"}', true);
        SetCommitAfterStepOff(Playbook.Code, 10);
        Fixture.Configure('{"effect":"write","commits":true}', true);

        GlobalLanguage(1033);
        Verify.GetFindings(Playbook.Code, Findings);
        foreach Finding in Findings do
            if Finding.AsObject().Get('code', Token) then
                if Token.AsValue().AsText() = 'CommitGroupSelfCommitting' then begin
                    Found := true;
                    Finding.AsObject().Get('nextStep', Token);
                    Assert.IsTrue(Token.AsValue().AsText().Contains('turn Commit After Step on'), 'Existing next step');
                end;
        Assert.IsTrue(Found, 'Verify reports CommitGroupSelfCommitting');

        asserterror Lib.RunPlaybook(Playbook.Code, InstanceId);
        Assert.AreEqual('Step 10 runs Test.Effect.Contract, which commits on its own, inside a commit group. It cannot be rolled back with the group. Take step 10 out of the group: turn Commit After Step on for it and for the step before it.', GetLastErrorText(), 'English run refusal');
        GlobalLanguage(1039);
        asserterror Lib.RunPlaybook(Playbook.Code, InstanceId);
        Assert.IsTrue(GetLastErrorText().EndsWith('Taktu skref 10 úr hópnum: kveiktu á Bóka eftir skref í því og í skrefinu á undan.'), 'Icelandic run refusal: ' + GetLastErrorText());
        GlobalLanguage(Language);

        Instance.SetRange("Playbook Code", Playbook.Code);
        if Instance.FindSet() then
            repeat
                StepLog.SetRange("Instance ID", Instance.ID);
                Assert.IsTrue(StepLog.IsEmpty(), 'No member ran');
            until Instance.Next() = 0;
        Fixture.Configure('', false);
        Lib.Cleanup(Playbook.Code);
        Commit();
    end;

    /// <summary>#632: the same type runs when it commits after itself, and the flag cannot be turned off.</summary>
    [Test]
    procedure DeclaredCommitsAllowedWithCommitAfterStep()
    var
        Playbook: Record "Playbook ori";
        Step: Record "Playbook Step ori";
        Fixture: Codeunit "Effect Contract Fixture ori";
    begin
        CreatePlaybook(Playbook);
        AddStep(Playbook.Code, 10, "Message Type ori"::"Test.Effect.Contract", false, false);
        Fixture.Configure('{"effect":"write","commits":true}', true);
        Step.Get(Playbook.Code, 10);
        Assert.IsFalse(Guard.CommitsWithNext(Step), 'Commit After Step on: no group');
        Assert.AreEqual('', Guard.GetRunRefusal(Step), 'Nothing refuses the step');
        asserterror Step.Validate("Commit After Step", false);
        Assert.IsTrue(GetLastErrorText().Contains('Test.Effect.Contract'), 'Turning the flag off is refused: ' + GetLastErrorText());
        Fixture.Configure('', false);
    end;

    /// <summary>#632: the help states which steps cannot be members of a group, in either session language.</summary>
    [Test]
    procedure HelpStatesWhichStepsMustCommit()
    var
        Help: Codeunit "Help ori";
        OverviewText: Text;
        Language: Integer;
        LanguageId: Integer;
    begin
        Language := GlobalLanguage();
        foreach LanguageId in LanguageIds() do begin
            GlobalLanguage(LanguageId);
            OverviewText := Help.GetOverview();
            Assert.IsTrue(OverviewText.Contains('### Steps that must commit after themselves'), 'Section');
            Assert.IsTrue(OverviewText.Contains('its effect contract says `"commits": true`'), 'Rule');
        end;
        GlobalLanguage(Language);
    end;

    local procedure LanguageIds() Ids: List of [Integer]
    begin
        Ids.Add(1033);
        Ids.Add(1039);
    end;

    local procedure SetCommitAfterStepOff(PlaybookCode: Code[20]; StepNo: Integer)
    var
        Step: Record "Playbook Step ori";
    begin
        Step.Get(PlaybookCode, StepNo);
        Step.Validate("Commit After Step", false);
        Step.Modify(true);
    end;

    local procedure CommitsRefusal(PlaybookCode: Text; StepNo: Integer; TypeName: Text): Text
    var
        CommitsRefusalLbl: Label 'Playbook %1 step %2 cannot run %3 in a Commit After Step group: the type commits when it runs, so it cannot be rolled back with the group. Turn Commit After Step on for step %2 and for the step before it.', Locked = true;
    begin
        exit(StrSubstNo(CommitsRefusalLbl, PlaybookCode, StepNo, TypeName));
    end;

    local procedure AssertCommittingRefused(MessageType: Enum "Message Type ori")
    var
        TypeName: Text;
    begin
        GlobalLanguage(1033);
        TypeName := MessageType.Names().Get(MessageType.Ordinals().IndexOf(MessageType.AsInteger()));
        Assert.IsTrue(Guard.CommitsOnExecute(MessageType), TypeName + ' is listed as committing');
        asserterror Guard.CheckOmitCommitAllowed('XGUARD', 10, MessageType);
        Assert.AreEqual(CommitsRefusal('XGUARD', 10, TypeName), GetLastErrorText(), TypeName + ' refusal');
    end;

    /// <summary>The Foundation fallback contract is refused for a stable test enum value.</summary>
    [Test]
    procedure MissingContractRefused()
    begin
        GlobalLanguage(1033);
        asserterror Guard.CheckOmitCommitAllowed('XGUARD', 30, "Message Type ori"::"Test.Effect.Missing");
        Assert.AreEqual('Playbook XGUARD step 30 cannot run Test.Effect.Missing under Omit Commit: the type declares no effect contract, so it is treated as not safe to roll back.', GetLastErrorText(), 'Missing contract refusal');
    end;

    /// <summary>MissingChapter is not an explicit safe effect.</summary>
    [Test]
    procedure MissingChapterRefused()
    begin
        AssertMalformedEffect('{}', false);
    end;

    /// <summary>MissingEffect is not an explicit safe effect.</summary>
    [Test]
    procedure MissingEffectRefused()
    begin
        AssertMalformedEffect('{}', true);
    end;

    /// <summary>UnknownEffect is not an explicit safe effect.</summary>
    [Test]
    procedure UnknownEffectRefused()
    begin
        AssertMalformedEffect('{"effect":"custom"}', true);
    end;

    /// <summary>NullEffect is not an explicit safe effect.</summary>
    [Test]
    procedure NullEffectRefused()
    begin
        AssertMalformedEffect('{"effect":null}', true);
    end;

    /// <summary>ArrayEffect is not an explicit safe effect.</summary>
    [Test]
    procedure ArrayEffectRefused()
    begin
        AssertMalformedEffect('{"effect":[]}', true);
    end;

    /// <summary>ObjectEffect is not an explicit safe effect.</summary>
    [Test]
    procedure ObjectEffectRefused()
    begin
        AssertMalformedEffect('{"effect":{}}', true);
    end;

    /// <summary>BooleanEffect is not an explicit safe effect.</summary>
    [Test]
    procedure BooleanEffectRefused()
    begin
        AssertMalformedEffect('{"effect":true}', true);
    end;

    /// <summary>NumberEffect is not an explicit safe effect.</summary>
    [Test]
    procedure NumberEffectRefused()
    begin
        AssertMalformedEffect('{"effect":42}', true);
    end;

    /// <summary>CaseVariant is not an explicit safe effect.</summary>
    [Test]
    procedure CaseVariantRefused()
    begin
        AssertMalformedEffect('{"effect":"READ"}', true);
    end;

    /// <summary>Disabled unsafe steps do not prevent validation of an otherwise safe chain.</summary>
    [Test]
    procedure SafeChainIgnoresDisabled()
    var
        Playbook: Record "Playbook ori";
    begin
        CreatePlaybook(Playbook);
        AddStep(Playbook.Code, 10, "Message Type ori"::"Orchestrator.Report.List", false, false);
        AddStep(Playbook.Code, 20, "Message Type ori"::"Orchestrator.Playbook.Enqueue", false, false);
        AddStep(Playbook.Code, 30, "Message Type ori"::"Orchestrator.Email.Send", true, false);
        Guard.ValidateOmitCommitChain(Playbook.Code);
        Cleanup(Playbook);
    end;

    /// <summary>The first enabled unsafe step identifies its own position in a mixed chain.</summary>
    [Test]
    procedure UnsafeChainNamesStep()
    var
        Playbook: Record "Playbook ori";
    begin
        GlobalLanguage(1033);
        CreatePlaybook(Playbook);
        AddStep(Playbook.Code, 10, "Message Type ori"::"Orchestrator.Playbook.Enqueue", false, false);
        AddStep(Playbook.Code, 20, "Message Type ori"::"Orchestrator.Telegram.Message", false, false);
        asserterror Guard.ValidateOmitCommitChain(Playbook.Code);
        Assert.IsTrue(GetLastErrorText().Contains('Playbook ' + Playbook.Code + ' step 20 cannot run Orchestrator.Telegram.Message'), 'First unsafe chain step');
        Cleanup(Playbook);
    end;

    /// <summary>A Check step still dispatches a message, so cannot hide an irreversible effect.</summary>
    [Test]
    procedure CheckStepCannotHideEffect()
    var
        Playbook: Record "Playbook ori";
    begin
        GlobalLanguage(1033);
        CreatePlaybook(Playbook);
        AddStep(Playbook.Code, 10, "Message Type ori"::"Orchestrator.Email.Send", false, true);
        asserterror Guard.ValidateOmitCommitChain(Playbook.Code);
        Assert.IsTrue(GetLastErrorText().Contains('step 10 cannot run Orchestrator.Email.Send'), 'Check steps dispatch too');
        Cleanup(Playbook);
    end;

    /// <summary>A local Transform, including one whose message type was cleared, is not a dispatch.</summary>
    [Test]
    procedure SafeChainIgnoresTransform()
    var
        Playbook: Record "Playbook ori";
    begin
        CreatePlaybook(Playbook);
        AddStep(Playbook.Code, 10, "Message Type ori"::"Orchestrator.Report.List", false, false);
        AddTransformStep(Playbook.Code, 20, Enum::"Message Type ori".FromInteger(0));
        AddTransformStep(Playbook.Code, 30, "Message Type ori"::"Orchestrator.Email.Send");
        AddStep(Playbook.Code, 40, "Message Type ori"::"Orchestrator.Playbook.Enqueue", false, false);
        Guard.ValidateOmitCommitChain(Playbook.Code);
        Cleanup(Playbook);
    end;

    /// <summary>An irreversible Message step is still refused when the chain also contains a Transform.</summary>
    [Test]
    procedure IrreversibleMessageFailsBesideTransform()
    var
        Playbook: Record "Playbook ori";
    begin
        GlobalLanguage(1033);
        CreatePlaybook(Playbook);
        AddTransformStep(Playbook.Code, 10, Enum::"Message Type ori".FromInteger(0));
        AddStep(Playbook.Code, 20, "Message Type ori"::"Orchestrator.Telegram.Message", false, false);
        asserterror Guard.ValidateOmitCommitChain(Playbook.Code);
        Assert.IsTrue(GetLastErrorText().Contains('Playbook ' + Playbook.Code + ' step 20 cannot run Orchestrator.Telegram.Message'), 'Transform does not hide the message step');
        Cleanup(Playbook);
    end;

    /// <summary>AC04 rejects actual email execution before any dispatcher queue write.</summary>
    [Test]
    procedure AC04_ExecutorEmailRefusedBeforeDispatch()
    begin
        // Story #59 AC04 | Time: independent | Risk: no email or external request is allowed.
        AssertExecutorRefused("Message Type ori"::"Orchestrator.Email.Send", 'Orchestrator.Email.Send', 'commits when it runs');
    end;

    /// <summary>AC04 rejects actual Telegram execution before any dispatcher queue write.</summary>
    [Test]
    procedure AC04_ExecutorTelegramRefusedBeforeDispatch()
    begin
        // Story #59 AC04 | Time: independent | Risk: no Telegram request is allowed.
        AssertExecutorRefused("Message Type ori"::"Orchestrator.Telegram.Message", 'Orchestrator.Telegram.Message', 'commits when it runs');
    end;

    /// <summary>AC04 rejects a missing contract at the executor boundary, not just the guard helper.</summary>
    [Test]
    procedure AC04_ExecutorMissingContractRefused()
    begin
        // Story #59 AC04 | Time: independent | Risk: test fixture must never dispatch.
        AssertExecutorRefused("Message Type ori"::"Test.Effect.Missing", 'Test.Effect.Missing', 'no effect contract');
    end;

    /// <summary>AC04 rejects malformed effect metadata through the real executor.</summary>
    [Test]
    procedure AC04_ExecutorMalformedEffectRefused()
    var
        Fixture: Codeunit "Effect Contract Fixture ori";
    begin
        // Story #59 AC04 | Time: independent | Risk: test fixture must never dispatch.
        Fixture.Configure('{"effect":null}', true);
        AssertExecutorRefused("Message Type ori"::"Test.Effect.Contract", 'Test.Effect.Contract', 'no effect contract');
        Fixture.Configure('', false);
    end;

    /// <summary>AC04 forwards true through the public dispatcher without an explicit commit.</summary>
    [Test]
    procedure AC04_ReadDispatchOmitsCommit()
    var
        Executor: Codeunit "Msg Executor ori";
        ResponseJson: JsonObject;
        ResponseToken: JsonToken;
        ReportCount: Integer;
    begin
        // Story #59 AC04 | Time: independent | Risk: transport proof only, not licensed message acceptance.
        // The response may be a licensing or request error. The real dispatcher must still honor true.
        Executor.SetParameters("Message Type ori"::"Orchestrator.Report.List", Format(CreateGuid(), 0, 4), '{}');
        Executor.SetOmitCommit(true, 'XREAD', 80);
        RunWithoutCommit();
        Assert.AreEqual('text/json', Executor.GetResponseContentType(), 'The actual dispatcher preserves the Report.List JSON content type.');
        Assert.IsTrue(ResponseJson.ReadFrom(Executor.GetResponseText()), 'The dispatch must produce valid JSON without committing.');
        if ResponseJson.Get('status', ResponseToken) then begin
            if ResponseToken.AsValue().AsText() = 'Error' then
                exit;
            Assert.AreEqual('Success', ResponseToken.AsValue().AsText(), 'A successful dispatcher envelope must declare Success.');
        end;
        Assert.IsTrue(ResponseJson.Get('reports', ResponseToken), 'Report.List success must contain reports.');
        ReportCount := ResponseToken.AsArray().Count();
        Assert.IsTrue(ResponseJson.Get('count', ResponseToken), 'Report.List success must contain count.');
        Assert.AreEqual(ReportCount, ResponseToken.AsValue().AsInteger(), 'Report.List count must match its metadata array.');
        // The configured codeunit test isolation rolls back the owned request; container cleanup is verified too.
    end;

    /// <summary>AC05 a newly configured run cannot inherit a previous Omit Commit request.</summary>
    [Test]
    procedure AC05_SetParametersResetsCommitSignal()
    var
        Executor: Codeunit "Msg Executor ori";
    begin
        // Story #59 AC05 | Time: independent | Risk: commit-error scope stops before any handler.
        Executor.SetParameters("Message Type ori"::"Orchestrator.Email.Send", '', '{}');
        Executor.SetOmitCommit(true, 'OLD', 10);
        Executor.SetParameters("Message Type ori"::"Orchestrator.Email.Send", '', '{}');
        AssertDefaultRunAttemptsCommit();
    end;

    /// <summary>AC05 a refused run consumes the SingleInstance signal even before new parameters arrive.</summary>
    [Test]
    procedure AC05_FailedRunConsumesCommitSignal()
    var
        Executor: Codeunit "Msg Executor ori";
    begin
        // Story #59 AC05 | Time: independent | Risk: commit-error scope stops before any handler.
        AssertExecutorRefused("Message Type ori"::"Orchestrator.Email.Send", 'Orchestrator.Email.Send', 'commits when it runs');
        AssertDefaultRunAttemptsCommit();
        Executor.SetParameters("Message Type ori"::"Test.Effect.Missing", '', '');
    end;

    local procedure AssertDefaultRunAttemptsCommit()
    var
        ExpectedCommitError: Text;
    begin
        asserterror CommitProbe();
        ExpectedCommitError := GetLastErrorText();
        asserterror RunWithoutCommit();
        Assert.AreEqual(ExpectedCommitError, GetLastErrorText(), 'Default dispatch reaches the platform commit guard, not the Omit Commit refusal');
    end;

    [CommitBehavior(CommitBehavior::Error)]
    local procedure CommitProbe()
    begin
        Commit();
    end;

    [CommitBehavior(CommitBehavior::Error)]
    local procedure RunWithoutCommit()
    var
        Executor: Codeunit "Msg Executor ori";
    begin
        Executor.Run();
    end;

    local procedure AssertExecutorRefused(MessageType: Enum "Message Type ori"; TypeName: Text; Reason: Text)
    var
        Executor: Codeunit "Msg Executor ori";
        Subject: Text[250];
        ExpectedError: Text;
    begin
        GlobalLanguage(1033);
        Subject := Format(CreateGuid(), 0, 4);
        Executor.SetParameters(MessageType, Subject, '{}');
        Executor.SetOmitCommit(true, 'XEXECUTOR', 70);
        asserterror Executor.Run();
        ExpectedError := GetLastErrorText();
        Assert.IsTrue(ExpectedError.StartsWith('Playbook XEXECUTOR step 70 cannot run ' + TypeName + ' '), 'Runtime refusal identifies the exact caller and target.');
        Assert.IsTrue(ExpectedError.Contains(Reason), 'Runtime refusal identifies the unsafe effect.');
        Assert.AreEqual('', Executor.GetResponseText(), 'Refusal cannot produce a dispatched response.');
    end;

    local procedure AssertMalformedEffect(EffectJson: Text; HasEffect: Boolean)
    var
        Fixture: Codeunit "Effect Contract Fixture ori";
    begin
        GlobalLanguage(1033);
        Fixture.Configure(EffectJson, HasEffect);
        asserterror Guard.CheckOmitCommitAllowed('XGUARD', 40, "Message Type ori"::"Test.Effect.Contract");
        Assert.AreEqual('Playbook XGUARD step 40 cannot run Test.Effect.Contract under Omit Commit: the type declares no effect contract, so it is treated as not safe to roll back.', GetLastErrorText(), 'Malformed effect fails closed with context');
        Fixture.Configure('', false);
    end;

    local procedure CreatePlaybook(var Playbook: Record "Playbook ori")
    begin
        Playbook.Init();
        Playbook.Code := CopyStr(DelChr(Format(CreateGuid()), '=', '{}-'), 1, MaxStrLen(Playbook.Code));
        Playbook.Insert(true);
    end;

    local procedure AddStep(PlaybookCode: Code[20]; StepNo: Integer; MessageType: Enum "Message Type ori"; Disabled: Boolean; IsCheck: Boolean)
    var
        Step: Record "Playbook Step ori";
    begin
        Step.Init();
        Step."Playbook Code" := PlaybookCode;
        Step."Step No." := StepNo;
        Step."Message Type" := MessageType;
        Step.Disabled := Disabled;
        if IsCheck then
            Step."Step Type" := Step."Step Type"::Check;
        Step.Insert(true);
    end;

    local procedure AddTransformStep(PlaybookCode: Code[20]; StepNo: Integer; MessageType: Enum "Message Type ori")
    var
        Step: Record "Playbook Step ori";
    begin
        Step.Init();
        Step."Playbook Code" := PlaybookCode;
        Step."Step No." := StepNo;
        Step."Step Kind" := Step."Step Kind"::Transform;
        // Direct assignment keeps a cleared or leftover type. Validate would clear it again.
        Step."Message Type" := MessageType;
        Step.Insert(true);
    end;

    /// <summary>#396: the Ask fixture refuses a call that did not come through the dispatcher and registers no test type.</summary>
    [Test]
    procedure AskFixtureRefusesUnlicensedCall()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Fixture: Codeunit "Ask Fixture Msg ori";
        Language: Integer;
    begin
        Language := GlobalLanguage();
        CreateUnlicensedArgument(TempArgument, '{}');
        GlobalLanguage(1033);
        asserterror Fixture.ExecuteBifrostTask(TempArgument);
        Assert.ExpectedError(LicenceEnTxt);
        GlobalLanguage(1039);
        asserterror Fixture.ExecuteBifrostTask(TempArgument);
        Assert.ExpectedError(LicenceIsTxt);
        GlobalLanguage(Language);
        Assert.AreEqual('', TempArgument.GetResponseText(), 'No response is written');
    end;

    /// <summary>#396: the condition-response fixture refuses an unlicensed direct call and writes no response.</summary>
    [Test]
    procedure ConditionResponseFixtureRefusesUnlicensedCall()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Fixture: Codeunit "Condition Response Msg ori";
        Language: Integer;
    begin
        Language := GlobalLanguage();
        CreateUnlicensedArgument(TempArgument, '{}');
        GlobalLanguage(1033);
        asserterror Fixture.ExecuteBifrostTask(TempArgument);
        Assert.ExpectedError(LicenceEnTxt);
        GlobalLanguage(1039);
        asserterror Fixture.ExecuteBifrostTask(TempArgument);
        Assert.ExpectedError(LicenceIsTxt);
        GlobalLanguage(Language);
        Assert.AreEqual('', TempArgument.GetResponseText(), 'No response is written');
    end;

    /// <summary>#396: the posting-audit fixture refuses an unlicensed direct call, writes no response and leaves AllPass unchanged.</summary>
    [Test]
    procedure PostingAuditFixtureRefusesUnlicensedCall()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Fixture: Codeunit "Posting Audit Ask Msg ori";
        Language: Integer;
    begin
        Language := GlobalLanguage();
        Fixture.SetAllPass(false);
        CreateUnlicensedArgument(TempArgument, '{}');
        GlobalLanguage(1033);
        asserterror Fixture.ExecuteBifrostTask(TempArgument);
        Assert.ExpectedError(LicenceEnTxt);
        GlobalLanguage(1039);
        asserterror Fixture.ExecuteBifrostTask(TempArgument);
        Assert.ExpectedError(LicenceIsTxt);
        GlobalLanguage(Language);
        Assert.AreEqual('', TempArgument.GetResponseText(), 'No response is written');
        Fixture.Reset();
    end;

    /// <summary>#396: the effect-contract fixture refuses an unlicensed call before it clears the argument (commit mode off) and before it writes (commit group write).</summary>
    [Test]
    procedure EffectContractFixtureRefusesUnlicensedCall()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Marker: Record "Test Run Marker";
        DataExch: Record "Data Exch.";
        Fixture: Codeunit "Effect Contract Fixture ori";
        Language: Integer;
        MarkerCount: Integer;
        ExchCount: Integer;
    begin
        Language := GlobalLanguage();
        CreateUnlicensedArgument(TempArgument, '{"mode":"write","item":"X396","source":"X396-","exchDef":"X396"}');
        // Commit mode off: the licence error comes first, the argument is not cleared.
        Fixture.Configure('', false);
        GlobalLanguage(1033);
        asserterror Fixture.ExecuteBifrostTask(TempArgument);
        Assert.ExpectedError(LicenceEnTxt);
        GlobalLanguage(1039);
        asserterror Fixture.ExecuteBifrostTask(TempArgument);
        Assert.ExpectedError(LicenceIsTxt);
        GlobalLanguage(Language);
        Assert.IsTrue(TempArgument.GetRequestJson().Contains('item'), 'The argument is not cleared');
        // Commit group write: nothing is written.
        MarkerCount := Marker.Count();
        ExchCount := DataExch.Count();
        Fixture.SetCommitGroupWrite(true);
        GlobalLanguage(1033);
        asserterror Fixture.ExecuteBifrostTask(TempArgument);
        Assert.ExpectedError(LicenceEnTxt);
        GlobalLanguage(1039);
        asserterror Fixture.ExecuteBifrostTask(TempArgument);
        Assert.ExpectedError(LicenceIsTxt);
        GlobalLanguage(Language);
        Assert.AreEqual(MarkerCount, Marker.Count(), 'No Test Run Marker is written');
        Assert.AreEqual(ExchCount, DataExch.Count(), 'No Data Exch. entry is written');
        Fixture.Configure('', false);
    end;

    /// <summary>#396: a licensed dispatcher call reaches the condition-response fixture and returns its nested success response.</summary>
    [Test]
    procedure ConditionResponseFixtureDispatchSucceeds()
    var
        TempArgument: Record "Message Argument ori" temporary;
        DispatchHelper: Codeunit "Orch Dispatch Helper ori";
        ResponseJson: JsonObject;
        Token: JsonToken;
    begin
        CreateUnlicensedArgument(TempArgument, '{}');
        DispatchHelper.ExecuteOnce("Message Type ori"::"Test.Orchestrator.ConditionResponse", TempArgument);
        ResponseJson := TempArgument.GetResponseJson();
        Assert.IsTrue(ResponseJson.Get('status', Token), 'The response has a status');
        Assert.AreEqual('Success', Token.AsValue().AsText(), 'The licensed dispatch returns the fixture response');
        Assert.IsTrue(ResponseJson.Get('result', Token), 'The nested result is returned');
    end;

    /// <summary>#396: a licensed, commit-mode-off dispatch of each effect-contract fixture type reaches the fixture's designed never-dispatch failure (Test.Effect.Missing, Test.Effect.Contract) or, for DataExchange.Import.Test, is refused by the dispatcher's strict request validation before the fixture runs, and writes nothing.</summary>
    [Test]
    procedure EffectContractFixtureLicensedDispatchRefusedWithoutWrite()
    begin
        AssertLicensedDispatchRefused("Message Type ori"::"Test.Effect.Missing", FixtureNeverDispatchTxt);
        AssertLicensedDispatchRefused("Message Type ori"::"Test.Effect.Contract", FixtureNeverDispatchTxt);
        AssertLicensedDispatchRefused("Message Type ori"::"DataExchange.Import.Test", StrictValidationTxt);
    end;

    local procedure AssertLicensedDispatchRefused(MessageType: Enum "Message Type ori"; ExpectedErrorText: Text)
    var
        TempArgument: Record "Message Argument ori" temporary;
        Marker: Record "Test Run Marker";
        DataExch: Record "Data Exch.";
        DispatchHelper: Codeunit "Orch Dispatch Helper ori";
        Fixture: Codeunit "Effect Contract Fixture ori";
        MarkerCount: Integer;
        ExchCount: Integer;
    begin
        Fixture.Configure('', false);
        MarkerCount := Marker.Count();
        ExchCount := DataExch.Count();
        CreateUnlicensedArgument(TempArgument, '{}');
        asserterror DispatchHelper.ExecuteExpectingError(MessageType, TempArgument);
        Assert.ExpectedError(ExpectedErrorText);
        Assert.AreEqual(MarkerCount, Marker.Count(), 'No Test Run Marker is written');
        Assert.AreEqual(ExchCount, DataExch.Count(), 'No Data Exch. entry is written');
        Fixture.Configure('', false);
    end;

    local procedure CreateUnlicensedArgument(var TempArgument: Record "Message Argument ori" temporary; RequestJsonText: Text)
    var
        RequestJson: JsonObject;
    begin
        TempArgument.Init();
        TempArgument.Insert();
        RequestJson.ReadFrom(RequestJsonText);
        TempArgument.SetRequestJson(RequestJson);
    end;

    local procedure Cleanup(var Playbook: Record "Playbook ori")
    var
        Step: Record "Playbook Step ori";
    begin
        Step.SetRange("Playbook Code", Playbook.Code);
        Step.DeleteAll(true);
        Assert.IsTrue(Step.IsEmpty(), 'Own chain steps deleted');
        // AssertError rolls back an uncommitted fixture; success leaves it for explicit deletion.
        if Playbook.Get(Playbook.Code) then
            Playbook.Delete(true);
        Assert.IsFalse(Playbook.Get(Playbook.Code), 'Own playbook absent after delete or rollback');
    end;
}
