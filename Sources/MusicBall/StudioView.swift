// A Music Ball — Copyright (C) 2026 harmless-bot
// Licensed under GPL-3.0-or-later with NOTICE attribution (see LICENSE / NOTICE).

import AppKit
import SwiftUI
import ServiceManagement

struct StudioView: View {
    @ObservedObject var media: MediaSession
    @ObservedObject var preferences: Preferences
    var revealBall: () -> Void
    @State private var page = "Appearance"
    @State private var loginError: String?
    @Namespace private var navigation
    private var accent: Color { Color(nsColor:media.palette(for:preferences.paletteMode).accent.ns) }
    private var motion: Animation? { preferences.reducedMotion ? nil : .spring(response:0.38,dampingFraction:0.86) }

    var body: some View {
        HStack(spacing:0) {
            VStack(alignment:.leading,spacing:24) {
                VStack(alignment:.leading,spacing:5) {
                    Text("Music Ball").font(.system(size:23,weight:.semibold,design:.rounded))
                    Text("Make it feel like you.").font(.system(size:12)).foregroundStyle(BallUI.secondary)
                }
                VStack(spacing:6) {
                    navigationItem("Appearance",symbol:"circle.lefthalf.filled")
                    navigationItem("Motion",symbol:"water.waves")
                    navigationItem("Behavior",symbol:"slider.horizontal.3")
                    navigationItem("Bookmarks",symbol:"bookmark")
                }
                Spacer(minLength:12)
                VStack(spacing:12) {
                    OrbPreview(media:media,preferences:preferences)
                        .frame(width:112,height:112).allowsHitTesting(false).accessibilityHidden(true)
                        .padding(16)
                        .background(RadialGradient(colors:[accent.opacity(0.14),.clear],center:.center,startRadius:12,endRadius:82))
                    Text(media.track.available ? media.track.title : "Your music, in motion")
                        .font(.system(size:12,weight:.medium)).lineLimit(2).multilineTextAlignment(.center)
                    Text(media.track.available ? media.track.source : "Play a track in Safari")
                        .font(.system(size:10)).foregroundStyle(BallUI.secondary)
                }.frame(maxWidth:.infinity)
                Button(action:revealBall) {
                    Label("Back to ball",systemImage:"arrow.up.right")
                        .font(.system(size:12,weight:.medium)).frame(maxWidth:.infinity).padding(.vertical,10)
                        .background(.white.opacity(0.08),in:Capsule())
                }.buttonStyle(BallButtonStyle())
            }.padding(24).frame(width:220)
                .background(.white.opacity(0.025))
            Rectangle().fill(.white.opacity(0.07)).frame(width:1)
            VStack(alignment:.leading,spacing:20) {
                VStack(alignment:.leading,spacing:7) {
                    Text(page).font(.system(size:28,weight:.semibold,design:.rounded))
                    Text(subtitle).font(.system(size:12)).foregroundStyle(BallUI.secondary)
                }
                ScrollView {
                    VStack(alignment:.leading,spacing:22) {
                        switch page {
                        case "Appearance": appearance
                        case "Motion": movement
                        case "Behavior": behavior
                        default: bookmarks
                        }
                    }.padding(.bottom,12).padding(.trailing,4)
                }.id(page).transition(preferences.reducedMotion ? .opacity : .opacity.combined(with:.offset(y:8)))
            }.padding(28).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
        }
        .background {
            ZStack {
                BallUI.surface
                LinearGradient(colors:[accent.opacity(0.07),.clear],startPoint:.topLeading,endPoint:.bottomTrailing)
            }
        }
        .foregroundStyle(.white).preferredColorScheme(.dark)
        .font(.system(size:12)).tint(accent)
        .toggleStyle(StudioToggleStyle())
        .animation(motion,value:page)
        .animation(motion,value:preferences.style)
        .animation(motion,value:preferences.appearance.auraEnabled)
    }
    private var subtitle: String {
        switch page {
        case "Appearance": return "A small object. A little personality."
        case "Motion": return "Tune the way your music moves."
        case "Behavior": return "Settle into your desktop."
        default: return "The tracks and moments you kept."
        }
    }
    private func navigationItem(_ title: String, symbol: String) -> some View {
        Button { page = title } label: {
            HStack(spacing:10) {
                Image(systemName:symbol).frame(width:18)
                Text(title).font(.system(size:12,weight:page == title ? .semibold : .medium))
                Spacer()
            }.padding(.horizontal,12).padding(.vertical,11)
                .foregroundStyle(page == title ? .white : BallUI.secondary)
                .background {
                    if page == title {
                        RoundedRectangle(cornerRadius:12).fill(.white.opacity(0.09))
                            .matchedGeometryEffect(id:"selection",in:navigation)
                    }
                }.contentShape(RoundedRectangle(cornerRadius:12))
        }.buttonStyle(BallButtonStyle())
    }
    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment:.leading,spacing:14) {
            Text(title).font(.system(size:13,weight:.semibold))
            content()
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
    private var appearance: some View {
        Group {
            section("Surface") {
                HStack(spacing:6) {
                    ForEach(BallStyle.allCases,id:\.self) { style in
                        Button { preferences.style = style } label: {
                            VStack(spacing:9) {
                                Image(systemName:style == .liquid ? "water.waves" : style == .sphere ? "globe" : style == .elastic ? "circle.dotted" : "circle.fill")
                                    .font(.system(size:20,weight:.light))
                                Text(style.rawValue).font(.system(size:10,weight:.medium))
                            }.frame(maxWidth:.infinity).padding(.vertical,14)
                                .background(preferences.style == style ? accent.opacity(0.18) : .white.opacity(0.035),in:RoundedRectangle(cornerRadius:14))
                                .overlay(RoundedRectangle(cornerRadius:14).strokeBorder(preferences.style == style ? accent.opacity(0.7) : .white.opacity(0.07)))
                        }.buttonStyle(BallButtonStyle()).accessibilityValue(preferences.style == style ? "Selected" : "Not selected")
                    }
                }
                Text(preferences.style == .liquid ? "Flowing color, a soft silhouette, and a clear cover at the center." : "Your album artwork stays at the heart of the ball.")
                    .font(.system(size:11)).foregroundStyle(BallUI.secondary).fixedSize(horizontal:false,vertical:true)
            }
            if preferences.style == .liquid {
                section("Liquid color") {
                    Picker("Palette",selection:$preferences.appearance.liquidColors) {
                        ForEach(LiquidColors.allCases,id:\.self) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.segmented)
                    slider("Color strength",value:$preferences.appearance.liquidIntensity,range:0.35...1,valueText:"\(Int(preferences.appearance.liquidIntensity*100))%")
                    slider("Flow speed",value:$preferences.appearance.colorFlow,range:0.5...2.2,valueText:String(format:"%.1f×",preferences.appearance.colorFlow))
                }
            }
            section("Scale & light") {
                slider("Ball size",value:$preferences.diameter,range:40...180,valueText:"\(Int(preferences.diameter)) pt")
                if preferences.style != .sphere {
                    Toggle("Soft animated aura",isOn:$preferences.appearance.auraEnabled)
                    if preferences.appearance.auraEnabled {
                        slider("Aura strength",value:$preferences.appearance.auraStrength,range:0.15...0.8,valueText:"\(Int(preferences.appearance.auraStrength*100))%")
                    }
                }
                Picker("Player design",selection:$preferences.playerDesign) {
                    ForEach(PlayerDesign.allCases,id:\.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented)
                PlayerMediaOptions(preferences: preferences)
                if preferences.playerDesign != .island {
                    Text(preferences.playerDesign == .notch ? "Square artwork and a waveform scrubber." : "An overhanging disc with a progress ring.")
                        .font(.system(size:10)).foregroundStyle(BallUI.secondary).fixedSize(horizontal:false,vertical:true)
                }
                Picker("Player accent",selection:$preferences.paletteMode) {
                    ForEach(PaletteMode.allCases,id:\.self) { Text($0.rawValue).tag($0) }
                }
            }
            if preferences.style != .sphere {
                DisclosureGroup("Alternate artwork layouts") { ArtworkLayoutControl(media:media,preferences:preferences).padding(.top,12) }
            }
        }
    }
    private var movement: some View {
        Group {
            section("Rhythm") {
                Toggle("Animate while playing",isOn:$preferences.motion)
                Picker("Movement",selection:$preferences.motionPattern) { ForEach(BallMotion.allCases,id:\.self) { Text($0.rawValue).tag($0) } }
                slider("Motion speed",value:$preferences.speed,range:0.5...2,valueText:String(format:"%.1f×",preferences.speed))
                slider("Shape movement",value:$preferences.softness,range:0.02...0.10,valueText:"\(Int(preferences.softness*100))%")
                Toggle("Breathe while paused",isOn:$preferences.appearance.idleBreathing)
                Picker("Track transition",selection:$preferences.appearance.transition) { ForEach(ArtTransition.allCases,id:\.self) { Text($0.rawValue).tag($0) } }
            }
            section("Touch & physics") {
                Picker("Physics feel",selection:$preferences.interaction.feel) { ForEach(PhysicsFeel.allCases,id:\.self) { Text($0.rawValue).tag($0) } }
                Toggle("Release momentum",isOn:$preferences.momentum)
                Toggle("Bounce off screen edges",isOn:$preferences.interaction.bounce)
                Toggle("Gesture motion feedback",isOn:$preferences.appearance.gestureMotion)
                Toggle("Subtle cursor follow",isOn:$preferences.appearance.cursorFollow)
                Toggle("Trackpad haptics",isOn:$preferences.interaction.haptics)
            }
            if preferences.reducedMotion { Text("Motion is paused by your motion setting or macOS Reduce Motion.").foregroundStyle(BallUI.secondary) }
        }.toggleStyle(StudioToggleStyle()).controlSize(.small)
    }
    private var behavior: some View {
        Group {
            section("On your desktop") {
                Toggle("Keep player open", isOn: $preferences.pinned)
                    .help("Keep the player expanded when you click outside it")
                Toggle("Hide when no track is loaded",isOn:$preferences.hideWhenIdle)
                Toggle("Launch at login",isOn:Binding(get:{ SMAppService.mainApp.status == .enabled },set:{ enabled in
                    do { if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } }
                    catch { loginError = error.localizedDescription }
                }))
                if let loginError { Text(loginError).foregroundStyle(BallUI.secondary) }
            }
            section("Gestures") {
                Toggle("Shift-drag slingshot",isOn:$preferences.interaction.slingshot)
                Toggle("Fast swipe skips three tracks",isOn:$preferences.interaction.multiSkip)
                Text("Drag to move. Swipe with two fingers left or right to change tracks, or up and down for volume.")
                    .foregroundStyle(BallUI.secondary).fixedSize(horizontal:false,vertical:true)
            }
        }.toggleStyle(StudioToggleStyle()).controlSize(.small)
    }
    private func slider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, valueText: String) -> some View {
        VStack(spacing:8) {
            HStack {
                Text(title)
                Spacer()
                Text(valueText).monospacedDigit().foregroundStyle(BallUI.secondary)
                    .contentTransition(.numericText())
            }
            Slider(value:value,in:range).controlSize(.small).accessibilityLabel(title)
        }
    }
    private var bookmarks:some View {
        Group {
            if preferences.bookmarks.isEmpty {
                VStack(spacing:12) {
                    Image(systemName:"bookmark").font(.system(size:32,weight:.light)).foregroundStyle(BallUI.secondary)
                    Text("Keep a moment.").font(.system(size:18,weight:.semibold))
                    Text("Choose Save track and position in player options\nto keep a track and its current position.")
                        .font(.system(size:12)).foregroundStyle(BallUI.secondary).multilineTextAlignment(.center)
                }.frame(maxWidth:.infinity,maxHeight:.infinity)
            } else {
                ScrollView {
                    VStack(spacing:12) {
                        ForEach(preferences.bookmarks) { bookmark in
                            HStack(spacing:12) {
                                Button {
                                    if media.track.title == bookmark.title && media.track.artist == bookmark.artist { media.seek(bookmark.seconds) }
                                    else if let raw = bookmark.url {
                                        if let url = YouTubeLink.canonical(raw, at: bookmark.seconds) { YouTubeLink.open(url) }
                                        else if let url = YouTubeLink.safeWebURL(raw) { NSWorkspace.shared.open(url) }
                                    }
                                } label:{ Image(systemName:"play.fill").font(.system(size:12)).frame(width:32,height:32).background(Color.white.opacity(0.07),in:RoundedRectangle(cornerRadius:7)) }
                                .buttonStyle(.plain).disabled(bookmark.url == nil && (media.track.title != bookmark.title || media.track.artist != bookmark.artist))
                                .accessibilityLabel("Play \(bookmark.title) at \(formatTime(bookmark.seconds))")
                                VStack(alignment:.leading,spacing:5) {
                                    Text(bookmark.title).font(.system(size:12,weight:.medium)).lineLimit(1)
                                    Text(bookmark.artist + " · " + formatTime(bookmark.seconds)).font(.system(size:10)).foregroundStyle(BallUI.secondary)
                                }
                                Spacer()
                                IconButton(symbol:"trash",label:"Delete bookmark") { preferences.bookmarks.removeAll { $0.id == bookmark.id } }
                            }.padding(12).background(Color.white.opacity(0.025),in:RoundedRectangle(cornerRadius:8))
                        }
                    }
                }
            }
        }
    }
}

private struct StudioToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing:16) {
            configuration.label.accessibilityHidden(true)
            Spacer(minLength:12)
            Toggle(isOn:configuration.$isOn) { configuration.label }
                .labelsHidden().toggleStyle(.switch).controlSize(.small)
        }
    }
}
