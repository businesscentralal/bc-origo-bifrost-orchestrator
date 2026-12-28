/// <summary>
/// Implements the Orchestrator.Email.Send message type: sends an email that was
/// previously created as a draft by Email.Draft.Set. Requires the outboxSystemId
/// from the draft response.
/// </summary>
namespace Origo.Bifrost.Orchestrator;

using Origo.Bifrost;
using System.EMail;
using System.Security.AccessControl;
using System.Security.User;

codeunit 10035582 "Email Send Msg ori" implements "Msg Interface ori", "Msg Discovery ori", "Msg Contract ori"
{
    Access = Internal;
    Permissions = tabledata "Email Outbox" = RIMD,
                  tabledata "Sent Email" = R;

    procedure IsEnabled(): Boolean
    begin
        exit(true);
    end;

    procedure GetFilterTableNo(): Integer
    begin
        exit(0);
    end;

    procedure GetDescription(): Text[250]
    var
        DescriptionLbl: Label 'Send an email draft created by Email.Draft.Set.', Comment = 'is-IS=Senda drög tölvupósts stofnuð af Email.Draft.Set.';
    begin
        exit(DescriptionLbl);
    end;

    procedure GetKeywords(): Text
    var
        KeywordsLbl: Label 'send email, send draft, email outbox, deliver email, email message', Comment = 'is-IS=senda tölvupóst, senda drög, úthólf tölvupósts, afhenda tölvupóst, tölvupóstskilaboð';
    begin
        exit(KeywordsLbl);
    end;

    procedure GetSelectionDescription(): Text
    var
        SelectionLbl: Label 'Send an email draft identified by its outbox SystemId. Writes. Use Email.Draft.Set to create the draft first.', Comment = 'is-IS=Sendu tölvupóstsdrög sem auðkennd eru með SystemId úthólfs. Skrifar. Notaðu Email.Draft.Set til að búa til drögin fyrst.';
    begin
        exit(SelectionLbl);
    end;

    procedure GetEnvelope(var Envelope: JsonObject): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
        Forms: List of [Text];
    begin
        Forms.Add('guid');
        Envelope := Parts.Envelope(Forms, 'The Email Outbox SystemId in data.outboxSystemId or as subject.', true);
        exit(true);
    end;

    procedure GetTarget(var Target: JsonArray): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
    begin
        Target.Add(ContractMgt.TargetEntry('data.outboxSystemId', 'guid', 'Read first: the SystemId of the Email Outbox entry.'));
        Target.Add(ContractMgt.TargetEntry('subject', 'guid', 'Used only when data.outboxSystemId is missing or not a GUID.'));
        exit(true);
    end;

    procedure GetParameters(var Parameters: JsonArray): Boolean
    var
        CountParts: Codeunit "Orch B1 Contract Parts ori";
        ContractMgt: Codeunit "Msg Contract Mgt ori";
    begin
        Parameters.Add(ContractMgt.Parameter('outboxSystemId', 'string', false, 'SystemId of the Email Outbox entry, from the Email.Draft.Set answer. Required unless subject carries it.'));
        Parameters.Add(CountParts.IgnoredExpectedCountParameter());
        exit(true);
    end;

    procedure GetResponse(var Response: JsonObject): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
        Fields: JsonArray;
    begin
        Parts.AddResponseField(Fields, 'status', 'string', 'Success.');
        Parts.AddResponseField(Fields, 'messageId', 'string', 'ID of the Email Message that was sent.');
        Parts.AddResponseField(Fields, 'outboxSystemId', 'string', 'The outbox SystemId that was sent.');
        Response := Parts.Response(Fields, 'text/json');
        exit(true);
    end;

    procedure GetErrors(var Errors: JsonArray): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
    begin
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::MissingParameter, '"outboxSystemId" (GUID from Email.Draft.Set response) is required in data or as subject.', 'data.outboxSystemId is missing or not a GUID, and subject is not a GUID.', 'Send the outboxSystemId of the draft.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::RecordNotFound, 'No email draft in the outbox has the SystemId <outboxSystemId>.', 'No Email Outbox entry has that SystemId.', 'Send the outboxSystemId from the Email.Draft.Set answer.');
        Parts.AddContractError(Errors, "Bifrost Error Code ori"::PermissionDenied, 'Only the user who created the draft, or a user with the permission set BIFROST EmailSnd ori, can send it.', 'The caller did not create the draft and has neither the permission set BIFROST EmailSnd ori nor SUPER.', 'Ask the user who created the draft to send it, or ask an administrator to assign the permission set BIFROST EmailSnd ori.');
        Parts.AddRuntimeError(Errors, 'The email account or its connector refuses to send.', 'Check the email account of the draft.');
        exit(true);
    end;

    procedure GetEffect(var Effect: JsonObject): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
    begin
        Effect := Parts.CommittingEffect('Sends the email draft and creates a sent email.', false);
        exit(true);
    end;

    procedure GetMetering(var Metering: JsonObject): Boolean
    begin
        exit(false);
    end;

    procedure GetRelated(var Related: JsonArray): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
    begin
        Parts.Related(Related, 'Email.Draft.Set', 'Use this first to create the draft, or alone for a review-before-send flow.');
        Parts.Related(Related, 'Orchestrator.Telegram.Message', 'Use this to notify the current user on Telegram instead.');
        exit(true);
    end;

    procedure GetWorkflow(var Workflow: JsonObject): Boolean
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        Steps: JsonArray;
    begin
        Steps.Add(ContractMgt.WorkflowStep('Email.Draft.Set', 'Create the draft (to, subject, htmlBody, attachments). In a playbook set Result Log Paths to outboxSystemId.'));
        Steps.Add(ContractMgt.WorkflowStep('Orchestrator.Email.Send', 'Send it with the request template {"outboxSystemId":"@<draft step no.>.outboxSystemId"}.'));
        Workflow.Add('steps', Steps);
        Workflow.Add('text', 'Keeping draft and send apart lets a review-before-send flow skip the send step, and gives the send step all of Email.Draft.Set''s features (attachments, scenarios, CC and BCC).');
        exit(true);
    end;

    procedure GetExamples(var Examples: JsonArray): Boolean
    var
        Parts: Codeunit "Orch B1 Contract Parts ori";
    begin
        Parts.Example(Examples, 'Send a draft', '{"type":"Orchestrator.Email.Send","data":{"outboxSystemId":"<systemId>"}}', '{"status":"Success","messageId":"<guid>","outboxSystemId":"<systemId>"}');
        exit(true);
    end;

    procedure GetOverview(var Overview: Text): Boolean
    begin
        Overview := 'Sends an existing Email Outbox draft, created with Email.Draft.Set, through its email account and returns the message id and the outbox SystemId. Writes: a sent email cannot be recalled.';
        exit(true);
    end;

    procedure GetNotes(var Notes: Text): Boolean
    begin
        Notes := 'A draft can be sent by the user who created it, by a user who is assigned the dedicated permission set for sending other users'' drafts (directly or through a security group) and by SUPER. The errors chapter names the permission set. Everyone else is refused with PermissionDenied and the draft stays unchanged. Knowing the SystemId is not enough.';
        exit(true);
    end;

    procedure GetMessageDirection(): Enum "Msg Direction ori"
    begin
        exit("Msg Direction ori"::Inbound);
    end;

    procedure ExecuteBifrostTask(var Argument: Record "Message Argument ori")
    var
        EmailOutbox: Record "Email Outbox";
        RequestJson: JsonObject;
        OutboxSystemId: Guid;
    begin
        Argument.AssertVersion1();
        Argument.AssertIsLicensed();
        RequestJson := Argument.GetRequestJson();

        if not Argument.TryGetGuidFromJson(RequestJson, 'outboxSystemId', OutboxSystemId) then
            if Argument.SubjectIsGuid() then
                Evaluate(OutboxSystemId, Argument.Subject)
            else
                RaiseParameterError(Argument, "Bifrost Error Code ori"::MissingParameter, MissingOutboxIdErr, 'outboxSystemId', '', GuidExpectedTok, MissingOutboxIdNextStepTok);

        if not EmailOutbox.GetBySystemId(OutboxSystemId) then
            RaiseParameterError(Argument, "Bifrost Error Code ori"::RecordNotFound, StrSubstNo(OutboxNotFoundErr, Format(OutboxSystemId, 0, 4)), 'outboxSystemId', Format(OutboxSystemId, 0, 4), GuidExpectedTok, OutboxNotFoundNextStepTok);
        SendDraft(Argument, EmailOutbox, EmailOutbox.SystemCreatedBy, UserSecurityId());
    end;

    /// <summary>
    /// Sends the draft when the sender may send it, and writes the answer. The creator and the sender are parameters
    /// so that the rule can be tested for more than the one user of a test session.
    /// </summary>
    internal procedure SendDraft(var Argument: Record "Message Argument ori"; var EmailOutbox: Record "Email Outbox"; CreatedBy: Guid; SenderId: Guid)
    var
        Email: Codeunit Email;
        EmailMessage: Codeunit "Email Message";
        ResponseJson: JsonObject;
        OutboxSystemId: Guid;
    begin
        OutboxSystemId := EmailOutbox.SystemId;
        if not CanSend(CreatedBy, SenderId) then
            RaiseParameterError(Argument, "Bifrost Error Code ori"::PermissionDenied, StrSubstNo(NotCreatorErr, SendOthersRoleIdTok), 'outboxSystemId', Format(OutboxSystemId, 0, 4), OwnDraftExpectedTok, StrSubstNo(NotCreatorNextStepTok, SendOthersRoleIdTok));
        EmailMessage.Get(EmailOutbox.GetMessageId());
        Email.Send(EmailMessage);

        ResponseJson.Add('status', 'Success');
        ResponseJson.Add('messageId', Format(EmailOutbox.GetMessageId(), 0, 4));
        ResponseJson.Add('outboxSystemId', Format(OutboxSystemId, 0, 4));
        Argument.SetResponseJson(ResponseJson);
    end;

    // The rule: the creator, a user who is assigned BIFROST EmailSnd ori, or SUPER, in the current company.
    // The creator is SystemCreatedBy: "Email Outbox"."User Security Id" is internal and changes at every save and send.
    // The set assignment is read, never ReadPermission() or effective permissions: SUPER (DATA) would pass those.
    local procedure CanSend(CreatedBy: Guid; SenderId: Guid): Boolean
    var
        AccessControl: Record "Access Control";
        UserPermissions: Codeunit "User Permissions";
        ModuleInfo: ModuleInfo;
        NoAppId: Guid;
    begin
        if (not IsNullGuid(CreatedBy)) and (CreatedBy = SenderId) then
            exit(true);
        NavApp.GetCurrentModuleInfo(ModuleInfo);
        if UserPermissions.HasUserPermissionSetAssigned(SenderId, CompanyName(), SendOthersRoleIdTok, AccessControl.Scope::System, ModuleInfo.Id()) then
            exit(true);
        if UserPermissions.HasUserPermissionSetAssigned(SenderId, CompanyName(), SendOthersRoleIdTok, AccessControl.Scope::Tenant, ModuleInfo.Id()) then
            exit(true);
        exit(UserPermissions.HasUserPermissionSetAssigned(SenderId, CompanyName(), SuperRoleIdTok, AccessControl.Scope::System, NoAppId));
    end;

    /// <summary>
    /// Raises one structured parameter error: the answer carries this code, the parameter, the received value,
    /// what was expected and the next step, instead of BusinessCentralError.
    /// </summary>
    local procedure RaiseParameterError(var Argument: Record "Message Argument ori"; ErrorCode: Enum "Bifrost Error Code ori"; Message: Text; Parameter: Text; Received: Text; Expected: Text; NextStep: Text)
    begin
        Argument.AddError(ErrorCode, Message, Parameter, Received, Expected, NextStep);
        Argument.RaiseCollectedErrors(ErrorCode, Message);
    end;

    var
        SendOthersRoleIdTok: Label 'BIFROST EmailSnd ori', Locked = true;
        SuperRoleIdTok: Label 'SUPER', Locked = true;
        NotCreatorErr: Label 'Only the user who created the draft, or a user with the permission set %1, can send it.', Comment = '%1 = permission set name, is-IS=Aðeins notandinn sem stofnaði drögin, eða notandi með heimildasamstæðuna %1, getur sent þau.';
        NotCreatorNextStepTok: Label 'Ask the user who created the draft to send it, or ask an administrator to assign the permission set %1.', Comment = '%1 = permission set name, is-IS=Biddu notandann sem stofnaði drögin að senda þau, eða biddu kerfisstjóra að úthluta heimildasamstæðunni %1.';
        OwnDraftExpectedTok: Label 'a draft that you may send', Comment = 'is-IS=drög sem þú mátt senda';
        MissingOutboxIdErr: Label '"outboxSystemId" (GUID from Email.Draft.Set response) is required in data or as subject.', Comment = 'is-IS="outboxSystemId" (GUID frá Email.Draft.Set svari) er nauðsynlegt í gögnum eða sem viðfang.';
        GuidExpectedTok: Label 'a GUID', Comment = 'is-IS=GUID-auðkenni';
        MissingOutboxIdNextStepTok: Label 'Send the outboxSystemId from the Email.Draft.Set answer in data.outboxSystemId or as the subject.', Comment = 'is-IS=Sendu outboxSystemId úr svari Email.Draft.Set í data.outboxSystemId eða sem viðfang.';
        OutboxNotFoundErr: Label 'No email draft in the outbox has the SystemId %1.', Comment = '%1 = the GUID received, is-IS=Engin tölvupóstsdrög í úthólfinu hafa SystemId %1.';
        OutboxNotFoundNextStepTok: Label 'Send the outboxSystemId from the Email.Draft.Set answer. A sent draft leaves the outbox.', Comment = 'is-IS=Sendu outboxSystemId úr svari Email.Draft.Set. Send drög fara úr úthólfinu.';
}
