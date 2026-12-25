namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

/// <summary>
/// Tells whether a playbook, with every playbook it starts, only reads (issue #463). The runner commits before each step, so
/// a step that writes could leave changes behind when the release or the posting is stopped.
/// </summary>
codeunit 10035109 "Playbook Read Check ori"
{
    Access = Internal;
    InherentPermissions = X;
    InherentEntitlements = X;
    // The user who releases or posts needs no right to the playbook for this answer.
    Permissions = tabledata "Playbook ori" = r,
                  tabledata "Playbook Step ori" = r;

    var
        WritesErr: Label 'Step %1 of the playbook %2 can change data or send something (%3). A check before a release or a posting may only read.', Comment = '%1 = step number, %2 = playbook code, %3 = message type|is-IS=Skref %1 í keðjunni %2 getur breytt gögnum eða sent eitthvað (%3). Athugun fyrir útgáfu eða bókun má aðeins lesa.';
        UnnamedErr: Label 'Step %1 of the playbook %2 starts another playbook, but its code is not written in the step, so it cannot be checked. Write the code of the playbook in the step.', Comment = '%1 = step number, %2 = playbook code|is-IS=Skref %1 í keðjunni %2 ræsir aðra keðju en kóði hennar er ekki skrifaður í skrefið og því er ekki hægt að prófa hana. Skrifaðu kóða keðjunnar í skrefið.';
        MissingErr: Label 'Step %1 of the playbook %2 starts the playbook %3, which does not exist.', Comment = '%1 = step number, %2 = playbook code, %3 = playbook code|is-IS=Skref %1 í keðjunni %2 ræsir keðjuna %3 sem er ekki til.';
        CycleErr: Label 'Step %1 of the playbook %2 starts the playbook %3, which is already running at that point.', Comment = '%1 = step number, %2 = playbook code, %3 = playbook code|is-IS=Skref %1 í keðjunni %2 ræsir keðjuna %3 sem er þegar í keyrslu á þeim stað.';

    /// <summary>Why the playbook may not check a document, naming the step. Empty when it only reads.</summary>
    procedure GetRefusal(PlaybookCode: Code[20]): Text
    var
        Path: List of [Code[20]];
        Approved: List of [Code[20]];
    begin
        exit(CheckPlaybook(PlaybookCode, Path, Approved));
    end;

    [InherentPermissions(PermissionObjectType::TableData, Database::"Playbook Step ori", 'r')]
    local procedure CheckPlaybook(PlaybookCode: Code[20]; Path: List of [Code[20]]; var Approved: List of [Code[20]]) Refusal: Text
    var
        Step: Record "Playbook Step ori";
    begin
        Path.Add(PlaybookCode);
        Step.SetRange("Playbook Code", PlaybookCode);
        Step.SetRange(Disabled, false);
        if Step.FindSet() then
            repeat
                Refusal := CheckStep(Step, Path, Approved);
                if Refusal <> '' then
                    exit(Refusal);
            until Step.Next() = 0;
        Path.Remove(PlaybookCode);
        Approved.Add(PlaybookCode);
    end;

    local procedure CheckStep(Step: Record "Playbook Step ori"; Path: List of [Code[20]]; var Approved: List of [Code[20]]): Text
    begin
        case Step."Step Kind" of
            Step."Step Kind"::Transform, Step."Step Kind"::StopWithError:
                exit('');
            Step."Step Kind"::Message:
                begin
                    if Step."Message Type" = "Message Type ori"::"Orchestrator.Playbook.Run" then
                        exit(CheckChild(Step, Path, Approved));
                    if OnlyReads(Step."Message Type") then
                        exit('');
                end;
        end;
        exit(StrSubstNo(WritesErr, Step."Step No.", Step."Playbook Code", TypeName(Step."Message Type")));
    end;

    [InherentPermissions(PermissionObjectType::TableData, Database::"Playbook ori", 'r')]
    local procedure CheckChild(Step: Record "Playbook Step ori"; Path: List of [Code[20]]; var Approved: List of [Code[20]]): Text
    var
        Playbook: Record "Playbook ori";
        ChildCode: Code[20];
    begin
        if not GetChildCode(Step, ChildCode) then
            exit(StrSubstNo(UnnamedErr, Step."Step No.", Step."Playbook Code"));
        if Path.Contains(ChildCode) then
            exit(StrSubstNo(CycleErr, Step."Step No.", Step."Playbook Code", ChildCode));
        if Approved.Contains(ChildCode) then
            exit('');
        Playbook.SetLoadFields(Code);
        if not Playbook.Get(ChildCode) then
            exit(StrSubstNo(MissingErr, Step."Step No.", Step."Playbook Code", ChildCode));
        exit(CheckPlaybook(ChildCode, Path, Approved));
    end;

    /// <summary>The playbook that a step runs inline, read from the request template. False when the step does not name it.</summary>
    procedure GetChildCode(Step: Record "Playbook Step ori"; var ChildCode: Code[20]): Boolean
    var
        Request: JsonObject;
        CodeText: Text;
    begin
        ChildCode := '';
        if (Step."Step Kind" <> Step."Step Kind"::Message) or (Step."Message Type" <> "Message Type ori"::"Orchestrator.Playbook.Run") then
            exit(false);
        if not Request.ReadFrom(Step.GetRequestTemplate()) then
            exit(false);
        CodeText := GetValueText(Request, 'playbookCode');
        if CodeText = '' then
            CodeText := GetValueText(Request, 'subject');
        // An @ is a reference that gets its value when the playbook runs.
        if (CodeText = '') or (StrLen(CodeText) > MaxStrLen(ChildCode)) or CodeText.Contains('@') then
            exit(false);
        ChildCode := CopyStr(CodeText, 1, MaxStrLen(ChildCode));
        exit(ChildCode <> '');
    end;

    /// <summary>A property as text, empty when it is missing, null or not a simple value.</summary>
    procedure GetValueText(Source: JsonObject; PropertyName: Text): Text
    var
        Token: JsonToken;
        Result: Text;
    begin
        if not Source.Get(PropertyName, Token) then
            exit('');
        if not Token.IsValue() then
            exit('');
        if Token.AsValue().IsNull() or Token.AsValue().IsUndefined() then
            exit('');
        // The JSON literal, so that true is never a translated Yes.
        Token.WriteTo(Result);
        if Result.StartsWith('"') then
            exit(Token.AsValue().AsText());
        exit(Result);
    end;

    /// <summary>True only when the message type itself declares that it reads. Everything unknown is refused.</summary>
    local procedure OnlyReads(MessageType: Enum "Message Type ori"): Boolean
    var
        Contract: Interface "Msg Contract ori";
        Effect: JsonObject;
    begin
        if not MessageType.Ordinals().Contains(MessageType.AsInteger()) then
            exit(false);
        Contract := MessageType;
        if not Contract.GetEffect(Effect) then
            exit(false);
        exit(GetValueText(Effect, 'effect') = 'read');
    end;

    local procedure TypeName(MessageType: Enum "Message Type ori"): Text
    var
        Index: Integer;
    begin
        Index := MessageType.Ordinals().IndexOf(MessageType.AsInteger());
        if Index > 0 then
            exit(MessageType.Names().Get(Index));
        exit(Format(MessageType.AsInteger(), 0, 9));
    end;
}
