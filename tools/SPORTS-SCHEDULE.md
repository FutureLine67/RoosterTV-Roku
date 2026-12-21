# Combined All Events schedule

The All Events action now combines the selected day's ESPN-backed leagues from the
owned Android TV catalog: 230 league definitions, including 46 default U.S. leagues
(42 ESPN feeds). Regional overrides and followed-league protection use Android's
selection rules. Guide-only leagues remain catalog entries; guide-derived events
are still separate parity work.

`SportsSchedule.brs` contains catalog selection, compact feed parsing, filters,
30-event pages, civil-date request stamps and cache helpers. `SportsEventUi.brs`
drives one `IptvTask` per feed, starting the next only after the previous task has
finished. Opening Sports does not preload every day. Raw responses stay in the
worker; the UI receives compact game models. The cache expires after 120 seconds
and retains at most 96 feeds / 1,500 models, except for a single oversized feed.
The complete selected-day model remains available for paging; these limits do not
silently remove games. The full-screen view reuses twelve game slots, binds posters
only for visible rows, and clears poster URIs when slots leave the viewport.

The full-screen UI supports sport/league filters, day changes within one week,
Today, previous/next game pages, score visibility, Refresh, My Sports, game channel
matching and playback. The league editor pages the catalog, allows regional
selection and individual/all toggles, and protects followed leagues. Preferences
persist locally per profile, including separate guest-profile keys. Filter and paging changes reuse loaded results;
explicit Refresh bypasses cache. Partial feed errors retain the successful games.
Closing, changing navigation, or changing profile cancels the pending task and
remaining queue. Callback node identity and profile/navigation scope reject stale
results. Profile changes clear cached games and close the old schedule. The view
is created on opening All Events and removed when closing or leaving Sports.

The layout follows the Android TV emulator reference: four top tabs, date and sport
pills, the league editor bar, and grouped two-column game rows. Team/league logos,
records, time/phase and scores are retained in compact models. Only visible poster
slots fetch their images. Two static font faces derived from the Android Inter
asset and small nine-patch backgrounds are bundled locally; their source tools and
font license are included. The clock updates once a minute without reloading games.
Short OK opens game info; holding OK tunes the best already matched channel, or
opens info if no channel is available. Back first returns to the All Events tab,
then opens navigation and pauses the feed queue. Returning from navigation resumes
it. Closing removes the view and drops its selected-day models while retaining the
bounded feed cache.

This is partial parity. My Sports, standings, league networks, the editor and game
info still use existing popup views. Editor search, sport emoji glyphs, complete
details, guide-derived events, custom bindings, background channel discovery,
video windows, live polling and cloud league-preference sync remain parity work.
The older-model `MainSceneBase` now contains the Calendar host as well as the
Sports host. Test fixtures can force this existing fallback scene with
`ROKU_TEST_BASE_SCENE=1`; production scene selection remains unchanged. Browser
checks covered its 65-program Calendar, fixture playback/return, and full-screen
Sports controls. This does not measure an older Roku's physical performance.

From `Source settings`:

```powershell
python Roku/tools/sync_sports_catalog.py
npm exec --package brs -- python Roku/tools/test_sports_schedule.py
npm exec --package brs -- python Roku/tools/test_sports_networks.py
npm exec --package brs -- python Roku/tools/test_sports_view.py
python Roku/tools/package.py
python Roku/tools/package_store.py
node Roku/tools/test-sports-all-events-browser.cjs
node Roku/tools/test-sports-playback-browser.cjs
```

The browser test needs Playwright, brs-engine and brs-scenegraph in the locations
used by the test harness. Set `NODE_PATH` if Playwright is installed outside the
project. It creates a temporary instrumented ZIP and never modifies the production
package. By default it tests the store ZIP; set `ROKU_SPORTS_SOURCE` to a full ZIP
to test that edition. `test-sports-days-browser.cjs` now invokes this combined test.
Full and store sources also require BrighterScript validation.
The playback check opens an actual proposed channel, plays the local fixture HLS
past one second, and restores the selected game after leaving playback. This is
browser-engine playback evidence, not provider or hardware playback certification.
It also checks holding OK tunes directly without opening game info. The schedule
browser check uses real remote keys, checks two-column navigation, three pages of
65 games, live scores and hiding scores, poster bounds, actual standings/network
menus, navigation pause/resume, and view release. The test copy adds read-only
observations; production packages exclude them.

Team presentation follows Android’s sport convention. Football, Rugby, Cricket,
Aussie Rules, and Handball show home first with `v`; other sports show away first.
The model keeps home/away identities intact for matching and followed teams.
Titles and score labels share that order, and pooled row binding moves each
team’s name, logo, record, and score together. Regression checks cover all 230
leagues, live/pregame score labels, and recycling a home-first row into an
away-first row with scores hidden. Browser checks additionally exercise actual
football and basketball row bindings.

All Events now checks for due scores every ten seconds while its view has focus.
Live games and games within Android's kickoff window (15 minutes ago to ten
minutes ahead) refresh after 30 seconds; other enabled leagues after five minutes.
Only the selected day's due feeds enter the existing single-task queue. Quiet
refreshes keep rows visible and replace one league at a time. Failed refreshes
retain the last successful games and wait before retrying; a successful empty
feed removes that league's obsolete games. The current game stays selected even
if its updated state moves it onto a different page. The timer stops with the
view; popups and navigation suppress requests, and profile/task identity checks
still reject stale results. `node tools/test-sports-poll-browser.cjs` exercises
real timer-driven score changes, failed-feed retention, focus, and editor/nav
pause/resume. Source changes must be rebuilt before appearing in release ZIPs.


## My Sports followed-team schedules

My Sports now reads the public team history and fixture endpoints instead of
only the current scoreboard. Four validated followed teams load per page, one
request at a time; each response is capped at 4 MiB. The Calendar reader retains
up to 150 games per team within its -30/+120-day window. At most 600 compact games
are merged per team page, deduplicated by league/event identity, with live games
first, upcoming games in time order, then completed games newest first. Twenty
game labels are shown at once; their original indexes preserve detail/playback
selection. More followed teams loads the next group without retaining the
previous group's schedules. Up to 32 validated team follows are supported.

Loading has a Cancel action. Closing, navigation changes and existing profile
reset paths stop the task, remove its callback and reject stale results. Partial
failures retain successful schedules and expose Refresh. This remains a popup
layout; Android's My Sports hero, standings and horizontal team rows are not yet
ported to Roku. Full-season coverage outside the Calendar window is unfinished.

Checks: `python tools/test_my_sports_schedule.py` and
`ROKU_MYSPORTS_CHECK=1 node tools/test-sports-playback-browser.cjs`.
