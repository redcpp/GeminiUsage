import AppKit
import Foundation

@MainActor
public enum StatusIconRenderer {
    // MARK: - Semantic Colors

    public static func nsColor(for severity: UsageSeverity) -> NSColor {
        switch severity {
        case .healthy:
            // #32D74B vibrant macOS emerald green
            return NSColor(srgbRed: 0.196, green: 0.843, blue: 0.294, alpha: 1.0)
        case .warning:
            // #FF9F0A warm macOS amber/orange
            return NSColor(srgbRed: 1.000, green: 0.624, blue: 0.039, alpha: 1.0)
        case .critical:
            // #FF453A vibrant coral red matching Claude Usage
            return NSColor(srgbRed: 1.000, green: 0.271, blue: 0.227, alpha: 1.0)
        }
    }

    // MARK: - Status Bar Image Rendering

    public static func renderStatusImage(
        primaryBucket: QuotaBucket?,
        secondaryBucket: QuotaBucket?,
        preferences: AppPreferences,
        isDarkMenuBar: Bool = true,
        now: Date = Date()
    ) -> NSImage {
        let foreground: NSColor = isDarkMenuBar ? .white : .black

        if preferences.menuBarMetric == .dual {
            return renderDualGaugeImage(
                primaryBucket: primaryBucket,
                secondaryBucket: secondaryBucket,
                percentageMode: preferences.percentageMode,
                foreground: foreground,
                now: now
            )
        }

        switch preferences.menuBarStyle {
        case .batteryWithLabel:
            return renderBatteryImage(
                bucket: primaryBucket,
                label: preferences.menuBarLabel.resolvedText(for: primaryBucket),
                useMonospacedDigits: false,
                percentageMode: preferences.percentageMode,
                foreground: foreground,
                now: now
            )

        case .batteryWithPercent:
            let metrics = displayMetrics(for: primaryBucket, mode: preferences.percentageMode, now: now)
            return renderBatteryImage(
                bucket: primaryBucket,
                label: metrics.percentText,
                useMonospacedDigits: true,
                percentageMode: preferences.percentageMode,
                foreground: foreground,
                now: now
            )

        case .ringWithPercent:
            return renderRingWithPercentImage(
                bucket: primaryBucket,
                percentageMode: preferences.percentageMode,
                foreground: foreground,
                now: now
            )

        case .compactPercent:
            return renderCompactPercentImage(
                bucket: primaryBucket,
                percentageMode: preferences.percentageMode,
                foreground: foreground,
                now: now
            )
        }
    }

    // MARK: - PNG Preview Export

    public static func savePNGPreview(image: NSImage, to url: URL) throws {
        let directory = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let scale: CGFloat = 2.0
        let pixelWidth = max(1, Int((image.size.width * scale).rounded()))
        let pixelHeight = max(1, Int((image.size.height * scale).rounded()))

        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixelWidth,
            pixelsHigh: pixelHeight,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            throw NSError(
                domain: "StatusIconRenderer",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Failed to allocate NSBitmapImageRep for PNG preview."]
            )
        }

        rep.size = image.size

        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }

        guard let context = NSGraphicsContext(bitmapImageRep: rep) else {
            throw NSError(
                domain: "StatusIconRenderer",
                code: 2,
                userInfo: [NSLocalizedDescriptionKey: "Failed to create NSGraphicsContext from NSBitmapImageRep."]
            )
        }

        NSGraphicsContext.current = context
        context.shouldAntialias = true
        context.imageInterpolation = .high
        image.draw(in: NSRect(origin: .zero, size: image.size))
        context.flushGraphics()

        guard let pngData = rep.representation(using: .png, properties: [:]) else {
            throw NSError(
                domain: "StatusIconRenderer",
                code: 3,
                userInfo: [NSLocalizedDescriptionKey: "Failed to encode PNG preview data."]
            )
        }

        try pngData.write(to: url, options: .atomic)
    }

    // MARK: - Helpers

    private struct DisplayMetrics {
        let fraction: Double
        let tickFraction: Double?
        let percentText: String
        let severity: UsageSeverity
    }

    private static func displayMetrics(
        for bucket: QuotaBucket?,
        mode: PercentageDisplayMode,
        now: Date
    ) -> DisplayMetrics {
        guard let bucket else {
            return DisplayMetrics(fraction: 0.0, tickFraction: nil, percentText: "--%", severity: .healthy)
        }

        let fraction: Double
        let percentText: String
        let elapsed = bucket.elapsedWindowFraction(relativeTo: now)
        let tickFraction: Double?
        switch mode {
        case .used:
            fraction = bucket.usedFraction
            percentText = "\(bucket.usedPercentInt)%"
            tickFraction = elapsed
        case .remaining:
            fraction = bucket.clampedRemainingFraction
            percentText = "\(bucket.remainingPercentInt)%"
            tickFraction = elapsed.map { 1.0 - $0 }
        }

        // Severity color always reflects actual quota consumption/pacing regardless of display mode.
        let severity = bucket.severity(relativeTo: now)
        return DisplayMetrics(
            fraction: fraction,
            tickFraction: tickFraction,
            percentText: percentText,
            severity: severity
        )
    }

    private static func renderBatteryImage(
        bucket: QuotaBucket?,
        label: String,
        useMonospacedDigits: Bool,
        percentageMode: PercentageDisplayMode,
        foreground: NSColor,
        now: Date
    ) -> NSImage {
        let size = NSSize(width: 38, height: 22)
        let metrics = displayMetrics(for: bucket, mode: percentageMode, now: now)

        let image = NSImage(size: size, flipped: false) { _ in
            let bodyRect = NSRect(x: 4.5, y: 12.0, width: 27.0, height: 8.0)
            let bodyPath = NSBezierPath(roundedRect: bodyRect, xRadius: 2.3, yRadius: 2.3)
            bodyPath.lineWidth = 1.0
            foreground.withAlphaComponent(0.68).setStroke()
            bodyPath.stroke()

            let nubRect = NSRect(x: 32.5, y: 14.2, width: 1.5, height: 3.6)
            let nubPath = NSBezierPath(roundedRect: nubRect, xRadius: 0.75, yRadius: 0.75)
            foreground.withAlphaComponent(0.65).setFill()
            nubPath.fill()

            let fillWidth: CGFloat
            if bucket == nil || metrics.fraction <= 0.005 {
                fillWidth = 0
            } else {
                fillWidth = max(2.2, 24.0 * CGFloat(metrics.fraction))
            }

            if fillWidth > 0 {
                let fillRect = NSRect(x: 6.0, y: 13.5, width: fillWidth, height: 5.0)
                let fillPath = NSBezierPath(roundedRect: fillRect, xRadius: 1.3, yRadius: 1.3)
                nsColor(for: metrics.severity).setFill()
                fillPath.fill()
            }

            if let tickFraction = metrics.tickFraction {
                drawBatterySweetSpotTick(
                    tickFraction: tickFraction,
                    innerMinX: 6.0,
                    innerWidth: 24.0,
                    centerY: 16.0,
                    tickHeight: 9.4,
                    foreground: foreground
                )
            }

            let font = useMonospacedDigits
                ? NSFont.monospacedDigitSystemFont(ofSize: 9.5, weight: .regular)
                : NSFont.systemFont(ofSize: 9.5, weight: .regular)

            let labelRect = NSRect(x: 0, y: -0.5, width: 38, height: 11.5)
            drawCenteredText(
                label,
                in: labelRect,
                font: font,
                color: foreground.withAlphaComponent(0.92)
            )

            return true
        }

        image.isTemplate = false
        return image
    }

    private static func renderDualGaugeImage(
        primaryBucket: QuotaBucket?,
        secondaryBucket: QuotaBucket?,
        percentageMode: PercentageDisplayMode,
        foreground: NSColor,
        now: Date
    ) -> NSImage {
        let size = NSSize(width: 68, height: 22)

        let candidates = [primaryBucket, secondaryBucket].compactMap { $0 }
        let fiveHourBucket = candidates.first { $0.isFiveHour }
            ?? (primaryBucket?.isWeekly == true ? nil : primaryBucket)
        let weeklyBucket = candidates.first { $0.isWeekly }
            ?? (secondaryBucket?.isFiveHour == true ? nil : secondaryBucket)

        let image = NSImage(size: size, flipped: false) { _ in
            drawMiniBatteryGauge(
                x: 3.0,
                bucket: fiveHourBucket,
                label: "5h",
                percentageMode: percentageMode,
                foreground: foreground,
                now: now
            )

            drawMiniBatteryGauge(
                x: 36.0,
                bucket: weeklyBucket,
                label: "Week",
                percentageMode: percentageMode,
                foreground: foreground,
                now: now
            )

            return true
        }

        image.isTemplate = false
        return image
    }

    private static func drawMiniBatteryGauge(
        x: CGFloat,
        bucket: QuotaBucket?,
        label: String,
        percentageMode: PercentageDisplayMode,
        foreground: NSColor,
        now: Date
    ) {
        let metrics = displayMetrics(for: bucket, mode: percentageMode, now: now)

        let bodyRect = NSRect(x: x, y: 11.9, width: 27.0, height: 8.2)
        let bodyPath = NSBezierPath(roundedRect: bodyRect, xRadius: 2.4, yRadius: 2.4)
        bodyPath.lineWidth = 1.2
        foreground.withAlphaComponent(0.72).setStroke()
        bodyPath.stroke()

        let nubRect = NSRect(x: x + 27.9, y: 14.1, width: 1.6, height: 3.8)
        let nubPath = NSBezierPath(roundedRect: nubRect, xRadius: 0.8, yRadius: 0.8)
        foreground.withAlphaComponent(0.68).setFill()
        nubPath.fill()

        let maxFillWidth: CGFloat = 23.8
        let fillWidth: CGFloat
        if bucket == nil || metrics.fraction <= 0.005 {
            fillWidth = 0
        } else {
            fillWidth = max(2.2, maxFillWidth * CGFloat(metrics.fraction))
        }

        if fillWidth > 0 {
            let fillRect = NSRect(x: x + 1.6, y: 13.5, width: fillWidth, height: 5.0)
            let fillPath = NSBezierPath(roundedRect: fillRect, xRadius: 1.3, yRadius: 1.3)
            nsColor(for: metrics.severity).setFill()
            fillPath.fill()
        }

        if let tickFraction = metrics.tickFraction {
            drawBatterySweetSpotTick(
                tickFraction: tickFraction,
                innerMinX: x + 1.6,
                innerWidth: maxFillWidth,
                centerY: 16.0,
                tickHeight: 9.2,
                foreground: foreground
            )
        }

        let labelRect = NSRect(x: x - 1.5, y: -0.5, width: 31.0, height: 11.5)
        drawCenteredText(
            label,
            in: labelRect,
            font: NSFont.systemFont(ofSize: 9.2, weight: .regular),
            color: foreground.withAlphaComponent(0.92)
        )
    }

    private static func drawBatterySweetSpotTick(
        tickFraction: Double,
        innerMinX: CGFloat,
        innerWidth: CGFloat,
        centerY: CGFloat,
        tickHeight: CGFloat,
        foreground: NSColor
    ) {
        let clamped = CGFloat(min(1.0, max(0.0, tickFraction)))
        let rawX = innerMinX + innerWidth * clamped
        let tickX = min(max(innerMinX + 0.8, rawX), innerMinX + innerWidth - 0.8)

        let cutoutColor: NSColor = (foreground == .white)
            ? NSColor.black.withAlphaComponent(0.82)
            : NSColor.white.withAlphaComponent(0.85)

        // Contrast halo cutout so the sweet-spot tick stays razor-sharp over green/amber/red fill and borders
        let haloWidth: CGFloat = 2.6
        let haloHeight: CGFloat = tickHeight + 0.6
        let haloRect = NSRect(
            x: tickX - haloWidth / 2.0,
            y: centerY - haloHeight / 2.0,
            width: haloWidth,
            height: haloHeight
        )
        let haloPath = NSBezierPath(roundedRect: haloRect, xRadius: 1.0, yRadius: 1.0)
        cutoutColor.setFill()
        haloPath.fill()

        // Crisp foreground sweet-spot marker bar
        let markerWidth: CGFloat = 1.4
        let markerRect = NSRect(
            x: tickX - markerWidth / 2.0,
            y: centerY - tickHeight / 2.0,
            width: markerWidth,
            height: tickHeight
        )
        let markerPath = NSBezierPath(roundedRect: markerRect, xRadius: 0.7, yRadius: 0.7)
        foreground.withAlphaComponent(0.96).setFill()
        markerPath.fill()
    }

    private static func renderRingWithPercentImage(
        bucket: QuotaBucket?,
        percentageMode: PercentageDisplayMode,
        foreground: NSColor,
        now: Date
    ) -> NSImage {
        let size = NSSize(width: 48, height: 22)
        let metrics = displayMetrics(for: bucket, mode: percentageMode, now: now)

        let image = NSImage(size: size, flipped: false) { _ in
            let center = NSPoint(x: 10.0, y: 11.0)
            let radius: CGFloat = 6.2
            let lineWidth: CGFloat = 2.2

            let trackPath = NSBezierPath()
            trackPath.appendArc(
                withCenter: center,
                radius: radius,
                startAngle: 0,
                endAngle: 360,
                clockwise: false
            )
            trackPath.lineWidth = lineWidth
            foreground.withAlphaComponent(0.22).setStroke()
            trackPath.stroke()

            if bucket != nil && metrics.fraction > 0.005 {
                let sweep = 360.0 * CGFloat(min(1.0, max(0.0, metrics.fraction)))
                let arcPath = NSBezierPath()
                arcPath.appendArc(
                    withCenter: center,
                    radius: radius,
                    startAngle: 90.0,
                    endAngle: 90.0 - sweep,
                    clockwise: true
                )
                arcPath.lineWidth = lineWidth
                arcPath.lineCapStyle = .round
                nsColor(for: metrics.severity).setStroke()
                arcPath.stroke()
            }

            if let tickFraction = metrics.tickFraction {
                let angleRad = (90.0 - 360.0 * CGFloat(min(1.0, max(0.0, tickFraction)))) * .pi / 180.0
                let innerR = radius - 2.1
                let outerR = radius + 2.1
                let p1 = NSPoint(x: center.x + cos(angleRad) * innerR, y: center.y + sin(angleRad) * innerR)
                let p2 = NSPoint(x: center.x + cos(angleRad) * outerR, y: center.y + sin(angleRad) * outerR)
                let tickPath = NSBezierPath()
                tickPath.move(to: p1)
                tickPath.line(to: p2)
                tickPath.lineWidth = 1.3
                tickPath.lineCapStyle = .round
                foreground.withAlphaComponent(0.95).setStroke()
                tickPath.stroke()
            }

            let textX: CGFloat = 18.5
            let textRect = NSRect(x: textX, y: 0.0, width: size.width - textX - 0.5, height: 22.0)
            drawLeadingVerticallyCenteredText(
                metrics.percentText,
                in: textRect,
                font: NSFont.monospacedDigitSystemFont(ofSize: 11.0, weight: .semibold),
                color: foreground.withAlphaComponent(0.95)
            )

            return true
        }

        image.isTemplate = false
        return image
    }

    private static func renderCompactPercentImage(
        bucket: QuotaBucket?,
        percentageMode: PercentageDisplayMode,
        foreground: NSColor,
        now: Date
    ) -> NSImage {
        let size = NSSize(width: 46, height: 22)
        let metrics = displayMetrics(for: bucket, mode: percentageMode, now: now)

        let image = NSImage(size: size, flipped: false) { _ in
            let dotSize: CGFloat = 5.5
            let dotRect = NSRect(x: 3.5, y: (size.height - dotSize) / 2.0, width: dotSize, height: dotSize)
            let dotPath = NSBezierPath(ovalIn: dotRect)

            let dotColor = bucket != nil
                ? nsColor(for: metrics.severity)
                : foreground.withAlphaComponent(0.35)
            dotColor.setFill()
            dotPath.fill()

            let textX: CGFloat = 11.5
            let textRect = NSRect(x: textX, y: 0.0, width: size.width - textX - 0.5, height: 22.0)
            drawLeadingVerticallyCenteredText(
                metrics.percentText,
                in: textRect,
                font: NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .semibold),
                color: foreground.withAlphaComponent(0.95)
            )

            return true
        }

        image.isTemplate = false
        return image
    }

    private static func drawCenteredText(
        _ text: String,
        in rect: NSRect,
        font: NSFont,
        color: NSColor
    ) {
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color
        ]
        let attributed = NSAttributedString(string: text, attributes: attributes)
        let textSize = attributed.size()
        let point = NSPoint(
            x: rect.minX + (rect.width - textSize.width) / 2.0,
            y: rect.minY + (rect.height - textSize.height) / 2.0
        )
        attributed.draw(at: point)
    }

    private static func drawLeadingVerticallyCenteredText(
        _ text: String,
        in rect: NSRect,
        font: NSFont,
        color: NSColor
    ) {
        var attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color
        ]
        var attributed = NSAttributedString(string: text, attributes: attributes)
        var textSize = attributed.size()
        if textSize.width > rect.width, text.count > 1 {
            let deficit = textSize.width - rect.width
            let kern = max(-0.9, -(deficit + 0.5) / CGFloat(text.count - 1))
            attributes[.kern] = kern
            attributed = NSAttributedString(string: text, attributes: attributes)
            textSize = attributed.size()
        }
        let drawX = textSize.width > rect.width
            ? max(rect.minX - 0.6, rect.maxX - textSize.width)
            : rect.minX
        let point = NSPoint(
            x: drawX,
            y: rect.minY + (rect.height - textSize.height) / 2.0
        )
        attributed.draw(at: point)
    }
}
