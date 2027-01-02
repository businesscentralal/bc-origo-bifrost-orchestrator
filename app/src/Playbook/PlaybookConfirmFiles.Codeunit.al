namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;
using System.Utilities;

/// <summary>Moves complete files in the caller's transaction and rewrites every saved GUID representation.</summary>
codeunit 10035117 "Playbook Confirm Files ori"
{
    Access = Internal;
    Permissions = tabledata "Playbook Confirm File ori" = RIMD;

    var
        InvalidFileErr: Label 'The confirmation file path %1 is empty or does not contain a stagingId.', Comment = '%1 = workspace path, is-IS=Staðfestingarslóðin %1 er tóm eða inniheldur ekki stagingId.';
        MissingFileErr: Label 'The staged file %1 is missing or belongs to another user. No file was moved.', Comment = '%1 = staging ID, is-IS=Sviðsettu skrána %1 vantar eða hún tilheyrir öðrum notanda. Engin skrá var færð.';

    /// <summary>Validates all named files before taking any; every write rolls back together on failure.</summary>
    internal procedure HoldFiles(InstanceId: Guid; Paths: Text)
    var
        Staging: Codeunit "Blob Staging ori";
        Workspace: Codeunit "Playbook Workspace ori";
        Root: JsonToken;
        Ids: List of [Guid];
        Id: Guid;
        Path: Text;
    begin
        if Paths.Trim() = '' then
            exit;
        Root := Workspace.GetData().AsToken();
        foreach Path in Paths.Split(',') do begin
            Path := Path.Trim().TrimStart('@');
            if Path = '' then
                Error(InvalidFileErr, Path);
            CollectPath(Root, Path, Ids, Path);
        end;
        foreach Id in Ids do
            if not Staging.Exists(Id) then
                Error(MissingFileErr, Id);
        foreach Id in Ids do
            TakeFile(InstanceId, Id, Ids.IndexOf(Id));
    end;

    local procedure CollectPath(Node: JsonToken; Path: Text; var Ids: List of [Guid]; OriginalPath: Text)
    var
        TempIteration: Record Integer temporary;
        Child: JsonToken;
        PropertyName: Text;
        Head: Text;
        Tail: Text;
        Index: Integer;
    begin
        if Path = '' then begin
            AddIds(Node, Ids, OriginalPath);
            exit;
        end;
        Index := Path.IndexOf('.');
        Head := Path;
        if Index > 0 then begin
            Head := CopyStr(Path, 1, Index - 1);
            Tail := CopyStr(Path, Index + 1);
        end;
        if Node.IsObject() then begin
            if Node.AsObject().Get(Head, Child) then begin
                CollectPath(Child, Tail, Ids, OriginalPath);
                exit;
            end;
            // Skipped forEach items leave gaps; JSON property order is not numeric order.
            foreach PropertyName in Node.AsObject().Keys() do
                if Evaluate(Index, PropertyName, 9) then
                    if (Index >= 0) and (Format(Index, 0, 9) = PropertyName) then begin
                        TempIteration.Number := Index;
                        TempIteration.Insert();
                    end;
            if TempIteration.FindSet() then begin
                repeat
                    Node.AsObject().Get(Format(TempIteration.Number, 0, 9), Child);
                    CollectPath(Child, Path, Ids, OriginalPath);
                until TempIteration.Next() = 0;
                exit;
            end;
        end;
        Error(InvalidFileErr, OriginalPath);
    end;

    local procedure AddIds(Node: JsonToken; var Ids: List of [Guid]; Path: Text)
    var
        Child: JsonToken;
        Id: Guid;
    begin
        if Node.IsArray() then begin
            if Node.AsArray().Count() = 0 then
                Error(InvalidFileErr, Path);
            foreach Child in Node.AsArray() do
                AddIds(Child, Ids, Path);
            exit;
        end;
        if not Node.IsValue() then
            Error(InvalidFileErr, Path);
        if Node.AsValue().IsNull() then
            Error(InvalidFileErr, Path);
        if not Evaluate(Id, Node.AsValue().AsText()) then
            Error(InvalidFileErr, Path);
        if IsNullGuid(Id) then
            Error(InvalidFileErr, Path);
        if not Ids.Contains(Id) then
            Ids.Add(Id);
    end;

    local procedure TakeFile(InstanceId: Guid; Id: Guid; SequenceNo: Integer)
    var
        File: Record "Playbook Confirm File ori";
        Staging: Codeunit "Blob Staging ori";
        TempBlob: Codeunit "Temp Blob";
        InStr: InStream;
        OutStr: OutStream;
        Rows: JsonArray;
        FileName: Text;
        ContentType: Text;
    begin
        if not Staging.Take(Id, TempBlob, ContentType, FileName) then
            Error(MissingFileErr, Id);
        File.Init();
        File."Instance ID" := InstanceId;
        File."Sequence No." := SequenceNo;
        File."Staging ID" := Id;
        File."File Name" := CopyStr(FileName, 1, MaxStrLen(File."File Name"));
        File."Content Type" := CopyStr(ContentType, 1, MaxStrLen(File."Content Type"));
        File.Size := TempBlob.Length();
        TempBlob.CreateInStream(InStr, TextEncoding::UTF8);
        if ReadRows(InStr, Rows) then
            File."Row Count" := Rows.Count();
        TempBlob.CreateInStream(InStr);
        File.Content.CreateOutStream(OutStr);
        CopyStream(OutStr, InStr);
        File.Insert();
    end;

    /// <summary>Parses a file held with the run. False when it is not held or not JSON.</summary>
    internal procedure ReadHeldFile(InstanceId: Guid; FileId: Guid; var Root: JsonToken): Boolean
    var
        File: Record "Playbook Confirm File ori";
        InStr: InStream;
    begin
        File.SetRange("Instance ID", InstanceId);
        File.SetRange("Staging ID", FileId);
        if not File.FindFirst() then
            exit(false);
        File.CalcFields(Content);
        File.Content.CreateInStream(InStr, TextEncoding::UTF8);
        exit(Root.ReadFrom(InStr));
    end;

    /// <summary>Writes the removed and changed lines into the held file; an unchanged file keeps its bytes.</summary>
    internal procedure ApplyEdits(InstanceId: Guid; State: JsonObject)
    var
        File: Record "Playbook Confirm File ori";
        EditLines: Codeunit "Playbook Edit Lines ori";
        Root: JsonToken;
        OutStr: OutStream;
        FileId: Guid;
        NewContent: Text;
    begin
        if not EditLines.GetFileId(State, FileId) then
            exit;
        if not ReadHeldFile(InstanceId, FileId, Root) then
            Error(MissingFileErr, FileId);
        if not EditLines.ApplyToFile(State, Root) then
            exit;
        File.SetRange("Instance ID", InstanceId);
        File.SetRange("Staging ID", FileId);
        File.FindFirst();
        Root.WriteTo(NewContent);
        Clear(File.Content);
        File.Content.CreateOutStream(OutStr, TextEncoding::UTF8);
        OutStr.WriteText(NewContent);
        File.Modify();
    end;

    /// <summary>Reads a JSON array or the root rows array of an object without rewriting the source bytes.</summary>
    internal procedure ReadRows(InStr: InStream; var Rows: JsonArray): Boolean
    var
        Root: JsonToken;
        RowList: JsonToken;
    begin
        Clear(Rows);
        if not Root.ReadFrom(InStr) then
            exit(false);
        if Root.IsArray() then begin
            Rows := Root.AsArray();
            exit(true);
        end;
        if not Root.IsObject() then
            exit(false);
        if not Root.AsObject().Get('rows', RowList) then
            exit(false);
        if not RowList.IsArray() then
            exit(false);
        Rows := RowList.AsArray();
        exit(true);
    end;

    /// <summary>Restages exact bytes as the user who confirms and removes all copies only in the successful answer transaction.</summary>
    internal procedure ReturnFiles(InstanceId: Guid; var State: JsonObject)
    var
        File: Record "Playbook Confirm File ori";
        Staging: Codeunit "Blob Staging ori";
        InStr: InStream;
        NewId: Guid;
        StateText: Text;
    begin
        State.WriteTo(StateText);
        File.SetRange("Instance ID", InstanceId);
        if File.FindSet() then
            repeat
                File.CalcFields(Content);
                File.Content.CreateInStream(InStr);
                NewId := Staging.Create(InStr, File."File Name", File."Content Type", 'Orchestrator');
                StateText := ReplaceId(StateText, File."Staging ID", NewId);
            until File.Next() = 0;
        State.ReadFrom(StateText);
        File.DeleteAll();
    end;

    /// <summary>Replaces GUIDs case-insensitively, with or without braces and hyphens, including embedded strings.</summary>
    internal procedure ReplaceId(Value: Text; OldId: Guid; NewId: Guid): Text
    var
        Forms: List of [Text];
        Form: Text;
        Replacement: Text;
        Position: Integer;
        Result: TextBuilder;
    begin
        Forms.Add('{' + LowerCase(Format(OldId, 0, 4)) + '}');
        Forms.Add(LowerCase(Format(OldId, 0, 4)));
        Forms.Add('{' + DelChr(LowerCase(Format(OldId, 0, 4)), '=', '-') + '}');
        Forms.Add(DelChr(LowerCase(Format(OldId, 0, 4)), '=', '-'));
        Replacement := Format(NewId, 0, 4);
        foreach Form in Forms do begin
            Clear(Result);
            Position := LowerCase(Value).IndexOf(Form);
            while Position > 0 do begin
                Result.Append(CopyStr(Value, 1, Position - 1));
                Result.Append(Replacement);
                Value := CopyStr(Value, Position + StrLen(Form));
                Position := LowerCase(Value).IndexOf(Form);
            end;
            Result.Append(Value);
            Value := Result.ToText();
        end;
        exit(Value);
    end;
}
