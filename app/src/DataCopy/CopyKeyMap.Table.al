namespace Origo.Bifrost.Orchestrator;

/// <summary>Internal identifiers and checkpoint; never exposed through Data.Records.</summary>
table 10035549 "Copy Key Map ori"
{
    Access = Internal;
    DataClassification = SystemMetadata;
    Caption = 'Copy Key Map', Comment = 'is-IS=Lykilvörpun afritunar';
    fields
    {
        field(1; "Mapping ID"; Guid)
        {
            Caption = 'Mapping ID', Comment = 'is-IS=Vörpunarkenni';
        }
        field(2; "Source SystemId"; Guid)
        {
            Caption = 'Source SystemId', Comment = 'is-IS=Kerfiskenni uppruna';
        }
        field(3; "Target SystemId"; Guid)
        {
            Caption = 'Target SystemId', Comment = 'is-IS=Kerfiskenni viðtakanda';
        }
        field(4; "Target Snapshot"; Blob)
        {
            Caption = 'Target Snapshot', Comment = 'is-IS=Afrit viðtakanda';
            DataClassification = CustomerContent;
        }
        field(5; "Run ID"; Guid)
        {
            Caption = 'Run ID', Comment = 'is-IS=Keyrslukenni';
        }
        field(6; "Checkpoint"; Guid)
        {
            Caption = 'Checkpoint', Comment = 'is-IS=Vinnslumark';
        }
        field(7; "Data Exch. Entry No."; Integer)
        {
            Caption = 'Data Exch. Entry No.', Comment = 'is-IS=Færslunúmer gagnaskipta';
        }
    }
    keys
    {
        key(PK; "Mapping ID", "Source SystemId")
        {
            Clustered = true;
        }
        key(Run; "Run ID")
        {
        }
        key(DataExchEntry; "Data Exch. Entry No.")
        {
        }
    }
}
