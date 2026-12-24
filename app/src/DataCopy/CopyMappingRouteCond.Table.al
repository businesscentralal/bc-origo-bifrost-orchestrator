namespace Origo.Bifrost.Orchestrator;

/// <summary>#410: one condition of a route. All conditions of a route are combined with AND; OR is another route.</summary>
table 10035553 "Copy Mapping Route Cond ori"
{
    Caption = 'Copy Mapping Route Condition', Comment = 'is-IS=Skilyrði leiðar';
    DataClassification = SystemMetadata;
    Access = Public;
    AllowInCustomizations = AsReadOnly;

    fields
    {
        field(1; "Router Mapping ID"; Guid)
        {
            Caption = 'Router Mapping ID', Comment = 'is-IS=Kenni leiðarvörpunar';
            ToolTip = 'Specifies the router mapping.', Comment = 'is-IS=Tilgreinir leiðarvörpunina.';
            TableRelation = "Copy Table Mapping ori".ID;
        }
        field(2; "Route No."; Integer)
        {
            Caption = 'Route No.', Comment = 'is-IS=Leiðarnúmer';
            ToolTip = 'Specifies the route this condition belongs to.', Comment = 'is-IS=Tilgreinir leiðina sem skilyrðið tilheyrir.';
            TableRelation = "Copy Mapping Route ori"."Route No." where("Router Mapping ID" = field("Router Mapping ID"));
        }
        field(3; "Line No."; Integer)
        {
            Caption = 'Line No.', Comment = 'is-IS=Línunúmer';
            ToolTip = 'Specifies the condition line number.', Comment = 'is-IS=Tilgreinir línunúmer skilyrðisins.';
            MinValue = 1;
        }
        field(4; "Rule Type"; Enum "Copy Route Rule Type ori")
        {
            Caption = 'Rule Type', Comment = 'is-IS=Tegund reglu';
            ToolTip = 'Specifies whether the condition looks a value up in a table or compares the value of a column.', Comment = 'is-IS=Tilgreinir hvort skilyrðið flettir gildi upp í töflu eða ber saman gildi dálks.';
        }
        field(5; "Column No."; Integer)
        {
            Caption = 'Column No.', Comment = 'is-IS=Dálkanúmer';
            ToolTip = 'Specifies the column of the imported line whose raw value the condition reads.', Comment = 'is-IS=Tilgreinir dálk innfluttu línunnar sem skilyrðið les hráa gildið úr.';
            MinValue = 1;
        }
        field(6; "Lookup Table ID"; Integer)
        {
            Caption = 'Lookup Table ID', Comment = 'is-IS=Kenni uppflettitöflu';
            ToolTip = 'Specifies the table that a lookup condition searches.', Comment = 'is-IS=Tilgreinir töfluna sem uppflettiskilyrði leitar í.';
            BlankZero = true;
        }
        field(7; "Lookup Field ID"; Integer)
        {
            Caption = 'Lookup Field ID', Comment = 'is-IS=Kenni uppflettireits';
            ToolTip = 'Specifies the field that is filtered with the column value.', Comment = 'is-IS=Tilgreinir reitinn sem er síaður með gildi dálksins.';
            BlankZero = true;
        }
        field(8; Operator; Enum "Copy Route Operator ori")
        {
            Caption = 'Operator', Comment = 'is-IS=Aðgerð';
            ToolTip = 'Specifies how a field value condition compares the column.', Comment = 'is-IS=Tilgreinir hvernig reitagildisskilyrði ber saman dálkinn.';
        }
        field(9; "Compare Value"; Text[250])
        {
            Caption = 'Compare Value', Comment = 'is-IS=Samanburðargildi';
            ToolTip = 'Specifies the constant that a field value condition compares the column with.', Comment = 'is-IS=Tilgreinir fastann sem reitagildisskilyrði ber dálkinn saman við.';
        }
        field(10; "Lookup Table View"; Text[250])
        {
            Caption = 'Lookup Table View', Comment = 'is-IS=Töfluyfirlit uppflettingar';
            ToolTip = 'Specifies an optional static table view, for example WHERE(Blocked=CONST(No)), that narrows the records a lookup condition searches.', Comment = 'is-IS=Tilgreinir valfrjálst fast töfluyfirlit, til dæmis WHERE(Blocked=CONST(No)), sem þrengir færslurnar sem uppflettiskilyrði leitar í.';
        }
    }
    keys
    {
        key(PK; "Router Mapping ID", "Route No.", "Line No.")
        {
            Clustered = true;
        }
    }

    trigger OnInsert()
    begin
        MappingCheck.CheckOwner("Router Mapping ID");
        MappingCheck.TouchHeader("Router Mapping ID");
    end;

    trigger OnModify()
    begin
        MappingCheck.CheckOwner("Router Mapping ID");
        MappingCheck.TouchHeader("Router Mapping ID");
    end;

    trigger OnDelete()
    begin
        MappingCheck.CheckOwner("Router Mapping ID");
        MappingCheck.TouchHeader("Router Mapping ID");
    end;

    trigger OnRename()
    begin
        Error(RenameErr);
    end;

    var
        MappingCheck: Codeunit "Copy Mapping Check ori";
        RenameErr: Label 'Rename is not supported for mapping configuration. Block the mapping instead.', Comment = 'is-IS=Ekki er hægt að endurnefna vörpunarstillingar. Lokaðu vörpuninni í staðinn.';
}
