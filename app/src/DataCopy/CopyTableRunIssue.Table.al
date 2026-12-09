namespace Origo.Bifrost.Orchestrator;

/// <summary>Aggregate copy history; contains no source or target row identifiers or values.</summary>
table 10035548 "Copy Table Run Issue ori"
{
    Access = Internal;
    DataClassification = SystemMetadata;
    Caption = 'Copy Table Run Issue', Comment = 'is-IS=Villa í afritunarvinnslu';
    fields
    {
        field(1; "Run ID"; Guid)
        {
            Caption = 'Run ID', Comment = 'is-IS=Keyrslukenni';
        }
        field(2; "Code"; Enum "Copy Issue Code ori")
        {
            Caption = 'Code', Comment = 'is-IS=Kóði';
        }
        field(3; "Target Field No."; Integer)
        {
            Caption = 'Target Field No.', Comment = 'is-IS=Númer viðtökureits';
        }
        field(4; "Source Field No."; Integer)
        {
            Caption = 'Source Field No.', Comment = 'is-IS=Númer upprunareits';
        }
        field(5; "Count"; Integer)
        {
            Caption = 'Count', Comment = 'is-IS=Fjöldi';
        }
    }
    keys
    {
        key(PK; "Run ID", "Code", "Target Field No.", "Source Field No.")
        {
            Clustered = true;
        }
    }
}
