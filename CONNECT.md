# Rooster TV Connect on Roku

This repository now builds two isolated Roku products from one checkout.

| Product | File | Contents | Cold launch |
| --- | --- | --- | --- |
| Connect only | `dist/roostertv-roku-connect.zip` | Receiver scene, Connect protocol, pairing, approvals, local exact lookup, player, watch events. No full app code. | `ConnectScene` |
| Connect + Full | `dist/roostertv-roku-connect-full.zip` | The same receiver plus the full Rooster TV app (`MainScene`, fallback `MainSceneBase`, views, sync, catalog). | `ConnectScene`; **Open full Rooster TV** swaps to the full Scene; Settings has **Return to Connect**. |

Store candidates keep the same separation:
`dist/roostertv-roku-connect-store.zip` and `dist/roostertv-roku-connect-full-store.zip`.
`dist/roostertv-roku-connect-builds.json` records file names, byte counts, SHA-256 hashes, file lists and manifest keys for both products.

## Build and check

```sh
python tools/package_connect.py --check   # validate allowlist, closure and manifest rules
python tools/package_connect.py           # build both Connect products in dist/
python tools/package_connect.py --out-dir /tmp/roku-connect
python tools/package_store.py --product connect
python tools/package_store.py --product full
python tools/test_connect_package.py      # packaging and receiver static checks
python tools/package.py --check           # existing full-app packaging check
```

The Connect-only allowlist is explicit in `tools/package_connect.py`. The build fails if the package has a missing static `pkg:/` dependency, a full-app file, the full scene name, the full-app button label, or a manifest key for the combined product. The combined manifest adds `connect_product=full`, `connect_full_scene=MainScene`, `connect_full_fallback=MainSceneBase` and `connect_full_label=Open full Rooster TV`.

## Receiver design

- `source/main.brs` creates a small outer `ConnectScene` and owns the OS lifecycle: `externalInput`, `deepLink`, `memWarning`, `exitApp`, `roInput`, low-memory events and language globals. It does not create the full Scene on a Connect launch. When the combined product chooses the full app, the old screen is closed and a new screen is created from the manifest full scene name. A deep link or add-on URL never grants Connect access; it is handed to the full app only after a local choice.
- `components/connect/ConnectScene.xml/.brs` owns beacon launch completion and the receiver Group. `components/connect/ConnectReceiver.xml/.brs` is the receiver UI and state machine.
- `components/Connect.brs` holds the v1 protocol client, installation proof in the private `connect` registry section, device-code sign-in, receiver token session, local exact lookup and task dispatch.
- `components/connect/ConnectTask.xml/.brs` runs all HTTP in a SceneGraph Task. `inbox/wait` long-polls (20 s) on `pollTask`; acknowledgements, events, decisions, heartbeats, redemption and end calls use `sendTask`, so idle polling never blocks progress or pause/stop.
- Pairing shows an 8-digit code in two groups with countdown, New code (server replaces the old challenge) and Cancel. Only local key events can answer approval prompts. Prompt focus starts on Keep watching/Decline and requires a key release before Select. Remote `select`/`back` commands are rejected while a prompt is open.
- Guest gate is stored in the registry as a non-identifying flag. It shows a neutral **Guest** screen with no host name, title, profile or history and blocks the full-app action until a local **Choose profile** action clears it through `sessions/end` with `reason: "profileSelected"`. The profile screen reads an optional configured `localProfiles` registry table. Locked profiles verify a local PIN (`pinHash` SHA-256 or configured local PIN) on the TV; when no PIN data exists it shows a sign-in/complete-profile request and does not clear the gate. PIN digits are never sent to the server or written to logs.
- Handoff (`openItem` mode `handoff`) exchanges `transferRef` for a direct descriptor with `media/redeem`, builds a fresh `ContentNode` and one `Video` node, and opens the media directly. No playlist, guide, catalog, source search or preview is read.
- Play using TV (`openItem` mode `local`) uses `Connect_LocalExact`: one lookup in a user-configured local table (`exactMappings` array or keyed table, with legacy `exactIndex` fallback) keyed by typed live/episode/movie/catchup identity. Entries are strictly validated: HTTPS only, no URL credentials or control characters, bounded IDs/title, known content types and optional expiry. Malformed or expired entries are ignored and a miss returns `NO_EXACT_MATCH`, telling the viewer to ask the phone for **Send this stream**. It never downloads or walks an M3U list and never switches modes by itself.
- Playback state starts at `opening`. `firstFrame` is sent only when the Video node reports `playing`; state changes send `playing`, `paused`, `buffering`, `seekSettled`, `ended` or `error`. Playback commands are matched against the active session and item, and the item sequence changes on every load. Media refresh runs near expiry; one refresh retry is allowed on a stream error, then the error is reported with no URL in the message. For member local-mode sessions, each event includes the active TV profile's numeric `profileId` when the `localProfiles` entry has a `profileIndex` (or numeric `index`/`profileId`/`id`); guest sessions never send a profile id.
- Up Next reads `next` (`{ref, content, preview}`) from `openItem` (and accepts legacy `nextRef`/`nextContent`). Near the end it shows an Up Next card, reports `nextOffered`, and calls `sessions/advance` with `nextRef`, the scoped successor and `localConsent` only when local OK confirmed. Member sessions can auto-advance when the card expires; guest and host-source sessions require a local OK on the TV remote. Back or the remote `cancelNext` command reports `nextDismissed`. The returned `transferRef` is redeemed and the single Video node loads the next item. A remote key never advances Up Next.
- `sessions/end` sends the final observed position, duration, time and state under the original session. Replaced sessions clear local state without exposing the previous item.
- The media URL, headers, tokens, code and installation secret are never written to labels, logs, registry or route state. Only `receiverId`, `generation`, `token` and the guest-gate flag are stored in the private `connect` registry section.

## Known gaps before claiming full hardware acceptance

- No BrightScript compiler or physical Roku was available in this environment. The package builds, allowlists, XML well-formedness and static checks pass, but no channel was installed or played on hardware.
- Roku has no built-in QR renderer in this code. Pairing shows the code and the server issues a QR handle; a visual QR image is not drawn yet.
- `Play using TV` exact lookup reads a configured local mapping table only. It does not import a TV source setup or create mappings.
- Connect-only account sign-in uses the device-code RPC flow and stores tokens in the channel registry. Local profile selection needs a configured `localProfiles` table; a locked profile without local PIN data is blocked and asks for sign-in/full-app profile completion.
- No BrightScript runtime is available here, so Up Next, profile PIN entry and exact-mapping validation are covered by static source checks and packaging tests only.
- Roku store certification, 4 MB store checks and hardware performance gates remain open. The combined ZIP is about 3.43 MiB and the Connect-only ZIP is about 435 KB at the time of writing.
