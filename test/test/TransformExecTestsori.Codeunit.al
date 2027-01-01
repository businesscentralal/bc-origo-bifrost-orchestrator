namespace Origo.Bifrost.Orchestrator.Test;

using Microsoft.Foundation.AuditCodes;
using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.Globalization;
using System.Reflection;
using System.TestLibraries.Utilities;
using System.Text;
using System.Utilities;

/// <summary>Transform operation, failure isolation and runner acceptance for issue 155.</summary>
codeunit 96468 "Transform Exec Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;
    EventSubscriberInstance = Manual;

    var
        Assert: Codeunit "Library Assert";
        Executor: Codeunit "Playbook Transform Exec ori";
        Lib: Codeunit "Playbook Test Library ori";
        IndexedLists: Integer;
        IndexedEntries: Integer;
        ExpectedFindingTok: Label 'Expected %1 for %2 %3 %4 %5', Locked = true;
        ChainTemplateTok: Label '<xsl:template name="LIMIT%1"><xsl:call-template name="LIMIT%2"/></xsl:template>', Locked = true;
        LastTemplateTok: Label '<xsl:template name="LIMIT%1"/>', Locked = true;
        DownTemplateTok: Label '<xsl:template name="LIMIT%1"><xsl:for-each select="a"><xsl:call-template name="LIMIT%2"/></xsl:for-each></xsl:template><xsl:variable name="LIMITv%1" select="$LIMITv%2"/>', Locked = true;
        LastDownTemplateTok: Label '<xsl:template name="LIMIT%1"><xsl:value-of select="$LIMITv1"/></xsl:template><xsl:variable name="LIMITv%1" select="1"/>', Locked = true;
        ThreeRowsTok: Label '{"n":"a","v":1},{"n":"b","v":2},{"n":"c","v":3}', Locked = true;

    /// <summary>CopyPreservesNestedJsonType.</summary>
    [Test]
    procedure Scenario_AC42_CopyPreservesNestedJsonType()
    var
        Source: JsonToken;
        Result: JsonToken;
        Text: Text;
    begin
        // Story #155, AC4.2 | Time: independent of Today/WorkDate | Risk: None
        Source.ReadFrom('{"items":[1,true,null]}');
        Result := Executor.ApplyOperation("Transform Operation ori"::Copy, Source, '', '');
        Result.WriteTo(Text);
        Assert.AreEqual('{"items":[1,true,null]}', Text, 'Copy must retain structured JSON');
    end;

    /// <summary>ConstantDoesNotInterpretReferences.</summary>
    [Test]
    procedure Scenario_AC42_ConstantDoesNotInterpretReferences()
    var
        Source: JsonToken;
        Result: JsonToken;
    begin
        // Story #155, AC4.2 | Time: independent of Today/WorkDate | Risk: None
        Result := Executor.ApplyOperation("Transform Operation ori"::Constant, Source, '@_who.secret', '');
        Assert.AreEqual('@_who.secret', Result.AsValue().AsText(), 'Constant remains literal text');
    end;

    /// <summary>NegatePreservesDecimalAndTextAcrossLanguages.</summary>
    [Test]
    procedure Scenario_AC42_NegatePreservesDecimalAndTextAcrossLanguages()
    var
        NumberToken: JsonToken;
        TextToken: JsonToken;
        NumberResult: JsonToken;
        TextResult: JsonToken;
        OriginalLanguage: Integer;
    begin
        // Story #155, AC4.2 | Time: independent of Today/WorkDate | Risk: Restore session language before asserting
        OriginalLanguage := GlobalLanguage();
        NumberToken.ReadFrom('123.45');
        TextToken.ReadFrom('"-123.45"');
        GlobalLanguage(1039);
        NumberResult := Executor.ApplyOperation("Transform Operation ori"::Negate, NumberToken, '', '');
        TextResult := Executor.ApplyOperation("Transform Operation ori"::Negate, TextToken, '', '');
        GlobalLanguage(OriginalLanguage);
        Assert.AreEqual(-123.45, NumberResult.AsValue().AsDecimal(), 'Numeric type retained');
        Assert.AreEqual('123.45', TextResult.AsValue().AsText(), 'Invariant text independent of session locale');
    end;

    /// <summary>NegateLeavesNonnumericTextUnchanged.</summary>
    [Test]
    procedure Scenario_AC42_NegateLeavesNonnumericTextUnchanged()
    var
        Source: JsonToken;
        Result: JsonToken;
    begin
        // Story #155, AC4.2 | Time: independent of Today/WorkDate | Risk: None
        Source.ReadFrom('"not an amount"');
        Result := Executor.ApplyOperation("Transform Operation ori"::Negate, Source, '', '');
        Assert.AreEqual('not an amount', Result.AsValue().AsText(), 'Nonnumeric text unchanged');
    end;

    /// <summary>ReplaceTextIsLiteralAndCaseSensitive.</summary>
    [Test]
    procedure Scenario_AC42_ReplaceTextIsLiteralAndCaseSensitive()
    var
        Source: JsonToken;
        Result: JsonToken;
    begin
        // Story #155, AC4.2 | Time: independent of Today/WorkDate | Risk: None
        Source.ReadFrom('"ABC abc ABC"');
        Result := Executor.ApplyOperation("Transform Operation ori"::"Replace Text", Source, 'ABC', 'X');
        Assert.AreEqual('X abc X', Result.AsValue().AsText(), 'Literal replacement');
    end;

    /// <summary>ParseJsonTurnsTextIntoObject (#193).</summary>
    [Test]
    procedure Scenario_193_ParseJsonTurnsTextIntoObject()
    var
        TextValue: JsonValue;
        Source: JsonToken;
        Result: JsonToken;
        Value: JsonToken;
        Reply: JsonObject;
        ReplyText: Text;
    begin
        // Issue #193 | Time: independent of Today/WorkDate | Risk: None
        Reply.Add('header', 'INV-1');
        Reply.WriteTo(ReplyText);
        TextValue.SetValue(ReplyText);
        Source := TextValue.AsToken();
        Result := Executor.ApplyOperation("Transform Operation ori"::"Parse JSON", Source, '', '');
        Assert.IsTrue(Result.IsObject(), 'Text holding a JSON object becomes an object');
        Result.AsObject().Get('header', Value);
        Assert.AreEqual('INV-1', Value.AsValue().AsText(), 'Property survives');
        TextValue.SetValue('[1,2]');
        Source := TextValue.AsToken();
        Result := Executor.ApplyOperation("Transform Operation ori"::"Parse JSON", Source, '', '');
        Assert.IsTrue(Result.IsArray(), 'Text holding a JSON array becomes an array');
        Assert.AreEqual(2, Result.AsArray().Count(), 'Both elements kept');
    end;

    /// <summary>ParseJsonAcceptsMarkdownFenceAndPassesThroughObjects (#193).</summary>
    [Test]
    procedure Scenario_193_ParseJsonAcceptsFenceAndPassesThroughObjects()
    var
        TextValue: JsonValue;
        Source: JsonToken;
        Result: JsonToken;
        Value: JsonToken;
        LineFeed: Text[1];
        Fenced: Text;
    begin
        // Issue #193 edge: language models wrap JSON in a code fence | Risk: None
        LineFeed[1] := 10;
        Fenced := '```json' + LineFeed + '{"a":1}' + LineFeed + '```';
        TextValue.SetValue(Fenced);
        Source := TextValue.AsToken();
        Result := Executor.ApplyOperation("Transform Operation ori"::"Parse JSON", Source, '', '');
        Assert.IsTrue(Result.IsObject(), 'Fenced JSON is parsed');
        Result.AsObject().Get('a', Value);
        Assert.AreEqual(1, Value.AsValue().AsInteger(), 'Fenced value');
        Source.ReadFrom('{"b":2}');
        Result := Executor.ApplyOperation("Transform Operation ori"::"Parse JSON", Source, '', '');
        Assert.IsTrue(Result.IsObject(), 'An object source is copied');
        Source.ReadFrom('null');
        Result := Executor.ApplyOperation("Transform Operation ori"::"Parse JSON", Source, '', '');
        Assert.IsTrue(Result.AsValue().IsNull(), 'Null stays null');
    end;

    /// <summary>ParseJsonRejectsInvalidAndScalarText (#193).</summary>
    [Test]
    procedure Scenario_193_ParseJsonRejectsInvalidAndScalarText()
    var
        TextValue: JsonValue;
        Source: JsonToken;
        Result: JsonToken;
    begin
        // Issue #193 invalid input | Risk: None
        TextValue.SetValue('not json {');
        Source := TextValue.AsToken();
        asserterror Result := Executor.ApplyOperation("Transform Operation ori"::"Parse JSON", Source, '', '');
        if GlobalLanguage() = 1039 then
            Assert.ExpectedError('upprunatextinn er ekki gilt JSON')
        else
            Assert.ExpectedError('not valid JSON');
        TextValue.SetValue('42');
        Source := TextValue.AsToken();
        asserterror Result := Executor.ApplyOperation("Transform Operation ori"::"Parse JSON", Source, '', '');
        if GlobalLanguage() = 1039 then
            Assert.ExpectedError('verður að innihalda JSON hlut eða fylki')
        else
            Assert.ExpectedError('JSON object or array');
    end;

    /// <summary>TransformStepDeliversParsedObjectToTarget (#193).</summary>
    [Test]
    procedure Scenario_193_TransformStepDeliversParsedObject()
    var
        Step: Record "Playbook Step ori";
        Input: JsonObject;
        Output: JsonObject;
        Token: JsonToken;
        ResponseText: Text;
        ErrorText: Text;
    begin
        // Issue #193 AC: whole-value text reply becomes an object a later step can pass on | Risk: None
        CreateTransform(Step);
        AddMapping(Step, 10000, 'documentData', 'reply', "Transform Operation ori"::"Parse JSON");
        Input.Add('reply', '{"header":{"number":"INV-1"}}');
        Assert.IsTrue(Executor.Execute(Step, Input, ResponseText, ErrorText), ErrorText);
        Output.ReadFrom(ResponseText);
        Output.Get('documentData', Token);
        Assert.IsTrue(Token.IsObject(), 'documentData is an object, not text');
        Lib.Cleanup(Step."Playbook Code");
    end;

    /// <summary>TransformSourceExpandsIterationIndex (#212).</summary>
    [Test]
    procedure Scenario_212_SourcePathExpandsIterationIndex()
    var
        Step: Record "Playbook Step ori";
        Workspace: Codeunit "Playbook Workspace ori";
        Input: JsonObject;
        Output: JsonObject;
        Token: JsonToken;
        Inner: JsonToken;
        ResponseText: Text;
        ErrorText: Text;
    begin
        // Issue #212 AC: @50.@_iter.reply reads the same item of an earlier forEach step | Risk: Workspace is single instance
        Workspace.SetValue('50.0.reply', '{"n":"first"}');
        Workspace.SetValue('50.1.reply', '{"n":"second"}');
        Workspace.SetValue('_iter', '1');
        CreateTransform(Step);
        AddMapping(Step, 10000, 'documentData', '@50.@_iter.reply', "Transform Operation ori"::"Parse JSON");
        Assert.IsTrue(Executor.Execute(Step, Input, ResponseText, ErrorText), ErrorText);
        Output.ReadFrom(ResponseText);
        Output.Get('documentData', Token);
        Assert.IsTrue(Token.IsObject(), 'documentData is an object');
        Token.AsObject().Get('n', Inner);
        Assert.AreEqual('second', Inner.AsValue().AsText(), 'Item of iteration 1 is read');
        Workspace.SetValue('_iter', '0');
        Assert.IsTrue(Executor.Execute(Step, Input, ResponseText, ErrorText), ErrorText);
        Output.ReadFrom(ResponseText);
        Output.Get('documentData', Token);
        Token.AsObject().Get('n', Inner);
        Assert.AreEqual('first', Inner.AsValue().AsText(), 'Item of iteration 0 is read');
        Lib.Cleanup(Step."Playbook Code");
    end;

    /// <summary>Standalone iteration references copy the workspace index at both zero and one.</summary>
    [Test]
    procedure Scenario_212_StandaloneIterCopiesWorkspaceIndex()
    var
        Step: Record "Playbook Step ori";
        Workspace: Codeunit "Playbook Workspace ori";
        Input: JsonObject;
        Output: JsonObject;
        Token: JsonToken;
        ResponseText: Text;
        ErrorText: Text;
        Index: Integer;
    begin
        // Issue #212 regression | Time: independent of Today/WorkDate | Risk: Workspace is single instance
        // [GIVEN] A Copy mapping reads the current iteration directly from the workspace.
        CreateTransform(Step);
        AddMapping(Step, 10000, 'index', '@_iter', "Transform Operation ori"::Copy);
        for Index := 0 to 1 do begin
            Workspace.SetValue('_iter', Format(Index, 0, 9));

            // [WHEN] The Transform executes with no input fields.
            Assert.IsTrue(Executor.Execute(Step, Input, ResponseText, ErrorText), ErrorText);

            // [THEN] The copied value is the workspace index, including zero.
            Output.ReadFrom(ResponseText);
            Output.Get('index', Token);
            Assert.AreEqual(Format(Index, 0, 9), Token.AsValue().AsText(), 'Standalone @_iter reads the workspace');
        end;
        Lib.Cleanup(Step."Playbook Code");
    end;

    /// <summary>MissingIterationItemFailsWithPath (#212).</summary>
    [Test]
    procedure Scenario_212_MissingIterationItemFails()
    var
        Step: Record "Playbook Step ori";
        Workspace: Codeunit "Playbook Workspace ori";
        Input: JsonObject;
        ResponseText: Text;
        ErrorText: Text;
    begin
        // Issue #212 invalid input: iteration without an item fails and names the path | Risk: None
        Workspace.SetValue('50.0.reply', '{}');
        Workspace.SetValue('_iter', '5');
        CreateTransform(Step);
        AddMapping(Step, 10000, 'documentData', '@50.@_iter.reply', "Transform Operation ori"::Copy);
        Assert.IsFalse(Executor.Execute(Step, Input, ResponseText, ErrorText), 'Missing item fails');
        Assert.IsTrue(ErrorText.Contains('@50.@_iter.reply'), 'Error names the source path');
        Lib.Cleanup(Step."Playbook Code");
    end;

    /// <summary>MissingSourceReturnsFailureWithoutPartialOutput.</summary>
    [Test]
    procedure Scenario_AC42_MissingSourceReturnsFailureWithoutPartialOutput()
    var
        Step: Record "Playbook Step ori";
        Input: JsonObject;
        ResponseText: Text;
        ErrorText: Text;
    begin
        // Story #155, AC4.2 | Time: independent of Today/WorkDate | Risk: None
        CreateTransform(Step);
        AddMapping(Step, 10000, 'first', 'known', "Transform Operation ori"::Copy);
        AddMapping(Step, 20000, 'second', 'missing', "Transform Operation ori"::Copy);
        Input.Add('known', 7);
        Assert.IsFalse(Executor.Execute(Step, Input, ResponseText, ErrorText), 'Missing input fails');
        Assert.AreEqual('', ResponseText, 'No partial output escapes');
        Assert.IsTrue(ErrorText.Contains('missing'), 'Error identifies source');
        Lib.Cleanup(Step."Playbook Code");
    end;

    /// <summary>RunnerTransformsArrayWithoutDispatchingTheStep.</summary>
    [Test]
    procedure Scenario_AC44_RunnerTransformsArrayWithoutDispatchingTheStep()
    var
        FirstStep: Record "Playbook Step ori";
        Step: Record "Playbook Step ori";
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        Runner: Codeunit "Playbook Runner ori";
        Workspace: Codeunit "Playbook Workspace ori";
        InitialRequest: BigText;
        Response: BigText;
        InstanceId: Guid;
        Token: JsonToken;
        Rows: JsonArray;
        Row: JsonToken;
        Amount: JsonToken;
    begin
        // Story #155, AC4.4 | Time: independent of Today/WorkDate | Risk: Workspace seeding legitimately dispatches WhoAmI
        CreateTransform(FirstStep);
        FirstStep.SetRequestTemplate('{"rows":[{"amount":12.5},{"amount":-8}]}');
        FirstStep."Next Step No. (Success)" := 20;
        FirstStep.Modify(true);
        AddMapping(FirstStep, 10000, 'result', 'rows', "Transform Operation ori"::Copy);
        Step.Init();
        Step."Playbook Code" := FirstStep."Playbook Code";
        Step."Step No." := 20;
        Step."Step Kind" := Step."Step Kind"::Transform;
        Step."Iterate Source Step No." := 10;
        Step."Iterate Array Path" := 'result';
        Step."Stop On Item Error" := true;
        Step.Insert(true);
        AddMapping(Step, 10000, 'amount', 'amount', "Transform Operation ori"::Negate);
        Commit();
        Runner.Run(FirstStep."Playbook Code", InitialRequest, Response, InstanceId);
        Instance.Get(InstanceId);
        Assert.AreEqual(Instance.Status::Completed, Instance.Status, 'Blank message type must never be dispatched for Transform');
        Assert.AreEqual(3, Instance."Steps Executed", 'One source plus two transformed items');
        Assert.IsTrue(Workspace.GetToken('20.result', Token), 'Transform aggregate is available downstream');
        Rows := Token.AsArray();
        Assert.AreEqual(2, Rows.Count(), 'Both rows retained');
        Rows.Get(0, Row);
        Row.AsObject().Get('amount', Amount);
        Assert.AreEqual(-12.5, Amount.AsValue().AsDecimal(), 'First mapped amount');
        Rows.Get(1, Row);
        Row.AsObject().Get('amount', Amount);
        Assert.AreEqual(8, Amount.AsValue().AsDecimal(), 'Second mapped amount');
        StepLog.SetRange("Instance ID", InstanceId);
        StepLog.SetRange("Step Kind", StepLog."Step Kind"::Transform);
        Assert.AreEqual(3, StepLog.Count(), 'Every log identifies Transform');
        Lib.Cleanup(FirstStep."Playbook Code");
        Commit();
    end;

    /// <summary>Preview retains its seeded-only contract even when local Transform definitions exist.</summary>
    [Test]
    procedure Scenario_AC44_PreviewDoesNotRunTransformDefinitions()
    var
        Step: Record "Playbook Step ori";
        Instance: Record "Playbook Instance ori";
        TempArgument: Record "Message Argument ori" temporary;
        DispatchHelper: Codeunit "Orch Dispatch Helper ori";
        Request: JsonObject;
        Response: JsonObject;
        Initial: JsonObject;
        Token: JsonToken;
    begin
        // Story #155, AC4.4 | Time: independent of Today/WorkDate | Risk: Preview seeds WhoAmI through its established dispatch
        CreateTransform(Step);
        AddMapping(Step, 10000, 'amount', 'amount', "Transform Operation ori"::Negate);
        Initial.Add('amount', 12.5);
        Request.Add('initialRequest', Initial);
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
        Commit();
        DispatchHelper.Execute("Message Type ori"::"Orchestrator.Workspace.Preview", TempArgument);
        Response := TempArgument.GetResponseJson();
        Assert.IsTrue(Response.Get('_initial', Token), 'Preview preserves initial input');
        Token.AsObject().Get('amount', Token);
        Assert.AreEqual(12.5, Token.AsValue().AsDecimal(), 'Preview must not transform the seed');
        Assert.IsFalse(Response.Contains('10'), 'Preview must not claim a step result');
        Instance.SetRange("Playbook Code", Step."Playbook Code");
        Assert.IsTrue(Instance.IsEmpty(), 'Preview must not start a saved playbook');
        Lib.Cleanup(Step."Playbook Code");
        Commit();
    end;

    /// <summary>Verify warns on declared string output feeding an object or array, including iteration references.</summary>
    [Test]
    procedure Scenario_AC02_StringReferenceToObject_Warns()
    begin
        // Issue #193, AC02 | Time: independent of Today/WorkDate | Risk: None
        CheckStringReference('{"initialRequest":"@10.playbookCode"}', false, false, false, 1033, 1);
        CheckStringReference('{"initialRequest":"@10.@_iter.playbookCode"}', true, false, false, 1033, 1);
        CheckStringReference('{"initialRequest":"@10.0.playbookCode"}', true, false, false, 1033, 1);
        CheckStringReference('{"fieldNumbers":"@10.playbookCode"}', false, true, false, 1033, 1);
    end;

    /// <summary>Literal objects, non-string or unknown output and converted Transform output do not warn.</summary>
    [Test]
    procedure Scenario_AC02_ObjectAndUnknownReferences_NoWarning()
    begin
        // Issue #193, AC02 | Time: independent of Today/WorkDate | Risk: None
        CheckStringReference('{"initialRequest":{}}', false, false, false, 1033, 0);
        CheckStringReference('{"initialRequest":null}', false, false, false, 1033, 0);
        CheckStringReference('{"initialRequest":"@10.findings"}', false, false, false, 1033, 0);
        CheckStringReference('{"initialRequest":"@10.unknown"}', false, false, false, 1033, 0);
        CheckStringReference('{"initialRequest":"@_initial.documentData"}', false, false, false, 1033, 0);
        CheckStringReference('{"initialRequest":"prefix @10.playbookCode"}', false, false, false, 1033, 0);
        CheckStringReference('{"initialRequest":"@10.playbookCode suffix"}', false, false, false, 1033, 0);
        CheckStringReference('{"playbookCode":"@10.playbookCode"}', false, false, false, 1033, 0);
        CheckStringReference('{"initialRequest":"@10.result"}', false, false, true, 1033, 0);
    end;

    /// <summary>The warning and conversion advice are localized, and disabled steps never block.</summary>
    [Test]
    procedure Scenario_AC02_StringWarning_LocalizedAndDisabled()
    begin
        // Issue #193, AC02 | Time: independent of Today/WorkDate | Risk: None
        CheckStringReference('{"initialRequest":"@10.playbookCode"}', false, false, false, 1039, 1);
    end;

    local procedure CheckStringReference(Template: Text; ForEachSource: Boolean; ArrayParameter: Boolean; ParsedSource: Boolean; LanguageId: Integer; ExpectedCount: Integer)
    var
        SourceStep: Record "Playbook Step ori";
        TargetStep: Record "Playbook Step ori";
        Verify: Codeunit "Playbook Verify ori";
        Findings: JsonArray;
        Finding: JsonToken;
        Value: JsonToken;
        Code: Code[20];
        Count: Integer;
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        Code := CopyStr('P193-' + DelChr(Format(CreateGuid(), 0, 4), '=', '{}-'), 1, 20);
        Lib.CreatePlaybook(Code);
        Lib.AddStep(Code, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.Playbook.Verify", '{}', 0, '', 0);
        SourceStep.Get(Code, 10);
        if ForEachSource then
            SourceStep."Iterate Array Path" := 'result';
        if ParsedSource then begin
            SourceStep.Validate("Step Kind", SourceStep."Step Kind"::Transform);
            SourceStep.SetRequestTemplate('{"reply":"{\"header\":{}}"}');
            AddMapping(SourceStep, 10000, 'result', 'reply', "Transform Operation ori"::"Parse JSON");
        end;
        SourceStep.Modify(true);
        if ArrayParameter then
            Lib.AddStep(Code, 20, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Records.Get", Template, 0, '', 0)
        else
            Lib.AddStep(Code, 20, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.Playbook.Run", Template, 0, '', 0);
        TargetStep.Get(Code, 20);
        TargetStep.Disabled := LanguageId = 1039;
        TargetStep.Modify(true);
        // [WHEN] The normal Verify entry point collects all step and template checks.
        Verify.GetFindings(Code, Findings);
        // [THEN] Only proved string-to-object mismatches receive this warning.
        foreach Finding in Findings do begin
            Finding.AsObject().Get('code', Value);
            if Value.AsValue().AsText() = 'StringReferenceToObject' then begin
                Count += 1;
                Finding.AsObject().Get('severity', Value);
                Assert.AreEqual('warning', Value.AsValue().AsText(), 'A type mismatch is a warning');
                Finding.AsObject().Get('stepNo', Value);
                Assert.AreEqual(20, Value.AsValue().AsInteger(), 'Warning names the consumer');
                Finding.AsObject().Get('message', Value);
                if LanguageId = 1039 then begin
                    Assert.IsTrue(Value.AsValue().AsText().StartsWith('Skref 20'), 'Icelandic warning');
                    Assert.IsTrue(Finding.AsObject().Contains('stepDisabled'), 'Disabled warning is informational');
                end else
                    Assert.IsTrue(Value.AsValue().AsText().StartsWith('Step 20'), 'English warning');
                Finding.AsObject().Get('nextStep', Value);
                if LanguageId = 1039 then
                    Assert.IsTrue(Value.AsValue().AsText().Contains('Þátta JSON'), 'Icelandic conversion advice')
                else
                    Assert.IsTrue(Value.AsValue().AsText().Contains('Parse JSON'), 'English conversion advice');
            end;
        end;
        Assert.AreEqual(ExpectedCount, Count, 'StringReferenceToObject count: ' + Template);
        Lib.Cleanup(Code);
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure CreateTransform(var Step: Record "Playbook Step ori")
    var
        Code: Code[20];
    begin
        Code := CopyStr('T' + DelChr(Format(CreateGuid(), 0, 4), '=', '{}-'), 1, MaxStrLen(Code));
        Lib.CreatePlaybook(Code);
        Step.Init();
        Step."Playbook Code" := Code;
        Step."Step No." := 10;
        Step."Step Kind" := Step."Step Kind"::Transform;
        Step.Insert(true);
    end;

    local procedure AddMapping(Step: Record "Playbook Step ori"; LineNo: Integer; Target: Text[250]; Source: Text[250]; Operation: Enum "Transform Operation ori")
    var
        Mapping: Record "Playbook Transform ori";
    begin
        Mapping.Init();
        Mapping."Playbook Code" := Step."Playbook Code";
        Mapping."Step No." := Step."Step No.";
        Mapping."Line No." := LineNo;
        Mapping."Target Path" := Target;
        Mapping."Source Path" := Source;
        Mapping.Operation := Operation;
        Mapping.Insert(true);
    end;

    /// <summary>Verifies ArithmeticPrecisionProbe for the approved numeric contract.</summary>
    [Test]
    procedure Scenario_428_AC1_ArithmeticPrecisionProbe()
    var
        Left: Decimal;
        Right: Decimal;
        Product: Decimal;
    begin
        Evaluate(Left, '123456789.123456789', 9);
        Evaluate(Right, '1.000000001', 9);
        Product := Left * Right;
        Assert.AreEqual(123456789.246913578, Product, 'Measured BC 29 arithmetic limit: multiplication truncates to 18 significant digits.');
    end;

    /// <summary>Verifies PreciseTextAndSmallNumbers for the approved numeric contract.</summary>
    [Test]
    procedure Scenario_428_AC1_PreciseTextAndSmallNumbers()
    var
        Step: Record "Playbook Step ori";
    begin
        Assert.IsTrue(GlobalLanguage() in [1033, 1039], 'Real en-US or is-IS session');
        CreateTransform(Step);
        AssertValue(Step, "Transform Operation ori"::Add, '{"a":"0.100000000000000001"}', '0', '', '{"r":"0.100000000000000001"}');
        AssertDecimal(Step, "Transform Operation ori"::Add, '{"a":123456789012345}', '0', '', 123456789012345.0);
        AssertDecimal(Step, "Transform Operation ori"::Add, '{"a":0.1}', '0.2', '', 0.3);
        AssertDecimal(Step, "Transform Operation ori"::Add, '{"a":0.0000001}', '0', '', 0.0000001);
        AssertDecimal(Step, "Transform Operation ori"::Multiply, '{"a":0.0000001}', '0.1', '', 0.00000001);
        AssertDecimal(Step, "Transform Operation ori"::Subtract, '{"a":-0.0000001}', '0.0000001', '', -0.0000002);
        AssertRefused(Step, "Transform Operation ori"::Add, '{"a":"1E-07"}', '0', '', 'a');
        AssertValue(Step, "Transform Operation ori"::Multiply, '{"a":"123456789.123456789"}', '1', '', '{"r":"123456789.123456789"}');
        AssertRefused(Step, "Transform Operation ori"::Add, '{"a":"123456789.123456789"}', '0.000000000000000001', '', 'a');
        AssertRefused(Step, "Transform Operation ori"::Subtract, '{"a":"123456789.123456789"}', '0.000000000000000001', '', 'a');
        AssertRefused(Step, "Transform Operation ori"::Sum, '{"a":[{"v":"123456789.123456789"},{"v":"0.000000000000000001"}]}', 'v', '', '');
        Lib.Cleanup(Step."Playbook Code");
    end;

    /// <summary>Verifies PreciseResultsThroughRunner for the approved numeric contract.</summary>
    [Test]
    procedure Scenario_428_AC1_PreciseResultsThroughRunner()
    var
        Step: Record "Playbook Step ori";
        NextStep: Record "Playbook Step ori";
        Instance: Record "Playbook Instance ori";
        Runner: Codeunit "Playbook Runner ori";
        Workspace: Codeunit "Playbook Workspace ori";
        Request: BigText;
        Response: BigText;
        InstanceId: Guid;
        Token: JsonToken;
    begin
        CreateTransform(Step);
        Step.SetRequestTemplate('{"a":"0.100000000000000001","small":0.0000001}');
        Step."Result Log Paths" := 'r,small';
        Step."Next Step No. (Success)" := 20;
        Step.Modify(true);
        AddArgMapping(Step, 10000, 'r', 'a', "Transform Operation ori"::Add, '0', '');
        AddArgMapping(Step, 20000, 'small', 'small', "Transform Operation ori"::Multiply, '0.1', '');
        NextStep := Step;
        NextStep."Step No." := 20;
        NextStep."Next Step No. (Success)" := 0;
        NextStep.SetRequestTemplate('{}');
        NextStep.Insert(true);
        AddArgMapping(NextStep, 10000, 'r', '@10.r', "Transform Operation ori"::Add, '0', '');
        AddArgMapping(NextStep, 20000, 'small', '@10.small', "Transform Operation ori"::Add, '0', '');
        Commit();
        Runner.Run(Step."Playbook Code", Request, Response, InstanceId);
        Instance.Get(InstanceId);
        Assert.AreEqual(Instance.Status::Completed, Instance.Status, 'Both steps complete: ' + Instance."Error Text");
        Assert.IsTrue(Workspace.GetToken('20.r', Token), 'Next-step precise result');
        Assert.AreEqual('0.100000000000000001', Token.AsValue().AsText(), 'All digits survive runner and next calculation');
        Assert.IsTrue(Workspace.GetToken('20.small', Token), 'Next-step small number');
        Assert.AreEqual(0.00000001, Token.AsValue().AsDecimal(), 'Small numeric result survives runner');
        Lib.Cleanup(Step."Playbook Code");
        Commit();
    end;

    [Test]
    procedure Scenario_428_AC1_AddSubtractMultiply()
    var
        Step: Record "Playbook Step ori";
    begin
        CreateTransform(Step);
        AssertValue(Step, "Transform Operation ori"::Add, '{"a":0.1,"b":0.2}', 'b', '', '{"r":0.3}');
        AssertValue(Step, "Transform Operation ori"::Add, '{"a":"0.1"}', '0.2', '', '{"r":0.3}');
        AssertDecimal(Step, "Transform Operation ori"::Add, '{"a":0}', '0', '', 0);
        AssertValue(Step, "Transform Operation ori"::Subtract, '{"a":2,"b":"5.5"}', 'b', '', '{"r":-3.5}');
        AssertValue(Step, "Transform Operation ori"::Multiply, '{"a":-2.5}', '4', '', '{"r":-10.0}');
        // Beyond 15 significant digits, as text and as a JSON number.
        AssertNumberText(Step, "Transform Operation ori"::Add, '"12345678901234.56"', '0.01', '12345678901234.57');
        AssertNumberText(Step, "Transform Operation ori"::Add, '12345678901234.56', '0.01', '12345678901234.57');
        AssertValue(Step, "Transform Operation ori"::Add, '{"a":"123456789012345.67"}', '0.01', '', '{"r":"123456789012345.68"}');
        // Unreadable inputs and results beyond arithmetic precision are refused, never rounded.
        AssertRefused(Step, "Transform Operation ori"::Add, '{"a":"1234567890123456.78"}', '1', '', 'a');
        AssertRefused(Step, "Transform Operation ori"::Add, '{"a":"0.1234567890123456789"}', '1', '', 'a');
        AssertRefused(Step, "Transform Operation ori"::Multiply, '{"a":"123456789.123456789"}', '1.000000001', '', 'a');
        AssertRefused(Step, "Transform Operation ori"::Add, '{}', '1', '', 'a');
        AssertRefused(Step, "Transform Operation ori"::Add, '{"a":null}', '1', '', 'a');
        AssertRefused(Step, "Transform Operation ori"::Add, '{"a":""}', '1', '', 'a');
        AssertRefused(Step, "Transform Operation ori"::Subtract, '{"a":"0,1"}', '1', '', 'a');
        AssertRefused(Step, "Transform Operation ori"::Subtract, '{"a":true}', '1', '', 'a');
        AssertRefused(Step, "Transform Operation ori"::Multiply, '{"a":[1]}', '1', '', 'a');
        AssertRefused(Step, "Transform Operation ori"::Multiply, '{"a":1,"b":"x"}', 'b', '', 'b');
        AssertRefused(Step, "Transform Operation ori"::Add, '{"a":1}', 'missing', '', 'missing');
        AssertRefused(Step, "Transform Operation ori"::Add, '{"a":1}', '0,5', '', '0,5');
        AssertRefused(Step, "Transform Operation ori"::Add, '{"a":1}', '', '', 'a');
        AssertRefused(Step, "Transform Operation ori"::Add, '{"a":"10000000000000000000000000000000000000000"}', '1', '', 'a');
        AssertRefused(Step, "Transform Operation ori"::Multiply, '{"a":"999999999999999"}', '999999999999999', '', 'a');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_428_AC1_Round()
    var
        Step: Record "Playbook Step ori";
        Direction: Text;
        Number: Decimal;
    begin
        CreateTransform(Step);
        foreach Number in NumberSamples() do
            foreach Direction in DirectionSamples() do
                if Direction = '' then
                    AssertDecimal(Step, "Transform Operation ori"::Round, '{"a":' + Format(Number, 0, 9) + '}', '0.01', '', Round(Number, 0.01))
                else
                    AssertDecimal(Step, "Transform Operation ori"::Round, '{"a":"' + Format(Number, 0, 9) + '"}', '0.01', CopyStr(Direction, 1, 250), Round(Number, 0.01, Direction));
        AssertRefused(Step, "Transform Operation ori"::Round, '{}', '0.01', '', 'a');
        AssertRefused(Step, "Transform Operation ori"::Round, '{"a":null}', '0.01', '', 'a');
        AssertRefused(Step, "Transform Operation ori"::Round, '{"a":"x"}', '0.01', '', 'a');
        AssertRefused(Step, "Transform Operation ori"::Round, '{"a":1}', '', '', 'a');
        AssertRefused(Step, "Transform Operation ori"::Round, '{"a":1}', '0', '', 'a');
        AssertRefused(Step, "Transform Operation ori"::Round, '{"a":1}', '-1', '', 'a');
        AssertRefused(Step, "Transform Operation ori"::Round, '{"a":1}', '1', 'up', 'a');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_428_AC1_SumCountJoin()
    var
        Step: Record "Playbook Step ori";
    begin
        CreateTransform(Step);
        AssertValue(Step, "Transform Operation ori"::Sum, '{"a":[]}', 'v', '', '{"r":0.0}');
        AssertValue(Step, "Transform Operation ori"::Sum, '{"a":[{"v":0.1},{"v":"0.2"},{"v":-1},{"v":0}]}', 'v', '', '{"r":-0.7}');
        AssertValue(Step, "Transform Operation ori"::Sum, '{"a":[{"w":{"v":2}}]}', 'w.v', '', '{"r":2.0}');
        AssertValue(Step, "Transform Operation ori"::Count, '{"a":[]}', '', '', '{"r":0}');
        AssertValue(Step, "Transform Operation ori"::Count, '{"a":[null,"x",{},[1]]}', '', '', '{"r":4}');
        AssertValue(Step, "Transform Operation ori"::"Join Lists", '{"a":[1,"1",[2]],"b":[],"c":[null,1]}', 'b', 'c', '{"r":[1,"1",[2],null,1]}');
        AssertValue(Step, "Transform Operation ori"::"Join Lists", '{"a":[2],"b":[1]}', 'b', '', '{"r":[2,1]}');
        AssertRefused(Step, "Transform Operation ori"::Sum, '{}', 'v', '', 'a');
        AssertRefused(Step, "Transform Operation ori"::Sum, '{"a":null}', 'v', '', 'a');
        AssertRefused(Step, "Transform Operation ori"::Sum, '{"a":{}}', 'v', '', 'a');
        AssertRefused(Step, "Transform Operation ori"::Sum, '{"a":[{"v":1},2]}', 'v', '', 'a[1].v');
        AssertRefused(Step, "Transform Operation ori"::Sum, '{"a":[{"v":1},{}]}', 'v', '', 'a[1].v');
        AssertRefused(Step, "Transform Operation ori"::Sum, '{"a":[{"v":null}]}', 'v', '', 'a[0].v');
        AssertRefused(Step, "Transform Operation ori"::Sum, '{"a":[{"v":"x"}]}', 'v', '', 'a[0].v');
        AssertRefused(Step, "Transform Operation ori"::Sum, '{"a":[]}', '', '', 'a');
        AssertRefused(Step, "Transform Operation ori"::Count, '{}', '', '', 'a');
        AssertRefused(Step, "Transform Operation ori"::Count, '{"a":"[1]"}', '', '', 'a');
        AssertRefused(Step, "Transform Operation ori"::"Join Lists", '{"a":[1]}', 'b', '', 'b');
        AssertRefused(Step, "Transform Operation ori"::"Join Lists", '{"a":[1],"b":[2],"c":null}', 'b', 'c', 'c');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_428_AC1_Default()
    var
        Step: Record "Playbook Step ori";
    begin
        CreateTransform(Step);
        AssertValue(Step, "Transform Operation ori"::Default, '{}', 'x', '', '{"r":"x"}');
        AssertValue(Step, "Transform Operation ori"::Default, '{"a":null}', '', '', '{"r":""}');
        AssertValue(Step, "Transform Operation ori"::Default, '{"a":""}', '5', '', '{"r":"5"}');
        AssertValue(Step, "Transform Operation ori"::Default, '{"a":0}', 'x', '', '{"r":0}');
        AssertValue(Step, "Transform Operation ori"::Default, '{"a":-1}', 'x', '', '{"r":-1}');
        AssertValue(Step, "Transform Operation ori"::Default, '{"a":false}', 'x', '', '{"r":false}');
        AssertValue(Step, "Transform Operation ori"::Default, '{"a":" "}', 'x', '', '{"r":" "}');
        AssertValue(Step, "Transform Operation ori"::Default, '{"a":[]}', 'x', '', '{"r":[]}');
        AssertValue(Step, "Transform Operation ori"::Default, '{"a":{}}', 'x', '', '{"r":{}}');
        AssertRefused(Step, "Transform Operation ori"::Default, '{}', '@_row.nothing', '', '@_row.nothing');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_428_Rule5_RowReferencesFollowLineNo()
    var
        Step: Record "Playbook Step ori";
    begin
        // Inserted in reverse: Line No. decides. "amount" is both an input property and a target.
        CreateTransform(Step);
        AddArgMapping(Step, 30000, 'fallback', 'none', "Transform Operation ori"::Default, '@_row.amount', '');
        AddArgMapping(Step, 20000, 'total', '@_row.amount', "Transform Operation ori"::Add, 'amount', '');
        AddArgMapping(Step, 10000, 'amount', 'amount', "Transform Operation ori"::Multiply, '10', '');
        AssertOutput(Step, '{"amount":2}', '{"amount":20.0,"total":22.0,"fallback":20.0}');
        AssertOutput(Step, '{"amount":3}', '{"amount":30.0,"total":33.0,"fallback":30.0}');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_428_AC2_AC3_WeightExampleThroughRunner()
    var
        Step: Record "Playbook Step ori";
        Total: Decimal;
    begin
        BuildWeightPlaybook(Step, '{"quantity":3,"unitWeight":0.333333},{"quantity":"2","unitWeight":"1.1"},{"quantity":0,"unitWeight":5}', true);
        Total := Round(3 * 0.333333, 0.00001) + Round(2 * 1.1, 0.00001);
        AssertRun(Step."Playbook Code", true, Total, 3);
        Lib.Cleanup(Step."Playbook Code");
        Commit();
    end;

    [Test]
    procedure Scenario_428_ItemErrors_StopOnAndOff()
    var
        Step: Record "Playbook Step ori";
        StepLog: Record "Playbook Step Log ori";
        Instance: Record "Playbook Instance ori";
    begin
        BuildWeightPlaybook(Step, '{"quantity":1,"unitWeight":2},{"quantity":null,"unitWeight":2},{"quantity":3,"unitWeight":2}', true);
        AssertRun(Step."Playbook Code", false, 0, 0);
        Lib.Cleanup(Step."Playbook Code");
        BuildWeightPlaybook(Step, '{"quantity":1,"unitWeight":2},{"quantity":null,"unitWeight":2},{"quantity":3,"unitWeight":2}', false);
        AssertRun(Step."Playbook Code", false, 8, 2);
        Instance.SetRange("Playbook Code", Step."Playbook Code");
        Instance.FindLast();
        StepLog.SetRange("Instance ID", Instance.ID);
        StepLog.SetRange("Step No.", 20);
        StepLog.SetRange(Status, StepLog.Status::Failed);
        Assert.AreEqual(1, StepLog.Count(), 'The failed row keeps its own log entry');
        Lib.Cleanup(Step."Playbook Code");
        Commit();
    end;

    [Test]
    procedure Scenario_428_AC3_SumAndJoinThousandRows()
    var
        Step: Record "Playbook Step ori";
        Rows: TextBuilder;
        Output: JsonObject;
        Token: JsonToken;
        Response: Text;
        ErrorText: Text;
        Index: Integer;
        Input: JsonObject;
    begin
        for Index := 1 to 1000 do begin
            if Index > 1 then
                Rows.Append(',');
            Rows.Append('{"v":0.1,"n":' + Format(Index, 0, 9) + '}');
        end;
        CreateTransform(Step);
        AddArgMapping(Step, 10000, 'total', 'a', "Transform Operation ori"::Sum, 'v', '');
        AddArgMapping(Step, 20000, 'joined', 'a', "Transform Operation ori"::"Join Lists", 'a', '');
        Input.ReadFrom('{"a":[' + Rows.ToText() + ']}');
        Assert.IsTrue(Executor.Execute(Step, Input, Response, ErrorText), ErrorText);
        Output.ReadFrom(Response);
        Output.Get('total', Token);
        Assert.AreEqual(100, Token.AsValue().AsDecimal(), '1000 x 0.1');
        Output.Get('joined', Token);
        Assert.AreEqual(2000, Token.AsArray().Count(), 'Joined length');
        Token.AsArray().Get(1000, Token);
        Token.AsObject().Get('n', Token);
        Assert.AreEqual(1, Token.AsValue().AsInteger(), 'Second list follows the first');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_428_AC7_RefusalIsLocalized()
    var
        Step: Record "Playbook Step ori";
        Input: JsonObject;
        Response: Text;
        ErrorText: Text;
    begin
        CreateTransform(Step);
        AddArgMapping(Step, 10000, 'weight', 'quantity', "Transform Operation ori"::Multiply, '2', '');
        Assert.IsFalse(Executor.Execute(Step, Input, Response, ErrorText), 'Missing value is refused');
        if GlobalLanguage() = 1039 then
            Assert.AreEqual('Umbreytingarskref 10, markslóð weight, röð 0, uppruni quantity: gildið vantar.', ErrorText, 'is-IS refusal')
        else
            Assert.AreEqual('Transform step 10, target weight, row 0, source quantity: the value is missing.', ErrorText, 'en-US refusal');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_428_ExecutesWithViewerPermissionSet()
    var
        Step: Record "Playbook Step ori";
        Playbook: Record "Playbook ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
    begin
        CreateTransform(Step);
        AddArgMapping(Step, 10000, 'r', 'a', "Transform Operation ori"::Add, '1', '');
        LowerPermissions.SetExactPermissionSet('BIFROST PlaybVw ori');
        AssertOutput(Step, '{"a":1}', '{"r":2.0}');
        // The set reads definitions only: a write proves that the lowered permissions are in force.
        Playbook.Code := 'T428DENIED';
        asserterror Playbook.Insert();
        Assert.ExpectedErrorCode('DB:ClientInsertDenied');
        LowerPermissions.SetOutsideO365Scope();
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_428_AC5_ExportImportKeepsNewOperations()
    var
        Step: Record "Playbook Step ori";
        Mapping: Record "Playbook Transform ori";
        Export: Codeunit "Table JSON Export ori";
        Import: Codeunit "Table JSON Import ori";
        Envelope: JsonObject;
        PlaybookCode: Code[20];
        Operation: Integer;
    begin
        CreateTransform(Step);
        PlaybookCode := Step."Playbook Code";
        foreach Operation in PlaybookOnlyOperations() do
            AddArgMapping(Step, Operation * 1000, CopyStr('t' + Format(Operation), 1, 250), 'a', Enum::"Transform Operation ori".FromInteger(Operation), 'b', '=');
        Envelope := Export.ExportPlaybook(PlaybookCode);
        Lib.Cleanup(PlaybookCode);
        Import.ImportPlaybookFromUI(Envelope);
        foreach Operation in PlaybookOnlyOperations() do begin
            Mapping.Get(PlaybookCode, 10, Operation * 1000);
            Assert.AreEqual(Operation, Mapping.Operation.AsInteger(), 'Operation survives the round trip');
            Assert.AreEqual('b', Mapping."Argument 1", 'Argument 1');
            Assert.AreEqual('=', Mapping."Argument 2", 'Argument 2');
        end;
        Lib.Cleanup(PlaybookCode);
    end;

    [Test]
    procedure Scenario_428_CopyPlanRefusesPlaybookOperations()
    var
        RecRef: RecordRef;
        OperationField: FieldRef;
        Operation: Integer;
    begin
        // The retired Copy Plan Field table is opened by number: field 6 is its Operation.
        RecRef.Open(10035578);
        OperationField := RecRef.Field(6);
        for Operation := 0 to 4 do
            OperationField.Validate(Enum::"Transform Operation ori".FromInteger(Operation));
        foreach Operation in PlaybookOnlyOperations() do begin
            asserterror OperationField.Validate(Enum::"Transform Operation ori".FromInteger(Operation));
            Assert.ExpectedErrorCode('Dialog');
        end;
    end;

    [Test]
    procedure Scenario_431_445_XmlAndFormatLinesInOneStep()
    var
        Step: Record "Playbook Step ori";
        TransformVerify: Codeunit "Playbook Transform Verify ori";
        Findings: JsonArray;
        FindingsText: Text;
    begin
        CreateTransform(Step);
        Step.SetRequestTemplate('{"xml":"@_initial.body"}');
        Step.Modify(true);
        AddArgMapping(Step, 10000, 'doc', 'xml', "Transform Operation ori"::"Parse XML", 'o.l', '');
        AddArgMapping(Step, 20000, 'amount', '@_row.doc.o.n', "Transform Operation ori"::"Format Number", '#,##0.00', 'is-IS');
        AddArgMapping(Step, 30000, 'day', '@_row.doc.o.d', "Transform Operation ori"::"Format Date", 'dd.MM.yyyy', '');
        AddArgMapping(Step, 40000, 'reply', '@_row.doc.o', "Transform Operation ori"::"Write XML", 'r', '');
        TransformVerify.CheckStep(Step, Findings);
        Findings.WriteTo(FindingsText);
        Assert.AreEqual('[]', FindingsText, 'Verify accepts the four lines together');
        AssertOutput(Step, '{"xml":"<o><n>1234.5</n><d>2026-02-28</d><l>1</l></o>"}',
            '{"doc":{"o":{"n":"1234.5","d":"2026-02-28","l":["1"]}},"amount":"1.234,50","day":"28.02.2026","reply":"<r><n>1234.5</n><d>2026-02-28</d><l>1</l></r>"}');
        Lib.Cleanup(Step."Playbook Code");
    end;

    // The operations from 5 up belong to playbooks only. Read from the enum, so that a new value is covered too.
    local procedure PlaybookOnlyOperations() Operations: List of [Integer]
    var
        Operation: Integer;
    begin
        foreach Operation in Enum::"Transform Operation ori".Ordinals() do
            if Operation >= 5 then
                Operations.Add(Operation);
        Assert.IsTrue(Operations.Contains("Transform Operation ori"::"Parse XML".AsInteger()) and Operations.Contains("Transform Operation ori"::"Write XML".AsInteger()), 'The XML operations are covered');
    end;

    [Test]
    procedure Scenario_445_AC1_HelpRecipesGiveTheirText()
    var
        Step: Record "Playbook Step ori";
        Help: Codeunit "Help ori";
        Overview: Text;
        Section: Text;
        RecipeCount: Integer;
    begin
        // The expected texts stand here; the help must show the same ones, and no recipe without a test.
        CreateTransform(Step);
        Overview := Help.GetOverview();
        Section := CopyStr(Overview, Overview.IndexOf('Ready recipes.'));
        Section := CopyStr(Section, 1, Section.IndexOf('**Number formats.**'));
        AssertRecipe(Step, Section, RecipeCount, "Transform Operation ori"::"Format Number", '125000', '0.00', '', '125000.00');
        AssertRecipe(Step, Section, RecipeCount, "Transform Operation ori"::"Format Number", '2.345', '0.00', '', '2.35');
        AssertRecipe(Step, Section, RecipeCount, "Transform Operation ori"::"Format Number", '"999999999999999.99"', '0.00', '', '999999999999999.99');
        AssertRecipe(Step, Section, RecipeCount, "Transform Operation ori"::"Format Number", '1234567.5', '#,##0.00', 'is-IS', '1.234.567,50');
        AssertRecipe(Step, Section, RecipeCount, "Transform Operation ori"::"Format Number", '1234567.5', '#,##0.00', 'en-US', '1,234,567.50');
        AssertRecipe(Step, Section, RecipeCount, "Transform Operation ori"::"Format Number", '1234567.5', '#,##0.00', '', '1,234,567.50');
        AssertRecipe(Step, Section, RecipeCount, "Transform Operation ori"::"Format Number", '0', '#,##0.00', 'is-IS', '0,00');
        AssertRecipe(Step, Section, RecipeCount, "Transform Operation ori"::"Format Number", '-1234.5', '#,##0.00', 'is-IS', '-1.234,50');
        AssertRecipe(Step, Section, RecipeCount, "Transform Operation ori"::"Format Number", '42', '00000000', '', '00000042');
        AssertRecipe(Step, Section, RecipeCount, "Transform Operation ori"::"Format Date", '"2026-02-28"', 'dd.MM.yyyy', '', '28.02.2026');
        AssertRecipe(Step, Section, RecipeCount, "Transform Operation ori"::"Format Date", '"2028-02-29"', 'dd.MM.yyyy', '', '29.02.2028');
        AssertRecipe(Step, Section, RecipeCount, "Transform Operation ori"::"Format Date", '"2026-02-28"', 'yyyyMMdd', '', '20260228');
        AssertRecipe(Step, Section, RecipeCount, "Transform Operation ori"::"Format Date", '"2026-02-28"', 'MMMM', 'is-IS', 'febrúar');
        AssertRecipe(Step, Section, RecipeCount, "Transform Operation ori"::"Format Date", '"2026-02-28"', 'MMMM', 'da-DK', 'februar');
        AssertRecipe(Step, Section, RecipeCount, "Transform Operation ori"::"Format Date", '"2026-02-28T13:05:09Z"', 'dd.MM.yyyy HH:mm', '', '28.02.2026 13:05');
        AssertRecipe(Step, Section, RecipeCount, "Transform Operation ori"::"Format Date", '"2026-02-28T13:05:09Z"', 'd. MMMM yyyy HH":"mm', 'da-DK', '28. februar 2026 13:05');
        Assert.AreEqual(RecipeCount, Section.Split('| Format ').Count() - 1, 'Every recipe in the help has a test');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_445_AC2_NumberEdges()
    var
        Step: Record "Playbook Step ori";
        Operation: Enum "Transform Operation ori";
    begin
        CreateTransform(Step);
        Operation := Operation::"Format Number";
        AssertText(Step, Operation, '0', '0.00', '', '0.00');
        AssertText(Step, Operation, '-2.345', '0.00', '', '-2.35');
        AssertText(Step, Operation, '"-12.5"', '0.0', 'is-IS', '-12,5');
        AssertText(Step, Operation, '"999999999999999.99"', '#,##0.00', 'is-IS', '999.999.999.999.999,99');
        AssertText(Step, Operation, '1234567.5', 'N2', '', '1,234,567.50');
        AssertText(Step, Operation, '1234567.5', 'n0', 'en-US', '1,234,568');
        AssertText(Step, Operation, '1234.5', 'F2', 'is-IS', '1234,50');
        AssertText(Step, Operation, '1234.5', 'f0', '', '1235');
        AssertText(Step, Operation, '12.5', '0.00 "kr."', '', '12.50 kr.');
        AssertText(Step, Operation, '12.5', '\k0', '', 'k13');
        // The traps that the help names.
        AssertText(Step, Operation, '0.25', '0%', '', '25%');
        AssertText(Step, Operation, '1234567', '0,', '', '1235');
        AssertText(Step, Operation, '0', '#', '', '');
        AssertRefused(Step, Operation, '{}', '0.00', '', 'a');
        AssertRefused(Step, Operation, '{"a":null}', '0.00', '', 'a');
        AssertRefused(Step, Operation, '{"a":""}', '0.00', '', 'a');
        AssertRefused(Step, Operation, '{"a":"1,5"}', '0.00', '', 'a');
        AssertRefused(Step, Operation, '{"a":true}', '0.00', '', 'a');
        AssertRefused(Step, Operation, '{"a":[1]}', '0.00', '', 'a');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_445_AC2_DateEdges()
    var
        Step: Record "Playbook Step ori";
        Operation: Enum "Transform Operation ori";
        Value: Text;
    begin
        CreateTransform(Step);
        Operation := Operation::"Format Date";
        AssertText(Step, Operation, '"2028-02-29"', 'd. MMMM yyyy', 'is-IS', '29. febrúar 2028');
        AssertText(Step, Operation, '"2028-02-29T00:00:00Z"', 'dd.MM.yyyy', '', '29.02.2028');
        // UTC: Z, both offsets across midnight, and no offset.
        AssertText(Step, Operation, '"2026-02-28T23:30:00Z"', 'yyyy-MM-dd HH:mm', '', '2026-02-28 23:30');
        AssertText(Step, Operation, '"2026-02-28T23:30:00-02:00"', 'dd.MM.yyyy HH:mm', '', '01.03.2026 01:30');
        AssertText(Step, Operation, '"2026-03-01T01:30:00+02:00"', 'dd.MM.yyyy HH:mm', '', '28.02.2026 23:30');
        AssertText(Step, Operation, '"2026-02-28T23:30:00"', 'dd.MM.yyyy HH:mm', '', '28.02.2026 23:30');
        AssertText(Step, Operation, '"2026-07-01T23:30:00.123Z"', 'HH:mm:ss.fff', '', '23:30:00.123');
        AssertText(Step, Operation, '"2026-07-01T13:30:00Z"', 'hh:mm tt', 'en-US', '01:30 PM');
        AssertText(Step, Operation, '"2026-02-28"', 'dd"/"MM', 'is-IS', '28/02');
        AssertText(Step, Operation, '"2026-02-28"', 'dd/MM', 'is-IS', '28.02');
        AssertText(Step, Operation, '"2026-02-28"', 'd \d', '', '28 d');
        AssertRefused(Step, Operation, '{}', 'dd.MM.yyyy', '', 'a');
        AssertRefused(Step, Operation, '{"a":null}', 'dd.MM.yyyy', '', 'a');
        AssertRefused(Step, Operation, '{"a":20260228}', 'dd.MM.yyyy', '', 'a');
        AssertRefused(Step, Operation, '{"a":{}}', 'dd.MM.yyyy', '', 'a');
        // A time format needs a value with a time.
        AssertRefused(Step, Operation, '{"a":"2026-02-28"}', 'dd.MM.yyyy HH:mm', '', 'a');
        foreach Value in '|0001-01-01|0001-01-01T00:00:00Z|2026-02-30|28.02.2026|2026-2-8|2026-02-28T13:05|2026-02-28 13:05:09|2026-02-28T25:00:00Z|2026-02-28T13:05:09z|2026-02-28T13:05:09.Z|2026-02-28T13:05:09+0200'.Split('|') do
            AssertRefused(Step, Operation, '{"a":"' + Value + '"}', 'dd.MM.yyyy', '', 'a');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_445_AC2_LocaleRefusals()
    var
        Step: Record "Playbook Step ori";
        Locale: Text;
    begin
        CreateTransform(Step);
        foreach Locale in 'xx-YY|qqq|ISL|is|en-IS|zz_bad!|a.path|is-IS-and-much-longer-than-a-code'.Split('|') do begin
            AssertRefused(Step, "Transform Operation ori"::"Format Number", '{"a":1}', '0.00', Locale, Locale);
            AssertRefused(Step, "Transform Operation ori"::"Format Date", '{"a":"2026-02-28"}', 'dd.MM', Locale, Locale);
        end;
        AssertText(Step, "Transform Operation ori"::"Format Number", '1.5', '0.0', 'IS-is', '1,5');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_445_AC2_InvalidFormatsAreRefused()
    var
        Step: Record "Playbook Step ori";
        FormatText: Text;
    begin
        CreateTransform(Step);
        foreach FormatText in InvalidNumberFormats() do
            AssertRefused(Step, "Transform Operation ori"::"Format Number", '{"a":1}', FormatText, '', 'a');
        foreach FormatText in InvalidDateFormats() do
            AssertRefused(Step, "Transform Operation ori"::"Format Date", '{"a":"2026-02-28T13:05:09Z"}', FormatText, '', 'a');
        AssertRefusedWith(Step, "Transform Operation ori"::"Format Date", '{"a":"2026-02-28"}', '<Day,2>.<Month,2>.<Year4>', 'dd.MM.yyyy');
        AssertRefusedWith(Step, "Transform Operation ori"::"Format Number", '{"a":1}', '<Precision,2:2><Standard Format,0>', '0.00');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_445_AC3_TextOfALaterStep()
    var
        Step: Record "Playbook Step ori";
        NextStep: Record "Playbook Step ori";
        Instance: Record "Playbook Instance ori";
        Runner: Codeunit "Playbook Runner ori";
        Workspace: Codeunit "Playbook Workspace ori";
        Request: BigText;
        Response: BigText;
        InstanceId: Guid;
        Token: JsonToken;
    begin
        CreateTransform(Step);
        Step.SetRequestTemplate('{"total":125000,"freight":8500}');
        Step."Result Log Paths" := 'total,freight';
        Step."Next Step No. (Success)" := 20;
        Step.Modify(true);
        AddArgMapping(Step, 10000, 'total', 'total', "Transform Operation ori"::"Format Number", '0.00', '');
        AddArgMapping(Step, 20000, 'freight', 'freight', "Transform Operation ori"::"Format Number", '0.00', '');
        NextStep := Step;
        NextStep."Step No." := 20;
        NextStep."Next Step No. (Success)" := 0;
        NextStep."Result Log Paths" := 'note';
        NextStep.SetRequestTemplate('{"note":"Samtals=@10.total;Akstur=@10.freight"}');
        NextStep.Insert(true);
        AddMapping(NextStep, 10000, 'note', 'note', "Transform Operation ori"::Copy);
        Commit();
        Runner.Run(Step."Playbook Code", Request, Response, InstanceId);
        Instance.Get(InstanceId);
        Assert.AreEqual(Instance.Status::Completed, Instance.Status, 'Run: ' + Instance."Error Text");
        Assert.IsTrue(Workspace.GetToken('20.note', Token), 'Note of the later step');
        Assert.AreEqual('Samtals=125000.00;Akstur=8500.00', Token.AsValue().AsText(), 'Texts in a sentence');
        Lib.Cleanup(Step."Playbook Code");
        Commit();
    end;

    [Test]
    procedure Scenario_445_AC4_LocalePerRow()
    var
        Response: Text;
    begin
        // A culture name and a language code behind the reference give the same text, row by row.
        Response := RunLocaleRows('{"v":1234.5,"day":"2026-02-28","loc":"is-IS"},{"v":1234.5,"day":"2026-02-28","loc":"en-US"},{"v":1234.5,"day":"2026-02-28","loc":"da-DK"},{"v":1234.5,"day":"2026-02-28","loc":"ISL"},{"v":1234.5,"day":"2026-02-28","loc":"DAN"}');
        Assert.AreEqual('[{"loc":"is-IS","n":"1.234,50","d":"febrúar"},{"loc":"en-US","n":"1,234.50","d":"February"},{"loc":"da-DK","n":"1.234,50","d":"februar"},{"loc":"ISL","n":"1.234,50","d":"febrúar"},{"loc":"DAN","n":"1.234,50","d":"februar"}]', Response, 'Each row uses its own locale');
    end;

    [Test]
    procedure Scenario_445_AC4b_UnknownAndEmptyReferencesAreRefused()
    var
        Step: Record "Playbook Step ori";
        Locale: Text;
    begin
        CreateTransform(Step);
        AddArgMapping(Step, 10000, 'loc', 'loc', "Transform Operation ori"::Copy, '', '');
        AddArgMapping(Step, 20000, 'r', 'a', "Transform Operation ori"::"Format Number", '0.00', '@_row.loc');
        AssertOutput(Step, '{"a":1.5,"loc":"ISL"}', '{"loc":"ISL","r":"1,50"}');
        AssertOutput(Step, '{"a":1.5,"loc":"DAN"}', '{"loc":"DAN","r":"1,50"}');
        AssertOutput(Step, '{"a":1.5,"loc":"en-US"}', '{"loc":"en-US","r":"1.50"}');
        foreach Locale in '""|" "|"QQQ"|"xx-YY"|"a-culture-name-longer-than-ten"|null|5|true|{}|[]'.Split('|') do
            AssertFormatExecuteRefused(Step, '{"a":1.5,"loc":' + Locale + '}', '@_row.loc:');
        Lib.Cleanup(Step."Playbook Code");
        // Default fills in what is missing.
        CreateTransform(Step);
        AddArgMapping(Step, 10000, 'loc', 'loc', "Transform Operation ori"::Default, 'is-IS', '');
        AddArgMapping(Step, 20000, 'r', 'a', "Transform Operation ori"::"Format Number", '0.00', '@_row.loc');
        AssertOutput(Step, '{"a":1.5}', '{"loc":"is-IS","r":"1,50"}');
        AssertOutput(Step, '{"a":1.5,"loc":""}', '{"loc":"is-IS","r":"1,50"}');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_445_AC4b_LanguageCodeWithoutWindowsLanguage()
    var
        Step: Record "Playbook Step ori";
        Language: Record Language;
    begin
        Language.Init();
        Language.Code := 'T445ZERO';
        Language."Windows Language ID" := 0;
        Language.Insert();
        CreateTransform(Step);
        AddArgMapping(Step, 10000, 'loc', 'loc', "Transform Operation ori"::Copy, '', '');
        AddArgMapping(Step, 20000, 'r', 'a', "Transform Operation ori"::"Format Number", '0.00', '@_row.loc');
        AssertFormatExecuteRefused(Step, '{"a":1.5,"loc":"T445ZERO"}', '@_row.loc:');
        Lib.Cleanup(Step."Playbook Code");
        Language.Delete();
    end;

    [Test]
    procedure Scenario_445_AC4c_SessionLanguageAndRegionDoNotMatter()
    var
        Step: Record "Playbook Step ori";
        CurrentLanguage: Integer;
        LanguageId: Integer;
    begin
        CreateTransform(Step);
        AddArgMapping(Step, 10000, 'n', 'n', "Transform Operation ori"::"Format Number", '#,##0.00', '');
        AddArgMapping(Step, 20000, 'd', 'd', "Transform Operation ori"::"Format Date", 'd. MMMM yyyy', '');
        AddArgMapping(Step, 30000, 't', 't', "Transform Operation ori"::"Format Date", 'd. MMMM yyyy HH:mm', '');
        CurrentLanguage := GlobalLanguage();
        foreach LanguageId in LanguageSamples() do begin
            GlobalLanguage(LanguageId);
            AssertOutput(Step, '{"n":1234567.5,"d":"2026-02-28","t":"2026-02-28T13:05:09Z"}', '{"n":"1,234,567.50","d":"28. February 2026","t":"28. February 2026 13:05"}');
        end;
        GlobalLanguage(CurrentLanguage);
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_445_RefusalIsLocalized()
    var
        Step: Record "Playbook Step ori";
        Input: JsonObject;
        Response: Text;
        ErrorText: Text;
    begin
        CreateTransform(Step);
        AddArgMapping(Step, 10000, 'note', 'a', "Transform Operation ori"::"Format Number", '0.00', 'ISL');
        Input.Add('a', 1);
        Assert.IsFalse(Executor.Execute(Step, Input, Response, ErrorText), 'A language code as constant is refused');
        if GlobalLanguage() = 1039 then
            Assert.AreEqual('Umbreytingarskref 10, markslóð note, röð 0, uppruni ISL: ISL er tungumálakóði í Business Central. Skrifaðu .NET-menningarheitið is-IS í staðinn.', ErrorText, 'is-IS refusal')
        else
            Assert.AreEqual('Transform step 10, target note, row 0, source ISL: the locale ISL is a Business Central language code. Write the .NET culture name is-IS instead.', ErrorText, 'en-US refusal');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_445_FormatsWithViewerPermissionSet()
    var
        Step: Record "Playbook Step ori";
        Playbook: Record "Playbook ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
    begin
        CreateTransform(Step);
        AddArgMapping(Step, 10000, 'loc', 'loc', "Transform Operation ori"::Copy, '', '');
        AddArgMapping(Step, 20000, 'n', 'n', "Transform Operation ori"::"Format Number", '#,##0.00', '@_row.loc');
        AddArgMapping(Step, 30000, 'd', 'd', "Transform Operation ori"::"Format Date", 'd. MMMM', 'is-IS');
        LowerPermissions.SetExactPermissionSet('BIFROST PlaybVw ori');
        AssertOutput(Step, '{"n":1234.5,"d":"2026-02-28","loc":"ISL"}', '{"loc":"ISL","n":"1.234,50","d":"28. febrúar"}');
        Playbook.Code := 'T445DENIED';
        asserterror Playbook.Insert();
        Assert.ExpectedErrorCode('DB:ClientInsertDenied');
        LowerPermissions.SetOutsideO365Scope();
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_445_RenumberFollowsTheCultureReference()
    var
        Step: Record "Playbook Step ori";
        Mapping: Record "Playbook Transform ori";
        NextStep: Record "Playbook Step ori";
    begin
        CreateTransform(Step);
        AddMapping(Step, 10000, 'loc', 'loc', "Transform Operation ori"::Copy);
        NextStep := Step;
        NextStep."Step No." := 20;
        NextStep.Insert(true);
        AddArgMapping(NextStep, 10000, 'n', 'n', "Transform Operation ori"::"Format Number", '0.00', '@10.loc');
        AddArgMapping(NextStep, 20000, 'd', 'd', "Transform Operation ori"::"Format Date", 'dd.MM', '@10.loc');
        AddArgMapping(NextStep, 30000, 'literal', 'n', "Transform Operation ori"::"Replace Text", 'x', '@10.loc');
        Step.Get(Step."Playbook Code", 10);
        Step.Rename(Step."Playbook Code", 15);
        Mapping.Get(Step."Playbook Code", 20, 10000);
        Assert.AreEqual('@15.loc', Mapping."Argument 2", 'Format Number follows the step');
        Mapping.Get(Step."Playbook Code", 20, 20000);
        Assert.AreEqual('@15.loc', Mapping."Argument 2", 'Format Date follows the step');
        Mapping.Get(Step."Playbook Code", 20, 30000);
        Assert.AreEqual('@10.loc', Mapping."Argument 2", 'Literal replacement text is kept');
        Lib.Cleanup(Step."Playbook Code");
    end;

    local procedure InvalidNumberFormats(): List of [Text]
    begin
        exit('|@_row.f|N|F|f|N123|C2|E2|P0|G|abc|0.00}|{0}|"{"0|0"x|0\|..|"0"|0 kr|0x|"<"0'.Split('|'));
    end;

    local procedure InvalidDateFormats(): List of [Text]
    begin
        exit('|@_row.f|d|D|M|y|R|foo|dd.MM.åååå|dd"x|dd\|{dd}|"}"dd|...|"dd"|yyyy-MM-dd K|HH:mm zzz|dd%MM|"<"dd|fffffffff'.Split('|'));
    end;

    local procedure LanguageSamples() Samples: List of [Integer]
    begin
        Samples.Add(1033);
        Samples.Add(1039);
        Samples.Add(1030);
    end;

    local procedure AssertRecipe(Step: Record "Playbook Step ori"; Section: Text; var RecipeCount: Integer; Operation: Enum "Transform Operation ori"; Source: Text; FormatText: Text; Locale: Text; Expected: Text)
    var
        LocaleCell: Text;
    begin
        LocaleCell := 'empty';
        if Locale <> '' then
            LocaleCell := '`' + Locale + '`';
        AssertText(Step, Operation, Source, FormatText, Locale, Expected);
        Assert.IsTrue(Section.Contains(StrSubstNo('| `%1` | `%2` | %3 | `%4` |', Source, FormatText, LocaleCell, Expected)), 'Help shows ' + FormatText + ' ' + Expected);
        RecipeCount += 1;
    end;

    local procedure AssertText(Step: Record "Playbook Step ori"; Operation: Enum "Transform Operation ori"; Source: Text; FormatText: Text; Locale: Text; Expected: Text)
    var
        Input: JsonObject;
        Output: JsonObject;
        Token: JsonToken;
        Response: Text;
        ErrorText: Text;
    begin
        SetSingleMapping(Step, Operation, FormatText, Locale);
        Input.ReadFrom('{"a":' + Source + '}');
        Assert.IsTrue(Executor.Execute(Step, Input, Response, ErrorText), Source + ' ' + FormatText + ': ' + ErrorText);
        Output.ReadFrom(Response);
        Output.Get('r', Token);
        Token.WriteTo(Response);
        Assert.IsTrue(Response.StartsWith('"'), 'The result is always text: ' + Response);
        Assert.AreEqual(Expected, Token.AsValue().AsText(), Source + ' ' + FormatText + ' ' + Locale);
    end;

    local procedure AssertRefusedWith(Step: Record "Playbook Step ori"; Operation: Enum "Transform Operation ori"; InputText: Text; FormatText: Text; DotNetForm: Text)
    var
        Input: JsonObject;
        Response: Text;
        ErrorText: Text;
    begin
        AssertRefused(Step, Operation, InputText, FormatText, '', 'a');
        Input.ReadFrom(InputText);
        Assert.IsFalse(Executor.Execute(Step, Input, Response, ErrorText), 'Refused: ' + FormatText);
        Assert.IsTrue(ErrorText.Contains('.NET') and ErrorText.Contains(' ' + DotNetForm + '.'), 'Names the .NET form: ' + ErrorText);
    end;

    local procedure AssertFormatExecuteRefused(Step: Record "Playbook Step ori"; InputText: Text; Path: Text)
    var
        Input: JsonObject;
        Response: Text;
        ErrorText: Text;
    begin
        Input.ReadFrom(InputText);
        Assert.IsFalse(Executor.Execute(Step, Input, Response, ErrorText), 'Must refuse ' + InputText + ': ' + Response);
        Assert.AreEqual('', Response, 'No partial output');
        Assert.IsTrue(ErrorText.Contains(' 10,') and ErrorText.Contains(' r,') and ErrorText.Contains(' 0,') and ErrorText.Contains(Path), 'Step, target, row and path named: ' + ErrorText);
    end;

    local procedure RunLocaleRows(Rows: Text) Result: Text
    var
        Reader: Record "Playbook Step ori";
        Step: Record "Playbook Step ori";
        Instance: Record "Playbook Instance ori";
        Runner: Codeunit "Playbook Runner ori";
        Workspace: Codeunit "Playbook Workspace ori";
        Request: BigText;
        Response: BigText;
        InstanceId: Guid;
        Token: JsonToken;
    begin
        CreateTransform(Reader);
        Reader.SetRequestTemplate('{"rows":[' + Rows + ']}');
        Reader."Next Step No. (Success)" := 20;
        Reader.Modify(true);
        AddMapping(Reader, 10000, 'result', 'rows', "Transform Operation ori"::Copy);
        Step.Init();
        Step."Playbook Code" := Reader."Playbook Code";
        Step."Step No." := 20;
        Step."Step Kind" := Step."Step Kind"::Transform;
        Step."Iterate Source Step No." := 10;
        Step."Iterate Array Path" := 'result';
        Step."Stop On Item Error" := true;
        Step.Insert(true);
        AddMapping(Step, 10000, 'loc', 'loc', "Transform Operation ori"::Copy);
        AddArgMapping(Step, 20000, 'n', 'v', "Transform Operation ori"::"Format Number", '#,##0.00', '@_current.loc');
        AddArgMapping(Step, 30000, 'd', 'day', "Transform Operation ori"::"Format Date", 'MMMM', '@_row.loc');
        Commit();
        Runner.Run(Step."Playbook Code", Request, Response, InstanceId);
        Instance.Get(InstanceId);
        Assert.AreEqual(Instance.Status::Completed, Instance.Status, 'Run: ' + Instance."Error Text");
        Assert.IsTrue(Workspace.GetToken('20.result', Token), 'Rows');
        Token.WriteTo(Result);
        Lib.Cleanup(Step."Playbook Code");
        Commit();
    end;

    local procedure NumberSamples() Samples: List of [Decimal]
    begin
        Samples.Add(0);
        Samples.Add(2.345);
        Samples.Add(-2.345);
        Samples.Add(1234567890123.4567);
    end;

    local procedure DirectionSamples() Samples: List of [Text]
    begin
        Samples.Add('');
        Samples.Add('=');
        Samples.Add('>');
        Samples.Add('<');
    end;

    local procedure AddArgMapping(Step: Record "Playbook Step ori"; LineNo: Integer; Target: Text[250]; Source: Text[250]; Operation: Enum "Transform Operation ori"; Argument1: Text[250]; Argument2: Text[250])
    var
        Mapping: Record "Playbook Transform ori";
    begin
        AddMapping(Step, LineNo, Target, Source, Operation);
        Mapping.Get(Step."Playbook Code", Step."Step No.", LineNo);
        Mapping."Argument 1" := Argument1;
        Mapping."Argument 2" := Argument2;
        Mapping.Modify(true);
    end;

    local procedure SetSingleMapping(Step: Record "Playbook Step ori"; Operation: Enum "Transform Operation ori"; Argument1: Text; Argument2: Text)
    var
        Mapping: Record "Playbook Transform ori";
    begin
        Mapping.SetRange("Playbook Code", Step."Playbook Code");
        Mapping.DeleteAll(true);
        AddArgMapping(Step, 10000, 'r', 'a', Operation, CopyStr(Argument1, 1, 250), CopyStr(Argument2, 1, 250));
    end;

    local procedure AssertOutput(Step: Record "Playbook Step ori"; InputText: Text; Expected: Text)
    var
        Input: JsonObject;
        Response: Text;
        ErrorText: Text;
    begin
        Input.ReadFrom(InputText);
        Assert.IsTrue(Executor.Execute(Step, Input, Response, ErrorText), InputText + ': ' + ErrorText);
        Assert.AreEqual(Expected, Response, InputText);
    end;

    local procedure AssertValue(Step: Record "Playbook Step ori"; Operation: Enum "Transform Operation ori"; InputText: Text; Argument1: Text; Argument2: Text; Expected: Text)
    begin
        SetSingleMapping(Step, Operation, Argument1, Argument2);
        AssertOutput(Step, InputText, Expected);
    end;

    local procedure AssertDecimal(Step: Record "Playbook Step ori"; Operation: Enum "Transform Operation ori"; InputText: Text; Argument1: Text; Argument2: Text; Expected: Decimal)
    var
        Input: JsonObject;
        Output: JsonObject;
        Token: JsonToken;
        Response: Text;
        ErrorText: Text;
    begin
        SetSingleMapping(Step, Operation, Argument1, Argument2);
        Input.ReadFrom(InputText);
        Assert.IsTrue(Executor.Execute(Step, Input, Response, ErrorText), InputText + ': ' + ErrorText);
        Output.ReadFrom(Response);
        Output.Get('r', Token);
        Assert.AreEqual(Expected, Token.AsValue().AsDecimal(), InputText + ' ' + Argument2);
    end;

    // Digits beyond 15 are compared on the serialized text, so that a floating point step cannot pass.
    local procedure AssertNumberText(Step: Record "Playbook Step ori"; Operation: Enum "Transform Operation ori"; Source: Text; Argument1: Text; Expected: Text)
    begin
        AssertValue(Step, Operation, '{"a":' + Source + '}', Argument1, '', '{"r":' + Expected + '}');
    end;

    local procedure AssertRefused(Step: Record "Playbook Step ori"; Operation: Enum "Transform Operation ori"; InputText: Text; Argument1: Text; Argument2: Text; SourcePath: Text)
    var
        Input: JsonObject;
        Response: Text;
        ErrorText: Text;
    begin
        SetSingleMapping(Step, Operation, Argument1, Argument2);
        Input.ReadFrom(InputText);
        Assert.IsFalse(Executor.Execute(Step, Input, Response, ErrorText), 'Must refuse ' + InputText + ' ' + Argument1 + ': ' + Response);
        Assert.AreEqual('', Response, 'No partial output');
        Assert.IsTrue(ErrorText.Contains(' 10'), 'Step named: ' + ErrorText);
        Assert.IsTrue(ErrorText.Contains(' r,'), 'Target named: ' + ErrorText);
        if SourcePath <> '' then
            Assert.IsTrue(ErrorText.Contains(SourcePath + ':'), 'Source named: ' + ErrorText);
    end;

    local procedure BuildWeightPlaybook(var Step: Record "Playbook Step ori"; Lines: Text; StopOnItemError: Boolean)
    var
        First: Record "Playbook Step ori";
        Total: Record "Playbook Step ori";
    begin
        // Step 10 stands in for the reader of the lines; steps 20 and 30 are the two Transform steps.
        CreateTransform(First);
        First.SetRequestTemplate('{"rows":[' + Lines + ']}');
        First."Next Step No. (Success)" := 20;
        First.Modify(true);
        AddMapping(First, 10000, 'result', 'rows', "Transform Operation ori"::Copy);
        Step.Init();
        Step."Playbook Code" := First."Playbook Code";
        Step."Step No." := 20;
        Step."Step Kind" := Step."Step Kind"::Transform;
        Step."Iterate Source Step No." := 10;
        Step."Iterate Array Path" := 'result';
        Step."Stop On Item Error" := StopOnItemError;
        Step."Next Step No. (Success)" := 30;
        if not StopOnItemError then
            Step."Next Step No. (Failure)" := 30;
        Step.Insert(true);
        AddArgMapping(Step, 10000, 'lineWeight', 'quantity', "Transform Operation ori"::Multiply, 'unitWeight', '');
        AddArgMapping(Step, 20000, 'rounded', '@_row.lineWeight', "Transform Operation ori"::Round, '0.00001', '');
        Total.Init();
        Total."Playbook Code" := First."Playbook Code";
        Total."Step No." := 30;
        Total."Step Kind" := Total."Step Kind"::Transform;
        Total.SetRequestTemplate('{"lines":"@20.result"}');
        Total.Insert(true);
        AddArgMapping(Total, 10000, 'totalWeight', 'lines', "Transform Operation ori"::Sum, 'rounded', '');
    end;

    [Test]
    procedure Scenario_549_AC1_CountOfDirectCollectEqualsTemplateForm()
    var
        Step: Record "Playbook Step ori";
        Findings: JsonArray;
        Output: JsonObject;
    begin
        BuildCollectPlaybook(Step, ThreeRowsTok);
        Step.SetRequestTemplate('{"list":"@collect:20"}');
        Step.Modify(true);
        AddMapping(Step, 10000, 'direct', '@collect:20', "Transform Operation ori"::Count);
        AddMapping(Step, 20000, 'template', 'list', "Transform Operation ori"::Count);
        AddMapping(Step, 30000, 'directRows', '@collect:20', "Transform Operation ori"::Copy);
        AddMapping(Step, 40000, 'templateRows', 'list', "Transform Operation ori"::Copy);
        Findings := VerifyByMessage(Step."Playbook Code");
        Assert.AreEqual(0, Findings.Count(), Format(Findings));

        Output := RunCollectPlaybook(Step."Playbook Code", true);

        Assert.AreEqual(3, Output.GetInteger('direct'), 'Every iteration is counted');
        Assert.AreEqual(3, Output.GetInteger('template'), 'The template form counts the same');
        Assert.AreEqual(Format(Output.GetArray('templateRows')), Format(Output.GetArray('directRows')), 'Same array in the same order');
        Assert.IsTrue(Output.GetArray('directRows').GetObject(2).Contains('_item'), 'The element keeps _item');
        Assert.AreEqual('c', Output.GetArray('directRows').GetObject(2).GetText('n'), 'Iteration order from 0');
        Lib.Cleanup(Step."Playbook Code");
        Commit();
    end;

    [Test]
    procedure Scenario_549_AC2_DirectCollectInSourceAndArguments()
    var
        Step: Record "Playbook Step ori";
        Mapping: Record "Playbook Transform ori";
        Findings: JsonArray;
        Output: JsonObject;
    begin
        BuildCollectPlaybook(Step, ThreeRowsTok);
        Step.SetRequestTemplate('{"a":[{"n":"z"}],"key":"b","text":"q"}');
        Step.Modify(true);
        AddArgMapping(Step, 10000, 'joined', 'a', "Transform Operation ori"::"Join Lists", '@collect:20', '@collect:20');
        AddArgMapping(Step, 20000, 'joinedSource', '@collect:20', "Transform Operation ori"::"Join Lists", 'a', '');
        AddArgMapping(Step, 30000, 'found', 'key', "Transform Operation ori"::Lookup, '@collect:20', 'n');
        Mapping.Get(Step."Playbook Code", Step."Step No.", 30000);
        Mapping."Argument 3" := 'v';
        Mapping.Modify(true);
        AddArgMapping(Step, 40000, 'total', '@collect:20', "Transform Operation ori"::Sum, 'v', '');
        AddArgMapping(Step, 50000, 'filter', '@collect:20', "Transform Operation ori"::"Filter Text", 'n', '');
        AddArgMapping(Step, 60000, 'fallback', '@collect:20', "Transform Operation ori"::Default, 'none', '');
        AddArgMapping(Step, 70000, 'second', '@_initial.gone', "Transform Operation ori"::Default, '@collect:20', '');
        AddArgMapping(Step, 80000, 'constant', '', "Transform Operation ori"::Constant, '@collect:20', '');
        AddArgMapping(Step, 90000, 'replaced', 'text', "Transform Operation ori"::"Replace Text", 'q', '@collect:20');
        Findings := VerifyByMessage(Step."Playbook Code");
        Assert.AreEqual(0, Findings.Count(), Format(Findings));

        Output := RunCollectPlaybook(Step."Playbook Code", true);

        Assert.AreEqual(7, Output.GetArray('joined').Count(), 'One plus three plus three');
        Assert.AreEqual(4, Output.GetArray('joinedSource').Count(), 'Three plus one');
        Assert.AreEqual(2, Output.GetInteger('found'), 'Lookup reads the collected list');
        Assert.AreEqual(6, Output.GetInteger('total'), 'Sum');
        Assert.IsTrue(Output.GetText('filter').Contains('c'), 'Filter Text reads the collected list');
        Assert.AreEqual(3, Output.GetArray('fallback').Count(), 'Default keeps a filled source');
        Assert.AreEqual(3, Output.GetArray('second').Count(), 'Default reads the fallback list');
        Assert.AreEqual('@collect:20', Output.GetText('constant'), 'A constant stays literal');
        Assert.AreEqual('@collect:20', Output.GetText('replaced'), 'Replacement text stays literal');
        Lib.Cleanup(Step."Playbook Code");
        Commit();
    end;

    [Test]
    procedure Scenario_549_AC1_ZeroIterations()
    var
        Step: Record "Playbook Step ori";
        StepLog: Record "Playbook Step Log ori";
        Instance: Record "Playbook Instance ori";
        Output: JsonObject;
    begin
        BuildCollectPlaybook(Step, '');
        AddArgMapping(Step, 10000, 'r', '@collect:20', "Transform Operation ori"::Default, 'none', '');
        Output := RunCollectPlaybook(Step."Playbook Code", true);
        Assert.AreEqual('none', Output.GetText('r'), 'Only Default has a fallback');
        Lib.Cleanup(Step."Playbook Code");

        BuildCollectPlaybook(Step, '');
        AddMapping(Step, 10000, 'r', '@collect:20', "Transform Operation ori"::Count);
        RunCollectPlaybook(Step."Playbook Code", false);
        Instance.SetRange("Playbook Code", Step."Playbook Code");
        Instance.FindLast();
        StepLog.SetRange("Instance ID", Instance.ID);
        StepLog.SetRange("Step No.", 30);
        StepLog.FindLast();
        Assert.IsTrue(StepLog."Error Text".Contains('@collect:20'), StepLog."Error Text");
        Lib.Cleanup(Step."Playbook Code");
        Commit();
    end;

    [Test]
    procedure Scenario_549_AC1_VerifyRefusesPositionsThatCannotWork()
    var
        Step: Record "Playbook Step ori";
    begin
        BuildCollectPlaybook(Step, ThreeRowsTok);
        AssertCollectRefused(Step, "Transform Operation ori"::Add, '@collect:20', '1', '', 'TransformSourceUnknown');
        AssertCollectRefused(Step, "Transform Operation ori"::Add, 'a', '@collect:20', '', 'TransformSourceUnknown');
        AssertCollectRefused(Step, "Transform Operation ori"::Round, '@collect:20', '1', '', 'TransformSourceUnknown');
        AssertCollectRefused(Step, "Transform Operation ori"::"Parse JSON", '@collect:20', '', '', 'TransformSourceUnknown');
        AssertCollectRefused(Step, "Transform Operation ori"::Lookup, '@collect:20', 'a', 'n', 'TransformSourceUnknown');
        AssertCollectRefused(Step, "Transform Operation ori"::"Format Number", 'a', '0', '@collect:20', 'TransformSourceUnknown');
        AssertCollectRefused(Step, "Transform Operation ori"::Count, '@collect:x', '', '', 'TransformSourceUnknown');
        AssertCollectRefused(Step, "Transform Operation ori"::Count, '@collect:', '', '', 'TransformSourceUnknown');
        AssertCollectRefused(Step, "Transform Operation ori"::Count, '@collect:20.n', '', '', 'TransformSourceUnknown');
        AssertCollectRefused(Step, "Transform Operation ori"::Count, '@collect:10', '', '', 'TransformSourceUnknown');
        AssertCollectRefused(Step, "Transform Operation ori"::Count, '@collect:25', '', '', 'StepReferenceNotFound');
        AssertCollectRefused(Step, "Transform Operation ori"::Count, '@collect:30', '', '', 'StepReferenceNotEarlier');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_549_AC1_RenumberFollowsDirectCollect()
    var
        Step: Record "Playbook Step ori";
        Source: Record "Playbook Step ori";
        Mapping: Record "Playbook Transform ori";
    begin
        BuildCollectPlaybook(Step, ThreeRowsTok);
        AddArgMapping(Step, 10000, 'r', '@collect:20', "Transform Operation ori"::"Join Lists", '@collect:20', '@collect:20');
        Source.Get(Step."Playbook Code", 20);
        Source.Rename(Step."Playbook Code", 25);
        Mapping.Get(Step."Playbook Code", 30, 10000);
        Assert.AreEqual('@collect:25', Mapping."Source Path", 'Source Path follows the step');
        Assert.AreEqual('@collect:25', Mapping."Argument 1", 'Argument 1 follows the step');
        Assert.AreEqual('@collect:25', Mapping."Argument 2", 'Argument 2 follows the step');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_549_AC3_HelpSaysHowToPassAllIterations()
    var
        TempArgument: Record "Message Argument ori" temporary;
        DispatchHelper: Codeunit "Orch Dispatch Helper ori";
        Markdown: Text;
    begin
        TempArgument.ID := CreateGuid();
        TempArgument.Insert();
        DispatchHelper.Execute("Message Type ori"::"Help.Orchestrator.Get", TempArgument);
        Markdown := TempArgument.GetResponseJson().GetObject('result').GetText('markdown');
        Assert.IsTrue(Markdown.Contains('To pass all iterations of a forEach step N, use @collect:N as the Source Path'), 'Help names the direct form');
    end;

    local procedure BuildCollectPlaybook(var Step: Record "Playbook Step ori"; Rows: Text)
    var
        First: Record "Playbook Step ori";
        Each: Record "Playbook Step ori";
    begin
        CreateTransform(First);
        First.SetRequestTemplate('{"rows":[' + Rows + ']}');
        First."Next Step No. (Success)" := 20;
        First.Modify(true);
        AddMapping(First, 10000, 'result', 'rows', "Transform Operation ori"::Copy);
        Each.Init();
        Each."Playbook Code" := First."Playbook Code";
        Each."Step No." := 20;
        Each."Step Kind" := Each."Step Kind"::Transform;
        Each."Iterate Source Step No." := 10;
        Each."Iterate Array Path" := 'result';
        Each."Result Log Paths" := 'n,v';
        Each."Next Step No. (Success)" := 30;
        Each.Insert(true);
        AddMapping(Each, 10000, 'n', 'n', "Transform Operation ori"::Copy);
        AddMapping(Each, 20000, 'v', 'v', "Transform Operation ori"::Copy);
        Step.Init();
        Step."Playbook Code" := First."Playbook Code";
        Step."Step No." := 30;
        Step."Step Kind" := Step."Step Kind"::Transform;
        Step.Insert(true);
    end;

    local procedure VerifyByMessage(PlaybookCode: Code[20]): JsonArray
    var
        TempArgument: Record "Message Argument ori" temporary;
        DispatchHelper: Codeunit "Orch Dispatch Helper ori";
        Request: JsonObject;
    begin
        Request.Add('playbookCode', PlaybookCode);
        TempArgument.ID := CreateGuid();
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
        DispatchHelper.Execute("Message Type ori"::"Orchestrator.Playbook.Verify", TempArgument);
        exit(TempArgument.GetResponseJson().GetArray('findings'));
    end;

    local procedure RunCollectPlaybook(PlaybookCode: Code[20]; ExpectCompleted: Boolean) Output: JsonObject
    var
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        Runner: Codeunit "Playbook Runner ori";
        InitialRequest: BigText;
        Response: BigText;
        InstanceId: Guid;
    begin
        Commit();
        Runner.Run(PlaybookCode, InitialRequest, Response, InstanceId);
        Instance.Get(InstanceId);
        Assert.AreEqual(ExpectCompleted, Instance.Status = Instance.Status::Completed, 'Run status');
        if not ExpectCompleted then
            exit;
        StepLog.SetRange("Instance ID", InstanceId);
        StepLog.SetRange("Step No.", 30);
        StepLog.FindLast();
        Output.ReadFrom(StepLog.GetResponseReceived());
    end;

    local procedure AssertCollectRefused(Step: Record "Playbook Step ori"; Operation: Enum "Transform Operation ori"; Source: Text[250]; Argument1: Text[250]; Argument2: Text[250]; Expected: Text)
    var
        Mapping: Record "Playbook Transform ori";
        Finding: JsonToken;
        Found: Boolean;
    begin
        Mapping.SetRange("Playbook Code", Step."Playbook Code");
        Mapping.SetRange("Step No.", Step."Step No.");
        Mapping.DeleteAll(true);
        AddArgMapping(Step, 10000, 'r', Source, Operation, Argument1, Argument2);
        foreach Finding in VerifyByMessage(Step."Playbook Code") do
            Found := Found or ((Finding.AsObject().GetText('code') = Expected) and (Finding.AsObject().GetInteger('stepNo') = Step."Step No."));
        Assert.IsTrue(Found, StrSubstNo(ExpectedFindingTok, Expected, Operation, Source, Argument1, Argument2));
    end;

    local procedure AssertRun(PlaybookCode: Code[20]; ExpectCompleted: Boolean; ExpectedTotal: Decimal; ExpectedRows: Integer)
    var
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        Runner: Codeunit "Playbook Runner ori";
        Workspace: Codeunit "Playbook Workspace ori";
        InitialRequest: BigText;
        Response: BigText;
        InstanceId: Guid;
        Token: JsonToken;
        Sum: JsonObject;
    begin
        Commit();
        Runner.Run(PlaybookCode, InitialRequest, Response, InstanceId);
        Instance.Get(InstanceId);
        Assert.AreEqual(ExpectCompleted, Instance.Status = Instance.Status::Completed, 'Run status');
        if ExpectedRows = 0 then begin
            Assert.IsFalse(Workspace.GetToken('30', Token), 'The sum step is not reached');
            exit;
        end;
        Assert.IsTrue(Workspace.GetToken('20.result', Token), 'Rows');
        Assert.AreEqual(ExpectedRows, Token.AsArray().Count(), 'Successful rows only');
        StepLog.SetRange("Instance ID", InstanceId);
        StepLog.SetRange("Step No.", 30);
        Assert.IsTrue(StepLog.FindFirst(), 'Sum step ran');
        Sum.ReadFrom(StepLog.GetResponseReceived());
        Assert.IsTrue(Sum.Get('totalWeight', Token), 'Sum step answer: ' + StepLog.GetResponseReceived());
        Assert.AreEqual(ExpectedTotal, Token.AsValue().AsDecimal(), 'Total equals the AL calculation');
    end;

    [Test]
    procedure Scenario_429_AC1_LookupReturnsTypedValue()
    var
        Step: Record "Playbook Step ori";
    begin
        // Story #429, AC1 rules 1-2 | Time: independent of Today/WorkDate
        AssertLookup(Step, '"A"', '[{"k":"A","v":"C62"},{"k":"B","v":"KGM"}]', '{"r":"C62"}');
        AssertLookup(Step, '"A"', '[{"k":"A","v":12}]', '{"r":12}');
        AssertLookup(Step, '"A"', '[{"k":"A","v":true}]', '{"r":true}');
        AssertLookup(Step, '"A"', '[{"k":"A","v":{"x":[1,null]}}]', '{"r":{"x":[1,null]}}');
        AssertLookup(Step, '"A"', '[{"k":"A","v":null}]', '{"r":null}');
        AssertLookup(Step, '"A"', '[{"k":"A","v":""}]', '{"r":""}');
        AssertLookup(Step, '""', '[{"k":"","v":"blank"},{"k":" ","v":"space"}]', '{"r":"blank"}');
        SetLookup(Step, 'a', 'list', 'fields.Code', 'fields.Std.Code');
        AssertOutput(Step, '{"a":"PCS","list":[{"fields":{"Code":"PCS","Std":{"Code":"H87"}}}]}', '{"r":"H87"}');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_429_AC1_LookupMatchesExactText()
    var
        Step: Record "Playbook Step ori";
        Composed: Text;
        Decomposed: Text;
    begin
        AssertNoMatch(Step, '"pcs"', '"PCS"');
        AssertNoMatch(Step, '"PCS "', '"PCS"');
        AssertNoMatch(Step, '" PCS"', '"PCS"');
        AssertNoMatch(Step, '""', '" "');
        AssertNoMatch(Step, '"ss"', '"ß"');
        AssertNoMatch(Step, '"d"', '"ð"');
        AssertNoMatch(Step, '"ae"', '"æ"');
        Composed[1] := 233;
        Decomposed := 'e';
        Decomposed[2] := 769;
        AssertNoMatch(Step, '"' + Composed + '"', '"' + Decomposed + '"');
        AssertLookup(Step, '"Þæö"', '[{"k":"þæö","v":1},{"k":"Þæö","v":2}]', '{"r":2}');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_429_AC1_LookupNumberAndBooleanKeys()
    var
        Step: Record "Playbook Step ori";
    begin
        AssertMatch(Step, '10', '"10"');
        AssertMatch(Step, '10.0', '"10"');
        AssertMatch(Step, '1e1', '"10"');
        AssertMatch(Step, '10', '10.00');
        AssertMatch(Step, '-0.5', '"-0.5"');
        AssertMatch(Step, '0.0', '"0"');
        AssertMatch(Step, '0.0000001', '"0.0000001"');
        AssertMatch(Step, '123456789.012345', '"123456789.012345"');
        AssertMatch(Step, '9007199254740993', '"9007199254740993"');
        AssertMatch(Step, 'true', '"true"');
        AssertNoMatch(Step, '10', '"10.0"');
        AssertNoMatch(Step, '10', '"010"');
        AssertNoMatch(Step, '0.5', '"0,5"');
        AssertNoMatch(Step, '9007199254740993', '9007199254740992');
        AssertNoMatch(Step, 'true', '"True"');
        AssertNoMatch(Step, 'true', '1');
        // More digits than the platform reads exactly are refused rather than merged with a neighbour.
        AssertLookupRefused(Step, '0.12345678901234567', '[{"k":"x","v":1}]', 'a');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_429_AC1_LookupRefusesNoMatchAndBadLists()
    var
        Step: Record "Playbook Step ori";
        ErrorText: Text;
    begin
        ErrorText := AssertLookupRefused(Step, '"Q7"', '[{"k":"A","v":1}]', 'a');
        Assert.IsTrue(ErrorText.Contains('"Q7"'), 'The value is named: ' + ErrorText);
        AssertLookupRefused(Step, '"A"', '[]', 'a');
        AssertLookupRefused(Step, 'null', '[{"k":"A","v":1}]', 'a');
        AssertLookupRefused(Step, '{"x":1}', '[{"k":"A","v":1}]', 'a');
        AssertLookupRefused(Step, '["A"]', '[{"k":"A","v":1}]', 'a');
        AssertLookupRefused(Step, '"A"', 'null', 'list');
        AssertLookupRefused(Step, '"A"', '{"k":"A","v":1}', 'list');
        AssertLookupRefused(Step, '"A"', '"text"', 'list');
        AssertLookupRefused(Step, '"A"', '[{"k":"A","v":1},7]', 'list[1].k');
        AssertLookupRefused(Step, '"A"', '[{"k":"A","v":1},{"v":1}]', 'list[1].k');
        AssertLookupRefused(Step, '"A"', '[{"k":"A","v":1},{"k":null,"v":1}]', 'list[1].k');
        AssertLookupRefused(Step, '"A"', '[{"k":["A"],"v":1}]', 'list[0].k');
        AssertLookupRefused(Step, '"A"', '[{"k":"A"}]', 'a');
        // An entry without the return property matters only to the value that finds it.
        AssertLookup(Step, '"B"', '[{"k":"A"},{"k":"B","v":2}]', '{"r":2}');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_429_AC1_LookupDuplicates()
    var
        Step: Record "Playbook Step ori";
    begin
        AssertLookup(Step, '"A"', '[{"k":"A","v":"X"},{"k":"A","v":"X"}]', '{"r":"X"}');
        AssertLookup(Step, '"A"', '[{"k":"A","v":{"p":1,"q":[1,2]}},{"k":"A","v":{"q":[1,2],"p":1}}]', '{"r":{"p":1,"q":[1,2]}}');
        AssertLookupRefused(Step, '"A"', '[{"k":"A","v":"X"},{"k":"A","v":"Y"}]', 'a');
        AssertLookupRefused(Step, '"A"', '[{"k":"A","v":10},{"k":"A","v":"10"}]', 'a');
        AssertLookupRefused(Step, '"A"', '[{"k":"A","v":null},{"k":"A","v":""}]', 'a');
        AssertLookupRefused(Step, '"A"', '[{"k":"A","v":[1,2]},{"k":"A","v":[2,1]}]', 'a');
        AssertLookupRefused(Step, '"A"', '[{"k":"A","v":{"p":1}},{"k":"A","v":{"p":1,"q":2}}]', 'a');
        AssertLookupRefused(Step, '"A"', '[{"k":"A","v":"X"},{"k":"A","v":"Y"},{"k":"A","v":"X"}]', 'a');
        AssertLookupRefused(Step, '"A"', '[{"k":"A","v":"X"},{"k":"A"}]', 'a');
        AssertLookup(Step, '"B"', '[{"k":"A","v":"X"},{"k":"A","v":"Y"},{"k":"B","v":"Z"}]', '{"r":"Z"}');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_429_AC1_ChainedDefaultAllowsNoMatch()
    var
        Step: Record "Playbook Step ori";
        ListText: Text;
    begin
        ListText := '"list":[{"k":"A","v":"C62"},{"k":"E","v":""},{"k":"N","v":null}],"other":7}';
        SetLookup(Step, 'a', 'list', 'k', 'v');
        AddArgMapping(Step, 20000, 'unit', '@_row.r', "Transform Operation ori"::Default, 'H87', '');
        AssertOutput(Step, '{"a":"Q",' + ListText, '{"r":null,"unit":"H87"}');
        AssertOutput(Step, '{"a":null,' + ListText, '{"r":null,"unit":"H87"}');
        AssertOutput(Step, '{' + ListText, '{"r":null,"unit":"H87"}');
        AssertOutput(Step, '{"a":"Q","list":[]}', '{"r":null,"unit":"H87"}');
        AssertOutput(Step, '{"a":"A",' + ListText, '{"r":"C62","unit":"C62"}');
        // A matched blank or null is a match, and Default then replaces it as it always does.
        AssertOutput(Step, '{"a":"E",' + ListText, '{"r":"","unit":"H87"}');
        AssertOutput(Step, '{"a":"N",' + ListText, '{"r":null,"unit":"H87"}');
        AssertExecuteRefused(Step, '{"a":"A"}', 'list');
        AssertExecuteRefused(Step, '{"a":["A"],' + ListText, 'a');
        AssertExecuteRefused(Step, '{"a":"A","list":[{"k":"A","v":1},{"k":"A","v":2}]}', 'a');
        AssertExecuteRefused(Step, '{"a":"A","list":[{"k":"A"}]}', 'a');
        // The fallback reference is judged as in any other Default.
        SetArgument1(Step, 20000, '@_row.gone');
        AssertExecuteRefused(Step, '{"a":"Q",' + ListText, '@_row.gone');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_429_AC1_OnlyALaterMatchingDefaultCounts()
    var
        Step: Record "Playbook Step ori";
    begin
        SetLookup(Step, 'a', 'list', 'k', 'v');
        AddArgMapping(Step, 5000, 'early', '@_row.r', "Transform Operation ori"::Default, 'H87', '');
        AssertExecuteRefused(Step, '{"a":"Q","list":[]}', 'a');
        SetLookup(Step, 'a', 'list', 'k', 'v');
        AddArgMapping(Step, 20000, 'unit', '@_row.r.code', "Transform Operation ori"::Default, 'H87', '');
        AssertExecuteRefused(Step, '{"a":"Q","list":[]}', 'a');
        SetLookup(Step, 'a', 'list', 'k', 'v');
        AddArgMapping(Step, 20000, 'unit', 'r', "Transform Operation ori"::Default, 'H87', '');
        AssertExecuteRefused(Step, '{"a":"Q","list":[]}', 'a');
        SetLookup(Step, 'a', 'list', 'k', 'v');
        AddArgMapping(Step, 20000, 'unit', '@_row.r', "Transform Operation ori"::Copy, '', '');
        AssertExecuteRefused(Step, '{"a":"Q","list":[]}', 'a');
        SetLookup(Step, 'a', 'list', 'k', 'v');
        AddArgMapping(Step, 20000, 'r.unit', '@_row.r', "Transform Operation ori"::Default, 'H87', '');
        AssertExecuteRefused(Step, '{"a":"Q","list":[]}', 'a');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_429_AC1_InvalidReferencesAreNotNoMatch()
    var
        Step: Record "Playbook Step ori";
        Source: Text;
        Sources: List of [Text];
    begin
        Sources.Add('a..b');
        Sources.Add('a[x]');
        Sources.Add('@_row.gone');
        Sources.Add('@_nothing.a');
        Sources.Add('@name');
        Sources.Add('');
        foreach Source in Sources do begin
            SetLookup(Step, CopyStr(Source, 1, 250), 'list', 'k', 'v');
            AddArgMapping(Step, 20000, 'unit', '@_row.r', "Transform Operation ori"::Default, 'H87', '');
            AssertExecuteRefused(Step, '{"a":{"b":1},"list":[]}', Source);
        end;
        SetLookup(Step, 'a', 'list', 'k[0]', 'v');
        AssertExecuteRefused(Step, '{"a":"A","list":[]}', 'a');
        SetLookup(Step, 'a', 'list', 'k', '');
        AssertExecuteRefused(Step, '{"a":"A","list":[]}', 'a');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_429_AC1_ThousandRowsIndexTheListOnce()
    var
        Step: Record "Playbook Step ori";
        Counter: Codeunit "Transform Exec Tests ori";
    begin
        // Rule 4: one scan of the 1,000 entries for all 1,000 rows, counted in the real iterating runner.
        BuildLookupPlaybook(Step);
        BindSubscription(Counter);
        AssertLookupRun(Step."Playbook Code", 'first');
        Assert.AreEqual(1, Counter.GetIndexedLists(), 'One index for the whole step execution');
        Assert.AreEqual(1000, Counter.GetIndexedEntries(), 'Every entry is read once');
        // A later run with other list contents never sees the earlier index.
        AssertLookupRun(Step."Playbook Code", 'second');
        Assert.AreEqual(2, Counter.GetIndexedLists(), 'The second run indexes its own list');
        UnbindSubscription(Counter);
        Lib.Cleanup(Step."Playbook Code");
        Commit();
    end;

    [Test]
    procedure Scenario_429_AC1_InputListIsIndexedPerRow()
    var
        Step: Record "Playbook Step ori";
        RowExecutor: Codeunit "Playbook Transform Exec ori";
    begin
        RowExecutor.KeepIndexesBetweenRows();
        SetLookup(Step, 'a', 'list', 'k', 'v');
        AssertRow(RowExecutor, Step, '{"a":"A","list":[{"k":"A","v":1}]}', '{"r":1}');
        AssertRow(RowExecutor, Step, '{"a":"A","list":[{"k":"A","v":2}]}', '{"r":2}');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_429_AC1_EarlierTargetListIsIndexedPerRow()
    var
        Step: Record "Playbook Step ori";
        RowExecutor: Codeunit "Playbook Transform Exec ori";
    begin
        RowExecutor.KeepIndexesBetweenRows();
        SetLookup(Step, 'a', '@_row.copy', 'k', 'v');
        AddArgMapping(Step, 5000, 'copy', 'list', "Transform Operation ori"::Copy, '', '');
        AssertRow(RowExecutor, Step, '{"a":"A","list":[{"k":"A","v":3}]}', '{"copy":[{"k":"A","v":3}],"r":3}');
        AssertRow(RowExecutor, Step, '{"a":"A","list":[{"k":"A","v":4}]}', '{"copy":[{"k":"A","v":4}],"r":4}');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_429_AC1_IterationListIsIndexedPerRow()
    var
        Step: Record "Playbook Step ori";
        RowExecutor: Codeunit "Playbook Transform Exec ori";
        Workspace: Codeunit "Playbook Workspace ori";
        List: JsonToken;
    begin
        RowExecutor.KeepIndexesBetweenRows();
        List.ReadFrom('[{"k":"A","v":5}]');
        Workspace.SetToken('5.0.list', List.Clone());
        List.ReadFrom('[{"k":"A","v":6}]');
        Workspace.SetToken('5.1.list', List.Clone());
        SetLookup(Step, 'a', '@5.@_iter.list', 'k', 'v');
        Workspace.SetValue('_iter', '0');
        AssertRow(RowExecutor, Step, '{"a":"A"}', '{"r":5}');
        Workspace.SetValue('_iter', '1');
        AssertRow(RowExecutor, Step, '{"a":"A"}', '{"r":6}');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_429_AC3_EveryValueSelectsExactlyItsRecords()
    var
        Step: Record "Playbook Step ori";
        FilterValue: Text;
        Samples: List of [Text];
    begin
        // The filter is applied by Data.Records.Get itself, against near misses of every value. Only a database that
        // ignores case may add records, and only those that differ in nothing but case.
        Samples := FilterSamples();
        CreateReasonCodes(Samples);
        foreach FilterValue in Samples do
            AssertSelected(BuildFilter(Step, FilterValue), '|' + FilterValue + '|', FilterValue);
        DeleteReasonCodes();
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_429_AC3_FilterThroughEmbeddedReference()
    var
        Step: Record "Playbook Step ori";
        StepLog: Record "Playbook Step Log ori";
        Initial: JsonObject;
        Rows: JsonArray;
        Expected: List of [Text];
        Samples: List of [Text];
        InstanceId: Guid;
        Index: Integer;
    begin
        Samples := FilterSamples();
        CreateReasonCodes(Samples);
        // Every other value is wanted, twice; the rest are near misses in the same table.
        for Index := 1 to Samples.Count() do
            if Index mod 2 = 1 then begin
                Expected.Add(Samples.Get(Index));
                AddFilterRow(Rows, Samples.Get(Index));
                AddFilterRow(Rows, Samples.Get(Index));
            end;
        CreateTransform(Step);
        Step."Next Step No. (Success)" := 30;
        Step."Result Log Paths" := 'codes';
        Step.SetRequestTemplate('{"unused":1}');
        Step.Modify(true);
        AddArgMapping(Step, 10000, 'codes', '@_initial.rows', "Transform Operation ori"::"Filter Text", 'v', '');
        Lib.AddStep(Step."Playbook Code", 30, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Records.Get",
            '{"tableName":"Reason Code","tableView":"WHERE(Code=FILTER(T429*),Description=FILTER(@10.codes))","take":500}', 0, '', 0);
        Initial.Add('rows', Rows);
        InstanceId := RunWith(Step."Playbook Code", Initial);
        StepLog.SetRange("Instance ID", InstanceId);
        StepLog.SetRange("Step No.", 30);
        Assert.IsTrue(StepLog.FindFirst(), 'The reader ran');
        AddCaseTwins(Expected);
        AssertDescriptions(StepLog.GetResponseReceived(), Expected, 'Embedded filter');
        DeleteReasonCodes();
        Lib.Cleanup(Step."Playbook Code");
        Commit();
    end;

    [Test]
    procedure Scenario_429_AC3_LookupSeparatesCaseTwins()
    var
        FilterStep: Record "Playbook Step ori";
        LookupStep: Record "Playbook Step ori";
        Samples: List of [Text];
        FilterValue: Text;
        FilterText: Text;
        Response: Text;
    begin
        // With or without case in the database, a Lookup in the records that were read finds the exact text.
        Samples.Add('AB');
        Samples.Add('ab');
        Samples.Add('ÞÆÖ');
        Samples.Add('þæö');
        CreateReasonCodes(Samples);
        foreach FilterValue in Samples do begin
            FilterText := BuildFilter(FilterStep, FilterValue);
            AssertSelected(FilterText, '|' + FilterValue + '|', FilterValue);
            Response := ReadReasonCodes(FilterText);
            SetLookup(LookupStep, 'a', 'read.result', 'fields.Description', 'primaryKey.Code');
            AssertOutput(LookupStep, '{"a":"' + FilterValue + '","read":' + Response + '}', '{"r":"T429' + Format(Samples.IndexOf(FilterValue), 0, 9) + '"}');
        end;
        DeleteReasonCodes();
        Lib.Cleanup(FilterStep."Playbook Code");
        Lib.Cleanup(LookupStep."Playbook Code");
    end;

    [Test]
    procedure Scenario_429_AC3_FilterLimits()
    var
        Step: Record "Playbook Step ori";
        Samples: List of [Text];
        FilterValue: Text;
    begin
        Samples.Add('T429 LAST');
        Samples.Add('T429''LAST-LONGEST1');
        CreateReasonCodes(Samples);
        // 1,000 values of 18 characters, one with a quote: 40,000 characters in all, and 2,000 terms.
        FilterValue := ManyValues(Step, 999, 18, 'T429''LAST-LONGEST1', true);
        Assert.AreEqual(40000, StrLen(FilterValue), 'The largest filter');
        AssertSelected(FilterValue, '|T429''LAST-LONGEST1|', 'Largest filter');
        ManyValues(Step, 999, 18, 'T429''''LAST-LONGEST', false);
        // 2,000 terms: two per value, three for a range, and two for a balancing term.
        FilterValue := ManyValues(Step, 999, 6, 'T429 LAST', true);
        AssertSelected(FilterValue, '|T429 LAST|', 'Most values');
        ManyValues(Step, 1000, 6, 'T429 LAST', false);
        ManyValues(Step, 999, 6, 'T429*', false);
        ManyValues(Step, 998, 6, 'T429(', true);
        ManyValues(Step, 999, 6, 'T429(', false);
        DeleteReasonCodes();
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_429_AC1_FilterTextFormAndRefusals()
    var
        Step: Record "Playbook Step ori";
    begin
        CreateTransform(Step);
        SetSingleMapping(Step, "Transform Operation ori"::"Filter Text", 'v', '');
        AssertOutput(Step, '{"a":[{"v":"A*"},{"v":"?"},{"v":"@b"}]}', '{"r":"''A*''..''A*''&??|''?''..''?''&?|''@b''..''@b''&??"}');
        AssertOutput(Step, '{"a":[{"v":"A"},{"v":"B"},{"v":"A"},{"v":"a"},{"v":""}]}', '{"r":"''A''&?|''B''&?|''a''&?|''''"}');
        AssertOutput(Step, '{"a":[{"v":"it''s"}]}', '{"r":"''it''''s''&????"}');
        AssertOutput(Step, '{"a":[{"v":"A("},{"v":"B)"}]}', '{"r":"''A(''&??|''B)''&??"}');
        AssertOutput(Step, '{"a":[{"v":"A("}]}', '{"r":"''A(''&??|''''&'')''"}');
        AssertOutput(Step, '{"a":[{"v":")A"}]}', '{"r":"''''&''(''|'')A''&??"}');
        AssertExecuteRefused(Step, '{"a":[]}', 'a');
        AssertExecuteRefused(Step, '{"a":null}', 'a');
        AssertExecuteRefused(Step, '{"a":"A"}', 'a');
        AssertExecuteRefused(Step, '{}', 'a');
        AssertExecuteRefused(Step, '{"a":[{"v":"A"},"B"]}', 'a[1].v');
        AssertExecuteRefused(Step, '{"a":[{"v":"A"},{"x":"B"}]}', 'a[1].v');
        AssertExecuteRefused(Step, '{"a":[{"v":"A"},{"v":null}]}', 'a[1].v');
        AssertExecuteRefused(Step, '{"a":[{"v":5}]}', 'a[0].v');
        AssertExecuteRefused(Step, '{"a":[{"v":true}]}', 'a[0].v');
        AssertExecuteRefused(Step, '{"a":[{"v":["A"]}]}', 'a[0].v');
        // Text that the database cannot tell from other text is refused, never widened.
        AssertExecuteRefused(Step, '{"a":[{"v":"A"},{"v":"e\u0301"}]}', 'a[1].v');
        AssertExecuteRefused(Step, '{"a":[{"v":"\uFF21"}]}', 'a[0].v');
        AssertExecuteRefused(Step, '{"a":[{"v":"a\u200Bb"}]}', 'a[0].v');
        SetSingleMapping(Step, "Transform Operation ori"::"Filter Text", '', '');
        AssertExecuteRefused(Step, '{"a":[{"v":"A"}]}', 'a');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_429_AC4_RefusalsAreLocalized()
    var
        Step: Record "Playbook Step ori";
        ErrorText: Text;
    begin
        SetLookup(Step, 'a', 'list', 'k', 'v');
        ErrorText := AssertExecuteRefused(Step, '{"a":"Q7","list":[]}', 'a');
        if GlobalLanguage() = 1039 then
            Assert.AreEqual('Umbreytingarskref 10, markslóð r, röð 0, uppruni a: ekkert stak í list hefur k jafnt og "Q7". Bættu við síðari vörpun með aðgerðinni Sjálfgefið gildi sem les @_row.r til að leyfa þetta.', ErrorText, 'is-IS refusal')
        else
            Assert.AreEqual('Transform step 10, target r, row 0, source a: no entry in list has k equal to "Q7". Add a later Default mapping that reads @_row.r to allow this.', ErrorText, 'en-US refusal');
        SetSingleMapping(Step, "Transform Operation ori"::"Filter Text", 'v', '');
        ErrorText := AssertExecuteRefused(Step, '{"a":[]}', 'a');
        if GlobalLanguage() = 1039 then
            Assert.AreEqual('Umbreytingarskref 10, markslóð r, röð 0, uppruni a: listinn er tómur og tóm afmörkun myndi velja allar færslur.', ErrorText, 'is-IS refusal')
        else
            Assert.AreEqual('Transform step 10, target r, row 0, source a: the list is empty, and an empty filter would select all records.', ErrorText, 'en-US refusal');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_429_ExecutesWithViewerPermissionSet()
    var
        Step: Record "Playbook Step ori";
        Playbook: Record "Playbook ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
    begin
        SetLookup(Step, 'a', 'list', 'k', 'v');
        AddArgMapping(Step, 20000, 'unit', '@_row.r', "Transform Operation ori"::Default, 'H87', '');
        AddArgMapping(Step, 30000, 'filter', 'list', "Transform Operation ori"::"Filter Text", 'k', '');
        LowerPermissions.SetExactPermissionSet('BIFROST PlaybVw ori');
        AssertOutput(Step, '{"a":"Q","list":[{"k":"A","v":1}]}', '{"r":null,"unit":"H87","filter":"''A''&?"}');
        // The set reads definitions only: a write proves that the lowered permissions are in force.
        Playbook.Code := 'T429DENIED';
        asserterror Playbook.Insert();
        Assert.ExpectedErrorCode('DB:ClientInsertDenied');
        LowerPermissions.SetOutsideO365Scope();
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_429_ExportImportKeepsArgument3()
    var
        Step: Record "Playbook Step ori";
        Mapping: Record "Playbook Transform ori";
        Export: Codeunit "Table JSON Export ori";
        Import: Codeunit "Table JSON Import ori";
        Envelope: JsonObject;
        EnvelopeText: Text;
        PlaybookCode: Code[20];
    begin
        SetLookup(Step, 'a', 'list', 'k', 'v429');
        AddArgMapping(Step, 20000, 'filter', 'list', "Transform Operation ori"::"Filter Text", 'k', '');
        PlaybookCode := Step."Playbook Code";
        Envelope := Export.ExportPlaybook(PlaybookCode);
        Lib.Cleanup(PlaybookCode);
        Import.ImportPlaybookFromUI(Envelope);
        Mapping.Get(PlaybookCode, 10, 10000);
        Assert.AreEqual(15, Mapping.Operation.AsInteger(), 'Lookup survives');
        Assert.AreEqual('v429', Mapping."Argument 3", 'Argument 3 survives');
        Mapping.Get(PlaybookCode, 10, 20000);
        Assert.AreEqual(16, Mapping.Operation.AsInteger(), 'Filter Text survives');
        Assert.AreEqual('', Mapping."Argument 3", 'Blank Argument 3 survives');
        // A file from before the field existed has no such key: it imports, and the argument is blank.
        Envelope.WriteTo(EnvelopeText);
        Assert.IsTrue(EnvelopeText.Contains('Argument3'), 'The key is exported');
        Lib.Cleanup(PlaybookCode);
        Envelope.ReadFrom(EnvelopeText.Replace(',"Argument3":"v429"', '').Replace(',"Argument3":""', ''));
        Envelope.WriteTo(EnvelopeText);
        Assert.IsFalse(EnvelopeText.Contains('Argument3'), 'The older form has no such key');
        Import.ImportPlaybookFromUI(Envelope);
        Mapping.Get(PlaybookCode, 10, 10000);
        Assert.AreEqual('k', Mapping."Argument 2", 'Other arguments are kept');
        Assert.AreEqual('', Mapping."Argument 3", 'Older files leave the new argument blank');
        Lib.Cleanup(PlaybookCode);
    end;

    [Test]
    procedure Scenario_429_OtherOperationsIgnoreArgument3()
    var
        Step: Record "Playbook Step ori";
        Mapping: Record "Playbook Transform ori";
    begin
        CreateTransform(Step);
        SetSingleMapping(Step, "Transform Operation ori"::Add, '1', '');
        Mapping.Get(Step."Playbook Code", Step."Step No.", 10000);
        Mapping."Argument 3" := '@not..used';
        Mapping.Modify(true);
        AssertOutput(Step, '{"a":1}', '{"r":2.0}');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_429_CopyPlanRefusesLookupAndFilterText()
    var
        RecRef: RecordRef;
        OperationField: FieldRef;
        Operation: Integer;
    begin
        RecRef.Open(10035578);
        OperationField := RecRef.Field(6);
        for Operation := 15 to 16 do begin
            asserterror OperationField.Validate(Enum::"Transform Operation ori".FromInteger(Operation));
            Assert.ExpectedErrorCode('Dialog');
        end;
    end;

    /// <summary>Lists indexed while this instance is bound.</summary>
    /// <returns>Number of list scans.</returns>
    internal procedure GetIndexedLists(): Integer
    begin
        exit(IndexedLists);
    end;

    /// <summary>Entries read by the last list scan.</summary>
    /// <returns>Number of entries.</returns>
    internal procedure GetIndexedEntries(): Integer
    begin
        exit(IndexedEntries);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Playbook Transform Exec ori", OnAfterIndexLookupList, '', false, false)]
    local procedure CountIndexedList(EntryCount: Integer)
    begin
        IndexedLists += 1;
        IndexedEntries := EntryCount;
    end;

    local procedure SetLookup(var Step: Record "Playbook Step ori"; Source: Text[250]; ListPath: Text[250]; MatchProperty: Text[250]; ReturnProperty: Text[250])
    var
        Mapping: Record "Playbook Transform ori";
    begin
        if Step."Playbook Code" = '' then
            CreateTransform(Step);
        Mapping.SetRange("Playbook Code", Step."Playbook Code");
        Mapping.DeleteAll(true);
        AddArgMapping(Step, 10000, 'r', Source, "Transform Operation ori"::Lookup, ListPath, MatchProperty);
        Mapping.Get(Step."Playbook Code", Step."Step No.", 10000);
        Mapping."Argument 3" := ReturnProperty;
        Mapping.Modify(true);
    end;

    local procedure SetArgument1(Step: Record "Playbook Step ori"; LineNo: Integer; Argument1: Text[250])
    var
        Mapping: Record "Playbook Transform ori";
    begin
        Mapping.Get(Step."Playbook Code", Step."Step No.", LineNo);
        Mapping."Argument 1" := Argument1;
        Mapping.Modify(true);
    end;

    local procedure AssertLookup(var Step: Record "Playbook Step ori"; ValueText: Text; ListText: Text; Expected: Text)
    begin
        SetLookup(Step, 'a', 'list', 'k', 'v');
        AssertOutput(Step, '{"a":' + ValueText + ',"list":' + ListText + '}', Expected);
    end;

    local procedure AssertMatch(var Step: Record "Playbook Step ori"; ValueText: Text; KeyText: Text)
    begin
        AssertLookup(Step, ValueText, '[{"k":"other","v":"no"},{"k":' + KeyText + ',"v":"yes"}]', '{"r":"yes"}');
        AssertLookup(Step, KeyText, '[{"k":"other","v":"no"},{"k":' + ValueText + ',"v":"yes"}]', '{"r":"yes"}');
    end;

    local procedure AssertNoMatch(var Step: Record "Playbook Step ori"; ValueText: Text; KeyText: Text)
    begin
        AssertLookupRefused(Step, ValueText, '[{"k":' + KeyText + ',"v":"yes"}]', 'a');
        AssertLookupRefused(Step, KeyText, '[{"k":' + ValueText + ',"v":"yes"}]', 'a');
    end;

    local procedure AssertLookupRefused(var Step: Record "Playbook Step ori"; ValueText: Text; ListText: Text; SourcePath: Text): Text
    begin
        SetLookup(Step, 'a', 'list', 'k', 'v');
        exit(AssertExecuteRefused(Step, '{"a":' + ValueText + ',"list":' + ListText + '}', SourcePath));
    end;

    local procedure AssertExecuteRefused(Step: Record "Playbook Step ori"; InputText: Text; SourcePath: Text) ErrorText: Text
    var
        Input: JsonObject;
        Response: Text;
    begin
        Input.ReadFrom(InputText);
        Assert.IsFalse(Executor.Execute(Step, Input, Response, ErrorText), 'Must refuse ' + InputText + ': ' + Response);
        Assert.AreEqual('', Response, 'No partial output');
        Assert.IsTrue(ErrorText.Contains(' 10,'), 'Step named: ' + ErrorText);
        Assert.IsTrue(ErrorText.Contains(' ' + SourcePath + ': '), 'Source ' + SourcePath + ' named: ' + ErrorText);
    end;

    local procedure AssertRow(var RowExecutor: Codeunit "Playbook Transform Exec ori"; Step: Record "Playbook Step ori"; InputText: Text; Expected: Text)
    var
        Input: JsonObject;
        Response: Text;
        ErrorText: Text;
    begin
        Input.ReadFrom(InputText);
        Assert.IsTrue(RowExecutor.Execute(Step, Input, Response, ErrorText), ErrorText);
        Assert.AreEqual(Expected, Response, InputText);
    end;

    local procedure BuildLookupPlaybook(var Step: Record "Playbook Step ori")
    var
        First: Record "Playbook Step ori";
        Mapping: Record "Playbook Transform ori";
    begin
        CreateTransform(First);
        First."Next Step No. (Success)" := 20;
        First."Result Log Paths" := 'units';
        First.Modify(true);
        AddMapping(First, 10000, 'result', '@_initial.rows', "Transform Operation ori"::Copy);
        AddMapping(First, 20000, 'units', '@_initial.units', "Transform Operation ori"::Copy);
        Step.Init();
        Step."Playbook Code" := First."Playbook Code";
        Step."Step No." := 20;
        Step."Step Kind" := Step."Step Kind"::Transform;
        Step."Iterate Source Step No." := 10;
        Step."Iterate Array Path" := 'result';
        Step."Stop On Item Error" := true;
        Step.Insert(true);
        AddArgMapping(Step, 10000, 'unit', 'u', "Transform Operation ori"::Lookup, '@10.units', 'code');
        Mapping.Get(Step."Playbook Code", 20, 10000);
        Mapping."Argument 3" := 'std';
        Mapping.Modify(true);
    end;

    local procedure AssertLookupRun(PlaybookCode: Code[20]; Prefix: Text)
    var
        Workspace: Codeunit "Playbook Workspace ori";
        Initial: JsonObject;
        Entry: JsonObject;
        Rows: JsonArray;
        Units: JsonArray;
        Token: JsonToken;
        Index: Integer;
    begin
        for Index := 1 to 1000 do begin
            Clear(Entry);
            Entry.Add('u', 'U' + Format(1001 - Index, 0, 9));
            Rows.Add(Entry);
            Clear(Entry);
            Entry.Add('code', 'U' + Format(Index, 0, 9));
            Entry.Add('std', Prefix + Format(Index, 0, 9));
            Units.Add(Entry);
        end;
        Initial.Add('rows', Rows);
        Initial.Add('units', Units);
        RunWith(PlaybookCode, Initial);
        Assert.IsTrue(Workspace.GetToken('20.result', Token), 'Rows');
        Rows := Token.AsArray();
        Assert.AreEqual(1000, Rows.Count(), 'All rows are looked up');
        for Index := 1 to 1000 do begin
            Rows.Get(Index - 1, Token);
            Token.AsObject().Get('unit', Token);
            Assert.AreEqual(Prefix + Format(1001 - Index, 0, 9), Token.AsValue().AsText(), 'Row ' + Format(Index));
        end;
    end;

    local procedure RunWith(PlaybookCode: Code[20]; Initial: JsonObject) InstanceId: Guid
    var
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        Runner: Codeunit "Playbook Runner ori";
        InitialRequest: BigText;
        Response: BigText;
        InitialText: Text;
    begin
        Initial.WriteTo(InitialText);
        InitialRequest.AddText(InitialText);
        Commit();
        Runner.Run(PlaybookCode, InitialRequest, Response, InstanceId);
        Instance.Get(InstanceId);
        StepLog.SetRange("Instance ID", InstanceId);
        StepLog.SetRange(Status, StepLog.Status::Failed);
        if StepLog.FindFirst() then;
        Assert.AreEqual(Instance.Status::Completed, Instance.Status, 'Run status: ' + StepLog."Error Text");
    end;

    // Values with a meaning in a filter, each together with values that a wrongly read filter would also select.
    local procedure FilterSamples() Samples: List of [Text]
    begin
        AddSamples(Samples, 'a|b;a;b;a&b;ab;aXb;a(b;a)b;(a);(a;a);(;);();)(;((a;a))');
        AddSamples(Samples, 'a,b;a*b;*;a*;*b;a?b;?;??;a..b;..;a..;..b;a.b;aa;c');
        AddSamples(Samples, '@ab;AB;a@b;@;@10.codes;<ab;>ab;<>ab;<>;=ab;<=ab;a=b;x,y=FILTER(z);),Code=FILTER(*');
        AddSamples(Samples, 'a"b;"ab";a\b;a\\b;a%1b;%1;a[b]c;a_b;a-b;a#b;a|b&(c*..@d;0;10;1..5');
        AddSamples(Samples, 'ÁÉÍÓÚÝÞÆÖÐ;áéíóúýþæöð;AEIOUYTHAEOD;þ;Þ;th;æ;ae;ð;d;ö;o;á;a´;ß;ss');
        AddSamples(Samples, ' lead;lead;in ner;inner;in  ner;tail;tail ;Smiþ;Smith;TH;fi;ﬁ;œ;oe');
        Samples.Add('');
        Samples.Add('''');
        Samples.Add('''''');
        Samples.Add('a''b');
        Samples.Add('a''''b');
        Samples.Add('''ab''');
        Samples.Add('a''|''b');
        Samples.Add('a;b');
    end;

    local procedure AddSamples(var Samples: List of [Text]; SampleText: Text)
    var
        Sample: Text;
    begin
        foreach Sample in SampleText.Split(';') do
            if not Samples.Contains(Sample) then
                Samples.Add(Sample);
    end;

    local procedure CreateReasonCodes(Samples: List of [Text])
    var
        ReasonCode: Record "Reason Code";
        Index: Integer;
    begin
        DeleteReasonCodes();
        for Index := 1 to Samples.Count() do begin
            ReasonCode.Init();
            ReasonCode.Code := CopyStr('T429' + Format(Index, 0, 9), 1, MaxStrLen(ReasonCode.Code));
            ReasonCode.Description := CopyStr(Samples.Get(Index), 1, MaxStrLen(ReasonCode.Description));
            ReasonCode.Insert(false);
        end;
    end;

    local procedure DeleteReasonCodes()
    var
        ReasonCode: Record "Reason Code";
    begin
        ReasonCode.SetFilter(Code, 'T429*');
        ReasonCode.DeleteAll(false);
    end;

    local procedure AddFilterRow(var Rows: JsonArray; FilterValue: Text)
    var
        Row: JsonObject;
    begin
        Row.Add('v', FilterValue);
        Rows.Add(Row);
    end;

    local procedure BuildFilter(var Step: Record "Playbook Step ori"; FilterValue: Text): Text
    var
        Rows: JsonArray;
    begin
        AddFilterRow(Rows, FilterValue);
        exit(ExecuteFilter(Step, Rows, true));
    end;

    local procedure ExecuteFilter(var Step: Record "Playbook Step ori"; Rows: JsonArray; ExpectSuccess: Boolean): Text
    var
        Input: JsonObject;
        Output: JsonObject;
        Token: JsonToken;
        Response: Text;
        ErrorText: Text;
    begin
        if Step."Playbook Code" = '' then begin
            CreateTransform(Step);
            AddArgMapping(Step, 10000, 'r', 'a', "Transform Operation ori"::"Filter Text", 'v', '');
        end;
        Input.Add('a', Rows);
        Assert.AreEqual(ExpectSuccess, Executor.Execute(Step, Input, Response, ErrorText), 'Filter Text outcome ' + ErrorText);
        if not ExpectSuccess then begin
            Assert.AreEqual('', Response, 'No partial filter');
            Assert.IsTrue(ErrorText.Contains(' 40000 ') and ErrorText.Contains(' 2000 '), 'The limits are named: ' + ErrorText);
            exit('');
        end;
        Output.ReadFrom(Response);
        Output.Get('r', Token);
        exit(Token.AsValue().AsText());
    end;

    local procedure ManyValues(var Step: Record "Playbook Step ori"; ValueCount: Integer; ValueLength: Integer; LastValue: Text; ExpectSuccess: Boolean): Text
    var
        Rows: JsonArray;
        Index: Integer;
    begin
        for Index := 1 to ValueCount do
            AddFilterRow(Rows, PadStr('N' + Format(Index, 0, 9), ValueLength, '-'));
        AddFilterRow(Rows, LastValue);
        exit(ExecuteFilter(Step, Rows, ExpectSuccess));
    end;

    // Wanted is the value between bars, or empty when no record may be selected.
    local procedure AssertSelected(FilterText: Text; Wanted: Text; Context: Text)
    var
        Expected: List of [Text];
    begin
        if Wanted <> '' then
            Expected.Add(CopyStr(Wanted, 2, StrLen(Wanted) - 2));
        AddCaseTwins(Expected);
        AssertDescriptions(ReadReasonCodes(FilterText), Expected, Context);
    end;

    local procedure ReadReasonCodes(FilterText: Text) Response: Text
    var
        TempArgument: Record "Message Argument ori" temporary;
        DispatchHelper: Codeunit "Orch Dispatch Helper ori";
        Request: JsonObject;
    begin
        Request.Add('tableName', 'Reason Code');
        Request.Add('tableView', 'WHERE(Code=FILTER(T429*),Description=FILTER(' + FilterText + '))');
        Request.Add('take', 500);
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
        DispatchHelper.Execute("Message Type ori"::"Data.Records.Get", TempArgument);
        TempArgument.GetResponseJson().WriteTo(Response);
    end;

    // Where the database takes ab and AB as equal, no filter separates them: the case twins are expected as well.
    local procedure AddCaseTwins(var Expected: List of [Text])
    var
        ReasonCode: Record "Reason Code";
        Wanted: List of [Text];
        FilterValue: Text;
    begin
        if not DatabaseIgnoresCase() then
            exit;
        foreach FilterValue in Expected do
            Wanted.Add(UpperCase(FilterValue));
        ReasonCode.SetFilter(Code, 'T429*');
        if ReasonCode.FindSet() then
            repeat
                if Wanted.Contains(UpperCase(ReasonCode.Description)) and not Expected.Contains(ReasonCode.Description) then
                    Expected.Add(ReasonCode.Description);
            until ReasonCode.Next() = 0;
    end;

    // Asks the database with a plain SetRange, not with the filter under test.
    local procedure DatabaseIgnoresCase(): Boolean
    var
        ReasonCode: Record "Reason Code";
        IgnoresCase: Boolean;
    begin
        ReasonCode.Code := 'C429PROBE';
        ReasonCode.Description := 'c429 probe';
        ReasonCode.Insert(false);
        ReasonCode.SetRange(Code, 'C429PROBE');
        ReasonCode.SetRange(Description, 'C429 PROBE');
        IgnoresCase := not ReasonCode.IsEmpty();
        ReasonCode.SetRange(Description);
        ReasonCode.DeleteAll(false);
        exit(IgnoresCase);
    end;

    local procedure AssertDescriptions(ResponseText: Text; Expected: List of [Text]; Context: Text)
    var
        Response: JsonObject;
        Token: JsonToken;
        Row: JsonToken;
        Selected: List of [Text];
        Description: Text;
        Problems: TextBuilder;
    begin
        Response.ReadFrom(ResponseText);
        Assert.IsTrue(Response.Get('result', Token), Context + ': ' + CopyStr(ResponseText, 1, 300));
        foreach Row in Token.AsArray() do begin
            Description := '';
            if Row.SelectToken('$.fields.Description', Token) then
                Description := Token.AsValue().AsText();
            Selected.Add(Description);
            if not Expected.Contains(Description) then
                Problems.Append(' +[' + Description + ']');
        end;
        foreach Description in Expected do
            if not Selected.Contains(Description) then
                Problems.Append(' -[' + Description + ']');
        Assert.AreEqual('', Problems.ToText(), 'Records for [' + Context + ']');
        Assert.AreEqual(Expected.Count(), Selected.Count(), 'Number of records for [' + Context + ']');
    end;


    [Test]
    procedure Scenario_431_AC1_ParseShapes()
    var
        Step: Record "Playbook Step ori";
    begin
        CreateTransform(Step);
        // One element gives an object, two give a list, the outer element is kept and every value stays text.
        AssertParsed(Step, '<o><n>0012</n><d>1.50</d><t>2026-12-22T10:00:00+05:00</t></o>', '', '', '{"o":{"n":"0012","d":"1.50","t":"2026-12-22T10:00:00+05:00"}}');
        AssertParsed(Step, '<o><l>1</l><x>y</x><l>2</l></o>', '', '', '{"o":{"l":["1","2"],"x":"y"}}');
        AssertParsed(Step, '<a>5</a>', '', '', '{"a":"5"}');
        AssertParsed(Step, '<a/>', '', '', '{"a":""}');
        AssertParsed(Step, '<o><a/><b></b><c> </c></o>', '', '', '{"o":{"a":"","b":"","c":" "}}');
        // Attributes and text.
        AssertParsed(Step, '<o><v currencyID="EUR">10</v><w id="1"/><p id="2"><q>3</q></p></o>', '', '',
            '{"o":{"v":{"_attr":{"currencyID":"EUR"},"_text":"10"},"w":{"_attr":{"id":"1"},"_text":""},"p":{"_attr":{"id":"2"},"q":"3"}}}');
        AssertParsed(Step, '<x:a xmlns:x="urn:x" xmlns="urn:d"><b x:c="1">2</b></x:a>', '', '',
            '{"x:a":{"_attr":{"xmlns:x":"urn:x","xmlns":"urn:d"},"b":{"_attr":{"x:c":"1"},"_text":"2"}}}');
        // White space between elements is not kept; line breaks inside a value are.
        AssertParsed(Step, '<o>' + LineBreak() + '  <a>1' + LineBreak() + '2</a>' + LineBreak() + '</o>', '', '', '{"o":{"a":"1\n2"}}');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_431_AC1_CharactersAndDeclarations()
    var
        Step: Record "Playbook Step ori";
    begin
        CreateTransform(Step);
        AssertParsed(Step, '<?xml version="1.0" encoding="ISO-8859-1"?><o><a>Þórður Æ &amp; &lt;ö&gt;</a></o>', '', '', '{"o":{"a":"Þórður Æ & <ö>"}}');
        AssertParsed(Step, '<?xml version="1.0" encoding="utf-16"?><Þáttur>é</Þáttur>', '', '', '{"Þáttur":"é"}');
        AssertParsed(Step, Character(65279) + '<?xml version="1.0"?><a>1</a>', '', '', '{"a":"1"}');
        AssertParsed(Step, '<o><a>x<![CDATA[<b>&]]>y</a><c><![CDATA[<!DOCTYPE z>]]></c></o>', '', '', '{"o":{"a":"x<b>&y","c":"<!DOCTYPE z>"}}');
        AssertParsed(Step, '<!-- <!DOCTYPE z> --><?go now?><o><!-- c --><a>1<!-- c -->2</a><?stop?></o><!-- end -->', '', '', '{"o":{"a":"12"}}');
        // Content that would change the JSON if it were passed on as it is.
        AssertParsed(Step, '<o><!--*/"injected":"1",/*--><a>1</a></o>', '', '', '{"o":{"a":"1"}}');
        AssertParsed(Step, '<o><_x0040_id>1</_x0040_id><_x0023_text>2</_x0023_text></o>', '', '', '{"o":{"_x0040_id":"1","_x0023_text":"2"}}');
        AssertParsed(Step, '<o xmlns:json="http://james.newtonking.com/projects/json"><a json:Array="true">1</a></o>', '', 'RemovePrefixes', '{"o":{"a":{"_attr":{"Array":"true"},"_text":"1"}}}');
        AssertParsed(Step, '<o><a>&#xE000;1</a><b>&#xE000;</b></o>', '', '', '{"o":{"a":"' + Character(57344) + '1","b":"' + Character(57344) + '"}}');
        AssertParsed(Step, '<o i="&#xE000;1" j="&#xE000;" k=" "><l m="&#xE000;&#xE000;2">3</l></o>', '', '',
            '{"o":{"_attr":{"i":"' + Character(57344) + '1","j":"' + Character(57344) + '","k":" "},"l":{"_attr":{"m":"' + Character(57344) + Character(57344) + '2"},"_text":"3"}}}');
        AssertWritten(Step, '{"_attr":{"i":"' + Character(57344) + '1"}}', 'o', '<o i="' + Character(57344) + '1"></o>');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_431_AC1_AlwaysLists()
    var
        Step: Record "Playbook Step ori";
    begin
        CreateTransform(Step);
        AssertParsed(Step, '<o><l><i>1</i></l></o>', 'o.l', '', '{"o":{"l":[{"i":"1"}]}}');
        AssertParsed(Step, '<o><l>1</l><l>2</l></o>', 'o.l', '', '{"o":{"l":["1","2"]}}');
        AssertParsed(Step, '<o><x>1</x></o>', 'o.l', '', '{"o":{"x":"1","l":[]}}');
        AssertParsed(Step, '<o/>', 'o.l', '', '{"o":{"l":[]}}');
        AssertParsed(Step, '<o>' + LineBreak() + '</o>', 'o.l', '', '{"o":{"l":[]}}');
        AssertParsed(Step, '<o>5</o>', 'o.l', '', '{"o":{"_text":"5","l":[]}}');
        // A path passes through lists, in either order of the paths, and does nothing when the parent is missing.
        AssertParsed(Step, '<o><l><i>1</i></l><l/></o>', 'o.l.i, o.l', '', '{"o":{"l":[{"i":["1"]},{"i":[]}]}}');
        AssertParsed(Step, '<o><l><i>1</i></l></o>', 'o.l,o.l.i', '', '{"o":{"l":[{"i":["1"]}]}}');
        AssertParsed(Step, '<o><x>1</x></o>', 'o.l.i,other.l,O.x,o.x.y.z', '', '{"o":{"x":"1"}}');
        AssertParsed(Step, '<p:o xmlns:p="u"><p:l>1</p:l></p:o>', 'p:o.p:l', '', '{"p:o":{"_attr":{"xmlns:p":"u"},"p:l":["1"]}}');
        AssertParsed(Step, '<p:o xmlns:p="u"><p:l>1</p:l></p:o>', 'o.l', 'RemovePrefixes', '{"o":{"l":["1"]}}');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_431_AC1_RemovePrefixes()
    var
        Step: Record "Playbook Step ori";
    begin
        CreateTransform(Step);
        AssertParsed(Step, '<a:o xmlns:a="1" xmlns:b="2" xmlns="3"><b:x b:id="7">1</b:x><b:x>2</b:x><y>3</y></a:o>', '', 'RemovePrefixes',
            '{"o":{"x":[{"_attr":{"id":"7"},"_text":"1"},"2"],"y":"3"}}');
        AssertParseRefused(Step, '<o xmlns:a="1" xmlns:b="2"><a:x>1</a:x><b:x>2</b:x></o>', '', 'RemovePrefixes');
        AssertParseRefused(Step, '<o xmlns:a="1"><a:x>1</a:x><x>2</x></o>', '', 'RemovePrefixes');
        AssertParseRefused(Step, '<o xmlns:a="1"><x a:i="1" i="2"/></o>', '', 'RemovePrefixes');
        AssertParseRefused(Step, '<o xmlns:a="1"><a:_text>1</a:_text></o>', '', 'RemovePrefixes');
        // The same documents are read when the prefixes stay.
        AssertParsed(Step, '<o xmlns:a="1"><a:x>1</a:x><x>2</x><a:_text>3</a:_text></o>', '', '', '{"o":{"_attr":{"xmlns:a":"1"},"a:x":"1","x":"2","a:_text":"3"}}');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_431_AC1_DocumentTypeIsRefused()
    var
        Step: Record "Playbook Step ori";
    begin
        // Port 9 on this machine has no listener: nothing outside the server could answer even if a guard failed.
        CreateTransform(Step);
        AssertParseRefusedAs(Step, '<!DOCTYPE o [<!ENTITY f SYSTEM "file:///c:/windows/win.ini">]><o>&f;</o>', 'DTD');
        AssertParseRefusedAs(Step, '<?xml version="1.0"?><!-- c --><!DOCTYPE o [<!ENTITY h SYSTEM "http://127.0.0.1:9/x">]><o>&h;</o>', 'DTD');
        AssertParseRefusedAs(Step, '<!DOCTYPE o [<!ENTITY a "1"><!ENTITY b "&a;&a;"><!ENTITY c "&b;&b;">]><o>&c;</o>', 'DTD');
        AssertParseRefusedAs(Step, '<!DOCTYPE o SYSTEM "http://127.0.0.1:9/o.dtd"><o/>', 'DTD');
        AssertParseRefusedAs(Step, '<!DOCTYPE o><o/>', 'DTD');
        // Addresses in names, schemaLocation, xi:include and a stylesheet instruction are only data.
        AssertParsed(Step, '<?xml-stylesheet href="http://127.0.0.1:9/s.xsl"?><o xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xsi:schemaLocation="u http://127.0.0.1:9/o.xsd" xmlns:xi="http://www.w3.org/2001/XInclude"><xi:include href="http://127.0.0.1:9/i.xml"/></o>', '', 'RemovePrefixes',
            '{"o":{"_attr":{"schemaLocation":"u http://127.0.0.1:9/o.xsd"},"include":{"_attr":{"href":"http://127.0.0.1:9/i.xml"},"_text":""}}}');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_431_AC1_ParseRefusals()
    var
        Step: Record "Playbook Step ori";
        PlaybookXml: Codeunit "Playbook XML ori";
    begin
        CreateTransform(Step);
        AssertParseRefused(Step, '', '', '');
        AssertParseRefused(Step, ' ' + LineBreak(), '', '');
        AssertParseRefused(Step, 'SECRETTEXT', '', '');
        AssertParseRefused(Step, '<o><SECRETTEXT></o>', '', '');
        AssertParseRefused(Step, '<o/><o/>', '', '');
        AssertParseRefused(Step, '<o>&SECRETTEXT;</o>', '', '');
        AssertParseRefused(Step, '<!-- SECRETTEXT', '', '');
        AssertParseRefused(Step, '<?SECRETTEXT', '', '');
        AssertParseRefused(Step, '<o>SECRETTEXT<b>1</b></o>', '', '');
        AssertParseRefused(Step, '<o><b>1</b><![CDATA[SECRETTEXT]]></o>', '', '');
        AssertParseRefused(Step, '<o><_attr>1</_attr></o>', '', '');
        AssertParseRefused(Step, '<_text/>', '', '');
        AssertParseRefused(Step, '<o/>', 'o', '');
        AssertParseRefused(Step, '<o/>', 'o.l,', '');
        AssertParseRefused(Step, '<o/>', 'o.l[0]', '');
        AssertParseRefused(Step, '<o/>', '', 'removeprefixes');
        AssertRefused(Step, "Transform Operation ori"::"Parse XML", '{}', '', '', 'a');
        AssertRefused(Step, "Transform Operation ori"::"Parse XML", '{"a":null}', '', '', 'a');
        AssertRefused(Step, "Transform Operation ori"::"Parse XML", '{"a":{"b":"<o/>"}}', '', '', 'a');
        AssertRefused(Step, "Transform Operation ori"::"Parse XML", '{"a":["<o/>"]}', '', '', 'a');
        // Nesting: elements and lists count.
        AssertValue(Step, "Transform Operation ori"::"Parse XML", SourceJson(NestedXml(PlaybookXml.MaxDepth())), '', '', '{"r":' + NestedJson(PlaybookXml.MaxDepth()) + '}');
        AssertParseRefused(Step, NestedXml(PlaybookXml.MaxDepth() + 1), '', '');
        AssertParseRefused(Step, NestedXml(PlaybookXml.MaxDepth()), 'a.a', '');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_431_AC1_SizeLimit()
    var
        Step: Record "Playbook Step ori";
        PlaybookXml: Codeunit "Playbook XML ori";
        Source: JsonToken;
        Result: JsonToken;
        Value: Text;
    begin
        CreateTransform(Step);
        Value := PadStr('', PlaybookXml.MaxXmlLength() - 7, 'x');
        Source := AsTextToken('<a>' + Value + '</a>');
        Assert.IsTrue(PlaybookXml.TryParse(Source, '', '', Result), 'Parse at the limit: ' + GetLastErrorText());
        Result.AsObject().Get('a', Result);
        Assert.IsTrue(Value = Result.AsValue().AsText(), 'The largest value is unchanged');
        Assert.IsTrue(PlaybookXml.TryWrite(Result, 'a', '', Result), 'Write at the limit: ' + GetLastErrorText());
        Assert.AreEqual(PlaybookXml.MaxXmlLength(), StrLen(Result.AsValue().AsText()), 'Written length');
        Assert.IsFalse(PlaybookXml.TryWrite(AsTextToken(Value + 'x'), 'a', '', Result), 'Write above the limit');
        Assert.IsTrue(GetLastErrorText().Contains(Format(PlaybookXml.MaxXmlLength())), 'The limit is named: ' + GetLastErrorText());
        AssertParseRefusedAs(Step, '<a>' + Value + 'x</a>', Format(PlaybookXml.MaxXmlLength()));
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_431_AC1_WriteShapes()
    var
        Step: Record "Playbook Step ori";
    begin
        CreateTransform(Step);
        AssertWritten(Step, '{"a":"1","b":{"c":"2"},"l":["3",{"d":"4"}],"e":[],"n":null,"t":""}', 'o', '<o><a>1</a><b><c>2</c></b><l>3</l><l><d>4</d></l><n></n><t></t></o>');
        AssertWritten(Step, '{"v":{"_text":"10","_attr":{"currencyID":"EUR","n":null}}}', 'o', '<o><v currencyID="EUR" n="">10</v></o>');
        AssertWritten(Step, '{"c:x":{"_text":" ","c:y":"1"},"_attr":{"xmlns":"urn:d","xmlns:c":"urn:c","xml:lang":"is"}}', 'o', '<o xmlns="urn:d" xmlns:c="urn:c" xml:lang="is"><c:x><c:y>1</c:y></c:x></o>');
        // A prefix may be declared on the element that uses it, also on the outer element.
        AssertWritten(Step, '{"_attr":{"xmlns:c":"urn:c"},"c:x":{"_attr":{"xmlns:e":"urn:e","e:i":"1"},"e:y":"2"}}', 'c:o', '<c:o xmlns:c="urn:c"><c:x xmlns:e="urn:e" e:i="1"><e:y>2</e:y></c:x></c:o>');
        // Plain values as the source, and an outer element with a child of its own name.
        AssertWritten(Step, '"5"', 'a', '<a>5</a>');
        AssertWritten(Step, 'null', 'a', '<a></a>');
        AssertWritten(Step, '{}', 'a', '<a></a>');
        AssertWritten(Step, '{"a":"1"}', 'a', '<a><a>1</a></a>');
        // Numbers and true/false in invariant format.
        AssertWritten(Step, '{"i":20,"d":-1.5,"s":0.0000001,"z":0,"y":true,"f":false}', 'o', '<o><i>20</i><d>-1.5</d><s>0.0000001</s><z>0</z><y>true</y><f>false</f></o>');
        AssertWritten(Step, '{"a":"Þ & <ö> \"\\ ]]>"}', 'o', '<o><a>Þ &amp; &lt;ö&gt; "\ ]]&gt;</a></o>');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_431_AC1_WriteKeepsExactValues()
    var
        Step: Record "Playbook Step ori";
        Value: Text;
    begin
        CreateTransform(Step);
        foreach Value in ExactValues() do begin
            AssertWritten(Step, '{"a":"' + Value + '","b":{"_attr":{"i":"' + Value + '"},"_text":"' + Value + '"},"l":["' + Value + '"]}', 'o',
                '<o><a>' + Value + '</a><b i="' + Value + '">' + Value + '</b><l>' + Value + '</l></o>');
            AssertWritten(Step, '"' + Value + '"', 'a', '<a>' + Value + '</a>');
        end;
        // The marker character is chosen among characters that the source does not hold.
        AssertWritten(Step, '{"a":"2026-12-22T10:00:00Z","b":"' + Character(57344) + '","c":"_xE001_","_x0041_":"1"}', 'o',
            '<o><a>2026-12-22T10:00:00Z</a><b>' + Character(57344) + '</b><c>_xE001_</c><_x0041_>1</_x0041_></o>');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_431_AC1_WriteRefusals()
    var
        Step: Record "Playbook Step ori";
        PlaybookXml: Codeunit "Playbook XML ori";
        Result: JsonToken;
        Name: Text;
        Markers: Text;
        Index: Integer;
    begin
        CreateTransform(Step);
        foreach Name in InvalidNames() do begin
            AssertWriteRefused(Step, '{"' + Name + '":"SECRETTEXT"}', 'o', '');
            AssertWriteRefused(Step, '{"_attr":{"' + Name + '":"SECRETTEXT"}}', 'o', '');
            AssertWriteRefused(Step, '{}', Name, '');
        end;
        AssertWriteRefused(Step, '{}', '_attr', '');
        AssertWriteRefused(Step, '{}', 'p:o', '');
        AssertWriteRefused(Step, '{}', 'o', 'RemovePrefixes');
        AssertWriteRefused(Step, '["SECRETTEXT"]', 'o', '');
        AssertWriteRefused(Step, '{"a":[["SECRETTEXT"]]}', 'o', '');
        AssertWriteRefused(Step, '{"_text":"SECRETTEXT","a":"1"}', 'o', '');
        AssertWriteRefused(Step, '{"_text":{"a":"SECRETTEXT"}}', 'o', '');
        AssertWriteRefused(Step, '{"_attr":"SECRETTEXT"}', 'o', '');
        AssertWriteRefused(Step, '{"_attr":{"i":["SECRETTEXT"]}}', 'o', '');
        // Prefixes: not declared, declared only on a sibling, and declarations that XML does not allow.
        AssertWriteRefused(Step, '{"p:a":"1"}', 'o', '');
        AssertWriteRefused(Step, '{"_attr":{"p:i":"1"}}', 'o', '');
        AssertWriteRefused(Step, '{"b":{"_attr":{"xmlns:p":"u"}},"p:a":"1"}', 'o', '');
        AssertWriteRefused(Step, '{"_attr":{"xmlns:p":""}}', 'o', '');
        AssertWriteRefused(Step, '{"_attr":{"xmlns:a":"u","xmlns:b":"u","a:i":"1","b:i":"2"}}', 'o', '');
        // Characters that XML 1.0 does not allow.
        AssertWriteRefused(Step, '{"a":"\u0001"}', 'o', '');
        AssertWriteRefused(Step, '{"_attr":{"i":"\u000b"}}', 'o', '');
        AssertWriteRefused(Step, '{"a":"\uffff"}', 'o', '');
        // The JSON reader replaces half a surrogate pair, so that one is handed over directly.
        Assert.IsFalse(PlaybookXml.TryWrite(AsTextToken('a' + Character(55296)), 'a', '', Result), 'Half a surrogate pair');
        for Index := 0 to 9 do
            Markers += Character(57344 + Index);
        AssertWriteRefused(Step, '{"a":"' + Markers + '"}', 'o', '');
        AssertRefused(Step, "Transform Operation ori"::"Write XML", '{}', 'o', '', 'a');
        // Nesting: the outer element is the first level.
        AssertWritten(Step, NestedContent(PlaybookXml.MaxDepth()), 'a', NestedXml(PlaybookXml.MaxDepth()));
        AssertWriteRefused(Step, NestedContent(PlaybookXml.MaxDepth() + 1), 'a', '');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_431_AC1_ParseThenWriteIsEquivalent()
    var
        PlaybookXml: Codeunit "Playbook XML ori";
        Documents: List of [Text];
        XmlText: Text;
        Parsed: JsonToken;
        Written: JsonToken;
        RootName: Text;
    begin
        Documents.Add(NavApp.GetResourceAsText('FULL-380-BIS30.xml', TextEncoding::UTF8));
        Documents.Add('<a:o xmlns:a="1" xmlns="2" i="x"><b xmlns="3" xmlns:a="4"><a:c a:j="0012">1.50</a:c><c/></b><b>2026-12-22T10:00:00+05:00</b><d> </d></a:o>');
        Documents.Add('<o><l>1</l><x/><l>2</l><l><![CDATA[<3>]]></l><m xml:space="preserve">' + LineBreak() + '</m></o>');
        Documents.Add('<a xmlns="u" xmlns:p="u"><p:b p:i="1">2</p:b><b i="3">4</b></a>');
        Documents.Add('<a>5</a>');
        Documents.Add('<a><a>1</a><_x0041_>2</_x0041_></a>');
        Documents.Add('<a i="1"/>');
        foreach XmlText in Documents do begin
            Assert.IsTrue(PlaybookXml.TryParse(AsTextToken(XmlText), '', '', Parsed), XmlText + ': ' + GetLastErrorText());
            RootName := Parsed.AsObject().Keys().Get(1);
            Parsed.AsObject().Get(RootName, Parsed);
            Assert.IsTrue(PlaybookXml.TryWrite(Parsed, RootName, '', Written), XmlText + ': ' + GetLastErrorText());
            Assert.AreEqual(CanonicalXml(XmlText), CanonicalXml(Written.AsValue().AsText()), 'Equivalent XML');
        end;
        // The comparison itself sees a changed value, name, namespace and attribute.
        Assert.AreNotEqual(CanonicalXml('<a xmlns="u"/>'), CanonicalXml('<a xmlns="v"/>'), 'Namespace');
        Assert.AreNotEqual(CanonicalXml('<a i="1">2</a>'), CanonicalXml('<a i="2">2</a>'), 'Attribute');
        Assert.AreNotEqual(CanonicalXml('<a><b>1</b><b>2</b></a>'), CanonicalXml('<a><b>2</b><b>1</b></a>'), 'Order of the same name');
    end;

    [Test]
    procedure Scenario_431_AC2_OneAndThreeLinesThroughRunner()
    begin
        AssertOrderRun('<Order><No>1001</No><Line qty="2"><Item>0012</Item></Line></Order>', 1, '<Reply><Row><item>0012</item><qty>2</qty></Row></Reply>');
        AssertOrderRun('<Order><No>1001</No><Line qty="2"><Item>0012</Item></Line><Line qty="1"><Item>A</Item></Line><Line qty="4"><Item>B</Item></Line></Order>', 3,
            '<Reply><Row><item>0012</item><qty>2</qty></Row><Row><item>A</item><qty>1</qty></Row><Row><item>B</item><qty>4</qty></Row></Reply>');
    end;

    [Test]
    procedure Scenario_431_AC3_UblInvoice()
    var
        PlaybookXml: Codeunit "Playbook XML ori";
        Document: XmlDocument;
        Root: XmlElement;
        Expected: XmlNodeList;
        ExpectedLine: XmlNode;
        ExpectedValue: XmlNode;
        Parsed: JsonToken;
        Invoice: JsonToken;
        Token: JsonToken;
        Lines: JsonToken;
        XmlText: Text;
        Index: Integer;
    begin
        XmlText := NavApp.GetResourceAsText('FULL-380-BIS30.xml', TextEncoding::UTF8);
        Assert.IsTrue(PlaybookXml.TryParse(AsTextToken(XmlText), 'Invoice.InvoiceLine,Invoice.TaxTotal', 'RemovePrefixes', Parsed), GetLastErrorText());
        Assert.IsTrue(Parsed.AsObject().Get('Invoice', Invoice), 'The outer element is kept without a prefix');
        Assert.IsTrue(Invoice.SelectToken('InvoiceLine', Lines), 'Lines');
        XmlDocument.ReadFrom(XmlText, Document);
        Document.GetRoot(Root);
        Assert.IsTrue(Root.SelectNodes('*[local-name()=''InvoiceLine'']', Expected), 'Lines in the file');
        Assert.IsTrue(Expected.Count() > 1, 'The file has several lines');
        Assert.AreEqual(Expected.Count(), Lines.AsArray().Count(), 'Every line is read');
        Index := 0;
        foreach ExpectedLine in Expected do begin
            Lines.AsArray().Get(Index, Token);
            ExpectedLine.SelectSingleNode('*[local-name()=''ID'']', ExpectedValue);
            Assert.AreEqual(ExpectedValue.AsXmlElement().InnerText(), TextAt(Token, 'ID'), 'Line ID');
            ExpectedLine.SelectSingleNode('*[local-name()=''Item'']/*[local-name()=''Name'']', ExpectedValue);
            Assert.AreEqual(ExpectedValue.AsXmlElement().InnerText(), TextAt(Token, 'Item.Name'), 'Item name');
            ExpectedLine.SelectSingleNode('*[local-name()=''LineExtensionAmount'']', ExpectedValue);
            Assert.AreEqual(ExpectedValue.AsXmlElement().InnerText(), TextAt(Token, 'LineExtensionAmount._text'), 'Line amount');
            Assert.AreEqual('EUR', TextAt(Token, 'LineExtensionAmount._attr.currencyID'), 'Currency attribute');
            Index += 1;
        end;
        Assert.AreEqual('103034', TextAt(Invoice, 'ID'), 'Invoice number');
        Assert.AreEqual('CRONUS Ísland hf.', TextAt(Invoice, 'AccountingSupplierParty.Party.PartyName.Name'), 'Icelandic letters');
        Assert.IsTrue(Invoice.SelectToken('TaxTotal', Token) and Token.IsArray(), 'TaxTotal is always a list');
    end;

    [Test]
    procedure Scenario_431_Rule3_ErrorNamesTheRow()
    var
        First: Record "Playbook Step ori";
        Step: Record "Playbook Step ori";
        StepLog: Record "Playbook Step Log ori";
        Runner: Codeunit "Playbook Runner ori";
        InitialRequest: BigText;
        Response: BigText;
        InstanceId: Guid;
    begin
        CreateTransform(First);
        First.SetRequestTemplate('{"rows":[{"x":"<a/>"},{"x":"<a>"}]}');
        First."Next Step No. (Success)" := 20;
        First.Modify(true);
        AddMapping(First, 10000, 'result', 'rows', "Transform Operation ori"::Copy);
        AddRowStep(Step, First."Playbook Code", 10, 'result', 0);
        AddArgMapping(Step, 10000, 'doc', 'x', "Transform Operation ori"::"Parse XML", '', '');
        Commit();
        Runner.Run(First."Playbook Code", InitialRequest, Response, InstanceId);
        StepLog.SetRange("Instance ID", InstanceId);
        StepLog.SetRange("Step No.", 20);
        StepLog.SetRange(Status, StepLog.Status::Failed);
        Assert.AreEqual(1, StepLog.Count(), 'One row fails');
        StepLog.FindFirst();
        if GlobalLanguage() = 1039 then
            Assert.IsTrue(StepLog."Error Text".Contains('Umbreytingarskref 20, markslóð doc, röð 1, uppruni x: textinn er ekki gilt XML.'), StepLog."Error Text")
        else
            Assert.IsTrue(StepLog."Error Text".Contains('Transform step 20, target doc, row 1, source x: the text is not valid XML.'), StepLog."Error Text");
        Lib.Cleanup(First."Playbook Code");
        Commit();
    end;

    [Test]
    procedure Scenario_431_ExecutesWithViewerPermissionSet()
    var
        Step: Record "Playbook Step ori";
        Playbook: Record "Playbook ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
    begin
        CreateTransform(Step);
        AddArgMapping(Step, 10000, 'j', 'a', "Transform Operation ori"::"Parse XML", 'o.l', '');
        AddArgMapping(Step, 20000, 'x', '@_row.j.o', "Transform Operation ori"::"Write XML", 'o', '');
        LowerPermissions.SetExactPermissionSet('BIFROST PlaybVw ori');
        AssertOutput(Step, SourceJson('<o><l>1</l></o>'), '{"j":{"o":{"l":["1"]}},"x":"<o><l>1</l></o>"}');
        Playbook.Code := 'T431DENIED';
        asserterror Playbook.Insert();
        Assert.ExpectedErrorCode('DB:ClientInsertDenied');
        LowerPermissions.SetOutsideO365Scope();
        Lib.Cleanup(Step."Playbook Code");
    end;

    local procedure AssertOrderRun(OrderXml: Text; ExpectedLines: Integer; ExpectedReply: Text)
    var
        First: Record "Playbook Step ori";
        Rows: Record "Playbook Step ori";
        Reply: Record "Playbook Step ori";
        Instance: Record "Playbook Instance ori";
        StepLog: Record "Playbook Step Log ori";
        Runner: Codeunit "Playbook Runner ori";
        Workspace: Codeunit "Playbook Workspace ori";
        InitialRequest: BigText;
        Response: BigText;
        InstanceId: Guid;
        Token: JsonToken;
        Output: JsonObject;
    begin
        // The same playbook for both orders: read the XML, map each line, write the answer as XML.
        CreateTransform(First);
        First.SetRequestTemplate(SourceJson(OrderXml));
        First."Next Step No. (Success)" := 20;
        First.Modify(true);
        AddArgMapping(First, 10000, 'doc', 'a', "Transform Operation ori"::"Parse XML", 'Order.Line', '');
        AddRowStep(Rows, First."Playbook Code", 10, 'doc.Order.Line', 30);
        AddMapping(Rows, 10000, 'item', 'Item', "Transform Operation ori"::Copy);
        AddMapping(Rows, 20000, 'qty', '_attr.qty', "Transform Operation ori"::Copy);
        Reply."Playbook Code" := First."Playbook Code";
        Reply."Step No." := 30;
        Reply."Step Kind" := Reply."Step Kind"::Transform;
        Reply.SetRequestTemplate('{"rows":{"Row":"@20.result"}}');
        Reply.Insert(true);
        AddArgMapping(Reply, 10000, 'xml', 'rows', "Transform Operation ori"::"Write XML", 'Reply', '');
        Commit();
        Runner.Run(First."Playbook Code", InitialRequest, Response, InstanceId);
        Instance.Get(InstanceId);
        Assert.IsTrue(Instance.Status = Instance.Status::Completed, 'The run completes');
        Assert.IsTrue(Workspace.GetToken('20.result', Token), 'Rows');
        Assert.AreEqual(ExpectedLines, Token.AsArray().Count(), 'One row for each order line');
        StepLog.SetRange("Instance ID", InstanceId);
        StepLog.SetRange("Step No.", 30);
        Assert.IsTrue(StepLog.FindFirst(), 'Write step ran');
        Output.ReadFrom(StepLog.GetResponseReceived());
        Assert.IsTrue(Output.Get('xml', Token), StepLog.GetResponseReceived());
        Assert.AreEqual(ExpectedReply, Token.AsValue().AsText(), 'Written XML');
        Lib.Cleanup(First."Playbook Code");
        Commit();
    end;

    local procedure AddRowStep(var Step: Record "Playbook Step ori"; PlaybookCode: Code[20]; SourceStepNo: Integer; ArrayPath: Text[250]; NextStepNo: Integer)
    begin
        Step.Init();
        Step."Playbook Code" := PlaybookCode;
        Step."Step No." := 20;
        Step."Step Kind" := Step."Step Kind"::Transform;
        Step."Iterate Source Step No." := SourceStepNo;
        Step."Iterate Array Path" := ArrayPath;
        Step."Stop On Item Error" := true;
        Step."Next Step No. (Success)" := NextStepNo;
        Step.Insert(true);
    end;

    [Test]
    procedure Scenario_464_AC1_Divide()
    var
        Step: Record "Playbook Step ori";
        Overflow: Text;
    begin
        // Story #464, AC1 | Time: independent of Today/WorkDate
        CreateTransform(Step);
        AssertDivide(Step, '{"a":1,"b":3}', 'b', '0.00001', '', 0.33333);
        AssertDivide(Step, '{"a":1}', '3', '0.00001', '=', 0.33333);
        AssertDivide(Step, '{"a":1}', '3', '0.00001', '>', 0.33334);
        AssertDivide(Step, '{"a":1}', '3', '0.00001', '<', 0.33333);
        AssertDivide(Step, '{"a":2}', '3', '0.00001', '', 0.66667);
        AssertDivide(Step, '{"a":-1}', '3', '0.00001', '', Round(-1 / 3, 0.00001));
        AssertDivide(Step, '{"a":-1}', '3', '0.00001', '>', Round(-1 / 3, 0.00001, '>'));
        AssertDivide(Step, '{"a":-1}', '3', '0.00001', '<', Round(-1 / 3, 0.00001, '<'));
        AssertDivide(Step, '{"a":0}', '3', '0.01', '', 0);
        AssertDivide(Step, '{"a":"12.5","b":"-2.5"}', 'b', '1', '', -5);
        AssertDivide(Step, '{"a":126}', '1', '5', '', 125);
        AssertDivide(Step, '{"a":999999999999999}', '1', '1', '', 999999999999999.0);
        AssertDivide(Step, '{"a":999999999999999}', '10', '0.1', '', 99999999999999.9);
        // Zero as a constant and from the row; a zero is never turned into a result.
        AssertDivideRefused(Step, '{"a":1}', '0', '0.01', '', '0');
        AssertDivideRefused(Step, '{"a":1}', '0.0', '0.01', '', '0.0');
        AssertDivideRefused(Step, '{"a":1,"b":0}', 'b', '0.01', '', 'b');
        AssertDivideRefused(Step, '{"a":1,"b":"0.00"}', 'b', '0.01', '', 'b');
        // Precision and direction.
        AssertDivideRefused(Step, '{"a":1}', '3', '', '', 'a');
        AssertDivideRefused(Step, '{"a":1}', '3', '0', '', 'a');
        AssertDivideRefused(Step, '{"a":1}', '3', '-0.01', '', 'a');
        AssertDivideRefused(Step, '{"a":1}', '3', '0,01', '', 'a');
        AssertDivideRefused(Step, '{"a":1,"b":1}', '3', 'b', '', 'a');
        AssertDivideRefused(Step, '{"a":1}', '3', '0.01', 'up', 'a');
        // Operands.
        AssertDivideRefused(Step, '{"a":1}', '', '0.01', '', 'a');
        AssertDivideRefused(Step, '{}', '3', '0.01', '', 'a');
        AssertDivideRefused(Step, '{"a":null}', '3', '0.01', '', 'a');
        AssertDivideRefused(Step, '{"a":"x"}', '3', '0.01', '', 'a');
        AssertDivideRefused(Step, '{"a":""}', '3', '0.01', '', 'a');
        AssertDivideRefused(Step, '{"a":[1]}', '3', '0.01', '', 'a');
        AssertDivideRefused(Step, '{"a":1,"b":null}', 'b', '0.01', '', 'b');
        AssertDivideRefused(Step, '{"a":1,"b":"x"}', 'b', '0.01', '', 'b');
        AssertDivideRefused(Step, '{"a":1}', 'gone', '0.01', '', 'gone');
        AssertDivideRefused(Step, '{"a":1}', '0,5', '0.01', '', '0,5');
        // Too many digits for the precision, and an overflow.
        AssertDivideRefused(Step, '{"a":999999999999999}', '1', '0.00001', '', 'a');
        AssertDivideRefused(Step, '{"a":999999999999999}', '0.00001', '0.00001', '', 'a');
        AssertDivideRefused(Step, '{"a":999999999999999}', '0.000000000000000001', '1', '', 'a');
        // Larger than a Decimal parameter can be: the overflow text, with step and source, also for Multiply.
        SetDivide(Step, '0.00001', '1', '');
        Overflow := AssertExecuteRefused(Step, '{"a":999999999999999}', 'a');
        Assert.IsTrue(Overflow.Contains('(overflow)') or Overflow.Contains('(yfirflæði)'), Overflow);
        AssertRefused(Step, "Transform Operation ori"::Multiply, '{"a":999999999999999}', '1000', '', 'a');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_464_AC1_MinMaxAbsolute()
    var
        Step: Record "Playbook Step ori";
        Operation: Enum "Transform Operation ori";
        Operations: List of [Enum "Transform Operation ori"];
    begin
        // Story #464, AC1 | Time: independent of Today/WorkDate
        CreateTransform(Step);
        AssertDecimal(Step, "Transform Operation ori"::Min, '{"a":2,"b":"5.5"}', 'b', '', 2);
        AssertDecimal(Step, "Transform Operation ori"::Min, '{"a":7}', '5.5', '', 5.5);
        AssertDecimal(Step, "Transform Operation ori"::Min, '{"a":-2}', '0', '', -2);
        AssertDecimal(Step, "Transform Operation ori"::Min, '{"a":0}', '0', '', 0);
        AssertDecimal(Step, "Transform Operation ori"::Max, '{"a":2,"b":"5.5"}', 'b', '', 5.5);
        AssertDecimal(Step, "Transform Operation ori"::Max, '{"a":7}', '5.5', '', 7);
        AssertDecimal(Step, "Transform Operation ori"::Max, '{"a":-2}', '-3', '', -2);
        AssertDecimal(Step, "Transform Operation ori"::Max, '{"a":0}', '-1', '', 0);
        AssertDecimal(Step, "Transform Operation ori"::Max, '{"a":4}', '4', '', 4);
        AssertDecimal(Step, "Transform Operation ori"::Absolute, '{"a":-2.5}', '', '', 2.5);
        AssertDecimal(Step, "Transform Operation ori"::Absolute, '{"a":2.5}', '', '', 2.5);
        AssertDecimal(Step, "Transform Operation ori"::Absolute, '{"a":0}', '', '', 0);
        AssertDecimal(Step, "Transform Operation ori"::Absolute, '{"a":"-7"}', '', '', 7);
        // The value itself comes through, also with more digits than a JSON number carries.
        AssertValue(Step, "Transform Operation ori"::Min, '{"a":"123456789012345.67"}', '999999999999999', '', '{"r":123456789012345.67}');
        AssertValue(Step, "Transform Operation ori"::Max, '{"a":"123456789012345.67"}', '1', '', '{"r":123456789012345.67}');
        AssertValue(Step, "Transform Operation ori"::Absolute, '{"a":"-123456789012345.67"}', '', '', '{"r":123456789012345.67}');
        AssertDecimal(Step, "Transform Operation ori"::Absolute, '{"a":-999999999999999}', '', '', 999999999999999.0);
        Operations.Add("Transform Operation ori"::Min);
        Operations.Add("Transform Operation ori"::Max);
        Operations.Add("Transform Operation ori"::Absolute);
        foreach Operation in Operations do begin
            AssertRefused(Step, Operation, '{}', '1', '', 'a');
            AssertRefused(Step, Operation, '{"a":null}', '1', '', 'a');
            AssertRefused(Step, Operation, '{"a":""}', '1', '', 'a');
            AssertRefused(Step, Operation, '{"a":"x"}', '1', '', 'a');
            AssertRefused(Step, Operation, '{"a":"1,5"}', '1', '', 'a');
            AssertRefused(Step, Operation, '{"a":{"b":1}}', '1', '', 'a');
            if Operation <> Operation::Absolute then begin
                AssertRefused(Step, Operation, '{"a":1}', '', '', 'a');
                AssertRefused(Step, Operation, '{"a":1}', '0,5', '', '0,5');
                AssertRefused(Step, Operation, '{"a":1}', 'gone', '', 'gone');
                AssertRefused(Step, Operation, '{"a":1,"b":null}', 'b', '', 'b');
            end;
        end;
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_464_AC2_PercentageEqualsTheAlCalculation()
    var
        Step: Record "Playbook Step ori";
        Input: JsonObject;
        Output: JsonObject;
        Token: JsonToken;
        Response: Text;
        ErrorText: Text;
        IndexValue: Decimal;
        BaseValue: Decimal;
        Sample: Integer;
    begin
        // Story #464, AC2 | Time: independent of Today/WorkDate
        CreateTransform(Step);
        AddArgMapping(Step, 10000, 'scaled', 'index', "Transform Operation ori"::Multiply, '100', '');
        AddArgMapping(Step, 20000, 'percent', '@_row.scaled', "Transform Operation ori"::Divide, 'base', '0.00001');
        for Sample := 1 to 50 do begin
            IndexValue := 131.7 + Sample * 1.3;
            BaseValue := Sample * 7.1;
            Clear(Input);
            Input.Add('index', IndexValue);
            Input.Add('base', BaseValue);
            Assert.IsTrue(Executor.Execute(Step, Input, Response, ErrorText), ErrorText);
            Clear(Output);
            Output.ReadFrom(Response);
            Output.Get('percent', Token);
            Assert.AreEqual(Round(IndexValue / BaseValue * 100, 0.00001), Token.AsValue().AsDecimal(), 'Percentage ' + Response);
        end;
        AssertOutput(Step, '{"index":1,"base":3}', '{"scaled":100.0,"percent":33.33333}');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_464_AC3_CalculateDate()
    var
        Step: Record "Playbook Step ori";
        PreviousLanguage: Integer;
        LanguageId: Integer;
    begin
        // Story #464, AC3 | Time: fixed dates. The same formulas give the same dates in both languages.
        PreviousLanguage := GlobalLanguage();
        CreateTransform(Step);
        foreach LanguageId in SessionLanguages() do begin
            GlobalLanguage(LanguageId);
            AssertValue(Step, "Transform Operation ori"::"Calculate Date", '{"a":"2026-12-23"}', '-7D', '', '{"r":"2026-12-16"}');
            AssertValue(Step, "Transform Operation ori"::"Calculate Date", '{"a":"2026-12-23"}', '<-7D>', '', '{"r":"2026-12-16"}');
            AssertValue(Step, "Transform Operation ori"::"Calculate Date", '{"a":"2026-12-23"}', 'CM', '', '{"r":"2026-12-31"}');
            AssertValue(Step, "Transform Operation ori"::"Calculate Date", '{"a":"2026-12-23"}', 'CM+10D', '', '{"r":"2027-01-10"}');
            AssertValue(Step, "Transform Operation ori"::"Calculate Date", '{"a":"2026-12-23"}', '-CM', '', '{"r":"2026-12-01"}');
            AssertValue(Step, "Transform Operation ori"::"Calculate Date", '{"a":"2027-01-03"}', '-7D', '', '{"r":"2026-12-27"}');
            AssertValue(Step, "Transform Operation ori"::"Calculate Date", '{"a":"2026-12-31"}', '1D', '', '{"r":"2027-01-01"}');
            AssertValue(Step, "Transform Operation ori"::"Calculate Date", '{"a":"2028-02-29"}', '-1Y', '', '{"r":"2027-02-28"}');
            AssertValue(Step, "Transform Operation ori"::"Calculate Date", '{"a":"2028-02-29"}', '+1D', '', '{"r":"2028-03-01"}');
            AssertValue(Step, "Transform Operation ori"::"Calculate Date", '{"a":"2028-02-29"}', 'CM', '', '{"r":"2028-02-29"}');
            AssertValue(Step, "Transform Operation ori"::"Calculate Date", '{"a":"2028-02-29"}', '-7D', '', '{"r":"2028-02-22"}');
            AssertValue(Step, "Transform Operation ori"::"Calculate Date", '{"a":"2027-02-10"}', 'CM', '', '{"r":"2027-02-28"}');
            AssertValue(Step, "Transform Operation ori"::"Calculate Date", '{"a":"2026-12-23"}', 'D10', '', '{"r":"2027-01-10"}');
            AssertValue(Step, "Transform Operation ori"::"Calculate Date", '{"a":"2026-12-23"}', '2W', '', '{"r":"2027-01-06"}');
            AssertValue(Step, "Transform Operation ori"::"Calculate Date", '{"a":"2026-12-23"}', '1Q', '', '{"r":"2027-03-23"}');
            AssertValue(Step, "Transform Operation ori"::"Calculate Date", '{"a":"2026-12-23"}', 'CY+1D', '', '{"r":"2027-01-01"}');
            AssertValue(Step, "Transform Operation ori"::"Calculate Date", '{"a":"2026-12-23"}', 'CW', '', '{"r":"2026-12-27"}');
            AssertValue(Step, "Transform Operation ori"::"Calculate Date", '{"a":"2026-12-23"}', 'WD1', '', '{"r":"2026-12-28"}');
            AssertValue(Step, "Transform Operation ori"::"Calculate Date", '{"a":"1753-01-01"}', '1D', '', '{"r":"1753-01-02"}');
            AssertValue(Step, "Transform Operation ori"::"Calculate Date", '{"a":"9999-12-30"}', '1D', '', '{"r":"9999-12-31"}');
        end;
        GlobalLanguage(PreviousLanguage);
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_464_AC3_FormulaFromTheRow()
    var
        Step: Record "Playbook Step ori";
    begin
        // Clarification 3: only @ makes a reference. A property with the name of a formula is never read.
        CreateTransform(Step);
        AddMapping(Step, 10000, 'f', 'formula', "Transform Operation ori"::Copy);
        AddArgMapping(Step, 20000, 'r', 'a', "Transform Operation ori"::"Calculate Date", '@_row.f', '');
        AddArgMapping(Step, 30000, 'c', 'a', "Transform Operation ori"::"Calculate Date", 'CM', '');
        AssertOutput(Step, '{"a":"2026-12-23","formula":"-7D","CM":"1D"}', '{"f":"-7D","r":"2026-12-16","c":"2026-12-31"}');
        AssertDateRowRefused(Step, '{"a":"2026-12-23","formula":"-7V"}', '@_row.f');
        AssertDateRowRefused(Step, '{"a":"2026-12-23","formula":""}', '@_row.f');
        AssertDateRowRefused(Step, '{"a":"2026-12-23","formula":null}', '@_row.f');
        AssertDateRowRefused(Step, '{"a":"2026-12-23","formula":7}', '@_row.f');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_464_AC3_InvalidFormulasAndDatesAreRefused()
    var
        Step: Record "Playbook Step ori";
        PreviousLanguage: Integer;
        LanguageId: Integer;
        Formula: Text;
        DateText: Text;
    begin
        // Story #464, AC3, rule 4 | Time: fixed dates
        PreviousLanguage := GlobalLanguage();
        CreateTransform(Step);
        foreach LanguageId in SessionLanguages() do begin
            GlobalLanguage(LanguageId);
            foreach Formula in InvalidDateFormulas() do
                AssertRefused(Step, "Transform Operation ori"::"Calculate Date", '{"a":"2026-12-23"}', Formula, '', Formula);
            AssertRefused(Step, "Transform Operation ori"::"Calculate Date", '{"a":"2026-12-23"}', '', '', 'a');
            foreach DateText in InvalidDates() do begin
                AssertRefused(Step, "Transform Operation ori"::"Calculate Date", '{"a":' + DateText + '}', '-7D', '', 'a');
                AssertRefused(Step, "Transform Operation ori"::"Days Between", '{"a":' + DateText + '}', '2026-12-23', '', 'a');
                AssertRefused(Step, "Transform Operation ori"::"Days Between", '{"a":"2026-12-23","b":' + DateText + '}', 'b', '', 'b');
            end;
            AssertRefused(Step, "Transform Operation ori"::"Calculate Date", '{}', '-7D', '', 'a');
            AssertRefused(Step, "Transform Operation ori"::"Calculate Date", '{"a":"9999-12-31"}', '1D', '', 'a');
            AssertRefused(Step, "Transform Operation ori"::"Calculate Date", '{"a":"9999-12-31"}', '9999Y', '', 'a');
            AssertRefused(Step, "Transform Operation ori"::"Calculate Date", '{"a":"1753-01-01"}', '-1D', '', 'a');
        end;
        GlobalLanguage(PreviousLanguage);
        // The refusal of a time points to the dates of the session.
        SetSingleMapping(Step, "Transform Operation ori"::"Calculate Date", '-7D', '');
        Assert.IsTrue(AssertExecuteRefused(Step, '{"a":"2026-12-23T23:30:00Z"}', 'a').Contains('@_sys.today'), 'A date with a time has its own text');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_464_AC4_DaysBetween()
    var
        Step: Record "Playbook Step ori";
    begin
        // Story #464, AC4 | Time: fixed dates
        CreateTransform(Step);
        AssertValue(Step, "Transform Operation ori"::"Days Between", '{"a":"2026-12-23","b":"2026-12-23"}', 'b', '', '{"r":0}');
        AssertValue(Step, "Transform Operation ori"::"Days Between", '{"a":"2026-12-23","b":"2026-12-30"}', 'b', '', '{"r":7}');
        AssertValue(Step, "Transform Operation ori"::"Days Between", '{"a":"2026-12-23","b":"2026-12-20"}', 'b', '', '{"r":-3}');
        AssertValue(Step, "Transform Operation ori"::"Days Between", '{"a":"2026-12-23","b":"2027-01-01"}', 'b', '', '{"r":9}');
        AssertValue(Step, "Transform Operation ori"::"Days Between", '{"a":"2028-02-28"}', '2028-03-01', '', '{"r":2}');
        AssertValue(Step, "Transform Operation ori"::"Days Between", '{"a":"2027-02-28"}', '2027-03-01', '', '{"r":1}');
        AssertValue(Step, "Transform Operation ori"::"Days Between", '{"a":"2028-03-01"}', '2028-02-28', '', '{"r":-2}');
        AssertValue(Step, "Transform Operation ori"::"Days Between", '{"a":"2028-01-01"}', '2029-01-01', '', '{"r":366}');
        AssertValue(Step, "Transform Operation ori"::"Days Between", '{"a":"1753-01-01"}', '9999-12-31', '', '{"r":3012153}');
        AssertRefused(Step, "Transform Operation ori"::"Days Between", '{"a":"2026-12-23"}', '', '', 'a');
        AssertRefused(Step, "Transform Operation ori"::"Days Between", '{"a":"2026-12-23"}', '2026-02-30', '', '2026-02-30');
        AssertRefused(Step, "Transform Operation ori"::"Days Between", '{"a":"2026-12-23"}', 'gone', '', 'gone');
        AssertRefused(Step, "Transform Operation ori"::"Days Between", '{}', '2026-12-23', '', 'a');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_464_AC5_ThousandRowsThroughRunner()
    var
        First: Record "Playbook Step ori";
        Step: Record "Playbook Step ori";
        Workspace: Codeunit "Playbook Workspace ori";
        Initial: JsonObject;
        Rows: JsonArray;
        Row: JsonObject;
        Token: JsonToken;
        RowToken: JsonToken;
        Index: Integer;
        BaseValue: Decimal;
        Day: Date;
    begin
        // Story #464, AC5 | Time: fixed dates. The time is recorded on the PR, it is not a limit.
        for Index := 1 to 1000 do begin
            Clear(Row);
            Row.Add('index', Index);
            Row.Add('base', (Index mod 7) + 1.5);
            Row.Add('day', Format(DMY2Date(1, 1, 2026) + Index, 0, 9));
            Rows.Add(Row);
        end;
        CreateTransform(First);
        First.SetRequestTemplate('{"rows":"@_initial.rows"}');
        First."Next Step No. (Success)" := 20;
        First.Modify(true);
        AddMapping(First, 10000, 'result', 'rows', "Transform Operation ori"::Copy);
        Step := First;
        Step."Step No." := 20;
        Step."Iterate Source Step No." := 10;
        Step."Iterate Array Path" := 'result';
        Step."Stop On Item Error" := true;
        Step."Next Step No. (Success)" := 0;
        Step.Insert(true);
        AddArgMapping(Step, 10000, 'scaled', 'index', "Transform Operation ori"::Multiply, '100', '');
        AddArgMapping(Step, 20000, 'percent', '@_row.scaled', "Transform Operation ori"::Divide, 'base', '0.00001');
        AddArgMapping(Step, 30000, 'from', 'day', "Transform Operation ori"::"Calculate Date", '-7D', '');
        AddArgMapping(Step, 40000, 'days', '@_row.from', "Transform Operation ori"::"Days Between", 'day', '');
        Initial.Add('rows', Rows);
        Commit();
        RunWith(Step."Playbook Code", Initial);
        Assert.IsTrue(Workspace.GetToken('20.result', Token), 'Rows');
        Assert.AreEqual(1000, Token.AsArray().Count(), 'Every row is transformed');
        for Index := 1 to 1000 do begin
            Token.AsArray().Get(Index - 1, RowToken);
            BaseValue := (Index mod 7) + 1.5;
            Day := DMY2Date(1, 1, 2026) + Index;
            Assert.AreEqual(Round(Index * 100 / BaseValue, 0.00001), Member(RowToken, 'percent').AsDecimal(), 'Percentage in row ' + Format(Index));
            Assert.AreEqual(Format(Day - 7, 0, 9), Member(RowToken, 'from').AsText(), 'Date in row ' + Format(Index));
            Assert.AreEqual(7, Member(RowToken, 'days').AsInteger(), 'Days in row ' + Format(Index));
        end;
        Lib.Cleanup(Step."Playbook Code");
        Commit();
    end;

    [Test]
    procedure Scenario_464_AC8_RefusalsAreLocalized()
    var
        Step: Record "Playbook Step ori";
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        CreateTransform(Step);
        SetDivide(Step, 'b', '0.01', '');
        GlobalLanguage(1033);
        Assert.AreEqual('Transform step 10, target r, row 0, source b: the divisor is zero.', AssertExecuteRefused(Step, '{"a":1,"b":0}', 'b'), 'en-US');
        GlobalLanguage(1039);
        Assert.AreEqual('Umbreytingarskref 10, markslóð r, röð 0, uppruni b: deilirinn er núll.', AssertExecuteRefused(Step, '{"a":1,"b":0}', 'b'), 'is-IS');
        SetSingleMapping(Step, "Transform Operation ori"::"Calculate Date", '-7V', '');
        Assert.IsTrue(AssertExecuteRefused(Step, '{"a":"2026-12-23"}', '-7V').Contains('"-7V" er ekki dagsetningarregla óháð tungumáli.'), 'is-IS formula');
        GlobalLanguage(1033);
        Assert.IsTrue(AssertExecuteRefused(Step, '{"a":"2026-12-23"}', '-7V').Contains('"-7V" is not a language independent date formula.'), 'en-US formula');
        GlobalLanguage(PreviousLanguage);
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_464_ExecutesWithViewerPermissionSet()
    var
        Step: Record "Playbook Step ori";
        Playbook: Record "Playbook ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
    begin
        CreateTransform(Step);
        AddArgMapping(Step, 10000, 'q', 'a', "Transform Operation ori"::Divide, '4', '0.01');
        AddArgMapping(Step, 20000, 'd', 'day', "Transform Operation ori"::"Calculate Date", 'CM', '');
        AddArgMapping(Step, 30000, 'n', 'day', "Transform Operation ori"::"Days Between", '@_row.d', '');
        LowerPermissions.SetExactPermissionSet('BIFROST PlaybVw ori');
        AssertOutput(Step, '{"a":1,"day":"2026-12-23"}', '{"q":0.25,"d":"2026-12-31","n":8}');
        // The set reads definitions only: a write proves that the lowered permissions are in force.
        Playbook.Code := 'T464DENIED';
        asserterror Playbook.Insert();
        Assert.ExpectedErrorCode('DB:ClientInsertDenied');
        LowerPermissions.SetOutsideO365Scope();
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_464_RenumberFollowsReferenceArguments()
    var
        Step: Record "Playbook Step ori";
        NextStep: Record "Playbook Step ori";
        Operation: Enum "Transform Operation ori";
        Operations: List of [Enum "Transform Operation ori"];
        LineNo: Integer;
    begin
        // Clarification 7
        Operations.Add("Transform Operation ori"::Divide);
        Operations.Add("Transform Operation ori"::Min);
        Operations.Add("Transform Operation ori"::Max);
        Operations.Add("Transform Operation ori"::"Calculate Date");
        Operations.Add("Transform Operation ori"::"Days Between");
        Operations.Add("Transform Operation ori"::Add);
        Operations.Add("Transform Operation ori"::Subtract);
        Operations.Add("Transform Operation ori"::Multiply);
        Operations.Add("Transform Operation ori"::Default);
        Operations.Add("Transform Operation ori"::"Join Lists");
        Operations.Add("Transform Operation ori"::Lookup);
        CreateTransform(Step);
        AddMapping(Step, 10000, 'x', 'x', "Transform Operation ori"::Copy);
        NextStep := Step;
        NextStep."Step No." := 20;
        NextStep.Insert(true);
        foreach Operation in Operations do begin
            LineNo += 10000;
            AddArgMapping(NextStep, LineNo, CopyStr('t' + Format(LineNo), 1, 250), 'a', Operation, '@10.x', '0.01');
        end;
        AddArgMapping(NextStep, 200000, 'third', '@10.x', "Transform Operation ori"::"Join Lists", '@10.x', '@10.x');
        AddArgMapping(NextStep, 210000, 'constant', '', "Transform Operation ori"::Constant, '@10.x', '');
        AddArgMapping(NextStep, 220000, 'replace', 'a', "Transform Operation ori"::"Replace Text", '@10.x', '@10.x');
        AddArgMapping(NextStep, 230000, 'fallback', 'a', "Transform Operation ori"::Default, 'see @10.x', '');
        AddArgMapping(NextStep, 240000, 'other', 'a', "Transform Operation ori"::Divide, '@100.x', '0.01');
        Step.Get(Step."Playbook Code", 10);
        Step.Rename(Step."Playbook Code", 15);
        for LineNo := 1 to Operations.Count() do
            AssertArguments(NextStep, LineNo * 10000, '@15.x', '0.01');
        AssertArguments(NextStep, 200000, '@15.x', '@15.x');
        AssertArguments(NextStep, 210000, '@10.x', '');
        AssertArguments(NextStep, 220000, '@10.x', '@10.x');
        AssertArguments(NextStep, 230000, 'see @10.x', '');
        AssertArguments(NextStep, 240000, '@100.x', '0.01');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_464_AC7_ExportImportKeepsThreeArguments()
    var
        Step: Record "Playbook Step ori";
        Mapping: Record "Playbook Transform ori";
        Export: Codeunit "Table JSON Export ori";
        Import: Codeunit "Table JSON Import ori";
        Envelope: JsonObject;
    begin
        // The other new operations are covered by Scenario_428_AC5_ExportImportKeepsNewOperations, which reads the enum.
        CreateTransform(Step);
        SetDivide(Step, '3', '0.00001', '>');
        Envelope := Export.ExportPlaybook(Step."Playbook Code");
        Lib.Cleanup(Step."Playbook Code");
        Import.ImportPlaybookFromUI(Envelope);
        Mapping.Get(Step."Playbook Code", 10, 10000);
        Assert.AreEqual(Mapping.Operation::Divide, Mapping.Operation, 'Operation');
        AssertArguments(Step, 10000, '3', '0.00001');
        Assert.AreEqual('>', Mapping."Argument 3", 'Direction');
        AssertOutput(Step, '{"a":1}', '{"r":0.33334}');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_465_AC1_TrimAndCase()
    var
        Step: Record "Playbook Step ori";
        Operation: Enum "Transform Operation ori";
        Blank: Text;
        Dotless: Text;
        Dotted: Text;
    begin
        // Story #465, AC1, rules 5-7 | Time: independent of Today/WorkDate
        CreateTransform(Step);
        Blank := ' ' + Character(9) + Character(13) + Character(10) + Character(160);
        AssertChanged(Step, "Transform Operation ori"::Trim, '', '', Blank + 'Þór á' + Blank + 'ferð' + Blank, 'Þór á' + Blank + 'ferð');
        AssertChanged(Step, "Transform Operation ori"::Trim, '', '', Blank, '');
        // A zero-width space is not white space.
        AssertChanged(Step, "Transform Operation ori"::Trim, '', '', ' ' + Character(8203) + 'a ', Character(8203) + 'a');
        AssertChanged(Step, "Transform Operation ori"::"Upper Case", '', '', 'þæöðái ß' + Character(10) + 'x', 'ÞÆÖÐÁI ß' + Character(10) + 'X');
        AssertChanged(Step, "Transform Operation ori"::"Lower Case", '', '', 'ÞÆÖÐÁI ß' + Character(10) + 'X', 'þæöðái ß' + Character(10) + 'x');
        // The Turkish letters stay as they are, so that i and I always belong together.
        Dotless := Character(305);
        Dotted := Character(304);
        AssertChanged(Step, "Transform Operation ori"::"Upper Case", '', '', Dotless + 'i' + Dotless + Dotted, Dotless + 'I' + Dotless + Dotted);
        AssertChanged(Step, "Transform Operation ori"::"Lower Case", '', '', Dotted + 'I' + Dotted + Dotless, Dotted + 'i' + Dotted + Dotless);
        foreach Operation in TextOperations() do begin
            SetText(Step, Operation);
            AssertTextRefusals(Step);
        end;
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_465_Rule5_CaseInATurkishSession()
    var
        Step: Record "Playbook Step ori";
        PreviousLanguage: Integer;
    begin
        // The language only. The region of the session cannot be changed from AL.
        PreviousLanguage := GlobalLanguage();
        CreateTransform(Step);
        GlobalLanguage(1055);
        Assert.AreEqual(1055, GlobalLanguage(), 'The session is Turkish');
        AssertChanged(Step, "Transform Operation ori"::"Upper Case", '', '', 'inni', 'INNI');
        AssertChanged(Step, "Transform Operation ori"::"Lower Case", '', '', 'INNI', 'inni');
        AssertChanged(Step, "Transform Operation ori"::"Regex Replace", '(?i)INNI', 'x', 'inni', 'x');
        GlobalLanguage(PreviousLanguage);
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_465_AC1_Substring()
    var
        Step: Record "Playbook Step ori";
        Invalid: Text;
    begin
        // Rule 4
        CreateTransform(Step);
        AssertChanged(Step, "Transform Operation ori"::Substring, '1', '', 'Þórður', 'Þórður');
        AssertChanged(Step, "Transform Operation ori"::Substring, '2', '3', 'Þórður', 'órð');
        AssertChanged(Step, "Transform Operation ori"::Substring, '6', '1', 'Þórður', 'r');
        AssertChanged(Step, "Transform Operation ori"::Substring, '6', '', 'Þórður', 'r');
        AssertChanged(Step, "Transform Operation ori"::Substring, '7', '', 'Þórður', '');
        AssertChanged(Step, "Transform Operation ori"::Substring, '2147483647', '2147483647', 'Þórður', '');
        AssertChanged(Step, "Transform Operation ori"::Substring, '3', '2147483647', 'Þórður', 'rður');
        AssertChanged(Step, "Transform Operation ori"::Substring, '1', '5', '', '');
        AssertChanged(Step, "Transform Operation ori"::Substring, '2', '2', 'a' + Character(10) + 'b', Character(10) + 'b');
        foreach Invalid in InvalidPositions() do begin
            AssertRefused(Step, "Transform Operation ori"::Substring, '{"a":"SECRET"}', Invalid, '', 'a');
            if Invalid <> '' then
                AssertRefused(Step, "Transform Operation ori"::Substring, '{"a":"SECRET"}', '1', Invalid, 'a');
        end;
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_465_AC1_NumbersAndBooleansAreInvariantText()
    var
        Step: Record "Playbook Step ori";
    begin
        // Rule 7
        CreateTransform(Step);
        SetSingleMapping(Step, "Transform Operation ori"::Trim, '', '');
        AssertOutput(Step, '{"a":10.0}', '{"r":"10"}');
        AssertOutput(Step, '{"a":-1234.5}', '{"r":"-1234.5"}');
        AssertOutput(Step, '{"a":true}', '{"r":"true"}');
        SetSingleMapping(Step, "Transform Operation ori"::"Upper Case", '', '');
        AssertOutput(Step, '{"a":false}', '{"r":"FALSE"}');
        SetSingleMapping(Step, "Transform Operation ori"::Substring, '2', '2');
        AssertOutput(Step, '{"a":12345}', '{"r":"23"}');
        SetSingleMapping(Step, "Transform Operation ori"::"Regex Is Match", '^\d+$', '');
        AssertOutput(Step, '{"a":12345}', '{"r":true}');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_465_AC1_HundredThousandCharacters()
    var
        Step: Record "Playbook Step ori";
        Body: Text;
        Long: Text;
    begin
        // The duration of the test is recorded on the PR, it is not a limit.
        Body := RepeatText('Þór 1234 ', 11111);
        Long := ' ' + Body.TrimEnd() + '  ';
        Assert.IsTrue(StrLen(Long) >= 100000, 'Length ' + Format(StrLen(Long)));
        CreateTransform(Step);
        AssertChanged(Step, "Transform Operation ori"::Trim, '', '', Long, Body.TrimEnd());
        AssertChanged(Step, "Transform Operation ori"::"Upper Case", '', '', Long, Long.Replace('Þór', 'ÞÓR'));
        AssertChanged(Step, "Transform Operation ori"::"Lower Case", '', '', Long, Long.Replace('Þór', 'þór'));
        AssertChanged(Step, "Transform Operation ori"::Substring, '99999', '', Long, CopyStr(Long, 99999));
        AssertChanged(Step, "Transform Operation ori"::"Regex Replace", '\d+', '#', Long, Long.Replace('1234', '#'));
        AssertChanged(Step, "Transform Operation ori"::"Regex Extract", '\w', '', Long, 'Þ');
        AssertChanged(Step, "Transform Operation ori"::"Regex Extract", '\d(\d)', '1', Long, '2');
        AssertMatch(Step, '4\s+$', Long, true);
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_465_AC2_TimeLimitStopsABadPattern()
    var
        Step: Record "Playbook Step ori";
        TransformText: Codeunit "Transform Text ori";
        Operation: Enum "Transform Operation ori";
        ErrorText: Text;
        Searched: Text;
    begin
        Searched := RepeatText('a', 60) + '!';
        CreateTransform(Step);
        foreach Operation in TextOperations() do
            if TransformText.IsPatternOperation(Operation) then begin
                SetSingleMapping(Step, Operation, '(a+)+$', '');
                ErrorText := AssertExecuteRefused(Step, SourceJson(Searched), 'a');
                Assert.IsTrue(ErrorText.Contains(TransformText.TimeLimitReason()), 'Own text: ' + ErrorText);
                Assert.IsTrue(ErrorText.Contains('1000'), 'The limit is stated: ' + ErrorText);
                Assert.IsFalse(ErrorText.Contains('aaaa'), 'The searched text is not repeated: ' + ErrorText);
                // The session goes on.
                AssertChanged(Step, Operation::Trim, '', '', ' ok ', 'ok');
                AssertMatch(Step, '^a+$', 'aaa', true);
            end;
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_465_AC2_LaterRowsAreRefusedAtOnce()
    var
        Step: Record "Playbook Step ori";
        TransformText: Codeunit "Transform Text ori";
        RowExecutor: Codeunit "Playbook Transform Exec ori";
        Input: JsonObject;
        Response: Text;
        ErrorText: Text;
        Started: DateTime;
        Index: Integer;
    begin
        // Clarification 2: 100 rows would take 100 seconds if every row was matched.
        CreateTransform(Step);
        SetSingleMapping(Step, "Transform Operation ori"::"Regex Is Match", '(a+)+$', '');
        Input.ReadFrom(SourceJson(RepeatText('a', 60) + '!'));
        RowExecutor.KeepIndexesBetweenRows();
        Started := CurrentDateTime();
        for Index := 1 to 100 do begin
            Assert.IsFalse(RowExecutor.Execute(Step, Input, Response, ErrorText), 'Row ' + Format(Index));
            Assert.IsTrue(ErrorText.Contains(TransformText.TimeLimitReason()), ErrorText);
        end;
        Assert.IsTrue(CurrentDateTime() - Started < 50000, 'Only the first row waits for the limit');
        // A new execution of the step starts afresh.
        RowExecutor.KeepIndexesBetweenRows();
        Input.ReadFrom('{"a":"aaa"}');
        Assert.IsTrue(RowExecutor.Execute(Step, Input, Response, ErrorText), ErrorText);
        Assert.AreEqual('{"r":true}', Response, 'New execution');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_465_AC3_RegexExtract()
    var
        Step: Record "Playbook Step ori";
        ErrorText: Text;
    begin
        CreateTransform(Step);
        AssertChanged(Step, "Transform Operation ori"::"Regex Extract", '\d+', '', 'Þór 12 og 34', '12');
        AssertChanged(Step, "Transform Operation ori"::"Regex Extract", '\d+', '0', 'Þór 12 og 34', '12');
        AssertChanged(Step, "Transform Operation ori"::"Regex Extract", '(\w+) (\d+)', '2', 'Þór 12 og 34', '12');
        AssertChanged(Step, "Transform Operation ori"::"Regex Extract", '(?<name>\w+) (?<no>\d+)', 'name', 'Þór 12 og 34', 'Þór');
        AssertChanged(Step, "Transform Operation ori"::"Regex Extract", '(\d+) (?<word>\w+)', '1', 'Þór 12 og 34', '12');
        AssertChanged(Step, "Transform Operation ori"::"Regex Extract", '(?s)a.b', '', 'xa' + Character(10) + 'b', 'a' + Character(10) + 'b');
        // A match of an empty text is a match.
        AssertChanged(Step, "Transform Operation ori"::"Regex Extract", 'x*', '', 'abc', '');
        AssertChanged(Step, "Transform Operation ori"::"Regex Extract", 'a(x*)', '1', 'abc', '');
        // The result stays text.
        SetSingleMapping(Step, "Transform Operation ori"::"Regex Extract", '\d+', '');
        AssertOutput(Step, '{"a":"no 007"}', '{"r":"007"}');
        // No match, and a group that took no part.
        ErrorText := AssertExecuteRefused(Step, '{"a":"SECRET"}', 'a');
        Assert.IsTrue(ErrorText.Contains('@_row.r '), 'The Default is named: ' + ErrorText);
        Assert.IsFalse(ErrorText.Contains('SECRET'), 'The searched text is not repeated: ' + ErrorText);
        SetSingleMapping(Step, "Transform Operation ori"::"Regex Extract", 'a|(b)', '1');
        AssertExecuteRefused(Step, '{"a":"a"}', 'a');
        // Groups the pattern does not have, and patterns that cannot be used.
        AssertRefused(Step, "Transform Operation ori"::"Regex Extract", '{"a":"x"}', '(x)', '2', 'a');
        AssertRefused(Step, "Transform Operation ori"::"Regex Extract", '{"a":"x"}', '(?<n>x)', 'N', 'a');
        AssertRefused(Step, "Transform Operation ori"::"Regex Extract", '{"a":"x"}', '(x)', '@1', 'a');
        AssertPatternRefusals(Step, "Transform Operation ori"::"Regex Extract");
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_465_AC3_DefaultAllowsNoMatch()
    var
        Step: Record "Playbook Step ori";
    begin
        // Clarification 1
        CreateTransform(Step);
        AddArgMapping(Step, 10000, 'found', 'a', "Transform Operation ori"::"Regex Extract", 'a|b(\d*)', '1');
        AddArgMapping(Step, 20000, 'no', '@_row.found', "Transform Operation ori"::Default, 'none', '');
        AssertOutput(Step, '{"a":"b12"}', '{"found":"12","no":"12"}');
        AssertOutput(Step, '{"a":"x"}', '{"found":null,"no":"none"}');
        AssertOutput(Step, '{"a":"a"}', '{"found":null,"no":"none"}');
        AssertOutput(Step, '{"a":"b"}', '{"found":"","no":"none"}');
        // The Default allows no match, and nothing else.
        AssertTextRefusals(Step);
        SetSingleMapping(Step, "Transform Operation ori"::"Regex Extract", '(', '');
        AddArgMapping(Step, 20000, 'no', '@_row.r', "Transform Operation ori"::Default, 'none', '');
        AssertExecuteRefused(Step, '{"a":"b"}', 'a');
        SetSingleMapping(Step, "Transform Operation ori"::"Regex Extract", 'b', '1');
        AddArgMapping(Step, 20000, 'no', '@_row.r', "Transform Operation ori"::Default, 'none', '');
        AssertExecuteRefused(Step, '{"a":"b"}', 'a');
        SetSingleMapping(Step, "Transform Operation ori"::"Regex Extract", '(a+)+$', '');
        AddArgMapping(Step, 20000, 'no', '@_row.r', "Transform Operation ori"::Default, 'none', '');
        AssertExecuteRefused(Step, SourceJson(RepeatText('a', 60) + '!'), 'a');
        // A Default on another target, and one that comes first, do not count.
        SetSingleMapping(Step, "Transform Operation ori"::"Regex Extract", 'b', '');
        AddArgMapping(Step, 20000, 'no', 'a', "Transform Operation ori"::Default, 'none', '');
        AssertExecuteRefused(Step, '{"a":"x"}', 'a');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_465_AC3_RegexIsMatch()
    var
        Step: Record "Playbook Step ori";
    begin
        CreateTransform(Step);
        AssertMatch(Step, '^SR-\d{5}$', 'SR-10234', true);
        AssertMatch(Step, '^SR-\d{5}$', 'sr-10234', false);
        AssertMatch(Step, '(?i)^sr-\d{5}$', 'SR-10234', true);
        AssertMatch(Step, '^$', '', true);
        AssertMatch(Step, 'x', '', false);
        AssertMatch(Step, '(?i)ÞÓR', 'þór', true);
        AssertMatch(Step, 'a.b', 'a' + Character(10) + 'b', false);
        AssertMatch(Step, '(?m)^b$', 'a' + Character(10) + 'b', true);
        // An @ is ordinary, except at the start of a pattern.
        AssertMatch(Step, '^\w+@\w+\.is$', 'jon@example.is', true);
        AssertMatch(Step, '[@]example', 'jon@example.is', true);
        AssertPatternRefusals(Step, "Transform Operation ori"::"Regex Is Match");
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_465_AC3_CheckStepUsesTheAnswer()
    begin
        AssertCheckRun('SR-10234', 'yes');
        AssertCheckRun('10234', 'no');
        AssertCheckRun('', 'no');
    end;

    [Test]
    procedure Scenario_465_AC3_StartConditionUsesTheAnswer()
    var
        Step: Record "Playbook Step ori";
        LaterStep: Record "Playbook Step ori";
        Workspace: Codeunit "Playbook Workspace ori";
        Token: JsonToken;
        Initial: JsonObject;
        Number: Text;
    begin
        CreateTransform(Step);
        Step.SetRequestTemplate('{"no":"@_initial.no"}');
        Step."Result Log Paths" := 'looksRight';
        Step."Next Step No. (Success)" := 20;
        Step.Modify(true);
        AddArgMapping(Step, 10000, 'looksRight', 'no', "Transform Operation ori"::"Regex Is Match", '^SR-\d{5}$', '');
        AddBranch(LaterStep, Step, 20, 'yes');
        AddCondition(LaterStep, "Playbook Cond. Type ori"::Start, '10.looksRight', 'true');
        foreach Number in 'SR-10234,10234'.Split(',') do begin
            Clear(Initial);
            Initial.Add('no', Number);
            RunWith(Step."Playbook Code", Initial);
            Assert.AreEqual(Number = 'SR-10234', Workspace.GetToken('20.branch', Token), 'Later step for ' + Number);
        end;
        Lib.Cleanup(Step."Playbook Code");
        Commit();
    end;

    [Test]
    procedure Scenario_465_AC4_RegexReplace()
    var
        Step: Record "Playbook Step ori";
        Pattern: Text;
    begin
        Pattern := '\b(\d{2})/(\d{2})/(\d{2})\b';
        CreateTransform(Step);
        AssertChanged(Step, "Transform Operation ori"::"Regex Replace", Pattern, '$2.$1.$3', 'Greitt 05/20/26 í banka', 'Greitt 20.05.26 í banka');
        AssertChanged(Step, "Transform Operation ori"::"Regex Replace", Pattern, '$2.$1.$3', 'Frá 05/20/26 til 06/21/26.', 'Frá 20.05.26 til 21.06.26.');
        AssertChanged(Step, "Transform Operation ori"::"Regex Replace", Pattern, '$2.$1.$3', 'engin dagsetning', 'engin dagsetning');
        AssertChanged(Step, "Transform Operation ori"::"Regex Replace", Pattern, '$2.$1.$3', '', '');
        AssertChanged(Step, "Transform Operation ori"::"Regex Replace", '(?<n>\d+) kr', '$$${n}', '15 kr', '$15');
        AssertChanged(Step, "Transform Operation ori"::"Regex Replace", '\s+', '', 'a ' + Character(10) + 'b', 'ab');
        AssertChanged(Step, "Transform Operation ori"::"Regex Replace", ' at ', '@', 'jon at example', 'jon@example');
        AssertChanged(Step, "Transform Operation ori"::"Regex Replace", 'x', '@10.r', 'x', '@10.r');
        AssertPatternRefusals(Step, "Transform Operation ori"::"Regex Replace");
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_465_AC5_InvoiceNumberInACheck()
    begin
        AssertInvoiceRun('Payment of invoice  SR-10234 , thank you', 'yes');
        AssertInvoiceRun('Payment of invoice  SR-10235 , thank you', 'no');
        AssertInvoiceRun('Thank you', 'no');
    end;

    [Test]
    procedure Scenario_465_AC6_ThousandRowsThroughRunner()
    var
        First: Record "Playbook Step ori";
        Step: Record "Playbook Step ori";
        Workspace: Codeunit "Playbook Workspace ori";
        Initial: JsonObject;
        Row: JsonObject;
        Rows: JsonArray;
        Token: JsonToken;
        RowToken: JsonToken;
        Number: Text;
        Index: Integer;
    begin
        // The time is recorded on the PR, it is not a limit.
        for Index := 1 to 1000 do begin
            Clear(Row);
            Row.Add('text', '  Reikningur SR-' + Format(10000 + Index, 0, 9) + ' 05/20/26' + Character(160));
            Rows.Add(Row);
        end;
        CreateTransform(First);
        First.SetRequestTemplate('{"rows":"@_initial.rows"}');
        First."Next Step No. (Success)" := 20;
        First.Modify(true);
        AddMapping(First, 10000, 'result', 'rows', "Transform Operation ori"::Copy);
        Step := First;
        Step."Step No." := 20;
        Step."Iterate Source Step No." := 10;
        Step."Iterate Array Path" := 'result';
        Step."Stop On Item Error" := true;
        Step."Next Step No. (Success)" := 0;
        Step.Insert(true);
        AddArgMapping(Step, 10000, 'trimmed', 'text', "Transform Operation ori"::Trim, '', '');
        AddArgMapping(Step, 20000, 'word', '@_row.trimmed', "Transform Operation ori"::Substring, '1', '10');
        AddArgMapping(Step, 30000, 'dated', '@_row.trimmed', "Transform Operation ori"::"Regex Replace", '\b(\d{2})/(\d{2})/(\d{2})\b', '$2.$1.$3');
        AddArgMapping(Step, 40000, 'no', '@_row.dated', "Transform Operation ori"::"Regex Extract", 'SR-(\d+)', '1');
        AddArgMapping(Step, 50000, 'odd', '@_row.no', "Transform Operation ori"::"Regex Is Match", '[13579]$', '');
        Initial.Add('rows', Rows);
        Commit();
        RunWith(Step."Playbook Code", Initial);
        Assert.IsTrue(Workspace.GetToken('20.result', Token), 'Rows');
        Assert.AreEqual(1000, Token.AsArray().Count(), 'Every row is transformed');
        for Index := 1 to 1000 do begin
            Token.AsArray().Get(Index - 1, RowToken);
            Number := Format(10000 + Index, 0, 9);
            Assert.AreEqual('Reikningur', Member(RowToken, 'word').AsText(), 'Substring in row ' + Format(Index));
            Assert.AreEqual('Reikningur SR-' + Number + ' 20.05.26', Member(RowToken, 'dated').AsText(), 'Replace in row ' + Format(Index));
            Assert.AreEqual(Number, Member(RowToken, 'no').AsText(), 'Extract in row ' + Format(Index));
            Assert.AreEqual(Index mod 2 = 1, Member(RowToken, 'odd').AsBoolean(), 'Is Match in row ' + Format(Index));
        end;
        Lib.Cleanup(Step."Playbook Code");
        Commit();
    end;

    [Test]
    procedure Scenario_465_Rule9_RefusalsAreLocalized()
    var
        Step: Record "Playbook Step ori";
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        CreateTransform(Step);
        SetSingleMapping(Step, "Transform Operation ori"::"Regex Extract", 'x', '');
        GlobalLanguage(1033);
        Assert.AreEqual('Transform step 10, target r, row 0, source a: the pattern has no match, or the group took no part in it. Add a later Default mapping that reads @_row.r to allow this.',
            AssertExecuteRefused(Step, '{"a":"SECRET"}', 'a'), 'en-US');
        GlobalLanguage(1039);
        Assert.AreEqual('Umbreytingarskref 10, markslóð r, röð 0, uppruni a: mynstrið á enga samsvörun eða hópurinn tók ekki þátt í henni. Bættu við síðari vörpun með aðgerðinni Sjálfgefið gildi sem les @_row.r til að leyfa þetta.',
            AssertExecuteRefused(Step, '{"a":"SECRET"}', 'a'), 'is-IS');
        SetSingleMapping(Step, "Transform Operation ori"::"Regex Is Match", '(a+)+$', '');
        Assert.IsTrue(AssertExecuteRefused(Step, SourceJson(RepeatText('a', 60) + '!'), 'a').Contains('stöðvaður við tímamörkin, 1000 millisekúndur'), 'is-IS time limit');
        GlobalLanguage(PreviousLanguage);
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_465_ExecutesWithViewerPermissionSet()
    var
        Step: Record "Playbook Step ori";
        Playbook: Record "Playbook ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
    begin
        CreateTransform(Step);
        AddArgMapping(Step, 10000, 't', 'a', "Transform Operation ori"::Trim, '', '');
        AddArgMapping(Step, 20000, 'x', '@_row.t', "Transform Operation ori"::"Regex Extract", '(\d)(\d)', '2');
        AddArgMapping(Step, 30000, 'm', '@_row.t', "Transform Operation ori"::"Regex Is Match", '^\d+$', '');
        LowerPermissions.SetExactPermissionSet('BIFROST PlaybVw ori');
        AssertOutput(Step, '{"a":" 12 "}', '{"t":"12","x":"2","m":true}');
        // The set reads definitions only: a write proves that the lowered permissions are in force.
        Playbook.Code := 'T465DENIED';
        asserterror Playbook.Insert();
        Assert.ExpectedErrorCode('DB:ClientInsertDenied');
        LowerPermissions.SetOutsideO365Scope();
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_465_AC8_ExportImportKeepsPatterns()
    var
        Step: Record "Playbook Step ori";
        Export: Codeunit "Table JSON Export ori";
        Import: Codeunit "Table JSON Import ori";
        Envelope: JsonObject;
        Pattern: Text[250];
    begin
        // The operations themselves are covered by Scenario_428_AC5_ExportImportKeepsNewOperations, which reads the enum.
        Pattern := '(?i)^"þ\\\d{2}"\s<&>|' + PadStr('', 220, 'x');
        CreateTransform(Step);
        SetSingleMapping(Step, "Transform Operation ori"::"Regex Replace", Pattern, '$1 ${n} @');
        Envelope := Export.ExportPlaybook(Step."Playbook Code");
        Lib.Cleanup(Step."Playbook Code");
        Import.ImportPlaybookFromUI(Envelope);
        AssertArguments(Step, 10000, Pattern, '$1 ${n} @');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_465_RenumberKeepsPatternsAndMovesTheSource()
    var
        Step: Record "Playbook Step ori";
        NextStep: Record "Playbook Step ori";
        Mapping: Record "Playbook Transform ori";
    begin
        // Clarification 3: arguments are constants, only Source Path is a reference.
        CreateTransform(Step);
        AddMapping(Step, 10000, 'x', 'x', "Transform Operation ori"::Copy);
        NextStep := Step;
        NextStep."Step No." := 20;
        NextStep.Insert(true);
        AddArgMapping(NextStep, 10000, 'r', '@10.x', "Transform Operation ori"::"Regex Replace", '@10.x', '@10.x');
        Step.Get(Step."Playbook Code", 10);
        Step.Rename(Step."Playbook Code", 15);
        AssertArguments(NextStep, 10000, '@10.x', '@10.x');
        Mapping.Get(NextStep."Playbook Code", 20, 10000);
        Assert.AreEqual('@15.x', Mapping."Source Path", 'The source follows its step');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_557_AC1_LicencePlateExample()
    var
        Step: Record "Playbook Step ori";
    begin
        CreateTransform(Step);
        AddArgMapping(Step, 10000, 'plates', 'text', "Transform Operation ori"::"Regex Extract All", PlatePattern(), '1,2,3');
        AssertOutput(Step, '{"text":"Viðgerð á \"AB123\" og VW 201. Dekk undir ABC-12"}', '{"plates":[{"value":"AB123"},{"value":"VW201"},{"value":"ABC12"}]}');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_557_AC1_EmptyListAndEmptyValues()
    var
        Step: Record "Playbook Step ori";
    begin
        CreateTransform(Step);
        // Rule 1: no match, also in an empty text, is an empty list and not an error.
        AssertExtractAll(Step, 'x', '', '', 'abc', '[]');
        AssertExtractAll(Step, 'x', '', '', '', '[]');
        // Rule 2: a match with an empty text is left out.
        AssertExtractAll(Step, '^$', '', '', '', '[]');
        AssertExtractAll(Step, 'a*', '', 'KeepDuplicates', 'baaac', '[{"value":"aaa"}]');
        // A group that took no part counts as empty text.
        AssertExtractAll(Step, '(a)|(b)', '1,2', '', 'abc', '[{"value":"a"},{"value":"b"}]');
        AssertExtractAll(Step, '(a)|b', '1', '', 'ab', '[{"value":"a"}]');
        // An empty match is left out also when one of its groups holds text.
        AssertExtractAll(Step, '(?=(abc))', '1', '', 'abc', '[]');
        AssertExtractAll(Step, '(?=(abc))', '1', 'KeepDuplicates', 'abc', '[]');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_557_AC1_GroupsAndDuplicates()
    var
        Step: Record "Playbook Step ori";
    begin
        CreateTransform(Step);
        AssertExtractAll(Step, '([A-Z])-(\d)', '0', '', 'A-1', '[{"value":"A-1"}]');
        AssertExtractAll(Step, '([A-Z])-(\d)', ' 2 , 1 ', '', 'A-1', '[{"value":"1A"}]');
        AssertExtractAll(Step, '([A-Z])-(\d)', '1,1', '', 'A-1', '[{"value":"AA"}]');
        // Each value once, where it came first; case, spaces and accents count, nothing is trimmed.
        AssertExtractAll(Step, ' ?[aAá]', '', '', 'aAa á a', '[{"value":"a"},{"value":"A"},{"value":" á"},{"value":" a"}]');
        AssertExtractAll(Step, '[aA]', '', 'KeepDuplicates', 'aAa', '[{"value":"a"},{"value":"A"},{"value":"a"}]');
        // Equal after the groups are joined.
        AssertExtractAll(Step, '(\w)-(\w)', '1,2', '', 'a-b a-b', '[{"value":"ab"}]');
        // A named group also has a number; .NET numbers the groups without a name first.
        AssertExtractAll(Step, '(?<part>abc)', '1', '', 'abc', '[{"value":"abc"}]');
        AssertExtractAll(Step, '(?<a>x)(y)', '1,2', '', 'xy', '[{"value":"yx"}]');
        AssertExtractAll(Step, '(?<a>x)(y)', '2,a', '', 'xy', '[{"value":"xx"}]');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_557_AC4_IcelandicLettersLineBreaksAndNamedGroups()
    var
        Step: Record "Playbook Step ori";
        Input: JsonObject;
        InputText: Text;
    begin
        CreateTransform(Step);
        Input.Add('a', 'Þórður' + LineBreak() + 'æði' + LineBreak() + 'ÖL');
        Input.WriteTo(InputText);
        AddArgMapping(Step, 10000, 'r', 'a', "Transform Operation ori"::"Regex Extract All", '(?m)^(?<first>\p{L})(?<rest>\p{L}*)\r?$', 'first,rest');
        AssertOutput(Step, InputText, '{"r":[{"value":"Þórður"},{"value":"æði"},{"value":"ÖL"}]}');
        AssertExtractAll(Step, '(?<first>\p{Lu})\p{Ll}+', 'first', '', 'Ásta Örn', '[{"value":"Á"},{"value":"Ö"}]');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_557_AC1_Refusals()
    var
        Step: Record "Playbook Step ori";
        Operation: Enum "Transform Operation ori";
        Groups: List of [Text];
        Invalid: Text;
        ErrorText: Text;
    begin
        CreateTransform(Step);
        Operation := "Transform Operation ori"::"Regex Extract All";
        AssertPatternRefusals(Step, Operation);
        Groups.AddRange('1,,2', '1,', ',1', '3', '1,x', '@1', '1,@2');
        foreach Invalid in Groups do
            AssertRefused(Step, Operation, '{"a":"SECRET"}', '(S)(E)', Invalid, 'a');
        AssertRefused(Step, Operation, '{"a":"SECRET"}', '(?<no>S)', 'No', 'a');
        foreach Invalid in InvalidOptions() do begin
            SetExtractAll(Step, 'S', '', Invalid);
            ErrorText := AssertExecuteRefused(Step, '{"a":"SECRET"}', 'a');
            Assert.IsTrue(ErrorText.Contains('KeepDuplicates'), 'Argument 3: ' + ErrorText);
            Assert.IsFalse(ErrorText.Contains('SECRET'), 'The searched text is not repeated: ' + ErrorText);
        end;
        // Source: a number or a boolean is read as text; the rest is refused with the other text operations.
        AssertValue(Step, Operation, '{"a":10.0}', '\d+', '', '{"r":[{"value":"10"}]}');
        AssertValue(Step, Operation, '{"a":true}', 'true', '', '{"r":[{"value":"true"}]}');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_557_AC1_AtMostTenThousandValues()
    var
        Step: Record "Playbook Step ori";
        TransformText: Codeunit "Transform Text ori";
        Builder: TextBuilder;
        Input: JsonObject;
        InputText: Text;
        Index: Integer;
    begin
        CreateTransform(Step);
        for Index := 1 to 10000 do
            Builder.Append(Format(Index, 0, 9) + ' ');
        SetExtractAll(Step, '\d+', '', '');
        Assert.AreEqual(10000, ExtractCount(Step, Builder.ToText()), '10 000 values pass');
        // Duplicates and empty values do not count.
        Assert.AreEqual(10000, ExtractCount(Step, Builder.ToText() + Builder.ToText()), 'Duplicates do not count');
        Builder.Append('10001');
        Input.Add('a', Builder.ToText());
        Input.WriteTo(InputText);
        Assert.IsTrue(AssertExecuteRefused(Step, InputText, 'a').Contains(TransformText.TooManyValuesReason()), '10 001 values');
        SetExtractAll(Step, '\d', '', 'KeepDuplicates');
        Assert.IsTrue(AssertExecuteRefused(Step, SourceJson(RepeatText('1', 10001)), 'a').Contains('10000'), 'Every match counts with KeepDuplicates');
        Assert.AreEqual(10000, ExtractCount(Step, RepeatText('1', 10000)), '10 000 matches pass');
        SetExtractAll(Step, '\d', '', '');
        Assert.AreEqual(1, ExtractCount(Step, RepeatText('1', 10001)), 'More matches than the limit, one value');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_557_AC3_UblInvoiceAndOneMillionCharacters()
    var
        Step: Record "Playbook Step ori";
        Invoice: Text;
        Long: Text;
    begin
        CreateTransform(Step);
        SetExtractAll(Step, PlatePattern(), '1,2,3', '');
        Invoice := NavApp.GetResourceAsText('FULL-380-BIS30.xml', TextEncoding::UTF8);
        Assert.IsTrue(Invoice.Contains('</cbc:ID>'), 'The invoice text is read');
        Invoice := Invoice.Replace('</Invoice>', '<cbc:Note>Viðgerð á "AB123" og VW 201. Dekk undir ABC-12, aftur AB-123</cbc:Note></Invoice>');
        AssertOutput(Step, SourceJson(Invoice), '{"r":[{"value":"AB123"},{"value":"VW201"},{"value":"ABC12"}]}');
        // 1 000 000 characters: 10 000 matches that give three values, and every match kept.
        Long := RepeatText(PadStr('AB123 ', 100, '.'), 10000);
        Assert.AreEqual(1000000, StrLen(Long), 'Length');
        Assert.AreEqual(1, ExtractCount(Step, Long), 'Each value once');
        SetExtractAll(Step, PlatePattern(), '1,2,3', 'KeepDuplicates');
        Assert.AreEqual(10000, ExtractCount(Step, Long), 'Every match');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_557_AC2_CountLookupAndFilterText()
    var
        Step: Record "Playbook Step ori";
        Input: JsonObject;
        Output: JsonObject;
        Response: Text;
        ErrorText: Text;
        Source: Text;
    begin
        CreateTransform(Step);
        AddArgMapping(Step, 10000, 'plates', 'a', "Transform Operation ori"::"Regex Extract All", '[A-Z]{2}\d', '');
        AddArgMapping(Step, 20000, 'n', '@_row.plates', "Transform Operation ori"::Count, '', '');
        AddArgMapping(Step, 30000, 'found', 'key', "Transform Operation ori"::Lookup, '@_row.plates', 'value');
        SetArgument3(Step, 30000, 'value');
        AddArgMapping(Step, 40000, 'filter', '@_row.plates', "Transform Operation ori"::"Filter Text", 'value', '');
        AddArgMapping(Step, 50000, 'first', '@_row.plates[0].value', "Transform Operation ori"::Copy, '', '');
        // The same filter as from the same list given in the input.
        AddArgMapping(Step, 60000, 'same', 'rows', "Transform Operation ori"::"Filter Text", 'value', '');
        Input.ReadFrom('{"a":"AB1 CD2","key":"CD2","rows":[{"value":"AB1"},{"value":"CD2"}]}');
        Assert.IsTrue(Executor.Execute(Step, Input, Response, ErrorText), ErrorText);
        Output.ReadFrom(Response);
        Assert.AreEqual(2, Member(Output.AsToken(), 'n').AsInteger(), 'Count');
        Assert.AreEqual('CD2', Member(Output.AsToken(), 'found').AsText(), 'Lookup');
        Assert.AreEqual('AB1', Member(Output.AsToken(), 'first').AsText(), 'Child of the list');
        Assert.AreEqual(Member(Output.AsToken(), 'same').AsText(), Member(Output.AsToken(), 'filter').AsText(), 'Filter Text');
        Assert.IsTrue(Member(Output.AsToken(), 'filter').AsText().Contains('CD2'), 'Filled filter');
        // An empty list: Count is 0, Lookup finds nothing unless a Default reads its target, Filter Text is refused.
        Source := '{"a":"none","key":"CD2"}';
        SetEmptyConsumer(Step, "Transform Operation ori"::Count, '', '', '');
        AssertOutput(Step, Source, '{"plates":[],"n":0}');
        SetEmptyConsumer(Step, "Transform Operation ori"::Lookup, '@_row.plates', 'value', 'value');
        AssertExecuteRefused(Step, Source, 'key');
        AddArgMapping(Step, 30000, 'fallback', '@_row.r', "Transform Operation ori"::Default, 'none', '');
        AssertOutput(Step, Source, '{"plates":[],"r":null,"fallback":"none"}');
        SetEmptyConsumer(Step, "Transform Operation ori"::"Filter Text", 'value', '', '');
        AssertExecuteRefused(Step, Source, '@_row.plates');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_557_AC2_RepeatingStepFilledAndEmpty()
    begin
        AssertRepeatRun('AB1 CD2', 2);
        AssertRepeatRun('none', 0);
    end;

    [Test]
    procedure Scenario_557_AC5_ExportImportKeepsArgumentsAndRuns()
    var
        First: Record "Playbook Step ori";
        Rows: Record "Playbook Step ori";
        Mapping: Record "Playbook Transform ori";
        Export: Codeunit "Table JSON Export ori";
        Import: Codeunit "Table JSON Import ori";
        TransformVerify: Codeunit "Playbook Transform Verify ori";
        Findings: JsonArray;
        Envelope: JsonObject;
    begin
        CreatePlateRun(First, Rows, 'AB-123 AB123');
        Mapping.Get(First."Playbook Code", 10, 10000);
        Mapping."Argument 3" := 'KeepDuplicates';
        Mapping.Modify(true);
        Envelope := Export.ExportPlaybook(First."Playbook Code");
        Lib.Cleanup(First."Playbook Code");
        Import.ImportPlaybookFromUI(Envelope);
        Mapping.Get(First."Playbook Code", 10, 10000);
        Assert.IsTrue(Mapping.Operation = Mapping.Operation::"Regex Extract All", 'Operation');
        Assert.AreEqual(PlatePattern(), Mapping."Argument 1", 'Argument 1');
        Assert.AreEqual('1,2,3', Mapping."Argument 2", 'Argument 2');
        Assert.AreEqual('KeepDuplicates', Mapping."Argument 3", 'Argument 3');
        First.Get(First."Playbook Code", 10);
        Rows.Get(First."Playbook Code", 20);
        TransformVerify.CheckStep(First, Findings);
        TransformVerify.CheckStep(Rows, Findings);
        Assert.AreEqual(0, Findings.Count(), 'No findings after the import');
        AssertPlateRun(First, 2);
    end;

    [Test]
    procedure Scenario_557_RefusalsAreLocalized()
    var
        Step: Record "Playbook Step ori";
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        CreateTransform(Step);
        GlobalLanguage(1033);
        AssertReason(Step, '1,,2', '', 'Argument 2 has an empty group. Write the numbers or names of the groups with one comma between them.');
        AssertReason(Step, '', 'x', 'Argument 3 of Regex Extract All must be empty or KeepDuplicates.');
        SetExtractAll(Step, '\d', '', 'KeepDuplicates');
        Assert.IsTrue(AssertExecuteRefused(Step, SourceJson(RepeatText('1', 10001)), 'a').Contains('the pattern gives more than 10000 values, the limit of one list.'), 'en-US limit');
        GlobalLanguage(1039);
        AssertReason(Step, '1,,2', '', 'viðfang 2 hefur tóman hóp. Skrifaðu númer eða heiti hópanna með einni kommu á milli þeirra.');
        AssertReason(Step, '', 'x', 'viðfang 3 við Sækja allt með reglulegri segð verður að vera autt eða KeepDuplicates.');
        SetExtractAll(Step, '\d', '', 'KeepDuplicates');
        Assert.IsTrue(AssertExecuteRefused(Step, SourceJson(RepeatText('1', 10001)), 'a').Contains('mynstrið gefur fleiri en 10000 gildi, sem er hámark eins lista.'), 'is-IS limit');
        GlobalLanguage(PreviousLanguage);
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_557_ExecutesWithViewerPermissionSet()
    var
        Step: Record "Playbook Step ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
    begin
        CreateTransform(Step);
        SetExtractAll(Step, '\d', '', '');
        LowerPermissions.SetExactPermissionSet('BIFROST PlaybVw ori');
        AssertOutput(Step, '{"a":"1 2"}', '{"r":[{"value":"1"},{"value":"2"}]}');
        LowerPermissions.SetOutsideO365Scope();
        Lib.Cleanup(Step."Playbook Code");
    end;

    local procedure PlatePattern(): Text[250]
    begin
        exit('\b([A-Z]{2})[ -]?([A-Z0-9])[ -]?([0-9]{2})\b');
    end;

    local procedure InvalidOptions() Options: List of [Text]
    begin
        Options.AddRange('keepDuplicates', 'KeepDuplicates ', 'x', '@_row.a');
    end;

    local procedure SetArgument3(Step: Record "Playbook Step ori"; LineNo: Integer; Argument3: Text)
    var
        Mapping: Record "Playbook Transform ori";
    begin
        Mapping.Get(Step."Playbook Code", Step."Step No.", LineNo);
        Mapping."Argument 3" := CopyStr(Argument3, 1, MaxStrLen(Mapping."Argument 3"));
        Mapping.Modify(true);
    end;

    local procedure SetExtractAll(Step: Record "Playbook Step ori"; Pattern: Text; Groups: Text; Option: Text)
    begin
        SetSingleMapping(Step, "Transform Operation ori"::"Regex Extract All", Pattern, Groups);
        SetArgument3(Step, 10000, Option);
    end;

    local procedure AssertExtractAll(Step: Record "Playbook Step ori"; Pattern: Text; Groups: Text; Option: Text; Value: Text; Expected: Text)
    begin
        SetExtractAll(Step, Pattern, Groups, Option);
        AssertOutput(Step, SourceJson(Value), '{"r":' + Expected + '}');
    end;

    local procedure AssertReason(Step: Record "Playbook Step ori"; Groups: Text; Option: Text; Expected: Text)
    var
        ErrorText: Text;
    begin
        SetExtractAll(Step, '(S)', Groups, Option);
        ErrorText := AssertExecuteRefused(Step, '{"a":"SECRET"}', 'a');
        Assert.IsTrue(ErrorText.Contains(Expected), Expected + ' in ' + ErrorText);
    end;

    local procedure ExtractCount(Step: Record "Playbook Step ori"; Value: Text): Integer
    var
        Input: JsonObject;
        Output: JsonObject;
        Token: JsonToken;
        Response: Text;
        ErrorText: Text;
    begin
        Input.Add('a', Value);
        Assert.IsTrue(Executor.Execute(Step, Input, Response, ErrorText), ErrorText);
        Output.ReadFrom(Response);
        Output.Get('r', Token);
        exit(Token.AsArray().Count());
    end;

    local procedure SetEmptyConsumer(Step: Record "Playbook Step ori"; Operation: Enum "Transform Operation ori"; Argument1: Text[250]; Argument2: Text[250]; Argument3: Text)
    var
        Mapping: Record "Playbook Transform ori";
        Target: Text[250];
        Source: Text[250];
    begin
        Mapping.SetRange("Playbook Code", Step."Playbook Code");
        Mapping.DeleteAll(true);
        AddArgMapping(Step, 10000, 'plates', 'a', "Transform Operation ori"::"Regex Extract All", '[A-Z]{2}\d', '');
        Target := 'r';
        Source := '@_row.plates';
        if Operation = Operation::Count then
            Target := 'n';
        if Operation = Operation::Lookup then
            Source := 'key';
        AddArgMapping(Step, 20000, Target, Source, Operation, Argument1, Argument2);
        SetArgument3(Step, 20000, Argument3);
    end;

    local procedure CreatePlateRun(var First: Record "Playbook Step ori"; var Rows: Record "Playbook Step ori"; Value: Text)
    begin
        CreateTransform(First);
        First.SetRequestTemplate(SourceJson(Value));
        First."Next Step No. (Success)" := 20;
        First.Modify(true);
        AddArgMapping(First, 10000, 'plates', 'a', "Transform Operation ori"::"Regex Extract All", PlatePattern(), '1,2,3');
        AddRowStep(Rows, First."Playbook Code", 10, 'plates', 0);
        AddMapping(Rows, 10000, 'plate', 'value', "Transform Operation ori"::Copy);
    end;

    local procedure AssertPlateRun(First: Record "Playbook Step ori"; ExpectedRows: Integer)
    var
        Instance: Record "Playbook Instance ori";
        Runner: Codeunit "Playbook Runner ori";
        Workspace: Codeunit "Playbook Workspace ori";
        InitialRequest: BigText;
        Response: BigText;
        InstanceId: Guid;
        Token: JsonToken;
        Count: Integer;
    begin
        Commit();
        Runner.Run(First."Playbook Code", InitialRequest, Response, InstanceId);
        Instance.Get(InstanceId);
        Assert.IsTrue(Instance.Status = Instance.Status::Completed, 'The run completes');
        if Workspace.GetToken('20.result', Token) then
            Count := Token.AsArray().Count();
        Assert.AreEqual(ExpectedRows, Count, 'One row for each value');
        Lib.Cleanup(First."Playbook Code");
        Commit();
    end;

    local procedure AssertRepeatRun(Value: Text; ExpectedRows: Integer)
    var
        First: Record "Playbook Step ori";
        Rows: Record "Playbook Step ori";
    begin
        CreatePlateRun(First, Rows, Value.Replace('AB1', 'AB-101').Replace('CD2', 'CD-202'));
        AssertPlateRun(First, ExpectedRows);
    end;

    local procedure TextOperations() Operations: List of [Enum "Transform Operation ori"]
    begin
        Operations.Add("Transform Operation ori"::Trim);
        Operations.Add("Transform Operation ori"::"Upper Case");
        Operations.Add("Transform Operation ori"::"Lower Case");
        Operations.Add("Transform Operation ori"::Substring);
        Operations.Add("Transform Operation ori"::"Regex Replace");
        Operations.Add("Transform Operation ori"::"Regex Extract");
        Operations.Add("Transform Operation ori"::"Regex Is Match");
        Operations.Add("Transform Operation ori"::"Regex Extract All");
    end;

    // One valid mapping for the operation.
    local procedure SetText(Step: Record "Playbook Step ori"; Operation: Enum "Transform Operation ori")
    begin
        SetSingleMapping(Step, Operation, '1', '');
    end;

    local procedure AssertTextRefusals(Step: Record "Playbook Step ori")
    var
        ErrorText: Text;
    begin
        AssertExecuteRefused(Step, '{}', 'a');
        AssertExecuteRefused(Step, '{"a":null}', 'a');
        AssertExecuteRefused(Step, '{"a":["x"]}', 'a');
        AssertExecuteRefused(Step, '{"a":{"x":"y"}}', 'a');
        ErrorText := AssertExecuteRefused(Step, '{"a":1234567890.123456789}', 'a');
        Assert.IsFalse(ErrorText.Contains('1234567890'), 'The value is not repeated: ' + ErrorText);
    end;

    local procedure AssertPatternRefusals(Step: Record "Playbook Step ori"; Operation: Enum "Transform Operation ori")
    begin
        AssertRefused(Step, Operation, '{"a":"x"}', '', '', 'a');
        AssertRefused(Step, Operation, '{"a":"x"}', '(x', '', 'a');
        AssertRefused(Step, Operation, '{"a":"x"}', '[', '', 'a');
        AssertRefused(Step, Operation, '{"a":"x"}', '*', '', 'a');
        // A pattern from data
        AssertRefused(Step, Operation, '{"a":"x","p":"x"}', '@_row.p', '', 'a');
        AssertRefused(Step, Operation, '{"a":"x"}', '@', '', 'a');
    end;

    local procedure AssertChanged(Step: Record "Playbook Step ori"; Operation: Enum "Transform Operation ori"; Argument1: Text; Argument2: Text; Value: Text; Expected: Text)
    var
        Input: JsonObject;
        Output: JsonObject;
        Response: Text;
        ErrorText: Text;
    begin
        SetSingleMapping(Step, Operation, Argument1, Argument2);
        Input.ReadFrom(SourceJson(Value));
        Assert.IsTrue(Executor.Execute(Step, Input, Response, ErrorText), Format(Operation) + ' ' + Argument1 + ': ' + ErrorText);
        Output.ReadFrom(Response);
        Assert.AreEqual(Expected, Member(Output.AsToken(), 'r').AsText(), Format(Operation) + ' ' + Argument1);
    end;

    local procedure AssertMatch(Step: Record "Playbook Step ori"; Pattern: Text; Value: Text; Expected: Boolean)
    begin
        SetSingleMapping(Step, "Transform Operation ori"::"Regex Is Match", Pattern, '');
        // A JSON Boolean, not a text
        AssertOutput(Step, SourceJson(Value), '{"r":' + Format(Expected, 0, 9) + '}');
    end;

    local procedure InvalidPositions() Positions: List of [Text]
    begin
        Positions.Add('');
        Positions.Add('0');
        Positions.Add('-1');
        Positions.Add('+1');
        Positions.Add('1.5');
        Positions.Add('1.0');
        Positions.Add('1,0');
        Positions.Add(' 1');
        Positions.Add('x');
        Positions.Add('@10.x');
        Positions.Add('99999999999');
    end;

    // Step 10 is a Check that asks whether the number looks right; step 20 follows a yes and step 30 a no.
    local procedure AssertCheckRun(Number: Text; Expected: Text)
    var
        Step: Record "Playbook Step ori";
        Initial: JsonObject;
    begin
        CreateCheck(Step, '{"no":"@_initial.no"}');
        AddArgMapping(Step, 10000, 'looksRight', 'no', "Transform Operation ori"::"Regex Is Match", '^SR-\d{5}$', '');
        AddCondition(Step, "Playbook Cond. Type ori"::Success, 'looksRight', 'true');
        Initial.Add('no', Number);
        AssertBranch(Step, Initial, Expected);
    end;

    // The mappings of the help example.
    local procedure AssertInvoiceRun(Description: Text; Expected: Text)
    var
        Step: Record "Playbook Step ori";
        Initial: JsonObject;
    begin
        CreateCheck(Step, '{"description":"@_initial.description"}');
        AddArgMapping(Step, 10000, 'found', 'description', "Transform Operation ori"::"Regex Extract", '(?i)invoice([^,]*)', '1');
        AddArgMapping(Step, 20000, 'text', '@_row.found', "Transform Operation ori"::Default, '', '');
        AddArgMapping(Step, 30000, 'invoiceNo', '@_row.text', "Transform Operation ori"::Trim, '', '');
        AddCondition(Step, "Playbook Cond. Type ori"::Success, 'invoiceNo', 'SR-10234');
        Initial.Add('description', Description);
        AssertBranch(Step, Initial, Expected);
    end;

    local procedure CreateCheck(var Step: Record "Playbook Step ori"; RequestTemplate: Text)
    var
        BranchStep: Record "Playbook Step ori";
    begin
        CreateTransform(Step);
        Step.SetRequestTemplate(RequestTemplate);
        Step."Step Type" := Step."Step Type"::Check;
        Step."Next Step No. (Success)" := 20;
        Step."Next Step No. (Failure)" := 30;
        Step.Modify(true);
        AddBranch(BranchStep, Step, 20, 'yes');
        AddBranch(BranchStep, Step, 30, 'no');
    end;

    local procedure AddBranch(var BranchStep: Record "Playbook Step ori"; Step: Record "Playbook Step ori"; StepNo: Integer; Answer: Text[250])
    begin
        BranchStep.Init();
        BranchStep."Playbook Code" := Step."Playbook Code";
        BranchStep."Step No." := StepNo;
        BranchStep."Step Kind" := BranchStep."Step Kind"::Transform;
        BranchStep."Result Log Paths" := 'branch';
        BranchStep.Insert(true);
        AddArgMapping(BranchStep, 10000, 'branch', '', "Transform Operation ori"::Constant, Answer, '');
    end;

    local procedure AddCondition(Step: Record "Playbook Step ori"; ConditionType: Enum "Playbook Cond. Type ori"; Path: Text[250]; ConditionValue: Text[250])
    var
        Condition: Record "Playbook Condition ori";
    begin
        Condition.Init();
        Condition."Playbook Code" := Step."Playbook Code";
        Condition."Step No." := Step."Step No.";
        Condition."Condition Type" := ConditionType;
        Condition."Group No." := 1;
        Condition."Line No." := 10000;
        Condition.Path := Path;
        Condition.Operator := "Playbook Cond. Operator ori"::Equals;
        Condition.Value := ConditionValue;
        Condition.Insert(true);
    end;

    local procedure AssertBranch(Step: Record "Playbook Step ori"; Initial: JsonObject; Expected: Text)
    var
        Workspace: Codeunit "Playbook Workspace ori";
        Token: JsonToken;
        InitialText: Text;
    begin
        Initial.WriteTo(InitialText);
        RunWith(Step."Playbook Code", Initial);
        Assert.AreEqual(Expected = 'yes', Workspace.GetToken('20.branch', Token), 'Yes branch for ' + InitialText);
        Assert.AreEqual(Expected = 'no', Workspace.GetToken('30.branch', Token), 'No branch for ' + InitialText);
        Lib.Cleanup(Step."Playbook Code");
        Commit();
    end;

    local procedure AssertArguments(Step: Record "Playbook Step ori"; LineNo: Integer; Argument1: Text; Argument2: Text)
    var
        Mapping: Record "Playbook Transform ori";
    begin
        Mapping.Get(Step."Playbook Code", Step."Step No.", LineNo);
        Assert.AreEqual(Argument1, Mapping."Argument 1", Format(Mapping.Operation) + ' Argument 1');
        Assert.AreEqual(Argument2, Mapping."Argument 2", Format(Mapping.Operation) + ' Argument 2');
    end;

    local procedure SetDivide(Step: Record "Playbook Step ori"; Argument1: Text; Precision: Text; Direction: Text[250])
    var
        Mapping: Record "Playbook Transform ori";
    begin
        SetSingleMapping(Step, "Transform Operation ori"::Divide, Argument1, Precision);
        Mapping.Get(Step."Playbook Code", Step."Step No.", 10000);
        Mapping."Argument 3" := Direction;
        Mapping.Modify(true);
    end;

    local procedure AssertDivide(Step: Record "Playbook Step ori"; InputText: Text; Argument1: Text; Precision: Text; Direction: Text[250]; Expected: Decimal)
    var
        Input: JsonObject;
        Output: JsonObject;
        Token: JsonToken;
        Response: Text;
        ErrorText: Text;
    begin
        SetDivide(Step, Argument1, Precision, Direction);
        Input.ReadFrom(InputText);
        Assert.IsTrue(Executor.Execute(Step, Input, Response, ErrorText), InputText + ': ' + ErrorText);
        Output.ReadFrom(Response);
        Output.Get('r', Token);
        Assert.AreEqual(Expected, Token.AsValue().AsDecimal(), InputText + ' / ' + Argument1 + ' ' + Precision + ' ' + Direction);
    end;

    local procedure AssertDivideRefused(Step: Record "Playbook Step ori"; InputText: Text; Argument1: Text; Precision: Text; Direction: Text[250]; SourcePath: Text)
    begin
        SetDivide(Step, Argument1, Precision, Direction);
        AssertExecuteRefused(Step, InputText, SourcePath);
    end;

    local procedure AssertDateRowRefused(Step: Record "Playbook Step ori"; InputText: Text; SourcePath: Text)
    var
        Input: JsonObject;
        Response: Text;
        ErrorText: Text;
    begin
        Input.ReadFrom(InputText);
        Assert.IsFalse(Executor.Execute(Step, Input, Response, ErrorText), 'Must refuse ' + InputText);
        Assert.IsTrue(ErrorText.Contains(' r,') and ErrorText.Contains(SourcePath + ':'), ErrorText);
    end;

    local procedure Member(Token: JsonToken; PropertyName: Text): JsonValue
    var
        Property: JsonToken;
    begin
        Token.AsObject().Get(PropertyName, Property);
        exit(Property.AsValue());
    end;

    local procedure SessionLanguages() Languages: List of [Integer]
    begin
        Languages.Add(1033);
        Languages.Add(1039);
    end;

    // V, L, Á and F are the Icelandic letters for week, current, year and quarter.
    local procedure InvalidDateFormulas() Formulas: List of [Text]
    begin
        Formulas.Add('-7V');
        Formulas.Add('LM');
        Formulas.Add('1Á');
        Formulas.Add('-1F');
        Formulas.Add('LÁ');
        Formulas.Add('-7d');
        Formulas.Add('cm');
        Formulas.Add('CM + 10D');
        Formulas.Add('-7 D');
        Formulas.Add(' -7D');
        Formulas.Add('7');
        Formulas.Add('-');
        Formulas.Add('D');
        Formulas.Add('C');
        Formulas.Add('CC');
        Formulas.Add('C7D');
        Formulas.Add('7D8W');
        Formulas.Add('7D+');
        Formulas.Add('++7D');
        Formulas.Add('7X');
        Formulas.Add('<-7D');
        Formulas.Add('-7D>');
        Formulas.Add('<>');
        Formulas.Add('CM,10D');
        Formulas.Add('99999999999D');
        Formulas.Add('WD9');
        Formulas.Add('2026-12-23');
    end;

    local procedure InvalidDates() Dates: List of [Text]
    begin
        Dates.Add('null');
        Dates.Add('""');
        Dates.Add('20261223');
        Dates.Add('true');
        Dates.Add('["2026-12-23"]');
        Dates.Add('"2026-02-30"');
        Dates.Add('"2027-02-29"');
        Dates.Add('"2026-13-01"');
        Dates.Add('"2026-2-3"');
        Dates.Add('"23.12.2026"');
        Dates.Add('"12/23/2026"');
        Dates.Add('"20261223"');
        Dates.Add('"2026-12-23 "');
        Dates.Add('"2026-12-23T00:00:00"');
        Dates.Add('"2026-12-23T23:30:00Z"');
        Dates.Add('"2026-12-23T10:00:00+01:00"');
        Dates.Add('"0001-01-01"');
        Dates.Add('"0000-00-00"');
        Dates.Add('"1752-12-31"');
        Dates.Add('"today"');
    end;

    local procedure AssertParsed(Step: Record "Playbook Step ori"; XmlText: Text; Argument1: Text; Argument2: Text; Expected: Text)
    begin
        AssertValue(Step, "Transform Operation ori"::"Parse XML", SourceJson(XmlText), Argument1, Argument2, '{"r":' + Expected + '}');
    end;

    local procedure AssertParseRefused(Step: Record "Playbook Step ori"; XmlText: Text; Argument1: Text; Argument2: Text)
    begin
        AssertXmlRefused(Step, "Transform Operation ori"::"Parse XML", SourceJson(XmlText), Argument1, Argument2);
    end;

    local procedure AssertParseRefusedAs(Step: Record "Playbook Step ori"; XmlText: Text; Reason: Text)
    begin
        Assert.IsTrue(AssertXmlRefused(Step, "Transform Operation ori"::"Parse XML", SourceJson(XmlText), '', '').Contains(Reason), 'Reason names ' + Reason);
    end;

    local procedure AssertWritten(Step: Record "Playbook Step ori"; Content: Text; RootName: Text; Expected: Text)
    var
        Input: JsonObject;
        Output: JsonObject;
        Token: JsonToken;
        Response: Text;
        ErrorText: Text;
    begin
        SetSingleMapping(Step, "Transform Operation ori"::"Write XML", RootName, '');
        Input.ReadFrom('{"a":' + Content + '}');
        Assert.IsTrue(Executor.Execute(Step, Input, Response, ErrorText), Content + ': ' + ErrorText);
        Output.ReadFrom(Response);
        Output.Get('r', Token);
        Assert.AreEqual(Expected, Token.AsValue().AsText(), Content);
    end;

    local procedure AssertWriteRefused(Step: Record "Playbook Step ori"; Content: Text; RootName: Text; Argument2: Text)
    begin
        AssertXmlRefused(Step, "Transform Operation ori"::"Write XML", '{"a":' + Content + '}', RootName, Argument2);
    end;

    // Step, target, row and source are named, and the content is not quoted.
    local procedure AssertXmlRefused(Step: Record "Playbook Step ori"; Operation: Enum "Transform Operation ori"; InputText: Text; Argument1: Text; Argument2: Text) ErrorText: Text
    var
        Input: JsonObject;
        Response: Text;
    begin
        SetSingleMapping(Step, Operation, Argument1, Argument2);
        Input.ReadFrom(InputText);
        Assert.IsFalse(Executor.Execute(Step, Input, Response, ErrorText), 'Must refuse ' + CopyStr(InputText, 1, 200));
        Assert.AreEqual('', Response, 'No partial output');
        Assert.IsTrue(ErrorText.Contains(' 10, ') and ErrorText.Contains(' r, ') and ErrorText.Contains(' 0, ') and ErrorText.Contains(' a: '), 'Step, target, row and source: ' + ErrorText);
        Assert.IsFalse(ErrorText.Contains('SECRETTEXT'), 'The content is not quoted: ' + ErrorText);
    end;

    local procedure SourceJson(XmlText: Text) Json: Text
    var
        Source: JsonObject;
    begin
        Source.Add('a', XmlText);
        Source.WriteTo(Json);
    end;

    local procedure AsTextToken(Value: Text): JsonToken
    var
        TextValue: JsonValue;
    begin
        TextValue.SetValue(Value);
        exit(TextValue.AsToken());
    end;

    local procedure TextAt(Token: JsonToken; Path: Text): Text
    var
        Value: JsonToken;
    begin
        Assert.IsTrue(Token.SelectToken(Path, Value), Path);
        exit(Value.AsValue().AsText());
    end;

    local procedure NestedXml(Levels: Integer): Text
    begin
        exit(RepeatText('<a>', Levels) + '1' + RepeatText('</a>', Levels));
    end;

    local procedure NestedJson(Levels: Integer): Text
    begin
        exit(RepeatText('{"a":', Levels) + '"1"' + RepeatText('}', Levels));
    end;

    // Content of the outer element: one level less than the document.
    local procedure NestedContent(Levels: Integer): Text
    begin
        exit(NestedJson(Levels - 1));
    end;

    local procedure ExactValues() Values: List of [Text]
    begin
        Values.Add('2026-12-22T10:00:00+05:00');
        Values.Add('2026-12-22T10:00:00');
        Values.Add('2026-12-22');
        Values.Add('10:00:00.000Z');
        Values.Add('0012');
        Values.Add('1.50');
        Values.Add('/Date(1700000000000)/');
        Values.Add(' 2026-12-22T10:00:00Z ');
    end;

    local procedure InvalidNames() Names: List of [Text]
    begin
        Names.Add('!DOCTYPE');
        Names.Add('?xml');
        Names.Add('#text');
        Names.Add('$type');
        Names.Add('@id');
        Names.Add('');
        Names.Add('a b');
        Names.Add('1a');
        Names.Add('a:b:c');
        Names.Add(':a');
        Names.Add('a<');
    end;

    // Names with namespaces, attributes, values, and the order among elements with the same name; never the raw text.
    local procedure CanonicalXml(XmlText: Text): Text
    var
        Document: XmlDocument;
        Root: XmlElement;
        Options: XmlReadOptions;
    begin
        Options.PreserveWhitespace := true;
        Assert.IsTrue(XmlDocument.ReadFrom(XmlText, Options, Document), 'Readable XML');
        Document.GetRoot(Root);
        exit(CanonicalElement(Root));
    end;

    local procedure CanonicalElement(Element: XmlElement) Canonical: Text
    var
        Attribute: XmlAttribute;
        Child: XmlNode;
        Groups: Dictionary of [Text, Text];
        Attributes: List of [Text];
        Name: Text;
    begin
        Canonical := '{' + Element.NamespaceUri() + '}' + Element.LocalName();
        foreach Attribute in Element.Attributes() do
            if not Attribute.IsNamespaceDeclaration() then
                Attributes.Add('{' + Attribute.NamespaceUri() + '}' + Attribute.LocalName() + '=' + Attribute.Value());
        foreach Name in Attributes do
            Canonical += '[' + Name + ']';
        foreach Child in Element.GetChildElements() do begin
            Name := '{' + Child.AsXmlElement().NamespaceUri() + '}' + Child.AsXmlElement().LocalName();
            if not Groups.ContainsKey(Name) then
                Groups.Add(Name, '');
            Groups.Set(Name, Groups.Get(Name) + CanonicalElement(Child.AsXmlElement()));
        end;
        if Groups.Count() = 0 then
            exit(Canonical + '"' + Element.InnerText() + '"');
        foreach Name in Groups.Keys() do
            Canonical += '(' + Groups.Get(Name) + ')';
    end;

    local procedure RepeatText(Part: Text; Times: Integer) Value: Text
    var
        Index: Integer;
    begin
        for Index := 1 to Times do
            Value += Part;
    end;

    local procedure LineBreak(): Text
    begin
        exit(Character(10));
    end;

    local procedure Character(Code: Integer) Value: Text[1]
    begin
        Value[1] := Code;
    end;

    // ---- #555 Transform XML ----

    [Test]
    procedure Scenario_555_AC3_XmlTextAndHtml()
    var
        Step: Record "Playbook Step ori";
        Result: Text;
    begin
        CreateTransform(Step);
        // XML to XML, with namespaces in both documents, sorting and Icelandic letters.
        Result := RunXslt(Step, '<p:Pöntun xmlns:p="urn:p"><p:Lína nr="2">Þóra</p:Lína><p:Lína nr="1">Ægir &amp; Ása</p:Lína></p:Pöntun>',
            '<xsl:stylesheet version="1.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:x="urn:p" exclude-result-prefixes="x"><xsl:output omit-xml-declaration="yes"/>' +
            '<xsl:template match="/"><Út xmlns="urn:out"><xsl:apply-templates select="x:Pöntun/x:Lína"><xsl:sort select="@nr"/></xsl:apply-templates></Út></xsl:template>' +
            '<xsl:template match="x:Lína"><Röð nr="{@nr}" xmlns="urn:out"><xsl:value-of select="."/></Röð></xsl:template></xsl:stylesheet>');
        Assert.AreEqual('<Út xmlns="urn:out"><Röð nr="1">Ægir &amp; Ása</Röð><Röð nr="2">Þóra</Röð></Út>', Result, 'XML');
        // Text, without a byte order mark. The help says that line breaks are CR LF.
        Result := RunXslt(Step, XsltOrder(), OrderStylesheet());
        Assert.AreEqual('A-1;2' + CrLf() + 'B-2;5' + CrLf(), Result, 'Text');
        Result := RunXslt(Step, '<a><b>1</b><b>2</b></a>', TextSheet('<xsl:template match="/"><xsl:for-each select="a/b"><xsl:value-of select="."/><xsl:text>&#10;</xsl:text></xsl:for-each></xsl:template>'));
        Assert.AreEqual('1' + CrLf() + '2' + CrLf(), Result, 'A line feed is written as CR LF');
        Result := RunXslt(Step, XsltOrder(), Sheet('<xsl:output method="html" indent="no"/><xsl:template match="/"><p><xsl:value-of select="Order/Customer"/><br/></p></xsl:template>'));
        Assert.AreEqual('<p>Jón &amp; Ása<br></p>', Result, 'HTML');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_555_AC3_WhiteSpaceIsKept()
    var
        Step: Record "Playbook Step ori";
    begin
        CreateTransform(Step);
        Assert.AreEqual('1 2', RunXslt(Step, '<a><b>1</b><b>2</b></a>', TextSheet('<xsl:template match="/"><xsl:value-of select="a/b[1]"/><xsl:text> </xsl:text><xsl:value-of select="a/b[2]"/></xsl:template>')), 'xsl:text with only a space');
        Assert.AreEqual('[ ]', RunXslt(Step, '<a> </a>', TextSheet('<xsl:template match="/">[<xsl:value-of select="a"/>]</xsl:template>')), 'An element with only a space');
        // The white space between the elements of an indented document is content too.
        Assert.AreEqual('3|1', RunXslt(Step, '<a>' + LineBreak() + '  <b>1</b>' + LineBreak() + '</a>', TextSheet('<xsl:template match="/"><xsl:value-of select="count(a/node())"/>|<xsl:value-of select="a/b"/></xsl:template>')), 'Indented source');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_644_AC1_StylesheetAndPathStopTheRun()
    var
        Step: Record "Playbook Step ori";
        PlaybookXslt: Codeunit "Playbook XSLT ori";
        Input: JsonObject;
        InputText: Text;
        Expected: Text;
        Response: Text;
        ErrorText: Text;
        LanguageId: Integer;
        PreviousLanguage: Integer;
    begin
        // [SCENARIO] #644 AC1: a row with a stylesheet and a path stops with the reason Verify gives, before anything else is read
        PreviousLanguage := GlobalLanguage();
        foreach LanguageId in SessionLanguages() do begin
            GlobalLanguage(LanguageId);
            CreateTransform(Step);
            SetSingleMapping(Step, "Transform Operation ori"::"Transform XML", '', '');
            Expected := 'Transform step 10, target r, row 0, source @_row.s: the row has a stylesheet, and Argument 1 points to another one. Remove one of them.';
            if LanguageId = 1039 then
                Expected := 'Umbreytingarskref 10, markslóð r, röð 0, uppruni @_row.s: línan hefur XSLT-skjal og viðfang 1 vísar á annað. Fjarlægðu annað þeirra.';
            Input.ReadFrom('{}');
            Input.Add('a', '<a/>');
            Input.Add('s', RootSheet('path'));
            Input.WriteTo(InputText);

            AddArgMapping(Step, 5000, 's', 's', "Transform Operation ori"::Copy, '', '');
            SetStylesheet(Step, RootSheet('row'), '@_row.s');
            Assert.AreEqual(Expected, AssertInputRefused(Step, InputText), 'Both are valid');
            Assert.IsTrue(Expected.EndsWith(PlaybookXslt.TwoStylesheetsReason()), 'The reason is the one Verify uses');
            Assert.AreEqual(Expected, AssertInputRefused(Step, '{"s":"x"}'), 'Without the XML');
            SetStylesheet(Step, 'not XML', '@_row.none');
            Assert.AreEqual(Expected.Replace('@_row.s', '@_row.none'), AssertInputRefused(Step, InputText), 'The path and the stylesheet on the row are not read');

            SetStylesheet(Step, '', '@_row.s');
            Assert.IsTrue(Executor.Execute(Step, Input, Response, ErrorText), ErrorText);
            Assert.IsTrue(Response.Contains('path'), 'The path alone is used: ' + Response);
            SetStylesheet(Step, RootSheet('row'), '');
            Assert.IsTrue(Executor.Execute(Step, Input, Response, ErrorText), ErrorText);
            Assert.IsTrue(Response.Contains('row'), 'The stylesheet on the row alone is used: ' + Response);

            // A stylesheet that was left behind when the operation changed does not matter.
            SetSingleMapping(Step, "Transform Operation ori"::"Replace Text", 'a', 'z');
            SetStylesheet(Step, RootSheet('row'), 'a');
            Assert.IsTrue(Executor.Execute(Step, Input, Response, ErrorText), ErrorText);
            Lib.Cleanup(Step."Playbook Code");
        end;
        GlobalLanguage(PreviousLanguage);
    end;

    [Test]
    procedure Scenario_644_AC2_WhiteSpaceAloneInTheStylesheet()
    var
        Step: Record "Playbook Step ori";
        Help: Codeunit "Help ori";
        Overview: Text;
        FirstTok: Label '<xsl:value-of select="a/b[1]"/>', Locked = true;
        LastTok: Label '<xsl:value-of select="a/b[2]"/>', Locked = true;
        XmlTok: Label '<a><b>1</b><b>2</b></a>', Locked = true;
    begin
        // [SCENARIO] #644 AC2: the results the help describes, compared without any clean-up of the text
        CreateTransform(Step);
        Assert.AreEqual('12', RunXslt(Step, XmlTok, TextSheet('<xsl:template match="/">' + FirstTok + ' ' + LastTok + '</xsl:template>')), 'A space alone is not written');
        Assert.AreEqual('1 2', RunXslt(Step, XmlTok, TextSheet('<xsl:template match="/">' + FirstTok + '<xsl:text> </xsl:text>' + LastTok + '</xsl:template>')), 'The same space in xsl:text');
        Assert.AreEqual('1 2', RunXslt(Step, XmlTok, TextSheet('<xsl:template match="/" xml:space="preserve">' + FirstTok + ' ' + LastTok + '</xsl:template>')), 'xml:space keeps it');
        Assert.AreEqual('1 - 2', RunXslt(Step, XmlTok, TextSheet('<xsl:template match="/">' + FirstTok + ' - ' + LastTok + '</xsl:template>')), 'White space next to other text');
        Lib.Cleanup(Step."Playbook Code");

        Overview := Help.GetOverview();
        Assert.IsTrue(Overview.Contains('white space in the XML is kept, also between the elements of indented XML'), 'What is kept');
        Assert.IsTrue(Overview.Contains('In the stylesheet, white space that stands alone between elements is not written: put it in xsl:text'), 'What is not kept');
        Assert.IsFalse(Overview.Contains('white space in both documents is kept'), 'The old text');
    end;

    [Test]
    procedure Scenario_644_AC3_PassedParametersCount()
    var
        PlaybookXslt: Codeunit "Playbook XSLT ori";
        XsltCheck: Codeunit "XSLT Check ori";
        Help: Codeunit "Help ori";
        Expected: Text;
        LanguageId: Integer;
        PreviousLanguage: Integer;
        EnglishTok: Label ' has more than %1 variables, parameters and passed parameters (xsl:with-param).', Locked = true;
        IcelandicTok: Label ' hefur fleiri en %1 breytur, færibreytur og sendar færibreytur (xsl:with-param).', Locked = true;
        HelpTok: Label '%1 variables, parameters and passed parameters (xsl:with-param) in one template', Locked = true;
    begin
        // [SCENARIO] #644 AC3: xsl:with-param counts, and the refusal and the help say so
        AssertSheetLimit(0, PassedParameters(XsltCheck.MaxVariables()));
        AssertSheetLimit(1, PassedParameters(XsltCheck.MaxVariables() + 1));
        PreviousLanguage := GlobalLanguage();
        foreach LanguageId in SessionLanguages() do begin
            GlobalLanguage(LanguageId);
            Clear(PlaybookXslt);
            Assert.IsFalse(PlaybookXslt.TryCheckStylesheet(Sheet(PassedParameters(XsltCheck.MaxVariables() + 1))), 'Over the limit');
            Expected := StrSubstNo(EnglishTok, XsltCheck.MaxVariables());
            if LanguageId = 1039 then
                Expected := StrSubstNo(IcelandicTok, XsltCheck.MaxVariables());
            Assert.IsTrue(GetLastErrorText().EndsWith(Expected), GetLastErrorText());
        end;
        GlobalLanguage(PreviousLanguage);
        Assert.IsTrue(Help.GetOverview().Contains(StrSubstNo(HelpTok, XsltCheck.MaxVariables())), 'The help names them too');
    end;

    local procedure PassedParameters(NumberOf: Integer): Text
    begin
        exit('<xsl:template match="LIMIT"><xsl:call-template name="c">' + NumberedText('<xsl:with-param name="p%1" select="1"/>', NumberOf) + '</xsl:call-template></xsl:template><xsl:template name="c"/>');
    end;

    [Test]
    procedure Scenario_555_AC2_CirclesAreRefusedFromEverySource()
    var
        Step: Record "Playbook Step ori";
        Stylesheet: Text;
        Count: Integer;
    begin
        // Every one of these would stop the service. They only ever reach the check.
        CreateTransform(Step);
        foreach Stylesheet in EndlessStylesheets() do begin
            Count += 1;
            AssertRefusedEverywhere(Step, Stylesheet, 'xsl:', Format(Count));
        end;
        Assert.AreEqual(23, Count, 'All shapes were tried');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_555_AC2_RefusalNamesTheTemplate()
    var
        Step: Record "Playbook Step ori";
        ErrorText: Text;
        OriginalLanguage: Integer;
    begin
        CreateTransform(Step);
        OriginalLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        ErrorText := XsltError(Step, '<a/>', Sheet('<xsl:template match="/"><xsl:call-template name="loop"/></xsl:template><xsl:template name="loop"><xsl:call-template name="loop"/></xsl:template>'));
        GlobalLanguage(1039);
        Assert.AreEqual('Transform step 10, target r, row 0, source a: the stylesheet may run without end: xsl:template name="loop" can start itself again without going down to a child element.', ErrorText, 'en-US');
        ErrorText := XsltError(Step, '<a/>', Sheet('<xsl:template match="a"><xsl:apply-templates select="."/></xsl:template>'));
        GlobalLanguage(OriginalLanguage);
        Assert.AreEqual('Umbreytingarskref 10, markslóð r, röð 0, uppruni a: XSLT-skjalið gæti keyrt endalaust: xsl:template match="a" getur ræst sjálft sig aftur án þess að fara niður í undireiningu.', ErrorText, 'is-IS');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_555_AC2_RecursionThatGoesDownRuns()
    var
        Step: Record "Playbook Step ori";
        Tree: Text;
    begin
        CreateTransform(Step);
        Tree := '<g n="1"><g n="2"><g n="3"/></g><g n="4"/></g>';
        Assert.AreEqual('(1(2(3))(4))', RunXslt(Step, Tree, TextSheet('<xsl:template match="g">(<xsl:value-of select="@n"/><xsl:apply-templates select="g"/>)</xsl:template>')), 'Nested groups');
        Assert.AreEqual(Tree.Replace('/>', ' />'), RunXslt(Step, Tree, IdentityStylesheet()), 'The identity template');
        // A circle through a named template, a mode and a for-each, with one step down.
        Assert.AreEqual('1234', RunXslt(Step, Tree, TextSheet('<xsl:template match="/"><xsl:apply-templates mode="m"/></xsl:template><xsl:template match="g" mode="m"><xsl:call-template name="t"/></xsl:template><xsl:template name="t"><xsl:value-of select="@n"/><xsl:for-each select="g"><xsl:call-template name="t"/></xsl:for-each></xsl:template>')), 'Down in for-each');
        // The deepest document that is allowed.
        Assert.AreEqual(NestedXml(60), RunXslt(Step, NestedXml(60), IdentityStylesheet()), '60 levels');
        // A selection upwards outside a circle is fine, and so is a global variable that nothing circles through.
        Assert.AreEqual('x1', RunXslt(Step, Tree, TextSheet('<xsl:variable name="v" select="''x''"/><xsl:template match="/"><xsl:apply-templates select="//g[@n=3]" mode="u"/></xsl:template><xsl:template match="g" mode="u"><xsl:value-of select="$v"/><xsl:value-of select="../../@n"/></xsl:template>')), 'Upwards without a circle');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_555_AC2_OnlyChildrenAndAttributesGoDown()
    var
        XsltCheck: Codeunit "XSLT Check ori";
        Selection: Text;
    begin
        foreach Selection in 'a~*~@x~@*|node()~text()~a/b/@c~p:a/p:*~a[.. = 1]/b~child::a~attribute::x~ a / b ~a[@x="]"]|b~comment()~Order.Line~a-b~processing-instruction()'.Split('~') do
            Assert.IsTrue(XsltCheck.IsDown(Selection), Selection);
        foreach Selection in '.~..~/~/a~//a~a//b~./a~a/.~a/..~$v~$v/a~key("k",1)~id("x")~current()~ancestor::a~self::a~descendant::a~following-sibling::a~parent::*~a|.~a|~(a)~a[1~a]~a or b~1~"a"~self::node()~a/self::a~a+b~'.Split('~') do
            Assert.IsFalse(XsltCheck.IsDown(Selection), Selection);
    end;

    [Test]
    procedure Scenario_555_AC4_RefusedConstructs()
    var
        Step: Record "Playbook Step ori";
    begin
        CreateTransform(Step);
        AssertXsltRefused(Step, Sheet('<xsl:include href="a.xslt"/>'), 'xsl:include');
        AssertXsltRefused(Step, Sheet('<xsl:import href="a.xslt"/>'), 'xsl:import');
        AssertXsltRefused(Step, Sheet('<xsl:strip-space elements="*"/>'), 'xsl:strip-space');
        AssertXsltRefused(Step, Sheet('<xsl:function name="f"/>'), 'xsl:function');
        AssertXsltRefused(Step, RootSheet('<xsl:apply-imports/>'), 'xsl:apply-imports');
        AssertXsltRefused(Step, RootSheet('<xsl:for-each-group select="a"/>'), 'xsl:for-each-group');
        AssertXsltRefused(Step, RootSheet('<xsl:value-of select="document(''x.xml'')"/>'), 'document');
        AssertXsltRefused(Step, RootSheet('<b x="{''}''}{1-document(''x.xml'')}"/>'), 'document');
        AssertXsltRefused(Step, RootSheet('<xsl:value-of select="m:node-set(a)" xmlns:m="urn:schemas-microsoft-com:xslt"/>'), 'm:node-set');
        AssertXsltRefused(Step, Sheet('<m:script xmlns:m="urn:schemas-microsoft-com:xslt" implements-prefix="u">x</m:script>'), 'm:script');
        AssertXsltRefused(Step, RootSheet('<b xsl:extension-element-prefixes="x" xmlns:x="urn:x"/>'), 'xsl:extension-element-prefixes');
        AssertXsltRefused(Step, RootSheet('<xsl:message terminate="yes"><xsl:value-of select="."/></xsl:message>'), 'xsl:message');
        AssertXsltRefused(Step, Sheet('<xsl:output encoding="utf-16"/>'), 'utf-16');
        AssertXsltRefused(Step, Sheet('<xsl:template match="a[$v]"/>'), 'match="a[$v]"');
        AssertXsltRefused(Step, Sheet('<xsl:key name="k" match="a" use="key(''k'',.)"/>'), 'key');
        AssertXsltRefused(Step, Sheet('').Replace('version="1.0"', 'version="2.0"'), '1.0');
        AssertXsltRefused(Step, Sheet('').Replace('version="1.0"', ''), '1.0');
        // The short form, where the document itself is the template.
        AssertXsltRefused(Step, '<html xsl:version="1.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"/>', 'xsl:stylesheet');
        AssertXsltRefused(Step, '<!DOCTYPE a><a/>', '(DTD');
        // A message that does not stop the run, a quoted name and the word in a text are fine.
        Assert.AreEqual('document(', RunXslt(Step, '<a/>', TextSheet('<xsl:template match="/"><xsl:message>x</xsl:message><xsl:value-of select="''document(''"/></xsl:template>')), 'Allowed');
        // What the check does not know is refused by .NET, with its reason.
        AssertXsltRefused(Step, RootSheet('<xsl:value-of select="matches(a,''b'')"/>'), 'matches');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_555_AC4_LimitsOfTheStylesheet()
    var
        Step: Record "Playbook Step ori";
    begin
        // Every value at the limit runs, and one more is refused.
        CreateTransform(Step);
        AssertLimit(Step, RootSheet('<xsl:value-of select="' + PadStr('', 250, '1') + '"/>'), RootSheet('<xsl:value-of select="' + PadStr('', 251, '1') + '"/>'), ' 250 ');
        AssertLimit(Step, RootSheet('<xsl:choose>' + RepeatText('<xsl:when test="a">1</xsl:when>', 100) + '</xsl:choose>'), RootSheet('<xsl:choose>' + RepeatText('<xsl:when test="a">1</xsl:when>', 101) + '</xsl:choose>'), ' 100 ');
        AssertLimit(Step, Sheet(RepeatText('<xsl:template match="x|y"/>', 100)), Sheet(RepeatText('<xsl:template match="x|y"/>', 100) + '<xsl:template match="z"/>'), 'match="z"');
        AssertLimit(Step, Sheet(NumberedText('<xsl:variable name="v%1"/>', 200)), Sheet(NumberedText('<xsl:variable name="v%1"/>', 201)), 'name="v201"');
        // xsl:stylesheet and xsl:template are two of the 50 levels.
        AssertLimit(Step, Sheet('<xsl:template match="/">' + NestedXml(48) + '</xsl:template>'), Sheet('<xsl:template match="/">' + NestedXml(49) + '</xsl:template>'), ' 50 ');
        AssertLimit(Step, Sheet('<xsl:template match="/">' + NumberedText('<xsl:variable name="v%1"/>', 50) + '</xsl:template>'), Sheet('<xsl:template match="/">' + NumberedText('<xsl:variable name="v%1"/>', 51) + '</xsl:template>'), ' 50 ');
        AssertLimit(Step, ChainStylesheet(9, 1), ChainStylesheet(10, 1), ' 9 ');
        // 1 + 9 + 81 + 729 + 6561 calls, and 1 + 10 + 100 + 1000 + 10000.
        AssertLimit(Step, ChainStylesheet(5, 9), ChainStylesheet(5, 10), ' 10000 ');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_555_AC4_LargeTemplatesNeedShallowXml()
    var
        Step: Record "Playbook Step ori";
        Stylesheet: Text;
    begin
        // The same template is on the stack once for each level, so its size and the depth of the XML count together.
        CreateTransform(Step);
        Stylesheet := TextSheet('<xsl:template match="a">' + RepeatText('<xsl:value-of select="@x"/>', 60) + '<xsl:apply-templates select="a"/></xsl:template>');
        RunXslt(Step, NestedXml(10), Stylesheet);
        Assert.IsTrue(XsltError(Step, NestedXml(60), Stylesheet).Contains(' 60 '), 'The number of levels is named');
        // A template for the outer element only is on the stack once.
        RunXslt(Step, NestedXml(60), Stylesheet.Replace('match="a"', 'match="/a"'));
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_555_AC4_SizeLimits()
    var
        Step: Record "Playbook Step ori";
        Copies: Text;
        Large: Text;
    begin
        CreateTransform(Step);
        // Stylesheet: 250,000 characters.
        Large := Sheet('');
        AssertLimit(Step, Large.Replace('</xsl', PadStr('', 250000 - StrLen(Large), ' ') + '</xsl'), Large.Replace('</xsl', PadStr('', 250001 - StrLen(Large), ' ') + '</xsl'), ' 250000 ');
        // XML: 1,000,000 characters, and 60 levels.
        Assert.AreEqual('999993', RunXslt(Step, '<a>' + PadStr('', 999993, 'x') + '</a>', TextSheet('<xsl:template match="/"><xsl:value-of select="string-length(a)"/></xsl:template>')), 'The largest XML');
        Assert.IsTrue(XsltError(Step, '<a>' + PadStr('', 999994, 'x') + '</a>', IdentityStylesheet()).Contains(' 1000000 '), 'XML over the limit');
        Assert.IsTrue(XsltError(Step, NestedXml(61), IdentityStylesheet()).Contains(' 60 '), 'Nested deeper than 60 levels');
        // Result: 10,000,000 characters.
        Copies := RepeatText('<xsl:value-of select="a"/>', 10);
        Large := RunXslt(Step, '<a>' + PadStr('', 999993, 'x') + '</a>', TextSheet('<xsl:template match="/">' + Copies + PadStr('', 70, 'y') + '</xsl:template>'));
        Assert.AreEqual(10000000, StrLen(Large), 'The largest result');
        Assert.IsTrue(XsltError(Step, '<a>' + PadStr('', 999993, 'x') + '</a>', TextSheet('<xsl:template match="/">' + Copies + PadStr('', 71, 'y') + '</xsl:template>')).Contains(' 10000000 '), 'Result over the limit');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_555_AC5_BytesMustBeUtf8()
    var
        Step: Record "Playbook Step ori";
        Base64Convert: Codeunit "Base64 Convert";
        Declared: Text;
        Declaration: Text;
    begin
        CreateTransform(Step);
        // Bytes: UTF-8 with and without a mark and a declaration.
        foreach Declaration in ',<?xml version="1.0"?>,<?xml version="1.0" encoding="utf-8" ?>'.Split(',') do begin
            Declared := Declaration + '<a>Þóra</a>';
            Assert.AreEqual('<a>Þóra</a>', RunXslt(Step, Base64Convert.ToBase64(Declared), IdentityStylesheet()), Declaration);
            Assert.AreEqual('<a>Þóra</a>', RunXslt(Step, Base64Convert.ToBase64(Character(65279) + Declared), IdentityStylesheet()), 'Mark and ' + Declaration);
        end;
        Declared := '<?xml version="1.0" encoding="iso-8859-1"?><a>Þóra</a>';
        Assert.IsTrue(XsltError(Step, Base64Convert.ToBase64(Declared), IdentityStylesheet()).Contains('iso-8859-1'), 'Another declared encoding');
        // Text is decoded already: the declared encoding no longer applies.
        Assert.AreEqual('<a>Þóra</a>', RunXslt(Step, Declared, IdentityStylesheet()), 'Text with a declaration');
        // <a/> in UTF-16 with a byte order mark, and <a> with one byte of Latin-1.
        GlobalLanguage(1033);
        Assert.IsTrue(XsltError(Step, '//48AGEALwA+AA==', IdentityStylesheet()).EndsWith('the content is not UTF-8 text.'), 'UTF-16');
        Assert.IsTrue(XsltError(Step, 'PGE+3jwvYT4=', IdentityStylesheet()).EndsWith('the content is not UTF-8 text.'), 'Not UTF-8');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_555_AC5_RefusedContent()
    var
        Step: Record "Playbook Step ori";
        Value: Text;
    begin
        CreateTransform(Step);
        SetSingleMapping(Step, "Transform Operation ori"::"Transform XML", '', '');
        StoreStylesheet(Step, IdentityStylesheet());
        foreach Value in 'null~{}~[]~""~"  "~5~true~"not xml"~"aGVsbG8="~"<a>"~"<a></b>"'.Split('~') do
            AssertInputRefused(Step, '{"a":' + Value + '}');
        // The same for the stylesheet, and for staged files that are unknown or empty.
        AddArgMapping(Step, 5000, 's', 's', "Transform Operation ori"::Copy, '', '');
        SetStylesheet(Step, '', '@_row.s');
        foreach Value in 'null~{}~""~"not xml"~"aGVsbG8="~"<a/>"'.Split('~') do
            AssertInputRefused(Step, '{"a":"<a/>","s":' + Value + '}');
        // Foundation answers the same for an unknown staging id and for one of another user; its own tests prove that with two users.
        AssertInputRefused(Step, '{"a":"<a/>","s":"' + Format(CreateGuid(), 0, 4) + '"}');
        AssertInputRefused(Step, '{"a":"<a/>","s":"' + StageText('') + '"}');
        // Nothing on the row, and filled-in arguments that are not used.
        SetSingleMapping(Step, "Transform Operation ori"::"Transform XML", '', '');
        AssertInputRefused(Step, '{"a":"<a/>"}');
        SetSingleMapping(Step, "Transform Operation ori"::"Transform XML", '', 'x');
        AssertInputRefused(Step, '{"a":"<a/>"}');
        SetSingleMapping(Step, "Transform Operation ori"::"Transform XML", 'literal', '');
        AssertInputRefused(Step, '{"a":"<a/>"}');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_555_AC4_ErrorsHoldNoXmlContent()
    var
        Step: Record "Playbook Step ori";
    begin
        // AssertInputRefused looks for SECRETTEXT in the error.
        CreateTransform(Step);
        SetSingleMapping(Step, "Transform Operation ori"::"Transform XML", '', '');
        StoreStylesheet(Step, Sheet('<xsl:template match="/"><xsl:element name="{a}"/></xsl:template>'));
        AssertInputRefused(Step, SourceJson('<a>1 SECRETTEXT</a>'));
        AssertInputRefused(Step, SourceJson('<SECRETTEXT></b>'));
        AssertInputRefused(Step, SourceJson('<a b=''SECRETTEXT" c="'' SECRETTEXT/>'));
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_555_AC5_LeadingWhitespaceFromEverySource()
    var
        Step: Record "Playbook Step ori";
        Base64Convert: Codeunit "Base64 Convert";
        BlobStaging: Codeunit "Blob Staging ori";
        TempBlob: Codeunit "Temp Blob";
        Input: JsonObject;
        Output: JsonObject;
        StagingIds: List of [Guid];
        StagingId: Guid;
        PrefixLength: Integer;
        SourceKind: Text;
        XmlText: Text;
        StylesheetText: Text;
        Response: Text;
        ErrorText: Text;
    begin
        CreateTransform(Step);
        for PrefixLength := 999 to 1000 do begin
            XmlText := RepeatText(' ', PrefixLength) + '<a>ok</a>';
            StylesheetText := RepeatText(' ', PrefixLength) + TextSheet('<xsl:template match="/"><xsl:value-of select="a"/></xsl:template>');
            Assert.AreEqual('ok', RunXslt(Step, XmlText, StylesheetText), 'Stylesheet on the row');
            foreach SourceKind in 'text,base64,staged'.Split(',') do begin
                SetSingleMapping(Step, "Transform Operation ori"::"Transform XML", '@_row.s', '');
                AddArgMapping(Step, 5000, 's', 's', "Transform Operation ori"::Copy, '', '');
                Clear(Input);
                case SourceKind of
                    'text':
                        begin
                            Input.Add('a', XmlText);
                            Input.Add('s', StylesheetText);
                        end;
                    'base64':
                        begin
                            Input.Add('a', Base64Convert.ToBase64(XmlText));
                            Input.Add('s', Base64Convert.ToBase64(StylesheetText));
                        end;
                    'staged':
                        begin
                            StagingId := StageText(XmlText);
                            StagingIds.Add(StagingId);
                            Input.Add('a', Format(StagingId, 0, 4));
                            StagingId := StageText(StylesheetText);
                            StagingIds.Add(StagingId);
                            Input.Add('s', Format(StagingId, 0, 4));
                        end;
                end;
                Assert.IsTrue(Executor.Execute(Step, Input, Response, ErrorText), SourceKind + ': ' + ErrorText);
                Output.ReadFrom(Response);
                Assert.AreEqual('ok', Output.GetText('r'), SourceKind + ' with ' + Format(PrefixLength) + ' leading spaces');
            end;
        end;
        foreach StagingId in StagingIds do
            BlobStaging.Take(StagingId, TempBlob);
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_555_AC4_RuntimeKeepsArgumentReason()
    var
        Step: Record "Playbook Step ori";
        Mapping: Record "Playbook Transform ori";
        PlaybookXslt: Codeunit "Playbook XSLT ori";
        ArgumentNo: Integer;
        ExpectedReason: Text;
        ErrorText: Text;
    begin
        CreateTransform(Step);
        for ArgumentNo := 1 to 3 do begin
            SetSingleMapping(Step, "Transform Operation ori"::"Transform XML", '', '');
            // A row with a path has no stylesheet of its own (#644).
            if ArgumentNo > 1 then
                StoreStylesheet(Step, TextSheet('<xsl:template match="/">ok</xsl:template>'));
            Mapping.Get(Step."Playbook Code", Step."Step No.", 10000);
            case ArgumentNo of
                1:
                    Mapping."Argument 1" := 'x';
                2:
                    Mapping."Argument 2" := 'x';
                3:
                    Mapping."Argument 3" := 'x';
            end;
            // All invalid: the first reason must survive later invalid arguments as well.
            Mapping."Argument 3" := 'x';
            Mapping.Modify(true);
            Assert.IsFalse(PlaybookXslt.IsArgumentValid(ArgumentNo, 'x', ExpectedReason), 'Invalid argument');
            Assert.IsTrue(ExpectedReason <> '', 'Localized refusal is nonempty');
            ErrorText := AssertInputRefused(Step, SourceJson('<a/>'));
            Assert.IsTrue(ErrorText.EndsWith(ExpectedReason), 'First invalid argument reason: ' + ErrorText);
            // Empty later arguments must not erase that reason either.
            if ArgumentNo < 3 then begin
                Mapping."Argument 3" := '';
                Mapping.Modify(true);
                ErrorText := AssertInputRefused(Step, SourceJson('<a/>'));
                Assert.IsTrue(ErrorText.EndsWith(ExpectedReason), 'Reason before empty Argument 3: ' + ErrorText);
            end;
        end;
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_555_AC5_TheSameResultFromEveryPlace()
    var
        Step: Record "Playbook Step ori";
        TableStep: Record "Playbook Step ori";
        StoreStep: Record "Playbook Step ori";
        Store: Record "Playbook Transform ori";
        Dispatch: Codeunit "Condition Response Msg ori";
        Verify: Codeunit "Playbook Verify ori";
        Workspace: Codeunit "Playbook Workspace ori";
        Base64Convert: Codeunit "Base64 Convert";
        BlobStaging: Codeunit "Blob Staging ori";
        TempBlob: Codeunit "Temp Blob";
        Answers: List of [Text];
        OutStr: OutStream;
        Initial: JsonObject;
        Token: JsonToken;
        Findings: JsonArray;
        FindingsText: Text;
        Memory: Text;
        PathText: Text;
        LineNo: Integer;
        StagingId: Guid;
    begin
        CreateTransform(Step);
        Step.Delete(true);
        // The blob field that Data.Records.Get reads: the Stylesheet field of a row in another playbook.
        CreateTransform(StoreStep);
        Store."Playbook Code" := StoreStep."Playbook Code";
        Store."Step No." := StoreStep."Step No.";
        Store."Line No." := 10000;
        Store.Stylesheet.CreateOutStream(OutStr, TextEncoding::UTF8);
        OutStr.WriteText(OrderStylesheet());
        Store.Insert(false);
        Memory := 'X555 ' + Format(CreateGuid(), 0, 4);

        // Storage.File.CopyToStaging and Storage.File.Get belong to Bifröst Attachments: a stand-in gives their answers.
        StagingId := StageText(OrderStylesheet());
        Answers.Add('{"status":"Success","stagingId":"' + Format(StagingId, 0, 4) + '","contentBase64":"' + Base64Convert.ToBase64(OrderStylesheet()) + '"}');
        Dispatch.Script('X555', Answers);

        Lib.AddStep(Step."Playbook Code", 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Test.Orchestrator.ConditionResponse", '{"step":"X555"}', 0, '', 0);
        Lib.AddStep(Step."Playbook Code", 20, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Records.Get",
            '{"tableName":"Playbook Transform ori","tableView":"WHERE(Playbook Code=CONST(' + StoreStep."Playbook Code" + '),Line No.=CONST(10000))","fieldNumbers":[' + Format(Store.FieldNo(Stylesheet), 0, 9) + ']}', 0, '', 0);
        Lib.AddStep(Step."Playbook Code", 30, "Playbook Step Type ori"::Action, "Message Type ori"::"Memory.Company.Set", '{"data":[{"description":"' + Memory + '","memory":"@_initial.memorySheet"}]}', 0, '', 0);
        Lib.AddStep(Step."Playbook Code", 40, "Playbook Step Type ori"::Action, "Message Type ori"::"Memory.Company.Get", '{"tableView":"WHERE(Description=CONST(' + Memory + '))"}', 0, '', 0);
        Lib.AddStep(Step."Playbook Code", 50, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Content.Convert", '{"contentBase64":"@20.result[0].fields.Stylesheet","output":"staged"}', 0, '', 0);
        Lib.SetResultLogPaths(Step."Playbook Code", 10, 'stagingId,contentBase64');
        Lib.SetResultLogPaths(Step."Playbook Code", 20, 'result');
        Lib.SetResultLogPaths(Step."Playbook Code", 40, 'result');
        Lib.SetResultLogPaths(Step."Playbook Code", 50, 'stagingId');
        TableStep."Playbook Code" := Step."Playbook Code";
        TableStep."Step No." := 60;
        TableStep."Step Kind" := TableStep."Step Kind"::Transform;
        TableStep.Insert(true);
        Lib.SetResultLogPaths(Step."Playbook Code", 60, 'r10000,r20000,r30000,r40000,r50000,r60000');
        Lib.SetNextSteps(Step."Playbook Code", 50, 60, 0);
        foreach PathText in '@10.stagingId,@10.contentBase64,@20.result[0].fields.Stylesheet,@40.result[0].memory,@50.stagingId'.Split(',') do begin
            LineNo += 10000;
            AddArgMapping(TableStep, LineNo, CopyStr('r' + Format(LineNo, 0, 9), 1, 250), '@_initial.xml', "Transform Operation ori"::"Transform XML", CopyStr(PathText, 1, 250), '');
        end;
        // The XML can come from staging as well.
        AddArgMapping(TableStep, 60000, 'r60000', '@_initial.stagedXml', "Transform Operation ori"::"Transform XML", '@10.stagingId', '');
        Initial.Add('xml', XsltOrder());
        // A request template takes no text with an @ of its own, so the text saved as memory selects attributes with the attribute axis.
        Initial.Add('memorySheet', OrderStylesheet().Replace('@', 'attribute::'));
        Initial.Add('stagedXml', Format(StageText(XsltOrder()), 0, 4));
        Verify.GetFindings(Step."Playbook Code", Findings);
        // A path as Argument 1 gives information only: the stylesheet itself is checked in the run.
        foreach Token in Findings do
            if Token.AsObject().GetInteger('stepNo') = 60 then begin
                Token.WriteTo(FindingsText);
                Assert.AreEqual('info', Token.AsObject().GetText('severity'), 'Verify accepts the paths: ' + FindingsText);
            end;
        RunWith(Step."Playbook Code", Initial);
        for LineNo := 1 to 6 do begin
            Assert.IsTrue(Workspace.GetToken('60.r' + Format(LineNo * 10000, 0, 9), Token), 'Result ' + Format(LineNo));
            Assert.AreEqual('A-1;2' + CrLf() + 'B-2;5' + CrLf(), Token.AsValue().AsText(), 'Result ' + Format(LineNo));
        end;
        Assert.IsTrue(BlobStaging.Read(StagingId, TempBlob), 'The staged file is still there');
        BlobStaging.Take(StagingId, TempBlob);
        Dispatch.ResetScript();
        RemoveMemory(Memory);
        Lib.Cleanup(StoreStep."Playbook Code");
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_555_AC5_RepeatingStepKeepsTheStagedFile()
    var
        Step: Record "Playbook Step ori";
        Repeated: Record "Playbook Step ori";
        BlobStaging: Codeunit "Blob Staging ori";
        TempBlob: Codeunit "Temp Blob";
        Workspace: Codeunit "Playbook Workspace ori";
        Initial: JsonObject;
        Orders: JsonArray;
        Order: JsonObject;
        Token: JsonToken;
        StagingId: Guid;
        Count: Integer;
    begin
        CreateTransform(Step);
        Step.SetRequestTemplate('{"orders":"@_initial.orders"}');
        Step."Next Step No. (Success)" := 20;
        Step.Modify(true);
        AddMapping(Step, 10000, 'orders', 'orders', "Transform Operation ori"::Copy);
        Repeated."Playbook Code" := Step."Playbook Code";
        Repeated."Step No." := 20;
        Repeated."Step Kind" := Repeated."Step Kind"::Transform;
        Repeated."Iterate Source Step No." := 10;
        Repeated."Iterate Array Path" := 'orders';
        Repeated."Stop On Item Error" := true;
        Repeated.Insert(true);
        AddArgMapping(Repeated, 10000, 'file', 'xml', "Transform Operation ori"::"Transform XML", '@_initial.sheet', '');
        StagingId := StageText(OrderStylesheet());
        for Count := 1 to 3 do begin
            Clear(Order);
            Order.Add('xml', '<Order><Line item="' + Format(Count) + '" qty="1"/></Order>');
            Orders.Add(Order);
        end;
        Initial.Add('orders', Orders);
        Initial.Add('sheet', Format(StagingId, 0, 4));
        RunWith(Step."Playbook Code", Initial);
        Assert.IsTrue(Workspace.GetToken('20.result', Token), 'The rows');
        Assert.AreEqual('1;1' + CrLf(), TextAt(Token, '$[0].file'), 'First');
        Assert.AreEqual('3;1' + CrLf(), TextAt(Token, '$[2].file'), 'Last');
        Assert.IsTrue(BlobStaging.Take(StagingId, TempBlob), 'The staged file is still there');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_555_AC3_RunsWithViewerPermissionSet()
    var
        Step: Record "Playbook Step ori";
        Playbook: Record "Playbook ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Input: JsonObject;
        Response: Text;
        ErrorText: Text;
        Success: Boolean;
    begin
        CreateTransform(Step);
        SetSingleMapping(Step, "Transform Operation ori"::"Transform XML", '', '');
        StoreStylesheet(Step, OrderStylesheet());
        Input.Add('a', XsltOrder());
        LowerPermissions.SetExactPermissionSet('BIFROST PlaybVw ori');
        Success := Executor.Execute(Step, Input, Response, ErrorText);
        Playbook.Code := 'T555DENIED';
        asserterror Playbook.Insert();
        Assert.ExpectedErrorCode('DB:ClientInsertDenied');
        LowerPermissions.SetOutsideO365Scope();
        Assert.IsTrue(Success, ErrorText);
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_555_AC5_PathFollowsItsStepAndStylesheetCountsAsChange()
    var
        Step: Record "Playbook Step ori";
        NextStep: Record "Playbook Step ori";
        Mapping: Record "Playbook Transform ori";
        WaitMgt: Codeunit "Playbook Wait Mgt ori";
        Before: Text;
    begin
        CreateTransform(Step);
        NextStep := Step;
        NextStep."Step No." := 20;
        NextStep.Insert(true);
        AddArgMapping(NextStep, 10000, 'r', '@10.x', "Transform Operation ori"::"Transform XML", '@10.s', '');
        Step.Rename(Step."Playbook Code", 15);
        Mapping.Get(NextStep."Playbook Code", 20, 10000);
        Assert.AreEqual('@15.s', Mapping."Argument 1", 'The path follows its step');
        // A run that waits is ended when the stylesheet changes; a row without one gives the same fingerprint as before the update.
        Before := WaitMgt.GetFingerprint(Step."Playbook Code");
        SetStylesheet(NextStep, 'x', '@15.s');
        Assert.AreNotEqual(Before, WaitMgt.GetFingerprint(Step."Playbook Code"), 'A new stylesheet');
        SetStylesheet(NextStep, '', '@15.s');
        Assert.AreEqual(Before, WaitMgt.GetFingerprint(Step."Playbook Code"), 'Removed again');
        Lib.Cleanup(Step."Playbook Code");
    end;

    [Test]
    procedure Scenario_555_AC4_LimitsInsideTheStylesheet()
    var
        XsltCheck: Codeunit "XSLT Check ori";
        Index: Integer;
        Chain: Text;
        Calls: Text;
        Extra: Integer;
    begin
        // [SCENARIO] #555 AC4: each limit passes with its largest value and refuses the next one
        for Extra := 0 to 1 do begin
            AssertSheetLimit(Extra, '<xsl:template match="LIMIT"><xsl:value-of select="''' + RepeatText('x', XsltCheck.MaxExpressionLength() - 2 + Extra) + '''"/></xsl:template>');
            AssertSheetLimit(Extra, '<xsl:template match="LIMIT"><b c="{''' + RepeatText('x', XsltCheck.MaxExpressionLength() - 4 + Extra) + '''}"/></xsl:template>');
            AssertSheetLimit(Extra, '<xsl:template match="LIMIT"><xsl:value-of select="a' + RepeatText('//a', XsltCheck.MaxDescendantSteps() + Extra) + '"/></xsl:template>');
            AssertSheetLimit(Extra, '<xsl:template match="LIMIT"><xsl:choose>' + RepeatText('<xsl:when test="a">b</xsl:when>', XsltCheck.MaxWhens() + Extra) + '</xsl:choose></xsl:template>');
            AssertSheetLimit(Extra, RepeatText('<xsl:template match="a"/>', XsltCheck.MaxTemplates() - 1 + Extra) + '<xsl:template match="LIMIT"/>');
            AssertSheetLimit(Extra, NumberedText('<xsl:variable name="v%1" select="1"/>', XsltCheck.MaxTemplates() - 1 + Extra) + '<xsl:variable name="LIMIT" select="1"/>');
            AssertSheetLimit(Extra, '<xsl:template match="LIMIT">' + RepeatText('<b>', XsltCheck.MaxNesting() - 2 + Extra) + RepeatText('</b>', XsltCheck.MaxNesting() - 2 + Extra) + '</xsl:template>');
            AssertSheetLimit(Extra, '<LIMIT xmlns="urn:data">' + RepeatText('<b>', XsltCheck.MaxNesting() - 2 + Extra) + RepeatText('</b>', XsltCheck.MaxNesting() - 2 + Extra) + '</LIMIT>');
            AssertSheetLimit(Extra, '<xsl:template match="LIMIT">' + NumberedText('<xsl:param name="p%1"/>', XsltCheck.MaxVariables() + Extra) + '</xsl:template>');

            Chain := '';
            for Index := 1 to XsltCheck.MaxChain() - 1 + Extra do
                Chain += StrSubstNo(ChainTemplateTok, Index, Index + 1);
            AssertSheetLimit(Extra, Chain + StrSubstNo(LastTemplateTok, XsltCheck.MaxChain() + Extra));

            // Ten calls in each of three templates give 1 + 10 + 100 + 1000 calls; the first one makes that 10,000 or more.
            Calls := '<xsl:template name="LIMIT">' + RepeatText('<xsl:call-template name="b"/>', 9 + Extra) + '</xsl:template>';
            Calls += '<xsl:template name="b">' + RepeatText('<xsl:call-template name="c"/>', 10) + '</xsl:template><xsl:template name="c">' + RepeatText('<xsl:call-template name="d"/>', 10) + '</xsl:template>';
            AssertSheetLimit(Extra, Calls + '<xsl:template name="d">' + RepeatText('<xsl:call-template name="e"/>', 9) + '</xsl:template><xsl:template name="e"/>');
        end;
        Assert.AreEqual(8, XsltCheck.MaxDescendantSteps(), 'Largest number of //');
        Assert.IsTrue(XsltCheck.MaxChain() < 50, 'The chain stays below the 50 that overflowed');
    end;

    [Test]
    procedure Scenario_555_AC4_LongestGraphsEndInARefusal()
    var
        XsltCheck: Codeunit "XSLT Check ori";
        Body: Text;
        Index: Integer;
        Largest: Integer;
    begin
        // [SCENARIO] #555: the check itself copes with the longest chains that the number of templates allows
        Largest := XsltCheck.MaxTemplates();
        for Index := 1 to Largest - 1 do
            Body += StrSubstNo(ChainTemplateTok, Index, Index + 1);
        AssertSheetLimit(1, Body + StrSubstNo(LastTemplateTok, Largest));
        Clear(Body);
        for Index := 1 to Largest - 1 do
            Body += StrSubstNo(DownTemplateTok, Index, Index + 1);
        AssertSheetLimit(1, Body + StrSubstNo(LastDownTemplateTok, Largest));
    end;

    local procedure EndlessStylesheets() Stylesheets: List of [Text]
    var
        Selection: Text;
    begin
        // A template that calls itself, two that call each other, and one through a longer chain.
        Stylesheets.Add(Sheet('<xsl:template name="t"><xsl:call-template name="t"/></xsl:template>'));
        Stylesheets.Add(Sheet('<xsl:template match="a"><xsl:call-template name="b"/></xsl:template><xsl:template name="b"><xsl:call-template name="c"/></xsl:template><xsl:template name="c"><xsl:call-template name="b"/></xsl:template>'));
        // apply-templates for the same node or upwards, also inside for-each.
        foreach Selection in '.~..~/~//a~$v~a/..~key("k",1)~ancestor::*'.Split('~') do begin
            Stylesheets.Add(Sheet('<xsl:variable name="v" select="/"/><xsl:template match="*"><xsl:apply-templates select=''' + Selection + '''/></xsl:template>'));
            if Selection in ['.', '..', '/'] then begin
                Stylesheets.Add(Sheet('<xsl:template match="*"><xsl:for-each select="' + Selection + '"><xsl:apply-templates/></xsl:for-each></xsl:template>'));
                Stylesheets.Add(Sheet('<xsl:template name="t"><xsl:for-each select="' + Selection + '"><xsl:call-template name="t"/></xsl:for-each></xsl:template>'));
            end;
        end;
        // Down in for-each and up again.
        Stylesheets.Add(Sheet('<xsl:template match="*"><xsl:for-each select="a"><xsl:apply-templates select=".."/></xsl:for-each></xsl:template>'));
        // Through a mode, a variable in a template, a global variable, a global parameter and attribute sets.
        Stylesheets.Add(Sheet('<xsl:template match="a" mode="m"><xsl:apply-templates select="b" mode="n"/></xsl:template><xsl:template match="b" mode="n"><xsl:apply-templates select=".." mode="m"/></xsl:template>'));
        Stylesheets.Add(Sheet('<xsl:template match="a"><xsl:variable name="v"><xsl:apply-templates select="."/></xsl:variable></xsl:template>'));
        Stylesheets.Add(Sheet('<xsl:variable name="g"><xsl:call-template name="t"/></xsl:variable><xsl:template name="t"><xsl:value-of select="concat(1, $g)"/></xsl:template>'));
        Stylesheets.Add(Sheet('<xsl:param name="g"><xsl:call-template name="t"/></xsl:param><xsl:template name="t"><b x="don''t {$g}"/></xsl:template>'));
        Stylesheets.Add(Sheet('<xsl:attribute-set name="s" use-attribute-sets="s"/>'));
        // Two edges that share one target: the second circle must not be lost.
        Stylesheets.Add(Sheet('<xsl:template match="a" name="t"><b/></xsl:template><xsl:template match="b"><xsl:for-each select="."><xsl:call-template name="t"/></xsl:for-each><xsl:apply-templates select="."/></xsl:template>'));
    end;

    local procedure AssertRefusedEverywhere(Step: Record "Playbook Step ori"; Stylesheet: Text; Expected: Text; Name: Text)
    var
        TransformVerify: Codeunit "Playbook Transform Verify ori";
        Base64Convert: Codeunit "Base64 Convert";
        Input: JsonObject;
        Findings: JsonArray;
        FindingsText: Text;
        InputText: Text;
        Reason: Text;
        Source: Text;
    begin
        Reason := XsltError(Step, '<a/>', Stylesheet);
        Assert.IsTrue(Reason.Contains(Expected), Name + ' on the row: ' + Reason);
        Reason := CopyStr(Reason, Reason.IndexOf(' a: ') + 4);
        Step.SetRequestTemplate('{"a":1,"s":1}');
        TransformVerify.CheckStep(Step, Findings);
        Findings.WriteTo(FindingsText);
        Assert.IsTrue(FindingsText.Contains('TransformStylesheetInvalid'), Name + ' in Verify: ' + FindingsText);
        SetSingleMapping(Step, "Transform Operation ori"::"Transform XML", '@_row.s', '');
        AddArgMapping(Step, 5000, 's', 's', "Transform Operation ori"::Copy, '', '');
        foreach Source in 'text,base64,staged'.Split(',') do begin
            Clear(Input);
            Input.Add('a', '<a/>');
            case Source of
                'text':
                    Input.Add('s', Stylesheet);
                'base64':
                    Input.Add('s', Base64Convert.ToBase64(Stylesheet));
                'staged':
                    Input.Add('s', Format(StageText(Stylesheet), 0, 4));
            end;
            Input.WriteTo(InputText);
            Assert.IsTrue(AssertInputRefused(Step, InputText).EndsWith(Reason), Name + ' from ' + Source);
        end;
    end;

    local procedure AssertXsltRefused(Step: Record "Playbook Step ori"; Stylesheet: Text; Expected: Text)
    var
        ErrorText: Text;
    begin
        ErrorText := XsltError(Step, '<a/>', Stylesheet);
        Assert.IsTrue(ErrorText.Contains(Expected), Expected + ' in: ' + ErrorText);
    end;

    local procedure AssertSheetLimit(Extra: Integer; Body: Text)
    var
        PlaybookXslt: Codeunit "Playbook XSLT ori";
        Accepted: Boolean;
    begin
        Accepted := PlaybookXslt.TryCheckStylesheet(Sheet(Body).Replace('LIMIT', 'L'));
        if Extra = 0 then begin
            Assert.IsTrue(Accepted, GetLastErrorText() + ' for ' + CopyStr(Body, 1, 300));
            exit;
        end;
        Assert.IsFalse(Accepted, 'Over the limit: ' + CopyStr(Body, 1, 300));
        Clear(PlaybookXslt);
        Assert.IsFalse(PlaybookXslt.TryCheckStylesheet(Sheet(Body)), 'Over the limit');
        Assert.IsTrue(GetLastErrorText().Contains('LIMIT'), 'The template or element is named: ' + GetLastErrorText());
    end;

    local procedure AssertLimit(Step: Record "Playbook Step ori"; AtLimit: Text; OverLimit: Text; Expected: Text)
    begin
        RunXslt(Step, '<a/>', AtLimit);
        AssertXsltRefused(Step, OverLimit, Expected);
    end;

    local procedure AssertInputRefused(Step: Record "Playbook Step ori"; InputText: Text) ErrorText: Text
    var
        Input: JsonObject;
        Response: Text;
    begin
        Input.ReadFrom(InputText);
        Assert.IsFalse(Executor.Execute(Step, Input, Response, ErrorText), 'Must refuse ' + CopyStr(InputText, 1, 200));
        Assert.AreEqual('', Response, 'No partial output');
        Assert.IsTrue(ErrorText.Contains(' 10, ') and ErrorText.Contains(' r, ') and ErrorText.Contains(' 0, '), 'Step, target and row: ' + ErrorText);
        Assert.IsFalse(ErrorText.Contains('SECRETTEXT'), 'The content is not quoted: ' + ErrorText);
    end;

    local procedure XsltError(Step: Record "Playbook Step ori"; XmlText: Text; Stylesheet: Text): Text
    begin
        SetSingleMapping(Step, "Transform Operation ori"::"Transform XML", '', '');
        StoreStylesheet(Step, Stylesheet);
        exit(AssertInputRefused(Step, SourceJson(XmlText)));
    end;

    local procedure RunXslt(Step: Record "Playbook Step ori"; XmlText: Text; Stylesheet: Text): Text
    var
        Input: JsonObject;
        Output: JsonObject;
        Token: JsonToken;
        Response: Text;
        ErrorText: Text;
    begin
        SetSingleMapping(Step, "Transform Operation ori"::"Transform XML", '', '');
        StoreStylesheet(Step, Stylesheet);
        Input.Add('a', XmlText);
        Assert.IsTrue(Executor.Execute(Step, Input, Response, ErrorText), ErrorText);
        Output.ReadFrom(Response);
        Output.Get('r', Token);
        exit(Token.AsValue().AsText());
    end;

    local procedure StoreStylesheet(Step: Record "Playbook Step ori"; Stylesheet: Text)
    begin
        SetStylesheet(Step, Stylesheet, '');
    end;

    local procedure SetStylesheet(Step: Record "Playbook Step ori"; Stylesheet: Text; Path: Text[250])
    var
        Mapping: Record "Playbook Transform ori";
    begin
        Mapping.Get(Step."Playbook Code", Step."Step No.", 10000);
        Mapping.SetStylesheet(Stylesheet);
        Mapping."Argument 1" := Path;
        Mapping.Modify(true);
    end;

    local procedure StageText(Content: Text): Guid
    var
        BlobStaging: Codeunit "Blob Staging ori";
        TempBlob: Codeunit "Temp Blob";
        InStr: InStream;
        OutStr: OutStream;
    begin
        TempBlob.CreateOutStream(OutStr, TextEncoding::UTF8);
        OutStr.WriteText(Content);
        TempBlob.CreateInStream(InStr);
        exit(BlobStaging.Create(InStr, 'x555.xslt', 'application/xml', 'X555'));
    end;

    local procedure RemoveMemory(Description: Text)
    var
        AllObj: Record AllObjWithCaption;
        FieldInfo: Record Field;
        RecRef: RecordRef;
        DescriptionField: FieldRef;
    begin
        AllObj.SetRange("Object Type", AllObj."Object Type"::Table);
        AllObj.SetRange("Object Name", 'Memory ori');
        AllObj.FindFirst();
        RecRef.Open(AllObj."Object ID");
        FieldInfo.SetRange(TableNo, AllObj."Object ID");
        FieldInfo.SetRange(FieldName, 'Description');
        FieldInfo.FindFirst();
        DescriptionField := RecRef.Field(FieldInfo."No.");
        DescriptionField.SetRange(Description);
        RecRef.DeleteAll(false);
    end;

    local procedure Sheet(Content: Text): Text
    begin
        exit('<xsl:stylesheet version="1.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">' + Content + '</xsl:stylesheet>');
    end;

    local procedure TextSheet(Content: Text): Text
    begin
        exit(Sheet('<xsl:output method="text"/>' + Content));
    end;

    local procedure RootSheet(Content: Text): Text
    begin
        exit(Sheet('<xsl:template match="/">' + Content + '</xsl:template>'));
    end;

    local procedure IdentityStylesheet(): Text
    begin
        exit(Sheet('<xsl:output omit-xml-declaration="yes"/><xsl:template match="@*|node()"><xsl:copy><xsl:apply-templates select="@*|node()"/></xsl:copy></xsl:template>'));
    end;

    // The example of the story and of the help.
    local procedure OrderStylesheet(): Text
    begin
        exit(TextSheet('<xsl:template match="/Order"><xsl:for-each select="Line"><xsl:value-of select="concat(@item,'';'',@qty,''&#13;&#10;'')"/></xsl:for-each></xsl:template>'));
    end;

    local procedure XsltOrder(): Text
    begin
        exit('<Order><Customer>Jón &amp; Ása</Customer><Line item="A-1" qty="2"/><Line item="B-2" qty="5"/></Order>');
    end;

    // Named templates that each call the next one a number of times.
    local procedure ChainStylesheet(Length: Integer; Calls: Integer) Stylesheet: Text
    var
        Index: Integer;
    begin
        for Index := 1 to Length do begin
            if Index = 1 then
                Stylesheet += '<xsl:template match="/">'
            else
                Stylesheet += '<xsl:template name="t' + Format(Index) + '">';
            if Index < Length then
                Stylesheet += RepeatText('<xsl:call-template name="t' + Format(Index + 1) + '"/>', Calls);
            Stylesheet += '</xsl:template>';
        end;
        exit(Sheet(Stylesheet));
    end;

    local procedure NumberedText(Part: Text; Times: Integer) Value: Text
    var
        Index: Integer;
    begin
        for Index := 1 to Times do
            Value += StrSubstNo(Part, Index);
    end;

    local procedure CrLf(): Text
    begin
        exit(Character(13) + Character(10));
    end;
}
