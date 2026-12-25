namespace Origo.Bifrost.Orchestrator.Test;

/// <summary>Issue #437: synthetic records that the record event tests insert, change, rename and delete.</summary>
table 96406 "Record Event Row ori"
{
    Caption = 'Bifrost Record Event Row', Locked = true;
    DataClassification = SystemMetadata;
    InherentEntitlements = RIMDX;
    InherentPermissions = RIMDX;

    fields
    {
        field(1; "Code"; Code[20])
        {
            Caption = 'Code', Locked = true;
        }
        field(2; Description; Text[100])
        {
            Caption = 'Description', Locked = true;
        }
        field(3; Amount; Decimal)
        {
            Caption = 'Amount', Locked = true;
        }
        field(4; Blocked; Boolean)
        {
            Caption = 'Blocked', Locked = true;
        }
        field(5; Kind; Option)
        {
            Caption = 'Kind', Locked = true;
            OptionMembers = " ",First,Second;
            OptionCaption = ' ,First,Second', Locked = true;
        }
        field(6; "No. of Rows"; Integer)
        {
            Caption = 'No. of Rows', Locked = true;
            FieldClass = FlowField;
            CalcFormula = count("Record Event Row ori");
            Editable = false;
        }
        field(7; Picture; Blob)
        {
            Caption = 'Picture', Locked = true;
        }
        field(8; "Posting Date"; Date)
        {
            Caption = 'Posting Date', Locked = true;
        }
    }

    keys
    {
        key(PK; "Code")
        {
            Clustered = true;
        }
    }
}
