namespace Origo.Bifrost.Orchestrator;

enum 10035486 "Playbook Sent Document ori"
{
    Extensible = false;

    value(0; None)
    {
        Caption = ' ', Locked = true;
    }
    value(1; SalesQuote)
    {
        Caption = 'Sales Quote', Comment = 'is-IS=Sölutilboð';
    }
    value(2; SalesOrder)
    {
        Caption = 'Order Confirmation', Comment = 'is-IS=Pöntunarstaðfesting';
    }
    value(3; SalesInvoice)
    {
        Caption = 'Posted Sales Invoice', Comment = 'is-IS=Bókaður sölureikningur';
    }
    value(4; SalesCreditMemo)
    {
        Caption = 'Posted Sales Credit Memo', Comment = 'is-IS=Bókaður sölukreditreikningur';
    }
    value(5; SalesShipment)
    {
        Caption = 'Posted Sales Shipment', Comment = 'is-IS=Bókuð söluafhending';
    }
    value(6; PurchaseOrder)
    {
        Caption = 'Purchase Order', Comment = 'is-IS=Innkaupapöntun';
    }
}
