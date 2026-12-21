# Sports broadcaster matching checks

`components/RoosterMatch.brs` uses the owned Android TV broadcaster aliases and
exclusions for its network fallback. ESPN+ stays distinct from ESPN, FS1 recognizes
FOX Sports 1, local FOX excludes FOX News, and an unknown regional network needs
every distinctive name word. Replay services and separator banners are rejected.
Guide matches, blocked channels, and existing manual-pick ranking remain in place.

The compact rules are loaded once per component from `assets/sports-networks.json`;
they do not trigger network requests. Suggestions retain the existing eight-result
limit. Regenerate the rules and check production behavior from `Source settings`:

```powershell
python Roku/tools/sync_sports_networks.py
npm exec --package brs -- python Roku/tools/test_sports_networks.py
python Roku/tools/package.py
python Roku/tools/package_store.py
```

The model check reads the actual packaged-resource path through the interpreter's
`--root` option and exercises both the network fallback and preservation of blocked
channels and guide matches. Full and store sources also require BrighterScript
validation.

For a BrightScript/SceneGraph browser test, install Playwright, brs-engine, and
brs-scenegraph in the locations used by `test-sports-days-browser.cjs`, then run:

```powershell
python Roku/tools/sports_network_browser_fixture.py
$env:ROKU_SPORTS_ZIP = Join-Path $env:TEMP 'rooster-sports-network-fixture.zip'
node Roku/tools/test-sports-days-browser.cjs
```

The fixture ZIP adds a debug observation only to the temporary test copy. The
browser test navigates actual Sports screens, checks civil-date requests, opens
a game, and checks its proposed local FOX channel while FOX News and FOX Sports 1
are present in the same playlist. The production ZIP excludes the observation.
Browser results do not establish Roku hardware performance or codec compatibility.
