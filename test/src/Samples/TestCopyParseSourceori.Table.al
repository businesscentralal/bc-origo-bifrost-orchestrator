namespace Origo.Bifrost.Orchestrator.Test;

/// <summary>Synthetic text source fixture for the Parse transform tests (#352).</summary>
table 96495 "Test Copy Parse Source ori"
{
    DataClassification = SystemMetadata;
    fields
    {
        field(1; Code; Code[20]) { }
        field(2; Amount; Text[50]) { }
        field(3; "When Text"; Text[50]) { }
        field(4; "Code Value"; Code[50]) { }
        field(5; Number; Integer) { }
    }
    keys { key(PK; Code) { Clustered = true; } }
}
