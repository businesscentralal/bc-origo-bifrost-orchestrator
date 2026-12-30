namespace Origo.Bifrost.Orchestrator;

/// <summary>Checks Transform mappings without running a message or reading business records.</summary>
codeunit 10035628 "Playbook Transform Verify ori"
{
    Access = Internal;
    Permissions = tabledata "Playbook Transform ori" = R;

    /// <summary>Reports invalid kind configuration, missing paths and conflicting targets.</summary>
    /// <param name="Step">The Transform step.</param>
    /// <param name="Findings">Receives ordinary Verify findings.</param>
    internal procedure CheckStep(Step: Record "Playbook Step ori"; var Findings: JsonArray)
    var
        Mapping: Record "Playbook Transform ori";
        Verify: Codeunit "Playbook Verify ori";
        Targets: List of [Text];
        Producers: List of [Enum "Transform Operation ori"];
    begin
        if Step."Message Type".AsInteger() <> 0 then
            Verify.AddFinding(Findings, Verify.ErrorSeverity(), Step."Step No.", 'TransformMessageType', MessageTypeErr,
                StrSubstNo(ClearMessageTypeTxt, Step."Step No."), Step.Disabled);
        if Step.Paged then
            AddError(Step, Findings, 'TransformPaged', PagedErr);
        Mapping.SetRange("Playbook Code", Step."Playbook Code");
        Mapping.SetRange("Step No.", Step."Step No.");
        Mapping.SetLoadFields("Target Path", "Source Path", Operation, "Argument 1", "Argument 2", "Argument 3");
        Mapping.ReadIsolation := IsolationLevel::ReadCommitted;
        if not Mapping.FindSet() then begin
            AddError(Step, Findings, 'TransformWithoutMapping', NoMappingsErr);
            exit;
        end;
        repeat
            CheckMapping(Step, Mapping, Targets, Producers, Findings);
        until Mapping.Next() = 0;
    end;

    /// <summary>Adds one sample per valid Format Number and Format Date line, from fixed test values, in Line No. order.</summary>
    /// <param name="Step">The Transform step.</param>
    /// <param name="Samples">Receives the samples.</param>
    internal procedure AddFormatSamples(Step: Record "Playbook Step ori"; var Samples: JsonArray)
    var
        Mapping: Record "Playbook Transform ori";
        TransformFormat: Codeunit "Transform Format ori";
        Targets: List of [Text];
        Producers: List of [Enum "Transform Operation ori"];
        LineFindings: JsonArray;
        Sample: JsonObject;
        Culture: Text;
        Result: Text;
        Reason: Text;
        ByReference: Boolean;
    begin
        Mapping.SetRange("Playbook Code", Step."Playbook Code");
        Mapping.SetRange("Step No.", Step."Step No.");
        Mapping.SetLoadFields("Target Path", "Source Path", Operation, "Argument 1", "Argument 2", "Argument 3");
        Mapping.ReadIsolation := IsolationLevel::ReadCommitted;
        if not Mapping.FindSet() then
            exit;
        repeat
            Clear(LineFindings);
            CheckMapping(Step, Mapping, Targets, Producers, LineFindings);
            if TransformFormat.IsFormatOperation(Mapping.Operation) and (LineFindings.Count() = 0) then begin
                Clear(Culture);
                ByReference := Mapping."Argument 2".StartsWith('@');
                if (Mapping."Argument 2" <> '') and not ByReference then
                    TransformFormat.FindCulture(Mapping."Argument 2", Culture, Reason);
                if TransformFormat.Sample(Mapping.Operation, Mapping."Argument 1", Culture, Result, Reason) then begin
                    Clear(Sample);
                    Sample.Add('stepNo', Step."Step No.");
                    Sample.Add('lineNo', Mapping."Line No.");
                    Sample.Add('targetPath', Mapping."Target Path");
                    Sample.Add('operation', Mapping.Operation.Names().Get(Mapping.Operation.Ordinals().IndexOf(Mapping.Operation.AsInteger())));
                    Sample.Add('format', Mapping."Argument 1");
                    Sample.Add('locale', Mapping."Argument 2");
                    Sample.Add('sample', Result);
                    Sample.Add('neutralLocale', ByReference);
                    Samples.Add(Sample);
                end;
            end;
        until Mapping.Next() = 0;
    end;

    local procedure CheckMapping(Step: Record "Playbook Step ori"; Mapping: Record "Playbook Transform ori"; var Targets: List of [Text]; var Producers: List of [Enum "Transform Operation ori"]; var Findings: JsonArray)
    var
        Executor: Codeunit "Playbook Transform Exec ori";
        TransformText: Codeunit "Transform Text ori";
        Target: Text;
    begin
        if not Executor.IsTargetPathValid(Mapping."Target Path") then
            AddError(Step, Findings, 'TransformTargetInvalid', StrSubstNo(TargetErr, Mapping."Target Path"));
        foreach Target in Targets do
            if (Target = Mapping."Target Path") or Target.StartsWith(Mapping."Target Path" + '.') or Mapping."Target Path".StartsWith(Target + '.') then
                AddError(Step, Findings, 'TransformTargetOverlap', StrSubstNo(TargetErr, Mapping."Target Path"));
        CheckCollectReferences(Step, Mapping, Findings);
        CheckOperands(Step, Mapping, Targets, Producers, Findings);
        Targets.Add(Mapping."Target Path");
        Producers.Add(Mapping.Operation);
        if (Mapping.Operation = Mapping.Operation::"Replace Text") and (Mapping."Argument 1" = '') then
            AddError(Step, Findings, 'TransformSearchEmpty', SearchErr);
        if not (Mapping.Operation in [Mapping.Operation::Copy, Mapping.Operation::Constant, Mapping.Operation::Negate, Mapping.Operation::"Replace Text", Mapping.Operation::"Parse JSON", Mapping.Operation::"Transform XML"]) and not (Executor.IsCalculation(Mapping.Operation) or Executor.IsXmlOperation(Mapping.Operation) or TransformText.IsTextOperation(Mapping.Operation)) then
            AddError(Step, Findings, 'TransformOperationUnknown', OperationErr);
    end;

    // @collect:N gives a list, so it is valid only where a list is read and only when step N iterates. A missing or
    // later step is left to the reference checks that request templates use.
    local procedure CheckCollectReferences(Step: Record "Playbook Step ori"; Mapping: Record "Playbook Transform ori"; var Findings: JsonArray)
    var
        Executor: Codeunit "Playbook Transform Exec ori";
        Operation: Enum "Transform Operation ori";
    begin
        Operation := Mapping.Operation;
        if Operation <> Operation::Constant then
            CheckCollectReference(Step, Mapping, Mapping."Source Path",
                Operation in [Operation::Copy, Operation::Count, Operation::Sum, Operation::"Filter Text", Operation::"Join Lists", Operation::Default], Findings);
        if Executor.IsReferenceArgument(Operation, 1, Mapping."Argument 1") then
            CheckCollectReference(Step, Mapping, Mapping."Argument 1",
                Operation in [Operation::"Join Lists", Operation::Lookup, Operation::Default], Findings);
        if Executor.IsReferenceArgument(Operation, 2, Mapping."Argument 2") then
            CheckCollectReference(Step, Mapping, Mapping."Argument 2", Operation = Operation::"Join Lists", Findings);
    end;

    local procedure CheckCollectReference(Step: Record "Playbook Step ori"; Mapping: Record "Playbook Transform ori"; Path: Text; TakesList: Boolean; var Findings: JsonArray)
    var
        SourceStep: Record "Playbook Step ori";
        NumberText: Text;
        StepNo: Integer;
    begin
        if not Path.StartsWith('@collect:') then
            exit;
        NumberText := CopyStr(Path, StrLen('@collect:') + 1);
        if TakesList and (NumberText <> '') and (DelChr(NumberText, '=', '0123456789') = '') then
            if Evaluate(StepNo, NumberText) then begin
                SourceStep.SetLoadFields("Iterate Array Path");
                if not SourceStep.Get(Step."Playbook Code", StepNo) or (StepNo >= Step."Step No.") then
                    exit;
                if SourceStep.IsForEach() then
                    exit;
            end;
        AddError(Step, Findings, 'TransformSourceUnknown', StrSubstNo(CollectErr, Mapping."Target Path", Path));
    end;

    local procedure CheckOperands(Step: Record "Playbook Step ori"; Mapping: Record "Playbook Transform ori"; Targets: List of [Text]; Producers: List of [Enum "Transform Operation ori"]; var Findings: JsonArray)
    var
        Executor: Codeunit "Playbook Transform Exec ori";
        PlaybookXml: Codeunit "Playbook XML ori";
        TransformText: Codeunit "Transform Text ori";
        Number: Decimal;
    begin
        if (Executor.IsCalculation(Mapping.Operation) or Executor.IsXmlOperation(Mapping.Operation) or TransformText.IsTextOperation(Mapping.Operation) or (Mapping.Operation = Mapping.Operation::"Transform XML")) and (Mapping."Source Path" <> '') then
            if not Executor.IsReferenceSyntaxValid(Mapping."Source Path") then begin
                AddError(Step, Findings, 'TransformSourceUnknown', StrSubstNo(SourcePathErr, Mapping."Source Path"));
                exit;
            end;
        case Mapping.Operation of
            Mapping.Operation::Constant:
                exit;
            Mapping.Operation::Default:
                begin
                    // A genuinely missing source is what Default is for: only the form and the references are judged.
                    if Mapping."Source Path" = '' then
                        AddError(Step, Findings, 'TransformSourceUnknown', SourceErr)
                    else
                        if Mapping."Source Path".StartsWith('@') then
                            CheckPath(Step, Mapping."Source Path", Targets, Producers, Findings);
                    if CopyStr(Mapping."Argument 1", 1, 1) = '@' then
                        CheckCalculationPath(Step, Mapping."Argument 1", Targets, Producers, Findings);
                end;
            Mapping.Operation::Add, Mapping.Operation::Subtract, Mapping.Operation::Multiply:
                begin
                    CheckPath(Step, Mapping."Source Path", Targets, Producers, Findings);
                    if Mapping."Argument 1" = '' then
                        AddError(Step, Findings, 'TransformArgumentMissing', StrSubstNo(SecondValueErr, Mapping."Target Path"))
                    else
                        if not Executor.IsNumberLiteral(Mapping."Argument 1") then
                            CheckCalculationPath(Step, Mapping."Argument 1", Targets, Producers, Findings)
                        else
                            if not Executor.TryParseNumber(Mapping."Argument 1", Number) then
                                AddError(Step, Findings, 'TransformArgumentInvalid', StrSubstNo(NumberErr, Mapping."Target Path"));
                end;
            Mapping.Operation::Divide, Mapping.Operation::Min, Mapping.Operation::Max:
                begin
                    CheckPath(Step, Mapping."Source Path", Targets, Producers, Findings);
                    CheckNumberArguments(Step, Mapping, Targets, Producers, Findings);
                end;
            Mapping.Operation::"Calculate Date":
                begin
                    CheckPath(Step, Mapping."Source Path", Targets, Producers, Findings);
                    CheckDateFormula(Step, Mapping, Targets, Producers, Findings);
                end;
            Mapping.Operation::"Days Between":
                begin
                    CheckPath(Step, Mapping."Source Path", Targets, Producers, Findings);
                    CheckSecondDate(Step, Mapping, Targets, Producers, Findings);
                end;
            Mapping.Operation::Substring, Mapping.Operation::"Regex Replace", Mapping.Operation::"Regex Extract", Mapping.Operation::"Regex Is Match", Mapping.Operation::"Regex Extract All":
                begin
                    CheckPath(Step, Mapping."Source Path", Targets, Producers, Findings);
                    CheckTextArguments(Step, Mapping, Findings);
                end;
            Mapping.Operation::Round:
                begin
                    CheckPath(Step, Mapping."Source Path", Targets, Producers, Findings);
                    if not Executor.TryParseNumber(Mapping."Argument 1", Number) then
                        AddError(Step, Findings, 'TransformPrecisionInvalid', StrSubstNo(PrecisionErr, Mapping."Target Path"))
                    else
                        if Number <= 0 then
                            AddError(Step, Findings, 'TransformPrecisionInvalid', StrSubstNo(PrecisionErr, Mapping."Target Path"));
                    if not (Mapping."Argument 2" in ['', '=', '>', '<']) then
                        AddError(Step, Findings, 'TransformDirectionInvalid', StrSubstNo(DirectionErr, Mapping."Target Path"));
                end;
            Mapping.Operation::Sum:
                begin
                    CheckList(Step, Mapping."Source Path", Targets, Producers, Findings);
                    if Mapping."Argument 1" = '' then
                        AddError(Step, Findings, 'TransformArgumentMissing', StrSubstNo(PropertyErr, Mapping."Target Path"));
                end;
            Mapping.Operation::Count:
                CheckList(Step, Mapping."Source Path", Targets, Producers, Findings);
            Mapping.Operation::"Join Lists":
                begin
                    CheckList(Step, Mapping."Source Path", Targets, Producers, Findings);
                    CheckList(Step, Mapping."Argument 1", Targets, Producers, Findings);
                    if Mapping."Argument 2" <> '' then
                        CheckList(Step, Mapping."Argument 2", Targets, Producers, Findings);
                end;
            Mapping.Operation::"Parse XML":
                begin
                    CheckPath(Step, Mapping."Source Path", Targets, Producers, Findings);
                    if not PlaybookXml.AreListPathsValid(Mapping."Argument 1") then
                        AddError(Step, Findings, 'TransformListPathInvalid', StrSubstNo(XmlListPathErr, Mapping."Target Path"));
                    if not PlaybookXml.IsPrefixOptionValid(Mapping."Argument 2") then
                        AddError(Step, Findings, 'TransformArgumentInvalid', StrSubstNo(XmlOptionErr, Mapping."Target Path"));
                end;
            Mapping.Operation::"Write XML":
                begin
                    CheckPath(Step, Mapping."Source Path", Targets, Producers, Findings);
                    if Mapping."Argument 1" = '' then
                        AddError(Step, Findings, 'TransformArgumentMissing', StrSubstNo(XmlRootErr, Mapping."Target Path"))
                    else
                        if not PlaybookXml.IsElementNameValid(Mapping."Argument 1") then
                            AddError(Step, Findings, 'TransformArgumentInvalid', StrSubstNo(XmlRootErr, Mapping."Target Path"));
                    if Mapping."Argument 2" <> '' then
                        AddError(Step, Findings, 'TransformArgumentInvalid', StrSubstNo(XmlReservedErr, Mapping."Target Path"));
                end;
            Mapping.Operation::"Transform XML":
                begin
                    CheckPath(Step, Mapping."Source Path", Targets, Producers, Findings);
                    CheckStepReference(Step, Mapping."Source Path", Findings);
                    CheckStylesheet(Step, Mapping, Targets, Producers, Findings);
                end;
            Mapping.Operation::Lookup:
                begin
                    // A Default that reads this target makes an absent value legitimate: then only references are judged.
                    if (Mapping."Source Path" = '') or Mapping."Source Path".StartsWith('@') or not Executor.HasFallback(Mapping) then
                        CheckPath(Step, Mapping."Source Path", Targets, Producers, Findings);
                    CheckList(Step, Mapping."Argument 1", Targets, Producers, Findings);
                    CheckProperty(Step, Mapping, Mapping."Argument 2", MatchPropertyErr, Findings);
                    CheckProperty(Step, Mapping, Mapping."Argument 3", ReturnPropertyErr, Findings);
                end;
            Mapping.Operation::"Filter Text":
                begin
                    CheckList(Step, Mapping."Source Path", Targets, Producers, Findings);
                    CheckProperty(Step, Mapping, Mapping."Argument 1", FilterPropertyErr, Findings);
                end;
            Mapping.Operation::"Format Number", Mapping.Operation::"Format Date":
                begin
                    CheckPath(Step, Mapping."Source Path", Targets, Producers, Findings);
                    CheckFormat(Step, Mapping, Targets, Producers, Findings);
                end;
            else
                CheckPath(Step, Mapping."Source Path", Targets, Producers, Findings);
        end;
    end;

    local procedure CheckNumberArguments(Step: Record "Playbook Step ori"; Mapping: Record "Playbook Transform ori"; Targets: List of [Text]; Producers: List of [Enum "Transform Operation ori"]; var Findings: JsonArray)
    var
        Executor: Codeunit "Playbook Transform Exec ori";
        Reason: Text;
    begin
        if Mapping."Argument 1" = '' then
            AddError(Step, Findings, 'TransformArgumentMissing', StrSubstNo(SecondValueErr, Mapping."Target Path"))
        else
            if not Executor.IsNumberLiteral(Mapping."Argument 1") then
                CheckCalculationPath(Step, Mapping."Argument 1", Targets, Producers, Findings)
            else
                if not Executor.IsNumberArgumentValid(Mapping.Operation, 1, Mapping."Argument 1", Reason) then
                    AddError(Step, Findings, 'TransformArgumentInvalid', StrSubstNo(FormatLineErr, Mapping."Target Path", Reason));
        if not Executor.IsNumberArgumentValid(Mapping.Operation, 2, Mapping."Argument 2", Reason) then
            AddError(Step, Findings, 'TransformPrecisionInvalid', StrSubstNo(FormatLineErr, Mapping."Target Path", Reason));
        if not Executor.IsNumberArgumentValid(Mapping.Operation, 3, Mapping."Argument 3", Reason) then
            AddError(Step, Findings, 'TransformDirectionInvalid', StrSubstNo(FormatLineErr, Mapping."Target Path", Reason));
    end;

    // A stylesheet behind a path is known only in the run: Verify checks the path. One on the row gets every check that the run makes.
    local procedure CheckStylesheet(Step: Record "Playbook Step ori"; Mapping: Record "Playbook Transform ori"; Targets: List of [Text]; Producers: List of [Enum "Transform Operation ori"]; var Findings: JsonArray)
    var
        PlaybookXslt: Codeunit "Playbook XSLT ori";
        Verify: Codeunit "Playbook Verify ori";
        StylesheetText: Text;
        Reason: Text;
    begin
        if not PlaybookXslt.IsArgumentValid(2, Mapping."Argument 2", Reason) then
            AddError(Step, Findings, 'TransformArgumentInvalid', StrSubstNo(FormatLineErr, Mapping."Target Path", Reason));
        if not PlaybookXslt.IsArgumentValid(3, Mapping."Argument 3", Reason) then
            AddError(Step, Findings, 'TransformArgumentInvalid', StrSubstNo(FormatLineErr, Mapping."Target Path", Reason));
        Mapping.CalcFields(Stylesheet);
        if Mapping."Argument 1" <> '' then begin
            if Mapping.Stylesheet.HasValue() then
                AddError(Step, Findings, 'TransformStylesheetInvalid', StrSubstNo(FormatLineErr, Mapping."Target Path", PlaybookXslt.TwoStylesheetsReason()));
            if PlaybookXslt.IsArgumentValid(1, Mapping."Argument 1", Reason) then begin
                CheckCalculationPath(Step, Mapping."Argument 1", Targets, Producers, Findings);
                CheckStepReference(Step, Mapping."Argument 1", Findings);
                Verify.AddFinding(Findings, Verify.InfoSeverity(), Step."Step No.", 'TransformStylesheetNotChecked', StrSubstNo(FormatLineErr, Mapping."Target Path", PathOnlyTxt), PathOnlyNextTxt, Step.Disabled);
            end else
                AddError(Step, Findings, 'TransformArgumentInvalid', StrSubstNo(FormatLineErr, Mapping."Target Path", Reason));
            exit;
        end;
        if not Mapping.Stylesheet.HasValue() then begin
            AddError(Step, Findings, 'TransformStylesheetMissing', StrSubstNo(FormatLineErr, Mapping."Target Path", PlaybookXslt.NoStylesheetReason()));
            exit;
        end;
        if PlaybookXslt.TryReadRow(Mapping, StylesheetText) then
            if PlaybookXslt.TryCheckStylesheet(StylesheetText) then
                exit;
        AddError(Step, Findings, 'TransformStylesheetInvalid', StrSubstNo(FormatLineErr, Mapping."Target Path", GetLastErrorText()));
    end;

    // An earlier step must exist and store the value: a step stores only what its Result Log Paths name.
    local procedure CheckStepReference(Step: Record "Playbook Step ori"; Path: Text; var Findings: JsonArray)
    var
        TemplateChecks: Codeunit "Playbook Verify Template ori";
    begin
        if Path.StartsWith('@') and not Path.StartsWith('@_') then
            TemplateChecks.CheckReference(Step, Path, Findings);
    end;

    // Every argument is a constant, so Verify finds what the run would refuse.
    local procedure CheckTextArguments(Step: Record "Playbook Step ori"; Mapping: Record "Playbook Transform ori"; var Findings: JsonArray)
    var
        TransformText: Codeunit "Transform Text ori";
        Reason: Text;
        FindingCode: Text;
    begin
        FindingCode := 'TransformArgumentInvalid';
        if TransformText.IsPatternOperation(Mapping.Operation) then
            FindingCode := 'TransformPatternInvalid';
        if Mapping."Argument 1" = '' then
            AddError(Step, Findings, 'TransformArgumentMissing', StrSubstNo(FormatLineErr, Mapping."Target Path", TransformText.MissingArgumentReason(Mapping.Operation)))
        else
            if not TransformText.IsFirstArgumentValid(Mapping.Operation, Mapping."Argument 1", Reason) then
                AddError(Step, Findings, FindingCode, StrSubstNo(FormatLineErr, Mapping."Target Path", Reason));
        if Mapping."Argument 2" <> '' then
            if not TransformText.IsSecondArgumentValid(Mapping.Operation, Mapping."Argument 1", Mapping."Argument 2", Reason) then
                AddError(Step, Findings, 'TransformArgumentInvalid', StrSubstNo(FormatLineErr, Mapping."Target Path", Reason));
        if not TransformText.IsThirdArgumentValid(Mapping.Operation, Mapping."Argument 3", Reason) then
            AddError(Step, Findings, 'TransformArgumentInvalid', StrSubstNo(FormatLineErr, Mapping."Target Path", Reason));
    end;

    // A formula behind a reference is known only in the run; Verify checks the reference itself.
    local procedure CheckDateFormula(Step: Record "Playbook Step ori"; Mapping: Record "Playbook Transform ori"; Targets: List of [Text]; Producers: List of [Enum "Transform Operation ori"]; var Findings: JsonArray)
    var
        TransformDate: Codeunit "Transform Date ori";
        Reason: Text;
    begin
        if Mapping."Argument 1" = '' then begin
            AddError(Step, Findings, 'TransformArgumentMissing', StrSubstNo(FormatLineErr, Mapping."Target Path", TransformDate.MissingFormulaReason()));
            exit;
        end;
        if Mapping."Argument 1".StartsWith('@') then begin
            CheckCalculationPath(Step, Mapping."Argument 1", Targets, Producers, Findings);
            exit;
        end;
        if not TransformDate.IsFormulaValid(Mapping."Argument 1", Reason) then
            AddError(Step, Findings, 'TransformDateFormulaInvalid', StrSubstNo(FormatLineErr, Mapping."Target Path", Reason));
    end;

    local procedure CheckSecondDate(Step: Record "Playbook Step ori"; Mapping: Record "Playbook Transform ori"; Targets: List of [Text]; Producers: List of [Enum "Transform Operation ori"]; var Findings: JsonArray)
    var
        TransformDate: Codeunit "Transform Date ori";
        Reason: Text;
        SecondDate: Date;
    begin
        if Mapping."Argument 1" = '' then begin
            AddError(Step, Findings, 'TransformArgumentMissing', StrSubstNo(FormatLineErr, Mapping."Target Path", TransformDate.MissingSecondDateReason()));
            exit;
        end;
        if not TransformDate.IsDateShape(Mapping."Argument 1") then begin
            CheckCalculationPath(Step, Mapping."Argument 1", Targets, Producers, Findings);
            exit;
        end;
        if not TransformDate.ReadDate(Mapping."Argument 1", SecondDate, Reason) then
            AddError(Step, Findings, 'TransformArgumentInvalid', StrSubstNo(FormatLineErr, Mapping."Target Path", Reason));
    end;

    local procedure CheckProperty(Step: Record "Playbook Step ori"; Mapping: Record "Playbook Transform ori"; PropertyPath: Text; MissingErr: Text; var Findings: JsonArray)
    var
        Executor: Codeunit "Playbook Transform Exec ori";
    begin
        if PropertyPath = '' then
            AddError(Step, Findings, 'TransformArgumentMissing', StrSubstNo(MissingErr, Mapping."Target Path"))
        else
            if not Executor.IsTargetPathValid(PropertyPath) then
                AddError(Step, Findings, 'TransformArgumentInvalid', StrSubstNo(PropertyPathErr, Mapping."Target Path", PropertyPath));
    end;

    // The culture behind a reference is known only in the run; Verify checks the reference itself.
    local procedure CheckFormat(Step: Record "Playbook Step ori"; Mapping: Record "Playbook Transform ori"; Targets: List of [Text]; Producers: List of [Enum "Transform Operation ori"]; var Findings: JsonArray)
    var
        TransformFormat: Codeunit "Transform Format ori";
        Culture: Text;
        Result: Text;
        Reason: Text;
    begin
        if Mapping."Argument 2".StartsWith('@') then
            CheckCalculationPath(Step, Mapping."Argument 2", Targets, Producers, Findings)
        else
            if Mapping."Argument 2" <> '' then
                if not TransformFormat.FindCulture(Mapping."Argument 2", Culture, Reason) then
                    AddError(Step, Findings, 'TransformLocaleInvalid', StrSubstNo(FormatLineErr, Mapping."Target Path", Reason));
        if TransformFormat.IsFormatValid(Mapping.Operation, Mapping."Argument 1", Reason) then
            if TransformFormat.Sample(Mapping.Operation, Mapping."Argument 1", Culture, Result, Reason) then
                exit;
        AddError(Step, Findings, 'TransformFormatInvalid', StrSubstNo(FormatLineErr, Mapping."Target Path", Reason));
    end;

    local procedure CheckPath(Step: Record "Playbook Step ori"; Path: Text; Targets: List of [Text]; Producers: List of [Enum "Transform Operation ori"]; var Findings: JsonArray)
    var
        Executor: Codeunit "Playbook Transform Exec ori";
    begin
        if Path.StartsWith('@_row') then
            if not Executor.IsReferenceSyntaxValid(Path) then begin
                AddError(Step, Findings, 'TransformSourceUnknown', StrSubstNo(RowReferenceErr, Path));
                exit;
            end;
        if not Path.StartsWith('@_row') then begin
            CheckSource(Step, Path, Findings);
            exit;
        end;
        if not HasProducer(Path, Targets, Producers) then
            AddError(Step, Findings, 'TransformSourceUnknown', StrSubstNo(RowReferenceErr, Path));
    end;

    local procedure CheckCalculationPath(Step: Record "Playbook Step ori"; Path: Text; Targets: List of [Text]; Producers: List of [Enum "Transform Operation ori"]; var Findings: JsonArray)
    var
        Executor: Codeunit "Playbook Transform Exec ori";
    begin
        if not Executor.IsReferenceSyntaxValid(Path) then begin
            AddError(Step, Findings, 'TransformSourceUnknown', StrSubstNo(SourcePathErr, Path));
            exit;
        end;
        CheckPath(Step, Path, Targets, Producers, Findings);
    end;

    // An earlier mapping produces the path: the same target, a parent object of targets, or a child of an object or array.
    local procedure HasProducer(Path: Text; Targets: List of [Text]; Producers: List of [Enum "Transform Operation ori"]): Boolean
    var
        Referenced: Text;
        Base: Text;
        Target: Text;
        Index: Integer;
    begin
        if not Path.StartsWith('@_row.') then
            exit(false);
        Referenced := CopyStr(Path, 7);
        Base := Referenced;
        if Base.Contains('[') then
            Base := CopyStr(Base, 1, Base.IndexOf('[') - 1);
        if Base = '' then
            exit(false);
        for Index := 1 to Targets.Count() do begin
            Target := Targets.Get(Index);
            if (Target = Referenced) or Target.StartsWith(Referenced + '.') then
                exit(true);
            if (Target = Base) or Referenced.StartsWith(Target + '.') then
                exit(MayHoldChildren(Producers.Get(Index)));
        end;
        exit(false);
    end;

    local procedure MayHoldChildren(Operation: Enum "Transform Operation ori"): Boolean
    begin
        exit(Operation in [Operation::Copy, Operation::"Parse JSON", Operation::Default, Operation::"Join Lists", Operation::"Parse XML", Operation::Lookup, Operation::"Regex Extract All"]);
    end;

    local procedure CheckList(Step: Record "Playbook Step ori"; Path: Text; Targets: List of [Text]; Producers: List of [Enum "Transform Operation ori"]; var Findings: JsonArray)
    begin
        if Path = '' then begin
            AddError(Step, Findings, 'TransformArgumentMissing', ListPathErr);
            exit;
        end;
        if IsKnownNonList(Step, Path, Targets, Producers) then begin
            AddError(Step, Findings, 'TransformNotAList', StrSubstNo(NotListErr, Path));
            exit;
        end;
        CheckCalculationPath(Step, Path, Targets, Producers, Findings);
    end;

    // Only what is certain before the run: constants, system values, scalar producers and literal template values.
    local procedure IsKnownNonList(Step: Record "Playbook Step ori"; Path: Text; Targets: List of [Text]; Producers: List of [Enum "Transform Operation ori"]): Boolean
    var
        Executor: Codeunit "Playbook Transform Exec ori";
        JsonHelper: Codeunit "Playbook JSON Helper ori";
        Input: JsonObject;
        Token: JsonToken;
        Index: Integer;
    begin
        if Executor.IsNumberLiteral(Path) or (CopyStr(Path, 1, 1) in ['[', '{', '"']) then
            exit(true);
        if (Path = '@_sys') or Path.StartsWith('@_sys.') or (Path = '@_who') or Path.StartsWith('@_who.') or (Path = '@_iter') then
            exit(true);
        if Path.StartsWith('@_row.') then begin
            for Index := 1 to Targets.Count() do begin
                if Targets.Get(Index) = CopyStr(Path, 7) then
                    exit(not MayHoldChildren(Producers.Get(Index)));
                if Targets.Get(Index).StartsWith(CopyStr(Path, 7) + '.') then
                    exit(true);
            end;
            exit(false);
        end;
        if Path.StartsWith('@') or Step.IsForEach() then
            exit(false);
        if not Input.ReadFrom(Step.GetRequestTemplate()) then
            exit(false);
        if not JsonHelper.ResolveJsonPath(Input, Path, Token) then
            exit(false);
        if Token.IsArray() then
            exit(false);
        if not Token.IsValue() then
            exit(true);
        if Token.AsValue().IsNull() then
            exit(true);
        exit(not Token.AsValue().AsText().Contains('@'));
    end;

    local procedure CheckSource(Step: Record "Playbook Step ori"; Path: Text; var Findings: JsonArray)
    var
        TemplateChecks: Codeunit "Playbook Verify Template ori";
        JsonHelper: Codeunit "Playbook JSON Helper ori";
        Input: JsonObject;
        Template: JsonObject;
        Token: JsonToken;
        TemplateText: Text;
    begin
        if Path = '' then begin
            AddError(Step, Findings, 'TransformSourceUnknown', SourceErr);
            exit;
        end;
        if not Path.StartsWith('@') then
            if Step.IsForEach() then
                Path := '@_current.' + Path
            else begin
                if not Input.ReadFrom(Step.GetRequestTemplate()) then begin
                    AddError(Step, Findings, 'TransformSourceUnknown', StrSubstNo(SourcePathErr, Path));
                    exit;
                end;
                if not JsonHelper.ResolveJsonPath(Input, Path, Token) then
                    AddError(Step, Findings, 'TransformSourceUnknown', StrSubstNo(SourcePathErr, Path));
                exit;
            end;
        if Path.StartsWith('@_') then
            if not (Path.StartsWith('@_current.') or Path.StartsWith('@_initial.') or Path.StartsWith('@_sys.') or Path.StartsWith('@_who.') or Path.StartsWith('@_run.') or Path.StartsWith('@_steps.') or (Path = '@_iter')) then begin
                AddError(Step, Findings, 'TransformSourceUnknown', StrSubstNo(SourcePathErr, Path));
                exit;
            end;
        if Path.StartsWith('@_current.') and not Step.IsForEach() then begin
            AddError(Step, Findings, 'TransformSourceUnknown', StrSubstNo(SourcePathErr, Path));
            exit;
        end;
        // Reuse the same reference checks as request templates, on an unpersisted record buffer.
        Template.Add('source', Path);
        Template.WriteTo(TemplateText);
        Step.SetRequestTemplate(TemplateText);
        TemplateChecks.CheckTemplate(Step, Findings);
    end;

    local procedure AddError(Step: Record "Playbook Step ori"; var Findings: JsonArray; Code: Text; MessageText: Text)
    var
        Verify: Codeunit "Playbook Verify ori";
    begin
        Verify.AddFinding(Findings, Verify.ErrorSeverity(), Step."Step No.", Code, MessageText, NextStepTxt, Step.Disabled);
    end;

    var
        MessageTypeErr: Label 'Remove the message type from the Transform step.', Comment = 'is-IS=Fjarlægðu skilaboðagerðina úr umbreytingarskrefinu.';
        PagedErr: Label 'A Transform step cannot fetch pages. Iterate over a preceding reader step instead.', Comment = 'is-IS=Umbreytingarskref getur ekki sótt síður. Láttu í staðinn endurtaka yfir fyrra lestrarskref.';
        NoMappingsErr: Label 'A Transform step needs at least one field mapping.', Comment = 'is-IS=Umbreytingarskref þarf að minnsta kosti eina reitavörpun.';
        TargetErr: Label 'Transform target %1 is empty, invalid or overlaps another target.', Comment = '%1 = target path, is-IS=Markslóð umbreytingar %1 er auð, ógild eða skarast við aðra markslóð.';
        SourceErr: Label 'A non-Constant transform needs a source path.', Comment = 'is-IS=Umbreyting sem er ekki fasti þarf upprunaslóð.';
        SourcePathErr: Label 'Transform source path %1 is unknown in this input.', Comment = '%1 = source path, is-IS=Upprunaslóð umbreytingar %1 er óþekkt í þessu inntaki.';
        CollectErr: Label 'Transform target %1: %2 cannot be used here. @collect:N needs an earlier step with an Iterate Array Path and a position that takes a list.', Comment = '%1 = target path, %2 = reference, is-IS=Markslóð umbreytingar %1: ekki er hægt að nota %2 hér. @collect:N þarf fyrra skref sem hefur „Slóð fylkis til ítrunar“ og stað sem tekur við lista.';
        SearchErr: Label 'Replace Text requires a nonempty search string in Argument 1.', Comment = 'is-IS=Textaskipti krefjast leitartexta í viðfangi 1.';
        OperationErr: Label 'The transform operation is not supported.', Comment = 'is-IS=Umbreytingaraðgerðin er ekki studd.';
        SecondValueErr: Label 'Transform target %1 needs a second value in Argument 1.', Comment = '%1 = target path, is-IS=Markslóð umbreytingar %1 þarf seinna gildi í viðfangi 1.';
        NumberErr: Label 'Transform target %1: Argument 1 is not a number in invariant format, for example 0.5.', Comment = '%1 = target path, is-IS=Markslóð umbreytingar %1: viðfang 1 er ekki tala á óháðu sniði, til dæmis 0.5.';
        PrecisionErr: Label 'Transform target %1: Round needs a precision greater than zero in Argument 1, for example 0.01.', Comment = '%1 = target path, is-IS=Markslóð umbreytingar %1: námundun þarf nákvæmni stærri en núll í viðfangi 1, til dæmis 0.01.';
        DirectionErr: Label 'Transform target %1: the Round direction in Argument 2 must be empty, =, > or <.', Comment = '%1 = target path, is-IS=Markslóð umbreytingar %1: stefna námundunar í viðfangi 2 verður að vera auð, =, > eða <.';
        PropertyErr: Label 'Transform target %1: Sum needs the property to add up in Argument 1.', Comment = '%1 = target path, is-IS=Markslóð umbreytingar %1: summa þarf eigindið sem leggja á saman í viðfangi 1.';
        MatchPropertyErr: Label 'Transform target %1: Lookup needs the property to match in Argument 2.', Comment = '%1 = target path, is-IS=Markslóð umbreytingar %1: uppfletting þarf eigindið sem bera á saman í viðfangi 2.';
        ReturnPropertyErr: Label 'Transform target %1: Lookup needs the property to return in Argument 3.', Comment = '%1 = target path, is-IS=Markslóð umbreytingar %1: uppfletting þarf eigindið sem skila á í viðfangi 3.';
        FilterPropertyErr: Label 'Transform target %1: Filter Text needs the property that holds the values in Argument 1.', Comment = '%1 = target path, is-IS=Markslóð umbreytingar %1: afmörkunartexti þarf eigindið sem geymir gildin í viðfangi 1.';
        PropertyPathErr: Label 'Transform target %1: %2 is not a property path. Use property names with a dot between them, without @ or brackets.', Comment = '%1 = target path, %2 = property path, is-IS=Markslóð umbreytingar %1: %2 er ekki eigindaslóð. Notaðu heiti eiginda með punkti á milli, án @ og hornklofa.';
        PathOnlyTxt: Label 'only the path to the stylesheet was checked. The stylesheet itself is checked in each run.', Comment = 'is-IS=aðeins slóðin á XSLT-skjalið var athuguð. Skjalið sjálft er athugað í hverri keyrslu.';
        PathOnlyNextTxt: Label 'Nothing needs to be changed. To have the stylesheet checked here, put it on the row with Import Stylesheet and leave Argument 1 empty.', Comment = 'is-IS=Engu þarf að breyta. Til að fá XSLT-skjalið athugað hér skaltu setja það á línuna með Flytja inn XSLT-skjal og hafa viðfang 1 autt.';
        FormatLineErr: Label 'Transform target %1: %2', Comment = '%1 = target path, %2 = reason, is-IS=Markslóð umbreytingar %1: %2';
        ListPathErr: Label 'A list operation needs a path to a list.', Comment = 'is-IS=Listaaðgerð þarf slóð á lista.';
        NotListErr: Label 'Transform source %1 cannot be a list.', Comment = '%1 = source path, is-IS=Uppruni umbreytingar %1 getur ekki verið listi.';
        XmlListPathErr: Label 'Transform target %1: Argument 1 of Parse XML must hold paths below the outer element, separated by commas, for example Invoice.InvoiceLine.', Comment = '%1 = target path, is-IS=Markslóð umbreytingar %1: viðfang 1 við þáttun XML verður að innihalda slóðir undir ystu einingunni, aðskildar með kommum, til dæmis Invoice.InvoiceLine.';
        XmlOptionErr: Label 'Transform target %1: Argument 2 of Parse XML must be empty or RemovePrefixes.', Comment = '%1 = target path, is-IS=Markslóð umbreytingar %1: viðfang 2 við þáttun XML verður að vera autt eða RemovePrefixes.';
        XmlRootErr: Label 'Transform target %1: Write XML needs the name of the outer element in Argument 1, for example Invoice.', Comment = '%1 = target path, is-IS=Markslóð umbreytingar %1: ritun XML þarf heiti ystu einingarinnar í viðfangi 1, til dæmis Invoice.';
        XmlReservedErr: Label 'Transform target %1: Argument 2 of Write XML must be empty.', Comment = '%1 = target path, is-IS=Markslóð umbreytingar %1: viðfang 2 við ritun XML verður að vera autt.';
        RowReferenceErr: Label 'Transform reference %1 has no earlier mapping that produces it.', Comment = '%1 = reference, is-IS=Engin fyrri vörpun býr til tilvísun umbreytingar %1.';
        ClearMessageTypeTxt: Label 'Clear the Message Type on step %1: set Step Kind to Transform again, which clears it (on the page choose Message and then Transform; in Data.Records.Set send StepKind Transform), then verify the playbook again.', Comment = '%1 = step number, is-IS=Hreinsaðu skilaboðagerðina á skrefi %1: veldu gerð skrefs Umbreyting aftur, það hreinsar hana (á síðunni velurðu Skilaboð og svo Umbreyting; í Data.Records.Set sendirðu StepKind Transform), og sannreyndu keðjuna aftur.';
        NextStepTxt: Label 'Correct the Transform field mappings and verify the playbook again.', Comment = 'is-IS=Leiðréttu reitavarpanir umbreytingarinnar og sannreyndu keðjuna aftur.';
}
