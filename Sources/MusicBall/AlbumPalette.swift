// A Music Ball — Copyright (C) 2026 harmless-bot
// Licensed under GPL-3.0-or-later with NOTICE attribution (see LICENSE / NOTICE).

import AppKit
import ImageIO

struct RGB: Codable, Equatable {
    var red: Double, green: Double, blue: Double
    var ns: NSColor { NSColor(srgbRed: red, green: green, blue: blue, alpha: 1) }
    var cg: CGColor { ns.cgColor }
    static let silver = RGB(red: 0.74, green: 0.79, blue: 0.82)
    var luminance: Double {
        func linear(_ channel: Double) -> Double { channel <= 0.04045 ? channel/12.92 : pow((channel+0.055)/1.055,2.4) }
        return 0.2126*linear(red)+0.7152*linear(green)+0.0722*linear(blue)
    }
    /// Saturated, bright variant for light and colour effects; text keeps `readableOnBlack`.
    var vivid: RGB {
        let color = NSColor(srgbRed:red,green:green,blue:blue,alpha:1)
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.usingColorSpace(.sRGB)?.getHue(&h,saturation:&s,brightness:&b,alpha:&a)
        let saturation = s < 0.12 ? s : max(0.7,min(1,s*1.4))
        let out = NSColor(hue:h,saturation:saturation,brightness:max(0.95,b),alpha:1).usingColorSpace(.sRGB) ?? color
        return RGB(red:Double(out.redComponent),green:Double(out.greenComponent),blue:Double(out.blueComponent))
    }
    var readableOnBlack: RGB {
        var color = self
        for _ in 0..<20 {
            if (color.luminance+0.05)/0.053 >= 4.5 { break }
            color = RGB(red:color.red+(1-color.red)*0.08,green:color.green+(1-color.green)*0.08,blue:color.blue+(1-color.blue)*0.08)
        }
        return color
    }
    static func average(_ values: [RGB]) -> RGB {
        guard !values.isEmpty else { return .silver }
        let n = Double(values.count)
        return RGB(red: values.map(\.red).reduce(0,+)/n,
                   green: values.map(\.green).reduce(0,+)/n,
                   blue: values.map(\.blue).reduce(0,+)/n)
    }
}

struct AlbumPalette: Equatable {
    var colors: [RGB]
    var accent: RGB { (colors.first ?? .silver).readableOnBlack }
    /// Three bright light colours for the island. Grey covers get a lively default trio.
    var lights: [RGB] {
        let vivid = (colors.isEmpty ? [RGB.silver] : colors).map(\.vivid)
        if vivid.allSatisfy({ max($0.red,$0.green,$0.blue)-min($0.red,$0.green,$0.blue) < 0.12 }) {
            return [RGB(red:0.36,green:0.62,blue:1),RGB(red:0.86,green:0.36,blue:1),RGB(red:1,green:0.34,blue:0.62)]
        }
        // Keep only real colours; fill gaps by rotating the strongest hue (no grey or white lights).
        func chroma(_ c: RGB) -> Double { max(c.red,c.green,c.blue)-min(c.red,c.green,c.blue) }
        let strong = vivid.filter { chroma($0) >= 0.25 }.sorted { chroma($0) > chroma($1) }
        guard let lead = strong.first else { return [RGB(red:0.36,green:0.62,blue:1),RGB(red:0.86,green:0.36,blue:1),RGB(red:1,green:0.34,blue:0.62)] }
        func rotated(_ c: RGB, _ turn: CGFloat) -> RGB {
            var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            NSColor(srgbRed:c.red,green:c.green,blue:c.blue,alpha:1).getHue(&h,saturation:&s,brightness:&b,alpha:&a)
            let out = NSColor(hue:(h+turn).truncatingRemainder(dividingBy:1),saturation:max(0.75,s),brightness:1,alpha:1).usingColorSpace(.sRGB)!
            return RGB(red:Double(out.redComponent),green:Double(out.greenComponent),blue:Double(out.blueComponent))
        }
        var result = Array(strong.prefix(3))
        let turns: [CGFloat] = [0.09,0.91,0.16]
        var index = 0
        while result.count < 3 { result.append(rotated(lead,turns[index])); index += 1 }
        return result
    }
    static let neutral = AlbumPalette(colors: [.silver, RGB(red: 0.40, green: 0.48, blue: 0.53), RGB(red: 0.24, green: 0.28, blue: 0.31), RGB(red: 0.85, green: 0.87, blue: 0.88)])

    // Tiny, bounded extraction off the UI thread; avoids full-resolution decoding per frame.
    /// YouTube thumbnails often carry black bars. Crop uniform dark rows/columns so a zoomed
    /// fill shows the actual picture instead of black edges.
    static func trimLetterbox(_ image: CGImage) -> CGImage {
        let w = 96, h = max(8,Int(Double(image.height)/Double(image.width)*96))
        var pixels = [UInt8](repeating:0,count:w*h*4)
        guard let ctx = CGContext(data:&pixels,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else { return image }
        ctx.draw(image,in:CGRect(x:0,y:0,width:w,height:h))
        func dark(row y: Int) -> Bool { (0..<w).allSatisfy { x in let i = (y*w+x)*4; return max(pixels[i],pixels[i+1],pixels[i+2]) < 24 } }
        func dark(column x: Int) -> Bool { (0..<h).allSatisfy { y in let i = (y*w+x)*4; return max(pixels[i],pixels[i+1],pixels[i+2]) < 24 } }
        var top = 0, bottom = h-1, left = 0, right = w-1
        while top < h/3 && dark(row:top) { top += 1 }
        while bottom > h*2/3 && dark(row:bottom) { bottom -= 1 }
        while left < w/3 && dark(column:left) { left += 1 }
        while right > w*2/3 && dark(column:right) { right -= 1 }
        guard top > 1 || h-1-bottom > 1 || left > 1 || w-1-right > 1 else { return image }
        let sx = Double(image.width)/Double(w), sy = Double(image.height)/Double(h)
        // Bitmap rows start at the top in this context's memory layout.
        let rect = CGRect(x:Double(left)*sx,y:Double(top)*sy,width:Double(right-left+1)*sx,height:Double(bottom-top+1)*sy).integral
        return image.cropping(to:rect) ?? image
    }
    static func extract(_ data: Data) -> (CGImage?, AlbumPalette) {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let decoded = CGImageSourceCreateThumbnailAtIndex(src, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: 1280,
                kCGImageSourceCreateThumbnailWithTransform: true
              ] as CFDictionary) else { return (nil, .neutral) }
        let image = trimLetterbox(decoded)
        return (image, colors(in: image))
    }

    static func colors(in image: CGImage) -> AlbumPalette {
        let side = 28
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        guard let ctx = CGContext(data: &pixels, width: side, height: side, bitsPerComponent: 8,
                                  bytesPerRow: side * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return .neutral }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        var buckets: [Int: (RGB, Int)] = [:]
        for i in stride(from: 0, to: pixels.count, by: 4) where pixels[i+3] > 100 {
            let r = Double(pixels[i])/255, g = Double(pixels[i+1])/255, b = Double(pixels[i+2])/255
            let brightness = max(r,g,b)
            guard brightness > 0.12, brightness < 0.96 else { continue }
            let key = Int(r*5)*36 + Int(g*5)*6 + Int(b*5)
            let old = buckets[key] ?? (RGB(red: 0, green: 0, blue: 0), 0)
            buckets[key] = (RGB(red: old.0.red+r, green: old.0.green+g, blue: old.0.blue+b), old.1+1)
        }
        let ranked = buckets.values.sorted { a,b in
            func score(_ v: (RGB,Int)) -> Double {
                let c = v.0, n = Double(v.1)
                let saturation = max(c.red,c.green,c.blue) - min(c.red,c.green,c.blue)
                return n * (1 + saturation/n * 2)
            }
            return score(a) > score(b)
        }
        var colors: [RGB] = []
        for (sum, n) in ranked {
            var c = RGB(red: sum.red/Double(n), green: sum.green/Double(n), blue: sum.blue/Double(n))
            if colors.contains(where: { abs($0.red-c.red)+abs($0.green-c.green)+abs($0.blue-c.blue) < 0.28 }) { continue }
            let maxValue = max(c.red,c.green,c.blue)
            if maxValue < 0.64 { let factor = 0.64/max(0.01,maxValue); c = RGB(red: c.red*factor, green: c.green*factor, blue: c.blue*factor) }
            colors.append(c)
            if colors.count == 4 { break }
        }
        while colors.count < 4 { colors.append(neutral.colors[colors.count]) }
        return AlbumPalette(colors: colors)
    }
}

