namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

/// <summary>
/// The event Webhook Received: reports Foundation's inbound webhooks and owns the source and type settings of a line.
/// The content of a webhook is data from outside: it is never used as a filter and never written to telemetry or errors.
/// </summary>
codeunit 10035513 "Webhook Event ori" implements "Bifrost Event ori", "Bifrost Event Setup ori"
{
    Access = Internal;
    InherentPermissions = X;
    InherentEntitlements = X;

    var
        SourceTok: Label 'source', Locked = true;
        TypeTok: Label 'type', Locked = true;
        HeadersTok: Label 'headers', Locked = true;
        BodyTok: Label 'body', Locked = true;
        SecretHeadersTok: Label 'authorization,proxy-authorization,cookie,set-cookie,x-webhook-secret,x-functions-key,x-api-key,api-key', Locked = true;
        SourceDescriptionLbl: Label 'The source system of the webhook, webhook/inbound when the sender named none.', Comment = 'is-IS=Upprunakerfi vefkróksins, webhook/inbound ef sendandinn nefndi ekkert.';
        TypeDescriptionLbl: Label 'The event type the sender reported. It can be empty.', Comment = 'is-IS=Atburðartegundin sem sendandinn gaf upp. Hún getur verið auð.';
        HeadersDescriptionLbl: Label 'The forwarded headers, without the headers that carry keys or cookies.', Comment = 'is-IS=Áframsendu hausarnir, án hausa sem bera lykla eða vafrakökur.';
        BodyDescriptionLbl: Label 'The body: a JSON object or list as JSON, any other body as text.', Comment = 'is-IS=Meginmálið: JSON-hlutur eða listi sem JSON, annað meginmál sem texti.';
        AllLbl: Label 'All webhooks', Comment = 'is-IS=Allir vefkrókar';
        SourceSummaryLbl: Label 'Source: %1', Comment = '%1 = filter|is-IS=Uppruni: %1';
        TypeSummaryLbl: Label 'Type: %1', Comment = '%1 = filter|is-IS=Tegund: %1';
        UnknownSettingErr: Label 'Unknown setting %1. The settings are source and type.', Comment = '%1 = name|is-IS=Óþekkt stilling %1. Stillingarnar eru source og type.';
        NotTextErr: Label 'The setting %1 must be a text of at most 250 characters.', Comment = '%1 = name|is-IS=Stillingin %1 þarf að vera texti, mest 250 stafir.';

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Webhook Inbound Events ori", OnWebhookReceived, '', false, false)]
    local procedure ReportWebhook(EventSource: Text; EventType: Text; HeadersJson: Text; BodyJson: Text; var Handled: Boolean)
    var
        Line: Record "Playbook Event ori";
        BifrostEvents: Codeunit "Bifrost Events ori";
    begin
        // Without a line nothing is read, so the webhook is answered as before.
        Line.SetCurrentKey("Event Type", Enabled);
        Line.SetRange("Event Type", "Bifrost Event Type ori"::"Webhook Received ori");
        Line.SetRange(Enabled, true);
        if Line.IsEmpty() then
            exit;
        // Another app can have handled the webhook already, so Handled is never set to false.
        if BifrostEvents.Raise("Bifrost Event Type ori"::"Webhook Received ori", GetValues(EventSource, EventType, HeadersJson, BodyJson)) then
            Handled := true;
    end;

    internal procedure GetValues(EventSource: Text; EventType: Text; HeadersJson: Text; BodyJson: Text) Values: JsonObject
    begin
        Values.Add(SourceTok, EventSource);
        Values.Add(TypeTok, EventType);
        Values.Add(HeadersTok, SafeHeaders(HeadersJson));
        AddBody(Values, BodyJson);
    end;

    local procedure SafeHeaders(HeadersJson: Text) Result: JsonObject
    var
        Headers: JsonToken;
        Value: JsonToken;
        Name: Text;
    begin
        // Anything but an object is left out, because the names cannot be checked.
        if not Headers.ReadFrom(HeadersJson) then
            exit;
        if not Headers.IsObject() then
            exit;
        foreach Name in Headers.AsObject().Keys() do
            if not SecretHeadersTok.Split(',').Contains(LowerCase(Name)) then begin
                Headers.AsObject().Get(Name, Value);
                Result.Add(Name, Value);
            end;
    end;

    /// <summary>An object, a list, a text and null are passed on as they are; a number or true/false as its JSON text.</summary>
    local procedure AddBody(var Values: JsonObject; BodyJson: Text)
    var
        Body: JsonToken;
        First: Text;
    begin
        First := CopyStr(BodyJson, 1, 1);
        if (First in ['{', '[', '"']) or (BodyJson = 'null') then
            if Body.ReadFrom(BodyJson) then begin
                Values.Add(BodyTok, Body);
                exit;
            end;
        Values.Add(BodyTok, BodyJson);
    end;

    procedure GetMainTableId(SetupCode: Code[20]): Integer
    begin
        exit(0);
    end;

    /// <summary>Always true. The listener queues the run when the caller has a change that is not saved yet.</summary>
    procedure IsSyncAllowed(SetupCode: Code[20]): Boolean
    begin
        exit(true);
    end;

    procedure GetValueDefinitions(SetupCode: Code[20]; var Definitions: JsonArray)
    begin
        AddDefinition(Definitions, SourceTok, 'text', SourceDescriptionLbl);
        AddDefinition(Definitions, TypeTok, 'text', TypeDescriptionLbl);
        AddDefinition(Definitions, HeadersTok, 'object', HeadersDescriptionLbl);
        AddDefinition(Definitions, BodyTok, 'object', BodyDescriptionLbl);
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

    /// <summary>A fixed, invented example: a webhook has no record and earlier deliveries are not kept.</summary>
    procedure GetSample(SetupCode: Code[20]; var MainRecord: RecordRef; var Values: JsonObject): Boolean
    begin
        Clear(Values);
        Values := GetValues('example/source', 'example.event', '{"x-example-header":"example"}', '{"example":"value"}');
        exit(true);
    end;

    procedure HasSetupPage(SetupCode: Code[20]): Boolean
    begin
        exit(true);
    end;

    procedure OpenSetup(SetupCode: Code[20])
    var
        Setup: Record "Webhook Event Setup ori";
    begin
        Setup.FilterGroup(2);
        Setup.SetRange(Code, SetupCode);
        Setup.FilterGroup(0);
        Page.RunModal(Page::"Webhook Event Setup ori", Setup);
    end;

    procedure GetSummary(SetupCode: Code[20]): Text
    var
        Setup: Record "Webhook Event Setup ori";
        Summary: Text;
    begin
        if not Setup.Get(SetupCode) then
            exit(AllLbl);
        if Setup."Source Filter" <> '' then
            Summary := StrSubstNo(SourceSummaryLbl, Setup."Source Filter");
        if Setup."Type Filter" <> '' then begin
            if Summary <> '' then
                Summary += ', ';
            Summary += StrSubstNo(TypeSummaryLbl, Setup."Type Filter");
        end;
        if Summary = '' then
            exit(AllLbl);
        exit(Summary);
    end;

    procedure CheckMatch(SetupCode: Code[20]; MainRecord: RecordRef; Values: JsonObject; var IsMatch: Boolean)
    var
        Setup: Record "Webhook Event Setup ori";
    begin
        if not IsMatch then
            exit;
        if not Setup.Get(SetupCode) then
            exit;
        IsMatch := Setup.Matches(ReadText(Values, SourceTok), ReadText(Values, TypeTok));
    end;

    local procedure ReadText(Values: JsonObject; Name: Text): Text
    var
        Value: JsonToken;
    begin
        if Values.Get(Name, Value) then
            if Value.IsValue() then
                if not Value.AsValue().IsNull() then
                    exit(Value.AsValue().AsText());
    end;

    procedure GetSettings(SetupCode: Code[20]; var Settings: JsonObject)
    var
        Setup: Record "Webhook Event Setup ori";
    begin
        if Setup.Get(SetupCode) then;
        Settings.Add(SourceTok, Setup."Source Filter");
        Settings.Add(TypeTok, Setup."Type Filter");
    end;

    /// <summary>A setting that is left out keeps its value.</summary>
    procedure SetSettings(SetupCode: Code[20]; Settings: JsonObject)
    var
        Setup: Record "Webhook Event Setup ori";
        Name: Text;
        Exists: Boolean;
    begin
        Exists := Setup.Get(SetupCode);
        if not Exists then begin
            Setup.Init();
            Setup.Code := SetupCode;
        end;
        foreach Name in Settings.Keys() do
            case Name of
                SourceTok:
                    Setup.Validate("Source Filter", ReadSetting(Settings, Name));
                TypeTok:
                    Setup.Validate("Type Filter", ReadSetting(Settings, Name));
                else
                    Error(UnknownSettingErr, Name);
            end;
        if Exists then
            Setup.Modify(true)
        else
            Setup.Insert(true);
    end;

    local procedure ReadSetting(Settings: JsonObject; Name: Text): Text[250]
    var
        Value: JsonToken;
        Json: Text;
        Result: Text[250];
    begin
        Settings.Get(Name, Value);
        // AsText also turns a number or true/false into text, so the kind is read from the JSON itself.
        Value.WriteTo(Json);
        if not Json.StartsWith('"') then
            Error(NotTextErr, Name);
        if StrLen(Value.AsValue().AsText()) > MaxStrLen(Result) then
            Error(NotTextErr, Name);
        exit(CopyStr(Value.AsValue().AsText(), 1, MaxStrLen(Result)));
    end;

    procedure DeleteSettings(SetupCode: Code[20])
    var
        Setup: Record "Webhook Event Setup ori";
    begin
        // Without the trigger: the line is being deleted or has another event, so it is not to be turned off here.
        if Setup.Get(SetupCode) then
            Setup.Delete(false);
    end;
}
