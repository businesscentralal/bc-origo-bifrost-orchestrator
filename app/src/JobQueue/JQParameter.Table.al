namespace Origo.Bifrost.Orchestrator;

table 10035544 "JQ Parameter ori"
{
    Extensible = false;
    Caption = 'Bifrost JQ Parameter', Comment = 'is-IS=Færibreyta vinnsluraðar Bifrastar';
    DataClassification = SystemMetadata;
    InherentPermissions = X;
    InherentEntitlements = X;

    fields
    {
        field(1; ID; Guid)
        {
            Caption = 'ID', Comment = 'is-IS=Auðkenni';
        }
        field(20; "Language ID"; Integer)
        {
            Caption = 'Language ID', Comment = 'is-IS=Tungumálsauðkenni';
            AllowInCustomizations = Never;
            ToolTip = 'Specifies the caller language for the queued playbook. Zero uses the Job Queue session language.', Comment = 'is-IS=Tilgreinir tungumál þess sem setti keðjuna í biðröð. Núll notar tungumál vinnsluraðarlotunnar.';
        }
        field(30; "Event Chain"; Text[250])
        {
            Caption = 'Event Chain', Comment = 'is-IS=Atburðakeðja';
            AllowInCustomizations = Never;
        }
        field(31; "Event Company"; Text[30])
        {
            Caption = 'Event Company', Comment = 'is-IS=Fyrirtæki atburðar';
            AllowInCustomizations = Never;
        }
        field(32; "Event Environment"; Text[250])
        {
            Caption = 'Event Environment', Comment = 'is-IS=Umhverfi atburðar';
            AllowInCustomizations = Never;
        }
        field(33; "Event Group"; Text[64])
        {
            Caption = 'Event Group', Comment = 'is-IS=Atburðahópur';
            AllowInCustomizations = Never;
        }
        field(34; "Event Task ID"; Guid)
        {
            Caption = 'Event Task ID', Comment = 'is-IS=Auðkenni atburðarverks';
            AllowInCustomizations = Never;
        }
        field(35; "Event Data"; Blob)
        {
            AllowInCustomizations = Never;
            Caption = 'Event Data', Comment = 'is-IS=Atburðargögn';
            // The complete request of a waiting run that sends only its parameters, so that a later change can be merged.
            DataClassification = CustomerContent;
        }
        field(36; "Request Filled In"; Boolean)
        {
            AllowInCustomizations = Never;
            Caption = 'Request Filled In', Comment = 'is-IS=Beiðni útfyllt';
        }
        field(10; "Request Data"; Blob)
        {
            Caption = 'Request Data', Comment = 'is-IS=Beiðnigögn';
            // Holds the queued playbook's request payload, which routinely carries customer data.
            DataClassification = CustomerContent;
        }
    }

    keys
    {
        key(PK; ID)
        {
            Clustered = true;
        }
        key(EventGroup; "Event Group") { }
    }

    /// <summary>
    /// Reads the Request Data blob as text. This is the initial request JSON that
    /// <c>Playbook ori.EnqueuePlaybook</c> parked here under the Job Queue Entry id, and that
    /// <c>Playbook JQ Dispatcher ori</c> picks up when the queued job fires.
    /// </summary>
    /// <returns>Text. The stored request, or empty when nothing was stored.</returns>
    procedure GetRequestData(): Text
    var
        InStr: InStream;
        Result: Text;
    begin
        CalcFields("Request Data");
        if not "Request Data".HasValue() then
            exit('');
        "Request Data".CreateInStream(InStr, TextEncoding::UTF8);
        InStr.Read(Result);
        exit(Result);
    end;

    /// <summary>
    /// Writes the Request Data blob from text. Only fills the stream; the caller still has to
    /// <c>Insert</c> or <c>Modify</c> the record.
    /// </summary>
    /// <param name="RequestText">The initial request JSON to hand to the queued playbook run.</param>
    procedure SetRequestData(RequestText: Text)
    var
        OutStr: OutStream;
    begin
        "Request Data".CreateOutStream(OutStr, TextEncoding::UTF8);
        OutStr.Write(RequestText);
    end;

    /// <summary>Reads the complete request of a waiting run that sends only its parameters.</summary>
    /// <returns>Text. Empty when Request Data already is the complete request.</returns>
    internal procedure GetEventData() Result: Text
    var
        InStr: InStream;
    begin
        CalcFields("Event Data");
        if not "Event Data".HasValue() then
            exit('');
        "Event Data".CreateInStream(InStr, TextEncoding::UTF8);
        InStr.Read(Result);
    end;

    /// <summary>Fills the Event Data stream; the caller still has to insert or modify the record.</summary>
    /// <param name="EventText">The complete request.</param>
    internal procedure SetEventData(EventText: Text)
    var
        OutStr: OutStream;
    begin
        "Event Data".CreateOutStream(OutStr, TextEncoding::UTF8);
        OutStr.Write(EventText);
    end;
}
