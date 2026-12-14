// A Music Ball — Copyright (C) 2026 harmless-bot
// Licensed under GPL-3.0-or-later with NOTICE attribution (see LICENSE / NOTICE).

import AppKit
import Carbon
import ImageIO

/// ScreenCaptureKit sees the selected document in a Safari window. Read the playing
/// YouTube tab's own video element when Safari is displaying a different document.
enum DockSafariTabVideo {
    struct Target: Equatable, Sendable {
        let pid: pid_t
        let window: CGWindowID
        let index: Int32
        let title: String

        init?(pid: pid_t, window: CGWindowID?, zeroBasedIndex: Int?, title: String) {
            guard pid > 0, let window, window != 0, let zeroBasedIndex,
                  (0..<Int(Int32.max)).contains(zeroBasedIndex),
                  title.localizedCaseInsensitiveContains("YouTube") else { return nil }
            self.pid = pid
            self.window = window
            index = Int32(zeroBasedIndex + 1)
            self.title = title
        }
    }

    enum Failure: Error {
        case automation, scripting, unavailable, changed, protectedContent

        var message: String? {
            switch self {
            case .automation: "To show this tab’s video, allow Music Ball to control Safari in System Settings → Privacy & Security → Automation."
            case .scripting: "To show video from an unselected tab, enable Allow JavaScript from Apple Events in Safari’s Developer settings."
            case .protectedContent: "Safari restricts the picture for this video."
            case .changed, .unavailable: nil
            }
        }

        var retryInterval: TimeInterval {
            switch self {
            case .automation, .scripting, .protectedContent: 20
            case .unavailable, .changed: 1
            }
        }
    }

    struct Frame {
        let image: CGImage?
        let position: Double
        let duration: Double?
        let playing: Bool
        let previous: Bool
        let next: Bool
    }

    enum Command: Equatable {
        case toggle, seek(Double), previous, next
    }

    /// Safari's scripting windows span Mission Control desktops even when AXWindows
    /// contains only windows on the current desktop.
    static func playingOnOtherSpaces(pid: pid_t, previous: Target?, knownWindow: CGWindowID?,
                                     requestPermission: Bool, pausedTitle: String?) -> (target: Target, playing: Bool)? {
        let target = NSAppleEventDescriptor(processIdentifier: pid)
        do {
            try authorize(target, request: requestPermission)
            if let previous, previous.pid == pid, let session = try? Session(previous, requestPermission: false) {
                if (try? session.isPlaying()) == true { return (previous, true) }
                if let pausedTitle, Track.matchesTitle(previous.title, pausedTitle), (try? session.isPaused()) == true {
                    return (previous, false)
                }
            }
            guard let all = NSAppleEventDescriptor(descriptorType: DescType(typeAbsoluteOrdinal),
                                                   data: NSAppleEventDescriptor(enumCode: code("all ")).data) else { return nil }
            let windows = try object("cwin", formAbsolutePosition, all, in: .null())
            let ids = try values("ID  ", of: windows, target: target).map { UInt32(bitPattern: $0.int32Value) }
            let ordered = [knownWindow].compactMap { $0 } + ids.filter { $0 != knownWindow }
            var pausedMatches = [Target]()
            for id in ordered where id != 0 && !Task.isCancelled {
                let window = try object("cwin", formUniqueID, NSAppleEventDescriptor(int32: Int32(bitPattern: id)), in: .null())
                let tabs = try object("bTab", formAbsolutePosition, all, in: window)
                guard let names = try? values("pnam", of: tabs, target: target) else { continue }
                for (index, name) in names.enumerated() where !Task.isCancelled {
                    guard let title = name.stringValue, let candidate = Target(pid: pid, window: id, zeroBasedIndex: index, title: title),
                          candidate != previous, let session = try? Session(candidate, requestPermission: false) else { continue }
                    if (try? session.isPlaying()) == true { return (candidate, true) }
                    if let pausedTitle, Track.matchesTitle(title, pausedTitle), (try? session.isPaused()) == true {
                        pausedMatches.append(candidate)
                    }
                }
            }
            if pausedMatches.count == 1 { return (pausedMatches[0], false) }
        } catch { return nil }
        return nil
    }

    private static func authorize(_ target: NSAppleEventDescriptor, request: Bool) throws {
        var status = AEDeterminePermissionToAutomateTarget(target.aeDesc, typeWildCard, typeWildCard, false)
        if status == errAEEventWouldRequireUserConsent && request {
            status = AEDeterminePermissionToAutomateTarget(target.aeDesc, typeWildCard, typeWildCard, true)
        }
        if status == errAEEventWouldRequireUserConsent || status == errAEEventNotPermitted { throw Failure.automation }
        if status != noErr { throw Failure.unavailable }
    }

    struct Document: Equatable, Sendable {
        let videoID: String
        let webProcess: pid_t?
    }

    struct Session {
        let url: URL
        let document: Document
        private let target: NSAppleEventDescriptor
        private let window: NSAppleEventDescriptor
        private let tab: NSAppleEventDescriptor
        private var frameScript: NSAppleEventDescriptor?
        private var frameEdge: Int?
        private let stateScript: NSAppleEventDescriptor

        /// Call on the frame worker. Safari can take time to respond, including to its consent dialog.
        init(_ source: Target, requestPermission: Bool = true) throws {
            target = NSAppleEventDescriptor(processIdentifier: source.pid)
            try authorize(target, request: requestPermission)
            try Task.checkCancellation()
            window = try object("cwin", formUniqueID, NSAppleEventDescriptor(int32: Int32(bitPattern: source.window)), in: .null())
            tab = try object("bTab", formAbsolutePosition, NSAppleEventDescriptor(int32: source.index), in: window)
            let name = try property("pnam", of: tab, target: target)
            guard name == source.title, let url = URL(string: try property("pURL", of: tab, target: target)),
                  let id = videoID(in: url) else { throw Failure.changed }
            self.url = url
            let webProcess = (try? property("wpid", of: tab, target: target)).flatMap(Int32.init)
            document = Document(videoID: id, webProcess: webProcess)
            stateScript = NSAppleEventDescriptor(string: try playerScript(id: id))
        }

        private func evaluate(_ script: NSAppleEventDescriptor) throws -> String {
            let event = event("sfri", "dojs", target: target, value: script)
            event.setParam(tab, forKeyword: code("dcnm"))
            return try send(event)
        }

        func isPlaying() throws -> Bool { try evaluate(stateScript) == "playing" }
        func isPaused() throws -> Bool { try evaluate(stateScript) == "paused" }

        func perform(_ command: Command) throws -> Bool {
            let action: String
            switch command {
            case .toggle:
                action = "if (v.paused) v.play().catch(() => {}); else v.pause(); return 'ok';"
            case .seek(let seconds):
                guard seconds.isFinite, seconds >= 0 else { return false }
                action = "if (!Number.isFinite(v.duration)) return 'waiting'; v.currentTime = Math.min(v.duration, \(seconds)); return 'ok';"
            case .previous, .next:
                let selector = command == .next ? ".ytp-next-button" : ".ytp-prev-button"
                action = "const b = transport('\(selector)'); if (!b) return 'unavailable'; b.click(); return 'ok';"
            }
            let script = try playerScript(id: document.videoID, command: action)
            return try evaluate(NSAppleEventDescriptor(string: script)) == "ok"
        }

        func reveal(matching captured: Document) throws {
            guard document == captured else { throw Failure.changed }
            for (property, value) in [("cTab", tab), ("pmnd", NSAppleEventDescriptor(boolean: false)), ("pidx", NSAppleEventDescriptor(int32: 1))] {
                let spec = try object("prop", formPropertyID, NSAppleEventDescriptor(typeCode: code(property)), in: window)
                let change = event("core", "setd", target: target, value: spec)
                change.setParam(value, forKeyword: code("data"))
                _ = try reply(to: change)
            }
        }

        mutating func read(imageEdge: Int) throws -> Frame {
            if frameEdge != imageEdge {
                let script = try playerScript(id: document.videoID, command: frameRead(imageEdge: imageEdge))
                frameScript = NSAppleEventDescriptor(string: script)
                frameEdge = imageEdge
            }
            guard let frameScript else { throw Failure.unavailable }
            let result = try evaluate(frameScript)
            switch result {
            case "changed": throw Failure.changed
            case "protected": throw Failure.protectedContent
            default: break
            }
            let fields = result.split(separator: "|", maxSplits: 5, omittingEmptySubsequences: false)
            guard fields.count == 6, let position = Double(fields[0]), position.isFinite else { throw Failure.unavailable }
            var image: CGImage?
            if imageEdge > 0 {
                guard fields[5].utf8.count < 512_000, let data = Data(base64Encoded: String(fields[5])),
                      let source = CGImageSourceCreateWithData(data as CFData, nil),
                      let decoded = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
                else { throw Failure.unavailable }
                image = decoded
            }
            let duration = Double(fields[1]).flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
            return Frame(image: image, position: position, duration: duration, playing: fields[2] == "1",
                         previous: fields[3] == "1", next: fields[4] == "1")
        }
    }

    static func videoID(in url: URL) -> String? {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              parts.scheme?.lowercased() == "https", let host = parts.host?.lowercased(),
              parts.user == nil, parts.password == nil,
              host == "youtube.com" || host.hasSuffix(".youtube.com") else { return nil }
        let id: String?
        if parts.path == "/watch" { id = parts.queryItems?.first { $0.name == "v" && $0.value?.isEmpty == false }?.value }
        else {
            let segments = parts.path.split(separator: "/")
            guard segments.count == 2, ["shorts", "live"].contains(segments[0]) else { return nil }
            id = String(segments[1])
        }
        guard let id, id.range(of: "^[A-Za-z0-9_-]{11}$", options: .regularExpression) != nil else { return nil }
        return id
    }

    private static func frameRead(imageEdge: Int) -> String {
        let draw = imageEdge == 0 ? "" : """
          if (v.mediaKeys || v.webkitKeys) return 'protected';
          const scale = Math.min(1, \(imageEdge) / Math.max(v.videoWidth, v.videoHeight));
          const c = document.createElement('canvas');
          c.width = Math.max(1, Math.round(v.videoWidth * scale));
          c.height = Math.max(1, Math.round(v.videoHeight * scale));
          try {
            c.getContext('2d', {alpha:false}).drawImage(v, 0, 0, c.width, c.height);
            jpeg = c.toDataURL('image/jpeg', 0.78).split(',')[1];
          } catch (error) { return error.name === 'SecurityError' ? 'protected' : 'waiting'; }
        """
        return """
          let jpeg = '';
          \(draw)
          return [v.currentTime, Number.isFinite(v.duration) ? v.duration : '', v.paused || v.ended ? 0 : 1,
                  transport('.ytp-prev-button') ? 1 : 0, transport('.ytp-next-button') ? 1 : 0, jpeg].join('|');
        """
    }

    private static func playerScript(id: String, command: String = "return v.ended ? 'ended' : v.paused ? 'paused' : 'playing';") throws -> String {
        let literal = String(decoding: try JSONEncoder().encode(id), as: UTF8.self)
        return """
        (() => {
          const u = new URL(location.href);
          if (u.protocol !== 'https:' || !(u.hostname === 'youtube.com' || u.hostname.endsWith('.youtube.com'))) return 'changed';
          const route = u.pathname.split('/');
          const id = u.pathname === '/watch' ? u.searchParams.get('v') :
              (route.length === 3 && ['shorts', 'live'].includes(route[1]) ? route[2] : null);
          if (id !== \(literal)) return 'changed';
          const players = [...document.querySelectorAll('video.html5-main-video, #movie_player video')];
          function transport(selector) {
            const b = document.querySelector('#movie_player ' + selector);
            return b && !b.disabled && b.getAttribute('aria-disabled') !== 'true' && b.getClientRects().length ? b : null;
          }
          const v = players.find(el => !el.paused && !el.ended) || players[0];
          if (!v || v.readyState < 2 || !v.videoWidth || !v.videoHeight) return 'waiting';
          \(command)
        })()
        """
    }

    // Use Safari's scripting dictionary directly. Launching osascript for each frame
    // would spend most of the frame budget starting interpreters.
    private static func code(_ four: String) -> OSType { four.utf8.reduce(0) { ($0 << 8) | OSType($1) } }

    private static func object(_ kind: String, _ form: Int, _ key: NSAppleEventDescriptor,
                               in parent: NSAppleEventDescriptor) throws -> NSAppleEventDescriptor {
        let spec = NSAppleEventDescriptor.record()
        spec.setDescriptor(NSAppleEventDescriptor(typeCode: code(kind)), forKeyword: AEKeyword(keyAEDesiredClass))
        spec.setDescriptor(NSAppleEventDescriptor(enumCode: OSType(form)), forKeyword: AEKeyword(keyAEKeyForm))
        spec.setDescriptor(key, forKeyword: AEKeyword(keyAEKeyData))
        spec.setDescriptor(parent, forKeyword: AEKeyword(keyAEContainer))
        guard let result = spec.coerce(toDescriptorType: typeObjectSpecifier) else { throw Failure.unavailable }
        return result
    }

    private static func event(_ suite: String, _ verb: String, target: NSAppleEventDescriptor,
                              value: NSAppleEventDescriptor) -> NSAppleEventDescriptor {
        let event = NSAppleEventDescriptor(eventClass: code(suite), eventID: code(verb), targetDescriptor: target,
                                           returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
        event.setParam(value, forKeyword: keyDirectObject)
        return event
    }

    private static func property(_ key: String, of tab: NSAppleEventDescriptor, target: NSAppleEventDescriptor) throws -> String {
        let prop = try object("prop", formPropertyID, NSAppleEventDescriptor(typeCode: code(key)), in: tab)
        return try send(event("core", "getd", target: target, value: prop))
    }

    private static func values(_ key: String, of items: NSAppleEventDescriptor, target: NSAppleEventDescriptor) throws -> [NSAppleEventDescriptor] {
        let prop = try object("prop", formPropertyID, NSAppleEventDescriptor(typeCode: code(key)), in: items)
        let response = try reply(to: event("core", "getd", target: target, value: prop))
        guard let result = response.paramDescriptor(forKeyword: keyDirectObject), result.numberOfItems > 0 else { return [] }
        return (1...result.numberOfItems).compactMap { result.atIndex($0) }
    }

    private static func send(_ event: NSAppleEventDescriptor) throws -> String {
        guard let result = try reply(to: event).paramDescriptor(forKeyword: keyDirectObject)?.stringValue else { throw Failure.unavailable }
        return result
    }

    private static func reply(to event: NSAppleEventDescriptor) throws -> NSAppleEventDescriptor {
        let reply = try event.sendEvent(options: [.waitForReply, .neverInteract], timeout: 1)
        if let number = reply.paramDescriptor(forKeyword: keyErrorNumber)?.int32Value, number != 0 {
            if number == errAEEventNotPermitted { throw Failure.automation }
            let error = reply.paramDescriptor(forKeyword: keyErrorString)?.stringValue ?? ""
            if error.localizedCaseInsensitiveContains("JavaScript") && error.localizedCaseInsensitiveContains("Apple Events") {
                throw Failure.scripting
            }
            throw Failure.unavailable
        }
        return reply
    }
}
