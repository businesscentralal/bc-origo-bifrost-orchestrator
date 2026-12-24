namespace Origo.Bifrost.Orchestrator;

using System.Threading;

/// <summary>Job Queue entry point of an event run. A failed playbook leaves the entry in status Error.</summary>
codeunit 10035504 "Playbook Event Job ori"
{
    TableNo = "Job Queue Entry";
    InherentPermissions = X;
    InherentEntitlements = X;

    var
        NoRequestErr: Label 'The stored request of this event run does not exist.', Comment = 'is-IS=Vistaða beiðnin fyrir þessa atburðarkeyrslu er ekki til.';
        LineOffErr: Label 'The playbook event line %1 is turned off or deleted, so nothing was run.', Comment = '%1 = line code|is-IS=Slökkt er á atburðarlínunni %1 eða henni hefur verið eytt og því var ekkert keyrt.';
        CopyErr: Label 'This event run was queued in another company or environment, so nothing was run.', Comment = 'is-IS=Þessi atburðarkeyrsla var sett í biðröð í öðru fyrirtæki eða umhverfi og því var ekkert keyrt.';

    trigger OnRun()
    var
        JQParameter: Record "JQ Parameter ori";
        Line: Record "Playbook Event ori";
        EventMgt: Codeunit "Playbook Event Mgt ori";
        Chain: Codeunit "Playbook Event Chain ori";
        SyncRun: Codeunit "Playbook Event Sync ori";
        LineCode: Code[20];
        Attempt: Integer;
        Claimed: Boolean;
        PreviousLanguageId: Integer;
        ErrorText: Text;
        Succeeded: Boolean;
    begin
        if not JQParameter.Get(Rec.ID) then
            Error(NoRequestErr);
        if (JQParameter."Event Company" <> CompanyName()) or (JQParameter."Event Environment" <> EventMgt.EnvironmentKey()) then
            Error(CopyErr);
        LineCode := CopyStr(Rec."Parameter String", 1, MaxStrLen(LineCode));
        if not Line.Get(LineCode) then
            Error(LineOffErr, LineCode);
        if not Line.Enabled then
            Error(LineOffErr, LineCode);

        // A change that is not saved yet can hold the request. Nothing has run, so the job tries again; each try waits for the lock.
        // If all tries fail, the entry ends in Error with its request, and can be restarted.
        while (JQParameter."Event Group" <> '') and not Claimed do begin
            Attempt += 1;
            Commit();
            Claimed := Codeunit.Run(Codeunit::"Playbook Event Claim ori", JQParameter);
            if not Claimed then
                if Attempt >= MaxClaimAttempts() then
                    Error(GetLastErrorText())
                else
                    Sleep(1000);
        end;

        PreviousLanguageId := GlobalLanguage();
        if JQParameter."Language ID" <> 0 then
            GlobalLanguage(JQParameter."Language ID");
        Chain.AddChain(JQParameter."Event Chain");
        BindSubscription(Chain);
        SyncRun.SetRun(Line."Playbook Code", Line.Code, JQParameter.GetRequestData());
        Commit();
        Succeeded := SyncRun.Run();
        if not Succeeded then
            ErrorText := GetLastErrorText();
        UnbindSubscription(Chain);
        GlobalLanguage(PreviousLanguageId);
        if not Succeeded then
            Error(ErrorText);
    end;

    local procedure MaxClaimAttempts(): Integer
    begin
        exit(60);
    end;
}
