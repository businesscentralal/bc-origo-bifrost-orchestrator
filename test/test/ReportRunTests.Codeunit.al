namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.Reflection;
using System.TestTools.TestRunner;

/// <summary>
/// Tests for Orchestrator.Report.Run. Kept out of "Report Msg Tests" deliberately:
/// ExecuteRun goes through Codeunit.Run, and BC restricts that once the surrounding
/// transaction has written, so these tests must not share a transaction with the
/// preset tests that insert records.
/// </summary>
codeunit 96417 "Report Run Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    /// <summary>#579: Report.Run parameter refusals answer a code, the parameter and a next step in 1033 and 1039, and the report does not run.</summary>
    [Test]
    procedure Scenario_579_RunRefusalsCarryCodeAndDoNotRun()
    var
        Marker: Record "Test Run Marker";
        Request: JsonObject;
        Parameters: JsonObject;
        Markers: Integer;
        SessionLanguage: Integer;
        Language: Integer;
        Languages: List of [Integer];
    begin
        Parameters.Add('Nope', 'x');
        Markers := Marker.Count();
        SessionLanguage := GlobalLanguage();
        Languages.Add(1033);
        Languages.Add(1039);
        foreach Language in Languages do begin
            GlobalLanguage(Language);
            Clear(Request);
            Request.Add('reportId', Report::"Test Process Report");
            Request.Add('parameters', Parameters);
            RefuseRun(Request, 'MissingParameter', 'requestPageXml', T('No request page template is registered for report 96450. Provide requestPageXml.', 'Ekkert sniðmát beiðnisíðu er skráð fyrir skýrslu 96450. Gefðu upp requestPageXml.'), 'data.requestPageXml');
            Request.Add('requestPageXml', '<ReportParameters name="Test Process Report" id="96450"><Options><Field name="SampleMarker">base</Field></Options><DataItems/></ReportParameters>');
            RefuseRun(Request, 'InvalidParameter', 'parameters.Nope', T('Unknown request page parameter Nope on report 96450.', 'Óþekkt færibreyta beiðnisíðu Nope í skýrslu 96450.'), T('option names', 'heiti valkosta'));
        end;
        GlobalLanguage(SessionLanguage);
        Assert.AreEqual(Markers, Marker.Count(), 'The report did not run');
    end;

    var
        Assert: Codeunit Assert;
        DispatchHelper: Codeunit "Orch Dispatch Helper ori";

    [Test]
    procedure RunExecutesProcessingOnlyReport()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Marker: Record "Test Run Marker";
        Handler: Codeunit "Report Msg Handler ori";
        ResponseJson: JsonObject;
        Token: JsonToken;
        CountBefore: Integer;
    begin
        // [SCENARIO] Report.Run executes a processing-only report and reports success
        CountBefore := Marker.Count();

        CreateArgument(TempArgument, StrSubstNo(ReportIdRequestTok, Report::"Test Process Report"));
        Handler.ExecuteRun(TempArgument);

        ResponseJson := TempArgument.GetResponseJson();
        ResponseJson.Get('status', Token);
        Assert.AreEqual('Success', Token.AsValue().AsText(), 'Status should be Success');
        Assert.AreEqual(CountBefore + 1, Marker.Count(), 'The report should have written one marker');
    end;

    [Test]
    procedure RunEchoesReportMetadata()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Report Msg Handler ori";
        ResponseJson: JsonObject;
        Token: JsonToken;
    begin
        // [SCENARIO] The response identifies which report ran
        CreateArgument(TempArgument, StrSubstNo(ReportIdRequestTok, Report::"Test Process Report"));
        Handler.ExecuteRun(TempArgument);

        ResponseJson := TempArgument.GetResponseJson();
        ResponseJson.Get('reportId', Token);
        Assert.AreEqual(Report::"Test Process Report", Token.AsValue().AsInteger(), 'reportId echo');
        ResponseJson.Get('usedPreset', Token);
        Assert.IsFalse(Token.AsValue().AsBoolean(), 'No preset was saved, so usedPreset should be false');
        Assert.IsTrue(ResponseJson.Contains('durationMs'), 'Response should report a duration');
    end;

    [Test]
    procedure RunReturnsErrorObjectWhenReportFails()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Report Msg Handler ori";
        ResponseJson: JsonObject;
        Token: JsonToken;
    begin
        // [SCENARIO] A failing report is caught and returned, not thrown - and the call stack is
        // withheld, because it names objects, procedures and line numbers of the base application
        // and of every extension on the stack

        // [GIVEN] Request Debug Mode is off, which is the default
        CreateArgument(TempArgument, StrSubstNo(ReportIdRequestTok, Report::"Test Failing Report"));

        // [WHEN] a report that fails is run
        Handler.ExecuteRun(TempArgument);

        // [THEN] the failure is reported as data, not thrown
        ResponseJson := TempArgument.GetResponseJson();
        ResponseJson.Get('status', Token);
        Assert.AreEqual('Error', Token.AsValue().AsText(), 'Status should be Error');
        ResponseJson.Get('error', Token);
        Assert.AreNotEqual('', Token.AsValue().AsText(), 'Error text should be captured');

        // [THEN] but the call stack is not handed to the caller
        Assert.IsFalse(ResponseJson.Contains('callstack'), 'The call stack must not be returned while Request Debug Mode is off');
    end;

    /// <summary>Run applies explicit XML options and reports that no saved preset was used.</summary>
    [Test]
    procedure RunUsesExplicitParameterOverlay()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Marker: Record "Test Run Marker";
        Handler: Codeunit "Report Msg Handler ori";
        Request: JsonObject;
        Parameters: JsonObject;
        Response: JsonObject;
        Value: JsonToken;
        FixtureValue: Text;
    begin
        FixtureValue := 'OVERLAY-' + Format(CreateGuid(), 0, 4);
        Parameters.Add('SampleMarker', FixtureValue);
        Request.Add('reportId', Report::"Test Process Report");
        Request.Add('parameters', Parameters);
        Request.Add('requestPageXml', '<ReportParameters name="Test Process Report" id="96450"><Options><Field name="SampleMarker">base</Field></Options><DataItems/></ReportParameters>');
        TempArgument.Init();
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
        Handler.ExecuteRun(TempArgument);
        Response := TempArgument.GetResponseJson();
        Response.Get('status', Value);
        Assert.AreEqual('Success', Value.AsValue().AsText(), 'Run succeeds');
        Response.Get('usedPreset', Value);
        Assert.IsFalse(Value.AsValue().AsBoolean(), 'Explicit overlay does not use saved settings');
        Marker.SetRange(Source, FixtureValue);
        Assert.AreEqual(1, Marker.Count(), 'Actual report observed explicit parameter');
        Marker.DeleteAll();
        Assert.AreEqual(0, Marker.Count(), 'Owned marker cleaned');
    end;

    // Debug on/off error-response regressions are in Report Boundary Tests ori.

    [Test]
    procedure RunRejectsReportThatProducesOutput()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Report Msg Handler ori";
    begin
        // [SCENARIO] Report.Run refuses a report with output - the inverse of SaveAs's guard
        CreateArgument(TempArgument, StrSubstNo(ReportIdRequestTok, FindAnyNonProcessingReport()));

        asserterror Handler.ExecuteRun(TempArgument);
        Assert.ExpectedError(SessionText('produces output', 'skilar úttaki'));
    end;

    [Test]
    procedure RunErrorsWhenReportIdMissing()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Report Msg Handler ori";
    begin
        // [SCENARIO] reportId is required
        CreateArgument(TempArgument, '{}');

        asserterror Handler.ExecuteRun(TempArgument);
        Assert.ExpectedError('reportId');
    end;

    [Test]
    procedure RunErrorsForNonExistentReport()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Report Msg Handler ori";
    begin
        // [SCENARIO] An unknown report ID is reported as not found
        CreateArgument(TempArgument, StrSubstNo(ReportIdRequestTok, 99999999));

        asserterror Handler.ExecuteRun(TempArgument);
        Assert.ExpectedError(SessionText('not found', 'finnst ekki'));
    end;

    local procedure RefuseRun(Request: JsonObject; Code: Text; Parameter: Text; ErrorText: Text; NextStep: Text)
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Report Msg Handler ori";
    begin
        TempArgument.Init();
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
        asserterror Handler.ExecuteRun(TempArgument);
        DispatchHelper.AssertRefusal(TempArgument, Code, Parameter, ErrorText, NextStep);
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

    local procedure T(English: Text; Icelandic: Text): Text
    begin
        if GlobalLanguage() = 1039 then
            exit(Icelandic);
        exit(English);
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

    var
        ReportIdRequestTok: Label '{"reportId": %1}', Locked = true;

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
