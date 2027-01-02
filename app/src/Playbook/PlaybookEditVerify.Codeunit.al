namespace Origo.Bifrost.Orchestrator;

/// <summary>The checks of Orchestrator.Playbook.Verify for the editable list of a confirmation step (#560).</summary>
codeunit 10035132 "Playbook Edit Verify ori"
{
    Access = Internal;
    Permissions = tabledata "Playbook Step ori" = R;

    var
        PathNextTxt: Label 'Change Editable List on the step. A Transform step can make the list first.', Comment = 'is-IS=Breyttu reitnum Breytanlegur listi í skrefinu. Umbreytingarskref getur búið listann til á undan.';
        KeyNextTxt: Label 'Change Line Key on the step, for example to lineNo.', Comment = 'is-IS=Breyttu reitnum Lykill línu í skrefinu, til dæmis í lineNo.';
        PropertiesNextTxt: Label 'Change Editable Properties on the step, for example to accountNo,description.', Comment = 'is-IS=Breyttu reitnum Breytanlegar eigindir í skrefinu, til dæmis í accountNo,description.';
        ShownNextTxt: Label 'Change Shown Properties, Total Property or Total By on the step.', Comment = 'is-IS=Breyttu reitnum Sýndar eigindir, Samtölueigind eða Samtala eftir í skrefinu.';
        SourceDisabledMsg: Label 'Step %1 takes its editable list from step %2, which is disabled.', Comment = '%1 = step number, %2 = referenced step number, is-IS=Skref %1 sækir breytanlega listann í skref %2 sem er óvirkt.';
        SourceDisabledNextTxt: Label 'Enable that step, or take the list from an enabled step before this one.', Comment = 'is-IS=Virkjaðu það skref eða sæktu listann í virkt skref á undan þessu.';
        WithoutListMsg: Label 'Step %1 has a Line Key or Editable Properties but no Editable List, so nothing can be changed.', Comment = '%1 = step number, is-IS=Skref %1 er með Lykil línu eða Breytanlegar eigindir en engan Breytanlegan lista og því er engu hægt að breyta.';
        WithoutListNextTxt: Label 'Fill in Editable List, or clear Line Key and Editable Properties.', Comment = 'is-IS=Fylltu út reitinn Breytanlegur listi eða hreinsaðu reitina Lykill línu og Breytanlegar eigindir.';
        NoDataMsg: Label 'Step %1 reads @%2.data, but step %2 has no Editable List.', Comment = '%1 = step number, %2 = referenced step number, is-IS=Skref %1 les @%2.data en skref %2 er ekki með Breytanlegan lista.';
        NoDataNextTxt: Label 'Fill in Editable List on step %1, or read the list from the step that makes it.', Comment = '%1 = referenced step number, is-IS=Fylltu út reitinn Breytanlegur listi í skrefi %1 eða lestu listann úr skrefinu sem býr hann til.';
        SeenDataTok: Label 'data:%1', Locked = true, Comment = '%1 = step number.';
        DataTok: Label 'data', Locked = true;
        RemovedTok: Label 'removed', Locked = true;

    /// <summary>Checks the editable list settings of one confirmation step. Nothing is reported for a step without them.</summary>
    /// <param name="Step">The confirmation step.</param>
    /// <param name="Findings">Receives the findings.</param>
    internal procedure CheckStep(Step: Record "Playbook Step ori"; var Findings: JsonArray)
    var
        EditLines: Codeunit "Playbook Edit Lines ori";
        Verify: Codeunit "Playbook Verify ori";
        Properties: List of [Text];
        ErrorText: Text;
    begin
        if not EditLines.StepHasList(Step) then begin
            ErrorText := EditLines.GetWithoutListError(Step);
            if ErrorText <> '' then
                Verify.AddFinding(Findings, Verify.ErrorSeverity(), Step."Step No.", 'EditableSettingsInvalid', ErrorText, WithoutListNextTxt, Step.Disabled);
            if (Step."Line Key" <> '') or (Step."Editable Properties" <> '') then
                Verify.AddFinding(Findings, Verify.WarningSeverity(), Step."Step No.", 'EditableSettingsWithoutList',
                    StrSubstNo(WithoutListMsg, Step."Step No."), WithoutListNextTxt, Step.Disabled);
            exit;
        end;
        if Step."Editable File" = '' then
            ErrorText := EditLines.GetPathError(Step)
        else begin
            ErrorText := EditLines.GetFilePathError(Step);
            if ErrorText = '' then
                ErrorText := EditLines.GetFileListError(Step);
        end;
        if ErrorText <> '' then
            Verify.AddFinding(Findings, Verify.ErrorSeverity(), Step."Step No.", 'EditableListPathInvalid', ErrorText, PathNextTxt, Step.Disabled)
        else
            if Step."Editable File" = '' then
                CheckSource(Step, Step."Editable List", Findings)
            else
                CheckSource(Step, Step."Editable File", Findings);
        ErrorText := EditLines.GetShownError(Step, Properties);
        if ErrorText <> '' then
            Verify.AddFinding(Findings, Verify.ErrorSeverity(), Step."Step No.", 'EditableSettingsInvalid', ErrorText, ShownNextTxt, Step.Disabled);
        ErrorText := EditLines.GetKeyError(Step);
        if ErrorText <> '' then
            Verify.AddFinding(Findings, Verify.ErrorSeverity(), Step."Step No.", 'EditableLineKeyInvalid', ErrorText, KeyNextTxt, Step.Disabled);
        ErrorText := EditLines.GetPropertiesError(Step, Properties);
        if ErrorText <> '' then
            Verify.AddFinding(Findings, Verify.ErrorSeverity(), Step."Step No.", 'EditablePropertiesInvalid', ErrorText, PropertiesNextTxt, Step.Disabled);
    end;

    // A source that does not exist or comes later is reported with the other references of the step.
    local procedure CheckSource(Step: Record "Playbook Step ori"; Path: Text; var Findings: JsonArray)
    var
        SourceStep: Record "Playbook Step ori";
        Verify: Codeunit "Playbook Verify ori";
        SourceNo: Integer;
    begin
        if not Evaluate(SourceNo, CopyStr(Path, 2).Split('.').Get(1), 9) then
            exit;
        if SourceNo >= Step."Step No." then
            exit;
        SourceStep.SetLoadFields(Disabled);
        if not SourceStep.Get(Step."Playbook Code", SourceNo) then
            exit;
        if SourceStep.Disabled then
            Verify.AddFinding(Findings, Verify.ErrorSeverity(), Step."Step No.", 'EditableListSourceDisabled',
                StrSubstNo(SourceDisabledMsg, Step."Step No.", SourceNo), SourceDisabledNextTxt, Step.Disabled);
    end;

    /// <summary>True for a path that reads data of a step: 60.data, 60.data[0].accountNo.</summary>
    /// <param name="Segments">The parts of the path; the first is the step number.</param>
    internal procedure IsDataReference(Segments: List of [Text]): Boolean
    begin
        if Segments.Count() < 2 then
            exit(false);
        exit(IsDataPath(Segments.Get(2)));
    end;

    local procedure IsDataPath(Path: Text): Boolean
    begin
        exit((Path = DataTok) or Path.StartsWith(DataTok + '[') or Path.StartsWith(DataTok + '.') or
            (Path = RemovedTok) or Path.StartsWith(RemovedTok + '[') or Path.StartsWith(RemovedTok + '.'));
    end;

    /// <summary>
    /// @N.data on a confirmation step N: the step must have an editable list. Reported once per step as the error
    /// UnknownFieldReference. The properties of a line are not judged: the list is made when the playbook runs.
    /// </summary>
    /// <param name="Step">The step that reads the list.</param>
    /// <param name="ConfirmStepNo">The confirmation step.</param>
    /// <param name="Seen">What has been reported for the step.</param>
    /// <param name="Findings">Receives the finding.</param>
    internal procedure CheckReference(Step: Record "Playbook Step ori"; ConfirmStepNo: Integer; var Seen: List of [Text]; var Findings: JsonArray)
    var
        ConfirmStep: Record "Playbook Step ori";
        Verify: Codeunit "Playbook Verify ori";
        SeenKey: Text;
    begin
        ConfirmStep.SetLoadFields("Editable List", "Editable File");
        ConfirmStep.Get(Step."Playbook Code", ConfirmStepNo);
        if (ConfirmStep."Editable List" <> '') or (ConfirmStep."Editable File" <> '') then
            exit;
        SeenKey := StrSubstNo(SeenDataTok, ConfirmStepNo);
        if Seen.Contains(SeenKey) then
            exit;
        Seen.Add(SeenKey);
        Verify.AddFinding(Findings, Verify.ErrorSeverity(), Step."Step No.", 'UnknownFieldReference',
            StrSubstNo(NoDataMsg, Step."Step No.", ConfirmStepNo), StrSubstNo(NoDataNextTxt, ConfirmStepNo), Step.Disabled);
    end;

    /// <summary>A forEach step that iterates data of an enabled confirmation step before it.</summary>
    /// <param name="Step">The step that iterates.</param>
    /// <param name="Seen">What has been reported for the step.</param>
    /// <param name="Findings">Receives the finding.</param>
    internal procedure CheckIteration(Step: Record "Playbook Step ori"; var Seen: List of [Text]; var Findings: JsonArray)
    var
        SourceStep: Record "Playbook Step ori";
    begin
        if not Step.IsForEach() or (Step."Iterate Source Step No." >= Step."Step No.") then
            exit;
        if not IsDataPath(Step."Iterate Array Path".Trim()) then
            exit;
        SourceStep.SetLoadFields("Step Kind", Disabled);
        if not SourceStep.Get(Step."Playbook Code", Step."Iterate Source Step No.") then
            exit;
        if (SourceStep."Step Kind" = SourceStep."Step Kind"::WaitForConfirmation) and not SourceStep.Disabled then
            CheckReference(Step, SourceStep."Step No.", Seen, Findings);
    end;
}
