namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;

/// <summary>
/// Write fixture for Commit After Step (issue #288). Request "mode":"list" answers three items; "mode":"write"
/// inserts a Test Run Marker with source + item and raises an error when item equals failOn, so a test can see
/// the execution order and what was committed or rolled back. No provider is called.
/// </summary>
codeunit 96474 "Commit Group Fixture Msg ori" implements "Msg Interface ori", "Msg Contract ori"
{
    SingleInstance = true;

    var
        IrreversibleEffect: Boolean;

    /// <summary>Makes the fixture declare the irreversible effect (issue #288, Gunnar 04.12.2026), until reset.</summary>
    /// <param name="NewIrreversible">True to declare irreversible, false for write.</param>
    procedure SetIrreversible(NewIrreversible: Boolean)
    begin
        IrreversibleEffect := NewIrreversible;
    end;

    /// <summary>The fixture is always available in the test app.</summary>
    procedure IsEnabled(): Boolean
    begin
        exit(true);
    end;

    /// <summary>No business table is bound to the fixture.</summary>
    procedure GetFilterTableNo(): Integer
    begin
        exit(0);
    end;

    /// <summary>Describes the test fixture.</summary>
    procedure GetDescription(): Text[250]
    begin
        exit('Commit group write fixture');
    end;

    /// <summary>The fixture receives a test request.</summary>
    procedure GetMessageDirection(): Enum "Msg Direction ori"
    begin
        exit("Msg Direction ori"::Inbound);
    end;

    /// <summary>Lists three items, or writes one marker and fails on demand.</summary>
    /// <param name="Argument">Test request and response.</param>
    procedure ExecuteBifrostTask(var Argument: Record "Message Argument ori")
    var
        Marker: Record "Test Run Marker";
        Request: JsonObject;
        Response: JsonObject;
        Item: Text;
    begin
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
        if (Item <> '') and (Item = GetText(Request, 'failOn')) then
            Error(ForcedFailureErr, Marker.Source);
        Response.ReadFrom('{"status":"Success"}');
        Response.Add('written', Marker.Source);
        Argument.SetResponseJson(Response);
    end;

    /// <summary>Declares the test request envelope.</summary>
    /// <param name="Envelope">Receives the envelope.</param>
    /// <returns>True; the fixture has a contract.</returns>
    procedure GetEnvelope(var Envelope: JsonObject): Boolean
    var
        Subject: JsonObject;
    begin
        Subject.Add('use', 'notUsed');
        Envelope.Add('subject', Subject);
        Envelope.Add('dataRequired', false);
        Envelope.Add('version', '1.0');
        Envelope.Add('contentType', 'text/json');
        exit(true);
    end;

    /// <summary>Declares the fixture parameters.</summary>
    /// <param name="Parameters">Receives the fixture parameters.</param>
    /// <returns>True.</returns>
    procedure GetParameters(var Parameters: JsonArray): Boolean
    begin
        Parameters.ReadFrom('[{"name":"mode","type":"string"},{"name":"source","type":"string"},{"name":"item","type":"string"},{"name":"failOn","type":"string"}]');
        exit(true);
    end;

    /// <summary>The fixture writes a test marker in BC and does not commit.</summary>
    /// <param name="Effect">Receives the effect.</param>
    /// <returns>True.</returns>
    procedure GetEffect(var Effect: JsonObject): Boolean
    begin
        if IrreversibleEffect then
            Effect.Add('effect', 'irreversible')
        else
            Effect.Add('effect', 'write');
        Effect.Add('changes', 'Inserts one Test Run Marker row; does not commit.');
        Effect.Add('idempotent', false);
        exit(true);
    end;

    /// <summary>No additional target chapter is required by the fixture.</summary>
    /// <param name="Target">Unused optional chapter.</param>
    /// <returns>False; this chapter is absent.</returns>
    procedure GetTarget(var Target: JsonArray): Boolean
    begin
        exit(false);
    end;

    /// <summary>Declares the response.</summary>
    /// <param name="Response">Receives the response fields.</param>
    /// <returns>True.</returns>
    procedure GetResponse(var Response: JsonObject): Boolean
    begin
        Response.ReadFrom('{"contentType":"text/json","fields":[{"name":"status","type":"string"},{"name":"written","type":"string"},{"name":"items[]","type":"array","children":[{"name":"n","type":"string"}]}]}');
        exit(true);
    end;

    /// <summary>No additional errors chapter is required by the fixture.</summary>
    /// <param name="Errors">Unused optional chapter.</param>
    /// <returns>False; this chapter is absent.</returns>
    procedure GetErrors(var Errors: JsonArray): Boolean
    begin
        exit(false);
    end;

    /// <summary>No additional metering chapter is required by the fixture.</summary>
    /// <param name="Metering">Unused optional chapter.</param>
    /// <returns>False; this chapter is absent.</returns>
    procedure GetMetering(var Metering: JsonObject): Boolean
    begin
        exit(false);
    end;

    /// <summary>No additional related chapter is required by the fixture.</summary>
    /// <param name="Related">Unused optional chapter.</param>
    /// <returns>False; this chapter is absent.</returns>
    procedure GetRelated(var Related: JsonArray): Boolean
    begin
        exit(false);
    end;

    /// <summary>No additional workflow chapter is required by the fixture.</summary>
    /// <param name="Workflow">Unused optional chapter.</param>
    /// <returns>False; this chapter is absent.</returns>
    procedure GetWorkflow(var Workflow: JsonObject): Boolean
    begin
        exit(false);
    end;

    /// <summary>No additional examples chapter is required by the fixture.</summary>
    /// <param name="Examples">Unused optional chapter.</param>
    /// <returns>False; this chapter is absent.</returns>
    procedure GetExamples(var Examples: JsonArray): Boolean
    begin
        exit(false);
    end;

    /// <summary>No additional overview chapter is required by the fixture.</summary>
    /// <param name="Overview">Unused optional chapter.</param>
    /// <returns>False; this chapter is absent.</returns>
    procedure GetOverview(var Overview: Text): Boolean
    begin
        Clear(Overview);
        exit(false);
    end;

    /// <summary>No additional notes chapter is required by the fixture.</summary>
    /// <param name="Notes">Unused optional chapter.</param>
    /// <returns>False; this chapter is absent.</returns>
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
