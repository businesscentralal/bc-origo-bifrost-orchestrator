namespace Origo.Bifrost.Orchestrator;

/// <summary>Authoring rules for a durable human or agent confirmation boundary.</summary>
codeunit 10035121 "Playbook Confirm Verify ori"
{
    Access = Internal;
    Permissions = tabledata "Playbook Step ori" = R,
                  tabledata "Playbook Transform ori" = R,
                  tabledata "Playbook Event ori" = R;

    var
        ShapeErr: Label 'A confirmation step cannot be inside a forEach, a paged block or a commit group, and cannot retry.', Comment = 'is-IS=Staðfestingarskref má ekki vera inni í ítrun, síðaðri blokk eða færsluhópi og má ekki reyna aftur.';
        LimitsErr: Label 'Confirmation expiry must be between 1 and 720 hours.', Comment = 'is-IS=Gildistími staðfestingar verður að vera frá 1 til 720 klukkustunda.';
        NestedErr: Label 'A playbook with confirmation cannot run inside another playbook or run at once for an event.', Comment = 'is-IS=Keðja með staðfestingu getur ekki keyrt innan annarrar keðju eða strax fyrir atburð.';
        MoveNextTxt: Label 'Start it directly or enqueue it; move confirmation outside iteration, paging and commit groups.', Comment = 'is-IS=Ræstu beint eða settu í biðröð; færðu staðfestingu út fyrir ítrun, síðuskiptingu og færsluhópa.';
        UnnamedErr: Label 'Step %1 uses a stagingId not named by confirmation step %2. That file may expire while waiting.', Comment = '%1 = later step, %2 = confirmation step, is-IS=Skref %1 notar stagingId sem staðfestingarskref %2 nefnir ekki. Sú skrá gæti runnið út meðan beðið er.';
        NameNextTxt: Label 'Add the workspace stagingId path to Confirmation Files, separated by commas.', Comment = 'is-IS=Bættu vinnusvæðisslóð stagingId við staðfestingarskrár, aðskilið með kommum.';

    /// <summary>Whether a playbook has an enabled confirmation boundary.</summary>
    internal procedure HasConfirmation(Code: Code[20]): Boolean
    var
        Step: Record "Playbook Step ori";
    begin
        Step.SetRange("Playbook Code", Code);
        Step.SetRange(Disabled, false);
        Step.SetRange("Step Kind", Step."Step Kind"::WaitForConfirmation);
        exit(not Step.IsEmpty());
    end;

    /// <summary>Localized start refusal shared with the runner.</summary>
    internal procedure GetStartError(): Text
    begin
        exit(NestedErr);
    end;

    /// <summary>Localized remedy for an unsupported waiting context.</summary>
    internal procedure GetMoveNextStep(): Text
    begin
        exit(MoveNextTxt);
    end;

    /// <summary>Checks wait shape, expiry, inline children and statically named later file references.</summary>
    internal procedure CheckStep(Step: Record "Playbook Step ori"; var Findings: JsonArray)
    var
        EventSetup: Record "Playbook Event ori";
        Retry: Codeunit "Playbook Retry Verify ori";
        Verify: Codeunit "Playbook Verify ori";
        ReadCheck: Codeunit "Playbook Read Check ori";
        QuestionVerify: Codeunit "Playbook Question Verify ori";
        EditVerify: Codeunit "Playbook Edit Verify ori";
        Child: Code[20];
    begin
        if ReadCheck.GetChildCode(Step, Child) then
            if HasConfirmation(Child) then
                Verify.AddFinding(Findings, Verify.ErrorSeverity(), Step."Step No.", 'ConfirmationInSubPlaybook', NestedErr, MoveNextTxt, Step.Disabled);
        if Step."Step Kind" <> Step."Step Kind"::WaitForConfirmation then
            exit;
        if Step.IsForEach() or Step.Paged or Retry.IsInPagedBlock(Step) or Retry.IsInCommitGroup(Step) or Step."Retry Until Done" then
            Verify.AddFinding(Findings, Verify.ErrorSeverity(), Step."Step No.", 'ConfirmationContextInvalid', ShapeErr, MoveNextTxt, Step.Disabled);
        if not (Step."Confirmation Hours" in [1 .. 720]) then
            Verify.AddFinding(Findings, Verify.ErrorSeverity(), Step."Step No.", 'ConfirmationExpiryInvalid', LimitsErr, MoveNextTxt, Step.Disabled);
        EventSetup.SetRange("Playbook Code", Step."Playbook Code");
        EventSetup.SetRange(Enabled, true);
        EventSetup.SetRange("Run Mode", EventSetup."Run Mode"::Sync);
        if not EventSetup.IsEmpty() then
            Verify.AddFinding(Findings, Verify.ErrorSeverity(), Step."Step No.", 'ConfirmationInSyncEvent', NestedErr, MoveNextTxt, Step.Disabled);
        QuestionVerify.CheckStep(Step, Findings);
        EditVerify.CheckStep(Step, Findings);
        CheckLaterFiles(Step, Findings);
    end;

    local procedure CheckLaterFiles(WaitStep: Record "Playbook Step ori"; var Findings: JsonArray)
    var
        Later: Record "Playbook Step ori";
        Verify: Codeunit "Playbook Verify ori";
        Request: JsonObject;
        Named: List of [Text];
        Path: Text;
    begin
        foreach Path in WaitStep."Confirmation Files".Split(',') do
            Named.Add(Path.Trim().TrimStart('@'));
        // The editable file is held with the run without being named in Confirmation Files.
        if WaitStep."Editable File" <> '' then
            Named.Add(WaitStep."Editable File".TrimStart('@'));
        Later.SetRange("Playbook Code", WaitStep."Playbook Code");
        Later.SetFilter("Step No.", '>%1', WaitStep."Step No.");
        Later.SetRange(Disabled, false);
        if Later.FindSet() then
            repeat
                Clear(Request);
                if Request.ReadFrom(Later.GetRequestTemplate()) then
                    if HasUnnamedFile(WaitStep, Later, Request.AsToken(), Named) then
                        Verify.AddFinding(Findings, Verify.WarningSeverity(), Later."Step No.", 'ConfirmationFileNotNamed', StrSubstNo(UnnamedErr, Later."Step No.", WaitStep."Step No."), NameNextTxt, Later.Disabled);
            until Later.Next() = 0;
    end;

    local procedure HasUnnamedFile(WaitStep: Record "Playbook Step ori"; Later: Record "Playbook Step ori"; Token: JsonToken; Named: List of [Text]): Boolean
    var
        Child: JsonToken;
        ObjectValue: JsonObject;
        PropertyName: Text;
        Reference: Text;
    begin
        if Token.IsArray() then
            foreach Child in Token.AsArray() do
                if HasUnnamedFile(WaitStep, Later, Child, Named) then
                    exit(true);
        if Token.IsObject() then begin
            ObjectValue := Token.AsObject();
            foreach PropertyName in ObjectValue.Keys() do begin
                ObjectValue.Get(PropertyName, Child);
                if (PropertyName = 'stagingId') and Child.IsValue() then
                    if not Child.AsValue().IsNull() then
                        if ResolveFileReference(Later, Child.AsValue().AsText(), Reference) then
                            if not IsProducedAfterWait(WaitStep, Reference) then
                                if not Named.Contains(Reference) then
                                    exit(true);
                if HasUnnamedFile(WaitStep, Later, Child, Named) then
                    exit(true);
            end;
        end;
        exit(false);
    end;

    local procedure ResolveFileReference(Later: Record "Playbook Step ori"; Value: Text; var Reference: Text): Boolean
    var
        Origin: Text;
    begin
        Reference := Value.TrimStart('@');
        if Reference.StartsWith('_current.') then begin
            if not ResolveCollectedOrigin(Later."Playbook Code", Later."Iterate Source Step No.", Later."Iterate Array Path", Origin) then
                exit(false);
            Reference := Origin + CopyStr(Reference, 9);
        end;
        // @_iter is a number. Only @N.@_iter.path identifies a file from that producer.
        if Reference.StartsWith('_iter') then
            exit(false);
        Reference := Reference.Replace('.@_iter.', '.');
        exit(Reference <> '');
    end;

    local procedure ResolveCollectedOrigin(Code: Code[20]; SourceNo: Integer; ArrayPath: Text; var Origin: Text): Boolean
    var
        Source: Record "Playbook Step ori";
        Mapping: Record "Playbook Transform ori";
        Request: JsonObject;
        Token: JsonToken;
        Value: Text;
        InputPath: Text;
        StepNo: Integer;
        Dot: Integer;
    begin
        if not Source.Get(Code, SourceNo) then
            exit(false);
        // Message responses and non-copy transformations have no provable static file origin.
        if Source.Disabled or (Source."Step Kind" <> Source."Step Kind"::Transform) or Source.IsForEach() then
            exit(false);
        Mapping.SetRange("Playbook Code", Code);
        Mapping.SetRange("Step No.", SourceNo);
        Mapping.SetRange("Target Path", ArrayPath);
        if Mapping.Count() <> 1 then
            exit(false);
        Mapping.FindFirst();
        if Mapping.Operation <> Mapping.Operation::Copy then
            exit(false);
        InputPath := Mapping."Source Path";
        if InputPath.StartsWith('@') then
            Value := InputPath
        else begin
            if not Request.ReadFrom(Source.GetRequestTemplate()) then
                exit(false);
            if not Request.SelectToken(InputPath, Token) then
                exit(false);
            if not Token.IsValue() then
                exit(false);
            if Token.AsValue().IsNull() then
                exit(false);
            Value := Token.AsValue().AsText();
        end;
        if Value.StartsWith('@collect:') then begin
            if not Evaluate(StepNo, CopyStr(Value, 10), 9) then
                exit(false);
            if (StepNo <= 0) or (StepNo >= SourceNo) then
                exit(false);
            Origin := Format(StepNo, 0, 9);
            exit(true);
        end;
        if not Value.StartsWith('@') then
            exit(false);
        Value := CopyStr(Value, 2);
        Dot := StrPos(Value, '.');
        if Dot <= 1 then
            exit(false);
        if not Evaluate(StepNo, CopyStr(Value, 1, Dot - 1), 9) then
            exit(false);
        if (StepNo <= 0) or (StepNo >= SourceNo) then
            exit(false);
        exit(ResolveCollectedOrigin(Code, StepNo, CopyStr(Value, Dot + 1), Origin));
    end;

    local procedure IsProducedAfterWait(WaitStep: Record "Playbook Step ori"; Reference: Text): Boolean
    var
        Producer: Record "Playbook Step ori";
        StepNo: Integer;
    begin
        if not Evaluate(StepNo, Reference.Split('.').Get(1)) then
            exit(false);
        if StepNo <= WaitStep."Step No." then
            exit(false);
        Producer.SetLoadFields(Disabled);
        if not Producer.Get(WaitStep."Playbook Code", StepNo) then
            exit(false);
        exit(not Producer.Disabled);
    end;
}
