namespace Origo.Bifrost.Orchestrator;

/// <summary>Asks the question of a confirmation step (#559). The answer is checked after the page is closed.</summary>
page 10035106 "Playbook Answer ori"
{
    PageType = StandardDialog;
    ContextSensitiveHelpPage = 'playbook-instances';
    ApplicationArea = All;
    UsageCategory = None;
    Caption = 'Confirm the Run', Comment = 'is-IS=Staðfesta keyrsluna';
    DataCaptionExpression = '';

    layout
    {
        area(Content)
        {
            field(Title; TitleText)
            {
                ApplicationArea = All;
                Caption = 'Title', Comment = 'is-IS=Titill';
                Editable = false;
                MultiLine = true;
                ToolTip = 'Specifies the title of the confirmation.', Comment = 'is-IS=Tilgreinir titil staðfestingarinnar.';
            }
            field(Question; QuestionText)
            {
                ApplicationArea = All;
                Caption = 'Question', Comment = 'is-IS=Spurning';
                Editable = false;
                MultiLine = true;
                ToolTip = 'Specifies what the run needs from you before it continues.', Comment = 'is-IS=Tilgreinir hvað keyrslan þarf frá þér áður en hún heldur áfram.';
            }
            field(Answer; AnswerText)
            {
                ApplicationArea = All;
                Caption = 'Answer', Comment = 'is-IS=Svar';
                ToolTip = 'Specifies the value the run continues with. Look up a value in the list of choices, or type it.', Comment = 'is-IS=Tilgreinir gildið sem keyrslan heldur áfram með. Flettu upp gildi í lista yfir valkosti eða sláðu það inn.';

                trigger OnLookup(var Text: Text): Boolean
                begin
                    exit(LookUpChoice(Text));
                end;
            }
            field(NumberOfChoices; Choices.Count())
            {
                ApplicationArea = All;
                Caption = 'Number of Choices', Comment = 'is-IS=Fjöldi valkosta';
                Editable = false;
                ToolTip = 'Specifies how many values you can choose from. Choose the number to see them.', Comment = 'is-IS=Tilgreinir úr hve mörgum gildum þú getur valið. Veldu töluna til að sjá þau.';

                trigger OnDrillDown()
                begin
                    if LookUpChoice(AnswerText) then
                        CurrPage.Update(false);
                end;
            }
        }
    }

    var
        Choices: JsonArray;
        TitleText: Text;
        QuestionText: Text;
        AnswerText: Text;

    /// <summary>Sets what the page shows; call before RunModal.</summary>
    /// <param name="NewTitle">The title of the confirmation.</param>
    /// <param name="NewQuestion">The label of the question.</param>
    /// <param name="NewChoices">The saved choices.</param>
    internal procedure SetQuestion(NewTitle: Text; NewQuestion: Text; NewChoices: JsonArray)
    begin
        TitleText := NewTitle;
        QuestionText := NewQuestion;
        Choices := NewChoices;
    end;

    /// <summary>What the user typed or chose.</summary>
    internal procedure GetAnswer(): Text
    begin
        exit(AnswerText);
    end;

    local procedure LookUpChoice(var Value: Text): Boolean
    var
        ChoicesPage: Page "Playbook Answer Choices ori";
    begin
        if Choices.Count() = 0 then
            exit(false);
        ChoicesPage.SetChoices(Choices);
        ChoicesPage.LookupMode(true);
        if ChoicesPage.RunModal() <> Action::LookupOK then
            exit(false);
        Value := ChoicesPage.GetChoice();
        exit(true);
    end;
}
