// A Music Ball — Copyright (C) 2026 harmless-bot
// Licensed under GPL-3.0-or-later with NOTICE attribution (see LICENSE / NOTICE).

import AppKit
import SwiftUI
import CoreImage

struct TrackNote: Codable, Identifiable {
    var id = UUID()
    var key: String
    var title: String
    var seconds: Double
    var text: String
    var saved = Date()
}
struct RecentTrack: Codable, Identifiable {
    var id: String { key }
    var key: String
    var title: String
    var artist: String
    var url: String?
    var heard = Date()
}
struct TapTempo {
    private var taps: [Double] = []
    mutating func tap(at time: Double) -> Double? {
        if let last = taps.last, time-last > 2.5 { taps = [] }
        taps.append(time); taps = Array(taps.suffix(9))
        guard taps.count >= 3 else { return nil }
        let intervals = zip(taps.dropFirst(),taps).map { $0-$1 }.filter { $0 > 0.15 && $0 < 2.5 }
        guard intervals.count >= 2 else { return nil }
        let median = intervals.sorted()[intervals.count/2]
        let regular = intervals.filter { abs($0-median) < median*0.25 }
        return 60/(regular.reduce(0,+)/Double(regular.count))
    }
    mutating func reset() { taps = [] }
}

enum HandoffCode {
    static func image(for url: URL) -> NSImage? {
        guard YouTubeLink.videoID(url.absoluteString) != nil,
              let filter = CIFilter(name:"CIQRCodeGenerator") else { return nil }
        filter.setValue(Data(url.absoluteString.utf8),forKey:"inputMessage")
        filter.setValue("M",forKey:"inputCorrectionLevel")
        guard let output = filter.outputImage?.transformed(by:CGAffineTransform(scaleX:6,y:6)),
              let cg = CIContext().createCGImage(output,from:output.extent) else { return nil }
        return NSImage(cgImage:cg,size:NSSize(width:cg.width,height:cg.height))
    }
}

struct NotesPane: View {
    @ObservedObject var media: MediaSession
    @ObservedObject var preferences: Preferences
    @State private var text = ""
    var body: some View {
        VStack(spacing:8) {
            HStack {
                TextField("Note at this moment",text:$text).textFieldStyle(.roundedBorder).controlSize(.small).onSubmit(save)
                IconButton(symbol:"plus",label:"Save timestamped note",size:22,action:save).disabled(text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || !media.track.available)
            }
            ScrollView {
                LazyVStack(alignment:.leading,spacing:9) {
                    ForEach(preferences.notes.filter { $0.key == media.track.key }) { note in
                        HStack(alignment:.top,spacing:8) {
                            Button(formatTime(note.seconds)) { media.seek(note.seconds) }.buttonStyle(.plain).monospacedDigit().foregroundStyle(Color(nsColor:media.albumPalette.accent.ns))
                            Text(note.text).frame(maxWidth:.infinity,alignment:.leading).textSelection(.enabled)
                            IconButton(symbol:"trash",label:"Remove note",size:18) { preferences.notes.removeAll { $0.id == note.id } }
                        }
                    }
                    if !preferences.notes.contains(where: { $0.key == media.track.key }) { Text("Notes stay on this Mac. Click a saved time to jump back.").foregroundStyle(BallUI.secondary) }
                }
            }
        }
    }
    private func save() {
        let clean = String(text.trimmingCharacters(in:.whitespacesAndNewlines).prefix(500))
        guard !clean.isEmpty, media.track.available else { return }
        preferences.notes.insert(TrackNote(key:media.track.key,title:media.track.title,seconds:media.track.position,text:clean),at:0)
        preferences.notes = Array(preferences.notes.prefix(300)); text = ""; media.flash("Saved timestamped note")
    }
}

struct HandoffPane: View {
    @ObservedObject var media: MediaSession
    @State private var code: NSImage?
    @State private var link: URL?
    @State private var status = "Finding the playing YouTube link…"
    @State private var generation = UUID()
    var body: some View {
        HStack(spacing:12) {
            if let code {
                Image(nsImage:code).resizable().interpolation(.none).scaledToFit().padding(7).background(.white).clipShape(RoundedRectangle(cornerRadius:8)).frame(width:126,height:126).accessibilityLabel("QR code for the current YouTube video")
            }
            VStack(alignment:.leading,spacing:10) {
                Text(code == nil ? status : "Scan to open this moment on your phone.").foregroundStyle(BallUI.secondary).fixedSize(horizontal:false,vertical:true)
                if let link { Button("Copy link") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(link.absoluteString,forType:.string); media.flash("Copied handoff link") }.controlSize(.small) }
                Button("Refresh",action:refresh).controlSize(.small)
            }
        }.task(id:media.track.key) { refresh() }.onDisappear { generation = UUID() }
    }
    private func refresh() {
        let current = media.track; code = nil; link = nil; status = "Finding the playing YouTube link…"
        let token = UUID(); generation = token
        Task {
            let raw = await media.sourceLink(current,at:current.position)
            guard generation == token, current.key == media.track.key else { return }
            guard let raw, let url = YouTubeLink.canonical(raw,at:current.position) else {
                status = "Keep the playing YouTube tab open in Safari."; return
            }
            link = url; code = HandoffCode.image(for:url)
        }
    }
}

struct HistoryPane: View {
    @ObservedObject var media: MediaSession
    @ObservedObject var preferences: Preferences
    @State private var query = ""
    var body: some View {
        VStack(spacing:8) {
            TextField("Filter recent tracks",text:$query).textFieldStyle(.roundedBorder).controlSize(.small)
            ScrollView {
                LazyVStack(alignment:.leading,spacing:9) {
                    ForEach(preferences.history.filter { query.isEmpty || ($0.title+" "+$0.artist).localizedCaseInsensitiveContains(query) }) { item in
                        HStack {
                            Button {
                                if let raw = item.url, let url = YouTubeLink.canonical(raw) { YouTubeLink.open(url) }
                                else { YouTubeLink.open(YouTubeLink.search(item.title+" "+item.artist)) }
                            } label: {
                                VStack(alignment:.leading,spacing:3) {
                                    Text(item.title).lineLimit(1)
                                    Text(item.artist).foregroundStyle(BallUI.secondary).font(.system(size:9)).lineLimit(1)
                                }.frame(maxWidth:.infinity,alignment:.leading)
                            }.buttonStyle(.plain)
                            IconButton(symbol:"trash",label:"Remove recent track",size:18) { preferences.history.removeAll { $0.key == item.key } }
                        }
                    }
                    if preferences.history.isEmpty { Text("Tracks heard from Safari appear here.").foregroundStyle(BallUI.secondary) }
                }
            }
        }
    }
}

struct TempoPane: View {
    @State private var tempo = TapTempo()
    @State private var bpm: Double?
    var body: some View {
        VStack(spacing:10) {
            Text(bpm.map { String(format:"%.0f BPM",$0) } ?? "Tap the beat").font(.system(size:24,weight:.semibold,design:.rounded)).monospacedDigit().contentTransition(.numericText())
            HStack {
                Button("Tap") { bpm = tempo.tap(at:ProcessInfo.processInfo.systemUptime) }.keyboardShortcut("t",modifiers:[])
                Button("Reset") { tempo.reset(); bpm = nil }
            }.controlSize(.small)
            Text("Manual tap tempo. This does not analyze the audio.").font(.system(size:9)).foregroundStyle(BallUI.secondary)
        }
    }
}

struct QueuedVideoRow: View {
    var raw: String
    var remove: () -> Void
    @State private var title = "YouTube video"
    @State private var author = ""
    var body: some View {
        HStack(spacing:8) {
            Button {
                if let url = YouTubeLink.canonical(raw) { YouTubeLink.open(url) }
            } label: {
                HStack(spacing:8) {
                    AsyncImage(url:YouTubeLink.thumbnail(raw)) { image in image.resizable().scaledToFill() } placeholder: { Color.white.opacity(0.06) }
                        .frame(width:30,height:30).clipShape(RoundedRectangle(cornerRadius:5))
                    VStack(alignment:.leading,spacing:3) {
                        Text(title).lineLimit(2)
                        if !author.isEmpty { Text(author).font(.system(size:9)).foregroundStyle(BallUI.secondary).lineLimit(1) }
                    }.frame(maxWidth:.infinity,alignment:.leading)
                }
            }.buttonStyle(.plain).help("Open this queued video in Safari")
            IconButton(symbol:"xmark",label:"Remove queued video",size:18,action:remove)
        }.task(id:raw) {
            var parts = URLComponents(string:"https://www.youtube.com/oembed")!
            parts.queryItems = [URLQueryItem(name:"url",value:raw),URLQueryItem(name:"format",value:"json")]
            guard let url = parts.url else { return }
            var request = URLRequest(url:url); request.timeoutInterval = 5
            guard let (data,response) = try? await URLSession.shared.data(for:request), !Task.isCancelled, data.count < 256*1024,
                  (response as? HTTPURLResponse)?.statusCode == 200, let object = try? JSONSerialization.jsonObject(with:data) as? [String:Any] else { return }
            title = object["title"] as? String ?? "YouTube video"; author = object["author_name"] as? String ?? ""
        }
    }
}

struct AudioMotionPane: View {
    @ObservedObject var audio: SafariAudio
    @ObservedObject var preferences: Preferences
    var body: some View {
        VStack(spacing:8) {
            Toggle("Live Safari audio motion",isOn:$preferences.liveAudioMotion).toggleStyle(.checkbox)
            if audio.running {
                Text(String(format:"%.1f dBFS",audio.envelope.dbFS)).font(.system(size:22,weight:.semibold,design:.monospaced))
                HStack(spacing:20) {
                    reading("Bass",audio.envelope.bass)
                    reading("Mid",audio.envelope.mid)
                    reading("High",audio.envelope.high)
                }
                if let bpm = audio.envelope.estimatedBPM {
                    Text(String(format:"≈ %.0f BPM · measured attacks",bpm)).font(.system(size:9)).foregroundStyle(BallUI.secondary)
                }
            }
            Text(audio.status).font(.system(size:9)).foregroundStyle(BallUI.secondary).multilineTextAlignment(.center).lineLimit(3)
            HStack {
                Button("Capture access…",action:audio.requestAccess)
                Button("Retry",action:audio.start).disabled(!preferences.liveAudioMotion)
            }.controlSize(.small)
        }
    }
    private func reading(_ name: String,_ value: Float) -> some View {
        VStack(spacing:3) {
            Text(name).font(.system(size:9)).foregroundStyle(BallUI.secondary)
            Text(String(format:"%.3f",value)).font(.system(size:10,design:.monospaced))
        }
    }
}
