namespace Origo.Bifrost.Orchestrator;

/// <summary>The rows of the page Prepared Lines (#654): the shown texts of one line, so that they can be searched and filtered.</summary>
table 10035109 "Playbook Prepared Line ori"
{
    TableType = Temporary;
    Access = Internal;
    Caption = 'Prepared Line', Comment = 'is-IS=Tilbúin lína';

    fields
    {
        field(1; "Line No."; Integer)
        {
            Caption = 'Line No.', Comment = 'is-IS=Línunr.';
            DataClassification = SystemMetadata;
        }
        field(2; "Line Key"; Text[250])
        {
            Caption = 'Line Key', Comment = 'is-IS=Lykill línu';
            DataClassification = CustomerContent;
        }
        field(3; Status; Text[30])
        {
            Caption = 'Status', Comment = 'is-IS=Staða';
            DataClassification = SystemMetadata;
        }
        field(4; Found; Boolean)
        {
            Caption = 'Found', Comment = 'is-IS=Fannst';
            DataClassification = SystemMetadata;
        }
        field(11; "Column 1"; Text[2048])
        {
            Caption = 'Column 1', Comment = 'is-IS=Dálkur 1';
            DataClassification = CustomerContent;
        }
        field(12; "Column 2"; Text[2048])
        {
            Caption = 'Column 2', Comment = 'is-IS=Dálkur 2';
            DataClassification = CustomerContent;
        }
        field(13; "Column 3"; Text[2048])
        {
            Caption = 'Column 3', Comment = 'is-IS=Dálkur 3';
            DataClassification = CustomerContent;
        }
        field(14; "Column 4"; Text[2048])
        {
            Caption = 'Column 4', Comment = 'is-IS=Dálkur 4';
            DataClassification = CustomerContent;
        }
        field(15; "Column 5"; Text[2048])
        {
            Caption = 'Column 5', Comment = 'is-IS=Dálkur 5';
            DataClassification = CustomerContent;
        }
        field(16; "Column 6"; Text[2048])
        {
            Caption = 'Column 6', Comment = 'is-IS=Dálkur 6';
            DataClassification = CustomerContent;
        }
        field(17; "Column 7"; Text[2048])
        {
            Caption = 'Column 7', Comment = 'is-IS=Dálkur 7';
            DataClassification = CustomerContent;
        }
        field(18; "Column 8"; Text[2048])
        {
            Caption = 'Column 8', Comment = 'is-IS=Dálkur 8';
            DataClassification = CustomerContent;
        }
        field(19; "Column 9"; Text[2048])
        {
            Caption = 'Column 9', Comment = 'is-IS=Dálkur 9';
            DataClassification = CustomerContent;
        }
        field(20; "Column 10"; Text[2048])
        {
            Caption = 'Column 10', Comment = 'is-IS=Dálkur 10';
            DataClassification = CustomerContent;
        }
    }

    keys
    {
        key(PK; "Line No.")
        {
            Clustered = true;
        }
    }
}
