// A Music Ball — Copyright (C) 2026 harmless-bot
// Licensed under GPL-3.0-or-later with NOTICE attribution (see LICENSE / NOTICE).

import AppKit
import ScreenCaptureKit
import CoreMedia
import Accelerate
import Combine

struct AudioEnvelope: Equatable {
    var rms: Float = 0
    var bass: Float = 0
    var mid: Float = 0
    var high: Float = 0
    var onset: Float = 0
    var estimatedBPM: Double?
    var dbFS: Double { rms > 0 ? max(-90,20*log10(Double(rms))) : -90 }
    static let silent = AudioEnvelope()
}

/// Processes actual PCM only. No timer, demo or metadata-derived signal exists.
final class PCMAnalyzer {
    private let count = 1024
    private let setup = vDSP_create_fftsetup(10,FFTRadix(kFFTRadix2))
    private var previous = AudioEnvelope.silent
    private var input = [Float](repeating:0,count:1024)
    private var real = [Float](repeating:0,count:512)
    private var imaginary = [Float](repeating:0,count:512)
    private var powers = [Float](repeating:0,count:512)
    private let window = (0..<1024).map { Float(0.5-0.5*cos(2*Double.pi*Double($0)/1023)) }
    deinit { if let setup { vDSP_destroy_fftsetup(setup) } }
    func reset() { previous = .silent }
    func analyze(_ samples: [Float], sampleRate: Double) -> AudioEnvelope {
        guard samples.count >= count, sampleRate.isFinite, (8000...192000).contains(sampleRate), let setup else { previous = .silent; return .silent }
        let start = samples.count-count
        for i in 0..<count { let value = samples[start+i]; input[i] = value.isFinite ? value : 0 }
        var rms: Float = 0
        vDSP_rmsqv(input,1,&rms,vDSP_Length(count))
        guard rms.isFinite, rms > 0.00001 else { previous = .silent; return .silent }
        input.withUnsafeMutableBufferPointer { samples in
            vDSP_vmul(samples.baseAddress!,1,window,1,samples.baseAddress!,1,vDSP_Length(count))
        }
        real.withUnsafeMutableBufferPointer { r in
            imaginary.withUnsafeMutableBufferPointer { i in
                var split = DSPSplitComplex(realp:r.baseAddress!,imagp:i.baseAddress!)
                input.withUnsafeBufferPointer { source in
                    source.baseAddress!.withMemoryRebound(to:DSPComplex.self,capacity:count/2) { packed in
                        vDSP_ctoz(packed,2,&split,1,vDSP_Length(count/2))
                    }
                }
                vDSP_fft_zrip(setup,&split,1,10,FFTDirection(FFT_FORWARD))
                vDSP_zvmags(&split,1,&powers,1,vDSP_Length(count/2))
            }
        }
        // The packed DC/Nyquist entry is not a normal frequency bin.
        powers[0] = 0
        func band(_ low: Double, _ high: Double) -> Float {
            let a = max(1,Int(low*Double(count)/sampleRate)), b = min(count/2-1,Int(high*Double(count)/sampleRate))
            guard b >= a else { return 0 }
            return sqrt(powers[a...b].reduce(0,+))/Float(count)
        }
        func smooth(_ target: Float, _ old: Float) -> Float { old+(target-old)*(target > old ? 0.6 : 0.18) }
        let next = AudioEnvelope(rms:rms,bass:smooth(band(30,250),previous.bass),mid:smooth(band(250,2500),previous.mid),high:smooth(band(2500,12000),previous.high))
        previous = next; return next
    }
}

struct PCMWindow {
    private var samples = [Float](repeating:0,count:1024)
    private var cursor = 0
    private(set) var count = 0
    mutating func reset() { cursor = 0; count = 0 }
    mutating func append(_ source: UnsafePointer<Float>, frames: Int, stride: Int) {
        guard frames > 0, stride > 0 else { return }
        for i in max(0,frames-1024)..<frames {
            samples[cursor] = source[i*stride]; cursor = (cursor+1)&1023
            count = min(1024,count+1)
        }
    }
    func copy(into destination: inout [Float]) {
        guard count == 1024 else { return }
        if destination.count != 1024 { destination = [Float](repeating:0,count:1024) }
        for i in 0..<1024 { destination[i] = samples[(cursor+i)&1023] }
    }
}

/// Adaptive energy-rise detection. Reports observed attacks, never extrapolated beats.
/// Tempo is withheld unless five recent intervals agree; it is not a downbeat clock.
struct AudioOnsetDetector {
    private var baseline: Float = 0
    private var previous: Float = 0
    private var lastSample: Double?
    private var lastHit: Double?
    private var intervals: [Double] = []
    mutating func reset() { self = AudioOnsetDetector() }
    mutating func process(_ input: AudioEnvelope, at time: Double) -> AudioEnvelope {
        guard time.isFinite else { reset(); return input }
        let energy = max(input.bass,input.rms*0.35)
        guard energy.isFinite, input.rms > 0.0001 else { reset(); return input }
        guard let lastSample, time > lastSample, time-lastSample < 0.4 else {
            reset(); baseline = energy; previous = energy; self.lastSample = time; return input
        }
        var result = input
        let rising = energy-previous
        let threshold = max(0.012,baseline*0.55)
        if rising > threshold, energy > baseline*1.35, lastHit.map({ time-$0 >= 0.22 }) ?? true {
            result.onset = min(1,rising/max(0.025,baseline*2))
            if let lastHit {
                let interval = time-lastHit
                if (0.28...1.25).contains(interval) { intervals.append(interval); intervals = Array(intervals.suffix(8)) }
                else { intervals = [] }
            }
            lastHit = time
        }
        if let lastHit, time-lastHit > 2 { intervals = [] }
        if intervals.count >= 5 {
            let median = intervals.sorted()[intervals.count/2]
            let consistent = intervals.filter { abs($0-median) <= median*0.12 }
            if consistent.count >= 5, consistent.count >= intervals.count-1 {
                result.estimatedBPM = 60/(consistent.reduce(0,+)/Double(consistent.count))
            }
        }
        baseline += (energy-baseline)*Float(1-exp(-(time-lastSample)*3))
        previous = energy; self.lastSample = time
        return result
    }
}

private final class SafariAudioOutput: NSObject, SCStreamOutput, @unchecked Sendable {
    var onEnvelope: ((AudioEnvelope) -> Void)?
    private let analyzer = PCMAnalyzer()
    private var last = 0.0
    private var pending = PCMWindow()
    private var snapshot = [Float](repeating:0,count:1024)
    private let bufferMemory = UnsafeMutableRawPointer.allocate(byteCount:4096,alignment:16)
    private var onsets = AudioOnsetDetector()
    private var sampleRate = 0.0
    deinit { bufferMemory.deallocate() }
    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .audio, sampleBuffer.isValid,
              let format = sampleBuffer.formatDescription,
              let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(format)?.pointee,
              asbd.mFormatID == kAudioFormatLinearPCM, asbd.mBitsPerChannel == 32,
              asbd.mFormatFlags & kAudioFormatFlagIsFloat != 0 else { return }
        var needed = 0
        CMSampleBufferGetAudioBufferListWithRetainedBlockBuffer(sampleBuffer,bufferListSizeNeededOut:&needed,bufferListOut:nil,bufferListSize:0,blockBufferAllocator:nil,blockBufferMemoryAllocator:nil,flags:0,blockBufferOut:nil)
        guard needed > 0, needed <= 4096 else { return }
        let list = bufferMemory.bindMemory(to:AudioBufferList.self,capacity:1)
        var retained: CMBlockBuffer?
        guard CMSampleBufferGetAudioBufferListWithRetainedBlockBuffer(sampleBuffer,bufferListSizeNeededOut:nil,bufferListOut:list,bufferListSize:needed,blockBufferAllocator:nil,blockBufferMemoryAllocator:nil,flags:0,blockBufferOut:&retained) == noErr else { return }
        let buffers = UnsafeMutableAudioBufferListPointer(list)
        // Analyze an actual channel rather than summing stereo into phase cancellation.
        guard let first = buffers.first, let data = first.mData else { return }
        let channels = max(1,Int(first.mNumberChannels)), values = Int(first.mDataByteSize)/MemoryLayout<Float>.size
        let frames = min(4096,values/channels)
        guard frames > 0 else { return }
        let pointer = data.assumingMemoryBound(to:Float.self)
        if sampleRate != asbd.mSampleRate { pending.reset(); analyzer.reset(); onsets.reset(); sampleRate = asbd.mSampleRate }
        pending.append(pointer,frames:frames,stride:channels)
        let now = ProcessInfo.processInfo.systemUptime
        if pending.count >= 1024 && now-last >= (ProcessInfo.processInfo.isLowPowerModeEnabled ? 0.1 : 0.05) {
            pending.copy(into:&snapshot)
            last = now; onEnvelope?(onsets.process(analyzer.analyze(snapshot,sampleRate:asbd.mSampleRate),at:now))
        }
        withExtendedLifetime(retained) {}
    }
}

private final class SafariAudioDelegate: NSObject, SCStreamDelegate, @unchecked Sendable {
    var onStop: (() -> Void)?
    func stream(_ stream: SCStream, didStopWithError error: Error) { onStop?() }
}

@MainActor final class SafariAudio: ObservableObject {
    @Published private(set) var running = false
    @Published private(set) var status = "Live Safari audio is off."
    @Published private(set) var envelope = AudioEnvelope.silent
    var onEnvelope: ((AudioEnvelope) -> Void)?
    var canStart: (() -> Bool)?
    private var stream: SCStream?
    private var output: SafariAudioOutput?
    private var observer: SafariAudioDelegate?
    private var operation: Task<Void,Never>?
    private var token = UUID()
    private var watchdog: Timer?
    private var lastSample = 0.0
    private let queue = DispatchQueue(label:"musicball.safari.audio",qos:.userInitiated)
    func requestAccess() {
        _ = CGRequestScreenCaptureAccess()
        status = "After allowing Music Ball in Screen & System Audio Recording, press Retry."
    }
    func start() {
        guard stream == nil, operation == nil else { return }
        guard canStart?() != false else { status = "Play Safari audio with the flat ball visible to connect."; return }
        guard CGPreflightScreenCaptureAccess() else { status = "Allow Music Ball in macOS Screen & System Audio Recording, then Retry."; return }
        let generation = UUID(); token = generation; status = "Connecting Safari audio…"
        operation = Task {
            defer { if token == generation { operation = nil } }
            do {
                let content = try await SCShareableContent.excludingDesktopWindows(true,onScreenWindowsOnly:false)
                guard !Task.isCancelled, token == generation else { return }
                guard let display = content.displays.first,
                      let safari = content.applications.first(where: { $0.bundleIdentifier == "com.apple.Safari" }) else { status = "Open Safari to connect its audio."; return }
                let filter = SCContentFilter(display:display,including:[safari],exceptingWindows:[])
                let configuration = SCStreamConfiguration()
                configuration.width = 2; configuration.height = 2
                configuration.minimumFrameInterval = CMTime(seconds:1,preferredTimescale:600)
                configuration.showsCursor = false; configuration.capturesAudio = true
                configuration.sampleRate = 48000; configuration.channelCount = 2
                configuration.excludesCurrentProcessAudio = true
                if #available(macOS 15.0, *) { configuration.captureMicrophone = false }
                let output = SafariAudioOutput()
                output.onEnvelope = { [weak self] value in
                    Task { @MainActor in
                        guard let self, self.token == generation else { return }
                        self.lastSample = ProcessInfo.processInfo.systemUptime
                        if self.envelope != value { self.envelope = value }
                        if self.status != "Live Safari audio · actual channel 1 PCM" { self.status = "Live Safari audio · actual channel 1 PCM" }
                        self.onEnvelope?(value)
                    }
                }
                let observer = SafariAudioDelegate()
                observer.onStop = { [weak self] in Task { @MainActor in
                    guard let self, self.token == generation else { return }
                    self.stop(); self.status = "Safari audio stopped. Press Retry to reconnect."
                } }
                let stream = SCStream(filter:filter,configuration:configuration,delegate:observer)
                try stream.addStreamOutput(output,type:.audio,sampleHandlerQueue:queue)
                self.output = output; self.observer = observer; self.stream = stream
                try await stream.startCapture()
                guard !Task.isCancelled, token == generation else { try? await stream.stopCapture(); return }
                running = true; status = "Waiting for Safari audio samples…"
                lastSample = ProcessInfo.processInfo.systemUptime
                let timer = Timer(timeInterval:0.25,repeats:true) { [weak self] _ in
                    Task { @MainActor in
                        guard let self, self.token == generation,
                              ProcessInfo.processInfo.systemUptime-self.lastSample > 0.4 else { return }
                        if self.envelope != .silent { self.envelope = .silent; self.onEnvelope?(.silent) }
                        self.status = "Waiting for Safari audio samples…"
                    }
                }
                watchdog = timer; RunLoop.main.add(timer,forMode:.common)
            } catch {
                if token == generation { stream = nil; output = nil; observer = nil; running = false; envelope = .silent; onEnvelope?(.silent); status = "Safari audio could not connect. Check capture access, then Retry." }
            }
        }
    }
    func stop() {
        watchdog?.invalidate(); watchdog = nil
        token = UUID(); operation?.cancel(); operation = nil
        let old = stream; stream = nil; output = nil; observer = nil; running = false; envelope = .silent; status = "Live Safari audio is off."
        onEnvelope?(.silent)
        if let old { Task { try? await old.stopCapture() } }
    }
}
