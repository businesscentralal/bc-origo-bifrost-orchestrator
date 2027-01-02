namespace Origo.Bifrost.Orchestrator.Test;

using Microsoft.Sales.Customer;
using Origo.Bifrost;
using Microsoft.Foundation.Reporting;
using Origo.Bifrost.Orchestrator;
using System.Reflection;

/// <summary>Tests report preset storage, report message handlers, and generic data-access restrictions.</summary>
codeunit 96416 "Report Msg Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit Assert;

    // --- Preset Table Tests ---

    /// <summary>Verifies that a saved report preset returns the XML stored for the current user.</summary>
    [Test]
    procedure PresetRoundTripsXml()
    var
        Preset: Record "Report Request Preset ori";
        SampleXml: Text;
    begin
        // [SCENARIO] Preset table stores and retrieves request page XML
        SampleXml := '<ReportParameters name="Test" id="1"><Options/><DataItems/></ReportParameters>';

        Preset.Init();
        Preset."Report ID" := 1;
        Preset."User Security ID" := UserSecurityId();
        Preset.Description := 'Test preset';
        Preset.SetRequestPageXml(SampleXml);
        Preset.Insert(true);

        Preset.Get(1, UserSecurityId());
        Assert.AreEqual(SampleXml, Preset.GetRequestPageXml(), 'XML round-trip mismatch');

        Preset.Delete();
    end;

    /// <summary>Verifies that a preset without stored XML returns empty text and reports no XML.</summary>
    [Test]
    procedure PresetReturnsEmptyWhenNoXml()
    var
        Preset: Record "Report Request Preset ori";
    begin
        // [SCENARIO] GetRequestPageXml returns empty when no blob stored
        Preset.Init();
        Preset."Report ID" := 99999;
        Preset."User Security ID" := UserSecurityId();
        Preset.Insert(true);

        Preset.Get(99999, UserSecurityId());
        Assert.AreEqual('', Preset.GetRequestPageXml(), 'Should be empty');
        Assert.IsFalse(Preset.HasRequestPageXml(), 'HasRequestPageXml should be false');

        Preset.Delete();
    end;

    /// <summary>Verifies that a preset reports XML availability after request-page XML is stored.</summary>
    [Test]
    procedure PresetHasRequestPageXmlReturnsTrueWhenPopulated()
    var
        Preset: Record "Report Request Preset ori";
    begin
        // [SCENARIO] HasRequestPageXml returns true after XML is stored
        Preset.Init();
        Preset."Report ID" := 99998;
        Preset."User Security ID" := UserSecurityId();
        Preset.SetRequestPageXml('<ReportParameters/>');
        Preset.Insert(true);

        Preset.Get(99998, UserSecurityId());
        Assert.IsTrue(Preset.HasRequestPageXml(), 'HasRequestPageXml should be true');

        Preset.Delete();
    end;

    // --- Report.List Tests ---

    /// <summary>Checks that Report.List returns reports and a positive count.</summary>
    [Test]
    procedure ListReturnsReportsWithCountField()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Report Msg Handler ori";
        ResponseJson: JsonObject;
        ReportsToken: JsonToken;
        CountToken: JsonToken;
    begin
        // [SCENARIO] Report.List returns reports array with count
        CreateArgument(TempArgument, '{}');

        Handler.ExecuteList(TempArgument);

        ResponseJson := TempArgument.GetResponseJson();
        Assert.IsTrue(ResponseJson.Get('reports', ReportsToken), 'Missing reports array');
        Assert.IsTrue(ResponseJson.Get('count', CountToken), 'Missing count');
        Assert.IsTrue(CountToken.AsValue().AsInteger() > 0, 'Should find at least one report');
    end;

    /// <summary>Checks that processingOnly=false excludes processing-only reports from the returned list.</summary>
    [Test]
    procedure ListFiltersByProcessingOnly()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Report Msg Handler ori";
        ResponseJson: JsonObject;
        ReportsToken: JsonToken;
        ReportArray: JsonArray;
        ReportToken: JsonToken;
        ReportObj: JsonObject;
        ProcessingOnlyToken: JsonToken;
        I: Integer;
    begin
        // [SCENARIO] Report.List with processingOnly=false excludes processing-only reports
        CreateArgument(TempArgument, '{"processingOnly": false}');

        Handler.ExecuteList(TempArgument);

        ResponseJson := TempArgument.GetResponseJson();
        ResponseJson.Get('reports', ReportsToken);
        ReportArray := ReportsToken.AsArray();

        for I := 0 to ReportArray.Count() - 1 do begin
            ReportArray.Get(I, ReportToken);
            ReportObj := ReportToken.AsObject();
            ReportObj.Get('processingOnly', ProcessingOnlyToken);
            Assert.IsFalse(ProcessingOnlyToken.AsValue().AsBoolean(),
                'Should not contain processing-only reports');
        end;
    end;

    /// <summary>Checks the expected metadata fields on the first report returned by Report.List.</summary>
    [Test]
    procedure ListReportContainsExpectedFields()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Report Msg Handler ori";
        ResponseJson: JsonObject;
        ReportsToken: JsonToken;
        FirstReport: JsonObject;
        ReportToken: JsonToken;
        DummyToken: JsonToken;
    begin
        // [SCENARIO] Each report in the list has all expected fields
        CreateArgument(TempArgument, '{}');

        Handler.ExecuteList(TempArgument);

        ResponseJson := TempArgument.GetResponseJson();
        ResponseJson.Get('reports', ReportsToken);
        ReportsToken.AsArray().Get(0, ReportToken);
        FirstReport := ReportToken.AsObject();

        Assert.IsTrue(FirstReport.Get('id', DummyToken), 'Missing id');
        Assert.IsTrue(FirstReport.Get('name', DummyToken), 'Missing name');
        Assert.IsTrue(FirstReport.Get('caption', DummyToken), 'Missing caption');
        Assert.IsTrue(FirstReport.Get('processingOnly', DummyToken), 'Missing processingOnly');
        Assert.IsTrue(FirstReport.Get('defaultLayout', DummyToken), 'Missing defaultLayout');
        Assert.IsTrue(FirstReport.Get('firstDataItemTableId', DummyToken), 'Missing firstDataItemTableId');
        Assert.IsTrue(FirstReport.Get('useRequestPage', DummyToken), 'Missing useRequestPage');
    end;

    // --- Report.Get Tests ---

    /// <summary>Checks that Report.Get returns the requested report ID.</summary>
    [Test]
    procedure GetReturnsReportMetadata()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Report Msg Handler ori";
        ResponseJson: JsonObject;
        IdToken: JsonToken;
        TestReportId: Integer;
    begin
        // [SCENARIO] Report.Get returns metadata for a known report
        TestReportId := FindAnyNonProcessingReport();

        CreateArgument(TempArgument, '{"reportId": ' + Format(TestReportId) + '}');

        Handler.ExecuteGet(TempArgument);

        ResponseJson := TempArgument.GetResponseJson();
        ResponseJson.Get('id', IdToken);
        Assert.AreEqual(TestReportId, IdToken.AsValue().AsInteger(), 'Report ID mismatch');
    end;

    /// <summary>Checks that Report.Get includes at least one layout for the selected report.</summary>
    [Test]
    procedure GetReturnsLayoutsArray()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Report Msg Handler ori";
        ResponseJson: JsonObject;
        LayoutsToken: JsonToken;
        TestReportId: Integer;
    begin
        // [SCENARIO] Report.Get includes layouts array
        TestReportId := FindAnyNonProcessingReport();

        CreateArgument(TempArgument, '{"reportId": ' + Format(TestReportId) + '}');

        Handler.ExecuteGet(TempArgument);

        ResponseJson := TempArgument.GetResponseJson();
        Assert.IsTrue(ResponseJson.Get('layouts', LayoutsToken), 'Missing layouts');
        Assert.IsTrue(LayoutsToken.AsArray().Count() > 0, 'Should have at least one layout');
    end;

    /// <summary>Checks that Report.Get returns the request-page XML saved for the current user.</summary>
    [Test]
    procedure GetReturnsPresetWhenExists()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Report Msg Handler ori";
        ResponseJson: JsonObject;
        PresetToken: JsonToken;
        PresetObj: JsonObject;
        XmlToken: JsonToken;
        TestReportId: Integer;
        TestXml: Text;
    begin
        // [SCENARIO] Report.Get returns preset with XML when user has a saved preset
        TestReportId := FindAnyNonProcessingReport();
        TestXml := '<ReportParameters name="Test" id="' + Format(TestReportId) + '"/>';

        InsertPreset(TestReportId, TestXml, 'Test');

        CreateArgument(TempArgument, '{"reportId": ' + Format(TestReportId) + '}');

        Handler.ExecuteGet(TempArgument);

        ResponseJson := TempArgument.GetResponseJson();
        Assert.IsTrue(ResponseJson.Get('preset', PresetToken), 'Missing preset');
        PresetObj := PresetToken.AsObject();
        PresetObj.Get('requestPageXml', XmlToken);
        Assert.AreEqual(TestXml, XmlToken.AsValue().AsText(), 'Preset XML mismatch');

        DeletePreset(TestReportId);
    end;

    /// <summary>Checks that Report.Get creates an empty current-user preset and reports no saved XML.</summary>
    [Test]
    procedure GetCreatesEmptyPresetWhenNoneExists()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Preset: Record "Report Request Preset ori";
        Handler: Codeunit "Report Msg Handler ori";
        ResponseJson: JsonObject;
        PresetToken: JsonToken;
        PresetObj: JsonObject;
        HasXmlToken: JsonToken;
        TestReportId: Integer;
    begin
        // [SCENARIO] Report.Get creates an empty preset when the user has none saved,
        // so the response always carries a preset and a capture page URL to point at.
        TestReportId := FindAnyNonProcessingReport();
        DeletePreset(TestReportId);

        CreateArgument(TempArgument, '{"reportId": ' + Format(TestReportId) + '}');

        Handler.ExecuteGet(TempArgument);

        ResponseJson := TempArgument.GetResponseJson();
        Assert.IsTrue(ResponseJson.Get('preset', PresetToken), 'Preset should be present');
        PresetObj := PresetToken.AsObject();
        PresetObj.Get('hasRequestPageXml', HasXmlToken);
        Assert.IsFalse(HasXmlToken.AsValue().AsBoolean(), 'New preset should have no XML');
        Assert.IsTrue(Preset.Get(TestReportId, UserSecurityId()), 'Preset record should have been created');

        DeletePreset(TestReportId);
    end;

    /// <summary>Checks the Report.Get error for a report ID that does not exist.</summary>
    [Test]
    procedure GetErrorsForInvalidReportId()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Report Msg Handler ori";
    begin
        // [SCENARIO] Report.Get errors when report does not exist
        CreateArgument(TempArgument, '{"reportId": 999999999}');

        asserterror Handler.ExecuteGet(TempArgument);
        Assert.ExpectedError(SessionText('Report 999999999 not found', 'Skýrsla 999999999 finnst ekki'));
    end;

    /// <summary>Checks that Report.Get reports a missing reportId.</summary>
    [Test]
    procedure GetErrorsWhenReportIdMissing()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Report Msg Handler ori";
    begin
        // [SCENARIO] Report.Get errors when reportId is missing from request
        CreateArgument(TempArgument, '{}');

        asserterror Handler.ExecuteGet(TempArgument);
        Assert.ExpectedError('reportId');
    end;

    // --- Report.SaveAs Tests ---

    /// <summary>Checks that Report.SaveAs produces response content when PDF output is requested.</summary>
    [Test]
    procedure SaveAsGeneratesPdfOutput()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Report Msg Handler ori";
        TestReportId: Integer;
    begin
        // [SCENARIO] Report.SaveAs produces non-empty PDF output
        TestReportId := FindAnyNonProcessingReport();

        CreateArgument(TempArgument, '{"reportId": ' + Format(TestReportId) + ', "format": "PDF"}');

        Handler.ExecuteSaveAs(TempArgument);

        TempArgument.CalcFields("Response Content");
        Assert.IsTrue(TempArgument."Response Content".HasValue(), 'Response should contain PDF data');
    end;

    /// <summary>Checks that Report.SaveAs produces response content when format is omitted.</summary>
    [Test]
    procedure SaveAsDefaultsToPdfWhenFormatOmitted()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Report Msg Handler ori";
        TestReportId: Integer;
    begin
        // [SCENARIO] Report.SaveAs defaults to PDF when format is not specified
        TestReportId := FindAnyNonProcessingReport();

        CreateArgument(TempArgument, '{"reportId": ' + Format(TestReportId) + '}');

        Handler.ExecuteSaveAs(TempArgument);

        TempArgument.CalcFields("Response Content");
        Assert.IsTrue(TempArgument."Response Content".HasValue(), 'Should produce output with default format');
    end;

    /// <summary>Checks that Report.SaveAs produces content with an empty saved preset and no requestPageXml input.</summary>
    [Test]
    procedure SaveAsUsesPresetWhenNoXmlProvided()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Report Msg Handler ori";
        TestReportId: Integer;
        PresetXml: Text;
    begin
        // [SCENARIO] SaveAs falls back to preset XML when requestPageXml not in request
        TestReportId := FindAnyNonProcessingReport();
        PresetXml := GetDefaultReportParametersXml();
        InsertPreset(TestReportId, PresetXml, 'SaveAs Test');

        CreateArgument(TempArgument, '{"reportId": ' + Format(TestReportId) + ', "format": "PDF"}');

        Handler.ExecuteSaveAs(TempArgument);

        TempArgument.CalcFields("Response Content");
        Assert.IsTrue(TempArgument."Response Content".HasValue(), 'Should produce output using preset');

        DeletePreset(TestReportId);
    end;

    /// <summary>Checks that Report.SaveAs rejects an unsupported output format.</summary>
    [Test]
    procedure SaveAsErrorsForInvalidFormat()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Report Msg Handler ori";
        TestReportId: Integer;
    begin
        // [SCENARIO] SaveAs errors on unsupported format
        TestReportId := FindAnyNonProcessingReport();

        CreateArgument(TempArgument, '{"reportId": ' + Format(TestReportId) + ', "format": "BANANA"}');

        asserterror Handler.ExecuteSaveAs(TempArgument);
        Assert.ExpectedError(SessionText('Unsupported format', 'Óstutt snið'));
    end;

    /// <summary>Checks that Report.SaveAs reports a missing reportId.</summary>
    [Test]
    procedure SaveAsErrorsForMissingReportId()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Report Msg Handler ori";
    begin
        // [SCENARIO] SaveAs errors when reportId is missing
        CreateArgument(TempArgument, '{}');

        asserterror Handler.ExecuteSaveAs(TempArgument);
        Assert.ExpectedError('reportId');
    end;

    /// <summary>Checks the Report.SaveAs error for a report ID that does not exist.</summary>
    [Test]
    procedure SaveAsErrorsForNonExistentReport()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Report Msg Handler ori";
    begin
        // [SCENARIO] SaveAs errors when report does not exist
        CreateArgument(TempArgument, '{"reportId": 999999999}');

        asserterror Handler.ExecuteSaveAs(TempArgument);
        Assert.ExpectedError(SessionText('Report 999999999 not found', 'Skýrsla 999999999 finnst ekki'));
    end;

    // --- Data Restriction Tests ---

    /// <summary>Checks that report presets are restricted from generic Data.Records reads.</summary>
    [Test]
    procedure PresetTableIsBlockedFromDataRecordsRead()
    var
        TempArgument: Record "Message Argument ori" temporary;
    begin
        // [SCENARIO] Bifrost Report Request Preset is restricted from generic Data.Records.Get
        Assert.IsTrue(
            TempArgument.IsTableReadRestrictedForDataRecords(Database::"Report Request Preset ori"),
            'Preset table should be read-restricted');
    end;

    /// <summary>Checks that report presets are restricted from generic non-forced Data.Records writes.</summary>
    [Test]
    procedure PresetTableIsBlockedFromDataRecordsWrite()
    var
        TempArgument: Record "Message Argument ori" temporary;
    begin
        // [SCENARIO] Bifrost Report Request Preset is restricted from generic Data.Records.Set
        Assert.IsTrue(
            TempArgument.IsTableWriteRestrictedForDataRecords(Database::"Report Request Preset ori", false),
            'Preset table should be write-restricted');
    end;

    // --- Report.List search (#277) ---

    /// <summary>Issue #277 AC02: search keeps only reports whose name or caption contains the text, ignoring case, and lists fewer than all.</summary>
    [Test]
    procedure Scenario_277_AC02_ListSearchFiltersNameOrCaption()
    var
        TempArgument: Record "Message Argument ori" temporary;
        TempAllArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Report Msg Handler ori";
        Reports: JsonArray;
        ReportToken: JsonToken;
        NameToken: JsonToken;
        CaptionToken: JsonToken;
        FilteredCount: Integer;
        AllCount: Integer;
    begin
        // [GIVEN] The full report list
        CreateArgument(TempAllArgument, '{}');
        Handler.ExecuteList(TempAllArgument);
        AllCount := ReadReports(TempAllArgument, Reports);

        // [WHEN] Report.List is called with search "cUsToMeR"
        CreateArgument(TempArgument, '{"search":"cUsToMeR"}');
        Handler.ExecuteList(TempArgument);
        FilteredCount := ReadReports(TempArgument, Reports);

        // [THEN] Some reports match, fewer than all, and each one names customer in its name or caption
        Assert.IsTrue(FilteredCount > 0, 'At least one report matches Customer');
        Assert.IsTrue(FilteredCount < AllCount, 'search filters the list');
        foreach ReportToken in Reports do begin
            ReportToken.AsObject().Get('name', NameToken);
            ReportToken.AsObject().Get('caption', CaptionToken);
            Assert.IsTrue(
                NameToken.AsValue().AsText().ToLower().Contains('customer') or CaptionToken.AsValue().AsText().ToLower().Contains('customer'),
                'Every returned report matches the search text');
        end;
    end;

    /// <summary>Issue #277 AC02 edge: search combines with processingOnly, and a text no report carries returns an empty list.</summary>
    [Test]
    procedure Scenario_277_AC02_ListSearchCombinesAndEmpty()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Report Msg Handler ori";
        Reports: JsonArray;
        ReportToken: JsonToken;
        ProcessingOnlyToken: JsonToken;
    begin
        // [WHEN] search is combined with processingOnly=false
        CreateArgument(TempArgument, '{"search":"Customer","processingOnly":false}');
        Handler.ExecuteList(TempArgument);
        ReadReports(TempArgument, Reports);
        // [THEN] Only output reports are returned
        foreach ReportToken in Reports do begin
            ReportToken.AsObject().Get('processingOnly', ProcessingOnlyToken);
            Assert.IsFalse(ProcessingOnlyToken.AsValue().AsBoolean(), 'processingOnly still applies next to search');
        end;

        // [WHEN] search names no report
        Clear(TempArgument);
        TempArgument.DeleteAll();
        CreateArgument(TempArgument, '{"search":"zz-no-report-277-zz"}');
        Handler.ExecuteList(TempArgument);
        // [THEN] The list and the count are empty
        Assert.AreEqual(0, ReadReports(TempArgument, Reports), 'No report matches the text');
    end;

    /// <summary>Issue #277 AC02 invalid input: an object as search is refused with InvalidParameterFormat instead of being ignored.</summary>
    [Test]
    procedure Scenario_277_AC02_ListSearchNotTextIsRefused()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Report Msg Handler ori";
    begin
        // [GIVEN] search is an object
        CreateArgument(TempArgument, '{"search":{"name":"Customer"}}');
        // [WHEN] Report.List runs
        asserterror Handler.ExecuteList(TempArgument);
        // [THEN] The call fails and names the parameter
        Assert.ExpectedError(SessionText('"search" must be text.', '"search" verður að vera texti.'));
    end;

    /// <summary>#507: a processingOnly that is no true or false is refused with a code and a translated text.</summary>
    [Test]
    procedure Scenario_507_ListProcessingOnlyNotBooleanIsRefused()
    var
        TempArgument: Record "Message Argument ori" temporary;
        DispatchHelper: Codeunit "Orch Dispatch Helper ori";
        Response: JsonObject;
        Body: Text;
        Bodies: List of [Text];
    begin
        Bodies.Add('{"processingOnly":"x"}');
        Bodies.Add('{"processingOnly":{}}');
        Bodies.Add('{"processingOnly":[true]}');
        Bodies.Add('{"processingOnly":1}');
        Bodies.Add('{"processingOnly":"true"}');
        foreach Body in Bodies do begin
            TempArgument.DeleteAll();
            CreateArgument(TempArgument, Body);
            Commit();
            DispatchHelper.ExecuteInSessionLanguage("Message Type ori"::"Orchestrator.Report.List", TempArgument);
            Response := TempArgument.GetResponseJson();
            Assert.AreEqual('InvalidParameterFormat', Response.GetText('code'), Body);
            Assert.AreEqual('processingOnly', Response.GetText('parameter'), Body);
            Assert.AreEqual(SessionText('true or false', 'true eða false'), Response.GetText('expected'), Body);
            Assert.AreEqual(SessionText('"processingOnly" must be true or false.', '"processingOnly" verður að vera true eða false.'), Response.GetText('error'), Body);
            Assert.AreNotEqual('', Response.GetText('nextStep'), Body);
        end;
    end;

    /// <summary>#507: null as processingOnly counts as left out.</summary>
    [Test]
    procedure Scenario_507_ListProcessingOnlyNullIsNoFilter()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Report Msg Handler ori";
        Reports: JsonArray;
        All: Integer;
    begin
        CreateArgument(TempArgument, '{}');
        Handler.ExecuteList(TempArgument);
        All := ReadReports(TempArgument, Reports);
        TempArgument.DeleteAll();
        CreateArgument(TempArgument, '{"processingOnly":null}');
        Handler.ExecuteList(TempArgument);
        Assert.AreEqual(All, ReadReports(TempArgument, Reports), 'null is no filter');
    end;

    local procedure ReadReports(var TempArgument: Record "Message Argument ori" temporary; var Reports: JsonArray): Integer
    var
        ResponseJson: JsonObject;
        Token: JsonToken;
    begin
        ResponseJson := TempArgument.GetResponseJson();
        Assert.IsTrue(ResponseJson.Get('reports', Token), 'Missing reports array');
        Reports := Token.AsArray();
        Assert.IsTrue(ResponseJson.Get('count', Token), 'Missing count');
        Assert.AreEqual(Reports.Count(), Token.AsValue().AsInteger(), 'count equals the number of returned reports');
        exit(Reports.Count());
    end;

    // --- Helpers ---

    local procedure BuildJson(JsonText: Text) Result: JsonObject
    begin
        Result.ReadFrom(JsonText);
    end;

    local procedure CreateArgument(var TempArgument: Record "Message Argument ori" temporary; RequestJsonText: Text)
    begin
        TempArgument.Init();
        TempArgument.Insert();
        TempArgument.SetRequestJson(BuildJson(RequestJsonText));
    end;

    local procedure FindAnyNonProcessingReport(): Integer
    var
        ReportMeta: Record "Report Metadata";
    begin
        ReportMeta.SetRange(ProcessingOnly, false);
        ReportMeta.SetLoadFields(ID);
        ReportMeta.FindFirst();
        exit(ReportMeta.ID);
    end;

    local procedure GetDefaultReportParametersXml(): Text
    begin
        exit('');
    end;

    local procedure InsertPreset(ReportId: Integer; XmlText: Text; Desc: Text)
    var
        Preset: Record "Report Request Preset ori";
    begin
        DeletePreset(ReportId);
        Preset.Init();
        Preset."Report ID" := ReportId;
        Preset."User Security ID" := UserSecurityId();
        Preset.Description := CopyStr(Desc, 1, MaxStrLen(Preset.Description));
        Preset.SetRequestPageXml(XmlText);
        Preset.Insert(true);
    end;

    local procedure DeletePreset(ReportId: Integer)
    var
        Preset: Record "Report Request Preset ori";
    begin
        if Preset.Get(ReportId, UserSecurityId()) then
            Preset.Delete();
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
    procedure M19_ReportGet_Refused()
    var
        Refusal: Codeunit "Orch Dispatch Helper ori";
    begin
        // Issue #529: a caller without the right is refused; the same caller with only that right gets past it.
        DeletePreset(Report::"Test Process Report");
        Refusal.ExpectSetNextStep('BIFROST Orchestr ori');
        Refusal.AssertRefused("Message Type ori"::"Orchestrator.Report.Get", '{"reportId":96450}', Database::"Report Request Preset ori", true, 'Orch T Preset ori', '{"reportId":96450}');
        DeletePreset(Report::"Test Process Report");
    end;

    [Test]
    procedure M19_ReportRun_Refused()
    var
        Marker: Record "Test Run Marker";
        Refusal: Codeunit "Orch Dispatch Helper ori";
    begin
        // Issue #529: a caller without the right is refused; the same caller with only that right gets past it.
        // Issue #552: the report decides its tables; the refusal of the run is answered with the code PermissionDenied.
        Marker.DeleteAll();
        Refusal.ExpectReportNextStep();
        Refusal.AssertRefused("Message Type ori"::"Orchestrator.Report.Run", '{"reportId":96450}', Database::"Test Run Marker", true, 'Orch T Marker ori', '{"reportId":96450}');
        Marker.DeleteAll();
    end;

    [Test]
    procedure M19_ReportSaveAs_Refused()
    var
        Refusal: Codeunit "Orch Dispatch Helper ori";
        Response: Text;
        Raised: Boolean;
    begin
        // Issue #529: a caller without the right is refused; the same caller with only that right gets past it.
        // Report 101 reads more tables than Customer: the control gets past Customer and stops at the report's next table.
        Refusal.ExpectReportNextStep();
        Refusal.AssertRefused("Message Type ori"::"Orchestrator.Report.SaveAs", '{"reportId":101,"format":"PDF"}', Database::Customer, true, 'Orch T Customer ori', '{"reportId":101,"format":"PDF"}', 'TableData ');
        // Issue #552: the control call is refused the report's next table, with the code.
        Response := Refusal.DispatchLowered("Message Type ori"::"Orchestrator.Report.SaveAs", '{"reportId":101,"format":"PDF"}', 'Orch T Customer ori', 1033, Raised);
        Assert.IsTrue(Response.Contains('PermissionDenied'), Response);
        Assert.IsTrue(Response.Contains('TableData '), Response);
        Assert.IsFalse(Response.Contains('TableData 18 '), Response);
    end;

    [Test]
    procedure Scenario_AC26_OtherRunError()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Refusal: Codeunit "Orch Dispatch Helper ori";
        Response: Text;
    begin
        // [SCENARIO #552] A run that fails for another reason is answered as before.
        CreateArgument(TempArgument, '{"reportId":96451}');
        Refusal.Execute("Message Type ori"::"Orchestrator.Report.Run", TempArgument);
        TempArgument.GetResponseJson().WriteTo(Response);
        Assert.IsTrue(Response.Contains('Deliberate failure from the test report.'), Response);
        Assert.IsFalse(Response.Contains('PermissionDenied'), Response);
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC27_OtherSaveError()
    begin
        // [SCENARIO #552] An indirect right counts inside the report: its own error reaches the caller.
        AssertOwnReportError(false);
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC28_RunKeepsReportId()
    var
        Marker: Record "Test Run Marker";
        Refusal: Codeunit "Orch Dispatch Helper ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Response: JsonObject;
        Text: Text;
        LanguageId: Integer;
        Raised: Boolean;
    begin
        // [SCENARIO #552] The refusal of Orchestrator.Report.Run keeps reportId.
        LowerPermissions.SetOutsideO365Scope();
        Marker.DeleteAll();
        for LanguageId := 1033 to 1039 do
            if LanguageId in [1033, 1039] then begin
                Text := Refusal.DispatchLowered("Message Type ori"::"Orchestrator.Report.Run", '{"reportId":96450}', '', LanguageId, Raised);
                Assert.IsTrue(Response.ReadFrom(Text), Text);
                Assert.AreEqual('PermissionDenied', Response.GetText('code'), Text);
                Assert.AreEqual(96450, Response.GetInteger('reportId'), Text);
            end;
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC34_SaveAsLayoutRefused()
    var
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Request: Text;
        Response: Text;
        LanguageId: Integer;
        Raised: Boolean;
    begin
        // [SCENARIO #552] A refused render with a chosen layout names Customer.
        LowerPermissions.SetOutsideO365Scope();
        Request := CustomerListRequest(true, false);
        for LanguageId := 1033 to 1039 do
            if LanguageId in [1033, 1039] then begin
                Response := SaveAsLowered(Request, LanguageId, Raised);
                AssertRefusedRender(Response, Raised);
                Assert.IsTrue(Response.Contains('TableData 18 '), Response);
            end;
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC35_SaveAsRefusedNotStaged()
    begin
        // [SCENARIO #552] A refused render without layoutName stages nothing.
        AssertRefusedNotStaged(false);
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC36_LayoutRefusedNotStaged()
    begin
        // [SCENARIO #552] A refused render with layoutName stages nothing.
        AssertRefusedNotStaged(true);
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC37_LayoutRefusedNoFile()
    var
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Request: Text;
        Response: Text;
        LanguageId: Integer;
        Raised: Boolean;
    begin
        // [SCENARIO #552] A refused inline render with layoutName answers JSON, not a file.
        LowerPermissions.SetOutsideO365Scope();
        Request := CustomerListRequest(true, false);
        for LanguageId := 1033 to 1039 do
            if LanguageId in [1033, 1039] then begin
                Response := SaveAsLowered(Request, LanguageId, Raised);
                // DispatchLowered returns the content type instead of the text for a file.
                AssertRefusedRender(Response, Raised);
            end;
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC38_LayoutRefusedRestores()
    var
        Selection: Codeunit "Design-time Report Selection";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Request: Text;
        Response: Text;
        PriorAppId: Guid;
        LanguageId: Integer;
        Raised: Boolean;
    begin
        // [SCENARIO #552] A refused render restores the layout selection of the session.
        LowerPermissions.SetOutsideO365Scope();
        Request := CustomerListRequest(true, false);
        PriorAppId := CreateGuid();
        for LanguageId := 1033 to 1039 do
            if LanguageId in [1033, 1039] then begin
                Selection.ClearLayoutSelection();
                Selection.SetSelectedLayout('OWN-PRIOR', PriorAppId);
                Response := SaveAsLowered(Request, LanguageId, Raised);
                LowerPermissions.SetOutsideO365Scope();
                AssertRefusedRender(Response, Raised);
                Assert.AreEqual('OWN-PRIOR', Selection.GetSelectedLayout(), 'Prior selection restored after refusal');
                Assert.AreEqual(PriorAppId, Selection.GetSelectedAppID(), 'Prior identity restored after refusal');
            end;
        Selection.ClearLayoutSelection();
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC39_OtherSaveErrorLayout()
    begin
        // [SCENARIO #552] As AC27, with the report's own layout chosen.
        AssertOwnReportError(true);
    end;

    // Report 96452 reads Test Run Marker (indirect through permission set 96429) and then raises its own error.
    local procedure AssertOwnReportError(WithLayout: Boolean)
    var
        Marker: Record "Test Run Marker";
        Layout: Record "Report Layout List";
        Refusal: Codeunit "Orch Dispatch Helper ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Request: JsonObject;
        RequestText: Text;
        Response: Text;
        LanguageId: Integer;
        Raised: Boolean;
    begin
        LowerPermissions.SetOutsideO365Scope();
        Marker.DeleteAll();
        Marker.Init();
        Marker.Source := 'ORCH552';
        Marker.Insert(true);
        Request.Add('reportId', Report::"Test Marker Report ori");
        if WithLayout then begin
            Layout.SetRange("Report ID", Report::"Test Marker Report ori");
            Layout.FindFirst();
            Request.Add('layoutName', Layout.Name);
            Request.Add('appId', Format(Layout."Application ID", 0, 4));
        end;
        Request.WriteTo(RequestText);

        LowerPermissions.SetExactPermissionSet('LOGIN');
        LowerPermissions.AddPermissionSet('Orch T MarkInd ori');
        // Execute rights only, so Assert runs when this test is the first one; the marker right stays indirect.
        LowerPermissions.AddPermissionSet('Orch Exec Only ori');
        Assert.IsFalse(Marker.ReadPermission(), 'The right must be indirect only');
        LowerPermissions.SetOutsideO365Scope();

        for LanguageId := 1033 to 1039 do
            if LanguageId in [1033, 1039] then begin
                Response := Refusal.DispatchLowered("Message Type ori"::"Orchestrator.Report.SaveAs", RequestText, 'Orch T MarkInd ori', LanguageId, Raised);
                Assert.IsTrue(Response.Contains('Deliberate marker report failure.'), Response);
                Assert.IsFalse(Response.Contains('PermissionDenied'), Response);
            end;

        LowerPermissions.SetOutsideO365Scope();
        Marker.DeleteAll();
    end;

    local procedure AssertRefusedNotStaged(WithLayout: Boolean)
    var
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Request: Text;
        Response: Text;
        Before: Integer;
        LanguageId: Integer;
        Raised: Boolean;
    begin
        LowerPermissions.SetOutsideO365Scope();
        Request := CustomerListRequest(WithLayout, true);
        for LanguageId := 1033 to 1039 do
            if LanguageId in [1033, 1039] then begin
                Before := StagedRows();
                Response := SaveAsLowered(Request, LanguageId, Raised);
                LowerPermissions.SetOutsideO365Scope();
                AssertRefusedRender(Response, Raised);
                Assert.IsFalse(Response.Contains('stagingId'), Response);
                Assert.AreEqual(Before, StagedRows(), 'Nothing is staged after a refusal');
            end;
    end;

    // Blob Staging ori (10078382) is internal to Foundation; field 6 is Source.
    local procedure StagedRows() Count: Integer
    var
        BlobStagingRef: RecordRef;
    begin
        BlobStagingRef.Open(10078382);
        BlobStagingRef.Field(6).SetRange('Orchestrator.Report.SaveAs');
        Count := BlobStagingRef.Count();
        BlobStagingRef.Close();
    end;

    local procedure SaveAsLowered(Request: Text; LanguageId: Integer; var Raised: Boolean): Text
    var
        Refusal: Codeunit "Orch Dispatch Helper ori";
        ExtraSet: Code[20];
    begin
        // With a chosen layout Business Central reads Company Information and Country/Region before the first data item.
        if Request.Contains('"layoutName"') then
            ExtraSet := 'Orch T MarkInd ori';
        exit(Refusal.DispatchLowered("Message Type ori"::"Orchestrator.Report.SaveAs", Request, ExtraSet, LanguageId, Raised));
    end;

    local procedure AssertRefusedRender(Response: Text; Raised: Boolean)
    var
        ResponseJson: JsonObject;
    begin
        Assert.IsFalse(Raised, Response);
        Assert.IsTrue(ResponseJson.ReadFrom(Response), Response);
        Assert.IsTrue(ResponseJson.Contains('code'), Response);
        Assert.AreEqual('PermissionDenied', ResponseJson.GetText('code'), Response);
    end;

    // Report 101 (Customer - List), with one of its layouts when asked for.
    local procedure CustomerListRequest(WithLayout: Boolean; Staged: Boolean) Result: Text
    var
        Layout: Record "Report Layout List";
        Request: JsonObject;
    begin
        Request.Add('reportId', 101);
        Request.Add('format', 'PDF');
        if WithLayout then begin
            Layout.SetRange("Report ID", 101);
            Layout.FindFirst();
            Request.Add('layoutName', Layout.Name);
            Request.Add('appId', Format(Layout."Application ID", 0, 4));
        end;
        if Staged then
            Request.Add('output', 'staged');
        Request.WriteTo(Result);
    end;
}
