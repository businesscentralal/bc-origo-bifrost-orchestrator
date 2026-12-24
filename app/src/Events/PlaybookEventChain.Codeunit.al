namespace Origo.Bifrost.Orchestrator;

/// <summary>
/// The playbooks that led to the current point. A run binds one instance; the binding ends with the variable,
/// also when the run fails, so nothing stays behind in the session.
/// </summary>
codeunit 10035500 "Playbook Event Chain ori"
{
    Access = Internal;
    EventSubscriberInstance = Manual;
    InherentPermissions = X;
    InherentEntitlements = X;

    var
        Codes: List of [Text];

    procedure Add(PlaybookCode: Text)
    begin
        if PlaybookCode <> '' then
            Codes.Add(PlaybookCode);
    end;

    /// <summary>Adds a chain stored as codes separated by a vertical bar.</summary>
    procedure AddChain(Chain: Text)
    var
        PlaybookCode: Text;
    begin
        foreach PlaybookCode in Chain.Split('|') do
            Add(PlaybookCode);
    end;

    /// <summary>The chain of the current session.</summary>
    procedure Current() Chain: List of [Text]
    begin
        OnCollectChain(Chain);
    end;

    /// <summary>The chain of the current session as stored with a queued request.</summary>
    procedure CurrentAsText() Result: Text
    var
        PlaybookCode: Text;
    begin
        foreach PlaybookCode in Current() do
            if Result = '' then
                Result := PlaybookCode
            else
                Result += '|' + PlaybookCode;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Playbook Event Chain ori", OnCollectChain, '', false, false)]
    local procedure CollectChain(var Chain: List of [Text])
    var
        PlaybookCode: Text;
    begin
        foreach PlaybookCode in Codes do
            Chain.Add(PlaybookCode);
    end;

    [IntegrationEvent(false, false)]
    local procedure OnCollectChain(var Chain: List of [Text])
    begin
    end;
}
