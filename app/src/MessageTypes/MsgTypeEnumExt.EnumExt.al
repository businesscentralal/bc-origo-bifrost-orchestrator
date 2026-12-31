/// <summary>
/// Registers all Bifrost Orchestrator message types and maps each to its
/// implementing "Msg Interface ori" codeunit.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;
enumextension 10035536 "MsgType.EnumExt ori" extends "Message Type ori"
{
    value(10035537; "Orchestrator.Entry.Run")
    {
      Caption = 'Orchestrator.Entry.Run', Locked = true;
      Implementation = "Msg Interface ori" = "SE Run Msg ori", "Msg Discovery ori" = "SE Run Msg ori", "Msg Contract ori" = "SE Run Msg ori";
   }
    value(10035538; "Orchestrator.Entry.Restart")
    {
      Caption = 'Orchestrator.Entry.Restart', Locked = true;
      Implementation = "Msg Interface ori" = "SE Restart Msg ori", "Msg Discovery ori" = "SE Restart Msg ori", "Msg Contract ori" = "SE Restart Msg ori";
   }
    value(10035541; "Orchestrator.Status.Get")
    {
      Caption = 'Orchestrator.Status.Get', Locked = true;
      Implementation = "Msg Interface ori" = "Status Get Msg ori", "Msg Discovery ori" = "Status Get Msg ori", "Msg Contract ori" = "Status Get Msg ori";
   }
    value(10035542; "Orchestrator.Status.Restart")
    {
      Caption = 'Orchestrator.Status.Restart', Locked = true;
      Implementation = "Msg Interface ori" = "Status Restart Msg ori", "Msg Discovery ori" = "Status Restart Msg ori", "Msg Contract ori" = "Status Restart Msg ori";
   }
    value(10035543; "Orchestrator.Status.RestartIfNeeded")
    {
      Caption = 'Orchestrator.Status.RestartIfNeeded', Locked = true;
      Implementation = "Msg Interface ori" = "Status RestartIf Msg ori", "Msg Discovery ori" = "Status RestartIf Msg ori", "Msg Contract ori" = "Status RestartIf Msg ori";
   }
    value(10035544; "Orchestrator.Playbook.Run")
    {
      Caption = 'Orchestrator.Playbook.Run', Locked = true;
      Implementation = "Msg Interface ori" = "Playbook Run Msg ori", "Msg Discovery ori" = "Playbook Run Msg ori", "Msg Contract ori" = "Playbook Run Msg ori";
   }
    value(10035548; "Orchestrator.JobQueueEntry.Restart")
    {
      Caption = 'Orchestrator.JobQueueEntry.Restart', Locked = true;
      Implementation = "Msg Interface ori" = "Entry Restart Msg ori", "Msg Discovery ori" = "Entry Restart Msg ori", "Msg Contract ori" = "Entry Restart Msg ori";
   }
    value(10035549; "Orchestrator.JobQueueEntry.RestartIfNeeded")
    {
      Caption = 'Orchestrator.JobQueueEntry.RestartIfNeeded', Locked = true;
      Implementation = "Msg Interface ori" = "Entry RestartIf Msg ori", "Msg Discovery ori" = "Entry RestartIf Msg ori", "Msg Contract ori" = "Entry RestartIf Msg ori";
   }
    value(10035551; "Help.Orchestrator.Get")
    {
      Caption = 'Help.Orchestrator.Get', Locked = true;
      Implementation = "Msg Interface ori" = "Help Get Impl ori", "Msg Discovery ori" = "Help Get Impl ori", "Msg Contract ori" = "Help Get Impl ori";
   }
    value(10035552; "Orchestrator.Playbook.Schedule")
    {
      Caption = 'Orchestrator.Playbook.Schedule', Locked = true;
      Implementation = "Msg Interface ori" = "Playbook Schedule Msg ori", "Msg Discovery ori" = "Playbook Schedule Msg ori", "Msg Contract ori" = "Playbook Schedule Msg ori";
   }
    value(10035576; "Orchestrator.Entry.Register")
    {
      Caption = 'Orchestrator.Entry.Register', Locked = true;
      Implementation = "Msg Interface ori" = "SE Register Msg ori", "Msg Discovery ori" = "SE Register Msg ori", "Msg Contract ori" = "SE Register Msg ori";
   }
    value(10035578; "Orchestrator.Entry.Schedule")
    {
      Caption = 'Orchestrator.Entry.Schedule', Locked = true;
      Implementation = "Msg Interface ori" = "SE Schedule Msg ori", "Msg Discovery ori" = "SE Schedule Msg ori", "Msg Contract ori" = "SE Schedule Msg ori";
   }
    value(10035582; "Orchestrator.Email.Send")
    {
      Caption = 'Orchestrator.Email.Send', Locked = true;
      Implementation = "Msg Interface ori" = "Email Send Msg ori", "Msg Discovery ori" = "Email Send Msg ori", "Msg Contract ori" = "Email Send Msg ori";
   }
    value(10035583; "Orchestrator.Playbook.Enqueue")
    {
      Caption = 'Orchestrator.Playbook.Enqueue', Locked = true;
      Implementation = "Msg Interface ori" = "Playbook Enqueue Msg ori", "Msg Discovery ori" = "Playbook Enqueue Msg ori", "Msg Contract ori" = "Playbook Enqueue Msg ori";
   }
    value(10035588; "Orchestrator.Telegram.Message")
    {
      Caption = 'Orchestrator.Telegram.Message', Locked = true;
      Implementation = "Msg Interface ori" = "Telegram Msg ori", "Msg Discovery ori" = "Telegram Msg ori", "Msg Contract ori" = "Telegram Msg ori";
   }
    value(10035590; "Orchestrator.Report.List")
    {
      Caption = 'Orchestrator.Report.List', Locked = true;
      Implementation = "Msg Interface ori" = "Report List Msg ori", "Msg Discovery ori" = "Report List Msg ori", "Msg Contract ori" = "Report List Msg ori";
   }
    value(10035591; "Orchestrator.Report.Get")
    {
      Caption = 'Orchestrator.Report.Get', Locked = true;
      Implementation = "Msg Interface ori" = "Report Get Msg ori", "Msg Discovery ori" = "Report Get Msg ori", "Msg Contract ori" = "Report Get Msg ori";
   }
    value(10035592; "Orchestrator.Report.SaveAs")
    {
      Caption = 'Orchestrator.Report.SaveAs', Locked = true;
      Implementation = "Msg Interface ori" = "Report SaveAs Msg ori", "Msg Discovery ori" = "Report SaveAs Msg ori", "Msg Contract ori" = "Report SaveAs Msg ori";
   }
    value(10035597; "Orchestrator.Report.Run")
    {
      Caption = 'Orchestrator.Report.Run', Locked = true;
      Implementation = "Msg Interface ori" = "Report Run Msg ori", "Msg Discovery ori" = "Report Run Msg ori", "Msg Contract ori" = "Report Run Msg ori";
   }
    value(10035596; "Orchestrator.Workspace.Preview")
    {
      Caption = 'Orchestrator.Workspace.Preview', Locked = true;
      Implementation = "Msg Interface ori" = "Workspace Preview Msg ori", "Msg Discovery ori" = "Workspace Preview Msg ori", "Msg Contract ori" = "Workspace Preview Msg ori";
   }
    value(10035599; "Orchestrator.ReportLayout.Set")
    {
      Caption = 'Orchestrator.ReportLayout.Set', Locked = true;
      Implementation = "Msg Interface ori" = "Report Layout Set Msg ori", "Msg Discovery ori" = "Report Layout Set Msg ori", "Msg Contract ori" = "Report Layout Set Msg ori";
   }
    value(10035612; "Orchestrator.ReportLayout.List")
    {
        Caption = 'Orchestrator.ReportLayout.List', Locked = true;
        Implementation = "Msg Interface ori" = "Report Layout List Msg ori", "Msg Discovery ori" = "Report Layout List Msg ori", "Msg Contract ori" = "Report Layout List Msg ori";
    }
    value(10035613; "Orchestrator.ReportLayout.Get")
    {
        Caption = 'Orchestrator.ReportLayout.Get', Locked = true;
        Implementation = "Msg Interface ori" = "Report Layout Get Msg ori", "Msg Discovery ori" = "Report Layout Get Msg ori", "Msg Contract ori" = "Report Layout Get Msg ori";
    }
    value(10035614; "Orchestrator.Playbook.Verify")
    {
        Caption = 'Orchestrator.Playbook.Verify', Locked = true;
        Implementation = "Msg Interface ori" = "Playbook Verify Msg ori", "Msg Discovery ori" = "Playbook Verify Msg ori", "Msg Contract ori" = "Playbook Verify Msg ori";
    }
    value(10035615; "Sales.OrderConfirmation.Pdf")
    {
        Caption = 'Sales.OrderConfirmation.Pdf', Locked = true;
        Implementation = "Msg Interface ori" = "Sales Order Conf Pdf Msg ori", "Msg Discovery ori" = "Sales Order Conf Pdf Msg ori", "Msg Contract ori" = "Sales Order Conf Pdf Msg ori";
    }
    value(10035625; "Purchase.Order.Pdf")
    {
        Caption = 'Purchase.Order.Pdf', Locked = true;
        Implementation = "Msg Interface ori" = "Purch Order Pdf Msg ori", "Msg Discovery ori" = "Purch Order Pdf Msg ori", "Msg Contract ori" = "Purch Order Pdf Msg ori";
    }
    value(10035632; "Purchase.Order.Send")
    {
        Caption = 'Purchase.Order.Send', Locked = true;
        Implementation = "Msg Interface ori" = "Purch Order Send Msg ori", "Msg Discovery ori" = "Purch Order Send Msg ori", "Msg Contract ori" = "Purch Order Send Msg ori";
    }
    value(10035633; "Sales.Quote.Send")
    {
        Caption = 'Sales.Quote.Send', Locked = true;
        Implementation = "Msg Interface ori" = "Sales Quote Send Msg ori", "Msg Discovery ori" = "Sales Quote Send Msg ori", "Msg Contract ori" = "Sales Quote Send Msg ori";
    }
    value(10035634; "Sales.OrderConfirmation.Send")
    {
        Caption = 'Sales.OrderConfirmation.Send', Locked = true;
        Implementation = "Msg Interface ori" = "Order Conf Send Msg ori", "Msg Discovery ori" = "Order Conf Send Msg ori", "Msg Contract ori" = "Order Conf Send Msg ori";
    }
    value(10035629; "Sales.Quote.Pdf")
    {
        Caption = 'Sales.Quote.Pdf', Locked = true;
        Implementation = "Msg Interface ori" = "Sales Quote Pdf Msg ori", "Msg Discovery ori" = "Sales Quote Pdf Msg ori", "Msg Contract ori" = "Sales Quote Pdf Msg ori";
    }
    value(10035569; "Orchestrator.CopyMapping.Preview")
    {
        Caption = 'Orchestrator.CopyMapping.Preview', Locked = true;
        Implementation = "Msg Interface ori" = "Copy Preview Msg ori", "Msg Discovery ori" = "Copy Preview Msg ori", "Msg Contract ori" = "Copy Preview Msg ori";
    }
    value(10035485; "Orchestrator.CopyMapping.Run")
    {
        Caption = 'Orchestrator.CopyMapping.Run', Locked = true;
        Implementation = "Msg Interface ori" = "Copy Run Msg ori", "Msg Discovery ori" = "Copy Run Msg ori", "Msg Contract ori" = "Copy Run Msg ori";
    }
    value(10035486; "Orchestrator.CopyMapping.Enqueue")
    {
        Caption = 'Orchestrator.CopyMapping.Enqueue', Locked = true;
        Implementation = "Msg Interface ori" = "Copy Enqueue Msg ori", "Msg Discovery ori" = "Copy Enqueue Msg ori", "Msg Contract ori" = "Copy Enqueue Msg ori";
    }
    value(10035487; "Orchestrator.CopyRun.Get")
    {
        Caption = 'Orchestrator.CopyRun.Get', Locked = true;
        Implementation = "Msg Interface ori" = "Copy Run Get Msg ori", "Msg Discovery ori" = "Copy Run Get Msg ori", "Msg Contract ori" = "Copy Run Get Msg ori";
    }
    value(10035112; "Orchestrator.Event.List")
    {
        Caption = 'Orchestrator.Event.List', Locked = true;
        Implementation = "Msg Interface ori" = "Event List Msg ori", "Msg Discovery ori" = "Event List Msg ori", "Msg Contract ori" = "Event List Msg ori";
    }
    value(10035113; "Orchestrator.EventSetup.Get")
    {
        Caption = 'Orchestrator.EventSetup.Get', Locked = true;
        Implementation = "Msg Interface ori" = "Event Setup Get Msg ori", "Msg Discovery ori" = "Event Setup Get Msg ori", "Msg Contract ori" = "Event Setup Get Msg ori";
    }
    value(10035114; "Orchestrator.EventSetup.Set")
    {
        Caption = 'Orchestrator.EventSetup.Set', Locked = true;
        Implementation = "Msg Interface ori" = "Event Setup Set Msg ori", "Msg Discovery ori" = "Event Setup Set Msg ori", "Msg Contract ori" = "Event Setup Set Msg ori";
    }
    value(10035115; "Orchestrator.Event.Preview")
    {
        Caption = 'Orchestrator.Event.Preview', Locked = true;
        Implementation = "Msg Interface ori" = "Event Preview Msg ori", "Msg Discovery ori" = "Event Preview Msg ori", "Msg Contract ori" = "Event Preview Msg ori";
    }
    value(10035119; "Orchestrator.Playbook.GetRun")
    {
        Caption = 'Orchestrator.Playbook.GetRun', Locked = true;
        Implementation = "Msg Interface ori" = "Playbook GetRun Msg ori", "Msg Discovery ori" = "Playbook GetRun Msg ori", "Msg Contract ori" = "Playbook GetRun Msg ori";
    }
    value(10035120; "Orchestrator.Playbook.Resume")
    {
        Caption = 'Orchestrator.Playbook.Resume', Locked = true;
        Implementation = "Msg Interface ori" = "Playbook Resume Msg ori", "Msg Discovery ori" = "Playbook Resume Msg ori", "Msg Contract ori" = "Playbook Resume Msg ori";
    }
    value(10035133; "Orchestrator.Playbook.UpdateRun")
    {
        Caption = 'Orchestrator.Playbook.UpdateRun', Locked = true;
        Implementation = "Msg Interface ori" = "Playbook UpdateRun Msg ori", "Msg Discovery ori" = "Playbook UpdateRun Msg ori", "Msg Contract ori" = "Playbook UpdateRun Msg ori";
    }
}
