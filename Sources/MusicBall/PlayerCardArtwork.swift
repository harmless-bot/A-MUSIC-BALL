// A Music Ball — Copyright (C) 2026 harmless-bot
// Licensed under GPL-3.0-or-later with NOTICE attribution (see LICENSE / NOTICE).

import AppKit
import CoreImage

enum PlayerCardArtwork {
    private static let context = CIContext(options: [.cacheIntermediates: false])

    /// Cache one aspect-preserving image for the back of the card.
    static func backdrop(from image: CIImage) -> CGImage? {
        let longest = max(image.extent.width, image.extent.height)
        guard longest.isFinite, longest > 0 else { return nil }
        let scale = min(1, 640 / longest)
        let small = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        return context.createCGImage(small, from: small.extent)
    }
}
