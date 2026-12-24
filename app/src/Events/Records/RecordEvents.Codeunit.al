namespace Origo.Bifrost.Orchestrator;

using Microsoft.Utilities;
using Origo.Bifrost;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Threading;
using System.Utilities;

/// <summary>The four record events: what they send, their settings, which lines a changed record starts, and which tables and fields a line may use.</summary>
codeunit 10035534 "Record Events ori" implements "Bifrost Event ori", "Bifrost Event Setup ori", "Playbook Event Settings ori"
{
    Access = Internal;
    InherentPermissions = X;
    InherentEntitlements = X;

    var
        StoredRecord: RecordRef;
        StoredIsRead: Boolean;
        StoredIsFound: Boolean;
        NoTableErr: Label 'Select a table in the setup of line %1.', Comment = '%1 = line code|is-IS=Veldu töflu í uppsetningu línu %1.';
        TableMissingErr: Label 'Table %1 does not exist.', Comment = '%1 = table number|is-IS=Tafla %1 er ekki til.';
        BlockedTableErr: Label 'Table %1 cannot start a playbook. System, permission, configuration package, log and job queue tables, and the tables of Bifrost, are blocked.', Comment = '%1 = table caption|is-IS=Tafla %1 getur ekki ræst keðju. Lokað er á kerfistöflur, heimildatöflur, grunnstillingapakka, skráningar- og vinnsluraðartöflur og töflur Bifrastar.';
        RestrictedTableErr: Label 'Table %1 is restricted in Bifrost and cannot start a playbook.', Comment = '%1 = table caption|is-IS=Tafla %1 er takmörkuð í Bifröst og getur ekki ræst keðju.';
        RestrictedFieldErr: Label 'The field %1 is restricted in Bifrost and cannot be used.', Comment = '%1 = field caption|is-IS=Reiturinn %1 er takmarkaður í Bifröst og ekki er hægt að nota hann.';
        FieldMissingErr: Label 'Field %1 does not exist in the table.', Comment = '%1 = field number|is-IS=Reitur %1 er ekki til í töflunni.';
        FieldKindErr: Label 'The field %1 cannot be used, because it is calculated, a system field, or holds a picture or a large value.', Comment = '%1 = field caption|is-IS=Ekki er hægt að nota reitinn %1 þar sem hann er reiknaður, kerfisreitur eða geymir mynd eða stórt gildi.';
        NoFilterErr: Label 'Only When It Starts to Match needs a table filter on line %1.', Comment = '%1 = line code|is-IS=Aðeins þegar færslan byrjar að passa þarf töflusíu á línu %1.';
        SetupModeErr: Label 'A record event cannot be turned on while Setup Mode is active.', Comment = 'is-IS=Ekki er hægt að kveikja á færsluatburði á meðan uppsetningarhamur er virkur.';
        LinesTok: Label 'lines', Locked = true;
        KeyUnknownTok: Label 'keyUnknown', Locked = true;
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
        if not GetLineValues(SetupCode, Values, LineValues) then
            exit;
        foreach Name in LineValues.Keys() do
            if Name = KeyUnknownName() then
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
        exit(GetSample(Line, MainRecord, Values));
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
        Summary := TableCaptionOf(RecordEventSetup."Table No.");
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
        if not GetLineValues(SetupCode, Values, LineValues) then
            IsMatch := false;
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

    /// <summary>The kinds of change that an enabled line of this company watches in the table.</summary>
    [TryFunction]
    procedure TryGetWatched(TableNo: Integer; var Watched: List of [Integer])
    var
        RecordEventSetup: Record "Record Event Setup ori";
        Line: Record "Playbook Event ori";
    begin
        RecordEventSetup.SetCurrentKey("Table No.");
        RecordEventSetup.SetRange("Table No.", TableNo);
        if RecordEventSetup.FindSet() then
            repeat
                if Line.Get(RecordEventSetup."Event Code") then
                    if Line.Enabled then
                        Watched.Add(Line."Event Type".AsInteger());
            until RecordEventSetup.Next() = 0;
    end;

    /// <summary>The enabled lines for the table and the kind of change. This is the early exit of every change.</summary>
    [TryFunction]
    procedure TryFindLines(EventType: Enum "Bifrost Event Type ori"; RecRef: RecordRef; var LineCodes: List of [Code[20]])
    var
        RecordEventSetup: Record "Record Event Setup ori";
        Line: Record "Playbook Event ori";
    begin
        if RecRef.IsTemporary() then
            exit;
        RecordEventSetup.SetCurrentKey("Table No.");
        RecordEventSetup.SetRange("Table No.", RecRef.Number());
        if not RecordEventSetup.FindSet() then
            exit;
        // A record of another company does not concern the lines of this one.
        if RecRef.CurrentCompany() <> CompanyName() then
            exit;
        repeat
            if Line.Get(RecordEventSetup."Event Code") then
                if Line.Enabled and (Line."Event Type" = EventType) then
                    LineCodes.Add(Line.Code);
        until RecordEventSetup.Next() = 0;
    end;

    /// <summary>Tests the lines one by one. A fault skips only that line. Values gets the values of every line that matches.</summary>
    procedure Collect(LineCodes: List of [Code[20]]; EventType: Enum "Bifrost Event Type ori"; RecRef: RecordRef; xRecRef: RecordRef; var Values: JsonObject): Boolean
    var
        Line: Record "Playbook Event ori";
        Listener: Codeunit "Playbook Event Listener ori";
        LineValues: JsonObject;
        LineCode: Code[20];
        Matches: Boolean;
        AllLines: JsonObject;
    begin
        StoredIsRead := false;
        foreach LineCode in LineCodes do begin
            Clear(LineValues);
            Matches := false;
            if not TryCheckLine(LineCode, EventType, RecRef, xRecRef, Line, LineValues, Matches) then
                Listener.Skip(Line, 'check failed: ' + GetLastErrorCode())
            else
                if Matches then
                    AllLines.Add(LineCode, LineValues);
        end;
        if AllLines.Keys().Count() = 0 then
            exit(false);
        Values.Add(LinesTok, AllLines);
        exit(true);
    end;

    /// <summary>The values that Collect made for one line. False when the line did not match.</summary>
    procedure GetLineValues(SetupCode: Code[20]; Values: JsonObject; var LineValues: JsonObject): Boolean
    var
        AllLines: JsonToken;
        Token: JsonToken;
    begin
        if not Values.Get(LinesTok, AllLines) then
            exit(false);
        if not AllLines.IsObject() then
            exit(false);
        if not AllLines.AsObject().Get(SetupCode, Token) then
            exit(false);
        LineValues := Token.AsObject();
        exit(true);
    end;

    [TryFunction]
    local procedure TryCheckLine(LineCode: Code[20]; EventType: Enum "Bifrost Event Type ori"; RecRef: RecordRef; xRecRef: RecordRef; var Line: Record "Playbook Event ori"; var LineValues: JsonObject; var Matches: Boolean)
    var
        RecordEventSetup: Record "Record Event Setup ori";
        EventMgt: Codeunit "Playbook Event Mgt ori";
        ChangedFields: List of [Integer];
        IsModified: Boolean;
    begin
        Line.Get(LineCode);
        RecordEventSetup.Get(LineCode);
        // The new values are tested first: a record that does not match costs no database read.
        if not EventMgt.MatchesView(Line."Table View", RecRef) then
            exit;
        IsModified := EventType = EventType::"RecordModified ori";
        if IsModified then begin
            if not ReadStored(RecRef) then
                exit;
            if RecordEventSetup."Starts to Match" then
                if EventMgt.MatchesView(Line."Table View", StoredRecord) then
                    exit;
            if not FindChangedFields(LineCode, RecRef, ChangedFields) then
                exit;
        end;
        if IsRestrictedForUser(Line, RecRef) then
            exit;
        if IsModified then
            BuildValues(Line, EventType, StoredRecord, ChangedFields, LineValues)
        else
            BuildValues(Line, EventType, xRecRef, ChangedFields, LineValues);
        Matches := true;
    end;

    /// <summary>Inside the database trigger the stored record still has the values from before this change.</summary>
    local procedure ReadStored(RecRef: RecordRef): Boolean
    begin
        if StoredIsRead then
            exit(StoredIsFound);
        Clear(StoredRecord);
        StoredRecord.Open(RecRef.Number());
        StoredRecord.ReadIsolation(IsolationLevel::ReadCommitted);
        StoredIsFound := StoredRecord.Get(RecRef.RecordId());
        StoredIsRead := true;
        exit(StoredIsFound);
    end;

    /// <summary>The chosen fields that have changed, or every changed field when none is chosen.</summary>
    local procedure FindChangedFields(LineCode: Code[20]; RecRef: RecordRef; var ChangedFields: List of [Integer]): Boolean
    var
        RecordEventField: Record "Record Event Field ori";
        FldRef: FieldRef;
        Index: Integer;
    begin
        RecordEventField.SetRange("Event Code", LineCode);
        if RecordEventField.FindSet() then begin
            repeat
                if HasChanged(RecRef.Field(RecordEventField."Field No.")) then
                    ChangedFields.Add(RecordEventField."Field No.");
            until RecordEventField.Next() = 0;
            exit(ChangedFields.Count() > 0);
        end;
        for Index := 1 to RecRef.FieldCount() do begin
            FldRef := RecRef.FieldIndex(Index);
            if IsUsableField(FldRef) then
                if HasChanged(FldRef) then
                    ChangedFields.Add(FldRef.Number());
        end;
        exit(ChangedFields.Count() > 0);
    end;

    local procedure HasChanged(FldRef: FieldRef): Boolean
    begin
        exit(Format(FldRef.Value(), 0, 9) <> Format(StoredRecord.Field(FldRef.Number()).Value(), 0, 9));
    end;

    local procedure IsUsableField(FldRef: FieldRef): Boolean
    begin
        if FldRef.Number() >= SystemFieldsFrom() then
            exit(false);
        if FldRef.Class() <> FieldClass::Normal then
            exit(false);
        exit(not (FldRef.Type() in [FieldType::Blob, FieldType::Media, FieldType::MediaSet]));
    end;

    /// <summary>Foundation's rules for the user who changes the record. Asked only after the match.</summary>
    local procedure IsRestrictedForUser(Line: Record "Playbook Event ori"; RecRef: RecordRef): Boolean
    var
        TempArgument: Record "Message Argument ori" temporary;
        EventView: Codeunit "Playbook Event View ori";
        Listener: Codeunit "Playbook Event Listener ori";
        KeyFields: KeyRef;
        FieldNos: List of [Integer];
        FieldNo: Integer;
        Index: Integer;
    begin
        if TempArgument.IsTableReadRestrictedForDataRecords(RecRef.Number()) then begin
            Listener.Skip(Line, 'the table is restricted for the user');
            exit(true);
        end;
        if Line."Table View" <> '' then
            FieldNos.AddRange(EventView.GetFilterFields(Line."Table View", RecRef.Number()));
        KeyFields := RecRef.KeyIndex(1);
        for Index := 1 to KeyFields.FieldCount() do
            FieldNos.Add(KeyFields.FieldIndex(Index).Number());
        foreach FieldNo in FieldNos do
            if TempArgument.IsFieldReadRestricted(RecRef.Number(), FieldNo) then begin
                Listener.Skip(Line, StrSubstNo(RestrictedKeyTok, FieldNo));
                exit(true);
            end;
        exit(false);
    end;

    /// <summary>OldRecord is the stored record (modified), the deleted record, or the record with the old key (renamed).</summary>
    local procedure BuildValues(Line: Record "Playbook Event ori"; EventType: Enum "Bifrost Event Type ori"; OldRecord: RecordRef; ChangedFields: List of [Integer]; var LineValues: JsonObject)
    var
        RecordEventField: Record "Record Event Field ori";
        EventMgt: Codeunit "Playbook Event Mgt ori";
        SetupMode: Codeunit "Bifrost Setup Mode ori";
        ChosenValues: JsonObject;
        Names: JsonArray;
        FieldNo: Integer;
        SendValues: Boolean;
    begin
        // Setup Mode also opens personal data, so it never adds a value to the request.
        SendValues := not SetupMode.IsActive();
        RecordEventField.SetRange("Event Code", Line.Code);
        case EventType of
            EventType::"RecordInserted ori":
                if HasUnknownNumber(OldRecord) then
                    LineValues.Add(KeyUnknownTok, true);
            EventType::"RecordModified ori":
                begin
                    foreach FieldNo in ChangedFields do
                        if IsFieldAllowed(Line, OldRecord.Number(), FieldNo) then begin
                            Names.Add(EventMgt.JsonName(OldRecord.Field(FieldNo)));
                            // Old values are sent only for fields that somebody chose.
                            RecordEventField.SetRange("Field No.", FieldNo);
                            if SendValues and not RecordEventField.IsEmpty() then
                                EventMgt.AddFieldValue(ChosenValues, OldRecord.Field(FieldNo));
                        end;
                    LineValues.Add('changedFields', Names);
                    LineValues.Add('oldValues', ChosenValues);
                end;
            EventType::"RecordDeleted ori":
                begin
                    if SendValues then
                        if RecordEventField.FindSet() then
                            repeat
                                if IsFieldAllowed(Line, OldRecord.Number(), RecordEventField."Field No.") then
                                    EventMgt.AddFieldValue(ChosenValues, OldRecord.Field(RecordEventField."Field No."));
                            until RecordEventField.Next() = 0;
                    LineValues.Add('values', ChosenValues);
                end;
            EventType::"RecordRenamed ori":
                LineValues.Add('oldPrimaryKey', EventMgt.PrimaryKeyOf(OldRecord));
        end;
    end;

    /// <summary>
    /// The database numbers a record after the trigger, so an AutoIncrement key is still 0 here. The platform does not tell which
    /// fields are numbered, so any whole number that is 0 in the key counts as not known, and only the SystemId is sent.
    /// </summary>
    local procedure HasUnknownNumber(NewRecord: RecordRef): Boolean
    var
        KeyFields: KeyRef;
        Number: BigInteger;
        Index: Integer;
    begin
        KeyFields := NewRecord.KeyIndex(1);
        for Index := 1 to KeyFields.FieldCount() do
            if KeyFields.FieldIndex(Index).Type() in [FieldType::Integer, FieldType::BigInteger] then begin
                Number := KeyFields.FieldIndex(Index).Value();
                if Number = 0 then
                    exit(true);
            end;
        exit(false);
    end;

    /// <summary>Marks an inserted record whose key is not known yet. Never sent to a playbook.</summary>
    procedure KeyUnknownName(): Text
    begin
        exit(KeyUnknownTok);
    end;

    local procedure IsFieldAllowed(Line: Record "Playbook Event ori"; TableNo: Integer; FieldNo: Integer): Boolean
    var
        TempArgument: Record "Message Argument ori" temporary;
        Listener: Codeunit "Playbook Event Listener ori";
    begin
        if not TempArgument.IsFieldReadRestricted(TableNo, FieldNo) then
            exit(true);
        Listener.Skip(Line, StrSubstNo(LeftOutTok, FieldNo));
        exit(false);
    end;

    /// <summary>An example for the preview, made from a stored record as if every chosen field had changed.</summary>
    procedure GetSample(Line: Record "Playbook Event ori"; var MainRecord: RecordRef; var Values: JsonObject): Boolean
    var
        RecordEventSetup: Record "Record Event Setup ori";
        RecordEventField: Record "Record Event Field ori";
        LineValues: JsonObject;
        AllLines: JsonObject;
        ChangedFields: List of [Integer];
    begin
        if not RecordEventSetup.Get(Line.Code) then
            exit(false);
        if RecordEventSetup."Table No." = 0 then
            exit(false);
        CheckTable(RecordEventSetup."Table No.");
        MainRecord.Open(RecordEventSetup."Table No.");
        if Line."Table View" <> '' then
            // tableView validated by the caller
            MainRecord.SetView(Line."Table View");
        if not MainRecord.FindFirst() then
            exit(false);
        if IsRestrictedForUser(Line, MainRecord) then
            exit(false);
        RecordEventField.SetRange("Event Code", Line.Code);
        if RecordEventField.FindSet() then
            repeat
                ChangedFields.Add(RecordEventField."Field No.");
            until RecordEventField.Next() = 0;
        BuildValues(Line, Line."Event Type", MainRecord, ChangedFields, LineValues);
        AllLines.Add(Line.Code, LineValues);
        Values.Add(LinesTok, AllLines);
        exit(true);
    end;

    /// <summary>Errors when the settings of the line do not allow it to be turned on.</summary>
    procedure CheckSettings(Line: Record "Playbook Event ori")
    var
        RecordEventSetup: Record "Record Event Setup ori";
        RecordEventField: Record "Record Event Field ori";
        SetupMode: Codeunit "Bifrost Setup Mode ori";
    begin
        if not RecordEventSetup.Get(Line.Code) then
            Error(NoTableErr, Line.Code);
        if RecordEventSetup."Table No." = 0 then
            Error(NoTableErr, Line.Code);
        if SetupMode.IsActive() then
            Error(SetupModeErr);
        CheckTable(RecordEventSetup."Table No.");
        CheckKeyFields(RecordEventSetup."Table No.");
        if (Line."Event Type" = Line."Event Type"::"RecordModified ori") and RecordEventSetup."Starts to Match" and (Line."Table View" = '') then
            Error(NoFilterErr, Line.Code);
        RecordEventField.SetRange("Event Code", Line.Code);
        if RecordEventField.FindSet() then
            repeat
                CheckField(RecordEventSetup."Table No.", RecordEventField."Field No.");
            until RecordEventField.Next() = 0;
    end;

    /// <summary>Errors when records of the table may not start a playbook.</summary>
    procedure CheckTable(TableNo: Integer)
    var
        TableMetadata: Record "Table Metadata";
        TempArgument: Record "Message Argument ori" temporary;
    begin
        if IsBlockedTable(TableNo) then
            Error(BlockedTableErr, TableCaptionOf(TableNo));
        if not TableMetadata.Get(TableNo) then
            Error(TableMissingErr, TableNo);
        if (TableMetadata.TableType <> TableMetadata.TableType::Normal) or (TableMetadata.ObsoleteState = TableMetadata.ObsoleteState::Removed) then
            Error(BlockedTableErr, TableCaptionOf(TableNo));
        if TempArgument.IsTableReadRestrictedForDataRecords(TableNo) then
            Error(RestrictedTableErr, TableCaptionOf(TableNo));
    end;

    local procedure CheckKeyFields(TableNo: Integer)
    var
        RecRef: RecordRef;
        KeyFields: KeyRef;
        Index: Integer;
    begin
        RecRef.Open(TableNo, true);
        KeyFields := RecRef.KeyIndex(1);
        for Index := 1 to KeyFields.FieldCount() do
            CheckNotRestricted(TableNo, KeyFields.FieldIndex(Index));
    end;

    /// <summary>Errors when the field cannot be chosen.</summary>
    procedure CheckField(TableNo: Integer; FieldNo: Integer)
    var
        RecRef: RecordRef;
    begin
        if TableNo = 0 then
            Error(TableMissingErr, TableNo);
        RecRef.Open(TableNo, true);
        if not RecRef.FieldExist(FieldNo) then
            Error(FieldMissingErr, FieldNo);
        if not IsUsableField(RecRef.Field(FieldNo)) then
            Error(FieldKindErr, RecRef.Field(FieldNo).Caption());
        CheckNotRestricted(TableNo, RecRef.Field(FieldNo));
    end;

    /// <summary>Errors when Foundation restricts the field for the current user.</summary>
    procedure CheckNotRestricted(TableNo: Integer; FldRef: FieldRef)
    var
        TempArgument: Record "Message Argument ori" temporary;
    begin
        if TempArgument.IsFieldReadRestricted(TableNo, FldRef.Number()) then
            Error(RestrictedFieldErr, FldRef.Caption());
    end;

    /// <summary>Tables that never start a playbook, also in Setup Mode. The Copy Table deny-list is part of it.</summary>
    procedure IsBlockedTable(TableNo: Integer): Boolean
    var
        CopyMappingCheck: Codeunit "Copy Mapping Check ori";
    begin
        if TableNo >= 2000000000 then
            exit(true);
        case TableNo of
            10035485 .. 10035634, // Bifrost Orchestrator
            10077885 .. 10078384, // Bifrost Foundation
            Database::"Config. Questionnaire" .. Database::"Config. Record For Processing",
            Database::"Change Log Setup" .. Database::"Change Log Entry",
            Database::"Job Queue Category",
            9066, // Job Queue Notification Setup
            9067, // Job Queue Notified Admin
            Database::"Job Queue Entry",
            Database::"Job Queue Log Entry",
            Database::"Error Message",
            Database::"Error Message Register",
            Database::"Activity Log":
                exit(true);
        end;
        exit(CopyMappingCheck.IsDeniedTarget(TableNo));
    end;

    /// <summary>Ledger entry tables are allowed, but the page warns: a posting can change many of them.</summary>
    procedure IsLedgerTable(TableNo: Integer): Boolean
    var
        AllObj: Record AllObjWithCaption;
    begin
        AllObj.SetLoadFields("Object Name");
        if not AllObj.Get(AllObj."Object Type"::Table, TableNo) then
            exit(false);
        if AllObj."Object Name".Contains('Ledger Entry') or AllObj."Object Name".Contains('Ledg. Entry') then
            exit(true);
        exit(AllObj."Object Name" in ['G/L Entry', 'VAT Entry', 'Value Entry', 'Warehouse Entry', 'Item Application Entry']);
    end;

    procedure TableCaptionOf(TableNo: Integer): Text
    var
        AllObj: Record AllObjWithCaption;
    begin
        AllObj.SetLoadFields("Object Caption");
        if AllObj.Get(AllObj."Object Type"::Table, TableNo) then
            exit(AllObj."Object Caption");
        exit(Format(TableNo));
    end;

    local procedure SystemFieldsFrom(): Integer
    begin
        exit(2000000000);
    end;

    var
        RestrictedKeyTok: Label 'field %1 of the filter or the primary key is restricted for the user', Locked = true;
        LeftOutTok: Label 'field %1 is restricted for the user and was left out', Locked = true;
}
