// A Music Ball — Copyright (C) 2026 harmless-bot
// Licensed under GPL-3.0-or-later with NOTICE attribution (see LICENSE / NOTICE).

import AVFoundation
import CoreImage
import ScreenCaptureKit
import SwiftUI

private enum DockVideoFrame {
    case sample(CMSampleBuffer)
    case image(CGImage)
}

/// The ball and the expanded player share the most recent frame.
@MainActor
final class DockVideoFrames: NSObject, SCStreamOutput, SCStreamDelegate {
    private let surfaces = NSHashTable<DockVideoSurface>.weakObjects()
    private var lastFrame: DockVideoFrame?
    private var stream: SCStream?
    private var capture: Task<SCStream?, Never>?
    private var region: DockVideoRegion?
    private var retryAfter = Date.distantPast
    private var liveEdge = 0
    // Keep one still for sources that have no album art, even with no live surface.
    var requestedImageEdge: Int { hasPicture ? liveEdge : max(480, liveEdge) }
    var hasPicture: Bool { lastFrame != nil }
    var stillImage: CIImage? {
        switch lastFrame {
        case .image(let image): return CIImage(cgImage: image)
        case .sample(let sample): return sample.imageBuffer.map { CIImage(cvImageBuffer: $0) }
        case nil: return nil
        }
    }
    var pictureChanged: (() -> Void)?
    var captureFailure: ((String?) -> Void)?

    fileprivate func attach(_ surface: DockVideoSurface) {
        surfaces.add(surface)
        if let lastFrame { surface.display(lastFrame) } else { surface.clear() }
        updateReaderDemand()
    }
    fileprivate func remove(_ surface: DockVideoSurface) {
        surfaces.remove(surface)
        updateReaderDemand()
    }

    fileprivate func updateReaderDemand() {
        let edge = surfaces.allObjects.map(\.preferredCaptureEdge).max() ?? 0
        guard edge != liveEdge else { return }
        liveEdge = edge
        guard let region else { return }
        if edge > 0 { show(region) } else { suspendUnusedCapture() }
    }

    private func suspendUnusedCapture() {
        guard region != nil, capture != nil, requestedImageEdge == 0 else { return }
        // A move between two faces can detach and attach in the same UI update.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.region != nil, self.requestedImageEdge == 0 else { return }
            self.stop(keepingFrame: true)
        }
    }

    private func publish(_ frame: DockVideoFrame) {
        let first = lastFrame == nil
        lastFrame = frame
        for surface in surfaces.allObjects { surface.display(frame) }
        if first {
            pictureChanged?()
            suspendUnusedCapture()
        }
    }

    func show(tabFrame: CGImage) { publish(.image(tabFrame)) }

    func show(_ next: DockVideoRegion?) {
        guard next != region || (next != nil && capture == nil && requestedImageEdge > 0 && Date() >= retryAfter) else { return }
        stop(keepingFrame: next != nil && next == region)
        guard let next else { return }
        region = next
        capture = Task { [weak self] in
            do {
                let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: false)
                try Task.checkCancellation()
                guard let self, self.region == next, let window = content.windows.first(where: { $0.windowID == next.window }),
                      abs(window.frame.width - next.windowSize.width) < 3, abs(window.frame.height - next.windowSize.height) < 3 else {
                    if !Task.isCancelled { self?.failed(next, message: nil) }
                    return nil
                }
                let config = SCStreamConfiguration()
                config.sourceRect = next.crop
                let scale = min(2, 768 / max(next.crop.width, next.crop.height))
                config.width = max(2, Int(next.crop.width * scale) / 2 * 2)
                config.height = max(2, Int(next.crop.height * scale) / 2 * 2)
                config.minimumFrameInterval = CMTime(value: 1, timescale: 24)
                config.pixelFormat = kCVPixelFormatType_32BGRA
                config.ignoreShadowsSingleWindow = true
                config.showsCursor = false
                config.capturesAudio = false
                if #available(macOS 14.2, *) { config.includeChildWindows = false }
                config.queueDepth = 3
                let stream = SCStream(filter: SCContentFilter(desktopIndependentWindow: window), configuration: config, delegate: self)
                try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: .main)
                self.stream = stream
                try await stream.startCapture()
                if !Task.isCancelled { self.captureFailure?(nil) }
                return stream
            } catch {
                if !Task.isCancelled { self?.failed(next, message: "Live picture unavailable for this window") }
                return nil
            }
        }
    }

    private func failed(_ target: DockVideoRegion, message: String?) {
        guard region == target else { return }
        capture = nil
        stream = nil
        retryAfter = Date().addingTimeInterval(2)
        clearPicture()
        captureFailure?(message)
    }

    func stop(keepingFrame: Bool = false) {
        if let capture {
            capture.cancel()
            Task {
                if let completed = await capture.value {
                    try? completed.removeStreamOutput(self, type: .screen)
                    try? await completed.stopCapture()
                }
            }
        }
        capture = nil
        stream = nil
        if !keepingFrame {
            region = nil
            clearPicture()
        }
    }

    private func clearPicture() {
        guard lastFrame != nil else { return }
        lastFrame = nil
        for surface in surfaces.allObjects { surface.clear() }
        pictureChanged?()
    }
    nonisolated func stream(_ stream: SCStream, didOutputSampleBuffer buffer: CMSampleBuffer, of type: SCStreamOutputType) {
        MainActor.assumeIsolated {
            guard self.stream === stream, buffer.isValid, type == .screen,
                  let attachments = CMSampleBufferGetSampleAttachmentsArray(buffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
                  let value = attachments.first?[.status] as? Int, SCFrameStatus(rawValue: value) == .complete,
                  CMSampleBufferGetImageBuffer(buffer) != nil else { return }
            publish(.sample(buffer))
        }
    }
    nonisolated func stream(_ stream: SCStream, didStopWithError error: Error) {
        Task { @MainActor [weak self] in
            guard let self, self.stream === stream, let region = self.region else { return }
            failed(region, message: "The video window stopped sharing its picture")
        }
    }
}

final class DockVideoSurface: NSView {
    private(set) weak var frames: DockVideoFrames?
    private var sampleLayer: AVSampleBufferDisplayLayer?
    private var hasFrame = false
    var placeholder: CGImage? {
        didSet { if !hasFrame && oldValue !== placeholder { layer?.contents = placeholder } }
    }
    var fill = false {
        didSet {
            guard oldValue != fill else { return }
            sampleLayer?.videoGravity = fill ? .resizeAspectFill : .resizeAspect
            layer?.contentsGravity = fill ? .resizeAspectFill : .resizeAspect
            frames?.updateReaderDemand()
        }
    }

    fileprivate var preferredCaptureEdge: Int {
        let scale = window?.backingScaleFactor ?? 2
        let pixels = max(bounds.width, bounds.height * (fill ? 16.0 / 9.0 : 1)) * scale
        if pixels <= 160 { return 160 }
        if pixels <= 256 { return 256 }
        return pixels <= 480 ? 480 : 640
    }

    func connect(to source: DockVideoFrames?, keepingPicture: Bool = false) {
        if frames !== source {
            frames?.remove(self)
            frames = source
            source?.attach(self)
        }
        if source == nil && !keepingPicture && hasFrame { clear() }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = true
        layer?.backgroundColor = NSColor.black.cgColor
        layer?.contentsGravity = .resizeAspect
    }
    required init?(coder: NSCoder) { nil }
    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        sampleLayer?.frame = bounds
        CATransaction.commit()
        frames?.updateReaderDemand()
    }
    fileprivate func display(_ frame: DockVideoFrame) {
        hasFrame = true
        switch frame {
        case .sample(let sample):
            let renderer = displayLayer().sampleBufferRenderer
            if renderer.status == .failed { renderer.flush() }
            if renderer.isReadyForMoreMediaData { renderer.enqueue(sample) }
        case .image(let image):
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            releaseSampleLayer()
            layer?.contents = image
            CATransaction.commit()
        }
    }
    private func displayLayer() -> AVSampleBufferDisplayLayer {
        if let sampleLayer { return sampleLayer }
        let display = AVSampleBufferDisplayLayer()
        display.frame = bounds
        display.videoGravity = fill ? .resizeAspectFill : .resizeAspect
        layer?.insertSublayer(display, at: 0)
        layer?.contents = nil
        sampleLayer = display
        return display
    }
    private func releaseSampleLayer() {
        guard let sampleLayer else { return }
        sampleLayer.sampleBufferRenderer.flush(removingDisplayedImage: true, completionHandler: nil)
        sampleLayer.removeFromSuperlayer()
        self.sampleLayer = nil
    }
    func clear() {
        hasFrame = false
        releaseSampleLayer()
        layer?.contents = placeholder
    }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

struct DockVideoPicture: NSViewRepresentable {
    let frames: DockVideoFrames?
    var fill = false
    var placeholder: CGImage?
    var active = true
    func makeNSView(context: Context) -> DockVideoSurface {
        DockVideoSurface()
    }
    func updateNSView(_ view: DockVideoSurface, context: Context) {
        view.placeholder = placeholder
        view.fill = fill
        view.connect(to: active ? frames : nil, keepingPicture: !active && frames != nil)
    }
    static func dismantleNSView(_ view: DockVideoSurface, coordinator: ()) { view.connect(to: nil) }
}
