namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;
using System.Environment;
using System.Threading;
using System.Utilities;

/// <summary>
/// Setup page of the Bifrost Orchestrator application. The Apps action on the Bifröst Setup page opens
/// it, and it carries everything the administrator needs: the job queue orchestrator configuration,
/// the Telegram bot token, and navigation to playbooks, the playbook execution
/// log and the Bifröst secret list filtered to this application. The playbook list and the execution
/// log are also opened from the Navigate area of the Bifröst Setup page.
/// </summary>
page 10035536 "Scheduler Setup ori"
{
    Extensible = false;
    AdditionalSearchTerms = 'Manage Job Queues,Job Queue Management,Job Queue Restarted,Job Queue Notification';
    ApplicationArea = All;
    Caption = 'Bifrost Orchestrator Setup', Comment = 'is-IS=Uppsetning Bifröst stjórnanda';
    ContextSensitiveHelpPage = 'orchestrator-setup';
    DeleteAllowed = false;
    InsertAllowed = false;
    PageType = Card;
    SourceTable = "Scheduler Setup ori";
    UsageCategory = None;

    layout
    {
        area(Content)
        {
            group(General)
            {
                Caption = 'General', Comment = 'is-IS=Almennt';
                field("Job Queue Category Code"; Rec."Job Queue Category Code")
                {
                    ApplicationArea = All;
                    ShowMandatory = true;
                    ToolTip = 'Specifies the value of the Job Queue Category Code field.', Comment = 'is-IS=Tilgreinir gildi reitsins Flokkunarkóði vinnsluraða.';
                }
                field("Log Job Queue Activity"; Rec."Log Job Queue Activity")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the value of the Log Job Queue Activity field.', Comment = 'is-IS=Tilgreinir gildi reitsins Skrá verkvirkni vinnsluraða.';
                }
                field("Job Queue User ID"; Rec."Job Queue User ID")
                {
                    ApplicationArea = All;
                    Enabled = JobQueueUserEnabled;
                    ToolTip = 'Specifies the User ID that will own the management job queue entry. This user must have permission to run the job queue entries. If no user is specified, the current user will be used.', Comment = 'is-IS=Tilgreinir notendaauðkenni sem á stjórnunarvinnsluraðafærsluna. Þessi notandi verður að hafa heimildir til að keyra vinnsluraðafærslurnar. Ef enginn notandi er tilgreindur er núverandi notandi notaður.';
                    Visible = JobQueueUserEnabled;
                }
                field(JobQueueStatusField; JobQueueStatus)
                {
                    ApplicationArea = Intercompany;
                    Caption = 'Job Queue Orchestrator Status', Comment = 'is-IS=Staða vinnsluraðara';
                    Editable = false;
                    QuickEntry = false;
                    StyleExpr = JobQueueStyleExpr;
                    ToolTip = 'Specifies the job queue status that is required for Job Queue Orchestrator', Comment = 'is-IS=Tilgreinir staðu vinnsluraða sem er nauðsynleg fyrir vinnsluraðara';
                    trigger OnDrillDown()
                    begin
                        JobQueueManagement.ShowJobQueueEntry(Rec);
                        JobQueueManagement.GetJobQueueStatus(JobQueueStatus, JobQueueStyleExpr);
                    end;
                }
                field("Atomic Max Rows"; Rec."Atomic Max Rows")
                {
                    ApplicationArea = All;
                }
                field("Emit Telemetry"; Rec."Emit Telemetry")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies if Telemetry is emitted for every execution.', Comment = 'is-IS=Tilgreinir hvort fjarmælingar eru sendar á hverri keyrslu.';
                }
            }
            group(TelegramGroup)
            {
                Caption = 'Telegram', Comment = 'is-IS=Telegram';
                field(TelegramBotTokenStatusField; TelegramBotTokenStatus)
                {
                    ApplicationArea = All;
                    Caption = 'Telegram Bot Token', Comment = 'is-IS=Telegram-vélmennislykill';
                    Editable = false;
                    StyleExpr = TelegramBotTokenStyleExpr;
                    ToolTip = 'Specifies whether the Telegram Bot API token used to send notifications has been entered. Use Set Telegram Bot Token to enter it.', Comment = 'is-IS=Tilgreinir hvort Telegram-vélmennislykill sem notaður er til að senda tilkynningar hafi verið skráður. Notaðu Skrá Telegram-vélmennislykil til að skrá hann.';
                }
            }
            part("Job Queues"; "Sched. Entry Subform ori")
            {
                ApplicationArea = All;
            }
        }
    }
    actions
    {
        area(Navigation)
        {
            action(Playbooks)
            {
                ApplicationArea = All;
                Caption = 'Bifrost Playbooks', Comment = 'is-IS=Bifröst keðjur';
                Image = Relationship;
                RunObject = page "Playbooks ori";
                ToolTip = 'View and configure Bifrost message playbooks.', Comment = 'is-IS=Skoða og stilla keðjur Bifröst skilaboða.';
            }
            action(PlaybookEvents)
            {
                ApplicationArea = All;
                Caption = 'Playbook Events', Comment = 'is-IS=Keðjuatburðir';
                Image = Workflow;
                RunObject = page "Playbook Events ori";
                AccessByPermission = page "Playbook Events ori" = X;
                ToolTip = 'View and set up the events that start a playbook.', Comment = 'is-IS=Skoða og setja upp atburðina sem ræsa keðju.';
            }
            action(PlaybookInstances)
            {
                ApplicationArea = All;
                Caption = 'Playbook Execution Log', Comment = 'is-IS=Keyrsluskrá keðju';
                Image = Log;
                RunObject = page "Playbook Instances ori";
                ToolTip = 'View the execution log for playbook runs.', Comment = 'is-IS=Skoða keyrsluskrá keðjukeyrslna.';
            }
            action(AppSecrets)
            {
                ApplicationArea = All;
                Caption = 'App Secrets', Comment = 'is-IS=Leyndarmál forrits';
                Image = EncryptionKeys;
                ToolTip = 'Show the secrets Bifrost Orchestrator needs and whether a value has been entered for each of them.', Comment = 'is-IS=Sýna leyndarmálin sem Bifröst stjórnandinn þarf og hvort gildi hafi verið skráð fyrir hvert þeirra.';

                trigger OnAction()
                var
                    AppSecretsPage: Page "App Secrets ori";
                begin
                    AppSecretsPage.SetAppFilter(Secrets.GetAppId());
                    AppSecretsPage.Run();
                end;
            }
            action(JobQueueEntries)
            {
                ApplicationArea = Basic, Suite;
                Caption = 'Job Queue Entries', Comment = 'is-IS=Vinnsluraðafærslur';
                Image = TaskList;
                RunObject = page "Job Queue Entries";
                ToolTip = 'See the job queue entries.', Comment = 'is-IS=Sjá vinnsluraðafærslurnar.';
            }
            action(RecurringTemplates)
            {
                ApplicationArea = All;
                Caption = 'Recurring Templates', Comment = 'is-IS=Endurtekningarsniðmát';
                Image = Template;
                RunObject = page "Recurring Templates ori";
                ToolTip = 'Manage recurring schedule templates for job queue entries.', Comment = 'is-IS=Stjórna endurtekningarsniðmátum fyrir vinnsluraðafærslur.';
            }
        }
        area(Processing)
        {
            action(RestartJobQueue)
            {
                ApplicationArea = All;
                Caption = 'Restart Job Queue', Comment = 'is-IS=Endurræsa vinnsluröð';
                Image = ResetStatus;
                ToolTip = 'Restart the management job queue.', Comment = 'is-IS=Endurræsa stjórnunarvinnsluröðina.';
                trigger OnAction()
                begin
                    Rec.RestartManagementJobQueue();
                end;
            }
            action(SetTelegramBotToken)
            {
                ApplicationArea = All;
                Caption = 'Set Telegram Bot Token', Comment = 'is-IS=Skrá Telegram-vélmennislykil';
                Image = EncryptionKeys;
                ToolTip = 'Enter the Telegram Bot API token. The value is stored in the Bifrost secret store and is never shown again.', Comment = 'is-IS=Skrá Telegram-vélmennislykil. Gildið er geymt í leyndarmálageymslu Bifröst og er aldrei sýnt aftur.';

                trigger OnAction()
                begin
                    CurrPage.SaveRecord();
                    Commit();
                    if Secrets.SetTelegramBotTokenFromDialog() then
                        RefreshSecretStatus();
                end;
            }
            action(ClearTelegramBotToken)
            {
                ApplicationArea = All;
                Caption = 'Clear Telegram Bot Token', Comment = 'is-IS=Hreinsa Telegram-vélmennislykil';
                Image = ClearLog;
                ToolTip = 'Remove the stored Telegram Bot API token.', Comment = 'is-IS=Fjarlægja geymdan Telegram-vélmennislykil.';

                trigger OnAction()
                var
                    ConfirmManagement: Codeunit "Confirm Management";
                begin
                    if not ConfirmManagement.GetResponseOrDefault(ConfirmClearBotTokenQst, false) then
                        exit;
                    Secrets.ClearTelegramBotToken();
                    RefreshSecretStatus();
                end;
            }
            action(SetupWizard)
            {
                ApplicationArea = All;
                Caption = 'Setup Wizard', Comment = 'is-IS=Uppsetningarleiðsögn';
                ToolTip = 'Opens the Bifrost setup wizard, which enables HTTP client requests for all Bifrost apps and walks through the credentials of every app.', Comment = 'is-IS=Opnar uppsetningarleiðsögn Bifröst, sem virkjar HTTP biðlarabeiðnir fyrir öll Bifröst forrit og fer yfir auðkenni hvers forrits.';
                Image = Setup;
                RunObject = page "Setup Wizard ori";
            }
        }
        area(Promoted)
        {
            group(Category_Process)
            {
                Caption = 'Process', Comment = 'is-IS=Vinna';

                actionref(RestartJobQueue_Promoted; RestartJobQueue) { }
                actionref(SetTelegramBotToken_Promoted; SetTelegramBotToken) { }
            }
            group(Category_Category4)
            {
                Caption = 'Setup', Comment = 'is-IS=Uppsetning';

                actionref(AppSecrets_Promoted; AppSecrets) { }
                actionref(SetupWizard_Promoted; SetupWizard) { }
                actionref(RecurringTemplates_Promoted; RecurringTemplates) { }
            }
            group(Category_Category5)
            {
                Caption = 'Playbooks', Comment = 'is-IS=Keðjur';

                actionref(Playbooks_Promoted; Playbooks) { }
                actionref(PlaybookEvents_Promoted; PlaybookEvents) { }
                actionref(PlaybookInstances_Promoted; PlaybookInstances) { }
            }
        }
    }

    var
        EnvironmentMgt: Codeunit "Environment Information";
        JobQueueManagement: Codeunit "Scheduler Mgt ori";
        Secrets: Codeunit "Secrets ori";
        JobQueueUserEnabled: Boolean;
        JobQueueStatus: Text;
        JobQueueStyleExpr: Text;
        TelegramBotTokenStatus: Text;
        TelegramBotTokenStyleExpr: Text;
        AttentionStyleTok: Label 'Unfavorable', Locked = true;
        ConfirmClearBotTokenQst: Label 'Remove the stored Telegram Bot Token?', Comment = 'is-IS=Fjarlægja geymdan Telegram-vélmennislykil?';
        FavorableStyleTok: Label 'Favorable', Locked = true;
        NotSetLbl: Label 'Not set', Comment = 'is-IS=Ekki skráð';
        SetLbl: Label 'Set', Comment = 'is-IS=Skráð';

    trigger OnInit()
    begin
        JobQueueUserEnabled := EnvironmentMgt.IsOnPrem();
    end;

    trigger OnOpenPage()
    begin
        Rec.OnOpenEmptyRec();
        Secrets.RegisterAll();
        // End the write transaction from Insert/Register so later Set*FromDialog can RunModal.
        Commit();
    end;

    trigger OnAfterGetCurrRecord()
    begin
        JobQueueManagement.GetJobQueueStatus(JobQueueStatus, JobQueueStyleExpr);
        RefreshSecretStatus();
    end;

    local procedure RefreshSecretStatus()
    begin
        if Secrets.IsTelegramBotTokenSet() then begin
            TelegramBotTokenStatus := SetLbl;
            TelegramBotTokenStyleExpr := FavorableStyleTok;
            exit;
        end;
        TelegramBotTokenStatus := NotSetLbl;
        TelegramBotTokenStyleExpr := AttentionStyleTok;
    end;
}
