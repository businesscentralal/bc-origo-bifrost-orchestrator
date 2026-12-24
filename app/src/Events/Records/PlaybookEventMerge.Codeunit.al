namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;
using System.Security.Encryption;
using System.Threading;

/// <summary>Several changes of one record by one user, while the job still waits, give one run.</summary>
codeunit 10035533 "Playbook Event Merge ori"
{
    Access = Internal;
    TableNo = "JQ Parameter ori";
    InherentPermissions = X;
    InherentEntitlements = X;
    Permissions = tabledata "Job Queue Entry" = r,
                  tabledata "JQ Parameter ori" = rm;

    /// <summary>Takes a waiting run for its job: no later change can be merged into a request that is about to be read.</summary>
    trigger OnRun()
    begin
        Claim(Rec);
    end;

    [InherentPermissions(PermissionObjectType::TableData, Database::"JQ Parameter ori", 'rm')]
    local procedure Claim(var JQParameter: Record "JQ Parameter ori")
    begin
        JQParameter.ReadIsolation(IsolationLevel::UpdLock);
        JQParameter.Get(JQParameter.ID);
        if JQParameter."Event Group" = '' then
            exit;
        JQParameter."Event Group" := '';
        Clear(JQParameter."Event Data");
        JQParameter.Modify(false);
    end;

    /// <summary>One value for the line, the event, the record, the user and the chain of playbooks. Empty: never merged.</summary>
    procedure GroupKey(Line: Record "Playbook Event ori"; MainRecord: RecordRef) Group: Text[64]
    begin
        if not TryGetGroupKey(Line, MainRecord, Group) then
            exit('');
    end;

    [TryFunction]
    local procedure TryGetGroupKey(Line: Record "Playbook Event ori"; MainRecord: RecordRef; var Group: Text[64])
    var
        RecordEvents: Codeunit "Record Events ori";
        Chain: Codeunit "Playbook Event Chain ori";
        CryptographyManagement: Codeunit "Cryptography Management";
        HashAlgorithm: Option MD5,SHA1,SHA256,SHA384,SHA512;
        RecordSystemId: Guid;
    begin
        if not RecordEvents.IsRecordEvent(Line."Event Type") or (MainRecord.Number() = 0) then
            exit;
        RecordSystemId := MainRecord.Field(MainRecord.SystemIdNo()).Value();
        if IsNullGuid(RecordSystemId) then
            exit;
        Group := CopyStr(CryptographyManagement.GenerateHash(
            StrSubstNo(GroupTok, Line.Code, Line."Event Type".AsInteger(), MainRecord.Number(), RecordSystemId, UserSecurityId(), Chain.CurrentAsText()),
            HashAlgorithm::SHA256), 1, 64);
    end;

    /// <summary>
    /// Finds and locks the waiting run. A job that is on hold, failed or restarted keeps its request: a restart gives the entry
    /// another task. A fault, such as a lock that is not released in time, means a new run and never stops the user.
    /// </summary>
    [TryFunction]
    [InherentPermissions(PermissionObjectType::TableData, Database::"JQ Parameter ori", 'rm')]
    procedure TryFindWaiting(Group: Text[64]; var JQParameter: Record "JQ Parameter ori"; var Found: Boolean)
    var
        JobQueueEntry: Record "Job Queue Entry";
    begin
        Found := false;
        if Group = '' then
            exit;
        JQParameter.ReadIsolation(IsolationLevel::UpdLock);
        JQParameter.SetCurrentKey("Event Group");
        JQParameter.SetRange("Event Group", Group);
        if JQParameter.FindSet() then
            repeat
                JobQueueEntry.ReadIsolation(IsolationLevel::ReadCommitted);
                JobQueueEntry.SetLoadFields(Status, "System Task ID");
                if JobQueueEntry.Get(JQParameter.ID) then
                    Found := (JobQueueEntry.Status = JobQueueEntry.Status::Ready) and (JobQueueEntry."System Task ID" = JQParameter."Event Task ID");
            until Found or (JQParameter.Next() = 0);
    end;

    /// <summary>The two texts of the waiting run after the new change. Reads only.</summary>
    [TryFunction]
    procedure TryMerge(Line: Record "Playbook Event ori"; var JQParameter: Record "JQ Parameter ori"; NewEnvelope: Text; var Request: Text; var Envelope: Text)
    var
        EventMgt: Codeunit "Playbook Event Mgt ori";
        Waiting: JsonObject;
        Newest: JsonObject;
        Data: JsonObject;
        Token: JsonToken;
    begin
        Envelope := JQParameter.GetEventData();
        if Envelope = '' then
            Envelope := JQParameter.GetRequestData();
        Waiting.ReadFrom(Envelope);
        Newest.ReadFrom(NewEnvelope);
        Waiting.Get('data', Token);
        Data := Token.AsObject();
        Newest.Get('data', Token);
        MergeData(Data, Token.AsObject());
        Waiting.Replace('data', Data);
        // Everything else in the request (eventId, occurredAt, user) stays as the first change made it.
        Waiting.Replace('parameters', EventMgt.BuildParameters(Line.Code, Data));
        Waiting.WriteTo(Envelope);
        Request := EventMgt.RequestFromEnvelope(Line, Waiting);
    end;

    local procedure MergeData(var Data: JsonObject; Newest: JsonObject)
    var
        KnownFields: List of [Text];
        Names: JsonArray;
        OldValues: JsonObject;
        Token: JsonToken;
        NewToken: JsonToken;
        Name: Text;
    begin
        if Newest.Get('primaryKey', NewToken) then
            if Data.Contains('primaryKey') then
                Data.Replace('primaryKey', NewToken.Clone())
            else
                Data.Add('primaryKey', NewToken.Clone());
        if not Data.Get('changedFields', Token) then
            exit;
        Names := Token.AsArray();
        foreach Token in Names do
            KnownFields.Add(Token.AsValue().AsText());
        Data.Get('oldValues', Token);
        OldValues := Token.AsObject();
        Newest.Get('oldValues', NewToken);
        // A field that changed before already has its first old value, or was left out on purpose.
        foreach Name in NewToken.AsObject().Keys() do
            if not KnownFields.Contains(Name) then begin
                NewToken.AsObject().Get(Name, Token);
                OldValues.Add(Name, Token.Clone());
            end;
        Newest.Get('changedFields', NewToken);
        foreach Token in NewToken.AsArray() do
            if not KnownFields.Contains(Token.AsValue().AsText()) then
                Names.Add(Token.AsValue().AsText());
        Data.Replace('changedFields', Names);
        Data.Replace('oldValues', OldValues);
    end;

    var
        GroupTok: Label '%1|%2|%3|%4|%5|%6', Locked = true;
}
