# Changelog

## 1.6.0 — Public Release

### Ball & Motion Engine
- **Four Ball Styles:** `Cover` (crisp circular artwork), `Elastic` (continuous C1-morphing organic silhouette), `Liquid` (compositor-driven flowing multi-pool radial color fields with protected sharp artwork center and Electric, Sunset, Citrus, or Album-derived palettes), and `Sphere` (on-demand SceneKit 3D orb that unloads automatically when switching back to 2D styles).
- **Five Artwork Layouts:** `Full cover`, `Inset card`, `Card stack`, `Disc label`, and `Photo window` with smooth geometry transitions and live-preview tiles.
- **Five Whole-Ball Rhythms & Six Track Transitions:** `Float`, `Breathe`, `Drift`, `Sway`, and `Vinyl` (spinning platter with grooves and spindle) paired with `Dissolve`, `Slide`, `Iris`, `Spring`, `Ink`, and `Wipe` artwork reveals.
- **Optional Soft Animated Aura:** Subtle exterior radial glow behind flat ball styles with adjustable strength and flow speed.
- **Efficiency & Accessibility:** Automatic 30 FPS Low Power Mode cap, hidden-window suspension, Reduce Motion & Reduce Transparency support, and reusable Accelerate FFT / ring buffers for zero-bloat PCM analysis.

### Three Expandable Player Designs
- **Dynamic Island (`224 × 78 pt`):** Clean morphing card with live mini video tile (or optional full-bleed live video background), adaptive auto-hide controls, and expandable 320 pt tools drawer.
- **Notch (`344 × 172 pt`):** High-contrast black surface with album-colored outline, glowing square cover or live video tile, animated bars, and interactive deterministic waveform scrubber.
- **Halo Disc (`400 × 124 pt`):** Overhanging spinning record disc with live progress ring, draggable seek bar, `±10 s` skip buttons, and one-click jump-back to your previous app.

### Physics, Trackpad Gestures & Inline Tools
- **Throw Physics & Multi-Monitor Portals:** Velocity-based release throws (`Snappy`, `Bouncy`, `Heavy`) that cross shared display edges seamlessly and bounce off outer walls and Dock gaps.
- **Axis-Locked Trackpad Controls:** Two-finger horizontal swipe for previous/next track, vertical swipe for Mac output volume (with overscroll spring & mute crush), `Option` fine volume, pinch to expand/collapse, `Shift`-drag slingshot, `⌘`-rim rotary seek, and `⌘⌥` temporary click-through ghost mode.
- **Twelve Built-in Player Panes:** Synced LRCLIB lyrics, YouTube playlist & drag/clipboard link queue, A/B loop practice with speed/pitch controls, saved timestamp bookmarks, timestamped local notes, recent tracks, QR phone handoff, manual tap tempo, live Safari audio motion readout (dBFS + bass/mid/high + onset BPM), 7-day listening ledger, full artwork viewer, and inline ball settings.

### Security & Bundle Hardening
- Hardened YouTube video ID verification (`^[A-Za-z0-9_-]{11}$`), safe bookmark URL scheme enforcement, AppleScript control-character sanitization, bounded HTTP payload sizes, clean app icon, Universal binary packaging, and automated self-test verification.
- Fixed Safari and Dynamic Island seek slider responsiveness (platform-trusted MediaRemote seek command `kMRSeekToPlaybackPosition`, YouTube notification badge `(N)` title matching, immediate Core Animation scrub tracking, hover-hold controls, and seek snap-back protection) under GNU GPL-3.0-or-later licensing.
