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
        // [SCENARIO] Issue #529: a refusal has exactly one form and names the table, so the refusal assertions cannot pass on another error.
        // [THEN] A raised platform error, a platform error returned in the answer and a coded answer are three different forms.
        Assert.AreEqual(RaisedTok, RefusalForm('(TableData 36 Sales Header Read: Base Application)', true, 36, 1033), 'Raised platform error');
        Assert.AreEqual(ReturnedErrorTok, RefusalForm('{"status":"Error","error":"(TableData 36 Sales Header Read: Base Application)","code":"BusinessCentralError"}', false, 36, 1033), 'Returned platform error');
        Assert.AreEqual(CodedTok, RefusalForm(CodedAnswer('Read permission denied for table 36.'), false, 36, 1033), 'Coded, table number');
        Assert.AreEqual(CodedTok, RefusalForm(CodedAnswer('You do not have permission to read the table ' + TableCaption(36, 1033) + '.'), false, 36, 1033), 'Coded, table caption');
        // [THEN] A coded answer that names another table is no refusal of table 36, also when its number or caption contains that of table 36.
        Assert.AreEqual('', RefusalForm(CodedAnswer('Read permission denied for table 37.'), false, 36, 1033), 'Coded, other table');
        Assert.AreEqual('', RefusalForm(CodedAnswer('Read permission denied for table 136.'), false, 36, 1033), 'Coded, number ends with 36');
        Assert.AreEqual('', RefusalForm(CodedAnswer('Read permission denied for table 361.'), false, 36, 1033), 'Coded, number starts with 36');
        Assert.AreEqual('', RefusalForm(CodedAnswer('Read permission denied for table 36.123.'), false, 36, 1033), 'Coded, number with a thousands separator');
        Assert.AreEqual('', RefusalForm(CodedAnswer('You do not have permission to read the table ' + TableCaption(36, 1033) + ' Archive.'), false, 36, 1033), 'Coded, longer caption');
        Assert.AreEqual('', RefusalForm('{"status":"Error","code":"PermissionDenied","table":136}', false, 36, 1033), 'Coded, table 136 in another property');
        // [THEN] A codeunit refusal, another table, another code and a success answer are not either.
        Assert.AreEqual('', RefusalForm('No access to codeunit 10035560', true, 36, 1033), 'Codeunit refusal');
        Assert.AreEqual('', RefusalForm('(TableData 37 Sales Line Read: Base Application)', true, 36, 1033), 'Raised, other table');
        Assert.AreEqual('', RefusalForm('(TableData 136 Purch. Rcpt. Header Read: Base Application)', true, 36, 1033), 'Raised, table 136');
        Assert.AreEqual('', RefusalForm('{"status":"Error","code":"RecordNotFound","error":"(TableData 36 Sales Header Read: Base Application)"}', false, 36, 1033), 'Other code');
        Assert.AreEqual('', RefusalForm('{"status":"Success","count":36}', false, 36, 1033), 'Success answer');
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

    /// <summary>
    /// Checks the one coded refusal a handler raised: code, parameter, the raised error text and the next step (#579).
    /// </summary>
    procedure AssertRefusal(var TempArgument: Record "Message Argument ori" temporary; ExpectedCode: Text; ExpectedParameter: Text; ExpectedError: Text; NextStepPart: Text)
    var
        Assert: Codeunit "Library Assert";
        Errors: JsonArray;
        Entry: JsonToken;
    begin
        // The raised text is the error text, followed by the same text once per parameter.
        Assert.IsTrue(GetLastErrorText().StartsWith(ExpectedError), GetLastErrorText());
        Errors := TempArgument.GetCollectedErrorsJson();
        Assert.AreEqual(1, Errors.Count(), 'One collected error');
        Errors.Get(0, Entry);
        Assert.AreEqual(ExpectedCode, Entry.AsObject().GetText('code'), ExpectedError);
        Assert.AreEqual(ExpectedParameter, Entry.AsObject().GetText('parameter'), ExpectedError);
        Assert.IsTrue(Entry.AsObject().GetText('nextStep').Contains(NextStepPart), Entry.AsObject().GetText('nextStep'));
        Assert.AreNotEqual('', Entry.AsObject().GetText('expected'), ExpectedError);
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

    /// <summary>Issue #552: the refusal must ask for this permission set.</summary>
    /// <param name="RoleId">The role ID named in the next step.</param>
    procedure ExpectSetNextStep(RoleId: Text)
    begin
        NamedSet := CopyStr(RoleId, 1, MaxStrLen(NamedSet));
        EnglishNextStep := StrSubstNo(SetNextStepLbl, RoleId);
        IcelandicNextStep := StrSubstNo(SetNextStepIsLbl, RoleId);
    end;

    /// <summary>Issue #552: the refusal of a Business Central table must ask for a permission set that reads it.</summary>
    procedure ExpectStandardNextStep()
    begin
        EnglishNextStep := StandardNextStepLbl;
        IcelandicNextStep := StandardNextStepIsLbl;
    end;

    /// <summary>Issue #552: the refusal of a report run must ask for the right to the table named in the error.</summary>
    procedure ExpectReportNextStep()
    begin
        EnglishNextStep := ReportNextStepLbl;
        IcelandicNextStep := ReportNextStepIsLbl;
    end;

    /// <summary>
    /// Issue #529: dispatches as a caller with LOGIN, the API rights and execute rights only, in 1033 and 1039, and asserts
    /// that the refusal has the one expected form and names the table, shows no protected value and changed no row. Then adds only the control set and asserts the call succeeds.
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
        ExpectedForm: Text;
        LanguageId: Integer;
        Raised: Boolean;
    begin
        // Pin one form per type: the code PermissionDenied, the platform error in the answer, or the platform error raised by the dispatcher.
        ExpectedForm := RaisedTok;
        if Coded then
            ExpectedForm := CodedTok;
        foreach LanguageId in LanguageIds() do begin
            RowsBefore := RowStamps(TableNo);
            Response := DispatchLowered(MessageType, DeniedRequest, '', LanguageId, Raised);
            Assert.IsTrue(RowsBefore = RowStamps(TableNo), StrSubstNo(ChangedLbl, LanguageId, Response));
            foreach ProtectedValue in ProtectedValues do
                Assert.IsFalse(Response.Contains(ProtectedValue), StrSubstNo(ShowsDataLbl, LanguageId, ProtectedValue));
            Assert.AreEqual(ExpectedForm, RefusalForm(Response, Raised, TableNo, LanguageId), StrSubstNo(NotRefusedLbl, LanguageId, Response));
            if EnglishNextStep <> '' then
                if LanguageId = 1033 then
                    Assert.AreEqual(EnglishNextStep, AnswerText(Response, 'nextStep'), Response)
                else
                    Assert.AreEqual(IcelandicNextStep, AnswerText(Response, 'nextStep'), Response);
        end;
        Response := DispatchLowered(MessageType, ControlRequest, ControlSet, 1033, Raised);
        Assert.AreEqual('', RefusalForm(Response, Raised, TableNo, 1033), StrSubstNo(ControlRefusedLbl, Response));
        if ControlError = '' then
            Assert.IsFalse(Raised or (AnswerText(Response, 'status') = 'Error'), StrSubstNo(ControlRefusedLbl, Response))
        else
            Assert.IsTrue(Response.Contains(ControlError), StrSubstNo(ControlRefusedLbl, Response));
        if NamedSet <> '' then
            AssertNamedSetReads(MessageType, TableNo, ControlRequest, ControlError);
    end;

    /// <summary>Issue #660: the caller who got the refusal and then only the permission set it names gets an answer in 1033 and 1039.</summary>
    /// <param name="MessageType">The message type to run.</param>
    /// <param name="RequestText">Request JSON of a call that succeeds.</param>
    procedure AssertNamedSetAnswers(MessageType: Enum "Message Type ori"; RequestText: Text)
    var
        Assert: Codeunit "Library Assert";
        Response: Text;
        LanguageId: Integer;
        Raised: Boolean;
    begin
        Assert.AreNotEqual('', NamedSet, 'ExpectSetNextStep must name the permission set first');
        foreach LanguageId in LanguageIds() do begin
            Response := DispatchLowered(MessageType, RequestText, NamedSet, LanguageId, Raised);
            Assert.IsFalse(Raised, StrSubstNo(NamedSetLbl, NamedSet, LanguageId, Response));
            Assert.AreNotEqual('', Response, StrSubstNo(NamedSetLbl, NamedSet, LanguageId, Response));
            Assert.AreNotEqual('Error', AnswerText(Response, 'status'), StrSubstNo(NamedSetLbl, NamedSet, LanguageId, Response));
        end;
    end;

    local procedure AssertNamedSetReads(MessageType: Enum "Message Type ori"; TableNo: Integer; ControlRequest: Text; ControlError: Text)
    var
        Assert: Codeunit "Library Assert";
        Response: Text;
        LanguageId: Integer;
        Raised: Boolean;
    begin
        // Issue #660: following the advice must remove the refusal. The control error is English, or a platform table name that is the same in both languages.
        foreach LanguageId in LanguageIds() do begin
            Response := DispatchLowered(MessageType, ControlRequest, NamedSet, LanguageId, Raised);
            Assert.AreEqual('', RefusalForm(Response, Raised, TableNo, LanguageId), StrSubstNo(NamedSetLbl, NamedSet, LanguageId, Response));
            Assert.AreNotEqual('PermissionDenied', AnswerText(Response, 'code'), StrSubstNo(NamedSetLbl, NamedSet, LanguageId, Response));
            if ControlError = '' then
                Assert.IsFalse(Raised or (AnswerText(Response, 'status') = 'Error'), StrSubstNo(NamedSetLbl, NamedSet, LanguageId, Response))
            else
                if (LanguageId = 1033) or ControlError.Contains('TableData ') then
                    Assert.IsTrue(Response.Contains(ControlError), StrSubstNo(NamedSetLbl, NamedSet, LanguageId, Response))
                else
                    Assert.IsFalse(Response.Contains('TableData '), StrSubstNo(NamedSetLbl, NamedSet, LanguageId, Response));
        end;
    end;

    /// <summary>Issue #529: dispatches once as the lowered caller, repeating the call when a confirmation is asked for.</summary>
    /// <param name="MessageType">The message type to run.</param>
    /// <param name="RequestText">Request JSON.</param>
    /// <param name="ExtraSet">One more permission set, or empty.</param>
    /// <param name="LanguageId">Windows language id of the message.</param>
    /// <param name="Raised">Returns true when the dispatcher raised an error instead of returning an answer.</param>
    /// <returns>The response text as it was returned, or the text of the raised error.</returns>
    procedure DispatchLowered(MessageType: Enum "Message Type ori"; RequestText: Text; ExtraSet: Code[20]; LanguageId: Integer; var Raised: Boolean) Response: Text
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
        Raised := GetLastErrorText() <> ReturnedTok;
        if Raised then
            Response := GetLastErrorText();
        LowerPermissions.StopLoggingNAVPermissions();
    end;

    /// <summary>Issue #529: the system id and change time of every row in the tables, to show that a call changed nothing.</summary>
    /// <param name="TableNos">The tables to read.</param>
    /// <returns>One line per row.</returns>
    procedure TableStamps(TableNos: List of [Integer]): Text
    var
        Stamps: TextBuilder;
        TableNo: Integer;
    begin
        foreach TableNo in TableNos do
            AddRowStamps(Stamps, TableNo);
        exit(Stamps.ToText());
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

    local procedure RefusalForm(Response: Text; Raised: Boolean; TableNo: Integer; LanguageId: Integer): Text
    var
        PlatformTableTok: Text;
    begin
        // Empty when the response is not a refusal that names the table. The platform error reads "(TableData <no> <name> <right>: <app>)".
        PlatformTableTok := '(TableData ' + Format(TableNo, 0, 9) + ' ';
        if Raised then begin
            if Response.Contains(PlatformTableTok) then
                exit(RaisedTok);
            exit('');
        end;
        if AnswerText(Response, 'status') <> 'Error' then
            exit('');
        case AnswerText(Response, 'code') of
            'PermissionDenied':
                if CodedErrorNamesTable(AnswerText(Response, 'error'), TableNo, LanguageId) then
                    exit(CodedTok);
            'BusinessCentralError':
                if AnswerText(Response, 'error').Contains(PlatformTableTok) then
                    exit(ReturnedErrorTok);
        end;
        exit('');
    end;

    local procedure CodedErrorNamesTable(ErrorText: Text; TableNo: Integer; LanguageId: Integer): Boolean
    var
        TableWord: Text;
    begin
        // A report refusal is Business Central's text: only the form "TableData <number> " names the table there (#552).
        if ErrorText.Contains('TableData ') then
            exit(ErrorText.Contains('TableData ' + Format(TableNo, 0, 9) + ' '));
        // The coded errors end with "table <number or caption>." in 1033 and "töflu <number>." or "töfluna <caption>." in 1039.
        // The word before and the full stop at the end make it the whole number or caption, not a part of another one.
        foreach TableWord in TableWords() do
            if ErrorText.EndsWith(TableWord + Format(TableNo, 0, 9) + '.') or ErrorText.EndsWith(TableWord + TableCaption(TableNo, LanguageId) + '.') then
                exit(true);
        exit(false);
    end;

    local procedure TableWords() Words: List of [Text]
    begin
        Words.Add(' table ');
        Words.Add(' töflu ');
        Words.Add(' töfluna ');
    end;

    local procedure CodedAnswer(ErrorText: Text) Answer: Text
    var
        AnswerJson: JsonObject;
    begin
        AnswerJson.Add('status', 'Error');
        AnswerJson.Add('code', 'PermissionDenied');
        AnswerJson.Add('error', ErrorText);
        AnswerJson.WriteTo(Answer);
    end;

    local procedure AnswerText(Response: Text; PropertyName: Text): Text
    var
        ResponseJson: JsonObject;
        Token: JsonToken;
    begin
        // Empty for a response that is not JSON, such as the content type of a rendered file.
        if not ResponseJson.ReadFrom(Response) then
            exit('');
        if not ResponseJson.Get(PropertyName, Token) then
            exit('');
        if not Token.IsValue() then
            exit('');
        exit(Token.AsValue().AsText());
    end;

    local procedure IsTextContent(ContentType: Text): Boolean
    begin
        exit((ContentType = '') or ContentType.StartsWith('text/') or (ContentType in ['application/json', 'application/xml']));
    end;

    var
        ProtectedValues: List of [Text];
        NamedSet: Code[20];
        EnglishNextStep: Text;
        IcelandicNextStep: Text;
        NamedSetLbl: Label 'The caller with the named permission set %1 gets no answer in language %2: %3', Locked = true;
        SetNextStepLbl: Label 'Ask an administrator to assign the permission set %1.', Locked = true;
        SetNextStepIsLbl: Label 'Biddu kerfisstjóra um að úthluta heimildasamstæðunni %1.', Locked = true;
        StandardNextStepLbl: Label 'Ask an administrator for a permission set that reads the table.', Locked = true;
        StandardNextStepIsLbl: Label 'Biddu kerfisstjóra um heimildasamstæðu sem les töfluna.', Locked = true;
        ReportNextStepLbl: Label 'Ask an administrator for a permission set that gives the right to the table named in the error.', Locked = true;
        ReportNextStepIsLbl: Label 'Biddu kerfisstjóra um heimildasamstæðu sem veitir réttindi á töfluna sem nefnd er í villunni.', Locked = true;
        RaisedTok: Label 'Platform error, raised', Locked = true;
        ReturnedErrorTok: Label 'Platform error, returned with status Error', Locked = true;
        CodedTok: Label 'PermissionDenied', Locked = true;
        ChangedLbl: Label 'The refused call changed a row in language %1: %2', Locked = true;
        ShowsDataLbl: Label 'The refusal in language %1 shows the protected value %2', Locked = true;
        ReturnedTok: Label 'ORCH529-RETURNED', Locked = true;
        NotRefusedLbl: Label 'Expected a refusal in language %1: %2', Locked = true;
        ControlRefusedLbl: Label 'The control call is still refused: %1', Locked = true;
}
