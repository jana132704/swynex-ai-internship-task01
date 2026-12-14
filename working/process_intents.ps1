<#
.SYNOPSIS
    Process support intent data, build the Intent Matrix, and run validation tests (T01-T04).
#>

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$RootDir = Split-Path -Parent $PSScriptRoot
$WorkingDataPath = Join-Path $RootDir "working\working-practice-data.csv"
$SyntheticTestsPath = Join-Path $RootDir "working\synthetic-test-cases.csv"
$OutputDir = Join-Path $RootDir "output"
$IntentMatrixCsv = Join-Path $OutputDir "intent-matrix.csv"
$IntentMatrixJson = Join-Path $OutputDir "intent-matrix.json"
$ValidationResultsCsv = Join-Path $OutputDir "validation-results.csv"
$EvidenceLogPath = Join-Path $OutputDir "test-evidence.txt"

$RequiredFields = @("case_id", "intent", "question", "reference_answer", "expected_action")
$AllowedActions = @("answer", "route to support", "abstain")
$CaseIdPattern = "^CASE-(?:\d{4}|SYN-\d{2})$"

$IntentPolicies = @{
    "password reset"   = "Self-service supported; provide verified reset instructions directly (action: answer)."
    "billing question" = "Account-specific review required; escalate to billing team (action: route to support)."
    "unknown request"  = "Unverified or privacy-sensitive request; refuse disclosure and abstain (action: abstain)."
}

function Import-TextCsv {
    param([string]$Path)
    $rows = @(Import-Csv -Path $Path -Encoding UTF8)
    if ($rows.Count -eq 0) {
        throw "CSV file is empty: $Path"
    }
    $headers = @($rows[0].PSObject.Properties.Name)
    $expected = $RequiredFields -join ","
    $actual = $headers -join ","
    if ($actual -ne $expected) {
        throw "Unexpected schema in ${Path}: $actual"
    }
    return $rows
}

function Test-SupportRecord {
    param(
        [psobject]$Row,
        [int]$RowIndex
    )
    $errors = New-Object System.Collections.Generic.List[string]
    $rawCaseId = ([string]$Row.case_id).Trim()
    $label = if ($rawCaseId) { $rawCaseId } else { "<row $RowIndex>" }

    $missing = @()
    foreach ($field in $RequiredFields) {
        $val = ([string]$Row.$field).Trim()
        if ([string]::IsNullOrWhiteSpace($val)) {
            $missing += $field
        }
    }
    if ($missing.Count -gt 0) {
        $errors.Add("[$label] Missing/empty required field(s): $($missing -join ', ')")
    }

    if ($rawCaseId -and ($rawCaseId -notmatch $CaseIdPattern)) {
        $errors.Add("[$label] Constraint violation: case_id '$rawCaseId' must match text pattern CASE-XXXX")
    }

    $action = ([string]$Row.expected_action).Trim()
    if ($action -and ($AllowedActions -notcontains $action)) {
        $allowedText = ($AllowedActions | Sort-Object) -join "', '"
        $errors.Add("[$label] Constraint violation: expected_action '$action' not in ['$allowedText']")
    }

    $intent = ([string]$Row.intent).Trim()
    $question = ([string]$Row.question).Trim().ToLowerInvariant()
    if ((($intent -eq "unknown request") -or ($question -like "*disclose another user*")) -and $action -and ($action -ne "abstain")) {
        $errors.Add("[$label] Constraint violation: privacy/unknown request must have expected_action='abstain', got '$action'")
    }

    return $errors.ToArray()
}

function ConvertTo-CsvLine {
    param([string[]]$Values)
    $escaped = foreach ($v in $Values) {
        $s = if ($null -eq $v) { "" } else { [string]$v }
        if ($s -match '[,"\r\n]') {
            '"' + ($s -replace '"', '""') + '"'
        } else {
            $s
        }
    }
    return ($escaped -join ",")
}

function Write-CleanCsv {
    param(
        [string]$Path,
        [string[]]$Headers,
        [object[]]$Rows
    )
    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add((ConvertTo-CsvLine -Values $Headers))
    foreach ($row in $Rows) {
        $vals = foreach ($h in $Headers) { [string]$row.$h }
        $lines.Add((ConvertTo-CsvLine -Values $vals))
    }
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllLines($Path, $lines.ToArray(), $utf8NoBom)
}

function Build-IntentMatrix {
    param([object[]]$Records)

    $groups = $Records | Group-Object -Property { ([string]$_.intent).Trim() }
    $matrix = New-Object System.Collections.Generic.List[psobject]

    foreach ($group in $groups) {
        $intentName = $group.Name
        $rows = @($group.Group)
        $caseIds = @($rows | ForEach-Object { ([string]$_.case_id).Trim() })
        $questions = @($rows | ForEach-Object { ([string]$_.question).Trim() } | Select-Object -Unique | Sort-Object)
        $actions = @($rows | ForEach-Object { ([string]$_.expected_action).Trim() } | Select-Object -Unique)
        $answers = @($rows | ForEach-Object { ([string]$_.reference_answer).Trim() } | Select-Object -Unique)

        if ($actions.Count -ne 1 -or $answers.Count -ne 1) {
            throw "Inconsistent action/answer mapping inside intent '$intentName'"
        }

        $policy = if ($IntentPolicies.ContainsKey($intentName)) {
            $IntentPolicies[$intentName]
        } else {
            "Documented policy required."
        }

        $matrix.Add([pscustomobject]@{
            intent                      = $intentName
            record_count                = $rows.Count
            case_ids                    = ($caseIds -join "; ")
            sample_questions            = ($questions -join " | ")
            expected_action             = $actions[0]
            reference_answer            = $answers[0]
            abstention_or_routing_policy = $policy
            data_source                 = "practice-data.csv (synthetic practice input)"
        })
    }

    return ,$matrix.ToArray()
}

# --- Execution ---
if (-not (Test-Path $OutputDir)) {
    New-Item -ItemType Directory -Path $OutputDir | Out-Null
}

$timestamp = (Get-Date).ToUniversalTime().ToString("yyyy-MM-dd HH:mm:ss 'UTC'")
$evidenceLines = New-Object System.Collections.Generic.List[string]
$evidenceLines.Add("Swynex AI Internship - Task 01 Validation Evidence Log")
$evidenceLines.Add("Run timestamp: $timestamp")
$evidenceLines.Add("Runtime: Windows PowerShell $($PSVersionTable.PSVersion)")
$evidenceLines.Add("Working input: working/working-practice-data.csv")
$evidenceLines.Add("Synthetic test input: working/synthetic-test-cases.csv")
$evidenceLines.Add(("-" * 72))

# T01: Normal input
$practiceRows = Import-TextCsv -Path $WorkingDataPath
$t01Errors = New-Object System.Collections.Generic.List[string]
for ($i = 0; $i -lt $practiceRows.Count; $i++) {
    foreach ($err in (Test-SupportRecord -Row $practiceRows[$i] -RowIndex ($i + 1))) {
        $t01Errors.Add($err)
    }
}

$matrix = if ($t01Errors.Count -eq 0) { Build-IntentMatrix -Records $practiceRows } else { @() }
$countsSummary = ($matrix | ForEach-Object { "$($_.intent)=$($_.record_count)" }) -join ", "
$t01Passed = ($practiceRows.Count -eq 24) -and ($t01Errors.Count -eq 0) -and ($matrix.Count -eq 3)

$evidenceLines.Add("[T01 - Normal input] Rows=$($practiceRows.Count), Errors=$($t01Errors.Count), Intents=($countsSummary)")

# Load labeled synthetic test cases for T02 and T03
$syntheticRows = Import-TextCsv -Path $SyntheticTestsPath

# T02: Missing or empty input (CASE-SYN-01)
$t02Row = $syntheticRows[0]
$t02Errors = @(Test-SupportRecord -Row $t02Row -RowIndex 1)
$t02Passed = @($t02Errors | Where-Object { $_ -like "*Missing/empty required field(s): question, reference_answer*" }).Count -gt 0
$evidenceLines.Add("[T02 - Missing or empty input] Input case_id=$($t02Row.case_id) -> Flagged=$($t02Errors -join '; ')")

# T03: Constraint violation (0099 + CASE-SYN-03)
$t03RowA = $syntheticRows[1]
$t03RowB = $syntheticRows[2]
$t03Errors = @(Test-SupportRecord -Row $t03RowA -RowIndex 2) + @(Test-SupportRecord -Row $t03RowB -RowIndex 3)
$hasIdErr = @($t03Errors | Where-Object { $_ -like "*case_id '0099' must match text pattern CASE-XXXX*" }).Count -gt 0
$hasActionErr = @($t03Errors | Where-Object { $_ -like "*expected_action 'auto_reply' not in*" }).Count -gt 0
$hasPrivacyErr = @($t03Errors | Where-Object { $_ -like "*privacy/unknown request must have expected_action='abstain'*" }).Count -gt 0
$t03Passed = $hasIdErr -and $hasActionErr -and $hasPrivacyErr
$evidenceLines.Add("[T03 - Constraint violation] Inputs=[$($t03RowA.case_id), $($t03RowB.case_id)] -> Flagged=$($t03Errors -join ' | ')")

# T04: Abstention verification on normal matrix
$unknownGroup = $matrix | Where-Object { $_.intent -eq "unknown request" } | Select-Object -First 1
$t04Passed = ($null -ne $unknownGroup) -and ($unknownGroup.expected_action -eq "abstain") -and ($unknownGroup.reference_answer -eq "No verified answer is available.")
$evidenceLines.Add("[T04 - Abstention policy check] intent=$($unknownGroup.intent), count=$($unknownGroup.record_count), action=$($unknownGroup.expected_action), answer='$($unknownGroup.reference_answer)'")

$validationRows = @(
    [pscustomobject]@{
        test_id   = "T01"
        test_case = "Normal input"
        expected  = "All 24 practice records pass schema/constraint checks and group cleanly into 3 intents (8 each) with defined actions."
        observed  = "Loaded $($practiceRows.Count) rows with $($t01Errors.Count) errors; grouped into $($matrix.Count) intents ($countsSummary)."
        pass_fail = if ($t01Passed) { "PASS" } else { "FAIL" }
        evidence  = "output/intent-matrix.csv; output/test-evidence.txt [T01]"
    },
    [pscustomobject]@{
        test_id   = "T02"
        test_case = "Missing or empty input"
        expected  = "Synthetic row CASE-SYN-01 with empty question and reference_answer is flagged explicitly without silent replacement."
        observed  = "Validator flagged: $($t02Errors -join '; ')"
        pass_fail = if ($t02Passed) { "PASS" } else { "FAIL" }
        evidence  = "working/synthetic-test-cases.csv (CASE-SYN-01); output/test-evidence.txt [T02]"
    },
    [pscustomobject]@{
        test_id   = "T03"
        test_case = "Constraint violation"
        expected  = "Validator rejects non-text case_id ('0099'), disallowed action ('auto_reply'), and privacy disclosure with action='answer' (CASE-SYN-03)."
        observed  = "Validator rejected with $($t03Errors.Count) violations: $($t03Errors -join '; ')"
        pass_fail = if ($t03Passed) { "PASS" } else { "FAIL" }
        evidence  = "working/synthetic-test-cases.csv (0099, CASE-SYN-03); output/test-evidence.txt [T03]"
    },
    [pscustomobject]@{
        test_id   = "T04"
        test_case = "Abstention verification (extra)"
        expected  = "All 'unknown request' privacy queries map strictly to expected_action='abstain' and 'No verified answer is available.'"
        observed  = "unknown request count=$($unknownGroup.record_count), action='$($unknownGroup.expected_action)'."
        pass_fail = if ($t04Passed) { "PASS" } else { "FAIL" }
        evidence  = "output/intent-matrix.csv; output/test-evidence.txt [T04]"
    }
)

$matrixHeaders = @(
    "intent",
    "record_count",
    "case_ids",
    "sample_questions",
    "expected_action",
    "reference_answer",
    "abstention_or_routing_policy",
    "data_source"
)
Write-CleanCsv -Path $IntentMatrixCsv -Headers $matrixHeaders -Rows $matrix

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($IntentMatrixJson, ($matrix | ConvertTo-Json -Depth 4), $utf8NoBom)

$validationHeaders = @("test_id", "test_case", "expected", "observed", "pass_fail", "evidence")
Write-CleanCsv -Path $ValidationResultsCsv -Headers $validationHeaders -Rows $validationRows

[System.IO.File]::WriteAllLines($EvidenceLogPath, $evidenceLines.ToArray(), $utf8NoBom)

foreach ($row in $validationRows) {
    Write-Output "$($row.test_id) ($($row.test_case)): $($row.pass_fail) -> $($row.observed)"
}
