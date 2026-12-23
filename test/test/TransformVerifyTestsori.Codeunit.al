namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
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
            Assert.IsTrue(Text.Contains('"' + Expected + '"'), Expected + ' in ' + Text);
        Lib.Cleanup(Step."Playbook Code");
    end;
}
