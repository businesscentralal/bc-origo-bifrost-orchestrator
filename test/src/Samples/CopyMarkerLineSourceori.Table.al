namespace Origo.Bifrost.Orchestrator.Test;

/// <summary>#283 synthetic child source for the generated parent-key tree regression.</summary>
table 96402 "Copy Marker Line Source ori"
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
