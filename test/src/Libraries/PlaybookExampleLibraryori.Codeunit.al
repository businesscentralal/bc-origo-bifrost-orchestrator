namespace Origo.Bifrost.Orchestrator.Test;

using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;

/// <summary>
/// The worked examples of Help.Orchestrator.Get ("Worked Playbook Examples"), built step by step with the same
/// templates, conditions and gates the help prints. The templates are public functions so a test can check that the
/// help carries their base64 text.
/// </summary>
codeunit 96438 "Playbook Example Library ori"
{
    Access = Internal;

    var
        Lib: Codeunit "Playbook Test Library ori";

    /// <summary>
    /// Builds example 1 (CREDIT-CTRL): read customers (10), a Check per customer (30), a write per customer (40) and a notice (90).
    /// With <c>GateStepNo</c> 0 it is example 3, the anti-pattern.
    /// </summary>
    /// <param name="PlaybookCode">The code of the playbook to create.</param>
    /// <param name="GateStepNo">Skip If Step Failed of step 40: 30 is the corrected shape, 0 the ungated write.</param>
    procedure BuildCreditControl(PlaybookCode: Code[20]; GateStepNo: Integer)
    begin
        Lib.CreatePlaybook(PlaybookCode);
        Lib.AddStep(PlaybookCode, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Records.Get", CreditReadTemplate(), 0, '', 0);
        Lib.AddStep(PlaybookCode, 30, "Playbook Step Type ori"::Check, "Message Type ori"::"Data.Records.Get", CreditDecideTemplate(), 10, 'result', 0);
        Lib.AddStep(PlaybookCode, 40, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Records.Set", CreditBlockTemplate(), 10, 'result', GateStepNo);
        Lib.AddStep(PlaybookCode, 90, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.Telegram.Message", CreditNoticeTemplate(), 0, '', 0);

        Lib.SetResultLogPaths(PlaybookCode, 10, 'noOfRecords>customerCount');
        Lib.SetNextSteps(PlaybookCode, 10, 30, 0);
        Lib.SetNextSteps(PlaybookCode, 30, 40, 40);
        Lib.SetNextSteps(PlaybookCode, 40, 90, 90);
        Lib.SetNextSteps(PlaybookCode, 90, 0, 0);
        Lib.SetExcludeFromRunStatus(PlaybookCode, 90);

        Lib.AddStatusSuccessCondition(PlaybookCode, 10);
        Lib.AddNoOfRecordsCondition(PlaybookCode, 10);
        Lib.AddStatusSuccessCondition(PlaybookCode, 30);
        Lib.AddNoOfRecordsCondition(PlaybookCode, 30);
        Lib.AddStatusSuccessCondition(PlaybookCode, 40);
        Lib.AddCondition(PlaybookCode, 90, "Playbook Cond. Type ori"::Start, 10000, '_who.telegramChatId', "Playbook Cond. Operator ori"::Exists, '');
        Lib.AddStatusSuccessCondition(PlaybookCode, 90);
    end;

    /// <summary>
    /// Builds example 2 (OVERDUE-REPORT): count the customers with an overdue balance and send the number. No write step.
    /// </summary>
    /// <param name="PlaybookCode">The code of the playbook to create.</param>
    procedure BuildOverdueReport(PlaybookCode: Code[20])
    begin
        Lib.CreatePlaybook(PlaybookCode);
        Lib.AddStep(PlaybookCode, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Records.Get", ReportReadTemplate(), 0, '', 0);
        Lib.AddStep(PlaybookCode, 20, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.Telegram.Message", ReportNoticeTemplate(), 0, '', 0);

        Lib.SetResultLogPaths(PlaybookCode, 10, 'noOfRecords>overdueCount');
        Lib.SetNextSteps(PlaybookCode, 10, 20, 20);
        Lib.SetNextSteps(PlaybookCode, 20, 0, 0);

        Lib.AddStatusSuccessCondition(PlaybookCode, 10);
        Lib.AddCondition(PlaybookCode, 20, "Playbook Cond. Type ori"::Start, 10000, '_who.telegramChatId', "Playbook Cond. Operator ori"::Exists, '');
        Lib.AddStatusSuccessCondition(PlaybookCode, 20);
    end;

    /// <summary>The request template of step 10 of example 1.</summary>
    /// <returns>The JSON text.</returns>
    procedure CreditReadTemplate(): Text
    begin
        exit('{"tableName":"Customer","fieldNumbers":[1,2],"tableView":"WHERE(Blocked=CONST( ))"}');
    end;

    /// <summary>The request template of step 30 of example 1.</summary>
    /// <returns>The JSON text.</returns>
    procedure CreditDecideTemplate(): Text
    begin
        exit('{"tableName":"Customer","fieldNumbers":[1],"tableView":"WHERE(No.=CONST(@_current.primaryKey.No_),Balance Due (LCY)=FILTER(>0))"}');
    end;

    /// <summary>The request template of step 40 of example 1.</summary>
    /// <returns>The JSON text.</returns>
    procedure CreditBlockTemplate(): Text
    begin
        exit('{"tableName":"Customer","data":[{"id":"@_current.id","fields":{"Blocked":"Invoice"}}]}');
    end;

    /// <summary>The request template of step 90 of example 1.</summary>
    /// <returns>The JSON text.</returns>
    procedure CreditNoticeTemplate(): Text
    begin
        exit('{"expectedCount":1,"message":"Credit control: @10.customerCount customers checked, @_steps.40.items.succeeded blocked."}');
    end;

    /// <summary>The request template of step 10 of example 2.</summary>
    /// <returns>The JSON text.</returns>
    procedure ReportReadTemplate(): Text
    begin
        exit('{"tableName":"Customer","fieldNumbers":[1,2],"tableView":"WHERE(Balance Due (LCY)=FILTER(>0))"}');
    end;

    /// <summary>The request template of step 20 of example 2.</summary>
    /// <returns>The JSON text.</returns>
    procedure ReportNoticeTemplate(): Text
    begin
        exit('{"expectedCount":1,"message":"Customers with an overdue balance: @10.overdueCount"}');
    end;

    /// <summary>
    /// Builds example 4 (POSTING-AUDIT): read a bounded set of customers, ask once per customer, then send the
    /// counts. The Ask step stores the invariant type name looked up at runtime. This app has no Language Models
    /// dependency, so a deployment without LLM.Prompt.Ask keeps an unlisted ordinal and Verify reports that.
    /// </summary>
    /// <param name="PlaybookCode">The code of the playbook to create.</param>
    procedure BuildPostingAudit(PlaybookCode: Code[20])
    var
        Playbook: Record "Playbook ori";
    begin
        Lib.CreatePlaybook(PlaybookCode);
        Playbook.Get(PlaybookCode);
        Playbook.Description := 'Audit customer posting setup and report the verdicts';
        Playbook.Modify(true);

        Lib.AddStep(PlaybookCode, 10, "Playbook Step Type ori"::Action, "Message Type ori"::"Data.Records.Get", PostingAuditReadTemplate(), 0, '', 0);
        Lib.AddStep(PlaybookCode, 30, "Playbook Step Type ori"::Check, ResolveAskMessageType(), PostingAuditAskTemplate(), 10, 'result', 0);
        Lib.AddStep(PlaybookCode, 90, "Playbook Step Type ori"::Action, "Message Type ori"::"Orchestrator.Telegram.Message", PostingAuditNoticeTemplate(), 0, '', 0);

        Lib.SetResultLogPaths(PlaybookCode, 10, 'noOfRecords>customerCount');
        Lib.SetResultLogPaths(PlaybookCode, 30, 'data.verdict>verdict,data.findings>findings,stopReason>stopReason');
        Lib.SetNextSteps(PlaybookCode, 10, 30, 0);
        Lib.SetNextSteps(PlaybookCode, 30, 90, 90);
        Lib.SetNextSteps(PlaybookCode, 90, 0, 0);
        Lib.SetExcludeFromRunStatus(PlaybookCode, 90);

        Lib.AddStatusSuccessCondition(PlaybookCode, 10);
        Lib.AddNoOfRecordsCondition(PlaybookCode, 10);
        Lib.AddStatusSuccessCondition(PlaybookCode, 30);
        Lib.AddCondition(PlaybookCode, 30, "Playbook Cond. Type ori"::Success, 20000, 'data.verdict', "Playbook Cond. Operator ori"::Equals, 'pass');
        Lib.AddCondition(PlaybookCode, 30, "Playbook Cond. Type ori"::Success, 30000, 'schemaValid', "Playbook Cond. Operator ori"::Equals, 'true');
        Lib.AddCondition(PlaybookCode, 30, "Playbook Cond. Type ori"::Success, 40000, 'stopReason', "Playbook Cond. Operator ori"::Equals, 'completed');
        Lib.AddCondition(PlaybookCode, 90, "Playbook Cond. Type ori"::Start, 10000, '_who.telegramChatId', "Playbook Cond. Operator ori"::Exists, '');
        Lib.AddStatusSuccessCondition(PlaybookCode, 90);
    end;

    /// <summary>True when this deployment lists LLM.Prompt.Ask. The example never names that value at compile time.</summary>
    /// <returns>True when the enum lists the invariant name.</returns>
    procedure AskTypeIsRegistered(): Boolean
    var
        MessageType: Enum "Message Type ori";
    begin
        exit(MessageType.Names().Contains(AskTypeNameTok));
    end;

    /// <summary>The request template of step 10 of example 4.</summary>
    /// <returns>The JSON text.</returns>
    procedure PostingAuditReadTemplate(): Text
    begin
        exit('{"tableName":"Customer","fieldNumbers":[1,2],"tableView":"WHERE(Blocked=CONST( ))","take":25}');
    end;

    /// <summary>The request template of step 30 of example 4.</summary>
    /// <returns>The JSON text.</returns>
    procedure PostingAuditAskTemplate(): Text
    begin
        exit('{"question":"Is customer @_current.primaryKey.No_ (@_current.fields.Name) configured correctly for posting sales invoices? Check the posting groups, the VAT business posting group, the payment terms, and that the posting groups have their accounts filled. Answer with a verdict of pass, fail or unknown and list each problem with the field name. Read only; do not change the customer.","subject":{"table":"Customer","systemId":"@_current.id"},"limits":{"maxToolCalls":4},"responseSchema":{"type":"object","properties":{"verdict":{"type":"string","enum":["pass","fail","unknown"]},"findings":{"type":"array","items":{"type":"string"}}},"required":["verdict","findings"]}}');
    end;

    /// <summary>The request template of step 90 of example 4.</summary>
    /// <returns>The JSON text.</returns>
    procedure PostingAuditNoticeTemplate(): Text
    begin
        exit('{"expectedCount":1,"message":"Posting audit finished: @_steps.30.items"}');
    end;

    /// <summary>
    /// Resolves LLM.Prompt.Ask from the enum names at runtime. When Language Models is not installed the step
    /// keeps an unlisted ordinal so Verify reports MessageTypeUnavailable instead of a compile-time dependency.
    /// </summary>
    /// <returns>The registered Ask type, or an unlisted ordinal.</returns>
    local procedure ResolveAskMessageType() MessageType: Enum "Message Type ori"
    var
        Names: List of [Text];
        Ordinals: List of [Integer];
        Index: Integer;
    begin
        Names := MessageType.Names();
        Ordinals := MessageType.Ordinals();
        for Index := 1 to Names.Count() do
            if Names.Get(Index) = AskTypeNameTok then
                exit(Enum::"Message Type ori".FromInteger(Ordinals.Get(Index)));
        if not TryUnlistedAskType(MessageType) then
            Error(UnlistedRefusedErr);
    end;

    [TryFunction]
    local procedure TryUnlistedAskType(var MessageType: Enum "Message Type ori")
    var
        Ordinal: Integer;
    begin
        Evaluate(Ordinal, UnlistedOrdinalTok);
        if MessageType.Ordinals().Contains(Ordinal) then
            Error('');
        MessageType := Enum::"Message Type ori".FromInteger(Ordinal);
    end;

    /// <summary>Builds CARD-CHARGE-MONTH (#401) as its README describes, on the scripted card charge types and the delivered templates.</summary>
    /// <param name="PlaybookCode">The code of the playbook to create.</param>
    procedure BuildCardChargeMonth(PlaybookCode: Code[20])
    begin
        CardFolder := 'CARD-CHARGE-MONTH';
        Lib.CreatePlaybook(PlaybookCode);
        CardStep(PlaybookCode, 10, "Message Type ori"::"Test.CardCharge.Export", 0, '', 'staged,stagingId');
        CardStep(PlaybookCode, 20, "Message Type ori"::"Test.CardCharge.Run", 0, '', '');
        CardTransform(PlaybookCode, 30, "Playbook Step Type ori"::Check, 20, 'batches', '');
        CardStep(PlaybookCode, 40, "Message Type ori"::"Test.CardCharge.Run", 30, 'result', '');
        StopOnItemError(PlaybookCode, 40);

        CardEdges(PlaybookCode, 10, 20, 0);
        CardEdges(PlaybookCode, 20, 30, 0);
        CardEdges(PlaybookCode, 30, 40, 0);
        CardEdges(PlaybookCode, 40, 0, 0);

        Condition(PlaybookCode, 20, "Playbook Cond. Type ori"::Start, 1, '10.staged', "Playbook Cond. Operator ori"::Equals, 'true');
        Condition(PlaybookCode, 30, "Playbook Cond. Type ori"::Start, 1, '10.staged', "Playbook Cond. Operator ori"::Equals, 'true');
        Condition(PlaybookCode, 30, "Playbook Cond. Type ori"::Success, 1, 'remaining', "Playbook Cond. Operator ori"::GreaterThan, '0');
        Condition(PlaybookCode, 40, "Playbook Cond. Type ori"::Start, 1, '10.staged', "Playbook Cond. Operator ori"::Equals, 'true');

        Mapping(PlaybookCode, 30, 'batchId', 'batchId', "Transform Operation ori"::Copy, '', '');
        Mapping(PlaybookCode, 30, 'remaining', 'remaining', "Transform Operation ori"::Copy, '', '');
    end;

    /// <summary>Builds CARD-CHARGE-DAILY (#401) as its README describes, on the scripted card charge types and the delivered templates.</summary>
    /// <param name="PlaybookCode">The code of the playbook to create.</param>
    procedure BuildCardChargeDaily(PlaybookCode: Code[20])
    begin
        BuildCardChargeRelease();
        CardFolder := 'CARD-CHARGE-DAILY';
        Lib.CreatePlaybook(PlaybookCode);
        CardTransform(PlaybookCode, 10, "Playbook Step Type ori"::Action, 0, '', 'paymentMethodCode,expiringFrom,expiringTo,newDueDate');
        AddStopStep(PlaybookCode, 20);
        CardStep(PlaybookCode, 30, "Message Type ori"::"Test.CardToken.List", 0, '', '');
        CardStep(PlaybookCode, 40, "Message Type ori"::"Test.CardToken.List", 0, '', '');
        CardStep(PlaybookCode, 50, "Message Type ori"::"Test.CardCharge.List", 0, '', '');
        CardStep(PlaybookCode, 60, "Message Type ori"::"Test.CardCharge.Run", 50, 'batches', '');
        StopOnItemError(PlaybookCode, 60);
        CardStep(PlaybookCode, 70, "Message Type ori"::"Test.CardCharge.List", 0, '', '');
        CardStep(PlaybookCode, 80, "Message Type ori"::"Orchestrator.Playbook.Run", 70, 'lines', '');
        CardStep(PlaybookCode, 90, "Message Type ori"::"Test.CardCharge.List", 0, '', 'asOf');
        CardStep(PlaybookCode, 100, "Message Type ori"::"Test.CardCharge.List", 0, '', '');
        CardTransform(PlaybookCode, 110, "Playbook Step Type ori"::Check, 100, 'lines', '');
        CardStep(PlaybookCode, 120, "Message Type ori"::"Orchestrator.Playbook.Run", 110, 'result', '');
        CardStep(PlaybookCode, 140, "Message Type ori"::"Test.CardCharge.List", 0, '', '');
        CardStep(PlaybookCode, 150, "Message Type ori"::"Test.CardCharge.List", 0, '', '');
        CardStep(PlaybookCode, 160, "Message Type ori"::"Test.CardCharge.List", 0, '', '');

        CardEdges(PlaybookCode, 10, 20, 0);
        CardEdges(PlaybookCode, 20, 30, 0);
        CardEdges(PlaybookCode, 30, 40, 0);
        CardEdges(PlaybookCode, 40, 50, 50);
        CardEdges(PlaybookCode, 50, 60, 0);
        CardEdges(PlaybookCode, 60, 70, 0);
        CardEdges(PlaybookCode, 70, 80, 0);
        // A refused release must not end the paging: both ways lead out of the block.
        CardEdges(PlaybookCode, 80, 90, 90);
        CardEdges(PlaybookCode, 90, 100, 0);
        CardEdges(PlaybookCode, 100, 110, 0);
        CardEdges(PlaybookCode, 110, 120, 0);
        CardEdges(PlaybookCode, 120, 140, 140);
        CardEdges(PlaybookCode, 140, 150, 0);
        CardEdges(PlaybookCode, 150, 160, 0);
        CardEdges(PlaybookCode, 160, 0, 0);

        // The Treasury lists answer at most 100 rows; every list is read page by page.
        Page(PlaybookCode, 40, 40);
        Page(PlaybookCode, 50, 60);
        Page(PlaybookCode, 70, 80);
        Page(PlaybookCode, 100, 120);
        Page(PlaybookCode, 140, 140);
        Page(PlaybookCode, 150, 150);
        Page(PlaybookCode, 160, 160);

        Condition(PlaybookCode, 20, "Playbook Cond. Type ori"::Start, 1, '10.paymentMethodCode', "Playbook Cond. Operator ori"::Equals, '(none)');
        // Steps 30 and 60 need a permission set of their own. With a Start condition the run starts without it, and the log holds the refusal.
        Condition(PlaybookCode, 30, "Playbook Cond. Type ori"::Start, 1, '10.paymentMethodCode', "Playbook Cond. Operator ori"::NotEquals, '(none)');
        Condition(PlaybookCode, 40, "Playbook Cond. Type ori"::Start, 1, '10.expiringTo', "Playbook Cond. Operator ori"::NotEquals, '(none)');
        Condition(PlaybookCode, 60, "Playbook Cond. Type ori"::Start, 1, '10.paymentMethodCode', "Playbook Cond. Operator ori"::NotEquals, '(none)');
        Condition(PlaybookCode, 80, "Playbook Cond. Type ori"::Success, 2, 'playbookStatus', "Playbook Cond. Operator ori"::Equals, 'Completed');
        Condition(PlaybookCode, 110, "Playbook Cond. Type ori"::Success, 1, 'statusReason', "Playbook Cond. Operator ori"::Equals, 'CARD_RETRY_DENIED');
        Condition(PlaybookCode, 110, "Playbook Cond. Type ori"::Success, 2, 'countedCode', "Playbook Cond. Operator ori"::Equals, 'true');
        Condition(PlaybookCode, 110, "Playbook Cond. Type ori"::Success, 3, 'attemptCount', "Playbook Cond. Operator ori"::GreaterOrEqual, '4');
        Condition(PlaybookCode, 110, "Playbook Cond. Type ori"::Success, 4, 'pastDue', "Playbook Cond. Operator ori"::GreaterThan, '0');
        Condition(PlaybookCode, 120, "Playbook Cond. Type ori"::Success, 2, 'playbookStatus', "Playbook Cond. Operator ori"::Equals, 'Completed');

        Mapping(PlaybookCode, 10, 'paymentMethodCode', '@_initial.paymentMethodCode', "Transform Operation ori"::Default, '(none)', '');
        Mapping(PlaybookCode, 10, 'expiringFrom', '@_initial.expiringFrom', "Transform Operation ori"::Default, '0001-01', '');
        Mapping(PlaybookCode, 10, 'expiringTo', '@_initial.expiringTo', "Transform Operation ori"::Default, '(none)', '');
        Mapping(PlaybookCode, 10, 'dueDate', '@_initial.dueDate', "Transform Operation ori"::Default, 'keep', '');
        Mapping(PlaybookCode, 10, 'newDueDate', '@_row.dueDate', "Transform Operation ori"::"Regex Replace", '^keep$', '');

        Mapping(PlaybookCode, 110, 'batchId', 'batchId', "Transform Operation ori"::Copy, '', '');
        Mapping(PlaybookCode, 110, 'lineNo', 'lineNo', "Transform Operation ori"::Copy, '', '');
        Mapping(PlaybookCode, 110, 'customerLedgerEntryNo', 'customerLedgerEntryNo', "Transform Operation ori"::Copy, '', '');
        Mapping(PlaybookCode, 110, 'statusReason', 'statusReason', "Transform Operation ori"::Copy, '', '');
        Mapping(PlaybookCode, 110, 'attemptCount', 'attemptCount', "Transform Operation ori"::Copy, '', '');
        Mapping(PlaybookCode, 110, 'countedCode', 'refusalCode', "Transform Operation ori"::"Regex Is Match", '^(05|51)', '');
        Mapping(PlaybookCode, 110, 'now', '@90.asOf', "Transform Operation ori"::"Regex Replace", TimePatternTok, TimeDigitsTok);
        Mapping(PlaybookCode, 110, 'retryDigits', 'retryAfter', "Transform Operation ori"::"Regex Replace", TimePatternTok, TimeDigitsTok);
        Mapping(PlaybookCode, 110, 'retryAt', '@_row.retryDigits', "Transform Operation ori"::Default, '99999999999999', '');
        Mapping(PlaybookCode, 110, 'pastDue', '@_row.now', "Transform Operation ori"::Subtract, '@_row.retryAt', '');
    end;

    local procedure CardStep(PlaybookCode: Code[20]; StepNo: Integer; MessageType: Enum "Message Type ori"; SourceStepNo: Integer; ArrayPath: Text[250]; ResultLogPaths: Text[2048])
    var
        Template: JsonObject;
        TemplateText: Text;
    begin
        // The step template is stored on one line, as the README says.
        Template.ReadFrom(CardResource(StrSubstNo(StepFileTok, StepNo)));
        Template.WriteTo(TemplateText);
        Lib.AddStep(PlaybookCode, StepNo, "Playbook Step Type ori"::Action, MessageType, TemplateText, SourceStepNo, ArrayPath, 0);
        Lib.SetResultLogPaths(PlaybookCode, StepNo, ResultLogPaths);
        Condition(PlaybookCode, StepNo, "Playbook Cond. Type ori"::Success, 1, 'status', "Playbook Cond. Operator ori"::Equals, 'Success');
    end;

    /// <summary>Reads a delivered file; test/resources/playbooks is a copy of app/assets/playbooks.</summary>
    /// <param name="FileName">parameters.json or a step file of the playbook that was built last.</param>
    procedure CardResource(FileName: Text): Text
    begin
        exit(NavApp.GetResourceAsText('playbooks/' + CardFolder + '/' + FileName, TextEncoding::UTF8));
    end;

    local procedure CardTransform(PlaybookCode: Code[20]; StepNo: Integer; StepType: Enum "Playbook Step Type ori"; SourceStepNo: Integer; ArrayPath: Text[250]; ResultLogPaths: Text[2048])
    var
        PlaybookStep: Record "Playbook Step ori";
    begin
        Lib.AddStep(PlaybookCode, StepNo, StepType, Enum::"Message Type ori".FromInteger(0), '', SourceStepNo, ArrayPath, 0);
        PlaybookStep.Get(PlaybookCode, StepNo);
        PlaybookStep."Step Kind" := PlaybookStep."Step Kind"::Transform;
        PlaybookStep."Result Log Paths" := ResultLogPaths;
        PlaybookStep.Modify(true);
    end;

    local procedure AddStopStep(PlaybookCode: Code[20]; StepNo: Integer)
    var
        PlaybookStep: Record "Playbook Step ori";
    begin
        Lib.AddStep(PlaybookCode, StepNo, "Playbook Step Type ori"::Action, Enum::"Message Type ori".FromInteger(0), '', 0, '', 0);
        PlaybookStep.Get(PlaybookCode, StepNo);
        PlaybookStep."Step Kind" := PlaybookStep."Step Kind"::StopWithError;
        PlaybookStep."Error Text" := CardStopTok;
        PlaybookStep.Modify(true);
    end;

    local procedure StopOnItemError(PlaybookCode: Code[20]; StepNo: Integer)
    var
        PlaybookStep: Record "Playbook Step ori";
    begin
        PlaybookStep.Get(PlaybookCode, StepNo);
        PlaybookStep."Stop On Item Error" := true;
        PlaybookStep.Modify(true);
    end;

    /// <summary>Builds CARD-CHARGE-RELEASE, which CARD-CHARGE-DAILY calls once per invoice line, under its delivered code.</summary>
    procedure BuildCardChargeRelease()
    var
        PlaybookStep: Record "Playbook Step ori";
        PlaybookCode: Code[20];
    begin
        PlaybookCode := CardReleaseTok;
        CardFolder := 'CARD-CHARGE-RELEASE';
        Lib.CreatePlaybook(PlaybookCode);
        CardStep(PlaybookCode, 10, "Message Type ori"::"Test.CardCharge.List", 0, '', 'total,lines');
        CardStep(PlaybookCode, 20, "Message Type ori"::"Test.CardCharge.List", 0, '', 'total,lines');
        CardStep(PlaybookCode, 30, "Message Type ori"::"Test.CardCharge.Cancel", 0, '', '');
        // Story #401, AC4: reread and release share one per-invoice transaction, in step-number order.
        CardEdges(PlaybookCode, 10, 20, 0);
        CardEdges(PlaybookCode, 20, 0, 0);
        CardEdges(PlaybookCode, 30, 0, 0);
        PlaybookStep.Get(PlaybookCode, 20);
        PlaybookStep.Validate("Commit After Step", false);
        PlaybookStep.Modify(true);
        // Group 1: a Failed line. Group 2: a line with no tries left. A line that is no longer listed is skipped.
        ReleaseCondition(PlaybookCode, "Playbook Cond. Type ori"::Start, 1, 1, '10.total', "Playbook Cond. Operator ori"::Equals, '1');
        ReleaseCondition(PlaybookCode, "Playbook Cond. Type ori"::Start, 1, 2, '_initial.lineStatus', "Playbook Cond. Operator ori"::Equals, 'Failed');
        ReleaseCondition(PlaybookCode, "Playbook Cond. Type ori"::Start, 2, 3, '10.total', "Playbook Cond. Operator ori"::Equals, '1');
        ReleaseCondition(PlaybookCode, "Playbook Cond. Type ori"::Start, 2, 4, '10.lines[0].statusReason', "Playbook Cond. Operator ori"::Equals, 'CARD_RETRY_DENIED');
        ReleaseCondition(PlaybookCode, "Playbook Cond. Type ori"::Start, 2, 5, '10.lines[0].attemptCount', "Playbook Cond. Operator ori"::GreaterOrEqual, '4');
        ClearReleaseSuccess(PlaybookCode);
        ReleaseCondition(PlaybookCode, "Playbook Cond. Type ori"::Success, 1, 1, 'status', "Playbook Cond. Operator ori"::Equals, 'Success');
        ReleaseCondition(PlaybookCode, "Playbook Cond. Type ori"::Success, 1, 2, 'total', "Playbook Cond. Operator ori"::Equals, '1');
        ReleaseCondition(PlaybookCode, "Playbook Cond. Type ori"::Success, 1, 3, 'lines[0].status', "Playbook Cond. Operator ori"::Equals, 'Failed');
        ReleaseCondition(PlaybookCode, "Playbook Cond. Type ori"::Success, 2, 1, 'status', "Playbook Cond. Operator ori"::Equals, 'Success');
        ReleaseCondition(PlaybookCode, "Playbook Cond. Type ori"::Success, 2, 2, 'total', "Playbook Cond. Operator ori"::Equals, '1');
        ReleaseCondition(PlaybookCode, "Playbook Cond. Type ori"::Success, 2, 3, 'lines[0].statusReason', "Playbook Cond. Operator ori"::Equals, 'CARD_RETRY_DENIED');
        ReleaseCondition(PlaybookCode, "Playbook Cond. Type ori"::Success, 2, 4, 'lines[0].attemptCount', "Playbook Cond. Operator ori"::GreaterOrEqual, '4');
    end;

    local procedure ClearReleaseSuccess(PlaybookCode: Code[20])
    var
        PlaybookCondition: Record "Playbook Condition ori";
    begin
        PlaybookCondition.FilterForStep(PlaybookCode, 20, "Playbook Cond. Type ori"::Success);
        PlaybookCondition.DeleteAll(true);
    end;

    local procedure ReleaseCondition(PlaybookCode: Code[20]; ConditionType: Enum "Playbook Cond. Type ori"; GroupNo: Integer; Position: Integer; Path: Text[250]; Operator: Enum "Playbook Cond. Operator ori"; ConditionValue: Text[250])
    var
        PlaybookCondition: Record "Playbook Condition ori";
    begin
        PlaybookCondition.Init();
        PlaybookCondition."Playbook Code" := PlaybookCode;
        PlaybookCondition."Step No." := 20;
        PlaybookCondition."Condition Type" := ConditionType;
        PlaybookCondition."Group No." := GroupNo;
        PlaybookCondition."Line No." := Position * 10000;
        PlaybookCondition.Path := Path;
        PlaybookCondition.Operator := Operator;
        PlaybookCondition."Value" := ConditionValue;
        PlaybookCondition.Insert(true);
    end;

    local procedure Page(PlaybookCode: Code[20]; StepNo: Integer; ThroughStepNo: Integer)
    var
        PlaybookStep: Record "Playbook Step ori";
    begin
        PlaybookStep.Get(PlaybookCode, StepNo);
        PlaybookStep.Validate(Paged, true);
        PlaybookStep.Validate("Page Size", 100);
        PlaybookStep.Validate("Page Through Step No.", ThroughStepNo);
        PlaybookStep.Modify(true);
    end;

    local procedure CardEdges(PlaybookCode: Code[20]; StepNo: Integer; OnSuccess: Integer; OnFailure: Integer)
    begin
        Lib.SetNextSteps(PlaybookCode, StepNo, OnSuccess, OnFailure);
    end;

    local procedure Condition(PlaybookCode: Code[20]; StepNo: Integer; ConditionType: Enum "Playbook Cond. Type ori"; Position: Integer; Path: Text[250]; Operator: Enum "Playbook Cond. Operator ori"; ConditionValue: Text[250])
    begin
        Lib.AddCondition(PlaybookCode, StepNo, ConditionType, Position * 10000, Path, Operator, ConditionValue);
    end;

    local procedure Mapping(PlaybookCode: Code[20]; StepNo: Integer; Target: Text[250]; Source: Text[250]; Operation: Enum "Transform Operation ori"; Argument1: Text[250]; Argument2: Text[250])
    var
        Transform: Record "Playbook Transform ori";
        LineNo: Integer;
    begin
        Transform.SetRange("Playbook Code", PlaybookCode);
        Transform.SetRange("Step No.", StepNo);
        if Transform.FindLast() then
            LineNo := Transform."Line No.";
        Transform.Init();
        Transform."Playbook Code" := PlaybookCode;
        Transform."Step No." := StepNo;
        Transform."Line No." := LineNo + 10000;
        Transform."Target Path" := Target;
        Transform."Source Path" := Source;
        Transform.Operation := Operation;
        Transform."Argument 1" := Argument1;
        Transform."Argument 2" := Argument2;
        Transform.Insert(true);
    end;

    /// <summary>The Error Text of step 20 of CARD-CHARGE-DAILY.</summary>
    procedure CardStopText(): Text
    begin
        exit(CardStopTok);
    end;

    var
        CardFolder: Text;
        StepFileTok: Label 'step%1.json', Locked = true;
        CardReleaseTok: Label 'CARD-CHARGE-RELEASE', Locked = true;
        CardStopTok: Label 'paymentMethodCode is missing in the playbook parameters. No card was charged and no invoice was released.', Locked = true;
        TimePatternTok: Label '^(\d{4})-(\d\d)-(\d\d)T(\d\d):(\d\d):(\d\d).*$', Locked = true;
        TimeDigitsTok: Label '$1$2$3$4$5$6', Locked = true;
        AskTypeNameTok: Label 'LLM.Prompt.Ask', Locked = true;
        UnlistedOrdinalTok: Label '99999999', Locked = true;
        UnlistedRefusedErr: Label 'The platform refused to hold an ordinal that the enum does not list.', Locked = true;
}
