namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;
using System.Reflection;

/// <summary>The four record events: what they send, their settings and their setup page.</summary>
codeunit 10035530 "Record Events ori" implements "Bifrost Event ori", "Bifrost Event Setup ori", "Playbook Event Settings ori"
{
    Access = Internal;
    InherentPermissions = X;
    InherentEntitlements = X;

    var
        RecordCheck: Codeunit "Record Event Check ori";
        NoTableLbl: Label 'No table selected', Comment = 'is-IS=Engin tafla valin';
        FieldsLbl: Label '%1: %2', Locked = true;
        StartsLbl: Label '%1 (only when it starts to match)', Comment = '%1 = table and fields|is-IS=%1 (aðeins þegar færslan byrjar að passa)';
        UnknownTableErr: Label 'The table %1 does not exist.', Comment = '%1 = table name|is-IS=Taflan %1 er ekki til.';
        UnknownFieldErr: Label 'The field %1 does not exist in the table.', Comment = '%1 = field name|is-IS=Reiturinn %1 er ekki til í töflunni.';
        UnknownSettingErr: Label 'The setting %1 is not known or has a wrong value. Use tableNo or tableName, fields and startsToMatch.', Comment = '%1 = setting name|is-IS=Stillingin %1 er óþekkt eða hefur rangt gildi. Notaðu tableNo eða tableName, fields og startsToMatch.';

    /// <summary>True for the events of this codeunit. Only their waiting runs can be merged.</summary>
    procedure IsRecordEvent(EventType: Enum "Bifrost Event Type ori"): Boolean
    begin
        exit(EventType in [EventType::"RecordInserted ori", EventType::"RecordModified ori", EventType::"RecordDeleted ori", EventType::"RecordRenamed ori"]);
    end;

    /// <summary>The delay in seconds a new line gets.</summary>
    procedure DefaultDelay(EventType: Enum "Bifrost Event Type ori"): Integer
    begin
        if EventType = EventType::"RecordModified ori" then
            exit(60);
    end;

    procedure GetMainTableId(SetupCode: Code[20]): Integer
    var
        RecordEventSetup: Record "Record Event Setup ori";
    begin
        if RecordEventSetup.Get(SetupCode) then
            exit(RecordEventSetup."Table No.");
    end;

    procedure IsSyncAllowed(SetupCode: Code[20]): Boolean
    begin
        exit(false);
    end;

    procedure GetValueDefinitions(SetupCode: Code[20]; var Definitions: JsonArray)
    var
        Line: Record "Playbook Event ori";
    begin
        if not Line.Get(SetupCode) then
            exit;
        case Line."Event Type" of
            Line."Event Type"::"RecordModified ori":
                begin
                    AddDefinition(Definitions, 'changedFields', 'array', 'Names of the fields that changed');
                    AddDefinition(Definitions, 'oldValues', 'object', 'Values of the chosen fields before the change');
                end;
            Line."Event Type"::"RecordDeleted ori":
                AddDefinition(Definitions, 'values', 'object', 'Values of the chosen fields of the deleted record');
            Line."Event Type"::"RecordRenamed ori":
                AddDefinition(Definitions, 'oldPrimaryKey', 'object', 'Primary key before the rename');
        end;
    end;

    local procedure AddDefinition(var Definitions: JsonArray; Name: Text; Type: Text; Description: Text)
    var
        Definition: JsonObject;
    begin
        Definition.Add('name', Name);
        Definition.Add('type', Type);
        Definition.Add('description', Description);
        Definitions.Add(Definition);
    end;

    procedure BuildRequest(SetupCode: Code[20]; MainRecord: RecordRef; Values: JsonObject; var Data: JsonObject)
    var
        LineValues: JsonObject;
        Name: Text;
        Token: JsonToken;
    begin
        if not RecordCheck.GetLineValues(SetupCode, Values, LineValues) then
            exit;
        foreach Name in LineValues.Keys() do
            if Name = RecordCheck.KeyUnknownName() then
                Data.Remove('primaryKey')
            else begin
                LineValues.Get(Name, Token);
                Data.Add(Name, Token.Clone());
            end;
    end;

    procedure GetSample(SetupCode: Code[20]; var MainRecord: RecordRef; var Values: JsonObject): Boolean
    var
        Line: Record "Playbook Event ori";
    begin
        if not Line.Get(SetupCode) then
            exit(false);
        exit(RecordCheck.GetSample(Line, MainRecord, Values));
    end;

    procedure HasSetupPage(SetupCode: Code[20]): Boolean
    begin
        exit(true);
    end;

    procedure OpenSetup(SetupCode: Code[20])
    var
        RecordEventSetup: Record "Record Event Setup ori";
    begin
        if not RecordEventSetup.Get(SetupCode) then begin
            RecordEventSetup.Init();
            RecordEventSetup."Event Code" := SetupCode;
            RecordEventSetup.Insert(true);
            // The page is modal, and a modal page cannot open while a change is not saved.
            Commit();
        end;
        RecordEventSetup.SetRecFilter();
        Page.RunModal(Page::"Record Event Setup ori", RecordEventSetup);
    end;

    procedure GetSummary(SetupCode: Code[20]) Summary: Text
    var
        Line: Record "Playbook Event ori";
        RecordEventSetup: Record "Record Event Setup ori";
        RecordEventField: Record "Record Event Field ori";
        Captions: Text;
    begin
        if not RecordEventSetup.Get(SetupCode) then
            exit(NoTableLbl);
        if RecordEventSetup."Table No." = 0 then
            exit(NoTableLbl);
        Summary := RecordCheck.TableCaptionOf(RecordEventSetup."Table No.");
        RecordEventField.SetRange("Event Code", SetupCode);
        if RecordEventField.FindSet() then
            repeat
                if Captions <> '' then
                    Captions += ', ';
                Captions += RecordEventField.GetCaption();
            until RecordEventField.Next() = 0;
        if Captions <> '' then
            Summary := StrSubstNo(FieldsLbl, Summary, Captions);
        if RecordEventSetup."Starts to Match" and Line.Get(SetupCode) then
            if Line."Event Type" = Line."Event Type"::"RecordModified ori" then
                Summary := StrSubstNo(StartsLbl, Summary);
    end;

    /// <summary>The record events answer for their own table: a line for another table does not match.</summary>
    procedure CheckMatch(SetupCode: Code[20]; MainRecord: RecordRef; Values: JsonObject; var IsMatch: Boolean)
    var
        LineValues: JsonObject;
    begin
        if not RecordCheck.GetLineValues(SetupCode, Values, LineValues) then
            IsMatch := false;
    end;

    procedure CheckSettings(Line: Record "Playbook Event ori")
    begin
        RecordCheck.CheckSettings(Line);
    end;

    procedure GetSettings(SetupCode: Code[20]; var Settings: JsonObject)
    var
        RecordEventSetup: Record "Record Event Setup ori";
        RecordEventField: Record "Record Event Field ori";
        TableField: Record Field;
        AllObj: Record AllObjWithCaption;
        Names: JsonArray;
    begin
        if not RecordEventSetup.Get(SetupCode) then
            exit;
        Settings.Add('tableNo', RecordEventSetup."Table No.");
        if AllObj.Get(AllObj."Object Type"::Table, RecordEventSetup."Table No.") then
            Settings.Add('tableName', AllObj."Object Name");
        RecordEventField.SetRange("Event Code", SetupCode);
        if RecordEventField.FindSet() then
            repeat
                if TableField.Get(RecordEventSetup."Table No.", RecordEventField."Field No.") then
                    Names.Add(TableField.FieldName);
            until RecordEventField.Next() = 0;
        Settings.Add('fields', Names);
        Settings.Add('startsToMatch', RecordEventSetup."Starts to Match");
    end;

    /// <summary>Changes the settings that are given and keeps the others. The line is turned off, as on the page.</summary>
    procedure SetSettings(SetupCode: Code[20]; Settings: JsonObject)
    var
        RecordEventSetup: Record "Record Event Setup ori";
        Name: Text;
        Token: JsonToken;
        FieldNames: JsonArray;
        TableNo: Integer;
        HasFields: Boolean;
    begin
        if not RecordEventSetup.Get(SetupCode) then begin
            RecordEventSetup.Init();
            RecordEventSetup."Event Code" := SetupCode;
            RecordEventSetup.Insert(true);
        end;
        TableNo := RecordEventSetup."Table No.";
        foreach Name in Settings.Keys() do begin
            Settings.Get(Name, Token);
            case Name of
                'tableNo':
                    if not TryGetInteger(Token, TableNo) then
                        Error(UnknownSettingErr, Name);
                'tableName':
                    // The number wins, so what GetSettings returns can be written back.
                    if not Settings.Contains('tableNo') then
                        TableNo := FindTable(Name, Token);
                'fields':
                    begin
                        if not Token.IsArray() then
                            Error(UnknownSettingErr, Name);
                        FieldNames := Token.AsArray();
                        HasFields := true;
                    end;
                'startsToMatch':
                    if not TryGetBoolean(Token, RecordEventSetup."Starts to Match") then
                        Error(UnknownSettingErr, Name);
                else
                    Error(UnknownSettingErr, Name);
            end;
        end;
        RecordEventSetup.Validate("Table No.", TableNo);
        RecordEventSetup.Modify(true);
        if HasFields then
            SetFields(SetupCode, TableNo, FieldNames);
    end;

    local procedure SetFields(SetupCode: Code[20]; TableNo: Integer; FieldNames: JsonArray)
    var
        RecordEventField: Record "Record Event Field ori";
        TableField: Record Field;
        Token: JsonToken;
        FieldName: Text;
    begin
        RecordEventField.SetRange("Event Code", SetupCode);
        RecordEventField.DeleteAll(true);
        foreach Token in FieldNames do begin
            if not TryGetText(Token, FieldName) then
                Error(UnknownSettingErr, 'fields');
            TableField.SetRange(TableNo, TableNo);
            TableField.SetRange(FieldName, CopyStr(FieldName, 1, MaxStrLen(TableField.FieldName)));
            if not TableField.FindFirst() then
                Error(UnknownFieldErr, FieldName);
            RecordEventField.Init();
            RecordEventField."Event Code" := SetupCode;
            RecordEventField.Validate("Field No.", TableField."No.");
            if RecordEventField.Insert(true) then;
        end;
    end;

    local procedure FindTable(SettingName: Text; Token: JsonToken): Integer
    var
        AllObj: Record AllObjWithCaption;
        TableName: Text;
    begin
        if not TryGetText(Token, TableName) then
            Error(UnknownSettingErr, SettingName);
        AllObj.SetRange("Object Type", AllObj."Object Type"::Table);
        AllObj.SetRange("Object Name", CopyStr(TableName, 1, MaxStrLen(AllObj."Object Name")));
        if not AllObj.FindFirst() then
            Error(UnknownTableErr, TableName);
        exit(AllObj."Object ID");
    end;

    [TryFunction]
    local procedure TryGetInteger(Token: JsonToken; var Result: Integer)
    begin
        Result := Token.AsValue().AsInteger();
    end;

    [TryFunction]
    local procedure TryGetBoolean(Token: JsonToken; var Result: Boolean)
    begin
        Result := Token.AsValue().AsBoolean();
    end;

    [TryFunction]
    local procedure TryGetText(Token: JsonToken; var Result: Text)
    begin
        Result := Token.AsValue().AsText();
    end;

    /// <summary>Called while the line itself is saved or deleted, so nothing here may write to the line.</summary>
    procedure DeleteSettings(SetupCode: Code[20])
    var
        RecordEventSetup: Record "Record Event Setup ori";
        RecordEventField: Record "Record Event Field ori";
    begin
        RecordEventField.SetRange("Event Code", SetupCode);
        RecordEventField.DeleteAll(false);
        if RecordEventSetup.Get(SetupCode) then
            RecordEventSetup.Delete(false);
    end;
}
