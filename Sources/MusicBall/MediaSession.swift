// A Music Ball — Copyright (C) 2026 harmless-bot
// Licensed under GPL-3.0-or-later with NOTICE attribution (see LICENSE / NOTICE).

import AppKit
import Combine
import CoreAudio
import CoreImage
import QuartzCore

struct Track: Equatable {
    var title = "Nothing playing"
    var artist = "Play a video in your browser"
    var album = ""
    var bundle = ""
    var processIdentifier: pid_t?
    var processBundle = ""
    var documentURL: URL?
    var duration = 0.0
    var elapsed = 0.0
    var timestamp = Date()
    var playing = false
    var rate = 1.0
    var shuffle = false
    var repeatMode = 1
    var key: String { "\(bundle)|\(title)|\(artist)|\(album)" }
    var available: Bool { !bundle.isEmpty && title != "Nothing playing" && !title.isEmpty }
    var source: String { bundle == "com.apple.Safari" ? "Safari · YouTube" : "Now Playing" }
    var sourceApplication: NSRunningApplication? {
        guard available else { return nil }
        if let processIdentifier {
            guard let running = NSRunningApplication(processIdentifier: processIdentifier), !running.isTerminated else { return nil }
            if running.bundleIdentifier == bundle { return running }
            // Safari and some native players report a helper process and its parent app's bundle.
            guard running.bundleIdentifier == processBundle, processBundle != bundle else { return nil }
        }
        let candidates = NSRunningApplication.runningApplications(withBundleIdentifier: bundle)
        return candidates.count == 1 ? candidates[0] : nil
    }
    func matches(_ other: Track) -> Bool {
        available && other.available && bundle == other.bundle && Self.matchesTitle(title, other.title)
    }
    static func normalizedTitle(_ value: String) -> String {
        var text = value.trimmingCharacters(in: .whitespacesAndNewlines)
        text = text.replacingOccurrences(of: "^\\(\\d+\\+?\\)\\s*", with: "", options: .regularExpression)
        for suffix in [" - YouTube Music", " - YouTube"] {
            if text.count > suffix.count,
               text.lowercased().hasSuffix(suffix.lowercased()) {
                text = String(text.dropLast(suffix.count))
                break
            }
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    static func matchesTitle(_ lhs: String, _ rhs: String) -> Bool {
        normalizedTitle(lhs).localizedCaseInsensitiveCompare(normalizedTitle(rhs)) == .orderedSame
    }
    var position: Double { min(max(0,duration),max(0,elapsed + (playing ? Date().timeIntervalSince(timestamp)*rate : 0))) }
    static func decode(_ payload:[String:Any],previous:Track?,diff:Bool) -> Track {
        var t = diff ? previous ?? Track() : Track()
        func text(_ key:String,_ existing:String) -> String { payload[key] as? String ?? (diff ? existing : "") }
        t.title = text("title",t.title); t.artist = text("artist",t.artist); t.album = text("album",t.album)
        t.bundle = payload["parentApplicationBundleIdentifier"] as? String ?? payload["bundleIdentifier"] as? String ?? (diff ? t.bundle : "")
        t.processBundle = text("bundleIdentifier", t.processBundle)
        if let pid = payload["processIdentifier"] as? NSNumber, pid.int32Value > 0 {
            t.processIdentifier = pid.int32Value
        } else if payload["processIdentifier"] != nil || t.bundle != previous?.bundle {
            t.processIdentifier = nil
        }
        if let raw = payload["contentItemIdentifier"] as? String, let url = URL(string: raw),
           ["file", "https", "http"].contains(url.scheme?.lowercased() ?? "") {
            t.documentURL = url
        } else if payload["contentItemIdentifier"] != nil || t.key != previous?.key {
            t.documentURL = nil
        }
        t.duration = (payload["duration"] as? NSNumber)?.doubleValue ?? (diff ? t.duration : 0)
        t.elapsed = (payload["elapsedTime"] as? NSNumber)?.doubleValue ?? (diff ? t.elapsed : 0)
        t.playing = payload["playing"] as? Bool ?? (diff ? t.playing : false)
        t.rate = (payload["playbackRate"] as? NSNumber)?.doubleValue ?? (diff ? t.rate : 1)
        t.shuffle = (payload["shuffleMode"] as? Int).map { $0 != 1 } ?? (diff ? t.shuffle : false)
        t.repeatMode = payload["repeatMode"] as? Int ?? (diff ? t.repeatMode : 1)
        if diff, payload["elapsedTime"] == nil, let previous, t.playing != previous.playing || t.rate != previous.rate { t.elapsed = previous.position; t.timestamp = Date() }
        if let value = payload["timestamp"] as? String {
            let formatter = ISO8601DateFormatter()
            if let date = formatter.date(from:value) { t.timestamp = date }
            else { formatter.formatOptions.insert(.withFractionalSeconds); t.timestamp = formatter.date(from:value) ?? Date() }
        } else if !diff || payload["elapsedTime"] != nil { t.timestamp = Date() }
        // An empty full snapshot means the source has stopped, not a phantom track.
        if t.title.isEmpty { t = Track() }
        if !t.duration.isFinite || t.duration < 0 { t.duration = 0 }
        if !t.elapsed.isFinite { t.elapsed = 0 }
        if !t.rate.isFinite || t.rate < 0 { t.rate = 1 }
        return t
    }
}

@MainActor final class MediaSession: ObservableObject {
    @Published private(set) var track = Track()
    @Published private(set) var artwork: CGImage?
    @Published private(set) var cardBackdrop: CGImage?
    @Published private(set) var albumPalette = AlbumPalette.neutral
    @Published private(set) var playlistCount = 0
    @Published private(set) var error: String?
    @Published var notice: String?
    @Published private(set) var sleepUntil: Date?
    @Published private(set) var safari: SafariSnapshot?
    @Published private(set) var lyrics: [LyricLine] = []
    @Published private(set) var plainLyrics = ""
    @Published private(set) var lyricsStatus = "Choose Lyrics to load the current song."
    @Published private(set) var loopA: Double?
    @Published private(set) var loopB: Double?
    @Published private(set) var loopEnabled = false
    @Published var advancedSafari = false
    private let lyricService = LyricsService()
    private var loopTimer: Timer?
    private var collection: [AlbumPalette] = []
    private var backdropTask: Task<Void, Never>?
    private var backdropKey: String?
    private var backdropCover: CGImage?
    private var process: Process?
    private var reader: StreamReader?
    private var artworkKey = ""
    private var artworkTrackKey = ""
    private var paletteTrackKey = ""
    private var artworkTask: Task<Void,Never>?
    private var fallbackTask: Task<Void,Never>?
    private var sleepTask: Task<Void,Never>?
    private var noticeTask: Task<Void,Never>?
    private var retryTask: Task<Void,Never>?
    private var retries = 0
    private var stopped = false
    private var pendingSeek: (key: String, target: Double, until: Date)?
    let video = DockVideoPlayer()
    private var remoteArtwork: String?
    let commands = MediaCommands()
    var onUpdate: (() -> Void)?
    var onSnapshot: ((Track) -> Void)?
    var usesVideoFace: Bool {
        video.expectsPicture || video.frames.hasPicture || (track.available && DockVideoProbe.browsers.contains(track.bundle) && video.browser == nil && video.safariTab == nil)
    }
    var displayArtwork: CGImage? { artwork ?? cardBackdrop }
    private var ownsRemote: Bool { track.matches(video.nowPlaying) && commands.available }
    private var canSeekRemote: Bool {
        commands.available && video.nowPlaying.available && (
            track.matches(video.nowPlaying)
            || (DockVideoProbe.browsers.contains(track.bundle) && video.nowPlaying.bundle == track.bundle && video.safariTab?.selected != false)
        )
    }
    var canControlPlayback: Bool { track.available && (ownsRemote || video.track != nil) }

    init() {
        video.onChange = { [weak self] in
            guard let self else { return }
            self.objectWillChange.send()
            self.applyCurrentSource()
        }
    }

    /// The app that was in front when you jumped to the playing tab, so the same button can take you back.
    @Published private(set) var frontBundle = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? ""
    private var returnApp: NSRunningApplication?
    private var frontObserver: NSObjectProtocol?
    var canReturn: Bool { returnApp != nil && !track.bundle.isEmpty && frontBundle == track.bundle }
    private func watchFrontmost() {
        guard frontObserver == nil else { return }
        frontObserver = NSWorkspace.shared.notificationCenter.addObserver(forName:NSWorkspace.didActivateApplicationNotification,object:nil,queue:.main) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            Task { @MainActor in self?.frontBundle = app?.bundleIdentifier ?? "" }
        }
    }
    func start() {
        watchFrontmost()
        guard process == nil else { return }
        stopped = false
        guard let resources = Bundle.main.resourceURL else { error = "Playback resources are missing."; return }
        let root = resources.appendingPathComponent("MediaBridge")
        let script = root.appendingPathComponent("mediaremote-adapter.pl")
        let framework = root.appendingPathComponent("MediaRemoteAdapter.framework")
        guard FileManager.default.fileExists(atPath:script.path) else { error = "Use the built Music Ball.app to connect playback."; return }
        let process = Process(), output = Pipe(), errors = Pipe()
        process.executableURL = URL(fileURLWithPath:"/usr/bin/perl")
        process.arguments = [script.path,framework.path,"stream","--debounce=350"]
        process.standardOutput = output; process.standardError = errors
        let reader = StreamReader { [weak self] data in
            Task { @MainActor in self?.consume(data) }
        }
        self.reader = reader; self.process = process
        output.fileHandleForReading.readabilityHandler = { handle in reader.append(handle.availableData) }
        errors.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if !data.isEmpty { fputs("Media bridge: \(String(decoding:data,as:UTF8.self))",stderr) }
        }
        process.terminationHandler = { [weak self] _ in
            output.fileHandleForReading.readabilityHandler = nil
            errors.fileHandleForReading.readabilityHandler = nil
            Task { @MainActor in
                guard let self, !self.stopped else { return }
                self.process = nil
                if self.retries < 3 {
                    self.retries += 1
                    self.retryTask = Task { try? await Task.sleep(for:.seconds(2)); if !Task.isCancelled { self.start() } }
                } else { self.error = "Playback connection stopped. Reconnect from the menu." }
            }
        }
        Task.detached {
            do { try process.run() }
            catch { await MainActor.run { [weak self] in self?.error = "Could not start the playback connection."; self?.process = nil } }
        }
    }
    func reconnect() { stop(); retries = 0; error = nil; start() }
    func stop() {
        stopped = true; retryTask?.cancel(); artworkTask?.cancel(); fallbackTask?.cancel(); sleepTask?.cancel(); loopTimer?.invalidate(); loopTimer = nil
        pendingSeek = nil
        commands.cancelSeek()
        process?.terminationHandler = nil
        if process?.isRunning == true { process?.terminate() }
        reader = nil; process = nil
    }
    func consume(_ data:Data) {
        guard let object = try? JSONSerialization.jsonObject(with:data) as? [String:Any] else { return }
        let payload = object["payload"] as? [String:Any] ?? object
        let diff = object["diff"] as? Bool ?? false
        let previous = video.nowPlaying
        let decoded = Track.decode(payload,previous:previous,diff:diff)
        if !diff || previous.key != decoded.key { remoteArtwork = nil }
        if let data = payload["artworkData"] as? String { remoteArtwork = data }
        video.nowPlaying = decoded
        if error != nil { error = nil }
        applyCurrentSource()
        if previous.key != decoded.key || previous.playing != decoded.playing { video.rescan() }
    }

    private func applyCurrentSource() {
        let remote = video.nowPlaying
        var next: Track
        if let picture = video.track, !picture.matches(remote) {
            next = picture
        } else {
            next = remote
        }
        onSnapshot?(next)
        if let pending = pendingSeek {
            if Date() >= pending.until || next.key != pending.key || abs(next.position - pending.target) <= 1.5 {
                pendingSeek = nil
            } else {
                next.elapsed = track.elapsed
                next.timestamp = track.timestamp
            }
        }
        let changed = next.key != track.key
        if changed {
            pendingSeek = nil
            backdropTask?.cancel(); backdropKey = nil; backdropCover = nil; cardBackdrop = nil
            artworkTask?.cancel(); fallbackTask?.cancel(); upgradeTask?.cancel(); artworkKey = ""
            artwork = nil; artworkTrackKey = ""; albumPalette = .neutral
            clearLoop(); lyrics = []; plainLyrics = ""; lyricsStatus = "Choose Lyrics to load the current song."; safari = nil
        }
        let drift = abs(next.position-track.position)
        // Ignore redundant bridge events; only meaningful state invalidates UI.
        if changed || next.processIdentifier != track.processIdentifier || next.documentURL != track.documentURL || next.playing != track.playing || next.shuffle != track.shuffle || next.repeatMode != track.repeatMode || next.duration != track.duration || next.rate != track.rate || drift > 0.8 {
            track = next
        }
        let encoded = next.matches(remote) ? remoteArtwork : nil
        if next.available, let encoded, !encoded.isEmpty, encoded != artworkKey {
            artworkKey = encoded
            artworkTask?.cancel()
            let key = next.key
            artworkTask = Task {
                let result = await Task.detached(priority:.utility) { () -> (CGImage?,AlbumPalette) in
                    guard let data = Data(base64Encoded:encoded,options:.ignoreUnknownCharacters) else { return (nil,.neutral) }
                    return AlbumPalette.extract(data)
                }.value
                guard !Task.isCancelled, self.track.key == key else { return }
                guard let image = result.0 else { self.artworkKey = ""; self.loadFallback(for:next); return }
                self.fallbackTask?.cancel(); self.artworkTrackKey = key; self.artwork = image
                if self.albumPalette != result.1 { self.albumPalette = result.1 }
                self.appendPalette(result.1, for:key)
                self.prepareIslandBackdrop()
                self.onUpdate?()
                // Safari's Now Playing art is often a small frame; upgrade to YouTube's HD thumbnail.
                if image.width < 1000, next.bundle == "com.apple.Safari" { self.upgradeArtwork(for:next,current:image.width) }
            }
        } else if changed, next.available { loadFallback(for:next) }
        if !next.available {
            artworkTask?.cancel(); fallbackTask?.cancel(); artworkKey = ""; artworkTrackKey = ""
            artwork = nil; albumPalette = .neutral; collection = []; playlistCount = 0; paletteTrackKey = ""
        }
        prepareIslandBackdrop()
        onUpdate?()
    }

    private func prepareIslandBackdrop() {
        guard track.available, backdropKey != track.key || backdropCover !== artwork else { return }
        let cover = artwork
        guard let image = cover.map({ CIImage(cgImage: $0) }) ?? video.frames.stillImage else { return }
        let key = track.key
        backdropTask?.cancel()
        backdropKey = key
        backdropCover = cover
        backdropTask = Task {
            let (card, palette) = await Task.detached(priority: .utility) {
                let card = PlayerCardArtwork.backdrop(from: image)
                return (card, cover == nil ? card.map(AlbumPalette.colors(in:)) : nil)
            }.value
            guard !Task.isCancelled, track.key == key else { return }
            cardBackdrop = card
            if let palette { appendPalette(palette, for: key) }
            onUpdate?()
        }
    }
    private func loadFallback(for snapshot: Track) {
        fallbackTask?.cancel()
        fallbackTask = Task {
            try? await Task.sleep(for:.milliseconds(700))
            guard !Task.isCancelled, track.key == snapshot.key, artworkTrackKey != snapshot.key else { return }
            let link = await sourceLink(snapshot,at:nil)
            var result: (CGImage?,AlbumPalette) = (nil,.neutral)
            if !Task.isCancelled, let link { result = await Self.bestThumbnail(link) ?? result }
            guard !Task.isCancelled, track.key == snapshot.key, artworkTrackKey != snapshot.key else { return }
            artwork = result.0; albumPalette = result.1; artworkTrackKey = snapshot.key
            if result.0 != nil { appendPalette(result.1,for:snapshot.key) }
            prepareIslandBackdrop()
            onUpdate?()
        }
    }
    /// Fetches the largest real YouTube thumbnail for the verified playing video.
    private static func bestThumbnail(_ link: String) async -> (CGImage?,AlbumPalette)? {
        for url in YouTubeLink.thumbnails(link) {
            var request = URLRequest(url:url); request.timeoutInterval = 5
            guard let (data,response) = try? await URLSession.shared.data(for:request), (response as? HTTPURLResponse)?.statusCode == 200,
                  data.count > 2000, data.count <= 6*1024*1024 else { continue }
            let result = await Task.detached(priority:.utility) { AlbumPalette.extract(data) }.value
            // YouTube serves a 120×90 grey placeholder when a size is missing.
            if let image = result.0, image.width >= 320 { return result }
        }
        return nil
    }
    private var upgradeTask: Task<Void,Never>?
    private func upgradeArtwork(for snapshot: Track, current width: Int) {
        upgradeTask?.cancel()
        upgradeTask = Task {
            guard let link = await sourceLink(snapshot,at:nil), !Task.isCancelled,
                  let result = await Self.bestThumbnail(link), let image = result.0, image.width > width,
                  !Task.isCancelled, track.key == snapshot.key else { return }
            artwork = image
            if albumPalette != result.1 { albumPalette = result.1 }
            appendPalette(result.1, for: snapshot.key)
            prepareIslandBackdrop()
            onUpdate?()
        }
    }
    private func appendPalette(_ palette:AlbumPalette, for key:String) {
        guard track.available else { return }
        if paletteTrackKey == key { if !collection.isEmpty { collection[collection.count-1] = palette }; return }
        paletteTrackKey = key
        collection.append(palette); collection = Array(collection.suffix(12)); playlistCount = collection.count
    }
    func palette(for mode:PaletteMode) -> AlbumPalette {
        switch mode {
        case .album: return albumPalette
        case .monochrome: return .neutral
        case .playlist:
            guard !collection.isEmpty else { return albumPalette }
            return AlbumPalette(colors:(0..<4).map { i in RGB.average(collection.map { $0.colors[i] }) })
        }
    }
    func togglePlay() {
        if video.control(.toggle) { return }
        if ownsRemote { commands.send(2) }
    }
    func next() {
        if video.control(.next) { return }
        guard ownsRemote else { return }
        if advancedSafari && track.bundle == "com.apple.Safari" { let item = track; Task { if !(await SafariBridge.command("next",title:item.title)), track.matches(item), ownsRemote { commands.send(4) } } }
        else { commands.send(4) }
    }
    func previous() {
        if video.control(.previous) { return }
        guard ownsRemote else { return }
        if advancedSafari && track.bundle == "com.apple.Safari" { let item = track; Task { if !(await SafariBridge.command("previous",title:item.title)), track.matches(item), ownsRemote { commands.send(5) } } }
        else { commands.send(5) }
    }
    func seek(_ time:Double) {
        guard time.isFinite, track.duration > 0 else { return }
        let value = max(0,min(track.duration,time))
        let handledByVideo = video.control(.seek(value))
        let dispatchedRemote = !handledByVideo && canSeekRemote
        if dispatchedRemote { commands.seek(value) }
        if !handledByVideo && advancedSafari && track.bundle == "com.apple.Safari" && video.safariTab?.selected != false {
            let item = track
            Task { _ = await SafariBridge.command("seek", value: value, title: item.title) }
        } else if !handledByVideo && !dispatchedRemote {
            return
        }
        pendingSeek = (key: track.key, target: value, until: Date().addingTimeInterval(1.5))
        track.elapsed = value; track.timestamp = Date(); onUpdate?()
    }
    func refreshSafari() {
        guard advancedSafari, track.bundle == "com.apple.Safari" else { return }
        let current = track
        Task {
            let value = await SafariBridge.snapshot(title:current.title)
            guard self.track.key == current.key else { return }
            self.safari = value
            if value == nil { flash("Advanced controls need Safari’s Allow JavaScript from Apple Events setting.") }
        }
    }
    func setRate(_ rate: Double, preservePitch: Bool) {
        guard track.bundle == "com.apple.Safari", advancedSafari else { flash("Playback speed needs Advanced Safari controls."); return }
        Task {
            let okay = await SafariBridge.command("rate",value:rate,title:track.title)
            _ = await SafariBridge.command("pitch",value:preservePitch ? 1 : 0,title:track.title)
            if !okay { flash("Safari could not change playback speed.") }; refreshSafari()
        }
    }
    func loadLyrics() {
        guard track.available else { return }
        let current = track; lyricsStatus = "Finding lyrics…"
        Task {
            let result = await lyricService.fetch(current)
            guard track.key == current.key else { return }
            lyrics = result?.lines ?? []; plainLyrics = result?.plain ?? ""
            lyricsStatus = result == nil ? "No matching lyrics were found for this video." : "Lyrics from LRCLIB"
        }
    }
    func markLoopA() { loopA = track.position; loopB = nil; loopEnabled = false; loopTimer?.invalidate() }
    func markLoopB() {
        guard let a = loopA, track.position > a+0.5 else { flash("Set A before B; keep at least half a second between them."); return }
        loopB = track.position; loopEnabled = true
        loopTimer?.invalidate()
        let timer = Timer(timeInterval:0.12,repeats:true) { [weak self] _ in Task { @MainActor in
            guard let self, self.loopEnabled, self.track.playing, let a = self.loopA, let b = self.loopB else { return }
            if self.track.position >= b { self.seek(a) }
        } }
        loopTimer = timer; RunLoop.main.add(timer,forMode:.common)
    }
    func clearLoop() { loopTimer?.invalidate(); loopTimer = nil; loopA = nil; loopB = nil; loopEnabled = false }
    /// The alternate player designs also offer a second press to return to the previous app.
    func openSource() {
        guard !track.bundle.isEmpty else { return }
        // Second press: go back to where you were working.
        if canReturn, let previous = returnApp {
            returnApp = nil
            previous.activate(options:[.activateAllWindows])
            return
        }
        if let front = NSWorkspace.shared.frontmostApplication, front.bundleIdentifier != track.bundle, front != NSRunningApplication.current {
            returnApp = front
        }
        revealPlayingSource()
    }

    func revealPlayingSource() {
        let snapshot = track
        guard snapshot.available else { return }
        Task {
            if DockVideoProbe.browsers.contains(snapshot.bundle) {
                if video.track?.matches(snapshot) == true, await video.revealSource() { return }
                guard track.key == snapshot.key else { return }
                video.rescan()
                flash("Couldn’t locate the playing tab.")
            } else if let app = snapshot.sourceApplication {
                let opened = await Task.detached(priority: .userInitiated) {
                    DockWindowSystem.reveal(app, document: snapshot.documentURL)
                }.value
                if !opened, track.key == snapshot.key { flash("Couldn’t locate the playing window.") }
            } else {
                flash("The playing app is no longer available.")
            }
        }
    }
    func openMix() {
        let snapshot = track
        guard snapshot.available, snapshot.bundle == "com.apple.Safari" else { return }
        Task {
            let link = await sourceLink(snapshot,at:nil)
            guard track.key == snapshot.key else { return }
            guard let link, let mix = YouTubeLink.mix(link) else { flash("Keep the playing YouTube watch tab open to start a Mix."); return }
            YouTubeLink.open(mix)
        }
    }
    func flash(_ text:String) {
        notice = text; noticeTask?.cancel()
        noticeTask = Task { try? await Task.sleep(for:.seconds(3)); guard !Task.isCancelled else { return }; self.notice = nil }
    }
    func setSleep(minutes:Int) {
        sleepTask?.cancel()
        guard minutes > 0 else { sleepUntil = nil; return }
        sleepUntil = Date().addingTimeInterval(Double(minutes)*60)
        sleepTask = Task {
            try? await Task.sleep(for:.seconds(Double(minutes)*60))
            guard !Task.isCancelled else { return }
            if self.track.playing, self.canControlPlayback {
                if self.ownsRemote {
                    self.commands.send(1)
                    self.flash("Sleep timer paused playback")
                } else if self.video.control(.toggle) { self.flash("Sleep timer paused playback") }
            }
            self.sleepUntil = nil
        }
    }
    func copyLink(atCurrentTime:Bool) {
        let snapshot = track
        Task {
            let url = await sourceLink(snapshot,at:atCurrentTime ? snapshot.position : nil)
            guard let url else { flash("Open a YouTube watch tab in Safari to copy its link."); return }
            NSPasteboard.general.clearContents(); NSPasteboard.general.setString(url,forType:.string)
            flash(atCurrentTime ? "Copied link at \(formatTime(snapshot.position))" : "Copied track link")
        }
    }
    func bookmark(_ preferences:Preferences) {
        let snapshot = track
        guard snapshot.available else { return }
        Task {
            let url = await sourceLink(snapshot,at:snapshot.position)
            preferences.bookmarks.insert(Bookmark(id:UUID(),title:snapshot.title,artist:snapshot.artist,seconds:snapshot.position,url:url,saved:Date()),at:0)
            preferences.bookmarks = Array(preferences.bookmarks.prefix(100)); flash("Saved bookmark at \(formatTime(snapshot.position))")
        }
    }
    func sourceLink(_ snapshot:Track,at seconds:Double?) async -> String? {
        if video.track?.matches(snapshot) == true, let url = video.sourceURL,
           ["https", "http"].contains(url.scheme?.lowercased() ?? "") {
            return DockSafariMedia.link(url, at: seconds).absoluteString
        }
        if snapshot.bundle == "com.apple.Safari" {
            let title = snapshot.title
            let script = """
            with timeout of 3 seconds
            tell application "Safari"
                set candidates to ""
                repeat with w in windows
                    repeat with t in tabs of w
                        set u to URL of t
                        if u is not missing value then
                            if u contains "youtube.com/watch" or u contains "youtu.be/" or u contains "youtube.com/shorts/" then
                                set tabTitle to name of t
                                if tabTitle is missing value then set tabTitle to ""
                                set candidates to candidates & u & (character id 31) & tabTitle & linefeed
                            end if
                        end if
                    end repeat
                end repeat
                return candidates
            end tell
            end timeout
            """
            guard let raw = await AppleEvents.run(script) else { return nil }
            let candidates = raw.split(separator:"\n").compactMap { line -> (String,String)? in
                let fields = line.split(separator:"\u{1f}",omittingEmptySubsequences:false)
                guard fields.count == 2 else { return nil }; return (String(fields[0]),String(fields[1]))
            }
            // Never copy a random tab when several videos are open.
            let exact = candidates.filter { $0.1.replacingOccurrences(of:" - YouTube",with:"").localizedCaseInsensitiveCompare(title) == .orderedSame }
            let related = candidates.filter { $0.1.localizedCaseInsensitiveContains(title) }
            let selected = exact.count == 1 ? exact[0] : related.count == 1 ? related[0] : candidates.count == 1 ? candidates[0] : nil
            guard let selected, var parts = URLComponents(string:selected.0),
                  ["https", "http"].contains(parts.scheme?.lowercased() ?? ""),
                  let host = parts.host?.lowercased(),
                  parts.user == nil, parts.password == nil,
                  host == "youtu.be" || host == "youtube.com" || host.hasSuffix(".youtube.com") else { return nil }
            var query = (parts.queryItems ?? []).filter { !["t","start"].contains($0.name) }
            if let seconds { query.append(URLQueryItem(name:"t",value:"\(Int(seconds))s")) }
            parts.queryItems = query.isEmpty ? nil : query
            return parts.string
        }
        return nil
    }
}

final class StreamReader: @unchecked Sendable {
    private let queue = DispatchQueue(label:"musicball.media.decode",qos:.utility)
    private var buffer = Data()
    private let callback: (Data) -> Void
    init(callback:@escaping (Data)->Void) { self.callback = callback }
    func append(_ data:Data) {
        guard !data.isEmpty else { return }
        queue.async {
            self.buffer.append(data)
            // Bound malformed input and handle split UTF-8 bytes before decoding.
            if self.buffer.count > 12*1024*1024 { self.buffer.removeAll(); return }
            while let end = self.buffer.firstIndex(of:10) {
                let line = self.buffer.subdata(in:0..<end)
                self.buffer.removeSubrange(0...end)
                if !line.isEmpty { self.callback(line) }
            }
        }
    }
}

final class MediaCommands {
    private let bundle: CFBundle?
    private let sendFunction: (@convention(c)(Int,AnyObject?)->Void)?
    private let seekFunction: (@convention(c)(Double)->Void)?
    private let shuffleFunction: (@convention(c)(Int)->Void)?
    private let repeatFunction: (@convention(c)(Int)->Void)?
    private var seekTask: Task<Void, Never>?
    private var seekProcess: Process?
    /// Test injection seam so self-tests verify seek dispatch without disturbing active playback.
    var onSeekOverride: ((Double) -> Void)?
    var available: Bool { sendFunction != nil || seekFunction != nil }
    static let seekScript = """
    ObjC.import("Foundation");
    var raw = $.NSProcessInfo.processInfo.environment.objectForKey("MUSICBALL_SEEK_SECONDS");
    var pos = raw ? Number(raw.js) : NaN;
    if (Number.isFinite(pos) && pos >= 0) {
      var bundle = $.NSBundle.bundleWithPath("/System/Library/PrivateFrameworks/MediaRemote.framework");
      if (bundle && bundle.load) {
        ObjC.bindFunction("MRMediaRemoteSendCommand", ["bool", ["unsigned int", "id"]]);
        ObjC.bindFunction("MRMediaRemoteSetElapsedTime", ["bool", ["double"]]);
        if (!$.MRMediaRemoteSendCommand(24, $({"kMRMediaRemoteOptionPlaybackPosition": pos}))) {
          $.MRMediaRemoteSetElapsedTime(pos);
        }
        $.NSRunLoop.mainRunLoop.runUntilDate($.NSDate.dateWithTimeIntervalSinceNow(0.15));
      }
    }
    """
    static func validatedSeekValue(_ seconds: Double) -> String? {
        guard seconds.isFinite, seconds >= 0 else { return nil }
        return String(format: "%.3f", seconds)
    }
    init() {
        let b = CFBundleCreate(kCFAllocatorDefault,URL(fileURLWithPath:"/System/Library/PrivateFrameworks/MediaRemote.framework") as CFURL)
        bundle = b
        func pointer(_ name:String) -> UnsafeMutableRawPointer? { b.flatMap { CFBundleGetFunctionPointerForName($0,name as CFString) } }
        sendFunction = pointer("MRMediaRemoteSendCommand").map { unsafeBitCast($0,to:(@convention(c)(Int,AnyObject?)->Void).self) }
        seekFunction = pointer("MRMediaRemoteSetElapsedTime").map { unsafeBitCast($0,to:(@convention(c)(Double)->Void).self) }
        shuffleFunction = pointer("MRMediaRemoteSetShuffleMode").map { unsafeBitCast($0,to:(@convention(c)(Int)->Void).self) }
        repeatFunction = pointer("MRMediaRemoteSetRepeatMode").map { unsafeBitCast($0,to:(@convention(c)(Int)->Void).self) }
    }
    func send(_ command:Int) { sendFunction?(command,nil) }
    func cancelSeek() {
        seekTask?.cancel(); seekTask = nil
        if seekProcess?.isRunning == true { seekProcess?.terminate() }
        seekProcess = nil
    }
    func seek(_ seconds:Double) {
        guard let value = Self.validatedSeekValue(seconds) else { return }
        if let onSeekOverride { onSeekOverride(seconds); return }
        cancelSeek()
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-l", "JavaScript", "-e", Self.seekScript]
        var env = ProcessInfo.processInfo.environment
        env["MUSICBALL_SEEK_SECONDS"] = value
        process.environment = env
        seekProcess = process
        seekTask = Task.detached(priority: .userInitiated) {
            do {
                try process.run()
                process.waitUntilExit()
            } catch {
                await MainActor.run { [weak self] in self?.seekFunction?(seconds) }
            }
        }
    }
    func shuffle(_ mode:Int) { shuffleFunction?(mode) }
    func repeatMode(_ mode:Int) { repeatFunction?(mode) }
}

enum AppleEvents {
    static func run(_ source:String) async -> String? {
        await Task.detached(priority:.userInitiated) {
            var error: NSDictionary?
            let value = NSAppleScript(source:source)?.executeAndReturnError(&error)
            return error == nil ? value?.stringValue : nil
        }.value
    }
}

@MainActor final class MacVolume: ObservableObject {
    @Published private(set) var level = 0.5
    @Published private(set) var writable = true
    private var device = AudioObjectID(0)
    private var listener: AudioObjectPropertyListenerBlock?
    private var deviceListener: AudioObjectPropertyListenerBlock?
    deinit {
        if let listener, device != 0 {
            var address = AudioObjectPropertyAddress(mSelector:kAudioDevicePropertyVolumeScalar,mScope:kAudioDevicePropertyScopeOutput,mElement:0)
            AudioObjectRemovePropertyListenerBlock(device,&address,.main,listener)
        }
        if let deviceListener {
            var address = AudioObjectPropertyAddress(mSelector:kAudioHardwarePropertyDefaultOutputDevice,mScope:kAudioObjectPropertyScopeGlobal,mElement:0)
            AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject),&address,.main,deviceListener)
        }
    }
    init() {
        refreshDevice()
        var address = AudioObjectPropertyAddress(mSelector:kAudioHardwarePropertyDefaultOutputDevice,mScope:kAudioObjectPropertyScopeGlobal,mElement:0)
        let block: AudioObjectPropertyListenerBlock = { [weak self] _,_ in Task { @MainActor in self?.refreshDevice() } }
        deviceListener = block
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject),&address,.main,block)
    }
    private func refreshDevice() {
        if let listener, device != 0 {
            var address = volumeAddress
            AudioObjectRemovePropertyListenerBlock(device,&address,.main,listener)
        }
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var address = AudioObjectPropertyAddress(mSelector:kAudioHardwarePropertyDefaultOutputDevice,mScope:kAudioObjectPropertyScopeGlobal,mElement:0)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject),&address,0,nil,&size,&device)
        address = volumeAddress
        var settable: DarwinBoolean = false
        writable = AudioObjectIsPropertySettable(device,&address,&settable) == noErr && settable.boolValue
        read()
        let block: AudioObjectPropertyListenerBlock = { [weak self] _,_ in Task { @MainActor in self?.read() } }
        listener = block
        AudioObjectAddPropertyListenerBlock(device,&address,.main,block)
    }
    private var volumeAddress: AudioObjectPropertyAddress { AudioObjectPropertyAddress(mSelector:kAudioDevicePropertyVolumeScalar,mScope:kAudioDevicePropertyScopeOutput,mElement:0) }
    func read() {
        var address = volumeAddress, value:Float32 = 0, size = UInt32(MemoryLayout<Float32>.size)
        if AudioObjectGetPropertyData(device,&address,0,nil,&size,&value) == noErr {
            let next = Double(value); if next != level { level = next }
        }
    }
    func set(_ value:Double) {
        guard writable else { return }
        var target = Float32(max(0,min(1,value))), address = volumeAddress
        if AudioObjectSetPropertyData(device,&address,0,nil,UInt32(MemoryLayout<Float32>.size),&target) == noErr { level = Double(target) }
    }
    func adjust(_ delta:Double) { set(level+delta) }
}

func formatTime(_ seconds:Double) -> String {
    guard seconds.isFinite else { return "0:00" }
    let n = Int(max(0,seconds)); return n >= 3600 ? String(format:"%d:%02d:%02d",n/3600,n/60%60,n%60) : String(format:"%d:%02d",n/60,n%60)
}
