namespace Origo.Bifrost.Orchestrator.Test;

/// <summary>Synthetic typed target fixture with one field per Parse target type (#352). Integer Value starts at 7 to show the default stays.</summary>
table 96480 "Test Copy Parse Target ori"
{
    DataClassification = SystemMetadata;
    fields
    {
        field(1; Code; Code[20]) { }
        field(2; "Integer Value"; Integer) { InitValue = 7; }
        field(3; "BigInteger Value"; BigInteger) { }
        field(4; "Decimal Value"; Decimal) { }
        field(5; "Date Value"; Date) { }
        field(6; "Time Value"; Time) { }
        field(7; "DateTime Value"; DateTime) { }
        field(8; "Boolean Value"; Boolean) { }
        field(9; "Guid Value"; Guid) { }
        field(10; "Duration Value"; Duration) { }
        field(11; "Text Value"; Text[50]) { }
    }
    keys { key(PK; Code) { Clustered = true; } }
}
