// A Music Ball — Copyright (C) 2026 harmless-bot
// Licensed under GPL-3.0-or-later with NOTICE attribution (see LICENSE / NOTICE).

import AppKit
import QuartzCore

/// A small optional halo of cached radial textures. The compositor owns all
/// movement; it creates no blur filters, display links or extra mouse targets.
final class BallAura {
    let layer = CALayer()
    private let pools = [CALayer(),CALayer()]
    private var colors: [RGB] = []
    private var side: CGFloat = 0
    private var active = false
    private var speed = 1.0
    private var lowPower = false
    private var strength = 0.5
    init() {
        for pool in pools { layer.addSublayer(pool); pool.contentsGravity = .resize }
        layer.isHidden = true
    }
    func configure(side: CGFloat, scale: CGFloat, colors: [RGB], enabled: Bool, strength: Double, reduced: Bool) {
        let resized = self.side != side
        self.side = side; self.strength = min(0.8,max(0.15,strength))
        CATransaction.begin(); CATransaction.setDisableActions(true)
        layer.frame = CGRect(x:0,y:0,width:side,height:side)
        layer.isHidden = !enabled || side <= 42; layer.opacity = Float(self.strength)
        for (index,pool) in pools.enumerated() {
            pool.bounds = CGRect(x:0,y:0,width:side*1.30,height:side*1.30)
            pool.position = position(index:index,phase:0); pool.contentsScale = scale
        }
        if colors != self.colors {
            self.colors = colors
            for (index,pool) in pools.enumerated() { pool.contents = Self.texture(color:colors.isEmpty ? .silver : colors[index % colors.count]) }
        }
        CATransaction.commit()
        if reduced || layer.isHidden { animate(false,speed:speed,lowPower:lowPower) }
        else if resized && active { animate(true,speed:speed,lowPower:lowPower,force:true) }
    }
    private static func texture(color: RGB) -> CGImage? {
        let size = 192
        guard let ctx = CGContext(data:nil,width:size,height:size,bitsPerComponent:8,bytesPerRow:size*4,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue),
              let gradient = CGGradient(colorsSpace:CGColorSpace(name:CGColorSpace.sRGB),colors:[NSColor.clear.cgColor,NSColor.clear.cgColor,color.ns.withAlphaComponent(0.65).cgColor,color.ns.withAlphaComponent(0.20).cgColor,NSColor.clear.cgColor] as CFArray,locations:[0,0.54,0.68,0.82,1]) else { return nil }
        let center = CGPoint(x:size/2,y:size/2)
        ctx.drawRadialGradient(gradient,startCenter:center,startRadius:0,endCenter:center,endRadius:CGFloat(size)/2,options:.drawsAfterEndLocation)
        return ctx.makeImage()
    }
    func animate(_ enabled: Bool, speed: Double, lowPower: Bool, force: Bool = false) {
        let active = enabled && !layer.isHidden
        guard force || self.active != active || self.speed != speed || self.lowPower != lowPower else { return }
        self.active = active; self.speed = speed; self.lowPower = lowPower
        for pool in pools { pool.removeAllAnimations() }
        guard active, side > 0 else { return }
        for (index,pool) in pools.enumerated() {
            let phases = (0...32).map { Double($0)/32*Double.pi*2 }
            let move = CAKeyframeAnimation(keyPath:"position")
            move.values = phases.map { NSValue(point:position(index:index,phase:$0)) }
            move.duration = (4.2+Double(index)*0.8)/max(0.5,speed); move.repeatCount = .infinity; move.calculationMode = .cubic
            move.preferredFrameRateRange = CAFrameRateRange(minimum:30,maximum:lowPower ? 30 : 60,preferred:lowPower ? 30 : 60)
            pool.add(move,forKey:"auraDrift")
            let breathe = CAKeyframeAnimation(keyPath:"transform.scale")
            breathe.values = phases.map { 0.98+0.055*sin($0+Double(index)*2) }
            breathe.duration = move.duration; breathe.repeatCount = .infinity; breathe.calculationMode = .cubic; breathe.preferredFrameRateRange = move.preferredFrameRateRange
            pool.add(breathe,forKey:"auraBreathe")
        }
    }
    private func position(index: Int, phase: Double) -> CGPoint {
        let angle = phase+Double(index)*Double.pi
        return CGPoint(x:side*(0.5+0.055*cos(angle)),y:side*(0.5+0.045*sin(angle)))
    }
    func sample(phase: Double) {
        for (index,pool) in pools.enumerated() {
            pool.removeAllAnimations()
            CATransaction.begin(); CATransaction.setDisableActions(true)
            pool.position = position(index:index,phase:phase)
            let scale = 0.98+0.055*sin(phase+Double(index)*2)
            pool.transform = CATransform3DMakeScale(scale,scale,1)
            CATransaction.commit()
        }
    }
    var isAnimated: Bool { pools.allSatisfy { $0.animation(forKey:"auraDrift") != nil } }
}
