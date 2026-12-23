<p align="center">
  <img src="docs/icon.png" width="128" height="128" alt="SideKick icon">
</p>

<h1 align="center">SideKick</h1>

<p align="center">
  <b>Program your mouse's side and middle buttons on macOS, and get smooth scrolling.</b><br>
  Free and open source. Works with any mouse, no vendor software needed.
</p>

<p align="center">
  <a href="https://vishwanath16.github.io/SideKick/"><b>Website</b></a> ·
  <a href="https://github.com/vishwanath16/SideKick/releases/latest/download/SideKick.zip"><b>Download</b></a>
</p>

---

Cheap mice often have extra side buttons but no software for Mac. SideKick lets you program those
buttons like Logitech's software does. It **remembers your setup** and **starts by itself when you log in**,
so you only set it up once.

## Features

**Buttons**
- Program the middle button and any side buttons (Button 4, Button 5, …)
- Separate actions for **Click**, **Double Click** and **Hold**
- Actions you can assign:
  - any **keyboard shortcut** you record
  - **system actions**: Mission Control, App Exposé, Show Desktop, Launchpad, switch Spaces, Spotlight, screenshots, Lock Screen
  - **browser actions**: Back/Forward, new tab, close tab, reopen tab, next tab, previous tab
  - **editing**: copy/paste/undo
  - **media keys**: play/pause, next track, previous track, volume
  - **open an app**
  - **macros**: several shortcuts in order, with delays and repeats
  - **disable the button**
- **Per-app profiles**: give a button different actions in Chrome, Photoshop or any other app. Buttons you don't customize use your *All Apps* settings.

**Scrolling** (mouse wheels only; trackpads and Magic Mouse are left alone)
- Smooth scrolling (Off / Regular / High)
- Trackpad simulation: momentum, and swiping between pages in Safari
- Reverse scroll direction for the mouse only
- Speed and acceleration, plus a precision mode for slow wheel movement
- Hold a modifier key while scrolling:

  | Default key | Action |
  |---|---|
  | ⇧ | Scroll horizontally |
  | ⌘ | Zoom in or out |
  | ⌃ | Scroll swiftly |
  | ⌥ | Scroll precisely |

  You can change each key in the Scrolling tab.

**Lights & Pointer** (HyperX mice)
- Control the light on the HyperX Pulsefire Core and Pulsefire FPS Pro: solid, breathing, heartbeat, candle, color cycle, fade on click, change on click or off, with brightness and speed
- Every effect works with a single color, 2 to 12 colors you choose, or a 12-color rainbow
- Optionally turn the light off when you're not using the Mac
- A separate pointer speed for HyperX mice, with an option to turn acceleration off
- Lighting needs **System Settings → Privacy & Security → Input Monitoring**, because macOS treats the mouse's lighting connection like a keyboard
- SideKick doesn't write to the mouse's memory, so lighting works only while SideKick is running. Changing the mouse's own DPI steps or polling rate isn't supported

**Everything else**
- Menu bar app with no Dock icon and very little CPU or memory use
- Settings are saved automatically, and you can export and import them
- Starts at login
- A button tester shows exactly which button number your mouse sends

## Install

**With Homebrew:**

```bash
brew install --cask vishwanath16/tap/sidekick-mouse
```

Then allow SideKick under **System Settings → Privacy & Security → Accessibility** (step 4 below).

**By hand:**

1. Download [SideKick.zip](https://github.com/vishwanath16/SideKick/releases/latest/download/SideKick.zip) from the [latest release](../../releases/latest) and unzip it.
2. Move **SideKick.app** to your **Applications** folder.
3. Open it. The app isn't notarized by Apple, so the first time macOS will block it. To allow it:
   - Go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway**.
   - Or run this in Terminal: `xattr -dr com.apple.quarantine /Applications/SideKick.app`
4. When asked, allow SideKick in **System Settings → Privacy & Security → Accessibility**.
   macOS requires this permission for any app that reads mouse buttons or sends keystrokes.

Then click the mouse icon in the menu bar and choose **Settings…**.

Requires macOS 13 Ventura or later. Works on Apple Silicon and Intel Macs.

## Privacy

SideKick runs entirely on your Mac. It makes no network connections, collects no data, and has no analytics.
Your settings are kept in `~/Library/Application Support/SideKick/config.json`.

## Build from source

You need Xcode, or the Xcode Command Line Tools with Swift 5.9 or later.

```bash
git clone <this repo>
cd SideKick
./build.sh install     # build, copy to /Applications, launch
./build.sh             # build only → build/SideKick.app
./build.sh release     # universal build + zip → build/SideKick-<version>.zip
```

Local builds are ad-hoc signed. macOS ties the Accessibility permission to a specific build, so after each
**rebuild** you have to turn the permission on again. Restarts don't affect it.
To keep the permission across rebuilds, sign with your own certificate:
`SIGN_IDENTITY="Apple Development: you@example.com" ./build.sh install`

### Publishing a release

Push a version tag. GitHub Actions builds the universal app and attaches the zip to a new release:

```bash
git tag v1.0.0
git push origin v1.0.0
```

### Code layout

| Path | What it does |
|---|---|
| `Sources/SideKick/Engine/MouseMonitor.swift` | Event tap. Catches button presses and detects click, double click and hold. Chooses the per-app profile |
| `Sources/SideKick/Engine/ScrollEngine.swift` | Smooth scrolling, trackpad simulation, acceleration and modifier-key features |
| `Sources/SideKick/Engine/ActionPerformer.swift` | Sends shortcuts, media keys and clicks, and opens apps |
| `Sources/SideKick/Engine/LightingController.swift` | HyperX lighting. Uses the packet format documented by [OpenRGB](https://gitlab.com/CalcProgrammer1/OpenRGB) |
| `Sources/SideKick/Engine/PointerController.swift` | Separate pointer speed for HyperX mice |
| `Sources/SideKick/Engine/MacroPlayer.swift` | Plays macros |
| `Sources/SideKick/Model/` | Data model and the settings file (`ConfigStore`) |
| `Sources/SideKick/System/` | Accessibility permission and start at login (`SMAppService`) |
| `Sources/SideKick/App/` | App entry, menu bar icon, live status, developer links |
| `Sources/SideKick/UI/` | SwiftUI settings window |

## Contributing

Bug reports and ideas are welcome. Open an issue or email **vishwanath.work@gmail.com**.
Pull requests are welcome too. Please keep them focused, and check that `./build.sh` succeeds.

## Support

Hi! I'm a data engineer, and I build open source apps and tools. If SideKick is useful to you:

- Follow me on X: [@vishwanath_code](https://x.com/vishwanath_code)
- [Buy me a coffee ☕](https://buymeacoffee.com/vishwanath)

## License

[MIT](LICENSE)
