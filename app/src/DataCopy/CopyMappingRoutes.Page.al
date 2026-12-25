namespace Origo.Bifrost.Orchestrator;

/// <summary>#410: Edits the ordered routes of a router mapping.</summary>
page 10035557 "Copy Mapping Routes ori"
{
    ApplicationArea = All;
    Caption = 'Copy Mapping Routes', Comment = 'is-IS=Leiðir vörpunar';
    PageType = List;
    DelayedInsert = true;
    SourceTable = "Copy Mapping Route ori";
    UsageCategory = None;
    ContextSensitiveHelpPage = 'playbooks';

    layout
    {
        area(Content)
        {
            repeater(General)
            {
                field("Route No."; Rec."Route No.")
                {
                }
                field("Description"; Rec."Description")
                {
                }
            }
        }
    }
    actions
    {
        area(Navigation)
        {
            action(Targets)
            {
                Caption = 'Targets', Comment = 'is-IS=Skotmörk';
                Image = Relationship;
                RunObject = page "Copy Mapping Route Targets ori";
                RunPageLink = "Router Mapping ID" = field("Router Mapping ID"), "Route No." = field("Route No.");
                ToolTip = 'View or edit the target mappings that run for a row when this route matches.', Comment = 'is-IS=Skoða eða breyta skotmarksvörpunum sem keyra fyrir línu þegar þessi leið passar.';
            }
            action(Conditions)
            {
                Caption = 'Conditions', Comment = 'is-IS=Skilyrði';
                Image = Filter;
                RunObject = page "Copy Mapping Route Conds ori";
                RunPageLink = "Router Mapping ID" = field("Router Mapping ID"), "Route No." = field("Route No.");
                ToolTip = 'View or edit the conditions that must all hold for this route to match a row.', Comment = 'is-IS=Skoða eða breyta skilyrðunum sem öll þurfa að gilda til að þessi leið passi við línu.';
            }
        }
    }
}
