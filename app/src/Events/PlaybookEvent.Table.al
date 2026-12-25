namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

/// <summary>One setup line: which playbook an event starts, and when.</summary>
table 10035499 "Playbook Event ori"
{
    Extensible = false;
    Caption = 'Bifrost Playbook Event', Comment = 'is-IS=Keðjuatburður Bifrastar';
    DataClassification = SystemMetadata;
    AllowInCustomizations = AsReadOnly;
    // Every user who causes an event must be able to read the lines. Writing needs "BIFROST EventAdm ori".
    InherentPermissions = R;
    InherentEntitlements = R;
    LookupPageId = "Playbook Events ori";
    DrillDownPageId = "Playbook Events ori";

    fields
    {
        field(1; "Code"; Code[20])
        {
            Caption = 'Code', Comment = 'is-IS=Kóði';
            ToolTip = 'Specifies the code of the line.', Comment = 'is-IS=Tilgreinir kóða línunnar.';
            NotBlank = true;
        }
        field(2; Description; Text[100])
        {
            Caption = 'Description', Comment = 'is-IS=Lýsing';
            ToolTip = 'Specifies what the line is for.', Comment = 'is-IS=Tilgreinir til hvers línan er.';
        }
        field(3; Enabled; Boolean)
        {
            Caption = 'Enabled', Comment = 'is-IS=Virk';
            ToolTip = 'Specifies whether the event starts the playbook. The line is checked when it is turned on, and turned off when it is changed.', Comment = 'is-IS=Tilgreinir hvort atburðurinn ræsir keðjuna. Línan er prófuð þegar kveikt er á henni og slökkt er á henni þegar henni er breytt.';

            trigger OnValidate()
            var
                EventMgt: Codeunit "Playbook Event Mgt ori";
            begin
                if Enabled then begin
                    EventMgt.CheckLine(Rec);
                    "Enabled Company" := CopyStr(CompanyName(), 1, MaxStrLen("Enabled Company"));
                    "Enabled Environment" := CopyStr(EventMgt.EnvironmentKey(), 1, MaxStrLen("Enabled Environment"));
                end;
            end;
        }
        field(4; "Event Type"; Enum "Bifrost Event Type ori")
        {
            Caption = 'Event', Comment = 'is-IS=Atburður';
            ToolTip = 'Specifies the event that starts the playbook. The Before Release events do not run when an approval workflow releases the document, or for the document that Business Central makes to cancel or correct a posted invoice or credit memo. The Before Posting events do not run for that document either.', Comment = 'is-IS=Tilgreinir atburðinn sem ræsir keðjuna. Atburðirnir fyrir útgáfu keyra ekki þegar samþykktarverkflæði gefur skjalið út og ekki fyrir skjalið sem Business Central býr til þegar bókaður reikningur eða kreditreikningur er afturkallaður eða leiðréttur. Atburðirnir fyrir bókun keyra heldur ekki fyrir það skjal.';

            trigger OnValidate()
            var
                EventMgt: Codeunit "Playbook Event Mgt ori";
                RecordEvents: Codeunit "Record Events ori";
            begin
                if "Event Type" <> xRec."Event Type" then begin
                    "Table View" := '';
                    "Run Mode" := "Run Mode"::Async;
                    if EventMgt.IsDocumentCheck("Event Type") then
                        "Run Mode" := "Run Mode"::Sync;
                    "Delay Seconds" := RecordEvents.DefaultDelay("Event Type");
                    "If Check Cannot Run" := "If Check Cannot Run"::Stop;
                end;
            end;
        }
        field(5; "Playbook Code"; Code[20])
        {
            Caption = 'Playbook', Comment = 'is-IS=Keðja';
            ToolTip = 'Specifies the playbook that the event starts.', Comment = 'is-IS=Tilgreinir keðjuna sem atburðurinn ræsir.';
            TableRelation = "Playbook ori".Code;
        }
        field(6; "Run Mode"; Enum "Playbook Event Run ori")
        {
            Caption = 'Run', Comment = 'is-IS=Keyrsla';
            ToolTip = 'Specifies whether the playbook runs in the background or at once. At once is only possible for events that allow it, and the playbook can then stop what the user is doing with an error. When the user has a change that is not saved yet, the playbook runs in the background only if the line continues when the check cannot run; otherwise the user is stopped. The events Before Release and Before Posting always run at once and never in the background.', Comment = 'is-IS=Tilgreinir hvort keðjan keyrir í bakgrunni eða strax. Strax er aðeins hægt fyrir atburði sem leyfa það og þá getur keðjan stöðvað aðgerð notandans með villu. Ef notandinn á óvistaða breytingu keyrir keðjan í bakgrunni aðeins ef línan heldur áfram þegar athugun er ekki möguleg; annars er notandinn stöðvaður. Atburðirnir fyrir útgáfu og fyrir bókun keyra alltaf strax og aldrei í bakgrunni.';

            trigger OnValidate()
            begin
                if "Run Mode" <> xRec."Run Mode" then
                    "If Check Cannot Run" := "If Check Cannot Run"::Stop;
            end;
        }
        field(7; "Table View"; Text[2048])
        {
            Caption = 'Table Filter', Comment = 'is-IS=Töflusía';
            ToolTip = 'Specifies which records start the playbook. The filter is checked with the values at the moment of the event.', Comment = 'is-IS=Tilgreinir hvaða færslur ræsa keðjuna. Sían er prófuð með gildunum eins og þau eru þegar atburðurinn verður.';

            trigger OnValidate()
            var
                EventMgt: Codeunit "Playbook Event Mgt ori";
            begin
                "Table View" := CopyStr(EventMgt.NormalizeView(Rec, "Table View"), 1, MaxStrLen("Table View"));
            end;
        }
        field(8; "Send Parameters Only"; Boolean)
        {
            Caption = 'Send Only the Parameters', Comment = 'is-IS=Senda aðeins færibreyturnar';
            ToolTip = 'Specifies that the request is the parameters alone, for a playbook with its own request format.', Comment = 'is-IS=Tilgreinir að beiðnin sé eingöngu færibreyturnar, fyrir keðju með eigið snið beiðni.';
        }
        field(9; "Delay Seconds"; Integer)
        {
            Caption = 'Delay in Seconds', Comment = 'is-IS=Seinkun í sekúndum';
            ToolTip = 'Specifies how long a background run waits before it starts. Changes that one user makes to the same record while the run waits give one run.', Comment = 'is-IS=Tilgreinir hve lengi bakgrunnskeyrsla bíður áður en hún hefst. Breytingar sem einn notandi gerir á sömu færslu á meðan keyrslan bíður gefa eina keyrslu.';
            MinValue = 0;
            MaxValue = 86400;
        }
        field(10; "Enabled Company"; Text[30])
        {
            Caption = 'Enabled in Company', Comment = 'is-IS=Virkjuð í fyrirtæki';
            ToolTip = 'Specifies the company where the line was turned on. A copy does not run.', Comment = 'is-IS=Tilgreinir fyrirtækið þar sem kveikt var á línunni. Afrit keyrir ekki.';
            Editable = false;
        }
        field(11; "Enabled Environment"; Text[250])
        {
            Caption = 'Enabled in Environment', Comment = 'is-IS=Virkjuð í umhverfi';
            ToolTip = 'Specifies the environment where the line was turned on. A copy does not run.', Comment = 'is-IS=Tilgreinir umhverfið þar sem kveikt var á línunni. Afrit keyrir ekki.';
            Editable = false;
        }
        field(12; "If Check Cannot Run"; Enum "Playbook Event No Answer ori")
        {
            Caption = 'If the Check Cannot Run', Comment = 'is-IS=Ef athugun er ekki möguleg';
            ToolTip = 'Specifies what happens when the playbook runs at once and cannot give an answer, for example because a step fails, a permission is missing or the playbook has no active step. Stop shows the user an error with the reason. Continue shows a notification and lets the user go on. A Stop with error step always stops the user.', Comment = 'is-IS=Tilgreinir hvað gerist þegar keðjan keyrir strax og getur ekki gefið svar, til dæmis af því að skref mistekst, heimild vantar eða keðjan er ekki með neitt virkt skref. Stöðva sýnir notandanum villu með ástæðunni. Halda áfram sýnir tilkynningu og notandinn heldur áfram. Skrefið Stöðva með villu stöðvar notandann alltaf.';
        }
    }

    keys
    {
        key(PK; "Code")
        {
            Clustered = true;
        }
        key(EventType; "Event Type", Enabled) { }
        key(Playbook; "Playbook Code") { }
    }

    trigger OnModify()
    var
        Stored: Record "Playbook Event ori";
    begin
        // A changed line is turned off until it is checked and turned on again.
        if not Stored.Get(Code) then
            exit;
        if Stored.Enabled and Enabled then
            if (Stored."Event Type" <> "Event Type") or (Stored."Playbook Code" <> "Playbook Code") or (Stored."Run Mode" <> "Run Mode") or
               (Stored."Table View" <> "Table View") or (Stored."Send Parameters Only" <> "Send Parameters Only") or
               (Stored."Delay Seconds" <> "Delay Seconds") or (Stored.Description <> Description) or
               (Stored."If Check Cannot Run" <> "If Check Cannot Run")
            then
                Enabled := false;
        if Stored."Event Type" <> "Event Type" then begin
            // The settings belong to the old event, and without them the line cannot be on. Deleted when the line is saved, so that an abandoned edit loses nothing.
            Enabled := false;
            DeleteEventSettings(Stored."Event Type");
        end;
    end;

    trigger OnDelete()
    var
        Param: Record "Playbook Event Param ori";
    begin
        Param.SetRange("Event Code", Code);
        Param.DeleteAll(false);
        DeleteEventSettings("Event Type");
    end;

    local procedure DeleteEventSettings(EventType: Enum "Bifrost Event Type ori")
    var
        EventMgt: Codeunit "Playbook Event Mgt ori";
        Setup: Interface "Bifrost Event Setup ori";
    begin
        if not EventMgt.IsEventAvailable(EventType) then
            exit;
        Setup := EventType;
        if Setup.HasSetupPage(Code) then
            Setup.DeleteSettings(Code);
    end;
}
