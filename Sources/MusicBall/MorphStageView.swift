// A Music Ball — Copyright (C) 2026 harmless-bot
// Licensed under GPL-3.0-or-later with NOTICE attribution (see LICENSE / NOTICE).

import AppKit
import SwiftUI
import QuartzCore

extension NSScreen {
    var ballFrameRate: CAFrameRateRange {
        let displayRate = maximumFramesPerSecond > 0 ? maximumFramesPerSecond : 60
        let fps = Float(min(displayRate, ProcessInfo.processInfo.isLowPowerModeEnabled ? 30 : 120))
        return CAFrameRateRange(minimum: min(30, fps), maximum: fps, preferred: fps)
    }
}

/// A fixed transparent stage: the sphere itself widens into the player.
/// Neither the native window nor its origin changes during the transformation.
@MainActor final class MorphStageView: NSView {
    let orb = OrbView(frame: .zero)
    // Geometry proxy only. The native material owns the single visible surface.
    private let surface = CALayer()
    private let cardContainer = NSView()
    private let revealMask = CAShapeLayer()
    private let material = NSVisualEffectView()
    private let materialTint = CAGradientLayer()
    private let islandBackdrop = DockVideoSurface()
    private let cardShade = CAGradientLayer()
    /// Halo disc: a progress ring around the overhanging record.
    private let ringView = PassThroughView()
    private let haloTrack = CAShapeLayer()
    private let haloRing = CAShapeLayer()
    private var haloFraction = -1.0
    private var haloPlaying = false
    private let media: MediaSession
    private let preferences: Preferences
    private let volume: MacVolume
    private let audio: SafariAudio
    let presentation = PlayerPresentation()
    private var host: NSHostingView<PlayerView>?
    private var generation = 0
    private var playerHeight: CGFloat = PlayerMetrics.height
    var expandedHeight: CGFloat { playerHeight }
    var expandedWidth: CGFloat { PlayerMetrics.panelWidth(toolsOpen: presentation.pane != .none) }
    private var playerRect: CGRect {
        CGRect(x: playerCenter.x - expandedWidth / 2, y: playerCenter.y - playerHeight / 2, width: expandedWidth, height: playerHeight)
    }
    private var ballRect: CGRect { CGRect(x: center.x - diameter / 2, y: center.y - diameter / 2, width: diameter, height: diameter) }
    private var isHovered = false
    private var transitioning = false
    private var panelPresented = true
    private(set) var expanded = false
    var openStudio: (() -> Void)?
    var reveal: (() -> Void)?
    var onDrag: ((CGPoint, Bool) -> Void)?
    var onIslandDrag: ((CGPoint, Bool) -> Void)?
    var onMenu: (() -> NSMenu)?
    var onGeometryChange: (() -> Void)?
    var onPrepareExpand: (() -> Void)?
    private var center: CGPoint { CGPoint(x: bounds.midX, y: bounds.midY) }
    private var playerCenter: CGPoint {
        guard let window else { return center }
        let anchor = CGPoint(x:window.frame.minX+center.x,y:window.frame.minY+center.y)
        let screen = NSScreen.screens.first { $0.frame.contains(anchor) } ?? window.screen ?? NSScreen.main
        guard let screen else { return center }
        let safe = screen.visibleFrame.insetBy(dx:12,dy:12)
        let x = min(max(anchor.x,safe.minX+expandedWidth/2),safe.maxX-expandedWidth/2)
        let y = min(max(anchor.y,safe.minY+playerHeight/2),safe.maxY-playerHeight/2)
        return CGPoint(x:x-window.frame.minX,y:y-window.frame.minY)
    }
    private var diameter: CGFloat { CGFloat(min(180, max(40, preferences.diameter))) }

    init(frame: CGRect, media: MediaSession, preferences: Preferences, volume: MacVolume, audio: SafariAudio? = nil) {
        self.media = media; self.preferences = preferences; self.volume = volume; self.audio = audio ?? SafariAudio()
        super.init(frame: frame)
        wantsLayer = true
        material.material = .hudWindow; material.blendingMode = .behindWindow; material.state = .active
        material.appearance = NSAppearance(named:.darkAqua)
        material.wantsLayer = true; material.layer?.masksToBounds = true
        materialTint.startPoint = CGPoint(x:0,y:1); materialTint.endPoint = CGPoint(x:1,y:0)
        materialTint.autoresizingMask = [.layerWidthSizable,.layerHeightSizable]
        material.layer?.addSublayer(materialTint)
        material.layer?.cornerCurve = .continuous
        cardContainer.frame = bounds
        cardContainer.autoresizingMask = [.width, .height]
        cardContainer.wantsLayer = true
        addSubview(cardContainer)
        cardContainer.addSubview(material)
        revealMask.fillColor = NSColor.black.cgColor
        layer?.addSublayer(surface)
        surface.masksToBounds = true
        surface.cornerCurve = .continuous
        islandBackdrop.fill = true
        islandBackdrop.isHidden = true
        islandBackdrop.setAccessibilityElement(false)
        cardContainer.addSubview(islandBackdrop, positioned: .above, relativeTo: material)
        cardShade.startPoint = CGPoint(x: 0.35, y: 1)
        cardShade.endPoint = CGPoint(x: 0.7, y: 0)
        cardShade.colors = [NSColor.black.withAlphaComponent(0.43).cgColor, NSColor.black.withAlphaComponent(0.63).cgColor]
        cardShade.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        islandBackdrop.layer?.addSublayer(cardShade)
        presentation.visibilityChanged = { [weak self] visible in
            guard let self else { return }
            CATransaction.begin()
            CATransaction.setDisableActions(self.preferences.reducedMotion)
            CATransaction.setAnimationDuration(0.18)
            self.cardShade.opacity = visible ? 1 : 0
            CATransaction.commit()
        }
        addSubview(orb)
        ringView.wantsLayer = true; ringView.frame = bounds; ringView.autoresizingMask = [.width,.height]
        addSubview(ringView, positioned:.below, relativeTo:orb)
        for ring in [haloTrack,haloRing] {
            ring.fillColor = nil; ring.lineCap = .round; ring.opacity = 0
            ringView.layer?.addSublayer(ring)
        }
        haloTrack.strokeColor = NSColor(white:1,alpha:0.14).cgColor; haloTrack.lineWidth = 4
        haloRing.lineWidth = 4.5; haloRing.strokeEnd = 0
        haloRing.shadowOpacity = 0.9; haloRing.shadowRadius = 6; haloRing.shadowOffset = .zero
        orb.bind(media:media,preferences:preferences,volume:volume)
        orb.movementAnchor = { [weak self] in
            guard let self else { return NSEvent.mouseLocation }
            return self.window?.convertPoint(toScreen:self.center) ?? self.center
        }
        orb.onQuick = { [weak self] in self?.expand() }
        orb.onPinch = { [weak self] expanded in expanded ? self?.expand() : self?.collapse() }
        orb.onEscape = { [weak self] in self?.closeDrawerOrCollapse() }
        orb.onClick = { [weak self] in self?.media.togglePlay() }
        orb.onDoubleClick = { [weak self] in
            guard let self else { return }
            self.expanded ? self.collapse() : self.expand()
            if self.expanded { self.window?.makeKeyAndOrderFront(nil) }
        }
        orb.onDrag = { [weak self] p, finished in self?.onDrag?(p, finished) }
        orb.onScroll = { [weak self] delta in self?.volume.adjust(delta) }
        orb.onMenu = { [weak self] in self?.onMenu?() ?? NSMenu() }
        orb.onDrop = { [weak self] links in
            guard let self else { return }
            for url in links where !self.preferences.queuedLinks.contains(url.absoluteString) { self.preferences.queuedLinks.append(url.absoluteString) }
            self.preferences.queuedLinks = Array(self.preferences.queuedLinks.suffix(100))
            self.showPane(.queue)
        }
        positionCollapsed()
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    func showPane(_ pane: PlayerPane) {
        if !expanded { expand() }
        presentation.pane = pane
        resizePlayer(height:PlayerMetrics.height+presentation.extraHeight)
    }
    private func closeDrawerOrCollapse() {
        if expanded && presentation.pane != .none { presentation.pane = .none; resizePlayer(height:PlayerMetrics.height) }
        else { collapse() }
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        return containsVisible(local) ? super.hitTest(point) : nil
    }
    func containsVisible(_ point: CGPoint) -> Bool {
        if cardContainer.layer?.mask === revealMask, let path = (revealMask.presentation() ?? revealMask).path {
            return path.contains(point)
        }
        if transitioning, let visible = surface.presentation(), CGRect(x:visible.position.x-visible.bounds.width/2,y:visible.position.y-visible.bounds.height/2,width:visible.bounds.width,height:visible.bounds.height).contains(point) { return true }
        if expanded && PlayerMetrics.design == .halo {
            let slot = artworkSlot(playerCenter)
            if hypot(point.x-slot.x,point.y-slot.y) < PlayerMetrics.artwork/2+10 { return true }
        }
        if expanded { return CGRect(x: playerCenter.x - expandedWidth / 2, y: playerCenter.y - playerHeight / 2, width: expandedWidth, height: playerHeight).contains(point) }
        return hypot(point.x - center.x, point.y - center.y) < diameter / 2 + 3
    }
    func hover(_ inside: Bool) {
        guard inside != isHovered, !expanded else { return }
        isHovered = inside
        orb.hover(inside)
    }
    func followCursor(_ point: CGPoint, inside: Bool) { orb.followCursor(!expanded && inside ? point : nil) }

    func setPanelPresented(_ presented: Bool) {
        guard panelPresented != presented else { return }
        panelPresented = presented
        updateOrbPresentation()
        applyDesignSurface()
    }

    private func updateOrbPresentation() {
        orb.facePresented = panelPresented && (!expanded || transitioning || PlayerMetrics.design == .halo)
    }

    func refresh() {
        orb.update(media: media, preferences: preferences, usesBallAppearance: !expanded || preferences.playerDesign == .island)
        orb.toolTip = media.video.message ?? (media.track.available ? "\(media.track.title) · \(media.track.artist)\nClick: play/pause · Double-click: expand · Drag: move" : "Play a video in your browser · Double-click to expand")
        applyDesignSurface()
        if expanded && PlayerMetrics.design != preferences.playerDesign {
            PlayerMetrics.design = preferences.playerDesign
            presentation.setIslandOpen(PlayerMetrics.design == .island)
            playerHeight = PlayerMetrics.height + presentation.extraHeight
            orb.layer?.opacity = preferences.playerDesign == .notch ? 0 : 1
            relayoutExpanded()
        }
        syncHaloRing()
        if !expanded && !transitioning { positionCollapsed() }
    }

    private func positionCollapsed() {
        guard !expanded else { return }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        cardContainer.layer?.mask = nil
        revealMask.removeAllAnimations()
        revealMask.path = nil
        orb.layer?.opacity = 1
        surface.bounds = CGRect(x: 0, y: 0, width: diameter, height: diameter)
        surface.position = center; surface.cornerRadius = diameter / 2
        surface.opacity = 0
        material.frame = CGRect(x:center.x-diameter/2,y:center.y-diameter/2,width:diameter,height:diameter)
        material.layer?.cornerRadius = diameter/2; material.layer?.opacity = 0
        materialTint.frame = material.bounds
        orb.frame = CGRect(x: center.x - (diameter + 6) / 2, y: center.y - (diameter + 6) / 2, width: diameter + 6, height: diameter + 6)
        orb.layoutSubtreeIfNeeded()
        CATransaction.commit()
    }
    func expand() {
        guard !expanded else { return }
        onPrepareExpand?()
        generation += 1; let token = generation
        expanded = true; transitioning = true; isHovered = false
        orb.hover(false); orb.followCursor(nil); orb.clearTransitionHUD()
        PlayerMetrics.design = preferences.playerDesign
        refresh()
        // The notch draws its own square artwork; the round ball fades out as it lands.
        if preferences.playerDesign == .notch, let layer = orb.layer {
            let fade = CABasicAnimation(keyPath:"opacity"); fade.fromValue = 1; fade.toValue = 0
            fade.beginTime = CACurrentMediaTime()+(preferences.reducedMotion ? 0 : 0.28); fade.duration = 0.2; fade.fillMode = .backwards
            layer.opacity = 0; layer.add(fade,forKey:"notchHide")
        }
        material.isHidden = false
        presentation.pane = .none
        presentation.setIslandOpen(PlayerMetrics.design == .island)
        host?.removeFromSuperview(); host = nil
        let root = PlayerView(media: media, preferences: preferences, volume: volume, presentation:presentation,audio:audio,
                              onHeightChange:{ [weak self] height in self?.resizePlayer(height:height) },
                              openStudio: { [weak self] in self?.openStudio?() },
                              revealBall: { [weak self] in self?.reveal?() }, close: { [weak self] in self?.collapse() },
                              dragAnchor: { [weak self] in
                                  guard let self else { return NSEvent.mouseLocation }
                                  return self.window?.convertPoint(toScreen:self.playerCenter) ?? self.playerCenter
                              }, moveIsland: { [weak self] point,finished in self?.onIslandDrag?(point,finished) })
        let view = NSHostingView(rootView: root); view.wantsLayer = true
        playerHeight = PlayerMetrics.height
        view.frame = CGRect(x: playerCenter.x - expandedWidth / 2, y: playerCenter.y - playerHeight / 2, width: expandedWidth, height: playerHeight)
        view.layer?.opacity = 0
        cardContainer.addSubview(view); host = view
        let duration = preferences.reducedMotion ? 0.12 : 0.48
        if PlayerMetrics.design == .island {
            revealIsland(open: true, duration: duration)
        } else {
            morphSurface(size: CGSize(width: expandedWidth, height: playerHeight), corner: PlayerMetrics.corner, duration: duration, position:playerCenter)
            fadeSurface(to: 1, duration: duration * 0.45)
            moveArtwork(to: artworkSlot(playerCenter), side: PlayerMetrics.artwork, duration: duration)
        }
        if let layer = view.layer {
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 0; fade.toValue = 1; fade.duration = preferences.reducedMotion ? 0.12 : 0.22
            fade.beginTime = CACurrentMediaTime() + (preferences.reducedMotion ? 0 : 0.16)
            fade.fillMode = .backwards
            layer.opacity = 1; layer.add(fade, forKey: "controls")
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+duration) { [weak self] in
            guard let self, self.generation == token else { return }
            self.transitioning = false
            self.updateOrbPresentation()
            self.onGeometryChange?()
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+(preferences.reducedMotion ? 0 : 0.3)) { [weak self] in self?.syncHaloRing(force:true) }
        onGeometryChange?()
    }
    func collapse() {
        guard expanded else { return }
        generation += 1; let token = generation
        expanded = false; transitioning = true
        orb.update(media: media, preferences: preferences)
        updateOrbPresentation()
        presentation.setIslandOpen(false)
        syncHaloRing()
        if PlayerMetrics.design != .island, let layer = orb.layer, layer.opacity < 1 {
            let fade = CABasicAnimation(keyPath:"opacity"); fade.fromValue = 0; fade.toValue = 1; fade.duration = 0.25
            layer.opacity = 1; layer.add(fade,forKey:"notchHide")
        }
        let duration = preferences.reducedMotion ? 0.12 : 0.42
        if let layer = host?.layer {
            let fade = CABasicAnimation(keyPath: "opacity"); fade.fromValue = layer.presentation()?.opacity ?? 1; fade.toValue = 0; fade.duration = 0.16
            layer.opacity = 0; layer.add(fade, forKey: "controls")
        }
        if PlayerMetrics.design == .island {
            revealIsland(open: false, duration: duration)
        } else {
            morphSurface(size: CGSize(width: diameter, height: diameter), corner: diameter / 2, duration: duration, position:center)
            fadeSurface(to: 0, duration: duration)
            moveArtwork(to: center, side: diameter + 6, duration: duration)
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+duration) { [weak self] in
            guard let self, self.generation == token else { return }
            self.host?.removeFromSuperview(); self.host = nil; self.material.isHidden = true; self.transitioning = false; self.refresh(); self.onGeometryChange?()
        }
        onGeometryChange?()
    }
    private func resizePlayer(height: CGFloat) {
        guard expanded else { return }
        playerHeight = min(PlayerMetrics.height+180,max(PlayerMetrics.height,height))
        host?.frame = CGRect(x:playerCenter.x-expandedWidth/2,y:playerCenter.y-playerHeight/2,width:expandedWidth,height:playerHeight)
        if PlayerMetrics.design == .island {
            revealIsland(open: true, duration: preferences.reducedMotion ? 0 : 0.26)
        } else {
            morphSurface(size:CGSize(width:expandedWidth,height:playerHeight),corner:min(PlayerMetrics.corner,playerHeight/2),duration:preferences.reducedMotion ? 0 : 0.32,position:playerCenter)
            moveArtwork(to:artworkSlot(playerCenter),side:PlayerMetrics.artwork,duration:preferences.reducedMotion ? 0 : 0.32)
        }
        onGeometryChange?()
    }
    /// The photo and controls sit at their final coordinates. Only the silhouette grows.
    private func revealIsland(open: Bool, duration: Double) {
        let circle = Self.outline(ballRect, radius: diameter / 2)
        let card = Self.outline(playerRect, radius: PlayerMetrics.corner)
        let start = cardContainer.layer?.mask === revealMask ? ((revealMask.presentation() ?? revealMask).path ?? circle) : circle
        let end = open ? card : circle
        let previousOpacity = (orb.layer?.presentation() ?? orb.layer)?.opacity ?? 1
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        // Union also covers a user's large ball or an anchor close to a screen edge.
        material.frame = playerRect.union(ballRect)
        material.layer?.cornerRadius = 0
        material.layer?.opacity = 1
        materialTint.frame = material.bounds
        islandBackdrop.frame = playerRect
        cardShade.frame = islandBackdrop.bounds
        cardContainer.layer?.mask = revealMask
        revealMask.frame = cardContainer.bounds
        revealMask.path = end
        orb.frame = ballRect.insetBy(dx: -3, dy: -3)
        orb.layer?.opacity = open ? 0 : 1
        CATransaction.commit()
        revealMask.removeAnimation(forKey: "outline")
        orb.layer?.removeAnimation(forKey: "islandFace")
        guard duration > 0 else { return }
        if !preferences.reducedMotion {
            let reveal = CABasicAnimation(keyPath: "path")
            reveal.fromValue = start
            reveal.toValue = end
            reveal.duration = duration
            reveal.preferredFrameRateRange = window?.screen?.ballFrameRate ?? .default
            reveal.timingFunction = open ? CAMediaTimingFunction(controlPoints: 0.28, 0.82, 0.22, 1)
                                         : CAMediaTimingFunction(controlPoints: 0.32, 0.05, 0.26, 1)
            revealMask.add(reveal, forKey: "outline")
        }
        let face = CABasicAnimation(keyPath: "opacity")
        face.fromValue = previousOpacity
        face.toValue = open ? 0 : 1
        face.beginTime = CACurrentMediaTime() + (open ? 0 : duration * 0.45)
        face.fillMode = .backwards
        face.duration = duration * (open ? 0.45 : 0.55)
        orb.layer?.add(face, forKey: "islandFace")
    }

    /// Both ends use the same four curves, including when the initial shape is a circle.
    private static func outline(_ rect: CGRect, radius: CGFloat) -> CGPath {
        let r = min(radius, min(rect.width, rect.height) / 2), k = r * 0.55228475
        let x = rect.minX, y = rect.minY, X = rect.maxX, Y = rect.maxY
        let path = CGMutablePath()
        path.move(to: CGPoint(x: x+r, y: y))
        path.addLine(to: CGPoint(x: X-r, y: y))
        path.addCurve(to: CGPoint(x: X, y: y+r), control1: CGPoint(x: X-r+k, y: y), control2: CGPoint(x: X, y: y+r-k))
        path.addLine(to: CGPoint(x: X, y: Y-r))
        path.addCurve(to: CGPoint(x: X-r, y: Y), control1: CGPoint(x: X, y: Y-r+k), control2: CGPoint(x: X-r+k, y: Y))
        path.addLine(to: CGPoint(x: x+r, y: Y))
        path.addCurve(to: CGPoint(x: x, y: Y-r), control1: CGPoint(x: x+r-k, y: Y), control2: CGPoint(x: x, y: Y-r+k))
        path.addLine(to: CGPoint(x: x, y: y+r))
        path.addCurve(to: CGPoint(x: x+r, y: y), control1: CGPoint(x: x, y: y+r-k), control2: CGPoint(x: x+r-k, y: y))
        path.closeSubpath()
        return path
    }

    var islandRevealAnimation: CABasicAnimation? { revealMask.animation(forKey: "outline") as? CABasicAnimation }

    private func morphSurface(size: CGSize, corner: CGFloat, duration: Double, position: CGPoint? = nil) {
        let previous = surface.presentation() ?? surface
        let bounds = previous.bounds, radius = previous.cornerRadius, origin = previous.position
        // AppKit view-backed layers use a different anchor point from CALayer.
        // Capture and animate their own coordinates, never copy proxy positions.
        let materialPrevious = material.layer?.presentation() ?? material.layer
        let materialBounds = materialPrevious?.bounds ?? material.bounds
        let materialPosition = materialPrevious?.position ?? .zero
        let materialRadius = materialPrevious?.cornerRadius ?? 0
        CATransaction.begin(); CATransaction.setDisableActions(true)
        surface.bounds = CGRect(origin: .zero, size: size); surface.cornerRadius = corner
        if let position { surface.position = position }
        material.frame = CGRect(x:surface.position.x-size.width/2,y:surface.position.y-size.height/2,width:size.width,height:size.height)
        material.layer?.cornerRadius = corner
        materialTint.frame = material.bounds
        CATransaction.commit()
        for (key, from, to) in [("bounds", NSValue(rect: bounds), NSValue(rect: surface.bounds)),
                               ("cornerRadius", NSNumber(value: Double(radius)), NSNumber(value: Double(corner))),
                               ("position", NSValue(point:origin),NSValue(point:surface.position))] {
            let animation: CABasicAnimation
            if preferences.reducedMotion { animation = CABasicAnimation(keyPath:key) }
            else {
                let spring = CASpringAnimation(keyPath:key)
                spring.mass = 1; spring.stiffness = 210; spring.damping = 27
                animation = spring
            }
            animation.fromValue = from; animation.toValue = to; animation.duration = duration
            animation.timingFunction = CAMediaTimingFunction(name:.linear)
            animation.preferredFrameRateRange = window?.screen?.ballFrameRate ?? .default
            surface.add(animation, forKey: key)
            if let backing = material.layer, let native = animation.copy() as? CABasicAnimation {
                switch key {
                case "bounds": native.fromValue = NSValue(rect:materialBounds); native.toValue = NSValue(rect:backing.bounds)
                case "position": native.fromValue = NSValue(point:materialPosition); native.toValue = NSValue(point:backing.position)
                default: native.fromValue = materialRadius; native.toValue = backing.cornerRadius
                }
                backing.add(native,forKey:key)
            }
        }
    }
    /// Where the artwork lands when open. Halo disc: the record hangs over the capsule's left edge.
    private func artworkSlot(_ center: CGPoint) -> CGPoint {
        if PlayerMetrics.design == .halo {
            return CGPoint(x:center.x-expandedWidth/2+22,y:center.y+playerHeight/2-PlayerMetrics.height/2)
        }
        return CGPoint(x:center.x-expandedWidth/2+PlayerMetrics.inset+PlayerMetrics.artwork/2,y:center.y+playerHeight/2-PlayerMetrics.inset-PlayerMetrics.artwork/2)
    }
    /// Progress ring around the halo disc: real elapsed time, running linearly while playing.
    private func syncHaloRing(force: Bool = false) {
        let show = expanded && PlayerMetrics.design == .halo
        guard show else {
            if haloTrack.opacity != 0 {
                haloTrack.opacity = 0
                haloRing.opacity = 0
                haloRing.removeAnimation(forKey: "progress")
                haloFraction = -1
            }
            return
        }
        let slot = artworkSlot(playerCenter), radius = PlayerMetrics.artwork/2+9
        CATransaction.begin(); CATransaction.setDisableActions(true)
        let path = CGMutablePath(); path.addArc(center:slot,radius:radius,startAngle:.pi/2,endAngle:.pi/2-2 * .pi,clockwise:true)
        for ring in [haloTrack,haloRing] { ring.frame = ringView.bounds; ring.path = path }
        let accent = media.palette(for:preferences.paletteMode).lights[0].ns
        haloRing.strokeColor = accent.cgColor; haloRing.shadowColor = accent.cgColor
        CATransaction.commit()
        CATransaction.begin(); CATransaction.setAnimationDuration(0.35)
        haloTrack.opacity = 1; haloRing.opacity = 1
        CATransaction.commit()
        let track = media.track, duration = max(0,track.duration)
        let fraction = duration > 0 ? min(1,max(0,track.position/duration)) : 0
        guard force || abs(fraction-haloFraction) > 0.01 || track.playing != haloPlaying else { return }
        haloFraction = fraction; haloPlaying = track.playing
        haloRing.removeAnimation(forKey:"progress")
        CATransaction.begin(); CATransaction.setDisableActions(true); haloRing.strokeEnd = fraction; CATransaction.commit()
        guard track.playing, duration > 0, fraction < 1, !preferences.reducedMotion else { return }
        let fill = CABasicAnimation(keyPath:"strokeEnd"); fill.fromValue = fraction; fill.toValue = 1
        fill.duration = duration*(1-fraction); fill.timingFunction = CAMediaTimingFunction(name:.linear)
        haloRing.add(fill,forKey:"progress")
    }
    private func applyDesignSurface() {
        let island = preferences.playerDesign == .island
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let showBackdrop = panelPresented && island && (expanded || transitioning)
        islandBackdrop.isHidden = !showBackdrop
        islandBackdrop.placeholder = media.cardBackdrop ?? media.artwork
        islandBackdrop.connect(to: showBackdrop && preferences.appearance.videoIslandBackground ? media.video.frames : nil)
        if island {
            materialTint.colors = [NSColor(white: 0.07, alpha: 1).cgColor, NSColor.black.cgColor]
            material.layer?.borderWidth = 0
        } else {
            let halo = preferences.playerDesign == .halo
            materialTint.colors = [NSColor.black.cgColor, NSColor.black.cgColor]
            material.layer?.borderWidth = halo ? 1 : 1.6
            material.layer?.borderColor = halo ? NSColor(white: 1, alpha: 0.09).cgColor
                : media.palette(for: preferences.paletteMode).lights[0].ns.withAlphaComponent(0.75).cgColor
        }
        CATransaction.commit()
    }
    private func fadeSurface(to opacity: Float, duration: Double) {
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = surface.presentation()?.opacity ?? surface.opacity
        fade.toValue = opacity; fade.duration = duration
        fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        CATransaction.begin(); CATransaction.setDisableActions(true)
        surface.opacity = opacity
        material.layer?.opacity = opacity
        CATransaction.commit()
        surface.add(fade, forKey: "surfaceVisibility")
        if let backing = material.layer, let native = fade.copy() as? CABasicAnimation {
            native.fromValue = backing.presentation()?.opacity ?? (opacity == 1 ? 0 : 1)
            backing.add(native,forKey:"surfaceVisibility")
        }
    }
    var hasAlignedSurfaceAnimation: Bool {
        guard let backing = material.layer,
              let animation = backing.animation(forKey:"position") as? CABasicAnimation,
              let target = animation.toValue as? NSValue else { return false }
        return target.pointValue == backing.position && material.frame == surface.frame
            && surface.backgroundColor == nil && surface.borderWidth == 0
    }
    var hasOpacityCompletionAnimation: Bool { surface.animation(forKey:"completion") != nil }

    private func islandSpring(keyPath: String) -> CABasicAnimation {
        if preferences.reducedMotion { return CABasicAnimation(keyPath:keyPath) }
        let spring = CASpringAnimation(keyPath:keyPath)
        spring.mass = 1; spring.stiffness = 210; spring.damping = 27
        return spring
    }
    /// Rebase the open island after moving its window without collapsing it.
    func relayoutExpanded() {
        guard expanded else { return }
        generation += 1; transitioning = false
        updateOrbPresentation()
        for node in [surface,material.layer,orb.layer,host?.layer].compactMap({ $0 }) { node.removeAllAnimations() }
        let position = playerCenter
        CATransaction.begin(); CATransaction.setDisableActions(true)
        host?.frame = CGRect(x:position.x-expandedWidth/2,y:position.y-playerHeight/2,width:expandedWidth,height:playerHeight)
        host?.layer?.opacity = 1
        if PlayerMetrics.design == .island {
            revealIsland(open: true, duration: 0)
        } else {
            cardContainer.layer?.mask = nil
            morphSurface(size:CGSize(width:expandedWidth,height:playerHeight),corner:min(PlayerMetrics.corner,playerHeight/2),duration:0,position:position)
            moveArtwork(to:artworkSlot(position),side:PlayerMetrics.artwork,duration:0)
        }
        material.layer?.opacity = 1; surface.opacity = 1
        CATransaction.commit()
        syncHaloRing(force:true)
        onGeometryChange?()
    }

    private func moveArtwork(to point: CGPoint, side: CGFloat, duration: Double) {
        let previous = orb.layer?.presentation()
        let from = previous?.position ?? orb.layer?.position ?? orb.frame.origin
        let shownScale = (previous?.value(forKeyPath: "transform.scale") as? NSNumber)?.doubleValue ?? 1
        let fromSide = (previous?.bounds.width ?? orb.frame.width) * CGFloat(shownScale)
        CATransaction.begin(); CATransaction.setDisableActions(true)
        orb.frame = CGRect(x: point.x - side / 2, y: point.y - side / 2, width: side, height: side)
        orb.layoutSubtreeIfNeeded()
        CATransaction.commit()
        let move = islandSpring(keyPath:"position"); move.fromValue = NSValue(point: from); move.toValue = NSValue(point: orb.layer?.position ?? point)
        move.duration = duration; move.timingFunction = CAMediaTimingFunction(name:.linear)
        orb.layer?.add(move, forKey: "artworkTravel")
        let scale = islandSpring(keyPath:"transform.scale"); scale.fromValue = fromSide / side; scale.toValue = 1
        scale.duration = duration; scale.timingFunction = move.timingFunction
        orb.layer?.add(scale, forKey: "artworkScale")
    }
}

/// A layer host that never takes clicks.
final class PassThroughView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
