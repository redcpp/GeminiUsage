import AppKit
import CoreGraphics
import Foundation

struct IconSpec {
    let filename: String
    let pixels: Int
    let points: Int
}

let specs: [IconSpec] = [
    IconSpec(filename: "icon_16x16.png", pixels: 16, points: 16),
    IconSpec(filename: "icon_16x16@2x.png", pixels: 32, points: 16),
    IconSpec(filename: "icon_32x32.png", pixels: 32, points: 32),
    IconSpec(filename: "icon_32x32@2x.png", pixels: 64, points: 32),
    IconSpec(filename: "icon_128x128.png", pixels: 128, points: 128),
    IconSpec(filename: "icon_128x128@2x.png", pixels: 256, points: 128),
    IconSpec(filename: "icon_256x256.png", pixels: 256, points: 256),
    IconSpec(filename: "icon_256x256@2x.png", pixels: 512, points: 256),
    IconSpec(filename: "icon_512x512.png", pixels: 512, points: 512),
    IconSpec(filename: "icon_512x512@2x.png", pixels: 1024, points: 512)
]

func srgbColor(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1.0) -> CGColor {
    CGColor(srgbRed: r, green: g, blue: b, alpha: a)
}

func lerp(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat {
    a + (b - a) * t
}

func gradientSweepColor(at t: CGFloat) -> CGColor {
    let clamped = min(1.0, max(0.0, t))
    // Emerald #32D74B -> Cyan #22D3EE -> Indigo #6366F1
    let c0: (CGFloat, CGFloat, CGFloat) = (0.196, 0.843, 0.294)
    let c1: (CGFloat, CGFloat, CGFloat) = (0.133, 0.827, 0.933)
    let c2: (CGFloat, CGFloat, CGFloat) = (0.388, 0.400, 0.945)

    if clamped <= 0.5 {
        let local = clamped / 0.5
        return srgbColor(
            lerp(c0.0, c1.0, local),
            lerp(c0.1, c1.1, local),
            lerp(c0.2, c1.2, local)
        )
    } else {
        let local = (clamped - 0.5) / 0.5
        return srgbColor(
            lerp(c1.0, c2.0, local),
            lerp(c1.1, c2.1, local),
            lerp(c1.2, c2.2, local)
        )
    }
}

func makeSparklePath(center: CGPoint, radius: CGFloat, innerCurvature: CGFloat) -> CGPath {
    let path = CGMutablePath()
    let top = CGPoint(x: center.x, y: center.y + radius)
    let right = CGPoint(x: center.x + radius, y: center.y)
    let bottom = CGPoint(x: center.x, y: center.y - radius)
    let left = CGPoint(x: center.x - radius, y: center.y)

    let waist = radius * innerCurvature

    path.move(to: top)
    path.addQuadCurve(to: right, control: CGPoint(x: center.x + waist, y: center.y + waist))
    path.addQuadCurve(to: bottom, control: CGPoint(x: center.x + waist, y: center.y - waist))
    path.addQuadCurve(to: left, control: CGPoint(x: center.x - waist, y: center.y - waist))
    path.addQuadCurve(to: top, control: CGPoint(x: center.x - waist, y: center.y + waist))
    path.closeSubpath()
    return path
}

func renderIcon(size: Int, pointSize: Int) -> Data? {
    let s = CGFloat(size)
    guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) else {
        return nil
    }

    guard let ctx = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
        return nil
    }

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high

    // Clear transparent canvas
    ctx.clear(CGRect(x: 0, y: 0, width: s, height: s))

    // Standard macOS icon squircle grid (~80.5% body size inside 1024px canvas)
    let inset = s * 0.09765625
    let squircleRect = CGRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
    let cornerRadius = squircleRect.width * 0.225
    let squirclePath = CGPath(
        roundedRect: squircleRect,
        cornerWidth: cornerRadius,
        cornerHeight: cornerRadius,
        transform: nil
    )

    // Subtle outer drop shadow beneath squircle
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -s * 0.016),
        blur: max(1.0, s * 0.032),
        color: srgbColor(0.0, 0.0, 0.0, 0.45)
    )
    ctx.addPath(squirclePath)
    ctx.setFillColor(srgbColor(0.086, 0.094, 0.114))
    ctx.fillPath()
    ctx.restoreGState()

    // Clip to squircle for internal layers
    ctx.saveGState()
    ctx.addPath(squirclePath)
    ctx.clip()

    // Background gradient: #16181D -> #222631
    if let bgGradient = CGGradient(
        colorsSpace: colorSpace,
        colors: [
            srgbColor(0.086, 0.094, 0.114), // #16181D
            srgbColor(0.133, 0.149, 0.192)  // #222631
        ] as CFArray,
        locations: [0.0, 1.0]
    ) {
        ctx.drawLinearGradient(
            bgGradient,
            start: CGPoint(x: squircleRect.minX, y: squircleRect.maxY),
            end: CGPoint(x: squircleRect.maxX, y: squircleRect.minY),
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )
    }

    // Subtle radial ambient glow in center
    let center = CGPoint(x: s * 0.5, y: s * 0.495)
    if let ambientGlow = CGGradient(
        colorsSpace: colorSpace,
        colors: [
            srgbColor(0.220, 0.741, 0.973, 0.14),
            srgbColor(0.388, 0.400, 0.945, 0.05),
            srgbColor(0.086, 0.094, 0.114, 0.0)
        ] as CFArray,
        locations: [0.0, 0.55, 1.0]
    ) {
        ctx.drawRadialGradient(
            ambientGlow,
            startCenter: center,
            startRadius: 0,
            endCenter: center,
            endRadius: squircleRect.width * 0.48,
            options: []
        )
    }

    // Subtle inner rim highlight
    ctx.saveGState()
    ctx.addPath(squirclePath)
    ctx.setStrokeColor(srgbColor(1.0, 1.0, 1.0, 0.11))
    ctx.setLineWidth(max(1.0, s * 0.004))
    ctx.strokePath()
    ctx.restoreGState()

    // 270-degree circular quota gauge arc (open at bottom: 225 deg clockwise to -45 deg)
    let gaugeRadius = s * 0.245
    let gaugeStrokeWidth = max(1.6, s * 0.056)
    let startDeg: CGFloat = 225.0
    let endDeg: CGFloat = -45.0

    // Faint background gauge track
    let trackPath = CGMutablePath()
    trackPath.addArc(
        center: center,
        radius: gaugeRadius,
        startAngle: startDeg * .pi / 180.0,
        endAngle: endDeg * .pi / 180.0,
        clockwise: true
    )
    ctx.saveGState()
    ctx.addPath(trackPath)
    ctx.setStrokeColor(srgbColor(1.0, 1.0, 1.0, 0.09))
    ctx.setLineWidth(gaugeStrokeWidth)
    ctx.setLineCap(.round)
    ctx.strokePath()
    ctx.restoreGState()

    // Crisp 270-degree gradient arc clipped to exact round-capped stroked path
    if let strokedArcMask = CGPath(
        __byStroking: trackPath,
        transform: nil,
        lineWidth: gaugeStrokeWidth,
        lineCap: .round,
        lineJoin: .round,
        miterLimit: 10.0
    ) {
        ctx.saveGState()
        ctx.addPath(strokedArcMask)
        ctx.clip()

        let steps = 180
        let totalSweepDeg: CGFloat = 270.0
        let stepSweep = totalSweepDeg / CGFloat(steps)
        let wedgeOuterRadius = gaugeRadius + gaugeStrokeWidth

        for i in 0..<steps {
            let t = (CGFloat(i) + 0.5) / CGFloat(steps)
            let startOffset: CGFloat = (i == 0) ? 18.0 : 0.35
            let endOffset: CGFloat = (i == steps - 1) ? 18.0 : 0.35
            let a0Deg = startDeg - CGFloat(i) * stepSweep + startOffset
            let a1Deg = startDeg - CGFloat(i + 1) * stepSweep - endOffset
            let a0 = a0Deg * .pi / 180.0
            let a1 = a1Deg * .pi / 180.0

            let wedge = CGMutablePath()
            wedge.move(to: center)
            wedge.addArc(center: center, radius: wedgeOuterRadius, startAngle: a0, endAngle: a1, clockwise: true)
            wedge.closeSubpath()

            ctx.addPath(wedge)
            ctx.setFillColor(gradientSweepColor(at: t))
            ctx.fillPath()
        }
        ctx.restoreGState()
    }

    // Subtle soft glow under the 4-point Gemini sparkle star
    let starRadius = s * 0.140
    let starPath = makeSparklePath(center: center, radius: starRadius, innerCurvature: 0.15)

    ctx.saveGState()
    ctx.setShadow(
        offset: .zero,
        blur: max(1.0, s * 0.035),
        color: srgbColor(0.45, 0.85, 1.0, 0.35)
    )
    ctx.addPath(starPath)
    ctx.setFillColor(srgbColor(1.0, 1.0, 1.0, 0.95))
    ctx.fillPath()
    ctx.restoreGState()

    // Crisp Gemini 4-point sparkle star with subtle vertical luminosity gradient
    ctx.saveGState()
    ctx.addPath(starPath)
    ctx.clip()
    if let starGradient = CGGradient(
        colorsSpace: colorSpace,
        colors: [
            srgbColor(1.0, 1.0, 1.0, 1.0),
            srgbColor(0.84, 0.92, 1.0, 1.0)
        ] as CFArray,
        locations: [0.0, 1.0]
    ) {
        ctx.drawLinearGradient(
            starGradient,
            start: CGPoint(x: center.x, y: center.y + starRadius),
            end: CGPoint(x: center.x, y: center.y - starRadius),
            options: []
        )
    }
    ctx.restoreGState()

    // End squircle clip
    ctx.restoreGState()

    guard let cgImage = ctx.makeImage() else {
        return nil
    }
    let bitmapRep = NSBitmapImageRep(cgImage: cgImage)
    bitmapRep.size = NSSize(width: pointSize, height: pointSize)
    return bitmapRep.representation(using: .png, properties: [:])
}

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate_icon.swift <output_iconset_dir>\n", stderr)
    exit(1)
}

let outputDir = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let icnsOutputURL: URL? = CommandLine.arguments.count >= 3
    ? URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: false)
    : nil

func appendBigEndianUInt32(_ value: UInt32, to data: inout Data) {
    var big = value.bigEndian
    withUnsafeBytes(of: &big) { data.append(contentsOf: $0) }
}

do {
    try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)
    var pngByPixels: [Int: Data] = [:]
    for spec in specs {
        guard let pngData = renderIcon(size: spec.pixels, pointSize: spec.points) else {
            fputs("Failed to render \(spec.filename)\n", stderr)
            exit(1)
        }
        let fileURL = outputDir.appendingPathComponent(spec.filename)
        try pngData.write(to: fileURL, options: .atomic)
        pngByPixels[spec.pixels] = pngData
    }
    print("Generated \(specs.count) iconset PNGs in \(outputDir.path)")

    if let icnsURL = icnsOutputURL {
        let chunkMap: [(String, Int)] = [
            ("icp4", 16),
            ("icp5", 32),
            ("icp6", 64),
            ("ic07", 128),
            ("ic08", 256),
            ("ic09", 512),
            ("ic10", 1024)
        ]
        var body = Data()
        for (ostype, px) in chunkMap {
            guard let png = pngByPixels[px] else { continue }
            body.append(contentsOf: ostype.utf8)
            appendBigEndianUInt32(UInt32(8 + png.count), to: &body)
            body.append(png)
        }
        var icnsData = Data()
        icnsData.append(contentsOf: "icns".utf8)
        appendBigEndianUInt32(UInt32(8 + body.count), to: &icnsData)
        icnsData.append(body)
        try icnsData.write(to: icnsURL, options: .atomic)
        print("Packed native ICNS file at \(icnsURL.path) (\(icnsData.count) bytes)")
    }
} catch {
    fputs("Error generating iconset: \(error)\n", stderr)
    exit(1)
}
