namespace Origo.Bifrost.Orchestrator;

/// <summary>
/// While an instance is bound, every playbook that starts in the session, also one that another playbook starts, must only
/// read (issue #463). The binding ends with the variable, so nothing stays behind in the session. The bound instance keeps
/// the refusal, because a failure path of the outer playbook could otherwise turn a refused run into a yes.
/// </summary>
codeunit 10035110 "Playbook Read Scope ori"
{
    Access = Internal;
    EventSubscriberInstance = Manual;
    InherentPermissions = X;
    InherentEntitlements = X;

    var
        Refusal: Text;

    /// <summary>The first refusal since this instance was bound, or an empty text.</summary>
    procedure GetRefusal(): Text
    begin
        exit(Refusal);
    end;

    /// <summary>Errors when a scope is bound and the playbook, or one that it starts, can change data. Called just before a run starts.</summary>
    procedure CheckStart(PlaybookCode: Code[20])
    var
        ReadCheck: Codeunit "Playbook Read Check ori";
        RefusalText: Text;
        IsActive: Boolean;
    begin
        OnAskActive(IsActive);
        if not IsActive then
            exit;
        RefusalText := ReadCheck.GetRefusal(PlaybookCode);
        if RefusalText = '' then
            exit;
        OnRefuse(RefusalText);
        Error(RefusalText);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Playbook Read Scope ori", OnAskActive, '', false, false)]
    local procedure AnswerActive(var IsActive: Boolean)
    begin
        IsActive := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Playbook Read Scope ori", OnRefuse, '', false, false)]
    local procedure KeepRefusal(RefusalText: Text)
    begin
        if Refusal = '' then
            Refusal := RefusalText;
    end;

    [InternalEvent(false)]
    local procedure OnAskActive(var IsActive: Boolean)
    begin
    end;

    [InternalEvent(false)]
    local procedure OnRefuse(RefusalText: Text)
    begin
    end;
}
