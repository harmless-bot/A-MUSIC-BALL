// A Music Ball — Copyright (C) 2026 harmless-bot
// Licensed under GPL-3.0-or-later with NOTICE attribution (see LICENSE / NOTICE).

import AppKit

enum DockSafariMedia {
    /// Preserve playlist and video IDs when saving a playback link to Temporary Space.
    static func link(_ url: URL, at seconds: Double?) -> URL {
        guard let seconds, seconds.isFinite, seconds >= 0, seconds < Double(Int.max),
              var parts = URLComponents(url: url, resolvingAgainstBaseURL: false), let host = parts.host?.lowercased(),
              ["http", "https"].contains(parts.scheme?.lowercased() ?? "") else { return url }
        let youtube = host == "youtube.com" || host.hasSuffix(".youtube.com")
        guard (host == "youtu.be" && parts.path.count > 1) || (youtube && (parts.path == "/watch"
                || parts.path.hasPrefix("/shorts/") || parts.path.hasPrefix("/live/"))) else { return url }
        var items = (parts.queryItems ?? []).filter { $0.name != "t" && $0.name != "start" }
        items.append(URLQueryItem(name: "t", value: "\(Int(seconds))s"))
        parts.queryItems = items
        return parts.url ?? url
    }

    struct Tab: @unchecked Sendable {
        let window: AXUIElement?
        let button: AXUIElement?
        let pid: pid_t
        let title: String
        let source: String
        let selected: Bool
        let muted: Bool
        let audioButton: AXUIElement?
        let windowID: CGWindowID?
        let videoTarget: DockSafariTabVideo.Target?
        var playing = true

        func matches(_ other: Self) -> Bool {
            if let target = videoTarget { return target == other.videoTarget }
            guard pid == other.pid, title == other.title, let button, let second = other.button else { return false }
            return CFEqual(button, second)
        }

        func reveal(document: DockSafariTabVideo.Document?) -> Bool {
            guard let app = NSRunningApplication(processIdentifier: pid),
                  DockVideoProbe.safari.contains(app.bundleIdentifier ?? "") else { return false }
            if let target = videoTarget, let document {
                do {
                    try DockSafariTabVideo.Session(target, requestPermission: false).reveal(matching: document)
                    return app.activate()
                } catch { return false }
            }
            guard let button, let window, let windowID,
                  DockWindowSystem.windowID(window) == windowID,
                  let owner: AXUIElement = DockWindowSystem.attribute(button, kAXWindowAttribute), CFEqual(owner, window),
                  (DockWindowSystem.attribute(button, kAXTitleAttribute) ?? DockWindowSystem.attribute(button, kAXDescriptionAttribute)) == title,
                  AXUIElementPerformAction(button, kAXPressAction as CFString) == .success else { return false }
            return DockWindowSystem.raise(window, in: app)
        }
    }

    /// Safari exposes a sound button on a tab that is producing audio, including background tabs.
    /// Inspect tab chrome only. The selected web content is read separately by the media probe.
    static func audibleTab(preferredPID: pid_t?) -> Tab? {
        var mutedTab: Tab?
        let apps = NSWorkspace.shared.runningApplications.filter { DockVideoProbe.safari.contains($0.bundleIdentifier ?? "") }
        for app in apps.sorted(by: { $0.processIdentifier == preferredPID && $1.processIdentifier != preferredPID }) {
            let root = AXUIElementCreateApplication(app.processIdentifier)
            AXUIElementSetMessagingTimeout(root, 0.15)
            let windows: [AXUIElement] = DockWindowSystem.attribute(root, kAXWindowsAttribute) ?? []
            for window in windows {
                var pending = [window]
                var visited = 0
                while let node = pending.popLast(), visited < 450, !Task.isCancelled {
                    visited += 1
                    let role: String = DockWindowSystem.attribute(node, kAXRoleAttribute) ?? ""
                    if ["AXWebArea", "AXScrollArea", "AXTextField", "AXMenuBar", "AXStaticText", "AXImage"].contains(role) { continue }
                    let children: [AXUIElement] = DockWindowSystem.attribute(node, kAXChildrenAttribute) ?? []
                    if role == "AXRadioButton", let identifier: String = DockWindowSystem.attribute(node, kAXIdentifierAttribute),
                       identifier.hasPrefix("TabBarTab") || identifier.hasPrefix("TabButton") {
                        let selected: Bool = DockWindowSystem.attribute(node, kAXValueAttribute) ?? false
                        let name: String = DockWindowSystem.attribute(node, kAXTitleAttribute)
                            ?? DockWindowSystem.attribute(node, kAXDescriptionAttribute) ?? "Safari tab"
                        let windowID = DockWindowSystem.windowID(window)
                        let index: Int? = DockWindowSystem.attribute(node, "AXIndex")
                        let target = DockSafariTabVideo.Target(pid: app.processIdentifier, window: windowID, zeroBasedIndex: index, title: name)
                        func tab(audio: AXUIElement?, muted: Bool) -> Tab {
                            Tab(window: window, button: node, pid: app.processIdentifier, title: name, source: app.localizedName ?? "Safari",
                                selected: selected, muted: muted, audioButton: audio, windowID: windowID, videoTarget: target)
                        }
                        for child in children {
                            let childRole: String = DockWindowSystem.attribute(child, kAXRoleAttribute) ?? ""
                            guard childRole == "AXButton" || childRole == "AXMenuButton" else { continue }
                            let hint: String = DockWindowSystem.attribute(child, kAXHelpAttribute) ?? ""
                            let description: String = DockWindowSystem.attribute(child, kAXDescriptionAttribute) ?? ""
                            let id: String = DockWindowSystem.attribute(child, kAXIdentifierAttribute) ?? ""
                            let action: String = DockWindowSystem.attribute(child, kAXTitleAttribute) ?? ""
                            let label = [action, hint, description, id].joined(separator: " ").lowercased()
                            guard label.contains("audio") || label.contains("mute") || label.contains("sound") || label.hasPrefix("volume ") || description.lowercased().hasPrefix("volume ") else { continue }
                            let muted = label.contains("unmute") || description.localizedCaseInsensitiveContains("muted")
                            let candidate = tab(audio: child, muted: muted)
                            if !muted { return candidate }
                            if mutedTab == nil { mutedTab = candidate }
                            break
                        }
                    } else { pending.append(contentsOf: children.reversed()) }
                }
            }
        }
        return mutedTab
    }
}
