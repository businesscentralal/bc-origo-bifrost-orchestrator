namespace Origo.Bifrost.Orchestrator.Test;

using Microsoft.Utilities;
using Origo.Bifrost.Orchestrator;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;
using System.Utilities;

/// <summary>
/// Story #261 (Table Data Management port of Tools for Power Users): the original JSON file shape both ways (AC03), Excel
/// export and import (AC04), the Foundation guards on edit, delete and import (AC05) and the access gating (AC06).
/// </summary>
codeunit 96449 "Table Data Mgmt Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        RestrictionFixture: Codeunit "Library Orchestrator";
        WasActivated: Boolean;
        CoverageAdded: Boolean;
        ChildCoverageAdded: Boolean;
        RowCoverageAdded: Boolean;
        FixtureBound: Boolean;
        RestrictedFieldHidden: Boolean;
        RowCodeTok: Label 'X480-ROW', Locked = true;

    /// <summary>AC03: an export has the original shape, { "TableName": [ { RecordSystemId, PrimaryKeyFields, Fields } ] }.</summary>
    [Test]
    procedure AC03_ExportUsesOriginalFileShape()
    var
        TempFilter: Record "Table Data Edit ori" temporary;
        JsonMgt: Codeunit "Table Data JSON Mgt ori";
        Rows: JsonArray;
        Row: JsonObject;
        Token: JsonToken;
    begin
        Setup();
        InsertMarker('TJD-A');
        Rows := JsonMgt.ExportRows(Database::"Test Run Marker", false, '', TempFilter);
        Assert.AreEqual('TestRunMarker', JsonMgt.GetFileKey(Database::"Test Run Marker"), 'File key');
        Assert.AreEqual(1, Rows.Count(), 'One row');
        Rows.Get(0, Token);
        Row := Token.AsObject();
        Assert.IsTrue(Row.Contains('RecordSystemId'), 'RecordSystemId');
        Assert.IsTrue(Row.Contains('PrimaryKeyFields'), 'PrimaryKeyFields');
        Assert.IsTrue(Row.Contains('Fields'), 'Fields');
        Assert.IsFalse(Row.Contains('CreatedAt'), 'No audit fields without Show Audit Fields');
        Assert.IsTrue(Row.AsToken().AsObject().SelectToken('Fields.Source', Token), 'Source field');
        Assert.AreEqual('TJD-A', Token.AsValue().AsText(), 'Source value');
        Rows := JsonMgt.ExportRows(Database::"Test Run Marker", true, '', TempFilter);
        Rows.Get(0, Token);
        Assert.IsTrue(Token.AsObject().Contains('ModifiedAt'), 'Audit fields with Show Audit Fields');
        TearDown();
    end;

    /// <summary>AC03: a file in the original's format (fixture) imports, and the Orchestrator export imports back after a delete.</summary>
    [Test]
    procedure AC03_OriginalFixtureAndRoundTripImport()
    var
        TempFilter: Record "Table Data Edit ori" temporary;
        Child: Record "Test Copy Child ori";
        JsonMgt: Codeunit "Table Data JSON Mgt ori";
        Source: JsonObject;
        Rows: JsonArray;
        Inserted: Integer;
        Modified: Integer;
        Failed: Integer;
    begin
        Setup();
        // [GIVEN] A file as the original tool writes it
        Source.ReadFrom(FixtureText());
        // [WHEN] It is imported
        Assert.IsTrue(JsonMgt.ImportRows(Database::"Test Copy Child ori", Source, Inserted, Modified, Failed), 'The file holds the table');
        // [THEN] The record is inserted
        Assert.AreEqual(1, Inserted, 'Inserted');
        Assert.AreEqual(0, Failed, 'Failed');
        Child.Get('TJD-FIXTURE');
        Assert.AreEqual(12, Child.Amount, 'Fixture value');
        // [WHEN] The file is imported again with a changed value, the record is modified
        Source.ReadFrom(FixtureText().Replace(':12', ':15'));
        JsonMgt.ImportRows(Database::"Test Copy Child ori", Source, Inserted, Modified, Failed);
        Assert.AreEqual(1, Modified, 'Modified');
        Child.Get('TJD-FIXTURE');
        Assert.AreEqual(15, Child.Amount, 'Changed value');
        // [WHEN] Our own export is written back after the record was deleted
        Rows := JsonMgt.ExportRows(Database::"Test Copy Child ori", false, '', TempFilter);
        Clear(Source);
        Source.Add(JsonMgt.GetFileKey(Database::"Test Copy Child ori"), Rows);
        Child.Delete(true);
        JsonMgt.ImportRows(Database::"Test Copy Child ori", Source, Inserted, Modified, Failed);
        // [THEN] It is recreated
        Assert.AreEqual(1, Inserted, 'Re-inserted');
        Assert.IsTrue(Child.Get('TJD-FIXTURE'), 'Round trip');
        Child.Delete(true);
        TearDown();
    end;

    /// <summary>AC04: a table exported to Excel imports again through the preview-less path.</summary>
    [Test]
    procedure AC04_ExcelExportAndImport()
    var
        TempFilter: Record "Table Data Edit ori" temporary;
        Marker: Record "Test Run Marker";
        ExcelExport: Codeunit "Table Data Excel Export ori";
        ExcelImport: Codeunit "Table Data Excel Import ori";
        TempBlob: Codeunit "Temp Blob";
        InStr: InStream;
        Inserted: Integer;
        Modified: Integer;
        Failed: Integer;
    begin
        Setup();
        InsertMarker('TJD-XLS');
        ExcelExport.BuildWorkbook(Database::"Test Run Marker", false, '', TempFilter, TempBlob, false);
        Assert.IsTrue(TempBlob.HasValue(), 'A workbook is written');
        Marker.SetRange(Source, 'TJD-XLS');
        Marker.FindFirst();
        Marker.Delete();
        TempBlob.CreateInStream(InStr);
        ExcelImport.ImportStream(Database::"Test Run Marker", 'Marker', InStr, false, Inserted, Modified, Failed);
        Assert.AreEqual(1, Inserted, 'Inserted from Excel');
        Assert.AreEqual(0, Failed, 'No refused rows');
        Marker.Reset();
        Marker.SetRange(Source, 'TJD-XLS');
        Assert.AreEqual(1, Marker.Count(), 'The row is back');
        TearDown();
    end;

    /// <summary>AC05: a write-restricted table refuses a cell save, a delete and a JSON or Excel import; nothing is written.</summary>
    [Test]
    procedure AC05_WriteRestrictedTableRefusesEveryWrite()
    var
        TempFilter: Record "Table Data Edit ori" temporary;
        Marker: Record "Test Run Marker";
        EditMgt: Codeunit "Table Data Edit Mgt ori";
        JsonMgt: Codeunit "Table Data JSON Mgt ori";
        ExcelExport: Codeunit "Table Data Excel Export ori";
        ExcelImport: Codeunit "Table Data Excel Import ori";
        Restrictions: Codeunit "Library Orchestrator";
        TempBlob: Codeunit "Temp Blob";
        Source: JsonObject;
        InStr: InStream;
        Inserted: Integer;
        Modified: Integer;
        Failed: Integer;
    begin
        Setup();
        InsertMarker('TJD-GUARD');
        Marker.SetRange(Source, 'TJD-GUARD');
        Marker.FindFirst();
        ExcelExport.BuildWorkbook(Database::"Test Run Marker", false, '', TempFilter, TempBlob, false);
        Commit();
        Restrictions.SetTableDataRestrictions(false, true);
        BindSubscription(Restrictions);
        Assert.IsFalse(EditMgt.CheckIfWritePermissionsExistForTheUser(Database::"Test Run Marker"), 'Edit is disabled');
        asserterror EditMgt.SaveCell(Database::"Test Run Marker", Marker.SystemId, Marker.FieldNo(Source), 'TJD-CHANGED');
        Assert.ExpectedError(SessionText('cannot be written by the table data import', 'Innflutningur töflugagna getur ekki skrifað í töflu'));
        asserterror EditMgt.DeleteRecord(Database::"Test Run Marker", Marker.SystemId);
        Assert.ExpectedError(SessionText('cannot be written by the table data import', 'Innflutningur töflugagna getur ekki skrifað í töflu'));
        Source.ReadFrom(MarkerFixtureText());
        asserterror JsonMgt.ImportRows(Database::"Test Run Marker", Source, Inserted, Modified, Failed);
        Assert.ExpectedError(SessionText('cannot be written by the table data import', 'Innflutningur töflugagna getur ekki skrifað í töflu'));
        TempBlob.CreateInStream(InStr);
        asserterror ExcelImport.ImportStream(Database::"Test Run Marker", 'Marker', InStr, false, Inserted, Modified, Failed);
        Assert.ExpectedError(SessionText('cannot be written by the table data import', 'Innflutningur töflugagna getur ekki skrifað í töflu'));
        UnbindSubscription(Restrictions);
        Marker.Get(Marker."Entry No.");
        Assert.AreEqual('TJD-GUARD', Marker.Source, 'The record is unchanged');
        Assert.IsFalse(Marker.Get(9001), 'The imported row was not written');
        TearDown();
        Commit();
    end;

    /// <summary>AC05: a read-restricted field has no column in the grid and refused as a save.</summary>
    [Test]
    procedure AC05_ReadRestrictedFieldIsOmittedFromGrid()
    var
        Marker: Record "Test Run Marker";
        TempEdit: Record "Table Data Edit ori" temporary;
        EditMgt: Codeunit "Table Data Edit Mgt ori";
        Restrictions: Codeunit "Library Orchestrator";
        CellData: array[1000] of Text[250];
        ColumnField: array[1000] of Integer;
        Ordinal: Integer;
        Index: Integer;
    begin
        Setup();
        InsertMarker('TJD-HIDDEN');
        Marker.SetRange(Source, 'TJD-HIDDEN');
        Marker.FindFirst();
        TempEdit."Table ID" := Database::"Test Run Marker";
        TempEdit."Entry No." := 1;
        TempEdit."Record System Id" := Marker.SystemId;
        TempEdit.Insert();
        Restrictions.SetTableDataRestrictions(true, false);
        BindSubscription(Restrictions);
        EditMgt.GetColumnValues(Ordinal, CellData, ColumnField, TempEdit, false);
        for Index := 1 to Ordinal do begin
            Assert.AreNotEqual('TJD-HIDDEN', CellData[Index], 'Restricted value is not shown');
            Assert.AreNotEqual(Marker.FieldNo(Source), ColumnField[Index], 'The restricted column is omitted');
        end;
        asserterror EditMgt.SaveCell(Database::"Test Run Marker", Marker.SystemId, Marker.FieldNo(Source), 'TJD-X');
        UnbindSubscription(Restrictions);
        TearDown();
    end;

    /// <summary>AC05: an allowed edit and delete work through the guards.</summary>
    [Test]
    procedure AC05_AllowedEditAndDeleteWork()
    var
        Marker: Record "Test Run Marker";
        EditMgt: Codeunit "Table Data Edit Mgt ori";
    begin
        Setup();
        InsertMarker('TJD-EDIT');
        Marker.SetRange(Source, 'TJD-EDIT');
        Marker.FindFirst();
        EditMgt.SaveCell(Database::"Test Run Marker", Marker.SystemId, Marker.FieldNo(Source), 'TJD-EDITED');
        Marker.Get(Marker."Entry No.");
        Assert.AreEqual('TJD-EDITED', Marker.Source, 'Edited');
        EditMgt.DeleteRecord(Database::"Test Run Marker", Marker.SystemId);
        Assert.IsFalse(Marker.Get(Marker."Entry No."), 'Deleted');
        TearDown();
    end;

    /// <summary>AC06: read access exports but cannot edit, delete or import; modify access can do both.</summary>
    [Test]
    procedure AC06_AccessGating()
    var
        TempFilter: Record "Table Data Edit ori" temporary;
        Marker: Record "Test Run Marker";
        TableDataAccess: Record "Table Data Access ori";
        Child: Record "Test Copy Child ori";
        EditMgt: Codeunit "Table Data Edit Mgt ori";
        JsonMgt: Codeunit "Table Data JSON Mgt ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Source: JsonObject;
        Rows: JsonArray;
        Inserted: Integer;
        Modified: Integer;
        Failed: Integer;
    begin
        Setup();
        InsertMarker('TJD-ACCESS');
        Marker.SetRange(Source, 'TJD-ACCESS');
        Marker.FindFirst();
        Source.ReadFrom(FixtureText());
        Commit();
        // [GIVEN] Read-only access
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetO365Basic();
        LowerPermissions.AddPermissionSet('BIFROST TblRead ori');
        LowerPermissions.AddPermissionSet('Orch TblDataT ori');
        // [THEN] Export works; edit, delete and import are refused
        TableDataAccess.AssertReadAccess();
        Rows := JsonMgt.ExportRows(Database::"Test Run Marker", false, '', TempFilter);
        Assert.IsTrue(Rows.Count() >= 1, 'Read access exports');
        asserterror TableDataAccess.AssertModifyAccess();
        Assert.ExpectedError(SessionText('modify access', 'breytingaaðgang'));
        asserterror EditMgt.SaveCell(Database::"Test Run Marker", Marker.SystemId, Marker.FieldNo(Source), 'TJD-X');
        Assert.ExpectedError(SessionText('modify access', 'breytingaaðgang'));
        asserterror EditMgt.DeleteRecord(Database::"Test Run Marker", Marker.SystemId);
        Assert.ExpectedError(SessionText('modify access', 'breytingaaðgang'));
        asserterror JsonMgt.ImportRows(Database::"Test Copy Child ori", Source, Inserted, Modified, Failed);
        Assert.ExpectedError(SessionText('modify access', 'breytingaaðgang'));
        LowerPermissions.StopLoggingNAVPermissions();
        // [GIVEN] Modify access
        LowerPermissions.SetO365Basic();
        LowerPermissions.AddPermissionSet('BIFROST PlaybAdm ori');
        LowerPermissions.AddPermissionSet('Orch TblDataT ori');
        // [THEN] Edit and import work
        TableDataAccess.AssertModifyAccess();
        EditMgt.SaveCell(Database::"Test Run Marker", Marker.SystemId, Marker.FieldNo(Source), 'TJD-MODIFIED');
        Assert.IsTrue(JsonMgt.ImportRows(Database::"Test Copy Child ori", Source, Inserted, Modified, Failed), 'Import is allowed');
        Child.Get('TJD-FIXTURE');
        Child.Delete(true);
        LowerPermissions.StopLoggingNAVPermissions();
        TearDown();
    end;

    /// <summary>AC01: the main page shows the original's captions in en-US (1033) and is-IS (1039).</summary>
    [Test]
    procedure AC01_MainPageCaptionsInBothLanguages()
    var
        MainPage: TestPage "Table Data Management ori";
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        MainPage.OpenView();
        Assert.AreEqual('Table Data Management', MainPage.Caption(), 'Caption 1033');
        Assert.AreEqual('Show Audit Fields', MainPage.ShowAuditFieldsField.Caption(), 'Show Audit Fields 1033');
        Assert.AreEqual('Created After Date & Time', MainPage.TempFilterCreatedAfterField.Caption(), 'Created after 1033');
        MainPage.Close();
        GlobalLanguage(1039);
        MainPage.OpenView();
        Assert.AreEqual('Vinna með töflugögn', MainPage.Caption(), 'Caption 1039');
        Assert.AreEqual('Sýna eftirlitsreiti', MainPage.ShowAuditFieldsField.Caption(), 'Show Audit Fields 1039');
        Assert.AreEqual('Stofnað eftir dags. og tíma', MainPage.TempFilterCreatedAfterField.Caption(), 'Created after 1039');
        MainPage.Close();
        GlobalLanguage(PreviousLanguage);
    end;

    /// <summary>Story #344: Listing, locale 1033, with owned fixtures and cleanup.</summary>
    [Test]
    procedure AC344_Listing_1033()
    var
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        Listing344();
        GlobalLanguage(PreviousLanguage);
    end;

    /// <summary>Story #344: Listing, locale 1039, with owned fixtures and cleanup.</summary>
    [Test]
    procedure AC344_Listing_1039()
    var
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1039);
        Listing344();
        GlobalLanguage(PreviousLanguage);
    end;

    /// <summary>Story #344: ReadEntryPoints, locale 1033, with owned fixtures and cleanup.</summary>
    [Test]
    procedure AC344_ReadEntryPoints_1033()
    var
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        ReadEntryPoints344();
        GlobalLanguage(PreviousLanguage);
    end;

    /// <summary>Story #344: ReadEntryPoints, locale 1039, with owned fixtures and cleanup.</summary>
    [Test]
    procedure AC344_ReadEntryPoints_1039()
    var
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1039);
        ReadEntryPoints344();
        GlobalLanguage(PreviousLanguage);
    end;

    /// <summary>Story #344: HiddenFields, locale 1033, with owned fixtures and cleanup.</summary>
    [Test]
    [HandlerFunctions('Fields344Handler')]
    procedure AC344_HiddenFields_1033()
    var
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        HiddenFields344();
        GlobalLanguage(PreviousLanguage);
    end;

    /// <summary>Story #344: HiddenFields, locale 1039, with owned fixtures and cleanup.</summary>
    [Test]
    [HandlerFunctions('Fields344Handler')]
    procedure AC344_HiddenFields_1039()
    var
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1039);
        HiddenFields344();
        GlobalLanguage(PreviousLanguage);
    end;

    /// <summary>Story #344: WriteField, locale 1033, with owned fixtures and cleanup.</summary>
    [Test]
    [HandlerFunctions('Fields344Handler,Editor344Handler')]
    procedure AC344_WriteField_1033()
    var
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        WriteField344();
        GlobalLanguage(PreviousLanguage);
    end;

    /// <summary>Story #344: WriteField, locale 1039, with owned fixtures and cleanup.</summary>
    [Test]
    [HandlerFunctions('Fields344Handler,Editor344Handler')]
    procedure AC344_WriteField_1039()
    var
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1039);
        WriteField344();
        GlobalLanguage(PreviousLanguage);
    end;

    /// <summary>Story #344: ImportRestrictions, locale 1033, with owned fixtures and cleanup.</summary>
    [Test]
    procedure AC344_ImportRestrictions_1033()
    var
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        ImportRestrictions344();
        GlobalLanguage(PreviousLanguage);
    end;

    /// <summary>Story #344: ImportRestrictions, locale 1039, with owned fixtures and cleanup.</summary>
    [Test]
    procedure AC344_ImportRestrictions_1039()
    var
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1039);
        ImportRestrictions344();
        GlobalLanguage(PreviousLanguage);
    end;

    /// <summary>Story #344: WriteTableActions, locale 1033, with owned fixtures and cleanup.</summary>
    [Test]
    [HandlerFunctions('WriteTableEditor344Handler')]
    procedure AC344_WriteTableActions_1033()
    var
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        WriteTableActions344();
        GlobalLanguage(PreviousLanguage);
    end;

    /// <summary>Story #344: WriteTableActions, locale 1039, with owned fixtures and cleanup.</summary>
    [Test]
    [HandlerFunctions('WriteTableEditor344Handler')]
    procedure AC344_WriteTableActions_1039()
    var
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1039);
        WriteTableActions344();
        GlobalLanguage(PreviousLanguage);
    end;

    /// <summary>Story #344: OpenRegression, locale 1033, with owned fixtures and cleanup.</summary>
    [Test]
    procedure AC344_OpenRegression_1033()
    var
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        OpenRegression344();
        GlobalLanguage(PreviousLanguage);
    end;

    /// <summary>Story #344: OpenRegression, locale 1039, with owned fixtures and cleanup.</summary>
    [Test]
    procedure AC344_OpenRegression_1039()
    var
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1039);
        OpenRegression344();
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure Bind344(ReadTable: Boolean; WriteField: Boolean; ReadField: Boolean; WriteTable: Boolean; InsertTable: Boolean)
    begin
        RestrictionFixture.SetTableDataRestrictions(ReadField, WriteTable);
        RestrictionFixture.SetTableDataAccess(ReadTable, WriteField, InsertTable);
        BindSubscription(RestrictionFixture);
        FixtureBound := true;
    end;

    local procedure Listing344()
    var
        MainPage: TestPage "Table Data Management ori";
        PermissionPage: TestPage "Table Data Permissions ori";
    begin
        Setup();
        Bind344(true, false, false, false, false);
        MainPage.OpenEdit();
        MainPage.Filter.SetFilter(ID, Format(Database::"Test Run Marker"));
        Assert.IsTrue(MainPage.First(), 'Restricted table is listed by default');
        MainPage.ReadRestricted.AssertEquals(true);
        MainPage.WriteRestricted.AssertEquals(true);
        Assert.IsFalse(MainPage.Run.Enabled(), 'No view action');
        Assert.IsFalse(MainPage.EditRecords.Enabled(), 'No edit action');
        Assert.IsFalse(MainPage.ExportRecordsJSONAction.Enabled(), 'No JSON export');
        Assert.IsFalse(MainPage.ExportRecordsExcelAction.Enabled(), 'No Excel export');
        if GlobalLanguage() = 1039 then begin
            Assert.AreEqual('Lestur takmarkaður', MainPage.ReadRestricted.Caption(), 'Icelandic read mark');
            Assert.AreEqual('Fela takmarkaðar töflur', MainPage.HideRestrictedTables.Caption(), 'Icelandic hide toggle');
        end;
        Assert.IsTrue(MainPage.DataPermission.Visible(), 'Permissions FactBox is shown');
        MainPage.DataPermission.ReadRestricted.AssertEquals(true);
        MainPage.DataPermission.WriteRestricted.AssertEquals(false);
        if GlobalLanguage() = 1039 then
            Assert.AreEqual('Lestur takmarkaður af Bifröst', MainPage.DataPermission.ReadRestricted.Caption(), 'Icelandic FactBox read mark')
        else
            Assert.AreEqual('Read restricted by Bifrost', MainPage.DataPermission.ReadRestricted.Caption(), 'FactBox read mark');
        MainPage.HideRestrictedTables.SetValue(true);
        Assert.IsFalse(MainPage.First(), 'Hide toggle removes the restricted table');
        MainPage.HideRestrictedTables.SetValue(false);
        Assert.IsTrue(MainPage.First(), 'Turning hide off restores the table');
        MainPage.Close();
        PermissionPage.OpenView();
        PermissionPage.Filter.SetFilter(ID, Format(Database::"Test Run Marker"));
        PermissionPage.First();
        PermissionPage.ReadRestricted.AssertEquals(true);
        PermissionPage."Has Read Permission".AssertEquals(true);
        PermissionPage.Close();
        TearDown();
    end;

    local procedure ReadEntryPoints344()
    var
        TempFilter: Record "Table Data Edit ori" temporary;
        TempEdit: Record "Table Data Edit ori" temporary;
        TempFields: Record "Table Data Field ori" temporary;
        TempRows: Record "Table Data Row ori" temporary;
        Marker: Record "Test Run Marker";
        Mgt: Codeunit "Table Data Mgt ori";
        EditMgt: Codeunit "Table Data Edit Mgt ori";
        JsonExport: Codeunit "Table JSON Export ori";
        JsonMgt: Codeunit "Table Data JSON Mgt ori";
        ExcelExport: Codeunit "Table Data Excel Export ori";
        Restriction: Codeunit "Table Data Restriction ori";
        Blob: Codeunit "Temp Blob";
        Editor: Page "Table Data Editor ori";
        Viewer: TestPage "Table Data ori";
        FieldNos: List of [Integer];
        NotExported: Text;
    begin
        Setup();
        InsertMarker('X344-READ');
        Marker.SetRange(Source, 'X344-READ');
        Marker.FindFirst();
        Commit();
        Bind344(true, false, false, false, false);
        asserterror Mgt.LoadPage(Database::"Test Run Marker", '', 1, 50, TempRows);
        AssertReadError344();
        Assert.IsTrue(TempRows.IsEmpty(), 'No rows buffered');
        asserterror Mgt.LoadRecord(Database::"Test Run Marker", Marker.SystemId, TempFields);
        AssertReadError344();
        Assert.IsTrue(TempFields.IsEmpty(), 'No fields buffered');
        asserterror EditMgt.InitRecords(Database::"Test Run Marker", '', TempFilter, TempEdit);
        AssertReadError344();
        asserterror JsonExport.ExportTable(Database::"Test Run Marker", '', FieldNos);
        AssertReadError344();
        asserterror JsonMgt.ExportRows(Database::"Test Run Marker", false, '', TempFilter);
        AssertReadError344();
        asserterror ExcelExport.BuildWorkbook(Database::"Test Run Marker", false, '', TempFilter, Blob, false);
        AssertReadError344();
        Assert.IsFalse(Blob.HasValue(), 'No partial workbook');
        Editor.SetTableNo(Database::"Test Run Marker", 'Marker');
        asserterror Editor.InitRecords('', TempFilter);
        AssertReadError344();
        Viewer.OpenEdit();
        asserterror Viewer.TableNoField.SetValue(Database::"Test Run Marker");
        AssertReadError344();
        Viewer.Close();
        // Both multi-table exporters call this same decision before the filter dialog or file builder.
        Assert.IsFalse(Restriction.IncludeExport(Database::"Test Run Marker", true, NotExported), 'Restricted table skipped');
        Assert.IsTrue(NotExported.Contains('Test Run Marker'), 'Skipped table named');
        Assert.IsTrue(Restriction.IncludeExport(Database::"Test Copy Child ori", true, NotExported), 'Open table still exported');
        asserterror Restriction.IncludeExport(Database::"Test Run Marker", false, NotExported);
        AssertReadError344();
        TearDown();
    end;

    local procedure AssertReadError344()
    begin
        Assert.ExpectedError('Test Run Marker');
        if GlobalLanguage() = 1039 then
            Assert.ExpectedError('Bifröst-takmarkana')
        else
            Assert.ExpectedError('Bifrost restrictions');
    end;

    local procedure HiddenFields344()
    var
        Marker: Record "Test Run Marker";
        TempFields: Record "Table Data Field ori" temporary;
        TempRows: Record "Table Data Row ori" temporary;
        TempFilter: Record "Table Data Edit ori" temporary;
        TempExcelBuffer: Record "Excel Buffer" temporary;
        Mgt: Codeunit "Table Data Mgt ori";
        EditMgt: Codeunit "Table Data Edit Mgt ori";
        JsonExport: Codeunit "Table JSON Export ori";
        ExcelExport: Codeunit "Table Data Excel Export ori";
        Blob: Codeunit "Temp Blob";
        FieldsPage: Page "Table Data Fields ori";
        FieldNos: List of [Integer];
        Envelope: JsonObject;
        ExportText: Text;
        Captions: array[1000] of Text[100];
        InStr: InStream;
    begin
        Setup();
        InsertMarker('X344-HIDDEN');
        Marker.SetRange(Source, 'X344-HIDDEN');
        Marker.FindFirst();
        Bind344(false, false, true, false, false);
        RestrictedFieldHidden := true;
        FieldsPage.SetRecord(Database::"Test Run Marker", Marker.SystemId);
        FieldsPage.RunModal();
        Mgt.LoadRecord(Database::"Test Run Marker", Marker.SystemId, TempFields);
        Assert.IsFalse(TempFields.Get(Marker.FieldNo(Source)), 'No hidden field in field buffer');
        Assert.AreEqual(1, EditMgt.GetFieldsCount(Database::"Test Run Marker", false), 'Only key column remains');
        CopyArray(Captions, EditMgt.GetColumnCaptions(Database::"Test Run Marker", false), 1);
        Assert.AreEqual('', Captions[2], 'No hidden caption');
        Mgt.LoadPage(Database::"Test Run Marker", '', 1, 50, TempRows);
        Assert.IsFalse(TempRows.Summary.Contains('X344-HIDDEN'), 'Summary omits hidden value');
        Assert.IsFalse(TempRows.Summary.Contains('Source='), 'Summary omits hidden name');
        Envelope := JsonExport.ExportTable(Database::"Test Run Marker", '', FieldNos);
        Envelope.WriteTo(ExportText);
        Assert.IsFalse(ExportText.Contains('Source'), 'JSON omits hidden key');
        Assert.IsFalse(ExportText.Contains('X344-HIDDEN'), 'JSON omits hidden value');
        ExcelExport.BuildWorkbook(Database::"Test Run Marker", false, '', TempFilter, Blob, false);
        Blob.CreateInStream(InStr);
        TempExcelBuffer.OpenBookStream(InStr, 'Test Run Marker');
        TempExcelBuffer.ReadSheet();
        Assert.IsFalse(TempExcelBuffer.Get(1, 2), 'Excel has no Source header');
        Assert.IsFalse(TempExcelBuffer.Get(2, 2), 'Excel has no hidden cell');
        TearDown();
    end;

    /// <summary>Tests the Fields page rather than only the underlying editability predicate.</summary>
    [ModalPageHandler]
    procedure Fields344Handler(var FieldsPage: TestPage "Table Data Fields ori")
    begin
        if RestrictedFieldHidden then
            Assert.IsFalse(FieldsPage.FindFirstField("Field Name", 'Source'), 'Hidden field is absent')
        else begin
            Assert.IsTrue(FieldsPage.FindFirstField("Field Name", 'Source'), 'Restricted write field remains readable');
            Assert.IsFalse(FieldsPage.Value.Editable(), 'Write field is read-only');
        end;
        FieldsPage.OK().Invoke();
    end;

    local procedure WriteField344()
    var
        Marker: Record "Test Run Marker";
        TempFilter: Record "Table Data Edit ori" temporary;
        Mgt: Codeunit "Table Data Mgt ori";
        EditMgt: Codeunit "Table Data Edit Mgt ori";
        FieldsPage: Page "Table Data Fields ori";
        Editor: Page "Table Data Editor ori";
    begin
        Setup();
        InsertMarker('X344-WRITE');
        Marker.SetRange(Source, 'X344-WRITE');
        Marker.FindFirst();
        Commit();
        Bind344(false, true, false, false, false);
        RestrictedFieldHidden := false;
        FieldsPage.SetRecord(Database::"Test Run Marker", Marker.SystemId);
        FieldsPage.RunModal();
        Editor.SetTableNo(Database::"Test Run Marker", 'Marker');
        Editor.LoadColumnCaptions();
        Editor.LoadRecordColumnReadOnly();
        Editor.InitRecords('', TempFilter);
        Editor.RunModal();
        Assert.IsFalse(Mgt.CanEditField(Database::"Test Run Marker", Marker.SystemId, Marker.FieldNo(Source)), 'Field policy closes edit');
        asserterror Mgt.SaveField(Database::"Test Run Marker", Marker.SystemId, Marker.FieldNo(Source), 'X344-DENIED');
        AssertFieldError344();
        asserterror EditMgt.SaveCell(Database::"Test Run Marker", Marker.SystemId, Marker.FieldNo(Source), 'X344-DENIED');
        AssertFieldError344();
        Marker.Get(Marker."Entry No.");
        Assert.AreEqual('X344-WRITE', Marker.Source, 'No write occurred');
        TearDown();
    end;

    /// <summary>Tests that the editor marks a policy-restricted Source cell read-only.</summary>
    [ModalPageHandler]
    procedure Editor344Handler(var Editor: TestPage "Table Data Editor ori")
    begin
        Assert.IsFalse(Editor.Field1.Editable(), 'Key is read-only');
        Assert.IsFalse(Editor.Field2.Editable(), 'Policy-restricted field is read-only');
        Editor.OK().Invoke();
    end;

    local procedure AssertFieldError344()
    begin
        Assert.ExpectedError('Source');
        if GlobalLanguage() = 1039 then
            Assert.ExpectedError('takmarkaður af Bifröst')
        else
            Assert.ExpectedError('restricted by Bifrost');
    end;

    local procedure ImportRestrictions344()
    var
        Marker: Record "Test Run Marker";
        TempFilter: Record "Table Data Edit ori" temporary;
        JsonImport: Codeunit "Table JSON Import ori";
        JsonExport: Codeunit "Table JSON Export ori";
        ExcelExport: Codeunit "Table Data Excel Export ori";
        ExcelImport: Codeunit "Table Data Excel Import ori";
        Blob: Codeunit "Temp Blob";
        Envelope: JsonObject;
        Result: JsonObject;
        Token: JsonToken;
        FieldNos: List of [Integer];
        InStr: InStream;
        Inserted: Integer;
        Modified: Integer;
        Failed: Integer;
        ResultText: Text;
        ModifiedAt: DateTime;
    begin
        Setup();
        InsertMarker('X344-IMPORT');
        Marker.SetRange(Source, 'X344-IMPORT');
        Marker.FindFirst();
        Envelope := JsonExport.ExportTable(Database::"Test Run Marker", Marker.GetView(), FieldNos);
        ExcelExport.BuildWorkbook(Database::"Test Run Marker", false, '', TempFilter, Blob, false);
        Bind344(false, true, false, false, false);
        Result := JsonImport.ImportTable(Envelope, true, false);
        Result.Get('failed', Token);
        Assert.AreEqual(1, Token.AsValue().AsInteger(), 'Restricted JSON field refused in preview');
        Result.WriteTo(ResultText);
        Assert.IsTrue(ResultText.Contains('Source'), 'Per-field refusal identifies Source');
        if GlobalLanguage() = 1039 then
            Assert.IsTrue(ResultText.Contains('takmarkaður af Bifröst'), 'Icelandic per-field refusal');
        Blob.CreateInStream(InStr);
        // asserterror rolls back uncommitted data, so the marker is committed first.
        Commit();
        asserterror ExcelImport.ImportStream(Database::"Test Run Marker", 'Marker', InStr, false, Inserted, Modified, Failed);
        AssertFieldError344();
        ModifiedAt := Marker.SystemModifiedAt;
        Marker.Get(Marker."Entry No.");
        Assert.AreEqual(ModifiedAt, Marker.SystemModifiedAt, 'The marker is unchanged');
        UnbindSubscription(RestrictionFixture);
        FixtureBound := false;
        Bind344(false, false, false, false, true);
        Marker.Delete();
        Result := JsonImport.ImportTable(Envelope, true, false);
        Result.Get('failed', Token);
        Assert.AreEqual(1, Token.AsValue().AsInteger(), 'Insert policy refused new row');
        Assert.IsFalse(Marker.Get(Marker."Entry No."), 'No insert occurred');
        TearDown();
    end;

    local procedure WriteTableActions344()
    var
        TempFilter: Record "Table Data Edit ori" temporary;
        Editor: Page "Table Data Editor ori";
        MainPage: TestPage "Table Data Management ori";
        PermissionPage: TestPage "Table Data Permissions ori";
    begin
        Setup();
        InsertMarker('X344-ACTIONS');
        Bind344(false, false, false, true, false);
        MainPage.OpenEdit();
        MainPage.Filter.SetFilter(ID, Format(Database::"Test Run Marker"));
        MainPage.First();
        MainPage.ReadRestricted.AssertEquals(false);
        MainPage.WriteRestricted.AssertEquals(true);
        Assert.IsTrue(MainPage.Run.Enabled(), 'Read remains enabled');
        Assert.IsTrue(MainPage.ExportRecordsJSONAction.Enabled(), 'Export remains enabled');
        Assert.IsFalse(MainPage.EditRecords.Enabled(), 'Edit disabled');
        Assert.IsFalse(MainPage.ImportRecordsJSONAction.Enabled(), 'JSON import disabled');
        Assert.IsFalse(MainPage.ImportRecordsExcelAction.Enabled(), 'Excel import disabled');
        MainPage.DataPermission.ReadRestricted.AssertEquals(false);
        MainPage.DataPermission.WriteRestricted.AssertEquals(true);
        MainPage.Close();
        PermissionPage.OpenView();
        PermissionPage.Filter.SetFilter(ID, Format(Database::"Test Run Marker"));
        PermissionPage.First();
        PermissionPage.WriteRestricted.AssertEquals(true);
        PermissionPage."Has Write Permission".AssertEquals(true);
        PermissionPage.Close();
        Editor.SetTableNo(Database::"Test Run Marker", 'Marker');
        Editor.InitRecords('', TempFilter);
        Editor.RunModal();
        TearDown();
    end;

    local procedure OpenRegression344()
    var
        Marker: Record "Test Run Marker";
        EditMgt: Codeunit "Table Data Edit Mgt ori";
        MainPage: TestPage "Table Data Management ori";
    begin
        Setup();
        InsertMarker('X344-OPEN');
        Marker.SetRange(Source, 'X344-OPEN');
        Marker.FindFirst();
        MainPage.OpenView();
        MainPage.Filter.SetFilter(ID, Format(Database::"Test Run Marker"));
        MainPage.First();
        MainPage.ReadRestricted.AssertEquals(false);
        MainPage.WriteRestricted.AssertEquals(false);
        Assert.IsTrue(MainPage.EditRecords.Enabled(), 'Open table remains editable without subscribers');
        MainPage.Close();
        Assert.AreEqual(2, EditMgt.GetFieldsCount(Database::"Test Run Marker", false), 'Both fields remain visible');
        EditMgt.SaveCell(Database::"Test Run Marker", Marker.SystemId, Marker.FieldNo(Source), 'X344-EDITED');
        Marker.Get(Marker."Entry No.");
        Assert.AreEqual('X344-EDITED', Marker.Source, 'Allowed edit persisted');
        EditMgt.DeleteRecord(Database::"Test Run Marker", Marker.SystemId);
        Assert.IsFalse(Marker.Get(Marker."Entry No."), 'Allowed delete persisted');
        TearDown();
    end;

    /// <summary>Read-only table views disable delete as well as cell editing.</summary>
    [ModalPageHandler]
    procedure WriteTableEditor344Handler(var Editor: TestPage "Table Data Editor ori")
    begin
        Assert.IsFalse(Editor.DeleteEntries.Enabled(), 'Delete disabled by table write policy');
        Assert.IsFalse(Editor.Field2.Editable(), 'Cells are read-only');
        Editor.OK().Invoke();
    end;

    /// <summary>Both multi-table file builders skip restricted tables and preserve the allowed table, locale 1033.</summary>
    [Test]
    procedure AC344_MultiTableFiles_1033()
    var
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        MultiTableFiles344();
        GlobalLanguage(PreviousLanguage);
    end;

    /// <summary>Both multi-table file builders skip restricted tables and preserve the allowed table, locale 1039.</summary>
    [Test]
    procedure AC344_MultiTableFiles_1039()
    var
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1039);
        MultiTableFiles344();
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure MultiTableFiles344()
    var
        TempSelected: Record "Table Metadata" temporary;
        Metadata: Record "Table Metadata";
        TempFilter: Record "Table Data Edit ori" temporary;
        Child: Record "Test Copy Child ori";
        JsonMgt: Codeunit "Table Data JSON Mgt ori";
        ExcelExport: Codeunit "Table Data Excel Export ori";
        Blob: Codeunit "Temp Blob";
        Archive: Codeunit "Data Compression";
        Entries: List of [Text];
        JObject: JsonObject;
        InStr: InStream;
        NotExported: Text;
    begin
        Setup();
        InsertMarker('X344-MULTI');
        Child.Code := 'X344-MULTI';
        Child.Description := 'X344-ALLOWED';
        Child.Insert(true);
        Metadata.Get(Database::"Test Run Marker");
        TempSelected := Metadata;
        TempSelected.Insert();
        Metadata.Get(Database::"Test Copy Child ori");
        TempSelected := Metadata;
        TempSelected.Insert();
        Bind344(true, false, false, false, false);
        JObject := JsonMgt.BuildExport(TempSelected, false, TempFilter, true, NotExported);
        Assert.AreEqual(1, JObject.Keys().Count(), 'Only the open table is in JSON');
        Assert.IsFalse(JObject.Contains(JsonMgt.GetFileKey(Database::"Test Run Marker")), 'No partial restricted-table JSON');
        Assert.IsTrue(JObject.Contains(JsonMgt.GetFileKey(Database::"Test Copy Child ori")), 'Allowed table exported');
        Assert.IsTrue(NotExported.Contains('Test Run Marker'), 'JSON summary names skipped table');
        Assert.AreEqual(1, ExcelExport.BuildArchive(TempSelected, false, TempFilter, true, Blob, NotExported), 'One workbook exported');
        Blob.CreateInStream(InStr);
        Archive.OpenZipArchive(InStr, false);
        Archive.GetEntryList(Entries);
        Assert.AreEqual(1, Entries.Count(), 'No partial workbook for the restricted table');
        Assert.IsFalse(Entries.Contains('TestRunMarker.xlsx'), 'No restricted-table workbook');
        Archive.CloseZipArchive();
        Assert.IsTrue(NotExported.Contains('Test Run Marker'), 'Excel summary names skipped table');
        Child.Delete(true);
        TearDown();
    end;

    local procedure MarkerFixtureText(): Text
    begin
        exit('{"TestRunMarker":[{"PrimaryKeyFields":{"Entry_No_":9001},"Fields":{"Source":"TJD-X"}}]}');
    end;

    local procedure Setup()
    var
        ChangeLogSetup: Record "Change Log Setup";
        Coverage: Record "Change Log Setup (Table)";
    begin
        if FixtureBound then
            UnbindSubscription(RestrictionFixture);
        Clear(RestrictionFixture);
        FixtureBound := false;
        DeleteMarkers();
        if not ChangeLogSetup.Get() then begin
            ChangeLogSetup.Init();
            ChangeLogSetup.Insert(true);
        end;
        WasActivated := ChangeLogSetup."Change Log Activated";
        ChangeLogSetup."Change Log Activated" := true;
        ChangeLogSetup.Modify(true);
        CoverageAdded := not Coverage.Get(Database::"Test Run Marker");
        if CoverageAdded then begin
            Coverage."Table No." := Database::"Test Run Marker";
            Coverage."Log Insertion" := Coverage."Log Insertion"::"All Fields";
            Coverage."Log Modification" := Coverage."Log Modification"::"All Fields";
            Coverage.Insert(true);
        end;
        ChildCoverageAdded := not Coverage.Get(Database::"Test Copy Child ori");
        if ChildCoverageAdded then begin
            Coverage."Table No." := Database::"Test Copy Child ori";
            Coverage."Log Insertion" := Coverage."Log Insertion"::"All Fields";
            Coverage."Log Modification" := Coverage."Log Modification"::"All Fields";
            Coverage.Insert(true);
        end;
    end;

    local procedure TearDown()
    var
        ChangeLogSetup: Record "Change Log Setup";
        Coverage: Record "Change Log Setup (Table)";
    begin
        if FixtureBound then
            UnbindSubscription(RestrictionFixture);
        Clear(RestrictionFixture);
        FixtureBound := false;
        DeleteMarkers();
        if CoverageAdded then
            if Coverage.Get(Database::"Test Run Marker") then
                Coverage.Delete(true);
        if ChildCoverageAdded then
            if Coverage.Get(Database::"Test Copy Child ori") then
                Coverage.Delete(true);
        ChangeLogSetup.Get();
        ChangeLogSetup."Change Log Activated" := WasActivated;
        ChangeLogSetup.Modify(true);
        Commit();
    end;

    /// <summary>#480: a blank write-restricted Text column refuses the whole sheet, locale 1033.</summary>
    [Test]
    procedure AC480_BlankTextColumn_1033()
    var
        Row: Record "Record Event Row ori";
    begin
        BlankRestrictedColumn480(1033, Row.FieldNo("Description"), 'Description', 'Amount', '7');
    end;

    /// <summary>#480: a blank write-restricted Text column refuses the whole sheet, locale 1039.</summary>
    [Test]
    procedure AC480_BlankTextColumn_1039()
    var
        Row: Record "Record Event Row ori";
    begin
        BlankRestrictedColumn480(1039, Row.FieldNo("Description"), 'Description', 'Amount', '7');
    end;

    /// <summary>#480: a blank write-restricted Decimal column refuses the whole sheet, locale 1033.</summary>
    [Test]
    procedure AC480_BlankDecimalColumn_1033()
    var
        Row: Record "Record Event Row ori";
    begin
        BlankRestrictedColumn480(1033, Row.FieldNo("Amount"), 'Amount', 'Description', 'Changed');
    end;

    /// <summary>#480: a blank write-restricted Decimal column refuses the whole sheet, locale 1039.</summary>
    [Test]
    procedure AC480_BlankDecimalColumn_1039()
    var
        Row: Record "Record Event Row ori";
    begin
        BlankRestrictedColumn480(1039, Row.FieldNo("Amount"), 'Amount', 'Description', 'Changed');
    end;

    /// <summary>#480: a blank write-restricted Date column refuses the whole sheet, locale 1033.</summary>
    [Test]
    procedure AC480_BlankDateColumn_1033()
    var
        Row: Record "Record Event Row ori";
    begin
        BlankRestrictedColumn480(1033, Row.FieldNo("Posting Date"), 'Posting Date', 'Description', 'Changed');
    end;

    /// <summary>#480: a blank write-restricted Date column refuses the whole sheet, locale 1039.</summary>
    [Test]
    procedure AC480_BlankDateColumn_1039()
    var
        Row: Record "Record Event Row ori";
    begin
        BlankRestrictedColumn480(1039, Row.FieldNo("Posting Date"), 'Posting Date', 'Description', 'Changed');
    end;

    /// <summary>#480: a blank write-restricted Boolean column refuses the whole sheet, locale 1033.</summary>
    [Test]
    procedure AC480_BlankBooleanColumn_1033()
    var
        Row: Record "Record Event Row ori";
    begin
        BlankRestrictedColumn480(1033, Row.FieldNo("Blocked"), 'Blocked', 'Description', 'Changed');
    end;

    /// <summary>#480: a blank write-restricted Boolean column refuses the whole sheet, locale 1039.</summary>
    [Test]
    procedure AC480_BlankBooleanColumn_1039()
    var
        Row: Record "Record Event Row ori";
    begin
        BlankRestrictedColumn480(1039, Row.FieldNo("Blocked"), 'Blocked', 'Description', 'Changed');
    end;

    /// <summary>#480: a blank write-restricted Option column refuses the whole sheet, locale 1033.</summary>
    [Test]
    procedure AC480_BlankOptionColumn_1033()
    var
        Row: Record "Record Event Row ori";
    begin
        BlankRestrictedColumn480(1033, Row.FieldNo("Kind"), 'Kind', 'Description', 'Changed');
    end;

    /// <summary>#480: a blank write-restricted Option column refuses the whole sheet, locale 1039.</summary>
    [Test]
    procedure AC480_BlankOptionColumn_1039()
    var
        Row: Record "Record Event Row ori";
    begin
        BlankRestrictedColumn480(1039, Row.FieldNo("Kind"), 'Kind', 'Description', 'Changed');
    end;

    /// <summary>#480: a blank cell in a permitted non-text column keeps the stored value, locale 1033.</summary>
    [Test]
    procedure AC480_PermittedBlankKeepsValue_1033()
    begin
        PermittedBlank480(1033);
    end;

    /// <summary>#480: a blank cell in a permitted non-text column keeps the stored value, locale 1039.</summary>
    [Test]
    procedure AC480_PermittedBlankKeepsValue_1039()
    begin
        PermittedBlank480(1039);
    end;

    /// <summary>#480: a sheet with only the header row is refused when it has a restricted column.</summary>
    [Test]
    procedure AC480_HeaderOnlySheetRefused()
    var
        Row: Record "Record Event Row ori";
        ExcelImport: Codeunit "Table Data Excel Import ori";
        TempBlob: Codeunit "Temp Blob";
        InStr: InStream;
        NoValues: List of [Text];
        Inserted: Integer;
        Modified: Integer;
        Failed: Integer;
    begin
        SetupRow480();
        BuildWorkbook480(TempBlob, ListOf480('Code', 'Amount'), NoValues);
        Commit();
        RestrictionFixture.SetTableDataFieldRestriction(Database::"Record Event Row ori", Row.FieldNo(Amount));
        BindSubscription(RestrictionFixture);
        FixtureBound := true;
        TempBlob.CreateInStream(InStr);
        asserterror ExcelImport.ImportStream(Database::"Record Event Row ori", 'Row', InStr, false, Inserted, Modified, Failed);
        Assert.ExpectedError('Amount');
        TearDownRow480();
    end;

    /// <summary>#480: with the table data role only, a blank restricted column still refuses the sheet with the field error.</summary>
    [Test]
    procedure AC480_RestrictedRoleRefusesBlankColumn()
    var
        Row: Record "Record Event Row ori";
        ExcelImport: Codeunit "Table Data Excel Import ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        TempBlob: Codeunit "Temp Blob";
        InStr: InStream;
        Inserted: Integer;
        Modified: Integer;
        Failed: Integer;
    begin
        SetupRow480();
        BuildWorkbook480(TempBlob, ListOf480('Code', 'Amount', 'Description'), ListOf480(RowCodeTok, '', 'Changed'));
        AddFieldAccess480(Row.FieldNo(Amount));
        Commit();
        TempBlob.CreateInStream(InStr);
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetO365Basic();
        LowerPermissions.AddPermissionSet('BIFROST PlaybAdm ori');
        LowerPermissions.AddPermissionSet('Orch TblDataT ori');
        asserterror ExcelImport.ImportStream(Database::"Record Event Row ori", 'Row', InStr, false, Inserted, Modified, Failed);
        Assert.ExpectedError('Amount');
        LowerPermissions.StopLoggingNAVPermissions();
        DeleteFieldAccess480();
        TearDownRow480();
    end;

    local procedure BlankRestrictedColumn480(Language: Integer; FieldNo: Integer; FieldName: Text; OtherName: Text; OtherValue: Text)
    var
        Row: Record "Record Event Row ori";
        ExcelImport: Codeunit "Table Data Excel Import ori";
        TempBlob: Codeunit "Temp Blob";
        InStr: InStream;
        ModifiedAt: DateTime;
        PreviousLanguage: Integer;
        Inserted: Integer;
        Modified: Integer;
        Failed: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(Language);
        SetupRow480();
        BuildWorkbook480(TempBlob, ListOf480('Code', FieldName, OtherName), ListOf480(RowCodeTok, '', OtherValue));
        Row.Get(RowCodeTok);
        ModifiedAt := Row.SystemModifiedAt;
        Commit();
        RestrictionFixture.SetTableDataFieldRestriction(Database::"Record Event Row ori", FieldNo);
        BindSubscription(RestrictionFixture);
        FixtureBound := true;
        TempBlob.CreateInStream(InStr);
        asserterror ExcelImport.ImportStream(Database::"Record Event Row ori", 'Row', InStr, false, Inserted, Modified, Failed);
        Assert.ExpectedError(FieldName);
        if Language = 1039 then
            Assert.ExpectedError('takmarkaður af Bifröst')
        else
            Assert.ExpectedError('restricted by Bifrost');
        Row.Get(RowCodeTok);
        Assert.AreEqual(ModifiedAt, Row.SystemModifiedAt, 'The row is unchanged');
        TearDownRow480();
        GlobalLanguage(PreviousLanguage);
    end;

    /// <summary>#480: a write restriction in Bifrost Field Access refuses a blank column too, locale 1033.</summary>
    [Test]
    procedure AC480_BlankUserRestrictedColumn_1033()
    begin
        BlankUserRestrictedColumn480(1033);
    end;

    /// <summary>#480: a write restriction in Bifrost Field Access refuses a blank column too, locale 1039.</summary>
    [Test]
    procedure AC480_BlankUserRestrictedColumn_1039()
    begin
        BlankUserRestrictedColumn480(1039);
    end;

    local procedure BlankUserRestrictedColumn480(Language: Integer)
    var
        Row: Record "Record Event Row ori";
        ExcelImport: Codeunit "Table Data Excel Import ori";
        TempBlob: Codeunit "Temp Blob";
        InStr: InStream;
        ModifiedAt: DateTime;
        PreviousLanguage: Integer;
        Inserted: Integer;
        Modified: Integer;
        Failed: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(Language);
        SetupRow480();
        BuildWorkbook480(TempBlob, ListOf480('Code', 'Amount', 'Description'), ListOf480(RowCodeTok, '', 'Changed'));
        AddFieldAccess480(Row.FieldNo(Amount));
        Row.Get(RowCodeTok);
        ModifiedAt := Row.SystemModifiedAt;
        Commit();
        TempBlob.CreateInStream(InStr);
        asserterror ExcelImport.ImportStream(Database::"Record Event Row ori", 'Row', InStr, false, Inserted, Modified, Failed);
        Assert.ExpectedError('Amount');
        if Language = 1039 then
            Assert.ExpectedError('takmarkaður af Bifröst')
        else
            Assert.ExpectedError('restricted by Bifrost');
        Row.Get(RowCodeTok);
        Assert.AreEqual(ModifiedAt, Row.SystemModifiedAt, 'The row is unchanged');
        DeleteFieldAccess480();
        TearDownRow480();
        GlobalLanguage(PreviousLanguage);
    end;

    // "Field Access ori" is internal to Foundation, so the row of the current user is written by number:
    // 1 = user security id, 2 = table, 3 = field, 10 = restriction type (option value of Write).
    local procedure AddFieldAccess480(FieldNo: Integer)
    var
        FieldAccess: RecordRef;
        RestrictionType: FieldRef;
    begin
        DeleteFieldAccess480();
        FieldAccess.Open(10077889);
        FieldAccess.Field(1).Value := UserSecurityId();
        FieldAccess.Field(2).Value := Database::"Record Event Row ori";
        FieldAccess.Field(3).Value := FieldNo;
        RestrictionType := FieldAccess.Field(10);
        Evaluate(RestrictionType, 'Write');
        FieldAccess.Insert();
    end;

    local procedure DeleteFieldAccess480()
    var
        FieldAccess: RecordRef;
        UserField: FieldRef;
        TableField: FieldRef;
    begin
        FieldAccess.Open(10077889);
        UserField := FieldAccess.Field(1);
        UserField.SetRange(UserSecurityId());
        TableField := FieldAccess.Field(2);
        TableField.SetRange(Database::"Record Event Row ori");
        FieldAccess.DeleteAll();
    end;

    local procedure PermittedBlank480(Language: Integer)
    var
        Row: Record "Record Event Row ori";
        ExcelImport: Codeunit "Table Data Excel Import ori";
        TempBlob: Codeunit "Temp Blob";
        InStr: InStream;
        PreviousLanguage: Integer;
        Inserted: Integer;
        Modified: Integer;
        Failed: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(Language);
        SetupRow480();
        BuildWorkbook480(TempBlob, ListOf480('Code', 'Amount', 'Description'), ListOf480(RowCodeTok, '', 'Changed'));
        TempBlob.CreateInStream(InStr);
        ExcelImport.ImportStream(Database::"Record Event Row ori", 'Row', InStr, false, Inserted, Modified, Failed);
        Assert.AreEqual(1, Modified, ExcelImport.GetLastErrors());
        Row.Get(RowCodeTok);
        Assert.AreEqual(5, Row.Amount, 'The blank cell keeps the stored value');
        Assert.AreEqual('Changed', Row.Description, 'The other column is written');
        TearDownRow480();
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure SetupRow480()
    var
        Row: Record "Record Event Row ori";
        Coverage: Record "Change Log Setup (Table)";
    begin
        Setup();
        DeleteFieldAccess480();
        RowCoverageAdded := not Coverage.Get(Database::"Record Event Row ori");
        if RowCoverageAdded then begin
            Coverage."Table No." := Database::"Record Event Row ori";
            Coverage."Log Insertion" := Coverage."Log Insertion"::"All Fields";
            Coverage."Log Modification" := Coverage."Log Modification"::"All Fields";
            Coverage.Insert(true);
        end;
        if Row.Get(RowCodeTok) then
            Row.Delete();
        Row.Init();
        Row.Code := RowCodeTok;
        Row.Description := 'Original';
        Row.Amount := 5;
        Row.Insert();
    end;

    local procedure TearDownRow480()
    var
        Row: Record "Record Event Row ori";
        Coverage: Record "Change Log Setup (Table)";
    begin
        if Row.Get(RowCodeTok) then
            Row.Delete();
        if RowCoverageAdded then
            if Coverage.Get(Database::"Record Event Row ori") then
                Coverage.Delete(true);
        TearDown();
    end;

    local procedure BuildWorkbook480(var TempBlob: Codeunit "Temp Blob"; Headers: List of [Text]; Values: List of [Text])
    var
        TempExcelBuffer: Record "Excel Buffer" temporary;
        OutStr: OutStream;
        Column: Integer;
    begin
        for Column := 1 to Headers.Count() do
            AddCell480(TempExcelBuffer, 1, Column, Headers.Get(Column));
        for Column := 1 to Values.Count() do
            AddCell480(TempExcelBuffer, 2, Column, Values.Get(Column));
        TempExcelBuffer.CreateNewBook('Row');
        TempExcelBuffer.WriteSheet('Row', CompanyName(), UserId());
        TempExcelBuffer.CloseBook();
        TempBlob.CreateOutStream(OutStr);
        TempExcelBuffer.SaveToStream(OutStr, true);
    end;

    local procedure AddCell480(var TempExcelBuffer: Record "Excel Buffer" temporary; RowNo: Integer; ColumnNo: Integer; CellValue: Text)
    begin
        TempExcelBuffer.Init();
        TempExcelBuffer.Validate("Row No.", RowNo);
        TempExcelBuffer.Validate("Column No.", ColumnNo);
        TempExcelBuffer."Cell Value as Text" := CopyStr(CellValue, 1, MaxStrLen(TempExcelBuffer."Cell Value as Text"));
        TempExcelBuffer."Cell Type" := TempExcelBuffer."Cell Type"::Text;
        TempExcelBuffer.Insert();
    end;

    local procedure ListOf480(First: Text; Second: Text) Result: List of [Text]
    begin
        Result.Add(First);
        Result.Add(Second);
    end;

    local procedure ListOf480(First: Text; Second: Text; Third: Text) Result: List of [Text]
    begin
        Result := ListOf480(First, Second);
        Result.Add(Third);
    end;

    local procedure FixtureText(): Text
    begin
        // A file as the original Tools for Power Users writes it: typed values, keys without periods.
        exit('{"TestCopyChildori":[{"RecordSystemId":"7f1b6a2e-0a9d-4c3e-9f54-2a1d8c0b7e11","PrimaryKeyFields":{"Code":"TJD-FIXTURE"},"Fields":{"Amount":12}}]}');
    end;

    local procedure InsertMarker(Source: Text[50])
    var
        Marker: Record "Test Run Marker";
    begin
        Marker.Init();
        Marker.Source := Source;
        Marker.Insert(true);
    end;

    local procedure DeleteMarkers()
    var
        Marker: Record "Test Run Marker";
    begin
        Marker.Reset();
        Marker.DeleteAll(true);
    end;

    /// <summary>Returns the text a check expects in the language of the test session.</summary>
    /// <param name="EnglishText">The text shown in an English session.</param>
    /// <param name="IcelandicText">The text shown in an Icelandic (1039) session.</param>
    /// <returns>The Icelandic text in an Icelandic session, otherwise the English text.</returns>
    local procedure SessionText(EnglishText: Text; IcelandicText: Text): Text
    begin
        if GlobalLanguage() = 1039 then
            exit(IcelandicText);
        exit(EnglishText);
    end;
}
