// A Music Ball — Copyright (C) 2026 harmless-bot
// Licensed under GPL-3.0-or-later with NOTICE attribution (see LICENSE / NOTICE).

import AppKit
import SwiftUI

struct PlayerMetrics {
    /// Set by the stage before opening, so geometry follows the chosen design.
    @MainActor static var design = PlayerDesign.island
    @MainActor static var width: CGFloat { design == .halo ? 400 : design == .notch ? 344 : 224 }
    @MainActor static var height: CGFloat { design == .notch ? 172 : design == .halo ? 124 : 78 }
    @MainActor static var artwork: CGFloat { design == .halo ? 124 : 40 }
    static let islandVideo = CGSize(width: 40, height: 24)
    static let islandMargin: CGFloat = 12
    @MainActor static func panelWidth(toolsOpen: Bool) -> CGFloat { design == .island && toolsOpen ? 320 : width }
    static let inset: CGFloat = 16
    @MainActor static var corner: CGFloat { design == .halo ? 40 : design == .island ? 22 : 26 }
}

enum BallUI {
    static let surface = Color(red: 0.055, green: 0.061, blue: 0.067)
    static let secondary = Color(white: 0.74)
    static let line = Color.white.opacity(0.10)
}

struct IconButton: View {
    let symbol: String
    let label: String
    var selected = false
    var size: CGFloat = 24
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var hovered = false
    @FocusState private var focused: Bool
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 13, weight: .medium))
                .foregroundStyle(selected || hovered ? Color.white : BallUI.secondary)
                .frame(width: size, height: size).contentShape(Rectangle())
                .background(Color.white.opacity(selected ? 0.16 : hovered ? 0.12 : 0),in:Circle())
                .scaleEffect(hovered && !reduced ? 1.08 : 1)
                .animation(reduced ? nil : .spring(response:0.28,dampingFraction:0.76),value:hovered)
                .overlay(Circle().strokeBorder(Color.white.opacity(focused ? 0.8 : 0),lineWidth:1))
        }.buttonStyle(BallButtonStyle()).focused($focused).help(label).accessibilityLabel(label).onHover { hovered = $0 }
    }
}
struct BallButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduced
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed && !reduced ? 0.9 : 1)
            .opacity(configuration.isPressed && reduced ? 0.65 : 1)
            .animation(reduced ? nil : .spring(response:0.22,dampingFraction:0.7),value:configuration.isPressed)
    }
}

struct PlayerView: View {
    @ObservedObject var media: MediaSession
    @ObservedObject var preferences: Preferences
    @ObservedObject var volume: MacVolume
    @ObservedObject var presentation: PlayerPresentation
    let audio: SafariAudio
    var onHeightChange: (CGFloat) -> Void
    var openStudio: () -> Void
    var revealBall: () -> Void
    var close: () -> Void
    var dragAnchor: () -> CGPoint
    var moveIsland: (CGPoint, Bool) -> Void
    var body: some View {
        VStack(spacing:0) {
            if preferences.playerDesign == .notch {
                NotchPlayer(media:media,preferences:preferences,volume:volume,presentation:presentation,close:close,dragAnchor:dragAnchor,moveIsland:moveIsland)
            } else if preferences.playerDesign == .halo {
                HaloPlayer(media:media,preferences:preferences,presentation:presentation,openStudio:openStudio,close:close,dragAnchor:dragAnchor,moveIsland:moveIsland)
            } else {
                DynamicIslandPlayer(media: media, preferences: preferences, volume: volume, presentation: presentation,
                                   openStudio: openStudio, revealBall: revealBall, close: close, dragAnchor: dragAnchor, moveIsland: moveIsland)
            }
            if presentation.pane != .none {
                PlayerDrawer(presentation:presentation,media:media,preferences:preferences,volume:volume,audio:audio)
                    .tint(preferences.playerDesign == .island ? Color.white : nil)
                    .frame(height:presentation.extraHeight)
                    .transition(preferences.reducedMotion ? .opacity : .opacity.combined(with:.offset(y:8)))
            }
        }.frame(width:PlayerMetrics.panelWidth(toolsOpen: presentation.pane != .none),height:PlayerMetrics.height+presentation.extraHeight)
            .clipped()
            .animation(preferences.reducedMotion ? nil : .spring(response:0.38,dampingFraction:0.88),value:presentation.pane)
            .onChange(of:presentation.pane) { _, pane in
                onHeightChange(PlayerMetrics.height+presentation.extraHeight)
                if pane == .lyrics { media.loadLyrics() }
                if pane == .queue { media.refreshSafari() }
            }
    }
}

/// Halo disc: the ball becomes a spinning record hanging over the capsule's left edge; a
/// progress ring circles it. The capsule carries title, three controls, time and open-tab.
struct HaloPlayer: View {
    @ObservedObject var media: MediaSession
    @ObservedObject var preferences: Preferences
    @ObservedObject var presentation: PlayerPresentation
    var openStudio: () -> Void
    var close: () -> Void
    var dragAnchor: () -> CGPoint
    var moveIsland: (CGPoint, Bool) -> Void
    private var accent: Color { Color(nsColor: media.palette(for: preferences.paletteMode).lights[0].ns) }
    private var reduced: Bool { preferences.reducedMotion }
    var body: some View {
        HStack(spacing:0) {
            Color.clear.frame(width:104)
            VStack(alignment:.leading,spacing:0) {
                VStack(alignment:.leading,spacing:2) {
                    TitleMarquee(title:media.track.title,motion:!reduced).frame(height:18)
                        .id(media.track.title)
                        .transition(reduced ? .opacity : .asymmetric(insertion:.move(edge:.trailing).combined(with:.opacity),removal:.move(edge:.leading).combined(with:.opacity)))
                    Text(media.notice ?? media.error ?? media.track.artist).font(.system(size:11.5,weight:.medium))
                        .foregroundStyle(accent).lineLimit(1).contentTransition(.opacity)
                }.frame(maxWidth:.infinity,alignment:.leading).clipped()
                    .padding(.trailing,30)
                    .animation(reduced ? nil : .spring(response:0.45,dampingFraction:0.8),value:media.track.title)
                    .overlay(IslandDragHandle(anchor:dragAnchor,move:moveIsland))
                Spacer(minLength:4)
                // Draggable seek bar: click or drag anywhere on it to jump in the video.
                HStack(spacing:7) {
                    TimelineView(.periodic(from:.now,by:1)) { _ in
                        Text(formatTime(media.track.position)).font(.system(size:9.5,weight:.semibold)).monospacedDigit()
                            .foregroundStyle(Color(white:0.72)).frame(width:30,alignment:.leading)
                    }
                    SeekBar(media:media,color:media.palette(for:preferences.paletteMode).lights[0].ns).frame(height:12)
                    TimelineView(.periodic(from:.now,by:1)) { _ in
                        Text("-"+formatTime(max(0,media.track.duration-media.track.position))).font(.system(size:9.5,weight:.semibold)).monospacedDigit()
                            .foregroundStyle(Color(white:0.72)).frame(width:34,alignment:.trailing)
                    }
                }.opacity(media.track.available ? 1 : 0.4)
                HStack(spacing:2) {
                    HaloButton(symbol:"backward.end.fill",label:"Previous track",size:15,action:media.previous)
                    HaloButton(symbol:media.track.playing ? "pause.fill" : "play.fill",label:media.track.playing ? "Pause" : "Play",size:20,action:media.togglePlay)
                        .keyboardShortcut(.space,modifiers:[])
                    HaloButton(symbol:"forward.end.fill",label:"Next track",size:15,action:media.next)
                    HaloButton(symbol:"gobackward.10",label:"Back 10 seconds",size:13) { media.seek(media.track.position-10) }
                    HaloButton(symbol:"goforward.10",label:"Forward 10 seconds",size:13) { media.seek(media.track.position+10) }
                    Spacer(minLength:4)
                    Menu {
                        Button("Lyrics") { presentation.pane = presentation.pane == .lyrics ? .none : .lyrics }
                        Button("Queue and YouTube playlist") { presentation.pane = .queue }
                        Button("Save track and position") { media.bookmark(preferences) }
                        Menu("Sleep timer") {
                            ForEach([5,10,15,30,45,60],id:\.self) { n in Button("\(n) minutes") { media.setSleep(minutes:n) } }
                            Button("Cancel timer") { media.setSleep(minutes:0) }
                        }
                        Button(preferences.pinned ? "Unpin player" : "Keep player open") { preferences.pinned.toggle() }
                        Divider()
                        Button("Ball settings…",action:openStudio)
                        Button("Collapse to ball",action:close)
                    } label: {
                        Image(systemName:"ellipsis").font(.system(size:12,weight:.semibold)).foregroundStyle(Color(white:0.72)).frame(width:24,height:30)
                    }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("More")
                    Button(action:media.openSource) {
                        Image(systemName:media.canReturn ? "arrow.uturn.backward" : "arrow.up.right").font(.system(size:12,weight:.bold)).foregroundStyle(.white)
                            .contentTransition(.symbolEffect(.replace))
                            .frame(width:30,height:30).background(Circle().fill(Color.white.opacity(0.1))).contentShape(Circle())
                    }.buttonStyle(BallButtonStyle()).disabled(media.track.bundle.isEmpty)
                        .help(media.canReturn ? "Back to where you were" : media.track.bundle == "com.apple.Safari" ? "Open the playing YouTube tab" : "Open the playing app")
                        .accessibilityLabel("Open the playing tab or app")
                }.disabled(!media.canControlPlayback)
            }.padding(.top,14).padding(.bottom,6).padding(.trailing,16)
        }
        .frame(width:PlayerMetrics.width,height:PlayerMetrics.height)
        .foregroundStyle(.white).preferredColorScheme(.dark)
        .onExitCommand { if presentation.pane != .none { presentation.pane = .none } else { close() } }
    }
}
struct HaloButton: View {
    let symbol: String, label: String, size: CGFloat, action: () -> Void
    @State private var hovered = false
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body: some View {
        Button(action:action) {
            Image(systemName:symbol).font(.system(size:size,weight:.bold)).foregroundStyle(.white)
                .contentTransition(.symbolEffect(.replace.downUp))
                .frame(width:38,height:34)
                .background(Capsule().fill(Color.white.opacity(hovered ? 0.1 : 0)))
                .scaleEffect(hovered && !reduced ? 1.08 : 1)
                .contentShape(Capsule())
        }.buttonStyle(BallButtonStyle()).help(label).accessibilityLabel(label).onHover { hovered = $0 }
            .animation(reduced ? nil : .spring(response:0.25,dampingFraction:0.7),value:hovered)
    }
}

/// Notch design: black, coloured outline, square artwork with glow and a waveform scrubber.
struct NotchPlayer: View {
    @ObservedObject var media: MediaSession
    @ObservedObject var preferences: Preferences
    @ObservedObject var volume: MacVolume
    @ObservedObject var presentation: PlayerPresentation
    var close: () -> Void
    var dragAnchor: () -> CGPoint
    var moveIsland: (CGPoint, Bool) -> Void
    @State private var saves = 0
    @State private var showVolume = false
    private var lights: [Color] { media.palette(for: preferences.paletteMode).lights.map { Color(nsColor:$0.ns) } }
    private var reduced: Bool { preferences.reducedMotion }
    var body: some View {
        VStack(spacing:0) {
            HStack(spacing:8) {
                Spacer(minLength:0)
                circleButton(media.canReturn ? "arrow.uturn.backward" : "arrow.up.forward.app",media.canReturn ? "Back to where you were" : "Open the playing tab or app") { media.openSource() }.disabled(media.track.bundle.isEmpty)
                circleButton("chevron.down","Collapse to ball",double:true,action:close)
            }.frame(height:26)
            HStack(spacing:12) {
                artwork
                VStack(alignment:.leading,spacing:2) {
                    TitleMarquee(title:media.track.title,motion:!reduced).frame(height:18)
                        .id(media.track.title)
                        .transition(reduced ? .opacity : .asymmetric(insertion:.move(edge:.bottom).combined(with:.opacity),removal:.move(edge:.top).combined(with:.opacity)))
                    Text(media.notice ?? media.error ?? media.track.artist).font(.system(size:12.5,weight:.medium))
                        .foregroundStyle(lights[0]).lineLimit(1).contentTransition(.opacity)
                }.frame(maxWidth:.infinity,alignment:.leading).clipped()
                    .animation(reduced ? nil : .spring(response:0.42,dampingFraction:0.82),value:media.track.title)
                    .overlay(IslandDragHandle(anchor:dragAnchor,move:moveIsland))
                NotchBars(playing:media.track.playing,color:lights[0],reduced:reduced)
            }.padding(.top,2)
            HStack(spacing:8) {
                TimelineView(.periodic(from:.now,by:1)) { _ in
                    Text(formatTime(media.track.position)).font(.system(size:10.5,weight:.semibold,design:.rounded)).monospacedDigit().foregroundStyle(lights[0])
                }
                WaveScrubber(media:media,colors:lights,reduced:reduced).frame(height:22)
                Text(formatTime(media.track.duration)).font(.system(size:10.5,weight:.semibold,design:.rounded)).monospacedDigit().foregroundStyle(lights[0])
            }.padding(.top,10).opacity(media.track.available ? 1 : 0.4)
            HStack(spacing:0) {
                Button { media.bookmark(preferences); saves += 1 } label: {
                    Image(systemName:saves > 0 ? "star.fill" : "star").font(.system(size:17,weight:.medium))
                        .foregroundStyle(saves > 0 ? lights[0] : Color.white.opacity(0.85))
                        .symbolEffect(.bounce,value:saves).frame(width:36,height:34).contentShape(Rectangle())
                }.buttonStyle(BallButtonStyle()).help("Save this moment").onChange(of:media.track.key) { _,_ in saves = 0 }
                Spacer(minLength:0)
                transport("backward.fill","Previous track",22,media.previous)
                Spacer(minLength:0)
                Button(action:media.togglePlay) {
                    Image(systemName:media.track.playing ? "pause.fill" : "play.fill").contentTransition(.symbolEffect(.replace.downUp))
                        .font(.system(size:30,weight:.bold)).foregroundStyle(.white).frame(width:48,height:40).contentShape(Rectangle())
                }.buttonStyle(BallButtonStyle()).keyboardShortcut(.space,modifiers:[]).accessibilityLabel(media.track.playing ? "Pause" : "Play")
                Spacer(minLength:0)
                transport("forward.fill","Next track",22,media.next)
                Spacer(minLength:0)
                Button { showVolume.toggle() } label: {
                    Image(systemName:volume.level == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill").font(.system(size:16,weight:.medium))
                        .foregroundStyle(.white.opacity(0.85)).frame(width:36,height:34).contentShape(Rectangle())
                }.buttonStyle(BallButtonStyle()).help("Output volume")
                    .popover(isPresented:$showVolume,arrowEdge:.bottom) {
                        HStack(spacing:10) {
                            Slider(value:Binding(get:{ volume.level },set:volume.set),in:0...1).controlSize(.small).tint(lights[0]).disabled(!volume.writable)
                            Text("\(Int((volume.level*100).rounded()))%").font(.system(size:10,design:.monospaced)).frame(width:32)
                        }.padding(12).frame(width:190).preferredColorScheme(.dark)
                    }
            }.padding(.top,4).disabled(!media.canControlPlayback)
        }
        .padding(.horizontal,18).padding(.top,10).padding(.bottom,10)
        .frame(width:PlayerMetrics.width,height:PlayerMetrics.height)
        .foregroundStyle(.white).preferredColorScheme(.dark)
        .onExitCommand { if presentation.pane != .none { presentation.pane = .none } else { close() } }
    }
    @ViewBuilder private var artwork: some View {
        if media.usesVideoFace {
            DockVideoPicture(frames: media.video.frames, fill: true, placeholder: media.artwork)
                .frame(width: 56, height: 56).clipShape(RoundedRectangle(cornerRadius: 11))
                .allowsHitTesting(false)
        } else { coverArtwork }
    }
    private var coverArtwork: some View {
        ZStack {
            RoundedRectangle(cornerRadius:12,style:.continuous).fill(lights[0].opacity(0.55)).blur(radius:8)
            if let art = media.artwork {
                Image(nsImage:NSImage(cgImage:art,size:NSSize(width:art.width,height:art.height))).resizable().scaledToFill()
                    .frame(width:52,height:52).clipShape(RoundedRectangle(cornerRadius:11,style:.continuous))
                    .id(media.track.key).transition(.opacity.combined(with:.scale(scale:0.9)))
            } else {
                RoundedRectangle(cornerRadius:11,style:.continuous).fill(Color.white.opacity(0.08)).frame(width:52,height:52)
                    .overlay(Image(systemName:"music.note").foregroundStyle(BallUI.secondary))
            }
            RoundedRectangle(cornerRadius:12,style:.continuous).strokeBorder(lights[0],lineWidth:2).frame(width:56,height:56)
        }.frame(width:56,height:56)
            .animation(reduced ? nil : .easeInOut(duration:0.5),value:media.track.key)
    }
    private func transport(_ symbol: String, _ label: String, _ size: CGFloat, _ action: @escaping () -> Void) -> some View {
        Button(action:action) {
            Image(systemName:symbol).font(.system(size:size,weight:.bold)).foregroundStyle(.white.opacity(0.92)).frame(width:44,height:34).contentShape(Rectangle())
        }.buttonStyle(BallButtonStyle()).help(label).accessibilityLabel(label)
    }
    private func circleButton(_ symbol: String, _ label: String, double: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action:action) {
            Group {
                if double { VStack(spacing:-5) { Image(systemName:symbol); Image(systemName:symbol) } }
                else { Image(systemName:symbol) }
            }.font(.system(size:10,weight:.heavy)).foregroundStyle(.white.opacity(0.85))
                .frame(width:26,height:26).background(Circle().fill(Color.white.opacity(0.13))).contentShape(Circle())
        }.buttonStyle(BallButtonStyle()).help(label).accessibilityLabel(label)
    }
}

/// Five bars on the right of the notch, dancing while playing.
struct NotchBars: View {
    let playing: Bool, color: Color, reduced: Bool
    var body: some View {
        HStack(alignment:.center,spacing:2.5) {
            ForEach(0..<5,id:\.self) { index in Bar(index:index,active:playing && !reduced,color:color) }
        }.frame(width:28,height:26).accessibilityHidden(true)
    }
    private struct Bar: View {
        let index: Int, active: Bool, color: Color
        @State private var up = false
        var body: some View {
            Capsule().fill(color).frame(width:3,height:active ? (up ? [24,16,26,12,18][index] : [8,22,10,20,6][index]) : [10,14,12,8,6][index])
                .animation(active ? .easeInOut(duration:[0.38,0.29,0.44,0.33,0.4][index]).repeatForever(autoreverses:true) : .easeOut(duration:0.25),value:up)
                .onAppear { up = active }
                .onChange(of:active) { _, value in up = value }
        }
    }
}

/// Waveform scrubber: bars shaped per track (deterministic, not audio data), coloured where played,
/// a white playhead, and a ripple around the head while playing. Click or drag to seek.
struct WaveScrubber: View {
    @ObservedObject var media: MediaSession
    let colors: [Color]
    let reduced: Bool
    @State private var dragFraction: Double?
    private static let count = 46
    private var shape: [Double] {
        var seed = UInt64(truncatingIfNeeded:media.track.key.hashValue) | 1
        return (0..<Self.count).map { index in
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            let noise = Double((seed >> 33) % 1000)/1000
            let envelope = 0.45+0.55*sin(Double(index)/Double(Self.count)*Double.pi)
            return max(0.18,min(1,envelope*(0.45+0.55*noise)))
        }
    }
    var body: some View {
        GeometryReader { geometry in
            TimelineView(.animation(minimumInterval:1.0/30,paused:reduced || !media.track.playing)) { context in
                let duration = max(1,media.track.duration)
                let fraction = dragFraction ?? min(1,max(0,media.track.position/duration))
                let time = context.date.timeIntervalSinceReferenceDate
                Canvas { canvas, size in
                    let bars = shape, step = size.width/CGFloat(Self.count), head = CGFloat(fraction)*size.width
                    for (index,height) in bars.enumerated() {
                        let x = CGFloat(index)*step+step/2
                        let played = x <= head
                        let distance = abs(x-head)/size.width
                        let wobble = media.track.playing && !reduced ? 0.22*max(0,1-distance*6)*sin(time*9+Double(index)) : 0
                        let h = played ? size.height*CGFloat(min(1,height+wobble)) : max(3,size.height*0.18)
                        let rect = CGRect(x:x-1.25,y:(size.height-h)/2,width:2.5,height:h)
                        let tint = colors[index%colors.count]
                        canvas.fill(Path(roundedRect:rect,cornerRadius:1.25),with:.color(played ? tint : Color.white.opacity(0.28)))
                    }
                    canvas.fill(Path(roundedRect:CGRect(x:head-1.25,y:-1,width:2.5,height:size.height+2),cornerRadius:1.25),with:.color(.white))
                }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance:0)
                .onChanged { value in
                    guard media.track.duration > 0 else { return }
                    dragFraction = min(1,max(0,Double(value.location.x/max(1,geometry.size.width))))
                }
                .onEnded { value in
                    defer { dragFraction = nil }
                    guard media.track.duration > 0 else { return }
                    let fraction = min(1,max(0,Double(value.location.x/max(1,geometry.size.width))))
                    media.seek(fraction*media.track.duration)
                })
        }
        .accessibilityElement().accessibilityLabel("Track position").accessibilityValue(formatTime(media.track.position))
    }
}

struct SeekBar: NSViewRepresentable {
    @ObservedObject var media: MediaSession
    let color: NSColor
    var onEditingChanged: ((Bool) -> Void)?
    func makeNSView(context: Context) -> SeekControl { SeekControl(frame: .zero) }
    func updateNSView(_ view: SeekControl, context: Context) {
        view.onSeek = media.seek
        view.onEditingChanged = onEditingChanged
        view.lyricAt = { time in media.lyrics.last(where: { $0.time <= time })?.text }
        view.update(position: media.track.position, duration: media.track.duration, playing: media.track.playing, color: color)
    }
}

@MainActor final class SeekControl: NSView {
    private let track = CAShapeLayer(), fill = CAShapeLayer()
    private let focusOutline = CAShapeLayer()
    private var duration = 0.0
    private var seeking = false
    private var fraction = 0.0
    var onSeek: ((Double) -> Void)?
    var onEditingChanged: ((Bool) -> Void)?
    var lyricAt: ((Double) -> String?)?
    private var tracking: NSTrackingArea?
    override init(frame: CGRect) {
        super.init(frame: frame); wantsLayer = true
        for l in [track,fill] { l.fillColor = nil; l.lineWidth = 3; l.lineCap = .round; layer?.addSublayer(l) }
        track.strokeColor = NSColor(white: 1, alpha: 0.12).cgColor
        focusOutline.fillColor = nil; focusOutline.strokeColor = NSColor.white.withAlphaComponent(0.8).cgColor
        focusOutline.lineWidth = 1; focusOutline.opacity = 0; layer?.addSublayer(focusOutline)
        setAccessibilityElement(true); setAccessibilityRole(.slider); setAccessibilityLabel("Track position")
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        if accepted { focusOutline.opacity = NSApp.currentEvent?.type == .keyDown ? 1 : 0 }
        return accepted
    }
    override func resignFirstResponder() -> Bool { focusOutline.opacity = 0; return super.resignFirstResponder() }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect:bounds,options:[.mouseMoved,.mouseEnteredAndExited,.activeAlways,.inVisibleRect],owner:self,userInfo:nil)
        addTrackingArea(area); tracking = area
    }
    override func layout() {
        super.layout()
        let p = CGMutablePath(); p.move(to: CGPoint(x: 1, y: bounds.midY)); p.addLine(to: CGPoint(x: bounds.width - 1, y: bounds.midY))
        CATransaction.begin(); CATransaction.setDisableActions(true)
        track.frame = bounds; fill.frame = bounds; track.path = p; fill.path = p
        focusOutline.frame = bounds
        focusOutline.path = CGPath(roundedRect:bounds.insetBy(dx:0.5,dy:0.5),cornerWidth:4,cornerHeight:4,transform:nil)
        CATransaction.commit()
    }
    func update(position: Double, duration: Double, playing: Bool, color: NSColor) {
        guard !seeking else { return }
        self.duration = duration; fraction = duration > 0 ? min(1, max(0, position / duration)) : 0
        let shown = fill.presentation()?.strokeEnd ?? fill.strokeEnd
        toolTip = "\(formatTime(position)) / \(formatTime(duration)) · Drag to seek"
        setAccessibilityValue(formatTime(position))
        if abs(Double(shown) - fraction) < 0.005 && (fill.animation(forKey: "playback") != nil) == playing && fill.strokeColor === color.cgColor { return }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        fill.strokeColor = color.cgColor
        fill.removeAnimation(forKey: "playback"); fill.strokeEnd = fraction
        CATransaction.commit()
        if playing, duration > position {
            let animation = CABasicAnimation(keyPath: "strokeEnd"); animation.fromValue = fraction; animation.toValue = 1
            animation.duration = duration - position; animation.timingFunction = CAMediaTimingFunction(name: .linear)
            fill.add(animation, forKey: "playback")
        }
    }
    override func mouseEntered(with event: NSEvent) { emphasize(true) }
    override func mouseExited(with event: NSEvent) { if !seeking { emphasize(false) } }
    private func emphasize(_ on: Bool) {
        CATransaction.begin(); CATransaction.setAnimationDuration(0.18)
        track.lineWidth = on ? 6 : 3; fill.lineWidth = on ? 6 : 3
        fill.shadowColor = fill.strokeColor; fill.shadowRadius = on ? 5 : 2; fill.shadowOpacity = on ? 0.9 : 0.5; fill.shadowOffset = .zero
        CATransaction.commit()
    }
    override func mouseDown(with event: NSEvent) {
        guard duration > 0 else { return }
        window?.makeFirstResponder(self)
        seeking = true
        onEditingChanged?(true)
        emphasize(true)
        move(event)
    }
    override func mouseDragged(with event: NSEvent) {
        guard seeking else { return }
        move(event)
    }
    override func mouseUp(with event: NSEvent) {
        guard seeking else { return }
        move(event)
        seeking = false
        emphasize(bounds.contains(convert(event.locationInWindow, from: nil)))
        onSeek?(duration * fraction)
        onEditingChanged?(false)
    }
    override func mouseMoved(with event: NSEvent) {
        let point = convert(event.locationInWindow,from:nil)
        let time = duration*min(1,max(0,Double(point.x/max(1,bounds.width))))
        toolTip = formatTime(time)+(lyricAt?(time).map { " · \($0)" } ?? "")+" · Drag to seek"
    }
    override func keyDown(with event: NSEvent) {
        focusOutline.opacity = 1
        let step = event.modifierFlags.contains(.option) ? 1.0 : 5.0
        switch event.keyCode {
        case 123: onSeek?(max(0,duration*fraction-step))
        case 124: onSeek?(min(duration,duration*fraction+step))
        case 115: onSeek?(0)
        case 119: onSeek?(duration)
        default: super.keyDown(with:event)
        }
    }
    private func move(_ event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        fraction = min(1, max(0, Double(p.x / max(1, bounds.width))))
        CATransaction.begin(); CATransaction.setDisableActions(true)
        fill.removeAnimation(forKey: "playback"); fill.strokeEnd = fraction
        CATransaction.commit()
    }
    override func accessibilityPerformIncrement() -> Bool { onSeek?(min(duration, duration * fraction + 10)); return true }
    override func accessibilityPerformDecrement() -> Bool { onSeek?(max(0, duration * fraction - 10)); return true }
}
