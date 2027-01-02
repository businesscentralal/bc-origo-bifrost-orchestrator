/// <summary>
/// Reads a playbook and reports the configuration mistakes the engine accepts silently, as findings
/// with a severity (error, warning or info), the step, a code, a message and the next step to take.
/// The messages are returned in the language of the calling session. The same verification gates
/// <c>Orchestrator.Playbook.Run</c> and the enabling of a schedule: they refuse a playbook with error
/// findings, and with warnings unless the caller accepts them on purpose.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

codeunit 10035616 "Playbook Verify ori"
{
    Access = Internal;
    SingleInstance = true;
    Permissions = tabledata "Playbook ori" = R,
                  tabledata "Playbook Step ori" = R,
                  tabledata "Playbook Condition ori" = R,
                  tabledata "Scheduled Entry ori" = R;

    /// <summary>
    /// Verifies the playbook named in the request and answers with the findings.
    /// </summary>
    /// <param name="Argument">Message argument carrying the request and receiving the response.</param>
    procedure ExecuteVerify(var Argument: Record "Message Argument ori")
    var
        Playbook: Record "Playbook ori";
        Parts: Codeunit "Orch B1 Contract Parts ori";
        PlaybookCode: Code[20];
        PlaybookCodeText: Text;
        RequestJson: JsonObject;
        ResponseJson: JsonObject;
        Findings: JsonArray;
    begin
        if not Playbook.ReadPermission() then begin
            Parts.RespondReadDenied(Argument, Database::"Playbook ori", Parts.PermissionSetNextStep('BIFROST Orchestr ori'));
            exit;
        end;
        RequestJson := Argument.GetRequestJson();
        Playbook.SetLoadFields(Code);
        PlaybookCodeText := GetPlaybookCode(Argument, RequestJson);
        // #526: a code that is too long names no playbook. Cutting it off could verify another playbook.
        if StrLen(PlaybookCodeText) > MaxStrLen(PlaybookCode) then
            RaisePlaybookNotFound(Argument, PlaybookCodeText);
        PlaybookCode := CopyStr(PlaybookCodeText, 1, MaxStrLen(PlaybookCode));
        if not Playbook.Get(PlaybookCode) then
            RaisePlaybookNotFound(Argument, PlaybookCode);

        GetFindings(Playbook.Code, Findings);

        ResponseJson.Add('status', 'Success');
        ResponseJson.Add('playbookCode', Playbook.Code);
        ResponseJson.Add('valid', CountFindings(Findings, ErrorTok) = 0);
        ResponseJson.Add('errorCount', CountFindings(Findings, ErrorTok));
        ResponseJson.Add('warningCount', CountFindings(Findings, WarningTok));
        ResponseJson.Add('blockingErrorCount', CountBlockingFindings(Findings, ErrorTok));
        ResponseJson.Add('blockingWarningCount', CountBlockingFindings(Findings, WarningTok));
        ResponseJson.Add('findings', Findings);
        ResponseJson.Add('formatSamples', GetFormatSamples(Playbook.Code));
        Argument.SetResponseJson(ResponseJson);
    end;

    /// <summary>
    /// Collects the findings for one playbook, sorted by step number, then by severity (errors first) and code, then the findings about the playbook as a whole.
    /// Every step is checked, enabled or not, so a playbook built with all steps disabled can be verified
    /// before anything is switched on; a finding about a disabled step carries <c>stepDisabled: true</c>
    /// and never blocks a run or a schedule.
    /// </summary>
    /// <param name="PlaybookCode">The playbook to verify.</param>
    /// <param name="Findings">Receives one object per finding: severity, stepNo, code, message and nextStep.</param>
    procedure GetFindings(PlaybookCode: Code[20]; var Findings: JsonArray)
    var
        Step: Record "Playbook Step ori";
        StepChecks: Codeunit "Playbook Verify Step ori";
        TemplateChecks: Codeunit "Playbook Verify Template ori";
        RetryChecks: Codeunit "Playbook Retry Verify ori";
        CommitGroup: Codeunit "Playbook Effect Guard ori";
        Integrity: Codeunit "Playbook Integrity ori";
    begin
        Clear(Findings);
        Step.SetLoadFields("Step No.", Description, "Step Type", "Step Kind", "Message Type", "Iterate Array Path", "Iterate Source Step No.",
            "Next Step No. (Success)", "Next Step No. (Failure)", "Skip If Step Failed", "Result Log Paths", Disabled, Paged, "Commit After Step", "Retry Until Done", "Retry Every (Minutes)", "Max Attempts",
            "Error Text", "Exclude From Run Status",
            "Stop On Item Error", "Stop At First Success");
        Step.SetRange("Playbook Code", PlaybookCode);
        if Step.FindSet() then
            repeat
                StepChecks.CheckStep(Step, Findings);
                TemplateChecks.CheckTemplate(Step, Findings);
                RetryChecks.CheckStep(Step, Findings);
            until Step.Next() = 0;
        CommitGroup.AddFindings(PlaybookCode, Findings);
        Integrity.AddFindings(PlaybookCode, Findings);

        SortFindings(Findings);
        CheckScheduleWithErrors(PlaybookCode, Findings);
    end;

    /// <summary>Collects a sample text for every valid Format Number and Format Date line, on enabled and disabled steps.</summary>
    /// <param name="PlaybookCode">The playbook to verify.</param>
    /// <returns>The samples sorted by step number and line number; empty without such lines.</returns>
    local procedure GetFormatSamples(PlaybookCode: Code[20]) Samples: JsonArray
    var
        Step: Record "Playbook Step ori";
        TransformVerify: Codeunit "Playbook Transform Verify ori";
    begin
        Step.SetLoadFields("Step Kind", "Iterate Array Path", "Iterate Source Step No.", Disabled);
        Step.SetRange("Playbook Code", PlaybookCode);
        Step.SetRange("Step Kind", Step."Step Kind"::Transform);
        if Step.FindSet() then
            repeat
                TransformVerify.AddFormatSamples(Step, Samples);
            until Step.Next() = 0;
    end;

    /// <summary>
    /// Refuses to start a playbook that does not verify: answers PreconditionFailed on the playbook code, lists
    /// the findings that block in the answer and returns true. Errors always block; warnings block unless the
    /// caller set ignoreWarnings. Findings about disabled steps never block.
    /// </summary>
    /// <param name="Argument">The argument that receives the refusal.</param>
    /// <param name="PlaybookCode">The playbook about to run or to be scheduled.</param>
    /// <param name="IgnoreWarnings">True when the caller accepts the warnings on purpose.</param>
    /// <returns>True when the call was refused and the answer is set; the caller must stop.</returns>
    procedure RefuseIfUnsafe(var Argument: Record "Message Argument ori"; PlaybookCode: Code[20]; IgnoreWarnings: Boolean): Boolean
    var
        Blocking: JsonArray;
        ResponseJson: JsonObject;
        Summary: Text;
    begin
        if not GetBlockingFindings(PlaybookCode, IgnoreWarnings, Blocking, Summary) then
            exit(false);

        // The answer has the shape of Argument.RespondWithError (status, code, error, parameter, received, expected,
        // nextStep) and carries the blocking findings, so the caller does not have to call Verify to read them.
        // AddError records the error on the argument too (HasCollectedErrors), as RespondWithError does.
        Argument.AddError("Bifrost Error Code ori"::PreconditionFailed, Summary, 'playbookCode', PlaybookCode, ExpectedTxt, RefusedNextStepTxt);
        ResponseJson.Add('status', 'Error');
        ResponseJson.Add('code', 'PreconditionFailed');
        ResponseJson.Add('error', Summary);
        ResponseJson.Add('parameter', 'playbookCode');
        ResponseJson.Add('received', PlaybookCode);
        ResponseJson.Add('expected', ExpectedTxt);
        ResponseJson.Add('nextStep', RefusedNextStepTxt);
        ResponseJson.Add('findings', Blocking);
        Argument.SetResponseJson(ResponseJson);
        exit(true);
    end;

    /// <summary>
    /// Raises an error that lists the blocking findings when the playbook does not verify. For callers that
    /// answer with a plain error, such as the schedule dialog and the schedule table procedure.
    /// </summary>
    /// <param name="PlaybookCode">The playbook about to run or to be scheduled.</param>
    /// <param name="IgnoreWarnings">True when the caller accepts the warnings on purpose.</param>
    procedure AssertSafeToStart(PlaybookCode: Code[20]; IgnoreWarnings: Boolean)
    var
        Blocking: JsonArray;
        Summary: Text;
    begin
        if GetBlockingFindings(PlaybookCode, IgnoreWarnings, Blocking, Summary) then
            Error('%1 %2', Summary, RefusedNextStepTxt);
    end;

    /// <summary>
    /// Collects the findings that stop a playbook from starting.
    /// </summary>
    /// <param name="PlaybookCode">The playbook to verify.</param>
    /// <param name="IgnoreWarnings">True when warnings do not block.</param>
    /// <param name="Blocking">Receives the blocking findings.</param>
    /// <param name="Summary">Receives the refusal text, naming the playbook, the counts and each blocking finding.</param>
    /// <returns>True when at least one finding blocks.</returns>
    procedure GetBlockingFindings(PlaybookCode: Code[20]; IgnoreWarnings: Boolean; var Blocking: JsonArray; var Summary: Text): Boolean
    var
        Findings: JsonArray;
        Token: JsonToken;
        Finding: JsonObject;
        Lines: TextBuilder;
        Severity: Text;
    begin
        Clear(Blocking);
        Clear(Summary);
        GetFindings(PlaybookCode, Findings);
        foreach Token in Findings do begin
            Finding := Token.AsObject();
            if not Finding.Contains('stepDisabled') then begin
                Severity := GetText(Finding, 'severity');
                if (Severity = ErrorTok) or ((Severity = WarningTok) and not IgnoreWarnings) then begin
                    Blocking.Add(Finding);
                    Lines.Append(StrSubstNo(FindingLineTxt, GetText(Finding, 'stepNo'), GetText(Finding, 'code'), GetText(Finding, 'message')));
                    Lines.Append(' ');
                end;
            end;
        end;
        if Blocking.Count() = 0 then
            exit(false);
        Summary := StrSubstNo(RefusedTxt, PlaybookCode, CountFindings(Blocking, ErrorTok), CountFindings(Blocking, WarningTok), Lines.ToText().TrimEnd());
        exit(true);
    end;

    /// <summary>
    /// Counts the findings of one severity.
    /// </summary>
    /// <param name="Findings">The findings.</param>
    /// <param name="Severity">The severity, error or warning.</param>
    /// <returns>The number of findings with that severity.</returns>
    procedure CountFindings(Findings: JsonArray; Severity: Text): Integer
    var
        Token: JsonToken;
        Count: Integer;
    begin
        foreach Token in Findings do
            if GetText(Token.AsObject(), 'severity') = Severity then
                Count += 1;
        exit(Count);
    end;

    local procedure CountBlockingFindings(Findings: JsonArray; Severity: Text): Integer
    var
        Token: JsonToken;
        Finding: JsonObject;
        Count: Integer;
    begin
        foreach Token in Findings do begin
            Finding := Token.AsObject();
            if not Finding.Contains('stepDisabled') then
                if GetText(Finding, 'severity') = Severity then
                    Count += 1;
        end;
        exit(Count);
    end;

    /// <summary>
    /// Builds one finding.
    /// </summary>
    /// <param name="Severity">The severity, error or warning.</param>
    /// <param name="StepNo">The step the finding is about, or 0 for the playbook as a whole.</param>
    /// <param name="FindingCode">The stable code of the finding.</param>
    /// <param name="MessageText">What is wrong, in the language of the session.</param>
    /// <param name="NextStepText">What to do about it, in the language of the session.</param>
    /// <param name="StepDisabled">True when the step is disabled.</param>
    /// <returns>The finding object.</returns>
    internal procedure BuildFinding(Severity: Text; StepNo: Integer; FindingCode: Text; MessageText: Text; NextStepText: Text; StepDisabled: Boolean) Finding: JsonObject
    begin
        Finding.Add('severity', Severity);
        Finding.Add('stepNo', StepNo);
        Finding.Add('code', FindingCode);
        Finding.Add('message', MessageText);
        Finding.Add('nextStep', NextStepText);
        if StepDisabled then
            Finding.Add('stepDisabled', true);
    end;

    /// <summary>
    /// Adds one finding to the list.
    /// </summary>
    /// <param name="Findings">The list the finding is added to.</param>
    /// <param name="Severity">The severity, error or warning.</param>
    /// <param name="StepNo">The step the finding is about, or 0 for the playbook as a whole.</param>
    /// <param name="FindingCode">The stable code of the finding.</param>
    /// <param name="MessageText">What is wrong, in the language of the session.</param>
    /// <param name="NextStepText">What to do about it, in the language of the session.</param>
    /// <param name="StepDisabled">True when the step is disabled.</param>
    internal procedure AddFinding(var Findings: JsonArray; Severity: Text; StepNo: Integer; FindingCode: Text; MessageText: Text; NextStepText: Text; StepDisabled: Boolean)
    begin
        Findings.Add(BuildFinding(Severity, StepNo, FindingCode, MessageText, NextStepText, StepDisabled));
    end;

    /// <summary>
    /// The severity of a finding that stops a run and a schedule.
    /// </summary>
    /// <returns>The text error.</returns>
    internal procedure ErrorSeverity(): Text
    begin
        exit(ErrorTok);
    end;

    /// <summary>
    /// The severity of a finding that only tells what Verify could not check. It never stops a run or a schedule.
    /// </summary>
    /// <returns>The text info.</returns>
    internal procedure InfoSeverity(): Text
    begin
        exit(InfoTok);
    end;

    /// <summary>
    /// The severity of a finding that stops a run and a schedule unless the caller accepts it.
    /// </summary>
    /// <returns>The text warning.</returns>
    internal procedure WarningSeverity(): Text
    begin
        exit(WarningTok);
    end;

    /// <summary>
    /// Names a message type the way a step stores it: its invariant dotted name, or Unknown(ordinal) when the
    /// enum no longer lists the value (the app that provided it is gone).
    /// </summary>
    /// <param name="MessageType">The message type of a step.</param>
    /// <returns>The invariant name.</returns>
    internal procedure GetTypeName(MessageType: Enum "Message Type ori"): Text
    var
        Index: Integer;
    begin
        Index := MessageType.Ordinals().IndexOf(MessageType.AsInteger());
        if Index = 0 then
            exit(StrSubstNo(UnknownNameTok, Format(MessageType.AsInteger(), 0, 9)));
        exit(MessageType.Names().Get(Index));
    end;

    /// <summary>Registers a session-only test name for the Ask-specific checks; dispatch and all other checks retain the actual enum.</summary>
    /// <param name="TypeName">Test fixture name, or empty to clear the seam.</param>
    internal procedure SetTestAskType(TypeName: Text)
    begin
        TestAskTypeName := TypeName;
    end;

    /// <summary>Resolves only the Ask-check name seam without changing availability, role, source or unsafe-write checks.</summary>
    /// <param name="MessageType">The actual registered enum.</param>
    /// <returns>The invariant name, or Ask for the explicitly registered session fixture.</returns>
    internal procedure GetAskCheckTypeName(MessageType: Enum "Message Type ori"): Text
    var
        TypeName: Text;
    begin
        TypeName := GetTypeName(MessageType);
        if (TestAskTypeName <> '') and (TypeName = TestAskTypeName) then
            exit('LLM.Prompt.Ask');
        exit(TypeName);
    end;

    /// <summary>
    /// Tells whether a message type exists in this deployment and is enabled for the calling user in this
    /// company. An unknown ordinal and a type whose own check raises are not enabled.
    /// </summary>
    /// <param name="MessageType">The message type of a step.</param>
    /// <returns>True when the type can be dispatched.</returns>
    internal procedure IsTypeEnabled(MessageType: Enum "Message Type ori"): Boolean
    var
        Enabled: Boolean;
    begin
        if not TryIsEnabled(MessageType, Enabled) then
            exit(false);
        exit(Enabled);
    end;

    /// <summary>
    /// Tells whether the enum lists the message type: an app that provided it may be gone, and then the ordinal is unknown.
    /// </summary>
    /// <param name="MessageType">The message type of a step.</param>
    /// <returns>True when the enum lists the ordinal.</returns>
    internal procedure IsTypeListed(MessageType: Enum "Message Type ori"): Boolean
    begin
        exit(MessageType.Ordinals().Contains(MessageType.AsInteger()));
    end;

    [TryFunction]
    local procedure TryIsEnabled(MessageType: Enum "Message Type ori"; var Enabled: Boolean)
    var
        MessageTypeInterface: Interface "Msg Interface ori";
    begin
        MessageTypeInterface := MessageType;
        Enabled := MessageTypeInterface.IsEnabled();
    end;

    /// <summary>
    /// Tells whether a message type name is a write: its last segment is one of the verbs that
    /// change data or send something out (Set, Post, Delete, Create, Update, Send, ...).
    /// </summary>
    /// <param name="MessageTypeName">The invariant dotted message type name, for example "Data.Records.Set".</param>
    /// <returns>True when the message type writes.</returns>
    procedure IsWriteMessageType(MessageTypeName: Text): Boolean
    var
        Verb: Text;
        Verbs: List of [Text];
        Segments: List of [Text];
    begin
        Segments := MessageTypeName.Split('.');
        if Segments.Count() < 2 then
            exit(false);
        Verb := Segments.Get(Segments.Count());

        Verbs.AddRange('Set', 'Post', 'Delete', 'Create', 'Update', 'Insert', 'Modify', 'Cancel', 'Correct',
            'Send', 'MakeOrder', 'Release', 'Reopen', 'Approve', 'Reject', 'Register', 'Schedule', 'Enqueue');
        exit(Verbs.Contains(Verb));
    end;

    /// <summary>
    /// Tells whether a message type reads records and answers <c>noOfRecords</c> beside its <c>result</c> array:
    /// a data reader (name starts with Data. and ends in Get, Find, Search or List).
    /// </summary>
    /// <param name="MessageTypeName">The invariant dotted message type name, for example "Data.Records.Get".</param>
    /// <returns>True when the message type is a record reader.</returns>
    procedure IsRecordReaderMessageType(MessageTypeName: Text): Boolean
    var
        Verbs: List of [Text];
        Segments: List of [Text];
    begin
        if not MessageTypeName.StartsWith('Data.') then
            exit(false);
        Segments := MessageTypeName.Split('.');
        Verbs.AddRange('Get', 'Find', 'Search', 'List');
        exit(Verbs.Contains(Segments.Get(Segments.Count())));
    end;

    /// <summary>
    /// Sorts the findings by step number, then severity (errors before warnings), then code. The order is stable: findings
    /// that agree on all three keep the order they were found in. A check on one step may report about another step
    /// (ForEachSourceUnguarded names the source step), so the checks do not produce step order on their own.
    /// </summary>
    local procedure SortFindings(var Findings: JsonArray)
    var
        Sorted: JsonArray;
        Candidate: JsonToken;
        Best: JsonToken;
        Remaining: List of [Integer];
        Index: Integer;
        BestIndex: Integer;
        RemainingIndex: Integer;
        BestRemaining: Integer;
    begin
        if Findings.Count() < 2 then
            exit;
        for Index := 0 to Findings.Count() - 1 do
            Remaining.Add(Index);
        while Remaining.Count() > 0 do begin
            BestRemaining := 1;
            BestIndex := Remaining.Get(1);
            Findings.Get(BestIndex, Best);
            for RemainingIndex := 2 to Remaining.Count() do begin
                Index := Remaining.Get(RemainingIndex);
                Findings.Get(Index, Candidate);
                if SortsBefore(Candidate.AsObject(), Best.AsObject()) then begin
                    Best := Candidate;
                    BestIndex := Index;
                    BestRemaining := RemainingIndex;
                end;
            end;
            Sorted.Add(Best);
            Remaining.RemoveAt(BestRemaining);
        end;
        Findings := Sorted;
    end;

    local procedure SortsBefore(Left: JsonObject; Right: JsonObject): Boolean
    var
        LeftStep: Integer;
        RightStep: Integer;
        LeftRank: Integer;
        RightRank: Integer;
        LeftCode: Text;
        RightCode: Text;
    begin
        LeftStep := GetStepNo(Left);
        RightStep := GetStepNo(Right);
        if LeftStep <> RightStep then
            exit(LeftStep < RightStep);
        LeftRank := SeverityRank(GetText(Left, 'severity'));
        RightRank := SeverityRank(GetText(Right, 'severity'));
        if LeftRank <> RightRank then
            exit(LeftRank < RightRank);
        LeftCode := GetText(Left, 'code').ToLower();
        RightCode := GetText(Right, 'code').ToLower();
        exit(LeftCode < RightCode);
    end;

    local procedure GetStepNo(Finding: JsonObject): Integer
    var
        Token: JsonToken;
    begin
        if Finding.Get('stepNo', Token) then
            if Token.IsValue() then
                exit(Token.AsValue().AsInteger());
        exit(0);
    end;

    local procedure SeverityRank(Severity: Text): Integer
    begin
        case Severity of
            ErrorTok:
                exit(0);
            WarningTok:
                exit(1);
            else
                exit(2);
        end;
    end;

    local procedure CheckScheduleWithErrors(PlaybookCode: Code[20]; var Findings: JsonArray)
    var
        Playbook: Record "Playbook ori";
        Token: JsonToken;
        Finding: JsonObject;
        ErrorCount: Integer;
    begin
        Playbook.SetLoadFields(Code, "Orchestrator Entry ID");
        if not Playbook.Get(PlaybookCode) then
            exit;
        Playbook.CalcFields(Scheduled);
        if not Playbook.Scheduled then
            exit;

        // Only an error on an enabled step counts: that is what the next scheduled run would meet.
        foreach Token in Findings do begin
            Finding := Token.AsObject();
            if (GetText(Finding, 'severity') = ErrorTok) and not Finding.Contains('stepDisabled') then
                ErrorCount += 1;
        end;
        if ErrorCount > 0 then
            AddFinding(Findings, ErrorTok, 0, 'ScheduledWithErrors', StrSubstNo(ScheduledWithErrorsMsg, PlaybookCode, ErrorCount), ScheduledWithErrorsNextStepTxt, false);
    end;

    local procedure GetText(Source: JsonObject; PropertyName: Text): Text
    var
        Token: JsonToken;
    begin
        if not Source.Get(PropertyName, Token) then
            exit('');
        if not Token.IsValue() then
            exit('');
        exit(Token.AsValue().AsText());
    end;

    local procedure GetPlaybookCode(var Argument: Record "Message Argument ori"; RequestJson: JsonObject): Text
    var
        PlaybookCodeToken: JsonToken;
    begin
        if RequestJson.Get('playbookCode', PlaybookCodeToken) then
            exit(PlaybookCodeToken.AsValue().AsText());
        if Argument.Subject <> '' then
            exit(Argument.Subject);
        RaiseParameterError(Argument, "Bifrost Error Code ori"::MissingParameter, MissingPlaybookCodeErr, 'playbookCode', '', PlaybookExpectedTok, MissingPlaybookNextStepTok);
    end;

    local procedure RaisePlaybookNotFound(var Argument: Record "Message Argument ori"; ReceivedCode: Text)
    begin
        RaiseParameterError(Argument, "Bifrost Error Code ori"::RecordNotFound, StrSubstNo(PlaybookNotFoundErr, ReceivedCode), 'playbookCode', ReceivedCode, PlaybookExpectedTok, PlaybookNotFoundNextStepTok);
    end;

    var
        TestAskTypeName: Text;
        ErrorTok: Label 'error', Locked = true;
        WarningTok: Label 'warning', Locked = true;
        InfoTok: Label 'info', Locked = true;
        UnknownNameTok: Label 'Unknown(%1)', Locked = true;
        MissingPlaybookCodeErr: Label 'Request must include "playbookCode" in the data payload or as the subject.', Comment = 'is-IS=Beiðni verður að innihalda "playbookCode" í gagnahleðslunni eða sem viðfang.';
        PlaybookExpectedTok: Label 'the code of a playbook', Comment = 'is-IS=kóði keðju';
        MissingPlaybookNextStepTok: Label 'Send the playbook code in data.playbookCode or as the subject.', Comment = 'is-IS=Sendu kóða keðjunnar í data.playbookCode eða sem viðfang.';
        PlaybookNotFoundErr: Label 'No playbook has the code %1.', Comment = '%1 = the playbook code received, is-IS=Engin keðja hefur kóðann %1.';
        PlaybookNotFoundNextStepTok: Label 'Send the code of an existing playbook.', Comment = 'is-IS=Sendu kóða keðju sem er til.';
        RefusedTxt: Label 'Playbook %1 was not started: errors on enabled steps: %2, warnings: %3. %4', Comment = '%1 = playbook code, %2 = number of errors, %3 = number of warnings, %4 = the findings, is-IS=Keðjan %1 var ekki ræst: villur í virkum skrefum: %2, viðvaranir: %3. %4';
        FindingLineTxt: Label 'Step %1 [%2]: %3', Comment = '%1 = step no, %2 = finding code, %3 = the message, is-IS=Skref %1 [%2]: %3';
        ExpectedTxt: Label 'a playbook whose enabled steps verify without errors, and without warnings unless ignoreWarnings is true', Comment = 'is-IS=keðja þar sem virk skref sannreynast án villna, og án viðvarana nema ignoreWarnings sé true';
        RefusedNextStepTxt: Label 'Call Orchestrator.Playbook.Verify with the same playbookCode, fix the findings, then call again. A warning can be accepted on purpose with ignoreWarnings = true; an error cannot.', Comment = 'is-IS=Kallaðu á Orchestrator.Playbook.Verify með sama playbookCode, lagaðu niðurstöðurnar og kallaðu svo aftur. Viðvörun má samþykkja viljandi með ignoreWarnings = true; villu má ekki samþykkja.';
        ScheduledWithErrorsMsg: Label 'Playbook %1 is scheduled, but its enabled steps have errors (%2) that will fail the next scheduled run.', Comment = '%1 = playbook code, %2 = number of errors, is-IS=Keðjan %1 er tímasett, en virk skref hennar eru með villur (%2) sem láta næstu tímasettu keyrslu mistakast.';
        ScheduledWithErrorsNextStepTxt: Label 'Fix the errors above, or remove the schedule (delete the Scheduled Entry ori of the playbook) until they are fixed.', Comment = 'is-IS=Lagaðu villurnar hér að ofan, eða fjarlægðu tímasetninguna (eyddu Scheduled Entry ori keðjunnar) þar til þær eru lagaðar.';

    /// <summary>
    /// Raises one structured parameter error: the answer carries this code, the parameter, the received value,
    /// what was expected and the next step, instead of BusinessCentralError.
    /// </summary>
    local procedure RaiseParameterError(var Argument: Record "Message Argument ori"; ErrorCode: Enum "Bifrost Error Code ori"; Message: Text; Parameter: Text; Received: Text; Expected: Text; NextStep: Text)
    begin
        Argument.AddError(ErrorCode, Message, Parameter, Received, Expected, NextStep);
        Argument.RaiseCollectedErrors(ErrorCode, Message);
    end;
}
