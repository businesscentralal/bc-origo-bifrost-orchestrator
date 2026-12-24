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
}
