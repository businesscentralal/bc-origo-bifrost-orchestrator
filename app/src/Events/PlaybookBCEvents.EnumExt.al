namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

enumextension 10035508 "Playbook BC Events ori" extends "Bifrost Event Type ori"
{
    value(10035501; SalesInvoicePosted)
    {
        Caption = 'Sales Invoice Posted', Comment = 'is-IS=Sölureikningur bókaður';
        Implementation = "Bifrost Event ori" = "PB Evt Sales Inv ori";
    }
    value(10035502; SalesCreditMemoPosted)
    {
        Caption = 'Sales Credit Memo Posted', Comment = 'is-IS=Sölukreditreikningur bókaður';
        Implementation = "Bifrost Event ori" = "PB Evt Sales CrMemo ori";
    }
    value(10035503; SalesShipmentPosted)
    {
        Caption = 'Sales Shipment Posted', Comment = 'is-IS=Söluafhending bókuð';
        Implementation = "Bifrost Event ori" = "PB Evt Sales Shpt ori";
    }
    value(10035504; SalesReturnReceiptPosted)
    {
        Caption = 'Sales Return Receipt Posted', Comment = 'is-IS=Móttaka söluskila bókuð';
        Implementation = "Bifrost Event ori" = "PB Evt Return Rcpt ori";
    }
    value(10035505; PurchaseInvoicePosted)
    {
        Caption = 'Purchase Invoice Posted', Comment = 'is-IS=Innkaupareikningur bókaður';
        Implementation = "Bifrost Event ori" = "PB Evt Purch Inv ori";
    }
    value(10035506; PurchaseCreditMemoPosted)
    {
        Caption = 'Purchase Credit Memo Posted', Comment = 'is-IS=Innkaupakreditreikningur bókaður';
        Implementation = "Bifrost Event ori" = "PB Evt Purch CrMemo ori";
    }
    value(10035507; PurchaseReceiptPosted)
    {
        Caption = 'Purchase Receipt Posted', Comment = 'is-IS=Innkaupamóttaka bókuð';
        Implementation = "Bifrost Event ori" = "PB Evt Purch Rcpt ori";
    }
    value(10035508; PurchaseReturnShipmentPosted)
    {
        Caption = 'Purchase Return Shipment Posted', Comment = 'is-IS=Afhending innkaupaskila bókuð';
        Implementation = "Bifrost Event ori" = "PB Evt Return Shpt ori";
    }
    value(10035509; SalesDocumentReleased)
    {
        Caption = 'Sales Document Released', Comment = 'is-IS=Söluskjal losað';
        Implementation = "Bifrost Event ori" = "PB Evt Sales Released ori";
    }
    value(10035510; SalesDocumentReopened)
    {
        Caption = 'Sales Document Reopened', Comment = 'is-IS=Söluskjal enduropnað';
        Implementation = "Bifrost Event ori" = "PB Evt Sales Reopened ori";
    }
    value(10035511; PurchaseDocumentReleased)
    {
        Caption = 'Purchase Document Released', Comment = 'is-IS=Innkaupaskjal losað';
        Implementation = "Bifrost Event ori" = "PB Evt Purch Released ori";
    }
    value(10035512; PurchaseDocumentReopened)
    {
        Caption = 'Purchase Document Reopened', Comment = 'is-IS=Innkaupaskjal enduropnað';
        Implementation = "Bifrost Event ori" = "PB Evt Purch Reopened ori";
    }
    value(10035513; ApprovalRequested)
    {
        Caption = 'Approval Requested', Comment = 'is-IS=Samþykktar óskað';
        Implementation = "Bifrost Event ori" = "PB Evt Appr Requested ori";
    }
    value(10035514; ApprovalApproved)
    {
        Caption = 'Approval Approved', Comment = 'is-IS=Samþykkt veitt';
        Implementation = "Bifrost Event ori" = "PB Evt Appr Approved ori";
    }
    value(10035515; ApprovalRejected)
    {
        Caption = 'Approval Rejected', Comment = 'is-IS=Samþykki hafnað';
        Implementation = "Bifrost Event ori" = "PB Evt Appr Rejected ori";
    }
}
