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
        field(5; "Number"; Decimal)
        {
            Caption = 'Number', Comment = 'is-IS=Tala';
            ToolTip = 'Specifies a temporary numeric parameter.', Comment = 'is-IS=Tilgreinir tölugildi tímabundins viðfangs.';
        }
        field(6; "Whole Number"; Integer)
        {
            Caption = 'Whole Number', Comment = 'is-IS=Heiltala';
            ToolTip = 'Specifies a temporary integer parameter.', Comment = 'is-IS=Tilgreinir heiltölu tímabundins viðfangs.';
        }
        field(7; "Boolean Value"; Boolean)
        {
            Caption = 'Boolean Value', Comment = 'is-IS=Rökgildi';
            ToolTip = 'Specifies a temporary boolean parameter.', Comment = 'is-IS=Tilgreinir rökgildi tímabundins viðfangs.';
        }
        field(8; "Date Value"; Date)
        {
            Caption = 'Date Value', Comment = 'is-IS=Dagsetning';
            ToolTip = 'Specifies a temporary ISO date parameter.', Comment = 'is-IS=Tilgreinir ISO dagsetningu tímabundins viðfangs.';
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
