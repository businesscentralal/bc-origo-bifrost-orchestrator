namespace Origo.Bifrost.Orchestrator.Test;

using Microsoft.Foundation.Reporting;
using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.Email;
using System.Environment.Configuration;
using System.Reflection;
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;
using System.Text;
using System.Threading;
using System.Utilities;

/// <summary>
/// Runs an Orchestrator message type through Foundation's dispatcher, the only path that marks a call as licensed
/// (Argument.SetLicensed is internal to Foundation). Calling the implementation directly is refused by AssertIsLicensed.
/// </summary>
codeunit 96457 "Orch Dispatch Helper ori"
{
    // Issue #529: lowering permissions is only allowed in a test codeunit (AA0087). CI lists every test codeunit and
    // fails one without a [Test] method, so this helper must keep at least one.
    Subtype = Test;

    [Test]
    procedure M19_NamesTable_RefusalForms()
    var
        Assert: Codeunit "Library Assert";
    begin
        // [SCENARIO] Issue #529: only a refusal that names the table counts, so the refusal assertions cannot pass on another error.
        // [THEN] The platform form and the coded form name table 36.
        Assert.IsTrue(NamesTable('(TableData 36 Sales Header Read: Base Application)', 36, 1033), 'Platform form');
        Assert.IsTrue(NamesTable('{"code":"PermissionDenied","table":36}', 36, 1033), 'Coded form');
        // [THEN] A codeunit refusal, another table and a bare table number do not.
        Assert.IsFalse(NamesTable('No access to codeunit 10035560', 36, 1033), 'Codeunit refusal');
        Assert.IsFalse(NamesTable('(TableData 37 Sales Line Read: Base Application)', 36, 1033), 'Other table');
        Assert.IsFalse(NamesTable('{"status":"Success","count":36}', 36, 1033), 'Success answer');
    end;

    /// <summary>Dispatches the request held in the argument and writes the response back into it.</summary>
    /// <param name="MessageType">The registered message type to run.</param>
    /// <param name="TempArgument">Temporary argument carrying the request JSON; receives the response and content type.</param>
    procedure Execute(MessageType: Enum "Message Type ori"; var TempArgument: Record "Message Argument ori" temporary)
    var
        RequestJson: JsonObject;
        ExpectedCount: Integer;
    begin
        RequestJson := TempArgument.GetRequestJson();
        Dispatch(MessageType, RequestJson, TempArgument, 1033);
        // Foundation refuses an irreversible call until the caller repeats it with the announced expectedCount.
        // Callers do exactly that, so the helper repeats the request once with the count the refusal names.
        if not GetExpectedCountFromConfirmation(TempArgument, ExpectedCount) then
            exit;
        if RequestJson.Contains('expectedCount') then
            RequestJson.Replace('expectedCount', ExpectedCount)
        else
            RequestJson.Add('expectedCount', ExpectedCount);
        Dispatch(MessageType, RequestJson, TempArgument, 1033);
    end;

    /// <summary>Dispatches in the language of the session, for tests that check translated answers. No confirmation repeat.</summary>
    procedure ExecuteInSessionLanguage(MessageType: Enum "Message Type ori"; var TempArgument: Record "Message Argument ori" temporary)
    begin
        Dispatch(MessageType, TempArgument.GetRequestJson(), TempArgument, GlobalLanguage());
    end;

    local procedure GetExpectedCountFromConfirmation(var TempArgument: Record "Message Argument ori" temporary; var ExpectedCount: Integer): Boolean
    var
        ResponseJson: JsonObject;
        Token: JsonToken;
    begin
        // Binary and XML success responses are not JSON confirmation envelopes.
        if not (TempArgument."Content Type" in ['text/json', 'application/json']) then
            exit(false);
        ResponseJson := TempArgument.GetResponseJson();
        if not ResponseJson.Get('code', Token) then
            exit(false);
        if Token.AsValue().AsText() <> 'ConfirmationRequired' then
            exit(false);
        if not ResponseJson.Get('expected', Token) then
            exit(false);
        exit(Evaluate(ExpectedCount, Token.AsValue().AsText()));
    end;

    local procedure Dispatch(MessageType: Enum "Message Type ori"; RequestJson: JsonObject; var TempArgument: Record "Message Argument ori" temporary; LanguageId: Integer)
    var
        Dispatcher: Codeunit "Dispatcher ori";
        ResponseTempBlob: Codeunit "Temp Blob";
        RequestContent: BigText;
        ResponseBigText: BigText;
        ResponseText: Text;
        ResponseContentType: Text[100];
        ResponseTime: Duration;
        EmptyTaskId: Guid;
        MessageId: Guid;
        RequestText: Text;
        ResponseJson: JsonObject;
        ResponseInStr: InStream;
        ContentOutStr: OutStream;
    begin
        RequestJson.WriteTo(RequestText);
        RequestContent.AddText(RequestText);

        Dispatcher.EnqueueAndProcess(MessageType, "Message Version ori"::"1.0", TempArgument.Subject, '', 'text/json', RequestContent, EmptyTaskId, LanguageId, MessageId, ResponseTempBlob, ResponseContentType, ResponseTime);

        TempArgument."Content Type" := ResponseContentType;
        if IsTextContent(ResponseContentType) then begin
            ResponseTempBlob.CreateInStream(ResponseInStr, TextEncoding::UTF8);
            ResponseBigText.Read(ResponseInStr);
            if ResponseBigText.Length() > 0 then
                ResponseBigText.GetSubText(ResponseText, 1);
            if ResponseJson.ReadFrom(ResponseText) then
                TempArgument.SetResponseJson(ResponseJson)
            else
                TempArgument.SetResponseText(ResponseText);
            TempArgument."Content Type" := ResponseContentType;
        end else begin
            ResponseTempBlob.CreateInStream(ResponseInStr);
            TempArgument."Response Content".CreateOutStream(ContentOutStr);
            CopyStream(ContentOutStr, ResponseInStr);
        end;
        TempArgument.Modify();
    end;

    /// <summary>Dispatches the request once, without repeating it after a ConfirmationRequired answer (issue #257).</summary>
    /// <param name="MessageType">The registered message type to run.</param>
    /// <param name="TempArgument">Temporary argument carrying the request JSON; receives the response and content type.</param>
    procedure ExecuteOnce(MessageType: Enum "Message Type ori"; var TempArgument: Record "Message Argument ori" temporary)
    begin
        Dispatch(MessageType, TempArgument.GetRequestJson(), TempArgument, 1033);
    end;

    /// <summary>Dispatches the request once with the given Windows language id, so the message runs in that language (issue #395).</summary>
    /// <param name="MessageType">The registered message type to run.</param>
    /// <param name="TempArgument">Temporary argument carrying the request JSON; receives the response and content type.</param>
    /// <param name="LanguageId">Windows language id of the message, for example 1033 or 1039.</param>
    procedure ExecuteInLanguage(MessageType: Enum "Message Type ori"; var TempArgument: Record "Message Argument ori" temporary; LanguageId: Integer)
    begin
        Dispatch(MessageType, TempArgument.GetRequestJson(), TempArgument, LanguageId);
    end;

    /// <summary>Dispatches like Execute and raises the response error text when the dispatcher returns a failure.</summary>
    /// <param name="MessageType">The registered message type to run.</param>
    /// <param name="TempArgument">Temporary argument carrying the request JSON.</param>
    procedure ExecuteExpectingError(MessageType: Enum "Message Type ori"; var TempArgument: Record "Message Argument ori" temporary)
    var
        ResponseJson: JsonObject;
        Token: JsonToken;
    begin
        Execute(MessageType, TempArgument);
        ResponseJson := TempArgument.GetResponseJson();
        if ResponseJson.Get('status', Token) then
            if Token.AsValue().AsText() = 'Error' then begin
                ResponseJson.Get('error', Token);
                Error(Token.AsValue().AsText());
            end;
    end;

    /// <summary>Issue #529: registers a value of the test's own record that a refused caller must not see in the answer.</summary>
    /// <param name="Value">The value; not one the request itself carries.</param>
    procedure ProtectValue(Value: Text)
    var
        Assert: Codeunit "Library Assert";
    begin
        Assert.AreNotEqual('', Value, 'A protected value must not be empty');
        ProtectedValues.Add(Value);
    end;

    /// <summary>
    /// Issue #529: dispatches as a caller with LOGIN, the API rights and execute rights only, in 1033 and 1039, and asserts
    /// that the answer is an error that names the table, shows no protected value and changed no row. Then adds only the control set and asserts the call succeeds.
    /// </summary>
    /// <param name="MessageType">The message type to refuse.</param>
    /// <param name="DeniedRequest">Request JSON of the refused caller.</param>
    /// <param name="TableNo">The table whose right the caller lacks.</param>
    /// <param name="Coded">True when the type answers with the code PermissionDenied.</param>
    /// <param name="ControlSet">Permission set that grants only the denied right.</param>
    /// <param name="ControlRequest">Request JSON of the control call.</param>
    procedure AssertRefused(MessageType: Enum "Message Type ori"; DeniedRequest: Text; TableNo: Integer; Coded: Boolean; ControlSet: Code[20]; ControlRequest: Text)
    begin
        AssertRefused(MessageType, DeniedRequest, TableNo, Coded, ControlSet, ControlRequest, '');
    end;

    /// <summary>
    /// Issue #529: as AssertRefused, for a control request that stops at a business error before it would act. The control
    /// call must answer exactly that error, so a second refusal of any form fails the test.
    /// </summary>
    /// <param name="MessageType">The message type to refuse.</param>
    /// <param name="DeniedRequest">Request JSON of the refused caller.</param>
    /// <param name="TableNo">The table whose right the caller lacks.</param>
    /// <param name="Coded">True when the type answers with the code PermissionDenied.</param>
    /// <param name="ControlSet">Permission set that grants only the denied right.</param>
    /// <param name="ControlRequest">Request JSON of the control call.</param>
    /// <param name="ControlError">Text the control error must contain, or empty when the control call must succeed.</param>
    procedure AssertRefused(MessageType: Enum "Message Type ori"; DeniedRequest: Text; TableNo: Integer; Coded: Boolean; ControlSet: Code[20]; ControlRequest: Text; ControlError: Text)
    var
        Assert: Codeunit "Library Assert";
        Response: Text;
        RowsBefore: Text;
        ProtectedValue: Text;
        LanguageId: Integer;
    begin
        foreach LanguageId in LanguageIds() do begin
            RowsBefore := RowStamps(TableNo);
            Response := DispatchLowered(MessageType, DeniedRequest, '', LanguageId);
            Assert.IsTrue(RowsBefore = RowStamps(TableNo), StrSubstNo(ChangedLbl, LanguageId, Response));
            foreach ProtectedValue in ProtectedValues do
                Assert.IsFalse(Response.Contains(ProtectedValue), StrSubstNo(ShowsDataLbl, LanguageId, ProtectedValue));
            Assert.IsTrue(Response.Contains('"status":"Error"'), StrSubstNo(NotRefusedLbl, LanguageId, Response));
            Assert.IsTrue(NamesTable(Response, TableNo, LanguageId), StrSubstNo(NotRefusedLbl, LanguageId, Response));
            if Coded then
                Assert.IsTrue(Response.Contains('"PermissionDenied"'), StrSubstNo(NotRefusedLbl, LanguageId, Response));
        end;
        Response := DispatchLowered(MessageType, ControlRequest, ControlSet, 1033);
        Assert.IsFalse(NamesTable(Response, TableNo, 1033), StrSubstNo(ControlRefusedLbl, Response));
        if ControlError = '' then
            Assert.IsFalse(Response.Contains('"status":"Error"'), StrSubstNo(ControlRefusedLbl, Response))
        else
            Assert.IsTrue(Response.Contains(ControlError), StrSubstNo(ControlRefusedLbl, Response));
    end;

    /// <summary>Issue #529: dispatches once as the lowered caller, repeating the call when a confirmation is asked for.</summary>
    /// <param name="MessageType">The message type to run.</param>
    /// <param name="RequestText">Request JSON.</param>
    /// <param name="ExtraSet">One more permission set, or empty.</param>
    /// <param name="LanguageId">Windows language id of the message.</param>
    /// <returns>The response text.</returns>
    procedure DispatchLowered(MessageType: Enum "Message Type ori"; RequestText: Text; ExtraSet: Code[20]; LanguageId: Integer) Response: Text
    var
        TempArgument: Record "Message Argument ori" temporary;
        LowerPermissions: Codeunit "Library - Lower Permissions";
        RequestJson: JsonObject;
        ExpectedCount: Integer;
    begin
        RequestJson.ReadFrom(RequestText);
        TempArgument.Init();
        TempArgument.Insert();
        Commit();
        LowerPermissions.StartLoggingNAVPermissions();
        // LOGIN gives an indirect right to Email Outbox, Tenant Report Layout and, with BIFROST API ori, Bifrost User
        // Setup. Those three types take a base set that excludes them.
        if MessageType in ["Message Type ori"::"Orchestrator.Telegram.Message", "Message Type ori"::"Orchestrator.Email.Send",
                           "Message Type ori"::"Orchestrator.ReportLayout.Set"]
        then
            LowerPermissions.SetExactPermissionSet('Orch Api Less ori')
        else begin
            LowerPermissions.SetExactPermissionSet('LOGIN');
            LowerPermissions.AddPermissionSet('BIFROST API ori');
        end;
        LowerPermissions.AddPermissionSet('Orch Exec Only ori');
        if ExtraSet <> '' then
            LowerPermissions.AddPermissionSet(ExtraSet);
        // A missing platform right is raised, not answered, and a rendered file is binary.
        asserterror
        begin
            Dispatch(MessageType, RequestJson, TempArgument, LanguageId);
            if IsTextContent(TempArgument."Content Type") then
                if GetExpectedCountFromConfirmation(TempArgument, ExpectedCount) then begin
                    RequestJson.Add('expectedCount', ExpectedCount);
                    Dispatch(MessageType, RequestJson, TempArgument, LanguageId);
                end;
            if IsTextContent(TempArgument."Content Type") then
                Response := TempArgument.GetResponseText()
            else
                Response := TempArgument."Content Type";
            Error(ReturnedTok);
        end;
        if GetLastErrorText() <> ReturnedTok then
            Response := '"status":"Error" ' + GetLastErrorText();
        LowerPermissions.StopLoggingNAVPermissions();
    end;

    local procedure RowStamps(DeniedTableNo: Integer): Text
    var
        JobQueueEntry: Record "Job Queue Entry";
        Stamps: TextBuilder;
        TableNo: Integer;
        TableNos: List of [Integer];
    begin
        // The denied table and every table the covered types write to. XML format (9): a dispatch in 1039 can leave the session in 1039.
        TableNos.Add(Database::"Scheduled Entry ori");
        TableNos.Add(Database::"Playbook Instance ori");
        TableNos.Add(Database::"Report Request Preset ori");
        TableNos.Add(Database::"Tenant Report Layout");
        TableNos.Add(Database::"Email Outbox");
        if not (TableNos.Contains(DeniedTableNo) or (DeniedTableNo = Database::"Job Queue Entry")) then
            TableNos.Add(DeniedTableNo);
        foreach TableNo in TableNos do
            AddRowStamps(Stamps, TableNo);
        // Only entries of this app and its tests: other sessions change the standard ones at any time.
        JobQueueEntry.ReadIsolation := IsolationLevel::ReadUncommitted;
        JobQueueEntry.SetFilter("Object ID to Run", '96400..96499|10035105..10035134|10035485..10035634');
        if JobQueueEntry.FindSet() then
            repeat
                Stamps.AppendLine(Format(JobQueueEntry.ID, 0, 9) + Format(JobQueueEntry.Status, 0, 9) + Format(JobQueueEntry.SystemModifiedAt, 0, 9));
            until JobQueueEntry.Next() = 0;
        exit(Stamps.ToText());
    end;

    local procedure AddRowStamps(var Stamps: TextBuilder; TableNo: Integer)
    var
        RecRef: RecordRef;
    begin
        RecRef.Open(TableNo);
        RecRef.ReadIsolation := IsolationLevel::ReadUncommitted;
        if RecRef.FindSet() then
            repeat
                Stamps.AppendLine(Format(RecRef.Field(RecRef.SystemIdNo()).Value(), 0, 9) + Format(RecRef.Field(RecRef.SystemModifiedAtNo()).Value(), 0, 9));
            until RecRef.Next() = 0;
        RecRef.Close();
    end;

    local procedure LanguageIds() Ids: List of [Integer]
    begin
        Ids.Add(1033);
        Ids.Add(1039);
    end;

    local procedure TableCaption(TableNo: Integer; LanguageId: Integer) Caption: Text
    var
        RecRef: RecordRef;
        SavedLanguage: Integer;
    begin
        SavedLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        RecRef.Open(TableNo);
        Caption := RecRef.Caption();
        GlobalLanguage(SavedLanguage);
    end;

    local procedure NamesTable(Response: Text; TableNo: Integer; LanguageId: Integer): Boolean
    begin
        // The platform refusal reads "(TableData <no> <name> <right>: <app>)"; the coded ones name the table number.
        exit(Response.Contains('TableData ' + Format(TableNo, 0, 9) + ' ') or
             (Response.Contains('"PermissionDenied"') and (Response.Contains(Format(TableNo, 0, 9)) or Response.Contains(TableCaption(TableNo, LanguageId)))));
    end;

    local procedure IsTextContent(ContentType: Text): Boolean
    begin
        exit((ContentType = '') or ContentType.StartsWith('text/') or (ContentType in ['application/json', 'application/xml']));
    end;

    var
        ProtectedValues: List of [Text];
        ChangedLbl: Label 'The refused call changed a row in language %1: %2', Locked = true;
        ShowsDataLbl: Label 'The refusal in language %1 shows the protected value %2', Locked = true;
        ReturnedTok: Label 'ORCH529-RETURNED', Locked = true;
        NotRefusedLbl: Label 'Expected a refusal in language %1: %2', Locked = true;
        ControlRefusedLbl: Label 'The control call is still refused: %1', Locked = true;
}
