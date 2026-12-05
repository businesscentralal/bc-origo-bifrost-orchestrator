namespace Origo.Bifrost.Orchestrator.Test;

/// <summary>Metadata-only card-token authoring fixture; tests never store a real card or token.</summary>
table 96474 "Test Copy Author Source ori"
{
    DataClassification = CustomerContent;
    fields
    {
        field(1; Code; Code[20]) { }
        field(2; "Customer No."; Code[20]) { }
        field(3; VirtualCardNo; Text[100]) { }
        field(4; ExpDate; Text[6]) { }
        field(5; Blocked; Boolean) { }
        field(6; "Long Text"; Text[20]) { }
        field(7; "Short Code"; Code[10]) { }
    }
    keys { key(PK; Code) { Clustered = true; } }
}
