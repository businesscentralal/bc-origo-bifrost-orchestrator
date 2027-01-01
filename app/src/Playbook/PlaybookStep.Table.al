/// <summary>
/// A single step within a playbook. Each step calls one Bifrost message type
/// and can optionally iterate over an array from a prior step's response.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

table 10035540 "Playbook Step ori"
{
    Extensible = false;
    Caption = 'Bifrost Playbook Step', Comment = 'is-IS=Skref Bifröst keðju';
    DataClassification = SystemMetadata;

    fields
    {
        field(1; "Playbook Code"; Code[20])
        {
            Caption = 'Playbook Code', Comment = 'is-IS=Kóði keðju';
            TableRelation = "Playbook ori".Code;
        }
        field(2; "Step No."; Integer)
        {
            Caption = 'Step No.', Comment = 'is-IS=Skrefnúmer';
        }
        field(10; Description; Text[250])
        {
            Caption = 'Description', Comment = 'is-IS=Lýsing';
        }
        field(15; "Step Type"; Enum "Playbook Step Type ori")
        {
            Caption = 'Step Type', Comment = 'is-IS=Tegund skrefs';
        }
        field(20; "Message Type"; Enum "Message Type ori")
        {
            Caption = 'Message Type', Comment = 'is-IS=Skilaboðagerð';

            trigger OnValidate()
            begin
                CheckStopSetting("Message Type".AsInteger() <> 0, FieldCaption("Message Type"));
            end;
        }
        field(30; "Request Template"; Blob)
        {
            Caption = 'Request Template', Comment = 'is-IS=Sniðmát beiðni';
        }
        field(40; "Iterate Array Path"; Text[250])
        {
            Caption = 'Iterate Array Path', Comment = 'is-IS=Slóð fylkis til ítrunar';

            trigger OnValidate()
            begin
                CheckStopSetting("Iterate Array Path" <> '', FieldCaption("Iterate Array Path"));
            end;
        }
        field(41; "Iterate Source Step No."; Integer)
        {
            Caption = 'Iterate Source Step No.', Comment = 'is-IS=Upprunaskref ítrunar';
            BlankZero = true;

            trigger OnValidate()
            begin
                CheckStopSetting("Iterate Source Step No." <> 0, FieldCaption("Iterate Source Step No."));
            end;
        }
        field(60; "Next Step No. (Success)"; Integer)
        {
            Caption = 'Next Step No. (Success)', Comment = 'is-IS=Næsta skref (árangur)';
        }
        field(61; "Next Step No. (Failure)"; Integer)
        {
            Caption = 'Next Step No. (Failure)', Comment = 'is-IS=Næsta skref (misbrestur)';

            trigger OnValidate()
            begin
                CheckStopSetting("Next Step No. (Failure)" <> 0, FieldCaption("Next Step No. (Failure)"));
            end;
        }
        field(70; "Stop On Item Error"; Boolean)
        {
            Caption = 'Stop On Item Error', Comment = 'is-IS=Stöðva við villu hlutar';

            trigger OnValidate()
            begin
                CheckStopSetting("Stop On Item Error", FieldCaption("Stop On Item Error"));
            end;
        }
        field(71; "Stop At First Success"; Boolean)
        {
            Caption = 'Stop At First Success', Comment = 'is-IS=Hætta við fyrsta árangur';
            AllowInCustomizations = AsReadWrite;
            ToolTip = 'Specifies whether a repeating Check step ends at the first item that succeeds. An answer of RecordNotFound or a Success condition that is not met tries the next item; any other error fails the step. Only a Check step that sends a message and has Iterate Array Path can use it.', Comment = 'is-IS=Tilgreinir hvort endurtekið athugunarskref lýkur við fyrsta hlutinn sem tekst. Svarið RecordNotFound eða skilyrði um árangur sem er ekki uppfyllt reynir næsta hlut; öll önnur villa lætur skrefið mistakast. Aðeins athugunarskref sem sendir skilaboð og hefur Ítrunarslóð fylkis getur notað þetta.';

            trigger OnValidate()
            begin
                CheckStopSetting("Stop At First Success", FieldCaption("Stop At First Success"));
            end;
        }
        field(80; "Skip If Step Failed"; Integer)
        {
            Caption = 'Skip If Step Failed', Comment = 'is-IS=Sleppa ef skref mistókst';

            trigger OnValidate()
            begin
                CheckStopSetting("Skip If Step Failed" <> 0, FieldCaption("Skip If Step Failed"));
            end;
        }
        field(90; "Result Log Paths"; Text[2048])
        {
            Caption = 'Result Log Paths', Comment = 'is-IS=Niðurstöðuskráningarslóðir';
        }
        field(91; "Summary Paths"; Text[2048])
        {
            Caption = 'Summary Paths', Comment = 'is-IS=Slóðir samantektar';
        }
        field(100; Paged; Boolean)
        {
            Caption = 'Paged', Comment = 'is-IS=Síðuð';

            trigger OnValidate()
            begin
                CheckStopSetting(Paged, FieldCaption(Paged));
            end;
        }
        field(101; "Page Size"; Integer)
        {
            Caption = 'Page Size', Comment = 'is-IS=Síðustærð';
            InitValue = 500;
            MinValue = 1;
        }
        field(102; "Page Through Step No."; Integer)
        {
            Caption = 'Page Through Step No.', Comment = 'is-IS=Síða í gegnum skrefnúmer';

            trigger OnValidate()
            begin
                CheckStopSetting("Page Through Step No." <> 0, FieldCaption("Page Through Step No."));
            end;
        }
        field(110; Disabled; Boolean)
        {
            Caption = 'Disabled', Comment = 'is-IS=Óvirkt';
        }
        field(111; "Exclude From Run Status"; Boolean)
        {
            Caption = 'Exclude From Run Status', Comment = 'is-IS=Undanskilja frá stöðu keyrslu';

            trigger OnValidate()
            begin
                CheckStopSetting("Exclude From Run Status", FieldCaption("Exclude From Run Status"));
            end;
        }
        field(130; "Max Count"; Integer)
        {
            Caption = 'Max Count', Comment = 'is-IS=Hámarksfjöldi';
            AllowInCustomizations = AsReadWrite;
            BlankZero = true;
            MinValue = 0;
            ToolTip = 'Specifies the most the step may confirm on its own. Required when the request sends "expectedCount": "@preview": the runner previews the call, confirms with the previewed count if it is at most Max Count, and otherwise stops with ConfirmationRequired. Leave blank when the step does not use @preview.', Comment = 'is-IS=Tilgreinir mest það sem skrefið má staðfesta sjálft. Krafist þegar beiðnin sendir "expectedCount": "@preview": keyrsluvélin forskoðar kallið, staðfestir með forskoðaða fjöldanum ef hann er ekki hærri en hámarksfjöldinn, og stöðvar annars með ConfirmationRequired. Skildu autt ef skrefið notar ekki @preview.';
        }
        field(140; "Commit After Step"; Boolean)
        {
            Caption = 'Commit After Step', Comment = 'is-IS=Bóka eftir skref';
            InitValue = true;
            AllowInCustomizations = AsReadWrite;
            ToolTip = 'Specifies whether the writes of this step are committed right after the step (the default). Turn it off to commit them together with the next enabled step, once per item: if any step of the group fails for an item, that item is rolled back as a whole. Only Message steps can be turned off, and never a step whose message type has an irreversible effect or commits when it runs. The next steps are taken by step number, so leave Next Step No. (Success) and (Failure) at 0 on a step that is turned off.', Comment = 'is-IS=Tilgreinir hvort breytingar þessa skrefs eru bókaðar strax eftir skrefið (sjálfgefið). Slökktu á því til að bóka þær með næsta virka skrefi, einu sinni fyrir hvern hlut: ef eitthvert skref hópsins mistekst fyrir hlut er öllum breytingum hlutarins bakkað. Aðeins er hægt að slökkva á skilaboðaskrefum, og aldrei á skrefi þar sem skilaboðategundin hefur óafturkræf áhrif eða bókar þegar hún keyrir. Næstu skref eru tekin eftir skrefnúmeri, svo hafðu Næsta skref (árangur) og (mistök) 0 í skrefi þar sem slökkt er á þessu.';

            trigger OnValidate()
            var
                CommitGroup: Codeunit "Playbook Effect Guard ori";
            begin
                if not "Commit After Step" then
                    CommitGroup.CheckFlagAllowed(Rec);
            end;
        }
        field(150; "Retry Until Done"; Boolean)
        {
            Caption = 'Retry Until Done', Comment = 'is-IS=Reyna þar til lokið';
            AllowInCustomizations = AsReadWrite;
            ToolTip = 'Specifies whether the step is tried again until its Done conditions are true. The run is saved between attempts and continued by the job queue. Only a single Message step that is safe to repeat can try again. An error answer is never tried again.', Comment = 'is-IS=Tilgreinir hvort skrefið er reynt aftur þar til skilyrði þess af gerðinni Lokið eru sönn. Keyrslan er vistuð milli tilrauna og verkröðin heldur henni áfram. Aðeins stakt skilaboðaskref sem öruggt er að endurtaka getur reynt aftur. Villusvar er aldrei reynt aftur.';
        }
        field(151; "Retry Every (Minutes)"; Integer)
        {
            Caption = 'Retry Every (Minutes)', Comment = 'is-IS=Reyna á (mínútna) fresti';
            AllowInCustomizations = AsReadWrite;
            BlankZero = true;
            MinValue = 0;
            MaxValue = 1440;
            ToolTip = 'Specifies the minutes between two attempts, from 1 to 1,440.', Comment = 'is-IS=Tilgreinir mínútur milli tveggja tilrauna, frá 1 til 1.440.';
        }
        field(152; "Max Attempts"; Integer)
        {
            Caption = 'Max Attempts', Comment = 'is-IS=Hámarksfjöldi tilrauna';
            AllowInCustomizations = AsReadWrite;
            BlankZero = true;
            MinValue = 0;
            MaxValue = 1000;
            ToolTip = 'Specifies the largest number of attempts, from 2 to 1,000. The first run is attempt 1. All attempts must fit within 7 days. When they are used up, the step fails and takes its failure path.', Comment = 'is-IS=Tilgreinir hámarksfjölda tilrauna, frá 2 til 1.000. Fyrsta keyrsla er tilraun 1. Allar tilraunir verða að rúmast innan 7 daga. Þegar þær eru uppurnar mistekst skrefið og fer mistakaleiðina.';
        }
        field(120; "Step Kind"; Enum "Playbook Step Kind ori")
        {
            Caption = 'Step Kind', Comment = 'is-IS=Gerð skrefs';
            AllowInCustomizations = Never;
            ToolTip = 'Specifies whether the step sends a message, transforms JSON locally or stops the run with your error text. A Transform with an iterate path builds a list without a message call. Choosing Transform or Stop with error clears the Message Type.', Comment = 'is-IS=Tilgreinir hvort skrefið sendir skilaboð, umbreytir JSON á staðnum eða stöðvar keyrsluna með þínum villutexta. Umbreyting með ítrunarslóð býr til lista án þess að senda skilaboð. Val á umbreytingu eða Stöðva með villu hreinsar skilaboðagerðina.';

            trigger OnValidate()
            begin
                // A Transform step has no message type and the enum offers no blank choice, so validating
                // the kind (also when it is already Transform) clears a stale message type.
                if "Step Kind" in ["Step Kind"::Transform, "Step Kind"::StopWithError, "Step Kind"::WaitForConfirmation] then
                    "Message Type" := Enum::"Message Type ori".FromInteger(0);
                // A setting that does not apply to a stop step and can hide it from the run is refused here;
                // the others are refused when they are set and reported by Verify.
                CheckStopSetting("Exclude From Run Status", FieldCaption("Exclude From Run Status"));
            end;
        }
        field(160; "Error Text"; Text[2048])
        {
            Caption = 'Error Text', Comment = 'is-IS=Villutexti';
            AllowInCustomizations = AsReadWrite;
            ToolTip = 'Specifies the error a Stop with error step ends the run with. References such as @_initial.data.primaryKey.No_ or @10.result are filled in from the run.', Comment = 'is-IS=Tilgreinir villuna sem skrefið Stöðva með villu lýkur keyrslunni með. Tilvísanir á borð við @_initial.data.primaryKey.No_ eða @10.result eru fylltar út úr keyrslunni.';
        }
        field(170; "Confirmation Title"; Text[250])
        {
            Caption = 'Confirmation Title', Comment = 'is-IS=Titill staðfestingar';
            AllowInCustomizations = AsReadWrite;
        }
        field(171; "Confirmation Text"; Text[2048])
        {
            Caption = 'Confirmation Text', Comment = 'is-IS=Texti staðfestingar';
            AllowInCustomizations = AsReadWrite;
        }
        field(172; "Confirmation Files"; Text[2048])
        {
            Caption = 'Confirmation Files', Comment = 'is-IS=Skrár til staðfestingar';
            AllowInCustomizations = AsReadWrite;
        }
        field(173; "Confirmation Hours"; Integer)
        {
            Caption = 'Expires after (hours)', Comment = 'is-IS=Rennur út eftir (klst.)';
            AllowInCustomizations = AsReadWrite;
            InitValue = 24;
            MinValue = 1;
            MaxValue = 720;
        }
        // The question of a confirmation step (#559). No InitValue: a value on an existing step would change the fingerprint of waiting runs.
        field(174; "Answer Name"; Text[50])
        {
            Caption = 'Answer Name', Comment = 'is-IS=Heiti svars';
            AllowInCustomizations = AsReadWrite;
            ToolTip = 'Specifies the name that later steps use to read the answer, for example plate for @60.answer.plate. A letter first, then letters and digits (A-Z, a-z, 0-9). Leave blank when the step asks no question.', Comment = 'is-IS=Tilgreinir heitið sem síðari skref nota til að lesa svarið, til dæmis plate fyrir @60.answer.plate. Fyrst bókstafur, síðan bókstafir og tölustafir (A-Z, a-z, 0-9). Skildu eftir autt þegar skrefið spyr einskis.';
        }
        field(175; "Answer Label"; Text[250])
        {
            Caption = 'Answer Label', Comment = 'is-IS=Skýring svars';
            AllowInCustomizations = AsReadWrite;
            ToolTip = 'Specifies what the user sees next to the answer. References such as @10.name are filled in from the run.', Comment = 'is-IS=Tilgreinir það sem notandinn sér við svarið. Tilvísanir á borð við @10.name eru fylltar út úr keyrslunni.';
        }
        field(176; "Choices From"; Text[250])
        {
            Caption = 'Choices From', Comment = 'is-IS=Valkostir úr';
            AllowInCustomizations = AsReadWrite;
            ToolTip = 'Specifies the workspace list that holds the choices, for example @50.result. At most 1,000 different choices. Leave blank when the user types the value.', Comment = 'is-IS=Tilgreinir lista í vinnusvæðinu sem geymir valkostina, til dæmis @50.result. Í mesta lagi 1.000 mismunandi valkostir. Skildu eftir autt þegar notandinn slær gildið inn.';
        }
        field(177; "Choice Property"; Text[250])
        {
            Caption = 'Choice Property', Comment = 'is-IS=Eigind valkosts';
            AllowInCustomizations = AsReadWrite;
            ToolTip = 'Specifies the property of each entry in the list that is the choice, for example primaryKey.Code. It must be text. Leave blank when the entries are texts.', Comment = 'is-IS=Tilgreinir þá eigind hverrar færslu í listanum sem er valkosturinn, til dæmis primaryKey.Code. Hún verður að vera texti. Skildu eftir autt þegar færslurnar eru textar.';
        }
        field(178; "Allow Another Value"; Boolean)
        {
            Caption = 'Allow Another Value', Comment = 'is-IS=Leyfa annað gildi';
            AllowInCustomizations = AsReadWrite;
            ToolTip = 'Specifies whether the user may type a value that is not in the list.', Comment = 'is-IS=Tilgreinir hvort notandinn má slá inn gildi sem er ekki í listanum.';
        }
        field(179; "Answer Required"; Boolean)
        {
            Caption = 'Answer Required', Comment = 'is-IS=Svar nauðsynlegt';
            AllowInCustomizations = AsReadWrite;
            ToolTip = 'Specifies whether the run can only be confirmed with a value.', Comment = 'is-IS=Tilgreinir hvort aðeins er hægt að staðfesta keyrsluna með gildi.';
        }
        field(180; "Answer Pattern"; Text[250])
        {
            Caption = 'Answer Pattern', Comment = 'is-IS=Mynstur svars';
            AllowInCustomizations = AsReadWrite;
            ToolTip = 'Specifies a regular expression that a typed value must match in full, for example [A-Z]{2}[A-Z0-9][0-9]{2}. A value from the list is not checked. Leave blank for no check.', Comment = 'is-IS=Tilgreinir reglulega segð sem innslegið gildi verður að passa við að fullu, til dæmis [A-Z]{2}[A-Z0-9][0-9]{2}. Gildi úr listanum er ekki athugað. Skildu eftir autt til að sleppa athugun.';
        }
        field(181; "Editable List"; Text[250])
        {
            Caption = 'Editable List', Comment = 'is-IS=Breytanlegur listi';
            AllowInCustomizations = AsReadWrite;
            ToolTip = 'Specifies the workspace list of objects that may be changed before the run is confirmed, for example @50.result. With Editable File it is the name of the list inside the file. Later steps read it as @<step>.data. Leave blank when nothing may be changed.', Comment = 'is-IS=Tilgreinir lista af hlutum í vinnusvæðinu sem má breyta áður en keyrslan er staðfest, til dæmis @50.result. Með breytanlegri skrá er það heiti listans í skránni. Síðari skref lesa hann sem @<skref>.data. Skildu eftir autt þegar engu má breyta.';
        }
        field(182; "Line Key"; Text[250])
        {
            Caption = 'Line Key', Comment = 'is-IS=Lykill línu';
            AllowInCustomizations = AsReadWrite;
            ToolTip = 'Specifies the property that identifies a line in the editable list, for example lineNo. Every line must have it, with a different value in each.', Comment = 'is-IS=Tilgreinir þá eigind sem auðkennir línu í breytanlega listanum, til dæmis lineNo. Allar línur verða að hafa hana og gildið verður að vera ólíkt í hverri línu.';
        }
        field(183; "Editable Properties"; Text[2048])
        {
            Caption = 'Editable Properties', Comment = 'is-IS=Breytanlegar eigindir';
            AllowInCustomizations = AsReadWrite;
            ToolTip = 'Specifies the properties of a line that may be changed, separated by commas, for example accountNo,dimensionCode,description.', Comment = 'is-IS=Tilgreinir þær eigindir línu sem má breyta, aðskildar með kommum, til dæmis accountNo,dimensionCode,description.';
        }
        field(184; "Editable File"; Text[250])
        {
            Caption = 'Editable File', Comment = 'is-IS=Breytanleg skrá';
            AllowInCustomizations = AsReadWrite;
            ToolTip = 'Specifies the staging id of a staged JSON file whose list may be changed before the run is confirmed, for example @20.stagingId. Editable List is then the name of the list inside the file, or empty when the file is a list. Leave blank when the list is in the workspace.', Comment = 'is-IS=Tilgreinir sviðsetningarauðkenni JSON-skrár með lista sem má breyta áður en keyrslan er staðfest, til dæmis @20.stagingId. Breytanlegur listi er þá heiti listans í skránni, eða auður þegar skráin er sjálf listi. Skildu eftir autt þegar listinn er í vinnusvæðinu.';
        }
        field(185; "Lines May Be Removed"; Boolean)
        {
            Caption = 'Lines May Be Removed', Comment = 'is-IS=Fjarlægja má línur';
            AllowInCustomizations = AsReadWrite;
            ToolTip = 'Specifies whether lines can be taken out of the list before the run is confirmed. Lines can never be added.', Comment = 'is-IS=Tilgreinir hvort taka megi línur úr listanum áður en keyrslan er staðfest. Aldrei er hægt að bæta við línum.';
        }
        field(186; "Shown Properties"; Text[2048])
        {
            Caption = 'Shown Properties', Comment = 'is-IS=Sýndar eigindir';
            AllowInCustomizations = AsReadWrite;
            ToolTip = 'Specifies the properties of a line that are shown but cannot be changed, separated by commas, in the order they are shown.', Comment = 'is-IS=Tilgreinir þær eigindir línu sem sjást en ekki er hægt að breyta, aðskildar með kommum, í þeirri röð sem þær birtast.';
        }
        field(187; "Total Property"; Text[250])
        {
            Caption = 'Total Property', Comment = 'is-IS=Samtölueigind';
            AllowInCustomizations = AsReadWrite;
            ToolTip = 'Specifies a number property that is summed over the lines that are left. Leave blank for no total.', Comment = 'is-IS=Tilgreinir tölueigind sem lögð er saman yfir þær línur sem eftir eru. Skildu eftir autt til að sleppa samtölu.';
        }
        field(188; "Total By"; Text[250])
        {
            Caption = 'Total By', Comment = 'is-IS=Samtala eftir';
            AllowInCustomizations = AsReadWrite;
            ToolTip = 'Specifies a property, for example Currency, so that one total is shown for each of its values. Needs Total Property.', Comment = 'is-IS=Tilgreinir eigind, til dæmis Currency, svo ein samtala birtist fyrir hvert gildi hennar. Krefst samtölueigindar.';
        }
    }

    keys
    {
        key(PK; "Playbook Code", "Step No.")
        {
            Clustered = true;
        }
    }

    trigger OnDelete()
    var
        Condition: Record "Playbook Condition ori";
        Transform: Record "Playbook Transform ori";
    begin
        Transform.SetRange("Playbook Code", "Playbook Code");
        Transform.SetRange("Step No.", "Step No.");
        Transform.DeleteAll(true);
        Condition.SetRange("Playbook Code", "Playbook Code");
        Condition.SetRange("Step No.", "Step No.");
        Condition.DeleteAll(true);
    end;

    /// <summary>
    /// Gets the request template as text.
    /// </summary>
    procedure GetRequestTemplate(): Text
    var
        InStr: InStream;
        Result: Text;
    begin
        CalcFields("Request Template");
        if not "Request Template".HasValue() then
            exit('');
        "Request Template".CreateInStream(InStr, TextEncoding::UTF8);
        InStr.ReadText(Result);
        exit(Result);
    end;

    /// <summary>
    /// Sets the request template from text.
    /// </summary>
    procedure SetRequestTemplate(TemplateText: Text)
    var
        OutStr: OutStream;
    begin
        "Request Template".CreateOutStream(OutStr, TextEncoding::UTF8);
        OutStr.WriteText(TemplateText);
    end;

    local procedure CheckStopSetting(IsSet: Boolean; SettingCaption: Text)
    begin
        if IsSet and ("Step Kind" = "Step Kind"::StopWithError) then
            Error(StopSettingErr, "Step No.", SettingCaption);
    end;

    /// <summary>
    /// Returns true if this step should iterate over an array from a prior step.
    /// </summary>
    procedure IsForEach(): Boolean
    begin
        exit("Iterate Array Path" <> '');
    end;

    /// <summary>
    /// Returns true when Stop At First Success applies: a repeating Check step that sends a message (#558).
    /// Where the setting does not apply it is ignored; Orchestrator.Playbook.Verify reports it.
    /// </summary>
    procedure StopsAtFirstSuccess(): Boolean
    begin
        exit("Stop At First Success" and IsForEach() and IsCheck() and ("Step Kind" = "Step Kind"::Message));
    end;

    /// <summary>
    /// Returns true if this step has at least one condition of the given type.
    /// </summary>
    procedure HasConditions(CondType: Enum "Playbook Cond. Type ori"): Boolean
    var
        Condition: Record "Playbook Condition ori";
    begin
        Condition.FilterForStep("Playbook Code", "Step No.", CondType);
        exit(not Condition.IsEmpty());
    end;

    /// <summary>
    /// A Check step answers a question — a false Success condition is the answer,
    /// not a failure, so it must not count towards the run's failure total.
    /// </summary>
    procedure IsCheck(): Boolean
    begin
        exit("Step Type" = "Step Type"::Check);
    end;

    var
        StopSettingErr: Label 'Step %1 stops the run with an error, so %2 does not apply to it.', Comment = '%1 = step no, %2 = field caption, is-IS=Skref %1 stöðvar keyrsluna með villu, svo %2 á ekki við það.';
}
