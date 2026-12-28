namespace Origo.Bifrost.Orchestrator;

using Microsoft.Finance.GeneralLedger.Journal;
using Microsoft.Finance.ReceivablesPayables;

/// <summary>
/// #509: validating an applied payment line runs the standard payment tolerance check, which commits.
/// A copy writes under CommitBehavior::Error, so the engine binds this subscriber while it writes a row.
/// Only the commit is suppressed: IsHandled is not set, so all validation still runs.
/// </summary>
codeunit 10035123 "Copy Suppress Commit ori"
{
    Access = Internal;
    EventSubscriberInstance = Manual;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Payment Tolerance Management", OnPmtTolGenJnlOnAfterCheckConditions, '', false, false)]
    local procedure SuppressToleranceCommit(var SuppressCommit: Boolean)
    begin
        SuppressCommit := true;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Gen. Journal Line", OnBeforeValidateAppliesToDocNo, '', false, false)]
    local procedure SuppressAppliesToCommit(var SuppressCommit: Boolean)
    begin
        SuppressCommit := true;
    end;
}
