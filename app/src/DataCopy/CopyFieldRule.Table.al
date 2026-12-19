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
            trigger OnValidate()
            begin
                MappingCheck.ValidateRuleFields(Rec);
            end;
        }
        field(4; "Transform"; Enum "Copy Transform ori")
        {
            Caption = 'Transform', Comment = 'is-IS=Umbreyting';
            ToolTip = 'Specifies transform for this mapping.', Comment = 'is-IS=Tilgreinir umbreyting fyrir þessa vörpun.';
            trigger OnValidate()
            begin
                MappingCheck.ValidateRuleFields(Rec);
            end;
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
        field(13; "Parse Format"; Enum "Copy Parse Format ori")
        {
            Caption = 'Parse Format', Comment = 'is-IS=Þáttunarsnið';
            ToolTip = 'Specifies whether the Parse transform reads the text in the invariant wire syntax or with an explicit pattern.', Comment = 'is-IS=Tilgreinir hvort Þátta-umbreytingin les textann á óháðu sniði eða með tilteknu mynstri.';
        }
        field(14; "Date Pattern"; Text[20])
        {
            Caption = 'Date Pattern', Comment = 'is-IS=Dagsetningarmynstur';
            ToolTip = 'Specifies the date pattern: yyyy-MM-dd, d.M.yyyy or dd/MM/yyyy.', Comment = 'is-IS=Tilgreinir dagsetningarmynstur: yyyy-MM-dd, d.M.yyyy eða dd/MM/yyyy.';
        }
        field(15; "Decimal Separator"; Text[1])
        {
            Caption = 'Decimal Separator', Comment = 'is-IS=Tugabrotsskil';
            ToolTip = 'Specifies the decimal separator of the text. Empty means a dot.', Comment = 'is-IS=Tilgreinir tugabrotsskil textans. Autt þýðir punktur.';
        }
        field(16; "Thousand Separator"; Text[1])
        {
            Caption = 'Thousand Separator', Comment = 'is-IS=Þúsundaskil';
            ToolTip = 'Specifies the optional thousand separator of the text. It must differ from the decimal separator.', Comment = 'is-IS=Tilgreinir valfrjáls þúsundaskil textans. Þau verða að vera önnur en tugabrotsskilin.';
        }
        field(17; "Empty Handling"; Enum "Copy Empty Handling ori")
        {
            Caption = 'Empty Handling', Comment = 'is-IS=Meðhöndlun auðs gildis';
            ToolTip = 'Specifies whether an empty value leaves the field untouched (Blank) or is a ParseFailed issue (Error).', Comment = 'is-IS=Tilgreinir hvort autt gildi lætur reitinn óbreyttan (Blank) eða er ParseFailed vandamál (Error).';
        }
        field(18; "True Values"; Text[250])
        {
            Caption = 'True Values', Comment = 'is-IS=Gildi fyrir satt';
            ToolTip = 'Specifies a comma list of tokens that mean true. Empty uses 1,true,yes,já.', Comment = 'is-IS=Tilgreinir kommulista af táknum sem þýða satt. Autt notar 1,true,yes,já.';
        }
        field(19; "False Values"; Text[250])
        {
            Caption = 'False Values', Comment = 'is-IS=Gildi fyrir ósatt';
            ToolTip = 'Specifies a comma list of tokens that mean false. Empty uses 0,false,no,nei.', Comment = 'is-IS=Tilgreinir kommulista af táknum sem þýða ósatt. Autt notar 0,false,no,nei.';
        }
        field(20; "Value Source"; Enum "Copy Value Source ori")
        {
            Caption = 'Value Source', Comment = 'is-IS=Uppruni gildis';
            ToolTip = 'Specifies whether the value comes from a source field or a run parameter.', Comment = 'is-IS=Tilgreinir hvort gildið kemur úr upprunareit eða keyrsluviðfangi.';
            trigger OnValidate()
            begin
                if "Value Source" = "Value Source"::Parameter then
                    "Source Field ID" := 0
                else
                    "Parameter Name" := '';
            end;
        }
        field(21; "Parameter Name"; Text[100])
        {
            Caption = 'Parameter Name', Comment = 'is-IS=Heiti viðfangs';
            ToolTip = 'Specifies the case-insensitive parameter name supplied by the caller or playbook. Parameter values are never included in refusals.', Comment = 'is-IS=Tilgreinir heiti viðfangs frá kallanda eða leikbók án tillits til hástafa. Gildi viðfanga birtast aldrei í höfnunum.';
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
        MappingCheck.CheckOwner("Mapping ID");
        if IsComplete() then begin
            MappingCheck.ValidateRuleRecord(Rec);
            MappingCheck.TouchHeader("Mapping ID");
        end;
    end;

    trigger OnModify()
    var
        Previous: Record "Copy Field Rule ori";
    begin
        MappingCheck.CheckOwner("Mapping ID");
        Previous.LockTable();
        Previous.Get("Mapping ID", "Destination Field ID");
        MappingCheck.ValidateRuleRecord(Rec);
        if ConfigurationChanged(Previous) then
            MappingCheck.TouchHeader("Mapping ID");
    end;

    trigger OnDelete()
    begin
        MappingCheck.CheckOwner("Mapping ID");
        if IsComplete() then
            MappingCheck.TouchHeader("Mapping ID");
    end;

    local procedure IsComplete(): Boolean
    begin
        exit(("Destination Field ID" <> 0) and (("Source Field ID" <> 0) or
            ("Value Source" = "Value Source"::Parameter) or
            (Transform in [Transform::Constant, Transform::GenerateGuid, Transform::AutoIncrement,
                Transform::ParentKey, Transform::CurrentDateTime, Transform::CompanyName])));
    end;

    local procedure ConfigurationChanged(Previous: Record "Copy Field Rule ori"): Boolean
    begin
        exit(("Value Source" <> Previous."Value Source") or ("Parameter Name" <> Previous."Parameter Name") or
            ("Source Field ID" <> Previous."Source Field ID") or (Transform <> Previous.Transform) or
            ("Argument 1" <> Previous."Argument 1") or ("Argument 2" <> Previous."Argument 2") or
            ("Argument 3" <> Previous."Argument 3") or ("Value Map Code" <> Previous."Value Map Code") or
            ("BC Transformation Rule" <> Previous."BC Transformation Rule") or
            ("Require Related" <> Previous."Require Related") or ("Validate Field" <> Previous."Validate Field") or
            ("Sequence No." <> Previous."Sequence No.") or ("Parse Format" <> Previous."Parse Format") or
            ("Date Pattern" <> Previous."Date Pattern") or ("Decimal Separator" <> Previous."Decimal Separator") or
            ("Thousand Separator" <> Previous."Thousand Separator") or ("Empty Handling" <> Previous."Empty Handling") or
            ("True Values" <> Previous."True Values") or ("False Values" <> Previous."False Values"));
    end;

    trigger OnRename()
    begin
        Error(RenameErr);
    end;

    var
        MappingCheck: Codeunit "Copy Mapping Check ori";
        RenameErr: Label 'Rename is not supported for mapping configuration. Block the mapping instead.', Comment = 'is-IS=Ekki er hægt að endurnefna vörpunarstillingar. Lokaðu vörpuninni í staðinn.';
}
