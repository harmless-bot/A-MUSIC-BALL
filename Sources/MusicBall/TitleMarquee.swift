// A Music Ball — Copyright (C) 2026 harmless-bot
// Licensed under GPL-3.0-or-later with NOTICE attribution (see LICENSE / NOTICE).

import AppKit
import SwiftUI

struct TitleMarquee: NSViewRepresentable {
    var title: String
    var motion: Bool
    func makeNSView(context: Context) -> MarqueeLabel { MarqueeLabel(frame:.zero) }
    func updateNSView(_ view: MarqueeLabel, context: Context) { view.update(title:title,motion:motion) }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: MarqueeLabel, context: Context) -> CGSize? {
        CGSize(width:proposal.width ?? 170,height:17)
    }
}
@MainActor final class MarqueeLabel: NSView {
    private let text = CATextLayer()
    private let fade = CAGradientLayer()
    private let font = NSFont.systemFont(ofSize:13,weight:.semibold)
    private var title = ""
    private var motion = true
    override init(frame: CGRect) {
        super.init(frame:frame); wantsLayer = true
        text.font = font; text.fontSize = 13; text.foregroundColor = NSColor.white.cgColor
        text.alignmentMode = .left; text.isWrapped = false
        layer?.addSublayer(text); layer?.masksToBounds = true
        fade.startPoint = CGPoint(x:0,y:0.5); fade.endPoint = CGPoint(x:1,y:0.5)
        fade.locations = [0,0.94,1]
        fade.colors = [NSColor.black.cgColor,NSColor.black.cgColor,NSColor.clear.cgColor]
        setAccessibilityElement(true); setAccessibilityRole(.staticText)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); needsLayout = true }
    override func viewDidChangeBackingProperties() { super.viewDidChangeBackingProperties(); needsLayout = true }
    func update(title: String, motion: Bool) {
        guard self.title != title || self.motion != motion else { return }
        self.title = title; self.motion = motion; text.string = title
        toolTip = title; setAccessibilityValue(title); needsLayout = true
    }
    override func layout() {
        super.layout()
        let width = (title as NSString).size(withAttributes:[.font:font]).width+3
        let overflow = max(0,width-bounds.width)
        text.removeAnimation(forKey:"title")
        CATransaction.begin(); CATransaction.setDisableActions(true)
        text.transform = CATransform3DIdentity
        text.contentsScale = window?.backingScaleFactor ?? 2
        text.frame = CGRect(x:0,y:0,width:max(bounds.width,width),height:bounds.height)
        fade.frame = CGRect(origin:.zero,size:bounds.size)
        layer?.mask = overflow > 0 && motion ? fade : nil
        CATransaction.commit()
        guard bounds.width > 0, overflow > 0, motion else { return }
        let scroll = CAKeyframeAnimation(keyPath:"transform.translation.x")
        scroll.values = [0,0,-overflow,-overflow,0]
        scroll.keyTimes = [0,0.2,0.65,0.8,1]; scroll.duration = max(6,Double(overflow)/38+4)
        scroll.timingFunctions = [.init(name:.linear),.init(name:.easeInEaseOut),.init(name:.linear),.init(name:.easeInEaseOut)]
        scroll.repeatCount = .infinity; text.add(scroll,forKey:"title")
    }
}
