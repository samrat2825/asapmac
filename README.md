# <img src="docs/icon.svg" width="40" alt="ASAP mascot"> ASAP

Hold a key, and your Mac's trackpad becomes a control pad. Let go, and it's a trackpad again.

While the key is held (Right ⌘ by default; change it in **Settings → General** to any one, two or three of ⌘, ⌥, ⌃, ⇧ and fn), a translucent pad appears on screen mirroring your trackpad:

- **Buttons** (the row along the top of the pad): press the trackpad on one, or double-tap it. Play / Pause (also a two-finger tap) opens the music cards too.
- **Shelf** (above the dashed pad): Timer, Music Cards, Mirror, ASAP Run, Deck Notes and Screenshot. Scroll it with two fingers (sideways only on a locked pad while the pointer is elsewhere; the half-visible tile says there is more) for Cards, Breathing, Speed Test, Favorites, AI Limits, My Tasks, Snippets, My Servers, Color Picker and ASAP Chat, followed by your own [widgets](#widgets). The outline is your whole trackpad and the shelf sits outside it, so a finger never lands on a shelf tile: with the key held, move the pointer with a finger in the middle of the pad and click. The ASAP mascot lives on it; pick a pixel-art cat, dog, fox, rabbit, panda, frog, duck, penguin or none instead, under Settings → General → Pet. It sits, strolls and naps on its own. With the pad locked (or a mouse), click it to hear it, twice to make it swipe a paw (ASAP leans in), three times to send it running a lap of the shelf; hold the pointer just above the shelf and it walks over.

A feature that takes the pad's place (ASAP Run, Breathing, Deck Notes, Cards, Favorites, My Tasks, Snippets) is on the back of it: the pad flips over, and flips back when you close it.
- **Left edge**: brightness slider. Slide a finger up or down.
- **Right edge**: volume slider.
- **Button row** (inside the pad): Previous, Play / Pause, Next and Draw; the first three go to Spotify whenever it is running, otherwise to whatever is playing.
- **Gesture trackpad**: press Right ⌘ + Right ⌥ (change it in **Settings → Gestures**) and the whole trackpad is for shapes until you press **Esc**. Draw one with one finger and it runs an action, or swipe two fingers: up opens Safari, down Notes, left Calendar, right Finder (change them in **Settings → Gestures**). It starts with S (draw on screen), O (mirror), ✓ (tasks), △ (timer), C (pick a color) and Z (chat, or mini games); change them or teach your own in Settings.
- **Snippets**: text ASAP pastes for you, from the searchable Snippets tile on the pad (give it a shape under Settings → Gestures) or a button. Press **Right ⌘ + Right ⌥ + S** to open the list (change it under Settings → General), and add or edit them there. Your clipboard is put back afterwards. Snippets are saved as plain text, so keep passwords out of them.

Free, open source (MIT), no account needed, no tracking.

![ASAP demo: slide the volume, draw a circle](docs/demo.gif)

## How to use it

| | |
|---|---|
| ![The pad with a finger on the volume slider](docs/hero.png) | **Hold Right ⌘.** The pad appears. Slide a finger up or down the **left edge** for brightness and the **right edge** for volume. Click **Previous**, **Play / Pause** or **Next** in the button row. Buttons open on a click (press the trackpad while the finger is on one), never on a mere touch. |
| ![A Z drawn on the pad](docs/shapes.png) | **Draw a shape on the gesture trackpad.** Teach your own in Settings → Gestures (a Z for Undo, say): draw it three times, name it, pick its action. The name flashes when it is recognized. Let go of the key and the trackpad is a trackpad again. |
| ![Red lines drawn over a window with the drawing badge at the top](docs/screen-draw.png) | **Draw on Screen.** Click **Draw** on the pad or pick it from the menu bar. Press and drag to draw anywhere, for pointing things out while sharing your screen. ⌫ clears, esc stops. |

The pictures are rendered from the app's own views by `scripts/mockups.sh`.

## Settings

**Settings…** in the menu bar opens four tabs:

- **General**: the hold key, the Snippets shortcut, pet, placement (left, centre, right), size, opacity, launch at login, the widgets folder and anonymous usage sharing. Double-tap the hold key or press **⌃⌥L** to lock the pad on; again to release. The pad's outline is dashed while unlocked and solid while locked. A locked pad can also be clicked and its sliders dragged with the pointer; clicks outside it pass through.
- **Layout**: reorder or hide the shelf's tiles, and choose the four buttons inside the pad.
- **Gestures**: the gesture trackpad's shortcut, its two-finger swipes and the shapes it recognizes. Teach a new one by drawing it three times.
- **Widgets**: your own numbers and graphs for the shelf; see [Widgets](#widgets).

Settings are saved in `~/Library/Application Support/MacPad/config.json`.

## Draw on your screen

Click **Draw** on the pad, press **⌃⌥D**, or pick **Draw on Screen** from the menu bar. A red pen takes over the trackpad: press and drag to draw anywhere on screen, for pointing things out while sharing your screen in a call. Moving without pressing still moves the pointer. **⌫** clears, **esc** stops. Share your whole screen, not a single window, so the drawing is captured.

Only one built-in feature is open at a time: opening another closes the one before. A running timer keeps counting.

## Timer

Click **Timer** on the shelf. A list opens beside it, and while it is open the whole trackpad is that list: slide up or down its **left half** and lift on **15**, **25** or **40** minutes. The last row is **− time +** for any other length, in steps of five. Lifting on the right half closes the list.

The running timer grows out of the notch, then shrinks to a strip with the time beside it, and stays there after you let go of the hold key. Point at it to open it again, then pause or stop it. It opens by itself when time is up and rings until you stop it. Quitting ASAP forgets it.

## Mirror

Click **Mirror** on the shelf to check how you look before a call: your camera shows under the notch and the pad stays usable. Click Mirror again press **Esc**, or let go of the hold key to close it; on a locked pad, clicking the picture closes it too. The camera is off whenever the mirror is not showing.

## Breathing

Click **Breathing** on the shelf. A green-to-purple ring takes the pad's place and paces three seconds in (it grows), three held, four out (it shrinks), for a minute, then says well done, with **Breath Again** to start over. **Esc** closes it.

## Speed Test

Click **Speed Test**. Download and upload are measured together under the notch by macOS's own `networkQuality` (ten seconds at most; a fast line can move well over 200 MB), with the speed updating live. The button stops a test under way and runs it again afterwards. The arrow opens ping and upload speed. **Esc** or clicking **Speed Test** again closes the card.

## ASAP Chat

Click **ASAP Chat** on the shelf for a quick question; the answer comes from Apple's on-device model, so it is free and works offline. Nothing is saved: closing the card forgets the chat. It cannot do anything on your Mac. **Esc** closes it.

The tile appears only on Macs with Apple silicon, macOS 26 or later and Apple Intelligence turned on.

## Cards

Click **Cards** on the shelf, then **Add Cards**: the pad flips over, the details go on the left and the card is drawn on the right. **Esc** flips back. Visa, Mastercard, RuPay and American Express are told from the number; type, bank and network are menus; the colour follows the bank (an approximation, not the bank's card art) unless you pick your own. CVV is optional.

On the pad, swipe two fingers up, down or sideways while holding the key (or press the arrow keys, or click a card behind) to go through the stack. **Space** asks for Touch ID or your password and then shows the number, expiry and CVV, each with a copy button; **Edit** appears above the card. **Esc** closes. Opening Cards the first time asks for Touch ID or your password. Cards are encrypted with a Secure Enclave key, so they can't be copied to another Mac, and are never sent anywhere (Macs without a Secure Enclave keep them in the Keychain). Every saved card shows in the stack. Screenshots show masked cards, but leave the pad out while a card is being typed in or its details are shown; don't count on that for screen shares, as newer capture APIs can ignore it.

## Favorites

Click **Favorites** and click **Add Favorites**: the pad flips over to a short form, where you type a name and number or pick someone from Contacts. To remove someone, pick their face, point at their name, click the bin that appears and confirm with **Delete**; to change them, remove and add them again. Click a face (or swipe two fingers while holding the key), then click FaceTime or Message; the pad unlocks and gets out of the way. With WhatsApp installed, a third button opens the person's chat there, where the call button is; WhatsApp has no link that starts a call. It needs the number with its country code. **Esc** closes.

## My Tasks

Click **My Tasks** on the shelf. Click a circle to mark a task done; done ones move below the line, and the count at the top shows how many are done. **Add Tasks** opens a text field: type, pick **High**, **Medium** or **Low** if you like, and press **Return** or click **Done**. While it is open, **×** replaces each circle or tick and deletes the task. Tasks are saved on this Mac. **Esc** closes.

## AI Limits

Click **AI Limits** to see how much of your subscriptions' limits is left, and when each resets. For Claude, ASAP asks the Claude Code installed on your Mac (`claude -p /usage`). With the ChatGPT app installed, a second row asks the `codex` tool inside it; those are the limits of its coding agent (Codex), as ChatGPT offers none for ordinary chats. With the Antigravity CLI (`agy`) installed, a Gemini row asks `agy usage --json`. None of them cost tokens. **Esc** closes the card.

## Widgets

Put numbers and graphs on the shelf. **Settings → Widgets** has a searchable catalogue (crypto, weather, air quality, currency rates, npm downloads, GitHub stars): click **Add**, then arrange or hide it under **Settings → Layout**. **Right ⌘ + Right ⌥ + ,** opens Settings. To make your own, click **Create your own…**:

1. Give it a name.
2. Paste a link or a `curl` command from the service's help pages, or pick **Try an example**. You can also fill in the link, headers and body one by one.
3. Click **Get Data**, then choose the big number and the graph from what came back.
4. Click **Save**. The button appears at the end of the shelf the next time the pad comes up; click it for fresh data.

The request, including any API key, is kept in your Mac's Keychain. ASAP only sends it to the link you gave; a pasted command is never run in Terminal.

### Scripts (for developers)

For data that needs more than one request, open **Settings → Widgets → Open Scripts Folder…**, copy a script in and make it executable (`chmod +x`).

A widget is any executable file (start a script with `#!`) that prints JSON and exits with code 0:

```json
{"title": "EC2 CPU %", "value": "41", "detail": "last 3 hours", "points": [32, 38, 35, 41]}
```

All four are optional, but it needs a `value` or `points`. Without a `value`, the last point is shown. It has 20 seconds and may print up to 64 KB. If the card shows an error, run the script in Terminal to see why. Start from [examples/widgets](examples/widgets): Bitcoin's price (no setup on macOS 15 or later) and an EC2 instance's CPU (needs the AWS CLI).

**A widget can do anything you can, and ASAP holds a powerful permission. Only add scripts you have read or wrote yourself.**

## My Servers

Scroll the shelf to **My Servers**. In **Settings → Servers**, add a server (the display name is optional). Choose SSH or Prometheus API, test the connection, and save it. If you have multiple profiles, use the card's arrows to switch between them. The card refreshes every 5, 15, 30 or 60 seconds while visible. Failed refreshes preserve the last reading with an unavailable warning.

- **SSH:** pick a host from your `~/.ssh/config`, which brings its own address, username, port and key. For a server that isn't listed there, choose **Enter manually** and give the address (IP or hostname), and optionally a username and port. Login uses SSH keys, not passwords. Run the command shown under **Before you test** once in Terminal to accept the host key. For a `.pem` key file, add it to `~/.ssh/config`. ASAP uses the system SSH client with strict host-key checking and reads Linux CPU counters, memory availability and the root filesystem. No root access, agent installation, or extra listening port is required. An existing SSH control connection can be reused by OpenSSH when configured.
- **Prometheus API:** enter the base URL (such as `https://prometheus.example.com`), the exact node exporter's `instance` label (often host:9100), optional `job` label, and mount point (default /). The endpoint must serve the Prometheus instant-query API and Linux node exporter metrics. Optionally supply a bearer token; tokens require HTTPS and are saved in macOS Keychain. Do not expose an unauthenticated Prometheus instance publicly.
- CPU is measured from two one-second-separated counters over SSH and a two-minute rate over Prometheus. Memory uses available RAM, and disk is physical used space of the selected filesystem. The two methods may differ slightly at a given moment.

The first version supports Linux servers (including cloud VMs and home servers); Windows and other operating systems need their own metric collectors. Server data stays local to ASAP except for requests to the configured server. As with other on-screen cards, full-display screen sharing may show the monitor.

## Deck Notes

Click **Deck Notes** on the shelf: the pad flips over and stays up, also while you switch to your slides. Choose **New Notes**, type a cue and press Return (⌥Return starts a new line); each one is added to the list. The pencil edits a note and the bin deletes it. Scroll the list, and use the two **A** buttons to change the text size. **Esc to exit** (or the Esc key) flips it back; while the notes are up, Esc does not reach the slide show. The pad asks to be left out of screen captures, but don't count on it. The app saves plain text in local preferences. Avoid storing secrets.

**Sharing a display can show this window.** Share just your slide window or browser tab and check from a second device before revealing anything. Cover hides the contents manually. Reopening starts covered. ASAP cannot detect or prevent capture.

## Music Cards

Click **Music Cards** on the shelf; while a song is playing they also open by themselves when the pad does. Spotify is opened in the background if it is not running. The cover of the song Spotify is playing appears under the notch, with the songs before and after it. While holding the key:

- **Tap two fingers** on the middle pad: play or pause. Moving two fingers scrolls the shelf; change songs with the Previous and Next buttons or by clicking a card.
- **Hold one finger still** on the middle pad: keeps skipping forward until you lift it.

Letting go of the key closes the cards. ASAP controls the Spotify app on your Mac, so macOS asks once for permission. If the card says to allow it, turn Spotify on for ASAP under System Settings → Privacy & Security → Automation.

The covers fill in as songs play: a song ASAP has not seen yet shows a soft gradient in place of its cover.

## ASAP Run

Click **ASAP Run** on the shelf. The pad spins into an endless runner drawn like a subway map on black: the ASAP mascot runs along the lines, and you press **Space** to jump stacks of coloured keyboard keys that keep coming faster. Stacks grow to three keys at 150 points, and wide keys join at 300. Your best score is kept. Jumping and crashing make a sound; **M** or the pill above the game mutes it. **Esc** or switching apps closes it. While it is open, Space goes to the game and not to other apps.

## Updates, feedback and usage counts

- **Updates:** released builds update themselves with [Sparkle](https://sparkle-project.org); **Check for Updates…** is in the menu.
- **Feedback:** **Send Feedback…** opens a form in your browser with the ASAP and macOS versions filled in.
- **Usage counts:** off unless you agree. **Share Anonymous Usage** in the menu turns it on or off. It sends, through [TelemetryDeck](https://telemetrydeck.com): which features you open (not which app, folder or snippet), whether the permission is granted, the ASAP and macOS versions, your Mac model, screen size, language, region, time zone and appearance settings, and how often and how long ASAP is used, under a random ID. It never sends keys, cards, contacts, notes, tasks, song names, widget names, files or screenshots.

### Releasing

Tagging `v*` builds, signs and publishes the DMG and the update feed. It needs three repository secrets: `SIGNING_CERT_P12` (base64 of the signing certificate and key), `SIGNING_CERT_PASSWORD`, and `SPARKLE_PRIVATE_KEY` (exported with `generate_keys -x`). Keep a copy of both keys: without them, installed copies cannot be updated.

## Install

1. Download `ASAP-<version>.dmg` from [Releases](../../releases) and open it.
2. Drag `ASAP.app` to `Applications` and open it. Builds are not notarized yet, so macOS will ask you to confirm in **System Settings → Privacy & Security → Open Anyway**.
3. Grant the permission. ASAP needs it to see when ⌘ is held and to stop the cursor moving while you use the pad. In System Settings → Privacy & Security the pane is called **Accessibility** before macOS 27, **Device Control and Data Access** on macOS 27.0 to 27.2, and **System & App Protection Override** on 27.3 and later (click +, choose ASAP, then the grey "Override System Protections" button). The ASAP menu shows whether the permission is active.
The first time, a welcome window walks you through this permission and lets you try the pad; **Replay Welcome Tour** in the menu bar shows it again.
4. ASAP lives in the menu bar. Hold Right ⌘ for a moment, or hold it and touch the trackpad. Change it in **Settings → General** to any one, two or three of ⌘, ⌥, ⌃, ⇧ and fn.

Requires macOS 14 Sonoma or later. Apple silicon and Intel.

## Build from source

Only the Xcode Command Line Tools are needed.

```sh
scripts/bundle.sh         # builds build/ASAP.app
scripts/dmg.sh 0.1.0      # wraps it in build/ASAP-0.1.0.dmg
open build/ASAP.app
```

`scripts/icon.sh` renders `docs/icon.svg` into `Assets/AppIcon.icns`; the shelf and game mascot is `docs/mascot.svg`, its paths copied into `Sources/ASAP/MascotArt.swift`.

`swift build` builds the bare binary, `swift test` runs the tests (needs full Xcode for XCTest). Run `scripts/dev-cert.sh` once so rebuilds keep the same signature and macOS keeps the permission.

## How it works

- Finger positions come from the private `MultitouchSupport` framework. It is the only way to read absolute finger positions on macOS, and the reason this app can never ship on the Mac App Store.
- A `CGEvent` tap watches the ⌘ key and drops mouse events while ⌘ is held and a finger is on the pad.
- Shapes are matched with the $1 Unistroke Recognizer against the samples you drew when teaching them.
- Media keys are posted as system-defined events. Volume is set through AppleScript, brightness through the private `DisplayServices` framework.
- The pad is an `NSPanel` with a SwiftUI view. Zones are a plain array in `Sources/ASAP/Layout.swift`; add or rearrange them there.

## Known limits

- Clicks and scrolls on the trackpad are swallowed while the hold key is down, except a click on the shelf made with a finger in the middle of the pad.
- Release builds are signed with a self-made certificate and not notarized, so macOS asks you to confirm opening them.
- Private API: a macOS update could break finger tracking.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Issues and pull requests are welcome.
