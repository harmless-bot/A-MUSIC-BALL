// A Music Ball — Copyright (C) 2026 harmless-bot
// Licensed under GPL-3.0-or-later with NOTICE attribution (see LICENSE / NOTICE).

import AppKit
import Combine

enum PaletteMode: String, CaseIterable { case album = "Current album", playlist = "Playlist flow", monochrome = "Monochrome" }
enum BallStyle: String, CaseIterable { case cover = "Cover", elastic = "Elastic", liquid = "Liquid", sphere = "Sphere" }
enum BallMotion: String, CaseIterable { case float = "Float", breathe = "Breathe", drift = "Drift", sway = "Sway", vinyl = "Vinyl" }

/// The open player's look. Both are kept; switch in settings.
enum PlayerDesign: String, CaseIterable { case island = "Dynamic Island", notch = "Notch", halo = "Halo disc" }

@MainActor final class Preferences: ObservableObject {
    @Published var motion: Bool { didSet { save() } }
    @Published var style: BallStyle { didSet { save() } }
    @Published var motionPattern: BallMotion { didSet { save() } }
    @Published var liveAudioMotion: Bool { didSet { save() } }
    @Published var interaction: InteractionSettings { didSet { save() } }
    @Published var appearance: AppearanceSettings { didSet { save() } }
    @Published var speed: Double { didSet { save() } }
    @Published var softness: Double { didSet { save() } }
    @Published var momentum: Bool { didSet { save() } }
    @Published var diameter: Double { didSet { save() } }
    @Published var paletteMode: PaletteMode { didSet { save() } }
    @Published var pinned: Bool { didSet { save() } }
    @Published var hideWhenIdle: Bool { didSet { save() } }
    @Published var bookmarks: [Bookmark] { didSet { save() } }
    @Published var notes: [TrackNote] { didSet { save() } }
    @Published var history: [RecentTrack] { didSet { save() } }
    @Published var queuedLinks: [String] { didSet { save() } }
    @Published var playerDesign: PlayerDesign { didSet { save() } }
    private let defaults: UserDefaults
    let listening: ListeningLedger
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        listening = ListeningLedger(defaults:defaults)
        // The rejected overlay library has no retained selection or preset data.
        if !defaults.bool(forKey: "sphereRendererInstalled") {
            for key in ["effect", "automatic", "intensity", "favorites", "speed"] { defaults.removeObject(forKey: key) }
            defaults.set(true, forKey: "motion")
            defaults.set(true, forKey: "sphereRendererInstalled")
        }
        playerDesign = PlayerDesign(rawValue: defaults.string(forKey: "playerDesign") ?? "") ?? .island
        motion = defaults.object(forKey: "motion") as? Bool ?? true
        style = BallStyle(rawValue: defaults.string(forKey: "ballStyle") ?? "") ?? .cover
        motionPattern = BallMotion(rawValue:defaults.string(forKey:"motionPattern") ?? "") ?? .float
        liveAudioMotion = defaults.bool(forKey:"liveAudioMotion")
        interaction = defaults.data(forKey:"interaction").flatMap { try? JSONDecoder().decode(InteractionSettings.self,from:$0) } ?? InteractionSettings()
        appearance = defaults.data(forKey:"appearance").flatMap { try? JSONDecoder().decode(AppearanceSettings.self,from:$0) } ?? AppearanceSettings()
        speed = min(2, max(0.5, defaults.object(forKey: "rotationSpeed") as? Double ?? 1))
        softness = min(0.10, max(0.02, defaults.object(forKey: "softness") as? Double ?? 0.06))
        momentum = defaults.object(forKey: "momentum") as? Bool ?? true
        diameter = min(180, max(40, defaults.object(forKey: "diameter") as? Double ?? 64))
        paletteMode = PaletteMode(rawValue: defaults.string(forKey: "palette") ?? "") ?? .album
        pinned = defaults.bool(forKey: "pinned")
        hideWhenIdle = defaults.bool(forKey: "hideIdle")
        bookmarks = (defaults.data(forKey: "bookmarks").flatMap { try? JSONDecoder().decode([Bookmark].self, from: $0) }) ?? []
        notes = (defaults.data(forKey:"notes").flatMap { try? JSONDecoder().decode([TrackNote].self,from:$0) }) ?? []
        history = (defaults.data(forKey:"history").flatMap { try? JSONDecoder().decode([RecentTrack].self,from:$0) }) ?? []
        queuedLinks = (defaults.stringArray(forKey:"queuedLinks") ?? []).filter { YouTubeLink.videoID($0) != nil }
    }
    var reducedMotion: Bool { !motion || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    private func save() {
        defaults.set(playerDesign.rawValue, forKey: "playerDesign")
        defaults.set(motion, forKey: "motion")
        defaults.set(style.rawValue, forKey: "ballStyle")
        defaults.set(motionPattern.rawValue,forKey:"motionPattern")
        defaults.set(liveAudioMotion,forKey:"liveAudioMotion")
        defaults.set(try? JSONEncoder().encode(interaction),forKey:"interaction")
        defaults.set(try? JSONEncoder().encode(appearance),forKey:"appearance")
        defaults.set(min(2, max(0.5, speed)), forKey: "rotationSpeed")
        defaults.set(min(0.10, max(0.02, softness)), forKey: "softness")
        defaults.set(momentum, forKey: "momentum")
        defaults.set(min(180, max(40, diameter)), forKey: "diameter")
        defaults.set(paletteMode.rawValue, forKey: "palette")
        defaults.set(pinned, forKey: "pinned")
        defaults.set(hideWhenIdle, forKey: "hideIdle")
        defaults.set(try? JSONEncoder().encode(bookmarks), forKey: "bookmarks")
        defaults.set(try? JSONEncoder().encode(notes),forKey:"notes")
        defaults.set(try? JSONEncoder().encode(history),forKey:"history")
        defaults.set(queuedLinks,forKey:"queuedLinks")
    }
}

struct Bookmark: Codable, Identifiable {
    let id: UUID
    let title: String
    let artist: String
    let seconds: Double
    let url: String?
    let saved: Date
}
