namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

/// <summary>
/// Shared contract chapters for Entry, Status, Playbook, Help, Email and Telegram messages.
/// Every error these types raise is a plain Error() that the message task answers with code
/// BusinessCentralError and the error text; the shared lookups are described here once.
/// </summary>
codeunit 10035609 "Orch B1 Contract Parts ori"
{
    Access = Internal;

    /// <summary>
    /// Answers PermissionDenied for a table the caller has no right to read (#552). The caller of this procedure
    /// tests the right itself: an indirect right counts only in a codeunit whose Permissions name the table.
    /// </summary>
    /// <param name="Argument">Receives the answer.</param>
    /// <param name="TableId">The table that cannot be read.</param>
    /// <param name="NextStep">What the caller should ask for.</param>
    internal procedure RespondReadDenied(var Argument: Record "Message Argument ori"; TableId: Integer; NextStep: Text)
    var
        ReadPermissionDeniedErr: Label 'Read permission denied for table %1.', Comment = '%1 = table number, is-IS=Lesheimild vantar fyrir töflu %1.';
        ReadPermissionExpectedTxt: Label 'read permission on the data of table %1', Comment = '%1 = table number, is-IS=lesheimild á gögnum í töflu %1';
    begin
        Argument.RespondWithError("Bifrost Error Code ori"::PermissionDenied, StrSubstNo(ReadPermissionDeniedErr, Format(TableId, 0, 9)), '', '', StrSubstNo(ReadPermissionExpectedTxt, Format(TableId, 0, 9)), NextStep);
    end;

    /// <summary>
    /// Answers PermissionDenied for a report run that was refused a right, with Business Central's text, which names the table.
    /// </summary>
    /// <param name="Argument">Receives the answer.</param>
    /// <param name="ErrorText">Business Central's error text.</param>
    internal procedure RespondReportDenied(var Argument: Record "Message Argument ori"; ErrorText: Text)
    var
        ReportExpectedTxt: Label 'a right to every table the report uses', Comment = 'is-IS=réttindi á allar töflur sem skýrslan notar';
        ReportNextStepTxt: Label 'Ask an administrator for a permission set that gives the right to the table named in the error.', Comment = 'is-IS=Biddu kerfisstjóra um heimildasamstæðu sem veitir réttindi á töfluna sem nefnd er í villunni.';
    begin
        Argument.RespondWithError("Bifrost Error Code ori"::PermissionDenied, ErrorText, '', '', ReportExpectedTxt, ReportNextStepTxt);
    end;

    /// <summary>The next step for a table of Bifrost: the permission set that reads it.</summary>
    /// <param name="RoleId">The role ID of the permission set.</param>
    /// <returns>The next step text.</returns>
    internal procedure PermissionSetNextStep(RoleId: Text): Text
    var
        PermissionSetNextStepTxt: Label 'Ask an administrator to assign the permission set %1.', Comment = '%1 = permission set role ID, is-IS=Biddu kerfisstjóra um að úthluta heimildasamstæðunni %1.';
    begin
        exit(StrSubstNo(PermissionSetNextStepTxt, RoleId));
    end;

    /// <summary>The next step for a table of Business Central.</summary>
    /// <returns>The next step text.</returns>
    internal procedure StandardTableNextStep(): Text
    var
        StandardTableNextStepTxt: Label 'Ask an administrator for a permission set that reads the table.', Comment = 'is-IS=Biddu kerfisstjóra um heimildasamstæðu sem les töfluna.';
    begin
        exit(StandardTableNextStepTxt);
    end;

    /// <summary>
    /// Adds the PermissionDenied entry of a type that refuses a caller without the right to read a table (#552).
    /// </summary>
    /// <param name="Errors">Receives the entry.</param>
    /// <param name="TableId">The table.</param>
    /// <param name="TableName">The name of the table, for the condition.</param>
    /// <param name="Fix">The next step, in English.</param>
    internal procedure AddReadDeniedError(var Errors: JsonArray; TableId: Integer; TableName: Text; Fix: Text)
    var
        ErrorTok: Label 'Read permission denied for table %1.', Locked = true;
        WhenTok: Label 'The caller has no right to read %1.', Locked = true;
    begin
        AddContractError(Errors, "Bifrost Error Code ori"::PermissionDenied, StrSubstNo(ErrorTok, Format(TableId, 0, 9)), StrSubstNo(WhenTok, TableName), Fix);
    end;

    /// <summary>
    /// The envelope chapter of a type that reads subject: subject optional, version 1.0, JSON content, and the
    /// root option strict that Foundation honours for every type.
    /// </summary>
    /// <param name="SubjectForms">The forms subject accepts.</param>
    /// <param name="SubjectDescription">What subject identifies.</param>
    /// <param name="DataRequired">True when the call needs data.</param>
    /// <returns>The envelope chapter.</returns>
    internal procedure Envelope(SubjectForms: List of [Text]; SubjectDescription: Text; DataRequired: Boolean): JsonObject
    begin
        exit(BuildEnvelope('optional', SubjectForms, SubjectDescription, DataRequired, 'text/json'));
    end;

    /// <summary>
    /// The envelope chapter of a type that reads subject and answers another content type than JSON, such as a PDF.
    /// </summary>
    /// <param name="SubjectForms">The forms subject accepts.</param>
    /// <param name="SubjectDescription">What subject identifies.</param>
    /// <param name="DataRequired">True when the call needs data.</param>
    /// <param name="ContentType">The content type of the Success answer, e.g. application/pdf.</param>
    /// <returns>The envelope chapter.</returns>
    internal procedure Envelope(SubjectForms: List of [Text]; SubjectDescription: Text; DataRequired: Boolean; ContentType: Text): JsonObject
    begin
        exit(BuildEnvelope('optional', SubjectForms, SubjectDescription, DataRequired, ContentType));
    end;

    /// <summary>
    /// The envelope chapter of a type that does not read subject: subject notUsed, version 1.0, and the
    /// root option strict that Foundation honours for every type.
    /// </summary>
    /// <param name="DataRequired">True when the call needs data.</param>
    /// <param name="ContentType">The content type of the Success answer, e.g. text/json or application/pdf.</param>
    /// <returns>The envelope chapter.</returns>
    internal procedure NoSubjectEnvelope(DataRequired: Boolean; ContentType: Text): JsonObject
    var
        NoForms: List of [Text];
    begin
        exit(BuildEnvelope('notUsed', NoForms, '', DataRequired, ContentType));
    end;

    local procedure BuildEnvelope(SubjectUse: Text; SubjectForms: List of [Text]; SubjectDescription: Text; DataRequired: Boolean; ContentType: Text) Result: JsonObject
    var
        Subject: JsonObject;
        StrictOption: JsonObject;
        Forms: JsonArray;
        Form: Text;
        StrictDescriptionTxt: Label 'Optional root Boolean, default false. When true, unknown data keys are refused before execution with UnknownParameter. Do not place this option inside data.', Comment = 'is-IS=Valfrjálst Boolean-gildi á efsta stigi, sjálfgefið false. Þegar það er true er óþekktum gagnalyklum hafnað fyrir keyrslu með UnknownParameter. Ekki setja þennan valkost inni í data.';
    begin
        Subject.Add('use', SubjectUse);
        if SubjectForms.Count() > 0 then begin
            foreach Form in SubjectForms do
                Forms.Add(Form);
            Subject.Add('forms', Forms);
        end;
        if SubjectDescription <> '' then
            Subject.Add('description', SubjectDescription);
        StrictOption.Add('type', 'boolean');
        StrictOption.Add('required', false);
        StrictOption.Add('default', false);
        StrictOption.Add('description', StrictDescriptionTxt);
        Result.Add('strict', StrictOption);
        Result.Add('subject', Subject);
        Result.Add('dataRequired', DataRequired);
        Result.Add('version', '1.0');
        Result.Add('contentType', ContentType);
    end;

    /// <summary>
    /// A target chapter with one entry.
    /// </summary>
    /// <param name="Source">Where the identifier is read.</param>
    /// <param name="Form">What it holds.</param>
    /// <param name="Description">How it is resolved.</param>
    /// <returns>The target chapter.</returns>
    internal procedure Target(Source: Text; Form: Text; Description: Text) Result: JsonArray
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
    begin
        Result.Add(ContractMgt.TargetEntry(Source, Form, Description));
    end;

    /// <summary>
    /// How the Entry types (Run, Restart, Schedule) find the orchestrator entry, in resolution order.
    /// </summary>
    /// <returns>The target chapter.</returns>
    internal procedure ScheduledEntryTarget() Result: JsonArray
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
    begin
        Result.Add(ContractMgt.TargetEntry('data.id', 'guid', 'Read first. Tried as the SystemId of the orchestrator entry, then as its primary key ID (which equals the ID of the Job Queue Entry it schedules).'));
        Result.Add(ContractMgt.TargetEntry('subject', 'guid', 'Used only when data.id is missing or not a GUID. Resolved the same way.'));
    end;

    /// <summary>
    /// How the Playbook types (Run, Schedule, Enqueue) find the playbook, in resolution order.
    /// </summary>
    /// <returns>The target chapter.</returns>
    internal procedure PlaybookTarget() Result: JsonArray
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
    begin
        Result.Add(ContractMgt.TargetEntry('data.playbookCode', 'code', 'Read first: the Code of the playbook. At most 20 characters: a longer value is refused with RecordNotFound.'));
        Result.Add(ContractMgt.TargetEntry('subject', 'code', 'Used only when data.playbookCode is not sent. At most 20 characters: a longer value is refused with RecordNotFound.'));
    end;

    /// <summary>
    /// How the JobQueueEntry types (Restart, RestartIfNeeded) find the Job Queue Entry, in resolution order.
    /// </summary>
    /// <returns>The target chapter.</returns>
    internal procedure JobQueueEntryTarget() Result: JsonArray
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
    begin
        Result.Add(ContractMgt.TargetEntry('data.id', 'guid', 'Read first: the SystemId of the Job Queue Entry.'));
        Result.Add(ContractMgt.TargetEntry('subject', 'guid', 'Used only when data.id is missing or not a GUID: the SystemId of the Job Queue Entry.'));
    end;

    /// <summary>
    /// Adds choices and an optional default to a declared string parameter.
    /// </summary>
    /// <param name="Entry">The parameter declared with its literal key by the caller.</param>
    /// <param name="AllowedValues">The accepted values.</param>
    /// <param name="DefaultValue">The value used when the key is left out; empty when there is none.</param>
    /// <returns>The parameter entry with choices and default.</returns>
    internal procedure WithChoices(Entry: JsonObject; AllowedValues: List of [Text]; DefaultValue: Text): JsonObject
    var
        Allowed: JsonArray;
        Value: Text;
    begin
        foreach Value in AllowedValues do
            Allowed.Add(Value);
        Entry.Add('default', DefaultValue);
        Entry.Add('allowed', Allowed);
        exit(Entry);
    end;

    /// <summary>
    /// Adds a plain Error() of the type: the answer carries code BusinessCentralError and this text.
    /// </summary>
    /// <param name="Errors">Receives the entry.</param>
    /// <param name="ErrorText">The error text, or its pattern.</param>
    /// <param name="When">When the error is returned.</param>
    /// <param name="Fix">What the caller does about it.</param>
    internal procedure AddContractError(var Errors: JsonArray; ErrorText: Text; When: Text; Fix: Text)
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
    begin
        Errors.Add(ContractMgt.ErrorEntry("Bifrost Error Code ori"::BusinessCentralError, ErrorText, When, Fix));
    end;

    /// <summary>
    /// Adds a structured error of the type: the answer carries this code and this text, with the parameter and a nextStep.
    /// </summary>
    /// <param name="Errors">Receives the entry.</param>
    /// <param name="ErrorCode">The stable error code of the answer.</param>
    /// <param name="ErrorText">The error text, or its pattern.</param>
    /// <param name="When">When the error is returned.</param>
    /// <param name="Fix">What the caller does about it.</param>
    internal procedure AddContractError(var Errors: JsonArray; ErrorCode: Enum "Bifrost Error Code ori"; ErrorText: Text; When: Text; Fix: Text)
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
    begin
        Errors.Add(ContractMgt.ErrorEntry(ErrorCode, ErrorText, When, Fix));
    end;

    /// <summary>
    /// Adds an error that Business Central itself raises on the execute path; answered with code
    /// BusinessCentralError and Business Central's own text.
    /// </summary>
    /// <param name="Errors">Receives the entry.</param>
    /// <param name="When">When the error is returned.</param>
    /// <param name="Fix">What the caller does about it.</param>
    internal procedure AddRuntimeError(var Errors: JsonArray; When: Text; Fix: Text)
    begin
        AddContractError(Errors, 'Business Central''s own error text', When, Fix);
    end;

    /// <summary>
    /// Adds the errors the Playbook types answer with when they look up the playbook.
    /// </summary>
    /// <param name="Errors">Receives the entries.</param>
    internal procedure AddPlaybookErrors(var Errors: JsonArray)
    begin
        AddContractError(Errors, "Bifrost Error Code ori"::MissingParameter, 'Request must include "playbookCode" in the data payload or as the subject.',
            'Neither data.playbookCode nor subject was sent.', 'Send the playbook code in data.playbookCode or as subject.');
        AddContractError(Errors, "Bifrost Error Code ori"::RecordNotFound, 'No playbook has the code <playbookCode>.', 'No Playbook ori exists with that code.',
            'Send the code of an existing playbook.');
    end;

    /// <summary>
    /// Adds the errors the Entry types (Run, Restart, Schedule) answer with when they look up the orchestrator entry.
    /// </summary>
    /// <param name="Errors">Receives the entries.</param>
    internal procedure AddScheduledEntryErrors(var Errors: JsonArray)
    begin
        AddContractError(Errors, "Bifrost Error Code ori"::MissingParameter, 'Request must include "id" (GUID) in the data payload or as the subject.',
            'data.id is missing or not a GUID, and subject is not a GUID.', 'Send the SystemId of the Scheduled Entry ori in data.id or as subject.');
        AddContractError(Errors, "Bifrost Error Code ori"::RecordNotFound, 'No orchestrator entry has the ID <id>.', 'No Scheduled Entry ori has that SystemId or ID.',
            'Send the SystemId or ID of an existing orchestrator entry.');
    end;

    /// <summary>
    /// Adds the errors the JobQueueEntry types answer with when they look up the Job Queue Entry.
    /// </summary>
    /// <param name="Errors">Receives the entries.</param>
    internal procedure AddJobQueueEntryErrors(var Errors: JsonArray)
    begin
        AddContractError(Errors, "Bifrost Error Code ori"::MissingParameter, 'Request must include "id" (GUID) in the data payload or as the subject.',
            'data.id is missing or not a GUID, and subject is not a GUID.', 'Send the SystemId of the Job Queue Entry in data.id or as subject.');
        AddContractError(Errors, "Bifrost Error Code ori"::RecordNotFound, 'No Job Queue Entry has the SystemId <id>.', 'No Job Queue Entry has that SystemId.',
            'Send the SystemId of the Job Queue Entry; its ID is not accepted.');
    end;

    /// <summary>
    /// Adds a field to the response chapter.
    /// </summary>
    /// <param name="Fields">Receives the field.</param>
    /// <param name="Name">The JSON key in the answer.</param>
    /// <param name="JsonType">The JSON type.</param>
    /// <param name="Description">What it holds.</param>
    internal procedure AddResponseField(var Fields: JsonArray; Name: Text; JsonType: Text; Description: Text)
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
    begin
        Fields.Add(ContractMgt.ResponseField(Name, JsonType, Description));
    end;

    /// <summary>
    /// Adds an object or array field to the response chapter, with the fields it holds.
    /// </summary>
    /// <param name="Fields">Receives the field.</param>
    /// <param name="Name">The JSON key in the answer.</param>
    /// <param name="JsonType">object or array.</param>
    /// <param name="Description">What it holds.</param>
    /// <param name="Children">The fields of the object, or of each array element.</param>
    internal procedure AddResponseField(var Fields: JsonArray; Name: Text; JsonType: Text; Description: Text; Children: JsonArray)
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Entry: JsonObject;
    begin
        Entry := ContractMgt.ResponseField(Name, JsonType, Description);
        Entry.Add('children', Children);
        Fields.Add(Entry);
    end;

    /// <summary>
    /// The response chapter.
    /// </summary>
    /// <param name="Fields">The fields of the Success answer.</param>
    /// <param name="ContentType">The content type of the answer.</param>
    /// <returns>The response chapter.</returns>
    internal procedure Response(Fields: JsonArray; ContentType: Text) Result: JsonObject
    begin
        Result.Add('contentType', ContentType);
        Result.Add('fields', Fields);
    end;

    /// <summary>
    /// The effect chapter.
    /// </summary>
    /// <param name="EffectName">read, write or irreversible.</param>
    /// <param name="Changes">What the type changes.</param>
    /// <param name="Idempotent">True when repeating the call changes nothing more.</param>
    /// <param name="PermissionSet">The permission set gate, or empty.</param>
    /// <param name="Preconditions">What must hold before the call.</param>
    /// <returns>The effect chapter.</returns>
    internal procedure Effect(EffectName: Text; Changes: Text; Idempotent: Boolean; PermissionSet: Text; Preconditions: JsonArray) Result: JsonObject
    begin
        Result.Add('effect', EffectName);
        Result.Add('changes', Changes);
        Result.Add('idempotent', Idempotent);
        if PermissionSet <> '' then
            Result.Add('permissionSet', PermissionSet);
        Result.Add('preconditions', Preconditions);
    end;

    /// <summary>
    /// The effect chapter of a type that commits on its execute path but never posts: effect write (issue #257,
    /// only posting is irreversible), and the changes text says that Orchestrator's Omit Commit guard refuses the
    /// type in a rollback chain. The guard keeps its own list of these types (Playbook Effect Guard ori).
    /// </summary>
    /// <param name="Changes">What the type changes, naming the commit.</param>
    /// <param name="Idempotent">True when repeating the call changes nothing more.</param>
    /// <returns>The effect chapter.</returns>
    internal procedure CommittingEffect(Changes: Text; Idempotent: Boolean): JsonObject
    var
        Preconditions: JsonArray;
    begin
        exit(Effect('write', Changes + CommitNoteTok, Idempotent, '', Preconditions));
    end;

    /// <summary>
    /// The effect chapter of a committing type that can post, because the caller names the job or report it runs
    /// and that can be a posting batch: effect irreversible (issue #257, Gunnar 21.11.2026).
    /// </summary>
    /// <param name="Changes">What the type changes, naming the commit.</param>
    /// <param name="Idempotent">True when repeating the call changes nothing more.</param>
    /// <returns>The effect chapter.</returns>
    internal procedure PostingCapableEffect(Changes: Text; Idempotent: Boolean): JsonObject
    var
        Preconditions: JsonArray;
    begin
        exit(Effect('irreversible', Changes + CommitNoteTok, Idempotent, '', Preconditions));
    end;

    /// <summary>
    /// The expectedCount parameter of a type that writes but never posts (issue #257): accepted so that callers
    /// which send it are not refused as an unknown key, and ignored, because Foundation confirms only irreversible types.
    /// </summary>
    /// <returns>The parameter entry.</returns>
    internal procedure IgnoredExpectedCountParameter(): JsonObject
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
    begin
        exit(ContractMgt.Parameter('expectedCount', 'integer', false, 'Accepted and ignored. This type writes but never posts, so it asks for no confirmation; "@preview" in a playbook step runs it once.'));
    end;

    /// <summary>
    /// The sentence that names what expectedCount counts for an irreversible type (Orchestrator.Entry.Run, Orchestrator.Report.Run), and how to read the count
    /// without a side effect (core#1365, core#1367).
    /// </summary>
    /// <param name="CountUnit">The unit, as a noun phrase, for example "the one orchestrator entry that is run".</param>
    /// <returns>The sentence, to append to the changes text of the effect chapter.</returns>
    internal procedure CountSentence(CountUnit: Text): Text
    begin
        exit('expectedCount counts ' + CountUnit + '. To read that count without a side effect, send the same request without expectedCount and read expected from the ConfirmationRequired answer, or send "expectedCount": "@preview" with a Max Count in a playbook step.');
    end;

    /// <summary>
    /// The expectedCount parameter of an irreversible type, naming its unit. Foundation keeps a sentence the
    /// feature app declares.
    /// </summary>
    /// <param name="CountUnit">The unit, as a noun phrase, for example "the one orchestrator entry that is run".</param>
    /// <returns>The parameter entry.</returns>
    internal procedure ExpectedCountParameter(CountUnit: Text): JsonObject
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
    begin
        exit(ContractMgt.Parameter('expectedCount', 'integer', false, 'Counts ' + CountUnit + '. Always checked when sent; required only while Require Confirmation for Irreversible Messages is on in Bifrost Setup. Send the request without it to read expected, or use "@preview" with a Max Count in a playbook step.'));
    end;

    /// <summary>
    /// Adds an entry to the related chapter.
    /// </summary>
    /// <param name="RelatedEntries">Receives the entry.</param>
    /// <param name="MessageType">The related message type; it must exist.</param>
    /// <param name="UseInsteadWhen">When to use that type instead.</param>
    internal procedure Related(var RelatedEntries: JsonArray; MessageType: Text; UseInsteadWhen: Text)
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
    begin
        RelatedEntries.Add(ContractMgt.RelatedEntry(MessageType, UseInsteadWhen));
    end;

    /// <summary>
    /// A workflow chapter with one step.
    /// </summary>
    /// <param name="WorkflowChapter">Receives the steps.</param>
    /// <param name="MessageType">The message type of the step; it must exist.</param>
    /// <param name="Purpose">What the step does.</param>
    internal procedure Workflow(var WorkflowChapter: JsonObject; MessageType: Text; Purpose: Text)
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Steps: JsonArray;
    begin
        Steps.Add(ContractMgt.WorkflowStep(MessageType, Purpose));
        WorkflowChapter.Add('steps', Steps);
    end;

    /// <summary>
    /// Adds an entry to the examples chapter.
    /// </summary>
    /// <param name="Examples">Receives the entry.</param>
    /// <param name="Title">What the example shows.</param>
    /// <param name="Request">The request envelope as JSON text.</param>
    /// <param name="ResponseText">The answer as JSON text.</param>
    internal procedure Example(var Examples: JsonArray; Title: Text; Request: Text; ResponseText: Text)
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
    begin
        Examples.Add(ContractMgt.Example(Title, Request, ResponseText));
    end;

    var
        CommitNoteTok: Label ' It commits and cannot be rolled back with the caller, so Orchestrator''s Omit Commit guard refuses it in a playbook chain that must roll back together.', Locked = true;
}
