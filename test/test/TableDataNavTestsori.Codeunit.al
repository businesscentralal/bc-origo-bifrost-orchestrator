namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.TestLibraries.Utilities;

/// <summary>Issue #268: Tools navigation, worksheet preservation, read-only access and bilingual help.</summary>
codeunit 96463 "Table Data Nav Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";

    /// <summary>AC01/AC02: Bifröst opens the management list and the distinct worksheet in both languages.</summary>
    [Test]
    procedure AC01_OverviewOpensManagementAndWorksheet()
    begin
        VerifyNavigation(1033, true);
        VerifyNavigation(1039, true);
    end;

    /// <summary>AC01/AC02: an empty Playbooks list opens both tools without a selected record.</summary>
    [Test]
    procedure AC01_EmptyPlaybooksOpensManagementAndWorksheet()
    begin
        VerifyNavigation(1033, false);
        VerifyNavigation(1039, false);
    end;

    /// <summary>AC03: the table read role opens the action and exports an owned row without admin access.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure AC03_ReadRoleOpensAndExports()
    var
        Marker: Record "Test Run Marker";
        TempFilter: Record "Table Data Edit ori" temporary;
        AccessTo: Record "Table Data Access ori";
        JsonMgt: Codeunit "Table Data JSON Mgt ori";
        EditMgt: Codeunit "Table Data Edit Mgt ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Playbooks: TestPage "Playbooks ori";
        Management: TestPage "Table Data Management ori";
        Rows: JsonArray;
        RowToken: JsonToken;
        SourceToken: JsonToken;
        OwnedRows: Integer;
    begin
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetExactPermissionSet('LOGIN');
        LowerPermissions.AddPermissionSet('BIFROST Read ori');
        LowerPermissions.AddPermissionSet('BIFROST TblRead ori');
        // Parent-page access and the owned export fixture grant no table-management permissions.
        LowerPermissions.AddPermissionSet('Orch NoTools ori');
        LowerPermissions.AddPermissionSet('Orch TblDataT ori');
        Marker.SetRange(Source, 'X268-READ');
        Marker.DeleteAll(true);
        Marker.Init();
        Marker.Source := 'X268-READ';
        Marker.Insert(true);
        Marker.SetRange(Source, Marker.Source);
        // Expected permission errors roll back the transaction; retain the owned fixture until explicit cleanup.
        Commit();
        Assert.IsTrue(LowerPermissions.HasChangedPermissions(), 'Permissions are lowered');
        AccessTo.AssertReadAccess();
        asserterror AccessTo.AssertModifyAccess();
        Assert.ExpectedError(SessionText('modify access', 'breytingaaðgang'));
        ClearLastError();
        Playbooks.OpenView();
        Assert.IsTrue(Playbooks.TableData.Visible(), 'Read role sees Table Data');
        Management.Trap();
        Playbooks.TableData.Invoke();
        Management.Filter.SetFilter(ID, Format(Database::"Test Run Marker", 0, 9));
        Assert.IsTrue(Management.First(), 'Owned table is listed');
        Assert.IsTrue(Management.ExportRecordsJSONAction.Visible(), 'Read role sees JSON export');
        // The existing Edit records entry can open a viewer; the write boundary must refuse changes.
        asserterror EditMgt.SaveCell(Database::"Test Run Marker", Marker.SystemId, Marker.FieldNo(Source), 'X268-DENIED');
        Assert.ExpectedError(SessionText('modify access', 'breytingaaðgang'));
        ClearLastError();
        Rows := JsonMgt.ExportRows(Database::"Test Run Marker", false, '', TempFilter);
        foreach RowToken in Rows do
            if RowToken.SelectToken('Fields.Source', SourceToken) then
                if SourceToken.AsValue().AsText() = 'X268-READ' then
                    OwnedRows += 1;
        Assert.AreEqual(1, OwnedRows, 'Read role exports its owned row exactly once');
        Marker.Get(Marker."Entry No.");
        Assert.AreEqual('X268-READ', Marker.Source, 'The refused edit leaves the exported record unchanged');
        Management.Close();
        asserterror Playbooks.TableDataWorksheet.Invoke();
        Assert.ExpectedError(SessionText('The action with ID', 'Aðgerðin með auðkenni'));
        ClearLastError();
        Playbooks.Close();
        LowerPermissions.StopLoggingNAVPermissions();
        Marker.Delete(true);
        Commit();
    end;

    /// <summary>AC03: parent-page access alone neither exposes the tool nor permits export.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure AC03_NoReadRoleRefusesActionAndExport()
    var
        TempFilter: Record "Table Data Edit ori" temporary;
        AccessTo: Record "Table Data Access ori";
        JsonMgt: Codeunit "Table Data JSON Mgt ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        Playbooks: TestPage "Playbooks ori";
    begin
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetExactPermissionSet('LOGIN');
        LowerPermissions.AddPermissionSet('Orch NoTools ori');
        Assert.IsTrue(LowerPermissions.HasChangedPermissions(), 'Permissions are lowered');
        Assert.IsFalse(AccessTo.ReadPermission(), 'No table-data access');
        Playbooks.OpenView();
        asserterror Playbooks.TableData.Invoke();
        Assert.ExpectedError(SessionText('The action with ID', 'Aðgerðin með auðkenni'));
        ClearLastError();
        Playbooks.Close();
        asserterror JsonMgt.ExportRows(Database::"Test Run Marker", false, '', TempFilter);
        Assert.IsTrue(GetLastErrorText() <> '', 'Export is refused');
        ClearLastError();
        LowerPermissions.StopLoggingNAVPermissions();
    end;

    /// <summary>AC04: both help languages describe the new target, read role and separate worksheet.</summary>
    [Test]
    procedure AC04_HelpDescribesBothToolsAndReadRole()
    var
        Help: Codeunit "Help ori";
        Overview: Text;
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        Overview := Help.GetOverview();
        Assert.IsTrue(Overview.Contains('**Table Data** opens **Table Data Management**'), 'English target');
        Assert.IsTrue(Overview.Contains('**BIFROST TblRead ori** grants view and export'), 'English read role');
        Assert.IsTrue(Overview.Contains('**Table Data Worksheet** opens the original single-table worksheet'), 'English worksheet');
        Assert.IsFalse(Overview.Contains('**Table Data** requires **Bifrost Playbook Admin**'), 'No stale English restriction');
        GlobalLanguage(1039);
        Overview := Help.GetOverview();
        Assert.IsTrue(Overview.Contains('**Töflugögn** opna **Vinna með töflugögn**'), 'Icelandic target');
        Assert.IsTrue(Overview.Contains('**BIFROST TblRead ori** veitir skoðunar- og útflutningsheimildir'), 'Icelandic read role');
        Assert.IsTrue(Overview.Contains('**Vinnublað töflugagna** opnar upphaflega vinnublaðið'), 'Icelandic worksheet');
        Assert.IsFalse(Overview.Contains('**Töflugögn** krefjast heimildasamstæðunnar'), 'No stale Icelandic restriction');
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure VerifyNavigation(LanguageId: Integer; FromOverview: Boolean)
    var
        Overview: TestPage "Bifrost ori";
        Playbooks: TestPage "Playbooks ori";
        Management: TestPage "Table Data Management ori";
        Worksheet: TestPage "Table Data ori";
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        if FromOverview then
            Overview.OpenView()
        else begin
            Playbooks.OpenView();
            Playbooks.Filter.SetFilter(Code, 'X268-NO-PLAYBOOK');
            Assert.IsFalse(Playbooks.First(), 'Empty-list edge case');
        end;
        Management.Trap();
        if FromOverview then
            Overview.TableDataTool.Invoke()
        else
            Playbooks.TableData.Invoke();
        if LanguageId = 1033 then
            Assert.AreEqual('Table Data Management', Management.Caption(), 'Management page 10035627')
        else
            Assert.AreEqual('Vinna með töflugögn', Management.Caption(), 'Management page 10035627');
        Assert.IsTrue(Management.ShowAuditFieldsField.Visible(), 'Audit option');
        Assert.IsTrue(Management.TempFilterCreatedAfterField.Visible(), 'Created after');
        Assert.IsTrue(Management.TempFilterCreatedUpToField.Visible(), 'Created up to');
        Assert.IsTrue(Management.TempFilterModifiedAfterField.Visible(), 'Modified after');
        Assert.IsTrue(Management.TempFilterModifiedUpToField.Visible(), 'Modified up to');
        Management.Close();
        Worksheet.Trap();
        if FromOverview then begin
            // #368: the worksheet is hidden on Bifröst; it opens from Bifrost Playbooks > Related > Tools.
            Overview.Close();
            Playbooks.OpenView();
        end;
        Playbooks.TableDataWorksheet.Invoke();
        Worksheet.PageSizeField.AssertEquals(50);
        Worksheet.Close();
        Playbooks.Close();
        GlobalLanguage(PreviousLanguage);
    end;

    /// <summary>Linking a mapping that has a child under a root mapping indents it to 1 and its child to 2.</summary>
    [Test]
    procedure LinkUnderRootIndentsChildAndGrandchild()
    var
        RootMapping: Record "Copy Table Mapping ori";
        ChildMapping: Record "Copy Table Mapping ori";
        GrandchildMapping: Record "Copy Table Mapping ori";
    begin
        ResetFixtures();
        // [GIVEN] A root mapping for the parent table, a child mapping for the child table that is not linked yet, and a
        // grandchild mapping under the child table
        CreateMapping(RootMapping, Database::"Test Copy Parent ori", 0);
        CreateMapping(ChildMapping, Database::"Test Copy Child ori", 0);
        CreateMapping(GrandchildMapping, Database::"Test Run Marker", Database::"Test Copy Child ori");
        ChildMapping.Find();
        GrandchildMapping.Find();
        Assert.AreEqual(0, ChildMapping.Indentation, 'The child mapping is a root before it is linked');
        Assert.AreEqual(1, GrandchildMapping.Indentation, 'The grandchild mapping is indented under the child');

        // [WHEN] The child mapping is linked under the root mapping
        ChildMapping."Parent Source Table ID" := Database::"Test Copy Parent ori";
        ChildMapping.Modify(true);

        // [THEN] The root stays at 0 and the new indentation of the whole chain below it is saved
        RootMapping.Find();
        ChildMapping.Find();
        GrandchildMapping.Find();
        Assert.AreEqual(0, RootMapping.Indentation, 'The root mapping is not indented');
        Assert.AreEqual(1, ChildMapping.Indentation, 'The child mapping is indented under the root');
        Assert.AreEqual(2, GrandchildMapping.Indentation, 'The grandchild mapping is indented under the child');

        GrandchildMapping.Delete(true);
        ChildMapping.Delete(true);
        RootMapping.Delete(true);
        ResetFixtures();
    end;

    /// <summary>#292 regression: a staged mapping without a source table does not make the next insert loop in the presentation order.</summary>
    [Test]
    procedure StagedRowDoesNotLoopPresentationOrder()
    var
        StagedMapping: Record "Copy Table Mapping ori";
        RootMapping: Record "Copy Table Mapping ori";
    begin
        ResetFixtures();
        // [GIVEN] A staged mapping without source or destination table (an incomplete header)
        StagedMapping.Init();
        StagedMapping.ID := CreateGuid();
        StagedMapping.Insert(true);

        // [WHEN] A root mapping is inserted after it (#292: GetLastChildID(0) looped forever on the staged row)
        CreateMapping(RootMapping, Database::"Test Copy Parent ori", 0);

        // [THEN] The insert completes, the root gets a presentation order and the staged row is unchanged
        RootMapping.Find();
        Assert.AreNotEqual(0, RootMapping."Presentation Order", 'The root mapping gets a presentation order');
        StagedMapping.Find();
        Assert.AreEqual(0, StagedMapping."Source Table ID", 'The staged mapping stays staged');

        RootMapping.Delete(true);
        StagedMapping.Delete(false);
        ResetFixtures();
    end;

    local procedure CreateMapping(var Mapping: Record "Copy Table Mapping ori"; SourceTableId: Integer; ParentSourceTableId: Integer)
    begin
        Clear(Mapping);
        Mapping.Init();
        Mapping.ID := CreateGuid();
        Mapping.Validate("Source Table ID", SourceTableId);
        Mapping.Validate("Destination Table ID", SourceTableId);
        Mapping."Parent Source Table ID" := ParentSourceTableId;
        Mapping."Manual Copy" := true;
        Mapping.Insert(true);
    end;

    local procedure ResetFixtures()
    var
        Mapping: Record "Copy Table Mapping ori";
        FieldMapping: Record "Copy Field Rule ori";
    begin
        Mapping.SetFilter("Source Table ID", '%1|%2|%3', Database::"Test Copy Parent ori", Database::"Test Copy Child ori", Database::"Test Run Marker");
        if Mapping.FindSet() then
            repeat
                FieldMapping.SetRange("Mapping ID", Mapping.ID);
                FieldMapping.DeleteAll(false);
            until Mapping.Next() = 0;
        Mapping.DeleteAll(false);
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
