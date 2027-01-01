namespace Origo.Bifrost.Orchestrator;

/// <summary>The source and type settings of one setup line of the event Webhook Received.</summary>
page 10035503 "Webhook Event Setup ori"
{
    PageType = Card;
    ApplicationArea = All;
    ContextSensitiveHelpPage = 'playbooks';
    SourceTable = "Webhook Event Setup ori";
    UsageCategory = None;
    Caption = 'Bifrost Webhook Event Setup', Comment = 'is-IS=Vefkróksuppsetning Bifrastar';
    InsertAllowed = false;
    DeleteAllowed = false;

    layout
    {
        area(Content)
        {
            group(General)
            {
                Caption = 'Webhooks the line takes', Comment = 'is-IS=Vefkrókar sem línan tekur';

                field("Code"; Rec."Code")
                {
                    Editable = false;
                }
                field("Source Filter"; Rec."Source Filter") { }
                field("Type Filter"; Rec."Type Filter") { }
            }
        }
    }

    trigger OnOpenPage()
    var
        LineCode: Code[20];
    begin
        Rec.FilterGroup(2);
        if Rec.GetFilter(Code) <> '' then
            LineCode := Rec.GetRangeMin(Code);
        Rec.FilterGroup(0);
        if (LineCode = '') or not Rec.WritePermission() then
            exit;
        if Rec.Get(LineCode) then
            exit;
        Rec.Init();
        Rec.Code := LineCode;
        Rec.Insert(true);
    end;
}
