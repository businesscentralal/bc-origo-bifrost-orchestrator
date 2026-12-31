namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;

/// <summary>
/// State and answers of the scripted card charge types (#401), in the shape of the merged Iceland Treasury contracts
/// (IcelandTreasury.CardCharge.Export, .Run, .List, .Cancel and CardToken.List). One row is one charge line; the lines of one
/// customer in a batch are one charge. It is a table and not a codeunit because no test codeunit ID is free.
/// </summary>
table 96407 "Card Charge Fixture ori"
{
    Caption = 'Card Charge Fixture';
    DataClassification = SystemMetadata;
    InherentEntitlements = RIMDX;
    InherentPermissions = RIMDX;

    fields
    {
        field(1; "Batch ID"; Guid)
        {
            Caption = 'Batch ID';
        }
        field(2; "Line No."; Integer)
        {
            Caption = 'Line No.';
        }
        field(3; "Batch Status"; Text[20])
        {
            Caption = 'Batch Status';
        }
        field(4; "Customer No."; Code[20])
        {
            Caption = 'Customer No.';
        }
        field(5; "Entry No."; Integer)
        {
            Caption = 'Entry No.';
        }
        field(6; "Line Status"; Text[20])
        {
            Caption = 'Line Status';
        }
        field(7; "Status Reason"; Text[30])
        {
            Caption = 'Status Reason';
        }
        field(8; "Refusal Code"; Text[50])
        {
            Caption = 'Refusal Code';
        }
        field(9; "Attempt Count"; Integer)
        {
            Caption = 'Attempt Count';
        }
        field(10; "Retry After"; DateTime)
        {
            Caption = 'Retry After';
        }
        field(11; "Next Answer"; Text[10])
        {
            Caption = 'Next Answer';
        }
        field(12; "Payment Method Code"; Code[10])
        {
            Caption = 'Payment Method Code';
        }
        field(13; "Due Date"; Date)
        {
            Caption = 'Due Date';
        }
        field(14; "Refused Type"; Text[50])
        {
            Caption = 'Refused Type';
        }
        field(15; "Token Reference"; Guid)
        {
            Caption = 'Token Reference';
        }
    }

    keys
    {
        key(PK; "Batch ID", "Line No.")
        {
            Clustered = true;
        }
    }

    var
        AccessDeniedErr: Label 'CARD_CHARGE_ACCESS_DENIED: Access denied.', Locked = true;
        BatchErr: Label 'CARD_CHARGE_BATCH: The card charge batch does not exist or is cancelled.', Locked = true;
        NotCancellableErr: Label 'CARD_CHARGE_NOT_CANCELLABLE: Only a draft, retry-allowed or failed line can be cancelled.', Locked = true;
        InputErr: Label 'CARD_CHARGE_INPUT: ''%1'' has an invalid value.', Locked = true;
        RetryDeniedTok: Label 'CARD_RETRY_DENIED', Locked = true;

    /// <summary>Removes all scripted lines and refusals.</summary>
    procedure ResetAll()
    begin
        Rec.Reset();
        Rec.DeleteAll(false);
    end;

    /// <summary>Makes a scripted type refuse its caller, as a missing BIFROST TToken ori or BIFROST TCharge ori does.</summary>
    procedure Refuse(TypeName: Text[50])
    begin
        Rec.Init();
        Clear(Rec."Batch ID");
        Rec."Line No." := StrLen(TypeName);
        Rec."Refused Type" := TypeName;
        Rec.Insert(false);
    end;

    /// <summary>Adds one line of a batch. NextAnswer is what the card provider answers to the next charge: PAID, NEVER, UNKNOWN, or a refusal code that allows a retry.</summary>
    procedure AddLine(BatchId: Guid; LineNo: Integer; BatchStatus: Text[20]; CustomerNo: Code[20]; LineStatus: Text[20]; NextAnswer: Text[10])
    begin
        Rec.Init();
        Rec."Batch ID" := BatchId;
        Rec."Line No." := LineNo;
        Rec."Batch Status" := BatchStatus;
        Rec."Customer No." := CustomerNo;
        Rec."Entry No." := 401000 + LineNo;
        Rec."Line Status" := LineStatus;
        Rec."Next Answer" := NextAnswer;
        Rec."Token Reference" := CreateGuid();
        Rec.Insert(false);
    end;

    /// <summary>Sets what earlier attempts left on a line.</summary>
    procedure SetHistory(Attempts: Integer; Reason: Text[30]; Code: Text[50]; RetryAfter: DateTime)
    begin
        Rec."Attempt Count" := Attempts;
        Rec."Status Reason" := Reason;
        Rec."Refusal Code" := Code;
        Rec."Retry After" := RetryAfter;
        Rec.Modify(false);
    end;

    /// <summary>Answers a scripted card charge type; false for every other type.</summary>
    procedure Execute(var Argument: Record "Message Argument ori"): Boolean
    var
        Refusal: Record "Card Charge Fixture ori";
        Request: JsonObject;
        TypeName: Text;
    begin
        TypeName := Argument.Type.Names().Get(Argument.Type.Ordinals().IndexOf(Argument.Type.AsInteger()));
        if not (TypeName.StartsWith('Test.CardCharge.') or TypeName.StartsWith('Test.CardToken.')) then
            exit(false);
        Refusal.SetRange("Refused Type", TypeName);
        if not Refusal.IsEmpty() then begin
            Argument.RespondWithError(AccessDeniedErr);
            exit(true);
        end;
        Request := Argument.GetRequestJson();
        case Argument.Type of
            Argument.Type::"Test.CardCharge.Export":
                Export(Argument);
            Argument.Type::"Test.CardCharge.Run":
                RunCharges(Argument, Request);
            Argument.Type::"Test.CardCharge.List":
                if TextOf(Request, 'view') = 'lines' then
                    ListLines(Argument, Request)
                else
                    ListBatches(Argument, Request);
            Argument.Type::"Test.CardCharge.Cancel":
                CancelCharge(Argument, Request);
            Argument.Type::"Test.CardToken.List":
                ListCards(Argument, Request);
        end;
        exit(true);
    end;

    // The Staged batches are the selection of the export; without one the selection is empty.
    local procedure Export(var Argument: Record "Message Argument ori")
    var
        Line: Record "Card Charge Fixture ori";
        Response: JsonObject;
    begin
        Line.SetRange("Batch Status", 'Staged');
        Response.Add('status', 'Success');
        Response.Add('rowCount', Line.Count());
        Response.Add('staged', not Line.IsEmpty());
        if not Line.IsEmpty() then
            Response.Add('stagingId', IdText(CreateGuid()));
        Argument.SetResponseJson(Response);
    end;

    // With stagingId every staged batch is reserved and only the first is charged, as when maxCharges is used up.
    local procedure RunCharges(var Argument: Record "Message Argument ori"; Request: JsonObject)
    var
        Line: Record "Card Charge Fixture ori";
        Batch: JsonObject;
        Batches: JsonArray;
        Response: JsonObject;
        BatchIds: List of [Guid];
        BatchId: Guid;
        First: Boolean;
    begin
        Response.Add('status', 'Success');
        if TextOf(Request, 'stagingId') = '' then begin
            Evaluate(BatchId, TextOf(Request, 'batchId'));
            Line.SetRange("Batch ID", BatchId);
            if Line.IsEmpty() then begin
                Argument.RespondWithError(BatchErr);
                exit;
            end;
            ChargeBatch(BatchId);
            Response.Add('batchId', IdText(BatchId));
            Response.Add('remaining', Remaining(BatchId));
            Argument.SetResponseJson(Response);
            exit;
        end;
        Line.SetRange("Batch Status", 'Staged');
        if Line.FindSet() then
            repeat
                if not BatchIds.Contains(Line."Batch ID") then
                    BatchIds.Add(Line."Batch ID");
            until Line.Next() = 0;
        Line.ModifyAll("Batch Status", 'Draft', false);
        First := true;
        foreach BatchId in BatchIds do begin
            if First then
                ChargeBatch(BatchId);
            First := false;
            Clear(Batch);
            Batch.Add('batchId', IdText(BatchId));
            Batch.Add('batchStatus', StatusOf(BatchId));
            Batch.Add('remaining', Remaining(BatchId));
            Batches.Add(Batch);
        end;
        Response.Add('batches', Batches);
        Argument.SetResponseJson(Response);
    end;

    local procedure ChargeBatch(BatchId: Guid)
    var
        Line: Record "Card Charge Fixture ori";
        Open: Record "Card Charge Fixture ori";
        Charged: List of [Code[20]];
    begin
        Line.SetRange("Batch ID", BatchId);
        Line.ModifyAll("Batch Status", 'Running', false);
        Line.SetFilter("Line Status", 'Draft|RetryAllowed');
        if Line.FindSet() then
            repeat
                if not Charged.Contains(Line."Customer No.") then begin
                    Charged.Add(Line."Customer No.");
                    if Line."Retry After" <= CurrentDateTime() then
                        ChargeCustomer(Line);
                end;
            until Line.Next() = 0;
        Open.SetRange("Batch ID", BatchId);
        Open.SetFilter("Line Status", 'Draft|RetryAllowed|Unknown');
        if Open.IsEmpty() then begin
            Open.SetRange("Line Status");
            Open.ModifyAll("Batch Status", 'Completed', false);
        end;
    end;

    // One attempt for all lines of the customer. After four attempts, or with a changed amount (DENY), the retry is denied without an attempt.
    local procedure ChargeCustomer(FirstLine: Record "Card Charge Fixture ori")
    var
        Line: Record "Card Charge Fixture ori";
    begin
        Line.SetRange("Batch ID", FirstLine."Batch ID");
        Line.SetRange("Customer No.", FirstLine."Customer No.");
        if Line.FindSet() then
            repeat
                if (FirstLine."Attempt Count" >= 4) or (FirstLine."Next Answer" = 'DENY') then
                    Line."Status Reason" := RetryDeniedTok
                else begin
                    Line."Attempt Count" += 1;
                    Line."Status Reason" := '';
                    Line."Refusal Code" := '';
                    Line."Retry After" := 0DT;
                    case FirstLine."Next Answer" of
                        'PAID':
                            Line."Line Status" := 'Paid';
                        'UNKNOWN':
                            Line."Line Status" := 'Unknown';
                        'NEVER':
                            begin
                                Line."Line Status" := 'Failed';
                                Line."Status Reason" := '04';
                                Line."Refusal Code" := '04';
                            end;
                        else begin
                            Line."Line Status" := 'RetryAllowed';
                            Line."Status Reason" := FirstLine."Next Answer";
                            Line."Refusal Code" := FirstLine."Next Answer";
                            Line."Retry After" := CurrentDateTime() + 86400000;
                        end;
                    end;
                end;
                Line.Modify(false);
            until Line.Next() = 0;
    end;

    local procedure CancelCharge(var Argument: Record "Message Argument ori"; Request: JsonObject)
    var
        Line: Record "Card Charge Fixture ori";
        Response: JsonObject;
        BatchId: Guid;
        LineNo: Integer;
        NewDueDate: Date;
    begin
        Evaluate(BatchId, TextOf(Request, 'batchId'));
        Evaluate(LineNo, TextOf(Request, 'lineNo'), 9);
        if TextOf(Request, 'dueDate') <> '' then
            Evaluate(NewDueDate, TextOf(Request, 'dueDate'), 9);
        Line.Get(BatchId, LineNo);
        if not (Line."Line Status" in ['Draft', 'RetryAllowed', 'Failed']) then begin
            Argument.RespondWithError(NotCancellableErr);
            exit;
        end;
        Line.SetRange("Batch ID", BatchId);
        Line.SetRange("Customer No.", Line."Customer No.");
        Line.FindSet();
        repeat
            Line."Line Status" := 'Cancelled';
            Line."Payment Method Code" := CopyStr(TextOf(Request, 'paymentMethodCode'), 1, MaxStrLen(Line."Payment Method Code"));
            if NewDueDate <> 0D then
                Line."Due Date" := NewDueDate;
            Line.Modify(false);
        until Line.Next() = 0;
        Response.Add('status', 'Success');
        Response.Add('lineStatus', 'Cancelled');
        Argument.SetResponseJson(Response);
    end;

    local procedure ListLines(var Argument: Record "Message Argument ori"; Request: JsonObject)
    var
        Line: Record "Card Charge Fixture ori";
        Item: JsonObject;
        Lines: JsonArray;
        Response: JsonObject;
        Total: Integer;
        Take: Integer;
    begin
        Take := TakeOf(Request);
        if TextOf(Request, 'batchId') <> '' then
            Line.SetFilter("Batch ID", TextOf(Request, 'batchId'));
        if TextOf(Request, 'customerLedgerEntryNo') <> '' then
            Line.SetFilter("Entry No.", TextOf(Request, 'customerLedgerEntryNo'));
        Line.SetFilter("Line Status", TextOf(Request, 'lineStatus').Replace(',', '|'));
        if Line.FindSet() then
            repeat
                Total += 1;
                if (Total > SkipOf(Request)) and (Total <= SkipOf(Request) + Take) then begin
                    Clear(Item);
                    Item.Add('batchId', IdText(Line."Batch ID"));
                    Item.Add('lineNo', Line."Line No.");
                    Item.Add('customerLedgerEntryNo', Line."Entry No.");
                    Item.Add('customerNo', Line."Customer No.");
                    Item.Add('tokenReference', IdText(Line."Token Reference"));
                    Item.Add('status', Line."Line Status");
                    Item.Add('statusReason', Line."Status Reason");
                    Item.Add('retryAfter', TimeText(Line."Retry After"));
                    Item.Add('refusalCode', Line."Refusal Code");
                    Item.Add('attemptCount', Line."Attempt Count");
                    Lines.Add(Item);
                end;
            until Line.Next() = 0;
        Response.Add('status', 'Success');
        Response.Add('total', Total);
        Response.Add('skip', SkipOf(Request));
        Response.Add('take', Take);
        Response.Add('lines', Lines);
        Response.Add('asOf', TimeText(CurrentDateTime()));
        Argument.SetResponseJson(Response);
    end;

    local procedure ListBatches(var Argument: Record "Message Argument ori"; Request: JsonObject)
    var
        Line: Record "Card Charge Fixture ori";
        Batch: JsonObject;
        Batches: JsonArray;
        Response: JsonObject;
        Seen: List of [Guid];
    begin
        Line.SetFilter("Batch Status", TextOf(Request, 'status').Replace(',', '|'));
        if TextOf(Request, 'lineStatus') <> '' then
            Line.SetFilter("Line Status", TextOf(Request, 'lineStatus').Replace(',', '|'));
        if Line.FindSet() then
            repeat
                if not Seen.Contains(Line."Batch ID") then begin
                    Seen.Add(Line."Batch ID");
                    if (Seen.Count() > SkipOf(Request)) and (Seen.Count() <= SkipOf(Request) + TakeOf(Request)) then begin
                        Clear(Batch);
                        Batch.Add('batchId', IdText(Line."Batch ID"));
                        Batch.Add('status', Line."Batch Status");
                        Batches.Add(Batch);
                    end;
                end;
            until Line.Next() = 0;
        Response.Add('status', 'Success');
        Response.Add('total', Seen.Count());
        Response.Add('skip', SkipOf(Request));
        Response.Add('take', TakeOf(Request));
        Response.Add('batches', Batches);
        Argument.SetResponseJson(Response);
    end;

    local procedure ListCards(var Argument: Record "Message Argument ori"; Request: JsonObject)
    var
        Line: Record "Card Charge Fixture ori";
        Card: JsonObject;
        Cards: JsonArray;
        Response: JsonObject;
        Name: Text;
        Total: Integer;
    begin
        foreach Name in 'expiringFrom,expiringTo'.Split(',') do
            if Request.Contains(Name) then
                if StrLen(TextOf(Request, Name)) <> 7 then begin
                    Argument.RespondWithError(StrSubstNo(InputErr, Name));
                    exit;
                end;
        // A fixture row with the line status Card stands for one card in the list.
        Line.SetRange("Line Status", 'Card');
        if Line.FindSet() then
            repeat
                Total += 1;
                if (Total > SkipOf(Request)) and (Total <= SkipOf(Request) + TakeOf(Request)) then begin
                    Clear(Card);
                    Card.Add('tokenReference', IdText(Line."Token Reference"));
                    Cards.Add(Card);
                end;
            until Line.Next() = 0;
        Response.Add('status', 'Success');
        Response.Add('total', Total);
        Response.Add('skip', SkipOf(Request));
        Response.Add('take', TakeOf(Request));
        Response.Add('cards', Cards);
        Argument.SetResponseJson(Response);
    end;

    local procedure Remaining(BatchId: Guid): Integer
    var
        Line: Record "Card Charge Fixture ori";
    begin
        Line.SetRange("Batch ID", BatchId);
        Line.SetFilter("Line Status", 'Draft|RetryAllowed');
        exit(Line.Count());
    end;

    local procedure StatusOf(BatchId: Guid): Text
    var
        Line: Record "Card Charge Fixture ori";
    begin
        Line.SetRange("Batch ID", BatchId);
        Line.FindFirst();
        exit(Line."Batch Status");
    end;

    local procedure TakeOf(Request: JsonObject) Take: Integer
    begin
        if not Evaluate(Take, TextOf(Request, 'take'), 9) then
            Take := 25;
    end;

    local procedure SkipOf(Request: JsonObject) Skip: Integer
    begin
        if not Evaluate(Skip, TextOf(Request, 'skip'), 9) then
            Skip := 0;
    end;

    local procedure TextOf(Source: JsonObject; Name: Text): Text
    var
        Token: JsonToken;
    begin
        if Source.Get(Name, Token) then
            exit(Token.AsValue().AsText());
    end;

    local procedure IdText(Id: Guid): Text
    begin
        exit(Format(Id, 0, 4).ToLower());
    end;

    local procedure TimeText(Value: DateTime): Text
    begin
        if Value <> 0DT then
            exit(Format(Value, 0, 9));
    end;
}
