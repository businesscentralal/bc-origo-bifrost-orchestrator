namespace Origo.Bifrost.Orchestrator;

/// <summary>Request-scoped scalar parameters. Only names cross refusal boundaries; values stay in session memory.</summary>
codeunit 10035494 "Copy Parameters ori"
{
    Access = Internal;
    SingleInstance = true;

    var
        Common: Codeunit "Copy Msg Common ori";
        Buffer: RecordRef;
        Values: JsonObject;
        FailureName: Text;
        FailureCode: Text;

    /// <summary>Clears previous request values before reading the next request.</summary>
    internal procedure Reset()
    begin
        Clear(Values);
        Clear(FailureName);
        Clear(FailureCode);
        if Buffer.Number <> 0 then
            Buffer.Close();
    end;

    /// <summary>Loads names case-insensitively and checks used names and scalar shape before any source write.</summary>
    internal procedure Load(Request: JsonObject; MappingId: Guid)
    var
        Rule: Record "Copy Field Rule ori";
        Supplied: JsonToken;
        Value: JsonToken;
        Names: List of [Text];
        Name: Text;
        Used: List of [Text];
    begin
        Reset();
        Rule.SetLoadFields("Value Source", "Parameter Name");
        Rule.SetRange("Mapping ID", MappingId);
        Rule.SetRange("Value Source", Rule."Value Source"::Parameter);
        if Rule.FindSet() then
            repeat
                if not Used.Contains(LowerCase(Rule."Parameter Name")) then
                    Used.Add(LowerCase(Rule."Parameter Name"));
            until Rule.Next() = 0;
        if Request.Get('parameters', Supplied) then begin
            if not Supplied.IsObject() then
                Refuse('ParameterType', 'parameters');
            Names := Supplied.AsObject().Keys();
            foreach Name in Names do begin
                if not IsIdentifier(Name) or not Used.Contains(LowerCase(Name)) or Values.Contains(LowerCase(Name)) then
                    Refuse('ParameterUnknown', Name);
                Supplied.AsObject().Get(Name, Value);
                if not Value.IsValue() then
                    Refuse('ParameterType', Name);
                if Value.AsValue().IsNull() or Value.AsValue().IsUndefined() then
                    Refuse('ParameterType', Name);
                Values.Add(LowerCase(Name), Value);
            end;
        end;
        if Rule.FindSet() then
            repeat
                if not Values.Contains(LowerCase(Rule."Parameter Name")) then
                    Refuse('ParameterMissing', Rule."Parameter Name");
            until Rule.Next() = 0;
    end;

    /// <summary>Exercises each supplied parameter through the normal transform and temporary assignment before any write, even for an empty source.</summary>
    internal procedure ValidateAssignments(MappingId: Guid)
    var
        Mapping: Record "Copy Table Mapping ori";
        Rule: Record "Copy Field Rule ori";
        Check: Codeunit "Copy Mapping Check ori";
        Target: RecordRef;
        TargetField: FieldRef;
        Source: FieldRef;
    begin
        Mapping.Get(MappingId);
        Target.Open(Mapping."Destination Table ID", true);
        Target.Init();
        Rule.SetRange("Mapping ID", MappingId);
        Rule.SetRange("Value Source", Rule."Value Source"::Parameter);
        if Rule.FindSet() then
            repeat
                TargetField := Target.Field(Rule."Destination Field ID");
                Source := SourceField(Rule, TargetField);
                if Rule.Transform = Rule.Transform::Parse then
                    Check.ApplyParse(Rule, Source, TargetField)
                else
                    Check.ApplyRule(Rule, Source, TargetField);
                Disarm();
            until Rule.Next() = 0;
        Target.Close();
    end;

    /// <summary>Checks an identifier without inspecting or disclosing its value.</summary>
    internal procedure IsIdentifier(Name: Text): Boolean
    var
        Index: Integer;
    begin
        if (StrLen(Name) < 1) or (StrLen(Name) > 100) then
            exit(false);
        for Index := 1 to StrLen(Name) do
            if not (Name[Index] in ['a' .. 'z', 'A' .. 'Z', '0' .. '9', '_']) then
                exit(false);
        exit(true);
    end;

    /// <summary>Returns a typed temporary field for the existing transform and assignment path.</summary>
    internal procedure SourceField(Rule: Record "Copy Field Rule ori"; Target: FieldRef): FieldRef
    var
        Result: FieldRef;
        Value: JsonToken;
        Written: Text;
        TextValue: Text;
        DateValue: Date;
        DecimalValue: Decimal;
        IntegerValue: Integer;
        FieldNo: Integer;
        StringValue: Boolean;
    begin
        if not Values.Get(LowerCase(Rule."Parameter Name"), Value) then
            Refuse('ParameterMissing', Rule."Parameter Name");
        Arm(Rule."Parameter Name");
        Value.WriteTo(Written);
        StringValue := Written.StartsWith('"');
        if Buffer.Number <> 0 then
            Buffer.Close();
        Buffer.Open(Database::"Copy Column Buffer ori", true);
        Buffer.Init();
        FieldNo := 2;
        if (Rule.Transform = Rule.Transform::Copy) and not (Target.Type in [FieldType::Text, FieldType::Code]) then
            case Target.Type of
                FieldType::Integer:
                    begin
                        if StringValue or not Evaluate(DecimalValue, Written, 9) or (DecimalValue <> Round(DecimalValue, 1)) then
                            Refuse('ParameterType', Rule."Parameter Name");
                        IntegerValue := DecimalValue;
                        FieldNo := 6;
                    end;
                FieldType::Decimal:
                    begin
                        if StringValue or not Evaluate(DecimalValue, Written, 9) then
                            Refuse('ParameterType', Rule."Parameter Name");
                        FieldNo := 5;
                    end;
                FieldType::Boolean:
                    begin
                        if not (Written in ['true', 'false']) then
                            Refuse('ParameterType', Rule."Parameter Name");
                        FieldNo := 7;
                    end;
                FieldType::Date:
                    begin
                        if not StringValue then
                            Refuse('ParameterType', Rule."Parameter Name");
                        if StrLen(Value.AsValue().AsText()) <> 10 then
                            Refuse('ParameterType', Rule."Parameter Name");
                        if not Evaluate(DateValue, Value.AsValue().AsText(), 9) then
                            Refuse('ParameterType', Rule."Parameter Name");
                        if Format(DateValue, 0, 9) <> Value.AsValue().AsText() then
                            Refuse('ParameterType', Rule."Parameter Name");
                        FieldNo := 8;
                    end;
                else
                    Refuse('ParameterType', Rule."Parameter Name");
            end
        else
            if StringValue then begin
                TextValue := Value.AsValue().AsText();
                if (StrLen(TextValue) > 2048) or ((Rule.Transform = Rule.Transform::Copy) and (StrLen(TextValue) > Target.Length)) then
                    Refuse('ParameterType', Rule."Parameter Name");
            end else begin
                if Rule.Transform in [Rule.Transform::Copy, Rule.Transform::Parse] then
                    Refuse('ParameterType', Rule."Parameter Name");
                // ValueMap/BCRule retain scalar types. Parse requires text; other
                // text-only transforms also validate the typed source normally.
                if Written in ['true', 'false'] then
                    FieldNo := 7
                else begin
                    if not Evaluate(DecimalValue, Written, 9) then
                        Refuse('ParameterType', Rule."Parameter Name");
                    FieldNo := 5;
                end;
            end;
        Result := Buffer.Field(FieldNo);
        case FieldNo of
            2: Result.Value := TextValue;
            5: Result.Value := DecimalValue;
            6: Result.Value := IntegerValue;
            7: Result.Value := Written = 'true';
            8: Result.Value := DateValue;
        end;
        exit(Result);
    end;

    /// <summary>Supplies only metadata for save-time transform checks; runtime values are checked by SourceField.</summary>
    internal procedure MetadataField(Rule: Record "Copy Field Rule ori"; Target: FieldRef; var Metadata: RecordRef): FieldRef
    var
        FieldNo: Integer;
    begin
        Metadata.Open(Database::"Copy Column Buffer ori", true);
        FieldNo := 2;
        if Rule.Transform = Rule.Transform::Copy then
            case Target.Type of
                FieldType::Integer: FieldNo := 6;
                FieldType::Decimal: FieldNo := 5;
                FieldType::Boolean: FieldNo := 7;
                FieldType::Date: FieldNo := 8;
            end;
        exit(Metadata.Field(FieldNo));
    end;

    /// <summary>Marks conversion/transform failures so the boundary reports ParameterType and the name only.</summary>
    internal procedure Arm(Name: Text)
    begin
        FailureName := Name;
        FailureCode := 'ParameterType';
    end;

    /// <summary>Clears the marker after a parameter passed its normal assignment path.</summary>
    internal procedure Disarm()
    begin
        FailureName := '';
        FailureCode := '';
    end;

    /// <summary>Reads the latest value-free parameter failure.</summary>
    internal procedure GetFailure(var Name: Text): Text
    begin
        Name := FailureName;
        exit(FailureCode);
    end;

    local procedure Refuse(Code: Text; Name: Text)
    begin
        FailureName := Name;
        FailureCode := Code;
        Common.RaiseCode(Code, Name);
    end;
}
