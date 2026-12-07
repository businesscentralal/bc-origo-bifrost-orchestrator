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
        TempParkedJQEntry: Record "Job Queue Entry" temporary;
        Assert: Codeunit "Library Assert";
        FailedId: Guid;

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
        Assert.AreEqual(1, Failed.Count(), 'AC20c one failed entry');
        Failed.Get(0, Token);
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
        Assert.AreEqual('Reading the orchestrator job queue diagnostics needs permission to read Job Queue Entry.', GetText(Response, 'error'), 'AC21a error text');
    end;

    [Test]
    procedure Scenario_AC21b()
    var
        Response: JsonObject;
    begin
        // [SCENARIO] Set 96400: no managementJob and no failedEntries key
        Response := RunGetUnderRole('Status NoJQ Read ori', false);
        Assert.IsFalse(Response.Contains('managementJob'), 'AC21b managementJob');
        Assert.IsFalse(Response.Contains('failedEntries'), 'AC21b failedEntries');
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
        LowerPermissions.SetExactPermissionSet('Status Seed ori');
        LowerPermissions.AddPermissionSet('LOGIN');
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
            Result.Add('status', 'Error');
            Result.Add('error', GetLastErrorText());
            ClearLastError();
        end;
        if WithJobQueueRead then
            Result := TempArgument.GetResponseJson();
        LowerPermissions.SetExactPermissionSet('Status Seed ori');
        LowerPermissions.AddPermissionSet('LOGIN');
        RestoreParkedEntries();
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
        ParkForeignFailedEntries();
    end;

    local procedure ParkForeignFailedEntries()
    var
        JQEntry: Record "Job Queue Entry";
        Mgt: Codeunit "Scheduler Mgt ori";
    begin
        // failedEntries scans every Error Job Queue Entry in the company; park the ones this test did not seed
        // (restored right after the Get, before any assertion) so the role fixture only sees its own rows.
        TempParkedJQEntry.Reset();
        TempParkedJQEntry.DeleteAll();
        JQEntry.SetRange(Status, JQEntry.Status::Error);
        if JQEntry.FindSet() then
            repeat
                if (JQEntry.ID <> FailedId) and (JQEntry.ID <> Mgt.GetManagementJobQueueId()) then begin
                    TempParkedJQEntry := JQEntry;
                    TempParkedJQEntry.Insert();
                end;
            until JQEntry.Next() = 0;
        if TempParkedJQEntry.FindSet() then
            repeat
                JQEntry.Get(TempParkedJQEntry.ID);
                JQEntry.Status := JQEntry.Status::"On Hold";
                JQEntry.Modify(false);
            until TempParkedJQEntry.Next() = 0;
    end;

    local procedure RestoreParkedEntries()
    var
        JQEntry: Record "Job Queue Entry";
    begin
        if TempParkedJQEntry.FindSet() then
            repeat
                if JQEntry.Get(TempParkedJQEntry.ID) then begin
                    JQEntry.Status := JQEntry.Status::Error;
                    JQEntry.Modify(false);
                end;
            until TempParkedJQEntry.Next() = 0;
        TempParkedJQEntry.DeleteAll();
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
