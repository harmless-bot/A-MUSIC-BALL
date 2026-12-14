// A Music Ball — Copyright (C) 2026 harmless-bot
// Licensed under GPL-3.0-or-later with NOTICE attribution (see LICENSE / NOTICE).

import AppKit
import QuartzCore

enum LiquidColors: String, Codable, CaseIterable {
    case album = "Album", electric = "Electric", sunset = "Sunset", citrus = "Citrus"
    func colors(from palette: AlbumPalette) -> [RGB] {
        switch self {
        case .electric: return [.init(red:0.05,green:0.94,blue:1),.init(red:0.97,green:0.12,blue:0.62),.init(red:0.38,green:0.25,blue:1)]
        case .sunset: return [.init(red:1,green:0.46,blue:0.06),.init(red:1,green:0.08,blue:0.31),.init(red:0.78,green:0.2,blue:0.96)]
        case .citrus: return [.init(red:0.7,green:1,blue:0.06),.init(red:0.04,green:0.91,blue:0.56),.init(red:1,green:0.68,blue:0.05)]
        case .album:
            let source = palette.colors.isEmpty ? AlbumPalette.neutral.colors : palette.colors
            return (0..<3).map { index in
                let color = source[index % source.count].ns.usingColorSpace(.sRGB) ?? .white
                let saturation = color.saturationComponent < 0.05 ? color.saturationComponent : max(0.55,color.saturationComponent)
                return RGB.fromHue(color.hueComponent,saturation:saturation,brightness:0.98)
            }
        }
    }
}

private extension RGB {
    static func fromHue(_ hue: CGFloat, saturation: CGFloat, brightness: CGFloat) -> RGB {
        let color = NSColor(calibratedHue:hue,saturation:saturation,brightness:brightness,alpha:1).usingColorSpace(.sRGB)!
        return RGB(red:color.redComponent,green:color.greenComponent,blue:color.blueComponent)
    }
}

/// Three broad radial color pools blend inside the existing album-cover mask.
/// Core Animation owns the motion: no frame timer, blur filter, trails or exterior glow.
final class LiquidSurface {
    let layer = CALayer()
    private let base = CAGradientLayer()
    private let pools = (0..<3).map { _ in CALayer() }
    private let artworkProtection = CALayer()
    private var side: CGFloat = 0
    private var lastColors: [RGB] = []
    private var active = false
    private var speed = 1.0
    private var lowPower = false
    private var hasArtwork = false
    private var intensity = 0.82
    init() {
        base.startPoint = CGPoint(x:0,y:1); base.endPoint = CGPoint(x:1,y:0)
        layer.addSublayer(base)
        for pool in pools {
            pool.contentsGravity = .resize; layer.addSublayer(pool)
        }
        artworkProtection.contentsGravity = .resize
        artworkProtection.contents = Self.protectionTexture
    }
    func layout(side: CGFloat, scale: CGFloat) {
        guard self.side != side || layer.contentsScale != scale else { return }
        self.side = side
        CATransaction.begin(); CATransaction.setDisableActions(true)
        layer.frame = CGRect(x:0,y:0,width:side,height:side); layer.contentsScale = scale
        base.frame = layer.bounds; base.contentsScale = scale
        artworkProtection.frame = layer.bounds; artworkProtection.contentsScale = scale
        for (index,pool) in pools.enumerated() {
            pool.bounds = CGRect(x:0,y:0,width:side*1.25,height:side*1.25)
            pool.contentsScale = scale; pool.position = point(index:index,phase:0)
        }
        updateOpacity()
        CATransaction.commit()
        if active { animate(true,speed:speed,lowPower:lowPower,force:true) }
    }
    func configure(palette: AlbumPalette, colors: LiquidColors, intensity: Double, hasArtwork: Bool, reduced: Bool) {
        let selected = colors.colors(from:palette)
        self.hasArtwork = hasArtwork; self.intensity = intensity.isFinite ? min(1,max(0.35,intensity)) : 0.82
        CATransaction.begin(); CATransaction.setDisableActions(true)
        layer.mask = hasArtwork ? artworkProtection : nil; updateOpacity()
        CATransaction.commit()
        guard selected != lastColors else { return }
        lastColors = selected
        CATransaction.begin(); CATransaction.setAnimationDuration(reduced ? 0 : 0.8)
        base.colors = [selected[2].ns.withAlphaComponent(0.85).cgColor,selected[0].ns.withAlphaComponent(0.35).cgColor]
        for (pool,color) in zip(pools,selected) {
            pool.contents = Self.radial(colors:[color.cg,color.ns.withAlphaComponent(0.86).cgColor,color.ns.withAlphaComponent(0).cgColor],locations:[0,0.38,1])
        }
        CATransaction.commit()
    }
    private static let protectionTexture = radial(colors:[NSColor.clear.cgColor,NSColor.white.withAlphaComponent(0.025).cgColor,
                                                         NSColor.white.withAlphaComponent(0.75).cgColor,NSColor.white.cgColor],locations:[0,0.36,0.73,1])
    private static func radial(colors: [CGColor], locations: [CGFloat]) -> CGImage? {
        let side = 256
        guard let context = CGContext(data:nil,width:side,height:side,bitsPerComponent:8,bytesPerRow:side*4,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue),
              let gradient = CGGradient(colorsSpace:CGColorSpace(name:CGColorSpace.sRGB),colors:colors as CFArray,locations:locations) else { return nil }
        let center = CGPoint(x:side/2,y:side/2)
        context.drawRadialGradient(gradient,startCenter:center,startRadius:0,endCenter:center,endRadius:CGFloat(side)/2,options:.drawsAfterEndLocation)
        return context.makeImage()
    }
    private func updateOpacity() { layer.opacity = Float(hasArtwork ? intensity*(side <= 42 ? 0.55 : 1) : 1) }
    func animate(_ active: Bool, speed: Double, lowPower: Bool, force: Bool = false) {
        guard force || self.active != active || self.speed != speed || self.lowPower != lowPower else { return }
        self.active = active; self.speed = speed; self.lowPower = lowPower
        for pool in pools { pool.removeAllAnimations() }
        guard active, side > 0 else { return }
        for (index,pool) in pools.enumerated() {
            let phases = (0...32).map { Double($0)/32*Double.pi*2 }
            let movement = CAKeyframeAnimation(keyPath:"position")
            movement.values = phases.map { NSValue(point:point(index:index,phase:$0)) }
            movement.duration = (7.2+Double(index)*1.5)/max(0.5,speed)
            movement.calculationMode = .cubic; movement.repeatCount = .infinity
            movement.preferredFrameRateRange = CAFrameRateRange(minimum:30,maximum:lowPower ? 30 : 60,preferred:lowPower ? 30 : 60)
            pool.add(movement,forKey:"liquidFlow")
            let expansion = CAKeyframeAnimation(keyPath:"transform.scale")
            expansion.values = phases.map { 0.9+0.16*sin($0+Double(index)*2) }
            expansion.duration = movement.duration; expansion.calculationMode = .cubic; expansion.repeatCount = .infinity
            expansion.preferredFrameRateRange = movement.preferredFrameRateRange
            pool.add(expansion,forKey:"liquidBlend")
        }
    }
    private func point(index: Int, phase: Double) -> CGPoint {
        let angle = phase+Double(index)*Double.pi*2/3
        return CGPoint(x:side*(0.5+0.40*cos(angle)),y:side*(0.5+0.36*sin(angle+0.22*sin(phase))))
    }
    func sample(phase: Double) {
        for (index,pool) in pools.enumerated() {
            pool.removeAllAnimations()
            CATransaction.begin(); CATransaction.setDisableActions(true)
            pool.position = point(index:index,phase:phase)
            pool.transform = CATransform3DMakeScale(0.9+0.16*sin(phase+Double(index)*2),0.9+0.16*sin(phase+Double(index)*2),1)
            CATransaction.commit()
        }
    }
    var isAnimated: Bool { pools.allSatisfy { $0.animation(forKey:"liquidFlow") != nil } }
}
