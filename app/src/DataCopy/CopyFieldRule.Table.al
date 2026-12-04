namespace Origo.Bifrost.Orchestrator;

/// <summary>Stores declarative copy field rule configuration; writes recheck the owner and touch the header.</summary>
table 10035541 "Copy Field Rule ori"
{
    Caption = 'Copy Field Rule', Comment = 'is-IS=Afritunarregla reits';
    DataClassification = SystemMetadata;
    Access = Public;
    AllowInCustomizations = AsReadOnly;
    fields
    {
        field(1; "Mapping ID"; Guid)
        {
            Caption = 'Mapping ID', Comment = 'is-IS=Vörpunarkenni';
            ToolTip = 'Specifies mapping id for this mapping.', Comment = 'is-IS=Tilgreinir vörpunarkenni fyrir þessa vörpun.';
            TableRelation = "Copy Table Mapping ori".ID;
        }
        field(2; "Destination Field ID"; Integer)
        {
            Caption = 'Destination Field ID', Comment = 'is-IS=Kenni viðtökureits';
            ToolTip = 'Specifies destination field id for this mapping.', Comment = 'is-IS=Tilgreinir kenni viðtökureits fyrir þessa vörpun.';
        }
        field(3; "Source Field ID"; Integer)
        {
            Caption = 'Source Field ID', Comment = 'is-IS=Kenni upprunareits';
            ToolTip = 'Specifies source field id for this mapping.', Comment = 'is-IS=Tilgreinir kenni upprunareits fyrir þessa vörpun.';
        }
        field(4; "Transform"; Enum "Copy Transform ori")
        {
            Caption = 'Transform', Comment = 'is-IS=Umbreyting';
            ToolTip = 'Specifies transform for this mapping.', Comment = 'is-IS=Tilgreinir umbreyting fyrir þessa vörpun.';
        }
        field(5; "Argument 1"; Text[250])
        {
            Caption = 'Argument 1', Comment = 'is-IS=Viðfang 1';
            ToolTip = 'Specifies argument 1 for this mapping.', Comment = 'is-IS=Tilgreinir viðfang 1 fyrir þessa vörpun.';
        }
        field(6; "Argument 2"; Text[250])
        {
            Caption = 'Argument 2', Comment = 'is-IS=Viðfang 2';
            ToolTip = 'Specifies argument 2 for this mapping.', Comment = 'is-IS=Tilgreinir viðfang 2 fyrir þessa vörpun.';
        }
        field(7; "Argument 3"; Text[250])
        {
            Caption = 'Argument 3', Comment = 'is-IS=Viðfang 3';
            ToolTip = 'Specifies argument 3 for this mapping.', Comment = 'is-IS=Tilgreinir viðfang 3 fyrir þessa vörpun.';
        }
        field(8; "Value Map Code"; Code[20])
        {
            Caption = 'Value Map Code', Comment = 'is-IS=Kóði gildavörpunar';
            ToolTip = 'Specifies value map code for this mapping.', Comment = 'is-IS=Tilgreinir kóði gildavörpunar fyrir þessa vörpun.';
            TableRelation = "Copy Value Map ori".Code where("Mapping ID" = field("Mapping ID"));
        }
        field(9; "BC Transformation Rule"; Code[20])
        {
            Caption = 'BC Transformation Rule', Comment = 'is-IS=BC umbreytingarregla';
            ToolTip = 'Specifies bc transformation rule for this mapping.', Comment = 'is-IS=Tilgreinir bc umbreytingarregla fyrir þessa vörpun.';
        }
        field(10; "Require Related"; Boolean)
        {
            Caption = 'Require Related', Comment = 'is-IS=Krefjast tengdrar færslu';
            ToolTip = 'Specifies require related for this mapping.', Comment = 'is-IS=Tilgreinir krefjast tengdrar færslu fyrir þessa vörpun.';
        }
        field(11; "Validate Field"; Enum "Copy Validate Override ori")
        {
            Caption = 'Validate Field', Comment = 'is-IS=Sannprófa reit';
            ToolTip = 'Specifies validate field for this mapping.', Comment = 'is-IS=Tilgreinir sannprófa reit fyrir þessa vörpun.';
        }
        field(12; "Sequence No."; Integer)
        {
            Caption = 'Sequence No.', Comment = 'is-IS=Raðnúmer';
            ToolTip = 'Specifies sequence no. for this mapping.', Comment = 'is-IS=Tilgreinir raðnúmer fyrir þessa vörpun.';
        }
    }
    keys
    {
        key(PK; "Mapping ID", "Destination Field ID")
        {
            Clustered = true;
        }
    }
    trigger OnInsert()
    begin
        MappingCheck.ValidateRuleRecord(Rec);
        MappingCheck.TouchHeader("Mapping ID");
    end;

    trigger OnModify()
    begin
        MappingCheck.CheckOwner(xRec."Mapping ID");
        MappingCheck.ValidateRuleRecord(Rec);
        MappingCheck.TouchHeader("Mapping ID");
    end;

    trigger OnDelete()
    begin
        MappingCheck.TouchHeader("Mapping ID");
    end;

    trigger OnRename()
    begin
        Error(RenameErr);
    end;

    var
        MappingCheck: Codeunit "Copy Mapping Check ori";
        RenameErr: Label 'Rename is not supported for mapping configuration. Block the mapping instead.', Comment = 'is-IS=Ekki er hægt að endurnefna vörpunarstillingar. Lokaðu vörpuninni í staðinn.';
}
