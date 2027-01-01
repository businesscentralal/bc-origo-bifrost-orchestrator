namespace Origo.Bifrost.Orchestrator.Test;

using Microsoft.Foundation.Reporting;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.Vendor;
using Microsoft.Sales.Customer;
using Microsoft.Sales.Document;
using Origo.Bifrost;
using Origo.Bifrost.Orchestrator;
using System.Email;
using System.TestLibraries.Utilities;

/// <summary>
/// Purchase.Order.Send, Sales.Quote.Send and Sales.OrderConfirmation.Send.
/// Happy paths arm the mock and assert no Sent Email row was added. Refusals stop before SendProfile.
/// </summary>
codeunit 96472 "Doc Send Tests ori"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit "Library Assert";
        DispatchHelper: Codeunit "Orch Dispatch Helper ori";
        Mock: Codeunit "Doc Send Mock ori";
        NoChannelProfileTok: Label 'BIF580NONE', Locked = true;
        CheckBeforeResendTok: Label 'If a call gives no answer, check before sending again. Read No. Printed on the document and compare it with the value from before the call. On a sales quote, also read Quote Sent to Customer. With an e-mail profile, also look in Sent Emails, the Email Outbox and Job Queue Entries. No. Printed is a sign, not proof: it also rises when the document is made as a PDF or printed by hand, and a replacement report may not count the print.', Locked = true;
        HelpContextTok: Label '%1, language %2', Locked = true;

    /// <summary>Each send type names its own PDF type. It does not name another document's PDF type.</summary>
    [Test]
    procedure SendTypes_RelatedNamesIncludeTheirOwnPdfType()
    var
        PurchaseRelated: List of [Text];
        QuoteRelated: List of [Text];
        ConfirmationRelated: List of [Text];
    begin
        PurchaseRelated := RelatedNames("Message Type ori"::"Purchase.Order.Send");
        Assert.IsTrue(PurchaseRelated.Contains('Purchase.Order.Pdf'), 'Purchase.Order.Send names Purchase.Order.Pdf');
        Assert.IsFalse(PurchaseRelated.Contains('Sales.Quote.Pdf'), 'Purchase.Order.Send does not name Sales.Quote.Pdf');
        Assert.IsFalse(PurchaseRelated.Contains('Sales.OrderConfirmation.Pdf'), 'Purchase.Order.Send does not name Sales.OrderConfirmation.Pdf');

        QuoteRelated := RelatedNames("Message Type ori"::"Sales.Quote.Send");
        Assert.IsTrue(QuoteRelated.Contains('Sales.Quote.Pdf'), 'Sales.Quote.Send names Sales.Quote.Pdf');
        Assert.IsFalse(QuoteRelated.Contains('Sales.OrderConfirmation.Pdf'), 'Sales.Quote.Send does not name Sales.OrderConfirmation.Pdf');
        Assert.IsFalse(QuoteRelated.Contains('Purchase.Order.Pdf'), 'Sales.Quote.Send does not name Purchase.Order.Pdf');

        ConfirmationRelated := RelatedNames("Message Type ori"::"Sales.OrderConfirmation.Send");
        Assert.IsTrue(ConfirmationRelated.Contains('Sales.OrderConfirmation.Pdf'), 'Sales.OrderConfirmation.Send names Sales.OrderConfirmation.Pdf');
        Assert.IsFalse(ConfirmationRelated.Contains('Sales.Quote.Pdf'), 'Sales.OrderConfirmation.Send does not name Sales.Quote.Pdf');
        Assert.IsFalse(ConfirmationRelated.Contains('Purchase.Order.Pdf'), 'Sales.OrderConfirmation.Send does not name Purchase.Order.Pdf');
    end;

    /// <summary>Selection text names the live PDF type and does not say that type is still pending.</summary>
    [Test]
    procedure SalesSendSelection_NamesLivePdfTypeInBothLanguages()
    var
        Discovery: Interface "Msg Discovery ori";
        PreviousLanguage: Integer;
        EnglishQuote: Text;
        IcelandicQuote: Text;
        EnglishConfirmation: Text;
        IcelandicConfirmation: Text;
    begin
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        Discovery := "Message Type ori"::"Sales.Quote.Send";
        EnglishQuote := Discovery.GetSelectionDescription();
        Discovery := "Message Type ori"::"Sales.OrderConfirmation.Send";
        EnglishConfirmation := Discovery.GetSelectionDescription();
        GlobalLanguage(1039);
        Discovery := "Message Type ori"::"Sales.Quote.Send";
        IcelandicQuote := Discovery.GetSelectionDescription();
        Discovery := "Message Type ori"::"Sales.OrderConfirmation.Send";
        IcelandicConfirmation := Discovery.GetSelectionDescription();
        GlobalLanguage(PreviousLanguage);

        Assert.IsTrue(EnglishQuote.Contains('Sales.Quote.Pdf'), 'en-US quote selection names Sales.Quote.Pdf');
        Assert.IsFalse(EnglishQuote.Contains('when that type is available'), 'en-US quote selection does not say the PDF type is pending');
        Assert.IsFalse(EnglishQuote.Contains('Sales.OrderConfirmation.Pdf'), 'en-US quote selection does not name the order confirmation PDF');
        Assert.IsTrue(IcelandicQuote.Contains('Sales.Quote.Pdf'), 'is-IS quote selection names Sales.Quote.Pdf');
        Assert.IsFalse(IcelandicQuote.Contains('þegar sú tegund er tiltæk'), 'is-IS quote selection does not say the PDF type is pending');
        Assert.AreNotEqual(EnglishQuote, IcelandicQuote, 'quote selection has an is-IS translation');

        Assert.IsTrue(EnglishConfirmation.Contains('Sales.OrderConfirmation.Pdf'), 'en-US confirmation selection names Sales.OrderConfirmation.Pdf');
        Assert.IsFalse(EnglishConfirmation.Contains('when that type is available'), 'en-US confirmation selection does not say the PDF type is pending');
        Assert.IsFalse(EnglishConfirmation.Contains('Sales.Quote.Pdf'), 'en-US confirmation selection does not name the quote PDF');
        Assert.IsTrue(IcelandicConfirmation.Contains('Sales.OrderConfirmation.Pdf'), 'is-IS confirmation selection names Sales.OrderConfirmation.Pdf');
        Assert.IsFalse(IcelandicConfirmation.Contains('þegar sú tegund er tiltæk'), 'is-IS confirmation selection does not say the PDF type is pending');
        Assert.AreNotEqual(EnglishConfirmation, IcelandicConfirmation, 'confirmation selection has an is-IS translation');
    end;

    /// <summary>Purchase-order help translates its chapters while preserving profile source wire values.</summary>
    [Test]
    procedure Scenario_AC04_PurchaseOrderHelp_TranslatesChapters()
    begin
        VerifyHelpTranslations("Message Type ori"::"Purchase.Order.Send", 'Vendor');
    end;

    /// <summary>Quote help translates its chapters while preserving profile source wire values.</summary>
    [Test]
    procedure Scenario_AC04_SalesQuoteHelp_TranslatesChapters()
    begin
        VerifyHelpTranslations("Message Type ori"::"Sales.Quote.Send", 'Customer');
    end;

    /// <summary>Order-confirmation help translates its chapters while preserving profile source wire values.</summary>
    [Test]
    procedure Scenario_AC04_OrderConfirmationHelp_TranslatesChapters()
    begin
        VerifyHelpTranslations("Message Type ori"::"Sales.OrderConfirmation.Send", 'Customer');
    end;

    [Test]
    procedure PurchaseOrderSend_VendorProfileWithoutChannelIsRefused()
    var
        Vendor: Record Vendor;
        PurchaseHeader: Record "Purchase Header";
    begin
        // [SCENARIO #580 AC1, AC2] The vendor's profile has every channel off: refused, nothing sent
        CreateVendor(Vendor);
        CreateNoChannelProfile();
        Vendor."Document Sending Profile" := NoChannelProfileTok;
        Vendor.Modify(true);
        CreatePurchaseOrder(PurchaseHeader, Vendor."No.");

        AssertNoChannelRefusal("Message Type ori"::"Purchase.Order.Send", '{"documentNo":"' + PurchaseHeader."No." + '"}');
    end;

    [Test]
    procedure SalesQuoteSend_CustomerProfileWithoutChannelKeepsQuoteSent()
    var
        Customer: Record Customer;
        SalesHeader: Record "Sales Header";
        SentToCustomer: DateTime;
    begin
        // [SCENARIO #580 AC1, AC2] The customer's profile has every channel off: the quote keeps Quote Sent to Customer
        CreateCustomer(Customer);
        CreateNoChannelProfile();
        Customer."Document Sending Profile" := NoChannelProfileTok;
        Customer.Modify(true);
        CreateSalesDocument(SalesHeader, SalesHeader."Document Type"::Quote, Customer."No.");
        SentToCustomer := CreateDateTime(DMY2Date(2, 1, 2020), 120000T);
        SalesHeader."Quote Sent to Customer" := SentToCustomer;
        SalesHeader.Modify(false);

        AssertNoChannelRefusal("Message Type ori"::"Sales.Quote.Send", '{"documentNo":"' + SalesHeader."No." + '"}');

        SalesHeader.Get(SalesHeader."Document Type", SalesHeader."No.");
        Assert.AreEqual(SentToCustomer, SalesHeader."Quote Sent to Customer", 'Quote Sent to Customer is unchanged');
    end;

    [Test]
    procedure SalesOrderConfirmationSend_DefaultProfileWithoutChannelIsRefused()
    var
        Customer: Record Customer;
        SalesHeader: Record "Sales Header";
        Profile: Record "Document Sending Profile";
        PreviousDefault: Record "Document Sending Profile";
    begin
        // [SCENARIO #580 AC1, AC2] The Default profile has every channel off: refused, no fallback
        CreateCustomer(Customer);
        CreateNoChannelProfile();
        CreateSalesDocument(SalesHeader, SalesHeader."Document Type"::Order, Customer."No.");
        PreviousDefault.SetRange(Default, true);
        PreviousDefault.FindFirst();
        Profile.Get(NoChannelProfileTok);
        Profile.Validate(Default, true);
        Profile.Modify(true);

        AssertNoChannelRefusal("Message Type ori"::"Sales.OrderConfirmation.Send", '{"documentNo":"' + SalesHeader."No." + '"}');

        PreviousDefault.Get(PreviousDefault.Code);
        PreviousDefault.Validate(Default, true);
        PreviousDefault.Modify(true);
    end;

    [Test]
    procedure SalesQuoteSend_RequestProfileWithoutChannelIsRefused()
    var
        Customer: Record Customer;
        SalesHeader: Record "Sales Header";
    begin
        // [SCENARIO #580 AC1, AC2] A profile from the request with every channel off is refused, not replaced by another
        CreateCustomer(Customer);
        CreateNoChannelProfile();
        CreateSalesDocument(SalesHeader, SalesHeader."Document Type"::Quote, Customer."No.");

        AssertNoChannelRefusal("Message Type ori"::"Sales.Quote.Send",
            '{"documentNo":"' + SalesHeader."No." + '","documentSendingProfile":"' + NoChannelProfileTok + '"}');

        SalesHeader.Get(SalesHeader."Document Type", SalesHeader."No.");
        Assert.AreEqual(0DT, SalesHeader."Quote Sent to Customer", 'Quote Sent to Customer stays empty');
    end;

    /// <summary>The help of the three types lists the refusal, and Sales.Quote.Send says that it fills in Quote Sent to Customer.</summary>
    [Test]
    procedure SendHelp_NamesNoChannelRefusalAndQuoteSent()
    var
        MessageTypes: List of [Enum "Message Type ori"];
        MessageType: Enum "Message Type ori";
        ContractInterface: Interface "Msg Contract ori";
        Errors: JsonArray;
        ErrorsText: Text;
        Notes: Text;
    begin
        // [SCENARIO #580 AC3]
        MessageTypes.Add("Message Type ori"::"Purchase.Order.Send");
        MessageTypes.Add("Message Type ori"::"Sales.Quote.Send");
        MessageTypes.Add("Message Type ori"::"Sales.OrderConfirmation.Send");
        foreach MessageType in MessageTypes do begin
            ContractInterface := MessageType;
            Clear(Errors);
            ContractInterface.GetErrors(Errors);
            Errors.WriteTo(ErrorsText);
            Assert.IsTrue(ErrorsText.Contains('has no channel turned on, so nothing can be sent.'), 'errors list the refusal: ' + Format(MessageType));
            ContractInterface.GetNotes(Notes);
            Assert.IsTrue(Notes.Contains('A profile with no channel turned on'), 'notes name the refusal: ' + Format(MessageType));
            Assert.AreEqual(MessageType = "Message Type ori"::"Sales.Quote.Send", Notes.Contains('sets Quote Sent to Customer'), 'Quote Sent to Customer note: ' + Format(MessageType));
        end;
    end;

    /// <summary>The notes tell a caller without an answer what to check before sending again, in both languages.</summary>
    [Test]
    procedure SendHelp_TellsToCheckBeforeSendingAgain()
    var
        MessageTypes: List of [Enum "Message Type ori"];
        MessageType: Enum "Message Type ori";
        PreviousLanguage: Integer;
    begin
        // [SCENARIO #614 AC1-AC3] Sending again stays intended: idempotent is false and the help says how to check first.
        MessageTypes.Add("Message Type ori"::"Purchase.Order.Send");
        MessageTypes.Add("Message Type ori"::"Sales.Quote.Send");
        MessageTypes.Add("Message Type ori"::"Sales.OrderConfirmation.Send");
        PreviousLanguage := GlobalLanguage();
        foreach MessageType in MessageTypes do begin
            GlobalLanguage(1033);
            AssertCheckBeforeResendHelp(MessageType);
            GlobalLanguage(1039);
            AssertCheckBeforeResendHelp(MessageType);
        end;
        GlobalLanguage(PreviousLanguage);
    end;

    local procedure AssertCheckBeforeResendHelp(MessageType: Enum "Message Type ori")
    var
        ContractInterface: Interface "Msg Contract ori";
        Effect: JsonObject;
        Context: Text;
        Notes: Text;
    begin
        Context := StrSubstNo(HelpContextTok, MessageType, GlobalLanguage());
        ContractInterface := MessageType;
        ContractInterface.GetNotes(Notes);
        Assert.IsTrue(Notes.Contains(CheckBeforeResendTok), 'notes say what to check before sending again: ' + Context);
        // The sentence is translated in 1039, so its English text is checked in 1033 only.
        if GlobalLanguage() = 1033 then
            Assert.IsTrue(Notes.Contains('A retry sends again.'), 'notes say that a retry sends again: ' + Context);
        ContractInterface.GetEffect(Effect);
        Assert.IsFalse(Effect.GetBoolean('idempotent'), 'idempotent stays false: ' + Context);
    end;

    local procedure CreateNoChannelProfile()
    var
        DocumentSendingProfile: Record "Document Sending Profile";
    begin
        // Another profile first: the first profile of a company becomes the default.
        CreateProfile('BIF94MAIL', false);
        if DocumentSendingProfile.Get(NoChannelProfileTok) then
            exit;
        DocumentSendingProfile.Init();
        DocumentSendingProfile.Code := NoChannelProfileTok;
        DocumentSendingProfile.Insert(true);
    end;

    local procedure AssertNoChannelRefusal(MessageType: Enum "Message Type ori"; DataJson: Text)
    var
        SentBefore: Integer;
        OutboxBefore: Integer;
    begin
        Mock.Disarm();
        SentBefore := SentEmailCount();
        OutboxBefore := EmailOutboxCount();
        AssertNoChannelAnswer(MessageType, DataJson, 1033,
            'Document Sending Profile "BIF580NONE" has no channel turned on, so nothing can be sent.',
            'Send documentSendingProfile with a profile that has a channel turned on: E-Mail, Printer or Electronic Document. Nothing was sent.');
        AssertNoChannelAnswer(MessageType, DataJson, 1039,
            'Engin sendingarleið er virk í forstillingu skjalasendingar "BIF580NONE" og því er ekkert hægt að senda.',
            'Sendu documentSendingProfile með forstillingu sem hefur virka sendingarleið: tölvupóst, prentara eða rafrænt skjal. Ekkert var sent.');
        Assert.IsFalse(Mock.WasCaptured(), 'Nothing was sent');
        Assert.AreEqual(SentBefore, SentEmailCount(), 'No Sent Email row');
        Assert.AreEqual(OutboxBefore, EmailOutboxCount(), 'No Email Outbox row');
    end;

    local procedure AssertNoChannelAnswer(MessageType: Enum "Message Type ori"; DataJson: Text; LanguageId: Integer; ExpectedError: Text; ExpectedNextStep: Text)
    var
        TempArgument: Record "Message Argument ori" temporary;
        RequestJson: JsonObject;
        ResponseJson: JsonObject;
        Token: JsonToken;
    begin
        TempArgument.Insert();
        RequestJson.ReadFrom(DataJson);
        TempArgument.SetRequestJson(RequestJson);
        DispatchHelper.ExecuteInLanguage(MessageType, TempArgument, LanguageId);
        ResponseJson := TempArgument.GetResponseJson();
        AssertErrorCode(ResponseJson, 'PreconditionFailed');
        ResponseJson.Get('error', Token);
        Assert.AreEqual(ExpectedError, Token.AsValue().AsText(), 'Error text');
        ResponseJson.Get('nextStep', Token);
        Assert.AreEqual(ExpectedNextStep, Token.AsValue().AsText(), 'nextStep');
        Assert.IsTrue(ResponseJson.Get('parameter', Token), 'parameter');
        Assert.AreEqual('documentSendingProfile', Token.AsValue().AsText(), 'parameter name');
        Assert.IsTrue(ResponseJson.Get('received', Token), ResponseJsonText(ResponseJson));
        Assert.AreEqual(NoChannelProfileTok, Token.AsValue().AsText(), 'received value');
    end;

    local procedure EmailOutboxCount(): Integer
    var
        EmailOutbox: Record "Email Outbox";
    begin
        exit(EmailOutbox.Count());
    end;

    [Test]
    procedure PurchaseOrderSend_HappyPathIsMockedAndSendsNoEmail()
    var
        Vendor: Record Vendor;
        PurchaseHeader: Record "Purchase Header";
        TempArgument: Record "Message Argument ori" temporary;
        SentBefore: Integer;
    begin
        // [SCENARIO #94] A purchase order send resolves the request profile and does not transmit e-mail
        CreateVendor(Vendor);
        CreateProfile('BIF94MAIL', false);
        CreatePurchaseOrder(PurchaseHeader, Vendor."No.");
        Mock.Arm();
        SentBefore := SentEmailCount();

        Dispatch(TempArgument, "Message Type ori"::"Purchase.Order.Send",
            '{"documentNo":"' + PurchaseHeader."No." + '","documentSendingProfile":"BIF94MAIL"}', '');

        AssertSuccess(TempArgument, 'PurchaseOrder', 'BIF94MAIL', 'Request');
        Assert.IsTrue(Mock.WasCaptured(), 'Send was mocked');
        Assert.AreEqual('PurchaseOrder', Mock.CapturedKind(), 'Kind');
        Assert.AreEqual(PurchaseHeader."No.", Mock.CapturedNo(), 'Document no.');
        Assert.AreEqual(SentBefore, SentEmailCount(), 'No e-mail was sent');
        Mock.Disarm();
    end;

    [Test]
    procedure SalesQuoteSend_BySystemIdIsMocked()
    var
        Customer: Record Customer;
        SalesHeader: Record "Sales Header";
        TempArgument: Record "Message Argument ori" temporary;
        SentBefore: Integer;
    begin
        // [SCENARIO #94] A sales quote send accepts the SystemId and does not transmit e-mail
        CreateCustomer(Customer);
        CreateProfile('BIF94MAIL', false);
        CreateSalesDocument(SalesHeader, SalesHeader."Document Type"::Quote, Customer."No.");
        Mock.Arm();
        SentBefore := SentEmailCount();

        Dispatch(TempArgument, "Message Type ori"::"Sales.Quote.Send",
            '{"documentSendingProfile":"BIF94MAIL"}', Format(SalesHeader.SystemId, 0, 4));

        AssertSuccess(TempArgument, 'SalesQuote', 'BIF94MAIL', 'Request');
        Assert.AreEqual(SalesHeader."No.", Mock.CapturedNo(), 'Document no.');
        Assert.AreEqual(SentBefore, SentEmailCount(), 'No e-mail was sent');
        Mock.Disarm();
    end;

    [Test]
    procedure SalesOrderConfirmationSend_HappyPathIsMocked()
    var
        Customer: Record Customer;
        SalesHeader: Record "Sales Header";
        TempArgument: Record "Message Argument ori" temporary;
        SentBefore: Integer;
    begin
        // [SCENARIO #94] A sales order confirmation send resolves the request profile and does not transmit e-mail
        CreateCustomer(Customer);
        CreateProfile('BIF94MAIL', false);
        CreateSalesDocument(SalesHeader, SalesHeader."Document Type"::Order, Customer."No.");
        Mock.Arm();
        SentBefore := SentEmailCount();

        Dispatch(TempArgument, "Message Type ori"::"Sales.OrderConfirmation.Send",
            '{"orderNo":"' + SalesHeader."No." + '","documentSendingProfile":"BIF94MAIL"}', '');

        AssertSuccess(TempArgument, 'SalesOrderConfirmation', 'BIF94MAIL', 'Request');
        Assert.AreEqual('SalesOrderConfirmation', Mock.CapturedKind(), 'Kind');
        Assert.AreEqual(SentBefore, SentEmailCount(), 'No e-mail was sent');
        Mock.Disarm();
    end;

    [Test]
    procedure SalesOrderConfirmationSend_UnknownDocumentIsRecordNotFound()
    var
        TempArgument: Record "Message Argument ori" temporary;
        ResponseJson: JsonObject;
    begin
        // [SCENARIO #94] An unknown sales order is RecordNotFound and nothing is sent
        Mock.Disarm();
        Dispatch(TempArgument, "Message Type ori"::"Sales.OrderConfirmation.Send", '{"documentNo":"BIF94-NONE"}', '');
        ResponseJson := TempArgument.GetResponseJson();
        AssertErrorCode(ResponseJson, 'RecordNotFound');
        Assert.IsFalse(Mock.WasCaptured(), 'Unknown document was not sent');
    end;

    [Test]
    procedure UnknownDocumentNamesTheDocumentInBothLanguages()
    begin
        // [SCENARIO #508] The send refusals name the document in the language of the call; nothing is sent
        Mock.Disarm();
        AssertSendNotFoundText("Message Type ori"::"Purchase.Order.Send", 1033, 'Purchase order BIF508-NONE was not found.');
        AssertSendNotFoundText("Message Type ori"::"Purchase.Order.Send", 1039, 'Innkaupapöntun BIF508-NONE fannst ekki.');
        AssertSendNotFoundText("Message Type ori"::"Sales.OrderConfirmation.Send", 1033, 'Sales order BIF508-NONE was not found.');
        AssertSendNotFoundText("Message Type ori"::"Sales.OrderConfirmation.Send", 1039, 'Sölupöntun BIF508-NONE fannst ekki.');
        AssertSendNotFoundText("Message Type ori"::"Sales.Quote.Send", 1033, 'Sales quote BIF508-NONE was not found.');
        AssertSendNotFoundText("Message Type ori"::"Sales.Quote.Send", 1039, 'Sölutilboð BIF508-NONE fannst ekki.');
        Assert.IsFalse(Mock.WasCaptured(), 'Unknown document was not sent');
    end;

    local procedure AssertSendNotFoundText(MessageType: Enum "Message Type ori"; LanguageId: Integer; ExpectedError: Text)
    var
        TempArgument: Record "Message Argument ori" temporary;
        RequestJson: JsonObject;
        ResponseJson: JsonObject;
        Token: JsonToken;
    begin
        TempArgument.Insert();
        RequestJson.Add('documentNo', 'BIF508-NONE');
        TempArgument.SetRequestJson(RequestJson);
        DispatchHelper.ExecuteInLanguage(MessageType, TempArgument, LanguageId);
        ResponseJson := TempArgument.GetResponseJson();
        AssertErrorCode(ResponseJson, 'RecordNotFound');
        ResponseJson.Get('error', Token);
        Assert.AreEqual(ExpectedError, Token.AsValue().AsText(), 'Error text');
    end;

    [Test]
    procedure PurchaseOrderSend_UnknownProfileIsRecordNotFound()
    var
        Vendor: Record Vendor;
        PurchaseHeader: Record "Purchase Header";
        TempArgument: Record "Message Argument ori" temporary;
        ResponseJson: JsonObject;
    begin
        // [SCENARIO #94] An unknown document sending profile is RecordNotFound before send
        CreateVendor(Vendor);
        CreatePurchaseOrder(PurchaseHeader, Vendor."No.");
        Mock.Disarm();
        Dispatch(TempArgument, "Message Type ori"::"Purchase.Order.Send",
            '{"documentNo":"' + PurchaseHeader."No." + '","documentSendingProfile":"BIF94-NO"}', '');
        ResponseJson := TempArgument.GetResponseJson();
        AssertErrorCode(ResponseJson, 'RecordNotFound');
        Assert.IsFalse(Mock.WasCaptured(), 'Unknown profile was not sent');
    end;

    [Test]
    procedure SalesQuoteSend_DiskProfileIsPreconditionFailed()
    var
        Customer: Record Customer;
        SalesHeader: Record "Sales Header";
        TempArgument: Record "Message Argument ori" temporary;
        ResponseJson: JsonObject;
    begin
        // [SCENARIO #94] A profile that saves to disk is refused before send
        CreateCustomer(Customer);
        CreateProfile('BIF94DISK', true);
        CreateSalesDocument(SalesHeader, SalesHeader."Document Type"::Quote, Customer."No.");
        Mock.Disarm();
        Dispatch(TempArgument, "Message Type ori"::"Sales.Quote.Send",
            '{"quoteNo":"' + SalesHeader."No." + '","documentSendingProfile":"BIF94DISK"}', '');
        ResponseJson := TempArgument.GetResponseJson();
        AssertErrorCode(ResponseJson, 'PreconditionFailed');
        Assert.IsFalse(Mock.WasCaptured(), 'Disk profile was not sent');
    end;

    [Test]
    procedure PurchaseOrderSend_ProfileTooLongIsInvalidParameterFormat()
    var
        Vendor: Record Vendor;
        PurchaseHeader: Record "Purchase Header";
        TempArgument: Record "Message Argument ori" temporary;
        ResponseJson: JsonObject;
    begin
        // [SCENARIO #94] A profile code longer than 20 characters is refused and never cut
        CreateVendor(Vendor);
        CreatePurchaseOrder(PurchaseHeader, Vendor."No.");
        Mock.Disarm();
        Dispatch(TempArgument, "Message Type ori"::"Purchase.Order.Send",
            '{"documentNo":"' + PurchaseHeader."No." + '","documentSendingProfile":"BIF94-PROFILE-CODE-TOO-LONG"}', '');
        ResponseJson := TempArgument.GetResponseJson();
        AssertErrorCode(ResponseJson, 'InvalidParameterFormat');
        Assert.IsFalse(Mock.WasCaptured(), 'Overlong profile was not sent');
    end;

    [Test]
    procedure SalesQuoteSend_MissingEmailIsPreconditionFailed()
    var
        Customer: Record Customer;
        SalesHeader: Record "Sales Header";
        TempArgument: Record "Message Argument ori" temporary;
        ResponseJson: JsonObject;
    begin
        // [SCENARIO #94] An e-mail profile with no customer e-mail is refused before send
        CreateCustomer(Customer);
        Customer."E-Mail" := '';
        Customer.Modify(true);
        CreateProfile('BIF94MAIL', false);
        CreateSalesDocument(SalesHeader, SalesHeader."Document Type"::Quote, Customer."No.");
        Mock.Disarm();
        Dispatch(TempArgument, "Message Type ori"::"Sales.Quote.Send",
            '{"documentNo":"' + SalesHeader."No." + '","documentSendingProfile":"BIF94MAIL"}', '');
        ResponseJson := TempArgument.GetResponseJson();
        AssertErrorCode(ResponseJson, 'PreconditionFailed');
        Assert.IsFalse(Mock.WasCaptured(), 'Missing e-mail was not sent');
    end;

    /// <summary>Checks the real help contract in both supported languages, including stable machine values.</summary>
    local procedure VerifyHelpTranslations(MessageType: Enum "Message Type ori"; PartySource: Text)
    var
        ContractMgt: Codeunit "Msg Contract Mgt ori";
        ContractInterface: Interface "Msg Contract ori";
        EnglishContract: JsonObject;
        IcelandicContract: JsonObject;
        CanonicalEnglish: JsonObject;
        CanonicalIcelandic: JsonObject;
        EnglishChapter: JsonToken;
        IcelandicChapter: JsonToken;
        Field: JsonToken;
        Name: JsonToken;
        Allowed: JsonToken;
        ExpectedSources: JsonArray;
        EnglishOverview: Text;
        IcelandicOverview: Text;
        EnglishNotes: Text;
        IcelandicNotes: Text;
        EnglishText: Text;
        IcelandicText: Text;
        ChapterName: Text;
        ChapterNames: List of [Text];
        PreviousLanguage: Integer;
    begin
        // [SCENARIO #94 AC04] Declared help resources are bilingual. Foundation #777 deliberately
        // renders the public structured contract in English regardless of the session language.
        ContractInterface := MessageType;
        PreviousLanguage := GlobalLanguage();
        GlobalLanguage(1033);
        EnglishContract := ReadDeclaredChapters(MessageType);
        ContractMgt.GetContract(MessageType, CanonicalEnglish);
        ContractInterface.GetOverview(EnglishOverview);
        ContractInterface.GetNotes(EnglishNotes);
        GlobalLanguage(1039);
        IcelandicContract := ReadDeclaredChapters(MessageType);
        ContractMgt.GetContract(MessageType, CanonicalIcelandic);
        ContractInterface.GetOverview(IcelandicOverview);
        ContractInterface.GetNotes(IcelandicNotes);
        GlobalLanguage(PreviousLanguage);

        CanonicalEnglish.WriteTo(EnglishText);
        CanonicalIcelandic.WriteTo(IcelandicText);
        Assert.AreEqual(EnglishText, IcelandicText, 'Foundation keeps the structured wire contract in canonical English');

        ChapterNames.Add('envelope');
        ChapterNames.Add('target');
        ChapterNames.Add('parameters');
        ChapterNames.Add('response');
        ChapterNames.Add('errors');
        ChapterNames.Add('effect');
        ChapterNames.Add('related');
        ChapterNames.Add('workflow');
        ChapterNames.Add('examples');
        foreach ChapterName in ChapterNames do begin
            Assert.IsTrue(EnglishContract.Get(ChapterName, EnglishChapter), 'English ' + ChapterName);
            Assert.IsTrue(IcelandicContract.Get(ChapterName, IcelandicChapter), 'Icelandic ' + ChapterName);
            EnglishChapter.WriteTo(EnglishText);
            IcelandicChapter.WriteTo(IcelandicText);
            Assert.AreNotEqual(EnglishText, IcelandicText, ChapterName + ' prose has an is-IS translation');
        end;
        Assert.AreNotEqual(EnglishOverview, IcelandicOverview, 'Overview has an is-IS translation');
        Assert.AreNotEqual(EnglishNotes, IcelandicNotes, 'Notes have an is-IS translation');
        ExpectedSources.Add('Request');
        ExpectedSources.Add(PartySource);
        ExpectedSources.Add('Default');
        ExpectedSources.WriteTo(EnglishText);
        IcelandicContract.Get('response', IcelandicChapter);
        IcelandicChapter.AsObject().Get('fields', Allowed);
        foreach Field in Allowed.AsArray() do begin
            Field.AsObject().Get('name', Name);
            if Name.AsValue().AsText() = 'documentSendingProfileSource' then begin
                Assert.IsTrue(Field.AsObject().Get('allowed', Allowed), 'Profile sources are declared');
                Allowed.WriteTo(IcelandicText);
                Assert.AreEqual(EnglishText, IcelandicText, 'Machine profile sources are never translated');
                exit;
            end;
        end;
        Assert.Fail('Profile source response field was not found');
    end;

    local procedure RelatedNames(MessageType: Enum "Message Type ori") Names: List of [Text]
    var
        Contract: Interface "Msg Contract ori";
        Related: JsonArray;
        Entry: JsonToken;
        NameToken: JsonToken;
    begin
        Contract := MessageType;
        Contract.GetRelated(Related);
        foreach Entry in Related do begin
            Entry.AsObject().Get('name', NameToken);
            Names.Add(NameToken.AsValue().AsText());
        end;
    end;

    /// <summary>Reads each declared chapter without overriding the caller's language.</summary>
    local procedure ReadDeclaredChapters(MessageType: Enum "Message Type ori") Chapters: JsonObject
    var
        Contract: Interface "Msg Contract ori";
        ObjectChapter: JsonObject;
        ArrayChapter: JsonArray;
    begin
        Contract := MessageType;
        Contract.GetEnvelope(ObjectChapter);
        Chapters.Add('envelope', ObjectChapter);
        Contract.GetTarget(ArrayChapter);
        Chapters.Add('target', ArrayChapter);
        Clear(ArrayChapter);
        Contract.GetParameters(ArrayChapter);
        Chapters.Add('parameters', ArrayChapter);
        Clear(ObjectChapter);
        Contract.GetResponse(ObjectChapter);
        Chapters.Add('response', ObjectChapter);
        Clear(ArrayChapter);
        Contract.GetErrors(ArrayChapter);
        Chapters.Add('errors', ArrayChapter);
        Clear(ObjectChapter);
        Contract.GetEffect(ObjectChapter);
        Chapters.Add('effect', ObjectChapter);
        Clear(ArrayChapter);
        Contract.GetRelated(ArrayChapter);
        Chapters.Add('related', ArrayChapter);
        Clear(ObjectChapter);
        Contract.GetWorkflow(ObjectChapter);
        Chapters.Add('workflow', ObjectChapter);
        Clear(ArrayChapter);
        Contract.GetExamples(ArrayChapter);
        Chapters.Add('examples', ArrayChapter);
    end;

    local procedure Dispatch(var TempArgument: Record "Message Argument ori" temporary; MessageType: Enum "Message Type ori"; DataJson: Text; Subject: Text)
    var
        RequestJson: JsonObject;
    begin
        TempArgument.Init();
        TempArgument.Subject := CopyStr(Subject, 1, MaxStrLen(TempArgument.Subject));
        TempArgument.Insert();
        RequestJson.ReadFrom(DataJson);
        TempArgument.SetRequestJson(RequestJson);
        DispatchHelper.Execute(MessageType, TempArgument);
    end;

    local procedure AssertSuccess(var TempArgument: Record "Message Argument ori" temporary; DocumentTypeText: Text; ProfileCode: Code[20]; Source: Text)
    var
        ResponseJson: JsonObject;
        Token: JsonToken;
    begin
        ResponseJson := TempArgument.GetResponseJson();
        Assert.IsTrue(ResponseJson.Get('status', Token), 'status');
        Assert.AreEqual('Success', Token.AsValue().AsText(), ResponseJsonText(ResponseJson));
        Assert.IsTrue(ResponseJson.Get('documentType', Token), 'documentType');
        Assert.AreEqual(DocumentTypeText, Token.AsValue().AsText(), 'documentType value');
        Assert.IsTrue(ResponseJson.Get('documentSendingProfileCode', Token), 'profile');
        Assert.AreEqual(ProfileCode, Token.AsValue().AsText(), 'profile value');
        Assert.IsTrue(ResponseJson.Get('documentSendingProfileSource', Token), 'source');
        Assert.AreEqual(Source, Token.AsValue().AsText(), 'source value');
        Assert.IsFalse(ResponseJson.Get('nextStep', Token), 'success has no nextStep');
    end;

    local procedure AssertErrorCode(ResponseJson: JsonObject; ExpectedCode: Text)
    var
        Token: JsonToken;
    begin
        Assert.IsTrue(ResponseJson.Get('status', Token), 'status');
        Assert.AreEqual('Error', Token.AsValue().AsText(), ResponseJsonText(ResponseJson));
        Assert.IsTrue(ResponseJson.Get('code', Token), 'code');
        Assert.AreEqual(ExpectedCode, Token.AsValue().AsText(), ResponseJsonText(ResponseJson));
        Assert.IsTrue(ResponseJson.Get('nextStep', Token), 'nextStep');
        Assert.AreNotEqual('', Token.AsValue().AsText(), 'nextStep text');
    end;

    local procedure ResponseJsonText(ResponseJson: JsonObject): Text
    var
        Result: Text;
    begin
        ResponseJson.WriteTo(Result);
        exit(Result);
    end;

    local procedure CreateCustomer(var Customer: Record Customer)
    var
        LibrarySales: Codeunit "Library - Sales";
    begin
        LibrarySales.CreateCustomer(Customer);
        Customer.Validate("E-Mail", 'bif94@example.com');
        Customer.Modify(true);
    end;

    local procedure CreateVendor(var Vendor: Record Vendor)
    var
        LibraryPurchase: Codeunit "Library - Purchase";
    begin
        LibraryPurchase.CreateVendor(Vendor);
        Vendor.Validate("E-Mail", 'bif94@example.com');
        Vendor.Modify(true);
    end;

    local procedure CreateSalesDocument(var SalesHeader: Record "Sales Header"; DocumentType: Enum "Sales Document Type"; CustomerNo: Code[20])
    var
        LibrarySales: Codeunit "Library - Sales";
    begin
        LibrarySales.CreateSalesHeader(SalesHeader, DocumentType, CustomerNo);
    end;

    local procedure CreatePurchaseOrder(var PurchaseHeader: Record "Purchase Header"; VendorNo: Code[20])
    var
        LibraryPurchase: Codeunit "Library - Purchase";
    begin
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Order, VendorNo);
    end;

    local procedure CreateProfile(ProfileCode: Code[20]; Disk: Boolean)
    var
        DocumentSendingProfile: Record "Document Sending Profile";
        Exists: Boolean;
    begin
        // The first profile in the company becomes the default. A later test in this codeunit
        // cannot delete that row ("You cannot delete the default rule"), so an existing code is updated.
        Exists := DocumentSendingProfile.Get(ProfileCode);
        if not Exists then begin
            DocumentSendingProfile.Init();
            DocumentSendingProfile.Code := ProfileCode;
        end;
        DocumentSendingProfile.Description := ProfileCode;
        DocumentSendingProfile."E-Mail" := DocumentSendingProfile."E-Mail"::"Yes (Use Default Settings)";
        if Disk then
            DocumentSendingProfile.Disk := DocumentSendingProfile.Disk::PDF
        else
            DocumentSendingProfile.Disk := DocumentSendingProfile.Disk::No;
        if Exists then
            DocumentSendingProfile.Modify(true)
        else
            DocumentSendingProfile.Insert(true);
    end;

    local procedure SentEmailCount(): Integer
    var
        SentEmail: Record "Sent Email";
    begin
        exit(SentEmail.Count());
    end;

    [Test]
    procedure M19_QuoteSend_Refused()
    var
        Customer: Record Customer;
        SalesHeader: Record "Sales Header";
        Refusal: Codeunit "Orch Dispatch Helper ori";
    begin
        // Issue #529: a caller without the right is refused; the same caller with only that right gets past it.
        CreateCustomer(Customer);
        CreateSalesDocument(SalesHeader, SalesHeader."Document Type"::Quote, Customer."No.");
        Refusal.ProtectValue(SalesHeader."Sell-to Customer No.");
        Refusal.ProtectValue(Customer."E-Mail");
        Refusal.AssertRefused("Message Type ori"::"Sales.Quote.Send", '{"quoteNo":"' + SalesHeader."No." + '"}', Database::"Sales Header", true, 'Orch T Sales ori', '{"quoteNo":"ORCH529-NONE"}', '"RecordNotFound"');
        SalesHeader.Delete(true);
    end;

    [Test]
    procedure M19_OrderConfSend_Refused()
    var
        Customer: Record Customer;
        SalesHeader: Record "Sales Header";
        Refusal: Codeunit "Orch Dispatch Helper ori";
    begin
        // Issue #529: a caller without the right is refused; the same caller with only that right gets past it.
        CreateCustomer(Customer);
        CreateSalesDocument(SalesHeader, SalesHeader."Document Type"::Order, Customer."No.");
        Refusal.ProtectValue(SalesHeader."Sell-to Customer No.");
        Refusal.ProtectValue(Customer."E-Mail");
        Refusal.AssertRefused("Message Type ori"::"Sales.OrderConfirmation.Send", '{"orderNo":"' + SalesHeader."No." + '"}', Database::"Sales Header", true, 'Orch T Sales ori', '{"orderNo":"ORCH529-NONE"}', '"RecordNotFound"');
        SalesHeader.Delete(true);
    end;

    [Test]
    procedure M19_PurchOrderSend_Refused()
    var
        Vendor: Record Vendor;
        PurchaseHeader: Record "Purchase Header";
        Refusal: Codeunit "Orch Dispatch Helper ori";
    begin
        // Issue #529: a caller without the right is refused; the same caller with only that right gets past it.
        CreateVendor(Vendor);
        CreatePurchaseOrder(PurchaseHeader, Vendor."No.");
        Refusal.ProtectValue(PurchaseHeader."Buy-from Vendor No.");
        Refusal.ProtectValue(Vendor."E-Mail");
        Refusal.AssertRefused("Message Type ori"::"Purchase.Order.Send", '{"documentNo":"' + PurchaseHeader."No." + '"}', Database::"Purchase Header", true, 'Orch T Purch ori', '{"documentNo":"ORCH529-NONE"}', '"RecordNotFound"');
        PurchaseHeader.Delete(true);
    end;
}
