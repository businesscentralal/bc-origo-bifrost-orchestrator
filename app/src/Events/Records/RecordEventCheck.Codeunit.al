namespace Origo.Bifrost.Orchestrator;

using Microsoft.Utilities;
using Origo.Bifrost;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Threading;
using System.Utilities;

/// <summary>Decides which lines a changed record starts, and which tables and fields a line may use. Writes nothing.</summary>
codeunit 10035515 "Record Event Check ori"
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
