// A Music Ball — Copyright (C) 2026 harmless-bot
// Licensed under GPL-3.0-or-later with NOTICE attribution (see LICENSE / NOTICE).

import AppKit
import ApplicationServices
import OSLog

/// Music Ball owns one reader for the lifetime of its panel, including while changing Spaces.
@MainActor
final class DockVideoPlayer {
    let frames = DockVideoFrames()
    private(set) var track: Track?
    private(set) var browser: DockBrowserVideo?
    private(set) var safariTab: DockSafariMedia.Tab?
    private(set) var sourceURL: URL?
    private(set) var message: String?
    var onChange: (() -> Void)?
    var nowPlaying = Track()
    var expectsPicture: Bool { browser?.region != nil || safariTab?.videoTarget != nil }
    private let pageObserver = DockMediaPageObserver()
    private let discover: DockVideoProbe.Discovery
    private let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "io.github.harmless-bot.musicball", category: "LiveVideo")
    private var scanning: Task<Void, Never>?
    private var tabCapture: Task<Void, Never>?
    private var tabDocument: DockSafariTabVideo.Document?
    private var lastTab: DockSafariTabVideo.Target?
    private var lastWindow: DockBrowserVideo?
    private var confirmed = Date.distantPast
    private var desktopSettlesBy = Date.distantPast
    private var retryTabAfter = Date.distantPast
    private var tabCanGoBack = false
    private var tabCanGoForward = false
    private var running = false

    init(discover: @escaping DockVideoProbe.Discovery = { DockVideoProbe.discover(preferredPID: $0, cached: $1, previousTab: $2, nowPlaying: $3) }) {
        self.discover = discover
        frames.captureFailure = { [weak self] in self?.setMessage($0) }
        frames.pictureChanged = { [weak self] in
            guard let self else { return }
            if self.frames.hasPicture {
                let mode = self.safariTab == nil ? "window" : "Safari tab"
                self.log.notice("First live video frame from \(mode, privacy: .public)")
                self.setMessage(nil)
            }
            self.onChange?()
        }
    }

    func start() {
        guard !running else { return }
        running = true
        let trusted = AXIsProcessTrusted(), screen = CGPreflightScreenCaptureAccess()
        log.notice("Live video reader started. Accessibility \(trusted), Screen Recording \(screen)")
        if !trusted, !UserDefaults.standard.bool(forKey: "videoRequestedAccessibility") {
            UserDefaults.standard.set(true, forKey: "videoRequestedAccessibility")
            _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
        }
        rescan()
    }

    func stop() {
        running = false
        scanning?.cancel()
        scanning = nil
        clearSource()
        lastWindow = nil
        lastTab = nil
    }

    func desktopDidChange() {
        desktopSettlesBy = Date().addingTimeInterval(5)
        rescan()
    }

    func rescan() {
        guard running else { return }
        scanning?.cancel()
        scanning = Task { [weak self] in
            while !Task.isCancelled, let self {
                let recent = Date().timeIntervalSince(self.confirmed) < 12
                let window = self.browser ?? (recent ? self.lastWindow : nil)
                let previous = self.safariTab?.videoTarget ?? (recent ? self.lastTab : nil)
                let preferred = self.preferredBrowser
                let playback = self.nowPlaying
                let worker = Task.detached(priority: .utility) { [discover = self.discover] in
                    discover(preferred, window, previous, playback)
                }
                let (found, tab) = await withTaskCancellationHandler { await worker.value } onCancel: { worker.cancel() }
                guard !Task.isCancelled else { return }
                self.follow(found, tab)
                do { try await Task.sleep(for: .milliseconds(self.track == nil ? 1250 : 550)) } catch { return }
            }
        }
    }

    private var preferredBrowser: pid_t? {
        if nowPlaying.playing, DockVideoProbe.browsers.contains(nowPlaying.bundle),
           let application = nowPlaying.sourceApplication {
            return application.processIdentifier
        }
        let front = NSWorkspace.shared.frontmostApplication
        return DockVideoProbe.browsers.contains(front?.bundleIdentifier ?? "") ? front?.processIdentifier : nil
    }

    private func follow(_ found: DockBrowserVideo?, _ tab: DockSafariMedia.Tab?) {
        if nowPlaying.playing, !DockVideoProbe.browsers.contains(nowPlaying.bundle), found?.playing != true, tab?.playing != true {
            clearSource()
            return
        }
        if let found {
            let captureAllowed = CGPreflightScreenCaptureAccess()
            if found.region != nil, !captureAllowed, !UserDefaults.standard.bool(forKey: "videoRequestedScreen") {
                UserDefaults.standard.set(true, forKey: "videoRequestedScreen")
                _ = CGRequestScreenCaptureAccess()
            }
            if !captureAllowed, let tab, tab.videoTarget != nil {
                useTab(tab)
                return
            }
            let same = browser.map { $0.windowID == found.windowID && $0.url == found.url && $0.title == found.title && CFEqual($0.page, found.page) } == true
            let item = metadata(pid: found.pid, title: found.title, source: found.source, playing: tab?.playing ?? found.playing,
                                position: found.position, duration: found.duration)
            if !same, tab == nil, found.playing != true, nowPlaying.playing, !item.matches(nowPlaying) {
                clearSource()
                return
            }
            if !same { clearSource() }
            browser = found
            lastWindow = found
            lastTab = tab?.videoTarget
            confirmed = .now
            sourceURL = found.url
            update(item)
            frames.show(captureAllowed ? found.region : nil)
            if !captureAllowed, found.region != nil { setMessage("Allow Music Ball in Screen & System Audio Recording for live video.") }
            pageObserver.watch(found) { [weak self] in
                self?.clearSource()
                self?.rescan()
            }
        } else if let tab {
            useTab(tab)
        } else if Date() >= desktopSettlesBy, Date().timeIntervalSince(confirmed) > 1.5 {
            clearSource()
            if !AXIsProcessTrusted() { setMessage("Allow Music Ball in Accessibility to find browser videos.") }
        }
    }

    private func useTab(_ tab: DockSafariMedia.Tab) {
        let same = safariTab.map(tab.matches) == true
        if !same { clearSource() }
        safariTab = tab
        lastTab = tab.videoTarget
        confirmed = .now
        if !same || tabCapture == nil {
            update(metadata(pid: tab.pid, title: tab.title, source: tab.source, playing: tab.playing, position: nil, duration: nil))
        }
        guard tabCapture == nil, Date() >= retryTabAfter, let target = tab.videoTarget else { return }
        tabCapture = Task.detached(priority: .utility) { [weak self] in
            do {
                var session = try DockSafariTabVideo.Session(target)
                await self?.identified(session.document, url: session.url, from: target)
                let clock = ContinuousClock()
                var playing = true
                var lastImageTime: Double?
                var lastImageEdge = 0
                while !Task.isCancelled {
                    let start = clock.now
                    guard let edge = await self?.frames.requestedImageEdge else { return }
                    var frame = try session.read(imageEdge: playing ? edge : 0)
                    // A paused tab only needs a new picture after a seek, resume or enlargement.
                    if edge > 0, frame.image == nil, frame.playing || frame.position != lastImageTime || edge > lastImageEdge {
                        frame = try session.read(imageEdge: edge)
                    }
                    if frame.image != nil { lastImageTime = frame.position; lastImageEdge = edge }
                    try Task.checkCancellation()
                    await self?.receive(frame, from: target, url: session.url)
                    playing = frame.playing
                    let fps = ProcessInfo.processInfo.isLowPowerModeEnabled ? 15 : 24
                    let interval: Duration = edge > 0 && playing ? .seconds(1.0 / Double(fps)) : .milliseconds(350)
                    try await clock.sleep(until: start.advanced(by: interval))
                }
            } catch {
                guard !Task.isCancelled else { return }
                await self?.tabFailed(error as? DockSafariTabVideo.Failure ?? .unavailable, target: target)
            }
        }
    }

    private func identified(_ document: DockSafariTabVideo.Document, url: URL, from target: DockSafariTabVideo.Target) {
        guard !Task.isCancelled, safariTab?.videoTarget == target else { return }
        tabDocument = document
        sourceURL = url
    }

    func revealSource() async -> Bool {
        let tab = safariTab, document = tabDocument, window = browser
        return await Task.detached(priority: .userInitiated) {
            if let tab { return tab.reveal(document: document) }
            if let window { return DockVideoProbe.reveal(window) }
            return false
        }.value
    }

    private func receive(_ frame: DockSafariTabVideo.Frame, from target: DockSafariTabVideo.Target, url: URL) {
        guard !Task.isCancelled, let tab = safariTab, tab.videoTarget == target else { return }
        sourceURL = url
        tabCanGoBack = frame.previous
        tabCanGoForward = frame.next
        if let image = frame.image { frames.show(tabFrame: image) }
        // Most frames only touch the native surface. Publish metadata on transport changes or seeks.
        if track?.playing != frame.playing || track?.duration != (frame.duration ?? 0) ||
            abs((track?.position ?? 0) - frame.position) > 0.8 {
            update(metadata(pid: tab.pid, title: tab.title, source: tab.source, playing: frame.playing,
                            position: frame.position, duration: frame.duration))
        }
    }

    private func tabFailed(_ error: DockSafariTabVideo.Failure, target: DockSafariTabVideo.Target) {
        guard !Task.isCancelled, safariTab?.videoTarget == target else { return }
        tabCapture = nil
        retryTabAfter = Date().addingTimeInterval(error.retryInterval)
        frames.stop()
        setMessage(error.message)
    }

    private func metadata(pid: pid_t, title: String, source: String, playing: Bool?, position: Double?, duration: Double?) -> Track {
        var item = Track()
        item.title = title.hasSuffix(" - YouTube") ? String(title.dropLast(" - YouTube".count)) : title
        item.bundle = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier ?? ""
        item.processIdentifier = pid
        item.artist = source
        let previous = track.flatMap { $0.matches(item) ? $0 : nil }
        let remote = nowPlaying.matches(item) ? nowPlaying : nil
        item.playing = playing ?? remote?.playing ?? previous?.playing ?? false
        item.rate = remote?.rate ?? 1
        item.duration = duration ?? remote?.duration ?? previous?.duration ?? 0
        item.elapsed = position ?? remote?.position ?? previous?.position ?? 0
        return item
    }

    private func update(_ item: Track) {
        if let old = track, old.key == item.key, old.playing == item.playing, old.rate == item.rate,
           old.duration == item.duration, abs(old.position - item.position) <= 0.8 { return }
        track = item
        onChange?()
    }

    private func setMessage(_ value: String?) {
        guard value != message else { return }
        message = value
        onChange?()
    }

    private func clearSource() {
        let hadSource = track != nil
        pageObserver.stop()
        tabCapture?.cancel()
        tabCapture = nil
        retryTabAfter = .distantPast
        tabDocument = nil
        tabCanGoBack = false
        tabCanGoForward = false
        sourceURL = nil
        browser = nil
        safariTab = nil
        track = nil
        frames.stop()
        if hadSource { message = nil; onChange?() }
    }

    func control(_ command: DockSafariTabVideo.Command) -> Bool {
        if let target = safariTab?.videoTarget, let tab = safariTab {
            let backgroundSeek: Bool
            if case .seek = command { backgroundSeek = !tab.selected } else { backgroundSeek = false }
            if case .seek = command, tab.selected {
                // Active Safari tab falls through so universal MediaRemote seek executes even without Safari JS permission.
            } else if frames.hasPicture || backgroundSeek {
                if command == .previous && !tabCanGoBack || command == .next && !tabCanGoForward { return false }
                Task {
                    let okay = await Task.detached(priority: .userInitiated) {
                        (try? DockSafariTabVideo.Session(target, requestPermission: false).perform(command)) == true
                    }.value
                    if safariTab?.videoTarget == target {
                        if okay, case .seek(let seconds) = command {
                            track?.elapsed = seconds
                            track?.timestamp = Date()
                            onChange?()
                        } else if !okay {
                            setMessage("Safari could not apply that playback control.")
                        }
                    }
                }
                return true
            }
        }
        let element: AXUIElement?
        switch command {
        case .toggle: element = browser?.toggle
        case .previous: element = browser?.previous
        case .next: element = browser?.next
        case .seek(let seconds):
            guard seconds.isFinite, let slider = browser?.seek, let duration = track?.duration, duration > 0 else { return false }
            Task.detached(priority: .userInitiated) {
                let maximum: Double = DockWindowSystem.attribute(slider, kAXMaxValueAttribute) ?? duration
                AXUIElementSetAttributeValue(slider, kAXValueAttribute as CFString, NSNumber(value: seconds * maximum / duration))
            }
            return true
        }
        guard let element else { return false }
        Task.detached(priority: .userInitiated) { AXUIElementPerformAction(element, kAXPressAction as CFString) }
        return true
    }
}
