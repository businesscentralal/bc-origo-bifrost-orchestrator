namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;
using System.IO;

/// <summary>#410: evaluates and verifies the routes of a router mapping. Values are compared in memory and never echoed.</summary>
codeunit 10035496 "Copy Route Mgt ori"
{
    Access = Internal;

    /// <summary>True when the mapping has at least one route and is therefore a pure router.</summary>
    /// <param name="MappingId">The mapping.</param>
    /// <returns>True for a router.</returns>
    procedure HasRoutes(MappingId: Guid): Boolean
    var
        Route: Record "Copy Mapping Route ori";
    begin
        Route.SetRange("Router Mapping ID", MappingId);
        exit(not Route.IsEmpty());
    end;

    /// <summary>Deletes the routes of a router mapping that is being deleted; refuses when a route still targets the mapping.</summary>
    /// <param name="MappingId">The mapping being deleted.</param>
    procedure DeleteRoutesOf(MappingId: Guid)
    var
        Route: Record "Copy Mapping Route ori";
        RouteTarget: Record "Copy Mapping Route Target ori";
    begin
        Route.SetRange("Router Mapping ID", MappingId);
        Route.DeleteAll(true);
        RouteTarget.SetRange("Target Mapping ID", MappingId);
        if not RouteTarget.IsEmpty() then
            Error(DeleteRouteTargetErr);
    end;

    /// <summary>Returns the numbers of every route whose conditions all hold for the row's raw column values.</summary>
    /// <param name="RouterId">The router mapping.</param>
    /// <param name="Columns">The pivoted columns of the current line.</param>
    /// <param name="Matched">Receives the matching route numbers in order.</param>
    procedure MatchRoutes(RouterId: Guid; var Columns: Record "Copy Column Buffer ori" temporary; var Matched: List of [Integer])
    var
        Route: Record "Copy Mapping Route ori";
    begin
        Clear(Matched);
        Route.SetLoadFields("Route No.");
        Route.SetRange("Router Mapping ID", RouterId);
        if Route.FindSet() then
            repeat
                if RouteHolds(RouterId, Route."Route No.", Columns) then
                    Matched.Add(Route."Route No.");
            until Route.Next() = 0;
    end;

    /// <summary>Returns the target mapping ids of a route in Sequence order.</summary>
    /// <param name="RouterId">The router mapping.</param>
    /// <param name="RouteNo">The route.</param>
    /// <param name="Targets">Receives the target mapping ids.</param>
    procedure TargetsOf(RouterId: Guid; RouteNo: Integer; var Targets: List of [Guid])
    var
        Target: Record "Copy Mapping Route Target ori";
    begin
        Clear(Targets);
        Target.SetRange("Router Mapping ID", RouterId);
        Target.SetRange("Route No.", RouteNo);
        if Target.FindSet() then
            repeat
                Targets.Add(Target."Target Mapping ID");
            until Target.Next() = 0;
    end;

    /// <summary>Why the mapping cannot be a target of the router, or an empty text when it is eligible.</summary>
    /// <param name="Router">The router mapping.</param>
    /// <param name="TargetId">The target mapping id.</param>
    /// <returns>The reason, or an empty text.</returns>
    procedure TargetProblem(Router: Record "Copy Table Mapping ori"; TargetId: Guid): Text
    var
        Target: Record "Copy Table Mapping ori";
    begin
        if not Target.Get(TargetId) then
            exit(TargetMissingTxt);
        if (Target."Source Kind" <> Target."Source Kind"::"Data Exchange Line") or (Target."Data Exch. Def Code" <> Router."Data Exch. Def Code") or
            (Target."Data Exch. Line Def Code" <> Router."Data Exch. Line Def Code")
        then
            exit(StrSubstNo(TargetDefTxt, Target.Code));
        if not Target.Atomic then
            exit(StrSubstNo(TargetAtomicTxt, Target.Code));
        if Target."Delete Source After Copy" then
            exit(StrSubstNo(TargetDeleteTxt, Target.Code));
        if Target.Blocked then
            exit(StrSubstNo(TargetBlockedTxt, Target.Code));
        if HasRoutes(Target.ID) then
            exit(StrSubstNo(TargetNestedTxt, Target.Code));
        if (Target."Parent Source Table ID" <> 0) or Target."Has Children" then
            exit(StrSubstNo(TargetParentTxt, Target.Code));
        exit('');
    end;

    /// <summary>Returns the static findings of a router: code and message, separated by a vertical bar.</summary>
    /// <param name="Router">The router mapping.</param>
    /// <param name="Findings">Receives CopyRouteTargetInvalid and CopyRouteOverlap findings.</param>
    procedure VerifyRouter(Router: Record "Copy Table Mapping ori"; var Findings: List of [Text])
    var
        Route: Record "Copy Mapping Route ori";
        Target: Record "Copy Mapping Route Target ori";
        Rule: Record "Copy Field Rule ori";
        Signatures: Dictionary of [Integer, Text];
        RouteNos: List of [Integer];
        RouteNo: Integer;
        Other: Integer;
        Problem: Text;
        Pos: Integer;
    begin
        Clear(Findings);
        if Router."Source Kind" <> Router."Source Kind"::"Data Exchange Line" then
            Findings.Add(CopyStr(TargetInvalidCodeTok + '|' + RouterSourceTxt, 1, 1000));
        Rule.SetRange("Mapping ID", Router.ID);
        if not Rule.IsEmpty() then
            Findings.Add(TargetInvalidCodeTok + '|' + RouterRulesTxt);
        Route.SetRange("Router Mapping ID", Router.ID);
        if Route.FindSet() then
            repeat
                RouteNos.Add(Route."Route No.");
                Signatures.Add(Route."Route No.", Signature(Router.ID, Route."Route No."));
            until Route.Next() = 0;
        foreach RouteNo in RouteNos do begin
            Target.SetRange("Router Mapping ID", Router.ID);
            Target.SetRange("Route No.", RouteNo);
            if Target.IsEmpty() then
                Findings.Add(StrSubstNo(NoTargetTxt, TargetInvalidCodeTok, RouteNo))
            else begin
                Target.FindSet();
                repeat
                    Problem := TargetProblem(Router, Target."Target Mapping ID");
                    if Problem <> '' then
                        Findings.Add(StrSubstNo(RouteProblemTxt, TargetInvalidCodeTok, RouteNo, Problem));
                until Target.Next() = 0;
            end;
            Problem := LookupProblem(Router.ID, RouteNo);
            if Problem <> '' then
                Findings.Add(StrSubstNo(RouteProblemTxt, TargetInvalidCodeTok, RouteNo, Problem));
        end;
        if RouteNos.Count() > 1 then
            foreach RouteNo in RouteNos do begin
                if Signatures.Get(RouteNo) = '' then
                    Findings.Add(StrSubstNo(CatchAllTxt, OverlapCodeTok, RouteNo));
                Pos := RouteNos.IndexOf(RouteNo);
                for Other := Pos + 1 to RouteNos.Count() do
                    if (Signatures.Get(RouteNo) <> '') and (Signatures.Get(RouteNo) = Signatures.Get(RouteNos.Get(Other))) then
                        Findings.Add(StrSubstNo(SameConditionsTxt, OverlapCodeTok, RouteNo, RouteNos.Get(Other)));
            end;
    end;

    /// <summary>The table ids that route lookups read; they count toward the router's restriction class.</summary>
    /// <param name="RouterId">The router mapping.</param>
    /// <param name="Tables">Receives the distinct lookup table ids.</param>
    procedure LookupTables(RouterId: Guid; var Tables: List of [Integer])
    var
        Condition: Record "Copy Mapping Route Cond ori";
    begin
        Clear(Tables);
        Condition.SetRange("Router Mapping ID", RouterId);
        Condition.SetFilter("Lookup Table ID", '<>0');
        if Condition.FindSet() then
            repeat
                if not Tables.Contains(Condition."Lookup Table ID") then
                    Tables.Add(Condition."Lookup Table ID");
            until Condition.Next() = 0;
    end;

    /// <summary>#410 AC5: the route chosen per line, as {line, outcome, route, targets} or {line, outcome, routes}. The row id is the line number; imported values are never echoed. Writes nothing.</summary>
    /// <param name="Router">The router mapping.</param>
    /// <param name="EntryNo">The Data Exch. entry the preview reads.</param>
    /// <param name="MaxLines">The most lines reported.</param>
    /// <param name="Truncated">True when more lines exist than were reported.</param>
    /// <returns>The routing array.</returns>
    procedure PreviewRouting(Router: Record "Copy Table Mapping ori"; EntryNo: Integer; MaxLines: Integer; var Truncated: Boolean) Result: JsonArray
    var
        DataExchField: Record "Data Exch. Field";
        TempColumns: Record "Copy Column Buffer ori" temporary;
        LineNo: Integer;
        HasLine: Boolean;
        Reported: Integer;
    begin
        LineNo := 0;
        Reported := 0;
        DataExchField.SetRange("Data Exch. No.", EntryNo);
        DataExchField.SetRange("Data Exch. Line Def Code", Router."Data Exch. Line Def Code");
        DataExchField.SetFilter("Column No.", '>0');
        DataExchField.SetCurrentKey("Data Exch. No.", "Line No.", "Column No.");
        if DataExchField.FindSet() then
            repeat
                if HasLine and (DataExchField."Line No." <> LineNo) then begin
                    if Reported >= MaxLines then begin
                        Truncated := true;
                        exit;
                    end;
                    Result.Add(RoutingItem(Router.ID, LineNo, TempColumns));
                    Reported += 1;
                    TempColumns.Reset();
                    TempColumns.DeleteAll();
                end;
                LineNo := DataExchField."Line No.";
                HasLine := true;
                TempColumns.Init();
                TempColumns."Column No." := DataExchField."Column No.";
                TempColumns.Value := CopyStr(DataExchField.GetValue(), 1, MaxStrLen(TempColumns.Value));
                if not TempColumns.Insert() then
                    TempColumns.Modify();
            until DataExchField.Next() = 0;
        if HasLine then
            if Reported >= MaxLines then
                Truncated := true
            else
                Result.Add(RoutingItem(Router.ID, LineNo, TempColumns));
    end;

    local procedure RoutingItem(RouterId: Guid; LineNo: Integer; var Columns: Record "Copy Column Buffer ori" temporary) Item: JsonObject
    var
        Target: Record "Copy Table Mapping ori";
        Matched: List of [Integer];
        Targets: List of [Guid];
        TargetCodes: JsonArray;
        RouteNos: JsonArray;
        TargetId: Guid;
        RouteNo: Integer;
    begin
        MatchRoutes(RouterId, Columns, Matched);
        Item.Add('line', LineNo);
        if Matched.Count() = 1 then begin
            Item.Add('outcome', 'matched');
            Item.Add('route', Matched.Get(1));
            TargetsOf(RouterId, Matched.Get(1), Targets);
            foreach TargetId in Targets do
                if Target.Get(TargetId) then
                    TargetCodes.Add(Target.Code);
            Item.Add('targets', TargetCodes);
            exit;
        end;
        if Matched.Count() = 0 then
            Item.Add('outcome', 'unmatched')
        else
            Item.Add('outcome', 'ambiguous');
        foreach RouteNo in Matched do
            RouteNos.Add(RouteNo);
        Item.Add('routes', RouteNos);
    end;

    local procedure Signature(RouterId: Guid; RouteNo: Integer): Text
    var
        Condition: Record "Copy Mapping Route Cond ori";
        Parts: List of [Text];
        Part: Text;
        Result: Text;
        I: Integer;
        J: Integer;
    begin
        Condition.SetRange("Router Mapping ID", RouterId);
        Condition.SetRange("Route No.", RouteNo);
        if Condition.FindSet() then
            repeat
                Parts.Add(Format(Condition."Rule Type".AsInteger()) + '/' + Format(Condition."Column No.") + '/' + Format(Condition."Lookup Table ID") + '/' +
                    Format(Condition."Lookup Field ID") + '/' + Format(Condition.Operator.AsInteger()) + '/' + Condition."Compare Value" + '/' + Condition."Lookup Table View");
            until Condition.Next() = 0;
        for I := 1 to Parts.Count() do
            for J := I + 1 to Parts.Count() do
                if Parts.Get(J) < Parts.Get(I) then begin
                    Part := Parts.Get(I);
                    Parts.Set(I, Parts.Get(J));
                    Parts.Set(J, Part);
                end;
        foreach Part in Parts do
            Result += Part + ';';
        exit(Result);
    end;

    local procedure RouteHolds(RouterId: Guid; RouteNo: Integer; var Columns: Record "Copy Column Buffer ori" temporary): Boolean
    var
        Condition: Record "Copy Mapping Route Cond ori";
    begin
        Condition.SetRange("Router Mapping ID", RouterId);
        Condition.SetRange("Route No.", RouteNo);
        if Condition.FindSet() then
            repeat
                if not ConditionHolds(Condition, ColumnValue(Columns, Condition."Column No.")) then
                    exit(false);
            until Condition.Next() = 0;
        exit(true);
    end;

    local procedure ColumnValue(var Columns: Record "Copy Column Buffer ori" temporary; ColumnNo: Integer): Text
    begin
        if Columns.Get(ColumnNo) then
            exit(Columns.Value);
        exit('');
    end;

    local procedure ConditionHolds(Condition: Record "Copy Mapping Route Cond ori"; Value: Text): Boolean
    begin
        case Condition."Rule Type" of
            Condition."Rule Type"::LookupExists:
                exit(LookupFinds(Condition, Value));
            Condition."Rule Type"::LookupNotExists:
                exit(not LookupFinds(Condition, Value));
            Condition."Rule Type"::FieldValue:
                case Condition.Operator of
                    Condition.Operator::Equals:
                        exit(Value = Condition."Compare Value");
                    Condition.Operator::NotEquals:
                        exit(Value <> Condition."Compare Value");
                    Condition.Operator::IsBlank:
                        exit(Value = '');
                end;
        end;
        exit(false);
    end;

    /// <summary>A blank value never exists. The run and Preview check the read permission first; any other read error is not caught and fails the run.</summary>
    local procedure LookupFinds(Condition: Record "Copy Mapping Route Cond ori"; Value: Text): Boolean
    var
        Lookup: RecordRef;
        LookupField: FieldRef;
        Found: Boolean;
    begin
        if Value = '' then
            exit(false);
        Lookup.Open(Condition."Lookup Table ID");
        if not ApplyLookupView(Lookup, Condition."Lookup Table View") then
            Error(LookupViewErr, Condition."Route No.");
        // Its own filter group: a view that filters the lookup field narrows the value filter instead of being replaced by it.
        Lookup.FilterGroup(2);
        LookupField := Lookup.Field(Condition."Lookup Field ID");
        if SetExactRange(LookupField, Value) then
            Found := not Lookup.IsEmpty();
        Lookup.Close();
        exit(Found);
    end;

    /// <summary>The raw value is a constant, never a filter expression: wildcards, ranges and operators are literal characters. False when the value cannot be a value of the field.</summary>
    local procedure SetExactRange(var LookupField: FieldRef; Value: Text): Boolean
    var
        BigIntegerValue: BigInteger;
        BooleanValue: Boolean;
        DateValue: Date;
        DecimalValue: Decimal;
        GuidValue: Guid;
        IntegerValue: Integer;
    begin
        case LookupField.Type() of
            FieldType::Code, FieldType::Text:
                begin
                    if StrLen(Value) > LookupField.Length() then
                        exit(false);
                    LookupField.SetRange(Value);
                end;
            FieldType::Integer:
                begin
                    if not Evaluate(IntegerValue, Value, 9) then
                        exit(false);
                    LookupField.SetRange(IntegerValue);
                end;
            FieldType::BigInteger:
                begin
                    if not Evaluate(BigIntegerValue, Value, 9) then
                        exit(false);
                    LookupField.SetRange(BigIntegerValue);
                end;
            FieldType::Decimal:
                begin
                    if not Evaluate(DecimalValue, Value, 9) then
                        exit(false);
                    LookupField.SetRange(DecimalValue);
                end;
            FieldType::Date:
                begin
                    if not Evaluate(DateValue, Value, 9) then
                        exit(false);
                    LookupField.SetRange(DateValue);
                end;
            FieldType::Boolean:
                begin
                    if not Evaluate(BooleanValue, Value, 9) then
                        exit(false);
                    LookupField.SetRange(BooleanValue);
                end;
            FieldType::Guid:
                begin
                    if not Evaluate(GuidValue, Value) then
                        exit(false);
                    LookupField.SetRange(GuidValue);
                end;
            else
                exit(false);
        end;
        exit(true);
    end;

    local procedure ApplyLookupView(var Lookup: RecordRef; View: Text): Boolean
    var
        TempArgument: Record "Message Argument ori" temporary;
        Request: JsonObject;
    begin
        if View = '' then
            exit(true);
        Request.Add('tableView', View);
        exit(TempArgument.ApplyTableView(Request, Lookup));
    end;

    /// <summary>Why a lookup condition of the router cannot be evaluated, or an empty text. The lookup field may not be read-protected and a view may not filter a read-protected field, because the chosen route would reveal it.</summary>
    /// <param name="RouterId">The router mapping.</param>
    /// <param name="RouteNo">The route.</param>
    /// <returns>The reason, or an empty text.</returns>
    procedure LookupProblem(RouterId: Guid; RouteNo: Integer): Text
    var
        Condition: Record "Copy Mapping Route Cond ori";
        MappingCheck: Codeunit "Copy Mapping Check ori";
        Lookup: RecordRef;
        ViewField: FieldRef;
        Index: Integer;
    begin
        Condition.SetRange("Router Mapping ID", RouterId);
        Condition.SetRange("Route No.", RouteNo);
        Condition.SetFilter("Lookup Table ID", '<>0');
        if Condition.FindSet() then
            repeat
                Lookup.Open(Condition."Lookup Table ID");
                if not Lookup.FieldExist(Condition."Lookup Field ID") then
                    exit(LookupFieldTxt);
                if not (Lookup.Field(Condition."Lookup Field ID").Type() in
                    [FieldType::Code, FieldType::Text, FieldType::Integer, FieldType::BigInteger, FieldType::Decimal, FieldType::Date, FieldType::Boolean, FieldType::Guid])
                then
                    exit(LookupFieldTxt);
                // The chosen route would reveal whether a value exists in the field, so a read-protected lookup field is refused like a protected view filter.
                if MappingCheck.IsSensitiveField(Lookup.Number(), Condition."Lookup Field ID") then
                    exit(LookupRestrictedTxt);
                if not ApplyLookupView(Lookup, Condition."Lookup Table View") then
                    exit(LookupViewTxt);
                for Index := 1 to Lookup.FieldCount() do begin
                    ViewField := Lookup.FieldIndex(Index);
                    if ViewField.GetFilter() <> '' then
                        if MappingCheck.IsSensitive(Lookup.Number(), ViewField.Number()) or MappingCheck.IsSensitiveField(Lookup.Number(), ViewField.Number()) then
                            exit(LookupViewTxt);
                end;
                Lookup.Close();
            until Condition.Next() = 0;
        exit('');
    end;

    var
        TargetInvalidCodeTok: Label 'CopyRouteTargetInvalid', Locked = true;
        OverlapCodeTok: Label 'CopyRouteOverlap', Locked = true;
        DeleteRouteTargetErr: Label 'The mapping is a target of a route. Remove it from the route first.', Comment = 'is-IS=Vörpunin er skotmark leiðar. Fjarlægðu hana af leiðinni fyrst.';
        LookupViewErr: Label 'The lookup table view of route %1 is not valid.', Comment = '%1 = route no., is-IS=Töfluyfirlit uppflettingar á leið %1 er ekki gilt.';
        LookupFieldTxt: Label 'The lookup field does not exist or its type cannot be looked up.', Comment = 'is-IS=Uppflettireiturinn er ekki til eða ekki er hægt að fletta upp eftir gerð hans.';
        LookupRestrictedTxt: Label 'The lookup field is read-protected.', Comment = 'is-IS=Uppflettireiturinn er lesvarinn.';
        LookupViewTxt: Label 'The lookup table view is not valid or filters a read-protected field.', Comment = 'is-IS=Töfluyfirlit uppflettingar er ekki gilt eða síar á lesvarinn reit.';
        TargetMissingTxt: Label 'A route target mapping does not exist.', Comment = 'is-IS=Skotmarksvörpun leiðar er ekki til.';
        TargetDefTxt: Label 'Target mapping %1 is not a Data Exchange Line mapping of the same Data Exch. Def and Line Def as the router.', Comment = '%1 = mapping code, is-IS=Skotmarksvörpun %1 er ekki vörpun með uppruna Lína gagnaskipta og sama kóða gagnaskiptaskilgreiningar og línuskilgreiningar og leiðarvörpunin.';
        TargetAtomicTxt: Label 'Target mapping %1 is not atomic.', Comment = '%1 = mapping code, is-IS=Skotmarksvörpun %1 er ekki allt eða ekkert.';
        TargetDeleteTxt: Label 'Target mapping %1 deletes its source after copy.', Comment = '%1 = mapping code, is-IS=Skotmarksvörpun %1 eyðir upprunanum eftir afritun.';
        TargetBlockedTxt: Label 'Target mapping %1 is blocked.', Comment = '%1 = mapping code, is-IS=Skotmarksvörpun %1 er lokuð.';
        TargetNestedTxt: Label 'Target mapping %1 has routes of its own; routes do not nest.', Comment = '%1 = mapping code, is-IS=Skotmarksvörpun %1 hefur eigin leiðir; leiðir hreiðrast ekki.';
        TargetParentTxt: Label 'Target mapping %1 is a parent or child mapping.', Comment = '%1 = mapping code, is-IS=Skotmarksvörpun %1 er foreldra- eða barnavörpun.';
        RouterSourceTxt: Label 'Routes need Source Kind Data Exchange Line.', Comment = 'is-IS=Leiðir krefjast uppruna af gerðinni Lína gagnaskipta.';
        RouterRulesTxt: Label 'A router has field rules; a router only routes and its own field rules never run. Move them to a target.', Comment = 'is-IS=Leiðarvörpun hefur reitareglur; hún beinir aðeins línum og eigin reitareglur keyra aldrei. Færðu þær á skotmark.';
        NoTargetTxt: Label '%1|Route %2 has no target mapping.', Comment = '%1 = finding code, %2 = route no., is-IS=%1|Leið %2 hefur enga skotmarksvörpun.';
        RouteProblemTxt: Label '%1|Route %2: %3', Comment = '%1 = finding code, %2 = route no., %3 = reason, is-IS=%1|Leið %2: %3';
        CatchAllTxt: Label '%1|Route %2 has no conditions and other routes exist, so it matches every row.', Comment = '%1 = finding code, %2 = route no., is-IS=%1|Leið %2 hefur engin skilyrði og aðrar leiðir eru til, svo hún passar við allar línur.';
        SameConditionsTxt: Label '%1|Routes %2 and %3 have identical conditions.', Comment = '%1 = finding code, %2 and %3 = route nos., is-IS=%1|Leiðir %2 og %3 hafa sömu skilyrði.';
}
