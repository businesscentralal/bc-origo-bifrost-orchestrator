namespace Origo.Bifrost.Orchestrator;

/// <summary>Ordered field mappings belonging to a Transform step; contains definitions, never business data.</summary>
table 10035625 "Playbook Transform ori"
{
    Access = Internal;
    Caption = 'Playbook Transform', Comment = 'is-IS=Umbreyting keðju';
    DataClassification = CustomerContent;
    fields
    {
        field(1; "Playbook Code"; Code[20])
        {
            Caption = 'Playbook Code', Comment = 'is-IS=Keðjukóði';
            ToolTip = 'Specifies the playbook that owns this mapping.', Comment = 'is-IS=Tilgreinir keðjuna sem á þessa vörpun.';
            TableRelation = "Playbook ori".Code;
            ValidateTableRelation = false;
        }
        field(2; "Step No."; Integer)
        {
            Caption = 'Step No.', Comment = 'is-IS=Skrefnúmer';
            ToolTip = 'Specifies the Transform step.', Comment = 'is-IS=Tilgreinir umbreytingarskrefið.';
            TableRelation = "Playbook Step ori"."Step No." where("Playbook Code" = field("Playbook Code"));
            ValidateTableRelation = false;

        }
        field(3; "Line No."; Integer)
        {
            Caption = 'Line No.', Comment = 'is-IS=Línunúmer';
            ToolTip = 'Specifies the order of this mapping.', Comment = 'is-IS=Tilgreinir röð þessarar vörpunar.';
        }
        field(10; "Target Path"; Text[250])
        {
            Caption = 'Target Path', Comment = 'is-IS=Markslóð';
            ToolTip = 'Specifies the dot-separated path in the output row.', Comment = 'is-IS=Tilgreinir slóðina í úttaksfærslunni, með punktum á milli hluta.';
        }
        field(20; "Source Path"; Text[250])
        {
            Caption = 'Source Path', Comment = 'is-IS=Upprunaslóð';
            ToolTip = 'Specifies the path in the input row, an @workspace reference, or @_row.path for the target of an earlier mapping.', Comment = 'is-IS=Tilgreinir slóðina í inntaksfærslunni, @workspace-tilvísun eða @_row.slóð fyrir markslóð fyrri vörpunar.';
        }
        field(30; "Operation"; Enum "Transform Operation ori")
        {
            Caption = 'Operation', Comment = 'is-IS=Aðgerð';
            ToolTip = 'Specifies the operation applied to the source value.', Comment = 'is-IS=Tilgreinir aðgerðina sem beitt er á upprunagildið.';
        }
        field(40; "Argument 1"; Text[250])
        {
            Caption = 'Argument 1', Comment = 'is-IS=Viðfang 1';
            ToolTip = 'Specifies the constant, the text to replace, the second value, the precision, the property to add up, the fallback, the second list, the paths that are always lists (Parse XML, separated by commas) or the outer element (Write XML), depending on the operation.', Comment = 'is-IS=Tilgreinir fastann, textann sem skipta á út, seinna gildið, nákvæmnina, eigindið sem leggja á saman, varagildið, seinni listann, slóðirnar sem eru alltaf listar (Þátta XML, aðskildar með kommum) eða ystu eininguna (Rita XML), eftir aðgerð.';
        }
        field(50; "Argument 2"; Text[250])
        {
            Caption = 'Argument 2', Comment = 'is-IS=Viðfang 2';
            ToolTip = 'Specifies the replacement text, the rounding direction (=, > or <), a third list or RemovePrefixes (Parse XML), depending on the operation.', Comment = 'is-IS=Tilgreinir nýja textann, stefnu námundunar (=, > eða <), þriðja listann eða RemovePrefixes (Þátta XML), eftir aðgerð.';
        }
        field(321; "Step Exists"; Boolean)
        {
            Caption = 'Step Exists', Comment = 'is-IS=Skref er til';
            FieldClass = FlowField;
            CalcFormula = exist("Playbook Step ori" where("Playbook Code" = field("Playbook Code"), "Step No." = field("Step No.")));
            Editable = false;
        }

    }
    keys
    {
        key(PK; "Playbook Code", "Step No.", "Line No.") { Clustered = true; }
    }
}
