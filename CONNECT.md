# Rooster TV Connect on Roku

Connect advertises the Roku on the local network while the channel is open. It uses the ordinary RoosterTV player, profile, and watch history.

- Sign in to the same RoosterTV account on the Roku and remote to connect without a code.
- For a guest remote, open **Settings → Rooster TV Connect → Show guest code** on the Roku. Select the Roku in the remote’s Connect screen and enter the code before it expires.
- Choose **Disconnect local controller** on the Roku to end control and invalidate outstanding codes.
- When discovery is unavailable, use **Find by local address** in the remote and enter the Roku’s local IPv4 address.

Ordinary sign-in supplies a short-lived account proof. The Roku checks the proof locally, then polls the remote over HTTPS. The remote’s certificate is bound to the local pairing exchange. Commands, results, and playback handoff stay on the LAN. Watch history sync uses the ordinary RoosterTV account path.

Both Roku package variants start the same LAN receiver and player. The Connect package restricts add-on resources for its store variant. The full package keeps the unrestricted catalog.

| Package | Output |
| --- | --- |
| Connect | `dist/roostertv-roku-connect.zip` |
| Connect + Full | `dist/roostertv-roku-connect-full.zip` |

```sh
python tools/package_connect.py --check
python tools/package_connect.py
python tools/package_store.py --product connect
python tools/package_store.py --product full
```

The package manifest report is `dist/roostertv-roku-connect-builds.json`.
