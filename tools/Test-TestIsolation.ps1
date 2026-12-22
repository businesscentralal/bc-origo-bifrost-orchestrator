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
    Write-Host 'PASS: isolation selection, complete inventory, failure, skipped, missing/duplicate/unexpected/partial-suite guards; shared mixed-phase recovery budget, caller timeout, retained partial results and prior AL failure across groups.'
} finally {
    Remove-Item $temp -Recurse -Force
}
