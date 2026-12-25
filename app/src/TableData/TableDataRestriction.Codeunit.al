namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;
using System.Reflection;

/// <summary>Shared, uncached access decisions for Table Data Management under the calling user's permissions.</summary>
codeunit 10035492 "Table Data Restriction ori"
{
    Access = Internal;

    var
        TableNotFoundErr: Label 'Table %1 does not exist.', Comment = '%1 = table number, is-IS=Tafla %1 er ekki til.';
        ReadRestrictedErr: Label 'Table %1 (%2) cannot be read by the table data export. You have no access through Bifrost restrictions or table permissions.', Comment = '%1 = table number, %2 = table name, is-IS=Útflutningur töflugagna getur ekki lesið töflu %1 (%2). Þú hefur ekki aðgang vegna Bifröst-takmarkana eða töfluheimilda.';
        WriteRestrictedErr: Label 'Table %1 (%2) cannot be written by the table data import. Access is restricted by Bifrost or table permissions.', Comment = '%1 = table number, %2 = table name, is-IS=Innflutningur töflugagna getur ekki skrifað í töflu %1 (%2). Aðgangur er takmarkaður af Bifröst eða töfluheimildum.';
        InsertRestrictedErr: Label 'A new row cannot be inserted into table %1 (%2). Access is restricted by Bifrost.', Comment = '%1 = table number, %2 = table name, is-IS=Ekki er hægt að bæta nýrri línu við töflu %1 (%2). Aðgangur er takmarkaður af Bifröst.';
        FieldRestrictedErr: Label 'Field %1 is restricted by Bifrost and cannot be edited.', Comment = '%1 = field name, is-IS=Reiturinn %1 er takmarkaður af Bifröst og honum má ekki breyta.';
        NotExportedMsg: Label 'Not exported (restricted tables): %1', Comment = '%1 = table names, is-IS=Ekki flutt út (takmarkaðar töflur): %1';

    /// <summary>Whether Foundation restricts reading this table, without naming the restricting app.</summary>
    internal procedure IsReadRestricted(TableNo: Integer): Boolean
    var
        TempArgument: Record "Message Argument ori" temporary;
    begin
        exit(TempArgument.IsTableReadRestrictedForDataRecords(TableNo));
    end;

    /// <summary>Whether Foundation restricts writing this table. Force is always false.</summary>
    internal procedure IsWriteRestricted(TableNo: Integer): Boolean
    var
        TempArgument: Record "Message Argument ori" temporary;
    begin
        exit(TempArgument.IsTableWriteRestrictedForDataRecords(TableNo, false));
    end;

    /// <summary>Returns the user's BC table permission without reading a row.</summary>
    internal procedure HasPermission(TableNo: Integer; ForWrite: Boolean) Allowed: Boolean
    var
        RecRef: RecordRef;
    begin
        if not TryOpen(TableNo, RecRef) then
            exit(false);
        if ForWrite then
            Allowed := RecRef.WritePermission()
        else
            Allowed := RecRef.ReadPermission();
        RecRef.Close();
    end;

    /// <summary>Whether the calling user can read the table through Foundation and BC.</summary>
    internal procedure CanReadTable(TableNo: Integer): Boolean
    begin
        if IsReadRestricted(TableNo) then
            exit(false);
        exit(HasPermission(TableNo, false));
    end;

    /// <summary>Whether a readable table can also be written through Foundation and BC.</summary>
    internal procedure CanWriteTable(TableNo: Integer): Boolean
    begin
        if not CanReadTable(TableNo) then
            exit(false);
        if IsWriteRestricted(TableNo) then
            exit(false);
        exit(HasPermission(TableNo, true));
    end;

    /// <summary>Whether a new row may be inserted with neither Force nor identity insert.</summary>
    internal procedure CanInsert(RecRef: RecordRef): Boolean
    var
        TempArgument: Record "Message Argument ori" temporary;
    begin
        if not CanWriteTable(RecRef.Number()) then
            exit(false);
        exit(not TempArgument.IsTableInsertRestrictedForDataRecords(RecRef.Number(), RecRef, false, false));
    end;

    /// <summary>Whether Foundation allows the field to be read. Callers check the table first.</summary>
    internal procedure CanReadField(TableNo: Integer; FieldNo: Integer): Boolean
    var
        TempArgument: Record "Message Argument ori" temporary;
    begin
        exit(not TempArgument.IsFieldReadRestricted(TableNo, FieldNo));
    end;

    /// <summary>Whether a normal field is readable and passes the public Foundation field-write policy.</summary>
    internal procedure CanWriteField(TableNo: Integer; FieldNo: Integer): Boolean
    var
        TableField: Record Field;
        WritePolicy: Codeunit "Write Policy ori";
    begin
        if not CanReadField(TableNo, FieldNo) then
            exit(false);
        if not TableField.Get(TableNo, FieldNo) then
            exit(false);
        if TableField.Class <> TableField.Class::Normal then
            exit(false);
        exit(not WritePolicy.IsFieldWriteRestrictedForDataRecords(TableNo, FieldNo));
    end;

    /// <summary>Checks the stored value for write-once fields without reading a hidden value.</summary>
    internal procedure CanWriteValue(RecRef: RecordRef; FieldNo: Integer; AllowPrimaryKey: Boolean): Boolean
    var
        TempArgument: Record "Message Argument ori" temporary;
        TableField: Record Field;
        BlankRecord: RecordRef;
        Allowed: Boolean;
    begin
        if not CanWriteTable(RecRef.Number()) then
            exit(false);
        if FieldNo >= 2000000000 then
            exit(false);
        if not CanWriteField(RecRef.Number(), FieldNo) then
            exit(false);
        TableField.Get(RecRef.Number(), FieldNo);
        if TableField.IsPartOfPrimaryKey and not AllowPrimaryKey then
            exit(false);
        if not TempArgument.IsFieldWriteOnceForDataRecords(RecRef.Number(), FieldNo, false) then
            exit(true);
        if RecRef.Field(FieldNo).Type() in [FieldType::BLOB, FieldType::Media, FieldType::MediaSet] then
            exit(false);
        BlankRecord.Open(RecRef.Number());
        Allowed := Format(RecRef.Field(FieldNo).Value(), 0, 9) = Format(BlankRecord.Field(FieldNo).Value(), 0, 9);
        BlankRecord.Close();
        exit(Allowed);
    end;

    /// <summary>Refuses access before callers read any row.</summary>
    internal procedure AssertReadable(TableNo: Integer)
    var
        TempArgument: Record "Message Argument ori" temporary;
    begin
        if not CanReadTable(TableNo) then
            Error(ErrorInfo.Create(TempArgument.GetRestrictedTableErrorText(TableNo, StrSubstNo(ReadRestrictedErr, TableNo, TableName(TableNo)), false)));
    end;

    /// <summary>Refuses access before callers read or write any row.</summary>
    internal procedure AssertWritable(TableNo: Integer)
    var
        TempArgument: Record "Message Argument ori" temporary;
    begin
        if not CanWriteTable(TableNo) then
            Error(ErrorInfo.Create(TempArgument.GetRestrictedTableErrorText(TableNo, StrSubstNo(WriteRestrictedErr, TableNo, TableName(TableNo)), true)));
    end;

    /// <summary>Refuses an insert before a new row is persisted.</summary>
    internal procedure AssertInsertable(RecRef: RecordRef)
    var
        TempArgument: Record "Message Argument ori" temporary;
    begin
        if not CanInsert(RecRef) then
            Error(ErrorInfo.Create(TempArgument.GetRestrictedTableErrorText(RecRef.Number(), StrSubstNo(InsertRestrictedErr, RecRef.Number(), RecRef.Name()), true)));
    end;

    /// <summary>Refuses an individual field with a bilingual, per-field error before deserialization.</summary>
    internal procedure AssertFieldWritable(RecRef: RecordRef; FieldNo: Integer; AllowPrimaryKey: Boolean)
    begin
        if not CanWriteValue(RecRef, FieldNo, AllowPrimaryKey) then
            Error(ErrorInfo.Create(StrSubstNo(FieldRestrictedErr, RecRef.Field(FieldNo).Name())));
    end;

    /// <summary>
    /// Refuses a field that the current user may not write under Foundation's full field policy, which includes the user's own
    /// rows in Bifrost Field Access. The row writer refuses those only when a cell holds a value (#480).
    /// </summary>
    internal procedure AssertNoUserWriteRestriction(TableNo: Integer; FieldNo: Integer; FieldName: Text)
    var
        TempArgument: Record "Message Argument ori" temporary;
    begin
        if TempArgument.IsFieldWriteRestricted(TableNo, FieldNo) then
            Error(ErrorInfo.Create(StrSubstNo(FieldRestrictedErr, FieldName)));
    end;

    /// <summary>Checks every mapped JSON key before deserialization, including blank option values.</summary>
    internal procedure AssertFieldsWritable(RecRef: RecordRef; Fields: JsonObject)
    var
        Field: Record Field;
        TableDataMgt: Codeunit "Table Data Mgt ori";
    begin
        Field.SetRange(TableNo, RecRef.Number());
        Field.SetLoadFields(TableNo, "No.", FieldName);
        if Field.FindSet() then
            repeat
                if Fields.Contains(TableDataMgt.GetJsonKey(Field.FieldName)) then
                    // Audit metadata in an exported envelope is ignored by the serializer, not assigned.
                    // It still must pass the same Foundation read/write policy as any imported key.
                    if Field."No." >= 2000000000 then begin
                        if not CanWriteField(RecRef.Number(), Field."No.") then
                            Error(ErrorInfo.Create(StrSubstNo(FieldRestrictedErr, Field.FieldName)));
                    end else
                        AssertFieldWritable(RecRef, Field."No.", true);
            until Field.Next() = 0;
    end;

    /// <summary>Builds the temporary metadata list without eagerly probing every table.</summary>
    internal procedure LoadTables(var Tables: Record "Table Metadata" temporary)
    var
        Metadata: Record "Table Metadata";
    begin
        Metadata.SetRange(TableType, Metadata.TableType::Normal);
        Metadata.SetFilter(ObsoleteState, '%1|%2', Metadata.ObsoleteState::No, Metadata.ObsoleteState::Pending);
        if Metadata.FindSet() then
            repeat
                Tables := Metadata;
                Tables.Insert();
            until Metadata.Next() = 0;
    end;

    /// <summary>Evaluates all rows only when the user asks to hide restricted tables; default listing stays lazy.</summary>
    internal procedure FilterReadable(var Tables: Record "Table Metadata" temporary; HideRestricted: Boolean)
    begin
        Tables.MarkedOnly(false);
        if HideRestricted then begin
            if Tables.FindSet() then
                repeat
                    Tables.Mark(CanReadTable(Tables.ID));
                until Tables.Next() = 0;
            Tables.MarkedOnly(true);
        end;
    end;

    /// <summary>Refuses a single-table export, or records a restricted table to skip in a multi-table export.</summary>
    internal procedure IncludeExport(TableNo: Integer; MultipleTables: Boolean; var NotExported: Text): Boolean
    begin
        if CanReadTable(TableNo) then
            exit(true);
        if not MultipleTables then
            AssertReadable(TableNo);
        if NotExported <> '' then
            NotExported += ', ';
        NotExported += TableName(TableNo);
        exit(false);
    end;

    /// <summary>Shows the names of tables deliberately skipped, without revealing restriction ownership.</summary>
    internal procedure ShowNotExported(NotExported: Text)
    begin
        if NotExported <> '' then
            Message(NotExportedMsg, NotExported);
    end;

    local procedure TableName(TableNo: Integer): Text
    var
        AllObj: Record AllObjWithCaption;
    begin
        AllObj.SetLoadFields("Object Name");
        if not AllObj.Get(AllObj."Object Type"::Table, TableNo) then
            Error(ErrorInfo.Create(StrSubstNo(TableNotFoundErr, TableNo)));
        exit(AllObj."Object Name");
    end;

    [TryFunction]
    local procedure TryOpen(TableNo: Integer; var RecRef: RecordRef)
    begin
        RecRef.Open(TableNo);
    end;
}
