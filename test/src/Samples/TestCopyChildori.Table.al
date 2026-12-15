namespace Origo.Bifrost.Orchestrator.Test;

/// <summary>Owned scratch records for copy-plan acceptance; never customer data.</summary>
table 96464 "Test Copy Child ori"
{
    DataClassification = CustomerContent;
    fields
    {
        field(1; Code; Code[20]) { }
        field(2; Description; Text[100]) { }
        field(3; Amount; Decimal) { }
    }
    keys { key(PK; Code) { Clustered = true; } }

    trigger OnModify()
    begin
        if Description = 'ZX-LEAK-348-FAIL' then
            Error('Synthetic validation rejected %1: %2', Code, Description);
    end;
}
