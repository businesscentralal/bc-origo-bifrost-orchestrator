namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost.Orchestrator;

/// <summary>Records the playbook context the card passed to the chat FactBox.</summary>
codeunit 96478 "Playbook Chat Host Sub ori"
{
    EventSubscriberInstance = Manual;
    SingleInstance = true;

    var
        LogRowError: Text;
        AppliedCount: Integer;
        LastTableId: Integer;
        LastSystemId: Guid;
        LastCaption: Text;

    /// <summary>Clears recorded context before a scenario.</summary>
    procedure Reset()
    begin
        AppliedCount := 0;
        LastTableId := 0;
        Clear(LastSystemId);
        LastCaption := '';
        LogRowError := '';
    end;

    /// <summary>Every new step log row fails with this text while the codeunit is bound (#560); empty turns it off.</summary>
    procedure FailLogRows(ErrorText: Text)
    begin
        LogRowError := ErrorText;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Playbook Step Log ori", OnBeforeInsertEvent, '', false, false)]
    local procedure FailLogRow(var Rec: Record "Playbook Step Log ori")
    begin
        if (LogRowError <> '') and not Rec.IsTemporary() then
            Error(LogRowError);
    end;

    /// <summary>How many times the card applied a context during this bind.</summary>
    procedure GetAppliedCount(): Integer
    begin
        exit(AppliedCount);
    end;

    /// <summary>The last context arguments passed to SetRecordContext.</summary>
    procedure GetLast(var TableId: Integer; var RecordSystemId: Guid; var DataCaption: Text)
    begin
        TableId := LastTableId;
        RecordSystemId := LastSystemId;
        DataCaption := LastCaption;
    end;

    [EventSubscriber(ObjectType::Page, Page::"Playbook Card ori", 'OnChatRecordContextApplied', '', false, false)]
    local procedure OnChatRecordContextApplied(TableId: Integer; RecordSystemId: Guid; DataCaption: Text)
    begin
        Record(TableId, RecordSystemId, DataCaption);
    end;

    [EventSubscriber(ObjectType::Page, Page::"Playbook Events ori", 'OnChatRecordContextApplied', '', false, false)]
    local procedure OnEventLineContextApplied(TableId: Integer; RecordSystemId: Guid; DataCaption: Text)
    begin
        Record(TableId, RecordSystemId, DataCaption);
    end;

    local procedure Record(TableId: Integer; RecordSystemId: Guid; DataCaption: Text)
    begin
        AppliedCount += 1;
        LastTableId := TableId;
        LastSystemId := RecordSystemId;
        LastCaption := DataCaption;
    end;
}
