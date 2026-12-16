namespace Origo.Bifrost.Orchestrator;

/// <summary>Engine-internal, temporary only: one pivoted Data Exch. column of the current line. Never stored in the database (#353).</summary>
table 10035550 "Copy Column Buffer ori"
{
    Access = Internal;
    TableType = Temporary;
    DataClassification = SystemMetadata;
    Caption = 'Copy Column Buffer', Comment = 'is-IS=Dálkabuffer afritunar';

    fields
    {
        field(1; "Column No."; Integer)
        {
            Caption = 'Column No.', Comment = 'is-IS=Dálkanúmer';
        }
        field(2; "Value"; Text[2048])
        {
            Caption = 'Value', Comment = 'is-IS=Gildi';
        }
        field(3; "Value Blob"; Blob)
        {
            Caption = 'Value Blob', Comment = 'is-IS=Gildi (blob)';
        }
        field(4; Overflow; Boolean)
        {
            Caption = 'Overflow', Comment = 'is-IS=Umfram lengd';
        }
    }
    keys
    {
        key(PK; "Column No.")
        {
            Clustered = true;
        }
    }
}
