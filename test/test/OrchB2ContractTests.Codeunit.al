namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.TestLibraries.Utilities;

/// <summary>
/// Contract and discovery conformance tests for Batch 2 message types.
/// </summary>
codeunit 96453 "Orch B2 Contract Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";

    [Test]
    procedure Batch2MessagesHaveContractChaptersAndDiscovery()
    begin
        AssertContract("Message Type ori"::"Orchestrator.Report.List", 'Orchestrator.Report.List');
        AssertContract("Message Type ori"::"Orchestrator.Report.Get", 'Orchestrator.Report.Get');
        AssertContract("Message Type ori"::"Orchestrator.Report.SaveAs", 'Orchestrator.Report.SaveAs');
        AssertContract("Message Type ori"::"Orchestrator.Report.Run", 'Orchestrator.Report.Run');
        AssertContract("Message Type ori"::"Orchestrator.Workspace.Preview", 'Orchestrator.Workspace.Preview');
        AssertContract("Message Type ori"::"Orchestrator.ReportLayout.Set", 'Orchestrator.ReportLayout.Set');
        AssertContract("Message Type ori"::"Orchestrator.ReportLayout.List", 'Orchestrator.ReportLayout.List');
        AssertContract("Message Type ori"::"Orchestrator.ReportLayout.Get", 'Orchestrator.ReportLayout.Get');
    end;

    [Test]
    procedure CommittingTypesDeclareIrreversible()
    begin
        // [SCENARIO #60] Report.Run runs caller-named batch reports that commit, so it declares irreversible
        AssertEffect("Message Type ori"::"Orchestrator.Report.Run", 'Orchestrator.Report.Run', 'irreversible', true);
        // [SCENARIO #80, #257] Preview seeds _who through a nested Help.WhoAmI.Get dispatch that commits; it never posts, so write
        AssertEffect("Message Type ori"::"Orchestrator.Workspace.Preview", 'Orchestrator.Workspace.Preview', 'write', true);
    end;

    /// <summary>Preview names the nested committed dispatch and is offered in both directions (#80, #117).</summary>
    [Test]
    procedure PreviewDisclosesNestedCommit()
    var
        Contract: Interface "Msg Contract ori";
        MessageTypeInterface: Interface "Msg Interface ori";
        Effect: JsonObject;
        Token: JsonToken;
        Notes: Text;
    begin
        // [GIVEN] The Workspace.Preview contract
        Contract := "Message Type ori"::"Orchestrator.Workspace.Preview";
        // [WHEN] Its effect and notes are read
        Assert.IsTrue(Contract.GetEffect(Effect), 'Preview declares an effect');
        Assert.IsTrue(Contract.GetNotes(Notes), 'Preview has notes');
        // [THEN] The changes text names the nested dispatch and its commit
        Assert.IsTrue(Effect.Get('changes', Token), 'changes is present');
        Assert.IsTrue(Token.AsValue().AsText().Contains('Help.WhoAmI.Get'), 'changes names the nested dispatch');
        Assert.IsTrue(Token.AsValue().AsText().Contains('commits'), 'changes discloses the commit');
        Assert.IsTrue(Notes.Contains('outer transaction'), 'notes explain why it cannot roll back');
        // [THEN] The recipient path is the address on User Setup, not the salesperson (#466)
        Assert.IsTrue(Notes.Contains('@_who.userSetup.email for recipients'), 'notes name the User Setup address for recipients');
        Assert.IsFalse(Notes.Contains('salesperson.email'), 'notes do not offer the salesperson address');
        // [THEN] Direction is stated only by the direction field (Gunnar, 2026-10-31).
        AssertPreviewNotesHaveNoDirection(1033);
        AssertPreviewNotesHaveNoDirection(1039);
        // [THEN] The committing effect is offered in both directions (#117, Gunnar H2).
        MessageTypeInterface := "Message Type ori"::"Orchestrator.Workspace.Preview";
        Assert.AreEqual("Msg Direction ori"::Both, MessageTypeInterface.GetMessageDirection(), 'Preview direction');
    end;

    /// <summary>Preview notes leave direction to its metadata in both supported languages.</summary>
    local procedure AssertPreviewNotesHaveNoDirection(LanguageId: Integer)
    var
        Contract: Interface "Msg Contract ori";
        Notes: Text;
        PreviousLanguage: Integer;
        HasNotes: Boolean;
    begin
        Contract := "Message Type ori"::"Orchestrator.Workspace.Preview";
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(LanguageId);
        HasNotes := Contract.GetNotes(Notes);
        GlobalLanguage(PreviousLanguage);
        Assert.IsTrue(HasNotes, 'Preview has notes');
        Assert.IsFalse(Notes.ToLower().Contains('direction'), 'notes do not duplicate the direction field');
        Assert.IsFalse(Notes.ToLower().Contains('stefnan'), 'Icelandic notes do not duplicate the direction field');
    end;

    [Test]
    procedure NonCommittingTypesKeepTheirEffect()
    begin
        // [SCENARIO #60, #117] ReportLayout.Set and preset-seeding Report.Get write; the other reads stay read
        AssertEffect("Message Type ori"::"Orchestrator.ReportLayout.Set", 'Orchestrator.ReportLayout.Set', 'write', false);
        AssertEffect("Message Type ori"::"Orchestrator.Report.List", 'Orchestrator.Report.List', 'read', false);
        AssertEffect("Message Type ori"::"Orchestrator.Report.Get", 'Orchestrator.Report.Get', 'write', false);
        AssertEffect("Message Type ori"::"Orchestrator.Report.SaveAs", 'Orchestrator.Report.SaveAs', 'read', false);
        AssertEffect("Message Type ori"::"Orchestrator.ReportLayout.List", 'Orchestrator.ReportLayout.List', 'read', false);
        AssertEffect("Message Type ori"::"Orchestrator.ReportLayout.Get", 'Orchestrator.ReportLayout.Get', 'read', false);
    end;

    /// <summary>Preserves every field and position of the main choice entry.</summary>
    [Test]
    procedure Scenario_AC05_Format_KeepsMainContract()
    begin
        // Story #68, AC05 | Time: independent of Today/WorkDate | Risk: #71 shared Parts helper.
        // [GIVEN] The choice entry captured from main 6413d705.
        // [WHEN] Its message contract is generated.
        // [THEN] Every entry field and its position remain unchanged; #5 adds parameters, layoutName and appId (8 entries after #320 appended output as the last entry).
        AssertChoiceParameter("Message Type ori"::"Orchestrator.Report.SaveAs", 1, 8,
            '{"name":"format","type":"string","required":false,"description":"Output format. Case-insensitive.","default":"PDF","allowed":["PDF","Excel","Word","XML"]}');
    end;

    /// <summary>Preserves every field and position of the main choice entry.</summary>
    [Test]
    procedure Scenario_AC05_LayoutFormat_KeepsMainContract()
    begin
        // Story #68, AC05 | Time: independent of Today/WorkDate | Risk: #71 shared Parts helper.
        // [GIVEN] The choice entry captured from main 6413d705.
        // [WHEN] Its message contract is generated.
        // [THEN] Every entry field and its position remain unchanged; #129 appends stagingId (7 entries),
        // #197 appends setAsDefault, clearDefault and appId (10 entries).
        AssertChoiceParameter("Message Type ori"::"Orchestrator.ReportLayout.Set", 2, 10,
            '{"name":"layoutFormat","type":"string","required":true,"description":"Layout format. Case-insensitive; RDL is stored as RDLC.","allowed":["Word","Excel","RDLC","RDL"]}');
    end;

    local procedure AssertChoiceParameter(MessageType: Enum "Message Type ori"; Index: Integer; Count: Integer; ExpectedJson: Text)
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Contract: JsonObject;
        Chapter: JsonToken;
        Entry: JsonToken;
        Expected: JsonToken;
        ActualText: Text;
        ExpectedText: Text;
    begin
        Assert.IsTrue(ContractMgt.GetContract(MessageType, Contract), 'Contract exists');
        Assert.IsTrue(Contract.Get('parameters', Chapter), 'Parameters chapter exists');
        Assert.AreEqual(Count, Chapter.AsArray().Count(), 'Parameter count matches main');
        Assert.IsTrue(Chapter.AsArray().Get(Index, Entry), 'Entry position matches main');
        Assert.IsTrue(Expected.ReadFrom(ExpectedJson), 'Valid captured main fixture');
        Entry.WriteTo(ActualText);
        Expected.WriteTo(ExpectedText);
        Assert.AreEqual(ExpectedText, ActualText, 'Choice entry matches main byte for byte');
    end;

    /// <summary>Preserves the main errors chapter for Orchestrator.Workspace.Preview.</summary>
    [Test]
    procedure Scenario_AC04_WorkspacePreview_KeepsMainErrors()
    begin
        // Story #71, AC04 | Time: independent of Today/WorkDate | Risk: shared contract helpers.
        // [GIVEN] The errors chapter captured from main 6413d705.
        // [WHEN] The current contract is generated.
        // [THEN] All entries, their order, codes and text are identical; since #257 the type is write, so Foundation adds Retryable.
        // #346 adds RecordNotFound for an unknown optional playbookCode (Architect AC6).
        AssertMainErrors("Message Type ori"::"Orchestrator.Workspace.Preview",
            '[{"code":"BusinessCentralError","error":"Business Central''s own error text","when":"initialRequest is a JSON array.","fix":"Send an object, a string that holds one, or leave initialRequest out."},{"code":"RecordNotFound","error":"No playbook has the code <playbookCode>.","when":"playbookCode is sent, but no playbook in this company has that code.","fix":"Send the code of an existing playbook, or leave playbookCode out."},{"code":"PermissionDenied","error":"Read permission denied for table 10035539.","when":"The caller has no right to read Playbook ori.","fix":"Ask an administrator to assign the permission set BIFROST Orchestr ori."},{"code":"Retryable","when":"A transient lock or deadlock caught while writing or posting. The error preserves Business Central''s original text. Uncaught errors are Retryable only for types with effect write.","fix":"Retry the same call after a few seconds; nothing was changed."}]');
    end;

    /// <summary>Preserves the main errors chapter for Orchestrator.Report.Get.</summary>
    [Test]
    procedure Scenario_AC04_ReportGet_KeepsMainErrors()
    begin
        // Story #71, AC04 | Time: independent of Today/WorkDate | Risk: shared contract helpers.
        // [GIVEN] The captured main errors plus Foundation Retryable, authorized by Gunnar on 2026-10-31 (#117);
        // #197 inserts its default-selection errors before the runtime entry.
        // [WHEN] The current contract is generated.
        // [THEN] All entries, their order, codes and text are identical.
        AssertMainErrors("Message Type ori"::"Orchestrator.Report.Get",
            '[{"code":"MissingParameter","error":"Request must include \"reportId\".","when":"data.reportId is missing.","fix":"Send the report object ID in data.reportId."},{"code":"RecordNotFound","error":"Report <reportId> not found.","when":"No report with that ID exists in Report Metadata.","fix":"Find the ID with Orchestrator.Report.List."},{"code":"InvalidParameterFormat","error":"\"reportId\" must be a whole number.","when":"data.reportId is not a whole number.","fix":"Send reportId as an integer."},{"code":"PermissionDenied","error":"Read permission denied for table 10035590.","when":"The caller has no right to read Report Request Preset ori.","fix":"Ask an administrator to assign the permission set BIFROST Orchestr ori."},{"code":"Retryable","when":"A transient lock or deadlock caught while writing or posting. The error preserves Business Central''s original text. Uncaught errors are Retryable only for types with effect write.","fix":"Retry the same call after a few seconds; nothing was changed."}]');
    end;

    /// <summary>Preserves the main errors chapter for Orchestrator.Report.List.</summary>
    [Test]
    procedure Scenario_AC04_ReportList_KeepsMainErrors()
    begin
        // Story #71, AC04 | Time: independent of Today/WorkDate | Risk: shared contract helpers.
        // [GIVEN] The errors chapter captured from main 6413d705.
        // #507 replaces the general error for processingOnly with a coded refusal.
        // [WHEN] The current contract is generated.
        // [THEN] All entries, their order, codes and text are identical.
        AssertMainErrors("Message Type ori"::"Orchestrator.Report.List",
            '[{"code":"InvalidParameterFormat","error":"\"processingOnly\" must be true or false.","when":"data.processingOnly cannot be read as true or false.","fix":"Send true, false, or leave processingOnly out."},{"code":"InvalidParameterFormat","error":"\"search\" must be text.","when":"data.search is an object or array.","fix":"Send search as text, or leave it out to list every report."}]');
    end;

    /// <summary>Preserves the main errors chapter for Orchestrator.Report.Run.</summary>
    [Test]
    procedure Scenario_AC04_ReportRun_KeepsMainErrors()
    begin
        // Story #71, AC04 | Time: independent of Today/WorkDate | Risk: shared contract helpers.
        // [GIVEN] The errors chapter captured from main 6413d705.
        // [WHEN] The current contract is generated.
        // [THEN] All entries, their order, codes and text are identical.
        AssertMainErrors("Message Type ori"::"Orchestrator.Report.Run",
            '[{"code":"MissingParameter","error":"Request must include \"reportId\".","when":"data.reportId is missing.","fix":"Send the report object ID in data.reportId."},{"code":"RecordNotFound","error":"Report <reportId> not found.","when":"No report with that ID exists in Report Metadata.","fix":"Find the ID with Orchestrator.Report.List."},{"code":"InvalidParameterFormat","error":"\"reportId\" must be a whole number.","when":"data.reportId is not a whole number.","fix":"Send reportId as an integer."},{"code":"InvalidParameter","error":"Unknown request page parameter <name> on report <reportId>.","when":"The option name is not in the selected base XML.","fix":"Use a known control name or register a report template."},{"code":"MissingParameter","error":"No request page template is registered for report <reportId>. Provide requestPageXml.","when":"Explicit parameters need a caller XML base or registered template.","fix":"Send requestPageXml containing the report options."},{"code":"InvalidParameterFormat","error":"parameters must be an object.","when":"data.parameters is not an object.","fix":"Send an object of option names and values, or leave parameters out."},{"code":"InvalidParameterFormat","error":"requestPageXml must contain ReportParameters for report <reportId> with unique option names.","when":"The base XML of data.parameters is not request page XML of this report.","fix":"Correct requestPageXml. parameter: requestPageXml."},{"code":"InvalidParameterFormat","error":"Request page parameter <name> must be a non-null scalar value.","when":"A value in data.parameters is null, an object or an array.","fix":"Send one value. parameter: parameters.<name>."},{"code":"InvalidParameter","error":"Request page option <name> is specified more than once on report <reportId>.","when":"Two names in data.parameters mean the same option.","fix":"Send the option once. parameter: parameters.<name>."},{"code":"InvalidParameter","error":"Report <reportId> produces output and cannot be run as a batch job. Use Orchestrator.Report.SaveAs instead.","when":"The report is not processing-only.","fix":"Use Orchestrator.Report.SaveAs for reports that produce output."},{"code":"BusinessCentralError","error":"Business Central''s own error text","when":"tableView is not a valid view for the report''s data item table.","fix":"Fix the view or leave it out."},{"code":"PermissionDenied","error":"Business Central''s own error text, which names the table.","when":"The report run is refused a right to a table it uses.","fix":"Ask an administrator for a permission set that gives the right to the table named in the error."}]');
    end;

    /// <summary>Preserves the main errors chapter for Orchestrator.Report.SaveAs.</summary>
    [Test]
    procedure Scenario_AC04_ReportSaveAs_KeepsMainErrors()
    begin
        // Story #71, AC04 | Time: independent of Today/WorkDate | Risk: shared contract helpers.
        // [GIVEN] The errors chapter captured from main 6413d705.
        // [WHEN] The current contract is generated.
        // [THEN] All entries, their order, codes and text are identical.
        AssertMainErrors("Message Type ori"::"Orchestrator.Report.SaveAs",
            '[{"code":"MissingParameter","error":"Request must include \"reportId\".","when":"data.reportId is missing.","fix":"Send the report object ID in data.reportId."},{"code":"RecordNotFound","error":"Report <reportId> not found.","when":"No report with that ID exists in Report Metadata.","fix":"Find the ID with Orchestrator.Report.List."},{"code":"InvalidParameterFormat","error":"\"reportId\" must be a whole number.","when":"data.reportId is not a whole number.","fix":"Send reportId as an integer."},{"code":"InvalidParameter","error":"Unknown request page parameter <name> on report <reportId>.","when":"The option name is not in the selected base XML.","fix":"Use a known control name or register a report template."},{"code":"MissingParameter","error":"No request page template is registered for report <reportId>. Provide requestPageXml.","when":"Explicit parameters need a caller XML base or registered template.","fix":"Send requestPageXml containing the report options."},{"code":"InvalidParameterFormat","error":"parameters must be an object.","when":"data.parameters is not an object.","fix":"Send an object of option names and values, or leave parameters out."},{"code":"InvalidParameterFormat","error":"requestPageXml must contain ReportParameters for report <reportId> with unique option names.","when":"The base XML of data.parameters is not request page XML of this report.","fix":"Correct requestPageXml. parameter: requestPageXml."},{"code":"InvalidParameterFormat","error":"Request page parameter <name> must be a non-null scalar value.","when":"A value in data.parameters is null, an object or an array.","fix":"Send one value. parameter: parameters.<name>."},{"code":"InvalidParameter","error":"Request page option <name> is specified more than once on report <reportId>.","when":"Two names in data.parameters mean the same option.","fix":"Send the option once. parameter: parameters.<name>."},{"code":"InvalidParameter","error":"Request page parameter <name> must be one of: <values>.","when":"A choice option of the report has a value outside its choices.","fix":"Send one of the values. parameter: parameters.<name>."},{"code":"InvalidParameter","error":"Report <reportId> is processing-only and cannot be saved.","when":"The report is a batch job that produces no document.","fix":"Use Orchestrator.Report.Run for it."},{"code":"InvalidParameter","error":"Unsupported format \"<FORMAT>\". Use PDF, Excel, Word, or XML.","when":"data.format is not one of the four formats.","fix":"Send PDF, Excel, Word or XML, or leave format out."},{"code":"BusinessCentralError","error":"Business Central''s own error text","when":"The report fails while rendering, or tableView is not a valid view.","fix":"Read the text; check the request page XML and the view."},{"code":"RecordNotFound","error":"Layout <layoutName> not found on report <reportId>.","when":"No layout with that name exists for the selected report and appId.","fix":"Send the name of a layout of this report. Orchestrator.ReportLayout.List lists them."},{"code":"InvalidParameterFormat","error":"appId must be a valid GUID.","when":"data.appId is not a valid GUID.","fix":"Send the app ID of the layout as a GUID, or leave appId out."},{"code":"InvalidParameter","error":"Unsupported output \"<output>\". Use inline or staged.","when":"data.output is not inline or staged.","fix":"Send inline or staged, or leave output out."},{"code":"PreconditionFailed","error":"The rendered file is <size> bytes, more than the <limit> bytes that can be saved. Nothing was saved.","when":"The rendered file is larger than 25 MB.","fix":"Narrow the report with tableView or the request page options so the file is smaller, or split it into several calls."},{"code":"PermissionDenied","error":"Business Central''s own error text, which names the table.","when":"The report run is refused a right to a table it uses.","fix":"Ask an administrator for a permission set that gives the right to the table named in the error."}]');
    end;

    /// <summary>Preserves the main errors chapter for Orchestrator.ReportLayout.Set.</summary>
    [Test]
    procedure Scenario_AC04_ReportLayoutSet_KeepsMainErrors()
    begin
        // Story #71, AC04 | Time: independent of Today/WorkDate | Risk: shared contract helpers.
        // [GIVEN] The captured main errors plus Foundation Retryable, authorized by Gunnar on 2026-10-31 (#117) and the #237 PreconditionFailed entry for a layout limited to another company.
        // #503 adds the two coded refusals of reportId and takes reportId out of the general entry.
        // [WHEN] The current contract is generated.
        // [THEN] All entries, their order, codes and text are identical.
        AssertMainErrors("Message Type ori"::"Orchestrator.ReportLayout.Set",
            '[{"code":"MissingParameter","error":"Request must include \"reportId\".","when":"reportId is missing, null or an empty text.","fix":"Send the number of the report. Orchestrator.Report.List finds it."},{"code":"InvalidParameterFormat","error":"\"reportId\" must be a whole number.","when":"reportId is not a whole number.","fix":"Send the number of the report. Orchestrator.Report.List finds it."},{"code":"MissingParameter","error":"Request must include \"<key>\".","when":"name or layoutFormat is missing.","fix":"Send name, layoutFormat and one of layoutBase64 or stagingId."},{"code":"InvalidParameter","error":"Layout format <layoutFormat> is not valid for report <reportId>.","when":"layoutFormat is not Word, Excel, RDLC or RDL.","fix":"Send one of those formats."},{"code":"RecordNotFound","error":"Report <reportId> not found.","when":"No report with that ID exists in Report Metadata.","fix":"Find the ID with Orchestrator.Report.List."},{"code":"MissingParameter","error":"Request must include non-empty \"layoutBase64\".","when":"layoutBase64 is empty.","fix":"Send the layout file as base64."},{"code":"InvalidParameter","error":"Send either \"layoutBase64\" or \"stagingId\", not both.","when":"Both layoutBase64 and stagingId are in the request.","fix":"Send exactly one of them. Nothing is imported or taken."},{"code":"MissingParameter","error":"Request must include \"layoutBase64\" or \"stagingId\".","when":"Neither layoutBase64 nor stagingId is in the request.","fix":"Send exactly one of them."},{"code":"InvalidParameterFormat","error":"\"stagingId\" <stagingId> is not a valid GUID.","when":"stagingId is not a GUID.","fix":"Send the id of the staging row, with or without braces."},{"code":"RecordNotFound","when":"stagingId identifies a missing or consumed staging row owned by the caller in this company. parameter: stagingId.","fix":"Stage the file again and send the new stagingId."},{"code":"InvalidParameter","error":"Send either \"setAsDefault\" or \"clearDefault\", not both.","when":"Both setAsDefault and clearDefault are true.","fix":"Send one of them. Nothing is changed."},{"code":"InvalidParameter","error":"Send \"clearDefault\" without \"layoutBase64\" or \"stagingId\".","when":"clearDefault is true and a layout file is in the request.","fix":"Clear the default in its own call. Nothing is changed or taken."},{"code":"InvalidParameter","error":"Send \"appId\" only with \"setAsDefault\" and no layout file.","when":"appId is in a request that imports a layout file.","fix":"Leave out appId: an imported layout is always user-defined."},{"code":"InvalidParameterFormat","error":"\"appId\" <appId> is not a valid GUID.","when":"appId is not a GUID.","fix":"Send the appId Orchestrator.ReportLayout.List returns."},{"code":"RecordNotFound","error":"Layout <name> not found on report <reportId>.","when":"setAsDefault without a layout file names a layout (and appId) the report does not have.","fix":"Find the name and appId with Orchestrator.ReportLayout.List. Nothing is changed."},{"code":"InvalidParameter","error":"More than one layout named <name> exists on report <reportId>. Send \"appId\".","when":"setAsDefault without a layout file and without appId matches layouts from more than one app.","fix":"Send the appId of the layout from Orchestrator.ReportLayout.List."},{"code":"PreconditionFailed","error":"Layout <name> belongs to company <companyName> and cannot be the default in company <current company>.","when":"The user-defined layout is limited to another company.","fix":"Make it the default in that company, or import it for all companies (no companyName)."},{"code":"PreconditionFailed","error":"Layout <name> on report <reportId> is limited to another company and cannot be replaced from company <current company>.","when":"A layout with that name is limited to another company. The name is unique per report across the tenant, so the import would replace and re-scope that company''s layout.","fix":"Use another layout name. The other company''s layout is not changed. Get and setAsDefault for such a layout answer \"Layout <name> not found\", because the layout list only shows layouts for the current company."},{"code":"InvalidParameterFormat","error":"\"<key>\" must be true or false.","when":"setAsDefault or clearDefault is an object or array.","fix":"Send true or false."},{"code":"BusinessCentralError","error":"Business Central''s own error text","when":"layoutBase64 is not valid base64, or the layout import fails. A failed import of a staged layout leaves the staging row in place.","fix":"Send the file content base64-encoded, in the format named by layoutFormat."},{"code":"PermissionDenied","error":"Read permission denied for table 2000000232.","when":"The caller has no right to read Tenant Report Layout.","fix":"Ask an administrator for a permission set that reads the table."},{"code":"Retryable","when":"A transient lock or deadlock caught while writing or posting. The error preserves Business Central''s original text. Uncaught errors are Retryable only for types with effect write.","fix":"Retry the same call after a few seconds; nothing was changed."}]');
    end;

    local procedure AssertMainErrors(MessageType: Enum "Message Type ori"; ExpectedJson: Text)
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Contract: JsonObject;
        Actual: JsonToken;
        Expected: JsonToken;
        ActualText: Text;
        ExpectedText: Text;
    begin
        Assert.IsTrue(ContractMgt.GetContract(MessageType, Contract), 'Contract exists');
        Assert.IsTrue(Contract.Get('errors', Actual), 'Errors chapter exists');
        Assert.IsTrue(Expected.ReadFrom(ExpectedJson), 'Valid captured main fixture');
        // Foundation owns the shared Retryable entry; its when/fix wording changes with Foundation (#1458, core#1497).
        // Keep the entry (code, position) but compare only this app's own entries byte for byte.
        NormalizeFoundationRetryable(Actual);
        NormalizeFoundationRetryable(Expected);
        Actual.WriteTo(ActualText);
        Expected.WriteTo(ExpectedText);
        Assert.AreEqual(ExpectedText, ActualText, 'Errors chapter matches main byte for byte (Foundation Retryable wording excluded)');
    end;

    local procedure NormalizeFoundationRetryable(Errors: JsonToken)
    var
        Entry: JsonToken;
        CodeToken: JsonToken;
        EntryObject: JsonObject;
    begin
        foreach Entry in Errors.AsArray() do begin
            EntryObject := Entry.AsObject();
            if EntryObject.Get('code', CodeToken) then
                if CodeToken.AsValue().AsText() = 'Retryable' then begin
                    Assert.IsTrue(EntryObject.Contains('when'), 'Foundation Retryable entry has a when text');
                    EntryObject.Replace('when', '<Foundation text>');
                    if EntryObject.Contains('fix') then
                        EntryObject.Replace('fix', '<Foundation text>');
                end;
        end;
    end;

    local procedure AssertContract(MessageType: Enum "Message Type ori"; Name: Text)
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Discovery: Interface "Msg Discovery ori";
        Contract: JsonObject;
        EffectToken: JsonToken;
    begin
        Assert.IsTrue(ContractMgt.GetContract(MessageType, Contract), Name + ' contract');
        Assert.IsTrue(Contract.Contains('envelope'), Name + ' envelope');
        Assert.IsTrue(Contract.Contains('response'), Name + ' response');
        Assert.IsTrue(Contract.Contains('errors'), Name + ' errors');
        Assert.IsTrue(Contract.Get('effect', EffectToken), Name + ' effect');
        Assert.IsTrue(EffectToken.AsObject().Contains('effect'), Name + ' effect kind');
        Discovery := MessageType;
        Assert.AreNotEqual('', Discovery.GetKeywords(), Name + ' keywords');
        Assert.AreNotEqual('', Discovery.GetSelectionDescription(), Name + ' selection');
    end;

    local procedure AssertEffect(MessageType: Enum "Message Type ori"; Name: Text; ExpectedEffect: Text; NamesCommit: Boolean)
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Contract: JsonObject;
        EffectToken: JsonToken;
        ValueToken: JsonToken;
    begin
        Assert.IsTrue(ContractMgt.GetContract(MessageType, Contract), Name + ' contract');
        Contract.Get('effect', EffectToken);
        EffectToken.AsObject().Get('effect', ValueToken);
        Assert.AreEqual(ExpectedEffect, ValueToken.AsValue().AsText(), Name + ' effect');
        if NamesCommit then begin
            EffectToken.AsObject().Get('changes', ValueToken);
            Assert.IsTrue(ValueToken.AsValue().AsText().Contains('commit'), Name + ' changes names the commit');
            Assert.IsTrue(ValueToken.AsValue().AsText().Contains('Omit Commit guard'), Name + ' changes names the Omit Commit guard');
        end;
    end;
}
