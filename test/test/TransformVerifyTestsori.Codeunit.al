namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.Globalization;
using System.TestLibraries.Utilities;

/// <summary>Transform Verify findings, source references.</summary>
codeunit 96469 "Transform Verify Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        Lib: Codeunit "Playbook Test Library ori";

    /// <summary>MissingTargetIsAFinding.</summary>
    [Test]
    procedure Scenario_AC43_MissingTargetIsAFinding()
    begin
        // Story #155, AC4.3 | Time: independent of Today/WorkDate | Risk: None
        AssertMappingFinding('', 'known', false, 'TransformTargetInvalid', '{"known":1}');
    end;

    /// <summary>UnknownSourceIsAFinding.</summary>
    [Test]
    procedure Scenario_AC43_UnknownSourceIsAFinding()
    begin
        // Story #155, AC4.3 | Time: independent of Today/WorkDate | Risk: None
        AssertMappingFinding('result', 'missing', false, 'TransformSourceUnknown', '{"known":1}');
    end;

    /// <summary>Malformed or absent input produces findings instead of aborting Verify.</summary>
    [Test]
    procedure Scenario_AC43_InvalidInputIsAFinding()
    begin
        // Story #155, AC4.3 | Time: independent of Today/WorkDate | Risk: None
        AssertMappingFinding('result', 'known', false, 'TransformSourceUnknown', '');
        AssertMappingFinding('result', 'known', false, 'TransformSourceUnknown', '{invalid');
    end;

    /// <summary>MessageTypeOnTransformIsAFinding.</summary>
    [Test]
    procedure Scenario_AC43_MessageTypeOnTransformIsAFinding()
    begin
        // Story #155, AC4.3 | Time: independent of Today/WorkDate | Risk: None
        AssertMappingFinding('result', 'known', true, 'TransformMessageType', '{"known":1}');
    end;

    /// <summary>A message type set on a Transform step is reported, can be cleared by validating the kind, and Verify is then clean.</summary>
    [Test]
    procedure Scenario_162_MessageTypeCanBeClearedOnTransform()
    var
        Step: Record "Playbook Step ori";
        Mapping: Record "Playbook Transform ori";
        Verify: Codeunit "Playbook Verify ori";
        Findings: JsonArray;
        Finding: JsonToken;
        NextStepToken: JsonToken;
        PlaybookCode: Code[20];
    begin
        // Issue #162, AC1-AC3 | Time: independent of Today/WorkDate | Risk: None
        PlaybookCode := NewCode();
        Lib.CreatePlaybook(PlaybookCode);
        Step."Playbook Code" := PlaybookCode;
        Step."Step No." := 10;
        Step.Validate("Step Kind", Step."Step Kind"::Transform);
        Step.SetRequestTemplate('{"known":1}');
        Step.Insert(true);
        Mapping."Playbook Code" := PlaybookCode;
        Mapping."Step No." := 10;
        Mapping."Line No." := 10000;
        Mapping."Target Path" := 'result';
        Mapping."Source Path" := 'known';
        Mapping.Insert(true);

        Step.Validate("Message Type", "Message Type ori"::"Data.Records.Get");
        Step.Modify(true);
        Verify.GetFindings(PlaybookCode, Findings);
        Assert.IsTrue(FindFinding(Findings, 'TransformMessageType', Finding), 'Expected TransformMessageType');
        Finding.AsObject().Get('nextStep', NextStepToken);
        if GlobalLanguage() = 1039 then
            Assert.IsTrue(NextStepToken.AsValue().AsText().Contains('skrefi 10'), 'The next step must name the step to clear, in Icelandic')
        else
            Assert.IsTrue(NextStepToken.AsValue().AsText().Contains('step 10'), 'The next step must name the step to clear');

        Step.Validate("Step Kind", Step."Step Kind"::Transform);
        Step.Modify(true);
        Step.Get(PlaybookCode, 10);
        Assert.AreEqual(0, Step."Message Type".AsInteger(), 'Message Type must be cleared');
        Clear(Findings);
        Verify.GetFindings(PlaybookCode, Findings);
        Assert.IsFalse(FindFinding(Findings, 'TransformMessageType', Finding), 'TransformMessageType must be gone');
        Lib.Cleanup(PlaybookCode);
    end;

    local procedure FindFinding(Findings: JsonArray; Expected: Text; var Found: JsonToken): Boolean
    var
        Finding: JsonToken;
        CodeToken: JsonToken;
    begin
        foreach Finding in Findings do begin
            Finding.AsObject().Get('code', CodeToken);
            if CodeToken.AsValue().AsText() = Expected then begin
                Found := Finding;
                exit(true);
            end;
        end;
        exit(false);
    end;

    /// <summary>The user can author a local Transform and its mapping through the playbook card.</summary>
    [Test]
    procedure Scenario_AC44_CardAuthorsTransformMapping()
    var
        Step: Record "Playbook Step ori";
        BifrostSetup: Record "Setup ori";
        Mapping: Record "Playbook Transform ori";
        Playbook: Record "Playbook ori";
        Card: TestPage "Playbook Card ori";
        PlaybookCode: Code[20];
        PreviousChatProvider: Enum "Chat Provider Type ori";
    begin
        // Story #155, AC4.4 | Time: independent of Today/WorkDate | Risk: None
        PlaybookCode := NewCode();
        Lib.CreatePlaybook(PlaybookCode);
        Playbook.Get(PlaybookCode);
        // This surface test does not exercise chat. Isolate the optional FactBox from
        // any provider left configured by another installed feature or test app.
        BifrostSetup.Get();
        PreviousChatProvider := BifrostSetup."Chat Provider Type";
        BifrostSetup."Chat Provider Type" := "Chat Provider Type ori"::None;
        BifrostSetup.Modify(true);
        Card.OpenEdit();
        Card.GoToRecord(Playbook);
        Card.Steps.New();
        Card.Steps."Step No.".SetValue(10);
        Card.Steps."Step Kind".SetValue("Playbook Step Kind ori"::Transform);
        Card.Steps.Description.SetValue('Local transform');
        Card.Steps.Next();
        Card.Close();
        Step.Get(PlaybookCode, 10);
        Card.OpenEdit();
        Card.GoToRecord(Playbook);
        Card.Steps.GoToRecord(Step);
        Card.Transforms.New();
        Card.Transforms."Target Path".SetValue('result');
        Card.Transforms.Operation.SetValue("Transform Operation ori"::Constant);
        Card.Transforms."Argument 1".SetValue('literal value');
        Card.Transforms.Next();
        Card.Close();
        Step.Get(PlaybookCode, 10);
        Assert.AreEqual(Step."Step Kind"::Transform, Step."Step Kind", 'Kind saved from user surface');
        Mapping.SetRange("Playbook Code", PlaybookCode);
        Mapping.SetRange("Step No.", 10);
        Assert.IsTrue(Mapping.FindFirst(), 'Mapping saved from user surface');
        Assert.AreEqual('literal value', Mapping."Argument 1", 'Argument retained');
        BifrostSetup.Get();
        BifrostSetup."Chat Provider Type" := PreviousChatProvider;
        BifrostSetup.Modify(true);
        Lib.Cleanup(PlaybookCode);
    end;

    local procedure AssertMappingFinding(Target: Text[250]; Source: Text[250]; HasMessage: Boolean; Expected: Text; InputTemplate: Text)
    var
        Step: Record "Playbook Step ori";
        Mapping: Record "Playbook Transform ori";
        Verify: Codeunit "Playbook Verify ori";
        Findings: JsonArray;
        Finding: JsonToken;
        CodeToken: JsonToken;
        Found: Boolean;
    begin
        Step."Playbook Code" := NewCode();
        Lib.CreatePlaybook(Step."Playbook Code");
        Step."Step No." := 10;
        Step."Step Kind" := Step."Step Kind"::Transform;
        if HasMessage then
            Step."Message Type" := "Message Type ori"::"Data.Records.Get";
        Step.SetRequestTemplate(InputTemplate);
        Step.Insert(true);
        Mapping."Playbook Code" := Step."Playbook Code";
        Mapping."Step No." := 10;
        Mapping."Line No." := 10000;
        Mapping."Target Path" := Target;
        Mapping."Source Path" := Source;
        Mapping.Insert(true);
        Verify.GetFindings(Step."Playbook Code", Findings);
        foreach Finding in Findings do begin
            Finding.AsObject().Get('code', CodeToken);
            Found := Found or (CodeToken.AsValue().AsText() = Expected);
        end;
        Assert.IsTrue(Found, 'Expected finding ' + Expected);
        Lib.Cleanup(Step."Playbook Code");
    end;

    local procedure NewCode(): Code[20]
    begin
        exit(CopyStr('T' + DelChr(Format(CreateGuid(), 0, 4), '=', '{}-'), 1, 20));
    end;

    [Test]
    procedure Scenario_428_AC6_VerifyFindsEachError()
    begin
        AssertOperands("Transform Operation ori"::Add, 'a', '', '', 'TransformArgumentMissing');
        AssertOperands("Transform Operation ori"::Multiply, 'a', '0,5', '', 'TransformArgumentInvalid');
        AssertOperands("Transform Operation ori"::Subtract, 'a', 'nothing', '', 'TransformSourceUnknown');
        AssertOperands("Transform Operation ori"::Round, 'a', '', '', 'TransformPrecisionInvalid');
        AssertOperands("Transform Operation ori"::Round, 'a', '0', '', 'TransformPrecisionInvalid');
        AssertOperands("Transform Operation ori"::Round, 'a', '1', 'x', 'TransformDirectionInvalid');
        AssertOperands("Transform Operation ori"::Sum, 'list', '', '', 'TransformArgumentMissing');
        AssertOperands("Transform Operation ori"::Sum, 'a', 'v', '', 'TransformNotAList');
        AssertOperands("Transform Operation ori"::Count, '@_sys', '', '', 'TransformNotAList');
        AssertOperands("Transform Operation ori"::Count, '5', '', '', 'TransformNotAList');
        AssertOperands("Transform Operation ori"::Count, '', '', '', 'TransformArgumentMissing');
        AssertOperands("Transform Operation ori"::"Join Lists", 'list', '', '', 'TransformArgumentMissing');
        AssertOperands("Transform Operation ori"::"Join Lists", 'list', 'list', '[1]', 'TransformNotAList');
        AssertOperands("Transform Operation ori"::Add, '@_row.r', '1', '', 'TransformSourceUnknown');
        AssertOperands("Transform Operation ori"::Add, '@_row.later', '1', '', 'TransformSourceUnknown');
        AssertOperands("Transform Operation ori"::Default, 'gone', '@_row.r', '', 'TransformSourceUnknown');
        AssertOperands("Transform Operation ori"::Default, '@_bad.x', '', '', 'TransformSourceUnknown');
    end;

    [Test]
    procedure Scenario_428_AC6_VerifyAcceptsValidMappings()
    begin
        AssertOperands("Transform Operation ori"::Add, 'a', '0.5', '', '');
        AssertOperands("Transform Operation ori"::Round, 'a', '0.01', '>', '');
        AssertOperands("Transform Operation ori"::Sum, 'list', 'v', '', '');
        AssertOperands("Transform Operation ori"::Count, 'ref', '', '', '');
        AssertOperands("Transform Operation ori"::"Join Lists", 'list', 'list', 'ref', '');
        AssertOperands("Transform Operation ori"::Default, 'gone', '', '', '');
    end;

    [Test]
    procedure Scenario_428_AC6_VerifyRowReferenceProducers()
    begin
        AssertTwoMappings("Transform Operation ori"::Copy, '@_row.first', '');
        AssertTwoMappings("Transform Operation ori"::Copy, '@_row.first.child', '');
        AssertTwoMappings("Transform Operation ori"::Copy, '@_row.first[0]', '');
        AssertTwoMappings("Transform Operation ori"::Constant, '@_row.first', '');
        AssertTwoMappings("Transform Operation ori"::Constant, '@_row.first.child', 'TransformSourceUnknown');
    end;

    /// <summary>Rejects malformed selectors while preserving workspace iteration references.</summary>
    [Test]
    procedure Scenario_428_AC6_MalformedSelectorsRefused()
    var
        Step: Record "Playbook Step ori";
        Selector: Text;
        Selectors: List of [Text];
    begin
        Selectors.Add('[x]');
        Selectors.Add('[-1]');
        Selectors.Add('[]');
        Selectors.Add('[0');
        Selectors.Add('[0][1]');
        Selectors.Add('[@_iter]');
        foreach Selector in Selectors do begin
            NewStep(Step);
            AddOperands(Step, 10000, 'first', 'list', "Transform Operation ori"::Copy, '', '');
            AddOperands(Step, 20000, 'r', CopyStr('@_row.first' + Selector, 1, 250), "Transform Operation ori"::Default, 'FALLBACK', '');
            AssertStepFindings(Step, 'TransformSourceUnknown');
            AssertOperands("Transform Operation ori"::Default, CopyStr('gone' + Selector, 1, 250), 'FALLBACK', '', 'TransformSourceUnknown');
            AssertOperands("Transform Operation ori"::Add, 'a', CopyStr('@_initial.values' + Selector, 1, 250), '',
                InvalidWorkspaceSelectorFinding(Selector));
            AssertTwoMappings("Transform Operation ori"::Copy, CopyStr('@_row.first' + Selector, 1, 250), 'TransformSourceUnknown');
            NewStep(Step);
            AddOperands(Step, 10000, 'first', 'list', "Transform Operation ori"::Copy, '', '');
            AddOperands(Step, 20000, 'r', 'gone', "Transform Operation ori"::Default, CopyStr('@_row.first' + Selector, 1, 250), '');
            AssertStepFindings(Step, 'TransformSourceUnknown');
        end;
    end;

    local procedure InvalidWorkspaceSelectorFinding(Selector: Text): Text
    begin
        if Selector = '[@_iter]' then
            exit('');
        exit('TransformSourceUnknown');
    end;

    [Test]
    procedure Scenario_428_AC5_PageRefusesInvalidRoundArguments()
    var
        Transforms: TestPage "Playbook Transforms ori";
    begin
        Transforms.OpenNew();
        Transforms.Operation.SetValue("Transform Operation ori"::Round);
        asserterror Transforms."Argument 1".SetValue('0');
        Assert.ExpectedErrorCode('TestValidation');
        asserterror Transforms."Argument 2".SetValue('up');
        Assert.ExpectedErrorCode('TestValidation');
        Transforms."Argument 1".SetValue('0.01');
        Transforms."Argument 2".SetValue('>');
        Assert.AreEqual('>', Transforms."Argument 2".Value(), 'A valid direction is kept');
    end;

    [Test]
    procedure Scenario_431_Rule6_VerifyChecksXmlOperations()
    begin
        AssertOperands("Transform Operation ori"::"Parse XML", 'a', '', '', '');
        AssertOperands("Transform Operation ori"::"Parse XML", '@_initial.xml', 'Invoice.InvoiceLine, Invoice.TaxTotal', 'RemovePrefixes', '');
        AssertOperands("Transform Operation ori"::"Parse XML", 'a', 'cac:Invoice.cbc:ID.x', '', '');
        AssertOperands("Transform Operation ori"::"Parse XML", 'a', 'Invoice', '', 'TransformListPathInvalid');
        AssertOperands("Transform Operation ori"::"Parse XML", 'a', 'Invoice..Line', '', 'TransformListPathInvalid');
        AssertOperands("Transform Operation ori"::"Parse XML", 'a', 'Invoice.Line,', '', 'TransformListPathInvalid');
        AssertOperands("Transform Operation ori"::"Parse XML", 'a', 'Invoice.Line[0]', '', 'TransformListPathInvalid');
        AssertOperands("Transform Operation ori"::"Parse XML", 'a', '@10.Line', '', 'TransformListPathInvalid');
        AssertOperands("Transform Operation ori"::"Parse XML", 'a', 'Invoice._attr', '', 'TransformListPathInvalid');
        AssertOperands("Transform Operation ori"::"Parse XML", 'a', '', 'RemovePrefix', 'TransformArgumentInvalid');
        AssertOperands("Transform Operation ori"::"Parse XML", 'gone', '', '', 'TransformSourceUnknown');
        AssertOperands("Transform Operation ori"::"Parse XML", '', '', '', 'TransformSourceUnknown');
        AssertOperands("Transform Operation ori"::"Write XML", 'list', 'Invoice', '', '');
        AssertOperands("Transform Operation ori"::"Write XML", 'a', 'p:Invoice', '', '');
        AssertOperands("Transform Operation ori"::"Write XML", 'a', '', '', 'TransformArgumentMissing');
        AssertOperands("Transform Operation ori"::"Write XML", 'a', '1 a', '', 'TransformArgumentInvalid');
        AssertOperands("Transform Operation ori"::"Write XML", 'a', '_text', '', 'TransformArgumentInvalid');
        AssertOperands("Transform Operation ori"::"Write XML", 'a', 'Invoice', 'RemovePrefixes', 'TransformArgumentInvalid');
        AssertOperands("Transform Operation ori"::"Write XML", 'a[x]', 'Invoice', '', 'TransformSourceUnknown');
        // A parsed document has children, written XML is a text.
        AssertChildReference("Transform Operation ori"::"Parse XML", '', '');
        AssertChildReference("Transform Operation ori"::"Write XML", 'Invoice', 'TransformSourceUnknown');
    end;

    [Test]
    procedure Scenario_431_AC4_VerifyFindingIsLocalized()
    var
        Step: Record "Playbook Step ori";
        TransformVerify: Codeunit "Playbook Transform Verify ori";
        Findings: JsonArray;
        FindingsText: Text;
    begin
        NewStep(Step);
        AddOperands(Step, 10000, 'r', 'a', "Transform Operation ori"::"Write XML", '', '');
        TransformVerify.CheckStep(Step, Findings);
        Findings.WriteTo(FindingsText);
        if GlobalLanguage() = 1039 then
            Assert.IsTrue(FindingsText.Contains('Markslóð umbreytingar r: ritun XML þarf heiti ystu einingarinnar í viðfangi 1, til dæmis Invoice.'), FindingsText)
        else
            Assert.IsTrue(FindingsText.Contains('Transform target r: Write XML needs the name of the outer element in Argument 1, for example Invoice.'), FindingsText);
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_431_ArgumentLongerThanTheFieldIsRefused()
    var
        Transforms: TestPage "Playbook Transforms ori";
    begin
        Transforms.OpenNew();
        Transforms.Operation.SetValue("Transform Operation ori"::"Parse XML");
        asserterror Transforms."Argument 1".SetValue('Invoice.' + PadStr('', 250, 'x'));
        Assert.ExpectedErrorCode('TestValidation');
        Transforms."Argument 1".SetValue('Invoice.InvoiceLine');
        Transforms."Argument 2".SetValue('RemovePrefixes');
        Assert.AreEqual('RemovePrefixes', Transforms."Argument 2".Value(), 'The option is kept');
    end;

    local procedure AssertChildReference(Operation: Enum "Transform Operation ori"; Argument1: Text[250]; Expected: Text)
    var
        Step: Record "Playbook Step ori";
    begin
        NewStep(Step);
        AddOperands(Step, 10000, 'first', 'a', Operation, Argument1, '');
        AddOperands(Step, 20000, 'second', '@_row.first.Invoice', "Transform Operation ori"::Copy, '', '');
        AssertStepFindings(Step, Expected);
    end;

    [Test]
    procedure Scenario_445_AC5_VerifyFindsFormatAndLocale()
    var
        FormatText: Text;
    begin
        AssertOperands("Transform Operation ori"::"Format Number", 'a', '#,##0.00', 'is-IS', '');
        AssertOperands("Transform Operation ori"::"Format Number", 'a', '0.00', '@_initial.locale', '');
        AssertOperands("Transform Operation ori"::"Format Date", 'a', 'dd.MM.yyyy HH:mm', '', '');
        foreach FormatText in '|abc|N|{0}|0"x|@10.f|<Precision,2:2><Standard Format,0>'.Split('|') do
            AssertOperands("Transform Operation ori"::"Format Number", 'a', CopyStr(FormatText, 1, 250), '', 'TransformFormatInvalid');
        foreach FormatText in '|foo|d|yyyy K|"dd"|fffffffff|<Day,2>.<Month,2>.<Year4>'.Split('|') do
            AssertOperands("Transform Operation ori"::"Format Date", 'a', CopyStr(FormatText, 1, 250), '', 'TransformFormatInvalid');
        AssertOperands("Transform Operation ori"::"Format Date", 'a', '<Day,2>.<Month,2>.<Year4>', '', 'TransformFormatInvalid', 'dd.MM.yyyy');
        foreach FormatText in 'xx-YY|ISL|is|locale.path'.Split('|') do
            AssertOperands("Transform Operation ori"::"Format Number", 'a', '0.00', CopyStr(FormatText, 1, 250), 'TransformLocaleInvalid');
        AssertOperands("Transform Operation ori"::"Format Number", 'a', '0.00', '@_row.later', 'TransformSourceUnknown');
        AssertOperands("Transform Operation ori"::"Format Number", 'missing', '0.00', '', 'TransformSourceUnknown');
    end;

    [Test]
    procedure Scenario_445_AC5_VerifyReturnsSamples()
    var
        Step: Record "Playbook Step ori";
        LaterStep: Record "Playbook Step ori";
        Answer: JsonObject;
        Expected: Text;
    begin
        // A disabled step is included; lines with a finding and other operations have no sample.
        NewStep(Step);
        AddOperands(Step, 30000, 'time', 'ref', "Transform Operation ori"::"Format Date", 'dd.MM.yyyy HH:mm', '');
        AddOperands(Step, 10000, 'total', 'a', "Transform Operation ori"::"Format Number", '#,##0.00', 'is-IS');
        AddOperands(Step, 20000, 'bad', 'a', "Transform Operation ori"::"Format Number", 'abc', '');
        AddOperands(Step, 40000, 'copy', 'a', "Transform Operation ori"::Copy, '', '');
        LaterStep := Step;
        LaterStep."Step No." := 20;
        LaterStep.Disabled := true;
        LaterStep.Insert(true);
        AddOperands(LaterStep, 10000, 'day', 'ref', "Transform Operation ori"::"Format Date", 'd. MMMM', '@_initial.locale');
        Answer := RunVerify(Step."Playbook Code");
        Expected := '[{"stepNo":10,"lineNo":10000,"targetPath":"total","operation":"Format Number","format":"#,##0.00","locale":"is-IS","sample":"1.234.567,89","neutralLocale":false},' +
            '{"stepNo":10,"lineNo":30000,"targetPath":"time","operation":"Format Date","format":"dd.MM.yyyy HH:mm","locale":"","sample":"28.02.2026 13:05","neutralLocale":false},' +
            '{"stepNo":20,"lineNo":10000,"targetPath":"day","operation":"Format Date","format":"d. MMMM","locale":"@_initial.locale","sample":"28. February","neutralLocale":true}]';
        Assert.AreEqual(Expected, JsonText(Answer, 'formatSamples'), 'Samples by step and line');
        Assert.AreEqual('1', JsonText(Answer, 'errorCount'), 'Only the bad line counts');
        Lib.Cleanup(Step."Playbook Code");

        NewStep(Step);
        AddOperands(Step, 10000, 'copy', 'a', "Transform Operation ori"::Copy, '', '');
        Answer := RunVerify(Step."Playbook Code");
        Assert.AreEqual('[]', JsonText(Answer, 'formatSamples'), 'Empty without a format line');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    [HandlerFunctions('ChooseCultureHandler')]
    procedure Scenario_445_AC6_LookupStoresTheCulture()
    var
        Step: Record "Playbook Step ori";
        Mapping: Record "Playbook Transform ori";
        Transforms: TestPage "Playbook Transforms ori";
    begin
        NewStep(Step);
        AddOperands(Step, 10000, 'r', 'a', "Transform Operation ori"::"Format Number", '0.00', '');
        Mapping.Get(Step."Playbook Code", Step."Step No.", 10000);
        Transforms.OpenEdit();
        Transforms.GoToRecord(Mapping);
        Transforms."Argument 2".Lookup();
        Transforms.Close();
        Mapping.Get(Step."Playbook Code", Step."Step No.", 10000);
        Assert.AreEqual('da-DK', Mapping."Argument 2", 'The chosen culture is stored on the line');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    [HandlerFunctions('CancelCultureHandler')]
    procedure Scenario_445_AC6_CancelledLookupKeepsTheField()
    var
        Step: Record "Playbook Step ori";
        Mapping: Record "Playbook Transform ori";
        Transforms: TestPage "Playbook Transforms ori";
    begin
        NewStep(Step);
        AddOperands(Step, 10000, 'empty', 'a', "Transform Operation ori"::"Format Date", 'dd.MM', '');
        AddOperands(Step, 20000, 'stored', 'a', "Transform Operation ori"::"Format Date", 'dd.MM', 'da-DK');
        Transforms.OpenEdit();
        Mapping.Get(Step."Playbook Code", Step."Step No.", 10000);
        Transforms.GoToRecord(Mapping);
        Transforms."Argument 2".Lookup();
        Mapping.Get(Step."Playbook Code", Step."Step No.", 20000);
        Transforms.GoToRecord(Mapping);
        Transforms."Argument 2".Lookup();
        Transforms.Close();
        Mapping.Get(Step."Playbook Code", Step."Step No.", 10000);
        Assert.AreEqual('', Mapping."Argument 2", 'Cancel leaves an empty field empty');
        Mapping.Get(Step."Playbook Code", Step."Step No.", 20000);
        Assert.AreEqual('da-DK', Mapping."Argument 2", 'Cancel keeps the stored culture');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_445_AC6_PageChecksFormatAndCulture()
    var
        Transforms: TestPage "Playbook Transforms ori";
    begin
        Transforms.OpenNew();
        Transforms.Operation.SetValue("Transform Operation ori"::"Format Number");
        asserterror Transforms."Argument 1".SetValue('<Precision,2:2>');
        Assert.ExpectedErrorCode('TestValidation');
        asserterror Transforms."Argument 2".SetValue('ISL');
        Assert.ExpectedErrorCode('TestValidation');
        asserterror Transforms."Argument 2".SetValue('xx-YY');
        Assert.ExpectedErrorCode('TestValidation');
        Transforms."Argument 1".SetValue('0.00');
        Transforms."Argument 2".SetValue('@_row.locale');
        Assert.AreEqual('@_row.locale', Transforms."Argument 2".Value(), 'A reference is left to Verify');
        // The lookup belongs to the two format operations: no page opens here.
        Transforms."Argument 2".SetValue('');
        Transforms.Operation.SetValue("Transform Operation ori"::Copy);
        Transforms."Argument 2".Lookup();
        Assert.AreEqual('', Transforms."Argument 2".Value(), 'No lookup for other operations');
    end;

    [Test]
    procedure Scenario_445_EveryListedCultureIsAccepted()
    var
        WindowsLanguage: Record "Windows Language";
        TransformFormat: Codeunit "Transform Format ori";
        Culture: Text;
        Reason: Text;
        Refused: Text;
    begin
        WindowsLanguage.SetFilter("Language Tag", '<>%1', '');
        WindowsLanguage.FindSet();
        repeat
            if not TransformFormat.FindCulture(WindowsLanguage."Language Tag", Culture, Reason) then
                Refused += WindowsLanguage."Language Tag" + ' ';
        until WindowsLanguage.Next() = 0;
        Assert.AreEqual('', Refused, 'What the lookup offers is accepted');
    end;

    [Test]
    procedure Scenario_445_AC5b_HelpAndCaption()
    var
        Help: Codeunit "Help ori";
        Overview: Text;
    begin
        if GlobalLanguage() = 1039 then
            Assert.AreEqual('Sníða tölu', Format("Transform Operation ori"::"Format Number"), 'Translated caption')
        else
            Assert.AreEqual('Format Number', Format("Transform Operation ori"::"Format Number"), 'Caption');
        Overview := Help.GetOverview();
        Assert.IsTrue(Overview.Contains('The format is a .NET format string, such as `0.00` or `dd.MM.yyyy`. It is not a Business Central format such as `<Day,2>.<Month,2>.<Year4>`. The culture is a .NET culture name, such as `is-IS`.'), 'Help says it first and plainly');
    end;

    [Test]
    procedure Scenario_445_DeleteDisabledKeepsAReferencedCultureStep()
    var
        Playbook: Record "Playbook ori";
        Step: Record "Playbook Step ori";
        LaterStep: Record "Playbook Step ori";
        Mapping: Record "Playbook Transform ori";
        ErrorText: Text;
    begin
        NewStep(Step);
        AddOperands(Step, 10000, 'locale', 'a', "Transform Operation ori"::Copy, '', '');
        LaterStep := Step;
        LaterStep."Step No." := 20;
        LaterStep.Insert(true);
        AddOperands(LaterStep, 10000, 'text', 'a', "Transform Operation ori"::"Format Number", '0.00', '@10.locale');
        Step.Disabled := true;
        Step.Modify(true);
        Playbook.Get(Step."Playbook Code");
        // Persist the fixture: the expected error rolls the transaction back.
        Commit();
        asserterror Playbook.DeleteDisabledSteps();
        ErrorText := GetLastErrorText();
        Assert.IsTrue(ErrorText.Contains(Mapping.FieldCaption("Argument 2")), 'The culture reference is named: ' + ErrorText);
        Assert.IsTrue(Step.Get(Step."Playbook Code", 10), 'The step is kept');
        Lib.Cleanup(Step."Playbook Code");
        Commit();
    end;

    [ModalPageHandler]
    procedure ChooseCultureHandler(var Cultures: TestPage "Transform Cultures ori")
    begin
        Cultures.Filter.SetFilter("Language Tag", 'da-DK');
        Cultures.First();
        Cultures.OK().Invoke();
    end;

    [ModalPageHandler]
    procedure CancelCultureHandler(var Cultures: TestPage "Transform Cultures ori")
    begin
        Assert.AreNotEqual('', Cultures."Language Tag".Value(), 'Opens on a culture');
        Cultures.Cancel().Invoke();
    end;

    /// <summary>Story #429 + #445 integration: all four operations execute and verify in one step.</summary>
    [Test]
    procedure Scenario_429_AC1_LookupFilterAndFormatsShareStep()
    var
        Step: Record "Playbook Step ori";
        Executor: Codeunit "Playbook Transform Exec ori";
        Input: JsonObject;
        Output: JsonObject;
        Answer: JsonObject;
        Token: JsonToken;
        Samples: JsonToken;
        Response: Text;
        ErrorText: Text;
    begin
        // Fixed synthetic values, independent of session language and WorkDate.
        NewStep(Step);
        Step.SetRequestTemplate('{"key":"A","list":[{"k":"A","v":12.5}],"date":"2026-02-28"}');
        Step.Modify(true);
        AddLookup(Step, 10000, 'key', 'list', 'k', 'v');
        AddOperands(Step, 20000, 'filter', 'list', "Transform Operation ori"::"Filter Text", 'k', '');
        AddOperands(Step, 30000, 'numberText', '@_row.r', "Transform Operation ori"::"Format Number", '0.00', '');
        AddOperands(Step, 40000, 'dateText', 'date', "Transform Operation ori"::"Format Date", 'dd.MM.yyyy', '');

        Answer := RunVerify(Step."Playbook Code");
        Assert.AreEqual('0', JsonText(Answer, 'errorCount'), 'All four operations verify together, including Argument 3');
        Assert.IsTrue(Answer.Get('formatSamples', Samples), 'Format samples remain available');
        Assert.AreEqual(2, Samples.AsArray().Count(), 'Both format lines have samples');
        Input.ReadFrom('{"key":"A","list":[{"k":"A","v":12.5}],"date":"2026-02-28"}');
        Assert.IsTrue(Executor.Execute(Step, Input, Response, ErrorText), ErrorText);
        Output.ReadFrom(Response);
        Output.Get('r', Token);
        Assert.AreEqual(12.5, Token.AsValue().AsDecimal(), 'Lookup preserves the numeric token');
        Output.Get('filter', Token);
        Assert.AreEqual('''A''&?', Token.AsValue().AsText(), 'Filter Text preserves its literal selection');
        Output.Get('numberText', Token);
        Assert.AreEqual('12.50', Token.AsValue().AsText(), 'Format Number consumes the Lookup result');
        Output.Get('dateText', Token);
        Assert.AreEqual('28.02.2026', Token.AsValue().AsText(), 'Format Date preserves its format');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_464_AC6_VerifyFindsEachError()
    var
        Step: Record "Playbook Step ori";
        Mapping: Record "Playbook Transform ori";
    begin
        // Story #464, AC6 | Time: independent of Today/WorkDate
        AssertOperands("Transform Operation ori"::Divide, 'a', '', '0.01', 'TransformArgumentMissing');
        AssertOperands("Transform Operation ori"::Divide, 'a', '0,5', '0.01', 'TransformArgumentInvalid');
        AssertOperands("Transform Operation ori"::Divide, 'a', '0', '0.01', 'TransformArgumentInvalid');
        AssertOperands("Transform Operation ori"::Divide, 'a', '0.0', '0.01', 'TransformArgumentInvalid');
        AssertOperands("Transform Operation ori"::Divide, 'a', '-0', '0.01', 'TransformArgumentInvalid');
        AssertOperands("Transform Operation ori"::Divide, 'a', '3', '', 'TransformPrecisionInvalid');
        AssertOperands("Transform Operation ori"::Divide, 'a', '3', '0', 'TransformPrecisionInvalid');
        AssertOperands("Transform Operation ori"::Divide, 'a', '3', 'x', 'TransformPrecisionInvalid');
        AssertOperands("Transform Operation ori"::Divide, 'a', 'gone', '0.01', 'TransformSourceUnknown');
        AssertOperands("Transform Operation ori"::Divide, 'a', '@_row.later', '0.01', 'TransformSourceUnknown');
        AssertOperands("Transform Operation ori"::Divide, 'gone', '3', '0.01', 'TransformSourceUnknown');
        AssertOperands("Transform Operation ori"::Min, 'a', '', '', 'TransformArgumentMissing');
        AssertOperands("Transform Operation ori"::Max, 'a', '', '', 'TransformArgumentMissing');
        AssertOperands("Transform Operation ori"::Min, 'a', '1.2.3', '', 'TransformArgumentInvalid');
        AssertOperands("Transform Operation ori"::Max, 'a', 'gone', '', 'TransformSourceUnknown');
        AssertOperands("Transform Operation ori"::Absolute, '', '', '', 'TransformSourceUnknown');
        AssertOperands("Transform Operation ori"::Absolute, 'gone', '', '', 'TransformSourceUnknown');
        AssertOperands("Transform Operation ori"::"Calculate Date", 'a', '', '', 'TransformArgumentMissing');
        AssertOperands("Transform Operation ori"::"Calculate Date", 'a', '-7V', '', 'TransformDateFormulaInvalid');
        AssertOperands("Transform Operation ori"::"Calculate Date", 'a', '-7d', '', 'TransformDateFormulaInvalid');
        AssertOperands("Transform Operation ori"::"Calculate Date", 'a', 'a', '', 'TransformDateFormulaInvalid');
        AssertOperands("Transform Operation ori"::"Calculate Date", 'a', '@_row.later', '', 'TransformSourceUnknown');
        AssertOperands("Transform Operation ori"::"Calculate Date", 'gone', '-7D', '', 'TransformSourceUnknown');
        AssertOperands("Transform Operation ori"::"Days Between", 'a', '', '', 'TransformArgumentMissing');
        AssertOperands("Transform Operation ori"::"Days Between", 'a', '2026-02-30', '', 'TransformArgumentInvalid');
        AssertOperands("Transform Operation ori"::"Days Between", 'a', 'gone', '', 'TransformSourceUnknown');
        AssertOperands("Transform Operation ori"::"Days Between", 'a', '@_row.later', '', 'TransformSourceUnknown');
        NewStep(Step);
        AddOperands(Step, 10000, 'r', 'a', "Transform Operation ori"::Divide, '3', '0.01');
        Mapping.Get(Step."Playbook Code", 10, 10000);
        Mapping."Argument 3" := 'up';
        Mapping.Modify(true);
        AssertStepFindings(Step, 'TransformDirectionInvalid');
        // A number and a date have no children.
        AssertTwoMappings("Transform Operation ori"::Absolute, '@_row.first.child', 'TransformSourceUnknown');
    end;

    [Test]
    procedure Scenario_464_AC6_VerifyAcceptsValidMappings()
    begin
        AssertOperands("Transform Operation ori"::Divide, 'a', '3', '0.00001', '');
        AssertOperands("Transform Operation ori"::Divide, 'a', 'a', '1', '');
        AssertOperands("Transform Operation ori"::Divide, 'a', '@_initial.base', '0.01', '');
        AssertOperands("Transform Operation ori"::Min, 'a', '0', '', '');
        AssertOperands("Transform Operation ori"::Max, 'a', '-1.5', '', '');
        AssertOperands("Transform Operation ori"::Absolute, 'a', '', '', '');
        AssertOperands("Transform Operation ori"::"Calculate Date", '@_sys.today', '-7D', '', '');
        AssertOperands("Transform Operation ori"::"Calculate Date", 'a', '<CM+10D>', '', '');
        AssertOperands("Transform Operation ori"::"Calculate Date", 'a', '@_initial.formula', '', '');
        AssertOperands("Transform Operation ori"::"Days Between", 'a', '2026-12-23', '', '');
        AssertOperands("Transform Operation ori"::"Days Between", 'a', '@_sys.workDate', '', '');
        AssertOperands("Transform Operation ori"::"Days Between", 'a', 'a', '', '');
    end;

    [Test]
    procedure Scenario_464_AC6_FindingsAreLocalized()
    begin
        if GlobalLanguage() = 1039 then begin
            AssertOperands("Transform Operation ori"::Divide, 'a', '0', '0.01', 'TransformArgumentInvalid', 'Markslóð umbreytingar r: deilirinn er núll.');
            AssertOperands("Transform Operation ori"::"Calculate Date", 'a', '', '', 'TransformArgumentMissing', 'dagsetningarregluna í viðfangi 1 vantar');
        end else begin
            AssertOperands("Transform Operation ori"::Divide, 'a', '0', '0.01', 'TransformArgumentInvalid', 'Transform target r: the divisor is zero.');
            AssertOperands("Transform Operation ori"::"Calculate Date", 'a', '', '', 'TransformArgumentMissing', 'the date formula in Argument 1 is missing');
        end;
    end;

    [Test]
    procedure Scenario_464_AC7_PageValidatesTheArguments()
    var
        Transforms: TestPage "Playbook Transforms ori";
    begin
        Transforms.OpenNew();
        Transforms.Operation.SetValue("Transform Operation ori"::Divide);
        asserterror Transforms."Argument 1".SetValue('0');
        Assert.ExpectedErrorCode('TestValidation');
        asserterror Transforms."Argument 1".SetValue('0,5');
        Assert.ExpectedErrorCode('TestValidation');
        asserterror Transforms."Argument 2".SetValue('0');
        Assert.ExpectedErrorCode('TestValidation');
        asserterror Transforms."Argument 2".SetValue('b');
        Assert.ExpectedErrorCode('TestValidation');
        asserterror Transforms."Argument 3".SetValue('up');
        Assert.ExpectedErrorCode('TestValidation');
        Transforms."Argument 1".SetValue('3');
        Transforms."Argument 2".SetValue('0.00001');
        Transforms."Argument 3".SetValue('>');
        Assert.AreEqual('>', Transforms."Argument 3".Value(), 'A valid direction is kept');
        Transforms."Argument 1".SetValue('@10.base');
        Assert.AreEqual('@10.base', Transforms."Argument 1".Value(), 'A reference is kept');
        Transforms."Argument 1".SetValue('');
        // Empty the line first: arguments of the old operation are judged by the new one.
        Transforms."Argument 2".SetValue('');
        Transforms."Argument 3".SetValue('');
        Transforms.Operation.SetValue("Transform Operation ori"::Min);
        asserterror Transforms."Argument 1".SetValue('0,5');
        Assert.ExpectedErrorCode('TestValidation');
        Transforms."Argument 1".SetValue('0');
        Transforms."Argument 1".SetValue('');
        Transforms.Operation.SetValue("Transform Operation ori"::"Calculate Date");
        asserterror Transforms."Argument 1".SetValue('-7V');
        Assert.ExpectedErrorCode('TestValidation');
        Transforms."Argument 1".SetValue('-7D');
        Assert.AreEqual('-7D', Transforms."Argument 1".Value(), 'A valid formula is kept');
        Transforms."Argument 1".SetValue('');
        Transforms.Operation.SetValue("Transform Operation ori"::"Days Between");
        asserterror Transforms."Argument 1".SetValue('2026-02-30');
        Assert.ExpectedErrorCode('TestValidation');
        Transforms."Argument 1".SetValue('2026-02-28');
        Assert.AreEqual('2026-02-28', Transforms."Argument 1".Value(), 'A valid date is kept');
    end;

    [Test]
    procedure Scenario_464_DeleteDisabledKeepsAStepReferencedInArgument1()
    var
        Playbook: Record "Playbook ori";
        Step: Record "Playbook Step ori";
        LaterStep: Record "Playbook Step ori";
        Mapping: Record "Playbook Transform ori";
        ErrorText: Text;
    begin
        // Clarification 7
        NewStep(Step);
        AddOperands(Step, 10000, 'base', 'a', "Transform Operation ori"::Copy, '', '');
        LaterStep := Step;
        LaterStep."Step No." := 20;
        LaterStep.Insert(true);
        AddOperands(LaterStep, 10000, 'r', 'a', "Transform Operation ori"::Divide, '@10.base', '0.01');
        AddOperands(LaterStep, 20000, 'text', 'a', "Transform Operation ori"::Default, 'see @10.base', '');
        Step.Disabled := true;
        Step.Modify(true);
        Playbook.Get(Step."Playbook Code");
        // Persist the fixture: the expected error rolls the transaction back.
        Commit();
        asserterror Playbook.DeleteDisabledSteps();
        ErrorText := GetLastErrorText();
        Assert.IsTrue(ErrorText.Contains('10000 ' + Mapping.FieldCaption("Argument 1")), 'The reference is named: ' + ErrorText);
        Assert.IsFalse(ErrorText.Contains('20000 '), 'Literal text is not a reference: ' + ErrorText);
        Assert.IsTrue(Step.Get(Step."Playbook Code", 10), 'The step is kept');
        Lib.Cleanup(Step."Playbook Code");
        Commit();
    end;

    [Test]
    procedure Scenario_464_AC8_HelpHoldsTheExamplesAndLimits()
    var
        Help: Codeunit "Help ori";
        Overview: Text;
    begin
        Overview := Help.GetOverview();
        Assert.IsTrue(Overview.Contains('| percent | @_row.scaled | Divide | base | 0.00001 | 33.33333 |'), 'Percentage');
        Assert.IsTrue(Overview.Contains('Multiply first, then divide.'), 'Order of the percentage');
        Assert.IsTrue(Overview.Contains('| from | @_sys.today | Calculate Date | -7D | 2026-12-16 |'), 'Seven days back');
        Assert.IsTrue(Overview.Contains('Iceland.Holidays.IsHoliday'), 'Holidays');
        Assert.IsTrue(Overview.Contains('Power, root, logarithm, trigonometry and formulas in text are not included.'), 'Not included');
        Assert.IsFalse(Overview.Contains('There is no division'), 'The old limit is gone');
    end;

    [Test]
    procedure Scenario_465_AC7_VerifyFindsEachError()
    var
        Operation: Enum "Transform Operation ori";
        Operations: List of [Enum "Transform Operation ori"];
    begin
        // Story #465, AC7 | Time: independent of Today/WorkDate
        AssertOperands("Transform Operation ori"::Substring, 'a', '', '', 'TransformArgumentMissing');
        AssertOperands("Transform Operation ori"::Substring, 'a', '0', '', 'TransformArgumentInvalid');
        AssertOperands("Transform Operation ori"::Substring, 'a', '-1', '', 'TransformArgumentInvalid');
        AssertOperands("Transform Operation ori"::Substring, 'a', '1.5', '', 'TransformArgumentInvalid');
        AssertOperands("Transform Operation ori"::Substring, 'a', '@_row.a', '', 'TransformArgumentInvalid');
        AssertOperands("Transform Operation ori"::Substring, 'a', '1', '0', 'TransformArgumentInvalid');
        AssertOperands("Transform Operation ori"::Substring, 'a', '1', 'x', 'TransformArgumentInvalid');
        Operations.Add("Transform Operation ori"::"Regex Replace");
        Operations.Add("Transform Operation ori"::"Regex Extract");
        Operations.Add("Transform Operation ori"::"Regex Is Match");
        foreach Operation in Operations do begin
            AssertOperands(Operation, 'a', '', '', 'TransformArgumentMissing');
            AssertOperands(Operation, 'a', '(x', '', 'TransformPatternInvalid');
            AssertOperands(Operation, 'a', '@_initial.pattern', '', 'TransformPatternInvalid');
            AssertOperands(Operation, 'gone', 'x', '', 'TransformSourceUnknown');
            AssertOperands(Operation, '', 'x', '', 'TransformSourceUnknown');
        end;
        AssertOperands("Transform Operation ori"::"Regex Extract", 'a', '(x)', '2', 'TransformArgumentInvalid');
        AssertOperands("Transform Operation ori"::"Regex Extract", 'a', '(?<n>x)', 'm', 'TransformArgumentInvalid');
        AssertOperands("Transform Operation ori"::"Regex Extract", 'a', '(x)', '@_initial.group', 'TransformArgumentInvalid');
        AssertOperands("Transform Operation ori"::Trim, 'gone', '', '', 'TransformSourceUnknown');
        AssertOperands("Transform Operation ori"::"Upper Case", 'a[x]', '', '', 'TransformSourceUnknown');
        AssertOperands("Transform Operation ori"::"Lower Case", '@_row.later', '', '', 'TransformSourceUnknown');
        // Text has no children.
        AssertTwoMappings("Transform Operation ori"::Trim, '@_row.first.child', 'TransformSourceUnknown');
    end;

    [Test]
    procedure Scenario_465_AC7_VerifyAcceptsValidMappings()
    begin
        AssertOperands("Transform Operation ori"::Trim, 'a', '', '', '');
        AssertOperands("Transform Operation ori"::"Upper Case", 'a', '', '', '');
        AssertOperands("Transform Operation ori"::"Lower Case", '@_initial.text', '', '', '');
        AssertOperands("Transform Operation ori"::Substring, 'a', '1', '', '');
        AssertOperands("Transform Operation ori"::Substring, 'a', '2', '10', '');
        AssertOperands("Transform Operation ori"::"Regex Replace", 'a', '\w+@\w+', '@$1', '');
        AssertOperands("Transform Operation ori"::"Regex Replace", 'a', '[@]x', '', '');
        AssertOperands("Transform Operation ori"::"Regex Extract", 'a', '(x)', '1', '');
        AssertOperands("Transform Operation ori"::"Regex Extract", 'a', '(?<n>x)', 'n', '');
        AssertOperands("Transform Operation ori"::"Regex Extract", 'a', 'x', '', '');
        AssertOperands("Transform Operation ori"::"Regex Is Match", 'a', '^$', '', '');
    end;

    [Test]
    procedure Scenario_465_AC7_FindingsAreLocalized()
    begin
        if GlobalLanguage() = 1039 then begin
            AssertOperands("Transform Operation ori"::"Regex Is Match", 'a', '(x', '', 'TransformPatternInvalid', 'Markslóð umbreytingar r: mynstrið í viðfangi 1 er ekki gild regluleg segð.');
            AssertOperands("Transform Operation ori"::"Regex Extract", 'a', 'x', '1', 'TransformArgumentInvalid', 'mynstrið hefur engan hóp 1.');
        end else begin
            AssertOperands("Transform Operation ori"::"Regex Is Match", 'a', '(x', '', 'TransformPatternInvalid', 'Transform target r: the pattern in Argument 1 is not a valid regular expression.');
            AssertOperands("Transform Operation ori"::"Regex Extract", 'a', 'x', '1', 'TransformArgumentInvalid', 'the pattern has no group 1.');
        end;
    end;

    [Test]
    procedure Scenario_465_AC8_PageValidatesTheArguments()
    var
        Transforms: TestPage "Playbook Transforms ori";
    begin
        Transforms.OpenNew();
        Transforms.Operation.SetValue("Transform Operation ori"::Substring);
        asserterror Transforms."Argument 1".SetValue('0');
        Assert.ExpectedErrorCode('TestValidation');
        asserterror Transforms."Argument 2".SetValue('1.5');
        Assert.ExpectedErrorCode('TestValidation');
        Transforms."Argument 1".SetValue('2');
        Transforms."Argument 2".SetValue('3');
        Assert.AreEqual('3', Transforms."Argument 2".Value(), 'A valid length is kept');
        Transforms."Argument 1".SetValue('');
        Transforms."Argument 2".SetValue('');
        Transforms.Operation.SetValue("Transform Operation ori"::"Regex Extract");
        asserterror Transforms."Argument 1".SetValue('(x');
        Assert.ExpectedErrorCode('TestValidation');
        asserterror Transforms."Argument 1".SetValue('@_initial.pattern');
        Assert.ExpectedErrorCode('TestValidation');
        asserterror Transforms."Argument 2".SetValue('@1');
        Assert.ExpectedErrorCode('TestValidation');
        Transforms."Argument 1".SetValue('(?<no>\d+)');
        asserterror Transforms."Argument 2".SetValue('name');
        Assert.ExpectedErrorCode('TestValidation');
        Transforms."Argument 2".SetValue('no');
        Assert.AreEqual('no', Transforms."Argument 2".Value(), 'A group of the pattern is kept');
        Transforms."Argument 2".SetValue('');
        Transforms.Operation.SetValue("Transform Operation ori"::"Regex Replace");
        Transforms."Argument 2".SetValue('@$1');
        Assert.AreEqual('@$1', Transforms."Argument 2".Value(), 'Any replacement is kept');
        Transforms.Operation.SetValue("Transform Operation ori"::Trim);
        Transforms.Operation.SetValue("Transform Operation ori"::"Upper Case");
        Transforms.Operation.SetValue("Transform Operation ori"::"Lower Case");
        Transforms.Operation.SetValue("Transform Operation ori"::"Regex Is Match");
        Assert.AreEqual(Format("Transform Operation ori"::"Regex Is Match"), Transforms.Operation.Value(), 'Every operation can be chosen');
    end;

    [Test]
    procedure Scenario_465_AC9_HelpHoldsTheExamplesAndLimits()
    var
        Help: Codeunit "Help ori";
        Overview: Text;
    begin
        Overview := Help.GetOverview();
        Assert.IsTrue(Overview.Contains('| text | description | Regex Replace | `\b(\d{2})/(\d{2})/(\d{2})\b` | `$2.$1.$3` |'), 'Date');
        Assert.IsTrue(Overview.Contains('| found | description | Regex Extract | `(?i)invoice([^,]*)` | 1 |'), 'Invoice number');
        Assert.IsTrue(Overview.Contains('| looksRight | invoiceNo | Regex Is Match | `^SR-\d{5}$` |'), 'Is match');
        Assert.IsTrue(Overview.Contains('**Use the simple operations first.**'), 'Advice');
        Assert.IsTrue(Overview.Contains('1,000 milliseconds'), 'Time limit');
        Assert.IsTrue(Overview.Contains('Regex Extract, Regex Is Match, Regex Extract All, Format Number'), 'List of operations');
    end;

    [Test]
    procedure Scenario_557_AC5_VerifyFindsEachError()
    begin
        AssertExtractAllFindings('', '', '', 'TransformArgumentMissing');
        AssertExtractAllFindings('(x', '', '', 'TransformPatternInvalid');
        AssertExtractAllFindings('@_initial.p', '', '', 'TransformPatternInvalid');
        AssertExtractAllFindings('(x)', '2', '', 'TransformArgumentInvalid');
        AssertExtractAllFindings('(x)', '1,,1', '', 'TransformArgumentInvalid');
        AssertExtractAllFindings('(x)', '@1', '', 'TransformArgumentInvalid');
        AssertExtractAllFindings('x', '', 'keepduplicates', 'TransformArgumentInvalid');
        AssertExtractAllFindings('(x)', ' 1 , 0 ', 'KeepDuplicates', '');
        AssertExtractAllFindings('x', '', '', '');
        AssertExtractAllFindings('(?<part>abc)', '1', '', '');
        AssertExtractAllFindings('(?<part>abc)', '2', '', 'TransformArgumentInvalid');
    end;

    [Test]
    procedure Scenario_557_AC5_VerifyKnowsTheList()
    var
        Step: Record "Playbook Step ori";
    begin
        NewStep(Step);
        AddOperands(Step, 10000, 'plates', 'a', "Transform Operation ori"::"Regex Extract All", 'x', '');
        AddOperands(Step, 20000, 'n', '@_row.plates', "Transform Operation ori"::Count, '', '');
        AddOperands(Step, 30000, 'f', '@_row.plates', "Transform Operation ori"::"Filter Text", 'value', '');
        AddOperands(Step, 40000, 'j', '@_row.plates', "Transform Operation ori"::"Join Lists", '@_row.plates', '');
        AddOperands(Step, 50000, 'first', '@_row.plates[0].value', "Transform Operation ori"::Copy, '', '');
        AddOperands(Step, 60000, 'l', 'a', "Transform Operation ori"::Lookup, '@_row.plates', 'value');
        SetArgument3(Step, 60000, 'value');
        AssertStepFindings(Step, '');
    end;

    [Test]
    procedure Scenario_557_OtherOperationsStillIgnoreArgument3()
    var
        Step: Record "Playbook Step ori";
    begin
        NewStep(Step);
        AddOperands(Step, 10000, 'r', 'a', "Transform Operation ori"::"Regex Extract", 'x', '');
        SetArgument3(Step, 10000, 'anything');
        AssertStepFindings(Step, '');
    end;

    [Test]
    procedure Scenario_557_FindingsAreLocalized()
    begin
        if GlobalLanguage() = 1039 then
            AssertOperands("Transform Operation ori"::"Regex Extract All", 'a', '(x)', '1,', 'TransformArgumentInvalid', 'Markslóð umbreytingar r: viðfang 2 hefur tóman hóp.')
        else
            AssertOperands("Transform Operation ori"::"Regex Extract All", 'a', '(x)', '1,', 'TransformArgumentInvalid', 'Transform target r: Argument 2 has an empty group.');
    end;

    [Test]
    procedure Scenario_557_PageValidatesTheArguments()
    var
        Transforms: TestPage "Playbook Transforms ori";
    begin
        Transforms.OpenNew();
        Transforms.Operation.SetValue("Transform Operation ori"::"Regex Extract All");
        asserterror Transforms."Argument 1".SetValue('(x');
        Assert.ExpectedErrorCode('TestValidation');
        Transforms."Argument 1".SetValue('(a)(b)');
        asserterror Transforms."Argument 2".SetValue('1,3');
        Assert.ExpectedErrorCode('TestValidation');
        Transforms."Argument 2".SetValue('1, 2');
        asserterror Transforms."Argument 3".SetValue('Keep');
        Assert.ExpectedErrorCode('TestValidation');
        Transforms."Argument 3".SetValue('KeepDuplicates');
        Assert.AreEqual('KeepDuplicates', Transforms."Argument 3".Value(), 'The option is kept');
    end;

    [Test]
    procedure Scenario_557_AC6_HelpHoldsTheExample()
    var
        Help: Codeunit "Help ori";
        Overview: Text;
    begin
        Overview := Help.GetOverview();
        Assert.IsTrue(Overview.Contains('| plates | text | Regex Extract All | `\b([A-Z]{2})[ -]?([A-Z0-9])[ -]?([0-9]{2})\b` | 1,2,3 |'), 'Example');
        Assert.IsTrue(Overview.Contains('KeepDuplicates'), 'Argument 3');
        Assert.IsTrue(Overview.Contains('At most 10,000 values'), 'Limit');
        Assert.IsTrue(Overview.Contains('a repeating step runs no iteration and does not fail; Count gives 0'), 'Empty list');
        Assert.IsTrue(Overview.Contains('Put a condition on Count before a Filter Text.'), 'Advice');
        Assert.IsTrue(Overview.Contains('Regex Is Match, Regex Extract All, Format Number'), 'List of operations');
    end;

    local procedure AssertExtractAllFindings(Pattern: Text[250]; Groups: Text[250]; Option: Text[250]; Expected: Text)
    var
        Step: Record "Playbook Step ori";
    begin
        NewStep(Step);
        AddOperands(Step, 10000, 'r', 'a', "Transform Operation ori"::"Regex Extract All", Pattern, Groups);
        SetArgument3(Step, 10000, Option);
        AssertStepFindings(Step, Expected);
    end;

    local procedure SetArgument3(Step: Record "Playbook Step ori"; LineNo: Integer; Argument3: Text[250])
    var
        Mapping: Record "Playbook Transform ori";
    begin
        Mapping.Get(Step."Playbook Code", Step."Step No.", LineNo);
        Mapping."Argument 3" := Argument3;
        Mapping.Modify(true);
    end;

    local procedure RunVerify(PlaybookCode: Code[20]) Answer: JsonObject
    var
        TempArgument: Record "Message Argument ori" temporary;
        Verify: Codeunit "Playbook Verify ori";
        Request: JsonObject;
    begin
        Request.Add('playbookCode', PlaybookCode);
        TempArgument.ID := CreateGuid();
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
        Verify.ExecuteVerify(TempArgument);
        Answer := TempArgument.GetResponseJson();
    end;

    local procedure JsonText(Source: JsonObject; PropertyName: Text) Result: Text
    var
        Token: JsonToken;
    begin
        Source.Get(PropertyName, Token);
        Token.WriteTo(Result);
    end;

    local procedure AssertOperands(Operation: Enum "Transform Operation ori"; Source: Text[250]; Argument1: Text[250]; Argument2: Text[250]; Expected: Text; ExpectedText: Text)
    var
        Step: Record "Playbook Step ori";
        TransformVerify: Codeunit "Playbook Transform Verify ori";
        Findings: JsonArray;
        Text: Text;
    begin
        NewStep(Step);
        AddOperands(Step, 10000, 'r', Source, Operation, Argument1, Argument2);
        TransformVerify.CheckStep(Step, Findings);
        Findings.WriteTo(Text);
        Assert.IsTrue(Text.Contains(Expected) and Text.Contains(ExpectedText), Expected + ' and ' + ExpectedText + ' in ' + Text);
        Lib.Cleanup(Step."Playbook Code");
    end;

    local procedure AssertTwoMappings(FirstOperation: Enum "Transform Operation ori"; Reference: Text[250]; Expected: Text)
    var
        Step: Record "Playbook Step ori";
    begin
        NewStep(Step);
        AddOperands(Step, 10000, 'first', 'list', FirstOperation, '', '');
        AddOperands(Step, 20000, 'second', Reference, "Transform Operation ori"::Copy, '', '');
        AssertStepFindings(Step, Expected);
    end;

    local procedure AssertOperands(Operation: Enum "Transform Operation ori"; Source: Text[250]; Argument1: Text[250]; Argument2: Text[250]; Expected: Text)
    var
        Step: Record "Playbook Step ori";
    begin
        NewStep(Step);
        AddOperands(Step, 10000, 'r', Source, Operation, Argument1, Argument2);
        AddOperands(Step, 20000, 'later', 'a', "Transform Operation ori"::Copy, '', '');
        AssertStepFindings(Step, Expected);
    end;

    local procedure NewStep(var Step: Record "Playbook Step ori")
    begin
        Step."Playbook Code" := NewCode();
        Lib.CreatePlaybook(Step."Playbook Code");
        Step."Step No." := 10;
        Step."Step Kind" := Step."Step Kind"::Transform;
        Step.SetRequestTemplate('{"a":1,"list":[{"v":1}],"ref":"@_initial.lines"}');
        Step.Insert(true);
    end;

    local procedure AddOperands(Step: Record "Playbook Step ori"; LineNo: Integer; Target: Text[250]; Source: Text[250]; Operation: Enum "Transform Operation ori"; Argument1: Text[250]; Argument2: Text[250])
    var
        Mapping: Record "Playbook Transform ori";
    begin
        Mapping."Playbook Code" := Step."Playbook Code";
        Mapping."Step No." := Step."Step No.";
        Mapping."Line No." := LineNo;
        Mapping."Target Path" := Target;
        Mapping."Source Path" := Source;
        Mapping.Operation := Operation;
        Mapping."Argument 1" := Argument1;
        Mapping."Argument 2" := Argument2;
        Mapping.Insert(true);
    end;

    // Expected '' means no Transform finding at all.
    local procedure AssertStepFindings(Step: Record "Playbook Step ori"; Expected: Text)
    var
        TransformVerify: Codeunit "Playbook Transform Verify ori";
        Findings: JsonArray;
        Text: Text;
    begin
        TransformVerify.CheckStep(Step, Findings);
        Findings.WriteTo(Text);
        if Expected = '' then
            Assert.AreEqual('[]', Text, 'No findings expected')
        else
            // A code is a whole value; a sentence can be a part of the message.
            Assert.IsTrue(Text.Contains('"' + Expected + '"') or (Expected.Contains(' ') and Text.Contains(Expected)), Expected + ' in ' + Text);
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_429_VerifyChecksLookup()
    begin
        // Story #429, rule 5 | Time: independent of Today/WorkDate
        AssertLookupFindings('a', 'list', 'v', 'v', '');
        AssertLookupFindings('a', 'ref', 'fields.Code', 'fields.Std', '');
        AssertLookupFindings('', 'list', 'v', 'v', 'TransformSourceUnknown');
        AssertLookupFindings('gone', 'list', 'v', 'v', 'TransformSourceUnknown');
        AssertLookupFindings('@_row.later', 'list', 'v', 'v', 'TransformSourceUnknown');
        AssertLookupFindings('@_bad.x', 'list', 'v', 'v', 'TransformSourceUnknown');
        AssertLookupFindings('a[x]', 'list', 'v', 'v', 'TransformSourceUnknown');
        AssertLookupFindings('a', '', 'v', 'v', 'TransformArgumentMissing');
        AssertLookupFindings('a', '[{"v":1}]', 'v', 'v', 'TransformNotAList');
        AssertLookupFindings('a', 'a', 'v', 'v', 'TransformNotAList');
        AssertLookupFindings('a', '@_who', 'v', 'v', 'TransformNotAList');
        AssertLookupFindings('a', '@_row.later', 'v', 'v', 'TransformSourceUnknown');
        AssertLookupFindings('a', 'list', '', 'v', 'TransformArgumentMissing');
        AssertLookupFindings('a', 'list', 'v', '', 'TransformArgumentMissing');
        AssertLookupFindings('a', 'list', 'v..x', 'v', 'TransformArgumentInvalid');
        AssertLookupFindings('a', 'list', 'v', '@v', 'TransformArgumentInvalid');
        AssertLookupFindings('a', 'list', 'v', 'v[0]', 'TransformArgumentInvalid');
    end;

    [Test]
    procedure Scenario_429_VerifyChecksFilterText()
    begin
        AssertOperands("Transform Operation ori"::"Filter Text", 'list', 'v', '', '');
        AssertOperands("Transform Operation ori"::"Filter Text", 'ref', 'fields.Code', '', '');
        AssertOperands("Transform Operation ori"::"Filter Text", '', 'v', '', 'TransformArgumentMissing');
        AssertOperands("Transform Operation ori"::"Filter Text", 'list', '', '', 'TransformArgumentMissing');
        AssertOperands("Transform Operation ori"::"Filter Text", 'list', 'v[0]', '', 'TransformArgumentInvalid');
        AssertOperands("Transform Operation ori"::"Filter Text", 'a', 'v', '', 'TransformNotAList');
        AssertOperands("Transform Operation ori"::"Filter Text", '["A"]', 'v', '', 'TransformSourceUnknown');
        AssertOperands("Transform Operation ori"::"Filter Text", 'gone', 'v', '', 'TransformSourceUnknown');
        AssertOperands("Transform Operation ori"::"Filter Text", '@_row.later', 'v', '', 'TransformSourceUnknown');
    end;

    [Test]
    procedure Scenario_429_VerifyDefaultAfterLookup()
    var
        Step: Record "Playbook Step ori";
    begin
        // An absent row value is legitimate only when a later Default reads the target.
        NewStep(Step);
        AddLookup(Step, 10000, 'gone', 'list', 'v', 'v');
        AddOperands(Step, 20000, 'unit', '@_row.r', "Transform Operation ori"::Default, 'H87', '');
        AssertStepFindings(Step, '');
        NewStep(Step);
        AddLookup(Step, 10000, 'a', 'list', 'v', 'v');
        AddOperands(Step, 5000, 'unit', '@_row.r', "Transform Operation ori"::Default, 'H87', '');
        AssertStepFindings(Step, 'TransformSourceUnknown');
        NewStep(Step);
        AddLookup(Step, 10000, 'a', 'list', 'v', 'v');
        AddOperands(Step, 20000, 'r.unit', '@_row.r', "Transform Operation ori"::Default, 'H87', '');
        AssertStepFindings(Step, 'TransformTargetOverlap');
        NewStep(Step);
        AddLookup(Step, 10000, 'a', 'list', 'v', 'v');
        AddOperands(Step, 20000, 'unit', '@_row.r', "Transform Operation ori"::Default, '@_row.none', '');
        AssertStepFindings(Step, 'TransformSourceUnknown');
    end;

    [Test]
    procedure Scenario_429_VerifyProducerShapes()
    var
        Step: Record "Playbook Step ori";
    begin
        // Lookup returns any JSON type; Filter Text returns text, which has no children and is no list.
        NewStep(Step);
        AddLookup(Step, 10000, 'a', 'list', 'v', 'v');
        AddOperands(Step, 20000, 'child', '@_row.r.code', "Transform Operation ori"::Copy, '', '');
        AddOperands(Step, 30000, 'size', '@_row.r', "Transform Operation ori"::Count, '', '');
        AssertStepFindings(Step, '');
        NewStep(Step);
        AddOperands(Step, 10000, 'r', 'list', "Transform Operation ori"::"Filter Text", 'v', '');
        AddOperands(Step, 20000, 'copy', '@_row.r', "Transform Operation ori"::Copy, '', '');
        AssertStepFindings(Step, '');
        NewStep(Step);
        AddOperands(Step, 10000, 'r', 'list', "Transform Operation ori"::"Filter Text", 'v', '');
        AddOperands(Step, 30000, 'child', '@_row.r.code', "Transform Operation ori"::Copy, '', '');
        AssertStepFindings(Step, 'TransformSourceUnknown');
        NewStep(Step);
        AddOperands(Step, 10000, 'r', 'list', "Transform Operation ori"::"Filter Text", 'v', '');
        AddOperands(Step, 20000, 'size', '@_row.r', "Transform Operation ori"::Count, '', '');
        AssertStepFindings(Step, 'TransformNotAList');
    end;

    [Test]
    procedure Scenario_429_VerifyFindingIsLocalized()
    var
        Step: Record "Playbook Step ori";
        TransformVerify: Codeunit "Playbook Transform Verify ori";
        Findings: JsonArray;
        FindingsText: Text;
    begin
        NewStep(Step);
        AddLookup(Step, 10000, 'a', 'list', 'v', '');
        TransformVerify.CheckStep(Step, Findings);
        Findings.WriteTo(FindingsText);
        if GlobalLanguage() = 1039 then
            Assert.IsTrue(FindingsText.Contains('uppfletting þarf eigindið sem skila á í viðfangi 3.') and FindingsText.Contains('Leiðréttu reitavarpanir'), 'is-IS finding and next step: ' + FindingsText)
        else
            Assert.IsTrue(FindingsText.Contains('Lookup needs the property to return in Argument 3.') and FindingsText.Contains('Correct the Transform field mappings'), 'en-US finding and next step: ' + FindingsText);
    end;

    [Test]
    procedure Scenario_429_PageEditsArgument3()
    var
        Transforms: TestPage "Playbook Transforms ori";
    begin
        Transforms.OpenNew();
        Transforms.Operation.SetValue("Transform Operation ori"::Lookup);
        Transforms."Argument 3".SetValue('fields.Code');
        Assert.AreEqual('fields.Code', Transforms."Argument 3".Value(), 'Argument 3 is editable');
    end;

    local procedure AssertLookupFindings(Source: Text[250]; ListPath: Text[250]; MatchProperty: Text[250]; ReturnProperty: Text[250]; Expected: Text)
    var
        Step: Record "Playbook Step ori";
    begin
        NewStep(Step);
        AddLookup(Step, 10000, Source, ListPath, MatchProperty, ReturnProperty);
        AddOperands(Step, 20000, 'later', 'a', "Transform Operation ori"::Copy, '', '');
        AssertStepFindings(Step, Expected);
    end;

    local procedure AddLookup(Step: Record "Playbook Step ori"; LineNo: Integer; Source: Text[250]; ListPath: Text[250]; MatchProperty: Text[250]; ReturnProperty: Text[250])
    var
        Mapping: Record "Playbook Transform ori";
    begin
        AddOperands(Step, LineNo, 'r', Source, "Transform Operation ori"::Lookup, ListPath, MatchProperty);
        Mapping.Get(Step."Playbook Code", Step."Step No.", LineNo);
        Mapping."Argument 3" := ReturnProperty;
        Mapping.Modify(true);
    end;

    [Test]
    procedure Scenario_555_AC6_StylesheetFindings()
    begin
        AssertStylesheetFindings('', '', '', '', 'TransformStylesheetMissing');
        AssertStylesheetFindings(SmallStylesheet(), '@_initial.s', '', '', 'TransformStylesheetInvalid');
        AssertStylesheetFindings('<xsl:stylesheet', '', '', '', 'TransformStylesheetInvalid');
        AssertStylesheetFindings(SmallStylesheet().Replace('1.0', '2.0'), '', '', '', 'TransformStylesheetInvalid');
        AssertStylesheetFindings('', 'list', '', '', 'TransformArgumentInvalid');
        AssertStylesheetFindings('', '@_row.none', '', '', 'TransformSourceUnknown');
        AssertStylesheetFindings('', '@99.s', '', '', 'StepReferenceNotFound');
        AssertStylesheetFindings(SmallStylesheet(), '', 'x', '', 'TransformArgumentInvalid');
        AssertStylesheetFindings(SmallStylesheet(), '', '', 'x', 'TransformArgumentInvalid');
        AssertStylesheetFindings(SmallStylesheet(), '', '', '', '');
        AssertStylesheetFindings('', '@_initial.s', '', '', 'TransformStylesheetNotChecked');
        AssertStylesheetFindings(Sheet555('<xsl:template match="/" name="LOOP"><xsl:call-template name="LOOP"/></xsl:template>'), '', '', '', 'TransformStylesheetInvalid');
    end;

    [Test]
    [HandlerFunctions('StylesheetHandler')]
    procedure Scenario_555_AC6_PageEditsTheStylesheet()
    var
        Step: Record "Playbook Step ori";
        Mapping: Record "Playbook Transform ori";
        Playbook: Record "Playbook ori";
        BifrostSetup: Record "Setup ori";
        Card: TestPage "Playbook Card ori";
        PreviousChatProvider: Enum "Chat Provider Type ori";
    begin
        BifrostSetup.Get();
        PreviousChatProvider := BifrostSetup."Chat Provider Type";
        BifrostSetup."Chat Provider Type" := "Chat Provider Type ori"::None;
        BifrostSetup.Modify(true);
        NewStep(Step);
        AddOperands(Step, 10000, 'r', 'a', "Transform Operation ori"::Copy, '', '');
        Mapping.Get(Step."Playbook Code", 10, 10000);
        Playbook.Get(Step."Playbook Code");
        Card.OpenEdit();
        Card.GoToRecord(Playbook);
        Card.Steps.GoToRecord(Step);
        Card.Transforms.GoToRecord(Mapping);
        // Each refused value below rolls back to this point.
        Commit();
        Assert.IsFalse(Card.Transforms.EditStylesheet.Enabled(), 'Only Transform XML has a stylesheet');
        Card.Transforms.Operation.SetValue("Transform Operation ori"::"Transform XML");
        Card.Transforms.EditStylesheet.Invoke();
        Commit();
        // A refused value stays in its field, so the arguments come after the stylesheet.
        asserterror Card.Transforms."Argument 1".SetValue('literal');
        Assert.ExpectedErrorCode('TestValidation');
        Card.Transforms."Argument 1".SetValue('');
        asserterror Card.Transforms."Argument 2".SetValue('x');
        Assert.ExpectedErrorCode('TestValidation');
        Card.Transforms."Argument 2".SetValue('');
        asserterror Card.Transforms."Argument 3".SetValue('x');
        Assert.ExpectedErrorCode('TestValidation');
        Card.Transforms."Argument 3".SetValue('');
        Card.Close();
        BifrostSetup.Get();
        BifrostSetup."Chat Provider Type" := PreviousChatProvider;
        BifrostSetup.Modify(true);
        Mapping.Get(Step."Playbook Code", 10, 10000);
        Assert.AreEqual(SmallStylesheet(), Mapping.GetStylesheet(), 'The text is saved on the row');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_555_AC6_PathOnlyIsInformation()
    var
        Step: Record "Playbook Step ori";
        Verify: Codeunit "Playbook Verify ori";
        Findings: JsonArray;
        Summary: Text;
        Answer: JsonObject;
        Text: Text;
    begin
        // [SCENARIO] #555: Verify says that it checked the path only, and that stops neither a run nor a schedule
        NewStep(Step);
        AddOperands(Step, 10000, 'r', 'a', "Transform Operation ori"::"Transform XML", '@_initial.sheet', '');
        Assert.IsFalse(Verify.GetBlockingFindings(Step."Playbook Code", false, Findings, Summary), 'Not blocking: ' + Summary);
        Answer := RunVerify(Step."Playbook Code");
        Answer.WriteTo(Text);
        Assert.IsTrue(Text.Contains('"severity":"info"') and Text.Contains('TransformStylesheetNotChecked'), Text);
        Assert.AreEqual('true', JsonText(Answer, 'valid').ToLower(), 'valid');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_555_FindingsAreLocalized()
    begin
        if GlobalLanguage() = 1039 then begin
            AssertStylesheetFindings('', '', '', '', 'Markslóð umbreytingar r: XSLT-skjal vantar.');
            AssertStylesheetFindings(SmallStylesheet(), '', 'x', '', 'Markslóð umbreytingar r: viðfang 2 við Umbreyta XML verður að vera autt.');
            AssertStylesheetFindings('', '@_initial.sheet', '', '', 'aðeins slóðin á XSLT-skjalið var athuguð.');
        end else begin
            AssertStylesheetFindings('', '', '', '', 'Transform target r: there is no stylesheet.');
            AssertStylesheetFindings(SmallStylesheet(), '', 'x', '', 'Transform target r: Argument 2 of Transform XML must be empty.');
            AssertStylesheetFindings('', '@_initial.sheet', '', '', 'only the path to the stylesheet was checked.');
        end;
    end;

    [Test]
    procedure Scenario_555_AC7_HelpHoldsTheExampleAndTheLimits()
    var
        Help: Codeunit "Help ori";
        Overview: Text;
        Part: Text;
    begin
        Overview := Help.GetOverview();
        foreach Part in '### Transform XML with an XSLT stylesheet~| @20.result[0].fields.Content |~the stylesheet has at most 250000 characters, the XML 1000000 characters and 60 nested levels, and the result 10000000 characters~`A-1;2` and `B-2;5`~with // at most 8 times~a chain of at most 9 templates~Nobody can prove that every stylesheet that stops the service is refused~much time and memory'.Split('~') do
            Assert.IsTrue(Overview.Contains(Part), Part);
        Assert.IsTrue(Overview.Contains('<xsl:for-each select="Line"><xsl:value-of select="concat(@item,'';'',@qty,''&#13;&#10;'')"/></xsl:for-each>'), 'Stylesheet of the example');
        // A stylesheet from an earlier step always gives an info finding, so the help must not ask for an empty list.
        Assert.IsFalse(Overview.Contains('Repeat until `findings` is empty'), 'An info finding stays');
        Assert.IsTrue(Overview.Contains('An `info` finding only tells what could not be checked'), 'The help explains info');
    end;

    local procedure Sheet555(Body: Text): Text
    begin
        exit('<xsl:stylesheet version="1.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">' + Body + '</xsl:stylesheet>');
    end;

    [ModalPageHandler]
    procedure StylesheetHandler(var Editor: TestPage "Playbook Stylesheet ori")
    begin
        Assert.AreEqual('', Editor.StylesheetText.Value(), 'Opens on the stored text');
        Editor.StylesheetText.SetValue(SmallStylesheet());
        Editor.OK().Invoke();
    end;

    local procedure AssertStylesheetFindings(Stylesheet: Text; Argument1: Text[250]; Argument2: Text[250]; Argument3: Text[250]; Expected: Text)
    var
        Step: Record "Playbook Step ori";
        Mapping: Record "Playbook Transform ori";
    begin
        Clear(Step);
        NewStep(Step);
        AddOperands(Step, 10000, 'r', 'a', "Transform Operation ori"::"Transform XML", Argument1, Argument2);
        Mapping.Get(Step."Playbook Code", 10, 10000);
        Mapping."Argument 3" := Argument3;
        Mapping.SetStylesheet(Stylesheet);
        Mapping.Modify(true);
        AssertStepFindings(Step, Expected);
    end;

    local procedure SmallStylesheet(): Text
    begin
        exit('<xsl:stylesheet version="1.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"><xsl:template match="/"><b/></xsl:template></xsl:stylesheet>');
    end;
}
