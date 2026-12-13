# Security Policy

## Privacy & Local-First Guarantees

**A Music Ball** is designed to run locally on your macOS desktop with minimal privileges:

- **Zero Telemetry / Analytics:** No usage tracking, crash reporting, or remote telemetry is collected or transmitted.
- **Local Data Only:** Preferences, bookmarks, timestamped notes, recent tracks, listening totals, and queued YouTube URLs stay strictly in your local macOS `UserDefaults`.
- **On-Demand Network Requests Only:**
  - High-resolution thumbnails are fetched only for the currently playing YouTube video ID (`i.ytimg.com`) and queued YouTube links (`youtube.com/oembed`).
  - Lyrics are queried from `lrclib.net` only when you explicitly open the Lyrics pane or request lyrics.
- **Strict URL & Input Validation:**
  - Dropped, copied, and bookmarked YouTube URLs are validated strictly against `https://` YouTube hosts (`youtube.com`, `*.youtube.com`, `youtu.be`) and 11-character video IDs (`^[A-Za-z0-9_-]{11}$`).
  - Bookmark actions enforce safe `http`/`https` schemes and block `file://`, `javascript:`, or credential-bearing URLs.
  - AppleScript tab queries sanitize control bytes and quote literals before evaluation.
- **Minimal Permissions:**
  - **Accessibility (optional):** Used only to locate the active browser video element or audible Safari tab.
  - **Screen & System Audio Recording (optional):** Used only for live browser video mirroring and opt-in Safari PCM audio reactivity. Microphone capture is explicitly disabled (`captureMicrophone = false`), and no audio or video frames are saved to disk.
  - **Automation — Safari (optional):** Used only for background YouTube tab frames and opt-in playback speed/playlist queries when enabled.
  - **Stealth Exclusion:** Optional privacy mode sets `NSWindow.SharingType.none` to hide the panel from standard window capture where supported by macOS.

## Reporting a Vulnerability

If you discover a security or privacy issue in **A Music Ball**, please open a private security advisory on GitHub at:
`https://github.com/harmless-bot/A-MUSIC-BALL/security/advisories`
