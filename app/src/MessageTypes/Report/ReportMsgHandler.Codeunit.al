namespace Origo.Bifrost.Orchestrator;

using Microsoft.Foundation.Reporting;
using Origo.Bifrost;
using System.Reflection;
using System.Utilities;

codeunit 10035592 "Report Msg Handler ori"
{
    Access = Internal;
    Permissions =
        tabledata "Report Request Preset ori" = RIMD;

    /// <summary>
    /// Lists every report the current user can see, optionally narrowed to processing-only reports
    /// or to reports that produce output by the <c>processingOnly</c> request property. Leaving the
    /// property out returns both kinds.
    /// </summary>
    /// <param name="Argument">Message argument carrying the request and receiving the response.</param>
    procedure ExecuteList(var Argument: Record "Message Argument ori")
    var
        ReportMeta: Record "Report Metadata";
        RequestJson: JsonObject;
        ResponseJson: JsonObject;
        ReportsArray: JsonArray;
        ReportJson: JsonObject;
        ProcessingOnlyFilter: Boolean;
        HasProcessingOnlyFilter: Boolean;
        SearchText: Text;
    begin
        RequestJson := Argument.GetRequestJson();
        if not GetProcessingOnly(Argument, RequestJson, HasProcessingOnlyFilter, ProcessingOnlyFilter) then
            exit;
        SearchText := GetSearchText(Argument, RequestJson);

        ReportMeta.SetLoadFields(ID, Name, Caption, ProcessingOnly, DefaultLayout, FirstDataItemTableID, UseRequestPage);
        if ReportMeta.FindSet() then
            repeat
                if (not HasProcessingOnlyFilter or (ReportMeta.ProcessingOnly = ProcessingOnlyFilter)) and MatchesSearch(ReportMeta, SearchText) then begin
                    Clear(ReportJson);
                    ReportJson.Add('id', ReportMeta.ID);
                    ReportJson.Add('name', ReportMeta.Name);
                    ReportJson.Add('caption', ReportMeta.Caption);
                    ReportJson.Add('processingOnly', ReportMeta.ProcessingOnly);
                    ReportJson.Add('defaultLayout', Format(ReportMeta.DefaultLayout));
                    ReportJson.Add('firstDataItemTableId', ReportMeta.FirstDataItemTableID);
                    ReportJson.Add('useRequestPage', ReportMeta.UseRequestPage);
                    ReportsArray.Add(ReportJson);
                end;
            until ReportMeta.Next() = 0;

        ResponseJson.Add('reports', ReportsArray);
        ResponseJson.Add('count', ReportsArray.Count());
        Argument.SetResponseJson(ResponseJson);
    end;

    /// <summary>
    /// Describes one report: its metadata, its first data item table, its layouts, and the calling
    /// user's saved request page preset. The preset row is created empty when the user has none
    /// yet, so the response can always hand back a URL to the card where the request page XML is
    /// captured.
    /// </summary>
    /// <param name="Argument">Message argument carrying the request and receiving the response.</param>
    procedure ExecuteGet(var Argument: Record "Message Argument ori")
    var
        ReportMeta: Record "Report Metadata";
        LayoutList: Record "Report Layout List";
        Preset: Record "Report Request Preset ori";
        AllObj: Record AllObjWithCaption;
        Parts: Codeunit "Orch B1 Contract Parts ori";
        RequestJson: JsonObject;
        ResponseJson: JsonObject;
        LayoutsArray: JsonArray;
        LayoutJson: JsonObject;
        PresetJson: JsonObject;
        ReportId: Integer;
        TableName: Text;
    begin
        if not Preset.ReadPermission() then begin
            Parts.RespondReadDenied(Argument, Database::"Report Request Preset ori", Parts.PermissionSetNextStep('BIFROST Orchestr ori'));
            exit;
        end;
        RequestJson := Argument.GetRequestJson();
        ReportId := GetReportId(Argument, RequestJson);

        ReportMeta.SetLoadFields(ID, Name, Caption, ProcessingOnly, DefaultLayout, FirstDataItemTableID, UseRequestPage);
        if not ReportMeta.Get(ReportId) then
            RaiseParameterError(Argument, "Bifrost Error Code ori"::RecordNotFound, StrSubstNo(ReportNotFoundErr, ReportId), 'reportId', Format(ReportId), ReportIdExpectedTok, ReportNotFoundNextStepTok);

        AllObj.SetLoadFields("Object Caption");
        if AllObj.Get(AllObj."Object Type"::Table, ReportMeta.FirstDataItemTableID) then
            TableName := AllObj."Object Caption";

        ResponseJson.Add('id', ReportMeta.ID);
        ResponseJson.Add('name', ReportMeta.Name);
        ResponseJson.Add('caption', ReportMeta.Caption);
        ResponseJson.Add('processingOnly', ReportMeta.ProcessingOnly);
        ResponseJson.Add('defaultLayout', Format(ReportMeta.DefaultLayout));
        ResponseJson.Add('firstDataItemTableId', ReportMeta.FirstDataItemTableID);
        ResponseJson.Add('firstDataItemTableName', TableName);
        ResponseJson.Add('useRequestPage', ReportMeta.UseRequestPage);
        ResponseJson.Add('requestPageUrl', GetUrl(ClientType::Web, CompanyName, ObjectType::Report, ReportId));

        LayoutList.SetRange("Report ID", ReportId);
        LayoutList.SetLoadFields(Name, Caption, "Layout Format", "User Defined");
        if LayoutList.FindSet() then
            repeat
                Clear(LayoutJson);
                LayoutJson.Add('name', LayoutList.Name);
                LayoutJson.Add('caption', LayoutList.Caption);
                LayoutJson.Add('format', Format(LayoutList."Layout Format"));
                LayoutJson.Add('userDefined', LayoutList."User Defined");
                LayoutsArray.Add(LayoutJson);
            until LayoutList.Next() = 0;
        ResponseJson.Add('layouts', LayoutsArray);

        if not Preset.Get(ReportId, UserSecurityId()) then begin
            Preset.Init();
            Preset."Report ID" := ReportId;
            Preset."User Security ID" := UserSecurityId();
            Preset.Description := CopyStr(ReportMeta.Caption, 1, MaxStrLen(Preset.Description));
            Preset.Insert();
        end;

        PresetJson.Add('description', Preset.Description);
        PresetJson.Add('requestPageXml', Preset.GetRequestPageXml());
        PresetJson.Add('hasRequestPageXml', Preset.HasRequestPageXml());
        ResponseJson.Add('preset', PresetJson);
        ResponseJson.Add('presetCapturePageUrl',
            GetUrl(ClientType::Web, CompanyName, ObjectType::Page, Page::"Report Preset Card ori", Preset));

        Argument.SetResponseJson(ResponseJson);
    end;

    /// <summary>
    /// Renders a report to a document and returns it as the response payload, in PDF, Excel, Word
    /// or XML. Request page parameters come from the request when given, otherwise from the calling
    /// user's saved preset. A processing-only report is rejected, since it produces no document —
    /// use Orchestrator.Report.Run for those.
    /// </summary>
    /// <param name="Argument">Message argument carrying the request and receiving the rendered document.</param>
    procedure ExecuteSaveAs(var Argument: Record "Message Argument ori")
    var
        Preset: Record "Report Request Preset ori";
        ReportMeta: Record "Report Metadata";
        TempBlob: Codeunit "Temp Blob";
        Parameters: Codeunit "Report Parameters ori";
        RecRef: RecordRef;
        RequestJson: JsonObject;
        OutStr: OutStream;
        ReportId: Integer;
        XmlParams: Text;
        OutputFormat: ReportFormat;
        XmlToken: JsonToken;
        ContentType: Text;
        StageRequested: Boolean;
        Rendered: Boolean;
    begin
        RequestJson := Argument.GetRequestJson();
        ReportId := GetReportId(Argument, RequestJson);

        ReportMeta.SetLoadFields(ProcessingOnly, FirstDataItemTableID, Name);
        if not ReportMeta.Get(ReportId) then
            RaiseParameterError(Argument, "Bifrost Error Code ori"::RecordNotFound, StrSubstNo(ReportNotFoundErr, ReportId), 'reportId', Format(ReportId), ReportIdExpectedTok, ReportNotFoundNextStepTok);
        if ReportMeta.ProcessingOnly then
            RaiseParameterError(Argument, "Bifrost Error Code ori"::InvalidParameter, StrSubstNo(ProcessingOnlyErr, ReportId), 'reportId', Format(ReportId), OutputReportExpectedTok, ProcessingOnlyNextStepTok);

        if RequestJson.Contains('parameters') then
            XmlParams := Parameters.Resolve(Argument, ReportId, RequestJson)
        else
            if RequestJson.Get('requestPageXml', XmlToken) then
                XmlParams := XmlToken.AsValue().AsText()
            else
                if Preset.Get(ReportId, UserSecurityId()) then
                    XmlParams := Preset.GetRequestPageXml();

        OutputFormat := ParseFormat(Argument, RequestJson);
        StageRequested := ParseOutputMode(Argument, RequestJson);

        if ReportMeta.FirstDataItemTableID <> 0 then begin
            RecRef.Open(ReportMeta.FirstDataItemTableID);
            if not Argument.ApplyTableView(RequestJson, RecRef) then begin
                RecRef.Close();
                exit;
            end;
        end;

        TempBlob.CreateOutStream(OutStr);
        // #552: a refusal is the final answer, so nothing is staged and no file replaces it.
        if RequestJson.Contains('layoutName') then
            Rendered := SaveWithLayout(Argument, RequestJson, ReportId, XmlParams, OutputFormat, OutStr, RecRef)
        else begin
            ClearLastError();
            Rendered := Report.SaveAs(ReportId, XmlParams, OutputFormat, OutStr, RecRef);
            if not Rendered then
                RespondOrRaiseRenderError(Argument, GetLastErrorCode(), GetLastErrorText());
        end;
        if RecRef.Number <> 0 then
            RecRef.Close();
        if not Rendered then
            exit;

        ContentType := GetContentType(OutputFormat);
        if StageRequested or (TempBlob.Length() > GetInlineLimitBytes()) then begin
            StageRendered(Argument, TempBlob, OutputFormat, ContentType, ReportMeta.Name, ReportId);
            exit;
        end;

        Argument.SetResponsePdf(TempBlob);
        Argument."Content Type" := CopyStr(ContentType, 1, MaxStrLen(Argument."Content Type"));
    end;

    /// <summary>
    /// Reads the optional <c>output</c> request property of Orchestrator.Report.SaveAs. Returns true when the caller
    /// asked for <c>staged</c>, false for <c>inline</c> or when the property is left out. Anything else is refused.
    /// </summary>
    internal procedure ParseOutputMode(var Argument: Record "Message Argument ori"; RequestJson: JsonObject): Boolean
    var
        OutputToken: JsonToken;
        OutputText: Text;
    begin
        if not RequestJson.Get('output', OutputToken) then
            exit(false);
        if not OutputToken.IsValue() then
            RaiseParameterError(Argument, "Bifrost Error Code ori"::InvalidParameter, StrSubstNo(UnsupportedOutputErr, Format(OutputToken)), 'output', Format(OutputToken), OutputExpectedTok, OutputNextStepTok);
        if OutputToken.AsValue().IsNull() then
            RaiseParameterError(Argument, "Bifrost Error Code ori"::InvalidParameter, StrSubstNo(UnsupportedOutputErr, Format(OutputToken)), 'output', Format(OutputToken), OutputExpectedTok, OutputNextStepTok);
        OutputText := OutputToken.AsValue().AsText();
        case OutputText.ToLower() of
            'inline':
                exit(false);
            'staged':
                exit(true);
            else
                RaiseParameterError(Argument, "Bifrost Error Code ori"::InvalidParameter, StrSubstNo(UnsupportedOutputErr, OutputText), 'output', OutputText, OutputExpectedTok, OutputNextStepTok);
        end;
    end;

    local procedure GetContentType(OutputFormat: ReportFormat): Text
    begin
        case OutputFormat of
            ReportFormat::Word:
                exit('application/vnd.openxmlformats-officedocument.wordprocessingml.document');
            ReportFormat::Excel:
                exit('application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');
            ReportFormat::Xml:
                exit('application/xml');
            else
                exit('application/pdf');
        end;
    end;

    local procedure GetFormatName(OutputFormat: ReportFormat): Text
    begin
        case OutputFormat of
            ReportFormat::Word:
                exit('Word');
            ReportFormat::Excel:
                exit('Excel');
            ReportFormat::Xml:
                exit('XML');
            else
                exit('PDF');
        end;
    end;

    local procedure GetFileExtension(OutputFormat: ReportFormat): Text
    begin
        case OutputFormat of
            ReportFormat::Word:
                exit('.docx');
            ReportFormat::Excel:
                exit('.xlsx');
            ReportFormat::Xml:
                exit('.xml');
            else
                exit('.pdf');
        end;
    end;

    /// <summary>
    /// Builds the file name of a staged report: the report name without path or control characters, at most
    /// 250 characters including the extension of the format. Falls back to "Report 123" when the report has no name.
    /// </summary>
    local procedure BuildFileName(ReportName: Text; ReportId: Integer; OutputFormat: ReportFormat) FileName: Text
    var
        Extension: Text;
        Character: Char;
        Index: Integer;
        Base: Text;
    begin
        Extension := GetFileExtension(OutputFormat);
        for Index := 1 to StrLen(ReportName) do begin
            Character := ReportName[Index];
            if (Character < 32) or (Character = 127) or (StrPos(PathCharactersTok, Format(Character)) > 0) then
                Base += '_'
            else
                Base += Format(Character);
        end;
        Base := Base.Trim();
        if Base = '' then
            Base := StrSubstNo(DefaultFileNameLbl, ReportId);
        FileName := CopyStr(Base, 1, 250 - StrLen(Extension)) + Extension;
    end;

    /// <summary>
    /// Writes the rendered file to Blob Staging and answers with the staging reference instead of the bytes.
    /// Refuses a file above the staging cap before anything is stored.
    /// </summary>
    local procedure StageRendered(var Argument: Record "Message Argument ori"; var TempBlob: Codeunit "Temp Blob"; OutputFormat: ReportFormat; ContentType: Text; ReportName: Text; ReportId: Integer)
    var
        ResponseJson: JsonObject;
    begin
        StageFile(Argument, TempBlob, BuildFileName(ReportName, ReportId, OutputFormat), ContentType, StagingSourceTok, StagedTooLargeExpectedTok, StagedTooLargeNextStepTok, ResponseJson);
        ResponseJson.Add('format', GetFormatName(OutputFormat));
        Argument.SetResponseJson(ResponseJson);
    end;

    /// <summary>
    /// Stages the PDF of Sales.OrderConfirmation.Pdf, Sales.Quote.Pdf or Purchase.Order.Pdf and answers with the
    /// staging reference (staged, stagingId, contentType, byteSize, fileName) instead of the bytes.
    /// </summary>
    internal procedure StageDocumentPdf(var Argument: Record "Message Argument ori"; var TempBlob: Codeunit "Temp Blob"; FileName: Text; Source: Text)
    var
        ResponseJson: JsonObject;
    begin
        StageFile(Argument, TempBlob, FileName, 'application/pdf', Source, StagedTooLargeExpectedTok, DocumentTooLargeNextStepTok, ResponseJson);
        Argument.SetResponseJson(ResponseJson);
    end;

    /// <summary>
    /// Writes a rendered file to Blob Staging and builds the staged answer (staged, stagingId, contentType, byteSize,
    /// fileName). Refuses a file above the staging cap with PreconditionFailed before anything is stored.
    /// </summary>
    internal procedure StageFile(var Argument: Record "Message Argument ori"; var TempBlob: Codeunit "Temp Blob"; FileName: Text; ContentType: Text; Source: Text; Expected: Text; NextStep: Text; var ResponseJson: JsonObject)
    var
        BlobStaging: Codeunit "Blob Staging ori";
        InStr: InStream;
        StagingId: Guid;
        ByteSize: Integer;
    begin
        ByteSize := TempBlob.Length();
        if ByteSize > GetMaxStagedBytes() then
            RaiseParameterError(Argument, "Bifrost Error Code ori"::PreconditionFailed, StrSubstNo(StagedTooLargeErr, ByteSize, GetMaxStagedBytes()), 'output', Format(ByteSize), Expected, NextStep);
        OnBeforeStageRendered(TempBlob);
        TempBlob.CreateInStream(InStr);
        StagingId := BlobStaging.Create(InStr, FileName, ContentType, Source);
        Clear(ResponseJson);
        ResponseJson.Add('staged', true);
        ResponseJson.Add('stagingId', Format(StagingId, 0, 4).ToLower());
        ResponseJson.Add('contentType', ContentType);
        ResponseJson.Add('byteSize', ByteSize);
        ResponseJson.Add('fileName', FileName);
    end;

    /// <summary>
    /// Test seam: raised by the three document PDF message types right after the PDF is rendered, before any
    /// empty check or staging. Internal, not part of the public surface; the app has no subscriber.
    /// </summary>
    /// <param name="MessageTypeName">Name of the message type that rendered the PDF.</param>
    /// <param name="RenderedBlob">The rendered PDF; a test may replace it.</param>
    [InternalEvent(false)]
    internal procedure OnAfterDocumentPdfRendered(MessageTypeName: Text; var RenderedBlob: Codeunit "Temp Blob")
    begin
    end;

    /// <summary>Observes the completed render before staging so tests compare the stored bytes with that same render.</summary>
    /// <param name="RenderedBlob">The original binary report output, without another render or text conversion.</param>
    [InternalEvent(false)]
    internal procedure OnBeforeStageRendered(RenderedBlob: Codeunit "Temp Blob")
    begin
    end;

    local procedure GetInlineLimitBytes() Bytes: Integer
    begin
        Bytes := DefaultInlineLimitBytes();
        OnGetInlineLimitBytes(Bytes);
    end;

    local procedure GetMaxStagedBytes() Bytes: Integer
    begin
        Bytes := DefaultMaxStagedBytes();
        OnGetMaxStagedBytes(Bytes);
    end;

    local procedure DefaultInlineLimitBytes(): Integer
    begin
        exit(1048576);
    end;

    local procedure DefaultMaxStagedBytes(): Integer
    begin
        exit(26214400);
    end;

    /// <summary>Test seam: lets the test app lower the inline size limit (default 1 MiB). Internal, not part of the public surface.</summary>
    [InternalEvent(false)]
    internal procedure OnGetInlineLimitBytes(var Bytes: Integer)
    begin
    end;

    /// <summary>Test seam: lets the test app lower the staging cap (default 25 MB). Internal, not part of the public surface.</summary>
    [InternalEvent(false)]
    internal procedure OnGetMaxStagedBytes(var Bytes: Integer)
    begin
    end;

    /// <summary>
    /// Runs a processing-only report as a batch job and reports how it went. The report is executed
    /// through <c>Report Run Exec ori</c> with <c>Codeunit.Run</c>, so a failure comes back as a
    /// response with status Error and error text rather than as a thrown error. Only
    /// processing-only reports are accepted; anything that produces output belongs in
    /// Orchestrator.Report.SaveAs.
    /// </summary>
    /// <param name="Argument">Message argument carrying the request and receiving the response.</param>
    procedure ExecuteRun(var Argument: Record "Message Argument ori")
    var
        Preset: Record "Report Request Preset ori";
        ReportMeta: Record "Report Metadata";
        Runner: Codeunit "Report Run Exec ori";
        Parameters: Codeunit "Report Parameters ori";
        RecRef: RecordRef;
        RequestJson: JsonObject;
        ResponseJson: JsonObject;
        StartTime: DateTime;
        ReportId: Integer;
        XmlParams: Text;
        TableView: Text;
        UsedPreset: Boolean;
        XmlToken: JsonToken;
        TableViewToken: JsonToken;
        RunErrorCode: Text;
        RunErrorText: Text;
    begin
        RequestJson := Argument.GetRequestJson();
        ReportId := GetReportId(Argument, RequestJson);

        ReportMeta.SetLoadFields(ProcessingOnly, FirstDataItemTableID, Name, Caption);
        if not ReportMeta.Get(ReportId) then
            RaiseParameterError(Argument, "Bifrost Error Code ori"::RecordNotFound, StrSubstNo(ReportNotFoundErr, ReportId), 'reportId', Format(ReportId), ReportIdExpectedTok, ReportNotFoundNextStepTok);
        if not ReportMeta.ProcessingOnly then
            RaiseParameterError(Argument, "Bifrost Error Code ori"::InvalidParameter, StrSubstNo(NotProcessingOnlyErr, ReportId), 'reportId', Format(ReportId), ProcessingOnlyExpectedTok, NotProcessingOnlyNextStepTok);

        if RequestJson.Contains('parameters') then
            XmlParams := Parameters.Resolve(Argument, ReportId, RequestJson)
        else
            if RequestJson.Get('requestPageXml', XmlToken) then
                XmlParams := XmlToken.AsValue().AsText()
            else
                if Preset.Get(ReportId, UserSecurityId()) then begin
                    XmlParams := Preset.GetRequestPageXml();
                    UsedPreset := XmlParams <> '';
                end;

        if ReportMeta.FirstDataItemTableID <> 0 then begin
            RecRef.Open(ReportMeta.FirstDataItemTableID);
            if not Argument.ApplyTableView(RequestJson, RecRef) then begin
                RecRef.Close();
                exit;
            end;
            if RequestJson.Get('tableView', TableViewToken) then
                if not TableViewToken.AsValue().IsNull() then
                    TableView := TableViewToken.AsValue().AsText();
        end;

        StartTime := CurrentDateTime();

        // Codeunit.Run so a failing report is reported as {status: Error}, not thrown.
        // Work the report already committed survives — see the help text.
        Runner.SetParameters(ReportId, XmlParams, RecRef);
        if Runner.Run() then begin
            ResponseJson.Add('status', 'Success');
            ResponseJson.Add('reportId', ReportMeta.ID);
            ResponseJson.Add('reportName', ReportMeta.Name);
            ResponseJson.Add('caption', ReportMeta.Caption);
            ResponseJson.Add('usedPreset', UsedPreset);
            ResponseJson.Add('tableView', TableView);
            ResponseJson.Add('startedAt', Format(StartTime, 0, 9));
            ResponseJson.Add('durationMs', CurrentDateTime() - StartTime);
        end else begin
            RunErrorCode := GetLastErrorCode();
            RunErrorText := GetLastErrorText();
            ClearLastError();
            if IsRightDenied(RunErrorCode) then begin
                if RecRef.Number <> 0 then
                    RecRef.Close();
                RespondReportRunDenied(Argument, RunErrorText, ReportMeta.ID);
                exit;
            end;
            ResponseJson.Add('status', 'Error');
            ResponseJson.Add('reportId', ReportMeta.ID);
            ResponseJson.Add('error', RunErrorText);
        end;

        if RecRef.Number <> 0 then
            RecRef.Close();

        Argument.SetResponseJson(ResponseJson);
    end;

    // The platform error code is the only classifier: DB:Client...Denied is a right the report was refused.
    local procedure IsRightDenied(ErrorCode: Text): Boolean
    begin
        exit(ErrorCode.StartsWith('DB:Client') and ErrorCode.EndsWith('Denied'));
    end;

    local procedure RespondReportRunDenied(var Argument: Record "Message Argument ori"; ErrorText: Text; ReportId: Integer)
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
        ResponseJson: JsonObject;
    begin
        Parts.RespondReportDenied(Argument, ErrorText);
        ResponseJson := Argument.GetResponseJson();
        ResponseJson.Add('reportId', ReportId);
        Argument.SetResponseJson(ResponseJson);
    end;

    // A refused right is answered; every other render error reaches the caller unchanged.
    local procedure RespondOrRaiseRenderError(var Argument: Record "Message Argument ori"; ErrorCode: Text; ErrorText: Text)
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
    begin
        if not IsRightDenied(ErrorCode) then
            Error(ErrorText);
        Parts.RespondReportDenied(Argument, ErrorText);
    end;

    // Returns false after a refusal, which is the final answer.
    local procedure SaveWithLayout(var Argument: Record "Message Argument ori"; Request: JsonObject; ReportId: Integer; XmlParams: Text; OutputFormat: ReportFormat; var Output: OutStream; var RecRef: RecordRef): Boolean
    var
        Layout: Record "Report Layout List";
        Selection: Codeunit "Design-time Report Selection";
        Value: JsonToken;
        LayoutName: Text;
        AppId: Guid;
        PreviousName: Text[250];
        PreviousAppId: Guid;
        PreviousCustom: Code[20];
        Rendered: Boolean;
        RenderErrorCode: Text;
        RenderError: Text;
    begin
        Request.Get('layoutName', Value);
        LayoutName := Value.AsValue().AsText();
        if (LayoutName = '') or (StrLen(LayoutName) > MaxStrLen(Layout.Name)) then
            RaiseParameterError(Argument, "Bifrost Error Code ori"::RecordNotFound, StrSubstNo(LayoutNotFoundErr, LayoutName, ReportId), 'layoutName', LayoutName, LayoutExpectedTok, LayoutNotFoundNextStepTok);
        if Request.Get('appId', Value) then
            if not Evaluate(AppId, Value.AsValue().AsText()) then
                RaiseParameterError(Argument, "Bifrost Error Code ori"::InvalidParameterFormat, InvalidLayoutAppIdErr, 'appId', Value.AsValue().AsText(), GuidExpectedTok, InvalidLayoutAppIdNextStepTok);
        Layout.SetRange("Report ID", ReportId);
        Layout.SetRange(Name, LayoutName);
        Layout.SetRange("Application ID", AppId);
        Layout.SetLoadFields(Name);
        if not Layout.FindFirst() then
            RaiseParameterError(Argument, "Bifrost Error Code ori"::RecordNotFound, StrSubstNo(LayoutNotFoundErr, LayoutName, ReportId), 'layoutName', LayoutName, LayoutExpectedTok, LayoutNotFoundNextStepTok);

        PreviousCustom := Selection.GetSelectedCustomLayout();
        PreviousAppId := Selection.GetSelectedAppID();
        // GetSelectedLayout falls back to the custom code; clear that fallback only while reading.
        Selection.SetSelectedCustomLayout('');
        PreviousName := Selection.GetSelectedLayout();
        Selection.ClearLayoutSelection();
        Selection.SetSelectedLayout(Layout.Name, AppId);
        ClearLastError();
        Rendered := Report.SaveAs(ReportId, XmlParams, OutputFormat, Output, RecRef);
        RenderErrorCode := GetLastErrorCode();
        RenderError := GetLastErrorText();
        Selection.ClearLayoutSelection();
        Selection.SetSelectedLayout(PreviousName, PreviousAppId);
        Selection.SetSelectedCustomLayout(PreviousCustom);
        if not Rendered then
            RespondOrRaiseRenderError(Argument, RenderErrorCode, RenderError);
        exit(Rendered);
    end;

    local procedure GetReportId(var Argument: Record "Message Argument ori"; RequestJson: JsonObject) ReportId: Integer
    var
        ReportIdToken: JsonToken;
        MissingReportIdErr: Label 'Request must include "reportId".', Comment = 'is-IS=Beiðni verður að innihalda "reportId".';
        MissingReportIdNextStepTok: Label 'Send the report object ID as a number in data.reportId. Orchestrator.Report.List lists them.', Comment = 'is-IS=Sendu auðkenni skýrsluhlutarins sem tölu í data.reportId. Orchestrator.Report.List birtir þær.';
        ReportIdNotIntegerErr: Label '"reportId" must be a whole number.', Comment = 'is-IS="reportId" verður að vera heiltala.';
    begin
        if not RequestJson.Get('reportId', ReportIdToken) then
            RaiseParameterError(Argument, "Bifrost Error Code ori"::MissingParameter, MissingReportIdErr, 'reportId', '', ReportIdExpectedTok, MissingReportIdNextStepTok);
        if not TryReadInteger(ReportIdToken, ReportId) then
            RaiseParameterError(Argument, "Bifrost Error Code ori"::InvalidParameterFormat, ReportIdNotIntegerErr, 'reportId', Format(ReportIdToken), ReportIdExpectedTok, MissingReportIdNextStepTok);
    end;

    /// <summary>
    /// Reads the optional search text of Orchestrator.Report.List (#277), lower-cased and trimmed. An empty text means no filter.
    /// </summary>
    local procedure GetSearchText(var Argument: Record "Message Argument ori"; RequestJson: JsonObject): Text
    var
        SearchToken: JsonToken;
        SearchNotTextErr: Label '"search" must be text.', Comment = 'is-IS="search" verður að vera texti.';
        SearchExpectedTok: Label 'part of a report name or caption', Comment = 'is-IS=hluti af heiti eða skýringartexta skýrslu';
        SearchNextStepTok: Label 'Send search as text, for example "Customer", or leave search out to list every report.', Comment = 'is-IS=Sendu search sem texta, til dæmis "Customer", eða slepptu search til að fá allar skýrslur.';
    begin
        if not RequestJson.Get('search', SearchToken) then
            exit('');
        if not SearchToken.IsValue() then
            RaiseParameterError(Argument, "Bifrost Error Code ori"::InvalidParameterFormat, SearchNotTextErr, 'search', Format(SearchToken), SearchExpectedTok, SearchNextStepTok);
        if SearchToken.AsValue().IsNull() then
            exit('');
        exit(SearchToken.AsValue().AsText().Trim().ToLower());
    end;

    /// <summary>
    /// Reads the optional processingOnly filter of Orchestrator.Report.List (#507). null means no filter.
    /// </summary>
    local procedure GetProcessingOnly(var Argument: Record "Message Argument ori"; RequestJson: JsonObject; var HasFilter: Boolean; var ProcessingOnly: Boolean): Boolean
    var
        Token: JsonToken;
        NotBooleanErr: Label '"processingOnly" must be true or false.', Comment = 'is-IS="processingOnly" verður að vera true eða false.';
        ExpectedTok: Label 'true or false', Comment = 'is-IS=true eða false';
        NextStepTok: Label 'Send processingOnly as true or false, or leave it out to list every report.', Comment = 'is-IS=Sendu processingOnly sem true eða false, eða slepptu því til að fá allar skýrslur.';
    begin
        HasFilter := false;
        if not RequestJson.Get('processingOnly', Token) then
            exit(true);
        if Token.IsValue() then
            if Token.AsValue().IsNull() then
                exit(true);
        if not TryReadBoolean(Token, ProcessingOnly) then begin
            Argument.RespondWithError("Bifrost Error Code ori"::InvalidParameterFormat, NotBooleanErr, 'processingOnly', Format(Token), ExpectedTok, NextStepTok);
            exit(false);
        end;
        HasFilter := true;
        exit(true);
    end;

    [TryFunction]
    local procedure TryReadBoolean(Token: JsonToken; var Value: Boolean)
    var
        Written: Text;
    begin
        Token.WriteTo(Written);
        // Only the JSON literals: 1 or "true" is another type.
        if not (Written in ['true', 'false']) then
            Error('');
        Value := Written = 'true';
    end;

    /// <summary>
    /// Tells whether a report matches the search text: the text occurs in the report name or caption, ignoring case.
    /// </summary>
    local procedure MatchesSearch(var ReportMeta: Record "Report Metadata"; SearchText: Text): Boolean
    begin
        if SearchText = '' then
            exit(true);
        if ReportMeta.Name.ToLower().Contains(SearchText) then
            exit(true);
        exit(ReportMeta.Caption.ToLower().Contains(SearchText));
    end;

    local procedure ParseFormat(var Argument: Record "Message Argument ori"; RequestJson: JsonObject): ReportFormat
    var
        FormatToken: JsonToken;
        FormatText: Text;
    begin
        if not RequestJson.Get('format', FormatToken) then
            exit(ReportFormat::Pdf);

        FormatText := FormatToken.AsValue().AsText().ToUpper();
        case FormatText of
            'PDF':
                exit(ReportFormat::Pdf);
            'EXCEL':
                exit(ReportFormat::Excel);
            'WORD':
                exit(ReportFormat::Word);
            'XML':
                exit(ReportFormat::Xml);
            else
                RaiseParameterError(Argument, "Bifrost Error Code ori"::InvalidParameter, StrSubstNo(UnsupportedFormatErr, FormatText), 'format', FormatText, FormatExpectedTok, FormatNextStepTok);
        end;
    end;

    [TryFunction]
    local procedure TryReadInteger(Token: JsonToken; var Value: Integer)
    begin
        Value := Token.AsValue().AsInteger();
    end;

    /// <summary>
    /// Raises one structured parameter error: the answer carries this code, the parameter, the received value,
    /// what was expected and the next step, instead of BusinessCentralError.
    /// </summary>
    local procedure RaiseParameterError(var Argument: Record "Message Argument ori"; ErrorCode: Enum "Bifrost Error Code ori"; Message: Text; Parameter: Text; Received: Text; Expected: Text; NextStep: Text)
    begin
        Argument.AddError(ErrorCode, Message, Parameter, Received, Expected, NextStep);
        Argument.RaiseCollectedErrors(ErrorCode, Message);
    end;

    var
        PathCharactersTok: Label '\/:*?"<>|', Locked = true;
        StagingSourceTok: Label 'Orchestrator.Report.SaveAs', Locked = true;
        DefaultFileNameLbl: Label 'Report %1', Comment = '%1 = report object ID; is-IS=Skýrsla %1';
        UnsupportedOutputErr: Label 'Unsupported output "%1". Use inline or staged.', Comment = 'is-IS=Óstutt úttak "%1". Notaðu inline eða staged.';
        OutputExpectedTok: Label 'inline or staged', Comment = 'is-IS=inline eða staged';
        OutputNextStepTok: Label 'Send output inline to get the file in the response, or staged to save it and get a stagingId, or leave output out.', Comment = 'is-IS=Sendu output inline til að fá skrána í svarinu, eða staged til að vista hana og fá stagingId, eða slepptu output.';
        StagedTooLargeErr: Label 'The rendered file is %1 bytes, more than the %2 bytes that can be saved. Nothing was saved.', Comment = '%1 = file size, %2 = limit; is-IS=Myndaða skráin er %1 bæti, meira en þau %2 bæti sem hægt er að vista. Engu var vistað.';
        StagedTooLargeExpectedTok: Label 'a file of at most 25 MB', Comment = 'is-IS=skrá sem er í mesta lagi 25 MB';
        StagedTooLargeNextStepTok: Label 'Narrow the report with tableView or the request page options so the file is smaller, or split it into several calls.', Comment = 'is-IS=Þrengdu skýrsluna með tableView eða valkostum beiðnisíðu svo skráin verði minni, eða skiptu henni í nokkur köll.';
        DocumentTooLargeNextStepTok: Label 'Leave output out or send output inline to get the PDF in the response.', Comment = 'is-IS=Slepptu output eða sendu output inline til að fá PDF-skjalið í svarinu.';
        LayoutNotFoundErr: Label 'Layout %1 not found on report %2.', Comment = 'is-IS=Útlit %1 fannst ekki fyrir skýrslu %2.';
        InvalidLayoutAppIdErr: Label 'appId must be a valid GUID.', Comment = 'is-IS=appId verður að vera gilt GUID.';
        ReportNotFoundErr: Label 'Report %1 not found.', Comment = 'is-IS=Skýrsla %1 finnst ekki.';
        ProcessingOnlyErr: Label 'Report %1 is processing-only and cannot be saved.', Comment = 'is-IS=Skýrsla %1 er eingöngu keyrsluskýrsla og ekki hægt að vista hana.';
        NotProcessingOnlyErr: Label 'Report %1 produces output and cannot be run as a batch job. Use Orchestrator.Report.SaveAs instead.', Comment = 'is-IS=Skýrsla %1 skilar úttaki og er ekki hægt að keyra sem runuvinnslu. Notaðu Orchestrator.Report.SaveAs í staðinn.';
        ReportIdExpectedTok: Label 'the object ID of a report', Comment = 'is-IS=auðkenni skýrsluhlutar';
        ReportNotFoundNextStepTok: Label 'Send the object ID of an existing report. Orchestrator.Report.List lists them.', Comment = 'is-IS=Sendu auðkenni skýrslu sem er til. Orchestrator.Report.List birtir þær.';
        OutputReportExpectedTok: Label 'a report that produces output', Comment = 'is-IS=skýrsla sem skilar úttaki';
        ProcessingOnlyNextStepTok: Label 'Run a processing-only report with Orchestrator.Report.Run.', Comment = 'is-IS=Keyrðu keyrsluskýrslu með Orchestrator.Report.Run.';
        ProcessingOnlyExpectedTok: Label 'a processing-only report', Comment = 'is-IS=keyrsluskýrsla';
        NotProcessingOnlyNextStepTok: Label 'Save a report that produces output with Orchestrator.Report.SaveAs.', Comment = 'is-IS=Vistaðu skýrslu sem skilar úttaki með Orchestrator.Report.SaveAs.';
        LayoutExpectedTok: Label 'the name of a layout of the report', Comment = 'is-IS=heiti útlits skýrslunnar';
        LayoutNotFoundNextStepTok: Label 'Send the name of a layout of this report. Orchestrator.ReportLayout.List lists them.', Comment = 'is-IS=Sendu heiti útlits þessarar skýrslu. Orchestrator.ReportLayout.List birtir þau.';
        GuidExpectedTok: Label 'a GUID', Comment = 'is-IS=GUID-auðkenni';
        InvalidLayoutAppIdNextStepTok: Label 'Send the app ID of the layout as a GUID, or leave appId out.', Comment = 'is-IS=Sendu auðkenni forrits útlitsins sem GUID, eða slepptu appId.';
        FormatExpectedTok: Label 'PDF, Excel, Word or XML', Comment = 'is-IS=PDF, Excel, Word eða XML';
        FormatNextStepTok: Label 'Send format PDF, Excel, Word or XML, or leave format out for PDF.', Comment = 'is-IS=Sendu sniðið PDF, Excel, Word eða XML, eða slepptu format til að fá PDF.';
        UnsupportedFormatErr: Label 'Unsupported format "%1". Use PDF, Excel, Word, or XML.', Comment = 'is-IS=Óstutt snið "%1". Notaðu PDF, Excel, Word eða XML.';
}
