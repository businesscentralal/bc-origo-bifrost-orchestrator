namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

enumextension 10035508 "Playbook BC Events ori" extends "Bifrost Event Type ori"
{
    value(10035540; SalesInvoicePosted)
    {
        Caption = 'Sales Invoice Posted', Comment = 'is-IS=Sölureikningur bókaður';
        Implementation = "Bifrost Event ori" = "PB Evt Sales Inv ori";
    }
    value(10035541; SalesCreditMemoPosted)
    {
        Caption = 'Sales Credit Memo Posted', Comment = 'is-IS=Sölukreditreikningur bókaður';
        Implementation = "Bifrost Event ori" = "PB Evt Sales CrMemo ori";
    }
    value(10035542; SalesShipmentPosted)
    {
        Caption = 'Sales Shipment Posted', Comment = 'is-IS=Söluafhending bókuð';
        Implementation = "Bifrost Event ori" = "PB Evt Sales Shpt ori";
    }
    value(10035543; SalesReturnReceiptPosted)
    {
        Caption = 'Sales Return Receipt Posted', Comment = 'is-IS=Móttaka söluskila bókuð';
        Implementation = "Bifrost Event ori" = "PB Evt Return Rcpt ori";
    }
    value(10035544; PurchaseInvoicePosted)
    {
        Caption = 'Purchase Invoice Posted', Comment = 'is-IS=Innkaupareikningur bókaður';
        Implementation = "Bifrost Event ori" = "PB Evt Purch Inv ori";
    }
    value(10035545; PurchaseCreditMemoPosted)
    {
        Caption = 'Purchase Credit Memo Posted', Comment = 'is-IS=Innkaupakreditreikningur bókaður';
        Implementation = "Bifrost Event ori" = "PB Evt Purch CrMemo ori";
    }
    value(10035546; PurchaseReceiptPosted)
    {
        Caption = 'Purchase Receipt Posted', Comment = 'is-IS=Innkaupamóttaka bókuð';
        Implementation = "Bifrost Event ori" = "PB Evt Purch Rcpt ori";
    }
    value(10035547; PurchaseReturnShipmentPosted)
    {
        Caption = 'Purchase Return Shipment Posted', Comment = 'is-IS=Afhending innkaupaskila bókuð';
        Implementation = "Bifrost Event ori" = "PB Evt Return Shpt ori";
    }
    value(10035548; SalesDocumentReleased)
    {
        Caption = 'Sales Document Released', Comment = 'is-IS=Söluskjal gefið út';
        Implementation = "Bifrost Event ori" = "PB Evt Sales Released ori";
    }
    value(10035549; SalesDocumentReopened)
    {
        Caption = 'Sales Document Reopened', Comment = 'is-IS=Söluskjal enduropnað';
        Implementation = "Bifrost Event ori" = "PB Evt Sales Reopened ori";
    }
    value(10035550; PurchaseDocumentReleased)
    {
        Caption = 'Purchase Document Released', Comment = 'is-IS=Innkaupaskjal gefið út';
        Implementation = "Bifrost Event ori" = "PB Evt Purch Released ori";
    }
    value(10035551; PurchaseDocumentReopened)
    {
        Caption = 'Purchase Document Reopened', Comment = 'is-IS=Innkaupaskjal enduropnað';
        Implementation = "Bifrost Event ori" = "PB Evt Purch Reopened ori";
    }
    value(10035552; ApprovalRequested)
    {
        Caption = 'Approval Requested', Comment = 'is-IS=Samþykktar óskað';
        Implementation = "Bifrost Event ori" = "PB Evt Appr Requested ori";
    }
    value(10035553; ApprovalApproved)
    {
        Caption = 'Approval Approved', Comment = 'is-IS=Samþykkt veitt';
        Implementation = "Bifrost Event ori" = "PB Evt Appr Approved ori";
    }
    value(10035554; ApprovalRejected)
    {
        Caption = 'Approval Rejected', Comment = 'is-IS=Samþykki hafnað';
        Implementation = "Bifrost Event ori" = "PB Evt Appr Rejected ori";
    }
}
