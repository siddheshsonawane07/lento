import AppKit
import CoreGraphics

// MARK: - Aurora

/// A slow-moving field of soft colour. Each blob is a radial gradient tracking
/// its own Lissajous path, composited additively over the palette's base colour.
///
/// The whole field is rendered into a small offscreen bitmap (see `downscale`)
/// and blown back up. Radial gradients survive that intact — they are smooth by
/// construction — and it keeps a 5K display cheap to fill every frame.
struct Aurora {
    private struct Blob {
        let color: NSColor
        let ax, ay: Double      // path amplitude, as a fraction of the view
        let fx, fy: Double      // path frequency
        let px, py: Double      // phase
        let radius: Double      // as a fraction of the smaller edge
    }

    /// Fraction of full resolution the aurora is rasterised at.
    private static let downscale = 8.0

    private let blobs: [Blob]
    private let base: NSColor
    private var cache: CGContext?
    private var cacheSize: CGSize = .zero

    init(palette: Palette) {
        base = palette.base
        let tints = palette.blobs
        // Hand-tuned rather than random: these five drift past each other without
        // ever all bunching into the middle.
        blobs = [
            Blob(color: tints[0], ax: 0.32, ay: 0.20, fx: 0.031, fy: 0.043, px: 0.0,  py: 1.7, radius: 0.62),
            Blob(color: tints[1], ax: 0.28, ay: 0.26, fx: 0.024, fy: 0.037, px: 2.1,  py: 0.4, radius: 0.55),
            Blob(color: tints[2], ax: 0.35, ay: 0.18, fx: 0.041, fy: 0.029, px: 4.3,  py: 3.2, radius: 0.48),
            Blob(color: tints[0], ax: 0.24, ay: 0.30, fx: 0.019, fy: 0.052, px: 1.2,  py: 5.1, radius: 0.40),
            Blob(color: tints[1], ax: 0.38, ay: 0.14, fx: 0.047, fy: 0.023, px: 5.6,  py: 2.8, radius: 0.36),
        ]
    }

    mutating func draw(in ctx: CGContext, size: CGSize, time: Double) {
        let w = max(2.0, size.width / Aurora.downscale)
        let h = max(2.0, size.height / Aurora.downscale)
        let small = CGSize(width: w, height: h)

        if cache == nil || cacheSize != small {
            cache = CGContext(data: nil,
                              width: Int(w), height: Int(h),
                              bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpace(name: CGColorSpace.sRGB)!,
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            cacheSize = small
        }
        guard let off = cache else { return }

        off.setFillColor(base.cgColor)
        off.fill(CGRect(origin: .zero, size: small))

        off.setBlendMode(.plusLighter)
        let minEdge = min(w, h)
        for b in blobs {
            let cx = w * 0.5 + sin(time * b.fx * .pi * 2 + b.px) * w * b.ax
            let cy = h * 0.5 + cos(time * b.fy * .pi * 2 + b.py) * h * b.ay
            let r = minEdge * b.radius

            // Fade to clear so blobs blend instead of showing a hard rim.
            let c = b.color
            let stops: [CGFloat] = [0.0, 0.45, 1.0]
            let colors = [c.withAlphaComponent(0.40).cgColor,
                          c.withAlphaComponent(0.14).cgColor,
                          c.withAlphaComponent(0.0).cgColor] as CFArray
            guard let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                                     colors: colors, locations: stops) else { continue }
            off.drawRadialGradient(g,
                                   startCenter: CGPoint(x: cx, y: cy), startRadius: 0,
                                   endCenter: CGPoint(x: cx, y: cy), endRadius: r,
                                   options: [])
        }
        off.setBlendMode(.normal)

        guard let image = off.makeImage() else { return }
        ctx.saveGState()
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(origin: .zero, size: size))
        ctx.restoreGState()
    }
}

// MARK: - Starfield

/// Parallax dust. Depth drives size, brightness and drift speed together, so the
/// field reads as having volume rather than being a flat scatter of dots.
struct Starfield {
    private struct Star {
        var x, y: Double        // normalised 0...1
        let depth: Double       // 0 = far, 1 = near
        let twinklePhase: Double
        let twinkleRate: Double
    }

    private var stars: [Star]
    private let ink: NSColor

    init(palette: Palette, count: Int) {
        ink = palette.ink
        var rng = SystemRandomNumberGenerator()
        stars = (0..<max(0, count)).map { _ in
            Star(x: Double.random(in: 0...1, using: &rng),
                 y: Double.random(in: 0...1, using: &rng),
                 depth: pow(Double.random(in: 0...1, using: &rng), 1.6),
                 twinklePhase: Double.random(in: 0...(.pi * 2), using: &rng),
                 twinkleRate: Double.random(in: 0.15...0.7, using: &rng))
        }
    }

    mutating func advance(by dt: Double) {
        guard !stars.isEmpty else { return }
        for i in stars.indices {
            // Near stars sweep faster. Slow enough to be felt, not watched.
            stars[i].x += dt * (0.0015 + stars[i].depth * 0.0075)
            if stars[i].x > 1.0 { stars[i].x -= 1.0 }
        }
    }

    func draw(in ctx: CGContext, size: CGSize, time: Double) {
        guard !stars.isEmpty else { return }
        let minEdge = min(size.width, size.height)
        ctx.setBlendMode(.plusLighter)
        for s in stars {
            let twinkle = 0.6 + 0.4 * sin(time * s.twinkleRate * .pi * 2 + s.twinklePhase)
            let alpha = (0.10 + s.depth * 0.55) * twinkle
            let r = minEdge * (0.0004 + s.depth * 0.0014)
            ctx.setFillColor(ink.withAlphaComponent(CGFloat(alpha)).cgColor)
            ctx.fillEllipse(in: CGRect(x: s.x * size.width - r,
                                       y: s.y * size.height - r,
                                       width: r * 2, height: r * 2))
        }
        ctx.setBlendMode(.normal)
    }
}

// MARK: - Vignette

/// Darkens the corners so the type at centre has something to sit against.
func drawVignette(in ctx: CGContext, size: CGSize) {
    let colors = [NSColor.black.withAlphaComponent(0.0).cgColor,
                  NSColor.black.withAlphaComponent(0.0).cgColor,
                  NSColor.black.withAlphaComponent(0.45).cgColor] as CFArray
    guard let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                             colors: colors, locations: [0.0, 0.55, 1.0]) else { return }
    let c = CGPoint(x: size.width / 2, y: size.height / 2)
    ctx.drawRadialGradient(g, startCenter: c, startRadius: 0,
                           endCenter: c, endRadius: max(size.width, size.height) * 0.72,
                           options: [])
}
