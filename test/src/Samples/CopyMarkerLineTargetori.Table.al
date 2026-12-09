namespace Origo.Bifrost.Orchestrator.Test;

/// <summary>#283 synthetic child target for the generated parent-key tree regression.</summary>
table 96403 "Copy Marker Line Target ori"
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
        }
        field(3; Amount; Decimal)
        {
        }
        field(4; "Parent No."; Integer)
        {
            TableRelation = "Copy Marker Target ori"."No.";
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
