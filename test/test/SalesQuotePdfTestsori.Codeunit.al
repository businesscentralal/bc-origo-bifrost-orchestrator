namespace Origo.Bifrost.Orchestrator.Test;

using Microsoft.Inventory.Item;
using Microsoft.Sales.Customer;
using Microsoft.Sales.Document;
using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.TestLibraries.Utilities;
using System.Text;
using System.Utilities;

/// <summary>
/// Acceptance tests for Sales.Quote.Pdf (#92): a quote number or SystemId returns a PDF,
/// an unknown quote is RecordNotFound, and a non-quote document is not accepted.
/// </summary>
codeunit 96471 "Sales Quote Pdf Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;
    EventSubscriberInstance = Manual;

    var
        Assert: Codeunit "Library Assert";
        LibrarySales: Codeunit "Library - Sales";
        LibraryInventory: Codeunit "Library - Inventory";
        MarkerTok: Label 'FRAR-Q92', Locked = true;

    [Test]
    procedure MissingQuoteIsMissingParameter()
    begin
        // [SCENARIO #92] A call with no quote number and no SystemId is MissingParameter and tells the caller what to send.
        AssertRefusal('{}', 'MissingParameter');
    end;

    [Test]
    procedure UnknownQuoteNumberIsRecordNotFound()
    begin
        // [SCENARIO #92] An unknown quote number is RecordNotFound and names a next step.
        AssertRefusal('{"quoteNo":"NO-SUCH-QUOTE-92"}', 'RecordNotFound');
    end;

    [Test]
    procedure UnknownSystemIdIsRecordNotFound()
    var
        MissingId: Guid;
    begin
        // [SCENARIO #92] An unknown SystemId is RecordNotFound.
        MissingId := CreateGuid();
        AssertRefusal('{"systemId":"' + Format(MissingId, 0, 4) + '"}', 'RecordNotFound');
    end;

    [Test]
    procedure NumericQuoteNoIsInvalidParameterFormat()
    begin
        // [SCENARIO #92] A quote number sent as a JSON number is invalid input.
        AssertRefusal('{"quoteNo":12345}', 'InvalidParameterFormat');
    end;

    /// <summary>Preserves the PDF and returns its stable filename when selected by quote number.</summary>
    [Test]
    procedure Scenario_AC01_AC02_QuoteNumber_ReturnsNamedPdf()
    var
        SalesHeader: Record "Sales Header";
        TempArgument: Record "Message Argument ori" temporary;
    begin
        // Story #177 AC01/AC02 | Time: independent of Today/WorkDate | Risk: standard report selection.
        // [GIVEN] A self-seeded sales quote.
        DeleteMarkedDocuments();
        CreateQuote(SalesHeader);
        // [WHEN] The quote is printed through the public dispatcher by number.
        DispatchJson('{"quoteNo":"' + SalesHeader."No." + '"}', TempArgument);
        // [THEN] Binary PDF content and the stable filename survive dispatch.
        AssertPdf(TempArgument, SalesHeader.SystemId);
        DeleteMarkedDocuments();
    end;

    [Test]
    procedure SystemIdReturnsPdf()
    var
        SalesHeader: Record "Sales Header";
        TempArgument: Record "Message Argument ori" temporary;
    begin
        // [SCENARIO #92] The quote SystemId returns a non-empty PDF.
        DeleteMarkedDocuments();
        CreateQuote(SalesHeader);
        DispatchJson('{"systemId":"' + Format(SalesHeader.SystemId, 0, 4) + '"}', TempArgument);
        AssertPdf(TempArgument, SalesHeader.SystemId);
        DeleteMarkedDocuments();
    end;

    [Test]
    procedure SubjectReturnsPdf()
    var
        SalesHeader: Record "Sales Header";
        ResponseBlob: Codeunit "Temp Blob";
        ContentType: Text;
    begin
        // [SCENARIO #92] The quote number in subject returns a non-empty PDF.
        DeleteMarkedDocuments();
        CreateQuote(SalesHeader);
        DispatchSubject(SalesHeader."No.", 1033, ContentType, ResponseBlob);
        Assert.AreEqual(ExpectedContentType(SalesHeader.SystemId), ContentType, 'The public dispatcher preserves the PDF filename');
        Assert.IsTrue(ResponseBlob.Length() > 100, 'pdf length');
        Assert.IsTrue(BlobStartsWithPdf(ResponseBlob), 'pdf header');
        DeleteMarkedDocuments();
    end;

    /// <summary>Uses the SystemId for a safe filename in both supported languages, regardless of quote-number characters.</summary>
    [Test]
    procedure Scenario_AC02_UnsafeNumber_BothLanguagesKeepStableFilename()
    var
        SalesHeader: Record "Sales Header";
        ResponseBlob: Codeunit "Temp Blob";
        ContentType: Text;
        EnglishContentType: Text;
    begin
        // Story #177 AC02 | Time: independent of Today/WorkDate | Risk: standard report selection.
        // [GIVEN] A quote whose number is unsuitable as a filename or MIME parameter.
        DeleteMarkedDocuments();
        CreateDocument(SalesHeader, SalesHeader."Document Type"::Quote, 'BIFT/177"Á:012345678');

        // [WHEN] The same quote is requested in English and Icelandic.
        DispatchSubject(SalesHeader."No.", 1033, EnglishContentType, ResponseBlob);
        Assert.IsTrue(BlobStartsWithPdf(ResponseBlob), 'English response is still a PDF');
        Clear(ResponseBlob);
        DispatchSubject(SalesHeader."No.", 1039, ContentType, ResponseBlob);

        // [THEN] Both responses name the same SystemId-based PDF without unsafe quote-number characters.
        Assert.AreEqual(ExpectedContentType(SalesHeader.SystemId), EnglishContentType, 'English filename');
        Assert.AreEqual(EnglishContentType, ContentType, 'Filename is independent of request language');
        Assert.IsTrue(BlobStartsWithPdf(ResponseBlob), 'Icelandic response is still a PDF');
        DeleteMarkedDocuments();
    end;

    /// <summary>Leaves invalid-input responses as JSON without PDF filename metadata.</summary>
    [Test]
    procedure Scenario_AC02_InvalidQuoteNumber_ReturnsJsonWithoutFilename()
    var
        TempArgument: Record "Message Argument ori" temporary;
        ResponseJson: JsonObject;
    begin
        // Story #177 AC02 | Time: independent of Today/WorkDate | Risk: None.
        // [GIVEN/WHEN] A quote number has the wrong JSON type.
        DispatchJson('{"quoteNo":12345}', TempArgument);

        // [THEN] The structured error retains JSON content type and has no PDF name parameter.
        Assert.IsTrue(TempArgument."Content Type" in ['application/json', 'text/json'], 'Error content type remains JSON');
        ResponseJson := TempArgument.GetResponseJson();
        Assert.AreEqual('Error', JsonText(ResponseJson, 'status'), 'Invalid quote status');
        Assert.AreEqual('InvalidParameterFormat', JsonText(ResponseJson, 'code'), 'Invalid quote error');
    end;

    [Test]
    procedure OrderSystemIdIsNotAQuote()
    var
        SalesHeader: Record "Sales Header";
    begin
        // [SCENARIO #92] The SystemId of a sales order is not a sales quote.
        DeleteMarkedDocuments();
        CreateOrder(SalesHeader);
        AssertRefusal('{"systemId":"' + Format(SalesHeader.SystemId, 0, 4) + '"}', 'RecordNotFound');
        DeleteMarkedDocuments();
    end;

    [Test]
    procedure ConflictingIdentifiersAreRefused()
    var
        FirstQuote: Record "Sales Header";
        SecondQuote: Record "Sales Header";
    begin
        // [SCENARIO #92] A quote number and a SystemId that name different quotes are ConflictingIdentifiers.
        DeleteMarkedDocuments();
        CreateQuote(FirstQuote);
        CreateQuote(SecondQuote);
        AssertRefusal('{"quoteNo":"' + FirstQuote."No." + '","systemId":"' + Format(SecondQuote.SystemId, 0, 4) + '"}', 'ConflictingIdentifiers');
        DeleteMarkedDocuments();
    end;

    [Test]
    procedure NameHasThreePartsAndHelpIsTranslated()
    var
        MessageTypeInterface: Interface "Msg Interface ori";
        Discovery: Interface "Msg Discovery ori";
        Contract: Interface "Msg Contract ori";
        Effect: JsonObject;
        Changes: JsonToken;
        Overview: Text;
        Notes: Text;
        PreviousLanguage: Integer;
        EnglishDescription: Text;
        IcelandicDescription: Text;
        EnglishSelection: Text;
        IcelandicSelection: Text;
        EnglishKeywords: Text;
        IcelandicKeywords: Text;
    begin
        // [SCENARIO #92] The message type name has three parts, and the discovery help has an is-IS translation.
        Assert.IsTrue("Message Type ori".Names().Contains('Sales.Quote.Pdf'), 'registered name');
        Assert.AreEqual(3, 'Sales.Quote.Pdf'.Split('.').Count(), 'three dot-separated parts');

        MessageTypeInterface := "Message Type ori"::"Sales.Quote.Pdf";
        Discovery := "Message Type ori"::"Sales.Quote.Pdf";
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        EnglishDescription := MessageTypeInterface.GetDescription();
        EnglishSelection := Discovery.GetSelectionDescription();
        EnglishKeywords := Discovery.GetKeywords();
        GlobalLanguage(1039);
        IcelandicDescription := MessageTypeInterface.GetDescription();
        IcelandicSelection := Discovery.GetSelectionDescription();
        IcelandicKeywords := Discovery.GetKeywords();
        GlobalLanguage(PreviousLanguage);

        // [SCENARIO #171 AC03] Both discovery languages and the contract disclose the report's interaction log side effect.
        Assert.IsTrue(EnglishDescription.Contains('interaction log entry'), 'en-US description discloses interaction logging');
        Assert.IsTrue(EnglishSelection.Contains('interaction log entry'), 'en-US selection discloses interaction logging');
        Assert.IsTrue(IcelandicDescription.Contains('samskiptaskrá'), 'is-IS description discloses interaction logging');
        Assert.IsTrue(IcelandicSelection.Contains('samskiptaskrá'), 'is-IS selection discloses interaction logging');
        Contract := "Message Type ori"::"Sales.Quote.Pdf";
        Assert.IsTrue(Contract.GetEffect(Effect), 'effect exists');
        Assert.IsTrue(Effect.Get('changes', Changes), 'effect changes exist');
        Assert.IsTrue(Changes.AsValue().AsText().Contains('interaction log entry when an interaction template is set up'), 'conditional interaction log effect');
        Assert.IsTrue(Contract.GetOverview(Overview), 'overview exists');
        Assert.IsTrue(Overview.Contains('interaction log entry'), 'overview discloses interaction logging');
        Assert.IsTrue(Contract.GetNotes(Notes), 'notes exist');
        Assert.IsTrue(Notes.Contains('interaction log entry'), 'notes disclose interaction logging');

        Assert.AreNotEqual('', EnglishDescription, 'en-US description');
        Assert.AreNotEqual(EnglishDescription, IcelandicDescription, 'is-IS description');
        Assert.AreNotEqual(EnglishSelection, IcelandicSelection, 'is-IS selection');
        Assert.AreNotEqual(EnglishKeywords, IcelandicKeywords, 'is-IS keywords');
        Assert.IsTrue(EnglishKeywords.Split(',').Count() >= 3, 'keywords');
        Assert.AreEqual("Msg Direction ori"::Both, MessageTypeInterface.GetMessageDirection(), 'direction');
    end;

    [Test]
    procedure HelpStatesTheQuoteArchiveSideEffect()
    var
        MessageTypeInterface: Interface "Msg Interface ori";
        Discovery: Interface "Msg Discovery ori";
        Contract: Interface "Msg Contract ori";
        Effect: JsonObject;
        Changes: JsonToken;
        Overview: Text;
        Notes: Text;
        PreviousLanguage: Integer;
        EnglishDescription: Text;
        IcelandicDescription: Text;
        EnglishSelection: Text;
        IcelandicSelection: Text;
        EnglishOverview: Text;
    begin
        // [SCENARIO #176 AC01] Happy path: the quote PDF help states the archive side effect in both catalogue languages.
        // [GIVEN] Sales.Quote.Pdf
        MessageTypeInterface := "Message Type ori"::"Sales.Quote.Pdf";
        Discovery := "Message Type ori"::"Sales.Quote.Pdf";
        Contract := "Message Type ori"::"Sales.Quote.Pdf";
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        EnglishDescription := MessageTypeInterface.GetDescription();
        EnglishSelection := Discovery.GetSelectionDescription();
        Assert.IsTrue(Contract.GetOverview(EnglishOverview), 'overview in 1033');
        GlobalLanguage(1039);
        IcelandicDescription := MessageTypeInterface.GetDescription();
        IcelandicSelection := Discovery.GetSelectionDescription();
        Assert.IsTrue(Contract.GetOverview(Overview), 'overview in 1039');
        GlobalLanguage(PreviousLanguage);

        // [THEN] en-US and is-IS catalogue texts name Archive Quotes Always and Sales Header Archive
        Assert.IsTrue(EnglishDescription.Contains('Archive Quotes is Always'), 'en-US description names Always');
        Assert.IsTrue(EnglishDescription.Contains('Sales Header Archive'), 'en-US description names the archive table');
        Assert.IsTrue(EnglishSelection.Contains('cannot be removed over MCP'), 'en-US selection says the archive stays');
        Assert.IsTrue(IcelandicDescription.Contains('Sales Header Archive'), 'is-IS description names the archive table');
        Assert.IsTrue(IcelandicDescription.Contains('Always'), 'is-IS description names Always');
        Assert.IsTrue(IcelandicSelection.Contains('Sales Header Archive'), 'is-IS selection names the archive table');
        Assert.IsTrue(IcelandicSelection.Contains('MCP'), 'is-IS selection names MCP');
        Assert.IsTrue(StrLen(EnglishDescription) <= 250, 'en-US description fits Text[250]');
        Assert.IsTrue(StrLen(IcelandicDescription) <= 250, 'is-IS description fits Text[250]');

        // [THEN] help chapters stay English and state the same side effect
        Assert.AreEqual(EnglishOverview, Overview, 'overview chapter stays English at 1039');
        Assert.IsTrue(Contract.GetEffect(Effect), 'effect exists');
        Assert.IsTrue(Effect.Get('changes', Changes), 'effect changes exist');
        Assert.IsTrue(Changes.AsValue().AsText().Contains('Sales Header Archive version that cannot be removed over MCP'), 'effect names the archive');
        Assert.IsTrue(EnglishOverview.Contains('Sales Header Archive'), 'overview names the archive');
        Assert.IsTrue(Contract.GetNotes(Notes), 'notes exist');
        Assert.IsTrue(Notes.Contains('Sales Header Archive'), 'notes name the archive');
    end;

    [Test]
    procedure HelpDoesNotSayTheQuoteArchiveIsRemoved()
    var
        Contract: Interface "Msg Contract ori";
        Notes: Text;
    begin
        // [SCENARIO #176] Invalid reading: the help must not say the archived quote is removed.
        // [GIVEN] Sales.Quote.Pdf notes
        Contract := "Message Type ori"::"Sales.Quote.Pdf";
        Assert.IsTrue(Contract.GetNotes(Notes), 'notes exist');
        // [THEN] the archive cannot be removed over MCP, and the notes do not say it is deleted
        Assert.IsTrue(Notes.Contains('cannot be removed over MCP'), 'notes say the archive stays');
        Assert.IsFalse(Notes.Contains('deleted'), 'notes do not say the archive is deleted');
    end;

    [Test]
    procedure HelpLimitsQuoteArchivingToAlways()
    var
        Contract: Interface "Msg Contract ori";
        Effect: JsonObject;
        Changes: JsonToken;
        Notes: Text;
    begin
        // [SCENARIO #176] Edge: Question and Never do not archive on this call, and a replacement report may not.
        Contract := "Message Type ori"::"Sales.Quote.Pdf";
        Assert.IsTrue(Contract.GetEffect(Effect), 'effect exists');
        Assert.IsTrue(Effect.Get('changes', Changes), 'effect changes exist');
        Assert.IsTrue(Changes.AsValue().AsText().Contains('Question and Never do not archive on this call'), 'effect limits archiving to Always');
        Assert.IsTrue(Changes.AsValue().AsText().Contains('A replacement report may not archive'), 'effect allows a replacement report to skip archiving');
        Assert.IsFalse(Changes.AsValue().AsText().Contains('always archives'), 'effect does not say every print archives');
        Assert.IsTrue(Contract.GetNotes(Notes), 'notes exist');
        Assert.IsTrue(Notes.Contains('this call does not confirm'), 'notes say a Question setup is not confirmed');
        Assert.IsTrue(Notes.Contains('Never does not archive'), 'notes name Never');
    end;

    local procedure AssertRefusal(RequestText: Text; ExpectedCode: Text)
    var
        TempArgument: Record "Message Argument ori" temporary;
        ResponseJson: JsonObject;
    begin
        DispatchJson(RequestText, TempArgument);
        ResponseJson := TempArgument.GetResponseJson();
        Assert.AreEqual('Error', JsonText(ResponseJson, 'status'), RequestText);
        Assert.AreEqual(ExpectedCode, JsonText(ResponseJson, 'code'), RequestText);
        Assert.AreNotEqual('', JsonText(ResponseJson, 'nextStep'), 'nextStep ' + RequestText);
    end;

    local procedure AssertPdf(var TempArgument: Record "Message Argument ori" temporary; QuoteSystemId: Guid)
    var
        InStream: InStream;
        Prefix: Text;
    begin
        Assert.AreEqual(ExpectedContentType(QuoteSystemId), TempArgument."Content Type", 'The caller receives the stable filename in the MIME metadata');
        TempArgument.CalcFields("Response Content");
        Assert.IsTrue(TempArgument."Response Content".Length > 100, 'pdf length');
        TempArgument."Response Content".CreateInStream(InStream);
        InStream.ReadText(Prefix, 4);
        Assert.AreEqual('%PDF', Prefix, 'pdf header');
    end;

    local procedure ExpectedContentType(QuoteSystemId: Guid): Text
    begin
        exit('application/pdf; name="SalesQuote-' + Format(QuoteSystemId, 0, 4).ToLower() + '.pdf"');
    end;

    local procedure BlobStartsWithPdf(var TempBlob: Codeunit "Temp Blob"): Boolean
    var
        InStream: InStream;
        Prefix: Text;
    begin
        TempBlob.CreateInStream(InStream);
        InStream.ReadText(Prefix, 4);
        exit(Prefix = '%PDF');
    end;

    local procedure DispatchJson(RequestText: Text; var TempArgument: Record "Message Argument ori" temporary)
    var
        Helper: Codeunit "Orch Dispatch Helper ori";
        RequestJson: JsonObject;
    begin
        TempArgument.Init();
        TempArgument.Insert();
        RequestJson.ReadFrom(RequestText);
        TempArgument.SetRequestJson(RequestJson);
        Helper.Execute("Message Type ori"::"Sales.Quote.Pdf", TempArgument);
    end;

    local procedure DispatchSubject(Subject: Text[250]; LanguageId: Integer; var ContentType: Text; var ResponseBlob: Codeunit "Temp Blob")
    var
        Dispatcher: Codeunit "Dispatcher ori";
        RequestContent: BigText;
        ResponseContentType: Text[100];
        ResponseTime: Duration;
        EmptyTaskId: Guid;
        MessageId: Guid;
    begin
        RequestContent.AddText('{}');
        Dispatcher.EnqueueAndProcess("Message Type ori"::"Sales.Quote.Pdf", "Message Version ori"::"1.0", Subject, '', 'text/json', RequestContent, EmptyTaskId, LanguageId, MessageId, ResponseBlob, ResponseContentType, ResponseTime);
        ContentType := ResponseContentType;
    end;

    local procedure JsonText(ResponseJson: JsonObject; PropertyKey: Text): Text
    var
        Token: JsonToken;
    begin
        if not ResponseJson.Get(PropertyKey, Token) then
            exit('');
        if not Token.IsValue() then
            exit('');
        exit(Token.AsValue().AsText());
    end;

    local procedure CreateQuote(var SalesHeader: Record "Sales Header")
    begin
        CreateDocument(SalesHeader, SalesHeader."Document Type"::Quote, '');
    end;

    local procedure CreateOrder(var SalesHeader: Record "Sales Header")
    begin
        CreateDocument(SalesHeader, SalesHeader."Document Type"::Order, '');
    end;

    local procedure CreateDocument(var SalesHeader: Record "Sales Header"; DocumentType: Enum "Sales Document Type"; DocumentNo: Code[20])
    var
        Customer: Record Customer;
        Item: Record Item;
        SalesLine: Record "Sales Line";
    begin
        LibrarySales.CreateCustomer(Customer);
        LibraryInventory.CreateItem(Item);
        if DocumentNo = '' then
            LibrarySales.CreateSalesHeader(SalesHeader, DocumentType, Customer."No.")
        else begin
            SalesHeader.Init();
            SalesHeader."Document Type" := DocumentType;
            SalesHeader."No." := DocumentNo;
            SalesHeader.Insert(true);
            SalesHeader.Validate("Sell-to Customer No.", Customer."No.");
            SalesHeader.Modify(true);
        end;
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, Item."No.", 1);
        SalesLine.Validate("Unit Price", 100);
        SalesLine.Modify(true);
        SalesHeader.Get(SalesHeader."Document Type", SalesHeader."No.");
        SalesHeader."Your Reference" := MarkerTok;
        SalesHeader.Modify(true);
    end;

    local procedure DeleteMarkedDocuments()
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        Ids: List of [Guid];
        DocumentId: Guid;
    begin
        SalesHeader.SetRange("Your Reference", MarkerTok);
        if SalesHeader.FindSet() then
            repeat
                Ids.Add(SalesHeader.SystemId);
            until SalesHeader.Next() = 0;
        foreach DocumentId in Ids do
            if SalesHeader.GetBySystemId(DocumentId) then begin
                SalesLine.SetRange("Document Type", SalesHeader."Document Type");
                SalesLine.SetRange("Document No.", SalesHeader."No.");
                SalesLine.DeleteAll(true);
                SalesHeader.Delete(true);
            end;
    end;

    var
        Seam: Codeunit "Sales Quote Pdf Tests ori";
        RenderedBase64: Text;
        RenderCount: Integer;
        EmptyRender: Boolean;
        MaxStagedOverride: Integer;

    /// <summary>AC02: output staged answers staged, stagingId, contentType, fileName and byteSize and no inline content.</summary>
    [Test]
    procedure Scenario_AC02_QuoteStaged()
    var
        TempArgument: Record "Message Argument ori" temporary;
        DocId: Guid;
        DocNo: Code[20];
    begin
        CreateDoc(DocId, DocNo);
        StartSeam();
        RunRequest(TempArgument, '{"quoteNo":"' + DocNo + '","output":"staged"}');
        StopSeam();
        AssertStagedAnswer(TempArgument, DocId);
        DeleteStaged(TempArgument);
        DeleteDoc();
    end;

    /// <summary>AC05: the staged bytes read back through Blob Staging equal the render; Source is the message type name.</summary>
    [Test]
    procedure Scenario_AC05_QuoteReadback()
    var
        TempArgument: Record "Message Argument ori" temporary;
        BlobStaging: Codeunit "Blob Staging ori";
        TempBlob: Codeunit "Temp Blob";
        Base64Convert: Codeunit "Base64 Convert";
        BlobStagingRef: RecordRef;
        StagedIn: InStream;
        StagingId: Guid;
        ContentType: Text;
        FileName: Text;
        DocId: Guid;
        DocNo: Code[20];
    begin
        CreateDoc(DocId, DocNo);
        StartSeam();
        RunRequest(TempArgument, '{"quoteNo":"' + DocNo + '","output":"staged"}');
        StopSeam();
        Evaluate(StagingId, ResponseValue(TempArgument, 'stagingId'));
        Assert.IsTrue(BlobStaging.Exists(StagingId), 'The staging row exists for the caller');
        Assert.IsTrue(RenderedBase64 <> '', 'The render was observed');
        Assert.IsTrue(BlobStaging.Read(StagingId, TempBlob, ContentType, FileName), 'The staged bytes can be read');
        TempBlob.CreateInStream(StagedIn);
        Assert.AreEqual(RenderedBase64, Base64Convert.ToBase64(StagedIn), 'Every staged byte equals the render');
        Assert.AreEqual('application/pdf', ContentType, 'Row content type');
        Assert.AreEqual(ResponseValue(TempArgument, 'fileName'), FileName, 'Row file name');
        BlobStagingRef.Open(10078382);
        Assert.IsTrue(BlobStagingRef.GetBySystemId(StagingId), 'The staging row is found by its id');
        Assert.AreEqual('Sales.Quote.Pdf', Format(BlobStagingRef.Field(6).Value), 'Source is the message type name');
        DeleteStaged(TempArgument);
        DeleteDoc();
    end;

    /// <summary>AC08: output left out answers the PDF inline.</summary>
    [Test]
    procedure Scenario_AC08_QuoteInline()
    var
        TempArgument: Record "Message Argument ori" temporary;
        DocId: Guid;
        DocNo: Code[20];
    begin
        CreateDoc(DocId, DocNo);
        RunRequest(TempArgument, '{"quoteNo":"' + DocNo + '"}');
        AssertInlinePdf(TempArgument);
        TempArgument.Reset();
        TempArgument.DeleteAll();
        RunRequest(TempArgument, '{"quoteNo":"' + DocNo + '","output":"INLINE"}');
        AssertInlinePdf(TempArgument);
        DeleteDoc();
    end;

    /// <summary>AC11: an unsupported output is InvalidParameter on output and nothing is printed.</summary>
    [Test]
    procedure Scenario_AC11_QuoteBadOutput()
    var
        TempArgument: Record "Message Argument ori" temporary;
        DocId: Guid;
        DocNo: Code[20];
        PrintedBefore: Integer;
    begin
        CreateDoc(DocId, DocNo);
        PrintedBefore := PrintedOf(DocNo);
        asserterror RunRequest(TempArgument, '{"quoteNo":"' + DocNo + '","output":"zip"}');
        Assert.ExpectedError('Unsupported output');
        ClearLastError();
        Assert.AreEqual(PrintedBefore, PrintedOf(DocNo), 'No. Printed is unchanged');
        TempArgument.Reset();
        TempArgument.DeleteAll();
        asserterror RunRequest(TempArgument, '{"quoteNo":"' + DocNo + '","output":null}');
        Assert.ExpectedError('Unsupported output');
        ClearLastError();
        DeleteDoc();
    end;

    /// <summary>AC19: staged and empty: the report produced no bytes, refusal, no staging row.</summary>
    [Test]
    procedure Scenario_AC19_QuoteEmptyStaged()
    var
        TempArgument: Record "Message Argument ori" temporary;
        DocId: Guid;
        DocNo: Code[20];
        RowsBefore: Integer;
    begin
        CreateDoc(DocId, DocNo);
        RowsBefore := StagedRows();
        EmptyRender := true;
        StartSeam();
        RunRequest(TempArgument, '{"quoteNo":"' + DocNo + '","output":"staged"}');
        StopSeam();
        Assert.AreEqual('BusinessCentralError', ResponseValue(TempArgument, 'code'), 'Error code: ' + TempArgument.GetResponseText());
        Assert.IsFalse(TempArgument.GetResponseJson().Contains('stagingId'), 'No stagingId');
        Assert.AreEqual(RowsBefore, StagedRows(), 'No staging row');
        DeleteDoc();
    end;

    /// <summary>Contract: the contract parts document output staged, the staged fields, the new errors, the example and @N.stagingId.</summary>
    [Test]
    procedure Scenario_AC21_QuoteContractStaged()
    var
        Contract: Interface "Msg Contract ori";
        Parameters: JsonArray;
        Response: JsonObject;
        Errors: JsonArray;
        Examples: JsonArray;
        Notes: Text;
        Effect: JsonObject;
        Text1: Text;
        Language: Integer;
    begin
        Contract := "Message Type ori"::"Sales.Quote.Pdf";
        Assert.IsTrue(Contract.GetParameters(Parameters), 'parameters');
        Parameters.WriteTo(Text1);
        Assert.IsTrue(Text1.Contains('"output"'), 'output parameter');
        Assert.IsTrue(Text1.Contains('staged'), 'output parameter names staged');
        Assert.IsTrue(Contract.GetResponse(Response), 'response');
        Response.WriteTo(Text1);
        Assert.IsTrue(Text1.Contains('stagingId') and Text1.Contains('byteSize') and Text1.Contains('fileName') and Text1.Contains('contentType'), 'staged response fields');
        Assert.IsTrue(Contract.GetErrors(Errors), 'errors');
        Errors.WriteTo(Text1);
        Assert.IsTrue(Text1.Contains('InvalidParameter') and Text1.Contains('PreconditionFailed'), 'new errors');
        Assert.IsTrue(Contract.GetExamples(Examples), 'examples');
        Examples.WriteTo(Text1);
        Assert.IsTrue(Text1.Contains('"staged":true') or Text1.Contains('\"staged\":true'), 'staged example');
        Assert.IsTrue(Contract.GetNotes(Notes), 'notes');
        Assert.IsTrue(Notes.Contains('@N.stagingId'), 'notes name @N.stagingId');
        Assert.IsTrue(Contract.GetEffect(Effect), 'effect');
        Effect.WriteTo(Text1);
        Assert.IsTrue(Text1.Contains('Blob Staging'), 'effect names the staging row');
        Language := GlobalLanguage();
        GlobalLanguage(1039);
        Contract.GetNotes(Notes);
        GlobalLanguage(Language);
        Assert.IsTrue(Notes.Contains('@N.stagingId'), 'is-IS notes still name @N.stagingId');
    end;

    /// <summary>#607 AC1, AC2: the response chapter lists status for the staged answer only, and only the staged example answers Success.</summary>
    [Test]
    procedure Scenario607_QuoteHelpListsStatus()
    var
        Contract: Interface "Msg Contract ori";
        Response: JsonObject;
        Examples: JsonArray;
        Token: JsonToken;
        ExampleToken: JsonToken;
        StagedExamples: Integer;
    begin
        Contract := "Message Type ori"::"Sales.Quote.Pdf";
        Assert.IsTrue(Contract.GetResponse(Response), 'response');
        Assert.IsTrue(Response.SelectToken('$.fields[?(@.name == ''status'')].type', Token), 'status is listed');
        Assert.AreEqual('string', Token.AsValue().AsText(), 'status is a string');
        Assert.IsTrue(Response.SelectToken('$.fields[?(@.name == ''status'')].description', Token), 'status has a description');
        Assert.AreEqual('Only with output staged: Success.', Token.AsValue().AsText(), 'The help says when status is present');
        Assert.IsTrue(Contract.GetExamples(Examples), 'examples');
        foreach ExampleToken in Examples do
            if ExampleToken.SelectToken('$.response.staged', Token) then begin
                StagedExamples += 1;
                Assert.IsTrue(ExampleToken.SelectToken('$.response.status', Token), 'The staged example has status');
                Assert.AreEqual('Success', Token.AsValue().AsText(), 'status in the staged example');
            end else
                if ExampleToken.SelectToken('$.response.status', Token) then
                    Assert.AreEqual('Error', Token.AsValue().AsText(), 'Without staged only a refusal example has status');
        Assert.AreEqual(1, StagedExamples, 'One staged example');
    end;

    local procedure CreateDoc(var DocId: Guid; var DocNo: Code[20])
    var
        SalesHeader: Record "Sales Header";
    begin
        DeleteMarkedDocuments();
        CreateQuote(SalesHeader);
        DocId := SalesHeader.SystemId;
        DocNo := SalesHeader."No.";
    end;

    local procedure DeleteDoc()
    begin
        DeleteMarkedDocuments();
    end;

    local procedure PrintedOf(DocNo: Code[20]): Integer
    var
        SalesHeader: Record "Sales Header";
    begin
        SalesHeader.Get(SalesHeader."Document Type"::Quote, DocNo);
        exit(SalesHeader."No. Printed");
    end;

    local procedure RunRequest(var TempArgument: Record "Message Argument ori" temporary; RequestText: Text)
    begin
        DispatchJson(RequestText, TempArgument);
    end;

    procedure StartSeam()
    begin
        Clear(Seam);
        Seam.SetModes(EmptyRender, MaxStagedOverride);
        BindSubscription(Seam);
    end;

    local procedure StopSeam()
    begin
        RenderedBase64 := Seam.GetRenderedBase64();
        RenderCount := Seam.GetRenderCount();
        UnbindSubscription(Seam);
        EmptyRender := false;
        MaxStagedOverride := 0;
    end;

    procedure SetModes(EmptyOn: Boolean; MaxStaged: Integer)
    begin
        EmptyRender := EmptyOn;
        MaxStagedOverride := MaxStaged;
    end;

    procedure GetRenderedBase64(): Text
    begin
        exit(RenderedBase64);
    end;

    procedure GetRenderCount(): Integer
    begin
        exit(RenderCount);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Report Msg Handler ori", 'OnAfterDocumentPdfRendered', '', false, false)]
    local procedure OnPdfRendered(MessageTypeName: Text; var RenderedBlob: Codeunit "Temp Blob")
    var
        Base64Convert: Codeunit "Base64 Convert";
        RenderedIn: InStream;
        RenderedOut: OutStream;
    begin
        RenderCount += 1;
        if EmptyRender then begin
            Clear(RenderedBlob);
            RenderedBlob.CreateOutStream(RenderedOut);
            exit;
        end;
        RenderedBlob.CreateInStream(RenderedIn);
        RenderedBase64 := Base64Convert.ToBase64(RenderedIn);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Report Msg Handler ori", 'OnGetMaxStagedBytes', '', false, false)]
    local procedure OverrideMaxStaged(var Bytes: Integer)
    begin
        if MaxStagedOverride <> 0 then
            Bytes := MaxStagedOverride;
    end;

    local procedure StagedRows(): Integer
    var
        BlobStagingRef: RecordRef;
    begin
        // Blob Staging ori (10078382) is internal to Foundation: count its rows by Source through a RecordRef.
        BlobStagingRef.Open(10078382);
        BlobStagingRef.Field(6).SetRange('Sales.Quote.Pdf');
        exit(BlobStagingRef.Count());
    end;

    local procedure ResponseValue(var TempArgument: Record "Message Argument ori" temporary; PropertyName: Text): Text
    var
        Response: JsonObject;
        Token: JsonToken;
    begin
        Response := TempArgument.GetResponseJson();
        if not Response.Get(PropertyName, Token) then
            exit('');
        exit(Format(Token.AsValue().AsText()));
    end;

    local procedure AssertStagedAnswer(var TempArgument: Record "Message Argument ori" temporary; DocId: Guid)
    var
        Response: JsonObject;
        Token: JsonToken;
        IdText: Text;
    begin
        Response := TempArgument.GetResponseJson();
        Assert.IsTrue(Response.Get('staged', Token), 'staged is present: ' + TempArgument.GetResponseText());
        Assert.IsTrue(Token.AsValue().AsBoolean(), 'staged is true');
        IdText := ResponseValue(TempArgument, 'stagingId');
        Assert.AreEqual(36, StrLen(IdText), 'stagingId is a GUID without braces');
        Assert.AreEqual(LowerCase(IdText), IdText, 'stagingId is lowercase');
        Assert.AreEqual('application/pdf', ResponseValue(TempArgument, 'contentType'), 'contentType');
        Assert.AreEqual('SalesQuote-' + Format(DocId, 0, 4).ToLower() + '.pdf', ResponseValue(TempArgument, 'fileName'), 'fileName');
        Assert.IsTrue(Response.Get('byteSize', Token), 'byteSize');
        Assert.IsTrue(Token.AsValue().AsInteger() > 100, 'byteSize is the PDF size');
        Assert.IsFalse(Response.Contains('base64') or Response.Contains('contentBase64') or Response.Contains('content') or Response.Contains('size'), 'No inline content');
        Assert.AreNotEqual('application/pdf', TempArgument."Content Type", 'The staged answer is JSON, not the PDF');
    end;

    local procedure AssertInlinePdf(var TempArgument: Record "Message Argument ori" temporary)
    var
        InStr: InStream;
        Header: Text;
    begin
        Assert.IsTrue(TempArgument."Content Type".StartsWith('application/pdf'), 'Inline answers a PDF, got ' + TempArgument."Content Type");
        Assert.IsTrue(TempArgument."Content Type".Contains('name="SalesQuote-'), 'The stable filename stays in the content type');
        TempArgument.CalcFields("Response Content");
        Assert.IsTrue(TempArgument."Response Content".HasValue(), 'The PDF has content');
        TempArgument."Response Content".CreateInStream(InStr);
        InStr.ReadText(Header, 4);
        Assert.AreEqual('%PDF', Header, 'The answer is a PDF file');
    end;

    local procedure DeleteStaged(var TempArgument: Record "Message Argument ori" temporary)
    var
        BlobStaging: Codeunit "Blob Staging ori";
        TempBlob: Codeunit "Temp Blob";
        StagingId: Guid;
    begin
        if Evaluate(StagingId, ResponseValue(TempArgument, 'stagingId')) then
            BlobStaging.Take(StagingId, TempBlob);
    end;

    [Test]
    procedure M19_SalesQuotePdf_Refused()
    var
        SalesHeader: Record "Sales Header";
        Refusal: Codeunit "Orch Dispatch Helper ori";
    begin
        // Issue #529: a caller without the right is refused; the same caller with only that right gets past it.
        CreateQuote(SalesHeader);
        Refusal.ProtectValue(SalesHeader."Sell-to Customer No.");
        Refusal.AssertRefused("Message Type ori"::"Sales.Quote.Pdf", '{"quoteNo":"' + SalesHeader."No." + '"}', Database::"Sales Header", true, 'Orch T Sales ori', '{"quoteNo":"ORCH529-NONE"}', '"RecordNotFound"');
        SalesHeader.Delete(true);
    end;
}
