# Updating the transmog set data (`data/sets.lua` + `data/sets_late.lua`)

The Collected feature's set list (`ns.Sets`) is **regenerated from Blizzard's client
database** via [wago.tools](https://wago.tools). The hand-curated body is split across two
files for load time — [`../data/sets.lua`](../data/sets.lua) (Vanilla→Shadowlands, plus the
`ns.Releases`/`ns.ReleaseIcons` preamble) and [`../data/sets_late.lua`](../data/sets_late.lua)
(Dragonflight→Midnight) — and the generated mega-sets live in `sets_expand.lua` (see below).
The normal `update-sets.ps1` pass rewrites the `sets = {}` blocks in **both** body files. It
feeds both render paths:

- `/collected` (and `/collect`) — the standalone Collected window.
- `/wbc` → Collected tab — Warbandeer's `views/CollectedView.lua` (OptionalDep).

> The `tools/` folder is **maintainer-only** — excluded from the published
> CurseForge zip and from release change-detection, so editing it never ships or
> triggers a release.

> For the full map of what wago.tools exposes — every product, API endpoint, and the
> 1103-table DB2 catalog this generator pulls from — see
> [`wago-tools-reference.md`](wago-tools-reference.md).

## It's automated

`.github/workflows/update-collected-sets.yml` runs **weekly (and on demand)**: it
executes the generator against live wago data, lints the result, and — if anything
changed — opens/updates a PR (`bot/collected-set-refresh`). You just review and
merge. Trigger it manually from the Actions tab ("Run workflow") any time, e.g.
right after a patch.

> One-time repo setting: **Settings → Actions → General → Workflow permissions →
> "Allow GitHub Actions to create and approve pull requests."** Without it the
> create-PR step fails.

## What the generator does (`update-sets.ps1`)

It rewrites **only** each group's inner `sets = { ... }` block, keyed by the
group's curated `id`. Everything else — the `ns.Releases`/`ns.ReleaseIcons`
preamble, comments, and every group's `id`/`name`/`release`/`instance`/
`difficulty`/`minLevel` — is preserved byte-for-byte. Group **names are never
touched** (they carry the difficulty suffix the dressing room parses).

Two wago facts drive it:

- **ClassMask is a bitfield.** A classic tier set is one class (`1` = Warrior); a
  Raid Finder "armor type" set covers several (`35` = Warrior|Paladin|Death
  Knight, one Plate set). The mask is decomposed so a set lands in **every** class
  slot it fills, with `{}` for classes with no set.
- **Difficulty tiers share a TransmogSetGroupID.** Antorus is four groups, all
  `id = 62`, told apart by each set's `ItemNameDescriptionID`, which the
  `ItemNameDescription` table labels *Raid Finder / Normal / Heroic / Mythic*. The
  generator reads the difficulty from the group's `name` suffix — e.g.
  `... (Heroic)` — and picks the matching rows.

It is **conservative**: a group is rewritten only when it resolves confidently —
the id exists in wago **and** (the name's difficulty suffix maps to a label present
for that id, **or** the group has no suffix and the id carries a single
difficulty). Anything it can't resolve is **left exactly as written**.

When a curated `(Difficulty)` suffix doesn't match wago's label verbatim — e.g. the
Wrath `(10 Normal)` vs wago's `10 Player (Normal)` — add a `curated => wago label`
line to **`difficulty-aliases.txt`** and it resolves; no code change.

**Source build.** It pulls the latest **live retail** build (product `wow`),
resolved from `wago.tools/api/builds` and pinned explicitly — the bare `/csv`
endpoint serves the newest build across *all* products, including the PTR, which
would add unreleased sets. The build it generated from is recorded as a comment
near the top of `data/sets.lua`, e.g.:

```lua
-- Generated from wago.tools TransmogSet (product wow, build 12.0.7.68275, 2026-06-23) by tools/update-sets.ps1.
```

The stamp updates only when the set data actually changes, so a build bump alone
never produces a diff (or a PR).

| ClassMask bit | classId | Class | | ClassMask bit | classId | Class |
|---|---|---|---|---|---|---|
| 1   | 1 | Warrior | | 64   | 7  | Shaman |
| 2   | 2 | Paladin | | 128  | 8  | Mage |
| 4   | 3 | Hunter  | | 256  | 9  | Warlock |
| 8   | 4 | Rogue   | | 512  | 10 | Monk |
| 16  | 5 | Priest  | | 1024 | 11 | Druid |
| 32  | 6 | Death Knight | | 2048 | 12 | Demon Hunter |
|     |   |         | | 4096 | 13 | Evoker |

## Safety guards

**Whole-run aborts** (writes nothing, exits non-zero — the workflow fails and no PR
opens) if the data looks bad or a refresh would destroy curated data:

- the `TransmogSet` CSV is missing an expected column (an HTML error page parsed as
  CSV, or a schema change);
- fewer than `-MinRows` rows came back (default **1000** — truncated/empty download);
- `ItemNameDescription` is missing a core difficulty label (Raid Finder / Normal /
  Heroic / Mythic), which would mis-resolve difficulty tiers;
- regeneration would drop more than `-MaxDeletePct`% of the **total** set entries
  (default **5%**).

**Per-group skip** (one group only, the rest still refresh): if regenerating a
populated tier (**≥10 sets**) would cut it to **less than half** its entries — almost
always a partial download rather than a real change — that group is left as written
and logged with a warning.

Because groups that don't resolve are also left unchanged, a partial download usually
preserves data; together these guards catch the cases that would otherwise gut or
corrupt the file.

## Running it by hand

```
pwsh ./update-sets.ps1                        # latest live (wow) build
pwsh ./update-sets.ps1 -Check                 # report staleness, write nothing (exit 1 if stale)
pwsh ./update-sets.ps1 -Build 11.2.0.61871    # pin a specific client build
pwsh ./update-sets.ps1 -Product wowt          # pull a different product (e.g. PTR)
pwsh ./update-sets.ps1 -MaxDeletePct 10       # loosen the set-deletion guard (default 5)
pwsh ./update-sets.ps1 -MinRows 2000          # raise the row-floor guard (default 1000)
```

Then verify in-game — `/reload`, and check **both** `/collected` and `/wbc` →
Collected render the affected tiers with correct class icons (a misaligned icon
means a missing `{}` placeholder).

## Updating the PTR preview (`data/sets_ptr.lua`)

The **PTR PREVIEW** toggle in the Collected window lists the **upcoming** sets — on
the PTR but **not yet on live** (`wow`) -- the PTR being the **newest patch above live
across wago's two PTR products, `wowt` and `wowxptr`** (see *PTR source* below). That delta lives in
[`../data/sets_ptr.lua`](../data/sets_ptr.lua) (`ns.PtrSets` + `ns.PtrBuild`), fully
generated by the same script in **`-PtrDelta`** mode:

```
pwsh ./update-sets.ps1 -PtrDelta                 # latest live vs the newest PTR patch above live (wowt or wowxptr)
pwsh ./update-sets.ps1 -PtrDelta -Check          # report staleness, write nothing (exit 2/3 = regenerate, 0 = current)
pwsh ./update-sets.ps1 -PtrDelta -PtrBuild 12.1.0.68301 -LiveBuild 12.0.7.68275   # pin both
```

**PTR source.** wago keeps Blizzard's PTRs under two products and a patch cycle can run on
either: the 12.1.5 PTR lived on `wowxptr` (12.1.5.69594 -> 12.1.5.70340) while `wowt`
stopped at 12.1.0.69587. So the script takes each product's head (its newest build by
`created_at`, not by list position), keeps the heads whose **patch** (first three
components, compared numerically: `12.1.10` is above `12.1.9`) is **strictly above live's**,
and picks the highest patch -- a tie going to the build with the newer `created_at` (`wowt` if those are equal too). An explicit `-PtrBuild` wins
outright (even one wago lists nowhere; the header then says `[unlisted]`). When **no stream is
ahead of live** the preview is empty: the generator runs on live-vs-live and stamps
`ptr == live`, `-Check` says `No PTR stream is ahead of live (live <L>; <heads>) -- the preview is
empty, nothing to do.` and exits 0 -- never "still patch ...". The generated header names the
source product: `(live L vs PTR P [wowxptr], date)` (`[none ahead of live]` for an empty
preview); `ns.PtrBuild` itself keeps just `{ live, ptr }`.

It downloads the live + PTR `TransmogSet` tables (plus `TransmogSetGroup` for names and
`ItemNameDescription` for difficulty/variant labels), keeps the set ids present on the
PTR but absent from live, and buckets them **by (group name, label)**: a group with more
than one label splits into a row per label with a `Name (Label)` suffix — a raid becomes
Raid Finder/Normal/Heroic/Mythic rows (ordered that way), PvP becomes Gladiator/Elite/…
rows — while a single-variant set (delve, world-quest, renown) stays one bare-named row
and its armor-type group-id variants merge into it. It decomposes `ClassMask` into class
slots (first/lowest set id wins) and writes the file from scratch — `release` tagged to
the newest expansion, `instance`/`difficulty` omitted (no lockouts for unreleased
content). Both build numbers are stamped at the top.

The same integrity guards (required columns, `-MinRows` floor) apply; the same
`ClassMask → classId` table above is used.

### New-patch detection (the part that's automated)

PTR builds churn — sets are added and removed between builds *within* a patch — so
unlike the live refresh, regenerating on every build would be noise. What matters is
a **new PTR patch** opening (e.g. `12.1.0` → `12.1.5`, or `12.2.0`) on **either** PTR
product (`wowt` or `wowxptr`): a fresh content cycle whose *whole* upcoming list should be replaced. "Patch" = the first three
version components; the trailing build number is ignored.

`-Check` is a **patch-aware** probe (and cheap — it only reads wago's build list, no
CSV download). It compares the PTR patch it resolves (see *PTR source*) against the `ptr` build stamped in
`ns.PtrBuild` and exits:

| Exit | Meaning |
|---|---|
| `0` | Same patch — nothing to do (a within-patch build bump alone is ignored), or **no PTR stream is ahead of live** and the preview is already empty |
| `2` | A **new PTR patch** (or `sets_ptr.lua` missing/unstamped) — regenerate; also: no PTR stream is ahead of live but the preview still lists rows of a patch that is **not** yet live |
| `3` | **Live caught up** — the delta still lists a patch that has since gone live (its stamped `ptr` patch ≤ the latest live patch, and the delta still has rows). Regenerate to **clear** the now-live rows, and the watcher opens a `collected-curate-live` tracking issue (the now-live sets still need hand-curating into the live grid — the one thing the live generator can't do). Guarded on the delta having rows, so an already-empty delta reports `0`, not `3` |
| other | A real error (wago unreachable, etc.; or wago's build list names neither PTR product, which is a hiccup, not "nothing ahead") — the script threw |

> **Why exit 3 exists:** when 12.1 shipped, its sets sat only under the PTR-preview toggle because nobody seeded live shells, and the preview kept showing now-live content as "upcoming" (the old `-Check` only fired on a *new* PTR patch). Exit 3 makes the daily watcher self-clear the stale preview **and** file a curation reminder, so neither is forgotten again. The weapon watcher clears the same way (weapons auto-derive, so no curation reminder).
>
> Edge case (harmless): a PTR build of the **same** patch that is already live is not "ahead of live" (only a patch strictly above live's counts), so it never makes `-Check` return 3 on its own. When no PTR stream is ahead of live and the preview still lists rows, `-Check` exits 3 once (stamped patch now live) or 2 (it is not), the regenerate writes the empty `ptr == live` file, and the next `-Check` exits 0 -- no daily churn.

```
pwsh ./update-sets.ps1 -PtrDelta -Check     # is a new PTR patch out? (exit 2 = yes)
```

[`.github/workflows/update-collected-ptr.yml`](../../.github/workflows/update-collected-ptr.yml)
runs this **daily** (and on demand). On exit `2` it regenerates `sets_ptr.lua`, lints
it, and opens a PR (`bot/collected-ptr-refresh`) replacing the old list — so a new
patch's preview lands automatically; you just review the (volatile) diff and merge.
Two consecutive failures raise a tracking issue (auto-closed on recovery), mirroring
the live job.

> To refresh the list **within** the current patch (pick up sets added since the last
> generate without waiting for a patch bump), just run `-PtrDelta` by hand and commit.

## Patch-day baseline (promoting new content into the live grid)

New content on a live patch does **not** reach the curated live grid automatically — the generator only *fills* shells that already exist, and can't tell a raid tier from a PvP season. The daily PTR watcher now **auto-clears** the stale preview and files a `collected-curate-live` issue (the exit-`3` row above), but the curation itself is a hand step:

1. **`pwsh ./update-sets.ps1 -AuditCoverage`** — lists every uncaptured live group by heuristic category. The authoritative "what's new" list.
2. **Seed shells** in `data/sets_late.lua`, one mechanism per category (all `sets = {}`, generator-filled). **`-SeedShells` auto-drafts every shell below into a review file** (see **Auto-drafting the shells** after this list) — or write them by hand:
   - **Raid** — one shell per difficulty, `name = "<Raid> (Raid Finder|Normal|Heroic|Mythic)"`, `instance = <JournalInstanceID>` (look up on `https://wago.tools/db2/JournalInstance?filter[Name_lang]=<raid>`), `release`, `minLevel`, `category = "Raid"`.
   - **PvP season** — one shell per bracket (mirror the previous season; match wago's label **verbatim** — 12.1's entry bracket is `"Aspirant and War Mode"`, not `"Aspirant"`), `category = "PvP"`. Include the **War Mode** bracket — it's a distinct set (see S1's id 377).
   - **Delve / Renown / World / other single-label groups** — one bare-named shell (no suffix) + its `category`.
   - **Dungeon / recolour armour-type groups** (several group ids, one set each) — a `merge <id>+<id>+… | Dungeon | <Name>` line in `expand-groups.txt` (run `-Expand`), **not** a shell.
3. **`pwsh ./update-sets.ps1`** (+ **`-Expand`** if you edited `expand-groups.txt`) to fill; then **`-PtrDelta`** / **`-Weapons -PtrDelta`** if the previews weren't already auto-cleared. Verify in-game (`/reload`; each category renders with aligned class icons), then close the `collected-curate-live` issue.

### Auto-drafting the shells (`-SeedShells`)

Step 2 is mechanical — the shape of each shell is fully determined by the group's category and
its wago labels — so **`-SeedShells`** types it for you, turning the manual seeding into a
review-only pass:

```
pwsh ./update-sets.ps1 -SeedShells                         # every uncaptured live group
pwsh ./update-sets.ps1 -SeedShells -Groups 404,401,397     # only these group ids (comma-separated)
pwsh ./update-sets.ps1 -SeedShells -SeedFile out.txt       # custom output path
```

Its **source is `-AuditCoverage`'s uncaptured live groups** (the same shared aggregation and
heuristic categories), or an explicit **`-Groups`** list — for re-running a known patch or a
subset. It **routes each group by shape**, mirroring step 2 one-for-one:

- **Raid** (labels are Raid Finder/Normal/Heroic/Mythic) → one shell per difficulty,
  `name = "<group> (<difficulty>)"`, ordered Raid Finder→Mythic, `category = "Raid"`, `minLevel`
  (`-MinLevel`, default 80), and `instance` left as a **`-- TODO`** comment carrying the
  JournalInstance lookup URL.
- **PvP season** (several bracket labels) → one shell per bracket, **label verbatim** (incl. the
  War Mode bracket), `category = "PvP"`.
- **Single-label group** (delve / renown / world / …) → one bare-named shell.
- **Several same-named armour-type groups** (one set each) → an `expand-groups.txt`
  **`merge <id>+… | Dungeon | <Name>`** line, *not* shells.
- A non-raid/non-PvP group with **several** labels → a review **note** pointing at an
  `expand-groups.txt` line (it's a `-Expand` mega-set, not a shell).

It writes a **review-only scratch file** (`tools/seed-shells.txt` by default — never
`sets_late.lua`), grouped into paste-ready sections, and lists anything it can't shell cleanly as
a **review note** (a group mixing labeled + unlabeled rows, a bare name ending in `(...)`). Two
things are deliberately left for you:

- **`category`** is the audit **heuristic** — right for most (Raid/PvP/Delve/Renown/World) but it
  can miss (12.1's *Preyhunter's Armor* comes out `Event`; it should be `World`). Check each.
- **Raid `instance`** (the `TODO`), and any **group name** that should read differently in-game
  than wago's (the raid/delve/renown names usually match verbatim, and even the PvP
  "Midnight Season 2" name happens to match — but verify).

Then move the reviewed shells into `data/sets_late.lua` and the merge lines into
`expand-groups.txt`, and run **`pwsh ./update-sets.ps1`** (+ **`-Expand`**) to fill — i.e. rejoin
step 3. Validated against 12.1: `-SeedShells -Groups 396,397,398,399,400,401,403,404,408,409`,
then once the two review items above are applied (403 → `World`, 404 `instance = 1320`), filling
reproduces the committed live grid's class×set cells exactly.

### Blizzard-id baseline (Midnight, `release = 12`)

The shell **shape is stable, but the two Blizzard ids change every tier** and must be looked up — they are not derivable:

| | S1 raid — Voidspire / Dreamrift | S2 raid — The Venomous Abyss (12.1) |
|---|---|---|
| TransmogSet group id | 372 | 404 |
| `JournalInstanceID` (`instance`) | omitted (multi-instance, no single lockout) | 1320 |
| `release` / `minLevel` / `category` | 12 / 80 / Raid | 12 / 80 / Raid |
| `difficulty` field | not used (name-suffix only) | not used |

12.1 group ids (from `-AuditCoverage` vs live `12.1.0.69299`): raid **404**, dungeon armour-type **397–400**, PvP season **401**, delve **408**, renown **396**, world-quest **409**, prey **403**. Midnight PvP seasons are hand-curated shells here (S1 = id 371 + War Mode id 377), **not** `mergeseason` (that's for older expansions).

## Auditing coverage (what we're *not* capturing)

`ns.Sets` curates a **subset** of wago's transmog groups — wago has far more (PvP
seasons, dungeon / Mythic+ sets, delves, Trading Post, professions, world drops, …).
To see the gap, run **`-AuditCoverage`**:

```
pwsh ./update-sets.ps1 -AuditCoverage                       # write tools/coverage-report.md
pwsh ./update-sets.ps1 -AuditCoverage -ReportFile out.md    # custom output path
pwsh ./update-sets.ps1 -AuditCoverage -Build 12.0.7.68275   # pin a client build
```

It downloads the same three tables (`TransmogSet`, `TransmogSetGroup`,
`ItemNameDescription`), diffs the wago group ids against the ones already in `ns.Sets`,
and writes [`coverage-report.md`](coverage-report.md): every **uncaptured** group with
its expansion, set count, and difficulty/variant labels, bucketed into heuristic
**categories** (PvP, Dungeon / Mythic+, Delve, Raid, Profession / Crafted, Trading
Post, Timewalking, Reputation / Renown / Campaign, World drops / quests, and a
catch-all). Categories come from each group's labels + name — a **triage aid, not a
source of truth**, so verify before adding. Blizzard `test`-named groups are skipped
automatically; groups listed in `excludes.txt` are reported as deliberate exclusions, not
candidates (see **Exclusions** below); no Lua is touched.

The report is a point-in-time snapshot (regenerable on demand, not kept in sync) — re-run
it after a patch. Inclusion stays editorial and incremental: pick a group from the report
and add it with the same shell as a raid tier below.

### Exclusions (`excludes.txt`)

The deliberate-exclusion list is the single source of truth shared by `-AuditCoverage` and
`-Expand`. Two granularities:

- **`<id>`** — exclude a whole group: the audit counts it as a deliberate exclusion (not
  "uncaptured"), and `-Expand` skips all its labels. For content we'll never add — test
  placeholders the `test`-name regex misses (e.g. `6`, `7` = "Parent/Child Chain Set"), or
  sets whose shape doesn't fit the class × set grid (`198` Trading Post cosmetic ensembles).
- **`<id>:<label>`** — exclude one `-Expand` row (see **Dead rows** above).

`'#'` starts a comment; each line carries the reason. The audit header reports the count
(`N are deliberately excluded`), so the floor stays honest.

### Set-level audit (`-AuditSets`)

`-AuditCoverage` is **group-level** (every wago group captured or excluded). But within a
captured group we render only a representative set per class — overlap labels, merges, and
excludes drop the rest, so the **set-level** count is lower (≈82%). To see and triage the
gap:

```
pwsh ./update-sets.ps1 -AuditSets
```

It diffs every placeable wago set against the cells in `data/sets.lua`,
`data/sets_late.lua` and `data/sets_expand.lua` and writes the un-rendered ones to
[`../data/sets_review.lua`](../data/sets_review.lua) as rows under an
ephemeral **"Review"** category — one row per set, classes from its `ClassMask`. Reload
and **filter Category → Review** to browse them in-game (sorted by expansion), decide which
deserve real curation (a new `expand-groups.txt` row, a merge, etc.), then **`git checkout
data/sets_review.lua`** to empty it. The committed `sets_review.lua` is an empty stub
(loaded by the `.toc` so the review rows light up when populated); never commit a populated
copy.

**Appearance-duplicates are skipped, not listed.** A set's identity is its exact list of
**`ItemModifiedAppearanceID`s** (its source items, from `TransmogSetItem`) — **not** its
name/label/`ClassMask`. Those three do *not* identify a look: the Alliance and Horde recolors of
a PvP set share all three yet are visually distinct, as are season recolors. So the audit keys
each set on its sorted-IMA signature; when an un-rendered set's signature exactly matches an
already-rendered one, its look is already on the grid, so it's dropped from Review (reported as
a skipped count) rather than flagged as a gap. What remains is genuine: distinct recolors to
capture (Alliance/Horde + season variants via `mergeseason`, armor-tile sets via `mergeset`,
20th-Anniversary re-releases via `assemble`) and recolor catalogs left as-is. Whole groups and
individual `set:<id>`s in `excludes.txt` are skipped too.

## Adding a new raid tier (or any audited group)

Auto-discovery isn't possible — nothing in the data separates raid tiers from PvP
seasons, test groups, etc. So add the group shell by hand, then let the generator
fill the sets:

1. Find the **TransmogSetGroupID**: search `TransmogSetGroup` on wago by raid name —
   `https://wago.tools/db2/TransmogSetGroup?filter[Name_lang]=<raid>`.
2. Add a `tinsert(ns.Sets, { ... })` in the matching expansion section with a
   **`(Difficulty)` suffix that matches a wago label** (Raid Finder / Normal /
   Heroic / Mythic) and an empty `sets = {},`:

   ```lua
   tinsert(ns.Sets, {
     id = 305,
     name = "Liberation of Undermine (Heroic)",
     release = 11,
     instance = 2769,   -- optional: JournalInstanceID, for lockout linking
     difficulty = 16,   -- optional: difficultyID
     minLevel = 80,
     sets = {},         -- generator fills this
   })
   ```
3. Run `pwsh ./update-sets.ps1` (or the scheduled job) — the empty `sets = {}` is
   populated from wago.

`release` indexes `ns.Releases` (1 = Vanilla … 12 = Midnight). `instance` /
`difficulty` are only needed for lockout linking; copy a sibling tier's values or
look them up on wago (`JournalInstance`).

> **Tip — the difficulty suffix matches *any* `ItemNameDescription` label**, not just
> Raid Finder/Normal/Heroic/Mythic. A multi-label group (one carrying e.g. *Dungeons*,
> *World Drops*, *Renown*, or color names *Blue*/*Red*) is captured by seeding **one
> shell per label**, each `name = "Group (<label>)"`. A label fills cleanly when its
> sets are **class-disjoint**; a label that bundles recolors (multiple sets covering the
> same class) keeps only the lowest-id appearance per class.

## Expanding recolor / multi-source mega-sets (`-Expand`)

Some groups carry *dozens* of labels (Legion: World has 22 color variants, MoP: World
17). Hand-seeding a shell per label is tedious, so **`-Expand`** auto-generates one
filled `ns.Sets` row per label for the groups listed in
[`expand-groups.txt`](expand-groups.txt), into its own data file
[`../data/sets_expand.lua`](../data/sets_expand.lua) (loaded right after `sets.lua` in the
toc; fenced `-- >>> AUTO-EXPAND … -- <<< AUTO-EXPAND`, the whole file rewritten each run):

```
pwsh ./update-sets.ps1 -Expand          # regenerates from expand-groups.txt
```

**`-Expand` refuses to write a file that lost rows (#1069).** It throws, leaving `sets_expand.lua` untouched, when any group/merge/mergeset/mergelabels/eachset/assemble was skipped (the warnings are collected and listed; pass **`-AllowSkips`** to write anyway, e.g. after a set was renumbered and you'll fix the directive next; a `mergeseason` group already emptied by an earlier merge is only a warning), when a label column (`Description_lang` / `Name_lang`) is missing from the wago CSV, when it emitted 0 rows, when a generated line has a control character, or when the row count would drop by more than `-MaxDeletePct` (default 5%) against the file on disk. After a deliberate group removal, pass a larger `-MaxDeletePct`.

The canonical group list is **`expand-groups.txt`** — one **`id:Category[:byset]`** line per
group (`'#'` comments). To add a mega-set, add a line and re-run `-Expand`; to refresh after a
patch, just re-run `-Expand`. For each group it buckets sets by **label** (default — one row
per recolor/source variant) or by **set** (`byset` mode — one row per named ensemble, for
label-less flat lists like the Trading Post that grow over time), decomposes `ClassMask` into
class slots (first/lowest id wins, `{}` for gaps), and:

- **skips** labels/sets whose union `ClassMask` has no class bits (heritage/cosmetic/weapon
  pieces) and the bare no-label bucket of an otherwise-labeled group — both logged;
- **keeps but logs** *overlap* labels (recolors collapsing to one slot per class — only a
  representative appearance shows; the rest aren't separable from wago's data);
- infers `release` from the group's max `ExpansionID` and tags every row the given category.

`sets_expand.lua` is **owned wholesale by `-Expand`** — the normal `update-sets.ps1` pass only
touches `sets.lua` and never reads it (its byset rows resolve by set name, which the single-label
resolver would clobber). So refresh it by re-running `-Expand`, not the normal generator. The
weekly workflow runs both (normal pass for the hand-curated `sets.lua`, then `-Expand` for
`sets_expand.lua`), so new Trading Post ensembles land automatically.

**Merge directives** (also in `expand-groups.txt`, all generate into the same block) assemble
rows that a plain `id:Category` line can't, each `| `-delimited with an optional trailing
`| <release>` (1=Vanilla…12=Midnight) overriding wago's `ExpansionID`:

- **`merge <id>+<id>+… | Cat | Name`** — one class-disjoint row from several whole groups
  (armor-type / source splits of one logical set spanning group ids).
- **`mergeset <setid>+… | Cat | Name`** — merge specific **set** ids into one row (the owning
  group's byset/label rows skip them); for armor pieces of one set listed individually.
- **`eachset <setid>+… | Cat`** — emit **one row per set**, named `<set name> (<colour>)` (the
  colour/source is the label's last ` - `-delimited segment). The opposite of `mergeset`: for
  overlapping single-armor recolours that can't tile a full class row but are each a distinct
  appearance worth showing (the Legion/MoP recolour-catalogue leftovers).
- **`mergelabels <id>+… | Cat | NamePrefix`** — armor-type groups sharing source labels → one
  `NamePrefix (label)` row per label, tiling armor types across the groups.
- **`assemble <setid>:<classId>+… | Cat | Name`** — explicit set→class pairs, for all-class
  recolors that mask-merges can't tell apart (20th-Anniversary tier sets).
- **`mergeseason <groupId> | Cat`** — **own a whole PvP-style group**: bucket all its placeable
  sets by `ItemNameDescription` label, then greedy class-disjoint-tile each label into one row
  per visually-distinct recolor (Alliance/Horde faction variants share name+label+`ClassMask`
  but are different looks, so they tile into separate rows). Tile 1 is `(label)`, the 2nd+ get
  `(label II)`, `(label III)`. **Remove the group's hand-curated body rows first** — this
  regenerates every bracket/faction uniformly and owns the group. Set identity is the appearance
  (`TransmogSetItem`), so this captures the faction/season recolors the single-faction body rows
  left out (the bulk of the set-level gap).

**Dead rows — `excludes.txt`.** A few generated rows exist in wago but render **empty
in-game**: their appearance sources don't resolve to items on a live client (typically
defunct limited-time event content, e.g. Legion Remix/Timerunning). They pass the offline
checks but show as blank rows. Find them in-game with **`/collected coverage`** (it lists
rows that render nothing), then add an **`<id>:<label>`** line (label verbatim) to
[`excludes.txt`](excludes.txt) and re-run `-Expand` — the listed rows are skipped (logged
`exclude …`). This is the only way to drop them persistently, since the block is
regenerated wholesale each run. See **Exclusions** below — the same file drops whole
groups from the audit.

> **Coverage ceiling.** Overlap labels and cosmetic (`class=0`) pieces mean a few
> *appearances* per mega-set can't be shown in a per-class grid — this captures every
> **group**, not literally every appearance. Validate in-game with `/collected coverage`.

## Forever (`-Forever`)

WoW: Forever (the 1.x "Camelot" client, Interface 16001) has its **own, tiny `TransmogSet` table**: 9 sets in build
`1.60.1.70450` (7 in `1.60.1.70425`), all with `ClassMask` 0 (any class can wear them). Every mode that reads sets skips a set with no class bits and the
normal pass rejects fewer than `-MinRows` rows, so Forever has a mode of its own. It writes
[`../data/sets_forever.lua`](../data/sets_forever.lua), **owned wholesale by `-Forever`** (never hand-edit):

```
pwsh ./update-sets.ps1 -Forever -Build 1.60.1.70450    # the committed file: pinned to the build named in its header
pwsh ./update-sets.ps1 -Forever                        # the newest 1.60 build (what a refresh would use)
```

- **What it reads:** wago's `/api/builds` and the `TransmogSet` table of one build. Nothing else is fetched.
- **The build pick:** `-Product` defaults to `wow_classic_beta` and `-VersionPrefix` to `1.60.` when `-Forever` is given
  without them. `wow_classic_beta` is a shared bucket of several Classic betas, so the build is the **newest by date** whose
  version starts with `1.60.`, never the first listed. `-Build` pins one (it must be listed, else the run throws).
- **One row per set**, sorted by set id (`id` is the wago set id: Forever sets can have group 0, and the four Shen'dorei
  sets share group 393 but are different looks). `name` is the set's name, `release` is `ExpansionID + 1`, `category` is
  `"World"` (an assumption: Forever's sources are unknown; revisit when launch adds sets).
- **Every class column holds the set.** A `ClassMask` 0 set gets cells for `classId` 1..13, each
  `{ id = <setID>, name = <name>, classId = c }`, and the row carries `allClasses = true`. A set with class bits (none today)
  gets cells only for its bits (bit b -> classId b+1, gaps as `{}`, ending at its highest bit -- unlike `-Expand`, which always
  writes 13 slots), and no flag.
- **The file replaces the Retail tables on Forever only.** It returns at the top unless `ns.flavor.isForever`, then assigns
  `ns.Sets`, `ns.PtrSets = {}` and `ns.PtrBuild = nil`. It is the last `data\` file that writes them in the toc
  (after `sets_review.lua`).
- **Safety:** 0 `TransmogSet` rows, a CSV missing `ID`/`Name_lang`/`ClassMask`/`ExpansionID`, a non-numeric value, a duplicate
  set id, a `ClassMask` outside 0..8191, a negative `ExpansionID` or an empty/control-character name aborts with the existing
  file untouched. `-Check` writes nothing and exits 1 when the file would change. Don't combine `-Forever` with another mode
  switch except `-Weapons` (that pair is the weapon mode below); otherwise the first mode in the script wins. There is no percentage guard (9 rows); the run prints the set ids added and removed against the file on
  disk instead. `-MinRows` and the raid difficulty labels do not apply.
- **No churn:** the file is rewritten only when the body changes (the header's product/build/date line is ignored in the
  comparison), so a rerun on a newer build with the same sets leaves it byte-identical.
- **Not scheduled.** No workflow runs `-Forever` (#989's generator PR); launch day (#966) decides whether the daily watcher does, and
  moves `-Product` if Forever leaves the beta bucket. Tested offline by `Tooling/tests/update-sets-forever.test.ps1`.

## Forever weapons (`-Weapons -Forever`)

Forever's weapon appearances are **its own id space**: on build `1.60.1.70450` not one of the 996 weapon visuals it places is in
[`../data/weaponsources.lua`](../data/weaponsources.lua) (its Worn Shortsword, item 25, is appearance 63223), so the
Retail table means nothing there. `-Weapons -Forever` writes
[`../data/weaponsources_forever.lua`](../data/weaponsources_forever.lua), **owned wholesale by this mode** (never hand-edit):

```
pwsh ./update-sets.ps1 -Weapons -Forever -Build 1.60.1.70450    # the committed file: pinned to the build named in its header
pwsh ./update-sets.ps1 -Weapons -Forever -Check                 # staleness against the newest 1.60 build, writes nothing
```

- **Same pipeline as `-Weapons`** (`Get-WeaponRows`, see the next section), with three Forever rules:
  - **Missing tables are skipped.** Forever's build has no `JournalEncounter`, `JournalInstance`, `JournalTier`,
    `JournalTierXInstance`, `CollectableSourceEncounterSparse` or `CollectableSourceQuestSparse` (wago answers HTTP 400
    "Table not found"); each is skipped and named in the output. Without them a boss drop can't be tied to an instance, so
    there are **no per-instance rows**, only the per-expansion aggregates. Any other failure still aborts. On Retail
    every table stays required.
  - **Only items with an `ItemSparse` row count.** Forever's `Item` table lists about 31,900 items but `ItemSparse` only
    about 19,300; an item without one has no name in that client. Of 2,443 weapon visuals, 996 have such an item and an
    obtainable source.
  - **Lower incomplete-download floors:** `Item` 10,000 rows, `ItemModifiedAppearance` 5,000, placed 500 (Retail keeps
    50,000 / 50,000 / 3,000).
- **What `1.60.1.70450` gives:** 5 rows, all `release = 1` (every placed item's `ExpansionID` is 0): Quest 491, Vendor 219,
  World Drop 151, Crafted 89, Other 46 (HiddenUntilCollected, e.g. the starter weapons).
- **The build pick** is `-Forever`'s: `-Product` `wow_classic_beta`, newest by date within `-VersionPrefix` `1.60.`,
  `-Build` pins. **No `-PtrDelta`** (refused): Forever has no PTR, and `data/forever.lua` empties the weapon PTR delta there.
- **The file replaces `ns.WeaponSources` on Forever only.** It returns at the top unless `ns.flavor.isForever`. It loads
  after `data/arsenals.lua`, so the Retail arsenal fold never runs over Forever's ids.
- **No churn:** rewritten only when the body changes (the header line is ignored). `-Check` exits 1 when it would change.
- **Not scheduled**, like `-Forever`; revisit at launch (#966). Tested offline by
  `Tooling/tests/update-sets-forever-weapons.test.ps1`.
- **Illusions are not generated.** wago has no `TransmogIllusion` table for Forever, so `data/illusions.lua` keeps its
  Retail ids; whether they mean anything on Forever is an in-game check (see its CONTEXT.md row).

## Regenerating the weapon sources (`-Weapons`)

The **Weapons view** (the `Armor / Weapons` grid toggle) is backed by
[`../data/weaponsources.lua`](../data/weaponsources.lua) (`ns.WeaponSources`), owned
wholesale by **`-Weapons`** — every weapon + off-hand **appearance** bucketed by **source**
(row) × **weapon type** (column), per expansion:

```
pwsh ./update-sets.ps1 -Weapons          # regenerate data/weaponsources.lua
pwsh ./update-sets.ps1 -Weapons -Check    # staleness only, write nothing (exit 1 if stale)
```

Unlike armor, **Blizzard never grouped weapons into `TransmogSet` records**, so the grouping
is **derived from DB2** (no hand-curation, no `expand-groups.txt` equivalent). The join:

| Signal | Table | Gives |
|---|---|---|
| source **type** | `ItemModifiedAppearance.TransmogSourceTypeEnum` | `Enum.TransmogSource` per appearance (drop/quest/vendor/world/craft/achiev/TP; **HiddenUntilCollected → Other**) |
| specific **source** | `CollectableSourceInfo` + `CollectableSource{Encounter,Quest,Vendor}Sparse` | the encounter / quest map / vendor map |
| weapon **type** (column) | `Item.ClassID/SubclassID/InventoryType` | `Enum.TransmogCollectionType` (ClassID 2; **Shield/Holdable are Armor class 4**) |
| instance **expansion** | `JournalTier` via `JournalTierXInstance` | release — **not `Map.ExpansionID`**, which is 0 for brand-new maps (filter the `9000` "Current Season" tier) |
| raid vs dungeon | `Map.InstanceType` | 2 = Raid, 1 = Dungeon, 0 = World Boss |

Values in `types` are `ItemAppearanceID`s (the visuals); the in-game scan resolves collected
state per visual. Design decisions baked in (see the design doc — `Notes/wow-collected-weapons-view-design.md`):

- **One representative source per visual**, priority **drop > quest > vendor > TP > world > craft > achiev**.
- **HiddenUntilCollected sources fall back to an `Other` row.** `TransmogSource.HiddenUntilCollected` (5) is how Timewalking reissues and other masked-source items are flagged — the one *obtainable* source type outside the priority above, so without this the visual is **silently dropped** (never placed, never counted — the *Warglaives of Azzinoth* bug, #670). It's bucketed by the collectible item's own expansion. Genuinely uncollectable sources — `CantCollect` (6) / `NotValidForTransmog` (9) / `None` (0) — stay out, so the grid's % isn't padded with looks that can never reach 100%.
- **Dungeon/raid wings merge** into the base instance (`Dire Maul - Gordok Commons` → `Dire Maul`).
- **PvP weapons stay under `Vendor`** (no clean offline PvP signal yet) — a future refinement.
- **Artifact weapons are excluded** (`ArtifactAppearance*` is a separate spec-coupled subsystem) — a fast-follow.
- Appearances whose expansion can't be resolved land in a **`release = 0`** ("Other") bucket, not dropped.

**Ownership & cadence.** The file is regenerated wholesale each run; refresh it by re-running
`-Weapons` (never hand-edit). Row ids are **stable** — instance rows `9_200_000 + JournalInstanceID`,
per-expansion aggregates `9_300_000 + …` — clear of armor `setId`s and the `weapons.lua`
illusion/arsenal ids. Guards mirror the other modes (row floors on `Item`/`ItemModifiedAppearance`,
a min-placed floor, a build stamp that updates only on a real change). It downloads a broader table
set than the armor pass — notably **`ItemSparse` (~50 MB)**, streamed for just `ID`+`ExpansionID`.
It refreshes **weekly**: [`update-collected-weapons.yml`](../../.github/workflows/update-collected-weapons.yml)
regenerates on a schedule (Wednesdays), lints **and** runs the specs against the fresh file (the
busted step catches a regen that drops an arsenal appearance — the #670 invariant luacheck can't
see), and opens a PR (`bot/collected-weapons-refresh`) when the data moved; you review and merge.
The week-long gap to the next retry makes a failed run costly, so it raises a tracking issue on the
**first** failure (auto-closed on recovery), unlike the daily set refresh. Run `-Weapons` by hand after a
content patch if you don't want to wait for the weekly.

> **Verify in-game** after a refresh: `/reload`, toggle to Weapons, and spot-check a raid
> (Molten Core's `Dagger` cell should read 4). A `/collected coverage` weapons variant catches
> rows that resolve offline but render empty on a live client.

## Weapon PTR preview (`-Weapons -PtrDelta`)

The Weapons grid has a **PTR PREVIEW** toggle (like the armor grid): flip it and the grid becomes the
weapon/off-hand **appearances on the PTR (`wowt` or `wowxptr`, the newest patch above live) but not yet on live (`wow`)** — muted-blue markers
(a count on a PTR client, a dot on a live realm; gated by `ns.OnPtr`), with a `+N appearances upcoming ·
PTR <build>` header tally. That delta lives in
[`../data/weaponsources_ptr.lua`](../data/weaponsources_ptr.lua) (`ns.WeaponPtrSources` +
`ns.WeaponPtrBuild`), generated by the same script in **`-Weapons -PtrDelta`** mode:

```
pwsh ./update-sets.ps1 -Weapons -PtrDelta          # latest live vs the newest PTR patch above live (same rule as the armor path)
pwsh ./update-sets.ps1 -Weapons -PtrDelta -Check   # patch-aware staleness (exit 2 = new PTR patch)
```

Weapons have no `TransmogSet` grouping, so the delta is at the **appearance** level: it runs the full
`-Weapons` bucketing pipeline over the PTR build (shared `Get-WeaponRows`), then keeps only visuals
**absent from the live weapon-visual set** (a light `Item` + `ItemModifiedAppearance` pull of the live
build). The output has the identical `{ id, name, release, category, types }` shape as
`weaponsources.lua`; instance/lockouts are moot for unreleased content.

**New-patch detection** mirrors the armor PTR path: `-Check` is a cheap, patch-aware probe (build list
only, no CSV) reading `ns.WeaponPtrBuild.ptr` — exit `2` on a new PTR *patch* (or a missing file, or
stale rows with no stream ahead of live), `0` on the same patch or when no PTR stream is ahead of live
and the preview is already empty (same `No PTR stream is ahead of live ...` message), else a real error. Within-patch build bumps are ignored (the PTR churns).
[`.github/workflows/update-collected-weapons-ptr.yml`](../../.github/workflows/update-collected-weapons-ptr.yml)
runs it **daily**; on exit 2 it regenerates, lints, and opens a PR (`bot/collected-weapons-ptr-refresh`)
replacing the whole list — you review the (volatile) diff and merge. Two consecutive failures raise a
tracking issue (auto-closed on recovery), like the armor PTR watcher.

> The grid + counter render on the **live** client (the appearances just aren't collectible yet); the
> 3D drill-in works on the PTR, and on a live client prints a note pointing you to the PTR — same as
> the armor preview.

## The "new in this patch" id lists (`data/newsets.lua`, `data/newlooks.lua`)

`/collected unrated` and the grids' **UNR** filter treat a set or weapon look as **new** when its id is in
these two files (`ns.NewSetIds`, `ns.NewLookIds`: `{ patch = "12.2.0", ids = { [id] = true, ... } }`);
until a file has ids they fall back to the whole current expansion and say so.

They are written by the same runs that write the PTR preview, so the daily watchers commit them in the same
PR (`add-paths` in `update-collected-ptr.yml` / `update-collected-weapons-ptr.yml`):

- `pwsh ./update-sets.ps1 -PtrDelta` also writes `newsets.lua`; `pwsh ./update-sets.ps1 -Weapons -PtrDelta` also writes `newlooks.lua`.
- **Same patch** already stamped: the ids are **unioned**, so ids from earlier PTR builds are never dropped.
- **A newer patch's delta**: the file is **replaced**.
- **Empty delta** (nothing ahead of live, or the patch just went live and the preview was cleared): the file is **left as is**, so the ids outlive the preview.

The watchers only regenerate when a new PTR *patch* opens, so builds added within a patch are picked up by running the two commands above by hand (they union) -- worth doing once more just before launch.
