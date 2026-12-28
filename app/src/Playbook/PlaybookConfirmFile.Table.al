namespace Origo.Bifrost.Orchestrator;

/// <summary>Private file bytes owned by a waiting run; generic record tools must refuse this table.</summary>
table 10035105 "Playbook Confirm File ori"
{
    Access = Internal;
    Extensible = false;
    DataClassification = CustomerContent;
    Caption = 'Confirmation File', Comment = 'is-IS=Staðfestingarskrá';
    fields
    {
        field(1; "Instance ID"; Guid)
        {
            Caption = 'Instance ID', Comment = 'is-IS=Auðkenni keyrslu';
        }
        field(2; "Sequence No."; Integer)
        {
            Caption = 'Sequence No.', Comment = 'is-IS=Raðnúmer';
        }
        field(3; "Staging ID"; Guid)
        {
            Caption = 'Staging ID', Comment = 'is-IS=Auðkenni sviðsetningar';
        }
        field(10; "File Name"; Text[250])
        {
            Caption = 'File Name', Comment = 'is-IS=Skráarheiti';
        }
        field(11; "Content Type"; Text[250])
        {
            Caption = 'Content Type', Comment = 'is-IS=Efnisgerð';
        }
        field(12; "Size"; Integer)
        {
            Caption = 'Size', Comment = 'is-IS=Stærð';
        }
        field(13; "Row Count"; Integer)
        {
            Caption = 'Rows', Comment = 'is-IS=Raðir';
        }
        field(20; "Content"; Blob)
        {
            Caption = 'Content', Comment = 'is-IS=Innihald';
        }
    }
    keys
    {
        key(PK; "Instance ID", "Sequence No.") { Clustered = true; }
    }
}
