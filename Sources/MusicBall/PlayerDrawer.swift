// A Music Ball — Copyright (C) 2026 harmless-bot
// Licensed under GPL-3.0-or-later with NOTICE attribution (see LICENSE / NOTICE).

import AppKit
import SwiftUI
import CoreImage

enum PlayerPane: String, CaseIterable { case none, lyrics = "Lyrics", queue = "Queue", practice = "Practice", bookmarks = "Bookmarks", settings = "Ball", artwork = "Artwork", notes = "Notes", history = "Recent tracks", handoff = "Phone handoff", tempo = "Tap tempo", audio = "Safari audio motion", listening = "Listening" }
@MainActor final class PlayerPresentation: ObservableObject {
    enum Interaction: Hashable { case menu, volume, seek, hover }
    @Published var pane = PlayerPane.none {
        didSet { if oldValue != pane { activity() } }
    }
    @Published private(set) var controlsVisible = true
    var visibilityChanged: ((Bool) -> Void)?
    private var islandOpen = false
    private var interactions = Set<Interaction>()
    private var hideTimer: Timer?
    var extraHeight: CGFloat { pane == .none ? 0 : pane == .settings ? 180 : 164 }
    var isScrubbing: Bool { interactions.contains(.seek) }

    func setIslandOpen(_ open: Bool) {
        islandOpen = open
        hideTimer?.invalidate()
        hideTimer = nil
        interactions.removeAll()
        if open { activity() }
    }

    func holdControls(_ interaction: Interaction, _ active: Bool) {
        guard islandOpen else { return }
        if active { interactions.insert(interaction) } else { interactions.remove(interaction) }
        activity()
    }

    func activity() {
        guard islandOpen else { return }
        setVisible(true)
        guard pane == .none, interactions.isEmpty, !NSWorkspace.shared.isVoiceOverEnabled else {
            hideTimer?.invalidate()
            hideTimer = nil
            return
        }
        let deadline = Date(timeIntervalSinceNow: 2)
        if let hideTimer { hideTimer.fireDate = deadline; return }
        let timer = Timer(fire: deadline, interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.hideTimer = nil
                self?.setVisible(false)
            }
        }
        hideTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func setVisible(_ visible: Bool) {
        guard controlsVisible != visible else { return }
        controlsVisible = visible
        visibilityChanged?(visible)
    }
}

struct PlayerDrawer: View {
    @ObservedObject var presentation: PlayerPresentation
    @ObservedObject var media: MediaSession
    @ObservedObject var preferences: Preferences
    @ObservedObject var volume: MacVolume
    let audio: SafariAudio
    @State private var query = ""
    @State private var speed = 1.0
    @State private var preservePitch = true
    @State private var showSavedLinks = true
    var body: some View {
        VStack(spacing:10) {
            Rectangle().fill(LinearGradient(colors:[.clear,.white.opacity(0.16),.clear],startPoint:.leading,endPoint:.trailing)).frame(height:1)
            HStack {
                Text(presentation.pane.rawValue).font(.system(size:12,weight:.semibold,design:.rounded))
                Spacer()
                IconButton(symbol:"chevron.down",label:"Close panel",size:20) { presentation.pane = .none }
            }
            Group {
                switch presentation.pane {
                case .lyrics: lyrics
                case .queue: queue
                case .practice: practice
                case .bookmarks: bookmarks
                case .settings: settings
                case .artwork: artwork
                case .notes: NotesPane(media:media,preferences:preferences)
                case .history: HistoryPane(media:media,preferences:preferences)
                case .handoff: HandoffPane(media:media)
                case .tempo: TempoPane()
                case .audio: AudioMotionPane(audio:audio,preferences:preferences)
                case .listening: ListeningPane(ledger:preferences.listening,media:media)
                case .none: EmptyView()
                }
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
        }.padding(.horizontal,12).padding(.bottom,12)
            .foregroundStyle(.white).font(.system(size:10))
    }
    private var lyrics: some View {
        TimelineView(.periodic(from:.now,by:0.5)) { _ in
            Group {
                if !media.lyrics.isEmpty {
                    let active = media.lyrics.lastIndex(where: { $0.time <= media.track.position }) ?? 0
                    VStack(spacing:9) {
                        if active > 0 { Text(media.lyrics[active-1].text).foregroundStyle(BallUI.secondary).blur(radius:1).lineLimit(1) }
                        Button { media.seek(media.lyrics[active].time) } label: {
                            Text(media.lyrics[active].text).font(.system(size:13,weight:.semibold)).multilineTextAlignment(.center).lineLimit(3)
                        }.buttonStyle(.plain).help("Click to seek to this line")
                        if active+1 < media.lyrics.count { Text(media.lyrics[active+1].text).foregroundStyle(BallUI.secondary).blur(radius:1).lineLimit(1) }
                        Text("Lyrics from LRCLIB").font(.system(size:8)).foregroundStyle(BallUI.secondary)
                    }.animation(preferences.reducedMotion ? nil : .easeInOut(duration:0.3),value:active)
                } else if !media.plainLyrics.isEmpty {
                    ScrollView { Text(media.plainLyrics).font(.system(size:11)).multilineTextAlignment(.center).frame(maxWidth:.infinity) }
                } else {
                    VStack(spacing:10) {
                        Text(media.lyricsStatus).foregroundStyle(BallUI.secondary).multilineTextAlignment(.center)
                        Button("Find lyrics",action:media.loadLyrics).controlSize(.small)
                    }
                }
            }
        }
    }
    private var queue: some View {
        VStack(spacing:8) {
            HStack {
                TextField("Filter playlist",text:$query).textFieldStyle(.roundedBorder).controlSize(.small)
                IconButton(symbol:"arrow.clockwise",label:"Refresh YouTube playlist",size:20) { media.refreshSafari() }
                IconButton(symbol:"doc.on.clipboard",label:"Add copied YouTube links",size:20) {
                    let links = YouTubeLink.dropped(NSPasteboard.general.string(forType:.string) ?? "")
                    for url in links where !preferences.queuedLinks.contains(url.absoluteString) { preferences.queuedLinks.append(url.absoluteString) }
                    preferences.queuedLinks = Array(preferences.queuedLinks.suffix(100))
                    media.flash(links.isEmpty ? "Copy a YouTube video link first." : "Added copied YouTube links")
                }
            }
            if !preferences.queuedLinks.isEmpty {
                Picker("Queue source",selection:$showSavedLinks) { Text("Saved links").tag(true); Text("Playing playlist").tag(false) }.pickerStyle(.segmented)
            }
            if !preferences.queuedLinks.isEmpty && showSavedLinks {
                ScrollView {
                    LazyVStack(alignment:.leading,spacing:8) {
                        ForEach(preferences.queuedLinks,id:\.self) { raw in
                            QueuedVideoRow(raw:raw) { preferences.queuedLinks.removeAll { $0 == raw } }
                        }
                    }
                }
            } else if let items = media.safari?.queue, !items.isEmpty {
                ScrollView {
                    LazyVStack(alignment:.leading,spacing:8) {
                        ForEach(items.filter { query.isEmpty || $0.title.localizedCaseInsensitiveContains(query) }) { item in
                            Button {
                                if YouTubeLink.videoID(item.url) != nil, let url = URL(string:item.url) { YouTubeLink.open(url) }
                            } label: {
                                HStack(spacing:8) {
                                    Image(systemName:"play.fill").font(.system(size:9))
                                    Text(item.title).lineLimit(2).frame(maxWidth:.infinity,alignment:.leading)
                                }.padding(.vertical,3)
                            }.buttonStyle(BallButtonStyle())
                        }
                    }
                }
            } else {
                VStack(spacing:6) {
                    Text(media.advancedSafari ? "Open a YouTube playlist, then refresh." : "Playlist access uses Advanced Safari controls.").foregroundStyle(BallUI.secondary).multilineTextAlignment(.center)
                    Button("Search YouTube") {
                        var url = URLComponents(string:"https://www.youtube.com/results")!
                        url.queryItems = [URLQueryItem(name:"search_query",value:query.isEmpty ? media.track.title : query)]
                        if let value = url.url { YouTubeLink.open(value) }
                    }.controlSize(.small)
                }.frame(maxHeight:.infinity)
            }
        }
    }
    private var practice: some View {
        VStack(spacing:9) {
            HStack {
                Button(media.loopA.map { "A: \(formatTime($0))" } ?? "Set A",action:media.markLoopA)
                Button(media.loopB.map { "B: \(formatTime($0))" } ?? "Set B",action:media.markLoopB)
                IconButton(symbol:"xmark",label:"Clear loop",size:20,action:media.clearLoop)
            }.controlSize(.small)
            HStack {
                Button("−10 s") { media.seek(media.track.position-10) }
                Button("+10 s") { media.seek(media.track.position+10) }
                Button("Bookmark") { media.bookmark(preferences) }
            }.controlSize(.small)
            HStack {
                Text("Speed")
                Slider(value:$speed,in:0.25...2).controlSize(.small)
                Text(String(format:"%.2f×",speed)).monospacedDigit().frame(width:39)
                Button("Set") { media.setRate(speed,preservePitch:preservePitch) }.controlSize(.small)
            }
            HStack {
                Toggle("Keep pitch",isOn:$preservePitch).toggleStyle(.checkbox)
                Spacer()
                Button("Copy link") { media.copyLink(atCurrentTime:true) }.controlSize(.small)
            }
            if let note = media.notice { Text(note).font(.system(size:9)).foregroundStyle(BallUI.secondary).lineLimit(2) }
        }
    }
    private var bookmarks: some View {
        Group {
            if preferences.bookmarks.isEmpty {
                VStack(spacing:8) {
                    Text("Save a track and a moment.").foregroundStyle(BallUI.secondary)
                    Button("Save this moment") { media.bookmark(preferences) }.controlSize(.small)
                }
            } else {
                ScrollView {
                    LazyVStack(spacing:9) {
                        ForEach(preferences.bookmarks) { bookmark in
                            HStack(spacing:8) {
                                Button {
                                    if bookmark.title == media.track.title { media.seek(bookmark.seconds) }
                                    else if let raw = bookmark.url, let url = YouTubeLink.canonical(raw,at:bookmark.seconds) { YouTubeLink.open(url) }
                                } label: {
                                    VStack(alignment:.leading,spacing:3) {
                                        Text(bookmark.title).lineLimit(1)
                                        Text(formatTime(bookmark.seconds)).font(.system(size:9,design:.monospaced)).foregroundStyle(BallUI.secondary)
                                    }.frame(maxWidth:.infinity,alignment:.leading)
                                }.buttonStyle(.plain)
                                IconButton(symbol:"trash",label:"Delete bookmark",size:20) { preferences.bookmarks.removeAll { $0.id == bookmark.id } }
                            }
                        }
                    }
                }
            }
        }
    }
    private var settings: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:9) {
                Picker("Player",selection:$preferences.playerDesign) { ForEach(PlayerDesign.allCases,id:\.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
                    .help("Takes effect the next time the player opens")
                PlayerMediaOptions(preferences: preferences)
                Picker("Style",selection:$preferences.style) { ForEach(BallStyle.allCases,id:\.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
                if preferences.style != .sphere { ArtworkLayoutControl(media:media,preferences:preferences) }
                if preferences.style == .liquid {
                    Picker("Liquid colors",selection:$preferences.appearance.liquidColors) { ForEach(LiquidColors.allCases,id:\.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
                    HStack { Text("Color strength"); Slider(value:$preferences.appearance.liquidIntensity,in:0.35...1).controlSize(.small) }
                    HStack { Text("Color motion"); Slider(value:$preferences.appearance.colorFlow,in:0.5...2.2).controlSize(.small).accessibilityLabel("Color motion") }
                    Text("Flowing color around a sharp album cover.").font(.system(size:9)).foregroundStyle(BallUI.secondary).fixedSize(horizontal:false,vertical:true)
                }
                if preferences.style != .sphere {
                    Toggle("Soft animated aura",isOn:$preferences.appearance.auraEnabled)
                    if preferences.appearance.auraEnabled { HStack { Text("Aura strength"); Slider(value:$preferences.appearance.auraStrength,in:0.15...0.8).controlSize(.small).accessibilityLabel("Aura strength") } }
                }
                Picker("Physics",selection:$preferences.interaction.feel) { ForEach(PhysicsFeel.allCases,id:\.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
                Picker("Movement",selection:$preferences.motionPattern) { ForEach(BallMotion.allCases,id:\.self) { Text($0.rawValue).tag($0) } }
                Picker("Artwork transition",selection:$preferences.appearance.transition) { ForEach(ArtTransition.allCases,id:\.self) { Text($0.rawValue).tag($0) } }
                HStack { Text("Motion"); Slider(value:$preferences.speed,in:0.5...2).controlSize(.small) }
                HStack { Text("Size"); Slider(value:$preferences.diameter,in:40...180).controlSize(.small) }
                Toggle("Keep player open", isOn: $preferences.pinned)
                    .help("Keep the player expanded when you click outside it")
                Toggle("Animate ball",isOn:$preferences.motion)
                Toggle("Breathe while paused",isOn:$preferences.appearance.idleBreathing)
                Toggle("Gesture motion feedback",isOn:$preferences.appearance.gestureMotion)
                Toggle("Subtle cursor follow",isOn:$preferences.appearance.cursorFollow)
                Toggle("Live Safari audio motion",isOn:$preferences.liveAudioMotion)
                Toggle("Throw momentum",isOn:$preferences.momentum)
                Toggle("Wall bounces",isOn:$preferences.interaction.bounce)
                Toggle("Trackpad haptics",isOn:$preferences.interaction.haptics)
                Toggle("Fast swipe skips three",isOn:$preferences.interaction.multiSkip)
                Toggle("Hold ⌘⌥ to click through",isOn:$preferences.interaction.ghost)
                HStack { Text("Swipe sensitivity"); Slider(value:$preferences.interaction.sensitivity,in:0.5...1.5).controlSize(.small) }
                Toggle("Advanced Safari controls",isOn:$preferences.interaction.advancedSafari)
                if preferences.interaction.advancedSafari {
                    Text("Playlist and speed controls need Safari → Develop → Allow JavaScript from Apple Events.").font(.system(size:9)).foregroundStyle(BallUI.secondary).fixedSize(horizontal:false,vertical:true)
                }
                Text("Drag to move. Two-finger left/right changes tracks; up/down changes volume.").font(.system(size:9)).foregroundStyle(BallUI.secondary)
            }.toggleStyle(.checkbox)
        }
    }
    private var artwork: some View {
        Group {
            if let art = media.artwork {
                Image(nsImage:NSImage(cgImage:art,size:NSSize(width:art.width,height:art.height)))
                    .resizable().interpolation(.high).scaledToFit().clipShape(RoundedRectangle(cornerRadius:8,style:.continuous))
            } else { Text("Safari has not supplied artwork for this video.").foregroundStyle(BallUI.secondary) }
        }
    }
}
