namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.TestLibraries.Utilities;
using System.Threading;

codeunit 96420 "Entry Msg Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit Assert;
        ExpectedEntryId: Guid;

    [Test]
    procedure RestartSetsEntryToReady()
    var
        TempArgument: Record "Message Argument ori" temporary;
        JQEntry: Record "Job Queue Entry";
        Handler: Codeunit "Entry Msg Handler ori";
        LibraryOrchestrator: Codeunit "Library Orchestrator";
        ResponseJson: JsonObject;
        Token: JsonToken;
    begin
        // [SCENARIO] Restart sets an Error JQ entry to Ready
        CreateTestJQEntry(JQEntry, JQEntry.Status::Error);

        CreateArgument(TempArgument, '{"id": "' + Format(JQEntry.SystemId, 0, 4) + '"}');

        LibraryOrchestrator.SetDoNotHandleCodeunitJobQueueEnqueueEvent(true);
        BindSubscription(LibraryOrchestrator);
        Handler.ExecuteRestart(TempArgument);
        UnbindSubscription(LibraryOrchestrator);

        ResponseJson := TempArgument.GetResponseJson();
        ResponseJson.Get('status', Token);
        Assert.AreEqual('Success', Token.AsValue().AsText(), 'Status should be Success');
        Assert.IsTrue(ResponseJson.Contains('message'), 'Missing message');

        JQEntry.Get(JQEntry.ID);
        Assert.AreEqual(JQEntry.Status::Ready, JQEntry.Status, 'Entry should be Ready');

        CleanupJQEntry(JQEntry);
    end;

    [Test]
    procedure RestartSetsOnHoldEntryToReady()
    var
        TempArgument: Record "Message Argument ori" temporary;
        JQEntry: Record "Job Queue Entry";
        Handler: Codeunit "Entry Msg Handler ori";
        LibraryOrchestrator: Codeunit "Library Orchestrator";
    begin
        // [SCENARIO] Restart sets an On Hold JQ entry to Ready
        CreateTestJQEntry(JQEntry, JQEntry.Status::"On Hold");

        CreateArgument(TempArgument, '{"id": "' + Format(JQEntry.SystemId, 0, 4) + '"}');

        LibraryOrchestrator.SetDoNotHandleCodeunitJobQueueEnqueueEvent(true);
        BindSubscription(LibraryOrchestrator);
        Handler.ExecuteRestart(TempArgument);
        UnbindSubscription(LibraryOrchestrator);

        JQEntry.Get(JQEntry.ID);
        Assert.AreEqual(JQEntry.Status::Ready, JQEntry.Status, 'Entry should be Ready');

        CleanupJQEntry(JQEntry);
    end;

    [Test]
    procedure RestartErrorsForMissingId()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Entry Msg Handler ori";
    begin
        // [SCENARIO] Restart errors when id is missing from request
        CreateArgument(TempArgument, '{}');

        asserterror Handler.ExecuteRestart(TempArgument);
        Assert.ExpectedError('id');
    end;

    [Test]
    procedure RestartIfNeededRestartsErrorEntry()
    var
        TempArgument: Record "Message Argument ori" temporary;
        JQEntry: Record "Job Queue Entry";
        Handler: Codeunit "Entry Msg Handler ori";
        LibraryOrchestrator: Codeunit "Library Orchestrator";
        ResponseJson: JsonObject;
        Token: JsonToken;
    begin
        // [SCENARIO] RestartIfNeeded restarts a JQ entry in Error state
        CreateTestJQEntry(JQEntry, JQEntry.Status::Error);

        CreateArgument(TempArgument, '{"id": "' + Format(JQEntry.SystemId, 0, 4) + '"}');

        LibraryOrchestrator.SetDoNotHandleCodeunitJobQueueEnqueueEvent(true);
        BindSubscription(LibraryOrchestrator);
        Handler.ExecuteRestartIfNeeded(TempArgument);
        UnbindSubscription(LibraryOrchestrator);

        JQEntry.Get(JQEntry.ID);
        Assert.AreEqual(JQEntry.Status::Ready, JQEntry.Status, 'Error entry should be restarted');

        ResponseJson := TempArgument.GetResponseJson();
        ResponseJson.Get('message', Token);
        Assert.AreNotEqual('No restart needed.', Token.AsValue().AsText(), 'Should have restarted');

        CleanupJQEntry(JQEntry);
    end;

    [Test]
    procedure RestartIfNeededSkipsReadyEntry()
    var
        TempArgument: Record "Message Argument ori" temporary;
        JQEntry: Record "Job Queue Entry";
        Handler: Codeunit "Entry Msg Handler ori";
        LibraryOrchestrator: Codeunit "Library Orchestrator";
        ResponseJson: JsonObject;
        Token: JsonToken;
    begin
        // [SCENARIO] RestartIfNeeded is a no-op for a Ready JQ entry
        CreateTestJQEntry(JQEntry, JQEntry.Status::Ready);

        CreateArgument(TempArgument, '{"id": "' + Format(JQEntry.SystemId, 0, 4) + '"}');

        LibraryOrchestrator.SetDoNotHandleCodeunitJobQueueEnqueueEvent(true);
        BindSubscription(LibraryOrchestrator);
        Handler.ExecuteRestartIfNeeded(TempArgument);
        UnbindSubscription(LibraryOrchestrator);

        ResponseJson := TempArgument.GetResponseJson();
        ResponseJson.Get('message', Token);
        Assert.AreEqual(SessionText('No restart needed.', 'Engin endurræsing nauðsynleg.'), Token.AsValue().AsText(), 'Should not restart a Ready entry');

        CleanupJQEntry(JQEntry);
    end;

    [Test]
    procedure RestartIfNeededRestartsOnHoldEntry()
    var
        TempArgument: Record "Message Argument ori" temporary;
        JQEntry: Record "Job Queue Entry";
        Handler: Codeunit "Entry Msg Handler ori";
        LibraryOrchestrator: Codeunit "Library Orchestrator";
    begin
        // [SCENARIO] RestartIfNeeded restarts a JQ entry in On Hold state
        CreateTestJQEntry(JQEntry, JQEntry.Status::"On Hold");

        CreateArgument(TempArgument, '{"id": "' + Format(JQEntry.SystemId, 0, 4) + '"}');

        LibraryOrchestrator.SetDoNotHandleCodeunitJobQueueEnqueueEvent(true);
        BindSubscription(LibraryOrchestrator);
        Handler.ExecuteRestartIfNeeded(TempArgument);
        UnbindSubscription(LibraryOrchestrator);

        JQEntry.Get(JQEntry.ID);
        Assert.AreEqual(JQEntry.Status::Ready, JQEntry.Status, 'On Hold entry should be restarted');

        CleanupJQEntry(JQEntry);
    end;

    [Test]
    procedure RestartResponseIncludesEntryDetails()
    var
        TempArgument: Record "Message Argument ori" temporary;
        JQEntry: Record "Job Queue Entry";
        Handler: Codeunit "Entry Msg Handler ori";
        LibraryOrchestrator: Codeunit "Library Orchestrator";
        ResponseJson: JsonObject;
    begin
        // [SCENARIO] Response includes id, entryStatus, description, and message
        CreateTestJQEntry(JQEntry, JQEntry.Status::Error);

        CreateArgument(TempArgument, '{"id": "' + Format(JQEntry.SystemId, 0, 4) + '"}');

        LibraryOrchestrator.SetDoNotHandleCodeunitJobQueueEnqueueEvent(true);
        BindSubscription(LibraryOrchestrator);
        Handler.ExecuteRestart(TempArgument);
        UnbindSubscription(LibraryOrchestrator);

        ResponseJson := TempArgument.GetResponseJson();
        Assert.IsTrue(ResponseJson.Contains('id'), 'Missing id');
        Assert.IsTrue(ResponseJson.Contains('entryStatus'), 'Missing entryStatus');
        Assert.IsTrue(ResponseJson.Contains('description'), 'Missing description');
        Assert.IsTrue(ResponseJson.Contains('message'), 'Missing message');

        CleanupJQEntry(JQEntry);
    end;

    [Test]
    procedure RestartAcceptsIdInSubject()
    var
        TempArgument: Record "Message Argument ori" temporary;
        JQEntry: Record "Job Queue Entry";
        Handler: Codeunit "Entry Msg Handler ori";
        LibraryOrchestrator: Codeunit "Library Orchestrator";
        RequestJson: JsonObject;
    begin
        // [SCENARIO] Restart accepts the entry ID via Subject when not in JSON data
        CreateTestJQEntry(JQEntry, JQEntry.Status::Error);

        TempArgument.Init();
        TempArgument.Subject := Format(JQEntry.SystemId, 0, 4);
        TempArgument.Insert();
        RequestJson.ReadFrom('{}');
        TempArgument.SetRequestJson(RequestJson);

        LibraryOrchestrator.SetDoNotHandleCodeunitJobQueueEnqueueEvent(true);
        BindSubscription(LibraryOrchestrator);
        Handler.ExecuteRestart(TempArgument);
        UnbindSubscription(LibraryOrchestrator);

        JQEntry.Get(JQEntry.ID);
        Assert.AreEqual(JQEntry.Status::Ready, JQEntry.Status, 'Entry should be restarted via Subject');

        CleanupJQEntry(JQEntry);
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

    // Job Queue Entry."Status" is an Option, not an Enum - there is no "Job Queue Entry
    // Status" type to declare. Callers pass JQEntry.Status::Error and friends, which
    // convert to their ordinal.
    local procedure CreateTestJQEntry(var JQEntry: Record "Job Queue Entry"; InitialStatus: Integer)
    var
        LibraryOrchestrator: Codeunit "Library Orchestrator";
    begin
        BindSubscription(LibraryOrchestrator);
        JQEntry.Init();
        JQEntry.ID := CreateGuid();
        JQEntry.Status := JQEntry.Status::"On Hold";
        JQEntry."Object Type to Run" := JQEntry."Object Type to Run"::Codeunit;
        JQEntry."Object ID to Run" := Codeunit::"Scheduler Mgt ori";
        JQEntry.Description := 'Test entry for Bifrost Entry Msg Tests';
        JQEntry.Insert(true);
        UnbindSubscription(LibraryOrchestrator);

        if InitialStatus <> JQEntry.Status::"On Hold" then begin
            JQEntry.Status := InitialStatus;
            JQEntry.Modify(false);
        end;
    end;

    local procedure CleanupJQEntry(var JQEntry: Record "Job Queue Entry")
    begin
        if JQEntry.Get(JQEntry.ID) then begin
            JQEntry.Status := JQEntry.Status::"On Hold";
            JQEntry.Modify(false);
            JQEntry.Delete(false);
        end;
    end;

    /// <summary>Fresh headless registration never calls a confirmation or page handler.</summary>
    [Test]
    procedure NewEntryHidesDialogs()
    var
        TempJobQueueEntry: Record "Job Queue Entry" temporary;
        ScheduledEntry: Record "Scheduled Entry ori";
    begin
        CreateSource(TempJobQueueEntry);
        ScheduledEntry.InsertFromJobQueueEntry(TempJobQueueEntry, true);
        Assert.IsTrue(ScheduledEntry.Get(TempJobQueueEntry.ID), 'Headless registration creates the fresh entry');
        Assert.AreEqual(TempJobQueueEntry.Description, ScheduledEntry.Description, 'Description copied');
        ScheduledEntry.Delete(true);
    end;

    /// <summary>Headless repeat registration preserves the existing overwrite behavior.</summary>
    [Test]
    procedure ExistingEntryHidesDialogs()
    var
        TempJobQueueEntry: Record "Job Queue Entry" temporary;
        ScheduledEntry: Record "Scheduled Entry ori";
    begin
        CreateSource(TempJobQueueEntry);
        ScheduledEntry.InsertFromJobQueueEntry(TempJobQueueEntry, true);
        TempJobQueueEntry.Description := 'XUPDATED';
        ScheduledEntry.InsertFromJobQueueEntry(TempJobQueueEntry, true);
        ScheduledEntry.Get(TempJobQueueEntry.ID);
        Assert.AreEqual('XUPDATED', ScheduledEntry.Description, 'Existing entry is refreshed');
        ScheduledEntry.Delete(true);
    end;

    /// <summary>Interactive registration still confirms and opens the created entry.</summary>
    [Test]
    [HandlerFunctions('AcceptOpenCard,VerifyEntryCard')]
    procedure InteractiveEntryOpensCard()
    var
        TempJobQueueEntry: Record "Job Queue Entry" temporary;
        ScheduledEntry: Record "Scheduled Entry ori";
    begin
        CreateSource(TempJobQueueEntry);
        ExpectedEntryId := TempJobQueueEntry.ID;
        ScheduledEntry.InsertFromJobQueueEntry(TempJobQueueEntry, false);
        ScheduledEntry.Get(TempJobQueueEntry.ID);
        ScheduledEntry.Delete(true);
    end;

    /// <summary>Confirms the new-entry question, proving the interactive branch was reached.</summary>
    [ConfirmHandler]
    procedure AcceptOpenCard(Question: Text[1024]; var Reply: Boolean)
    begin
        Assert.IsTrue(Question.Contains(SessionText('created', 'hefur verið stofnuð')), 'New entry confirmation');
        Reply := true;
    end;

    /// <summary>Checks that the interactive flow opens the exact disposable entry.</summary>
    [PageHandler]
    procedure VerifyEntryCard(var EntryCard: TestPage "Scheduled Entry Card ori")
    var
        ScheduledEntry: Record "Scheduled Entry ori";
    begin
        ScheduledEntry.Get(ExpectedEntryId);
        Assert.AreEqual(ScheduledEntry.Description, EntryCard.Description.Value(), 'Created entry card');
        EntryCard.Close();
    end;

    local procedure CreateSource(var TempJobQueueEntry: Record "Job Queue Entry" temporary)
    begin
        TempJobQueueEntry.Init();
        TempJobQueueEntry.ID := CreateGuid();
        TempJobQueueEntry."Object Type to Run" := TempJobQueueEntry."Object Type to Run"::Codeunit;
        TempJobQueueEntry."Object ID to Run" := Codeunit::"Ok Sample";
        TempJobQueueEntry.Description := 'XHEADLESS';
        TempJobQueueEntry."Run on Mondays" := true;
        TempJobQueueEntry.Insert();
    end;

    /// <summary>Building the real contract invokes the automatic subscriber exactly once.</summary>
    [Test]
    procedure TelegramFieldDescribesCallerSetup()
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Contract: JsonObject;
        Response: JsonToken;
        Fields: JsonToken;
        Field: JsonToken;
        Value: JsonToken;
        Description: Text;
        Found: Integer;
    begin
        Assert.IsTrue(ContractMgt.GetContract("Message Type ori"::"Help.WhoAmI.Get", Contract), 'WhoAmI has a contract');
        Assert.IsTrue(Contract.Get('response', Response), 'Response chapter');
        Assert.IsTrue(Response.AsObject().Get('fields', Fields), 'Response fields');
        foreach Field in Fields.AsArray() do
            if Field.AsObject().Get('name', Value) then
                if Value.AsValue().AsText() = 'telegramChatId' then begin
                    Found += 1;
                    Assert.IsTrue(Field.AsObject().Get('type', Value), 'Field type');
                    Assert.AreEqual('string', Value.AsValue().AsText(), 'Telegram chat ID type');
                    Assert.IsTrue(Field.AsObject().Get('description', Value), 'Field description');
                    Description := Value.AsValue().AsText();
                    Assert.IsTrue(Description.Contains('calling user'), 'Caller-specific source');
                    Assert.IsTrue(Description.Contains('Bifrost user setup'), 'Setup source');
                    Assert.IsTrue(Description.Contains('empty string'), 'Missing value behavior');
                end;
        Assert.AreEqual(1, Found, 'One field from the automatic installed subscriber');
        Assert.IsTrue(Contract.Contains('errors'), 'Foundation error chapter retained');
        Assert.IsTrue(Contract.Contains('metering'), 'Foundation metering chapter retained');
    end;

    /// <summary>Shared WhoAmI chapters remain app-neutral when this subscriber is installed.</summary>
    [Test]
    procedure Scenario_AC03_WhoAmIContract_HasNoAppName()
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Contract: JsonObject;
        ContractText: Text;
    begin
        // [SCENARIO #159] The installed subscriber contributes no app branding to shared help.
        // [GIVEN] The real Foundation contract with installed event subscribers.
        Assert.IsTrue(ContractMgt.GetContract("Message Type ori"::"Help.WhoAmI.Get", Contract), 'WhoAmI has a contract');
        // [WHEN] All shared chapters are serialized, including nested response-field descriptions.
        Contract.WriteTo(ContractText);
        // [THEN] The app name is absent; the separate field test pins its caller/setup semantics.
        Assert.IsFalse(ContractText.ToLower().Contains('orchestrator'), 'Shared WhoAmI contract must remain app-neutral');
    end;

    [Test]
    procedure ExecutingTypesAreInbound()
    begin
        // [SCENARIO #90] Run, Enqueue, Schedule and the other executing types are not read-only
        AssertDirection("Message Type ori"::"Orchestrator.Entry.Run", "Msg Direction ori"::Inbound, 'Orchestrator.Entry.Run');
        AssertDirection("Message Type ori"::"Orchestrator.Entry.Restart", "Msg Direction ori"::Inbound, 'Orchestrator.Entry.Restart');
        AssertDirection("Message Type ori"::"Orchestrator.Entry.Register", "Msg Direction ori"::Inbound, 'Orchestrator.Entry.Register');
        AssertDirection("Message Type ori"::"Orchestrator.Entry.Schedule", "Msg Direction ori"::Inbound, 'Orchestrator.Entry.Schedule');
        AssertDirection("Message Type ori"::"Orchestrator.Status.Restart", "Msg Direction ori"::Inbound, 'Orchestrator.Status.Restart');
        AssertDirection("Message Type ori"::"Orchestrator.Status.RestartIfNeeded", "Msg Direction ori"::Inbound, 'Orchestrator.Status.RestartIfNeeded');
        AssertDirection("Message Type ori"::"Orchestrator.Playbook.Run", "Msg Direction ori"::Inbound, 'Orchestrator.Playbook.Run');
        AssertDirection("Message Type ori"::"Orchestrator.Playbook.Schedule", "Msg Direction ori"::Inbound, 'Orchestrator.Playbook.Schedule');
        AssertDirection("Message Type ori"::"Orchestrator.Playbook.Enqueue", "Msg Direction ori"::Inbound, 'Orchestrator.Playbook.Enqueue');
        AssertDirection("Message Type ori"::"Orchestrator.JobQueueEntry.Restart", "Msg Direction ori"::Inbound, 'Orchestrator.JobQueueEntry.Restart');
        AssertDirection("Message Type ori"::"Orchestrator.JobQueueEntry.RestartIfNeeded", "Msg Direction ori"::Inbound, 'Orchestrator.JobQueueEntry.RestartIfNeeded');
        AssertDirection("Message Type ori"::"Orchestrator.Report.Run", "Msg Direction ori"::Inbound, 'Orchestrator.Report.Run');
        AssertDirection("Message Type ori"::"Orchestrator.Email.Send", "Msg Direction ori"::Inbound, 'Orchestrator.Email.Send');
        AssertDirection("Message Type ori"::"Orchestrator.Telegram.Message", "Msg Direction ori"::Inbound, 'Orchestrator.Telegram.Message');
        AssertDirection("Message Type ori"::"Orchestrator.ReportLayout.Set", "Msg Direction ori"::Inbound, 'Orchestrator.ReportLayout.Set');
        AssertDirection("Message Type ori"::"Purchase.Order.Send", "Msg Direction ori"::Inbound, 'Purchase.Order.Send');
        AssertDirection("Message Type ori"::"Sales.Quote.Send", "Msg Direction ori"::Inbound, 'Sales.Quote.Send');
        AssertDirection("Message Type ori"::"Sales.OrderConfirmation.Send", "Msg Direction ori"::Inbound, 'Sales.OrderConfirmation.Send');
    end;

    [Test]
    procedure ReadTypesStayOutboundOrBoth()
    begin
        // [SCENARIO #117] Reads stay Outbound. Preview and Report.Get declare Both; SaveAs remains a read.
        AssertDirection("Message Type ori"::"Orchestrator.Status.Get", "Msg Direction ori"::Outbound, 'Orchestrator.Status.Get');
        AssertDirection("Message Type ori"::"Help.Orchestrator.Get", "Msg Direction ori"::Outbound, 'Help.Orchestrator.Get');
        AssertDirection("Message Type ori"::"Orchestrator.Report.List", "Msg Direction ori"::Outbound, 'Orchestrator.Report.List');
        AssertDirection("Message Type ori"::"Orchestrator.Workspace.Preview", "Msg Direction ori"::Both, 'Orchestrator.Workspace.Preview');
        AssertDirection("Message Type ori"::"Orchestrator.Playbook.Verify", "Msg Direction ori"::Outbound, 'Orchestrator.Playbook.Verify');
        AssertDirection("Message Type ori"::"Orchestrator.Report.SaveAs", "Msg Direction ori"::Outbound, 'Orchestrator.Report.SaveAs');
        AssertDirection("Message Type ori"::"Orchestrator.Report.Get", "Msg Direction ori"::Both, 'Orchestrator.Report.Get');
        AssertDirection("Message Type ori"::"Orchestrator.ReportLayout.List", "Msg Direction ori"::Outbound, 'Orchestrator.ReportLayout.List');
        AssertDirection("Message Type ori"::"Orchestrator.ReportLayout.Get", "Msg Direction ori"::Outbound, 'Orchestrator.ReportLayout.Get');
    end;

    local procedure AssertDirection(MessageType: Enum "Message Type ori"; Expected: Enum "Msg Direction ori"; Name: Text)
    var
        MessageTypeInterface: Interface "Msg Interface ori";
    begin
        MessageTypeInterface := MessageType;
        Assert.AreEqual(Expected, MessageTypeInterface.GetMessageDirection(), Name);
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

    [Test]
    procedure M19_JQRestart_Refused()
    var
        JQEntry: Record "Job Queue Entry";
        Refusal: Codeunit "Orch Dispatch Helper ori";
    begin
        // Issue #529: a caller without the right is refused; the same caller with only that right gets past it.
        CreateTestJQEntry(JQEntry, JQEntry.Status::"On Hold");
        Refusal.ProtectValue(JQEntry.Description);
        Refusal.ExpectStandardNextStep();
        Refusal.AssertRefused("Message Type ori"::"Orchestrator.JobQueueEntry.Restart", '{"id":"' + Format(JQEntry.SystemId) + '"}', Database::"Job Queue Entry", true, 'Orch T JQ ori', '{"id":"{11111111-2222-3333-4444-555555555555}"}', 'No Job Queue Entry has the SystemId');
        JQEntry.Get(JQEntry.ID);
        if JQEntry.Status <> JQEntry.Status::"On Hold" then
            Error('The entry was restarted');
        CleanupJQEntry(JQEntry);
    end;

    [Test]
    procedure M19_JQRestartIfNeeded_Refused()
    var
        JQEntry: Record "Job Queue Entry";
        Refusal: Codeunit "Orch Dispatch Helper ori";
    begin
        // Issue #529: a caller without the right is refused; the same caller with only that right gets past it.
        CreateTestJQEntry(JQEntry, JQEntry.Status::"On Hold");
        Refusal.ProtectValue(JQEntry.Description);
        Refusal.ExpectStandardNextStep();
        Refusal.AssertRefused("Message Type ori"::"Orchestrator.JobQueueEntry.RestartIfNeeded", '{"id":"' + Format(JQEntry.SystemId) + '"}', Database::"Job Queue Entry", true, 'Orch T JQ ori', '{"id":"{11111111-2222-3333-4444-555555555555}"}', 'No Job Queue Entry has the SystemId');
        JQEntry.Get(JQEntry.ID);
        if JQEntry.Status <> JQEntry.Status::"On Hold" then
            Error('The entry was restarted');
        CleanupJQEntry(JQEntry);
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC23_IndirectRightPasses()
    var
        JQEntry: Record "Job Queue Entry";
        Refusal: Codeunit "Orch Dispatch Helper ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Response: Text;
        Raised: Boolean;
    begin
        // [SCENARIO #552] A caller whose only right to Job Queue Entry is indirect is not refused: the handler names the table.
        // [GIVEN] The same lowered caller has no direct right to Job Queue Entry
        LowerPermissions.SetExactPermissionSet('LOGIN');
        LowerPermissions.AddPermissionSet('BIFROST API ori');
        LowerPermissions.AddPermissionSet('Orch Exec Only ori');
        LowerPermissions.AddPermissionSet('BIFROST EventUse ori');
        Assert.IsFalse(JQEntry.ReadPermission(), 'The right must be indirect only');
        LowerPermissions.SetOutsideO365Scope();
        // [WHEN] The restart names an id that does not exist
        Response := Refusal.DispatchLowered("Message Type ori"::"Orchestrator.JobQueueEntry.Restart", '{"id":"{11111111-2222-3333-4444-555555555555}"}', 'BIFROST EventUse ori', 1033, Raised);
        // [THEN] The handler got past the right and looked the entry up
        Assert.IsTrue(Response.Contains('No Job Queue Entry has the SystemId'), Response);
        Assert.IsFalse(Response.Contains('PermissionDenied'), Response);
    end;
}
