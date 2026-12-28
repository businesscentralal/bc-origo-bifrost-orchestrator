namespace Origo.Bifrost.Orchestrator;

/// <summary>An empty capability table used to check the separately assignable rejection right.</summary>
table 10035106 "Playbook Reject Right ori"
{
    Access = Internal;
    Extensible = false;
    DataClassification = CustomerContent;
    Caption = 'Reject Run Right', Comment = 'is-IS=Heimild til að hafna keyrslu';
    fields
    {
        field(1; ID; Integer) { Caption = 'ID', Locked = true; }
    }
    keys
    {
        key(PK; ID) { Clustered = true; }
    }
}
