namespace Origo.Bifrost.Orchestrator.Test;

/// <summary>Synthetic twenty-field fixture for #355 Enqueue atomic sizing; field types match Customer.</summary>
table 96405 "Atomic Measure Target ori"
{
    DataClassification = CustomerContent;
    fields
    {
        field(1; "No."; Code[20]) { }
        field(2; "Name"; Text[100]) { }
        field(3; "Search Name"; Code[100]) { }
        field(4; "Name 2"; Text[50]) { }
        field(5; "Address"; Text[100]) { }
        field(6; "Address 2"; Text[50]) { }
        field(7; "City"; Text[30]) { }
        field(8; "Contact"; Text[100]) { }
        field(9; "Phone No."; Text[30]) { }
        field(10; "Telex No."; Text[20]) { }
        field(16; "Global Dimension 1 Code"; Code[20]) { }
        field(19; "Budgeted Amount"; Decimal) { }
        field(20; "Credit Limit (LCY)"; Decimal) { }
        field(21; "Customer Posting Group"; Code[20]) { }
        field(22; "Currency Code"; Code[10]) { }
        field(23; "Customer Price Group"; Code[10]) { }
        field(24; "Language Code"; Code[10]) { }
        field(26; "Statistics Group"; Integer) { }
        field(27; "Payment Terms Code"; Code[10]) { }
        field(28; "Fin. Charge Terms Code"; Code[10]) { }
    }
    keys { key(PK; "No.") { Clustered = true; } }
}
