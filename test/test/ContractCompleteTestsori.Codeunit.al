namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.TestLibraries.Utilities;

/// <summary>
/// Completeness guard for the message type contracts and discovery texts of Bifrost Orchestrator, in the
/// shape of Foundation's contract tests. It walks every message type of this app (the enum values named
/// Orchestrator.*, Help.Orchestrator.Get and Sales.OrderConfirmation.Pdf/Purchase.Order.Pdf) and fails when a type lacks a required chapter, declares an
/// error without a code, an effect that disagrees with its direction, an example that is not a real request,
/// AL object names in its help text, or discovery texts that are missing, shared with a sibling or not
/// translated into Icelandic.
/// </summary>
codeunit 96441 "Contract Complete Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";

    [Test]
    procedure TheGuardSeesEveryOrchestratorType()
    begin
        // [SCENARIO] The guard enumerates the types of this app from the enum, so a new type is checked without a list to maintain.
        Assert.IsTrue(OrchestratorTypes().Count() >= 24, 'At least the 24 released types are found');
    end;

    [Test]
    procedure EveryType_DeclaresTheRequiredChapters()
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Contract: JsonObject;
        Chapter: Text;
        TypeName: Text;
        Required: List of [Text];
        Ordinal: Integer;
    begin
        // [SCENARIO] Every type answers with an envelope, response, errors, effect, metering, related, examples, overview and notes;
        // parameters unless it reads none; a target when it reads subject.
        Required.AddRange('envelope', 'response', 'errors', 'effect', 'metering', 'related', 'examples', 'overview', 'notes');
        foreach Ordinal in OrchestratorTypes() do begin
            TypeName := NameOf(Ordinal);
            Assert.IsTrue(ContractMgt.GetContract(TypeOf(Ordinal), Contract), TypeName + ' has a contract');
            foreach Chapter in Required do
                Assert.IsTrue(Contract.Contains(Chapter), TypeName + ' declares ' + Chapter);
            if not TypeReadsNoParameters(TypeName) then
                Assert.IsTrue(Contract.Contains('parameters'), TypeName + ' declares parameters');
            if SubjectTypes().Contains(TypeName) then
                Assert.IsTrue(Contract.Contains('target'), TypeName + ' reads subject, so it declares a target');
        end;
    end;

    [Test]
    procedure EveryType_EnvelopeStatesSubjectStrictAndContentType()
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Contract: JsonObject;
        Envelope: JsonObject;
        Subject: JsonObject;
        Strict: JsonObject;
        Token: JsonToken;
        TypeName: Text;
        ExpectedUse: Text;
        Ordinal: Integer;
    begin
        // [SCENARIO] The envelope says whether subject is read (only the types that read it say optional), carries the root
        // option strict that Foundation honours, and names the content type of the answer.
        foreach Ordinal in OrchestratorTypes() do begin
            TypeName := NameOf(Ordinal);
            Assert.IsTrue(ContractMgt.GetContract(TypeOf(Ordinal), Contract), TypeName + ' has a contract');
            Contract.Get('envelope', Token);
            Envelope := Token.AsObject();
            Envelope.Get('subject', Token);
            Subject := Token.AsObject();
            ExpectedUse := 'notUsed';
            if SubjectTypes().Contains(TypeName) then
                ExpectedUse := 'optional';
            Assert.AreEqual(ExpectedUse, TextOf(Subject, 'use'), TypeName + ' subject use');
            if ExpectedUse = 'optional' then begin
                Assert.IsTrue(Subject.Contains('forms'), TypeName + ' lists the subject forms');
                Assert.AreNotEqual('', TextOf(Subject, 'description'), TypeName + ' says what subject identifies');
            end;
            Assert.IsTrue(Envelope.Get('strict', Token), TypeName + ' declares strict');
            Strict := Token.AsObject();
            Assert.AreEqual('boolean', TextOf(Strict, 'type'), TypeName + ' strict type');
            Assert.IsTrue(Strict.Contains('default'), TypeName + ' strict default');
            Assert.AreEqual('1.0', TextOf(Envelope, 'version'), TypeName + ' version');
            Assert.AreNotEqual('', TextOf(Envelope, 'contentType'), TypeName + ' content type');
            Assert.IsTrue(Envelope.Contains('dataRequired'), TypeName + ' states dataRequired');
        end;
    end;

    [Test]
    procedure EveryType_ParametersAndResponseFieldsAreDescribed()
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Contract: JsonObject;
        Response: JsonObject;
        Entry: JsonToken;
        Token: JsonToken;
        TypeName: Text;
        Ordinal: Integer;
    begin
        // [SCENARIO] Every declared parameter and every response field has a name, a JSON type and a description.
        foreach Ordinal in OrchestratorTypes() do begin
            TypeName := NameOf(Ordinal);
            Assert.IsTrue(ContractMgt.GetContract(TypeOf(Ordinal), Contract), TypeName + ' has a contract');
            if Contract.Get('parameters', Token) then
                foreach Entry in Token.AsArray() do begin
                    Assert.AreNotEqual('', TextOf(Entry.AsObject(), 'name'), TypeName + ' parameter name');
                    Assert.AreNotEqual('', TextOf(Entry.AsObject(), 'type'), TypeName + ' parameter ' + TextOf(Entry.AsObject(), 'name') + ' type');
                    Assert.AreNotEqual('', TextOf(Entry.AsObject(), 'description'), TypeName + ' parameter ' + TextOf(Entry.AsObject(), 'name') + ' description');
                end;
            Contract.Get('response', Token);
            Response := Token.AsObject();
            Assert.AreNotEqual('', TextOf(Response, 'contentType'), TypeName + ' response content type');
            Response.Get('fields', Token);
            Assert.IsTrue(Token.AsArray().Count() > 0, TypeName + ' lists response fields');
            foreach Entry in Token.AsArray() do begin
                Assert.AreNotEqual('', TextOf(Entry.AsObject(), 'name'), TypeName + ' response field name');
                Assert.AreNotEqual('', TextOf(Entry.AsObject(), 'type'), TypeName + ' response field ' + TextOf(Entry.AsObject(), 'name') + ' type');
                Assert.AreNotEqual('', TextOf(Entry.AsObject(), 'description'), TypeName + ' response field ' + TextOf(Entry.AsObject(), 'name') + ' description');
            end;
        end;
    end;

    [Test]
    procedure EveryType_EachErrorHasACodeOrATextAndTheStepToTake()
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        ErrorCode: Enum "Bifrost Error Code ori";
        Contract: JsonObject;
        Entry: JsonToken;
        Token: JsonToken;
        TypeName: Text;
        Ordinal: Integer;
    begin
        // [SCENARIO] Every error entry names a Bifrost Error Code (or, without one, the text it answers with), says when it is
        // returned and what to do about it.
        foreach Ordinal in OrchestratorTypes() do begin
            TypeName := NameOf(Ordinal);
            Assert.IsTrue(ContractMgt.GetContract(TypeOf(Ordinal), Contract), TypeName + ' has a contract');
            Contract.Get('errors', Token);
            Assert.IsTrue(Token.AsArray().Count() > 0, TypeName + ' lists errors');
            foreach Entry in Token.AsArray() do begin
                if Entry.AsObject().Contains('code') then
                    Assert.IsTrue(ErrorCode.Names().Contains(TextOf(Entry.AsObject(), 'code')), TypeName + ' error code ' + TextOf(Entry.AsObject(), 'code') + ' is a Bifrost Error Code')
                else
                    Assert.AreNotEqual('', TextOf(Entry.AsObject(), 'error'), TypeName + ' an error without a code carries its text');
                Assert.AreNotEqual('', TextOf(Entry.AsObject(), 'when'), TypeName + ' error says when');
                Assert.AreNotEqual('', TextOf(Entry.AsObject(), 'fix'), TypeName + ' error says what to do');
            end;
        end;
    end;

    [Test]
    procedure EveryType_EffectMatchesTheDirection()
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        MessageTypeInterface: Interface "Msg Interface ori";
        Direction: Enum "Msg Direction ori";
        Contract: JsonObject;
        Effect: JsonObject;
        Token: JsonToken;
        TypeName: Text;
        EffectName: Text;
        Ordinal: Integer;
    begin
        // [SCENARIO] Reads are Outbound and writes are Inbound or Both. Report.Get may insert a preset,
        // and Workspace.Preview commits a nested dispatch; both declare Both (#117, Gunnar H2).
        foreach Ordinal in OrchestratorTypes() do begin
            TypeName := NameOf(Ordinal);
            Assert.IsTrue(ContractMgt.GetContract(TypeOf(Ordinal), Contract), TypeName + ' has a contract');
            Contract.Get('effect', Token);
            Effect := Token.AsObject();
            EffectName := TextOf(Effect, 'effect');
            Assert.IsTrue(EffectName in ['read', 'write', 'irreversible'], TypeName + ' effect ' + EffectName + ' is read, write or irreversible');
            Assert.AreNotEqual('', TextOf(Effect, 'changes'), TypeName + ' says what it changes');
            Assert.IsTrue(Effect.Get('idempotent', Token), TypeName + ' states idempotent');
            Assert.IsTrue(Token.IsValue(), TypeName + ' idempotent is a value');
            MessageTypeInterface := TypeOf(Ordinal);
            Direction := MessageTypeInterface.GetMessageDirection();
            case true of
                TypeName = 'Orchestrator.Report.Get':
                    Assert.IsTrue(Direction = Direction::Both, TypeName + ' is Both');
                TypeName = 'Orchestrator.Workspace.Preview':
                    Assert.IsTrue(Direction = Direction::Both, TypeName + ' is Both');
                EffectName = 'read':
                    Assert.IsTrue(Direction = Direction::Outbound, TypeName + ' reads, so it is Outbound');
                else
                    Assert.IsTrue(Direction = Direction::Inbound, TypeName + ' writes, so it is Inbound');
            end;
        end;
    end;

    [Test]
    procedure EveryType_ExamplesAreRealRequestsAndAnswers()
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Contract: JsonObject;
        Entry: JsonToken;
        Token: JsonToken;
        Request: JsonObject;
        TypeName: Text;
        Ordinal: Integer;
    begin
        // [SCENARIO] Every type has at least one example whose request is a JSON object of its own type and whose answer is a JSON object.
        foreach Ordinal in OrchestratorTypes() do begin
            TypeName := NameOf(Ordinal);
            Assert.IsTrue(ContractMgt.GetContract(TypeOf(Ordinal), Contract), TypeName + ' has a contract');
            Contract.Get('examples', Token);
            Assert.IsTrue(Token.AsArray().Count() > 0, TypeName + ' has an example');
            foreach Entry in Token.AsArray() do begin
                Assert.AreNotEqual('', TextOf(Entry.AsObject(), 'title'), TypeName + ' example title');
                Assert.IsTrue(Entry.AsObject().Get('request', Token), TypeName + ' example request');
                Assert.IsTrue(Token.IsObject(), TypeName + ' example request is a JSON object');
                Request := Token.AsObject();
                Assert.AreEqual(TypeName, TextOf(Request, 'type'), TypeName + ' example request names its own type');
                Assert.IsTrue(Entry.AsObject().Get('response', Token), TypeName + ' example response');
                Assert.IsTrue(Token.IsObject(), TypeName + ' example response is a JSON object');
            end;
        end;
    end;

    [Test]
    procedure EveryType_RelatedAndWorkflowNameRealTypes()
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Contract: JsonObject;
        Entry: JsonToken;
        Token: JsonToken;
        Steps: JsonToken;
        TypeName: Text;
        Ordinal: Integer;
    begin
        // [SCENARIO] Related entries and workflow steps say why and name another type; Foundation refuses an unknown name when the
        // contract is built, so building every contract proves the names exist.
        foreach Ordinal in OrchestratorTypes() do begin
            TypeName := NameOf(Ordinal);
            Assert.IsTrue(ContractMgt.GetContract(TypeOf(Ordinal), Contract), TypeName + ' has a contract');
            Contract.Get('related', Token);
            Assert.IsTrue(Token.AsArray().Count() > 0, TypeName + ' has a related type');
            foreach Entry in Token.AsArray() do begin
                Assert.AreNotEqual('', TextOf(Entry.AsObject(), 'name'), TypeName + ' related name');
                Assert.AreNotEqual(TypeName, TextOf(Entry.AsObject(), 'name'), TypeName + ' is not related to itself');
                Assert.AreNotEqual('', TextOf(Entry.AsObject(), 'useInsteadWhen'), TypeName + ' related reason');
            end;
            if Contract.Get('workflow', Token) then begin
                Token.AsObject().Get('steps', Steps);
                Assert.IsTrue(Steps.AsArray().Count() > 0, TypeName + ' workflow has steps');
                foreach Entry in Steps.AsArray() do begin
                    Assert.AreNotEqual('', TextOf(Entry.AsObject(), 'messageType'), TypeName + ' workflow step type');
                    Assert.AreNotEqual('', TextOf(Entry.AsObject(), 'purpose'), TypeName + ' workflow step purpose');
                end;
            end;
        end;
    end;

    [Test]
    procedure EveryType_HelpTextHasEnoughSubstanceAndNoAlObjectNames()
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Contract: JsonObject;
        Token: JsonToken;
        TypeName: Text;
        ChapterText: Text;
        Chapter: Text;
        Ordinal: Integer;
    begin
        // [SCENARIO] Overview and notes are real text, and no chapter other than errors and metering names an AL object (a name that ends in ori).
        // The errors chapter keeps the table names a caller types as tableName in Data.Records.Get.
        foreach Ordinal in OrchestratorTypes() do begin
            TypeName := NameOf(Ordinal);
            Assert.IsTrue(ContractMgt.GetContract(TypeOf(Ordinal), Contract), TypeName + ' has a contract');
            Contract.Get('overview', Token);
            Assert.IsTrue(StrLen(Token.AsValue().AsText()) >= 100, TypeName + ' overview says what the type does and when to use it');
            Contract.Get('notes', Token);
            Assert.IsTrue(StrLen(Token.AsValue().AsText()) >= 40, TypeName + ' notes are real text');
            Contract.Remove('errors');
            Contract.Remove('metering');
            foreach Chapter in Contract.Keys() do begin
                Contract.Get(Chapter, Token);
                Token.WriteTo(ChapterText);
                Assert.IsFalse(NamesAnAlObject(ChapterText), TypeName + ' chapter ' + Chapter + ' names an AL object');
            end;
        end;
    end;

    [Test]
    procedure EveryType_DiscoveryTextsExistAndAreTranslated()
    var
        MessageTypeInterface: Interface "Msg Interface ori";
        Discovery: Interface "Msg Discovery ori";
        PreviousLanguage: Integer;
        TypeName: Text;
        Description: Text;
        Selection: Text;
        Keywords: Text;
        IcelandicDescription: Text;
        IcelandicSelection: Text;
        IcelandicKeywords: Text;
        Ordinal: Integer;
    begin
        // [SCENARIO] Every type has a description, a selection description of its own (not the description again) and at least
        // three keywords, and the three texts have an Icelandic translation.
        PreviousLanguage := GlobalLanguage();
        foreach Ordinal in OrchestratorTypes() do begin
            TypeName := NameOf(Ordinal);
            MessageTypeInterface := TypeOf(Ordinal);
            Discovery := TypeOf(Ordinal);
            GlobalLanguage(1033);
            Description := MessageTypeInterface.GetDescription();
            Selection := Discovery.GetSelectionDescription();
            Keywords := Discovery.GetKeywords();
            GlobalLanguage(1039);
            IcelandicDescription := MessageTypeInterface.GetDescription();
            IcelandicSelection := Discovery.GetSelectionDescription();
            IcelandicKeywords := Discovery.GetKeywords();
            GlobalLanguage(PreviousLanguage);

            Assert.AreNotEqual('', Description, TypeName + ' description');
            Assert.AreNotEqual('', Selection, TypeName + ' selection description');
            Assert.AreNotEqual(Description, Selection, TypeName + ' selection description separates it from its siblings');
            Assert.IsTrue(Keywords.Split(',').Count() >= 3, TypeName + ' has at least three keywords');
            Assert.AreNotEqual(Description, IcelandicDescription, TypeName + ' description has an is-IS target');
            Assert.AreNotEqual(Selection, IcelandicSelection, TypeName + ' selection description has an is-IS target');
            Assert.AreNotEqual(Keywords, IcelandicKeywords, TypeName + ' keywords have an is-IS target');
            Assert.AreNotEqual('', IcelandicDescription, TypeName + ' is-IS description');
            Assert.AreNotEqual('', IcelandicSelection, TypeName + ' is-IS selection description');
            Assert.AreNotEqual('', IcelandicKeywords, TypeName + ' is-IS keywords');
        end;
        GlobalLanguage(PreviousLanguage);
    end;

    /// <summary>Issue #309 AC03: RetireBlockStepNoForce, in both help languages.</summary>
    [Test]
    procedure Scenario_AC03_RetireBlockStepNoForce()
    begin
        // Story #309, AC03 | Time: Today()/WorkDate() unused | Risk: None; read-only help.
        VerifyForceGuidance(1033, 3);
        VerifyForceGuidance(1039, 3);
    end;

    /// <summary>Issue #309 AC04: RetireResumeNoForce, in both help languages.</summary>
    [Test]
    procedure Scenario_AC04_RetireResumeNoForce()
    begin
        // Story #309, AC04 | Time: Today()/WorkDate() unused | Risk: None; read-only help.
        VerifyForceGuidance(1033, 4);
        VerifyForceGuidance(1039, 4);
    end;

    /// <summary>Issue #309 AC05: ScheduleWorkflowNoForce, in both help languages.</summary>
    [Test]
    procedure Scenario_AC05_ScheduleWorkflowNoForce()
    begin
        // Story #309, AC05 | Time: Today()/WorkDate() unused | Risk: None; read-only help.
        VerifyForceGuidance(1033, 5);
        VerifyForceGuidance(1039, 5);
    end;

    /// <summary>Issue #309 AC06: ScheduleNotesNoForce, in both help languages.</summary>
    [Test]
    procedure Scenario_AC06_ScheduleNotesNoForce()
    begin
        // Story #309, AC06 | Time: Today()/WorkDate() unused | Risk: None; read-only help.
        VerifyForceGuidance(1033, 6);
        VerifyForceGuidance(1039, 6);
    end;

    /// <summary>Issue #309 AC07: DataReferenceNoForce, in both help languages.</summary>
    [Test]
    procedure Scenario_AC07_DataReferenceNoForce()
    begin
        // Story #309, AC07 | Time: Today()/WorkDate() unused | Risk: None; read-only help.
        VerifyForceGuidance(1033, 7);
        VerifyForceGuidance(1039, 7);
    end;

    /// <summary>Issue #309 AC08: PlainForceFactKept, in both help languages.</summary>
    [Test]
    procedure Scenario_AC08_PlainForceFactKept()
    begin
        // Story #309, AC08 | Time: Today()/WorkDate() unused | Risk: None; read-only help.
        VerifyForceGuidance(1033, 8);
        VerifyForceGuidance(1039, 8);
    end;

    /// <summary>Issue #309 AC09: NoForceSuggestionGuard, in both help languages.</summary>
    [Test]
    procedure Scenario_AC09_NoForceSuggestionGuard()
    begin
        // Story #309, AC09 | Time: Today()/WorkDate() unused | Risk: None; read-only help.
        VerifyForceGuidance(1033, 9);
        VerifyForceGuidance(1039, 9);
    end;

    /// <summary>Issue #309 AC10: MatcherRejectsBacktickForce, in both help languages.</summary>
    [Test]
    procedure Scenario_AC10_MatcherRejectsBacktickForce()
    begin
        // Story #309, AC10 | Time: Today()/WorkDate() unused | Risk: None; read-only help.
        VerifyForceGuidance(1033, 10);
        VerifyForceGuidance(1039, 10);
    end;

    /// <summary>Issue #309 AC11: MatcherRejectsJsonForce, in both help languages.</summary>
    [Test]
    procedure Scenario_AC11_MatcherRejectsJsonForce()
    begin
        // Story #309, AC11 | Time: Today()/WorkDate() unused | Risk: None; read-only help.
        VerifyForceGuidance(1033, 11);
        VerifyForceGuidance(1039, 11);
    end;

    /// <summary>Issue #309 AC12: MatcherAllowsPlainFact, in both help languages.</summary>
    [Test]
    procedure Scenario_AC12_MatcherAllowsPlainFact()
    begin
        // Story #309, AC12 | Time: Today()/WorkDate() unused | Risk: None; read-only help.
        VerifyForceGuidance(1033, 12);
        VerifyForceGuidance(1039, 12);
    end;

    local procedure VerifyForceGuidance(LanguageId: Integer; ScenarioNo: Integer)
    var
        PreviousLanguage: Integer;
        FailureText: Text;
    begin
        // [GIVEN] Help in the requested language without seeded business data.
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        // [WHEN] Inspect the changed guidance and restore language even after a failed assertion.
        if not TryVerifyForceGuidance(ScenarioNo) then
            FailureText := GetLastErrorText();
        GlobalLanguage(PreviousLanguage);
        if FailureText <> '' then
            Error(FailureText);
    end;

    [TryFunction]
    local procedure TryVerifyForceGuidance(ScenarioNo: Integer)
    var
        Help: Codeunit "Help ori";
        ScheduleMessage: Codeunit "SE Schedule Msg ori";
        Workflow: JsonObject;
        Overview: Text;
        SectionText: Text;
        Heading: Text;
    begin
        Overview := Help.GetOverview();
        case ScenarioNo of
            3, 4:
                begin
                    Heading := '### Retiring a playbook';
                    if GlobalLanguage() = 1039 then
                        Heading := '### Taka verkflæði úr notkun';
                    SectionText := ForceHelpSection(Overview, Heading, '## Using LLM.Prompt.Complete');
                    if ScenarioNo = 3 then
                        SectionText := ForceHelpSection(SectionText, '1. Block every scheduled entry', '2. Find and resolve')
                    else begin
                        SectionText := CopyStr(SectionText, StrPos(SectionText, 'To resume instead of retiring'));
                        Assert.IsTrue(SectionText.Contains('SystemId'), 'Resume keeps the SystemId distinction');
                    end;
                    AssertAdministratorGuidance(SectionText);
                end;
            5:
                begin
                    Assert.IsTrue(ScheduleMessage.GetWorkflow(Workflow), 'Scheduling has a workflow');
                    Workflow.WriteTo(SectionText);
                    AssertAdministratorGuidance(SectionText);
                    Assert.IsTrue(SectionText.Contains('Blocked = false'), 'Workflow describes unblocking');
                    Assert.IsTrue(SectionText.Contains('SystemId'), 'Workflow keeps SystemId');
                end;
            6:
                begin
                    Assert.IsTrue(ScheduleMessage.GetNotes(SectionText), 'Scheduling has notes');
                    AssertAdministratorGuidance(SectionText);
                    Assert.IsTrue(SectionText.Contains('Blocked = false'), 'Notes describe unblocking');
                    Assert.IsTrue(SectionText.Contains('SystemId'), 'Notes keep SystemId');
                end;
            7:
                begin
                    SectionText := CopyStr(Overview, StrPos(Overview, '#### Scheduled Entry ori'));
                    AssertAdministratorGuidance(SectionText);
                    Assert.IsFalse(IsForceSuggestion(Overview), 'Data reference must not suggest force');
                    Assert.IsTrue(Overview.Contains('| `Job Queue Entry` | write restricted |'), 'Queue writes remain restricted');
                    Assert.IsTrue(SectionText.Contains('change log write guard'), 'Generic writes retain their guard');
                end;
            8:
                begin
                    Assert.IsTrue(Overview.Contains('Field 110: writable through Data.Records.Set for an approved source in setup mode. Otherwise use Orchestrator.Playbook.Schedule or the Scheduled Entry card, even with force'), 'Field 110 plain restriction fact is preserved');
                    Assert.IsTrue(Overview.Contains('Field 140: not writable through Data.Records.Set, even with force. Use the Scheduled Entry card'), 'Field 140 plain restriction fact is preserved');
                end;
            9:
                VerifyAllContractsNoForce(Overview);
            10:
                Assert.IsTrue(IsForceSuggestion('To resume instead of retiring, clear `Blocked = false` on the same schedule row with authorized `force`'), 'Reject the original backtick guidance');
            11:
                begin
                    Assert.IsTrue(IsForceSuggestion('{"force": true}'), 'Reject JSON force suggestion');
                    Assert.IsTrue(IsForceSuggestion('Set **force** = true'), 'Reject Markdown and equals suggestion');
                    Assert.IsTrue(IsForceSuggestion('force true'), 'Reject space-separated suggestion');
                    Assert.IsTrue(IsForceSuggestion('resend with force'), 'Reject resend guidance');
                    Assert.IsTrue(IsForceSuggestion('retry with force'), 'Reject retry guidance');
                    Assert.IsTrue(IsForceSuggestion('again with force'), 'Reject repeat guidance');
                    Assert.IsTrue(IsForceSuggestion('Obtain BIFROST Force ori'), 'Reject permission-set suggestion');
                end;
            12:
                begin
                    Assert.IsFalse(IsForceSuggestion('not writable through Data.Records.Set, even with force'), 'Allow a plain restriction fact');
                    Assert.IsFalse(IsForceSuggestion('force restart'), 'Allow the existing restart keyword');
                    Assert.IsFalse(IsForceSuggestion(''), 'Empty guidance contains no suggestion');
                end;
        end;
    end;

    local procedure VerifyAllContractsNoForce(Overview: Text)
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Contract: JsonObject;
        Token: JsonToken;
        Chapters: List of [Text];
        Chapter: Text;
        ChapterText: Text;
        Ordinal: Integer;
    begin
        // [THEN] Cover all guidance, leaving parameter documentation and discovery keywords factual.
        Assert.IsFalse(IsForceSuggestion(Overview), 'Help overview must not suggest force');
        Chapters.AddRange('overview', 'nextStep', 'errors', 'warnings', 'workflow', 'notes', 'examples', 'response');
        foreach Ordinal in OrchestratorTypes() do begin
            Assert.IsTrue(ContractMgt.GetContract(TypeOf(Ordinal), Contract), NameOf(Ordinal) + ' has a contract');
            foreach Chapter in Chapters do
                if Contract.Get(Chapter, Token) then begin
                    Token.WriteTo(ChapterText);
                    Assert.IsFalse(IsForceSuggestion(ChapterText), NameOf(Ordinal) + ' ' + Chapter + ' must not suggest force');
                end;
        end;
    end;

    local procedure AssertAdministratorGuidance(Guidance: Text)
    begin
        // The Schedule notes, errors and effect are translated; the other chapters stay English at 1039.
        if Guidance.Contains('stjórnanda') then begin
            Assert.IsTrue(Guidance.Contains('Scheduled Entry Card'), 'Name the administrator page');
            Assert.IsFalse(IsForceSuggestion(Guidance), 'Guidance must not suggest force');
            exit;
        end;
        Assert.IsTrue(Guidance.Contains('Scheduled Entry Card in Business Central'), 'Name the administrator page');
        Assert.IsTrue(Guidance.Contains('administrator'), 'Name the administrator');
        Assert.IsFalse(IsForceSuggestion(Guidance), 'Guidance must not suggest force');
    end;

    local procedure ForceHelpSection(Overview: Text; StartHeading: Text; EndHeading: Text): Text
    var
        SectionText: Text;
        EndPosition: Integer;
    begin
        Assert.IsTrue(Overview.Contains(StartHeading), 'Section starts at ' + StartHeading);
        SectionText := CopyStr(Overview, StrPos(Overview, StartHeading));
        EndPosition := StrPos(SectionText, EndHeading);
        Assert.IsTrue(EndPosition > 0, 'Section ends at ' + EndHeading);
        exit(CopyStr(SectionText, 1, EndPosition - 1));
    end;

    local procedure IsForceSuggestion(Value: Text): Boolean
    var
        Normalized: Text;
        Character: Char;
        Patterns: List of [Text];
        Pattern: Text;
        Index: Integer;
    begin
        Value := LowerCase(Value);
        // Strip Markdown/JSON quoting and collapse all whitespace before matching.
        for Index := 1 to StrLen(Value) do begin
            Character := Value[Index];
            if Character in [9, 10, 13, 32] then begin
                if (Normalized <> '') and not Normalized.EndsWith(' ') then
                    Normalized += ' ';
            end else
                if not (Character in [34, 42, 96]) then
                    Normalized += CopyStr(Value, Index, 1);
        end;
        Normalized := Normalized.Replace(' :', ':').Replace(': ', ':').Replace(' =', '=').Replace('= ', '=');
        Patterns.AddRange('force true', 'force:true', 'force=true', 'authorized force', 'bifrost force', 'resend with force', 'retry with force', 'again with force');
        foreach Pattern in Patterns do
            if Normalized.Contains(Pattern) then
                exit(true);
        exit(false);
    end;

    local procedure OrchestratorTypes() Ordinals: List of [Integer]
    var
        MessageType: Enum "Message Type ori";
        Names: List of [Text];
        Values: List of [Integer];
        Index: Integer;
    begin
        Names := MessageType.Names();
        Values := MessageType.Ordinals();
        for Index := 1 to Names.Count() do
            if Names.Get(Index).StartsWith('Orchestrator.') or
               (Names.Get(Index) in ['Help.Orchestrator.Get', 'Sales.OrderConfirmation.Pdf', 'Purchase.Order.Pdf', 'Purchase.Order.Send', 'Sales.Quote.Send', 'Sales.OrderConfirmation.Send'])
            then
                Ordinals.Add(Values.Get(Index));
    end;

    local procedure TypeOf(Ordinal: Integer): Enum "Message Type ori"
    begin
        exit(Enum::"Message Type ori".FromInteger(Ordinal));
    end;

    local procedure NameOf(Ordinal: Integer): Text
    var
        MessageType: Enum "Message Type ori";
    begin
        exit(MessageType.Names().Get(MessageType.Ordinals().IndexOf(Ordinal)));
    end;

    /// <summary>The types whose code reads Argument.Subject (as a GUID, an outbox id or a playbook code).</summary>
    local procedure SubjectTypes() Names: List of [Text]
    begin
        Names.AddRange('Orchestrator.Entry.Run', 'Orchestrator.Entry.Restart', 'Orchestrator.Entry.Register', 'Orchestrator.Entry.Schedule',
            'Orchestrator.JobQueueEntry.Restart', 'Orchestrator.JobQueueEntry.RestartIfNeeded',
            'Orchestrator.Playbook.Run', 'Orchestrator.Playbook.Schedule', 'Orchestrator.Playbook.Enqueue', 'Orchestrator.Playbook.Verify',
            'Orchestrator.Email.Send', 'Sales.OrderConfirmation.Pdf', 'Purchase.Order.Pdf',
            'Purchase.Order.Send', 'Sales.Quote.Send', 'Sales.OrderConfirmation.Send');
    end;

    local procedure TypeReadsNoParameters(TypeName: Text): Boolean
    begin
        exit(TypeName in ['Orchestrator.Status.Get', 'Orchestrator.Status.Restart', 'Orchestrator.Status.RestartIfNeeded', 'Help.Orchestrator.Get']);
    end;

    local procedure TextOf(Entry: JsonObject; PropertyName: Text): Text
    var
        Token: JsonToken;
    begin
        if Entry.Get(PropertyName, Token) then
            if Token.IsValue() then
                exit(Token.AsValue().AsText());
    end;

    /// <summary>True when the text holds a word ori that ends an AL object name, such as "Scheduled Entry ori".</summary>
    local procedure NamesAnAlObject(Value: Text): Boolean
    var
        Remaining: Text;
        Following: Text;
        Position: Integer;
    begin
        Remaining := Value;
        repeat
            Position := StrPos(Remaining, ' ori');
            if Position = 0 then
                exit(false);
            if StrLen(Remaining) = Position + 3 then
                exit(true);
            Following := CopyStr(Remaining, Position + 4, 1);
            if not IsWordCharacter(Following) then
                exit(true);
            Remaining := CopyStr(Remaining, Position + 4);
        until false;
    end;

    local procedure IsWordCharacter(Character: Text): Boolean
    begin
        exit((UpperCase(Character) <> LowerCase(Character)) or (StrPos('0123456789', Character) > 0));
    end;
}
