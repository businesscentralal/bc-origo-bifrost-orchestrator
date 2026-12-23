namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.Threading;

/// <summary>Issue 426: public-dispatch regressions for foreground and queued playbook languages.</summary>
codeunit 96407 "Playbook Language Tests ori"
{
    Subtype = Test;
    RequiredTestIsolation = Disabled;
    TestPermissions = Disabled;

    var
        Assert: Codeunit Assert;
        Library: Codeunit "Playbook Test Library ori";
        Dispatch: Codeunit "Orch Dispatch Helper ori";

    [Test]
    procedure AC1AC3_RunUsesBothCallerLanguages()
    var
        Playbook: Record "Playbook ori";
        EnglishResponse: Text;
        IcelandicResponse: Text;
    begin
        CreatePlaybook(Playbook, false);
        EnglishResponse := RunAndRead(Playbook, 1033);
        IcelandicResponse := RunAndRead(Playbook, 1039);
        Assert.AreNotEqual(EnglishResponse, IcelandicResponse, 'A step returns different translated catalogue text');
        Library.Cleanup(Playbook.Code);
    end;

    [Test]
    procedure AC1_GroupedStepsUseCallerLanguage()
    var
        Playbook: Record "Playbook ori";
    begin
        CreatePlaybook(Playbook, true);
        RunAndRead(Playbook, 1033);
        RunAndRead(Playbook, 1039);
        Library.Cleanup(Playbook.Code);
    end;

    [Test]
    procedure AC1_EnqueuePreservesLanguageWithoutInitialRequest()
    begin
        VerifyEnqueued(1033, false, false);
        VerifyEnqueued(1039, false, false);
    end;

    [Test]
    procedure AC1_EnqueuePreservesLanguageWithInitialRequest()
    begin
        VerifyEnqueued(1033, true, false);
        VerifyEnqueued(1039, true, false);
    end;

    [Test]
    procedure AC2_LegacyQueuedRunUsesJobSessionLanguage()
    begin
        VerifyEnqueued(1033, false, true);
        VerifyEnqueued(1039, false, true);
    end;

    [Test]
    procedure AC2_RecurringRunUsesJobSessionLanguage()
    var
        Playbook: Record "Playbook ori";
        Job: Record "Job Queue Entry";
        PreviousLanguageId: Integer;
    begin
        CreatePlaybook(Playbook, false);
        Job.Init();
        Job.ID := CreateGuid();
        Job."Record ID to Process" := Playbook.RecordId();
        PreviousLanguageId := GlobalLanguage();
        GlobalLanguage(1039);
        Codeunit.Run(Codeunit::"Playbook JQ Dispatcher ori", Job);
        GlobalLanguage(PreviousLanguageId);
        Playbook.Get(Playbook.Code);
        AssertStepLanguage(Playbook."Last Run Instance ID", 1039);
        Library.Cleanup(Playbook.Code);
    end;

    [Test]
    procedure AC1_RunRefusalIsTranslatedAndCreatesNoInstance()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Instance: Record "Playbook Instance ori";
        Playbook: Record "Playbook ori";
        Condition: Record "Playbook Condition ori";
        Request: JsonObject;
        EnglishResponse: Text;
        IcelandicResponse: Text;
    begin
        CreatePlaybook(Playbook, false);
        Condition.SetRange("Playbook Code", Playbook.Code);
        Condition.DeleteAll(true);
        Commit();
        Request.Add('playbookCode', Playbook.Code);
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
        Dispatch.ExecuteInLanguage("Message Type ori"::"Orchestrator.Playbook.Run", TempArgument, 1033);
        EnglishResponse := TempArgument.GetResponseText();
        Dispatch.ExecuteInLanguage("Message Type ori"::"Orchestrator.Playbook.Run", TempArgument, 1039);
        IcelandicResponse := TempArgument.GetResponseText();
        Assert.AreNotEqual(EnglishResponse, IcelandicResponse, 'Refusal text follows each caller');
        Assert.IsTrue(EnglishResponse.Contains('PreconditionFailed'), 'English refusal code');
        Assert.IsTrue(IcelandicResponse.Contains('PreconditionFailed'), 'Icelandic refusal code');
        Instance.SetRange("Playbook Code", CopyStr(Request.GetText('playbookCode'), 1, 20));
        Assert.RecordIsEmpty(Instance);
        TempArgument.Delete();
        Library.Cleanup(Playbook.Code);
    end;

    [Test]
    procedure AC1_RunUsesRestrictedPlaybookRole()
    var
        Playbook: Record "Playbook ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
    begin
        CreatePlaybook(Playbook, false);
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetO365Basic();
        LowerPermissions.AddPermissionSet('BIFROST API ori');
        LowerPermissions.AddPermissionSet('BIFROST Orchestr ori');
        LowerPermissions.AddPermissionSet('BIFROST PlaybAdm ori');
        RunAndRead(Playbook, 1033);
        RunAndRead(Playbook, 1039);
        LowerPermissions.SetOutsideO365Scope();
        LowerPermissions.StopLoggingNAVPermissions();
        Library.Cleanup(Playbook.Code);
    end;

    [Test]
    procedure AC1_QueuedErrorRestoresSessionLanguage()
    var
        Playbook: Record "Playbook ori";
        Step: Record "Playbook Step ori";
        Job: Record "Job Queue Entry";
        EnqueueLibrary: Codeunit "Library Orchestrator";
        PreviousLanguageId: Integer;
        JobId: Guid;
    begin
        CreatePlaybook(Playbook, false);
        Step.Get(Playbook.Code, 10);
        Step.Description := 'X426 invalid JSON fixture';
        Step.SetRequestTemplate('{');
        Step.Modify();
        PreviousLanguageId := GlobalLanguage();
        GlobalLanguage(1039);
        EnqueueLibrary.SetDoNotHandleCodeunitJobQueueEnqueueEvent(true);
        BindSubscription(EnqueueLibrary);
        JobId := Playbook.EnqueuePlaybook('');
        UnbindSubscription(EnqueueLibrary);
        GlobalLanguage(1033);
        Job.Get(JobId);
        Commit();
        asserterror Codeunit.Run(Codeunit::"Playbook JQ Dispatcher ori", Job);
        Assert.AreEqual(1033, GlobalLanguage(), 'An error restores the background language');
        Assert.IsTrue(GetLastErrorText() <> '', 'The original execution error is propagated');
        GlobalLanguage(PreviousLanguageId);
        Job.Delete(true);
        Library.Cleanup(Playbook.Code);
    end;

    local procedure CreatePlaybook(var Playbook: Record "Playbook ori"; Grouped: Boolean)
    var
        Step: Record "Playbook Step ori";
    begin
        Playbook.Code := CopyStr('X' + DelChr(Format(CreateGuid(), 0, 4), '=', '-'), 1, 20);
        Library.CreatePlaybook(Playbook.Code);
        Playbook.Get(Playbook.Code);
        Playbook.Modify();
        Library.AddStep(Playbook.Code, 10, "Playbook Step Type ori"::Action,
            "Message Type ori"::"Help.Implementation.Get", SummaryRequest(), 0, '', 0);
        Library.AddSuccessCondition(Playbook.Code, 10, 'status', 'Success');
        if Grouped then begin
            Library.AddStep(Playbook.Code, 20, "Playbook Step Type ori"::Action,
                "Message Type ori"::"Help.Implementation.Get", SummaryRequest(), 0, '', 0);
            Library.AddSuccessCondition(Playbook.Code, 20, 'status', 'Success');
            Step.Get(Playbook.Code, 10);
            Step."Next Step No. (Success)" := 0;
            Step."Next Step No. (Failure)" := 0;
            Step."Commit After Step" := false;
            Step.Modify();
        end;
        Commit();
    end;

    local procedure RunAndRead(Playbook: Record "Playbook ori"; LanguageId: Integer): Text
    var
        TempArgument: Record "Message Argument ori" temporary;
        StepLog: Record "Playbook Step Log ori";
        Request: JsonObject;
        Response: JsonObject;
        InstanceId: Guid;
        PreviousLanguageId: Integer;
    begin
        Request.Add('playbookCode', Playbook.Code);
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
        PreviousLanguageId := GlobalLanguage();
        Dispatch.ExecuteInLanguage("Message Type ori"::"Orchestrator.Playbook.Run", TempArgument, LanguageId);
        Assert.AreEqual(PreviousLanguageId, GlobalLanguage(), 'Run restores the caller session language');
        Response := TempArgument.GetResponseJson();
        Assert.AreEqual('Success', Response.GetText('status'), TempArgument.GetResponseText());
        Assert.AreEqual('Completed', Response.GetText('playbookStatus'), 'The playbook completes');
        Evaluate(InstanceId, Response.GetText('instanceId'));
        AssertStepLanguage(InstanceId, LanguageId);
        StepLog.Get(InstanceId, 10, 0);
        TempArgument.Delete();
        exit(StepLog.GetResponseReceived());
    end;

    local procedure VerifyEnqueued(LanguageId: Integer; WithInitialRequest: Boolean; Legacy: Boolean)
    var
        Playbook: Record "Playbook ori";
        Job: Record "Job Queue Entry";
        Parameter: Record "JQ Parameter ori";
        TempArgument: Record "Message Argument ori" temporary;
        EnqueueLibrary: Codeunit "Library Orchestrator";
        Request: JsonObject;
        InitialRequest: JsonObject;
        Response: JsonObject;
        JobId: Guid;
        PreviousLanguageId: Integer;
    begin
        CreatePlaybook(Playbook, false);
        Request.Add('playbookCode', Playbook.Code);
        if WithInitialRequest then begin
            InitialRequest.Add('marker', 'X426');
            Request.Add('initialRequest', InitialRequest);
        end;
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
        EnqueueLibrary.SetDoNotHandleCodeunitJobQueueEnqueueEvent(true);
        BindSubscription(EnqueueLibrary);
        Dispatch.ExecuteInLanguage("Message Type ori"::"Orchestrator.Playbook.Enqueue", TempArgument, LanguageId);
        UnbindSubscription(EnqueueLibrary);
        Response := TempArgument.GetResponseJson();
        Assert.AreEqual('Success', Response.GetText('status'), TempArgument.GetResponseText());
        Evaluate(JobId, Response.GetText('jobQueueEntryId'));
        Parameter.Get(JobId);
        Assert.AreEqual(LanguageId, Parameter."Language ID", 'Enqueue stores the caller LCID');
        if Legacy then begin
            Parameter."Language ID" := 0;
            Parameter.Modify();
        end;
        Job.Get(JobId);
        Commit();
        PreviousLanguageId := GlobalLanguage();
        if Legacy then
            GlobalLanguage(LanguageId)
        else
            if LanguageId = 1033 then
                GlobalLanguage(1039)
            else
                GlobalLanguage(1033);
        Codeunit.Run(Codeunit::"Playbook JQ Dispatcher ori", Job);
        if Legacy then
            Assert.AreEqual(LanguageId, GlobalLanguage(), 'Legacy job preserves its session language')
        else
            Assert.AreNotEqual(LanguageId, GlobalLanguage(), 'Queued job restores its different session language');
        GlobalLanguage(PreviousLanguageId);
        Playbook.Get(Playbook.Code);
        AssertStepLanguage(Playbook."Last Run Instance ID", LanguageId);
        Job.Delete(true);
        TempArgument.Delete();
        Library.Cleanup(Playbook.Code);
    end;

    local procedure AssertStepLanguage(InstanceId: Guid; LanguageId: Integer)
    var
        StepLog: Record "Playbook Step Log ori";
        TempArgument: Record "Message Argument ori" temporary;
        Request: JsonObject;
        DirectResponse: Text;
    begin
        Request.ReadFrom(SummaryRequest());
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
        Dispatch.ExecuteInLanguage("Message Type ori"::"Help.Implementation.Get", TempArgument, LanguageId);
        DirectResponse := TempArgument.GetResponseText();
        Assert.IsTrue(DirectResponse.Contains('Orchestrator.Playbook.Run'), 'Direct catalogue response names the message type');
        StepLog.SetRange("Instance ID", InstanceId);
        Assert.IsTrue(StepLog.FindSet(), 'The run logged at least one step');
        repeat
            Assert.AreEqual(DirectResponse, StepLog.GetResponseReceived(), 'Every step matches the directly dispatched language-dependent catalogue response');
        until StepLog.Next() = 0;
        TempArgument.Delete();
    end;

    local procedure SummaryRequest(): Text
    begin
        exit('{"messageTypes":["Orchestrator.Playbook.Run"],"detail":"summary"}');
    end;
}
