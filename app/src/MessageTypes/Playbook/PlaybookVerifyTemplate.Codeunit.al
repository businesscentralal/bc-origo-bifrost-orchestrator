/// <summary>
/// The checks of Orchestrator.Playbook.Verify that read the request template of a step: that it is a JSON object,
/// that every @ reference points at an earlier step and at a field that step really stores, that
/// @_current.fields.X names a field of the table the forEach source read, and that the roleCode of a language
/// model step exists.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

codeunit 10035618 "Playbook Verify Template ori"
{
    Access = Internal;
    Permissions = tabledata "Setup ori" = R,
                  tabledata "Playbook Step ori" = R,
                  tabledata "Playbook Condition ori" = R;

    /// <summary>
    /// Runs every template-level check on one step.
    /// </summary>
    /// <param name="Step">The step to check; loaded with the fields the checks read.</param>
    /// <param name="Findings">Receives the findings of the step.</param>
    internal procedure CheckTemplate(Step: Record "Playbook Step ori"; var Findings: JsonArray)
    var
        Verify: Codeunit "Playbook Verify ori";
        TemplateJson: JsonObject;
        Seen: List of [Text];
        TemplateText: Text;
    begin
        if Step."Step Kind" = Step."Step Kind"::WaitForConfirmation then begin
            ScanString(Step, Step."Confirmation Title", Seen, Findings);
            ScanString(Step, Step."Confirmation Text", Seen, Findings);
            if Step."Answer Name" <> '' then begin
                ScanString(Step, Step."Answer Label", Seen, Findings);
                ScanString(Step, Step."Choices From", Seen, Findings);
            end;
            if Step."Editable File" <> '' then
                ScanString(Step, Step."Editable File", Seen, Findings)
            else
                if Step."Editable List" <> '' then
                    ScanString(Step, Step."Editable List", Seen, Findings);
            exit;
        end;
        // A stop step has no request; the references of its Error Text are checked like those of a template.
        if Step."Step Kind" = Step."Step Kind"::StopWithError then begin
            ScanString(Step, Step."Error Text", Seen, Findings);
            exit;
        end;
        if Step."Step Kind" = Step."Step Kind"::Message then
            CheckConditionPaths(Step, Findings);
        CheckIterateArrayPath(Step, Findings);
        TemplateText := Step.GetRequestTemplate();
        if TemplateText.Trim() = '' then begin
            CheckAskTemplate(Step, Verify.GetAskCheckTypeName(Step."Message Type"), TemplateJson, Findings);
            CheckAskStopReason(Step, Verify.GetAskCheckTypeName(Step."Message Type"), Findings);
            CheckRuntimeRefusals(Step, TemplateJson, Findings);
            CheckPreviewCount(Step, TemplateJson, Findings);
            exit;
        end;

        // The runner reads the template into a JsonObject and ignores the result: a template that is not a JSON
        // object is sent as an empty request {} without a word.
        if not TemplateJson.ReadFrom(TemplateText) then begin
            Verify.AddFinding(Findings, Verify.ErrorSeverity(), Step."Step No.", 'TemplateNotJson',
                StrSubstNo(TemplateNotJsonMsg, Step."Step No."), TemplateNotJsonNextStepTxt, Step.Disabled);
            exit;
        end;

        CheckRoleCode(Step, Verify.GetTypeName(Step."Message Type"), TemplateJson, Findings);
        CheckAskTemplate(Step, Verify.GetAskCheckTypeName(Step."Message Type"), TemplateJson, Findings);
        CheckAskStopReason(Step, Verify.GetAskCheckTypeName(Step."Message Type"), Findings);
        CheckRuntimeRefusals(Step, TemplateJson, Findings);
        CheckPreviewCount(Step, TemplateJson, Findings);
        ScanToken(Step, TemplateJson.AsToken(), Seen, Findings);
    end;

    /// <summary>
    /// A language model step (message type LLM.*) that names a roleCode: the role must exist in this company. An empty
    /// roleCode means the default model and a reference (@...) is resolved at run time, so neither is judged.
    /// </summary>
    /// <param name="Step">The step.</param>
    /// <param name="TypeName">The invariant name of the message type of the step.</param>
    /// <param name="TemplateJson">The request template of the step.</param>
    /// <param name="Findings">Receives the finding.</param>
    internal procedure CheckRoleCode(Step: Record "Playbook Step ori"; TypeName: Text; TemplateJson: JsonObject; var Findings: JsonArray)
    var
        Verify: Codeunit "Playbook Verify ori";
        Lookup: Codeunit "Playbook Verify Lookup ori";
        Token: JsonToken;
        RoleCode: Text;
        Exists: Boolean;
    begin
        if not TypeName.StartsWith('LLM.') then
            exit;
        if not TemplateJson.Get('roleCode', Token) then
            exit;
        if not Token.IsValue() then
            exit;
        RoleCode := Token.AsValue().AsText();
        // An empty roleCode means "the default model"; a reference is resolved at run time.
        if (RoleCode = '') or RoleCode.Contains('@') then
            exit;
        if not Lookup.TryGetRoleExists(RoleCode, Exists) then
            exit;
        if Exists then
            exit;
        Verify.AddFinding(Findings, Verify.ErrorSeverity(), Step."Step No.", 'LanguageModelRoleNotFound',
            StrSubstNo(RoleNotFoundMsg, Step."Step No.", TypeName, RoleCode), RoleNotFoundNextStepTxt, Step.Disabled);
    end;

    /// <summary>Checks Ask response conditions and trace requests without a Language Models dependency.</summary>
    /// <param name="Step">The step whose conditions are checked.</param>
    /// <param name="TypeName">The invariant message type name.</param>
    /// <param name="TemplateJson">The parsed request template; empty when no template is set.</param>
    /// <param name="Findings">Receives one warning per risky setting.</param>
    internal procedure CheckAskTemplate(Step: Record "Playbook Step ori"; TypeName: Text; TemplateJson: JsonObject; var Findings: JsonArray)
    var
        Verify: Codeunit "Playbook Verify ori";
        Token: JsonToken;
    begin
        if TypeName <> 'LLM.Prompt.Ask' then
            exit;
        if not TemplateJson.Contains('responseSchema') then
            if HasDataCondition(Step) then
                Verify.AddFinding(Findings, Verify.WarningSeverity(), Step."Step No.", 'AskDataConditionWithoutSchema',
                    StrSubstNo(AskDataConditionMsg, Step."Step No."), AskDataConditionNextStepTxt, Step.Disabled);
        if not TemplateJson.Get('includeTrace', Token) then
            exit;
        if not Token.IsValue() then
            exit;
        if Token.AsValue().IsNull() then
            exit;
        if Token.AsValue().AsText() = 'true' then
            Verify.AddFinding(Findings, Verify.WarningSeverity(), Step."Step No.", 'AskTraceDiscarded',
                StrSubstNo(AskTraceDiscardedMsg, Step."Step No."), AskTraceDiscardedNextStepTxt, Step.Disabled);
    end;

    /// <summary>
    /// An Ask step that has Success conditions but none on stopReason: a truncated answer (stopReason maxToolCalls,
    /// maxTokens) still answers status Success with no warning, so the playbook passes on an incomplete answer.
    /// Reported as the warning AskStopReasonUnchecked. A step without any Success condition has its own finding.
    /// </summary>
    /// <param name="Step">The step.</param>
    /// <param name="TypeName">The invariant message type name; only LLM.Prompt.Ask is judged.</param>
    /// <param name="Findings">Receives the warning.</param>
    internal procedure CheckAskStopReason(Step: Record "Playbook Step ori"; TypeName: Text; var Findings: JsonArray)
    var
        Condition: Record "Playbook Condition ori";
        Verify: Codeunit "Playbook Verify ori";
        HasSuccess: Boolean;
    begin
        if TypeName <> 'LLM.Prompt.Ask' then
            exit;
        Condition.ReadIsolation := IsolationLevel::ReadCommitted;
        Condition.FilterForStep(Step."Playbook Code", Step."Step No.", "Playbook Cond. Type ori"::Success);
        Condition.SetLoadFields("Playbook Code", "Step No.", "Condition Type", Path);
        if Condition.FindSet() then
            repeat
                HasSuccess := true;
                if StripIndex(Condition.Path.Trim().Split('.').Get(1)).ToLower() = 'stopreason' then
                    exit;
            until Condition.Next() = 0;
        if not HasSuccess then
            exit;
        Verify.AddFinding(Findings, Verify.WarningSeverity(), Step."Step No.", 'AskStopReasonUnchecked',
            StrSubstNo(AskStopReasonMsg, Step."Step No."), AskStopReasonNextStepTxt, Step.Disabled);
    end;

    local procedure HasDataCondition(Step: Record "Playbook Step ori"): Boolean
    var
        Condition: Record "Playbook Condition ori";
    begin
        Condition.SetLoadFields("Playbook Code", "Step No.", "Condition Type", Path);
        Condition.SetRange("Playbook Code", Step."Playbook Code");
        Condition.SetRange("Step No.", Step."Step No.");
        Condition.SetFilter("Condition Type", '%1|%2', Condition."Condition Type"::Success, Condition."Condition Type"::Error);
        if Condition.FindSet() then
            repeat
                if (Condition.Path = 'data') or Condition.Path.StartsWith('data.') then
                    exit(true);
            until Condition.Next() = 0;
        exit(false);
    end;

    local procedure ScanToken(Step: Record "Playbook Step ori"; Token: JsonToken; var Seen: List of [Text]; var Findings: JsonArray)
    var
        Child: JsonToken;
        PropertyName: Text;
    begin
        case true of
            Token.IsValue():
                if not Token.AsValue().IsNull() then
                    ScanString(Step, Token.AsValue().AsText(), Seen, Findings);
            Token.IsObject():
                foreach PropertyName in Token.AsObject().Keys() do begin
                    Token.AsObject().Get(PropertyName, Child);
                    ScanToken(Step, Child, Seen, Findings);
                end;
            Token.IsArray():
                foreach Child in Token.AsArray() do
                    ScanToken(Step, Child, Seen, Findings);
        end;
    end;

    /// <summary>
    /// Finds the @ references in one string value the way the resolver reads them: a whole-value reference
    /// (@collect:N, @10,20,30) or an @path inside the text, a path being letters, digits, dot, underscore and brackets.
    /// An @ that follows a letter or digit (an e-mail address) is not a reference.
    /// </summary>
    /// <summary>Checks one reference that is not part of a request template, with the same findings.</summary>
    /// <param name="Step">The step that uses the reference.</param>
    /// <param name="Reference">The reference with its @.</param>
    /// <param name="Findings">Receives the findings.</param>
    internal procedure CheckReference(Step: Record "Playbook Step ori"; Reference: Text; var Findings: JsonArray)
    var
        Seen: List of [Text];
    begin
        ScanString(Step, Reference, Seen, Findings);
    end;

    local procedure ScanString(Step: Record "Playbook Step ori"; Value: Text; var Seen: List of [Text]; var Findings: JsonArray)
    var
        Reference: Text;
        Token: Text;
        AtPos: Integer;
        RefEnd: Integer;
        StepNo: Integer;
        IsReference: Boolean;
    begin
        if not Value.Contains('@') then
            exit;

        if Value.StartsWith('@') and not Value.Contains(' ') and not Value.Contains('(') then begin
            Reference := CopyStr(Value, 2);
            if Reference.StartsWith('collect:') then begin
                if TryGetStepNo(CopyStr(Reference, 9), StepNo) then
                    CheckStepReference(Step, StepNo, Seen, Findings);
                exit;
            end;
            if Reference.Contains(',') then begin
                foreach Token in Reference.Split(',') do
                    if TryGetStepNo(Token.Trim(), StepNo) then
                        CheckStepReference(Step, StepNo, Seen, Findings);
                exit;
            end;
        end;

        AtPos := Value.IndexOf('@');
        while AtPos > 0 do begin
            RefEnd := PathEnd(Value, AtPos);
            if RefEnd > AtPos + 1 then begin
                // AL does not short-circuit: Value[0] must never be evaluated.
                IsReference := true;
                if AtPos > 1 then
                    IsReference := not IsLetterOrDigit(Value[AtPos - 1]);
                if IsReference then
                    CheckPath(Step, Value, AtPos, CopyStr(Value, AtPos + 1, RefEnd - AtPos - 1), Seen, Findings);
                AtPos := Value.IndexOf('@', RefEnd);
            end else
                AtPos := Value.IndexOf('@', AtPos + 1);
        end;
    end;

    local procedure CheckPath(Step: Record "Playbook Step ori"; Value: Text; AtPos: Integer; Path: Text; var Seen: List of [Text]; var Findings: JsonArray)
    var
        Segments: List of [Text];
        FirstSegment: Text;
        StepNo: Integer;
    begin
        Segments := Path.Split('.');
        FirstSegment := Segments.Get(1);

        if TryGetStepNo(FirstSegment, StepNo) then begin
            CheckStepReference(Step, StepNo, Seen, Findings);
            CheckReferenceSyntax(Step, StepNo, Segments, Seen, Findings);
            CheckStepField(Step, StepNo, Segments, Seen, Findings);
            exit;
        end;
        if FirstSegment = '_iter' then begin
            if TryGetIterOwner(Value, AtPos, StepNo) then
                CheckIterField(Step, StepNo, Segments, Seen, Findings);
            exit;
        end;
        if FirstSegment = '_current' then begin
            if not Step.IsForEach() then begin
                CheckCurrentOutsideForEach(Step, Path, Seen, Findings);
                exit;
            end;
            CheckCurrentField(Step, Segments, Seen, Findings);
        end;
    end;

    /// <summary>
    /// @_current.* in a step that does not iterate (no Iterate Array Path): the runner has no current item, so the
    /// reference cannot be resolved and the step fails before its message is sent. Reported once per step as the
    /// error CurrentOutsideForEach.
    /// </summary>
    local procedure CheckCurrentOutsideForEach(Step: Record "Playbook Step ori"; Path: Text; var Seen: List of [Text]; var Findings: JsonArray)
    var
        Verify: Codeunit "Playbook Verify ori";
        SeenKey: Text;
    begin
        SeenKey := StrSubstNo(SeenOutsideTok, Step."Step No.");
        if Seen.Contains(SeenKey) then
            exit;
        Seen.Add(SeenKey);
        Verify.AddFinding(Findings, Verify.ErrorSeverity(), Step."Step No.", 'CurrentOutsideForEach',
            StrSubstNo(CurrentOutsideMsg, Step."Step No.", Path), CurrentOutsideNextStepTxt, Step.Disabled);
    end;

    /// <summary>
    /// The Iterate Array Path of a forEach step against the declared response of the source step: a path whose first
    /// segment the source type does not declare finds no array, so the step iterates nothing. A source without a
    /// declared response, a path that holds a reference and a source that is not a message step are not judged.
    /// Reported as the warning IteratePathNotInSourceResponse.
    /// </summary>
    local procedure CheckIterateArrayPath(Step: Record "Playbook Step ori"; var Findings: JsonArray)
    var
        SourceStep: Record "Playbook Step ori";
        Verify: Codeunit "Playbook Verify ori";
        Response: JsonObject;
        Fields: JsonArray;
        DeclaredText: Text;
        PathText: Text;
    begin
        if not Step.IsForEach() then
            exit;
        PathText := Step."Iterate Array Path".Trim();
        if PathText.Contains('@') then
            exit;
        if (Step."Iterate Source Step No." <= 0) or (Step."Iterate Source Step No." >= Step."Step No.") then
            exit;
        SourceStep.SetLoadFields("Step No.", "Step Kind", "Message Type");
        if not SourceStep.Get(Step."Playbook Code", Step."Iterate Source Step No.") then
            exit;
        if SourceStep."Step Kind" <> SourceStep."Step Kind"::Message then
            exit;
        if not TryGetResponseFields(SourceStep."Message Type", Response, Fields) then
            exit;
        if Fields.Count() = 0 then
            exit;
        if IsDeclaredResponsePath(PathText, Fields) then
            exit;
        GetDeclaredResponseNames(Fields, DeclaredText);
        Verify.AddFinding(Findings, Verify.WarningSeverity(), Step."Step No.", 'IteratePathNotInSourceResponse',
            StrSubstNo(IteratePathMsg, Step."Step No.", PathText, SourceStep."Step No.", Verify.GetTypeName(SourceStep."Message Type"), DeclaredText),
            StrSubstNo(IteratePathNextStepTxt, PathText), Step.Disabled);
    end;

    /// <summary>
    /// Run-time refusals a first run would hit: an irreversible type without expectedCount while Bifrost Setup requires
    /// confirmation (IrreversibleWithoutConfirmation), and request keys the type does not declare (UnknownRequestKey).
    /// Both read the contract of the message type; a type without a readable contract is not judged. A key is declared
    /// when it is a data parameter or an envelope key (subject, strict and any other option the envelope chapter lists).
    /// </summary>
    /// <param name="Step">The step.</param>
    /// <param name="TemplateJson">The parsed request template; empty when no template is set.</param>
    /// <param name="Findings">Receives the warnings.</param>
    internal procedure CheckRuntimeRefusals(Step: Record "Playbook Step ori"; TemplateJson: JsonObject; var Findings: JsonArray)
    var
        Effect: JsonObject;
        Envelope: JsonObject;
        Parameters: JsonArray;
    begin
        if Step."Step Kind" <> Step."Step Kind"::Message then
            exit;
        if not TryGetContract(Step."Message Type", Effect, Envelope, Parameters) then
            exit;
        CheckIrreversible(Step, GetEffectName(Effect), TemplateJson, Findings);
        CheckRequestKeys(Step, GetEffectName(Effect), Parameters, Envelope, TemplateJson, Findings);
        CheckStringReferences(Step, Parameters, TemplateJson, Findings);
    end;

    // Only diagnose types proved by a readable contract. Unknown or runtime-only paths stay silent.
    local procedure CheckStringReferences(Step: Record "Playbook Step ori"; Parameters: JsonArray; TemplateJson: JsonObject; var Findings: JsonArray)
    var
        Verify: Codeunit "Playbook Verify ori";
        Parameter: JsonToken;
        Value: JsonToken;
        NameToken: JsonToken;
        TypeToken: JsonToken;
        ParameterName: Text;
        ParameterType: Text;
        Reference: Text;
    begin
        foreach Parameter in Parameters do
            if Parameter.IsObject() then
                if Parameter.AsObject().Get('name', NameToken) and Parameter.AsObject().Get('type', TypeToken) then begin
                    ParameterName := NameToken.AsValue().AsText();
                    ParameterType := TypeToken.AsValue().AsText();
                    if ParameterType in ['object', 'array'] then
                        if TemplateJson.Get(ParameterName, Value) then
                            if Value.IsValue() then
                                if not Value.AsValue().IsNull() then begin
                                    Reference := Value.AsValue().AsText();
                                    if IsStringReference(Step, Reference) then
                                        Verify.AddFinding(Findings, Verify.WarningSeverity(), Step."Step No.", 'StringReferenceToObject',
                                            StrSubstNo(StringReferenceMsg, Step."Step No.", ParameterName, ParameterType, Reference),
                                            StringReferenceNextStepTxt, Step.Disabled);
                                end;
                end;
    end;

    local procedure IsStringReference(Step: Record "Playbook Step ori"; Reference: Text): Boolean
    var
        SourceStep: Record "Playbook Step ori";
        Segments: List of [Text];
        SourceStepNo: Integer;
        IterationNo: Integer;
        FieldPosition: Integer;
        IsString: Boolean;
    begin
        if not Reference.StartsWith('@') then
            exit(false);
        Segments := CopyStr(Reference, 2).Split('.');
        if Segments.Count() < 2 then
            exit(false);
        if not TryGetStepNo(Segments.Get(1), SourceStepNo) then
            exit(false);
        if SourceStepNo >= Step."Step No." then
            exit(false);
        SourceStep.SetLoadFields("Step Kind", "Message Type", "Iterate Array Path");
        if not SourceStep.Get(Step."Playbook Code", SourceStepNo) then
            exit(false);
        if SourceStep."Step Kind" <> SourceStep."Step Kind"::Message then
            exit(false);
        FieldPosition := 2;
        if SourceStep.IsForEach() then begin
            if Segments.Count() < 3 then
                exit(false);
            if Segments.Get(2) <> '@_iter' then
                if not TryGetStepNo(Segments.Get(2), IterationNo) then
                    exit(false);
            FieldPosition := 3;
        end;
        // A scalar response field cannot have child paths or interpolation suffixes.
        if Segments.Count() <> FieldPosition then
            exit(false);
        if not TryIsStringResponse(SourceStep."Message Type", Segments.Get(FieldPosition), IsString) then
            exit(false);
        exit(IsString);
    end;

    [TryFunction]
    local procedure TryIsStringResponse(MessageType: Enum "Message Type ori"; FieldName: Text; var IsString: Boolean)
    var
        Contract: Interface "Msg Contract ori";
        Response: JsonObject;
        Fields: JsonToken;
        ResponseField: JsonToken;
        NameToken: JsonToken;
        TypeToken: JsonToken;
    begin
        Contract := MessageType;
        if not Contract.GetResponse(Response) then
            exit;
        if not Response.Get('fields', Fields) then
            exit;
        foreach ResponseField in Fields.AsArray() do
            if ResponseField.AsObject().Get('name', NameToken) and ResponseField.AsObject().Get('type', TypeToken) then
                if NameToken.AsValue().AsText() = FieldName then
                    IsString := TypeToken.AsValue().AsText() = 'string';
    end;

    /// <summary>
    /// Success condition paths against the response contract of the called message type (issue #194). A path whose
    /// first segment, or second segment under a field that lists children, is not declared in the response fields can
    /// never be found in the answer, so the step fails on every run. A type without a declared response is not judged.
    /// Reported as the warning UnknownFieldReference, once per path.
    /// </summary>
    /// <param name="Step">The step.</param>
    /// <param name="Findings">Receives the warnings.</param>
    local procedure CheckConditionPaths(Step: Record "Playbook Step ori"; var Findings: JsonArray)
    var
        Condition: Record "Playbook Condition ori";
        Verify: Codeunit "Playbook Verify ori";
        Response: JsonObject;
        Fields: JsonArray;
        Seen: List of [Text];
        DeclaredText: Text;
        PathText: Text;
    begin
        if not TryGetResponseFields(Step."Message Type", Response, Fields) then
            exit;
        if Fields.Count() = 0 then
            exit;
        Condition.ReadIsolation := IsolationLevel::ReadCommitted;
        Condition.FilterForStep(Step."Playbook Code", Step."Step No.", "Playbook Cond. Type ori"::Success);
        Condition.SetLoadFields("Playbook Code", "Step No.", "Condition Type", Path);
        if not Condition.FindSet() then
            exit;
        GetDeclaredResponseNames(Fields, DeclaredText);
        repeat
            PathText := Condition.Path.Trim();
            if (PathText <> '') and not Seen.Contains(PathText) then begin
                Seen.Add(PathText);
                if not IsDeclaredResponsePath(PathText, Fields) then
                    Verify.AddFinding(Findings, Verify.WarningSeverity(), Step."Step No.", 'UnknownFieldReference',
                        StrSubstNo(UnknownConditionPathMsg, Step."Step No.", PathText, Verify.GetTypeName(Step."Message Type"), DeclaredText),
                        StrSubstNo(UnknownConditionPathNextStepTxt, PathText), Step.Disabled);
            end;
        until Condition.Next() = 0;
    end;

    [TryFunction]
    local procedure TryGetResponseFields(MessageType: Enum "Message Type ori"; var Response: JsonObject; var Fields: JsonArray)
    var
        Contract: Interface "Msg Contract ori";
        Token: JsonToken;
    begin
        Contract := MessageType;
        if not Contract.GetResponse(Response) then
            exit;
        if Response.Get('fields', Token) then
            if Token.IsArray() then
                Fields := Token.AsArray();
    end;

    /// <summary>
    /// True when the path can be found in the declared response: status and error always can; otherwise the first segment
    /// must match a declared field exactly and, when that field lists children, the second segment must match
    /// a child or a placeholder child whose name starts with &lt;.
    /// </summary>
    local procedure IsDeclaredResponsePath(PathText: Text; Fields: JsonArray): Boolean
    var
        Segments: List of [Text];
        FieldToken: JsonToken;
        Children: JsonArray;
        First: Text;
    begin
        Segments := PathText.Split('.');
        First := StripIndex(Segments.Get(1));
        if (First = 'status') or (First = 'error') then
            exit(true);
        foreach FieldToken in Fields do
            if GetFieldName(FieldToken) = First then begin
                if Segments.Count() < 2 then
                    exit(true);
                if not GetChildren(FieldToken, Children) then
                    exit(true);
                exit(HasField(Children, StripIndex(Segments.Get(2))));
            end;
        exit(false);
    end;

    local procedure HasField(Fields: JsonArray; FieldName: Text): Boolean
    var
        FieldToken: JsonToken;
        DeclaredName: Text;
    begin
        foreach FieldToken in Fields do begin
            DeclaredName := GetFieldName(FieldToken);
            if (DeclaredName = FieldName) or DeclaredName.StartsWith('<') then
                exit(true);
        end;
        exit(false);
    end;

    local procedure GetFieldName(FieldToken: JsonToken): Text
    var
        NameToken: JsonToken;
    begin
        if not FieldToken.IsObject() then
            exit('');
        if not FieldToken.AsObject().Get('name', NameToken) then
            exit('');
        if not NameToken.IsValue() then
            exit('');
        exit(StripIndex(NameToken.AsValue().AsText()));
    end;

    local procedure GetChildren(FieldToken: JsonToken; var Children: JsonArray): Boolean
    var
        ChildrenToken: JsonToken;
    begin
        if not FieldToken.IsObject() then
            exit(false);
        if not FieldToken.AsObject().Get('children', ChildrenToken) then
            exit(false);
        if not ChildrenToken.IsArray() then
            exit(false);
        Children := ChildrenToken.AsArray();
        exit(Children.Count() > 0);
    end;

    local procedure GetDeclaredResponseNames(Fields: JsonArray; var DeclaredText: Text)
    var
        FieldToken: JsonToken;
        NameToken: JsonToken;
    begin
        DeclaredText := '';
        foreach FieldToken in Fields do
            if FieldToken.IsObject() then
                if FieldToken.AsObject().Get('name', NameToken) then
                    if NameToken.IsValue() then begin
                        if DeclaredText <> '' then
                            DeclaredText += ', ';
                        DeclaredText += NameToken.AsValue().AsText();
                    end;
    end;

    /// <summary>
    /// Confirm-from-preview (issue #189): a step that sends "expectedCount": "@preview" needs a Max Count, and a Max Count
    /// is only meaningful with @preview. Both mismatches are errors: the run would refuse the first and ignore the
    /// second, and a cap that is silently ignored is a false safety.
    /// </summary>
    /// <param name="Step">The step.</param>
    /// <param name="TemplateJson">The parsed request template; empty when no template is set.</param>
    /// <param name="Findings">Receives the errors.</param>
    internal procedure CheckPreviewCount(Step: Record "Playbook Step ori"; TemplateJson: JsonObject; var Findings: JsonArray)
    var
        Verify: Codeunit "Playbook Verify ori";
        PreviewCount: Codeunit "Playbook Preview Count ori";
        UsesPreview: Boolean;
    begin
        UsesPreview := PreviewCount.IsMarker(TemplateJson);
        if UsesPreview and (Step."Max Count" <= 0) then
            Verify.AddFinding(Findings, Verify.ErrorSeverity(), Step."Step No.", 'PreviewWithoutMaxCount',
                StrSubstNo(PreviewWithoutMaxMsg, Step."Step No."), PreviewWithoutMaxNextStepTxt, Step.Disabled);
        if (Step."Max Count" > 0) and not UsesPreview then
            Verify.AddFinding(Findings, Verify.ErrorSeverity(), Step."Step No.", 'MaxCountWithoutPreview',
                StrSubstNo(MaxWithoutPreviewMsg, Step."Step No.", Step."Max Count"), MaxWithoutPreviewNextStepTxt, Step.Disabled);
    end;

    local procedure CheckIrreversible(Step: Record "Playbook Step ori"; EffectName: Text; TemplateJson: JsonObject; var Findings: JsonArray)
    var
        Verify: Codeunit "Playbook Verify ori";
    begin
        if EffectName <> 'irreversible' then
            exit;
        if TemplateJson.Contains('expectedCount') then
            exit;
        if not IsConfirmationRequired() then
            exit;
        Verify.AddFinding(Findings, Verify.WarningSeverity(), Step."Step No.", 'IrreversibleWithoutConfirmation',
            StrSubstNo(IrreversibleMsg, Step."Step No.", Verify.GetTypeName(Step."Message Type")),
            IrreversibleNextStepTxt, Step.Disabled);
    end;

    /// <summary>
    /// The Require Confirmation for Irreversible Messages setting of Bifrost Setup (field 36, on by default). Foundation
    /// keeps the accessor internal, so the field is read by number; a setup that cannot be read counts as on.
    /// </summary>
    local procedure IsConfirmationRequired(): Boolean
    var
        Required: Boolean;
    begin
        Required := true;
        TryReadConfirmationSetting(Required);
        exit(Required);
    end;

    [TryFunction]
    local procedure TryReadConfirmationSetting(var Required: Boolean)
    var
        SetupRef: RecordRef;
        RequiredField: FieldRef;
    begin
        SetupRef.Open(Database::"Setup ori");
        if not SetupRef.FindFirst() then
            exit;
        RequiredField := SetupRef.Field(36);
        Required := RequiredField.Value();
    end;

    local procedure CheckRequestKeys(Step: Record "Playbook Step ori"; EffectName: Text; Parameters: JsonArray; Envelope: JsonObject; TemplateJson: JsonObject; var Findings: JsonArray)
    var
        Verify: Codeunit "Playbook Verify ori";
        Declared: List of [Text];
        DeclaredLower: List of [Text];
        EnvelopeKeys: List of [Text];
        DeclaredText: Text;
        ParameterToken: JsonToken;
        NameToken: JsonToken;
        RequestKey: Text;
        DeclaredName: Text;
        IsRead: Boolean;
    begin
        // A type whose effect is unknown cannot be judged. A write type refuses unknown keys at run time; a read type
        // answers with a warning and ignores them, which still leaves the step doing something else than intended.
        if EffectName = '' then
            exit;
        IsRead := EffectName = 'read';
        foreach ParameterToken in Parameters do
            if ParameterToken.IsObject() then
                if ParameterToken.AsObject().Get('name', NameToken) then
                    if NameToken.IsValue() then begin
                        // The declared name keeps its casing for the next-step text; matching is case-insensitive.
                        Declared.Add(NameToken.AsValue().AsText());
                        DeclaredLower.Add(NameToken.AsValue().AsText().ToLower());
                        AddAliases(ParameterToken.AsObject(), DeclaredLower);
                    end;
        // A type that declares no parameters cannot be judged.
        if Declared.Count() = 0 then
            exit;
        foreach DeclaredName in Declared do begin
            if DeclaredText <> '' then
                DeclaredText += ', ';
            DeclaredText += DeclaredName;
        end;
        GetEnvelopeKeys(Envelope, EnvelopeKeys);
        foreach RequestKey in TemplateJson.Keys() do
            if not DeclaredLower.Contains(RequestKey.ToLower()) and not EnvelopeKeys.Contains(RequestKey.ToLower()) then
                if IsRead then
                    Verify.AddFinding(Findings, Verify.WarningSeverity(), Step."Step No.", 'UnknownRequestKey',
                        StrSubstNo(UnknownKeyReadMsg, Step."Step No.", Verify.GetTypeName(Step."Message Type"), RequestKey),
                        StrSubstNo(UnknownKeyNextStepTxt, RequestKey, DeclaredText), Step.Disabled)
                else
                    Verify.AddFinding(Findings, Verify.WarningSeverity(), Step."Step No.", 'UnknownRequestKey',
                        StrSubstNo(UnknownKeyMsg, Step."Step No.", Verify.GetTypeName(Step."Message Type"), RequestKey),
                        StrSubstNo(UnknownKeyNextStepTxt, RequestKey, DeclaredText), Step.Disabled);
    end;

    /// <summary>
    /// A parameter description may end its sentence with "Aliases: a, b." (Data.Records.Get lists tableNo and tableId
    /// that way). The aliases are accepted request keys, so they are added to the declared names.
    /// </summary>
    local procedure AddAliases(Parameter: JsonObject; var DeclaredLower: List of [Text])
    var
        DescriptionToken: JsonToken;
        Description: Text;
        Alias: Text;
        Aliases: List of [Text];
        StartPos: Integer;
        EndPos: Integer;
    begin
        if not Parameter.Get('description', DescriptionToken) then
            exit;
        if not DescriptionToken.IsValue() or DescriptionToken.AsValue().IsNull() then
            exit;
        Description := DescriptionToken.AsValue().AsText();
        StartPos := Description.IndexOf('Aliases: ');
        if StartPos = 0 then
            exit;
        Description := CopyStr(Description, StartPos + 9);
        EndPos := Description.IndexOf('.');
        if EndPos > 0 then
            Description := CopyStr(Description, 1, EndPos - 1);
        Aliases := Description.Split(',');
        foreach Alias in Aliases do
            if Alias.Trim() <> '' then
                DeclaredLower.Add(Alias.Trim().ToLower());
    end;

    /// <summary>
    /// The keys a request may carry beside its data parameters: expectedCount, the envelope keys subject and strict, and
    /// every option the envelope chapter describes as an object. The chapter's scalar facts (dataRequired, version,
    /// contentType) describe the type, not a request key, and are not accepted.
    /// </summary>
    local procedure GetEnvelopeKeys(Envelope: JsonObject; var EnvelopeKeys: List of [Text])
    var
        EnvelopeKey: Text;
        OptionToken: JsonToken;
    begin
        EnvelopeKeys.Add('expectedcount');
        EnvelopeKeys.Add('subject');
        EnvelopeKeys.Add('strict');
        foreach EnvelopeKey in Envelope.Keys() do
            if Envelope.Get(EnvelopeKey, OptionToken) then
                if OptionToken.IsObject() and not EnvelopeKeys.Contains(EnvelopeKey.ToLower()) then
                    EnvelopeKeys.Add(EnvelopeKey.ToLower());
    end;

    local procedure GetEffectName(Effect: JsonObject): Text
    var
        Token: JsonToken;
    begin
        if not Effect.Get('effect', Token) then
            exit('');
        if not Token.IsValue() or Token.AsValue().IsNull() then
            exit('');
        exit(Token.AsValue().AsText());
    end;

    [TryFunction]
    local procedure TryGetContract(MessageType: Enum "Message Type ori"; var Effect: JsonObject; var Envelope: JsonObject; var Parameters: JsonArray)
    var
        Contract: Interface "Msg Contract ori";
    begin
        Contract := MessageType;
        if not Contract.GetEffect(Effect) then
            Clear(Effect);
        if not Contract.GetEnvelope(Envelope) then
            Clear(Envelope);
        if not Contract.GetParameters(Parameters) then
            Clear(Parameters);
    end;

    /// <summary>
    /// @N.path where a list position is written as a segment (result.0.id). The workspace and the answers use
    /// result[0].id, so the segment never matches and the runner fails the step with "unresolved reference". The first
    /// segment after the step number of a forEach step is the iteration number and is allowed.
    /// Reports UnresolvableReference once per reference.
    /// </summary>
    local procedure CheckReferenceSyntax(Step: Record "Playbook Step ori"; ReferencedStepNo: Integer; Segments: List of [Text]; var Seen: List of [Text]; var Findings: JsonArray)
    var
        ReferencedStep: Record "Playbook Step ori";
        Verify: Codeunit "Playbook Verify ori";
        Position: Integer;
        FirstChecked: Integer;
        Number: Integer;
        Original: Text;
        Segment: Text;
        SeenKey: Text;
        Found: Boolean;
    begin
        if Segments.Count() < 3 then
            exit;
        ReferencedStep.SetLoadFields("Step No.", "Iterate Array Path");
        if not ReferencedStep.Get(Step."Playbook Code", ReferencedStepNo) then
            exit;
        FirstChecked := 2;
        if ReferencedStep.IsForEach() then
            FirstChecked := 3;
        for Position := 1 to Segments.Count() do begin
            Segment := Segments.Get(Position);
            if Original <> '' then
                Original += '.';
            Original += Segment;
            if (Position >= FirstChecked) and TryGetStepNo(Segment, Number) then
                Found := true;
        end;
        if not Found then
            exit;
        SeenKey := StrSubstNo(SeenSyntaxTok, Original);
        if Seen.Contains(SeenKey) then
            exit;
        Seen.Add(SeenKey);
        Verify.AddFinding(Findings, Verify.WarningSeverity(), Step."Step No.", 'UnresolvableReference',
            StrSubstNo(UnresolvableMsg, Step."Step No.", Original), UnresolvableNextStepTxt, Step.Disabled);
    end;

    local procedure CheckStepReference(Step: Record "Playbook Step ori"; ReferencedStepNo: Integer; var Seen: List of [Text]; var Findings: JsonArray)
    var
        ReferencedStep: Record "Playbook Step ori";
        Verify: Codeunit "Playbook Verify ori";
        SeenKey: Text;
    begin
        SeenKey := StrSubstNo(SeenStepTok, Format(ReferencedStepNo, 0, 9));
        if Seen.Contains(SeenKey) then
            exit;
        Seen.Add(SeenKey);

        ReferencedStep.SetLoadFields("Step No.");
        if not ReferencedStep.Get(Step."Playbook Code", ReferencedStepNo) then begin
            Verify.AddFinding(Findings, Verify.ErrorSeverity(), Step."Step No.", 'StepReferenceNotFound',
                StrSubstNo(StepNotFoundMsg, Step."Step No.", ReferencedStepNo), StepNotFoundNextStepTxt, Step.Disabled);
            exit;
        end;
        if ReferencedStepNo >= Step."Step No." then
            Verify.AddFinding(Findings, Verify.ErrorSeverity(), Step."Step No.", 'StepReferenceNotEarlier',
                StrSubstNo(StepNotEarlierMsg, Step."Step No.", ReferencedStepNo), StepNotEarlierNextStepTxt, Step.Disabled);
    end;

    /// <summary>
    /// @N.field reads what step N stored in the workspace. A single step stores only what its Result Log Paths name,
    /// at N.field; a forEach step stores them per iteration, at N.iteration.field, plus the element at _item.
    /// </summary>
    local procedure CheckStepField(Step: Record "Playbook Step ori"; ReferencedStepNo: Integer; Segments: List of [Text]; var Seen: List of [Text]; var Findings: JsonArray)
    var
        ReferencedStep: Record "Playbook Step ori";
        QuestionVerify: Codeunit "Playbook Question Verify ori";
        FieldName: Text;
        IterationNo: Integer;
    begin
        if Segments.Count() < 2 then
            exit;
        if not GetStoringStep(Step, ReferencedStepNo, ReferencedStep) then
            exit;
        if ReferencedStep."Step Kind" = ReferencedStep."Step Kind"::WaitForConfirmation then begin
            QuestionVerify.CheckReference(Step, ReferencedStepNo, Segments, Seen, Findings);
            exit;
        end;

        if StripIndex(Segments.Get(2)).ToLower() = 'first' then
            if CheckFirstReference(Step, ReferencedStep, Segments, Seen, Findings) then
                exit;

        if ReferencedStep.IsForEach() then begin
            // Only an explicit iteration (@30.0.street) is judged here; @30.@_iter.street is judged in CheckIterField.
            if (Segments.Count() < 3) or not TryGetStepNo(Segments.Get(2), IterationNo) then
                exit;
            FieldName := Segments.Get(3);
        end else
            FieldName := Segments.Get(2);
        CheckStoredField(Step, ReferencedStep, FieldName, Seen, Findings);
    end;

    /// <summary>
    /// @N.first (#558) exists only for a step with Stop At First Success, and only as first.item or first.response.
    /// Returns false when the reference is an ordinary stored field named first.
    /// </summary>
    local procedure CheckFirstReference(Step: Record "Playbook Step ori"; ReferencedStep: Record "Playbook Step ori"; Segments: List of [Text]; var Seen: List of [Text]; var Findings: JsonArray): Boolean
    var
        Verify: Codeunit "Playbook Verify ori";
        Stored: Dictionary of [Text, Text];
        SeenKey: Text;
        Part: Text;
    begin
        if ReferencedStep.StopsAtFirstSuccess() then begin
            if Segments.Count() >= 3 then
                Part := StripIndex(Segments.Get(3));
            if Part in ['item', 'response'] then
                exit(true);
        end else begin
            GetStoredFieldNames(ReferencedStep, Stored);
            if Stored.ContainsKey('first') then
                exit(false);
        end;
        SeenKey := StrSubstNo(SeenFieldTok, Format(ReferencedStep."Step No.", 0, 9), 'first');
        if Seen.Contains(SeenKey) then
            exit(true);
        Seen.Add(SeenKey);
        Verify.AddFinding(Findings, Verify.ErrorSeverity(), Step."Step No.", 'FirstReferenceNotAvailable',
            StrSubstNo(FirstNotAvailableMsg, Step."Step No.", ReferencedStep."Step No."),
            StrSubstNo(FirstNotAvailableNextTxt, ReferencedStep."Step No."), Step.Disabled);
        exit(true);
    end;

    local procedure CheckIterField(Step: Record "Playbook Step ori"; OwnerStepNo: Integer; Segments: List of [Text]; var Seen: List of [Text]; var Findings: JsonArray)
    var
        OwnerStep: Record "Playbook Step ori";
    begin
        if Segments.Count() < 2 then
            exit;
        if not GetStoringStep(Step, OwnerStepNo, OwnerStep) then
            exit;
        if not OwnerStep.IsForEach() then
            exit;
        CheckStoredField(Step, OwnerStep, Segments.Get(2), Seen, Findings);
    end;

    /// <summary>
    /// The step a reference reads from, when its stored fields can be judged: it exists, comes before the reading
    /// step, is enabled and is not paged (a paged step stores per page).
    /// </summary>
    local procedure GetStoringStep(Step: Record "Playbook Step ori"; StepNo: Integer; var StoringStep: Record "Playbook Step ori"): Boolean
    begin
        if StepNo >= Step."Step No." then
            exit(false);
        StoringStep.SetLoadFields("Step No.", "Iterate Array Path", "Result Log Paths", Disabled, Paged, "Stop At First Success", "Step Type", "Step Kind");
        if not StoringStep.Get(Step."Playbook Code", StepNo) then
            exit(false);
        exit(not StoringStep.Disabled and not StoringStep.Paged);
    end;

    local procedure CheckStoredField(Step: Record "Playbook Step ori"; StoringStep: Record "Playbook Step ori"; RawFieldName: Text; var Seen: List of [Text]; var Findings: JsonArray)
    var
        Verify: Codeunit "Playbook Verify ori";
        Stored: Dictionary of [Text, Text];
        FieldName: Text;
        SeenKey: Text;
        StoredText: Text;
        Name: Text;
    begin
        FieldName := StripIndex(RawFieldName);
        if FieldName = '' then
            exit;
        GetStoredFieldNames(StoringStep, Stored);
        if Stored.ContainsKey(FieldName.ToLower()) then
            exit;

        SeenKey := StrSubstNo(SeenFieldTok, Format(StoringStep."Step No.", 0, 9), FieldName.ToLower());
        if Seen.Contains(SeenKey) then
            exit;
        Seen.Add(SeenKey);

        foreach Name in Stored.Values() do
            if (Name.ToLower() <> '_item') then begin
                if StoredText <> '' then
                    StoredText += ', ';
                StoredText += Name;
            end;
        if StoredText = '' then
            StoredText := NothingTxt;
        Verify.AddFinding(Findings, Verify.ErrorSeverity(), Step."Step No.", 'UnknownFieldReference',
            StrSubstNo(UnknownStepFieldMsg, Step."Step No.", StoringStep."Step No.", FieldName, StoredText),
            StrSubstNo(UnknownStepFieldNextStepTxt, StoringStep."Step No.", FieldName), Step.Disabled);
    end;

    /// <summary>
    /// The first segment of every target of the Result Log Paths of a step, plus _item for a forEach step.
    /// Keys are lower case for matching; values retain the original spelling for diagnostics.
    /// A mapping source>target stores at target; a mapping without an arrow stores at the path with dots as underscores.
    /// </summary>
    local procedure GetStoredFieldNames(StoringStep: Record "Playbook Step ori"; var Stored: Dictionary of [Text, Text])
    var
        Mapping: Text;
        Target: Text;
        ArrowPos: Integer;
    begin
        Clear(Stored);
        foreach Mapping in StoringStep."Result Log Paths".Split(',') do begin
            Mapping := Mapping.Trim();
            if Mapping <> '' then begin
                ArrowPos := Mapping.IndexOf('>');
                if ArrowPos > 0 then
                    Target := CopyStr(Mapping, ArrowPos + 1).Trim().Split('.').Get(1)
                else
                    Target := Mapping.Replace('.', '_');
                Target := StripIndex(Target);
                if (Target <> '') and not Stored.ContainsKey(Target.ToLower()) then
                    Stored.Add(Target.ToLower(), Target);
            end;
        end;
        if StoringStep.IsForEach() and not Stored.ContainsKey('_item') then
            Stored.Add('_item', '_item');
    end;

    /// <summary>
    /// @_current.fields.X in a forEach step whose source reads a table with Data.Records.Get: X must be the JSON name
    /// of a field of that table. A table or a source that cannot be determined is not judged.
    /// </summary>
    local procedure CheckCurrentField(Step: Record "Playbook Step ori"; Segments: List of [Text]; var Seen: List of [Text]; var Findings: JsonArray)
    var
        SourceStep: Record "Playbook Step ori";
        Verify: Codeunit "Playbook Verify ori";
        Lookup: Codeunit "Playbook Verify Lookup ori";
        FieldNames: Dictionary of [Text, Boolean];
        PrimaryKeyNames: List of [Text];
        SourceTemplate: JsonObject;
        Token: JsonToken;
        TableName: Text;
        ResolvedTableName: Text;
        FieldName: Text;
        SeenKey: Text;
    begin
        // AL evaluates both sides of "or": the count is tested alone, before a segment is read.
        if Segments.Count() < 3 then
            exit;
        if (Segments.Get(2).ToLower() <> 'fields') or not Step.IsForEach() then
            exit;
        if Step."Iterate Array Path".Trim() <> 'result' then
            exit;
        if Step."Iterate Source Step No." >= Step."Step No." then
            exit;
        SourceStep.SetLoadFields("Step No.", "Message Type");
        if not SourceStep.Get(Step."Playbook Code", Step."Iterate Source Step No.") then
            exit;
        if Verify.GetTypeName(SourceStep."Message Type") <> 'Data.Records.Get' then
            exit;
        if not SourceTemplate.ReadFrom(SourceStep.GetRequestTemplate()) then
            exit;
        if not (SourceTemplate.Get('tableName', Token) or SourceTemplate.Get('subject', Token)) then
            exit;
        if not Token.IsValue() then
            exit;
        TableName := Token.AsValue().AsText();
        if (TableName = '') or TableName.Contains('@') then
            exit;

        FieldName := StripIndex(Segments.Get(3));
        if FieldName = '' then
            exit;
        if not Lookup.TryGetFieldNames(TableName, FieldNames, ResolvedTableName) then
            exit;
        if FieldNames.ContainsKey(FieldName.ToLower()) then begin
            if not Lookup.TryGetPrimaryKeyNames(TableName, PrimaryKeyNames) then
                exit;
            if not PrimaryKeyNames.Contains(FieldName.ToLower()) then
                exit;
            SeenKey := StrSubstNo(SeenCurrentTok, FieldName.ToLower());
            if Seen.Contains(SeenKey) then
                exit;
            Seen.Add(SeenKey);
            Verify.AddFinding(Findings, Verify.WarningSeverity(), Step."Step No.", 'UnknownFieldReference',
                StrSubstNo(PrimaryKeyFieldMsg, Step."Step No.", FieldName, ResolvedTableName),
                StrSubstNo(PrimaryKeyFieldNextStepTxt, FieldName), Step.Disabled);
            exit;
        end;

        SeenKey := StrSubstNo(SeenCurrentTok, FieldName.ToLower());
        if Seen.Contains(SeenKey) then
            exit;
        Seen.Add(SeenKey);
        Verify.AddFinding(Findings, Verify.ErrorSeverity(), Step."Step No.", 'UnknownFieldReference',
            StrSubstNo(UnknownCurrentFieldMsg, Step."Step No.", FieldName, ResolvedTableName),
            StrSubstNo(UnknownCurrentFieldNextStepTxt, ResolvedTableName), Step.Disabled);
    end;

    /// <summary>
    /// For an @_iter reference that follows "@N." returns N: the step whose same-iteration data is read.
    /// </summary>
    local procedure TryGetIterOwner(Value: Text; AtPos: Integer; var OwnerStepNo: Integer): Boolean
    var
        DigitsEnd: Integer;
        Index: Integer;
    begin
        if AtPos < 4 then
            exit(false);
        if Value[AtPos - 1] <> '.' then
            exit(false);
        DigitsEnd := AtPos - 2;
        Index := DigitsEnd;
        // AL evaluates both sides of "and" and "or", so Value[Index] is read only after Index >= 1 is known.
        while Index >= 1 do begin
            if (Value[Index] < '0') or (Value[Index] > '9') then
                break;
            Index -= 1;
        end;
        if (Index = DigitsEnd) or (Index < 1) then
            exit(false);
        if Value[Index] <> '@' then
            exit(false);
        exit(TryGetStepNo(CopyStr(Value, Index + 1, DigitsEnd - Index), OwnerStepNo));
    end;

    local procedure TryGetStepNo(Candidate: Text; var StepNo: Integer): Boolean
    var
        Ch: Char;
        Index: Integer;
    begin
        if (Candidate = '') or (StrLen(Candidate) > 9) then
            exit(false);
        for Index := 1 to StrLen(Candidate) do begin
            Ch := Candidate[Index];
            if (Ch < '0') or (Ch > '9') then
                exit(false);
        end;
        exit(Evaluate(StepNo, Candidate));
    end;

    local procedure PathEnd(Value: Text; AtPos: Integer): Integer
    var
        RefEnd: Integer;
    begin
        RefEnd := AtPos + 1;
        while (RefEnd <= StrLen(Value)) and IsPathChar(Value[RefEnd]) do
            RefEnd += 1;
        // A path never ends with a dot: a trailing dot is sentence punctuation (the resolver does the same).
        while (RefEnd > AtPos + 1) and (Value[RefEnd - 1] = '.') do
            RefEnd -= 1;
        exit(RefEnd);
    end;

    local procedure IsPathChar(Ch: Char): Boolean
    begin
        exit(IsLetterOrDigit(Ch) or (Ch in ['.', '_', '[', ']']));
    end;

    local procedure IsLetterOrDigit(Ch: Char): Boolean
    begin
        exit(((Ch >= 'a') and (Ch <= 'z')) or ((Ch >= 'A') and (Ch <= 'Z')) or ((Ch >= '0') and (Ch <= '9')));
    end;

    local procedure StripIndex(Segment: Text): Text
    var
        BracketPos: Integer;
    begin
        BracketPos := Segment.IndexOf('[');
        if BracketPos = 0 then
            exit(Segment);
        exit(CopyStr(Segment, 1, BracketPos - 1));
    end;

    var
        AskDataConditionMsg: Label 'Ask step %1 has a Success or Error condition on data but no responseSchema. A structured verdict requires a response schema.', Comment = '%1 = step no, is-IS=Ask-skref %1 hefur árangurs- eða villuskilyrði á data en ekkert responseSchema. Skipulögð niðurstaða krefst svarskema.';
        AskDataConditionNextStepTxt: Label 'Add responseSchema to the Ask request and test schemaValid as well as the verdict field.', Comment = 'is-IS=Bættu responseSchema við Ask-beiðnina og prófaðu schemaValid ásamt niðurstöðureitnum.';
        AskTraceDiscardedMsg: Label 'Ask step %1 requests a trace that Orchestrator removes before storing or using the response. The trace cannot be used in the playbook.', Comment = '%1 = step no, is-IS=Ask-skref %1 biður um rakningu sem Orchestrator fjarlægir áður en svarið er geymt eða notað. Rakninguna er ekki hægt að nota í keðjunni.';
        AskTraceDiscardedNextStepTxt: Label 'Remove includeTrace from the Ask request. Use answer, data and the counts in the playbook instead.', Comment = 'is-IS=Fjarlægðu includeTrace úr Ask-beiðninni. Notaðu answer, data og talningarnar í keðjunni í staðinn.';
        UnknownConditionPathMsg: Label 'Step %1 has a Success condition on %2, but the response of %3 declares no such field (declared: %4). The condition never finds the value, so the step fails on every run.', Comment = '%1 = step no, %2 = condition path, %3 = message type, %4 = declared response fields, is-IS=Skref %1 hefur árangursskilyrði á %2, en svar %3 skilgreinir engan slíkan reit (skilgreindir: %4). Skilyrðið finnur gildið aldrei, svo skrefið mistekst í hverri keyrslu.';
        UnknownConditionPathNextStepTxt: Label 'Change the condition path %1 to a field the response declares; read the response chapter of the message type contract.', Comment = '%1 = condition path, is-IS=Breyttu slóð skilyrðisins %1 í reit sem svarið skilgreinir; lestu svarkafla samningslýsingar skilaboðategundarinnar.';
        SeenStepTok: Label 'step|%1', Locked = true;
        SeenFieldTok: Label 'field|%1|%2', Locked = true;
        SeenCurrentTok: Label 'current|%1', Locked = true;
        SeenOutsideTok: Label 'outside|%1', Locked = true;
        SeenSyntaxTok: Label 'syntax|%1', Locked = true;
        PreviewWithoutMaxMsg: Label 'Step %1 sends "expectedCount": "@preview" but has no Max Count. Every run refuses the step with ConfirmationRequired and nothing is executed.', Comment = '%1 = step no, is-IS=Skref %1 sendir "expectedCount": "@preview" en hefur engan hámarksfjölda. Hver keyrsla hafnar skrefinu með ConfirmationRequired og ekkert er keyrt.';
        PreviewWithoutMaxNextStepTxt: Label 'Set Max Count on the step to the most the playbook may confirm without a person, or send a fixed expectedCount instead.', Comment = 'is-IS=Settu hámarksfjölda á skrefið, mest það sem keðjan má staðfesta án aðkomu manns, eða sendu fastan expectedCount í staðinn.';
        MaxWithoutPreviewMsg: Label 'Step %1 has Max Count %2 but its request does not send "expectedCount": "@preview", so the cap is never applied.', Comment = '%1 = step no, %2 = Max Count, is-IS=Skref %1 hefur hámarksfjölda %2 en beiðnin sendir ekki "expectedCount": "@preview", svo hámarkið er aldrei notað.';
        MaxWithoutPreviewNextStepTxt: Label 'Send "expectedCount": "@preview" in the request template so the cap bounds the confirmation, or clear Max Count.', Comment = 'is-IS=Sendu "expectedCount": "@preview" í beiðnisniðmátinu svo hámarkið afmarki staðfestinguna, eða hreinsaðu hámarksfjölda.';
        IrreversibleMsg: Label 'Step %1 calls %2, which is irreversible, without expectedCount in its request, and Bifrost Setup requires confirmation for irreversible messages. Every run answers ConfirmationRequired and the step fails.', Comment = '%1 = step no, %2 = message type, is-IS=Skref %1 kallar á %2, sem er óafturkræft, án expectedCount í beiðninni, og Bifröst-uppsetning krefst staðfestingar fyrir óafturkræf skilaboð. Hver keyrsla svarar ConfirmationRequired og skrefið mistekst.';
        IrreversibleNextStepTxt: Label 'Send "expectedCount": "@preview" in the request template and set Max Count on the step, so a run confirms the previewed count up to that cap. Send a fixed number only when the call always affects the same number; it is the number the message type counts, for example lines in the reconciliation.', Comment = 'is-IS=Sendu "expectedCount": "@preview" í beiðnisniðmátinu og settu hámarksfjölda á skrefið, svo keyrsla staðfesti forskoðaðan fjölda upp að því hámarki. Sendu fasta tölu aðeins þegar kallið hefur alltaf áhrif á sama fjölda; það er fjöldinn sem skilaboðategundin telur, til dæmis línur í afstemmingunni.';
        CurrentOutsideMsg: Label 'Step %1 reads @%2, but the step does not iterate (no Iterate Array Path), so there is no current item. The step fails before its message is sent. The run log shows a Failed step and names the unresolved reference.', Comment = '%1 = step no, %2 = reference, is-IS=Skref %1 les @%2, en skrefið ítrar ekki (engin ítrunarslóð fylkis), svo það er enginn núverandi hlutur. Skrefið mistekst áður en skilaboð þess eru send. Keyrsluskráin sýnir skrefið sem Mistókst og tilgreinir tilvísunina sem ekki tókst að leysa.';
        FirstNotAvailableMsg: Label 'Step %1 refers to @%2.first, which only a step with Stop At First Success has, as @%2.first.item and @%2.first.response. The step fails before its message is sent.', Comment = '%1 = step no, %2 = referenced step no, is-IS=Skref %1 vísar í @%2.first, sem aðeins skref með Hætta við fyrsta árangur hefur, sem @%2.first.item og @%2.first.response. Skrefið mistekst áður en skilaboð þess eru send.';
        FirstNotAvailableNextTxt: Label 'Turn on Stop At First Success on step %1 and use first.item or first.response, or correct the reference.', Comment = '%1 = referenced step no, is-IS=Kveiktu á Hætta við fyrsta árangur í skrefi %1 og notaðu first.item eða first.response, eða leiðréttu tilvísunina.';
        CurrentOutsideNextStepTxt: Label 'Set Iterate Source Step No. and Iterate Array Path on the step so it runs once per item, or read the value from a numbered step (@N.path) instead of @_current.', Comment = 'is-IS=Stilltu Upprunaskref ítrunar og Ítrunarslóð fylkis á skrefinu svo það keyri einu sinni fyrir hvern hlut, eða lestu gildið úr númeruðu skrefi (@N.slóð) í stað @_current.';
        IteratePathMsg: Label 'Step %1 iterates %2 from step %3, but the response of %4 declares no such field (declared: %5). The step finds no array and does nothing.', Comment = '%1 = step no, %2 = iterate array path, %3 = source step no, %4 = source message type, %5 = declared response fields, is-IS=Skref %1 ítrar %2 úr skrefi %3, en svar %4 skilgreinir engan slíkan reit (skilgreindir: %5). Skrefið finnur ekkert fylki og gerir ekkert.';
        IteratePathNextStepTxt: Label 'Change Iterate Array Path %1 to a field of the source response that holds the array; read the response chapter of the source message type contract.', Comment = '%1 = iterate array path, is-IS=Breyttu Ítrunarslóð fylkis %1 í reit í svari upprunaskrefsins sem geymir fylkið; lestu svarkafla samningslýsingar skilaboðategundar upprunaskrefsins.';
        AskStopReasonMsg: Label 'Ask step %1 has Success conditions but none on stopReason. An answer cut short (stopReason maxToolCalls or maxTokens) still answers status Success with no warnings, so the step passes on an incomplete answer.', Comment = '%1 = step no, is-IS=Ask-skref %1 hefur árangursskilyrði en ekkert á stopReason. Svar sem var stytt (stopReason maxToolCalls eða maxTokens) svarar samt status Success án viðvarana, svo skrefið stenst á ófullkomnu svari.';
        AskStopReasonNextStepTxt: Label 'Add the Success condition stopReason Equals completed beside status Equals Success, in the same group.', Comment = 'is-IS=Bættu árangursskilyrðinu stopReason Equals completed við hlið status Equals Success, í sama hópi.';
        UnknownKeyReadMsg: Label 'Step %1 sends the key %3 to %2, which does not declare it. A read type ignores the key and answers with a warning, so the step reads something other than you meant (for example the table is missing).', Comment = '%1 = step no, %2 = message type, %3 = key, is-IS=Skref %1 sendir lykilinn %3 til %2, sem tilgreinir hann ekki. Lestrartegund hunsar lykilinn og svarar með viðvörun, svo skrefið les eitthvað annað en þú ætlaðir (til dæmis vantar töfluna).';
        UnknownKeyMsg: Label 'Step %1 sends the key %3 to %2, which does not declare it. A type that changes data refuses unknown keys at run time (UnknownParameter) and the step fails.', Comment = '%1 = step no, %2 = message type, %3 = key, is-IS=Skref %1 sendir lykilinn %3 til %2, sem tilgreinir hann ekki. Tegund sem breytir gögnum hafnar óþekktum lyklum í keyrslu (UnknownParameter) og skrefið mistekst.';
        UnknownKeyNextStepTxt: Label 'Remove %1 or rename it to a declared parameter. The type declares: %2.', Comment = '%1 = key, %2 = declared parameters, is-IS=Fjarlægðu %1 eða endurnefndu það í tilgreinda færibreytu. Tegundin tilgreinir: %2.';
        UnresolvableMsg: Label 'Step %1 reads @%2, but a list position is written name[0], not name.0, so the reference never matches. The step fails before its message is sent with an unresolved reference.', Comment = '%1 = step no, %2 = reference, is-IS=Skref %1 les @%2, en staða í lista er skrifuð nafn[0], ekki nafn.0, svo tilvísunin samsvarar aldrei. Skrefið mistekst áður en skilaboðin eru send með óleystri tilvísun.';
        UnresolvableNextStepTxt: Label 'Write the position in brackets on the field, for example @20.result[0].id instead of @20.result.0.id.', Comment = 'is-IS=Skrifaðu stöðuna í hornklofum á reitnum, til dæmis @20.result[0].id í stað @20.result.0.id.';
        TemplateNotJsonMsg: Label 'The request template of step %1 is not a valid JSON object. The engine does not fail on it: it sends an empty request {} to the message type.', Comment = '%1 = step no, is-IS=Beiðnisniðmát skrefs %1 er ekki gildur JSON-hlutur. Vélin stoppar ekki á því: hún sendir tóma beiðni {} til skilaboðategundarinnar.';
        TemplateNotJsonNextStepTxt: Label 'Fix the template: it must be one JSON object, with every string in double quotes and no comma after the last item. Set it again as base64 of the corrected JSON.', Comment = 'is-IS=Lagaðu sniðmátið: það verður að vera einn JSON-hlutur, með alla strengi innan tvöfaldra gæsalappa og án kommu á eftir síðasta atriði. Settu það aftur sem base64 af leiðrétta JSON-textanum.';
        StepNotFoundMsg: Label 'Step %1 refers to step %2 (@%2...), which does not exist in this playbook. The step fails before its message is sent. The run log shows a Failed step and names the unresolved reference.', Comment = '%1 = step no, %2 = referenced step no, is-IS=Skref %1 vísar í skref %2 (@%2...), sem er ekki til í þessari keðju. Skrefið mistekst áður en skilaboð þess eru send. Keyrsluskráin sýnir skrefið sem Mistókst og tilgreinir tilvísunina sem ekki tókst að leysa.';
        StepNotFoundNextStepTxt: Label 'Correct the step number in the reference, or add the missing step.', Comment = 'is-IS=Leiðréttu skrefsnúmerið í tilvísuninni, eða bættu við skrefinu sem vantar.';
        StepNotEarlierMsg: Label 'Step %1 refers to step %2 (@%2...), which does not run before it, so its result does not exist yet when this step builds its request. The step fails before its message is sent. The run log shows a Failed step and names the unresolved reference.', Comment = '%1 = step no, %2 = referenced step no, is-IS=Skref %1 vísar í skref %2 (@%2...), sem keyrir ekki á undan því, svo niðurstaða þess er ekki til þegar þetta skref býr til beiðni sína. Skrefið mistekst áður en skilaboð þess eru send. Keyrsluskráin sýnir skrefið sem Mistókst og tilgreinir tilvísunina sem ekki tókst að leysa.';
        StepNotEarlierNextStepTxt: Label 'Refer only to steps with a lower number, or renumber the steps so that the step you read from comes first.', Comment = 'is-IS=Vísaðu aðeins í skref með lægra númer, eða endurnúmeraðu skrefin þannig að skrefið sem þú lest úr komi fyrst.';
        RoleNotFoundMsg: Label 'Step %1 calls %2 with roleCode %3, but this company has no language model with that code. Every call would answer RecordNotFound.', Comment = '%1 = step no, %2 = message type, %3 = role code, is-IS=Skref %1 kallar á %2 með roleCode %3, en þetta fyrirtæki hefur ekkert mállíkan með þeim kóða. Hvert kall myndi svara RecordNotFound.';
        RoleNotFoundNextStepTxt: Label 'List the codes with Data.Records.Get on table "Bifrost Language Model ori", then use one of them, or leave roleCode out to use the default language model.', Comment = 'is-IS=Sæktu kóðana með Data.Records.Get á töfluna "Bifrost Language Model ori" og notaðu einn þeirra, eða slepptu roleCode til að nota sjálfgefið mállíkan.';
        UnknownStepFieldMsg: Label 'Step %1 reads @%2.%3, but step %2 stores no field %3 in the workspace (its Result Log Paths store: %4). The step fails before its message is sent. The run log shows a Failed step and names the unresolved reference.', Comment = '%1 = step no, %2 = storing step no, %3 = field name, %4 = the stored fields, is-IS=Skref %1 les @%2.%3, en skref %2 geymir ekkert %3 í vinnusvæðinu (Niðurstöðuskráningarslóðir þess geyma: %4). Skrefið mistekst áður en skilaboð þess eru send. Keyrsluskráin sýnir skrefið sem Mistókst og tilgreinir tilvísunina sem ekki tókst að leysa.';
        UnknownStepFieldNextStepTxt: Label 'Add the field to Result Log Paths on step %1 (for example result>%2), or correct the name in the reference.', Comment = '%1 = storing step no, %2 = field name, is-IS=Bættu reitnum við Niðurstöðuskráningarslóðir í skrefi %1 (til dæmis result>%2), eða leiðréttu heitið í tilvísuninni.';
        UnknownCurrentFieldMsg: Label 'Step %1 reads @_current.fields.%2, but table %3 has no field with that name. The step fails before its message is sent. The run log shows a Failed step and names the unresolved reference.', Comment = '%1 = step no, %2 = field name, %3 = table name, is-IS=Skref %1 les @_current.fields.%2, en taflan %3 hefur engan reit með því nafni. Skrefið mistekst áður en skilaboð þess eru send. Keyrsluskráin sýnir skrefið sem Mistókst og tilgreinir tilvísunina sem ekki tókst að leysa.';
        UnknownCurrentFieldNextStepTxt: Label 'A field name in an answer has no spaces and no punctuation except _ (for example No_ for No.). Call Help.Fields.Get on table %1 to list the fields.', Comment = '%1 = table name, is-IS=Reitaheiti í svari hefur engin bil og engin greinarmerki nema _ (til dæmis No_ fyrir No.). Kallaðu á Help.Fields.Get á töfluna %1 til að sjá reitina.';
        PrimaryKeyFieldMsg: Label 'Step %1 reads @_current.fields.%2, but %2 is a primary-key field of table %3 and is returned under primaryKey, not fields.', Comment = '%1 = step no, %2 = JSON field name, %3 = table name, is-IS=Skref %1 les @_current.fields.%2, en %2 er aðallykilsreitur í töflunni %3 og er skilað undir primaryKey, ekki fields.';
        PrimaryKeyFieldNextStepTxt: Label 'Use @_current.primaryKey.%1 and inspect the source answer before running the playbook.', Comment = '%1 = JSON field name, is-IS=Notaðu @_current.primaryKey.%1 og skoðaðu upprunasvarið áður en keðjan er keyrð.';
        StringReferenceMsg: Label 'Step %1 passes %4, a string-producing reference, to parameter %2, which requires a JSON %3.', Comment = '%1 = step no, %2 = parameter, %3 = object or array, %4 = reference, is-IS=Skref %1 sendir %4, tilvísun sem skilar texta, í færibreytuna %2 sem krefst JSON af gerðinni %3.';
        StringReferenceNextStepTxt: Label 'Add a Transform step with Parse JSON before this step, then reference its parsed object or array instead of the original text.', Comment = 'is-IS=Bættu við umbreytingarskrefi með Þátta JSON á undan þessu skrefi og vísaðu svo í þáttaðan hlut eða fylki þess í stað upprunalega textans.';
        NothingTxt: Label 'nothing', Comment = 'is-IS=ekkert';
}
