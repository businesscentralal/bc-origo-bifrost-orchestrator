namespace Origo.Bifrost.Orchestrator;

using System.Reflection;

/// <summary>A chosen field of a record event: it must have changed (modified), or its value is sent (deleted).</summary>
table 10035512 "Record Event Field ori"
{
    Extensible = false;
    Caption = 'Bifrost Record Event Field', Comment = 'is-IS=Reitur færsluatburðar Bifrastar';
    DataClassification = SystemMetadata;
    AllowInCustomizations = AsReadOnly;
    InherentPermissions = R;
    InherentEntitlements = R;

    fields
    {
        field(1; "Event Code"; Code[20])
        {
            Caption = 'Event Line', Comment = 'is-IS=Atburðarlína';
            ToolTip = 'Specifies the event line that the field belongs to.', Comment = 'is-IS=Tilgreinir atburðarlínuna sem reiturinn tilheyrir.';
            TableRelation = "Playbook Event ori".Code;
        }
        field(2; "Field No."; Integer)
        {
            Caption = 'Field No.', Comment = 'is-IS=Nr. reits';
            ToolTip = 'Specifies the number of the field.', Comment = 'is-IS=Tilgreinir númer reitsins.';
            BlankZero = true;
            NotBlank = true;

            trigger OnValidate()
            begin
                CheckField();
            end;

            trigger OnLookup()
            var
                TableField: Record Field;
                FieldSelection: Codeunit "Field Selection";
            begin
                TableField.SetRange(TableNo, GetTableNo());
                TableField.SetRange(Class, TableField.Class::Normal);
                TableField.SetFilter(Type, '<>%1&<>%2&<>%3', TableField.Type::BLOB, TableField.Type::Media, TableField.Type::MediaSet);
                TableField.SetFilter("No.", '<%1', 2000000000);
                TableField.SetFilter(ObsoleteState, '<>%1', TableField.ObsoleteState::Removed);
                if FieldSelection.Open(TableField) then
                    Validate("Field No.", TableField."No.");
            end;
        }
    }

    keys
    {
        key(PK; "Event Code", "Field No.")
        {
            Clustered = true;
        }
    }

    trigger OnInsert()
    begin
        CheckField();
        TurnLineOff();
    end;

    trigger OnDelete()
    begin
        TurnLineOff();
    end;

    trigger OnRename()
    begin
        CheckField();
        TurnLineOff();
    end;

    /// <summary>The caption of the field in the language of the user.</summary>
    procedure GetCaption(): Text
    var
        TableField: Record Field;
    begin
        TableField.SetLoadFields("Field Caption");
        if TableField.Get(GetTableNo(), "Field No.") then
            exit(TableField."Field Caption");
    end;

    local procedure CheckField()
    var
        RecordCheck: Codeunit "Record Event Check ori";
    begin
        RecordCheck.CheckField(GetTableNo(), "Field No.");
    end;

    local procedure GetTableNo(): Integer
    var
        RecordEventSetup: Record "Record Event Setup ori";
    begin
        if RecordEventSetup.Get("Event Code") then
            exit(RecordEventSetup."Table No.");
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
