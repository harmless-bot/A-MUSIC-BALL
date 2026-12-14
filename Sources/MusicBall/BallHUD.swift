// A Music Ball — Copyright (C) 2026 harmless-bot
// Licensed under GPL-3.0-or-later with NOTICE attribution (see LICENSE / NOTICE).

import AppKit

final class BallHUD {
    let layer = CALayer()
    private let icon = CALayer()
    private let text = CATextLayer()
    private let fill = CALayer()
    private let clip = CAShapeLayer()
    private var mode = ""
    private var lastSymbol = ""
    private var symbols: [String:CGImage] = [:]
    init() {
        layer.opacity = 0; layer.backgroundColor = NSColor(white:0.035,alpha:0.78).cgColor
        layer.mask = clip; layer.addSublayer(fill); layer.addSublayer(icon); layer.addSublayer(text)
        fill.backgroundColor = NSColor(white:1,alpha:0.10).cgColor
        clip.fillColor = NSColor.white.cgColor
        icon.contentsGravity = .resizeAspect
        text.alignmentMode = .center; text.foregroundColor = NSColor.white.cgColor
    }
    func layout(_ bounds: CGRect, scale: CGFloat) {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        let side = bounds.width*0.9
        layer.frame = CGRect(x:bounds.midX-side/2,y:bounds.midY-side/2,width:side,height:side)
        layer.contentsScale = scale; clip.frame = layer.bounds; clip.path = CGPath(ellipseIn:layer.bounds,transform:nil)
        icon.frame = CGRect(x:side*0.36,y:side*0.57,width:side*0.28,height:side*0.25)
        text.frame = CGRect(x:0,y:side*0.19,width:side,height:side*0.35)
        text.font = NSFont.monospacedDigitSystemFont(ofSize:side*0.22,weight:.semibold); text.fontSize = side*0.22; text.contentsScale = scale
        CATransaction.commit()
    }
    func show(symbol: String, label: String, progress: Double) {
        let newMode = symbol.hasPrefix("speaker") ? "volume" : symbol.contains("end.fill") ? "track" : "message"
        if newMode != mode { text.removeAllAnimations(); icon.removeAllAnimations(); mode = newMode }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        text.string = label
        // A glyph without a label (play/pause) sits dead centre; with a label it moves up to make room.
        let side = layer.bounds.width
        icon.frame = label.isEmpty ? CGRect(x:side*0.34,y:side*0.36,width:side*0.32,height:side*0.28)
                                   : CGRect(x:side*0.36,y:side*0.57,width:side*0.28,height:side*0.25)
        let size = layer.bounds.width*(label.count > 5 ? 0.15 : 0.22)
        text.font = NSFont.monospacedDigitSystemFont(ofSize:size,weight:.semibold); text.fontSize = size
        if let cached = symbols[symbol] { icon.contents = cached }
        else if symbol != lastSymbol {
        let image = NSImage(systemSymbolName:symbol,accessibilityDescription:nil)?.withSymbolConfiguration(.init(pointSize:24,weight:.medium))
        image?.isTemplate = false
        if let image {
            let tinted = NSImage(size:image.size)
            tinted.lockFocus(); NSColor.white.set(); image.draw(at:.zero,from:.zero,operation:.sourceOver,fraction:1); NSRect(origin:.zero,size:image.size).fill(using:.sourceAtop); tinted.unlockFocus()
            let cg = tinted.cgImage(forProposedRect:nil,context:nil,hints:nil)
            icon.contents = cg; if let cg { symbols[symbol] = cg }
        }
        }
        lastSymbol = symbol
        fill.frame = CGRect(x:0,y:0,width:layer.bounds.width,height:layer.bounds.height*min(1,max(0,progress)))
        CATransaction.commit()
        CATransaction.begin(); CATransaction.setAnimationDuration(0.16); layer.opacity = 1; CATransaction.commit()
    }
    func hide() { CATransaction.begin(); CATransaction.setAnimationDuration(0.22); layer.opacity = 0; CATransaction.commit() }
}
