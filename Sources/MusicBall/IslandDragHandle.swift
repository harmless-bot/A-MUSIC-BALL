// A Music Ball — Copyright (C) 2026 harmless-bot
// Licensed under GPL-3.0-or-later with NOTICE attribution (see LICENSE / NOTICE).

import AppKit
import SwiftUI

/// Only the title region owns dragging; transport, menus and seeking stay interactive.
struct IslandDragHandle: NSViewRepresentable {
    var anchor: () -> CGPoint
    var move: (CGPoint, Bool) -> Void
    func makeNSView(context: Context) -> IslandDragView { IslandDragView() }
    func updateNSView(_ view: IslandDragView, context: Context) {
        view.anchor = anchor; view.move = move
    }
}
final class IslandDragView: NSView {
    var anchor: () -> CGPoint = { .zero }
    var move: (CGPoint, Bool) -> Void = { _,_ in }
    private var start: CGPoint?
    private var origin = CGPoint.zero
    private var dragged = false
    override init(frame: NSRect) {
        super.init(frame:frame)
        toolTip = "Drag to move player"
        setAccessibilityElement(false)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds,cursor:.openHand) }
    override func mouseDown(with event: NSEvent) {
        start = NSEvent.mouseLocation; origin = anchor(); dragged = false
    }
    override func mouseDragged(with event: NSEvent) {
        guard let start else { return }
        let point = NSEvent.mouseLocation
        guard dragged || hypot(point.x-start.x,point.y-start.y) > 3 else { return }
        dragged = true; NSCursor.closedHand.set()
        move(CGPoint(x:origin.x+point.x-start.x,y:origin.y+point.y-start.y),false)
    }
    override func mouseUp(with event: NSEvent) {
        if dragged, let start {
            let point = NSEvent.mouseLocation
            move(CGPoint(x:origin.x+point.x-start.x,y:origin.y+point.y-start.y),true)
        }
        start = nil; dragged = false; NSCursor.openHand.set()
    }
}
