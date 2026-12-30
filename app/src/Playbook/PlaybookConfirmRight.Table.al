namespace Origo.Bifrost.Orchestrator;

/// <summary>An empty capability table used to check the separately assignable right to confirm another user's run.</summary>
table 10035107 "Playbook Confirm Right ori"
{
    Access = Internal;
    Extensible = false;
    DataClassification = CustomerContent;
    Caption = 'Confirm Run Right', Comment = 'is-IS=Heimild til að staðfesta keyrslu';
    fields
    {
        field(1; ID; Integer) { Caption = 'ID', Locked = true; }
    }
    keys
    {
        key(PK; ID) { Clustered = true; }
    }
}
