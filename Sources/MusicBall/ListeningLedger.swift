// A Music Ball — Copyright (C) 2026 harmless-bot
// Licensed under GPL-3.0-or-later with NOTICE attribution (see LICENSE / NOTICE).

import AppKit
import Combine
import SwiftUI

struct ListeningAccumulator {
    var totals: [String:Double] = [:]
    private var active = false
    private var last: (uptime: Double, date: Date)?
    static func key(_ date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year,.month,.day],from:date)
        return String(format:"%04d-%02d-%02d",parts.year ?? 0,parts.month ?? 0,parts.day ?? 0)
    }
    mutating func sample(playing: Bool, uptime: Double, date: Date, calendar: Calendar = .current) {
        defer { active = playing; last = (uptime,date) }
        guard let last, active else { return }
        let elapsed = uptime-last.uptime, wall = date.timeIntervalSince(last.date)
        // A delayed/suspended process or clock adjustment must not add invented listening.
        guard elapsed > 0, elapsed <= 45, abs(wall-elapsed) < 2 else { return }
        let midnight = calendar.startOfDay(for:date)
        let beforeMidnight = max(0,min(elapsed,midnight.timeIntervalSince(last.date)))
        if beforeMidnight > 0 { totals[Self.key(last.date,calendar:calendar),default:0] += beforeMidnight }
        if elapsed-beforeMidnight > 0 { totals[Self.key(date,calendar:calendar),default:0] += elapsed-beforeMidnight }
        for old in totals.keys.sorted().dropLast(35) { totals.removeValue(forKey:old) }
    }
}

@MainActor final class ListeningLedger: ObservableObject {
    @Published private(set) var totals: [String:Double]
    @Published var enabled: Bool { didSet { defaults.set(enabled,forKey:"listeningEnabled"); if !enabled { suspend() } } }
    private var accumulator = ListeningAccumulator()
    private let defaults: UserDefaults
    private var timer: Timer?
    private var playing = false
    init(defaults: UserDefaults) {
        self.defaults = defaults
        enabled = defaults.object(forKey:"listeningEnabled") as? Bool ?? true
        totals = (defaults.dictionary(forKey:"listeningTotals") ?? [:]).compactMapValues {
            guard let n = ($0 as? NSNumber)?.doubleValue, n.isFinite, n >= 0, n <= 86400 else { return nil }; return n
        }
        accumulator.totals = totals
    }
    deinit { timer?.invalidate() }
    func observe(_ track: Track) {
        let active = enabled && track.available && track.playing && track.rate > 0 && track.bundle == "com.apple.Safari"
        record(playing:active)
        playing = active
        if active, timer == nil {
            let next = Timer(timeInterval:15,repeats:true) { [weak self] _ in Task { @MainActor in self?.tick() } }
            timer = next; RunLoop.main.add(next,forMode:.common)
        } else if !active { timer?.invalidate(); timer = nil; persist() }
    }
    private func tick() { record(playing:playing && enabled); persist() }
    private func record(playing: Bool) {
        accumulator.sample(playing:playing,uptime:ProcessInfo.processInfo.systemUptime,date:Date())
        if totals != accumulator.totals { totals = accumulator.totals }
    }
    func suspend() { record(playing:false); playing = false; timer?.invalidate(); timer = nil; persist() }
    func reset() {
        accumulator = ListeningAccumulator(); totals = [:]
        record(playing:playing && enabled); persist()
    }
    private func persist() { defaults.set(totals,forKey:"listeningTotals") }
}

struct ListeningPane: View {
    @ObservedObject var ledger: ListeningLedger
    @ObservedObject var media: MediaSession
    private var days: [Date] { (0..<7).compactMap { Calendar.current.date(byAdding:.day,value:-$0,to:Date()) }.reversed() }
    var body: some View {
        VStack(alignment:.leading,spacing:6) {
            HStack {
                Text("Today").foregroundStyle(BallUI.secondary)
                Spacer()
                Text(formatTime(ledger.totals[ListeningAccumulator.key(Date()),default:0]))
                    .font(.system(size:18,weight:.semibold,design:.monospaced)).contentTransition(.numericText())
            }
            HStack(alignment:.bottom,spacing:8) {
                ForEach(days,id:\.self) { day in
                    let seconds = ledger.totals[ListeningAccumulator.key(day),default:0]
                    VStack(spacing:4) {
                        RoundedRectangle(cornerRadius:2).fill(Color.white.opacity(0.65))
                            .frame(height:max(2,28*seconds/max(60,days.map { ledger.totals[ListeningAccumulator.key($0),default:0] }.max() ?? 60)))
                        Text(day,format:.dateTime.weekday(.narrow)).font(.system(size:8)).foregroundStyle(BallUI.secondary)
                    }.frame(maxWidth:.infinity).accessibilityElement(children:.ignore)
                        .accessibilityLabel(day.formatted(date:.abbreviated,time:.omitted)+", "+formatTime(seconds))
                }
            }.frame(height:42,alignment:.bottom)
            HStack {
                Toggle("Count Safari playback",isOn:$ledger.enabled).toggleStyle(.checkbox)
                Spacer()
                Button("Reset",action:ledger.reset).controlSize(.small).help("Clear local listening totals")
            }
            Text("Playback time on this Mac. Pauses and sleep are excluded.").font(.system(size:8)).foregroundStyle(BallUI.secondary)
        }.onChange(of:ledger.enabled) { _, enabled in if enabled { ledger.observe(media.track) } }
    }
}
