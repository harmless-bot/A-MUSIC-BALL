<div align="center">

<img src="assets/app-icon.png" width="118" height="118" alt="A Music Ball Icon" />

# A Music Ball

### A living, physics-driven floating orb & morphing music player for macOS

[![GitHub Stars](https://img.shields.io/github/stars/harmless-bot/A-MUSIC-BALL?style=for-the-badge&logo=github&color=06F0FF&labelColor=0D1117)](https://github.com/harmless-bot/A-MUSIC-BALL/stargazers)
[![Downloads](https://img.shields.io/github/downloads/harmless-bot/A-MUSIC-BALL/total?style=for-the-badge&logo=apple&color=0A84FF&labelColor=0D1117)](https://github.com/harmless-bot/A-MUSIC-BALL/releases)
[![macOS](https://img.shields.io/badge/macOS-14.0%2B%20Universal-5E5CE6?style=for-the-badge&labelColor=0D1117)](#installation--downloads)
[![Swift](https://img.shields.io/badge/Swift-AppKit%20%2B%20SwiftUI-FA7343?style=for-the-badge&logo=swift&logoColor=white&labelColor=0D1117)](#build-from-source)
[![License](https://img.shields.io/badge/License-GPL--3.0--or--later-FF2884?style=for-the-badge&labelColor=0D1117)](LICENSE)

[**Download DMG (v1.6.0)**](https://github.com/harmless-bot/A-MUSIC-BALL/releases/latest) • [**Open-Source ZIP**](releases/A-Music-Ball-1.6.0-source.zip) • [**Live Showcase**](#-live-showcase) • [**Gestures & Physics**](#-physics--gesture-controls) • [**12 Inline Tools**](#-twelve-inline-tools) • [**License & Attribution**](#-license--attribution)

<br/>

<img src="assets/hero-showcase.svg" width="100%" alt="A Music Ball Animated Hero Showcase" />

<br/>

<table>
  <tr>
    <td align="center" width="33%">
      <strong>⚡ Zero Bloat Native</strong><br/>
      <sub>100% Swift, AppKit, SwiftUI, Core Animation, SceneKit &amp; Accelerate vDSP</sub>
    </td>
    <td align="center" width="33%">
      <strong>🎥 Live Browser Video</strong><br/>
      <sub>24 fps video inside the ball across Spaces &amp; full-screen apps</sub>
    </td>
    <td align="center" width="33%">
      <strong>📦 Instant Universal App</strong><br/>
      <sub><a href="https://github.com/harmless-bot/A-MUSIC-BALL/releases/latest"><b>Download DMG</b></a> · <a href="releases/A-Music-Ball-1.6.0-source.zip"><b>Source ZIP</b></a> · <code>arm64 + x86_64</code></sub>
    </td>
  </tr>
</table>

</div>

---

## Why A Music Ball?

**A Music Ball** turns whatever browser video or track is playing on your Mac into a tactile, floating orb that stays above every macOS Space and full-screen app—without hijacking your audio or cluttering your desktop.

- **Click to Play / Pause · Double-Click to Morph:** Expands seamlessly from your exact ball position into your choice of **Dynamic Island**, **Notch**, or **Halo Disc**.
- **Mirrors Browser Video Across Spaces:** Works with `Safari`, `Chrome`, `Edge`, `Brave`, `Firefox`, `Arc`, `Zen`, and `Vivaldi`—including background Safari YouTube tabs.
- **Physics & Trackpad Fluency:** Toss it across multi-monitor portals, bounce off edges, slingshot with `⇧`-drag, scrub the rim with `⌘`, or swipe two fingers for tracks and volume.
- **100% Local & Private:** Zero accounts, zero telemetry, zero background cloud sync. Notes, bookmarks, listening totals, and queues stay strictly on your Mac.

---

## ✨ Live Showcase

> Rendered directly from **A Music Ball**'s real native Core Animation, SceneKit, and SwiftUI engines.

### 1 · Surface & Motion Engines

Switch freely between crisp **Cover**, C1-morphing **Elastic**, flowing **Liquid** (`Electric`, `Sunset`, `Citrus`, or `Album`-derived pools with protected sharp cover center), spinning **Vinyl** with grooves & spindle, or on-demand **3D Sphere**—plus an optional **Soft Animated Aura**.

<div align="center">
  <img src="assets/ball-styles.gif" width="100%" alt="A Music Ball Surface and Motion Styles" />
</div>

### 2 · Five Artwork Compositions

Pair any flat style or aura with five independent artwork compositions (`Full cover`, `Inset card`, `Card stack`, `Disc label`, `Photo window`). Framed layouts preserve full image proportions and corners while Liquid flows behind them.

<div align="center">
  <img src="assets/artwork-layouts.gif" width="100%" alt="Five Artwork Compositions" />
</div>

### 3 · Three Expandable Player Designs

Double-click or pinch outward to morph the ball into three switchable mini-players—each with album palette extraction, quick tab/app jump-back (`↗` / `↩`), and a collapsible tools drawer:

| Player Design | Dimensions | Highlights |
| :--- | :--- | :--- |
| **Dynamic Island** | `224 × 78 pt` (`320 pt` tools) | Smooth path morph from ball, 40×24 pt live video tile (or full-bleed live video backdrop), auto-hiding controls after 2s |
| **Notch** | `344 × 172 pt` | Album-colored glow outline, square artwork or live video, animated equalizer bars, waveform scrubber & star bookmark |
| **Halo Disc** | `400 × 124 pt` | Overhanging spinning vinyl disc with glowing progress ring, draggable seek bar, `±10 s`, and return-to-app toggle |

<div align="center">
  <img src="assets/player-designs.gif" width="100%" alt="Three Expandable Player Designs" />
</div>

### 4 · Settings Studio

Live persistent orb preview paired with **Appearance**, **Motion**, **Behavior**, and **Bookmarks** pages—respecting macOS **Reduce Motion**, **Reduce Transparency**, and **Low Power Mode** (30 fps cap).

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
| **Single Click** | Play / Pause | Latches drag movement after 5 pt so drags never trigger accidental clicks |
| **Double Click** / **Pinch Outward** | Expand / Collapse Player | Expands away from display edges; collapses cleanly back to anchor |
| **Drag** (any part of ball) | Move Freely | Zero magnetic snapping; saved position persists across launches |
| **Quick Release (Throw)** | Inertia Flight & Bounce | `Snappy`, `Bouncy`, or `Heavy` physics; crosses shared monitor portals |
| **Two-Finger Swipe Left / Right** | Next / Previous Track | Axis-locked per gesture; ignores momentum tails; opt-in 3× fast whip skip |
| **Two-Finger Swipe Up / Down** | Mac Output Volume | Axis-locked physical direction; overscroll spring at `0%` and `100%` |
| **⌥ + Scroll** | Fine Volume (`0.2×`) | Precision 1% adjustments |
| **⌘ + Drag / Scroll on Rim** | Intentional Rotary Seek | Scrubs track timeline smoothly around the rim |
| **⇧ + Drag** | Slingshot Pullback | Rubber-band pull launches the ball opposite the drag vector |
| **Hold ⌘⌥** | Temporary Ghost Mode | 15% opacity & click-through until modifiers release |

<details>
<summary><b>Keyboard Shortcuts (when ball or seek bar is focused)</b></summary>

| Key | Action |
| :--- | :--- |
| `Space` / `Return` | Play-Pause / Expand or Collapse Player |
| `←` / `→` | Previous / Next track (or `±5 s` seek on seek bar, `±1 s` with `⌥`) |
| `↑` / `↓` | Volume `±5%` (`±1%` with `⌥`) |
| `1` – `5` / `M` | Jump to `0% / 20% / 40% / 60% / 80%` / Mute toggle |
| `⌘C` / `⌘⇧C` | Copy YouTube link (`⌘⇧C` adds `?t=...s` timestamp) |
| `⌘⇧B` / `Esc` | Save bookmark / Close active drawer first, then collapse player |

</details>

---

## 🧰 Twelve Inline Tools

Open any tool inside the expanded player—no floating popups or extra desktop windows:

<div align="center">
  <img src="assets/tools-bento.svg" width="100%" alt="Twelve Inline Tools" />
</div>

1. **Synced Lyrics** — Fetches timed & plain lyrics on demand from LRCLIB with blurred depth-of-field neighbors and click-to-seek lines.
2. **A/B Loop & Speed/Pitch** — Precision A/B practice loop markers plus Safari `0.25×–2.0×` playback speed with pitch preservation.
3. **YouTube Queue & Playlist** — Drag & drop or paste YouTube links (`oembed` titles/thumbnails) alongside live Safari playlists.
4. **Start a YouTube Mix** — Opens an official `RD` Mix playlist seeded from the verified playing video.
5. **Live Safari Audio Motion** — Opt-in ScreenCaptureKit PCM capture with reusable 1024-pt Accelerate FFT, calibrated dBFS, Bass/Mid/High bands, and adaptive attack BPM.
6. **QR Phone Handoff** — Instant Core Image timestamped YouTube QR code to continue listening on your phone.
7. **7-Day Listening Ledger** — Genuine local Safari playback totals with midnight splitting and sleep/pause exclusion.
8. **Timestamped Notes** — Save local notes pinned to track moments; click any saved timestamp to jump back.
9. **Saved Moments (Bookmarks)** — Capture track + timestamp bookmarks via `⌘⇧B` or the player star button.
10. **Tap Tempo** — Manual BPM counter (`T` shortcut) using median interval filtering.
11. **Recent Tracks & Sleep Timer** — Searchable local playback history plus `5–60 min` auto-pause countdowns.
12. **Artwork Viewer & Live Video Surface** — High-res cover inspection and 24 fps aspect-preserving video mirroring.

---

## 📦 Installation & Downloads

Universal macOS binaries (`arm64` Apple Silicon + `x86_64` Intel) and full source code archives are available directly in [`releases/`](releases/) and on [GitHub Releases](https://github.com/harmless-bot/A-MUSIC-BALL/releases):

| Package | Details | Download |
| :--- | :--- | :--- |
| **macOS DMG Installer** | macOS 14.0+ Universal (`arm64` + `x86_64`) | [`A-Music-Ball-1.6.0.dmg`](releases/A-Music-Ball-1.6.0.dmg) · [Release Asset](https://github.com/harmless-bot/A-MUSIC-BALL/releases/latest) |
| **Open-Source Code ZIP** | Full Source + Build Scripts + Assets | [`A-Music-Ball-1.6.0-source.zip`](releases/A-Music-Ball-1.6.0-source.zip) |
| **SHA-256 Checksums** | Verifiable Integrity Hashes | [`SHA256SUMS.txt`](releases/SHA256SUMS.txt) |

```sh
# If macOS Gatekeeper prompts on first open for an ad-hoc signed open-source build:
xattr -dr com.apple.quarantine "/Applications/Music Ball.app"
```

<details>
<summary><b>Permissions &amp; Privacy Details (All Optional, Zero Telemetry)</b></summary>

| Permission | Purpose |
| :--- | :--- |
| **Accessibility** | Locates browser video bounds (`Safari`, `Chrome`, `Edge`, `Brave`, `Firefox`, `Arc`, `Zen`, `Vivaldi`) & audible Safari tabs |
| **Screen & System Audio Recording** | Mirrors live browser video (24 fps max) & powers opt-in Safari PCM audio reactivity (`captureMicrophone = false`) |
| **Automation → Safari** | Mirrors background YouTube tabs across Spaces; with **Safari → Settings → Developer → Allow JavaScript from Apple Events**, enables speed/pitch & playlists |

See [SECURITY.md](SECURITY.md) for the complete local-only privacy architecture.

</details>

---

## 🛠 Build From Source

Requires **macOS 14.0+** and **Xcode / Swift 5.9+**.

```sh
git clone https://github.com/harmless-bot/A-MUSIC-BALL.git
cd A-MUSIC-BALL

# Build Universal app bundle (arm64 + x86_64), sign, run 219 self-checks, and launch
./scripts/build.sh run
```

Run the native self-test suite or rebuild the DMG & source ZIP:

```sh
"build/Music Ball.app/Contents/MacOS/MusicBall" --self-test
./scripts/package-release.sh
```

---

## 📜 License & Attribution

Licensed under the **GNU General Public License v3.0 or later ([GPL-3.0-or-later](LICENSE))** with mandatory attribution preservation under **GPL-3.0 Section 7(b)** (see [NOTICE](NOTICE) and [AUTHORS.md](AUTHORS.md)).

**No uncredited copying or closed-source cloning:** Anyone copying, modifying, redistributing, or packaging **A Music Ball** must:

1. **Credit [@harmless-bot](https://github.com/harmless-bot)** as the original author (`Copyright (C) 2026 harmless-bot`).
2. **Preserve [LICENSE](LICENSE), [NOTICE](NOTICE), and source header notices** and link back to [github.com/harmless-bot/A-MUSIC-BALL](https://github.com/harmless-bot/A-MUSIC-BALL).
3. **Disclose full source code and keep the same GPL-3.0-or-later copyleft license** for any fork or derivative work (closing or re-licensing derivatives as proprietary software is prohibited).

<div align="center">
  <br/>
  <sub>Copyright © 2026 <strong>harmless-bot</strong> · Built natively in Swift for macOS · <a href="LICENSE">GNU GPL-3.0-or-later</a></sub>
</div>
