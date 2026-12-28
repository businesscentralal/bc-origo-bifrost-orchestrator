namespace Origo.Bifrost.Orchestrator;

/// <summary>An empty capability table: read permission on it opens the stored content of every playbook run (#533).</summary>
table 10035108 "Playbook Log Read Right ori"
{
    Access = Internal;
    Extensible = false;
    DataClassification = SystemMetadata;
    Caption = 'Run Content Read Right', Comment = 'is-IS=Heimild til að lesa innihald keyrslna';
    fields
    {
        field(1; ID; Integer) { Caption = 'ID', Locked = true; }
    }
    keys
    {
        key(PK; ID) { Clustered = true; }
    }
}
