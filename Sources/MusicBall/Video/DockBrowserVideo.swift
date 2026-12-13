// A Music Ball — Copyright (C) 2026 harmless-bot
// Licensed under the MIT License (see LICENSE). Credit harmless-bot.

import AppKit
import ApplicationServices

struct DockVideoRegion: Equatable {
    let window: CGWindowID
    let crop: CGRect
    let windowSize: CGSize

    static func make(window id: CGWindowID, window: CGRect, viewport: CGRect, video: CGRect) -> Self? {
        let visible = video.intersection(viewport).intersection(window)
        guard !visible.isNull, visible.width >= 50, visible.height >= 32,
              visible.width * visible.height >= video.width * video.height * 0.92 else { return nil }
        return Self(window: id, crop: visible.offsetBy(dx: -window.minX, dy: -window.minY).integral, windowSize: window.size)
    }
}

struct DockBrowserVideo: @unchecked Sendable {
    let pid: pid_t
    let windowID: CGWindowID
    let window: AXUIElement
    let onScreen: Bool
    let region: DockVideoRegion?
    let page: AXUIElement
    let element: AXUIElement
    let url: URL?
    let source: String
    let title: String
    let playing: Bool?
    let position: Double?
    let duration: Double?
    let toggle: AXUIElement?
    let seek: AXUIElement?
    let previous: AXUIElement?
    let next: AXUIElement?
    let captions: AXUIElement?
    let skipBack: AXUIElement?
    let skipForward: AXUIElement?
}

enum DockVideoProbe {
    typealias Discovery = @Sendable (pid_t?, DockBrowserVideo?, DockSafariTabVideo.Target?, Track) -> (DockBrowserVideo?, DockSafariMedia.Tab?)
    static let safari = Set(["com.apple.Safari", "com.apple.SafariTechnologyPreview"])
    static let browsers = safari.union(["com.google.Chrome", "com.google.Chrome.canary", "com.microsoft.edgemac",
        "com.brave.Browser", "company.thebrowser.Browser", "app.zen-browser.zen", "org.mozilla.firefox", "com.vivaldi.Vivaldi"])

    static func discover(preferredPID: pid_t?, cached: DockBrowserVideo?, previousTab: DockSafariTabVideo.Target?,
                         nowPlaying: Track) -> (DockBrowserVideo?, DockSafariMedia.Tab?) {
        let tab = AXIsProcessTrusted() ? DockSafariMedia.audibleTab(preferredPID: preferredPID) : nil
        if let tab, !tab.selected, preferredPID == nil || preferredPID == tab.pid { return (nil, tab) }
        let media = scan(preferredPID: preferredPID, preferredWindow: tab?.selected == true ? tab?.windowID : nil,
                         cached: cached)
        if let tab, let media {
            if tab.selected, media.pid == tab.pid, media.windowID == tab.windowID, media.region != nil,
               media.onScreen || tab.videoTarget == nil { return (media, tab) }
            if media.playing == true, media.pid == preferredPID, media.pid != tab.pid { return (media, nil) }
        }
        if let tab { return (nil, tab) }
        if let media, media.onScreen, media.playing == true { return (media, nil) }
        let known = media ?? cached
        let safariApps = NSWorkspace.shared.runningApplications.filter { safari.contains($0.bundleIdentifier ?? "") }
        for app in safariApps where !Task.isCancelled {
            let pid = app.processIdentifier
            let knownVideo = known?.pid == pid && known?.url.flatMap(DockSafariTabVideo.videoID) != nil
            let previous = previousTab?.pid == pid ? previousTab : nil
            let isSource = nowPlaying.available && app.bundleIdentifier == nowPlaying.bundle
            if let match = DockSafariTabVideo.playingOnOtherSpaces(pid: pid, previous: previous, knownWindow: knownVideo ? known?.windowID : nil,
                    requestPermission: isSource || (knownVideo && known?.playing == true), pausedTitle: isSource && !nowPlaying.playing ? nowPlaying.title : nil) {
                return (nil, DockSafariMedia.Tab(window: nil, button: nil, pid: pid, title: match.target.title, source: app.localizedName ?? "Safari",
                                                 selected: false, muted: false, audioButton: nil, windowID: match.target.window,
                                                 videoTarget: match.target, playing: match.playing))
            }
        }
        if media == nil, let previousTab, let app = safariApps.first(where: { $0.processIdentifier == previousTab.pid }),
           let session = try? DockSafariTabVideo.Session(previousTab, requestPermission: false), (try? session.isPaused()) == true {
            return (nil, DockSafariMedia.Tab(window: nil, button: nil, pid: previousTab.pid, title: previousTab.title, source: app.localizedName ?? "Safari",
                                             selected: false, muted: false, audioButton: nil, windowID: previousTab.window, videoTarget: previousTab, playing: false))
        }
        return (media, nil)
    }

    private struct Node {
        let element: AXUIElement
        let role: String
        let subrole: String
        let name: String
        let roleDescription: String
        let domID: String
        let classes: [String]
        let children: [AXUIElement]
        private static let keys = ["AXRole", "AXSubrole", "AXTitle", "AXDescription", "AXRoleDescription",
                                   "AXDOMIdentifier", "AXDOMClassList", "AXChildren"] as CFArray
        init?(_ element: AXUIElement) {
            var array: CFArray?
            guard AXUIElementCopyMultipleAttributeValues(element, Self.keys, [], &array) == .success,
                  let values = array as? [Any], values.count == 8 else { return nil }
            self.element = element
            role = values[0] as? String ?? ""
            subrole = values[1] as? String ?? ""
            let title = values[2] as? String ?? ""
            name = title.isEmpty ? (values[3] as? String ?? "") : title
            roleDescription = values[4] as? String ?? ""
            domID = values[5] as? String ?? ""
            classes = values[6] as? [String] ?? []
            children = values[7] as? [AXUIElement] ?? []
        }
        var isAudio: Bool { subrole == "AXAudio" || role == "AXAudio" || roleDescription.lowercased() == "audio" }
        var isVideo: Bool {
            subrole == "AXVideo" || role == "AXVideo" || roleDescription.lowercased() == "video"
                || domID == "movie_player" || classes.contains("html5-video-player") || classes.contains("html5-main-video")
                || name.caseInsensitiveCompare("YouTube Video Player") == .orderedSame
        }
        var isVolume: Bool {
            classes.contains("volume") || classes.contains("ytp-volume-slider") || name.localizedCaseInsensitiveContains("volume")
        }
    }

    @discardableResult
    private static func search(_ root: AXUIElement, limit: Int, omitVolume: Bool = false, visit: (Node) -> Bool) -> Node? {
        var todo = [root]
        var count = 0
        while let object = todo.popLast(), !Task.isCancelled, count < limit {
            count += 1
            guard let node = Node(object), !(omitVolume && node.isVolume) else { continue }
            if visit(node) { return node }
            // Safari nests its current web area inside AXTabGroup, alongside the tab strip.
            if !["AXStaticText", "AXButton", "AXRadioButton", "AXLink", "AXImage", "AXMenuBar", "AXToolbar"].contains(node.role) {
                todo.append(contentsOf: node.children.prefix(110).reversed())
            }
        }
        return nil
    }

    static func reveal(_ source: DockBrowserVideo) -> Bool {
        guard let app = NSRunningApplication(processIdentifier: source.pid),
              DockWindowSystem.windowID(source.window) == source.windowID,
              let current = read(source.window, id: source.windowID, app: app, cached: nil, onScreen: source.onScreen),
              CFEqual(current.page, source.page), CFEqual(current.element, source.element),
              current.url == source.url else { return false }
        return DockWindowSystem.raise(source.window, in: app)
    }

    static func scan(preferredPID: pid_t?, preferredWindow: CGWindowID?, cached: DockBrowserVideo?) -> DockBrowserVideo? {
        guard AXIsProcessTrusted() else { return nil }
        let descriptions = CGWindowListCopyWindowInfo([.excludeDesktopElements], 0) as? [[String: Any]] ?? []
        let apps = NSWorkspace.shared.runningApplications.filter { browsers.contains($0.bundleIdentifier ?? "") }
        let byPID = Dictionary(uniqueKeysWithValues: apps.map { ($0.processIdentifier, $0) })
        let ordered = descriptions.filter { ($0[kCGWindowLayer as String] as? Int) == 0 && byPID[$0[kCGWindowOwnerPID as String] as? pid_t ?? -1] != nil }
        let ids = [preferredPID, cached?.pid].compactMap { $0 } + ordered.compactMap { $0[kCGWindowOwnerPID as String] as? pid_t } + apps.map(\.processIdentifier)
        var checked = Set<pid_t>()
        var fallback: DockBrowserVideo?
        for pid in ids where checked.insert(pid).inserted {
            guard !Task.isCancelled, let app = byPID[pid] else { continue }
            let root = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(root, 0.15)
            if !safari.contains(app.bundleIdentifier ?? "") { AXUIElementSetAttributeValue(root, "AXManualAccessibility" as CFString, kCFBooleanTrue) }
            let windows: [AXUIElement] = DockWindowSystem.attribute(root, kAXWindowsAttribute) ?? []
            var elements = windows.compactMap { w in DockWindowSystem.windowID(w).map { ($0, w) } }
            if let cached, cached.pid == pid, !elements.contains(where: { $0.0 == cached.windowID }),
               DockWindowSystem.windowID(cached.window) == cached.windowID {
                elements.append((cached.windowID, cached.window))
            }
            let visible = ordered.filter { $0[kCGWindowOwnerPID as String] as? pid_t == pid && $0[kCGWindowIsOnscreen as String] as? Bool == true }
            let windowIDs = [preferredWindow, cached?.windowID].compactMap { $0 } + visible.compactMap { $0[kCGWindowNumber as String] as? CGWindowID } + elements.map(\.0)
            var checkedWindows = Set<CGWindowID>()
            for id in windowIDs {
                guard !Task.isCancelled, checkedWindows.count < 8 else { break }
                guard let window = elements.first(where: { $0.0 == id })?.1, checkedWindows.insert(id).inserted,
                      let candidate = read(window, id: id, app: app, cached: cached, onScreen: visible.contains { $0[kCGWindowNumber as String] as? CGWindowID == id }) else { continue }
                if candidate.playing == true || (id == preferredWindow && candidate.region != nil) { return candidate }
                if fallback == nil { fallback = candidate }
            }
        }
        return fallback
    }

    private static func read(_ window: AXUIElement, id: CGWindowID, app: NSRunningApplication, cached: DockBrowserVideo?, onScreen: Bool) -> DockBrowserVideo? {
        guard let page = search(window, limit: 220, visit: { $0.role == "AXWebArea" }) else { return nil }
        let url: URL? = DockWindowSystem.attribute(page.element, "AXURL")
        let old = cached.flatMap { $0.pid == app.processIdentifier && $0.windowID == id && CFEqual($0.page, page.element) && $0.url == url ? $0 : nil }
        var media: Node?
        if let old, let known = Node(old.element), known.isVideo || known.isAudio { media = known }
        if media == nil {
            media = search(page.element, limit: 460) {
                $0.isVideo || $0.isAudio || ($0.role == "AXSlider" && $0.name.localizedCaseInsensitiveContains("video time"))
            }
            if let slider = media, slider.role == "AXSlider" {
                var parent: AXUIElement? = DockWindowSystem.attribute(slider.element, kAXParentAttribute)
                media = nil
                for _ in 0..<5 {
                    guard let candidate = parent, !CFEqual(candidate, page.element) else { break }
                    if let size = DockWindowSystem.bounds(candidate), size.height >= 64, size.width >= 90 {
                        media = Node(candidate)
                        break
                    }
                    parent = DockWindowSystem.attribute(candidate, kAXParentAttribute)
                }
            }
        }
        guard let media else { return nil }
        let region: DockVideoRegion?
        if !media.isAudio, let box = DockWindowSystem.bounds(media.element), let viewport = DockWindowSystem.bounds(page.element),
           let bounds = DockWindowSystem.bounds(window) {
            region = DockVideoRegion.make(window: id, window: bounds, viewport: viewport, video: box)
        } else { region = nil }
        var toggle: AXUIElement?, seek: AXUIElement?, previous: AXUIElement?, next: AXUIElement?, captions: AXUIElement?
        var playing: Bool? = media.classes.contains("playing-mode") ? true : media.classes.contains("paused-mode") ? false : nil
        var skipBack: AXUIElement?, skipForward: AXUIElement?
        var elapsed: Double?, duration: Double?, remaining: Double?, fraction: Double?
        search(media.element, limit: 160, omitVolume: true) { node in
            let name = node.name.lowercased()
            if node.role == "AXButton" {
                if node.domID == "SkipBack15" { skipBack = node.element }
                if node.domID == "SkipForward15" { skipForward = node.element }
                if node.domID == "Pause" || name == "pause" || name.hasPrefix("pause (") { toggle = node.element; playing = true }
                else if node.domID == "Play" || name == "play" || name.hasPrefix("play (") { toggle = node.element; playing = false }
                else if node.classes.contains("ytp-play-button") { toggle = node.element }
                if name.hasPrefix("previous") || node.classes.contains("ytp-prev-button") { previous = node.element }
                if name.hasPrefix("next") || node.classes.contains("ytp-next-button") { next = node.element }
                if name.hasPrefix("subtitle") || name.hasPrefix("caption") || node.classes.contains("ytp-subtitles-button") { captions = node.element }
            }
            if node.role == "AXStaticText", node.domID.hasPrefix("time-label-") {
                let text: String = DockWindowSystem.attribute(node.element, kAXValueAttribute) ?? node.name
                switch node.domID {
                case "time-label-elapsed": elapsed = seconds(in: text) ?? elapsed
                case "time-label-remaining": remaining = seconds(in: text)
                case "time-label-duration": duration = seconds(in: text) ?? duration
                default: break
                }
            }
            if node.role == "AXSlider", seek == nil {
                let maxValue: Double = DockWindowSystem.attribute(node.element, kAXMaxValueAttribute) ?? 0
                let value: Double? = DockWindowSystem.attribute(node.element, kAXValueAttribute)
                let description: String = DockWindowSystem.attribute(node.element, kAXValueDescriptionAttribute) ?? ""
                let times = clockValues(in: description)
                guard !times.isEmpty || seconds(in: description) != nil || name.contains("time") || name.contains("seek")
                    || node.classes.contains("ytp-progress-bar") else { return false }
                if times.count >= 2 { elapsed = times.first; duration = times.last }
                else if maxValue > 1, let value { elapsed = value; duration = maxValue }
                else if maxValue == 1 { fraction = value; elapsed = elapsed ?? seconds(in: description) }
                var settable = DarwinBoolean(false)
                if AXUIElementIsAttributeSettable(node.element, kAXValueAttribute as CFString, &settable) == .success, settable.boolValue { seek = node.element }
            }
            return false
        }
        if duration == nil, let elapsed, let remaining { duration = elapsed + remaining }
        if let fraction, let duration, (0...1).contains(fraction) { elapsed = fraction * duration }
        let source = app.localizedName ?? "Browser"
        let name = page.name.isEmpty ? source : page.name
        let title = name.hasSuffix(" - YouTube") ? String(name.dropLast(" - YouTube".count)) : name
        let same = old.flatMap { CFEqual($0.element, media.element) && $0.title == title ? $0 : nil }
        guard region != nil || playing == true || (media.isAudio && toggle != nil) || same != nil else { return nil }
        return DockBrowserVideo(pid: app.processIdentifier, windowID: id, window: window, onScreen: onScreen, region: region, page: page.element, element: media.element,
                                url: url, source: source, title: title, playing: playing ?? same?.playing, position: elapsed,
                                duration: duration ?? same?.duration, toggle: toggle ?? same?.toggle,
                                seek: safari.contains(app.bundleIdentifier ?? "") && (media.subrole == "AXVideo" || media.subrole == "AXAudio") ? nil : seek ?? same?.seek,
                                previous: previous ?? same?.previous, next: next ?? same?.next, captions: captions ?? same?.captions,
                                skipBack: skipBack ?? same?.skipBack, skipForward: skipForward ?? same?.skipForward)
    }

    static func clockValues(in text: String) -> [Double] {
        text.matches(of: #/\b\d{1,3}(?::\d{2}){1,2}\b/#).map { match in
            match.output.split(separator: ":").reduce(0.0) { $0 * 60 + (Double($1) ?? 0) }
        }
    }

    static func seconds(in text: String) -> Double? {
        if let clock = clockValues(in: text).first { return clock }
        let matches = text.lowercased().matches(of: #/(\d+(?:\.\d+)?)\s*(hour|minute|second)s?\b/#)
        guard !matches.isEmpty else { return nil }
        return matches.reduce(0.0) { sum, match in
            sum + (Double(match.output.1) ?? 0) * (match.output.2 == "hour" ? 3600 : match.output.2 == "minute" ? 60 : 1)
        }
    }
}

/// Drop the old window crop as soon as Safari or Chromium replaces the displayed document.
@MainActor
final class DockMediaPageObserver {
    private var observer: AXObserver?
    private var page: AXUIElement?
    private var change: (() -> Void)?

    func watch(_ media: DockBrowserVideo, change: @escaping () -> Void) {
        guard page.map({ !CFEqual($0, media.page) }) ?? true else { return }
        stop()
        var created: AXObserver?
        let callback: AXObserverCallback = { _, _, _, reference in
            guard let reference else { return }
            MainActor.assumeIsolated { Unmanaged<DockMediaPageObserver>.fromOpaque(reference).takeUnretainedValue().change?() }
        }
        guard AXObserverCreate(media.pid, callback, &created) == .success, let created else { return }
        observer = created
        page = media.page
        self.change = change
        let reference = Unmanaged.passUnretained(self).toOpaque()
        AXObserverAddNotification(created, media.page, kAXUIElementDestroyedNotification as CFString, reference)
        var ancestor: AXUIElement? = media.page
        for _ in 0..<18 {
            guard let current = ancestor, let role: String = DockWindowSystem.attribute(current, kAXRoleAttribute) else { break }
            if role == "AXTabGroup" {
                AXObserverAddNotification(created, current, kAXSelectedChildrenChangedNotification as CFString, reference)
            } else if role == "AXWindow" {
                AXObserverAddNotification(created, current, kAXTitleChangedNotification as CFString, reference)
                break
            }
            ancestor = DockWindowSystem.attribute(current, kAXParentAttribute)
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(created), .commonModes)
    }

    func stop() {
        if let observer { CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes) }
        observer = nil
        page = nil
        change = nil
    }
}
