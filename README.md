<div align="center">

<img src="assets/app-icon.png" width="116" height="116" alt="A Music Ball Icon" />

# A Music Ball

**A living, physics-driven floating orb & morphing music player for macOS.**

[![macOS](https://img.shields.io/badge/macOS-14.0%2B-0A84FF?style=for-the-badge&logo=apple&logoColor=white)](#installation--downloads)
[![Architecture](https://img.shields.io/badge/Universal-arm64%20%7C%20x86__64-5E5CE6?style=for-the-badge)](#installation--downloads)
[![Swift](https://img.shields.io/badge/Swift-5.9%2B%20AppKit%20%2B%20SwiftUI-FA7343?style=for-the-badge&logo=swift&logoColor=white)](#build-from-source)
[![Version](https://img.shields.io/badge/Release-v1.6.0-06F0FF?style=for-the-badge&labelColor=0D1117)](CHANGELOG.md)
[![License](https://img.shields.io/badge/License-GPL--3.0--or--later-FF2884?style=for-the-badge)](LICENSE)
[![Author](https://img.shields.io/badge/Author-harmless--bot-161B22?style=for-the-badge&logo=github)](https://github.com/harmless-bot)

[**Showcase**](#-live-showcase) • [**Downloads (DMG & Source ZIP)**](#-installation--downloads) • [**Gestures & Physics**](#-physics--gesture-controls) • [**12 Inline Tools**](#-twelve-inline-tools) • [**Build**](#-build-from-source) • [**License & Credit**](#-attribution--license)

<br/>

<img src="assets/hero-showcase.svg" width="100%" alt="A Music Ball Hero Showcase" />

</div>

---

## Why A Music Ball?

**A Music Ball** turns whatever browser video or music track is playing on your Mac into a tactile, translucent desktop orb that stays above every macOS Space and full-screen app—without cluttering your screen or hijacking your audio.

- **Zero Electron / Zero WebView Bloat:** 100% native AppKit, SwiftUI, Core Animation, Metal/SceneKit, and Accelerate vDSP.
- **Click to Play/Pause · Double-Click to Morph:** Expands seamlessly from your ball anchor into your choice of **Dynamic Island**, **Notch**, or **Halo Disc** player.
- **Live Browser Video Mirroring:** Mirrors playing browser video (`Safari`, `Chrome`, `Edge`, `Brave`, `Firefox`, `Arc`, `Zen`, `Vivaldi`) directly inside the orb at up to 24 fps—including background Safari YouTube tabs across Spaces.
- **Real Physics & Trackpad Fluency:** Velocity throws across multi-display portals, wall bounces, slingshot launch, rotary rim seeking, and axis-locked two-finger swipes.
- **100% Local & Private:** Zero telemetry, zero accounts, zero cloud sync. Every note, bookmark, queue, and listening total stays on your Mac.

---

## ✨ Live Showcase

> Every showcase below (outside the vector diagrams) is rendered directly from **A Music Ball**'s real native Core Animation, SceneKit, and SwiftUI engines.

### 1 · Surface & Motion Engines

Choose between crisp **Cover**, C1-continuous morphing **Elastic**, compositor-animated **Liquid** (`Electric`, `Sunset`, `Citrus`, or `Album`-derived pools with protected sharp center artwork), spinning **Vinyl** with grooves & spindle, or on-demand **3D Sphere**—plus an optional **Soft Animated Aura**.

<div align="center">
  <img src="assets/ball-styles.gif" width="100%" alt="A Music Ball Surface and Motion Styles" />
</div>

### 2 · Five Artwork Compositions

Mix any flat ball style or aura with five independent artwork compositions (`Full cover`, `Inset card`, `Card stack`, `Disc label`, `Photo window`). Framed layouts keep the original image proportions and corners intact while Liquid flows behind them.

<div align="center">
  <img src="assets/artwork-layouts.gif" width="100%" alt="Five Artwork Compositions" />
</div>

### 3 · Three Expandable Player Designs

Double-click (or pinch outward) to morph the ball into three switchable open-player layouts—each with live palette extraction, quick tab/app jump-back (`↗` / `↩`), and an expandable tools drawer:

| Player Design | Dimensions | Highlights |
| :--- | :--- | :--- |
| **Dynamic Island** | `224 × 78 pt` (`320 pt` tools) | Smooth path morph from ball, 40×24 pt live video tile (or full-bleed live video backdrop), auto-hiding controls after 2s |
| **Notch** | `344 × 172 pt` | Album-colored glow outline, square artwork or live video, animated bars, deterministic waveform scrubber & star bookmark |
| **Halo Disc** | `400 × 124 pt` | Overhanging spinning vinyl record with real-time glowing progress ring, draggable seek bar, `±10 s`, and return-to-app toggle |

<div align="center">
  <img src="assets/player-designs.gif" width="100%" alt="Three Expandable Player Designs" />
</div>

### 4 · Settings Studio

Live persistent orb preview paired with dedicated **Appearance**, **Motion**, **Behavior**, and **Bookmarks** pages—respecting macOS **Reduce Motion**, **Reduce Transparency**, and **Low Power Mode** (30 fps cap).

<div align="center">
  <img src="assets/studio-showcase.png" width="88%" alt="A Music Ball Settings Studio" />
</div>

---

## 🎯 Physics & Gesture Controls

<div align="center">
  <img src="assets/gestures-and-physics.svg" width="100%" alt="Physics Engine and Trackpad Gestures" />
</div>

<br/>

| Input / Shortcut | Action | Notes |
| :--- | :--- | :--- |
| **Single Click** | Play / Pause | Latches drag movement after 5 pt so drags never misfire clicks |
| **Double Click** / **Pinch Outward** | Expand / Collapse Player | Expands away from display edges; collapses cleanly back to anchor |
| **Drag** (any part of ball) | Move Freely | Zero magnetic snapping; saved position persists across launches |
| **Quick Release (Throw)** | Inertia Flight & Bounce | Choose `Snappy`, `Bouncy`, or `Heavy` physics; crosses shared monitor edges |
| **Two-Finger Swipe Left / Right** | Next / Previous Track | Axis-locked per gesture; ignores momentum tails; fast whip skips 3× (opt-in) |
| **Two-Finger Swipe Up / Down** | Mac Output Volume | Axis-locked; physical up/down regardless of Natural Scrolling; overscroll spring at `0%`/`100%` |
| **⌥ + Scroll** | Fine Volume (`0.2×`) | Precision 1% adjustments |
| **⌘ + Drag / Scroll on Rim** | Intentional Rotary Seek | Scrubs track timeline around the outer rim |
| **⇧ + Drag** | Slingshot Pullback | Rubber-band pull launches the ball opposite the drag vector |
| **Hold ⌘⌥** | Temporary Ghost Mode | 15% opacity & click-through until modifier keys are released |
| **Space** / **Return** | Play-Pause / Toggle Player | When ball is focused (`Tab` / click) |
| **← / →** & **↑ / ↓** | Track Skip & Volume | `←/→` seek `±5 s` (`±1 s` with `⌥`) when seek bar is focused |
| **1 – 5** / **M** | Jump to `0/20/40/60/80%` / Mute | Instant cue points while ball is focused |
| **⌘C** / **⌘⇧C** | Copy YouTube Link | `⌘⇧C` includes the exact current timestamp (`?t=...s`) |
| **⌘⇧B** / **Esc** | Bookmark / Close Layer | `Esc` closes an open drawer pane first, then collapses the player |

---

## 🧰 Twelve Inline Tools

Open any tool right inside the expanded player—no floating popups or extra desktop clutter:

<div align="center">
  <img src="assets/tools-bento.svg" width="100%" alt="Twelve Inline Tools" />
</div>

1. **Synced Lyrics** — Fetches timed & plain lyrics on demand from LRCLIB with blurred depth-of-field neighbors and click-to-seek lines.
2. **A/B Loop & Speed/Pitch** — Set precision A/B practice loop markers plus Safari `0.25×–2.0×` playback speed with pitch-preservation toggle.
3. **YouTube Queue & Playlist** — Drag & drop or paste YouTube links (`oembed` titles/thumbnails) alongside live Safari playlist browsing.
4. **Start a YouTube Mix** — Launches an official `RD` Mix playlist seeded from the verified playing video.
5. **Live Safari Audio Motion** — Opt-in ScreenCaptureKit channel-1 PCM capture with reusable 1024-sample Accelerate FFT, calibrated dBFS, Bass/Mid/High envelopes, and adaptive attack BPM.
6. **QR Phone Handoff** — Generates a crisp Core Image timestamped YouTube QR code to continue listening on mobile.
7. **7-Day Listening Ledger** — Genuine local Safari playback totals with midnight splitting, sleep/pause exclusion, and one-click reset.
8. **Timestamped Notes** — Save local notes pinned to track timestamps; click any saved time to jump back.
9. **Saved Moments (Bookmarks)** — Capture track + timestamp bookmarks via `⌘⇧B` or the player star button.
10. **Tap Tempo** — Manual BPM counter (`T` shortcut) using median interval filtering.
11. **Recent Tracks & Sleep Timer** — Searchable local playback history plus `5–60 min` auto-pause countdowns.
12. **Artwork Viewer & Live Video Surface** — Full-resolution artwork inspection and 24 fps aspect-preserving video mirroring.

---

## 📦 Installation & Downloads

Ready-to-run Universal macOS binaries (`arm64` Apple Silicon + `x86_64` Intel) and clean source archives are included directly in [`releases/`](releases/) and on the [GitHub Releases](https://github.com/harmless-bot/A-MUSIC-BALL/releases) page:

| Artifact | Platform / Format | Path |
| :--- | :--- | :--- |
| **DMG Installer** | macOS 14.0+ Universal (`arm64` + `x86_64`) | [`releases/A-Music-Ball-1.6.0.dmg`](releases/A-Music-Ball-1.6.0.dmg) |
| **Open-Source Code ZIP** | Full Source + Build Scripts + Licenses | [`releases/A-Music-Ball-1.6.0-source.zip`](releases/A-Music-Ball-1.6.0-source.zip) |
| **SHA-256 Checksums** | Verifiable Integrity Hashes | [`releases/SHA256SUMS.txt`](releases/SHA256SUMS.txt) |

### Install from DMG

1. Download [`A-Music-Ball-1.6.0.dmg`](releases/A-Music-Ball-1.6.0.dmg).
2. Open the DMG and drag **Music Ball.app** into **Applications**.
3. If macOS Gatekeeper asks on first open for an ad-hoc signed open-source build: Right-click **Music Ball.app → Open**, or run:
   ```sh
   xattr -dr com.apple.quarantine "/Applications/Music Ball.app"
   ```

---

## 🔒 Permissions & Security Architecture

**A Music Ball** never collects analytics, telemetry, or audio/video recordings. Optional macOS permissions unlock richer integration:

| Permission | Purpose |
| :--- | :--- |
| **Accessibility** *(optional)* | Locates the browser video frame (`Safari`, `Chrome`, `Edge`, `Brave`, `Firefox`, `Arc`, `Zen`, `Vivaldi`) and audible Safari tabs |
| **Screen & System Audio Recording** *(optional)* | Mirrors the live browser video area (24 fps max) and enables opt-in Safari PCM audio reactivity (`captureMicrophone = false`) |
| **Automation → Safari** *(optional)* | Reads background YouTube tab frames across Spaces; with **Safari → Settings → Developer → Allow JavaScript from Apple Events**, enables speed/pitch/playlist controls |

Read the full security guarantees in [SECURITY.md](SECURITY.md).

---

## 🛠 Build From Source

Requires **macOS 14.0+** and **Xcode / Swift 5.9+**.

```sh
git clone https://github.com/harmless-bot/A-MUSIC-BALL.git
cd A-MUSIC-BALL

# Build Universal app bundle (arm64 + x86_64), sign, run 207 self-checks, and launch
./scripts/build.sh run
```

Run the built-in native diagnostic suite directly:

```sh
"build/Music Ball.app/Contents/MacOS/MusicBall" --self-test
```

Package both the DMG installer and source ZIP into `releases/`:

```sh
./scripts/package-release.sh
```

---

## 📜 Attribution & License

**A Music Ball** is created and maintained by **[@harmless-bot](https://github.com/harmless-bot)** and licensed under the **GNU General Public License v3.0 or later ([GPL-3.0-or-later](LICENSE))**, with explicit notice and attribution preservation under **GPL-3.0 Section 7(b)** ([NOTICE](NOTICE)).

- **You MUST credit `harmless-bot`** and preserve [LICENSE](LICENSE), [NOTICE](NOTICE), and [AUTHORS.md](AUTHORS.md) in any fork, copy, binary redistribution, DMG repackaging, or derivative work.
- **Any modified or derivative version** distributed to others must also be released in full source form under **GPL-3.0-or-later**.
- Citation metadata is included in [CITATION.cff](CITATION.cff).

<div align="center">
  <br/>
  <sub>Copyright © 2026 <strong>harmless-bot</strong> · Built natively in Swift for macOS · <a href="LICENSE">GPL-3.0-or-later</a></sub>
</div>
