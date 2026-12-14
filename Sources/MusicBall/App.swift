// A Music Ball — Copyright (C) 2026 harmless-bot
// Licensed under GPL-3.0-or-later with NOTICE attribution (see LICENSE / NOTICE).

import AppKit
import SwiftUI
import Combine
import QuartzCore

@MainActor final class BallPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    let media = MediaSession()
    let preferences = Preferences()
    let volume = MacVolume()
    let audio = SafariAudio()
    private var panel: BallPanel!
    private var stage: MorphStageView!
    private var studio: NSWindow?
    private var status: NSStatusItem!
    private var subscriptions: Set<AnyCancellable> = []
    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var trackingMenus = Set<ObjectIdentifier>()
    private var coasting = false
    private var flight: BallFlight?
    private var flightLink: CADisplayLink?
    private var flightTime = 0.0
    private var observedTrackKey = ""
    private var ghosting = false
    private var audioWanted = false
    private var sleeping = false
    private var awaitingWakeSnapshot = false
    private var screen: NSScreen { NSScreen.main ?? NSScreen.screens[0] }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        installAppMenu()
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        status.button?.image = NSImage(systemSymbolName: "circle.circle", accessibilityDescription: "Music Ball")
        status.button?.toolTip = "Music Ball · Show floating ball"
        let statusMenu = menu()
        statusMenu.delegate = self
        status.menu = statusMenu
        panel = BallPanel(contentRect: CGRect(x: 0, y: 0, width: 640, height: 560), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.title = "Floating Music Ball"
        panel.isReleasedWhenClosed = false; panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = false
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.level = .mainMenu + 3
        panel.collectionBehavior = [.canJoinAllSpaces, .canJoinAllApplications, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.acceptsMouseMovedEvents = true
        stage = MorphStageView(frame: CGRect(origin: .zero, size: panel.frame.size), media: media, preferences: preferences, volume: volume,audio:audio)
        audio.onEnvelope = { [weak self] value in self?.stage?.orb.react(value) }
        audio.canStart = { [weak self] in self?.canCaptureAudio == true }
        panel.contentView = stage
        stage.openStudio = { [weak self] in self?.showStudio() }
        stage.reveal = { [weak self] in self?.revealBall() }
        stage.onDrag = { [weak self] point, finished in self?.drag(point, finished: finished) }
        stage.onIslandDrag = { [weak self] point,finished in self?.dragIsland(point,finished:finished) }
        stage.orb.onRelease = { [weak self] velocity in self?.coast(velocity) }
        stage.orb.onGrab = { [weak self] in self?.stopFlight() }
        stage.onPrepareExpand = { [weak self] in
            guard let self else { return }
            self.stopFlight()
        }
        stage.onMenu = { [weak self] in self?.menu() ?? NSMenu() }
        stage.onGeometryChange = { [weak self] in self?.updateMousePassThrough(); self?.syncAudio() }
        media.onUpdate = { [weak self] in self?.refresh() }
        media.onSnapshot = { [weak self] track in
            guard let self, !self.sleeping else { return }
            self.awaitingWakeSnapshot = false; self.preferences.listening.observe(track)
        }
        media.$error.removeDuplicates().compactMap { $0 }.sink { [weak self] _ in self?.stage?.orb.errorFeedback(); self?.preferences.listening.suspend() }.store(in:&subscriptions)
        let workspaceNotifications = NSWorkspace.shared.notificationCenter
        workspaceNotifications.publisher(for: NSWorkspace.activeSpaceDidChangeNotification).sink { [weak self] _ in
            self?.media.video.desktopDidChange()
            self?.updateMousePassThrough()
        }.store(in: &subscriptions)
        workspaceNotifications.publisher(for:NSWorkspace.willSleepNotification).sink { [weak self] _ in
            guard let self else { return }; self.sleeping = true; self.audioWanted = false; self.media.video.stop(); self.audio.stop(); self.preferences.listening.suspend(); self.stopFlight()
        }.store(in:&subscriptions)
        workspaceNotifications.publisher(for:NSWorkspace.didWakeNotification).sink { [weak self] _ in
            guard let self else { return }; self.sleeping = false; self.awaitingWakeSnapshot = true; self.preferences.listening.suspend(); self.media.reconnect(); self.media.video.start()
        }.store(in:&subscriptions)
        preferences.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { self?.refresh() }
        }.store(in: &subscriptions)
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .sink { [weak self] _ in self?.placeWindows() }.store(in: &subscriptions)
        NotificationCenter.default.publisher(for: Notification.Name.NSProcessInfoPowerStateDidChange)
            .sink { [weak self] _ in self?.refresh() }.store(in: &subscriptions)
        NotificationCenter.default.publisher(for: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: NSWorkspace.shared)
            .sink { [weak self] _ in self?.refresh() }.store(in: &subscriptions)
        NotificationCenter.default.publisher(for:NSWindow.didChangeOcclusionStateNotification,object:panel)
            .sink { [weak self] _ in self?.syncAudio() }.store(in:&subscriptions)
        NotificationCenter.default.publisher(for: NSMenu.didBeginTrackingNotification)
            .sink { [weak self] note in self?.menuTrackingChanged(note, open: true) }.store(in: &subscriptions)
        NotificationCenter.default.publisher(for: NSMenu.didEndTrackingNotification)
            .sink { [weak self] note in self?.menuTrackingChanged(note, open: false) }.store(in: &subscriptions)
        // Event-driven hit testing lets clicks pass through the unused transparent canvas.
        let pointerEvents: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDown, .rightMouseDown, .otherMouseDown, .leftMouseDragged, .scrollWheel, .flagsChanged]
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: pointerEvents) { [weak self] event in
            Task { @MainActor in self?.handlePointer(event) }
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: pointerEvents.union([.keyDown, .leftMouseUp])) { [weak self] event in
            self?.handlePointer(event, localEvent: true); return event
        }
        let defaults = UserDefaults.standard
        if defaults.object(forKey: "ballX") != nil {
            panel.setFrameOrigin(CGPoint(x: defaults.double(forKey: "ballX") - panel.frame.width/2, y: defaults.double(forKey: "ballY") - panel.frame.height/2))
        } else {
            panel.setFrameOrigin(CGPoint(x:screen.visibleFrame.maxX-CGFloat(preferences.diameter)/2-20-panel.frame.width/2,y:screen.visibleFrame.midY-panel.frame.height/2))
        }
        placeWindows(); refresh(); panel.orderFrontRegardless(); updateMousePassThrough()
        media.start()
        media.video.start()
        if CommandLine.arguments.contains("--show-player") { stage.expand(); panel.makeKeyAndOrderFront(nil) }
        if CommandLine.arguments.contains("--show-studio") { showStudio() }
    }
    func applicationWillTerminate(_ notification: Notification) {
        stopFlight()
        preferences.listening.suspend()
        media.video.stop()
        audio.stop()
        media.stop()
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
    }
    func refresh() {
        guard stage != nil else { return }
        if media.track.available, media.track.playing, observedTrackKey != media.track.key {
            observedTrackKey = media.track.key
            let recent = RecentTrack(key:media.track.key,title:media.track.title,artist:media.track.artist,url:media.safari?.url)
            preferences.history = [recent] + preferences.history.filter { $0.key != recent.key }.prefix(99)
        }
        if media.advancedSafari != preferences.interaction.advancedSafari { media.advancedSafari = preferences.interaction.advancedSafari }
        panel.sharingType = preferences.interaction.stealth ? .none : .readOnly
        let showPanel = studio?.isVisible != true && !(preferences.hideWhenIdle && !media.track.available)
        stage.setPanelPresented(showPanel)
        stage.refresh()
        syncAudio()
        if !showPanel {
            if panel.isVisible { panel.orderOut(nil) }
        } else if !panel.isVisible { panel.orderFrontRegardless() }
    }
    private func syncAudio() {
        guard panel != nil else { return }
        let wanted = canCaptureAudio
        if wanted != audioWanted { audioWanted = wanted; wanted ? audio.start() : audio.stop() }
    }
    private var canCaptureAudio: Bool {
        panel != nil && !sleeping && !awaitingWakeSnapshot && stage.orb.showsAnimatedArtwork && preferences.liveAudioMotion && media.track.playing && media.track.bundle == "com.apple.Safari" && !preferences.reducedMotion && panel.occlusionState.contains(.visible)
    }
    func placeWindows() {
        guard panel != nil else { return }
        let rect = panel.frame
        let current = NSScreen.screens.first { $0.frame.contains(CGPoint(x:rect.midX,y:rect.midY)) } ?? screen
        panel.setFrame(clamp(rect, on: current), display: true)
    }
    private func clamp(_ rect: CGRect, on screen: NSScreen, expanded: Bool? = nil) -> CGRect {
        let point = CGPoint(x:rect.midX,y:rect.midY)
        let safe = flightBounds(on:screen,at:point)
        let x = min(max(rect.midX,safe.minX),safe.maxX)
        let y = min(max(rect.midY,safe.minY),safe.maxY)
        return CGRect(x:x-rect.width/2,y:y-rect.height/2,width:rect.width,height:rect.height)
    }
    private func drag(_ point: CGPoint, finished: Bool) {
        if coasting { stopFlight() }
        if stage.expanded { stage.collapse() }
        panel.setFrameOrigin(CGPoint(x: point.x - panel.frame.width/2, y: point.y - panel.frame.height/2)); panel.orderFrontRegardless()
        if finished {
            panel.setFrame(clamp(panel.frame, on: NSScreen.screens.first { $0.frame.contains(point) } ?? screen), display: true)
            UserDefaults.standard.set(panel.frame.midX, forKey: "ballX")
            UserDefaults.standard.set(panel.frame.midY, forKey: "ballY")
            updateMousePassThrough()
        }
    }
    private func dragIsland(_ point: CGPoint, finished: Bool) {
        stopFlight()
        let target = NSScreen.screens.first { $0.frame.contains(point) } ?? panel.screen ?? screen
        let safe = target.visibleFrame.insetBy(dx:12,dy:12)
        let x = min(max(point.x,safe.minX+stage.expandedWidth/2),safe.maxX-stage.expandedWidth/2)
        let y = min(max(point.y,safe.minY+stage.expandedHeight/2),safe.maxY-stage.expandedHeight/2)
        panel.setFrameOrigin(CGPoint(x:x-panel.frame.width/2,y:y-panel.frame.height/2))
        stage.relayoutExpanded()
        panel.orderFrontRegardless()
        if finished { savePlacement() }
    }
    private func coast(_ velocity: CGVector) {
        stopFlight()
        guard preferences.momentum, !preferences.reducedMotion, hypot(velocity.dx,velocity.dy) > 80 else { savePlacement(); return }
        let magnitude = hypot(velocity.dx,velocity.dy), scale = magnitude > 2200 ? 2200/magnitude : 1
        flight = BallFlight(point:CGPoint(x:panel.frame.midX,y:panel.frame.midY),velocity:CGVector(dx:velocity.dx*scale,dy:velocity.dy*scale))
        coasting = true
        flightTime = CACurrentMediaTime()
        let link = panel.displayLink(target: self, selector: #selector(stepFlight(_:)))
        link.preferredFrameRateRange = (panel.screen ?? screen).ballFrameRate
        flightLink = link
        link.add(to: .main, forMode: .common)
    }
    private func flightBounds(on screen: NSScreen, at point: CGPoint) -> CGRect {
        FlightGeometry.bounds(in:screen.visibleFrame,screens:NSScreen.screens.map(\.visibleFrame),at:point,margin:CGFloat(preferences.diameter)/2+5)
    }
    @objc private func stepFlight(_ link: CADisplayLink) {
        guard var current = flight else { stopFlight(); return }
        let now = link.targetTimestamp, dt = min(0.04,max(0.001,now-flightTime)); flightTime = now
        let candidate = CGPoint(x:current.point.x+current.velocity.dx*dt,y:current.point.y+current.velocity.dy*dt)
        let target = NSScreen.screens.first { $0.frame.contains(candidate) } ?? NSScreen.screens.first { $0.frame.contains(current.point) } ?? screen
        let impact = current.step(dt:dt,bounds:flightBounds(on:target,at:current.point),feel:preferences.interaction.feel,bounce:preferences.interaction.bounce)
        panel.setFrameOrigin(CGPoint(x:current.point.x-panel.frame.width/2,y:current.point.y-panel.frame.height/2))
        if impact != .zero {
            stage.orb.impact(impact)
            if preferences.interaction.haptics { NSHapticFeedbackManager.defaultPerformer.perform(.levelChange,performanceTime:.now) }
        }
        flight = current
        if current.settled { stopFlight(); savePlacement() }
    }
    private func stopFlight() { flightLink?.invalidate(); flightLink = nil; flight = nil; coasting = false }
    private func savePlacement() {
        UserDefaults.standard.set(panel.frame.midX,forKey:"ballX"); UserDefaults.standard.set(panel.frame.midY,forKey:"ballY"); updateMousePassThrough()
    }
    private func menuTrackingChanged(_ notification: Notification, open: Bool) {
        guard let menu = notification.object as? NSMenu else { return }
        if open { trackingMenus.insert(ObjectIdentifier(menu)) } else { trackingMenus.remove(ObjectIdentifier(menu)) }
        stage.presentation.holdControls(.menu, !trackingMenus.isEmpty)
        if trackingMenus.isEmpty { updateMousePassThrough() }
    }

    private func handlePointer(_ event: NSEvent, localEvent: Bool = false) {
        guard panel != nil else { return }
        if event.type == .keyDown {
            if event.window === panel { stage.presentation.activity() }
            return
        }
        if event.type == .leftMouseUp {
            if stage.presentation.isScrubbing {
                DispatchQueue.main.async { [weak self] in self?.updateMousePassThrough() }
            }
            return
        }
        if event.type == .flagsChanged {
            let value = preferences.interaction.ghost && event.modifierFlags.contains([.command,.option])
            if ghosting != value {
                ghosting = value
                NSAnimationContext.runAnimationGroup { context in context.duration = preferences.reducedMotion ? 0 : 0.18; panel.animator().alphaValue = value ? 0.15 : 1 }
                updateMousePassThrough()
            }
            return
        }
        if ghosting { panel.ignoresMouseEvents = true; return }
        let global = event.window?.convertPoint(toScreen: event.locationInWindow) ?? NSEvent.mouseLocation
        let local = CGPoint(x: global.x - panel.frame.minX, y: global.y - panel.frame.minY)
        let inside = stage.containsVisible(local)
        let mouseDown = event.type == .leftMouseDown || event.type == .rightMouseDown || event.type == .otherMouseDown
        if inside { stage.presentation.activity() }
        if mouseDown, stage.expanded, !inside, trackingMenus.isEmpty, !preferences.pinned {
            // A volume popover and native menus have their own windows.
            if !localEvent || event.window === panel { stage.collapse() }
        }
        if event.type == .mouseMoved || (event.type == .leftMouseDragged && !stage.orb.holdingPointer && !stage.presentation.isScrubbing) {
            panel.ignoresMouseEvents = !inside
        }
        if event.type == .mouseMoved {
            if stage.expanded { stage.presentation.holdControls(.hover, inside) }
            stage.hover(inside); stage.followCursor(local,inside:inside)
        }
    }
    private func updateMousePassThrough() {
        guard panel != nil else { return }
        let p = NSEvent.mouseLocation
        panel.ignoresMouseEvents = ghosting || !stage.containsVisible(CGPoint(x: p.x - panel.frame.minX, y: p.y - panel.frame.minY))
    }
    @objc func revealBall() {
        stopFlight()
        preferences.hideWhenIdle = false
        stage.collapse(); studio?.close()
        let rect = panel.frame
        panel.setFrameOrigin(CGPoint(x: screen.visibleFrame.maxX-CGFloat(preferences.diameter)/2-20-rect.width/2, y: screen.visibleFrame.midY-rect.height/2))
        panel.orderFrontRegardless(); updateMousePassThrough()
    }
    @objc func togglePlayer() {
        stage.expanded ? stage.collapse() : stage.expand()
        if stage.expanded { panel.makeKeyAndOrderFront(nil) }
    }
    @objc func showStudio() {
        stage.collapse()
        stage.setPanelPresented(false)
        if studio == nil {
            let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 760, height: 590), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
            window.title = "Music Ball"; window.titlebarAppearsTransparent = true
            window.backgroundColor = NSColor(white: 0.055, alpha: 1); window.isReleasedWhenClosed = false
            window.minSize = CGSize(width: 700, height: 520); window.delegate = self
            window.contentView = NSHostingView(rootView: StudioView(media: media, preferences: preferences, revealBall: { [weak self] in self?.revealBall() }))
            window.center(); studio = window
        }
        NSApp.activate(ignoringOtherApps: true); studio?.makeKeyAndOrderFront(nil); panel.orderOut(nil)
    }
    func windowWillClose(_ notification: Notification) { studio?.contentView = nil; studio = nil; refresh() }
    @objc func closeCurrent() { if stage.expanded { stage.collapse() } else { studio?.close() } }
    @objc func quit() { NSApp.terminate(nil) }
    @objc func reconnect() { media.reconnect(); media.video.rescan() }
    @objc private func showAccessibilityAccess() {
        if !AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary) {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
        }
    }
    @objc private func showCaptureAccess() {
        if !CGRequestScreenCaptureAccess() {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
        }
    }
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        populateMenu(menu)
    }
    private func menu() -> NSMenu {
        let result = NSMenu()
        populateMenu(result)
        return result
    }
    private func populateMenu(_ menu: NSMenu) {
        let title = NSMenuItem(title: media.track.available ? media.track.title : "Music Ball", action: nil, keyEquivalent: ""); title.isEnabled = false; menu.addItem(title)
        func add(_ title: String, _ action: Selector, _ key: String = "") { let item = NSMenuItem(title: title, action: action, keyEquivalent: key); item.target = self; menu.addItem(item) }
        add("Show floating ball", #selector(revealBall), "b")
        add("Expand player", #selector(togglePlayer), "p")
        add("Ball settings…", #selector(showStudio), ",")
        if let message = media.video.message {
            let item = NSMenuItem(title: message, action: nil, keyEquivalent: "")
            item.isEnabled = false
            menu.addItem(item)
        }
        if !AXIsProcessTrusted() { add("Allow Accessibility for live video…", #selector(showAccessibilityAccess)) }
        if !CGPreflightScreenCaptureAccess() { add("Allow Screen Recording for live video…", #selector(showCaptureAccess)) }
        menu.addItem(.separator()); add("Reconnect playback", #selector(reconnect))
        menu.addItem(.separator()); add("Quit Music Ball", #selector(quit), "q")
    }
    private func installAppMenu() {
        let main = NSMenu(), item = NSMenuItem(), submenu = NSMenu(title: "Music Ball")
        for (title, action, key) in [("Show floating ball", #selector(revealBall), "b"), ("Expand player", #selector(togglePlayer), "p"), ("Ball settings…", #selector(showStudio), ","), ("Close window", #selector(closeCurrent), "w"), ("Quit Music Ball", #selector(quit), "q")] {
            let entry = NSMenuItem(title: title, action: action, keyEquivalent: key); entry.target = self; submenu.addItem(entry)
        }
        item.submenu = submenu; main.addItem(item); NSApp.mainMenu = main
    }
}

@main struct MusicBallMain {
    @MainActor static func main() {
        let app = NSApplication.shared
        if CommandLine.arguments.contains("--self-test") { Diagnostics.run(); return }
        if CommandLine.arguments.contains("--benchmark-audio") { Diagnostics.benchmarkAudio(); return }
        if let index = CommandLine.arguments.firstIndex(of: "--render-motion"), CommandLine.arguments.count > index+2 {
            let style = CommandLine.arguments.count > index+3 ? BallStyle(rawValue:CommandLine.arguments[index+3]) ?? .cover : .cover
            let layout = CommandLine.arguments.count > index+4 ? ArtworkLayout(rawValue:CommandLine.arguments[index+4]) ?? .full : .full
            do { try Diagnostics.renderMotion(input: CommandLine.arguments[index+1], output: CommandLine.arguments[index+2], style:style,layout:layout) }
            catch { fputs("Motion rendering failed: \(error)\n", stderr) }
            return
        }
        let delegate = AppDelegate(); app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}
