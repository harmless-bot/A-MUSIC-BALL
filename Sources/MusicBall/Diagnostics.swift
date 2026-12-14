// A Music Ball — Copyright (C) 2026 harmless-bot
// Licensed under GPL-3.0-or-later with NOTICE attribution (see LICENSE / NOTICE).

import AppKit
import SceneKit
import Metal

enum Diagnostics {
    @MainActor static func run() {
        var checks = 0
        func check(_ condition:Bool,_ name:String) {
            if !condition { fputs("FAIL: \(name)\n",stderr) }
            precondition(condition,name); checks += 1
        }
        let ball = BallScene()
        check(ball.sphere.geometry?.sources(for: .normal).first != nil, "Sphere mesh has 3D surface normals")
        check(abs((ball.sphere.geometry?.boundingBox.max.x ?? 0) - 1) < 0.01, "Rebuilt sphere preserves its radius")
        check((ball.sphere.geometry?.sources(for: .vertex).first?.vectorCount ?? 0) <= 8192, "Bounded mesh resolution")
        ball.animate(true, speed: 1, softness: 0.06)
        check(ball.isAnimated, "Sphere has rotation and deformation")
        ball.animate(false, speed: 1, softness: 0.06)
        check(!ball.isAnimated && ball.body.animationKeys.isEmpty, "Playback pause stops the sphere")
        var pointer = PointerVelocity()
        pointer.reset(point:.zero,time:0); pointer.append(point:CGPoint(x:10000,y:10000),time:0.016)
        check(hypot(pointer.velocity(at:0.016).dx,pointer.velocity(at:0.016).dy) <= 2200,"The actual pointer estimator caps launch velocity")
        check(pointer.velocity(at:0.5) == .zero,"A stale pointer sample does not launch the ball")
        check(GestureMath.axis(dx:20,dy:1) == .track,"Horizontal gestures lock to tracks")
        check(GestureMath.physicalScroll(10,inverted:true) == -10,"Natural two-finger downward movement lowers volume")
        check(GestureMath.physicalScroll(-10,inverted:true) == 10,"Natural two-finger upward movement raises volume")
        check(GestureMath.horizontalScroll(-10,inverted:true) < 0,"Two-finger left maps to next")
        check(GestureMath.horizontalScroll(10,inverted:true) > 0,"Two-finger right maps to previous")
        check(GestureMath.axis(dx:1,dy:20) == .volume,"Vertical gestures lock to volume")
        check(GestureMath.axis(dx:9,dy:9) == .pending,"Diagonal gestures do not accidentally change volume")
        var gesture = TrackpadGestureState()
        check(gesture.add(dx:-12,dy:1) == .track,"A left swipe locks to track feedback")
        check(gesture.add(dx:1,dy:30) == .track,"Vertical noise cannot show volume during a track swipe")
        gesture.begin()
        check(gesture.add(dx:1,dy:-12) == .volume,"A downward gesture locks to volume feedback")
        check(gesture.add(dx:30,dy:1) == .volume,"Horizontal noise cannot skip during a volume swipe")
        check(gesture.accept(phase:.changed,momentum:[],time:20),"A phased gesture survives a long finger pause")
        check(gesture.add(dx:80,dy:0) == .volume,"Pausing does not unlock the volume gesture")
        check(!gesture.accept(phase:.changed,momentum:.began,time:20.1),"Scroll momentum cannot issue a second action")
        check(!gesture.accept(phase:.ended,momentum:[],time:20.2) && !gesture.active,"Finger lift ends without a command")
        check(gesture.accept(phase:.mayBegin,momentum:[],time:21),"A new finger contact begins a gesture")
        check(gesture.add(dx:-30,dy:0) == .track,"New contact can select another axis")
        check(gesture.accept(phase:.mayBegin,momentum:[],time:21.1),"Repeated mayBegin is accepted without resetting")
        check(gesture.add(dx:0,dy:60) == .track,"Repeated contact events cannot switch feedback")
        check(!gesture.accept(phase:.cancelled,momentum:[],time:21.2),"Cancelled gestures end without a command")
        check(gesture.accept(phase:[],momentum:[],time:22),"Unphased input starts independently")
        check(gesture.add(dx:0,dy:20) == .volume,"Unphased vertical input selects volume")
        check(gesture.accept(phase:[],momentum:[],time:23),"Unphased idle timeout begins another session")
        check(gesture.add(dx:-20,dy:0) == .track,"Unphased idle timeout resets the axis")
        check(!GestureMath.commit(distance:3,velocity:1000,diameter:64),"Returning to center cancels a skip")
        check(GestureMath.volume(initial:0.95,delta:140,fine:false,sensitivity:1) == 1,"Volume cannot exceed 100 percent")
        check(GestureMath.volume(initial:0.05,delta:-140,fine:false,sensitivity:1) == 0,"Volume cannot fall below zero")
        check(GestureMath.volumeBoundary(level:1,delta:20) == 1,"Upward overscroll squashes at the actual maximum")
        check(GestureMath.volumeBoundary(level:0,delta:-20) == -1,"Downward overscroll squashes at actual mute")
        check(GestureMath.volumeBoundary(level:1,delta:-20) == 0,"Leaving maximum volume releases the boundary response")
        let legacyAppearance = try! JSONDecoder().decode(AppearanceSettings.self,from:Data("{\"transition\":\"Ink\",\"idleBreathing\":false}".utf8))
        check(legacyAppearance.transition == .ink && !legacyAppearance.idleBreathing,"New frontend options preserve older saved appearance choices")
        check(legacyAppearance.gestureMotion && !legacyAppearance.cursorFollow,"Cursor follow remains optional during migration")
        check(legacyAppearance.artworkLayout == .full,"Older settings retain the original cover composition")
        var flight = BallFlight(point:CGPoint(x:98,y:50),velocity:CGVector(dx:500,dy:0))
        let collision = flight.step(dt:0.02,bounds:CGRect(x:0,y:0,width:100,height:100),feel:.bouncy,bounce:true)
        check(collision.dx == -1 && flight.velocity.dx < 0,"A throw bounces off the right wall")
        check(abs(flight.velocity.dx) < 500,"A bounce dissipates energy")
        let leftDisplay = CGRect(x:0,y:0,width:1000,height:800)
        let rightDisplay = CGRect(x:1000,y:0,width:1000,height:800)
        let displays = [leftDisplay,rightDisplay]
        var crossing = BallFlight(point:CGPoint(x:975,y:400),velocity:CGVector(dx:1000,dy:0))
        let firstPortal = FlightGeometry.bounds(in:leftDisplay,screens:displays,at:crossing.point,margin:37)
        check(crossing.step(dt:0.02,bounds:firstPortal,feel:.snappy,bounce:true) == .zero && crossing.velocity.dx > 0,"A shared edge does not bounce before the ball reaches it")
        let nextPortal = FlightGeometry.bounds(in:rightDisplay,screens:displays,at:crossing.point,margin:37)
        check(crossing.step(dt:0.02,bounds:nextPortal,feel:.snappy,bounce:true) == .zero && crossing.point.x > 1000,"A throw crosses into the neighboring display without snapping")
        let outerWall = FlightGeometry.bounds(in:rightDisplay,screens:displays,at:CGPoint(x:1970,y:400),margin:37)
        check(outerWall.maxX == 1963,"The actual exterior wall retains the visible-ball margin")
        let staggered = CGRect(x:1000,y:400,width:1000,height:800)
        check(FlightGeometry.bounds(in:leftDisplay,screens:[leftDisplay,staggered],at:CGPoint(x:980,y:100),margin:37).maxX == 963,"A staggered non-overlapping edge stays a wall")
        let dockGap = CGRect(x:1020,y:0,width:1000,height:800)
        check(FlightGeometry.bounds(in:leftDisplay,screens:[leftDisplay,dockGap],at:CGPoint(x:980,y:400),margin:37).maxX == 963,"Dock or display gaps do not create a phantom portal")
        check(LyricsService.parse("[01:23.45]Hello").first?.time == 83.45,"Timed lyrics preserve fractional seconds")
        let cover = CoverBallRenderer()
        cover.layout(in: CGRect(x:0,y:0,width:70,height:70),scale:2)
        for style in [BallStyle.cover,.elastic,.liquid] {
            cover.animate(true,style:style,speed:1,softness:0.06)
            check(cover.isAnimated,"\(style.rawValue) has whole-ball motion")
            cover.animate(false,style:style,speed:1,softness:0.06)
            check(!cover.isAnimated,"\(style.rawValue) stops when paused")
        }
        cover.adopt(nil,palette:.neutral)
        cover.animate(true,style:.liquid,speed:1,softness:0.06)
        check(cover.isLiquidAnimated,"Liquid color pools have compositor-owned flowing motion")
        cover.animate(false,style:.liquid,speed:1,softness:0.06)
        check(!cover.isLiquidAnimated,"Inactive liquid removes every continuous color-pool animation")
        cover.animate(true,style:.cover,speed:1,softness:0.06)
        check(!cover.isLiquidAnimated,"Changing to Cover cannot leave hidden liquid motion running")
        func ballPixels(_ renderer: CoverBallRenderer) -> [UInt8] {
            var pixels = [UInt8](repeating:0,count:70*70*4)
            pixels.withUnsafeMutableBytes { bytes in
                let context = CGContext(data:bytes.baseAddress,width:70,height:70,bitsPerComponent:8,bytesPerRow:70*4,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
                renderer.layer.render(in:context)
            }
            return pixels
        }
        let liquidSample = CoverBallRenderer()
        liquidSample.layout(in:CGRect(x:0,y:0,width:70,height:70),scale:1)
        liquidSample.adopt(nil,palette:.neutral); liquidSample.sample(phase:0,style:.liquid,softness:0.06)
        let firstLiquid = ballPixels(liquidSample)
        check(firstLiquid[3] == 0 && firstLiquid[(69*70+69)*4+3] == 0,"Liquid color is clipped to the ball, with no exterior halo")
        let center = (35*70+35)*4
        check(Int(firstLiquid[center..<center+3].max()!)-Int(firstLiquid[center..<center+3].min()!) > 70,"Idle liquid renders bright saturated colors instead of a dead gray circle")
        liquidSample.sample(phase:2.2,style:.liquid,softness:0.06)
        let nextLiquid = ballPixels(liquidSample)
        check(zip(firstLiquid,nextLiquid).filter { abs(Int($0)-Int($1)) > 20 }.count > 100,"Different liquid phases visibly move the color field")
        let whiteArt = CGContext(data:nil,width:70,height:70,bitsPerComponent:8,bytesPerRow:70*4,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        whiteArt.setFillColor(NSColor.white.cgColor); whiteArt.fill(CGRect(x:0,y:0,width:70,height:70))
        liquidSample.adopt(whiteArt.makeImage(),palette:.neutral); liquidSample.sample(phase:0,style:.liquid,softness:0.06)
        let protectedArt = ballPixels(liquidSample)
        check(protectedArt[center] > 245 && protectedArt[center+1] > 245 && protectedArt[center+2] > 245,"Liquid preserves genuine artwork pixels at the protected cover center")
        var compositions: [[UInt8]] = []
        for layout in ArtworkLayout.allCases {
            var settings = AppearanceSettings(); settings.artworkLayout = layout
            liquidSample.configure(appearance:settings,feel:.snappy,reduced:true)
            liquidSample.sample(phase:0,style:.liquid,softness:0)
            let pixels = ballPixels(liquidSample)
            check(pixels[center] > 245 && pixels[center+1] > 245 && pixels[center+2] > 245,"\(layout.rawValue) preserves sharp actual artwork in its center")
            check(pixels[3] == 0 && pixels[(69*70+69)*4+3] == 0,"\(layout.rawValue) keeps artwork and decoration inside the ball")
            check(!compositions.contains(pixels),"\(layout.rawValue) produces a visibly distinct composition")
            compositions.append(pixels)
            let revision = liquidSample.compositionRevision
            liquidSample.configure(appearance:settings,feel:.snappy,reduced:true)
            liquidSample.adopt(whiteArt.makeImage(),palette:.neutral)
            check(liquidSample.compositionRevision == revision,"Unchanged \(layout.rawValue) geometry is cached across metadata refreshes")
        }
        let wideArt = CGContext(data:nil,width:140,height:70,bitsPerComponent:8,bytesPerRow:140*4,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        wideArt.setFillColor(NSColor.white.cgColor); wideArt.fill(CGRect(x:0,y:0,width:140,height:70))
        wideArt.setFillColor(NSColor.red.cgColor); wideArt.fill(CGRect(x:0,y:0,width:28,height:70))
        wideArt.setFillColor(NSColor.blue.cgColor); wideArt.fill(CGRect(x:112,y:0,width:28,height:70))
        var photoSettings = AppearanceSettings(); photoSettings.artworkLayout = .photo
        liquidSample.configure(appearance:photoSettings,feel:.snappy,reduced:true)
        liquidSample.adopt(wideArt.makeImage(),palette:.neutral)
        liquidSample.sample(phase:0,style:.liquid,softness:0)
        let photoPixels = ballPixels(liquidSample)
        let redEdge = (35*70+13)*4, blueEdge = (35*70+57)*4
        check(photoPixels[redEdge] > 200 && photoPixels[redEdge+2] < 60 && photoPixels[blueEdge+2] > 200 && photoPixels[blueEdge] < 60,"Photo window preserves both edges of a landscape image without circular cropping")
        var discSettings = AppearanceSettings(); discSettings.artworkLayout = .disc
        liquidSample.configure(appearance:discSettings,feel:.snappy,reduced:true)
        liquidSample.sample(phase:0,style:.liquid,softness:0)
        let discPixels = ballPixels(liquidSample)
        check(discPixels[redEdge] > 200 && discPixels[redEdge+2] < 60 && discPixels[blueEdge+2] > 200 && discPixels[blueEdge] < 60,"Disc retains both complete landscape-artwork edges instead of cropping to a small circular label")
        let squareArt = CGContext(data:nil,width:70,height:70,bitsPerComponent:8,bytesPerRow:70*4,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        squareArt.setFillColor(NSColor.white.cgColor); squareArt.fill(CGRect(x:0,y:0,width:70,height:70))
        squareArt.setFillColor(NSColor.red.cgColor); squareArt.fill(CGRect(x:0,y:0,width:14,height:14))
        squareArt.setFillColor(NSColor.blue.cgColor); squareArt.fill(CGRect(x:56,y:56,width:14,height:14))
        liquidSample.adopt(squareArt.makeImage(),palette:.neutral)
        liquidSample.sample(phase:0,style:.liquid,softness:0)
        let squareDisc = ballPixels(liquidSample)
        let discCorners = [(17,17),(17,52),(52,17),(52,52)].map { ($0.1*70+$0.0)*4 }
        let redCornerVisible = discCorners.contains { squareDisc[$0] > 200 && squareDisc[$0+2] < 60 }
        let blueCornerVisible = discCorners.contains { squareDisc[$0+2] > 200 && squareDisc[$0] < 60 }
        check(redCornerVisible && blueCornerVisible,"Disc shows square artwork corners that the old circular crop discarded")
        liquidSample.configure(appearance:photoSettings,feel:.snappy,reduced:true)
        liquidSample.layout(in:CGRect(x:0,y:0,width:32,height:32),scale:2)
        check(liquidSample.activeArtworkLayout == .full,"The small expanded-player cover simplifies to a readable full cover")
        liquidSample.layout(in:CGRect(x:0,y:0,width:70,height:70),scale:1)
        check(liquidSample.activeArtworkLayout == .photo,"Collapsing restores the chosen artwork composition")
        liquidSample.adopt(nil,palette:.neutral)
        check(liquidSample.activeArtworkLayout == .full && ballPixels(liquidSample)[center+3] > 200,"Missing artwork clears the old framed cover and leaves a visible liquid surface")
        liquidSample.adopt(whiteArt.makeImage(),palette:.neutral)
        var stackSettings = AppearanceSettings(); stackSettings.artworkLayout = .stack
        liquidSample.configure(appearance:stackSettings,feel:.snappy,reduced:false)
        check(liquidSample.isCompositionTransitioning,"Changing artwork layout animates the frame geometry")
        liquidSample.configure(appearance:stackSettings,feel:.snappy,reduced:true)
        check(!liquidSample.isCompositionTransitioning,"Reduce Motion stops an in-flight artwork layout transition")
        let auraSample = CoverBallRenderer()
        auraSample.layout(in:CGRect(x:0,y:0,width:70,height:70),scale:1)
        auraSample.adopt(whiteArt.makeImage(),palette:.neutral)
        var auraSettings = AppearanceSettings(); auraSettings.artworkLayout = .photo
        auraSample.configure(appearance:auraSettings,feel:.snappy,reduced:true)
        auraSample.sample(phase:0,style:.liquid,softness:0)
        let edge = (35*70+69)*4+3
        let noAura = ballPixels(auraSample)
        auraSettings.auraEnabled = true
        auraSample.configure(appearance:auraSettings,feel:.snappy,reduced:false)
        auraSample.sample(phase:0,style:.liquid,softness:0)
        let glowing = ballPixels(auraSample)
        check(noAura[edge] == 0 && glowing[edge] > 8,"Optional aura renders a soft glow outside the visible ball")
        check(glowing[center] > 245 && glowing[center+1] > 245 && glowing[center+2] > 245,"Aura never covers the sharp artwork center")
        auraSample.sample(phase:2.2,style:.liquid,softness:0)
        check(zip(glowing,ballPixels(auraSample)).filter { abs(Int($0)-Int($1)) > 10 }.count > 100,"Aura and liquid phases create visible changing color motion")
        auraSample.animate(true,style:.liquid,speed:1,softness:0.06)
        check(auraSample.isAuraAnimated,"Enabled aura has compositor-owned drift and breathing")
        auraSample.animate(false,style:.liquid,speed:1,softness:0.06)
        check(!auraSample.isAuraAnimated,"Hidden or inactive aura removes its continuous animations")
        auraSample.animate(true,style:.liquid,speed:1,softness:0.06)
        auraSample.layout(in:CGRect(x:0,y:0,width:32,height:32),scale:2)
        check(!auraSample.isAuraAnimated,"Small player artwork suppresses aura motion")
        check(!legacyAppearance.auraEnabled && legacyAppearance.colorFlow == 1,"Older preferences keep aura optional and preserve the original flow speed")
        check(!legacyAppearance.videoIslandBackground && !legacyAppearance.staticBallArtwork, "Existing appearance settings retain the original video and cover placement")
        for phase in stride(from:0.0,to:Double.pi*2,by:Double.pi/8) {
            check(CGRect(x:0,y:0,width:70,height:70).contains(CoverBallRenderer.outline(side:70,phase:phase,amount:0.10).boundingBox),"Elastic silhouette remains inside its canvas")
        }
        let payload:[String:Any] = ["title":"Test track","artist":"Artist","duration":240.0,"elapsedTime":42.0,"playing":true,"bundleIdentifier":"com.apple.WebKit.GPU","parentApplicationBundleIdentifier":"com.apple.Safari","timestamp":"2026-11-14T20:00:00Z"]
        let safari = Track.decode(payload,previous:nil,diff:false)
        check(safari.bundle == "com.apple.Safari","Resolve Safari parent application")
        let diff = Track.decode(["playing":false],previous:safari,diff:true)
        check(diff.title == "Test track" && abs(diff.elapsed-safari.position) < 0.1 && !diff.playing,"Pausing with partial metadata preserves the live playback position")
        let empty = Track.decode([:],previous:safari,diff:false)
        check(!empty.available,"Empty full snapshot clears track")
        check(Track.decode(["title":"Live","duration":Double.infinity],previous:nil,diff:false).duration == 0,"Malformed time sanitized")
        check(formatTime(3671) == "1:01:11","Long track timestamp")
        check(YouTubeLink.videoID("https://youtu.be/dQw4w9WgXcQ") == "dQw4w9WgXcQ","Short YouTube links resolve a real video ID")
        check(YouTubeLink.videoID("https://www.youtube.com/watch?v=dQw4w9WgXcQ&list=PLtest") == "dQw4w9WgXcQ","Playlist watch links preserve the video ID")
        check(YouTubeLink.videoID("https://youtube.com.evil.example/watch?v=dQw4w9WgXcQ") == nil,"Lookalike hosts cannot become media links")
        check(YouTubeLink.videoID("file:///tmp/dQw4w9WgXcQ") == nil,"File drops are outside the Safari video scope")
        check(YouTubeLink.canonical("https://youtu.be/dQw4w9WgXcQ",at:83)?.absoluteString.contains("t=83s") == true,"Handoff links retain the current timestamp")
        check(YouTubeLink.mix("https://youtu.be/dQw4w9WgXcQ")?.absoluteString.contains("list=RDdQw4w9WgXcQ") == true,"YouTube Mix uses the verified seed video's real ID")
        check(YouTubeLink.mix("https://example.com/watch?v=dQw4w9WgXcQ") == nil,"Unverified URLs cannot start a seed Mix")
        check(YouTubeLink.safeWebURL("https://example.com/path") != nil && YouTubeLink.safeWebURL("file:///etc/passwd") == nil && YouTubeLink.safeWebURL("javascript:alert(1)") == nil && YouTubeLink.safeWebURL("https://user:pass@example.com") == nil,"Bookmark URL validation blocks unsafe schemes and embedded credentials")
        check(DockSafariTabVideo.videoID(in:URL(string:"https://www.youtube.com/watch?v=dQw4w9WgXcQ")!) == "dQw4w9WgXcQ" && DockSafariTabVideo.videoID(in:URL(string:"https://www.youtube.com/watch?v=bad%27;alert")!) == nil && DockSafariTabVideo.videoID(in:URL(string:"http://www.youtube.com/watch?v=dQw4w9WgXcQ")!) == nil,"Safari tab video IDs require HTTPS and valid 11-character identifiers")
        let quotedTitle = SafariBridge.quoted("Track \"One\"\\Two\nThree\r\0")
        check(!quotedTitle.contains("\n") && !quotedTitle.contains("\r") && quotedTitle.contains("\\\"") && quotedTitle.contains("\\\\"),"AppleScript title quoting strips control bytes and escapes quotes/backslashes")
        var listening = ListeningAccumulator()
        var utc = Calendar(identifier:.gregorian); utc.timeZone = TimeZone(secondsFromGMT:0)!
        let day = utc.date(from:DateComponents(year:2026,month:11,day:15))!
        listening.sample(playing:true,uptime:0,date:day,calendar:utc)
        listening.sample(playing:false,uptime:15,date:day.addingTimeInterval(15),calendar:utc)
        listening.sample(playing:false,uptime:30,date:day.addingTimeInterval(30),calendar:utc)
        check(listening.totals["2026-11-15"] == 15,"Listening counts real playing intervals and excludes paused intervals")
        listening.sample(playing:true,uptime:40,date:day.addingTimeInterval(40),calendar:utc)
        listening.sample(playing:true,uptime:1000,date:day.addingTimeInterval(1000),calendar:utc)
        check(listening.totals["2026-11-15"] == 15,"Suspended or delayed samples do not invent listening minutes")
        var midnight = ListeningAccumulator()
        let before = day.addingTimeInterval(86395)
        midnight.sample(playing:true,uptime:0,date:before,calendar:utc)
        midnight.sample(playing:true,uptime:10,date:before.addingTimeInterval(10),calendar:utc)
        check(midnight.totals["2026-11-15"] == 5 && midnight.totals["2026-11-16"] == 5,"A real midnight interval is split between local days")
        check((RGB(red:0.1,green:0.1,blue:0.8).readableOnBlack.luminance+0.05)/0.053 >= 4.5,"Blue artwork accents remain readable on the black player")
        check(Track.decode(["playbackRate":Double.nan],previous:safari,diff:true).rate == 1,"Invalid playback rates do not poison the progress animation")
        var tempo = TapTempo()
        check(tempo.tap(at:0) == nil && tempo.tap(at:0.5) == nil,"Tap tempo waits for enough real user taps")
        check(tempo.tap(at:1) == 120,"Half-second taps yield 120 BPM")
        check(tempo.tap(at:5) == nil,"An idle gap resets tap tempo")
        check(HandoffCode.image(for:YouTubeLink.canonical("https://youtu.be/dQw4w9WgXcQ")!) != nil,"Phone handoff produces a real QR image")
        let bassSamples = (0..<1024).map { Float(0.5*sin(2*Double.pi*100*Double($0)/48000)) }
        let trebleSamples = (0..<1024).map { Float(0.5*sin(2*Double.pi*8000*Double($0)/48000)) }
        let bassSignal = PCMAnalyzer().analyze(bassSamples,sampleRate:48000)
        let trebleSignal = PCMAnalyzer().analyze(trebleSamples,sampleRate:48000)
        check(abs(bassSignal.rms-0.3535) < 0.02,"PCM RMS measures the actual fixture amplitude")
        check(bassSignal.bass > bassSignal.mid*5,"The real FFT separates a 100 Hz bass fixture")
        check(trebleSignal.high > trebleSignal.bass*5,"The real FFT separates an 8 kHz treble fixture")
        check(PCMAnalyzer().analyze([Float](repeating:0,count:1024),sampleRate:48000) == .silent,"Silent PCM yields no invented audio activity")
        check(abs(AudioEnvelope(rms:0.5).dbFS+6.0206) < 0.01,"The audio readout is calibrated digital dBFS")
        check(PCMAnalyzer().analyze(bassSamples,sampleRate:Double.leastNonzeroMagnitude) == .silent,"Malformed tiny sample rates cannot overflow FFT bin indexing")
        var packetWindow = PCMWindow(), ordered: [Float] = []
        let packets = (0..<2500).map { Float($0) }
        packets.withUnsafeBufferPointer { p in
            packetWindow.append(p.baseAddress!,frames:700,stride:1)
            check(packetWindow.count == 700,"Small PCM packets wait for a complete analysis window")
            packetWindow.append(p.baseAddress!+700,frames:1800,stride:1)
        }
        packetWindow.copy(into:&ordered)
        check(ordered.first == 1476 && ordered.last == 2499,"Ring-buffer wrap preserves the latest chronological PCM without growing")
        packetWindow.reset(); check(packetWindow.count == 0,"A capture restart discards all old PCM")
        let silenceAnalyzer = PCMAnalyzer()
        _ = silenceAnalyzer.analyze(bassSamples,sampleRate:48000)
        check(silenceAnalyzer.analyze([Float](repeating:0,count:1024),sampleRate:48000) == .silent,"Silence clears smoothed bands after audible PCM")
        var attacks = AudioOnsetDetector()
        let pulseAnalyzer = PCMAnalyzer()
        var detected = 0, measuredBPM: Double?
        for frame in 0..<75 {
            let amplitude = frame > 0 && frame % 10 == 0 ? 0.7 : 0.02
            let pcm = (0..<1024).map { Float(amplitude*sin(2*Double.pi*100*Double($0)/48000)) }
            let signal = attacks.process(pulseAnalyzer.analyze(pcm,sampleRate:48000),at:Double(frame)*0.05)
            if signal.onset > 0 { detected += 1 }
            measuredBPM = signal.estimatedBPM ?? measuredBPM
        }
        check(detected == 7,"Known pulsed PCM generates one attack per pulse without duplicate hits")
        check(abs((measuredBPM ?? 0)-120) < 1,"Consistent measured half-second attacks estimate 120 BPM")
        check(attacks.process(.silent,at:4).estimatedBPM == nil,"Silence clears the estimated tempo")
        var steady = AudioOnsetDetector()
        let steadySignal = PCMAnalyzer().analyze(bassSamples,sampleRate:48000)
        var phantom = false
        for frame in 0..<80 { if steady.process(steadySignal,at:Double(frame)*0.05).onset > 0 { phantom = true } }
        check(!phantom,"Sustained PCM energy never invents periodic beats")
        check(steady.process(AudioEnvelope(rms:0.8,bass:0.8),at:10).onset == 0,"A stale sample gap rewarms without a false onset")
        check(MediaCommands().available,"MediaRemote control symbols exist")
        let container = NSView(frame:CGRect(x:0,y:0,width:460,height:320))
        let orb = OrbView(frame:CGRect(x:195,y:125,width:70,height:70))
        check(!orb.hasSphereRenderer,"A new flat ball does not construct a hidden SceneKit renderer")
        orb.update(image:nil,palette:.neutral,style:.sphere,speed:1,softness:0.06,animate:false,playing:false)
        check(orb.hasSphereRenderer,"The retained Sphere renderer loads only when selected")
        orb.update(image:nil,palette:.neutral,style:.cover,speed:1,softness:0.06,animate:false,playing:false)
        check(!orb.hasSphereRenderer,"Returning to flat artwork releases the unused Sphere renderer")
        container.addSubview(orb)
        check(container.hitTest(CGPoint(x:230,y:160)) === orb,"Mouse hits offset ball in parent coordinates")
        check(orb.hitTest(CGPoint(x:195,y:125)) == nil,"Circular hit test excludes transparent corners")
        check(PlayerMetrics.width == 224 && PlayerMetrics.height == 78,"Dynamic Island player geometry")
        let marquee = MarqueeLabel(frame:CGRect(x:0,y:0,width:180,height:17))
        marquee.update(title:"A real title remains visible when the inline player resizes",motion:true)
        func renderedTitlePixels(_ view: MarqueeLabel) -> Int {
            view.layoutSubtreeIfNeeded()
            let width = Int(view.bounds.width), height = Int(view.bounds.height)
            var pixels = [UInt8](repeating:0,count:width*height*4)
            pixels.withUnsafeMutableBytes { bytes in
                let context = CGContext(data:bytes.baseAddress,width:width,height:height,bitsPerComponent:8,bytesPerRow:width*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
                view.layer?.render(in:context)
            }
            return stride(from:3,to:pixels.count,by:4).filter { pixels[$0] > 0 }.count
        }
        check(renderedTitlePixels(marquee) > 30,"The native title actually renders visible glyph pixels")
        marquee.frame.size.width = 140; marquee.needsLayout = true
        check(renderedTitlePixels(marquee) > 30,"Title glyphs remain visible after an inline drawer reflow")
        let suite = "MusicBallDiagnostics.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName:suite)!
        let preferences = Preferences(defaults:defaults)
        check(!preferences.appearance.videoIslandBackground && !preferences.appearance.staticBallArtwork, "Both media display options start off")
        preferences.appearance.videoIslandBackground = true
        let videoSettings = Preferences(defaults: defaults).appearance
        check(videoSettings.videoIslandBackground && !videoSettings.staticBallArtwork, "The island background preference persists independently of the ball")
        preferences.appearance.videoIslandBackground = false
        preferences.appearance.staticBallArtwork = true
        let coverSettings = Preferences(defaults: defaults).appearance
        check(!coverSettings.videoIslandBackground && coverSettings.staticBallArtwork, "The static ball preference persists independently of the island")
        preferences.appearance.staticBallArtwork = false
        check(!preferences.pinned, "Outside clicks dismiss the player by default")
        preferences.pinned = true
        check(Preferences(defaults: defaults).pinned, "Keep player open persists across launches")
        preferences.pinned = false
        check(preferences.style == .cover,"New installations open the intact-cover style")
        preferences.style = .elastic
        check(Preferences(defaults:defaults).style == .elastic,"Ball style persists across launches")
        preferences.style = .liquid; preferences.appearance.liquidColors = .citrus; preferences.appearance.artworkLayout = .stack; preferences.appearance.auraEnabled = true; preferences.appearance.colorFlow = 1.6
        let restored = Preferences(defaults:defaults)
        check(restored.style == .liquid && restored.appearance.liquidColors == .citrus,"Liquid style and color choice persist together")
        check(restored.appearance.artworkLayout == .stack,"Artwork composition survives a relaunch independently of ball style")
        check(restored.appearance.auraEnabled && restored.appearance.colorFlow == 1.6,"Aura and color motion settings persist with the chosen layout")
        let session = MediaSession()
        let stage = MorphStageView(frame:container.bounds,media:session,preferences:preferences,volume:MacVolume())
        container.addSubview(stage)
        session.onUpdate = { [weak stage] in stage?.refresh() }
        let nativeData = Data(#"{"payload":{"title":"Native fixture","playing":true,"bundleIdentifier":"com.apple.Music","processIdentifier":42}}"#.utf8)
        session.consume(nativeData)
        check(session.track.processIdentifier == 42 && session.track.bundle == "com.apple.Music", "Native playback retains the reporting app instance")
        let changedOwner = Track.decode(["title": "New owner", "bundleIdentifier": "com.spotify.client"], previous: session.track, diff: true)
        check(changedOwner.processIdentifier == nil, "A new app never inherits the previous playback PID")
        let tabDocument = DockSafariTabVideo.Document(videoID: "A", webProcess: 123)
        check(tabDocument != .init(videoID: "B", webProcess: 123) && tabDocument != .init(videoID: "A", webProcess: 456), "Tab identity distinguishes navigation and other instances of the same video")
        let coverPNG = NSBitmapImageRep(cgImage: wideArt.makeImage()!).representation(using: .png, properties: [:])!
        let browserData = try! JSONSerialization.data(withJSONObject: ["payload": ["title": "Video fixture", "playing": true,
            "duration": 60, "bundleIdentifier": "com.google.Chrome", "artworkData": coverPNG.base64EncodedString()]])
        session.consume(browserData)
        let deadline = Date(timeIntervalSinceNow: 2)
        while session.cardBackdrop == nil && Date() < deadline { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01)) }
        check(session.artwork != nil && session.cardBackdrop != nil, "The media session prepares the album cover and card backdrop")
        check(session.track.title == "Video fixture" && session.canControlPlayback, "Browser playback enables the ball's transport controls")
        preferences.style = .sphere
        let frame1 = whiteArt.makeImage()!, frame2 = wideArt.makeImage()!
        session.video.frames.show(tabFrame: frame1)
        stage.refresh()
        let videoFace = stage.orb.subviews.compactMap { $0 as? DockVideoSurface }.first!
        check(!videoFace.isHidden && !stage.orb.hasSphereRenderer && videoFace.layer?.masksToBounds == true &&
              videoFace.layer?.cornerRadius == videoFace.frame.width / 2, "A live frame replaces even a saved Sphere with a plain circle")
        check(videoFace.layer?.contents as AnyObject? === frame1, "The first browser frame reaches the collapsed ball")
        let otherSpace = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 70, height: 70), styleMask: .borderless, backing: .buffered, defer: false)
        let spaceOrb = OrbView(frame: otherSpace.contentView!.bounds)
        otherSpace.contentView = spaceOrb
        spaceOrb.bind(media: session, preferences: preferences, volume: nil)
        spaceOrb.update(media: session, preferences: preferences)
        let spaceSurface = spaceOrb.subviews.compactMap { $0 as? DockVideoSurface }.first!
        check(!otherSpace.isVisible && spaceSurface.layer?.contents as AnyObject? === frame1, "An all-Spaces ball keeps its video subscription during transient window occlusion")
        spaceOrb.facePresented = false
        otherSpace.contentView = nil
        let secondFace = DockVideoSurface()
        secondFace.connect(to: session.video.frames)
        check(secondFace.layer?.contents as AnyObject? === frame1, "A newly attached surface receives the current browser frame")
        session.video.frames.show(tabFrame: frame2)
        check(videoFace.layer?.contents as AnyObject? === frame2 && secondFace.layer?.contents as AnyObject? === frame2, "Both surfaces advance with the original frames")
        secondFace.connect(to: nil)
        preferences.appearance.staticBallArtwork = true
        stage.refresh()
        session.video.frames.show(tabFrame: frame1)
        check(videoFace.frames == nil && videoFace.layer?.contents as AnyObject? === session.artwork && !stage.orb.hasSphereRenderer,
              "Static ball shows the actual cover while incoming video advances")
        check(session.video.frames.requestedImageEdge == 0, "A static ball releases full-rate capture after the first still")
        preferences.appearance.staticBallArtwork = false
        stage.refresh()
        check(videoFace.layer?.contents as AnyObject? === frame1 && session.video.frames.requestedImageEdge > 0,
              "Switching back to live video immediately displays the latest frame")
        secondFace.connect(to: session.video.frames)
        check(stage.hitTest(CGPoint(x:230,y:160)) === stage.orb,"Stage forwards actual mouse hit to ball")
        check(stage.hitTest(CGPoint(x:20,y:20)) == nil,"Transparent canvas passes clicks through")
        let initialOrbPosition = stage.orb.layer!.position
        var singlePresses = 0
        stage.orb.onClick = { singlePresses += 1 }
        check(stage.orb.accessibilityPerformPress() && singlePresses == 1 && !stage.expanded, "A single press controls playback without opening the island")
        let down = NSEvent.mouseEvent(with: .leftMouseDown, location: .zero, modifierFlags: [], timestamp: 1, windowNumber: 0, context: nil, eventNumber: 0, clickCount: 2, pressure: 1)!
        let up = NSEvent.mouseEvent(with: .leftMouseUp, location: .zero, modifierFlags: [], timestamp: 1.04, windowNumber: 0, context: nil, eventNumber: 1, clickCount: 2, pressure: 0)!
        stage.orb.mouseDown(with: down); stage.orb.mouseUp(with: up)
        check(stage.expanded && singlePresses == 1, "Double-click opens the island without sending a playback command")
        let backdrop = stage.subviews.flatMap(\.subviews).compactMap { $0 as? DockVideoSurface }.first { $0 !== videoFace }!
        check(backdrop.frames == nil && backdrop.layer?.contents as AnyObject? === session.cardBackdrop, "The default island displays its album photo")
        preferences.appearance.videoIslandBackground = true
        preferences.appearance.staticBallArtwork = true
        stage.refresh()
        session.video.frames.show(tabFrame: frame2)
        check(backdrop.frames === session.video.frames && backdrop.layer?.contents as AnyObject? === frame2 &&
              videoFace.layer?.contents as AnyObject? === session.artwork, "A live background and a static ball can be enabled together")
        check(backdrop.bounds.size == CGSize(width: 224, height: 78) && backdrop.fill, "Live video fills the existing island bounds")
        preferences.appearance.videoIslandBackground = false
        stage.refresh()
        session.video.frames.show(tabFrame: frame1)
        check(backdrop.frames == nil && backdrop.layer?.contents as AnyObject? === session.cardBackdrop,
              "Restoring the photo detaches the background from subsequent video frames")
        preferences.appearance.staticBallArtwork = false
        stage.refresh()
        check(PlayerMetrics.islandVideo == CGSize(width: 40, height: 24), "The island keeps the live preview small")
        session.video.frames.show(tabFrame: frame1)
        check(secondFace.layer?.contents as AnyObject? === frame1, "The shared video continues during expansion")
        check(stage.orb.layer?.animation(forKey: "artworkTravel") == nil && stage.orb.layer?.position == initialOrbPosition, "The ball stays at its anchor during outward expansion")
        func outlineBounds(_ value: Any?) -> CGRect? { value.map { ($0 as! CGPath).boundingBoxOfPath } }
        let start = outlineBounds(stage.islandRevealAnimation?.fromValue), finish = outlineBounds(stage.islandRevealAnimation?.toValue)
        check(preferences.reducedMotion || (start?.width == CGFloat(preferences.diameter) && finish?.width == 224 && start?.midX == finish?.midX), "The mask expands both edges from the original circle")
        stage.collapse()
        check(preferences.reducedMotion || outlineBounds(stage.islandRevealAnimation?.toValue)?.width == CGFloat(preferences.diameter), "Collapse returns the outline to the same ball")
        stage.expand()
        check(stage.orb.layer?.animation(forKey: "artworkTravel") == nil, "Reopening during collapse keeps the picture stationary")
        stage.showPane(.listening)
        let openHeight = stage.expandedHeight
        stage.relayoutExpanded()
        check(stage.expanded && stage.expandedHeight == openHeight,"Moving the island preserves the open drawer and expanded state")
        let escape = NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:0,windowNumber:0,context:nil,characters:"\u{1b}",charactersIgnoringModifiers:"\u{1b}",isARepeat:false,keyCode:53)!
        stage.orb.keyDown(with:escape)
        check(stage.expanded && stage.expandedHeight == PlayerMetrics.height,"Escape from ball focus closes the drawer before the player")
        stage.orb.keyDown(with:escape)
        check(!stage.expanded,"A second Escape collapses the compact player")
        stage.collapse()
        check(!stage.expanded,"Player collapses back to sphere")
        check(videoFace.frame.width == videoFace.frame.height && videoFace.layer?.cornerRadius == videoFace.frame.width / 2, "Closing the island restores the circular video")
        session.video.frames.stop()
        check(!session.video.frames.hasPicture && secondFace.layer?.contents == nil, "Disconnecting clears the previous source's frame")
        let windowBox = CGRect(x:120,y:90,width:960,height:640), viewport = CGRect(x:120,y:150,width:960,height:580)
        check(DockVideoRegion.make(window:42,window:windowBox,viewport:viewport,video:CGRect(x:180,y:180,width:640,height:360))?.crop == CGRect(x:60,y:90,width:640,height:360), "Window capture crops to the video in window coordinates")
        check(DockVideoRegion.make(window:42,window:windowBox,viewport:viewport,video:CGRect(x:180,y:50,width:640,height:360)) == nil, "A mostly clipped player cannot select unrelated browser content")
        check(DockSafariTabVideo.Target(pid:7,window:42,zeroBasedIndex:2,title:"Video - YouTube")?.index == 3, "Background video addresses the exact Safari window and one-based tab")
        check(Track.matchesTitle("(3) Russian Bandana - YouTube", "Russian Bandana"), "YouTube notification count badge does not break Now Playing title matching")
        check(Track.matchesTitle("(99+) Live Stream - YouTube Music", "Live Stream"), "High YouTube notification counts and YouTube Music suffix match cleanly")
        check(MediaCommands.validatedSeekValue(12.3456) == "12.346" && MediaCommands.validatedSeekValue(-1) == nil && MediaCommands.validatedSeekValue(.nan) == nil && MediaCommands.validatedSeekValue(.infinity) == nil, "MediaRemote seek validator formats finite positions and rejects invalid inputs")
        let mismatchedRemote = MediaSession()
        var mismatchedSeeks: [Double] = []
        mismatchedRemote.commands.onSeekOverride = { mismatchedSeeks.append($0) }
        mismatchedRemote.consume(try! JSONSerialization.data(withJSONObject: ["payload": [
            "title": "(3) Notification Title - YouTube", "artist": "Channel", "playing": true,
            "elapsedTime": 15.0, "duration": 240.0,
            "bundleIdentifier": "com.apple.WebKit.GPU",
            "parentApplicationBundleIdentifier": "com.apple.Safari"
        ]]))
        mismatchedRemote.seek(95)
        check(abs((mismatchedSeeks.last ?? -1) - 95) < 0.01 && abs(mismatchedRemote.track.position - 95) < 1.5, "Safari notification-prefixed track seeks cleanly via MediaCommands")
        mismatchedRemote.stop()
        let islandWindow = BallPanel(contentRect: CGRect(x: 0, y: 0, width: 640, height: 560), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        let seekPreferences = Preferences(defaults: defaults)
        seekPreferences.playerDesign = .island
        let seekSession = MediaSession()
        var remoteSeeks: [Double] = []
        seekSession.commands.onSeekOverride = { remoteSeeks.append($0) }
        let seekPayload = try! JSONSerialization.data(withJSONObject: ["payload": [
            "title": "Seek Fixture", "artist": "Artist", "playing": true,
            "elapsedTime": 20.0, "duration": 200.0,
            "bundleIdentifier": "com.apple.WebKit.GPU",
            "parentApplicationBundleIdentifier": "com.apple.Safari"
        ]])
        seekSession.consume(seekPayload)
        let seekStage = MorphStageView(frame: CGRect(origin: .zero, size: islandWindow.frame.size), media: seekSession, preferences: seekPreferences, volume: MacVolume())
        islandWindow.contentView = seekStage
        islandWindow.alphaValue = 0.01
        islandWindow.orderBack(nil)
        seekSession.onUpdate = { [weak seekStage] in seekStage?.refresh() }
        seekStage.expand()
        islandWindow.layoutIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.55))
        func findSeekControl(in root: NSView) -> SeekControl? {
            if let found = root as? SeekControl { return found }
            for sub in root.subviews { if let found = findSeekControl(in: sub) { return found } }
            return nil
        }
        let seekControl = findSeekControl(in: seekStage)
        check(seekControl != nil && (seekControl?.bounds.width ?? 0) > 60, "Dynamic Island lays out a non-zero SeekControl slider")
        if let seekControl {
            let local25 = CGPoint(x: seekControl.bounds.width * 0.25, y: seekControl.bounds.midY)
            let local75 = CGPoint(x: seekControl.bounds.width * 0.75, y: seekControl.bounds.midY)
            let winPoint = seekControl.convert(local75, to: nil)
            check(seekStage.hitTest(seekControl.convert(local25, to: seekStage)) === seekControl, "Dynamic Island hit-tests left clicks onto SeekControl")
            check(seekStage.hitTest(seekControl.convert(local75, to: seekStage)) === seekControl, "Dynamic Island hit-tests right clicks onto SeekControl")
            let md = NSEvent.mouseEvent(with: .leftMouseDown, location: seekControl.convert(local25, to: nil), modifierFlags: [], timestamp: 10, windowNumber: islandWindow.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
            let drag = NSEvent.mouseEvent(with: .leftMouseDragged, location: CGPoint(x: winPoint.x, y: winPoint.y + 8), modifierFlags: [], timestamp: 10.05, windowNumber: islandWindow.windowNumber, context: nil, eventNumber: 2, clickCount: 1, pressure: 1)!
            let mu = NSEvent.mouseEvent(with: .leftMouseUp, location: CGPoint(x: winPoint.x, y: winPoint.y + 8), modifierFlags: [], timestamp: 10.1, windowNumber: islandWindow.windowNumber, context: nil, eventNumber: 3, clickCount: 1, pressure: 0)!
            islandWindow.sendEvent(md)
            check(seekStage.presentation.isScrubbing, "Pressing the Dynamic Island slider holds scrubbing state")
            islandWindow.sendEvent(drag)
            islandWindow.sendEvent(mu)
            check(!seekStage.presentation.isScrubbing && abs(seekSession.track.position - 150) < 4 && abs((remoteSeeks.last ?? -1) - 150) < 4, "Dragging and releasing the Dynamic Island slider seeks the track and dispatches remote seek")
        }
        seekSession.seek(140)
        check(abs((remoteSeeks.last ?? -1) - 140) < 0.01, "Direct seek dispatches remote seek command")
        let stalePayload = try! JSONSerialization.data(withJSONObject: ["payload": [
            "title": "Seek Fixture", "artist": "Artist", "playing": true,
            "elapsedTime": 20.0, "duration": 200.0,
            "bundleIdentifier": "com.apple.WebKit.GPU",
            "parentApplicationBundleIdentifier": "com.apple.Safari"
        ]])
        seekSession.consume(stalePayload)
        check(abs(seekSession.track.position - 140) < 3, "Stale media bridge updates right after seeking do not snap the slider back")
        seekStage.presentation.holdControls(.hover, true)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        check(seekStage.presentation.controlsVisible, "Hovering keeps Dynamic Island slider controls visible")
        seekSession.stop()
        islandWindow.orderOut(nil)
        islandWindow.contentView = nil
        defaults.removePersistentDomain(forName:suite)
        print("PASS: \(checks) checks · ball renderers · mouse hit testing · compact player · media parsing")
    }
    static func benchmarkAudio() {
        let analyzer = PCMAnalyzer()
        let samples = (0..<1024).map { Float(0.4*sin(2*Double.pi*100*Double($0)/48000)+0.1*sin(2*Double.pi*8000*Double($0)/48000)) }
        for _ in 0..<100 { _ = analyzer.analyze(samples,sampleRate:48000) }
        let start = ProcessInfo.processInfo.systemUptime
        var checksum: Float = 0
        for _ in 0..<10000 { checksum += analyzer.analyze(samples,sampleRate:48000).rms }
        let milliseconds = (ProcessInfo.processInfo.systemUptime-start)*1000/10000
        print(String(format:"FFT benchmark: %.4f ms/1024-sample window, 10,000 iterations, 48 kHz · checksum %.2f",milliseconds,checksum))
    }
    @MainActor static func renderMotion(input: String, output: String, style: BallStyle = .cover, layout: ArtworkLayout = .full) throws {
        let data = try Data(contentsOf: URL(fileURLWithPath: input))
        let object = try JSONSerialization.jsonObject(with: data) as? [String:Any] ?? [:]
        let payload = object["payload"] as? [String:Any] ?? object
        let art = (payload["artworkData"] as? String).flatMap { Data(base64Encoded: $0, options: .ignoreUnknownCharacters) }
        let appearance = art.map(AlbumPalette.extract) ?? (nil,AlbumPalette.neutral)
        if style != .sphere {
            let renderer = CoverBallRenderer()
            renderer.layout(in: CGRect(x:0,y:0,width:192,height:192),scale:1)
            var settings = AppearanceSettings(); settings.artworkLayout = layout
            renderer.configure(appearance:settings,feel:.snappy,reduced:true)
            renderer.adopt(appearance.0,palette:appearance.1)
            let directory = URL(fileURLWithPath:output)
            try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
            for frame in 0..<96 {
                renderer.sample(phase:Double(frame)/96*Double.pi*2,style:style,softness:0.06)
                guard let context = CGContext(data:nil,width:192,height:192,bitsPerComponent:8,bytesPerRow:192*4,
                                               space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else { continue }
                renderer.layer.render(in:context)
                guard let image = context.makeImage(),let png = NSBitmapImageRep(cgImage:image).representation(using:.png,properties:[:]) else { continue }
                try png.write(to:directory.appendingPathComponent(String(format:"frame-%03d.png",frame)))
            }
            print("Sampled 96 frames from the native \(style.rawValue) / \(layout.rawValue) renderer to \(output)")
            return
        }
        guard let device = MTLCreateSystemDefaultDevice() else { throw NSError(domain:"MusicBall",code:1,userInfo:[NSLocalizedDescriptionKey:"Metal is unavailable"]) }
        let ball = BallScene(); ball.adopt(appearance.0,palette:appearance.1)
        ball.animate(true,speed:1,softness:0.06)
        let renderer = SCNRenderer(device:device,options:nil)
        renderer.scene = ball.scene; renderer.pointOfView = ball.camera; renderer.isPlaying = true
        let directory = URL(fileURLWithPath:output)
        try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
        let start = CACurrentMediaTime()
        for frame in 0..<80 {
            let time = start + Double(frame)/20
            renderer.update(atTime: time)
            let image = renderer.snapshot(atTime:time,with:CGSize(width:192,height:192),antialiasingMode:.multisampling4X)
            guard let tiff = image.tiffRepresentation,let bitmap = NSBitmapImageRep(data:tiff),let png = bitmap.representation(using:.png,properties:[:]) else { continue }
            try png.write(to:directory.appendingPathComponent(String(format:"frame-%03d.png",frame)))
        }
        print("Rendered 80 real 3D frames to \(output)")
    }
}
