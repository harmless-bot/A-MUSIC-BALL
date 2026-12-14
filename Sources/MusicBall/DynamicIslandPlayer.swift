// A Music Ball — Copyright (C) 2026 harmless-bot
// Licensed under GPL-3.0-or-later with NOTICE attribution (see LICENSE / NOTICE).

import SwiftUI

struct PlayerMediaOptions: View {
    @ObservedObject var preferences: Preferences

    var body: some View {
        if preferences.playerDesign == .island {
            Toggle("Live video background", isOn: $preferences.appearance.videoIslandBackground)
                .help("Fill the island with video and show the album cover beside the controls")
        }
        Toggle("Static album cover on ball", isOn: $preferences.appearance.staticBallArtwork)
            .help("Show the current cover on the collapsed ball while playback continues")
    }
}

struct DynamicIslandPlayer: View {
    @ObservedObject var media: MediaSession
    @ObservedObject var preferences: Preferences
    @ObservedObject var volume: MacVolume
    @ObservedObject var presentation: PlayerPresentation
    var openStudio: () -> Void
    var revealBall: () -> Void
    var close: () -> Void
    var dragAnchor: () -> CGPoint
    var moveIsland: (CGPoint, Bool) -> Void
    @State private var showVolume = false

    private var options: some View {
        Menu {
            Toggle("Keep player open", isOn: $preferences.pinned)
            PlayerMediaOptions(preferences: preferences)
            Button("Open playing tab or app", action: media.revealPlayingSource)
                .disabled(!media.track.available)
            Button("Ball settings…", action:openStudio)
            Button("Lyrics") { presentation.pane = .lyrics }
            Button("Queue and YouTube playlist") { presentation.pane = .queue }
            Menu("Tools") {
                Button("Practice and bookmarks") { presentation.pane = .practice }
                Button("Saved moments") { presentation.pane = .bookmarks }
                Button("View artwork") { presentation.pane = .artwork }
                Button("Timestamped notes") { presentation.pane = .notes }
                Button("Recent tracks") { presentation.pane = .history }
                Button("Phone handoff") { presentation.pane = .handoff }
                Button("Tap tempo") { presentation.pane = .tempo }
                Button("Safari audio motion") { presentation.pane = .audio }
                Button("Listening totals") { presentation.pane = .listening }
            }
            Button("Save track and position") { media.bookmark(preferences) }
            Button("Start a YouTube Mix",action:media.openMix).disabled(!media.track.available)
            Divider()
            Button("Copy track link") { media.copyLink(atCurrentTime: false) }
            Button("Copy link at current time") { media.copyLink(atCurrentTime: true) }
            Menu("Sleep timer") {
                ForEach([5,10,15,25,30,45,60], id: \.self) { n in Button("\(n) minutes") { media.setSleep(minutes: n) } }
                Button("Cancel timer") { media.setSleep(minutes: 0) }
            }
            Divider()
            Button("Collapse to ball", action: close)
            Button("Return ball to screen edge", action: revealBall)
            Button("Sound output settings") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Sound-Settings.extension")!) }
            Button("Reconnect playback", action: media.reconnect)
            if let note = media.notice ?? media.error { Divider(); Text(note) }
        } label: {
            Image(systemName: "ellipsis").font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white).frame(width: 22, height: 24)
        }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("Options").accessibilityLabel("Player options")
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 7) {
                preview
                VStack(alignment: .leading, spacing: 0) {
                    Text(media.track.title).font(.system(size: 11.5, weight: .semibold))
                        .lineLimit(1).truncationMode(.tail).help(media.track.title)
                    Text(media.notice ?? media.error ?? media.track.artist)
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.86)).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(IslandDragHandle(anchor: dragAnchor, move: moveIsland))
                HStack(spacing: 0) {
                    control("arrow.up.forward.app", "Open playing tab or app", size: 12, action: media.revealPlayingSource)
                        .disabled(!media.track.available)
                    control("chevron.down", "Collapse to ball", size: 11, action: close)
                }
            }
            .frame(height: PlayerMetrics.islandVideo.height)
            .padding(.top, 8)

            HStack(spacing: 5) {
                timeLabel(remaining: false)
                SeekBar(media: media, color: .white) { presentation.holdControls(.seek, $0) }
                    .frame(maxWidth: .infinity).frame(height: 14)
                timeLabel(remaining: true)
            }
            .padding(.top, 2)

            HStack(spacing: 0) {
                control(volume.level == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill", "Output volume", size: 12) {
                    showVolume.toggle()
                }
                .popover(isPresented: $showVolume, arrowEdge: .bottom) {
                    HStack(spacing: 8) {
                        Slider(value: Binding(get: { volume.level }, set: volume.set), in: 0...1)
                            .controlSize(.small).disabled(!volume.writable).accessibilityLabel("Mac output volume")
                        Text(volume.level.formatted(.percent.precision(.fractionLength(0))))
                            .font(.system(size: 10)).monospacedDigit().frame(width: 30)
                    }.padding(10).frame(width: 172)
                }
                Spacer(minLength: 2)
                HStack(spacing: 3) {
                    control("gobackward.10", "Back 10 seconds", size: 12) { media.seek(media.track.position - 10) }
                    control("backward.fill", "Previous track", size: 14, action: media.previous)
                    control(media.track.playing ? "pause.fill" : "play.fill", media.track.playing ? "Pause" : "Play", size: 17, action: media.togglePlay)
                        .keyboardShortcut(.space, modifiers: [])
                    control("forward.fill", "Next track", size: 14, action: media.next)
                    control("goforward.10", "Forward 10 seconds", size: 12) { media.seek(media.track.position + 10) }
                }
                .disabled(!media.canControlPlayback)
                Spacer(minLength: 2)
                options
            }
            .frame(height: 24).padding(.top, 1)
            Spacer(minLength: 0)
        }
        .opacity(presentation.controlsVisible ? 1 : 0)
        .animation(preferences.reducedMotion ? nil : .easeInOut(duration: 0.18), value: presentation.controlsVisible)
        .allowsHitTesting(presentation.controlsVisible)
        .accessibilityHidden(!presentation.controlsVisible)
        .padding(.horizontal, PlayerMetrics.islandMargin)
        .frame(maxWidth: .infinity).frame(height: PlayerMetrics.height)
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .onHover { presentation.holdControls(.hover, $0) }
        .onChange(of: showVolume) { _, open in presentation.holdControls(.volume, open) }
        .onExitCommand {
            if presentation.pane == .none { close() } else { presentation.pane = .none }
        }
    }

    private var preview: some View {
        let showsCover = preferences.appearance.videoIslandBackground
        return DockVideoPicture(frames: showsCover ? nil : media.video.frames, placeholder: media.displayArtwork,
                                active: presentation.controlsVisible)
            .frame(width: PlayerMetrics.islandVideo.width, height: PlayerMetrics.islandVideo.height)
            .background(.black, in: RoundedRectangle(cornerRadius: 5))
            .clipShape(RoundedRectangle(cornerRadius: 5))
            .contentShape(Rectangle())
            .gesture(TapGesture(count: 2).exclusively(before: TapGesture()).onEnded { action in
                switch action {
                case .first: close()
                case .second: media.togglePlay()
                }
            })
            .accessibilityElement().accessibilityLabel(showsCover ? "Album cover" : "Video preview").accessibilityAddTraits(.isButton)
            .accessibilityAction { media.togglePlay() }
            .help("Click to play or pause · Double-click to collapse")
    }

    private func timeLabel(remaining: Bool) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let position = media.track.position
            let value = remaining ? "−" + formatTime(max(0, media.track.duration - position)) : formatTime(position)
            let sleep = remaining ? media.sleepUntil : nil
            Text(sleep.map { formatTime($0.timeIntervalSince(context.date)) } ?? value)
                .font(.system(size: 8.5, weight: .semibold)).monospacedDigit()
                .foregroundStyle(.white.opacity(0.9))
                .help(sleep == nil ? (remaining ? "Time remaining" : "Elapsed time") : "Sleep timer remaining")
        }
        .fixedSize()
    }

    private func control(_ symbol: String, _ label: String, size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .frame(width: 22, height: 24).contentShape(Rectangle())
        }
        .buttonStyle(BallButtonStyle()).accessibilityLabel(label).help(label)
    }
}
