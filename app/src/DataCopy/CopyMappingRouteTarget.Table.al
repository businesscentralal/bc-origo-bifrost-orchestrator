namespace Origo.Bifrost.Orchestrator;

/// <summary>#410: one target mapping of a route. The targets of the matched route run for the row in Sequence order.</summary>
table 10035552 "Copy Mapping Route Target ori"
{
    Caption = 'Copy Mapping Route Target', Comment = 'is-IS=Skotmark leiðar';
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
            ToolTip = 'Specifies the route this target belongs to.', Comment = 'is-IS=Tilgreinir leiðina sem skotmarkið tilheyrir.';
            TableRelation = "Copy Mapping Route ori"."Route No." where("Router Mapping ID" = field("Router Mapping ID"));
        }
        field(3; Sequence; Integer)
        {
            Caption = 'Sequence', Comment = 'is-IS=Röð';
            ToolTip = 'Specifies the order in which the targets of the route run for a row.', Comment = 'is-IS=Tilgreinir í hvaða röð skotmörk leiðarinnar keyra fyrir línu.';
            MinValue = 1;
        }
        field(4; "Target Mapping ID"; Guid)
        {
            Caption = 'Target Mapping ID', Comment = 'is-IS=Kenni skotmarksvörpunar';
            ToolTip = 'Specifies the mapping that writes the row when the route matches.', Comment = 'is-IS=Tilgreinir vörpunina sem skrifar línuna þegar leiðin passar.';
            TableRelation = "Copy Table Mapping ori".ID;
        }
    }
    keys
    {
        key(PK; "Router Mapping ID", "Route No.", Sequence)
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
