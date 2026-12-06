namespace Origo.Bifrost.Orchestrator;

/// <summary>Stores declarative copy value map configuration; writes recheck the owner and touch the header.</summary>
table 10035545 "Copy Value Map ori"
{
    Caption = 'Copy Value Map', Comment = 'is-IS=Gildavörpun afritunar';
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
        }
        field(3; "Default Behaviour"; Option)
        {
            Caption = 'Default Behaviour', Comment = 'is-IS=Sjálfgefin hegðun';
            ToolTip = 'Specifies default behaviour for this mapping.', Comment = 'is-IS=Tilgreinir sjálfgefin hegðun fyrir þessa vörpun.';
            OptionMembers = Fail,SkipRow,Constant;
            OptionCaption = 'Fail,Skip row,Constant', Comment = 'is-IS=Villa,Sleppa línu,Fasti';
        }
        field(4; "Default Value"; Text[250])
        {
            Caption = 'Default Value', Comment = 'is-IS=Sjálfgefið gildi';
            ToolTip = 'Specifies default value for this mapping.', Comment = 'is-IS=Tilgreinir sjálfgefið gildi fyrir þessa vörpun.';
        }
        field(5; "Version Initialized"; Boolean)
        {
            Caption = 'Version Initialized', Comment = 'is-IS=Útgáfa frumstillt';
            Access = Internal;
            Editable = false;
            // Existing maps predate staged-completion tracking and are already complete.
            InitValue = true;
        }
    }
    keys
    {
        key(PK; "Mapping ID", Code)
        {
            Clustered = true;
        }
    }
    trigger OnInsert()
    begin
        MappingCheck.ValidateValueMap(Rec);
        // Data.Records.Set inserts keys first, then always calls Modify with the completed definition.
        // Default options are valid too, so persist completion instead of inferring it from their values.
        "Version Initialized" := ("Default Behaviour" <> "Default Behaviour"::Fail) or ("Default Value" <> '');
        if "Version Initialized" then
            MappingCheck.TouchHeader("Mapping ID");
    end;

    trigger OnModify()
    var
        Previous: Record "Copy Value Map ori";
    begin
        MappingCheck.CheckOwner("Mapping ID");
        Previous.LockTable();
        Previous.Get("Mapping ID", Code);
        MappingCheck.ValidateValueMap(Rec);
        if not Previous."Version Initialized" or
           ("Default Behaviour" <> Previous."Default Behaviour") or ("Default Value" <> Previous."Default Value")
        then
            MappingCheck.TouchHeader("Mapping ID");
        "Version Initialized" := true;
    end;

    trigger OnDelete()
    begin
        MappingCheck.CheckOwner("Mapping ID");
        if "Version Initialized" then
            MappingCheck.TouchHeader("Mapping ID");
        Entry.SetRange("Mapping ID", "Mapping ID");
        Entry.SetRange(Code, Code);
        Entry.DeleteAll(false);
    end;

    trigger OnRename()
    begin
        Error(RenameErr);
    end;

    var
        Entry: Record "Copy Value Map Entry ori";
        MappingCheck: Codeunit "Copy Mapping Check ori";
        RenameErr: Label 'Rename is not supported for mapping configuration. Block the mapping instead.', Comment = 'is-IS=Ekki er hægt að endurnefna vörpunarstillingar. Lokaðu vörpuninni í staðinn.';
}
