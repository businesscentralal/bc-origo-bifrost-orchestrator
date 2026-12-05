namespace Origo.Bifrost.Orchestrator.Test;

using Microsoft.Sales.Customer;

/// <summary>Metadata-only target fixture for the eight card-token mapping rules.</summary>
table 96475 "Test Copy Author Target ori"
{
    DataClassification = CustomerContent;
    fields
    {
        field(1; ID; Guid) { }
        field(2; Provider; Code[20]) { }
        field(3; "Customer No."; Code[20]) { TableRelation = Customer."No."; }
        field(4; Token; Text[100]) { }
        field(5; "Expiry Month"; Text[2]) { }
        field(6; "Expiry Year"; Text[4]) { }
        field(7; Status; Option) { OptionMembers = Active,Blocked; }
        field(8; "Registration Source"; Code[20]) { }
        field(9; "Short Code"; Code[10]) { }
    }
    keys { key(PK; ID) { Clustered = true; } }
}
