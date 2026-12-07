namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost.Orchestrator;

/// <summary>Issue #302: forces the task scheduler capability check, which is false inside the test runner session.</summary>
codeunit 96479 "Can Create Task Stub ori"
{
    EventSubscriberInstance = Manual;
    Access = Internal;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Scheduler Mgt ori", 'OnAfterCanCreateTask', '', false, false)]
    local procedure ForceCanCreateTask(var CanCreate: Boolean)
    begin
        CanCreate := true;
    end;
}
