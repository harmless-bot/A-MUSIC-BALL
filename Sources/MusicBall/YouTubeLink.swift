// A Music Ball — Copyright (C) 2026 harmless-bot
// Licensed under GPL-3.0-or-later with NOTICE attribution (see LICENSE / NOTICE).

import AppKit

enum YouTubeLink {
    static func open(_ url: URL) {
        guard let safari = NSWorkspace.shared.urlForApplication(withBundleIdentifier:"com.apple.Safari") else { return }
        NSWorkspace.shared.open([url],withApplicationAt:safari,configuration:NSWorkspace.OpenConfiguration())
    }
    static func dropped(_ raw: String) -> [URL] {
        var seen = Set<String>()
        return raw.split(whereSeparator: { $0.isWhitespace }).compactMap {
            guard let url = canonical(String($0)), seen.insert(url.absoluteString).inserted else { return nil }; return url
        }.prefix(50).map { $0 }
    }
    static func safeWebURL(_ raw: String) -> URL? {
        guard let parts = URLComponents(string: raw),
              let scheme = parts.scheme?.lowercased(), ["https", "http"].contains(scheme),
              let host = parts.host, !host.isEmpty,
              parts.user == nil, parts.password == nil else { return nil }
        return parts.url
    }
    static func videoID(_ raw: String) -> String? {
        guard let parts = URLComponents(string:raw), parts.scheme?.lowercased() == "https",
              let host = parts.host?.lowercased(), parts.user == nil, parts.password == nil else { return nil }
        let id: String?
        if host == "youtu.be" { id = parts.path.split(separator:"/").first.map(String.init) }
        else if host == "youtube.com" || host.hasSuffix(".youtube.com") {
            let path = parts.path.split(separator:"/")
            if parts.path == "/watch" { id = parts.queryItems?.first(where: { $0.name == "v" })?.value }
            else if path.count == 2 && ["shorts","embed","live"].contains(String(path[0])) { id = String(path[1]) }
            else { id = nil }
        } else { return nil }
        guard let id, id.range(of:"^[A-Za-z0-9_-]{11}$",options:.regularExpression) != nil else { return nil }
        return id
    }
    static func canonical(_ raw: String, at seconds: Double? = nil) -> URL? {
        guard let id = videoID(raw) else { return nil }
        var parts = URLComponents(string:"https://www.youtube.com/watch")!
        parts.queryItems = [URLQueryItem(name:"v",value:id)]
        if let seconds, seconds.isFinite { parts.queryItems?.append(URLQueryItem(name:"t",value:"\(Int(max(0,seconds)))s")) }
        return parts.url
    }
    /// Largest first: 1280×720 (not every video has it), then 640×480, then 480×360.
    static func thumbnails(_ raw: String) -> [URL] {
        guard let id = videoID(raw) else { return [] }
        return ["maxresdefault","sddefault","hqdefault"].compactMap { URL(string:"https://i.ytimg.com/vi/\(id)/\($0).jpg") }
    }
    static func thumbnail(_ raw: String) -> URL? {
        videoID(raw).flatMap { URL(string:"https://i.ytimg.com/vi/\($0)/hqdefault.jpg") }
    }
    static func mix(_ raw: String) -> URL? {
        guard let id = videoID(raw) else { return nil }
        var parts = URLComponents(string:"https://www.youtube.com/watch")!
        parts.queryItems = [URLQueryItem(name:"v",value:id),URLQueryItem(name:"list",value:"RD"+id),URLQueryItem(name:"start_radio",value:"1")]
        return parts.url
    }
    static func search(_ query: String) -> URL {
        var parts = URLComponents(string:"https://www.youtube.com/results")!
        parts.queryItems = [URLQueryItem(name:"search_query",value:query)]
        return parts.url!
    }
}
