<#
.SYNOPSIS
  Regenerate the inner `sets = { ... }` blocks of the hand-curated body files
  Warbandeer_Collected/data/sets.lua + data/sets_late.lua from live wago.tools
  TransmogSet data. (data/sets_expand.lua is owned by the separate -Expand mode.)

.DESCRIPTION
  Downloads the TransmogSet + ItemNameDescription tables once and rewrites each
  group's `sets = { ... }` block in place — ordered by classId with empty `{}`
  placeholders for missing classes.

  Two wago facts drive it:
    * A set's ClassMask is a bitfield of the classes it covers — a classic tier
      set is one class (1 = Warrior), a Raid Finder "armor type" set covers
      several (35 = Warrior|Paladin|Death Knight). The mask is decomposed so the
      set lands in every class slot it fills.
    * Several addon groups share one TransmogSetGroupID, one per difficulty
      (Antorus is four groups, all id 62). They are told apart by each set's
      ItemNameDescriptionID, which ItemNameDescription labels "Raid Finder" /
      "Normal" / "Heroic" / "Mythic" / etc. The difficulty is read from the
      group's curated `name` suffix — e.g. "Antorus ... (Heroic)" — and used to
      pick the matching rows.

  Everything else is preserved byte-for-byte: the `ns.Releases` / `ns.ReleaseIcons`
  preamble, all comments, and every group's curated metadata (`id`, `name`,
  `release`, `instance`, `difficulty`, `minLevel`). Group names are never touched.

  CONSERVATIVE: a group is rewritten only when its rows can be confidently
  resolved — the id exists in wago AND (the name's difficulty suffix maps to a
  label present for that id, OR the group has no suffix and its id carries a
  single difficulty). Anything else (Wrath 10/25-man tiers, custom "Timerunning"
  labels, ambiguous ids) is left exactly as written. To add a new tier, insert a
  group with an empty `sets = {}` and re-run.

  See UPDATING.md in this folder for the full workflow.

.PARAMETER SetsFile  Path to data/sets.lua. Defaults to ../data/sets.lua.
.PARAMETER Build     Optional client build (e.g. 11.2.0.61871). Omit for current.
.PARAMETER Check     Don't write; exit 1 if the file would change (CI staleness).
.PARAMETER AllowSkips  With -Expand: write sets_expand.lua even when a group or set was skipped (default: refuse, #1069).
.PARAMETER Forever   Generate data/sets_forever.lua (Forever's own transmog sets) from the newest wago build of
                     -Product (default wow_classic_beta) whose version starts with -VersionPrefix (default 1.60.).
                     -Build pins one. Exits when done. See UPDATING.md ("Forever").
                     With -Weapons: generate data/weaponsources_forever.lua (Forever's own weapon appearances)
                     from the same build pick instead. See UPDATING.md ("Forever weapons").

.EXAMPLE
  pwsh ./update-sets.ps1
.EXAMPLE
  pwsh ./update-sets.ps1 -Check
.EXAMPLE
  pwsh ./update-sets.ps1 -Forever -Build 1.60.1.70450
.EXAMPLE
  pwsh ./update-sets.ps1 -Weapons -Forever -Build 1.60.1.70450
#>
[CmdletBinding()]
param(
  [string]$SetsFile = (Join-Path $PSScriptRoot '..' 'data' 'sets.lua'),
  [string]$Product = 'wow',
  [string]$Build,
  [int]$MinRows = 1000,       # abort if TransmogSet returns fewer (incomplete download)
  [int]$MaxDeletePct = 5,     # abort if regeneration would drop more than this % of sets
  [switch]$Check,
  [switch]$AllowSkips,        # -Expand: write sets_expand.lua even if a group/set was skipped (default: refuse, #1069)
  # PTR-delta mode: regenerate data/sets_ptr.lua (ns.PtrSets) from the diff between
  # the latest live (wow) and PTR TransmogSet tables — sets on the PTR but not yet on
  # live ("upcoming"). The PTR is the newest patch above live across wago's two PTR
  # products, wowt and wowxptr (nothing ahead -> an empty preview). Volatile; run on
  # demand, not on the weekly cadence.
  [switch]$PtrDelta,
  [string]$PtrFile = (Join-Path $PSScriptRoot '..' 'data' 'sets_ptr.lua'),
  # "New in this patch" id lists the unrated helper reads (data/newsets.lua, data/newlooks.lua): the set ids /
  # weapon look ids of the PTR delta, stamped with the PTR patch. Written by -PtrDelta / -Weapons -PtrDelta,
  # unioned within a patch, replaced when a newer patch's delta appears, and left alone while the delta is
  # empty -- so they outlive the preview being cleared when the patch goes live.
  [string]$NewSetsFile = (Join-Path $PSScriptRoot '..' 'data' 'newsets.lua'),
  [string]$NewLooksFile = (Join-Path $PSScriptRoot '..' 'data' 'newlooks.lua'),
  [string]$LiveBuild,         # explicit live build for the delta (default: latest wow)
  [string]$PtrBuild,          # explicit PTR build for the delta (default: the newest patch above live across wowt and wowxptr; none ahead -> empty preview)
  # Coverage-audit mode: report the wago TransmogSet groups we DON'T curate in
  # ns.Sets yet, categorized so a human can pick which to add. Writes a markdown
  # report; touches no Lua. See UPDATING.md ("Auditing coverage").
  [switch]$AuditCoverage,
  [string]$ReportFile = (Join-Path $PSScriptRoot 'coverage-report.md'),
  # Expand mode: auto-generate one curated ns.Sets row per wago label for each group
  # listed in tools/expand-groups.txt ("id:Category" lines), into data/sets_expand.lua
  # — the mechanical way to capture recolor/multi-source mega-sets without hand-seeding
  # dozens of shells. The file is the canonical spec, so a refresh is just `-Expand`
  # (no args). See UPDATING.md.
  [switch]$Expand,
  [string]$ExpandFile = (Join-Path $PSScriptRoot 'expand-groups.txt'),
  # Set-level audit: the group audit is 100%, but within captured groups we render only a
  # representative per class (overlap labels, merges, excludes). -AuditSets diffs every
  # placeable wago SET against the cells in sets.lua and writes the un-rendered ones as
  # rows under an ephemeral "Review" category into data/sets_review.lua — so they can be
  # browsed in-game (filter Category → Review) and triaged. Local-only: the committed file
  # is an empty stub; `git checkout` it when done. See UPDATING.md.
  [switch]$AuditSets,
  [string]$ReviewFile = (Join-Path $PSScriptRoot '..' 'data' 'sets_review.lua'),
  # Output file for the -Expand block — its own data file (loaded after sets.lua in the
  # .toc) so the generated rows don't bloat the hand-curated body. Owned wholesale by -Expand.
  [string]$ExpandSetsFile = (Join-Path $PSScriptRoot '..' 'data' 'sets_expand.lua'),
  # Weapons mode: generate data/weaponsources.lua (ns.WeaponSources) — every weapon/off-hand
  # APPEARANCE bucketed by source (row) x weapon type (column), derived from DB2. Blizzard never
  # grouped weapons into TransmogSet records, so the grouping is derived. Self-contained; see UPDATING.md.
  [switch]$Weapons,
  [string]$WeaponsFile = (Join-Path $PSScriptRoot '..' 'data' 'weaponsources.lua'),
  # Weapon PTR-preview delta: with -PtrDelta, -Weapons regenerates data/weaponsources_ptr.lua
  # (ns.WeaponPtrSources) — weapon/off-hand APPEARANCES on the PTR (wowt or wowxptr) but not yet on live (wow),
  # bucketed like weaponsources.lua. Volatile; the daily watcher runs it patch-gated. See UPDATING.md.
  [string]$WeaponsPtrFile = (Join-Path $PSScriptRoot '..' 'data' 'weaponsources_ptr.lua'),
  # Seed-shells mode: auto-generate the curated live-grid SHELLS for a newly-live patch's
  # uncaptured transmog groups — the mechanical half of the collected-curate-live / "Patch-day
  # baseline" curation (see UPDATING.md). REVIEW-ONLY: writes a scratch text file, never
  # sets_late.lua. Source is -AuditCoverage's uncaptured live groups (or an explicit -Groups list).
  [switch]$SeedShells,
  [string]$SeedFile = (Join-Path $PSScriptRoot 'seed-shells.txt'),
  [string]$Groups,            # -SeedShells: explicit wago group ids to seed, comma-separated e.g. 404,401 (default: every uncaptured live group)
  [int]$MinLevel = 80,        # -SeedShells: minLevel stamped on raid shells (current-expansion cap; maintainer verifies)
  # Forever mode: generate data/sets_forever.lua (ns.Sets for WoW: Forever, one row per set) from Forever's own
  # build. Its sets all have ClassMask 0, which every other mode skips, so it has a mode of its own. -Product
  # defaults to wow_classic_beta and -VersionPrefix to 1.60. when -Forever is given without them; -Build pins.
  [switch]$Forever,
  [string]$ForeverFile = (Join-Path $PSScriptRoot '..' 'data' 'sets_forever.lua'),
  # -Weapons -Forever: Forever's own weapon appearances (ns.WeaponSources on that client) into this file.
  [string]$WeaponsForeverFile = (Join-Path $PSScriptRoot '..' 'data' 'weaponsources_forever.lua'),
  [string]$VersionPrefix = ''  # -Forever: only builds whose version starts with this (keeps its trailing dot: '1.60.')
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
# Identify ourselves to wago.tools on every request (same UA as Tooling/lint-stale-ids.ps1), so the
# suite's automated traffic is attributable rather than an anonymous client. One default covers every
# Invoke-WebRequest below — the per-mode CSV helpers and the /api/builds lookups alike.
$PSDefaultParameterValues['Invoke-WebRequest:UserAgent'] = 'Warbandeer-suite-ci (github.com/nazumods/wow)'
$SetsFile = (Resolve-Path -LiteralPath $SetsFile).Path

# Shared by every mode below (each used to define its own identical copy).
# One wago.tools DB2 table as CSV rows, pinned to a build (the bare endpoint serves PTR too).
function Get-WagoCsv([string]$table, [string]$build) {
  $url = "https://wago.tools/db2/$table/csv?build=$build"
  Write-Host "Fetching $url" -ForegroundColor Cyan
  (Invoke-WebRequest -Uri $url -UseBasicParsing -ErrorAction Stop).Content | ConvertFrom-Csv
}
# Column names of a parsed CSV; empty for a header-only table, so a missing-column check reports the
# column (strict mode throws on `$rows[0]` of an empty result instead).
function Get-CsvColumns($rows) {
  $first = $rows | Select-Object -First 1
  if ($first) { $first.PSObject.Properties.Name } else { @() }
}
# Escape a value for a double-quoted Lua string literal.
function LuaEsc([string]$s) { $s.Replace('\', '\\').Replace('"', '\"') }

# Write one "new in this patch" id file (data/newsets.lua or data/newlooks.lua).
#   - No ids (an empty delta: nothing ahead of live, or the patch just went live) -> the file is left
#     exactly as it is, which is what keeps the last patch's ids after the preview is cleared.
#   - Same patch already stamped -> union, so ids from earlier builds of the patch are never dropped
#     (sets are added and removed between PTR builds).
#   - A different patch -> replace: the next patch's delta has appeared.
# Returns the text it wrote, or $null when it wrote nothing. Output is deterministic (sorted ids), so a
# re-run with unchanged data is no diff.
function Write-NewIdsFile([string]$Path, [string]$Field, [string]$Source, [int[]]$Ids, [string]$PtrBuild) {
  if (-not $Ids -or $Ids.Count -eq 0) { Write-Host "No new ids for $Field -- left $Path as is." -ForegroundColor Green; return $null }
  $patch = ($PtrBuild -split '\.')[0..2] -join '.'
  $all = [System.Collections.Generic.SortedSet[int]]::new()
  foreach ($i in $Ids) { [void]$all.Add($i) }
  if (Test-Path -LiteralPath $Path) {
    $cur = [System.IO.File]::ReadAllText($Path)
    if ($cur -match 'patch\s*=\s*"([^"]+)"' -and $Matches[1] -eq $patch) {
      foreach ($m in [regex]::Matches($cur, '\[(\d+)\]\s*=\s*true')) { [void]$all.Add([int]$m.Groups[1].Value) }
    }
  }
  $L = [System.Collections.Generic.List[string]]::new()
  $L.Add('---@type Warbandeer_Collected')
  $L.Add('local ns = select(2, ...)')
  $L.Add("-- Generated from the wago.tools $Source delta by tools/update-sets.ps1 ($PtrBuild patch $patch). Do not hand-edit.")
  $L.Add('-- Ids added in the stamped patch. Kept after the patch goes live (the preview is cleared, this is not) and')
  $L.Add('-- replaced only when the next patch''s delta appears. See UPDATING.md.')
  $L.Add('')
  $L.Add('---@class Warbandeer_Collected')
  $L.Add("---@field $Field { patch: string?, ids: table<number, boolean> }")
  $L.Add("ns.$Field = { patch = ""$patch"", ids = {")
  $sorted = @($all)
  for ($i = 0; $i -lt $sorted.Count; $i += 8) {
    $end = [Math]::Min($i + 7, $sorted.Count - 1)
    $L.Add('  ' + (($sorted[$i..$end] | ForEach-Object { "[$_] = true," }) -join ' '))
  }
  $L.Add('} }')
  $text = ($L -join "`n") + "`n"
  if ((Test-Path -LiteralPath $Path) -and ([System.IO.File]::ReadAllText($Path) -eq $text)) { Write-Host "No changes -- $Path already current." -ForegroundColor Green; return $null }
  [System.IO.File]::WriteAllText($Path, $text, [System.Text.UTF8Encoding]::new($false))
  Write-Host "Wrote $Path ($($all.Count) ids, patch $patch)." -ForegroundColor Green
  return $text
}

# Single source of truth for deliberately-excluded wago groups/rows (tools/excludes.txt),
# read by both -AuditCoverage and -Expand. Two granularities:
#   <id>          — whole group: the audit won't list it as uncaptured, and -Expand skips
#                   every label. For content we'll never add (test placeholders, sets whose
#                   shape doesn't fit the class grid).
#   <id>:<label>  — one label-row: -Expand skips just that row (the group still counts as
#                   captured via its other labels). For -Expand rows that render empty on a
#                   live client (defunct-event sources that don't resolve to items).
# '#' starts a comment. Returns @{ groups = @{[int]=$true}; rows = @{"id|label"=$true} }.
function Get-Excludes {
  $g = @{}; $r = @{}; $s = @{}
  $f = Join-Path $PSScriptRoot 'excludes.txt'
  if (Test-Path -LiteralPath $f) {
    foreach ($ln in (Get-Content -LiteralPath $f)) {
      $t = ($ln -split '#', 2)[0].Trim()
      if (-not $t) { continue }
      if ($t -match '^set:\s*(\d+)') { $s[[int]$Matches[1]] = $true }   # -AuditSets only: drop one wago set id (data-quirk twin/orphan)
      elseif ($t -match ':') { $kv = $t -split ':', 2; $r["$([int]$kv[0].Trim())|$($kv[1].Trim())"] = $true }
      else { $g[[int]$t] = $true }
    }
  }
  return @{ groups = $g; rows = $r; sets = $s }
}

# Every wago group id referenced by tools/expand-groups.txt — the leading id of each
# normal/single/byset line, plus all components of each `merge` line. A merged row keeps
# only the lowest id, so the others vanish from sets.lua; the audit reads these so it
# still counts them as captured (not "uncaptured"). Returns @{[int]=$true}.
function Get-ExpandIds([string]$file) {
  $ids = @{}
  if (Test-Path -LiteralPath $file) {
    foreach ($ln in (Get-Content -LiteralPath $file)) {
      $t = ($ln -split '(?:^|\s)#', 2)[0].Trim()
      if (-not $t) { continue }
      if ($t -match '^mergelabels\s+(\S+)') { foreach ($x in ($Matches[1] -split '\+')) { $ids[[int]$x] = $true } }
      elseif ($t -match '^merge\s+(\S+)') { foreach ($x in ($Matches[1] -split '\+')) { $ids[[int]$x] = $true } }
      elseif ($t -match '^mergeseason\s+(\d+)') { $ids[[int]$Matches[1]] = $true }
      elseif ($t -match '^(\d+)') { $ids[[int]$Matches[1]] = $true }
    }
  }
  return $ids
}

# The wago /api/builds entry -Forever pulls (same logic as Tooling/update-static-data.ps1 Select-WagoBuild; this script is
# standalone, so it is copied, not imported). An explicit -Build is pinned outright and must be listed. Otherwise the
# NEWEST BY DATE within -VersionPrefix -- never the first listed: wow_classic_beta is a shared bucket of several Classic
# betas whose first entry is another family's build. Compared as dates, not text. $VersionPrefix keeps its trailing dot
# ('1.60.' does not match '1.600.').
function Select-WagoBuild($List, [string]$Build, [string]$VersionPrefix, [string]$Product = '') {
  if ($Build) {
    $pinned = $List | Where-Object { $_.version -eq $Build } | Select-Object -First 1
    if (-not $pinned) { throw "wago.tools has no build '$Build' for product '$Product'." }
    return $pinned
  }
  $found = $List
  if ($VersionPrefix) {
    $found = $found | Where-Object { $_.version.StartsWith($VersionPrefix, [System.StringComparison]::Ordinal) }
  }
  $newest = $found | Sort-Object { [datetime]$_.created_at } -Descending | Select-Object -First 1
  if (-not $newest) {
    $family = if ($VersionPrefix) { " whose version starts with '$VersionPrefix'" } else { '' }
    throw "wago.tools has no '$Product' build$family."
  }
  return $newest
}

# Which wago PTR build a -PtrDelta preview should read (nazumods/wow#945). wago keeps Blizzard's PTRs
# under two products -- `wowt` and `wowxptr` -- and a patch cycle can run on either (the 12.1.5 PTR
# lived on wowxptr while wowt stopped at 12.1.0), so the PTR source is chosen across both, never
# from `wowt` alone. $Builds is wago's /api/builds object (product -> builds, newest first by
# convention, but the head here is the newest by created_at, not by position).
#   * Explicit -PtrBuild: used as given (no "ahead of live" filter); Product = the first of the two
#     products listing exactly that version, else 'unlisted'.
#   * Otherwise: each product's head; candidates = heads whose PATCH (first three components,
#     compared numerically: 12.1.10 > 12.1.9) is strictly above the live build's patch. The highest
#     patch wins, a tie going to the newer created_at. No candidate -> Version/Product = $null: no
#     PTR stream is ahead of live, and the preview is empty.
# Returns [pscustomobject]@{ Version; Product; Date; Heads } -- Heads is a printable summary of the
# heads of the products wago lists ("wowt 12.1.0.69587, wowxptr 12.1.5.70340").
function Resolve-PtrSource($Builds, [string]$LiveBuild, [string]$PtrBuild) {
  $products = @('wowt', 'wowxptr')
  function ParseWagoDate([string]$s) {
    $d = [datetime]::MinValue
    if ($s -and [datetime]::TryParse($s, [cultureinfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::AssumeUniversal, [ref]$d)) { return $d }
    return [datetime]::MinValue
  }
  # A component that is not a number counts as 0 (a malformed head can then never be "ahead"; it must
  # not throw the whole run -- the other product may be the right answer).
  function PatchOf([string]$v) {
    $p = $v -split '\.'
    ,@(0..2 | ForEach-Object { $n = 0; if ($_ -lt $p.Count -and [int]::TryParse($p[$_], [ref]$n)) { $n } else { 0 } })
  }
  function ComparePatch([int[]]$a, [int[]]$b) {
    for ($i = 0; $i -lt 3; $i++) { if ($a[$i] -ne $b[$i]) { return $(if ($a[$i] -gt $b[$i]) { 1 } else { -1 }) } }
    return 0
  }
  $listed = [ordered]@{}   # product -> every build entry that has a version
  foreach ($p in $products) {
    if ($Builds -and ($Builds.PSObject.Properties.Name -contains $p)) {
      $entries = @($Builds.$p | Where-Object { $_ -and $_.version })
      if ($entries.Count) { $listed[$p] = $entries }
    }
  }
  $heads = [ordered]@{}    # product -> its newest entry by created_at
  foreach ($p in $listed.Keys) {
    $heads[$p] = @($listed[$p] | Sort-Object { ParseWagoDate ([string]$_.created_at) } -Descending)[0]
  }
  # Neither PTR product listed (an empty or partial /api/builds): that is a wago hiccup, not "nothing is
  # ahead" -- fail the run (the old code threw here) instead of regenerating an empty preview over a
  # good one. An explicit -PtrBuild needs no list.
  if (-not $PtrBuild -and $heads.Count -eq 0) { throw "Could not resolve a PTR build: wago.tools lists no builds for $($products -join ' or ')." }
  $summary = (@($heads.Keys | ForEach-Object { "$_ $($heads[$_].version)" }) -join ', ')
  function DayOf($entry) { if ($entry) { ([string]$entry.created_at -split ' ')[0] } else { '' } }

  if ($PtrBuild) {
    foreach ($p in $listed.Keys) {
      $hit = $listed[$p] | Where-Object { $_.version -eq $PtrBuild } | Select-Object -First 1
      if ($hit) { return [pscustomobject]@{ Version = $PtrBuild; Product = $p; Date = (DayOf $hit); Heads = $summary } }
    }
    return [pscustomobject]@{ Version = $PtrBuild; Product = 'unlisted'; Date = ''; Heads = $summary }
  }

  $livePatch = PatchOf $LiveBuild
  $best = $null; $bestProduct = $null; $bestPatch = $null
  foreach ($p in $heads.Keys) {
    $patch = PatchOf ([string]$heads[$p].version)
    if ((ComparePatch $patch $livePatch) -le 0) { continue }
    $take = $false
    if ($null -eq $best) { $take = $true }
    else {
      $c = ComparePatch $patch $bestPatch
      if ($c -gt 0) { $take = $true }
      elseif ($c -eq 0 -and (ParseWagoDate ([string]$heads[$p].created_at)) -gt (ParseWagoDate ([string]$best.created_at))) { $take = $true }
    }
    if ($take) { $best = $heads[$p]; $bestProduct = $p; $bestPatch = $patch }
  }
  if ($null -eq $best) { return [pscustomobject]@{ Version = $null; Product = $null; Date = ''; Heads = $summary } }
  return [pscustomobject]@{ Version = [string]$best.version; Product = $bestProduct; Date = (DayOf $best); Heads = $summary }
}

# ── Shared coverage helpers (used by -AuditCoverage and -SeedShells) ──────────
# Heuristic category from a group's name + difficulty/variant labels. Ordered: first match
# wins, so specific signals (PvP brackets, Dungeon recolors) precede the generic raid
# difficulty words. A triage aid, NOT authoritative — every use is maintainer-verified. Single
# source of truth shared by the coverage report (bucket headings) and the seed-shell generator
# (the `category` a shell is stamped with).
$CoverageCatRules = [ordered]@{
  'PvP'                            = 'gladiator|elite|aspirant|combatant|rival|duelist|\bhonor\b|war mode|\bpvp\b|arena|conquest'
  'Dungeon / Mythic+'              = '^dungeon|dungeons|mythic\+|dawn of the infinite|time rifts|horrific vision'
  'Delve'                          = 'delve'
  'Raid'                           = 'raid finder|\bnormal\b|\bheroic\b|\bmythic\b|\d+\s*player'
  'Profession / Crafted'           = 'craft|profession'
  'Trading Post / Anniversary'     = 'trading post|anniversary'
  'Timewalking'                    = 'timewalking'
  'Reputation / Renown / Campaign' = 'renown|campaign|reputation|quest reward'
  'World drops / quests'           = 'world drop|world quest|world and weekly|treasures|weekly|\bquest'
}
function Get-CoverageCategory([string]$name, [string[]]$labels) {
  $text = (@($name) + $labels) -join ' '
  foreach ($cat in $CoverageCatRules.Keys) { if ($text -match "(?i)$($CoverageCatRules[$cat])") { return $cat } }
  return 'Event / feature / other'
}

# Bucket placeable TransmogSet rows (real group + >=1 class bit, non-test) into one aggregate
# per group id: name, set count, max ExpansionID, the difficulty/variant label set, and a
# `hasBare` flag (any placeable row with NO label). The shared "what groups exist and what they
# look like" computation behind both the coverage report and the seed-shell generator.
# $grpName / $indLabel are the id->name / id->label maps.
function Get-TransmogGroupAggregate($tsRows, $grpName, $indLabel) {
  $grp = @{}
  foreach ($r in $tsRows) {
    $gid = 0; [void][int]::TryParse($r.TransmogSetGroupID, [ref]$gid); if ($gid -le 0) { continue }
    $mask = 0; [void][int]::TryParse($r.ClassMask, [ref]$mask); if ($mask -le 0) { continue }
    if (([string]$grpName[$gid]) -match '^(?i)test\b') { continue }   # skip Blizzard test placeholders
    if (-not $grp.ContainsKey($gid)) {
      $grp[$gid] = @{ name = $grpName[$gid]; sets = 0; exp = -1; labels = (New-Object 'System.Collections.Generic.HashSet[string]'); hasBare = $false }
    }
    $grp[$gid].sets++
    $e = 0; [void][int]::TryParse($r.ExpansionID, [ref]$e); if ($e -gt $grp[$gid].exp) { $grp[$gid].exp = $e }
    $ind = 0; [void][int]::TryParse($r.ItemNameDescriptionID, [ref]$ind)
    # The no-label ('') rows are tracked separately (hasBare), NOT added to labels: the normal
    # filler treats '' as its own label key, so a group mixing labeled + unlabeled rows can't be
    # shelled cleanly. -AuditCoverage ignores hasBare; -SeedShells reads it to flag that shape.
    if ($indLabel.ContainsKey($ind) -and $indLabel[$ind]) { [void]$grp[$gid].labels.Add($indLabel[$ind]) } else { $grp[$gid].hasBare = $true }
  }
  return $grp
}

# Curated wago group ids already in ns.Sets: the group-level `id = N,` lines across both
# hand-curated body files, plus every merge-component id referenced by expand-groups.txt (a
# merged row keeps only its lowest id, so the others are captured but have no `id = N,` line).
function Get-CuratedGroupIds([string]$setsFile, [string]$expandFile) {
  $curated = @{}
  foreach ($bf in @($setsFile, (Join-Path (Split-Path $setsFile) 'sets_late.lua'))) {
    if (-not (Test-Path -LiteralPath $bf)) { continue }
    foreach ($ln in (Get-Content -LiteralPath $bf)) { if ($ln -match '^\s+id\s*=\s*(\d+),\s*$') { $curated[[int]$Matches[1]] = $true } }
  }
  foreach ($k in (Get-ExpandIds $expandFile).Keys) { $curated[$k] = $true }
  return $curated
}

# ── Coverage-audit mode ──────────────────────────────────────────────────────
# Report the wago TransmogSetGroups we DON'T yet curate in ns.Sets, with enough
# metadata (expansion, difficulty/variant labels, set count) to triage which to
# add. Self-contained (own single-build download); writes markdown, touches no Lua,
# and exits before the normal refresh below. Categories are heuristic — derived from
# each group's labels + name — so a human can scan, not a source of truth.
if ($AuditCoverage) {

  # Resolve the live build (pin it — the bare endpoint serves PTR too).
  $builds = (Invoke-WebRequest -Uri 'https://wago.tools/api/builds' -UseBasicParsing -ErrorAction Stop).Content | ConvertFrom-Json
  if (-not $Build) { $Build = $builds.wow[0].version }
  $bMatch = $builds.wow | Where-Object { $_.version -eq $Build } | Select-Object -First 1
  $bDate  = if ($bMatch) { ($bMatch.created_at -split ' ')[0] } else { '' }
  Write-Host "Coverage audit against wow build $Build $bDate" -ForegroundColor Cyan

  $tsRows  = Get-WagoCsv 'TransmogSet' $Build
  $grpRows = Get-WagoCsv 'TransmogSetGroup' $Build
  $indRows = Get-WagoCsv 'ItemNameDescription' $Build
  foreach ($col in @('ID', 'ClassMask', 'TransmogSetGroupID', 'ItemNameDescriptionID', 'ExpansionID')) {
    if ($col -notin (Get-CsvColumns $tsRows)) { throw "TransmogSet CSV missing '$col' — aborting." }
  }
  if ($tsRows.Count -lt $MinRows) { throw "TransmogSet returned $($tsRows.Count) rows (< $MinRows) — incomplete download, aborting." }

  $grpName = @{}; foreach ($g in $grpRows) { $grpName[[int]$g.ID] = ([string]$g.Name_lang).Trim() }
  $indLabel = @{}; foreach ($d in $indRows) { $id = 0; [void][int]::TryParse($d.ID, [ref]$id); if ($id -gt 0) { $indLabel[$id] = ([string]$d.Description_lang).Trim() } }

  # Expansion names from ns.Releases (parsed so they track the live data); release
  # index = ExpansionID + 1, so a 0-based list aligns directly with ExpansionID.
  $rel = @()
  $raw = [System.IO.File]::ReadAllText($SetsFile)
  if ($raw -match '(?s)ns\.Releases\s*=\s*\{(.*?)\}') {
    $rel = [regex]::Matches($Matches[1], '"([^"]*)"') | ForEach-Object { $_.Groups[1].Value }
  }
  function ExpName([int]$e) { if ($e -ge 0 -and $e -lt $rel.Count) { $rel[$e] } else { "Expansion $e" } }

  # Curated group ids, the placeable-group aggregate, and the category heuristic all come from
  # the shared coverage helpers above (also used by -SeedShells), so the report and the seed
  # generator agree on what's captured and how each group is categorized.
  $curated = Get-CuratedGroupIds $SetsFile $ExpandFile
  $grp = Get-TransmogGroupAggregate $tsRows $grpName $indLabel

  $excl = (Get-Excludes).groups
  $unc = @()
  foreach ($gid in ($grp.Keys | Sort-Object)) {
    if ($curated.ContainsKey($gid)) { continue }
    if ($excl.ContainsKey($gid)) { continue }   # deliberately excluded (excludes.txt)
    $g = $grp[$gid]
    $labels = @(@($g.labels) | Sort-Object)   # @() so a 0- or 1-label group stays an array: .Count throws on $null or a string under strict mode
    $unc += [pscustomobject]@{
      id = $gid; name = $g.name; exp = $g.exp; release = (ExpName $g.exp)
      sets = $g.sets; labels = $labels; category = (Get-CoverageCategory $g.name $labels)
    }
  }

  # ── Build the markdown report ──────────────────────────────────────────────
  function MdCell([string]$s) { ([string]$s).Replace('|', '\|') }
  $catOrder = @($CoverageCatRules.Keys) + 'Event / feature / other'
  $L = [System.Collections.Generic.List[string]]::new()
  $L.Add('# Collected coverage audit — uncaptured transmog-set groups')
  $L.Add('')
  $L.Add("Generated from wago.tools TransmogSet (product wow, build $Build$(if($bDate){", $bDate"})) by ``tools/update-sets.ps1 -AuditCoverage``.")
  $L.Add('')
  $L.Add("We curate **$($curated.Count) distinct wago group ids** in ``ns.Sets``. wago has **$($grp.Count) groups** with placeable rows; **$($excl.Count) are deliberately excluded** (``tools/excludes.txt``), leaving the **$($unc.Count)** below **not captured yet**. Categories are heuristic (from each group's difficulty/variant labels + name) — verify before adding. Inclusion is editorial: see ``tools/UPDATING.md``.")
  $L.Add('')
  $L.Add('## By category')
  $L.Add('')
  $L.Add('| Category | Groups |')
  $L.Add('| --- | ---: |')
  foreach ($c in $catOrder) { $n = @($unc | Where-Object { $_.category -eq $c }).Count; if ($n) { $L.Add("| $c | $n |") } }
  $L.Add('')
  $L.Add('## By expansion')
  $L.Add('')
  $L.Add('| Expansion | Groups |')
  $L.Add('| --- | ---: |')
  foreach ($e in ($unc | Select-Object -ExpandProperty exp -Unique | Sort-Object -Descending)) {
    $L.Add("| $(ExpName $e) | $(@($unc | Where-Object { $_.exp -eq $e }).Count) |")
  }
  $L.Add('')
  $L.Add('## Groups by category')
  $L.Add('')
  foreach ($c in $catOrder) {
    $rows = @($unc | Where-Object { $_.category -eq $c } | Sort-Object -Property @{e = { $_.exp }; Descending = $true}, name)
    if (-not $rows) { continue }
    $L.Add("### $c ($($rows.Count))")
    $L.Add('')
    $L.Add('| id | name | expansion | sets | difficulty / variant labels |')
    $L.Add('| ---: | --- | --- | ---: | --- |')
    foreach ($r in $rows) {
      $lab = if ($r.labels.Count) { ($r.labels | ForEach-Object { MdCell $_ }) -join ', ' } else { '_(none)_' }
      $L.Add("| $($r.id) | $(MdCell $r.name) | $($r.release) | $($r.sets) | $lab |")
    }
    $L.Add('')
  }

  $report = ($L -join "`n").TrimEnd() + "`n"
  [System.IO.File]::WriteAllText($ReportFile, $report, [System.Text.UTF8Encoding]::new($false))
  Write-Host "Wrote $ReportFile ($($unc.Count) uncaptured group(s))." -ForegroundColor Green
  exit 0
}

# ── Seed-shells mode ─────────────────────────────────────────────────────────
# Auto-generate the curated live-grid SHELLS for a newly-live patch's uncaptured transmog
# groups — the mechanical half of the "Patch-day baseline" curation the `collected-curate-live`
# issue asks for (the daily PTR watcher files it on exit 3). The live generator only FILLS
# existing `sets = {}` shells and can't tell a raid tier from a PvP season, so the shells still
# have to be authored by hand; this types them so the maintainer only reviews.
#
# SOURCE is -AuditCoverage's uncaptured live groups (or an explicit -Groups list), via the same
# shared aggregate + category heuristic. Each group is ROUTED by shape:
#   * Raid (labels are Raid Finder/Normal/Heroic/Mythic) -> one shell per difficulty,
#     name "<group> (<difficulty>)", instance a TODO to look up, category "Raid".
#   * PvP season (several bracket labels) -> one shell per bracket (incl. War Mode), label
#     verbatim, category "PvP".
#   * Several same-named armor-type groups (one set each) -> one expand-groups.txt
#     `merge <id>+... | Dungeon | <Name>` line, NOT shells.
#   * Any other single-label group (delve/renown/world/...) -> one bare-named shell.
#   * A non-raid/non-PvP group with several labels -> a review note (it's a -Expand mega-set,
#     not a shell) rather than a wrong single shell.
#
# REVIEW-ONLY: writes a scratch text file (never sets_late.lua). `category` stays the audit
# heuristic and raid `instance` a TODO — the maintainer verifies both, moves the reviewed shells
# into data/sets_late.lua and the merge lines into expand-groups.txt, and runs `update-sets.ps1`
# (+ `-Expand`) to fill. Self-contained (own single-build download); see UPDATING.md.
if ($SeedShells) {

  # Resolve the live build (pin it — the bare endpoint serves PTR too).
  $builds = (Invoke-WebRequest -Uri 'https://wago.tools/api/builds' -UseBasicParsing -ErrorAction Stop).Content | ConvertFrom-Json
  if (-not $Build) { $Build = $builds.wow[0].version }
  $bMatch = $builds.wow | Where-Object { $_.version -eq $Build } | Select-Object -First 1
  $bDate  = if ($bMatch) { ($bMatch.created_at -split ' ')[0] } else { '' }
  Write-Host "Seed shells against wow build $Build $bDate" -ForegroundColor Cyan

  $tsRows  = Get-WagoCsv 'TransmogSet' $Build
  $grpRows = Get-WagoCsv 'TransmogSetGroup' $Build
  $indRows = Get-WagoCsv 'ItemNameDescription' $Build
  foreach ($col in @('ID', 'ClassMask', 'TransmogSetGroupID', 'ItemNameDescriptionID', 'ExpansionID')) {
    if ($col -notin (Get-CsvColumns $tsRows)) { throw "TransmogSet CSV missing '$col' — aborting." }
  }
  if ($tsRows.Count -lt $MinRows) { throw "TransmogSet returned $($tsRows.Count) rows (< $MinRows) — incomplete download, aborting." }

  $grpName = @{}; foreach ($g in $grpRows) { $grpName[[int]$g.ID] = ([string]$g.Name_lang).Trim() }
  $indLabel = @{}; foreach ($d in $indRows) { $id = 0; [void][int]::TryParse($d.ID, [ref]$id); if ($id -gt 0) { $indLabel[$id] = ([string]$d.Description_lang).Trim() } }

  $grp = Get-TransmogGroupAggregate $tsRows $grpName $indLabel

  # Select the groups to seed: an explicit -Groups list (verbatim — for re-running a known patch
  # or a subset), else every uncaptured live group (the audit's source: placeable groups minus
  # curated minus deliberately-excluded).
  if ($Groups) {
    # -Groups is a string, not [int[]] — a comma list stays ONE token under `pwsh script.ps1
    # -Groups 404,401` (an int[] param there would fail to bind), so split + parse it here. The
    # split also tolerates a *quoted* space list ("404 401"); an unquoted one binds only the first.
    $reqIds = @($Groups -split '[,\s]+' | Where-Object { $_ -match '^\d+$' } | ForEach-Object { [int]$_ })
    if (-not $reqIds) { throw "-Groups '$Groups' has no numeric group ids." }
    $pick = @($reqIds | Where-Object { $grp.ContainsKey($_) } | Sort-Object -Unique)
    $missing = @($reqIds | Where-Object { -not $grp.ContainsKey($_) })
    if ($missing) { Write-Warning "No placeable rows for group id(s): $($missing -join ', ') — skipped." }
    $source = "explicit -Groups ($($pick.Count) of $($reqIds.Count) requested)"
  } else {
    $curated = Get-CuratedGroupIds $SetsFile $ExpandFile
    $excl = (Get-Excludes).groups
    $pick = @($grp.Keys | Where-Object { -not $curated.ContainsKey($_) -and -not $excl.ContainsKey($_) } | Sort-Object)
    $source = "$($pick.Count) uncaptured live group(s)"
  }
  Write-Host "Seeding $($pick.Count) group(s): $source" -ForegroundColor Cyan

  # Short `category` token stamped on shells / merge lines (the sets.lua field), mapped from the
  # verbose audit heuristic. Maintainer-verified, so an approximate token is fine; an unmapped
  # category falls through to its verbose name.
  $catToken = @{
    'PvP' = 'PvP'; 'Dungeon / Mythic+' = 'Dungeon'; 'Delve' = 'Delve'; 'Raid' = 'Raid'
    'Profession / Crafted' = 'Crafted'; 'Trading Post / Anniversary' = 'Trading Post'
    'Timewalking' = 'Timewalking'; 'Reputation / Renown / Campaign' = 'Renown'
    'World drops / quests' = 'World'; 'Event / feature / other' = 'Event'
  }
  function Tok([string]$cat) { if ($catToken.ContainsKey($cat)) { $catToken[$cat] } else { $cat } }
  $diffRank = [ordered]@{ 'Raid Finder' = 1; 'Normal' = 2; 'Heroic' = 3; 'Mythic' = 4 }

  $raidShells   = [System.Collections.Generic.List[string]]::new()
  $pvpShells    = [System.Collections.Generic.List[string]]::new()
  $singleShells = [System.Collections.Generic.List[string]]::new()
  $mergeLines   = [System.Collections.Generic.List[string]]::new()
  $notes        = [System.Collections.Generic.List[string]]::new()
  $shellCount = 0

  # First: armor-type splits — the SAME group name on >=2 picked group ids, each a small set
  # count (one set per armor type). These collapse to ONE expand-groups.txt merge line, not
  # shells. Detected up front so the member ids drop out of the per-group routing below.
  $byName = @{}
  foreach ($gid in $pick) { $nm = $grp[$gid].name; if (-not $byName.ContainsKey($nm)) { $byName[$nm] = @() }; $byName[$nm] += $gid }
  $merged = @{}
  foreach ($nm in ($byName.Keys | Sort-Object)) {
    $ids = @($byName[$nm] | Sort-Object)
    if ($ids.Count -lt 2) { continue }
    # Only the small "one set per armor type" shape is a clean auto-merge. A same-named
    # collision that isn't (bigger groups) gets a note instead of silently producing
    # duplicate-named shells; mark them handled so per-group routing skips them.
    if (@($ids | Where-Object { $grp[$_].sets -gt 3 }).Count) {
      $notes.Add("group ids $($ids -join ', ') share the name '$nm' but aren't all 1-set armour-type splits (sets: $(($ids | ForEach-Object { $grp[$_].sets }) -join '/')) — merge or seed by hand.")
      foreach ($id in $ids) { $merged[$id] = $true }
      continue
    }
    $exp = ($ids | ForEach-Object { $grp[$_].exp } | Measure-Object -Maximum).Maximum
    $labels = @(); foreach ($id in $ids) { $labels += @($grp[$id].labels) }
    $cat = Tok (Get-CoverageCategory $nm (@($labels | Sort-Object -Unique)))
    $mergeLines.Add("merge $($ids -join '+') | $cat | $(LuaEsc $nm)   # release $($exp + 1); $($ids.Count) armor-type groups, 1 set each")
    foreach ($id in $ids) { $merged[$id] = $true }
  }

  foreach ($gid in $pick) {
    if ($merged.ContainsKey($gid)) { continue }
    $g = $grp[$gid]
    $name = $g.name
    $release = $g.exp + 1
    $labels = @(@($g.labels) | Sort-Object)   # @() so a 0- or 1-label group stays an array: .Count throws on $null or a string under strict mode
    $cat = Get-CoverageCategory $name $labels
    $tok = Tok $cat

    # A group mixing labeled rows with a no-label ('') bucket can't be shelled cleanly: the
    # normal filler treats '' as its own label key, so a bare shell won't fill (it needs exactly
    # one label key) and a suffixed raid/PvP shell silently drops the no-label set. excludes.txt
    # already carries these by hand (e.g. 59 Time's Keeper, 60 Trial of Style) — flag, don't guess.
    if ($g.hasBare -and $labels.Count -ge 1) {
      $notes.Add("group $gid '$name' — mixes labeled row(s) [$($labels -join ', ')] with unlabeled row(s); the no-label set can't attach to a shell cleanly (cf. excludes.txt 59/60) — seed or exclude by hand.")
      continue
    }

    if ($cat -eq 'Raid') {
      # One shell per canonical difficulty label present, ordered Raid Finder -> Mythic.
      $diffs = @($labels | Where-Object { $diffRank.Contains($_) } | Sort-Object { $diffRank[$_] })
      $other = @($labels | Where-Object { -not $diffRank.Contains($_) })
      if (-not $diffs) { $notes.Add("group $gid '$name' — Raid heuristic but no Raid Finder/Normal/Heroic/Mythic label; labels [$($labels -join ', ')] — seed by hand."); continue }
      if ($other) { $notes.Add("group $gid '$name' — Raid tier also carries non-difficulty label(s) [$($other -join ', ')]; those were not seeded.") }
      $enc = [uri]::EscapeDataString($name)
      foreach ($d in $diffs) {
        $raidShells.Add('tinsert(ns.Sets, {')
        $raidShells.Add("  id = $gid,")
        $raidShells.Add("  name = ""$(LuaEsc "$name ($d)")"",")
        $raidShells.Add("  -- TODO instance = <JournalInstanceID>  https://wago.tools/db2/JournalInstance?filter[Name_lang]=$enc")
        $raidShells.Add("  release = $release,")
        $raidShells.Add("  category = ""$tok"",")
        $raidShells.Add("  minLevel = $MinLevel,")
        $raidShells.Add('  sets = {},')
        $raidShells.Add('})')
        $shellCount++
      }
    }
    elseif ($cat -eq 'PvP') {
      # One shell per bracket label (incl. War Mode), label verbatim.
      $brackets = @($labels | Where-Object { $_ })
      if (-not $brackets) { $notes.Add("group $gid '$name' — PvP heuristic but no bracket labels; seed by hand."); continue }
      foreach ($b in $brackets) {
        $pvpShells.Add('tinsert(ns.Sets, {')
        $pvpShells.Add("  id = $gid,")
        $pvpShells.Add("  name = ""$(LuaEsc "$name ($b)")"",")
        $pvpShells.Add("  release = $release,")
        $pvpShells.Add("  category = ""$tok"",")
        $pvpShells.Add('  sets = {},')
        $pvpShells.Add('})')
        $shellCount++
      }
    }
    elseif (@($labels | Where-Object { $_ }).Count -gt 1) {
      # Several non-raid/non-PvP labels = a recolor/multi-source mega-set -> -Expand territory,
      # not a single shell. Point the maintainer at an expand-groups.txt line instead.
      $notes.Add("group $gid '$name' — $($labels.Count) labels [$($labels -join ', ')], category '$cat': looks like a mega-set. Add '$($gid):$tok' to expand-groups.txt and run -Expand (not a shell).")
    }
    else {
      # Single-label (or label-less) group -> one bare-named shell. If the wago name itself ends
      # in "(...)", the filler reads that as a difficulty label and would leave the shell empty,
      # so flag it (latent — no live group hits this today) while still emitting the shell.
      if ($name -match '\([^)]+\)\s*$') {
        $notes.Add("group $gid '$name' — bare shell name ends in '(...)', which the filler reads as a difficulty label; verify it fills or rename.")
      }
      $singleShells.Add('tinsert(ns.Sets, {')
      $singleShells.Add("  id = $gid,")
      $singleShells.Add("  name = ""$(LuaEsc $name)"",")
      $singleShells.Add("  release = $release,")
      $singleShells.Add("  category = ""$tok"",")
      $singleShells.Add('  sets = {},')
      $singleShells.Add('})')
      $shellCount++
    }
  }

  # ── Emit the review file ──
  $L = [System.Collections.Generic.List[string]]::new()
  $L.Add("-- Seed shells — generated by tools/update-sets.ps1 -SeedShells (wow build $Build$(if($bDate){", $bDate"})).")
  $L.Add('-- REVIEW-ONLY SCRATCH — not loaded, not committed. The mechanical half of the')
  $L.Add('-- collected-curate-live / "Patch-day baseline" step (see tools/UPDATING.md).')
  $L.Add('--')
  $L.Add('-- Before use:')
  $L.Add('--   * verify each `category` — it is the audit heuristic and may be wrong;')
  $L.Add('--   * fill each raid `instance` (the TODO line) via the linked JournalInstance lookup;')
  $L.Add('--   * rename any group whose in-game name should differ from wago''s.')
  $L.Add('-- Then paste the Lua shells into data/sets_late.lua and the merge lines into')
  $L.Add('-- tools/expand-groups.txt, and run `update-sets.ps1` (+ `-Expand`) to fill.')
  $L.Add("-- Source: $source.")
  $L.Add('')
  if ($raidShells.Count) {
    $L.Add('-- ===== Raid tiers  ->  data/sets_late.lua =====')
    foreach ($ln in $raidShells) { $L.Add($ln) }
    $L.Add('')
  }
  if ($pvpShells.Count) {
    $L.Add('-- ===== PvP seasons  ->  data/sets_late.lua =====')
    foreach ($ln in $pvpShells) { $L.Add($ln) }
    $L.Add('')
  }
  if ($singleShells.Count) {
    $L.Add('-- ===== Single-label groups (delve / renown / world / ...)  ->  data/sets_late.lua =====')
    foreach ($ln in $singleShells) { $L.Add($ln) }
    $L.Add('')
  }
  if ($mergeLines.Count) {
    $L.Add('-- ===== Armor-type splits  ->  tools/expand-groups.txt (then run -Expand) =====')
    foreach ($ln in $mergeLines) { $L.Add($ln) }
    $L.Add('')
  }
  if ($notes.Count) {
    $L.Add('-- ===== Review notes =====')
    foreach ($ln in $notes) { $L.Add("-- $ln") }
    $L.Add('')
  }
  if (-not ($raidShells.Count -or $pvpShells.Count -or $singleShells.Count -or $mergeLines.Count -or $notes.Count)) {
    $L.Add('-- Nothing to seed — no groups selected (all captured/excluded, or the -Groups list was empty).')
  }

  $newText = ($L -join "`n").TrimEnd() + "`n"
  [System.IO.File]::WriteAllText($SeedFile, $newText, [System.Text.UTF8Encoding]::new($false))
  Write-Host "Wrote $SeedFile — $shellCount shell(s), $($mergeLines.Count) merge line(s), $($notes.Count) note(s) across $($pick.Count) group(s)." -ForegroundColor Green
  exit 0
}

# ── Set-level audit ──────────────────────────────────────────────────────────
# Group coverage is 100%, but within captured groups we render only a representative set
# per class. This diffs every placeable wago SET against the set ids that appear as cells
# in sets.lua and writes the un-rendered ones to data/sets_review.lua as rows under an
# ephemeral "Review" category — one row per set, classes from its ClassMask — so they can
# be browsed in-game and triaged. The committed sets_review.lua is an empty stub; this
# populates it locally. Self-contained download; exits before the normal refresh.
if ($AuditSets) {
  $builds = (Invoke-WebRequest -Uri 'https://wago.tools/api/builds' -UseBasicParsing -ErrorAction Stop).Content | ConvertFrom-Json
  if (-not $Build) { $Build = $builds.wow[0].version }
  Write-Host "Set-level audit against wow build $Build" -ForegroundColor Cyan
  $tsRows  = Get-WagoCsv 'TransmogSet' $Build
  $grpRows = Get-WagoCsv 'TransmogSetGroup' $Build
  $tsiRows = Get-WagoCsv 'TransmogSetItem' $Build
  if ($tsRows.Count -lt $MinRows) { throw "TransmogSet returned $($tsRows.Count) rows (< $MinRows) — incomplete download, aborting." }
  $grpName = @{}; foreach ($g in $grpRows) { $grpName[[int]$g.ID] = ([string]$g.Name_lang).Trim() }

  # Appearance identity = the set's exact list of ItemModifiedAppearanceIDs (its source items).
  # Name / bracket-label / ClassMask do NOT identify a look — the Alliance and Horde recolors of
  # a PvP set share all three yet are visually distinct, as are season recolors. Two sets are
  # duplicates ONLY when their appearance lists match. $imaKey is each set's sorted-IMA signature.
  $ima = @{}
  foreach ($r in $tsiRows) { $s = [int]$r.TransmogSetID; if (-not $ima.ContainsKey($s)) { $ima[$s] = @() }; $ima[$s] += [int]$r.ItemModifiedAppearanceID }
  $imaKey = @{}; foreach ($s in $ima.Keys) { $imaKey[$s] = (($ima[$s] | Sort-Object) -join ',') }

  # Rendered set ids = cell `id = N` in the curated files (NOT sets_review.lua, so re-runs diff
  # against real data). $haveByAppr is the set of rendered appearance signatures, so an
  # un-rendered set with the IDENTICAL look counts as already-shown rather than a gap.
  $have = @{}
  $dataDir = Split-Path $SetsFile
  foreach ($f in @($SetsFile, (Join-Path $dataDir 'sets_late.lua'), (Join-Path $dataDir 'sets_ptr.lua'), $ExpandSetsFile)) {
    if (Test-Path -LiteralPath $f) {
      foreach ($ln in (Get-Content -LiteralPath $f)) { if ($ln -match '\{\s*id\s*=\s*(\d+),\s*name\s*=.*classId') { $have[[int]$Matches[1]] = $true } }
    }
  }
  $haveByAppr = @{}
  foreach ($id in $have.Keys) { if ($imaKey.ContainsKey($id)) { $haveByAppr[$imaKey[$id]] = $true } }

  # Placeable wago sets (class bits, real non-test group) that aren't rendered ($miss, "Review").
  # A set whose exact appearance is already rendered (an appearance-duplicate of a curated set —
  # e.g. the Alliance/Horde or season recolor that won) is skipped, not a gap. Whole groups and
  # individual sets in excludes.txt are skipped too.
  $excl = Get-Excludes; $exclGroups = $excl.groups; $exclSets = $excl.sets
  $miss = @{}; $dupTwins = 0
  foreach ($r in $tsRows) {
    $m = [int]$r.ClassMask; $gid = [int]$r.TransmogSetGroupID; $sid = [int]$r.ID
    if ($m -le 0 -or $gid -le 0 -or $have.ContainsKey($sid) -or $exclSets.ContainsKey($sid)) { continue }
    if (($grpName[$gid]) -match '^(?i)test\b' -or $exclGroups.ContainsKey($gid)) { continue }
    if ($imaKey.ContainsKey($sid) -and $haveByAppr.ContainsKey($imaKey[$sid])) { $dupTwins++; continue }
    if (-not $miss.ContainsKey($gid)) { $miss[$gid] = @() }
    $miss[$gid] += $r
  }

  $rel = @(); $raw = [System.IO.File]::ReadAllText($SetsFile)
  if ($raw -match '(?s)ns\.Releases\s*=\s*\{(.*?)\}') { $rel = [regex]::Matches($Matches[1], '"([^"]*)"') | ForEach-Object { $_.Groups[1].Value } }

  $L = [System.Collections.Generic.List[string]]::new()
  $L.Add('---@type Warbandeer_Collected')
  $L.Add('local ns = select(2, ...)')
  $L.Add('local tinsert = tinsert')
  $L.Add('-- EPHEMERAL — generated by tools/update-sets.ps1 -AuditSets for in-game review of')
  $L.Add('-- wago sets not yet rendered (Category -> Review). DO NOT COMMIT a populated copy;')
  $L.Add('-- git checkout this file when done. The committed version is an empty stub.')
  $L.Add('')
  $total = 0
  foreach ($gid in ($miss.Keys | Sort-Object { $miss[$_].Count } -Descending)) {
    $L.Add("-- group $gid '$(LuaEsc $grpName[$gid])' — $($miss[$gid].Count) un-rendered")
    foreach ($r in ($miss[$gid] | Sort-Object { [int]$_.ID })) {
      $m = [int]$r.ClassMask; $e = 0; [void][int]::TryParse($r.ExpansionID, [ref]$e); $nm = LuaEsc ([string]$r.Name_lang)
      $L.Add('tinsert(ns.Sets, {')
      $L.Add("  id = $($r.ID),")
      $L.Add("  name = `"$nm #$($r.ID)`",")
      $L.Add("  release = $($e + 1),")
      $L.Add('  category = "Review",')
      $L.Add('  sets = {')
      for ($c = 1; $c -le 13; $c++) {
        if ($m -band (1 -shl ($c - 1))) { $L.Add("    { id = $($r.ID), name = `"$nm`", classId = $c },") } else { $L.Add('    {},') }
      }
      $L.Add('  },')
      $L.Add('})')
      $total++
    }
  }
  [System.IO.File]::WriteAllText($ReviewFile, ($L -join "`n").TrimEnd() + "`n", [System.Text.UTF8Encoding]::new($false))
  Write-Host "Wrote $ReviewFile — $total un-rendered (Review) across $($miss.Count) group(s); skipped $dupTwins appearance-duplicate(s)." -ForegroundColor Green
  Write-Host "Top groups:" -ForegroundColor Cyan
  foreach ($gid in ($miss.Keys | Sort-Object { $miss[$_].Count } -Descending | Select-Object -First 12)) {
    Write-Host ("  {0,4}  {1} '{2}'" -f $miss[$gid].Count, $gid, $grpName[$gid])
  }
  Write-Host "Review in-game (Category -> Review), then 'git checkout $ReviewFile'." -ForegroundColor Yellow
  exit 0
}

# ── Expand mode ──────────────────────────────────────────────────────────────
# Auto-generate one curated ns.Sets row per wago label for each listed group,
# decomposing ClassMask into class slots (first/lowest set id wins, {} for gaps) —
# the same model the normal fill uses, so these rows refresh on the weekly run too.
# Writes a single guarded block at the end of sets.lua (replaced wholesale each run).
# Argument: comma list of "id:Category" (e.g. "319:World,243:Dungeon"). Labels with no
# class bits (cosmetic/heritage) and the bare (no-label) bucket of a labeled group are
# skipped; overlap labels (recolors collapsing to one slot per class) are kept + logged.
# Self-contained download; exits before the normal refresh. See UPDATING.md.
if ($Expand) {
  # Canonical group list lives in expand-groups.txt ("id:Category[:byset]" per line, '#'
  # comments). Default mode emits one row per ItemNameDescription label; the optional
  # `byset` mode emits one row per SET (named by the set's own name) — for label-less
  # groups that are a flat list of distinctly-named ensembles (the Trading Post).
  if (-not (Test-Path -LiteralPath $ExpandFile)) { throw "Expand group list not found: $ExpandFile" }
  $jobIds = @(); $jobCat = @{}; $jobMode = @{}; $merges = @(); $setMerges = @(); $mergedSetIds = @{}; $labelMerges = @(); $assembles = @(); $seasonMerges = @(); $eachSets = @()
  foreach ($ln in (Get-Content -LiteralPath $ExpandFile)) {
    $t = ($ln -split '(?:^|\s)#', 2)[0].Trim()
    if (-not $t) { continue }
    # `mergeseason <groupId> | <Category> [| <release>]` — own a whole PvP-style group: bucket
    # ALL its placeable sets by ItemNameDescription label, then greedy class-disjoint-tile each
    # label into one row per faction recolor (Alliance/Horde share name+label+mask but are
    # distinct looks). Names "<group> (<label>)", "<group> (<label> II)" (Roman numeral) for the 2nd+ tile.
    # The group's hand-curated body rows must be REMOVED (this regenerates them all uniformly).
    if ($t -match '^mergeseason\s+(.+)$') {
      $p = $Matches[1] -split '\s*\|\s*'
      if ($p.Count -lt 2 -or $p.Count -gt 3) { throw "Bad mergeseason line '$ln' — expected 'mergeseason groupId | Category [| release]'." }
      $seasonMerges += @{ gid = [int]$p[0].Trim(); cat = $p[1].Trim(); release = if ($p.Count -ge 3 -and $p[2].Trim()) { [int]$p[2].Trim() } else { $null } }
      continue
    }
    # `assemble <setid>:<classId>+... | <Category> | <Name>` — build one row from sets that
    # are each tagged all-classes in wago (the 20th-Anniversary tier recolors), assigning
    # each to its themed class explicitly (mask-based merges can't tell them apart).
    if ($t -match '^assemble\s+(.+)$') {
      $p = $Matches[1] -split '\s*\|\s*'
      if ($p.Count -lt 3 -or $p.Count -gt 4) { throw "Bad assemble line '$ln' — expected 'assemble setid:classId+... | Category | Name [| release]'." }
      $slots = @{}
      foreach ($pp in ($p[0] -split '\s*\+\s*')) { $sc = $pp -split ':', 2; $sid = [int]$sc[0].Trim(); $slots[[int]$sc[1].Trim()] = $sid; $mergedSetIds[$sid] = $true }
      $assembles += @{ slots = $slots; cat = $p[1].Trim(); name = $p[2].Trim(); release = if ($p.Count -ge 4 -and $p[3].Trim()) { [int]$p[3].Trim() } else { $null } }
      continue
    }
    # `mergeset <setid>+... | <Category> | <Name>` — merge specific SET ids into one row
    # (armor pieces of one set listed individually, e.g. Void-Bound inside the Trading
    # Post). The owning group's byset/label rows skip these set ids so there's no dup.
    if ($t -match '^mergeset\s+(.+)$') {
      $p = $Matches[1] -split '\s*\|\s*'
      if ($p.Count -lt 3 -or $p.Count -gt 4) { throw "Bad mergeset line '$ln' — expected 'mergeset setids | Category | Name [| release]'." }
      $sids = @($p[0] -split '\s*\+\s*' | ForEach-Object { [int]$_ })
      foreach ($s in $sids) { $mergedSetIds[$s] = $true }
      $setMerges += @{ sids = $sids; cat = $p[1].Trim(); name = $p[2].Trim(); release = if ($p.Count -ge 4 -and $p[3].Trim()) { [int]$p[3].Trim() } else { $null } }
      continue
    }
    # `eachset <setid>+... | <Category> [| <release>]` — emit ONE row per listed set (named by
    # its own name + colour/source label), NOT merged. For groups of overlapping single-armor
    # recolours that can't tile into a full class row (the Legion/MoP recolour-catalogue
    # leftovers) but are each a distinct, real appearance worth showing.
    if ($t -match '^eachset\s+(.+)$') {
      $p = $Matches[1] -split '\s*\|\s*'
      if ($p.Count -lt 2 -or $p.Count -gt 3) { throw "Bad eachset line '$ln' — expected 'eachset setids | Category [| release]'." }
      $sids = @($p[0] -split '\s*\+\s*' | ForEach-Object { [int]$_ })
      foreach ($s in $sids) { $mergedSetIds[$s] = $true }
      $eachSets += @{ sids = $sids; cat = $p[1].Trim(); release = if ($p.Count -ge 3 -and $p[2].Trim()) { [int]$p[2].Trim() } else { $null } }
      continue
    }
    # `mergelabels <id>+... | <Category> | <NamePrefix>` — for groups that are armor-type
    # splits each carrying the SAME source labels (the DF dungeon sets), emit one row per
    # label, merged across the groups: "<NamePrefix> (<label>)" tiling armor types.
    if ($t -match '^mergelabels\s+(.+)$') {
      $p = $Matches[1] -split '\s*\|\s*'
      if ($p.Count -lt 3 -or $p.Count -gt 4) { throw "Bad mergelabels line '$ln' — expected 'mergelabels ids | Category | NamePrefix [| release]'." }
      $labelMerges += @{
        ids = @($p[0] -split '\s*\+\s*' | ForEach-Object { [int]$_ }); cat = $p[1].Trim(); name = $p[2].Trim()
        release = if ($p.Count -ge 4 -and $p[3].Trim()) { [int]$p[3].Trim() } else { $null }
      }
      continue
    }
    # `merge <id>+<id>+... | <Category> | <Name>` — assemble ONE class-disjoint row from
    # several whole groups (armor-type / source splits of one logical set spanning ids).
    if ($t -match '^merge\s+(.+)$') {
      $p = $Matches[1] -split '\s*\|\s*'
      if ($p.Count -lt 3 -or $p.Count -gt 4) { throw "Bad merge line '$ln' — expected 'merge ids | Category | Name [| release]'." }
      $merges += @{
        ids = @($p[0] -split '\s*\+\s*' | ForEach-Object { [int]$_ }); cat = $p[1].Trim(); name = $p[2].Trim()
        release = if ($p.Count -ge 4 -and $p[3].Trim()) { [int]$p[3].Trim() } else { $null }   # override wago's (sometimes wrong) ExpansionID
      }
      continue
    }
    $kv = $t -split ':', 3
    if ($kv.Count -lt 2) { throw "Bad expand-groups.txt line '$ln' — expected 'id:Category[:byset|single]'." }
    $jid = [int]$kv[0].Trim(); $jobIds += $jid; $jobCat[$jid] = $kv[1].Trim()
    $jobMode[$jid] = if ($kv.Count -ge 3) { $kv[2].Trim() } else { '' }
  }
  $entryCount = $jobIds.Count + $merges.Count + $setMerges.Count + $labelMerges.Count + $assembles.Count + $seasonMerges.Count + $eachSets.Count
  if ($entryCount -eq 0) { throw 'expand-groups.txt has no entries.' }

  # Every `skipped` path below goes through this so the run can refuse to write a file that silently
  # lost rows (#1069): a partial wago response or a renumbered group used to skip, warn, rewrite
  # sets_expand.lua in full and exit 0 — and the daily workflow opened a green PR deleting those rows.
  $expandSkips = [System.Collections.Generic.List[string]]::new()
  function Skip-Expand([string]$msg) { Write-Warning $msg; $script:expandSkips.Add($msg) }
  $excl = Get-Excludes   # tools/excludes.txt — whole groups + "id:label" dead rows

  $builds = (Invoke-WebRequest -Uri 'https://wago.tools/api/builds' -UseBasicParsing -ErrorAction Stop).Content | ConvertFrom-Json
  if (-not $Build) { $Build = $builds.wow[0].version }
  Write-Host "Expand against wow build $Build" -ForegroundColor Cyan

  $tsRows  = Get-WagoCsv 'TransmogSet' $Build
  $grpRows = Get-WagoCsv 'TransmogSetGroup' $Build
  $indRows = Get-WagoCsv 'ItemNameDescription' $Build
  foreach ($col in @('ID', 'Name_lang', 'ClassMask', 'TransmogSetGroupID', 'ItemNameDescriptionID', 'ExpansionID')) {
    if ($col -notin (Get-CsvColumns $tsRows)) { throw "TransmogSet CSV missing '$col' — aborting." }
  }
  # The label columns too: a renamed `Description_lang` / `Name_lang` would otherwise blank every
  # label (collapsing variants, dropping labelled rows) or name rows " (Dungeon)" and still exit 0.
  if (-not $indRows -or 'Description_lang' -notin (Get-CsvColumns $indRows)) { throw "ItemNameDescription CSV missing 'Description_lang' — aborting." }
  if (-not $grpRows -or 'Name_lang' -notin (Get-CsvColumns $grpRows)) { throw "TransmogSetGroup CSV missing 'Name_lang' — aborting." }
  if ($tsRows.Count -lt $MinRows) { throw "TransmogSet returned $($tsRows.Count) rows (< $MinRows) — incomplete download, aborting." }

  $grpName = @{}; foreach ($g in $grpRows) { $grpName[[int]$g.ID] = ([string]$g.Name_lang).Trim() }
  $indLabel = @{}; foreach ($d in $indRows) { $id = 0; [void][int]::TryParse($d.ID, [ref]$id); if ($id -gt 0) { $indLabel[$id] = ([string]$d.Description_lang).Trim() } }

  $L = [System.Collections.Generic.List[string]]::new()
  $L.Add('---@type Warbandeer_Collected')
  $L.Add('local ns = select(2, ...)')
  $L.Add('local tinsert = tinsert')
  $L.Add('-- >>> AUTO-EXPAND — generated by tools/update-sets.ps1 -Expand; do not hand-edit.')
  $L.Add('-- One ns.Sets row per wago label (or per set, for byset groups like the Trading Post).')
  $L.Add('-- Re-run -Expand to refresh. Overlap labels show one representative set.')
  $emitted = 0
  foreach ($gid in $jobIds) {
    $cat = $jobCat[$gid]
    $rows = $tsRows | Where-Object { [int]$_.TransmogSetGroupID -eq $gid }
    if (-not $rows) { Skip-Expand "Expand $gid — no rows; skipped."; continue }
    $exp = 0; foreach ($r in $rows) { $e = 0; [void][int]::TryParse($r.ExpansionID, [ref]$e); if ($e -gt $exp) { $exp = $e } }
    $release = $exp + 1
    $base = $grpName[$gid]
    $byset  = ($jobMode[$gid] -eq 'byset')
    $single = ($jobMode[$gid] -eq 'single')
    # Bucket key: one bucket for the whole group in single mode (collapse all variants
    # into one row); the set's own name in byset mode (one row per ensemble); else its
    # ItemNameDescription label (one row per recolor/source variant).
    $byl = [ordered]@{}
    foreach ($r in ($rows | Sort-Object { [int]$_.ID })) {
      if ($mergedSetIds.ContainsKey([int]$r.ID)) { continue }   # pulled into a mergeset row
      if ($single) { $key = '*' }
      elseif ($byset) { $key = ([string]$r.Name_lang).Trim() }
      else { $i = 0; [void][int]::TryParse($r.ItemNameDescriptionID, [ref]$i); $key = if ($indLabel.ContainsKey($i)) { $indLabel[$i] } else { '' } }
      if (-not $byl.Contains($key)) { $byl[$key] = @() }
      $byl[$key] += $r
    }
    foreach ($lab in $byl.Keys) {
      $rs = $byl[$lab]
      $slot = @{}; $union = 0; $overlap = $false
      foreach ($r in $rs) {
        $m = 0; [void][int]::TryParse($r.ClassMask, [ref]$m)
        if ($union -band $m) { $overlap = $true }
        $union = $union -bor $m
        for ($bb = 0; $bb -lt 13; $bb++) {
          if (($m -band (1 -shl $bb)) -eq 0) { continue }
          $c = $bb + 1
          if ($slot.ContainsKey($c)) { continue }
          $slot[$c] = @{ id = $r.ID; name = (LuaEsc ([string]$r.Name_lang)) }
        }
      }
      if ($excl.groups.ContainsKey($gid) -or $excl.rows.ContainsKey("$gid|$lab")) { Write-Host "  exclude $gid [$lab] — listed in excludes.txt" -ForegroundColor DarkYellow; continue }
      if ($union -eq 0) { Write-Host "  skip $gid [$lab] — no class bits (cosmetic/weapon)" -ForegroundColor DarkYellow; continue }
      if (-not $byset -and $lab -eq '' -and $byl.Count -gt 1) { Write-Host "  skip $gid [(no label)] in labeled group — ambiguous" -ForegroundColor DarkYellow; continue }
      if ($overlap -and -not $single) { Write-Host "  overlap $gid [$lab] — $($rs.Count) sets collapse to $($slot.Count) slots" -ForegroundColor Yellow }
      # single mode: name the one merged row "<group> (<common label prefix>)" — e.g. the
      # "Timewalking Vendor - <colour>" labels collapse to "(Timewalking Vendor)"; if the
      # labels share no common prefix before " - ", just use the group name.
      if ($single) {
        $pref = @($rs | ForEach-Object { $j = 0; [void][int]::TryParse($_.ItemNameDescriptionID, [ref]$j); if ($indLabel.ContainsKey($j)) { ($indLabel[$j] -split ' - ', 2)[0].Trim() } } | Where-Object { $_ } | Select-Object -Unique)
        $disp = LuaEsc $(if ($pref.Count -eq 1) { "$base ($($pref[0]))" } else { $base })
      } else {
        $disp = LuaEsc $(if ($byset) { $lab } elseif ($lab) { "$base ($lab)" } else { $base })
      }
      $L.Add('tinsert(ns.Sets, {')
      $L.Add("  id = $gid,")
      $L.Add("  name = `"$disp`",")
      $L.Add("  release = $release,")
      $L.Add("  category = `"$cat`",")
      $L.Add('  sets = {')
      $max = ($slot.Keys | Measure-Object -Maximum).Maximum
      for ($c = 1; $c -le $max; $c++) {
        if ($slot.ContainsKey($c)) { $L.Add("    { id = $($slot[$c].id), name = `"$($slot[$c].name)`", classId = $c },") }
        else { $L.Add('    {},') }
      }
      $L.Add('  },')
      $L.Add('})')
      $emitted++
    }
  }

  # ── merge directives: assemble ONE class-disjoint row from several whole groups ──
  # (armor-type / source splits of one logical set that span multiple group ids). First
  # /lowest set id wins per class — clean when the groups tile without overlap. The row
  # takes the lowest group id (so its cells key into db.sets consistently on scan).
  foreach ($mg in $merges) {
    $rows = $tsRows | Where-Object { [int]$_.TransmogSetGroupID -in $mg.ids }
    if (-not $rows) { Skip-Expand "merge [$($mg.ids -join '+')] '$($mg.name)' — no rows; skipped."; continue }
    $slot = @{}; $union = 0; $exp = 0
    foreach ($r in ($rows | Sort-Object { [int]$_.ID })) {
      $e = 0; [void][int]::TryParse($r.ExpansionID, [ref]$e); if ($e -gt $exp) { $exp = $e }
      $m = 0; [void][int]::TryParse($r.ClassMask, [ref]$m); $union = $union -bor $m
      for ($bb = 0; $bb -lt 13; $bb++) {
        if (($m -band (1 -shl $bb)) -eq 0) { continue }
        $c = $bb + 1
        if ($slot.ContainsKey($c)) { continue }
        $slot[$c] = @{ id = $r.ID; name = (LuaEsc ([string]$r.Name_lang)) }
      }
    }
    if ($union -eq 0) { Write-Host "  skip merge '$($mg.name)' — no class bits" -ForegroundColor DarkYellow; continue }
    $gid = ($mg.ids | Measure-Object -Minimum).Minimum
    $rel = if ($mg.release) { $mg.release } else { $exp + 1 }
    Write-Host "  merge [$($mg.ids -join '+')] -> '$($mg.name)' ($($slot.Count) classes, release $rel)" -ForegroundColor Cyan
    $L.Add('tinsert(ns.Sets, {')
    $L.Add("  id = $gid,")
    $L.Add("  name = `"$(LuaEsc $mg.name)`",")
    $L.Add("  release = $rel,")
    $L.Add("  category = `"$($mg.cat)`",")
    $L.Add('  sets = {')
    $max = ($slot.Keys | Measure-Object -Maximum).Maximum
    for ($c = 1; $c -le $max; $c++) {
      if ($slot.ContainsKey($c)) { $L.Add("    { id = $($slot[$c].id), name = `"$($slot[$c].name)`", classId = $c },") }
      else { $L.Add('    {},') }
    }
    $L.Add('  },')
    $L.Add('})')
    $emitted++
  }

  # ── mergeset directives: merge specific SET ids into one row (within a group; the row
  # takes that group's id so its cells key into db.sets on scan, like its sibling rows) ──
  foreach ($sm in $setMerges) {
    $rows = $tsRows | Where-Object { [int]$_.ID -in $sm.sids }
    if (-not $rows) { Skip-Expand "mergeset [$($sm.sids -join '+')] '$($sm.name)' — no rows; skipped."; continue }
    $slot = @{}; $union = 0; $exp = 0; $gid = [int]($rows | Select-Object -First 1).TransmogSetGroupID
    foreach ($r in ($rows | Sort-Object { [int]$_.ID })) {
      $e = 0; [void][int]::TryParse($r.ExpansionID, [ref]$e); if ($e -gt $exp) { $exp = $e }
      $m = 0; [void][int]::TryParse($r.ClassMask, [ref]$m); $union = $union -bor $m
      for ($bb = 0; $bb -lt 13; $bb++) {
        if (($m -band (1 -shl $bb)) -eq 0) { continue }
        $c = $bb + 1
        if ($slot.ContainsKey($c)) { continue }
        $slot[$c] = @{ id = $r.ID; name = (LuaEsc ([string]$r.Name_lang)) }
      }
    }
    if ($union -eq 0) { Write-Host "  skip mergeset '$($sm.name)' — no class bits" -ForegroundColor DarkYellow; continue }
    $rel = if ($sm.release) { $sm.release } else { $exp + 1 }
    Write-Host "  mergeset [$($sm.sids -join '+')] -> '$($sm.name)' ($($slot.Count) classes, release $rel)" -ForegroundColor Cyan
    $L.Add('tinsert(ns.Sets, {')
    $L.Add("  id = $gid,")
    $L.Add("  name = `"$(LuaEsc $sm.name)`",")
    $L.Add("  release = $rel,")
    $L.Add("  category = `"$($sm.cat)`",")
    $L.Add('  sets = {')
    $max = ($slot.Keys | Measure-Object -Maximum).Maximum
    for ($c = 1; $c -le $max; $c++) {
      if ($slot.ContainsKey($c)) { $L.Add("    { id = $($slot[$c].id), name = `"$($slot[$c].name)`", classId = $c },") }
      else { $L.Add('    {},') }
    }
    $L.Add('  },')
    $L.Add('})')
    $emitted++
  }

  # ── eachset directives: one row per listed set, NOT merged (overlapping single-armor
  # recolours that can't tile a full row). Named "<set name> (<colour>)" — the colour/source
  # is the label's last " - "-delimited segment, to disambiguate same-named recolours. ──
  foreach ($es in $eachSets) {
    foreach ($sid in $es.sids) {
      $r = $tsRows | Where-Object { [int]$_.ID -eq $sid } | Select-Object -First 1
      if (-not $r) { Skip-Expand "eachset $sid — not found; skipped."; continue }
      $m = 0; [void][int]::TryParse($r.ClassMask, [ref]$m)
      if ($m -le 0) { Write-Host "  skip eachset $sid — no class bits" -ForegroundColor DarkYellow; continue }
      $gid = [int]$r.TransmogSetGroupID; $e = 0; [void][int]::TryParse($r.ExpansionID, [ref]$e)
      $rel = if ($es.release) { $es.release } else { $e + 1 }
      $i = 0; [void][int]::TryParse($r.ItemNameDescriptionID, [ref]$i)
      $lab = if ($indLabel.ContainsKey($i)) { $indLabel[$i] } else { '' }
      $suf = if ($lab) { " ($(($lab -split ' - ')[-1].Trim()))" } else { '' }
      $nm = LuaEsc ([string]$r.Name_lang)
      $disp = LuaEsc ("$([string]$r.Name_lang)$suf")
      Write-Host "  eachset $sid -> '$disp' (grp $gid, release $rel)" -ForegroundColor Cyan
      $L.Add('tinsert(ns.Sets, {')
      $L.Add("  id = $gid,")
      $L.Add("  name = `"$disp`",")
      $L.Add("  release = $rel,")
      $L.Add("  category = `"$($es.cat)`",")
      $L.Add('  sets = {')
      for ($c = 1; $c -le 13; $c++) {
        if ($m -band (1 -shl ($c - 1))) { $L.Add("    { id = $sid, name = `"$nm`", classId = $c },") } else { $L.Add('    {},') }
      }
      $L.Add('  },')
      $L.Add('})')
      $emitted++
    }
  }

  # ── assemble directives: one row from explicit set:class pairs (all-class anniversary sets) ──
  foreach ($as in $assembles) {
    $slot = @{}; $exp = 0; $gid = 0
    foreach ($c in ($as.slots.Keys | Sort-Object)) {
      $r = $tsRows | Where-Object { [int]$_.ID -eq $as.slots[$c] } | Select-Object -First 1
      if (-not $r) { Skip-Expand "assemble '$($as.name)' — set $($as.slots[$c]) not found; skipped slot."; continue }
      if ($gid -eq 0) { $gid = [int]$r.TransmogSetGroupID }
      $e = 0; [void][int]::TryParse($r.ExpansionID, [ref]$e); if ($e -gt $exp) { $exp = $e }
      $slot[$c] = @{ id = $as.slots[$c]; name = (LuaEsc ([string]$r.Name_lang)) }
    }
    if ($slot.Count -eq 0) { Write-Host "  skip assemble '$($as.name)' — no sets resolved" -ForegroundColor DarkYellow; continue }
    $rel = if ($as.release) { $as.release } else { $exp + 1 }
    Write-Host "  assemble -> '$($as.name)' ($($slot.Count) classes, release $rel)" -ForegroundColor Cyan
    $L.Add('tinsert(ns.Sets, {')
    $L.Add("  id = $gid,")
    $L.Add("  name = `"$(LuaEsc $as.name)`",")
    $L.Add("  release = $rel,")
    $L.Add("  category = `"$($as.cat)`",")
    $L.Add('  sets = {')
    $max = ($slot.Keys | Measure-Object -Maximum).Maximum
    for ($c = 1; $c -le $max; $c++) {
      if ($slot.ContainsKey($c)) { $L.Add("    { id = $($slot[$c].id), name = `"$($slot[$c].name)`", classId = $c },") }
      else { $L.Add('    {},') }
    }
    $L.Add('  },')
    $L.Add('})')
    $emitted++
  }

  # ── mergelabels directives: one row per source label, merged across armor groups ──
  # (the DF dungeon sets — 4 armor groups each carrying Dungeons/Renown/World labels →
  # "<NamePrefix> (<label>)" rows that tile armor types). Row id = lowest group id.
  foreach ($lm in $labelMerges) {
    $rows = $tsRows | Where-Object { [int]$_.TransmogSetGroupID -in $lm.ids }
    if (-not $rows) { Skip-Expand "mergelabels [$($lm.ids -join '+')] '$($lm.name)' — no rows; skipped."; continue }
    $gid = ($lm.ids | Measure-Object -Minimum).Minimum
    $byl = [ordered]@{}
    foreach ($r in ($rows | Sort-Object { [int]$_.ID })) {
      $i = 0; [void][int]::TryParse($r.ItemNameDescriptionID, [ref]$i)
      $lab = if ($indLabel.ContainsKey($i)) { $indLabel[$i] } else { '' }
      if (-not $byl.Contains($lab)) { $byl[$lab] = @() }
      $byl[$lab] += $r
    }
    foreach ($lab in $byl.Keys) {
      $slot = @{}; $union = 0; $exp = 0
      foreach ($r in $byl[$lab]) {
        $e = 0; [void][int]::TryParse($r.ExpansionID, [ref]$e); if ($e -gt $exp) { $exp = $e }
        $m = 0; [void][int]::TryParse($r.ClassMask, [ref]$m); $union = $union -bor $m
        for ($bb = 0; $bb -lt 13; $bb++) {
          if (($m -band (1 -shl $bb)) -eq 0) { continue }
          $c = $bb + 1
          if (-not $slot.ContainsKey($c)) { $slot[$c] = @{ id = $r.ID; name = (LuaEsc ([string]$r.Name_lang)) } }
        }
      }
      if ($union -eq 0 -or -not $lab) { continue }
      $rel = if ($lm.release) { $lm.release } else { $exp + 1 }
      $disp = LuaEsc "$($lm.name) ($lab)"
      Write-Host "  mergelabels [$($lm.ids -join '+')] -> '$($lm.name) ($lab)' ($($slot.Count) classes)" -ForegroundColor Cyan
      $L.Add('tinsert(ns.Sets, {')
      $L.Add("  id = $gid,")
      $L.Add("  name = `"$disp`",")
      $L.Add("  release = $rel,")
      $L.Add("  category = `"$($lm.cat)`",")
      $L.Add('  sets = {')
      $max = ($slot.Keys | Measure-Object -Maximum).Maximum
      for ($c = 1; $c -le $max; $c++) {
        if ($slot.ContainsKey($c)) { $L.Add("    { id = $($slot[$c].id), name = `"$($slot[$c].name)`", classId = $c },") }
        else { $L.Add('    {},') }
      }
      $L.Add('  },')
      $L.Add('})')
      $emitted++
    }
  }

  # ── mergeseason directives: own a whole group — bucket its placeable sets by label, then
  # greedy class-disjoint-tile each label into one row per faction recolor (Alliance/Horde &
  # season variants share name+label+mask but are distinct looks). Lowest-id faction tiles
  # first → "<group> (<label>)"; later tiles get a Roman-numeral suffix ("II", "III", ...). The group's body rows must be
  # removed from sets.lua (this regenerates every bracket/faction uniformly). Row id = group id.
  foreach ($ms in $seasonMerges) {
    $rows = $tsRows | Where-Object { [int]$_.TransmogSetGroupID -eq $ms.gid -and [int]$_.ClassMask -gt 0 -and -not $mergedSetIds.ContainsKey([int]$_.ID) }
    if (-not $rows) { Write-Warning "mergeseason $($ms.gid) — no rows (already consumed by an earlier merge, or absent); skipped."; continue }
    $gname = $grpName[$ms.gid]
    $byl = [ordered]@{}
    foreach ($r in ($rows | Sort-Object { [int]$_.ID })) {
      $i = 0; [void][int]::TryParse($r.ItemNameDescriptionID, [ref]$i)
      $lab = if ($indLabel.ContainsKey($i)) { $indLabel[$i] } else { '' }
      if (-not $byl.Contains($lab)) { $byl[$lab] = @() }
      $byl[$lab] += $r
    }
    foreach ($lab in $byl.Keys) {
      $tiles = @()   # each: @{ slot = @{class->@{id,name}}; exp = N }
      foreach ($r in ($byl[$lab] | Sort-Object { [int]$_.ID })) {
        $m = [int]$r.ClassMask; $e = 0; [void][int]::TryParse($r.ExpansionID, [ref]$e)
        $tile = $null
        foreach ($cand in $tiles) {
          $clash = $false
          for ($bb = 0; $bb -lt 13; $bb++) { if (($m -band (1 -shl $bb)) -and $cand.slot.ContainsKey($bb + 1)) { $clash = $true; break } }
          if (-not $clash) { $tile = $cand; break }
        }
        if (-not $tile) { $tile = @{ slot = @{}; exp = 0 }; $tiles += $tile }
        for ($bb = 0; $bb -lt 13; $bb++) { if ($m -band (1 -shl $bb)) { $tile.slot[$bb + 1] = @{ id = $r.ID; name = (LuaEsc ([string]$r.Name_lang)) } } }
        if ($e -gt $tile.exp) { $tile.exp = $e }
      }
      $n = 0
      foreach ($tile in $tiles) {
        $n++
        $roman = if ($n -le 9) { @('', '', 'II', 'III', 'IV', 'V', 'VI', 'VII', 'VIII', 'IX')[$n] } else { "$n" }   # past IX fall back to the number, never $null (would collide)
        $suffix = if ($lab) { if ($n -eq 1) { " ($lab)" } else { " ($lab $roman)" } } elseif ($n -eq 1) { '' } else { " ($roman)" }
        $disp = LuaEsc "$gname$suffix"
        $rel = if ($ms.release) { $ms.release } else { $tile.exp + 1 }
        Write-Host "  mergeseason $($ms.gid) -> '$disp' ($($tile.slot.Count) classes)" -ForegroundColor Cyan
        $L.Add('tinsert(ns.Sets, {')
        $L.Add("  id = $($ms.gid),")
        $L.Add("  name = `"$disp`",")
        $L.Add("  release = $rel,")
        $L.Add("  category = `"$($ms.cat)`",")
        $L.Add('  sets = {')
        $max = ($tile.slot.Keys | Measure-Object -Maximum).Maximum
        for ($c = 1; $c -le $max; $c++) {
          if ($tile.slot.ContainsKey($c)) { $L.Add("    { id = $($tile.slot[$c].id), name = `"$($tile.slot[$c].name)`", classId = $c },") }
          else { $L.Add('    {},') }
        }
        $L.Add('  },')
        $L.Add('})')
        $emitted++
      }
    }
  }
  $L.Add('-- <<< AUTO-EXPAND')

  # Refuse to write a file that lost rows (#1069), the same two guards the main pass has: no group
  # may have been skipped, and the row count may not shrink by more than -MaxDeletePct against the
  # file on disk. A zero-row run and a control character in a name (which would write a Lua file that
  # won't load; the Forever generator rejects them too) are refused outright.
  if ($emitted -eq 0) { throw "Expand emitted 0 rows — refusing to overwrite $ExpandSetsFile." }
  if ($expandSkips.Count -gt 0 -and $AllowSkips) { Write-Warning "Expand skipped $($expandSkips.Count) group(s); writing anyway (-AllowSkips)." }
  elseif ($expandSkips.Count -gt 0) { throw "Expand skipped $($expandSkips.Count) group(s) — refusing to write a partial ${ExpandSetsFile}:`n  $($expandSkips -join "`n  ")" }
  foreach ($ln in $L) { if ($ln -match '[\x00-\x1f\x7f]') { throw "Expand: control character in generated line '$($ln -replace '[\x00-\x1f\x7f]', '?')' — refusing to write." } }
  if (Test-Path -LiteralPath $ExpandSetsFile) {
    $origRows = ([regex]::Matches([System.IO.File]::ReadAllText($ExpandSetsFile), 'tinsert\(ns\.Sets,')).Count
    $rowFloor = [math]::Floor($origRows * (1 - $MaxDeletePct / 100))
    if ($emitted -lt $rowFloor) { throw "Refusing to write: expand rows would drop $origRows -> $emitted (more than $MaxDeletePct%). Likely incomplete wago data — aborting." }
  }

  # sets_expand.lua is wholly generated, so write it in full (EOL matched to the existing
  # file, falling back to sets.lua's convention on first generation).
  $eolSrc = if (Test-Path -LiteralPath $ExpandSetsFile) { $ExpandSetsFile } else { $SetsFile }
  $eol = if ([System.IO.File]::ReadAllText($eolSrc).Contains("`r`n")) { "`r`n" } else { "`n" }
  $newText = (($L -join "`n") -replace "`n", $eol) + $eol
  [System.IO.File]::WriteAllText($ExpandSetsFile, $newText, [System.Text.UTF8Encoding]::new($false))
  Write-Host "Expand: wrote $emitted row(s) across $entryCount directive(s) into $ExpandSetsFile." -ForegroundColor Green
  exit 0
}

# ── Forever mode (-Forever) ───────────────────────────────────────────────────
# WoW: Forever (the 1.x "Camelot" client, Interface 16001) has its OWN, tiny TransmogSet table (7 sets in build
# 1.60.1.70425), and every set there has ClassMask 0 (any class can wear it) -- which every mode that reads sets skips as
# "no class bits" and the normal pass rejects as an incomplete download (< $MinRows). So Forever gets its own mode:
# one ns.Sets row per SET into data/sets_forever.lua, which REPLACES the Retail tables on Forever only (see the
# generated header). Owned wholesale by this mode. Reads only /api/builds and the TransmogSet table.
#   * A ClassMask-0 set fills every class column (classId 1..13) with itself and its row carries allClasses = true.
#   * A set with class bits fills only those classes, bit b -> classId b+1, ending at its highest bit.
#   * release = ExpansionID + 1; category = "World" (Forever's sources are unknown; revisit when launch adds sets).
# -Check: don't write; exit 1 if the file would change. Don't combine -Forever with another mode switch except -Weapons
# (that pair is the Forever weapons mode below); otherwise the first mode in the script wins. See UPDATING.md ("Forever").
if ($Forever -and -not $Weapons) {   # -Weapons -Forever is the weapon mode further down
  if (-not $PSBoundParameters.ContainsKey('Product')) { $Product = 'wow_classic_beta' }
  if (-not $PSBoundParameters.ContainsKey('VersionPrefix')) { $VersionPrefix = '1.60.' }
  function ForeverInt([string]$what, $value) {
    $n = 0
    if (-not [int]::TryParse(([string]$value).Trim(), [ref]$n)) { throw "Forever: TransmogSet $what '$value' is not a number -- aborting." }
    return $n
  }

  $builds = (Invoke-WebRequest -Uri 'https://wago.tools/api/builds' -UseBasicParsing -ErrorAction Stop).Content | ConvertFrom-Json
  $list = @($builds.PSObject.Properties[$Product]?.Value | Where-Object { $_ -and $_.version })   # a product wago does not list: no property under strict mode
  if ($list.Count -eq 0) { throw "wago.tools has no builds for product '$Product'." }
  $match = Select-WagoBuild $list $Build $VersionPrefix $Product
  $Build = [string]$match.version
  $buildDate = ([string]$match.created_at -split ' ')[0]
  Write-Host "Forever against $Product build $Build $buildDate" -ForegroundColor Cyan

  $tsRows = @(Get-WagoCsv 'TransmogSet' $Build)
  if ($tsRows.Count -eq 0) { throw "TransmogSet returned 0 rows for build $Build -- aborting; $ForeverFile left untouched." }
  foreach ($col in @('ID', 'Name_lang', 'ClassMask', 'ExpansionID')) {
    if ($col -notin (Get-CsvColumns $tsRows)) { throw "TransmogSet CSV missing '$col' -- aborting; $ForeverFile left untouched." }
  }

  $L = [System.Collections.Generic.List[string]]::new()
  $headerPrefix = '-- Generated from wago.tools TransmogSet (product '
  $L.Add('---@type Warbandeer_Collected')
  $L.Add('local ns = select(2, ...)')
  $L.Add("$headerPrefix$Product, build $Build, $buildDate) by tools/update-sets.ps1 -Forever; do not hand-edit.")
  $L.Add("-- On Forever the Retail tables loaded before this file describe sets that client doesn't have: replace them.")
  $L.Add('-- A set any class can wear (wago ClassMask 0) fills every class column and is flagged allClasses = true.')
  $L.Add('if not (ns.flavor and ns.flavor.isForever) then return end')
  $L.Add('ns.Sets = {')
  $ids = [System.Collections.Generic.List[int]]::new()
  foreach ($r in ($tsRows | Sort-Object { ForeverInt 'ID' $_.ID })) {
    $id = ForeverInt 'ID' $r.ID
    $mask = ForeverInt 'ClassMask' $r.ClassMask
    $exp = ForeverInt 'ExpansionID' $r.ExpansionID
    # Refuse rows that would write a wrong or unloadable file (the file is left untouched).
    if ($id -in $ids) { throw "Forever: TransmogSet has two rows with ID $id -- aborting." }
    if ($mask -lt 0 -or $mask -gt 8191) { throw "Forever: set $id has ClassMask $mask (outside 0..8191, the 13 class bits) -- aborting." }
    if ($exp -lt 0) { throw "Forever: set $id has ExpansionID $exp -- aborting." }
    $rawName = ([string]$r.Name_lang).Trim()
    if (-not $rawName -or $rawName -match '[\x00-\x1f]') { throw "Forever: set $id has an empty or control-character name -- aborting." }
    $name = LuaEsc $rawName
    $cells = @{}
    if ($mask -eq 0) { foreach ($c in 1..13) { $cells[$c] = $true } }
    else { for ($b = 0; $b -lt 13; $b++) { if ($mask -band (1 -shl $b)) { $cells[$b + 1] = $true } } }
    $flag = if ($mask -eq 0) { ' allClasses = true,' } else { '' }
    $L.Add("  { id = $id, name = `"$name`", release = $($exp + 1), category = `"World`",$flag sets = {")
    $max = if ($cells.Count) { ($cells.Keys | Measure-Object -Maximum).Maximum } else { 0 }
    for ($c = 1; $c -le $max; $c++) {
      if ($cells.ContainsKey($c)) { $L.Add("    { id = $id, name = `"$name`", classId = $c },") }
      else { $L.Add('    {},') }
    }
    $L.Add('  } },')
    $ids.Add($id)
  }
  $L.Add('}')
  $L.Add('ns.PtrSets = {}')
  $L.Add('ns.PtrBuild = nil')

  $exists = Test-Path -LiteralPath $ForeverFile
  $oldText = if ($exists) { [System.IO.File]::ReadAllText($ForeverFile) } else { '' }
  $eol = if ($oldText.Contains("`r`n")) { "`r`n" } else { "`n" }
  $newText = (($L -join "`n") -replace "`n", $eol) + $eol

  # Which set ids come and go, against the file on disk (7 rows: a count guard would be noise).
  $oldIds = @([regex]::Matches($oldText, '(?m)^  \{ id = (\d+),') | ForEach-Object { [int]$_.Groups[1].Value })
  $added = @($ids | Where-Object { $_ -notin $oldIds })
  $removed = @($oldIds | Where-Object { $_ -notin $ids })
  Write-Host "Forever: $($ids.Count) set(s); added [$($added -join ', ')], removed [$($removed -join ', ')]." -ForegroundColor Cyan

  # Rewrite only when the BODY changes, so a rerun on a newer build with identical data leaves the file (and
  # its date line) alone: compare with the header line neutralised, as the normal pass stamps sets.lua.
  $neutral = { param($t) [regex]::Replace($t, '(?m)^' + [regex]::Escape($headerPrefix) + '.*$', '-- header') }
  if ($exists -and ((& $neutral $oldText) -eq (& $neutral $newText))) {
    Write-Host "Forever: no change -- $ForeverFile already current." -ForegroundColor Green
    exit 0
  }
  if ($Check) { Write-Host "Forever: $ForeverFile is OUT OF DATE (run -Forever to regenerate)." -ForegroundColor Yellow; exit 1 }
  [System.IO.File]::WriteAllText($ForeverFile, $newText, [System.Text.UTF8Encoding]::new($false))
  Write-Host "Forever: wrote $($ids.Count) row(s) into $ForeverFile." -ForegroundColor Green
  exit 0
}

# ── Weapon-appearance pipeline (shared by -Weapons and -Weapons -PtrDelta) ────
# Download the DB2 tables for ONE build and bucket every weapon/off-hand APPEARANCE by SOURCE (row)
# x weapon TYPE (column) — the derivation the -Weapons mode below documents in full. Factored out so
# the live emit and the PTR delta run byte-identical bucketing over their respective builds.
function WFetchBuild([string]$table, [string]$build) {
  # Per-build temp dir so a live+PTR run in one process doesn't clobber shared CSVs.
  $tmp = Join-Path ([IO.Path]::GetTempPath()) "wbc-weapons-$build"
  New-Item -ItemType Directory -Force -Path $tmp | Out-Null
  $out = Join-Path $tmp "$table.csv"
  Write-Host "Fetching https://wago.tools/db2/$table/csv?build=$build" -ForegroundColor Cyan
  Invoke-WebRequest -Uri "https://wago.tools/db2/$table/csv?build=$build" -UseBasicParsing -OutFile $out -ErrorAction Stop
  return $out
}
# Import one table's rows. $optional (-Weapons -Forever only): a table wago doesn't have for this build
# (it answers 400/404 "Table not found" -- Forever ships no Journal* or encounter/quest source tables)
# yields no rows instead of aborting. Any other failure still throws.
function WImport([string]$table, [string]$build, [bool]$optional = $false) {
  try { return Import-Csv (WFetchBuild $table $build) }
  catch {
    $code = 0; if ($_.Exception.Response) { $code = [int]$_.Exception.Response.StatusCode }
    if ($optional -and ($code -eq 400 -or $code -eq 404)) { Write-Host "  [$build] no $table table (HTTP $code) -- skipped." -ForegroundColor DarkYellow; return @() }
    throw
  }
}
# Item.ClassID/SubclassID/InventoryType -> Enum.TransmogCollectionType id (null = not a weapon/off-hand).
function WType($it) {
  if (-not $it) { return $null }
  $c = [int]$it.ClassID; $s = [int]$it.SubclassID; $iv = [int]$it.InventoryType
  if ($c -eq 2) {
    switch ($s) { 0 {13} 1 {20} 2 {25} 3 {26} 4 {15} 5 {22} 6 {24} 7 {14} 8 {21}
                  9 {28} 10 {23} 13 {17} 15 {16} 18 {27} 19 {12} default {$null} }
  } elseif ($c -eq 4) {
    if ($s -eq 6) { 18 } elseif ($iv -eq 23) { 19 } else { $null }   # Shield / Held In Off-hand
  } else { $null }
}
function WCols($rows, [string]$table, [string[]]$cols) {
  foreach ($c in $cols) { if ($c -notin (Get-CsvColumns $rows)) { throw "$table CSV missing '$c' column — aborting." } }
}

# Full pipeline for $build → the { key -> @{ name; cat; rel; minInst; types } } row map (types keyed by
# TransmogCollectionType → HashSet[int] of visual ids). Returns @{ rows; placed; otherPlaced }.
# -ForeverRules (-Weapons -Forever): Forever's client is a fraction of Retail's, so the incomplete-download
# floors drop (Item 10000 / ItemModifiedAppearance 5000 / placed 500, against Retail's 50000/50000/3000); the
# Journal* and encounter/quest source tables it doesn't ship are skipped rather than fatal (no boss-drop rows,
# so a drop falls through to its next source type); and an appearance counts only through items that have an
# ItemSparse row -- Forever's Item table lists thousands of items with none (no name, not in that client).
function Get-WeaponRows([string]$build, [switch]$ForeverRules) {
  $minItem = if ($ForeverRules) { 10000 } else { 50000 }
  $minIma = if ($ForeverRules) { 5000 } else { 50000 }
  $minPlaced = if ($ForeverRules) { 500 } else { 3000 }
  $opt = [bool]$ForeverRules
  # --- item + appearance tables ---
  $item = @{}
  Import-Csv (WFetchBuild 'Item' $build) | ForEach-Object { $item[$_.ID] = $_ }
  if ($item.Count -lt $minItem) { throw "Item under $minItem rows ($($item.Count)) — incomplete download, aborting." }
  $ima = Import-Csv (WFetchBuild 'ItemModifiedAppearance' $build)
  WCols $ima 'ItemModifiedAppearance' @('ItemID', 'ItemAppearanceID', 'TransmogSourceTypeEnum')
  if ($ima.Count -lt $minIma) { throw "ItemModifiedAppearance under $minIma rows ($($ima.Count)) — incomplete download, aborting." }

  # ItemSparse -> ExpansionID (0-based). ~50 MB; stream just ID + ExpansionID (quoted-CSV-safe).
  Add-Type -AssemblyName Microsoft.VisualBasic
  $itemExp = @{}
  $tp = New-Object Microsoft.VisualBasic.FileIO.TextFieldParser((WFetchBuild 'ItemSparse' $build))
  $tp.TextFieldType = 'Delimited'; $tp.SetDelimiters(','); $tp.HasFieldsEnclosedInQuotes = $true
  $hdr = $tp.ReadFields(); $idIdx = [Array]::IndexOf($hdr, 'ID'); $exIdx = [Array]::IndexOf($hdr, 'ExpansionID')
  if ($idIdx -lt 0 -or $exIdx -lt 0) { throw 'ItemSparse CSV missing ID/ExpansionID column — aborting.' }
  while (-not $tp.EndOfData) { $f = $tp.ReadFields(); $itemExp[$f[$idIdx]] = [int]$f[$exIdx] }
  $tp.Close()

  # --- source-detail lookups (the specific encounter/quest/vendor per appearance) ---
  $imaToCs = @{}
  foreach ($r in (Import-Csv (WFetchBuild 'CollectableSourceInfo' $build))) {
    if ($r.HouseDecorID -eq '0' -and $r.ItemModifiedAppearanceID -ne '0' -and -not $imaToCs.ContainsKey($r.ItemModifiedAppearanceID)) {
      $imaToCs[$r.ItemModifiedAppearanceID] = $r.ID } }
  $csToEnc = @{}; foreach ($r in (WImport 'CollectableSourceEncounterSparse' $build $opt)) { if (-not $csToEnc.ContainsKey($r.CollectableSourceInfoID)) { $csToEnc[$r.CollectableSourceInfoID] = $r.JournalEncounterID } }
  $csToQMap = @{}; foreach ($r in (WImport 'CollectableSourceQuestSparse' $build $opt)) { if (-not $csToQMap.ContainsKey($r.CollectableSourceInfoID)) { $csToQMap[$r.CollectableSourceInfoID] = $r.QuestMapID } }
  $csToVMap = @{}; foreach ($r in (WImport 'CollectableSourceVendorSparse' $build $opt)) { if (-not $csToVMap.ContainsKey($r.CollectableSourceInfoID)) { $csToVMap[$r.CollectableSourceInfoID] = $r.VendorMapID } }

  # --- journal + map lookups ---
  $encToInst = @{}; foreach ($r in (WImport 'JournalEncounter' $build $opt)) { $encToInst[$r.ID] = $r.JournalInstanceID }
  $jInst = @{}; foreach ($r in (WImport 'JournalInstance' $build $opt)) { $jInst[$r.ID] = $r }
  $jMap  = @{}; foreach ($r in (Import-Csv (WFetchBuild 'Map' $build))) { $jMap[$r.ID] = $r }
  # Instance expansion via its real Journal tier (Map.ExpansionID is 0 for brand-new maps).
  $tierExp = @{}; foreach ($r in (WImport 'JournalTier' $build $opt)) { $tierExp[$r.ID] = [int]$r.Expansion }
  $instTiers = @{}
  foreach ($r in (WImport 'JournalTierXInstance' $build $opt)) {
    $e = $tierExp[$r.JournalTierID]
    if ($e) { if (-not $instTiers.ContainsKey($r.JournalInstanceID)) { $instTiers[$r.JournalInstanceID] = New-Object System.Collections.ArrayList }
              [void]$instTiers[$r.JournalInstanceID].Add($e) } }

  function WMapRel($mapId) { if ($mapId -and $jMap.ContainsKey($mapId)) { [int]$jMap[$mapId].ExpansionID + 1 } else { 0 } }
  function WInstRel($insId, $mapId) {
    if ($instTiers.ContainsKey($insId)) {
      $reals = @($instTiers[$insId] | Where-Object { $_ -gt 0 -and $_ -lt 9000 })   # drop the "Current Season" pseudo-tier (9000)
      if ($reals.Count) { return [int]((($reals | Measure-Object -Minimum).Minimum) / 100) }
    }
    return (WMapRel $mapId)
  }
  function WItemRel($itemId) { if ($itemExp.ContainsKey($itemId)) { $e = $itemExp[$itemId]; if ($e -lt 0) { 0 } else { $e + 1 } } else { 0 } }

  # --- index weapon visuals (dedup by ItemAppearanceID = the visual) ---
  $visType = @{}; $visImas = @{}
  foreach ($m in $ima) {
    $wt = WType $item[$m.ItemID]
    if (-not $wt) { continue }
    if ($ForeverRules -and -not $itemExp.ContainsKey($m.ItemID)) { continue }   # no ItemSparse row: not in that client
    $aid = $m.ItemAppearanceID
    if (-not $visType.ContainsKey($aid)) { $visType[$aid] = $wt; $visImas[$aid] = New-Object System.Collections.ArrayList }
    [void]$visImas[$aid].Add(@{ ima = $m.ID; src = [int]$m.TransmogSourceTypeEnum; item = $m.ItemID })
  }

  # --- resolve each visual to one representative row ---
  $PRIO = 1, 2, 3, 10, 4, 8, 7   # drop > quest > vendor > trading post > world > craft > achievement
  $wRows = @{}
  function WAdd($key, $name, $cat, $rel, $minInst, $typeId, $aid) {
    if (-not $wRows.ContainsKey($key)) { $wRows[$key] = @{ name = $name; cat = $cat; rel = $rel; minInst = $minInst; types = @{} } }
    $R = $wRows[$key]
    if ($minInst -and (-not $R.minInst -or $minInst -lt $R.minInst)) { $R.minInst = $minInst }
    if (-not $R.types.ContainsKey($typeId)) { $R.types[$typeId] = New-Object 'System.Collections.Generic.HashSet[int]' }
    [void]$R.types[$typeId].Add([int]$aid)
  }
  $placed = 0; $otherPlaced = 0
  foreach ($aid in $visType.Keys) {
    $wt = $visType[$aid]; $done = $false
    foreach ($st in $PRIO) {
      foreach ($c in ($visImas[$aid] | Where-Object { $_.src -eq $st })) {
        if ($st -eq 1) {
          $ci = $imaToCs[$c.ima]; if (-not $ci) { continue }
          $enc = $csToEnc[$ci];   if (-not $enc) { continue }
          $insId = $encToInst[$enc]; if (-not $insId) { continue }
          $ii = $jInst[$insId]; if (-not $ii) { continue }
          $mp = $jMap[$ii.MapID]; $it = if ($mp) { [int]$mp.InstanceType } else { -1 }
          $cat = switch ($it) { 2 {'Raid'} 1 {'Dungeon'} 0 {'World Boss'} default {$null} }
          if (-not $cat) { continue }
          $nm = ($ii.Name_lang -split ' - ', 2)[0]   # merge wings (Dire Maul - X, Stratholme - X)
          $rel = WInstRel $insId $ii.MapID
          WAdd "INST|$nm|$rel" $nm $cat $rel ([int]$insId) $wt $aid; $done = $true; break
        } elseif ($st -eq 2) {
          $ci = $imaToCs[$c.ima]; $qm = if ($ci) { $csToQMap[$ci] } else { $null }
          $rel = if ($qm) { WMapRel $qm } else { 0 }; if ($rel -eq 0) { $rel = WItemRel $c.item }
          WAdd "QUEST|$rel" 'Quest' 'Quest' $rel $null $wt $aid; $done = $true; break
        } elseif ($st -eq 3) {
          $ci = $imaToCs[$c.ima]; $vm = if ($ci) { $csToVMap[$ci] } else { $null }
          $rel = if ($vm) { WMapRel $vm } else { 0 }; if ($rel -eq 0) { $rel = WItemRel $c.item }
          WAdd "VENDOR|$rel" 'Vendor' 'Vendor' $rel $null $wt $aid; $done = $true; break
        } elseif ($st -eq 10) { $rel = WItemRel $c.item; WAdd "TP|$rel" 'Trading Post' 'Trading Post' $rel $null $wt $aid; $done = $true; break }
          elseif ($st -eq 4) { $rel = WItemRel $c.item; WAdd "WORLD|$rel" 'World Drop' 'World Drop' $rel $null $wt $aid; $done = $true; break }
          elseif ($st -eq 8) { $rel = WItemRel $c.item; WAdd "CRAFT|$rel" 'Crafted' 'Crafted' $rel $null $wt $aid; $done = $true; break }
          elseif ($st -eq 7) { $rel = WItemRel $c.item; WAdd "ACHIEV|$rel" 'Achievement' 'Achievement' $rel $null $wt $aid; $done = $true; break }
      }
      if ($done) { break }
    }
    # Fallback — HiddenUntilCollected (Enum.TransmogSource 5): how Timewalking reissues and other
    # masked-source items are flagged. $PRIO covers every OTHER obtainable source type but not 5, so
    # without this a hidden-source visual (the Warglaives of Azzinoth reissue, 34777/8461) is dropped
    # SILENTLY — never placed, never counted, no warning. Keep it in an "Other" row bucketed by the
    # collectible item's own expansion. Visuals whose only weapon sources are CantCollect (6) /
    # NotValidForTransmog (9) / None (0) are genuinely uncollectable and stay out. See #670.
    if (-not $done) {
      $hidden = @($visImas[$aid] | Where-Object { $_.src -eq 5 })
      if ($hidden.Count) {
        $rels = @($hidden | ForEach-Object { WItemRel $_.item } | Where-Object { $_ -gt 0 })
        $rel = if ($rels.Count) { ($rels | Measure-Object -Minimum).Minimum } else { 0 }
        WAdd "OTHER|$rel" 'Other' 'Other' $rel $null $wt $aid; $done = $true; $otherPlaced++
      }
    }
    if ($done) { $placed++ }
  }
  if ($placed -lt $minPlaced) { throw "Only $placed weapon appearances placed (<$minPlaced) — incomplete data, aborting." }
  Write-Host "  [$build] placed $placed weapon appearances into $($wRows.Count) source rows ($otherPlaced via the HiddenUntilCollected 'Other' fallback)." -ForegroundColor Cyan
  return @{ rows = $wRows; placed = $placed; otherPlaced = $otherPlaced }
}

# The set of weapon/off-hand ItemAppearanceIDs present on $build — just Item + ItemModifiedAppearance
# (a fraction of the full pipeline), for diffing the PTR appearances against live in -Weapons -PtrDelta.
function Get-WeaponVisualSet([string]$build) {
  $item = @{}
  Import-Csv (WFetchBuild 'Item' $build) | ForEach-Object { $item[$_.ID] = $_ }
  if ($item.Count -lt 50000) { throw "Item under 50000 rows ($($item.Count)) for $build — incomplete download, aborting." }
  $set = New-Object 'System.Collections.Generic.HashSet[int]'
  foreach ($m in (Import-Csv (WFetchBuild 'ItemModifiedAppearance' $build))) {
    if (WType $item[$m.ItemID]) { [void]$set.Add([int]$m.ItemAppearanceID) }
  }
  return $set
}

# Shared emit for the weapon row map (ns.WeaponSources or ns.WeaponPtrSources): stable synthetic ids
# (instance rows 9_200_000 + min JournalInstanceID; per-expansion aggregates 9_300_000 + catIndex*20 +
# release, both clear of armor setIds and the weapons.lua illusion/arsenal ids), ordered expansion →
# category → name. Returns the row-literal lines; the caller wraps them with the file's own preamble.
function Write-WeaponRowLiterals($rows, [string]$tableVar) {
  function WEsc([string]$s) { $s.Replace('\', '\\').Replace('"', '\"') }
  $catIdx = @{ 'Quest' = 1; 'Vendor' = 2; 'World Drop' = 3; 'Crafted' = 4; 'Trading Post' = 5; 'Achievement' = 6; 'Other' = 7 }
  function WRowId($r) { if ($r.minInst) { 9200000 + [int]$r.minInst } else { $ci = $catIdx[$r.cat]; if (-not $ci) { $ci = 9 }; 9300000 + $ci * 20 + [int]$r.rel } }
  $catRank = @{ 'Raid' = 1; 'Dungeon' = 2; 'World Boss' = 3; 'Quest' = 4; 'Vendor' = 5; 'World Drop' = 6; 'Crafted' = 7; 'Trading Post' = 8; 'Achievement' = 9; 'Other' = 10 }
  $typeOrder = 13, 14, 15, 16, 17, 20, 21, 22, 24, 23, 28, 25, 27, 26, 12, 18, 19   # grid column order (matches the look-builder)
  $ordered = $rows.Values | Sort-Object @{ e = { [int]$_.rel } }, @{ e = { $catRank[$_.cat] } }, @{ e = { $_.name } }
  $out = [System.Collections.Generic.List[string]]::new()
  foreach ($r in $ordered) {
    $out.Add("tinsert($tableVar, {")
    $out.Add("  id = $(WRowId $r),")
    $out.Add("  name = ""$(WEsc $r.name)"",")
    $out.Add("  release = $([int]$r.rel),")
    $out.Add("  category = ""$($r.cat)"",")
    $out.Add('  types = {')
    foreach ($t in $typeOrder) {
      if ($r.types.ContainsKey($t)) {
        $vids = (($r.types[$t] | Sort-Object) -join ', ')
        $out.Add("    [$t] = { $vids },")
      }
    }
    $out.Add('  },')
    $out.Add('})')
    $out.Add('')
  }
  return @{ lines = $out; count = @($ordered).Count }
}

# ── Forever weapons mode (-Weapons -Forever) ──────────────────────────────────
# Emit data/weaponsources_forever.lua: WoW: Forever's OWN weapon/off-hand appearances, bucketed by the same
# pipeline as -Weapons (Get-WeaponRows -ForeverRules, see there for what differs). Forever's ItemAppearanceIDs
# are its own id space (measured on 1.60.1.70450: not one of the 996 visuals it places is in the Retail file), so the
# Retail ns.WeaponSources is wrong there, not just too big. The file returns unless ns.flavor.isForever and then
# REPLACES ns.WeaponSources; it loads after data/arsenals.lua, so the Retail arsenal fold never runs over
# Forever's ids. Same build pick as -Forever (-Product wow_classic_beta, -VersionPrefix 1.60., -Build pins).
# Rewritten only when the body changes; -Check writes nothing and exits 1 when it would. No -PtrDelta: Forever
# has no PTR (data/forever.lua empties the weapon PTR delta there). See UPDATING.md ("Forever weapons").
if ($Weapons -and $Forever) {
  if ($PtrDelta) { throw '-Weapons -Forever has no -PtrDelta: Forever has no PTR.' }
  if (-not $PSBoundParameters.ContainsKey('Product')) { $Product = 'wow_classic_beta' }
  if (-not $PSBoundParameters.ContainsKey('VersionPrefix')) { $VersionPrefix = '1.60.' }
  $fBuilds = (Invoke-WebRequest -Uri 'https://wago.tools/api/builds' -UseBasicParsing -ErrorAction Stop).Content | ConvertFrom-Json
  $fList = @($fBuilds.PSObject.Properties[$Product]?.Value | Where-Object { $_ -and $_.version })
  if ($fList.Count -eq 0) { throw "wago.tools has no builds for product '$Product'." }
  $fMatch = Select-WagoBuild $fList $Build $VersionPrefix $Product
  $Build = [string]$fMatch.version
  $fDate = ([string]$fMatch.created_at -split ' ')[0]
  Write-Host "Forever weapon sources against $Product build $Build $fDate" -ForegroundColor Cyan

  $wr = Get-WeaponRows $Build -ForeverRules
  $body = Write-WeaponRowLiterals $wr.rows 'ns.WeaponSources'
  $headerPrefix = '-- Generated from wago.tools weapon appearances (product '
  $L = [System.Collections.Generic.List[string]]::new()
  $L.Add('---@type Warbandeer_Collected')
  $L.Add('local ns = select(2, ...)')
  $L.Add('local tinsert = tinsert')
  $L.Add('-- luacheck: no max line length')
  $L.Add("$headerPrefix$Product, build $Build, $fDate) by tools/update-sets.ps1 -Weapons -Forever; do not hand-edit.")
  $L.Add("-- WoW: Forever's own weapon/off-hand appearances, bucketed like weaponsources.lua. Its ItemAppearanceIDs are not")
  $L.Add("-- Retail's, so on Forever the Retail table loaded before this file is replaced. Inert on Retail. See UPDATING.md.")
  $L.Add('if not (ns.flavor and ns.flavor.isForever) then return end')
  $L.Add('ns.WeaponSources = {}')
  $L.Add('')
  foreach ($ln in $body.lines) { $L.Add($ln) }
  $newText = ($L -join "`n").TrimEnd() + "`n"

  $exists = Test-Path -LiteralPath $WeaponsForeverFile
  $oldText = if ($exists) { [System.IO.File]::ReadAllText($WeaponsForeverFile) } else { '' }
  $neutral = { param($t) [regex]::Replace($t, '(?m)^' + [regex]::Escape($headerPrefix) + '.*$', '-- header') }
  Write-Host "Forever weapons: $($body.count) source row(s), $($wr.placed) appearance(s)." -ForegroundColor Cyan
  if ($exists -and ((& $neutral $oldText) -eq (& $neutral $newText))) {
    Write-Host "Forever weapons: no change -- $WeaponsForeverFile already current." -ForegroundColor Green
    exit 0
  }
  if ($Check) { Write-Host "Forever weapons: $WeaponsForeverFile is OUT OF DATE (run -Weapons -Forever to regenerate)." -ForegroundColor Yellow; exit 1 }
  [System.IO.File]::WriteAllText($WeaponsForeverFile, $newText, [System.Text.UTF8Encoding]::new($false))
  Write-Host "Forever weapons: wrote $WeaponsForeverFile." -ForegroundColor Green
  exit 0
}

# ── Weapon PTR-delta mode ────────────────────────────────────────────────────
# Emit data/weaponsources_ptr.lua (ns.WeaponPtrSources / ns.WeaponPtrBuild): weapon/off-hand
# APPEARANCES on the PTR (wowt or wowxptr) but NOT yet on live (wow) — the weapon analogue of the armor
# -PtrDelta below. The delta is at the APPEARANCE level (weapons have no TransmogSet grouping):
# run the full bucketing pipeline over the PTR build, then keep only visuals absent from the live
# weapon-visual set. Must sit before `if ($PtrDelta)` so the -Weapons -PtrDelta combo lands here.
if ($Weapons -and $PtrDelta) {
  $wBuilds = (Invoke-WebRequest -Uri 'https://wago.tools/api/builds' -UseBasicParsing -ErrorAction Stop).Content | ConvertFrom-Json
  if (-not $LiveBuild) { $LiveBuild = $wBuilds.wow[0].version }
  if (-not $LiveBuild) { throw 'Could not resolve the live build from wago.tools.' }
  # The PTR source is the newest patch above live across wago's two PTR products (wowt, wowxptr);
  # an explicit -PtrBuild wins. Nothing ahead of live -> an empty preview stamped ptr == live (#945).
  $src = Resolve-PtrSource $wBuilds $LiveBuild $PtrBuild
  $nothingAhead = (-not $src.Version)
  if ($nothingAhead) { $PtrBuild = $LiveBuild; $ptrProduct = 'none ahead of live'; $ptrDate = '' }
  else { $PtrBuild = $src.Version; $ptrProduct = $src.Product; $ptrDate = $src.Date }
  Write-Host "Weapon PTR delta: live $LiveBuild  vs  PTR $PtrBuild [$ptrProduct] $ptrDate$(if ($nothingAhead) { "  (heads: $($src.Heads))" })" -ForegroundColor Cyan

  # -Check: patch-aware staleness (no CSV download), reading ns.WeaponPtrBuild.ptr. Exit 0 = same
  # patch (up to date) or nothing ahead of live on an already-empty preview, 2 = new patch / file
  # missing / live caught up / stale rows with no stream ahead (regenerate), else a real error. The
  # armor -PtrDelta -Check also has exit 3 (live caught up: regenerate AND file the curate reminder).
  if ($Check) {
    $stamped = $null
    if (Test-Path -LiteralPath $WeaponsPtrFile) {
      $cur = [System.IO.File]::ReadAllText($WeaponsPtrFile)
      if ($cur -match 'ns\.WeaponPtrBuild\s*=\s*\{[^}]*ptr\s*=\s*"([^"]+)"') { $stamped = $Matches[1] }
    }
    if (-not $stamped) { Write-Host "weaponsources_ptr.lua missing or unstamped — regenerate ($(if ($nothingAhead) { 'no PTR stream is ahead of live' } else { "latest PTR $PtrBuild" }))." -ForegroundColor Yellow; exit 2 }
    if ($nothingAhead) {
      # No PTR stream carries a patch above live. Rows still listed are stale (their patch is now
      # live or gone): regenerate to clear them. An already-empty preview is the settled state.
      if ($cur -match 'tinsert\(ns\.WeaponPtrSources,') {
        $lp = $LiveBuild -split '\.'; $sp = $stamped -split '\.'; $caught = $true
        for ($i = 0; $i -lt 3; $i++) { $x = [int]$lp[$i]; $y = [int]$sp[$i]; if ($x -ne $y) { $caught = ($x -gt $y); break } }
        if ($caught) { Write-Host "LIVE CAUGHT UP: no PTR stream is ahead of live (live $LiveBuild; $($src.Heads)) and the stamped patch is now live — clear the stale weapon preview." -ForegroundColor Yellow; exit 2 }
        Write-Host "STALE PREVIEW: no PTR stream is ahead of live (live $LiveBuild; $($src.Heads)) but the preview still lists rows stamped $stamped — regenerate to clear them." -ForegroundColor Yellow; exit 2
      }
      Write-Host "No PTR stream is ahead of live (live $LiveBuild; $($src.Heads)) -- the preview is empty, nothing to do." -ForegroundColor Green; exit 0
    }
    $have = ($stamped -split '\.')[0..2] -join '.'
    $want = ($PtrBuild -split '\.')[0..2] -join '.'
    if ($have -ne $want) { Write-Host "NEW PTR PATCH: $have -> $want (stamped $stamped, latest $PtrBuild) — replace the upcoming weapons." -ForegroundColor Yellow; exit 2 }
    # Live caught up (mirrors -PtrDelta): the delta still lists weapons whose patch is now live, so
    # regenerate to clear them. Guarded on the delta still having rows so an empty delta doesn't thrash.
    if ($cur -match 'tinsert\(ns\.WeaponPtrSources,') {
      $lp = $LiveBuild -split '\.'; $hp = $have -split '\.'; $caught = $true
      for ($i = 0; $i -lt 3; $i++) { $x = [int]$lp[$i]; $y = [int]$hp[$i]; if ($x -ne $y) { $caught = ($x -gt $y); break } }
      if ($caught) { Write-Host "LIVE CAUGHT UP: patch $have is now live (live $LiveBuild) — clear the stale weapon preview." -ForegroundColor Yellow; exit 2 }
    }
    Write-Host "PTR up to date: still patch $have (stamped $stamped, latest $PtrBuild)." -ForegroundColor Green; exit 0
  }

  $ptr = Get-WeaponRows $PtrBuild
  $liveVis = Get-WeaponVisualSet $LiveBuild
  Write-Host "Live weapon visuals: $($liveVis.Count)." -ForegroundColor Cyan

  # Keep only PTR visuals absent from live; drop emptied type columns and rows.
  $ptrOnly = @{}; $upCount = 0
  foreach ($key in $ptr.rows.Keys) {
    $r = $ptr.rows[$key]
    $types = @{}
    foreach ($t in $r.types.Keys) {
      $fresh = @($r.types[$t] | Where-Object { -not $liveVis.Contains([int]$_) })
      if ($fresh.Count) { $types[$t] = $fresh; $upCount += $fresh.Count }
    }
    if ($types.Count) { $ptrOnly[$key] = @{ name = $r.name; cat = $r.cat; rel = $r.rel; minInst = $r.minInst; types = $types } }
  }
  Write-Host "Upcoming weapon appearances: $upCount across $($ptrOnly.Count) source rows." -ForegroundColor Cyan

  $body = Write-WeaponRowLiterals $ptrOnly 'ns.WeaponPtrSources'
  $L = [System.Collections.Generic.List[string]]::new()
  $L.Add('---@type Warbandeer_Collected')
  $L.Add('local ns = select(2, ...)')
  if ($ptrOnly.Count -gt 0) { $L.Add('local tinsert = tinsert') }   # omit when empty so a no-upcoming delta stays luacheck-clean
  $L.Add('-- luacheck: no max line length')
  $L.Add("-- Generated from wago.tools weapon PTR delta (live $LiveBuild vs PTR $PtrBuild [$ptrProduct]$(if($ptrDate){", $ptrDate"})) by tools/update-sets.ps1 -Weapons -PtrDelta.")
  $L.Add('-- Weapon/off-hand APPEARANCES on the PTR but not yet on live ("upcoming"), same source x weapon')
  $L.Add('-- type shape as weaponsources.lua. VOLATILE — regenerate on demand; not part of the weekly refresh.')
  $L.Add('')
  $L.Add('---@class Warbandeer_Collected')
  $L.Add('---@field WeaponPtrSources table[] PTR-only weapon-appearance source groups (same shape as ns.WeaponSources)')
  $L.Add('---@field WeaponPtrBuild { live: string, ptr: string } the builds this delta was generated from')
  $L.Add('ns.WeaponPtrSources = {}')
  $L.Add("ns.WeaponPtrBuild = { live = ""$LiveBuild"", ptr = ""$PtrBuild"" }")
  $L.Add('')
  foreach ($ln in $body.lines) { $L.Add($ln) }
  $newText = ($L -join "`n").TrimEnd() + "`n"

  # The look ids the unrated helper treats as new in this patch (see Write-NewIdsFile).
  $newLooks = @(foreach ($r in $ptrOnly.Values) { foreach ($t in $r.types.Values) { foreach ($v in $t) { [int]$v } } })
  [void](Write-NewIdsFile $NewLooksFile 'NewLookIds' 'weapon PTR' $newLooks $PtrBuild)

  # Staleness ignores the build-stamp line, so a within-patch build bump with identical data is no diff.
  function WPtrStrip([string]$s) { (($s -split "`n") | Where-Object { $_ -notmatch '^-- Generated from wago\.tools' }) -join "`n" }
  $curPtr = if (Test-Path -LiteralPath $WeaponsPtrFile) { [System.IO.File]::ReadAllText($WeaponsPtrFile) } else { '' }
  if ((WPtrStrip $curPtr) -ne (WPtrStrip $newText)) {
    [System.IO.File]::WriteAllText($WeaponsPtrFile, $newText, [System.Text.UTF8Encoding]::new($false))
    Write-Host "Wrote $WeaponsPtrFile ($($body.count) upcoming source rows, $upCount appearances)." -ForegroundColor Green
  } else {
    Write-Host 'No changes — weaponsources_ptr.lua already current.' -ForegroundColor Green
  }
  exit 0
}

# ── PTR-delta mode ──────────────────────────────────────────────────────────
# Emit data/sets_ptr.lua (ns.PtrSets / ns.PtrBuild) from the live↔PTR TransmogSet
# diff. Self-contained (its own two-build downloads) and exits before the normal
# single-build live refresh below.
if ($PtrDelta) {
  function PtrTrim($s) { if ($null -eq $s) { '' } else { ([string]$s).Trim() } }
  function PtrEsc([string]$s) { $s.Replace('\', '\\').Replace('"', '\"') }
  # The patch a build belongs to = its first three version components (12.1.0.68301
  # -> 12.1.0). A new PTR PATCH (12.1.0 -> 12.1.5) means a fresh content cycle whose
  # whole upcoming list should be replaced; within-patch build bumps (…68301 -> …69xxx)
  # are routine churn the daily watcher deliberately ignores.
  function PtrPatch([string]$v) { ($v -split '\.')[0..2] -join '.' }
  # True when patch $a is at or past patch $b (first three components, numeric).
  function PtrPatchGe([string]$a, [string]$b) {
    $pa = $a -split '\.'; $pb = $b -split '\.'
    for ($i = 0; $i -lt 3; $i++) { $x = [int]$pa[$i]; $y = [int]$pb[$i]; if ($x -ne $y) { return ($x -gt $y) } }
    return $true
  }

  # Resolve both builds (explicit overrides, else the live head and the newest PTR patch above
  # it across wago's two PTR products, wowt and wowxptr -- see Resolve-PtrSource). The bare /csv
  # endpoint serves the newest build across ALL products, so always pin one. Nothing ahead of
  # live -> an empty preview stamped ptr == live (#945).
  $builds = (Invoke-WebRequest -Uri 'https://wago.tools/api/builds' -UseBasicParsing -ErrorAction Stop).Content | ConvertFrom-Json
  if (-not $LiveBuild) { $LiveBuild = $builds.wow[0].version }
  if (-not $LiveBuild) { throw 'Could not resolve the live build from wago.tools.' }
  $src = Resolve-PtrSource $builds $LiveBuild $PtrBuild
  $nothingAhead = (-not $src.Version)
  if ($nothingAhead) { $PtrBuild = $LiveBuild; $ptrProduct = 'none ahead of live'; $ptrDate = '' }
  else { $PtrBuild = $src.Version; $ptrProduct = $src.Product; $ptrDate = $src.Date }
  Write-Host "PTR delta: live $LiveBuild  vs  PTR $PtrBuild [$ptrProduct] $ptrDate$(if ($nothingAhead) { "  (heads: $($src.Heads))" })" -ForegroundColor Cyan

  # -Check is a cheap, PATCH-aware staleness probe (no CSV download): it reports only
  # whether a new PTR PATCH has opened since the committed list was generated — the
  # signal the daily watcher acts on. Exit codes: 0 = same patch (up to date) or no PTR stream ahead of
  # live on an already-empty preview, 2 = new patch / file missing / stale rows with no stream ahead
  # (regenerate), 3 = live caught up (regenerate + curate reminder), anything else = a real error (throw).
  if ($Check) {
    $stamped = $null
    if (Test-Path -LiteralPath $PtrFile) {
      $cur = [System.IO.File]::ReadAllText($PtrFile)
      if ($cur -match 'ns\.PtrBuild\s*=\s*\{[^}]*ptr\s*=\s*"([^"]+)"') { $stamped = $Matches[1] }
    }
    if (-not $stamped) {
      Write-Host "sets_ptr.lua missing or unstamped — regenerate ($(if ($nothingAhead) { 'no PTR stream is ahead of live' } else { "latest PTR $PtrBuild" }))." -ForegroundColor Yellow
      exit 2
    }
    if ($nothingAhead) {
      # No PTR stream carries a patch above live. Rows still listed are stale: exit 3 when the stamped
      # patch has gone live (regenerate AND file the curate reminder, as below), else 2 (regenerate:
      # the stream the rows came from is gone). An already-empty preview is the settled state.
      if ($cur -match 'tinsert\(ns\.PtrSets,') {
        if (PtrPatchGe (PtrPatch $LiveBuild) (PtrPatch $stamped)) {
          Write-Host "LIVE CAUGHT UP: no PTR stream is ahead of live (live $LiveBuild; $($src.Heads)) and patch $(PtrPatch $stamped) is now live — clear the stale preview and curate it into the live grid." -ForegroundColor Yellow
          exit 3
        }
        Write-Host "STALE PREVIEW: no PTR stream is ahead of live (live $LiveBuild; $($src.Heads)) but the preview still lists patch $(PtrPatch $stamped) rows — regenerate to clear them." -ForegroundColor Yellow
        exit 2
      }
      Write-Host "No PTR stream is ahead of live (live $LiveBuild; $($src.Heads)) -- the preview is empty, nothing to do." -ForegroundColor Green
      exit 0
    }
    $have = PtrPatch $stamped
    $want = PtrPatch $PtrBuild
    if ($have -ne $want) {
      Write-Host "NEW PTR PATCH: $have -> $want (stamped $stamped, latest $PtrBuild) — replace the upcoming list." -ForegroundColor Yellow
      exit 2
    }
    # Live caught up: the delta still lists sets whose patch ($have) has since gone live, so those
    # "upcoming" rows are now stale — regenerate (producing an empty, or the next PTR patch's, delta)
    # rather than leaving now-live content flagged upcoming. Guarded on the delta still having rows so
    # an already-cleared (empty) delta doesn't make the daily watcher regenerate on every run.
    if (($cur -match 'tinsert\(ns\.PtrSets,') -and (PtrPatchGe (PtrPatch $LiveBuild) $have)) {
      # Exit 3 (not 2) so the watcher can BOTH regenerate (clearing the now-live rows) AND file a
      # "curate this patch into the live grid" reminder — the manual step the live generator can't do.
      Write-Host "LIVE CAUGHT UP: patch $have is now live (live $LiveBuild) — clear the stale preview and curate it into the live grid." -ForegroundColor Yellow
      exit 3
    }
    Write-Host "PTR up to date: still patch $have (stamped $stamped, latest $PtrBuild)." -ForegroundColor Green
    exit 0
  }

  $liveRows = Get-WagoCsv 'TransmogSet' $LiveBuild
  $ptrRows  = Get-WagoCsv 'TransmogSet' $PtrBuild
  $grpRows  = Get-WagoCsv 'TransmogSetGroup' $PtrBuild
  $indRows  = Get-WagoCsv 'ItemNameDescription' $PtrBuild   # difficulty/variant labels per set
  # Same integrity guards as the live path: expected schema + a row floor catch a
  # truncated/error response (HTML parsed as CSV, half-finished download).
  foreach ($col in @('ID', 'Name_lang', 'ClassMask', 'TransmogSetGroupID', 'ItemNameDescriptionID')) {
    if ($col -notin (Get-CsvColumns $ptrRows)) { throw "PTR TransmogSet CSV missing '$col' column — aborting." }
  }
  if ($liveRows.Count -lt $MinRows -or $ptrRows.Count -lt $MinRows) {
    throw "TransmogSet under MinRows ($MinRows): live $($liveRows.Count), PTR $($ptrRows.Count) — incomplete download, aborting."
  }

  $liveIds = @{}; foreach ($r in $liveRows) { $liveIds[$r.ID] = $true }
  $grpName = @{}; foreach ($g in $grpRows) { $grpName[[int]$g.ID] = PtrTrim $g.Name_lang }
  $indLabel = @{}; foreach ($d in $indRows) { $id = 0; [void][int]::TryParse($d.ID, [ref]$id); if ($id -gt 0) { $indLabel[$id] = PtrTrim $d.Description_lang } }
  # Resolve a set's group name + its difficulty/variant label (e.g. "Mythic", "Elite").
  function PtrNameOf($row) {
    $gid = [int]$row.TransmogSetGroupID
    if ($grpName.ContainsKey($gid) -and $grpName[$gid]) { return $grpName[$gid] }
    return (PtrTrim $row.Name_lang)
  }
  function PtrLabelOf($row) {
    $ind = 0; [void][int]::TryParse($row.ItemNameDescriptionID, [ref]$ind)
    if ($indLabel.ContainsKey($ind)) { return $indLabel[$ind] }
    return ''
  }

  # PTR-only, placeable rows (a real group + at least one class bit).
  $delta = $ptrRows | Where-Object {
    -not $liveIds.ContainsKey($_.ID) -and [int]$_.TransmogSetGroupID -gt 0 -and [int]$_.ClassMask -gt 0
  }

  # First pass: which group names carry more than one difficulty/variant label, so a
  # raid (Raid Finder/Normal/Heroic/Mythic) or PvP set (Gladiator/Elite/...) splits into
  # one row per label, while a single-variant set (a delve/world-quest/renown set) stays
  # a single bare-named row. Armor-type variants of one set share a label, so they merge.
  $nameLabels = @{}
  foreach ($r in $delta) {
    $name = PtrNameOf $r
    if (-not $name) { continue }
    if (-not $nameLabels.ContainsKey($name)) { $nameLabels[$name] = New-Object 'System.Collections.Generic.HashSet[string]' }
    [void]$nameLabels[$name].Add((PtrLabelOf $r))
  }

  # Bucket by (group name, label). The display name gets a " (Label)" suffix only when
  # the group has multiple labels. id = the lowest group id in the bucket (difficulty
  # rows of one raid share it, matching the live data); first/lowest set id wins per
  # class slot. minId + difficulty rank order the rows (Raid Finder→Mythic, then others).
  $diffRank = @{ 'Raid Finder' = 1; 'Normal' = 2; 'Heroic' = 3; 'Mythic' = 4 }
  $buckets = [ordered]@{}
  foreach ($r in ($delta | Sort-Object { [int]$_.ID })) {
    $name = PtrNameOf $r
    if (-not $name) { continue }
    $sName = PtrTrim $r.Name_lang
    $label = PtrLabelOf $r
    $gid   = [int]$r.TransmogSetGroupID
    $sid   = [int]$r.ID
    $display = if ($nameLabels[$name].Count -gt 1 -and $label) { "$name ($label)" } else { $name }
    if (-not $buckets.Contains($display)) {
      $rank = if ($diffRank.ContainsKey($label)) { $diffRank[$label] } else { 99 }
      $buckets[$display] = @{ minGid = $gid; minId = $sid; rank = $rank; slots = @{} }
    }
    $bk = $buckets[$display]
    if ($gid -lt $bk.minGid) { $bk.minGid = $gid }
    if ($sid -lt $bk.minId) { $bk.minId = $sid }
    $mask = [int]$r.ClassMask
    for ($b = 0; $b -lt 13; $b++) {
      if (($mask -band (1 -shl $b)) -eq 0) { continue }
      $c = $b + 1
      if ($bk.slots.ContainsKey($c)) { continue }
      $bk.slots[$c] = @{ id = $sid; name = $sName }
    }
  }

  # release index for upcoming sets = the newest expansion (last ns.Releases entry,
  # parsed from sets.lua so it tracks the live data without a second hardcoded list).
  $release = 12
  $live = [System.IO.File]::ReadAllText($SetsFile)
  if ($live -match '(?s)ns\.Releases\s*=\s*\{(.*?)\}') {
    $n = ([regex]::Matches($Matches[1], '"')).Count / 2
    if ($n -ge 1) { $release = [int]$n }
  }

  $L = [System.Collections.Generic.List[string]]::new()
  $L.Add('---@type Warbandeer_Collected')
  $L.Add('local ns = select(2, ...)')
  if ($buckets.Count -gt 0) { $L.Add('local tinsert = tinsert') }   # omit when empty so a no-upcoming delta stays luacheck-clean
  $L.Add("-- Generated from wago.tools TransmogSet PTR delta (live $LiveBuild vs PTR $PtrBuild [$ptrProduct]$(if($ptrDate){", $ptrDate"})) by tools/update-sets.ps1 -PtrDelta.")
  $L.Add('-- Sets present on the PTR but not yet on live ("upcoming"). VOLATILE — regenerate')
  $L.Add('-- on demand; not part of the weekly live refresh. release tags the newest expansion;')
  $L.Add('-- instance/difficulty are omitted (no lockouts for unreleased content).')
  $L.Add('')
  $L.Add('---@class Warbandeer_Collected')
  $L.Add('---@field PtrSets table[] PTR-only set groups (same shape as ns.Sets)')
  $L.Add('---@field PtrBuild { live: string, ptr: string } the builds this delta was generated from')
  $L.Add('ns.PtrSets = {}')
  $L.Add("ns.PtrBuild = { live = ""$LiveBuild"", ptr = ""$PtrBuild"" }")
  $L.Add('')

  foreach ($k in ($buckets.Keys | Sort-Object { $buckets[$_].minGid }, { $buckets[$_].rank }, { $buckets[$_].minId })) {
    $bucket = $buckets[$k]
    $L.Add('tinsert(ns.PtrSets, {')
    $L.Add("  id = $($bucket.minGid),")
    $L.Add("  name = ""$(PtrEsc $k)"",")
    $L.Add("  release = $release,")
    $L.Add('  sets = {')
    $maxC = ($bucket.slots.Keys | Measure-Object -Maximum).Maximum
    for ($c = 1; $c -le $maxC; $c++) {
      if ($bucket.slots.ContainsKey($c)) {
        $slot = $bucket.slots[$c]
        $slotName = PtrEsc $slot.name
        $L.Add("    { id = $($slot.id), name = ""$slotName"", classId = $c },")
      } else {
        $L.Add('    {},')
      }
    }
    $L.Add('  },')
    $L.Add('})')
    $L.Add('')
  }

  $newText = ($L -join "`n").TrimEnd() + "`n"
  [System.IO.File]::WriteAllText($PtrFile, $newText, [System.Text.UTF8Encoding]::new($false))
  Write-Host "Wrote $PtrFile ($($buckets.Count) upcoming row(s))." -ForegroundColor Green
  # The set ids the unrated helper treats as new in this patch (see Write-NewIdsFile).
  $newSets = @(foreach ($b in $buckets.Values) { foreach ($s in $b.slots.Values) { [int]$s.id } })
  [void](Write-NewIdsFile $NewSetsFile 'NewSetIds' 'TransmogSet PTR' $newSets $PtrBuild)
  exit 0
}

# ── Weapons mode ─────────────────────────────────────────────────────────────
# Emit data/weaponsources.lua (ns.WeaponSources): every weapon + off-hand APPEARANCE
# bucketed by SOURCE (row) x weapon TYPE (column). Unlike armor, Blizzard never grouped
# weapons into TransmogSet records, so the grouping is DERIVED from DB2:
#   ItemModifiedAppearance.TransmogSourceTypeEnum -> coarse source bucket (every appearance)
#   CollectableSourceInfo + CollectableSource{Encounter,Quest,Vendor}Sparse -> the specific source
#   Item.ClassID/SubclassID/InventoryType -> weapon type (ClassID 2; Shield/Holdable are Armor class 4)
#   JournalTier via JournalTierXInstance -> instance expansion (Map.ExpansionID is 0 for new maps)
#   Map.InstanceType -> Raid (2) / Dungeon (1) / World Boss (0)
# One representative source per visual: drop > quest > vendor > TP > world > craft > achiev.
# Dungeon/raid wings (Dire Maul - X, Stratholme - X) merge into the base instance. Self-contained;
# exits before the normal live refresh. See UPDATING.md ("Regenerating the weapon sources").
if ($Weapons) {
  # Resolve the build (pin it — the bare endpoint serves PTR/beta too).
  $wBuilds = (Invoke-WebRequest -Uri 'https://wago.tools/api/builds' -UseBasicParsing -ErrorAction Stop).Content | ConvertFrom-Json
  $wList = $wBuilds.PSObject.Properties[$Product]?.Value
  if (-not $wList) { throw "wago.tools has no builds for product '$Product'." }
  if (-not $Build) { $Build = @($wList)[0].version }
  $wMatch = $wList | Where-Object { $_.version -eq $Build } | Select-Object -First 1
  $wDate  = if ($wMatch) { ($wMatch.created_at -split ' ')[0] } else { '' }
  Write-Host "Weapon sources against $Product build $Build $wDate" -ForegroundColor Cyan

  $wr = Get-WeaponRows $Build
  $wRows = $wr.rows; $placed = $wr.placed

  # --- emit ns.WeaponSources ---
  $body = Write-WeaponRowLiterals $wRows 'ns.WeaponSources'
  $L = [System.Collections.Generic.List[string]]::new()
  $L.Add('---@type Warbandeer_Collected')
  $L.Add('local ns = select(2, ...)')
  $L.Add('local tinsert = tinsert')
  $L.Add('-- luacheck: no max line length')
  $L.Add("-- Generated from wago.tools ($Product build $Build$(if($wDate){", $wDate"})) by tools/update-sets.ps1 -Weapons.")
  $L.Add('-- Every weapon/off-hand APPEARANCE bucketed by source (row) x weapon type (column);')
  $L.Add('-- types are keyed by Enum.TransmogCollectionType, values are ItemAppearanceIDs (visuals).')
  $L.Add('-- Derived wholesale from DB2 — do not hand-edit; regenerate with -Weapons. See UPDATING.md.')
  $L.Add('')
  $L.Add('---@class Warbandeer_Collected')
  $L.Add('---@field WeaponSources table[] weapon-appearance source groups: `{ id, name, release, category, types = { [transmogCollectionType] = { visualID... } } }`')
  $L.Add('ns.WeaponSources = {}')
  $L.Add('')
  foreach ($ln in $body.lines) { $L.Add($ln) }
  $newText = ($L -join "`n").TrimEnd() + "`n"

  # Staleness: compare ignoring the build-stamp line, so a build bump with identical data is no diff.
  function WStrip([string]$s) { (($s -split "`n") | Where-Object { $_ -notmatch '^-- Generated from wago\.tools' }) -join "`n" }
  $cur = if (Test-Path -LiteralPath $WeaponsFile) { [System.IO.File]::ReadAllText($WeaponsFile) } else { '' }
  $wChanged = (WStrip $cur) -ne (WStrip $newText)
  if ($Check) {
    if ($wChanged) { Write-Host 'weaponsources.lua is OUT OF DATE.' -ForegroundColor Yellow; exit 1 }
    Write-Host 'weaponsources.lua is up to date.' -ForegroundColor Green; exit 0
  }
  if ($wChanged) {
    [System.IO.File]::WriteAllText($WeaponsFile, $newText, [System.Text.UTF8Encoding]::new($false))
    Write-Host "Wrote $WeaponsFile ($($body.count) source rows, $placed appearances)." -ForegroundColor Green
  } else {
    Write-Host 'No changes — weaponsources.lua already current.' -ForegroundColor Green
  }
  exit 0
}

# Resolve the build to pull: an explicit -Build, else the latest build of -Product
# (default 'wow' = live retail). The bare /csv endpoint serves the newest build
# across ALL products — including the PTR — so always pin a real product build.
$all = (Invoke-WebRequest -Uri 'https://wago.tools/api/builds' -UseBasicParsing -ErrorAction Stop).Content | ConvertFrom-Json
$list = $all.PSObject.Properties[$Product]?.Value
if (-not $list) { throw "wago.tools has no builds for product '$Product'." }
if (-not $Build) { $Build = $list[0].version }
$match = $list | Where-Object { $_.version -eq $Build } | Select-Object -First 1
$buildDate = if ($match) { ($match.created_at -split ' ')[0] } else { '' }
Write-Host "Using $Product build $Build $buildDate" -ForegroundColor Cyan

function Get-Csv([string]$table) {
  $url = "https://wago.tools/db2/$table/csv?build=$Build"
  Write-Host "Fetching $url" -ForegroundColor Cyan
  (Invoke-WebRequest -Uri $url -UseBasicParsing -ErrorAction Stop).Content | ConvertFrom-Csv
}

# --- 1. Difficulty label per ItemNameDescriptionID -------------------------
$label = @{}
foreach ($d in (Get-Csv 'ItemNameDescription')) {
  $id = 0; [void][int]::TryParse($d.ID, [ref]$id)
  if ($id -gt 0) { $label[$id] = $d.Description_lang.Trim() }
}
# Integrity: the core difficulty labels must be present, else the discriminator
# is broken and difficulty tiers would resolve wrong (incomplete/garbage download).
$have = $label.Values | Select-Object -Unique
foreach ($req in @('Raid Finder', 'Normal', 'Heroic', 'Mythic')) {
  if ($have -notcontains $req) { throw "ItemNameDescription is missing the '$req' label — incomplete download, aborting." }
}

# --- 2. wago sets -> $byGroup[gid][difficultyLabel][classId] = Lua line -----
$rows = Get-Csv 'TransmogSet'
if (-not $rows) { throw 'No rows returned from wago.tools (TransmogSet).' }
# Integrity: expected schema + a sane row floor guard against truncated / error
# responses (e.g. an HTML error page parsed as CSV, or a half-finished download).
foreach ($col in @('ID', 'Name_lang', 'ClassMask', 'TransmogSetGroupID', 'ItemNameDescriptionID')) {
  if ($col -notin (Get-CsvColumns $rows)) { throw "TransmogSet CSV is missing the '$col' column — unexpected response, aborting." }
}
if ($rows.Count -lt $MinRows) { throw "TransmogSet returned only $($rows.Count) rows (< MinRows $MinRows) — likely an incomplete download, aborting." }

$byGroup = @{}
foreach ($r in ($rows | Sort-Object { [int]$_.ID })) {
  $gid = 0; [void][int]::TryParse($r.TransmogSetGroupID, [ref]$gid)
  if ($gid -le 0) { continue }
  $mask = 0; [void][int]::TryParse($r.ClassMask, [ref]$mask)
  if ($mask -le 0) { continue }
  $ind = 0; [void][int]::TryParse($r.ItemNameDescriptionID, [ref]$ind)
  $lbl = if ($label.ContainsKey($ind)) { $label[$ind] } else { '' }
  $name = $r.Name_lang.Replace('\', '\\').Replace('"', '\"')

  if (-not $byGroup.ContainsKey($gid)) { $byGroup[$gid] = @{} }
  if (-not $byGroup[$gid].ContainsKey($lbl)) { $byGroup[$gid][$lbl] = @{} }
  $slot = $byGroup[$gid][$lbl]
  for ($b = 0; $b -lt 13; $b++) {
    if (($mask -band (1 -shl $b)) -eq 0) { continue }
    $classId = $b + 1
    if ($slot.ContainsKey($classId)) { continue }   # first set (lowest ID) wins
    $slot[$classId] = '    {{ id = {0}, name = "{1}", classId = {2} }},' -f $r.ID, $name, $classId
  }
}

# Curated `(Difficulty)` name suffixes that differ from wago's ItemNameDescription
# label, loaded from difficulty-aliases.txt ("curated => wago" per line) and
# translated before matching — keeps tidy in-game names like the Wrath "(10 Normal)".
$DifficultyAlias = @{}
$aliasFile = Join-Path $PSScriptRoot 'difficulty-aliases.txt'
if (Test-Path -LiteralPath $aliasFile) {
  foreach ($ln in (Get-Content -LiteralPath $aliasFile)) {
    $t = $ln.Trim()
    if (-not $t -or $t.StartsWith('#')) { continue }
    $kv = $t -split '\s*=>\s*', 2
    if ($kv.Count -eq 2) { $DifficultyAlias[$kv[0].Trim()] = $kv[1].Trim() }
  }
}

# Resolve a group's set lines, or $null to leave the block unchanged.
function Get-SetsBody([int]$gid, [string]$difficulty) {
  if (-not $byGroup.ContainsKey($gid)) { return $null }
  $labels = $byGroup[$gid]
  $use = $null
  if ($difficulty) {
    if ($DifficultyAlias.ContainsKey($difficulty)) { $difficulty = $DifficultyAlias[$difficulty] }
    if ($labels.ContainsKey($difficulty)) { $use = $difficulty } else { return $null }
  }
  elseif ($labels.Count -eq 1) { $use = @($labels.Keys)[0] }
  else { return $null }   # no suffix but several difficulties -> ambiguous

  $slot = $labels[$use]
  $max = ($slot.Keys | Measure-Object -Maximum).Maximum
  for ($c = 1; $c -le $max; $c++) {
    if ($slot.ContainsKey($c)) { $slot[$c] } else { '    {},' }
  }
}

# --- 3. Rewrite each group's sets block in place ---------------------------
# The hand-curated body spans two files (sets.lua + sets_late.lua); the normal pass
# fills every `sets = {}` block in each. sets_expand.lua is owned by -Expand, not here.
$BodyFiles = @($SetsFile, (Join-Path (Split-Path $SetsFile) 'sets_late.lua'))

$results  = @()   # per body file: @{ Path; Raw; Eol; Out } (Out is the rewritten line list)
$changed  = 0
$origSets = 0
$newSets  = 0

foreach ($file in $BodyFiles) {
  $raw   = [System.IO.File]::ReadAllText($file)
  $eol   = if ($raw.Contains("`r`n")) { "`r`n" } else { "`n" }
  $lines = $raw -split "`r?`n"

  $out     = [System.Collections.Generic.List[string]]::new()
  $curId   = 0
  $curName = ''
  $curDiff = $null
  $i = 0
  while ($i -lt $lines.Count) {
    $line = $lines[$i]

    # Structural matches are whitespace-tolerant: the hand-maintained file has
    # stray-space quirks like a 3-space indent or a ` } ,` close.
    if ($line -match '^\s+id\s*=\s*(\d+),\s*$') { $curId = [int]$Matches[1]; $out.Add($line); $i++; continue }
    if ($line -match '^\s+name\s*=\s*"(.*)",\s*$') {
      $curName = $Matches[1]
      $curDiff = if ($curName -match '\(([^)]+)\)\s*$') { $Matches[1] } else { $null }
      $out.Add($line); $i++; continue
    }

    # Single-line empty stub: `  sets = {},` (used when seeding a new tier).
    if ($line -match '^\s*sets\s*=\s*\{\s*\}\s*,?\s*$') {
      $body = Get-SetsBody $curId $curDiff
      if ($null -eq $body) { $out.Add($line) }
      else { $out.Add('  sets = {'); $body | ForEach-Object { $out.Add($_) }; $out.Add('  },'); $changed++ }
      $i++; continue
    }

    # Multi-line block: `  sets = {` ... `  },` (whitespace-tolerant close).
    if ($line -match '^\s*sets\s*=\s*\{\s*$') {
      $j = $i + 1
      while ($j -lt $lines.Count -and $lines[$j] -notmatch '^\s*\}\s*,\s*$') { $j++ }
      $orig = if ($j -gt $i + 1) { $lines[($i + 1)..($j - 1)] } else { @() }
      $body = Get-SetsBody $curId $curDiff

      # Per-group guard: don't let a populated tier (>=10 sets) lose more than half
      # its entries in one refresh — almost always a partial download, not a real
      # change. Leave that group as written and warn.
      if ($null -ne $body) {
        $origN = @($orig | Where-Object { $_ -match '^\s*\{\s*id\s*=\s*\d+' }).Count
        $newN  = @($body | Where-Object { $_ -match '^\s*\{\s*id\s*=\s*\d+' }).Count
        if ($origN -ge 10 -and $newN -lt ($origN / 2)) {
          Write-Warning "Group $curId '$curName' would shrink $origN -> $newN sets (>50%) — left unchanged."
          $body = $null
        }
      }

      if ($null -eq $body) {
        for ($k = $i; $k -le $j; $k++) { $out.Add($lines[$k]) }   # leave unchanged
      } else {
        $out.Add('  sets = {'); $body | ForEach-Object { $out.Add($_) }; $out.Add('  },')
        if (($orig -join "`n") -ne ($body -join "`n")) { $changed++ }
      }
      $i = $j + 1; continue
    }

    $out.Add($line); $i++
  }

  $origSets += @($lines | Where-Object { $_ -match '^\s*\{\s*id\s*=\s*\d+' }).Count
  $newSets  += @($out   | Where-Object { $_ -match '^\s*\{\s*id\s*=\s*\d+' }).Count
  $results  += @{ Path = $file; Raw = $raw; Eol = $eol; Out = $out }
}

# Guard: refuse a mass deletion of set entries (summed across both body files).
# Catches partial downloads where groups come back with missing classes.
$floor = [math]::Floor($origSets * (1 - $MaxDeletePct / 100))
if ($origSets -gt 0 -and $newSets -lt $floor) {
  throw "Refusing to write: set entries would drop $origSets -> $newSets (more than $MaxDeletePct%). Likely incomplete wago data — aborting."
}

# Stamp the source build as a comment — but only when the data actually changed, so an
# unchanged weekly run produces no diff (and no PR) over a build bump alone. The stamp
# lives in the file that already carries it (sets.lua); the other body file has none.
if ($changed -gt 0) {
  $date = if ($buildDate) { ", $buildDate" } else { '' }
  $stamp = "-- Generated from wago.tools TransmogSet (product $Product, build $Build$date) by tools/update-sets.ps1."
  $stamped = $false
  foreach ($r in $results) {
    $rOut = $r.Out
    for ($k = 0; $k -lt $rOut.Count; $k++) {
      if ($rOut[$k] -match '^-- Generated from wago\.tools TransmogSet') { $rOut[$k] = $stamp; $stamped = $true; break }
    }
    if ($stamped) { break }
  }
  if (-not $stamped) {
    $rOut = $results[0].Out
    $anchor = 0
    for ($k = 0; $k -lt $rOut.Count; $k++) { if ($rOut[$k] -match '^local tinsert = tinsert\s*$') { $anchor = $k + 1; break } }
    $rOut.Insert($anchor, $stamp)
  }
}

foreach ($r in $results) { $r.NewText = ($r.Out -join $r.Eol) }
$anyChange = @($results | Where-Object { $_.NewText -ne $_.Raw }).Count -gt 0

if ($Check) {
  if ($anyChange) { Write-Host "sets data is OUT OF DATE ($changed group(s) would change)." -ForegroundColor Yellow; exit 1 }
  Write-Host 'sets data is up to date.' -ForegroundColor Green; exit 0
}

if ($anyChange) {
  foreach ($r in $results) {
    if ($r.NewText -ne $r.Raw) {
      [System.IO.File]::WriteAllText($r.Path, $r.NewText, [System.Text.UTF8Encoding]::new($false))
      Write-Host "Updated $($r.Path)." -ForegroundColor Green
    }
  }
  Write-Host "$changed group(s) changed." -ForegroundColor Green
} else {
  Write-Host 'No changes — sets data already current.' -ForegroundColor Green
}
