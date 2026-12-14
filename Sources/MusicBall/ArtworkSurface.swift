// A Music Ball — Copyright (C) 2026 harmless-bot
// Licensed under GPL-3.0-or-later with NOTICE attribution (see LICENSE / NOTICE).

import AppKit
import QuartzCore

enum ArtworkLayout: String, Codable, CaseIterable {
    case full = "Full cover", card = "Inset card", stack = "Card stack", disc = "Disc label", photo = "Photo window"
    var shortName: String {
        switch self { case .full: return "Full"; case .card: return "Card"; case .stack: return "Stack"; case .disc: return "Disc"; case .photo: return "Photo" }
    }
    var detail: String {
        switch self {
        case .full: return "The cover fills the ball, with the original circular crop."
        case .card: return "An inset album card keeps the complete image inside a color field."
        case .stack: return "The current cover sits on two tinted backing cards."
        case .disc: return "The complete cover is fitted larger inside a dark disc."
        case .photo: return "A fitted photo window preserves the cover's original proportions."
        }
    }
}

/// Composition geometry is independent of whole-ball motion and track transitions.
/// Backing cards are solid palette tints, never invented upcoming-track artwork.
final class ArtworkSurface {
    let layer = CALayer()
    let foreground = CALayer()
    private let background = CAGradientLayer()
    private let backing = [CALayer(), CALayer()]
    private let record = CAShapeLayer()
    private let image: CALayer
    private let outgoing: CALayer
    private let liquid: CALayer
    private var lastKey: Key?
    private(set) var effectiveLayout = ArtworkLayout.full
    private(set) var revision = 0
    var artworkFrame: CGRect { foreground.frame }
    var isTransitioning: Bool { foreground.animation(forKey:"composition") != nil }

    private struct Key: Equatable {
        let side: CGFloat, scale: CGFloat, ratio: CGFloat
        let layout: ArtworkLayout
        let palette: AlbumPalette
    }

    init(image: CALayer, outgoing: CALayer, liquid: CALayer) {
        self.image = image; self.outgoing = outgoing; self.liquid = liquid
        layer.addSublayer(background); layer.addSublayer(liquid)
        for card in backing { layer.addSublayer(card) }
        layer.addSublayer(record); layer.addSublayer(foreground)
        foreground.addSublayer(outgoing); foreground.addSublayer(image)
        foreground.masksToBounds = true
        background.startPoint = CGPoint(x:0,y:1); background.endPoint = CGPoint(x:1,y:0)
        record.fillColor = NSColor(srgbRed:0.025,green:0.029,blue:0.035,alpha:1).cgColor
    }

    func configure(side: CGFloat, scale: CGFloat, layout: ArtworkLayout, artwork: CGImage?, palette: AlbumPalette, reduced: Bool, compact: Bool) {
        let selected: ArtworkLayout = compact || artwork == nil ? .full : layout
        let ratio = artwork.map { CGFloat($0.width)/CGFloat(max(1,$0.height)) } ?? 1
        let key = Key(side:side,scale:scale,ratio:ratio,layout:selected,palette:palette)
        if reduced { foreground.removeAllAnimations() }
        guard key != lastKey else { return }
        let change = lastKey != nil && lastKey?.layout != selected && lastKey?.side == side
        let shownBounds = foreground.presentation()?.bounds ?? foreground.bounds
        let shownPosition = foreground.presentation()?.position ?? foreground.position
        let shownRadius = foreground.presentation()?.cornerRadius ?? foreground.cornerRadius
        let shownTransform = foreground.presentation()?.transform ?? foreground.transform
        foreground.removeAllAnimations()
        if let previous = lastKey, previous.layout != selected || previous.side != side || previous.ratio != ratio {
            // A reveal mask from the old frame must not crop a newly sized card.
            image.mask = nil; image.removeAllAnimations(); outgoing.removeAllAnimations(); outgoing.opacity = 0
        }
        lastKey = key; effectiveLayout = selected; revision += 1
        CATransaction.begin(); CATransaction.setDisableActions(true)
        layer.frame = CGRect(x:0,y:0,width:side,height:side)
        for node in [layer,background,foreground,record] + backing { node.contentsScale = scale }
        background.frame = layer.bounds
        let colors = palette.colors.isEmpty ? AlbumPalette.neutral.colors : palette.colors
        background.colors = [colors[0].cg, colors[min(2,colors.count-1)].cg]
        background.locations = [0,1]
        for card in backing { card.isHidden = selected != .stack }
        record.isHidden = selected != .disc
        var rect = layer.bounds
        var radius: CGFloat = 0
        var tilt: CGFloat = 0
        switch selected {
        case .full: break
        case .card:
            rect = CGRect(x:side*0.18,y:side*0.18,width:side*0.64,height:side*0.64)
            radius = side*0.065
        case .stack:
            rect = CGRect(x:side*0.215,y:side*0.205,width:side*0.57,height:side*0.57)
            radius = side*0.055; tilt = -0.055
            for (index,card) in backing.enumerated() {
                card.bounds = CGRect(x:0,y:0,width:side*0.57,height:side*0.57)
                card.position = CGPoint(x:side*(index == 0 ? 0.49 : 0.52),y:side*(index == 0 ? 0.53 : 0.515))
                card.transform = CATransform3DMakeRotation(index == 0 ? 0.18 : 0.065,0,0,1)
                card.cornerRadius = radius
                card.backgroundColor = colors[(index+1) % colors.count].cg
                card.borderWidth = 1/scale; card.borderColor = NSColor.white.withAlphaComponent(0.22).cgColor
            }
        case .disc:
            // Fit the original proportions inside the disc's safe circle.
            // A square/landscape cover keeps its corners instead of losing
            // them to the old small circular label mask.
            let width = min(side*0.78,side*0.86*ratio/sqrt(ratio*ratio+1))
            let height = width/max(0.01,ratio)
            rect = CGRect(x:(side-width)/2,y:(side-height)/2,width:width,height:height)
            radius = min(width,height)*0.045
            record.frame = layer.bounds
            record.path = CGPath(ellipseIn:layer.bounds.insetBy(dx:side*0.065,dy:side*0.065),transform:nil)
        case .photo:
            let width = min(side*0.76,side*0.58*ratio)
            let height = width/max(0.01,ratio)
            rect = CGRect(x:(side-width)/2,y:(side-height)/2,width:width,height:height)
            radius = min(width,height)*0.09
        }
        foreground.bounds = CGRect(origin:.zero,size:rect.size)
        foreground.position = CGPoint(x:rect.midX,y:rect.midY)
        foreground.transform = CATransform3DMakeRotation(tilt,0,0,1)
        foreground.cornerRadius = radius
        foreground.backgroundColor = NSColor(srgbRed:0.035,green:0.038,blue:0.045,alpha:1).cgColor
        foreground.borderWidth = selected == .full ? 0 : 1/scale
        foreground.borderColor = NSColor.white.withAlphaComponent(selected == .disc ? 0.25 : 0.45).cgColor
        for node in [image,outgoing] {
            node.frame = selected == .disc ? foreground.bounds.insetBy(dx:rect.width*0.025,dy:rect.height*0.025) : foreground.bounds
            node.contentsGravity = selected == .full ? .resizeAspectFill : .resizeAspect
        }
        // Full cover keeps Liquid above the image; framed covers keep it behind.
        if selected == .full { layer.insertSublayer(liquid,above:foreground) }
        else { layer.insertSublayer(liquid,above:background) }
        CATransaction.commit()
        guard change, !reduced else { return }
        let tracks: [(String,Any,Any)] = [
            ("bounds",NSValue(rect:shownBounds),NSValue(rect:foreground.bounds)),
            ("position",NSValue(point:shownPosition),NSValue(point:foreground.position)),
            ("cornerRadius",shownRadius,foreground.cornerRadius),
            ("transform",NSValue(caTransform3D:shownTransform),NSValue(caTransform3D:foreground.transform))
        ]
        let group = CAAnimationGroup()
        group.animations = tracks.map { key,from,to in
            let animation = CABasicAnimation(keyPath:key); animation.fromValue = from; animation.toValue = to; return animation
        }
        group.duration = 0.42; group.timingFunction = CAMediaTimingFunction(controlPoints:0.22,0.75,0.22,1)
        foreground.add(group,forKey:"composition")
    }
}
