namespace Origo.Bifrost.Orchestrator;

/// <summary>Aggregate copy history; contains only codes, counts and bounded Data Exchange line numbers, never values.</summary>
table 10035548 "Copy Table Run Issue ori"
{
    Access = Internal;
    DataClassification = SystemMetadata;
    Caption = 'Copy Table Run Issue', Comment = 'is-IS=Villa í afritunarvinnslu';
    fields
    {
        field(1; "Run ID"; Guid)
        {
            Caption = 'Run ID', Comment = 'is-IS=Keyrslukenni';
        }
        field(2; "Code"; Enum "Copy Issue Code ori")
        {
            Caption = 'Code', Comment = 'is-IS=Kóði';
        }
        field(3; "Target Field No."; Integer)
        {
            Caption = 'Target Field No.', Comment = 'is-IS=Númer viðtökureits';
        }
        field(4; "Source Field No."; Integer)
        {
            Caption = 'Source Field No.', Comment = 'is-IS=Númer upprunareits';
        }
        field(5; "Count"; Integer)
        {
            Caption = 'Count', Comment = 'is-IS=Fjöldi';
        }
        field(6; "Sample Lines"; Text[250])
        {
            Caption = 'Sample Lines', Comment = 'is-IS=Dæmi um línunúmer';
        }
        field(7; "Sample Count"; Integer)
        {
            Caption = 'Sample Count', Comment = 'is-IS=Fjöldi línudæma';
        }
        field(8; "Data Exch. Entry No."; Integer)
        {
            Caption = 'Data Exch. Entry No.', Comment = 'is-IS=Færslunúmer gagnaskipta';
        }
        field(9; "Route Nos."; Text[250])
        {
            Caption = 'Route Nos.', Comment = 'is-IS=Leiðarnúmer';
        }
        field(10; "Target Details"; Blob)
        {
            Caption = 'Target Details', Comment = 'is-IS=Sundurliðun eftir skotmarki';
        }
    }
    keys
    {
        key(PK; "Run ID", "Code", "Target Field No.", "Source Field No.")
        {
            Clustered = true;
        }
    }

    /// <summary>Keeps the first twenty distinct known line numbers, sorted numerically; never stores cell values.</summary>
    internal procedure AddSample(LineNo: Integer)
    begin
        "Sample Lines" := CopyStr(WithSample("Sample Lines", LineNo, "Sample Count"), 1, MaxStrLen("Sample Lines"));
    end;

    local procedure WithSample(SampleLines: Text; LineNo: Integer; var Stored: Integer) Sorted: Text
    var
        Samples: List of [Text];
        Sample: Text;
        ExistingLine: Integer;
        PendingLine: Integer;
        NewCount: Integer;
    begin
        if LineNo <= 0 then
            exit(SampleLines);
        PendingLine := LineNo;
        if SampleLines <> '' then
            Samples := SampleLines.Split(',');
        foreach Sample in Samples do begin
            Evaluate(ExistingLine, Sample, 9);
            if ExistingLine = LineNo then
                exit(SampleLines);
            if (PendingLine > 0) and (PendingLine < ExistingLine) then begin
                AppendSample(Sorted, NewCount, PendingLine);
                PendingLine := 0;
            end;
            AppendSample(Sorted, NewCount, ExistingLine);
        end;
        if PendingLine > 0 then
            AppendSample(Sorted, NewCount, PendingLine);
        Stored := NewCount;
    end;

    /// <summary>#410: adds one failed line of a router run to the count and line samples of the route target that failed; an empty id is the router itself. The key has no target, so the row holds the split. Read the row before calling.</summary>
    internal procedure AddTargetDetail(TargetMappingId: Guid; LineNo: Integer)
    var
        Details: JsonObject;
        Detail: JsonObject;
        OutStr: OutStream;
        TargetKey: Text;
        DetailCount: Integer;
        Stored: Integer;
        Lines: Text;
    begin
        Details := TargetDetails();
        TargetKey := Format(TargetMappingId, 0, 4);
        if Details.Contains(TargetKey) then begin
            Detail := Details.GetObject(TargetKey);
            DetailCount := Detail.GetInteger('count');
            Lines := Detail.GetText('lines');
        end;
        Clear(Detail);
        Detail.Add('count', DetailCount + 1);
        Detail.Add('lines', WithSample(Lines, LineNo, Stored));
        if Details.Contains(TargetKey) then
            Details.Replace(TargetKey, Detail)
        else
            Details.Add(TargetKey, Detail);
        "Target Details".CreateOutStream(OutStr, TextEncoding::UTF8);
        Details.WriteTo(OutStr);
    end;

    /// <summary>#410: the stored split, {target mapping id: {count, lines}}; empty when the mapping has no routes.</summary>
    internal procedure TargetDetails() Details: JsonObject
    var
        InStr: InStream;
    begin
        CalcFields("Target Details");
        if not "Target Details".HasValue() then
            exit;
        "Target Details".CreateInStream(InStr, TextEncoding::UTF8);
        Details.ReadFrom(InStr);
    end;

    /// <summary>Keeps the distinct numbers of the routes that matched an ambiguous line.</summary>
    internal procedure AddRoutes(RouteNos: List of [Integer])
    var
        RouteNo: Integer;
        Written: Text;
    begin
        foreach RouteNo in RouteNos do begin
            Written := Format(RouteNo, 0, 9);
            if not (',' + "Route Nos." + ',').Contains(',' + Written + ',') then
                if "Route Nos." = '' then
                    "Route Nos." := CopyStr(Written, 1, MaxStrLen("Route Nos."))
                else
                    if StrLen("Route Nos.") + StrLen(Written) < MaxStrLen("Route Nos.") then
                        "Route Nos." := CopyStr("Route Nos." + ',' + Written, 1, MaxStrLen("Route Nos."));
        end;
    end;

    local procedure AppendSample(var Sorted: Text; var Stored: Integer; LineNo: Integer)
    begin
        if Stored >= 20 then
            exit;
        if Sorted <> '' then
            Sorted += ',';
        Sorted += Format(LineNo, 0, 9);
        Stored += 1;
    end;
}
