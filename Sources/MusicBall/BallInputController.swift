// A Music Ball — Copyright (C) 2026 harmless-bot
// Licensed under GPL-3.0-or-later with NOTICE attribution (see LICENSE / NOTICE).

import AppKit

@MainActor final class BallInputController {
    weak var owner: OrbView?
    private weak var media: MediaSession?
    private weak var preferences: Preferences?
    private weak var volume: MacVolume?
    private var axis = GestureAxis.pending
    private var down = CGPoint.zero
    private var grab = CGVector.zero
    private var samples = PointerVelocity()
    private var velocity = CGVector.zero
    private var moved = false
    private var previousAngle: CGFloat = 0
    private var seekDelta: Double = 0
    private var initialSeek = 0.0
    private var hold: Task<Void,Never>?
    private var click: Task<Void,Never>?
    private var wheelX: CGFloat = 0
    private var lastWheelTime = 0.0
    private var wheelCommitted = false
    private var wheelBoundary = 0
    private var wheelGesture = TrackpadGestureState()
    private var mouseHeld = false
    private var pinch: CGFloat = 0
    var holdingPointer: Bool { mouseHeld }
    var gestureActive: Bool { mouseHeld || wheelGesture.active }

    init(owner: OrbView) { self.owner = owner }
    func bind(media: MediaSession, preferences: Preferences, volume: MacVolume?) {
        self.media = media; self.preferences = preferences; self.volume = volume
    }
    private func point(_ event: NSEvent) -> CGPoint { owner?.window?.convertPoint(toScreen:event.locationInWindow) ?? NSEvent.mouseLocation }
    private func haptic() {
        if preferences?.interaction.haptics == true { NSHapticFeedbackManager.defaultPerformer.perform(.alignment,performanceTime:.now) }
    }
    func down(_ event: NSEvent) {
        guard let owner else { return }
        click?.cancel(); hold?.cancel(); down = point(event); moved = false; seekDelta = 0; initialSeek = media?.track.position ?? 0
        mouseHeld = true; wheelGesture.end(); owner.dismissHUD(after:0)
        owner.visualGrab(true); owner.endFeedback()
        samples.reset(point:down,time:event.timestamp)
        let visualCenter = owner.window?.convertPoint(toScreen:owner.convert(CGPoint(x:owner.bounds.midX,y:owner.bounds.midY),to:nil)) ?? down
        let anchor = owner.movementAnchor?() ?? visualCenter
        grab = CGVector(dx:down.x-anchor.x,dy:down.y-anchor.y)
        let radius = hypot(down.x-visualCenter.x,down.y-visualCenter.y), rim = radius > owner.bounds.width*0.34
        previousAngle = atan2(down.y-visualCenter.y,down.x-visualCenter.x)
        if event.modifierFlags.contains(.shift), preferences?.interaction.slingshot == true { axis = .slingshot }
        else if rim && event.modifierFlags.contains(.command) { axis = .seek }
        else { axis = .move }
        owner.window?.makeFirstResponder(owner)
        if axis == .move && !rim && preferences?.interaction.longPressControls == true {
            hold = Task { [weak self] in
                try? await Task.sleep(for:.milliseconds(430))
                guard !Task.isCancelled, let self, !self.moved else { return }
                self.axis = .quick; self.haptic(); self.owner?.onQuick?()
            }
        }
    }
    func drag(_ event: NSEvent) {
        guard let owner else { return }
        let p = point(event), dx = p.x-down.x, dy = p.y-down.y
        samples.append(point:p,time:event.timestamp); velocity = samples.velocity(at:event.timestamp)
        if !moved && hypot(dx,dy) < 5 { return }
        moved = true; hold?.cancel()
        if axis == .quick { axis = .move }
        switch axis {
        case .move:
            owner.visualDrag(velocity)
            owner.onDrag?(CGPoint(x:p.x-grab.dx,y:p.y-grab.dy),false)
        case .slingshot:
            owner.rubberBand(CGVector(dx:GestureMath.rubber(dx,limit:38),dy:GestureMath.rubber(dy,limit:38)))
            owner.showHUD(symbol:"arrow.up.right",text:"Throw",progress:min(1,hypot(dx,dy)/150))
        case .seek:
            let center = owner.window?.convertPoint(toScreen:owner.convert(CGPoint(x:owner.bounds.midX,y:owner.bounds.midY),to:nil)) ?? down
            let angle = atan2(p.y-center.y,p.x-center.x)
            seekDelta -= Double(GestureMath.angleDelta(angle,previousAngle))/(Double.pi*2)*60
            previousAngle = angle
            let target = max(0,min(media?.track.duration ?? 0,initialSeek+seekDelta))
            owner.showHUD(symbol:"goforward",text:formatTime(target),progress:(media?.track.duration ?? 0) > 0 ? target/(media?.track.duration ?? 1) : 0)
        default: break
        }
    }
    func up(_ event: NSEvent) {
        mouseHeld = false
        hold?.cancel(); guard let owner else { return }
        owner.visualGrab(false)
        let p = point(event), dx = p.x-down.x, dy = p.y-down.y
        velocity = samples.velocity(at:event.timestamp)
        switch axis {
        case .move where moved:
            owner.onDrag?(CGPoint(x:p.x-grab.dx,y:p.y-grab.dy),true)
            owner.visualRelease(velocity); owner.onRelease?(velocity)
        case .slingshot where moved:
            let launch = CGVector(dx:-dx*6,dy:-dy*6)
            owner.visualRelease(launch); owner.onRelease?(launch)
        case .seek where moved: media?.seek(initialSeek+seekDelta)
        default:
            if !moved && axis != .quick {
                if event.clickCount == 2 { click?.cancel(); owner.onDoubleClick?() }
                else if event.clickCount == 1 {
                    click = Task { [weak owner] in
                        try? await Task.sleep(for: .seconds(NSEvent.doubleClickInterval))
                        guard !Task.isCancelled else { return }
                        owner?.onClick?()
                    }
                }
            }
        }
        owner.rubberBand(.zero); owner.visualRelease(.zero); owner.dismissHUD(after:700)
        axis = .pending; moved = false
    }
    private func skip(_ count: Int) {
        guard let media else { return }
        Task { for _ in 0..<abs(count) { count > 0 ? media.next() : media.previous(); if abs(count) > 1 { try? await Task.sleep(for:.milliseconds(180)) } } }
    }
    private func showVolume() {
        guard let owner, let volume else { return }
        let symbol = volume.level == 0 ? "speaker.slash.fill" : volume.level < 0.34 ? "speaker.wave.1.fill" : volume.level < 0.67 ? "speaker.wave.2.fill" : "speaker.wave.3.fill"
        owner.showHUD(symbol:symbol,text:volume.writable ? "\(Int((volume.level*100).rounded()))%" : "Fixed",progress:volume.level)
    }
    func scroll(_ event: NSEvent) {
        guard let owner, !mouseHeld else { return }
        let wasActive = wheelGesture.active
        guard wheelGesture.accept(phase:event.phase,momentum:event.momentumPhase,time:event.timestamp) else {
            if event.momentumPhase.isEmpty { owner.rubberBand(.zero); owner.endFeedback(); owner.dismissHUD(after:700) }
            return
        }
        if event.phase.contains(.began) || !wasActive || (event.phase.isEmpty && wheelGesture.axis == .pending) {
            wheelX = 0; wheelCommitted = false; wheelBoundary = 0
        }
        let precise = event.hasPreciseScrollingDeltas
        let interval = max(0.008,event.timestamp-lastWheelTime); lastWheelTime = event.timestamp
        let scrollX = GestureMath.horizontalScroll(event.scrollingDeltaX,inverted:event.isDirectionInvertedFromDevice)
        let scrollY = GestureMath.physicalScroll(event.scrollingDeltaY,inverted:event.isDirectionInvertedFromDevice)
        let lockedAxis = precise ? wheelGesture.add(dx:scrollX,dy:scrollY) : .volume
        if lockedAxis == .pending { return }
        if lockedAxis == .track {
            guard event.momentumPhase.isEmpty, !wheelCommitted else { return }
            wheelX += scrollX
            owner.rubberBand(CGVector(dx:GestureMath.rubber(wheelX),dy:0))
            owner.showHUD(symbol:wheelX < 0 ? "forward.end.fill" : "backward.end.fill",text:wheelX < 0 ? "Next" : "Previous",progress:min(1,abs(wheelX)/45))
            if abs(wheelX) > 45 {
                let count = preferences?.interaction.multiSkip == true && abs(scrollX)/interval > 1900 ? 3 : 1
                skip(wheelX < 0 ? count : -count); wheelCommitted = true; haptic(); owner.rubberBand(.zero)
            }
        } else if lockedAxis == .volume {
            let local = owner.convert(event.locationInWindow,from:nil)
            let rim = hypot(local.x-owner.bounds.midX,local.y-owner.bounds.midY) > owner.bounds.width*0.38
            if rim && event.modifierFlags.contains(.command) {
                media?.seek((media?.track.position ?? 0)+Double(scrollY)*0.2)
                owner.showHUD(symbol:"goforward",text:formatTime(media?.track.position ?? 0),progress:0)
            } else {
                let previous = volume?.level
                volume?.adjust(Double(scrollY)*(precise ? 0.0035 : 0.025)*(event.modifierFlags.contains(.option) ? 0.2 : 1)*(preferences?.interaction.sensitivity ?? 1))
                if let level = volume?.level, previous != level, level == 0 || level == 1 { haptic() }
                if let volume, volume.writable {
                    let boundary = GestureMath.volumeBoundary(level:volume.level,delta:scrollY)
                    let fresh = boundary != 0 && boundary != wheelBoundary
                    if fresh || boundary == 0 { wheelBoundary = boundary }
                    owner.volumeFeedback(level:volume.level,horizontal:scrollX,boundary:wheelBoundary)
                }
                showVolume()
            }
        }
        if event.phase.contains(.ended) || event.phase.isEmpty { owner.rubberBand(.zero); owner.endFeedback(); if event.phase.isEmpty { wheelGesture.end() } }
        owner.dismissHUD(after:700)
    }
    func magnify(_ event: NSEvent) {
        if event.phase.contains(.began) { pinch = 0 }; pinch += event.magnification
        if pinch > 0.12 { owner?.onPinch?(true); pinch = 0 }
        if pinch < -0.12 { owner?.onPinch?(false); pinch = 0 }
    }
    func pressure(_ event: NSEvent) { if event.stage == 2 && !moved && preferences?.interaction.longPressControls == true { hold?.cancel(); axis = .quick; owner?.onQuick?(); haptic() } }
    func key(_ event: NSEvent) -> Bool {
        guard let character = event.charactersIgnoringModifiers else { return false }
        if event.keyCode == 53 { cancel(); if let escape = owner?.onEscape { escape() } else { owner?.onPinch?(false) }; return true }
        if event.modifierFlags.contains(.command) {
            if character == "c" { media?.copyLink(atCurrentTime:event.modifierFlags.contains(.shift)); return true }
            if character == "b" && event.modifierFlags.contains(.shift) { if let preferences { media?.bookmark(preferences) }; return true }
        }
        switch event.keyCode {
        case 49: media?.togglePlay(); owner?.playbackPulse()
        case 36: owner?.onDoubleClick?()
        case 123: skip(-1)
        case 124: skip(1)
        case 125: volume?.adjust(event.modifierFlags.contains(.option) ? -0.01 : -0.05); showVolume()
        case 126: volume?.adjust(event.modifierFlags.contains(.option) ? 0.01 : 0.05); showVolume()
        default:
            if let value = Int(character), (1...5).contains(value) { media?.seek((media?.track.duration ?? 0)*Double(value-1)/5) }
            else if character == "m" { volume?.set((volume?.level ?? 0) > 0 ? 0 : 0.5); showVolume() }
            else { return false }
        }
        owner?.dismissHUD(after:700); return true
    }
    func cancel() { hold?.cancel(); click?.cancel(); axis = .pending; moved = false; mouseHeld = false; wheelGesture.end(); owner?.visualGrab(false); owner?.rubberBand(.zero); owner?.endFeedback(); owner?.dismissHUD(after:0) }
}
