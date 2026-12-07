namespace Origo.Bifrost.Orchestrator.Test;

/// <summary>Empty run-table metadata fixture proving the published run-name restriction before the engine ships.</summary>
table 96477 "Copy Table Run Issue ori"
{
    DataClassification = SystemMetadata;
    fields
    {
        field(1; ID; Integer) { }
    }
    keys
    {
        key(PK; ID) { Clustered = true; }
    }
}
