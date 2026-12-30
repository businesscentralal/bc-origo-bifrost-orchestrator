namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

/// <summary>Overlays explicit request parameters on caller XML or a registered report template.</summary>
codeunit 10035614 "Report Parameters ori"
{
    /// <summary>Resolves explicit parameters without reading or writing saved user settings.</summary>
    internal procedure Resolve(var Argument: Record "Message Argument ori"; ReportId: Integer; Request: JsonObject): Text
    var
        ParametersToken: JsonToken;
        XmlToken: JsonToken;
        Parameters: JsonObject;
        Document: XmlDocument;
        Root: XmlElement;
        IdAttribute: XmlAttribute;
        Fields: XmlNodeList;
        FieldNode: XmlNode;
        OptionElement: XmlElement;
        NameAttribute: XmlAttribute;
        Value: JsonToken;
        BaseXml: Text;
        ParameterName: Text;
        ControlName: Text;
        ParameterText: Text;
        Found: Boolean;
        UpdatedControls: List of [Text];
    begin
        Request.Get('parameters', ParametersToken);
        if not ParametersToken.IsObject() then
            Refuse(Argument, "Bifrost Error Code ori"::InvalidParameterFormat, ParametersObjectErr, 'parameters', Format(ParametersToken), ParametersExpectedLbl, ParametersNextStepLbl);
        Parameters := ParametersToken.AsObject();
        if Request.Get('requestPageXml', XmlToken) then
            if not XmlToken.AsValue().IsNull() then
                BaseXml := XmlToken.AsValue().AsText();
        if BaseXml = '' then begin
            OnGetRequestPageTemplate(ReportId, BaseXml);
            if (BaseXml = '') and (ReportId = 1316) then
                BaseXml := StatementTemplate();
        end;
        if BaseXml = '' then
            Refuse(Argument, "Bifrost Error Code ori"::MissingParameter, StrSubstNo(MissingBaseErr, ReportId), 'requestPageXml', '', BaseExpectedLbl, BaseNextStepLbl);
        if not XmlDocument.ReadFrom(BaseXml, Document) then
            RaiseInvalidBase(Argument, ReportId);
        if not Document.GetRoot(Root) then
            RaiseInvalidBase(Argument, ReportId);
        if Root.Name() <> 'ReportParameters' then
            RaiseInvalidBase(Argument, ReportId);
        if not Root.Attributes().Get('id', IdAttribute) then
            RaiseInvalidBase(Argument, ReportId);
        if IdAttribute.Value() <> Format(ReportId, 0, 9) then
            RaiseInvalidBase(Argument, ReportId);
        Document.SelectNodes('/ReportParameters/Options/Field', Fields);
        foreach ParameterName in Parameters.Keys() do begin
            Parameters.Get(ParameterName, Value);
            ControlName := ParameterName;
            if ReportId = 1316 then
                ControlName := StatementControlName(ParameterName);
            if UpdatedControls.Contains(ControlName) then
                Refuse(Argument, "Bifrost Error Code ori"::InvalidParameter, StrSubstNo(DuplicateParameterErr, ControlName, ReportId), ParameterPathTok + ParameterName, ControlName, OnceExpectedLbl, OnceNextStepLbl);
            UpdatedControls.Add(ControlName);
            Found := false;
            foreach FieldNode in Fields do begin
                OptionElement := FieldNode.AsXmlElement();
                if OptionElement.Attributes().Get('name', NameAttribute) then
                    if NameAttribute.Value() = ControlName then begin
                        if Found then
                            RaiseInvalidBase(Argument, ReportId);
                        ParameterText := ScalarText(Argument, Value, ParameterName);
                        if ReportId = 1316 then
                            ParameterText := StatementValue(Argument, ParameterName, ControlName, ParameterText);
                        // XML DOM insertion escapes text; parameter names never enter an XPath.
                        OptionElement.ReplaceNodes(XmlText.Create(ParameterText));
                        Found := true;
                    end;
            end;
            if not Found then
                Refuse(Argument, "Bifrost Error Code ori"::InvalidParameter, StrSubstNo(UnknownParameterErr, ParameterName, ReportId), ParameterPathTok + ParameterName, ParameterName, OptionExpectedLbl, OptionNextStepLbl);
        end;
        Document.WriteTo(BaseXml);
        exit(BaseXml);
    end;

    local procedure ScalarText(var Argument: Record "Message Argument ori"; Value: JsonToken; ParameterName: Text): Text
    var
        IsScalar: Boolean;
    begin
        if Value.IsValue() then
            IsScalar := not Value.AsValue().IsNull();
        if not IsScalar then
            Refuse(Argument, "Bifrost Error Code ori"::InvalidParameterFormat, StrSubstNo(ScalarErr, ParameterName), ParameterPathTok + ParameterName, Format(Value), ScalarExpectedLbl, ScalarNextStepLbl);
        exit(Value.AsValue().AsText());
    end;

    local procedure StatementControlName(ParameterName: Text): Text
    begin
        case ParameterName of
            'PrintAging': exit('IncludeAgingBand');
            'AgingBandPeriodLength': exit('PeriodLength');
            'PrintAllHavingBalance': exit('PrintAllHavingBal');
        end;
        exit(ParameterName);
    end;

    local procedure StatementValue(var Argument: Record "Message Argument ori"; ParameterName: Text; ControlName: Text; Value: Text): Text
    begin
        case ControlName of
            'PeriodLength':
                if (Value <> '') and not Value.StartsWith('<') then
                    exit('<' + Value + '>');
            'DateChoice':
                case Value of
                    'Due Date', '0': exit('0');
                    'Posting Date', '1': exit('1');
                    else RaiseInvalidChoice(Argument, ParameterName, Value, 'DateChoice', 'Due Date, Posting Date');
                end;
            'StatementStyle':
                case Value of
                    'Balance', '0': exit('0');
                    'Open Item', '1': exit('1');
                    else RaiseInvalidChoice(Argument, ParameterName, Value, 'StatementStyle', 'Balance, Open Item');
                end;
        end;
        exit(Value);
    end;

    local procedure RaiseInvalidChoice(var Argument: Record "Message Argument ori"; ParameterName: Text; Received: Text; ControlName: Text; Choices: Text)
    begin
        Refuse(Argument, "Bifrost Error Code ori"::InvalidParameter, StrSubstNo(ChoiceErr, ControlName, Choices), ParameterPathTok + ParameterName, Received, Choices, ChoiceNextStepLbl);
    end;

    local procedure RaiseInvalidBase(var Argument: Record "Message Argument ori"; ReportId: Integer)
    begin
        // The XML itself is not echoed: it can be long and can come from a saved preset.
        Refuse(Argument, "Bifrost Error Code ori"::InvalidParameterFormat, StrSubstNo(InvalidBaseErr, ReportId), 'requestPageXml', '', BaseExpectedLbl, InvalidBaseNextStepLbl);
    end;

    local procedure Refuse(var Argument: Record "Message Argument ori"; ErrorCode: Enum "Bifrost Error Code ori"; ErrorText: Text; Parameter: Text; Received: Text; Expected: Text; NextStep: Text)
    begin
        Argument.AddError(ErrorCode, ErrorText, Parameter, Received, Expected, NextStep);
        Argument.RaiseCollectedErrors(ErrorCode, ErrorText);
    end;

    local procedure StatementTemplate(): Text
    begin
        // BC 28.5 serializes report global variable names, not request-page control names or captions.
        // PrintEntriesNotDue has no corresponding control and must fail as unknown.
        exit('<ReportParameters name="Standard Statement" id="1316"><Options>' +
            '<Field name="StartDate">0001-01-01</Field><Field name="EndDate">0001-01-01</Field>' +
            '<Field name="DateChoice">0</Field><Field name="IncludeAgingBand">false</Field>' +
            '<Field name="PeriodLength">&lt;1M&gt;</Field>' +
            '<Field name="PrintAllHavingBal">true</Field>' +
            '<Field name="StatementStyle">0</Field>' +
            '</Options><DataItems/></ReportParameters>');
    end;

    /// <summary>Supplies a headless XML template for a report without accessing saved settings.</summary>
    /// <param name="ReportId">Report whose request controls the template describes.</param>
    /// <param name="RequestPageXml">Base XML; leave unchanged when the report is not supported.</param>
    [IntegrationEvent(false, false)]
    local procedure OnGetRequestPageTemplate(ReportId: Integer; var RequestPageXml: Text)
    begin
    end;

    var
        ParameterPathTok: Label 'parameters.', Locked = true;
        ParametersExpectedLbl: Label 'An object of request page option names and values.', Comment = 'is-IS=Hlutur með heitum og gildum valkosta beiðnisíðu.';
        ParametersNextStepLbl: Label 'Send data.parameters as an object, or leave it out.', Comment = 'is-IS=Sendu data.parameters sem hlut eða slepptu því.';
        BaseExpectedLbl: Label 'ReportParameters XML of this report with unique option names.', Comment = 'is-IS=ReportParameters XML þessarar skýrslu með einkvæmum heitum valkosta.';
        BaseNextStepLbl: Label 'Send data.requestPageXml with the options of the report.', Comment = 'is-IS=Sendu data.requestPageXml með valkostum skýrslunnar.';
        InvalidBaseNextStepLbl: Label 'Correct the XML in data.requestPageXml, or send the request page XML of this report.', Comment = 'is-IS=Leiðréttu XML-ið í data.requestPageXml eða sendu XML beiðnisíðu þessarar skýrslu.';
        OptionExpectedLbl: Label 'An option name in the request page XML of the report.', Comment = 'is-IS=Heiti valkosts í XML beiðnisíðu skýrslunnar.';
        OptionNextStepLbl: Label 'Send only option names that the request page XML of the report contains.', Comment = 'is-IS=Sendu aðeins heiti valkosta sem XML beiðnisíðu skýrslunnar inniheldur.';
        OnceExpectedLbl: Label 'Each request page option once.', Comment = 'is-IS=Hver valkostur beiðnisíðu einu sinni.';
        OnceNextStepLbl: Label 'Send the option under one name only.', Comment = 'is-IS=Sendu valkostinn aðeins undir einu heiti.';
        ScalarExpectedLbl: Label 'A text, number or true or false value.', Comment = 'is-IS=Texti, tala eða gildið true eða false.';
        ScalarNextStepLbl: Label 'Send one value for the option, or leave the option out.', Comment = 'is-IS=Sendu eitt gildi fyrir valkostinn eða slepptu honum.';
        ChoiceNextStepLbl: Label 'Send one of the expected values.', Comment = 'is-IS=Sendu eitt af væntu gildunum.';
        ParametersObjectErr: Label 'parameters must be an object.', Comment = 'is-IS=parameters verður að vera hlutur.';
        MissingBaseErr: Label 'No request page template is registered for report %1. Provide requestPageXml.', Comment = 'is-IS=Ekkert sniðmát beiðnisíðu er skráð fyrir skýrslu %1. Gefðu upp requestPageXml.';
        InvalidBaseErr: Label 'requestPageXml must contain ReportParameters for report %1 with unique option names.', Comment = 'is-IS=requestPageXml verður að innihalda ReportParameters fyrir skýrslu %1 með einkvæmum heitum valkosta.';
        UnknownParameterErr: Label 'Unknown request page parameter %1 on report %2.', Comment = 'is-IS=Óþekkt færibreyta beiðnisíðu %1 í skýrslu %2.';
        ScalarErr: Label 'Request page parameter %1 must be a non-null scalar value.', Comment = 'is-IS=Færibreyta beiðnisíðu %1 verður að vera einfalt gildi sem er ekki null.';
        DuplicateParameterErr: Label 'Request page option %1 is specified more than once on report %2.', Comment = 'is-IS=Valkostur beiðnisíðu %1 er tilgreindur oftar en einu sinni í skýrslu %2.';
        ChoiceErr: Label 'Request page parameter %1 must be one of: %2.', Comment = 'is-IS=Færibreyta beiðnisíðu %1 verður að vera eitt af: %2.';
}
