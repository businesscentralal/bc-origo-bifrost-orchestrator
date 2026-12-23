namespace Origo.Bifrost.Orchestrator.Test;

using Microsoft.Foundation.AuditCodes;
using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.Globalization;
using System.TestLibraries.Utilities;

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
            Assert.ExpectedError('ekki gilt JSON')
        else
            Assert.ExpectedError('not valid JSON');
        TextValue.SetValue('42');
        Source := TextValue.AsToken();
        asserterror Result := Executor.ApplyOperation("Transform Operation ori"::"Parse JSON", Source, '', '');
        if GlobalLanguage() = 1039 then
            Assert.ExpectedError('JSON hlut eða fylki')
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
        for Operation := 5 to 16 do
            AddArgMapping(Step, Operation * 1000, CopyStr('t' + Format(Operation), 1, 250), 'a', Enum::"Transform Operation ori".FromInteger(Operation), 'b', '=');
        Envelope := Export.ExportPlaybook(PlaybookCode);
        Lib.Cleanup(PlaybookCode);
        Import.ImportPlaybookFromUI(Envelope);
        for Operation := 5 to 16 do begin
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
        for Operation := 5 to 16 do begin
            asserterror OperationField.Validate(Enum::"Transform Operation ori".FromInteger(Operation));
            Assert.ExpectedErrorCode('Dialog');
        end;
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
}
