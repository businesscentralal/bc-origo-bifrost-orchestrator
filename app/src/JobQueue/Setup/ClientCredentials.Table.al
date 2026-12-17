namespace Origo.Bifrost.Orchestrator;

/// <summary>
/// Retired: names the OAuth 2.0 client credentials pairs that the removed Scheduler API Client used. The record only
/// carries the code and the description. The upgrade clears the stored values and empties the table (#350).
/// </summary>
table 10035538 "Client Credentials ori"
{
    Extensible = false;
    Caption = 'Client Credentials', Comment = 'is-IS=Auðkenni biðlara';
    DataClassification = SystemMetadata;
    ObsoleteState = Pending;
    ObsoleteReason = 'The Client Credentials feature is removed with the Orchestrator API pages (#331); scheduling runs in-process.';
    ObsoleteTag = '28.0.9.0';

    fields
    {
        field(10; Code; Code[50])
        {
            Caption = 'Code', Comment = 'is-IS=Kóði';
            DataClassification = SystemMetadata;
            NotBlank = true;
        }
        field(20; Description; Text[250])
        {
            Caption = 'Description', Comment = 'is-IS=Lýsing';
            DataClassification = SystemMetadata;
        }
    }

    keys
    {
        key(PK; Code)
        {
            Clustered = true;
        }
    }
}
