/// <summary>
/// Runtime execution log for a playbook run. Created when a playbook starts, updated
/// as steps execute, finalized when the playbook completes or fails.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

table 10035542 "Playbook Instance ori"
{
    Extensible = false;
    Caption = 'Bifrost Playbook Instance', Comment = 'is-IS=Keyrsla Bifröst keðju';
    DataClassification = SystemMetadata;

    fields
    {
        field(1; ID; Guid)
        {
            Caption = 'ID', Comment = 'is-IS=Auðkenni';
        }
        field(10; "Playbook Code"; Code[20])
        {
            Caption = 'Playbook Code', Comment = 'is-IS=Kóði keðju';
            TableRelation = "Playbook ori".Code;
        }
        field(20; Status; Enum "Playbook Inst. Status ori")
        {
            Caption = 'Status', Comment = 'is-IS=Staða';
        }
        field(30; "Started At"; DateTime)
        {
            Caption = 'Started At', Comment = 'is-IS=Byrjaði';
        }
        field(31; "Completed At"; DateTime)
        {
            Caption = 'Completed At', Comment = 'is-IS=Lauk';
        }
        field(32; "Total Duration"; Duration)
        {
            Caption = 'Total Duration', Comment = 'is-IS=Heildartími';
        }
        field(40; "Steps Executed"; Integer)
        {
            Caption = 'Steps Executed', Comment = 'is-IS=Skref keyrð';
        }
        field(41; "Steps Failed"; Integer)
        {
            Caption = 'Steps Failed', Comment = 'is-IS=Skref mistókst';
        }
        field(42; "Items Processed"; Integer)
        {
            Caption = 'Items Processed', Comment = 'is-IS=Hlutir unnir';
        }
        field(50; "Initiated By"; Guid)
        {
            Caption = 'Initiated By', Comment = 'is-IS=Keyrt af';
            DataClassification = EndUserPseudonymousIdentifiers;
        }
        field(60; "Error Text"; Text[2048])
        {
            Caption = 'Error Text', Comment = 'is-IS=Villuboð';
        }
        field(80; "Waiting Step No."; Integer)
        {
            Caption = 'Waiting Step No.', Comment = 'is-IS=Skref sem bíður';
            AllowInCustomizations = AsReadOnly;
            BlankZero = true;
            ToolTip = 'Specifies the last step of this run that tries again until it is done.', Comment = 'is-IS=Tilgreinir síðasta skref keyrslunnar sem reynir aftur þar til því er lokið.';
        }
        field(81; "Attempt No."; Integer)
        {
            Caption = 'Attempts So Far', Comment = 'is-IS=Tilraunir hingað til';
            AllowInCustomizations = AsReadOnly;
            BlankZero = true;
            ToolTip = 'Specifies how many attempts have been made of the step that tries again. The step log has one row for each.', Comment = 'is-IS=Tilgreinir hversu margar tilraunir hafa verið gerðar á skrefinu sem reynir aftur. Skrefaskráin er með eina línu fyrir hverja.';
        }
        field(82; "Next Attempt At"; DateTime)
        {
            Caption = 'Next Attempt At', Comment = 'is-IS=Næsta tilraun';
            AllowInCustomizations = AsReadOnly;
            ToolTip = 'Specifies the earliest time of the next attempt of a waiting run.', Comment = 'is-IS=Tilgreinir hvenær næsta tilraun keyrslu sem bíður getur fyrst orðið.';
        }
        field(100; "Event Setup Code"; Code[20])
        {
            Caption = 'Event Line', Comment = 'is-IS=Atburðarlína';
            ToolTip = 'Specifies the event line that started the run.', Comment = 'is-IS=Tilgreinir atburðarlínuna sem ræsti keyrsluna.';
            AllowInCustomizations = AsReadOnly;
        }
        field(70; Context; Blob)
        {
            Caption = 'Context', Comment = 'is-IS=Samhengi';
            // Holds the playbook's initial request payload, which routinely carries customer data. Secret-like values are
            // masked before storage (#454).
            DataClassification = CustomerContent;
        }
        field(90; "Authored Stop"; Boolean)
        {
            Caption = 'Authored Stop', Comment = 'is-IS=Stöðvað af höfundi';
            ToolTip = 'Specifies that a Stop with error step ended the run; Error Text then holds exactly the author''s text.', Comment = 'is-IS=Tilgreinir að skrefið Stöðva með villu lauk keyrslunni; Villuboð geyma þá nákvæmlega texta höfundar.';
            Editable = false;
        }
        field(110; "Answered By"; Guid)
        {
            Caption = 'Answered By', Comment = 'is-IS=Svarað af';
            AllowInCustomizations = Never;
            DataClassification = CustomerContent;
        }
        field(111; "Answered At"; DateTime)
        {
            Caption = 'Answered At', Comment = 'is-IS=Svarað';
            AllowInCustomizations = AsReadOnly;
            DataClassification = CustomerContent;
        }
        field(112; "Answer Reason"; Text[2048])
        {
            Caption = 'Answer Reason', Comment = 'is-IS=Ástæða svars';
            AllowInCustomizations = AsReadOnly;
            DataClassification = CustomerContent;
        }
        field(113; "Answer Source"; Text[30])
        {
            Caption = 'Answer Source', Comment = 'is-IS=Uppruni svars';
            AllowInCustomizations = Never;
            DataClassification = CustomerContent;
        }
        field(114; "List Version"; Integer)
        {
            Caption = 'List Version', Comment = 'is-IS=Útgáfa lista';
            // The last version of an editable list in this run (#560). It never starts again, so a version names one list only.
            AllowInCustomizations = Never;
            DataClassification = SystemMetadata;
        }
    }

    keys
    {
        key(PK; ID)
        {
            Clustered = true;
        }
        key(PlaybookDate; "Playbook Code", "Started At")
        {
        }
        key(EventSetup; "Event Setup Code", "Started At") { }
        key(StartedStatus; "Started At", Status) { }
        key(ByStatus; Status) { }
    }
    trigger OnDelete()
    var
        WaitMgt: Codeunit "Playbook Wait Mgt ori";
    begin
        WaitMgt.Release(ID);
    end;
}
