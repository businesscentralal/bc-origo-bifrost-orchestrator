namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;
using System.Environment;

/// <summary>Checks of a setup line, and building of the request it sends.</summary>
codeunit 10035506 "Playbook Event Mgt ori"
{
    Access = Public;
    InherentPermissions = X;
    InherentEntitlements = X;

    var
        NoEventErr: Label 'Select an event. Line %1 has no event, or the app that owns it is not installed.', Comment = '%1 = line code|is-IS=Veldu atburð. Lína %1 hefur engan atburð eða appið sem á hann er ekki uppsett.';
        NoPlaybookErr: Label 'Select an existing playbook on line %1.', Comment = '%1 = line code|is-IS=Veldu keðju sem er til á línu %1.';
        NoSyncErr: Label 'This event cannot run the playbook at once. Select a background run on line %1.', Comment = '%1 = line code|is-IS=Þessi atburður getur ekki keyrt keðjuna strax. Veldu bakgrunnskeyrslu á línu %1.';
        OnlySyncErr: Label 'This event checks a document before it is released or posted, so the playbook must run at once. Select Sync on line %1.', Comment = '%1 = line code|is-IS=Þessi atburður athugar skjal áður en það er gefið út eða bókað og því þarf keðjan að keyra strax. Veldu Strax á línu %1.';
        NoActiveStepErr: Label 'The playbook %1 has no active step, so it cannot check anything. Add a step, or select another playbook on line %2.', Comment = '%1 = playbook code, %2 = line code|is-IS=Keðjan %1 er ekki með neitt virkt skref og getur því ekki athugað neitt. Bættu við skrefi eða veldu aðra keðju á línu %2.';
        NoTableErr: Label 'This event has no record, so line %1 cannot have a table filter.', Comment = '%1 = line code|is-IS=Þessi atburður hefur enga færslu og því getur lína %1 ekki haft töflusíu.';
        InvalidViewErr: Label 'The table filter is not valid: %1', Comment = '%1 = reason|is-IS=Töflusían er ekki gild: %1';
        FlowFieldErr: Label 'The table filter cannot use the field %1, because it is calculated.', Comment = '%1 = field caption|is-IS=Töflusían getur ekki notað reitinn %1 þar sem hann er reiknaður.';
        NoParamErr: Label 'Line %1 sends only the parameters, so it needs at least one parameter.', Comment = '%1 = line code|is-IS=Lína %1 sendir aðeins færibreyturnar og þarf því að minnsta kosti eina færibreytu.';
        BadNameErr: Label 'The parameter name %1 is empty or has an empty part.', Comment = '%1 = parameter name|is-IS=Heiti færibreytunnar %1 er autt eða hefur auðan hluta.';
        TwiceErr: Label 'The parameter name %1 is used twice.', Comment = '%1 = parameter name|is-IS=Heiti færibreytunnar %1 er notað tvisvar.';
        NestErr: Label 'The parameter names %1 and %2 cannot both be used, because one holds the other.', Comment = '%1, %2 = parameter names|is-IS=Ekki er hægt að nota bæði heitin %1 og %2 þar sem annað inniheldur hitt.';
        BadNumberErr: Label 'The value of the parameter %1 is not a number. Use a full stop as the decimal sign.', Comment = '%1 = parameter name|is-IS=Gildi færibreytunnar %1 er ekki tala. Notaðu punkt sem tugatákn.';
        BadBooleanErr: Label 'The value of the parameter %1 must be true or false.', Comment = '%1 = parameter name|is-IS=Gildi færibreytunnar %1 þarf að vera true eða false.';
        BadReferenceErr: Label 'The event does not have the value %1. Use @data.tableName, @data.systemId, @data.primaryKey or a value of the event.', Comment = '%1 = reference|is-IS=Atburðurinn hefur ekki gildið %1. Notaðu @data.tableName, @data.systemId, @data.primaryKey eða gildi atburðarins.';
        ReferenceTok: Label '@data.', Locked = true;
        AffixTok: Label ' ori', Locked = true;
        SelectTableErr: Label 'Select a table in the setup of line %1 before you set the table filter.', Comment = '%1 = line code|is-IS=Veldu töflu í uppsetningu línu %1 áður en þú setur töflusíuna.';

    /// <summary>True when the app that owns the event is installed.</summary>
    procedure IsEventAvailable(EventType: Enum "Bifrost Event Type ori"): Boolean
    begin
        if EventType.AsInteger() = 0 then
            exit(false);
        exit(Enum::"Bifrost Event Type ori".Ordinals().Contains(EventType.AsInteger()));
    end;

    /// <summary>
    /// The events that check a document before it is released or posted (issue #463). They only run at once, never in the
    /// background, and their playbooks may only read. This is the one list of these events.
    /// </summary>
    procedure IsDocumentCheck(EventType: Enum "Bifrost Event Type ori"): Boolean
    begin
        exit(EventType in [
            EventType::SalesDocumentBeforeRelease,
            EventType::SalesDocumentBeforePosting,
            EventType::PurchaseDocumentBeforeRelease,
            EventType::PurchaseDocumentBeforePosting]);
    end;

    /// <summary>Identifies the environment, so that a copy of it does not run.</summary>
    procedure EnvironmentKey(): Text
    var
        EnvironmentInformation: Codeunit "Environment Information";
    begin
        exit(TenantId() + '|' + EnvironmentInformation.GetEnvironmentName());
    end;

    /// <summary>Errors when the line cannot be turned on.</summary>
    procedure CheckLine(Line: Record "Playbook Event ori")
    var
        Playbook: Record "Playbook ori";
        Param: Record "Playbook Event Param ori";
        DocSent: Codeunit "Playbook Doc Sent ori";
        BifrostEvent: Interface "Bifrost Event ori";
        Setup: Interface "Bifrost Event Setup ori";
    begin
        if not IsEventAvailable(Line."Event Type") then
            Error(NoEventErr, Line.Code);
        if not Playbook.Get(Line."Playbook Code") then
            Error(NoPlaybookErr, Line.Code);
        if Line."Event Type" = Line."Event Type"::"Document Sent ori" then
            DocSent.CheckSettings(Line.Code);
        BifrostEvent := Line."Event Type";
        if IsDocumentCheck(Line."Event Type") and (Line."Run Mode" <> Line."Run Mode"::Sync) then
            Error(OnlySyncErr, Line.Code);
        if (Line."Run Mode" = Line."Run Mode"::Sync) and not BifrostEvent.IsSyncAllowed(Line.Code) then
            Error(NoSyncErr, Line.Code);
        Setup := Line."Event Type";
        if Setup is "Playbook Event Settings ori" then
            (Setup as "Playbook Event Settings ori").CheckSettings(Line);
        if Line."Run Mode" = Line."Run Mode"::Sync then
            CheckRunsAtOnce(Line);
        NormalizeView(Line, Line."Table View");
        Param.SetRange("Event Code", Line.Code);
        if Line."Send Parameters Only" and Param.IsEmpty() then
            Error(NoParamErr, Line.Code);
        if Param.FindSet() then
            repeat
                CheckParameters(Line, Param);
            until Param.Next() = 0;
    end;

    /// <summary>Errors when the playbook could never answer a user who waits: no active step, or a step that tries again later.</summary>
    local procedure CheckRunsAtOnce(Line: Record "Playbook Event ori")
    var
        Check: Codeunit "Playbook Event Check ori";
        WaitMgt: Codeunit "Playbook Wait Mgt ori";
        ReadCheck: Codeunit "Playbook Read Check ori";
        RefusalText: Text;
        NextStepText: Text;
    begin
        if not Check.HasActiveStep(Line."Playbook Code") then
            Error(NoActiveStepErr, Line."Playbook Code", Line.Code);
        RefusalText := WaitMgt.GetStartRefusal(Line."Playbook Code", false, true, NextStepText);
        if RefusalText <> '' then
            Error('%1 %2', RefusalText, NextStepText);
        if IsDocumentCheck(Line."Event Type") then begin
            RefusalText := ReadCheck.GetRefusal(Line."Playbook Code");
            if RefusalText <> '' then
                Error(RefusalText);
        end;
    end;

    /// <summary>Returns the filter in a form that does not depend on the language. Errors on an invalid filter.</summary>
    procedure NormalizeView(Line: Record "Playbook Event ori"; View: Text): Text
    var
        TempArgument: Record "Message Argument ori" temporary;
        RecordEvents: Codeunit "Record Events ori";
        RecRef: RecordRef;
        FldRef: FieldRef;
        BifrostEvent: Interface "Bifrost Event ori";
        TableNo: Integer;
        Index: Integer;
        Request: JsonObject;
    begin
        if View = '' then
            exit('');
        if not IsEventAvailable(Line."Event Type") then
            Error(NoEventErr, Line.Code);
        BifrostEvent := Line."Event Type";
        TableNo := BifrostEvent.GetMainTableId(Line.Code);
        if TableNo = 0 then begin
            if RecordEvents.IsRecordEvent(Line."Event Type") then
                Error(SelectTableErr, Line.Code);
            Error(NoTableErr, Line.Code);
        end;
        RecRef.Open(TableNo, true);
        // An unknown field fails closed (#139). A stored view names fields by number, so it must come back unchanged.
        if View.StartsWith('VERSION(') then begin
            // tableView validated by the caller
            RecRef.SetView(View);
            if RecRef.GetView(false) <> View then
                Error(InvalidViewErr, View);
        end else begin
            Request.Add('tableView', View);
            if not TempArgument.ApplyTableView(Request, RecRef) then
                Error(InvalidViewErr, View);
        end;
        for Index := 1 to RecRef.FieldCount() do begin
            FldRef := RecRef.FieldIndex(Index);
            if (FldRef.Class() <> FieldClass::Normal) and (FldRef.GetFilter() <> '') then
                Error(FlowFieldErr, FldRef.Caption());
            if RecordEvents.IsRecordEvent(Line."Event Type") and (FldRef.GetFilter() <> '') then
                RecordEvents.CheckNotRestricted(TableNo, FldRef);
        end;
        exit(RecRef.GetView(false));
    end;

    /// <summary>Checks the whole parameter list of the line, with Changed replacing the stored row.</summary>
    procedure CheckParameters(Line: Record "Playbook Event ori"; Changed: Record "Playbook Event Param ori")
    var
        Param: Record "Playbook Event Param ori";
        OtherName: Text;
        ChangedName: Text;
    begin
        CheckParameter(Line, Changed);
        ChangedName := LowerCase(Changed.Name);
        Param.SetRange("Event Code", Changed."Event Code");
        Param.SetFilter("Line No.", '<>%1', Changed."Line No.");
        if Param.FindSet() then
            repeat
                OtherName := LowerCase(Param.Name);
                if OtherName = ChangedName then
                    Error(TwiceErr, Changed.Name);
                if OtherName.StartsWith(ChangedName + '.') or ChangedName.StartsWith(OtherName + '.') then
                    Error(NestErr, Changed.Name, Param.Name);
            until Param.Next() = 0;
    end;

    local procedure CheckParameter(Line: Record "Playbook Event ori"; Param: Record "Playbook Event Param ori")
    var
        Number: Decimal;
        Part: Text;
    begin
        foreach Part in Param.Name.Split('.') do
            if Part.Trim() = '' then
                Error(BadNameErr, Param.Name);
        case Param."Value Type" of
            Param."Value Type"::Number:
                if not Evaluate(Number, Param."Value", 9) then
                    Error(BadNumberErr, Param.Name);
            Param."Value Type"::Boolean:
                if not (LowerCase(Param."Value") in ['true', 'false']) then
                    Error(BadBooleanErr, Param.Name);
            Param."Value Type"::FromEvent:
                if not IsKnownReference(Line, Param."Value") then
                    Error(BadReferenceErr, Param."Value");
        end;
    end;

    local procedure IsKnownReference(Line: Record "Playbook Event ori"; Reference: Text): Boolean
    var
        BifrostEvent: Interface "Bifrost Event ori";
        Definitions: JsonArray;
        Definition: JsonToken;
        NameToken: JsonToken;
        First: Text;
    begin
        if not Reference.StartsWith(ReferenceTok) or (StrLen(Reference) = StrLen(ReferenceTok)) or not IsEventAvailable(Line."Event Type") then
            exit(false);
        First := CopyStr(Reference, StrLen(ReferenceTok) + 1).Split('.').Get(1);
        if First in ['tableName', 'systemId', 'primaryKey'] then
            exit(true);
        BifrostEvent := Line."Event Type";
        BifrostEvent.GetValueDefinitions(Line.Code, Definitions);
        foreach Definition in Definitions do
            if Definition.AsObject().Get('name', NameToken) then
                if NameToken.AsValue().AsText() = First then
                    exit(true);
        exit(false);
    end;

    /// <summary>Whether the values passed with the event match the filter of the line. Works for deleted records.</summary>
    internal procedure MatchesView(View: Text; MainRecord: RecordRef): Boolean
    var
        EventView: Codeunit "Playbook Event View ori";
    begin
        if View = '' then
            exit(true);
        if MainRecord.Number() = 0 then
            exit(false);
        exit(EventView.Matches(View, MainRecord));
    end;

    /// <summary>The request the line sends for this event. Reads only.</summary>
    internal procedure BuildRequest(Line: Record "Playbook Event ori"; MainRecord: RecordRef; Values: JsonObject): Text
    begin
        exit(RequestFromEnvelope(Line, BuildEnvelope(Line, MainRecord, Values)));
    end;

    /// <summary>A translated text about the sample of a preview. Empty when the request says it all.</summary>
    internal procedure SampleNote(Line: Record "Playbook Event ori"; MainRecord: RecordRef): Text
    var
        DocSent: Codeunit "Playbook Doc Sent ori";
    begin
        if Line."Event Type" <> Line."Event Type"::"Document Sent ori" then
            exit('');
        exit(DocSent.SampleNote(MainRecord));
    end;

    /// <summary>The complete request, also for a line that sends only its parameters.</summary>
    internal procedure BuildEnvelope(Line: Record "Playbook Event ori"; MainRecord: RecordRef; Values: JsonObject) Request: JsonObject
    var
        BifrostEvent: Interface "Bifrost Event ori";
        Data: JsonObject;
    begin
        BifrostEvent := Line."Event Type";
        if MainRecord.Number() <> 0 then
            AddRecord(Data, MainRecord);
        BifrostEvent.BuildRequest(Line.Code, MainRecord, Values, Data);
        Request.Add('event', EventName(Line."Event Type"));
        Request.Add('eventId', Format(CreateGuid(), 0, 4));
        Request.Add('setupCode', Line.Code);
        Request.Add('occurredAt', CurrentDateTime());
        Request.Add('user', UserId());
        Request.Add('data', Data);
        Request.Add('parameters', BuildParameters(Line.Code, Data));
    end;

    /// <summary>The text the playbook gets: everything, or the parameters alone.</summary>
    internal procedure RequestFromEnvelope(Line: Record "Playbook Event ori"; Envelope: JsonObject) Result: Text
    var
        Parameters: JsonToken;
    begin
        if Line."Send Parameters Only" then begin
            Envelope.Get('parameters', Parameters);
            Parameters.WriteTo(Result);
        end else
            Envelope.WriteTo(Result);
    end;

    /// <summary>The published name of an event has no affix.</summary>
    internal procedure EventName(EventType: Enum "Bifrost Event Type ori") Name: Text
    begin
        Name := EventType.Names().Get(EventType.Ordinals().IndexOf(EventType.AsInteger()));
        if Name.EndsWith(AffixTok) then
            Name := Name.Substring(1, StrLen(Name) - StrLen(AffixTok));
    end;

    local procedure AddRecord(var Data: JsonObject; MainRecord: RecordRef)
    begin
        Data.Add('tableName', MainRecord.Name());
        Data.Add('systemId', Format(MainRecord.Field(MainRecord.SystemIdNo()).Value(), 0, 4).ToLower());
        Data.Add('primaryKey', PrimaryKeyOf(MainRecord));
    end;

    /// <summary>The primary key fields with their values.</summary>
    internal procedure PrimaryKeyOf(MainRecord: RecordRef) PrimaryKey: JsonObject
    var
        KeyRef: KeyRef;
        Index: Integer;
    begin
        KeyRef := MainRecord.KeyIndex(1);
        for Index := 1 to KeyRef.FieldCount() do
            AddFieldValue(PrimaryKey, KeyRef.FieldIndex(Index));
    end;

    /// <summary>The name of a field in a request.</summary>
    internal procedure JsonName(FldRef: FieldRef): Text
    begin
        exit(ConvertStr(FldRef.Name(), ' .-/()', '______'));
    end;

    /// <summary>Adds one field. Numbers and true/false keep their type, and an option is its number.</summary>
    internal procedure AddFieldValue(var Target: JsonObject; FldRef: FieldRef)
    var
        IntegerValue: BigInteger;
        OptionValue: Integer;
        DecimalValue: Decimal;
        BooleanValue: Boolean;
    begin
        case FldRef.Type() of
            FieldType::Integer, FieldType::BigInteger:
                begin
                    IntegerValue := FldRef.Value();
                    Target.Add(JsonName(FldRef), IntegerValue);
                end;
            FieldType::Decimal:
                begin
                    DecimalValue := FldRef.Value();
                    Target.Add(JsonName(FldRef), DecimalValue);
                end;
            FieldType::Boolean:
                begin
                    BooleanValue := FldRef.Value();
                    Target.Add(JsonName(FldRef), BooleanValue);
                end;
            FieldType::Option:
                begin
                    OptionValue := FldRef.Value();
                    Target.Add(JsonName(FldRef), OptionValue);
                end;
            else
                Target.Add(JsonName(FldRef), Format(FldRef.Value(), 0, 9));
        end;
    end;

    internal procedure BuildParameters(EventCode: Code[20]; Data: JsonObject) Parameters: JsonObject
    var
        Param: Record "Playbook Event Param ori";
        Parent: JsonObject;
        Child: JsonToken;
        Value: JsonToken;
        NewObject: JsonObject;
        Parts: List of [Text];
        Index: Integer;
        Number: Decimal;
        WholeNumber: BigInteger;
    begin
        Param.SetRange("Event Code", EventCode);
        if not Param.FindSet() then
            exit;
        repeat
            Parts := Param.Name.Split('.');
            Parent := Parameters;
            for Index := 1 to Parts.Count() - 1 do begin
                if not Parent.Get(Parts.Get(Index), Child) then begin
                    Clear(NewObject);
                    Parent.Add(Parts.Get(Index), NewObject);
                    Parent.Get(Parts.Get(Index), Child);
                end;
                Parent := Child.AsObject();
            end;
            case Param."Value Type" of
                Param."Value Type"::Number:
                    begin
                        Evaluate(Number, Param."Value", 9);
                        // A whole number stays a whole number in the request.
                        if (Number = Round(Number, 1)) and (Abs(Number) < 999999999999999.0) then begin
                            WholeNumber := Number;
                            Parent.Add(Parts.Get(Parts.Count()), WholeNumber);
                        end else
                            Parent.Add(Parts.Get(Parts.Count()), Number);
                    end;
                Param."Value Type"::Boolean:
                    Parent.Add(Parts.Get(Parts.Count()), LowerCase(Param."Value") = 'true');
                Param."Value Type"::FromEvent:
                    begin
                        if not Data.SelectToken(CopyStr(Param."Value", StrLen(ReferenceTok) + 1), Value) then
                            Value := NullToken();
                        Parent.Add(Parts.Get(Parts.Count()), Value.Clone());
                    end;
                else
                    Parent.Add(Parts.Get(Parts.Count()), Param."Value");
            end;
        until Param.Next() = 0;
    end;

    local procedure NullToken(): JsonToken
    var
        Value: JsonValue;
    begin
        Value.SetValueToNull();
        exit(Value.AsToken());
    end;
}
