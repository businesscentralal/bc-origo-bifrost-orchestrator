namespace Origo.Bifrost.Orchestrator;

/// <summary>Stores declarative copy value map entry configuration; writes recheck the owner and touch the header.</summary>
table 10035546 "Copy Value Map Entry ori"
{
    Caption = 'Copy Value Map Entry', Comment = 'is-IS=Færsla gildavörpunar';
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
        field(2; "Code"; Code[20])
        {
            Caption = 'Code', Comment = 'is-IS=Kóði';
            ToolTip = 'Specifies code for this mapping.', Comment = 'is-IS=Tilgreinir kóði fyrir þessa vörpun.';
            TableRelation = "Copy Value Map ori".Code where("Mapping ID" = field("Mapping ID"));
        }
        field(3; "From"; Text[250])
        {
            Caption = 'From', Comment = 'is-IS=Frá';
            ToolTip = 'Specifies from for this mapping.', Comment = 'is-IS=Tilgreinir frá fyrir þessa vörpun.';
        }
        field(4; "To"; Text[250])
        {
            Caption = 'To', Comment = 'is-IS=Til';
            ToolTip = 'Specifies to for this mapping.', Comment = 'is-IS=Tilgreinir til fyrir þessa vörpun.';
        }
    }
    keys
    {
        key(PK; "Mapping ID", Code, "From")
        {
            Clustered = true;
        }
    }
    trigger OnInsert()
    begin
        MappingCheck.CheckOwner("Mapping ID");
        if "To" <> '' then begin
            MappingCheck.ValidateValueMapEntry(Rec);
            MappingCheck.TouchHeader("Mapping ID");
        end;
    end;

    trigger OnModify()
    var
        Previous: Record "Copy Value Map Entry ori";
    begin
        MappingCheck.CheckOwner("Mapping ID");
        Previous.LockTable();
        Previous.Get("Mapping ID", Code, "From");
        MappingCheck.ValidateValueMapEntry(Rec);
        if "To" <> Previous."To" then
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
