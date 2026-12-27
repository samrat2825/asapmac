# Contributing to ASAP

Issues and pull requests are welcome. You need macOS 14 or later and the Xcode Command Line Tools; running the tests also needs full Xcode.

## Set up

```sh
git clone <your fork>
scripts/dev-cert.sh          # once, see below
scripts/bundle.sh            # builds build/ASAP.app
open build/ASAP.app
```

`scripts/dev-cert.sh` creates a local self-signed signing identity, so macOS keeps the permission across rebuilds. Without it every build is ad-hoc signed and you grant it again each time. The identity is called "MacPad Dev", the app's earlier name, so that existing setups keep working.

Quit any other copy of ASAP before opening a new build: two copies would both listen for the hold key.

## Make a change

1. Work on a branch. Keep it small and to one topic.
2. Add or update a test in `Tests/ASAPTests` when you change logic that can be tested without a trackpad.
3. Run `swift build` and `swift test`, then try the app on a real trackpad.
4. Open a pull request. CI builds, tests and packages on macOS.

## Where things are

| Path | What is there |
|---|---|
| `Sources/ASAP/Controller.swift` | The hold key, trackpad input and what opens when |
| `Sources/ASAP/Overlay.swift`, `Layout.swift` | The pad's views and its zones |
| `Sources/ASAP/Runner.swift` | Bolt Run |
| `Sources/ASAP/Mascot.swift`, `MascotArt.swift` | The pets on the shelf and the ASAP mascot |
| `scripts/icon.sh` | Renders `docs/icon.svg` into `Assets/AppIcon.icns` |
| `scripts/mockups.sh` | Renders the README pictures from the app's views (needs ffmpeg) |

The mascot's shapes come from `docs/mascot.svg`. After changing that file, copy its path data into `MascotArt.swift`.

## Names that must not change

Some identifiers still say "MacPad". Installed copies depend on them for saved data, permissions and updates: the bundle ID `com.macpad.app`, the Keychain services, the `Application Support/MacPad` folder, the `macpad://` Spotify callback and the update feed URL.

## Ideas worth picking up

Custom zone layouts, per-app profiles, Developer ID signing and notarization.
