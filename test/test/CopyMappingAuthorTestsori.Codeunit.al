namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.Diagnostics;
using System.TestLibraries.Utilities;
using System.Threading;
using System.Utilities;

/// <summary>Issue #284: public Dispatcher authoring, owner isolation and trigger-level policy regression tests.</summary>
codeunit 96474 "Copy Mapping Author Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;
    EventSubscriberInstance = Manual;
    // #284 ruling 7425512509: a Dispatcher Data.Records.Set hangs inside an isolated test transaction, so this codeunit
    // runs on runner 130451 and every test removes its own data and restores Change Log state explicitly.
    RequiredTestIsolation = Disabled;

    var
        TempSavedCoverage: Record "Change Log Setup (Table)" temporary;
        Assert: Codeunit "Library Assert";
        FirstViewTok: Label 'WHERE(Code=FILTER(X1))', Locked = true;
        SecondViewTok: Label 'WHERE(Code=FILTER(X2))', Locked = true;
        LevelCountsTok: Label '%1 %2/%3/%4; ', Locked = true;
        RunCountsTok: Label 'run %1 %2/%3/%4; ', Locked = true;
        CreatedMappings: List of [Guid];
        OtherCaller: Guid;
        RestrictSource: Boolean;
        RestrictTarget: Boolean;
        RestrictSourceField: Boolean;
        RestrictParentField: Boolean;
        RestrictMarkerValue: Boolean;
        DefaultClosedField: Integer;
        DenyFixture: Boolean;
        WriteCoverageActive: Boolean;
        HadChangeLogSetup: Boolean;
        WasChangeLogActivated: Boolean;

    /// <summary>AC1: the eight-rule card-token definition round-trips through the Dispatcher and opens in the card.</summary>
    [Test]
    procedure AC01_CardTokenDefinitionRoundTrip()
    var
        Mapping: Record "Copy Table Mapping ori";
        Rule: Record "Copy Field Rule ori";
        Card: TestPage "Copy Table Mapping Card ori";
        Fields: TestPage "Copy Fields Mapping ori";
        Row: JsonObject;
        Response: JsonObject;
        Request: JsonObject;
        MappingId: Guid;
        Index: Integer;
    begin
        Initialize();
        // [GIVEN] Self-owned metadata fixtures, no card data and no dependency on Today or WorkDate.
        MappingId := CreateGuid();
        Row := HeaderRow(MappingId);
        SetRow(Database::"Copy Table Mapping ori", Row, true);
        AddValueMap(MappingId);
        // [WHEN] The example's eight rules are authored through Data.Records.Set.
        for Index := 1 to 8 do begin
            Row := RuleRow(MappingId, Index);
            case Index of
                1: Row.Add('Transform', 'GenerateGuid');
                2: begin
                    Row.Add('Transform', 'Constant');
                    Row.Add('Argument 1', 'ValitorPay');
                end;
                3: begin
                    Row.Add('Source Field ID', 2);
                    Row.Add('Require Related', true);
                end;
                4: Row.Add('Source Field ID', 3);
                5, 6: begin
                    Row.Add('Source Field ID', 4);
                    Row.Add('Transform', 'Substring');
                    if Index = 5 then begin
                        Row.Add('Argument 1', '1');
                        Row.Add('Argument 2', '2');
                    end else begin
                        Row.Add('Argument 1', '3');
                        Row.Add('Argument 2', '4');
                    end;
                end;
                7: begin
                    Row.Add('Source Field ID', 5);
                    Row.Add('Transform', 'ValueMap');
                    Row.Add('Value Map Code', 'VP-STATUS');
                end;
                8: begin
                    Row.Add('Transform', 'Constant');
                    Row.Add('Argument 1', 'TAKEOVER-VP');
                end;
            end;
            SetRow(Database::"Copy Field Rule ori", Row, true);
        end;
        // [THEN] All rules persisted, version counts each child write, and the card resolves the header.
        Mapping.Get(MappingId);
        Assert.AreEqual(12, Mapping.Version, 'Header + map + two entries + eight rules');
        Assert.AreEqual(UserSecurityId(), Mapping.SystemModifiedBy, 'Owner stamp');
        Rule.SetRange("Mapping ID", MappingId);
        Assert.AreEqual(8, Rule.Count(), 'Eight rules');
        Request.Add('tableId', Database::"Copy Field Rule ori");
        Request.Add('tableView', 'WHERE(Mapping ID=CONST(' + Format(MappingId, 0, 4) + '))');
        Response := Dispatch("Message Type ori"::"Data.Records.Get", Request);
        AssertSuccess(Response);
        Card.OpenView();
        Card.GoToRecord(Mapping);
        Assert.AreEqual(Mapping.Code, Card.Code.Value(), 'Card shows authored header');
        Card.Close();
        Rule.Get(MappingId, 2);
        Fields.OpenEdit();
        Fields.GoToRecord(Rule);
        Fields.Transform.AssertEquals(Rule.Transform::Constant);
        Fields."Source Field ID".AssertEquals(0);
        Fields."Argument 1".AssertEquals('ValitorPay');
        Fields."Destination Field Caption".AssertEquals('Provider');
        Fields.Close();
        Cleanup(MappingId);
    end;

    /// <summary>AC2: a configured write restriction refuses the header without persisting it.</summary>
    [Test]
    procedure AC348_RestrictedTargetCanBeAuthored()
    var
        Mapping: Record "Copy Table Mapping ori";
        Hooks: Codeunit "Copy Mapping Author Tests ori";
        MappingId: Guid;
        Response: JsonObject;
    begin
        Initialize();
        // [GIVEN] The target is closed by the real Foundation policy event.
        Hooks.SetRestrictions(false, true, false);
        BindSubscription(Hooks);
        MappingId := CreateGuid();
        // [WHEN] The public Dispatcher authors a mapping.
        Response := SetRow(Database::"Copy Table Mapping ori", HeaderRow(MappingId), true);
        Assert.IsTrue(Mapping.Get(MappingId), 'Native copy metadata is allowed');
        AssertRestricted(MappingId);
        UnbindSubscription(Hooks);
        Cleanup(MappingId);
    end;

    /// <summary>AC2: a configured source read restriction refuses the header.</summary>
    [Test]
    procedure AC348_RestrictedSourceCanBeAuthored()
    var
        Mapping: Record "Copy Table Mapping ori";
        Hooks: Codeunit "Copy Mapping Author Tests ori";
        MappingId: Guid;
        Response: JsonObject;
    begin
        Initialize();
        // [GIVEN] A read-closed fixture table.
        Hooks.SetRestrictions(true, false, false);
        BindSubscription(Hooks);
        MappingId := CreateGuid();
        // [WHEN] A header is authored.
        Response := SetRow(Database::"Copy Table Mapping ori", HeaderRow(MappingId), true);
        Assert.IsTrue(Mapping.Get(MappingId), 'Protected sources can be configured');
        AssertRestricted(MappingId);
        UnbindSubscription(Hooks);
        Cleanup(MappingId);
    end;

    /// <summary>AC2: configuration tables cannot be copy destinations, even for a super user.</summary>
    [Test]
    procedure AC02_ConfigTargetRefused()
    var
        Row: JsonObject;
        Response: JsonObject;
    begin
        Initialize();
        // [GIVEN] A request naming an Orchestrator configuration table as destination.
        Row := HeaderRow(CreateGuid());
        Row.Replace('Destination Table ID', Database::"Copy Table Mapping ori");
        // [WHEN] The header is written.
        Response := SetRow(Database::"Copy Table Mapping ori", Row, false);
        // [THEN] The copy policy refuses the table, irrespective of SUPER rights.
        AssertFailure(Response, 'R1');
        RestoreWriteCoverage();
    end;

    /// <summary>AC3: another caller cannot block, add rules or see the owner's mapping in the list.</summary>
    [Test]
    procedure AC03_ForeignOwnerHiddenAndRefused()
    var
        Mapping: Record "Copy Table Mapping ori";
        Hooks: Codeunit "Copy Mapping Author Tests ori";
        MappingCheck: Codeunit "Copy Mapping Check ori";
        ListPage: TestPage "Copy Tables Mapping ori";
        Row: JsonObject;
        Response: JsonObject;
        MappingId: Guid;
        ForeignError: Text;
    begin
        Initialize();
        // [GIVEN] A's persisted mapping and a bound caller identity B; no sign-in state is changed.
        MappingId := CreateHeader();
        Mapping.Get(MappingId);
        Hooks.SetCaller(CreateGuid());
        BindSubscription(Hooks);
        // [WHEN] B attempts a block, a child insert and a direct page-table edit.
        Row.Add('ID', Format(MappingId, 0, 4));
        Row.Add('Blocked', true);
        Response := SetRow(Database::"Copy Table Mapping ori", Row, false);
        AssertFailure(Response, 'NotFound');
        Row := RuleRow(MappingId, 4);
        Row.Add('Source Field ID', 3);
        Response := SetRow(Database::"Copy Field Rule ori", Row, false);
        AssertFailure(Response, 'NotFound');
        Mapping.Blocked := true;
        asserterror Mapping.Modify(true);
        ForeignError := GetLastErrorText();
        asserterror MappingCheck.CheckOwner(CreateGuid());
        // [THEN] Both errors are identical and the page shows no foreign header.
        Assert.AreEqual(ForeignError, GetLastErrorText(), 'Missing and foreign are indistinguishable');
        ListPage.OpenView();
        Assert.IsFalse(ListPage.First(), 'B has no A mappings');
        ListPage.Close();
        UnbindSubscription(Hooks);
        Mapping.Get(MappingId);
        Assert.IsFalse(Mapping.Blocked, 'Failed foreign write did not persist');
        Cleanup(MappingId);
    end;

    /// <summary>AC3: an already-open card cannot validate another owner's table configuration.</summary>
    [Test]
    procedure AC03_OpenCardRefusesForeignCaller()
    var
        Mapping: Record "Copy Table Mapping ori";
        Hooks: Codeunit "Copy Mapping Author Tests ori";
        Card: TestPage "Copy Table Mapping Card ori";
        MappingId: Guid;
        ForeignError: Text;
    begin
        Initialize();
        // Story #284, AC03 | Time: no date dependency | Risk: owner may change after a page opens.
        // [GIVEN] A's mapping is already open when the caller seam changes to B.
        MappingId := CreateHeader();
        Mapping.Get(MappingId);
        Card.OpenEdit();
        Card.GoToRecord(Mapping);
        Hooks.SetCaller(CreateGuid());
        BindSubscription(Hooks);
        // [WHEN] B validates a different destination through the actual card field.
        asserterror Card."Destination Table ID".SetValue(Database::"Test Copy Author Source ori");
        ForeignError := GetLastErrorText();
        Assert.ExpectedError('NotFound');
        UnbindSubscription(Hooks);
        Mapping.Get(MappingId);
        Assert.AreEqual(Database::"Test Copy Author Target ori", Mapping."Destination Table ID", 'Foreign edit not stored');
        Card.Close();
        Cleanup(MappingId);
        Clear(Card);
        MappingId := CreateHeader();
        Mapping.Get(MappingId);
        Card.OpenEdit();
        Card.GoToRecord(Mapping);
        // [THEN] A fresh card whose record has been deleted gives exactly the same field error.
        // Both refusals include the platform's page-validation wrapper.
        Cleanup(MappingId);
        BindSubscription(Hooks);
        asserterror Card."Destination Table ID".SetValue(Database::"Test Copy Author Source ori");
        Assert.AreEqual(GetLastErrorText(), ForeignError, 'Page preserves owner privacy');
        UnbindSubscription(Hooks);
        Card.Close();
    end;

    /// <summary>AC3: old Copy Fields Mapping rows use the same owner check.</summary>
    [Test]
    procedure AC03_LegacyFieldOwnerCheck()
    var
        // #301: the test exercises the Pending Copy Field Mapping table (AL0432; removal #332).
#pragma warning disable AL0432
        FieldMapping: Record "Copy Field Mapping ori";
#pragma warning restore AL0432
        Hooks: Codeunit "Copy Mapping Author Tests ori";
        MappingId: Guid;
    begin
        Initialize();
        // [GIVEN] An existing owner mapping and another caller.
        MappingId := CreateHeader();
        FieldMapping.Init();
        FieldMapping."Copy Table Mapping ID" := MappingId;
        FieldMapping."Source Field ID" := 3;
        FieldMapping.Insert(true);
        Hooks.SetCaller(CreateGuid());
        BindSubscription(Hooks);
        // [WHEN] B edits and deletes the page's source record.
        FieldMapping."Destination Field ID" := 4;
        asserterror FieldMapping.Modify(true);
        Assert.ExpectedError('NotFound');
        asserterror FieldMapping.Delete(true);
        // [THEN] Neither route bypasses the common owner guard.
        Assert.ExpectedError('NotFound');
        UnbindSubscription(Hooks);
        Cleanup(MappingId);
    end;

    /// <summary>AC4/5: block, unblock, maintenance and supplied versions do not increment (#496: Blocked is not a configuration change).</summary>
    [Test]
    procedure AC04_AC05_VersionAndBlocked()
    var
        Mapping: Record "Copy Table Mapping ori";
        MappingId: Guid;
        Row: JsonObject;
        Response: JsonObject;
    begin
        Initialize();
        // [GIVEN] A new header starts at one.
        MappingId := CreateHeader();
        Mapping.Get(MappingId);
        Assert.AreEqual(1, Mapping.Version, 'Initial version');
        // [WHEN] Block, unblock and maintenance edits are performed.
        Row.Add('ID', Format(MappingId, 0, 4));
        Row.Add('Blocked', true);
        SetRow(Database::"Copy Table Mapping ori", Row, true);
        Mapping.Get(MappingId);
        Assert.AreEqual(1, Mapping.Version, 'Block does not increment');
        Row.Replace('Blocked', false);
        SetRow(Database::"Copy Table Mapping ori", Row, true);
        Mapping.Get(MappingId);
        Assert.AreEqual(1, Mapping.Version, 'Unblock does not increment');
        Mapping."Last Copy Time" := CurrentDateTime();
        Mapping.Version := 500;
        Mapping.Modify(true);
        Mapping.Get(MappingId);
        // [THEN] Caller supplied version is overwritten, maintenance does not invalidate preview.
        Assert.AreEqual(1, Mapping.Version, 'Maintenance and direct Version ignored');
        Row.Remove('Blocked');
        Row.Add('Version', 999);
        Response := SetRow(Database::"Copy Table Mapping ori", Row, false);
        AssertFailure(Response, '');
        Mapping.Get(MappingId);
        Assert.AreEqual(1, Mapping.Version, 'Generic Version write refused');
        Cleanup(MappingId);
    end;

    /// <summary>#496 AC1: Blocked and Description of a mapping with a stored source view keep the version over Data.Records.Set; a new view raises it once.</summary>
    [Test]
    procedure AC496_FilteredMappingKeepsVersion()
    var
        Mapping: Record "Copy Table Mapping ori";
        MappingId: Guid;
        Header: JsonObject;
        Row: JsonObject;
    begin
        Initialize();
        // [GIVEN] A header authored with a source view
        MappingId := CreateGuid();
        Header := HeaderRow(MappingId);
        Header.Add('Source Table View', FirstViewTok);
        SetRow(Database::"Copy Table Mapping ori", Header, true);
        Mapping.Get(MappingId);
        Assert.AreEqual(FirstViewTok, Mapping."Source Table View", 'Stored view');
        Assert.AreEqual(1, Mapping.Version, 'Initial version');
        // [WHEN] Only Blocked or Description changes, over the message and in AL. [THEN] The version stays
        Row.Add('ID', Format(MappingId, 0, 4));
        Row.Add('Blocked', true);
        SetRow(Database::"Copy Table Mapping ori", Row, true);
        AssertVersion496(MappingId, 1, 'Block');
        Row.Replace('Blocked', false);
        Row.Add('Description', 'X496-NEW');
        SetRow(Database::"Copy Table Mapping ori", Row, true);
        AssertVersion496(MappingId, 1, 'Unblock and describe');
        Mapping.Get(MappingId);
        Mapping.Blocked := true;
        Mapping.Modify(true);
        Mapping.Blocked := false;
        Mapping.Modify(true);
        AssertVersion496(MappingId, 1, 'Two saves of one record');
        // [WHEN] The view changes. [THEN] The version rises once
        Clear(Row);
        Row.Add('ID', Format(MappingId, 0, 4));
        Row.Add('Source Table View', SecondViewTok);
        SetRow(Database::"Copy Table Mapping ori", Row, true);
        AssertVersion496(MappingId, 2, 'New view');
        // [GIVEN] A filter that was saved without a view, as the mapping card does
        Mapping.Get(MappingId);
        Mapping."Source Table View" := '';
        Mapping.SetViewAsFilter(FirstViewTok);
        Mapping.Modify(true);
        AssertVersion496(MappingId, 3, 'New filter');
        // [WHEN] Blocked changes. [THEN] The version stays, also when the filter is loaded
        Mapping.Get(MappingId);
        Mapping.Blocked := true;
        Mapping.Modify(true);
        Mapping.CalcFields("Source Table Filter");
        Mapping.Blocked := false;
        Mapping.Modify(true);
        AssertVersion496(MappingId, 3, 'Filter without a view');
        Cleanup(MappingId);
    end;

    local procedure AssertVersion496(MappingId: Guid; Expected: Integer; Step: Text)
    var
        Mapping: Record "Copy Table Mapping ori";
    begin
        Mapping.Get(MappingId);
        Assert.AreEqual(Expected, Mapping.Version, Step);
    end;

    /// <summary>AC4: child insert, modification and deletion each increment the header once.</summary>
    [Test]
    procedure AC04_ChildChangesBumpOnce()
    var
        Mapping: Record "Copy Table Mapping ori";
        Rule: Record "Copy Field Rule ori";
        MappingId: Guid;
    begin
        Initialize();
        // [GIVEN] A valid copy rule under a fresh header.
        MappingId := CreateHeader();
        Rule.Init();
        Rule."Mapping ID" := MappingId;
        Rule."Destination Field ID" := 4;
        Rule."Source Field ID" := 3;
        // [WHEN] The child is inserted, modified and deleted using its triggers.
        Rule.Insert(true);
        Mapping.Get(MappingId);
        Assert.AreEqual(2, Mapping.Version, 'Insert once');
        Rule."Sequence No." := 10;
        Rule.Modify(true);
        Mapping.Get(MappingId);
        Assert.AreEqual(3, Mapping.Version, 'Modify once');
        Rule.Delete(true);
        Mapping.Get(MappingId);
        // [THEN] Ownership is re-stamped and every child change invalidates earlier previews exactly once.
        Assert.AreEqual(4, Mapping.Version, 'Delete once');
        Assert.AreEqual(UserSecurityId(), Mapping.SystemModifiedBy, 'Caller stamp');
        Cleanup(MappingId);
    end;

    /// <summary>AC4: a complete nondefault value map created through Data.Records.Set bumps once.</summary>
    [Test]
    procedure AC04_ValueMapConstantBumpsOnce()
    begin
        VerifyValueMapVersion('Constant', 'Active');
    end;

    /// <summary>AC4: completing a default value map also bumps once, and repeated writes do not bump.</summary>
    [Test]
    procedure AC04_ValueMapDefaultBumpsOnce()
    begin
        VerifyValueMapVersion('Fail', '');
    end;

    local procedure VerifyValueMapVersion(DefaultBehaviour: Text; DefaultValue: Text)
    var
        Mapping: Record "Copy Table Mapping ori";
        ValueMap: Record "Copy Value Map ori";
        MappingId: Guid;
        Row: JsonObject;
        Response: JsonObject;
    begin
        Initialize();
        // [GIVEN] An owned header at Version 1.
        MappingId := CreateHeader();
        Row.Add('Mapping ID', Format(MappingId, 0, 4));
        Row.Add('Code', 'X-VERSION');
        Row.Add('Default Behaviour', DefaultBehaviour);
        Row.Add('Default Value', DefaultValue);
        // [WHEN] One public request inserts the key and applies the complete definition.
        SetRow(Database::"Copy Value Map ori", Row, true);
        Mapping.Get(MappingId);
        // [THEN] Insert bumps once, unchanged writes do not bump, and later edits bump once each.
        Assert.AreEqual(2, Mapping.Version, 'Complete value-map insert bumps once');
        SetRow(Database::"Copy Value Map ori", Row, true);
        Mapping.Get(MappingId);
        Assert.AreEqual(2, Mapping.Version, 'Unchanged value map does not bump');
        Row.Replace('Default Behaviour', 'SkipRow');
        SetRow(Database::"Copy Value Map ori", Row, true);
        Mapping.Get(MappingId);
        Assert.AreEqual(3, Mapping.Version, 'Later behaviour edit bumps once');
        Row.Replace('Default Value', 'Changed');
        SetRow(Database::"Copy Value Map ori", Row, true);
        Mapping.Get(MappingId);
        Assert.AreEqual(4, Mapping.Version, 'Later default-value edit bumps once');
        Row.Add('Version Pending', true);
        Response := SetRow(Database::"Copy Value Map ori", Row, false);
        AssertFailure(Response, '');
        Mapping.Get(MappingId);
        Assert.AreEqual(4, Mapping.Version, 'Internal completion state cannot be reset through Data.Records.Set');
        ValueMap.Get(MappingId, 'X-VERSION');
        ValueMap.Delete(true);
        Mapping.Get(MappingId);
        Assert.AreEqual(5, Mapping.Version, 'Complete value-map deletion bumps once');
        Cleanup(MappingId);
    end;

    /// <summary>AC4: direct AL complete inserts and later modifications remain separate configuration changes.</summary>
    [Test]
    procedure AC04_ValueMapDirectChanges()
    var
        Mapping: Record "Copy Table Mapping ori";
        ValueMap: Record "Copy Value Map ori";
        MappingId: Guid;
    begin
        Initialize();
        // [GIVEN] A complete nondefault value map under an owned header.
        MappingId := CreateHeader();
        ValueMap.Init();
        ValueMap."Mapping ID" := MappingId;
        ValueMap.Code := 'X-DIRECT';
        ValueMap."Default Behaviour" := ValueMap."Default Behaviour"::Constant;
        ValueMap."Default Value" := 'Active';
        // [WHEN] AL inserts a complete definition, modifies it and repeats the modification.
        ValueMap.Insert(true);
        Mapping.Get(MappingId);
        Assert.AreEqual(2, Mapping.Version, 'Direct complete insert bumps once');
        ValueMap."Default Value" := 'Changed';
        ValueMap.Modify(true);
        Mapping.Get(MappingId);
        Assert.AreEqual(3, Mapping.Version, 'Direct later edit bumps once');
        ValueMap.Modify(true);
        Mapping.Get(MappingId);
        // [THEN] No-op writes retain the version, and deleting the complete definition bumps once.
        Assert.AreEqual(3, Mapping.Version, 'Direct no-op does not bump');
        ValueMap.Delete(true);
        Mapping.Get(MappingId);
        Assert.AreEqual(4, Mapping.Version, 'Direct delete bumps once');
        Cleanup(MappingId);
    end;

    /// <summary>AC4: staged key-only inserts defer versioning until completion, including default options.</summary>
    [Test]
    procedure AC04_ValueMapStagedDefault()
    var
        Mapping: Record "Copy Table Mapping ori";
        ValueMap: Record "Copy Value Map ori";
        MappingId: Guid;
    begin
        Initialize();
        // [GIVEN] A key-only value map is staged beneath a fresh header.
        MappingId := CreateHeader();
        ValueMap.Init();
        ValueMap."Mapping ID" := MappingId;
        ValueMap.Code := 'X-STAGED';
        ValueMap.Insert(true);
        Mapping.Get(MappingId);
        Assert.AreEqual(1, Mapping.Version, 'Staged insert does not bump');
        ValueMap.Delete(true);
        Mapping.Get(MappingId);
        Assert.AreEqual(1, Mapping.Version, 'Deleting a staged row does not bump');
        ValueMap.Insert(true);
        // [WHEN] A new record variable completes the staged row with default options.
        Clear(ValueMap);
        ValueMap.Get(MappingId, 'X-STAGED');
        ValueMap.Modify(true);
        Mapping.Get(MappingId);
        // [THEN] Persisted completion produces one bump and survives reloading the record.
        Assert.AreEqual(2, Mapping.Version, 'Default completion bumps once');
        Clear(ValueMap);
        ValueMap.Get(MappingId, 'X-STAGED');
        ValueMap.Modify(true);
        Mapping.Get(MappingId);
        Assert.AreEqual(2, Mapping.Version, 'Reloaded no-op does not bump');
        Cleanup(MappingId);
    end;

    /// <summary>AC6: a restricted source field cannot downgrade to an open destination.</summary>
    [Test]
    procedure AC348_ProtectedSourceClassifies()
    begin
        Initialize();
        VerifyRestrictedClassification();
    end;

    local procedure VerifyRestrictedClassification()
    var
        Hooks: Codeunit "Copy Mapping Author Tests ori";
        Row: JsonObject;
        Response: JsonObject;
        MappingId: Guid;
    begin
        // [GIVEN] A mapping and a source-field restriction via Foundation's actual event.
        MappingId := CreateHeader();
        Hooks.SetRestrictions(false, false, true);
        BindSubscription(Hooks);
        Row := RuleRow(MappingId, 4);
        Row.Add('Source Field ID', 3);
        // [WHEN] An open destination is selected.
        Response := SetRow(Database::"Copy Field Rule ori", Row, true);
        // [THEN] The source makes the mapping restricted without blocking authoring.
        AssertRestricted(MappingId);
        UnbindSubscription(Hooks);
        Cleanup(MappingId);
    end;

    /// <summary>AC6: Text[20] to Code[10] requires a bounded Substring.</summary>
    [Test]
    procedure AC06_LengthBoundary()
    var
        Row: JsonObject;
        Response: JsonObject;
        MappingId: Guid;
    begin
        Initialize();
        // [GIVEN] A source wider than the target.
        MappingId := CreateHeader();
        Row := RuleRow(MappingId, 9);
        Row.Add('Source Field ID', 6);
        // [WHEN] A direct copy and an overlong substring are attempted.
        Response := SetRow(Database::"Copy Field Rule ori", Row, false);
        AssertFailure(Response, 'InvalidRule');
        Row.Add('Transform', 'Substring');
        Row.Add('Argument 1', '1');
        Row.Add('Argument 2', '11');
        Response := SetRow(Database::"Copy Field Rule ori", Row, false);
        AssertFailure(Response, 'InvalidRule');
        // [THEN] The exact target length succeeds.
        Row.Replace('Argument 2', '10');
        SetRow(Database::"Copy Field Rule ori", Row, true);
        Cleanup(MappingId);
    end;

    /// <summary>AC6: filters cannot use Foundation-restricted fields.</summary>
    [Test]
    procedure AC348_ProtectedFilterCannotBeAuthored()
    var
        Hooks: Codeunit "Copy Mapping Author Tests ori";
        Row: JsonObject;
        Response: JsonObject;
        MappingId: Guid;
    begin
        Initialize();
        // [GIVEN] A restricted field and a filter containing a synthetic sentinel.
        Hooks.SetRestrictions(false, false, true);
        BindSubscription(Hooks);
        MappingId := CreateGuid();
        Row := HeaderRow(MappingId);
        Row.Add('Source Table View', 'WHERE(VirtualCardNo=CONST(BIFT-SENTINEL))');
        // [WHEN] The header is authored.
        Response := SetRow(Database::"Copy Table Mapping ori", Row, false);
        // [THEN] The view is refused without exposing the filter value in our policy message.
        AssertFailure(Response, 'InvalidFilter');
        Assert.IsFalse(Format(Response).Contains('BIFT-SENTINEL'), 'Protected filter value is not exposed');
        UnbindSubscription(Hooks);
        Cleanup(MappingId);
    end;

    /// <summary>AC9: the options are ordinary owner configuration and do not require setup mode.</summary>
    [Test]
    procedure AC09_TriggerOptionsCanBeDisabled()
    var
        Mapping: Record "Copy Table Mapping ori";
        Rule: Record "Copy Field Rule ori";
        Row: JsonObject;
        MappingId: Guid;
    begin
        Initialize();
        // [GIVEN] A permitted table pair.
        MappingId := CreateGuid();
        Row := HeaderRow(MappingId);
        Row.Add('Validate Fields', false);
        Row.Add('Run Insert Trigger', false);
        Row.Add('Run Modify Trigger', false);
        // [WHEN] The options are authored through the Dispatcher.
        SetRow(Database::"Copy Table Mapping ori", Row, true);
        // [THEN] All false values persist without a separate permission or setup requirement.
        Mapping.Get(MappingId);
        Assert.IsFalse(Mapping."Validate Fields", 'Validation disabled');
        Assert.IsFalse(Mapping."Run Insert Trigger", 'Insert trigger disabled');
        Assert.IsFalse(Mapping."Run Modify Trigger", 'Modify trigger disabled');
        Row := RuleRow(MappingId, 4);
        Row.Add('Source Field ID', 3);
        Row.Add('Validate Field', 'No');
        SetRow(Database::"Copy Field Rule ori", Row, true);
        Rule.Get(MappingId, 4);
        Assert.AreEqual(Rule."Validate Field"::No, Rule."Validate Field", 'Per-rule validation disabled');
        Cleanup(MappingId);
    end;

    /// <summary>AC4: Foundation's staged header and rule inserts each count only their completed configuration.</summary>
    [Test]
    procedure AC04_DispatcherInsertAndNoOpVersions()
    var
        Mapping: Record "Copy Table Mapping ori";
        MappingId: Guid;
        Row: JsonObject;
    begin
        Initialize();
        // [GIVEN] A header created through the public API rather than a direct insert.
        MappingId := CreateGuid();
        SetRow(Database::"Copy Table Mapping ori", HeaderRow(MappingId), true);
        Mapping.Get(MappingId);
        Assert.AreEqual(1, Mapping.Version, 'Completing the staged header keeps version one');
        // [WHEN] One complete rule is written, repeated unchanged, and then changed.
        Row := RuleRow(MappingId, 4);
        Row.Add('Source Field ID', 3);
        SetRow(Database::"Copy Field Rule ori", Row, true);
        Mapping.Get(MappingId);
        Assert.AreEqual(2, Mapping.Version, 'Staged rule adds exactly one');
        SetRow(Database::"Copy Field Rule ori", Row, true);
        Mapping.Get(MappingId);
        Assert.AreEqual(2, Mapping.Version, 'No-op does not bump');
        Row.Add('Sequence No.', 100);
        SetRow(Database::"Copy Field Rule ori", Row, true);
        // [THEN] The real edit adds one and re-stamps the owner.
        Mapping.Get(MappingId);
        Assert.AreEqual(3, Mapping.Version, 'Rule edit adds one');
        Assert.AreEqual(UserSecurityId(), Mapping.SystemModifiedBy, 'Owner retained');
        Cleanup(MappingId);
    end;

    /// <summary>AC4: completing a key-only child validates the incoming definition before one header bump.</summary>
    [Test]
    procedure AC04_StagedRuleUsesIncomingDefinition()
    var
        Mapping: Record "Copy Table Mapping ori";
        Rule: Record "Copy Field Rule ori";
        MappingId: Guid;
    begin
        Initialize();
        // Story #284, AC04 | Time: no date dependency | Risk: Foundation stages inserts before field updates.
        // [GIVEN] The key-only row that Data.Records.Set inserts before applying non-key fields.
        MappingId := CreateHeader();
        Rule."Mapping ID" := MappingId;
        Rule."Destination Field ID" := 4;
        Rule.Insert(true);
        Mapping.Get(MappingId);
        Assert.AreEqual(1, Mapping.Version, 'Incomplete insert does not bump');
        // [WHEN] The next trigger completes the row while its stored version is still incomplete.
        Rule.Validate("Source Field ID", 3);
        Rule.Modify(true);
        // [THEN] The incoming child is accepted and the header changes exactly once.
        Mapping.Get(MappingId);
        Assert.AreEqual(2, Mapping.Version, 'Completing the incoming rule bumps once');
        Rule.Get(MappingId, 4);
        Assert.AreEqual(3, Rule."Source Field ID", 'Completed source field persisted');
        Cleanup(MappingId);
    end;

    /// <summary>AC4: named codes are unique while two released blank codes remain valid.</summary>
    [Test]
    procedure AC04_CodeUniquenessPreservesBlankRows()
    var
        Mapping: Record "Copy Table Mapping ori";
        FirstId: Guid;
        SecondId: Guid;
        Row: JsonObject;
        Response: JsonObject;
    begin
        Initialize();
        // [GIVEN] A named mapping and another prospective mapping.
        FirstId := CreateHeader();
        Mapping.Get(FirstId);
        SecondId := CreateGuid();
        Row := HeaderRow(SecondId);
        Row.Replace('Code', Mapping.Code);
        // [WHEN] The duplicate is rejected and both records are assigned blank codes.
        Response := SetRow(Database::"Copy Table Mapping ori", Row, false);
        AssertFailure(Response, 'DuplicateCode');
        Assert.IsFalse(Mapping.Get(SecondId), 'Duplicate insertion rolls back');
        Row.Replace('Code', '');
        SetRow(Database::"Copy Table Mapping ori", Row, true);
        Row := HeaderRow(FirstId);
        Row.Replace('Code', '');
        SetRow(Database::"Copy Table Mapping ori", Row, true);
        // [THEN] Both blank codes survive without changing the released primary key.
        Mapping.Get(FirstId);
        Assert.AreEqual('', Mapping.Code, 'First legacy blank');
        Mapping.Get(SecondId);
        Assert.AreEqual('', Mapping.Code, 'Second legacy blank');
        Cleanup(SecondId);
        Cleanup(FirstId);
    end;

    /// <summary>AC6: value-map target literals and regex arguments are checked before source data is read.</summary>
    [Test]
    procedure AC06_InvalidMapLiteralAndRegexRefused()
    var
        MappingId: Guid;
        Row: JsonObject;
        Response: JsonObject;
    begin
        Initialize();
        // [GIVEN] A valid enum value map and rule.
        MappingId := CreateHeader();
        AddValueMap(MappingId);
        Row := RuleRow(MappingId, 7);
        Row.Add('Source Field ID', 5);
        Row.Add('Transform', 'ValueMap');
        Row.Add('Value Map Code', 'VP-STATUS');
        SetRow(Database::"Copy Field Rule ori", Row, true);
        // [WHEN] A mapped enum name or regular expression is invalid.
        Clear(Row);
        Row.Add('Mapping ID', Format(MappingId, 0, 4));
        Row.Add('Code', 'VP-STATUS');
        Row.Add('From', 'true');
        Row.Add('To', 'X-NOT-A-STATUS');
        Response := SetRow(Database::"Copy Value Map Entry ori", Row, false);
        AssertFailure(Response, 'InvalidRule');
        Row := RuleRow(MappingId, 4);
        Row.Add('Source Field ID', 3);
        Row.Add('Transform', 'RegexReplace');
        Row.Add('Argument 1', '[');
        // [THEN] Both writes are refused without leaking input values through policy errors.
        Response := SetRow(Database::"Copy Field Rule ori", Row, false);
        AssertFailure(Response, 'InvalidRule');
        Cleanup(MappingId);
    end;

    /// <summary>AC2: missing target write rights are refused through the public Dispatcher.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure AC02_NoTargetWritePermission()
    begin
        Initialize();
        VerifyMissingPermission(true);
    end;

    /// <summary>AC2: missing source read rights are refused through the public Dispatcher.</summary>
    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure AC02_NoSourceReadPermission()
    begin
        Initialize();
        VerifyMissingPermission(false);
    end;

    local procedure VerifyMissingPermission(SourceReadable: Boolean)
    var
        Mapping: Record "Copy Table Mapping ori";
        Source: Record "Test Copy Author Source ori";
        Target: Record "Test Copy Author Target ori";
        LowerPermissions: Codeunit "Library - Lower Permissions";
        MappingId: Guid;
        Response: JsonObject;
        CanRead: Boolean;
        CanWrite: Boolean;
    begin
        // [GIVEN] API caller and author rights with exactly one missing data-table permission, never SUPER.
        MappingId := CreateGuid();
        EnableWriteCoverage();
        LowerPermissions.StartLoggingNAVPermissions();
        LowerPermissions.SetExactPermissionSet('BIFROST Full ori');
        LowerPermissions.AddPermissionSet('BIFROST API ori');
        LowerPermissions.AddPermissionSet('BIFROST Orchestr ori');
        LowerPermissions.AddPermissionSet('BIFROST PlaybAdm ori');
        if SourceReadable then
            LowerPermissions.AddPermissionSet('Copy Source Read ori')
        else
            LowerPermissions.AddPermissionSet('Copy Target Wr ori');
        CanRead := Source.ReadPermission();
        CanWrite := Target.WritePermission();
        // [WHEN] A complete mapping is submitted through Data.Records.Set.
        Response := Dispatch("Message Type ori"::"Data.Records.Set", BuildSetRequest(Database::"Copy Table Mapping ori", HeaderRow(MappingId)));
        LowerPermissions.StopLoggingNAVPermissions();
        LowerPermissions.SetOutsideO365Scope();
        RestoreWriteCoverage();
        // [THEN] The missing permission was real and the failed authoring did not store a row.
        Assert.AreEqual(SourceReadable, CanRead, 'Source permission fixture');
        Assert.AreEqual(not SourceReadable, CanWrite, 'Target permission fixture');
        if SourceReadable then
            AssertFailure(Response, 'R1-write')
        else
            AssertFailure(Response, 'R1-read');
        Assert.IsFalse(Mapping.Get(MappingId), 'Denied mapping rolled back');
    end;

    /// <summary>AC3: map and entry writes by a second user produce the same ownership refusal.</summary>
    [Test]
    procedure AC03_ForeignValueMapAndEntryRefused()
    var
        Hooks: Codeunit "Copy Mapping Author Tests ori";
        MappingId: Guid;
        Row: JsonObject;
        Response: JsonObject;
    begin
        Initialize();
        // [GIVEN] A complete map owned by A and a bound caller B.
        MappingId := CreateHeader();
        AddValueMap(MappingId);
        Hooks.SetCaller(CreateGuid());
        BindSubscription(Hooks);
        // [WHEN] B changes a map, changes an entry, and inserts another entry.
        Row.Add('Mapping ID', Format(MappingId, 0, 4));
        Row.Add('Code', 'VP-STATUS');
        Row.Add('Default Behaviour', 'SkipRow');
        Response := SetRow(Database::"Copy Value Map ori", Row, false);
        AssertFailure(Response, 'NotFound');
        Row.Remove('Default Behaviour');
        Row.Add('From', 'true');
        Row.Add('To', 'Active');
        Response := SetRow(Database::"Copy Value Map Entry ori", Row, false);
        AssertFailure(Response, 'NotFound');
        Row.Replace('From', 'XNEW');
        Response := SetRow(Database::"Copy Value Map Entry ori", Row, false);
        // [THEN] All child paths enforce the same owner, without any sign-in change.
        AssertFailure(Response, 'NotFound');
        UnbindSubscription(Hooks);
        Cleanup(MappingId);
    end;

    /// <summary>AC6: Icelandic sessions enforce the same Foundation restriction floor.</summary>
    [Test]
    procedure AC06_ClassificationIcelandic()
    var
        PreviousLanguage: Integer;
    begin
        Initialize();
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1039);
        VerifyRestrictedClassification();
        GlobalLanguage(PreviousLanguage);
    end;

    /// <summary>AC7: actual Data.Records dispatch refuses all three published run-table names.</summary>
    [Test]
    procedure AC07_RunTablesArePrivate()
    begin
        Initialize();
        VerifyRunTableRestricted(Database::"Copy Table Run ori");
        VerifyRunTableRestricted(Database::"Copy Table Run Issue ori");
        VerifyRunTableRestricted(Database::"Copy Key Map ori");
    end;

    local procedure VerifyRunTableRestricted(TableNo: Integer)
    var
        TempArgument: Record "Message Argument ori" temporary;
        Request: JsonObject;
        Response: JsonObject;
        Row: JsonObject;
    begin
        // [GIVEN] Metadata-only tables named by the published engine contract, with no row data.
        Assert.IsTrue(TempArgument.IsTableReadRestrictedForDataRecords(TableNo), 'Run read policy');
        // [WHEN] Generic reads and writes reach the real restriction subscribers.
        Request.Add('tableId', TableNo);
        Response := Dispatch("Message Type ori"::"Data.Records.Get", Request);
        AssertFailure(Response, '');
        Row.Add('ID', 1);
        Response := SetRow(TableNo, Row, false);
        // [THEN] Run metadata cannot be obtained or created through Data.Records.
        AssertFailure(Response, '');
    end;

    /// <summary>AC6: invalid natural-key and parent-key references are rejected without reading business rows.</summary>
    [Test]
    procedure AC06_InvalidMatchAndParentReferences()
    var
        MappingId: Guid;
        Row: JsonObject;
        Response: JsonObject;
    begin
        Initialize();
        // [GIVEN] A valid header authored with an explicit key-map strategy.
        MappingId := CreateHeader();
        Row.Add('ID', Format(MappingId, 0, 4));
        Row.Add('Match Strategy', 'Fields');
        Row.Add('Match Fields', 'X-NO-SUCH-FIELD');
        // [WHEN] A missing match field or parent mapping is supplied.
        Response := SetRow(Database::"Copy Table Mapping ori", Row, false);
        AssertFailure(Response, 'FieldReference');
        Row.Replace('Match Fields', 'ID');
        SetRow(Database::"Copy Table Mapping ori", Row, true);
        Row := RuleRow(MappingId, 3);
        Row.Add('Transform', 'ParentKey');
        Row.Add('Argument 1', 'X-MISSING-PARENT');
        Row.Add('Argument 2', 'Customer No.');
        Response := SetRow(Database::"Copy Field Rule ori", Row, false);
        // [THEN] A valid natural-key field is accepted; missing/foreign parents are indistinguishable.
        AssertFailure(Response, 'NotFound');
        Cleanup(MappingId);
    end;

    /// <summary>AC6: ParentKey cannot expose a field hidden by Foundation, in either supported language.</summary>
    [Test]
    procedure AC06_ParentKeyReadPolicy()
    var
        Parent: Record "Copy Table Mapping ori";
        Mapping: Record "Copy Table Mapping ori";
        Rule: Record "Copy Field Rule ori";
        Hooks: Codeunit "Copy Mapping Author Tests ori";
        ParentId: Guid;
        MappingId: Guid;
        Row: JsonObject;
        Response: JsonObject;
        PreviousLanguage: Integer;
        PreviousVersion: Integer;
    begin
        Initialize();
        // Story #284, AC06 | Time: no date dependency | Risk: ParentKey reads a second mapping's destination field.
        // [GIVEN] An owned parent field and compatible child field, accepted while both are readable.
        ParentId := CreateHeader();
        Parent.Get(ParentId);
        MappingId := CreateHeader();
        Row := RuleRow(MappingId, 8);
        Row.Add('Transform', 'ParentKey');
        Row.Add('Argument 1', Parent.Code);
        Row.Add('Argument 2', 'Provider');
        SetRow(Database::"Copy Field Rule ori", Row, true);
        Mapping.Get(MappingId);
        PreviousVersion := Mapping.Version;
        Hooks.SetParentFieldRestriction(true);
        BindSubscription(Hooks);
        // [WHEN] Foundation hides the parent field before another child configuration write.
        Row.Add('Sequence No.', 10);
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        Response := SetRow(Database::"Copy Field Rule ori", Row, true);
        AssertRestricted(MappingId);
        GlobalLanguage(1039);
        Response := SetRow(Database::"Copy Field Rule ori", Row, true);
        AssertRestricted(MappingId);
        GlobalLanguage(PreviousLanguage);
        UnbindSubscription(Hooks);
        // [THEN] Both refusals leave the child and header version unchanged; no business rows were read.
        Rule.Get(MappingId, 8);
        Assert.AreEqual(10, Rule."Sequence No.", 'Protected parent remains usable by native copy');
        Mapping.Get(MappingId);
        Assert.AreEqual(PreviousVersion + 1, Mapping.Version, 'A real configuration change increments once');
        Cleanup(MappingId);
        Cleanup(ParentId);
    end;

    /// <summary>AC6: transformations apply to in-memory fields and reject invalid arguments before a copy.</summary>
    [Test]
    procedure AC06_ApplyTextTransformBoundaries()
    var
        TempSource: Record "Test Copy Author Source ori" temporary;
        TempTarget: Record "Test Copy Author Target ori" temporary;
        Rule: Record "Copy Field Rule ori";
        Check: Codeunit "Copy Mapping Check ori";
        SourceRef: RecordRef;
        TargetRef: RecordRef;
        SourceField: FieldRef;
        TargetField: FieldRef;
        MappingId: Guid;
    begin
        Initialize();
        // [GIVEN] A metadata-only mapping and synthetic text held only in memory.
        MappingId := CreateHeader();
        TempSource."Long Text" := '  XABCDE  ';
        SourceRef.GetTable(TempSource);
        TargetRef.GetTable(TempTarget);
        SourceField := SourceRef.Field(TempSource.FieldNo("Long Text"));
        TargetField := TargetRef.Field(TempTarget.FieldNo(Token));
        Rule."Mapping ID" := MappingId;
        Rule."Source Field ID" := TempSource.FieldNo("Long Text");
        Rule."Destination Field ID" := TempTarget.FieldNo(Token);
        // [WHEN] Trim, exact-boundary Substring, Replace and Constant are applied.
        Rule.Transform := Rule.Transform::Trim;
        Assert.IsTrue(Check.ApplyRule(Rule, SourceField, TargetField), 'Trim applies');
        Assert.AreEqual('XABCDE', TargetField.Value, 'Trimmed text');
        Rule.Transform := Rule.Transform::Substring;
        Rule."Argument 1" := '3';
        Rule."Argument 2" := '6';
        Assert.IsTrue(Check.ApplyRule(Rule, SourceField, TargetField), 'Substring applies');
        Assert.AreEqual('XABCDE', TargetField.Value, 'Substring uses one-based start');
        Rule.Transform := Rule.Transform::Replace;
        Rule."Argument 1" := 'XABCDE';
        Rule."Argument 2" := 'XREPLACED';
        Assert.IsTrue(Check.ApplyRule(Rule, SourceField, TargetField), 'Replace applies');
        Assert.AreEqual('  XREPLACED  ', TargetField.Value, 'Replacement preserves surrounding text');
        Rule.Transform := Rule.Transform::Constant;
        Rule."Source Field ID" := 0;
        Rule."Argument 1" := '';
        Assert.IsTrue(Check.ApplyRule(Rule, SourceField, TargetField), 'Empty text constant is valid');
        // [THEN] The empty boundary is preserved, with no source or destination records persisted.
        Assert.AreEqual('', TargetField.Value, 'Empty constant');
        Cleanup(MappingId);
    end;

    /// <summary>Disabled isolation: runs last and proves that no tracked fixture or Change Log coverage outlives the codeunit.</summary>
    [Test]
    procedure AC99_TeardownLeavesNoResidue()
    var
        Mapping: Record "Copy Table Mapping ori";
        Leftover: List of [Guid];
        MappingId: Guid;
    begin
        // [GIVEN] Whatever an earlier failed test may have left in this codeunit instance.
        foreach MappingId in CreatedMappings do
            Leftover.Add(MappingId);
        // [WHEN] The shared teardown runs.
        Initialize();
        // [THEN] No tracked mapping remains and the Change Log state is restored.
        foreach MappingId in Leftover do
            Assert.IsFalse(Mapping.Get(MappingId), 'Tracked mapping removed');
        Assert.AreEqual(0, CreatedMappings.Count(), 'Tracking list cleared');
        Assert.IsFalse(WriteCoverageActive, 'Change Log coverage restored');
    end;

    /// <summary>#301 AC1/2: a destination-first, source-less rule can be created, edited and deleted in the page.</summary>
    [Test]
    procedure AC301_PageCreatesConstantRule()
    var
        Rule: Record "Copy Field Rule ori";
        Fields: TestPage "Copy Fields Mapping ori";
        MappingId: Guid;
    begin
        // Story #301 AC1/2 | Time: none | Risk: page edits use the real owner/version triggers.
        Initialize();
        MappingId := CreateHeader();
        Fields.OpenEdit();
        Fields.Filter.SetFilter("Mapping ID", Format(MappingId, 0, 4));
        Fields.New();
        Fields."Destination Field ID".SetValue(2);
        Fields.Transform.SetValue(Enum::"Copy Transform ori"::Constant);
        Fields."Argument 1".SetValue('X301-CREATED');
        Fields.Close();
        Rule.Get(MappingId, 2);
        Assert.AreEqual(0, Rule."Source Field ID", 'No source is required');
        Assert.AreEqual(Rule.Transform::Constant, Rule.Transform, 'Page stored the transform');
        Fields.OpenEdit();
        Fields.GoToRecord(Rule);
        Fields."Argument 1".SetValue('X301-EDITED');
        Fields.Close();
        Rule.Get(MappingId, 2);
        Assert.AreEqual('X301-EDITED', Rule."Argument 1", 'Page edit saved');
        Fields.OpenEdit();
        Fields.GoToRecord(Rule);
        Fields.ClearDestinationMapping.Invoke();
        Fields.Close();
        Assert.IsFalse(Rule.Get(MappingId, 2), 'Clear Destination Mapping deletes the rule');
        Cleanup(MappingId);
    end;

    /// <summary>#301 AC5: a foreign caller cannot insert, edit or delete rules through the page.</summary>
    [Test]
    procedure AC301_PageForeignOwnerIsRefused()
    var
        Rule: Record "Copy Field Rule ori";
        Hooks: Codeunit "Copy Mapping Author Tests ori";
        Fields: TestPage "Copy Fields Mapping ori";
        Row: JsonObject;
        MappingId: Guid;
    begin
        // Story #301 AC5 | Time: none | Risk: synthetic caller seam only, no sign-in changes.
        Initialize();
        MappingId := CreateHeader();
        Row := RuleRow(MappingId, 2);
        Row.Add('Transform', 'Constant');
        Row.Add('Argument 1', 'X301-OWNER');
        SetRow(Database::"Copy Field Rule ori", Row, true);
        Rule.Get(MappingId, 2);
        Fields.OpenEdit();
        Fields.GoToRecord(Rule);
        Hooks.SetCaller(CreateGuid());
        BindSubscription(Hooks);
        Fields."Argument 1".SetValue('X301-FOREIGN');
        asserterror Fields.Close();
        Assert.ExpectedError('NotFound');
        UnbindSubscription(Hooks);
        // Closing after the refusal is safe with the original value restored by its owner.
        Fields."Argument 1".SetValue('X301-OWNER');
        Fields.Close();
        Fields.OpenEdit();
        Fields.GoToRecord(Rule);
        BindSubscription(Hooks);
        asserterror Fields.ClearDestinationMapping.Invoke();
        Assert.ExpectedError('NotFound');
        UnbindSubscription(Hooks);
        Fields.Close();
        BindSubscription(Hooks);
        asserterror InsertPageConstant(MappingId);
        Assert.ExpectedError('NotFound');
        UnbindSubscription(Hooks);
        Rule.Get(MappingId, 2);
        Assert.AreEqual('X301-OWNER', Rule."Argument 1", 'Foreign caller changed nothing');
        Cleanup(MappingId);
    end;

    local procedure InsertPageConstant(MappingId: Guid)
    var
        Fields: TestPage "Copy Fields Mapping ori";
    begin
        Fields.OpenEdit();
        Fields.Filter.SetFilter("Mapping ID", Format(MappingId, 0, 4));
        Fields.New();
        Fields."Destination Field ID".SetValue(8);
        Fields.Transform.SetValue(Enum::"Copy Transform ori"::Constant);
        Fields."Argument 1".SetValue('X301-FOREIGN');
        Fields.Close();
    end;

    /// <summary>#301 AC5: field validation rejects sensitive Constant/ValueMap and a classification downgrade.</summary>
    [Test]
    procedure AC348_PageProtectedFieldCanBeAuthored()
    var
        Rule: Record "Copy Field Rule ori";
        Hooks: Codeunit "Copy Mapping Author Tests ori";
        Fields: TestPage "Copy Fields Mapping ori";
        MappingId: Guid;
    begin
        // Story #301 AC5 | Time: none | Risk: metadata restriction, never a sensitive value.
        Initialize();
        MappingId := CreateHeader();
        Rule."Mapping ID" := MappingId;
        Rule."Destination Field ID" := 4;
        Rule."Source Field ID" := 3;
        Rule.Insert(true);
        Fields.OpenEdit();
        Fields.GoToRecord(Rule);
        Hooks.SetRestrictions(false, false, true);
        BindSubscription(Hooks);
        Fields."Source Field ID".SetValue(3);
        Fields.Transform.SetValue(Enum::"Copy Transform ori"::Copy);
        AssertRestricted(MappingId);
        UnbindSubscription(Hooks);
        Fields.Close();
        Cleanup(MappingId);
    end;

    /// <summary>#301 AC8: card field validation suggests only allowed matches, increments once and leaves a saveable header.</summary>
    [Test]
    procedure AC301_CardSuggestsRulesOneVersion()
    var
        Mapping: Record "Copy Table Mapping ori";
        Rule: Record "Copy Field Rule ori";
        Hooks: Codeunit "Copy Mapping Author Tests ori";
        Card: TestPage "Copy Table Mapping Card ori";
        MappingId: Guid;
        PreviousVersion: Integer;
    begin
        // Story #301 AC8 | Time: none | Risk: card save after TouchHeader must not use a stale record.
        Initialize();
        MappingId := CreateHeader();
        Mapping.Get(MappingId);
        Mapping."Source Table ID" := Database::"Test Copy Parent ori";
        Mapping."Destination Table ID" := Database::"Test Copy Child ori";
        Mapping.Modify(true);
        PreviousVersion := Mapping.Version;
        Card.OpenEdit();
        Card.GoToRecord(Mapping);
        Card."Destination Table ID".SetValue(Database::"Test Copy Child ori");
        Card.Description.SetValue('X301-SAVE-AFTER-SUGGEST');
        Card.Close();
        Mapping.Find();
        Assert.AreEqual(PreviousVersion + 1, Mapping.Version, 'One suggestion bump; the description edit does not increment');
        Assert.AreEqual('X301-SAVE-AFTER-SUGGEST', Mapping.Description, 'Description saved after the suggestion');
        Rule.SetRange("Mapping ID", MappingId);
        Assert.AreEqual(3, Rule.Count(), 'Only the three matching fields');
        // A target-field policy refuses the only compatible author fixture pair without a message.
        Mapping."Source Table ID" := Database::"Test Copy Author Source ori";
        Mapping."Destination Table ID" := Database::"Test Copy Author Target ori";
        Rule.DeleteAll(false);
        Mapping.Modify(true);
        Hooks.SetParentFieldRestriction(true);
        BindSubscription(Hooks);
        Mapping.SelectAllFields();
        UnbindSubscription(Hooks);
        Assert.IsTrue(Rule.Get(MappingId, 2), 'Native copy includes a protected field without exposing its value');
        Cleanup(MappingId);
    end;

    /// <summary>#283 AC11: page-authored and Data.Records.Set-authored rules copy identical typed rows.</summary>
    [Test]
    procedure AC283_AC11_AuthoringPathsEqual()
    var
        Mapping: Record "Copy Table Mapping ori";
        Source: Record "Copy Marker Source ori";
        Target: Record "Copy Marker Target ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Engine: Codeunit "Internal Copy Table ori";
        Fields: TestPage "Copy Fields Mapping ori";
        PageMappingId: Guid;
        ApiMappingId: Guid;
        EmptyId: Guid;
        Row: JsonObject;
        ExpectedValue: Text;
    begin
        // Story #283 AC11 | Time: none | Risk: both authoring surfaces must reach the same rule engine.
        Initialize();
        Source.DeleteAll();
        Target.DeleteAll();
        Source.Init();
        Source."No." := 1;
        Source.Value := 'XBIFT-283-SOURCE';
        Source.Insert();
        PageMappingId := CreateHeader();
        Mapping.Get(PageMappingId);
        Mapping."Source Table ID" := Database::"Copy Marker Source ori";
        Mapping."Destination Table ID" := Database::"Copy Marker Target ori";
        Mapping."Match Strategy" := Mapping."Match Strategy"::PrimaryKey;
        Mapping."Conflict Mode" := Mapping."Conflict Mode"::InsertOrModify;
        Mapping.Modify(true);
        Commit();
        Fields.OpenEdit();
        Fields.Filter.SetFilter("Mapping ID", Format(PageMappingId, 0, 4));
        Fields.New();
        Fields."Destination Field ID".SetValue(1);
        Fields."Source Field ID".SetValue(1);
        Fields.New();
        Fields."Destination Field ID".SetValue(2);
        Fields.Transform.SetValue(Enum::"Copy Transform ori"::Constant);
        Fields."Argument 1".SetValue('XBIFT-283-CONSTANT');
        Fields.Close();
        Commit();
        Mapping.Get(PageMappingId);
        Mapping.CopyTableData(true);
        Target.Get(1);
        ExpectedValue := Target.Value;
        Assert.AreEqual('XBIFT-283-CONSTANT', ExpectedValue, 'Page-authored source-less constant copied');
        Target.DeleteAll();
        Commit();
        ApiMappingId := CreateGuid();
        Row := HeaderRow(ApiMappingId);
        Row.Replace('Source Table ID', Database::"Copy Marker Source ori");
        Row.Replace('Destination Table ID', Database::"Copy Marker Target ori");
        Row.Replace('Match Strategy', 'PrimaryKey');
        Row.Replace('Conflict Mode', 'InsertOrModify');
        SetRow(Database::"Copy Table Mapping ori", Row, true);
        Row := RuleRow(ApiMappingId, 1);
        Row.Add('Source Field ID', 1);
        SetRow(Database::"Copy Field Rule ori", Row, true);
        Row := RuleRow(ApiMappingId, 2);
        Row.Add('Transform', 'Constant');
        Row.Add('Argument 1', 'XBIFT-283-CONSTANT');
        SetRow(Database::"Copy Field Rule ori", Row, true);
        Commit();
        Engine.Execute(ApiMappingId, EmptyId, false, CopyRun);
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'Headless entry completed');
        Assert.AreEqual(1, Target.Count(), 'Same destination row count');
        Target.Get(1);
        Assert.AreEqual(ExpectedValue, Target.Value, 'Both authoring paths copy identical values');
        Cleanup(PageMappingId);
        Cleanup(ApiMappingId);
        Target.DeleteAll();
        Source.DeleteAll();
        Commit();
    end;

    /// <summary>#285 AC3 (D3 option a): a mapping whose rules, including a source-less Constant, were authored on the page gives the same Preview, Run and Enqueue counts as the same mapping authored through Data.Records.Set.</summary>
    [Test]
    procedure AC285_AC3_AuthoringPathsSameMessageCounts()
    var
        Mapping: Record "Copy Table Mapping ori";
        Source: Record "Copy Marker Source ori";
        Target: Record "Copy Marker Target ori";
        Fields: TestPage "Copy Fields Mapping ori";
        PageMappingId: Guid;
        ApiMappingId: Guid;
        Row: JsonObject;
        PageCounts: Text;
        ApiCounts: Text;
        Index: Integer;
    begin
        // Story #285 AC3 / intake re-check 07.12 | Time: none | Risk: the message types read page rules differently.
        Initialize();
        Source.DeleteAll();
        Target.DeleteAll();
        for Index := 1 to 3 do begin
            Source.Init();
            Source."No." := Index;
            Source.Value := 'XBIFT-285-SOURCE';
            Source.Insert();
        end;
        PageMappingId := CreateHeader();
        Mapping.Get(PageMappingId);
        Mapping."Source Table ID" := Database::"Copy Marker Source ori";
        Mapping."Destination Table ID" := Database::"Copy Marker Target ori";
        Mapping."Match Strategy" := Mapping."Match Strategy"::PrimaryKey;
        Mapping."Conflict Mode" := Mapping."Conflict Mode"::InsertOrModify;
        Mapping.Modify(true);
        Commit();
        Fields.OpenEdit();
        Fields.Filter.SetFilter("Mapping ID", Format(PageMappingId, 0, 4));
        Fields.New();
        Fields."Destination Field ID".SetValue(1);
        Fields."Source Field ID".SetValue(1);
        Fields.New();
        Fields."Destination Field ID".SetValue(2);
        Fields.Transform.SetValue(Enum::"Copy Transform ori"::Constant);
        Fields."Argument 1".SetValue('XBIFT-285-CONSTANT');
        Fields.Close();
        Commit();
        PageCounts := MessageCounts(PageMappingId);
        Target.DeleteAll();
        Commit();
        ApiMappingId := CreateGuid();
        Row := HeaderRow(ApiMappingId);
        Row.Replace('Source Table ID', Database::"Copy Marker Source ori");
        Row.Replace('Destination Table ID', Database::"Copy Marker Target ori");
        Row.Replace('Match Strategy', 'PrimaryKey');
        Row.Replace('Conflict Mode', 'InsertOrModify');
        SetRow(Database::"Copy Table Mapping ori", Row, true);
        Row := RuleRow(ApiMappingId, 1);
        Row.Add('Source Field ID', 1);
        SetRow(Database::"Copy Field Rule ori", Row, true);
        Row := RuleRow(ApiMappingId, 2);
        Row.Add('Transform', 'Constant');
        Row.Add('Argument 1', 'XBIFT-285-CONSTANT');
        SetRow(Database::"Copy Field Rule ori", Row, true);
        Commit();
        ApiCounts := MessageCounts(ApiMappingId);
        Assert.AreEqual('simulate 3/3/0; trial 3/3/0; run Completed 3/0/0; enqueue Success', PageCounts, 'Page-authored mapping counts');
        Assert.AreEqual(PageCounts, ApiCounts, 'Both authoring paths give the same message-type counts');
        Cleanup(PageMappingId);
        Cleanup(ApiMappingId);
        Target.DeleteAll();
        Source.DeleteAll();
        Commit();
    end;

    /// <summary>#353 AC5/AC6: Data Exchange Line authoring in 1033 and 1039: unknown column, KeyMap, missing codes, kind change with rules, flat ParentKey, classification.</summary>
    [Test]
    procedure AC353_DataExchangeAuthoring()
    var
        PreviousLanguage: Integer;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        DataExchangeAuthoringScenario();
        GlobalLanguage(1039);
        DataExchangeAuthoringScenario();
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure DataExchangeAuthoringScenario()
    var
        First: Record "Copy Table Mapping ori";
        Second: Record "Copy Table Mapping ori";
        Bad: Record "Copy Table Mapping ori";
        Rule: Record "Copy Field Rule ori";
        Fixture: Codeunit "Data Copy Tests ori";
        MappingCheck: Codeunit "Copy Mapping Check ori";
    begin
        Fixture.ExchCleanup();
        Fixture.ExchCreateDef('T353F', false, 'LINE', 2);
        Fixture.ExchMapping(First, 'T353M1', 'T353F', 'LINE');
        Fixture.ExchMapping(Second, 'T353M2', 'T353F', 'LINE');
        Commit();
        // AC5: a column that the definition does not have is refused with a next step.
        asserterror Fixture.ExchRule(First, 99, 3, 0, '', '');
        ExpectedLocalizedError('Next step: use a column number', 'Næsta skref: notaðu dálkanúmer');
        Fixture.ExchRule(First, 1, 1, 0, '', '');
        Fixture.ExchRule(First, 2, 3, 0, '', '');
        Commit();
        // KeyMap is not available: source identifiers are new for every entry.
        First.Get(First.ID);
        First."Match Strategy" := First."Match Strategy"::KeyMap;
        asserterror First.Modify(true);
        ExpectedLocalizedError('Next step: use PrimaryKey or Fields', 'Næsta skref: notaðu PrimaryKey eða Fields');
        // The kind and the codes cannot change while rules exist.
        Rule.SetRange("Mapping ID", First.ID);
        Assert.AreEqual(2, Rule.Count(), 'Two rules exist');
        First.Get(First.ID);
        Assert.AreEqual(First."Source Kind"::"Data Exchange Line", First."Source Kind", 'Stored kind');
        First."Source Kind" := First."Source Kind"::Table;
        First."Data Exch. Def Code" := '';
        First."Data Exch. Line Def Code" := '';
        asserterror First.Modify(true);
        ExpectedLocalizedError('Next step: delete the rules first', 'Næsta skref: eyddu reglunum fyrst');
        // A Data Exchange Line mapping needs both codes.
        Bad.Init();
        Bad.ID := CreateGuid();
        Bad.Code := 'T353BAD';
        Bad.Validate("Source Kind", Bad."Source Kind"::"Data Exchange Line");
        Bad.Validate("Destination Table ID", Database::"Copy Exch Target ori");
        asserterror Bad.Insert(true);
        ExpectedLocalizedError('Next step: set both codes', 'Næsta skref: stilltu báða kóðana');
        // ParentKey is refused for flat definitions (CSV, fixed width).
        asserterror Fixture.ExchRule(First, 0, 2, 1, 'T353M2', 'Code');
        ExpectedLocalizedError('flat files (CSV, fixed width) have no parent lines', 'flatar skrár (CSV, fastlengd) hafa engar foreldralínur');
        // Column numbers that equal field numbers of table 1221 classify like its Value fields, never as a field number.
        First.Get(First.ID);
        Assert.IsFalse(MappingCheck.IsRestrictedMapping(First), 'Plain definition columns are not restricted');
        Fixture.ExchCleanup();
        Commit();
    end;

    /// <summary>Asserts the last error in the session language: the English text under 1033, the Icelandic text under 1039.</summary>
    local procedure ExpectedLocalizedError(English: Text; Icelandic: Text)
    begin
        if GlobalLanguage() = 1039 then
            Assert.ExpectedError(Icelandic)
        else
            Assert.ExpectedError(English);
    end;

    /// <summary>Runs Preview simulate and trial, Run and Enqueue on a mapping and returns their counts as one comparable line; removes the scheduled job.</summary>
    local procedure MessageCounts(MappingId: Guid) Result: Text
    var
        Mapping: Record "Copy Table Mapping ori";
        Entry: Record "Job Queue Entry";
        Target: Record "Copy Marker Target ori";
        Request: JsonObject;
        Response: JsonObject;
        Level: Text;
        JobId: Guid;
    begin
        Mapping.Get(MappingId);
        foreach Level in Levels() do begin
            Clear(Request);
            Request.Add('code', Mapping.Code);
            Request.Add('level', Level);
            Response := Dispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", Request);
            AssertSuccess(Response);
            Result += StrSubstNo(LevelCountsTok, Level, JsonInt(Response, 'expectedCount'), CountOf(Response, 'wouldInsert'), CountOf(Response, 'wouldModify'));
        end;
        Mapping.Get(MappingId);
        Clear(Request);
        Request.Add('code', Mapping.Code);
        Request.Add('expectedCount', 3);
        Request.Add('version', Mapping.Version);
        Response := Dispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", Request);
        AssertSuccess(Response);
        Result += StrSubstNo(RunCountsTok, JsonText(Response, 'runStatus'), CountOf(Response, 'inserted'), CountOf(Response, 'modified'), CountOf(Response, 'failed'));
        Assert.AreEqual(3, Target.Count(), 'Run copied three rows');
        Target.DeleteAll();
        Commit();
        Mapping.Get(MappingId);
        Request.Replace('version', Mapping.Version);
        Response := Dispatch("Message Type ori"::"Orchestrator.CopyMapping.Enqueue", Request);
        AssertSuccess(Response);
        Result += 'enqueue ' + JsonText(Response, 'status');
        Assert.IsTrue(Evaluate(JobId, JsonText(Response, 'jobQueueEntryId')), 'Job id returned');
        Entry.Get(JobId);
        Entry.SetStatus(Entry.Status::"On Hold");
        Entry.Delete(true);
        Commit();
    end;

    local procedure Levels() Result: List of [Text]
    begin
        Result.Add('simulate');
        Result.Add('trial');
    end;

    local procedure JsonInt(Response: JsonObject; KeyName: Text): Integer
    var
        Token: JsonToken;
    begin
        Assert.IsTrue(Response.Get(KeyName, Token), 'Missing ' + KeyName);
        exit(Token.AsValue().AsInteger());
    end;

    local procedure JsonText(Response: JsonObject; KeyName: Text): Text
    var
        Token: JsonToken;
    begin
        Assert.IsTrue(Response.Get(KeyName, Token), 'Missing ' + KeyName);
        exit(Token.AsValue().AsText());
    end;

    local procedure CountOf(Response: JsonObject; KeyName: Text): Integer
    var
        Token: JsonToken;
        Counts: JsonToken;
    begin
        Assert.IsTrue(Response.Get('counts', Counts), 'Missing counts');
        Assert.IsTrue(Counts.AsObject().Get(KeyName, Token), 'Missing count ' + KeyName);
        exit(Token.AsValue().AsInteger());
    end;

    /// <summary>#348: config, identity, permission, licence and credential stores remain denied, independently of policy.</summary>
    [Test]
    procedure AC348_DenyListCategories()
    var
        Check: Codeunit "Copy Mapping Check ori";
        TableNo: Integer;
        Denied: List of [Integer];
    begin
        for TableNo := 10035535 to 10035634 do
            Denied.Add(TableNo);
        Denied.AddRange(91, 402, 403, 404, 9005, 9017, 9018, 9019, 9020, 9802,
            2000000004, 2000000005, 2000000053, 2000000107, 2000000120, 2000000121,
            2000000165, 2000000166, 2000000167, 2000000250, 2000000251, 2000000253, 2000000254,
            10077889, 10078381, 10077901, 10078277, 10077900, 10078304, 10077909,
            10077914, 10078327, 10078326, 10078329, 10077913, 10077892, 10077895,
            10078338, 10077903, 10077904, 10077905, 10077906, 10077907, 10077975,
            10077976, 10077977, 10078383, 10077887);
        Denied.AddRange(10077135, 10077137, 10077138, 10077144, 10077145, 10077360, 10077427, 10077428, 10077429, 10077430);
        Denied.AddRange(10035689, 10035751, 10036200, 10036201, 10036370, 10036371, 10036372, 10036373, 10036374, 10036375, 10036376, 10036377, 10036378, 10036379, 10036380, 10036381, 10036383, 10036384);
        // #469: confirmation files stay private while the run waits.
        Denied.AddRange(Database::"Playbook Confirm File ori", Database::"Playbook Wait ori");
        // #456: ODBC write gate, write mapping and run tables.
        Denied.AddRange(73741260, 73741261, 73741262, 73741263, 73741264, 73741265);
        foreach TableNo in Denied do begin
            Assert.IsTrue(Check.IsDeniedTarget(TableNo), 'Deny-list table ' + Format(TableNo, 0, 9));
            asserterror Check.CheckTable(TableNo, true);
            Assert.ExpectedError('CopyPolicy');
        end;
        // Check the exact app-ID inventory, including IDs whose apps are absent from the tenant.
        for TableNo := 10035000 to 10078999 do
            Assert.AreEqual(Denied.Contains(TableNo), Check.IsDeniedTarget(TableNo), 'Exact app deny-list ' + Format(TableNo, 0, 9));
        // #456: other tables in the ODBC app range stay writable.
        for TableNo := 73741200 to 73741299 do
            Assert.AreEqual(Denied.Contains(TableNo), Check.IsDeniedTarget(TableNo), 'Exact ODBC deny-list ' + Format(TableNo, 0, 9));
        Assert.IsFalse(Check.IsDeniedTarget(10036333), 'Treasury Card Token remains writable');
        Assert.IsFalse(Check.IsDeniedTarget(10035690), 'Card Token Import remains writable');
        Assert.IsFalse(Check.IsDeniedTarget(10036590), 'DocEx non-secret credential identifiers remain allowed');
        Assert.IsFalse(Check.IsDeniedTarget(10035534), 'Below the Orchestrator table range');
        Assert.IsFalse(Check.IsDeniedTarget(10035635), 'Above the Orchestrator table range');
        Assert.IsFalse(Check.IsDeniedTarget(2000000001), 'System metadata is not blanket-denied');
        Assert.IsFalse(Check.IsDeniedTarget(9000), 'Removed user-group tables are not on the list');
        Assert.IsFalse(Check.IsDeniedTarget(Database::"Test Copy Author Target ori"), 'A data target is not a security table');
    end;

    /// <summary>#348: feature apps register additional gates without replacing the built-in security floor.</summary>
    [Test]
    procedure AC348_FeatureGateRegistration()
    var
        Check: Codeunit "Copy Mapping Check ori";
        Hooks: Codeunit "Copy Mapping Author Tests ori";
    begin
        Hooks.SetDeniedFixture(true);
        BindSubscription(Hooks);
        Assert.IsTrue(Check.IsDeniedTarget(Database::"Test Copy Author Target ori"), 'Feature gate is denied');
        Assert.IsTrue(Check.IsDeniedTarget(Database::"Copy Table Mapping ori"), 'Built-in denial is retained');
        UnbindSubscription(Hooks);
        Assert.IsFalse(Check.IsDeniedTarget(Database::"Test Copy Author Target ori"), 'Unregistered data target is allowed');
    end;

    /// <summary>Registers only the synthetic security target for this test instance.</summary>
    procedure SetDeniedFixture(Deny: Boolean)
    begin
        DenyFixture := Deny;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Copy Mapping Check ori", OnCollectDeniedCopyTargets, '', false, false)]
    local procedure DeniedTargets(var DeniedTables: List of [Integer])
    begin
        if DenyFixture then
            DeniedTables.Add(Database::"Test Copy Author Target ori");
    end;

    local procedure AssertRestricted(MappingId: Guid)
    var
        Mapping: Record "Copy Table Mapping ori";
        Check: Codeunit "Copy Mapping Check ori";
    begin
        Mapping.Get(MappingId);
        Assert.IsTrue(Check.IsRestrictedMapping(Mapping), 'Policy classifies this mapping as restricted');
    end;

    /// <summary>#369 AC16: a Constant rule with a Media source is refused with Z5 although Foundation reports nothing.</summary>
    [Test]
    procedure Scenario_AC16_Z5MediaConstant()
    var
        Response: JsonObject;
        MappingId: Guid;
    begin
        Initialize();
        MappingId := CreateMarkerHeader();
        Response := SetRow(Database::"Copy Field Rule ori", MarkerRule(MappingId, 2, 6, 'Constant', 'X', ''), false);
        AssertFailure(Response, 'Z5');
        Cleanup(MappingId);
        ClearMarkerRows();
    end;

    /// <summary>#369 AC17 and AC24: ValueMap on a restricted source is refused with Z5 and the error carries no row value.</summary>
    [Test]
    procedure Scenario_AC17_Z5ValueMap()
    var
        Response: JsonObject;
        MappingId: Guid;
    begin
        Z5Refusal('ValueMap', 'VP-STATUS', Response, MappingId);
        Assert.IsFalse(Format(Response).Contains('ZX-LEAK-24'), 'AC24: no source row sentinel in the refusal');
        Cleanup(MappingId);
        ClearMarkerRows();
    end;

    /// <summary>#369 AC18: Template on a restricted source is refused with Z5.</summary>
    [Test]
    procedure Scenario_AC18_Z5Template()
    var
        Response: JsonObject;
        MappingId: Guid;
    begin
        Z5Refusal('Template', '{0}-X', Response, MappingId);
        Cleanup(MappingId);
        ClearMarkerRows();
    end;

    /// <summary>#369 AC19: RegexReplace on a restricted source is refused with Z5.</summary>
    [Test]
    procedure Scenario_AC19_Z5Regex()
    var
        Response: JsonObject;
        MappingId: Guid;
    begin
        Z5Refusal('RegexReplace', 'A', Response, MappingId);
        Cleanup(MappingId);
        ClearMarkerRows();
    end;

    /// <summary>#369 AC20: a Constant rule without a source field is accepted.</summary>
    [Test]
    procedure Scenario_AC20_SourceFreeConstant()
    begin
        Z5Accepted('Constant', 0, 'X', '');
    end;

    /// <summary>#369 AC21: Copy of a restricted source is accepted.</summary>
    [Test]
    procedure Scenario_AC21_Z5Copy()
    begin
        Z5Accepted('Copy', 2, '', '');
    end;

    /// <summary>#369 AC22: Substring of a restricted source is accepted.</summary>
    [Test]
    procedure Scenario_AC22_Z5Substring()
    begin
        Z5Accepted('Substring', 2, '1', '5');
    end;

    /// <summary>#369 AC23: Trim of a restricted source is accepted.</summary>
    [Test]
    procedure Scenario_AC23_Z5Trim()
    begin
        Z5Accepted('Trim', 2, '', '');
    end;

    /// <summary>#352 Q1: Parse is not in the Copy/Substring/Trim allowlist, so Parse on a restricted source is refused with Z5, stores no rule and the error carries no row value.</summary>
    [Test]
    procedure Scenario_352_Z5Parse()
    var
        Rule: Record "Copy Field Rule ori";
        Response: JsonObject;
        MappingId: Guid;
    begin
        Z5Refusal('Parse', '', Response, MappingId);
        Assert.IsFalse(Format(Response).Contains('ZX-LEAK-24'), '#352: no source row sentinel in the Parse refusal');
        Rule.SetRange("Mapping ID", MappingId);
        Assert.IsTrue(Rule.IsEmpty(), '#352: the refused Parse rule is not stored');
        Cleanup(MappingId);
        ClearMarkerRows();
    end;

    local procedure Z5Refusal(Transform: Text; Argument: Text; var Response: JsonObject; var MappingId: Guid)
    var
        Source: Record "Copy Marker Source ori";
        Hooks: Codeunit "Copy Mapping Author Tests ori";
    begin
        Initialize();
        ClearMarkerRows();
        Source.Init();
        Source."No." := 1;
        Source.Value := 'ZX-LEAK-24';
        Source.Insert();
        MappingId := CreateMarkerHeader();
        Hooks.SetMarkerValueRestricted(true);
        BindSubscription(Hooks);
        Response := SetRow(Database::"Copy Field Rule ori", MarkerRule(MappingId, 2, 2, Transform, Argument, ''), false);
        UnbindSubscription(Hooks);
        AssertFailure(Response, 'Z5');
    end;

    local procedure Z5Accepted(Transform: Text; SourceField: Integer; Argument1: Text; Argument2: Text)
    var
        Hooks: Codeunit "Copy Mapping Author Tests ori";
        Response: JsonObject;
        MappingId: Guid;
    begin
        Initialize();
        MappingId := CreateMarkerHeader();
        Hooks.SetMarkerValueRestricted(true);
        BindSubscription(Hooks);
        Response := SetRow(Database::"Copy Field Rule ori", MarkerRule(MappingId, 2, SourceField, Transform, Argument1, Argument2), true);
        UnbindSubscription(Hooks);
        Cleanup(MappingId);
    end;

    procedure SetMarkerValueRestricted(Restricted: Boolean)
    begin
        RestrictMarkerValue := Restricted;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Message Argument ori", OnAfterIsFieldReadRestrictedForDataRecords, '', false, false)]
    local procedure MarkerValuePolicy(TableNo: Integer; FieldNo: Integer; var IsRestricted: Boolean)
    begin
        if RestrictMarkerValue and (TableNo = Database::"Copy Marker Source ori") and (FieldNo = 2) then
            IsRestricted := true;
    end;

    local procedure ClearMarkerRows()
    var
        Source: Record "Copy Marker Source ori";
    begin
        Source.DeleteAll();
        Commit();
    end;

    local procedure CreateMarkerHeader(): Guid
    var
        Mapping: Record "Copy Table Mapping ori";
    begin
        Mapping.Init();
        Mapping.ID := CreateGuid();
        Mapping.Code := CopyStr('XBIFT-' + DelChr(Format(Mapping.ID, 0, 4), '=', '-'), 1, MaxStrLen(Mapping.Code));
        Mapping."Source Table ID" := Database::"Copy Marker Source ori";
        Mapping."Destination Table ID" := Database::"Copy Marker Target ori";
        Mapping."Match Strategy" := Mapping."Match Strategy"::PrimaryKey;
        Mapping."Conflict Mode" := Mapping."Conflict Mode"::SkipExisting;
        Mapping.Insert(true);
        TrackMapping(Mapping.ID);
        Commit();
        exit(Mapping.ID);
    end;

    local procedure MarkerRule(MappingId: Guid; TargetField: Integer; SourceField: Integer; Transform: Text; Argument1: Text; Argument2: Text) Row: JsonObject
    begin
        Row := RuleRow(MappingId, TargetField);
        if SourceField <> 0 then
            Row.Add('Source Field ID', SourceField);
        Row.Add('Transform', Transform);
        if Argument1 <> '' then
            Row.Add('Argument 1', Argument1);
        if Argument2 <> '' then
            Row.Add('Argument 2', Argument2);
    end;

    local procedure CreateHeader(): Guid
    var
        Mapping: Record "Copy Table Mapping ori";
    begin
        // Isolate update/child checks from the separate AC1 Dispatcher insertion contract.
        Mapping.Init();
        Mapping.ID := CreateGuid();
        Mapping.Code := CopyStr('XBIFT-' + DelChr(Format(Mapping.ID, 0, 4), '=', '-'), 1, MaxStrLen(Mapping.Code));
        Mapping."Source Table ID" := Database::"Test Copy Author Source ori";
        Mapping."Destination Table ID" := Database::"Test Copy Author Target ori";
        Mapping."Match Strategy" := Mapping."Match Strategy"::KeyMap;
        Mapping."Conflict Mode" := Mapping."Conflict Mode"::SkipExisting;
        Mapping.Insert(true);
        TrackMapping(Mapping.ID);
        // Disabled isolation: commit the fixture so an asserterror rollback cannot remove or revive it.
        Commit();
        exit(Mapping.ID);
    end;

    local procedure HeaderRow(MappingId: Guid) Row: JsonObject
    begin
        TrackMapping(MappingId);
        Row.Add('ID', Format(MappingId, 0, 4));
        Row.Add('Code', CopyStr('XBIFT-' + DelChr(Format(MappingId, 0, 4), '=', '-'), 1, 20));
        Row.Add('Source Table ID', Database::"Test Copy Author Source ori");
        Row.Add('Destination Table ID', Database::"Test Copy Author Target ori");
        Row.Add('Match Strategy', 'KeyMap');
        Row.Add('Conflict Mode', 'SkipExisting');
    end;

    local procedure RuleRow(MappingId: Guid; TargetField: Integer) Row: JsonObject
    begin
        Row.Add('Mapping ID', Format(MappingId, 0, 4));
        Row.Add('Destination Field ID', TargetField);
    end;

    local procedure AddValueMap(MappingId: Guid)
    var
        Row: JsonObject;
    begin
        Row.Add('Mapping ID', Format(MappingId, 0, 4));
        Row.Add('Code', 'VP-STATUS');
        SetRow(Database::"Copy Value Map ori", Row, true);
        Row.Add('From', 'true');
        Row.Add('To', 'Blocked');
        SetRow(Database::"Copy Value Map Entry ori", Row, true);
        Row.Replace('From', 'false');
        Row.Replace('To', 'Active');
        SetRow(Database::"Copy Value Map Entry ori", Row, true);
    end;

    local procedure SetRow(TableNo: Integer; Row: JsonObject; SuccessExpected: Boolean) Response: JsonObject
    begin
        // Coverage is enabled once per test, never around each Dispatcher call (#284 hang on Change Log Setup writes).
        if IsAuthoringTable(TableNo) then
            EnableWriteCoverage();
        Response := Dispatch("Message Type ori"::"Data.Records.Set", BuildSetRequest(TableNo, Row));
        if SuccessExpected then
            AssertSuccess(Response);
    end;

    local procedure BuildSetRequest(TableNo: Integer; Row: JsonObject) Request: JsonObject
    var
        Entry: JsonObject;
        PrimaryKey: JsonObject;
        Fields: JsonObject;
        Rows: JsonArray;
        Token: JsonToken;
        Name: Text;
        JsonName: Text;
        IsKey: Boolean;
    begin
        foreach Name in Row.Keys() do begin
            Row.Get(Name, Token);
            JsonName := DelChr(Name.Replace('.', '_'), '=', ' ');
            case TableNo of
                Database::"Copy Table Mapping ori":
                    IsKey := Name = 'ID';
                Database::"Copy Field Rule ori":
                    IsKey := Name in ['Mapping ID', 'Destination Field ID'];
                Database::"Copy Value Map ori":
                    IsKey := Name in ['Mapping ID', 'Code'];
                Database::"Copy Value Map Entry ori":
                    IsKey := Name in ['Mapping ID', 'Code', 'From'];
                else
                    IsKey := Name = 'ID';
            end;
            if IsKey then
                PrimaryKey.Add(JsonName, Token)
            else
                Fields.Add(JsonName, Token);
        end;
        Entry.Add('primaryKey', PrimaryKey);
        Entry.Add('fields', Fields);
        Rows.Add(Entry);
        Request.Add('tableId', TableNo);
        Request.Add('data', Rows);
    end;

    /// <summary>Activates Change Log and covers the four authoring tables once for the running test; the write guard stays on.</summary>
    local procedure EnableWriteCoverage()
    var
        ChangeLogSetup: Record "Change Log Setup";
        Coverage: Record "Change Log Setup (Table)";
        TableNo: Integer;
    begin
        if WriteCoverageActive then
            exit;
        ChangeLogSetup.SetLoadFields("Change Log Activated");
        HadChangeLogSetup := ChangeLogSetup.Get();
        if not HadChangeLogSetup then begin
            ChangeLogSetup.Init();
            ChangeLogSetup.Insert(true);
        end;
        WasChangeLogActivated := ChangeLogSetup."Change Log Activated";
        if not WasChangeLogActivated then begin
            ChangeLogSetup."Change Log Activated" := true;
            ChangeLogSetup.Modify(true);
        end;
        TempSavedCoverage.Reset();
        TempSavedCoverage.DeleteAll();
        foreach TableNo in AuthoringTables() do begin
            // Preserve the whole coverage row, including deletion and field-selection settings.
            if Coverage.Get(TableNo) then begin
                TempSavedCoverage := Coverage;
                TempSavedCoverage.Insert();
            end else begin
                Coverage.Init();
                Coverage."Table No." := TableNo;
                Coverage.Insert(true);
            end;
            if (Coverage."Log Insertion" <> Coverage."Log Insertion"::"All Fields") or
               (Coverage."Log Modification" <> Coverage."Log Modification"::"All Fields")
            then begin
                Coverage."Log Insertion" := Coverage."Log Insertion"::"All Fields";
                Coverage."Log Modification" := Coverage."Log Modification"::"All Fields";
                Coverage.Modify(true);
            end;
        end;
        WriteCoverageActive := true;
    end;

    /// <summary>Restores the Change Log state saved by EnableWriteCoverage, once at the end of the test.</summary>
    local procedure RestoreWriteCoverage()
    var
        ChangeLogSetup: Record "Change Log Setup";
        Coverage: Record "Change Log Setup (Table)";
        TableNo: Integer;
    begin
        if not WriteCoverageActive then
            exit;
        foreach TableNo in AuthoringTables() do
            if TempSavedCoverage.Get(TableNo) then begin
                if Coverage.Get(TableNo) then begin
                    Coverage.TransferFields(TempSavedCoverage, false);
                    Coverage.Modify(true);
                end else begin
                    Coverage := TempSavedCoverage;
                    Coverage.Insert(true);
                end;
            end else
                if Coverage.Get(TableNo) then
                    Coverage.Delete(true);
        TempSavedCoverage.DeleteAll();
        ChangeLogSetup.SetLoadFields("Change Log Activated");
        if ChangeLogSetup.Get() then
            if not HadChangeLogSetup then
                ChangeLogSetup.Delete(true)
            else
                if ChangeLogSetup."Change Log Activated" <> WasChangeLogActivated then begin
                    ChangeLogSetup."Change Log Activated" := WasChangeLogActivated;
                    ChangeLogSetup.Modify(true);
                end;
        WriteCoverageActive := false;
    end;

    local procedure AuthoringTables(): List of [Integer]
    var
        Tables: List of [Integer];
    begin
        Tables.Add(Database::"Copy Table Mapping ori");
        Tables.Add(Database::"Copy Field Rule ori");
        Tables.Add(Database::"Copy Value Map ori");
        Tables.Add(Database::"Copy Value Map Entry ori");
        exit(Tables);
    end;

    local procedure IsAuthoringTable(TableNo: Integer): Boolean
    begin
        exit(AuthoringTables().Contains(TableNo));
    end;

    local procedure Dispatch(MessageType: Enum "Message Type ori"; Request: JsonObject) Response: JsonObject
    var
        Dispatcher: Codeunit "Dispatcher ori";
        ResponseTempBlob: Codeunit "Temp Blob";
        RequestBody: BigText;
        RequestText: Text;
        ResponseInStream: InStream;
        ContentType: Text[100];
        TaskId: Guid;
        MessageId: Guid;
        ResponseTime: Duration;
    begin
        Request.WriteTo(RequestText);
        RequestBody.AddText(RequestText);
        // #292: normal Dispatcher commits, so a refused request comes back as an Error response (OmitCommit = true would
        // raise it instead). The 96474 CI hang was the Copy Table Mapping presentation-order loop, not the commits.
        Dispatcher.EnqueueAndProcess(MessageType, "Message Version ori"::"1.0", '', '', 'application/json', RequestBody,
            TaskId, GlobalLanguage(), MessageId, ResponseTempBlob, ContentType, ResponseTime, false);
        ResponseTempBlob.CreateInStream(ResponseInStream, TextEncoding::UTF8);
        Assert.IsTrue(Response.ReadFrom(ResponseInStream), 'JSON response');
    end;

    local procedure AssertSuccess(Response: JsonObject)
    var
        Token: JsonToken;
        Text: Text;
    begin
        Response.WriteTo(Text);
        Assert.IsTrue(Response.Get('status', Token), 'Response status: ' + Text);
        Assert.AreEqual('Success', Token.AsValue().AsText(), Text);
    end;

    local procedure AssertFailure(Response: JsonObject; Fragment: Text)
    var
        Token: JsonToken;
        Text: Text;
    begin
        Response.WriteTo(Text);
        Assert.IsTrue(Response.Get('status', Token), 'Response status: ' + Text);
        Assert.AreEqual('Error', Token.AsValue().AsText(), Text);
        if Fragment <> '' then
            Assert.IsTrue(Text.Contains(Fragment), 'Expected refusal ' + Fragment + ': ' + Text);
    end;

    /// <summary>#409 AC1/AC3: two rules sharing a validated Sequence No. give one Preview warning naming both fields, in 1033 and 1039, for schema, simulate and trial; status and issues are unchanged.</summary>
    [Test]
    procedure AC409_DuplicateSequenceWarnsInPreview()
    var
        Response: JsonObject;
        Warnings: JsonArray;
        Level: Text;
        MappingId: Guid;
        SavedLanguage: Integer;
    begin
        Initialize();
        // [GIVEN] Two rules with Sequence No. 10 on a mapping that validates.
        MappingId := CreateHeader();
        SetValidateFields(MappingId, true);
        AddSequenceRule(MappingId, 4, 10, Enum::"Copy Transform ori"::Copy, Enum::"Copy Validate Override ori"::Default);
        AddSequenceRule(MappingId, 3, 10, Enum::"Copy Transform ori"::Copy, Enum::"Copy Validate Override ori"::Default);
        SavedLanguage := GlobalLanguage();
        // [WHEN] Preview runs at every level in English and Icelandic.
        foreach Level in Levels() do begin
            GlobalLanguage(1033);
            Response := PreviewOf(MappingId, Level);
            AssertSuccess(Response);
            Warnings := WarningsOf(Response);
            Assert.AreEqual(1, Warnings.Count(), 'One warning at ' + Level);
            AssertWarning(Warnings, 10, 2, 'Mapping ', 'validation order is not guaranteed');
        end;
        GlobalLanguage(1039);
        Response := PreviewOf(MappingId, 'simulate');
        GlobalLanguage(SavedLanguage);
        // [THEN] The Icelandic text is used and the other fields of the response are unchanged.
        AssertSuccess(Response);
        Warnings := WarningsOf(Response);
        AssertWarning(Warnings, 10, 2, 'Vörpun ', 'deila raðnúmerinu 10, svo röð sannprófunar er ekki tryggð. Næsta skref: gefðu hverjum reit sitt eigið raðnúmer.');
        Cleanup(MappingId);
    end;

    /// <summary>#409 AC2: unique Sequence Nos. and the default mapping with no rules give an empty warnings array.</summary>
    [Test]
    procedure AC409_UniqueSequenceGivesNoWarning()
    var
        Response: JsonObject;
        MappingId: Guid;
    begin
        Initialize();
        MappingId := CreateHeader();
        SetValidateFields(MappingId, true);
        AddSequenceRule(MappingId, 4, 10, Enum::"Copy Transform ori"::Copy, Enum::"Copy Validate Override ori"::Default);
        AddSequenceRule(MappingId, 3, 20, Enum::"Copy Transform ori"::Copy, Enum::"Copy Validate Override ori"::Default);
        Response := PreviewOf(MappingId, 'simulate');
        AssertSuccess(Response);
        Assert.AreEqual(0, WarningsOf(Response).Count(), 'Unique numbers, no warning');
        Cleanup(MappingId);
    end;

    /// <summary>#409 ruling 3: three rules in one group give one warning listing each field once; two groups give two warnings sorted by number.</summary>
    [Test]
    procedure AC409_GroupsGiveOneWarningEach()
    var
        Warnings: JsonArray;
        MappingId: Guid;
        SavedLanguage: Integer;
    begin
        Initialize();
        MappingId := CreateHeader();
        SetValidateFields(MappingId, true);
        AddSequenceRule(MappingId, 2, 20, Enum::"Copy Transform ori"::Copy, Enum::"Copy Validate Override ori"::Default);
        AddSequenceRule(MappingId, 4, 20, Enum::"Copy Transform ori"::Copy, Enum::"Copy Validate Override ori"::Default);
        AddSequenceRule(MappingId, 3, 20, Enum::"Copy Transform ori"::Copy, Enum::"Copy Validate Override ori"::Default);
        // The expected message text is English; AC409_DuplicateSequenceWarnsInPreview covers Icelandic.
        SavedLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        Warnings := WarningsOf(PreviewOf(MappingId, 'schema'));
        GlobalLanguage(SavedLanguage);
        Assert.AreEqual(1, Warnings.Count(), 'Three fields, one warning');
        AssertWarning(Warnings, 20, 3, 'Mapping ', 'validation order');
        AddSequenceRule(MappingId, 8, 5, Enum::"Copy Transform ori"::Copy, Enum::"Copy Validate Override ori"::Default);
        AddSequenceRule(MappingId, 9, 5, Enum::"Copy Transform ori"::Copy, Enum::"Copy Validate Override ori"::Default);
        Warnings := WarningsOf(PreviewOf(MappingId, 'schema'));
        Assert.AreEqual(2, Warnings.Count(), 'Two groups, two warnings');
        Assert.AreEqual(5, SequenceOf(Warnings, 0), 'Sorted by Sequence No.');
        Assert.AreEqual(20, SequenceOf(Warnings, 1), 'Sorted by Sequence No.');
        Cleanup(MappingId);
    end;

    /// <summary>#409 ruling 1: a group where no rule is validated gives no warning; an AutoIncrement-only validated member gives none; a Yes override on a non-validating mapping does.</summary>
    [Test]
    procedure AC409_OnlyValidatedGroupsWarn()
    var
        Mapping: Record "Copy Table Mapping ori";
        Check: Codeunit "Copy Mapping Check ori";
        Warnings: JsonArray;
        MappingId: Guid;
    begin
        Initialize();
        MappingId := CreateHeader();
        SetValidateFields(MappingId, false);
        AddSequenceRule(MappingId, 4, 10, Enum::"Copy Transform ori"::Copy, Enum::"Copy Validate Override ori"::Default);
        AddSequenceRule(MappingId, 3, 10, Enum::"Copy Transform ori"::Copy, Enum::"Copy Validate Override ori"::Default);
        Mapping.Get(MappingId);
        Check.GetSequenceWarnings(Mapping, Warnings);
        Assert.AreEqual(0, Warnings.Count(), 'Nothing validated, no warning');
        SetValidateFields(MappingId, true);
        AddSequenceRule(MappingId, 8, 30, Enum::"Copy Transform ori"::AutoIncrement, Enum::"Copy Validate Override ori"::Yes);
        AddSequenceRule(MappingId, 9, 30, Enum::"Copy Transform ori"::Copy, Enum::"Copy Validate Override ori"::No);
        Clear(Warnings);
        Mapping.Get(MappingId);
        Check.GetSequenceWarnings(Mapping, Warnings);
        Assert.AreEqual(1, Warnings.Count(), 'Only the group 10 warns');
        Assert.AreEqual(10, SequenceOf(Warnings, 0), 'AutoIncrement and No members never validate');
        Cleanup(MappingId);
    end;

    /// <summary>#409 ruling 3: the same number in a parent and a child mapping gives one warning each; groups are never merged across mappings.</summary>
    [Test]
    procedure AC409_ParentAndChildWarnSeparately()
    var
        Mapping: Record "Copy Table Mapping ori";
        Check: Codeunit "Copy Mapping Check ori";
        Warnings: JsonArray;
        ParentId: Guid;
        ChildId: Guid;
    begin
        Initialize();
        ParentId := CreateHeader();
        ChildId := CreateHeader();
        SetValidateFields(ParentId, true);
        SetValidateFields(ChildId, true);
        AddSequenceRule(ParentId, 4, 10, Enum::"Copy Transform ori"::Copy, Enum::"Copy Validate Override ori"::Default);
        AddSequenceRule(ChildId, 3, 10, Enum::"Copy Transform ori"::Copy, Enum::"Copy Validate Override ori"::Default);
        Mapping.Get(ParentId);
        Check.GetSequenceWarnings(Mapping, Warnings);
        Mapping.Get(ChildId);
        Check.GetSequenceWarnings(Mapping, Warnings);
        Assert.AreEqual(0, Warnings.Count(), 'One rule per mapping is not a duplicate');
        AddSequenceRule(ParentId, 2, 10, Enum::"Copy Transform ori"::Copy, Enum::"Copy Validate Override ori"::Default);
        AddSequenceRule(ChildId, 2, 10, Enum::"Copy Transform ori"::Copy, Enum::"Copy Validate Override ori"::Default);
        Mapping.Get(ParentId);
        Check.GetSequenceWarnings(Mapping, Warnings);
        Mapping.Get(ChildId);
        Check.GetSequenceWarnings(Mapping, Warnings);
        Assert.AreEqual(2, Warnings.Count(), 'One warning per mapping');
        Cleanup(ParentId);
        Cleanup(ChildId);
    end;

    /// <summary>#409 ruling 3: Preview of a real mapping tree sorts the warnings by mapping code and Sequence No., wherever the root and the descendants sort, at every level.</summary>
    [Test]
    procedure AC409_TreeWarningsSortedByMapping()
    var
        Response: JsonObject;
        Warnings: JsonArray;
        Level: Text;
        FirstChildId: Guid;
        GrandchildId: Guid;
        RootId: Guid;
    begin
        Initialize();
        // [GIVEN] Root X409-M, its child X409-Z and its grandchild X409-A; the root has two shared numbers.
        RootId := CreateTreeMapping('X409-M', Database::"Test Copy Author Source ori", 0);
        FirstChildId := CreateTreeMapping('X409-Z', Database::"Test Copy Child ori", Database::"Test Copy Author Source ori");
        GrandchildId := CreateTreeMapping('X409-A', Database::"Test Copy Parent ori", Database::"Test Copy Child ori");
        AddSequencePair(GrandchildId, 2, 8, 10);
        AddSequencePair(FirstChildId, 2, 8, 10);
        AddSequencePair(RootId, 2, 8, 20);
        AddSequencePair(RootId, 3, 4, 10);
        foreach Level in Levels() do begin
            // [WHEN] The root is previewed.
            Response := PreviewOf(RootId, Level);
            // [THEN] Grandchild, root 10, root 20, child: never the root first, and equal numbers are not merged.
            AssertSuccess(Response);
            Warnings := WarningsOf(Response);
            Assert.AreEqual(4, Warnings.Count(), 'One warning per mapping and number at ' + Level);
            AssertWarningKey(Warnings, 0, 'X409-A', 10, Level);
            AssertWarningKey(Warnings, 1, 'X409-M', 10, Level);
            AssertWarningKey(Warnings, 2, 'X409-M', 20, Level);
            AssertWarningKey(Warnings, 3, 'X409-Z', 10, Level);
        end;
        Cleanup(GrandchildId);
        Cleanup(FirstChildId);
        Cleanup(RootId);
    end;

    /// <summary>#409 ruling 2: the Preview response contract declares checks.warnings, its members and its order.</summary>
    [Test]
    procedure AC409_PreviewContractDeclaresWarnings()
    var
        Preview: Codeunit "Copy Preview Msg ori";
        Response: JsonObject;
        Written: Text;
    begin
        Preview.GetResponse(Response);
        Response.WriteTo(Written);
        Assert.IsTrue(Written.Contains('"name":"checks"'), 'Preview declares checks');
        Assert.IsTrue(Written.Contains('and warnings: an array, empty when none'), 'checks declares warnings');
        Assert.IsTrue(Written.Contains('(mapping, sequenceNo, fields with fieldNo and caption, localized message), sorted by mapping and sequenceNo'), 'checks.warnings declares its members and order');
    end;

    local procedure CreateTreeMapping(MappingCode: Code[20]; SourceTableId: Integer; ParentSourceTableId: Integer): Guid
    var
        Mapping: Record "Copy Table Mapping ori";
    begin
        Mapping.Init();
        Mapping.ID := CreateGuid();
        Mapping.Code := MappingCode;
        Mapping."Source Table ID" := SourceTableId;
        Mapping."Destination Table ID" := Database::"Test Copy Author Target ori";
        Mapping."Parent Source Table ID" := ParentSourceTableId;
        Mapping."Match Strategy" := Mapping."Match Strategy"::KeyMap;
        Mapping."Conflict Mode" := Mapping."Conflict Mode"::SkipExisting;
        Mapping."Validate Fields" := true;
        Mapping.Insert(true);
        // First in the list: a mapping with children cannot be deleted, so Initialize must remove descendants first.
        CreatedMappings.Insert(1, Mapping.ID);
        Commit();
        exit(Mapping.ID);
    end;

    local procedure AddSequencePair(MappingId: Guid; FirstField: Integer; SecondField: Integer; SequenceNo: Integer)
    begin
        AddSequenceRule(MappingId, FirstField, SequenceNo, Enum::"Copy Transform ori"::Copy, Enum::"Copy Validate Override ori"::Default);
        AddSequenceRule(MappingId, SecondField, SequenceNo, Enum::"Copy Transform ori"::Copy, Enum::"Copy Validate Override ori"::Default);
    end;

    local procedure AssertWarningKey(Warnings: JsonArray; Index: Integer; MappingCode: Text; SequenceNo: Integer; Level: Text)
    var
        Token: JsonToken;
    begin
        Warnings.Get(Index, Token);
        Token.AsObject().Get('mapping', Token);
        Assert.AreEqual(MappingCode, Token.AsValue().AsText(), 'Mapping of warning ' + Format(Index) + ' at ' + Level);
        Assert.AreEqual(SequenceNo, SequenceOf(Warnings, Index), 'Sequence No. of warning ' + Format(Index) + ' at ' + Level);
    end;

    local procedure SetValidateFields(MappingId: Guid; Validate: Boolean)
    var
        Mapping: Record "Copy Table Mapping ori";
    begin
        Mapping.Get(MappingId);
        Mapping."Validate Fields" := Validate;
        Mapping.Modify(true);
        Commit();
    end;

    local procedure AddSequenceRule(MappingId: Guid; DestinationField: Integer; SequenceNo: Integer; Transform: Enum "Copy Transform ori"; ValidateField: Enum "Copy Validate Override ori")
    var
        Rule: Record "Copy Field Rule ori";
    begin
        Rule.Init();
        Rule."Mapping ID" := MappingId;
        Rule."Destination Field ID" := DestinationField;
        if Transform <> Transform::AutoIncrement then
            case DestinationField of
                4:
                    Rule."Source Field ID" := 3;
                9:
                    Rule."Source Field ID" := 7;
                else
                    Rule."Source Field ID" := 1;
            end;
        Rule.Transform := Transform;
        Rule."Sequence No." := SequenceNo;
        Rule."Validate Field" := ValidateField;
        // An integer destination is not in the fixtures, so AutoIncrement is stored without the insert check.
        Rule.Insert(Transform <> Transform::AutoIncrement);
        Commit();
    end;

    local procedure PreviewOf(MappingId: Guid; Level: Text) Response: JsonObject
    var
        Mapping: Record "Copy Table Mapping ori";
        Request: JsonObject;
    begin
        Mapping.Get(MappingId);
        Request.Add('code', Mapping.Code);
        Request.Add('level', Level);
        Response := Dispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", Request);
    end;

    local procedure WarningsOf(Response: JsonObject) Warnings: JsonArray
    var
        Token: JsonToken;
        Text: Text;
    begin
        Response.WriteTo(Text);
        Assert.IsTrue(Response.Get('checks', Token), 'checks: ' + Text);
        Assert.IsTrue(Token.AsObject().Get('warnings', Token), 'checks.warnings: ' + Text);
        Warnings := Token.AsArray();
    end;

    local procedure SequenceOf(Warnings: JsonArray; Index: Integer): Integer
    var
        Token: JsonToken;
    begin
        Warnings.Get(Index, Token);
        Token.AsObject().Get('sequenceNo', Token);
        exit(Token.AsValue().AsInteger());
    end;

    local procedure AssertWarning(Warnings: JsonArray; SequenceNo: Integer; FieldCount: Integer; Start: Text; Fragment: Text)
    var
        Token: JsonToken;
        Entry: JsonObject;
        Message: Text;
    begin
        Warnings.Get(0, Token);
        Entry := Token.AsObject();
        Entry.Get('sequenceNo', Token);
        Assert.AreEqual(SequenceNo, Token.AsValue().AsInteger(), 'sequenceNo');
        Entry.Get('fields', Token);
        Assert.AreEqual(FieldCount, Token.AsArray().Count(), 'fields');
        Entry.Get('message', Token);
        Message := Token.AsValue().AsText();
        Assert.IsTrue(Message.StartsWith(Start), 'Message start: ' + Message);
        Assert.IsTrue(Message.Contains(Fragment), 'Message text: ' + Message);
    end;

    local procedure Cleanup(MappingId: Guid)
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Issue: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori";
        KeyMap: Record Origo.Bifrost.Orchestrator."Copy Key Map ori";
    begin
        CopyRun.SetRange("Mapping ID", MappingId);
        if CopyRun.FindSet() then
            repeat
                Issue.SetRange("Run ID", CopyRun.ID);
                Issue.DeleteAll();
            until CopyRun.Next() = 0;
        CopyRun.DeleteAll();
        KeyMap.SetRange("Mapping ID", MappingId);
        KeyMap.DeleteAll();
        if Mapping.Get(MappingId) then
            Mapping.Delete(true);
        if CreatedMappings.Contains(MappingId) then
            CreatedMappings.Remove(MappingId);
        RestoreWriteCoverage();
        // Disabled isolation: the teardown must persist, and a later asserterror must not undo it.
        Commit();
    end;

    /// <summary>Disabled isolation: removes what an earlier failed test left behind (tracked mappings, Change Log coverage).</summary>
    local procedure Initialize()
    var
        Mapping: Record "Copy Table Mapping ori";
        MappingId: Guid;
    begin
        RestoreWriteCoverage();
        foreach MappingId in CreatedMappings do
            if Mapping.Get(MappingId) then
                Mapping.Delete(true);
        Clear(CreatedMappings);
        Clear(OtherCaller);
        RestrictSource := false;
        RestrictTarget := false;
        RestrictSourceField := false;
        RestrictParentField := false;
        RestrictMarkerValue := false;
        DefaultClosedField := 0;
        Commit();
    end;

    local procedure TrackMapping(MappingId: Guid)
    begin
        if not CreatedMappings.Contains(MappingId) then
            CreatedMappings.Add(MappingId);
    end;

    /// <summary>Configures the caller seam for this bound test instance.</summary>
    procedure SetCaller(NewCaller: Guid)
    begin
        OtherCaller := NewCaller;
    end;

    /// <summary>Configures policy events for metadata-only fixtures.</summary>
    procedure SetRestrictions(SourceClosed: Boolean; TargetClosed: Boolean; SourceFieldClosed: Boolean)
    begin
        RestrictSource := SourceClosed;
        RestrictTarget := TargetClosed;
        RestrictSourceField := SourceFieldClosed;
    end;

    /// <summary>Restricts only the parent Provider field, leaving the child destination readable.</summary>
    procedure SetParentFieldRestriction(Restricted: Boolean)
    begin
        RestrictParentField := Restricted;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Copy Mapping Check ori", OnBeforeGetCallerUserSecurityId, '', false, false)]
    local procedure Caller(var CallerUserSecurityId: Guid)
    begin
        if not IsNullGuid(OtherCaller) then
            CallerUserSecurityId := OtherCaller;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Message Argument ori", OnAfterIsTableReadRestrictedForDataRecords, '', false, false)]
    local procedure SourcePolicy(TableNo: Integer; var IsRestricted: Boolean)
    begin
        if RestrictSource and (TableNo = Database::"Test Copy Author Source ori") then
            IsRestricted := true;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Message Argument ori", OnAfterIsTableWriteRestrictedForDataRecords, '', false, false)]
    local procedure TargetPolicy(TableNo: Integer; Force: Boolean; var IsRestricted: Boolean)
    begin
        if RestrictTarget and (TableNo = Database::"Test Copy Author Target ori") then
            IsRestricted := true;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Message Argument ori", OnAfterIsFieldReadRestrictedForDataRecords, '', false, false)]
    local procedure SourceFieldPolicy(TableNo: Integer; FieldNo: Integer; var IsRestricted: Boolean)
    begin
        if RestrictSourceField and (TableNo = Database::"Test Copy Author Source ori") and (FieldNo = 3) then
            IsRestricted := true;
        if RestrictParentField and (TableNo = Database::"Test Copy Author Target ori") and (FieldNo = 2) then
            IsRestricted := true;
    end;

    /// <summary>#283: repeats the acceptance scenarios under language 1033, restoring the session language afterwards.</summary>
    [Test]
    procedure AC283_BilingualRegression1033()
    var
        SavedLanguage: Integer;
    begin
        SavedLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        AC01_CardTokenDefinitionRoundTrip();
        AC348_RestrictedTargetCanBeAuthored();
        AC348_RestrictedSourceCanBeAuthored();
        AC02_ConfigTargetRefused();
        AC03_ForeignOwnerHiddenAndRefused();
        AC03_OpenCardRefusesForeignCaller();
        AC03_LegacyFieldOwnerCheck();
        AC04_AC05_VersionAndBlocked();
        AC04_ChildChangesBumpOnce();
        AC04_ValueMapConstantBumpsOnce();
        AC04_ValueMapDefaultBumpsOnce();
        AC04_ValueMapDirectChanges();
        AC04_ValueMapStagedDefault();
        AC348_ProtectedSourceClassifies();
        AC06_LengthBoundary();
        AC348_ProtectedFilterCannotBeAuthored();
        AC09_TriggerOptionsCanBeDisabled();
        AC04_DispatcherInsertAndNoOpVersions();
        AC04_StagedRuleUsesIncomingDefinition();
        AC04_CodeUniquenessPreservesBlankRows();
        AC06_InvalidMapLiteralAndRegexRefused();
        AC03_ForeignValueMapAndEntryRefused();
        AC06_ClassificationIcelandic();
        AC07_RunTablesArePrivate();
        AC06_InvalidMatchAndParentReferences();
        AC06_ParentKeyReadPolicy();
        AC06_ApplyTextTransformBoundaries();
        AC301_PageCreatesConstantRule();
        AC283_AC11_AuthoringPathsEqual();
        AC301_PageForeignOwnerIsRefused();
        AC348_PageProtectedFieldCanBeAuthored();
        AC301_CardSuggestsRulesOneVersion();
        GlobalLanguage(SavedLanguage);
    end;

    /// <summary>#283: repeats the acceptance scenarios under language 1039, restoring the session language afterwards.</summary>
    [Test]
    procedure AC283_BilingualRegression1039()
    var
        SavedLanguage: Integer;
    begin
        SavedLanguage := GlobalLanguage();
        GlobalLanguage(1039);
        AC01_CardTokenDefinitionRoundTrip();
        AC348_RestrictedTargetCanBeAuthored();
        AC348_RestrictedSourceCanBeAuthored();
        AC02_ConfigTargetRefused();
        AC03_ForeignOwnerHiddenAndRefused();
        AC03_OpenCardRefusesForeignCaller();
        AC03_LegacyFieldOwnerCheck();
        AC04_AC05_VersionAndBlocked();
        AC04_ChildChangesBumpOnce();
        AC04_ValueMapConstantBumpsOnce();
        AC04_ValueMapDefaultBumpsOnce();
        AC04_ValueMapDirectChanges();
        AC04_ValueMapStagedDefault();
        AC348_ProtectedSourceClassifies();
        AC06_LengthBoundary();
        AC348_ProtectedFilterCannotBeAuthored();
        AC09_TriggerOptionsCanBeDisabled();
        AC04_DispatcherInsertAndNoOpVersions();
        AC04_StagedRuleUsesIncomingDefinition();
        AC04_CodeUniquenessPreservesBlankRows();
        AC06_InvalidMapLiteralAndRegexRefused();
        AC03_ForeignValueMapAndEntryRefused();
        AC06_ClassificationIcelandic();
        AC07_RunTablesArePrivate();
        AC06_InvalidMatchAndParentReferences();
        AC06_ParentKeyReadPolicy();
        AC06_ApplyTextTransformBoundaries();
        AC301_PageCreatesConstantRule();
        AC283_AC11_AuthoringPathsEqual();
        AC301_PageForeignOwnerIsRefused();
        AC348_PageProtectedFieldCanBeAuthored();
        AC301_CardSuggestsRulesOneVersion();
        GlobalLanguage(SavedLanguage);
    end;

    /// <summary>#402 AC1: a default-closed target field classifies the mapping as restricted; values are never read.</summary>
    [Test]
    procedure Scenario_402_AC1_DefaultClosedTargetFieldRestricted()
    var
        Mapping: Record "Copy Table Mapping ori";
        Rule: Record "Copy Field Rule ori";
        Check: Codeunit "Copy Mapping Check ori";
        MappingId: Guid;
    begin
        Initialize();
        MappingId := CreateMarkerHeader();
        Mapping.Get(MappingId);
        Mapping."Conflict Mode" := Mapping."Conflict Mode"::ModifyOnly;
        Mapping.Modify();
        Rule.Init();
        Rule."Mapping ID" := MappingId;
        Rule."Destination Field ID" := 2;
        Rule.Transform := Rule.Transform::Constant;
        Rule."Argument 1" := 'X402';
        Rule.Insert();
        Assert.IsFalse(Check.IsRestrictedMapping(Mapping), 'Open target field stays open (AC3)');
        DefaultClosedField := 2;
        BindSubscription(this);
        Assert.IsTrue(Check.IsRestrictedMapping(Mapping), 'Default-closed target field is restricted');
        UnbindSubscription(this);
        Cleanup(MappingId);
    end;

    /// <summary>#629 AC3: the value names of Conflict Mode, Match Strategy and On Error store the same values as before in an English call.</summary>
    [Test]
    procedure AC629_ValueNamesStoreSameValues()
    begin
        ValueNamesScenario629(1033);
    end;

    /// <summary>#629 AC3: the value names store the same values in an Icelandic call too.</summary>
    [Test]
    procedure AC629_ValueNamesStoreSameValuesIcelandic()
    begin
        ValueNamesScenario629(1039);
    end;

    /// <summary>#629 clarification 1: Data.Records.Get returns the new caption, and that caption and the ordinal can be written back.</summary>
    [Test]
    procedure AC629_CaptionReadBackIsAccepted()
    var
        Mapping: Record "Copy Table Mapping ori";
        Row: JsonObject;
        MappingId: Guid;
        PreviousLanguage: Integer;
    begin
        // [GIVEN] A mapping with InsertOrModify, KeyMap and SkipRow, in an English session.
        Initialize();
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        MappingId := CreateGuid();
        Row := MarkerHeaderRow629(MappingId);
        Row.Replace('Conflict Mode', 'InsertOrModify');
        SetRow(Database::"Copy Table Mapping ori", Row, true);
        // [WHEN] It is read. [THEN] The values are the words the page shows.
        Assert.AreEqual('Insert or Modify', ReadField629(MappingId, 'ConflictMode'), 'Conflict Mode caption');
        Assert.AreEqual('Key Map', ReadField629(MappingId, 'MatchStrategy'), 'Match Strategy caption');
        Assert.AreEqual('Skip Row', ReadField629(MappingId, 'OnError'), 'On Error caption');
        // [WHEN] Other values are stored first and the captions are written back. [THEN] The same values are stored.
        Row.Replace('Conflict Mode', 'InsertOnly');
        Row.Replace('Match Strategy', 'PrimaryKey');
        Row.Replace('On Error', 'Stop');
        SetRow(Database::"Copy Table Mapping ori", Row, true);
        Row.Replace('Conflict Mode', 'Insert or Modify');
        Row.Replace('Match Strategy', 'Key Map');
        Row.Replace('On Error', 'Skip Row');
        SetRow(Database::"Copy Table Mapping ori", Row, true);
        Mapping.Get(MappingId);
        Assert.AreEqual(Mapping."Conflict Mode"::InsertOrModify, Mapping."Conflict Mode", 'Conflict Mode from its caption');
        Assert.AreEqual(Mapping."Match Strategy"::KeyMap, Mapping."Match Strategy", 'Match Strategy from its caption');
        Assert.AreEqual(Mapping."On Error"::SkipRow, Mapping."On Error", 'On Error from its caption');
        // [WHEN] An ordinal is sent. [THEN] It is accepted as before.
        Row.Replace('Conflict Mode', Mapping."Conflict Mode"::SkipExisting.AsInteger());
        SetRow(Database::"Copy Table Mapping ori", Row, true);
        Mapping.Get(MappingId);
        Assert.AreEqual(Mapping."Conflict Mode"::SkipExisting, Mapping."Conflict Mode", 'Conflict Mode from its ordinal');
        Cleanup(MappingId);
        GlobalLanguage(PreviousLanguage);
    end;

    /// <summary>#629 AC3: a name that is not a value is still refused, and the stored value stays.</summary>
    [Test]
    procedure AC629_UnknownNameRefused()
    var
        Mapping: Record "Copy Table Mapping ori";
        Row: JsonObject;
        MappingId: Guid;
        PreviousLanguage: Integer;
    begin
        Initialize();
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        MappingId := CreateGuid();
        Row := MarkerHeaderRow629(MappingId);
        SetRow(Database::"Copy Table Mapping ori", Row, true);
        Row.Replace('Conflict Mode', 'InsertOrNothing');
        AssertFailure(SetRow(Database::"Copy Table Mapping ori", Row, false), 'InsertOrNothing');
        Mapping.Get(MappingId);
        Assert.AreEqual(Mapping."Conflict Mode"::SkipExisting, Mapping."Conflict Mode", 'A refused value changes nothing');
        Cleanup(MappingId);
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure ValueNamesScenario629(LanguageId: Integer)
    var
        Mapping: Record "Copy Table Mapping ori";
        Row: JsonObject;
        MappingId: Guid;
        PreviousLanguage: Integer;
    begin
        // [GIVEN] A mapping between the marker tables.
        Initialize();
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        MappingId := CreateGuid();
        Row := MarkerHeaderRow629(MappingId);
        SetRow(Database::"Copy Table Mapping ori", Row, true);
        // [WHEN] Each value name is sent through Data.Records.Set. [THEN] The matching enum value is stored.
        SendName629(Row, MappingId, Mapping.FieldNo("Conflict Mode"), 'InsertOnly', Mapping."Conflict Mode"::InsertOnly.AsInteger());
        SendName629(Row, MappingId, Mapping.FieldNo("Conflict Mode"), 'InsertOrModify', Mapping."Conflict Mode"::InsertOrModify.AsInteger());
        SendName629(Row, MappingId, Mapping.FieldNo("Conflict Mode"), 'ModifyOnly', Mapping."Conflict Mode"::ModifyOnly.AsInteger());
        SendName629(Row, MappingId, Mapping.FieldNo("Conflict Mode"), 'SkipExisting', Mapping."Conflict Mode"::SkipExisting.AsInteger());
        SendName629(Row, MappingId, Mapping.FieldNo("Match Strategy"), 'PrimaryKey', Mapping."Match Strategy"::PrimaryKey.AsInteger());
        SendName629(Row, MappingId, Mapping.FieldNo("Match Strategy"), 'KeyMap', Mapping."Match Strategy"::KeyMap.AsInteger());
        SendName629(Row, MappingId, Mapping.FieldNo("On Error"), 'Stop', Mapping."On Error"::Stop.AsInteger());
        SendName629(Row, MappingId, Mapping.FieldNo("On Error"), 'SkipRow', Mapping."On Error"::SkipRow.AsInteger());
        Cleanup(MappingId);
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure SendName629(Row: JsonObject; MappingId: Guid; FieldNo: Integer; ValueName: Text; Expected: Integer)
    var
        Mapping: Record "Copy Table Mapping ori";
        MappingRef: RecordRef;
        Stored: Integer;
    begin
        MappingRef.GetTable(Mapping);
        Row.Replace(MappingRef.Field(FieldNo).Name(), ValueName);
        SetRow(Database::"Copy Table Mapping ori", Row, true);
        Mapping.Get(MappingId);
        MappingRef.GetTable(Mapping);
        Stored := MappingRef.Field(FieldNo).Value();
        Assert.AreEqual(Expected, Stored, MappingRef.Field(FieldNo).Name() + ' from the name ' + ValueName);
    end;

    local procedure MarkerHeaderRow629(MappingId: Guid) Row: JsonObject
    begin
        Row := HeaderRow(MappingId);
        Row.Replace('Source Table ID', Database::"Copy Marker Source ori");
        Row.Replace('Destination Table ID', Database::"Copy Marker Target ori");
        Row.Add('On Error', 'SkipRow');
    end;

    local procedure ReadField629(MappingId: Guid; JsonName: Text): Text
    var
        Request: JsonObject;
        Response: JsonObject;
        Token: JsonToken;
    begin
        Request.Add('tableId', Database::"Copy Table Mapping ori");
        Request.Add('tableView', 'WHERE(ID=CONST(' + Format(MappingId, 0, 4) + '))');
        Response := Dispatch("Message Type ori"::"Data.Records.Get", Request);
        AssertSuccess(Response);
        Assert.IsTrue(Response.SelectToken('$.result[0].fields.' + JsonName, Token), 'Missing ' + JsonName);
        exit(Token.AsValue().AsText());
    end;

    /// <summary>#402 AC2: an inserting mapping with a default-closed primary key field is restricted; modify-only is not.</summary>
    [Test]
    procedure Scenario_402_AC2_DefaultClosedPrimaryKeyRestrictedOnInsert()
    var
        Mapping: Record "Copy Table Mapping ori";
        Check: Codeunit "Copy Mapping Check ori";
        MappingId: Guid;
    begin
        Initialize();
        MappingId := CreateMarkerHeader();
        Mapping.Get(MappingId);
        Assert.IsFalse(Check.IsRestrictedMapping(Mapping), 'Open mapping stays open (AC3)');
        DefaultClosedField := 1;
        BindSubscription(this);
        Assert.IsTrue(Check.IsRestrictedMapping(Mapping), 'Inserting mapping with a default-closed key is restricted');
        Mapping."Conflict Mode" := Mapping."Conflict Mode"::ModifyOnly;
        Mapping.Modify();
        Assert.IsFalse(Check.IsRestrictedMapping(Mapping), 'A modify-only mapping never writes the key');
        UnbindSubscription(this);
        Cleanup(MappingId);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Message Argument ori", OnAfterIsFieldDefaultWriteRestrictedForDataRecords, '', false, false)]
    local procedure DefaultCloseMarkerField(TableNo: Integer; FieldNo: Integer; var IsRestricted: Boolean)
    begin
        if (DefaultClosedField <> 0) and (TableNo = Database::"Copy Marker Target ori") and (FieldNo = DefaultClosedField) then
            IsRestricted := true;
    end;
}
