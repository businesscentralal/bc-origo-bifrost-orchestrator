namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
// folder-import-fragment: effect-fixture-1.fragment

/// <summary>Own contract fixture; dispatch always fails so guard tests cannot perform work, except in the commit-group mode (issue #288).</summary>
codeunit 96462 "Effect Contract Fixture ori" implements "Msg Interface ori", "Msg Contract ori"
{
    SingleInstance = true;

    var
        EffectJson: Text;
        HasEffect: Boolean;
        CommitGroupMode: Boolean;
        IrreversibleEffect: Boolean;
// folder-import-fragment: effect-fixture-2.fragment

// folder-import-fragment: effect-fixture-3.fragment

    /// <summary>Sets the complete effect chapter for the next guard call and leaves the commit-group mode.</summary>
    procedure Configure(NewEffectJson: Text; NewHasEffect: Boolean)
    begin
        EffectJson := NewEffectJson;
        HasEffect := NewHasEffect;
        CommitGroupMode := false;
        IrreversibleEffect := false;
    end;

    /// <summary>
    /// Commit After Step (issue #288): makes the fixture act as the write type Test.Orchestrator.CommitGroupWrite until
    /// Configure is called. Request "mode":"list" answers three items; "mode":"write" inserts a Test Run Marker with
    /// source + item and raises an error when item equals failOn. No provider is called.
    /// </summary>
    /// <param name="NewIrreversible">True to declare the irreversible effect, false for write.</param>
    procedure SetCommitGroupWrite(NewIrreversible: Boolean)
    begin
        CommitGroupMode := true;
        IrreversibleEffect := NewIrreversible;
    end;

    procedure GetEffect(var Effect: JsonObject): Boolean
    begin
        Clear(Effect);
        if CommitGroupMode then begin
            if IrreversibleEffect then
                Effect.Add('effect', 'irreversible')
            else
                Effect.Add('effect', 'write');
            Effect.Add('changes', 'Inserts one Test Run Marker row; does not commit.');
            Effect.Add('idempotent', false);
            exit(true);
        end;
        if EffectJson <> '' then
            Effect.ReadFrom(EffectJson);
        exit(HasEffect);
    end;

    procedure IsEnabled(): Boolean
    begin
        exit(CommitGroupMode);
    end;

    procedure GetFilterTableNo(): Integer
    begin
        exit(0);
    end;

    procedure GetDescription(): Text[250]
    begin
        if CommitGroupMode then
            exit('Commit group write fixture');
        exit('Test-only effect contract');
    end;

    procedure GetMessageDirection(): Enum "Msg Direction ori"
    begin
        if CommitGroupMode then
            exit("Msg Direction ori"::Inbound);
        exit("Msg Direction ori"::Outbound);
    end;

    procedure ExecuteBifrostTask(var Argument: Record "Message Argument ori")
    var
        Marker: Record "Test Run Marker";
        Request: JsonObject;
        Response: JsonObject;
        Item: Text;
    begin
        Argument.AssertIsLicensed();
        if CommitGroupMode then begin
            Request := Argument.GetRequestJson();
            if GetText(Request, 'mode') = 'list' then begin
                Response.ReadFrom('{"status":"Success","items":[{"n":"1"},{"n":"2"},{"n":"3"}]}');
                Argument.SetResponseJson(Response);
                exit;
            end;
            Item := GetText(Request, 'item');
            Marker.Init();
            Marker.Source := CopyStr(GetText(Request, 'source') + Item, 1, MaxStrLen(Marker.Source));
            Marker.Insert();
            // #612: "lock": "true" meets the lock that another session holds on the marker target, and raises it.
            if GetText(Request, 'lock') = 'true' then
                LockMarkerTarget();
            if (Item <> '') and (Item = GetText(Request, 'failOn')) then
                Error(ForcedFailureErr, Marker.Source);
            // Issue #359: the write member can also stand in for ODBC.Query.Run; "rowsLeftOut" makes the result truncated.
            if GetText(Request, 'output') <> '' then begin
                Argument.SetResponseJson(OdbcAnswer(Request));
                exit;
            end;
            Response.ReadFrom('{"status":"Success"}');
            Response.Add('written', Marker.Source);
            // #361 ruling 7853199723: the write member can also stand in for DataExchange.Import.Run (process false): one Data Exch. entry with
            // three LINE rows, its number returned as entryNo for the Copy Run that follows.
            if GetText(Request, 'exchDef') <> '' then
                Response.Add('entryNo', InsertExchEntry(CopyStr(GetText(Request, 'exchDef'), 1, 20)));
            Argument.SetResponseJson(Response);
            exit;
        end;
        Clear(Argument);
        Error('The effect-contract fixture must never dispatch.');
    end;

    local procedure LockMarkerTarget()
    var
        Target: Record "Copy Marker Target ori";
    begin
        Target.ReadIsolation := IsolationLevel::UpdLock;
        Target.Get(612001);
    end;

    local procedure OdbcAnswer(Request: JsonObject) Response: JsonObject
    var
        Truncated: Boolean;
    begin
        Truncated := GetText(Request, 'rowsLeftOut') = 'true';
        if Truncated and (GetText(Request, 'failOnTruncate') = 'true') then begin
            Response.ReadFrom('{"status":"Error","code":"LimitExceeded","error":"Rows were left out."}');
            exit;
        end;
        Response.ReadFrom('{"status":"Success","staged":true,"stagingId":"0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d","rowCount":3}');
        Response.Add('truncated', Truncated);
    end;

    local procedure InsertExchEntry(DefCode: Code[20]): Integer
    var
        DataCopy: Codeunit "Data Copy Tests ori";
        EntryNo: Integer;
        LineNo: Integer;
    begin
        EntryNo := DataCopy.ExchNewEntry(DefCode, false);
        for LineNo := 1 to 3 do begin
            DataCopy.ExchField(EntryNo, 'LINE', LineNo, 1, '', '', 'X361-' + Format(LineNo));
            DataCopy.ExchField(EntryNo, 'LINE', LineNo, 2, '', '', 'V' + Format(LineNo));
        end;
        exit(EntryNo);
    end;

    procedure GetEnvelope(var Envelope: JsonObject): Boolean
    var
        Subject: JsonObject;
    begin
        Clear(Envelope);
        if CommitGroupMode then begin
            Subject.Add('use', 'notUsed');
            Envelope.Add('subject', Subject);
            Envelope.Add('dataRequired', false);
            Envelope.Add('version', '1.0');
            Envelope.Add('contentType', 'text/json');
            exit(true);
        end;
        exit(false);
    end;

    procedure GetTarget(var Target: JsonArray): Boolean
    begin
        Clear(Target);
        exit(false);
    end;

    procedure GetParameters(var Parameters: JsonArray): Boolean
    begin
        Clear(Parameters);
        if CommitGroupMode then begin
            Parameters.ReadFrom('[{"name":"mode","type":"string"},{"name":"source","type":"string"},{"name":"item","type":"string"},{"name":"failOn","type":"string"},{"name":"lock","type":"string"},{"name":"exchDef","type":"string"},{"name":"entryNo","type":"string"},{"name":"stagingId","type":"string"},{"name":"output","type":"string"},{"name":"failOnTruncate","type":"boolean"},{"name":"rowsLeftOut","type":"boolean"}]');
            exit(true);
        end;
        exit(false);
    end;

    procedure GetResponse(var Response: JsonObject): Boolean
    begin
        Clear(Response);
        if CommitGroupMode then begin
            Response.ReadFrom('{"contentType":"text/json","fields":[{"name":"status","type":"string"},{"name":"written","type":"string"},{"name":"items[]","type":"array","children":[{"name":"n","type":"string"}]}]}');
            exit(true);
        end;
        exit(false);
    end;

    procedure GetErrors(var Errors: JsonArray): Boolean
    begin
        Clear(Errors);
        exit(false);
    end;

    procedure GetMetering(var Metering: JsonObject): Boolean
    begin
        Clear(Metering);
        exit(false);
    end;

    procedure GetRelated(var Related: JsonArray): Boolean
    begin
        Clear(Related);
        exit(false);
    end;

    procedure GetWorkflow(var Workflow: JsonObject): Boolean
    begin
        Clear(Workflow);
        exit(false);
    end;

    procedure GetExamples(var Examples: JsonArray): Boolean
    begin
        Clear(Examples);
        exit(false);
    end;

    procedure GetOverview(var Overview: Text): Boolean
    begin
        Clear(Overview);
        exit(false);
    end;

    procedure GetNotes(var Notes: Text): Boolean
    begin
        Clear(Notes);
        exit(false);
    end;

    local procedure GetText(Request: JsonObject; Name: Text): Text
    var
        Token: JsonToken;
    begin
        if Request.Get(Name, Token) then
            if Token.IsValue() then
                exit(Token.AsValue().AsText());
    end;

    var
        ForcedFailureErr: Label 'Forced failure at %1.', Comment = '%1 = marker source, is-IS=Þvinguð villa við %1.';
}
