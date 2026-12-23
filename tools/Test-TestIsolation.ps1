$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
. (Join-Path $repo '.AL-Go/RunTestsInBcContainer.ps1') -ExportFunctionsOnly
$temp = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
[void](New-Item $temp -ItemType Directory)
$script:mode = 'pass'
$script:calls = @()
$script:drops = @{}
$script:sleeps = 0
function Start-Sleep { param($Seconds); $script:sleeps++ }

function Run-TestsInBcContainer {
    param($extensionId, $JUnitResultFileName, $testCodeunitRange, $testRunnerCodeunitId,
        $AppendToJUnitResultFile, $returnTrueIfAllPassed, $interactionTimeout)
    $script:calls += @{ range = $testCodeunitRange; runner = $testRunnerCodeunitId }
    if ($null -ne $interactionTimeout -and $interactionTimeout.TotalMinutes -ne 17) { throw 'Caller timeout changed.' }
    $key = [string]$testRunnerCodeunitId
    if ($script:drops.ContainsKey($key) -and $script:drops[$key].Count) {
        $next = $script:drops[$key][0]
        $script:drops[$key] = @($script:drops[$key] | Select-Object -Skip 1)
        if ($next -eq 'open') { throw 'CommunicationError: An error occurred while sending the request. Cannot open page 130455' }
        if ($next -eq 'list') { throw 'BifrostTestListLoad: ClientSession State is InError' }
    }
    [xml]$xml = '<testsuites><testsuite /></testsuites>'
    foreach ($file in Get-ChildItem (Join-Path $repo 'test') -Filter '*.al' -Recurse) {
        $source = Get-Content $file.FullName -Raw
        if ($source -notmatch '(?im)^\s*codeunit\s+(\d+)\s+"[^"]+"') { continue }
        $id = $Matches[1]
        if ($id -notin ($testCodeunitRange -split '\|')) { continue }
        foreach ($method in [regex]::Matches($source, '(?is)\[Test\]\s*(?:\[[^\]]+\]\s*)*procedure\s+"?(\w+)"?\s*\(')) {
            $case = $xml.CreateElement('testcase')
            $case.SetAttribute('classname', "$id Test")
            $case.SetAttribute('name', $method.Groups[1].Value)
            if ($id -eq '96456' -and $script:mode -in @('failure', 'skipped')) {
                [void]$case.AppendChild($xml.CreateElement($script:mode))
            }
            [void]$xml.SelectSingleNode('/testsuites/testsuite').AppendChild($case)
        }
    }
    if ($script:mode -eq 'missing' -and $testRunnerCodeunitId -eq 130451) {
        [void]$xml.SelectSingleNode('/testsuites/testsuite').RemoveChild($xml.SelectSingleNode('/testsuites/testsuite').FirstChild)
    }
    if ($script:mode -eq 'first-failure' -and $testRunnerCodeunitId -eq 130450) { [void]$xml.SelectSingleNode('//testcase').AppendChild($xml.CreateElement('failure')) }
    if ($script:mode -eq 'duplicate') { [void]$xml.SelectSingleNode('/testsuites/testsuite').AppendChild($xml.SelectSingleNode('//testcase').CloneNode($true)) }
    if ($script:mode -eq 'unexpected') { $xml.SelectSingleNode('//testcase').SetAttribute('name','NotInSource') }
    $xml.Save($JUnitResultFileName)
    return ($script:mode -ne 'failure' -and -not ($script:mode -eq 'first-failure' -and $testRunnerCodeunitId -eq 130450))
}

try {
    $parameters = @{ extensionId = '194ecd04-5688-4af6-94bc-732c714251fc'; JUnitResultFileName = (Join-Path $temp 'results.xml') }
    if (!(Invoke-BifrostTestPasses -Parameters $parameters)) { throw 'Successful complete suite rejected.' }
    $expectedDisabled = @(); $expectedIsolated = @()
    foreach ($file in Get-ChildItem (Join-Path $repo 'test') -Filter '*.al' -Recurse) {
        $source = Get-Content $file.FullName -Raw
        if ($source -notmatch '(?im)^\s*Subtype\s*=\s*Test\s*;' -or $source -notmatch '(?im)^\s*codeunit\s+(\d+)\s+"[^"]+"') { continue }
        $id = $Matches[1]
        if ($source -match '(?im)^\s*RequiredTestIsolation\s*=\s*Disabled\s*;') { $expectedDisabled += $id }
        else { $expectedIsolated += $id }
    }
    if ($script:calls.Count -ne 2 -or $script:calls[1].range -ne (($expectedDisabled | Sort-Object {[int]$_}) -join '|') -or $script:calls[0].range -ne (($expectedIsolated | Sort-Object {[int]$_}) -join '|') -or $script:calls[1].runner -ne 130451 -or $script:calls[0].runner -ne 130450 -or $script:sleeps -ne 0) {
        throw 'Isolation partition or no-recovery success path is incorrect.'
    }
    foreach ($mode in @('failure', 'skipped')) {
        $script:mode = $mode
        if (Invoke-BifrostTestPasses -Parameters $parameters) { throw "$mode was reported as success." }
    }
    $script:mode = 'missing'
    $rejected = $false
    try { Invoke-BifrostTestPasses -Parameters $parameters | Out-Null } catch {
        if ($_.Exception.Message -notlike 'Incomplete full suite:*') { throw }
        $rejected = $true
    }
    if (!$rejected) { throw 'Missing test accepted.' }
    foreach ($mode in @('duplicate', 'unexpected')) {
        $script:mode = $mode; $rejected = $false
        try { Invoke-BifrostTestPasses -Parameters $parameters | Out-Null }
        catch { if ($_.Exception.Message -notlike 'Unexpected or duplicate executed test*') { throw }; $rejected = $true }
        if (-not $rejected) { throw "$mode accepted." }
    }
    foreach ($filter in @('testCodeunit', 'testCodeunitRange', 'testFunction', 'testGroup', 'requiredTestIsolation', 'testType')) {
        $filtered = $parameters.Clone(); $filtered[$filter] = 'partial'
        $rejected = $false
        try { Invoke-BifrostTestPasses -Parameters $filtered | Out-Null }
        catch { if ($_.Exception.Message -notlike 'Full-suite execution cannot accept*') { throw }; $rejected = $true }
        if (!$rejected) { throw "Partial suite accepted: $filter." }
    }
    foreach ($scenario in @('mixed-exhaustion', 'split-recover', 'disabled-exhaustion', 'prior-failure')) {
        $script:calls = @(); $script:sleeps = 0; $script:mode = 'pass'
        $script:drops = switch ($scenario) {
            'mixed-exhaustion' { @{ '130450' = @('open','list'); '130451' = @('open') } }
            'split-recover' { @{ '130450' = @('list'); '130451' = @('open') } }
            'disabled-exhaustion' { @{ '130451' = @('list','open','list') } }
            'prior-failure' { @{ '130450' = @('pass'); '130451' = @('list') } }
        }
        if ($scenario -eq 'prior-failure') { $script:mode = 'first-failure' }
        $parameters.JUnitResultFileName = Join-Path $temp ($scenario + '.xml')
        $parameters.interactionTimeout = [timespan]::FromMinutes(17)
        $message = ''; $passed = $false
        try { $passed = Invoke-BifrostTestPasses -Parameters $parameters }
        catch { $message = $_.Exception.Message }
        if ($scenario -eq 'split-recover') {
            if ($message -or -not $passed -or $script:calls.Count -ne 4 -or $script:sleeps -ne 2) { throw "Split recovery failed: $message" }
        }
        elseif ($scenario -eq 'prior-failure') {
            if (-not $message -or $script:calls.Count -ne 2 -or $script:sleeps -ne 0) { throw 'An AL failure must prevent recovery in the next group.' }
        }
        elseif (-not $message -or $script:calls.Count -ne 4 -or $script:sleeps -ne 2) { throw "Shared budget failed for $scenario`: $message" }
        [xml]$saved = Get-Content $parameters.JUnitResultFileName -Raw
        $keys = @($saved.SelectNodes('//testcase') | ForEach-Object { $_.classname + '/' + $_.name })
        if (-not $keys.Count -or @($keys | Select-Object -Unique).Count -ne $keys.Count) { throw 'Recovered/partial results must retain genuine completed cases exactly once.' }
        if ($scenario -eq 'prior-failure' -and -not $saved.SelectSingleNode('//failure')) { throw 'Recorded AL failure was lost.' }
        if ($scenario -ne 'split-recover' -and @($saved.SelectNodes('/testsuites/testsuite')).Count -ne 1) { throw 'Abort must retain only the completed group, without invented pending test results.' }
    }

    # #420: the same guards on the path CI uses, with the progress adapter active. Only the
    # helper and its test list are mocked; journal, decision and result checks are the real ones.
    # A small source tree keeps this fast; the inventory of the real sources is covered above.
    $script:units = [ordered]@{}
    $adapterRoot = Join-Path $temp 'adapter-source'
    [void](New-Item (Join-Path $adapterRoot 'test') -ItemType Directory -Force)
    Set-Content (Join-Path $adapterRoot 'test/app.json') (ConvertTo-Json @{ id = $parameters.extensionId })
    foreach ($unit in 101..104 + 201..204) {
        $script:units["$unit"] = @('A', 'B', 'C')
        $isolation = $(if ($unit -ge 200) { 'RequiredTestIsolation = Disabled;' })
        $methods = ($script:units["$unit"] | ForEach-Object { "[Test]`nprocedure $_()`nbegin`nend;" }) -join "`n"
        Set-Content (Join-Path $adapterRoot "test/$unit.al") "codeunit $unit `"Unit $unit`"`n{`nSubtype = Test;`n$isolation`n$methods`n}"
    }
    function Get-Tests {
        $listed = @($script:range -split '\|' | ForEach-Object { [pscustomobject]@{ Id = $_; Name = "Unit $_"; Tests = $script:units[$_] } })
        ConvertTo-Json -InputObject $listed -Depth 5
    }
    function Enable-BifrostTestProgressAdapter {
        param([Hashtable] $Parameters, [switch] $UnrangedInventory)
        if (-not $Parameters['compilerFolder']) { throw 'The adapter scenarios must use the CompilerFolder path.' }
        $path = Join-Path $temp 'helper.ps1'; Set-Content $path 'adapted'
        $progressPath = Join-Path $temp 'progress.json'
        Save-BifrostTestProgress -Path $progressPath -Progress ([pscustomobject]@{ Phase = 'OpeningTestTool'; Initialized = $false; Inventory = @(); Completed = @(); Passed = 0
            PriorTestCounts = @{ XUnitResultFileName = 0; JUnitResultFileName = 0 }; RecordedFailure = $false; UnknownResult = $false; Drops = @() })
        [pscustomobject]@{ Path = $path; OriginalBytes = [Text.Encoding]::UTF8.GetBytes('original'); ProgressPath = $progressPath }
    }
    function Run-TestsInBcContainer {
        param($compilerFolder, $extensionId, $JUnitResultFileName, $testCodeunitRange, $testRunnerCodeunitId, $AppendToJUnitResultFile, $returnTrueIfAllPassed, $interactionTimeout)
        $script:calls += @{ range = $testCodeunitRange; runner = $testRunnerCodeunitId }
        $script:range = $testCodeunitRange
        $progress = Initialize-BifrostTestProgress -Selection @{ disabledTests = @() }
        [xml]$xml = '<testsuites><testsuite /></testsuites>'
        if ($AppendToJUnitResultFile) { [xml]$xml = Get-Content $JUnitResultFileName -Raw }
        Start-BifrostTestExecution -Progress $progress -JUnitDoc $xml -JUnitPath $JUnitResultFileName
        $plan = [string]$script:plan[[string]$testRunnerCodeunitId]
        $allPassed = $true; $index = 0
        foreach ($id in $testCodeunitRange -split '\|') {
            $index++
            # The planned outcome hits the second codeunit; a drop comes before the third.
            if ($index -eq 3 -and $plan -match 'drop') { throw 'CommunicationError: An error occurred while sending the request. ClientSession State is InError' }
            $outcome = $(if ($index -eq 2 -and $plan -match 'failure|partial') { 1 } elseif ($index -eq 2 -and $plan -match 'skipped') { 3 } else { 2 })
            $results = @(); $first = $true
            foreach ($method in $script:units[$id]) {
                if ($first -and $index -eq 2 -and $plan -match 'partial' -and $script:units[$id].Count -gt 1) { $first = $false; continue }
                $testOutcome = $(if ($results.Count -eq 0) { $outcome } else { 2 }); $first = $false
                $results += [pscustomobject]@{ method = $method; result = $testOutcome }
                $case = $xml.CreateElement('testcase'); $case.SetAttribute('classname', "$id Test"); $case.SetAttribute('name', $method)
                if ($testOutcome -ne 2) { [void]$case.AppendChild($xml.CreateElement($(if ($testOutcome -eq 1) { 'failure' } else { 'skipped' }))) }
                [void]$xml.SelectSingleNode('/testsuites/testsuite').AppendChild($case)
            }
            if ($outcome -eq 1) { $allPassed = $false }
            $result = [pscustomobject]@{ codeUnit = $id; name = "Unit $id"; result = $outcome; testResults = $results }
            Save-BifrostObservedTestFailure -Progress $progress -Result $result
            Complete-BifrostTestCodeunit -Progress $progress -Result $result -JUnitDoc $xml -JUnitPath $JUnitResultFileName
        }
        # As in the pinned helper: a failure returns false; a skip alone does not.
        return $allPassed
    }
    $total = ($script:units.Values | ForEach-Object { $_.Count } | Measure-Object -Sum).Sum
    $isolatedTotal = $total / 2
    $priorProgress = $env:BIFROST_TEST_PROGRESS
    # Outcome: pass/fail return the value after both groups; stop throws. Cases = saved test cases (-1: not fixed).
    foreach ($scenario in @(
            @{ Name = 'pass'; Isolated = ''; Disabled = ''; Outcome = 'pass'; Calls = 2; Sleeps = 0; Cases = $total },
            @{ Name = 'failure-first-group'; Isolated = 'failure'; Disabled = ''; Outcome = 'fail'; Calls = 2; Sleeps = 0; Cases = $total; Node = 'failure' },
            @{ Name = 'skipped-first-group'; Isolated = 'skipped'; Disabled = ''; Outcome = 'fail'; Calls = 2; Sleeps = 0; Cases = $total; Node = 'skipped' },
            @{ Name = 'failure-second-group'; Isolated = ''; Disabled = 'failure'; Outcome = 'fail'; Calls = 2; Sleeps = 0; Cases = $total; Node = 'failure' },
            @{ Name = 'failure-both-groups'; Isolated = 'failure'; Disabled = 'failure'; Outcome = 'fail'; Calls = 2; Sleeps = 0; Cases = $total; Node = 'failure' },
            @{ Name = 'failure-then-drop-in-next-group'; Isolated = 'failure'; Disabled = 'drop'; Outcome = 'stop'; Calls = 2; Sleeps = 0; Cases = -1; Node = 'failure' },
            @{ Name = 'failure-then-drop-same-group'; Isolated = 'failure+drop'; Disabled = ''; Outcome = 'stop'; Calls = 1; Sleeps = 0; Cases = -1; Node = 'failure' },
            @{ Name = 'skipped-then-drop-same-group'; Isolated = 'skipped+drop'; Disabled = ''; Outcome = 'stop'; Calls = 1; Sleeps = 0; Cases = -1; Node = 'skipped' },
            @{ Name = 'incomplete-codeunit'; Isolated = 'partial'; Disabled = ''; Outcome = 'stop'; Calls = 1; Sleeps = 0; Cases = ($isolatedTotal - 1); Node = 'failure' })) {
        $script:plan = @{ '130450' = $scenario.Isolated; '130451' = $scenario.Disabled }
        $script:calls = @(); $script:sleeps = 0
        $parameters.compilerFolder = $temp
        $parameters.JUnitResultFileName = Join-Path $temp ('adapter-' + $scenario.Name + '.xml')
        $message = ''; $passed = $null
        try { $passed = Invoke-BifrostTestPasses -Parameters $parameters -SourceRoot $adapterRoot } catch { $message = $_.Exception.Message }
        $outcome = $(if ($message) { 'stop' } elseif ($passed -is [bool] -and $passed) { 'pass' } elseif ($passed -is [bool]) { 'fail' } else { 'not a single Boolean' })
        if ($outcome -ne $scenario.Outcome -or $script:calls.Count -ne $scenario.Calls -or $script:sleeps -ne $scenario.Sleeps) {
            throw "Adapter scenario $($scenario.Name): outcome=$outcome calls=$($script:calls.Count) sleeps=$($script:sleeps) message=$message"
        }
        if ($scenario.Calls -eq 2 -and ($script:calls[0].runner -ne 130450 -or $script:calls[1].runner -ne 130451)) { throw "Adapter scenario $($scenario.Name): wrong group order." }
        [xml]$saved = Get-Content $parameters.JUnitResultFileName -Raw
        $keys = @($saved.SelectNodes('//testcase') | ForEach-Object { $_.classname + '/' + $_.name })
        if (@($keys | Select-Object -Unique).Count -ne $keys.Count -or ($scenario.Cases -ge 0 -and $keys.Count -ne $scenario.Cases)) { throw "Adapter scenario $($scenario.Name): $($keys.Count) saved cases, expected $($scenario.Cases) distinct." }
        if ($scenario.Node -and -not $saved.SelectSingleNode('//' + $scenario.Node)) { throw "Adapter scenario $($scenario.Name): the recorded $($scenario.Node) was lost." }
        if ((Get-Content (Join-Path $temp 'helper.ps1') -Raw) -ne 'original') { throw 'The helper source must be restored.' }
    }
    if ($env:BIFROST_TEST_PROGRESS -ne $priorProgress) { throw 'The progress variable must be restored.' }
    Write-Host 'PASS: adapter active: failed/skipped tests keep both isolation groups; drops after a failure and incomplete codeunits stop without recovery.'
    Write-Host 'PASS: isolation selection, complete inventory, failure, skipped, missing/duplicate/unexpected/partial-suite guards; shared mixed-phase recovery budget, caller timeout, retained partial results and prior AL failure across groups.'
} finally {
    Remove-Item $temp -Recurse -Force
}
