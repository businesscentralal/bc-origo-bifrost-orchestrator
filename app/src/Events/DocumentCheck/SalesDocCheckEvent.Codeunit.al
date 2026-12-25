namespace Origo.Bifrost.Orchestrator;

using Microsoft.Sales.Document;
using Origo.Bifrost;

/// <summary>The two sales events that check a document before it is released or posted (issue #463).</summary>
codeunit 10035106 "Sales Doc. Check Event ori" implements "Bifrost Event ori"
{
    Access = Internal;
    InherentPermissions = X;
    InherentEntitlements = X;

    var
        DocumentTypeTok: Label 'documentType', Locked = true;
        NoTok: Label 'no', Locked = true;
        PartyTok: Label 'customerNo', Locked = true;
        PostingDateTok: Label 'postingDate', Locked = true;
        DocumentDateTok: Label 'documentDate', Locked = true;
        DueDateTok: Label 'dueDate', Locked = true;
        DocumentTypeLbl: Label 'Type of the document, for example Invoice.', Comment = 'is-IS=Tegund skjalsins, til dæmis Invoice.';
        NoLbl: Label 'Number of the document.', Comment = 'is-IS=Númer skjalsins.';
        PartyLbl: Label 'Sell-to customer number.', Comment = 'is-IS=Númer viðskiptamanns sem selt er til.';
        PostingDateLbl: Label 'Posting date. Empty text when the document has none.', Comment = 'is-IS=Bókunardagsetning. Auður texti ef hún er ekki á skjalinu.';
        DocumentDateLbl: Label 'Document date. Empty text when the document has none.', Comment = 'is-IS=Dagsetning skjals. Auður texti ef hún er ekki á skjalinu.';
        DueDateLbl: Label 'Due date. Empty text when the document has none.', Comment = 'is-IS=Gjalddagi. Auður texti ef hann er ekki á skjalinu.';

    procedure GetMainTableId(SetupCode: Code[20]): Integer
    begin
        exit(Database::"Sales Header");
    end;

    /// <summary>These events only run at once. The listener never moves them to the background.</summary>
    procedure IsSyncAllowed(SetupCode: Code[20]): Boolean
    begin
        exit(true);
    end;

    procedure GetValueDefinitions(SetupCode: Code[20]; var Definitions: JsonArray)
    begin
        AddDefinition(Definitions, DocumentTypeTok, 'text', DocumentTypeLbl);
        AddDefinition(Definitions, NoTok, 'text', NoLbl);
        AddDefinition(Definitions, PartyTok, 'text', PartyLbl);
        AddDefinition(Definitions, PostingDateTok, 'date', PostingDateLbl);
        AddDefinition(Definitions, DocumentDateTok, 'date', DocumentDateLbl);
        AddDefinition(Definitions, DueDateTok, 'date', DueDateLbl);
    end;

    local procedure AddDefinition(var Definitions: JsonArray; Name: Text; ValueType: Text; Description: Text)
    var
        Definition: JsonObject;
    begin
        Definition.Add('name', Name);
        Definition.Add('type', ValueType);
        Definition.Add('description', Description);
        Definitions.Add(Definition);
    end;

    procedure BuildRequest(SetupCode: Code[20]; MainRecord: RecordRef; Values: JsonObject; var Data: JsonObject)
    var
        Value: JsonToken;
        Name: Text;
    begin
        foreach Name in Values.Keys() do begin
            Values.Get(Name, Value);
            Data.Add(Name, Value.Clone());
        end;
    end;

    procedure GetSample(SetupCode: Code[20]; var MainRecord: RecordRef; var Values: JsonObject): Boolean
    var
        SalesHeader: Record "Sales Header";
    begin
        if not SalesHeader.ReadPermission() then
            exit(false);
        if not SalesHeader.FindLast() then
            exit(false);
        MainRecord.GetTable(SalesHeader);
        Values := GetValues(SalesHeader);
        exit(true);
    end;

    /// <summary>The values as they are in the caller's record, which can have changes that are not saved.</summary>
    procedure GetValues(SalesHeader: Record "Sales Header") Values: JsonObject
    var
        TypeIndex: Integer;
    begin
        TypeIndex := SalesHeader."Document Type".Ordinals().IndexOf(SalesHeader."Document Type".AsInteger());
        Values.Add(DocumentTypeTok, SalesHeader."Document Type".Names().Get(TypeIndex));
        Values.Add(NoTok, SalesHeader."No.");
        Values.Add(PartyTok, SalesHeader."Sell-to Customer No.");
        AddDate(Values, PostingDateTok, SalesHeader."Posting Date");
        AddDate(Values, DocumentDateTok, SalesHeader."Document Date");
        AddDate(Values, DueDateTok, SalesHeader."Due Date");
    end;

    local procedure AddDate(var Values: JsonObject; Name: Text; DateValue: Date)
    var
    begin
        if DateValue <> 0D then begin
            Values.Add(Name, Format(DateValue, 0, 9));
            exit;
        end;
        Values.Add(Name, '');
    end;
}
