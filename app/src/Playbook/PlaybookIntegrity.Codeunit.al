namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

/// <summary>Keeps saved conditions and field transforms attached to an existing step without changing execution history.</summary>
codeunit 10035490 "Playbook Integrity ori"
{
    Access = Internal;

    /// <summary>Refuses a child write before its step has been saved, including writers that assign keys without validation.</summary>
    internal procedure AssertStep(PlaybookCode: Code[20]; StepNo: Integer)
    var
        Step: Record "Playbook Step ori";
        TempArgument: Record "Message Argument ori" temporary;
        ErrorText: Text;
    begin
        Step.SetLoadFields("Step No.");
        if not Step.Get(PlaybookCode, StepNo) then begin
            ErrorText := StrSubstNo(MissingStepErr, StepNo);
            TempArgument.AddError("Bifrost Error Code ori"::PreconditionFailed, ErrorText, 'stepNo', Format(StepNo, 0, 9), ExistingStepTxt, ImportNextStepTxt);
            TempArgument.RaiseCollectedErrors("Bifrost Error Code ori"::PreconditionFailed, ErrorText);
        end;
    end;

    /// <summary>Moves children and repoints references in the same transaction as the saved step rename.</summary>
    internal procedure Renumber(var Step: Record "Playbook Step ori"; OldStep: Record "Playbook Step ori")
    var
        Condition: Record "Playbook Condition ori";
        Transform: Record "Playbook Transform ori";
        OtherStep: Record "Playbook Step ori";
        Executor: Codeunit "Playbook Transform Exec ori";
    begin
        if Step.IsTemporary() then
            exit;
        if (Step."Playbook Code" = OldStep."Playbook Code") and (Step."Step No." = OldStep."Step No.") then
            exit;
        Condition.SetRange("Playbook Code", OldStep."Playbook Code");
        Condition.SetRange("Step No.", OldStep."Step No.");
        while Condition.FindFirst() do
            Condition.Rename(Step."Playbook Code", Step."Step No.", Condition."Condition Type", Condition."Group No.", Condition."Line No.");
        Transform.SetRange("Playbook Code", OldStep."Playbook Code");
        Transform.SetRange("Step No.", OldStep."Step No.");
        while Transform.FindFirst() do
            Transform.Rename(Step."Playbook Code", Step."Step No.", Transform."Line No.");
        // A move to another playbook must not rewrite unrelated references in the destination.
        if Step."Playbook Code" <> OldStep."Playbook Code" then
            exit;
        OtherStep.SetRange("Playbook Code", Step."Playbook Code");
        if OtherStep.FindSet(true) then
            repeat
                RepointStep(OtherStep, OldStep."Step No.", Step."Step No.");
            until OtherStep.Next() = 0;
        Condition.Reset();
        Condition.SetRange("Playbook Code", Step."Playbook Code");
        if Condition.FindSet(true) then
            repeat
                Condition.Path := CopyStr(RepointBounded(Condition.Path, OldStep."Step No.", Step."Step No.", false, MaxStrLen(Condition.Path)), 1, MaxStrLen(Condition.Path));
                Condition.Value := CopyStr(RepointBounded(Condition.Value, OldStep."Step No.", Step."Step No.", false, MaxStrLen(Condition.Value)), 1, MaxStrLen(Condition.Value));
                Condition.Modify(true);
            until Condition.Next() = 0;
        Transform.Reset();
        Transform.SetRange("Playbook Code", Step."Playbook Code");
        if Transform.FindSet(true) then
            repeat
                Transform."Source Path" := CopyStr(RepointBounded(Transform."Source Path", OldStep."Step No.", Step."Step No.", false, MaxStrLen(Transform."Source Path")), 1, MaxStrLen(Transform."Source Path"));
                Transform."Target Path" := CopyStr(RepointBounded(Transform."Target Path", OldStep."Step No.", Step."Step No.", false, MaxStrLen(Transform."Target Path")), 1, MaxStrLen(Transform."Target Path"));
                if Executor.IsReferenceArgument(Transform.Operation, 1, Transform."Argument 1") then
                    Transform."Argument 1" := CopyStr(RepointBounded(Transform."Argument 1", OldStep."Step No.", Step."Step No.", false, MaxStrLen(Transform."Argument 1")), 1, MaxStrLen(Transform."Argument 1"));
                if Executor.IsReferenceArgument(Transform.Operation, 2, Transform."Argument 2") then
                    Transform."Argument 2" := CopyStr(RepointBounded(Transform."Argument 2", OldStep."Step No.", Step."Step No.", false, MaxStrLen(Transform."Argument 2")), 1, MaxStrLen(Transform."Argument 2"));
                Transform.Modify(true);
            until Transform.Next() = 0;
        Step.Get(Step."Playbook Code", Step."Step No.");
    end;

    local procedure RepointStep(var Step: Record "Playbook Step ori"; OldNo: Integer; NewNo: Integer)
    begin
        if Step."Next Step No. (Success)" = OldNo then
            Step."Next Step No. (Success)" := NewNo;
        if Step."Next Step No. (Failure)" = OldNo then
            Step."Next Step No. (Failure)" := NewNo;
        if Step."Iterate Source Step No." = OldNo then
            Step."Iterate Source Step No." := NewNo;
        if Step."Skip If Step Failed" = OldNo then
            Step."Skip If Step Failed" := NewNo;
        if Step."Page Through Step No." = OldNo then
            Step."Page Through Step No." := NewNo;
        Step."Iterate Array Path" := CopyStr(RepointBounded(Step."Iterate Array Path", OldNo, NewNo, false, MaxStrLen(Step."Iterate Array Path")), 1, MaxStrLen(Step."Iterate Array Path"));
        Step."Result Log Paths" := CopyStr(RepointBounded(Step."Result Log Paths", OldNo, NewNo, true, MaxStrLen(Step."Result Log Paths")), 1, MaxStrLen(Step."Result Log Paths"));
        Step."Summary Paths" := CopyStr(RepointBounded(Step."Summary Paths", OldNo, NewNo, true, MaxStrLen(Step."Summary Paths")), 1, MaxStrLen(Step."Summary Paths"));
        Step.SetRequestTemplate(RepointTemplate(Step.GetRequestTemplate(), OldNo, NewNo));
        Step.Modify(true);
    end;

    local procedure RepointTemplate(TemplateText: Text; OldNo: Integer; NewNo: Integer): Text
    var
        Token: JsonToken;
        Result: Text;
    begin
        if not Token.ReadFrom(TemplateText) then
            exit(Repoint(TemplateText, OldNo, NewNo, false));
        RepointToken(Token, OldNo, NewNo);
        Token.WriteTo(Result);
        exit(Result);
    end;

    local procedure RepointToken(var Token: JsonToken; OldNo: Integer; NewNo: Integer)
    var
        Obj: JsonObject;
        Arr: JsonArray;
        Child: JsonToken;
        Value: JsonValue;
        PropertyName: Text;
        JsonText: Text;
        Index: Integer;
    begin
        if Token.IsObject() then begin
            Obj := Token.AsObject();
            foreach PropertyName in Obj.Keys() do begin
                Obj.Get(PropertyName, Child);
                RepointToken(Child, OldNo, NewNo);
                Obj.Replace(PropertyName, Child);
            end;
            Token := Obj.AsToken();
        end else
            if Token.IsArray() then begin
                Arr := Token.AsArray();
                for Index := 0 to Arr.Count() - 1 do begin
                    Arr.Get(Index, Child);
                    RepointToken(Child, OldNo, NewNo);
                    Arr.Set(Index, Child);
                end;
                Token := Arr.AsToken();
            end else
                if Token.IsValue() then begin
                    Token.WriteTo(JsonText);
                    if JsonText.StartsWith('"') then begin
                        Value.SetValue(Repoint(Token.AsValue().AsText(), OldNo, NewNo, false));
                        Token := Value.AsToken();
                    end;
                end;
    end;

    /// <summary>Replaces complete numeric workspace references, preserving longer step numbers and ordinary numeric values.</summary>
    internal procedure Repoint(Value: Text; OldNo: Integer; NewNo: Integer; PlainPaths: Boolean): Text
    var
        Position: Integer;
        NumberStart: Integer;
        NumberEnd: Integer;
        Target: Integer;
        Prefix: Text;
        InCombinedReference: Boolean;
        Result: TextBuilder;
    begin
        Position := 1;
        while Position <= StrLen(Value) do begin
            NumberStart := 0;
            Prefix := '';
            if CopyStr(Value, Position, 1) = '@' then begin
                Prefix := '@';
                if CopyStr(Value, Position, 8) = '@_steps.' then
                    Prefix := '@_steps.';
                if CopyStr(Value, Position, 18) = '@_excluded._steps.' then
                    Prefix := '@_excluded._steps.';
                if CopyStr(Value, Position, 9) = '@collect:' then
                    Prefix := '@collect:';
                NumberStart := Position + StrLen(Prefix);
            end else
                if InCombinedReference and (CopyStr(Value, Position, 1) = ',') then begin
                    Prefix := ',';
                    NumberStart := Position + 1;
                end else
                if PlainPaths then
                    if Position = 1 then
                        NumberStart := Position
                    else
                        if CopyStr(Value, Position - 1, 1) in [',', '|', ';', ' '] then
                            NumberStart := Position;
            if NumberStart > 0 then begin
                NumberEnd := NumberStart;
                while (NumberEnd <= StrLen(Value)) and (CopyStr(Value, NumberEnd, 1) >= '0') and (CopyStr(Value, NumberEnd, 1) <= '9') do
                    NumberEnd += 1;
                if (NumberEnd > NumberStart) and Evaluate(Target, CopyStr(Value, NumberStart, NumberEnd - NumberStart)) then
                    if (NumberEnd > StrLen(Value)) or (CopyStr(Value, NumberEnd, 1) in ['.', '[', ']', ',', ' ', '|', ';', '"', '}', ')']) then begin
                        if Target = OldNo then
                            Result.Append(Prefix + Format(NewNo, 0, 9))
                        else
                            Result.Append(Prefix + CopyStr(Value, NumberStart, NumberEnd - NumberStart));
                        InCombinedReference := Prefix in ['@', ','];
                        Position := NumberEnd;
                        continue;
                    end;
            end;
            if not (CopyStr(Value, Position, 1) in ['0'..'9', ',']) then
                InCombinedReference := false;
            Result.Append(CopyStr(Value, Position, 1));
            Position += 1;
        end;
        exit(Result.ToText());
    end;

    local procedure RepointBounded(Value: Text; OldNo: Integer; NewNo: Integer; PlainPaths: Boolean; MaxLength: Integer) Result: Text
    begin
        Result := Repoint(Value, OldNo, NewNo, PlainPaths);
        if StrLen(Result) > MaxLength then
            Error(ErrorInfo.Create(StrSubstNo(PathTooLongErr, MaxLength)));
    end;

    /// <summary>Counts the saved rows of a step, also when legacy rows have no parent.</summary>
    internal procedure CountChildren(PlaybookCode: Code[20]; StepNo: Integer; var Conditions: Integer; var Transforms: Integer)
    var
        Condition: Record "Playbook Condition ori";
        Transform: Record "Playbook Transform ori";
    begin
        Condition.SetRange("Playbook Code", PlaybookCode);
        Condition.SetRange("Step No.", StepNo);
        Conditions := Condition.Count();
        Transform.SetRange("Playbook Code", PlaybookCode);
        Transform.SetRange("Step No.", StepNo);
        Transforms := Transform.Count();
    end;

    local procedure GetOrphanGroups(PlaybookCode: Code[20]; var Groups: Record "Playbook Step ori" temporary)
    var
        Condition: Record "Playbook Condition ori";
        Transform: Record "Playbook Transform ori";
    begin
        Groups.Reset();
        Groups.DeleteAll();
        Condition.SetLoadFields("Playbook Code", "Step No.");
        Transform.SetLoadFields("Playbook Code", "Step No.");
        if PlaybookCode <> '' then begin
            Condition.SetRange("Playbook Code", PlaybookCode);
            Transform.SetRange("Playbook Code", PlaybookCode);
        end;
        if Condition.FindSet() then
            repeat
                AddOrphanGroup(Condition."Playbook Code", Condition."Step No.", Groups);
            until Condition.Next() = 0;
        if Transform.FindSet() then
            repeat
                AddOrphanGroup(Transform."Playbook Code", Transform."Step No.", Groups);
            until Transform.Next() = 0;
    end;

    local procedure AddOrphanGroup(PlaybookCode: Code[20]; StepNo: Integer; var Groups: Record "Playbook Step ori" temporary)
    var
        Step: Record "Playbook Step ori";
    begin
        Step.SetLoadFields("Step No.");
        if Step.Get(PlaybookCode, StepNo) or Groups.Get(PlaybookCode, StepNo) then
            exit;
        Groups.Init();
        Groups."Playbook Code" := PlaybookCode;
        Groups."Step No." := StepNo;
        Groups.Insert();
    end;

    /// <summary>Reports one actionable finding per orphan step group, including counts for both kinds of saved rows.</summary>
    internal procedure AddFindings(PlaybookCode: Code[20]; var Findings: JsonArray)
    var
        TempGroups: Record "Playbook Step ori" temporary;
        Verify: Codeunit "Playbook Verify ori";
        Finding: JsonObject;
        Conditions: Integer;
        Transforms: Integer;
    begin
        GetOrphanGroups(PlaybookCode, TempGroups);
        if TempGroups.FindSet() then
            repeat
                CountChildren(PlaybookCode, TempGroups."Step No.", Conditions, Transforms);
                Finding := Verify.BuildFinding(Verify.ErrorSeverity(), TempGroups."Step No.", 'OrphanStepRows',
                    StrSubstNo(OrphanFindingMsg, TempGroups."Step No.", Conditions, Transforms), CleanupNextStepTxt, false);
                Finding.Add('playbookCode', PlaybookCode);
                Finding.Add('conditionsCount', Conditions);
                Finding.Add('transformsCount', Transforms);
                Finding.Add('pageId', Page::"Playbook Card ori");
                Findings.Add(Finding);
            until TempGroups.Next() = 0;
    end;

    /// <summary>Deletes only conditions and field transforms whose step is missing; blank code means every playbook.</summary>
    internal procedure RemoveOrphans(PlaybookCode: Code[20]) Removed: Integer
    var
        TempGroups: Record "Playbook Step ori" temporary;
        Step: Record "Playbook Step ori";
    begin
        Step.LockTable();
        GetOrphanGroups(PlaybookCode, TempGroups);
        if TempGroups.FindSet() then
            repeat
                Removed += DeleteChildren(TempGroups."Playbook Code", TempGroups."Step No.");
            until TempGroups.Next() = 0;
    end;

    local procedure DeleteChildren(PlaybookCode: Code[20]; StepNo: Integer): Integer
    var
        Condition: Record "Playbook Condition ori";
        Transform: Record "Playbook Transform ori";
        Conditions: Integer;
        Transforms: Integer;
    begin
        CountChildren(PlaybookCode, StepNo, Conditions, Transforms);
        Condition.SetRange("Playbook Code", PlaybookCode);
        Condition.SetRange("Step No.", StepNo);
        Condition.DeleteAll(true);
        Transform.SetRange("Playbook Code", PlaybookCode);
        Transform.SetRange("Step No.", StepNo);
        Transform.DeleteAll(true);
        if Conditions > 0 then
            LogCleanup(PlaybookCode, StepNo, Database::"Playbook Condition ori", Conditions);
        if Transforms > 0 then
            LogCleanup(PlaybookCode, StepNo, Database::"Playbook Transform ori", Transforms);
        exit(Conditions + Transforms);
    end;

    local procedure LogCleanup(PlaybookCode: Code[20]; StepNo: Integer; TableNo: Integer; RowCount: Integer)
    var
        Dimensions: Dictionary of [Text, Text];
    begin
        Dimensions.Add('PlaybookCode', PlaybookCode);
        Dimensions.Add('StepNo', Format(StepNo, 0, 9));
        Dimensions.Add('TableNo', Format(TableNo, 0, 9));
        Dimensions.Add('Count', Format(RowCount, 0, 9));
        Session.LogMessage('ORI000321', 'Removed saved rows without a step.', Verbosity::Normal,
            DataClassification::SystemMetadata, TelemetryScope::ExtensionPublisher, Dimensions);
    end;

    /// <summary>Shows a single notification before inserting a step that has legacy saved rows.</summary>
    internal procedure NotifySavedRows(PlaybookCode: Code[20]; StepNo: Integer)
    var
        SavedRows: Notification;
        Conditions: Integer;
        Transforms: Integer;
    begin
        CountChildren(PlaybookCode, StepNo, Conditions, Transforms);
        if Conditions + Transforms = 0 then
            exit;
        SavedRows.Id := 'bba0be2e-b8ee-4454-abed-b047ae81b321';
        SavedRows.Scope := NotificationScope::LocalScope;
        SavedRows.Message := StrSubstNo(SavedRowsMsg, StepNo, Conditions, Transforms);
        SavedRows.SetData('playbookCode', PlaybookCode);
        SavedRows.SetData('stepNo', Format(StepNo, 0, 9));
        SavedRows.SetData('conditions', SavedRowIds(PlaybookCode, StepNo, Database::"Playbook Condition ori"));
        SavedRows.SetData('transforms', SavedRowIds(PlaybookCode, StepNo, Database::"Playbook Transform ori"));
        SavedRows.AddAction(AttachTxt, Codeunit::"Playbook Integrity ori", 'AttachSavedRows');
        SavedRows.AddAction(DeleteTxt, Codeunit::"Playbook Integrity ori", 'DeleteSavedRows');
        SavedRows.Send();
    end;

    /// <summary>Confirms that the newly saved step owns the retained conditions and field transforms.</summary>
    procedure AttachSavedRows(SavedRows: Notification)
    var
        StepNo: Integer;
    begin
        Evaluate(StepNo, SavedRows.GetData('stepNo'), 9);
        AssertStep(CopyStr(SavedRows.GetData('playbookCode'), 1, 20), StepNo);
        SavedRows.Recall();
    end;

    /// <summary>Deletes the legacy rows explicitly selected by the notification, leaving the newly saved step and history.</summary>
    procedure DeleteSavedRows(SavedRows: Notification)
    var
        StepNo: Integer;
        PlaybookCode: Code[20];
    begin
        Evaluate(StepNo, SavedRows.GetData('stepNo'), 9);
        PlaybookCode := CopyStr(SavedRows.GetData('playbookCode'), 1, MaxStrLen(PlaybookCode));
        AssertStep(PlaybookCode, StepNo);
        DeleteSavedRowIds(PlaybookCode, StepNo, Database::"Playbook Condition ori", SavedRows.GetData('conditions'));
        DeleteSavedRowIds(PlaybookCode, StepNo, Database::"Playbook Transform ori", SavedRows.GetData('transforms'));
        SavedRows.Recall();
    end;

    local procedure SavedRowIds(PlaybookCode: Code[20]; StepNo: Integer; TableNo: Integer): Text
    var
        Rows: RecordRef;
        KeyField: FieldRef;
        RowId: Guid;
        Ids: TextBuilder;
    begin
        Rows.Open(TableNo);
        KeyField := Rows.Field(1);
        KeyField.SetRange(PlaybookCode);
        KeyField := Rows.Field(2);
        KeyField.SetRange(StepNo);
        if Rows.FindSet() then
            repeat
                RowId := Rows.Field(2000000000).Value();
                Ids.Append(Format(RowId, 0, 4) + '|');
            until Rows.Next() = 0;
        Rows.Close();
        exit(Ids.ToText());
    end;

    local procedure DeleteSavedRowIds(PlaybookCode: Code[20]; StepNo: Integer; TableNo: Integer; Ids: Text)
    var
        Rows: RecordRef;
        RowId: Guid;
        Id: Text;
        Removed: Integer;
    begin
        Rows.Open(TableNo);
        foreach Id in Ids.Split('|') do
            if Id <> '' then
                if Evaluate(RowId, Id) then
                    if Rows.GetBySystemId(RowId) then
                        if (Format(Rows.Field(1).Value()) = PlaybookCode) and (Format(Rows.Field(2).Value(), 0, 9) = Format(StepNo, 0, 9)) then begin
                            Rows.Delete(true);
                            Removed += 1;
                        end;
        Rows.Close();
        if Removed > 0 then
            LogCleanup(PlaybookCode, StepNo, TableNo, Removed);
    end;

    var
        MissingStepErr: Label 'Create step %1 first, or send the step with its conditions and field transforms in one playbook import call.', Comment = '%1 = step number, is-IS=Stofnaðu skref %1 fyrst, eða sendu skrefið með skilyrðum og reitaumbreytingum í einu innflutningskalli keðju.';
        PathTooLongErr: Label 'Renumbering would make a path longer than %1 characters. Shorten the path before renumbering.', Comment = '%1 = maximum path length, is-IS=Endurnúmerun myndi lengja slóð umfram %1 stafi. Styttu slóðina áður en skrefið er endurnúmerað.';
        ExistingStepTxt: Label 'an existing step in this playbook', Comment = 'is-IS=skref sem er til í þessari keðju';
        ImportNextStepTxt: Label 'Create the step first. To save a step, its conditions and field transforms together, use one playbook import; steps are saved before their conditions and field transforms and a failure rolls back the whole import.', Comment = 'is-IS=Stofnaðu skrefið fyrst. Til að vista skref, skilyrði þess og reitaumbreytingar saman skaltu nota einn keðjuinnflutning; skref eru vistuð á undan skilyrðum og reitaumbreytingum og villa bakfærir allan innflutninginn.';
        OrphanFindingMsg: Label 'Step %1 is missing but has %2 saved conditions and %3 field transforms.', Comment = '%1 = step number, %2 = condition count, %3 = transform count, is-IS=Skref %1 vantar en það hefur %2 vistuð skilyrði og %3 reitaumbreytingar.';
        CleanupNextStepTxt: Label 'Open this playbook card and choose Remove orphaned rows, or create the missing step to attach its saved rows.', Comment = 'is-IS=Opnaðu spjald þessarar keðju og veldu Fjarlægja munaðarlausar línur, eða stofnaðu skrefið sem vantar til að tengja vistaðar línur þess.';
        SavedRowsMsg: Label 'Step %1 has %2 saved conditions and %3 field transforms from earlier.', Comment = '%1 = step number, %2 = condition count, %3 = transform count, is-IS=Skref %1 hefur %2 vistuð skilyrði og %3 reitaumbreytingar frá því áður.';
        AttachTxt: Label 'Attach them', Comment = 'is-IS=Tengja þær';
        DeleteTxt: Label 'Delete them', Comment = 'is-IS=Eyða þeim';
}
