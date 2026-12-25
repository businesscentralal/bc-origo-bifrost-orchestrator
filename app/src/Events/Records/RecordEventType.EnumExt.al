namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

/// <summary>Issue #437: a record of any allowed table is inserted, modified, deleted or renamed.</summary>
enumextension 10035511 "Record Event Type ori" extends "Bifrost Event Type ori"
{
    value(10035511; "RecordInserted ori")
    {
        Caption = 'Record Inserted', Comment = 'is-IS=Færsla stofnuð';
        Implementation = "Bifrost Event ori" = "Record Events ori", "Bifrost Event Setup ori" = "Record Events ori";
    }
    value(10035512; "RecordModified ori")
    {
        Caption = 'Record Modified', Comment = 'is-IS=Færslu breytt';
        Implementation = "Bifrost Event ori" = "Record Events ori", "Bifrost Event Setup ori" = "Record Events ori";
    }
    value(10035513; "RecordDeleted ori")
    {
        Caption = 'Record Deleted', Comment = 'is-IS=Færslu eytt';
        Implementation = "Bifrost Event ori" = "Record Events ori", "Bifrost Event Setup ori" = "Record Events ori";
    }
    value(10035514; "RecordRenamed ori")
    {
        Caption = 'Record Renamed', Comment = 'is-IS=Færsla endurnefnd';
        Implementation = "Bifrost Event ori" = "Record Events ori", "Bifrost Event Setup ori" = "Record Events ori";
    }
}
