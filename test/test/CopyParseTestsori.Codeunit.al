namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.Reflection;
using System.Utilities;
using System.IO;
using System.TestLibraries.Utilities;

/// <summary>#352: the Parse transform turns text into nine typed targets, counts ParseFailed without the value and refuses unusable configurations.</summary>
codeunit 96465 "Copy Parse Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;
    // The header and the engine fixtures are committed, as in the other copy tests; every test removes its own data.
    RequiredTestIsolation = Disabled;

    var
        Assert: Codeunit "Library Assert";
        SentinelTok: Label 'ZX-PARSE-LEAK-9', Locked = true;
        FieldInteger: Integer;
        FieldBigInteger: Integer;
        FieldDecimal: Integer;
        FieldDate: Integer;
        FieldTime: Integer;
        FieldDateTime: Integer;
        FieldBoolean: Integer;
        FieldGuid: Integer;
        FieldDuration: Integer;
        FieldText: Integer;

    /// <summary>AC1: the invariant syntax round-trips for all nine target types.</summary>
    [Test]
    procedure AC1_InvariantAllNineTypes()
    var
        Rule: Record "Copy Field Rule ori";
        MappingId: Guid;
        GuidValue: Guid;
        Stamp: DateTime;
        Span: Duration;
    begin
        Initialize();
        MappingId := CreateHeader();
        GuidValue := CreateGuid();
        Stamp := CreateDateTime(DMY2Date(31, 12, 2026), 134510T);
        Span := 3723000;
        Assert.AreEqual('42', Parsed(MappingId, Rule, FieldInteger, '42'), 'Integer');
        Assert.AreEqual('9000000000', Parsed(MappingId, Rule, FieldBigInteger, '9000000000'), 'BigInteger');
        Assert.AreEqual('-12.5', Parsed(MappingId, Rule, FieldDecimal, '-12.5'), 'Decimal');
        Assert.AreEqual('2026-12-31', Parsed(MappingId, Rule, FieldDate, '2026-12-31'), 'Date');
        Assert.AreEqual(Format(134510T, 0, 9), Parsed(MappingId, Rule, FieldTime, Format(134510T, 0, 9)), 'Time');
        Assert.AreEqual(Format(Stamp, 0, 9), Parsed(MappingId, Rule, FieldDateTime, Format(Stamp, 0, 9)), 'DateTime');
        Assert.AreEqual('true', Parsed(MappingId, Rule, FieldBoolean, 'true'), 'Boolean');
        Assert.AreEqual(Format(GuidValue, 0, 9), Parsed(MappingId, Rule, FieldGuid, Format(GuidValue, 0, 9)), 'Guid');
        Assert.AreEqual(Format(Span, 0, 9), Parsed(MappingId, Rule, FieldDuration, Format(Span, 0, 9)), 'Duration');
        // [THEN] Invalid invariant text fails per type, and a fraction is not an Integer.
        AssertFails(MappingId, Rule, FieldInteger, '1.5');
        AssertFails(MappingId, Rule, FieldInteger, '3000000000');
        AssertFails(MappingId, Rule, FieldDate, '31.12.2026');
        AssertFails(MappingId, Rule, FieldBoolean, 'yes');
        AssertFails(MappingId, Rule, FieldGuid, 'not-a-guid');
        Cleanup(MappingId);
    end;

    /// <summary>AC1: Date patterns accept the three named patterns, validate the calendar and match widths.</summary>
    [Test]
    procedure AC1_DatePatterns()
    var
        Rule: Record "Copy Field Rule ori";
        MappingId: Guid;
    begin
        Initialize();
        MappingId := CreateHeader();
        Rule."Parse Format" := Rule."Parse Format"::Pattern;
        Rule."Date Pattern" := 'd.M.yyyy';
        Assert.AreEqual('2026-12-31', Parsed(MappingId, Rule, FieldDate, '31.12.2026'), 'd.M.yyyy');
        Assert.AreEqual('2026-02-01', Parsed(MappingId, Rule, FieldDate, '1.2.2026'), 'single digits');
        AssertFails(MappingId, Rule, FieldDate, '31.02.2026');
        AssertFails(MappingId, Rule, FieldDate, '31/12/2026');
        AssertFails(MappingId, Rule, FieldDate, '1.2.26');
        Rule."Date Pattern" := 'yyyy-MM-dd';
        Assert.AreEqual('2026-12-31', Parsed(MappingId, Rule, FieldDate, '2026-12-31'), 'yyyy-MM-dd');
        AssertFails(MappingId, Rule, FieldDate, '2026-2-1');
        Rule."Date Pattern" := 'dd/MM/yyyy';
        Assert.AreEqual('2028-02-29', Parsed(MappingId, Rule, FieldDate, '29/02/2028'), 'leap day');
        AssertFails(MappingId, Rule, FieldDate, '29/02/2027');
        AssertFails(MappingId, Rule, FieldDate, '1/2/2026');
        Cleanup(MappingId);
    end;

    /// <summary>AC1: Decimal, Integer and BigInteger use explicit separators with strict groups of three.</summary>
    [Test]
    procedure AC1_NumberPatterns()
    var
        Rule: Record "Copy Field Rule ori";
        MappingId: Guid;
    begin
        Initialize();
        MappingId := CreateHeader();
        Rule."Parse Format" := Rule."Parse Format"::Pattern;
        Rule."Decimal Separator" := ',';
        Rule."Thousand Separator" := '.';
        Assert.AreEqual('1234.56', Parsed(MappingId, Rule, FieldDecimal, '1.234,56'), 'decimal with grouping');
        Assert.AreEqual('-1234567.5', Parsed(MappingId, Rule, FieldDecimal, '-1.234.567,5'), 'sign and two groups');
        Assert.AreEqual('12.5', Parsed(MappingId, Rule, FieldDecimal, '+12,5'), 'plus sign');
        AssertFails(MappingId, Rule, FieldDecimal, '12.34,56');
        AssertFails(MappingId, Rule, FieldDecimal, '1.2345,6');
        AssertFails(MappingId, Rule, FieldDecimal, '1,5E3');
        AssertFails(MappingId, Rule, FieldDecimal, '(1,5)');
        AssertFails(MappingId, Rule, FieldDecimal, '1,');
        AssertFails(MappingId, Rule, FieldDecimal, '1,2,3');
        Assert.AreEqual('1234', Parsed(MappingId, Rule, FieldInteger, '1.234'), 'integer grouping');
        AssertFails(MappingId, Rule, FieldInteger, '1.234,5');
        AssertFails(MappingId, Rule, FieldInteger, '3.000.000.000');
        Assert.AreEqual('9000000000', Parsed(MappingId, Rule, FieldBigInteger, '9.000.000.000'), 'biginteger grouping');
        Rule."Decimal Separator" := '';
        Rule."Thousand Separator" := '';
        Assert.AreEqual('1234.56', Parsed(MappingId, Rule, FieldDecimal, '1234.56'), 'defaults: dot, no grouping');
        AssertFails(MappingId, Rule, FieldDecimal, '1234,56');
        Cleanup(MappingId);
    end;

    /// <summary>AC1: Boolean tokens match whole values case-insensitively; custom lists replace the defaults of their side.</summary>
    [Test]
    procedure AC1_BooleanTokens()
    var
        Rule: Record "Copy Field Rule ori";
        MappingId: Guid;
    begin
        Initialize();
        MappingId := CreateHeader();
        Rule."Parse Format" := Rule."Parse Format"::Pattern;
        Assert.AreEqual('true', Parsed(MappingId, Rule, FieldBoolean, 'Já'), 'default true token');
        Assert.AreEqual('true', Parsed(MappingId, Rule, FieldBoolean, 'YES'), 'case-insensitive');
        Assert.AreEqual('false', Parsed(MappingId, Rule, FieldBoolean, 'nei'), 'default false token');
        AssertFails(MappingId, Rule, FieldBoolean, 'ye');
        AssertFails(MappingId, Rule, FieldBoolean, ' yes');
        Rule."True Values" := 'si, oui';
        Assert.AreEqual('true', Parsed(MappingId, Rule, FieldBoolean, 'OUI'), 'custom true');
        AssertFails(MappingId, Rule, FieldBoolean, 'yes');
        Assert.AreEqual('false', Parsed(MappingId, Rule, FieldBoolean, '0'), 'false side keeps its defaults');
        Cleanup(MappingId);
    end;

    /// <summary>AC1: Time, DateTime, Guid and Duration use the invariant syntax under Pattern.</summary>
    [Test]
    procedure AC1_PatternUsesInvariantForOtherTypes()
    var
        Rule: Record "Copy Field Rule ori";
        MappingId: Guid;
        GuidValue: Guid;
    begin
        Initialize();
        MappingId := CreateHeader();
        GuidValue := CreateGuid();
        Rule."Parse Format" := Rule."Parse Format"::Pattern;
        Assert.AreEqual(Format(134510T, 0, 9), Parsed(MappingId, Rule, FieldTime, Format(134510T, 0, 9)), 'Time');
        Assert.AreEqual(Format(GuidValue, 0, 9), Parsed(MappingId, Rule, FieldGuid, Format(GuidValue, 0, 9)), 'Guid');
        AssertFails(MappingId, Rule, FieldTime, 'noon');
        Cleanup(MappingId);
    end;

    /// <summary>AC2: Blank assigns nothing and keeps the default or the existing value; Error and whitespace fail.</summary>
    [Test]
    procedure AC2_EmptyHandling()
    var
        Rule: Record "Copy Field Rule ori";
        Check: Codeunit "Copy Mapping Check ori";
        SourceRef: RecordRef;
        TargetRef: RecordRef;
        TargetField: FieldRef;
        MappingId: Guid;
    begin
        Initialize();
        MappingId := CreateHeader();
        SourceRef.Open(Database::"Test Copy Parse Source ori", true);
        TargetRef.Open(Database::"Test Copy Parse Target ori", true);
        SourceRef.Init();
        SourceRef.Field(2).Value := '';
        TargetRef.Init();
        NewRule(Rule, MappingId, FieldInteger);
        TargetField := TargetRef.Field(FieldInteger);
        // [GIVEN] A new record: the InitValue default stays and the row continues.
        Assert.IsFalse(Check.ApplyParse(Rule, SourceRef.Field(2), TargetField), 'Blank assigns nothing');
        Assert.AreEqual('7', Format(TargetField.Value), 'The InitValue default stays');
        // [GIVEN] An existing record keeps its current value.
        TargetField.Value := 99;
        Assert.IsFalse(Check.ApplyParse(Rule, SourceRef.Field(2), TargetField), 'Blank assigns nothing on an existing record');
        Assert.AreEqual('99', Format(TargetField.Value), 'The existing value stays');
        // [WHEN] Empty Handling = Error.
        Rule."Empty Handling" := Rule."Empty Handling"::Error;
        asserterror Check.ApplyParse(Rule, SourceRef.Field(2), TargetField);
        Assert.ExpectedError('ParseFailed');
        // [WHEN] Whitespace-only text is not empty, even under Blank.
        Rule."Empty Handling" := Rule."Empty Handling"::Blank;
        SourceRef.Field(2).Value := '   ';
        asserterror Check.ApplyParse(Rule, SourceRef.Field(2), TargetField);
        Assert.ExpectedError('ParseFailed');
        Cleanup(MappingId);
    end;

    /// <summary>AC1: DateTime accepts an explicit UTC offset and refuses an impossible one.</summary>
    [Test]
    procedure AC1_DateTimeExplicitOffset()
    var
        Rule: Record "Copy Field Rule ori";
        MappingId: Guid;
        Expected: DateTime;
    begin
        Initialize();
        MappingId := CreateHeader();
        Evaluate(Expected, '2026-12-31T13:45:10Z', 9);
        Assert.AreEqual(Format(Expected, 0, 9), Parsed(MappingId, Rule, FieldDateTime, '2026-12-31T13:45:10Z'), 'UTC literal');
        Evaluate(Expected, '2026-12-31T15:45:10+02:00', 9);
        Assert.AreEqual(Format(Expected, 0, 9), Parsed(MappingId, Rule, FieldDateTime, '2026-12-31T15:45:10+02:00'), 'Explicit offset');
        AssertFails(MappingId, Rule, FieldDateTime, '2026-13-31T15:45:10+02:00');
        AssertFails(MappingId, Rule, FieldDateTime, 'yesterday at noon');
        Cleanup(MappingId);
    end;

    /// <summary>AC2: Blank on a new record keeps a configuration template default.</summary>
    [Test]
    procedure AC2_BlankKeepsTemplateDefault()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Test Copy Parse Target ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Engine: Codeunit "Internal Copy Table ori";
        TemplateCode: Code[10];
        EmptyId: Guid;
    begin
        Initialize();
        EngineSetup(Mapping, Mapping."On Error"::SkipRow);
        // Business Central reads a decimal default with the number format of the session, so it is written in that format.
        TemplateCode := CreateTemplate(Database::"Test Copy Parse Target ori", FieldDecimal, Format(9.5));
        Mapping."Data Template Code" := TemplateCode;
        Mapping.Modify(true);
        Commit();
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Target.Get('R2');
        Assert.AreEqual(9.5, Target."Decimal Value", 'Blank keeps the template default');
        Target.Get('R1');
        Assert.AreEqual(1234.56, Target."Decimal Value", 'A parsed value overrides the template');
        DeleteTemplate(TemplateCode);
        EngineCleanup();
    end;

    local procedure CreateTemplate(TableId: Integer; FieldId: Integer; DefaultValue: Text[250]): Code[10]
    var
        ConfigTemplateHeader: Record "Config. Template Header";
        ConfigTemplateLine: Record "Config. Template Line";
    begin
        ConfigTemplateHeader.Init();
        ConfigTemplateHeader.Code := CopyStr('T' + DelChr(Format(CreateGuid(), 0, 4), '=', '{}-'), 1, MaxStrLen(ConfigTemplateHeader.Code));
        ConfigTemplateHeader."Table ID" := TableId;
        ConfigTemplateHeader.Enabled := true;
        ConfigTemplateHeader.Insert(false);
        ConfigTemplateLine.Init();
        ConfigTemplateLine."Data Template Code" := ConfigTemplateHeader.Code;
        ConfigTemplateLine."Line No." := 10000;
        ConfigTemplateLine.Type := ConfigTemplateLine.Type::Field;
        ConfigTemplateLine."Table ID" := TableId;
        ConfigTemplateLine."Field ID" := FieldId;
        ConfigTemplateLine."Default Value" := DefaultValue;
        // As when a user stores a default: the line states the language of the session that wrote it.
        ConfigTemplateLine."Language ID" := GlobalLanguage();
        ConfigTemplateLine.Insert(false);
        exit(ConfigTemplateHeader.Code);
    end;

    local procedure DeleteTemplate(TemplateCode: Code[10])
    var
        ConfigTemplateHeader: Record "Config. Template Header";
        ConfigTemplateLine: Record "Config. Template Line";
    begin
        ConfigTemplateLine.SetRange("Data Template Code", TemplateCode);
        ConfigTemplateLine.DeleteAll(false);
        if ConfigTemplateHeader.Get(TemplateCode) then
            ConfigTemplateHeader.Delete(false);
        Commit();
    end;

    /// <summary>AC3: a bad value fails with ParseFailed, the table and field numbers and never the value.</summary>
    [Test]
    procedure AC3_ErrorTextNeverHoldsTheValue()
    var
        Rule: Record "Copy Field Rule ori";
        MappingId: Guid;
    begin
        Initialize();
        MappingId := CreateHeader();
        NewRule(Rule, MappingId, FieldDecimal);
        AssertFails(MappingId, Rule, FieldDecimal, SentinelTok);
        AssertFails(MappingId, Rule, FieldInteger, SentinelTok);
        Cleanup(MappingId);
    end;

    /// <summary>AC4: unusable configurations, text to text and non-text sources are refused with a next step.</summary>
    [Test]
    procedure AC4_AuthoringRefusals()
    var
        Rule: Record "Copy Field Rule ori";
        MappingId: Guid;
    begin
        Initialize();
        MappingId := CreateHeader();
        // [THEN] Text to text: use Copy.
        asserterror InsertRule(MappingId, 2, FieldText, 0, '', '', '', '', '');
        Assert.ExpectedError(SessionText('Next step: Use the Copy transform', 'Næsta skref: Notaðu Copy umbreytinguna'));
        // [THEN] A non-text source (Integer field 5).
        asserterror InsertRule(MappingId, 5, FieldInteger, 0, '', '', '', '', '');
        Assert.ExpectedError(SessionText('Next step: Use another transform', 'Næsta skref: Notaðu aðra umbreytingu'));
        // [THEN] Pattern on a Date target requires one of the three patterns.
        asserterror InsertRule(MappingId, 2, FieldDate, 1, 'yyyy.MM.dd', '', '', '', '');
        Assert.ExpectedError(SessionText('Next step: Set Date Pattern', 'Næsta skref: Stilltu Date Pattern'));
        asserterror InsertRule(MappingId, 2, FieldDate, 1, '', '', '', '', '');
        Assert.ExpectedError(SessionText('Next step: Set Date Pattern', 'Næsta skref: Stilltu Date Pattern'));
        // [THEN] Thousand Separator equal to Decimal Separator, and a separator that is a digit.
        asserterror InsertRule(MappingId, 2, FieldDecimal, 1, '', ',', ',', '', '');
        Assert.ExpectedError(SessionText('Next step: Correct Decimal Separator', 'Næsta skref: Leiðréttu tugabrotsskil'));
        asserterror InsertRule(MappingId, 2, FieldDecimal, 1, '', '5', '', '', '');
        Assert.ExpectedError(SessionText('Next step: Correct Decimal Separator', 'Næsta skref: Leiðréttu tugabrotsskil'));
        // [THEN] Boolean token lists: empty token and a token on both sides.
        asserterror InsertRule(MappingId, 2, FieldBoolean, 1, '', '', '', 'yes,,si', '');
        Assert.ExpectedError(SessionText('Next step: Correct the token lists', 'Næsta skref: Leiðréttu táknalistana'));
        asserterror InsertRule(MappingId, 2, FieldBoolean, 1, '', '', '', 'yes', 'YES,no');
        Assert.ExpectedError(SessionText('Next step: Correct the token lists', 'Næsta skref: Leiðréttu táknalistana'));
        // [THEN] Settings that do not apply to the target type, or to Invariant.
        asserterror InsertRule(MappingId, 2, FieldTime, 1, 'd.M.yyyy', '', '', '', '');
        Assert.ExpectedError(SessionText('Next step: Clear the setting', 'Næsta skref: Hreinsaðu stillinguna'));
        asserterror InsertRule(MappingId, 2, FieldInteger, 0, 'd.M.yyyy', '', '', '', '');
        Assert.ExpectedError(SessionText('Next step: Clear those settings', 'Næsta skref: Hreinsaðu þessar stillingar'));
        // [THEN] A valid rule is stored and read back unchanged.
        InsertRule(MappingId, 2, FieldDate, 1, 'd.M.yyyy', '', '', '', '');
        Assert.IsTrue(Rule.Get(MappingId, FieldDate), 'Valid Parse rule stored');
        Assert.AreEqual('d.M.yyyy', Rule."Date Pattern", 'Pattern read back');
        Cleanup(MappingId);
    end;

    /// <summary>AC1-AC4 end to end: SkipRow counts ParseFailed per field, Blank keeps defaults and existing values, no leak anywhere.</summary>
    [Test]
    procedure AC3_SkipRowCountsParseFailed()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Test Copy Parse Target ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Issue: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
    begin
        Initialize();
        EngineSetup(Mapping, Mapping."On Error"::SkipRow);
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Assert.AreEqual(CopyRun.Status::Completed, CopyRun.Status, 'SkipRow completes');
        Assert.AreEqual(2, CopyRun.Inserted, 'Two rows inserted');
        Assert.AreEqual(1, CopyRun.Failed, 'One row failed');
        Issue.SetRange("Run ID", CopyRun.ID);
        Assert.AreEqual(1, Issue.Count(), 'One aggregate issue');
        Issue.FindFirst();
        Assert.AreEqual(Issue.Code::ParseFailed, Issue.Code, 'ParseFailed');
        Assert.AreEqual(FieldDecimal, Issue."Target Field No.", 'Target field');
        Assert.AreEqual(1, Issue.Count, 'Count');
        AssertNoLeak(CopyRun.ID);
        Target.Get('R1');
        Assert.AreEqual(1234.56, Target."Decimal Value", 'R1 decimal');
        Assert.AreEqual(DMY2Date(31, 12, 2026), Target."Date Value", 'R1 date');
        Assert.AreEqual(7, Target."Integer Value", 'Untouched Integer keeps the InitValue');
        Target.Get('R2');
        Assert.AreEqual(0, Target."Decimal Value", 'R2 blank keeps the type default');
        Assert.AreEqual(0D, Target."Date Value", 'R2 blank date');
        Assert.IsFalse(Target.Get('R3'), 'The failed row is skipped');
        // [GIVEN] An existing target value; a blank source leaves it unchanged on the next run.
        Target.Get('R2');
        Target."Decimal Value" := 5.5;
        Target.Modify();
        Commit();
        Clear(CopyRun);
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Target.Get('R2');
        Assert.AreEqual(5.5, Target."Decimal Value", 'Blank leaves the existing value');
        EngineCleanup();
    end;

    /// <summary>Stop (the default) fails the batch with the same ParseFailed count and writes nothing.</summary>
    [Test]
    procedure AC3_StopFailsTheBatch()
    var
        Mapping: Record "Copy Table Mapping ori";
        Target: Record "Test Copy Parse Target ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Issue: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
    begin
        Initialize();
        EngineSetup(Mapping, Mapping."On Error"::Stop);
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Assert.AreEqual(CopyRun.Status::Failed, CopyRun.Status, 'Stop fails the run');
        Issue.SetRange("Run ID", CopyRun.ID);
        Issue.FindFirst();
        Assert.AreEqual(Issue.Code::ParseFailed, Issue.Code, 'ParseFailed');
        Assert.AreEqual(FieldDecimal, Issue."Target Field No.", 'Target field');
        Assert.AreEqual(0, Target.Count(), 'The failed batch is rolled back');
        AssertNoLeak(CopyRun.ID);
        EngineCleanup();
    end;

    /// <summary>Trial Preview reports the ParseFailed count and writes nothing; a stored invalid rule is refused by schema check and Run.</summary>
    [Test]
    procedure AC4_TrialPreviewAndStoredInvalidRule()
    var
        Mapping: Record "Copy Table Mapping ori";
        Rule: Record "Copy Field Rule ori";
        Target: Record "Test Copy Parse Target ori";
        TempIssues: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori" temporary;
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
        WouldInsert: Integer;
        WouldModify: Integer;
        WouldSkip: Integer;
    begin
        Initialize();
        EngineSetup(Mapping, Mapping."On Error"::SkipRow);
        Engine.Preview(Mapping.ID, true, false, WouldInsert, WouldModify, WouldSkip, TempIssues);
        TempIssues.SetRange(Code, TempIssues.Code::ParseFailed);
        Assert.AreEqual(1, TempIssues.Count(), 'Trial reports one ParseFailed aggregate');
        TempIssues.FindFirst();
        Assert.AreEqual(FieldDecimal, TempIssues."Target Field No.", 'Trial target field');
        Assert.AreEqual(1, TempIssues.Count, 'Trial count');
        Assert.AreEqual(0, Target.Count(), 'Trial writes nothing');
        // [WHEN] The stored rule is made unusable without the write triggers.
        Rule.Get(Mapping.ID, FieldDate);
        Rule."Date Pattern" := 'bogus';
        Rule.Modify(false);
        Commit();
        // [THEN] The schema check and Run refuse it and nothing is written.
        asserterror Engine.CheckSchema(Mapping.ID);
        Assert.ExpectedError('Policy');
        asserterror Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Assert.ExpectedError('ORI-COPY-Policy');
        Assert.AreEqual(0, Target.Count(), 'Run wrote nothing');
        EngineCleanup();
    end;

    /// <summary>Require Related still applies after a successful nonblank Parse: a missing related record is a RelatedRecord issue; a blank assigns nothing; an existing parent copies.</summary>
    [Test]
    procedure AC5_ParseHonoursRequireRelated()
    var
        Mapping: Record "Copy Table Mapping ori";
        Rule: Record "Copy Field Rule ori";
        Source: Record "Test Copy Parse Source ori";
        Target: Record "Copy Marker Target ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Issue: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori";
        Engine: Codeunit "Internal Copy Table ori";
        EmptyId: Guid;
    begin
        Initialize();
        Target.DeleteAll();
        Target.Init();
        Target."No." := 5;
        Target.Insert();
        Mapping.Init();
        Mapping.ID := CreateGuid();
        Mapping.Code := CopyStr('XPARSE-REL-' + DelChr(Format(Mapping.ID, 0, 4), '=', '-'), 1, MaxStrLen(Mapping.Code));
        Mapping."Source Table ID" := Database::"Test Copy Parse Source ori";
        Mapping."Destination Table ID" := Database::"Copy Marker Target ori";
        Mapping."Conflict Mode" := Mapping."Conflict Mode"::InsertOnly;
        Mapping."On Error" := Mapping."On Error"::SkipRow;
        Mapping.Atomic := false;
        Mapping."Validate Fields" := false;
        Mapping.Insert(true);
        Rule."Mapping ID" := Mapping.ID;
        Rule."Source Field ID" := 0;
        Rule."Destination Field ID" := 1;
        Rule.Transform := Rule.Transform::AutoIncrement;
        Rule.Insert(true);
        Clear(Rule);
        Rule."Mapping ID" := Mapping.ID;
        Rule."Source Field ID" := 2;
        Rule."Destination Field ID" := 4;
        Rule.Transform := Rule.Transform::Parse;
        Rule."Require Related" := true;
        Rule."Validate Field" := Rule."Validate Field"::No;
        Rule.Insert(true);
        AddSource(Source, 'P1', '5', '');
        AddSource(Source, 'P2', '999999999', '');
        AddSource(Source, 'P3', '', '');
        Commit();
        Engine.Execute(Mapping.ID, EmptyId, false, CopyRun);
        Issue.SetRange("Run ID", CopyRun.ID);
        Issue.SetRange(Code, Issue.Code::RelatedRecord);
        Assert.AreEqual(1, Issue.Count(), 'The missing parent is one RelatedRecord issue');
        Target.SetRange("Parent No.", 999999999);
        Assert.AreEqual(0, Target.Count(), 'No orphan reference is persisted');
        Target.SetRange("Parent No.", 5);
        Assert.AreEqual(1, Target.Count(), 'The existing parent is copied');
        Target.Reset();
        Target.SetRange("Parent No.", 0);
        Assert.AreEqual(2, Target.Count(), 'The seed row and the blank row assign no parent');
        AssertNoLeak(CopyRun.ID);
        Target.Reset();
        Target.DeleteAll();
        EngineCleanup();
    end;

    /// <summary>AC1 (ruling 7782111037 section 2): one accepted and one rejected literal per type, including the Pattern forms.</summary>
    [Test]
    procedure AC1_RuledExampleMatrix()
    var
        Rule: Record "Copy Field Rule ori";
        MappingId: Guid;
    begin
        Initialize();
        MappingId := CreateHeader();
        // Boolean: default tokens, whole token, case-insensitive.
        Rule."Parse Format" := Rule."Parse Format"::Pattern;
        Assert.AreEqual('true', Parsed(MappingId, Rule, FieldBoolean, 'JÁ'), 'Boolean accepted');
        AssertFails(MappingId, Rule, FieldBoolean, 'maybe');
        // Integer and BigInteger: thousand dot, strict groups of three, no fraction.
        Clear(Rule);
        Rule."Parse Format" := Rule."Parse Format"::Pattern;
        Rule."Decimal Separator" := ',';
        Rule."Thousand Separator" := '.';
        Assert.AreEqual('1234567', Parsed(MappingId, Rule, FieldInteger, '1.234.567'), 'Integer accepted');
        AssertFails(MappingId, Rule, FieldInteger, '1.23.4');
        Assert.AreEqual('9000000000', Parsed(MappingId, Rule, FieldBigInteger, '9.000.000.000'), 'BigInteger accepted');
        AssertFails(MappingId, Rule, FieldBigInteger, '9.223.372.036.854.775.808');
        // Time, Guid, Duration, DateTime: invariant syntax under Pattern.
        Clear(Rule);
        Rule."Parse Format" := Rule."Parse Format"::Pattern;
        Assert.AreEqual(Format(134510T, 0, 9), Parsed(MappingId, Rule, FieldTime, '13:45:10'), 'Time accepted');
        AssertFails(MappingId, Rule, FieldTime, '25:00:00');
        Assert.AreEqual('0f8fad5b-d9cb-469f-a165-70867728950e', LowerCase(DelChr(Parsed(MappingId, Rule, FieldGuid, '0F8FAD5B-D9CB-469F-A165-70867728950E'), '=', '{}')), 'Guid accepted');
        AssertFails(MappingId, Rule, FieldGuid, '0F8FAD5B-D9CB');
        Assert.AreEqual('P0DT1H2M3.0S', Parsed(MappingId, Rule, FieldDuration, 'P0DT1H2M3.0S'), 'Duration accepted');
        AssertFails(MappingId, Rule, FieldDuration, 'one hour');
        Assert.AreEqual(Format(CreateDateTime(DMY2Date(31, 12, 2026), 134510T), 0, 9), Parsed(MappingId, Rule, FieldDateTime, '2026-12-31T13:45:10'), 'DateTime accepted');
        AssertFails(MappingId, Rule, FieldDateTime, '2026-13-31T13:45:10');
        Cleanup(MappingId);
    end;

    /// <summary>AC3 / clarification Q5: a failing Parse value never reaches a persisted dispatcher message (request, response, any blob) of Preview, Run or CopyRun.Get.</summary>
    [Test]
    procedure AC3_PersistedMessagesNeverHoldTheValue()
    var
        Mapping: Record "Copy Table Mapping ori";
        Response: JsonObject;
        Content: Text;
        RunId: Text;
        Since: DateTime;
        Level: Text;
    begin
        Initialize();
        EngineSetup(Mapping, Mapping."On Error"::SkipRow);
        Mapping.Get(Mapping.ID);
        Since := CurrentDateTime() - 1000;
        foreach Level in LevelList() do begin
            Response := Dispatch("Message Type ori"::"Orchestrator.CopyMapping.Preview", PreviewBody(Mapping.Code, Level));
            Response.WriteTo(Content);
            Assert.IsFalse(Content.Contains(SentinelTok), 'No sentinel in the Preview ' + Level + ' response');
        end;
        Response := Dispatch("Message Type ori"::"Orchestrator.CopyMapping.Run", RunBody(Mapping));
        Response.WriteTo(Content);
        Assert.IsTrue(Content.Contains('"status":"Success"'), 'Run succeeds: ' + Content);
        Assert.IsFalse(Content.Contains(SentinelTok), 'No sentinel in the Run response');
        RunId := ResponseText(Response, 'runId');
        Response := Dispatch("Message Type ori"::"Orchestrator.CopyRun.Get", RunIdBody(RunId));
        Response.WriteTo(Content);
        Assert.IsFalse(Content.Contains(SentinelTok), 'No sentinel in the CopyRun.Get response');
        AssertPersistedMessagesSafe(Since);
        EngineCleanup();
    end;

    local procedure LevelList() Levels: List of [Text]
    begin
        Levels.Add('schema');
        Levels.Add('simulate');
        Levels.Add('trial');
    end;

    local procedure PreviewBody(MappingCode: Text; Level: Text) Body: JsonObject
    begin
        Body.Add('code', MappingCode);
        Body.Add('level', Level);
    end;

    local procedure RunBody(Mapping: Record "Copy Table Mapping ori") Body: JsonObject
    begin
        Body.Add('code', Mapping.Code);
        Body.Add('expectedCount', 3);
        Body.Add('version', Mapping.Version);
    end;

    local procedure RunIdBody(RunId: Text) Body: JsonObject
    begin
        Body.Add('runId', RunId);
    end;

    local procedure ResponseText(Response: JsonObject; KeyName: Text): Text
    var
        Token: JsonToken;
    begin
        Assert.IsTrue(Response.Get(KeyName, Token), 'Missing ' + KeyName);
        exit(Token.AsValue().AsText());
    end;

    local procedure Dispatch(MessageType: Enum "Message Type ori"; Body: JsonObject) Response: JsonObject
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
        Body.WriteTo(RequestText);
        RequestBody.AddText(RequestText);
        Dispatcher.EnqueueAndProcess(MessageType, "Message Version ori"::"1.0", '', '', 'application/json', RequestBody,
            TaskId, GlobalLanguage(), MessageId, ResponseTempBlob, ContentType, ResponseTime, false);
        ResponseTempBlob.CreateInStream(ResponseInStream, TextEncoding::UTF8);
        Assert.IsTrue(Response.ReadFrom(ResponseInStream), 'JSON response');
    end;

    /// <summary>Foundation keeps Message ori internal: read every persisted field and blob through a RecordRef (the #285 pattern) and prove the blobs are readable so the check is not vacuous.</summary>
    local procedure AssertPersistedMessagesSafe(Since: DateTime)
    var
        Metadata: Record AllObjWithCaption;
        TempBlob: Codeunit "Temp Blob";
        Messages: RecordRef;
        Field: FieldRef;
        InStream: InStream;
        Content: Text;
        Chunk: Text;
        Index: Integer;
        Readable: Integer;
    begin
        Metadata.SetRange("Object Type", Metadata."Object Type"::Table);
        Metadata.SetRange("Object Name", 'Message ori');
        Metadata.FindFirst();
        Messages.Open(Metadata."Object ID");
        Messages.Field(Messages.SystemCreatedAtNo()).SetFilter('>=%1', Since);
        Assert.IsTrue(Messages.FindSet(), 'The message types persisted their messages');
        repeat
            for Index := 1 to Messages.FieldCount() do begin
                Field := Messages.FieldIndex(Index);
                Content := '';
                if Field.Type = FieldType::Blob then begin
                    Field.CalcField();
                    Clear(TempBlob);
                    TempBlob.FromFieldRef(Field);
                    if TempBlob.HasValue() then begin
                        TempBlob.CreateInStream(InStream, TextEncoding::UTF8);
                        while not InStream.EOS() do begin
                            InStream.ReadText(Chunk);
                            Content += Chunk;
                        end;
                    end;
                    if Content.Contains('"status"') then
                        Readable += 1;
                end else
                    Content := Format(Field.Value, 0, 9);
                Assert.IsFalse(Content.Contains(SentinelTok), 'No sentinel in persisted message field ' + Field.Name);
            end;
        until Messages.Next() = 0;
        Messages.Close();
        Assert.IsTrue(Readable > 0, 'The persisted message bodies are readable text');
    end;

    local procedure Initialize()
    begin
        FieldInteger := 2;
        FieldBigInteger := 3;
        FieldDecimal := 4;
        FieldDate := 5;
        FieldTime := 6;
        FieldDateTime := 7;
        FieldBoolean := 8;
        FieldGuid := 9;
        FieldDuration := 10;
        FieldText := 11;
        EngineCleanup();
    end;

    local procedure NewRule(var Rule: Record "Copy Field Rule ori"; MappingId: Guid; TargetFieldNo: Integer)
    begin
        Rule."Mapping ID" := MappingId;
        Rule."Destination Field ID" := TargetFieldNo;
        Rule."Source Field ID" := 2;
        Rule.Transform := Rule.Transform::Parse;
    end;

    local procedure Parsed(MappingId: Guid; var Rule: Record "Copy Field Rule ori"; TargetFieldNo: Integer; Input: Text): Text
    var
        Check: Codeunit "Copy Mapping Check ori";
        SourceRef: RecordRef;
        TargetRef: RecordRef;
        TargetField: FieldRef;
    begin
        NewRule(Rule, MappingId, TargetFieldNo);
        SourceRef.Open(Database::"Test Copy Parse Source ori", true);
        TargetRef.Open(Database::"Test Copy Parse Target ori", true);
        SourceRef.Init();
        SourceRef.Field(2).Value := Input;
        TargetRef.Init();
        TargetField := TargetRef.Field(TargetFieldNo);
        Assert.IsTrue(Check.ApplyParse(Rule, SourceRef.Field(2), TargetField), 'The value is applied');
        exit(Format(TargetField.Value, 0, 9));
    end;

    local procedure AssertFails(MappingId: Guid; var Rule: Record "Copy Field Rule ori"; TargetFieldNo: Integer; Input: Text)
    begin
        asserterror Parsed(MappingId, Rule, TargetFieldNo, Input);
        Assert.ExpectedError(SessionText('ParseFailed: table', 'ParseFailed: tafla'));
        Assert.IsFalse(GetLastErrorText().Contains(Input), 'The error never holds the value');
    end;

    local procedure InsertRule(MappingId: Guid; SourceFieldNo: Integer; TargetFieldNo: Integer; ParseFormat: Integer; DatePattern: Text; DecimalSeparator: Text; ThousandSeparator: Text; TrueValues: Text; FalseValues: Text)
    var
        Rule: Record "Copy Field Rule ori";
    begin
        Rule."Mapping ID" := MappingId;
        Rule."Destination Field ID" := TargetFieldNo;
        Rule."Source Field ID" := SourceFieldNo;
        Rule.Transform := Rule.Transform::Parse;
        Rule."Parse Format" := "Copy Parse Format ori".FromInteger(ParseFormat);
        Rule."Date Pattern" := CopyStr(DatePattern, 1, MaxStrLen(Rule."Date Pattern"));
        Rule."Decimal Separator" := CopyStr(DecimalSeparator, 1, 1);
        Rule."Thousand Separator" := CopyStr(ThousandSeparator, 1, 1);
        Rule."True Values" := CopyStr(TrueValues, 1, MaxStrLen(Rule."True Values"));
        Rule."False Values" := CopyStr(FalseValues, 1, MaxStrLen(Rule."False Values"));
        Rule.Insert(true);
    end;

    local procedure CreateHeader(): Guid
    var
        Mapping: Record "Copy Table Mapping ori";
    begin
        Mapping.Init();
        Mapping.ID := CreateGuid();
        Mapping.Code := CopyStr('XPARSE-' + DelChr(Format(Mapping.ID, 0, 4), '=', '-'), 1, MaxStrLen(Mapping.Code));
        Mapping."Source Table ID" := Database::"Test Copy Parse Source ori";
        Mapping."Destination Table ID" := Database::"Test Copy Parse Target ori";
        Mapping."Conflict Mode" := Mapping."Conflict Mode"::InsertOrModify;
        Mapping.Insert(true);
        Commit();
        exit(Mapping.ID);
    end;

    local procedure Cleanup(MappingId: Guid)
    var
        Mapping: Record "Copy Table Mapping ori";
    begin
        if Mapping.Get(MappingId) then
            Mapping.Delete(true);
        Commit();
    end;

    local procedure EngineSetup(var Mapping: Record "Copy Table Mapping ori"; OnError: Enum "Copy On Error ori")
    var
        Source: Record "Test Copy Parse Source ori";
        Rule: Record "Copy Field Rule ori";
    begin
        Mapping.Init();
        Mapping.ID := CreateGuid();
        Mapping.Code := CopyStr('XPARSE-' + DelChr(Format(Mapping.ID, 0, 4), '=', '-'), 1, MaxStrLen(Mapping.Code));
        Mapping."Source Table ID" := Database::"Test Copy Parse Source ori";
        Mapping."Destination Table ID" := Database::"Test Copy Parse Target ori";
        Mapping."Conflict Mode" := Mapping."Conflict Mode"::InsertOrModify;
        Mapping."On Error" := OnError;
        // These Parse fixtures verify the legacy SkipRow/Stop batch contract.
        Mapping.Atomic := false;
        Mapping.Insert(true);
        Rule."Mapping ID" := Mapping.ID;
        Rule."Source Field ID" := 1;
        Rule."Destination Field ID" := 1;
        Rule.Transform := Rule.Transform::Copy;
        Rule.Insert(true);
        Clear(Rule);
        Rule."Mapping ID" := Mapping.ID;
        Rule."Source Field ID" := 2;
        Rule."Destination Field ID" := FieldDecimal;
        Rule.Transform := Rule.Transform::Parse;
        Rule."Parse Format" := Rule."Parse Format"::Pattern;
        Rule."Decimal Separator" := ',';
        Rule."Thousand Separator" := '.';
        Rule.Insert(true);
        Clear(Rule);
        Rule."Mapping ID" := Mapping.ID;
        Rule."Source Field ID" := 3;
        Rule."Destination Field ID" := FieldDate;
        Rule.Transform := Rule.Transform::Parse;
        Rule."Parse Format" := Rule."Parse Format"::Pattern;
        Rule."Date Pattern" := 'd.M.yyyy';
        Rule.Insert(true);
        AddSource(Source, 'R1', '1.234,56', '31.12.2026');
        AddSource(Source, 'R2', '', '');
        AddSource(Source, 'R3', SentinelTok, '1.1.2026');
        Commit();
    end;

    local procedure AddSource(var Source: Record "Test Copy Parse Source ori"; RowCode: Code[20]; Amount: Text; WhenText: Text)
    begin
        Source.Init();
        Source.Code := RowCode;
        Source.Amount := CopyStr(Amount, 1, MaxStrLen(Source.Amount));
        Source."When Text" := CopyStr(WhenText, 1, MaxStrLen(Source."When Text"));
        Source.Insert();
    end;

    local procedure EngineCleanup()
    var
        Mapping: Record "Copy Table Mapping ori";
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Issue: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori";
        KeyMap: Record Origo.Bifrost.Orchestrator."Copy Key Map ori";
        Source: Record "Test Copy Parse Source ori";
        Target: Record "Test Copy Parse Target ori";
    begin
        Mapping.SetRange("Source Table ID", Database::"Test Copy Parse Source ori");
        if Mapping.FindSet() then
            repeat
                CopyRun.SetRange("Mapping ID", Mapping.ID);
                if CopyRun.FindSet() then
                    repeat
                        Issue.SetRange("Run ID", CopyRun.ID);
                        Issue.DeleteAll();
                    until CopyRun.Next() = 0;
                CopyRun.DeleteAll();
                KeyMap.SetRange("Mapping ID", Mapping.ID);
                KeyMap.DeleteAll();
                Mapping.Delete(true);
            until Mapping.Next() = 0;
        Source.DeleteAll();
        Target.DeleteAll();
        Commit();
    end;

    local procedure AssertNoLeak(RunId: Guid)
    var
        CopyRun: Record Origo.Bifrost.Orchestrator."Copy Table Run ori";
        Issue: Record Origo.Bifrost.Orchestrator."Copy Table Run Issue ori";
        Row: RecordRef;
        Index: Integer;
    begin
        CopyRun.Get(RunId);
        Row.GetTable(CopyRun);
        for Index := 1 to Row.FieldCount() do
            Assert.IsFalse(Format(Row.FieldIndex(Index).Value, 0, 9).Contains(SentinelTok), 'No sentinel in the run');
        Issue.SetRange("Run ID", RunId);
        if Issue.FindSet() then
            repeat
                Row.GetTable(Issue);
                for Index := 1 to Row.FieldCount() do
                    Assert.IsFalse(Format(Row.FieldIndex(Index).Value, 0, 9).Contains(SentinelTok), 'No sentinel in the issues');
            until Issue.Next() = 0;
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
