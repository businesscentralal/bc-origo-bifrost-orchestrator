namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

/// <summary>Opens playbooks (directly after Dashboards), Orchestrator setup and playbook events (Setup), the execution log (next to Request Log) and the table tools (Tools) from the Bifröst page, in the menu bar and under Related.</summary>
pageextension 10035538 "Overview Orchestrator ori" extends "Bifrost ori"
{
    layout
    {
        addafter(Cues)
        {
            part(PlaybookCues; "Playbook Cues ori")
            {
                ApplicationArea = All;
                AccessByPermission = tabledata "Playbook Instance ori" = R;
            }
        }
    }

    actions
    {
        addafter(BifrostSetup)
        {
            action(OrchestratorSetup)
            {
                ApplicationArea = All;
                Caption = 'Bifrost Orchestrator Setup', Comment = 'is-IS=Uppsetning Bifröst stjórnanda';
                Image = Setup;
                RunObject = page "Scheduler Setup ori";
                ToolTip = 'Configure Bifrost Orchestrator: job queue scheduling, playbooks and secrets.', Comment = 'is-IS=Stilla Bifröst stjórnandann: tímasetningu vinnsluraða, keðjur og leyndarmál.';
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
            group(Tools)
            {
                // hidden, moved to Foundation's Tools group and next to Request Log (#368); the control names stay for AppSource compatibility, remove later
                Visible = false;
                Caption = 'Tools', Comment = 'is-IS=Verkfæri';
                ToolTip = 'Open playbook and table data tools.', Comment = 'is-IS=Opna verkfæri fyrir keðjur og töflugögn.';
                Image = Tools;
                action(PlaybookInstances)
                {
                    // hidden, moved next to Request Log as PlaybookExecutionLog (#368)
                    Visible = false;
                    ApplicationArea = All;
                    Caption = 'Playbook Execution Log', Comment = 'is-IS=Keyrsluskrá keðju';
                    Image = Log;
                    RunObject = page "Playbook Instances ori";
                    AccessByPermission = page "Playbook Instances ori" = X;
                    ToolTip = 'View the execution log for playbook runs.', Comment = 'is-IS=Skoða keyrsluskrá keðjukeyrslna.';
                }
                action(TableData)
                {
                    // hidden, moved to Foundation's Tools group as TableDataTool (#368)
                    Visible = false;
                    ApplicationArea = All;
                    Caption = 'Table Data', Comment = 'is-IS=Töflugögn';
                    ToolTip = 'Open Table Data Management to view, filter and export tables, or edit and import with write access.', Comment = 'is-IS=Opna Vinna með töflugögn til að skoða, afmarka og flytja út töflur eða breyta og flytja inn með skrifheimildum.';
                    Image = Table;
                    RunObject = page "Table Data Management ori";
                    AccessByPermission = page "Table Data Management ori" = X;
                }
                action(TableDataWorksheet)
                {
                    // hidden, moved to Foundation's Tools group as TableDataWorksheetTool (#368)
                    Visible = false;
                    ApplicationArea = All;
                    Caption = 'Table Data Worksheet', Comment = 'is-IS=Vinnublað töflugagna';
                    ToolTip = 'Open the single-table worksheet to browse and edit records within your permissions.', Comment = 'is-IS=Opna vinnublað fyrir eina töflu til að skoða og breyta færslum innan heimilda þinna.';
                    Image = Worksheet;
                    RunObject = page "Table Data ori";
                    AccessByPermission = page "Table Data ori" = X;
                }
                action(CopyTablesMapping)
                {
                    // hidden, moved to Foundation's Tools group as CopyTablesMappingTool (#368)
                    Visible = false;
                    ApplicationArea = All;
                    Caption = 'Copy Tables Mapping', Comment = 'is-IS=Töfluafritun - vörpun';
                    ToolTip = 'Map source tables to destination tables and copy their data through the Bifrost write guards.', Comment = 'is-IS=Varpa upprunatöflum á viðtökutöflur og afrita gögn þeirra í gegnum skrifvarnir Bifrastar.';
                    Image = CopyFromTask;
                    RunObject = page "Copy Tables Mapping ori";
                    AccessByPermission = page "Copy Tables Mapping ori" = X;
                }
                action(CopyPlans)
                {
                    // hidden, inert: retired with Copy Plan (#286); kept for AppSource compatibility, remove with the Pending pages
                    Visible = false;
                    Enabled = false;
                    ApplicationArea = All;
                    Caption = 'Copy Plans', Comment = 'is-IS=Afritunaráætlanir';
                    ToolTip = 'View copy plans and configure table-to-table playbooks within your permissions.', Comment = 'is-IS=Skoða afritunaráætlanir og stilla keðjur til að afrita milli taflna innan heimilda þinna.';
                    Image = Copy;

                    trigger OnAction()
                    begin
                        // Retired with Copy Plan (#286). Hidden and disabled; exit keeps it inert and satisfies AA0194.
                        exit;
                    end;
                }
            }
        }
        addafter(BifrostDashboards)
        {
            action(Playbooks)
            {
                ApplicationArea = All;
                Caption = 'Bifrost Playbooks', Comment = 'is-IS=Bifröst keðjur';
                Image = Relationship;
                RunObject = page "Playbooks ori";
                AccessByPermission = page "Playbooks ori" = X;
                ToolTip = 'View and configure Bifrost message playbooks.', Comment = 'is-IS=Skoða og stilla keðjur Bifröst skilaboða.';
            }
        }
        addafter(RequestLog)
        {
            action(PlaybookExecutionLog)
            {
                ApplicationArea = All;
                Caption = 'Playbook Execution Log', Comment = 'is-IS=Keyrsluskrá keðju';
                Image = Log;
                RunObject = page "Playbook Instances ori";
                AccessByPermission = page "Playbook Instances ori" = X;
                ToolTip = 'View the execution log for playbook runs.', Comment = 'is-IS=Skoða keyrsluskrá keðjukeyrslna.';
            }
        }
        addlast(NavTools)
        {
            action(TableDataTool)
            {
                ApplicationArea = All;
                Caption = 'Table Data', Comment = 'is-IS=Töflugögn';
                ToolTip = 'Open Table Data Management to view, filter and export tables, or edit and import with write access.', Comment = 'is-IS=Opna Vinna með töflugögn til að skoða, afmarka og flytja út töflur eða breyta og flytja inn með skrifheimildum.';
                Image = Table;
                RunObject = page "Table Data Management ori";
                AccessByPermission = page "Table Data Management ori" = X;
            }
            action(TableDataWorksheetTool)
            {
                // hidden from the Bifröst page menus (#368); Table Data replaces it. It opens from Bifrost Playbooks > Related > Tools.
                Visible = false;
                ApplicationArea = All;
                Caption = 'Table Data Worksheet', Comment = 'is-IS=Vinnublað töflugagna';
                ToolTip = 'Open the single-table worksheet to browse and edit records within your permissions.', Comment = 'is-IS=Opna vinnublað fyrir eina töflu til að skoða og breyta færslum innan heimilda þinna.';
                Image = Worksheet;
                RunObject = page "Table Data ori";
                AccessByPermission = page "Table Data ori" = X;
            }
            action(CopyTablesMappingTool)
            {
                ApplicationArea = All;
                Caption = 'Copy Tables Mapping', Comment = 'is-IS=Töfluafritun - vörpun';
                ToolTip = 'Map source tables to destination tables and copy their data through the Bifrost write guards.', Comment = 'is-IS=Varpa upprunatöflum á viðtökutöflur og afrita gögn þeirra í gegnum skrifvarnir Bifrastar.';
                Image = CopyFromTask;
                RunObject = page "Copy Tables Mapping ori";
                AccessByPermission = page "Copy Tables Mapping ori" = X;
            }
        }
        addlast(Category_Setup)
        {
            actionref(OrchestratorSetup_Promoted; OrchestratorSetup)
            {
            }
            actionref(PlaybookEvents_Promoted; PlaybookEvents)
            {
            }
        }
        addafter(BifrostDashboards_Promoted)
        {
            actionref(Playbooks_Promoted; Playbooks)
            {
            }
        }
        addlast(Category_Messages)
        {
            actionref(PlaybookExecutionLog_Promoted; PlaybookExecutionLog)
            {
            }
        }
        addlast(Category_Tools)
        {
            actionref(TableData_Promoted; TableDataTool)
            {
            }
            actionref(TableDataWorksheet_Promoted; TableDataWorksheetTool)
            {
                Visible = false;
            }
            actionref(CopyTablesMapping_Promoted; CopyTablesMappingTool)
            {
            }
        }
    }
}
