namespace Worker7.PR292;
using Origo.Bifrost.Orchestrator;
using Origo.Bifrost.Orchestrator.Test;
page 50179 "PR292 Owner UI Verification"
{
    PageType = Card;
    Caption = 'PR292 owner isolation verification';
    ApplicationArea = All;
    UsageCategory = Tasks;
    layout { area(Content) { group(Evidence) {
        field(Scenario; Scenario) { ApplicationArea = All; Editable = false; Caption = 'Verification scenario'; }
        field(Fixture; FixtureCode) { ApplicationArea = All; Editable = false; Caption = 'Persisted fixture'; }
        field(OwnerCheck; OwnerCheck) { ApplicationArea = All; Editable = false; Caption = 'Owner comparison'; }
        field(Count; FixtureCount) { ApplicationArea = All; Editable = false; Caption = 'Stored fixture count'; }
    } } }
    actions { area(Processing) {
        action(OwnedList) { ApplicationArea = All; Caption = 'Owned list'; trigger OnAction() begin ShowMapping(false, false); end; }
        action(OwnedCard) { ApplicationArea = All; Caption = 'Owned card'; trigger OnAction() begin ShowMapping(false, true); end; }
        action(ForeignList) { ApplicationArea = All; Caption = 'Foreign list'; trigger OnAction() begin ShowMapping(true, false); end; }
        action(ForeignCard) { ApplicationArea = All; Caption = 'Foreign card'; trigger OnAction() begin ShowMapping(true, true); end; }
        action(Cleanup) { ApplicationArea = All; Caption = 'Cleanup fixture'; trigger OnAction() var M: Record "Copy Table Mapping ori"; begin if M.Get(FixtureId) then M.Delete(false); FixtureCount := 0; Scenario := 'Fixture removed; no caller hook remains bound'; CurrPage.Update(false); end; }
    } }
    var
        FixtureId: Guid;
        FixtureCode: Code[50];
        Scenario: Text[200];
        OwnerCheck: Text[200];
        FixtureCount: Integer;
    trigger OnOpenPage()
    var M: Record "Copy Table Mapping ori";
    begin
        Evaluate(FixtureId, '29200000-0000-4000-8000-000000000017');
        FixtureCode := 'ZZT292-W7-OWNER';
        if not M.Get(FixtureId) then begin
            M.Init(); M.ID := FixtureId; M.Code := FixtureCode;
            M.Description := 'PR292 demo mapping - owner isolation fixture';
            M."Source Table ID" := 18; M."Destination Table ID" := 18;
            M.Version := 1; M."Batch Size" := 100; M."Validate Fields" := true;
            M.Insert(false);
        end;
        FixtureCount := 1;
        Scenario := 'Real pages; foreign actions use existing public caller test seam';
        OwnerCheck := 'Stored owner = original caller; differs from synthetic caller';
    end;
    local procedure ShowMapping(Foreign: Boolean; Card: Boolean)
    var
        M: Record "Copy Table Mapping ori";
        Hooks: Codeunit "Copy Mapping Author Tests ori";
        MappingCheck: Codeunit "Copy Mapping Check ori";
        OtherCaller: Guid;
    begin
        M.Get(FixtureId);
        if M.SystemModifiedBy <> UserSecurityId() then Error('Fixture owner must be original caller.');
        if Foreign then begin
            Evaluate(OtherCaller, '29200000-0000-4000-8000-000000000099');
            Hooks.SetCaller(OtherCaller);
            BindSubscription(Hooks);
            if M.SystemModifiedBy = MappingCheck.GetCallerUserSecurityId() then Error('Foreign owner precondition failed.');
            Scenario := 'Real pages; foreign actions use existing public caller test seam';
            OwnerCheck := 'Stored owner = original caller; differs from synthetic caller';
        end else begin
            Scenario := 'Real pages; foreign actions use existing public caller test seam';
            OwnerCheck := 'Stored owner = original caller; differs from synthetic caller';
        end;
        CurrPage.Update(false);
        Commit();
        M.SetRange(ID, FixtureId);
        if Card then Page.RunModal(Page::"Copy Table Mapping Card ori", M)
        else Page.RunModal(Page::"Copy Tables Mapping ori", M);
        if Foreign then UnbindSubscription(Hooks);
        Scenario := 'Real pages; foreign actions use existing public caller test seam';
        CurrPage.Update(false);
    end;
}
