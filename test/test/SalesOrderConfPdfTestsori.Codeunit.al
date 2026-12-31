namespace Origo.Bifrost.Orchestrator.Test;

using Microsoft.Foundation.Reporting;
using Microsoft.Sales.Document;
using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.Utilities;
using System.Text;
using System.TestLibraries.Utilities;

/// <summary>
/// Sales.OrderConfirmation.Pdf (#93): the order is found by No. or SystemId, printed with Report Selections usage
/// S.Order and answered as a PDF; unknown, missing, conflicting and non-order identifiers and a missing report
/// selection answer a Bifrost error code with a nextStep. Every test creates its own customer and order.
/// </summary>
codeunit 96481 "Sales Order Conf Pdf Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;
    EventSubscriberInstance = Manual;

    var
        Assert: Codeunit "Library Assert";
        LibrarySales: Codeunit "Library - Sales";
        Dispatch: Codeunit "Orch Dispatch Helper ori";
        SeededReportSelectionSequence: Code[10];

    [Test]
    procedure OrderNoAnswersThePdfAndCountsThePrint()
    var
        SalesHeader: Record "Sales Header";
        TempArgument: Record "Message Argument ori" temporary;
        PrintedBefore: Integer;
    begin
        SeedOrderReportSelection();
        // [SCENARIO #93 AC01] An order No. answers the order confirmation as a PDF and the print is counted
        LibrarySales.CreateSalesOrder(SalesHeader);
        PrintedBefore := SalesHeader."No. Printed";

        RunType(TempArgument, '{"orderNo":"' + SalesHeader."No." + '"}');

        AssertIsPdf(TempArgument);
        SalesHeader.Get(SalesHeader."Document Type", SalesHeader."No.");
        Assert.AreEqual(PrintedBefore + 1, SalesHeader."No. Printed", 'The standard order confirmation counts the print');
        RemoveSeededReportSelection();
    end;

    [Test]
    procedure SystemIdAndMatchingNoAnswerThePdf()
    var
        SalesHeader: Record "Sales Header";
        TempArgument: Record "Message Argument ori" temporary;
    begin
        SeedOrderReportSelection();
        // [SCENARIO #93 AC01] orderId as SystemId, together with documentNo of the same order, answers the PDF
        LibrarySales.CreateSalesOrder(SalesHeader);

        RunType(TempArgument, '{"orderId":"' + Format(SalesHeader.SystemId, 0, 4) + '","documentNo":"' + SalesHeader."No." + '"}');

        AssertIsPdf(TempArgument);
        RemoveSeededReportSelection();
    end;

    [Test]
    procedure UnknownOrderNamesTheDocumentInBothLanguages()
    var
        MissingId: Guid;
    begin
        // [SCENARIO #508] The refusal names the document in the language of the call, by number and by SystemId
        MissingId := CreateGuid();
        AssertNotFoundText('orderNo', 'NOSUCH508', 1033, 'Sales order "NOSUCH508" was not found (from orderNo).');
        AssertNotFoundText('orderNo', 'NOSUCH508', 1039, 'Sölupöntun "NOSUCH508" fannst ekki (úr orderNo).');
        AssertNotFoundText('orderId', Format(MissingId, 0, 4), 1033, 'Sales order "' + Format(MissingId, 0, 4) + '" was not found (from orderId).');
        AssertNotFoundText('orderId', Format(MissingId, 0, 4), 1039, 'Sölupöntun "' + Format(MissingId, 0, 4) + '" fannst ekki (úr orderId).');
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
        Dispatch.ExecuteInLanguage("Message Type ori"::"Sales.OrderConfirmation.Pdf", TempArgument, LanguageId);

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
        // [SCENARIO #93 AC02] An order No. that does not exist is refused with RecordNotFound and a nextStep
        RunType(TempArgument, '{"orderNo":"NOSUCHORDER93"}');

        AssertRefusal(TempArgument, 'RecordNotFound');
    end;

    [Test]
    procedure QuoteNoIsNotAnOrder()
    var
        SalesHeader: Record "Sales Header";
        OrderWithSameNo: Record "Sales Header";
        TempArgument: Record "Message Argument ori" temporary;
    begin
        // [SCENARIO #93 AC02 edge] A sales quote, by No. or by SystemId, is not an order. Its No. is one no order has.
        SalesHeader.Init();
        SalesHeader."Document Type" := SalesHeader."Document Type"::Quote;
        SalesHeader."No." := 'GL93Q' + CopyStr(DelChr(Format(CreateGuid()), '=', '{}-'), 1, 12);
        SalesHeader.Insert(true);
        SalesHeader.Validate("Sell-to Customer No.", LibrarySales.CreateCustomerNo());
        SalesHeader.Modify(true);
        OrderWithSameNo.SetRange("Document Type", OrderWithSameNo."Document Type"::Order);
        OrderWithSameNo.SetRange("No.", SalesHeader."No.");
        Assert.RecordIsEmpty(OrderWithSameNo);

        RunType(TempArgument, '{"orderNo":"' + SalesHeader."No." + '"}');
        AssertRefusal(TempArgument, 'RecordNotFound');

        RunType(TempArgument, '{"orderId":"' + Format(SalesHeader.SystemId, 0, 4) + '"}');
        AssertRefusal(TempArgument, 'RecordNotFound');
    end;

    [Test]
    procedure NoIdentifierIsMissingParameter()
    var
        TempArgument: Record "Message Argument ori" temporary;
    begin
        // [SCENARIO #93 AC04 invalid input] No identifier at all is refused with MissingParameter
        RunType(TempArgument, '{}');

        AssertRefusal(TempArgument, 'MissingParameter');
    end;

    [Test]
    procedure TwoDifferentOrdersAreConflictingIdentifiers()
    var
        FirstOrder: Record "Sales Header";
        SecondOrder: Record "Sales Header";
        TempArgument: Record "Message Argument ori" temporary;
    begin
        // [SCENARIO #93 AC04 edge] Identifiers of two different orders are refused with ConflictingIdentifiers
        LibrarySales.CreateSalesOrder(FirstOrder);
        LibrarySales.CreateSalesOrder(SecondOrder);

        RunType(TempArgument, '{"orderNo":"' + FirstOrder."No." + '","orderId":"' + Format(SecondOrder.SystemId, 0, 4) + '"}');

        AssertRefusal(TempArgument, 'ConflictingIdentifiers');
    end;

    [Test]
    procedure NoOrderReportIsPreconditionFailed()
    var
        SalesHeader: Record "Sales Header";
        TempReportSelections: Record "Report Selections" temporary;
        TempCustomReportSelection: Record "Custom Report Selection" temporary;
        TempArgument: Record "Message Argument ori" temporary;
    begin
        // [SCENARIO #93 AC04 edge] Without a report for usage S.Order the call is refused with PreconditionFailed, not a BC error
        LibrarySales.CreateSalesOrder(SalesHeader);
        // The tenant's own rows are parked in temporary records and restored after the call
        BackupReportSelections(TempReportSelections, TempCustomReportSelection);

        RunType(TempArgument, '{"orderNo":"' + SalesHeader."No." + '"}');

        AssertRefusal(TempArgument, 'PreconditionFailed');
        RestoreReportSelections(TempReportSelections, TempCustomReportSelection);
    end;

    [Test]
    procedure TheTypeIsInboundAndReadsSalesHeader()
    var
        MessageTypeInterface: Interface "Msg Interface ori";
    begin
        // [SCENARIO #93 AC03/AC05] The type is a write (No. Printed) so Inbound, filtered on Sales Header like the invoice PDF, and its name has three parts
        MessageTypeInterface := "Message Type ori"::"Sales.OrderConfirmation.Pdf";
        Assert.AreEqual("Msg Direction ori"::Inbound, MessageTypeInterface.GetMessageDirection(), 'Direction');
        Assert.AreEqual(Database::"Sales Header", MessageTypeInterface.GetFilterTableNo(), 'Permission table');
        Assert.AreEqual(3, Format("Message Type ori"::"Sales.OrderConfirmation.Pdf").Split('.').Count(), 'Three dot-separated parts');
    end;

    [Test]
    procedure HelpStatesTheOrderArchiveSideEffect()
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
    begin
        // [SCENARIO #176 AC01] The order confirmation PDF help states the archive side effect where Archive Orders applies.
        // [GIVEN] Sales.OrderConfirmation.Pdf
        MessageTypeInterface := "Message Type ori"::"Sales.OrderConfirmation.Pdf";
        Discovery := "Message Type ori"::"Sales.OrderConfirmation.Pdf";
        Contract := "Message Type ori"::"Sales.OrderConfirmation.Pdf";
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        EnglishDescription := MessageTypeInterface.GetDescription();
        EnglishSelection := Discovery.GetSelectionDescription();
        GlobalLanguage(1039);
        IcelandicDescription := MessageTypeInterface.GetDescription();
        IcelandicSelection := Discovery.GetSelectionDescription();
        GlobalLanguage(PreviousLanguage);

        // [THEN] happy path: both catalogue languages and the English chapters name Sales Header Archive
        Assert.IsTrue(EnglishDescription.Contains('Sales Header Archive'), 'en-US description names the archive');
        Assert.IsTrue(EnglishDescription.Contains('Archive Orders'), 'en-US description names the setup');
        Assert.IsTrue(EnglishSelection.Contains('cannot be removed over MCP'), 'en-US selection says the archive stays');
        Assert.IsTrue(IcelandicDescription.Contains('Sales Header Archive'), 'is-IS description names the archive');
        Assert.IsTrue(IcelandicSelection.Contains('MCP'), 'is-IS selection names MCP');
        Assert.IsTrue(StrLen(EnglishDescription) <= 250, 'en-US description fits Text[250]');
        Assert.IsTrue(StrLen(IcelandicDescription) <= 250, 'is-IS description fits Text[250]');
        Assert.IsTrue(Contract.GetEffect(Effect), 'effect exists');
        Assert.IsTrue(Effect.Get('changes', Changes), 'effect changes exist');
        Assert.IsTrue(Changes.AsValue().AsText().Contains('Sales Header Archive version that cannot be removed over MCP'), 'effect names the archive');
        Assert.IsTrue(Contract.GetOverview(Overview), 'overview exists');
        Assert.IsTrue(Overview.Contains('Archive Orders'), 'overview names the setup');
        Assert.IsTrue(Contract.GetNotes(Notes), 'notes exist');
        Assert.IsTrue(Notes.Contains('cannot be removed over MCP'), 'notes say the archive stays');

        // [THEN] invalid reading: this is not the quote option, and the archive is not described as deleted
        Assert.IsFalse(EnglishDescription.Contains('Archive Quotes'), 'order help does not use Archive Quotes');
        Assert.IsFalse(Notes.Contains('deleted'), 'notes do not say the archive is deleted');

        // [THEN] edge: a replacement report may not archive
        Assert.IsTrue(Changes.AsValue().AsText().Contains('A replacement report in Report Selections may not archive'), 'effect allows a replacement report to skip archiving');
    end;

    local procedure SeedOrderReportSelection()
    var
        ReportSelections: Record "Report Selections";
    begin
        // The test owns the Report Selections row it needs: a tenant without one gets a row that is removed again
        SeededReportSelectionSequence := '';
        ReportSelections.SetRange(Usage, ReportSelections.Usage::"S.Order");
        if not ReportSelections.IsEmpty() then
            exit;
        ReportSelections.Init();
        ReportSelections.Usage := ReportSelections.Usage::"S.Order";
        ReportSelections.Sequence := '9';
        ReportSelections."Report ID" := Report::"Standard Sales - Order Conf.";
        ReportSelections.Insert();
        SeededReportSelectionSequence := ReportSelections.Sequence;
    end;

    local procedure RemoveSeededReportSelection()
    var
        ReportSelections: Record "Report Selections";
    begin
        if SeededReportSelectionSequence = '' then
            exit;
        if ReportSelections.Get(ReportSelections.Usage::"S.Order", SeededReportSelectionSequence) then
            ReportSelections.Delete();
        SeededReportSelectionSequence := '';
    end;

    local procedure BackupReportSelections(var TempReportSelections: Record "Report Selections" temporary; var TempCustomReportSelection: Record "Custom Report Selection" temporary)
    var
        ReportSelections: Record "Report Selections";
        CustomReportSelection: Record "Custom Report Selection";
    begin
        ReportSelections.SetRange(Usage, ReportSelections.Usage::"S.Order");
        if ReportSelections.FindSet() then
            repeat
                TempReportSelections := ReportSelections;
                TempReportSelections.Insert();
            until ReportSelections.Next() = 0;
        ReportSelections.DeleteAll();
        CustomReportSelection.SetRange(Usage, CustomReportSelection.Usage::"S.Order");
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
        Dispatch.Execute("Message Type ori"::"Sales.OrderConfirmation.Pdf", TempArgument);
    end;

    local procedure AssertIsPdf(var TempArgument: Record "Message Argument ori" temporary)
    var
        InStr: InStream;
        Header: Text;
    begin
        if TempArgument."Content Type" <> 'application/pdf' then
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
        Seam: Codeunit "Sales Order Conf Pdf Tests ori";
        Handler: Codeunit "Report Msg Handler ori";
        RenderedBase64: Text;
        RenderCount: Integer;
        EmptyRender: Boolean;
        MaxStagedOverride: Integer;

    /// <summary>AC01: output staged answers staged, stagingId, contentType, fileName and byteSize and no inline content.</summary>
    [Test]
    procedure Scenario_AC01_OrderConfStaged()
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

    /// <summary>AC04: the staged bytes read back through Blob Staging equal the render; Source is the message type name.</summary>
    [Test]
    procedure Scenario_AC04_OrderConfReadback()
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
        Assert.AreEqual('Sales.OrderConfirmation.Pdf', Format(BlobStagingRef.Field(6).Value), 'Source is the message type name');
        DeleteStaged(TempArgument);
        DeleteDoc(DocNo);
    end;

    /// <summary>AC07: output left out answers the PDF inline.</summary>
    [Test]
    procedure Scenario_AC07_OrderConfInline()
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

    /// <summary>AC10: an unsupported output is InvalidParameter on output and nothing is printed.</summary>
    [Test]
    procedure Scenario_AC10_OrderConfBadOutput()
    var
        TempArgument: Record "Message Argument ori" temporary;
        DocId: Guid;
        DocNo: Code[20];
        PrintedBefore: Integer;
    begin
        CreateDoc(DocId, DocNo);
        PrintedBefore := PrintedOf(DocNo);
        asserterror RunRequest(TempArgument, '{"orderNo":"' + DocNo + '","output":"zip"}');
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

    /// <summary>AC17: staged and empty: the report produced no bytes, refusal, no staging row.</summary>
    [Test]
    procedure Scenario_AC17_OrderConfEmptyStaged()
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
    procedure Scenario_AC21_OrderConfContractStaged()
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
        Contract := "Message Type ori"::"Sales.OrderConfirmation.Pdf";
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
    procedure Scenario607_OrderConfHelpListsStatus()
    var
        Contract: Interface "Msg Contract ori";
        Response: JsonObject;
        Examples: JsonArray;
        Token: JsonToken;
        ExampleToken: JsonToken;
        StagedExamples: Integer;
    begin
        Contract := "Message Type ori"::"Sales.OrderConfirmation.Pdf";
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

    /// <summary>AC15: staged without read permission on Sales Header is PermissionDenied and no report is rendered.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC15_OrderConfDenied()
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
        RecRef.Open(Database::"Sales Header");
        Assert.IsFalse(RecRef.ReadPermission(), 'The lowered caller cannot read Sales Header');
        RecRef.Close();
        RunRequest(TempArgument, '{"orderNo":"' + DocNo + '","output":"staged"}');
        LowerPermissions.StopLoggingNAVPermissions();
        StopSeam();
        Assert.AreEqual('PermissionDenied', ResponseValue(TempArgument, 'code'), 'Error code: ' + TempArgument.GetResponseText());
        Assert.AreEqual(0, RenderCount, 'No report is rendered for a denied caller');
        DeleteDoc(DocNo);
    end;

    /// <summary>AC14: a PDF above the (lowered) staging cap is PreconditionFailed with a next step that fits a document, and no staging row.</summary>
    [Test]
    procedure Scenario_AC14_OrderConfTooLarge()
    var
        TempArgument: Record "Message Argument ori" temporary;
        DocId: Guid;
        DocNo: Code[20];
        RowsBefore: Integer;
    begin
        CreateDoc(DocId, DocNo);
        RowsBefore := StagedRows();
        MaxStagedOverride := 10;
        StartSeam();
        asserterror RunRequest(TempArgument, '{"orderNo":"' + DocNo + '","output":"staged"}');
        StopSeam();
        Assert.ExpectedError('can be saved');
        ClearLastError();
        Assert.AreEqual(RowsBefore, StagedRows(), 'No staging row');
        DeleteDoc(DocNo);
    end;

    /// <summary>AC13: in is-IS the invalid-output refusal text equals the is-IS label.</summary>
    [Test]
    procedure Scenario_AC13_BadOutput1039()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Request: JsonObject;
        PriorLanguage: Integer;
    begin
        Request.ReadFrom('{"output":"zip"}');
        TempArgument.Init();
        TempArgument.Insert();
        PriorLanguage := GlobalLanguage();
        GlobalLanguage(1039);
        asserterror Handler.ParseOutputMode(TempArgument, Request);
        GlobalLanguage(PriorLanguage);
        Assert.ExpectedError('Óstutt úttak "zip". Notaðu inline eða staged.');
    end;

    /// <summary>AC20: a playbook step stages the PDF and a later step resolves @10.stagingId; the log holds the id, never the bytes.</summary>
    [Test]
    procedure Scenario_AC20_PlaybookStagingId()
    var
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        Lib: Codeunit "Playbook Test Library ori";
        InstanceId: Guid;
        DocId: Guid;
        DocNo: Code[20];
        Response: Text;
        StagingId: Text;
        PlaybookCode: Code[20];
    begin
        PlaybookCode := 'XPDF-STAGE-391';
        CreateDoc(DocId, DocNo);
        Lib.Cleanup(PlaybookCode);
        Lib.CreatePlaybook(PlaybookCode);
        Lib.AddStep(PlaybookCode, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Sales.OrderConfirmation.Pdf", '{"orderNo":"' + DocNo + '","output":"staged"}', 0, '', 0);
        Lib.SetResultLogPaths(PlaybookCode, 10, 'stagingId>stagingId');
        Lib.AddStatusSuccessCondition(PlaybookCode, 10);
        Lib.AddStep(PlaybookCode, 20, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.Report.SaveAs", '{"reportId":96455,"format":"XML","tableView":"WHERE(Number=CONST(1))","ref":"@10.stagingId"}', 0, '', 0);
        Lib.SetNextSteps(PlaybookCode, 10, 20, 0);
        Lib.SetNextSteps(PlaybookCode, 20, 0, 0);

        Lib.RunPlaybook(PlaybookCode, InstanceId);

        Instance.Get(InstanceId);
        StepLog.Get(InstanceId, 10, 0);
        Assert.AreEqual(Instance.Status::Completed, Instance.Status, 'The playbook completes: ' + StepLog.GetResponseReceived());
        StepLog.Get(InstanceId, 10, 0);
        Response := StepLog.GetResponseReceived();
        Assert.IsTrue(Response.Contains('stagingId'), 'The step log holds the staging id');
        Assert.IsFalse(Response.Contains('base64'), 'The step log never holds document bytes');
        StagingId := CopyStr(Response, StrPos(Response, 'stagingId') + 12, 36);
        StepLog.Get(InstanceId, 20, 0);
        Assert.IsTrue(StepLog.GetRequestSent().Contains(StagingId), 'Step 20 reads @10.stagingId resolved to the id');
        Lib.Cleanup(PlaybookCode);
        DeleteStagedById(StagingId);
        DeleteDoc(DocNo);
    end;

    local procedure DeleteStagedById(IdText: Text)
    var
        BlobStaging: Codeunit "Blob Staging ori";
        TempBlob: Codeunit "Temp Blob";
        StagingId: Guid;
    begin
        if Evaluate(StagingId, IdText) then
            BlobStaging.Take(StagingId, TempBlob);
    end;

    local procedure CreateDoc(var DocId: Guid; var DocNo: Code[20])
    var
        SalesHeader: Record "Sales Header";
    begin
        SeedOrderReportSelection();
        LibrarySales.CreateSalesOrder(SalesHeader);
        DocId := SalesHeader.SystemId;
        DocNo := SalesHeader."No.";
    end;

    local procedure DeleteDoc(DocNo: Code[20])
    var
        SalesHeader: Record "Sales Header";
    begin
        if SalesHeader.Get(SalesHeader."Document Type"::Order, DocNo) then
            SalesHeader.Delete(true);
        RemoveSeededReportSelection();
    end;

    local procedure PrintedOf(DocNo: Code[20]): Integer
    var
        SalesHeader: Record "Sales Header";
    begin
        SalesHeader.Get(SalesHeader."Document Type"::Order, DocNo);
        exit(SalesHeader."No. Printed");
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
        BlobStagingRef.Field(6).SetRange('Sales.OrderConfirmation.Pdf');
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
        Assert.AreEqual('SalesOrderConfirmation-' + Format(DocId, 0, 4).ToLower() + '.pdf', ResponseValue(TempArgument, 'fileName'), 'fileName');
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
        Assert.AreEqual('application/pdf', TempArgument."Content Type", 'Content type is unchanged');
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
