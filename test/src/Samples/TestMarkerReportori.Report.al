namespace Origo.Bifrost.Orchestrator.Test;

/// <summary>
/// Issue #552: reads Test Run Marker with an indirect right of its own and then raises an error of its own.
/// </summary>
report 96452 "Test Marker Report ori"
{
    Caption = 'Marker report', Locked = true;
    UsageCategory = None;
    UseRequestPage = false;
    DefaultRenderingLayout = Fixture;
    Permissions = tabledata "Test Run Marker" = r;

    dataset
    {
        dataitem(Marker; "Test Run Marker")
        {
            column(Source; Source) { }

            trigger OnAfterGetRecord()
            var
                DeliberateErr: Label 'Deliberate marker report failure.', Locked = true;
            begin
                Error(DeliberateErr);
            end;
        }
    }

    rendering
    {
        layout(Fixture)
        {
            Type = RDLC;
            LayoutFile = 'src/Samples/MarkerReport.rdlc';
            Caption = 'Fixture', Locked = true;
            Summary = 'Marker report layout', Locked = true;
        }
    }
}
