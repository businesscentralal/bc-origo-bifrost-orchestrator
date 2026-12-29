/// <summary>
/// Card page for configuring a Bifrost Playbook: header fields, steps, and schedule.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

using System.Utilities;

using Origo.Bifrost;

page 10035548 "Playbook Card ori"
{
    Extensible = false;
    Caption = 'Bifrost Playbook', Comment = 'is-IS=Bifröst keðja';
    ContextSensitiveHelpPage = 'playbook-card';
    PageType = Card;
    ApplicationArea = All;
    SourceTable = "Playbook ori";
    UsageCategory = None;
    DataCaptionExpression = Rec.Code;

    layout
    {
        area(Content)
        {
            group(General)
            {
                Caption = 'General', Comment = 'is-IS=Almennt';

                field("Code"; Rec.Code)
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the unique code for this playbook.', Comment = 'is-IS=Tilgreinir einstakan kóða fyrir þessa keðju.';
                }
                field(Description; Rec.Description)
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the description of the playbook.', Comment = 'is-IS=Tilgreinir lýsingu keðjunnar.';
                }
            }
            part(Steps; "Playbook Steps Subpage ori")
            {
                ApplicationArea = All;
                SubPageLink = "Playbook Code" = field(Code);
                Caption = 'Steps', Comment = 'is-IS=Skref';
            }
            part(Conditions; "Playbook Cond. Subpage ori")
            {
                ApplicationArea = All;
                Provider = Steps;
                SubPageLink = "Playbook Code" = field("Playbook Code"), "Step No." = field("Step No."), "Step Exists" = const(true);
                Caption = 'Step Conditions', Comment = 'is-IS=Skilyrði skrefa';
            }
            part(Transforms; "Playbook Transforms ori")
            {
                ApplicationArea = All;
                Provider = Steps;
                SubPageLink = "Playbook Code" = field("Playbook Code"), "Step No." = field("Step No."), "Step Exists" = const(true);
                Caption = 'Transform Fields', Comment = 'is-IS=Reitaumbreytingar';
            }
            group(Schedule)
            {
                Caption = 'Schedule', Comment = 'is-IS=Tímaáætlun';

                field(Scheduled; Rec.Scheduled)
                {
                    ApplicationArea = All;
                    ToolTip = 'Indicates whether this playbook has an active Orchestrator Entry.', Comment = 'is-IS=Gefur til kynna hvort keðjan hafi virka vinnsluraðarstjórafærslu.';
                }
            }
            group(InitialRequest)
            {
                Caption = 'Initial Request', Comment = 'is-IS=Upphafsbeiðni';

                field(InitialRequestTemplate; InitialRequestText)
                {
                    ApplicationArea = All;
                    Caption = 'Initial Request JSON', Comment = 'is-IS=Upphafsbeiðni JSON';
                    ToolTip = 'JSON payload passed to the first step when no runtime initialRequest is provided.', Comment = 'is-IS=JSON-gagnahluti sem sendur er í fyrsta skref þegar engin keyrslubeiðni er gefin.';
                    MultiLine = true;

                    trigger OnValidate()
                    begin
                        Rec.SetInitialRequestTemplate(InitialRequestText);
                        Rec.Modify(true);
                    end;
                }
            }
        }
        area(FactBoxes)
        {
            part(StepTemplate; "Playbook Step Template FB ori")
            {
                ApplicationArea = All;
                Provider = Steps;
                SubPageLink = "Playbook Code" = field("Playbook Code"), "Step No." = field("Step No.");
                Caption = 'Request Template', Comment = 'is-IS=Sniðmát beiðni';
            }
            part(LastRunFB; "Playbook Last Run FB ori")
            {
                ApplicationArea = All;
                SubPageLink = ID = field("Last Run Instance ID");
                Caption = 'Last Execution', Comment = 'is-IS=Síðasta keyrsla';
            }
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
            action(VerifyPlaybook)
            {
                Caption = 'Verify', Comment = 'is-IS=Sannreyna';
                ApplicationArea = All;
                Image = Check;
                ToolTip = 'Check this playbook and show what needs fixing, including saved rows whose step is missing.', Comment = 'is-IS=Athuga þessa keðju og sýna hvað þarf að laga, þar á meðal vistaðar línur sem vantar skref.';

                trigger OnAction()
                begin
                    ShowVerificationFindings();
                end;
            }
            action(RemoveOrphanedRows)
            {
                Caption = 'Remove orphaned rows', Comment = 'is-IS=Fjarlægja munaðarlausar línur';
                ApplicationArea = All;
                Image = Delete;
                ToolTip = 'Remove saved conditions and field transforms whose step is missing. Execution history is kept.', Comment = 'is-IS=Fjarlægja vistuð skilyrði og reitaumbreytingar sem vantar skref. Keyrslusaga er varðveitt.';
                AccessByPermission = tabledata "Playbook Condition ori" = D;

                trigger OnAction()
                begin
                    RemoveOrphansWithConfirmation();
                end;
            }
            action(RunNow)
            {
                Caption = 'Run Now', Comment = 'is-IS=Keyra núna';
                ApplicationArea = All;
                ToolTip = 'Execute the playbook immediately in the foreground.', Comment = 'is-IS=Keyra keðjuna strax í forgrunni.';
                Image = Start;

                trigger OnAction()
                var
                    Runner: Codeunit "Playbook Runner ori";
                    InitialRequest: BigText;
                    FinalResponse: BigText;
                    InstanceId: Guid;
                    InitialRequestText: Text;
                begin
                    InitialRequestText := Rec.GetInitialRequestTemplate();
                    if InitialRequestText <> '' then
                        InitialRequest.AddText(InitialRequestText);

                    Runner.Run(Rec.Code, InitialRequest, FinalResponse, InstanceId);

                    Rec.Get(Rec.Code);
                    CurrPage.Update(false);

                    // The header follows the newest started run, which may not be this one: report this run.
                    case GetInstanceStatus(InstanceId) of
                        "Playbook Inst. Status ori"::Waiting:
                            Message(RunWaitingMsg, Rec.Code);
                        "Playbook Inst. Status ori"::"Waiting for Confirmation":
                            Message(RunConfirmationMsg, Rec.Code);
                        else
                            Message(RunCompletedMsg, Rec.Code, GetInstanceStatus(InstanceId));
                    end;
                end;
            }
            action(ScheduleAction)
            {
                Caption = 'Schedule', Comment = 'is-IS=Tímasetja';
                ApplicationArea = All;
                ToolTip = 'Create an Orchestrator Entry to run this playbook on a recurring schedule.', Comment = 'is-IS=Búa til vinnsluraðarstjórafærslu til að keyra þessa keðju reglulega.';
                Image = Timesheet;
                Enabled = not Rec.Scheduled;

                trigger OnAction()
                var
                    Wizard: Page "Schedule Playbook ori";
                begin
                    Wizard.SetPlaybook(Rec);
                    if Wizard.RunModal() = Action::OK then begin
                        CurrPage.Update(false);
                        Message(ScheduledMsg, Rec.Code);
                    end;
                end;
            }
            action(OpenOrchestratorEntry)
            {
                Caption = 'Orchestrator Entry', Comment = 'is-IS=Vinnsluraðarstjórafærsla';
                ApplicationArea = All;
                ToolTip = 'Open the linked Orchestrator Entry to manage the schedule.', Comment = 'is-IS=Opna tengda vinnsluraðarstjórafærslu til að stjórna áætlun.';
                Image = SetupList;
                Enabled = Rec.Scheduled;

                trigger OnAction()
                var
                    Entry: Record "Scheduled Entry ori";
                begin
                    Entry.Get(Rec."Orchestrator Entry ID");
                    Page.Run(Page::"Scheduled Entry Card ori", Entry);
                end;
            }
        }
        area(Navigation)
        {
            action(Instances)
            {
                Caption = 'Execution Log', Comment = 'is-IS=Keyrsluskrá';
                ApplicationArea = All;
                ToolTip = 'View execution history for this playbook.', Comment = 'is-IS=Skoða keyrsluskrá fyrir þessa keðju.';
                Image = Log;
                RunObject = page "Playbook Instances ori";
                RunPageLink = "Playbook Code" = field(Code);
            }
            action(PlaybookEvents)
            {
                ApplicationArea = All;
                Caption = 'Playbook Events', Comment = 'is-IS=Keðjuatburðir';
                Image = Workflow;
                RunObject = page "Playbook Events ori";
                AccessByPermission = page "Playbook Events ori" = X;
                ToolTip = 'View and set up the events that start a playbook.', Comment = 'is-IS=Skoða og setja upp atburðina sem ræsa keðju.';
                RunPageLink = "Playbook Code" = field(Code);
                // Without a code the link would open the lines of no playbook.
                Enabled = Rec.Code <> '';
            }
        }
        area(Promoted)
        {
            group(Category_Process)
            {
                Caption = 'Process', Comment = 'is-IS=Vinna';

                actionref(VerifyPlaybook_Promoted; VerifyPlaybook) { }
                actionref(RemoveOrphanedRows_Promoted; RemoveOrphanedRows) { }
                actionref(RunNow_Promoted; RunNow) { }
                actionref(Schedule_Promoted; ScheduleAction) { }
                actionref(OpenEntry_Promoted; OpenOrchestratorEntry) { }
                actionref(PlaybookEvents_Promoted; PlaybookEvents) { }
            }
            group(Category_Report)
            {
                Caption = 'History', Comment = 'is-IS=Saga';

                actionref(Instances_Promoted; Instances) { }
            }
        }
    }

    var
        NoFindingsMsg: Label 'No problems found.', Comment = 'is-IS=Engin vandamál fundust.';
        RemoveOrphansQst: Label 'Remove all saved conditions and field transforms whose step is missing from this playbook?', Comment = 'is-IS=Fjarlægja öll vistuð skilyrði og reitaumbreytingar sem vantar skref í þessari keðju?';
        InitialRequestText: Text;
        ChatFactBoxVisible: Boolean;
        RunWaitingMsg: Label 'Playbook %1 is waiting for its next attempt and continues in the background. Follow or stop it in the execution log.', Comment = '%1 = playbook code, is-IS=Keðja %1 bíður eftir næstu tilraun og heldur áfram í bakgrunni. Fylgstu með henni eða stöðvaðu hana í keyrsluskránni.';
        RunConfirmationMsg: Label 'Playbook %1 is waiting for an answer in the execution log. Confirm or reject the prepared data there.', Comment = '%1 = playbook code, is-IS=Keðja %1 bíður eftir svari í keyrsluskránni. Staðfestu eða hafnaðu tilbúnum gögnum þar.';
        RunCompletedMsg: Label 'Playbook %1 completed with status: %2.', Comment = '%1 = playbook code, %2 = status, is-IS=Keðja %1 lauk með stöðu: %2.';
        ScheduledMsg: Label 'Playbook %1 has been scheduled.', Comment = '%1 = playbook code, is-IS=Keðja %1 hefur verið tímasett.';
        ChatContextTok: Label '%1 %2', Locked = true;

    /// <summary>Displays the existing Verify findings as business guidance in the card's current language.</summary>
    local procedure ShowVerificationFindings()
    var
        Verify: Codeunit "Playbook Verify ori";
        Findings: JsonArray;
        Finding: JsonToken;
        Value: JsonToken;
        Lines: TextBuilder;
    begin
        CurrPage.SaveRecord();
        Verify.GetFindings(Rec.Code, Findings);
        foreach Finding in Findings do begin
            if Finding.AsObject().Get('message', Value) then
                Lines.AppendLine(Value.AsValue().AsText());
            if Finding.AsObject().Get('nextStep', Value) then
                Lines.AppendLine(Value.AsValue().AsText());
        end;
        if Findings.Count() = 0 then
            Message(NoFindingsMsg)
        else
            Message('%1', Lines.ToText());
    end;

    /// <summary>Confirms removal of saved rows without a step and refreshes the visible card.</summary>
    local procedure RemoveOrphansWithConfirmation()
    var
        Integrity: Codeunit "Playbook Integrity ori";
        ConfirmManagement: Codeunit "Confirm Management";
    begin
        if not ConfirmManagement.GetResponseOrDefault(RemoveOrphansQst, false) then
            exit;
        Integrity.RemoveOrphans(Rec.Code);
        CurrPage.Update(false);
    end;

    trigger OnOpenPage()
    var
        BifrostChatMgt: Codeunit "Bifrost Chat Mgt ori";
    begin
        ChatFactBoxVisible := BifrostChatMgt.ShowBifrostChat();
    end;

    trigger OnAfterGetCurrRecord()
    begin
        InitialRequestText := Rec.GetInitialRequestTemplate();
        ApplyChatRecordContext();
    end;

    local procedure ApplyChatRecordContext()
    var
        CaptionText: Text;
    begin
        if not ChatFactBoxVisible then
            exit;
        if Rec.Code = '' then
            exit;
        if Rec.Description = '' then
            CaptionText := Rec.Code
        else
            CaptionText := StrSubstNo(ChatContextTok, Rec.Code, Rec.Description);
        CurrPage.BifrostChat.Page.SetRecordContext(Database::"Playbook ori", Rec.SystemId, CaptionText);
        OnChatRecordContextApplied(Database::"Playbook ori", Rec.SystemId, CaptionText);
    end;

    /// <summary>
    /// Raised after the card passes the current playbook to the chat FactBox.
    /// Test code reads the arguments; the FactBox does not expose them.
    /// </summary>
    [IntegrationEvent(false, false)]
    internal procedure OnChatRecordContextApplied(TableId: Integer; RecordSystemId: Guid; DataCaption: Text)
    begin
    end;

    local procedure GetInstanceStatus(InstanceId: Guid): Enum "Playbook Inst. Status ori"
    var
        Instance: Record "Playbook Instance ori";
    begin
        Instance.SetLoadFields(Status);
        if Instance.Get(InstanceId) then
            exit(Instance.Status);
        exit("Playbook Inst. Status ori"::Failed);
    end;
}
