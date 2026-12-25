namespace Origo.Bifrost.Orchestrator.Test;

/// <summary>Isolated #353 target fixture for Data Exchange Line sources; contains synthetic test data only.</summary>
table 96479 "Copy Exch Target ori"
{
    DataClassification = CustomerContent;
    fields
    {
        field(1; "Code"; Code[20]) { }
        field(2; "Parent Code"; Code[20]) { }
        field(3; "Text 1"; Text[100]) { }
        field(4; "Text 2"; Text[100]) { }
        field(5; "Long Text"; Text[1024])
        {
            trigger OnValidate()
            begin
                if "Long Text" = 'X410_VALIDATE_SENTINEL' then
                    Error("Long Text");
            end;
        }
        field(6; Payload; Blob) { }
        field(7; Amount; Decimal) { }
    }
    keys { key(PK; "Code") { Clustered = true; } }

    trigger OnInsert()
    begin
        if "Text 1" = 'X357_TARGET_SENTINEL' then
            Error("Text 1");
    end;
}
