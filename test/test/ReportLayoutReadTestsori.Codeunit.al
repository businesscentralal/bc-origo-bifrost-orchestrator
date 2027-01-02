namespace Origo.Bifrost.Orchestrator.Test;

using Microsoft.Foundation.Reporting;
using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.Environment.Configuration;
using System.Reflection;
using System.TestLibraries.Utilities;

/// <summary>Checks report layout listing and export using an installed sample report and self-created layout data.</summary>
codeunit 96409 "Report Layout Read Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        DispatchHelper: Codeunit "Orch Dispatch Helper ori";
        Assert: Codeunit "Library Assert";

    /// <summary>#579: Get and List refusals answer a code, the parameter and a next step in 1033 and 1039.</summary>
    [Test]
    procedure Scenario_579_GetAndListRefusalsCarryCodeAndNextStep()
    var
        Request: JsonObject;
        EmptyGuid: Guid;
        SessionLanguage: Integer;
        Language: Integer;
        Languages: List of [Integer];
    begin
        SessionLanguage := GlobalLanguage();
        Languages.Add(1033);
        Languages.Add(1039);
        foreach Language in Languages do begin
            GlobalLanguage(Language);
            Request := GetLayoutRequest('NOPE', EmptyGuid);
            Request.Remove('appId');
            RefuseGet(Request, 'RecordNotFound', 'name', StrSubstNo(T('Layout NOPE not found on report %1.', 'Útlit NOPE fannst ekki fyrir skýrslu %1.'), Report::"Layout Sample Report ori"), 'Orchestrator.ReportLayout.List');
            Request.Add('appId', 'zz');
            RefuseGet(Request, 'InvalidParameterFormat', 'appId', T('appId must be a valid GUID.', 'appId verður að vera gilt GUID.'), 'Orchestrator.ReportLayout.List');
            Request := GetLayoutRequest('NOPE', EmptyGuid);
            Request.Replace('reportId', 999999);
            RefuseGet(Request, 'RecordNotFound', 'reportId', T('Report 999999 not found.', 'Skýrsla 999999 fannst ekki.'), 'Orchestrator.Report.List');
            RefuseList(Request, 'RecordNotFound', 'reportId', T('Report 999999 not found.', 'Skýrsla 999999 fannst ekki.'), 'Orchestrator.Report.List');
        end;
        GlobalLanguage(SessionLanguage);
    end;

    /// <summary>List returns the sample report's installed layout, with export identity and default metadata.</summary>
    [Test]
    procedure ListIncludesExtensionLayout()
    var
        Response: JsonObject;
        Request: JsonObject;
        Value: JsonToken;
        Layout: JsonToken;
    begin
        Request.Add('reportId', Report::"Layout Sample Report ori");
        Response := Execute("Message Type ori"::"Orchestrator.ReportLayout.List", Request);
        Assert.IsTrue(Response.Get('layouts', Value), 'Layouts array');
        Assert.IsTrue(Value.AsArray().Count() > 0, 'Installed sample layout');
        Value.AsArray().Get(0, Layout);
        Assert.IsTrue(Layout.AsObject().Contains('appId'), 'Export identity');
        Assert.IsTrue(Layout.AsObject().Contains('isDefault'), 'Default metadata');
        Assert.IsTrue(Layout.AsObject().Contains('layoutStatus'), 'Layout status');
    end;

    /// <summary>List can exclude extension layouts without changing report metadata.</summary>
    [Test]
    procedure ListExcludesExtensionLayouts()
    var
        Response: JsonObject;
        Request: JsonObject;
        Value: JsonToken;
        Layout: JsonToken;
        UserDefined: JsonToken;
    begin
        Request.Add('reportId', Report::"Layout Sample Report ori");
        Request.Add('includeExtensionLayouts', false);
        Response := Execute("Message Type ori"::"Orchestrator.ReportLayout.List", Request);
        Response.Get('layouts', Value);
        foreach Layout in Value.AsArray() do begin
            Layout.AsObject().Get('userDefined', UserDefined);
            Assert.IsTrue(UserDefined.AsValue().AsBoolean(), 'Extension layouts excluded');
        end;
    end;

    /// <summary>Exports the extension's actual RDLC bytes through the registered message implementation.</summary>
    [Test]
    procedure GetExportsExtensionBytes()
    var
        Layout: Record "Report Layout List";
        Request: JsonObject;
        Response: JsonObject;
        Value: JsonToken;
    begin
        FindSampleLayout(Layout);
        Request := GetLayoutRequest(Layout.Name, Layout."Application ID");
        Response := Execute("Message Type ori"::"Orchestrator.ReportLayout.Get", Request);
        Assert.IsTrue(Response.Get('layoutBase64', Value), 'Base64 bytes');
        Assert.AreNotEqual('', Value.AsValue().AsText(), 'Nonempty sample layout bytes');
        Response.Get('format', Value);
        Assert.AreEqual('RDLC', Value.AsValue().AsText(), 'Sample format');
    end;

    /// <summary>Name-only export returns the same bytes and owner as an exact extension lookup.</summary>
    [Test]
    procedure Scenario_AC02_NameOnlyReturnsOwner()
    var
        Layout: Record "Report Layout List";
        Request: JsonObject;
        Response: JsonObject;
        Value: JsonToken;
        ExpectedBytes: Text;
    begin
        FindSampleLayout(Layout);
        Assert.IsFalse(IsNullGuid(Layout."Application ID"), 'Fixture has an extension owner');
        Request := GetLayoutRequest(Layout.Name, Layout."Application ID");
        Response := Execute("Message Type ori"::"Orchestrator.ReportLayout.Get", Request);
        ExpectedBytes := Response.GetText('layoutBase64');
        Request.Remove('appId');

        Response := Execute("Message Type ori"::"Orchestrator.ReportLayout.Get", Request);

        Assert.IsTrue(Response.Get('appId', Value), 'Resolved owner returned');
        Assert.AreEqual(Format(Layout."Application ID", 0, 4), Value.AsValue().AsText(), 'Resolved extension owner');
        Assert.AreNotEqual('', ExpectedBytes, 'Explicit export has bytes');
        Assert.AreEqual(ExpectedBytes, Response.GetText('layoutBase64'), 'Name-only export has the same bytes');
    end;

    /// <summary>Name-only export still selects a user-defined zero-GUID layout.</summary>
    [Test]
    procedure Scenario_AC03_NameOnlyKeepsZeroGuidLayout()
    var
        Layout: Record "Report Layout List";
        TenantLayout: Record "Tenant Report Layout";
        Request: JsonObject;
        Response: JsonObject;
        FixtureName: Text[250];
        Exported: Text;
        EmptyGuid: Guid;
    begin
        FindSampleLayout(Layout);
        Response := Execute("Message Type ori"::"Orchestrator.ReportLayout.Get", GetLayoutRequest(Layout.Name, Layout."Application ID"));
        Exported := Response.GetText('layoutBase64');
        FixtureName := CopyStr('XLAYOUT-' + Format(CreateGuid(), 0, 4), 1, MaxStrLen(FixtureName));
        Request := GetLayoutRequest(FixtureName, EmptyGuid);
        Request.Remove('appId');
        Request.Add('layoutFormat', 'RDLC');
        Request.Add('layoutBase64', Exported);
        Execute("Message Type ori"::"Orchestrator.ReportLayout.Set", Request);
        Request.Remove('layoutFormat');
        Request.Remove('layoutBase64');

        Response := Execute("Message Type ori"::"Orchestrator.ReportLayout.Get", Request);

        Assert.AreEqual(Format(EmptyGuid, 0, 4), Response.GetText('appId'), 'Resolved zero-GUID owner');
        Assert.AreEqual(Exported, Response.GetText('layoutBase64'), 'User layout bytes unchanged');
        TenantLayout.Get(Report::"Layout Sample Report ori", FixtureName, EmptyGuid);
        TenantLayout.Delete(true);
    end;

    /// <summary>Explicit wrong and zero GUIDs do not fall back to the only extension owner.</summary>
    [Test]
    procedure Scenario_AC04_ExplicitIdDoesNotFallBack()
    var
        Layout: Record "Report Layout List";
        EmptyGuid: Guid;
    begin
        FindSampleLayout(Layout);

        asserterror Execute("Message Type ori"::"Orchestrator.ReportLayout.Get", GetLayoutRequest(Layout.Name, CreateGuid()));
        Assert.ExpectedError('not found');

        asserterror Execute("Message Type ori"::"Orchestrator.ReportLayout.Get", GetLayoutRequest(Layout.Name, EmptyGuid));
        Assert.ExpectedError('not found');
    end;

    /// <summary>Invalid appId text is rejected instead of treated as omission.</summary>
    [Test]
    procedure Scenario_AC05_RejectsInvalidAppId()
    var
        Layout: Record "Report Layout List";
        Request: JsonObject;
    begin
        FindSampleLayout(Layout);
        Request := GetLayoutRequest(Layout.Name, Layout."Application ID");
        Request.Replace('appId', 'not-a-guid');

        asserterror Execute("Message Type ori"::"Orchestrator.ReportLayout.Get", Request);
        Assert.ExpectedError('appId must be a valid GUID');
    end;

    /// <summary>Several owners cannot be resolved by name alone unless one is the legacy zero owner.</summary>
    [Test]
    procedure Scenario_AC06_RejectsAmbiguousOwners()
    var
        TempLayout: Record "Report Layout List" temporary;
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Report Layout Read Handler ori";
        EmptyGuid: Guid;
    begin
        InsertLayoutIdentity(TempLayout, CreateGuid());
        InsertLayoutIdentity(TempLayout, CreateGuid());

        asserterror Handler.ResolveLayout(TempArgument, TempLayout, Report::"Layout Sample Report ori", 'Shared.rdlc', false, EmptyGuid);
        Assert.ExpectedError('Pass appId from Orchestrator.ReportLayout.List.');
        DispatchHelper.AssertRefusal(TempArgument, 'InvalidParameter', 'name', GetLastErrorText(), 'appId');

        InsertLayoutIdentity(TempLayout, EmptyGuid);
        Handler.ResolveLayout(TempArgument, TempLayout, Report::"Layout Sample Report ori", 'Shared.rdlc', false, EmptyGuid);
        Assert.IsTrue(IsNullGuid(TempLayout."Application ID"), 'Zero GUID takes precedence even when extension owners also match');
    end;

    /// <summary>Creates a user layout through the existing Set path, lists and exports it exactly, then deletes it.</summary>
    [Test]
    procedure OwnUserLayoutRoundTripsBytes()
    var
        Layout: Record "Report Layout List";
        TenantLayout: Record "Tenant Report Layout";
        Request: JsonObject;
        Response: JsonObject;
        Value: JsonToken;
        Item: JsonToken;
        NameValue: JsonToken;
        Exported: Text;
        FixtureName: Text[250];
        EmptyGuid: Guid;
        Found: Boolean;
    begin
        FindSampleLayout(Layout);
        Response := Execute("Message Type ori"::"Orchestrator.ReportLayout.Get", GetLayoutRequest(Layout.Name, Layout."Application ID"));
        Response.Get('layoutBase64', Value);
        Exported := Value.AsValue().AsText();
        FixtureName := CopyStr('XLAYOUT-' + Format(CreateGuid(), 0, 4), 1, MaxStrLen(FixtureName));
        Request := GetLayoutRequest(FixtureName, EmptyGuid);
        // Set declares no appId: the dispatcher refuses undeclared keys, and a user layout has no owning app.
        Request.Remove('appId');
        Request.Add('layoutFormat', 'RDLC');
        Request.Add('layoutBase64', Exported);
        Execute("Message Type ori"::"Orchestrator.ReportLayout.Set", Request);
        Response := Execute("Message Type ori"::"Orchestrator.ReportLayout.Get", GetLayoutRequest(FixtureName, EmptyGuid));
        Response.Get('layoutBase64', Value);
        Assert.AreEqual(Exported, Value.AsValue().AsText(), 'User layout bytes unchanged');
        Clear(Request);
        Request.Add('reportId', Report::"Layout Sample Report ori");
        Request.Add('includeExtensionLayouts', false);
        Response := Execute("Message Type ori"::"Orchestrator.ReportLayout.List", Request);
        Response.Get('layouts', Value);
        foreach Item in Value.AsArray() do begin
            Item.AsObject().Get('name', NameValue);
            if NameValue.AsValue().AsText() = FixtureName then
                Found := true;
        end;
        Assert.IsTrue(Found, 'Own user layout listed');
        TenantLayout.Get(Report::"Layout Sample Report ori", FixtureName, EmptyGuid);
        TenantLayout.Delete(true);
        Assert.IsFalse(TenantLayout.Get(Report::"Layout Sample Report ori", FixtureName, EmptyGuid), 'Owned fixture deleted');
    end;

    /// <summary>A second Set with the same name replaces the user layout instead of failing (#5 acceptance 3).</summary>
    [Test]
    procedure SetTwiceReplacesUserLayout()
    var
        Layout: Record "Report Layout List";
        TenantLayout: Record "Tenant Report Layout";
        Request: JsonObject;
        Response: JsonObject;
        Value: JsonToken;
        Exported: Text;
        FixtureName: Text[250];
        EmptyGuid: Guid;
    begin
        // [GIVEN] A user layout created from the sample report's extension layout
        FindSampleLayout(Layout);
        Response := Execute("Message Type ori"::"Orchestrator.ReportLayout.Get", GetLayoutRequest(Layout.Name, Layout."Application ID"));
        Response.Get('layoutBase64', Value);
        Exported := Value.AsValue().AsText();
        FixtureName := CopyStr('XREPLACE-' + Format(CreateGuid(), 0, 4), 1, MaxStrLen(FixtureName));
        Request := GetLayoutRequest(FixtureName, EmptyGuid);
        // Set declares no appId: the dispatcher refuses undeclared keys, and a user layout has no owning app.
        Request.Remove('appId');
        Request.Add('layoutFormat', 'RDLC');
        Request.Add('layoutBase64', Exported);
        Response := Execute("Message Type ori"::"Orchestrator.ReportLayout.Set", Request);
        Response.Get('action', Value);
        Assert.AreEqual('Created', Value.AsValue().AsText(), 'First Set creates');
        // [WHEN] The same request is sent again
        Response := Execute("Message Type ori"::"Orchestrator.ReportLayout.Set", Request);
        // [THEN] It answers Replaced, keeps one row and the bytes are unchanged
        Response.Get('action', Value);
        Assert.AreEqual('Replaced', Value.AsValue().AsText(), 'Second Set replaces');
        TenantLayout.SetRange("Report ID", Report::"Layout Sample Report ori");
        TenantLayout.SetRange(Name, FixtureName);
        Assert.AreEqual(1, TenantLayout.Count(), 'One user layout row');
        Response := Execute("Message Type ori"::"Orchestrator.ReportLayout.Get", GetLayoutRequest(FixtureName, EmptyGuid));
        Response.Get('layoutBase64', Value);
        Assert.AreEqual(Exported, Value.AsValue().AsText(), 'Replaced bytes unchanged');
        TenantLayout.Get(Report::"Layout Sample Report ori", FixtureName, EmptyGuid);
        TenantLayout.Delete(true);
    end;

    /// <summary>Rejects an unknown report before looking for layouts.</summary>
    [Test]
    procedure ListRejectsUnknownReport()
    var
        Request: JsonObject;
    begin
        Request.Add('reportId', 999999999);
        asserterror Execute("Message Type ori"::"Orchestrator.ReportLayout.List", Request);
        Assert.ExpectedError('999999999');
    end;

    /// <summary>#503: a missing, null or empty reportId is MissingParameter, anything that is no whole number InvalidParameterFormat.</summary>
    [Test]
    procedure Scenario_503_ReportIdIsRefusedWithCodeAndNextStep()
    var
        SessionLanguage: Integer;
    begin
        SessionLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        AssertReportIdRefusals('Send the number', 'must');
        GlobalLanguage(1039);
        AssertReportIdRefusals('Sendu númer', 'verður');
        GlobalLanguage(SessionLanguage);
    end;

    /// <summary>#503: a number sent as text is still accepted.</summary>
    [Test]
    procedure Scenario_503_ReportIdAsTextIsAccepted()
    var
        Request: JsonObject;
    begin
        Request.Add('reportId', Format(Report::"Layout Sample Report ori", 0, 9));
        Assert.AreEqual('Success', Execute("Message Type ori"::"Orchestrator.ReportLayout.List", Request).GetText('status'), 'status');
    end;

    local procedure AssertReportIdRefusals(NextStepPart: Text; ErrorPart: Text)
    var
        MessageType: Enum "Message Type ori";
        MessageTypes: List of [Integer];
        Ordinal: Integer;
        Body: Text;
        MissingBodies: List of [Text];
        FormatBodies: List of [Text];
    begin
        MessageTypes.Add("Message Type ori"::"Orchestrator.ReportLayout.Get".AsInteger());
        MessageTypes.Add("Message Type ori"::"Orchestrator.ReportLayout.List".AsInteger());
        MessageTypes.Add("Message Type ori"::"Orchestrator.ReportLayout.Set".AsInteger());
        MissingBodies.Add('{}');
        MissingBodies.Add('{"reportId":null}');
        MissingBodies.Add('{"reportId":""}');
        FormatBodies.Add('{"reportId":"abc"}');
        FormatBodies.Add('{"reportId":{}}');
        FormatBodies.Add('{"reportId":[1]}');
        FormatBodies.Add('{"reportId":true}');
        FormatBodies.Add('{"reportId":1306.5}');
        foreach Ordinal in MessageTypes do begin
            MessageType := Enum::"Message Type ori".FromInteger(Ordinal);
            foreach Body in MissingBodies do
                Assert.IsTrue(AssertReportIdRefusal(MessageType, Body, 'MissingParameter', NextStepPart).Contains(ErrorPart), Body);
            foreach Body in FormatBodies do
                Assert.IsTrue(AssertReportIdRefusal(MessageType, Body, 'InvalidParameterFormat', NextStepPart).Contains(ErrorPart), Body);
        end;
    end;

    local procedure AssertReportIdRefusal(MessageType: Enum "Message Type ori"; Body: Text; ExpectedCode: Text; NextStepPart: Text): Text
    var
        TempArgument: Record "Message Argument ori" temporary;
        Request: JsonObject;
        Response: JsonObject;
    begin
        Request.ReadFrom(Body);
        Commit();
        TempArgument.DeleteAll();
        TempArgument.Init();
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
        DispatchHelper.ExecuteInSessionLanguage(MessageType, TempArgument);
        Response := TempArgument.GetResponseJson();
        Assert.AreEqual('Error', Response.GetText('status'), Body);
        Assert.AreEqual(ExpectedCode, Response.GetText('code'), Body);
        Assert.AreEqual('reportId', Response.GetText('parameter'), Body);
        Assert.IsTrue(Response.GetText('nextStep').Contains(NextStepPart), Response.GetText('nextStep'));
        exit(Response.GetText('error'));
    end;

    /// <summary>Rejects a missing layout without falling back to the default.</summary>
    [Test]
    procedure GetRejectsUnknownLayout()
    var
        EmptyGuid: Guid;
    begin
        asserterror Execute("Message Type ori"::"Orchestrator.ReportLayout.Get", GetLayoutRequest('XNONEXISTENT', EmptyGuid));
        Assert.ExpectedError('XNONEXISTENT');
    end;

    /// <summary>The selected layout is visible during execution and the prior session and saved preset survive.</summary>
    [Test]
    procedure SaveAsOverrideRestoresSessionAndPreset()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Preset: Record "Report Request Preset ori";
        Layout: Record "Report Layout List";
        Selection: Codeunit "Design-time Report Selection";
        Content: InStream;
        XmlText: Text;
        XmlContent: XmlDocument;
        SelectedColumn: XmlNode;
        PriorAppId: Guid;
    begin
        FindSampleLayout(Layout);
        Preset.Init();
        Preset."Report ID" := Report::"Layout Sample Report ori";
        Preset."User Security ID" := UserSecurityId();
        Preset.Insert();
        Preset.SetRequestPageXml('<owned-saved-settings/>');
        Preset.Modify();
        PriorAppId := CreateGuid();
        Selection.ClearLayoutSelection();
        Selection.SetSelectedLayout('OWN-PRIOR', PriorAppId);
        Selection.SetSelectedCustomLayout('OWN-CUSTOM');
        CreateSaveArgument(TempArgument, Layout, 'XML', 1);
        DispatchHelper.Execute("Message Type ori"::"Orchestrator.Report.SaveAs", TempArgument);
        Assert.AreEqual('OWN-PRIOR', Selection.GetSelectedLayout(), 'Prior platform selection restored');
        Assert.AreEqual(PriorAppId, Selection.GetSelectedAppID(), 'Prior app identity restored');
        Assert.AreEqual('OWN-CUSTOM', Selection.GetSelectedCustomLayout(), 'Prior custom selection restored');
        Selection.ClearLayoutSelection();
        Preset.Get(Report::"Layout Sample Report ori", UserSecurityId());
        Assert.AreEqual('<owned-saved-settings/>', Preset.GetRequestPageXml(), 'Saved preset not rewritten');
        Preset.Delete();
        TempArgument.CalcFields("Response Content");
        TempArgument."Response Content".CreateInStream(Content);
        XmlDocument.ReadFrom(Content, XmlContent);
        XmlContent.WriteTo(XmlText);
        Assert.IsTrue(XmlContent.SelectSingleNode('//*[@name="SelectedLayoutName"]', SelectedColumn), 'Selection column in report XML: ' + XmlText);
        Assert.AreEqual(Layout.Name, SelectedColumn.AsXmlElement().InnerText(), 'Report execution observed the requested layout');
    end;

    /// <summary>A real RDLC render produces PDF bytes while preserving a custom-only prior selection.</summary>
    [Test]
    procedure SaveAsOverrideRendersPdf()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Layout: Record "Report Layout List";
        Selection: Codeunit "Design-time Report Selection";
        Content: InStream;
        Header: Text;
    begin
        FindSampleLayout(Layout);
        Selection.ClearLayoutSelection();
        Selection.SetSelectedCustomLayout('OWN-CUSTOM');
        CreateSaveArgument(TempArgument, Layout, 'PDF', 1);
        DispatchHelper.Execute("Message Type ori"::"Orchestrator.Report.SaveAs", TempArgument);
        Assert.AreEqual('OWN-CUSTOM', Selection.GetSelectedCustomLayout(), 'Custom-only selection restored');
        Selection.SetSelectedCustomLayout('');
        Assert.AreEqual('', Selection.GetSelectedLayout(), 'No spurious platform selection created from custom fallback');
        Selection.ClearLayoutSelection();
        TempArgument.CalcFields("Response Content");
        TempArgument."Response Content".CreateInStream(Content);
        Content.ReadText(Header, 5);
        Assert.AreEqual('%PDF-', Header, 'Platform rendered a PDF');
    end;

    /// <summary>Rendering failure returns the platform error and does not leak the temporary session layout.</summary>
    [Test]
    procedure SaveAsRenderFailureRestoresSession()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Layout: Record "Report Layout List";
        Selection: Codeunit "Design-time Report Selection";
        PriorAppId: Guid;
    begin
        FindSampleLayout(Layout);
        PriorAppId := CreateGuid();
        Selection.ClearLayoutSelection();
        Selection.SetSelectedLayout('OWN-PRIOR', PriorAppId);
        CreateSaveArgument(TempArgument, Layout, 'PDF', 2);
        asserterror DispatchHelper.ExecuteExpectingError("Message Type ori"::"Orchestrator.Report.SaveAs", TempArgument);
        Assert.ExpectedError('Deliberate layout sample rendering failure.');
        Assert.AreEqual('OWN-PRIOR', Selection.GetSelectedLayout(), 'Prior selection restored after failure');
        Assert.AreEqual(PriorAppId, Selection.GetSelectedAppID(), 'Prior identity restored after failure');
        Selection.ClearLayoutSelection();
    end;

    /// <summary>An unknown requested layout fails explicitly instead of silently rendering the default.</summary>
    [Test]
    procedure SaveAsRejectsUnknownLayout()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Layout: Record "Report Layout List";
    begin
        FindSampleLayout(Layout);
        Layout.Name := 'XNONEXISTENT';
        CreateSaveArgument(TempArgument, Layout, 'PDF', 1);
        asserterror DispatchHelper.ExecuteExpectingError("Message Type ori"::"Orchestrator.Report.SaveAs", TempArgument);
        Assert.ExpectedError('XNONEXISTENT');
    end;

    local procedure CreateSaveArgument(var TempArgument: Record "Message Argument ori" temporary; Layout: Record "Report Layout List"; OutputFormat: Text; RowNumber: Integer)
    var
        Request: JsonObject;
        RowViewLbl: Label 'WHERE(Number=CONST(%1))', Locked = true;
    begin
        Request.Add('reportId', Report::"Layout Sample Report ori");
        Request.Add('format', OutputFormat);
        Request.Add('layoutName', Layout.Name);
        Request.Add('appId', Format(Layout."Application ID", 0, 4));
        Request.Add('requestPageXml', '');
        Request.Add('tableView', StrSubstNo(RowViewLbl, RowNumber));
        TempArgument.Init();
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
    end;

    local procedure RefuseGet(Request: JsonObject; Code: Text; Parameter: Text; ErrorText: Text; NextStep: Text)
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Report Layout Read Handler ori";
    begin
        TempArgument.Init();
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
        asserterror Handler.ExecuteGet(TempArgument);
        DispatchHelper.AssertRefusal(TempArgument, Code, Parameter, ErrorText, NextStep);
    end;

    local procedure RefuseList(Request: JsonObject; Code: Text; Parameter: Text; ErrorText: Text; NextStep: Text)
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Report Layout Read Handler ori";
    begin
        TempArgument.Init();
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
        asserterror Handler.ExecuteList(TempArgument);
        DispatchHelper.AssertRefusal(TempArgument, Code, Parameter, ErrorText, NextStep);
    end;

    local procedure T(English: Text; Icelandic: Text): Text
    begin
        if GlobalLanguage() = 1039 then
            exit(Icelandic);
        exit(English);
    end;

    local procedure FindSampleLayout(var Layout: Record "Report Layout List")
    begin
        Layout.SetRange("Report ID", Report::"Layout Sample Report ori");
        Layout.SetRange("User Defined", false);
        Layout.SetLoadFields(Name, "Application ID");
        Assert.IsTrue(Layout.FindFirst(), 'Own installed sample report layout exists');
    end;

    local procedure InsertLayoutIdentity(var TempLayout: Record "Report Layout List" temporary; AppId: Guid)
    begin
        TempLayout.Init();
        TempLayout."Report ID" := Report::"Layout Sample Report ori";
        TempLayout.Name := 'Shared.rdlc';
        TempLayout."Runtime Package ID" := AppId;
        TempLayout."Application ID" := AppId;
        TempLayout.Insert();
    end;

    local procedure DeleteTenantLayout(ReportId: Integer; LayoutName: Text[250])
    var
        TenantReportLayout: Record "Tenant Report Layout";
        EmptyGuid: Guid;
    begin
        if TenantReportLayout.Get(ReportId, LayoutName, EmptyGuid) then
            TenantReportLayout.Delete(true);
    end;

    local procedure GetLayoutRequest(LayoutName: Text; AppId: Guid) Request: JsonObject
    begin
        Request.Add('reportId', Report::"Layout Sample Report ori");
        Request.Add('name', LayoutName);
        Request.Add('appId', Format(AppId, 0, 4));
    end;

    local procedure Execute(MessageType: Enum "Message Type ori"; Request: JsonObject): JsonObject
    var
        TempArgument: Record "Message Argument ori" temporary;
    begin
        TempArgument.Init();
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
        DispatchHelper.Execute(MessageType, TempArgument);
        exit(TempArgument.GetResponseJson());
    end;

    [Test]
    procedure M19_ReportLayoutSet_Refused()
    var
        Layout: Record "Report Layout List";
        Refusal: Codeunit "Orch Dispatch Helper ori";
        Request: JsonObject;
        Response: JsonObject;
        Value: JsonToken;
        RequestText: Text;
        EmptyGuid: Guid;
    begin
        // Issue #529: a caller without the right is refused; the same caller with only that right gets past it.
        // Both calls send one complete request with bytes the platform accepts, so the control creates the layout.
        FindSampleLayout(Layout);
        Response := Execute("Message Type ori"::"Orchestrator.ReportLayout.Get", GetLayoutRequest(Layout.Name, Layout."Application ID"));
        Response.Get('layoutBase64', Value);
        Request := GetLayoutRequest('ORCH529', EmptyGuid);
        Request.Remove('appId');
        Request.Add('layoutFormat', 'RDLC');
        Request.Add('layoutBase64', Value.AsValue().AsText());
        Request.WriteTo(RequestText);
        DeleteTenantLayout(Report::"Layout Sample Report ori", 'ORCH529');
        Refusal.ExpectStandardNextStep();
        Refusal.AssertRefused("Message Type ori"::"Orchestrator.ReportLayout.Set", RequestText, Database::"Tenant Report Layout", true, 'Orch T Layout ori', RequestText);
        DeleteTenantLayout(Report::"Layout Sample Report ori", 'ORCH529');
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure Scenario_AC25_ClearDefaultNotRefused()
    var
        Refusal: Codeunit "Orch Dispatch Helper ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Response: Text;
        Raised: Boolean;
        DeniedTableLbl: Label 'Read permission denied for table %1.', Locked = true;
    begin
        // [SCENARIO #552] clearDefault imports nothing, so it is not refused for Tenant Report Layout.
        LowerPermissions.SetOutsideO365Scope();
        Response := Refusal.DispatchLowered("Message Type ori"::"Orchestrator.ReportLayout.Set", '{"reportId":96455,"clearDefault":true}', '', 1033, Raised);
        Assert.IsFalse(Response.Contains(StrSubstNo(DeniedTableLbl, Format(Database::"Tenant Report Layout", 0, 9))), Response);
    end;
}
