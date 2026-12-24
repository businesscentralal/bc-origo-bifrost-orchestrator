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
    var
        Samples: List of [Text];
        Sample: Text;
        Sorted: Text;
        ExistingLine: Integer;
        PendingLine: Integer;
        Stored: Integer;
    begin
        if LineNo <= 0 then
            exit;
        PendingLine := LineNo;
        if "Sample Lines" <> '' then
            Samples := "Sample Lines".Split(',');
        foreach Sample in Samples do begin
            Evaluate(ExistingLine, Sample, 9);
            if ExistingLine = LineNo then
                exit;
            if (PendingLine > 0) and (PendingLine < ExistingLine) then begin
                AppendSample(Sorted, Stored, PendingLine);
                PendingLine := 0;
            end;
            AppendSample(Sorted, Stored, ExistingLine);
        end;
        if PendingLine > 0 then
            AppendSample(Sorted, Stored, PendingLine);
        "Sample Lines" := CopyStr(Sorted, 1, MaxStrLen("Sample Lines"));
        "Sample Count" := Stored;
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
