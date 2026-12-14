// A Music Ball — Copyright (C) 2026 harmless-bot
// Licensed under GPL-3.0-or-later with NOTICE attribution (see LICENSE / NOTICE).

import AppKit
import QuartzCore

/// Flat styles share a crisp album cover. Liquid adds bounded color pools
/// inside the same silhouette, with a protected artwork center.
final class CoverBallRenderer {
    let layer = CALayer()
    private let floating = CALayer()
    private let audioMotion = CALayer()
    private let recoil = CALayer()
    private let lift = CALayer()
    private let proximity = CALayer()
    private let gestureFeedback = CALayer()
    private let interaction = CALayer()
    private let body = CALayer()
    private let clipping = CALayer()
    private let outgoing = CALayer()
    private let cover = CALayer()
    private let liquid = LiquidSurface()
    private let aura = BallAura()
    private lazy var surface = ArtworkSurface(image:cover,outgoing:outgoing,liquid:liquid.layer)
    private let compactArtwork: Bool
    private let silhouette = CAShapeLayer()
    private let gloss = CAGradientLayer()
    /// Vinyl: faint grooves and a centre spindle over the spinning cover.
    private let grooves = CAShapeLayer()
    private let spindle = CAShapeLayer()
    private var side: CGFloat = 0
    private var style = BallStyle.cover
    private var running = false
    private var speed = 1.0
    private var softness = 0.06
    private var lowPower = false
    private var artwork: CGImage?
    private var transition = ArtTransition.dissolve
    private var feel = PhysicsFeel.snappy
    private var motionPattern = BallMotion.float
    private var needsMotionUpdate = false
    private var reduced = false
    private var hovered = false
    private var held = false
    private var palette = AlbumPalette.neutral
    private var appearance = AppearanceSettings()

    init(compactArtwork: Bool = true) {
        self.compactArtwork = compactArtwork
        layer.addSublayer(floating); floating.addSublayer(audioMotion); audioMotion.addSublayer(recoil)
        recoil.addSublayer(proximity); proximity.addSublayer(lift); lift.addSublayer(gestureFeedback); gestureFeedback.addSublayer(interaction)
        interaction.addSublayer(body); body.addSublayer(aura.layer); body.addSublayer(clipping)
        clipping.addSublayer(surface.layer); clipping.mask = silhouette
        gloss.colors = [NSColor.white.withAlphaComponent(0.24).cgColor,NSColor.white.withAlphaComponent(0.025).cgColor,NSColor.clear.cgColor,NSColor.black.withAlphaComponent(0.13).cgColor]
        gloss.locations = [0,0.28,0.62,1]
        gloss.startPoint = CGPoint(x:0.15,y:1); gloss.endPoint = CGPoint(x:0.8,y:0)
        clipping.addSublayer(gloss)
        liquid.layer.isHidden = true
        outgoing.contentsGravity = .resizeAspectFill
        cover.contentsGravity = .resizeAspectFill
        cover.minificationFilter = .trilinear; cover.magnificationFilter = .linear
        silhouette.fillColor = NSColor.white.cgColor
    }
    func layout(in bounds: CGRect, scale: CGFloat) {
        guard side != bounds.width || layer.contentsScale != scale else { return }
        side = bounds.width
        CATransaction.begin(); CATransaction.setDisableActions(true)
        layer.frame = bounds; layer.contentsScale = scale
        for node in [floating, audioMotion, recoil, proximity, lift, gestureFeedback, interaction, body, clipping] { node.frame = layer.bounds; node.contentsScale = scale }
        for node in [outgoing,cover] { node.contentsScale = scale }
        silhouette.frame = layer.bounds; silhouette.contentsScale = scale
        gloss.frame = layer.bounds; gloss.contentsScale = scale
        layoutVinyl(scale:scale)
        silhouette.path = Self.outline(side: side, phase: 0, amount: 0)
        liquid.layout(side:side,scale:scale)
        CATransaction.commit()
        configureSurface()
        configureLiquid()
        if running { running = false; animate(true, style: style, speed: speed, softness: softness) }
    }
    func adopt(_ image: CGImage?, palette: AlbumPalette) {
        self.palette = palette
        let changed = artwork !== image
        let shouldReveal = changed && artwork != nil && image != nil
        CATransaction.begin(); CATransaction.setDisableActions(true)
        if changed {
            let hadArt = artwork != nil
            outgoing.contents = cover.contents; outgoing.opacity = hadArt && image != nil ? 1 : 0
            artwork = image; cover.contents = image
            cover.opacity = 1; cover.transform = CATransform3DIdentity; cover.mask = nil
            cover.removeAllAnimations(); outgoing.removeAllAnimations()
        }
        CATransaction.commit()
        configureSurface()
        configureLiquid()
        if shouldReveal { revealArtwork() }
    }
    func configure(appearance: AppearanceSettings, feel: PhysicsFeel, reduced: Bool, motion: BallMotion = .float) {
        if self.appearance.colorFlow != appearance.colorFlow || self.appearance.auraEnabled != appearance.auraEnabled { needsMotionUpdate = true }
        self.appearance = appearance
        if motionPattern != motion { motionPattern = motion; needsMotionUpdate = true }
        self.reduced = reduced
        if reduced {
            CATransaction.begin(); CATransaction.setDisableActions(true)
            for node in [recoil,lift,proximity,gestureFeedback] {
                node.removeAllAnimations(); node.transform = CATransform3DIdentity
            }
            CATransaction.commit()
        }
        transition = reduced ? .dissolve : appearance.transition; self.feel = feel
        if reduced { cover.removeAllAnimations(); outgoing.removeAllAnimations(); outgoing.opacity = 0 }
        configureLiquid()
        configureSurface()
    }
    private func configureSurface() {
        surface.configure(side:side,scale:max(1,layer.contentsScale),layout:appearance.artworkLayout,artwork:artwork,palette:palette,reduced:reduced,compact:compactArtwork && side <= 42)
        CATransaction.begin(); CATransaction.setDisableActions(true)
        cover.backgroundColor = surface.effectiveLayout == .full ? palette.accent.cg : nil
        CATransaction.commit()
    }
    private func configureLiquid() {
        liquid.configure(palette:palette,colors:appearance.liquidColors,intensity:appearance.liquidIntensity,hasArtwork:artwork != nil,reduced:reduced)
        aura.configure(side:side,scale:max(1,layer.contentsScale),colors:appearance.liquidColors.colors(from:palette),enabled:appearance.auraEnabled,strength:appearance.auraStrength,reduced:reduced)
    }
    private func revealArtwork() {
        let width = cover.bounds.width, height = cover.bounds.height
        CATransaction.begin(); CATransaction.setDisableActions(true)
        cover.removeAllAnimations(); outgoing.removeAllAnimations()
        let fade = CABasicAnimation(keyPath:"opacity"); fade.fromValue = 0; fade.toValue = 1; fade.duration = reduced ? 0.18 : 0.55
        cover.add(fade,forKey:"artworkFade")
        let disappear = CABasicAnimation(keyPath:"opacity"); disappear.fromValue = 1; disappear.toValue = 0; disappear.duration = reduced ? 0.18 : 0.7
        outgoing.opacity = 0; outgoing.add(disappear,forKey:"artworkFade")
        switch transition {
        case .slide:
            let move = CASpringAnimation(keyPath:"transform.translation.x")
            move.fromValue = width*0.75; move.toValue = 0
            move.stiffness = feel.stiffness; move.damping = feel.damping; move.mass = feel.mass; move.duration = move.settlingDuration
            cover.add(move,forKey:"artworkTravel")
        case .wipe:
            let mask = CAShapeLayer(); mask.frame = cover.bounds; mask.fillColor = NSColor.white.cgColor
            mask.path = CGPath(rect:cover.bounds,transform:nil); cover.mask = mask
            let reveal = CABasicAnimation(keyPath:"path")
            reveal.fromValue = CGPath(rect:CGRect(x:0,y:0,width:0.1,height:height),transform:nil); reveal.toValue = mask.path
            reveal.duration = 0.6; reveal.timingFunction = CAMediaTimingFunction(name:.easeInEaseOut)
            mask.add(reveal,forKey:"reveal")
        case .spring:
            let scale = CASpringAnimation(keyPath:"transform.scale"); scale.fromValue = 0.82; scale.toValue = 1
            scale.stiffness = feel.stiffness; scale.damping = feel.damping; scale.mass = feel.mass; scale.duration = scale.settlingDuration
            cover.add(scale,forKey:"artworkTravel")
        case .iris:
            let mask = CAShapeLayer(); mask.frame = cover.bounds; mask.fillColor = NSColor.white.cgColor
            let end = CGPath(ellipseIn:cover.bounds.insetBy(dx:-width*0.6,dy:-height*0.6),transform:nil)
            mask.path = end; cover.mask = mask
            let reveal = CABasicAnimation(keyPath:"path")
            reveal.fromValue = CGPath(ellipseIn:CGRect(x:width/2-1,y:height/2-1,width:2,height:2),transform:nil)
            reveal.toValue = end; reveal.duration = 0.5
            reveal.timingFunction = CAMediaTimingFunction(name:.easeInEaseOut)
            mask.add(reveal,forKey:"reveal")
        case .ink:
            let mask = CAShapeLayer(); mask.frame = cover.bounds; mask.fillColor = NSColor.white.cgColor
            let path = Self.outline(side:max(width,height),phase:1.2,amount:0.18)
            func scaled(_ factor: CGFloat) -> CGPath {
                var transform = CGAffineTransform(translationX:width/2,y:height/2).scaledBy(x:factor,y:factor).translatedBy(x:-max(width,height)/2,y:-max(width,height)/2)
                return path.copy(using:&transform)!
            }
            mask.path = scaled(2.6); cover.mask = mask
            let reveal = CABasicAnimation(keyPath:"path"); reveal.fromValue = scaled(0.02); reveal.toValue = mask.path
            reveal.duration = 0.7; reveal.timingFunction = CAMediaTimingFunction(controlPoints:0.2,0.8,0.2,1)
            mask.add(reveal,forKey:"reveal")
        case .dissolve: break
        }
        CATransaction.commit()
    }
    func animate(_ active: Bool, style: BallStyle, speed: Double, softness: Double) {
        let low = ProcessInfo.processInfo.isLowPowerModeEnabled
        guard needsMotionUpdate || running != active || self.style != style || self.speed != speed || self.softness != softness || lowPower != low else { return }
        needsMotionUpdate = false
        let shownBody = body.presentation()?.transform ?? body.transform
        let shownPoint = floating.presentation()?.position ?? floating.position
        let shownPath = silhouette.presentation()?.path ?? silhouette.path
        let vinyl = motionPattern == .vinyl
        CATransaction.begin(); CATransaction.setAnimationDuration(0.4)
        grooves.opacity = vinyl ? 1 : 0; spindle.opacity = vinyl ? 1 : 0
        CATransaction.commit()
        self.style = style; self.speed = speed; self.softness = softness; lowPower = low
        liquid.layer.isHidden = style != .liquid
        liquid.animate(active && style == .liquid,speed:speed*appearance.colorFlow,lowPower:low)
        aura.animate(active && style != .sphere,speed:speed*appearance.colorFlow,lowPower:low)
        silhouette.removeAllAnimations(); body.removeAllAnimations(); floating.removeAllAnimations()
        running = active
        CATransaction.begin(); CATransaction.setDisableActions(true)
        silhouette.path = Self.outline(side: side, phase: 0, amount: 0)
        body.transform = CATransform3DIdentity; floating.position = CGPoint(x: side/2,y: side/2)
        CATransaction.commit()
        guard active, side > 0 else {
            if !reduced {
                for (node,key,from,to) in [(body,"transform",NSValue(caTransform3D:shownBody),NSValue(caTransform3D:body.transform)),
                                           (floating,"position",NSValue(point:shownPoint),NSValue(point:floating.position))] {
                    let settle = CABasicAnimation(keyPath:key); settle.fromValue = from; settle.toValue = to; settle.duration = 0.65
                    settle.timingFunction = CAMediaTimingFunction(name:.easeOut); node.add(settle,forKey:"settle")
                }
                if let shownPath {
                    let settle = CABasicAnimation(keyPath:"path"); settle.fromValue = shownPath; settle.toValue = silhouette.path; settle.duration = 0.65
                    silhouette.add(settle,forKey:"settle")
                }
            }
            return
        }
        let phases = (0...32).map { Double($0)/32*Double.pi*2 }
        let duration = 4.8/max(0.5,speed)
        if style == .elastic || style == .liquid {
            let shape = CAKeyframeAnimation(keyPath: "path")
            shape.values = phases.map { Self.outline(side: side, phase: $0, amount: softness) }
            loop(shape, duration: duration, on: silhouette, key: "silhouette")
        }
        if motionPattern == .vinyl {
            // A record: steady rotation, one turn every ~8 s at 1× speed.
            let spin = CABasicAnimation(keyPath:"transform.rotation.z")
            spin.fromValue = 0; spin.toValue = -Double.pi*2; spin.duration = 8/max(0.5,speed); spin.repeatCount = .infinity
            spin.timingFunction = CAMediaTimingFunction(name:.linear)
            spin.preferredFrameRateRange = CAFrameRateRange(minimum:30,maximum:lowPower ? 30 : 60,preferred:lowPower ? 30 : 60)
            body.add(spin,forKey:"breathe")
        } else {
            let breathe = CAKeyframeAnimation(keyPath: "transform")
            breathe.values = phases.map { NSValue(caTransform3D: motionPattern == .sway ? CATransform3DMakeRotation(0.06*sin($0),0,0,1) : Self.transform(phase:$0,style:style,softness:softness)) }
            loop(breathe, duration: duration, on: body, key: "breathe")
        }
        let float = CAKeyframeAnimation(keyPath: "position")
        float.values = phases.map { NSValue(point:motionPoint(phase:$0,style:style)) }
        loop(float, duration: duration, on: floating, key: "float")
    }
    private func layoutVinyl(scale: CGFloat) {
        if grooves.superlayer == nil {
            clipping.addSublayer(grooves); clipping.addSublayer(spindle)
            grooves.fillColor = nil; grooves.strokeColor = NSColor(white:0,alpha:0.22).cgColor; grooves.lineWidth = 0.6
            spindle.fillColor = NSColor(white:0.05,alpha:0.95).cgColor
            spindle.strokeColor = NSColor(white:1,alpha:0.55).cgColor; spindle.lineWidth = 1
            spindle.shadowColor = NSColor.black.cgColor; spindle.shadowOpacity = 0.5; spindle.shadowRadius = 2; spindle.shadowOffset = .zero
            grooves.opacity = motionPattern == .vinyl ? 1 : 0; spindle.opacity = grooves.opacity
        }
        let c = CGPoint(x:side/2,y:side/2), radius = side*0.45
        let path = CGMutablePath()
        for fraction in stride(from:0.28,through:0.96,by:0.085) { path.addEllipse(in:CGRect(x:c.x-radius*fraction,y:c.y-radius*fraction,width:radius*fraction*2,height:radius*fraction*2)) }
        grooves.frame = layer.bounds; grooves.path = path; grooves.contentsScale = scale
        let hole = max(3,side*0.055)
        spindle.frame = layer.bounds; spindle.contentsScale = scale
        spindle.path = CGPath(ellipseIn:CGRect(x:c.x-hole,y:c.y-hole,width:hole*2,height:hole*2),transform:nil)
    }
    private func motionPoint(phase: Double, style: BallStyle) -> CGPoint {
        switch motionPattern {
        case .float: return CGPoint(x:side/2,y:side/2+Self.lift(side:side,phase:phase,style:style))
        case .breathe: return CGPoint(x:side/2,y:side/2)
        case .drift: return CGPoint(x:side/2+side*0.025*sin(phase),y:side/2+side*0.025*sin(phase*2))
        case .sway: return CGPoint(x:side/2+side*0.015*sin(phase),y:side/2)
        case .vinyl: return CGPoint(x:side/2,y:side/2)
        }
    }
    private func loop(_ animation: CAKeyframeAnimation, duration: Double, on node: CALayer, key: String) {
        animation.duration = duration; animation.repeatCount = .infinity
        animation.calculationMode = animation.keyPath == "path" ? .linear : .cubic
        let fps: Float = lowPower ? 30 : 60
        animation.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: fps, preferred: fps)
        node.add(animation, forKey: key)
    }
    func hover(_ inside: Bool, reduced: Bool) {
        hovered = inside
        guard !reduced else { return }
        updateLift()
        if !inside { follow(.zero) }
    }
    func grab(_ held: Bool, reduced: Bool) {
        self.held = held
        guard !reduced else { return }
        updateLift()
        if held { follow(.zero) }
    }
    private func updateLift() {
        let scale: CGFloat = held ? 1.025 : hovered ? 1.055 : 1
        animateTransform(CATransform3DMakeScale(scale,scale,1),on:lift,damping:26)
    }
    func follow(_ offset: CGVector) {
        guard !reduced else { return }
        let distance = hypot(offset.dx,offset.dy), scale = distance > 3 ? 3/distance : 1
        CATransaction.begin(); CATransaction.setAnimationDuration(0.18)
        proximity.transform = CATransform3DMakeTranslation(offset.dx*scale,offset.dy*scale,0)
        CATransaction.commit()
    }
    func volumeFeedback(level: Double, horizontal: CGFloat, boundary: Int) {
        guard !reduced else { return }
        let tilt = min(0.035,max(-0.035,horizontal*0.0015))
        let squeeze: CGFloat = boundary < 0 ? 0.065 : boundary > 0 ? 0.04 : 0.012*CGFloat(level)
        let target = CATransform3DRotate(CATransform3DMakeScale(1+squeeze,1-squeeze,1),tilt,0,0,1)
        animateTransform(target,on:gestureFeedback,damping:20)
    }
    func endFeedback() { animateTransform(CATransform3DIdentity,on:gestureFeedback,damping:23) }
    func playbackPulse() {
        guard !reduced else { return }
        let pulse = CAKeyframeAnimation(keyPath:"transform.scale")
        pulse.values = [1,0.965,1.025,1]; pulse.keyTimes = [0,0.22,0.52,1]
        pulse.duration = 0.38; pulse.calculationMode = .cubic
        gestureFeedback.add(pulse,forKey:"playbackPulse")
    }
    func errorFeedback() {
        guard !reduced else { return }
        let shake = CAKeyframeAnimation(keyPath:"transform.translation.x")
        shake.values = [0,-2.5,2,-1.2,0.6,0]; shake.duration = 0.34; shake.calculationMode = .cubic
        gestureFeedback.add(shake,forKey:"errorFeedback")
    }
    func drag(velocity: CGVector, reduced: Bool) {
        guard !reduced else { return }
        let strength = min(0.10, hypot(velocity.dx, velocity.dy)*0.000075) * (style == .cover ? 0.4 : 1)
        let angle = atan2(velocity.dy, velocity.dx)
        var transform = CATransform3DMakeRotation(angle,0,0,1)
        transform = CATransform3DScale(transform, 1+strength, 1-strength*0.65, 1)
        transform = CATransform3DRotate(transform,-angle,0,0,1)
        CATransaction.begin(); CATransaction.setAnimationDuration(0.10)
        interaction.transform = transform
        interaction.removeAnimation(forKey:"interaction")
        CATransaction.commit()
    }
    func release(reduced: Bool) {
        guard !reduced else { return }
        spring(to: CATransform3DIdentity, damping: style == .cover ? 17 : 10)
    }
    func resetInteraction() {
        interaction.removeAllAnimations()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        interaction.transform = CATransform3DIdentity
        CATransaction.commit()
    }
    func react(_ value: AudioEnvelope, reduced: Bool) {
        let pulse = reduced ? 0 : min(0.065,Double(value.rms)*0.13+Double(value.bass)*0.08)
        let squeeze = reduced ? 0 : min(0.018,Double(value.mid)*0.03)
        let tilt = reduced ? 0 : min(0.009,Double(value.high)*0.015)
        CATransaction.begin(); CATransaction.setAnimationDuration(reduced ? 0 : 0.09)
        audioMotion.transform = CATransform3DRotate(CATransform3DMakeScale(1+pulse+squeeze,1+pulse-squeeze,1),tilt,0,0,1)
        CATransaction.commit()
        if reduced || value == .silent { recoil.removeAllAnimations(); return }
        if value.onset > 0 {
            let hop = CAKeyframeAnimation(keyPath:"transform.translation.y")
            hop.values = [0,side*0.035*CGFloat(value.onset),0]
            hop.keyTimes = [0,0.32,1]; hop.duration = 0.30; hop.calculationMode = .cubic
            hop.preferredFrameRateRange = CAFrameRateRange(minimum:30,maximum:60,preferred:60)
            recoil.add(hop,forKey:"bassRecoil")
        }
    }
    func impact(_ normal: CGVector) {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        interaction.transform = CATransform3DMakeScale(normal.dx == 0 ? 1.12 : 0.88,normal.dy == 0 ? 1.12 : 0.88,1)
        CATransaction.commit()
        spring(to:CATransform3DIdentity,damping:12)
    }
    private func spring(to target: CATransform3D, damping: CGFloat) {
        animateTransform(target,on:interaction,damping:damping)
    }
    private func animateTransform(_ target: CATransform3D, on node: CALayer, damping: CGFloat) {
        let spring = CASpringAnimation(keyPath: "transform")
        spring.fromValue = NSValue(caTransform3D: node.presentation()?.transform ?? node.transform)
        spring.toValue = NSValue(caTransform3D: target)
        spring.mass = feel.mass; spring.stiffness = feel.stiffness; spring.damping = style == .elastic ? damping : feel.damping
        spring.duration = spring.settlingDuration
        CATransaction.begin(); CATransaction.setDisableActions(true); node.transform = target; CATransaction.commit()
        node.add(spring, forKey: "interaction")
    }
    var isAnimated: Bool { body.animation(forKey: "breathe") != nil && floating.animation(forKey: "float") != nil }
    var isLiquidAnimated: Bool { liquid.isAnimated }
    var isAuraAnimated: Bool { aura.isAnimated }
    var activeArtworkLayout: ArtworkLayout { surface.effectiveLayout }
    var artworkFrame: CGRect { surface.artworkFrame }
    var compositionRevision: Int { surface.revision }
    var isCompositionTransitioning: Bool { surface.isTransitioning }

    /// A closed, C1-continuous outline. Matching control-point counts allow
    /// Core Animation to interpolate the silhouette without a drawing loop.
    static func outline(side: CGFloat, phase: Double, amount: Double) -> CGPath {
        let count = 16, center = CGPoint(x: side/2,y: side/2)
        let points = (0..<count).map { index -> CGPoint in
            let angle = Double(index)/Double(count)*Double.pi*2
            let shape = 0.65*sin(angle*2+phase) + 0.35*sin(angle*3-phase*2)
            let radius = side*0.45*(1+amount*shape)
            return CGPoint(x: center.x+radius*cos(angle),y: center.y+radius*sin(angle))
        }
        let path = CGMutablePath(); path.move(to: points[0])
        for i in 0..<count {
            let a = points[(i+count-1)%count], b = points[i]
            let c = points[(i+1)%count], d = points[(i+2)%count]
            path.addCurve(to: c, control1: CGPoint(x: b.x+(c.x-a.x)/6,y: b.y+(c.y-a.y)/6),
                          control2: CGPoint(x: c.x-(d.x-b.x)/6,y: c.y-(d.y-b.y)/6))
        }
        path.closeSubpath(); return path
    }
    private static func transform(phase: Double, style: BallStyle, softness: Double) -> CATransform3D {
        if style == .cover {
            let scale = 1+softness*0.55*(1-cos(phase))/2
            return CATransform3DMakeScale(scale,scale,1)
        }
        let squeeze = softness*0.28*sin(phase)
        let transform = CATransform3DMakeScale(1+squeeze,1-squeeze,1)
        return CATransform3DRotate(transform,0.025*sin(phase),0,0,1)
    }
    private static func lift(side: CGFloat, phase: Double, style: BallStyle) -> CGFloat {
        side*(style == .elastic ? 0.035 : 0.025)*sin(phase)
    }
    /// Samples the same geometry and transforms used by the animation tracks.
    /// Used to inspect the native layer renderer without launching a window.
    func sample(phase: Double, style: BallStyle, softness: Double) {
        self.style = style
        liquid.layer.isHidden = style != .liquid
        liquid.sample(phase:phase)
        aura.sample(phase:phase)
        silhouette.removeAllAnimations(); body.removeAllAnimations(); floating.removeAllAnimations()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        silhouette.path = Self.outline(side: side, phase: phase, amount: style == .cover ? 0 : softness)
        body.transform = Self.transform(phase: phase, style: style, softness: softness)
        floating.position = CGPoint(x: side/2, y: side/2+Self.lift(side: side, phase: phase, style: style))
        CATransaction.commit()
    }
}
