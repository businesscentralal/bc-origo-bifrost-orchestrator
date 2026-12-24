namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

/// <summary>Reads for one line and one event. Writes nothing, so a failure here cannot harm the caller.</summary>
codeunit 10035507 "Playbook Event Check ori"
{
    Access = Internal;
    InherentPermissions = X;
    InherentEntitlements = X;
    // The user who causes an event needs no right to the playbook.
    Permissions = tabledata "Playbook ori" = r;

    [TryFunction]
    [InherentPermissions(PermissionObjectType::TableData, Database::"Playbook ori", 'r')]
    procedure TryPrepare(Line: Record "Playbook Event ori"; MainRecord: RecordRef; Values: JsonObject; var Matches: Boolean; var Request: Text; var Envelope: Text)
    var
        Playbook: Record "Playbook ori";
        EventMgt: Codeunit "Playbook Event Mgt ori";
        BifrostEvent: Interface "Bifrost Event ori";
        Setup: Interface "Bifrost Event Setup ori";
        IsMatch: Boolean;
        RequestEnvelope: JsonObject;
    begin
        Matches := false;
        Playbook.SetLoadFields(Code);
        if not Playbook.Get(Line."Playbook Code") then
            Error(NoPlaybookErr, Line."Playbook Code");
        // The event answers first: a line can be for another table than the one that changed.
        Setup := Line."Event Type";
        IsMatch := true;
        Setup.CheckMatch(Line.Code, MainRecord, Values, IsMatch);
        if not IsMatch then
            exit;
        BifrostEvent := Line."Event Type";
        if MainRecord.Number() <> 0 then
            if BifrostEvent.GetMainTableId(Line.Code) <> MainRecord.Number() then
                if Line."Table View" <> '' then
                    Error(WrongTableErr, MainRecord.Number());
        if not EventMgt.MatchesView(Line."Table View", MainRecord) then
            exit;
        RequestEnvelope := EventMgt.BuildEnvelope(Line, MainRecord, Values);
        RequestEnvelope.WriteTo(Envelope);
        Request := EventMgt.RequestFromEnvelope(Line, RequestEnvelope);
        Matches := true;
    end;

    var
        NoPlaybookErr: Label 'The playbook %1 does not exist.', Locked = true;
        WrongTableErr: Label 'The event passed table %1, which is not the table of the filter.', Locked = true;
}
