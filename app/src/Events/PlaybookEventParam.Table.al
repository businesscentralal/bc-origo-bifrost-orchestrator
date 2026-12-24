namespace Origo.Bifrost.Orchestrator;

/// <summary>One parameter of a setup line. The name can be nested (order.no).</summary>
table 10035500 "Playbook Event Param ori"
{
    Extensible = false;
    Caption = 'Bifrost Playbook Event Parameter', Comment = 'is-IS=Færibreyta keðjuatburðar Bifrastar';
    DataClassification = CustomerContent;
    AllowInCustomizations = AsReadOnly;
    InherentPermissions = R;
    InherentEntitlements = R;

    fields
    {
        field(1; "Event Code"; Code[20])
        {
            Caption = 'Event Line', Comment = 'is-IS=Atburðarlína';
            ToolTip = 'Specifies the line the parameter belongs to.', Comment = 'is-IS=Tilgreinir línuna sem færibreytan tilheyrir.';
            TableRelation = "Playbook Event ori".Code;
        }
        field(2; "Line No."; Integer)
        {
            Caption = 'Line No.', Comment = 'is-IS=Línunr.';
            ToolTip = 'Specifies the order of the parameter.', Comment = 'is-IS=Tilgreinir röð færibreytunnar.';
        }
        field(3; Name; Text[250])
        {
            Caption = 'Name', Comment = 'is-IS=Heiti';
            ToolTip = 'Specifies the name in the request. A dot makes a nested name.', Comment = 'is-IS=Tilgreinir heitið í beiðninni. Punktur býr til ívafið heiti.';
        }
        field(4; "Value Type"; Enum "Playbook Event Param ori")
        {
            Caption = 'Type', Comment = 'is-IS=Tegund';
            ToolTip = 'Specifies the type of the value.', Comment = 'is-IS=Tilgreinir tegund gildisins.';
        }
        field(5; "Value"; Text[250])
        {
            Caption = 'Value', Comment = 'is-IS=Gildi';
            ToolTip = 'Specifies a fixed value, or a reference such as @data.systemId. Do not enter secrets.', Comment = 'is-IS=Tilgreinir fast gildi eða tilvísun, t.d. @data.systemId. Ekki skrá leyniorð eða lykla.';
        }
    }

    keys
    {
        key(PK; "Event Code", "Line No.")
        {
            Clustered = true;
        }
    }

    trigger OnInsert()
    begin
        CheckAndTurnOff();
    end;

    trigger OnModify()
    begin
        CheckAndTurnOff();
    end;

    trigger OnDelete()
    begin
        TurnLineOff();
    end;

    trigger OnRename()
    begin
        CheckAndTurnOff();
    end;

    local procedure CheckAndTurnOff()
    var
        Line: Record "Playbook Event ori";
        EventMgt: Codeunit "Playbook Event Mgt ori";
    begin
        if Line.Get("Event Code") then
            EventMgt.CheckParameters(Line, Rec);
        TurnLineOff();
    end;

    local procedure TurnLineOff()
    var
        Line: Record "Playbook Event ori";
    begin
        if not Line.Get("Event Code") then
            exit;
        if not Line.Enabled then
            exit;
        Line.Enabled := false;
        Line.Modify(false);
    end;
}
