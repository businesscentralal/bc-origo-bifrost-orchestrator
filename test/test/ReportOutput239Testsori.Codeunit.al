namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.TestLibraries.Utilities;
using System.Text;
using System.Utilities;

/// <summary>Issue 239: output MIME types, byte lengths and refusal boundaries with owned report fixtures.</summary>
codeunit 96464 "Report Output 239 Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;
    EventSubscriberInstance = Manual;

    var
        Assert: Codeunit "Library Assert";
        Lib: Codeunit "Playbook Test Library ori";
        LimitSeam: Codeunit "Report Output 239 Tests ori";
        InlineLimitOverride: Integer;
        MaxStagedOverride: Integer;
        RenderedBase64: Text;
        PlaybookCodeTok: Label 'XRPT-STAGE-320', Locked = true;

    /// <summary>AC01: all four formats declare their real MIME type and retain their bytes in English.</summary>
    [Test]
    procedure FormatsEnglish()
    begin
        VerifyFormats(1033);
    end;

    /// <summary>AC01: all four formats declare the same MIME types and byte lengths in Icelandic.</summary>
    [Test]
    procedure FormatsIcelandic()
    begin
        VerifyFormats(1039);
    end;

    /// <summary>Omitting format retains the existing PDF default.</summary>
    [Test]
    procedure OmittedFormatDefaultsToPdf()
    begin
        VerifyOutput('', 'application/pdf', '%PDF', 1033);
    end;

    /// <summary>Case-insensitive format parsing also selects the matching MIME type.</summary>
    [Test]
    procedure MixedCaseFormatSelectsWordMime()
    begin
        VerifyOutput('wOrD', 'application/vnd.openxmlformats-officedocument.wordprocessingml.document', 'PK', 1039);
    end;

    /// <summary>Invalid formats are refused before producing output, in both languages.</summary>
    [Test]
    procedure UnsupportedFormatIsRefused()
    begin
        VerifyRefusal('{"reportId":96455,"format":"CSV","tableView":"WHERE(Number=CONST(1))"}', 1033);
        VerifyRefusal('{"reportId":96455,"format":"CSV","tableView":"WHERE(Number=CONST(1))"}', 1039);
    end;

    /// <summary>A missing report cannot be mistaken for a successfully rendered document.</summary>
    [Test]
    procedure MissingReportIsRefused()
    begin
        VerifyRefusal('{"format":"Word"}', 1033);
        VerifyRefusal('{"format":"Word"}', 1039);
    end;

    /// <summary>Both help chapters expose the exact mapping and explain the MCP size follow-up.</summary>
    [Test]
    procedure HelpDescribesFormatsAndSizeFollowUp()
    var
        SaveMsg: Codeunit "Report SaveAs Msg ori";
        Chapter: JsonObject;
        Token: JsonToken;
        Mapping: JsonObject;
        Notes: Text;
        PriorLanguage: Integer;
    begin
        SaveMsg.GetEnvelope(Chapter);
        Chapter.Get('contentTypesByFormat', Token);
        Mapping := Token.AsObject();
        AssertMapping(Mapping);
        Clear(Chapter);
        SaveMsg.GetResponse(Chapter);
        Chapter.Get('contentTypesByFormat', Token);
        Mapping := Token.AsObject();
        AssertMapping(Mapping);
        PriorLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        SaveMsg.GetNotes(Notes);
        GlobalLanguage(PriorLanguage);
        Assert.IsTrue(Notes.Contains('byte length'), 'Help defines size as bytes');
        Assert.IsTrue(Notes.Contains('mcp-stateless#265'), 'Help names the runtime follow-up');
        GlobalLanguage(1039);
        SaveMsg.GetNotes(Notes);
        GlobalLanguage(PriorLanguage);
        Assert.IsTrue(Notes.Contains('bætafjöldi'), 'Icelandic help defines size as bytes');
        Assert.IsTrue(Notes.Contains('mcp-stateless#265'), 'Icelandic help names the runtime follow-up');
    end;

    local procedure VerifyFormats(LanguageId: Integer)
    begin
        VerifyOutput('PDF', 'application/pdf', '%PDF', LanguageId);
        VerifyOutput('Word', 'application/vnd.openxmlformats-officedocument.wordprocessingml.document', 'PK', LanguageId);
        VerifyOutput('Excel', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet', 'PK', LanguageId);
        VerifyOutput('XML', 'application/xml', '<?xml', LanguageId);
    end;

    /// <summary>#320 AC2, AC4: all four formats stage in English with a readable lowercase id and the same bytes as the original render.</summary>
    [Test]
    procedure StagedFormatsEnglish()
    begin
        // Story #320, AC4 | Time: independent of Today/WorkDate | Risk: binary metadata varies between renders.
        VerifyStagedFormats(1033);
    end;

    /// <summary>#320 AC2, AC4: all four formats stage in Icelandic.</summary>
    [Test]
    procedure StagedFormatsIcelandic()
    begin
        // Story #320, AC4 | Time: independent of Today/WorkDate | Risk: binary metadata varies between renders.
        VerifyStagedFormats(1039);
    end;

    /// <summary>#320 AC1: output inline in any case, or omitted, keeps the binary response and adds no staging reference.</summary>
    [Test]
    procedure InlineOutputKeepsBinaryResponse()
    var
        TempArgument: Record "Message Argument ori" temporary;
    begin
        RenderWith(TempArgument, '{"output":"InLiNe","format":"PDF"}');
        Assert.AreEqual('application/pdf', TempArgument."Content Type", 'Inline keeps the PDF content type');
        Assert.IsTrue(TempArgument.GetResponseContentLength() > 0, 'Inline carries the bytes');
    end;

    /// <summary>#320 AC3: a file above the inline limit is staged without asking, a file exactly at the limit stays inline.</summary>
    [Test]
    procedure AutomaticStagingAboveLimitOnly()
    var
        TempArgument: Record "Message Argument ori" temporary;
        TempInline: Record "Message Argument ori" temporary;
        TempStaged: Record "Message Argument ori" temporary;
        Size: Integer;
    begin
        RenderWith(TempInline, '{"format":"XML"}');
        Size := TempInline.GetResponseContentLength();
        Assert.IsTrue(Size > 0, 'Inline render has bytes');

        Clear(LimitSeam);
        BindSubscription(LimitSeam);
        LimitSeam.SetLimits(Size, 0);
        RenderWith(TempArgument, '{"format":"XML"}');
        Assert.AreEqual('application/xml', TempArgument."Content Type", 'A file exactly at the limit stays inline');
        Assert.AreEqual(Size, TempArgument.GetResponseContentLength(), 'Inline bytes at the limit');

        LimitSeam.SetLimits(Size - 1, 0);
        RenderWith(TempStaged, '{"format":"XML"}');
        AssertStagedAnswer(TempStaged, 'XML', 'application/xml', '.xml');
        UnbindSubscription(LimitSeam);
    end;

    /// <summary>#320 AC6: output other than inline or staged, or not text, is refused and names the allowed values.</summary>
    [Test]
    procedure UnknownOutputIsRefused()
    begin
        // Story #320, AC6 | Time: independent of Today/WorkDate | Risk: None.
        VerifyOutputRefusal('null', 1033);
        VerifyOutputRefusal('null', 1039);
        VerifyOutputRefusal('true', 1033);
        VerifyOutputRefusal('[]', 1039);
        VerifyOutputRefusal('"file"', 1033);
        VerifyOutputRefusal('"file"', 1039);
        VerifyOutputRefusal('7', 1033);
        VerifyOutputRefusal('{"a":1}', 1039);
    end;

    /// <summary>#320 AC7: a render above the staging cap is refused with a next step and nothing is returned.</summary>
    [Test]
    procedure FileAboveStagingCapIsRefused()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Report Msg Handler ori";
        Request: JsonObject;
    begin
        Clear(LimitSeam);
        BindSubscription(LimitSeam);
        LimitSeam.SetLimits(0, 10);
        Request.ReadFrom('{"reportId":96455,"format":"XML","output":"staged","tableView":"WHERE(Number=CONST(1))"}');
        TempArgument.Init();
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
        asserterror Handler.ExecuteSaveAs(TempArgument);
        UnbindSubscription(LimitSeam);
        Assert.ExpectedError(SessionText('can be saved', 'hægt er að vista'));
        Assert.AreEqual(0, TempArgument.GetResponseContentLength(), 'Nothing is returned above the cap');
    end;

    /// <summary>#320 AC8: staged gives the same refusals as inline for an unknown report, a processing-only report and a bad view.</summary>
    [Test]
    procedure StagedRefusalsMatchInline()
    begin
        VerifyRefusal('{"reportId":99999999,"output":"staged"}', 1033);
        VerifyRefusal('{"reportId":96450,"output":"staged"}', 1039);
        VerifyBadViewAnswersLikeInline('inline');
        VerifyBadViewAnswersLikeInline('staged');
    end;

    local procedure VerifyBadViewAnswersLikeInline(OutputMode: Text)
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Report Msg Handler ori";
        Request: JsonObject;
        Response: JsonObject;
        Token: JsonToken;
    begin
        Request.ReadFrom('{"reportId":96455,"output":"' + OutputMode + '","tableView":"WHERE(XUnknown=CONST(1))"}');
        TempArgument.Init();
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
        Handler.ExecuteSaveAs(TempArgument);
        Response := TempArgument.GetResponseJson();
        Assert.IsTrue(Response.Get('code', Token), 'A rejected view answers with a code (' + OutputMode + ')');
        Assert.AreEqual('InvalidFilterField', Token.AsValue().AsText(), 'Same refusal for ' + OutputMode);
        Assert.IsFalse(Response.Contains('stagingId'), 'A rejected view stages nothing (' + OutputMode + ')');
    end;

    /// <summary>#320 AC5: the staged row belongs to the caller; an unrelated id finds nothing.</summary>
    [Test]
    procedure StagedRowIsOwnedByCaller()
    var
        TempArgument: Record "Message Argument ori" temporary;
        BlobStaging: Codeunit "Blob Staging ori";
        StagingId: Guid;
    begin
        RenderWith(TempArgument, '{"format":"XML","output":"staged"}');
        Evaluate(StagingId, ResponseValue(TempArgument, 'stagingId'));
        Assert.IsTrue(BlobStaging.Exists(StagingId), 'The caller reads its own staged file');
        Assert.IsFalse(BlobStaging.Exists(CreateGuid()), 'An unrelated id finds nothing');
    end;

    /// <summary>#320 AC9: a later playbook step reads @10.stagingId and the step log holds the id, never the bytes.</summary>
    [Test]
    procedure PlaybookReadsStagingId()
    var
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        InstanceId: Guid;
        Response: Text;
        StagingId: Text;
    begin
        Lib.Cleanup(PlaybookCodeTok);
        Lib.CreatePlaybook(PlaybookCodeTok);
        Lib.AddStep(PlaybookCodeTok, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.Report.SaveAs", '{"reportId":96455,"format":"XML","output":"staged","tableView":"WHERE(Number=CONST(1))"}', 0, '', 0);
        Lib.SetResultLogPaths(PlaybookCodeTok, 10, 'stagingId>stagingId');
        Lib.AddStatusSuccessCondition(PlaybookCodeTok, 10);
        Lib.AddStep(PlaybookCodeTok, 20, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.Report.SaveAs", '{"reportId":96455,"format":"XML","tableView":"WHERE(Number=CONST(1))","ref":"@10.stagingId"}', 0, '', 0);
        Lib.SetNextSteps(PlaybookCodeTok, 10, 20, 0);
        Lib.SetNextSteps(PlaybookCodeTok, 20, 0, 0);

        Lib.RunPlaybook(PlaybookCodeTok, InstanceId);

        Instance.Get(InstanceId);
        Assert.AreEqual(Instance.Status::Completed, Instance.Status, 'The playbook completes');
        StepLog.Get(InstanceId, 10, 0);
        Response := StepLog.GetResponseReceived();
        Assert.IsTrue(Response.Contains('stagingId'), 'The step log holds the staging id');
        Assert.IsFalse(Response.Contains('base64'), 'The step log never holds document bytes');
        StagingId := CopyStr(Response, StrPos(Response, 'stagingId') + 12, 36);
        StepLog.Get(InstanceId, 20, 0);
        Assert.IsTrue(StepLog.GetRequestSent().Contains(StagingId), 'Step 20 reads @10.stagingId resolved to the id');
        Lib.Cleanup(PlaybookCodeTok);
    end;

    /// <summary>#320 AC10: the contract lists output, the new answer fields, the staged example and the limit text in both languages.</summary>
    [Test]
    procedure ContractDescribesStagedOutput()
    begin
        VerifyContract(1033, 'staged');
        VerifyContract(1039, 'staged');
    end;

    /// <summary>#607 AC1, AC2: the response chapter lists status for the staged answer only, and only the staged example answers Success.</summary>
    [Test]
    procedure Scenario607_SaveAsHelpListsStatusAndWarnings()
    var
        Contract: Interface "Msg Contract ori";
        Response: JsonObject;
        Examples: JsonArray;
        Token: JsonToken;
        ExampleToken: JsonToken;
        StagedExamples: Integer;
    begin
        Contract := "Message Type ori"::"Orchestrator.Report.SaveAs";
        Assert.IsTrue(Contract.GetResponse(Response), 'response');
        Assert.IsTrue(Response.SelectToken('$.fields[?(@.name == ''status'')].type', Token), 'status is listed');
        Assert.AreEqual('string', Token.AsValue().AsText(), 'status is a string');
        Assert.IsTrue(Response.SelectToken('$.fields[?(@.name == ''status'')].description', Token), 'status has a description');
        Assert.AreEqual('Success. Only present when the file was saved for later use (staged is true).', Token.AsValue().AsText(), 'The help says when status is present');
        Assert.IsTrue(Response.SelectToken('$.fields[?(@.name == ''warnings'')].type', Token), 'warnings is listed');
        Assert.AreEqual('array', Token.AsValue().AsText(), 'warnings is an array');
        Assert.IsTrue(Response.SelectToken('$.fields[?(@.name == ''warnings'')].description', Token), 'warnings has a description');
        Assert.AreEqual('Only present when the file was saved for later use and the request has an unknown data key or a subject, which this message type does not use. Each warning names what was ignored.', Token.AsValue().AsText(), 'The help says when warnings is present');
        Assert.IsTrue(Contract.GetExamples(Examples), 'examples');
        foreach ExampleToken in Examples do
            if ExampleToken.SelectToken('$.response.staged', Token) then begin
                StagedExamples += 1;
                Assert.IsTrue(ExampleToken.SelectToken('$.response.status', Token), 'The staged example has status');
                Assert.AreEqual('Success', Token.AsValue().AsText(), 'status in the staged example');
                Assert.IsFalse(ExampleToken.SelectToken('$.response.warnings', Token), 'warnings is not in the example');
            end else
                if ExampleToken.SelectToken('$.response.status', Token) then
                    Assert.AreEqual('Error', Token.AsValue().AsText(), 'Without staged only a refusal example has status');
        Assert.AreEqual(1, StagedExamples, 'One staged example');
    end;

    /// <summary>#320 AC11: the roster row and decision-tree line name output = staged and stagingId.</summary>
    [Test]
    procedure HelpRosterMentionsStaged()
    var
        HelpCu: Codeunit "Help ori";
        Overview: Text;
    begin
        Overview := HelpCu.GetOverview();
        Assert.IsTrue(Overview.Contains('output = staged'), 'Decision tree names output = staged');
        Assert.IsTrue(Overview.Contains('staged returns `stagingId`'), 'Roster row names stagingId');
    end;

    procedure SetLimits(InlineLimit: Integer; MaxStaged: Integer)
    begin
        InlineLimitOverride := InlineLimit;
        MaxStagedOverride := MaxStaged;
    end;

    /// <summary>Returns the binary render observed immediately before BlobStaging.Create.</summary>
    procedure GetRenderedBase64(): Text
    begin
        exit(RenderedBase64);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Report Msg Handler ori", 'OnBeforeStageRendered', '', false, false)]
    local procedure CaptureRenderedBytes(RenderedBlob: Codeunit "Temp Blob")
    var
        Base64Convert: Codeunit "Base64 Convert";
        RenderedIn: InStream;
    begin
        RenderedBlob.CreateInStream(RenderedIn);
        RenderedBase64 := Base64Convert.ToBase64(RenderedIn);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Report Msg Handler ori", 'OnGetInlineLimitBytes', '', false, false)]
    local procedure OverrideInlineLimit(var Bytes: Integer)
    begin
        if InlineLimitOverride <> 0 then
            Bytes := InlineLimitOverride;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Report Msg Handler ori", 'OnGetMaxStagedBytes', '', false, false)]
    local procedure OverrideMaxStaged(var Bytes: Integer)
    begin
        if MaxStagedOverride <> 0 then
            Bytes := MaxStagedOverride;
    end;

    local procedure RenderWith(var TempArgument: Record "Message Argument ori" temporary; ExtraJson: Text)
    var
        Handler: Codeunit "Report Msg Handler ori";
        Request: JsonObject;
        Extra: JsonObject;
        PropertyKey: Text;
        Token: JsonToken;
    begin
        Request.Add('reportId', Report::"Layout Sample Report ori");
        Request.Add('tableView', 'WHERE(Number=CONST(1))');
        Extra.ReadFrom(ExtraJson);
        foreach PropertyKey in Extra.Keys() do begin
            Extra.Get(PropertyKey, Token);
            Request.Add(PropertyKey, Token);
        end;
        TempArgument.Init();
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
        Handler.ExecuteSaveAs(TempArgument);
    end;

    local procedure ResponseValue(var TempArgument: Record "Message Argument ori" temporary; PropertyName: Text): Text
    var
        Response: JsonObject;
        Token: JsonToken;
    begin
        Response := TempArgument.GetResponseJson();
        Assert.IsTrue(Response.Get(PropertyName, Token), 'Staged answer has ' + PropertyName);
        exit(Format(Token.AsValue().AsText()));
    end;

    local procedure AssertStagedAnswer(var TempArgument: Record "Message Argument ori" temporary; FormatName: Text; Mime: Text; Extension: Text)
    var
        BlobStaging: Codeunit "Blob Staging ori";
        TempBlob: Codeunit "Temp Blob";
        Base64Convert: Codeunit "Base64 Convert";
        Response: JsonObject;
        Token: JsonToken;
        StagedIn: InStream;
        StagingId: Guid;
        ContentType: Text;
        FileName: Text;
        IdText: Text;
        ExpectedBase64: Text;
    begin
        Response := TempArgument.GetResponseJson();
        Assert.IsFalse(Response.Contains('base64'), 'A staged answer carries no base64');
        Response.Get('staged', Token);
        Assert.IsTrue(Token.AsValue().AsBoolean(), 'staged is true');
        IdText := ResponseValue(TempArgument, 'stagingId');
        Assert.AreEqual(36, StrLen(IdText), 'stagingId is a GUID without braces');
        Assert.AreEqual(LowerCase(IdText), IdText, 'stagingId is lowercase');
        Assert.AreEqual(Mime, ResponseValue(TempArgument, 'contentType'), 'contentType');
        Assert.AreEqual(FormatName, ResponseValue(TempArgument, 'format'), 'format');
        Assert.IsTrue(ResponseValue(TempArgument, 'fileName').EndsWith(Extension), 'fileName extension');
        Response.Get('byteSize', Token);
        ExpectedBase64 := LimitSeam.GetRenderedBase64();
        Assert.IsTrue(ExpectedBase64 <> '', 'The original render was captured before staging');
        Evaluate(StagingId, IdText);
        Assert.IsTrue(BlobStaging.Exists(StagingId), 'The staging row exists for the caller');
        Assert.IsTrue(BlobStaging.Take(StagingId, TempBlob, ContentType, FileName), 'The staged bytes can be taken');
        Assert.AreEqual(Token.AsValue().AsInteger(), TempBlob.Length(), 'Row size equals byteSize');
        TempBlob.CreateInStream(StagedIn);
        Assert.AreEqual(ExpectedBase64, Base64Convert.ToBase64(StagedIn), 'Every staged byte matches the same original render for ' + FormatName);
        Assert.AreEqual(Mime, ContentType, 'Row content type');
        Assert.AreEqual(ResponseValue(TempArgument, 'fileName'), FileName, 'Row file name');
    end;

    local procedure VerifyStagedFormats(LanguageId: Integer)
    begin
        VerifyStagedOne('PDF', 'PDF', 'application/pdf', '.pdf', LanguageId);
        VerifyStagedOne('Word', 'Word', 'application/vnd.openxmlformats-officedocument.wordprocessingml.document', '.docx', LanguageId);
        VerifyStagedOne('Excel', 'Excel', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet', '.xlsx', LanguageId);
        VerifyStagedOne('XML', 'XML', 'application/xml', '.xml', LanguageId);
    end;

    local procedure VerifyStagedOne(FormatText: Text; FormatName: Text; Mime: Text; Extension: Text; LanguageId: Integer)
    var
        TempStaged: Record "Message Argument ori" temporary;
        PriorLanguage: Integer;
    begin
        PriorLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        Clear(LimitSeam);
        BindSubscription(LimitSeam);
        RenderWith(TempStaged, '{"format":"' + FormatText + '","output":"staged"}');
        GlobalLanguage(PriorLanguage);
        AssertStagedAnswer(TempStaged, FormatName, Mime, Extension);
        UnbindSubscription(LimitSeam);
    end;

    local procedure VerifyOutputRefusal(OutputJson: Text; LanguageId: Integer)
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Report Msg Handler ori";
        Request: JsonObject;
        PriorLanguage: Integer;
    begin
        Request.ReadFrom('{"reportId":96455,"tableView":"WHERE(Number=CONST(1))","output":' + OutputJson + '}');
        TempArgument.Init();
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
        PriorLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        asserterror Handler.ExecuteSaveAs(TempArgument);
        GlobalLanguage(PriorLanguage);
        Assert.IsTrue(GetLastErrorText().Contains('inline'), 'The refusal names inline');
        Assert.IsTrue(GetLastErrorText().Contains('staged'), 'The refusal names staged');
        Assert.AreEqual(0, TempArgument.GetResponseContentLength(), 'Nothing is rendered or stored');
    end;

    local procedure VerifyContract(LanguageId: Integer; ExpectedChoice: Text)
    var
        SaveMsg: Codeunit "Report SaveAs Msg ori";
        Parameters: JsonArray;
        Examples: JsonArray;
        Response: JsonObject;
        Notes: Text;
        ParametersText: Text;
        ExamplesText: Text;
        ResponseText: Text;
        PriorLanguage: Integer;
    begin
        PriorLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        SaveMsg.GetParameters(Parameters);
        SaveMsg.GetExamples(Examples);
        SaveMsg.GetResponse(Response);
        SaveMsg.GetNotes(Notes);
        GlobalLanguage(PriorLanguage);
        Parameters.WriteTo(ParametersText);
        Examples.WriteTo(ExamplesText);
        Response.WriteTo(ResponseText);
        Assert.IsTrue(ParametersText.Contains('"name":"output"'), 'output parameter listed');
        Assert.IsTrue(ParametersText.Contains('"allowed":["inline","staged"]'), 'output choices');
        Assert.IsTrue(ParametersText.Contains('"default":"inline"'), 'output default');
        Assert.IsTrue(ExamplesText.Contains('"output":"staged"'), 'staged example');
        Assert.IsTrue(ResponseText.Contains('stagingId') and ResponseText.Contains('byteSize') and ResponseText.Contains('fileName'), 'new response fields');
        Assert.IsTrue(Notes.Contains(ExpectedChoice), 'Help names staged');
        Assert.IsFalse(Notes.Contains('return inline;'), 'The old inline-only sentence is gone');
    end;

    local procedure VerifyOutput(OutputFormat: Text; ExpectedMime: Text; Magic: Text; LanguageId: Integer)
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Report Msg Handler ori";
        Request: JsonObject;
        Input: InStream;
        Prefix: Text;
        ByteLength: BigInteger;
        PriorLanguage: Integer;
    begin
        // [GIVEN] An extension-owned report, restricted to its single successful fixture row.
        Request.Add('reportId', Report::"Layout Sample Report ori");
        Request.Add('tableView', 'WHERE(Number=CONST(1))');
        if OutputFormat <> '' then
            Request.Add('format', OutputFormat);
        TempArgument.Init();
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
        PriorLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        // [WHEN] The handler renders the requested format.
        Handler.ExecuteSaveAs(TempArgument);
        GlobalLanguage(PriorLanguage);
        // [THEN] The content type and file signature agree, and size is the actual byte length.
        Assert.AreEqual(ExpectedMime, TempArgument."Content Type", 'MIME type matches rendered format');
        Assert.IsTrue(TempArgument.GetResponseContentLength() > 0, 'Rendered file is not empty');
        TempArgument."Response Content".CreateInStream(Input, TextEncoding::UTF8);
        ByteLength := TempArgument.GetResponseContentLength();
        Assert.AreEqual(Input.Length(), ByteLength, 'Length counts stream bytes');
        Input.ReadText(Prefix, StrLen(Magic));
        Assert.AreEqual(Magic, Prefix, 'Original file signature survives');
    end;

    local procedure VerifyRefusal(RequestText: Text; LanguageId: Integer)
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Report Msg Handler ori";
        Request: JsonObject;
        PriorLanguage: Integer;
    begin
        Request.ReadFrom(RequestText);
        TempArgument.Init();
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
        PriorLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        asserterror Handler.ExecuteSaveAs(TempArgument);
        GlobalLanguage(PriorLanguage);
        Assert.IsTrue(GetLastErrorText() <> '', 'Invalid input produces a refusal');
        Assert.AreEqual(0, TempArgument.GetResponseContentLength(), 'Refused input produces no document');
    end;

    local procedure AssertMapping(Mapping: JsonObject)
    var
        Token: JsonToken;
    begin
        Mapping.Get('PDF', Token);
        Assert.AreEqual('application/pdf', Token.AsValue().AsText(), 'PDF mapping');
        Mapping.Get('Word', Token);
        Assert.AreEqual('application/vnd.openxmlformats-officedocument.wordprocessingml.document', Token.AsValue().AsText(), 'Word mapping');
        Mapping.Get('Excel', Token);
        Assert.AreEqual('application/vnd.openxmlformats-officedocument.spreadsheetml.sheet', Token.AsValue().AsText(), 'Excel mapping');
        Mapping.Get('XML', Token);
        Assert.AreEqual('application/xml', Token.AsValue().AsText(), 'XML mapping');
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
}
