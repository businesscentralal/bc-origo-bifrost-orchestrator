namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;

/// <summary>The events that check a sales or purchase document before it is released or posted (issue #463).</summary>
enumextension 10035105 "Doc. Check Event Type ori" extends "Bifrost Event Type ori"
{
    value(10035105; SalesDocumentBeforeRelease)
    {
        Caption = 'Sales Document: Before Release', Comment = 'is-IS=Söluskjal: fyrir útgáfu';
        Implementation = "Bifrost Event ori" = "Sales Doc. Check Event ori";
    }
    value(10035106; SalesDocumentBeforePosting)
    {
        Caption = 'Sales Document: Before Posting', Comment = 'is-IS=Söluskjal: fyrir bókun';
        Implementation = "Bifrost Event ori" = "Sales Doc. Check Event ori";
    }
    value(10035107; PurchaseDocumentBeforeRelease)
    {
        Caption = 'Purchase Document: Before Release', Comment = 'is-IS=Innkaupaskjal: fyrir útgáfu';
        Implementation = "Bifrost Event ori" = "Purch. Doc. Check Event ori";
    }
    value(10035108; PurchaseDocumentBeforePosting)
    {
        Caption = 'Purchase Document: Before Posting', Comment = 'is-IS=Innkaupaskjal: fyrir bókun';
        Implementation = "Bifrost Event ori" = "Purch. Doc. Check Event ori";
    }
}
