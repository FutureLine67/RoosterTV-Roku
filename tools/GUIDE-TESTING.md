# Live TV Guide checks

The Guide keeps Favorites, Recently watched and channel categories beside its
two-hour timeline. Eight category nodes are reused while scrolling; channel
rows are limited by the selected display size. Search filters loaded channels.
Xtream search explicitly searches the current category, preserving lazy loading.
The first OK previews a channel, and the next opens fullscreen. Play opens
fullscreen directly. Back hides player controls, then returns to the Guide with
its search and channel selection intact.

From the Roku directory:

```powershell
bsc --project ../Roku-verify-bsconfig.json
python tools/package.py
python tools/package_store.py
node tools/test-guide-browser.cjs
$env:ROKU_GUIDE_SOURCE=(Resolve-Path dist/roostertv-roku.zip).Path
node tools/test-guide-browser.cjs
$env:ROKU_GUIDE_SOURCE=(Resolve-Path dist/roostertv-roku-store-candidate.zip).Path
$env:ROKU_TEST_BASE_SCENE='1'
node tools/test-guide-browser.cjs
```

The test uses Playwright/Edge and brs-engine 2.7.3 with brs-scenegraph 0.7.3.
`NODE_PATH` must provide Playwright. Instrumentation is added only to a copy of
the requested package. Its fixture has 80 channels in 77 categories and a local
HLS clip. It checks empty and populated Favorites/Recently watched, pooled
category scrolling, search, explicit preview, fullscreen and fresh Back state.

Local TV, Calendar episode/daily and Calendar game browser checks also passed
against this package. Calendar tests now generate their observed ZIP from
`ROKU_CALENDAR_SOURCE`, defaulting to the current store candidate, so old fixture
files cannot silently stand in for new packages. Source model checks for dates,
episode metadata, team schedules, Sports normalization and row binding passed.

These checks do not establish physical Roku memory usage, codec compatibility,
provider playback, signing or certification. Search across unopened Xtream
categories, full Android Guide toolbar actions, recordings and multiview remain
separate parity work.

Guide history writes only after confirmed fullscreen playback, including a
playing preview promoted to fullscreen. Preview, buffering, failed playback and
a changed profile do not write history. Local history retains the newest 30
distinct channels and excludes adult channels. This does not establish Android
account history synchronization for category-only Xtream lineups.

`python tools/test_live_history.py` runs the production history routines in the
BrightScript interpreter. The browser check observes actual writes, verifies no
preview write, and checks that fullscreen and Back cause exactly one write.
Set `ROKU_TOOLS_ROOT` to an isolated `node_modules` folder containing brs-engine
2.7.3 and brs-scenegraph 0.7.3 when they are not in the user-level installation.

For fully loaded account playlists, Roku reads Android's private `recent` slot
on startup and writes `recent`, `last_channel` and `previous_channel` after
confirmed playback. Profile 1 uses unsuffixed fields; other profiles use `_pN`.
Writes read the latest setup and retry one revision conflict, preserving unknown
fields, other profiles and concurrent remote edits. Thirty compact requests are
the queue limit. Adult playback updates last/previous only. A later playing event
can retry a failed save. This is not continuous cross-device synchronization.

Run `python tools/test_live_account_history.py` for the production reducer and
guarded transport. Set `ROKU_GUIDE_HISTORY_CHECK=1` for browser checks that seed
remote Android history and force a save conflict during actual playback. The
full, store and fallback scenes exercise the same transport. Canonical recent
keys are mapped in one lineup pass, using the source IDs captured with those
rows. Category-only Xtream history is deliberately not published using guessed
duplicate suffixes; exact global identity and cross-category reads remain open.

For the large Xtream fixture, set `ROKU_GUIDE_LAZY_CHECK=1` and rerun the same
command. Eighty category names load without eager stream requests. Selecting a
category loads three fixture channels, reopening it reuses them, and selecting
another replaces them. Search is scoped to the loaded category. This also covers
the startup change from the local profile to the signed-in profile: stale
category rows must be cleared before the new profile can select them.


Set `ROKU_GUIDE_CALENDAR_CHECK=1` for current and future Add to Calendar,
Android-compatible source/guide/name keys, keyless Movies, actual HLS and fresh
Calendar Back. `test_guide_calendar_keys.py` checks source aliases, case,
duplicate suffixes, pipe names and loaded 20,000-row lookup. The lazy fixture
also checks a late account refresh and explicit Refresh: the selected source,
category and search survive, and only that category reloads.


## Roku 0.2.7 metadata and category Guide completion

`python tools/test_guide_metadata.py` checks the production short-EPG parser,
XMLTV episode precedence/format, text limits, artwork validity/fallback,
account versus direct-provider request targets and category-completion gate.

Set `ROKU_GUIDE_METADATA_CHECK=1` for the packaged XMLTV workflow. It checks
loaded, visible artwork, category, episode and description before current/future
Calendar saving, fixture HLS playback and focused Back. Add
`ROKU_GUIDE_LAZY_CHECK=1` for direct Xtream metadata with category reuse, search
and refresh. Also set `ROKU_GUIDE_ACCOUNT_XTREAM_CHECK=1` to use an account
playlist without provider credentials; catalog reads must carry authentication.
Run full, store and `ROKU_TEST_BASE_SCENE=1` variants sequentially because the
instrumented ZIP and screenshot names are shared.

Category tasks do not emit XMLTV-completion events. Their completion explicitly
releases the EPG gate and requests programme data for loaded channels in both
full and lightweight editions. Account-managed streams use the existing catalog
API; unknown source IDs do not create a request. Response bodies are limited to
4 MiB and changed account/profile ownership discards results. Browser provider
and account responses remain fixtures, not live interoperability evidence.


## Preview controls (0.2.8)

Run `python tools/test_guide_preview_preferences.py` for decoder, timer, row reuse and fullscreen isolation regressions. Set `ROKU_GUIDE_PREVIEW_CHECK=1` when running `node tools/test-guide-browser.cjs` to exercise the packaged preview toggle, actual fixture HLS, direct fullscreen, Back, route return and preview restart. Run full, store and fallback variants sequentially. These checks do not establish physical-device or live-provider compatibility.
