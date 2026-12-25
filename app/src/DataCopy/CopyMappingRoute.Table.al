namespace Origo.Bifrost.Orchestrator;

/// <summary>#410: one route of a router mapping. Exactly one route may match an imported row; its targets then run for that row.</summary>
table 10035551 "Copy Mapping Route ori"
{
    Caption = 'Copy Mapping Route', Comment = 'is-IS=Leið vörpunar';
    DataClassification = SystemMetadata;
    Access = Public;
    AllowInCustomizations = AsReadOnly;

    fields
    {
        field(1; "Router Mapping ID"; Guid)
        {
            Caption = 'Router Mapping ID', Comment = 'is-IS=Kenni leiðarvörpunar';
            ToolTip = 'Specifies the mapping that routes imported rows.', Comment = 'is-IS=Tilgreinir vörpunina sem beinir innfluttum línum.';
            TableRelation = "Copy Table Mapping ori".ID;
        }
        field(2; "Route No."; Integer)
        {
            Caption = 'Route No.', Comment = 'is-IS=Leiðarnúmer';
            ToolTip = 'Specifies the route number. Routes are evaluated in this order.', Comment = 'is-IS=Tilgreinir leiðarnúmerið. Leiðir eru metnar í þessari röð.';
            MinValue = 1;
        }
        field(3; Description; Text[100])
        {
            Caption = 'Description', Comment = 'is-IS=Lýsing';
            ToolTip = 'Specifies what the route is for.', Comment = 'is-IS=Tilgreinir til hvers leiðin er.';
        }
    }
    keys
    {
        key(PK; "Router Mapping ID", "Route No.")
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
    end;

    trigger OnDelete()
    var
        Target: Record "Copy Mapping Route Target ori";
        Condition: Record "Copy Mapping Route Cond ori";
    begin
        MappingCheck.CheckOwner("Router Mapping ID");
        Target.SetRange("Router Mapping ID", "Router Mapping ID");
        Target.SetRange("Route No.", "Route No.");
        Target.DeleteAll(true);
        Condition.SetRange("Router Mapping ID", "Router Mapping ID");
        Condition.SetRange("Route No.", "Route No.");
        Condition.DeleteAll(true);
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
