# Calendar checks

The date model uses civil Gregorian dates for the 42-cell grid. Cloud milliseconds are converted to seconds before integer conversion; string timestamps follow a separate path. Display dates and clocks use the device's local time and clock preference. Roku's date methods are documented in [ifDateTime](https://developer.roku.com/dev/docs/ifdatetime).

From the Roku directory:

```powershell
npm.cmd exec --yes --package brs -- python tools/test_calendar_dates.py
npm.cmd exec --yes --package brs -- python tools/test_calendar_sources.py
python tools/package.py
python tools/package_store.py
python tools/calendar_browser_fixture.py dist/roostertv-roku-store-candidate.zip "$env:TEMP/rooster-calendar-fixture.zip"
node tools/test-calendar-browser.cjs
node tools/test-sports-days-browser.cjs
```

The browser check requires Playwright with Edge, brs-engine 2.7.3, and brs-scenegraph 0.7.3. It uses the engine packages under the user's `node_modules` directory; make Playwright available through `NODE_PATH` if necessary.

The fixture helper adds state logging to a copy of the built ZIP. It does not change production source or submission packages. The browser supplies 65 saved programmes, two public episode releases, 35 Following items, a playlist and a local HLS clip. It checks the bounded Agenda, Shows filter, Week, Month, December–January boundary, Today, the final saved entry, playback with fresh Back focus restoration, Refresh and independent Airing Today. The same check passes the full edition and MainSceneBase fallback. PNG captures are written to the system temporary directory.

The production UI reuses 14 artwork cards, six Month detail rows and 42 date cells. Episode metadata loads one Task at a time, with 520-ms request spacing, 20-second timeouts and a 512-KiB response limit checked during file downloads. Two overlapping seasons are fetched; caches retain 60 episodes per show and 150 shows. Daily TV, country streaming and global streaming are combined and deduplicated, with a 600-entry limit. Refresh clears caches; profile changes and Calendar exit cancel work. Movie release enrichment, complete guide matching, and several Android detail actions remain pending. Episode provider search currently uses the loaded VOD index; real-provider playback still needs verification.

This browser simulation checks behavior and rendering. Physical Roku memory, performance, codec behavior, signing, and certification require device testing.

The Sports day check opens All Events and verifies eight-digit requests for Today, Tomorrow, Today again, and Yesterday. The date-model checks additionally cover single-digit January dates, December–January rollover, and local day offsets across both daylight-saving transitions. Day changes use civil dates rather than adding a fixed 86,400 seconds.

Followed-team games are now included. Run `npm.cmd exec --package brs -- python tools/test_calendar_sports.py` for production schedule parsing, and set `ROKU_CALENDAR_SPORTS_CHECK=1` before `node tools/test-calendar-browser.cjs` for game cards, hidden scores, future-game details, fixture playback/Back and cancellation. Team requests share the single Calendar worker; responses are capped at 4 MiB. Movie release enrichment and complete guide matching remain pending.

The browser test generates its fixture from the current built store candidate automatically. To check a full build, set `ROKU_CALENDAR_SOURCE` to the absolute path of `dist/roostertv-roku.zip`. Set `ROKU_TEST_BASE_SCENE=1` for the fallback scene; clear it afterward. This prevents stale instrumented ZIP files from being mistaken for a fresh package.

Set `ROKU_CALENDAR_LARGE_SCHEDULE=1` with the sports check for a 3-MiB feed. The fixture uses minute-only dates and competition status, requires actual fullscreen playback, and follows player state for Back. Saved Movies filtering requires no metadata key.

Set `ROKU_CALENDAR_PREFERENCES_CHECK=1` for hold/short OK, star, bell/hide/unhide, 20-row hidden pages, conflict retry, saved-airing preservation and Following identity restoration. Set `ROKU_CALENDAR_SOURCE` for a full ZIP or `ROKU_TEST_BASE_SCENE=1` for fallback. Model checks: `npm.cmd exec --package brs -- python tools/test_calendar_preferences.py`.


Set `ROKU_CALENDAR_PRIVACY_CHECK=1` for Android episode-position rules, later
spoiler privacy in the header/Agenda/Week/Month, Unwatched only in Recently aired,
profile boolean writes and saved Guide-airing preservation. Add
`ROKU_CALENDAR_VISIBILITY_CHECK=1` for the short focused-card visibility check.
Rendered SceneGraph card bounds must fit the 440-unit clipped content panel;
Agenda/Following scroll the focused artwork row to the top. The following row
may remain partially visible as a scroll cue, but never receives clipped focus.

Run `npm.cmd exec --package brs -- python tools/test_calendar_seen.py` for seen
positions, completion/provider rules, opaque IDs, pending local unwatch deletes,
foreign profile rejection and bounded history paging. Account history uses the
existing account backend and headers, serial replies capped at 2 MiB, 15-second
timeouts, 5,000 progress rows and at most six 900-row watched pages. Reused temp
paths avoid accumulating abandoned files. Preference close reuses current route
history; ordinary entry/Refresh reads it again. No account header is sent to the
public metadata hosts. [Roku's transfer API](https://developer.roku.com/dev/docs/ifurltransfer)
supports writing POST replies directly to files.


## Saved Guide airing removal (0.2.9)

Set `ROKU_CALENDAR_REMOVE_AIRING_CHECK=1` for `node tools/test-calendar-browser.cjs`. Use `ROKU_CALENDAR_SOURCE` to select the built full or store ZIP; add `ROKU_TEST_BASE_SCENE=1` for fallback. Run these variants sequentially. The test selects a saved movie airing, opens Info, verifies a rejected write leaves all follows unchanged, retries removal and checks the refreshed Calendar. Comparison ignores JSON object-key ordering. Startup waits for the complete episode fixture rather than a fixed delay.

`python tools/test_calendar_preferences.py` also checks the production saved-airing entry/menu mapping, removal type checks, repeat removal, guest persistence and profile isolation. Existing preference corruption tests intentionally emit a ParseJSON error for malformed fixture data.
