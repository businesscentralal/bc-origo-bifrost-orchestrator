namespace Origo.Bifrost.Orchestrator.Test;

/// <summary>Isolated #283 marker target fixture; contains synthetic test data only.</summary>
table 96401 "Copy Marker Target ori"
{
    DataClassification = CustomerContent;
    fields
    {
        field(1; "No."; Integer)
        {
            AutoIncrement = true;
        }
        field(2; Value; Text[100])
        {
            trigger OnValidate()
            begin
                if Value.StartsWith('ZX-LEAK-VALIDATE') then
                    Error('Validation rejected %1', Value);
                Validated := true;
            end;

        }
        field(3; Amount; Decimal)
        {
        }
        field(4; "Parent No."; Integer)
        {
            TableRelation = "Copy Marker Target ori"."No.";
        }

        field(13; Picture; Media)
        {
        }
        field(10; Validated; Boolean)
        {
        }
        field(11; "Insert Marker"; Integer)
        {
        }
        field(12; "Modify Marker"; Integer)
        {
        }
    }
    keys
    {
        key(PK; "No.")
        {
            Clustered = true;
        }
    }

    trigger OnInsert()
    begin
        if Value = 'ZX-KILL355' then
            Sleep(60000);
        if Value.StartsWith('ZX-LEAK-TRIGGER') then
            Error('Insert rejected %1', Value);
        "Insert Marker" += 1;
    end;

    trigger OnModify()
    begin
        if Value.StartsWith('ZX-LEAK-TRIGGER') then
            Error('Modify rejected %1', Value);
        "Modify Marker" += 1;
    end;
}
