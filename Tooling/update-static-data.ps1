<#
.SYNOPSIS
  Regenerate apps/warbandeer-desktop/src-tauri/data/static-data.json — the suite's
  offline lookup layer — from live wago.tools DB2 data.

.DESCRIPTION
  The desktop app ships as a single portable exe and never talks to the network, so
  anything it needs to render beyond raw SavedVariables has to be baked in at build
  time. This generator produces that bundle.

  Scope is what the ADDON does not already persist, not everything DB2 offers:

    * CurrencyTypes — SavedVariables store a currency amount keyed by id and nothing
      else, and there is no Blizzard REST equivalent (the Game Data API has no
      currency endpoint at all), so this one is wago-only whatever the app later
      decides about credentials. Shipped alongside it is currencyFields, the broker's
      field-name -> id map parsed out of the addon source, without which a save's
      amounts cannot be joined to the table at all (nazumods/wow#884).
    * Achievement — data/achievements.lua deliberately snapshots only `completed` +
      `wasEarnedByMe`, leaving name/points/icon to be resolved here rather than
      duplicated into every save. Filtered to the ids Warbandeer actually tracks.

  Everything else the desktop app needs is persisted by the addon itself (title
  catalog, mastery passive text, pet species, reputations), so it is deliberately
  not bundled. Currency display metadata is NOT among them — it comes from the
  CurrencyTypes table above; nor is keystone, whose dungeon name the addon resolves
  live at render time rather than persisting. Adding a table later means extending
  the fetch below, not reworking this file. See UPDATING-static-data.md in this folder.

  Two wago endpoints drive it:
    * /db2/<table>/csv?build=<b> — the table itself, pinned to a real product build
      (the bare /csv endpoint serves the newest build across ALL products, including
      the PTR, so the build is always pinned explicitly).
    * /api/files?search=interface/icons/ — the listfile slice mapping FileDataID ->
      path. Both tables store an icon FileDataID, and a bare FileDataID is not
      renderable outside the client; the icon NAME is. There is no per-FileDataID
      lookup (?search= matches on path), so the whole icons map is fetched once and
      cached — see -CacheDir.

  A bare icon name is still not something a browser can draw, so this script ALSO packs
  the referenced icon images into a second artifact, icons.bin, embedded the same way
  (nazumods/wow#842). The images are fetched HERE, at generation time, from the Wowhead
  CDN — the shipped app never talks to the network, which is the whole reason the bundle
  is embedded in the first place. Only the ~440 icons the two tables actually reference
  are packed, not all of interface/icons/.

  The output carries NO generation timestamp, only the build it came from. A rerun
  against an unchanged build must produce a byte-identical file, or the scheduled
  refresh would open a PR every week with an empty diff. icons.bin holds the same
  property: entries are name-sorted, and a name already in the previous blob is reused
  rather than refetched, so an unchanged icon set reproduces the identical file at no
  download cost.

.PARAMETER OutFile      Bundle path. Defaults to ../src-tauri/data/static-data.json.
.PARAMETER IconFile     Packed icon blob path. Defaults to ../src-tauri/data/icons.bin.
.PARAMETER CatalogFile  Lua file whose achievement ids the Achievement extract is filtered to.
.PARAMETER CurrencyFile Lua file declaring the currency broker's field -> currency id mapping.
.PARAMETER Product      wago product. 'wow' = live retail. 'wow_classic_beta' is a shared bucket of several
                        Classic betas since 2019 -- WoW: Forever's 1.60 builds among them -- so pair it with
                        -VersionPrefix or -Build.
.PARAMETER Build        Optional client build (e.g. 12.0.7.68453), pinned outright. Omit for the newest.
.PARAMETER VersionPrefix Optional version family to pick the newest build from (e.g. '1.60.' for Forever;
                        keep the trailing dot). Ignored when -Build is given.
.PARAMETER CacheDir     Reuse downloaded responses instead of refetching (wago politeness).
.PARAMETER Check        Don't write; exit 1 if either artifact would change (CI staleness gate).

.EXAMPLE
  pwsh ./update-static-data.ps1
.EXAMPLE
  pwsh ./update-static-data.ps1 -Check
.EXAMPLE
  pwsh ./update-static-data.ps1 -Product wow_classic_beta -VersionPrefix 1.60.   # newest Forever beta
#>
[CmdletBinding()]
param(
  # The bundle lives with its embedding consumer, not with this script: the desktop app
  # compiles it in via include_str!, so it must sit under apps/warbandeer-desktop. The
  # generator lives here because it serves more than that one app (wow-companion consumes
  # the published release) and because anything under apps/warbandeer-desktop/ triggers
  # app-release.yml — a generator edit must not cut a desktop release.
  [string]$OutFile = (Join-Path $PSScriptRoot '..' 'apps' 'warbandeer-desktop' 'src-tauri' 'data' 'static-data.json'),
  # Sits beside the bundle for the same reason, and is embedded the same way (include_bytes!).
  [string]$IconFile = (Join-Path $PSScriptRoot '..' 'apps' 'warbandeer-desktop' 'src-tauri' 'data' 'icons.bin'),
  # The achievement extract is filtered to the ids Warbandeer's views actually track, which
  # this file already exists to declare ("single source of truth for the achievement ids
  # Warbandeer's views track"). Filtering keeps a 13.8k-row / 2 MB table down to a few KB;
  # the coupling is kept honest by the achievementcatalog.id rule in lint-stale-ids.ps1.
  [string]$CatalogFile = (Join-Path $PSScriptRoot '..' 'Warbandeer_Characters' 'data' 'achievementcatalog.lua'),
  # SavedVariables key toon.currency by this broker's hand-written FIELD NAMES, never by
  # currency id, so the map between the two lives here and nowhere else — see the parse below.
  [string]$CurrencyFile = (Join-Path $PSScriptRoot '..' 'Warbandeer_Characters' 'data' 'currency.lua'),
  [string]$Product = 'wow',
  [string]$Build,
  [string]$VersionPrefix,
  [string]$CacheDir,
  [int]$MinRows = 1200,     # abort if CurrencyTypes returns fewer (incomplete download)
  [int]$MinAchievementRows = 10000, # abort if Achievement returns fewer (incomplete download)
  [int]$MinIcons = 20000,   # abort if the icons listfile looks truncated
  [int]$MaxDeletePct = 5,   # abort if regeneration would drop more than this % of either table
  [int]$MaxUnresolvedPct = 5, # abort if this % of REAL icon ids miss the listfile (see below)
  # 36x36. The app draws these at ~16-18px, so 'medium' is already 2x for HiDPI; 'large'
  # (56x56) doubles the packed size for nothing visible.
  [ValidateSet('small', 'medium', 'large')]
  [string]$IconSize = 'medium',
  [int]$MaxIconMissPct = 5, # abort if this % of referenced icon names fail to download
  [switch]$Check
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
# Identify ourselves to wago.tools on every request (same UA as the Collected generator
# and Tooling/lint-stale-ids.ps1), so the suite's automated traffic is attributable.
$PSDefaultParameterValues['Invoke-WebRequest:UserAgent'] = 'Warbandeer-suite-ci (github.com/nazumods/wow)'

# Columns this generator reads, per table. A DB2 rename must abort loudly rather than
# silently emitting a bundle full of nulls — the whole point of pinning a schema assertion.
$RequiredColumns = @{
  CurrencyTypes = @('ID', 'Name_lang', 'InventoryIconFileID', 'MaxQty', 'Quality')
  Achievement   = @('ID', 'Title_lang', 'Points', 'IconFileID')
}

function Assert-Columns($rows, [string]$table) {
  # `$rows[0]` throws on an empty result under strict mode, which would hide the real message below.
  $first = $rows | Select-Object -First 1
  $have = if ($first) { $first.PSObject.Properties.Name } else { @() }
  foreach ($col in $RequiredColumns[$table]) {
    if ($col -notin $have) {
      throw "$table CSV is missing the '$col' column — DB2 schema changed, aborting."
    }
  }
}

# The body of the Lua table assigned at the first occurrence of $Anchor: strip line comments,
# then brace-match from the first '{'. Both Lua parses below (the broker's `Currency.fields`,
# the catalog's `checklist`) feed on this — one scanner, so a Lua-shape change is fixed once.
function Get-LuaTableBody([string]$Text, [string]$Anchor, [string]$File) {
  $at = $Text.IndexOf($Anchor)
  if ($at -lt 0) { throw "No ``$Anchor`` table in $File — the file's shape changed, aborting." }
  $body = [regex]::Replace($Text.Substring($at), '--[^\r\n]*', '')
  $open = $body.IndexOf('{')
  $depth = 0
  for ($i = $open; $i -lt $body.Length; $i++) {
    if ($body[$i] -eq '{') { $depth++ }
    elseif ($body[$i] -eq '}') {
      $depth--
      if ($depth -eq 0) { return $body.Substring($open + 1, $i - $open - 1) }
    }
  }
  throw "Unbalanced braces in $File's $Anchor table, aborting."
}

function Get-Cached([string]$key, [string]$url, [int]$timeoutSec) {
  if ($CacheDir) {
    $null = New-Item -ItemType Directory -Force -Path $CacheDir
    $path = Join-Path $CacheDir "$key.cache"
    if (Test-Path $path) {
      Write-Host "Cached  $key" -ForegroundColor DarkGray
      return (Get-Content -LiteralPath $path -Raw)
    }
  }
  Write-Host "Fetching $url" -ForegroundColor Cyan
  $content = (Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec $timeoutSec -ErrorAction Stop).Content
  if ($CacheDir) { [System.IO.File]::WriteAllText($path, $content, [System.Text.UTF8Encoding]::new($false)) }
  return $content
}

# --- Packed icon blob ------------------------------------------------------
# One file rather than a directory of images, because the consumer embeds it with a single
# include_bytes! and a sidecar directory would break the single-portable-exe property.
#
#   magic  "WBICON1\0"                                              8 bytes
#   count  u32                                                      little-endian
#   index  count x { nameLen u16, name utf8, offset u32, len u32 }   sorted by name
#   data   concatenated JPEG bytes
#
# A len of 0 means "referenced, but the CDN has no image under that name" — recorded rather
# than omitted so a rerun doesn't retry the same dead names, and so -Check stays a pure byte
# comparison once the name set has settled. The consumer renders that the same as icon:null.
$IconMagic = [byte[]]@(0x57, 0x42, 0x49, 0x43, 0x4F, 0x4E, 0x31, 0x00)

function Read-IconBlob([string]$path) {
  $map = @{}
  if (-not (Test-Path -LiteralPath $path)) { return $map }
  $bytes = [System.IO.File]::ReadAllBytes($path)
  if ($bytes.Length -lt ($IconMagic.Length + 4)) { return $map }
  for ($i = 0; $i -lt $IconMagic.Length; $i++) {
    # An unrecognised blob is treated as absent: every icon is refetched and the file is
    # rewritten in the current format, which is what a format bump wants to happen.
    if ($bytes[$i] -ne $IconMagic[$i]) { return @{} }
  }
  $reader = [System.IO.BinaryReader]::new([System.IO.MemoryStream]::new($bytes, $false))
  try {
    $null = $reader.ReadBytes($IconMagic.Length)
    $count = $reader.ReadUInt32()
    for ($i = 0; $i -lt $count; $i++) {
      $nameLen = $reader.ReadUInt16()
      $name = [System.Text.Encoding]::UTF8.GetString($reader.ReadBytes($nameLen))
      $offset = $reader.ReadUInt32()
      $len = $reader.ReadUInt32()
      # A truncated or otherwise inconsistent blob is discarded WHOLE rather than yielding
      # empty entries: an empty entry means "the CDN has no such icon", and quietly
      # inventing those would refetch nothing and rewrite the same broken file forever.
      if ($offset + $len -gt $bytes.Length) { return @{} }
      # Statements, not an `if` expression: the pipeline unrolls an empty array out of an expression to $null,
      # and a zero-length entry ("the CDN has no such icon") must stay a byte[] so `.Length` works in strict mode.
      if ($len -eq 0) { $map[$name] = [byte[]]@() } else { $map[$name] = [byte[]]$bytes[$offset..($offset + $len - 1)] }
    }
  } finally { $reader.Dispose() }
  return $map
}

function New-IconBlob([string[]]$names, [hashtable]$images) {
  $stream = [System.IO.MemoryStream]::new()
  $writer = [System.IO.BinaryWriter]::new($stream)
  try {
    $writer.Write($IconMagic)
    $writer.Write([uint32]$names.Count)
    # Index entries are fixed-width apart from the name, so the data section's start is known
    # before any of it is written — no second pass needed to backfill offsets.
    $offset = $IconMagic.Length + 4
    foreach ($n in $names) { $offset += 2 + [System.Text.Encoding]::UTF8.GetByteCount($n) + 8 }
    foreach ($n in $names) {
      $nameBytes = [System.Text.Encoding]::UTF8.GetBytes($n)
      $len = ([byte[]]$images[$n]).Length
      $writer.Write([uint16]$nameBytes.Length)
      $writer.Write($nameBytes)
      $writer.Write([uint32]$offset)
      $writer.Write([uint32]$len)
      $offset += $len
    }
    foreach ($n in $names) {
      # Cast every time: BinaryWriter.Write picks its overload off the STATIC type, and an
      # Object[] of bytes silently takes a different one instead of writing the image.
      $data = [byte[]]$images[$n]
      if ($data.Length -gt 0) { $writer.Write($data) }
    }
    $writer.Flush()
    # Comma operator throughout this script's binary paths: a bare `return $bytes` is unrolled
    # by the pipeline into individual bytes and reassembled as Object[], which then loses the
    # BinaryWriter overload above.
    return , $stream.ToArray()
  } finally { $writer.Dispose() }
}

function Get-IconImage([string]$name) {
  # Escaped, because not every icon name is url-safe: the listfile carries a handful with
  # literal spaces ("ui_majorfaction_ vines"). Those happen to have no image at the source
  # today, but the request has to be well-formed for the day one of them does.
  $url = "https://wow.zamimg.com/images/wow/icons/$IconSize/$([uri]::EscapeDataString($name)).jpg"
  try {
    $body = (Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec 60 -ErrorAction Stop).Content
  } catch {
    # A 404 is the ONE expected miss — the CDN genuinely carries no image under this name (the
    # spaced names above are all 404s today). Record it as a zero-length entry: a real, permanent
    # absence a rerun should not retry.
    # (`Response` is absent from a transport exception, hence the PSObject lookup under strict mode.)
    $response = $_.Exception.PSObject.Properties['Response']
    if ($response -and $response.Value -and $response.Value.StatusCode.value__ -eq 404) { return , [byte[]]@() }
    # Anything else — a 5xx, a 429, a timeout, a DNS/connection failure with no response at all —
    # is a TRANSPORT problem, not a missing icon. Baking it as a zero-length entry would poison
    # this name permanently: Read-IconBlob reuses zero-length entries without retrying, and a
    # sub-threshold handful slips under MaxIconMissPct. Fail the whole run loudly and let the
    # operator rerun rather than shipping a hole (nazumods/wow#889).
    throw "Icon fetch for '$name' failed (not a 404), aborting rather than baking an empty entry: $($_.Exception.Message)"
  }
  if ($body -isnot [byte[]]) { throw "Expected image bytes for $name, got $($body.GetType().Name)." }
  # JPEG SOI. The CDN answers a missing icon with an HTML error page on some edges, and
  # packing that as an image would fail silently at render time instead of here.
  if ($body.Length -lt 2 -or $body[0] -ne 0xFF -or $body[1] -ne 0xD8) { return , [byte[]]@() }
  return , $body
}

# The wago /api/builds entry to pull. An explicit -Build is pinned outright (and wins over
# -VersionPrefix). Otherwise the NEWEST BY DATE, optionally within a version family -- never the
# first listed: /api/builds is not newest-first for every product. wow_classic_beta, a shared bucket of
# several Classic betas since 2019 (1.13, 2.5, 3.4, 4.4, 5.5 and WoW: Forever's 1.60 on 2026-10-14), lists
# whole families one after another, so its first entry is a 2025 MoP Classic build (each family is
# newest-first).
# $VersionPrefix keeps its trailing dot ('1.60.' does not match '1.600.').
function Select-WagoBuild($List, [string]$Build, [string]$VersionPrefix, [string]$Product = '') {
  if ($Build) {
    $pinned = $List | Where-Object { $_.version -eq $Build } | Select-Object -First 1
    if (-not $pinned) { throw "wago.tools has no build '$Build' for product '$Product'." }
    return $pinned
  }
  $builds = $List
  if ($VersionPrefix) {
    $builds = $builds | Where-Object { $_.version.StartsWith($VersionPrefix, [System.StringComparison]::Ordinal) }
  }
  # Compared as dates, not as text: created_at is "yyyy-MM-dd HH:mm:ss" today, but the cast keeps
  # the order right if wago ever switches to another format (ISO-8601 'T'/'Z' sorts after ' ' as text).
  $newest = $builds | Sort-Object { [datetime]$_.created_at } -Descending | Select-Object -First 1
  if (-not $newest) {
    $family = if ($VersionPrefix) { " whose version starts with '$VersionPrefix'" } else { '' }
    throw "wago.tools has no '$Product' build$family."
  }
  return $newest
}

# --- 1. Resolve the build to pull ------------------------------------------
$all = (Get-Cached 'builds' 'https://wago.tools/api/builds' 60) | ConvertFrom-Json
$list = if ($all.PSObject.Properties[$Product]) { $all.$Product }
if (-not $list) { throw "wago.tools has no builds for product '$Product'." }
$match = Select-WagoBuild $list $Build $VersionPrefix $Product
$Build = $match.version
$buildDate = ($match.created_at -split ' ')[0]
Write-Host "Using $Product build $Build $buildDate" -ForegroundColor Cyan

# --- 2. CurrencyTypes ------------------------------------------------------
$rows = (Get-Cached "CurrencyTypes-$Build" "https://wago.tools/db2/CurrencyTypes/csv?build=$Build" 120) | ConvertFrom-Csv
if (-not $rows) { throw 'No rows returned from wago.tools (CurrencyTypes).' }
Assert-Columns $rows 'CurrencyTypes'
if ($rows.Count -lt $MinRows) {
  throw "CurrencyTypes returned only $($rows.Count) rows (< MinRows $MinRows) — likely an incomplete download, aborting."
}

# --- 2b. The currency broker's field -> id map -----------------------------
# A save keys toon.currency by the broker's hand-written FIELD NAMES ("HeroDawncrest"), while
# this bundle keys currencies by id ("3445"), and nothing in SavedVariables carries the mapping
# between them (nazumods/wow#884). That is exactly the gap achievementGroups exists to close —
# a reader with no client cannot reconstruct it — so it is closed the same way: emitted from the
# one file that already declares it, guarded by the currency.id rule in lint-stale-ids.ps1.
#
# ORDER AND LABELS ARE DELIBERATELY NOT EMITTED, as with achievementGroups. In game those live
# in the VIEWS (Warbandeer/views/summaryCol/*.lua, ordered by the .toc), not in the broker, and
# a consumer owns its own presentation the same way. `gold` is likewise absent on purpose: it is
# GetMoney() in copper, not a currency id.
#
# Brace-matched per entry rather than regexed flat, and the id match refuses a preceding dot or
# word character: every get/eventFilter closure references `self.id`, and the entry bodies carry
# bare numbers (100, 600, 8) that a flat \d+ sweep would happily read as currency ids.
$fieldsBody = Get-LuaTableBody -Text (Get-Content -LiteralPath $CurrencyFile -Raw) `
  -Anchor 'Currency.fields' -File $CurrencyFile

$currencyFields = [ordered]@{}
$depth = 0
$entryName = $null
$entryStart = 0
for ($i = 0; $i -lt $fieldsBody.Length; $i++) {
  $ch = $fieldsBody[$i]
  if ($ch -eq '{') {
    if ($depth -eq 0) {
      $m = [regex]::Match($fieldsBody.Substring(0, $i), '(\w+)\s*=\s*\z')
      $entryName = if ($m.Success) { $m.Groups[1].Value } else { $null }
      $entryStart = $i + 1
    }
    $depth++
  } elseif ($ch -eq '}') {
    $depth--
    if ($depth -eq 0 -and $entryName) {
      $idMatch = [regex]::Match($fieldsBody.Substring($entryStart, $i - $entryStart), '(?<![.\w])id\s*=\s*(\d+)')
      if ($idMatch.Success) { $currencyFields[$entryName] = [int]$idMatch.Groups[1].Value }
      $entryName = $null
    }
  }
}
if ($currencyFields.Count -eq 0) {
  throw "No currency field ids parsed from $CurrencyFile — the broker's shape changed, aborting."
}

# --- 3. Achievement, filtered to the ids Warbandeer tracks -----------------
# Parsing starts at the `ns.AchievementCatalog` assignment on purpose: the file's only
# other digits are the `select(2, ...)` addon-namespace import, whose `2` would otherwise
# be picked up as achievement id 2. Lua line comments are stripped first so the ids
# annotated in trailing comments can't leak in either.
$catalogText = Get-Content -LiteralPath $CatalogFile -Raw
$catalogBody = $catalogText.Substring($catalogText.IndexOf('ns.AchievementCatalog'))
$catalogBody = [regex]::Replace($catalogBody, '--[^\r\n]*', '')
$trackedIds = @([regex]::Matches($catalogBody, '\d+') | ForEach-Object { [int]$_.Value } | Sort-Object -Unique)
if ($trackedIds.Count -eq 0) {
  throw "No achievement ids parsed from $CatalogFile — the catalog's shape changed, aborting."
}

# The per-expansion GROUPING, for consumers that render the Overview checklist (nazumods/wow#731).
# The flat id set above is enough to filter the DB2 extract, but a reader with no client cannot
# reconstruct which ids belong to which expansion, and that is exactly what the checklist column
# is. Emitted from this same file so there is one source of truth, guarded by the existing
# achievementcatalog.id rule in lint-stale-ids.ps1.
#
# ORDER AND LABELS ARE DELIBERATELY NOT EMITTED. In game they live in the VIEW
# (Warbandeer/views/Overview.lua's EXPANSIONS table: midnight, then The War Within, then
# Dragonflight), not in the catalog — a consumer owns its own presentation the same way.
#
# Brace-matched rather than regexed: `checklist` holds sub-tables, so a non-greedy `\{.*?\}`
# would stop at the first expansion's closing brace.
$checklistBody = Get-LuaTableBody -Text $catalogBody -Anchor 'checklist' -File $CatalogFile

$achievementGroups = [ordered]@{}
foreach ($m in [regex]::Matches($checklistBody, '(\w+)\s*=\s*\{([^{}]*)\}')) {
  $ids = @([regex]::Matches($m.Groups[2].Value, '\d+') | ForEach-Object { [int]$_.Value })
  if ($ids.Count -gt 0) { $achievementGroups[$m.Groups[1].Value] = $ids }
}
if ($achievementGroups.Count -eq 0) {
  throw "No expansion groups parsed from $CatalogFile's checklist — the catalog's shape changed, aborting."
}

$achRows = (Get-Cached "Achievement-$Build" "https://wago.tools/db2/Achievement/csv?build=$Build" 300) | ConvertFrom-Csv
if (-not $achRows) { throw 'No rows returned from wago.tools (Achievement).' }
Assert-Columns $achRows 'Achievement'
if ($achRows.Count -lt $MinAchievementRows) {
  throw "Achievement returned only $($achRows.Count) rows (< MinAchievementRows $MinAchievementRows) — likely an incomplete download, aborting."
}

# --- 4. FileDataID -> icon name -------------------------------------------
# One bulk fetch (~2 MB); there is no per-id endpoint. Names are stored bare
# ('inv_misc_coin_01') — the identity WoW itself uses — not the full blp path.
$icons = (Get-Cached 'icons' 'https://wago.tools/api/files?search=interface/icons/' 300) | ConvertFrom-Json -AsHashtable
if (-not $icons -or $icons.Count -lt $MinIcons) {
  throw "The icons listfile returned only $($icons.Count) entries (< MinIcons $MinIcons) — incomplete download, aborting."
}

function Resolve-IconName([string]$fileDataId) {
  $path = $icons[$fileDataId]
  if (-not $path) { return $null }
  return [System.IO.Path]::GetFileNameWithoutExtension($path)
}

# --- 5. Build the bundle ---------------------------------------------------
# Sorted by numeric id so the emitted JSON is stable across runs.
$currencies = [ordered]@{}
# Two very different reasons an icon comes out null, tracked apart on purpose:
#   noIconData — InventoryIconFileID is 0, i.e. DB2 has no icon for this currency.
#                Expected and benign; the majority of rows (mostly internal/retired
#                currencies) are like this.
#   unresolved — a REAL FileDataID that the listfile slice didn't cover. A handful is
#                normal (brand-new assets whose names aren't in the community listfile
#                yet), but a spike means the icons fetch is wrong — hence the guard.
$noIconData = 0
$unresolved = 0
foreach ($r in ($rows | Sort-Object { [int]$_.ID })) {
  $id = 0
  if (-not [int]::TryParse($r.ID, [ref]$id) -or $id -le 0) { continue }
  $name = $r.Name_lang.Trim()
  # Unnamed rows are internal placeholders — nothing to look up, so nothing to ship.
  if (-not $name) { continue }

  $fdid = 0; [void][int]::TryParse($r.InventoryIconFileID, [ref]$fdid)
  $icon = if ($fdid -gt 0) { Resolve-IconName $r.InventoryIconFileID } else { $null }
  if ($fdid -le 0) { $noIconData++ } elseif (-not $icon) { $unresolved++ }

  $maxQty = 0; [void][int]::TryParse($r.MaxQty, [ref]$maxQty)
  $quality = 0; [void][int]::TryParse($r.Quality, [ref]$quality)

  $currencies["$id"] = [ordered]@{
    name    = $name
    icon    = $icon
    maxQty  = $maxQty
    quality = $quality
  }
}
if ($currencies.Count -eq 0) { throw 'No named currencies resolved — aborting rather than writing an empty bundle.' }

# A broker field pointing at an id this build doesn't know is a STALE BROKER ENTRY, the same
# failure the tracked-achievement guard catches: shipping it would render a nameless, iconless
# column. Validated against what actually ships rather than the raw CSV, so an id that exists
# but was dropped for having no name is caught too. Collected so the message names every
# offender at once.
$staleFields = @(
  $currencyFields.GetEnumerator() |
    Where-Object { -not $currencies.Contains([string]$_.Value) } |
    ForEach-Object { "$($_.Key)=$($_.Value)" }
)
if ($staleFields.Count -gt 0) {
  throw "$($staleFields.Count) currency broker field(s) name an id absent from CurrencyTypes at build $Build — a stale entry in $CurrencyFile, aborting: $($staleFields -join ', ')"
}

# Guard the icon join specifically: rows that DO carry a FileDataID should almost all
# resolve. If they stop resolving, the listfile fetch changed shape and every icon in
# the bundle is about to go null — catch that here rather than in the app.
$withIcon = $currencies.Count - $noIconData
if ($withIcon -gt 0) {
  $unresolvedPct = [math]::Round(($unresolved / $withIcon) * 100, 2)
  if ($unresolvedPct -gt $MaxUnresolvedPct) {
    throw "$unresolvedPct% of currency icon ids missed the listfile ($unresolved/$withIcon, max $MaxUnresolvedPct%) — the icons fetch looks wrong, aborting."
  }
}

# Achievement extract, restricted to the tracked ids and keyed the same way as currencies.
# Unlike currencies, the icon here is not merely nice-to-have: the desktop app has no other
# way to draw an achievement, since data/achievements.lua persists only completed/earned bits.
$achById = @{}
foreach ($r in $achRows) {
  $id = 0
  if ([int]::TryParse($r.ID, [ref]$id) -and $id -gt 0) { $achById[$id] = $r }
}
$achievements = [ordered]@{}
$achNoIconData = 0
$achUnresolved = 0
$missingIds = @()
foreach ($id in $trackedIds) {
  $r = $achById[$id]
  # A tracked id absent from DB2 is a STALE CATALOG ENTRY, not missing data — shipping it as
  # a hole would render a nameless row in the app. Collected and thrown together below so the
  # message names every offender at once rather than failing on the first.
  if (-not $r) { $missingIds += $id; continue }

  $fdid = 0; [void][int]::TryParse($r.IconFileID, [ref]$fdid)
  $icon = if ($fdid -gt 0) { Resolve-IconName $r.IconFileID } else { $null }
  if ($fdid -le 0) { $achNoIconData++ } elseif (-not $icon) { $achUnresolved++ }

  $points = 0; [void][int]::TryParse($r.Points, [ref]$points)

  $achievements["$id"] = [ordered]@{
    name   = $r.Title_lang.Trim()
    icon   = $icon
    points = $points
  }
}
if ($missingIds.Count -gt 0) {
  throw "$($missingIds.Count) tracked achievement id(s) are absent from Achievement.db2 at build $Build — a stale catalog entry in $CatalogFile, aborting: $($missingIds -join ', ')"
}

# Deletion guard: a schema shift or a bad build can silently gut a table. Compare against
# what we already ship and refuse a large drop, per table.
if (Test-Path -LiteralPath $OutFile) {
  $prev = (Get-Content -LiteralPath $OutFile -Raw) | ConvertFrom-Json
  foreach ($t in @(
    @{ label = 'currencies';   prev = $prev.PSObject.Properties['currencies']?.Value;   now = $currencies.Count }
    @{ label = 'achievements'; prev = $prev.PSObject.Properties['achievements']?.Value; now = $achievements.Count }
  )) {
    # A table absent from the previous bundle is a newly added one, not a 100% deletion.
    if (-not $t.prev) { continue }
    $prevCount = @($t.prev.PSObject.Properties).Count
    if ($prevCount -le 0) { continue }
    $dropPct = [math]::Round((($prevCount - $t.now) / $prevCount) * 100, 2)
    if ($dropPct -gt $MaxDeletePct) {
      throw "Regeneration would drop $dropPct% of $($t.label) ($prevCount -> $($t.now), max $MaxDeletePct%) — aborting."
    }
  }
}

# --- 6. Pack the referenced icons -----------------------------------------
# Scoped to the names the two tables actually reference — a few hundred, not the tens of
# thousands under interface/icons/. Both tables share the pool (an achievement and a currency
# can carry the same icon), so it is deduped across them and packed once.
$iconNames = @(
  ($currencies.Values.icon + $achievements.Values.icon) |
    Where-Object { $_ } | Sort-Object -Unique
)
$haveIcons = Read-IconBlob $IconFile
$iconImages = @{}
$fetched = 0
$iconMisses = @()
foreach ($n in $iconNames) {
  if ($haveIcons.ContainsKey($n)) { $iconImages[$n] = $haveIcons[$n] }
  else { $iconImages[$n] = Get-IconImage $n; $fetched++ }
  if ($iconImages[$n].Length -eq 0) { $iconMisses += $n }
}
if ($iconNames.Count -gt 0) {
  # Mirrors the MaxUnresolvedPct guard on the listfile join: a handful of names the CDN has
  # never carried is normal, a spike means the fetch itself broke and the next release would
  # ship a blob full of holes.
  $missPct = [math]::Round(($iconMisses.Count / $iconNames.Count) * 100, 2)
  if ($missPct -gt $MaxIconMissPct) {
    throw "$missPct% of referenced icons failed to download ($($iconMisses.Count)/$($iconNames.Count), max $MaxIconMissPct%) — the icon CDN fetch looks wrong, aborting."
  }
}
$iconBlob = New-IconBlob $iconNames $iconImages
$iconExisting = if (Test-Path -LiteralPath $IconFile) { [System.IO.File]::ReadAllBytes($IconFile) } else { $null }
$iconStale = ($null -eq $iconExisting) -or (-not [System.Linq.Enumerable]::SequenceEqual([byte[]]$iconBlob, [byte[]]$iconExisting))

# No generatedAt: the bundle must be byte-identical for an unchanged build so the
# scheduled refresh only opens a PR when the DATA moved.
$bundle = [ordered]@{
  source       = 'wago.tools'
  generator    = 'Tooling/update-static-data.ps1'
  product      = $Product
  build        = $Build
  buildDate    = $buildDate
  currencies   = $currencies
  # Which of the currency broker's field names maps to which id above. Without it a reader of a
  # save has amounts keyed by a name this bundle knows nothing about (see the parse above).
  currencyFields = $currencyFields
  achievements = $achievements
  # Which tracked ids belong to which expansion. Keyed by the catalog's own expansion key, in
  # the order they appear in achievementcatalog.lua — the CONSUMER owns display order and
  # labels, exactly as the in-game view does (see the parse above).
  achievementGroups = $achievementGroups
}

# ConvertTo-Json emits CRLF on Windows and LF on Linux. The scheduled refresh runs on
# ubuntu while regeneration is usually done on Windows, so without normalising, every
# CI run would "change" the whole file. Force LF and compare LF-normalised.
$json = (($bundle | ConvertTo-Json -Depth 6) -replace "`r`n", "`n") + "`n"
$existing = if (Test-Path -LiteralPath $OutFile) { (Get-Content -LiteralPath $OutFile -Raw) -replace "`r`n", "`n" } else { $null }

Write-Host "$($currencies.Count) currencies — $noIconData carry no icon in DB2, $unresolved icon ids missed the listfile." -ForegroundColor Cyan
Write-Host "$($currencyFields.Count) broker currency fields mapped to ids from $(Split-Path -Leaf $CurrencyFile)." -ForegroundColor Cyan
Write-Host "$($achievements.Count) achievements of $($trackedIds.Count) tracked — $achNoIconData carry no icon in DB2, $achUnresolved icon ids missed the listfile." -ForegroundColor Cyan

$packedBytes = ($iconNames | ForEach-Object { $iconImages[$_].Length } | Measure-Object -Sum).Sum
Write-Host "$($iconNames.Count) distinct icons packed, $fetched newly downloaded, $($iconMisses.Count) unavailable — $([math]::Round($packedBytes / 1KB)) KB of images." -ForegroundColor Cyan

$jsonStale = $json -ne $existing

if ($Check) {
  if ($jsonStale -or $iconStale) {
    $what = @(if ($jsonStale) { 'static-data.json' }; if ($iconStale) { 'icons.bin' }) -join ' and '
    Write-Host "$what is STALE — rerun without -Check to regenerate." -ForegroundColor Yellow
    exit 1
  }
  Write-Host 'static-data.json and icons.bin are current.' -ForegroundColor Green
  exit 0
}

if (-not $jsonStale -and -not $iconStale) {
  Write-Host 'No changes — static-data.json and icons.bin already current.' -ForegroundColor Green
  exit 0
}

# Written independently: the icon set only moves when a currency or achievement gains, loses
# or changes an icon, so most data refreshes leave icons.bin byte-identical and out of the diff.
if ($jsonStale) {
  $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $OutFile)
  [System.IO.File]::WriteAllText($OutFile, $json, [System.Text.UTF8Encoding]::new($false))
  Write-Host "Wrote $OutFile" -ForegroundColor Green
}
if ($iconStale) {
  $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $IconFile)
  [System.IO.File]::WriteAllBytes($IconFile, $iconBlob)
  Write-Host "Wrote $IconFile" -ForegroundColor Green
}
