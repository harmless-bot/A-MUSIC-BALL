// A Music Ball — Copyright (C) 2026 harmless-bot
// Licensed under GPL-3.0-or-later with NOTICE attribution (see LICENSE / NOTICE).

import AppKit
import SceneKit
import QuartzCore
import SwiftUI
import Metal

/// The album is a texture on a lit, deforming 3D mesh. No decorative overlays.
final class BallScene {
    let scene = SCNScene()
    let camera = SCNNode()
    let hoverNode = SCNNode()
    let floatNode = SCNNode()
    let body = SCNNode()
    let spinner = SCNNode()
    let sphere = SCNNode()
    private let fillLight = SCNNode()
    private var running = false
    private var speed = 1.0
    private var softness = 0.06
    private var texture: CGImage?

    init() {
        scene.background.contents = NSColor.clear
        camera.camera = SCNCamera()
        camera.camera?.usesOrthographicProjection = true
        camera.camera?.orthographicScale = 1.17
        camera.camera?.zNear = 0.1; camera.camera?.zFar = 20
        camera.camera?.wantsHDR = false
        camera.camera?.wantsExposureAdaptation = false
        camera.position = SCNVector3(0, 0, 4)
        scene.rootNode.addChildNode(camera)
        scene.rootNode.addChildNode(hoverNode)
        hoverNode.addChildNode(floatNode); floatNode.addChildNode(body)
        body.addChildNode(spinner); spinner.addChildNode(sphere)
        hoverNode.eulerAngles = SCNVector3(0.13, 0, -0.05)
        let mesh = Self.coverSphere()
        sphere.geometry = mesh
        let material = SCNMaterial()
        material.lightingModel = .lambert
        material.roughness.contents = 0.65
        material.metalness.contents = 0.0
        material.diffuse.contents = NSColor(white: 0.40, alpha: 1)
        material.diffuse.wrapS = .repeat
        material.diffuse.wrapT = .clamp
        material.emission.intensity = 0.25
        mesh.materials = [material]
        light(type: .ambient, position: SCNVector3Zero, intensity: 650)
        light(type: .omni, position: SCNVector3(-2.5, 3, 4), intensity: 700)
        fillLight.light = SCNLight(); fillLight.light?.type = .omni; fillLight.light?.intensity = 250
        fillLight.position = SCNVector3(3, -1.5, 2.5)
        scene.rootNode.addChildNode(fillLight)
    }
    private static func coverSphere() -> SCNGeometry {
        let sphere = SCNSphere(radius: 1); sphere.segmentCount = 64
        guard let vertices = sphere.sources(for: .vertex).first,
              let uv = sphere.sources(for: .texcoord).first else { return sphere }
        // SCNSphere's raw vertices are a unit-diameter mesh; its radius lives in
        // the parametric geometry. Preserve that size when replacing its UVs.
        let positions: [SCNVector3] = vertices.data.withUnsafeBytes { bytes in
            (0..<vertices.vectorCount).map { index in
                let offset = vertices.dataOffset + index*vertices.dataStride
                let x = bytes.loadUnaligned(fromByteOffset: offset, as: Float.self)
                let y = bytes.loadUnaligned(fromByteOffset: offset+vertices.bytesPerComponent, as: Float.self)
                let z = bytes.loadUnaligned(fromByteOffset: offset+2*vertices.bytesPerComponent, as: Float.self)
                return SCNVector3(x*2, y*2, z*2)
            }
        }
        // Each hemisphere carries a complete cover. Preserve longitude seams
        // while projecting its vertical axis to avoid twisting at the poles.
        let coordinates: [CGPoint] = uv.data.withUnsafeBytes { bytes in
            positions.enumerated().map { index, position in
                let u = bytes.loadUnaligned(fromByteOffset: uv.dataOffset + index*uv.dataStride, as: Float.self)
                return CGPoint(x: CGFloat(u)*2-0.5, y: 0.5-CGFloat(position.y)*0.5)
            }
        }
        let sources = sphere.sources.filter { $0.semantic != .texcoord && $0.semantic != .vertex }
            + [SCNGeometrySource(vertices: positions), SCNGeometrySource(textureCoordinates: coordinates)]
        return SCNGeometry(sources: sources, elements: sphere.elements)
    }
    private func light(type: SCNLight.LightType, position: SCNVector3, intensity: CGFloat) {
        let node = SCNNode(); node.light = SCNLight(); node.light?.type = type
        node.light?.intensity = intensity; node.light?.color = NSColor.white
        node.position = position; scene.rootNode.addChildNode(node)
    }
    func adopt(_ image: CGImage?, palette: AlbumPalette) {
        if texture !== image {
            texture = image
            let content: Any = image.map { original in
                let side = min(original.width, original.height)
                let square = original.cropping(to: CGRect(x: (original.width-side)/2, y: (original.height-side)/2, width: side, height: side)) ?? original
                return NSImage(cgImage: square, size: NSSize(width: square.width, height: square.height))
            } ?? palette.accent.ns
            sphere.geometry?.firstMaterial?.diffuse.contents = content
            sphere.geometry?.firstMaterial?.emission.contents = content
        }
        fillLight.light?.color = palette.accent.ns.blended(withFraction: 0.82, of: .white) ?? .white
    }
    func animate(_ active: Bool, speed: Double, softness: Double) {
        guard running != active || self.speed != speed || self.softness != softness else { return }
        self.speed = speed; self.softness = softness
        if running { freeze() }
        running = active
        guard active else { return }
        // Keep the cover on the front hemisphere. Full yaw exposed the texture
        // seam and made every album look split in half.
        let rotation = CAKeyframeAnimation(keyPath: "eulerAngles")
        rotation.values = [SCNVector3(0,0,0), SCNVector3(0.10,0.22,0.035),
                           SCNVector3(-0.06,0,-0.035), SCNVector3(0.08,-0.22,0.025),
                           SCNVector3(0,0,0)].map { NSValue(scnVector3: $0) }
        rotation.keyTimes = [0,0.25,0.5,0.75,1]
        rotation.calculationMode = .cubic
        rotation.duration = 6 / max(0.5, speed)
        loop(rotation, on: spinner, key: "roll")
        let deform = CAKeyframeAnimation(keyPath: "scale")
        let a = Float(softness * 0.3)
        deform.values = [SCNVector3(1,1,1), SCNVector3(1-a,1+a,1), SCNVector3(1+a*0.65,1-a*0.65,1), SCNVector3(1,1,1)].map { NSValue(scnVector3: $0) }
        deform.keyTimes = [0,0.3,0.7,1]; deform.calculationMode = .cubic
        deform.duration = 3.4
        loop(deform, on: body, key: "deform")
        let bob = CABasicAnimation(keyPath: "position.y")
        bob.fromValue = -0.045; bob.toValue = 0.045; bob.duration = 1.9
        bob.autoreverses = true; bob.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        loop(bob, on: floatNode, key: "float")
    }
    private func loop(_ animation: CAAnimation, on node: SCNNode, key: String) {
        animation.repeatCount = .infinity
        let native = SCNAnimation(caAnimation: animation)
        native.usesSceneTimeBase = false
        native.blendInDuration = 0.25
        node.addAnimation(native, forKey: key)
    }
    private func freeze() {
        let orientation = spinner.presentation.orientation
        spinner.removeAllAnimations(); spinner.orientation = orientation
        body.removeAllAnimations(); body.scale = SCNVector3(1,1,1)
        floatNode.removeAllAnimations(); floatNode.position = SCNVector3Zero
    }
    func hover(_ inside: Bool, reduced: Bool) {
        guard !reduced else { return }
        SCNTransaction.begin(); SCNTransaction.animationDuration = 0.22
        let s: Float = inside ? 1.065 : 1
        hoverNode.scale = SCNVector3(s,s,s)
        SCNTransaction.commit()
    }
    func drag(velocity: CGVector, reduced: Bool) {
        guard !reduced else { return }
        SCNTransaction.begin(); SCNTransaction.animationDuration = 0.10
        hoverNode.eulerAngles = SCNVector3(Float(max(-0.18,min(0.18,velocity.dy*0.00015))), 0,
                                         Float(max(-0.12,min(0.12,-velocity.dx*0.00012))))
        hoverNode.scale = SCNVector3(0.985,1.015,1)
        SCNTransaction.commit()
    }
    func release(velocity: CGVector, reduced: Bool) {
        guard !reduced else { return }
        SCNTransaction.begin(); SCNTransaction.animationDuration = 0.65
        hoverNode.eulerAngles = SCNVector3(0.13,0,-0.05); hoverNode.scale = SCNVector3(1,1,1)
        SCNTransaction.commit()
        let bounce = CAKeyframeAnimation(keyPath: "scale")
        bounce.values = [SCNVector3(0.96,1.04,1),SCNVector3(1.025,0.975,1),SCNVector3(0.99,1.01,1),SCNVector3(1,1,1)].map { NSValue(scnVector3: $0) }
        bounce.keyTimes = [0,0.4,0.75,1]; bounce.duration = 0.65; bounce.calculationMode = .cubic
        body.addAnimation(bounce,forKey: "release")
        let roll = CAKeyframeAnimation(keyPath: "eulerAngles")
        let tilt = Float(max(-0.12,min(0.12,velocity.dx*0.00012)))
        roll.values = [SCNVector3Zero,SCNVector3(0,tilt,0),SCNVector3Zero].map { NSValue(scnVector3: $0) }
        roll.keyTimes = [0,0.35,1]; roll.calculationMode = .cubic
        roll.isAdditive = true; roll.duration = 0.65
        spinner.addAnimation(roll,forKey: "release")
    }
    var isAnimated: Bool { spinner.animationKeys.contains("roll") && body.animationKeys.contains("deform") }
}

private final class TransparentSceneView: SCNView {
    override var isOpaque: Bool { false }
}

enum OrbFace { case styled, video, albumCover }

@MainActor final class OrbView: NSView {
    private var ballScene: BallScene?
    private var sceneView: TransparentSceneView?
    var hasSphereRenderer: Bool { sceneView != nil }
    private let flatBall = CoverBallRenderer()
    private let videoSurface = DockVideoSurface()
    private var face = OrbFace.styled
    private weak var liveFrames: DockVideoFrames?
    var facePresented = true {
        didSet { if oldValue != facePresented { syncRendering() } }
    }
    var showsAnimatedArtwork: Bool { facePresented && face == .styled && style != .sphere }
    private let hud = BallHUD()
    private let focusOutline = CAShapeLayer()
    private var input: BallInputController!
    private var hudTask: Task<Void,Never>?
    private var style = BallStyle.cover
    private weak var preferencesModel: Preferences?
    private var playing = false
    private var reduced = false
    private var rotationSpeed = 1.0
    private var shapeSoftness = 0.06
    private var interacting = false
    private var visibilityObserver: NSObjectProtocol?
    private var dragging = false
    private var settleTask: Task<Void,Never>?
    var onClick: (() -> Void)?
    var onDoubleClick: (() -> Void)?
    var onDrag: ((CGPoint, Bool) -> Void)?
    var movementAnchor: (() -> CGPoint)?
    var onRelease: ((CGVector) -> Void)?
    var onScroll: ((Double) -> Void)?
    var onMenu: (() -> NSMenu)?
    var onGrab: (() -> Void)?
    var onQuick: (() -> Void)?
    var onPinch: ((Bool) -> Void)?
    var onEscape: (() -> Void)?
    var onDrop: (([URL]) -> Void)?
    var holdingPointer: Bool { input.holdingPointer }

    override init(frame: CGRect) {
        super.init(frame: frame); wantsLayer = true
        layer?.addSublayer(flatBall.layer)
        videoSurface.isHidden = true
        videoSurface.fill = true
        videoSurface.layer?.zPosition = 1
        addSubview(videoSurface)
        hud.layer.zPosition = 2
        focusOutline.zPosition = 3
        layer?.addSublayer(hud.layer)
        focusOutline.fillColor = nil; focusOutline.strokeColor = NSColor.white.withAlphaComponent(0.85).cgColor
        focusOutline.lineWidth = 1.2; focusOutline.opacity = 0; layer?.addSublayer(focusOutline)
        input = BallInputController(owner:self)
        registerForDraggedTypes([.URL,.string])
        setAccessibilityCustomActions([NSAccessibilityCustomAction(name: "Expand or collapse player") { [weak self] in
            self?.onDoubleClick?()
            return true
        }])
        setAccessibilityElement(true); setAccessibilityRole(.button)
        setAccessibilityLabel("Music Ball. Click to play or pause, double-click to expand, drag to move.")
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    private func installSphereIfNeeded() {
        guard sceneView == nil else { return }
        let scene = BallScene(), view = TransparentSceneView(frame:bounds)
        view.scene = scene.scene; view.pointOfView = scene.camera
        view.backgroundColor = .clear; view.antialiasingMode = .multisampling4X
        view.preferredFramesPerSecond = 60; view.autoenablesDefaultLighting = false; view.allowsCameraControl = false
        addSubview(view,positioned:.below,relativeTo:nil)
        ballScene = scene; sceneView = view
    }
    deinit {
        if let visibilityObserver { NotificationCenter.default.removeObserver(visibilityObserver) }
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func layout() {
        super.layout(); sceneView?.frame = bounds
        videoSurface.frame = bounds.insetBy(dx: 3, dy: 3)
        videoSurface.layer?.cornerRadius = min(videoSurface.bounds.width, videoSurface.bounds.height) / 2
        if face == .styled { flatBall.layout(in: bounds, scale: window?.backingScaleFactor ?? 2) }
        hud.layout(bounds,scale:window?.backingScaleFactor ?? 2)
        focusOutline.frame = bounds; focusOutline.contentsScale = window?.backingScaleFactor ?? 2
        focusOutline.path = CGPath(ellipseIn:bounds.insetBy(dx:4,dy:4),transform:nil)
    }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let visibilityObserver { NotificationCenter.default.removeObserver(visibilityObserver) }
        visibilityObserver = nil
        if let window {
            visibilityObserver = NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.syncRendering() }
            }
        }
        syncRendering()
    }
    func update(media: MediaSession, preferences: Preferences, usesBallAppearance: Bool = true) {
        let next: OrbFace
        if usesBallAppearance && preferences.appearance.staticBallArtwork { next = .albumCover }
        else { next = media.usesVideoFace ? .video : .styled }
        update(image: next == .styled ? media.artwork : media.displayArtwork, palette: media.palette(for: preferences.paletteMode),
               style: preferences.style, speed: preferences.speed, softness: preferences.softness,
               animate: !preferences.reducedMotion, playing: media.track.playing, face: next)
    }

    func update(image: CGImage?, palette: AlbumPalette, style: BallStyle, speed: Double, softness: Double, animate: Bool, playing: Bool, face: OrbFace = .styled) {
        self.playing = playing; reduced = !animate
        self.style = style
        if self.face != face {
            self.face = face
            videoSurface.isHidden = face == .styled
            needsLayout = true
        }
        if face == .styled && style == .sphere { installSphereIfNeeded() }
        else if sceneView != nil {
            ballScene?.animate(false,speed:rotationSpeed,softness:shapeSoftness)
            sceneView?.isPlaying = false; sceneView?.rendersContinuously = false
            sceneView?.removeFromSuperview(); sceneView = nil; ballScene = nil
        }
        flatBall.layer.isHidden = face != .styled || style == .sphere
        rotationSpeed = speed; shapeSoftness = softness
        if face != .styled {
            videoSurface.placeholder = image
            syncRendering()
            return
        }
        ballScene?.adopt(image, palette: palette)
        flatBall.configure(appearance:preferencesModel?.appearance ?? AppearanceSettings(),feel:preferencesModel?.interaction.feel ?? .snappy,reduced:reduced,motion:preferencesModel?.motionPattern ?? .float)
        flatBall.adopt(image, palette: palette)
        syncRendering()
    }
    private func syncRendering() {
        let presented = facePresented && !isHiddenOrHasHiddenAncestor
        let windowVisible = window?.occlusionState.contains(.visible)
        // An all-Spaces panel can be ordered in while WindowServer reports it occluded.
        let live = face == .video && presented
        videoSurface.connect(to: live ? liveFrames : nil, keepingPicture: face == .video && !live)
        let visible = face == .styled && presented && windowVisible == true
        let rolling = visible && !reduced && playing
        let rendering = visible && !reduced && style == .sphere && (playing || dragging || interacting)
        ballScene?.animate(rolling && style == .sphere, speed: rotationSpeed, softness: shapeSoftness)
        let idle = preferencesModel?.appearance.idleBreathing == true
        flatBall.animate(visible && !reduced && style != .sphere && (playing || idle), style: style,
                         speed:playing ? rotationSpeed : rotationSpeed*0.45, softness:playing ? shapeSoftness : shapeSoftness*0.35)
        if reduced { flatBall.resetInteraction() }
        let fps = ProcessInfo.processInfo.isLowPowerModeEnabled ? 30 : 60
        if let sceneView {
            if sceneView.preferredFramesPerSecond != fps { sceneView.preferredFramesPerSecond = fps }
            if sceneView.isPlaying != rendering { sceneView.isPlaying = rendering }
            if sceneView.rendersContinuously != rendering { sceneView.rendersContinuously = rendering }
        }
    }
    private func settle(after milliseconds: Int) {
        settleTask?.cancel()
        interacting = true; syncRendering()
        settleTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(milliseconds))
            guard !Task.isCancelled, let self else { return }
            self.interacting = false; self.syncRendering()
        }
    }
    func hover(_ inside: Bool) {
        guard face == .styled else { return }
        if style == .sphere { ballScene?.hover(inside, reduced: reduced) }
        else { flatBall.hover(inside, reduced: reduced) }
        if !reduced { settle(after: 300) }
    }
    override func hitTest(_ point: NSPoint) -> NSView? {
        let p = convert(point, from: superview)
        guard layer?.opacity != 0 else { return nil }
        return hypot(p.x-bounds.midX,p.y-bounds.midY) <= min(bounds.width,bounds.height)/2 ? self : nil
    }
    private func screenPoint(_ event: NSEvent) -> CGPoint { window?.convertPoint(toScreen: event.locationInWindow) ?? NSEvent.mouseLocation }
    func bind(media: MediaSession, preferences: Preferences, volume: MacVolume?) {
        preferencesModel = preferences
        input.bind(media:media,preferences:preferences,volume:volume)
        liveFrames = media.video.frames
    }
    override var acceptsFirstResponder: Bool { true }
    override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        if accepted { focusOutline.opacity = NSApp.currentEvent?.type == .keyDown ? 1 : 0 }
        return accepted
    }
    override func resignFirstResponder() -> Bool { focusOutline.opacity = 0; return super.resignFirstResponder() }
    override func resetCursorRects() { addCursorRect(bounds,cursor:holdingPointer ? .closedHand : .openHand) }
    override func mouseDown(with event: NSEvent) { onGrab?(); input.down(event) }
    override func mouseDragged(with event: NSEvent) { input.drag(event) }
    override func mouseUp(with event: NSEvent) { input.up(event) }
    override func scrollWheel(with event: NSEvent) { input.scroll(event) }
    override func magnify(with event: NSEvent) { input.magnify(event) }
    override func pressureChange(with event: NSEvent) { input.pressure(event) }
    override func keyDown(with event: NSEvent) {
        focusOutline.opacity = 1
        if !input.key(event) { super.keyDown(with:event) }
    }
    var gestureActive: Bool { input.gestureActive }
    func visualGrab(_ held: Bool) {
        focusOutline.opacity = 0
        window?.invalidateCursorRects(for:self)
        if face == .styled && style != .sphere { flatBall.grab(held,reduced:reduced) }
    }
    func followCursor(_ point: CGPoint?) {
        guard face == .styled && style != .sphere else { return }
        guard preferencesModel?.appearance.cursorFollow == true, !gestureActive, let point else { flatBall.follow(.zero); return }
        let local = convert(point,from:superview)
        flatBall.follow(CGVector(dx:(local.x-bounds.midX)*0.12,dy:(local.y-bounds.midY)*0.12))
    }
    func volumeFeedback(level: Double, horizontal: CGFloat, boundary: Int) {
        if face == .styled && style != .sphere && preferencesModel?.appearance.gestureMotion == true {
            flatBall.volumeFeedback(level:level,horizontal:horizontal,boundary:boundary)
        }
    }
    func endFeedback() { if face == .styled && style != .sphere { flatBall.endFeedback() } }
    func playbackPulse() { if face == .styled && style != .sphere && preferencesModel?.appearance.gestureMotion == true { flatBall.playbackPulse() } }
    func errorFeedback() { if face == .styled && style != .sphere && !gestureActive { flatBall.errorFeedback() } }
    func visualDrag(_ velocity: CGVector) {
        guard face == .styled else { return }
        dragging = true; syncRendering()
        if style == .sphere { ballScene?.drag(velocity:velocity,reduced:reduced) }
        else { flatBall.drag(velocity:velocity,reduced:reduced) }
    }
    func visualRelease(_ velocity: CGVector) {
        dragging = false
        guard face == .styled else { return }
        if style == .sphere { ballScene?.release(velocity:velocity,reduced:reduced) }
        else { flatBall.release(reduced:reduced) }
        settle(after:750)
    }
    func rubberBand(_ displacement: CGVector) {
        CATransaction.begin(); CATransaction.setAnimationDuration(displacement == .zero ? 0.28 : 0.08)
        layer?.sublayerTransform = CATransform3DMakeTranslation(displacement.dx,displacement.dy,0)
        CATransaction.commit()
    }
    func clearTransitionHUD() {
        hudTask?.cancel(); hud.layer.removeAllAnimations()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        hud.layer.opacity = 0
        CATransaction.commit()
        setAccessibilityValue(nil)
    }
    func showHUD(symbol: String, text: String, progress: Double) { hudTask?.cancel(); hud.show(symbol:symbol,label:text,progress:progress); setAccessibilityValue(text) }
    func dismissHUD(after milliseconds: Int) {
        hudTask?.cancel()
        hudTask = Task { [weak self] in
            try? await Task.sleep(for:.milliseconds(milliseconds)); guard !Task.isCancelled else { return }
            self?.hud.hide(); self?.setAccessibilityValue(nil)
        }
    }
    func impact(_ normal: CGVector) { if face == .styled && !reduced && style != .sphere { flatBall.impact(normal) } }
    func react(_ envelope: AudioEnvelope) { if face == .styled && style != .sphere { flatBall.react(envelope,reduced:reduced) } }
    override func rightMouseDown(with event: NSEvent) { if let menu = onMenu?() { NSMenu.popUpContextMenu(menu,with: event,for: self) } }
    private func links(_ sender: NSDraggingInfo) -> [URL] {
        YouTubeLink.dropped(sender.draggingPasteboard.string(forType:.URL) ?? sender.draggingPasteboard.string(forType:.string) ?? "")
    }
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard !links(sender).isEmpty else { return [] }
        hover(true); showHUD(symbol:"plus",text:"Add",progress:0); return .copy
    }
    override func draggingExited(_ sender: NSDraggingInfo?) { hover(false); dismissHUD(after:0) }
    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool { !links(sender).isEmpty }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let values = links(sender); guard !values.isEmpty else { return false }
        hover(false); dismissHUD(after:0); onDrop?(values); return true
    }
    override func accessibilityPerformPress() -> Bool { onClick?(); return true }
}

struct OrbPreview: NSViewRepresentable {
    @ObservedObject var media: MediaSession
    @ObservedObject var preferences: Preferences
    func makeNSView(context: Context) -> OrbView { OrbView(frame: .zero) }
    func updateNSView(_ view: OrbView, context: Context) {
        view.bind(media:media,preferences:preferences,volume:nil)
        view.update(media: media, preferences: preferences)
    }
    static func dismantleNSView(_ view: OrbView, coordinator: ()) { view.facePresented = false }
}
