// A Music Ball — Copyright (C) 2026 harmless-bot
// Licensed under GPL-3.0-or-later with NOTICE attribution (see LICENSE / NOTICE).

import AppKit
import ApplicationServices

enum DockWindowSystem {
    private typealias WindowIDFunction = @convention(c) (AXUIElement, UnsafeMutablePointer<CGWindowID>) -> AXError
    // When the OS exports the mapping, use it to distinguish windows with identical titles and bounds.
    // AX reads and actions still require the user's Accessibility permission.
    private static let windowIDFunction: WindowIDFunction? = {
        guard let handle = dlopen(nil, RTLD_LAZY), let symbol = dlsym(handle, "_AXUIElementGetWindow") else { return nil }
        return unsafeBitCast(symbol, to: WindowIDFunction.self)
    }()

    static func attribute<T>(_ element: AXUIElement, _ name: String) -> T? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value as? T
    }

    static func windowID(_ element: AXUIElement) -> CGWindowID? {
        var id: CGWindowID = 0
        guard windowIDFunction?(element, &id) == .success, id != 0 else { return nil }
        return id
    }

    static func bounds(_ window: AXUIElement) -> CGRect? {
        guard let position: AXValue = attribute(window, kAXPositionAttribute),
              let size: AXValue = attribute(window, kAXSizeAttribute) else { return nil }
        var location = CGPoint.zero
        var dimensions = CGSize.zero
        guard AXValueGetValue(position, .cgPoint, &location), AXValueGetValue(size, .cgSize, &dimensions) else { return nil }
        return CGRect(origin: location, size: dimensions)
    }

    static func raise(_ window: AXUIElement, in app: NSRunningApplication) -> Bool {
        var pid: pid_t = 0
        guard AXUIElementGetPid(window, &pid) == .success, pid == app.processIdentifier else { return false }
        if attribute(window, kAXMinimizedAttribute) == true {
            guard AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanFalse) == .success else { return false }
        }
        _ = AXUIElementSetAttributeValue(window, kAXMainAttribute as CFString, kCFBooleanTrue)
        guard AXUIElementPerformAction(window, kAXRaiseAction as CFString) == .success else { return false }
        return app.activate()
    }

    static func reveal(_ app: NSRunningApplication, document: URL?) -> Bool {
        let application = AXUIElementCreateApplication(app.processIdentifier)
        let windows: [AXUIElement] = attribute(application, kAXWindowsAttribute) ?? []
        let documents = windows.compactMap { window -> (AXUIElement, URL)? in
            guard let raw: String = attribute(window, kAXDocumentAttribute), let url = URL(string: raw) else { return nil }
            return (window, url)
        }
        // Music and other process-wide players have one playback session and no document windows.
        if documents.isEmpty, document?.isFileURL != true { return app.activate() }
        let matches = documents.filter { _, url in
            guard let document else { return true }
            return document.isFileURL ? url.standardizedFileURL == document.standardizedFileURL : url == document
        }
        guard matches.count == 1 else { return false }
        return raise(matches[0].0, in: app)
    }
}
