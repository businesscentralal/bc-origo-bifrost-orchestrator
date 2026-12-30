namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;
using System.Automation;
using System.IO;
using System.Reflection;
using System.Security.AccessControl;
using System.Security.User;
using System.Text;
using System.Utilities;

/// <summary>Checks ownership, copy policy and declarative transformations without reading source rows.</summary>
codeunit 10035565 "Copy Mapping Check ori"
{
    Access = Public;
    InherentPermissions = X;
    InherentEntitlements = X;

    var
        CopyMsgCommon: Codeunit "Copy Msg Common ori";
        Parameters: Codeunit "Copy Parameters ori";
        ClassificationRaised: Boolean;
        ClassificationFailed: Boolean;
        ClassificationLocked: Boolean;
        ClassificationTableNo: Integer;
        ClassificationFieldNo: Integer;
        DataExchSource: Boolean;
        DataExchSetupErr: Label 'InvalidRule: a Data Exchange Line mapping needs an existing data exchange definition and one of its line definitions, and no source view or filter; a Table mapping has neither code. Next step: set both codes, or clear them, and clear the source view and filter.', Comment = 'is-IS=InvalidRule: gagnaskiptalínuvörpun þarf til gagnaskiptaskilgreiningu og eina línuskilgreiningu hennar og enga upprunasýn eða síu; töfluvörpun hefur hvorugan kóðann. Næsta skref: stilltu báða kóðana eða hreinsaðu þá og hreinsaðu upprunasýn og síu.';
        DataExchKeyMapErr: Label 'InvalidRule: Match Strategy KeyMap is not available for a Data Exchange Line source, because source identifiers are new for every entry. Next step: use PrimaryKey or Fields matching.', Comment = 'is-IS=InvalidRule: pörunaraðferðin KeyMap er ekki í boði fyrir gagnaskiptalínu þar sem upprunakenni eru ný fyrir hverja færslu. Næsta skref: notaðu PrimaryKey eða Fields pörun.';
        DataExchColumnErr: Label 'InvalidRule: column %1 is not a column of line definition %2. Next step: use a column number from the line definition (Data Exch. Column Def).', Comment = '%1 = column number, %2 = line definition code, is-IS=InvalidRule: dálkur %1 er ekki dálkur í línuskilgreiningu %2. Næsta skref: notaðu dálkanúmer úr línuskilgreiningunni (Data Exch. Column Def).';
        DataExchParentErr: Label 'InvalidRule: ParentKey on a Data Exchange Line source needs an XML definition, a parent Data Exchange Line mapping with the same definition and another line definition, and no source column. Next step: use a parent mapping on the header line definition of the XML definition and leave the source field empty; flat files (CSV, fixed width) have no parent lines.', Comment = 'is-IS=InvalidRule: ParentKey á gagnaskiptalínu þarf XML skilgreiningu, foreldravörpun með sömu skilgreiningu og aðra línuskilgreiningu og engan upprunadálk. Næsta skref: notaðu foreldravörpun á hauslínuskilgreiningu XML skilgreiningarinnar og hafðu upprunareit tóman; flatar skrár (CSV, fastlengd) hafa engar foreldralínur.';
        SourceChangeErr: Label 'InvalidRule: the source kind and the data exchange codes cannot change while the mapping has rules. Next step: delete the rules first.', Comment = 'is-IS=InvalidRule: ekki er hægt að breyta upprunategund og gagnaskiptakóðum meðan vörpunin hefur reglur. Næsta skref: eyddu reglunum fyrst.';
        ClassificationFailedErr: Label 'ORI-COPY-ClassificationFailed: protection check failed for mapping %1, table %2, field %3. Ask the owning app administrator.', Comment = '%1 = mapping code, %2 = table ID, %3 = field ID, is-IS=ORI-COPY-ClassificationFailed: verndarskoðun mistókst fyrir vörpun %1, töflu %2, reit %3. Leitaðu til stjórnanda appsins sem á töfluna.';
        SetupModeRequiredErr: Label 'Copy Table runs only in setup mode. Turn on setup mode to import data.', Comment = 'is-IS=Copy Table keyrist aðeins í uppsetningarham. Kveiktu á uppsetningarham til að flytja inn gögn.';
        NotFoundErr: Label 'NotFound: copy mapping not found.', Comment = 'is-IS=NotFound: afritunarvörpun fannst ekki.';
        PolicyErr: Label 'CopyPolicy: table %1, field %2, rule %3 is not permitted.', Comment = '%1 = table ID, %2 = field ID, %3 = policy rule, is-IS=CopyPolicy: tafla %1, reitur %2, regla %3 er ekki leyfð.';
        RuleErr: Label 'InvalidRule: table %1, field %2, rule %3 has incompatible metadata or arguments.', Comment = '%1 = target table ID, %2 = target field ID, %3 = transform ordinal, is-IS=InvalidRule: tafla %1, reitur %2, regla %3 hefur ósamhæf lýsigögn eða viðföng.';
        ParseRuleErr: Label 'InvalidRule: table %1, field %2, rule %3 cannot Parse. %4 Next step: %5', Comment = '%1 = target table ID, %2 = target field ID, %3 = transform ordinal, %4 = reason, %5 = next step, is-IS=InvalidRule: tafla %1, reitur %2, regla %3 getur ekki þáttað. %4 Næsta skref: %5';
        ParseFailedErr: Label 'ParseFailed: table %1, field %2 has a value that does not parse.', Comment = '%1 = target table ID, %2 = target field ID, is-IS=ParseFailed: tafla %1, reitur %2 hefur gildi sem er ekki hægt að þátta.';
        ParseSourceLbl: Label 'Parse reads a text source field (Text or Code).', Comment = 'is-IS=Þátta les textareit (Text eða Code) sem uppruna.';
        ParseSourceNextLbl: Label 'Use another transform for a non-text source, such as Copy or BCRule.', Comment = 'is-IS=Notaðu aðra umbreytingu fyrir upprunareit sem er ekki texti, til dæmis Copy eða BCRule.';
        ParseTextLbl: Label 'A text destination does not need Parse.', Comment = 'is-IS=Textaviðtökureitur þarf ekki Þátta.';
        ParseTextNextLbl: Label 'Use the Copy transform for text to text.', Comment = 'is-IS=Notaðu Copy umbreytinguna fyrir texta í texta.';
        DuplicateCodeErr: Label 'DuplicateCode: the mapping code is already in use.', Comment = 'is-IS=DuplicateCode: vörpunarkóðinn er þegar í notkun.';
        FilterErr: Label 'InvalidFilter: table %1 has an invalid or restricted source view.', Comment = '%1 = source table ID, is-IS=InvalidFilter: tafla %1 hefur ógilda eða takmarkaða upprunasýn.';
        SequenceWarningLbl: Label 'Mapping %1: the rules for fields %3 share Sequence No. %2, so their validation order is not guaranteed. Next step: give each field its own Sequence No.', Comment = '%1 = mapping code, %2 = Sequence No., %3 = list of field numbers and captions, is-IS=Vörpun %1: reglurnar fyrir reiti %3 deila raðnúmerinu %2, svo röð sannprófunar er ekki tryggð. Næsta skref: gefðu hverjum reit sitt eigið raðnúmer.';
        CycleErr: Label 'InvalidTree: the mapping hierarchy contains a cycle or an ambiguous parent.', Comment = 'is-IS=InvalidTree: vörpunartréð inniheldur hring eða óljóst foreldri.';

    /// <summary>Returns the caller identity. The event supports two-user isolation tests without changing sign-in state.</summary>
    procedure GetCallerUserSecurityId() Caller: Guid
    begin
        Caller := UserSecurityId();
        OnBeforeGetCallerUserSecurityId(Caller);
    end;

    /// <summary>Refuses missing and foreign mappings with the same text, while holding the header lock.</summary>
    procedure CheckOwner(MappingId: Guid)
    var
        Mapping: Record "Copy Table Mapping ori";
    begin
        GetOwnedHeader(MappingId, Mapping);
    end;

    /// <summary>Checks execution ownership without starting a write transaction; the engine locks and rechecks at the batch boundary.</summary>
    procedure CheckExecutionOwner(MappingId: Guid)
    var
        Mapping: Record "Copy Table Mapping ori";
    begin
        if not Mapping.Get(MappingId) then
            CopyMsgCommon.RaiseCode('NotFound', '');
        if Mapping.SystemModifiedBy <> GetCallerUserSecurityId() then
            CopyMsgCommon.RaiseCode('NotFound', '');
    end;

    local procedure GetOwnedHeader(MappingId: Guid; var Mapping: Record "Copy Table Mapping ori")
    begin
        Mapping.LockTable();
        if not Mapping.Get(MappingId) then
            Error(NotFoundErr);
        if Mapping.SystemModifiedBy <> GetCallerUserSecurityId() then
            Error(NotFoundErr);
    end;

    /// <summary>Rechecks permissions and policy, then increments exactly once and re-stamps the header.</summary>
    procedure TouchHeader(MappingId: Guid)
    var
        Mapping: Record "Copy Table Mapping ori";
    begin
        GetOwnedHeader(MappingId, Mapping);
        // The child trigger validates its incoming Rec. Its stored row can still contain only keys.
        ValidateHeaderConfiguration(Mapping);
        Mapping.Version += 1;
        Mapping.Modify(false);
        InvalidateRouterConfirmations(MappingId);
    end;

    /// <summary>Invalidates each runnable router once when a referenced target changes, without changing another user's ownership.</summary>
    internal procedure InvalidateRouterConfirmations(MappingId: Guid)
    var
        RouteTarget: Record "Copy Mapping Route Target ori";
        Router: Record "Copy Table Mapping ori";
        Seen: List of [Guid];
    begin
        RouteTarget.SetLoadFields("Router Mapping ID", "Target Mapping ID");
        RouteTarget.SetRange("Target Mapping ID", MappingId);
        Router.LockTable();
        if RouteTarget.FindSet() then
            repeat
                if (RouteTarget."Router Mapping ID" <> MappingId) and not Seen.Contains(RouteTarget."Router Mapping ID") then begin
                    Seen.Add(RouteTarget."Router Mapping ID");
                    if Router.Get(RouteTarget."Router Mapping ID") then
                        // A route can only execute targets owned by its caller. Never re-stamp a foreign router.
                        if Router.SystemModifiedBy = GetCallerUserSecurityId() then begin
                            Router.Version += 1;
                            Router.Modify(false);
                        end;
                end;
            until RouteTarget.Next() = 0;
    end;

    /// <summary>Checks native BC permissions and the central target deny-list without elevated permissions.</summary>
    procedure CheckTable(TableNo: Integer; ForWrite: Boolean)
    var
        TableRef: RecordRef;
    begin
        if (TableNo <= 0) or IsOrchestratorTable(TableNo) or (ForWrite and IsDeniedTarget(TableNo)) then
            Error(PolicyErr, TableNo, 0, 'R1');
        if not TryOpenTable(TableRef, TableNo) then
            Error(PolicyErr, TableNo, 0, 'R1');
        if ForWrite then begin
            if not TableRef.WritePermission() then
                Error(PolicyErr, TableNo, 0, 'R1-write');
        end else
            if not TableRef.ReadPermission() then
                Error(PolicyErr, TableNo, 0, 'R1-read');
        TableRef.Close();
    end;

    /// <summary>Central Copy Table deny-list. Subscribers may add security tables; they cannot reopen built-in entries.</summary>
    procedure IsDeniedTarget(TableNo: Integer): Boolean
    var
        DeniedTables: List of [Integer];
    begin
        if IsOrchestratorTable(TableNo) then
            exit(true);
        // BC permission, identity and audit configuration; exact inventory from ruling 7699637436.
        DeniedTables.AddRange(91, 402, 403, 404, 9005, 9017, 9018, 9019, 9020, 9802,
            2000000004, 2000000005, 2000000053, 2000000107, 2000000120, 2000000121,
            2000000165, 2000000166, 2000000167, 2000000250, 2000000251, 2000000253, 2000000254);
        DeniedTables.AddRange(Database::"App Secret ori", Database::"User Setup ori", Database::"Bifrost Group ori");
        // Foundation internal tables are deliberately referenced by ID, without adding access grants.
        DeniedTables.Add(10077889); // Field Access ori
        DeniedTables.Add(10078381); // Field Access Line ori
        DeniedTables.Add(10077901); // Setup ori
        DeniedTables.Add(10078277); // Admin Gate ori
        DeniedTables.Add(10077900); // Force Access ori
        DeniedTables.Add(10077914); // License Access ori
        DeniedTables.Add(10078327); // Approved Session Source ori
        DeniedTables.Add(10078326); // Session Src Appr Gate ori
        DeniedTables.Add(10078329); // Session Src Appr Adm Gate ori
        DeniedTables.Add(10077913); // ChangeLog Guard Exception ori
        DeniedTables.Add(10077892); // Chat Gate ori
        DeniedTables.Add(10077895); // Approval Access ori
        DeniedTables.Add(10078338); // Webhook Access ori
        DeniedTables.Add(10077903); // FA Posting ori
        DeniedTables.Add(10077904); // G/L Posting ori
        DeniedTables.Add(10077905); // Item Posting ori
        DeniedTables.Add(10077906); // Job Posting ori
        DeniedTables.Add(10077907); // Resource Posting ori
        DeniedTables.Add(10077976); // Group Field Access ori
        DeniedTables.Add(10077977); // Group Message Type ori
        DeniedTables.Add(10078383); // Bifrost Caller ori
        DeniedTables.Add(10077887); // Delete Setup ori
        // Iceland gates: central inventory from Architect ruling 7733944114. IDs work without the app installed.
        DeniedTables.Add(10077135); // Umsja Gate ori
        DeniedTables.Add(10077137); // SMS Gate ori
        DeniedTables.Add(10077138); // SMS Foreign Gate ori
        DeniedTables.Add(10077144); // Umsja NatReg Gate ori
        DeniedTables.Add(10077145); // Umsja DeltaMonthly Gate ori
        DeniedTables.Add(10077360); // Iceland Ja Gate ori
        DeniedTables.Add(10077427); // Iceland Payroll Calc ori
        DeniedTables.Add(10077428); // Iceland Payroll Post ori
        DeniedTables.Add(10077429); // Iceland Payroll File ori
        DeniedTables.Add(10077430); // Iceland Payroll View ori
        // Treasury main: permission gates and the table storing the Landsbankinn bearer token.
        DeniedTables.Add(10035689); // Treasury Cert Gate ori
        DeniedTables.Add(10035751); // Lbi Cards Token ori
        DeniedTables.Add(10036200); // ExpCard Personal Gate ori
        DeniedTables.Add(10036201); // ExpCard Posting Gate ori
        DeniedTables.Add(10036370); // Treasury Payment Gate ori
        DeniedTables.Add(10036371); // Treasury Foreign Pay Gate ori
        DeniedTables.Add(10036372); // Treasury Claim Edit Gate ori
        DeniedTables.Add(10036373); // Treasury Claim Pmt Gate ori
        DeniedTables.Add(10036374); // Treasury Statement Gate ori
        DeniedTables.Add(10036375); // Treasury Bill Gate ori
        DeniedTables.Add(10036376); // Treasury Card Gate ori
        DeniedTables.Add(10036377); // Treasury Document Gate ori
        DeniedTables.Add(10036378); // Treasury Asset Gate ori
        DeniedTables.Add(10036379); // Treasury Admin Gate ori
        DeniedTables.Add(10036380); // Treasury Foreign Conf Gate ori
        DeniedTables.Add(10036381); // Treasury Reverse Gate ori
        DeniedTables.Add(10036383); // Card Charge Gate ori
        DeniedTables.Add(10036384); // Card Token Gate ori
        // ODBC write mapping: the write gate, the released mapping and its audit trail (ruling 7994613696).
        DeniedTables.Add(73741260); // ODBC write gate
        DeniedTables.Add(73741261); // ODBC Write Mapping
        DeniedTables.Add(73741262); // ODBC Write Mapping Field
        DeniedTables.Add(73741263); // ODBC Write Run
        DeniedTables.Add(73741264); // ODBC Write Batch
        DeniedTables.Add(73741265); // ODBC Write Batch Record
        // DocEx main stores secrets in Foundation; its setup and credential-ID tables remain writable.
        if DeniedTables.Contains(TableNo) then
            exit(true);
        Clear(DeniedTables);
        OnCollectDeniedCopyTargets(DeniedTables);
        exit(DeniedTables.Contains(TableNo));
    end;

    /// <summary>Other extensions append security tables to the central Copy Table deny-list.</summary>
    /// <param name="DeniedTables">Append table IDs; built-in denials are enforced independently.</param>
    [IntegrationEvent(false, false)]
    procedure OnCollectDeniedCopyTargets(var DeniedTables: List of [Integer])
    begin
    end;

    /// <summary>Classifies metadata and discards subscriber errors before they can escape into any output.</summary>
    procedure IsRestrictedMapping(Mapping: Record "Copy Table Mapping ori") Restricted: Boolean
    begin
        ClearLastError();
        if TryClassifyMapping(Mapping, Restricted) then
            exit(Restricted);
        RaiseWhenLocked();
        ClearLastError();
        RaiseClassificationFailed(Mapping.Code);
    end;

    [TryFunction]
    local procedure TryClassifyMapping(Mapping: Record "Copy Table Mapping ori"; var Restricted: Boolean)
    var
        Rule: Record "Copy Field Rule ori";
        Parent: Record "Copy Table Mapping ori";
        TempArgument: Record "Message Argument ori" temporary;
        DataExchField: Record "Data Exch. Field";
        RouteTarget: Record "Copy Mapping Route Target ori";
        RouteTargetMapping: Record "Copy Table Mapping ori";
        WritePolicy: Codeunit "Write Policy ori";
        SetupMode: Codeunit "Bifrost Setup Mode ori";
        RouteMgt: Codeunit "Copy Route Mgt ori";
        Target: RecordRef;
        MatchField: FieldRef;
        ParentTarget: RecordRef;
        ParentField: FieldRef;
        PrimaryKey: KeyRef;
        Index: Integer;
        Name: Text;
        LookupTableNos: List of [Integer];
        LookupTableNo: Integer;
    begin
        ClassificationTableNo := Mapping."Source Table ID";
        ClassificationFieldNo := 0;
        // Released probes relax writes in Setup Mode. Treat every mapping as foreground-only there.
        if SetupMode.IsActive() then begin
            Restricted := true;
            exit;
        end;
        // Evaluate every probe even after a restriction so a later failure still refuses the request.
        if TempArgument.IsTableReadRestrictedForDataRecords(Mapping."Source Table ID") then
            Restricted := true;
        ClassificationTableNo := Mapping."Destination Table ID";
        if WritePolicy.IsRecordsSetTableWriteRestricted(Mapping."Destination Table ID") then
            Restricted := true;
        Rule.SetRange("Mapping ID", Mapping.ID);
        if Rule.FindSet() then
            repeat
                ClassificationTableNo := Mapping."Source Table ID";
                ClassificationFieldNo := Rule."Source Field ID";
                if Rule."Source Field ID" <> 0 then
                    if IsDataExch(Mapping) then begin
                        // #353: a column number is never a field number; the source is the Value and Value BLOB fields of table 1221.
                        ClassificationFieldNo := DataExchField.FieldNo(Value);
                        if TempArgument.IsFieldReadRestricted(Mapping."Source Table ID", ClassificationFieldNo) then
                            Restricted := true;
                        ClassificationFieldNo := DataExchField.FieldNo("Value BLOB");
                        if TempArgument.IsFieldReadRestricted(Mapping."Source Table ID", ClassificationFieldNo) then
                            Restricted := true;
                    end else
                        if TempArgument.IsFieldReadRestricted(Mapping."Source Table ID", Rule."Source Field ID") then
                            Restricted := true;
                ClassificationTableNo := Mapping."Destination Table ID";
                ClassificationFieldNo := Rule."Destination Field ID";
                if TempArgument.IsFieldWriteRestricted(Mapping."Destination Table ID", Rule."Destination Field ID") then
                    Restricted := true;
                if Rule.Transform = Rule.Transform::ParentKey then begin
                    Parent.SetRange(Code, Rule."Argument 1");
                    Parent.SetRange(SystemModifiedBy, GetCallerUserSecurityId());
                    if Parent.FindFirst() then begin
                        ParentTarget.Open(Parent."Destination Table ID");
                        ParentField := ResolveField(ParentTarget, Rule."Argument 2");
                        if IsSensitive(ParentTarget.Number, ParentField.Number) then
                            Restricted := true;
                        ParentTarget.Close();
                    end;
                end;
            until Rule.Next() = 0;
        if Mapping."Match Strategy" = Mapping."Match Strategy"::Fields then begin
            Target.Open(Mapping."Destination Table ID");
            foreach Name in Mapping."Match Fields".Split(',') do begin
                MatchField := ResolveField(Target, Name.Trim());
                ClassificationTableNo := Target.Number;
                ClassificationFieldNo := MatchField.Number;
                if TempArgument.IsFieldWriteRestricted(Target.Number, MatchField.Number) then
                    Restricted := true;
            end;
            Target.Close();
        end;
        // #402: an inserting mapping writes the target primary key, so a default-closed key field is restricted too.
        if Mapping."Conflict Mode" <> Mapping."Conflict Mode"::ModifyOnly then begin
            Target.Open(Mapping."Destination Table ID");
            PrimaryKey := Target.KeyIndex(1);
            for Index := 1 to PrimaryKey.FieldCount() do begin
                ClassificationTableNo := Target.Number;
                ClassificationFieldNo := PrimaryKey.FieldIndex(Index).Number();
                if TempArgument.IsFieldWriteRestricted(Target.Number, ClassificationFieldNo) then
                    Restricted := true;
            end;
            Target.Close();
        end;
        // #410: a router takes the most restrictive class of its targets; lookup tables count, because a reported route reveals a lookup result.
        RouteTarget.SetRange("Router Mapping ID", Mapping.ID);
        if RouteTarget.FindSet() then
            repeat
                // A target with routes of its own never runs, so it is not followed: circular routes must not recurse.
                if not RouteMgt.HasRoutes(RouteTarget."Target Mapping ID") then
                    if RouteTargetMapping.Get(RouteTarget."Target Mapping ID") then
                        if IsRestrictedMapping(RouteTargetMapping) then
                            Restricted := true;
            until RouteTarget.Next() = 0;
        RouteMgt.LookupTables(Mapping.ID, LookupTableNos);
        foreach LookupTableNo in LookupTableNos do begin
            ClassificationTableNo := LookupTableNo;
            ClassificationFieldNo := 0;
            if TempArgument.IsTableReadRestrictedForDataRecords(LookupTableNo) then
                Restricted := true;
        end;
    end;

    /// <summary>Checks a run already classified as restricted at each mapping boundary.</summary>
    procedure CheckRestrictedRunContext(Background: Boolean)
    var
        SetupMode: Codeunit "Bifrost Setup Mode ori";
    begin
        if Background and SetupMode.IsActive() then
            CopyMsgCommon.RaiseCode('ForegroundOnly', '');
        if not SetupMode.IsActive() then
            CopyMsgCommon.RaiseCode('SetupModeRequired', SetupModeRequiredErr);
    end;

    /// <summary>Checks the required context before any source rows are read or written.</summary>
    procedure CheckCopyContext(Mapping: Record "Copy Table Mapping ori"; Background: Boolean)
    begin
        if IsDeniedTarget(Mapping."Destination Table ID") or IsOrchestratorTable(Mapping."Source Table ID") then
            CopyMsgCommon.RaiseCode('Policy', '');
        if not IsRestrictedMapping(Mapping) then
            exit;
        CheckRestrictedRunContext(Background);
    end;

    /// <summary>Identifies all Orchestrator configuration and execution tables, including reserved run tables.</summary>
    procedure IsOrchestratorTable(TableNo: Integer): Boolean
    begin
        exit(((TableNo >= 10035535) and (TableNo <= 10035634)) or
            (TableNo in [Database::"Playbook Confirm File ori", Database::"Playbook Wait ori"]));
    end;

    /// <summary>Identifies the run tables by published name, without requiring the sibling engine app objects.</summary>
    procedure IsRunTable(TableNo: Integer): Boolean
    var
        Obj: Record AllObjWithCaption;
    begin
        Obj.SetLoadFields("Object Name");
        if not Obj.Get(Obj."Object Type"::Table, TableNo) then
            exit(false);
        exit(Obj."Object Name" in ['Copy Table Run ori', 'Copy Table Run Issue ori', 'Copy Key Map ori']);
    end;

    /// <summary>
    /// #409: warns, without refusing, when rules of one mapping share a Sequence No. and at least one of them is validated by Copy Table during Run
    /// (the mapping's Validate Fields, overridden by the rule's Validate Field, never for AutoIncrement). One entry per (mapping, Sequence No.) group,
    /// sorted by Sequence No., fields by destination field number. Raises no error; an empty array means no warning.
    /// </summary>
    procedure GetSequenceWarnings(Mapping: Record "Copy Table Mapping ori"; var Warnings: JsonArray)
    var
        Rule: Record "Copy Field Rule ori";
        TempSequence: Record Integer temporary;
        Entry: JsonObject;
        FieldList: JsonArray;
        FieldEntry: JsonObject;
        FieldNames: Text;
        Validated: Boolean;
        Members: Integer;
    begin
        Rule.SetRange("Mapping ID", Mapping.ID);
        if Rule.FindSet() then
            repeat
                if not TempSequence.Get(Rule."Sequence No.") then begin
                    TempSequence.Number := Rule."Sequence No.";
                    TempSequence.Insert();
                end;
            until Rule.Next() = 0;
        if TempSequence.FindSet() then
            repeat
                Clear(FieldList);
                Clear(FieldNames);
                Members := 0;
                Validated := false;
                Rule.SetRange("Sequence No.", TempSequence.Number);
                if Rule.FindSet() then
                    repeat
                        Members += 1;
                        if IsRuleValidated(Mapping, Rule) then
                            Validated := true;
                        Clear(FieldEntry);
                        FieldEntry.Add('fieldNo', Rule."Destination Field ID");
                        FieldEntry.Add('caption', DestinationFieldCaption(Mapping."Destination Table ID", Rule."Destination Field ID"));
                        FieldList.Add(FieldEntry);
                        if FieldNames <> '' then
                            FieldNames += ', ';
                        FieldNames += Format(Rule."Destination Field ID") + ' ' + DestinationFieldCaption(Mapping."Destination Table ID", Rule."Destination Field ID");
                    until Rule.Next() = 0;
                if (Members > 1) and Validated then begin
                    Clear(Entry);
                    Entry.Add('mapping', Mapping.Code);
                    Entry.Add('sequenceNo', TempSequence.Number);
                    Entry.Add('fields', FieldList);
                    Entry.Add('message', StrSubstNo(SequenceWarningLbl, Mapping.Code, TempSequence.Number, FieldNames));
                    Warnings.Add(Entry);
                end;
            until TempSequence.Next() = 0;
    end;

    local procedure IsRuleValidated(Mapping: Record "Copy Table Mapping ori"; Rule: Record "Copy Field Rule ori") Validate: Boolean
    begin
        Validate := Mapping."Validate Fields";
        case Rule."Validate Field" of
            Rule."Validate Field"::Yes:
                Validate := true;
            Rule."Validate Field"::No:
                Validate := false;
        end;
        if Rule.Transform = Rule.Transform::AutoIncrement then
            Validate := false;
    end;

    local procedure DestinationFieldCaption(TableNo: Integer; FieldNo: Integer): Text
    var
        TableField: Record Field;
    begin
        if TableField.Get(TableNo, FieldNo) then
            exit(TableField."Field Caption");
        exit('');
    end;
    /// <summary>Validates the header, including filter fields and ownership of its tree.</summary>
    procedure ValidateHeader(var Mapping: Record "Copy Table Mapping ori")
    begin
        ValidateHeaderCore(Mapping, false);
    end;

    /// <summary>Rechecks the same configuration at execution without raising isolation for every mapping read in the transaction.</summary>
    internal procedure ValidateExecutionHeader(var Mapping: Record "Copy Table Mapping ori")
    begin
        ValidateHeaderCore(Mapping, true);
    end;

    local procedure ValidateHeaderCore(var Mapping: Record "Copy Table Mapping ori"; Executing: Boolean)
    var
        Rule: Record "Copy Field Rule ori";
    begin
        ValidateHeaderConfiguration(Mapping, Executing);
        Rule.SetRange("Mapping ID", Mapping.ID);
        if Rule.FindSet() then
            repeat
                ValidateRuleForHeader(Rule, Mapping);
            until Rule.Next() = 0;
    end;

    local procedure ValidateHeaderConfiguration(var Mapping: Record "Copy Table Mapping ori")
    begin
        ValidateHeaderConfiguration(Mapping, false);
    end;

    local procedure ValidateHeaderConfiguration(var Mapping: Record "Copy Table Mapping ori"; Executing: Boolean)
    begin
        CheckPostingConfiguration(Mapping);
        ValidateDataExchHeader(Mapping);
        CheckTable(Mapping."Source Table ID", false);
        CheckTable(Mapping."Destination Table ID", true);
        if (Mapping."Batch Size" < 1) or (Mapping."Batch Size" > 5000) then
            Error(PolicyErr, Database::"Copy Table Mapping ori", Mapping.FieldNo("Batch Size"), 'BatchSize');
        CheckCode(Mapping, Executing);
        ValidateMatchFields(Mapping);
        ValidateTree(Mapping);
        ValidateView(Mapping);
    end;

    /// <summary>Rechecks posting constraints at save and run time; neither defaults nor an atomic override may weaken them.</summary>
    internal procedure CheckPostingConfiguration(Mapping: Record "Copy Table Mapping ori")
    var
        Rule: Record "Copy Field Rule ori";
        TempPermission: Record "Expanded Permission" temporary;
        UserPermissions: Codeunit "User Permissions";
        PermissionType: Option "Table Data","Table",,"Report",,"Codeunit","XMLport",MenuSuite,"Page","Query","System";
    begin
        if not Mapping."Delete Source After Copy" then
            exit;
        if IsDataExch(Mapping) or not Mapping.Atomic or (Mapping."Source Table ID" = Mapping."Destination Table ID") or
            not Mapping."Validate Fields" or not Mapping."Run Insert Trigger" or not Mapping."Run Modify Trigger" or
            not (Mapping."Source Read Isolation" in [Mapping."Source Read Isolation"::Default, Mapping."Source Read Isolation"::UpdLock])
        then
            CopyMsgCommon.RaiseCode('DeleteSourceNotAllowed', '');
        Rule.SetRange("Mapping ID", Mapping.ID);
        Rule.SetRange("Validate Field", Rule."Validate Field"::No);
        if not Rule.IsEmpty() then
            CopyMsgCommon.RaiseCode('DeleteSourceNotAllowed', '');
        // Deleting a source is a write: apply the same protected-table deny list as target writes.
        CheckTable(Mapping."Source Table ID", true);
        PermissionType := PermissionType::"Table Data";
        TempPermission := UserPermissions.GetEffectivePermission(PermissionType, Mapping."Source Table ID");
        if TempPermission."Delete Permission" <> TempPermission."Delete Permission"::Yes then
            CopyMsgCommon.RaiseCode('Policy', '');
    end;

    /// <summary>
    /// #407: registers every distinct mapped source FlowField with SetAutoCalcFields and applies the saved FlowFilters on a source RecordRef,
    /// once before its first read and outside the row loop. Every path that opens its own source RecordRef goes through SetSourceIsolation.
    /// </summary>
    internal procedure PrepareSourceCalc(Mapping: Record "Copy Table Mapping ori"; var Source: RecordRef)
    var
        FieldNumber: Integer;
    begin
        if (Source.Number = 0) or (Source.Number <> Mapping."Source Table ID") or IsDataExch(Mapping) then
            exit;
        foreach FieldNumber in CalculatedSourceFields(Mapping, Source.Number) do
            Source.SetAutoCalcFields(FieldNumber);
        ApplyFlowFilters(Mapping, Source);
    end;

    /// <summary>Distinct non-blob FlowFields used as a source by the rules of the mapping, in field number order.</summary>
    internal procedure CalculatedSourceFields(Mapping: Record "Copy Table Mapping ori"; SourceTableNo: Integer) Numbers: List of [Integer]
    var
        Rule: Record "Copy Field Rule ori";
        Probe: RecordRef;
        SourceField: FieldRef;
    begin
        if IsDataExch(Mapping) or (SourceTableNo = 0) then
            exit;
        Rule.SetRange("Mapping ID", Mapping.ID);
        Rule.SetFilter("Source Field ID", '>0');
        Rule.SetCurrentKey("Mapping ID", "Destination Field ID");
        if Rule.IsEmpty() then
            exit;
        Probe.Open(SourceTableNo);
        if Rule.FindSet() then
            repeat
                if Probe.FieldExist(Rule."Source Field ID") then begin
                    SourceField := Probe.Field(Rule."Source Field ID");
                    if (SourceField.Class = FieldClass::FlowField) and (SourceField.Type <> FieldType::Blob) and not Numbers.Contains(Rule."Source Field ID") then
                        Numbers.Add(Rule."Source Field ID");
                end;
            until Rule.Next() = 0;
        Probe.Close();
    end;

    local procedure ApplyFlowFilters(Mapping: Record "Copy Table Mapping ori"; var Source: RecordRef)
    var
        FilterHelper: Codeunit "Request Page Parameters Helper";
        TempBlob: Codeunit "Temp Blob";
        Saved: RecordRef;
        Index: Integer;
    begin
        Mapping.CalcFields("Source Table Filter");
        if not Mapping."Source Table Filter".HasValue() then
            exit;
        Saved.Open(Source.Number);
        TempBlob.FromRecord(Mapping, Mapping.FieldNo("Source Table Filter"));
        if FilterHelper.ConvertParametersToFilters(Saved, TempBlob) then
            // Only the FlowFilters travel, one field at a time: the source keeps its own row filters (the atomic count and the run depend on them).
            for Index := 1 to Saved.FieldCount() do
                if Saved.FieldIndex(Index).Class = FieldClass::FlowFilter then
                    if Saved.FieldIndex(Index).GetFilter() <> '' then
                        Source.Field(Saved.FieldIndex(Index).Number).SetFilter(Saved.FieldIndex(Index).GetFilter());
        Saved.Close();
    end;

    /// <summary>Saved FlowFilters of the mapping as readable text (empty when none), for the mapping check.</summary>
    internal procedure FlowFilterText(Mapping: Record "Copy Table Mapping ori") Result: Text
    var
        FilterHelper: Codeunit "Request Page Parameters Helper";
        TempBlob: Codeunit "Temp Blob";
        Saved: RecordRef;
        Field: FieldRef;
        Index: Integer;
    begin
        if IsDataExch(Mapping) or (Mapping."Source Table ID" = 0) then
            exit;
        Mapping.CalcFields("Source Table Filter");
        if not Mapping."Source Table Filter".HasValue() then
            exit;
        Saved.Open(Mapping."Source Table ID");
        TempBlob.FromRecord(Mapping, Mapping.FieldNo("Source Table Filter"));
        if FilterHelper.ConvertParametersToFilters(Saved, TempBlob) then
            for Index := 1 to Saved.FieldCount() do begin
                Field := Saved.FieldIndex(Index);
                if (Field.Class = FieldClass::FlowFilter) and (Field.GetFilter() <> '') then begin
                    if Result <> '' then
                        Result += ', ';
                    Result += Field.Name() + ': ' + Field.GetFilter();
                end;
            end;
        Saved.Close();
    end;

    /// <summary>Applies the chosen isolation to source reads; Preview always uses a non-locking committed read.</summary>
    internal procedure SetSourceIsolation(Mapping: Record "Copy Table Mapping ori"; var Source: RecordRef; Preview: Boolean)
    begin
        PrepareSourceCalc(Mapping, Source);
        Source.ReadIsolation := IsolationLevel::ReadCommitted;
        if Preview then
            exit;
        case Mapping."Source Read Isolation" of
            Mapping."Source Read Isolation"::Default:
                if Mapping."Delete Source After Copy" then
                    Source.ReadIsolation := IsolationLevel::UpdLock;
            Mapping."Source Read Isolation"::ReadCommitted:
                Source.ReadIsolation := IsolationLevel::ReadCommitted;
            Mapping."Source Read Isolation"::RepeatableRead:
                Source.ReadIsolation := IsolationLevel::RepeatableRead;
            Mapping."Source Read Isolation"::UpdLock:
                Source.ReadIsolation := IsolationLevel::UpdLock;
        end;
    end;

    internal procedure IsDataExch(Mapping: Record "Copy Table Mapping ori"): Boolean
    begin
        exit(Mapping."Source Kind" = Mapping."Source Kind"::"Data Exchange Line");
    end;

    /// <summary>#353: kind, then definition code, then line definition code; a changed kind or code needs the rules deleted first.</summary>
    local procedure ValidateDataExchHeader(var Mapping: Record "Copy Table Mapping ori")
    var
        DataExchDef: Record "Data Exch. Def";
        LineDef: Record "Data Exch. Line Def";
    begin
        if not IsDataExch(Mapping) then begin
            if (Mapping."Data Exch. Def Code" <> '') or (Mapping."Data Exch. Line Def Code" <> '') then
                Error(DataExchSetupErr);
            exit;
        end;
        if Mapping."Source Table ID" <> Database::"Data Exch. Field" then
            Error(DataExchSetupErr);
        if (Mapping."Data Exch. Def Code" = '') or not DataExchDef.Get(Mapping."Data Exch. Def Code") then
            Error(DataExchSetupErr);
        if (Mapping."Data Exch. Line Def Code" = '') or not LineDef.Get(Mapping."Data Exch. Def Code", Mapping."Data Exch. Line Def Code") then
            Error(DataExchSetupErr);
        if (Mapping."Source Table View" <> '') or (FilterText(Mapping) <> '') then
            Error(DataExchSetupErr);
        if Mapping."Match Strategy" = Mapping."Match Strategy"::KeyMap then
            Error(DataExchKeyMapErr);
    end;

    procedure CheckSourceChange(Mapping: Record "Copy Table Mapping ori"; Previous: Record "Copy Table Mapping ori")
    var
        Rule: Record "Copy Field Rule ori";
    begin
        if (Mapping."Source Kind" = Previous."Source Kind") and (Mapping."Data Exch. Def Code" = Previous."Data Exch. Def Code") and
           (Mapping."Data Exch. Line Def Code" = Previous."Data Exch. Line Def Code")
        then
            exit;
        Rule.SetRange("Mapping ID", Mapping.ID);
        if not Rule.IsEmpty() then
            Error(SourceChangeErr);
    end;

    /// <summary>Returns the buffer field that stands for a Data Exchange column; the column must exist in the line definition.</summary>
    local procedure DataExchSourceField(Mapping: Record "Copy Table Mapping ori"; Rule: Record "Copy Field Rule ori"; TargetField: FieldRef; var Buffer: RecordRef): FieldRef
    var
        ColumnDef: Record "Data Exch. Column Def";
    begin
        if not ColumnDef.Get(Mapping."Data Exch. Def Code", Mapping."Data Exch. Line Def Code", Rule."Source Field ID") then
            Error(DataExchColumnErr, Rule."Source Field ID", Mapping."Data Exch. Line Def Code");
        Buffer.Open(Database::"Copy Column Buffer ori", true);
        if TargetField.Type = FieldType::Blob then
            exit(Buffer.Field(3));
        exit(Buffer.Field(2));
    end;

    /// <summary>Preserves released blank codes and refuses duplicate nonblank codes.</summary>
    procedure CheckCode(Mapping: Record "Copy Table Mapping ori")
    begin
        CheckCode(Mapping, false);
    end;

    local procedure CheckCode(Mapping: Record "Copy Table Mapping ori"; Executing: Boolean)
    var
        Other: Record "Copy Table Mapping ori";
    begin
        // Released page mappings have blank codes. Preserve them; serialize uniqueness checks for named mappings.
        if Mapping.Code <> '' then begin
            if Executing then
                Other.ReadIsolation := IsolationLevel::ReadCommitted
            else
                Other.LockTable();
            Other.SetCurrentKey(Code);
            Other.SetRange(Code, Mapping.Code);
            if Executing then begin
                // Read only the matching code range. An empty query with an ID exclusion can scan
                // the clustered index and meet an unrelated mapping's uncommitted write.
                Other.SetLoadFields(ID);
                if Other.FindSet() then
                    repeat
                        if Other.ID <> Mapping.ID then
                            Error(DuplicateCodeErr);
                    until Other.Next() = 0;
            end else begin
                Other.SetFilter(ID, '<>%1', Mapping.ID);
                if not Other.IsEmpty() then
                    Error(DuplicateCodeErr);
            end;
        end;
    end;

    local procedure ValidateMatchFields(Mapping: Record "Copy Table Mapping ori")
    var
        Target: RecordRef;
        MatchField: FieldRef;
        Name: Text;
        Fields: List of [Text];
    begin
        if Mapping."Match Strategy" <> Mapping."Match Strategy"::Fields then
            exit;
        if Mapping."Match Fields" = '' then
            Error(PolicyErr, Mapping."Destination Table ID", 0, 'MatchFields');
        Target.Open(Mapping."Destination Table ID");
        Fields := Mapping."Match Fields".Split(',');
        foreach Name in Fields do begin
            MatchField := ResolveField(Target, Name.Trim());
            if not MatchField.Active() or (MatchField.Class <> FieldClass::Normal) then
                Error(PolicyErr, Target.Number, MatchField.Number, 'MatchFields');
        end;
        Target.Close();
    end;

    local procedure ResolveField(TableRef: RecordRef; Name: Text): FieldRef
    var
        Candidate: FieldRef;
        Number: Integer;
        Index: Integer;
    begin
        if Evaluate(Number, Name, 9) then
            if TableRef.FieldExist(Number) then
                exit(TableRef.Field(Number));
        for Index := 1 to TableRef.FieldCount do begin
            Candidate := TableRef.FieldIndex(Index);
            if LowerCase(Candidate.Name) = LowerCase(Name) then
                exit(Candidate);
        end;
        Error(PolicyErr, TableRef.Number, 0, 'FieldReference');
    end;

    local procedure ValidateTree(Mapping: Record "Copy Table Mapping ori")
    var
        Parent: Record "Copy Table Mapping ori";
        Child: Record "Copy Table Mapping ori";
        Seen: List of [Integer];
        ParentTable: Integer;
    begin
        Parent.SetLoadFields("Source Table ID", "Parent Source Table ID", SystemModifiedBy);
        Parent.ReadIsolation := IsolationLevel::ReadCommitted;
        Parent.SetCurrentKey("Source Table ID");
        ParentTable := Mapping."Parent Source Table ID";
        Seen.Add(Mapping."Source Table ID");
        while ParentTable <> 0 do begin
            if Seen.Contains(ParentTable) then
                Error(CycleErr);
            Seen.Add(ParentTable);
            Parent.SetRange("Source Table ID", ParentTable);
            Parent.SetRange(SystemModifiedBy, GetCallerUserSecurityId());
            if not Parent.FindFirst() then
                Error(NotFoundErr);
            if Parent.Count() <> 1 then
                Error(CycleErr);
            ParentTable := Parent."Parent Source Table ID";
        end;
        Child.ReadIsolation := IsolationLevel::ReadCommitted;
        Child.SetCurrentKey("Parent Source Table ID", "Source Table ID");
        Child.SetLoadFields(ID, SystemModifiedBy);
        Child.SetRange("Parent Source Table ID", Mapping."Source Table ID");
        if Child.FindSet() then
            repeat
                if (Child.ID <> Mapping.ID) and (Child.SystemModifiedBy <> GetCallerUserSecurityId()) then
                    Error(NotFoundErr);
            until Child.Next() = 0;
    end;

    local procedure ValidateView(var Mapping: Record "Copy Table Mapping ori")
    var
        TempArgument: Record "Message Argument ori" temporary;
        FilterHelper: Codeunit "Request Page Parameters Helper";
        TempBlob: Codeunit "Temp Blob";
        Source: RecordRef;
        SourceField: FieldRef;
        Request: JsonObject;
        Index: Integer;
    begin
        if IsDataExch(Mapping) then
            exit;
        Source.Open(Mapping."Source Table ID");
        if Mapping."Source Table View" <> '' then begin
            Request.Add('tableView', Mapping."Source Table View");
            if not TempArgument.ApplyTableView(Request, Source) then
                Error(FilterErr, Source.Number);
            Mapping.SetViewAsFilter(Mapping."Source Table View");
        end else begin
            // #407: a filter just replaced in memory (SetViewAsFilter) is validated and saved as is; only an unloaded blob is read from the table.
            if not Mapping."Source Table Filter".HasValue() then
                Mapping.CalcFields("Source Table Filter");
            if Mapping."Source Table Filter".HasValue() then begin
                TempBlob.FromRecord(Mapping, Mapping.FieldNo("Source Table Filter"));
                if not FilterHelper.ConvertParametersToFilters(Source, TempBlob) then
                    Error(FilterErr, Source.Number);
            end;
        end;
        for Index := 1 to Source.FieldCount do begin
            SourceField := Source.FieldIndex(Index);
            if SourceField.GetFilter() <> '' then
                if IsSensitive(Source.Number, SourceField.Number) or IsSensitiveField(Source.Number, SourceField.Number) then
                    Error(FilterErr, Source.Number);
        end;
        Source.Close();
    end;

    /// <summary>Compares configuration only; system stamps, Version and tree maintenance do not invalidate previews. #496: neither do Blocked, which the engine reads itself before each batch, and Description.</summary>
    procedure ConfigurationChanged(Mapping: Record "Copy Table Mapping ori"; Previous: Record "Copy Table Mapping ori"): Boolean
    begin
        exit((Mapping.Code <> Previous.Code) or (Mapping."Source Table ID" <> Previous."Source Table ID") or
            (Mapping."Destination Table ID" <> Previous."Destination Table ID") or
            (Mapping."Source Table View" <> Previous."Source Table View") or
            (Mapping."Source Kind" <> Previous."Source Kind") or (Mapping."Data Exch. Def Code" <> Previous."Data Exch. Def Code") or
            (Mapping."Data Exch. Line Def Code" <> Previous."Data Exch. Line Def Code") or
            (FilterText(Mapping) <> FilterText(Previous)) or
            (Mapping."Parent Source Table ID" <> Previous."Parent Source Table ID") or
            (Mapping."Data Template Code" <> Previous."Data Template Code") or (Mapping."Manual Copy" <> Previous."Manual Copy") or
            (Mapping."Copy Method" <> Previous."Copy Method") or (Mapping."Match Strategy" <> Previous."Match Strategy") or
            (Mapping."Match Fields" <> Previous."Match Fields") or (Mapping."Conflict Mode" <> Previous."Conflict Mode") or
            (Mapping."On Error" <> Previous."On Error") or (Mapping."Batch Size" <> Previous."Batch Size") or
            (Mapping."Validate Fields" <> Previous."Validate Fields") or
            (Mapping."Run Insert Trigger" <> Previous."Run Insert Trigger") or
            (Mapping.Atomic <> Previous.Atomic) or
            (Mapping."Delete Source After Copy" <> Previous."Delete Source After Copy") or
            (Mapping."Source Read Isolation" <> Previous."Source Read Isolation") or
            (Mapping."Run Modify Trigger" <> Previous."Run Modify Trigger"));
    end;

    local procedure FilterText(Mapping: Record "Copy Table Mapping ori") Result: Text
    begin
        // A pending in-memory replacement is compared as is. #496: a stored blob that is not loaded can answer HasValue with true and
        // still read as empty, so an empty text is always read again from the table.
        Result := ReadFilter(Mapping);
        if Result <> '' then
            exit;
        Mapping.CalcFields("Source Table Filter");
        Result := ReadFilter(Mapping);
    end;

    local procedure ReadFilter(var Mapping: Record "Copy Table Mapping ori") Result: Text
    var
        FilterStream: InStream;
    begin
        if not Mapping."Source Table Filter".HasValue() then
            exit;
        Mapping."Source Table Filter".CreateInStream(FilterStream);
        FilterStream.ReadText(Result);
    end;

    /// <summary>Validates a rule read-only against its owned header; child triggers acquire the owner lock before writing.</summary>
    procedure ValidateRuleRecord(Rule: Record "Copy Field Rule ori")
    var
        Mapping: Record "Copy Table Mapping ori";
    begin
        if not Mapping.Get(Rule."Mapping ID") then
            Error(NotFoundErr);
        if Mapping.SystemModifiedBy <> GetCallerUserSecurityId() then
            Error(NotFoundErr);
        CheckTable(Mapping."Source Table ID", false);
        CheckTable(Mapping."Destination Table ID", true);
        ValidateRuleForHeader(Rule, Mapping);
    end;

    local procedure ValidateRuleForHeader(Rule: Record "Copy Field Rule ori"; Mapping: Record "Copy Table Mapping ori")
    var
        Source: RecordRef;
        Target: RecordRef;
        Buffer: RecordRef;
        SourceField: FieldRef;
        TargetField: FieldRef;
    begin
        if Mapping."Delete Source After Copy" and (Rule."Validate Field" = Rule."Validate Field"::No) then
            CopyMsgCommon.RaiseCode('DeleteSourceNotAllowed', '');
        Source.Open(Mapping."Source Table ID");
        Target.Open(Mapping."Destination Table ID");
        if not Target.FieldExist(Rule."Destination Field ID") then
            Error(RuleErr, Target.Number, Rule."Destination Field ID", Rule.Transform.AsInteger());
        TargetField := Target.Field(Rule."Destination Field ID");
        if Rule."Value Source" = Rule."Value Source"::Parameter then begin
            if not Parameters.IsIdentifier(Rule."Parameter Name") or (Rule."Source Field ID" <> 0) then
                CopyMsgCommon.RaiseCode('ParameterUnknown', Rule."Parameter Name");
            SourceField := Parameters.MetadataField(Rule, TargetField, Buffer);
        end else
        if Rule."Source Field ID" <> 0 then
            if IsDataExch(Mapping) then begin
                if Rule.Transform = Rule.Transform::ParentKey then
                    Error(DataExchParentErr);
                SourceField := DataExchSourceField(Mapping, Rule, TargetField, Buffer);
            end else begin
                if not Source.FieldExist(Rule."Source Field ID") then
                    Error(RuleErr, Source.Number, Rule."Source Field ID", Rule.Transform.AsInteger());
                SourceField := Source.Field(Rule."Source Field ID");
                if not (Rule.Transform in [Rule.Transform::Copy, Rule.Transform::Substring, Rule.Transform::Trim]) then
                    if IsSensitiveField(Source.Number, Rule."Source Field ID") then
                        Error(PolicyErr, Source.Number, Rule."Source Field ID", 'Z5');
            end;
        DataExchSource := IsDataExch(Mapping);
        ValidateRule(Rule, SourceField, TargetField);
        DataExchSource := false;
        if Buffer.Number <> 0 then
            Buffer.Close();
        Source.Close();
        Target.Close();
    end;

    /// <summary>Validates policy, type, length and transform arguments from metadata; never serializes a row value.</summary>
    procedure ValidateRule(Rule: Record "Copy Field Rule ori"; SourceField: FieldRef; TargetField: FieldRef)
    var
        ValueMap: Record "Copy Value Map ori";
        TransformationRule: Record "Transformation Rule";
        Target: RecordRef;
        Start: Integer;
        Length: Integer;
    begin
        Target := TargetField.Record();
        ValidateRulePolicy(Rule, SourceField, TargetField);
        if (Rule."Source Field ID" = 0) and (Rule."Value Source" <> Rule."Value Source"::Parameter) and
            not (Rule.Transform in [Rule.Transform::Constant, Rule.Transform::GenerateGuid, Rule.Transform::AutoIncrement,
                Rule.Transform::ParentKey, Rule.Transform::CurrentDateTime, Rule.Transform::CompanyName])
        then
            Error(RuleErr, Target.Number, TargetField.Number, Rule.Transform.AsInteger());
        if Rule."Require Related" and (TargetField.Relation() = 0) then
            Error(RuleErr, Target.Number, TargetField.Number, Rule.Transform.AsInteger());
        case Rule.Transform of
            Rule.Transform::Copy, Rule.Transform::Trim:
                begin
                    if not CompatibleTypes(SourceField, TargetField) then
                        Error(RuleErr, Target.Number, TargetField.Number, Rule.Transform.AsInteger());
                    if IsText(SourceField) and not DataExchSource and (Rule."Value Source" <> Rule."Value Source"::Parameter) and (SourceField.Length > TargetField.Length) then
                        Error(RuleErr, Target.Number, TargetField.Number, Rule.Transform.AsInteger());
                    if (Rule.Transform = Rule.Transform::Trim) and not IsText(SourceField) then
                        Error(RuleErr, Target.Number, TargetField.Number, Rule.Transform.AsInteger());
                end;
            Rule.Transform::Substring:
                begin
                    if not IsText(SourceField) or not IsText(TargetField) or
                        not Evaluate(Start, Rule."Argument 1", 9) or not Evaluate(Length, Rule."Argument 2", 9)
                    then
                        Error(RuleErr, Target.Number, TargetField.Number, Rule.Transform.AsInteger());
                    if (Start < 1) or (Length < 1) or (Length > TargetField.Length) or (not DataExchSource and (Start > SourceField.Length)) then
                        Error(RuleErr, Target.Number, TargetField.Number, Rule.Transform.AsInteger());
                end;
            Rule.Transform::Constant:
                if not FitsLiteral(Rule."Argument 1", TargetField) then
                    Error(RuleErr, Target.Number, TargetField.Number, Rule.Transform.AsInteger());
            Rule.Transform::BCRule:
                if not IsScalar(SourceField) or not IsScalar(TargetField) or not TransformationRule.Get(Rule."BC Transformation Rule") then
                    Error(RuleErr, Target.Number, TargetField.Number, Rule.Transform.AsInteger());
            Rule.Transform::Replace, Rule.Transform::RegexReplace, Rule.Transform::Template:
                begin
                    if not IsText(SourceField) or not IsText(TargetField) or (Rule."Argument 1" = '') then
                        Error(RuleErr, Target.Number, TargetField.Number, Rule.Transform.AsInteger());
                    if Rule.Transform = Rule.Transform::RegexReplace then
                        if not TryValidateRegex(Rule."Argument 1") then begin
                            ClearLastError();
                            Error(RuleErr, Target.Number, TargetField.Number, Rule.Transform.AsInteger());
                        end;
                end;
            Rule.Transform::ValueMap:
                begin
                    if not ValueMap.Get(Rule."Mapping ID", Rule."Value Map Code") then
                        Error(RuleErr, Target.Number, TargetField.Number, Rule.Transform.AsInteger());
                    ValidateMapValues(ValueMap, TargetField, Rule.Transform.AsInteger());
                end;
            Rule.Transform::EnumByName:
                if (TargetField.Type <> FieldType::Option) or
                    not (IsText(SourceField) or (SourceField.Type = FieldType::Option))
                then
                    Error(RuleErr, Target.Number, TargetField.Number, Rule.Transform.AsInteger());
            Rule.Transform::EnumByOrdinal:
                if (TargetField.Type <> FieldType::Option) or
                    not (SourceField.Type in [FieldType::Integer, FieldType::Option])
                then
                    Error(RuleErr, Target.Number, TargetField.Number, Rule.Transform.AsInteger());
            Rule.Transform::DateFormat:
                if not (SourceField.Type in [FieldType::Date, FieldType::DateTime]) or not IsText(TargetField) then
                    Error(RuleErr, Target.Number, TargetField.Number, Rule.Transform.AsInteger());
            Rule.Transform::Negate:
                if not (SourceField.Type in [FieldType::Integer, FieldType::BigInteger, FieldType::Decimal]) or
                    not CompatibleTypes(SourceField, TargetField)
                then
                    Error(RuleErr, Target.Number, TargetField.Number, Rule.Transform.AsInteger());
            Rule.Transform::GenerateGuid:
                if TargetField.Type <> FieldType::Guid then
                    Error(RuleErr, Target.Number, TargetField.Number, Rule.Transform.AsInteger());
            Rule.Transform::AutoIncrement:
                if not (TargetField.Type in [FieldType::Integer, FieldType::BigInteger]) then
                    Error(RuleErr, Target.Number, TargetField.Number, Rule.Transform.AsInteger());
            Rule.Transform::ParentKey:
                ValidateParentKey(Rule, TargetField);
            Rule.Transform::CurrentDateTime:
                if TargetField.Type <> FieldType::DateTime then
                    Error(RuleErr, Target.Number, TargetField.Number, Rule.Transform.AsInteger());
            Rule.Transform::CompanyName:
                if not IsText(TargetField) or (TargetField.Length < StrLen(CompanyName())) then
                    Error(RuleErr, Target.Number, TargetField.Number, Rule.Transform.AsInteger());
            Rule.Transform::Parse:
                ValidateParse(Rule, SourceField, TargetField);
            else
                Error(RuleErr, Target.Number, TargetField.Number, Rule.Transform.AsInteger());
        end;
    end;

    /// <summary>Raises only labelled classification metadata, never an owning-app error or row value.</summary>
    internal procedure RaiseClassificationFailed(MappingCode: Code[20])
    begin
        ClassificationFailed := true;
        Error(ClassificationFailedErr, MappingCode, ClassificationTableNo, ClassificationFieldNo);
    end;

    /// <summary>#498: a deadlock or lock timeout inside a protection check is a lock, not a failed check. The copy is still refused.</summary>
    local procedure RaiseWhenLocked()
    begin
        if not CopyMsgCommon.IsLockCode(GetLastErrorCode()) then
            exit;
        ClassificationLocked := true;
        ClearLastError();
        CopyMsgCommon.RaiseCode('RecordLocked', '');
    end;

    /// <summary>#498: true when a protection check of the last scope was stopped by a lock.</summary>
    internal procedure WasClassificationLocked(): Boolean
    begin
        exit(ClassificationLocked);
    end;

    /// <summary>Reports a caught classification failure across the isolated engine boundary.</summary>
    internal procedure WasClassificationFailed(): Boolean
    begin
        exit(ClassificationFailed);
    end;

    /// <summary>True when the last policy refusal on this instance was a sensitive-to-open copy (#285 ClassificationDowngrade).</summary>
    internal procedure WasClassificationDowngrade(): Boolean
    begin
        exit(ClassificationRaised);
    end;

    internal procedure ResetClassificationDowngrade()
    begin
        ClassificationRaised := false;
        ClassificationFailed := false;
        ClassificationLocked := false;
    end;

    local procedure ValidateRulePolicy(Rule: Record "Copy Field Rule ori"; SourceField: FieldRef; TargetField: FieldRef)
    var
        Source: RecordRef;
        Target: RecordRef;
    begin
        Target := TargetField.Record();
        if (TargetField.Class <> FieldClass::Normal) or not TargetField.Active() then
            Error(PolicyErr, Target.Number, TargetField.Number, 'R1-field');
        if Rule."Source Field ID" <> 0 then begin
            Source := SourceField.Record();
            // #407: a FlowField is a valid source (calculated through SetAutoCalcFields); the destination stays normal only.
            if not SourceField.Active() or not (SourceField.Class in [FieldClass::Normal, FieldClass::FlowField]) then
                Error(PolicyErr, Source.Number, SourceField.Number, 'R1-field');
        end;
    end;

    /// <summary>Checks available field metadata during staged field validation without requiring later transform arguments.</summary>
    internal procedure ValidateRuleFields(Rule: Record "Copy Field Rule ori")
    var
        Mapping: Record "Copy Table Mapping ori";
        Source: RecordRef;
        Target: RecordRef;
        Buffer: RecordRef;
        SourceField: FieldRef;
        TargetField: FieldRef;
    begin
        GetOwnedHeader(Rule."Mapping ID", Mapping);
        CheckTable(Mapping."Source Table ID", false);
        CheckTable(Mapping."Destination Table ID", true);
        Source.Open(Mapping."Source Table ID");
        Target.Open(Mapping."Destination Table ID");
        if not Target.FieldExist(Rule."Destination Field ID") then
            Error(RuleErr, Target.Number, Rule."Destination Field ID", Rule.Transform.AsInteger());
        TargetField := Target.Field(Rule."Destination Field ID");
        if Rule."Value Source" = Rule."Value Source"::Parameter then begin
            if not Parameters.IsIdentifier(Rule."Parameter Name") or (Rule."Source Field ID" <> 0) then
                CopyMsgCommon.RaiseCode('ParameterUnknown', Rule."Parameter Name");
            SourceField := Parameters.MetadataField(Rule, TargetField, Buffer);
        end else
        if Rule."Source Field ID" <> 0 then
            if IsDataExch(Mapping) then begin
                if Rule.Transform = Rule.Transform::ParentKey then
                    Error(DataExchParentErr);
                SourceField := DataExchSourceField(Mapping, Rule, TargetField, Buffer);
            end else begin
                if not Source.FieldExist(Rule."Source Field ID") then
                    Error(RuleErr, Source.Number, Rule."Source Field ID", Rule.Transform.AsInteger());
                SourceField := Source.Field(Rule."Source Field ID");
            end;
        ValidateRulePolicy(Rule, SourceField, TargetField);
        if Buffer.Number <> 0 then
            Buffer.Close();
        Source.Close();
        Target.Close();
    end;

    local procedure ValidateParentKey(Rule: Record "Copy Field Rule ori"; TargetField: FieldRef)
    var
        Parent: Record "Copy Table Mapping ori";
        Child: Record "Copy Table Mapping ori";
        DataExchDef: Record "Data Exch. Def";
        ParentTable: RecordRef;
        ParentField: FieldRef;
    begin
        if (Rule."Argument 1" = '') or (Rule."Argument 2" = '') then
            Error(PolicyErr, Database::"Copy Field Rule ori", Rule."Destination Field ID", 'ParentKey');
        Parent.ReadIsolation := IsolationLevel::ReadCommitted;
        Parent.SetCurrentKey(Code);
        Child.ReadIsolation := IsolationLevel::ReadCommitted;
        Parent.SetRange(Code, Rule."Argument 1");
        Parent.SetRange(SystemModifiedBy, GetCallerUserSecurityId());
        if not Parent.FindFirst() then
            Error(NotFoundErr);
        if Parent.ID = Rule."Mapping ID" then
            Error(CycleErr);
        if Child.Get(Rule."Mapping ID") then
            if IsDataExch(Child) or IsDataExch(Parent) then
                if not (IsDataExch(Child) and IsDataExch(Parent)) or (Rule."Source Field ID" <> 0) or
                   (Child."Data Exch. Def Code" <> Parent."Data Exch. Def Code") or
                   (Child."Data Exch. Line Def Code" = Parent."Data Exch. Line Def Code") or
                   not DataExchDef.Get(Child."Data Exch. Def Code") or (DataExchDef."File Type" <> DataExchDef."File Type"::Xml)
                then
                    Error(DataExchParentErr);
        CheckTable(Parent."Source Table ID", false);
        CheckTable(Parent."Destination Table ID", true);
        ParentTable.Open(Parent."Destination Table ID");
        ParentField := ResolveField(ParentTable, Rule."Argument 2");
        if not ParentField.Active() or (ParentField.Class <> FieldClass::Normal) then
            Error(PolicyErr, ParentTable.Number, ParentField.Number, 'ParentKey');
        if not CompatibleTypes(ParentField, TargetField) then
            Error(PolicyErr, ParentTable.Number, ParentField.Number, 'ParentKey');
        if IsText(ParentField) and (ParentField.Length > TargetField.Length) then
            Error(PolicyErr, ParentTable.Number, ParentField.Number, 'ParentKey');
        ParentTable.Close();
    end;

    [TryFunction]
    local procedure TryValidateRegex(Pattern: Text)
    var
        Regex: Codeunit Regex;
    begin
        Regex.IsMatch('', Pattern);
    end;

    local procedure ValidateMapValues(ValueMap: Record "Copy Value Map ori"; TargetField: FieldRef; TransformNo: Integer)
    var
        Entry: Record "Copy Value Map Entry ori";
        Target: RecordRef;
    begin
        Target := TargetField.Record();
        if (ValueMap."Default Behaviour" = ValueMap."Default Behaviour"::Constant) and
            not FitsLiteral(ValueMap."Default Value", TargetField)
        then
            Error(RuleErr, Target.Number, TargetField.Number, TransformNo);
        Entry.SetLoadFields("Mapping ID", Code, "To");
        Entry.SetRange("Mapping ID", ValueMap."Mapping ID");
        Entry.SetRange(Code, ValueMap.Code);
        if Entry.FindSet() then
            repeat
                if not FitsLiteral(Entry."To", TargetField) then
                    Error(RuleErr, Target.Number, TargetField.Number, TransformNo);
            until Entry.Next() = 0;
    end;

    local procedure ValidateMapConsumers(MappingId: Guid; MapCode: Code[20]; Value: Text)
    var
        Mapping: Record "Copy Table Mapping ori";
        Rule: Record "Copy Field Rule ori";
        Target: RecordRef;
        TargetField: FieldRef;
    begin
        GetOwnedHeader(MappingId, Mapping);
        CheckTable(Mapping."Source Table ID", false);
        CheckTable(Mapping."Destination Table ID", true);
        Target.Open(Mapping."Destination Table ID");
        Rule.SetRange("Mapping ID", MappingId);
        Rule.SetRange(Transform, Rule.Transform::ValueMap);
        Rule.SetRange("Value Map Code", MapCode);
        if Rule.FindSet() then
            repeat
                TargetField := Target.Field(Rule."Destination Field ID");
                if not FitsLiteral(Value, TargetField) then
                    Error(RuleErr, Target.Number, TargetField.Number, Rule.Transform.AsInteger());
            until Rule.Next() = 0;
        Target.Close();
    end;

    /// <summary>Checks a value map without permitting an ownership change.</summary>
    internal procedure ValidateValueMap(ValueMap: Record "Copy Value Map ori")
    begin
        CheckOwner(ValueMap."Mapping ID");
        if ValueMap.Code = '' then
            Error(PolicyErr, Database::"Copy Value Map ori", ValueMap.FieldNo(Code), 'Code');
        if ValueMap."Default Behaviour" = ValueMap."Default Behaviour"::Constant then
            ValidateMapConsumers(ValueMap."Mapping ID", ValueMap.Code, ValueMap."Default Value");
    end;

    /// <summary>Checks the parent value map before inserting or updating an entry.</summary>
    procedure ValidateValueMapEntry(Entry: Record "Copy Value Map Entry ori")
    var
        ValueMap: Record "Copy Value Map ori";
    begin
        CheckOwner(Entry."Mapping ID");
        if not ValueMap.Get(Entry."Mapping ID", Entry.Code) then
            Error(NotFoundErr);
        ValidateMapConsumers(Entry."Mapping ID", Entry.Code, Entry."To");
    end;

    /// <summary>Applies one validated rule to an in-memory target field. False means the value map requests SkipRow.</summary>
    procedure ApplyRule(Rule: Record "Copy Field Rule ori"; SourceField: FieldRef; var TargetField: FieldRef): Boolean
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: RecordRef;
        Applied: Boolean;
    begin
        ValidateRuleRecord(Rule);
        // #353: a Data Exchange column is validated against the buffer; its length is checked per value when it is applied.
        DataExchSource := Mapping.Get(Rule."Mapping ID") and IsDataExch(Mapping);
        Target := TargetField.Record();
        if not TryApplyRule(Rule, SourceField, TargetField, Applied) then begin
            ClearLastError();
            Error(RuleErr, Target.Number, TargetField.Number, Rule.Transform.AsInteger());
        end;
        if Applied and Rule."Require Related" then
            CheckRelated(TargetField);
        exit(Applied);
    end;

    /// <summary>Fails when the target's relation names no existing record (Require Related).</summary>
    procedure CheckRelated(TargetField: FieldRef)
    var
        Related: RecordRef;
        RelatedField: FieldRef;
        RelatedKey: KeyRef;
    begin
        CheckTable(TargetField.Relation(), false);
        Related.Open(TargetField.Relation());
        RelatedKey := Related.KeyIndex(1);
        if RelatedKey.FieldCount <> 1 then
            Error(PolicyErr, Related.Number, 0, 'RequireRelated');
        RelatedField := RelatedKey.FieldIndex(1);
        RelatedField.SetRange(TargetField.Value);
        if Related.IsEmpty() then
            Error(PolicyErr, Related.Number, RelatedField.Number, 'RequireRelated');
        Related.Close();
    end;

    [TryFunction]
    local procedure TryApplyRule(Rule: Record "Copy Field Rule ori"; SourceField: FieldRef; var TargetField: FieldRef; var Applied: Boolean)
    begin
        Applied := ApplyValidatedRule(Rule, SourceField, TargetField);
    end;

    local procedure ApplyValidatedRule(Rule: Record "Copy Field Rule ori"; SourceField: FieldRef; var TargetField: FieldRef): Boolean
    var
        ValueMap: Record "Copy Value Map ori";
        Entry: Record "Copy Value Map Entry ori";
        TransformationRule: Record "Transformation Rule";
        TempBlob: Codeunit "Temp Blob";
        Regex: Codeunit Regex;
        Target: RecordRef;
        Value: Text;
        Start: Integer;
        Length: Integer;
        Number: Decimal;
        ResolvedValue: Variant;
        Handled: Boolean;
    begin
        ValidateRule(Rule, SourceField, TargetField);
        Target := TargetField.Record();
        case Rule.Transform of
            Rule.Transform::Copy:
                begin
                    if SourceField.Type = FieldType::Blob then begin
                        TempBlob.FromFieldRef(SourceField);
                        TempBlob.ToFieldRef(TargetField);
                    end else
                        TargetField.Value := SourceField.Value;
                    exit(true);
                end;
            Rule.Transform::Constant:
                Value := Rule."Argument 1";
            Rule.Transform::Substring:
                begin
                    Evaluate(Start, Rule."Argument 1", 9);
                    Evaluate(Length, Rule."Argument 2", 9);
                    Value := SourceField.Value;
                    Value := CopyStr(Value, Start, Length);
                end;
            Rule.Transform::Trim:
                begin
                    Value := SourceField.Value;
                    Value := Value.Trim();
                end;
            Rule.Transform::Replace:
                begin
                    Value := SourceField.Value;
                    Value := Value.Replace(Rule."Argument 1", Rule."Argument 2");
                end;
            Rule.Transform::RegexReplace:
                begin
                    Value := SourceField.Value;
                    Value := Regex.Replace(Value, Rule."Argument 1", Rule."Argument 2");
                end;
            Rule.Transform::Template:
                begin
                    Value := SourceField.Value;
                    Value := Rule."Argument 1".Replace('{value}', Value);
                end;
            Rule.Transform::BCRule:
                begin
                    TransformationRule.Get(Rule."BC Transformation Rule");
                    Value := FieldText(SourceField);
                    Value := TransformationRule.TransformText(Value);
                end;
            Rule.Transform::ValueMap:
                begin
                    Value := FieldText(SourceField);
                    if Entry.Get(Rule."Mapping ID", Rule."Value Map Code", Value) then
                        Value := Entry."To"
                    else begin
                        ValueMap.Get(Rule."Mapping ID", Rule."Value Map Code");
                        case ValueMap."Default Behaviour" of
                            ValueMap."Default Behaviour"::SkipRow:
                                exit(false);
                            ValueMap."Default Behaviour"::Constant:
                                Value := ValueMap."Default Value";
                            else
                                Error(RuleErr, Target.Number, TargetField.Number, Rule.Transform.AsInteger());
                        end;
                    end;
                end;
            Rule.Transform::EnumByName:
                Value := FieldText(SourceField);
            Rule.Transform::EnumByOrdinal:
                begin
                    Start := SourceField.Value;
                    Value := TargetField.GetEnumValueNameFromOrdinalValue(Start);
                    if Value = '' then
                        Error(RuleErr, Target.Number, TargetField.Number, Rule.Transform.AsInteger());
                end;
            Rule.Transform::DateFormat:
                Value := Format(SourceField.Value, 0, 9);
            Rule.Transform::Negate:
                begin
                    Number := SourceField.Value;
                    TargetField.Value := -Number;
                    exit(true);
                end;
            Rule.Transform::GenerateGuid:
                begin
                    TargetField.Value := CreateGuid();
                    exit(true);
                end;
            Rule.Transform::CurrentDateTime:
                begin
                    TargetField.Value := CurrentDateTime();
                    exit(true);
                end;
            Rule.Transform::CompanyName:
                Value := CompanyName();
            Rule.Transform::Parse:
                exit(ParseValue(Rule, SourceField, TargetField));
            Rule.Transform::AutoIncrement, Rule.Transform::ParentKey:
                begin
                    OnResolveKey(Rule, SourceField, TargetField, ResolvedValue, Handled);
                    if not Handled then
                        Error(RuleErr, Target.Number, TargetField.Number, Rule.Transform.AsInteger());
                    TargetField.Value := ResolvedValue;
                    exit(true);
                end;
        end;
        AssignLiteral(Value, TargetField);
        exit(true);
    end;

    /// <summary>Applies a Parse rule. False means an empty value under Empty Handling = Blank: nothing was assigned and the row continues.</summary>
    procedure ApplyParse(Rule: Record "Copy Field Rule ori"; SourceField: FieldRef; var TargetField: FieldRef): Boolean
    begin
        ValidateRuleRecord(Rule);
        exit(ParseValue(Rule, SourceField, TargetField));
    end;

    local procedure ParseValue(Rule: Record "Copy Field Rule ori"; SourceField: FieldRef; var TargetField: FieldRef): Boolean
    var
        Parser: Codeunit "Copy Parse ori";
        Target: RecordRef;
        Value: Text;
    begin
        Value := SourceField.Value;
        if Value = '' then begin
            if Rule."Empty Handling" = Rule."Empty Handling"::Blank then
                exit(false);
        end else
            if Parser.TryParse(Rule, Value, TargetField) then
                exit(true);
        Target := TargetField.Record();
        Error(ParseFailedErr, Target.Number, TargetField.Number);
    end;

    local procedure ValidateParse(Rule: Record "Copy Field Rule ori"; SourceField: FieldRef; TargetField: FieldRef)
    var
        Parser: Codeunit "Copy Parse ori";
        Target: RecordRef;
        Reason: Text;
        NextStep: Text;
    begin
        Target := TargetField.Record();
        if not IsText(SourceField) then
            Error(ParseRuleErr, Target.Number, TargetField.Number, Rule.Transform.AsInteger(), ParseSourceLbl, ParseSourceNextLbl);
        if IsText(TargetField) then
            Error(ParseRuleErr, Target.Number, TargetField.Number, Rule.Transform.AsInteger(), ParseTextLbl, ParseTextNextLbl);
        if not Parser.CheckConfiguration(Rule, TargetField.Type, Reason, NextStep) then
            Error(ParseRuleErr, Target.Number, TargetField.Number, Rule.Transform.AsInteger(), Reason, NextStep);
    end;

    local procedure IsScalar(Field: FieldRef): Boolean
    begin
        exit(Field.Type in [FieldType::Text, FieldType::Code, FieldType::Integer, FieldType::BigInteger,
            FieldType::Decimal, FieldType::Boolean, FieldType::Date, FieldType::DateTime, FieldType::Guid, FieldType::Option]);
    end;

    local procedure FieldText(Source: FieldRef): Text
    var
        Ordinal: Integer;
    begin
        if Source.Type = FieldType::Option then begin
            Ordinal := Source.Value;
            exit(Source.GetEnumValueNameFromOrdinalValue(Ordinal));
        end;
        exit(Format(Source.Value, 0, 9));
    end;

    local procedure AssignLiteral(Value: Text; var Target: FieldRef)
    var
        RecRef: RecordRef;
        Number: Decimal;
        Whole: BigInteger;
        Flag: Boolean;
        DateValue: Date;
        DateTimeValue: DateTime;
        GuidValue: Guid;
        Index: Integer;
    begin
        RecRef := Target.Record();
        if not FitsLiteral(Value, Target) then
            Error(RuleErr, RecRef.Number, Target.Number, 0);
        case Target.Type of
            FieldType::Text, FieldType::Code:
                Target.Value := Value;
            FieldType::Integer, FieldType::BigInteger:
                begin
                    Evaluate(Whole, Value, 9);
                    Target.Value := Whole;
                end;
            FieldType::Decimal:
                begin
                    Evaluate(Number, Value, 9);
                    Target.Value := Number;
                end;
            FieldType::Boolean:
                begin
                    Evaluate(Flag, Value, 9);
                    Target.Value := Flag;
                end;
            FieldType::Date:
                begin
                    Evaluate(DateValue, Value, 9);
                    Target.Value := DateValue;
                end;
            FieldType::DateTime:
                begin
                    Evaluate(DateTimeValue, Value, 9);
                    Target.Value := DateTimeValue;
                end;
            FieldType::Guid:
                begin
                    Evaluate(GuidValue, Value);
                    Target.Value := GuidValue;
                end;
            FieldType::Option:
                for Index := 1 to Target.EnumValueCount() do
                    if Target.GetEnumValueName(Index) = Value then begin
                        Target.Value := Target.GetEnumValueOrdinal(Index);
                        exit;
                    end;
        end;
    end;

    [IntegrationEvent(false, false)]
    local procedure OnResolveKey(Rule: Record "Copy Field Rule ori"; SourceField: FieldRef; TargetField: FieldRef; var Value: Variant; var Handled: Boolean)
    begin
    end;

    /// <summary>Classifies read protection with released probes, discarding subscriber error text.</summary>
    procedure IsSensitive(TableNo: Integer; FieldNo: Integer) ReadProtected: Boolean
    begin
        ClassificationTableNo := TableNo;
        ClassificationFieldNo := FieldNo;
        ClearLastError();
        if TrySensitive(TableNo, FieldNo, ReadProtected) then
            exit(ReadProtected);
        RaiseWhenLocked();
        ClearLastError();
        RaiseClassificationFailed('');
    end;

    /// <summary>Field-level classification: Foundation field read restriction or Blob/Media/MediaSet by type. Fails closed with a sanitised error.</summary>
    internal procedure IsSensitiveField(TableNo: Integer; FieldNo: Integer) ReadProtected: Boolean
    begin
        if FieldNo = 0 then
            exit(false);
        ClassificationTableNo := TableNo;
        ClassificationFieldNo := FieldNo;
        ClearLastError();
        if TrySensitiveField(TableNo, FieldNo, ReadProtected) then
            exit(ReadProtected);
        RaiseWhenLocked();
        ClearLastError();
        RaiseClassificationFailed('');
    end;

    [TryFunction]
    local procedure TrySensitiveField(TableNo: Integer; FieldNo: Integer; var ReadProtected: Boolean)
    var
        TempArgument: Record "Message Argument ori" temporary;
        Source: RecordRef;
        SourceField: FieldRef;
    begin
        ReadProtected := TempArgument.IsFieldReadRestricted(TableNo, FieldNo);
        if ReadProtected then
            exit;
        Source.Open(TableNo);
        if Source.FieldExist(FieldNo) then begin
            SourceField := Source.Field(FieldNo);
            ReadProtected := SourceField.Type in [FieldType::Blob, FieldType::Media, FieldType::MediaSet];
        end;
        Source.Close();
    end;

    [TryFunction]
    local procedure TrySensitive(TableNo: Integer; FieldNo: Integer; var ReadProtected: Boolean)
    var
        TempArgument: Record "Message Argument ori" temporary;
    begin
        ReadProtected := TempArgument.IsTableReadRestrictedForDataRecords(TableNo);
        if FieldNo <> 0 then
            if TempArgument.IsFieldReadRestricted(TableNo, FieldNo) then
                ReadProtected := true;
    end;

    local procedure IsText(Field: FieldRef): Boolean
    begin
        exit(Field.Type in [FieldType::Text, FieldType::Code]);
    end;

    local procedure CompatibleTypes(Source: FieldRef; Target: FieldRef): Boolean
    begin
        if IsText(Source) then
            exit(IsText(Target));
        exit((Source.Type = Target.Type) or
            ((Source.Type = FieldType::Integer) and (Target.Type in [FieldType::BigInteger, FieldType::Decimal])));
    end;

    local procedure FitsLiteral(Value: Text; Target: FieldRef): Boolean
    var
        Number: Decimal;
        Whole: BigInteger;
        SmallWhole: Integer;
        Flag: Boolean;
        DateValue: Date;
        DateTimeValue: DateTime;
        GuidValue: Guid;
        Index: Integer;
    begin
        case Target.Type of
            FieldType::Text, FieldType::Code:
                exit(StrLen(Value) <= Target.Length);
            FieldType::Integer:
                exit(Evaluate(SmallWhole, Value, 9));
            FieldType::BigInteger:
                exit(Evaluate(Whole, Value, 9));
            FieldType::Decimal:
                exit(Evaluate(Number, Value, 9));
            FieldType::Boolean:
                exit(Evaluate(Flag, Value, 9));
            FieldType::Date:
                exit(Evaluate(DateValue, Value, 9));
            FieldType::DateTime:
                exit(Evaluate(DateTimeValue, Value, 9));
            FieldType::Guid:
                exit(Evaluate(GuidValue, Value));
            FieldType::Option:
                for Index := 1 to Target.EnumValueCount() do
                    if Target.GetEnumValueName(Index) = Value then
                        exit(true);
        end;
        exit(false);
    end;

    [TryFunction]
    local procedure TryOpenTable(var TableRef: RecordRef; TableNo: Integer)
    begin
        TableRef.Open(TableNo);
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeGetCallerUserSecurityId(var CallerUserSecurityId: Guid)
    begin
    end;
}
