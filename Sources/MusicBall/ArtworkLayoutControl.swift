// A Music Ball — Copyright (C) 2026 harmless-bot
// Licensed under GPL-3.0-or-later with NOTICE attribution (see LICENSE / NOTICE).

import AppKit
import SwiftUI

/// Static native previews reuse the live cover renderer and decoded artwork.
/// They have no timers or continuous animation, even while settings are open.
struct ArtworkLayoutControl: View {
    @ObservedObject var media: MediaSession
    @ObservedObject var preferences: Preferences
    var body: some View {
        VStack(alignment:.leading,spacing:6) {
            Text("Artwork layout").font(.system(size:10,weight:.semibold))
            HStack(spacing:4) {
                ForEach(ArtworkLayout.allCases,id:\.self) { layout in
                    Button {
                        preferences.appearance.artworkLayout = layout
                    } label: {
                        VStack(spacing:3) {
                            ArtworkThumbnail(image:media.artwork,palette:media.albumPalette,appearance:preferences.appearance,style:preferences.style,layout:layout)
                                .frame(width:36,height:36).allowsHitTesting(false)
                            Text(layout.shortName).font(.system(size:8,weight:.medium))
                        }.frame(maxWidth:.infinity).padding(.vertical,4)
                            .background(Color.white.opacity(preferences.appearance.artworkLayout == layout ? 0.12 : 0.025),in:RoundedRectangle(cornerRadius:6))
                            .overlay(RoundedRectangle(cornerRadius:6).strokeBorder(Color.white.opacity(preferences.appearance.artworkLayout == layout ? 0.65 : 0.08),lineWidth:1))
                            .contentShape(Rectangle())
                    }.buttonStyle(BallButtonStyle())
                        .accessibilityLabel(layout.rawValue)
                        .accessibilityValue(preferences.appearance.artworkLayout == layout ? "Selected" : "Not selected")
                        .accessibilityHint(layout.detail)
                        .help(layout.detail)
                }
            }
            Text(preferences.appearance.artworkLayout.detail)
                .font(.system(size:9)).foregroundStyle(BallUI.secondary).fixedSize(horizontal:false,vertical:true)
        }
    }
}

private struct ArtworkThumbnail: NSViewRepresentable {
    let image: CGImage?
    let palette: AlbumPalette
    let appearance: AppearanceSettings
    let style: BallStyle
    let layout: ArtworkLayout
    func makeNSView(context: Context) -> ArtworkThumbnailView { ArtworkThumbnailView() }
    func updateNSView(_ view: ArtworkThumbnailView, context: Context) {
        var settings = appearance; settings.artworkLayout = layout; settings.auraEnabled = false
        view.renderer.configure(appearance:settings,feel:.snappy,reduced:true)
        view.renderer.adopt(image,palette:palette)
        view.renderer.sample(phase:0,style:style == .sphere ? .cover : style,softness:0)
    }
}

private final class ArtworkThumbnailView: NSView {
    let renderer = CoverBallRenderer(compactArtwork:false)
    override init(frame frameRect: NSRect) {
        super.init(frame:frameRect)
        wantsLayer = true; layer = CALayer(); layer?.addSublayer(renderer.layer)
        setAccessibilityElement(false)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func layout() {
        super.layout()
        renderer.layout(in:bounds,scale:window?.backingScaleFactor ?? 2)
    }
}
