/// <summary>
/// The saved state of a playbook run that waits for its next attempt (issue #430). One row per run, from the first
/// attempt of a retry step until the run ends; the row is deleted when the instance is closed. The saved state holds
/// the workspace and the step responses, which can carry business data, so no page shows it.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

table 10035510 "Playbook Wait ori"
{
    Access = Internal;
    Extensible = false;
    Caption = 'Bifrost Playbook Wait', Comment = 'is-IS=Bið Bifröst keðju';
    DataClassification = CustomerContent;

    fields
    {
        field(1; "Instance ID"; Guid)
        {
            Caption = 'Instance ID', Comment = 'is-IS=Auðkenni keyrslu';
        }
        field(2; "Playbook Code"; Code[20])
        {
            Caption = 'Playbook Code', Comment = 'is-IS=Kóði keðju';
            TableRelation = "Playbook ori".Code;
        }
        field(10; "Step No."; Integer)
        {
            Caption = 'Step No.', Comment = 'is-IS=Skrefnúmer';
        }
        field(11; "Attempt No."; Integer)
        {
            Caption = 'Attempt No.', Comment = 'is-IS=Tilraun nr.';
        }
        field(12; Phase; Enum "Playbook Wait Phase ori")
        {
            Caption = 'Phase', Comment = 'is-IS=Stig';
        }
        field(20; "First Attempt At"; DateTime)
        {
            Caption = 'First Attempt At', Comment = 'is-IS=Fyrsta tilraun';
        }
        field(30; "User Security ID"; Guid)
        {
            Caption = 'User Security ID', Comment = 'is-IS=Öryggiskenni notanda';
            DataClassification = EndUserPseudonymousIdentifiers;
        }
        field(31; "Language ID"; Integer)
        {
            Caption = 'Language ID', Comment = 'is-IS=Tungumálskenni';
        }
        field(40; "Job Queue Entry ID"; Guid)
        {
            Caption = 'Job Queue Entry ID', Comment = 'is-IS=Auðkenni verkraðarfærslu';
        }
        field(50; "Claim Server ID"; Integer)
        {
            Caption = 'Claim Server ID', Comment = 'is-IS=Auðkenni þjóns';
        }
        field(51; "Claim Session ID"; Integer)
        {
            Caption = 'Claim Session ID', Comment = 'is-IS=Auðkenni setu';
        }
        field(52; "Claim Session Unique ID"; Guid)
        {
            Caption = 'Claim Session Unique ID', Comment = 'is-IS=Einkvæmt auðkenni setu';
        }
        field(60; Fingerprint; Text[128])
        {
            Caption = 'Fingerprint', Comment = 'is-IS=Fingrafar';
        }
        field(70; "Saved State"; Blob)
        {
            Caption = 'Saved State', Comment = 'is-IS=Vistuð staða';
        }
        field(80; "Confirmation Expires At"; DateTime)
        {
            Caption = 'Confirmation Expires At', Comment = 'is-IS=Staðfesting rennur út';
        }
        field(81; "Confirmation Title"; Text[250])
        {
            Caption = 'Confirmation Title', Comment = 'is-IS=Titill staðfestingar';
        }
        field(82; "Confirmation Text"; Text[2048])
        {
            Caption = 'Confirmation Text', Comment = 'is-IS=Texti staðfestingar';
        }
    }

    keys
    {
        key(PK; "Instance ID")
        {
            Clustered = true;
        }
        key(Job; "Job Queue Entry ID")
        {
        }
        key(Playbook; "Playbook Code")
        {
        }
    }

    /// <summary>Reads the saved state.</summary>
    /// <returns>The saved JSON object; empty when nothing is saved.</returns>
    procedure GetState() State: JsonObject
    var
        InStr: InStream;
    begin
        CalcFields("Saved State");
        if not "Saved State".HasValue() then
            exit;
        "Saved State".CreateInStream(InStr, TextEncoding::UTF8);
        State.ReadFrom(InStr);
    end;

    /// <summary>Stores the state in the record; the caller writes the record.</summary>
    /// <param name="State">The JSON object to save.</param>
    procedure SetState(State: JsonObject)
    var
        OutStr: OutStream;
    begin
        Clear("Saved State");
        "Saved State".CreateOutStream(OutStr, TextEncoding::UTF8);
        State.WriteTo(OutStr);
    end;
}
