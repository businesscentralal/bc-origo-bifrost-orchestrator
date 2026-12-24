namespace Origo.Bifrost.Orchestrator;

using System.Reflection;

page 10035511 "Record Event Setup ori"
{
    PageType = Card;
    ApplicationArea = All;
    UsageCategory = None;
    ContextSensitiveHelpPage = 'playbooks';
    SourceTable = "Record Event Setup ori";
    Caption = 'Record Event Setup', Comment = 'is-IS=Uppsetning færsluatburðar';
    DataCaptionExpression = Rec."Event Code";
    InsertAllowed = false;
    DeleteAllowed = false;

    layout
    {
        area(Content)
        {
            group(General)
            {
                Caption = 'General', Comment = 'is-IS=Almennt';

                field("Table No."; Rec."Table No.")
                {
                    ShowMandatory = true;

                    trigger OnLookup(var Text: Text): Boolean
                    var
                        AllObj: Record AllObjWithCaption;
                    begin
                        AllObj.SetRange("Object Type", AllObj."Object Type"::Table);
                        AllObj.SetFilter("Object ID", '<%1', 2000000000);
                        if AllObj.Get(AllObj."Object Type"::Table, Rec."Table No.") then;
                        if Page.RunModal(Page::"All Objects with Caption", AllObj) <> Action::LookupOK then
                            exit(false);
                        Text := Format(AllObj."Object ID");
                        exit(true);
                    end;

                    trigger OnValidate()
                    begin
                        CurrPage.SaveRecord();
                        CurrPage.Update(false);
                    end;
                }
                field(TableCaptionField; TableCaptionText)
                {
                    Caption = 'Table', Comment = 'is-IS=Tafla';
                    ToolTip = 'Specifies the name of the table.', Comment = 'is-IS=Tilgreinir heiti töflunnar.';
                    Editable = false;
                }
                field("Starts to Match"; Rec."Starts to Match")
                {
                    Visible = IsModified;
                }
            }
            group(Warning)
            {
                Caption = 'Ledger Entries', Comment = 'is-IS=Bókaðar færslur';
                Visible = IsLedger;

                field(LedgerWarning; LedgerWarningLbl)
                {
                    ShowCaption = false;
                    Caption = 'Warning', Comment = 'is-IS=Viðvörun';
                    ToolTip = 'Specifies what to consider when a ledger entry starts a playbook.', Comment = 'is-IS=Tilgreinir hvað þarf að hafa í huga þegar bókuð færsla ræsir keðju.';
                    Editable = false;
                    MultiLine = true;
                    Style = Attention;
                }
            }
            part(ChangedFields; "Record Event Fields ori")
            {
                Caption = 'Fields That Must Have Changed', Comment = 'is-IS=Reitir sem þurfa að hafa breyst';
                SubPageLink = "Event Code" = field("Event Code");
                Visible = IsModified;
            }
            part(DeletedFields; "Record Event Fields ori")
            {
                Caption = 'Fields to Send', Comment = 'is-IS=Reitir sem á að senda';
                SubPageLink = "Event Code" = field("Event Code");
                Visible = IsDeleted;
            }
            group(Effect)
            {
                Caption = 'When the Line Takes Effect', Comment = 'is-IS=Hvenær línan tekur gildi';

                field(EffectText; EffectLbl)
                {
                    ShowCaption = false;
                    Caption = 'When the Line Takes Effect', Comment = 'is-IS=Hvenær línan tekur gildi';
                    ToolTip = 'Specifies which sessions the line works in after it is turned on.', Comment = 'is-IS=Tilgreinir í hvaða lotum línan virkar eftir að kveikt er á henni.';
                    Editable = false;
                    MultiLine = true;
                }
            }
        }
    }

    var
        TableCaptionText: Text;
        IsModified: Boolean;
        IsDeleted: Boolean;
        IsLedger: Boolean;
        LedgerWarningLbl: Label 'One posting can create or change many entries in this table. Use a narrow table filter. A line that starts 1000 playbooks in an hour is turned off.', Comment = 'is-IS=Ein bókun getur stofnað eða breytt mörgum færslum í þessari töflu. Notaðu þrönga töflusíu. Slökkt er á línu sem ræsir 1000 keðjur á klukkustund.';
        EffectLbl: Label 'A line for a table that no enabled line watched before takes effect in new sessions: signed-in users must sign in again, and long API and background sessions must be restarted. A new line works at once when another enabled line already watches the same table for the same kind of change. Turning a line off works at once. Any change to this setup turns the line off.', Comment = 'is-IS=Lína fyrir töflu sem engin virk lína vaktaði áður tekur gildi í nýjum lotum: innskráðir notendur þurfa að skrá sig inn aftur og endurræsa þarf langar API- og bakgrunnslotur. Ný lína virkar strax ef önnur virk lína vaktar þegar sömu töflu fyrir sams konar breytingu. Það virkar strax að slökkva á línu. Allar breytingar á þessari uppsetningu slökkva á línunni.';

    trigger OnOpenPage()
    begin
        // Whether a field is shown is decided when the page opens.
        if Rec.FindFirst() then
            UpdatePage();
    end;

    trigger OnAfterGetCurrRecord()
    begin
        UpdatePage();
    end;

    local procedure UpdatePage()
    var
        Line: Record "Playbook Event ori";
        RecordCheck: Codeunit "Record Event Check ori";
    begin
        if Line.Get(Rec."Event Code") then;
        IsModified := Line."Event Type" = Line."Event Type"::"RecordModified ori";
        IsDeleted := Line."Event Type" = Line."Event Type"::"RecordDeleted ori";
        IsLedger := RecordCheck.IsLedgerTable(Rec."Table No.");
        TableCaptionText := '';
        if Rec."Table No." <> 0 then
            TableCaptionText := RecordCheck.TableCaptionOf(Rec."Table No.");
    end;
}
