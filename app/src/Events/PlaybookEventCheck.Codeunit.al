namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

/// <summary>Reads for one line and one event. Writes nothing, so a failure here cannot harm the caller.</summary>
codeunit 10035507 "Playbook Event Check ori"
{
    Access = Internal;
    InherentPermissions = X;
    InherentEntitlements = X;
    // The user who causes an event needs no right to the playbook.
    Permissions = tabledata "Playbook ori" = r,
                  tabledata "Playbook Step ori" = r;

    [TryFunction]
    [InherentPermissions(PermissionObjectType::TableData, Database::"Playbook ori", 'r')]
    procedure TryPrepare(Line: Record "Playbook Event ori"; MainRecord: RecordRef; Values: JsonObject; var Matches: Boolean; var Request: Text)
    var
        EventMgt: Codeunit "Playbook Event Mgt ori";
    begin
        Matches := false;
        if not PlaybookExists(Line."Playbook Code") then
            Error(NoPlaybookErr, Line."Playbook Code");
        if not IsMatch(Line, MainRecord, Values) then
            exit;
        Request := EventMgt.BuildRequest(Line, MainRecord, Values);
        Matches := true;
    end;

    /// <summary>Asks only whether the line is for this event, before anything about its playbook is looked at (issue #462).</summary>
    [TryFunction]
    procedure TryMatch(Line: Record "Playbook Event ori"; MainRecord: RecordRef; Values: JsonObject; var Matches: Boolean)
    begin
        Matches := false;
        Matches := IsMatch(Line, MainRecord, Values);
    end;

    [TryFunction]
    procedure TryBuildRequest(Line: Record "Playbook Event ori"; MainRecord: RecordRef; Values: JsonObject; var Request: Text)
    var
        EventMgt: Codeunit "Playbook Event Mgt ori";
    begin
        Request := EventMgt.BuildRequest(Line, MainRecord, Values);
    end;

    [InherentPermissions(PermissionObjectType::TableData, Database::"Playbook ori", 'r')]
    procedure PlaybookExists(PlaybookCode: Code[20]): Boolean
    var
        Playbook: Record "Playbook ori";
    begin
        Playbook.SetLoadFields(Code);
        exit(Playbook.Get(PlaybookCode));
    end;

    /// <summary>A playbook without an active step ends as completed, so as a check it would always say yes.</summary>
    [InherentPermissions(PermissionObjectType::TableData, Database::"Playbook Step ori", 'r')]
    procedure HasActiveStep(PlaybookCode: Code[20]): Boolean
    var
        PlaybookStep: Record "Playbook Step ori";
    begin
        PlaybookStep.SetRange("Playbook Code", PlaybookCode);
        PlaybookStep.SetRange(Disabled, false);
        exit(not PlaybookStep.IsEmpty());
    end;

    local procedure IsMatch(Line: Record "Playbook Event ori"; MainRecord: RecordRef; Values: JsonObject): Boolean
    var
        EventMgt: Codeunit "Playbook Event Mgt ori";
        BifrostEvent: Interface "Bifrost Event ori";
        Setup: Interface "Bifrost Event Setup ori";
        Matches: Boolean;
    begin
        // The event's own check first: a line for something else must not fail on a filter for another table.
        Setup := Line."Event Type";
        Matches := true;
        Setup.CheckMatch(Line.Code, MainRecord, Values, Matches);
        if not Matches then
            exit(false);
        BifrostEvent := Line."Event Type";
        if MainRecord.Number() <> 0 then
            if BifrostEvent.GetMainTableId(Line.Code) <> MainRecord.Number() then
                if Line."Table View" <> '' then
                    Error(WrongTableErr, MainRecord.Number());
        exit(EventMgt.MatchesView(Line."Table View", MainRecord));
    end;

    var
        NoPlaybookErr: Label 'The playbook %1 does not exist.', Comment = '%1 = playbook code|is-IS=Keðjan %1 er ekki til.';
        WrongTableErr: Label 'The event passed table %1, which is not the table of the filter.', Comment = '%1 = table number|is-IS=Atburðurinn sendi töflu %1 sem er ekki tafla síunnar.';
}
