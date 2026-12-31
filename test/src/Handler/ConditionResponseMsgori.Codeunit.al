namespace Origo.Bifrost.Orchestrator.Test;

using Microsoft.Sales.Customer;
using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;

/// <summary>A read-only nested response contract for issue #194; no provider is called.</summary>
codeunit 96491 "Condition Response Msg ori" implements "Msg Interface ori", "Msg Contract ori"
{
    // #430: one instance per session, so a test can script the answers of one step. Unscripted it answers as before.
    SingleInstance = true;
    TableNo = "Test Run Marker";

    /// <summary>#469: a child session probes the real background-session refusal as the starter.</summary>
    trigger OnRun()
    var
        TempArgument: Record "Message Argument ori" temporary;
        Handler: Codeunit "Playbook Confirm Handler ori";
        RunHandler: Codeunit "Playbook Msg Handler ori";
        Request: JsonObject;
        Initial: JsonObject;
    begin
        if Rec.Source = 'X469PREPARE' then begin
            Initial.Add('preparedSession', SessionId());
            Request.Add('playbookCode', 'X469-SESSION');
            Request.Add('initialRequest', Initial);
            TempArgument.Init();
            TempArgument.Insert();
            TempArgument.SetRequestJson(Request);
            RunHandler.ExecuteRun(TempArgument);
            Rec.Source := CopyStr(TempArgument.GetResponseJson().GetText('instanceId'), 1, MaxStrLen(Rec.Source));
            Rec.Modify();
            exit;
        end;
        // #560: UPD and a run GUID sends an update with the right version from this background session.
        if Rec.Source.StartsWith('UPD') then begin
            Request.ReadFrom('{"version":1,"lines":[{"lineNo":10000,"accountNo":"1"}]}');
            Request.Add('instanceId', CopyStr(Rec.Source, 4));
            TempArgument.Init();
            TempArgument.Insert();
            TempArgument.SetRequestJson(Request);
            Handler.ExecuteUpdateRun(TempArgument);
            Rec.Source := CopyStr(TempArgument.GetResponseJson().GetText('status'), 1, MaxStrLen(Rec.Source));
            Rec.Modify();
            exit;
        end;
        Request.Add('instanceId', Rec.Source);
        Request.Add('decision', 'confirm');
        TempArgument.Init();
        TempArgument.Insert();
        TempArgument.SetRequestJson(Request);
        Handler.ExecuteResume(TempArgument);
        Rec.Source := CopyStr(TempArgument.GetResponseJson().GetText('status'), 1, MaxStrLen(Rec.Source));
        Rec.Modify();
    end;


    var
        FailClaimId: Guid;

    /// <summary>Injects one transaction failure after files have been restaged, before an answer is committed.</summary>
    internal procedure FailConfirmationClaim(InstanceId: Guid)
    begin
        FailClaimId := InstanceId;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Playbook Wait ori", 'OnBeforeModifyEvent', '', false, false)]
    local procedure FailClaim(var Rec: Record "Playbook Wait ori"; var xRec: Record "Playbook Wait ori"; RunTrigger: Boolean)
    begin
        if IsNullGuid(FailClaimId) then
            exit;
        if (Rec."Instance ID" = FailClaimId) and (Rec.Phase = Rec.Phase::"Confirmation Claimed") then begin
            Clear(FailClaimId);
            Error('X469 claim failure');
        end;
    end;

    var
        ScriptedAnswers: List of [Text];
        CallsByStep: Dictionary of [Text, Integer];
        ScriptedStep: Text;
        ScriptedEffect: Text;
        ScriptedResponse: Text;
        LastLanguageId: Integer;
        ScriptedErrorErr: Label 'Scripted failure', Locked = true;
        RaiseTok: Label 'RAISE', Locked = true;
        EventTok: Label 'EVENT', Locked = true;

    /// <summary>Scripts the answers of the step whose request has this value in "step"; RAISE raises an error and EVENT raises the Sync test event (#462). The last answer repeats.</summary>
    procedure Script(StepKey: Text; Answers: List of [Text])
    begin
        ScriptedStep := StepKey;
        ScriptedAnswers := Answers;
        Clear(CallsByStep);
    end;

    /// <summary>Overrides the effect contract as JSON; an empty text restores the default, and NONE declares no effect.</summary>
    procedure ScriptEffect(NewEffect: Text)
    begin
        ScriptedEffect := NewEffect;
    end;

    /// <summary>Overrides the response chapter of the contract as JSON (#401); ResetScript restores the default.</summary>
    procedure ScriptResponse(NewResponse: Text)
    begin
        ScriptedResponse := NewResponse;
    end;

    /// <summary>Returns the fixture to its constant answer.</summary>
    procedure ResetScript()
    begin
        ClearAll();
    end;

    /// <summary>How often the step with this key was called since Script.</summary>
    procedure Calls(StepKey: Text): Integer
    begin
        if CallsByStep.ContainsKey(StepKey) then
            exit(CallsByStep.Get(StepKey));
    end;

    /// <summary>The language of the last call.</summary>
    procedure LastLanguage(): Integer
    begin
        exit(LastLanguageId);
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
        exit('Nested condition response fixture');
    end;

    /// <summary>The fixture receives a test request.</summary>
    procedure GetMessageDirection(): Enum "Msg Direction ori"
    begin
        exit("Msg Direction ori"::Inbound);
    end;

    /// <summary>
    /// Returns deterministic nested validation data without calling a provider. With token_id (issue #454),
    /// result.valid tells whether the step received the real value. token_id is not declared: Verify tests rely on the empty list.
    /// </summary>
    /// <param name="Argument">Test request and response.</param>
    procedure ExecuteBifrostTask(var Argument: Record "Message Argument ori")
    var
        CardCharge: Record "Card Charge Fixture ori";
        Response: JsonObject;
        Request: JsonObject;
        ResultObject: JsonObject;
        StepKey: Text;
        Answer: Text;
        Token: JsonToken;
    begin
        Argument.AssertIsLicensed();
        LastLanguageId := GlobalLanguage();
        // #401: the scripted card charge types keep their state in a table, so that a rolled back group is rolled back here too.
        if CardCharge.Execute(Argument) then
            exit;
        if ScriptedStep <> '' then begin
            Request := Argument.GetRequestJson();
            if Request.Contains('step') then
                StepKey := Request.GetText('step');
            CallsByStep.Set(StepKey, Calls(StepKey) + 1);
            // #558: a request that carries its own answer gets it: an object, or RAISE, or EMPTY for no answer.
            if Request.Get('answer', Token) then begin
                if Token.IsObject() then
                    Argument.SetResponseJson(Token.AsObject())
                else
                    if Token.AsValue().AsText() = RaiseTok then
                        Error(ScriptedErrorErr);
                exit;
            end;
            if StepKey = ScriptedStep then begin
                Answer := ScriptedAnswers.Get(1);
                if ScriptedAnswers.Count() > 1 then
                    ScriptedAnswers.RemoveAt(1);
                if Answer = RaiseTok then
                    Error(ScriptedErrorErr);
                if Answer = EventTok then begin
                    RaiseSyncEvent();
                    Answer := '{"status":"Success"}';
                end;
                Response.ReadFrom(Answer);
                Argument.SetResponseJson(Response);
                exit;
            end;
        end;
        Response.ReadFrom('{"status":"Success","result":{"valid":true,"temporary":false},"totals":[{"group":{},"Amount":1}],"primaryKey":{"LineNo_":10000}}');
        if Argument.GetRequestJson().Get('token_id', Token) then begin
            ResultObject := Response.GetObject('result');
            ResultObject.Replace('valid', Token.AsValue().AsText() = 'X454-CARD-TOKEN');
        end;
        Argument.SetResponseJson(Response);
    end;

    local procedure RaiseSyncEvent()
    var
        Customer: Record Customer;
        Events: Codeunit "Bifrost Events ori";
        MainRecord: RecordRef;
        Values: JsonObject;
    begin
        MainRecord.GetTable(Customer);
        Events.Raise("Bifrost Event Type ori"::"OrchTestSync ori", MainRecord, Values);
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

    /// <summary>Declares that the fixture takes no data parameters.</summary>
    /// <param name="Parameters">Receives the fixture parameters.</param>
    /// <returns>True; no other request parameters are accepted.</returns>
    procedure GetParameters(var Parameters: JsonArray): Boolean
    begin
        Clear(Parameters);
        exit(true);
    end;

    /// <summary>The fixture returns constant data and changes no business records.</summary>
    /// <param name="Effect">Receives the effect.</param>
    /// <returns>True; the fixture is read-only.</returns>
    procedure GetEffect(var Effect: JsonObject): Boolean
    begin
        if ScriptedEffect = 'NONE' then
            exit(false);
        if ScriptedEffect <> '' then
            exit(Effect.ReadFrom(ScriptedEffect));
        Effect.Add('effect', 'read');
        Effect.Add('changes', 'Returns deterministic test data; no business records change.');
        Effect.Add('idempotent', true);
        exit(true);
    end;

    /// <summary>No additional target chapter is required by the fixture.</summary>
    /// <param name="Target">Unused optional chapter.</param>
    /// <returns>False; this chapter is absent.</returns>
    procedure GetTarget(var Target: JsonArray): Boolean
    begin
        exit(false);
    end;

    /// <summary>Declares fixed validation children plus array and primary-key placeholder children for issue #194.</summary>
    /// <param name="Response">Receives the nested response fields.</param>
    /// <returns>True; the response is declared.</returns>
    procedure GetResponse(var Response: JsonObject): Boolean
    begin
        if ScriptedResponse <> '' then
            exit(Response.ReadFrom(ScriptedResponse));
        Response.ReadFrom('{"contentType":"text/json","fields":[{"name":"status","type":"string"},{"name":"result","type":"object","children":[{"name":"valid","type":"boolean"},{"name":"temporary","type":"boolean"}]},{"name":"totals[]","type":"array","children":[{"name":"group","type":"object"},{"name":"<field name>","type":"number"}]},{"name":"primaryKey","type":"object","children":[{"name":"<parent key fields>","type":"string"},{"name":"<line number field>","type":"integer"}]}]}');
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
}
