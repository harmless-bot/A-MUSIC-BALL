// A Music Ball — Copyright (C) 2026 harmless-bot
// Licensed under GPL-3.0-or-later with NOTICE attribution (see LICENSE / NOTICE).

import AppKit

struct YouTubeQueueItem: Codable, Identifiable {
    var id: String { url }
    var title: String
    var url: String
    var thumbnail: String?
}
struct SafariSnapshot: Codable {
    var url: String
    var volume: Double
    var rate: Double
    var muted: Bool
    var fullscreen: Bool
    var queue: [YouTubeQueueItem]
}
enum SafariBridge {
    static func quoted(_ string: String) -> String {
        let sanitized = String(string.unicodeScalars.filter { $0.value >= 0x20 && $0.value != 0x7F })
        let data = try! JSONSerialization.data(withJSONObject:[sanitized],options:[.fragmentsAllowed,.withoutEscapingSlashes])
        let literal = String(decoding:data,as:UTF8.self)
        return String(literal.dropFirst().dropLast())
    }
    static func run(_ javascript: String, title: String) async -> String? {
        let code = """
        with timeout of 4 seconds
        tell application "Safari"
            set selectedTab to missing value
            set fallbackTab to missing value
            set candidateCount to 0
            repeat with w in windows
                repeat with t in tabs of w
                    set u to URL of t
                    if u is not missing value then
                        if u contains "youtube.com/watch" or u contains "youtube.com/shorts/" or u contains "youtu.be/" then
                            set fallbackTab to t
                            set candidateCount to candidateCount + 1
                            set tabTitle to name of t
                            if tabTitle is not missing value then
                                if tabTitle contains \(quoted(title)) then set selectedTab to t
                            end if
                        end if
                    end if
                end repeat
            end repeat
            if selectedTab is missing value and candidateCount is 1 then set selectedTab to fallbackTab
            if selectedTab is missing value then return ""
            return do JavaScript \(quoted(javascript)) in selectedTab
        end tell
        end timeout
        """
        return await AppleEvents.run(code)
    }
    static func snapshot(title: String) async -> SafariSnapshot? {
        let script = """
        (() => {
          if (!/(^|\\.)youtube\\.com$/.test(location.hostname)) return '';
          const video = document.querySelector('video'); if (!video) return '';
          const queue = Array.from(document.querySelectorAll('ytd-playlist-panel-video-renderer')).slice(0,100).map(el => {
            const link = el.querySelector('a#wc-endpoint'), image = el.querySelector('img');
            return { title:el.querySelector('#video-title')?.textContent?.trim() || '', url:link?.href || '', thumbnail:image?.src || null };
          }).filter(item => item.url && item.title);
          return JSON.stringify({ url:location.href, volume:video.volume, muted:video.muted, rate:video.playbackRate, fullscreen:!!document.fullscreenElement, queue });
        })()
        """
        guard let value = await run(script,title:title), let data = value.data(using:.utf8) else { return nil }
        return try? JSONDecoder().decode(SafariSnapshot.self,from:data)
    }
    static func command(_ command: String, value: Double = 0, title: String) async -> Bool {
        guard value.isFinite else { return false }
        let script: String
        switch command {
        case "next": script = "const b=document.querySelector('.ytp-next-button'); if(!b || b.getAttribute('aria-disabled')==='true')return ''; b.click()"
        case "previous": script = "const b=document.querySelector('.ytp-prev-button'); if(!b || b.getAttribute('aria-disabled')==='true')return ''; b.click()"
        case "rate": script = "v.playbackRate = Math.max(0.25,Math.min(3,\(value)))"
        case "pitch": script = "v.preservesPitch = \(value > 0 ? "true" : "false")"
        case "volume": script = "v.volume = Math.max(0,Math.min(1,\(value))); v.muted = false"
        case "seek": script = "v.currentTime = Math.max(0,Math.min(v.duration,\(value)))"
        case "loop": script = "v.loop = \(value > 0 ? "true" : "false")"
        case "pause": script = "v.pause()"
        case "play": script = "v.play()"
        default: return false
        }
        return await run("(() => { const v=document.querySelector('video'); if(!v || !/(^|\\.)youtube\\.com$/.test(location.hostname))return ''; \(script); return 'ok'; })()",title:title) == "ok"
    }
}

struct LyricLine: Identifiable, Equatable { var id: Int; var time: Double; var text: String }
struct LyricsResult { var lines: [LyricLine]; var plain: String }
actor LyricsService {
    private var cache: [String:LyricsResult] = [:]
    static func parse(_ value: String) -> [LyricLine] {
        let regex = try! NSRegularExpression(pattern:"\\[(\\d+):(\\d+(?:\\.\\d+)?)\\](.*)")
        return value.split(separator:"\n").enumerated().compactMap { index, raw in
            let line = String(raw), range = NSRange(line.startIndex...,in:line)
            guard let match = regex.firstMatch(in:line,range:range),
                  let minuteRange = Range(match.range(at:1),in:line), let secondRange = Range(match.range(at:2),in:line), let textRange = Range(match.range(at:3),in:line),
                  let minute = Double(line[minuteRange]), let second = Double(line[secondRange]) else { return nil }
            return LyricLine(id:index,time:minute*60+second,text:String(line[textRange]).trimmingCharacters(in:.whitespaces))
        }.sorted { $0.time < $1.time }
    }
    func fetch(_ track: Track) async -> LyricsResult? {
        if let existing = cache[track.key] { return existing }
        var components = URLComponents(string:"https://lrclib.net/api/search")!
        let title = track.title.replacingOccurrences(of:"(?i)(official|lyrical|lyrics|video|audio|slowed|reverb|\\(.*?\\)|\\[.*?\\])",with:"",options:.regularExpression).components(separatedBy:"|")[0].trimmingCharacters(in:.whitespaces)
        components.queryItems = [URLQueryItem(name:"q",value:title)]
        guard let url = components.url else { return nil }
        var request = URLRequest(url:url); request.timeoutInterval = 8; request.setValue("MusicBall/1.6.0",forHTTPHeaderField:"User-Agent")
        guard let (data,response) = try? await URLSession.shared.data(for:request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              data.count <= 2 * 1024 * 1024,
              let results = try? JSONSerialization.jsonObject(with:data) as? [[String:Any]] else { return nil }
        let matching = results.filter { abs(($0["duration"] as? Double ?? 0)-track.duration) < max(25,track.duration*0.1) }
        guard let best = matching.min(by:{ abs(($0["duration"] as? Double ?? 0)-track.duration) < abs(($1["duration"] as? Double ?? 0)-track.duration) }) else { return nil }
        let result = LyricsResult(lines:Self.parse(best["syncedLyrics"] as? String ?? ""),plain:best["plainLyrics"] as? String ?? "")
        guard !result.lines.isEmpty || !result.plain.isEmpty else { return nil }
        cache[track.key] = result; if cache.count > 40 { cache.removeValue(forKey:cache.keys.first!) }; return result
    }
}
