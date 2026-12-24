namespace Origo.Bifrost.Orchestrator;

using System.Reflection;

/// <summary>Settings of a record event line: the table, and when a modified record starts the playbook.</summary>
table 10035511 "Record Event Setup ori"
{
    Extensible = false;
    Caption = 'Bifrost Record Event Setup', Comment = 'is-IS=Uppsetning færsluatburðar Bifrastar';
    DataClassification = SystemMetadata;
    AllowInCustomizations = AsReadOnly;
    // Every user who changes a record must be able to read the settings. Writing needs "BIFROST EventAdm ori".
    InherentPermissions = R;
    InherentEntitlements = R;

    fields
    {
        field(1; "Event Code"; Code[20])
        {
            Caption = 'Event Line', Comment = 'is-IS=Atburðarlína';
            ToolTip = 'Specifies the event line that the settings belong to.', Comment = 'is-IS=Tilgreinir atburðarlínuna sem stillingarnar tilheyra.';
            TableRelation = "Playbook Event ori".Code;
            Editable = false;
        }
        field(2; "Table No."; Integer)
        {
            Caption = 'Table No.', Comment = 'is-IS=Nr. töflu';
            ToolTip = 'Specifies the table whose records start the playbook. When the table is changed, the filter, the fields and the parameters that use them are cleared.', Comment = 'is-IS=Tilgreinir töfluna þar sem færslur ræsa keðjuna. Þegar töflunni er breytt hreinsast sían, reitirnir og færibreyturnar sem nota þá.';
            BlankZero = true;
            TableRelation = AllObjWithCaption."Object ID" where("Object Type" = const(Table));

            trigger OnValidate()
            var
                RecordCheck: Codeunit "Record Event Check ori";
            begin
                if "Table No." <> 0 then
                    RecordCheck.CheckTable("Table No.");
            end;
        }
        field(3; "Starts to Match"; Boolean)
        {
            Caption = 'Only When It Starts to Match', Comment = 'is-IS=Aðeins þegar færslan byrjar að passa';
            ToolTip = 'Specifies that the playbook starts only when the record did not match the table filter before the change and matches it after the change.', Comment = 'is-IS=Tilgreinir að keðjan ræsist aðeins þegar færslan passaði ekki við töflusíuna fyrir breytinguna en passar við hana eftir breytinguna.';
        }
    }

    keys
    {
        key(PK; "Event Code")
        {
            Clustered = true;
        }
        key(TableNo; "Table No.") { }
    }

    trigger OnInsert()
    begin
        TurnLineOff(false);
    end;

    trigger OnModify()
    var
        Stored: Record "Record Event Setup ori";
        TableChanged: Boolean;
    begin
        if Stored.Get("Event Code") then
            TableChanged := (Stored."Table No." <> 0) and (Stored."Table No." <> "Table No.");
        if TableChanged then
            ClearTableSettings();
        TurnLineOff(TableChanged);
    end;

    trigger OnDelete()
    var
        RecordEventField: Record "Record Event Field ori";
    begin
        RecordEventField.SetRange("Event Code", "Event Code");
        RecordEventField.DeleteAll(false);
        TurnLineOff(false);
    end;

    local procedure ClearTableSettings()
    var
        RecordEventField: Record "Record Event Field ori";
        Param: Record "Playbook Event Param ori";
    begin
        RecordEventField.SetRange("Event Code", "Event Code");
        RecordEventField.DeleteAll(false);
        Param.SetRange("Event Code", "Event Code");
        Param.SetRange("Value Type", Param."Value Type"::FromEvent);
        if Param.FindSet() then
            repeat
                // Not a filter: @ has a meaning of its own there.
                if CopyStr(Param."Value", 1).Split('.').Get(2) in ['primaryKey', 'oldPrimaryKey', 'oldValues', 'values'] then
                    Param.Delete(false);
            until Param.Next() = 0;
    end;

    local procedure TurnLineOff(ClearFilter: Boolean)
    var
        Line: Record "Playbook Event ori";
    begin
        if not Line.Get("Event Code") then
            exit;
        if not Line.Enabled and not (ClearFilter and (Line."Table View" <> '')) then
            exit;
        Line.Enabled := false;
        if ClearFilter then
            Line."Table View" := '';
        Line.Modify(false);
    end;
}
