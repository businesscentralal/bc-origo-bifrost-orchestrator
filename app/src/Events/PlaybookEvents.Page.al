namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;
using System.Threading;

page 10035502 "Playbook Events ori"
{
    PageType = List;
    ApplicationArea = All;
    ContextSensitiveHelpPage = 'playbooks';
    UsageCategory = None;
    SourceTable = "Playbook Event ori";
    Caption = 'Bifrost Playbook Events', Comment = 'is-IS=Keðjuatburðir Bifrastar';
    DelayedInsert = true;
    AboutTitle = 'About playbook events', Comment = 'is-IS=Um keðjuatburði';
    AboutText = 'Each line starts a playbook when an event happens. Set Up Event opens a guide that makes the lines for you. A line that runs in the background never stops a posting; the only exception is a database error while the background job or its stored request is being written. A line that runs at once can stop the user: always when the playbook ends in a Stop with error step, and also when the playbook cannot give an answer, unless the line is set to continue. Turn All Events Off lets the user go on again. A user without the rights to start background jobs (permission set BIFROST EventUse) starts no background run. The first run is made as the user who caused the event; a restarted job runs as the user who restarts it, and the request keeps the name of the user who caused the event. The limit of 1000 events in an hour for a line is approximate and does not apply to a line that stops the user.', Comment = 'is-IS=Hver lína ræsir keðju þegar atburður verður. Setja upp atburð opnar leiðbeiningar sem búa línurnar til fyrir þig. Lína sem keyrir í bakgrunni stöðvar aldrei bókun; eina undantekningin er gagnagrunnsvilla á meðan verkið eða vistaða beiðnin er skrifuð. Lína sem keyrir strax getur stöðvað notandann: alltaf þegar keðjan endar á skrefinu Stöðva með villu og einnig þegar keðjan getur ekki gefið svar, nema línan sé stillt á að halda áfram. Slökkva á öllum atburðum leyfir notandanum að halda aftur áfram. Notandi sem hefur ekki réttindi til að ræsa bakgrunnsverk (heimildasafnið BIFROST EventUse) ræsir enga bakgrunnskeyrslu. Fyrsta keyrslan er gerð sem notandinn sem olli atburðinum; endurræst verk keyrir sem notandinn sem endurræsir það og beiðnin geymir nafn notandans sem olli atburðinum. Hámarkið 1000 atburðir á klukkustund fyrir línu er nálgun og á ekki við línu sem stöðvar notandann.';

    layout
    {
        area(Content)
        {
            repeater(Lines)
            {
                field(Enabled; Rec.Enabled) { }
                field("Code"; Rec."Code") { }
                field(Description; Rec.Description) { }
                field("Event Type"; Rec."Event Type")
                {
                    trigger OnValidate()
                    begin
                        UpdateRunMode();
                    end;
                }
                field(TableFilter; FilterText)
                {
                    Caption = 'Table Filter', Comment = 'is-IS=Töflusía';
                    ToolTip = 'Specifies which records start the playbook. Choose the button to set the filter.', Comment = 'is-IS=Tilgreinir hvaða færslur ræsa keðjuna. Veldu hnappinn til að setja síuna.';

                    trigger OnValidate()
                    begin
                        Rec.Validate("Table View", CopyStr(FilterText, 1, MaxStrLen(Rec."Table View")));
                        UpdateComputed();
                    end;

                    trigger OnAssistEdit()
                    begin
                        EditFilter();
                    end;
                }
                field("Playbook Code"; Rec."Playbook Code") { }
                field("Run Mode"; Rec."Run Mode")
                {
                    // The events before a release or a posting only run at once; a stored Async can still be changed.
                    Editable = CanChangeRun;

                    trigger OnValidate()
                    begin
                        UpdateRunMode();
                    end;
                }
                field("If Check Cannot Run"; Rec."If Check Cannot Run")
                {
                    // Only a line that runs at once uses it.
                    Editable = RunsAtOnce;
                    HideValue = not RunsAtOnce;
                }
                field("Delay Seconds"; Rec."Delay Seconds") { }
                field("Send Parameters Only"; Rec."Send Parameters Only") { }
                field(Settings; SettingsText)
                {
                    Caption = 'Settings', Comment = 'is-IS=Stillingar';
                    ToolTip = 'Specifies what the settings of the event do, or why the line cannot run.', Comment = 'is-IS=Tilgreinir hvað stillingar atburðarins gera eða hvers vegna línan getur ekki keyrt.';
                    Editable = false;
                }
                field(LastRun; LastRunAt)
                {
                    Caption = 'Last Run', Comment = 'is-IS=Síðasta keyrsla';
                    ToolTip = 'Specifies when the line last started a playbook.', Comment = 'is-IS=Tilgreinir hvenær línan ræsti síðast keðju.';
                    Editable = false;
                }
                field(LastResult; LastResultText)
                {
                    Caption = 'Last Result', Comment = 'is-IS=Síðasta niðurstaða';
                    ToolTip = 'Specifies how the last run ended.', Comment = 'is-IS=Tilgreinir hvernig síðustu keyrslu lauk.';
                    Editable = false;
                }
            }
        }
        area(FactBoxes)
        {
            part(BifrostChat; "Bifrost Chat FactBox ori")
            {
                ApplicationArea = All;
                Visible = ChatFactBoxVisible;
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(SetUpEvent)
            {
                AccessByPermission = page "Playbook Event Guide ori" = X;
                Caption = 'Set Up Event', Comment = 'is-IS=Setja upp atburð';
                ToolTip = 'Opens a guide that sets up an event step by step, for example to start a playbook when a sales or purchase document is sent.', Comment = 'is-IS=Opnar leiðbeiningar sem setja upp atburð skref fyrir skref, til dæmis til að ræsa keðju þegar sölu- eða innkaupaskjal er sent.';
                Image = Setup;

                trigger OnAction()
                begin
                    Page.RunModal(Page::"Playbook Event Guide ori");
                    CurrPage.Update(false);
                end;
            }
            action(Setup)
            {
                Caption = 'Setup', Comment = 'is-IS=Uppsetning';
                ToolTip = 'Opens the settings of the event.', Comment = 'is-IS=Opnar stillingar atburðarins.';
                Image = Setup;
                Enabled = HasSetup;

                trigger OnAction()
                var
                    EventSetup: Interface "Bifrost Event Setup ori";
                begin
                    CurrPage.SaveRecord();
                    EventSetup := Rec."Event Type";
                    EventSetup.OpenSetup(Rec.Code);
                    CurrPage.Update(false);
                end;
            }
            action(Parameters)
            {
                Caption = 'Parameters', Comment = 'is-IS=Færibreytur';
                ToolTip = 'Edits the parameters of the line.', Comment = 'is-IS=Breytir færibreytum línunnar.';
                Image = List;
                RunObject = page "Playbook Event Params ori";
                RunPageLink = "Event Code" = field("Code");
            }
            action(Preview)
            {
                Caption = 'Preview', Comment = 'is-IS=Forskoða';
                ToolTip = 'Shows the request the line would send for a real example. Nothing is run.', Comment = 'is-IS=Sýnir beiðnina sem línan myndi senda fyrir raunverulegt dæmi. Ekkert er keyrt.';
                Image = View;

                trigger OnAction()
                var
                    EventMgt: Codeunit "Playbook Event Mgt ori";
                    MainRecord: RecordRef;
                    BifrostEvent: Interface "Bifrost Event ori";
                    Values: JsonObject;
                    Request: Text;
                    Note: Text;
                begin
                    if not EventMgt.IsEventAvailable(Rec."Event Type") then
                        Error(AppMissingLbl);
                    BifrostEvent := Rec."Event Type";
                    if not BifrostEvent.GetSample(Rec.Code, MainRecord, Values) then
                        Error(NoSampleErr);
                    Request := EventMgt.BuildRequest(Rec, MainRecord, Values);
                    Note := EventMgt.SampleNote(Rec, MainRecord);
                    if Note <> '' then
                        Request += '\\' + Note;
                    Message(Request);
                end;
            }
            action(JobQueueEntries)
            {
                Caption = 'Job Queue', Comment = 'is-IS=Vinnsluröð';
                ToolTip = 'Opens the job queue entries of the line.', Comment = 'is-IS=Opnar vinnsluraðarfærslur línunnar.';
                Image = JobListSetup;

                trigger OnAction()
                var
                    JobQueueEntry: Record "Job Queue Entry";
                begin
                    JobQueueEntry.SetRange("Object ID to Run", Codeunit::"Playbook Event Job ori");
                    JobQueueEntry.SetRange("Parameter String", Rec.Code);
                    Page.Run(Page::"Job Queue Entries", JobQueueEntry);
                end;
            }
            action(JobQueueLog)
            {
                Caption = 'Job Queue Log', Comment = 'is-IS=Atburðaskrá vinnsluraðar';
                ToolTip = 'Opens the job queue log of the line.', Comment = 'is-IS=Opnar atburðaskrá vinnsluraðar fyrir línuna.';
                Image = Log;

                trigger OnAction()
                var
                    JobQueueLogEntry: Record "Job Queue Log Entry";
                begin
                    JobQueueLogEntry.SetRange("Object ID to Run", Codeunit::"Playbook Event Job ori");
                    JobQueueLogEntry.SetRange("Parameter String", Rec.Code);
                    Page.Run(Page::"Job Queue Log Entries", JobQueueLogEntry);
                end;
            }
            action(TurnAllOff)
            {
                Caption = 'Turn All Events Off', Comment = 'is-IS=Slökkva á öllum atburðum';
                ToolTip = 'Turns every line off and puts waiting event runs on hold.', Comment = 'is-IS=Slekkur á öllum línum og setur atburðarkeyrslur sem bíða í bið.';
                Image = Stop;

                trigger OnAction()
                var
                    Guard: Codeunit "Playbook Event Guard ori";
                begin
                    if not Confirm(TurnOffQst, false) then
                        exit;
                    Guard.TurnAllOff(CopyStr(CompanyName(), 1, 30));
                    CurrPage.Update(false);
                end;
            }
        }
        area(Promoted)
        {
            actionref(SetUpEvent_Promoted; SetUpEvent) { }
            actionref(Setup_Promoted; Setup) { }
            actionref(Parameters_Promoted; Parameters) { }
            actionref(Preview_Promoted; Preview) { }
            actionref(JobQueueEntries_Promoted; JobQueueEntries) { }
            actionref(JobQueueLog_Promoted; JobQueueLog) { }
            actionref(TurnAllOff_Promoted; TurnAllOff) { }
        }
    }

    var
        FilterText: Text;
        SettingsText: Text;
        LastResultText: Text;
        LastRunAt: DateTime;
        HasSetup: Boolean;
        RunsAtOnce: Boolean;
        CanChangeRun: Boolean;
        ChatFactBoxVisible: Boolean;
        ChatContextTok: Label '%1 %2', Locked = true;
        AppMissingLbl: Label 'The app is missing', Comment = 'is-IS=Appið vantar';
        NoPlaybookLbl: Label 'The playbook does not exist', Comment = 'is-IS=Keðjan er ekki til';
        NoSampleErr: Label 'The event has no example to show yet.', Comment = 'is-IS=Atburðurinn hefur ekkert dæmi að sýna enn.';
        SelectTableMsg: Label 'Choose Setup and select a table before you set the filter.', Comment = 'is-IS=Veldu Uppsetning og veldu töflu áður en þú setur síuna.';
        TurnOffQst: Label 'Do you want to turn all events off?', Comment = 'is-IS=Viltu slökkva á öllum atburðum?';

    trigger OnOpenPage()
    var
        BifrostChatMgt: Codeunit "Bifrost Chat Mgt ori";
    begin
        ChatFactBoxVisible := BifrostChatMgt.ShowBifrostChat();
    end;

    trigger OnNewRecord(BelowxRec: Boolean)
    begin
        FillPlaybookCodeFromFilter();
        ApplyChatRecordContext();
    end;

    trigger OnAfterGetRecord()
    begin
        UpdateComputed();
    end;

    trigger OnAfterGetCurrRecord()
    begin
        UpdateComputed();
        ApplyChatRecordContext();
    end;

    /// <summary>
    /// Raised after the page passes the current line, or an empty context, to the chat FactBox.
    /// Test code reads the arguments; the FactBox does not expose them.
    /// </summary>
    [IntegrationEvent(false, false)]
    internal procedure OnChatRecordContextApplied(TableId: Integer; RecordSystemId: Guid; DataCaption: Text)
    begin
    end;

    local procedure ApplyChatRecordContext()
    var
        TableId: Integer;
        RecordSystemId: Guid;
        CaptionText: Text;
    begin
        if not ChatFactBoxVisible then
            exit;
        // An empty list and a line that is not saved yet clear the context, so it never stays on the line before.
        if not IsNullGuid(Rec.SystemId) then begin
            TableId := Database::"Playbook Event ori";
            RecordSystemId := Rec.SystemId;
            if Rec.Description = '' then
                CaptionText := Rec.Code
            else
                CaptionText := StrSubstNo(ChatContextTok, Rec.Code, Rec.Description);
        end;
        CurrPage.BifrostChat.Page.SetRecordContext(TableId, RecordSystemId, CaptionText);
        OnChatRecordContextApplied(TableId, RecordSystemId, CaptionText);
    end;

    /// <summary>A new line gets its playbook when the page is filtered to exactly one playbook.</summary>
    local procedure FillPlaybookCodeFromFilter()
    var
        PlaybookCode: Code[20];
        PreviousGroup: Integer;
        FilterGroupNo: Integer;
    begin
        PreviousGroup := Rec.FilterGroup();
        // Groups 0 to 7 hold the filters of the user and of the page that opened this one.
        for FilterGroupNo := 0 to 7 do begin
            Rec.FilterGroup(FilterGroupNo);
            if Rec.GetFilter("Playbook Code") <> '' then
                if TryGetSinglePlaybook(PlaybookCode) then
                    break;
        end;
        Rec.FilterGroup(PreviousGroup);
        if PlaybookCode <> '' then
            Rec.Validate("Playbook Code", PlaybookCode);
    end;

    [TryFunction]
    local procedure TryGetSinglePlaybook(var PlaybookCode: Code[20])
    var
        Playbook: Record "Playbook ori";
    begin
        if Rec.GetRangeMin("Playbook Code") <> Rec.GetRangeMax("Playbook Code") then
            Error('');
        // A filter with wildcards also reads as one value, so the value must be a playbook.
        Playbook.Get(Rec.GetRangeMin("Playbook Code"));
        PlaybookCode := Playbook.Code;
    end;

    local procedure UpdateComputed()
    var
        Instance: Record "Playbook Instance ori";
        Playbook: Record "Playbook ori";
        EventMgt: Codeunit "Playbook Event Mgt ori";
        RecRef: RecordRef;
        BifrostEvent: Interface "Bifrost Event ori";
        EventSetup: Interface "Bifrost Event Setup ori";
    begin
        FilterText := Rec."Table View";
        SettingsText := '';
        LastResultText := '';
        LastRunAt := 0DT;
        HasSetup := false;
        UpdateRunMode();
        if EventMgt.IsEventAvailable(Rec."Event Type") then begin
            EventSetup := Rec."Event Type";
            HasSetup := EventSetup.HasSetupPage(Rec.Code);
            if HasSetup then
                SettingsText := EventSetup.GetSummary(Rec.Code);
            BifrostEvent := Rec."Event Type";
            if (Rec."Table View" <> '') and (BifrostEvent.GetMainTableId(Rec.Code) <> 0) then begin
                RecRef.Open(BifrostEvent.GetMainTableId(Rec.Code));
                // tableView validated by the caller
                RecRef.SetView(Rec."Table View");
                FilterText := RecRef.GetFilters();
            end;
        end else
            if Rec."Event Type".AsInteger() <> 0 then
                SettingsText := AppMissingLbl;
        if (Rec."Playbook Code" <> '') and not Playbook.Get(Rec."Playbook Code") then
            SettingsText := NoPlaybookLbl;
        if Rec.Code = '' then
            exit;
        Instance.SetCurrentKey("Event Setup Code", "Started At");
        Instance.SetRange("Event Setup Code", Rec.Code);
        if Instance.FindLast() then begin
            LastRunAt := Instance."Started At";
            LastResultText := Format(Instance.Status);
        end;
    end;

    local procedure UpdateRunMode()
    var
        EventMgt: Codeunit "Playbook Event Mgt ori";
    begin
        RunsAtOnce := Rec."Run Mode" = Rec."Run Mode"::Sync;
        CanChangeRun := not RunsAtOnce or not EventMgt.IsDocumentCheck(Rec."Event Type");
    end;

    local procedure EditFilter()
    var
        EventMgt: Codeunit "Playbook Event Mgt ori";
        RecRef: RecordRef;
        FilterBuilder: FilterPageBuilder;
        BifrostEvent: Interface "Bifrost Event ori";
        Name: Text;
    begin
        if not EventMgt.IsEventAvailable(Rec."Event Type") then
            Error(AppMissingLbl);
        BifrostEvent := Rec."Event Type";
        if BifrostEvent.GetMainTableId(Rec.Code) = 0 then begin
            if HasSetup then
                Message(SelectTableMsg);
            exit;
        end;
        RecRef.Open(BifrostEvent.GetMainTableId(Rec.Code));
        Name := RecRef.Caption();
        FilterBuilder.AddTable(Name, RecRef.Number());
        if Rec."Table View" <> '' then
            // tableView validated by the caller
            FilterBuilder.SetView(Name, Rec."Table View");
        if not FilterBuilder.RunModal() then
            exit;
        Rec.Validate("Table View", CopyStr(FilterBuilder.GetView(Name, false), 1, MaxStrLen(Rec."Table View")));
        CurrPage.SaveRecord();
        UpdateComputed();
    end;
}
