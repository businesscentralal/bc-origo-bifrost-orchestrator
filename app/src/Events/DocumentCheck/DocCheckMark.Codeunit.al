namespace Origo.Bifrost.Orchestrator;

using Microsoft.Purchases.Document;
using Microsoft.Sales.Document;

/// <summary>
/// The only place that sets and reads the marks on a document that Business Central itself posts or releases (issue #463).
/// A mark is a filter in a filter group of its own, on the record variable that Business Central passes on. It always matches
/// the record itself, is never saved, is not kept in the session and disappears with the variable, so it cannot go stale.
/// </summary>
codeunit 10035105 "Doc. Check Mark ori"
{
    Access = Internal;
    InherentPermissions = X;
    InherentEntitlements = X;

    /// <summary>Marks the document that Business Central is about to post in order to cancel or correct a posted one.</summary>
    procedure SetCorrective(var SalesHeader: Record "Sales Header")
    begin
        Set(SalesHeader, CorrectiveGroup());
    end;

    procedure SetCorrective(var PurchaseHeader: Record "Purchase Header")
    begin
        Set(PurchaseHeader, CorrectiveGroup());
    end;

    /// <summary>Removes the mark and tells whether it was there.</summary>
    procedure TakeCorrective(var SalesHeader: Record "Sales Header"): Boolean
    begin
        exit(Take(SalesHeader, CorrectiveGroup()));
    end;

    procedure TakeCorrective(var PurchaseHeader: Record "Purchase Header"): Boolean
    begin
        exit(Take(PurchaseHeader, CorrectiveGroup()));
    end;

    /// <summary>Marks the document that the posting itself is about to release.</summary>
    procedure SetInPosting(var SalesHeader: Record "Sales Header")
    begin
        Set(SalesHeader, InPostingGroup());
    end;

    procedure SetInPosting(var PurchaseHeader: Record "Purchase Header")
    begin
        Set(PurchaseHeader, InPostingGroup());
    end;

    /// <summary>Removes the mark and tells whether it was there.</summary>
    procedure TakeInPosting(var SalesHeader: Record "Sales Header"): Boolean
    begin
        exit(Take(SalesHeader, InPostingGroup()));
    end;

    procedure TakeInPosting(var PurchaseHeader: Record "Purchase Header"): Boolean
    begin
        exit(Take(PurchaseHeader, InPostingGroup()));
    end;

    local procedure Set(var SalesHeader: Record "Sales Header"; MarkGroup: Integer)
    var
        CurrentGroup: Integer;
    begin
        CurrentGroup := SalesHeader.FilterGroup();
        SalesHeader.FilterGroup(MarkGroup);
        SalesHeader.SetRange(SystemId, SalesHeader.SystemId);
        SalesHeader.FilterGroup(CurrentGroup);
    end;

    local procedure Set(var PurchaseHeader: Record "Purchase Header"; MarkGroup: Integer)
    var
        CurrentGroup: Integer;
    begin
        CurrentGroup := PurchaseHeader.FilterGroup();
        PurchaseHeader.FilterGroup(MarkGroup);
        PurchaseHeader.SetRange(SystemId, PurchaseHeader.SystemId);
        PurchaseHeader.FilterGroup(CurrentGroup);
    end;

    local procedure Take(var SalesHeader: Record "Sales Header"; MarkGroup: Integer) Found: Boolean
    var
        CurrentGroup: Integer;
    begin
        CurrentGroup := SalesHeader.FilterGroup();
        SalesHeader.FilterGroup(MarkGroup);
        Found := SalesHeader.GetFilter(SystemId) <> '';
        if Found then
            SalesHeader.SetRange(SystemId);
        SalesHeader.FilterGroup(CurrentGroup);
    end;

    local procedure Take(var PurchaseHeader: Record "Purchase Header"; MarkGroup: Integer) Found: Boolean
    var
        CurrentGroup: Integer;
    begin
        CurrentGroup := PurchaseHeader.FilterGroup();
        PurchaseHeader.FilterGroup(MarkGroup);
        Found := PurchaseHeader.GetFilter(SystemId) <> '';
        if Found then
            PurchaseHeader.SetRange(SystemId);
        PurchaseHeader.FilterGroup(CurrentGroup);
    end;

    /// <summary>Numbers that neither the platform (0 to 7) nor Business Central uses for these tables.</summary>
    local procedure CorrectiveGroup(): Integer
    begin
        exit(146);
    end;

    local procedure InPostingGroup(): Integer
    begin
        exit(147);
    end;
}
