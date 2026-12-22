#requires -Version 7
<#
.SYNOPSIS
  Runs the REAL Tooling/update-static-data.ps1 end to end, offline, with the icon CDN stubbed to serve a
  mix of good icons and 404s, and checks the icon pack survives a second run (strict-mode regression).

.DESCRIPTION
  Invoke-WebRequest is replaced by a function (functions outrank cmdlets, and one defined here is visible
  to the script it calls) serving: /api/builds, CurrencyTypes and Achievement CSVs built from the ids the
  real data files declare, an icons listfile of 30 names, and the zamimg icon CDN, where one name 404s.

  The first run packs 29 icons and records the 404 as a zero-length entry. The second run reads that blob
  back (Read-IconBlob) and must produce the same bytes and the same one-unavailable count: a zero-length
  entry read back as $null once threw "The property 'Length' cannot be found" under Set-StrictMode, which
  the script enables (#1077). Also checks the first run's output is stable under -Check.

  Plain PowerShell, not Pester; a step of the test.yml `wago-build-resolution` job. Exit 0 = pass; 1 = fail.

  pwsh Tooling/tests/update-static-data.icons.test.ps1
#>
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script  = Join-Path $PSScriptRoot '..' 'update-static-data.ps1'
$repo    = Join-Path $PSScriptRoot '..' '..'
$script:Failures = 0
function Test-Case([string]$Name, $Expected, $Actual) {
  if ("$Actual" -eq "$Expected") { Write-Output "PASS $Name" }
  else { Write-Output "FAIL ${Name}: expected '$Expected', got '$Actual'"; $script:Failures++ }
}

# Ids the real data files declare, so the script's own parsing and filtering are what is exercised.
$cur = Get-Content -Raw (Join-Path $repo 'Warbandeer_Characters/data/currency.lua')
$curIds = [regex]::Matches($cur.Substring($cur.IndexOf('Currency.fields')), '(?<![.\w])id\s*=\s*(\d+)') |
  ForEach-Object { [int]$_.Groups[1].Value } | Sort-Object -Unique
$cat = Get-Content -Raw (Join-Path $repo 'Warbandeer_Characters/data/achievementcatalog.lua')
$catIds = [regex]::Matches([regex]::Replace($cat.Substring($cat.IndexOf('ns.AchievementCatalog')), '--[^\r\n]*', ''), '\d+') |
  ForEach-Object { [int]$_.Value } | Sort-Object -Unique

$global:IconsCsvCur = "ID,Name_lang,InventoryIconFileID,MaxQty,Quality`n" + (($curIds | ForEach-Object { "$_,Cur $_,$(100 + ($_ % 30)),100,1" }) -join "`n") + "`n"
$global:IconsCsvAch = "ID,Title_lang,Points,IconFileID`n" + (($catIds | ForEach-Object { "$_,Ach $_,10,$(100 + ($_ % 30))" }) -join "`n") + "`n"
# fdid 101 is the one the CDN does not carry.
$global:IconsList = '{' + ((0..29 | ForEach-Object { """$(100 + $_)"":""interface/icons/$(if ($_ -eq 1) { 'inv_missing' } else { "inv_$_" }).blp""" }) -join ',') + '}'

function Invoke-WebRequest {
  param([string]$Uri, [switch]$UseBasicParsing, $TimeoutSec, $ErrorAction, $UserAgent, $Headers)
  if ($Uri -like '*api/builds')      { return [pscustomobject]@{ Content = '{"wow":[{"version":"12.0.7.1","created_at":"2026-01-01 00:00:00"}]}' } }
  if ($Uri -like '*CurrencyTypes*')  { return [pscustomobject]@{ Content = $global:IconsCsvCur } }
  if ($Uri -like '*Achievement*')    { return [pscustomobject]@{ Content = $global:IconsCsvAch } }
  if ($Uri -like '*api/files*')      { return [pscustomobject]@{ Content = $global:IconsList } }
  if ($Uri -like '*zamimg*') {
    if ($Uri -like '*inv_missing.jpg') {
      $resp = [System.Net.Http.HttpResponseMessage]::new([System.Net.HttpStatusCode]::NotFound)
      throw [Microsoft.PowerShell.Commands.HttpResponseException]::new('404', $resp)
    }
    return [pscustomobject]@{ Content = [byte[]](0xFF, 0xD8, 1, 2, 3) }
  }
  throw "unexpected request: $Uri"
}

$tmp = Join-Path ([System.IO.Path]::GetTempPath()) "static-data-icons-$([guid]::NewGuid().ToString('N'))"
$null = New-Item -ItemType Directory -Path $tmp
$out = Join-Path $tmp 'static-data.json'
$icon = Join-Path $tmp 'icons.bin'

function Invoke-Generator([switch]$Check) {
  $lines = [System.Collections.Generic.List[string]]::new()
  $global:LASTEXITCODE = $null
  $threw = ''
  try {
    & $script -OutFile $out -IconFile $icon -MinRows 3 -MinAchievementRows 3 -MinIcons 3 -Check:$Check *>&1 |
      ForEach-Object { $null = $lines.Add([string]$_) }
  } catch { $threw = $_.Exception.Message }
  @{ Text = ($lines -join "`n"); Exit = $global:LASTEXITCODE; Threw = $threw }
}

try {
  $r1 = Invoke-Generator
  Test-Case 'first run: no error' '' $r1.Threw
  Test-Case 'first run: 29 packed, 1 unavailable' $true ($r1.Text -match '29 distinct icons packed, 29 newly downloaded, 1 unavailable')
  $bytes1 = [System.IO.File]::ReadAllBytes($icon)

  $r2 = Invoke-Generator
  Test-Case 'second run (blob read back): no error' '' $r2.Threw
  Test-Case 'second run: nothing re-downloaded, same unavailable count' $true ($r2.Text -match '29 distinct icons packed, 0 newly downloaded, 1 unavailable')
  Test-Case 'second run: output already current' $true ($r2.Text -match 'No changes')
  Test-Case 'second run: icons.bin unchanged' ([Convert]::ToHexString($bytes1)) ([Convert]::ToHexString([System.IO.File]::ReadAllBytes($icon)))

  $r3 = Invoke-Generator -Check
  Test-Case '-Check: exit 0' 0 $r3.Exit
} finally {
  Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}

if ($script:Failures) { Write-Output "FAILED: $($script:Failures) case(s)"; exit 1 }
Write-Output 'OK: all cases passed'
exit 0
