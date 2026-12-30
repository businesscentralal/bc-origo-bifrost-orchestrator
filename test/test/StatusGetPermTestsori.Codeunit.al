namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.TestLibraries.Utilities;
using System.TestLibraries.Security.AccessControl;
using System.Threading;

/// <summary>Issue #302: Orchestrator.Status.Get diagnostics under the role set and without Job Queue Entry read access.</summary>
codeunit 96451 "Status Get Perm Tests ori"
{
    Subtype = Test;
    TestPermissions = Restrictive;

    var
        Assert: Codeunit "Library Assert";
        FailedId: Guid;
        BaselineFailedCount: Integer;
        RefusalErrorText: Text;
        PlaybookTok: Label 'AC590-PERM', Locked = true;

    [Test]
    procedure Scenario_AC20a()
    var
        Response: JsonObject;
    begin
        // [SCENARIO] Role fixture: managementJob.status = "Error"
        Response := RunGetUnderRole('BIFROST Read ori');
        Assert.AreEqual('Error', GetObjectText(Response, 'managementJob', 'status'), 'AC20a status');
    end;

    [Test]
    procedure Scenario_AC20b()
    var
        Response: JsonObject;
    begin
        // [SCENARIO] Role fixture: managementJob.errorMessage = "AC20-MGMT"
        Response := RunGetUnderRole('BIFROST Read ori');
        Assert.AreEqual('AC20-MGMT', GetObjectText(Response, 'managementJob', 'errorMessage'), 'AC20b errorMessage');
    end;

    [Test]
    procedure Scenario_AC20c()
    var
        Response: JsonObject;
        Token: JsonToken;
        Failed: JsonArray;
    begin
        // [SCENARIO] Role fixture: failedEntries contains exactly the seeded id with errorMessage AC15-ERROR
        Response := RunGetUnderRole('BIFROST Read ori');
        Response.Get('failedEntries', Token);
        Failed := Token.AsArray();
        Assert.AreEqual(BaselineFailedCount + 1, Failed.Count(), 'AC20c one owned failure added');
        Token := FindOwnedFailed(Failed);
        Assert.AreEqual(Format(FailedId, 0, 4), GetText(Token.AsObject(), 'id'), 'AC20c id');
        Assert.AreEqual('AC15-ERROR', GetText(Token.AsObject(), 'errorMessage'), 'AC20c errorMessage');
    end;

    [Test]
    procedure Scenario_AC21a()
    var
        Response: JsonObject;
    begin
        // [SCENARIO] Set 96400: response status is not Success and the error text equals JobQueueReadDeniedErr
        Response := RunGetUnderRole('Status NoJQ Read ori', false);
        Assert.AreNotEqual('Success', GetText(Response, 'status'), 'AC21a status');
        Assert.AreEqual('Reading the orchestrator job queue diagnostics needs permission to read Job Queue Entry.', RefusalErrorText, 'AC21a error text');
    end;

    [Test]
    procedure Scenario_AC21b()
    var
        Response: JsonObject;
    begin
        // [SCENARIO] Set 96400: the actual dispatch response (not a test-built object) has no managementJob and no failedEntries key
        Response := RunGetUnderRole('Status NoJQ Read ori', false);
        Assert.IsFalse(Response.Contains('managementJob'), 'AC21b managementJob');
        Assert.IsFalse(Response.Contains('failedEntries'), 'AC21b failedEntries');
    end;

    [Test]
    procedure AC590_ScheduleWithoutJobQueueReadIsSaved()
    var
        Response: JsonObject;
    begin
        // [SCENARIO #590] AC4: a user without the right to read Job Queue Entry saves the schedule and gets no warning
        Response := RunScheduleUnderRole(false);
        Assert.AreEqual('Success', GetText(Response, 'status'), 'status');
        Assert.IsFalse(Response.Contains('warnings'), 'No warnings key');
    end;

    [Test]
    procedure AC590_ScheduleWithJobQueueReadWarns()
    var
        Response: JsonObject;
    begin
        // [SCENARIO #590] AC4: the same user with that right gets the warning
        Response := RunScheduleUnderRole(true);
        Assert.AreEqual('Success', GetText(Response, 'status'), 'status');
        Assert.IsTrue(Response.Contains('warnings'), 'warnings key');
    end;

    local procedure RunScheduleUnderRole(WithJobQueueRead: Boolean) Result: JsonObject
    var
        JQEntry: Record "Job Queue Entry";
        Playbook: Record "Playbook ori";
        Entry: Record "Scheduled Entry ori";
        RecurringTemplate: Record "Recurring Template ori";
        TempArgument: Record "Message Argument ori" temporary;
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Dispatch: Codeunit "Orch Dispatch Helper ori";
        Mgt: Codeunit "Scheduler Mgt ori";
        RequestJson: JsonObject;
    begin
        // [GIVEN] A management job from 08:00, a playbook and a template at 07:30
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetOutsideO365Scope();
        Seed();
        JQEntry.Get(Mgt.GetManagementJobQueueId());
        JQEntry."Starting Time" := 080000T;
        JQEntry.Modify(false);
        Playbook.Code := PlaybookTok;
        Playbook.Insert(true);
        RecurringTemplate.Code := PlaybookTok;
        RecurringTemplate."Run on Mondays" := true;
        RecurringTemplate."Starting Time" := 073000T;
        RecurringTemplate."No. of Minutes between Runs" := 1440;
        RecurringTemplate.Insert(true);
        // [WHEN] The restricted user schedules it
        LowerPermissions.SetExactPermissionSet('BIFROST Read ori');
        LowerPermissions.AddPermissionSet('BIFROST Orchestr ori');
        LowerPermissions.AddPermissionSet('Status Exec ori');
        LowerPermissions.AddPermissionSet('BIFROST API ori');
        if WithJobQueueRead then
            LowerPermissions.AddPermissionSet('Status JQ Read ori');
        LowerPermissions.AddPermissionSet('LOGIN');
        RequestJson.Add('playbookCode', PlaybookTok);
        RequestJson.Add('recurringTemplateCode', PlaybookTok);
        TempArgument.Init();
        TempArgument.Insert();
        TempArgument.SetRequestJson(RequestJson);
        Dispatch.Execute("Message Type ori"::"Orchestrator.Playbook.Schedule", TempArgument);
        Result := TempArgument.GetResponseJson();
        LowerPermissions.SetOutsideO365Scope();
        // [THEN] The schedule exists
        Playbook.Get(PlaybookTok);
        Assert.IsTrue(Entry.Get(Playbook."Orchestrator Entry ID"), 'The schedule is saved');
        Entry.Delete(true);
        Playbook.Delete(true);
        RecurringTemplate.Delete(true);
        Cleanup();
        LowerPermissions.StopLoggingNAVPermissions();
    end;

    local procedure RunGetUnderRole(Role: Code[20]): JsonObject
    begin
        exit(RunGetUnderRole(Role, true));
    end;

    local procedure RunGetUnderRole(Role: Code[20]; WithJobQueueRead: Boolean): JsonObject
    var
        TempArgument: Record "Message Argument ori" temporary;
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Dispatch: Codeunit "Orch Dispatch Helper ori";
        RequestJson: JsonObject;
        Result: JsonObject;
    begin
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetOutsideO365Scope();
        Seed();
        LowerPermissions.SetExactPermissionSet(Role);
        LowerPermissions.AddPermissionSet('BIFROST Orchestr ori');
        LowerPermissions.AddPermissionSet('Status Exec ori');
        LowerPermissions.AddPermissionSet('BIFROST API ori');
        if WithJobQueueRead then
            LowerPermissions.AddPermissionSet('Status JQ Read ori');
        LowerPermissions.AddPermissionSet('LOGIN');
        TempArgument.Init();
        TempArgument.Insert();
        TempArgument.SetRequestJson(RequestJson);
        if WithJobQueueRead then
            Dispatch.Execute("Message Type ori"::"Orchestrator.Status.Get", TempArgument)
        else begin
            asserterror Dispatch.Execute("Message Type ori"::"Orchestrator.Status.Get", TempArgument);
            RefusalErrorText := GetLastErrorText();
            ClearLastError();
        end;
        // The actual response the dispatch left on the argument, also after a refusal.
        Result := TempArgument.GetResponseJson();
        LowerPermissions.SetOutsideO365Scope();
        Cleanup();
        LowerPermissions.StopLoggingNAVPermissions();
        exit(Result);
    end;

    local procedure Seed()
    var
        JQEntry: Record "Job Queue Entry";
        Entry: Record "Scheduled Entry ori";
        Mgt: Codeunit "Scheduler Mgt ori";
    begin
        Cleanup();
        BaselineFailedCount := 0;
        JQEntry.SetRange(Status, JQEntry.Status::Error);
        if JQEntry.FindSet() then
            repeat
                if Entry.Get(JQEntry.ID) then
                    BaselineFailedCount += 1;
            until JQEntry.Next() = 0;
        JQEntry.Reset();
        JQEntry.Init();
        JQEntry.ID := Mgt.GetManagementJobQueueId();
        JQEntry."Object Type to Run" := JQEntry."Object Type to Run"::Codeunit;
        JQEntry."Object ID to Run" := Codeunit::"Scheduler Handler ori";
        JQEntry.Insert(false);
        JQEntry.Status := JQEntry.Status::Error;
        JQEntry."Error Message" := 'AC20-MGMT';
        JQEntry.Modify(false);

        FailedId := CreateGuid();
        Entry.Init();
        Entry.ID := FailedId;
        Entry.Description := 'AC15-SE';
        Entry."Object Type to Run" := Entry."Object Type to Run"::Codeunit;
        Entry."Object ID to Run" := 10035559;
        Entry.Insert(false);
        JQEntry.Init();
        JQEntry.ID := FailedId;
        JQEntry.Description := 'AC15-JQE';
        JQEntry."Object Type to Run" := JQEntry."Object Type to Run"::Codeunit;
        JQEntry."Object ID to Run" := 10035548;
        JQEntry.Insert(false);
        JQEntry.Status := JQEntry.Status::Error;
        JQEntry."Error Message" := 'AC15-ERROR';
        JQEntry.Modify(false);
    end;

    local procedure Cleanup()
    var
        JQEntry: Record "Job Queue Entry";
        Entry: Record "Scheduled Entry ori";
        Mgt: Codeunit "Scheduler Mgt ori";
    begin
        if JQEntry.Get(Mgt.GetManagementJobQueueId()) then
            JQEntry.Delete(false);
        if not IsNullGuid(FailedId) then begin
            if JQEntry.Get(FailedId) then
                JQEntry.Delete(false);
            if Entry.Get(FailedId) then
                Entry.Delete(false);
        end;
    end;

    local procedure FindOwnedFailed(Failed: JsonArray): JsonToken
    var
        Token: JsonToken;
    begin
        foreach Token in Failed do
            if GetText(Token.AsObject(), 'id') = Format(FailedId, 0, 4) then
                exit(Token);
        Error('Owned failed entry missing from diagnostic response.');
    end;

    local procedure GetText(Obj: JsonObject; KeyName: Text): Text
    var
        Token: JsonToken;
    begin
        if not Obj.Get(KeyName, Token) then
            exit('');
        exit(Token.AsValue().AsText());
    end;

    local procedure GetObjectText(Obj: JsonObject; ObjectKey: Text; KeyName: Text): Text
    var
        Token: JsonToken;
    begin
        Obj.Get(ObjectKey, Token);
        exit(GetText(Token.AsObject(), KeyName));
    end;
}
