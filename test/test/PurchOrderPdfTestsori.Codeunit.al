namespace Origo.Bifrost.Orchestrator.Test;

using Microsoft.Foundation.Reporting;
using Microsoft.Purchases.Document;
using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.Text;
using System.Utilities;
using System.TestLibraries.Utilities;

/// <summary>
/// Purchase.Order.Pdf (#91): the order is found by No. or SystemId, printed with Report Selections usage
/// P.Order and answered as a PDF; unknown, missing, conflicting and non-order identifiers and a missing report
/// selection answer a Bifrost error code with a nextStep. Every test creates its own vendor and order.
/// </summary>
codeunit 96480 "Purch Order Pdf Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;
    EventSubscriberInstance = Manual;

    var
        Assert: Codeunit "Library Assert";
        LibraryPurchase: Codeunit "Library - Purchase";
        Dispatch: Codeunit "Orch Dispatch Helper ori";
        SeededReportSelectionSequence: Code[10];

    [Test]
    procedure OrderNoAnswersThePdfAndCountsThePrint()
    var
        PurchaseHeader: Record "Purchase Header";
        TempArgument: Record "Message Argument ori" temporary;
        PrintedBefore: Integer;
    begin
        SeedOrderReportSelection();
        // [SCENARIO #91 AC01] A purchase order No. answers the purchase order as a PDF and the print is counted
        LibraryPurchase.CreatePurchaseOrder(PurchaseHeader);
        PrintedBefore := PurchaseHeader."No. Printed";

        RunType(TempArgument, '{"orderNo":"' + PurchaseHeader."No." + '"}');

        AssertIsPdf(TempArgument);
        Assert.AreEqual('application/pdf; name="PurchaseOrder-' + Format(PurchaseHeader.SystemId, 0, 4).ToLower() + '.pdf"', TempArgument."Content Type", 'The caller receives the stable filename in the MIME metadata');
        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        Assert.AreEqual(PrintedBefore + 1, PurchaseHeader."No. Printed", 'The standard purchase order report counts the print');
        RemoveSeededReportSelection();
    end;

    [Test]
    procedure SubjectSystemIdAndMatchingNoAnswerThePdf()
    var
        PurchaseHeader: Record "Purchase Header";
        Dispatcher: Codeunit "Dispatcher ori";
        ResponseTempBlob: Codeunit "Temp Blob";
        RequestContent: BigText;
        InStr: InStream;
        Header: Text;
        ResponseContentType: Text[100];
        ResponseTime: Duration;
        MessageId: Guid;
        EmptyTaskId: Guid;
    begin
        SeedOrderReportSelection();
        // [SCENARIO #91 AC01] The SystemId as subject, together with documentNo of the same order, answers the PDF
        LibraryPurchase.CreatePurchaseOrder(PurchaseHeader);
        RequestContent.AddText('{"documentNo":"' + PurchaseHeader."No." + '"}');

        Dispatcher.EnqueueAndProcess("Message Type ori"::"Purchase.Order.Pdf", "Message Version ori"::"1.0", CopyStr(Format(PurchaseHeader.SystemId, 0, 4), 1, 250), '', 'text/json',
            RequestContent, EmptyTaskId, 1033, MessageId, ResponseTempBlob, ResponseContentType, ResponseTime);

        Assert.AreEqual('application/pdf; name="PurchaseOrder-' + Format(PurchaseHeader.SystemId, 0, 4).ToLower() + '.pdf"', ResponseContentType, 'The public dispatcher preserves the PDF filename');
        Assert.IsTrue(ResponseTempBlob.HasValue(), 'The PDF has content');
        ResponseTempBlob.CreateInStream(InStr);
        InStr.ReadText(Header, 4);
        Assert.AreEqual('%PDF', Header, 'The answer is a PDF file');
        RemoveSeededReportSelection();
    end;

    [Test]
    procedure UnknownOrderNamesTheDocumentInBothLanguages()
    var
        MissingId: Guid;
    begin
        // [SCENARIO #508] The refusal names the document in the language of the call, by number and by SystemId
        MissingId := CreateGuid();
        AssertNotFoundText('orderNo', 'NOSUCH508', 1033, 'Purchase order "NOSUCH508" was not found (from orderNo).');
        AssertNotFoundText('orderNo', 'NOSUCH508', 1039, 'Innkaupapöntun "NOSUCH508" fannst ekki (úr orderNo).');
        AssertNotFoundText('orderId', Format(MissingId, 0, 4), 1033, 'Purchase order "' + Format(MissingId, 0, 4) + '" was not found (from orderId).');
        AssertNotFoundText('orderId', Format(MissingId, 0, 4), 1039, 'Innkaupapöntun "' + Format(MissingId, 0, 4) + '" fannst ekki (úr orderId).');
    end;

    local procedure AssertNotFoundText(ParameterName: Text; Value: Text; LanguageId: Integer; ExpectedError: Text)
    var
        TempArgument: Record "Message Argument ori" temporary;
        RequestJson: JsonObject;
        ResponseJson: JsonObject;
        Token: JsonToken;
    begin
        TempArgument.ID := CreateGuid();
        TempArgument.Insert();
        RequestJson.Add(ParameterName, Value);
        TempArgument.SetRequestJson(RequestJson);
        TempArgument.Modify();
        Dispatch.ExecuteInLanguage("Message Type ori"::"Purchase.Order.Pdf", TempArgument, LanguageId);

        ResponseJson := TempArgument.GetResponseJson();
        ResponseJson.Get('error', Token);
        Assert.AreEqual(ExpectedError, Token.AsValue().AsText(), 'Error text');
        ResponseJson.Get('code', Token);
        Assert.AreEqual('RecordNotFound', Token.AsValue().AsText(), 'Error code');
        ResponseJson.Get('parameter', Token);
        Assert.AreEqual(ParameterName, Token.AsValue().AsText(), 'parameter');
        ResponseJson.Get('received', Token);
        Assert.AreEqual(Value, Token.AsValue().AsText(), 'received');
        ResponseJson.Get('nextStep', Token);
        Assert.IsTrue(Token.AsValue().AsText().Contains('Data.Records.Get'), 'nextStep is kept');
        Assert.IsTrue(ResponseJson.Contains('expected'), 'expected is kept');
    end;

    [Test]
    procedure UnknownOrderIsRecordNotFound()
    var
        TempArgument: Record "Message Argument ori" temporary;
    begin
        // [SCENARIO #91 AC02] A purchase order No. that does not exist is refused with RecordNotFound and a nextStep
        RunType(TempArgument, '{"orderNo":"NOSUCHPO91"}');

        AssertRefusal(TempArgument, 'RecordNotFound');
    end;

    [Test]
    procedure UnknownSystemIdIsRecordNotFound()
    var
        TempArgument: Record "Message Argument ori" temporary;
    begin
        // [SCENARIO #91 AC02] A SystemId that no purchase document has is refused with RecordNotFound
        RunType(TempArgument, '{"orderId":"' + Format(CreateGuid(), 0, 4) + '"}');

        AssertRefusal(TempArgument, 'RecordNotFound');
    end;

    [Test]
    procedure QuoteIsNotAnOrder()
    var
        PurchaseHeader: Record "Purchase Header";
        OrderWithSameNo: Record "Purchase Header";
        TempArgument: Record "Message Argument ori" temporary;
    begin
        // [SCENARIO #91 AC04 edge] A purchase quote, by No. or by SystemId, is not an order. Its No. is one no order has.
        PurchaseHeader.Init();
        PurchaseHeader."Document Type" := PurchaseHeader."Document Type"::Quote;
        PurchaseHeader."No." := 'NY91Q' + CopyStr(DelChr(Format(CreateGuid()), '=', '{}-'), 1, 12);
        PurchaseHeader.Insert(true);
        PurchaseHeader.Validate("Buy-from Vendor No.", LibraryPurchase.CreateVendorNo());
        PurchaseHeader.Modify(true);
        OrderWithSameNo.SetRange("Document Type", OrderWithSameNo."Document Type"::Order);
        OrderWithSameNo.SetRange("No.", PurchaseHeader."No.");
        Assert.RecordIsEmpty(OrderWithSameNo);

        RunType(TempArgument, '{"orderNo":"' + PurchaseHeader."No." + '"}');
        AssertRefusal(TempArgument, 'RecordNotFound');

        RunType(TempArgument, '{"orderId":"' + Format(PurchaseHeader.SystemId, 0, 4) + '"}');
        AssertRefusal(TempArgument, 'RecordNotFound');
    end;

    [Test]
    procedure NoIdentifierIsMissingParameter()
    var
        TempArgument: Record "Message Argument ori" temporary;
    begin
        // [SCENARIO #91 AC04 invalid input] No identifier at all is refused with MissingParameter
        RunType(TempArgument, '{}');

        AssertRefusal(TempArgument, 'MissingParameter');
    end;

    [Test]
    procedure TwoDifferentOrdersAreConflictingIdentifiers()
    var
        FirstOrder: Record "Purchase Header";
        SecondOrder: Record "Purchase Header";
        TempArgument: Record "Message Argument ori" temporary;
    begin
        // [SCENARIO #91 AC04 edge] Identifiers of two different purchase orders are refused with ConflictingIdentifiers
        LibraryPurchase.CreatePurchaseOrder(FirstOrder);
        LibraryPurchase.CreatePurchaseOrder(SecondOrder);

        RunType(TempArgument, '{"orderNo":"' + FirstOrder."No." + '","orderId":"' + Format(SecondOrder.SystemId, 0, 4) + '"}');

        AssertRefusal(TempArgument, 'ConflictingIdentifiers');
    end;

    [Test]
    procedure NoOrderReportIsPreconditionFailed()
    var
        PurchaseHeader: Record "Purchase Header";
        TempReportSelections: Record "Report Selections" temporary;
        TempCustomReportSelection: Record "Custom Report Selection" temporary;
        TempArgument: Record "Message Argument ori" temporary;
    begin
        // [SCENARIO #91 AC04 edge] Without a report for usage P.Order the call is refused with PreconditionFailed, not a BC error
        LibraryPurchase.CreatePurchaseOrder(PurchaseHeader);
        // The tenant's own rows are parked in temporary records and restored after the call
        BackupReportSelections(TempReportSelections, TempCustomReportSelection);

        RunType(TempArgument, '{"orderNo":"' + PurchaseHeader."No." + '"}');

        AssertRefusal(TempArgument, 'PreconditionFailed');
        RestoreReportSelections(TempReportSelections, TempCustomReportSelection);
    end;

    [Test]
    procedure TheTypeIsInboundAndReadsPurchaseHeader()
    var
        MessageTypeInterface: Interface "Msg Interface ori";
    begin
        // [SCENARIO #91 AC03/AC05] The type is a write (No. Printed) so Inbound, filtered on Purchase Header for its read permission, and its name has three parts
        MessageTypeInterface := "Message Type ori"::"Purchase.Order.Pdf";
        Assert.AreEqual("Msg Direction ori"::Inbound, MessageTypeInterface.GetMessageDirection(), 'Direction');
        Assert.AreEqual(Database::"Purchase Header", MessageTypeInterface.GetFilterTableNo(), 'Permission table');
        Assert.AreEqual(3, Format("Message Type ori"::"Purchase.Order.Pdf").Split('.').Count(), 'Three dot-separated parts');
    end;

    [Test]
    procedure EffectAndHelpNameTheInteractionLogEntry()
    var
        Contract: Interface "Msg Contract ori";
        Effect: JsonObject;
        Token: JsonToken;
        Overview: Text;
        Notes: Text;
    begin
        // [SCENARIO #171 AC01] Effect and translated help name the interaction log entry. AC02: this test does not print.
        Contract := "Message Type ori"::"Purchase.Order.Pdf";
        Assert.IsTrue(Contract.GetEffect(Effect), 'Effect is declared');
        Assert.IsTrue(Effect.Get('changes', Token), 'changes is present');
        Assert.IsTrue(Token.AsValue().AsText().Contains('interaction log entry'), 'Effect names the interaction log entry');
        Assert.IsTrue(Contract.GetOverview(Overview), 'Overview is declared');
        Assert.IsTrue(Overview.Contains('interaction log entry'), 'Overview names the interaction log entry');
        Assert.IsTrue(Contract.GetNotes(Notes), 'Notes are declared');
        Assert.IsTrue(Notes.Contains('interaction log entry'), 'Notes name the interaction log entry');
        Assert.IsTrue(ReadDescription(1033).Contains('interaction log entry'), 'en-US description names the interaction log entry');
        Assert.IsTrue(ReadSelection(1033).Contains('interaction log entry'), 'en-US selection names the interaction log entry');
        Assert.IsTrue(ReadDescription(1039).Contains('samskiptaskrá'), 'is-IS description names the interaction log');
        Assert.IsTrue(ReadSelection(1039).Contains('samskiptaskrá'), 'is-IS selection names the interaction log');
    end;

    [Test]
    procedure HelpStatesWhenAPurchaseOrderIsArchived()
    var
        Contract: Interface "Msg Contract ori";
        Effect: JsonObject;
        Changes: JsonToken;
        Overview: Text;
        Notes: Text;
        EnglishDescription: Text;
        IcelandicDescription: Text;
        EnglishSelection: Text;
        IcelandicSelection: Text;
    begin
        // [SCENARIO #176 AC01] Purchase.Order.Pdf states the archive side effect where it applies: not on this headless call.
        Contract := "Message Type ori"::"Purchase.Order.Pdf";
        EnglishDescription := ReadDescription(1033);
        IcelandicDescription := ReadDescription(1039);
        EnglishSelection := ReadSelection(1033);
        IcelandicSelection := ReadSelection(1039);

        // [THEN] happy path: the catalogue names Purchase Header Archive and says this call does not store one
        Assert.IsTrue(EnglishDescription.Contains('does not store a Purchase Header Archive version on this call'), 'en-US description says this call does not archive');
        Assert.IsTrue(IcelandicDescription.Contains('Purchase Header Archive'), 'is-IS description names the archive table');
        Assert.IsTrue(EnglishSelection.Contains('cannot be removed over MCP'), 'en-US selection says an archive version stays');
        Assert.IsTrue(IcelandicSelection.Contains('Purchase Header Archive'), 'is-IS selection names the archive table');
        Assert.IsTrue(IcelandicSelection.Contains('MCP'), 'is-IS selection names MCP');
        Assert.IsTrue(StrLen(EnglishDescription) <= 250, 'en-US description fits Text[250]');
        Assert.IsTrue(StrLen(IcelandicDescription) <= 250, 'is-IS description fits Text[250]');
        Assert.IsTrue(Contract.GetEffect(Effect), 'effect exists');
        Assert.IsTrue(Effect.Get('changes', Changes), 'effect changes exist');
        Assert.IsTrue(Changes.AsValue().AsText().Contains('Purchase Header Archive version cannot be removed over MCP'), 'effect says an archive version stays');
        Assert.IsTrue(Contract.GetOverview(Overview), 'overview exists');
        Assert.IsTrue(Overview.Contains('does not archive the order on this call'), 'overview says this call does not archive');
        Assert.IsTrue(Contract.GetNotes(Notes), 'notes exist');
        Assert.IsTrue(Notes.Contains('does not open the request page'), 'notes name the request page');

        // [THEN] invalid reading: setup alone does not make this call archive, and the notes do not say the archive is deleted
        Assert.IsFalse(Changes.AsValue().AsText().Contains('when Purchases & Payables Setup archives orders'), 'effect no longer says setup alone archives');
        Assert.IsFalse(Notes.Contains('deleted'), 'notes do not say the archive is deleted');

        // [THEN] edge: a replacement report may still archive
        Assert.IsTrue(Changes.AsValue().AsText().Contains('A replacement report may still archive'), 'effect allows a replacement report to archive');
    end;

    local procedure ReadDescription(LanguageId: Integer): Text
    var
        MessageTypeInterface: Interface "Msg Interface ori";
        PreviousLanguage: Integer;
        Description: Text;
    begin
        MessageTypeInterface := "Message Type ori"::"Purchase.Order.Pdf";
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        Description := MessageTypeInterface.GetDescription();
        GlobalLanguage(PreviousLanguage);
        exit(Description);
    end;

    local procedure ReadSelection(LanguageId: Integer): Text
    var
        Discovery: Interface "Msg Discovery ori";
        PreviousLanguage: Integer;
        Selection: Text;
    begin
        Discovery := "Message Type ori"::"Purchase.Order.Pdf";
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        Selection := Discovery.GetSelectionDescription();
        GlobalLanguage(PreviousLanguage);
        exit(Selection);
    end;

    local procedure SeedOrderReportSelection()
    var
        ReportSelections: Record "Report Selections";
    begin
        // The test owns the Report Selections row it needs: a tenant without one gets a row that is removed again
        SeededReportSelectionSequence := '';
        ReportSelections.SetRange(Usage, ReportSelections.Usage::"P.Order");
        if not ReportSelections.IsEmpty() then
            exit;
        ReportSelections.Init();
        ReportSelections.Usage := ReportSelections.Usage::"P.Order";
        ReportSelections.Sequence := '9';
        ReportSelections."Report ID" := Report::"Standard Purchase - Order";
        ReportSelections.Insert();
        SeededReportSelectionSequence := ReportSelections.Sequence;
    end;

    local procedure RemoveSeededReportSelection()
    var
        ReportSelections: Record "Report Selections";
    begin
        if SeededReportSelectionSequence = '' then
            exit;
        if ReportSelections.Get(ReportSelections.Usage::"P.Order", SeededReportSelectionSequence) then
            ReportSelections.Delete();
        SeededReportSelectionSequence := '';
    end;

    local procedure BackupReportSelections(var TempReportSelections: Record "Report Selections" temporary; var TempCustomReportSelection: Record "Custom Report Selection" temporary)
    var
        ReportSelections: Record "Report Selections";
        CustomReportSelection: Record "Custom Report Selection";
    begin
        ReportSelections.SetRange(Usage, ReportSelections.Usage::"P.Order");
        if ReportSelections.FindSet() then
            repeat
                TempReportSelections := ReportSelections;
                TempReportSelections.Insert();
            until ReportSelections.Next() = 0;
        ReportSelections.DeleteAll();
        CustomReportSelection.SetRange(Usage, CustomReportSelection.Usage::"P.Order");
        if CustomReportSelection.FindSet() then
            repeat
                TempCustomReportSelection := CustomReportSelection;
                TempCustomReportSelection.Insert();
            until CustomReportSelection.Next() = 0;
        CustomReportSelection.DeleteAll();
    end;

    local procedure RestoreReportSelections(var TempReportSelections: Record "Report Selections" temporary; var TempCustomReportSelection: Record "Custom Report Selection" temporary)
    var
        ReportSelections: Record "Report Selections";
        CustomReportSelection: Record "Custom Report Selection";
    begin
        if TempReportSelections.FindSet() then
            repeat
                ReportSelections := TempReportSelections;
                ReportSelections.Insert();
            until TempReportSelections.Next() = 0;
        if TempCustomReportSelection.FindSet() then
            repeat
                CustomReportSelection := TempCustomReportSelection;
                CustomReportSelection.Insert();
            until TempCustomReportSelection.Next() = 0;
    end;

    local procedure RunType(var TempArgument: Record "Message Argument ori" temporary; RequestText: Text)
    var
        RequestJson: JsonObject;
    begin
        TempArgument.Reset();
        TempArgument.DeleteAll();
        TempArgument.Init();
        TempArgument.ID := CreateGuid();
        TempArgument.Insert();
        RequestJson.ReadFrom(RequestText);
        TempArgument.SetRequestJson(RequestJson);
        TempArgument.Modify();
        Dispatch.Execute("Message Type ori"::"Purchase.Order.Pdf", TempArgument);
    end;

    local procedure AssertIsPdf(var TempArgument: Record "Message Argument ori" temporary)
    var
        InStr: InStream;
        Header: Text;
    begin
        if not TempArgument."Content Type".StartsWith('application/pdf; name="PurchaseOrder-') then
            Assert.Fail('Success answers a PDF, got ' + TempArgument."Content Type" + ': ' + TempArgument.GetResponseText());
        TempArgument.CalcFields("Response Content");
        Assert.IsTrue(TempArgument."Response Content".HasValue(), 'The PDF has content');
        TempArgument."Response Content".CreateInStream(InStr);
        InStr.ReadText(Header, 4);
        Assert.AreEqual('%PDF', Header, 'The answer is a PDF file');
    end;

    local procedure AssertRefusal(var TempArgument: Record "Message Argument ori" temporary; ExpectedCode: Text)
    var
        ResponseJson: JsonObject;
        Token: JsonToken;
    begin
        Assert.AreNotEqual('application/pdf', TempArgument."Content Type", 'A refusal is not a PDF');
        ResponseJson := TempArgument.GetResponseJson();
        Assert.IsTrue(ResponseJson.Get('code', Token), 'The refusal has a code: ' + TempArgument.GetResponseText());
        Assert.AreEqual(ExpectedCode, Token.AsValue().AsText(), 'Error code');
        Assert.IsTrue(ResponseJson.Get('nextStep', Token), 'The refusal has a nextStep');
        Assert.AreNotEqual('', Token.AsValue().AsText(), 'nextStep is not empty');
    end;

    var
        Seam: Codeunit "Purch Order Pdf Tests ori";
        RenderedBase64: Text;
        RenderCount: Integer;
        EmptyRender: Boolean;
        MaxStagedOverride: Integer;

    /// <summary>AC03: output staged answers staged, stagingId, contentType, fileName and byteSize and no inline content.</summary>
    [Test]
    procedure Scenario_AC03_PurchStaged()
    var
        TempArgument: Record "Message Argument ori" temporary;
        DocId: Guid;
        DocNo: Code[20];
    begin
        CreateDoc(DocId, DocNo);
        StartSeam();
        RunRequest(TempArgument, '{"orderNo":"' + DocNo + '","output":"staged"}');
        StopSeam();
        AssertStagedAnswer(TempArgument, DocId);
        DeleteStaged(TempArgument);
        DeleteDoc(DocNo);
    end;

    /// <summary>AC06: the staged bytes read back through Blob Staging equal the render; Source is the message type name.</summary>
    [Test]
    procedure Scenario_AC06_PurchReadback()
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
        RunRequest(TempArgument, '{"orderNo":"' + DocNo + '","output":"staged"}');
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
        Assert.AreEqual('Purchase.Order.Pdf', Format(BlobStagingRef.Field(6).Value), 'Source is the message type name');
        DeleteStaged(TempArgument);
        DeleteDoc(DocNo);
    end;

    /// <summary>AC09: output left out answers the PDF inline.</summary>
    [Test]
    procedure Scenario_AC09_PurchInline()
    var
        TempArgument: Record "Message Argument ori" temporary;
        DocId: Guid;
        DocNo: Code[20];
    begin
        CreateDoc(DocId, DocNo);
        RunRequest(TempArgument, '{"orderNo":"' + DocNo + '"}');
        AssertInlinePdf(TempArgument);
        TempArgument.Reset();
        TempArgument.DeleteAll();
        RunRequest(TempArgument, '{"orderNo":"' + DocNo + '","output":"INLINE"}');
        AssertInlinePdf(TempArgument);
        DeleteDoc(DocNo);
    end;

    /// <summary>AC12: an unsupported output is InvalidParameter on output and nothing is printed.</summary>
    [Test]
    procedure Scenario_AC12_PurchBadOutput()
    var
        TempArgument: Record "Message Argument ori" temporary;
        DocId: Guid;
        DocNo: Code[20];
        PrintedBefore: Integer;
    begin
        CreateDoc(DocId, DocNo);
        PrintedBefore := PrintedOf(DocNo);
        asserterror RunRequest(TempArgument, '{"orderNo":"' + DocNo + '","output":true}');
        Assert.ExpectedError('Unsupported output');
        ClearLastError();
        Assert.AreEqual(PrintedBefore, PrintedOf(DocNo), 'No. Printed is unchanged');
        TempArgument.Reset();
        TempArgument.DeleteAll();
        asserterror RunRequest(TempArgument, '{"orderNo":"' + DocNo + '","output":null}');
        Assert.ExpectedError('Unsupported output');
        ClearLastError();
        DeleteDoc(DocNo);
    end;

    /// <summary>AC18: staged and empty: the report produced no bytes, refusal, no staging row.</summary>
    [Test]
    procedure Scenario_AC18_PurchEmptyStaged()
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
        RunRequest(TempArgument, '{"orderNo":"' + DocNo + '","output":"staged"}');
        StopSeam();
        Assert.AreEqual('BusinessCentralError', ResponseValue(TempArgument, 'code'), 'Error code: ' + TempArgument.GetResponseText());
        Assert.IsFalse(TempArgument.GetResponseJson().Contains('stagingId'), 'No stagingId');
        Assert.AreEqual(RowsBefore, StagedRows(), 'No staging row');
        DeleteDoc(DocNo);
    end;

    /// <summary>Contract: the contract parts document output staged, the staged fields, the new errors, the example and @N.stagingId.</summary>
    [Test]
    procedure Scenario_AC21_PurchContractStaged()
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
        Contract := "Message Type ori"::"Purchase.Order.Pdf";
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
    procedure Scenario607_PurchHelpListsStatus()
    var
        Contract: Interface "Msg Contract ori";
        Response: JsonObject;
        Examples: JsonArray;
        Token: JsonToken;
        ExampleToken: JsonToken;
        StagedExamples: Integer;
    begin
        Contract := "Message Type ori"::"Purchase.Order.Pdf";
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

    /// <summary>AC16: staged without read permission on Purchase Header is PermissionDenied and no report is rendered.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC16_PurchDenied()
    var
        TempArgument: Record "Message Argument ori" temporary;
        LowerPermissions: Codeunit "Library - Lower Permissions";
        RecRef: RecordRef;
        DocId: Guid;
        DocNo: Code[20];
    begin
        CreateDoc(DocId, DocNo);
        // Seeded before the permissions are lowered; the lowered caller cannot read the header.
        Commit();
        StartSeam();
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetExactPermissionSet('LOGIN');
        LowerPermissions.AddPermissionSet('BIFROST Orchestr ori');
        LowerPermissions.AddPermissionSet('PDF Denied Probe ori');
        RecRef.Open(Database::"Purchase Header");
        Assert.IsFalse(RecRef.ReadPermission(), 'The lowered caller cannot read Purchase Header');
        RecRef.Close();
        RunRequest(TempArgument, '{"orderNo":"' + DocNo + '","output":"staged"}');
        LowerPermissions.StopLoggingNAVPermissions();
        StopSeam();
        Assert.AreEqual('PermissionDenied', ResponseValue(TempArgument, 'code'), 'Error code: ' + TempArgument.GetResponseText());
        Assert.AreEqual(0, RenderCount, 'No report is rendered for a denied caller');
        DeleteDoc(DocNo);
    end;

    local procedure CreateDoc(var DocId: Guid; var DocNo: Code[20])
    var
        PurchaseHeader: Record "Purchase Header";
    begin
        SeedOrderReportSelection();
        LibraryPurchase.CreatePurchaseOrder(PurchaseHeader);
        DocId := PurchaseHeader.SystemId;
        DocNo := PurchaseHeader."No.";
    end;

    local procedure DeleteDoc(DocNo: Code[20])
    var
        PurchaseHeader: Record "Purchase Header";
    begin
        if PurchaseHeader.Get(PurchaseHeader."Document Type"::Order, DocNo) then
            PurchaseHeader.Delete(true);
        RemoveSeededReportSelection();
    end;

    local procedure PrintedOf(DocNo: Code[20]): Integer
    var
        PurchaseHeader: Record "Purchase Header";
    begin
        PurchaseHeader.Get(PurchaseHeader."Document Type"::Order, DocNo);
        exit(PurchaseHeader."No. Printed");
    end;

    local procedure RunRequest(var TempArgument: Record "Message Argument ori" temporary; RequestText: Text)
    begin
        RunType(TempArgument, RequestText);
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
        BlobStagingRef.Field(6).SetRange('Purchase.Order.Pdf');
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
        Assert.AreEqual('PurchaseOrder-' + Format(DocId, 0, 4).ToLower() + '.pdf', ResponseValue(TempArgument, 'fileName'), 'fileName');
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
        Assert.IsTrue(TempArgument."Content Type".Contains('name="PurchaseOrder-'), 'The stable filename stays in the content type');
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
}
