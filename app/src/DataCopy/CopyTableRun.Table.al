namespace Origo.Bifrost.Orchestrator;

/// <summary>Aggregate copy history; contains no source or target row identifiers or values.</summary>
table 10035547 "Copy Table Run ori"
{
    Access = Internal;
    DataClassification = SystemMetadata;
    Caption = 'Copy Table Run', Comment = 'is-IS=Afritunarvinnsla';
    fields
    {
        field(1; "ID"; Guid)
        {
            Caption = 'ID', Comment = 'is-IS=Kenni';
        }
        field(2; "Mapping ID"; Guid)
        {
            Caption = 'Mapping ID', Comment = 'is-IS=Vörpunarkenni';
        }
        field(3; "Version"; Integer)
        {
            Caption = 'Version', Comment = 'is-IS=Útgáfa';
        }
        field(4; "Status"; Enum "Copy Run Status ori")
        {
            Caption = 'Status', Comment = 'is-IS=Staða';
        }
        field(5; "Started At"; DateTime)
        {
            Caption = 'Started At', Comment = 'is-IS=Hófst';
        }
        field(6; "Finished At"; DateTime)
        {
            Caption = 'Finished At', Comment = 'is-IS=Lauk';
        }
        field(7; "Inserted"; Integer)
        {
            Caption = 'Inserted', Comment = 'is-IS=Stofnað';
        }
        field(8; "Modified"; Integer)
        {
            Caption = 'Modified', Comment = 'is-IS=Breytt';
        }
        field(9; "Skipped"; Integer)
        {
            Caption = 'Skipped', Comment = 'is-IS=Sleppt';
        }
        field(10; "Failed"; Integer)
        {
            Caption = 'Failed', Comment = 'is-IS=Mistókst';
        }
        field(11; "Issue Code"; Enum "Copy Issue Code ori")
        {
            Caption = 'Issue Code', Comment = 'is-IS=Villukóði';
        }
        field(12; "Batches"; Integer)
        {
            Caption = 'Batches', Comment = 'is-IS=Lotur';
        }
        field(13; "Session ID"; Integer)
        {
            Caption = 'Session ID', Comment = 'is-IS=Setukenni';
        }
        field(14; "Server Instance ID"; Integer)
        {
            Caption = 'Server Instance ID', Comment = 'is-IS=Kenni þjónstilviks';
        }
        field(15; "Session Unique ID"; Guid)
        {
            Caption = 'Session Unique ID', Comment = 'is-IS=Einkvæmt setukenni';
        }
        field(16; "Source Table ID"; Integer)
        {
            Caption = 'Source Table ID', Comment = 'is-IS=Töflukenni upprunastaðar';
        }
        field(17; "Destination Table ID"; Integer)
        {
            Caption = 'Destination Table ID', Comment = 'is-IS=Töflukenni viðtökustaðar';
        }
        /// <summary>#282 §4.4 / D4: the mapping's Validate Fields switch when this run started; run history reports it.</summary>
        field(18; "Validate Fields"; Boolean)
        {
            Caption = 'Validate Fields', Comment = 'is-IS=Sannprófa reiti';
        }
        /// <summary>#282 §4.4 / D4: the mapping's Run Insert Trigger switch when this run started.</summary>
        field(19; "Run Insert Trigger"; Boolean)
        {
            Caption = 'Run Insert Trigger', Comment = 'is-IS=Keyra stofnunarkveikju';
        }
        /// <summary>#282 §4.4 / D4: the mapping's Run Modify Trigger switch when this run started.</summary>
        field(20; "Run Modify Trigger"; Boolean)
        {
            Caption = 'Run Modify Trigger', Comment = 'is-IS=Keyra breytingarkveikju';
        }
        field(21; Atomic; Boolean)
        {
            Caption = 'Atomic', Comment = 'is-IS=Allt eða ekkert';
        }
        field(22; "Trial Duration"; Duration)
        {
            Caption = 'Trial Duration', Comment = 'is-IS=Prófunartími';
        }
        field(23; "Write Duration"; Duration)
        {
            Caption = 'Write Duration', Comment = 'is-IS=Skriftartími';
        }
        field(24; "Data Exch. Entry No."; Integer)
        {
            Caption = 'Data Exch. Entry No.', Comment = 'is-IS=Færslunúmer gagnaskipta';
        }
        /// <summary>#356: the Job Queue Entry that ran this copy; null for a foreground run. CopyRun.Get finds a queued job's run by it.</summary>
        field(25; "Job Queue Entry ID"; Guid)
        {
            Caption = 'Job Queue Entry ID', Comment = 'is-IS=Kenni verkraðarfærslu';
        }
    }
    keys
    {
        key(PK; "ID")
        {
            Clustered = true;
        }
        key(Mapping; "Mapping ID", "Status")
        {
        }
        key(JobQueueEntry; "Job Queue Entry ID")
        {
        }
    }
}
