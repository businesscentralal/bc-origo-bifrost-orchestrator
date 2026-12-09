namespace Origo.Bifrost.Orchestrator.Test;

/// <summary>Isolated #283 marker source fixture; contains synthetic test data only.</summary>
table 96400 "Copy Marker Source ori"
{
    DataClassification = CustomerContent;
    fields
    {
        field(1; "No."; Integer)
        {
        }
        field(2; Value; Text[100])
        {
        }
        field(3; Amount; Decimal)
        {
        }
        field(4; "Parent No."; Integer)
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
}
