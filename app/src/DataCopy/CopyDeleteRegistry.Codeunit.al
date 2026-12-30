namespace Origo.Bifrost.Orchestrator;

/// <summary>Owns pending posting deletions and copy times for one group item. Memory survives rollback, so the runner always clears it.</summary>
codeunit 10035495 "Copy Delete Registry ori"
{
    Access = Internal;
    SingleInstance = true;

    var
        Pending: Dictionary of [Integer, JsonArray];
        CopyTimes: Dictionary of [Guid, DateTime];
        Active: Boolean;
        MemberIndex: Integer;
        FailureText: Text;
        ChangedErr: Label 'SourceChanged: 1 row(s); the transaction was rolled back.', Comment = 'is-IS=SourceChanged: 1 færsla; færslunni var bakkað.';
        TriggerErr: Label 'Trigger: 1 row(s); the transaction was rolled back.', Comment = 'is-IS=Trigger: 1 færsla; færslunni var bakkað.';

    /// <summary>Starts a fresh registry before entering the isolated group scope.</summary>
    internal procedure BeginGroup()
    begin
        Reset();
        Active := true;
    end;

    /// <summary>Clears pending identifiers and failure state after commit or rollback.</summary>
    internal procedure Reset()
    begin
        Clear(Pending);
        Clear(CopyTimes);
        Active := false;
        MemberIndex := 0;
        FailureText := '';
    end;

    /// <summary>True only while the group runner owns this registry.</summary>
    internal procedure IsActive(): Boolean
    begin
        exit(Active);
    end;

    /// <summary>Associates registrations with the executing member for reverse deletion and failure logs.</summary>
    internal procedure SetMember(Index: Integer)
    begin
        MemberIndex := Index;
    end;

    /// <summary>#519: keeps the finish time of a mapping until the group has committed.</summary>
    internal procedure RegisterCopyTime(MappingId: Guid; FinishedAt: DateTime)
    begin
        CopyTimes.Set(MappingId, FinishedAt);
    end;

    /// <summary>The finish time per mapping of the current group item.</summary>
    internal procedure GetCopyTimes(var Times: Dictionary of [Guid, DateTime])
    begin
        Times := CopyTimes;
    end;

    /// <summary>Registers only successfully copied rows, carrying the version captured before target triggers.</summary>
    internal procedure RegisterRows(TableNo: Integer; Rows: List of [Guid]; Versions: Dictionary of [Guid, BigInteger])
    var
        Entries: JsonArray;
        Entry: JsonObject;
        RowId: Guid;
    begin
        if not Active then
            Error('DeleteSourceNotAllowed');
        if Pending.ContainsKey(MemberIndex) then
            Entries := Pending.Get(MemberIndex);
        foreach RowId in Rows do begin
            Clear(Entry);
            Entry.Add('table', TableNo);
            Entry.Add('id', Format(RowId, 0, 4));
            Entry.Add('version', Versions.Get(RowId));
            Entries.Add(Entry);
        end;
        Pending.Set(MemberIndex, Entries);
    end;

    /// <summary>Deletes one member after all copies, inside the same Codeunit.Run rollback scope.</summary>
    internal procedure DeleteMember(Index: Integer)
    var
        Source: RecordRef;
        Entries: JsonArray;
        Entry: JsonToken;
        Value: JsonToken;
        RowId: Guid;
        RowVersion: BigInteger;
        TableNo: Integer;
        Code: Enum "Copy Issue Code ori";
    begin
        if not Pending.ContainsKey(Index) then
            exit;
        Entries := Pending.Get(Index);
        foreach Entry in Entries do begin
            Entry.AsObject().Get('table', Value);
            TableNo := Value.AsValue().AsInteger();
            Entry.AsObject().Get('id', Value);
            Evaluate(RowId, Value.AsValue().AsText());
            Entry.AsObject().Get('version', Value);
            RowVersion := Value.AsValue().AsBigInteger();
            Source.Open(TableNo);
            Source.ReadIsolation := IsolationLevel::UpdLock;
            DeleteRow(Source, RowId, RowVersion, Code);
            Source.Close();
        end;
    end;

    /// <summary>Checks existence and SystemRowVersion immediately before Delete(true); never exposes row values.</summary>
    internal procedure DeleteRow(var Source: RecordRef; RowId: Guid; RowVersion: BigInteger; var Code: Enum "Copy Issue Code ori")
    var
        CurrentVersion: BigInteger;
    begin
        Code := Code::SourceChanged;
        FailureText := ChangedErr;
        if not Source.GetBySystemId(RowId) then
            Error(ChangedErr);
        CurrentVersion := Source.Field(0).Value;
        if CurrentVersion <> RowVersion then
            Error(ChangedErr);
        Code := Code::"Trigger";
        FailureText := TriggerErr;
        Source.Delete(true);
        FailureText := '';
    end;

    /// <summary>Safe replacement for any delete subscriber error after rollback.</summary>
    internal procedure GetFailureText(): Text
    begin
        exit(FailureText);
    end;
}
