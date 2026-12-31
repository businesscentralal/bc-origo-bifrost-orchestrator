namespace Origo.Bifrost.Orchestrator;

using Microsoft.Foundation.Reporting;
using Microsoft.Purchases.Vendor;
using Microsoft.Sales.Customer;
using Origo.Bifrost;

/// <summary>Set Up Event: leads the user from an event to a line that starts a playbook. Codeunit "Playbook Event Guide ori" does the work.</summary>
page 10035487 "Playbook Event Guide ori"
{
    ApplicationArea = All;
    Caption = 'Set Up Event', Comment = 'is-IS=Setja upp atburð';
    ContextSensitiveHelpPage = 'playbooks';
    Extensible = false;
    PageType = NavigatePage;

    layout
    {
        area(Content)
        {
            group(EventStep)
            {
                ShowCaption = false;
                Visible = CurrentStep = EventStepNo;

                // The client shows the caption of an inner group only.
                group(EventHeader)
                {
                    Caption = 'What starts the playbook?', Comment = 'is-IS=Hvað ræsir keðjuna?';
                    InstructionalText = 'Select the event and choose Next.', Comment = 'is-IS=Veldu atburðinn og síðan Áfram.';
                }
                part(Events; "Playbook Event Choices ori") { }
            }
            group(PlaybookStep)
            {
                ShowCaption = false;
                Visible = CurrentStep = PlaybookStepNo;

                group(ChoosePlaybook)
                {
                    Caption = 'Which playbook runs?', Comment = 'is-IS=Hvaða keðja keyrir?';
                    Visible = HasPlaybooks;

                    field(PlaybookCode; Line."Playbook Code")
                    {
                        Caption = 'Playbook', Comment = 'is-IS=Keðja';
                        ToolTip = 'Specifies the playbook that the event starts.', Comment = 'is-IS=Tilgreinir keðjuna sem atburðurinn ræsir.';
                        TableRelation = "Playbook ori".Code;
                    }
                }
                group(NoPlaybook)
                {
                    Caption = 'Make a playbook first', Comment = 'is-IS=Búðu fyrst til keðju';
                    InstructionalText = 'There is no playbook yet. Open Bifrost Playbooks to make or import one, and then come back here.', Comment = 'is-IS=Engin keðja er til enn. Opnaðu Bifröst keðjur til að búa til eða flytja inn keðju og komdu svo aftur hingað.';
                    Visible = not HasPlaybooks;
                }
                field(OpenPlaybooks; OpenPlaybooksLbl)
                {
                    Caption = 'Open Bifrost Playbooks', Comment = 'is-IS=Opna Bifröst keðjur';
                    Editable = false;
                    ShowCaption = false;
                    ToolTip = 'Opens the page where you make and import playbooks.', Comment = 'is-IS=Opnar síðuna þar sem þú býrð til og flytur inn keðjur.';

                    trigger OnDrillDown()
                    begin
                        Page.RunModal(Page::"Playbooks ori");
                        UpdateStep();
                    end;
                }
            }
            group(DocumentStep)
            {
                ShowCaption = false;
                Visible = CurrentStep = DocumentStepNo;

                group(DocumentHeader)
                {
                    Caption = 'Which documents start the playbook?', Comment = 'is-IS=Hvaða skjöl ræsa keðjuna?';
                    InstructionalText = 'Choose one or more documents, or all of them. Each document gets its own line, and all documents get one line together.', Comment = 'is-IS=Veldu eitt eða fleiri skjöl, eða öll. Hvert skjal fær sína línu en öll skjölin fá eina línu saman.';
                }
                field(AllDocuments; AllDocuments)
                {
                    Caption = 'All Documents', Comment = 'is-IS=Öll skjöl';
                    ToolTip = 'Specifies that every document in the list starts the playbook.', Comment = 'is-IS=Tilgreinir að öll skjöl í listanum ræsi keðjuna.';
                }
                group(SingleDocuments)
                {
                    ShowCaption = false;
                    Enabled = not AllDocuments;

                    field(SalesQuote; SalesQuote)
                    {
                        Caption = 'Sales Quote', Comment = 'is-IS=Sölutilboð';
                        ToolTip = 'Specifies that a sales quote starts the playbook when it is sent.', Comment = 'is-IS=Tilgreinir að sölutilboð ræsi keðjuna þegar það er sent.';
                    }
                    field(SalesOrder; SalesOrder)
                    {
                        Caption = 'Order Confirmation', Comment = 'is-IS=Pöntunarstaðfesting';
                        ToolTip = 'Specifies that an order confirmation starts the playbook when it is sent.', Comment = 'is-IS=Tilgreinir að pöntunarstaðfesting ræsi keðjuna þegar hún er send.';
                    }
                    field(SalesInvoice; SalesInvoice)
                    {
                        Caption = 'Posted Sales Invoice', Comment = 'is-IS=Bókaður sölureikningur';
                        ToolTip = 'Specifies that a posted sales invoice starts the playbook when it is sent.', Comment = 'is-IS=Tilgreinir að bókaður sölureikningur ræsi keðjuna þegar hann er sendur.';
                    }
                    field(SalesCreditMemo; SalesCreditMemo)
                    {
                        Caption = 'Posted Sales Credit Memo', Comment = 'is-IS=Bókaður sölukreditreikningur';
                        ToolTip = 'Specifies that a posted sales credit memo starts the playbook when it is sent.', Comment = 'is-IS=Tilgreinir að bókaður sölukreditreikningur ræsi keðjuna þegar hann er sendur.';
                    }
                    field(SalesShipment; SalesShipment)
                    {
                        Caption = 'Posted Sales Shipment', Comment = 'is-IS=Bókuð söluafhending';
                        ToolTip = 'Specifies that a posted sales shipment starts the playbook when it is sent.', Comment = 'is-IS=Tilgreinir að bókuð söluafhending ræsi keðjuna þegar hún er send.';
                    }
                    field(PurchaseOrder; PurchaseOrder)
                    {
                        Caption = 'Purchase Order', Comment = 'is-IS=Innkaupapöntun';
                        ToolTip = 'Specifies that a purchase order starts the playbook when it is sent.', Comment = 'is-IS=Tilgreinir að innkaupapöntun ræsi keðjuna þegar hún er send.';
                    }
                }
            }
            group(ProfileStep)
            {
                ShowCaption = false;
                Visible = CurrentStep = ProfileStepNo;

                group(MayReadProfiles)
                {
                    Caption = 'Which sending profile starts the playbook?', Comment = 'is-IS=Hvaða forstilling skjalasendingar ræsir keðjuna?';
                    InstructionalText = 'A document starts the playbook when it is sent with this document sending profile. A new profile has Bifröst Playbook as its electronic document, and No for printer, email and disk. A profile that already exists is not changed.', Comment = 'is-IS=Skjal ræsir keðjuna þegar það er sent með þessari forstillingu skjalasendingar. Ný forstilling er með Bifröst keðju sem rafrænt skjal og Nei fyrir prentara, tölvupóst og disk. Forstillingu sem er þegar til er ekki breytt.';
                    Visible = CanReadProfiles;

                    field(MakeProfile; MakeProfile)
                    {
                        Caption = 'Make a New Profile', Comment = 'is-IS=Búa til nýja forstillingu';
                        ToolTip = 'Specifies that the guide makes a new document sending profile. Turn it off to choose one that already has the choice Bifröst Playbook.', Comment = 'is-IS=Tilgreinir að leiðbeiningarnar búi til nýja forstillingu skjalasendingar. Slökktu á þessu til að velja forstillingu sem er þegar með valkostinn Bifröst keðja.';

                        trigger OnValidate()
                        begin
                            if MakeProfile then
                                Guide.CheckMayMakeProfile();
                        end;
                    }
                    group(NewProfile)
                    {
                        ShowCaption = false;
                        Visible = MakeProfile;

                        field(NewProfileCode; NewProfileCode)
                        {
                            Caption = 'Code', Comment = 'is-IS=Kóði';
                            ToolTip = 'Specifies the code of the new document sending profile.', Comment = 'is-IS=Tilgreinir kóða nýju forstillingarinnar.';

                            trigger OnValidate()
                            begin
                                Guide.CheckNewProfileCode(NewProfileCode);
                            end;
                        }
                        field(NewProfileDescription; NewProfileDescription)
                        {
                            Caption = 'Description', Comment = 'is-IS=Lýsing';
                            ToolTip = 'Specifies the description of the new document sending profile.', Comment = 'is-IS=Tilgreinir lýsingu nýju forstillingarinnar.';
                        }
                    }
                    group(ExistingProfile)
                    {
                        ShowCaption = false;
                        Visible = not MakeProfile;

                        field(ExistingProfileCode; ExistingProfileCode)
                        {
                            Caption = 'Sending Profile', Comment = 'is-IS=Forstilling skjalasendingar';
                            TableRelation = "Document Sending Profile".Code where("Electronic Document" = const("Bifrost Playbook ori"));
                            ToolTip = 'Specifies a document sending profile that already has the choice Bifröst Playbook.', Comment = 'is-IS=Tilgreinir forstillingu skjalasendingar sem er þegar með valkostinn Bifröst keðja.';

                            trigger OnValidate()
                            begin
                                if ExistingProfileCode <> '' then
                                    Guide.CheckExistingProfile(ExistingProfileCode);
                            end;
                        }
                    }
                }
                group(MayNotReadProfiles)
                {
                    Caption = 'You cannot choose a sending profile', Comment = 'is-IS=Þú getur ekki valið forstillingu skjalasendingar';
                    Visible = not CanReadProfiles;

                    field(NoReadPermission; NoReadText)
                    {
                        Caption = 'Permission', Comment = 'is-IS=Heimild';
                        Editable = false;
                        MultiLine = true;
                        ShowCaption = false;
                        Style = Attention;
                        ToolTip = 'Specifies the permission that is missing.', Comment = 'is-IS=Tilgreinir heimildina sem vantar.';
                    }
                }
            }
            group(RunStep)
            {
                ShowCaption = false;
                Visible = CurrentStep = RunStepNo;

                group(RunHeader)
                {
                    Caption = 'When does the playbook run?', Comment = 'is-IS=Hvenær keyrir keðjan?';

                    field(RunMode; Line."Run Mode")
                    {
                        Caption = 'Run', Comment = 'is-IS=Keyrsla';
                        Editable = AsyncAllowed and SyncAllowed;
                        ToolTip = 'Specifies whether the playbook runs in the background or at once.', Comment = 'is-IS=Tilgreinir hvort keðjan keyrir í bakgrunni eða strax.';
                    }
                }
                group(AsyncText)
                {
                    Caption = 'Async', Comment = 'is-IS=Í bakgrunni';
                    InstructionalText = 'The playbook runs in the background, so the user goes on without waiting and is not stopped if the playbook fails.', Comment = 'is-IS=Keðjan keyrir í bakgrunni og því heldur notandinn áfram án þess að bíða og stöðvast ekki þótt keðjan mistakist.';
                    Visible = AsyncAllowed;
                }
                group(SyncText)
                {
                    Caption = 'Sync', Comment = 'is-IS=Strax';
                    InstructionalText = 'The playbook runs at once, so the user waits for it and gets an error if the playbook stops or cannot give an answer.', Comment = 'is-IS=Keðjan keyrir strax og því bíður notandinn eftir henni og fær villu ef keðjan stöðvar eða getur ekki gefið svar.';
                    Visible = SyncAllowed;
                }
            }
            group(ReviewStep)
            {
                ShowCaption = false;
                Visible = CurrentStep = ReviewStepNo;

                group(FailedGroup)
                {
                    Caption = 'Nothing was made', Comment = 'is-IS=Ekkert var búið til';
                    Visible = FailedText <> '';

                    field(Failed; FailedText)
                    {
                        Caption = 'Reason', Comment = 'is-IS=Ástæða';
                        Editable = false;
                        MultiLine = true;
                        Style = Unfavorable;
                        ToolTip = 'Specifies why nothing was made. Go back to change your choices.', Comment = 'is-IS=Tilgreinir hvers vegna ekkert var búið til. Farðu til baka til að breyta því sem þú valdir.';
                    }
                }
                group(BlockedGroup)
                {
                    ShowCaption = false;
                    Visible = BlockedText <> '';

                    field(Blocked; BlockedText)
                    {
                        Caption = 'Finish is not possible', Comment = 'is-IS=Ekki er hægt að ljúka';
                        Editable = false;
                        MultiLine = true;
                        Style = Attention;
                        ToolTip = 'Specifies why the guide cannot make a line.', Comment = 'is-IS=Tilgreinir hvers vegna leiðbeiningarnar geta ekki búið til línu.';
                    }
                }
                group(Choices)
                {
                    Caption = 'Review', Comment = 'is-IS=Yfirferð';

                    field(ReviewEvent; EventText)
                    {
                        Caption = 'Event', Comment = 'is-IS=Atburður';
                        Editable = false;
                        ToolTip = 'Specifies the event that starts the playbook.', Comment = 'is-IS=Tilgreinir atburðinn sem ræsir keðjuna.';
                    }
                    field(ReviewPlaybook; Line."Playbook Code")
                    {
                        Caption = 'Playbook', Comment = 'is-IS=Keðja';
                        Editable = false;
                        ToolTip = 'Specifies the playbook that the event starts.', Comment = 'is-IS=Tilgreinir keðjuna sem atburðurinn ræsir.';
                    }
                    field(ReviewRunMode; Line."Run Mode")
                    {
                        Caption = 'Run', Comment = 'is-IS=Keyrsla';
                        Editable = false;
                        ToolTip = 'Specifies whether the playbook runs in the background or at once.', Comment = 'is-IS=Tilgreinir hvort keðjan keyrir í bakgrunni eða strax.';
                    }
                    group(ReviewProfileGroup)
                    {
                        // The client reads Visible again for a group, not for a single field.
                        ShowCaption = false;
                        Visible = IsDocumentSent;

                        field(ReviewProfile; ProfileText)
                        {
                            Caption = 'Sending Profile', Comment = 'is-IS=Forstilling skjalasendingar';
                            Editable = false;
                            ToolTip = 'Specifies the document sending profile, and whether the guide makes it.', Comment = 'is-IS=Tilgreinir forstillingu skjalasendingar og hvort leiðbeiningarnar búa hana til.';
                        }
                    }
                }
                group(NewLinesGroup)
                {
                    Caption = 'New lines', Comment = 'is-IS=Nýjar línur';
                    Visible = CanFinish;

                    field(NewLines; NewLinesText)
                    {
                        Caption = 'New Lines', Comment = 'is-IS=Nýjar línur';
                        Editable = false;
                        MultiLine = true;
                        ShowCaption = false;
                        ToolTip = 'Specifies the code and description of each line that Finish makes.', Comment = 'is-IS=Tilgreinir kóða og lýsingu hverrar línu sem verður til þegar þú velur Ljúka.';
                    }
                    group(TurnOnGroup)
                    {
                        ShowCaption = false;
                        Visible = IsDocumentSent;

                        field(TurnOnNow; TurnOnNow)
                        {
                            Caption = 'Turn On Now', Comment = 'is-IS=Kveikja núna';
                            ToolTip = 'Specifies that the new lines are turned on, so that the next document that is sent with the profile starts the playbook.', Comment = 'is-IS=Tilgreinir að kveikt sé á nýju línunum svo að næsta skjal sem er sent með forstillingunni ræsi keðjuna.';
                        }
                    }
                    group(StaysOff)
                    {
                        InstructionalText = 'The line is made turned off. Turn it on from Bifrost Playbook Events when it is ready.', Comment = 'is-IS=Slökkt er á línunni þegar hún er búin til. Kveiktu á henni á síðunni Keðjuatburðir Bifrastar þegar hún er tilbúin.';
                        ShowCaption = false;
                        Visible = not IsDocumentSent;
                    }
                }
                group(ExistingLinesGroup)
                {
                    Caption = 'Lines that already exist and are not changed', Comment = 'is-IS=Línur sem eru þegar til og er ekki breytt';
                    Visible = ExistingLinesText <> '';

                    field(ExistingLines; ExistingLinesText)
                    {
                        Caption = 'Existing Lines', Comment = 'is-IS=Línur sem eru til';
                        Editable = false;
                        MultiLine = true;
                        ShowCaption = false;
                        ToolTip = 'Specifies the lines that already have this event and playbook, and whether they are turned on.', Comment = 'is-IS=Tilgreinir línurnar sem eru þegar með þennan atburð og þessa keðju og hvort kveikt er á þeim.';
                    }
                }
            }
            group(DoneStep)
            {
                ShowCaption = false;
                Visible = CurrentStep = DoneStepNo;

                group(MadeGroup)
                {
                    Caption = 'The event is set up', Comment = 'is-IS=Atburðurinn er uppsettur';

                    field(MadeLines; NewLinesText)
                    {
                        Caption = 'Lines', Comment = 'is-IS=Línur';
                        Editable = false;
                        MultiLine = true;
                        ToolTip = 'Specifies the lines that were made.', Comment = 'is-IS=Tilgreinir línurnar sem voru búnar til.';
                    }
                    field(LineState; LineStateText)
                    {
                        Caption = 'Status', Comment = 'is-IS=Staða';
                        Editable = false;
                        MultiLine = true;
                        ToolTip = 'Specifies whether the lines are turned on, and what that means.', Comment = 'is-IS=Tilgreinir hvort kveikt er á línunum og hvað það þýðir.';
                    }
                }
                group(DocumentSentDone)
                {
                    Caption = 'What is left', Comment = 'is-IS=Það sem er eftir';
                    InstructionalText = 'Choose the document sending profile on the customer or vendor. When you send a document, leave the options in the send dialog as they are. The guide has not changed any customer or vendor.', Comment = 'is-IS=Veldu forstillingu skjalasendingar á viðskiptamanninum eða lánardrottninum. Þegar þú sendir skjal skaltu ekki breyta valkostunum í sendingarglugganum. Leiðbeiningarnar hafa ekki breytt neinum viðskiptamanni eða lánardrottni.';
                    Visible = IsDocumentSent;

                    field(DoneProfile; ProfileText)
                    {
                        Caption = 'Sending Profile', Comment = 'is-IS=Forstilling skjalasendingar';
                        Editable = false;
                        ToolTip = 'Specifies the document sending profile that starts the playbook.', Comment = 'is-IS=Tilgreinir forstillingu skjalasendingar sem ræsir keðjuna.';
                    }
                    field(OpenCustomers; OpenCustomersLbl)
                    {
                        Caption = 'Open Customers', Comment = 'is-IS=Opna viðskiptamenn';
                        Editable = false;
                        ShowCaption = false;
                        ToolTip = 'Opens the list of customers.', Comment = 'is-IS=Opnar lista yfir viðskiptamenn.';

                        trigger OnDrillDown()
                        begin
                            Page.Run(Page::"Customer List");
                        end;
                    }
                    field(OpenVendors; OpenVendorsLbl)
                    {
                        Caption = 'Open Vendors', Comment = 'is-IS=Opna lánardrottna';
                        Editable = false;
                        ShowCaption = false;
                        ToolTip = 'Opens the list of vendors.', Comment = 'is-IS=Opnar lista yfir lánardrottna.';

                        trigger OnDrillDown()
                        begin
                            Page.Run(Page::"Vendor List");
                        end;
                    }
                }
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(ActionBack)
            {
                Caption = 'Back', Comment = 'is-IS=Til baka';
                Enabled = CurrentStep > EventStepNo;
                Image = PreviousRecord;
                InFooterBar = true;
                ToolTip = 'Goes to the step before.', Comment = 'is-IS=Fer í skrefið á undan.';
                Visible = CurrentStep < DoneStepNo;

                trigger OnAction()
                begin
                    GoBack();
                end;
            }
            action(ActionNext)
            {
                Caption = 'Next', Comment = 'is-IS=Áfram';
                Enabled = CurrentStep < ReviewStepNo;
                Image = NextRecord;
                InFooterBar = true;
                ToolTip = 'Goes to the next step.', Comment = 'is-IS=Fer í næsta skref.';
                Visible = CurrentStep < DoneStepNo;

                trigger OnAction()
                begin
                    GoNext();
                end;
            }
            action(ActionFinish)
            {
                Caption = 'Finish', Comment = 'is-IS=Ljúka';
                Enabled = (CurrentStep = ReviewStepNo) and CanFinish;
                Image = Approve;
                InFooterBar = true;
                ToolTip = 'Makes everything that the review shows, or nothing if something fails.', Comment = 'is-IS=Býr til allt sem yfirferðin sýnir, eða ekkert ef eitthvað mistekst.';
                Visible = CurrentStep < DoneStepNo;

                trigger OnAction()
                begin
                    Finish();
                end;
            }
            action(ActionClose)
            {
                Caption = 'Close', Comment = 'is-IS=Loka';
                Image = Close;
                InFooterBar = true;
                ToolTip = 'Closes the guide.', Comment = 'is-IS=Lokar leiðbeiningunum.';
                Visible = CurrentStep = DoneStepNo;

                trigger OnAction()
                begin
                    CurrPage.Close();
                end;
            }
        }
    }

    var
        Line: Record "Playbook Event ori";
        Guide: Codeunit "Playbook Event Guide ori";
        EventText: Text;
        ProfileText: Text;
        NewLinesText: Text;
        ExistingLinesText: Text;
        BlockedText: Text;
        FailedText: Text;
        LineStateText: Text;
        NoReadText: Text;
        NewProfileDescription: Text[100];
        NewProfileCode: Code[20];
        ExistingProfileCode: Code[20];
        CurrentStep: Integer;
        EventStepNo: Integer;
        PlaybookStepNo: Integer;
        DocumentStepNo: Integer;
        ProfileStepNo: Integer;
        RunStepNo: Integer;
        ReviewStepNo: Integer;
        DoneStepNo: Integer;
        IsDocumentSent: Boolean;
        HasPlaybooks: Boolean;
        AllDocuments: Boolean;
        SalesQuote: Boolean;
        SalesOrder: Boolean;
        SalesInvoice: Boolean;
        SalesCreditMemo: Boolean;
        SalesShipment: Boolean;
        PurchaseOrder: Boolean;
        MakeProfile: Boolean;
        CanReadProfiles: Boolean;
        AsyncAllowed: Boolean;
        SyncAllowed: Boolean;
        TurnOnNow: Boolean;
        CanFinish: Boolean;
        OpenPlaybooksLbl: Label 'Open Bifrost Playbooks', Comment = 'is-IS=Opna Bifröst keðjur';
        OpenCustomersLbl: Label 'Open the list of customers', Comment = 'is-IS=Opna lista yfir viðskiptamenn';
        OpenVendorsLbl: Label 'Open the list of vendors', Comment = 'is-IS=Opna lista yfir lánardrottna';
        ChoosePlaybookErr: Label 'Choose a playbook.', Comment = 'is-IS=Veldu keðju.';
        ChooseDocumentErr: Label 'Choose at least one document, or all documents.', Comment = 'is-IS=Veldu að minnsta kosti eitt skjal eða öll skjöl.';
        EnterProfileErr: Label 'Enter a code for the new document sending profile.', Comment = 'is-IS=Sláðu inn kóða fyrir nýju forstillinguna.';
        ChooseProfileErr: Label 'Choose a document sending profile, or make a new one.', Comment = 'is-IS=Veldu forstillingu skjalasendingar eða búðu til nýja.';
        NewProfileLbl: Label '%1 (new)', Comment = '%1 = profile code|is-IS=%1 (ný)';
        TurnedOnLbl: Label 'Turned on. The next document that is sent with the profile starts the playbook.', Comment = 'is-IS=Kveikt. Næsta skjal sem er sent með forstillingunni ræsir keðjuna.';
        RefusedLbl: Label 'Turned off. Sending with the document sending profile %1 is refused until the line is turned on from Bifrost Playbook Events.', Comment = '%1 = profile code|is-IS=Slökkt. Sendingu með forstillingunni %1 er hafnað þar til kveikt er á línunni á síðunni Keðjuatburðir Bifrastar.';
        DocumentOffLbl: Label 'Turned off. Turn it on from Bifrost Playbook Events. Another line for the document sending profile %1 is turned on.', Comment = '%1 = profile code|is-IS=Slökkt. Kveiktu á línunni á síðunni Keðjuatburðir Bifrastar. Kveikt er á annarri línu fyrir forstillinguna %1.';
        OtherOffLbl: Label 'Turned off. Turn it on from Bifrost Playbook Events when it is ready.', Comment = 'is-IS=Slökkt. Kveiktu á línunni á síðunni Keðjuatburðir Bifrastar þegar hún er tilbúin.';

    trigger OnOpenPage()
    begin
        EventStepNo := 1;
        PlaybookStepNo := 2;
        DocumentStepNo := 3;
        ProfileStepNo := 4;
        RunStepNo := 5;
        ReviewStepNo := 6;
        DoneStepNo := 7;
        CurrentStep := EventStepNo;
        CanReadProfiles := Guide.CanReadProfiles();
        if not CanReadProfiles then
            NoReadText := Guide.NoReadText();
        UpdateStep();
    end;

    local procedure GoNext()
    begin
        case CurrentStep of
            EventStepNo:
                TakeEvent();
            PlaybookStepNo:
                if Line."Playbook Code" = '' then
                    Error(ChoosePlaybookErr);
            DocumentStepNo:
                if not AllDocuments and (GetDocuments().Count() = 0) then
                    Error(ChooseDocumentErr);
            ProfileStepNo:
                CheckProfile();
        end;
        CurrentStep += 1;
        if (CurrentStep = DocumentStepNo) and not IsDocumentSent then
            CurrentStep := RunStepNo;
        if CurrentStep = ReviewStepNo then
            PrepareReview();
        UpdateStep();
    end;

    local procedure GoBack()
    begin
        CurrentStep -= 1;
        if (CurrentStep = ProfileStepNo) and not IsDocumentSent then
            CurrentStep := PlaybookStepNo;
        FailedText := '';
        UpdateStep();
        if CurrentStep = EventStepNo then
            CurrPage.Events.Page.SelectEventType(Line."Event Type");
    end;

    local procedure UpdateStep()
    var
        Playbook: Record "Playbook ori";
    begin
        HasPlaybooks := not Playbook.IsEmpty();
        CurrPage.Update(false);
    end;

    local procedure TakeEvent()
    var
        EventType: Enum "Bifrost Event Type ori";
    begin
        EventType := CurrPage.Events.Page.GetEventType();
        // Another event gets its own default run mode from the table; the same event keeps what the user chose.
        if EventType <> Line."Event Type" then
            Line.Validate("Event Type", EventType);
        IsDocumentSent := EventType = EventType::"Document Sent ori";
        EventText := Guide.EventText(EventType);
        AsyncAllowed := Guide.IsAsyncAllowed(EventType);
        SyncAllowed := Guide.IsSyncAllowed(EventType);
    end;

    local procedure CheckProfile()
    begin
        Guide.CheckMayReadProfiles();
        if MakeProfile then begin
            Guide.CheckMayMakeProfile();
            if NewProfileCode = '' then
                Error(EnterProfileErr);
            Guide.CheckNewProfileCode(NewProfileCode);
            exit;
        end;
        if ExistingProfileCode = '' then
            Error(ChooseProfileErr);
        Guide.CheckExistingProfile(ExistingProfileCode);
    end;

    local procedure PrepareReview()
    begin
        FailedText := '';
        TakeChoices();
        ProfileText := GetProfileCode();
        if MakeProfile then
            ProfileText := StrSubstNo(NewProfileLbl, NewProfileCode);
        NewLinesText := Guide.GetNewLinesText();
        ExistingLinesText := Guide.GetExistingLinesText();
        BlockedText := Guide.GetBlockedText();
        CanFinish := Guide.CanFinish();
    end;

    local procedure TakeChoices()
    begin
        if IsDocumentSent then
            Guide.SetChoices(Line, GetDocuments(), GetProfileCode(), NewProfileDescription, MakeProfile)
        else
            Guide.SetChoices(Line, GetDocuments(), '', '', false);
    end;

    local procedure GetProfileCode(): Code[20]
    begin
        if MakeProfile then
            exit(NewProfileCode);
        exit(ExistingProfileCode);
    end;

    /// <summary>The chosen documents. Empty when all of them are chosen.</summary>
    local procedure GetDocuments() Documents: List of [Enum "Playbook Sent Document ori"]
    var
        Document: Enum "Playbook Sent Document ori";
    begin
        if AllDocuments then
            exit;
        if SalesQuote then
            Documents.Add(Document::SalesQuote);
        if SalesOrder then
            Documents.Add(Document::SalesOrder);
        if SalesInvoice then
            Documents.Add(Document::SalesInvoice);
        if SalesCreditMemo then
            Documents.Add(Document::SalesCreditMemo);
        if SalesShipment then
            Documents.Add(Document::SalesShipment);
        if PurchaseOrder then
            Documents.Add(Document::PurchaseOrder);
    end;

    local procedure Finish()
    var
        EventSetup: Interface "Bifrost Event Setup ori";
    begin
        FailedText := '';
        Guide.SetTurnOn(TurnOnNow and IsDocumentSent);
        ClearLastError();
        // The return value makes an error roll back everything, and commits when all is made.
        if not Guide.Run() then begin
            FailedText := GetLastErrorText();
            CurrPage.Update(false);
            exit;
        end;
        CurrentStep := DoneStepNo;
        LineStateText := GetLineState();
        UpdateStep();
        if IsDocumentSent or not Guide.HasSettings(Line."Event Type") then
            exit;
        EventSetup := Line."Event Type";
        EventSetup.OpenSetup(Guide.GetFirstNewCode());
    end;

    local procedure GetLineState(): Text
    var
        DocSending: Codeunit "Playbook Doc Sending ori";
    begin
        if not IsDocumentSent then
            exit(OtherOffLbl);
        if TurnOnNow then
            exit(TurnedOnLbl);
        if DocSending.HasRunnableLine(GetProfileCode()) then
            exit(StrSubstNo(DocumentOffLbl, GetProfileCode()));
        exit(StrSubstNo(RefusedLbl, GetProfileCode()));
    end;
}
