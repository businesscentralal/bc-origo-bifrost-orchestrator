namespace Origo.Bifrost.Orchestrator;
using System.Automation;
using System.IO;
using System.Reflection;
using System.Utilities;
/// <summary>
/// Stores the source-to-destination table mapping used by Copy Table Data (port of Tools for Power Users
/// "Copy Table Mapping"). Each record defines one table pair, an optional source filter, a data template and its
/// place in the parent/child hierarchy.
/// </summary>
table 10035632 "Copy Table Mapping ori"
{
    Caption = 'Copy Table Mapping', Comment = 'is-IS=Afrita töflu - vörpun';
    DataClassification = SystemMetadata;
    AllowInCustomizations = AsReadOnly;
    Access = Public;
    LookupPageId = "Copy Tables Mapping ori";
    DrillDownPageId = "Copy Tables Mapping ori";
    fields
    {
        field(1; ID; Guid)
        {
            Caption = 'ID', Comment = 'is-IS=Kenni';
            ToolTip = 'Specifies the unique identifier of the table mapping.', Comment = 'is-IS=Tilgreinir einkvæmt kenni töfluvörpunarinnar.';
        }
        field(2; "Source Table ID"; Integer)
        {
            BlankZero = true;
            Caption = 'Source Table ID', Comment = 'is-IS=Töflukenni upprunastaðs';
            ToolTip = 'Specifies the value of the Source Table ID field.', Comment = 'is-IS=Tilgreinir gildi reitsins töflukenni upprunastaðar.';
            NotBlank = true;
            TableRelation = AllObjWithCaption."Object ID" where("Object Type" = const(Table));
            trigger OnValidate()
            begin
                if not IsNullGuid(SystemId) then
                    MappingCheck.CheckOwner(ID);
                if HasChildren() then
                    Error(DeleteWithChildrenErr);
                if ("Source Kind" = "Source Kind"::"Data Exchange Line") and ("Source Table ID" <> Database::"Data Exch. Field") then
                    Error(DataExchTableErr);
                MappingCheck.CheckTable("Source Table ID", false);
                CalcFields("Source Table Caption");
            end;
        }
        field(3; "Destination Table ID"; Integer)
        {
            BlankZero = true;
            Caption = 'Destination Table ID', Comment = 'is-IS=Töflukenni viðtökustaðs';
            ToolTip = 'Specifies the value of the Destination Table ID field.', Comment = 'is-IS=Tilgreinir gildi reitsins töflukenni viðtökustaðar.';
            TableRelation = AllObjWithCaption."Object ID" where("Object Type" = const(Table));
            trigger OnValidate()
            begin
                if not IsNullGuid(SystemId) then
                    MappingCheck.CheckOwner(ID);
                MappingCheck.CheckTable("Destination Table ID", true);
                CalcFields("Destination Table Caption");
            end;
        }
        field(4; "Source Table Filter"; Blob)
        {
            Caption = 'Source Table Filter', Comment = 'is-IS=Töfluafmörkun upprunastaðs';
        }
        field(5; "Source Table Caption"; Text[250])
        {
            CalcFormula = lookup(AllObjWithCaption."Object Caption" where("Object Type" = const(Table), "Object ID" = field("Source Table ID")));
            Caption = 'Source Table Caption', Comment = 'is-IS=Texti upprunastaðs';
            ToolTip = 'Specifies the value of the Source Table Caption field.', Comment = 'is-IS=Tilgreinir gildi reitsins töflutexti upprunastaðar.';
            Editable = false;
            FieldClass = FlowField;
        }
        field(6; "Destination Table Caption"; Text[250])
        {
            CalcFormula = lookup(AllObjWithCaption."Object Caption" where("Object Type" = const(Table), "Object ID" = field("Destination Table ID")));
            Caption = 'Destination Table Caption', Comment = 'is-IS=Texti viðtökustaðs';
            ToolTip = 'Specifies the value of the Destination Table Caption field.', Comment = 'is-IS=Tilgreinir gildi reitsins töflutexti viðtökustaðar.';
            Editable = false;
            FieldClass = FlowField;
        }
        field(7; "Last Copy Time"; DateTime)
        {
            Caption = 'Last Copy Time', Comment = 'is-IS=Síðast afritað';
            ToolTip = 'Specifies the value of the Last Copy Time field.', Comment = 'is-IS=Tilgreinir gildi reitsins síðast afritað.';
        }
        field(8; "Data Template Code"; Code[10])
        {
            Caption = 'Data Template Code', Comment = 'is-IS=Gagnasnið mátskóti';
            ToolTip = 'Specifies the value of the Data Template Code field.', Comment = 'is-IS=Tilgreinir gildi reitsins kóti gagnasniðmáts.';
            TableRelation = "Config. Template Header" where("Table ID" = field("Destination Table ID"), Enabled = const(true));
            trigger OnLookup()
            var
                ConfigTemplateHeader: Record "Config. Template Header";
            begin
                ConfigTemplateHeader.SetRange("Table ID", "Destination Table ID");
                ConfigTemplateHeader.SetRange(Enabled, true);
                if Page.RunModal(Page::"Copy Table Templates ori", ConfigTemplateHeader) = Action::LookupOK then
                    Validate("Data Template Code", ConfigTemplateHeader.Code);
            end;
        }
        field(9; "Manual Copy"; Boolean)
        {
            Caption = 'Manual Copy', Comment = 'is-IS=Afrita handvirkt';
            ToolTip = 'Specifies the value of the Manual Copy field.', Comment = 'is-IS=Tilgreinir gildi reitsins handvirkt afritað.';
            InitValue = true;
        }
        field(10; "Copy Method"; Enum "Copy Table Data Transfer ori")
        {
            Caption = 'Copy Method', Comment = 'is-IS=Afritunaraðferð';
            ToolTip = 'Specifies the value of the Copy Method field.', Comment = 'is-IS=Tilgreinir gildi reitsins afritunaraðferð.';
        }
        field(12; "Parent Source Table ID"; Integer)
        {
            BlankZero = true;
            Caption = 'Parent Source Table ID', Comment = 'is-IS=Kenni upprunastaðs foreldris';
            ToolTip = 'Specifies the value of the Parent Source Table ID field.', Comment = 'is-IS=Tilgreinir gildi reitsins töflukenni upprunastaðs foreldris.';
            TableRelation = "Copy Table Mapping ori"."Source Table ID";
            ValidateTableRelation = false;

            trigger OnValidate()
            begin
                if "Parent Source Table ID" = "Source Table ID" then
                    Error(SameTableIdErr, "Parent Source Table ID", "Source Table ID");
            end;
        }
        field(13; Indentation; Integer)
        {
            Caption = 'Indentation', Comment = 'is-IS=Inndráttur';
        }
        field(14; "Presentation Order"; Integer)
        {
            Caption = 'Presentation Order', Comment = 'is-IS=Framsetningarröð';
        }
        field(15; "Has Children"; Boolean)
        {
            Caption = 'Has Children', Comment = 'is-IS=Hefur undireiningar';
        }
        field(20; "Code"; Code[20])
        {
            Caption = 'Code', Comment = 'is-IS=Kóði';
            ToolTip = 'Specifies code for this mapping.', Comment = 'is-IS=Tilgreinir kóði fyrir þessa vörpun.';
            trigger OnValidate()
            begin
                if not IsNullGuid(SystemId) then
                    MappingCheck.CheckOwner(ID);
                MappingCheck.CheckCode(Rec);
            end;
        }
        field(21; "Description"; Text[100])
        {
            Caption = 'Description', Comment = 'is-IS=Lýsing';
            ToolTip = 'Specifies description for this mapping.', Comment = 'is-IS=Tilgreinir lýsing fyrir þessa vörpun.';
        }
        field(22; "Version"; Integer)
        {
            Caption = 'Version', Comment = 'is-IS=Útgáfa';
            ToolTip = 'Specifies version for this mapping.', Comment = 'is-IS=Tilgreinir útgáfa fyrir þessa vörpun.';
            Editable = false;
        }
        field(23; "Blocked"; Boolean)
        {
            Caption = 'Blocked', Comment = 'is-IS=Lokað';
            ToolTip = 'Specifies blocked for this mapping.', Comment = 'is-IS=Tilgreinir lokað fyrir þessa vörpun.';
        }
        field(24; "Source Table View"; Text[2048])
        {
            Caption = 'Source Table View', Comment = 'is-IS=Sýn upprunatöflu';
            ToolTip = 'Specifies source table view for this mapping.', Comment = 'is-IS=Tilgreinir sýn upprunatöflu fyrir þessa vörpun.';
        }
        field(25; "Match Strategy"; Enum "Copy Match Strategy ori")
        {
            Caption = 'Match Strategy', Comment = 'is-IS=Samsvörunaraðferð';
            ToolTip = 'Specifies match strategy for this mapping.', Comment = 'is-IS=Tilgreinir samsvörunaraðferð fyrir þessa vörpun.';
        }
        field(26; "Match Fields"; Text[250])
        {
            Caption = 'Match Fields', Comment = 'is-IS=Samsvörunarreitir';
            ToolTip = 'Specifies match fields for this mapping.', Comment = 'is-IS=Tilgreinir samsvörunarreitir fyrir þessa vörpun.';
        }
        field(27; "Conflict Mode"; Enum "Copy Conflict Mode ori")
        {
            Caption = 'Conflict Mode', Comment = 'is-IS=Árekstrarhamur';
            ToolTip = 'Specifies conflict mode for this mapping.', Comment = 'is-IS=Tilgreinir árekstrarhamur fyrir þessa vörpun.';
        }
        field(28; "On Error"; Enum "Copy On Error ori")
        {
            Caption = 'On Error', Comment = 'is-IS=Við villu';
            ToolTip = 'Specifies on error for this mapping.', Comment = 'is-IS=Tilgreinir við villu fyrir þessa vörpun.';
        }
        field(29; "Batch Size"; Integer)
        {
            Caption = 'Batch Size', Comment = 'is-IS=Lotustærð';
            ToolTip = 'Specifies batch size for this mapping.', Comment = 'is-IS=Tilgreinir lotustærð fyrir þessa vörpun.';
            InitValue = 500;
            MinValue = 1;
            MaxValue = 5000;
        }
        field(30; "Validate Fields"; Boolean)
        {
            Caption = 'Validate Fields', Comment = 'is-IS=Sannprófa reiti';
            ToolTip = 'Specifies validate fields for this mapping.', Comment = 'is-IS=Tilgreinir sannprófa reiti fyrir þessa vörpun.';
            InitValue = true;
        }
        field(31; "Run Insert Trigger"; Boolean)
        {
            Caption = 'Run Insert Trigger', Comment = 'is-IS=Keyra stofnunarkveikju';
            ToolTip = 'Specifies run insert trigger for this mapping.', Comment = 'is-IS=Tilgreinir keyra stofnunarkveikju fyrir þessa vörpun.';
            InitValue = true;
        }
        field(40; "Source Kind"; Enum "Copy Source Kind ori")
        {
            Caption = 'Source Kind', Comment = 'is-IS=Tegund upprunagagna';
            ToolTip = 'Specifies whether the source is a table or one line definition of a Data Exchange entry. Data Exchange Line reads Data Exch. Field rows and the source rule field is a column number.', Comment = 'is-IS=Tilgreinir hvort upprunagögn eru tafla eða ein línuskilgreining gagnaskiptafærslu. Gagnaskiptalína les Data Exch. Field raðir og upprunareitur reglunnar er dálkanúmer.';

            trigger OnValidate()
            begin
                if not IsNullGuid(SystemId) then
                    MappingCheck.CheckOwner(ID);
                if "Source Kind" = "Source Kind"::"Data Exchange Line" then
                    "Source Table ID" := Database::"Data Exch. Field";
            end;
        }
        field(41; "Data Exch. Def Code"; Code[20])
        {
            Caption = 'Data Exch. Def Code', Comment = 'is-IS=Kóði gagnaskiptaskilgreiningar';
            ToolTip = 'Specifies the data exchange definition that the source entry must use. Used only when the source kind is Data Exchange Line.', Comment = 'is-IS=Tilgreinir gagnaskiptaskilgreininguna sem upprunafærslan verður að nota. Aðeins notað þegar upprunategund er gagnaskiptalína.';
            TableRelation = "Data Exch. Def";
        }
        field(42; "Data Exch. Line Def Code"; Code[20])
        {
            Caption = 'Data Exch. Line Def Code', Comment = 'is-IS=Kóði línuskilgreiningar gagnaskipta';
            ToolTip = 'Specifies the line definition whose lines are the source rows. Used only when the source kind is Data Exchange Line.', Comment = 'is-IS=Tilgreinir línuskilgreininguna sem línurnar koma úr. Aðeins notað þegar upprunategund er gagnaskiptalína.';
            TableRelation = "Data Exch. Line Def".Code where("Data Exch. Def Code" = field("Data Exch. Def Code"));
        }
        field(43; Atomic; Boolean)
        {
            Caption = 'Atomic', Comment = 'is-IS=Allt eða ekkert';
            ToolTip = 'Specifies that all rows are written together or none are written. Data Exchange runs are always atomic.', Comment = 'is-IS=Tilgreinir að allar færslur séu skrifaðar saman eða engin. Gagnaskiptakeyrslur eru alltaf allt eða ekkert.';
            InitValue = true;
        }
        field(44; "Delete Source After Copy"; Boolean)
        {
            Caption = 'Delete Source After Copy', Comment = 'is-IS=Eyða uppruna eftir afritun';
            ToolTip = 'Specifies that copied source rows are deleted with triggers after all copies succeed. Requires atomic Table source and UpdLock.', Comment = 'is-IS=Tilgreinir að afrituðum upprunafærslum sé eytt með kveikjum eftir að öll afritun tekst. Krefst heildarkeyrslu úr töflu og UpdLock.';
        }
        field(45; "Source Read Isolation"; Enum "Copy Read Isolation ori")
        {
            Caption = 'Source Read Isolation', Comment = 'is-IS=Einangrun upprunalestrar';
            ToolTip = 'Specifies source read isolation. Default uses UpdLock when deleting source rows. Weaker isolation is refused for deletion.', Comment = 'is-IS=Tilgreinir einangrun upprunalestrar. Sjálfgefið notar UpdLock þegar upprunafærslum er eytt. Veikari einangrun er hafnað við eyðingu.';
        }
        field(32; "Run Modify Trigger"; Boolean)
        {
            Caption = 'Run Modify Trigger', Comment = 'is-IS=Keyra breytingarkveikju';
            ToolTip = 'Specifies run modify trigger for this mapping.', Comment = 'is-IS=Tilgreinir keyra breytingarkveikju fyrir þessa vörpun.';
            InitValue = true;
        }
    }
    keys
    {
        key(PK; ID)
        {
            Clustered = true;
        }
        key(CodeKey; Code)
        {
        }
        key(SourceKey; "Source Table ID")
        {
        }
        key(ParentKey; "Parent Source Table ID", "Source Table ID")
        {
        }
        key(PresentationKey; "Presentation Order")
        {
        }
        key(CopyOrder; "Parent Source Table ID", "Has Children", "Destination Table ID")
        {
        }
    }

    fieldgroups
    {
        fieldgroup(DropDown; "Source Table ID", "Source Table Caption")
        {
        }
    }

    trigger OnInsert()
    begin
        if ("Source Table ID" <> 0) and ("Destination Table ID" <> 0) then
            MappingCheck.ValidateHeader(Rec);
        Version := 1;
        if IsNullGuid(ID) then
            ID := CreateGuid();
        if ("Source Table ID" = 0) or ("Destination Table ID" = 0) then
            exit;
        UpdateIndentation();
        "Has Children" := HasChildren();
        CalcPresentationOrder();
    end;

    trigger OnModify()
    var
        Previous: Record "Copy Table Mapping ori";
    begin
        MappingCheck.CheckOwner(ID);
        Previous.Get(ID);
        MappingCheck.CheckSourceChange(Rec, Previous);
        if "Source Table View" <> Previous."Source Table View" then
            SetViewAsFilter("Source Table View");
        MappingCheck.ValidateHeader(Rec);
        Version := Previous.Version;
        if (Previous."Source Table ID" <> 0) and (Previous."Destination Table ID" <> 0) and
            MappingCheck.ConfigurationChanged(Rec, Previous)
        then
            IncrementVersionAndInvalidateRouters();
        UpdateIndentation();
        "Has Children" := HasChildren();
        CalcPresentationOrder();
    end;

    trigger OnDelete()
    var
        // #301: OnDelete still deletes the legacy Copy Field Mapping rows while the table is Pending (AL0432; removal #332).
#pragma warning disable AL0432
        FieldMapping: Record "Copy Field Mapping ori";
#pragma warning restore AL0432
        FieldRule: Record "Copy Field Rule ori";
        ValueMap: Record "Copy Value Map ori";
        RouteMgt: Codeunit "Copy Route Mgt ori";
    begin
        MappingCheck.CheckOwner(ID);
        if HasChildren() then
            Error(DeleteWithChildrenErr);
        FieldMapping.SetRange("Copy Table Mapping ID", ID);
        FieldMapping.DeleteAll(true);
        FieldRule.SetRange("Mapping ID", ID);
        FieldRule.DeleteAll(true);
        ValueMap.SetRange("Mapping ID", ID);
        ValueMap.DeleteAll(true);
        RouteMgt.DeleteRoutesOf(ID);
        // #292: the child delete triggers touch this header (Version), so re-read it, or the platform refuses the delete.
        RefreshAndInvalidateRouters();
    end;

    trigger OnRename()
    begin
        MappingCheck.CheckOwner(xRec.ID);
        Error(RenameMappingErr);
    end;

    var
        MappingCheck: Codeunit "Copy Mapping Check ori";
        DataExchTableErr: Label 'InvalidRule: the source table of a Data Exchange Line mapping is always Data Exch. Field. Next step: leave the source table as it is, or set the source kind to Table.', Comment = 'is-IS=InvalidRule: upprunataflan í gagnaskiptalínuvörpun er alltaf Data Exch. Field. Næsta skref: láttu upprunatöfluna vera eða stilltu upprunategund á Tafla.';
        RenameMappingErr: Label 'The mapping ID cannot be renamed.', Comment = 'is-IS=Ekki er hægt að endurnefna vörpunarkennið.';
        DefineFiltersTxt: Label 'Specify criteria for when the template will be applied.', Comment = 'is-IS=Tilgreina skilyrði um hvenær nota á sniðmátið.';
        DeleteWithChildrenErr: Label 'You cannot delete this table mapping because it has child table mappings.', Comment = 'is-IS=Þú getur ekki eytt þessari töfluvörpun þar sem það eru til undirtöfluvarpanir sem tengjast þessari vörpun.';
        SameTableIdErr: Label '%1 and %2 can not be the same table Id!', Comment = '%1 = Parent Source Table ID, %2 = Source Table ID, is-IS=%1 og %2 geta ekki verið sama töflukennið!';
        CopyDataQst: Label 'Copy data from %1 to %2?', Comment = '%1 = Source Table Caption, %2 = Destination Table Caption, is-IS=Afrita gögn frá %1 til %2?';

    /// <summary>
    /// Opens a RecordRef for the source table and applies the saved filter. Returns true if at least one record is found.
    /// </summary>
    /// <param name="RecRef">Output: the open RecordRef positioned on the first matching record.</param>
    /// <returns>True if records matching the filter were found; false otherwise.</returns>
    procedure GetRecRefWithFilters(var RecRef: RecordRef) RecordFound: Boolean
    var
        RequestPageParametersHelper: Codeunit "Request Page Parameters Helper";
        TempBlob: Codeunit "Temp Blob";
        IsHandled: Boolean;
    begin
        OnBeforeGetRecRefWithFilters(Rec, RecRef, RecordFound, IsHandled);
        if IsHandled then
            exit;

        RecRef.Open("Source Table ID", false);
        MappingCheck.SetSourceIsolation(Rec, RecRef, true);
        CalcFields("Source Table Filter");
        if "Source Table Filter".HasValue() then begin
            TempBlob.FromRecord(Rec, FieldNo("Source Table Filter"));
            RequestPageParametersHelper.ConvertParametersToFilters(RecRef, TempBlob);
        end;
        exit(RecRef.FindFirst()); // #414: callers never iterate from here; FindSet would leave its read open.
    end;

    /// <summary>
    /// Deletes the field mappings of this record and creates one for every normal, enabled, non-obsolete source field.
    /// The destination field is matched automatically by number and compatible type.
    /// </summary>
    procedure SelectAllFields()
    var
        TableField: Record "Field";
        FieldRule: Record "Copy Field Rule ori";
        DestinationField: Record Field;
        IsHandled: Boolean;
    begin
        OnBeforeSelectAllFields(Rec, IsHandled);
        if IsHandled then
            exit;
        if IsNullGuid(ID) or ("Source Table ID" = 0) or ("Destination Table ID" = 0) then
            exit;
        MappingCheck.CheckOwner(ID);
        FieldRule.SetRange("Mapping ID", ID);
        FieldRule.DeleteAll(false);
        TableField.SetLoadFields(TableNo, "No.", Class, Enabled, ObsoleteState, Type, Len);
        TableField.SetRange(TableNo, "Source Table ID");
        TableField.SetRange(Class, TableField.Class::Normal);
        TableField.SetRange("No.", 0, 1999999999);
        TableField.SetRange(Enabled, true);
        TableField.SetRange(ObsoleteState, TableField.ObsoleteState::No, TableField.ObsoleteState::Pending);
        OnAfterFilterTableFieldsBeforeSelectAllFields(Rec, TableField);
        if TableField.FindSet() then
            repeat
                if DestinationField.Get("Destination Table ID", TableField."No.") then
                    if CompatibleDestination(TableField, DestinationField) then begin
                        FieldRule.Init();
                        FieldRule."Mapping ID" := ID;
                        FieldRule."Source Field ID" := TableField."No.";
                        FieldRule."Destination Field ID" := DestinationField."No.";
                        FieldRule.Transform := FieldRule.Transform::Copy;
                        IsHandled := false;
                        OnAfterPopulatingCopyFieldRuleBeforeInsert(Rec, TableField, FieldRule, IsHandled);
                        if not IsHandled then
                            if TryValidateSuggestedRule(FieldRule) then
                                FieldRule.Insert(false)
                            else
                                ClearLastError();
                    end;
            until TableField.Next() = 0;
        OnAfterSelectAllFieldRules(Rec, TableField, FieldRule);
        MappingCheck.TouchHeader(ID);
        Find();
    end;

    local procedure CompatibleDestination(Source: Record Field; Destination: Record Field): Boolean
    begin
        if (Destination.Class <> Source.Class) or (Destination.Enabled <> Source.Enabled) or
            not (Destination.ObsoleteState in [Destination.ObsoleteState::No, Destination.ObsoleteState::Pending])
        then
            exit(false);
        case Source.Type of
            Source.Type::Code, Source.Type::Text:
                exit((Destination.Type in [Source.Type::Code, Source.Type::Text]) and (Destination.Len >= Source.Len));
            Source.Type::Integer:
                exit(Destination.Type in [Source.Type::Integer, Source.Type::BigInteger]);
        end;
        exit(Destination.Type = Source.Type);
    end;

    [TryFunction]
    local procedure TryValidateSuggestedRule(FieldRule: Record "Copy Field Rule ori")
    begin
        MappingCheck.ValidateRuleRecord(FieldRule);
    end;

    /// <summary>
    /// Converts a table view (for example from RecRef.GetView()) into the request-page filter format and saves it to Source Table Filter.
    /// </summary>
    /// <param name="TableView">The table view to save.</param>
    procedure SetViewAsFilter(TableView: Text)
    var
        TableIdTok: Label 'Table%1', Locked = true;
        Filters: Text;
        Doc: XmlDocument;
        DataItemsXmlNode: XmlElement;
        DataItemXmlNode: XmlElement;
        ReportparametersXmlNode: XmlElement;
    begin
        Doc := XmlDocument.Create();
        Doc.SetDeclaration(XmlDeclaration.Create('1.0', 'utf-8', 'yes'));
        ReportparametersXmlNode := XmlElement.Create('ReportParameters');
        DataItemsXmlNode := XmlElement.Create('DataItems');
        DataItemXmlNode := XmlElement.Create('DataItem');
        DataItemXmlNode.Add(XmlText.Create(TableView));
        DataItemXmlNode.Attributes().Set('name', StrSubstNo(TableIdTok, "Source Table ID"));
        DataItemsXmlNode.Add(DataItemXmlNode);
        ReportparametersXmlNode.Add(DataItemsXmlNode);
        Doc.Add(ReportparametersXmlNode);
        Doc.WriteTo(Filters);
        RemoveCRLF(Filters);
        SaveTextFilter(Filters);
    end;

    /// <summary>
    /// Recalculates Indentation, Has Children and Presentation Order for all mappings to reflect the current hierarchy.
    /// </summary>
    procedure UpdatePresentationOrder()
    var
        TableMapping: Record "Copy Table Mapping ori";
        TempTableMapping: Record "Copy Table Mapping ori" temporary;
    begin
        TableMapping.SetRange(SystemModifiedBy, MappingCheck.GetCallerUserSecurityId());
        TableMapping.ReadIsolation := IsolationLevel::ReadUncommitted;
        if TableMapping.FindSet() then
            repeat
                TempTableMapping.TransferFields(TableMapping);
                TempTableMapping.Insert();
            until TableMapping.Next() = 0;
        UpdatePresentationOrderIterative(TempTableMapping);
    end;

    /// <summary>
    /// Asks for confirmation (unless HideDialog is true), then copies the data of this single table mapping.
    /// </summary>
    /// <param name="HideDialog">When true, copies without asking.</param>
    procedure CopyTableData(HideDialog: Boolean)
    var
        Progress: Codeunit "Copy Table Progress Dialog ori";
        CopyTask: Codeunit "Copy Table Task ori";
    begin
        // The task checks ownership before any confirmation and keeps the
        // headless path free of dialogs. The engine rechecks policy under lock.
        // Confirmation uses the released translated label below.
        CopyTask.ConfirmAndCopy(Rec, Progress, HideDialog, CopyDataQst);


    end;

    /// <summary>Finds the last mapping with the given source table ID and assigns it to Rec.</summary>
    /// <param name="SourceTableId">The source table ID to search for.</param>
    /// <returns>True if a matching record was found.</returns>
    procedure FindLastBySourceTableId(SourceTableId: Integer) Found: Boolean
    var
        TableMapping: Record "Copy Table Mapping ori";
    begin
        TableMapping.SetRange(SystemModifiedBy, MappingCheck.GetCallerUserSecurityId());
        TableMapping.SetRange("Source Table ID", SourceTableId);
        Found := TableMapping.FindLast();
        Rec := TableMapping;
    end;

    /// <summary>Returns the saved source table filter as readable text.</summary>
    /// <returns>The filter expression, or an empty text when no filter is saved.</returns>
    procedure GetFiltersAsTextDisplay(): Text
    var
        RequestPageParametersHelper: Codeunit "Request Page Parameters Helper";
        TempBlob: Codeunit "Temp Blob";
        FiltersRecordRef: RecordRef;
    begin
        if "Source Table ID" = 0 then
            exit('');
        FiltersRecordRef.Open("Source Table ID");
        CalcFields("Source Table Filter");
        if not "Source Table Filter".HasValue() then
            exit('');
        TempBlob.FromRecord(Rec, FieldNo("Source Table Filter"));

        if RequestPageParametersHelper.ConvertParametersToFilters(FiltersRecordRef, TempBlob) then
            exit(FiltersRecordRef.GetFilters());

        exit('');
    end;

    /// <summary>Returns the style of the row: root and parent mappings are shown in bold.</summary>
    /// <returns>'Strong' for root or parent records; empty text for leaf records.</returns>
    procedure GetStyleText(): Text
    begin
        if Indentation = 0 then
            exit('Strong');

        if HasChildren() then
            exit('Strong');

        exit('');
    end;

    /// <summary>Returns the number of source records that match the saved filter.</summary>
    /// <returns>The count of matching records.</returns>
    procedure GetTableNoOfEntries() NoOfEntries: Integer
    var
        RecRef: RecordRef;
    begin
        GetRecRefWithFilters(RecRef);
        NoOfEntries := RecRef.Count();
        RecRef.Close();
    end;

    /// <summary>Returns true if any mapping uses this mapping's source table as its parent.</summary>
    /// <returns>True if child mappings exist.</returns>
    procedure HasChildren(): Boolean
    var
        TableMapping: Record "Copy Table Mapping ori";
    begin
        if "Source Table ID" = 0 then
            exit(false);
        TableMapping.SetRange(SystemModifiedBy, MappingCheck.GetCallerUserSecurityId());
        TableMapping.SetRange("Parent Source Table ID", "Source Table ID");
        exit(not TableMapping.IsEmpty());
    end;

    /// <summary>Saves the given filter text to the Source Table Filter field, replacing any existing filter.</summary>
    /// <param name="NewFilters">The request-page filter text to store.</param>
    procedure SaveTextFilter(NewFilters: Text)
    var
        FiltersOutStream: OutStream;
    begin
        Clear("Source Table Filter");
        "Source Table Filter".CreateOutStream(FiltersOutStream);
        FiltersOutStream.WriteText(NewFilters);
    end;

    /// <summary>Opens the filter dialog for the source table and saves the result.</summary>
    procedure SetSourceTableFilter()
    var
        CurrentFilters: Text;
        NewFilters: Text;
    begin
        TestField("Source Table ID");

        CurrentFilters := GetExistingFilters();

        if not ShowRequestPageAndGetFilters(NewFilters, CurrentFilters, '', "Source Table ID", DefineFiltersTxt) then
            exit;
        SaveTextFilter(NewFilters);
    end;

    /// <summary>Shows the source table filter as a table view, for use in development.</summary>
    procedure ShowFilterAsView()
    var
        RecRef: RecordRef;
    begin
        GetRecRefWithFilters(RecRef);
        Message(RecRef.GetView(false));
    end;

    /// <summary>Sets Indentation on this record and, recursively, on its child mappings.</summary>
    /// <param name="Level">The indentation level (0 = root).</param>
    procedure UpdateIndentationTree(Level: Integer)
    begin
        Indentation := Level;
        UpdateChildIndentation(Level + 1);
    end;

    /// <summary>Sets and saves Indentation on the child mappings of this record and, recursively, on their children.</summary>
    /// <param name="ChildLevel">The indentation level of the direct children.</param>
    internal procedure UpdateChildIndentation(ChildLevel: Integer)
    var
        TableMapping: Record "Copy Table Mapping ori";
    begin
        TableMapping.SetRange(SystemModifiedBy, MappingCheck.GetCallerUserSecurityId());
        TableMapping.SetRange("Parent Source Table ID", "Source Table ID");
        if TableMapping.FindSet() then
            repeat
                if TableMapping.Indentation <> ChildLevel then begin
                    TableMapping.Indentation := ChildLevel;
                    TableMapping.Modify(false);
                end;
                TableMapping.UpdateChildIndentation(ChildLevel + 1);
            until TableMapping.Next() = 0;
    end;

    local procedure CalcPresentationOrder()
    var
        TableMappingNext: Record "Copy Table Mapping ori";
        TableMappingPrev: Record "Copy Table Mapping ori";
        TableMappingSearch: Record "Copy Table Mapping ori";
        TableMappingNextExists: Boolean;
        TableMappingPrevExists: Boolean;
    begin
        if HasChildren() then begin
            "Presentation Order" := 0;
            exit;
        end;

        TableMappingPrev.SetRange(SystemModifiedBy, MappingCheck.GetCallerUserSecurityId());
        TableMappingNext.SetRange(SystemModifiedBy, MappingCheck.GetCallerUserSecurityId());
        TableMappingSearch.SetRange(SystemModifiedBy, MappingCheck.GetCallerUserSecurityId());
        // #292: never anchor on this row's own stored state or on a staged row without a source table.
        TableMappingPrev.SetFilter(ID, '<>%1', ID);
        TableMappingPrev.SetRange("Parent Source Table ID", "Parent Source Table ID");
        TableMappingPrev.SetFilter("Source Table ID", '<%1&<>0', "Source Table ID");
        TableMappingPrevExists := TableMappingPrev.FindLast();
        if not TableMappingPrevExists then
            TableMappingPrevExists := TableMappingPrev.FindLastBySourceTableId("Parent Source Table ID")
        else
            TableMappingPrev.FindLastBySourceTableId(GetLastChildID(TableMappingPrev."Source Table ID"));

        TableMappingNext.SetFilter(ID, '<>%1', ID);
        TableMappingNext.SetRange("Parent Source Table ID", "Parent Source Table ID");
        TableMappingNext.SetFilter("Source Table ID", '>%1', "Source Table ID");
        TableMappingNextExists := TableMappingNext.FindFirst();
        if not TableMappingNextExists and TableMappingPrevExists then begin
            TableMappingNext.Reset();
            TableMappingNext.SetRange(SystemModifiedBy, MappingCheck.GetCallerUserSecurityId());
            TableMappingNext.SetCurrentKey("Presentation Order");
            TableMappingNext.SetFilter("Source Table ID", '<>%1', "Source Table ID");
            TableMappingNext.SetFilter("Presentation Order", '>%1', TableMappingPrev."Presentation Order");
            TableMappingNextExists := TableMappingNext.FindFirst();
        end;

        case true of
            not TableMappingPrevExists and not TableMappingNextExists:
                "Presentation Order" := 10000;
            not TableMappingPrevExists and TableMappingNextExists:
                "Presentation Order" := TableMappingNext."Presentation Order" div 2;
            TableMappingPrevExists and not TableMappingNextExists:
                "Presentation Order" := TableMappingPrev."Presentation Order" + 10000;
            TableMappingPrevExists and TableMappingNextExists:
                "Presentation Order" := (TableMappingPrev."Presentation Order" + TableMappingNext."Presentation Order") div 2;
        end;

        TableMappingSearch.SetRange("Presentation Order", "Presentation Order");
        TableMappingSearch.SetFilter("Source Table ID", '<>%1', "Source Table ID");
        if not TableMappingSearch.IsEmpty() then
            "Presentation Order" := 0;
    end;

    local procedure GetExistingFilters() Filters: Text
    var
        FiltersInStream: InStream;
    begin
        CalcFields("Source Table Filter");
        if not "Source Table Filter".HasValue() then
            exit;

        "Source Table Filter".CreateInStream(FiltersInStream);
        FiltersInStream.Read(Filters);
    end;

    local procedure GetLastChildID(ParentTableId: Integer) ChildID: Integer
    var
        TableMapping: Record "Copy Table Mapping ori";
        TempStack: Record TempStack temporary;
        RecId: RecordId;
        Expanded: List of [Integer];
    begin
        ChildID := ParentTableId;
        // #292: table 0 is no parent (staged rows), and each source table is expanded once, so a staged row or a
        // duplicate or cyclic parent link cannot loop forever.
        if ParentTableId = 0 then
            exit;
        Expanded.Add(ParentTableId);

        TableMapping.SetRange(SystemModifiedBy, MappingCheck.GetCallerUserSecurityId());
        TableMapping.Ascending(false);
        TableMapping.SetRange("Parent Source Table ID", ParentTableId);
        if TableMapping.FindSet() then
            repeat
                TempStack.Push(TableMapping.RecordId());
            until TableMapping.Next() = 0;

        while TempStack.Pop(RecId) do begin
            TableMapping.Get(RecId);
            ChildID := TableMapping."Source Table ID";

            if (ChildID <> 0) and not Expanded.Contains(ChildID) then begin
                Expanded.Add(ChildID);
                TableMapping.SetRange("Parent Source Table ID", ChildID);
                if TableMapping.FindSet() then
                    repeat
                        TempStack.Push(TableMapping.RecordId());
                    until TableMapping.Next() = 0;
            end;
        end;
    end;

    local procedure RemoveCRLF(var Filters: Text)
    var
        TypeHelper: Codeunit "Type Helper";
        Line: Text;
        OneLineText: TextBuilder;
    begin
        foreach Line in Filters.Split(TypeHelper.NewLine()) do
            OneLineText.Append(Line);
        Filters := OneLineText.ToText();
    end;

    local procedure ShowRequestPageAndGetFilters(var NewFilters: Text; ExistingFilters: Text; EntityName: Code[20]; TableNum: Integer; PageCaption: Text) FiltersSet: Boolean
    var
        RequestPageParametersHelper: Codeunit "Request Page Parameters Helper";
        FilterPageBuilder: FilterPageBuilder;
    begin
        if not RequestPageParametersHelper.BuildDynamicRequestPage(FilterPageBuilder, EntityName, TableNum) then
            exit(false);

        if ExistingFilters <> '' then
            if not RequestPageParametersHelper.SetViewOnDynamicRequestPage(FilterPageBuilder, ExistingFilters, EntityName, TableNum) then
                exit(false);

        FilterPageBuilder.PageCaption := PageCaption;
        if not FilterPageBuilder.RunModal() then
            exit(false);

        NewFilters := RequestPageParametersHelper.GetViewFromDynamicRequestPage(FilterPageBuilder, EntityName, TableNum);

        FiltersSet := true;
    end;

    local procedure UpdateIndentation()
    var
        TableMapping: Record "Copy Table Mapping ori";
    begin
        TableMapping.SetRange(SystemModifiedBy, MappingCheck.GetCallerUserSecurityId());
        TableMapping.SetRange("Source Table ID", "Parent Source Table ID");
        if ("Parent Source Table ID" <> 0) and TableMapping.FindFirst() then
            UpdateIndentationTree(TableMapping.Indentation + 1)
        else
            UpdateIndentationTree(0);
    end;

    local procedure UpdatePresentationOrderIterative(var TempTableMapping: Record "Copy Table Mapping ori" temporary)
    var
        TableMapping: Record "Copy Table Mapping ori";
        TempCurTableMapping: Record "Copy Table Mapping ori" temporary;
        TempStack: Record TempStack temporary;
        CurTableMappingID: RecordId;
        NewHasChildren: Boolean;
        NewIndentation: Integer;
        PresentationOrder: Integer;
    begin
        PresentationOrder := 0;

        TempCurTableMapping.Copy(TempTableMapping, true);

        TempTableMapping.SetCurrentKey("Parent Source Table ID", "Has Children", "Destination Table ID");
        TempTableMapping.Ascending(false);
        TempTableMapping.SetRange("Parent Source Table ID", 0);
        if TempTableMapping.FindSet() then
            repeat
                TempStack.Push(TempTableMapping.RecordId());
            until TempTableMapping.Next() = 0;

        while TempStack.Pop(CurTableMappingID) do begin
            TempCurTableMapping.Get(CurTableMappingID);
            NewHasChildren := false;

            TempTableMapping.SetRange("Parent Source Table ID", TempCurTableMapping."Source Table ID");
            if TempTableMapping.FindSet() then
                repeat
                    TempStack.Push(TempTableMapping.RecordId());
                    NewHasChildren := true;
                until TempTableMapping.Next() = 0;

            if TempCurTableMapping."Parent Source Table ID" <> 0 then begin
                TempTableMapping.FindLastBySourceTableId(TempCurTableMapping."Parent Source Table ID");
                NewIndentation := TempTableMapping.Indentation + 1;
            end else
                NewIndentation := 0;
            PresentationOrder := PresentationOrder + 10000;

            if (TempCurTableMapping."Presentation Order" <> PresentationOrder) or
               (TempCurTableMapping.Indentation <> NewIndentation) or (TempCurTableMapping."Has Children" <> NewHasChildren)
            then begin
                MappingCheck.CheckOwner(TempCurTableMapping.ID);
                TableMapping.Get(TempCurTableMapping.ID);
                TableMapping."Presentation Order" := PresentationOrder;
                TableMapping.Indentation := NewIndentation;
                TableMapping."Has Children" := NewHasChildren;
                TableMapping.Modify(false);
                TempCurTableMapping."Presentation Order" := PresentationOrder;
                TempCurTableMapping.Indentation := NewIndentation;
                TempCurTableMapping."Has Children" := NewHasChildren;
                TempCurTableMapping.Modify(false);
            end;
        end;
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterFilterTableFieldsBeforeSelectAllFields(Rec: Record "Copy Table Mapping ori"; var TableField: Record Field)
    begin
    end;

    [Obsolete('Use the Copy Field Rule ori replacement event (#301).', '28.0.8.0')]
    [IntegrationEvent(false, false)]
    // #301: released event with the Pending Copy Field Mapping table in its signature (AL0432; removal #332).
#pragma warning disable AL0432
    local procedure OnAfterPopulatingCopyFieldMappingBeforeInsert(Rec: Record "Copy Table Mapping ori"; TableField: Record Field; var CopyFieldMapping: Record "Copy Field Mapping ori"; var IsHandled: Boolean)
#pragma warning restore AL0432
    begin
    end;

    [Obsolete('Use the Copy Field Rule ori replacement event (#301).', '28.0.8.0')]
    [IntegrationEvent(false, false)]
    // #301: released event with the Pending Copy Field Mapping table in its signature (AL0432; removal #332).
#pragma warning disable AL0432
    local procedure OnAfterSelectAllFields(var Rec: Record "Copy Table Mapping ori"; TableField: Record "Field"; CopyFieldMapping: Record "Copy Field Mapping ori")
#pragma warning restore AL0432
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterPopulatingCopyFieldRuleBeforeInsert(Rec: Record "Copy Table Mapping ori"; TableField: Record Field; var FieldRule: Record "Copy Field Rule ori"; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterSelectAllFieldRules(var Rec: Record "Copy Table Mapping ori"; TableField: Record Field; FieldRule: Record "Copy Field Rule ori")
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeGetRecRefWithFilters(var Rec: Record "Copy Table Mapping ori"; var RecRef: RecordRef; var RecordFound: Boolean; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeSelectAllFields(var Rec: Record "Copy Table Mapping ori"; var IsHandled: Boolean)
    begin
    end;

    local procedure IncrementVersionAndInvalidateRouters()
    begin
        Version += 1;
        MappingCheck.InvalidateRouterConfirmations(ID);
    end;

    local procedure RefreshAndInvalidateRouters()
    begin
        Find();
        MappingCheck.InvalidateRouterConfirmations(ID);
    end;
}
