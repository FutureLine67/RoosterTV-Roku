# Local TV parity

Reference: the signed-in `cc.nolanslab.roostertv.tv` Android TV build
`0.1.0-alpha.10` (108610), captured on emulator-5554.

Local uses a native station list and channel picker with ZIP editing, distance,
feed counts, ranked call-sign/network/geography matches, and channel search.
Hidden channels/groups and PIN-locked groups are excluded. Matching visits 100
compact lineup records per timer tick; search visits 200 and retains at most
150 results. Each station retains its best 150 feeds while counting additional
matches. Five row nodes are reused, including the partly visible next row;
only visible rows hold logo URIs. Matching pauses while navigation or playback
has focus. Leaving Local or changing profile stops its request/timer and releases
the view. Import completion triggers matching again, so a slow startup import
does not leave the station list stuck at zero matches.

Run from Source settings:

```powershell
npm exec --package brs -- python Roku/tools/test_station_matcher.py
python Roku/tools/package.py
python Roku/tools/package_store.py
node Roku/tools/test-local-browser.cjs
```

The browser check uses the real packaged BrightScript/SceneGraph with fixture
HTTP responses. Its test-only copy observes view state and supplies the search
text through the existing keyboard handler. It checks 21 stations, multiple
feeds, actual fixture HLS playback beyond one second, fresh rendering and exact
focus restoration after playback, offscreen station restoration, the 150-result
search limit, five pooled rows, error/retry, and cancellation of a pending request.
`ROKU_LOCAL_SOURCE` selects the full ZIP; `ROKU_TEST_BASE_SCENE=1` tests the older
model's fallback scene. Run these sequentially because they share a fixture ZIP.

This verifies the software behavior, not hardware memory, speed, codecs or
certification. Matches and search use the loaded lineup: an Xtream category that
has not been opened is not yet searched. Deferred discovery across unloaded
categories, the Android sidebar, and remaining screen details are parity work.
