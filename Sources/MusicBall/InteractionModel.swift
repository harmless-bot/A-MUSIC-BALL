// A Music Ball — Copyright (C) 2026 harmless-bot
// Licensed under GPL-3.0-or-later with NOTICE attribution (see LICENSE / NOTICE).

import AppKit

enum PhysicsFeel: String, Codable, CaseIterable {
    case snappy = "Snappy", bouncy = "Bouncy", heavy = "Heavy"
    var damping: CGFloat { self == .bouncy ? 12 : self == .heavy ? 35 : 26 }
    var stiffness: CGFloat { self == .bouncy ? 250 : 400 }
    var mass: CGFloat { self == .heavy ? 2.5 : 0.8 }
    var drag: Double { self == .bouncy ? 3.4 : self == .heavy ? 5.8 : 4.7 }
    var restitution: Double { self == .bouncy ? 0.72 : self == .heavy ? 0.35 : 0.52 }
}
enum ArtTransition: String, Codable, CaseIterable { case dissolve = "Dissolve", slide = "Slide", iris = "Iris", spring = "Spring", ink = "Ink", wipe = "Wipe" }

struct InteractionSettings: Codable {
    var feel = PhysicsFeel.snappy
    var bounce = true
    var haptics = true
    var sensitivity = 1.0
    var slingshot = true
    var multiSkip = false
    var ghost = true
    var stealth = false
    var pauseOnDisconnect = false
    var advancedSafari = false
    var longPressControls = false
}
struct AppearanceSettings: Codable {
    var transition = ArtTransition.dissolve
    var idleBreathing = true
    var gestureMotion = true
    var cursorFollow = false
    var liquidColors = LiquidColors.electric
    var liquidIntensity = 0.82
    var artworkLayout = ArtworkLayout.full
    var auraEnabled = false
    var auraStrength = 0.50
    var colorFlow = 1.0
    var videoIslandBackground = false
    var staticBallArtwork = false
    enum CodingKeys: String, CodingKey { case transition, idleBreathing, gestureMotion, cursorFollow, liquidColors, liquidIntensity, artworkLayout, auraEnabled, auraStrength, colorFlow, videoIslandBackground, staticBallArtwork }
    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy:CodingKeys.self)
        transition = try c.decodeIfPresent(ArtTransition.self,forKey:.transition) ?? .dissolve
        idleBreathing = try c.decodeIfPresent(Bool.self,forKey:.idleBreathing) ?? true
        gestureMotion = try c.decodeIfPresent(Bool.self,forKey:.gestureMotion) ?? true
        cursorFollow = try c.decodeIfPresent(Bool.self,forKey:.cursorFollow) ?? false
        liquidColors = try c.decodeIfPresent(LiquidColors.self,forKey:.liquidColors) ?? .electric
        artworkLayout = try c.decodeIfPresent(ArtworkLayout.self,forKey:.artworkLayout) ?? .full
        auraEnabled = try c.decodeIfPresent(Bool.self,forKey:.auraEnabled) ?? false
        videoIslandBackground = try c.decodeIfPresent(Bool.self, forKey: .videoIslandBackground) ?? false
        staticBallArtwork = try c.decodeIfPresent(Bool.self, forKey: .staticBallArtwork) ?? false
        let aura = try c.decodeIfPresent(Double.self,forKey:.auraStrength) ?? 0.5
        auraStrength = aura.isFinite ? min(0.8,max(0.15,aura)) : 0.5
        let flow = try c.decodeIfPresent(Double.self,forKey:.colorFlow) ?? 1
        colorFlow = flow.isFinite ? min(2.2,max(0.5,flow)) : 1
        let intensity = try c.decodeIfPresent(Double.self,forKey:.liquidIntensity) ?? 0.82
        liquidIntensity = intensity.isFinite ? min(1,max(0.35,intensity)) : 0.82
    }
}

enum GestureAxis { case pending, track, volume, move, seek, slingshot, quick }
struct TrackpadGestureState {
    private(set) var axis = GestureAxis.pending
    private(set) var active = false
    private var x: CGFloat = 0
    private var y: CGFloat = 0
    private var timestamp = 0.0
    mutating func begin() { axis = .pending; x = 0; y = 0; active = true }
    mutating func end() { active = false }
    /// Momentum and terminal events never produce a command or a different HUD.
    /// A phased gesture keeps its axis through pauses, until the fingers lift.
    mutating func accept(phase: NSEvent.Phase, momentum: NSEvent.Phase, time: Double) -> Bool {
        guard momentum.isEmpty else { return false }
        if phase.contains(.ended) || phase.contains(.cancelled) { end(); return false }
        if phase.contains(.began) || !active || (phase.isEmpty && time-timestamp > 0.5) { begin() }
        timestamp = time
        return true
    }
    mutating func add(dx: CGFloat, dy: CGFloat) -> GestureAxis {
        x += dx; y += dy
        if axis == .pending { axis = GestureMath.axis(dx:x,dy:y) }
        return axis
    }
}
struct GestureMath {
    static func physicalScroll(_ delta: CGFloat, inverted: Bool) -> CGFloat { inverted ? -delta : delta }
    static func horizontalScroll(_ delta: CGFloat, inverted: Bool) -> CGFloat { inverted ? delta : -delta }
    static func axis(dx: CGFloat, dy: CGFloat, threshold: CGFloat = 8) -> GestureAxis {
        guard hypot(dx,dy) >= threshold else { return .pending }
        return abs(dx) > abs(dy)*1.15 ? .track : abs(dy) > abs(dx)*1.15 ? .volume : .pending
    }
    static func rubber(_ delta: CGFloat, limit: CGFloat = 20) -> CGFloat { limit*tanh(delta/45) }
    static func volume(initial: Double, delta: CGFloat, fine: Bool, sensitivity: Double) -> Double {
        min(1,max(0,initial+Double(delta)/140*sensitivity*(fine ? 0.2 : 1)))
    }
    static func volumeBoundary(level: Double, delta: CGFloat) -> Int {
        level <= 0 && delta < 0 ? -1 : level >= 1 && delta > 0 ? 1 : 0
    }
    static func commit(distance: CGFloat, velocity: CGFloat, diameter: CGFloat) -> Bool {
        abs(distance) > diameter*0.45 || (abs(distance) > 12 && abs(velocity) > 650)
    }
    static func angleDelta(_ current: CGFloat, _ previous: CGFloat) -> CGFloat {
        var value = current-previous
        while value > .pi { value -= 2 * .pi }; while value < -.pi { value += 2 * .pi }
        return value
    }
}
struct PointerVelocity {
    private var values: [(CGPoint,Double)] = []
    mutating func reset(point: CGPoint, time: Double) { values = [(point,time)] }
    mutating func append(point: CGPoint, time: Double) {
        values.append((point,time)); values = Array(values.suffix(5))
    }
    func velocity(at time: Double) -> CGVector {
        guard let last = values.last, time-last.1 < 0.12,
              let first = values.first, last.1-first.1 > 0.005 else { return .zero }
        let dt = last.1-first.1
        let raw = CGVector(dx:(last.0.x-first.0.x)/dt,dy:(last.0.y-first.0.y)/dt)
        let speed = hypot(raw.dx,raw.dy), cap: CGFloat = 2200
        let scale = speed > cap ? cap/speed : 1
        return CGVector(dx:raw.dx*scale,dy:raw.dy*scale)
    }
}

struct BallFlight {
    var point: CGPoint
    var velocity: CGVector
    var settled = false
    mutating func step(dt: Double, bounds: CGRect, feel: PhysicsFeel, bounce: Bool) -> CGVector {
        guard !settled else { return .zero }
        let speed = hypot(velocity.dx,velocity.dy)
        let decay = exp(-(feel.drag + Double(speed)*0.0007)*dt)
        velocity.dx *= decay; velocity.dy *= decay
        point.x += velocity.dx*dt; point.y += velocity.dy*dt
        var normal = CGVector.zero
        if point.x < bounds.minX || point.x > bounds.maxX {
            point.x = min(bounds.maxX,max(bounds.minX,point.x)); normal.dx = velocity.dx > 0 ? -1 : 1
            velocity.dx = bounce ? -velocity.dx*feel.restitution : 0
        }
        if point.y < bounds.minY || point.y > bounds.maxY {
            point.y = min(bounds.maxY,max(bounds.minY,point.y)); normal.dy = velocity.dy > 0 ? -1 : 1
            velocity.dy = bounce ? -velocity.dy*feel.restitution : 0
        }
        if hypot(velocity.dx,velocity.dy) < 7 {
            velocity = .zero; point.x = (point.x*2).rounded()/2; point.y = (point.y*2).rounded()/2; settled = true
        }
        return normal
    }
}

/// Shared usable edges are portals; only exterior edges receive ball-radius inset.
/// Dock gaps and staggered display corners remain collision walls.
enum FlightGeometry {
    static func bounds(in screen: CGRect, screens: [CGRect], at point: CGPoint, margin: CGFloat) -> CGRect {
        var left = screen.minX+margin, right = screen.maxX-margin
        var bottom = screen.minY+margin, top = screen.maxY-margin
        for neighbor in screens where neighbor != screen {
            let lowY = max(screen.minY,neighbor.minY)+margin
            let highY = min(screen.maxY,neighbor.maxY)-margin
            let lowX = max(screen.minX,neighbor.minX)+margin
            let highX = min(screen.maxX,neighbor.maxX)-margin
            if point.y >= lowY && point.y <= highY {
                if abs(neighbor.maxX-screen.minX) <= 1 { left = screen.minX-margin }
                if abs(neighbor.minX-screen.maxX) <= 1 { right = screen.maxX+margin }
            }
            if point.x >= lowX && point.x <= highX {
                if abs(neighbor.maxY-screen.minY) <= 1 { bottom = screen.minY-margin }
                if abs(neighbor.minY-screen.maxY) <= 1 { top = screen.maxY+margin }
            }
        }
        return CGRect(x:left,y:bottom,width:max(0,right-left),height:max(0,top-bottom))
    }
}
